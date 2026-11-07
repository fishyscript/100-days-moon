--!strict

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local OpeningRaidRules = require(ReplicatedStorage.Shared.Modules.OpeningRaidRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemyCombatRules = require(script.Parent.Parent.Modules.EnemyCombatRules)
local EnemyCoordinationRules = require(script.Parent.Parent.Modules.EnemyCoordinationRules)
local EnemyFactory = require(script.Parent.Parent.Modules.EnemyFactory)
local EnemyGeneratorFocusRules = require(script.Parent.Parent.Modules.EnemyGeneratorFocusRules)
local EnemyStuckRules = require(script.Parent.Parent.Modules.EnemyStuckRules)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local EnemyProjectileSystem = require(script.Parent.EnemyProjectileSystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local openingCorpseRegistered = Instance.new("BindableEvent")

type StoredItem = GameTypes.StoredItem

type EnemyDefinitionCommon = {
	displayName: string,
	templateName: string,
	maxHealth: number,
	walkSpeed: number,
	playerAcquireRadius: number,
	playerLoseRadius: number,
	shieldAcquireRadius: number,
	shieldLoseRadius: number,
	leashRadius: number,
	wanderRadius: number,
	wanderPauseMinSeconds: number,
	wanderPauseMaxSeconds: number,
	attackRange: number,
	attackDamage: number,
	attackCooldownSeconds: number,
	attackWindupSeconds: number,
	attackRecoverySeconds: number,
	shieldDamageRawUnits: number,
	corpseFuelValue: number,
	corpseExpires: boolean,
	agentRadius: number,
	agentHeight: number,
	agentCanJump: boolean,
	agentCanClimb: boolean,
	waypointSpacing: number,
	idleAnimationId: string,
	attackAnimationId: string,
	attackAnimationMarker: string,
	walkAnimationId: string,
	jumpAnimationId: string,
	fallAnimationId: string,
}

type MeleeEnemyDefinition = EnemyDefinitionCommon & {
	attackMode: "Melee",
	attackConeDegrees: number,
}

type ProjectileEnemyDefinition = EnemyDefinitionCommon & {
	attackMode: "Projectile",
	toolHoldAnimationId: string,
	preferredDistance: number,
	retreatDistance: number,
	finalAimCorrectionDegrees: number,
	projectileWeaponId: string,
	projectileSpeedStudsPerSecond: number,
	projectileMaxDistanceStuds: number,
}

type EnemyDefinition = MeleeEnemyDefinition | ProjectileEnemyDefinition

type AnimationSet = {
	idle: AnimationTrack?,
	walk: AnimationTrack?,
	jump: AnimationTrack?,
	fall: AnimationTrack?,
	toolHold: AnimationTrack?,
	attack: AnimationTrack?,
}

type CorpseState = "None" | "World" | "Stored" | "Consumed"

type EnemyRecord = {
	id: string,
	enemyType: string,
	definition: EnemyDefinition,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	equippedWeapon: Instance?,
	muzzle: Attachment?,
	spawnCFrame: CFrame,
	animations: AnimationSet,
	damageFlash: Highlight,
	hitFlashRevision: number,
	nextFullReactionAt: number,
	knockbackUntil: number,
	knockbackRevision: number,
	autoRotateBeforeKnockback: boolean,
	knockbackControlActive: boolean,
	knockbackAttachment: Attachment,
	knockbackVelocity: LinearVelocity?,
	dead: boolean,
	attacking: boolean,
	attackingShield: boolean,
	attackRevision: number,
	attackFacingLocked: boolean,
	attackCommittedDirection: Vector3?,
	attackMarkerConnection: RBXScriptConnection?,
	nextAttackAt: number,
	attackCadenceOffsetSeconds: number,
	repositionUntil: number,
	behaviorIndex: number,
	behaviorAngleRadians: number,
	behaviorPhase: number,
	repositionDirection: number,
	targetPlayer: Player?,
	innerSlotPlayer: Player?,
	innerSlotLeaseUntil: number,
	attackTargetPlayer: Player?,
	provokedPlayer: Player?,
	provokedUntil: number,
	targetingShield: boolean,
	generatorFocusCommitted: boolean,
	generatorFocusArrived: boolean,
	forceShieldTarget: boolean,
	canTargetShield: boolean,
	sourceId: string,
	-- Scales the damage this enemy deals to players; health is scaled at spawn.
	damageMultiplier: number,
	nextWanderAt: number,
	pathRevision: number,
	pathRunning: boolean,
	pathComputing: boolean,
	lastPathAt: number,
	lastPathGoal: Vector3?,
	movementSamplePosition: Vector3,
	movementSampleAt: number,
	stuckRecoveryStage: number,
	corpseState: CorpseState,
	healthConnection: RBXScriptConnection?,
	deathConnection: RBXScriptConnection?,
	destroyingConnection: RBXScriptConnection?,
}

export type DamageResult = {
	applied: boolean,
	killed: boolean,
	healthRatio: number,
}

export type DamageOptions = {
	applyKnockback: boolean?,
}

export type SpawnOptions = {
	forceShieldTarget: boolean?,
	canTargetShield: boolean?,
	sourceId: string?,
	openingRaid: boolean?,
	-- Health and damage multiplier, at least 1 (infinite runs past day 100).
	statMultiplier: number?,
}

local CONFIG = GameConfig.ENEMIES
local RANGED_WEAPON_CONFIG = GameConfig.RANGED_WEAPONS
local COORDINATION = CONFIG.COORDINATION
local GENERATOR_BREACH_FOCUS = CONFIG.GENERATOR_BREACH_FOCUS
local HIT_REACTION = CONFIG.HIT_REACTION
local STUCK_RECOVERY = CONFIG.STUCK_RECOVERY
local PRESENTATION = CONFIG.PRESENTATION
local Packets = Network.Packets
local UPDATE_INTERVAL_SECONDS = CONFIG.UPDATE_INTERVAL_SECONDS
local ENEMY_TAG = CONFIG.TAG_NAME
local CORPSE_TAG = CONFIG.CORPSE_TAG_NAME
local CORPSE_COLLISION_GROUP = CONFIG.CORPSE_COLLISION_GROUP_NAME
local PATH_LABEL = CONFIG.SHIELD_PATH_LABEL
local PATH_RETRY_SECONDS = CONFIG.PATH_RETRY_SECONDS
local ZERO_VECTOR_EPSILON = 1e-4
local KNOCKBACK_ATTACHMENT_NAME = "EnemyKnockbackAttachment"
local KNOCKBACK_VELOCITY_NAME = "EnemyKnockbackVelocity"
local DEFAULT_SOURCE_ID = "Unspecified"
local MAX_SOURCE_ID_LENGTH = 128
local RUNTIME_FOLDER_NAME = "Runtime"
local ASTRONAUT_FOLDER_NAME = "RescueAstronauts"

local recordsByModel: { [Model]: EnemyRecord } = {}
local recordsById: { [string]: EnemyRecord } = {}
local lastPlayerAttackStartedAt: { [Player]: number } = {}
local lastRangedPlayerAttackStartedAt: { [Player]: number } = {}
local lastAnyPlayerAttackStartedAt: { [Player]: number } = {}
local lastShieldAttackStartedAt = -math.huge
local generatorBreachPhaseActive = false
local lastObservedShieldActive = false
local rangedLineOfSightFilterReady = false
local initialized = false
local enemyDefeatedSignal = Instance.new("BindableEvent")
local nextBehaviorIndex = 0

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.IgnoreWater = false

local rangedLineOfSightParams = RaycastParams.new()
rangedLineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
rangedLineOfSightParams.IgnoreWater = false

local groundRaycastParams = RaycastParams.new()
groundRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
groundRaycastParams.IgnoreWater = false

local directMovementParams = RaycastParams.new()
directMovementParams.FilterType = Enum.RaycastFilterType.Exclude
directMovementParams.IgnoreWater = false
directMovementParams.RespectCanCollide = true

local EnemySystem = {
	Priority = 85,
}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function requirePositive(value: any, label: string)
	if type(value) ~= "number" or not isFiniteNumber(value) or value <= 0 then
		error(`[EnemySystem] {label} must be a positive finite number`, 2)
	end
end

local function getLivingEnemyCount(): number
	local count = 0
	for _, record in recordsByModel do
		if not record.dead and record.humanoid.Health > 0 then
			count += 1
		end
	end
	return count
end

local function getDefinition(enemyType: string): EnemyDefinition?
	local definition = (CONFIG :: any)[enemyType]
	if
		type(definition) ~= "table"
		or (definition.attackMode ~= "Melee" and definition.attackMode ~= "Projectile")
		or type(definition.displayName) ~= "string"
		or type(definition.templateName) ~= "string"
		or type(definition.maxHealth) ~= "number"
		or type(definition.walkSpeed) ~= "number"
	then
		return nil
	end
	return definition :: any
end

local function validateDefinition(enemyType: string, definition: EnemyDefinition)
	local rawDefinition = definition :: any
	if
		type(rawDefinition.displayName) ~= "string"
		or rawDefinition.displayName == ""
		or type(rawDefinition.templateName) ~= "string"
		or rawDefinition.templateName == ""
		or type(rawDefinition.idleAnimationId) ~= "string"
		or rawDefinition.idleAnimationId == ""
		or type(rawDefinition.attackAnimationId) ~= "string"
		or type(rawDefinition.attackAnimationMarker) ~= "string"
		or type(rawDefinition.walkAnimationId) ~= "string"
		or rawDefinition.walkAnimationId == ""
		or type(rawDefinition.jumpAnimationId) ~= "string"
		or rawDefinition.jumpAnimationId == ""
		or type(rawDefinition.fallAnimationId) ~= "string"
		or rawDefinition.fallAnimationId == ""
	then
		error(`[EnemySystem] {enemyType} has a missing name, template, or animation`, 2)
	end
	local positiveValues: { [string]: number } = {
		maxHealth = definition.maxHealth,
		walkSpeed = definition.walkSpeed,
		playerAcquireRadius = definition.playerAcquireRadius,
		playerLoseRadius = definition.playerLoseRadius,
		shieldAcquireRadius = definition.shieldAcquireRadius,
		shieldLoseRadius = definition.shieldLoseRadius,
		leashRadius = definition.leashRadius,
		wanderRadius = definition.wanderRadius,
		attackRange = definition.attackRange,
		attackDamage = definition.attackDamage,
		attackCooldownSeconds = definition.attackCooldownSeconds,
		attackWindupSeconds = definition.attackWindupSeconds,
		attackRecoverySeconds = definition.attackRecoverySeconds,
		shieldDamageRawUnits = definition.shieldDamageRawUnits,
		corpseFuelValue = definition.corpseFuelValue,
		agentRadius = definition.agentRadius,
		agentHeight = definition.agentHeight,
		waypointSpacing = definition.waypointSpacing,
	}
	for label, value in positiveValues do
		requirePositive(value, `{enemyType}.{label}`)
	end
	if definition.playerLoseRadius < definition.playerAcquireRadius then
		error(`[EnemySystem] {enemyType}.playerLoseRadius must be at least its acquire radius`, 2)
	end
	if definition.shieldLoseRadius < definition.shieldAcquireRadius then
		error(`[EnemySystem] {enemyType}.shieldLoseRadius must be at least its acquire radius`, 2)
	end
	if definition.wanderPauseMinSeconds < 0 or definition.wanderPauseMaxSeconds < definition.wanderPauseMinSeconds then
		error(`[EnemySystem] {enemyType} wander pauses are invalid`, 2)
	end
	if definition.attackMode == "Melee" then
		if definition.attackAnimationId == "" then
			error(`[EnemySystem] {enemyType}.attackAnimationId cannot be empty`, 2)
		end
		requirePositive(definition.attackConeDegrees, `{enemyType}.attackConeDegrees`)
		if definition.attackConeDegrees > 360 then
			error(`[EnemySystem] {enemyType}.attackConeDegrees cannot exceed 360`, 2)
		end
		if COORDINATION.INNER_RING_RADIUS_STUDS > definition.attackRange then
			error(`[EnemySystem] {enemyType}.attackRange must contain the inner engagement ring`, 2)
		end
		return
	end

	if type(rawDefinition.toolHoldAnimationId) ~= "string" or definition.toolHoldAnimationId == "" then
		error(`[EnemySystem] {enemyType}.toolHoldAnimationId cannot be empty`, 2)
	end
	if type(rawDefinition.projectileWeaponId) ~= "string" or definition.projectileWeaponId == "" then
		error(`[EnemySystem] {enemyType}.projectileWeaponId cannot be empty`, 2)
	end
	if definition.attackAnimationId == "" and definition.attackAnimationMarker ~= "" then
		error(`[EnemySystem] {enemyType} cannot configure an attack marker without an attack animation`, 2)
	end
	requirePositive(definition.preferredDistance, `{enemyType}.preferredDistance`)
	requirePositive(definition.retreatDistance, `{enemyType}.retreatDistance`)
	requirePositive(definition.finalAimCorrectionDegrees, `{enemyType}.finalAimCorrectionDegrees`)
	requirePositive(definition.projectileSpeedStudsPerSecond, `{enemyType}.projectileSpeedStudsPerSecond`)
	requirePositive(definition.projectileMaxDistanceStuds, `{enemyType}.projectileMaxDistanceStuds`)
	if
		definition.retreatDistance >= definition.preferredDistance
		or definition.preferredDistance >= definition.attackRange
		or definition.projectileMaxDistanceStuds < definition.attackRange
		or definition.finalAimCorrectionDegrees > 180
	then
		error(`[EnemySystem] {enemyType} projectile engagement distances are invalid`, 2)
	end
	local weapon = RangedWeaponCatalog.Get(definition.projectileWeaponId)
	if weapon == nil then
		error(`[EnemySystem] {enemyType} references unknown projectile weapon {definition.projectileWeaponId}`, 2)
	end
	if definition.projectileSpeedStudsPerSecond >= weapon.projectileSpeedStudsPerSecond then
		error(`[EnemySystem] {enemyType} projectile speed must be slower than its player weapon`, 2)
	end
end

local function validateConfig()
	requirePositive(UPDATE_INTERVAL_SECONDS, "GameConfig.ENEMIES.UPDATE_INTERVAL_SECONDS")
	requirePositive(CONFIG.GLOBAL_LIVING_CAP, "GameConfig.ENEMIES.GLOBAL_LIVING_CAP")
	requirePositive(CONFIG.DAMAGE_AGGRO_SECONDS, "GameConfig.ENEMIES.DAMAGE_AGGRO_SECONDS")
	requirePositive(CONFIG.PATH_RECOMPUTE_SECONDS, "GameConfig.ENEMIES.PATH_RECOMPUTE_SECONDS")
	requirePositive(CONFIG.PATH_GOAL_MOVE_THRESHOLD_STUDS, "GameConfig.ENEMIES.PATH_GOAL_MOVE_THRESHOLD_STUDS")
	requirePositive(CONFIG.WAYPOINT_REACHED_DISTANCE_STUDS, "GameConfig.ENEMIES.WAYPOINT_REACHED_DISTANCE_STUDS")
	requirePositive(CONFIG.WAYPOINT_TIMEOUT_SECONDS, "GameConfig.ENEMIES.WAYPOINT_TIMEOUT_SECONDS")
	requirePositive(PATH_RETRY_SECONDS, "GameConfig.ENEMIES.PATH_RETRY_SECONDS")
	requirePositive(
		GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS,
		"GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS"
	)
	requirePositive(
		GENERATOR_BREACH_FOCUS.ARRIVAL_TOLERANCE_STUDS,
		"GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.ARRIVAL_TOLERANCE_STUDS"
	)
	requirePositive(STUCK_RECOVERY.SAMPLE_SECONDS, "GameConfig.ENEMIES.STUCK_RECOVERY.SAMPLE_SECONDS")
	requirePositive(STUCK_RECOVERY.MIN_PROGRESS_STUDS, "GameConfig.ENEMIES.STUCK_RECOVERY.MIN_PROGRESS_STUDS")
	requirePositive(
		STUCK_RECOVERY.EXPECTED_MOVE_DISTANCE_STUDS,
		"GameConfig.ENEMIES.STUCK_RECOVERY.EXPECTED_MOVE_DISTANCE_STUDS"
	)
	requirePositive(STUCK_RECOVERY.MAX_STAGE, "GameConfig.ENEMIES.STUCK_RECOVERY.MAX_STAGE")
	requirePositive(STUCK_RECOVERY.JUMP_STAGE, "GameConfig.ENEMIES.STUCK_RECOVERY.JUMP_STAGE")
	requirePositive(COORDINATION.MAX_PLAYER_ATTACKERS, "GameConfig.ENEMIES.COORDINATION.MAX_PLAYER_ATTACKERS")
	requirePositive(COORDINATION.MAX_RANGED_ATTACKERS, "GameConfig.ENEMIES.COORDINATION.MAX_RANGED_ATTACKERS")
	requirePositive(
		COORDINATION.MAX_TOTAL_PLAYER_ATTACKERS,
		"GameConfig.ENEMIES.COORDINATION.MAX_TOTAL_PLAYER_ATTACKERS"
	)
	requirePositive(COORDINATION.MAX_SHIELD_ATTACKERS, "GameConfig.ENEMIES.COORDINATION.MAX_SHIELD_ATTACKERS")
	requirePositive(COORDINATION.INNER_RING_RADIUS_STUDS, "GameConfig.ENEMIES.COORDINATION.INNER_RING_RADIUS_STUDS")
	requirePositive(
		COORDINATION.OUTER_RING_MIN_RADIUS_STUDS,
		"GameConfig.ENEMIES.COORDINATION.OUTER_RING_MIN_RADIUS_STUDS"
	)
	requirePositive(
		COORDINATION.OUTER_RING_MAX_RADIUS_STUDS,
		"GameConfig.ENEMIES.COORDINATION.OUTER_RING_MAX_RADIUS_STUDS"
	)
	requirePositive(COORDINATION.SEPARATION_RADIUS_STUDS, "GameConfig.ENEMIES.COORDINATION.SEPARATION_RADIUS_STUDS")
	requirePositive(
		COORDINATION.SEPARATION_MAX_OFFSET_STUDS,
		"GameConfig.ENEMIES.COORDINATION.SEPARATION_MAX_OFFSET_STUDS"
	)
	requirePositive(
		COORDINATION.TARGET_CROWDING_PENALTY_STUDS,
		"GameConfig.ENEMIES.COORDINATION.TARGET_CROWDING_PENALTY_STUDS"
	)
	requirePositive(
		COORDINATION.ENGAGEMENT_ANGLE_STEP_DEGREES,
		"GameConfig.ENEMIES.COORDINATION.ENGAGEMENT_ANGLE_STEP_DEGREES"
	)
	requirePositive(COORDINATION.REPOSITION_SECONDS, "GameConfig.ENEMIES.COORDINATION.REPOSITION_SECONDS")
	requirePositive(
		COORDINATION.PLAYER_ATTACK_START_SPACING_SECONDS,
		"GameConfig.ENEMIES.COORDINATION.PLAYER_ATTACK_START_SPACING_SECONDS"
	)
	requirePositive(
		COORDINATION.RANGED_ATTACK_START_SPACING_SECONDS,
		"GameConfig.ENEMIES.COORDINATION.RANGED_ATTACK_START_SPACING_SECONDS"
	)
	requirePositive(
		COORDINATION.ANY_ATTACK_START_SPACING_SECONDS,
		"GameConfig.ENEMIES.COORDINATION.ANY_ATTACK_START_SPACING_SECONDS"
	)
	requirePositive(COORDINATION.MELEE_SLOT_LEASE_SECONDS, "GameConfig.ENEMIES.COORDINATION.MELEE_SLOT_LEASE_SECONDS")
	requirePositive(
		COORDINATION.RANGED_PREFERRED_DISTANCE_TOLERANCE_STUDS,
		"GameConfig.ENEMIES.COORDINATION.RANGED_PREFERRED_DISTANCE_TOLERANCE_STUDS"
	)
	requirePositive(
		COORDINATION.SHIELD_ATTACK_START_SPACING_SECONDS,
		"GameConfig.ENEMIES.COORDINATION.SHIELD_ATTACK_START_SPACING_SECONDS"
	)
	requirePositive(COORDINATION.REPOSITION_ANGLE_DEGREES, "GameConfig.ENEMIES.COORDINATION.REPOSITION_ANGLE_DEGREES")
	requirePositive(COORDINATION.SHIELD_SLOT_COUNT, "GameConfig.ENEMIES.COORDINATION.SHIELD_SLOT_COUNT")
	requirePositive(COORDINATION.SHIELD_SLOT_SPACING_STUDS, "GameConfig.ENEMIES.COORDINATION.SHIELD_SLOT_SPACING_STUDS")
	requirePositive(
		COORDINATION.SHIELD_REPOSITION_DISTANCE_STUDS,
		"GameConfig.ENEMIES.COORDINATION.SHIELD_REPOSITION_DISTANCE_STUDS"
	)
	requirePositive(HIT_REACTION.FLASH_DURATION_SECONDS, "GameConfig.ENEMIES.HIT_REACTION.FLASH_DURATION_SECONDS")
	requirePositive(HIT_REACTION.KNOCKBACK_DISTANCE_STUDS, "GameConfig.ENEMIES.HIT_REACTION.KNOCKBACK_DISTANCE_STUDS")
	requirePositive(HIT_REACTION.KNOCKBACK_UPWARD_SPEED, "GameConfig.ENEMIES.HIT_REACTION.KNOCKBACK_UPWARD_SPEED")
	requirePositive(HIT_REACTION.KNOCKBACK_FORCE_SECONDS, "GameConfig.ENEMIES.HIT_REACTION.KNOCKBACK_FORCE_SECONDS")
	requirePositive(HIT_REACTION.CONTROL_LOCK_SECONDS, "GameConfig.ENEMIES.HIT_REACTION.CONTROL_LOCK_SECONDS")
	requirePositive(
		HIT_REACTION.FULL_REACTION_COOLDOWN_SECONDS,
		"GameConfig.ENEMIES.HIT_REACTION.FULL_REACTION_COOLDOWN_SECONDS"
	)
	if
		typeof(HIT_REACTION.FLASH_COLOR) ~= "Color3"
		or HIT_REACTION.FLASH_FILL_TRANSPARENCY < 0
		or HIT_REACTION.FLASH_FILL_TRANSPARENCY > 1
		or HIT_REACTION.FLASH_OUTLINE_TRANSPARENCY < 0
		or HIT_REACTION.FLASH_OUTLINE_TRANSPARENCY > 1
		or HIT_REACTION.KNOCKBACK_FORCE_SECONDS > HIT_REACTION.CONTROL_LOCK_SECONDS
		or HIT_REACTION.FULL_REACTION_COOLDOWN_SECONDS < HIT_REACTION.CONTROL_LOCK_SECONDS
	then
		error("[EnemySystem] GameConfig.ENEMIES.HIT_REACTION is invalid", 2)
	end
	if
		CONFIG.GLOBAL_LIVING_CAP % 1 ~= 0
		or STUCK_RECOVERY.MAX_STAGE % 1 ~= 0
		or STUCK_RECOVERY.JUMP_STAGE % 1 ~= 0
		or STUCK_RECOVERY.JUMP_STAGE > STUCK_RECOVERY.MAX_STAGE
		or COORDINATION.MAX_PLAYER_ATTACKERS % 1 ~= 0
		or COORDINATION.MAX_RANGED_ATTACKERS % 1 ~= 0
		or COORDINATION.MAX_TOTAL_PLAYER_ATTACKERS % 1 ~= 0
		or COORDINATION.MAX_TOTAL_PLAYER_ATTACKERS < COORDINATION.MAX_PLAYER_ATTACKERS
		or COORDINATION.MAX_SHIELD_ATTACKERS % 1 ~= 0
		or COORDINATION.SHIELD_SLOT_COUNT % 1 ~= 0
		or COORDINATION.OUTER_RING_MIN_RADIUS_STUDS <= COORDINATION.INNER_RING_RADIUS_STUDS
		or COORDINATION.OUTER_RING_MAX_RADIUS_STUDS < COORDINATION.OUTER_RING_MIN_RADIUS_STUDS
		or COORDINATION.SEPARATION_MAX_OFFSET_STUDS > COORDINATION.SEPARATION_RADIUS_STUDS
		or not isFiniteNumber(COORDINATION.ATTACK_START_JITTER_MAX_SECONDS)
		or COORDINATION.ATTACK_START_JITTER_MAX_SECONDS < 0
		or not isFiniteNumber(COORDINATION.ATTACK_COOLDOWN_JITTER_SECONDS)
		or COORDINATION.ATTACK_COOLDOWN_JITTER_SECONDS < 0
	then
		error("[EnemySystem] GameConfig.ENEMIES.COORDINATION is invalid", 2)
	end
	if
		PRESENTATION.WINDUP_EMIT_COUNT % 1 ~= 0
		or PRESENTATION.WINDUP_EMIT_COUNT < 0
		or PRESENTATION.HIT_EMIT_COUNT % 1 ~= 0
		or PRESENTATION.HIT_EMIT_COUNT < 0
		or PRESENTATION.KILL_EMIT_COUNT % 1 ~= 0
		or PRESENTATION.KILL_EMIT_COUNT < 0
		or not isFiniteNumber(PRESENTATION.ATTACK_MARKER_FALLBACK_GRACE_SECONDS)
		or PRESENTATION.ATTACK_MARKER_FALLBACK_GRACE_SECONDS < 0
		or not isFiniteNumber(PRESENTATION.SWING_TRAIL_DURATION_SECONDS)
		or PRESENTATION.SWING_TRAIL_DURATION_SECONDS <= 0
		or not isFiniteNumber(PRESENTATION.KILL_SOUND_PLAYBACK_SPEED)
		or PRESENTATION.KILL_SOUND_PLAYBACK_SPEED <= 0
		or not isFiniteNumber(PRESENTATION.SOUND_CLEANUP_SECONDS)
		or PRESENTATION.SOUND_CLEANUP_SECONDS <= 0
	then
		error("[EnemySystem] GameConfig.ENEMIES.PRESENTATION is invalid", 2)
	end
	local registeredTypes: { [string]: boolean } = {}
	for index, enemyType in CONFIG.TYPES do
		if type(enemyType) ~= "string" or enemyType == "" or registeredTypes[enemyType] then
			error(`[EnemySystem] ENEMIES.TYPES[{index}] is invalid or duplicated`, 2)
		end
		registeredTypes[enemyType] = true
		local definition = getDefinition(enemyType)
		if definition == nil then
			error(`[EnemySystem] Unknown registered enemy type {enemyType}`, 2)
		end
		validateDefinition(enemyType, definition)
	end
	if not registeredTypes[CONFIG.TEST_ENEMY_TYPE] then
		error(`[EnemySystem] Unknown test enemy type {tostring(CONFIG.TEST_ENEMY_TYPE)}`, 2)
	end
end

local function getStoredCorpseFolder(): Folder
	local folder = ServerStorage:FindFirstChild(CONFIG.STORED_CORPSE_FOLDER_NAME)
	if folder == nil then
		local created = Instance.new("Folder")
		created.Name = CONFIG.STORED_CORPSE_FOLDER_NAME
		created.Parent = ServerStorage
		folder = created
	end
	if not folder:IsA("Folder") then
		error(`[EnemySystem] {folder:GetFullName()} must be a Folder`, 2)
	end
	return folder
end

local function stopTrack(track: AnimationTrack?)
	if track and track.IsPlaying then
		track:Stop(0.1)
	end
end

local function stopAllAnimations(record: EnemyRecord)
	for _, track in record.animations :: any do
		stopTrack(track)
	end
end

local function loadTrack(
	animator: Animator,
	name: string,
	animationId: string,
	priority: Enum.AnimationPriority,
	looped: boolean
): AnimationTrack?
	local animation = Instance.new("Animation")
	animation.Name = name
	animation.AnimationId = animationId
	local succeeded, result = pcall(function(): AnimationTrack
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not succeeded then
		warn(`[EnemySystem] Could not load {name} ({animationId}): {result}`)
		return nil
	end
	local track = result
	track.Priority = priority
	track.Looped = looped
	return track
end

local function createAnimationSet(animator: Animator, definition: EnemyDefinition): AnimationSet
	local toolHold: AnimationTrack? = nil
	if definition.attackMode == "Projectile" then
		toolHold =
			loadTrack(animator, "EnemyToolHold", definition.toolHoldAnimationId, Enum.AnimationPriority.Action, true)
	end
	return {
		idle = loadTrack(animator, "EnemyIdle", definition.idleAnimationId, Enum.AnimationPriority.Idle, true),
		walk = loadTrack(animator, "EnemyWalk", definition.walkAnimationId, Enum.AnimationPriority.Movement, true),
		jump = loadTrack(animator, "EnemyJump", definition.jumpAnimationId, Enum.AnimationPriority.Movement, false),
		fall = loadTrack(animator, "EnemyFall", definition.fallAnimationId, Enum.AnimationPriority.Movement, true),
		toolHold = toolHold,
		attack = if definition.attackAnimationId ~= ""
			then loadTrack(animator, "EnemyAttack", definition.attackAnimationId, Enum.AnimationPriority.Action, false)
			else nil,
	}
end

local function createDamageFlash(model: Model): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "DamageFlash"
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = HIT_REACTION.FLASH_COLOR
	highlight.FillTransparency = HIT_REACTION.FLASH_FILL_TRANSPARENCY
	highlight.OutlineColor = HIT_REACTION.FLASH_COLOR
	highlight.OutlineTransparency = HIT_REACTION.FLASH_OUTLINE_TRANSPARENCY
	highlight.Enabled = false
	highlight.Parent = model
	return highlight
end

local function setAttackTrail(record: EnemyRecord, enabled: boolean)
	local trail = record.model:FindFirstChild(PRESENTATION.TRAIL_NAME, true)
	if trail and trail:IsA("Trail") then
		trail.Enabled = enabled
	end
end

local function disconnectAttackMarker(record: EnemyRecord)
	local connection = record.attackMarkerConnection
	record.attackMarkerConnection = nil
	if connection then
		connection:Disconnect()
	end
end

local function playOptionalSound(record: EnemyRecord, soundName: string, fallbackName: string?)
	-- Hit and kill audio is played by the client cues; windup and swing stay here.
	if
		not CombatFeedbackConfig.SERVER_HIT_SOUNDS_ENABLED
		and (soundName == PRESENTATION.HIT_SOUND_NAME or soundName == PRESENTATION.KILL_SOUND_NAME)
	then
		return
	end
	local sound = record.model:FindFirstChild(soundName, true)
	if (sound == nil or not sound:IsA("Sound")) and fallbackName then
		sound = record.model:FindFirstChild(fallbackName, true)
	end
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
		return
	end
	local templateName = if soundName == PRESENTATION.HIT_SOUND_NAME
		then PRESENTATION.HIT_SOUND_FALLBACK_NAME
		elseif soundName == PRESENTATION.KILL_SOUND_NAME then PRESENTATION.KILL_SOUND_FALLBACK_NAME
		else nil
	if templateName == nil then
		return
	end
	local folder = SoundService:FindFirstChild(PRESENTATION.FALLBACK_SOUND_FOLDER_NAME)
	local template = if folder then folder:FindFirstChild(templateName) else nil
	if template and template:IsA("Sound") then
		local impact = template:Clone()
		impact.Looped = false
		impact.TimePosition = 0
		if soundName == PRESENTATION.KILL_SOUND_NAME then
			impact.PlaybackSpeed *= PRESENTATION.KILL_SOUND_PLAYBACK_SPEED
		end
		impact.Parent = record.root
		impact.Ended:Connect(function()
			impact:Destroy()
		end)
		impact:Play()
		Debris:AddItem(impact, PRESENTATION.SOUND_CLEANUP_SECONDS)
	end
end

local function emitOptionalParticles(record: EnemyRecord, emitterName: string, count: number)
	if count <= 0 then
		return
	end
	local emitter = record.model:FindFirstChild(emitterName, true)
	if emitter and emitter:IsA("ParticleEmitter") then
		emitter:Emit(count)
	end
end

local function createKnockbackAttachment(root: BasePart): Attachment
	local existing = root:FindFirstChild(KNOCKBACK_ATTACHMENT_NAME)
	if existing then
		existing:Destroy()
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = KNOCKBACK_ATTACHMENT_NAME
	attachment.Parent = root
	return attachment
end

local function playExclusive(record: EnemyRecord, desired: AnimationTrack?)
	for key, track in record.animations :: any do
		if key ~= "toolHold" and track ~= desired then
			stopTrack(track)
		end
	end
	if desired and not desired.IsPlaying then
		desired:Play(0.1)
	end
	local toolHold = record.animations.toolHold
	if toolHold and not toolHold.IsPlaying then
		toolHold:Play(0.1)
	end
end

local function updateLocomotion(record: EnemyRecord)
	if record.dead then
		return
	end
	if record.attacking then
		for key, track in record.animations :: any do
			local preserveToolHold = key == "toolHold" and record.animations.attack == nil
			if key ~= "attack" and not preserveToolHold then
				stopTrack(track)
			end
		end
		local toolHold = record.animations.toolHold
		if record.animations.attack == nil and toolHold and not toolHold.IsPlaying then
			toolHold:Play(0.1)
		end
		return
	end

	local humanoidState = record.humanoid:GetState()
	if humanoidState == Enum.HumanoidStateType.Jumping then
		playExclusive(record, record.animations.jump)
	elseif humanoidState == Enum.HumanoidStateType.Freefall then
		playExclusive(record, record.animations.fall)
	else
		local velocity = record.root.AssemblyLinearVelocity
		local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		playExclusive(record, if horizontalSpeed > 0.5 then record.animations.walk else record.animations.idle)
	end
end

local function setState(record: EnemyRecord, state: string)
	if record.model:GetAttribute("EnemyState") ~= state then
		record.model:SetAttribute("EnemyState", state)
	end
end

local function getPlayerRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function isLivingRunPlayer(player: Player): boolean
	return player.Parent == Players and RunState.IsPlayerAliveInRun(player) and getPlayerRoot(player) ~= nil
end

local function isPlayerTargetValid(
	record: EnemyRecord,
	player: Player,
	loseRadius: number,
	ignoreDistanceAndLeash: boolean?
): boolean
	if not isLivingRunPlayer(player) then
		return false
	end
	local root = getPlayerRoot(player)
	if root == nil then
		return false
	end
	if ignoreDistanceAndLeash == true then
		return true
	end
	if not record.canTargetShield and ShieldGenerator.IsPositionInsideActiveShield(root.Position) then
		return false
	end
	local spawnPosition = record.spawnCFrame.Position
	local ignoresSpawnLeash = EnemyGeneratorFocusRules.ShouldIgnoreSpawnLeash(
		record.forceShieldTarget,
		record.generatorFocusCommitted,
		record.generatorFocusArrived
	)
	return (root.Position - record.root.Position).Magnitude <= loseRadius
		and (ignoresSpawnLeash or (root.Position - spawnPosition).Magnitude <= record.definition.leashRadius)
end

local function releaseMeleeInnerSlot(record: EnemyRecord)
	record.innerSlotPlayer = nil
	record.innerSlotLeaseUntil = -math.huge
end

local function resetMovementRecovery(record: EnemyRecord, now: number?)
	record.movementSamplePosition = record.root.Position
	record.movementSampleAt = now or os.clock()
	record.stuckRecoveryStage = 0
end

local function invalidatePath(record: EnemyRecord)
	record.pathRevision += 1
	record.pathRunning = false
	record.pathComputing = false
	record.lastPathGoal = nil
end

local function setTargetPlayer(record: EnemyRecord, player: Player?)
	if record.targetPlayer ~= player then
		releaseMeleeInnerSlot(record)
		record.targetPlayer = player
		resetMovementRecovery(record)
	end
end

local function commitGeneratorFocus(record: EnemyRecord)
	if record.dead or record.generatorFocusCommitted then
		return
	end
	record.generatorFocusCommitted = true
	record.generatorFocusArrived = false
	setTargetPlayer(record, nil)
	record.provokedPlayer = nil
	record.provokedUntil = -math.huge
	record.targetingShield = true
	resetMovementRecovery(record)
	invalidatePath(record)
	record.model:SetAttribute("GeneratorFocusCommitted", true)
	record.model:SetAttribute("GeneratorFocusArrived", false)
	record.model:SetAttribute("TargetUserId", 0)
end

local function countPursuers(player: Player, ignoredRecord: EnemyRecord): number
	local count = 0
	for _, other in recordsByModel do
		if other ~= ignoredRecord and not other.dead and other.targetPlayer == player then
			count += 1
		end
	end
	return count
end

local function findNearestPlayer(record: EnemyRecord): Player?
	local nearest: Player? = nil
	local bestScore = math.huge
	for _, player in Players:GetPlayers() do
		if not isPlayerTargetValid(record, player, record.definition.playerAcquireRadius) then
			continue
		end
		local root = getPlayerRoot(player)
		if root then
			local distance = (root.Position - record.root.Position).Magnitude
			local score = distance + countPursuers(player, record) * COORDINATION.TARGET_CROWDING_PENALTY_STUDS
			if score < bestScore then
				nearest = player
				bestScore = score
			end
		end
	end
	return nearest
end

local function getShieldSurfaceDistance(position: Vector3): number
	return math.abs((position - ShieldGenerator.GetShieldCenter()).Magnitude - ShieldGenerator.GetShieldRadius())
end

local function refreshTarget(record: EnemyRecord)
	if
		not record.generatorFocusCommitted
		and EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, generatorBreachPhaseActive)
	then
		commitGeneratorFocus(record)
	end
	if
		EnemyGeneratorFocusRules.ShouldPrioritizeInitialArrival(
			record.generatorFocusCommitted,
			record.generatorFocusArrived
		)
	then
		setTargetPlayer(record, nil)
		record.provokedPlayer = nil
		record.provokedUntil = -math.huge
		record.targetingShield = true
		record.model:SetAttribute("TargetUserId", 0)
		return
	end

	local now = os.clock()
	local provokedPlayer = record.provokedPlayer
	local provokedPlayerIsLiving = provokedPlayer ~= nil and isLivingRunPlayer(provokedPlayer)
	local provokedPlayerIsWithinNormalLimits = provokedPlayer ~= nil
		and isPlayerTargetValid(record, provokedPlayer, record.definition.playerLoseRadius)
	if
		provokedPlayer ~= nil
		and now < record.provokedUntil
		and EnemyGeneratorFocusRules.ShouldRetainProvokedTarget(
			record.generatorFocusCommitted,
			provokedPlayerIsLiving,
			provokedPlayerIsWithinNormalLimits
		)
	then
		setTargetPlayer(record, provokedPlayer)
		record.targetingShield = false
		record.model:SetAttribute("TargetUserId", provokedPlayer.UserId)
		return
	end
	record.provokedPlayer = nil
	record.provokedUntil = -math.huge

	local targetPlayer = record.targetPlayer
	if targetPlayer and not isPlayerTargetValid(record, targetPlayer, record.definition.playerLoseRadius) then
		targetPlayer = nil
	end
	if targetPlayer == nil then
		targetPlayer = findNearestPlayer(record)
	end
	setTargetPlayer(record, targetPlayer)

	if targetPlayer then
		record.targetingShield = false
		record.model:SetAttribute("TargetUserId", targetPlayer.UserId)
		return
	end

	local shieldDistance = getShieldSurfaceDistance(record.root.Position)
	if not record.canTargetShield then
		record.targetingShield = false
	elseif record.generatorFocusCommitted or record.forceShieldTarget then
		record.targetingShield = true
	elseif not ShieldGenerator.IsActive() then
		record.targetingShield = false
	elseif record.targetingShield then
		record.targetingShield = shieldDistance <= record.definition.shieldLoseRadius
	else
		record.targetingShield = shieldDistance <= record.definition.shieldAcquireRadius
	end
	record.model:SetAttribute("TargetUserId", 0)
end

local function projectToGround(record: EnemyRecord, position: Vector3): Vector3
	local origin = position + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS
	local result = Workspace:Raycast(origin, -Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS, groundRaycastParams)
	return if result then result.Position else position
end

local function getBehaviorDirection(record: EnemyRecord, angleOffsetDegrees: number?): Vector3
	local angle = record.behaviorAngleRadians + math.rad(angleOffsetDegrees or 0)
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

local function isMeleeLeaseEligible(record: EnemyRecord, player: Player, now: number): boolean
	return record.definition.attackMode == "Melee"
		and not record.dead
		and record.root.Parent ~= nil
		and isLivingRunPlayer(player)
		and record.targetPlayer == player
		and not record.attackingShield
		and now >= record.knockbackUntil
end

local function getHorizontalDistanceSquared(from: Vector3, to: Vector3): number
	local deltaX = from.X - to.X
	local deltaZ = from.Z - to.Z
	return deltaX * deltaX + deltaZ * deltaZ
end

local function hasValidMeleeLease(record: EnemyRecord, player: Player, now: number): boolean
	return EnemyCoordinationRules.IsMeleeLeaseValid(
		isMeleeLeaseEligible(record, player, now),
		record.innerSlotPlayer == player,
		record.attacking,
		now,
		record.innerSlotLeaseUntil
	)
end

local function clearInvalidMeleeLeases(now: number)
	for _, other in recordsByModel do
		local leasePlayer = other.innerSlotPlayer
		if leasePlayer ~= nil and not hasValidMeleeLease(other, leasePlayer, now) then
			releaseMeleeInnerSlot(other)
		end
	end
end

local function hasMeleeInnerSlot(record: EnemyRecord, player: Player, targetRoot: BasePart, now: number): boolean
	clearInvalidMeleeLeases(now)
	if hasValidMeleeLease(record, player, now) then
		return true
	end
	if not isMeleeLeaseEligible(record, player, now) then
		releaseMeleeInnerSlot(record)
		return false
	end

	local activeLeaseCount = 0
	for _, other in recordsByModel do
		if hasValidMeleeLease(other, player, now) then
			activeLeaseCount += 1
		end
	end

	local rank = 1
	local distanceSquared = getHorizontalDistanceSquared(record.root.Position, targetRoot.Position)
	for _, other in recordsByModel do
		if
			other == record
			or not isMeleeLeaseEligible(other, player, now)
			or hasValidMeleeLease(other, player, now)
		then
			continue
		end
		local otherDistanceSquared = getHorizontalDistanceSquared(other.root.Position, targetRoot.Position)
		if
			otherDistanceSquared < distanceSquared
			or (otherDistanceSquared == distanceSquared and other.behaviorIndex < record.behaviorIndex)
		then
			rank += 1
		end
	end
	if not EnemyCoordinationRules.CanAcquireMeleeLease(activeLeaseCount, rank, COORDINATION.MAX_PLAYER_ATTACKERS) then
		return false
	end
	record.innerSlotPlayer = player
	record.innerSlotLeaseUntil = now + COORDINATION.MELEE_SLOT_LEASE_SECONDS
	return true
end

local function getSeparationOffset(record: EnemyRecord): Vector3
	local combined = Vector3.zero
	for _, other in recordsByModel do
		if other == record or other.dead or other.root.Parent == nil then
			continue
		end
		local offset = record.root.Position - other.root.Position
		local horizontal = Vector3.new(offset.X, 0, offset.Z)
		local distance = horizontal.Magnitude
		if distance >= COORDINATION.SEPARATION_RADIUS_STUDS then
			continue
		end
		local direction = if distance > ZERO_VECTOR_EPSILON then horizontal.Unit else getBehaviorDirection(record)
		local weight = 1 - distance / COORDINATION.SEPARATION_RADIUS_STUDS
		combined += direction * weight * COORDINATION.SEPARATION_MAX_OFFSET_STUDS
	end
	if combined.Magnitude <= ZERO_VECTOR_EPSILON then
		return Vector3.zero
	end
	return combined.Unit * math.min(COORDINATION.SEPARATION_MAX_OFFSET_STUDS, combined.Magnitude)
end

local function getPlayerEngagementGoal(record: EnemyRecord, targetRoot: BasePart, forceOuterRing: boolean): Vector3
	local radius = COORDINATION.INNER_RING_RADIUS_STUDS
	if forceOuterRing then
		radius = COORDINATION.OUTER_RING_MIN_RADIUS_STUDS
			+ (COORDINATION.OUTER_RING_MAX_RADIUS_STUDS - COORDINATION.OUTER_RING_MIN_RADIUS_STUDS)
				* record.behaviorPhase
	end
	local angleOffset = if forceOuterRing then record.repositionDirection * COORDINATION.REPOSITION_ANGLE_DEGREES else 0
	local goal = targetRoot.Position + getBehaviorDirection(record, angleOffset) * radius
	return projectToGround(record, goal + getSeparationOffset(record))
end

local function getRangedEngagementGoal(record: EnemyRecord, targetRoot: BasePart, angleAwayFromTarget: boolean): Vector3
	local definition = record.definition
	if definition.attackMode ~= "Projectile" then
		return targetRoot.Position
	end
	local offset = record.root.Position - targetRoot.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	local away = if horizontal.Magnitude > ZERO_VECTOR_EPSILON then horizontal.Unit else getBehaviorDirection(record)
	if angleAwayFromTarget then
		local angle = math.rad(record.repositionDirection * COORDINATION.REPOSITION_ANGLE_DEGREES)
		away = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(away)
	end
	local goal = targetRoot.Position + away * definition.preferredDistance
	return projectToGround(record, goal + getSeparationOffset(record))
end

local function getShieldApproachPoint(record: EnemyRecord, repositioning: boolean?): Vector3
	local center = ShieldGenerator.GetShieldCenter()
	local offset = record.spawnCFrame.Position - center
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	if horizontal.Magnitude <= ZERO_VECTOR_EPSILON then
		horizontal = getBehaviorDirection(record)
	end
	local verticalOffset = math.clamp(
		record.root.Position.Y - center.Y,
		-ShieldGenerator.GetShieldRadius(),
		ShieldGenerator.GetShieldRadius()
	)
	local horizontalRadius = math.sqrt(math.max(0, ShieldGenerator.GetShieldRadius() ^ 2 - verticalOffset ^ 2))
	local repositionDistance = if repositioning then COORDINATION.SHIELD_REPOSITION_DISTANCE_STUDS else 0
	local definition = record.definition
	local baseStandOff = if definition.attackMode == "Projectile"
		then definition.preferredDistance
		else math.max(1, definition.attackRange * 0.65)
	local standOff = baseStandOff + repositionDistance
	local tangent = Vector3.new(-horizontal.Z, 0, horizontal.X).Unit
	local centeredSlot = ((record.behaviorIndex - 1) % COORDINATION.SHIELD_SLOT_COUNT)
		- (COORDINATION.SHIELD_SLOT_COUNT - 1) / 2
	local tangentOffset = centeredSlot * COORDINATION.SHIELD_SLOT_SPACING_STUDS
		+ repositionDistance * record.repositionDirection
	local point = center + horizontal.Unit * (horizontalRadius + standOff) + tangent * tangentOffset
	return projectToGround(record, point + getSeparationOffset(record))
end

local function refreshAttackLineOfSightFilter(record: EnemyRecord)
	local runtimeContainer = record.model.Parent
	lineOfSightParams.FilterDescendantsInstances = if runtimeContainer and runtimeContainer:IsA("Folder")
		then { runtimeContainer }
		else { record.model }
end

local function addRangedFilterInstance(filter: { Instance }, instance: Instance?)
	if instance then
		table.insert(filter, instance)
	end
end

local function ensureRangedLineOfSightFilter(record: EnemyRecord)
	if rangedLineOfSightFilterReady then
		return
	end

	local filter: { Instance } = {}
	local runtime = Workspace:FindFirstChild(RUNTIME_FOLDER_NAME)
	local enemyContainer = if runtime then runtime:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME) else nil
	addRangedFilterInstance(filter, enemyContainer or record.model)
	if runtime then
		addRangedFilterInstance(filter, runtime:FindFirstChild(ASTRONAUT_FOLDER_NAME))
		addRangedFilterInstance(filter, runtime:FindFirstChild(RANGED_WEAPON_CONFIG.PROJECTILE_FOLDER_NAME))
		addRangedFilterInstance(filter, runtime:FindFirstChild(CONFIG.PROJECTILES.RUNTIME_FOLDER_NAME))
	end
	addRangedFilterInstance(filter, WorldItemSystem.GetWorldItemsContainer())
	rangedLineOfSightParams.FilterDescendantsInstances = filter
	rangedLineOfSightParams.CollisionGroup = CONFIG.PROJECTILES.COLLISION_GROUP_NAME
	-- EnemyFactory creates the shared enemy container before any record can perform a ranged check.
	-- Keep the fallback uncached only for defensive compatibility with an externally parented test rig.
	rangedLineOfSightFilterReady = enemyContainer ~= nil
end

local function getHitPlayer(instance: Instance): Player?
	local current: Instance? = instance
	while current and current ~= Workspace do
		if current:IsA("Model") then
			local player = Players:GetPlayerFromCharacter(current)
			if player then
				return player
			end
		end
		current = current.Parent
	end
	return nil
end

local function getMuzzleWorldPosition(record: EnemyRecord): Vector3?
	local muzzle = record.muzzle
	if muzzle == nil or not muzzle:IsDescendantOf(record.model) then
		return nil
	end
	local parent = muzzle.Parent
	if parent and (parent:IsA("BasePart") or parent:IsA("Bone")) then
		return muzzle.WorldPosition
	end
	if parent and parent:IsA("Tool") then
		local handle = parent:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return (handle.CFrame * muzzle.CFrame).Position
		end
	end
	return nil
end

local function hasRangedMuzzleClearance(record: EnemyRecord, muzzlePosition: Vector3, radius: number): boolean
	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local displacement = muzzlePosition - origin
	if displacement.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	ensureRangedLineOfSightFilter(record)
	return Workspace:Spherecast(origin, radius, displacement, rangedLineOfSightParams) == nil
end

local function hasRangedAttackPath(record: EnemyRecord, origin: Vector3, displacement: Vector3, radius: number): boolean
	if displacement.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	ensureRangedLineOfSightFilter(record)
	local result = Workspace:Spherecast(origin, radius, displacement, rangedLineOfSightParams)
	if result == nil then
		return true
	end
	local hitPlayer = getHitPlayer(result.Instance)
	return hitPlayer ~= nil and isLivingRunPlayer(hitPlayer)
end

local function canAttackShield(record: EnemyRecord): boolean
	if record.canTargetShield then
		return true
	end
	local targetPlayer = record.targetPlayer
	return targetPlayer ~= nil
		and record.provokedPlayer == targetPlayer
		and os.clock() < record.provokedUntil
		and isLivingRunPlayer(targetPlayer)
end

local function canHitShield(record: EnemyRecord): boolean
	if not canAttackShield(record) or not ShieldGenerator.IsActive() then
		return false
	end
	local center = ShieldGenerator.GetShieldCenter()
	local offset = record.root.Position - center
	if offset.Magnitude <= ZERO_VECTOR_EPSILON then
		return false
	end
	local surfacePoint = center + offset.Unit * ShieldGenerator.GetShieldRadius()
	if
		(surfacePoint - record.root.Position).Magnitude
		> record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
	then
		return false
	end
	local definition = record.definition
	if definition.attackMode == "Projectile" then
		local muzzlePosition = getMuzzleWorldPosition(record)
		local weapon = RangedWeaponCatalog.Get(definition.projectileWeaponId)
		if
			muzzlePosition == nil
			or weapon == nil
			or not hasRangedMuzzleClearance(record, muzzlePosition, weapon.projectileRadiusStuds)
		then
			return false
		end
		return hasRangedAttackPath(record, muzzlePosition, surfacePoint - muzzlePosition, weapon.projectileRadiusStuds)
	end
	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local direction = surfacePoint - origin
	if direction.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	refreshAttackLineOfSightFilter(record)
	return Workspace:Raycast(origin, direction, lineOfSightParams) == nil
end

local function cancelPath(record: EnemyRecord)
	invalidatePath(record)
	if not record.dead then
		record.humanoid:MoveTo(record.root.Position)
	end
end

local function clearKnockbackVelocity(record: EnemyRecord)
	local velocity = record.knockbackVelocity
	record.knockbackVelocity = nil
	if velocity and velocity.Parent then
		velocity:Destroy()
	end
end

local function flashDamage(record: EnemyRecord)
	record.hitFlashRevision += 1
	local revision = record.hitFlashRevision
	local highlight = record.damageFlash
	if highlight.Parent == nil then
		return
	end
	highlight.Enabled = true
	task.delay(HIT_REACTION.FLASH_DURATION_SECONDS, function()
		if record.hitFlashRevision == revision and highlight:IsDescendantOf(game) then
			highlight.Enabled = false
		end
	end)
end

local function releaseAttackFacing(record: EnemyRecord)
	record.attackCommittedDirection = nil
	record.attackFacingLocked = false
	if not record.knockbackControlActive and not record.dead then
		record.humanoid.AutoRotate = record.autoRotateBeforeKnockback
	end
end

local function applyKnockback(record: EnemyRecord, sourcePlayer: Player)
	local sourceRoot = getPlayerRoot(sourcePlayer)
	if sourceRoot == nil or record.root.Anchored or record.root.Parent == nil then
		return
	end

	local offset = record.root.Position - sourceRoot.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	if horizontal.Magnitude <= ZERO_VECTOR_EPSILON then
		local look = sourceRoot.CFrame.LookVector
		horizontal = Vector3.new(look.X, 0, look.Z)
	end
	if horizontal.Magnitude <= ZERO_VECTOR_EPSILON then
		return
	end
	local now = os.clock()
	if not EnemyCombatRules.CanApplyFullReaction(now, record.nextFullReactionAt) then
		return
	end
	record.nextFullReactionAt = now + HIT_REACTION.FULL_REACTION_COOLDOWN_SECONDS
	releaseMeleeInnerSlot(record)
	resetMovementRecovery(record, now)

	invalidatePath(record)
	record.humanoid:Move(Vector3.zero, false)

	record.nextAttackAt = math.max(record.nextAttackAt, now + HIT_REACTION.CONTROL_LOCK_SECONDS)
	record.repositionUntil = now
	if not record.knockbackControlActive then
		if not record.attackFacingLocked then
			record.autoRotateBeforeKnockback = record.humanoid.AutoRotate
		end
		record.knockbackControlActive = true
	end
	record.attacking = false
	record.attackingShield = false
	record.attackTargetPlayer = nil
	record.attackRevision += 1
	stopTrack(record.animations.attack)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	releaseAttackFacing(record)
	record.knockbackRevision += 1
	local knockbackRevision = record.knockbackRevision
	record.knockbackUntil = now + HIT_REACTION.CONTROL_LOCK_SECONDS
	setState(record, "Staggered")

	record.humanoid.AutoRotate = false
	record.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	clearKnockbackVelocity(record)
	local horizontalSpeed = HIT_REACTION.KNOCKBACK_DISTANCE_STUDS / HIT_REACTION.KNOCKBACK_FORCE_SECONDS
	local horizontalVelocity = horizontal.Unit * horizontalSpeed
	local currentVelocity = record.root.AssemblyLinearVelocity
	local upwardVelocity = math.max(currentVelocity.Y, HIT_REACTION.KNOCKBACK_UPWARD_SPEED)
	record.root:ApplyImpulse(Vector3.yAxis * (upwardVelocity - currentVelocity.Y) * record.root.AssemblyMass)

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = KNOCKBACK_VELOCITY_NAME
	velocity.Attachment0 = record.knockbackAttachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.new(horizontalVelocity.X, horizontalVelocity.Z)
	velocity.ForceLimitsEnabled = false
	velocity.Parent = record.root
	record.knockbackVelocity = velocity
	task.delay(HIT_REACTION.KNOCKBACK_FORCE_SECONDS, function()
		if record.knockbackVelocity == velocity then
			record.knockbackVelocity = nil
		end
		velocity:Destroy()
	end)

	task.delay(HIT_REACTION.CONTROL_LOCK_SECONDS, function()
		if
			recordsByModel[record.model] == record
			and not record.dead
			and record.knockbackRevision == knockbackRevision
		then
			record.knockbackControlActive = false
			if not record.attackFacingLocked then
				record.humanoid.AutoRotate = record.autoRotateBeforeKnockback
			end
		end
	end)
end

local function waitForWaypoint(record: EnemyRecord, revision: number, position: Vector3): boolean
	local startedAt = os.clock()
	while
		recordsByModel[record.model] == record
		and not record.dead
		and record.pathRevision == revision
		and os.clock() - startedAt < CONFIG.WAYPOINT_TIMEOUT_SECONDS
	do
		if (record.root.Position - position).Magnitude <= CONFIG.WAYPOINT_REACHED_DISTANCE_STUDS then
			return true
		end
		task.wait(0.05)
	end
	return false
end

local function beginPath(record: EnemyRecord, goal: Vector3)
	local now = os.clock()
	local previousGoal = record.lastPathGoal
	if record.pathComputing then
		return
	end
	if
		record.pathRunning
		and previousGoal
		and (previousGoal - goal).Magnitude < CONFIG.PATH_GOAL_MOVE_THRESHOLD_STUDS
	then
		return
	end
	if now - record.lastPathAt < CONFIG.PATH_RECOMPUTE_SECONDS then
		return
	end

	record.pathComputing = true
	record.lastPathAt = now
	record.lastPathGoal = goal
	local requestRevision = record.pathRevision

	task.spawn(function()
		local costs = {
			[PATH_LABEL] = if ShieldGenerator.IsActive() then math.huge else 1,
		}
		local path = PathfindingService:CreatePath({
			AgentRadius = record.definition.agentRadius,
			AgentHeight = record.definition.agentHeight,
			AgentCanJump = record.definition.agentCanJump,
			AgentCanClimb = record.definition.agentCanClimb,
			WaypointSpacing = record.definition.waypointSpacing,
			Costs = costs,
		})
		local succeeded = pcall(function()
			path:ComputeAsync(record.root.Position, goal)
		end)
		if recordsByModel[record.model] ~= record or record.dead or record.pathRevision ~= requestRevision then
			return
		end
		record.pathComputing = false
		if not succeeded or path.Status ~= Enum.PathStatus.Success then
			if not record.pathRunning then
				record.lastPathAt = os.clock() - CONFIG.PATH_RECOMPUTE_SECONDS + PATH_RETRY_SECONDS
			end
			return
		end

		record.pathRevision += 1
		local revision = record.pathRevision
		record.pathRunning = true
		local blocked = false
		local completed = true
		local activeWaypointIndex = 2
		local blockedConnection = path.Blocked:Connect(function(index)
			if index >= activeWaypointIndex and record.pathRevision == revision then
				blocked = true
				completed = false
				invalidatePath(record)
				record.lastPathAt = os.clock() - CONFIG.PATH_RECOMPUTE_SECONDS + PATH_RETRY_SECONDS
			end
		end)
		local waypoints = path:GetWaypoints()
		for index = 2, #waypoints do
			activeWaypointIndex = index
			if blocked or record.pathRevision ~= revision or record.dead then
				completed = false
				break
			end
			local waypoint = waypoints[index]
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				record.humanoid.Jump = true
			end
			record.humanoid:MoveTo(waypoint.Position)
			if not waitForWaypoint(record, revision, waypoint.Position) then
				completed = false
				break
			end
		end
		blockedConnection:Disconnect()
		if record.pathRevision == revision then
			record.pathRunning = false
			if completed then
				record.lastPathAt = os.clock() - CONFIG.PATH_RECOMPUTE_SECONDS
			else
				record.lastPathAt = os.clock() - CONFIG.PATH_RECOMPUTE_SECONDS + PATH_RETRY_SECONDS
			end
		end
	end)
end

local function hasDirectMovementLine(record: EnemyRecord, goal: Vector3, targetModel: Model?): boolean
	local offset = goal - record.root.Position
	local horizontal = Vector3.new(offset.X, 0, offset.Z)
	if horizontal.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	local result = Workspace:Raycast(record.root.Position, horizontal, directMovementParams)
	return result == nil or (targetModel ~= nil and result.Instance:IsDescendantOf(targetModel))
end

local function updateMovementRecovery(record: EnemyRecord, goal: Vector3): boolean
	local now = os.clock()
	local expectedMovement = getHorizontalDistanceSquared(record.root.Position, goal)
		>= STUCK_RECOVERY.EXPECTED_MOVE_DISTANCE_STUDS ^ 2
	local horizontalProgress =
		math.sqrt(getHorizontalDistanceSquared(record.root.Position, record.movementSamplePosition))
	local sampled, nextStage = EnemyStuckRules.AdvanceRecoveryStage(
		expectedMovement,
		now - record.movementSampleAt,
		horizontalProgress,
		STUCK_RECOVERY.SAMPLE_SECONDS,
		STUCK_RECOVERY.MIN_PROGRESS_STUDS,
		record.stuckRecoveryStage,
		STUCK_RECOVERY.MAX_STAGE
	)
	if not sampled then
		return record.stuckRecoveryStage > 0
	end

	local previousStage = record.stuckRecoveryStage
	record.movementSamplePosition = record.root.Position
	record.movementSampleAt = now
	record.stuckRecoveryStage = nextStage
	if nextStage == 0 then
		return false
	end

	local advanced = nextStage > previousStage
	if advanced or nextStage == STUCK_RECOVERY.MAX_STAGE then
		invalidatePath(record)
		record.lastPathAt = now - CONFIG.PATH_RECOMPUTE_SECONDS
		if nextStage >= STUCK_RECOVERY.JUMP_STAGE then
			if previousStage < STUCK_RECOVERY.JUMP_STAGE then
				record.repositionDirection *= -1
			end
			record.humanoid.Jump = true
		end
	end
	return true
end

local function moveToward(record: EnemyRecord, goal: Vector3, targetModel: Model?)
	if updateMovementRecovery(record, goal) then
		beginPath(record, goal)
		return
	end
	if hasDirectMovementLine(record, goal, targetModel) then
		if record.pathRunning or record.pathComputing then
			invalidatePath(record)
		end
		record.humanoid:MoveTo(goal)
		return
	end
	beginPath(record, goal)
end

local function facePosition(record: EnemyRecord, position: Vector3)
	local flatTarget = Vector3.new(position.X, record.root.Position.Y, position.Z)
	if (flatTarget - record.root.Position).Magnitude <= ZERO_VECTOR_EPSILON then
		return
	end
	record.root.CFrame = CFrame.lookAt(record.root.Position, flatTarget)
end

local function faceDirection(record: EnemyRecord, direction: Vector3)
	local horizontal = Vector3.new(direction.X, 0, direction.Z)
	if horizontal.Magnitude > ZERO_VECTOR_EPSILON then
		facePosition(record, record.root.Position + horizontal)
	end
end

local function commitAttackFacing(record: EnemyRecord, targetPosition: Vector3)
	if not record.attackFacingLocked and not record.knockbackControlActive then
		record.autoRotateBeforeKnockback = record.humanoid.AutoRotate
	end
	facePosition(record, targetPosition)
	local origin = if record.definition.attackMode == "Projectile"
		then getMuzzleWorldPosition(record) or record.root.Position
		else record.root.Position
	local direction = targetPosition - origin
	record.attackCommittedDirection = if direction.Magnitude > ZERO_VECTOR_EPSILON then direction.Unit else nil
	record.attackFacingLocked = true
	record.humanoid.AutoRotate = false
end

local function applyCommittedFacing(record: EnemyRecord)
	local committedDirection = record.attackCommittedDirection
	if committedDirection then
		faceDirection(record, committedDirection)
	end
end

local function isInsideAttackCone(record: EnemyRecord, targetPosition: Vector3): boolean
	local definition = record.definition
	if definition.attackMode ~= "Melee" then
		return false
	end
	local offset = targetPosition - record.root.Position
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	if horizontalOffset.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	local look = record.root.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	local halfAngle = math.rad(definition.attackConeDegrees / 2)
	return horizontalLook.Unit:Dot(horizontalOffset.Unit) >= math.cos(halfAngle)
end

local function isActiveProvokedTarget(record: EnemyRecord, player: Player): boolean
	return record.provokedPlayer == player and os.clock() < record.provokedUntil
end

local function canHitPlayer(record: EnemyRecord, player: Player): Humanoid?
	if
		record.definition.attackMode ~= "Melee"
		or not isPlayerTargetValid(record, player, math.huge, isActiveProvokedTarget(record, player))
	then
		return nil
	end
	local character = player.Character
	local targetRoot = getPlayerRoot(player)
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character == nil or targetRoot == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	if
		(targetRoot.Position - record.root.Position).Magnitude
		> record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
	then
		return nil
	end
	if
		ShieldGenerator.IsPositionInsideActiveShield(targetRoot.Position)
		and not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
	then
		return nil
	end
	if not isInsideAttackCone(record, targetRoot.Position) then
		return nil
	end

	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local direction = targetRoot.Position - origin
	if direction.Magnitude <= ZERO_VECTOR_EPSILON then
		return humanoid
	end
	refreshAttackLineOfSightFilter(record)
	local result = Workspace:Raycast(
		origin,
		direction.Unit * (direction.Magnitude + CONFIG.ATTACK_LINE_OF_SIGHT_PADDING_STUDS),
		lineOfSightParams
	)
	return if result and result.Instance:IsDescendantOf(character) then humanoid else nil
end

local function canShootPlayer(record: EnemyRecord, player: Player, muzzlePosition: Vector3): BasePart?
	local definition = record.definition
	if
		definition.attackMode ~= "Projectile"
		or not isPlayerTargetValid(record, player, math.huge, isActiveProvokedTarget(record, player))
	then
		return nil
	end
	local character = player.Character
	local targetRoot = getPlayerRoot(player)
	if character == nil or targetRoot == nil then
		return nil
	end
	if
		(targetRoot.Position - record.root.Position).Magnitude
		> definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
	then
		return nil
	end
	if
		ShieldGenerator.IsPositionInsideActiveShield(targetRoot.Position)
		and not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
	then
		return nil
	end
	local weapon = RangedWeaponCatalog.Get(definition.projectileWeaponId)
	if weapon == nil or not hasRangedMuzzleClearance(record, muzzlePosition, weapon.projectileRadiusStuds) then
		return nil
	end
	local direction = targetRoot.Position - muzzlePosition
	return if hasRangedAttackPath(record, muzzlePosition, direction, weapon.projectileRadiusStuds)
		then targetRoot
		else nil
end

local function hasAttackSlot(record: EnemyRecord, player: Player?, attackShield: boolean, now: number): boolean
	local meleeAttackers = 0
	local rangedAttackers = 0
	local shieldAttackers = 0
	for _, other in recordsByModel do
		if other == record or other.dead or not other.attacking then
			continue
		end
		if attackShield then
			if other.attackingShield then
				shieldAttackers += 1
			end
		elseif player and not other.attackingShield and other.attackTargetPlayer == player then
			if other.definition.attackMode == "Projectile" then
				rangedAttackers += 1
			else
				meleeAttackers += 1
			end
		end
	end
	if attackShield then
		return shieldAttackers < COORDINATION.MAX_SHIELD_ATTACKERS
			and now - lastShieldAttackStartedAt >= COORDINATION.SHIELD_ATTACK_START_SPACING_SECONDS
	end
	if player == nil then
		return false
	end
	return EnemyCoordinationRules.CanStartPlayerAttack(
		record.definition.attackMode,
		meleeAttackers,
		rangedAttackers,
		now,
		lastAnyPlayerAttackStartedAt[player] or -math.huge,
		lastPlayerAttackStartedAt[player] or -math.huge,
		lastRangedPlayerAttackStartedAt[player] or -math.huge,
		COORDINATION.MAX_PLAYER_ATTACKERS,
		COORDINATION.MAX_RANGED_ATTACKERS,
		COORDINATION.MAX_TOTAL_PLAYER_ATTACKERS,
		COORDINATION.ANY_ATTACK_START_SPACING_SECONDS,
		COORDINATION.PLAYER_ATTACK_START_SPACING_SECONDS,
		COORDINATION.RANGED_ATTACK_START_SPACING_SECONDS
	)
end

local function finishAttack(record: EnemyRecord, revision: number, shouldReposition: boolean)
	if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
		return
	end
	record.attacking = false
	record.attackingShield = false
	record.attackTargetPlayer = nil
	releaseAttackFacing(record)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	if shouldReposition then
		record.repositionUntil = os.clock() + COORDINATION.REPOSITION_SECONDS
		setState(record, "Repositioning")
	end
end

local function prepareAttack(record: EnemyRecord, player: Player?, attackShield: boolean): (number?, number?)
	local now = os.clock()
	if
		(attackShield and not canAttackShield(record))
		or record.attacking
		or now < record.nextAttackAt
		or not hasAttackSlot(record, player, attackShield, now)
	then
		return nil, nil
	end
	if attackShield then
		releaseMeleeInnerSlot(record)
		lastShieldAttackStartedAt = now
	elseif player then
		lastAnyPlayerAttackStartedAt[player] = now
		if record.definition.attackMode == "Projectile" then
			lastRangedPlayerAttackStartedAt[player] = now
		else
			lastPlayerAttackStartedAt[player] = now
		end
	end
	record.attacking = true
	record.attackingShield = attackShield
	record.attackTargetPlayer = if attackShield then nil else player
	local attackInterval = math.max(
		record.definition.attackCooldownSeconds + record.attackCadenceOffsetSeconds,
		record.definition.attackWindupSeconds + record.definition.attackRecoverySeconds
	)
	record.nextAttackAt = now + attackInterval
	record.attackRevision += 1
	local revision = record.attackRevision
	cancelPath(record)
	resetMovementRecovery(record, now)
	setState(record, "Windup")
	setAttackTrail(record, false)
	playOptionalSound(record, PRESENTATION.WINDUP_SOUND_NAME, nil)
	emitOptionalParticles(record, PRESENTATION.WINDUP_PARTICLE_NAME, PRESENTATION.WINDUP_EMIT_COUNT)

	local targetPosition = if attackShield
		then ShieldGenerator.GetShieldCenter()
		else if player then (getPlayerRoot(player) or record.root).Position else record.root.Position
	commitAttackFacing(record, targetPosition)
	return revision, now
end

local function beginMeleeAttack(record: EnemyRecord, player: Player?, attackShield: boolean): boolean
	local definition = record.definition
	if definition.attackMode ~= "Melee" then
		return false
	end
	local revision, startedAt = prepareAttack(record, player, attackShield)
	if revision == nil or startedAt == nil then
		return false
	end
	local attackTrack = record.animations.attack
	local strikeResolved = false
	local earliestStrikeAt = startedAt + definition.attackWindupSeconds
	task.delay(definition.attackWindupSeconds, function()
		if
			recordsByModel[record.model] == record
			and not record.dead
			and record.attacking
			and record.attackRevision == revision
		then
			setAttackTrail(record, true)
		end
	end)
	local function resolveStrike()
		if strikeResolved then
			return
		end
		strikeResolved = true
		disconnectAttackMarker(record)
		if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
			return
		end
		if not RunState.IsActive() then
			finishAttack(record, revision, false)
			return
		end
		setState(record, "Striking")
		setAttackTrail(record, true)
		task.delay(PRESENTATION.SWING_TRAIL_DURATION_SECONDS, function()
			if recordsByModel[record.model] == record and record.attackRevision == revision then
				setAttackTrail(record, false)
			end
		end)
		playOptionalSound(record, PRESENTATION.SWING_SOUND_NAME, PRESENTATION.SWING_SOUND_FALLBACK_NAME)
		applyCommittedFacing(record)
		if attackShield then
			if canHitShield(record) then
				ShieldGenerator.DamageShield(record.definition.shieldDamageRawUnits)
			end
		elseif player then
			local targetHumanoid = canHitPlayer(record, player)
			if targetHumanoid and RunState.CanPlayerTakeDamage(player) then
				local healthBefore = targetHumanoid.Health
				targetHumanoid:TakeDamage(record.definition.attackDamage * record.damageMultiplier)
				if targetHumanoid.Health < healthBefore and player.Parent == Players then
					Packets.CombatDamageFeedback.sendTo({
						sourcePosition = record.root.Position,
						kind = Network.CombatDamageKind.Melee,
					}, player)
				end
			end
		end
		if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
			return
		end
		setState(record, "Recovering")
		task.delay(definition.attackRecoverySeconds, function()
			finishAttack(record, revision, true)
		end)
	end
	if attackTrack then
		disconnectAttackMarker(record)
		if definition.attackAnimationMarker ~= "" then
			record.attackMarkerConnection = attackTrack
				:GetMarkerReachedSignal(definition.attackAnimationMarker)
				:Connect(function()
					local remainingWindup = earliestStrikeAt - os.clock()
					if remainingWindup > 0 then
						task.delay(remainingWindup, resolveStrike)
					else
						resolveStrike()
					end
				end)
		end
		attackTrack:Play(0.08)
	end
	task.delay(definition.attackWindupSeconds + PRESENTATION.ATTACK_MARKER_FALLBACK_GRACE_SECONDS, resolveStrike)
	return true
end

local function beginProjectileAttack(record: EnemyRecord, player: Player?, attackShield: boolean): boolean
	local definition = record.definition
	if definition.attackMode ~= "Projectile" or record.muzzle == nil then
		return false
	end
	local revision, startedAt = prepareAttack(record, player, attackShield)
	if revision == nil or startedAt == nil then
		return false
	end
	local attackTrack = record.animations.attack
	local shotResolved = false
	local earliestShotAt = startedAt + definition.attackWindupSeconds
	local function resolveShot()
		if shotResolved then
			return
		end
		shotResolved = true
		disconnectAttackMarker(record)
		if
			recordsByModel[record.model] ~= record
			or record.dead
			or not record.attacking
			or record.attackRevision ~= revision
		then
			return
		end
		if not RunState.IsActive() then
			finishAttack(record, revision, false)
			return
		end
		local muzzlePosition = getMuzzleWorldPosition(record)
		if muzzlePosition == nil then
			finishAttack(record, revision, false)
			return
		end

		local targetPosition: Vector3? = nil
		if attackShield then
			if canHitShield(record) then
				targetPosition = ShieldGenerator.GetShieldCenter()
			end
		elseif player then
			local targetRoot = canShootPlayer(record, player, muzzlePosition)
			if targetRoot then
				targetPosition = targetRoot.Position
			end
		end
		if targetPosition == nil then
			finishAttack(record, revision, false)
			return
		end

		local desiredDirection = targetPosition - muzzlePosition
		local direction = if record.attackCommittedDirection
			then EnemyCombatRules.ClampAimDirection(
				record.attackCommittedDirection,
				desiredDirection,
				definition.finalAimCorrectionDegrees
			)
			else if desiredDirection.Magnitude > ZERO_VECTOR_EPSILON then desiredDirection.Unit else nil
		if direction then
			faceDirection(record, direction)
			muzzlePosition = getMuzzleWorldPosition(record) or muzzlePosition
			setState(record, "Firing")
			playOptionalSound(record, PRESENTATION.SWING_SOUND_NAME, PRESENTATION.SWING_SOUND_FALLBACK_NAME)
			EnemyProjectileSystem.Fire({
				source = record.model,
				weaponId = definition.projectileWeaponId,
				origin = muzzlePosition,
				direction = direction,
				damage = definition.attackDamage * record.damageMultiplier,
				shieldDamageRawUnits = definition.shieldDamageRawUnits,
				speedStudsPerSecond = definition.projectileSpeedStudsPerSecond,
				maxDistanceStuds = definition.projectileMaxDistanceStuds,
			})
		end
		if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
			return
		end
		setState(record, "Recovering")
		task.delay(definition.attackRecoverySeconds, function()
			finishAttack(record, revision, false)
		end)
	end
	if attackTrack then
		disconnectAttackMarker(record)
		if definition.attackAnimationMarker ~= "" then
			record.attackMarkerConnection = attackTrack
				:GetMarkerReachedSignal(definition.attackAnimationMarker)
				:Connect(function()
					local remainingWindup = earliestShotAt - os.clock()
					if remainingWindup > 0 then
						task.delay(remainingWindup, resolveShot)
					else
						resolveShot()
					end
				end)
		end
		attackTrack:Play(0.08)
	end
	local fallbackGrace = if attackTrack and definition.attackAnimationMarker ~= ""
		then PRESENTATION.ATTACK_MARKER_FALLBACK_GRACE_SECONDS
		else 0
	task.delay(definition.attackWindupSeconds + fallbackGrace, resolveShot)
	return true
end

local function beginAttack(record: EnemyRecord, player: Player?, attackShield: boolean): boolean
	if record.definition.attackMode == "Projectile" then
		return beginProjectileAttack(record, player, attackShield)
	end
	return beginMeleeAttack(record, player, attackShield)
end

local function getRandomWanderPoint(record: EnemyRecord): Vector3
	local angle = math.random() * math.pi * 2
	local distance = math.sqrt(math.random()) * record.definition.wanderRadius
	local offset = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	return projectToGround(record, record.spawnCFrame.Position + offset)
end

local function scheduleNextWander(record: EnemyRecord)
	local minimum = record.definition.wanderPauseMinSeconds
	local maximum = record.definition.wanderPauseMaxSeconds
	record.nextWanderAt = os.clock() + minimum + math.random() * (maximum - minimum)
end

local function isPlayerProtectedByShield(player: Player): boolean
	local root = getPlayerRoot(player)
	return root ~= nil and ShieldGenerator.IsPositionInsideActiveShield(root.Position)
end

local function updateAliveRecord(record: EnemyRecord)
	if not RunState.IsActive() then
		cancelPath(record)
		if record.attacking then
			record.attacking = false
			record.attackingShield = false
			record.attackTargetPlayer = nil
			record.attackRevision += 1
			disconnectAttackMarker(record)
			setAttackTrail(record, false)
		end
		releaseAttackFacing(record)
		setTargetPlayer(record, nil)
		record.provokedPlayer = nil
		record.provokedUntil = -math.huge
		record.targetingShield = false
		record.model:SetAttribute("TargetUserId", 0)
		setState(record, "Idle")
		updateLocomotion(record)
		return
	end
	if os.clock() < record.knockbackUntil then
		setState(record, "Staggered")
		if record.attacking then
			updateLocomotion(record)
		else
			playExclusive(record, record.animations.idle)
		end
		return
	end
	if record.attacking then
		updateLocomotion(record)
		return
	end

	refreshTarget(record)
	local now = os.clock()
	local repositioning = now < record.repositionUntil
	local player = record.targetPlayer
	if player then
		local targetRoot = getPlayerRoot(player)
		if targetRoot == nil then
			setTargetPlayer(record, nil)
			return
		end
		if
			isPlayerProtectedByShield(player)
			and not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
		then
			releaseMeleeInnerSlot(record)
			local shieldDistance = getShieldSurfaceDistance(record.root.Position)
			if repositioning then
				setState(record, "RepositioningShield")
				moveToward(record, getShieldApproachPoint(record, true), nil)
			elseif shieldDistance <= record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS then
				if not beginAttack(record, player, true) then
					setState(record, "PressuringShield")
					moveToward(record, getShieldApproachPoint(record), nil)
				end
			else
				setState(record, "ChasingShield")
				moveToward(record, getShieldApproachPoint(record), nil)
			end
		else
			local definition = record.definition
			local targetDistance = (targetRoot.Position - record.root.Position).Magnitude
			if definition.attackMode == "Projectile" then
				local muzzlePosition = getMuzzleWorldPosition(record)
				local hasShot = muzzlePosition ~= nil and canShootPlayer(record, player, muzzlePosition) ~= nil
				if targetDistance < definition.retreatDistance then
					setState(record, "Repositioning")
					moveToward(record, getRangedEngagementGoal(record, targetRoot, true), player.Character)
				elseif targetDistance > definition.attackRange then
					setState(record, "Chasing")
					moveToward(record, getRangedEngagementGoal(record, targetRoot, false), player.Character)
				elseif hasShot then
					if not beginAttack(record, player, false) then
						setState(record, "Pressuring")
						if
							math.abs(targetDistance - definition.preferredDistance)
							> COORDINATION.RANGED_PREFERRED_DISTANCE_TOLERANCE_STUDS
						then
							moveToward(record, getRangedEngagementGoal(record, targetRoot, false), player.Character)
						else
							moveToward(record, record.root.Position, nil)
						end
					end
				else
					setState(record, "Repositioning")
					moveToward(record, getRangedEngagementGoal(record, targetRoot, true), player.Character)
				end
			else
				local hasInnerSlot = hasMeleeInnerSlot(record, player, targetRoot, now)
				if repositioning then
					setState(record, "Repositioning")
					moveToward(record, getPlayerEngagementGoal(record, targetRoot, true), player.Character)
				elseif hasInnerSlot and targetDistance <= definition.attackRange then
					if not beginAttack(record, player, false) then
						setState(record, "Pressuring")
						moveToward(record, getPlayerEngagementGoal(record, targetRoot, false), player.Character)
					end
				else
					setState(record, if hasInnerSlot then "Chasing" else "Pressuring")
					moveToward(record, getPlayerEngagementGoal(record, targetRoot, not hasInnerSlot), player.Character)
				end
			end
		end
		updateLocomotion(record)
		return
	end

	if record.targetingShield then
		local shieldActive = ShieldGenerator.IsActive()
		local insideActiveShield = shieldActive and ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
		if
			EnemyGeneratorFocusRules.CanMoveDirectlyToGenerator(
				record.generatorFocusCommitted,
				shieldActive,
				insideActiveShield,
				record.forceShieldTarget
			)
		then
			local generatorPosition = ShieldGenerator.GetShieldCenter()
			if
				record.generatorFocusCommitted
				and not record.generatorFocusArrived
				and EnemyGeneratorFocusRules.IsWithinStopRadius(
					record.root.Position,
					generatorPosition,
					GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS + GENERATOR_BREACH_FOCUS.ARRIVAL_TOLERANCE_STUDS
				)
			then
				record.generatorFocusArrived = true
				record.model:SetAttribute("GeneratorFocusArrived", true)
			end
			if
				EnemyGeneratorFocusRules.IsWithinStopRadius(
					record.root.Position,
					generatorPosition,
					GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS
				)
			then
				setState(record, "HoldingGenerator")
				if record.pathRunning or record.pathComputing then
					cancelPath(record)
				else
					record.humanoid:MoveTo(record.root.Position)
				end
				resetMovementRecovery(record, now)
			else
				setState(record, "ChasingGenerator")
				-- A center goal projects onto GeneratorCollision and makes pathfinding request jumps.
				-- Stop on the configured ground ring instead, which is already the arrival contract.
				local approachPosition = EnemyGeneratorFocusRules.GetApproachPosition(
					record.root.Position,
					generatorPosition,
					GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS
				)
				moveToward(record, projectToGround(record, approachPosition), nil)
			end
			updateLocomotion(record)
			return
		end

		if repositioning and shieldActive then
			setState(record, "RepositioningShield")
			moveToward(record, getShieldApproachPoint(record, true), nil)
		elseif
			shieldActive
			and getShieldSurfaceDistance(record.root.Position)
				<= record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
		then
			if not beginAttack(record, nil, true) then
				setState(record, "PressuringShield")
				moveToward(record, getShieldApproachPoint(record), nil)
			end
		else
			setState(record, "ChasingShield")
			local goal = if shieldActive
				then getShieldApproachPoint(record)
				else projectToGround(record, ShieldGenerator.GetShieldCenter())
			moveToward(record, goal, nil)
		end
		updateLocomotion(record)
		return
	end

	resetMovementRecovery(record, os.clock())
	local spawnPosition = record.spawnCFrame.Position
	if (record.root.Position - spawnPosition).Magnitude > record.definition.wanderRadius * 1.5 then
		setState(record, "Returning")
		beginPath(record, projectToGround(record, spawnPosition))
	elseif not record.pathRunning and os.clock() >= record.nextWanderAt then
		setState(record, "Wandering")
		beginPath(record, getRandomWanderPoint(record))
		scheduleNextWander(record)
	elseif not record.pathRunning then
		setState(record, "Idle")
	end
	updateLocomotion(record)
end

local function setCollisionGroup(model: Model, collisionGroup: string)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = collisionGroup
			local canSetOwnership = descendant:CanSetNetworkOwnership()
			if canSetOwnership then
				descendant:SetNetworkOwner(nil)
			end
		end
	end
end

local function cleanupRecord(record: EnemyRecord)
	if recordsByModel[record.model] ~= record then
		return
	end
	record.pathRevision += 1
	record.attackRevision += 1
	record.attacking = false
	record.attackingShield = false
	record.attackTargetPlayer = nil
	releaseMeleeInnerSlot(record)
	releaseAttackFacing(record)
	EnemyProjectileSystem.ClearSource(record.model)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	if record.healthConnection then
		record.healthConnection:Disconnect()
	end
	if record.deathConnection then
		record.deathConnection:Disconnect()
	end
	if record.destroyingConnection then
		record.destroyingConnection:Disconnect()
	end
	clearKnockbackVelocity(record)
	if record.knockbackAttachment.Parent then
		record.knockbackAttachment:Destroy()
	end
	stopAllAnimations(record)
	recordsByModel[record.model] = nil
	recordsById[record.id] = nil
end

local registerCorpse: (EnemyRecord, number?) -> boolean

local function restoreStoredCorpse(
	item: StoredItem,
	position: Vector3,
	context: SackSystem.RestoreContext,
	player: Player?
): BasePart?
	if item.kind ~= "EnemyCorpse" then
		return nil
	end
	local record = recordsById[item.corpseId]
	if
		record == nil
		or not record.dead
		or record.corpseState ~= "Stored"
		or record.model.Parent ~= getStoredCorpseFolder()
	then
		return nil
	end

	local offset = position - record.root.Position
	if context == "Drop" then
		if player == nil then
			return nil
		end
		local resolved = WorldItemSystem.ResolveModelDropOffset(player, record.model)
		if resolved == nil then
			return nil
		end
		offset = resolved
	elseif context == "Feed" and player == nil then
		return nil
	end
	record.model:TranslateBy(offset)
	record.model.Parent = WorldItemSystem.GetWorldItemsContainer()
	record.corpseState = "World"
	setCollisionGroup(record.model, CORPSE_COLLISION_GROUP)
	if registerCorpse(record, item.fuelValue) then
		if context ~= "Spill" then
			WorldItemSystem.SetLastInteractor(record.root, player)
		end
		return record.root
	end

	record.corpseState = "Stored"
	record.model.Parent = getStoredCorpseFolder()
	return nil
end

registerCorpse = function(record: EnemyRecord, fuelValueOverride: number?): boolean
	if record.model.Parent ~= WorldItemSystem.GetWorldItemsContainer() then
		record.model.Parent = WorldItemSystem.GetWorldItemsContainer()
	end
	local fuelValue = fuelValueOverride or record.definition.corpseFuelValue
	local openingPrefix = `Raid/{GameConfig.RAIDS.SCHEDULE[1].id}/`
	local openingFuel = ShieldGenerator.GetLevel() < GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
		and (
			string.find(record.sourceId, openingPrefix, 1, true) == 1
			or record.sourceId == GameConfig.RUN_OPENING.CORPSE_FUEL.FALLBACK_SOURCE_ID
		)
	if openingFuel then
		local identity = record.root:GetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.ID_ATTRIBUTE_NAME) or record.id
		record.root:SetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.ID_ATTRIBUTE_NAME, identity)
		record.root:SetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME, true)
		record.model:SetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME, true)
	end
	local registered = WorldItemSystem.RegisterExternalItem({
		root = record.model,
		handle = record.root,
		storedItem = {
			kind = "EnemyCorpse",
			corpseId = record.id,
			enemyType = record.enemyType,
			fuelValue = fuelValue,
		},
		onDragStarted = nil,
		onStored = function(_player)
			if record.corpseState ~= "World" or record.model.Parent == nil then
				return false
			end
			record.corpseState = "Stored"
			record.model.Parent = getStoredCorpseFolder()
			return true
		end,
		onReleased = function(_player, _position)
			record.corpseState = "World"
		end,
		expires = record.definition.corpseExpires,
		countsTowardGlobalCap = false,
		clearanceRadius = math.max(record.root.Size.X, record.root.Size.Y, record.root.Size.Z),
		moveWholeModel = true,
		rigidCarry = true,
		fuelValue = fuelValue,
	})
	if registered then
		record.corpseState = "World"
		if openingFuel then
			openingCorpseRegistered:Fire(record.root, record.enemyType, fuelValue)
		end
	end
	return registered
