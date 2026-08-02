--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

local SPRINT_ACTION_NAME = "Sprint"

local localPlayer = Players.LocalPlayer
local Packets = Network.Packets

local SprintController = {
	Priority = 25,
}

local sprintButton: GuiButton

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

local function requestSprint(enabled: boolean)
	if enabled and not canSprint() then
		return
	end
	Packets.SprintRequest.send({
		enabled = enabled,
	})
end

local function updateButton()
	local aliveInRun = isAliveInRun()
	local craftingActive = isCraftingLocked()
	local available = aliveInRun and not craftingActive and getHunger() > 0
	sprintButton.Visible = UserInputService.TouchEnabled and aliveInRun and not craftingActive
	VisualSystem.SetSprintButtonState(sprintButton, available, available and isSprinting())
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

function SprintController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild("GameHUD")
	if not gameHUD:IsA("ScreenGui") then
		error("[SprintController] PlayerGui.GameHUD must be a ScreenGui")
	end

	local button = gameHUD:WaitForChild("SprintButton")
	if not button:IsA("GuiButton") then
		error("[SprintController] PlayerGui.GameHUD.SprintButton must be a GuiButton")
	end
	sprintButton = button
	sprintButton.Activated:Connect(function()
		requestSprint(not isSprinting())
	end)

	ContextActionService:BindAction(SPRINT_ACTION_NAME, handleSprintAction, false, Enum.KeyCode.LeftShift)
	localPlayer:GetAttributeChangedSignal("Hunger"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal("IsSprinting"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(updateButton)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(updateButton)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateButton)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateButton)
	UserInputService.WindowFocusReleased:Connect(function()
		requestSprint(false)
	end)
	updateButton()
end

return SprintController
