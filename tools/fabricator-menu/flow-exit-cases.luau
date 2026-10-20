--!strict
-- Execute the real exit-button presenter across active/inactive UI and Output stages.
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
-- EXIT_PRESENTER
local cases = 0
for _, case in
	{
		{ active = false, stage = "UI", want = false },
		{ active = true, stage = "UI", want = false },
		{ active = true, stage = "Output", want = true },
		{ active = true, stage = "UI", want = false },
		{ active = false, stage = "Output", want = false },
	}
do
	presentationActive, presentationStage = case.active, case.stage
	updateExitButton()
	assert(exitButton.Visible == case.want and exitButton.Active == case.want, "One exit surface per stage")
	cases += 1
end
print("Fabricator exit presenter PASS", cases, "checks (production presenter)")