end

local function handleDeath(record: EnemyRecord)
	if record.dead or recordsByModel[record.model] ~= record then
		return
	end
	record.dead = true
	record.attacking = false
	record.attackingShield = false
	record.attackTargetPlayer = nil
	releaseMeleeInnerSlot(record)
	releaseAttackFacing(record)
	EnemyProjectileSystem.ClearSource(record.model)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	record.attackRevision += 1
	cancelPath(record)
	clearKnockbackVelocity(record)
	if record.knockbackAttachment.Parent then
		record.knockbackAttachment:Destroy()
	end
	record.model:SetAttribute("EnemyDead", true)
	record.model:SetAttribute("EnemyState", "Dead")
	record.model:SetAttribute("TargetUserId", 0)
	record.model:SetAttribute("Health", 0)
	CollectionService:RemoveTag(record.model, ENEMY_TAG)
	CollectionService:AddTag(record.model, CORPSE_TAG)
	stopAllAnimations(record)

	local ragdolled, result = xpcall(function()
		return RagdollUtility.Apply(record.model)
	end, debug.traceback)
	if not ragdolled or result ~= true then
		warn(`[EnemySystem] Could not ragdoll {record.model:GetFullName()}: {result}`)
	end
	setCollisionGroup(record.model, CORPSE_COLLISION_GROUP)
	record.model.Parent = WorldItemSystem.GetWorldItemsContainer()
	if not registerCorpse(record, nil) then
		warn(`[EnemySystem] Could not register {record.model.Name} as a carryable fuel corpse`)
	end
