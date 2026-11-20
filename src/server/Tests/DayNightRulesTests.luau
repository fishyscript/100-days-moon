--!strict

-- Day and night, step 1 (docs/specs/day-night.md): the sun's path and the darkness through a
-- day with no raid, a raid day, a raid night and the dawn after it, in normal and Studio
-- fast-mode day lengths; continuity at every phase boundary (the sky only moves forward and
-- never jumps); late joiners; and config validation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.DayNightRules)

local DayNightRulesTests = {}

local DAY_NIGHT = GameConfig.WORLD_LIGHTING.DAY_NIGHT
local CONFIG: Rules.Config = Rules.BuildConfig(
	DAY_NIGHT :: any,
	AmbienceConfig.MOOD.DUSK_SECONDS,
	AmbienceConfig.MOOD.DUSK_MAX_DAY_FRACTION,
	GameConfig.RAIDS.WARNING.CALLOUT_SECONDS
)
local NORMAL_DAY = GameConfig.RUN.DAY_LENGTH_SECONDS
local FAST_DAY = GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS
local BANNER_SECONDS = GameConfig.HUD.DAY_TRANSITION_FADE_IN_SECONDS
	+ GameConfig.HUD.DAY_TRANSITION_TICK_SECONDS
	+ GameConfig.HUD.DAY_TRANSITION_HOLD_SECONDS
	+ GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS
local STEP = 0.05
-- The fastest legitimate sky motion is the short night's time-lapse (about 14 hours in one
-- banner); anything faster than this per step is a jump.
local MAX_CLOCK_STEP_HOURS = 0.5
local MAX_DARKNESS_STEP = 0.08
local EPSILON = 1e-6

type Snapshot = Rules.Snapshot
type Result = Rules.Result

local function forwardHours(from: number, to: number): number
	return (to - from) % 24
end

local function near(a: number, b: number, tolerance: number?): boolean
	return math.abs(a - b) <= (tolerance or 1e-4)
end

local function nearClock(a: number, b: number, tolerance: number?): boolean
	local difference = math.abs((a - b) % 24)
	return math.min(difference, 24 - difference) <= (tolerance or 1e-4)
end

function DayNightRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[DayNightRulesTests] {label}`)
	end

	-- A counting day that started at dayStart, with its banner and raid state.
	local function countingSnapshot(
		now: number,
		dayLength: number,
		dayStart: number,
		raidNext: boolean,
		bannerSeconds: number?
	): Snapshot
		return {
			now = now,
			dayLength = dayLength,
			dayEndsAt = dayStart + dayLength,
			dayRemaining = nil,
			transitionEndsAt = dayStart + (bannerSeconds or BANNER_SECONDS),
			raidNext = raidNext,
			raidNight = false,
			raidNightChangedAt = 0,
		}
	end

	-- Evaluates every STEP from `from` to `to` and checks the sky only moves forward, never
	-- jumps, and stays in range. Returns the results in order.
	local function sweep(label: string, from: number, to: number, snapshotAt: (number) -> Snapshot): { Result }
		local results: { Result } = {}
		local previous: Result? = nil
		local steps = math.floor((to - from) / STEP + 0.5)
		for index = 0, steps do
			local now = math.min(to, from + index * STEP)
			local value = Rules.Evaluate(CONFIG, snapshotAt(now))
			check(value.clock >= 0 and value.clock < 24, `{label}: clock in range at {now}`)
			check(value.darkness >= 0 and value.darkness <= 1, `{label}: darkness in range at {now}`)
			local last = previous
			if last ~= nil then
				local moved = forwardHours(last.clock, value.clock)
				check(
					moved <= MAX_CLOCK_STEP_HOURS or moved >= 24 - EPSILON,
					`{label}: sun jumped or ran back {moved} h ({last.phase} -> {value.phase}) at {now}`
				)
				check(
					math.abs(value.darkness - last.darkness) <= MAX_DARKNESS_STEP,
					`{label}: darkness jumped {last.darkness} -> {value.darkness} ({last.phase} -> {value.phase}) at {now}`
				)
			end
			table.insert(results, value)
			previous = value
		end
		return results
	end

	local function phases(results: { Result }): { string }
		local order: { string } = {}
		for _, value in results do
			if order[#order] ~= value.phase then
				table.insert(order, value.phase)
			end
		end
		return order
	end

	local function samePhases(actual: { string }, expected: { string }): boolean
		if #actual ~= #expected then
			return false
		end
		for index, phase in expected do
			if actual[index] ~= phase then
				return false
			end
		end
		return true
	end

	-- Config
	check(Rules.Validate(CONFIG) == nil, `real config validates: {tostring(Rules.Validate(CONFIG))}`)
	check(DAY_NIGHT.ENABLED == true, "day and night is switched on")
	local function invalid(change: { [string]: any }, label: string): ()
		local copy = table.clone(CONFIG) :: any
		for key, value in change do
			copy[key] = value
		end
		check(Rules.Validate(copy) ~= nil, `rejects {label}`)
	end
	invalid({ DAY_START_CLOCK = 17 }, "a day that starts at its dusk")
	invalid({ SUNSET_CLOCK = 24 }, "a clock of 24")
	invalid({ NIGHT_CLOCK = 0 / 0 }, "a NaN night clock")
	invalid({ SHORT_NIGHT_DARKNESS = 1.5 }, "darkness above 1")
	invalid({ DAWN_SECONDS = 0 }, "a zero dawn")
	invalid({ RAID_DUSK_SECONDS = CONFIG.DUSK_SECONDS - 1 }, "a raid dusk shorter than dusk")
	invalid({ RAID_DUSK_MAX_DAY_FRACTION = 1 }, "a raid dusk fraction of 1")
	invalid({ NIGHT_CLOCK = 12 }, "a night clock in the daylight hours")
	check(Rules.Validate(table.clone(CONFIG) :: any) == nil, "a night clock of 0 is fine")
	local lateNight = table.clone(CONFIG) :: any
	lateNight.NIGHT_CLOCK = 21
	check(Rules.Validate(lateNight) == nil, "a night clock after sunset is fine")
	check(
		Rules.ValidatePresentation(DAY_NIGHT :: any) == nil,
		`real presentation config validates: {tostring(Rules.ValidatePresentation(DAY_NIGHT :: any))}`
	)
	local function invalidPresentation(key: string, value: any): ()
		local copy = table.clone(DAY_NIGHT) :: any
		copy[key] = value
		check(Rules.ValidatePresentation(copy) ~= nil, `rejects presentation {key} = {tostring(value)}`)
	end
	invalidPresentation("STEP_SECONDS", 0)
	invalidPresentation("MAX_CLOCK_RATE_HOURS_PER_SECOND", 0 / 0)
	invalidPresentation("NIGHT", { ambient = 1, outdoorAmbient = 1, brightness = -1 })
	invalidPresentation("NIGHT", false)

	for _, dayLength in { NORMAL_DAY, FAST_DAY } do
		local label = `{dayLength} s day`
		local dusk = Rules.DuskWindow(CONFIG, dayLength)
		local raidDusk = Rules.RaidDuskWindow(CONFIG, dayLength)
		check(raidDusk >= dusk, `{label}: the raid dusk starts no later than dusk`)
		if dayLength == NORMAL_DAY then
			check(near(dusk, 15), "120 s day: the dusk window matches the mood grade's 15 s")
			check(near(raidDusk, 30), "120 s day: the raid dusk lasts the 30 s callout")
		end

		-- A day with no raid next: short night through the banner, day, dusk, and on into the
		-- next day's short night without a jump.
		local dayStart = 1000
		local nextStart = dayStart + dayLength
		local plain = sweep(`{label} plain day`, dayStart, nextStart - STEP, function(now: number): Snapshot
			return countingSnapshot(now, dayLength, dayStart, false)
		end)
		check(
			samePhases(phases(plain), { "ShortNight", "Day", "Dusk" }),
			`{label}: a plain day goes short night, day, dusk ({table.concat(phases(plain), ", ")})`
		)
		local first = plain[1]
		check(nearClock(first.clock, CONFIG.SUNSET_CLOCK), `{label}: the day change starts at sunset`)
		check(near(first.darkness, CONFIG.DUSK_DARKNESS), `{label}: the short night starts from dusk's darkness`)
		local peak = 0
		for _, value in plain do
			if value.phase == "ShortNight" then
				peak = math.max(peak, value.darkness)
			end
		end
		check(near(peak, CONFIG.SHORT_NIGHT_DARKNESS, 0.01), `{label}: the short night peaks at its darkness`)
		local bannerEnd = dayStart + math.max(BANNER_SECONDS, CONFIG.SHORT_NIGHT_MIN_SECONDS)
		local atBannerEnd = Rules.Evaluate(CONFIG, countingSnapshot(bannerEnd, dayLength, dayStart, false))
		check(atBannerEnd.phase == "Day", `{label}: day once the banner ends`)
		check(atBannerEnd.darkness == 0, `{label}: no darkness in the day`)
		check(
			nearClock(atBannerEnd.clock, Rules.DayClock(CONFIG, dayLength, (bannerEnd - dayStart) / dayLength)),
			`{label}: the time-lapse ends on the day's own sun`
		)
		local midday = Rules.Evaluate(CONFIG, countingSnapshot(dayStart + dayLength * 0.5, dayLength, dayStart, false))
		check(
			midday.clock > CONFIG.DAY_START_CLOCK and midday.clock < CONFIG.DUSK_START_CLOCK,
			`{label}: the midday sun is between morning and dusk`
		)
		local last = plain[#plain]
		local nextFirst = Rules.Evaluate(CONFIG, countingSnapshot(nextStart, dayLength, nextStart, false))
		check(
			nearClock(last.clock, nextFirst.clock, MAX_CLOCK_STEP_HOURS),
			`{label}: the next day starts where dusk ended`
		)
		check(
			math.abs(last.darkness - nextFirst.darkness) <= MAX_DARKNESS_STEP,
			`{label}: the next day's darkness starts where dusk's ended`
		)

		-- A raid day: the sun goes down through the callout and it is fully dark at the change.
		local raidDay = sweep(`{label} raid day`, dayStart, nextStart - STEP, function(now: number): Snapshot
			return countingSnapshot(now, dayLength, dayStart, true)
		end)
		check(
			samePhases(phases(raidDay), { "ShortNight", "Day", "RaidDusk" }),
			`{label}: a raid day goes short night, day, raid dusk ({table.concat(phases(raidDay), ", ")})`
		)
		local beforeCallout =
			Rules.Evaluate(CONFIG, countingSnapshot(nextStart - raidDusk - 0.01, dayLength, dayStart, true))
		local afterCallout =
			Rules.Evaluate(CONFIG, countingSnapshot(nextStart - raidDusk + 0.01, dayLength, dayStart, true))
		check(
			beforeCallout.phase == "Day" and afterCallout.phase == "RaidDusk",
			`{label}: the raid dusk starts with the callout`
		)
		local raidDuskEnd = raidDay[#raidDay]
		check(raidDuskEnd.darkness > 0.99, `{label}: it is dark by the raid day change`)
		check(nearClock(raidDuskEnd.clock, CONFIG.NIGHT_CLOCK, 0.1), `{label}: the sky reaches night by the change`)

		-- The raid day change: the night holds through the banner and the raid, paused or not.
		local raidStart = nextStart
		local pauseAt = raidStart + BANNER_SECONDS + GameConfig.HUD.DAY_TRANSITION_RAID_GRACE_SECONDS
		local raidEnd = pauseAt + 45
		local remainingAtPause = dayLength - (pauseAt - raidStart)
		local function raidNightSnapshot(now: number): Snapshot
			local paused = now >= pauseAt
			return {
				now = now,
				dayLength = dayLength,
				dayEndsAt = if paused then 0 else raidStart + dayLength,
				dayRemaining = if paused then math.ceil(remainingAtPause) else nil,
				transitionEndsAt = raidStart + BANNER_SECONDS,
				raidNext = false,
				raidNight = true,
				raidNightChangedAt = raidStart,
			}
		end
		local night = sweep(`{label} raid night`, raidStart, raidEnd - STEP, raidNightSnapshot)
		check(samePhases(phases(night), { "RaidNight" }), `{label}: the raid is fought at night`)
		check(night[1].darkness == 1, `{label}: full darkness in the raid night`)
		check(
			forwardHours(raidDuskEnd.clock, night[1].clock) <= MAX_CLOCK_STEP_HOURS
				or forwardHours(raidDuskEnd.clock, night[1].clock) >= 24 - EPSILON,
			`{label}: the raid night starts where the raid dusk ended`
		)

		-- Cleared or Aborted: the night ends and the day resumes counting; an 8 s dawn into
		-- morning light.
		local function afterRaidSnapshot(now: number): Snapshot
			return {
				now = now,
				dayLength = dayLength,
				dayEndsAt = raidEnd + remainingAtPause,
				dayRemaining = nil,
				transitionEndsAt = raidStart + BANNER_SECONDS,
				raidNext = false,
				raidNight = false,
				raidNightChangedAt = raidEnd,
			}
		end
		local dawn = sweep(`{label} dawn`, raidEnd, raidEnd + CONFIG.DAWN_SECONDS + 2, afterRaidSnapshot)
		check(samePhases(phases(dawn), { "Dawn", "Day" }), `{label}: the raid ends in a dawn, then day`)
		check(nearClock(dawn[1].clock, night[#night].clock), `{label}: the dawn starts from the night sky`)
		check(dawn[1].darkness > 0.99, `{label}: the dawn starts dark`)
		local morning = Rules.Evaluate(CONFIG, afterRaidSnapshot(raidEnd + CONFIG.DAWN_SECONDS))
		check(morning.phase == "Day" and morning.darkness == 0, `{label}: day after the dawn`)
		check(
			nearClock(
				morning.clock,
				Rules.DayClock(CONFIG, dayLength, 1 - remainingAtPause / dayLength + CONFIG.DAWN_SECONDS / dayLength)
			),
			`{label}: the dawn ends on the day's own sun`
		)
		-- Fast mode's 30 s day is a third gone by the dawn's end, so only a real day is still morning.
		if dayLength == NORMAL_DAY then
			check(morning.clock < CONFIG.DAY_START_CLOCK + 1.5, `{label}: the sun rises into morning ({morning.clock})`)
		end

		-- A late joiner gets the right sky straight away.
		check(
			Rules.Evaluate(CONFIG, raidNightSnapshot(pauseAt + 20)).phase == "RaidNight",
			`{label}: joining mid-raid is night`
		)
		local joinedAtNoon =
			Rules.Evaluate(CONFIG, countingSnapshot(dayStart + dayLength * 0.5, dayLength, dayStart, false))
		check(nearClock(joinedAtNoon.clock, midday.clock), `{label}: joining mid-day sees the day's sun`)
	end

	-- Day 1 starts when power is restored, with no banner (DayTransitionEndsAt is 0): daylight
	-- from the first moment, no night.
	local dayOne = sweep("day one", 7000, 7000 + 10, function(now: number): Snapshot
		local value = countingSnapshot(now, NORMAL_DAY, 7000, false)
		value.transitionEndsAt = 0
		return value
	end)
	check(samePhases(phases(dayOne), { "Day" }), `day one starts in daylight ({table.concat(phases(dayOne), ", ")})`)
	check(dayOne[1].darkness == 0, "day one has no darkness")
	check(nearClock(dayOne[1].clock, CONFIG.DAY_START_CLOCK), "day one's sun starts in the morning")
	-- A banner left over from an earlier day doesn't start a night either.
	local staleBanner = countingSnapshot(7000.5, NORMAL_DAY, 7000, false)
	staleBanner.transitionEndsAt = 6990
	check(Rules.Evaluate(CONFIG, staleBanner).phase == "Day", "a banner from an earlier day is not a short night")

	-- A long banner (several days skipped by rescues): the time-lapse stretches to it.
	local longBanner = BANNER_SECONDS + 9 * GameConfig.HUD.DAY_TRANSITION_TICK_SECONDS
	local stretched = sweep("long banner", 5000, 5000 + longBanner + 1, function(now: number): Snapshot
		return countingSnapshot(now, NORMAL_DAY, 5000, false, longBanner)
	end)
	check(stretched[1].phase == "ShortNight", "long banner: starts in the short night")
	check(
		Rules.Evaluate(CONFIG, countingSnapshot(5000 + longBanner - 0.1, NORMAL_DAY, 5000, false, longBanner)).phase
			== "ShortNight",
		"long banner: the short night lasts the whole banner"
	)

	-- A queued second raid keeps the night through the first raid's Cleared message.
	local pending = Rules.Evaluate(CONFIG, {
		now = 9000,
		dayLength = NORMAL_DAY,
		dayEndsAt = 9000 + 100,
		dayRemaining = nil,
		transitionEndsAt = 8800,
		raidNext = false,
		raidNight = true,
		raidNightChangedAt = 8700,
	})
	check(pending.phase == "RaidNight" and pending.darkness == 1, "a pending raid keeps the night")

	-- A raid that doesn't come from a day change (Studio) pauses the day in daylight.
	local studioRaid = Rules.Evaluate(CONFIG, {
		now = 9000,
		dayLength = NORMAL_DAY,
		dayEndsAt = 0,
		dayRemaining = 60,
		transitionEndsAt = 8800,
		raidNext = false,
		raidNight = false,
		raidNightChangedAt = 0,
	})
	check(studioRaid.phase == "Day" and studioRaid.darkness == 0, "a paused day without a raid night stays day")
	check(nearClock(studioRaid.clock, Rules.DayClock(CONFIG, NORMAL_DAY, 0.5)), "a paused day holds its sun")

	-- An old night change is not a dawn.
	local oldChange = Rules.Evaluate(CONFIG, {
		now = 9000,
		dayLength = NORMAL_DAY,
		dayEndsAt = 9000 + 60,
		dayRemaining = nil,
		transitionEndsAt = 8800,
		raidNext = false,
		raidNight = false,
		raidNightChangedAt = 9000 - CONFIG.DAWN_SECONDS - 1,
	})
	check(oldChange.phase == "Day", "a night that ended long ago is plain day")

	-- Bad input never errors.
	local broken = Rules.Evaluate(CONFIG, {
		now = 0 / 0,
		dayLength = 0,
		dayEndsAt = 0,
		dayRemaining = nil,
		transitionEndsAt = 0,
		raidNext = false,
		raidNight = false,
		raidNightChangedAt = 0,
	})
	check(broken.phase == "Day" and broken.darkness == 0, "bad input falls back to day")

	check(Rules.IsFastPhase("ShortNight") and Rules.IsFastPhase("Dawn"), "time-lapse and dawn step faster")
	check(not Rules.IsFastPhase("Day") and not Rules.IsFastPhase("RaidNight"), "day and night step normally")

	-- The controller's clock limiter: forward only, capped, waits for a target a little behind,
	-- and chases one that a long hitch put far ahead.
	local RATE = DAY_NIGHT.MAX_CLOCK_RATE_HOURS_PER_SECOND
	local HOLD = DAY_NIGHT.MAX_CLOCK_HOLD_HOURS
	check(near(Rules.LimitClock(10, 10.05, 0.25, RATE, HOLD), 10.05), "limiter: a normal day step passes")
	check(
		near(Rules.LimitClock(18.5, 23.5, 0.1, RATE, HOLD), 18.5 + RATE * 0.1),
		"limiter: a big forward step is capped"
	)
	check(near(Rules.LimitClock(20, 18, 0.25, RATE, HOLD), 20), "limiter: waits for a target 2 h behind")
	check(near(Rules.LimitClock(20, 20 - HOLD, 0.25, RATE, HOLD), 20), "limiter: waits at exactly the hold limit")
	check(
		near(Rules.LimitClock(18.45, 9.6, 5, RATE, HOLD), 9.6),
		"limiter: after a 5 s hitch across the time-lapse it catches up, not freezes"
	)
	check(
		near(Rules.LimitClock(18.45, 9.6, 0.1, RATE, HOLD), 18.45 + RATE * 0.1),
		"limiter: a target far behind is chased forward"
	)
	check(near(Rules.LimitClock(23.9, 0.1, 0.25, RATE, HOLD), 0.1), "limiter: crosses midnight forward")
	-- A hitch from the end of dusk to mid-way through the short night and on to the day.
	local hitchStart = Rules.Evaluate(CONFIG, countingSnapshot(8000 - 0.05, NORMAL_DAY, 8000 - NORMAL_DAY, false))
	for _, gap in { 1, 3.5, 5, 10 } do
		local later = Rules.Evaluate(CONFIG, countingSnapshot(8000 - 0.05 + gap, NORMAL_DAY, 8000, false))
		local shown = Rules.LimitClock(hitchStart.clock, later.clock, gap, RATE, HOLD)
		check(
			forwardHours(hitchStart.clock, shown) > 0.1,
			`limiter: a {gap} s hitch from dusk moves the sun on ({hitchStart.clock} -> {shown}, target {later.clock})`
		)
	end

	return { casesTested = cases }
end

return DayNightRulesTests
