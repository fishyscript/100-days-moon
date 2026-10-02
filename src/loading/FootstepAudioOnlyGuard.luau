--!strict

-- The authored BZ1 package is retained for its surface audio and VFX modules.
-- This runs from ReplicatedFirst so a stale vendor bootstrap cannot claim sprint
-- input, movement animations, WalkSpeed, or mobile UI before Client starts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

type VendorSprintController = {
	Start: (() -> ())?,
	Stop: (() -> ())?,
}

local AUDIO_ONLY_ATTRIBUTE = "MoonFootstepAudioVfxOnly"
local GAME_CONFIG_NAME = "GameConfig"
local VENDOR_LANDING_ANIMATION_ID = "rbxassetid://80821749898684"
local LEGACY_SYSTEM_NAMES = {
	Bz1DynamicFootstepSystem = true,
	FootstepSystem = true,
}
local legacyBootstrapNames: { [string]: boolean } = {
	Bz1ClientBootstrap = true,
	Bz1DynamicFootstepClient = true,
	FootstepClient = true,
}

local localPlayer = Players.LocalPlayer
local observedSystemRoots: { [Instance]: RBXScriptConnection } = {}
local observedCharacters: { [Model]: RBXScriptConnection } = {}

local function restoreGameWalkSpeed(characterOverride: Model?)
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local configFolder = if shared ~= nil then shared:FindFirstChild("Config") else nil
	local gameConfigModule = if configFolder ~= nil then configFolder:FindFirstChild(GAME_CONFIG_NAME) else nil
	if gameConfigModule == nil or not gameConfigModule:IsA("ModuleScript") then
		return
	end

	local ok, result = pcall(require, gameConfigModule)
	if not ok or type(result) ~= "table" then
		return
	end

	local gameConfig = result :: any
	local sprintConfig = gameConfig.SPRINT
	if type(sprintConfig) ~= "table" then
		return
	end

	local character = characterOverride or localPlayer.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil then
		return
	end

	local expectedSpeed = if localPlayer:GetAttribute("IsSprinting") == true
		then sprintConfig.SPRINT_SPEED
		else sprintConfig.WALK_SPEED
	if type(expectedSpeed) == "number" and expectedSpeed > 0 then
		humanoid.WalkSpeed = expectedSpeed
	end
end

local function neutralizeSprintConfig(systemRoot: Instance)
	local sprintFolder = systemRoot:FindFirstChild("Sprint")
	local sprintConfigModule = if sprintFolder ~= nil then sprintFolder:FindFirstChild("SprintConfig") else nil
	if sprintConfigModule == nil or not sprintConfigModule:IsA("ModuleScript") then
		return
	end

	local ok, result = pcall(require, sprintConfigModule)
	if not ok or type(result) ~= "table" then
		return
	end

	local sprintConfig = result :: any
	sprintConfig.Enabled = false
	sprintConfig.EnableAnimations = false
	sprintConfig.OptimisticClientWalkSpeed = false

	if type(sprintConfig.DeviceControls) == "table" then
		for deviceName in sprintConfig.DeviceControls do
			sprintConfig.DeviceControls[deviceName] = false
		end
	end

	for _, deviceName in { "Desktop", "Console", "Mobile", "VR" } do
		local deviceConfig = sprintConfig[deviceName]
		if type(deviceConfig) == "table" then
			deviceConfig.Enabled = false
		end
	end
end

local function stopAndBlockSprintController(systemRoot: Instance)
	local sprintFolder = systemRoot:FindFirstChild("Sprint")
	local controllerModule = if sprintFolder ~= nil then sprintFolder:FindFirstChild("SprintController") else nil
	if controllerModule == nil or not controllerModule:IsA("ModuleScript") then
		return
	end

	local ok, result = pcall(require, controllerModule)
	if not ok or type(result) ~= "table" then
		return
	end

	local controller = result :: VendorSprintController
	local stop = controller.Stop
	if stop ~= nil then
		pcall(stop)
	end

	-- ModuleScript results are cached per client. A legacy bootstrap requiring
	-- this module later receives the same table and therefore cannot restart it.
	controller.Start = function() end
	restoreGameWalkSpeed(nil)
end

local function neutralizeSystemConfig(systemRoot: Instance)
	local configModule = systemRoot:FindFirstChild("Bz1SystemConfig")
	if configModule == nil or not configModule:IsA("ModuleScript") then
		return
	end

	local ok, result = pcall(require, configModule)
	if not ok or type(result) ~= "table" then
		return
	end

	local systemConfig = result :: any
	if type(systemConfig.Controllers) == "table" then
		systemConfig.Controllers.Sprint = false
	end

	local serverConfig = systemConfig.Server
	if type(serverConfig) == "table" and type(serverConfig.ClientScriptName) == "string" then
		legacyBootstrapNames[serverConfig.ClientScriptName] = true
	end
