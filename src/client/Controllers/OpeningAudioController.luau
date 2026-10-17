--!strict

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local OpeningAudioController = {
	Priority = 4,
}

local OPENING = GameConfig.RUN_OPENING
local AUDIO = GameConfig.AUDIO.ONBOARDING_V2
local emergencyAlarm: Sound? = nil
local emergencyAlarmReady = false

local function resolveAssetId(assetId: string): string
	if assetId == "" or string.find(assetId, "rbxassetid://", 1, true) == 1 then
		return assetId
	end
	return `rbxassetid://{assetId}`
end

local function findAudioParent(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	if gameMap == nil then
		return nil
	end
	local presentation = gameMap:FindFirstChild(OPENING.PRESENTATION.ROOT_NAME)
	local anchor = if presentation ~= nil
		then presentation:FindFirstChild(OPENING.PRESENTATION.AUDIO_ANCHOR_NAME, true)
		else nil
	if anchor ~= nil and (anchor:IsA("Attachment") or anchor:IsA("BasePart")) then
		return anchor
	end
	local generatorMarker = gameMap:FindFirstChild("GeneratorMarker")
	return if generatorMarker ~= nil and generatorMarker:IsA("BasePart") then generatorMarker else nil
end

local function shouldPlayAlarm(): boolean
	local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
	return phase == OPENING.PHASES.BLACKOUT
		or phase == OPENING.PHASES.COLLECT_PICKAXES
		or phase == OPENING.PHASES.RESTORE_GENERATOR
end

local function updatePlayback()
	local sound = emergencyAlarm
	if sound == nil or not emergencyAlarmReady then
		return
	end
	if shouldPlayAlarm() then
		if not sound.Playing then
			sound:Play()
		end
	elseif sound.Playing then
		sound:Stop()
	end
end

function OpeningAudioController.Init()
	local definition = AUDIO.EMERGENCY_ALARM
	local assetId = resolveAssetId(definition.assetId)
	if assetId == "" then
		warn("[OpeningAudioController] Emergency alarm is disabled until its group-owned asset ID is configured")
		return
	end
	local audioParent = findAudioParent()
	if audioParent == nil then
		warn("[OpeningAudioController] Could not find OpeningPresentation.AudioAnchor or GeneratorMarker")
		return
	end

	local sound = Instance.new("Sound")
	sound.Name = AUDIO.EMERGENCY_ALARM_RUNTIME_SOUND_NAME
	sound.SoundId = assetId
	sound.Volume = definition.volume
	sound.Looped = definition.looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = AUDIO.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = AUDIO.ROLL_OFF_MAX_DISTANCE_STUDS
	sound.Parent = audioParent
	emergencyAlarm = sound

	Workspace:GetAttributeChangedSignal(OPENING.ATTRIBUTES.REVISION):Connect(updatePlayback)
	task.spawn(function()
		local loaded, message = pcall(function()
			ContentProvider:PreloadAsync({ sound })
		end)
		if not loaded then
			warn(`[OpeningAudioController] Emergency alarm preload failed: {message}`)
			return
		end
		emergencyAlarmReady = true
		updatePlayback()
	end)
end

return OpeningAudioController
