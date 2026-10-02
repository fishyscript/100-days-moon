--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PartyMenuPresentation = require(script.Parent.Parent.UI.PartyMenuPresentation)
local CONFIG = GameConfig.LOBBY_QUEUE
local UI_CONFIG = CONFIG.UI
local LOCAL_PLAYER = Players.LocalPlayer

do
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	local selectionGui = playerGui:WaitForChild(UI_CONFIG.SCREEN_GUI_NAME, UI_CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if selectionGui and selectionGui:IsA("ScreenGui") then
		selectionGui.Enabled = false
	end
end

local Network = require(ReplicatedStorage.Shared.Modules.Network)

type TweenBucket = { [string]: Tween }

type SizeButtonView = {
	partySize: number,
	button: GuiButton,
	stroke: UIStroke,
	scale: UIScale,
	baseScale: number,
	baseBackgroundColor: Color3,
	baseStrokeColor: Color3,
	hovered: boolean,
}

type ActionButtonView = {
	button: GuiButton,
	label: TextLabel,
	stroke: UIStroke?,
	scale: UIScale,
	baseScale: number,
	baseBackgroundColor: Color3,
	baseLabelColor: Color3,
	baseStrokeColor: Color3?,
	hovered: boolean,
}

local Packets = Network.Packets
local PartyQueueAction = Network.PartyQueueAction

local PartyQueueController = {
	Priority = 100,
}

local screenGui: ScreenGui
local statusLabel: TextLabel
local summaryLabel: TextLabel
local statusAwaitingColor: Color3
local sizeButtonViews: { SizeButtonView } = {}
local confirmView: ActionButtonView
local backView: ActionButtonView

local selectedPartySize: number? = nil
local requestPending = false
local requestRevision = 0
local selectionActive: boolean? = nil
local activeTweens: { [Instance]: TweenBucket } = {}

local renderAll: () -> ()

local function fail(message: string): never
	error(`[PartyQueueController] {message}`, 3)
end

local function expectScreenGui(parent: Instance, name: string): ScreenGui
	local child = parent:WaitForChild(name, UI_CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if child == nil or not child:IsA("ScreenGui") then
		return fail(`{parent:GetFullName()}.{name} must be a ScreenGui`)
	end
	return child
end

local function expectGuiObject(parent: Instance, name: string): GuiObject
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("GuiObject") then
		return fail(`{parent:GetFullName()}.{name} must be a GuiObject`)
	end
	return child
end

local function expectGuiButton(parent: Instance, name: string): GuiButton
	local child = parent:FindFirstChild(name, true)
	if child == nil or not child:IsA("GuiButton") then
		return fail(`{parent:GetFullName()}.{name} must be a GuiButton`)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextLabel") then
		return fail(`{parent:GetFullName()}.{name} must be a TextLabel`)
	end
	return child
end

local function expectDirectStroke(parent: Instance): UIStroke
	local stroke = parent:FindFirstChildWhichIsA("UIStroke")
	if stroke == nil then
		return fail(`{parent:GetFullName()} must contain a direct UIStroke`)
	end
	return stroke
end

local function findBorderStroke(button: GuiButton): UIStroke?
	local overlay = button:FindFirstChild(UI_CONFIG.BORDER_OVERLAY_NAME)
	if overlay == nil then
		return nil
	end
	if not overlay:IsA("GuiObject") then
		return fail(`{overlay:GetFullName()} must be a GuiObject`)
	end
	return expectDirectStroke(overlay)
end

local function playTween(target: Instance, channel: string, tweenInfo: TweenInfo, goals: { [string]: any })
	local bucket = activeTweens[target]
	if bucket == nil then
		bucket = {}
		activeTweens[target] = bucket
	end

	local previous = bucket[channel]
	if previous then
		previous:Cancel()
	end

	local tween = TweenService:Create(target, tweenInfo, goals)
	bucket[channel] = tween
	tween.Completed:Once(function()
		if bucket[channel] == tween then
			bucket[channel] = nil
		end
	end)
	tween:Play()
end

local function tweenState(target: Instance, goals: { [string]: any })
	playTween(
		target,
		"State",
		TweenInfo.new(UI_CONFIG.TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goals
	)
end

local function getInteractionScale(button: GuiButton): (UIScale, number)
	local existing = button:FindFirstChild(UI_CONFIG.INTERACTION_SCALE_NAME)
	if existing ~= nil then
		if not existing:IsA("UIScale") then
			return fail(`{existing:GetFullName()} must be a UIScale`)
		end
		return existing, existing.Scale
	end

	local scale = Instance.new("UIScale")
	scale.Name = UI_CONFIG.INTERACTION_SCALE_NAME
	scale.Scale = 1
	scale.Parent = button
	return scale, 1
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
		or input.KeyCode == Enum.KeyCode.Return
		or input.KeyCode == Enum.KeyCode.Space
end

local function tweenPressed(scale: UIScale, baseScale: number, pressed: boolean)
	playTween(
		scale,
		"Press",
		TweenInfo.new(
			if pressed then UI_CONFIG.PRESS_IN_SECONDS else UI_CONFIG.PRESS_OUT_SECONDS,
			if pressed then Enum.EasingStyle.Quad else Enum.EasingStyle.Back,
			Enum.EasingDirection.Out
		),
		{
			Scale = if pressed then baseScale * UI_CONFIG.PRESS_SCALE else baseScale,
		}
	)
end

local function bindInteractionFeedback(
	button: GuiButton,
	scale: UIScale,
	baseScale: number,
	isEnabled: () -> boolean,
	setHovered: (boolean) -> ()
)
	button.AutoButtonColor = false
	button.Active = true

	button.MouseEnter:Connect(function()
		setHovered(isEnabled())
	end)
	button.MouseLeave:Connect(function()
		setHovered(false)
		tweenPressed(scale, baseScale, false)
	end)
	button.SelectionGained:Connect(function()
		setHovered(isEnabled())
	end)
	button.SelectionLost:Connect(function()
		setHovered(false)
		tweenPressed(scale, baseScale, false)
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if not isPrimaryPress(input) or not isEnabled() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			setHovered(true)
		end
		tweenPressed(scale, baseScale, true)
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if not isPrimaryPress(input) then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			setHovered(false)
		end
		tweenPressed(scale, baseScale, false)
	end)
end

local function isLocallyActive(): boolean
	return selectionActive == true and screenGui.Enabled
end

local function renderSizeButton(view: SizeButtonView)
	local enabled = isLocallyActive() and not requestPending
	view.hovered = view.hovered and enabled
	view.button.Interactable = enabled
	view.button.Selectable = enabled

	local selected = selectedPartySize == view.partySize
	PartyMenuPresentation.RenderSelection(view.button, selected)
	local backgroundColor = if selected
		then if view.hovered then UI_CONFIG.SELECTED_HOVER_BACKGROUND_COLOR else UI_CONFIG.SELECTED_BACKGROUND_COLOR
		else if view.hovered then UI_CONFIG.IDLE_HOVER_BACKGROUND_COLOR else view.baseBackgroundColor
	local strokeColor = if selected
		then UI_CONFIG.SELECTED_STROKE_COLOR
		else if view.hovered then UI_CONFIG.IDLE_HOVER_STROKE_COLOR else view.baseStrokeColor

	tweenState(view.button, {
		BackgroundColor3 = backgroundColor,
	})
	tweenState(view.stroke, {
		Color = strokeColor,
	})
	if not enabled then
		tweenPressed(view.scale, view.baseScale, false)
	end
end

local function renderConfirmButton()
	local enabled = isLocallyActive() and selectedPartySize ~= nil and not requestPending
	confirmView.hovered = confirmView.hovered and enabled
	confirmView.button.Interactable = enabled
	confirmView.button.Selectable = enabled

	tweenState(confirmView.button, {
		BackgroundColor3 = if enabled
			then if confirmView.hovered
				then UI_CONFIG.CONFIRM_HOVER_BACKGROUND_COLOR
				else UI_CONFIG.CONFIRM_ENABLED_BACKGROUND_COLOR
			else confirmView.baseBackgroundColor,
	})
	tweenState(confirmView.label, {
		TextColor3 = if enabled then UI_CONFIG.CONFIRM_ENABLED_TEXT_COLOR else confirmView.baseLabelColor,
	})
	if confirmView.stroke then
		tweenState(confirmView.stroke, {
			Color = if enabled then UI_CONFIG.CONFIRM_ENABLED_STROKE_COLOR else confirmView.baseStrokeColor :: Color3,
		})
	end
	if not enabled then
		tweenPressed(confirmView.scale, confirmView.baseScale, false)
	end
end

local function renderBackButton()
	local enabled = isLocallyActive() and not requestPending
	backView.hovered = backView.hovered and enabled
	backView.button.Interactable = enabled
	backView.button.Selectable = enabled

	tweenState(backView.button, {
		BackgroundColor3 = if backView.hovered
			then UI_CONFIG.BACK_HOVER_BACKGROUND_COLOR
			else backView.baseBackgroundColor,
	})
	if backView.stroke then
		tweenState(backView.stroke, {
			Color = if backView.hovered then UI_CONFIG.IDLE_HOVER_STROKE_COLOR else backView.baseStrokeColor :: Color3,
		})
	end
	if not enabled then
		tweenPressed(backView.scale, backView.baseScale, false)
	end
end

renderAll = function()
	local ready = selectedPartySize ~= nil
	statusLabel.Text = if ready then UI_CONFIG.READY_STATUS_TEXT else UI_CONFIG.AWAITING_STATUS_TEXT
	summaryLabel.Text = if ready then UI_CONFIG.READY_SUMMARY_TEXT else UI_CONFIG.AWAITING_SUMMARY_TEXT
	tweenState(statusLabel, {
		TextColor3 = if ready then UI_CONFIG.READY_STATUS_COLOR else statusAwaitingColor,
	})

	for _, view in sizeButtonViews do
		renderSizeButton(view)
	end
	renderConfirmButton()
	renderBackButton()
end

local function clearInteractionState()
	for _, view in sizeButtonViews do
		view.hovered = false
		tweenPressed(view.scale, view.baseScale, false)
	end
	confirmView.hovered = false
	backView.hovered = false
	tweenPressed(confirmView.scale, confirmView.baseScale, false)
	tweenPressed(backView.scale, backView.baseScale, false)
end

local function resetSelection()
	requestRevision += 1
	requestPending = false
	selectedPartySize = nil
	clearInteractionState()
end

local function updateSelectionPresentation()
	local active = LOCAL_PLAYER:GetAttribute(CONFIG.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true
	local changed = selectionActive ~= active
	selectionActive = active

	if changed or not active then
		resetSelection()
	end

	if not active then
		local selectedObject = GuiService.SelectedObject
		if selectedObject and selectedObject:IsDescendantOf(screenGui) then
			GuiService.SelectedObject = nil
		end
	end

	screenGui.Enabled = active
	renderAll()
end

local function sendRequest(action: number, partySize: number)
	if not isLocallyActive() or requestPending then
		return
	end

	requestPending = true
	requestRevision += 1
	local revision = requestRevision
	clearInteractionState()
	renderAll()

	Packets.PartyQueueRequest.send({
		action = action,
		partySize = partySize,
	})

	task.delay(UI_CONFIG.REQUEST_TIMEOUT_SECONDS, function()
		if requestRevision ~= revision or not requestPending or not isLocallyActive() then
			return
		end
		requestPending = false
		renderAll()
	end)
end

local function makeSizeButtonView(modal: GuiObject, partySize: number): SizeButtonView
	local name = string.format("%s%02d", UI_CONFIG.PARTY_SIZE_BUTTON_PREFIX, partySize)
	local button = expectGuiButton(modal, name)
	local scale, baseScale = getInteractionScale(button)
	local stroke = expectDirectStroke(button)
	return {
		partySize = partySize,
		button = button,
		stroke = stroke,
		scale = scale,
		baseScale = baseScale,
		baseBackgroundColor = button.BackgroundColor3,
		baseStrokeColor = stroke.Color,
		hovered = false,
	}
end

local function makeActionButtonView(button: GuiButton, labelName: string, borderRequired: boolean): ActionButtonView
	local scale, baseScale = getInteractionScale(button)
	local stroke = findBorderStroke(button)
	if borderRequired and stroke == nil then
		return fail(`{button:GetFullName()}.{UI_CONFIG.BORDER_OVERLAY_NAME} must contain a UIStroke`)
	end
	local label = expectTextLabel(button, labelName)
	return {
		button = button,
		label = label,
		stroke = stroke,
		scale = scale,
		baseScale = baseScale,
		baseBackgroundColor = button.BackgroundColor3,
		baseLabelColor = label.TextColor3,
		baseStrokeColor = if stroke then stroke.Color else nil,
		hovered = false,
	}
end

local function validateConfig()
	if
		CONFIG.MIN_PARTY_SIZE < 1
		or CONFIG.MAX_PARTY_SIZE < CONFIG.MIN_PARTY_SIZE
		or UI_CONFIG.TWEEN_SECONDS <= 0
		or UI_CONFIG.PRESS_IN_SECONDS <= 0
		or UI_CONFIG.PRESS_OUT_SECONDS <= 0
		or UI_CONFIG.PRESS_SCALE <= 0
		or UI_CONFIG.PRESS_SCALE >= 1
		or UI_CONFIG.REQUEST_TIMEOUT_SECONDS <= 0
		or UI_CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS <= 0
	then
		error("[PartyQueueController] Lobby queue UI configuration is invalid", 2)
	end
end

local function resolveUI(playerGui: PlayerGui)
	screenGui = expectScreenGui(playerGui, UI_CONFIG.SCREEN_GUI_NAME)
	PartyMenuPresentation.PrepareSelection(screenGui)
	screenGui.ResetOnSpawn = false

	local container = expectGuiObject(screenGui, UI_CONFIG.CONTAINER_NAME)
	local modal = expectGuiObject(container, UI_CONFIG.MODAL_NAME)
	statusLabel = expectTextLabel(modal, UI_CONFIG.STATUS_LABEL_NAME)
	summaryLabel = expectTextLabel(modal, UI_CONFIG.SUMMARY_LABEL_NAME)
	statusAwaitingColor = statusLabel.TextColor3

	for partySize = CONFIG.MIN_PARTY_SIZE, CONFIG.MAX_PARTY_SIZE do
		local view = makeSizeButtonView(modal, partySize)
		table.insert(sizeButtonViews, view)
	end

	confirmView =
		makeActionButtonView(expectGuiButton(modal, UI_CONFIG.CONFIRM_BUTTON_NAME), UI_CONFIG.CONFIRM_LABEL_NAME, true)
	backView =
		makeActionButtonView(expectGuiButton(modal, UI_CONFIG.BACK_BUTTON_NAME), UI_CONFIG.BACK_LABEL_NAME, false)
end

local function bindInteractions()
	for _, view in sizeButtonViews do
		bindInteractionFeedback(view.button, view.scale, view.baseScale, function()
			return isLocallyActive() and not requestPending
		end, function(hovered: boolean)
			view.hovered = hovered
			renderSizeButton(view)
		end)
		view.button.Activated:Connect(function()
			if not isLocallyActive() or requestPending then
				return
			end
			selectedPartySize = view.partySize
			renderAll()
		end)
	end

	bindInteractionFeedback(confirmView.button, confirmView.scale, confirmView.baseScale, function()
		return isLocallyActive() and selectedPartySize ~= nil and not requestPending
	end, function(hovered: boolean)
		confirmView.hovered = hovered
		renderConfirmButton()
	end)
	confirmView.button.Activated:Connect(function()
		local partySize = selectedPartySize
		if partySize == nil then
			return
		end
		sendRequest(PartyQueueAction.Confirm, partySize)
	end)

	bindInteractionFeedback(backView.button, backView.scale, backView.baseScale, function()
		return isLocallyActive() and not requestPending
	end, function(hovered: boolean)
		backView.hovered = hovered
		renderBackButton()
	end)
	backView.button.Activated:Connect(function()
		sendRequest(PartyQueueAction.Cancel, 0)
	end)
end

function PartyQueueController.Init()
	validateConfig()
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	if not playerGui:IsA("PlayerGui") then
		error("[PartyQueueController] LocalPlayer.PlayerGui must be a PlayerGui", 2)
	end

	resolveUI(playerGui)
	bindInteractions()
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.SELECTION_ACTIVE_ATTRIBUTE_NAME):Connect(updateSelectionPresentation)
	updateSelectionPresentation()
end

return PartyQueueController
