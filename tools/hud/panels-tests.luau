--!strict
-- Appended to the shared HUD engine doubles by run-panels-tests.mjs.
local originalNew = Instance.new
function Instance.new(class: string): any
	local instance = originalNew(class)
	instance.InputBegan = makeSignal()
	instance.InputChanged = makeSignal()
	instance.InputEnded = makeSignal()
	instance.Modal = false
	instance.Active = false
	instance.ScrollingEnabled = true
	instance.AutomaticCanvasSize = Enum.AutomaticSize.None
	instance.CanvasSize = UDim2.fromOffset(0, 0)
	instance.Scale = 1
	instance.LayoutOrder = 0
	instance.AbsoluteContentSize = Vector2.new(0, 700)
	instance._cloneFactory = Instance.new
	return instance
end
local originalIsA = methods.IsA
function methods:IsA(class: string): boolean
	return (self.ClassName == "Part" and class == "BasePart")
		or (class == "LuaSourceContainer" and (self.ClassName == "LocalScript" or self.ClassName == "Script" or self.ClassName == "ModuleScript"))
		or (self.ClassName == "ScrollingFrame" and class == "GuiObject")
		or originalIsA(self, class)
end
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child: " .. name)
end
function methods:Fire(...: any): ()
	self.Event:Fire(...)
end
local localPlayer = Instance.new("Player")
local workspace = Instance.new("Workspace")
local UserInputService = Instance.new("UserInputService")
UserInputService.WindowFocusReleased = makeSignal()
local focusedTextBox: any = nil
local mousePosition = Vector2.new(0, 0)
local lastInputType = Enum.UserInputType.MouseMovement
-- One GuiService double, so tests can read the gamepad selection HUDPanels sets.
local guiService: any = {
	SelectedObject = nil,
	IsTenFootInterface = function(_self: any): boolean
		return false
	end,
}
function UserInputService:GetFocusedTextBox(): any
	return focusedTextBox
end
function UserInputService:GetMouseLocation(): any
	return mousePosition
end
function UserInputService:GetLastInputType(): any
	return lastInputType
end
local actions: { [string]: any } = {}
local ContextActionService: any = {}
function ContextActionService:BindAction(name: string, callback: (...any) -> any, touchButton: boolean, ...: any): ()
	expect(actions[name] == nil, "Guide action must not bind twice")
	actions[name] = { callback = callback, touchButton = touchButton, inputs = { ... } }
end
function ContextActionService:UnbindAction(name: string): ()
	actions[name] = nil
end
local tweens = TweenService.created
local cursorPreference = false
local panelCursorOpen = false
local CameraModeController: any = { CursorStateChanged = makeSignal() }
function CameraModeController.IsCursorUnlocked(): boolean
	return cursorPreference or panelCursorOpen
end
function CameraModeController.SetHudPanelOpen(open: boolean): ()
	panelCursorOpen = open
	CameraModeController.CursorStateChanged:Fire(CameraModeController.IsCursorUnlocked())
end
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	Vector2 = Vector2,
	Vector3 = Vector3,
	UDim = UDim,
	UDim2 = UDim2,
	Color3 = Color3,
	TweenInfo = TweenInfo,
	task = task,
	-- The Tutorial row's confirm window reads os.clock (TutorialSkipClient).
	os = setmetatable({
		clock = function(): number
			return clockNow
		end,
	}, { __index = os }),
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "Workspace" then
				return workspace
			elseif name == "UserInputService" then
				return UserInputService
			elseif name == "ContextActionService" then
				return ContextActionService
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return moduleToken("ReplicatedStorage")
			elseif name == "GuiService" then
				return guiService
			end
			error("Unexpected service in local event-driven panels: " .. name)
		end,
	},
}, { __index = getfenv() })
-- Records UI cues; SoundCues itself is client audio with no offline engine.
local cuePlays: { { name: string, pitch: number? } } = {}
local function takeCues(): { [string]: number? }
	local played: { [string]: number? } = {}
	for _, play in cuePlays do
		played[play.name] = play.pitch or 1
	end
	table.clear(cuePlays)
	return played
end
local SoundCues: any = {
	play = function(name: string, options: any?): ()
		table.insert(cuePlays, { name = name, pitch = if options then options.pitch else nil })
	end,
	playAt = function(name: string, _target: any, options: any?): ()
		table.insert(cuePlays, { name = name, pitch = if options then options.pitch else nil })
	end,
	preload = function(): () end,
}
-- The Tutorial row's skip command (docs/specs/skip-tutorial.md); ByteNet has no offline engine.
local skipSends = 0
local FoundationNetwork: any = {
	TutorialCommandAction = { SkipTutorial = 8 },
	Packets = {
		TutorialCommand = {
			send = function(request: any): ()
				if request.action == 8 then
					skipSends += 1
				end
			end,
		},
	},
}
local modules: any = {
	GameConfig = GameConfig,
	CameraModeController = CameraModeController,
	SoundCues = SoundCues,
	FoundationNetwork = FoundationNetwork,
	HUDHotbar = { Start = function(_controller: any): () end },
	HUDVitals = { Start = function(_controller: any): () end },
	HUDDay = { Start = function(_controller: any): () end },
	HUDClock = { Start = function(_controller: any): () end },
	HUDHints = { Start = function(_controller: any): () end },
	HUDBanner = { Start = function(...: any): () end },
	HUDResults = { Start = function(_controller: any): () end },
	HUDCrewmates = { Start = function(_controller: any): () end },
	HUDNotificationView = { Start = function(_controller: any): () end },
	HUDResponsive = { Start = function(_controller: any): () end },
}
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local loaded, message = loadstring(assert(sources[name], "Missing production source: " .. name), "@" .. name)
	assert(loaded, message)
	setfenv(loaded, environment)
	local result = loaded()
	modules[name] = result
	return result
end
GameConfig.FOUNDATION = environment.require("FoundationConfig")
local HUDConfig = environment.require("HUDConfig")
local Settings = environment.require("PlayerSettingsClient")
local TutorialSkipClient = environment.require("TutorialSkipClient")
-- FoundationUIClient starts it in production.
TutorialSkipClient.Start("Game")
local HUDPanels = environment.require("HUDPanels")
local CONFIG = HUDConfig.PANELS
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local PULSE = GameConfig.FOUNDATION.HUD.FIELD_MANUAL
local expectedGuide = {
	{
		"1/ KEEP THE SHIELD ON",
		"Mine rocks with your pickaxe. Bring the pieces to the shield machine. If it runs out, the shield turns off!",
	},
	{ "2/ WATCH YOUR AIR", "The O₂ bar is your air. It goes down outside the shield. Go back inside to fill it up." },
	{ "3/ EAT FOOD", "When your food square gets low, eat food you find." },
	{ "4/ SAVE ASTRONAUTS", "Find lost astronauts on the Moon. Bring them back inside the shield." },
	{ "5/ MAKE BETTER GEAR", "Put rocks in the grinder. Then build tools and weapons at the fabricator." },
	{
		"6/ STOP THE ALIENS",
		"Aliens will attack the shield. Fight them with your pickaxe or weapons. Stick with your crew!",
	},
	{ "7/ REACH DAY 100", "Stay alive for 100 days to win!" },
}
local function closeOf(panel: any): any
	return panel:FindFirstChild("Holder"):FindFirstChild("BottomH"):FindFirstChild("CloseB")
end
local function scrollOf(panel: any): any
	return panel:FindFirstChild("Holder"):FindFirstChild("ScrollingFrame")
end
local function makePanel(gui: any, name: string): any
	local panel = child(gui, "Frame", name)
	panel.Visible = false
	local holder = child(panel, "ImageLabel", "Holder")
	child(holder, "Frame", "Top")
	local scroll = child(holder, "ScrollingFrame", "ScrollingFrame")
	child(scroll, "UIListLayout", "UIListLayout")
	child(child(holder, "Frame", "BottomH"), "ImageButton", "CloseB")
	return panel
