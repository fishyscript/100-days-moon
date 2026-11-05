--!strict
-- Plays short one-shot sound cues by name from SoundCueConfig, in both places.
-- Client only. 2D cues (UI, the local player's own actions) play from a folder in
-- SoundService; 3D cues play at a world position or on a part. Every cue keeps a
-- small pool of voices, so frequent cues stop allocating after warm-up, and
-- AudioMixer routes each voice into the SFX group, so the Sound Effects volume applies.
-- A cue with an empty assetId is silent, so code can ship before its upload.
--
--   SoundCues.play("ui_click")
--   SoundCues.playAt("ore_break", hitPosition)
--   SoundCues.playAt("alien_hurt", enemyRootPart, { pitch = 0.9 })

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)

type Cue = SoundCueConfig.Cue
type Voice = {
	sound: Sound,
	attachment: Attachment?,
	alive: boolean,
}
type Pool = {
	voices: { Voice },
	nextIndex: number,
	lastPlayedAt: number,
}

export type PlayOptions = {
	volume: number?,
	pitch: number?,
}

local CONFIG = SoundCueConfig.SETTINGS
local CUES = SoundCueConfig.CUES

local SoundCues = {}
local pools: { [string]: Pool } = {}
local folder: Folder? = nil
local rng = Random.new()

local function getFolder(): Folder
	local existing = folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = CONFIG.FOLDER_NAME
	created.Parent = SoundService
	folder = created
	return created
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function newVoice(name: string, cue: Cue): Voice
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = cue.assetId
	sound.Volume = cue.volume
	sound.Looped = false
	local voice: Voice = { sound = sound, attachment = nil, alive = true }
	if cue.spatial then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = cue.rollOffMin or CONFIG.DEFAULT_ROLL_OFF_MIN
		sound.RollOffMaxDistance = cue.rollOffMax or CONFIG.DEFAULT_ROLL_OFF_MAX
		local attachment = Instance.new("Attachment")
		attachment.Name = CONFIG.ATTACHMENT_NAME
		sound.Parent = attachment
		attachment.Parent = Workspace.Terrain
		voice.attachment = attachment
	else
		sound.Parent = getFolder()
	end
	-- A followed part can be destroyed with the voice on it; rebuild that slot lazily.
	sound.Destroying:Connect(function(): ()
		voice.alive = false
	end)
	return voice
end

local function getPool(name: string): Pool
	local pool = pools[name]
	if pool == nil then
		pool = { voices = {}, nextIndex = 1, lastPlayedAt = -math.huge }
		pools[name] = pool
	end
	return pool
end

local function takeVoice(name: string, cue: Cue, pool: Pool): Voice
	local index = pool.nextIndex
	pool.nextIndex = index % math.max(1, cue.voices or CONFIG.DEFAULT_VOICES) + 1
	local voice = pool.voices[index]
	if voice == nil or not voice.alive then
		voice = newVoice(name, cue)
		pool.voices[index] = voice
	end
	return voice
end

local function listenerPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera ~= nil then camera.CFrame.Position else nil
end

local function start(name: string, target: (Vector3 | BasePart)?, options: PlayOptions?): Sound?
	local cue = CUES[name]
	if cue == nil then
		warn(`[SoundCues] Unknown cue {name}`)
		return nil
	end
	if cue.assetId == "" then
		return nil
	end
	local pool = getPool(name)
	local now = os.clock()
	if now - pool.lastPlayedAt < (cue.minInterval or CONFIG.DEFAULT_MIN_INTERVAL) then
		return nil
	end
	local position: Vector3? = nil
	if typeof(target) == "Vector3" then
		position = target
	elseif typeof(target) == "Instance" and target:IsA("BasePart") then
		position = target.Position
	end
	if cue.spatial then
		local listener = listenerPosition()
		if position == nil or listener == nil then
			return nil
		end
		local reach = (cue.rollOffMax or CONFIG.DEFAULT_ROLL_OFF_MAX) * CONFIG.CULL_DISTANCE_SCALE
		if (position - listener).Magnitude > reach then
			return nil
		end
	end
	pool.lastPlayedAt = now

	local voice = takeVoice(name, cue, pool)
	local sound = voice.sound
	local attachment = voice.attachment
	if attachment ~= nil then
		if typeof(target) == "Instance" and target:IsA("BasePart") then
			attachment.CFrame = CFrame.identity
			attachment.Parent = target
		else
			attachment.Parent = Workspace.Terrain
			attachment.WorldPosition = position :: Vector3
		end
	end

	local volumeScale = if options ~= nil and isFiniteNumber(options.volume) then options.volume :: number else 1
	local jitter = cue.pitchJitter or 0
	local pitch = if options ~= nil and isFiniteNumber(options.pitch) then options.pitch :: number else cue.pitch or 1
	sound.Volume = cue.volume * math.clamp(volumeScale, 0, CONFIG.MAX_VOLUME_SCALE)
	sound.PlaybackSpeed = math.max(CONFIG.MIN_PITCH, pitch + rng:NextNumber(-jitter, jitter))
	sound.TimePosition = cue.startAt or 0
	sound:Play()
	return sound
end

-- Plays a cue without position: UI and the local player's own actions.
function SoundCues.play(name: string, options: PlayOptions?): Sound?
	return start(name, nil, options)
end

-- Plays a cue at a world position, or on a part so it follows it.
function SoundCues.playAt(name: string, target: Vector3 | BasePart, options: PlayOptions?): Sound?
	return start(name, target, options)
end

function SoundCues.has(name: string): boolean
	local cue = CUES[name]
	return cue ~= nil and cue.assetId ~= ""
end

-- Loads cues flagged preload so the first press of a button is not silent. Pass
-- false to skip 3D cues in a place that plays none.
function SoundCues.preload(includeSpatial: boolean?): ()
	local ids: { Instance } = {}
	for name, cue in CUES do
		if cue.preload and cue.assetId ~= "" and (includeSpatial ~= false or not cue.spatial) then
			local pool = getPool(name)
			table.insert(ids, takeVoice(name, cue, pool).sound)
			pool.nextIndex = 1
		end
	end
	if #ids > 0 then
		task.spawn(function(): ()
			pcall(ContentProvider.PreloadAsync, ContentProvider, ids)
		end)
	end
end

return SoundCues
