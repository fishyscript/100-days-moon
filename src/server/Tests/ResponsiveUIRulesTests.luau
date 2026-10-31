--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)

export type TestReport = {
	casesTested: number,
}

local ResponsiveUIRulesTests = {}

local function expectNear(actual: number, expected: number, label: string)
	if math.abs(actual - expected) > 0.000001 then
		error(`[ResponsiveUIRulesTests] {label}: expected {expected}, got {actual}`, 3)
	end
end

function ResponsiveUIRulesTests.Run(): TestReport
	local referenceSize = GameConfig.HUD.DESKTOP_UI_REFERENCE_SIZE
	expectNear(
		ResponsiveUIRules.GetDesktopContentScale(referenceSize),
		GameConfig.HUD.DESKTOP_UI_MIN_SCALE,
		"reference viewport desktop enlargement"
	)
	expectNear(
		ResponsiveUIRules.GetDesktopContentScale(Vector2.new(1366, 768)),
		GameConfig.HUD.DESKTOP_UI_MIN_SCALE,
		"768p desktop content enlargement"
	)
	expectNear(
		ResponsiveUIRules.GetDesktopContentScale(Vector2.new(1920, 1080)),
		GameConfig.HUD.DESKTOP_UI_MAX_SCALE,
		"1080p desktop enlargement"
	)
	expectNear(
		ResponsiveUIRules.GetDesktopContentScale(referenceSize * 3),
		GameConfig.HUD.DESKTOP_UI_MAX_SCALE,
		"large viewport cap"
	)
	expectNear(ResponsiveUIRules.GetDesktopContentScale(Vector2.new(667, 375)), 1, "compact mobile remains unscaled")
	expectNear(ResponsiveUIRules.GetDesktopContentScale(Vector2.zero), 1, "invalid viewport fallback")
	expectNear(
		ResponsiveUIRules.GetDesktopPrimaryHudScale(Vector2.new(1366, 768)),
		GameConfig.HUD.DESKTOP_PRIMARY_HUD_MIN_SCALE,
		"768p desktop primary HUD enlargement"
	)
	expectNear(
		ResponsiveUIRules.GetDesktopPrimaryHudScale(Vector2.new(667, 375)),
		1,
		"compact primary HUD remains unscaled"
	)
	expectNear(ResponsiveUIRules.GetDesktopPrimaryHudScale(Vector2.zero), 1, "invalid primary HUD fallback")
	for _, size in { Vector2.new(852, 393), Vector2.new(932, 430), Vector2.new(667, 375), Vector2.new(393, 852) } do
		expectNear(
			ResponsiveUIRules.GetPhoneHudScale(size),
			GameConfig.HUD.PHONE_HUD_SCALE,
			`{size.X}x{size.Y} phone HUD enlargement`
		)
	end
	for _, size in { Vector2.new(1024, 768), Vector2.new(1366, 768), Vector2.new(1920, 1080) } do
		expectNear(ResponsiveUIRules.GetPhoneHudScale(size), 1, `{size.X}x{size.Y} keeps the authored HUD size`)
	end
	expectNear(ResponsiveUIRules.GetPhoneHudScale(Vector2.zero), 1, "zero phone HUD fallback")
	expectNear(ResponsiveUIRules.GetPhoneHudScale(Vector2.new(0 / 0, 393)), 1, "NaN phone HUD fallback")

	local report = table.freeze({ casesTested = 18 })
	print(`[ResponsiveUIRulesTests] Passed {report.casesTested} responsive UI cases`)
	return report
end

return table.freeze(ResponsiveUIRulesTests)
