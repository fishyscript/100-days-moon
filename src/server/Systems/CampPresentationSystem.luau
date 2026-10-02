--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CampPresentationRules = require(ReplicatedStorage.Shared.Modules.CampPresentationRules)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type CampState = CampPresentationRules.State
type ToggleableEffect = ParticleEmitter | Beam | Trail | Light

type PartState = {
	part: BasePart,
	transparency: number,
	canCollide: boolean,
	canQuery: boolean,
	canTouch: boolean,
}

type EffectState = {
	effect: ToggleableEffect,
	enabled: boolean,
}

type SoundState = {
	sound: Sound,
	shouldPlay: boolean,
}

type LightState = {
	light: Light,
	brightness: number,
}

type GroupState = {
	root: Folder,
	parts: { PartState },
	effects: { EffectState },
	sounds: { SoundState },
	active: boolean?,
}

local CampPresentationSystem = {
	Priority = 52,
}

local CONFIG = GameConfig.ONBOARDING_CAMP
local AUDIO = GameConfig.AUDIO.ONBOARDING_V2
local RAID_ATTRIBUTES = GameConfig.RAIDS.ATTRIBUTES
local RAID_STATES = GameConfig.RAIDS.STATES
local WEAPON_DEFINITIONS: { [string]: any } = GameConfig.GROUND_TOOLS :: any

