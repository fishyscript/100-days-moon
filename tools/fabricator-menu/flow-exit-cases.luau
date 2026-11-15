--!strict
-- Real construction, exit presenter/binding/request, and notification timing.
local CONFIG = loadModule("GameConfig").CRAFTING
local FabricatorMenuLayout = loadModule("FabricatorMenuLayout")
local UserInputService = services.UserInputService
local localPlayer = player
local flowGui, exitButton, exitTextConstraint, notificationTextConstraint, exitStroke
local notificationLabel, notificationPill, notificationDot
local presentationActive, presentationStage = false, "UI"
local hologramClickSound, lastHologramClickAt = nil, -math.huge
local notificationRevision, notificationTweens = 0, {}
local notificationTargetHidden = true
local exitEnabledAt, exitRequestPending = math.huge, false
local EXIT_ACTION_NAME = "ExitCraftingFlow"
local CraftingAction = { Exit = 1 }
local packets, bound = {}, {}
local Packets = { CraftingSessionRequest = {
	send = function(packet: any): ()
		table.insert(packets, packet)
	end,
} }
local ContextActionService = {
	BindActionAtPriority = function(_self: any, ...: any): ()
		bound = { ... }
	end,
}
local os = {
	clock = function(): number
		return clock
	end,
}
-- EXIT_PRESENTER
local cases = 0
local function check(value: boolean, message: string): ()
	assert(value, message)
	cases += 1
end
createExitGui()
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
	check(exitButton.Visible == case.want and exitButton.Active == case.want, "One exit surface per stage")
end
presentationActive, presentationStage = true, "Output"
for _, case in
	{
		{ Enum.PreferredInput.KeyboardAndMouse, "[Q] Exit" },
		{ Enum.PreferredInput.Gamepad, "[B] Exit" },
		{ Enum.PreferredInput.Touch, "Exit" },
	}
do
	UserInputService.PreferredInput = case[1]
	updateExitButton()
	check(exitButton.Text == case[2], "Exit label follows input")
end
for _, placement in
	{
		{ input = Enum.PreferredInput.KeyboardAndMouse, anchor = CONFIG.DESKTOP_EXIT_CORNER, right = true },
		{ input = Enum.PreferredInput.Touch, anchor = CONFIG.TOUCH_EXIT_BOTTOM, right = false },
	}
do
	UserInputService.PreferredInput = placement.input
	for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390) } do
		offlineViewport = size
		updateExitButton()
		local position, half = exitButton.Position, exitButton.Size.X.Offset / 2
		check(
			exitButton.AnchorPoint == Vector2.new(0.5, 0.5)
				and position.X.Scale == placement.anchor.X.Scale
				and position.X.Offset == (if placement.right then -half else 0)
				and position.Y.Scale == placement.anchor.Y.Scale
				and position.Y.Offset == -exitButton.Size.Y.Offset / 2,
			"Exit centre-anchored at its placement, clear of the HUD hotbar"
		)
	end
end
for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390) } do
	offlineViewport = size
	updateExitButton()
	check(exitButton.Size.Y.Offset >= 44 and exitTextConstraint.MinTextSize >= 11, "Exit touch/text minimum")
	check(
		exitStroke.BorderStrokePosition == Enum.BorderStrokePosition.Inner and exitStroke.Thickness == 3,
		"Exit inner HUD border"
	)
	check(
		notificationLabel.AbsolutePosition.Y + notificationLabel.AbsoluteSize.Y < exitButton.AbsolutePosition.Y,
		"Toast above button"
	)
	check(
		notificationPill.AbsolutePosition == notificationLabel.AbsolutePosition
			and notificationPill.AbsoluteSize == notificationLabel.AbsoluteSize,
		"Pill covers padded label and dot"
	)
	check(notificationDot.AbsolutePosition.X >= notificationPill.AbsolutePosition.X, "Toast dot inside pill")
	-- v3: the toast sits over the empty bottom of the card grid, clear of the side columns.
	local m = FabricatorMenuLayout.GetMetrics(size, CONFIG.MENU.UI)
	local gridLeft = m.SIDE_MARGIN + m.LEVELS_WIDTH + m.COLUMN_GAP
	check(
		notificationPill.AbsolutePosition.X >= gridLeft - 0.5
			and notificationPill.AbsolutePosition.X + notificationPill.AbsoluteSize.X <= gridLeft + m.GRID_WIDTH + 0.5,
		`Toast stays inside the grid column at {size.X}: {notificationPill.AbsolutePosition.X}+{notificationPill.AbsoluteSize.X} vs {gridLeft}+{m.GRID_WIDTH}`
	)
	check(notificationLabel.AbsolutePosition.Y > m.PANEL_Y, "Toast never covers the panel headings")
end
bindExitAction()
check(
	bound[1] == EXIT_ACTION_NAME
		and bound[3] == false
		and bound[5] == Enum.KeyCode.Q
		and bound[6] == Enum.KeyCode.ButtonB,
	"Existing Q/B binding"
)
exitEnabledAt = clock + CONFIG.EXIT_ARM_DELAY_SECONDS
handleExitAction("", Enum.UserInputState.Begin, {})
check(#packets == 0, "Arm delay still guards exit")
task.wait(CONFIG.EXIT_ARM_DELAY_SECONDS)
handleExitAction("", Enum.UserInputState.Begin, {})
handleExitAction("", Enum.UserInputState.Begin, {})
check(
	#packets == 1 and packets[1].action == CraftingAction.Exit and next(packets[1], "action") == nil,
	"One existing Exit packet"
)
showNotification("Rejected", false)
task.wait(CONFIG.NOTIFICATION.TWEEN_SECONDS)
check(
	notificationLabel.Visible
		and notificationLabel.Text == "Rejected"
		and notificationDot.ImageColor3 == CONFIG.MENU.UI.COLORS.RED,
	"Error notification"
)
check(
	notificationLabel.TextColor3 == CONFIG.MENU.UI.COLORS.WHITE and notificationPill.ImageTransparency == 0.79,
	"HUD pill colors"
)
showNotification("Accepted", true)
task.wait(CONFIG.NOTIFICATION.TWEEN_SECONDS)
check(
	notificationDot.ImageColor3 == CONFIG.MENU.UI.COLORS.GREEN and notificationLabel.Text == "Accepted",
	"New notification replaces old"
)
task.wait(CONFIG.NOTIFICATION.DISPLAY_SECONDS + CONFIG.NOTIFICATION.TWEEN_SECONDS)
check(not notificationLabel.Visible, "Notification expires on existing timing")
showNotification("Mid fade", false)
task.wait(0.01)
player:SetAttribute("ReducedHudMotion", true)
check(notificationLabel.TextTransparency == 0, "Enabling reduced motion settles the active toast immediately")
showNotification("Instant", false)
check(
	notificationLabel.TextTransparency == 0 and notificationPill.ImageTransparency == 0.79,
	"Reduced notification instant"
)
player:SetAttribute("ReducedHudMotion", false)
flowGui:Destroy()
offlineViewport = Vector2.new(1200, 800)
print("Fabricator flow HUD PASS", cases, "checks (production exit and toast)")