end

local function neutralizeSystemRoot(systemRoot: Instance)
	if not LEGACY_SYSTEM_NAMES[systemRoot.Name] then
		return
	end

	systemRoot:SetAttribute(AUDIO_ONLY_ATTRIBUTE, true)
	neutralizeSystemConfig(systemRoot)
	neutralizeSprintConfig(systemRoot)
	stopAndBlockSprintController(systemRoot)
end

local function observeSystemRoot(systemRoot: Instance)
	if observedSystemRoots[systemRoot] ~= nil then
		neutralizeSystemRoot(systemRoot)
		return
	end

	observedSystemRoots[systemRoot] = systemRoot.DescendantAdded:Connect(function()
		neutralizeSystemRoot(systemRoot)
	end)
	neutralizeSystemRoot(systemRoot)
end

local function isRepoAudioBootstrap(candidate: LocalScript): boolean
	local parent = candidate.Parent
	return candidate.Name == "FootstepClient" and parent ~= nil and parent.Name == "Client"
end

local function removeLegacyBootstrap(candidate: Instance)
	if not candidate:IsA("LocalScript") or isRepoAudioBootstrap(candidate) then
		return
	end
	if not legacyBootstrapNames[candidate.Name] and candidate:GetAttribute("BZ1StarterPlayerClient") ~= true then
		return
	end

	candidate.Disabled = true
	candidate:Destroy()
	for systemRoot in observedSystemRoots do
		neutralizeSystemRoot(systemRoot)
	end
end

local function observePlayerScripts(playerScripts: Instance)
	for _, descendant in playerScripts:GetDescendants() do
		removeLegacyBootstrap(descendant)
	end
	playerScripts.DescendantAdded:Connect(removeLegacyBootstrap)
end

local function removeVendorLandScript(candidate: Instance)
	local landScript: LocalScript? = nil
	if candidate:IsA("LocalScript") and candidate.Name == "LandScript" then
		landScript = candidate
	elseif candidate.Name == "Landing1" and candidate:IsA("Animation") then
		local parent = candidate.Parent
		if parent ~= nil and parent:IsA("LocalScript") and parent.Name == "LandScript" then
			landScript = parent
		end
	end

	if landScript == nil then
		return
	end
	local landingAnimation = landScript:FindFirstChild("Landing1")
	if landingAnimation == nil or not landingAnimation:IsA("Animation") then
		return
	end
	if landingAnimation.AnimationId ~= VENDOR_LANDING_ANIMATION_ID then
		return
	end

	landScript.Disabled = true
	landScript:Destroy()
end

local function forgetCharacter(character: Model)
	local connection = observedCharacters[character]
	if connection ~= nil then
		connection:Disconnect()
		observedCharacters[character] = nil
	end
end

local function observeCharacter(character: Model)
	if observedCharacters[character] ~= nil then
		return
	end
	for _, descendant in character:GetDescendants() do
		removeVendorLandScript(descendant)
	end
	observedCharacters[character] = character.DescendantAdded:Connect(removeVendorLandScript)
	character.Destroying:Connect(function()
		forgetCharacter(character)
	end)

	task.defer(function()
		for systemRoot in observedSystemRoots do
			neutralizeSystemRoot(systemRoot)
		end
		restoreGameWalkSpeed(character)
	end)
end

ReplicatedStorage.ChildAdded:Connect(function(child)
	if LEGACY_SYSTEM_NAMES[child.Name] then
		observeSystemRoot(child)
	end
end)
ReplicatedStorage.DescendantAdded:Connect(function(descendant)
	if descendant.Name == GAME_CONFIG_NAME and descendant:IsA("ModuleScript") then
		task.defer(restoreGameWalkSpeed)
	end
end)

for _, child in ReplicatedStorage:GetChildren() do
	if LEGACY_SYSTEM_NAMES[child.Name] then
		observeSystemRoot(child)
	end
end

local existingPlayerScripts = localPlayer:FindFirstChild("PlayerScripts")
if existingPlayerScripts ~= nil then
	observePlayerScripts(existingPlayerScripts)
end
localPlayer.ChildAdded:Connect(function(child)
	if child.Name == "PlayerScripts" then
		observePlayerScripts(child)
	end
end)

if localPlayer.Character ~= nil then
	observeCharacter(localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(observeCharacter)
localPlayer.CharacterRemoving:Connect(forgetCharacter)

return {}
