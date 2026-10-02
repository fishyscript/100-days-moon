--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidGuidanceRules = require(ReplicatedStorage.Shared.Modules.RaidGuidanceRules)

export type TestReport = {
	casesTested: number,
}

local RaidGuidanceRulesTests = {}

function RaidGuidanceRulesTests.Run(): TestReport
	local casesTested = 0
	assert(
		GameConfig.RAIDS.PRESENTATION.GUIDANCE.TARGET_REFRESH_SECONDS == 1 / 30,
		"raid-guidance target selection must update at 30 Hz"
	)
	casesTested += 1
	local nearest, distance = RaidGuidanceRules.SelectNearest(Vector3.zero, {
		Vector3.new(30, 0, 0),
		Vector3.new(0, 0, 12),
		Vector3.new(18, 0, 0),
	})
	assert(nearest == Vector3.new(0, 0, 12) and math.abs(distance - 12) <= 1e-5, "nearest raid front was not selected")
	casesTested += 1

	assert(
		RaidGuidanceRules.ShouldShow(false, 120, 120, 90),
		"guidance did not appear at the configured far-distance threshold"
	)
	casesTested += 1
	assert(
		RaidGuidanceRules.ShouldShow(true, 105, 120, 90),
		"guidance did not remain visible inside the hysteresis band"
	)
	casesTested += 1
	assert(
		not RaidGuidanceRules.ShouldShow(true, 90, 120, 90),
		"guidance did not hide at the configured close-distance threshold"
	)
	casesTested += 1
	assert(
		not RaidGuidanceRules.ShouldShow(false, 105, 120, 90),
		"hidden guidance reappeared inside the hysteresis band"
	)
	casesTested += 1
	assert(not RaidGuidanceRules.ShouldShow(true, 200, 90, 120), "invalid distance thresholds were accepted")
	casesTested += 1

	local firstContactCases = {
		{ distance = 75, targetVisible = false, reduced = false },
		{ distance = 75, targetVisible = true, reduced = true },
		{ distance = 90, targetVisible = true, reduced = true },
		{ distance = 105, targetVisible = true, reduced = false },
		{ distance = 160, targetVisible = true, reduced = false },
	}
	for _, testCase in firstContactCases do
		local visible, reduced =
			RaidGuidanceRules.ShouldShow(false, testCase.distance, 120, 90, true, testCase.targetVisible)
		assert(visible, "First Contact lost its direction inside the ordinary guidance distance")
		assert(
			reduced == testCase.reduced,
			"First Contact did not distinguish a nearby visible threat from an obscured approach"
		)
		casesTested += 1
	end
	assert(
		not RaidGuidanceRules.ShouldShow(false, 75, 120, 90, false, false),
		"later raids inherited the First Contact close-range exception"
	)
	casesTested += 1
	assert(
		not RaidGuidanceRules.ShouldShow(false, math.huge, 120, 90, true, false),
		"First Contact accepted an invalid target distance"
	)
	casesTested += 1

	local states = GameConfig.RAIDS.STATES
	for _, state in { states.WARNING, states.CINEMATIC } do
		assert(RaidGuidanceRules.IsGuidanceState(state, true, states), "First Contact warning lost its approach marker")
		assert(not RaidGuidanceRules.IsGuidanceState(state, false, states), "later raid warning behavior changed")
		casesTested += 1
	end
	for _, state in { states.DROPPING, states.ACTIVE, states.INTERMISSION } do
		assert(RaidGuidanceRules.IsGuidanceState(state, false, states), "ordinary combat guidance was disabled")
		casesTested += 1
	end
	for _, state in { states.IDLE, states.CLEARED, states.ABORTED } do
		assert(not RaidGuidanceRules.IsGuidanceState(state, true, states), "finished First Contact retained guidance")
		casesTested += 1
	end

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidGuidanceRulesTests] Passed {report.casesTested} raid-guidance cases`)
	return report
end

return table.freeze(RaidGuidanceRulesTests)
