--!strict

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local TutorialSkipClient = require(ReplicatedStorage.Shared.Modules.TutorialSkipClient)
local CameraModeController = require(script.Parent.Parent.Parent.Controllers.CameraModeController)
local HUDMotion = require(script.Parent.HUDMotion)
local HUDMotionProxy = require(script.Parent.HUDMotionProxy)

type Controller = {
	GetRoot: () -> Frame?,
	GetRevealDelay: ((HUDConfig.Group) -> number)?,
	IsGroupVisible: (HUDConfig.Group) -> boolean,
	IsGroupEligible: ((HUDConfig.Group) -> boolean)?,
	GetStage: (() -> HUDConfig.Stage)?,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}
type Panel = { frame: Frame, close: GuiButton, revision: number }
-- min / max: the setting's range, which the track's 0..1 maps onto.
type Slider =
	{ name: PlayerSettingsClient.Name, track: ImageLabel, knob: ImageButton, y: UDim, min: number, max: number }
type Drag = { slider: Slider, input: InputObject, offset: number, scrolling: boolean, detent: number }

local CONFIG = HUDConfig.PANELS
local NAMES = HUDConfig.NAMES
local SETTINGS = HUDConfig.SETTINGS
local MOTION = HUDConfig.MOTION
local FEEDBACK = UIFeedbackConfig.PANELS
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
	local pulse: HUDMotion.Handle? = nil
	local motion: HUDMotion.Motion? = nil
	local proxies: HUDMotionProxy.Scope? = nil
	local attentionTimer: HUDMotion.Handle? = nil
	local tapSlider: Slider? = nil
	local panelInput: { [GuiObject]: { active: boolean, interactable: boolean } } = {}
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
		local shown = main ~= nil and main.Visible and gui ~= nil and gui.Enabled
		if openPanel ~= nil then
			-- The buttons hide behind an open panel (HUDController panel focus), so an open
			-- panel stays while they are eligible rather than showing.
			local isEligible = controller.IsGroupEligible
			return shown
				and (if isEligible then isEligible(CONFIG.GROUP_NAME) else controller.IsGroupVisible(CONFIG.GROUP_NAME))
		end
		return shown and controller.IsGroupVisible(CONFIG.GROUP_NAME) and buttons ~= nil and buttons.Visible
	end

	local function stopPulse(): ()
		if attentionTimer then
			attentionTimer:Cancel()
			attentionTimer = nil
		end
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

	local function setPanelInput(panel: Panel, enabled: boolean): ()
		local objects: { Instance } = panel.frame:GetDescendants()
		table.insert(objects, panel.frame)
		for _, object in objects do
			local cursor: Instance? = object
			local presentation = false
			while cursor and cursor ~= panel.frame do
				if cursor.Name == MOTION.PROXY_NAME then
					presentation = true
					break
				end
				cursor = cursor.Parent
			end
			if not presentation and object:IsA("GuiObject") then
				local original = panelInput[object]
				if original == nil then
					original = { active = object.Active, interactable = object.Interactable }
					panelInput[object] = original
				end
				object.Active = enabled and original.active
				object.Interactable = enabled and original.interactable
			end
		end
		panel.close.Modal = enabled
	end

	local function panelRows(panel: Panel): { GuiObject }
		local holder = panel.frame:FindFirstChild(CONFIG.HOLDER_NAME)
		local scroll = if holder then holder:FindFirstChild(CONFIG.SCROLLING_NAME) else nil
		local rows: { GuiObject } = {}
		if scroll then
			for _, row in scroll:GetChildren() do
				if row:IsA("GuiObject") and row.Visible then
					table.insert(rows, row)
				end
			end
		end
		table.sort(rows, function(a: GuiObject, b: GuiObject): boolean
			return a.LayoutOrder < b.LayoutOrder
		end)
		return rows
	end

	local function animatePanel(panel: Panel, opening: boolean): ()
		panel.revision += 1
		local revision = panel.revision
		setPanelInput(panel, opening)
		local current = motion
		if current == nil or changingTree then
			panel.frame.Visible = opening
			return
		end
		local panelScale = current:scale(panel.frame)
		if not opening then
			if proxies then
				for _, row in panelRows(panel) do
					proxies:cancel(row)
				end
			end
			if not panel.frame.Visible then
				return
			end
			current:play(panelScale, { Scale = MOTION.PANEL_CLOSE.SCALE }, "PANEL_CLOSE"):OnComplete(function(): ()
				if panel.revision == revision then
					panel.frame.Visible = false
				end
			end)
			return
		end
		panel.frame.Visible = true
		current:cancel(panelScale)
		panelScale.Scale = MOTION.PANEL_OPEN.FROM_SCALE
		local presentations: { HUDMotionProxy.Token } = {}
		local proxy = proxies
		if proxy then
			for _, row in panelRows(panel) do
				local token = proxy:prepare(row)
				if token then
					table.insert(presentations, token)
				end
			end
		end
		current:play(panelScale, { Scale = 1 }, "PANEL_OPEN"):OnComplete(function(): ()
			if panel.revision ~= revision or openPanel ~= panel then
				return
			end
			if proxy then
				for index, token in presentations do
					proxy:reveal(
						token,
						"PANEL_ROW",
						-MOTION.PANEL_ROW.OFFSET,
						0,
						(index - 1) * MOTION.PANEL_ROW.STAGGER
					)
				end
			end
		end)
	end

	local setOpen: (nextPanel: Panel?, announce: boolean?) -> ()

	-- HUDController hides the rest of the HUD while this attribute is set; gamepad B closes.
	local function setFocus(open: boolean): ()
		if (localPlayer:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) == true) == open then
			return
		end
		if open then
			ContextActionService:BindAction(
				CONFIG.CLOSE_ACTION_NAME,
				function(_action: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
					if state ~= Enum.UserInputState.Begin or openPanel == nil then
						return Enum.ContextActionResult.Pass
					end
					setOpen(nil, true)
					return Enum.ContextActionResult.Sink
				end,
				false,
				CONFIG.CLOSE_KEY_CODE
			)
		else
			ContextActionService:UnbindAction(CONFIG.CLOSE_ACTION_NAME)
		end
		localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN, if open then true else nil)
	end

	-- Only player-driven opens and closes announce themselves; forced closes stay quiet.
	function setOpen(nextPanel: Panel?, announce: boolean?): ()
		if nextPanel and not available() then
			return
		end
		endDrag(false)
		local previous = openPanel
		openPanel = nextPanel
		if previous ~= nil and previous == settings and nextPanel ~= previous then
			TutorialSkipClient.CancelConfirm()
		end
		if announce and nextPanel ~= previous then
			SoundCues.play(if nextPanel ~= nil then "ui_open" else "ui_close")
		end
		if guide then
			if guide == nextPanel or guide == previous or changingTree then
				animatePanel(guide, guide == nextPanel)
			end
		end
		if settings then
			if settings == nextPanel or settings == previous or changingTree then
				animatePanel(settings, settings == nextPanel)
			end
		end
		CameraModeController.SetHudPanelOpen(nextPanel ~= nil)
		setFocus(nextPanel ~= nil)
		-- The button a gamepad opened the panel from hides behind it, so selection moves to the
		-- panel's close button, and leaves a closing panel.
		local selected = GuiService.SelectedObject
		if nextPanel ~= nil and string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" then
			GuiService.SelectedObject = nextPanel.close
		elseif
			previous ~= nil
			and previous ~= nextPanel
			and selected ~= nil
			and selected:IsDescendantOf(previous.frame)
		then
			GuiService.SelectedObject = nil
		end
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
		-- The buttons are hidden behind an open panel; the pulse waits until they return.
		if openPanel ~= nil then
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
		-- The buttons show through the opening (for Settings' Tutorial row), but the Guide's one-time
		-- pulse still waits for the full HUD, as before, so the opening stays quiet.
		local getStage = controller.GetStage
		if getStage ~= nil and getStage() ~= HUDConfig.STAGES.FULL then
			stopPulse()
			return
		end
		if attentionConsumed or attentionTimer then
			return
		end
		local current = motion
		if current == nil then
			return
		end
		local delay = if controller.GetRevealDelay then controller.GetRevealDelay(CONFIG.GROUP_NAME) else 0
		local function beginPulse(): ()
			attentionTimer = nil
			if not alive or not available() or attentionConsumed or openPanel ~= nil then
				return
			end
			attentionConsumed = true
			local tween = current:play(attentionScale, { Scale = MOTION.ATTENTION.SCALE }, "ATTENTION")
			pulse = tween
			tween:OnComplete(function(): ()
				if pulse == tween then
					pulse = nil
					attentionScale.Scale = 1
				end
			end)
		end
		if delay > 0 then
			attentionTimer = current:after(delay, beginPulse)
		else
			beginPulse()
		end
	end

	local function renderSettings(): ()
		for _, slider in sliders do
			local value = PlayerSettingsClient.Get(slider.name)
			if type(value) == "number" then
				local knob = slider.knob
				local fraction = math.clamp((value - slider.min) / (slider.max - slider.min), 0, 1)
				local position = UDim2.new(
					fraction,
					(knob.AnchorPoint.X - fraction) * knob.AbsoluteSize.X,
					slider.y.Scale,
					slider.y.Offset
				)
				if motion then
					if tapSlider == slider then
						motion:play(knob, { Position = position }, "SLIDER_TAP")
					else
						motion:cancel(knob)
						knob.Position = position
					end
				else
					knob.Position = position
				end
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
			local fraction = (input.Position.X - slider.track.AbsolutePosition.X - width / 2 - active.offset) / travel
			local clamped = math.clamp(fraction, 0, 1)
			PlayerSettingsClient.Set(slider.name, slider.min + clamped * (slider.max - slider.min))
			-- After Set, so the Sound Effects tick previews the new level.
			local detent = math.floor(clamped / FEEDBACK.SLIDER_DETENT_STEP + 0.5)
			if detent ~= active.detent then
				active.detent = detent
				SoundCues.play("ui_hover")
			end
		end
	end

	local function bindSlider(scroll: ScrollingFrame, rowName: string, name: PlayerSettingsClient.Name): ()
		local line = find(find(scroll, rowName), CONFIG.TRACK_NAME)
		local knob = find(line, CONFIG.KNOB_NAME)
		if not (line and line:IsA("ImageLabel") and knob and knob:IsA("ImageButton")) then
			return
		end
		local originalPosition, originalActive = knob.Position, line.Active
		local minimum, maximum = PlayerSettingsClient.Range(name)
		if not (maximum > minimum) then
			return
		end
		local slider: Slider =
			{ name = name, track = line, knob = knob, y = originalPosition.Y, min = minimum, max = maximum }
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
			local current = PlayerSettingsClient.Get(name)
			drag = {
				slider = slider,
				input = input,
				scrolling = scroll.ScrollingEnabled,
				offset = if onKnob then input.Position.X - knob.AbsolutePosition.X - knob.AbsoluteSize.X / 2 else 0,
				detent = if type(current) == "number"
					then math.floor((current - minimum) / (maximum - minimum) / FEEDBACK.SLIDER_DETENT_STEP + 0.5)
					else -1,
			}
			PlayerSettingsClient.BeginPreview(name)
			scroll.ScrollingEnabled = false
			tapSlider = if onKnob then nil else slider
			moveDrag(input)
			tapSlider = nil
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

	-- An On / Off row: getEnabled says which button is lit, setEnabled takes a tap (true for On).
	local function bindToggle(row: Instance?, getEnabled: () -> boolean, setEnabled: (enabled: boolean) -> ()): ()
		local holder = find(row, CONFIG.TOGGLE_BUTTONS_NAME)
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
		local current = motion
		if current then
			current:scale(on)
			current:scale(off)
		end
		table.insert(restores, function(): ()
			on.Image, off.Image = onImage, offImage
		end)
		local swapPending = false
		local toggleRevision = 0
		local function render(): ()
			if swapPending then
				return
			end
			local enabled = getEnabled()
			on.Image = if enabled then green.Value else onGrey.Value
			off.Image = if enabled then offGrey.Value else red.Value
		end
		table.insert(toggleRenders, render)
		for _, value in { green, onGrey, red, offGrey } do
			table.insert(bindingConnections, value:GetPropertyChangedSignal("Value"):Connect(render))
		end
		local function choose(enabled: boolean): ()
			if openPanel == settings and available() then
				toggleRevision += 1
				local revision = toggleRevision
				local current = motion
				swapPending = current ~= nil
				setEnabled(enabled)
				SoundCues.play("ui_click", {
					pitch = if enabled then FEEDBACK.TOGGLE_ON_PITCH else FEEDBACK.TOGGLE_OFF_PITCH,
				})
				if current then
					for _, button in { on, off } do
						local buttonScale = current:scale(button)
						current:cancel(buttonScale)
						buttonScale.Scale = 1
					end
					local toggleScale = current:scale(if enabled then on else off)
					current
						:play(toggleScale, { Scale = MOTION.TOGGLE_PRESS.SCALE }, "TOGGLE_PRESS")
						:OnComplete(function(): ()
							if revision ~= toggleRevision then
								return
							end
							swapPending = false
							render()
							current:play(toggleScale, { Scale = 1 }, "BUTTON_RELEASE")
						end)
				end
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

	local function bindSettingToggle(scroll: ScrollingFrame, rowName: string, name: PlayerSettingsClient.Name): ()
		bindToggle(find(scroll, rowName), function(): boolean
			return PlayerSettingsClient.Get(name) == true
		end, function(enabled: boolean): ()
			PlayerSettingsClient.Set(name, enabled)
			PlayerSettingsClient.Commit(name)
		end)
	end

	-- Camera Sensitivity (QA hotfix 7): the artist's row when one is authored, otherwise a copy of the
	-- Music slider row, retitled and ordered right after the Sound Effects row.
	local function addSensitivityRow(scroll: ScrollingFrame): ()
		if scroll:FindFirstChild(CONFIG.CAMERA_SENSITIVITY_ROW_NAME) then
			return
		end
		local music = scroll:FindFirstChild(CONFIG.MUSIC_ROW_NAME)
		if not (music and music:IsA("GuiObject")) then
			return
		end
		local row = music:Clone()
		row.Name = CONFIG.CAMERA_SENSITIVITY_ROW_NAME
		-- A fixed order after the authored rows and before the Tutorial row; a tie would leave the
		-- list order to chance (review, 2026-11-23).
		row.LayoutOrder = CONFIG.CAMERA_SENSITIVITY_ROW_LAYOUT_ORDER
		local title = row:FindFirstChild(CONFIG.ROW_TITLE_NAME)
		if title and title:IsA("TextLabel") then
			title.Text = CONFIG.CAMERA_SENSITIVITY_TITLE
		end
		owned[row] = true
		row.Parent = scroll
	end

	-- Base Marker (QA hotfix 5): the artist's row when one is authored, otherwise a copy of the
	-- Camera Shake toggle row, retitled and ordered between Camera Sensitivity and Tutorial.
	local function addReturnWaypointRow(scroll: ScrollingFrame): ()
		if scroll:FindFirstChild(CONFIG.RETURN_WAYPOINT_ROW_NAME) then
			return
		end
		local cameraShake = scroll:FindFirstChild(CONFIG.CAMERA_SHAKE_ROW_NAME)
		if not (cameraShake and cameraShake:IsA("GuiObject")) then
			return
		end
		local row = cameraShake:Clone()
		row.Name = CONFIG.RETURN_WAYPOINT_ROW_NAME
		row.LayoutOrder = CONFIG.RETURN_WAYPOINT_ROW_LAYOUT_ORDER
		local title = row:FindFirstChild(CONFIG.ROW_TITLE_NAME)
		if title and title:IsA("TextLabel") then
			title.Text = CONFIG.RETURN_WAYPOINT_TITLE
		end
		owned[row] = true
		row.Parent = scroll
	end

	-- The "Tutorial" row (docs/specs/skip-tutorial.md): a copy of the artist's hidden Template row.
	-- Off asks first (the title warns, Off reads YES), then skips; after a skip it turns hints on
	-- or off for this server.
	local function bindTutorial(scroll: ScrollingFrame): ()
		local template = scroll:FindFirstChild(NAMES.SETTINGS_TEMPLATE)
		if not (template and template:IsA("GuiObject")) then
			return
		end
		local row = template:Clone()
		row.Name = CONFIG.TUTORIAL_ROW_NAME
		row.LayoutOrder = CONFIG.TUTORIAL_ROW_LAYOUT_ORDER
		row.Visible = true
		owned[row] = true
		row.Parent = scroll
		local title = row:FindFirstChild(CONFIG.ROW_TITLE_NAME)
		local holder = row:FindFirstChild(CONFIG.TOGGLE_BUTTONS_NAME)
		local off = if holder then holder:FindFirstChild(CONFIG.OFF_NAME) else nil
		local offText = if off then off:FindFirstChild(CONFIG.BUTTON_TEXT_NAME) else nil
		local authoredOffText = if offText and offText:IsA("TextLabel") then offText.Text else ""
		local function renderText(): ()
			local view = TutorialSkipClient.GetRow()
			if title and title:IsA("TextLabel") then
				title.Text = view.title
			end
			if offText and offText:IsA("TextLabel") then
				offText.Text = view.offText or authoredOffText
			end
		end
		table.insert(toggleRenders, renderText)
		bindToggle(row, function(): boolean
			return TutorialSkipClient.GetRow().enabled
		end, function(enabled: boolean): ()
			TutorialSkipClient.Press(enabled)
		end)
		renderText()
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
		-- An infinite run's version of a section; rows refresh if the mode arrives after binding.
		local guide = HUDConfig.GUIDE
		local function sectionText(index: number, section: any): (string, string)
			local infinite = Workspace:GetAttribute(guide.RUN_MODE_ATTRIBUTE) == guide.INFINITE_RUN_MODE
			local override = if infinite then guide.INFINITE_SECTIONS[index] else nil
			local chosen = override or section
			return chosen.title, chosen.body
		end
		local modeLabels: { { index: number, section: any, title: TextLabel, body: TextLabel } } = {}
		for index, section in guide.SECTIONS do
			local row = template:Clone()
			local title, body = row:FindFirstChild(CONFIG.GUIDE_TITLE_NAME), row:FindFirstChild(CONFIG.GUIDE_BODY_NAME)
			if title and title:IsA("TextLabel") and body and body:IsA("TextLabel") then
				owned[row] = true
				row.Name = string.format(CONFIG.GUIDE_ROW_NAME_FORMAT, index)
				row.LayoutOrder = index
				title.Text, body.Text = sectionText(index, section)
				if guide.INFINITE_SECTIONS[index] ~= nil then
					table.insert(modeLabels, { index = index, section = section, title = title, body = body })
				end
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
		if #modeLabels > 0 then
			table.insert(
				bindingConnections,
				Workspace:GetAttributeChangedSignal(guide.RUN_MODE_ATTRIBUTE):Connect(function(): ()
					for _, entry in modeLabels do
						entry.title.Text, entry.body.Text = sectionText(entry.index, entry.section)
					end
				end)
			)
		end
	end

	local function bindPanel(name: string): Panel?
		local frame = find(gui, name)
		if not (frame and frame:IsA("Frame")) then
			return nil
		end
		local originalVisible, authoredSize = frame.Visible, frame.Size
		table.insert(restores, function(): ()
			frame.Visible = originalVisible
			frame.Size = authoredSize
		end)
		frame.Visible = false
		if motion then
			motion:scale(frame)
		end
		local screen = gui
		if screen then
			-- The scale-only art shrinks to ~170 px tall on a landscape phone; give it a pixel
			-- floor and keep the authored size wherever it is already taller.
			local function fit(): ()
				local vh = screen.AbsoluteSize.Y
				if vh <= 0 then
					return
				end
				local minimum = math.min(CONFIG.MIN_HEIGHT_PIXELS, CONFIG.MAX_HEIGHT_SCALE * vh)
				frame.Size = if authoredSize.Y.Scale * vh + authoredSize.Y.Offset >= minimum
					then authoredSize
					else UDim2.new(authoredSize.X.Scale, authoredSize.X.Offset, minimum / vh, 0)
			end
			table.insert(bindingConnections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
			fit()
		end
		local close = find(find(find(frame, CONFIG.HOLDER_NAME), CONFIG.BOTTOM_NAME), CONFIG.CLOSE_NAME)
		if not (close and close:IsA("GuiButton")) then
			return nil
		end
		local originalModal = close.Modal
		table.insert(restores, function(): ()
			close.Modal = originalModal
		end)
		close.Modal = false
		table.insert(
			bindingConnections,
			close.Activated:Connect(function(): ()
				setOpen(nil, true)
			end)
		)
		return { frame = frame, close = close, revision = 0 }
	end

	local function bindButtonMotion(button: GuiButton, isGuide: boolean): UIScale?
		local current = motion
		if current == nil then
			return nil
		end
		local buttonScale = current:scale(button)
		local hovering, pressed = false, false
		table.insert(
			bindingConnections,
			button.MouseEnter:Connect(function(): ()
				local input = UserInputService:GetLastInputType()
				if input ~= Enum.UserInputType.MouseMovement and input ~= Enum.UserInputType.MouseButton1 then
					return
				end
				hovering = true
				if available() and not pressed then
					if isGuide then
						stopPulse()
					end
					SoundCues.play("ui_hover")
					current:play(buttonScale, { Scale = MOTION.BUTTON_HOVER.SCALE }, "BUTTON_HOVER")
				end
			end)
		)
		table.insert(
			bindingConnections,
			button.MouseLeave:Connect(function(): ()
				hovering = false
				if not pressed then
					current:play(buttonScale, { Scale = 1 }, "BUTTON_RELEASE")
				end
			end)
		)
		table.insert(
			bindingConnections,
			button.InputBegan:Connect(function(input: InputObject): ()
				if pointerInput(input) and available() then
					pressed = true
					if isGuide then
						attentionConsumed = true
						stopPulse()
					end
					current:play(buttonScale, { Scale = MOTION.BUTTON_PRESS.SCALE }, "BUTTON_PRESS")
				end
			end)
		)
		local function release(input: InputObject): ()
			if pressed and pointerInput(input) then
				pressed = false
				current:play(
					buttonScale,
					{ Scale = if hovering then MOTION.BUTTON_HOVER.SCALE else 1 },
					"BUTTON_RELEASE"
				)
			end
		end
		table.insert(bindingConnections, button.InputEnded:Connect(release))
		table.insert(bindingConnections, UserInputService.InputEnded:Connect(release))
		return buttonScale
	end

	local function unbind(): ()
		generation += 1
		bindQueued = false
		changingTree = true
		disconnectAll(bindingConnections)
		ContextActionService:UnbindAction(CONFIG.GUIDE_ACTION_NAME)
		setOpen(nil)
		stopPulse()
		if proxies then
			proxies:destroy()
			proxies = nil
		end
		if motion then
			motion:destroy()
			motion = nil
		end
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
		for object, original in panelInput do
			object.Active, object.Interactable = original.active, original.interactable
		end
		table.clear(panelInput)
		buttons, guideButton, scale = nil, nil, nil
		guide, settings, settingsScroll = nil, nil, nil
		bound = false
		changingTree = false
	end

	local function bind(root: Frame): ()
		bound, changingTree = true, true
		motion = HUDMotion.new(root, localPlayer)
		proxies = HUDMotionProxy.new(motion :: HUDMotion.Motion)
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
						local originalVisible = row.Visible
						table.insert(restores, function(): ()
							row.Visible = originalVisible
						end)
						row.Visible = false
					end
				end
				-- Copy the Music and Camera Shake rows before binding changes them.
				addSensitivityRow(scroll)
				addReturnWaypointRow(scroll)
				bindSlider(scroll, CONFIG.MUSIC_ROW_NAME, SETTINGS.KEYS.MUSIC)
				bindSlider(scroll, CONFIG.SOUNDS_ROW_NAME, SETTINGS.KEYS.SOUNDS)
				bindSlider(scroll, CONFIG.CAMERA_SENSITIVITY_ROW_NAME, SETTINGS.KEYS.CAMERA_SENSITIVITY)
				bindSettingToggle(scroll, CONFIG.PERFORMANCE_ROW_NAME, SETTINGS.KEYS.PERFORMANCE)
				bindSettingToggle(scroll, CONFIG.CAMERA_SHAKE_ROW_NAME, SETTINGS.KEYS.CAMERA_SHAKE)
				bindSettingToggle(scroll, CONFIG.RETURN_WAYPOINT_ROW_NAME, SETTINGS.KEYS.RETURN_WAYPOINT)
				bindTutorial(scroll)
			end
		end
		local holder = find(root, CONFIG.BUTTONS_NAME)
		if holder and holder:IsA("Frame") then
			buttons = holder
			local help, options = find(holder, CONFIG.GUIDE_BUTTON_NAME), find(holder, CONFIG.SETTINGS_BUTTON_NAME)
			if help and help:IsA("GuiButton") then
				guideButton = help
				scale = bindButtonMotion(help, true)
				table.insert(
					bindingConnections,
					help.Activated:Connect(function(): ()
						attentionConsumed = true
						stopPulse()
						-- setOpen plays the open or close cue.
						setOpen(if openPanel == guide then nil else guide, true)
					end)
				)
				table.insert(bindingConnections, help:GetPropertyChangedSignal("Visible"):Connect(refreshAvailability))
			end
			if options and options:IsA("GuiButton") then
				bindButtonMotion(options, false)
				table.insert(
					bindingConnections,
					options.Activated:Connect(function(): ()
						setOpen(if openPanel == settings then nil else settings, true)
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
				setOpen(if openPanel == guide then nil else guide, true)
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
		-- Bind adds UIScales and text caps under bound parts; only artist GuiObjects
		-- change the panel's shape, so ignore the rest or each bind re-triggers itself.
		if changingTree or not alive or bindQueued or not instance:IsA("GuiObject") then
			return
		end
		local cursor: Instance? = instance
		while cursor do
			if owned[cursor] or cursor.Name == MOTION.PROXY_NAME then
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
	table.insert(connections, TutorialSkipClient.Changed:Connect(renderSettings))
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