end

function EnemySystem.IsKnownType(enemyType: string): boolean
	return getDefinition(enemyType) ~= nil
end

function EnemySystem.GetLivingCount(): number
	return getLivingEnemyCount()
end

function EnemySystem.HasLivingCapacity(count: number): boolean
	return isFiniteNumber(count)
		and count >= 0
		and count % 1 == 0
		and getLivingEnemyCount() + count <= CONFIG.GLOBAL_LIVING_CAP
end

local function spawnEnemy(
	enemyType: string,
	spawnCFrame: CFrame?,
	options: SpawnOptions?,
	openingRemains: boolean?
): Model?
	local definition = getDefinition(enemyType)
	if definition == nil then
		warn(`[EnemySystem] Cannot spawn unknown enemy type {enemyType}`)
		return nil
	end
	local forceShieldTarget = false
	local canTargetShield = true
	local sourceId = DEFAULT_SOURCE_ID
	local openingRaid = false
	local statMultiplier = 1
	if options ~= nil then
		local rawOptions = options :: any
		if type(rawOptions) ~= "table" then
			error("[EnemySystem] Spawn options must be a table", 2)
		end
		if rawOptions.forceShieldTarget ~= nil and type(rawOptions.forceShieldTarget) ~= "boolean" then
			error("[EnemySystem] forceShieldTarget must be a boolean when provided", 2)
		end
		if rawOptions.canTargetShield ~= nil and type(rawOptions.canTargetShield) ~= "boolean" then
			error("[EnemySystem] canTargetShield must be a boolean when provided", 2)
		end
		if rawOptions.openingRaid ~= nil and type(rawOptions.openingRaid) ~= "boolean" then
			error("[EnemySystem] openingRaid must be a boolean when provided", 2)
		end
		if
			rawOptions.sourceId ~= nil
			and (
				type(rawOptions.sourceId) ~= "string"
				or rawOptions.sourceId == ""
				or #rawOptions.sourceId > MAX_SOURCE_ID_LENGTH
			)
		then
			error(`[EnemySystem] sourceId must be a non-empty string of at most {MAX_SOURCE_ID_LENGTH} bytes`, 2)
		end
		local rawMultiplier = rawOptions.statMultiplier
		if
			rawMultiplier ~= nil
			and (
				type(rawMultiplier) ~= "number"
				or rawMultiplier ~= rawMultiplier
				or rawMultiplier == math.huge
				or rawMultiplier < 1
			)
		then
			error("[EnemySystem] statMultiplier must be a finite number of at least 1 when provided", 2)
		end
		forceShieldTarget = rawOptions.forceShieldTarget == true
		canTargetShield = rawOptions.canTargetShield ~= false
		sourceId = rawOptions.sourceId or DEFAULT_SOURCE_ID
		openingRaid = rawOptions.openingRaid == true
		statMultiplier = rawMultiplier or 1
	end
	if forceShieldTarget and not canTargetShield then
		error("[EnemySystem] forceShieldTarget cannot be true when canTargetShield is false", 2)
	end
	validateDefinition(enemyType, definition)
	if not openingRemains and not EnemySystem.HasLivingCapacity(1) then
		return nil
	end
	local id = HttpService:GenerateGUID(false)
	local rig = EnemyFactory.Create(enemyType, id, spawnCFrame)
	if rig == nil then
		return nil
	end
	local spawnMaxHealth =
		math.floor(OpeningRaidRules.GetMaxHealth(definition.maxHealth, openingRaid) * statMultiplier + 0.5)
	rig.humanoid.MaxHealth = spawnMaxHealth
	rig.humanoid.Health = spawnMaxHealth
	rig.model:SetAttribute("MaxHealth", spawnMaxHealth)
	rig.model:SetAttribute("Health", spawnMaxHealth)
	rig.model:SetAttribute("EnemySourceId", sourceId)
	rig.model:SetAttribute("CanTargetShield", canTargetShield)
	rig.model:SetAttribute("GeneratorFocusCommitted", false)
	rig.model:SetAttribute("GeneratorFocusArrived", false)
	local runtimeContainer = rig.model.Parent
	if runtimeContainer then
		groundRaycastParams.FilterDescendantsInstances = { runtimeContainer }
		directMovementParams.FilterDescendantsInstances = { runtimeContainer }
	end
	local knockbackAttachment = createKnockbackAttachment(rig.root)
	nextBehaviorIndex += 1
	local behaviorIndex = nextBehaviorIndex
	local behaviorAngleRadians = math.rad(COORDINATION.ENGAGEMENT_ANGLE_STEP_DEGREES * behaviorIndex) % (2 * math.pi)
	local behaviorPhase = behaviorAngleRadians / (2 * math.pi)
	local attackCadenceOffsetSeconds = (behaviorPhase * 2 - 1) * COORDINATION.ATTACK_COOLDOWN_JITTER_SECONDS
	local spawnedAt = os.clock()

	local record: EnemyRecord = {
		id = id,
		enemyType = enemyType,
		definition = definition,
		model = rig.model,
		humanoid = rig.humanoid,
		root = rig.root,
		equippedWeapon = rig.equippedWeapon,
		muzzle = rig.muzzle,
		spawnCFrame = spawnCFrame or rig.model:GetPivot(),
		animations = createAnimationSet(rig.animator, definition),
		damageFlash = createDamageFlash(rig.model),
		hitFlashRevision = 0,
		nextFullReactionAt = -math.huge,
		knockbackUntil = -math.huge,
		knockbackRevision = 0,
		autoRotateBeforeKnockback = rig.humanoid.AutoRotate,
		knockbackControlActive = false,
		knockbackAttachment = knockbackAttachment,
		knockbackVelocity = nil,
		dead = false,
		attacking = false,
		attackingShield = false,
		attackRevision = 0,
		attackFacingLocked = false,
		attackCommittedDirection = nil,
		attackMarkerConnection = nil,
		nextAttackAt = spawnedAt + behaviorPhase * COORDINATION.ATTACK_START_JITTER_MAX_SECONDS,
		attackCadenceOffsetSeconds = attackCadenceOffsetSeconds,
		repositionUntil = -math.huge,
		behaviorIndex = behaviorIndex,
		behaviorAngleRadians = behaviorAngleRadians,
		behaviorPhase = behaviorPhase,
		repositionDirection = if behaviorIndex % 2 == 0 then 1 else -1,
		targetPlayer = nil,
		innerSlotPlayer = nil,
		innerSlotLeaseUntil = -math.huge,
		attackTargetPlayer = nil,
		provokedPlayer = nil,
		provokedUntil = -math.huge,
		targetingShield = false,
		generatorFocusCommitted = false,
		generatorFocusArrived = false,
		forceShieldTarget = forceShieldTarget,
		damageMultiplier = statMultiplier,
		canTargetShield = canTargetShield,
		sourceId = sourceId,
		nextWanderAt = os.clock(),
		pathRevision = 0,
		pathRunning = false,
		pathComputing = false,
		lastPathAt = -math.huge,
		lastPathGoal = nil,
		movementSamplePosition = rig.root.Position,
		movementSampleAt = spawnedAt,
		stuckRecoveryStage = 0,
		corpseState = "None",
		healthConnection = nil,
		deathConnection = nil,
		destroyingConnection = nil,
	}
	recordsByModel[rig.model] = record
	recordsById[id] = record
	if EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, generatorBreachPhaseActive) then
		commitGeneratorFocus(record)
	end

	record.healthConnection = rig.humanoid.HealthChanged:Connect(function(health)
		if recordsByModel[rig.model] == record then
			rig.model:SetAttribute("Health", math.max(0, health))
		end
	end)
	record.deathConnection = rig.humanoid.Died:Connect(function()
		handleDeath(record)
	end)
	record.destroyingConnection = rig.model.Destroying:Connect(function()
		if record.corpseState ~= "Consumed" then
			record.corpseState = "Consumed"
		end
		cleanupRecord(record)
	end)

	scheduleNextWander(record)
	updateLocomotion(record)
	return rig.model
