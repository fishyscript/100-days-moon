--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CONFIG = GameConfig.LOBBY_QUEUE
local UI = CONFIG.UI
local FEEDBACK = UIFeedbackConfig.LOBBY
local LOCAL_PLAYER = Players.LocalPlayer

local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
for _, name in { UI.SCREEN_GUI_NAME, UI.LEGACY_SCREEN_GUI_NAME } do
	local gui = playerGui:FindFirstChild(name)
	if gui and gui:IsA("ScreenGui") then
		gui.Enabled = false
	end
end

local Network = require(ReplicatedStorage.Shared.Modules.Network)

type SizeView = {
	partySize: number,
	host: GuiObject,
	visual: Frame,
	input: TextButton,
	default: ImageButton,
	selected: ImageButton,
	scale: UIScale,
	hovered: boolean,
	pressed: boolean,
}
type ActionView = {
	host: ImageButton,
	input: TextButton,
	scale: UIScale,
	defaultImage: string,
	activeImage: string,
	baseTransparency: number,
	imageFeedback: boolean,
	hovered: boolean,
	pressed: boolean,
}
-- The hover/press state both view kinds share.
type FeedbackView = {
	input: TextButton,
	hovered: boolean,
	pressed: boolean,
}

local PartyQueueController = { Priority = 100 }
local screenGui: ScreenGui
local panel: GuiObject
local panelScale: UIScale
local panelPosition: UDim2
local authoredSize: UDim2
local aspectRatio: number
local statusLabel: TextLabel
local sizeViews: { SizeView } = {}
local confirmView: ActionView
local backView: ActionView
local selectedPartySize: number? = nil
local selectionActive = false
local requestPending = false
local pendingStatusText = UI.PENDING_STATUS_TEXT
local requestRevision = 0
local presentationRevision = 0
local presentationHydrated = false
local lastCommandCueAt = -math.huge
local activeTweens: { [Instance]: Tween } = {}
local renderAll: () -> ()

local function expect(parent: Instance, name: string, className: string): Instance
	local child = parent:FindFirstChild(name)
	assert(child and child:IsA(className), `[PartyQueueController] Missing {parent:GetFullName()}.{name} ({className})`)
	return child
end

