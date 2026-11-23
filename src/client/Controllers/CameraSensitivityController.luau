--!strict

-- Camera Sensitivity (QA hotfix 7): scales the touch camera turn of Roblox's default PlayerModule
-- by the player's saved setting. Scripts can't write UserGameSettings sensitivity, so this wraps
-- CameraModule.CameraInput.getRotation, which every default camera reads each frame. Mouse and
-- gamepad keep the default speed: the multiplier applies only while touch is the last input.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local FoundationConfig = require(ReplicatedStorage.Shared.Config.FoundationConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)

local SETTINGS = FoundationConfig.SETTINGS
local SETTING: PlayerSettingsClient.Name = HUDConfig.SETTINGS.KEYS.CAMERA_SENSITIVITY
local localPlayer = Players.LocalPlayer

local CameraSensitivityController = {}

local multiplier = 1
local touchActive = false
local wrapped = false

local function readMultiplier(): number
	local value = PlayerSettingsClient.Get(SETTING)
	if type(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.clamp(value, SETTINGS.MIN_CAMERA_SENSITIVITY, SETTINGS.MAX_CAMERA_SENSITIVITY)
	end
	return 1
end

local function initialTouch(): boolean
	local lastInput = UserInputService:GetLastInputType()
	if lastInput == Enum.UserInputType.Touch then
		return true
	end
	-- PreferredInput is newer than GetLastInputType; read it guarded so an engine without it
	-- still starts (as not touch until the first touch arrives).
	local ok, preferred = pcall(function(): any
		return (UserInputService :: any).PreferredInput
	end)
	return ok and preferred == Enum.PreferredInput.Touch
end

-- Replaces cameraInput.getRotation with a scaled copy. Returns whether the wrap took.
function CameraSensitivityController.Wrap(cameraInput: any): boolean
	if wrapped or type(cameraInput) ~= "table" then
		return wrapped
	end
	local original = cameraInput.getRotation
	if type(original) ~= "function" then
		return false
	end
	-- Called by the default camera every frame: no allocation beyond the scaled Vector2.
	local function scaledRotation(...: any): any
		local rotation = original(...)
		if touchActive and multiplier ~= 1 and typeof(rotation) == "Vector2" then
			return rotation * multiplier
		end
		return rotation
	end
	local ok = pcall(function(): ()
		cameraInput.getRotation = scaledRotation
	end)
	wrapped = ok and cameraInput.getRotation == scaledRotation
	return wrapped
end

local function findCameraInput(): ModuleScript?
	local current: Instance? = localPlayer:WaitForChild("PlayerScripts", SETTINGS.CAMERA_INPUT_WAIT_SECONDS)
	for _, name in SETTINGS.CAMERA_INPUT_PATH do
		if current == nil then
			return nil
		end
		current = current:WaitForChild(name, SETTINGS.CAMERA_INPUT_WAIT_SECONDS)
	end
	return if current and current:IsA("ModuleScript") then current else nil
end

function CameraSensitivityController.Init(): ()
	multiplier = readMultiplier()
	touchActive = initialTouch()
	PlayerSettingsClient.Changed:Connect(function(name: PlayerSettingsClient.Name): ()
		if name == SETTING then
			multiplier = readMultiplier()
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType): ()
		touchActive = inputType == Enum.UserInputType.Touch
	end)
end

function CameraSensitivityController.Start(): ()
	local module = findCameraInput()
	-- Same client VM as the PlayerModule, so require returns the table its cameras call into.
	local ok, cameraInput = pcall(function(): any
		return if module then (require :: any)(module) else nil
	end)
	if not (ok and CameraSensitivityController.Wrap(cameraInput)) then
		warn("[CameraSensitivityController] Couldn't wrap PlayerModule CameraInput; touch camera keeps Roblox's speed")
	end
end

return CameraSensitivityController
