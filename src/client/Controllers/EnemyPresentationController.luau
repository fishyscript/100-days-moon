--!strict
-- Hurt and death cues for every tagged enemy near the camera, whatever damaged it:
-- a per-type vocal plus an ichor burst (or the type's own effect, CONFIG.EFFECTS_BY_TYPE). Reads replicated state only (the Health and
-- EnemyDead attributes, the Enemy and EnemyCorpse tags). Health is baselined when an
-- enemy is first seen, and a death plays only for an enemy this client saw alive, so
-- joining, streaming in and respawning never replay a hit or a death.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

type Watch = {
	model: Model,
	health: number?,
	lastHurtSoundAt: number,
	lastHitEffectAt: number,
	connections: { RBXScriptConnection },
}

local CONFIG = CombatFeedbackConfig.ENEMY
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local CORPSE_TAG = GameConfig.ENEMIES.CORPSE_TAG_NAME
local VECTOR_EPSILON = 1e-3

local localPlayer = Players.LocalPlayer

local EnemyPresentationController = {
	Priority = 36,
}

local watches: { [Model]: Watch } = {}
-- Enemies seen alive whose death has not played yet.
local alive: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local defaultPitch: SoundCues.PlayOptions = table.freeze({ pitch = CONFIG.DEFAULT_PITCH })
local warnedTemplates: { [string]: boolean } = {}
local pitchByType: { [string]: SoundCues.PlayOptions } = {}
for enemyType, pitch in CONFIG.PITCH_BY_TYPE do
	pitchByType[enemyType] = table.freeze({ pitch = pitch })
end

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function readHealth(model: Model): number?
	local value = model:GetAttribute("Health")
	if isFiniteNumber(value) then
		return value :: number
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.Health else nil
end

local function isDead(model: Model): boolean
	if model:GetAttribute("EnemyDead") == true or CollectionService:HasTag(model, CORPSE_TAG) then
		return true
	end
	local health = model:GetAttribute("Health")
	return isFiniteNumber(health) and (health :: number) <= 0
end

local function findRoot(model: Model): BasePart?
	local primary = model.PrimaryPart
	if primary then
		return primary
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function pitchFor(model: Model): SoundCues.PlayOptions
	local enemyType = model:GetAttribute("EnemyType")
	return if type(enemyType) == "string" then pitchByType[enemyType] or defaultPitch else defaultPitch
end

-- The enemy type's own cue once it is uploaded (played at its natural pitch), else the generic cue
-- at the type's pitch.
local function cueFor(model: Model, kind: "hurt" | "death"): (string, SoundCues.PlayOptions)
	local enemyType = model:GetAttribute("EnemyType")
	local own = if type(enemyType) == "string" then CONFIG.CUES_BY_TYPE[enemyType] else nil
	local name = if own then own[kind] else nil
	if name ~= nil and SoundCues.has(name) then
		return name, defaultPitch
	end
	return if kind == "hurt" then CONFIG.HURT_CUE else CONFIG.DEATH_CUE, pitchFor(model)
end

-- Returns the root and camera position when the enemy is close enough to present.
local function resolveNearby(model: Model): (BasePart?, Vector3)
	local camera = Workspace.CurrentCamera
	local root = findRoot(model)
	if camera == nil or root == nil then
		return nil, Vector3.zero
	end
	local cameraPosition = camera.CFrame.Position
	if (root.Position - cameraPosition).Magnitude > CONFIG.MAX_PRESENTATION_DISTANCE_STUDS then
		return nil, cameraPosition
	end
	return root, cameraPosition
end

local function hitFrame(position: Vector3, cameraPosition: Vector3, towardCameraStuds: number): CFrame
	local toCamera = cameraPosition - position
	local distance = toCamera.Magnitude
	if distance < VECTOR_EPSILON then
		return CFrame.new(position)
	end
	local placed = position + toCamera / distance * math.min(towardCameraStuds, distance / 2)
	return CFrame.lookAt(placed, cameraPosition)
end

local function playEffect(name: string, flashName: string, cframe: CFrame): ()
	EffectPool.play(name, cframe)
	if localPlayer:GetAttribute(CombatFeedbackConfig.REDUCED_MOTION_ATTRIBUTE) ~= true then
		EffectPool.play(flashName, cframe)
	end
end

local function ownEffects(model: Model)
	local enemyType = model:GetAttribute("EnemyType")
	return if type(enemyType) == "string" then CONFIG.EFFECTS_BY_TYPE[enemyType] else nil
end