end

function EnemySystem.Spawn(enemyType: string, spawnCFrame: CFrame?, options: SpawnOptions?): Model?
	return spawnEnemy(enemyType, spawnCFrame, options, false)
end

function EnemySystem.OnOpeningCorpseRegistered(callback: (BasePart, string, number) -> ()): RBXScriptConnection
	return openingCorpseRegistered.Event:Connect(callback)
end

function EnemySystem.SpawnOpeningFuelCorpse(position: Vector3, identity: string, enemyType: string?): BasePart?
	local model = spawnEnemy(enemyType or GameConfig.RUN_OPENING.CORPSE_FUEL.ENEMY_TYPE, CFrame.new(position), {
		sourceId = GameConfig.RUN_OPENING.CORPSE_FUEL.FALLBACK_SOURCE_ID,
		canTargetShield = false,
	}, true)
	local record = if model then recordsByModel[model] else nil
	if record == nil then
		return nil
	end
	record.root:SetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.ID_ATTRIBUTE_NAME, identity)
	-- Recovery creates remains without a combat kill, attack, or progression reward.
	handleDeath(record)
	record.humanoid.Health = 0
	return if record.corpseState == "World" then record.root else nil
end

function EnemySystem.ResolveEnemy(instance: Instance?): Model?
	local current = instance
	while current and current ~= Workspace do
		if current:IsA("Model") and recordsByModel[current] ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

