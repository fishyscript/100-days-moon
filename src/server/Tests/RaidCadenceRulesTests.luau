--!strict

local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local RaidCadenceRules = require(script.Parent.Parent.Modules.RaidCadenceRules)

export type TestReport = {
	casesTested: number,
}

local RaidCadenceRulesTests = {}

local function expectEqual<T>(actual: T, expected: T, label: string)
	if actual ~= expected then
		error(`[RaidCadenceRulesTests] {label}: expected {tostring(expected)}, got {tostring(actual)}`, 3)
	end
end

function RaidCadenceRulesTests.Run(): TestReport
	local firstNormalDay = GameConfig.RUN_OPENING.NORMAL_START_DAY
	local finalDay = GameConfig.RUN.TOTAL_DAYS_TO_WIN
	local cyclesPerRaid = GameConfig.RAIDS.RECURRING_CADENCE.CYCLES_PER_RAID
	local completedCycles = 0
	local casesTested = 0
	-- 3 since 2026-11-21 (raids were too frequent at 2).
	expectEqual(cyclesPerRaid, 3, "configured cycles per raid")
	casesTested += 1

	local nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(1, firstNormalDay, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 0, "opening transition cycle count")
	expectEqual(shouldRaid, false, "opening transition raid")
	completedCycles = nextCount
	casesTested += 1

	-- One recurring raid every third normal day change.
	local steps = {
		{ from = 1, to = 2, count = 1, raid = false, label = "first normal cycle" },
		{ from = 2, to = 3, count = 2, raid = false, label = "second normal cycle" },
		{ from = 3, to = 4, count = 3, raid = true, label = "third normal cycle" },
		-- Astronaut bonuses can jump the displayed counter by several days, but one
		-- elapsed day cycle still advances the recurring cadence exactly once.
		{ from = 4, to = 8, count = 4, raid = false, label = "bonus day jump" },
		{ from = 8, to = 12, count = 5, raid = false, label = "second bonus day jump" },
		{ from = 12, to = 16, count = 6, raid = true, label = "third bonus day jump" },
	}
	for _, step in steps do
		nextCount, shouldRaid = RaidCadenceRules.RecordDayAdvance(
			step.from,
			step.to,
			completedCycles,
			firstNormalDay,
			cyclesPerRaid,
			finalDay
		)
		expectEqual(nextCount, step.count, `{step.label} cycle count`)
		expectEqual(shouldRaid, step.raid, `{step.label} raid`)
		completedCycles = nextCount
		casesTested += 1
	end

	nextCount, shouldRaid = RaidCadenceRules.RecordDayAdvance(
		finalDay - 1,
		finalDay,
		cyclesPerRaid - 1,
		firstNormalDay,
		cyclesPerRaid,
		finalDay
	)
	expectEqual(nextCount, cyclesPerRaid, "final cycle count")
	expectEqual(shouldRaid, false, "final-day raid suppression")
	casesTested += 1

	nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(16, 16, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, completedCycles, "duplicate advance cycle count")
	expectEqual(shouldRaid, false, "duplicate advance raid")
	casesTested += 1

	-- What players are told: day changes left before the next raid (0: the next one starts it).
	-- Each case checks the value against what RecordDayAdvance would actually do.
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(0, 2, 1, 1, finalDay), 1, "day 1: a raid in two day changes")
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(1, 2, 2, 1, finalDay), 0, "day 2: the raid ends the day")
	expectEqual(
		RaidCadenceRules.CyclesUntilNextRaid(2, 2, 3, 1, finalDay),
		1,
		"raid day: the next one is two changes off"
	)
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(3, 2, 8, 5, finalDay), 0, "rescue bonuses don't move the cadence")
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(1, 2, 98, 1, finalDay), 0, "a raid still lands on day 99")
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(1, 2, 99, 1, finalDay), nil, "no raid lands on the final day")
	expectEqual(
		RaidCadenceRules.CyclesUntilNextRaid(1, 2, 96, 4, finalDay),
		nil,
		"a big day jump past the end means none"
	)
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(5, 2, 500, 1, math.huge), 0, "infinite runs keep warning")
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(0 / 0, 2, 1, 1, finalDay), nil, "a NaN count tells nothing")
	expectEqual(RaidCadenceRules.CyclesUntilNextRaid(0, 0, 1, 1, finalDay), nil, "a bad cadence tells nothing")
	for completed = 0, 9 do
		local warned = RaidCadenceRules.CyclesUntilNextRaid(completed, cyclesPerRaid, 10, 1, finalDay)
		local _, raids = RaidCadenceRules.RecordDayAdvance(10, 11, completed, firstNormalDay, cyclesPerRaid, finalDay)
		expectEqual(warned == 0, raids, `the warning matches the next day change (cycle {completed})`)
	end
	casesTested += 20

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidCadenceRulesTests] Passed {report.casesTested} cadence cases`)
	return report
end

return table.freeze(RaidCadenceRulesTests)
