--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyHealthBarRules = require(ReplicatedStorage.Shared.Modules.EnemyHealthBarRules)

export type TestReport = {
	casesTested: number,
}

local EnemyHealthBarRulesTests = {}

local casesTested = 0

local function expect(condition: boolean, label: string)
	casesTested += 1
	if not condition then
		error(`[EnemyHealthBarRulesTests] {label}`, 2)
	end
end

local function near(actual: number?, expected: number): boolean
	return actual ~= nil and math.abs(actual - expected) < 0.000001
end

function EnemyHealthBarRulesTests.Run(): TestReport
	casesTested = 0
	local ratio = EnemyHealthBarRules.GetHealthRatio
	expect(near(ratio(75, 150), 0.5), "half health")
	expect(near(ratio(150, 150), 1), "full health")
	expect(near(ratio(0, 150), 0), "zero health")
	expect(near(ratio(200, 150), 1), "over-full health clamps")
	expect(near(ratio(-5, 150), 0), "negative health clamps")
	expect(ratio(0 / 0, 150) == nil, "NaN health")
	expect(ratio(50, 0 / 0) == nil, "NaN max health")
	expect(ratio(math.huge, 150) == nil, "infinite health")
	expect(ratio(50, math.huge) == nil, "infinite max health")
	expect(ratio(50, 0) == nil, "zero max health")
	expect(ratio(50, -10) == nil, "negative max health")
	expect(ratio("50", 100) == nil, "string health")
	expect(ratio(nil, 100) == nil, "missing health")

	local alive = EnemyHealthBarRules.IsAlive
	expect(alive(false, 0.5), "EnemyDead false is alive")
	expect(alive(nil, 0.5), "missing EnemyDead is alive")
	expect(not alive(true, 0.5), "EnemyDead true is dead")
	expect(not alive(false, 0), "zero health is dead before EnemyDead arrives")
	expect(not alive(false, nil), "invalid health is not drawn")
	expect(alive("true", 0.5), "only a boolean true counts as dead")

	local show = EnemyHealthBarRules.ShouldShow
	expect(show(true, true, true, 30, false, 60, 4), "in range")
	expect(show(true, true, true, 60, true, 60, 4), "shown bar holds at the limit")
	expect(not show(true, true, true, 60.5, true, 60, 4), "shown bar hides past the limit")
	expect(not show(true, true, true, 58, false, 60, 4), "hidden bar waits for the hysteresis band")
	expect(show(true, true, true, 56, false, 60, 4), "hidden bar returns inside the band")
	expect(not show(false, true, true, 10, true, 60, 4), "HUD hidden")
	expect(not show(true, false, true, 10, true, 60, 4), "dead")
	expect(not show(true, true, false, 10, true, 60, 4), "no root part")
	expect(not show(true, true, true, 0 / 0, true, 60, 4), "NaN distance")
	expect(not show(true, true, true, math.huge, true, 60, 4), "infinite distance")
	expect(not show(true, true, true, -1, true, 60, 4), "negative distance")
	expect(not show(true, true, true, 10, true, 0 / 0, 4), "NaN max distance")
	expect(show(true, true, true, 59, false, 60, 0 / 0), "NaN hysteresis counts as none")
	expect(show(true, true, true, 59, false, 60, -3), "negative hysteresis counts as none")

	local height = EnemyHealthBarRules.GetHeightOffset
	expect(near(height(3, 6.5, 0.75), 4.25), "head top above root plus margin")
	expect(height(3, 2, 0.5) == nil, "head below root falls back")
	expect(height(0 / 0, 6, 0.75) == nil, "NaN root")
	expect(height(3, math.huge, 0.75) == nil, "infinite head top")
	expect(height(3, 6, 0 / 0) == nil, "NaN margin")

	local transparency = EnemyHealthBarRules.GetTransparency
	expect(near(transparency(0.35, 1), 0.35), "fully shown keeps base transparency")
	expect(near(transparency(0.35, 0), 1), "hidden is fully transparent")
	expect(near(transparency(0, 0.5), 0.5), "half faded opaque element")
	expect(near(transparency(0.5, 0.5), 0.75), "half faded translucent element")
	expect(near(transparency(0.2, 2), 0.2), "opacity above 1 clamps")
	expect(near(transparency(0.2, -1), 1), "opacity below 0 clamps")
	expect(near(transparency(0 / 0, 1), 1), "NaN base hides")
	expect(near(transparency(0.2, 0 / 0), 1), "NaN opacity hides")

	return table.freeze({ casesTested = casesTested })
end

return EnemyHealthBarRulesTests