local campRoot: Model? = nil
local emergencyGroup: GroupState? = nil
local poweredGroup: GroupState? = nil
local armedGroup: GroupState? = nil
local clearGroup: GroupState? = nil
local blastDoor: BasePart? = nil
local blastDoorClosedCFrame = CFrame.identity
local blastDoorOpen: boolean? = nil
local blastDoorTween: Tween? = nil
local emergencyAlarmSound: Sound? = nil
local shieldHumSound: Sound? = nil
local shieldStartupSound: Sound? = nil
local emergencyLights: { LightState } = {}
local emergencyFlickerIndex = 0
local currentCampState: CampState? = nil
local weaponSecured = false
local firstRaidCleared = false
local observedGeneratorLevel = 0
local shieldWasActive = false
local playerConnections: { [Player]: { RBXScriptConnection } } = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[CampPresentationSystem] Missing required instance {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = expectChild(parent, name)
	if not child:IsA("Folder") then
		error(`[CampPresentationSystem] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function expectBasePart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[CampPresentationSystem] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 3)
	end
	return child
end

local function expectDescendantSound(parent: Instance, name: string): Sound
	local child = parent:FindFirstChild(name, true)
	if child == nil or not child:IsA("Sound") then
		error(`[CampPresentationSystem] Expected a Sound named {name} under {parent:GetFullName()}`, 3)
	end
	return child
end

local function resolveAssetId(assetId: string): string
	if assetId == "" or string.find(assetId, "rbxassetid://", 1, true) == 1 then
		return assetId
	end
	return `rbxassetid://{assetId}`
end

local function configureOwnedSound(sound: Sound, definition: any)
	-- Blank production slots are intentionally silent. Do not let a template's
	-- authoring-preview sound escape into the published experience.
	sound.SoundId = resolveAssetId(definition.assetId)
	sound.Volume = definition.volume
	sound.Looped = definition.looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = AUDIO.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = AUDIO.ROLL_OFF_MAX_DISTANCE_STUDS
end

local function resolveShieldStartupSound(): Sound?
	local definition = GameConfig.AUDIO.SHIELD
	local folder = SoundService:FindFirstChild(definition.FOLDER_NAME)
	local candidate = if folder then folder:FindFirstChild(definition.STARTUP_SOUND_NAME) else nil
	return if candidate and candidate:IsA("Sound") then candidate else nil
end

local function playShieldStartupSound()
	local sound = shieldStartupSound
	if sound == nil or sound.Parent == nil then
		shieldStartupSound = resolveShieldStartupSound()
		sound = shieldStartupSound
	end
	if sound ~= nil then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function reconcileShieldStartupAudio()
	local generatorLevel = ShieldGenerator.GetLevel()
	local shieldIsActive = ShieldGenerator.IsActive()
	if
		CampPresentationRules.ShouldPlayGeneratorStartupSound(
			observedGeneratorLevel,
			generatorLevel,
			shieldWasActive,
			shieldIsActive
		)
	then
		playShieldStartupSound()
	end
	observedGeneratorLevel = generatorLevel
	shieldWasActive = shieldIsActive
end

local function setEffectEnabled(effect: ToggleableEffect, enabled: boolean)
	if effect:IsA("ParticleEmitter") then
		effect.Enabled = enabled
		if not enabled then
			effect:Clear()
		end
	elseif effect:IsA("Beam") then
		effect.Enabled = enabled
	elseif effect:IsA("Trail") then
		effect.Enabled = enabled
	elseif effect:IsA("Light") then
		effect.Enabled = enabled
	end
end

local function captureGroup(root: Folder): GroupState
	local parts: { PartState } = {}
	local effects: { EffectState } = {}
	local sounds: { SoundState } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, {
				part = descendant,
				transparency = descendant.Transparency,
				canCollide = descendant.CanCollide,
				canQuery = descendant.CanQuery,
				canTouch = descendant.CanTouch,
			})
		elseif
			descendant:IsA("ParticleEmitter")
			or descendant:IsA("Beam")
			or descendant:IsA("Trail")
			or descendant:IsA("Light")
		then
			table.insert(effects, {
				effect = descendant,
				enabled = descendant.Enabled,
			})
		elseif descendant:IsA("Sound") then
			table.insert(sounds, {
				sound = descendant,
				shouldPlay = descendant.IsPlaying or descendant.Looped,
			})
		end
	end
	return {
		root = root,
		parts = parts,
		effects = effects,
		sounds = sounds,
		active = nil,
	}
end

local function setGroupActive(group: GroupState?, active: boolean)
	if group == nil or group.active == active then
		return
	end
	group.active = active
	for _, state in group.parts do
		local part = state.part
		if part:IsDescendantOf(group.root) then
			part.Transparency = if active then state.transparency else 1
			part.CanCollide = active and state.canCollide
			part.CanQuery = active and state.canQuery
			part.CanTouch = active and state.canTouch
		end
	end
	for _, state in group.effects do
		if state.effect:IsDescendantOf(group.root) then
			setEffectEnabled(state.effect, active and state.enabled)
		end
	end
	for _, state in group.sounds do
		local sound = state.sound
		if sound:IsDescendantOf(group.root) then
			if active and state.shouldPlay then
				if not sound.IsPlaying then
					sound:Play()
				end
			elseif sound.IsPlaying then
				sound:Stop()
			end
		end
	end
end

local function setSoundPlaying(sound: Sound?, shouldPlay: boolean)
	if sound == nil then
		return
	end
	if shouldPlay then
		if not sound.IsPlaying then
			sound:Play()
		end
	elseif sound.IsPlaying then
		sound:Stop()
	end
end

local function setEmergencyBrightness(multiplier: number)
	for _, state in emergencyLights do
		local light = state.light
		if light.Parent ~= nil then
			light.Brightness = state.brightness * multiplier
		end
	end
end

local function advanceEmergencyFlicker()
	local pattern = CONFIG.EMERGENCY_FLICKER.BRIGHTNESS_PATTERN
	emergencyFlickerIndex = (emergencyFlickerIndex % #pattern) + 1
	setEmergencyBrightness(pattern[emergencyFlickerIndex])
end

local function setBlastDoorOpen(shouldOpen: boolean)
	local door = blastDoor
	if door == nil or blastDoorOpen == shouldOpen then
		return
	end
	local target = if shouldOpen
		then blastDoorClosedCFrame * CFrame.new(CONFIG.BLAST_DOOR.OPEN_LOCAL_OFFSET)
		else blastDoorClosedCFrame
	door:SetAttribute(CONFIG.BLAST_DOOR.OPEN_ATTRIBUTE_NAME, shouldOpen)
	if blastDoorOpen == nil then
		door.CFrame = target
	else
		local activeTween = blastDoorTween
		if activeTween ~= nil then
			activeTween:Cancel()
		end
		local tween = TweenService:Create(
			door,
			TweenInfo.new(
				CONFIG.BLAST_DOOR.TWEEN_SECONDS,
				CONFIG.BLAST_DOOR.EASING_STYLE,
				CONFIG.BLAST_DOOR.EASING_DIRECTION
			),
			{ CFrame = target }
		)
		blastDoorTween = tween
		tween:Play()
	end
	blastDoorOpen = shouldOpen
end

local function applyCampState(state: CampState)
	local root = campRoot
	if root == nil then
		return
	end
	local groups = CampPresentationRules.GetActiveGroups(state)
	setGroupActive(emergencyGroup, groups.emergency)
	setGroupActive(poweredGroup, groups.powered)
	setGroupActive(armedGroup, groups.armed)
	setGroupActive(clearGroup, groups.clear)
	setSoundPlaying(emergencyAlarmSound, CampPresentationRules.ShouldPlayEmergencyAlarm(state))
	setSoundPlaying(shieldHumSound, CampPresentationRules.ShouldPlayShieldHum(state))
	if CampPresentationRules.ShouldFlickerEmergencyLights(state) then
		emergencyFlickerIndex = 0
		advanceEmergencyFlicker()
	else
		setEmergencyBrightness(1)
	end
	setBlastDoorOpen(CampPresentationRules.ShouldOpenBlastDoor(state))
	root:SetAttribute(CONFIG.STATE_ATTRIBUTE_NAME, state)
	currentCampState = state
end

local function refreshPresentation()
	local state = CampPresentationRules.ResolveState({
		shieldActive = ShieldGenerator.IsActive(),
		generatorLevel = ShieldGenerator.GetLevel(),
		weaponSecured = weaponSecured,
		firstRaidCleared = firstRaidCleared,
	})
	if state ~= currentCampState then
		applyCampState(state)
	end
end

local function playerHasWeapon(player: Player): boolean
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		local itemType = player:GetAttribute(`HotbarSlot{slot}ItemType`)
		local definition = if type(itemType) == "string" then WEAPON_DEFINITIONS[itemType] else nil
		if definition ~= nil and definition.isWeapon == true then
			return true
		end
	end
	return false
end

local function latchWeaponIfPresent(player: Player)
	if not weaponSecured and playerHasWeapon(player) then
		weaponSecured = true
		refreshPresentation()
	end
end

local function bindPlayer(player: Player)
	if playerConnections[player] ~= nil then
		return
	end
	local connections: { RBXScriptConnection } = {}
	playerConnections[player] = connections
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		table.insert(
			connections,
			player:GetAttributeChangedSignal(`HotbarSlot{slot}ItemType`):Connect(function()
				latchWeaponIfPresent(player)
			end)
		)
	end
	latchWeaponIfPresent(player)
end

local function unbindPlayer(player: Player)
	local connections = playerConnections[player]
	if connections == nil then
		return
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	playerConnections[player] = nil
end

local function scanPlayersForWeapon()
	for _, player in Players:GetPlayers() do
		latchWeaponIfPresent(player)
	end
end

local function latchFirstRaidClear()
	if
		not firstRaidCleared
		and Workspace:GetAttribute(RAID_ATTRIBUTES.STATE) == RAID_STATES.CLEARED
		and Workspace:GetAttribute(RAID_ATTRIBUTES.NUMBER) == 1
	then
		firstRaidCleared = true
		refreshPresentation()
	end
end

local function validateConfig()
	for name, value in
		{
			ROOT_NAME = CONFIG.ROOT_NAME,
			STATE_ATTRIBUTE_NAME = CONFIG.STATE_ATTRIBUTE_NAME,
			STORY_PROPS_FOLDER_NAME = CONFIG.STORY_PROPS_FOLDER_NAME,
			EMERGENCY_EFFECTS_FOLDER_NAME = CONFIG.EMERGENCY_EFFECTS_FOLDER_NAME,
			POWERED_EFFECTS_FOLDER_NAME = CONFIG.POWERED_EFFECTS_FOLDER_NAME,
			ARMED_EFFECTS_FOLDER_NAME = CONFIG.ARMED_EFFECTS_FOLDER_NAME,
			CLEAR_EFFECTS_FOLDER_NAME = CONFIG.CLEAR_EFFECTS_FOLDER_NAME,
			BLAST_DOOR_NAME = CONFIG.BLAST_DOOR_NAME,
			RADIO_ANCHOR_NAME = CONFIG.RADIO_ANCHOR_NAME,
			SHIELD_FOCUS_NAME = CONFIG.SHIELD_FOCUS_NAME,
			EMERGENCY_ALARM_SOUND_NAME = CONFIG.EMERGENCY_ALARM_SOUND_NAME,
			GENERATOR_STARTUP_SOUND_NAME = CONFIG.GENERATOR_STARTUP_SOUND_NAME,
			SHIELD_HUM_SOUND_NAME = CONFIG.SHIELD_HUM_SOUND_NAME,
			OPEN_ATTRIBUTE_NAME = CONFIG.BLAST_DOOR.OPEN_ATTRIBUTE_NAME,
		}
	do
		if type(value) ~= "string" or value == "" then
			error(`[CampPresentationSystem] GameConfig.ONBOARDING_CAMP.{name} must be a non-empty string`, 2)
		end
	end
	if
		type(CONFIG.BLAST_DOOR) ~= "table"
		or typeof(CONFIG.BLAST_DOOR.OPEN_LOCAL_OFFSET) ~= "Vector3"
		or not isFinite(CONFIG.BLAST_DOOR.OPEN_LOCAL_OFFSET.X)
		or not isFinite(CONFIG.BLAST_DOOR.OPEN_LOCAL_OFFSET.Y)
		or not isFinite(CONFIG.BLAST_DOOR.OPEN_LOCAL_OFFSET.Z)
		or not isFinite(CONFIG.BLAST_DOOR.TWEEN_SECONDS)
		or CONFIG.BLAST_DOOR.TWEEN_SECONDS <= 0
		or typeof(CONFIG.BLAST_DOOR.EASING_STYLE) ~= "EnumItem"
		or typeof(CONFIG.BLAST_DOOR.EASING_DIRECTION) ~= "EnumItem"
	then
		error("[CampPresentationSystem] Blast-door presentation configuration is invalid", 2)
	end
	local flicker = CONFIG.EMERGENCY_FLICKER
	if type(flicker) ~= "table" or not isFinite(flicker.INTERVAL_SECONDS) or flicker.INTERVAL_SECONDS <= 0 then
		error("[CampPresentationSystem] Emergency flicker interval must be positive and finite", 2)
	end
	local pattern = flicker.BRIGHTNESS_PATTERN
	if type(pattern) ~= "table" or #pattern == 0 then
		error("[CampPresentationSystem] Emergency flicker pattern must not be empty", 2)
	end
	for index, multiplier in pattern do
		if type(multiplier) ~= "number" or not isFinite(multiplier) or multiplier <= 0 or multiplier > 1 then
			error(`[CampPresentationSystem] Emergency flicker multiplier {index} must be within (0, 1]`, 2)
		end
	end
end

local function configureAuthoredCamp(gameMap: Instance)
	local authoredRoot = gameMap:FindFirstChild(CONFIG.ROOT_NAME)
	if authoredRoot == nil then
		return
	end
	if not authoredRoot:IsA("Model") then
		error(
			`[CampPresentationSystem] Expected {authoredRoot:GetFullName()} to be a Model, got {authoredRoot.ClassName}`,
			2
		)
	end
	for _, descendant in authoredRoot:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			error(`[CampPresentationSystem] OnboardingSet must be script-free: {descendant:GetFullName()}`, 2)
		elseif descendant:IsA("BasePart") and not descendant.Anchored then
			error(`[CampPresentationSystem] OnboardingSet parts must be anchored: {descendant:GetFullName()}`, 2)
		end
	end

	expectFolder(authoredRoot, CONFIG.STORY_PROPS_FOLDER_NAME)
	local emergencyRoot = expectFolder(authoredRoot, CONFIG.EMERGENCY_EFFECTS_FOLDER_NAME)
	local poweredRoot = expectFolder(authoredRoot, CONFIG.POWERED_EFFECTS_FOLDER_NAME)
	emergencyAlarmSound = expectDescendantSound(emergencyRoot, CONFIG.EMERGENCY_ALARM_SOUND_NAME)
	shieldHumSound = expectDescendantSound(poweredRoot, CONFIG.SHIELD_HUM_SOUND_NAME)
	configureOwnedSound(emergencyAlarmSound :: Sound, AUDIO.EMERGENCY_ALARM)
	configureOwnedSound(shieldHumSound :: Sound, AUDIO.SHIELD_HUM)
	table.clear(emergencyLights)
	for _, descendant in emergencyRoot:GetDescendants() do
		if descendant:IsA("Light") then
			table.insert(emergencyLights, {
				light = descendant,
				brightness = descendant.Brightness,
			})
		end
	end
	emergencyGroup = captureGroup(emergencyRoot)
	poweredGroup = captureGroup(poweredRoot)
	armedGroup = captureGroup(expectFolder(authoredRoot, CONFIG.ARMED_EFFECTS_FOLDER_NAME))
	clearGroup = captureGroup(expectFolder(authoredRoot, CONFIG.CLEAR_EFFECTS_FOLDER_NAME))
	blastDoor = expectBasePart(authoredRoot, CONFIG.BLAST_DOOR_NAME)
	expectBasePart(authoredRoot, CONFIG.RADIO_ANCHOR_NAME)
	expectBasePart(authoredRoot, CONFIG.SHIELD_FOCUS_NAME)
	blastDoorClosedCFrame = (blastDoor :: BasePart).CFrame
	campRoot = authoredRoot
end

function CampPresentationSystem.Init()
	validateConfig()
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	if gameMap == nil then
		error("[CampPresentationSystem] Missing Workspace.GameMap", 2)
	end
	shieldStartupSound = resolveShieldStartupSound()
	observedGeneratorLevel = ShieldGenerator.GetLevel()
	shieldWasActive = ShieldGenerator.IsActive()
	ShieldGenerator.OnPowerChanged(function(_isActive, _hasEverActivated)
		reconcileShieldStartupAudio()
		if campRoot ~= nil then
			refreshPresentation()
		end
	end)
	ShieldGenerator.OnLevelChanged(function(_level)
		reconcileShieldStartupAudio()
		if campRoot ~= nil then
			refreshPresentation()
		end
	end)
	configureAuthoredCamp(gameMap)
	if campRoot == nil then
		return
	end
	Workspace:GetAttributeChangedSignal(RAID_ATTRIBUTES.STATE):Connect(latchFirstRaidClear)
	Workspace:GetAttributeChangedSignal(RAID_ATTRIBUTES.NUMBER):Connect(latchFirstRaidClear)
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(unbindPlayer)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			weaponSecured = false
			firstRaidCleared = false
			scanPlayersForWeapon()
			latchFirstRaidClear()
			refreshPresentation()
		end
	end)

	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
	if RunState.IsActive() then
		scanPlayersForWeapon()
		latchFirstRaidClear()
	end
	refreshPresentation()
end

function CampPresentationSystem.Start()
	if campRoot == nil then
		return
	end
	while true do
		task.wait(CONFIG.EMERGENCY_FLICKER.INTERVAL_SECONDS)
		local state = currentCampState
		if state ~= nil and CampPresentationRules.ShouldFlickerEmergencyLights(state) then
			advanceEmergencyFlicker()
		end
	end
end

return CampPresentationSystem
