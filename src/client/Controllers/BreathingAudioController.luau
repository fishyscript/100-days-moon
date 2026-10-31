--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VisorController = require(script.Parent.VisorController)

local BreathingAudioController = {
	Priority = 72,
}

local BREATHING_CONFIG = GameConfig.AUDIO.BREATHING
local localPlayer = Players.LocalPlayer

local breathingSound: Sound? = nil
local endedConnection: RBXScriptConnection? = nil
local cycleActive = false
local playbackRevision = 0
local visorFullyClosed = false
local visorRevision = 0
local outsidePlaybackAllowedAt = math.huge

local function validateConfig()
	if
		BREATHING_CONFIG.SOUND_NAME == ""
		or BREATHING_CONFIG.VOLUME < 0
		or BREATHING_CONFIG.EXIT_DELAY_SECONDS < 0
		or BREATHING_CONFIG.QUIET_INTERVAL_SECONDS <= 0
	then
		error("[BreathingAudioController] Breathing audio configuration is invalid", 2)
	end
end

local function shouldPlay(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute("IsInsideShield") ~= true
		and localPlayer:GetAttribute(GameConfig.RUN_INTRO.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
		and visorFullyClosed
end

local function disconnectEnded()
	if endedConnection then
		endedConnection:Disconnect()
		endedConnection = nil
	end
end

local playBreath: () -> ()

playBreath = function()
	local sound = breathingSound
	if not sound or not cycleActive or not shouldPlay() then
		return
	end

	disconnectEnded()
	playbackRevision += 1
	local revision = playbackRevision

	sound:Stop()
	sound.TimePosition = 0
	sound:Play()

	endedConnection = sound.Ended:Connect(function()
		disconnectEnded()
		if revision ~= playbackRevision or not cycleActive then
			return
		end

		task.delay(BREATHING_CONFIG.QUIET_INTERVAL_SECONDS, function()
			if revision == playbackRevision and cycleActive and shouldPlay() then
				playBreath()
			end
		end)
	end)
end

local function stopCycle()
	if not cycleActive then
		return
	end

	cycleActive = false
	playbackRevision += 1
	disconnectEnded()

	local sound = breathingSound
	if sound then
		sound:Stop()
		sound.TimePosition = 0
	end
end

local function updatePlayback()
	if shouldPlay() then
		if cycleActive then
			return
		end
		cycleActive = true

		local delaySeconds = math.max(0, outsidePlaybackAllowedAt - os.clock())
		if delaySeconds <= 0 then
			playBreath()
			return
		end

		playbackRevision += 1
		local revision = playbackRevision
		task.delay(delaySeconds, function()
			if revision == playbackRevision and cycleActive and shouldPlay() then
				playBreath()
			end
		end)
	else
		stopCycle()
	end
end

local function updateShieldState()
	if localPlayer:GetAttribute("IsInsideShield") == true then
		outsidePlaybackAllowedAt = math.huge
	else
		outsidePlaybackAllowedAt = os.clock() + BREATHING_CONFIG.EXIT_DELAY_SECONDS
	end
	updatePlayback()
end

local function updateVisorPresentation(closed: boolean, animate: boolean)
	visorRevision += 1
	local revision = visorRevision

	if not closed then
		visorFullyClosed = false
		updatePlayback()
		return
	end

	if not animate then
		visorFullyClosed = true
		updatePlayback()
		return
	end

	visorFullyClosed = false
	updatePlayback()
	task.delay(GameConfig.VISOR.CLOSE_DURATION_SECONDS, function()
		if revision == visorRevision and VisorController.IsLocalVisorClosed() then
			visorFullyClosed = true
			updatePlayback()
		end
	end)
end

function BreathingAudioController.Init()
	validateConfig()

	local instance = SoundService:FindFirstChild(BREATHING_CONFIG.SOUND_NAME)
	if not instance then
		warn(
			`[BreathingAudioController] SoundService.{BREATHING_CONFIG.SOUND_NAME} is missing; breathing audio is disabled`
		)
		return
	end
	if not instance:IsA("Sound") then
		error(`[BreathingAudioController] Expected {instance:GetFullName()} to be a Sound, got {instance.ClassName}`, 2)
	end

	breathingSound = instance
	instance.Looped = false
	instance.Volume = BREATHING_CONFIG.VOLUME
	instance:Stop()
	instance.TimePosition = 0
	visorFullyClosed = VisorController.IsLocalVisorClosed()
	outsidePlaybackAllowedAt = if localPlayer:GetAttribute("IsInsideShield") == true
		then math.huge
		else os.clock() + BREATHING_CONFIG.EXIT_DELAY_SECONDS

	Workspace:GetAttributeChangedSignal("RunState"):Connect(updatePlayback)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updatePlayback)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updatePlayback)
	localPlayer:GetAttributeChangedSignal(GameConfig.RUN_INTRO.LOCAL_ACTIVE_ATTRIBUTE_NAME):Connect(updatePlayback)
	localPlayer:GetAttributeChangedSignal("IsInsideShield"):Connect(updateShieldState)
	VisorController.OnLocalPresentationChanged(updateVisorPresentation)
	updatePlayback()
end

return BreathingAudioController
