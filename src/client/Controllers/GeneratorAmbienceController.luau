--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local GeneratorAmbienceController = {
	Priority = 35,
}

local GENERAL_AUDIO = GameConfig.AUDIO.GENERAL
local CONFIG = GameConfig.AUDIO.GENERATOR_AMBIENCE
local GENERATOR_VISUALS = GameConfig.GENERATOR.VISUALS

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateConfig()
	for name, value in
		{
			GENERAL_FOLDER_NAME = GENERAL_AUDIO.FOLDER_NAME,
			SOURCE_SOUND_NAME = GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME,
			RUNTIME_SOUND_NAME = CONFIG.RUNTIME_SOUND_NAME,
			OWNED_ATTRIBUTE_NAME = CONFIG.OWNED_ATTRIBUTE_NAME,
			VISUAL_ANCHOR_NAME = GENERATOR_VISUALS.VISUAL_ANCHOR_NAME,
		}
	do
		if type(value) ~= "string" or value == "" then
			error(`[GeneratorAmbienceController] {name} must be a non-empty string`, 2)
		end
	end
	if
		not isFinite(CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
		or CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS <= 0
		or not isFinite(CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS)
		or CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS < 0
		or not isFinite(CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS)
		or CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS <= CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS
	then
		error("[GeneratorAmbienceController] Generator ambience timing or rolloff configuration is invalid", 2)
	end
end

local function waitForSound(parent: Instance, name: string): Sound?
	local instance = parent:WaitForChild(name, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if instance == nil or not instance:IsA("Sound") then
		return nil
	end
	return instance
end

local function resolveSource(): Sound?
	local folder = SoundService:WaitForChild(GENERAL_AUDIO.FOLDER_NAME, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if folder == nil or not folder:IsA("Folder") then
		warn(`[GeneratorAmbienceController] SoundService.{GENERAL_AUDIO.FOLDER_NAME} must be a Folder`)
		return nil
	end
	local source = waitForSound(folder, GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME)
	if source == nil then
		warn(
			`[GeneratorAmbienceController] Missing optional SoundService.{GENERAL_AUDIO.FOLDER_NAME}.{GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME}; generator ambience disabled`
		)
		return nil
	end
	if not source.Archivable or source.SoundId == "" then
		warn(`[GeneratorAmbienceController] {source:GetFullName()} must be Archivable and define a SoundId`)
		return nil
	end
	return source
end

local function resolveAnchor(): BasePart?
	local gameMap = Workspace:WaitForChild(GameConfig.RAIDS.GAME_MAP_NAME, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	local anchor = if gameMap
		then gameMap:WaitForChild(GENERATOR_VISUALS.VISUAL_ANCHOR_NAME, CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
		else nil
	if anchor == nil or not anchor:IsA("BasePart") then
		warn(
			`[GeneratorAmbienceController] Missing {GameConfig.RAIDS.GAME_MAP_NAME}.{GENERATOR_VISUALS.VISUAL_ANCHOR_NAME} BasePart; generator ambience disabled`
		)
		return nil
	end
	return anchor
end

local function startAmbience()
	local source = resolveSource()
	if source == nil then
		return
	end
	local anchor = resolveAnchor()
	if anchor == nil then
		return
	end

	local existing = anchor:FindFirstChild(CONFIG.RUNTIME_SOUND_NAME)
	if existing ~= nil then
		if existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			warn(`[GeneratorAmbienceController] Refusing to replace unowned {existing:GetFullName()}`)
			return
		end
		existing:Destroy()
	end

	-- SoundService holds the authored source. Only the local clone under the
	-- stable generator anchor should play, otherwise the source is heard globally.
	source:Stop()
	local sound = source:Clone()
	sound.Name = CONFIG.RUNTIME_SOUND_NAME
	sound:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = CONFIG.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = CONFIG.ROLL_OFF_MAX_DISTANCE_STUDS
	sound.TimePosition = 0
	sound.Parent = anchor
	sound:Play()
end

function GeneratorAmbienceController.Init()
	validateConfig()
	local folder = SoundService:FindFirstChild(GENERAL_AUDIO.FOLDER_NAME)
	local source = if folder then folder:FindFirstChild(GENERAL_AUDIO.GENERATOR_AMBIENCE_SOUND_NAME) else nil
	if source ~= nil and source:IsA("Sound") then
		source:Stop()
	end
end

function GeneratorAmbienceController.Start()
	startAmbience()
end

return GeneratorAmbienceController