end
local function makeRoot(): any
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.Enabled = true
	local main = child(gui, "Frame", "Main")
	local buttons = child(main, "Frame", "ButtonsH")
	child(buttons, "UIListLayout", "UIListLayout")
	child(buttons, "ImageButton", "GuideB")
	child(buttons, "ImageButton", "SettingsB")
	local guide = makePanel(gui, "GuideF")
	for index = 1, 7 do
		local row = child(scrollOf(guide), "ImageLabel", "H1")
		row.LayoutOrder = index
		local title = child(row, "TextLabel", "MainName")
		title.Text = "1/ POWER THE SHEILD"
		title.TextSize = 31
		local body = child(row, "TextLabel", "T")
		body.Text = "ARTIST BODY"
		body.TextSize = 19
		child(row, "ImageLabel", "Line")
	end
	local settings = makePanel(gui, "SettingsF")
	for _, name in { "MusicH", "SoundsH" } do
		local row = child(scrollOf(settings), "Frame", name)
		child(row, "TextLabel", "T")
		local track = child(row, "ImageLabel", "Line")
		track.AbsolutePosition = Vector2.new(100, 100)
		track.AbsoluteSize = Vector2.new(200, 8)
		local knob = child(track, "ImageButton", "NavigatorB")
		knob.AbsoluteSize = Vector2.new(20, 20)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.new(1, 0, 0.5, 3)
		knob.AbsolutePosition = Vector2.new(280, 94)
	end
	for _, name in { "PerformanceH", "CameraShakeH" } do
		local row = child(scrollOf(settings), "Frame", name)
		child(row, "TextLabel", "T")
		local buttonsHolder = child(row, "Frame", "Buttons")
		local on = child(buttonsHolder, "ImageButton", "OnB")
		local off = child(buttonsHolder, "ImageButton", "OffB")
		on.Image = "ARTIST ON"
		off.Image = "ARTIST OFF"
		child(on, "StringValue", "GreenV").Value = name .. "-green"
		child(on, "StringValue", "GreyV").Value = name .. "-on-grey"
		child(off, "StringValue", "RedV").Value = name .. "-red"
		child(off, "StringValue", "GreyV").Value = name .. "-off-grey"
	end
	-- The artist's hidden sample row; the Tutorial row is a copy of it.
	local template = child(scrollOf(settings), "Frame", "Template")
	template.Visible = false
	child(template, "TextLabel", "T").Text = "Template"
	local templateButtons = child(template, "Frame", "Buttons")
	local templateOn = child(templateButtons, "ImageButton", "OnB")
	local templateOff = child(templateButtons, "ImageButton", "OffB")
	child(templateOn, "TextLabel", "T").Text = "ON"
	child(templateOff, "TextLabel", "T").Text = "OFF"
	child(templateOn, "StringValue", "GreenV").Value = "tutorial-green"
	child(templateOn, "StringValue", "GreyV").Value = "tutorial-on-grey"
	child(templateOff, "StringValue", "RedV").Value = "tutorial-red"
	child(templateOff, "StringValue", "GreyV").Value = "tutorial-off-grey"
	return main
end
local root: any = nil
local groupVisible = false
local registered: { [any]: string } = {}
local registrations = 0
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.IsGroupVisible(group: string): boolean
	expect(group == "buttons", "Panels query only the buttons group")
	return groupVisible and root ~= nil and root.Visible
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "buttons" and piece.Name == "ButtonsH", "Only artist ButtonsH is registered")
	expect(registered[piece] == nil, "Duplicate button registration")
	registered[piece] = group
	registrations += 1
	piece.Visible = Controller.IsGroupVisible(group)
	return function(): ()
		registered[piece] = nil
		piece.Visible = false
	end
end
local function changeRoot(nextRoot: any): ()
	root = nextRoot
	Controller.Changed:Fire()
	advance(0)
end
local function visibility(visible: boolean, wholeVisible: boolean?): ()
	groupVisible = visible
	if root then
		root.Visible = wholeVisible ~= false
		root.Parent.Enabled = wholeVisible ~= false
		root:FindFirstChild("ButtonsH").Visible = visible and wholeVisible ~= false
	end
	Controller.Changed:Fire()
	advance(0)
end
local function press(button: any): ()
	button.Activated:Fire()
	advance(0)
end
local function action(state: any?): any
	local bound = assert(actions[CONFIG.GUIDE_ACTION_NAME], "G action missing")
	return bound.callback(CONFIG.GUIDE_ACTION_NAME, state or Enum.UserInputState.Begin, {})
end
local function panel(main: any, name: string): any
	return main.Parent:FindFirstChild(name)
end
local function button(main: any, name: string): any
	return main:FindFirstChild("ButtonsH"):FindFirstChild(name)
end
local function expectClosed(main: any, message: string): ()
	for _, name in { "GuideF", "SettingsF" } do
		local frame = panel(main, name)
		expect(not frame.Visible and not closeOf(frame).Modal, message .. " " .. name)
	end
	expect(not panelCursorOpen, message .. " releases camera panel state")
	expect(localPlayer:GetAttribute(ATTRIBUTES.PANEL_OPEN) == nil, message .. " clears panel focus")
	expect(actions[CONFIG.CLOSE_ACTION_NAME] == nil, message .. " unbinds gamepad close")
end
local function guideRows(main: any): { any }
	local rows = {}
	for _, row in scrollOf(panel(main, "GuideF")):GetChildren() do
		if row:IsA("ImageLabel") and row.Visible and row.Name ~= "H1" then
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a: any, b: any): boolean
		return a.LayoutOrder < b.LayoutOrder
	end)
	return rows
end
local function input(kind: any, x: number): any
	local object = Instance.new("InputObject")
	object.UserInputType = kind
	object.UserInputState = Enum.UserInputState.Begin
	object.Position = Vector3.new(x, 104, 0)
	return object
end
local function move(object: any, x: number): ()
	object.Position = Vector3.new(x, 104, 0)
	object.UserInputState = Enum.UserInputState.Change
	UserInputService.InputChanged:Fire(object)
	advance(0)
end
local function release(object: any): ()
	object.UserInputState = Enum.UserInputState.End
	UserInputService.InputEnded:Fire(object)
	advance(0)
end
local function near(actual: number, expected: number, message: string): ()
	expect(
		math.abs(actual - expected) < 0.00001,
		message .. " expected " .. tostring(expected) .. " got " .. tostring(actual)
	)
