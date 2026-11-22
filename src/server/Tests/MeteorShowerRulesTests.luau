--!strict

-- Meteor showers (docs/specs/exploration-content.md, phase 1): the schedule against the real raid
-- schedule (astronaut skips, raids on the fixed RECURRING_SCHEDULE days, infinite runs, seeded reproducibility, the
-- one-day-ahead announcement), the start gates, impact timing, landing points, damage, node
-- lifetime and cap, the ore per generator level, and config validation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.MeteorShowerRules)
local RaidCadenceRules = require(script.Parent.Parent.Modules.RaidCadenceRules)

local MeteorShowerRulesTests = {}

local METEOR = GameConfig.METEOR
local SCHEDULE: Rules.ScheduleConfig = METEOR.SCHEDULE :: any
local LANDING: Rules.LandingConfig = METEOR.LANDING :: any
local RAID_SCHEDULE = GameConfig.RAIDS.RECURRING_SCHEDULE
local RAID_DAYS: { [number]: boolean } = {}
for _, raidDay in RAID_SCHEDULE.FIXED_DAYS do
	RAID_DAYS[raidDay] = true
end
local NORMAL_START_DAY = GameConfig.RUN_OPENING.NORMAL_START_DAY
local NORMAL_MAX_DAY = GameConfig.RUN.TOTAL_DAYS_TO_WIN
local INFINITE_MAX_DAY = GameConfig.INFINITE_MODE.MAX_DAY

type Shower = { change: number, day: number }
type SimulationOptions = {
	seed: number,
	changes: number,
	startDay: number?,
	infinite: boolean?,
	-- Astronauts delivered during the day before change `step` (each adds a skipped day).
	rescuesBefore: ((number) -> number)?,
	schedule: Rules.ScheduleConfig?,
}
type SimulationResult = {
	showers: { Shower },
	firstEligibleChange: number?,
	finalDay: number,
	-- The changes that started a raid.
	raidChanges: { [number]: boolean },
}

local function deepCopy(value: any): any
	if type(value) ~= "table" or getmetatable(value) ~= nil then
		return value
	end
	local copy = {}
	for key, entry in value do
		copy[key] = deepCopy(entry)
	end
	return copy
end

local function sameShowers(a: { Shower }, b: { Shower }): boolean
	if #a ~= #b then
		return false
	end
	for index, shower in a do
		if shower.change ~= b[index].change then
			return false
		end
	end
	return true
end