local function tween(target: Instance, seconds: number, goals: { [string]: any }, easing: Enum.EasingStyle?): Tween
	local previous = activeTweens[target]
	if previous then
		previous:Cancel()
	end
	local animation = TweenService:Create(
		target,
		TweenInfo.new(seconds, easing or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goals
	)
	activeTweens[target] = animation
	animation.Completed:Once(function()
		if activeTweens[target] == animation then
			activeTweens[target] = nil
		end
	end)
	animation:Play()
	return animation
end

local function addScale(host: GuiObject, name: string): UIScale
	local scale = Instance.new("UIScale")
	scale.Name = name
	scale.Parent = host
	return scale
end

local function addInput(host: GuiObject): TextButton
	local input = Instance.new("TextButton")
	input.Name = "PartyQueueHitTarget"
	input.AnchorPoint = Vector2.new(0.5, 0.5)
	input.Position = UDim2.fromScale(0.5, 0.5)
	input.Size = UDim2.fromScale(1, 1)
	input.BackgroundTransparency = 1
	input.Text = ""
	input.AutoButtonColor = false
	input.ZIndex = host.ZIndex + 1
	input.Parent = host
	return input
end

local function isActive(): boolean
	return selectionActive and screenGui.Enabled
end

local function setInputEnabled(input: TextButton, enabled: boolean)
	input.Active = enabled
	input.Interactable = enabled
	input.Selectable = enabled
end

local function targetScale(hovered: boolean, pressed: boolean): number
	return if pressed then UI.PRESS_SCALE elseif hovered then UI.HOVER_SCALE else 1
end

local function renderSize(view: SizeView)
	local enabled = isActive() and not requestPending
	view.hovered = view.hovered and enabled
	view.pressed = view.pressed and enabled
	setInputEnabled(view.input, enabled)
	local selected = selectedPartySize == view.partySize
	view.default.Visible = not selected
	view.selected.Visible = selected
	-- Keep the image border at its authored size on hover; only the artwork
	-- moves, leaving the grid cell and touch target stationary.
	tween(view.visual, UI.PRESS_OUT_SECONDS, {
		Position = UDim2.new(0.5, 0, 0.5, if view.hovered then -UI.CARD_HOVER_LIFT_PIXELS else 0),
	})
	tween(
		view.scale,
		if view.pressed then UI.PRESS_IN_SECONDS else UI.PRESS_OUT_SECONDS,
		{ Scale = if view.pressed then UI.PRESS_SCALE else 1 },
		if view.pressed then Enum.EasingStyle.Quad else Enum.EasingStyle.Back
	)
end

local function renderAction(view: ActionView, enabled: boolean)
	view.hovered = view.hovered and enabled
	view.pressed = view.pressed and enabled
	setInputEnabled(view.input, enabled)
	view.host.Interactable = enabled
	if view.imageFeedback then
		view.host.Image = if view.hovered or view.pressed then view.activeImage else view.defaultImage
		tween(view.host, UI.TWEEN_SECONDS, {
			ImageTransparency = if enabled then view.baseTransparency else UI.DISABLED_IMAGE_TRANSPARENCY,
		})
	else
		view.host.Image = view.defaultImage
		view.host.ImageTransparency = view.baseTransparency
	end
	tween(
		view.scale,
		if view.pressed then UI.PRESS_IN_SECONDS else UI.PRESS_OUT_SECONDS,
		{ Scale = targetScale(view.hovered, view.pressed) },
		if view.pressed then Enum.EasingStyle.Quad else Enum.EasingStyle.Back
	)
end

renderAll = function()
	statusLabel.Text = if requestPending
		then pendingStatusText
		elseif selectedPartySize then UI.READY_SUMMARY_TEXT
		else UI.AWAITING_SUMMARY_TEXT
	for _, view in sizeViews do
		renderSize(view)
	end
	renderAction(confirmView, isActive() and selectedPartySize ~= nil and not requestPending)
	renderAction(backView, isActive() and not requestPending)
end

local function clearFeedback()
	for _, view in sizeViews do
		view.hovered = false
		view.pressed = false
	end
	confirmView.hovered = false
	confirmView.pressed = false
	backView.hovered = false
	backView.pressed = false
end

local function layout()
	local viewport = screenGui.AbsoluteSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local mobile = UserInputService.TouchEnabled or viewport.X < UI.COMPACT_VIEWPORT_WIDTH
	local width = math.min(
		if mobile
			then viewport.X * UI.MOBILE_SCREEN_FRACTION
			else viewport.X * authoredSize.X.Scale + authoredSize.X.Offset,
		viewport.Y * UI.MOBILE_SCREEN_FRACTION * aspectRatio
	)
	panel.Size = UDim2.fromOffset(width, width / aspectRatio)
end

local function bindTouchTarget(host: GuiObject, input: TextButton, scale: UIScale?)
	local function resize()
		-- Offset padding is also scaled by the opening/press tweens, so compensate
		-- to retain a 44px touch target without resizing any visible artwork.
		local factor = panelScale.Scale * (if scale then scale.Scale else 1)
		local size = host.AbsoluteSize
		input.Size = UDim2.new(
			1,
			math.ceil(math.max(0, (UI.MIN_TOUCH_SIZE_PIXELS - size.X) / factor)),
			1,
			math.ceil(math.max(0, (UI.MIN_TOUCH_SIZE_PIXELS - size.Y) / factor))
		)
	end
	host:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
end

local function updateSelectionPresentation()
	local active = LOCAL_PLAYER:GetAttribute(CONFIG.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true
	if selectionActive == active then
		return
	end
	selectionActive = active
	requestRevision += 1
	requestPending = false
	selectedPartySize = nil
	clearFeedback()
	presentationRevision += 1
	local revision = presentationRevision
	if presentationHydrated then
		if active then
			SoundCues.play("ui_open")
		elseif os.clock() - lastCommandCueAt > FEEDBACK.COMMAND_CLOSE_DEDUPE_SECONDS then
			SoundCues.play("ui_close")
		end
	end
	if active then
		screenGui.Enabled = true
		panel.Position = panelPosition + UDim2.fromOffset(0, UI.OPEN_OFFSET_PIXELS)
		panelScale.Scale = UI.OPEN_SCALE
		layout()
		tween(panel, UI.OPEN_SECONDS, { Position = panelPosition })
		tween(panelScale, UI.OPEN_SECONDS, { Scale = 1 }, Enum.EasingStyle.Back)
	else
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
		tween(panel, UI.CLOSE_SECONDS, { Position = panelPosition + UDim2.fromOffset(0, UI.OPEN_OFFSET_PIXELS) })
		local animation = tween(panelScale, UI.CLOSE_SECONDS, { Scale = UI.OPEN_SCALE })
		animation.Completed:Once(function()
			if revision == presentationRevision and not selectionActive then
				screenGui.Enabled = false
			end
		end)
	end
	renderAll()
end

local function sendRequest(action: number, partySize: number): boolean
	if not isActive() or requestPending then
		return false
	end
	requestPending = true
	pendingStatusText = if action == Network.PartyQueueAction.Cancel
		then UI.CANCEL_STATUS_TEXT
		else UI.PENDING_STATUS_TEXT
	requestRevision += 1
	local revision = requestRevision
	clearFeedback()
	renderAll()
	Network.Packets.PartyQueueRequest.send({ action = action, partySize = partySize })
	task.delay(UI.REQUEST_TIMEOUT_SECONDS, function()
		if requestRevision ~= revision or not requestPending or not isActive() then
			return
		end
		requestPending = false
		renderAll()
	end)
	return true
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
		or input.KeyCode == Enum.KeyCode.Return
		or input.KeyCode == Enum.KeyCode.Space
end

local function bindFeedback(view: FeedbackView, render: () -> ())
	local input = view.input
	input.MouseEnter:Connect(function()
		view.hovered = input.Interactable
		render()
	end)
	input.MouseLeave:Connect(function()
		view.hovered = false
		view.pressed = false
		render()
	end)
	input.SelectionGained:Connect(function()
		view.hovered = input.Interactable
		render()
	end)
	input.SelectionLost:Connect(function()
		view.hovered = false
		view.pressed = false
		render()
	end)
	input.InputBegan:Connect(function(event: InputObject)
		if input.Interactable and isPrimaryPress(event) then
			view.pressed = true
			render()
		end
	end)
	input.InputEnded:Connect(function(event: InputObject)
		if isPrimaryPress(event) then
			view.pressed = false
			render()
		end
	end)
end

local function makeAction(host: ImageButton, imageFeedback: boolean): ActionView
	host.AutoButtonColor = false
	host.Interactable = false
	host.Selectable = false
	return {
		host = host,
		input = addInput(host),
		scale = addScale(host, UI.INTERACTION_SCALE_NAME),
		defaultImage = (expect(host, "Default", "StringValue") :: StringValue).Value,
		activeImage = (expect(host, "Active", "StringValue") :: StringValue).Value,
		baseTransparency = host.ImageTransparency,
		imageFeedback = imageFeedback,
		hovered = false,
		pressed = false,
	}
end

function PartyQueueController.Init()
	-- StarterGui is copied on the first character spawn, which can take longer
	-- than the UI lookup timeout while Roblox loads the player's avatar.
	if LOCAL_PLAYER.Character == nil then
		LOCAL_PLAYER.CharacterAdded:Wait()
	end
	local gui = playerGui:WaitForChild(UI.SCREEN_GUI_NAME, UI.INSTANCE_WAIT_TIMEOUT_SECONDS)
	assert(
		gui and gui:IsA("ScreenGui"),
		"[PartyQueueController] StarterGui.PartySizeSelection did not reach PlayerGui after character spawn"
	)
	screenGui = gui
	screenGui.Enabled = false
	screenGui.ResetOnSpawn = false
	panel = expect(screenGui, "Container", "GuiObject") :: GuiObject
	panelPosition = panel.Position
	authoredSize = panel.Size
	aspectRatio = (expect(panel, "UIAspectRatioConstraint", "UIAspectRatioConstraint") :: UIAspectRatioConstraint).AspectRatio
	panelScale = addScale(panel, "PartyQueueOpenScale")
	local holder = expect(panel, "Holder", "GuiObject")
	local middle = expect(holder, "Middle", "GuiObject")
	local bottom = expect(holder, "Bottom", "GuiObject")
	statusLabel = expect(bottom, "SelectionStatus", "TextLabel") :: TextLabel
	local buttons = expect(bottom, "Buttons", "GuiObject")
	confirmView = makeAction(expect(buttons, "StartGameB", "ImageButton") :: ImageButton, true)
	backView = makeAction(expect(buttons, "CloseB", "ImageButton") :: ImageButton, false)
	local grid = expect(middle, "UIGridLayout", "UIGridLayout") :: UIGridLayout
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.FillDirectionMaxCells = UI.PARTY_COLUMNS
	grid.SortOrder = Enum.SortOrder.LayoutOrder

	for partySize = CONFIG.MIN_PARTY_SIZE, CONFIG.MAX_PARTY_SIZE do
		local host = expect(middle, "Party" .. partySize, "GuiObject") :: GuiObject
		host.LayoutOrder = partySize
		local default = expect(host, "DefaultH", "ImageButton") :: ImageButton
		local selected = expect(host, "SelectedH", "ImageButton") :: ImageButton
		local visual = Instance.new("Frame")
		visual.Name = "PartyQueueVisual"
		visual.AnchorPoint = Vector2.new(0.5, 0.5)
		visual.Position = UDim2.fromScale(0.5, 0.5)
		visual.Size = UDim2.fromScale(1, 1)
		visual.BackgroundTransparency = 1
		visual.BorderSizePixel = 0
		visual.ZIndex = host.ZIndex
		visual.Parent = host
		for _, image in { default, selected } do
			image.AutoButtonColor = false
			image.Interactable = false
			image.Selectable = false
			image.Parent = visual
		end
		local view: SizeView = {
			partySize = partySize,
			host = host,
			visual = visual,
			input = addInput(host),
			default = default,
			selected = selected,
			scale = addScale(visual, UI.INTERACTION_SCALE_NAME),
			hovered = false,
			pressed = false,
		}
		table.insert(sizeViews, view)
		bindFeedback(view, function()
			renderSize(view)
		end)
		view.input.Activated:Connect(function()
			if not isActive() or requestPending then
				return
			end
			selectedPartySize = partySize
			view.pressed = false
			view.scale.Scale = UI.SELECTION_POP_SCALE
			SoundCues.play("ui_click", {
				pitch = FEEDBACK.PARTY_SIZE_BASE_PITCH
					+ (partySize - CONFIG.MIN_PARTY_SIZE) * FEEDBACK.PARTY_SIZE_PITCH_STEP,
			})
			renderAll()
		end)
	end
	bindFeedback(confirmView, function()
		renderAction(confirmView, isActive() and selectedPartySize ~= nil and not requestPending)
	end)
	bindFeedback(backView, function()
		renderAction(backView, isActive() and not requestPending)
	end)
	confirmView.input.Activated:Connect(function()
		if selectedPartySize and sendRequest(Network.PartyQueueAction.Confirm, selectedPartySize) then
			lastCommandCueAt = os.clock()
			SoundCues.play("ui_confirm")
		end
	end)
	backView.input.Activated:Connect(function()
		if sendRequest(Network.PartyQueueAction.Cancel, 0) then
			lastCommandCueAt = os.clock()
			SoundCues.play("ui_close")
		end
	end)
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	for _, view in sizeViews do
		bindTouchTarget(view.host, view.input, nil)
	end
	bindTouchTarget(confirmView.host, confirmView.input, confirmView.scale)
	bindTouchTarget(backView.host, backView.input, backView.scale)
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.SELECTION_ACTIVE_ATTRIBUTE_NAME):Connect(updateSelectionPresentation)
	layout()
	renderAll()
	updateSelectionPresentation()
	presentationHydrated = true
end

return PartyQueueController
