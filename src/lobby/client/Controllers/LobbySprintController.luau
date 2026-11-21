--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)

local SPRINT_ACTION_NAME = "LobbySprint"

local localPlayer = Players.LocalPlayer
local Packets = Network.Packets

local LobbySprintController = {
	Priority = 25,
}

local initialized = false
local sprintIntent = false
local jumpButton: GuiObject? = nil
local jumpConnections: { RBXScriptConnection } = {}

local function isMovementLocked(): boolean
	return localPlayer:GetAttribute(GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE) == true
		or localPlayer:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true
end

local function updateTouchButton()
	local button = ContextActionService:GetButton(SPRINT_ACTION_NAME)
	if button ~= nil then
		local minimumSize = GameConfig.MOBILE_ACTION_BUTTONS.MIN_TOUCH_SIZE_PIXELS
		button.Size = UDim2.fromOffset(minimumSize, minimumSize)
		button.Visible = UserInputService.TouchEnabled
			and not isMovementLocked()
			and jumpButton ~= nil
			and jumpButton.Visible
		if jumpButton and jumpButton.Parent then
			button.AnchorPoint = Vector2.zero
			local target = jumpButton.AbsolutePosition
				+ Vector2.new(
					-minimumSize - GameConfig.MOBILE_ACTION_BUTTONS.SPRINT_JUMP_GAP_PIXELS,
					(jumpButton.AbsoluteSize.Y - minimumSize) / 2
				)
			local delta = target - button.AbsolutePosition
			-- CAS and TouchGui have different parents/insets; align in absolute screen pixels.
			button.Position += UDim2.fromOffset(delta.X, delta.Y)
		end
	end
end

local function bindJumpButton()
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = if playerGui then playerGui:FindFirstChild("TouchGui") else nil
	local candidate = if touchGui then touchGui:FindFirstChild("JumpButton", true) else nil
	if candidate == jumpButton then
		updateTouchButton()
		return
	end
	for _, connection in jumpConnections do
		connection:Disconnect()
	end
	table.clear(jumpConnections)
	jumpButton = if candidate and candidate:IsA("GuiObject") then candidate else nil
	if jumpButton then
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Visible" } do
			table.insert(
				jumpConnections,
				jumpButton:GetPropertyChangedSignal(property):Connect(function()
					task.defer(updateTouchButton)
				end)
			)
		end
	end
	updateTouchButton()
end

local function requestSprint(enabled: boolean)
	if enabled and isMovementLocked() then
		return
	end
	if sprintIntent == enabled then
		return
	end
	sprintIntent = enabled
	Packets.SprintRequest.send({
		enabled = enabled,
	})
end

local function clearSprint()
	requestSprint(false)
	updateTouchButton()
end

local function handleSprintAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	inputObject: InputObject
): Enum.ContextActionResult
	if isMovementLocked() then
		clearSprint()
		return Enum.ContextActionResult.Sink
	end

	if inputState == Enum.UserInputState.Begin then
		if inputObject.UserInputType == Enum.UserInputType.Touch then
			requestSprint(not sprintIntent)
		else
			requestSprint(true)
		end
	elseif
		(inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel)
		and inputObject.UserInputType ~= Enum.UserInputType.Touch
	then
		requestSprint(false)
	end
	return Enum.ContextActionResult.Sink
end

function LobbySprintController.Init()
	if initialized then
		return
	end
	initialized = true
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	ContextActionService:BindAction(
		SPRINT_ACTION_NAME,
		handleSprintAction,
		true,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonL3
	)
	-- The game's approved sprint icon; the lobby's old one (114647397684207) read as having a third arm
	-- (QA I35, docs/qa/2026-10-17-qa-test.md; human, 2026-11-21).
	ContextActionService:SetImage(SPRINT_ACTION_NAME, HUDConfig.TOUCH_BUTTONS.ICONS.Sprint)
	ContextActionService:SetTitle(SPRINT_ACTION_NAME, "")
	playerGui.DescendantAdded:Connect(function(child)
		if child.Name == "JumpButton" or child.Name == "ContextActionButton" then
			task.defer(bindJumpButton)
		end
	end)
	playerGui.DescendantRemoving:Connect(function(child)
		if child == jumpButton then
			task.defer(bindJumpButton)
		end
	end)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		task.defer(bindJumpButton)
	end)
	localPlayer:GetAttributeChangedSignal(GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE):Connect(clearSprint)
	localPlayer:GetAttributeChangedSignal(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME):Connect(clearSprint)
	localPlayer.CharacterAdded:Connect(clearSprint)
	localPlayer.CharacterRemoving:Connect(clearSprint)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateTouchButton)
	UserInputService.WindowFocusReleased:Connect(clearSprint)
	bindJumpButton()
end

return LobbySprintController
