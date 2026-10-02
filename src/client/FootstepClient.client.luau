--!strict

--[[
	BZ1 Studios - Dynamic Footstep Client Bootstrap

	Repo-owned installation for StarterPlayerScripts.Client.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

type SystemConfig = {
	Debug: boolean,
	DisableDefaultRobloxCharacterSounds: boolean,
	Controllers: {
		FootstepAudio: boolean,
		MaterialAudio: boolean,
		FootstepVFX: boolean,
		Sprint: boolean,
	},
}

type Controller = {
	Start: (() -> ())?,
}

local player = Players.LocalPlayer
local systemRoot = ReplicatedStorage:WaitForChild("FootstepSystem")
local SystemConfig = require(systemRoot:WaitForChild("Bz1SystemConfig")) :: SystemConfig

-- ReplicatedFirst applies this policy before StarterPlayerScripts can run. Keep
-- the flag false here as a second line of defense if this script is tested alone.
local vendorSprintWasEnabled = SystemConfig.Controllers.Sprint
SystemConfig.Controllers.Sprint = false

if script:GetAttribute("BZ1Started") == true then
	return
end
script:SetAttribute("BZ1Started", true)

local function dprint(...: any)
	if SystemConfig.Debug then
		print("[BZ1 Client]", ...)
	end
end

local function disableDefaultRobloxCharacterSounds()
	if not SystemConfig.DisableDefaultRobloxCharacterSounds then
		return
	end

	local playerScripts = player:WaitForChild("PlayerScripts")

	local function disableIfDefaultSoundScript(instance: Instance)
		if instance.Name == "RbxCharacterSounds" and instance:IsA("LocalScript") then
			instance.Disabled = true
		end
	end

	for _, child in playerScripts:GetChildren() do
		disableIfDefaultSoundScript(child)
	end

	playerScripts.ChildAdded:Connect(disableIfDefaultSoundScript)
end

local function startController(enabled: boolean, moduleScript: ModuleScript)
	if not enabled then
		return
	end

	local ok, result = pcall(require, moduleScript)
	if not ok then
		warn("[BZ1 Client] Failed to require " .. moduleScript:GetFullName() .. ": " .. tostring(result))
		return
	end
	if type(result) ~= "table" then
		warn("[BZ1 Client] " .. moduleScript:GetFullName() .. " did not return a controller table")
		return
	end

	local controller = result :: Controller
	local start = controller.Start
	if start then
		local failure: any = nil
		local startOk = xpcall(start, function(message)
			failure = message
			return message
		end)
		if not startOk then
			warn("[BZ1 Client] Failed to start " .. moduleScript.Name .. ": " .. tostring(failure))
		else
			dprint("Started", moduleScript.Name)
		end
	end
end

disableDefaultRobloxCharacterSounds()

local audioFolder = systemRoot:WaitForChild("Audio")
local vfxFolder = systemRoot:WaitForChild("VFX")

startController(
	SystemConfig.Controllers.FootstepAudio,
	audioFolder:WaitForChild("FootstepAudioController") :: ModuleScript
)
startController(
	SystemConfig.Controllers.MaterialAudio,
	audioFolder:WaitForChild("MaterialAudioController") :: ModuleScript
)
startController(
	SystemConfig.Controllers.FootstepAudio,
	script.Parent:WaitForChild("Modules"):WaitForChild("LocalFootstepAudioMirror") :: ModuleScript
)
startController(SystemConfig.Controllers.FootstepVFX, vfxFolder:WaitForChild("FootstepVFXController") :: ModuleScript)

-- The game already owns sprint input and speed through its server-authoritative
-- SprintController/SprintSystem pair, so the vendor sprint controller stays off.
if vendorSprintWasEnabled then
	dprint("Skipped vendor SprintController because the game owns sprint")
end
