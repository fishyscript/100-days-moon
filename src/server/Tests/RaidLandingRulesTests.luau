--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RaidLandingRules = require(ReplicatedStorage.Shared.Modules.RaidLandingRules)

export type TestReport = {
	casesTested: number,
}

local RaidLandingRulesTests = {}

function RaidLandingRulesTests.Run(): TestReport
	local casesTested = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		casesTested += 1
	end

	check(RaidLandingRules.GetStartDelay(10, 12, 1.25, 0.05) == 0.75, "on-time landing lost its run-up")
	check(RaidLandingRules.GetStartDelay(10.75, 12, 1.25, 0.05) == 0, "exact start must play immediately")
	check(
		RaidLandingRules.GetStartDelay(10.75 + 1 / 60, 12, 1.25, 0.01) == nil,
		"one late frame beyond tolerance must fall back"
	)
	check(RaidLandingRules.GetStartDelay(10.78, 12, 1.25, 0.05) == 0, "lateness within tolerance must clamp to zero")
	check(RaidLandingRules.GetStartDelay(10.875, 12, 1.25, 0.125) == 0, "tolerance boundary must be inclusive")
	check(RaidLandingRules.GetStartDelay(10, 12, 0, 0.05) == nil, "zero impact time must fall back")
	check(RaidLandingRules.GetStartDelay(10, 12, -1, 0.05) == nil, "negative impact time must fall back")
	for _, invalid in { 0 / 0, math.huge, -math.huge } do
		check(RaidLandingRules.GetStartDelay(invalid, 12, 1.25, 0.05) == nil, "non-finite now accepted")
		check(RaidLandingRules.GetStartDelay(10, invalid, 1.25, 0.05) == nil, "non-finite drop time accepted")
		check(RaidLandingRules.GetStartDelay(10, 12, invalid, 0.05) == nil, "non-finite impact time accepted")
		check(RaidLandingRules.GetStartDelay(10, 12, 1.25, invalid) == nil, "non-finite tolerance accepted")
	end

	for _, facing in { Vector3.xAxis, Vector3.new(0, 0, -1), Vector3.new(0.6, 0, 0.8), Vector3.new(1, 0.0005, 0) } do
		check(RaidLandingRules.IsValidFacing(facing), "valid flat unit facing rejected")
	end
	for _, facing in
		{
			Vector3.zero,
			Vector3.yAxis,
			Vector3.new(1, 0.002, 0),
			Vector3.new(0.98, 0, 0),
			Vector3.new(1.02, 0, 0),
			Vector3.new(2, 0, 0),
		}
	do
		check(not RaidLandingRules.IsValidFacing(facing), "degenerate, tilted or non-unit facing accepted")
	end
	for _, invalid in { 0 / 0, math.huge, -math.huge } do
		for _, facing in { Vector3.new(invalid, 0, 1), Vector3.new(1, invalid, 0), Vector3.new(1, 0, invalid) } do
			check(not RaidLandingRules.IsValidFacing(facing), "non-finite facing component accepted")
		end
	end
	local wrongTypes: { boolean | number | string | { X: number, Y: number, Z: number } | Vector2 } = {
		false,
		1,
		"Landing",
		{ X = 1, Y = 0, Z = 0 },
		Vector2.new(1, 0),
	}
	for _, value in wrongTypes do
		check(not RaidLandingRules.IsValidFacing(value), "wrong facing type accepted")
	end
	check(not RaidLandingRules.IsValidFacing(nil), "missing facing accepted")

	check(RaidLandingRules.IsLandingPublish(true, 1, 1), "first deployment's first publish must land")
	check(not RaidLandingRules.IsLandingPublish(true, 1, 2), "shield-level re-publish must be ordinary")
	check(not RaidLandingRules.IsLandingPublish(true, 2, 1), "later group must be ordinary")
	check(not RaidLandingRules.IsLandingPublish(false, 1, 1), "unrequested landing must be ordinary")
	check(not RaidLandingRules.IsLandingPublish(false, 2, 1), "later wave/group must be ordinary")

	local facing = RaidLandingRules.GetFacing(Vector3.new(2, 20, 3), Vector3.new(5, -10, 7))
	check(
		math.abs(facing.X - 0.6) < 1e-6 and facing.Y == 0 and math.abs(facing.Z - 0.8) < 1e-6,
		"facing must point flat toward camp"
	)
	check(RaidLandingRules.GetFacing(Vector3.one, Vector3.one) == Vector3.zero, "coincident points must return zero")
	check(
		RaidLandingRules.GetFacing(Vector3.new(1, 2, 3), Vector3.new(1, 8, 3)) == Vector3.zero,
		"vertical-only offset must return zero"
	)

	local report: TestReport = table.freeze({ casesTested = casesTested })
	print(`[RaidLandingRulesTests] Passed {report.casesTested} raid-landing cases`)
	return report
end

return table.freeze(RaidLandingRulesTests)
