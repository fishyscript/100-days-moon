--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local EnemyFactory = require(script.Parent.Parent.Modules.EnemyFactory)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type StoredItem = GameTypes.StoredItem

type EnemyDefinition = {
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
	attackConeDegrees: number,
	shieldDamageRawUnits: number,
	corpseFuelValue: number,
	corpseExpires: boolean,
	agentRadius: number,
	agentHeight: number,
	agentCanJump: boolean,
	agentCanClimb: boolean,
	waypointSpacing: number,
	idleAnimationId: string,
	swingAnimationId: string,
	walkAnimationId: string,
	jumpAnimationId: string,
	fallAnimationId: string,
}

type AnimationSet = {
	idle: AnimationTrack?,
	walk: AnimationTrack?,
	jump: AnimationTrack?,
	fall: AnimationTrack?,
	swing: AnimationTrack?,
}

type CorpseState = "None" | "World" | "Stored" | "Consumed"

type EnemyRecord = {
	id: string,
	enemyType: string,
	definition: EnemyDefinition,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	spawnCFrame: CFrame,
	animations: AnimationSet,
	damageFlash: Highlight,
	hitFlashRevision: number,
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
	attackMarkerConnection: RBXScriptConnection?,
	nextAttackAt: number,
	attackCadenceOffsetSeconds: number,
	repositionUntil: number,
	behaviorIndex: number,
	behaviorAngleRadians: number,
	behaviorPhase: number,
	repositionDirection: number,
	targetPlayer: Player?,
	targetingShield: boolean,
	forceShieldTarget: boolean,
	canTargetShield: boolean,
	sourceId: string,
	nextWanderAt: number,
	pathRevision: number,
	pathRunning: boolean,
	pathComputing: boolean,
	lastPathAt: number,
	lastPathGoal: Vector3?,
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
}

local CONFIG = GameConfig.ENEMIES
local COORDINATION = CONFIG.COORDINATION
local HIT_REACTION = CONFIG.HIT_REACTION
local PRESENTATION = CONFIG.PRESENTATION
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

local recordsByModel: { [Model]: EnemyRecord } = {}
local recordsById: { [string]: EnemyRecord } = {}
local lastPlayerAttackStartedAt: { [Player]: number } = {}
local lastShieldAttackStartedAt = -math.huge
local initialized = false
local nextBehaviorIndex = 0

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.IgnoreWater = false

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

local function requirePositive(value: number, label: string)
	if not isFiniteNumber(value) or value <= 0 then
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
	if definition.displayName == "" or definition.templateName == "" then
		error(`[EnemySystem] {enemyType} must define displayName and templateName`, 2)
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
		attackConeDegrees = definition.attackConeDegrees,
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
	if definition.attackConeDegrees > 360 then
		error(`[EnemySystem] {enemyType}.attackConeDegrees cannot exceed 360`, 2)
	end
	if COORDINATION.INNER_RING_RADIUS_STUDS > definition.attackRange then
		error(`[EnemySystem] {enemyType}.attackRange must contain the inner engagement ring`, 2)
	end
end

