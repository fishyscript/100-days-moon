--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local RunRouteRules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)
local CommandRules = require(ReplicatedStorage.Shared.Modules.StudioDebugCommandRules)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RunModeRulesTests] {message}`)
		count += 1
	end
	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 1e-9
	end
	local WIN = GameConfig.RUN.TOTAL_DAYS_TO_WIN
	local INFINITE = GameConfig.INFINITE_MODE
	local MILESTONE = INFINITE.MILESTONE_DAY
	local STEP = INFINITE.RAID_SCALING.STEP_DAYS
	local PER_STEP = INFINITE.RAID_SCALING.PER_STEP

	-- Mode values: only the exact string is infinite.
	expect(Rules.Normalize("Infinite") == "Infinite", "the infinite string")
	expect(Rules.Normalize("Normal") == "Normal", "the normal string")
	expect(Rules.Normalize(nil) == "Normal", "a missing mode is normal")
	for index, value in { "infinite", "INFINITE", "Endless", 1, true, {} } :: { any } do
		expect(Rules.Normalize(value) == "Normal", `bad mode {index} is normal`)
	end
	expect(Rules.IsInfinite("Infinite") and not Rules.IsInfinite("Normal"), "IsInfinite")

	-- Normal runs: unchanged win on day 100, skips clamp to it.
	local normal = Rules.AdvanceDay("Normal", 1, 1)
	expect(normal.day == 2 and not normal.won and not normal.crossedMilestone, "normal day 1 to 2")
	local normalWin = Rules.AdvanceDay("Normal", WIN - 1, 1)
	expect(normalWin.day == WIN and normalWin.won, "normal day 99 to 100 wins")
	local normalSkip = Rules.AdvanceDay("Normal", 95, 11)
	expect(normalSkip.day == WIN and normalSkip.won, "a normal skip past 100 clamps and wins")
	expect(not Rules.CanAdvance("Normal", WIN), "the normal loop stops at 100")
	expect(Rules.CanAdvance("Normal", WIN - 1), "the normal loop runs at 99")

	-- Infinite runs: no win, the milestone fires once, skips continue.
	local reach = Rules.AdvanceDay("Infinite", MILESTONE - 1, 1)
	expect(reach.day == MILESTONE and not reach.won and reach.crossedMilestone, "infinite 99 to 100 crosses")
	local skipOver = Rules.AdvanceDay("Infinite", 95, 11)
	expect(skipOver.day == 106 and not skipOver.won and skipOver.crossedMilestone, "a skip over 100 crosses once")
	local after = Rules.AdvanceDay("Infinite", MILESTONE, 1)
	expect(after.day == MILESTONE + 1 and not after.crossedMilestone, "past the milestone it doesn't fire again")
	local skipping = Rules.AdvanceDay("Infinite", 200, 11)
	expect(skipping.day == 211 and not skipping.won, "rescue skips keep working past 100")
	local cap = Rules.AdvanceDay("Infinite", INFINITE.MAX_DAY - 3, 11)
	expect(cap.day == INFINITE.MAX_DAY, "the day caps at the uint16 limit")
	expect(not Rules.CanAdvance("Infinite", INFINITE.MAX_DAY), "the loop stops at the cap")
	expect(Rules.CanAdvance("Infinite", WIN), "the infinite loop runs at 100")
	expect(Rules.CanAdvance("Infinite", 5000), "and far past it")
	local bad = Rules.AdvanceDay("Infinite", 0 / 0, 0 / 0)
	expect(bad.day == 2, "NaN day and step fall back to day 1 plus one")
	expect(Rules.AdvanceDay("Infinite", 10, -4).day == 11, "a step below one still advances one day")
	expect(not Rules.CanAdvance("Infinite", 0 / 0), "NaN day can't advance")

	-- Wipe result: infinite past the milestone is a win, everything else a loss.
	expect(Rules.GetWipeResult("Normal", 150) == "Lost", "normal wipe is a loss")
	expect(Rules.GetWipeResult("Infinite", MILESTONE - 1) == "Lost", "infinite wipe before 100 is a loss")
	expect(Rules.GetWipeResult("Infinite", MILESTONE) == "Won", "infinite wipe on 100 is a win")
	expect(Rules.GetWipeResult("Infinite", 431) == "Won", "infinite wipe past 100 is a win")
	expect(Rules.GetWipeResult("Infinite", "200") == "Lost", "a non-number day is a loss")
	expect(Rules.GetWipeResult("Infinite", nil) == "Lost", "a missing day is a loss")

	-- Raid scaling: flat until the milestone, then PER_STEP per STEP_DAYS.
	expect(Rules.GetRaidStatMultiplier("Normal", 300) == 1, "normal raids never scale")
	expect(Rules.GetRaidStatMultiplier("Infinite", MILESTONE - 1) == 1, "no scaling before 100")
	expect(Rules.GetRaidStatMultiplier("Infinite", MILESTONE) == 1, "day 100 is the base")
	expect(Rules.GetRaidStatMultiplier("Infinite", MILESTONE + STEP - 1) == 1, "the first step is a full step")
	expect(near(Rules.GetRaidStatMultiplier("Infinite", MILESTONE + STEP), 1 + PER_STEP), "one step")
	expect(near(Rules.GetRaidStatMultiplier("Infinite", 120), 1 + 2 * PER_STEP), "day 120 is two steps")
	expect(near(Rules.GetRaidStatMultiplier("Infinite", 355), 1 + 25 * PER_STEP), "day 355 is 25 steps")
	expect(Rules.GetRaidStatMultiplier("Infinite", 0 / 0) == 1, "NaN day doesn't scale")

	-- Resupply and raid cadence.
	expect(Rules.IsPastMilestone("Infinite", MILESTONE), "resupply starts on 100")
	expect(not Rules.IsPastMilestone("Infinite", MILESTONE - 1), "not before")
	expect(not Rules.IsPastMilestone("Normal", 150), "never in normal runs")
	expect(Rules.GetRaidFinalDay("Normal") == WIN, "normal raids stop at the win day")
	expect(Rules.GetRaidFinalDay("Infinite") == math.huge, "infinite raids never stop")
	expect(Rules.GetMaxDay("Normal") == WIN and Rules.GetMaxDay("Infinite") == INFINITE.MAX_DAY, "max days")

	-- Studio JumpToDay: past day 100 only in infinite runs (context comes from GetMaxDay).
	local function jumpReason(mode: string, day: number): string?
		return CommandRules.Validate({ verb = "JumpToDay", argument = day }, {
			currentDay = 120,
			totalDays = Rules.GetMaxDay(mode),
			scheduleLength = 8,
			deliveredCount = 0,
			maxCoalPieces = 10,
			maxFuelUnits = 5000,
		})
	end
	expect(jumpReason("Infinite", 150) == nil, "an infinite run accepts a jump past 100")
	expect(jumpReason("Normal", 150) == "DayOutOfRange", "a normal run rejects a jump past 100")

	-- Routes carry the mode; old routes without it, and bad values, are normal runs.
	local function route(mode: any): any
		return {
			runId = "run-a",
			protocolVersion = GameConfig.FOUNDATION.RUN_SESSION.ROUTE_PROTOCOL_VERSION,
			accessCode = "server-only-code",
			privateServerId = "private-a",
			participantUserIds = { 202, 101 },
			mode = mode,
			status = "Active",
			jobId = "job-a",
			dayReached = 4,
			partySize = 2,
			createdAt = 990,
			updatedAt = 1000,
		}
	end
	local legacy = RunRouteRules.NormalizeRoute(route(nil))
	expect(legacy ~= nil and legacy.mode == "Normal", "a route written before modes is normal")
	local infiniteRoute = RunRouteRules.NormalizeRoute(route("Infinite"))
	expect(infiniteRoute ~= nil and infiniteRoute.mode == "Infinite", "an infinite route keeps its mode")
	for index, badMode in { "infinite", "Endless", 1, true, {} } :: { any } do
		local normalized = RunRouteRules.NormalizeRoute(route(badMode))
		expect(normalized ~= nil and normalized.mode == "Normal", `bad route mode {index} is normal, not rejected`)
	end

	-- Infinite runs' text: the loader's mode names match the run's, and every override replaces a
	-- real tip or guide section (and the tip drops the day-100 goal).
	local loading = GameConfig.HUD.LOADING_SCREEN
	expect(loading.RUN_MODE_ATTRIBUTE == GameConfig.RUN.MODE_ATTRIBUTE, "the loader reads the run's mode attribute")
	expect(loading.INFINITE_RUN_MODE == GameConfig.RUN.MODES.INFINITE, "the loader knows the infinite mode's name")
	for index, tip in loading.INFINITE_TIPS do
		expect(type(loading.TIPS[index]) == "string", `infinite tip {index} replaces a real tip`)
		expect(type(tip) == "string" and tip ~= "" and not string.find(tip, "100", 1, true), `infinite tip {index}`)
	end
	local guide = require(ReplicatedStorage.Shared.Config.HUDConfig).GUIDE
	expect(guide.RUN_MODE_ATTRIBUTE == GameConfig.RUN.MODE_ATTRIBUTE, "the guide reads the run's mode attribute")
	expect(guide.INFINITE_RUN_MODE == GameConfig.RUN.MODES.INFINITE, "the guide knows the infinite mode's name")
	for index, section in guide.INFINITE_SECTIONS do
		expect(guide.SECTIONS[index] ~= nil, `infinite guide section {index} replaces a real section`)
		expect(type(section.title) == "string" and type(section.body) == "string", `infinite guide section {index}`)
	end

	return { casesTested = count }
end
return Tests
