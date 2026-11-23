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
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local OpeningRaidRules = require(ReplicatedStorage.Shared.Modules.OpeningRaidRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemyCombatRules = require(script.Parent.Parent.Modules.EnemyCombatRules)
local EnemyCoordinationRules = require(script.Parent.Parent.Modules.EnemyCoordinationRules)
local EnemyFactory = require(script.Parent.Parent.Modules.EnemyFactory)
local EnemyGeneratorFocusRules = require(script.Parent.Parent.Modules.EnemyGeneratorFocusRules)
local EnemyLatchRules = require(script.Parent.Parent.Modules.EnemyLatchRules)
local EnemyObjectiveRules = require(script.Parent.Parent.Modules.EnemyObjectiveRules)
local EnemyStuckRules = require(script.Parent.Parent.Modules.EnemyStuckRules)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local EnemyProjectileSystem = require(script.Parent.EnemyProjectileSystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local openingCorpseRegistered = Instance.new("BindableEvent")

type StoredItem = GameTypes.StoredItem
-- An objective other than the generator (the Signal Beacon's mast); see EnemyObjectiveRules.
export type Objective = EnemyObjectiveRules.Objective

type EnemyDefinitionCommon = {
	displayName: string,
	templateName: string,
	maxHealth: number,
	walkSpeed: number,
	playerAcquireRadius: number,
	playerLoseRadius: number,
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
	-- Playback speed of the walk clip, for a rig reused at another size or speed.
	walkAnimationSpeed: number?,
	-- Set on aliens that latch onto the generator and drain fuel instead of fighting (EnemyLatchRules).
	generatorFuelDrainPerSecond: number?,
	-- Empty animation IDs are allowed (and not played) until a new rig's clips are uploaded.
	allowMissingAnimations: boolean?,
	-- Replaces the template's Humanoid.HipHeight (EnemyFactory), non-negative.
	hipHeight: number?,
	-- Played on death instead of the ragdoll, holding its last frame (DEATH_CLIP). The root part is
	-- made to collide so the corpse rests on it: only for a rig whose root lies on the ground (the
	-- Burrower's). Empty or absent: the ragdoll.
	deathAnimationId: string?,
	-- The AnalyticsBuckets death cause its strikes tag on a player ("Alien" when unset).
	damageCause: string?,
	-- A target, not a fighter (the Alien Nest's core): never driven by the AI, anchored where it
	-- spawns, no kill rewards, and outside GLOBAL_LIVING_CAP. Only its name, template and health are
	-- read; the AI fields above may be absent.
	inert: boolean?,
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
	death: AnimationTrack?,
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
	stunImmuneUntil: number,
	knockbackUntil: number,
	knockbackRevision: number,
	autoRotateBeforeKnockback: boolean,
	knockbackControlActive: boolean,
	knockbackAttachment: Attachment,
	knockbackVelocity: LinearVelocity?,
	dead: boolean,
	attacking: boolean,
	attackingGenerator: boolean,
	attackRevision: number,
	attackFacingLocked: boolean,
	attackCommittedDirection: Vector3?,
	-- Melee windup tracking (MELEE_STRIKE): when the windup ends and when it last turned.
	windupEndsAt: number,
	windupTrackedAt: number,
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
	targetingGenerator: boolean,
	generatorFocusCommitted: boolean,
	generatorFocusArrived: boolean,
	forceShieldTarget: boolean,
	canTargetShield: boolean,
	isLatcher: boolean,
	latched: boolean,
	-- Set only for aliens spawned with SpawnOptions.objective; nil keeps every old code path.
	objective: Objective?,
	-- The objective's unprovoked-player radii, worked out once at spawn (nil: none, or a latcher).
	objectiveReach: EnemyObjectiveRules.PlayerReach?,
	sourceId: string,
	-- Scales the damage this enemy deals to players; health is scaled at spawn.
	damageMultiplier: number,
	-- Another system drives it (SetExternalControl): the AI loop skips it and it takes no knockback.
	externallyControlled: boolean,
	-- Scales the damage it takes (SetDamageTakenScale): 0 ignores hits, 2 doubles them.
	damageTakenScale: number,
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
	-- Sends the alien at this objective instead of the generator (melee only; it never commits
	-- to the generator). EndObjective removes the survivors.
	objective: Objective?,
}

local CONFIG = GameConfig.ENEMIES
local RANGED_WEAPON_CONFIG = GameConfig.RANGED_WEAPONS
local COORDINATION = CONFIG.COORDINATION
local GENERATOR_BREACH_FOCUS = CONFIG.GENERATOR_BREACH_FOCUS
local HIT_REACTION = CONFIG.HIT_REACTION
local MELEE_STRIKE = CONFIG.MELEE_STRIKE
local LATCH = CONFIG.LATCH
local STUCK_RECOVERY = CONFIG.STUCK_RECOVERY
local PRESENTATION = CONFIG.PRESENTATION
local Packets = Network.Packets
local UPDATE_INTERVAL_SECONDS = CONFIG.UPDATE_INTERVAL_SECONDS
local ENEMY_TAG = CONFIG.TAG_NAME
local CORPSE_TAG = CONFIG.CORPSE_TAG_NAME
local CORPSE_COLLISION_GROUP = CONFIG.CORPSE_COLLISION_GROUP_NAME
local GENERATOR_COLLISION_NAME = GameConfig.GENERATOR.COLLISION.NAME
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
local lastGeneratorAttackStartedAt = -math.huge
local publishedLatchedCount = -1
local publishedFuelDrainPerSecond = -1
local rangedLineOfSightFilterReady = false
local initialized = false
local enemyDefeatedSignal = Instance.new("BindableEvent")
-- Every player-credited kill, objective aliens included (the Index's Defeated stage).
local enemyKilledSignal = Instance.new("BindableEvent")
-- Every player's hit that lands without killing, inert enemies included (NestSystem's core).
local hitByPlayerSignal = Instance.new("BindableEvent")
local nextBehaviorIndex = 0
-- Objective ids whose strike callback has already failed once, so the warning isn't repeated.
local objectiveStrikeWarned: { [string]: boolean } = {}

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

-- Living enemies against GLOBAL_LIVING_CAP. Inert ones (the Nest's core) have no AI cost and don't
-- count, so they can always spawn and never take a fighter's slot.
local function getLivingEnemyCount(): number
	local count = 0
	for _, record in recordsByModel do
		if not record.dead and record.humanoid.Health > 0 and record.definition.inert ~= true then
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
	if rawDefinition.inert == true then
		-- A target, not a fighter: no AI, animation or attack fields to check.
		if
			type(rawDefinition.displayName) ~= "string"
			or rawDefinition.displayName == ""
			or type(rawDefinition.templateName) ~= "string"
			or rawDefinition.templateName == ""
		then
			error(`[EnemySystem] {enemyType} has a missing name or template`, 2)
		end
		requirePositive(definition.maxHealth, `{enemyType}.maxHealth`)
		return
	end
	if rawDefinition.inert ~= nil and type(rawDefinition.inert) ~= "boolean" then
		error(`[EnemySystem] {enemyType}.inert must be a boolean when provided`, 2)
	end
	local allowMissing = rawDefinition.allowMissingAnimations == true
	if
		type(rawDefinition.displayName) ~= "string"
		or rawDefinition.displayName == ""
		or type(rawDefinition.templateName) ~= "string"
		or rawDefinition.templateName == ""
		or type(rawDefinition.idleAnimationId) ~= "string"
		or (rawDefinition.idleAnimationId == "" and not allowMissing)
		or type(rawDefinition.attackAnimationId) ~= "string"
		or type(rawDefinition.attackAnimationMarker) ~= "string"
		or type(rawDefinition.walkAnimationId) ~= "string"
		or (rawDefinition.walkAnimationId == "" and not allowMissing)
		or type(rawDefinition.jumpAnimationId) ~= "string"
		or (rawDefinition.jumpAnimationId == "" and not allowMissing)
		or type(rawDefinition.fallAnimationId) ~= "string"
		or (rawDefinition.fallAnimationId == "" and not allowMissing)
	then
		error(`[EnemySystem] {enemyType} has a missing name, template, or animation`, 2)
	end
	if
		rawDefinition.allowMissingAnimations ~= nil and type(rawDefinition.allowMissingAnimations) ~= "boolean"
		or rawDefinition.damageCause ~= nil and (type(rawDefinition.damageCause) ~= "string" or rawDefinition.damageCause == "")
		or rawDefinition.deathAnimationId ~= nil and type(rawDefinition.deathAnimationId) ~= "string"
		or rawDefinition.hipHeight ~= nil
			and not (type(rawDefinition.hipHeight) == "number" and isFiniteNumber(rawDefinition.hipHeight) and rawDefinition.hipHeight >= 0)
	then
		error(
			`[EnemySystem] {enemyType} has an invalid allowMissingAnimations, damageCause, deathAnimationId or hipHeight`,
			2
		)
	end
	local positiveValues: { [string]: number } = {
		maxHealth = definition.maxHealth,
		walkSpeed = definition.walkSpeed,
		playerAcquireRadius = definition.playerAcquireRadius,
		playerLoseRadius = definition.playerLoseRadius,
		leashRadius = definition.leashRadius,
		wanderRadius = definition.wanderRadius,
		attackRange = definition.attackRange,
		attackCooldownSeconds = definition.attackCooldownSeconds,
		attackWindupSeconds = definition.attackWindupSeconds,
		attackRecoverySeconds = definition.attackRecoverySeconds,
		corpseFuelValue = definition.corpseFuelValue,
		agentRadius = definition.agentRadius,
		agentHeight = definition.agentHeight,
		waypointSpacing = definition.waypointSpacing,
	}
	if EnemyLatchRules.IsLatcher(definition.generatorFuelDrainPerSecond) then
		-- A latcher drains fuel and deals no damage, so its two damage values must be zero.
		local latchError = EnemyLatchRules.GetDefinitionError(
			definition.generatorFuelDrainPerSecond,
			definition.attackMode,
			definition.attackDamage,
			definition.shieldDamageRawUnits
		)
		if latchError ~= nil then
			error(`[EnemySystem] {enemyType}: {latchError}`, 2)
		end
	else
		positiveValues.attackDamage = definition.attackDamage
		positiveValues.shieldDamageRawUnits = definition.shieldDamageRawUnits
	end
	if definition.walkAnimationSpeed ~= nil then
		positiveValues.walkAnimationSpeed = definition.walkAnimationSpeed
	end
	for label, value in positiveValues do
		requirePositive(value, `{enemyType}.{label}`)
	end
	if definition.playerLoseRadius < definition.playerAcquireRadius then
		error(`[EnemySystem] {enemyType}.playerLoseRadius must be at least its acquire radius`, 2)
	end
	if definition.wanderPauseMinSeconds < 0 or definition.wanderPauseMaxSeconds < definition.wanderPauseMinSeconds then
		error(`[EnemySystem] {enemyType} wander pauses are invalid`, 2)
	end
	if definition.attackMode == "Melee" then
		if definition.attackAnimationId == "" and not allowMissing then
			error(`[EnemySystem] {enemyType}.attackAnimationId cannot be empty`, 2)
		end
		requirePositive(definition.attackConeDegrees, `{enemyType}.attackConeDegrees`)
		if definition.attackConeDegrees > 360 then
			error(`[EnemySystem] {enemyType}.attackConeDegrees cannot exceed 360`, 2)
		end
		if COORDINATION.INNER_RING_RADIUS_STUDS > definition.attackRange then
			error(`[EnemySystem] {enemyType}.attackRange must contain the inner engagement ring`, 2)
		end
		-- An alien holding on the stop ring must be able to strike the generator body.
		if
			GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS - GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS
			> definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
		then
			error(`[EnemySystem] {enemyType}.attackRange cannot reach the generator from the stop ring`, 2)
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
	requirePositive(CONFIG.OBJECTIVE_CORPSE_SECONDS, "GameConfig.ENEMIES.OBJECTIVE_CORPSE_SECONDS")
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
	requirePositive(
		GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS,
		"GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS"
	)
	requirePositive(
		GENERATOR_BREACH_FOCUS.PLAYER_ENGAGE_RADIUS_STUDS,
		"GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.PLAYER_ENGAGE_RADIUS_STUDS"
	)
	local share = GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE
	if type(share) ~= "number" or share ~= share or share <= 0 or share > 1 then
		error("[EnemySystem] GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE must be in (0, 1]", 2)
	end
	if GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS >= GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS then
		error("[EnemySystem] GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS hit radius must sit inside the stop ring", 2)
	end
	for _, key in { "COUNT_ATTRIBUTE_NAME", "STATE_NAME" } do
		local name = (LATCH :: any)[key]
		if type(name) ~= "string" or name == "" then
			error(`[EnemySystem] GameConfig.ENEMIES.LATCH.{key} must be a non-empty string`, 2)
		end
	end
	requirePositive(CONFIG.DEATH_CLIP.FADE_SECONDS, "GameConfig.ENEMIES.DEATH_CLIP.FADE_SECONDS")
	requirePositive(CONFIG.DEATH_CLIP.HOLD_BEFORE_END_SECONDS, "GameConfig.ENEMIES.DEATH_CLIP.HOLD_BEFORE_END_SECONDS")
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
	if animationId == "" then
		-- Not uploaded yet (allowMissingAnimations).
		return nil
	end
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
		death = loadTrack(
			animator,
			"EnemyDeath",
			definition.deathAnimationId or "",
			Enum.AnimationPriority.Action,
			false
		),
	}
end

-- Plays the death clip and freezes it just before its end, so the body keeps the final pose
-- instead of springing back to rest. The clip may still be loading (Length 0): then the freeze is
-- scheduled once its length is known.
-- Holds a corpse's death clip on its last frame, playing it again first if it already ended (a
-- slow frame past the hold margin, or a trip through the sack, which stops it).
local function holdDeathPose(record: EnemyRecord)
	local track = record.animations.death
	if track == nil or record.model.Parent == nil or track.Length <= 0 then
		return
	end
	if not track.IsPlaying then
		track:Play(0)
	end
	track.TimePosition = math.max(0, track.Length - CONFIG.DEATH_CLIP.HOLD_BEFORE_END_SECONDS)
	track:AdjustSpeed(0)
end

local function playDeathClip(record: EnemyRecord, track: AnimationTrack)
	-- The rig's parts never collide; its ground-level root holds the corpse on the floor.
	record.root.CanCollide = true
	track:Play(CONFIG.DEATH_CLIP.FADE_SECONDS)
	local function holdAtEnd()
		local remaining = track.Length - track.TimePosition - CONFIG.DEATH_CLIP.HOLD_BEFORE_END_SECONDS
		task.delay(math.max(0, remaining), holdDeathPose, record)
	end
	if track.Length > 0 then
		holdAtEnd()
	else
		track:GetPropertyChangedSignal("Length"):Once(holdAtEnd)
	end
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

local WALK_SPEED_TOLERANCE = 0.01
local STUN_IMMUNITY_SECONDS = GameConfig.FIELD_ITEMS.FLARE.STUN_IMMUNITY_SECONDS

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
		local walking = horizontalSpeed > 0.5
		playExclusive(record, if walking then record.animations.walk else record.animations.idle)
		local walk = record.animations.walk
		local walkSpeed = record.definition.walkAnimationSpeed
		-- AnimationTrack.Speed is single precision, so an exact compare would re-apply every tick.
		if walking and walk ~= nil and walkSpeed ~= nil and math.abs(walk.Speed - walkSpeed) > WALK_SPEED_TOLERANCE then
			walk:AdjustSpeed(walkSpeed)
		end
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
	record.targetingGenerator = true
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

-- With huntAnyDistance, any living run player qualifies (aliens hunt players while the generator
-- is destroyed); otherwise committed aliens only acquire unprovoked players within the engage radius.
local function findNearestPlayer(record: EnemyRecord, huntAnyDistance: boolean): Player?
	local nearest: Player? = nil
	local bestScore = math.huge
	local acquireRadius = EnemyGeneratorFocusRules.GetPlayerAcquireRadius(
		record.generatorFocusCommitted,
		record.definition.playerAcquireRadius,
		GENERATOR_BREACH_FOCUS.PLAYER_ENGAGE_RADIUS_STUDS
	)
	for _, player in Players:GetPlayers() do
		if not isPlayerTargetValid(record, player, acquireRadius, huntAnyDistance) then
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

local function isGeneratorFocusActive(): boolean
	return EnemyGeneratorFocusRules.IsFocusActive(ShieldGenerator.HasEverActivated(), RunState.IsActive())
end

-- Horizontal and 3D distances from `position` to the objective and the alien, in plain math so
-- the 10 Hz scan allocates nothing per player.
local function measureObjectivePlayer(record: EnemyRecord, objective: Objective, position: Vector3): (number, number)
	local center = objective.position
	local alien = record.root.Position
	local cx, cz = position.X - center.X, position.Z - center.Z
	local ax, ay, az = position.X - alien.X, position.Y - alien.Y, position.Z - alien.Z
	return math.sqrt(ax * ax + ay * ay + az * az), math.sqrt(cx * cx + cz * cz)
end

-- An objective fighter's unprovoked player, by the same two checks as EnemyObjectiveRules
-- .ChooseNearbyPlayer: the one it is chasing while KeepsTarget allows (no scan then), else the
-- nearest living run player CanTakeTarget allows.
local function findObjectiveNearbyPlayer(
	record: EnemyRecord,
	reach: EnemyObjectiveRules.PlayerReach,
	objective: Objective
): Player?
	local current = record.targetPlayer
	if current ~= nil then
		local root = getPlayerRoot(current)
		if root ~= nil then
			local toAlien, toObjective = measureObjectivePlayer(record, objective, root.Position)
			-- isLivingRunPlayer without looking the root up again.
			local alive = current.Parent == Players and RunState.IsPlayerAliveInRun(current)
			if EnemyObjectiveRules.KeepsTarget(reach, alive, toAlien, toObjective) then
				return current
			end
		end
	end
	local chosen: Player? = nil
	local nearest = math.huge
	for _, player in Players:GetPlayers() do
		local root = getPlayerRoot(player)
		if root == nil then
			continue
		end
		local toAlien, toObjective = measureObjectivePlayer(record, objective, root.Position)
		local alive = player.Parent == Players and RunState.IsPlayerAliveInRun(player)
		if toAlien < nearest and EnemyObjectiveRules.CanTakeTarget(reach, alive, toAlien, toObjective) then
			chosen, nearest = player, toAlien
		end
	end
	return chosen
end

-- Objective aliens never commit to the generator (they spawn with canTargetShield false). A
-- fighter goes for a player who hit it while the aggro lasts (EnemyObjectiveRules.ChooseTarget);
-- after that, and for anyone unprovoked, ChooseNearbyPlayer decides, so a player who stops
-- hitting it and leaves the objective's anchor loses it. Otherwise it goes for the objective. A
-- latcher only ever goes for the objective.
local function refreshObjectiveTarget(record: EnemyRecord, objective: Objective)
	local canTargetPlayers = EnemyLatchRules.CanTargetPlayers(record.isLatcher)
	local provokedPlayer = record.provokedPlayer
	local provokedActive = provokedPlayer ~= nil
		and os.clock() < record.provokedUntil
		and isLivingRunPlayer(provokedPlayer)
	record.targetingGenerator = false
	if provokedPlayer ~= nil and EnemyObjectiveRules.ChooseTarget(canTargetPlayers, provokedActive) == "Player" then
		setTargetPlayer(record, provokedPlayer)
		record.model:SetAttribute("TargetUserId", provokedPlayer.UserId)
		return
	end
	record.provokedPlayer = nil
	record.provokedUntil = -math.huge
	local reach = record.objectiveReach
	local nearby = if reach ~= nil then findObjectiveNearbyPlayer(record, reach, objective) else nil
	if nearby ~= nil then
		setTargetPlayer(record, nearby)
		record.model:SetAttribute("TargetUserId", nearby.UserId)
		return
	end
	setTargetPlayer(record, nil)
	record.model:SetAttribute("TargetUserId", 0)
end

local function refreshTarget(record: EnemyRecord)
	local objective = record.objective
	if objective ~= nil then
		refreshObjectiveTarget(record, objective)
		return
	end
	if
		not record.generatorFocusCommitted
		and EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, isGeneratorFocusActive())
	then
		commitGeneratorFocus(record)
	end

	if not EnemyLatchRules.CanTargetPlayers(record.isLatcher) then
		setTargetPlayer(record, nil)
		record.provokedPlayer = nil
		record.provokedUntil = -math.huge
		record.targetingGenerator = EnemyGeneratorFocusRules.ShouldTargetGenerator(
			record.canTargetShield,
			record.generatorFocusCommitted,
			record.forceShieldTarget
		)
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
		record.targetingGenerator = false
		record.model:SetAttribute("TargetUserId", provokedPlayer.UserId)
		return
	end
	record.provokedPlayer = nil
	record.provokedUntil = -math.huge

	local huntPlayers =
		EnemyGeneratorFocusRules.ShouldHuntPlayers(record.generatorFocusCommitted, ShieldGenerator.IsCritical())
	local targetPlayer = record.targetPlayer
	if
		targetPlayer
		and not isPlayerTargetValid(record, targetPlayer, record.definition.playerLoseRadius, huntPlayers)
	then
		targetPlayer = nil
	end
	if targetPlayer == nil then
		targetPlayer = findNearestPlayer(record, huntPlayers)
	end
	setTargetPlayer(record, targetPlayer)

	if targetPlayer then
		record.targetingGenerator = false
		record.model:SetAttribute("TargetUserId", targetPlayer.UserId)
		return
	end

	record.targetingGenerator = EnemyGeneratorFocusRules.ShouldTargetGenerator(
		record.canTargetShield,
		record.generatorFocusCommitted,
		record.forceShieldTarget
	)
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
		and not record.attackingGenerator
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
		-- An inert enemy (the Nest's core) is a target, not a crowd: it mustn't push aliens away from it.
		if other == record or other.dead or other.root.Parent == nil or other.definition.inert == true then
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

local function refreshAttackLineOfSightFilter(record: EnemyRecord)
	local runtimeContainer = record.model.Parent
	-- Loose world items (ore at the intake, corpses) never block a strike.
	lineOfSightParams.FilterDescendantsInstances = if runtimeContainer and runtimeContainer:IsA("Folder")
		then { runtimeContainer, WorldItemSystem.GetWorldItemsContainer() }
		else { record.model, WorldItemSystem.GetWorldItemsContainer() }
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

local function canAttackGenerator(record: EnemyRecord): boolean
	return EnemyGeneratorFocusRules.CanAttackGenerator(record.generatorFocusCommitted, ShieldGenerator.IsCritical())
end

local function isGeneratorContact(result: RaycastResult, generatorPosition: Vector3): boolean
	return EnemyGeneratorFocusRules.IsGeneratorContact(
		result.Instance.Name,
		GENERATOR_COLLISION_NAME,
		result.Position,
		generatorPosition,
		GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS
	)
end

-- Range and a clear line to the generator body, checked before an attack and again at the strike.
local function canHitGenerator(record: EnemyRecord): boolean
	if not canAttackGenerator(record) then
		return false
	end
	local definition = record.definition
	local center = ShieldGenerator.GetShieldCenter()
	if
		not EnemyGeneratorFocusRules.IsWithinStrikeReach(
			record.root.Position,
			center,
			GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS,
			definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
		)
	then
		return false
	end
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
		local displacement = center - muzzlePosition
		if displacement.Magnitude <= ZERO_VECTOR_EPSILON then
			return true
		end
		ensureRangedLineOfSightFilter(record)
		local result =
			Workspace:Spherecast(muzzlePosition, weapon.projectileRadiusStuds, displacement, rangedLineOfSightParams)
		return result == nil or isGeneratorContact(result, center)
	end
	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local direction = center - origin
	if direction.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	refreshAttackLineOfSightFilter(record)
	local result = Workspace:Raycast(origin, direction, lineOfSightParams)
	return result == nil or isGeneratorContact(result, center)
end

-- Objective aliens: melee reach is measured horizontally to the objective body, like the
-- generator's.
local function isWithinObjectiveReach(record: EnemyRecord, objective: Objective): boolean
	return EnemyGeneratorFocusRules.IsWithinStrikeReach(
		record.root.Position,
		objective.position,
		objective.hitRadius,
		record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
	)
end

-- A level ray at head height toward the objective's axis must reach its model (or nothing).
local function hasObjectiveLine(record: EnemyRecord, objective: Objective): boolean
	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local target = Vector3.new(objective.position.X, origin.Y, objective.position.Z)
	local direction = target - origin
	if direction.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	refreshAttackLineOfSightFilter(record)
	local result = Workspace:Raycast(origin, direction, lineOfSightParams)
	local model = objective.model
	return result == nil or (model ~= nil and result.Instance:IsDescendantOf(model))
end

-- Range and a clear line, checked before a strike and again when it lands.
local function canHitObjective(record: EnemyRecord): boolean
	local objective = record.objective
	return objective ~= nil
		and RunState.IsActive()
		and isWithinObjectiveReach(record, objective)
		and hasObjectiveLine(record, objective)
end

-- The objective's owner applies the damage; a failing callback is reported once, never thrown.
local function strikeObjective(record: EnemyRecord)
	local objective = record.objective
	if objective == nil then
		return
	end
	local ok, failure = pcall(function(): string?
		objective.onStrike(record.enemyType)
		return nil
	end)
	if not ok and not objectiveStrikeWarned[objective.id] then
		objectiveStrikeWarned[objective.id] = true
		warn(`[EnemySystem] Objective {objective.id} strike callback failed: {failure}`)
	end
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

	local cancelledAttack = record.attacking
	record.nextAttackAt = if cancelledAttack and HIT_REACTION.REFUND_CANCELLED_ATTACK
		then now + HIT_REACTION.CONTROL_LOCK_SECONDS
		else math.max(record.nextAttackAt, now + HIT_REACTION.CONTROL_LOCK_SECONDS)
	record.repositionUntil = now
	if not record.knockbackControlActive then
		if not record.attackFacingLocked then
			record.autoRotateBeforeKnockback = record.humanoid.AutoRotate
		end
		record.knockbackControlActive = true
	end
	record.attacking = false
	record.attackingGenerator = false
	record.attackTargetPlayer = nil
	record.attackRevision += 1
	stopTrack(record.animations.attack)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	releaseAttackFacing(record)
	record.knockbackRevision += 1
	local knockbackRevision = record.knockbackRevision
	-- Never shorten a longer lock (a Flare's stun) that is already running.
	record.knockbackUntil = math.max(record.knockbackUntil, now + HIT_REACTION.CONTROL_LOCK_SECONDS)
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
		-- No ActiveShield cost: the air bubble is not a wall, so aliens path straight into camp.
		local path = PathfindingService:CreatePath({
			AgentRadius = record.definition.agentRadius,
			AgentHeight = record.definition.agentHeight,
			AgentCanJump = record.definition.agentCanJump,
			AgentCanClimb = record.definition.agentCanClimb,
			WaypointSpacing = record.definition.waypointSpacing,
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
	local offset = targetRoot.Position - record.root.Position
	if
		Vector3.new(offset.X, 0, offset.Z).Magnitude
			> record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
		or math.abs(offset.Y) > MELEE_STRIKE.VERTICAL_TOLERANCE_STUDS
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
	local weapon = RangedWeaponCatalog.Get(definition.projectileWeaponId)
	if weapon == nil or not hasRangedMuzzleClearance(record, muzzlePosition, weapon.projectileRadiusStuds) then
		return nil
	end
	local direction = targetRoot.Position - muzzlePosition
	return if hasRangedAttackPath(record, muzzlePosition, direction, weapon.projectileRadiusStuds)
		then targetRoot
		else nil
end

local function hasAttackSlot(record: EnemyRecord, player: Player?, attackGenerator: boolean, now: number): boolean
	local meleeAttackers = 0
	local rangedAttackers = 0
	local generatorAttackers = 0
	for _, other in recordsByModel do
		if other == record or other.dead or not other.attacking then
			continue
		end
		if attackGenerator then
			if other.attackingGenerator then
				generatorAttackers += 1
			end
		elseif player and not other.attackingGenerator and other.attackTargetPlayer == player then
			if other.definition.attackMode == "Projectile" then
				rangedAttackers += 1
			else
				meleeAttackers += 1
			end
		end
	end
	if attackGenerator then
		return generatorAttackers < COORDINATION.MAX_SHIELD_ATTACKERS
			and now - lastGeneratorAttackStartedAt >= COORDINATION.SHIELD_ATTACK_START_SPACING_SECONDS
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

-- During a melee windup at a player, keep turning toward them (capped) and step after them when
-- they walk out of range, so a strafing player can be hit; the strike still checks range and
-- the cone (QA hotfix 2). Runs from the alive update while the attack is in its windup.
local function trackWindupTarget(record: EnemyRecord)
	local player = record.attackTargetPlayer
	local now = os.clock()
	if player == nil or record.attackingGenerator or record.definition.attackMode ~= "Melee" then
		return
	end
	if now >= record.windupEndsAt then
		-- Stop a windup chase once, so the alien doesn't keep walking through its strike.
		if record.windupTrackedAt < record.windupEndsAt then
			record.windupTrackedAt = record.windupEndsAt
			record.humanoid:Move(Vector3.zero, false)
		end
		return
	end
	local targetRoot = getPlayerRoot(player)
	local committed = record.attackCommittedDirection
	local step = math.clamp(now - record.windupTrackedAt, 0, MELEE_STRIKE.MAX_TRACK_STEP_SECONDS)
	record.windupTrackedAt = now
	if targetRoot == nil or committed == nil then
		return
	end
	local offset = targetRoot.Position - record.root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local from = Vector3.new(committed.X, 0, committed.Z)
	if flat.Magnitude <= ZERO_VECTOR_EPSILON or from.Magnitude <= ZERO_VECTOR_EPSILON then
		return
	end
	local to = flat.Unit
	from = from.Unit
	local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
	local maxTurn = math.rad(MELEE_STRIKE.WINDUP_TURN_DEGREES_PER_SECOND) * step
	local direction = to
	if angle > maxTurn and angle > ZERO_VECTOR_EPSILON then
		direction = CFrame.lookAt(Vector3.zero, from):Lerp(CFrame.lookAt(Vector3.zero, to), maxTurn / angle).LookVector
	end
	record.attackCommittedDirection = direction
	faceDirection(record, direction)
	if MELEE_STRIKE.WINDUP_CHASE and flat.Magnitude > record.definition.attackRange then
		record.humanoid:Move(direction, false)
	else
		record.humanoid:Move(Vector3.zero, false)
	end
end

local function finishAttack(record: EnemyRecord, revision: number, shouldReposition: boolean)
	if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
		return
	end
	record.attacking = false
	record.attackingGenerator = false
	record.attackTargetPlayer = nil
	releaseAttackFacing(record)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	if shouldReposition then
		record.repositionUntil = os.clock() + COORDINATION.REPOSITION_SECONDS
		setState(record, "Repositioning")
	end
end

-- attackObjective (objective aliens only) strikes record.objective: no player or generator slot,
-- just the alien's own cooldown. Every other caller leaves it nil.
local function prepareAttack(
	record: EnemyRecord,
	player: Player?,
	attackGenerator: boolean,
	attackObjective: boolean?
): (number?, number?)
	local now = os.clock()
	if
		(attackGenerator and not canAttackGenerator(record))
		or record.attacking
		or now < record.nextAttackAt
		or (attackObjective ~= true and not hasAttackSlot(record, player, attackGenerator, now))
	then
		return nil, nil
	end
	if attackGenerator then
		releaseMeleeInnerSlot(record)
		lastGeneratorAttackStartedAt = now
	elseif player then
		lastAnyPlayerAttackStartedAt[player] = now
		if record.definition.attackMode == "Projectile" then
			lastRangedPlayerAttackStartedAt[player] = now
		else
			lastPlayerAttackStartedAt[player] = now
		end
	end
	record.attacking = true
	record.attackingGenerator = attackGenerator
	record.attackTargetPlayer = if attackGenerator then nil else player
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

	-- A generator attack faces the generator's centre; an objective strike, the objective's.
	local objective = record.objective
	local targetPosition = if attackGenerator
		then ShieldGenerator.GetShieldCenter()
		elseif attackObjective == true and objective ~= nil then objective.position
		else if player then (getPlayerRoot(player) or record.root).Position else record.root.Position
	commitAttackFacing(record, targetPosition)
	return revision, now
end

local function beginMeleeAttack(
	record: EnemyRecord,
	player: Player?,
	attackGenerator: boolean,
	attackObjective: boolean?
): boolean
	local definition = record.definition
	if definition.attackMode ~= "Melee" then
		return false
	end
	local revision, startedAt = prepareAttack(record, player, attackGenerator, attackObjective)
	if revision == nil or startedAt == nil then
		return false
	end
	local attackTrack = record.animations.attack
	local strikeResolved = false
	local earliestStrikeAt = startedAt + definition.attackWindupSeconds
	record.windupEndsAt = earliestStrikeAt
	record.windupTrackedAt = startedAt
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
		if attackGenerator then
			-- Re-checks range, line and Life Support Critical at the strike; removes generator health.
			if canHitGenerator(record) then
				ShieldGenerator.DamageShield(record.definition.shieldDamageRawUnits)
			end
		elseif attackObjective == true then
			-- Re-checks range and line at the strike; the objective's owner applies the damage.
			if canHitObjective(record) then
				strikeObjective(record)
			end
		elseif player then
			local targetHumanoid = canHitPlayer(record, player)
			if targetHumanoid and RunState.CanPlayerTakeDamage(player) then
				local healthBefore = targetHumanoid.Health
				player:SetAttribute(
					AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE,
					record.definition.damageCause or "Alien"
				)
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
		local reposition = attackGenerator
			or attackObjective == true
			or player == nil
			or COORDINATION.REPOSITION_AFTER_PLAYER_STRIKE
		task.delay(definition.attackRecoverySeconds, function()
			finishAttack(record, revision, reposition)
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

local function beginProjectileAttack(record: EnemyRecord, player: Player?, attackGenerator: boolean): boolean
	local definition = record.definition
	if definition.attackMode ~= "Projectile" or record.muzzle == nil then
		return false
	end
	local revision, startedAt = prepareAttack(record, player, attackGenerator)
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
		if attackGenerator then
			-- The bolt damages the generator when it reaches it (EnemyProjectileSystem).
			if canHitGenerator(record) then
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

local function beginAttack(
	record: EnemyRecord,
	player: Player?,
	attackGenerator: boolean,
	attackObjective: boolean?
): boolean
	if record.isLatcher then
		return false
	end
	if record.definition.attackMode == "Projectile" then
		-- Objective aliens are melee only (spawn refuses ranged ones).
		if attackObjective == true then
			return false
		end
		return beginProjectileAttack(record, player, attackGenerator)
	end
	return beginMeleeAttack(record, player, attackGenerator, attackObjective)
end

-- A holding alien strikes the generator on its normal cooldown, within the generator-attacker limits.
local function tryAttackGenerator(record: EnemyRecord, now: number): boolean
	if now < record.nextAttackAt or not canHitGenerator(record) then
		return false
	end
	return beginAttack(record, nil, true)
end

-- The first latch plays the rig's windup cue as its tell. EnemyState and the Workspace latched
-- count that publishLatches sets are replicated for a HUD cue, which is not built yet.
local function setLatched(record: EnemyRecord, latched: boolean)
	if record.latched == latched then
		return
	end
	record.latched = latched
	if latched then
		-- An objective latcher holds on to its objective, not the generator.
		local objective = record.objective
		facePosition(record, if objective ~= nil then objective.position else ShieldGenerator.GetShieldCenter())
		playOptionalSound(record, PRESENTATION.WINDUP_SOUND_NAME, nil)
		emitOptionalParticles(record, PRESENTATION.WINDUP_PARTICLE_NAME, PRESENTATION.WINDUP_EMIT_COUNT)
	end
end

-- Counts latched aliens and hands their total drain to the generator, which applies it with its
-- own passive drain. Recounted every update so a death, cleanup or run end can never leave a
-- stale drain behind. An objective latcher holds on to its objective, so it never counts here
-- and never drains generator fuel (its owner reads CountObjectiveLatched instead).
local function publishLatches()
	local latchedCount = 0
	local fuelDrainPerSecond = 0
	for _, record in recordsByModel do
		if record.latched and not record.dead and record.objective == nil then
			latchedCount += 1
			fuelDrainPerSecond += record.definition.generatorFuelDrainPerSecond or 0
		end
	end
	if latchedCount ~= publishedLatchedCount then
		publishedLatchedCount = latchedCount
		Workspace:SetAttribute(LATCH.COUNT_ATTRIBUTE_NAME, latchedCount)
	end
	if fuelDrainPerSecond ~= publishedFuelDrainPerSecond then
		publishedFuelDrainPerSecond = fuelDrainPerSecond
		ShieldGenerator.SetEnemyFuelDrain(fuelDrainPerSecond)
	end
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

-- An objective alien with no player to fight walks to the objective. In reach with a clear line,
-- a fighter strikes it on its own cooldown and a latcher holds on (its owner drains the objective
-- per latched alien). In reach but blocked, it closes in to the body.
local function updateObjectiveApproach(record: EnemyRecord, objective: Objective, now: number)
	local reach = record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
	local inReach = isWithinObjectiveReach(record, objective)
	local clearLine = inReach and hasObjectiveLine(record, objective)
	local latched = EnemyObjectiveRules.ShouldLatch(record.isLatcher, inReach, clearLine)
	setLatched(record, latched)
	if inReach and clearLine then
		local striking = EnemyObjectiveRules.ShouldStrike(record.isLatcher, inReach, clearLine)
			and beginAttack(record, nil, false, true)
		if not striking then
			setState(record, if latched then LATCH.STATE_NAME else "HoldingObjective")
			if record.pathRunning or record.pathComputing then
				cancelPath(record)
			else
				record.humanoid:MoveTo(record.root.Position)
			end
			resetMovementRecovery(record, now)
		end
		return
	end
	setState(record, "ChasingObjective")
	local approachRadius = EnemyObjectiveRules.GetApproachRadius(
		objective.hitRadius,
		reach,
		GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE,
		inReach
	)
	local approachPosition =
		EnemyGeneratorFocusRules.GetApproachPosition(record.root.Position, objective.position, approachRadius)
	moveToward(record, projectToGround(record, approachPosition), objective.model)
end

local function updateAliveRecord(record: EnemyRecord)
	if record.externallyControlled then
		return
	end
	if not RunState.IsActive() then
		cancelPath(record)
		if record.attacking then
			record.attacking = false
			record.attackingGenerator = false
			record.attackTargetPlayer = nil
			record.attackRevision += 1
			disconnectAttackMarker(record)
			setAttackTrail(record, false)
		end
		releaseAttackFacing(record)
		setTargetPlayer(record, nil)
		record.provokedPlayer = nil
		record.provokedUntil = -math.huge
		record.targetingGenerator = false
		setLatched(record, false)
		record.model:SetAttribute("TargetUserId", 0)
		setState(record, "Idle")
		updateLocomotion(record)
		return
	end
	if os.clock() < record.knockbackUntil then
		-- A hit knocks a latched alien off the generator until it walks back.
		setLatched(record, false)
		setState(record, "Staggered")
		if record.attacking then
			updateLocomotion(record)
		else
			playExclusive(record, record.animations.idle)
		end
		return
	end
	if record.attacking then
		trackWindupTarget(record)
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
		updateLocomotion(record)
		return
	end

	local objective = record.objective
	if objective ~= nil then
		updateObjectiveApproach(record, objective, now)
		updateLocomotion(record)
		return
	end

	if record.targetingGenerator then
		-- There is no barrier: aliens walk straight to the generator's stop ring and strike it from
		-- there. Before the first activation (First Contact) they only hold, as there is nothing to hit.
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
		-- After the first activation an alien holds once it can reach the generator body; before
		-- it (First Contact) it holds on the stop ring, as there is nothing to strike.
		local reach = record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS
		local powered = ShieldGenerator.HasEverActivated()
		local holding = if powered
			then EnemyGeneratorFocusRules.IsWithinStrikeReach(
				record.root.Position,
				generatorPosition,
				GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS,
				reach
			)
			else EnemyGeneratorFocusRules.IsWithinStopRadius(
				record.root.Position,
				generatorPosition,
				GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS
			)
		-- In reach but blocked (the fabricator in the way, a rifle's line): close in to the stop
		-- ring instead of idling, which would also hold the raid open and the day paused.
		local blocked = powered and holding and not record.attacking and not canHitGenerator(record)
		local critical = ShieldGenerator.IsCritical()
		if blocked and record.isLatcher and critical then
			-- Nothing to drain while the generator is destroyed: a latcher waits where it stands.
			blocked = false
		end
		local latched = EnemyLatchRules.ShouldLatch(
			record.isLatcher,
			true,
			record.generatorFocusCommitted,
			critical,
			holding,
			powered and not blocked,
			false
		)
		setLatched(record, latched)
		if blocked then
			holding = false
		end
		if holding then
			if record.isLatcher or not tryAttackGenerator(record, now) then
				setState(record, if latched then LATCH.STATE_NAME else "HoldingGenerator")
				if record.pathRunning or record.pathComputing then
					cancelPath(record)
				else
					record.humanoid:MoveTo(record.root.Position)
				end
				resetMovementRecovery(record, now)
			end
		else
			setState(record, "ChasingGenerator")
			-- A center goal projects onto GeneratorCollision and makes pathfinding request jumps.
			-- Stop on the configured ground ring instead, which is already the arrival contract.
			local reachRadius = GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS
				+ reach * GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE
			local approachRadius = if not powered
				then GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS
				elseif blocked then math.min(GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS, reachRadius)
				else reachRadius
			local approachPosition =
				EnemyGeneratorFocusRules.GetApproachPosition(record.root.Position, generatorPosition, approachRadius)
			moveToward(record, projectToGround(record, approachPosition), nil)
		end
		updateLocomotion(record)
		return
	end

	setLatched(record, false)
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
	record.attackingGenerator = false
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
		-- Out of Workspace its clips stopped: a death-clip corpse takes its final pose again.
		holdDeathPose(record)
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
	record.latched = false
	record.attacking = false
	record.attackingGenerator = false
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

	local inert = record.definition.inert == true
	local deathTrack = record.animations.death
	if not inert and deathTrack ~= nil then
		playDeathClip(record, deathTrack)
	elseif not inert then
		-- An inert enemy has no limbs to ragdoll; it stays anchored where it was.
		local ragdolled, result = xpcall(function()
			return RagdollUtility.Apply(record.model)
		end, debug.traceback)
		if not ragdolled or result ~= true then
			warn(`[EnemySystem] Could not ragdoll {record.model:GetFullName()}: {result}`)
		end
	end
	setCollisionGroup(record.model, CORPSE_COLLISION_GROUP)
	if inert or not EnemyObjectiveRules.GrantsKillRewards(record.objective ~= nil) then
		-- An objective alien or an inert enemy leaves no fuel corpse: its body stays where it fell
		-- (still tagged, so the death presentation plays) and is removed shortly (Destroying cleans up
		-- the record).
		Debris:AddItem(record.model, CONFIG.OBJECTIVE_CORPSE_SECONDS)
		return
	end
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
	local objective: Objective? = nil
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
		if rawOptions.objective ~= nil then
			local objectiveError = EnemyObjectiveRules.GetObjectiveError(rawOptions.objective)
				or EnemyObjectiveRules.GetSpawnError(
					definition.attackMode,
					rawOptions.forceShieldTarget,
					rawOptions.canTargetShield
				)
			if objectiveError ~= nil then
				error(`[EnemySystem] {objectiveError}`, 2)
			end
			objective = rawOptions.objective
			-- Never commits to the generator: every generator branch keys off canTargetShield.
			canTargetShield = false
			-- An unprovoked target stays within the objective's anchor; that must lie inside this
			-- alien's spawn leash, or its strikes on that player would fail (canHitPlayer).
			if spawnCFrame ~= nil then
				local offset = spawnCFrame.Position - rawOptions.objective.position
				local anchorError = EnemyObjectiveRules.GetAnchorError(
					rawOptions.objective,
					math.sqrt(offset.X * offset.X + offset.Z * offset.Z),
					math.abs(offset.Y),
					definition.leashRadius
				)
				if anchorError ~= nil then
					error(`[EnemySystem] {anchorError}`, 2)
				end
			end
		end
	end
	if forceShieldTarget and not canTargetShield then
		error("[EnemySystem] forceShieldTarget cannot be true when canTargetShield is false", 2)
	end
	validateDefinition(enemyType, definition)
	local inert = definition.inert == true
	if inert then
		-- Never a raid alien: nothing may commit it to the generator.
		canTargetShield = false
	end
	if not openingRemains and not inert and not EnemySystem.HasLivingCapacity(1) then
		return nil
	end
	local id = HttpService:GenerateGUID(false)
	local rig = EnemyFactory.Create(enemyType, id, spawnCFrame)
	if rig == nil then
		return nil
	end
	if inert then
		rig.root.Anchored = true
	end
	local spawnMaxHealth =
		math.floor(OpeningRaidRules.GetMaxHealth(definition.maxHealth, openingRaid) * statMultiplier + 0.5)
	rig.humanoid.MaxHealth = spawnMaxHealth
	rig.humanoid.Health = spawnMaxHealth
	rig.model:SetAttribute("MaxHealth", spawnMaxHealth)
	rig.model:SetAttribute("Health", spawnMaxHealth)
	rig.model:SetAttribute("EnemySourceId", sourceId)
	rig.model:SetAttribute("CanTargetShield", canTargetShield)
	if objective ~= nil then
		rig.model:SetAttribute("EnemyObjectiveId", objective.id)
	end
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
		animations = if inert then {} else createAnimationSet(rig.animator, definition),
		damageFlash = createDamageFlash(rig.model),
		hitFlashRevision = 0,
		nextFullReactionAt = -math.huge,
		stunImmuneUntil = -math.huge,
		knockbackUntil = -math.huge,
		knockbackRevision = 0,
		autoRotateBeforeKnockback = rig.humanoid.AutoRotate,
		knockbackControlActive = false,
		knockbackAttachment = knockbackAttachment,
		knockbackVelocity = nil,
		dead = false,
		attacking = false,
		attackingGenerator = false,
		attackRevision = 0,
		attackFacingLocked = false,
		attackCommittedDirection = nil,
		windupEndsAt = 0,
		windupTrackedAt = 0,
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
		targetingGenerator = false,
		generatorFocusCommitted = false,
		generatorFocusArrived = false,
		forceShieldTarget = forceShieldTarget,
		damageMultiplier = statMultiplier,
		-- An inert enemy is never driven by the AI loop (and SetExternalControl won't release it).
		externallyControlled = inert,
		damageTakenScale = 1,
		canTargetShield = canTargetShield,
		isLatcher = EnemyLatchRules.IsLatcher(definition.generatorFuelDrainPerSecond),
		latched = false,
		objective = objective,
		objectiveReach = EnemyObjectiveRules.GetPlayerReach(
			objective,
			EnemyLatchRules.CanTargetPlayers(EnemyLatchRules.IsLatcher(definition.generatorFuelDrainPerSecond))
		),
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
	if EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, isGeneratorFocusActive()) then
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

	if not inert then
		scheduleNextWander(record)
		updateLocomotion(record)
	end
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

	-- Only a player can hurt an inert enemy (the Nest's core): a meteor must not destroy it unseen.
	amount *= if record.definition.inert == true and sourcePlayer == nil then 0 else record.damageTakenScale
	if amount <= 0 then
		-- Out of reach (a Burrower underground): no damage and no hit feedback.
		return {
			applied = false,
			killed = false,
			healthRatio = math.clamp(record.humanoid.Health / record.humanoid.MaxHealth, 0, 1),
		}
	end
	local previousHealth = record.humanoid.Health
	record.humanoid:TakeDamage(amount)
	local health = record.humanoid.Health
	local applied = health < previousHealth
	local inert = record.definition.inert == true
	if applied then
		flashDamage(record)
		if health <= 0 then
			playOptionalSound(record, PRESENTATION.KILL_SOUND_NAME, nil)
			emitOptionalParticles(record, PRESENTATION.KILL_PARTICLE_NAME, PRESENTATION.KILL_EMIT_COUNT)
			-- An inert enemy's kill credits nothing: no Index entry, quests or kill count.
			if sourcePlayer and isLivingRunPlayer(sourcePlayer) and not inert then
				enemyKilledSignal:Fire(sourcePlayer, record.model)
				-- Quests and the run's kill count: not for objective aliens (no farming).
				if EnemyObjectiveRules.GrantsKillRewards(record.objective ~= nil) then
					enemyDefeatedSignal:Fire(sourcePlayer, record.model)
				end
			end
		else
			-- Generator-focused aliens fight back too, on the way in as well as at the generator.
			-- Latchers never do.
			if
				sourcePlayer
				and not inert
				and isLivingRunPlayer(sourcePlayer)
				and EnemyLatchRules.CanTargetPlayers(record.isLatcher)
			then
				record.provokedPlayer = sourcePlayer
				record.provokedUntil = os.clock() + CONFIG.DAMAGE_AGGRO_SECONDS
				setTargetPlayer(record, sourcePlayer)
				record.targetingGenerator = false
				record.model:SetAttribute("TargetUserId", sourcePlayer.UserId)
				invalidatePath(record)
			end
			playOptionalSound(record, PRESENTATION.HIT_SOUND_NAME, nil)
			emitOptionalParticles(record, PRESENTATION.HIT_PARTICLE_NAME, PRESENTATION.HIT_EMIT_COUNT)
			if
				sourcePlayer
				and not record.externallyControlled
				and (options == nil or options.applyKnockback ~= false)
			then
				applyKnockback(record, sourcePlayer)
			end
			if sourcePlayer and isLivingRunPlayer(sourcePlayer) then
				hitByPlayerSignal:Fire(record.model, sourcePlayer)
			end
		end
	end
	return {
		applied = applied,
		killed = health <= 0,
		healthRatio = math.clamp(health / record.humanoid.MaxHealth, 0, 1),
	}
end

-- Sets an alien on `player` for `seconds`, as a hit from them does in Damage: it chases them past
-- its leash and lose radius until the time runs out or they die. Refused (false) for a dead, inert
-- or latching alien, or a player not alive in the run. An alien under external control keeps it
-- and takes it up when handed back. NestSystem calls it when the core is hit.
function EnemySystem.Provoke(model: Model, player: Player, seconds: number): boolean
	local record = recordsByModel[model]
	if
		record == nil
		or record.dead
		or record.definition.inert == true
		or not RunState.IsActive()
		or not isFiniteNumber(seconds)
		or seconds <= 0
		or not isLivingRunPlayer(player)
		or not EnemyLatchRules.CanTargetPlayers(record.isLatcher)
	then
		return false
	end
	local untilTime = os.clock() + seconds
	-- Never shortens a longer provocation by the same player (a direct hit's DAMAGE_AGGRO_SECONDS).
	if record.provokedPlayer == player then
		untilTime = math.max(untilTime, record.provokedUntil)
	end
	record.provokedPlayer = player
	record.provokedUntil = untilTime
	if not record.externallyControlled and record.targetPlayer ~= player then
		setTargetPlayer(record, player)
		record.targetingGenerator = false
		record.model:SetAttribute("TargetUserId", player.UserId)
		invalidatePath(record)
	end
	return true
end

-- Hands an alien's behaviour to another system or back (BurrowerSystem drives the Burrower while it
-- is buried, erupting, dazed or diving). While controlled, the AI loop skips it, its own clips are
-- stopped so the controller's play alone, and hits don't knock it back; it can still be damaged and
-- killed as usual. Released, it resumes from Idle with the melee AI. Returns false for an unknown
-- or dead alien.
function EnemySystem.SetExternalControl(model: Model, controlled: boolean): boolean
	local record = recordsByModel[model]
	if record == nil or record.dead then
		return false
	end
	if record.definition.inert == true then
		-- An inert enemy has no AI to hand back to.
		return controlled
	end
	if record.externallyControlled == controlled then
		return true
	end
	record.externallyControlled = controlled
	cancelPath(record)
	clearKnockbackVelocity(record)
	record.knockbackUntil = -math.huge
	if record.attacking then
		record.attacking = false
		record.attackingGenerator = false
		record.attackTargetPlayer = nil
		record.attackRevision += 1
		disconnectAttackMarker(record)
		setAttackTrail(record, false)
	end
	releaseAttackFacing(record)
	releaseMeleeInnerSlot(record)
	if controlled then
		stopAllAnimations(record)
		setTargetPlayer(record, nil)
		record.model:SetAttribute("TargetUserId", 0)
	else
		invalidatePath(record)
		setState(record, "Idle")
		updateLocomotion(record)
	end
	return true
end

function EnemySystem.IsExternallyControlled(model: Model): boolean
	local record = recordsByModel[model]
	return record ~= nil and record.externallyControlled
end

-- Scales the damage an alien takes from every source (0 ignores hits, 2 doubles them).
function EnemySystem.SetDamageTakenScale(model: Model, scale: number): boolean
	local record = recordsByModel[model]
	if record == nil or record.dead or not isFiniteNumber(scale) or scale < 0 then
		return false
	end
	record.damageTakenScale = scale
	return true
end

-- Moves the point its leash, wander and return-home are measured from (a Burrower that surfaced
-- somewhere new).
function EnemySystem.SetHome(model: Model, home: CFrame): boolean
	local record = recordsByModel[model]
	if record == nil or record.dead then
		return false
	end
	local position = home.Position
	if not (isFiniteNumber(position.X) and isFiniteNumber(position.Y) and isFiniteNumber(position.Z)) then
		return false
	end
	record.spawnCFrame = home
	return true
end

-- Holds every living alien within `radius` studs of `position` still for `seconds` (the Flare,
-- docs/specs/exploration-content.md). It is the hit reaction's control lock without the shove:
-- the attack in progress is cancelled, the alien stands in the Staggered state and cannot move
-- or attack until the lock ends, and a latched alien lets go of the generator (updateAliveRecord
-- keeps it unlatched for the whole lock). Returns how many aliens it stunned.
function EnemySystem.StunInRadius(position: Vector3, radius: number, seconds: number): number
	if
		not RunState.IsActive()
		or not isFiniteNumber(position.X)
		or not isFiniteNumber(position.Y)
		or not isFiniteNumber(position.Z)
		or not isFiniteNumber(radius)
		or radius <= 0
		or not isFiniteNumber(seconds)
		or seconds <= 0
	then
		return 0
	end
	local now = os.clock()
	local stunned = 0
	for _, record in recordsByModel do
		if
			record.dead
			or record.root.Parent == nil
			or record.root.Anchored
			or record.externallyControlled
			or now < record.stunImmuneUntil
			or (record.root.Position - position).Magnitude > radius
		then
			continue
		end
		-- Flares can't be chained into one long freeze: a stunned alien shrugs off the next one.
		record.stunImmuneUntil = now + seconds + STUN_IMMUNITY_SECONDS
		releaseMeleeInnerSlot(record)
		resetMovementRecovery(record, now)
		cancelPath(record)
		record.humanoid:Move(Vector3.zero, false)
		record.nextAttackAt = math.max(record.nextAttackAt, now + seconds)
		record.attacking = false
		record.attackingGenerator = false
		record.attackTargetPlayer = nil
		record.attackRevision += 1
		stopTrack(record.animations.attack)
		disconnectAttackMarker(record)
		setAttackTrail(record, false)
		releaseAttackFacing(record)
		record.knockbackUntil = math.max(record.knockbackUntil, now + seconds)
		setLatched(record, false)
		setState(record, "Staggered")
		stunned += 1
	end
	return stunned
end

export type NearbyEnemy = {
	model: Model,
	position: Vector3,
}

-- Living aliens whose root is within `radius` studs of `position`, with that root position
-- (meteor impacts, MeteorShowerSystem, which applies its own circle). Read-only.
function EnemySystem.GetLivingNear(position: Vector3, radius: number): { NearbyEnemy }
	local found: { NearbyEnemy } = {}
	if
		not isFiniteNumber(position.X)
		or not isFiniteNumber(position.Y)
		or not isFiniteNumber(position.Z)
		or not isFiniteNumber(radius)
		or radius <= 0
	then
		return found
	end
	for _, record in recordsByModel do
		if record.dead or record.root.Parent == nil or record.humanoid.Health <= 0 then
			continue
		end
		local rootPosition = record.root.Position
		if (rootPosition - position).Magnitude <= radius then
			table.insert(found, { model = record.model, position = rootPosition })
		end
	end
	return found
end

local function isLivingObjectiveRecord(record: EnemyRecord, objectiveId: string): boolean
	local objective = record.objective
	return objective ~= nil
		and objective.id == objectiveId
		and not record.dead
		and record.humanoid.Health > 0
		and record.model:IsDescendantOf(Workspace)
end

-- Living aliens sent at objective `objectiveId` (the Signal Beacon's own enemy budget).
function EnemySystem.CountObjectiveLiving(objectiveId: string): number
	local count = 0
	for _, record in recordsByModel do
		if isLivingObjectiveRecord(record, objectiveId) then
			count += 1
		end
	end
	return count
end

-- Living aliens latched onto objective `objectiveId` right now, optionally of one enemy type.
-- The objective's owner applies their drain; the generator never sees it.
function EnemySystem.CountObjectiveLatched(objectiveId: string, enemyType: string?): number
	local count = 0
	for _, record in recordsByModel do
		if
			record.latched
			and isLivingObjectiveRecord(record, objectiveId)
			and (enemyType == nil or record.enemyType == enemyType)
		then
			count += 1
		end
	end
	return count
end

-- Removes every living alien sent at objective `objectiveId` (the beacon finished, was lost or the
-- run reset). There is no retreat presentation to reuse, so they are destroyed outright (no
-- corpse); corpses of aliens already killed stay. Returns how many were removed.
function EnemySystem.EndObjective(objectiveId: string): number
	objectiveStrikeWarned[objectiveId] = nil
	local models: { Model } = {}
	for model, record in recordsByModel do
		local objective = record.objective
		if objective ~= nil and objective.id == objectiveId and not record.dead then
			table.insert(models, model)
		end
	end
	for _, model in models do
		model:Destroy()
	end
	return #models
end

-- A player-credited kill that pays out: daily quests and the run's kill count listen here.
-- Objective aliens' kills don't fire it (EnemyObjectiveRules.GrantsKillRewards).
function EnemySystem.OnEnemyDefeated(callback: (Player, Model) -> ()): RBXScriptConnection
	return enemyDefeatedSignal.Event:Connect(callback)
end

-- Every player-credited kill, objective aliens included. For records that pay nothing (the
-- Index's Defeated stage); a raid or POI kill fires both this and OnEnemyDefeated.
function EnemySystem.OnEnemyKilled(callback: (Player, Model) -> ()): RBXScriptConnection
	return enemyKilledSignal.Event:Connect(callback)
end

-- A living run player's hit landed on an alien and didn't kill it (inert enemies included).
function EnemySystem.OnHitByPlayer(callback: (Model, Player) -> ()): RBXScriptConnection
	return hitByPlayerSignal.Event:Connect(callback)
end

function EnemySystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	-- The first activation turns on generator focus for every living raid alien at once; refreshTarget
	-- and Spawn keep it on for the rest of the run.
	ShieldGenerator.OnPowerChanged(function(_isActive, hasEverActivated)
		if not EnemyGeneratorFocusRules.IsFocusActive(hasEverActivated, RunState.IsActive()) then
			return
		end
		for _, record in recordsByModel do
			if not record.dead and EnemyGeneratorFocusRules.ShouldCommit(record.canTargetShield, true) then
				commitGeneratorFocus(record)
			end
		end
	end)
	-- Life support is back: aliens that were hunting players return to the generator, unless a
	-- player provoked them or is close enough to engage (refreshTarget re-acquires those).
	ShieldGenerator.OnCriticalChanged(function(isCritical)
		if isCritical then
			return
		end
		for _, record in recordsByModel do
			local targetPlayer = record.targetPlayer
			if
				not record.dead
				and record.generatorFocusCommitted
				and targetPlayer ~= nil
				and not isActiveProvokedTarget(record, targetPlayer)
			then
				setTargetPlayer(record, nil)
				record.model:SetAttribute("TargetUserId", 0)
				invalidatePath(record)
			end
		end
	end)
	publishLatches()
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
			table.clear(lastPlayerAttackStartedAt)
			table.clear(lastRangedPlayerAttackStartedAt)
			table.clear(lastAnyPlayerAttackStartedAt)
			lastGeneratorAttackStartedAt = -math.huge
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
		publishLatches()
	end
end

return EnemySystem
