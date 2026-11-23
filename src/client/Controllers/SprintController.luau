--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local InteractionController = require(script.Parent.InteractionController)

local SPRINT_ACTION_NAME = "Sprint"

local localPlayer = Players.LocalPlayer
local Packets = Network.Packets

local SprintController = {
	Priority = 25,
}

local sprintButton: GuiButton
local updateButton: () -> ()

local function getHunger(): number
	local value = localPlayer:GetAttribute("Hunger")
	return if type(value) == "number" then value else 0
end

local function isAliveInRun(): boolean
	return workspace:GetAttribute("RunState") == "Active" and localPlayer:GetAttribute("IsAlive") == true
end

local function isCraftingLocked(): boolean
	return localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
end

local function canSprint(): boolean
	return isAliveInRun() and not isCraftingLocked() and getHunger() > 0
end

local function isSprinting(): boolean
	return localPlayer:GetAttribute("IsSprinting") == true
end

local function requestSprint(enabled: boolean): ()
	if enabled and not canSprint() then
		return
	end
	Packets.SprintRequest.send({
		enabled = enabled,
	})
end

updateButton = function(): ()
	local aliveInRun = isAliveInRun()
	local craftingActive = isCraftingLocked()
	local available = aliveInRun and not craftingActive and getHunger() > 0
	-- Drop Item uses the same "Above" slot while a carried item can be dropped on touch.
	VisualSystem.SetMobileActionVisible(
		sprintButton,
		UserInputService.TouchEnabled
			and aliveInRun
			and not craftingActive
			and not InteractionController.IsTouchDropShown()
	)
	local state = if not available then "NotReady" elseif isSprinting() then "On" else "Ready"
	VisualSystem.SetActionButtonState(sprintButton, available, available and isSprinting(), state)
end

local function handleSprintAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	_inputObject: InputObject
): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		requestSprint(true)
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		requestSprint(false)
	end
	return Enum.ContextActionResult.Sink
end

function SprintController.Init(): ()
	local resolvedPlayerGui = localPlayer:WaitForChild("PlayerGui")
	if not resolvedPlayerGui:IsA("PlayerGui") then
		error("[SprintController] LocalPlayer.PlayerGui must be a PlayerGui")
	end

	local resolvedGameHUD = resolvedPlayerGui:WaitForChild("GameHUD")
	if not resolvedGameHUD:IsA("ScreenGui") then
		error("[SprintController] PlayerGui.GameHUD must be a ScreenGui")
	end
	local gameHUD = resolvedGameHUD

	local previousButton = gameHUD:FindFirstChild("SprintButton")
	if previousButton then
		previousButton:Destroy()
	end
	sprintButton =
		VisualSystem.CreateMobileImageActionButton(gameHUD, "SprintButton", HUDConfig.TOUCH_BUTTONS.ICONS.Sprint)
	VisualSystem.SetActionButtonLabel(sprintButton, HUDConfig.TOUCH_BUTTONS.LABELS.SPRINT)
	VisualSystem.BindMobileActionToJump(sprintButton, "Thumb")
	sprintButton.Activated:Connect(function(): ()
		requestSprint(not isSprinting())
	end)
	InteractionController.OnTouchDropShownChanged(function(): ()
		updateButton()
	end)

	ContextActionService:BindAction(SPRINT_ACTION_NAME, handleSprintAction, false, Enum.KeyCode.LeftShift)
	localPlayer:GetAttributeChangedSignal("Hunger"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal("IsSprinting"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(updateButton)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateButton)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function(): ()
		updateButton()
	end)
	UserInputService.WindowFocusReleased:Connect(function(): ()
		requestSprint(false)
	end)
	updateButton()
end

return SprintController