function EnemySystem.IsAlive(model: Model): boolean
	local record = recordsByModel[model]
	return record ~= nil and not record.dead and record.humanoid.Health > 0
end

function EnemySystem.Damage(model: Model, amount: number, sourcePlayer: Player?, options: DamageOptions?): DamageResult
	local record = recordsByModel[model]
	if record == nil or record.dead or not isFiniteNumber(amount) or amount <= 0 or not RunState.IsActive() then
		return {
			applied = false,
			killed = record ~= nil and record.dead,
			healthRatio = if record then math.clamp(record.humanoid.Health / record.humanoid.MaxHealth, 0, 1) else 0,
		}
	end

	local previousHealth = record.humanoid.Health
	record.humanoid:TakeDamage(amount)
	local health = record.humanoid.Health
	local applied = health < previousHealth
	if applied then
		flashDamage(record)
		if health <= 0 then
			playOptionalSound(record, PRESENTATION.KILL_SOUND_NAME, nil)
			emitOptionalParticles(record, PRESENTATION.KILL_PARTICLE_NAME, PRESENTATION.KILL_EMIT_COUNT)
			if sourcePlayer and isLivingRunPlayer(sourcePlayer) then
				enemyDefeatedSignal:Fire(sourcePlayer, record.model)
			end
		else
			if
				sourcePlayer
				and isLivingRunPlayer(sourcePlayer)
				and not EnemyGeneratorFocusRules.ShouldPrioritizeInitialArrival(
					record.generatorFocusCommitted,
					record.generatorFocusArrived
				)
			then
				record.provokedPlayer = sourcePlayer
				record.provokedUntil = os.clock() + CONFIG.DAMAGE_AGGRO_SECONDS
				setTargetPlayer(record, sourcePlayer)
				record.targetingShield = false
				record.model:SetAttribute("TargetUserId", sourcePlayer.UserId)
				invalidatePath(record)
			end
			playOptionalSound(record, PRESENTATION.HIT_SOUND_NAME, nil)
			emitOptionalParticles(record, PRESENTATION.HIT_PARTICLE_NAME, PRESENTATION.HIT_EMIT_COUNT)
			if sourcePlayer and (options == nil or options.applyKnockback ~= false) then
				applyKnockback(record, sourcePlayer)
			end
		end
	end
	return {
		applied = applied,
		killed = health <= 0,
		healthRatio = math.clamp(health / record.humanoid.MaxHealth, 0, 1),
	}
