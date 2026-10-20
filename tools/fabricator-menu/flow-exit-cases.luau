--!strict
-- Execute the real exit-button presenter across menu/output/fallback states.
local CONFIG = loadModule("GameConfig").CRAFTING
local UserInputService = services.UserInputService
local ResponsiveUIRules = {
	GetDesktopContentScale = function()
		return 1
	end,
}
local flowGui = Instance.new("ScreenGui")
local exitButton = Instance.new("TextButton")
local exitTextConstraint, notificationTextConstraint, exitStroke, notificationStroke = {}, {}, {}, {}
local presentationActive, presentationStage = false, "UI"
local resourceGui = nil
-- EXIT_PRESENTER
local cases = 0
for _, case in
	{
		{ active = false, stage = "UI", name = CONFIG.MENU.SCREEN_GUI_NAME, want = false },
		{ active = true, stage = "UI", name = CONFIG.MENU.SCREEN_GUI_NAME, want = false },
		{ active = true, stage = "Output", name = CONFIG.MENU.SCREEN_GUI_NAME, want = true },
		{ active = true, stage = "UI", name = CONFIG.MENU.SCREEN_GUI_NAME, want = false },
		{ active = true, stage = "UI", name = CONFIG.RESOURCE_UI_NAME, want = true },
	}
do
	presentationActive, presentationStage = case.active, case.stage
	resourceGui = { Name = case.name }
	updateExitButton()
	assert(exitButton.Visible == case.want and exitButton.Active == case.want, "One exit surface per stage")
	cases += 1
end
print("Fabricator exit presenter PASS", cases, "checks (production presenter)")
