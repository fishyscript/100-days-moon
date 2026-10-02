--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GeneratorLink = require(ReplicatedStorage.Shared.Modules.GeneratorLink)
local SurfacePostProcessing = require(script.Parent.Parent.Effects.SurfacePostProcessing)
local VisorController = require(script.Parent.VisorController)

local HelmetPostProcessingController = {
	Priority = 72,
}

local POST_PROCESSING = GameConfig.VISOR.POST_PROCESSING
local VISOR_HUD = GameConfig.VISOR.HUD
local WORLD_LIGHTING = GameConfig.WORLD_LIGHTING
local localPlayer = Players.LocalPlayer

local RENDER_STEP_NAME = "HelmetPostProcessing"

local generatorMarker: BasePart? = nil

local elapsedTime = 0
local visualAccumulator = 0
local linkSampleAccumulator = POST_PROCESSING.LINK_SAMPLE_INTERVAL_SECONDS
local targetSeverity = 0
local targetHardSeverity = 0
local currentSeverity = 0
local currentHardSeverity = 0
local currentActivation = 0
local raidInterferenceStrength = 0
local raidInterferenceUntil = -math.huge
local currentRaidInterference = 0
local cinematicSuspended = false

local function validateConfig()
	if
		POST_PROCESSING.VISUAL_UPDATE_HZ <= 0
		or POST_PROCESSING.MAX_VISUAL_DELTA_SECONDS <= 0
		or POST_PROCESSING.LINK_SAMPLE_INTERVAL_SECONDS <= 0
		or POST_PROCESSING.ACTIVATION_RESPONSE <= 0
		or POST_PROCESSING.SIGNAL_RESPONSE <= 0
		or POST_PROCESSING.SEVERITY_EXPONENT <= 0
		or POST_PROCESSING.LOW_NOISE_FREQUENCY <= 0
		or POST_PROCESSING.HIGH_NOISE_FREQUENCY <= 0
		or POST_PROCESSING.GLITCH_NOISE_FREQUENCY <= 0
		or POST_PROCESSING.GLITCH_PULSE_THRESHOLD < 0
		or POST_PROCESSING.GLITCH_PULSE_THRESHOLD >= 1
		or POST_PROCESSING.TOUCH_INTENSITY_MULTIPLIER <= 0
		or POST_PROCESSING.TOUCH_INTENSITY_MULTIPLIER > 1
		or POST_PROCESSING.DISABLE_EPSILON <= 0
		or POST_PROCESSING.DISABLE_EPSILON >= 1
		or VISOR_HUD.SIGNAL_GREEN_THRESHOLD <= 0
		or VISOR_HUD.SIGNAL_ORANGE_THRESHOLD <= 0
	then
		error("[HelmetPostProcessingController] Post-processing configuration is invalid", 2)
	end
end

local function clampNoise(value: number): number
	return math.clamp(value, -1, 1)
end

local function smoothNumber(current: number, target: number, response: number, deltaTime: number): number
	return current + (target - current) * (1 - math.exp(-response * deltaTime))
end

local function findGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function isWorldPostProcessingSuppressed(): boolean
	if not RunService:IsStudio() and not WORLD_LIGHTING.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO then
		return false
	end
	local gameMap = Workspace:FindFirstChild(WORLD_LIGHTING.GAME_MAP_NAME)
	if gameMap == nil or gameMap:GetAttribute(WORLD_LIGHTING.ATTRIBUTES.DIAGNOSTICS_ENABLED) ~= true then
		return false
	end
	local mode = gameMap:GetAttribute(WORLD_LIGHTING.ATTRIBUTES.DIAGNOSTIC_MODE)
	return mode == WORLD_LIGHTING.MODES.NEUTRAL_TERRAIN or mode == WORLD_LIGHTING.MODES.NO_POST_PROCESSING
end

local function getLinkQuality(): number?
	local marker = generatorMarker
	if not marker or not marker.Parent then
		marker = findGeneratorMarker()
		generatorMarker = marker
	end
	if not marker then
		return nil
	end
	local isActive = marker:GetAttribute("IsActive")
	if isActive == false then
		return 0
	end
	if isActive ~= true then
		return nil
	end

	local explorationRadius = marker:GetAttribute("ExplorationRadius")
	if type(explorationRadius) ~= "number" or explorationRadius <= 0 or explorationRadius ~= explorationRadius then
		return nil
	end
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return nil
	end

	local configuredCenter = marker:GetAttribute("ExplorationCenter")
	local explorationCenter = if typeof(configuredCenter) == "Vector3" then configuredCenter else marker.Position
	local signalRatio = GeneratorLink.Calculate(
		root.Position,
		marker.Position,
		explorationCenter,
		explorationRadius,
		VISOR_HUD.SIGNAL_AT_FOG_BOUNDARY,
		VISOR_HUD.SIGNAL_ZERO_RADIUS_MULTIPLIER
	)
	return signalRatio
end

local function isEffectActive(): boolean
	local character = localPlayer.Character
	return not cinematicSuspended
		and not isWorldPostProcessingSuppressed()
		and localPlayer.CameraMode == Enum.CameraMode.LockFirstPerson
		and localPlayer:GetAttribute("IsAlive") == true
		and character ~= nil
		and character.Parent ~= nil
		and VisorController.IsLocalVisorClosed()
end

local function getSignalSeverity(signalRatio: number): number
	local startRatio = VISOR_HUD.SIGNAL_GREEN_THRESHOLD
	local normalizedLoss = math.clamp((startRatio - signalRatio) / startRatio, 0, 1)
	return normalizedLoss ^ POST_PROCESSING.SEVERITY_EXPONENT
end

local function getHardSignalSeverity(signalRatio: number): number
	local redStartRatio = VISOR_HUD.SIGNAL_ORANGE_THRESHOLD
	return math.clamp((redStartRatio - signalRatio) / redStartRatio, 0, 1)
