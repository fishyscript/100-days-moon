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
	expectEqual(cyclesPerRaid, 2, "configured cycles per raid")
	casesTested += 1

	local nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(1, firstNormalDay, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 0, "opening transition cycle count")
	expectEqual(shouldRaid, false, "opening transition raid")
	completedCycles = nextCount
	casesTested += 1

	nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(1, 2, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 1, "first normal cycle count")
	expectEqual(shouldRaid, false, "first normal cycle raid")
	completedCycles = nextCount
	casesTested += 1

	nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(2, 3, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 2, "second normal cycle count")
	expectEqual(shouldRaid, true, "second normal cycle raid")
	completedCycles = nextCount
	casesTested += 1

	-- Astronaut bonuses can jump the displayed counter by several days, but one
	-- elapsed day cycle still advances the recurring cadence exactly once.
	nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(4, 8, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 3, "bonus day jump cycle count")
	expectEqual(shouldRaid, false, "bonus day jump raid")
	completedCycles = nextCount
	casesTested += 1

	nextCount, shouldRaid =
		RaidCadenceRules.RecordDayAdvance(8, 12, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, 4, "second bonus day jump cycle count")
	expectEqual(shouldRaid, true, "second bonus day jump raid")
	casesTested += 1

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
		RaidCadenceRules.RecordDayAdvance(12, 12, completedCycles, firstNormalDay, cyclesPerRaid, finalDay)
	expectEqual(nextCount, completedCycles, "duplicate advance cycle count")
	expectEqual(shouldRaid, false, "duplicate advance raid")
	casesTested += 1

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidCadenceRulesTests] Passed {report.casesTested} cadence cases`)
	return report
end

return table.freeze(RaidCadenceRulesTests)
