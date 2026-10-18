--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local CameraModeController = require(script.Parent.Parent.Parent.Controllers.CameraModeController)

type Controller = {
	GetRoot: () -> Frame?,
	IsGroupVisible: (HUDConfig.Group) -> boolean,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}
type Panel = { frame: Frame, close: GuiButton }
type Slider = { name: PlayerSettingsClient.Name, track: ImageLabel, knob: ImageButton, y: UDim }
type Drag = { slider: Slider, input: InputObject, offset: number, scrolling: boolean }

local CONFIG = HUDConfig.PANELS
local NAMES = HUDConfig.NAMES
local SETTINGS = HUDConfig.SETTINGS
local ATTENTION = GameConfig.FOUNDATION.HUD.FIELD_MANUAL
local localPlayer = Players.LocalPlayer
local attentionConsumed = false
local HUDPanels = {}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function pointerInput(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function HUDPanels.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local gui: ScreenGui? = nil
	local bound = false
	local changingTree = false
	local generation = 0
	local bindQueued = false
	local buttons: Frame? = nil
	local guideButton: GuiButton? = nil
	local guide: Panel? = nil
	local settings: Panel? = nil
	local openPanel: Panel? = nil
	local settingsScroll: ScrollingFrame? = nil
	local drag: Drag? = nil
	local scale: UIScale? = nil
	local pulse: Tween? = nil
	local unregister: (() -> ())? = nil
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local restores: { () -> () } = {}
	local owned: { [Instance]: boolean } = {}
	local boundParts: { [Instance]: boolean } = {}
	local sliders: { Slider } = {}
	local toggleRenders: { () -> () } = {}
	local reconcile: () -> ()

	local function track(instance: Instance?): Instance?
		if instance then
			boundParts[instance] = true
		end
		return instance
	end

	local function find(parent: Instance?, name: string): Instance?
		return track(if parent then parent:FindFirstChild(name) else nil)
	end

	local function available(): boolean
		return controller.IsGroupVisible(CONFIG.GROUP_NAME)
			and main ~= nil
			and main.Visible
			and gui ~= nil
			and gui.Enabled
			and buttons ~= nil
			and buttons.Visible
	end

	local function stopPulse(): ()
		local tween = pulse
		pulse = nil
		if tween then
			tween:Cancel()
		end
		if scale then
			scale.Scale = 1
		end
	end

	local function endDrag(commit: boolean): ()
		local active = drag
		drag = nil
		if active then
			if settingsScroll then
				settingsScroll.ScrollingEnabled = active.scrolling
			end
			if commit then
				PlayerSettingsClient.Commit(active.slider.name)
			else
				PlayerSettingsClient.CancelPreview(active.slider.name)
			end
		end
	end

	local function setOpen(nextPanel: Panel?): ()
		if nextPanel and not available() then
			return
		end
		endDrag(false)
		openPanel = nextPanel
		if guide then
			guide.close.Modal = guide == nextPanel
			guide.frame.Visible = guide == nextPanel
		end
		if settings then
			settings.close.Modal = settings == nextPanel
			settings.frame.Visible = settings == nextPanel
		end
		CameraModeController.SetHudPanelOpen(nextPanel ~= nil)
		if nextPanel == guide and nextPanel ~= nil then
			attentionConsumed = true
			stopPulse()
		end
	end

	local function refreshAvailability(): ()
		if not available() then
			setOpen(nil)
			stopPulse()
			return
		end
		local button, attentionScale = guideButton, scale
		if button == nil or not button.Visible or attentionScale == nil then
			stopPulse()
			return
		end
		if localPlayer:GetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE) == true then
			attentionConsumed = true
			stopPulse()
			return
		end
		if attentionConsumed then
			return
		end
		attentionConsumed = true
		local tween = TweenService:Create(
			attentionScale,
			TweenInfo.new(
				ATTENTION.ATTENTION_PULSE_SECONDS,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				ATTENTION.ATTENTION_PULSE_COUNT - 1,
				true
			),
			{ Scale = ATTENTION.ATTENTION_PULSE_SCALE }
		)
		pulse = tween
		table.insert(
			bindingConnections,
			tween.Completed:Connect(function(): ()
				if pulse == tween then
					pulse = nil
					attentionScale.Scale = 1
				end
			end)
		)
		tween:Play()
	end

	local function renderSettings(): ()
		for _, slider in sliders do
			local value = PlayerSettingsClient.Get(slider.name)
			if type(value) == "number" then
				local knob = slider.knob
				knob.Position = UDim2.new(
					value,
					(knob.AnchorPoint.X - value) * knob.AbsoluteSize.X,
					slider.y.Scale,
					slider.y.Offset
				)
			end
		end
		for _, render in toggleRenders do
			render()
		end
	end

	local function moveDrag(input: InputObject): ()
		local active = drag
		if active == nil then
			return
		end
		local slider = active.slider
		local width = slider.knob.AbsoluteSize.X
		local travel = slider.track.AbsoluteSize.X - width
		if travel > 0 then
			local value = (input.Position.X - slider.track.AbsolutePosition.X - width / 2 - active.offset) / travel
			PlayerSettingsClient.Set(slider.name, math.clamp(value, SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME))
		end
	end

	local function bindSlider(scroll: ScrollingFrame, rowName: string, name: PlayerSettingsClient.Name): ()
		local line = find(find(scroll, rowName), CONFIG.TRACK_NAME)
		local knob = find(line, CONFIG.KNOB_NAME)
		if not (line and line:IsA("ImageLabel") and knob and knob:IsA("ImageButton")) then
			return
		end
		local originalPosition, originalActive = knob.Position, line.Active
		local slider: Slider = { name = name, track = line, knob = knob, y = originalPosition.Y }
		table.insert(sliders, slider)
		line.Active = true
		table.insert(restores, function(): ()
			knob.Position = originalPosition
			line.Active = originalActive
		end)
		local function begin(input: InputObject, onKnob: boolean): ()
			if
				drag
				or openPanel ~= settings
				or not available()
				or not pointerInput(input)
				or line.AbsoluteSize.X <= knob.AbsoluteSize.X
			then
				return
			end
			drag = {
				slider = slider,
				input = input,
				scrolling = scroll.ScrollingEnabled,
				offset = if onKnob then input.Position.X - knob.AbsolutePosition.X - knob.AbsoluteSize.X / 2 else 0,
			}
			PlayerSettingsClient.BeginPreview(name)
			scroll.ScrollingEnabled = false
			moveDrag(input)
		end
		table.insert(
			bindingConnections,
			line.InputBegan:Connect(function(input: InputObject): ()
				-- Both ancestor and knob can receive the press; preserve the grip in either delivery order.
				local point, position, size = input.Position, knob.AbsolutePosition, knob.AbsoluteSize
				local onKnob = point.X >= position.X
					and point.X <= position.X + size.X
					and point.Y >= position.Y
					and point.Y <= position.Y + size.Y
				begin(input, onKnob)
			end)
		)
		table.insert(
			bindingConnections,
			knob.InputBegan:Connect(function(input: InputObject): ()
				begin(input, true)
			end)
		)
		table.insert(bindingConnections, line:GetPropertyChangedSignal("AbsoluteSize"):Connect(renderSettings))
		table.insert(bindingConnections, knob:GetPropertyChangedSignal("AbsoluteSize"):Connect(renderSettings))
	end

	local function bindToggle(scroll: ScrollingFrame, rowName: string, name: PlayerSettingsClient.Name): ()
		local holder = find(find(scroll, rowName), CONFIG.TOGGLE_BUTTONS_NAME)
		local on, off = find(holder, CONFIG.ON_NAME), find(holder, CONFIG.OFF_NAME)
		if not (on and on:IsA("ImageButton") and off and off:IsA("ImageButton")) then
			return
		end
		local green, onGrey = find(on, CONFIG.GREEN_IMAGE_NAME), find(on, CONFIG.GREY_IMAGE_NAME)
		local red, offGrey = find(off, CONFIG.RED_IMAGE_NAME), find(off, CONFIG.GREY_IMAGE_NAME)
		if
			not (
				green
				and green:IsA("StringValue")
				and onGrey
				and onGrey:IsA("StringValue")
				and red
				and red:IsA("StringValue")
				and offGrey
				and offGrey:IsA("StringValue")
			)
		then
			return
		end
		local onImage, offImage = on.Image, off.Image
		table.insert(restores, function(): ()
			on.Image, off.Image = onImage, offImage
		end)
		local function render(): ()
			local enabled = PlayerSettingsClient.Get(name) == true
			on.Image = if enabled then green.Value else onGrey.Value
			off.Image = if enabled then offGrey.Value else red.Value
		end
		table.insert(toggleRenders, render)
		for _, value in { green, onGrey, red, offGrey } do
			table.insert(bindingConnections, value:GetPropertyChangedSignal("Value"):Connect(render))
		end
		local function choose(enabled: boolean): ()
			if openPanel == settings and available() then
				PlayerSettingsClient.Set(name, enabled)
				PlayerSettingsClient.Commit(name)
			end
		end
		table.insert(
			bindingConnections,
			on.Activated:Connect(function(): ()
				choose(true)
			end)
		)
		table.insert(
			bindingConnections,
			off.Activated:Connect(function(): ()
				choose(false)
			end)
		)
	end

	local function bindGuide(panel: Panel): ()
		local scroll = find(find(panel.frame, CONFIG.HOLDER_NAME), CONFIG.SCROLLING_NAME)
		if not (scroll and scroll:IsA("ScrollingFrame")) then
			return
		end
		local template: ImageLabel? = nil
		for _, row in scroll:GetChildren() do
			if row.Name == CONFIG.GUIDE_ROW_NAME and row:IsA("ImageLabel") then
				track(row)
				if template == nil then
					template = row
				end
				local visible = row.Visible
				row.Visible = false
				table.insert(restores, function(): ()
					row.Visible = visible
				end)
			end
		end
		if template == nil then
			return
		end
		local auto, canvas = scroll.AutomaticCanvasSize, scroll.CanvasSize
		local scrolling, direction, active = scroll.ScrollingEnabled, scroll.ScrollingDirection, scroll.Active
		-- AutomaticCanvasSize doesn't grow for the artist's scale-sized rows, so the canvas
		-- follows the list layout's content height instead.
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
		scroll.CanvasSize = UDim2.fromScale(0, 0)
		scroll.ScrollingEnabled, scroll.ScrollingDirection, scroll.Active = true, Enum.ScrollingDirection.Y, true
		table.insert(restores, function(): ()
			scroll.AutomaticCanvasSize, scroll.CanvasSize = auto, canvas
			scroll.ScrollingEnabled, scroll.ScrollingDirection, scroll.Active = scrolling, direction, active
		end)
		local layout = track(scroll:FindFirstChildOfClass("UIListLayout"))
		if layout and layout:IsA("UIListLayout") then
			local sort = layout.SortOrder
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			table.insert(restores, function(): ()
				layout.SortOrder = sort
			end)
			local function fitCanvas(): ()
				scroll.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y)
			end
			table.insert(bindingConnections, layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitCanvas))
			task.defer(fitCanvas)
		end
		for index, section in HUDConfig.GUIDE.SECTIONS do
			local row = template:Clone()
			local title, body = row:FindFirstChild(CONFIG.GUIDE_TITLE_NAME), row:FindFirstChild(CONFIG.GUIDE_BODY_NAME)
			if title and title:IsA("TextLabel") and body and body:IsA("TextLabel") then
				owned[row] = true
				row.Name = string.format(CONFIG.GUIDE_ROW_NAME_FORMAT, index)
				row.LayoutOrder = index
				title.Text, body.Text = section.title, section.body
				-- TextScaled blows short bodies up; cap every body to the same size per row height.
				local cap = Instance.new("UITextSizeConstraint")
				cap.Name = CONFIG.GUIDE_BODY_CAP_NAME
				local function fitBody(): ()
					cap.MaxTextSize = math.max(1, math.floor(row.AbsoluteSize.Y * CONFIG.GUIDE_BODY_MAX_TEXT_RATIO))
				end
				cap.Parent = body
				table.insert(bindingConnections, row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBody))
				row.Visible = true
				row.Parent = scroll
				fitBody()
			else
				row:Destroy()
			end
		end
	end

	local function bindPanel(name: string): Panel?
		local frame = find(gui, name)
		if not (frame and frame:IsA("Frame")) then
			return nil
		end
		frame.Visible = false
		local close = find(find(find(frame, CONFIG.HOLDER_NAME), CONFIG.BOTTOM_NAME), CONFIG.CLOSE_NAME)
		if not (close and close:IsA("GuiButton")) then
			return nil
		end
		close.Modal = false
		table.insert(
			bindingConnections,
			close.Activated:Connect(function(): ()
				setOpen(nil)
			end)
		)
		return { frame = frame, close = close }
	end

	local function unbind(): ()
		generation += 1
		bindQueued = false
		changingTree = true
		disconnectAll(bindingConnections)
		ContextActionService:UnbindAction(CONFIG.GUIDE_ACTION_NAME)
		setOpen(nil)
		stopPulse()
		if unregister then
			unregister()
			unregister = nil
		end
		for instance in owned do
			instance:Destroy()
		end
		for index = #restores, 1, -1 do
			restores[index]()
		end
		table.clear(restores)
		table.clear(owned)
		table.clear(boundParts)
		table.clear(sliders)
		table.clear(toggleRenders)
		buttons, guideButton, scale = nil, nil, nil
		guide, settings, settingsScroll = nil, nil, nil
		bound = false
		changingTree = false
	end

	local function bind(root: Frame): ()
		bound, changingTree = true, true
		guide, settings = bindPanel(NAMES.GUIDE), bindPanel(NAMES.SETTINGS)
		if guide then
			bindGuide(guide)
		end
		if settings then
			local scroll = find(find(settings.frame, CONFIG.HOLDER_NAME), CONFIG.SCROLLING_NAME)
			if scroll and scroll:IsA("ScrollingFrame") then
				settingsScroll = scroll
				for _, row in scroll:GetChildren() do
					if row.Name == NAMES.SETTINGS_TEMPLATE and row:IsA("GuiObject") then
						track(row)
						row.Visible = false
					end
				end
				bindSlider(scroll, CONFIG.MUSIC_ROW_NAME, SETTINGS.KEYS.MUSIC)
				bindSlider(scroll, CONFIG.SOUNDS_ROW_NAME, SETTINGS.KEYS.SOUNDS)
				bindToggle(scroll, CONFIG.PERFORMANCE_ROW_NAME, SETTINGS.KEYS.PERFORMANCE)
				bindToggle(scroll, CONFIG.CAMERA_SHAKE_ROW_NAME, SETTINGS.KEYS.CAMERA_SHAKE)
			end
		end
		local holder = find(root, CONFIG.BUTTONS_NAME)
		if holder and holder:IsA("Frame") then
			buttons = holder
			local help, options = find(holder, CONFIG.GUIDE_BUTTON_NAME), find(holder, CONFIG.SETTINGS_BUTTON_NAME)
			if help and help:IsA("GuiButton") then
				guideButton = help
				local attentionScale = Instance.new("UIScale")
				attentionScale.Name = CONFIG.GUIDE_SCALE_NAME
				attentionScale.Scale = 1
				owned[attentionScale] = true
				attentionScale.Parent = help
				scale = attentionScale
				table.insert(
					bindingConnections,
					help.InputBegan:Connect(function(input: InputObject): ()
						if pointerInput(input) then
							attentionConsumed = true
							stopPulse()
						end
					end)
				)
				table.insert(
					bindingConnections,
					help.Activated:Connect(function(): ()
						attentionConsumed = true
						stopPulse()
						setOpen(if openPanel == guide then nil else guide)
					end)
				)
				table.insert(bindingConnections, help:GetPropertyChangedSignal("Visible"):Connect(refreshAvailability))
			end
			if options and options:IsA("GuiButton") then
				table.insert(
					bindingConnections,
					options.Activated:Connect(function(): ()
						setOpen(if openPanel == settings then nil else settings)
					end)
				)
			end
			unregister = controller.RegisterPiece(CONFIG.GROUP_NAME, holder)
			table.insert(bindingConnections, holder:GetPropertyChangedSignal("Visible"):Connect(refreshAvailability))
		end
		ContextActionService:BindAction(
			CONFIG.GUIDE_ACTION_NAME,
			function(_action: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
				if
					state ~= Enum.UserInputState.Begin
					or UserInputService:GetFocusedTextBox() ~= nil
					or not available()
					or guide == nil
				then
					return Enum.ContextActionResult.Pass
				end
				setOpen(if openPanel == guide then nil else guide)
				return Enum.ContextActionResult.Sink
			end,
			false,
			HUDConfig.GUIDE_KEY_CODE
		)
		changingTree = false
		renderSettings()
		refreshAvailability()
	end

	local function structureChanged(instance: Instance): ()
		if changingTree or not alive or bindQueued then
			return
		end
		local cursor: Instance? = instance
		while cursor do
			if owned[cursor] then
				return
			end
			cursor = cursor.Parent
		end
		local relevant = boundParts[instance] == true
			or (instance.Parent == main and instance.Name == CONFIG.BUTTONS_NAME)
			or (instance.Parent == gui and (instance.Name == NAMES.GUIDE or instance.Name == NAMES.SETTINGS))
		if not relevant then
			for part in boundParts do
				if instance.Parent == part then
					relevant = true
					break
				end
			end
		end
		if not relevant then
			return
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		local parent = if root then root.Parent else nil
		local nextGui = if parent and parent:IsA("ScreenGui") then parent else nil
		if main ~= root or gui ~= nextGui then
			disconnectAll(rootConnections)
			unbind()
			main, gui = root, nextGui
			if nextGui then
				table.insert(rootConnections, nextGui.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, nextGui.DescendantRemoving:Connect(structureChanged))
				table.insert(rootConnections, nextGui:GetPropertyChangedSignal("Enabled"):Connect(refreshAvailability))
			end
			if root then
				table.insert(rootConnections, root:GetPropertyChangedSignal("Visible"):Connect(refreshAvailability))
			end
		end
		if not bound and root and nextGui then
			bind(root)
		else
			refreshAvailability()
		end
	end

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject): ()
			local active = drag
			if
				active
				and (
					input == active.input
					or (
						active.input.UserInputType == Enum.UserInputType.MouseButton1
						and input.UserInputType == Enum.UserInputType.MouseMovement
					)
				)
			then
				moveDrag(input)
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject): ()
			local active = drag
			if
				active
				and (
					input == active.input
					or (
						active.input.UserInputType == Enum.UserInputType.MouseButton1
						and input.UserInputType == Enum.UserInputType.MouseButton1
					)
				)
			then
				endDrag(input.UserInputState ~= Enum.UserInputState.Cancel)
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.WindowFocusReleased:Connect(function(): ()
			endDrag(false)
		end)
	)
	table.insert(connections, PlayerSettingsClient.Changed:Connect(renderSettings))
	table.insert(
		connections,
		localPlayer:GetAttributeChangedSignal(CONFIG.REDUCED_MOTION_ATTRIBUTE):Connect(refreshAvailability)
	)
	table.insert(connections, controller.Changed:Connect(reconcile))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main, gui = nil, nil
	end
end

return HUDPanels