end

function EnemySystem.OnEnemyDefeated(callback: (Player, Model) -> ()): RBXScriptConnection
	return enemyDefeatedSignal.Event:Connect(callback)
end

function EnemySystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	generatorBreachPhaseActive = false
	lastObservedShieldActive = ShieldGenerator.IsActive()
	ShieldGenerator.OnPowerChanged(function(isActive, hasEverActivated)
		local wasBreachPhaseActive = generatorBreachPhaseActive
		generatorBreachPhaseActive = EnemyGeneratorFocusRules.ResolveBreachPhase(
			generatorBreachPhaseActive,
			lastObservedShieldActive,
			isActive,
			hasEverActivated
		)
		lastObservedShieldActive = isActive
		if generatorBreachPhaseActive and not wasBreachPhaseActive then
			for _, record in recordsByModel do
				if EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, true) then
					commitGeneratorFocus(record)
				end
			end
		end
	end)
	EnemyFactory.InitCollisionGroups()
	getStoredCorpseFolder()
	if not SackSystem.RegisterRestorer("EnemyCorpse", restoreStoredCorpse) then
		error("[EnemySystem] EnemyCorpse sack restorer was already registered", 2)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastPlayerAttackStartedAt[player] = nil
		lastRangedPlayerAttackStartedAt[player] = nil
		lastAnyPlayerAttackStartedAt[player] = nil
		for _, record in recordsByModel do
			if record.provokedPlayer == player then
				record.provokedPlayer = nil
				record.provokedUntil = -math.huge
			end
			if record.targetPlayer == player then
				setTargetPlayer(record, nil)
				record.model:SetAttribute("TargetUserId", 0)
				invalidatePath(record)
			end
		end
	end)

	RunState.OnStateChanged(function(state)
		if state == "Won" or state == "Lost" then
			generatorBreachPhaseActive = false
			lastObservedShieldActive = ShieldGenerator.IsActive()
			table.clear(lastPlayerAttackStartedAt)
			table.clear(lastRangedPlayerAttackStartedAt)
			table.clear(lastAnyPlayerAttackStartedAt)
			lastShieldAttackStartedAt = -math.huge
			local models: { Model } = {}
			for model in recordsByModel do
				table.insert(models, model)
			end
			for _, model in models do
				model:Destroy()
			end
		end
	end)

	if CONFIG.AUTO_SPAWN_TEST_ENEMY then
		EnemySystem.Spawn(CONFIG.TEST_ENEMY_TYPE, nil, {
			sourceId = "StudioTest",
		})
	end
end

function EnemySystem.Start()
	while true do
		task.wait(UPDATE_INTERVAL_SECONDS)
		for _, record in recordsByModel do
			if not record.dead and record.model:IsDescendantOf(Workspace) then
				updateAliveRecord(record)
			end
		end
	end
end

return EnemySystem
