--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatDirectionRules = require(ReplicatedStorage.Shared.Modules.CombatDirectionRules)

export type TestReport = {
	casesTested: number,
}

local CombatDirectionRulesTests = {}

local function assertNear(actual: number, expected: number, epsilon: number, label: string)
	assert(math.abs(actual - expected) <= epsilon, `{label}: expected {expected}, got {actual}`)
end

function CombatDirectionRulesTests.Run(): TestReport
	local camera = CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
	local front = CombatDirectionRules.ResolveAngleRadians(camera, Vector3.new(0, 0, -10), 0.1)
	local right = CombatDirectionRules.ResolveAngleRadians(camera, Vector3.new(10, 0, 0), 0.1)
	local behind = CombatDirectionRules.ResolveAngleRadians(camera, Vector3.new(0, 0, 10), 0.1)
	local left = CombatDirectionRules.ResolveAngleRadians(camera, Vector3.new(-10, 0, 0), 0.1)
	assert(front ~= nil and right ~= nil and behind ~= nil and left ~= nil, "Cardinal sources should resolve")
	assertNear(front :: number, 0, 1e-5, "front angle")
	assertNear(right :: number, math.pi / 2, 1e-5, "right angle")
	assertNear(math.abs(behind :: number), math.pi, 1e-5, "behind angle")
	assertNear(left :: number, -math.pi / 2, 1e-5, "left angle")

	assert(
		CombatDirectionRules.ResolveAngleRadians(camera, Vector3.new(0.01, 12, -0.01), 0.1) == nil,
		"Sources inside the minimum horizontal distance should not create a misleading cue"
	)
	local screenPosition = CombatDirectionRules.ResolveScreenPosition(math.pi / 2, 0.42, 0.36)
	assert(screenPosition ~= nil, "Valid screen position should resolve")
	assertNear((screenPosition :: UDim2).X.Scale, 0.92, 1e-5, "right-edge X")
	assertNear((screenPosition :: UDim2).Y.Scale, 0.5, 1e-5, "right-edge Y")
	assert(CombatDirectionRules.ResolveScreenPosition(0 / 0, 0.42, 0.36) == nil, "NaN angle must be rejected")

	local report: TestReport = table.freeze({
		casesTested = 7,
	})
	print(`[CombatDirectionRulesTests] Passed {report.casesTested} direction cases`)
	return report
end

return table.freeze(CombatDirectionRulesTests)
