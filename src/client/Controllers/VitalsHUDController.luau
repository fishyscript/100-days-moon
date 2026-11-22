--!strict

-- Vital alerts that sit beside the new HUD's bars (src/client/UI/HUD/HUDVitals.luau):
-- the looping low-oxygen warning sound, the once-per-run oxygen upgrade hint, the suit
-- cue for a dome refill starting, and the critical-oxygen notification.
-- The old radial dials, hunger banner and damage flash were deleted with the old HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)

local OXYGEN_UPGRADE_HINT_CONFIG = GameConfig.OXYGEN.UPGRADE_HINT
local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()
local STORAGE_ITEM_ATTRIBUTE_NAME = `HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`
local GENERAL_AUDIO_CONFIG = GameConfig.AUDIO.GENERAL
local OXYGEN_CUES = AmbienceConfig.OXYGEN
local AIR_ZONE_ATTRIBUTE_NAME = GameConfig.OXYGEN.AIR_ZONE_ATTRIBUTE_NAME

local localPlayer = Players.LocalPlayer

local VitalsHUDController = {
	Priority = 72,
}

local oxygenWarningSound: Sound? = nil
local oxygenHintRunId: string? = nil
local oxygenHintPreviousValue: number? = nil
local oxygenHintPreviousMaximum: number? = nil
local cuePreviousValue: number? = nil
local cuePreviousMaximum: number? = nil
local oxygenFalling = false
local lastRefillCueAt = -math.huge
local oxygenCritical = false
local criticalCueRevision = 0
local lowNoticeShown = false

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

local function oxygenCuesAllowed(): boolean
	return workspace:GetAttribute("RunState") == "Active"
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		and workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
end

-- Critical oxygen shows a notification rather than a sound (the human's call,
-- 2026-11-05); the looping low-oxygen warning already sounds at this point.
local function showCriticalNotice(): ()
	HUDNotificationSources.Publish(HUDNotificationSources.OxygenCritical())
end

local function scheduleCriticalCue(revision: number): ()
	task.delay(OXYGEN_CUES.CRITICAL_REPEAT_SECONDS, function(): ()
		if revision == criticalCueRevision then
			showCriticalNotice()
			scheduleCriticalCue(revision)
		end
	end)
end

local function setOxygenCritical(critical: boolean, playNow: boolean): ()
	if critical == oxygenCritical then
		return
	end
	oxygenCritical = critical
	criticalCueRevision += 1
	if critical then
		if playNow then
			showCriticalNotice()
		end
		scheduleCriticalCue(criticalCueRevision)
	end
end

-- Where the server refills oxygen: the dome or a finished beacon's air zone
-- (docs/specs/beacon-oxygen-zone.md).
local function isInRefillAir(): boolean
	return localPlayer:GetAttribute("IsInsideShield") == true
		or localPlayer:GetAttribute(AIR_ZONE_ATTRIBUTE_NAME) == true
end

-- Edge-triggered suit cues. Join, respawn, run changes and capacity changes only set a
-- baseline, so nothing plays on hydration.
local function updateOxygenCues(): ()
	local value = localPlayer:GetAttribute("Oxygen")
	local maximum = localPlayer:GetAttribute("MaxOxygen")
	if
		not oxygenCuesAllowed()
		or type(value) ~= "number"
		or value ~= value
		or value < 0
		or value == math.huge
		or type(maximum) ~= "number"
		or maximum ~= maximum
		or maximum <= 0
		or maximum == math.huge
	then
		cuePreviousValue = nil
		cuePreviousMaximum = nil
		oxygenFalling = false
		lowNoticeShown = false
		setOxygenCritical(false, false)
		return
	end

	local previousValue = cuePreviousValue
	local comparable = previousValue ~= nil and cuePreviousMaximum == maximum
	cuePreviousValue = value
	cuePreviousMaximum = maximum
	if previousValue ~= nil and comparable then
		if value < previousValue then
			oxygenFalling = true
		elseif value > previousValue then
			local now = os.clock()
			if
				oxygenFalling
				and isInRefillAir()
				and value - previousValue <= maximum * OXYGEN_CUES.REFILL_MAX_STEP_RATIO
				and previousValue / maximum <= OXYGEN_CUES.REFILL_MAX_START_RATIO
				and now - lastRefillCueAt >= OXYGEN_CUES.REFILL_MIN_INTERVAL_SECONDS
			then
				lastRefillCueAt = now
				task.delay(OXYGEN_CUES.REFILL_DELAY_SECONDS, function(): ()
					if isInRefillAir() and localPlayer:GetAttribute("IsAlive") == true then
						SoundCues.play(OXYGEN_CUES.REFILL_CUE)
					end
				end)
			end
			oxygenFalling = false
		end
	else
		oxygenFalling = false
	end

	local ratio = value / maximum
	-- "Oxygen Low" shows once per drain through the ratio. A snapshot already below it (join,
	-- respawn, cinematic end) only marks it shown; refilling past the hysteresis re-arms it.
	if lowNoticeShown then
		if ratio > OXYGEN_CUES.LOW_NOTICE_RATIO + OXYGEN_CUES.LOW_NOTICE_HYSTERESIS_RATIO then
			lowNoticeShown = false
		end
	elseif ratio < OXYGEN_CUES.LOW_NOTICE_RATIO then
		lowNoticeShown = true
		if previousValue ~= nil and comparable and previousValue / maximum >= OXYGEN_CUES.LOW_NOTICE_RATIO then
			HUDNotificationSources.Publish(HUDNotificationSources.OxygenLow())
		end
	end
	if oxygenCritical then
		if ratio > OXYGEN_CUES.CRITICAL_RATIO + OXYGEN_CUES.CRITICAL_HYSTERESIS_RATIO then
			setOxygenCritical(false, false)
		end
	elseif ratio < OXYGEN_CUES.CRITICAL_RATIO then
		-- Draining through the ratio plays at once; a snapshot already below only arms the repeat.
		local crossed = previousValue ~= nil and comparable and previousValue / maximum >= OXYGEN_CUES.CRITICAL_RATIO
		setOxygenCritical(true, crossed)
	end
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

	for _, attribute in { "Oxygen", "MaxOxygen", "RunParticipant", "IsAlive" } do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(updateOxygenCues)
	end
	for _, attribute in
		{ "RunState", GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME, GameConfig.RUN_OPENING.ATTRIBUTES.PHASE }
	do
		workspace:GetAttributeChangedSignal(attribute):Connect(updateOxygenCues)
	end
	updateOxygenCues()
end

return VitalsHUDController