-- The enemy type's own hit or death effect, if it has one and its template is in place. False when
-- the generic ichor should play instead.
local function playTypeEffect(model: Model, kind: "hit" | "death", cframe: CFrame): boolean
	local own = ownEffects(model)
	local name = if own then own[kind] else nil
	if name == nil then
		return false
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local assets = if shared then shared:FindFirstChild("Assets") else nil
	local folder = if assets then assets:FindFirstChild("VFX") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template == nil then
		if not warnedTemplates[name] then
			warnedTemplates[name] = true
			warn(`[EnemyPresentationController] Missing VFX template {name}; the ichor plays instead`)
		end
		return false
	end
	VFXEmit.play(template, cframe)
	return true
end

local function playDeath(model: Model): ()
	if alive[model] ~= true then
		return
	end
	alive[model] = nil
	local root = resolveNearby(model)
	if root == nil then
		return
	end
	local cue, options = cueFor(model, "death")
	SoundCues.playAt(cue, root, options)
	local frame = CFrame.new(root.Position)
	if not playTypeEffect(model, "death", frame) then
		playEffect(CONFIG.DEATH_EFFECT_NAME, CONFIG.DEATH_FLASH_EFFECT_NAME, frame)
	end
end

local function playHurt(watch: Watch): ()
	local root, cameraPosition = resolveNearby(watch.model)
	if root == nil then
		return
	end
	local now = os.clock()
	if now - watch.lastHurtSoundAt >= CONFIG.HURT_SOUND_MIN_INTERVAL_SECONDS then
		watch.lastHurtSoundAt = now
		local cue, options = cueFor(watch.model, "hurt")
		SoundCues.playAt(cue, root, options)
	end
	local own = ownEffects(watch.model)
	local interval = (if own then own.hitMinIntervalSeconds else nil) or CONFIG.HIT_EFFECT_MIN_INTERVAL_SECONDS
	if now - watch.lastHitEffectAt >= interval then
		watch.lastHitEffectAt = now
		local toward = (if own then own.hitTowardCameraStuds else nil) or CONFIG.HIT_EFFECT_TOWARD_CAMERA_STUDS
		local frame = hitFrame(root.Position, cameraPosition, toward)
		if not playTypeEffect(watch.model, "hit", frame) then
			playEffect(CONFIG.HIT_EFFECT_NAME, CONFIG.HIT_FLASH_EFFECT_NAME, frame)
		end
	end
end

local function onHealthChanged(watch: Watch): ()
	local health = readHealth(watch.model)
	if health == nil then
		return
	end
	local previous = watch.health
	watch.health = health
	if previous == nil or health >= previous - CONFIG.HEALTH_EPSILON then
		return
	end
	if health <= 0 then
		playDeath(watch.model)
	else
		playHurt(watch)
	end
end

local function watchEnemy(instance: Instance): ()
	if not instance:IsA("Model") or watches[instance] ~= nil or isDead(instance) then
		return
	end
	local model = instance
	local watch: Watch = {
		model = model,
		health = readHealth(model),
		lastHurtSoundAt = -math.huge,
		lastHitEffectAt = -math.huge,
		connections = {},
	}
	watches[model] = watch
	alive[model] = true
	table.insert(
		watch.connections,
		model:GetAttributeChangedSignal("Health"):Connect(function(): ()
			onHealthChanged(watch)
		end)
	)
	table.insert(
		watch.connections,
		model:GetAttributeChangedSignal("EnemyDead"):Connect(function(): ()
			if model:GetAttribute("EnemyDead") == true then
				playDeath(model)
			end
		end)
	)
end

local function settleRemoved(model: Model): ()
	if watches[model] ~= nil then
		return
	end
	if isDead(model) then
		playDeath(model)
	else
		-- Streamed out or despawned alive: nothing to play if it comes back as a corpse.
		alive[model] = nil
	end
end

local function unwatchEnemy(instance: Instance): ()
	if not instance:IsA("Model") then
		return
	end
	local watch = watches[instance]
	if watch == nil then
		return
	end
	watches[instance] = nil
	for _, connection in watch.connections do
		connection:Disconnect()
	end
	if isDead(instance) then
		playDeath(instance)
	else
		task.delay(CONFIG.DEATH_SETTLE_SECONDS, settleRemoved, instance)
	end
end

function EnemyPresentationController.Init(): ()
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(watchEnemy)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(unwatchEnemy)
	CollectionService:GetInstanceAddedSignal(CORPSE_TAG):Connect(function(instance: Instance): ()
		if instance:IsA("Model") then
			playDeath(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(ENEMY_TAG) do
		watchEnemy(instance)
	end
end

function EnemyPresentationController.Start(): ()
	EffectPool.warm({
		CONFIG.HIT_EFFECT_NAME,
		CONFIG.HIT_FLASH_EFFECT_NAME,
		CONFIG.DEATH_EFFECT_NAME,
		CONFIG.DEATH_FLASH_EFFECT_NAME,
	})
end

return EnemyPresentationController
