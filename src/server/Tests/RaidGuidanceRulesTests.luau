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

	assert(
		not RaidGuidanceRules.ShouldShow(false, 75, 120, 90),
		"later raids inherited the First Contact close-range exception"
	)
	casesTested += 1
	assert(not RaidGuidanceRules.ShouldShow(false, math.huge, 120, 90), "guidance accepted an invalid target distance")
	casesTested += 1

	local states = GameConfig.RAIDS.STATES
	for _, state in states do
		assert(not RaidGuidanceRules.IsGuidanceState(state, true, states), `First Contact retained guidance in {state}`)
		casesTested += 1
	end
	for _, state in { states.WARNING, states.CINEMATIC } do
		assert(not RaidGuidanceRules.IsGuidanceState(state, false, states), "later raid warning behavior changed")
		casesTested += 1
	end
	for _, state in { states.DROPPING, states.ACTIVE, states.INTERMISSION } do
		assert(RaidGuidanceRules.IsGuidanceState(state, false, states), "ordinary combat guidance was disabled")
		casesTested += 1
	end
	for _, state in { states.IDLE, states.CLEARED, states.ABORTED } do
		assert(not RaidGuidanceRules.IsGuidanceState(state, false, states), "finished later raid retained guidance")
		casesTested += 1
	end

	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 1e-6
	end
	assert(near(RaidGuidanceRules.GetPointingRotation(Vector2.new(1, 0)), 0), "art points right at 0")
	assert(near(RaidGuidanceRules.GetPointingRotation(Vector2.new(0, 1)), 90), "screen down is 90")
	assert(near(RaidGuidanceRules.GetPointingRotation(Vector2.new(-1, 0)), 180), "left is 180")
	assert(near(RaidGuidanceRules.GetPointingRotation(Vector2.zero), -90), "no direction points up")
	assert(near(RaidGuidanceRules.GetPointingRotation(Vector2.new(0 / 0, 1)), -90), "NaN points up")
	casesTested += 5

	local half = Vector2.new(48, 18)
	local right = RaidGuidanceRules.GetLabelOffset(Vector2.new(1, 0), 22, 2, half)
	assert(near(right.X, 72) and near(right.Y, 0), "a right-side label clears the chevron by the gap")
	local below = RaidGuidanceRules.GetLabelOffset(Vector2.new(0, 5), 22, 2, half)
	assert(near(below.X, 0) and near(below.Y, 42), "a label below uses its half height")
	local diagonal = RaidGuidanceRules.GetLabelOffset(Vector2.new(-1, -1), 22, 2, half)
	local unit = Vector2.new(-1, -1).Unit
	local support = math.abs(unit.X) * half.X + math.abs(unit.Y) * half.Y
	assert(near(diagonal.Magnitude - support, 24), "a diagonal label's near edge is the radius plus gap away")
	local fallback = RaidGuidanceRules.GetLabelOffset(Vector2.zero, 22, 2, half)
	assert(near(fallback.X, 72) and near(fallback.Y, 0), "no side puts the label to the right")
	casesTested += 4

	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(1, 0.2), 0.35) == "Left", "right of the chevron aligns left")
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(-3, 1), 0.35) == "Right", "left of the chevron aligns right")
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(0.1, 1), 0.35) == "Center", "above or below centers")
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.zero, 0.35) == "Left", "no side aligns left")
	casesTested += 4

	-- A 20x20 box around the marker, a hints column on the left and a band at the top center.
	local box = { -10, -10, 10, 10 }
	local hints = { 0, 200, 150, 500 }
	local band = { 400, 0, 600, 80 }
	local x, y = RaidGuidanceRules.AvoidObstacles(20, 300, box, { hints }, 500, 300, 6)
	assert(near(x, 166) and near(y, 300), "a marker over the left column steps right past it")
	x, y = RaidGuidanceRules.AvoidObstacles(500, 30, box, { band }, 500, 300, 6)
	assert(near(x, 500) and near(y, 96), "a marker over the top band steps down")
	x, y = RaidGuidanceRules.AvoidObstacles(20, 495, box, { hints }, 500, 600, 6)
	assert(near(x, 20) and near(y, 516), "it takes the shorter way toward the center")
	x, y = RaidGuidanceRules.AvoidObstacles(300, 300, box, { hints, band }, 500, 300, 6)
	assert(near(x, 300) and near(y, 300), "a clear marker stays put")
	x, y = RaidGuidanceRules.AvoidObstacles(980, 300, box, { { 850, 100, 1000, 450 } }, 500, 300, 6)
	assert(near(x, 834) and near(y, 300), "a marker over the right column steps left")
	-- Leaving the lower block lands in the upper one; the second pass clears both.
	local lower = { 100, 250, 200, 350 }
	local upper = { 200, 100, 300, 500 }
	x, y = RaidGuidanceRules.AvoidObstacles(150, 300, box, { upper, lower }, 600, 300, 6)
	assert(near(x, 316) and near(y, 300), "stepping out of one obstacle never leaves it in another")
	casesTested += 6

	-- (3, 4) is exactly 0.6 to the side.
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(3, 4), 0.6) == "Left", "the threshold itself aligns aside")
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(-3, 4), 0.6) == "Right", "and on the left aligns right")
	assert(RaidGuidanceRules.GetLabelAlignment(Vector2.new(3, 4), 0.61) == "Center", "just under it centers")
	casesTested += 3

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidGuidanceRulesTests] Passed {report.casesTested} raid-guidance cases`)
	return report
end

return table.freeze(RaidGuidanceRulesTests)