end

local function setNeutralPresentation()
	SurfacePostProcessing.Reset()
end

local function updateLinkTarget()
	local signalRatio = getLinkQuality()
	if signalRatio == nil then
		targetSeverity = 0
		targetHardSeverity = 0
		return
	end
	targetSeverity = getSignalSeverity(signalRatio)
	targetHardSeverity = getHardSignalSeverity(signalRatio)
end

local function updatePresentation(deltaTime: number)
	-- Signal presentation is capped at 30 Hz; the camera plane itself follows the final camera every frame.
	visualAccumulator += deltaTime
	local visualInterval = 1 / POST_PROCESSING.VISUAL_UPDATE_HZ
	if visualAccumulator < visualInterval then
		return
	end

	local visualDelta = math.min(visualAccumulator, POST_PROCESSING.MAX_VISUAL_DELTA_SECONDS)
	visualAccumulator %= visualInterval
	elapsedTime += visualDelta

	local active = isEffectActive()
	if active then
		linkSampleAccumulator += visualDelta
		if linkSampleAccumulator >= POST_PROCESSING.LINK_SAMPLE_INTERVAL_SECONDS then
			linkSampleAccumulator %= POST_PROCESSING.LINK_SAMPLE_INTERVAL_SECONDS
			updateLinkTarget()
		end
	else
		linkSampleAccumulator = POST_PROCESSING.LINK_SAMPLE_INTERVAL_SECONDS
		targetSeverity = 0
		targetHardSeverity = 0
	end

	currentActivation =
		smoothNumber(currentActivation, if active then 1 else 0, POST_PROCESSING.ACTIVATION_RESPONSE, visualDelta)
	currentSeverity = smoothNumber(currentSeverity, targetSeverity, POST_PROCESSING.SIGNAL_RESPONSE, visualDelta)
	currentHardSeverity =
		smoothNumber(currentHardSeverity, targetHardSeverity, POST_PROCESSING.SIGNAL_RESPONSE, visualDelta)
	if localPlayer:GetAttribute("ReducedHudMotion") == true then
		raidInterferenceStrength = 0
		raidInterferenceUntil = -math.huge
		currentRaidInterference = 0
	else
		local raidInterferenceTarget = if os.clock() < raidInterferenceUntil then raidInterferenceStrength else 0
		currentRaidInterference =
			smoothNumber(currentRaidInterference, raidInterferenceTarget, POST_PROCESSING.SIGNAL_RESPONSE, visualDelta)
	end

	if not active and currentActivation <= POST_PROCESSING.DISABLE_EPSILON then
		currentActivation = 0
		currentSeverity = 0
		currentHardSeverity = 0
		currentRaidInterference = 0
		setNeutralPresentation()
		return
	end

	local touchMultiplier = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then POST_PROCESSING.TOUCH_INTENSITY_MULTIPLIER
		else 1
	local visualSeverity = math.max(currentSeverity, currentRaidInterference) * touchMultiplier
	local visualHardSeverity = math.max(currentHardSeverity, currentRaidInterference) * touchMultiplier
	local animatedNoise = localPlayer:GetAttribute("ReducedHudMotion") ~= true
	local lowNoiseTime = elapsedTime * POST_PROCESSING.LOW_NOISE_FREQUENCY
	local highNoiseTime = elapsedTime * POST_PROCESSING.HIGH_NOISE_FREQUENCY
	local lowNoiseX = clampNoise(math.noise(lowNoiseTime, 0, 0))
	local lowNoiseY = clampNoise(math.noise(lowNoiseTime, 1, 0))
	local highNoise = math.abs(clampNoise(math.noise(highNoiseTime, 2, 0)))
	local glitchPulse = math.clamp(
		(highNoise - POST_PROCESSING.GLITCH_PULSE_THRESHOLD) / (1 - POST_PROCESSING.GLITCH_PULSE_THRESHOLD),
		0,
		1
	)

	SurfacePostProcessing.SetPresentation(
		currentActivation,
		visualSeverity,
		visualHardSeverity,
		lowNoiseX,
		lowNoiseY,
		glitchPulse,
		animatedNoise,
		elapsedTime
	)
end

function HelmetPostProcessingController.PulseInterference(strength: number, durationSeconds: number)
	if
		not POST_PROCESSING.ENABLED
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or strength ~= strength
		or durationSeconds ~= durationSeconds
		or strength <= 0
		or durationSeconds <= 0
	then
		raidInterferenceStrength = 0
		raidInterferenceUntil = -math.huge
		currentRaidInterference = 0
		return
	end
	raidInterferenceStrength = math.clamp(strength, 0, 1)
	raidInterferenceUntil = os.clock() + durationSeconds
end

function HelmetPostProcessingController.ClearRaidInterference()
	raidInterferenceStrength = 0
	raidInterferenceUntil = -math.huge
	currentRaidInterference = 0
end

function HelmetPostProcessingController.SetCinematicSuspended(suspended: boolean)
	if cinematicSuspended == suspended then
		return
	end
	cinematicSuspended = suspended
	if suspended then
		targetSeverity = 0
		targetHardSeverity = 0
		currentSeverity = 0
		currentHardSeverity = 0
		currentActivation = 0
		HelmetPostProcessingController.ClearRaidInterference()
		setNeutralPresentation()
	end
end

function HelmetPostProcessingController.Init()
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	if not POST_PROCESSING.ENABLED then
		SurfacePostProcessing.Destroy()
		return
	end
	validateConfig()
	SurfacePostProcessing.Init()
	generatorMarker = findGeneratorMarker()
	setNeutralPresentation()

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 4, updatePresentation)
end

return HelmetPostProcessingController