local function validateConfig()
	requirePositive(UPDATE_INTERVAL_SECONDS, "GameConfig.ENEMIES.UPDATE_INTERVAL_SECONDS")
	requirePositive(CONFIG.GLOBAL_LIVING_CAP, "GameConfig.ENEMIES.GLOBAL_LIVING_CAP")
	requirePositive(CONFIG.PATH_RECOMPUTE_SECONDS, "GameConfig.ENEMIES.PATH_RECOMPUTE_SECONDS")
	requirePositive(CONFIG.PATH_GOAL_MOVE_THRESHOLD_STUDS, "GameConfig.ENEMIES.PATH_GOAL_MOVE_THRESHOLD_STUDS")
	requirePositive(CONFIG.WAYPOINT_REACHED_DISTANCE_STUDS, "GameConfig.ENEMIES.WAYPOINT_REACHED_DISTANCE_STUDS")
	requirePositive(CONFIG.WAYPOINT_TIMEOUT_SECONDS, "GameConfig.ENEMIES.WAYPOINT_TIMEOUT_SECONDS")
	requirePositive(PATH_RETRY_SECONDS, "GameConfig.ENEMIES.PATH_RETRY_SECONDS")
	requirePositive(COORDINATION.MAX_PLAYER_ATTACKERS, "GameConfig.ENEMIES.COORDINATION.MAX_PLAYER_ATTACKERS")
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
	if
		typeof(HIT_REACTION.FLASH_COLOR) ~= "Color3"
		or HIT_REACTION.FLASH_FILL_TRANSPARENCY < 0
		or HIT_REACTION.FLASH_FILL_TRANSPARENCY > 1
		or HIT_REACTION.FLASH_OUTLINE_TRANSPARENCY < 0
		or HIT_REACTION.FLASH_OUTLINE_TRANSPARENCY > 1
		or HIT_REACTION.KNOCKBACK_FORCE_SECONDS > HIT_REACTION.CONTROL_LOCK_SECONDS
	then
		error("[EnemySystem] GameConfig.ENEMIES.HIT_REACTION is invalid", 2)
	end
	if
		CONFIG.GLOBAL_LIVING_CAP % 1 ~= 0
		or COORDINATION.MAX_PLAYER_ATTACKERS % 1 ~= 0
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
	then
		error("[EnemySystem] GameConfig.ENEMIES.PRESENTATION is invalid", 2)
	end
	local testDefinition = getDefinition(CONFIG.TEST_ENEMY_TYPE)
	if testDefinition == nil then
		error(`[EnemySystem] Unknown test enemy type {tostring(CONFIG.TEST_ENEMY_TYPE)}`, 2)
	end
	validateDefinition(CONFIG.TEST_ENEMY_TYPE, testDefinition)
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
	return {
		idle = loadTrack(animator, "EnemyIdle", definition.idleAnimationId, Enum.AnimationPriority.Idle, true),
		walk = loadTrack(animator, "EnemyWalk", definition.walkAnimationId, Enum.AnimationPriority.Movement, true),
		jump = loadTrack(animator, "EnemyJump", definition.jumpAnimationId, Enum.AnimationPriority.Movement, false),
		fall = loadTrack(animator, "EnemyFall", definition.fallAnimationId, Enum.AnimationPriority.Movement, true),
		swing = loadTrack(animator, "EnemySwing", definition.swingAnimationId, Enum.AnimationPriority.Action, false),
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
	local sound = record.model:FindFirstChild(soundName, true)
	if (sound == nil or not sound:IsA("Sound")) and fallbackName then
		sound = record.model:FindFirstChild(fallbackName, true)
	end
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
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
	for _, track in record.animations :: any do
		if track ~= desired then
			stopTrack(track)
		end
	end
	if desired and not desired.IsPlaying then
		desired:Play(0.1)
	end
end

local function updateLocomotion(record: EnemyRecord)
	if record.dead then
		return
	end
	if record.attacking then
		for key, track in record.animations :: any do
			if key ~= "swing" then
				stopTrack(track)
			end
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

local function isPlayerTargetValid(record: EnemyRecord, player: Player, loseRadius: number): boolean
	if not RunState.IsPlayerAliveInRun(player) then
		return false
	end
	local root = getPlayerRoot(player)
	if root == nil then
		return false
	end
	if not record.canTargetShield and ShieldGenerator.IsPositionInsideActiveShield(root.Position) then
		return false
	end
	local spawnPosition = record.spawnCFrame.Position
	return (root.Position - record.root.Position).Magnitude <= loseRadius
		and (record.forceShieldTarget or (root.Position - spawnPosition).Magnitude <= record.definition.leashRadius)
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
	local targetPlayer = record.targetPlayer
	if targetPlayer and not isPlayerTargetValid(record, targetPlayer, record.definition.playerLoseRadius) then
		targetPlayer = nil
	end
	if targetPlayer == nil then
		targetPlayer = findNearestPlayer(record)
	end
	record.targetPlayer = targetPlayer

	if targetPlayer then
		record.targetingShield = false
		record.model:SetAttribute("TargetUserId", targetPlayer.UserId)
		return
	end

	local shieldDistance = getShieldSurfaceDistance(record.root.Position)
	if not record.canTargetShield then
		record.targetingShield = false
	elseif record.forceShieldTarget then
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

local function isInnerSlotCandidate(record: EnemyRecord, player: Player, now: number): boolean
	return not record.dead
		and record.root.Parent ~= nil
		and record.targetPlayer == player
		and not record.attackingShield
		and (
			record.attacking
			or (now >= record.knockbackUntil and now >= record.repositionUntil and now >= record.nextAttackAt)
		)
end

local function getHorizontalDistanceSquared(from: Vector3, to: Vector3): number
	local deltaX = from.X - to.X
	local deltaZ = from.Z - to.Z
	return deltaX * deltaX + deltaZ * deltaZ
end

local function getEngagementRank(record: EnemyRecord, player: Player, targetRoot: BasePart, now: number): number
	local rank = 1
	local distanceSquared = getHorizontalDistanceSquared(record.root.Position, targetRoot.Position)
	for _, other in recordsByModel do
		if other == record or not isInnerSlotCandidate(other, player, now) then
			continue
		end
		local otherDistanceSquared = getHorizontalDistanceSquared(other.root.Position, targetRoot.Position)
		if
			other.attacking
			or otherDistanceSquared < distanceSquared
			or (otherDistanceSquared == distanceSquared and other.behaviorIndex < record.behaviorIndex)
		then
			rank += 1
		end
	end
	return rank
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
	local standOff = math.max(1, record.definition.attackRange * 0.65) + repositionDistance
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

local function canHitShield(record: EnemyRecord): boolean
	if not record.canTargetShield or not ShieldGenerator.IsActive() then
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
	local head = record.model:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else record.root.Position
	local direction = surfacePoint - origin
	if direction.Magnitude <= ZERO_VECTOR_EPSILON then
		return true
	end
	refreshAttackLineOfSightFilter(record)
	return Workspace:Raycast(origin, direction, lineOfSightParams) == nil
end

local function invalidatePath(record: EnemyRecord)
	record.pathRevision += 1
	record.pathRunning = false
	record.pathComputing = false
	record.lastPathGoal = nil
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

	invalidatePath(record)
	record.humanoid:Move(Vector3.zero, false)
	record.attacking = false
	record.attackingShield = false
	record.attackRevision += 1
	stopTrack(record.animations.swing)
	disconnectAttackMarker(record)
	setAttackTrail(record, false)

	local now = os.clock()
	record.nextAttackAt = math.max(record.nextAttackAt, now + HIT_REACTION.CONTROL_LOCK_SECONDS)
	record.repositionUntil = now
	if not record.knockbackControlActive then
		record.autoRotateBeforeKnockback = record.humanoid.AutoRotate
		record.knockbackControlActive = true
	end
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
			record.humanoid.AutoRotate = record.autoRotateBeforeKnockback
			record.knockbackControlActive = false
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

local function moveToward(record: EnemyRecord, goal: Vector3, targetModel: Model?)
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

local function isInsideAttackCone(record: EnemyRecord, targetPosition: Vector3): boolean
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
	local halfAngle = math.rad(record.definition.attackConeDegrees / 2)
	return horizontalLook.Unit:Dot(horizontalOffset.Unit) >= math.cos(halfAngle)
end

local function canHitPlayer(record: EnemyRecord, player: Player): Humanoid?
	if not isPlayerTargetValid(record, player, record.definition.attackRange + CONFIG.ATTACK_RANGE_PADDING_STUDS) then
		return nil
	end
	local character = player.Character
	local targetRoot = getPlayerRoot(player)
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character == nil or targetRoot == nil or humanoid == nil or humanoid.Health <= 0 then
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

local function hasAttackSlot(record: EnemyRecord, player: Player?, attackShield: boolean, now: number): boolean
	local activeAttackers = 0
	for _, other in recordsByModel do
		if other == record or other.dead or not other.attacking then
			continue
		end
		if attackShield then
			if other.attackingShield then
				activeAttackers += 1
			end
		elseif player and not other.attackingShield and other.targetPlayer == player then
			activeAttackers += 1
		end
	end
	local limit = if attackShield then COORDINATION.MAX_SHIELD_ATTACKERS else COORDINATION.MAX_PLAYER_ATTACKERS
	if activeAttackers >= limit then
		return false
	end
	if attackShield then
		return now - lastShieldAttackStartedAt >= COORDINATION.SHIELD_ATTACK_START_SPACING_SECONDS
	end
	return player ~= nil
		and now - (lastPlayerAttackStartedAt[player] or -math.huge)
			>= COORDINATION.PLAYER_ATTACK_START_SPACING_SECONDS
end

local function finishAttack(record: EnemyRecord, revision: number, shouldReposition: boolean)
	if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
		return
	end
	record.attacking = false
	record.attackingShield = false
	disconnectAttackMarker(record)
	setAttackTrail(record, false)
	if shouldReposition then
		record.repositionUntil = os.clock() + COORDINATION.REPOSITION_SECONDS
		setState(record, "Repositioning")
	end
end

local function beginAttack(record: EnemyRecord, player: Player?, attackShield: boolean): boolean
	local now = os.clock()
	if
		(attackShield and not record.canTargetShield)
		or record.attacking
		or now < record.nextAttackAt
		or not hasAttackSlot(record, player, attackShield, now)
	then
		return false
	end
	if attackShield then
		lastShieldAttackStartedAt = now
	elseif player then
		lastPlayerAttackStartedAt[player] = now
	end
	record.attacking = true
	record.attackingShield = attackShield
	local attackInterval = math.max(
		record.definition.attackCooldownSeconds + record.attackCadenceOffsetSeconds,
		record.definition.attackWindupSeconds + record.definition.attackRecoverySeconds
	)
	record.nextAttackAt = now + attackInterval
	record.attackRevision += 1
	local revision = record.attackRevision
	cancelPath(record)
	setState(record, "Windup")
	setAttackTrail(record, false)
	playOptionalSound(record, PRESENTATION.WINDUP_SOUND_NAME, nil)
	emitOptionalParticles(record, PRESENTATION.WINDUP_PARTICLE_NAME, PRESENTATION.WINDUP_EMIT_COUNT)

	local targetPosition = if attackShield
		then ShieldGenerator.GetShieldCenter()
		else if player then (getPlayerRoot(player) or record.root).Position else record.root.Position
	facePosition(record, targetPosition)
	local swing = record.animations.swing
	local strikeResolved = false
	local earliestStrikeAt = now + record.definition.attackWindupSeconds
	task.delay(record.definition.attackWindupSeconds, function()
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
		if attackShield then
			if canHitShield(record) then
				ShieldGenerator.DamageShield(record.definition.shieldDamageRawUnits)
			end
		elseif player then
			local targetHumanoid = canHitPlayer(record, player)
			if targetHumanoid then
				targetHumanoid:TakeDamage(record.definition.attackDamage)
			end
		end
		if recordsByModel[record.model] ~= record or record.dead or record.attackRevision ~= revision then
			return
		end
		setState(record, "Recovering")
		task.delay(record.definition.attackRecoverySeconds, function()
			finishAttack(record, revision, true)
		end)
	end
	if swing then
		disconnectAttackMarker(record)
		record.attackMarkerConnection = swing
			:GetMarkerReachedSignal(PRESENTATION.ATTACK_ANIMATION_MARKER)
			:Connect(function()
				local remainingWindup = earliestStrikeAt - os.clock()
				if remainingWindup > 0 then
					task.delay(remainingWindup, resolveStrike)
				else
					resolveStrike()
				end
			end)
		swing:Play(0.08)
	end
	task.delay(record.definition.attackWindupSeconds + PRESENTATION.ATTACK_MARKER_FALLBACK_GRACE_SECONDS, resolveStrike)
	return true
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
			record.attackRevision += 1
			disconnectAttackMarker(record)
			setAttackTrail(record, false)
		end
		record.targetPlayer = nil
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
			record.targetPlayer = nil
			return
		end
		if
			isPlayerProtectedByShield(player) and not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
		then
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
			local engagementRank = getEngagementRank(record, player, targetRoot, now)
			local hasInnerSlot = isInnerSlotCandidate(record, player, now)
				and engagementRank <= COORDINATION.MAX_PLAYER_ATTACKERS
			local targetDistance = (targetRoot.Position - record.root.Position).Magnitude
			if repositioning then
				setState(record, "Repositioning")
				moveToward(record, getPlayerEngagementGoal(record, targetRoot, true), player.Character)
			elseif hasInnerSlot and targetDistance <= record.definition.attackRange then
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

	if record.targetingShield then
		local shieldActive = ShieldGenerator.IsActive()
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
	_context: SackSystem.RestoreContext,
	_player: Player?
): boolean
	if item.kind ~= "EnemyCorpse" then
		return false
	end
	local record = recordsById[item.corpseId]
	if
		record == nil
		or not record.dead
		or record.corpseState ~= "Stored"
		or record.model.Parent ~= getStoredCorpseFolder()
	then
		return false
	end

	record.model:TranslateBy(position - record.root.Position)
	record.model.Parent = WorldItemSystem.GetWorldItemsContainer()
	record.corpseState = "World"
	setCollisionGroup(record.model, CORPSE_COLLISION_GROUP)
	if registerCorpse(record, item.fuelValue) then
		return true
	end

	record.corpseState = "Stored"
	record.model.Parent = getStoredCorpseFolder()
	return false
end

registerCorpse = function(record: EnemyRecord, fuelValueOverride: number?): boolean
	if record.model.Parent ~= WorldItemSystem.GetWorldItemsContainer() then
		record.model.Parent = WorldItemSystem.GetWorldItemsContainer()
	end
	local fuelValue = fuelValueOverride or record.definition.corpseFuelValue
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

function EnemySystem.Spawn(enemyType: string, spawnCFrame: CFrame?, options: SpawnOptions?): Model?
	local definition = getDefinition(enemyType)
	if definition == nil then
		warn(`[EnemySystem] Cannot spawn unknown enemy type {enemyType}`)
		return nil
	end
	local forceShieldTarget = false
	local canTargetShield = true
	local sourceId = DEFAULT_SOURCE_ID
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
		forceShieldTarget = rawOptions.forceShieldTarget == true
		canTargetShield = rawOptions.canTargetShield ~= false
		sourceId = rawOptions.sourceId or DEFAULT_SOURCE_ID
	end
	if forceShieldTarget and not canTargetShield then
		error("[EnemySystem] forceShieldTarget cannot be true when canTargetShield is false", 2)
	end
	validateDefinition(enemyType, definition)
	if not EnemySystem.HasLivingCapacity(1) then
		return nil
	end
	local id = HttpService:GenerateGUID(false)
	local rig = EnemyFactory.Create(enemyType, id, spawnCFrame)
	if rig == nil then
		return nil
	end
	rig.model:SetAttribute("EnemySourceId", sourceId)
	rig.model:SetAttribute("CanTargetShield", canTargetShield)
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
		spawnCFrame = spawnCFrame or rig.model:GetPivot(),
		animations = createAnimationSet(rig.animator, definition),
		damageFlash = createDamageFlash(rig.model),
		hitFlashRevision = 0,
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
		attackMarkerConnection = nil,
		nextAttackAt = spawnedAt + behaviorPhase * COORDINATION.ATTACK_START_JITTER_MAX_SECONDS,
		attackCadenceOffsetSeconds = attackCadenceOffsetSeconds,
		repositionUntil = -math.huge,
		behaviorIndex = behaviorIndex,
		behaviorAngleRadians = behaviorAngleRadians,
		behaviorPhase = behaviorPhase,
		repositionDirection = if behaviorIndex % 2 == 0 then 1 else -1,
		targetPlayer = nil,
		targetingShield = false,
		forceShieldTarget = forceShieldTarget,
		canTargetShield = canTargetShield,
		sourceId = sourceId,
		nextWanderAt = os.clock(),
		pathRevision = 0,
		pathRunning = false,
		pathComputing = false,
		lastPathAt = -math.huge,
		lastPathGoal = nil,
		corpseState = "None",
		healthConnection = nil,
		deathConnection = nil,
		destroyingConnection = nil,
	}
	recordsByModel[rig.model] = record
	recordsById[id] = record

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
		else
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

function EnemySystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	EnemyFactory.InitCollisionGroups()
	getStoredCorpseFolder()
	if not SackSystem.RegisterRestorer("EnemyCorpse", restoreStoredCorpse) then
		error("[EnemySystem] EnemyCorpse sack restorer was already registered", 2)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastPlayerAttackStartedAt[player] = nil
	end)

	RunState.OnStateChanged(function(state)
		if state == "Won" or state == "Lost" then
			table.clear(lastPlayerAttackStartedAt)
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