end
local changes: { any } = {}
local commits: { any } = {}
local changeConnection = Settings.Changed:Connect(function(name: string, value: any): ()
	table.insert(changes, { name = name, value = value })
end)
local commitConnection = Settings.Committed:Connect(function(name: string, value: any): ()
	table.insert(commits, { name = name, value = value })
end)
expect(Settings.Get("MusicVolume") == 1 and Settings.Get("SoundEffectsVolume") == 1, "Volume defaults")
expect(
	Settings.Get("PerformanceMode") == false
		and Settings.Get("CameraShake") == true
		and Settings.Get("ReturnWaypoint") == true,
	"Toggle defaults"
)
Settings.Set("MusicVolume", 0.25)
expect(#changes == 1 and #commits == 0 and changes[1].name == "MusicVolume", "Set is immediate without commit")
Settings.Set("MusicVolume", 0.25)
expect(#changes == 1, "Unchanged settings do not duplicate Changed")
Settings.Commit("MusicVolume")
expect(
	#commits == 1 and commits[1].name == "MusicVolume" and commits[1].value == 0.25,
	"Commit publishes current local value"
)
Settings.Set("MusicVolume", 5)
expect(Settings.Get("MusicVolume") == 1, "Local numeric settings clamp high")
Settings.Set("MusicVolume", -5)
expect(Settings.Get("MusicVolume") == 0, "Local numeric settings clamp low")
for _, invalid in { math.huge, -math.huge, 0 / 0 } do
	Settings.Set("MusicVolume", invalid)
	expect(Settings.Get("MusicVolume") == 1, "Nonfinite values use configured default")
end
Settings.Set("MusicVolume", 1)
table.clear(changes)
table.clear(commits)

local first = makeRoot()
changeRoot(first)
local stop = HUDPanels.Start(Controller)
advance(0)
expectClosed(first, "Initial panels")
expect(not first:FindFirstChild("ButtonsH").Visible and #tweens == 0, "Opening stage has no buttons/pulse")
local binding = assert(actions[CONFIG.GUIDE_ACTION_NAME])
expect(
	not binding.touchButton and #binding.inputs == 1 and binding.inputs[1] == HUDConfig.GUIDE_KEY_CODE,
	"CAS binds only configured Guide key without movement capture"
)
action()
expectClosed(first, "Hidden group ignores G")
visibility(true)
expect(registered[first:FindFirstChild("ButtonsH")] == "buttons", "Buttons registered")
expect(#tweens >= 1, "First visible Guide starts attention")
local scale = button(first, "GuideB"):FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(scale ~= nil and scale:IsA("UIScale"), "Attention owns a runtime UIScale")
local pulseStart = #tweens
local totalPulses = 0
local tweenIndex = 1
while tweenIndex <= #tweens do
	local tween = tweens[tweenIndex]
	expect(tween.info.Time == PULSE.ATTENTION_PULSE_SECONDS, "Pulse duration from existing config")
	expect(
		tween.info.EasingStyle == Enum.EasingStyle.Sine and tween.info.EasingDirection == Enum.EasingDirection.InOut,
		"Pulse uses Sine InOut"
	)
	if tween.props.Scale == PULSE.ATTENTION_PULSE_SCALE then
		totalPulses += tween.info.RepeatCount + 1
	end
	advance(tween.info.Time * (tween.info.RepeatCount + 1) * (if tween.info.Reverses then 2 else 1))
	tweenIndex += 1
	expect(tweenIndex < 30, "Attention is bounded")
end
expect(totalPulses == PULSE.ATTENTION_PULSE_COUNT, "Attention performs configured pulse count")
near(scale.Scale, 1, "Completed attention resets scale")
local completedPulseCount = #tweens
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
visibility(false)
visibility(true)
expect(#tweens == completedPulseCount, "Attention does not repeat on visibility changes")

local guide = panel(first, "GuideF")
local settings = panel(first, "SettingsF")
local guideButton = button(first, "GuideB")
local settingsButton = button(first, "SettingsB")
press(guideButton)
expect(guide.Visible and closeOf(guide).Modal and panelCursorOpen, "Guide opens with Modal and camera cursor state")
expect(not settings.Visible and not closeOf(settings).Modal, "Guide closes Settings")
Controller.Changed:Fire()
expect(guide.Visible, "Ordinary controller notification does not close Guide")
press(guideButton)
expectClosed(first, "Guide button toggles closed")
action()
expect(guide.Visible, "Configured G opens Guide")
action(Enum.UserInputState.End)
expect(guide.Visible, "G release does not toggle")
focusedTextBox = Instance.new("TextBox")
action()
expect(guide.Visible, "Focused TextBox blocks G")
focusedTextBox = nil
action()
expectClosed(first, "G toggles closed")
press(guideButton)
press(settingsButton)
expect(
	settings.Visible and closeOf(settings).Modal and not guide.Visible and not closeOf(guide).Modal,
	"Settings opens exclusively"
)
press(settingsButton)
expectClosed(first, "Settings button toggles closed")
for _, name in { "GuideF", "SettingsF" } do
	press(if name == "GuideF" then guideButton else settingsButton)
	press(closeOf(panel(first, name)))
	expectClosed(first, "CloseB closes " .. name)
end
cursorPreference = true
press(guideButton)
press(closeOf(guide))
expect(CameraModeController.IsCursorUnlocked(), "Closing preserves manually unlocked preference")
cursorPreference = false
press(guideButton)
visibility(false, false)
expectClosed(first, "Whole HUD hide closes panels")
visibility(true, true)
expectClosed(first, "HUD restore keeps panels closed")
press(settingsButton)
visibility(false)
expectClosed(first, "Buttons eligibility loss closes panels")
visibility(true)

expect(#HUDConfig.GUIDE.SECTIONS == #expectedGuide, "Guide has seven configured sections")
local rows = guideRows(first)
expect(#rows == #expectedGuide, "Exactly seven runtime rows")
local authoredCount = 0
for _, row in scrollOf(guide):GetChildren() do
	if row.Name == "H1" then
		authoredCount += 1
		expect(not row.Visible, "Every authored H1 stays hidden")
	end
end
expect(authoredCount == 7, "Authored rows are preserved")
for index, expected in expectedGuide do
	local configured = HUDConfig.GUIDE.SECTIONS[index]
	expect(
		configured.title == expected[1] and configured.body == expected[2],
		"Guide config matches approved copy " .. tostring(index)
	)
	local row = rows[index]
	expect(
		row:FindFirstChild("MainName").Text == expected[1] and row:FindFirstChild("T").Text == expected[2],
		"Guide renders configured text " .. tostring(index)
	)
	expect(
		row:FindFirstChild("MainName").TextSize == 31 and row:FindFirstChild("T").TextSize == 19,
		"Guide preserves artist text styles"
	)
end
local guideScroll = scrollOf(guide)
expect(guideScroll.ScrollingEnabled, "Guide scroll works on touch")
expect(
	guideScroll.AutomaticCanvasSize == Enum.AutomaticSize.Y or guideScroll.CanvasSize.Y.Offset >= 700,
	"Canvas fits list content"
)
expect(not scrollOf(settings):FindFirstChild("Template").Visible, "Settings Template remains hidden")

press(settingsButton)
local settingsScroll = scrollOf(settings)
local musicTrack = settingsScroll:FindFirstChild("MusicH"):FindFirstChild("Line")
local musicKnob = musicTrack:FindFirstChild("NavigatorB")
local soundsTrack = settingsScroll:FindFirstChild("SoundsH"):FindFirstChild("Line")
local soundsKnob = soundsTrack:FindFirstChild("NavigatorB")
local knobY = musicKnob.Position.Y
local mouse = input(Enum.UserInputType.MouseButton1, 155)
musicTrack.InputBegan:Fire(mouse)
near(Settings.Get("MusicVolume"), 0.25, "Mouse track tap accounts for knob width")
expect(#commits == 0 and not settingsScroll.ScrollingEnabled, "Drag is local and prevents scroller stealing input")
move(input(Enum.UserInputType.MouseMovement, 245), 245)
near(Settings.Get("MusicVolume"), 0.75, "Mouse movement updates slider")
move(input(Enum.UserInputType.MouseMovement, 900), 900)
near(Settings.Get("MusicVolume"), 1, "Mouse clamps right")
move(input(Enum.UserInputType.MouseMovement, -50), -50)
near(Settings.Get("MusicVolume"), 0, "Mouse clamps left")
near(musicKnob.Position.X.Scale, 0, "Knob left endpoint scale")
near(musicKnob.Position.X.Offset, 10, "Knob stays inside track left edge")
expect(
	musicKnob.Position.Y.Scale == knobY.Scale and musicKnob.Position.Y.Offset == knobY.Offset,
	"Slider preserves artist vertical placement"
)
release(mouse)
expect(#commits == 1 and commits[1].name == "MusicVolume" and commits[1].value == 0, "Mouse release commits once")
expect(settingsScroll.ScrollingEnabled, "Release restores touch scrolling")
release(mouse)
expect(#commits == 1, "Repeated release cannot double commit")
local touch = input(Enum.UserInputType.Touch, 200)
soundsTrack.InputBegan:Fire(touch)
near(Settings.Get("SoundEffectsVolume"), 0.5, "Touch track tap")
move(input(Enum.UserInputType.Touch, 290), 290)
near(Settings.Get("SoundEffectsVolume"), 0.5, "Other touch cannot steal slider")
move(touch, 155)
near(Settings.Get("SoundEffectsVolume"), 0.25, "Same touch moves slider")
release(input(Enum.UserInputType.Touch, 290))
expect(#commits == 1, "Other touch cannot commit slider")
move(touch, 999)
near(Settings.Get("SoundEffectsVolume"), 1, "Touch clamps right")
near(soundsKnob.Position.X.Offset, -10, "Knob stays inside track right edge")
move(touch, -100)
near(Settings.Get("SoundEffectsVolume"), 0, "Touch clamps left")
release(touch)
expect(#commits == 2 and commits[2].name == "SoundEffectsVolume", "Touch release commits sound value")
Settings.Set("MusicVolume", 0.5)
musicKnob.AbsolutePosition = Vector2.new(190, 94)
local grab = input(Enum.UserInputType.MouseButton1, 205)
musicKnob.InputBegan:Fire(grab)
near(Settings.Get("MusicVolume"), 0.5, "Knob press retains grab offset")
move(input(Enum.UserInputType.MouseMovement, 250), 250)
near(Settings.Get("MusicVolume"), 0.75, "Knob drag uses pointer-to-center offset")
release(grab)
for _, touchFirst in { true, false } do
	Settings.Set("MusicVolume", 0.5)
	musicKnob.AbsolutePosition = Vector2.new(190, 94)
	local grip = input(Enum.UserInputType.Touch, 205)
	local firstSignal = if touchFirst then musicKnob.InputBegan else musicTrack.InputBegan
	local secondSignal = if touchFirst then musicTrack.InputBegan else musicKnob.InputBegan
	firstSignal:Fire(grip)
	secondSignal:Fire(grip)
	near(Settings.Get("MusicVolume"), 0.5, "Knob touch keeps grab offset for either input delivery order")
	move(grip, 250)
	near(Settings.Get("MusicVolume"), 0.75, "Touch knob drag preserves grip")
	local commitsBefore = #commits
	release(grip)
	expect(#commits == commitsBefore + 1, "Parent and knob input delivery produce one commit")
end
local beforeInvalid = #commits
musicTrack.AbsoluteSize = Vector2.new(10, 8)
local oversized = input(Enum.UserInputType.Touch, 200)
musicTrack.InputBegan:Fire(oversized)
near(Settings.Get("MusicVolume"), 0.75, "Oversized knob cannot divide by zero or mutate value")
release(oversized)
expect(#commits == beforeInvalid and settingsScroll.ScrollingEnabled, "Invalid track does not start a drag or commit")
musicTrack.AbsoluteSize = Vector2.new(0, 8)
local zeroWidth = input(Enum.UserInputType.MouseButton1, 200)
musicTrack.InputBegan:Fire(zeroWidth)
near(Settings.Get("MusicVolume"), 0.75, "Zero-width track is inert")
release(zeroWidth)
expect(#commits == beforeInvalid, "Invalid-width track has no commit")
musicTrack.AbsoluteSize = Vector2.new(200, 8)
local focusDrag = input(Enum.UserInputType.Touch, 155)
musicTrack.InputBegan:Fire(focusDrag)
UserInputService.WindowFocusReleased:Fire()
release(focusDrag)
expect(#commits == beforeInvalid and settingsScroll.ScrollingEnabled, "Focus loss cancels drag without commit")
local cancelledInput = input(Enum.UserInputType.Touch, 200)
musicTrack.InputBegan:Fire(cancelledInput)
cancelledInput.UserInputState = Enum.UserInputState.Cancel
UserInputService.InputEnded:Fire(cancelledInput)
expect(
	#commits == beforeInvalid and settingsScroll.ScrollingEnabled,
	"Cancelled touch restores scrolling without commit"
)
local cancelled = input(Enum.UserInputType.Touch, 155)
musicTrack.InputBegan:Fire(cancelled)
press(closeOf(settings))
release(cancelled)
expect(
	#commits == beforeInvalid and settingsScroll.ScrollingEnabled,
	"Panel close cancels drag without commit and restores scrolling"
)
local beforeClosed = Settings.Get("MusicVolume")
musicTrack.InputBegan:Fire(input(Enum.UserInputType.MouseButton1, 290))
near(Settings.Get("MusicVolume"), beforeClosed, "Hidden slider ignores input")
press(settingsButton)
for _, entry in
	{
		{ "PerformanceH", "PerformanceMode", false },
		{ "CameraShakeH", "CameraShake", true },
		{ CONFIG.RETURN_WAYPOINT_ROW_NAME, "ReturnWaypoint", true },
	}
do
	local rowButtons = settingsScroll:FindFirstChild(entry[1]):FindFirstChild("Buttons")
	local on = rowButtons:FindFirstChild("OnB")
	local off = rowButtons:FindFirstChild("OffB")
	local function expectArt(enabled: boolean): ()
		expect(
			on.Image == on:FindFirstChild(if enabled then "GreenV" else "GreyV").Value,
			"On image comes from StringValue"
		)
		expect(
			off.Image == off:FindFirstChild(if enabled then "GreyV" else "RedV").Value,
			"Off image comes from StringValue"
		)
	end
	expectArt(entry[3])
	press(on)
	expect(Settings.Get(entry[2]) == true, "On sets local toggle")
	expectArt(true)
	press(off)
	expect(Settings.Get(entry[2]) == false, "Off sets local toggle")
	expectArt(false)
	Settings.Set(entry[2], true)
	expectArt(true)
end

-- Camera Sensitivity (QA hotfix 7): a copy of the Music row after Sound Effects whose track's
-- 0..1 maps onto 0.2..2.
do
	local row = settingsScroll:FindFirstChild(CONFIG.CAMERA_SENSITIVITY_ROW_NAME)
	local music, sounds = settingsScroll:FindFirstChild("MusicH"), settingsScroll:FindFirstChild("SoundsH")
	expect(row ~= nil and row ~= music and music ~= nil, "Sensitivity row is a copy of the Music row")
	expect(row:FindFirstChild("T").Text == CONFIG.CAMERA_SENSITIVITY_TITLE, "Sensitivity row shows its title")
	local authoredMax = -math.huge
	for _, child in settingsScroll:GetChildren() do
		if
			child ~= row
			and child.Name ~= CONFIG.TUTORIAL_ROW_NAME
			and child.Name ~= CONFIG.RETURN_WAYPOINT_ROW_NAME
			and child:IsA("GuiObject")
		then
			authoredMax = math.max(authoredMax, child.LayoutOrder)
		end
	end
	expect(
		row.LayoutOrder == CONFIG.CAMERA_SENSITIVITY_ROW_LAYOUT_ORDER
			and row.LayoutOrder > math.max(authoredMax, sounds.LayoutOrder)
			and row.LayoutOrder < CONFIG.TUTORIAL_ROW_LAYOUT_ORDER,
		"Sensitivity row sits after every authored row and strictly before the Tutorial row"
	)
	local track = row:FindFirstChild("Line")
	local knob = track:FindFirstChild("NavigatorB")
	near(Settings.Get("CameraSensitivity"), 0.8, "Sensitivity starts at the 0.8 default")
	near(knob.Position.X.Scale, (0.8 - 0.2) / 1.8, "Default sensitivity knob sits a third along")
	local commitsBefore = #commits
	local tap = input(Enum.UserInputType.Touch, 155)
	track.InputBegan:Fire(tap)
	near(Settings.Get("CameraSensitivity"), 0.2 + 0.25 * 1.8, "A quarter along the track is 0.65")
	move(tap, 999)
	near(Settings.Get("CameraSensitivity"), 2, "Sensitivity clamps to 2 on the right")
	move(tap, -100)
	near(Settings.Get("CameraSensitivity"), 0.2, "Sensitivity clamps to 0.2 on the left")
	move(tap, 200)
	near(Settings.Get("CameraSensitivity"), 1.1, "Track middle is 1.1")
	near(knob.Position.X.Scale, 0.5, "Knob follows the mapped value")
	release(tap)
	expect(
		#commits == commitsBefore + 1 and commits[#commits].name == "CameraSensitivity",
		"Sensitivity release commits once"
	)
	near(commits[#commits].value, 1.1, "Sensitivity commit carries the mapped value")
	Settings.Set("CameraSensitivity", 2)
	near(knob.Position.X.Scale, 1, "Maximum sensitivity puts the knob at the right end")
	Settings.Set("CameraSensitivity", 0.8)
end

-- Base Marker (QA hotfix 5): a copy of the Camera Shake toggle row, strictly between the Camera
-- Sensitivity row and the Tutorial row.
do
	local row = settingsScroll:FindFirstChild(CONFIG.RETURN_WAYPOINT_ROW_NAME)
	local cameraShake = settingsScroll:FindFirstChild("CameraShakeH")
	local sensitivity = settingsScroll:FindFirstChild(CONFIG.CAMERA_SENSITIVITY_ROW_NAME)
	expect(
		row ~= nil and row ~= cameraShake and cameraShake ~= nil,
		"Base Marker row is a copy of the Camera Shake row"
	)
	expect(row:FindFirstChild("T").Text == CONFIG.RETURN_WAYPOINT_TITLE, "Base Marker row shows its title")
	expect(CONFIG.RETURN_WAYPOINT_TITLE == "Base Marker", "Base Marker title")
	local authoredMax = -math.huge
	for _, child in settingsScroll:GetChildren() do
		if
			child ~= row
			and child ~= sensitivity
			and child.Name ~= CONFIG.TUTORIAL_ROW_NAME
			and child:IsA("GuiObject")
		then
			authoredMax = math.max(authoredMax, child.LayoutOrder)
		end
	end
	expect(
		row.LayoutOrder == CONFIG.RETURN_WAYPOINT_ROW_LAYOUT_ORDER
			and row.LayoutOrder > authoredMax
			and row.LayoutOrder > sensitivity.LayoutOrder
			and row.LayoutOrder < CONFIG.TUTORIAL_ROW_LAYOUT_ORDER,
		"Base Marker row sits after the authored and Sensitivity rows and strictly before the Tutorial row"
	)
	local commitsBefore = #commits
	local off = row:FindFirstChild("Buttons"):FindFirstChild("OffB")
	press(off)
	expect(
		Settings.Get("ReturnWaypoint") == false
			and #commits == commitsBefore + 1
			and commits[#commits].name == "ReturnWaypoint"
			and commits[#commits].value == false,
		"Base Marker Off commits the setting once"
	)
	Settings.Set("ReturnWaypoint", true)
end

-- The Tutorial row (docs/specs/skip-tutorial.md): a copy of the hidden Template after Camera Shake.
do
	local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
	local SKIP = TUTORIAL.SKIP
	local row = settingsScroll:FindFirstChild(CONFIG.TUTORIAL_ROW_NAME)
	expect(
		row ~= nil and row.Visible and row.LayoutOrder == CONFIG.TUTORIAL_ROW_LAYOUT_ORDER,
		"Tutorial row copies the template"
	)
	expect(not settingsScroll:FindFirstChild("Template").Visible, "the template stays hidden")
	local title = row:FindFirstChild("T")
	local rowButtons = row:FindFirstChild("Buttons")
	local on, off = rowButtons:FindFirstChild("OnB"), rowButtons:FindFirstChild("OffB")
	local offText = off:FindFirstChild("T")
	local function lit(enabled: boolean): boolean
		return on.Image == (if enabled then "tutorial-green" else "tutorial-on-grey")
			and off.Image == (if enabled then "tutorial-off-grey" else "tutorial-red")
	end
	expect(title.Text == SKIP.COPY.TITLE and offText.Text == "OFF" and lit(true), "plain Tutorial row, On lit")
	press(off)
	expect(title.Text == SKIP.COPY.TITLE and skipSends == 0, "Off does nothing before the saved record is known")
	advance(SKIP.CONFIRM_SECONDS + 0.1)
	localPlayer:SetAttribute(SKIP.SKIPPED_ATTRIBUTE_NAME, false)
	localPlayer:SetAttribute(SKIP.REWARD_ELIGIBLE_ATTRIBUTE_NAME, true)
	press(off)
	expect(
		title.Text == string.format(SKIP.COPY.CONFIRM_LOSE_REWARD, TUTORIAL.COMPLETION_REWARD_STAR_DUST)
			and offText.Text == SKIP.COPY.YES
			and skipSends == 0,
		"Off asks first, naming the reward"
	)
	press(off)
	expect(skipSends == 0, "a double tap doesn't skip")
	advance(SKIP.CONFIRM_SECONDS + 0.1)
	expect(title.Text == SKIP.COPY.TITLE and offText.Text == "OFF" and skipSends == 0, "the confirm times out")
	press(off)
	press(on)
	expect(title.Text == SKIP.COPY.TITLE and skipSends == 0, "On cancels the confirm")
	press(off)
	advance(SKIP.CONFIRM_MIN_SECONDS + 0.05)
	press(off)
	expect(skipSends == 1, "YES sends the skip")
	expect(localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false, "a skip hides guidance")
	advance(1)
	expect(lit(false) and title.Text == SKIP.COPY.TITLE and offText.Text == "OFF", "Off lit after a skip")
	for _ = 2, SKIP.MAX_SENDS do
		advance(SKIP.RESEND_SECONDS)
	end
	expect(skipSends == SKIP.MAX_SENDS, "an unmarked skip is sent again, up to MAX_SENDS")
	advance(SKIP.RESEND_SECONDS)
	advance(1)
	expect(
		skipSends == SKIP.MAX_SENDS
			and lit(true)
			and localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == true,
		"a skip the server never marks gives up and shows the saved state again"
	)
	press(off)
	advance(SKIP.CONFIRM_MIN_SECONDS + 0.05)
	press(off)
	expect(skipSends == SKIP.MAX_SENDS + 1, "the skip can be tried again")
	localPlayer:SetAttribute(SKIP.SKIPPED_ATTRIBUTE_NAME, true)
	advance(SKIP.RESEND_SECONDS * SKIP.MAX_SENDS)
	expect(skipSends == SKIP.MAX_SENDS + 1, "no resend once the server marks the skip")
	press(on)
	expect(
		localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == true,
		"On brings hints back after a skip"
	)
	advance(1)
	expect(lit(true), "On lit with hints back")
	press(off)
	advance(1)
	expect(
		localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false
			and skipSends == SKIP.MAX_SENDS + 1
			and lit(false),
		"Off hides them again without asking"
	)
	press(on)
	advance(1)
	workspace:SetAttribute(TUTORIAL.CURRENT_DAY_ATTRIBUTE_NAME, TUTORIAL.GUIDANCE_ENDS_ON_DAY - 1)
	advance(1)
	expect(
		localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == true and lit(true),
		"Hints stay on the day before guidance ends"
	)
	workspace:SetAttribute(TUTORIAL.CURRENT_DAY_ATTRIBUTE_NAME, TUTORIAL.GUIDANCE_ENDS_ON_DAY)
	advance(1)
	expect(
		localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false
			and title.Text == SKIP.COPY.GUIDANCE_OVER
			and lit(false),
		"Day 10 ends guidance, hints turned back on included"
	)
	press(on)
	press(off)
	advance(SKIP.CONFIRM_MIN_SECONDS + 0.05)
	press(off)
	advance(1)
	expect(
		localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false
			and skipSends == SKIP.MAX_SENDS + 1
			and title.Text == SKIP.COPY.GUIDANCE_OVER,
		"Neither button changes anything after day 10"
	)
	workspace:SetAttribute(TUTORIAL.CURRENT_DAY_ATTRIBUTE_NAME, nil)
	advance(1)
end

local oldButtons = first:FindFirstChild("ButtonsH")
local oldScale = scale
local second = makeRoot()
changeRoot(second)
expectClosed(first, "Root replacement closes old panels")
expect(registered[oldButtons] == nil, "Root replacement unregisters old buttons")
expect(#guideRows(first) == 0 and oldScale._destroyed, "Root replacement destroys runtime rows and scale")
expect(
	first.Parent.DescendantAdded:Count() == 0 and first.Parent.DescendantRemoving:Count() == 0,
	"Root replacement releases old structural listeners"
)
expect(
	#guideRows(second) == 7 and #tweens == completedPulseCount,
	"Replacement root binds rows without repeating session pulse"
)
press(guideButton)
expectClosed(first, "Old button handler detached")
press(button(second, "GuideB"))
expect(panel(second, "GuideF").Visible, "Replacement root buttons work")
changeRoot(nil)
expectClosed(second, "Root unbind closes panels")
changeRoot(second)
press(button(second, "SettingsB"))
local secondTrack = scrollOf(panel(second, "SettingsF")):FindFirstChild("MusicH"):FindFirstChild("Line")
local pendingTouch = input(Enum.UserInputType.Touch, 180)
secondTrack.InputBegan:Fire(pendingTouch)
local cleanupCommits = #commits
local staleJobs = table.clone(scheduled)
stop()
expectClosed(second, "Cleanup closes panels")
expect(actions[CONFIG.GUIDE_ACTION_NAME] == nil, "Cleanup unbinds G")
expect(registered[second:FindFirstChild("ButtonsH")] == nil, "Cleanup unregisters buttons")
expect(
	UserInputService.InputChanged:Count() == 0 and UserInputService.InputEnded:Count() == 0,
	"Cleanup disconnects global drag input"
)
expect(UserInputService.WindowFocusReleased:Count() == 0, "Cleanup disconnects focus cancellation")
expect(Controller.Changed:Count() == 0, "Cleanup disconnects controller")
expect(Settings.Changed:Count() == 1, "Cleanup disconnects settings listener, retaining harness observer")
expect(
	#guideRows(second) == 0 and scrollOf(panel(second, "SettingsF")).ScrollingEnabled,
	"Cleanup removes runtime content and restores scrolling"
)
release(pendingTouch)
expect(#commits == cleanupCommits, "Cleanup cancels pending commit")
local cleanupRegistrations = registrations
for _, job in staleJobs do
	job.callback()
end
Controller.Changed:Fire()
advance(0)
expect(registrations == cleanupRegistrations, "Stale callbacks cannot rebind after cleanup")
stop()

-- Fresh module executions represent separate client sessions.
local function newSession(reduced: boolean): (any, () -> (), any)
	localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, reduced)
	modules.HUDPanels = nil
	local view = environment.require("HUDPanels")
	local main = makeRoot()
	changeRoot(main)
	visibility(true)
	local cleanup = view.Start(Controller)
	advance(0)
	return main, cleanup, view
end
local beforeReduced = #tweens
local reducedRoot, reducedStop = newSession(true)
expect(#tweens == beforeReduced, "ReducedHudMotion skips attention")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
visibility(false)
visibility(true)
expect(#tweens == beforeReduced, "Reduced-motion first appearance consumes session attention")
reducedStop()
local pressedRoot, pressedStop = newSession(false)
local playing = tweens[#tweens]
expect(not playing.cancelled and playing.job ~= nil, "Fresh session starts attention")
button(pressedRoot, "GuideB").InputBegan:Fire(input(Enum.UserInputType.Touch, 0))
expect(playing.cancelled and not panel(pressedRoot, "GuideF").Visible, "Touch press stops attention before activation")
press(button(pressedRoot, "GuideB"))
expect(playing.cancelled, "Pressing Guide stops attention")
near(button(pressedRoot, "GuideB"):FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale, 1, "Press resets pulse scale")
pressedStop()
local keyRoot, keyStop = newSession(false)
local keyPulse = tweens[#tweens]
action()
expect(panel(keyRoot, "GuideF").Visible and keyPulse.cancelled, "G opening Guide stops attention")
keyStop()
local motionRoot, motionStop = newSession(false)
local motionPulse = tweens[#tweens]
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
expect(motionPulse.cancelled, "Enabling reduced motion stops an active attention pulse")
near(
	button(motionRoot, "GuideB"):FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale,
	1,
	"Reduced motion resets attention scale"
)
motionStop()
local cleanupRoot, cleanupStop = newSession(false)
local cleanupPulse = tweens[#tweens]
cleanupStop()
expect(
	cleanupPulse.cancelled and button(cleanupRoot, "GuideB"):FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil,
	"Cleanup cancels live pulse and destroys its scale"
)

-- Motion changes presentation only: all logical input/cursor changes happen on the event.
local animatedRoot, animatedStop = newSession(false)
local animatedGuide = panel(animatedRoot, "GuideF")
local animatedSettings = panel(animatedRoot, "SettingsF")
local animatedHelp = button(animatedRoot, "GuideB")
takeCues()
animatedHelp.Activated:Fire()
local openCues = takeCues()
expect(openCues.ui_click == nil and openCues.ui_open ~= nil, "Guide press plays only the open cue")
local guideScale = animatedGuide:FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(
	animatedGuide.Visible and closeOf(animatedGuide).Modal and panelCursorOpen,
	"Open exposes panel and cursor before tween completion"
)
near(guideScale.Scale, HUDConfig.MOTION.PANEL_OPEN.FROM_SCALE, "Panel starts at configured scale")
local animatedRows = guideRows(animatedRoot)
expect(animatedRows[1]:FindFirstChild("T").TextTransparency == 1, "Rows start faded during panel bounce")
local firstProxy = animatedRows[1]:FindFirstChild(HUDConfig.MOTION.PROXY_NAME)
expect(
	firstProxy ~= nil and not firstProxy.Interactable and not firstProxy.Active,
	"Whole-row presentation clone is inert"
)
advance(HUDConfig.MOTION.PANEL_OPEN.DURATION)
near(guideScale.Scale, 1, "Panel lands after configured bounce")
expect(firstProxy.Position.X.Offset < 0, "Entire row background and content start left of authored position")
advance(HUDConfig.MOTION.PANEL_ROW.DURATION)
expect(animatedRows[1]:FindFirstChild("T").TextTransparency == 0, "First row restores authored transparency")
expect(animatedRows[2]:FindFirstChild("T").TextTransparency == 1, "Next row retains configured stagger")
advance(1)
closeOf(animatedGuide).Activated:Fire()
expect(takeCues().ui_close ~= nil, "Close button plays the close cue")
expect(
	animatedGuide.Visible
		and not closeOf(animatedGuide).Modal
		and not closeOf(animatedGuide).Interactable
		and not panelCursorOpen,
	"Closing disables input and releases cursor immediately while art exits"
)
advance(HUDConfig.MOTION.PANEL_CLOSE.DURATION / 2)
animatedHelp.Activated:Fire()
expect(
	animatedGuide.Visible and closeOf(animatedGuide).Interactable,
	"Reopening interrupts close and enables input immediately"
)
advance(1)
expect(animatedGuide.Visible and guideScale.Scale == 1, "Stale close completion cannot hide reopened panel")

local buttonScale = animatedHelp:FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
lastInputType = Enum.UserInputType.MouseMovement
takeCues()
animatedHelp.MouseEnter:Fire()
expect(takeCues().ui_hover ~= nil, "Mouse hover ticks")
advance(HUDConfig.MOTION.BUTTON_HOVER.DURATION)
near(buttonScale.Scale, HUDConfig.MOTION.BUTTON_HOVER.SCALE, "Mouse hover scales help button")
animatedHelp.MouseLeave:Fire()
advance(HUDConfig.MOTION.BUTTON_RELEASE.DURATION)
lastInputType = Enum.UserInputType.Touch
animatedHelp.MouseEnter:Fire()
expect(takeCues().ui_hover == nil, "Touch never plays the hover tick")
advance(1)
near(buttonScale.Scale, 1, "Touch never triggers mouse hover enlargement")
local touchPress = input(Enum.UserInputType.Touch, 0)
animatedHelp.InputBegan:Fire(touchPress)
advance(HUDConfig.MOTION.BUTTON_PRESS.DURATION)
near(buttonScale.Scale, HUDConfig.MOTION.BUTTON_PRESS.SCALE, "Touch press squishes immediately available button")
animatedHelp.InputEnded:Fire(touchPress)
advance(HUDConfig.MOTION.BUTTON_RELEASE.DURATION)
near(buttonScale.Scale, 1, "Touch release restores button")
lastInputType = Enum.UserInputType.MouseMovement

button(animatedRoot, "SettingsB").Activated:Fire()
local animatedScroll = scrollOf(animatedSettings)
local animatedTrack = animatedScroll:FindFirstChild("MusicH"):FindFirstChild("Line")
local animatedKnob = animatedTrack:FindFirstChild("NavigatorB")
Settings.Set("MusicVolume", 0)
local tap = input(Enum.UserInputType.Touch, 200)
takeCues()
animatedTrack.InputBegan:Fire(tap)
expect(takeCues().ui_hover ~= nil, "Track tap to a new step plays a detent tick")
near(Settings.Get("MusicVolume"), 0.5, "Track tap changes local value before animation")
near(animatedKnob.Position.X.Scale, 0, "Track tap starts from current knob position")
advance(HUDConfig.MOTION.SLIDER_TAP.DURATION)
near(animatedKnob.Position.X.Scale, 0.5, "Track tap arrives over configured duration")
move(tap, 245)
near(animatedKnob.Position.X.Scale, 0.75, "Dragging follows pointer without tween lag")
release(tap)
local toggleButtons = animatedScroll:FindFirstChild("PerformanceH"):FindFirstChild("Buttons")
local toggleOn, toggleOff = toggleButtons:FindFirstChild("OnB"), toggleButtons:FindFirstChild("OffB")
Settings.Set("PerformanceMode", false)
takeCues()
toggleOn.Activated:Fire()
near(
	takeCues().ui_click or 0,
	environment.require("UIFeedbackConfig").PANELS.TOGGLE_ON_PITCH,
	"Toggle On clicks at its configured pitch"
)
expect(
	Settings.Get("PerformanceMode") == true and toggleOn.Image == toggleOn:FindFirstChild("GreyV").Value,
	"Toggle intent commits immediately while old art squishes"
)
advance(HUDConfig.MOTION.TOGGLE_PRESS.DURATION)
expect(toggleOn.Image == toggleOn:FindFirstChild("GreenV").Value, "Toggle image swaps after squish")
toggleOff.Activated:Fire()
toggleOn.Activated:Fire()
advance(1)
expect(
	toggleOn.Image == toggleOn:FindFirstChild("GreenV").Value
		and toggleOff:FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale == 1,
	"Rapid toggle presses restore superseded scale and latest art"
)
closeOf(animatedSettings).Activated:Fire()
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
expect(not animatedSettings.Visible, "Reduced motion settles an in-flight panel close")
animatedHelp.Activated:Fire()
expect(animatedGuide.Visible and guideScale.Scale == 1, "Reduced motion opens and reveals rows synchronously")
for _, row in guideRows(animatedRoot) do
	expect(row:FindFirstChild("T").TextTransparency == 0, "Reduced motion settles every staggered panel row")
end
animatedStop()
expect(
	animatedGuide:FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil and guideScale._destroyed,
	"Panel cleanup removes runtime scale"
)

local proxyMotion = environment.require("HUDMotion").new(animatedRoot, localPlayer)
local proxyScope = environment.require("HUDMotionProxy").new(proxyMotion)
local sourceRow = child(animatedRoot, "ImageLabel", "ProxyFixture")
sourceRow.ImageTransparency, sourceRow.ClipsDescendants = 0.25, true
local sourceButton = child(sourceRow, "ImageButton", "OriginalButton")
sourceButton.Active, sourceButton.Interactable = true, true
child(sourceRow, "LocalScript", "InertScript")
local sourceLabel = child(sourceRow, "TextLabel", "OriginalLabel")
sourceLabel.Text, sourceLabel.TextTransparency = "before", 0.3
local proxyToken = assert(proxyScope:prepare(sourceRow))
expect(
	sourceButton.Active and sourceButton.Interactable and sourceButton.Parent == sourceRow,
	"Proxy preserves original input target and hierarchy"
)
expect(proxyToken.visual:FindFirstChild("InertScript") == nil, "Presentation copy excludes scripts")
expect(not proxyToken.visual:FindFirstChild("OriginalButton").Interactable, "Copied controls cannot intercept input")
sourceLabel.Text = "after"
sourceButton.Position = UDim2.fromScale(0.75, 0.5)
sourceLabel.TextTransparency = 0.45
expect(proxyToken.visual:FindFirstChild("OriginalLabel").Text == "after", "Proxy mirrors event-driven label changes")
expect(
	proxyToken.visual:FindFirstChild("OriginalButton").Position.X.Scale == 0.75,
	"Proxy mirrors immediate knob/input positions"
)
expect(sourceLabel.TextTransparency == 1, "Proxy keeps source hidden when underlying opacity changes")
proxyScope:cancel(sourceRow)
expect(
	sourceRow.ImageTransparency == 0.25 and sourceLabel.TextTransparency == 0.45 and sourceRow.ClipsDescendants,
	"Proxy cancellation restores captured and newly requested authored opacity plus clipping"
)
expect(
	proxyToken.visual._destroyed and sourceLabel:GetPropertyChangedSignal("Text"):Count() == 0,
	"Proxy cancellation removes clone and property mirrors"
)
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
local popButton = child(animatedRoot, "ImageButton", "PopInputFixture")
popButton.Active, popButton.Interactable, popButton.ImageTransparency, popButton.Rotation = true, true, 0.2, 12
local authoredScale = child(popButton, "UIScale", HUDConfig.MOTION.SCALE_NAME)
authoredScale.Scale = 1
local fullHitbox = popButton.AbsoluteSize
local popToken = assert(proxyScope:prepare(popButton))
expect(
	popToken.visual.Rotation == 0 and popToken.visual:FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil,
	"Proxy inherits source rotation and scale once without duplicating root transforms"
)
proxyScope:pop(popToken, "BUTTON_IN", 0, 1, HUDConfig.MOTION.REVEAL.BUTTONS)
local presentationScale = popToken.visual:FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(
	popButton.Active and popButton.Interactable and authoredScale.Scale == 1 and popButton.AbsoluteSize == fullHitbox,
	"Button arrival preserves full source input geometry throughout staged delay"
)
expect(presentationScale.Scale == 0 and not popToken.visual.Interactable, "Only inert presentation scales from zero")
popButton.InputBegan:Fire(input(Enum.UserInputType.Touch, 0))
expect(
	popToken.visual._destroyed and popButton.ImageTransparency == 0.2 and authoredScale.Scale == 1,
	"Touch press cancels presentation immediately and reveals full-size source"
)
advance(1)
expect(popButton.ImageTransparency == 0.2, "Cancelled pop completion cannot hide original button")
local activatedToken = assert(proxyScope:prepare(popButton))
proxyScope:pop(activatedToken, "BUTTON_IN", 0, 1, HUDConfig.MOTION.REVEAL.BUTTONS)
popButton.Activated:Fire()
expect(
	activatedToken.visual._destroyed and popButton.ImageTransparency == 0.2,
	"Activation also interrupts staged arrival"
)
local reducedToken = assert(proxyScope:prepare(popButton))
proxyScope:pop(reducedToken, "BUTTON_IN", 0, 1, HUDConfig.MOTION.REVEAL.BUTTONS)
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
expect(
	reducedToken.visual._destroyed and popButton.ImageTransparency == 0.2,
	"Reduced motion settles staged visual pop and restores original"
)
popButton:Destroy()
proxyScope:destroy()
proxyMotion:destroy()
sourceRow:Destroy()

Controller.GetRevealDelay = function(_group: string): number
	return HUDConfig.MOTION.BUTTON_IN.DURATION
end
local beforeDelayedPulse = #tweens
local delayedRoot, delayedStop = newSession(false)
expect(#tweens == beforeDelayedPulse, "Attention waits for staged button pop without consuming the pulse")
advance(HUDConfig.MOTION.BUTTON_IN.DURATION)
expect(
	#tweens == beforeDelayedPulse + 1 and tweens[#tweens].props.Scale == HUDConfig.MOTION.ATTENTION.SCALE,
	"Attention begins once button arrival lands"
)
delayedStop()
local cancelledRoot, cancelledStop = newSession(false)
button(cancelledRoot, "GuideB").InputBegan:Fire(input(Enum.UserInputType.Touch, 0))
local afterEarlyPress = #tweens
advance(1)
expect(#tweens == afterEarlyPress, "Immediate press cancels a scheduled attention pulse")
cancelledStop()
Controller.GetRevealDelay = nil

-- Phone floor: the scale-only Settings/Guide art grows to the pixel minimum on short
-- screens and keeps its authored size wherever it is already taller.
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
local fitRoot = makeRoot()
local fitGui = fitRoot.Parent
local authoredPanelSize = UDim2.new(0.2276, 0, 0.4616, 0)
for _, name in { "GuideF", "SettingsF" } do
	panel(fitRoot, name).Size = authoredPanelSize
end
fitGui.AbsoluteSize = Vector2.new(734, 372)
changeRoot(fitRoot)
visibility(true)
local fitStop = HUDPanels.Start(Controller)
advance(0)
local function expectPanelHeight(height: number, message: string): ()
	for _, name in { "GuideF", "SettingsF" } do
		local size = panel(fitRoot, name).Size
		near(size.Y.Scale * fitGui.AbsoluteSize.Y + size.Y.Offset, height, message .. " " .. name)
		expect(
			size.X.Scale == authoredPanelSize.X.Scale and size.X.Offset == authoredPanelSize.X.Offset,
			message .. " leaves the width to the aspect constraint " .. name
		)
	end
end
local function expectAuthoredPanels(message: string): ()
	for _, name in { "GuideF", "SettingsF" } do
		expect(panel(fitRoot, name).Size == authoredPanelSize, message .. " " .. name)
	end
end
expectPanelHeight(CONFIG.MAX_HEIGHT_SCALE * 372, "Landscape phone panel fills the capped share of the screen")
fitGui.AbsoluteSize = Vector2.new(1024, 500)
expectPanelHeight(CONFIG.MIN_HEIGHT_PIXELS, "Short screen panel grows to the pixel floor")
fitGui.AbsoluteSize = Vector2.new(1920, 1080)
expectAuthoredPanels("Tall screen keeps the authored panel size")
fitGui.AbsoluteSize = Vector2.new(1366, 768)
expectAuthoredPanels("768p already clears the floor")
press(button(fitRoot, "SettingsB"))
fitGui.AbsoluteSize = Vector2.new(852, 393)
expect(panel(fitRoot, "SettingsF").Visible, "Resizing keeps an open panel open")
expectPanelHeight(CONFIG.MIN_HEIGHT_PIXELS, "Open panel refits when the screen changes")
fitGui.AbsoluteSize = Vector2.new(0, 0)
near(panel(fitRoot, "SettingsF").Size.Y.Scale, CONFIG.MIN_HEIGHT_PIXELS / 393, "Zero-size screen keeps the last fit")
fitGui.AbsoluteSize = Vector2.new(852, 393)
fitStop()
expectAuthoredPanels("Cleanup restores the authored panel size")
fitGui.AbsoluteSize = Vector2.new(734, 372)
expectAuthoredPanels("Cleanup disconnects the screen-size fit")

-- Exercise the real controller: routine refresh must preserve an open panel.
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
local integratedStop: (() -> ())? = nil
modules.HUDPanels = {
	Start = function(controller: any): () -> ()
		local cleanup = HUDPanels.Start(controller)
		integratedStop = cleanup
		return cleanup
	end,
}
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local integratedRoot = makeRoot()
integratedRoot.Parent.Parent = playerGui
localPlayer:SetAttribute(ATTRIBUTES.RUN_PARTICIPANT, true)
localPlayer:SetAttribute(ATTRIBUTES.IS_ALIVE, true)
workspace:SetAttribute(ATTRIBUTES.RUN_STATE, "Active")
workspace:SetAttribute(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.NORMAL_RUN)
local actualController = environment.require("HUDController")
actualController.Init()
advance(0)
expect(integratedStop ~= nil, "HUDController.Init starts production panels")
expect(integratedRoot:FindFirstChild("ButtonsH").Visible, "Full stage exposes button group")
press(button(integratedRoot, "GuideB"))
expect(panel(integratedRoot, "GuideF").Visible, "Integrated Guide opens")
-- Panel focus: the rest of the HUD, buttons included, leaves while a panel is open.
expect(localPlayer:GetAttribute(ATTRIBUTES.PANEL_OPEN) == true, "An open panel sets the panel-focus attribute")
expect(not actualController.IsVisible(), "World UI that follows the HUD hides behind an open panel")
expect(
	not actualController.IsGroupVisible("buttons") and actualController.IsGroupEligible("buttons"),
	"Buttons stay eligible but hidden behind an open panel"
)
advance(HUDConfig.MOTION.GROUP_OUT.DURATION + 0.05)
expect(not integratedRoot:FindFirstChild("ButtonsH").Visible, "The buttons fade out behind an open panel")
expect(panel(integratedRoot, "GuideF").Visible, "Hiding the buttons keeps the panel open")
action()
expectClosed(integratedRoot, "G closes the Guide while its button is hidden")
expect(localPlayer:GetAttribute(ATTRIBUTES.PANEL_OPEN) == nil, "Closing the panel clears panel focus")
expect(actualController.IsVisible(), "World UI returns when the panel closes")
expect(integratedRoot:FindFirstChild("ButtonsH").Visible, "The buttons return when the panel closes")
press(button(integratedRoot, "SettingsB"))
local closeAction = assert(actions[CONFIG.CLOSE_ACTION_NAME], "An open panel binds gamepad close")
expect(closeAction.inputs[1] == CONFIG.CLOSE_KEY_CODE, "Gamepad close is bound to CLOSE_KEY_CODE")
closeAction.callback(CONFIG.CLOSE_ACTION_NAME, Enum.UserInputState.Begin, {})
advance(0)
expectClosed(integratedRoot, "Gamepad B closes Settings")
expect(actions[CONFIG.CLOSE_ACTION_NAME] == nil, "Closing unbinds gamepad close")
-- A gamepad open moves selection to the panel's close button, since its own button hides.
lastInputType = Enum.UserInputType.Gamepad1
press(button(integratedRoot, "SettingsB"))
expect(
	guiService.SelectedObject == closeOf(panel(integratedRoot, "SettingsF")),
	"A gamepad open selects the panel's close button"
)
assert(actions[CONFIG.CLOSE_ACTION_NAME]).callback(CONFIG.CLOSE_ACTION_NAME, Enum.UserInputState.Begin, {})
advance(0)
expect(guiService.SelectedObject == nil, "Closing the panel clears a selection inside it")
lastInputType = Enum.UserInputType.MouseMovement
press(button(integratedRoot, "GuideB"))
localPlayer:SetAttribute(ATTRIBUTES.IS_ALIVE, false)
advance(0)
expect(panel(integratedRoot, "GuideF").Visible, "Spectating keeps an open panel")
localPlayer:SetAttribute(ATTRIBUTES.IS_ALIVE, true)
advance(0)
expect(panel(integratedRoot, "GuideF").Visible, "Ordinary visibility refresh preserves open Guide")
for _, attribute in
	{
		ATTRIBUTES.CRAFTING_ACTIVE,
		ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE,
		ATTRIBUTES.RAID_CUTSCENE_ACTIVE,
		ATTRIBUTES.RECAP_VISIBLE,
	}
do
	localPlayer:SetAttribute(attribute, true)
	advance(0)
	expectClosed(integratedRoot, "Integrated HUD hide: " .. attribute)
	localPlayer:SetAttribute(attribute, false)
	advance(0)
	expectClosed(integratedRoot, "Integrated HUD restore: " .. attribute)
	press(button(integratedRoot, "GuideB"))
end
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, true)
advance(0)
expectClosed(integratedRoot, "Workspace cinematic hides panels")
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, false)
advance(0)
press(button(integratedRoot, "SettingsB"))
workspace:SetAttribute(ATTRIBUTES.RUN_STATE, "Won")
advance(0)
expectClosed(integratedRoot, "Ended run hides panels")
workspace:SetAttribute(ATTRIBUTES.RUN_STATE, "Active")
workspace:SetAttribute(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.BLACKOUT)
advance(0)
-- The buttons show through the playable opening, so Settings' Tutorial row can skip there (2026-11-21).
expect(integratedRoot:FindFirstChild("ButtonsH").Visible, "The opening shows the panel buttons")
press(button(integratedRoot, "SettingsB"))
expect(panel(integratedRoot, "SettingsF").Visible, "Settings opens during the opening")
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, true)
advance(0)
expectClosed(integratedRoot, "An opening cutscene still closes the panels")
workspace:SetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE, false)
advance(0)
assert(integratedStop)()
changeConnection:Disconnect()
commitConnection:Disconnect()
print("PASS " .. tostring(assertions) .. " HUD panel checks")