function MeteorShowerRulesTests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, label: string): ()
		checks += 1
		assert(condition, `[MeteorShowerRulesTests] {label}`)
	end

	-- Config validation: the real config passes, and each broken copy is refused.
	local knownOres = GameConfig.MINING.RESOURCES :: any
	local dayLength = GameConfig.RUN.DAY_LENGTH_SECONDS
	local studioDayLength = GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS
	local callout = GameConfig.RAIDS.WARNING.CALLOUT_SECONDS
	local calloutMin = GameConfig.RAIDS.WARNING.CALLOUT_MIN_SECONDS
	local realErrors = Rules.ValidateConfig(METEOR, knownOres, dayLength, studioDayLength, callout, calloutMin)
	expect(#realErrors == 0, `real config is valid: {table.concat(realErrors, "; ")}`)
	local brokenConfigs: { [string]: (any) -> () } = {
		["more min than max meteors"] = function(c: any)
			c.SHOWER.MIN_METEORS = 6
		end,
		["unknown ore"] = function(c: any)
			c.NODES.ORE_BY_LEVEL = { "Iron", "Unobtainium" }
		end,
		["no ores"] = function(c: any)
			c.NODES.ORE_BY_LEVEL = {}
		end,
		["bad node size"] = function(c: any)
			c.NODES.SIZE = "Huge"
		end,
		["max spacing below min"] = function(c: any)
			c.SCHEDULE.MAX_CHANGES_BETWEEN = 2
		end,
		["chance above 1"] = function(c: any)
			c.SCHEDULE.SLOT_CHANCE = 1.5
		end,
		["warning not shorter than the gap"] = function(c: any)
			c.SHOWER.WARNING_SECONDS = c.SHOWER.MIN_IMPACT_GAP_SECONDS
		end,
		["first impact before its warning"] = function(c: any)
			c.SHOWER.FIRST_IMPACT_SECONDS = c.SHOWER.WARNING_SECONDS - 0.5
		end,
		["shower longer than a day"] = function(c: any)
			c.START_DELAY_SECONDS = dayLength
		end,
		["studio shower longer than a studio day"] = function(c: any)
			c.STUDIO_FAST.DURATION_SECONDS = studioDayLength
		end,
		["impacts don't fit"] = function(c: any)
			c.SHOWER.MAX_METEORS = 20
		end,
		["near tries above max tries"] = function(c: any)
			c.LANDING.NEAR_PLAYER_ATTEMPTS = c.LANDING.MAX_ATTEMPTS + 1
		end,
		["flat-only slope of 0"] = function(c: any)
			c.LANDING.MIN_GROUND_NORMAL_Y = 0
		end,
		["NaN radius"] = function(c: any)
			c.HAZARD.RADIUS_STUDS = 0 / 0
		end,
		["negative damage"] = function(c: any)
			c.HAZARD.PLAYER_DAMAGE = -1
		end,
		["empty notice"] = function(c: any)
			c.TEXT.ANNOUNCE = ""
		end,
		["zero lifetime"] = function(c: any)
			c.NODES.LIFETIME_SECONDS = 0
		end,
		["zero cap"] = function(c: any)
			c.NODES.MAX_ALIVE = 0
		end,
		["shower runs into the raid callout"] = function(c: any)
			c.START_DELAY_SECONDS = dayLength - callout - c.SHOWER.DURATION_SECONDS + 1
		end,
		["studio shower runs into the day change"] = function(c: any)
			c.STUDIO_FAST.START_DELAY_SECONDS = studioDayLength - calloutMin - c.STUDIO_FAST.DURATION_SECONDS + 0.5
		end,
		["negative player clearance"] = function(c: any)
			c.NODES.PLAYER_CLEARANCE_STUDS = -1
		end,
		["missing notice attributes"] = function(c: any)
			c.NOTICE = nil
		end,
		["missing section"] = function(c: any)
			c.LANDING = nil
		end,
	}
	for label, breakConfig in brokenConfigs do
		local copy = deepCopy(METEOR)
		breakConfig(copy)
		expect(
			#Rules.ValidateConfig(copy, knownOres, dayLength, studioDayLength, callout, calloutMin) > 0,
			`refuses config: {label}`
		)
	end
	expect(
		#Rules.ValidateConfig(nil, knownOres, dayLength, studioDayLength, callout, calloutMin) > 0,
		"refuses a missing config"
	)
	expect(METEOR.SHOWER.MIN_METEORS == 3 and METEOR.SHOWER.MAX_METEORS == 5, "three to five meteors")
	expect(METEOR.SHOWER.DURATION_SECONDS == 60, "over 60 seconds")
	expect(METEOR.SHOWER.WARNING_SECONDS == 2, "ring 2 s ahead")
	expect(METEOR.HAZARD.RADIUS_STUDS == 10, "10-stud circle")
	expect(METEOR.NODES.LIFETIME_SECONDS == 150, "nodes last 150 s")
	expect(METEOR.SCHEDULE.FIRST_DAY == 5 and METEOR.SCHEDULE.MIN_CHANGES_BETWEEN == 4, "from day 5, every 4+")

	-- The schedule, run against RaidCadenceRules exactly as RaidDirector records day changes.
	local function simulate(options: SimulationOptions): SimulationResult
		local schedule = options.schedule or SCHEDULE
		local maxDay = if options.infinite then INFINITE_MAX_DAY else NORMAL_MAX_DAY
		local raidFinalDay = if options.infinite then math.huge else NORMAL_MAX_DAY
		local state = Rules.NewScheduleState()
		local cycles = 0
		local raidedThrough = 0
		local day = options.startDay or 1
		local delivered = 0
		local announced: { [number]: boolean } = {}
		local result: SimulationResult = { showers = {}, firstEligibleChange = nil, finalDay = day, raidChanges = {} }
		for step = 1, options.changes do
			-- Rescues during the day make this change skip more days than was known at the last one.
			delivered += if options.rescuesBefore then options.rescuesBefore(step) else 0
			local previousDay = day
			day = math.min(maxDay, day + 1 + delivered)
			local raid: boolean
			cycles, raid, raidedThrough = RaidCadenceRules.RecordDayAdvance(
				previousDay,
				day,
				cycles,
				raidedThrough,
				NORMAL_START_DAY,
				RAID_SCHEDULE,
				raidFinalDay
			)
			if raid then
				result.raidChanges[cycles] = true
			end
			local decision: Rules.ScheduleDecision
			state, decision = Rules.OnDayChange(state, {
				change = cycles,
				day = day,
				dayAdvance = 1 + delivered,
				raidStarted = raid,
				raidSchedule = RAID_SCHEDULE,
				raidedThroughDay = raidedThrough,
				raidFinalDay = raidFinalDay,
				maxDay = maxDay,
				seed = options.seed,
			}, schedule)
			if decision.showerToday then
				expect(not raid, `never on a day change that starts a raid (change {cycles})`)
				expect(announced[cycles] == true, `announced the day before (change {cycles})`)
				expect(day >= schedule.FIRST_DAY, `not before day {schedule.FIRST_DAY} (day {day})`)
				expect(day < maxDay, "never on the final day")
				table.insert(result.showers, { change = cycles, day = day })
			else
				expect(
					announced[cycles] ~= true or raid or day >= maxDay,
					`an announced shower happens (change {cycles})`
				)
			end
			if decision.announceTomorrow then
				expect(
					not Rules.IsRaidChange(raidedThrough, day + 1 + delivered, RAID_SCHEDULE, raidFinalDay),
					"announced for a raid-free change"
				)
				announced[cycles + 1] = true
			end
			result.firstEligibleChange = state.firstEligibleChange
			result.finalDay = day
			if day >= maxDay then
				break
			end
		end
		return result
	end

	-- A shower forced at the maximum spacing moves one change later for each raid change in its way.
	local function raidsBetween(result: SimulationResult, fromChange: number, toChange: number): number
		local count = 0
		for change = fromChange + 1, toChange - 1 do
			if result.raidChanges[change] then
				count += 1
			end
		end
		return count
	end
	local function checkSpacing(result: SimulationResult, schedule: Rules.ScheduleConfig, label: string): ()
		for index = 2, #result.showers do
			local previous = result.showers[index - 1].change
			local current = result.showers[index].change
			local gap = current - previous
			local maxGap = schedule.MAX_CHANGES_BETWEEN + raidsBetween(result, previous, current)
			expect(
				gap >= schedule.MIN_CHANGES_BETWEEN,
				`{label}: at least {schedule.MIN_CHANGES_BETWEEN} changes apart`
			)
			expect(gap <= maxGap, `{label}: never more than {maxGap} changes apart (gap {gap})`)
		end
		local first = result.showers[1]
		local firstEligible = result.firstEligibleChange
		if first ~= nil and firstEligible ~= nil then
			expect(
				first.change - firstEligible
					<= schedule.MAX_CHANGES_BETWEEN
						- schedule.MIN_CHANGES_BETWEEN
						+ raidsBetween(result, firstEligible - 1, first.change),
				`{label}: the first shower comes soon after day {schedule.FIRST_DAY}`
			)
		end
	end

	for seed = 1, 12 do
		local normal = simulate({ seed = seed * 7919, changes = 200 })
		expect(normal.finalDay == NORMAL_MAX_DAY, "a normal run reaches day 100")
		expect(#normal.showers >= 8, `a normal run has showers (seed {seed}: {#normal.showers})`)
		checkSpacing(normal, SCHEDULE, `normal seed {seed}`)
		for _, shower in normal.showers do
			expect(not RAID_DAYS[shower.day], "with no rescues a shower never lands on a raid day")
		end
	end
	-- Astronaut skips: every change jumps 8 extra days, or rescues pile up during the run.
	for seed = 1, 6 do
		local skipping = simulate({
			seed = seed,
			changes = 200,
			rescuesBefore = function(step: number): number
				return if step == 1 then 8 else 0
			end,
		})
		expect(skipping.finalDay == NORMAL_MAX_DAY, "skipping still ends the run")
		checkSpacing(skipping, SCHEDULE, `jump-8 seed {seed}`)
		expect(#skipping.showers <= math.ceil(13 / SCHEDULE.MIN_CHANGES_BETWEEN), "skips can't add showers")
		local growing = simulate({
			seed = seed,
			changes = 200,
			rescuesBefore = function(step: number): number
				return if step % 5 == 0 and step <= 30 then 1 else 0
			end,
		})
		checkSpacing(growing, SCHEDULE, `growing rescues seed {seed}`)
	end
	-- Raids follow the day (fixed raid days, 2026-11-21), so a crew skipping 8 days a change hits
	-- different raid changes and can get different showers; both keep the spacing rules.
	for seed = 1, 6 do
		local plain = simulate({ seed = seed, changes = 120, startDay = 10, infinite = true })
		local skipping = simulate({
			seed = seed,
			changes = 120,
			startDay = 10,
			infinite = true,
			rescuesBefore = function(step: number): number
				return if step == 1 then 8 else 0
			end,
		})
		checkSpacing(plain, SCHEDULE, `plain infinite seed {seed}`)
		checkSpacing(skipping, SCHEDULE, `skipping infinite seed {seed}`)
		expect(#plain.showers >= math.floor(120 / (SCHEDULE.MAX_CHANGES_BETWEEN + 1)), "showers keep coming")
		expect(#plain.showers <= math.floor(120 / SCHEDULE.MIN_CHANGES_BETWEEN) + 1, "showers stay spaced")
	end
	-- Infinite runs keep showers past day 100 on the same rule.
	do
		local infinite = simulate({ seed = 42, changes = 80, startDay = 90, infinite = true })
		checkSpacing(infinite, SCHEDULE, "infinite")
		local pastHundred = 0
		for _, shower in infinite.showers do
			if shower.day > NORMAL_MAX_DAY then
				pastHundred += 1
			end
		end
		expect(pastHundred >= 5, "showers continue past day 100 in an infinite run")
	end
	-- Seeded: the same map seed gives the same showers; different seeds give different runs.
	do
		local first = simulate({ seed = 104729, changes = 200 })
		local again = simulate({ seed = 104729, changes = 200 })
		expect(sameShowers(first.showers, again.showers), "same seed, same showers")
		local differs = false
		for seed = 1, 10 do
			if not sameShowers(first.showers, simulate({ seed = seed, changes = 200 }).showers) then
				differs = true
				break
			end
		end
		expect(differs, "different seeds give different showers")
		expect(
			Rules.RollSlot(5, "MeteorShower", 9, 0.5) == Rules.RollSlot(5, "MeteorShower", 9, 0.5),
			"a slot's roll is fixed"
		)
		expect(Rules.RollSlot(5, "MeteorShower", 9, 1) and not Rules.RollSlot(5, "MeteorShower", 9, 0), "roll ends")
	end
	-- Chance 1: every allowed change at the minimum spacing; chance 0: only the forced maximum.
	do
		local always = table.clone(SCHEDULE) :: any
		always.SLOT_CHANCE = 1
		local everySlot = simulate({ seed = 3, changes = 60, startDay = 10, infinite = true, schedule = always })
		for index = 2, #everySlot.showers do
			-- At the minimum spacing, or one change later when that change starts a raid (raid days are
			-- never back to back without rescues).
			local minimumChange = everySlot.showers[index - 1].change + SCHEDULE.MIN_CHANGES_BETWEEN
			local expected = if everySlot.raidChanges[minimumChange] then minimumChange + 1 else minimumChange
			expect(everySlot.showers[index].change == expected, "chance 1 showers at the minimum spacing")
		end
		local never = table.clone(SCHEDULE) :: any
		never.SLOT_CHANCE = 0
		local forcedOnly = simulate({ seed = 3, changes = 60, startDay = 10, infinite = true, schedule = never })
		expect(#forcedOnly.showers >= 5, "forced showers still come with chance 0")
		for index = 2, #forcedOnly.showers do
			-- Forced at the maximum spacing, or one change later when that change starts a raid.
			local maximumChange = forcedOnly.showers[index - 1].change + SCHEDULE.MAX_CHANGES_BETWEEN
			local expected = if forcedOnly.raidChanges[maximumChange] then maximumChange + 1 else maximumChange
			expect(forcedOnly.showers[index].change == expected, "chance 0 showers at the maximum spacing")
		end
	end
	-- Hand-built steps: the announcement, a raid on an announced change, a skipped change, a new run.
	-- A raid on every odd day (from day 3) keeps these steps' raid changes where they were.
	do
		local oddDays: { number } = {}
		for raidDay = 3, 99, 2 do
			table.insert(oddDays, raidDay)
		end
		local oddSchedule = { FIXED_DAYS = oddDays, REPEAT_AFTER_DAY = 99, REPEAT_EVERY_DAYS = 2 }
		local function input(change: number, day: number, raid: boolean): Rules.DayChange
			return {
				change = change,
				day = day,
				dayAdvance = 1,
				raidStarted = raid,
				raidSchedule = oddSchedule,
				-- Every raid through today is held, so tomorrow raids only on its own raid day.
				raidedThroughDay = day,
				raidFinalDay = 100,
				maxDay = 100,
				seed = 1,
			}
		end
		local always = table.clone(SCHEDULE) :: any
		always.SLOT_CHANCE = 1
		local state = Rules.NewScheduleState()
		local decision: Rules.ScheduleDecision
		state, decision = Rules.OnDayChange(state, input(2, 3, true), always)
		expect(not decision.announceTomorrow and decision.reason == "TooEarly", "day 4 is too early")
		state, decision = Rules.OnDayChange(state, input(3, 4, false), always)
		expect(not decision.announceTomorrow and decision.reason == "RaidTomorrow", "no shower on a raid change")
		state, decision = Rules.OnDayChange(state, input(4, 5, true), always)
		expect(decision.announceTomorrow and state.announcedChange == 5, "announced on day 5 for day 6")
		local announcedState = table.clone(state)
		local showerState, onDay = Rules.OnDayChange(announcedState, input(5, 6, false), always)
		expect(onDay.showerToday, "the announced change is a shower day")
		expect(announcedState.announcedChange == 5, "the input state is not changed")
		local _, tooSoon = Rules.OnDayChange(showerState, input(6, 7, true), always)
		expect(tooSoon.reason == "Spacing", "the next allowed change is too soon after a shower")
		local _, raided = Rules.OnDayChange(announcedState, input(5, 6, true), always)
		expect(not raided.showerToday, "a raid on the announced change drops the shower")
		local skippedState, skipped = Rules.OnDayChange(announcedState, input(7, 8, false), always)
		expect(not skipped.showerToday and skippedState.announcedChange == nil, "a skipped change drops the shower")
		expect(skipped.reason == "RaidTomorrow", "the next change after a skip is still checked")
		local newRun = { announcedChange = nil, lastShowerChange = 31, firstEligibleChange = 5 }
		local resetState, reset = Rules.OnDayChange(newRun, input(1, 2, false), always)
		expect(reset.reason == "RaidTomorrow" and resetState.lastShowerChange == nil, "a new run starts over")
		local badState, bad = Rules.OnDayChange(announcedState, input(0 / 0, 6, false), always)
		expect(
			bad.reason == "BadInput" and not bad.showerToday and badState.announcedChange == nil,
			"bad input is refused"
		)
		local _, late = Rules.OnDayChange(Rules.NewScheduleState(), input(97, 98, false), always)
		expect(late.reason == "RaidTomorrow", "day 99 is a raid day here")
		local _, ends = Rules.OnDayChange(Rules.NewScheduleState(), input(99, 99, true), always)
		expect(ends.reason == "RunEnds", "no shower on the winning day")
	end

	-- Start gates: a shower never starts (or continues) during a raid, a cinematic, the run's
	-- opening or Life Support Critical. A raid also pauses the day clock; the schedule counts day
	-- changes, not time, so the pause can't move a shower.
	local clear: Rules.StartGates =
		{ runActive = true, openingComplete = true, raidBusy = false, cinematic = false, critical = false }
	expect(Rules.GetStartBlocker(clear) == nil, "clear gates start a shower")
	local gates: { [string]: (Rules.StartGates) -> () } = {
		RunNotActive = function(g: Rules.StartGates)
			g.runActive = false
		end,
		Opening = function(g: Rules.StartGates)
			g.openingComplete = false
		end,
		Raid = function(g: Rules.StartGates)
			g.raidBusy = true
		end,
		Cinematic = function(g: Rules.StartGates)
			g.cinematic = true
		end,
		Critical = function(g: Rules.StartGates)
			g.critical = true
		end,
	}
	for reason, close in gates do
		local closed = table.clone(clear)
		close(closed)
		expect(Rules.GetStartBlocker(closed) == reason, `blocked by {reason}`)
	end

	-- Meteor count and impact times, for the real and the Studio fast-mode timings.
	for _, timing in { METEOR.SHOWER :: any, METEOR.STUDIO_FAST :: any } do
		for seed = 1, 40 do
			local random = Random.new(seed)
			local count = Rules.ChooseMeteorCount(random, METEOR.SHOWER.MIN_METEORS, METEOR.SHOWER.MAX_METEORS)
			expect(count >= 3 and count <= 5 and count % 1 == 0, "three to five meteors")
			local times = Rules.PlanImpactTimes(
				random,
				count,
				timing.DURATION_SECONDS,
				timing.FIRST_IMPACT_SECONDS,
				timing.MIN_IMPACT_GAP_SECONDS
			)
			expect(#times == count, "one impact per meteor")
			expect(times[1] >= timing.FIRST_IMPACT_SECONDS, "the first ring shows after the start")
			expect(times[#times] < timing.DURATION_SECONDS, "every meteor lands within the shower")
			for index = 2, #times do
				expect(times[index] - times[index - 1] >= timing.MIN_IMPACT_GAP_SECONDS - 1e-9, "impacts spaced")
			end
		end
	end
	expect(#Rules.PlanImpactTimes(Random.new(1), 0, 60, 5, 6) == 0, "no meteors, no impacts")
	do
		local a = Rules.PlanImpactTimes(Random.new(9), 4, 60, 5, 6)
		local b = Rules.PlanImpactTimes(Random.new(9), 4, 60, 5, 6)
		expect(a[1] == b[1] and a[4] == b[4], "the same seed plans the same times")
		local facing = Rules.ChooseFacing(Random.new(4))
		expect(math.abs(facing.Magnitude - 1) < 1e-9 and facing.Y == 0, "facing is a flat unit direction")
	end

	-- Landing points.
	local function context(overrides: { [string]: any }?): Rules.LandingContext
		local value: Rules.LandingContext = {
			center = Vector3.new(0, 0, 0),
			bubbleRadius = 48,
			boundaryCenter = Vector3.new(0, 0, 0),
			boundaryRadius = 256,
			sites = { { position = Vector3.new(-150, 0, 0), radius = 20 } },
			others = {},
			anchors = {},
		}
		if overrides then
			for key, entry in overrides do
				(value :: any)[key] = entry
			end
		end
		return value
	end
	local base = context()
	local inner = 48 + LANDING.BUBBLE_MARGIN_STUDS
	local outer = 256 - LANDING.BOUNDARY_INSET_STUDS
	expect(Rules.CheckLandingPoint(Vector3.new(inner - 0.01, 0, 0), base, LANDING) == "InsideAir", "inside the margin")
	expect(Rules.CheckLandingPoint(Vector3.new(inner, 0, 0), base, LANDING) == nil, "the margin's edge is outside air")
	expect(Rules.CheckLandingPoint(Vector3.new(0, 999, inner), base, LANDING) == nil, "height is ignored")
	expect(Rules.CheckLandingPoint(Vector3.new(outer, 0, 0), base, LANDING) == nil, "the inset's edge is inside")
	expect(
		Rules.CheckLandingPoint(Vector3.new(outer + 0.01, 0, 0), base, LANDING) == "OutsideBoundary",
		"past the boundary inset"
	)
	local siteEdge = 20 + LANDING.POI_CLEARANCE_STUDS
	expect(
		Rules.CheckLandingPoint(Vector3.new(-150 + siteEdge - 0.01, 0, 0), base, LANDING) == "NearSite",
		"too near a site"
	)
	expect(Rules.CheckLandingPoint(Vector3.new(-150 + siteEdge, 0, 0), base, LANDING) == nil, "a site's clearance edge")
	local spaced = context({ others = { Vector3.new(100, 0, 0) } })
	expect(
		Rules.CheckLandingPoint(Vector3.new(100 + LANDING.SPACING_STUDS - 0.01, 0, 0), spaced, LANDING) == "NearMeteor",
		"too near another meteor"
	)
	expect(Rules.CheckLandingPoint(Vector3.new(100 + LANDING.SPACING_STUDS, 0, 0), spaced, LANDING) == nil, "spaced")
	local smallBubble = context({ bubbleRadius = 10 })
	expect(
		Rules.CheckLandingPoint(Vector3.new(LANDING.GENERATOR_CLEARANCE_STUDS - 1, 0, 0), smallBubble, LANDING)
			== "NearGenerator",
		"too near the generator"
	)
	expect(Rules.CheckLandingPoint(Vector3.new(0 / 0, 0, 100), base, LANDING) == "NotFinite", "NaN point")
	expect(Rules.CheckLandingPoint(Vector3.new(math.huge, 0, 100), base, LANDING) == "NotFinite", "infinite point")

	local function flatGround(height: number): (number, number) -> Rules.GroundHit?
		return function(x: number, z: number): Rules.GroundHit?
			return { position = Vector3.new(x, height, z), normal = Vector3.new(0, 2, 0), terrain = true }
		end
	end
	for seed = 1, 20 do
		local position, normal, attempts, reason = Rules.ChooseLanding(Random.new(seed), base, LANDING, flatGround(7))
		expect(position ~= nil and normal ~= nil and reason == "", `lands on flat terrain (seed {seed})`)
		local landed = position :: Vector3
		expect(landed.Y == 7 and Rules.CheckLandingPoint(landed, base, LANDING) == nil, "a valid grounded point")
		expect(math.abs((normal :: Vector3).Magnitude - 1) < 1e-9, "a unit normal")
		expect(attempts >= 1 and attempts <= LANDING.MAX_ATTEMPTS, "within the try budget")
	end
	-- Near a crew member when possible, anywhere valid otherwise.
	local anchor = Vector3.new(150, 0, 0)
	for seed = 1, 20 do
		local nearContext = context({ anchors = { anchor } })
		local position, _, attempts = Rules.ChooseLanding(Random.new(seed), nearContext, LANDING, flatGround(0))
		expect(position ~= nil and attempts <= LANDING.NEAR_PLAYER_ATTEMPTS, "an early try near the crew member")
		expect(
			Rules.HorizontalDistance(position :: Vector3, anchor) <= LANDING.NEAR_PLAYER_MAX_STUDS + 1e-9,
			"lands within range of the crew member"
		)
		local homeContext = context({ anchors = { Vector3.new(0, 0, 0) } })
		local fallback, _, fallbackAttempts = Rules.ChooseLanding(Random.new(seed), homeContext, LANDING, flatGround(0))
		expect(
			fallback ~= nil and fallbackAttempts > LANDING.NEAR_PLAYER_ATTEMPTS,
			"a crew member in the air falls back to anywhere valid"
		)
	end
	-- Several meteors in one shower keep their spacing.
	do
		local chosen: { Vector3 } = {}
		local random = Random.new(77)
		for _ = 1, 5 do
			local position = Rules.ChooseLanding(random, context({ others = chosen }), LANDING, flatGround(0))
			expect(position ~= nil, "five spaced meteors fit")
			table.insert(chosen, position :: Vector3)
		end
		for i = 1, #chosen do
			for j = i + 1, #chosen do
				expect(Rules.HorizontalDistance(chosen[i], chosen[j]) >= LANDING.SPACING_STUDS, "meteors spaced")
			end
		end
	end
	-- A missing, non-finite, failing, non-terrain or steep raycast gives up after the bounded tries.
	local badGrounds: { [string]: (number, number) -> Rules.GroundHit? } = {
		NoGround = function(_x: number, _z: number): Rules.GroundHit?
			return nil
		end,
		BadGround = function(x: number, z: number): Rules.GroundHit?
			return { position = Vector3.new(x, 0 / 0, z), normal = Vector3.new(0, 1, 0), terrain = true }
		end,
		NotTerrain = function(x: number, z: number): Rules.GroundHit?
			return { position = Vector3.new(x, 0, z), normal = Vector3.new(0, 1, 0), terrain = false }
		end,
		Steep = function(x: number, z: number): Rules.GroundHit?
			return { position = Vector3.new(x, 0, z), normal = Vector3.new(1, 0.3, 0), terrain = true }
		end,
	}
	-- No sites, so every sampled point passes the flat rules and the raycast decides.
	local open = context({ sites = {} })
	for expected, ground in badGrounds do
		local calls = 0
		local position, normal, attempts, reason = Rules.ChooseLanding(
			Random.new(5),
			open,
			LANDING,
			function(x: number, z: number): Rules.GroundHit?
				calls += 1
				return ground(x, z)
			end
		)
		expect(position == nil and normal == nil, `skips the meteor on {expected}`)
		expect(reason == expected, `reports {expected} (got {reason})`)
		expect(attempts == LANDING.MAX_ATTEMPTS and calls <= LANDING.MAX_ATTEMPTS, `bounded tries on {expected}`)
	end
	do
		local position, _, _, reason = Rules.ChooseLanding(
			Random.new(5),
			open,
			LANDING,
			function(_x: number, _z: number): Rules.GroundHit?
				error("raycast failed")
			end
		)
		expect(position == nil and reason == "NoGround", "a raycast error never escapes")
		local blocked, _, _, blockedReason = Rules.ChooseLanding(
			Random.new(5),
			open,
			LANDING,
			flatGround(0),
			function(_position: Vector3): boolean
				return false
			end
		)
		expect(blocked == nil and blockedReason == "NodeBlocked", "a refused node placement skips the point")
		local throwing, _, _, throwingReason = Rules.ChooseLanding(
			Random.new(5),
			open,
			LANDING,
			flatGround(0),
			function(_position: Vector3): boolean
				error("placement check failed")
			end
		)
		expect(throwing == nil and throwingReason == "NodeBlocked", "a placement check error never escapes")
		local noRoom, _, noRoomAttempts, noRoomReason =
			Rules.ChooseLanding(Random.new(5), context({ boundaryRadius = 70 }), LANDING, flatGround(0))
		expect(noRoom == nil and noRoomReason == "NoRoom" and noRoomAttempts == 1, "no ring between air and wall")
	end

	-- Near-player landings are spread over the ring's area, not bunched at the player's feet.
	do
		local nearContext = context({ anchors = { Vector3.new(150, 0, 0) } })
		local random = Random.new(2024)
		local samples, close, total = 4000, 0, 0
		for _ = 1, samples do
			local point = Rules.SampleCandidate(random, nearContext, LANDING, 1) :: Vector3
			local distance = Rules.HorizontalDistance(point, Vector3.new(150, 0, 0))
			expect(distance <= LANDING.NEAR_PLAYER_MAX_STUDS + 1e-9, "a near landing stays in range")
			if distance <= METEOR.HAZARD.RADIUS_STUDS then
				close += 1
			end
			total += distance
		end
		-- Area-uniform: (10/60)^2, about 3 %, land within the damage radius (a uniform distance gave 17 %).
		expect(close / samples < 0.06, `few landings on the player's feet ({close} of {samples})`)
		expect(total / samples > LANDING.NEAR_PLAYER_MAX_STUDS * 0.6, "the mean distance is two thirds of the range")
	end

	-- The cut-off before the raid callout (Studio fast mode keeps only the callout's minimum).
	do
		expect(Rules.GetRaidClearance(false, callout, calloutMin) == callout, "a normal day keeps the callout clear")
		expect(Rules.GetRaidClearance(true, callout, calloutMin) == calloutMin, "fast mode keeps the day change clear")
		local dayEnd = 1000
		local cutoff = Rules.GetCutoff(dayEnd, callout)
		expect(cutoff == dayEnd - callout, "the cut-off is the day's end less the callout")
		expect(Rules.GetCutoff(0, callout) == nil, "no cut-off while the day is paused (DayEndsAt 0)")
		expect(Rules.GetCutoff(0 / 0, callout) == nil and Rules.GetCutoff(nil, callout) == nil, "a bad DayEndsAt")
		local duration = METEOR.SHOWER.DURATION_SECONDS
		local latest = (cutoff :: number) - duration
		expect(Rules.GetStartWindow(latest, cutoff, duration) == "Open", "the latest start is still open")
		expect(Rules.GetStartWindow(latest + 0.01, cutoff, duration) == "Closed", "a later start is missed")
		expect(Rules.GetStartWindow(latest, nil, duration) == "Unknown", "unknown while the day is paused")
		-- A day that starts now: the configured delay leaves room for blocked retries.
		local dayStart = dayEnd - dayLength
		local slack = latest - (dayStart + METEOR.START_DELAY_SECONDS)
		expect(slack >= METEOR.START_RETRY_SECONDS, `a blocked start can retry before the cut-off ({slack} s)`)
		expect(
			Rules.GetStartWindow(dayStart + METEOR.START_DELAY_SECONDS, cutoff, duration) == "Open",
			"a start on time is open"
		)
		local fastCutoff = Rules.GetCutoff(dayEnd, Rules.GetRaidClearance(true, callout, calloutMin)) :: number
		local fast = METEOR.STUDIO_FAST
		expect(
			Rules.GetStartWindow(dayEnd - studioDayLength + fast.START_DELAY_SECONDS, fastCutoff, fast.DURATION_SECONDS)
				== "Open",
			"a fast-mode start on time is open"
		)
		-- Per meteor: nothing lands after the cut-off.
		expect(Rules.ImpactFits((cutoff :: number) - 0.01, cutoff), "an impact before the cut-off lands")
		expect(Rules.ImpactFits(cutoff :: number, cutoff), "an impact at the cut-off lands")
		expect(not Rules.ImpactFits((cutoff :: number) + 0.01, cutoff), "an impact after the cut-off is dropped")
		expect(not Rules.ImpactFits(500, nil), "no impact while the day isn't counting")
		expect(not Rules.ImpactFits(0 / 0, cutoff), "a NaN impact time is dropped")
	end

	-- Node spot: deposit keep-outs and living crew members (footprint plus the margin).
	do
		local deposits: { Rules.Site } = { { position = Vector3.new(200, 0, 0), radius = 20 } }
		local playerClearance = 3 + METEOR.NODES.PLAYER_CLEARANCE_STUDS
		local players = { Vector3.new(100, 5, 0) }
		expect(Rules.CheckNodeSpot(Vector3.new(180, 0, 0), deposits, {}, 0) == nil, "the keep-out's edge")
		expect(
			Rules.CheckNodeSpot(Vector3.new(180.5, 0, 0), deposits, {}, 0) == "NearDeposit",
			"inside a used-up deposit's keep-out"
		)
		expect(
			Rules.CheckNodeSpot(Vector3.new(100 + playerClearance - 0.01, 0, 0), deposits, players, playerClearance)
				== "NearPlayer",
			"no node around a player's legs"
		)
		expect(
			Rules.CheckNodeSpot(Vector3.new(100 + playerClearance, 0, 0), deposits, players, playerClearance) == nil,
			"a node just clear of the player"
		)
		expect(
			Rules.CheckNodeSpot(Vector3.new(100, 0, 0), deposits, { Vector3.new(0 / 0, 0, 0) }, playerClearance) == nil,
			"a NaN position is ignored"
		)
		expect(Rules.CheckNodeSpot(Vector3.new(0 / 0, 0, 0), deposits, {}, 0) == "NotFinite", "a NaN spot")
	end

	-- A failing shower body is reported and the clean-up still runs.
	do
		local failures: { string } = {}
		local finished = 0
		local ok = Rules.RunGuarded(function(): ()
			error("boom in a shower")
		end, function(failure: string): ()
			table.insert(failures, failure)
		end)
		finished += 1
		expect(not ok and #failures == 1, "an error is caught once")
		expect(string.find(failures[1], "boom in a shower", 1, true) ~= nil, "the error text is kept")
		expect(finished == 1, "the caller goes on to finish the shower")
		local ran = false
		local clean = Rules.RunGuarded(function(): ()
			ran = true
		end, function(_failure: string): ()
			table.insert(failures, "unexpected")
		end)
		expect(clean and ran and #failures == 1, "a clean body runs once with no report")
	end

	-- Damage: the circle's edge, the height limit, protected states and the cause attribute.
	local impact = Vector3.new(100, 10, 0)
	local radius = METEOR.HAZARD.RADIUS_STUDS
	local tolerance = METEOR.HAZARD.HEIGHT_TOLERANCE_STUDS
	expect(Rules.IsInBlast(impact, Vector3.new(100 + radius, 10, 0), radius, tolerance), "the edge is inside")
	expect(not Rules.IsInBlast(impact, Vector3.new(100 + radius + 0.01, 10, 0), radius, tolerance), "past the edge")
	expect(Rules.IsInBlast(impact, Vector3.new(100, 10 + tolerance, 0), radius, tolerance), "at the height limit")
	expect(not Rules.IsInBlast(impact, Vector3.new(100, 10 + tolerance + 0.1, 0), radius, tolerance), "too high")
	expect(not Rules.IsInBlast(impact, Vector3.new(0 / 0, 10, 0), radius, tolerance), "NaN target")
	expect(not Rules.IsInBlast(Vector3.new(0 / 0, 0, 0), impact, radius, tolerance), "NaN impact")
	expect(Rules.ShouldHurtPlayer(true, true, 100), "a damageable player in the circle is hurt")
	expect(not Rules.ShouldHurtPlayer(false, true, 100), "protected (opening, cinematic, dead) is not hurt")
	expect(not Rules.ShouldHurtPlayer(true, false, 100), "outside the circle is not hurt")
	expect(not Rules.ShouldHurtPlayer(true, true, 0), "a dead humanoid is not hurt again")
	do
		local log: { string } = {}
		local player: any = {
			SetAttribute = function(_self: any, name: string, value: any): ()
				table.insert(log, `attr:{name}={tostring(value)}`)
			end,
		}
		local humanoid: any = {
			TakeDamage = function(_self: any, amount: number): ()
				table.insert(log, `damage:{amount}`)
			end,
		}
		Rules.HurtPlayer(
			player,
			humanoid,
			METEOR.HAZARD.PLAYER_DAMAGE,
			AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE,
			METEOR.HAZARD.DAMAGE_CAUSE
		)
		expect(
			#log == 2
				and log[1] == `attr:{AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE}=Meteor`
				and log[2] == "damage:35",
			"the cause is tagged just before the damage"
		)
		expect(AnalyticsBuckets.DeathCause(METEOR.HAZARD.DAMAGE_CAUSE) == "Meteor", "deaths report Meteor")
	end

	-- Node lifetime and cap.
	do
		local ledger = Rules.NewNodeLedger()
		local maxAlive = METEOR.NODES.MAX_ALIVE
		local lifetime = METEOR.NODES.LIFETIME_SECONDS
		for index = 1, maxAlive do
			expect(
				Rules.AddNode(ledger, `n{index}`, Vector3.new(index, 0, 0), 100, lifetime, maxAlive),
				"under the cap"
			)
		end
		expect(not Rules.CanAddNode(ledger, maxAlive), "the cap is reached")
		expect(not Rules.AddNode(ledger, "extra", Vector3.zero, 100, lifetime, maxAlive), "no node past the cap")
		expect(Rules.RemoveNode(ledger, "n1") and Rules.CanAddNode(ledger, maxAlive), "a mined node frees a slot")
		expect(not Rules.RemoveNode(ledger, "n1"), "removing twice does nothing")
		expect(not Rules.AddNode(ledger, "n2", Vector3.zero, 100, lifetime, maxAlive), "ids are unique")
		expect(not Rules.AddNode(ledger, "", Vector3.zero, 100, lifetime, maxAlive), "an empty id is refused")
		expect(Rules.AddNode(ledger, "late", Vector3.zero, 130, lifetime, maxAlive), "a later node")
		expect(ledger.count == maxAlive and #Rules.GetNodePositions(ledger) == maxAlive, "count matches")
		expect(not Rules.IsExpired(ledger, "n2", 100 + lifetime - 0.01), "alive before its lifetime")
		expect(Rules.IsExpired(ledger, "n2", 100 + lifetime), "gone at its lifetime, mined or not")
		expect(not Rules.IsExpired(ledger, "missing", 1e9), "an unknown node never expires")
		local expired = Rules.GetExpired(ledger, 100 + lifetime)
		expect(#expired == maxAlive - 1 and expired[1] == "n2", "every early node expires, sorted")
		expect(#Rules.GetExpired(ledger, 130 + lifetime) == maxAlive, "the late node expires later")
	end

	-- The node's ore follows the generator level, and each is a material of a recipe at that level.
	-- With the Crashed Probe on, the Flare moves to level 1, so level 2's Rosalite is the level-1
	-- Flare's material (Rosalite is reliable only from the level-2 region).
	local oreByLevel = METEOR.NODES.ORE_BY_LEVEL
	expect(Rules.GetNodeOre(oreByLevel, 1) == "Iron", "level 1 Iron")
	expect(Rules.GetNodeOre(oreByLevel, 2) == "Rosalite", "level 2 Rosalite (the Flare, the level-2 region's ore)")
	expect(Rules.GetNodeOre(oreByLevel, 3) == "Veridite", "level 3 Veridite (Med Gel)")
	expect(Rules.GetNodeOre(oreByLevel, 4) == "Lunacite", "level 4 Lunacite")
	expect(Rules.GetNodeOre(oreByLevel, 5) == "Crimsonite", "level 5 Crimsonite")
	expect(Rules.GetNodeOre(oreByLevel, 0) == "Iron", "level 0 uses level 1")
	expect(Rules.GetNodeOre(oreByLevel, 9) == "Crimsonite", "past the table uses the last")
	expect(Rules.GetNodeOre(oreByLevel, 0 / 0) == "Iron", "NaN level uses level 1")
	expect(Rules.GetNodeOre(oreByLevel, 2.7) == "Rosalite", "a fractional level rounds down")
	expect(Rules.GetNodeOre({}, 3) == nil, "no table, no ore")
	local recipes = GameConfig.CRAFTING.RECIPES :: any
	local probeOn = GameConfig.CRASHED_PROBE.ENABLED
	for level, ore in oreByLevel do
		local recipeLevel = if probeOn and ore == "Rosalite" then 1 else level
		local used = false
		for _, recipe in recipes do
			if
				recipe.requiredShieldLevel == recipeLevel
				and type(recipe.costs) == "table"
				and (recipe.costs[ore] or 0) > 0
			then
				used = true
			end
		end
		expect(used, `{ore} is used by a level-{recipeLevel} recipe`)
		expect(knownOres[ore] ~= nil, `{ore} is a mined resource`)
	end

	return { casesTested = checks }
end

return MeteorShowerRulesTests
