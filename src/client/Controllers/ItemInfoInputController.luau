--!strict

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local InteractionController = require(script.Parent.InteractionController)

local ItemInfoInputController = {
	Priority = 31,
}

function ItemInfoInputController.Init()
	local infoConfig = GameConfig.WORLD_ITEMS.INFO
	local infoInputHeld = false
	local keyboardInfoKeyWasDown = false

	local function matchesInfoInput(inputObject: InputObject): boolean
		return inputObject.KeyCode == infoConfig.KEY_CODE or inputObject.KeyCode == infoConfig.GAMEPAD_KEY_CODE
	end

	local function activateInfo(): boolean
		if UserInputService:GetFocusedTextBox() ~= nil or GuiService.MenuIsOpen then
			return false
		end
		if not infoInputHeld then
			infoInputHeld = true
			InteractionController.ToggleItemInfo()
		end
		return true
	end

	ContextActionService:BindActionAtPriority(
		infoConfig.ACTION_NAME,
		function(
			_actionName: string,
			inputState: Enum.UserInputState,
			_inputObject: InputObject
		): Enum.ContextActionResult
			if inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
				infoInputHeld = false
				return Enum.ContextActionResult.Sink
			end
			if inputState == Enum.UserInputState.Begin and activateInfo() then
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		infoConfig.ACTION_PRIORITY,
		infoConfig.KEY_CODE,
		infoConfig.GAMEPAD_KEY_CODE
	)

	-- Core input can mark the configured key as processed before normal gameplay listeners.
	-- This raw listener is deduplicated with the action binding above, still yields
	-- to focused text input, and leaves all unrelated controls untouched.
	UserInputService.InputBegan:Connect(function(inputObject: InputObject)
		if matchesInfoInput(inputObject) then
			activateInfo()
		end
	end)
	UserInputService.InputEnded:Connect(function(inputObject: InputObject)
		if matchesInfoInput(inputObject) then
			infoInputHeld = false
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		infoInputHeld = false
		keyboardInfoKeyWasDown = false
	end)

	-- This allocation-free physical-key edge check keeps the field-data action
	-- reliable even when an
	-- engine input path consumes the normal key event before our listeners.
	RunService.Heartbeat:Connect(function()
		local keyDown = UserInputService:IsKeyDown(infoConfig.KEY_CODE)
		if keyDown and not keyboardInfoKeyWasDown then
			activateInfo()
		elseif not keyDown and keyboardInfoKeyWasDown then
			infoInputHeld = false
		end
		keyboardInfoKeyWasDown = keyDown
	end)
end

return table.freeze(ItemInfoInputController)
