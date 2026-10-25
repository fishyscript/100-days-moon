--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ShieldCollapseRules = require(ReplicatedStorage.Shared.Modules.ShieldCollapseRules)

export type TestReport = { casesTested: number }

local ShieldCollapseRulesTests = {}

function ShieldCollapseRulesTests.Run(): TestReport
	local casesTested = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		casesTested += 1
	end

	check(ShieldCollapseRules.ShouldPlay(true, false, true), "restored shield falling edge must play")
	for _, current in { true, false } do
		check(not ShieldCollapseRules.ShouldPlay(nil, current, true), "bind baseline must never play")
	end
	check(not ShieldCollapseRules.ShouldPlay(false, true, true), "restoring power must not collapse")
	check(not ShieldCollapseRules.ShouldPlay(false, false, true), "repeated offline state must not replay")
	check(not ShieldCollapseRules.ShouldPlay(true, true, true), "repeated online state must not collapse")
	check(not ShieldCollapseRules.ShouldPlay(true, false, false), "opening without restored power must not play")
	local wrongTypes: { any } = { 0, 1, "true", "false", {}, Vector3.zero }
	for _, value in wrongTypes do
		check(not ShieldCollapseRules.ShouldPlay(value, false, true), "wrong previous type accepted")
		check(not ShieldCollapseRules.ShouldPlay(true, value, true), "wrong current type accepted")
		check(not ShieldCollapseRules.ShouldPlay(true, false, value), "wrong startup type accepted")
	end
	check(not ShieldCollapseRules.ShouldPlay(true, nil, true), "missing current must not collapse")
	check(not ShieldCollapseRules.ShouldPlay(true, false, nil), "missing startup flag must not collapse")

	check(ShieldCollapseRules.ResolveScale(48, 48, 0.5, 3) == 1, "reference shield must keep authored size")
	check(ShieldCollapseRules.ResolveScale(96, 48, 0.5, 3) == 2, "double radius must double effect size")
	check(ShieldCollapseRules.ResolveScale(12, 48, 0.5, 3) == 0.5, "small shield must clamp to minimum")
	check(ShieldCollapseRules.ResolveScale(192, 48, 0.5, 3) == 3, "large shield must clamp to maximum")
	check(ShieldCollapseRules.ResolveScale(24, 48, 0.5, 3) == 0.5, "minimum boundary must be inclusive")
	check(ShieldCollapseRules.ResolveScale(144, 48, 0.5, 3) == 3, "maximum boundary must be inclusive")
	local invalidNumbers: { any } = { 0, -1, 0 / 0, math.huge, -math.huge, "48", true, {} }
	for _, value in invalidNumbers do
		check(ShieldCollapseRules.ResolveScale(value, 48, 0.5, 3) == nil, "invalid radius accepted")
		check(ShieldCollapseRules.ResolveScale(48, value, 0.5, 3) == nil, "invalid reference radius accepted")
		check(ShieldCollapseRules.ResolveScale(48, 48, value, 3) == nil, "invalid minimum accepted")
		check(ShieldCollapseRules.ResolveScale(48, 48, 0.5, value) == nil, "invalid maximum accepted")
	end
	check(ShieldCollapseRules.ResolveScale(nil, 48, 0.5, 3) == nil, "missing radius must skip")
	check(ShieldCollapseRules.ResolveScale(48, nil, 0.5, 3) == nil, "missing reference radius must skip")
	check(ShieldCollapseRules.ResolveScale(48, 48, nil, 3) == nil, "missing minimum must skip")
	check(ShieldCollapseRules.ResolveScale(48, 48, 0.5, nil) == nil, "missing maximum must skip")
	check(ShieldCollapseRules.ResolveScale(48, 48, 3, 0.5) == nil, "reversed scale bounds must skip")

	local pivotPosition = Vector3.new(10, 2, 20)
	local front = Vector3.new(0, 0, -1)
	local outward = ShieldCollapseRules.ResolveOutward(Vector3.new(13, 12, 24), pivotPosition, front, 0.25)
	check(
		math.abs(outward.X - 0.6) < 1e-6 and outward.Y == 0 and math.abs(outward.Z - 0.8) < 1e-6,
		"off-centre core must point flat from the generator pivot"
	)
	for _, core in { pivotPosition, Vector3.new(10, 12, 20), Vector3.new(10.125, 12, 20) } do
		check(
			ShieldCollapseRules.ResolveOutward(core, pivotPosition, front, 0.25) == front,
			"core within minimum offset must use pivot front"
		)
	end
	check(
		ShieldCollapseRules.ResolveOutward(Vector3.new(10.25, 12, 20), pivotPosition, front, 0.25) == Vector3.xAxis,
		"core at minimum offset must use outward direction"
	)
	local flatFront = ShieldCollapseRules.ResolveOutward(pivotPosition, pivotPosition, Vector3.new(3, 12, 4), 0.25)
	check(
		math.abs(flatFront.X - 0.6) < 1e-6 and flatFront.Y == 0 and math.abs(flatFront.Z - 0.8) < 1e-6,
		"pivot front must be flattened and normalized"
	)
	for _, invalidFront in { Vector3.yAxis, Vector3.zero } do
		check(
			ShieldCollapseRules.ResolveOutward(pivotPosition, pivotPosition, invalidFront, 0.25) == Vector3.xAxis,
			"vertical or zero front must fall back to +X"
		)
	end

	local report: TestReport = table.freeze({ casesTested = casesTested })
	print(`[ShieldCollapseRulesTests] Passed {report.casesTested} shield-collapse cases`)
	return report
end

return table.freeze(ShieldCollapseRulesTests)
