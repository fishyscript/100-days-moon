--!strict
-- Draws StarterGui.LobbySettingsUI (docs/specs/lobby-settings.md): the Music slider and
-- the Sound Effects on/off toggle, from PlayerSettingsClient. Names follow the game's
-- settings panel (HUDConfig.PANELS), and the drag works like HUDPanels' slider: it
-- previews while held and commits on release.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local LobbySettingsConfig = require(ReplicatedStorage.Shared.Config.LobbySettingsConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local TutorialSkipClient = require(ReplicatedStorage.Shared.Modules.TutorialSkipClient)
local LobbyPanelScale = require(script.Parent.LobbyPanelScale)

local NAMES = HUDConfig.PANELS
local SETTINGS = HUDConfig.SETTINGS
local MUSIC: PlayerSettingsClient.Name = SETTINGS.KEYS.MUSIC
local SOUNDS: PlayerSettingsClient.Name = SETTINGS.KEYS.SOUNDS
local MOTION = LobbySettingsConfig.MOTION
local FEEDBACK = UIFeedbackConfig.PANELS
local BACK, QUAD = Enum.EasingStyle.Back, Enum.EasingStyle.Quad
local IN, OUT = Enum.EasingDirection.In, Enum.EasingDirection.Out

export type Callbacks = {
	onClose: () -> (),
	-- The Sound Effects toggle; the controller picks the volume (spec decision 2).
	onSounds: (on: boolean) -> (),
}

export type View = {
	Open: (self: View) -> (),
	Close: (self: View) -> (),
	IsOpen: (self: View) -> boolean,
	Render: (self: View) -> (),
	Destroy: (self: View) -> (),
}

type Drag = { input: InputObject?, offset: number, detent: number, scrolling: boolean }

local LobbySettingsView = {}

local function pointer(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- A UIScale this view can animate, or nil when the artist already put one on the object
-- (it sets the layout's size), as in QuestsView.
local function motionScale(object: GuiObject, name: string): UIScale?
	local own = object:FindFirstChild(name)
	if own ~= nil and own:IsA("UIScale") then
		return own
	end
	if object:FindFirstChildOfClass("UIScale") ~= nil then
		return nil
	end
	local scale = Instance.new("UIScale")
	scale.Name = name
	scale.Parent = object
	return scale
end

local function child(parent: Instance?, name: string): Instance?
	return if parent ~= nil then parent:FindFirstChild(name) else nil
end

local function stringValue(parent: Instance, name: string): StringValue?
	local found = parent:FindFirstChild(name)
	return if found ~= nil and found:IsA("StringValue") then found else nil
end

function LobbySettingsView.new(gui: ScreenGui, callbacks: Callbacks, reducedMotion: () -> boolean): View?
	local panelInstance = child(gui, LobbySettingsConfig.PANEL_NAME)
	if panelInstance ~= nil and panelInstance:IsA("GuiObject") then
		LobbyPanelScale.Apply(panelInstance, LobbySettingsConfig.PANEL_SIZE_SCALE)
	end
	local holder = child(panelInstance, NAMES.HOLDER_NAME)
	local scrollInstance = child(holder, NAMES.SCROLLING_NAME)
	local closeInstance = child(child(holder, NAMES.BOTTOM_NAME), NAMES.CLOSE_NAME)
	local trackInstance = child(child(scrollInstance, NAMES.MUSIC_ROW_NAME), NAMES.TRACK_NAME)
	local knobInstance = child(trackInstance, NAMES.KNOB_NAME)
	local toggle = child(child(scrollInstance, NAMES.SOUNDS_ROW_NAME), NAMES.TOGGLE_BUTTONS_NAME)
	local onInstance = child(toggle, NAMES.ON_NAME)
	local offInstance = child(toggle, NAMES.OFF_NAME)
	if
		not (
			panelInstance ~= nil
			and panelInstance:IsA("GuiObject")
			and scrollInstance ~= nil
			and scrollInstance:IsA("ScrollingFrame")
			and closeInstance ~= nil
			and closeInstance:IsA("GuiButton")
			and trackInstance ~= nil
			and trackInstance:IsA("GuiObject")
			and knobInstance ~= nil
			and knobInstance:IsA("GuiButton")
			and onInstance ~= nil
			and onInstance:IsA("ImageButton")
			and offInstance ~= nil
			and offInstance:IsA("ImageButton")
		)
	then
		return nil
	end
	local panel: GuiObject = panelInstance
	local scroll: ScrollingFrame = scrollInstance
	local close: GuiButton = closeInstance
	local track: GuiObject = trackInstance
	local knob: GuiButton = knobInstance
	local onButton: ImageButton = onInstance
	local offButton: ImageButton = offInstance
	local green, onGrey = stringValue(onButton, NAMES.GREEN_IMAGE_NAME), stringValue(onButton, NAMES.GREY_IMAGE_NAME)
	local red, offGrey = stringValue(offButton, NAMES.RED_IMAGE_NAME), stringValue(offButton, NAMES.GREY_IMAGE_NAME)
	if green == nil or onGrey == nil or red == nil or offGrey == nil then
		return nil
	end

	local connections: { RBXScriptConnection } = {}
	local tweens: { [Instance]: Tween } = {}
	local open = false
	local closeToken = 0
	local drag: Drag? = nil
	local knobY = knob.Position.Y
	local openScale = motionScale(panel, MOTION.OPEN_SCALE_NAME)
	-- The track sinks the press, as in HUDPanels, so a touch on it drags the knob instead
	-- of scrolling the list.
	local trackActive = track.Active
	track.Active = true

	local function connect(signal: RBXScriptSignal, callback: (...any) -> ())
		table.insert(connections, signal:Connect(callback))
	end

	local function tween(
		object: Instance,
		seconds: number,
		style: Enum.EasingStyle,
		direction: Enum.EasingDirection,
		goal: { [string]: any }
	): Tween?
		local running: Tween? = tweens[object]
		if running ~= nil then
			running:Cancel()
			tweens[object] = nil
		end
		if reducedMotion() then
			for key, value in goal do
				(object :: any)[key] = value
			end
			return nil
		end
		local created = TweenService:Create(object, TweenInfo.new(seconds, style, direction), goal)
		tweens[object] = created
		created:Play()
		return created
	end

	-- The game's sample rows ("Template") stay hidden, as in HUDPanels.
	for _, row in scroll:GetChildren() do
		if row.Name == HUDConfig.NAMES.SETTINGS_TEMPLATE and row:IsA("GuiObject") then
			row.Visible = false
		end
	end

	-- The art is scale-only and would shrink to ~170 px tall on a landscape phone; give it
	-- the game panel's pixel floor (HUDConfig.PANELS) and keep the authored size above it.
	local authoredSize = panel.Size
	local function fit()
		local height = gui.AbsoluteSize.Y
		if height <= 0 then
			return
		end
		local minimum = math.min(NAMES.MIN_HEIGHT_PIXELS, NAMES.MAX_HEIGHT_SCALE * height)
		panel.Size = if authoredSize.Y.Scale * height + authoredSize.Y.Offset >= minimum
			then authoredSize
			else UDim2.new(authoredSize.X.Scale, authoredSize.X.Offset, minimum / height, 0)
	end
	connect(gui:GetPropertyChangedSignal("AbsoluteSize"), fit)
	fit()

	-- Buttons squeeze while held.
	local function pressable(button: GuiButton)
		local scale = motionScale(button, MOTION.PRESS_SCALE_NAME)
		if scale == nil then
			return
		end
		local pressScale: UIScale = scale
		connect(button:GetPropertyChangedSignal("GuiState"), function()
			local pressed = button.GuiState == Enum.GuiState.Press
			tween(pressScale, MOTION.PRESS_SECONDS, QUAD, OUT, { Scale = if pressed then MOTION.PRESS_SCALE else 1 })
		end)
	end
	pressable(close)
	pressable(onButton)
	pressable(offButton)

	local function knobPosition(value: number): UDim2
		return UDim2.new(value, (knob.AnchorPoint.X - value) * knob.AbsoluteSize.X, knobY.Scale, knobY.Offset)
	end

	local function renderKnob(glide: boolean)
		local value = PlayerSettingsClient.Get(MUSIC)
		if type(value) ~= "number" then
			return
		end
		local goal = knobPosition(value)
		if glide then
			tween(knob, MOTION.KNOB_TAP_SECONDS, QUAD, OUT, { Position = goal })
		else
			local running: Tween? = tweens[knob]
			if running ~= nil then
				running:Cancel()
				tweens[knob] = nil
			end
			knob.Position = goal
		end
	end

	local function renderToggle()
		local volume = PlayerSettingsClient.Get(SOUNDS)
		local enabled = type(volume) == "number" and volume > 0
		onButton.Image = if enabled then green.Value else onGrey.Value
		offButton.Image = if enabled then offGrey.Value else red.Value
	end

	local function moveDrag(position: Vector3, glide: boolean)
		local active = drag
		if active == nil then
			return
		end
		local width = knob.AbsoluteSize.X
		local travel = track.AbsoluteSize.X - width
		if travel <= 0 then
			return
		end
		local value = (position.X - track.AbsolutePosition.X - width / 2 - active.offset) / travel
		local clamped = math.clamp(value, SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME)
		PlayerSettingsClient.Set(MUSIC, clamped)
		renderKnob(glide)
		local detent = math.floor(clamped / FEEDBACK.SLIDER_DETENT_STEP + 0.5)
		if detent ~= active.detent then
			active.detent = detent
			SoundCues.play("ui_hover")
		end
	end

	local function endDrag(commit: boolean)
		local active = drag
		drag = nil
		if active == nil then
			return
		end
		scroll.ScrollingEnabled = active.scrolling
		if commit then
			PlayerSettingsClient.Commit(MUSIC)
		else
			PlayerSettingsClient.CancelPreview(MUSIC)
			renderKnob(false)
		end
	end

	local function beginDrag(input: InputObject, onKnob: boolean)
		if drag ~= nil or not open or not pointer(input) or track.AbsoluteSize.X <= knob.AbsoluteSize.X then
			return
		end
		local current = PlayerSettingsClient.Get(MUSIC)
		drag = {
			input = if input.UserInputType == Enum.UserInputType.Touch then input else nil,
			offset = if onKnob then input.Position.X - knob.AbsolutePosition.X - knob.AbsoluteSize.X / 2 else 0,
			detent = if type(current) == "number" then math.floor(current / FEEDBACK.SLIDER_DETENT_STEP + 0.5) else -1,
			scrolling = scroll.ScrollingEnabled,
		}
		PlayerSettingsClient.BeginPreview(MUSIC)
		scroll.ScrollingEnabled = false
		moveDrag(input.Position, not onKnob)
	end

	connect(track.InputBegan, function(input: InputObject)
		-- The track and knob can both receive the press; keep the grip either way.
		local point, corner, size = input.Position, knob.AbsolutePosition, knob.AbsoluteSize
		local onKnob = point.X >= corner.X
			and point.X <= corner.X + size.X
			and point.Y >= corner.Y
			and point.Y <= corner.Y + size.Y
		beginDrag(input, onKnob)
	end)
	connect(knob.InputBegan, function(input: InputObject)
		beginDrag(input, true)
	end)
	connect(UserInputService.InputChanged, function(input: InputObject)
		local active = drag
		if active == nil then
			return
		end
		if active.input ~= nil then
			if input == active.input then
				moveDrag(input.Position, false)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			moveDrag(input.Position, false)
		end
	end)
	connect(UserInputService.InputEnded, function(input: InputObject)
		local active = drag
		if active == nil then
			return
		end
		if
			(active.input ~= nil and input == active.input)
			or (active.input == nil and input.UserInputType == Enum.UserInputType.MouseButton1)
		then
			endDrag(true)
		end
	end)
	-- A mouse released outside the window never sends InputEnded; end the drag there too.
	connect(UserInputService.WindowFocusReleased, function()
		endDrag(true)
	end)
	connect(track:GetPropertyChangedSignal("AbsoluteSize"), function()
		renderKnob(false)
	end)
	connect(knob:GetPropertyChangedSignal("AbsoluteSize"), function()
		renderKnob(false)
	end)

	local function pop(button: ImageButton)
		local scale = button:FindFirstChild(MOTION.PRESS_SCALE_NAME)
		if scale ~= nil and scale:IsA("UIScale") and not reducedMotion() then
			local popScale: UIScale = scale
			local grow = tween(popScale, MOTION.TOGGLE_POP_SECONDS, QUAD, OUT, { Scale = MOTION.TOGGLE_POP_SCALE })
			if grow ~= nil then
				grow.Completed:Once(function(state: Enum.PlaybackState)
					if state == Enum.PlaybackState.Completed then
						tween(popScale, MOTION.TOGGLE_POP_SECONDS, BACK, OUT, { Scale = 1 })
					end
				end)
			end
		end
	end

	local function choose(enabled: boolean, button: ImageButton)
		if not open then
			return
		end
		callbacks.onSounds(enabled)
		renderToggle()
		pop(button)
	end

	-- The "Tutorial" row (docs/specs/skip-tutorial.md): a copy of the hidden Template row, after
	-- Sound Effects. Off asks first (the title warns, Off reads YES), then skips; once skipped it
	-- reads "Tutorial Skipped" and On stays dark, since a lobby choice can't follow into the run.
	local tutorialRow: GuiObject? = nil
	local renderTutorial = function() end
	local template = scroll:FindFirstChild(HUDConfig.NAMES.SETTINGS_TEMPLATE)
	if template ~= nil and template:IsA("GuiObject") then
		local row = template:Clone()
		row.Name = NAMES.TUTORIAL_ROW_NAME
		row.LayoutOrder = NAMES.TUTORIAL_ROW_LAYOUT_ORDER
		row.Visible = true
		row.Parent = scroll
		tutorialRow = row
		local title = child(row, NAMES.ROW_TITLE_NAME)
		local buttons = child(row, NAMES.TOGGLE_BUTTONS_NAME)
		local tutorialOn = child(buttons, NAMES.ON_NAME)
		local tutorialOff = child(buttons, NAMES.OFF_NAME)
		if
			title ~= nil
			and title:IsA("TextLabel")
			and tutorialOn ~= nil
			and tutorialOn:IsA("ImageButton")
			and tutorialOff ~= nil
			and tutorialOff:IsA("ImageButton")
		then
			local titleLabel: TextLabel = title
			local onTap: ImageButton = tutorialOn
			local offTap: ImageButton = tutorialOff
			local tGreen, tOnGrey =
				stringValue(onTap, NAMES.GREEN_IMAGE_NAME), stringValue(onTap, NAMES.GREY_IMAGE_NAME)
			local tRed, tOffGrey = stringValue(offTap, NAMES.RED_IMAGE_NAME), stringValue(offTap, NAMES.GREY_IMAGE_NAME)
			local offText = child(offTap, NAMES.BUTTON_TEXT_NAME)
			local offLabel: TextLabel? = if offText ~= nil and offText:IsA("TextLabel") then offText else nil
			local authoredOffText = if offLabel ~= nil then offLabel.Text else ""
			if tGreen ~= nil and tOnGrey ~= nil and tRed ~= nil and tOffGrey ~= nil then
				local litOn, darkOn, litOff, darkOff = tGreen, tOnGrey, tRed, tOffGrey
				renderTutorial = function()
					local state = TutorialSkipClient.GetRow()
					onTap.Image = if state.enabled then litOn.Value else darkOn.Value
					offTap.Image = if state.enabled then darkOff.Value else litOff.Value
					titleLabel.Text = state.title
					if offLabel ~= nil then
						offLabel.Text = state.offText or authoredOffText
					end
				end
				pressable(onTap)
				pressable(offTap)
				local function press(on: boolean, button: ImageButton)
					if not open then
						return
					end
					if TutorialSkipClient.Press(on) ~= "None" then
						SoundCues.play("ui_click")
					end
					pop(button)
				end
				connect(onTap.Activated, function()
					press(true, onTap)
				end)
				connect(offTap.Activated, function()
					press(false, offTap)
				end)
				connect(TutorialSkipClient.Changed, renderTutorial)
				renderTutorial()
			end
		end
	end

	connect(onButton.Activated, function()
		choose(true, onButton)
	end)
	connect(offButton.Activated, function()
		choose(false, offButton)
	end)
	for _, value in { green, onGrey, red, offGrey } do
		connect(value:GetPropertyChangedSignal("Value"), renderToggle)
	end
	connect(close.Activated, function()
		if open then
			callbacks.onClose()
		end
	end)

	gui.Enabled = false
	local view = {} :: View

	function view.Render(_self: View)
		if drag == nil then
			renderKnob(false)
		end
		renderToggle()
		renderTutorial()
	end

	function view.IsOpen(_self: View): boolean
		return open
	end

	function view.Open(self: View)
		if open then
			return
		end
		open = true
		closeToken += 1
		gui.Enabled = true
		panel.Visible = true
		fit()
		self:Render()
		if openScale ~= nil then
			openScale.Scale = if reducedMotion() then 1 else MOTION.OPEN_FROM_SCALE
			tween(openScale, MOTION.OPEN_SECONDS, BACK, OUT, { Scale = 1 })
		end
	end

	function view.Close(_self: View)
		if not open then
			return
		end
		open = false
		endDrag(true)
		TutorialSkipClient.CancelConfirm()
		closeToken += 1
		local token = closeToken
		local shrink = if openScale ~= nil
			then tween(openScale, MOTION.CLOSE_SECONDS, QUAD, IN, { Scale = MOTION.CLOSE_TO_SCALE })
			else nil
		if shrink == nil then
			gui.Enabled = false
			return
		end
		shrink.Completed:Once(function()
			if token == closeToken then
				gui.Enabled = false
			end
		end)
	end

	function view.Destroy(_self: View)
		endDrag(true)
		if tutorialRow ~= nil then
			tutorialRow:Destroy()
		end
		track.Active = trackActive
		for _, running in tweens do
			running:Cancel()
		end
		table.clear(tweens)
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end

	return view
end

return LobbySettingsView
