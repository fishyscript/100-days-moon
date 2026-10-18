--!strict

-- Vital alerts that sit beside the new HUD's bars (src/client/UI/HUD/HUDVitals.luau):
-- the looping low-oxygen warning sound and the once-per-run oxygen upgrade hint.
-- The old radial dials, hunger banner and damage flash were deleted with the old HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)

local OXYGEN_UPGRADE_HINT_CONFIG = GameConfig.OXYGEN.UPGRADE_HINT
local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()
local STORAGE_ITEM_ATTRIBUTE_NAME = `HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`
local GENERAL_AUDIO_CONFIG = GameConfig.AUDIO.GENERAL

local localPlayer = Players.LocalPlayer

local VitalsHUDController = {
	Priority = 72,
}

local oxygenWarningSound: Sound? = nil
local oxygenHintRunId: string? = nil
local oxygenHintPreviousValue: number? = nil
local oxygenHintPreviousMaximum: number? = nil

local function numberAttribute(name: string, fallback: number): number
	local value = localPlayer:GetAttribute(name)
	if typeof(value) == "number" and value == value then
		return value
	end
	return fallback
end

local function bindOxygenWarningSound(): ()
	local folder = SoundService:FindFirstChild(GENERAL_AUDIO_CONFIG.FOLDER_NAME)
	local instance = if folder then folder:FindFirstChild(GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME) else nil
	if instance == nil then
		warn(
			`[VitalsHUDController] SoundService.{GENERAL_AUDIO_CONFIG.FOLDER_NAME}.{GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME} is missing; low-oxygen audio is disabled`
		)
		return
	end
	if not instance:IsA("Sound") then
		error(`[VitalsHUDController] Expected {instance:GetFullName()} to be a Sound, got {instance.ClassName}`, 2)
	end

	oxygenWarningSound = instance
	instance.Looped = true
	instance:Stop()
	instance.TimePosition = 0
end

local function setOxygenWarningSoundPlaying(playing: boolean): ()
	local sound = oxygenWarningSound
	if sound == nil then
		return
	end
	if playing then
		if not sound.IsPlaying then
			sound.TimePosition = 0
			sound:Play()
		end
	elseif sound.IsPlaying or sound.TimePosition ~= 0 then
		sound:Stop()
		sound.TimePosition = 0
	end
end

local function updateOxygenUpgradeHint(): ()
	local activeRunId = localPlayer:GetAttribute("ActiveRunId")
	local runId = if type(activeRunId) == "string" and activeRunId ~= ""
		then activeRunId
		else if game.JobId ~= "" then game.JobId else "Studio"
	if oxygenHintRunId ~= runId then
		oxygenHintRunId = runId
		oxygenHintPreviousValue = nil
		oxygenHintPreviousMaximum = nil
	end

	local value = localPlayer:GetAttribute("Oxygen")
	local maximum = localPlayer:GetAttribute("MaxOxygen")
	if
		workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("RunParticipant") ~= true
		or localPlayer:GetAttribute("IsAlive") ~= true
		or localPlayer:GetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME) ~= 0
		or workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) == true
		or not RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		or type(value) ~= "number"
		or value ~= value
		or value < 0
		or value == math.huge
		or type(maximum) ~= "number"
		or maximum ~= maximum
		or maximum <= 0
		or maximum == math.huge
	then
		oxygenHintPreviousValue = nil
		oxygenHintPreviousMaximum = nil
		return
	end

	local previousValue = oxygenHintPreviousValue
	local previousMaximum = oxygenHintPreviousMaximum
	oxygenHintPreviousValue = value
	oxygenHintPreviousMaximum = maximum
	-- Initial/restore snapshots and capacity changes are not oxygen threshold crossings.
	if
		previousValue == nil
		or previousMaximum ~= maximum
		or value >= previousValue
		or previousValue / maximum < GameConfig.OXYGEN.LOW_WARNING_RATIO
		or value / maximum >= GameConfig.OXYGEN.LOW_WARNING_RATIO
		or localPlayer:GetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.SHOWN_RUN_ATTRIBUTE_NAME) == runId
	then
		return
	end

	local storageItem = localPlayer:GetAttribute(STORAGE_ITEM_ATTRIBUTE_NAME)
	local ownsBracelet = type(storageItem) == "string" and UpgradeCatalog.IsStorageItem(storageItem)
	HUDNotificationSources.Publish(HUDNotificationSources.OxygenHint(ownsBracelet))
	local revision = localPlayer:GetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME)
	local currentRevision = if type(revision) == "number"
			and revision == revision
			and math.abs(revision) < math.huge
		then revision
		else 0
	localPlayer:SetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.SHOWN_RUN_ATTRIBUTE_NAME, runId)
	localPlayer:SetAttribute(
		OXYGEN_UPGRADE_HINT_CONFIG.TEXT_ATTRIBUTE_NAME,
		if ownsBracelet then OXYGEN_UPGRADE_HINT_CONFIG.UPGRADE_TEXT else OXYGEN_UPGRADE_HINT_CONFIG.BRACELET_FIRST_TEXT
	)
	localPlayer:SetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME, currentRevision + 1)
end

local function updateOxygen(): ()
	updateOxygenUpgradeHint()
	local maximum = math.max(numberAttribute("MaxOxygen", GameConfig.OXYGEN.MAX), 1)
	local value = math.clamp(numberAttribute("Oxygen", maximum), 0, maximum)
	local shouldWarn = workspace:GetAttribute("RunState") == "Active"
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		and workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and value / maximum <= GameConfig.OXYGEN.LOW_WARNING_RATIO
	setOxygenWarningSoundPlaying(shouldWarn)
end

function VitalsHUDController.Init(): ()
	if GENERAL_AUDIO_CONFIG.FOLDER_NAME == "" or GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME == "" then
		error("[VitalsHUDController] Low-oxygen warning configuration is invalid")
	end
	bindOxygenWarningSound()

	for _, attribute in
		{ "Oxygen", "MaxOxygen", "RunParticipant", "IsAlive", "ActiveRunId", OXYGEN_TIER_ATTRIBUTE_NAME }
	do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(updateOxygen)
	end
	for _, attribute in
		{ "RunState", GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME, GameConfig.RUN_OPENING.ATTRIBUTES.PHASE }
	do
		workspace:GetAttributeChangedSignal(attribute):Connect(updateOxygen)
	end
	updateOxygen()
end

return VitalsHUDController
