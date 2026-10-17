--!strict

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemyProjectileMath = require(script.Parent.Parent.Modules.EnemyProjectileMath)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type WeaponDefinition = RangedWeaponCatalog.WeaponDefinition

export type FireRequest = {
	source: Model,
	weaponId: string,
	origin: Vector3,
	direction: Vector3,
	damage: number,
	shieldDamageRawUnits: number,
	speedStudsPerSecond: number,
	maxDistanceStuds: number,
}

type ActiveProjectile = {
	source: Model,
	part: BasePart,
	weaponId: string,
	position: Vector3,
	direction: Vector3,
	damage: number,
	shieldDamageRawUnits: number,
	speedStudsPerSecond: number,
	maxDistanceStuds: number,
	distanceTraveled: number,
	radius: number,
	length: number,
	raycastParams: RaycastParams,
}

local CONFIG = GameConfig.ENEMIES.PROJECTILES
local ENEMY_CONFIG = GameConfig.ENEMIES
local PLAYER_PROJECTILE_CONFIG = GameConfig.RANGED_WEAPONS
local Packets = Network.Packets
local ASTRONAUT_COLLISION_GROUP_NAME = "RescueAstronauts"
local ASTRONAUT_FOLDER_NAME = "RescueAstronauts"
local RUNTIME_FOLDER_NAME = "Runtime"
local VECTOR_EPSILON = 1e-4

local EnemyProjectileSystem = {
	Priority = 84,
}

local activeProjectiles: { ActiveProjectile } = {}
local activeCountsBySource: { [Model]: number } = {}
local projectilesFolder: Folder? = nil
local initialized = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function isPositiveInteger(value: number): boolean
	return isFiniteNumber(value) and value > 0 and value % 1 == 0
end

local function ensureRuntimeFolder(): Folder
	local existing = Workspace:FindFirstChild(RUNTIME_FOLDER_NAME)
	if existing then
		if not existing:IsA("Folder") then
			error("[EnemyProjectileSystem] Workspace.Runtime must be a Folder", 3)
		end
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = RUNTIME_FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

local function ensureProjectilesFolder(): Folder
	if projectilesFolder and projectilesFolder.Parent then
		return projectilesFolder
	end

	local runtime = ensureRuntimeFolder()
	local existing = runtime:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if existing then
		if not existing:IsA("Folder") then
			error(`[EnemyProjectileSystem] {existing:GetFullName()} must be a Folder`, 3)
		end
		projectilesFolder = existing
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = CONFIG.RUNTIME_FOLDER_NAME
	folder.Parent = runtime
	projectilesFolder = folder
	return folder
end

local function registerCollisionGroup(groupName: string)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(groupName)
	end)
end

local function initializeCollisionGroups()
	local projectileGroup = CONFIG.COLLISION_GROUP_NAME
	for _, groupName in
		{
			projectileGroup,
			PLAYER_PROJECTILE_CONFIG.PROJECTILE_COLLISION_GROUP_NAME,
			ENEMY_CONFIG.PLAYER_COLLISION_GROUP_NAME,
			ENEMY_CONFIG.LIVE_COLLISION_GROUP_NAME,
			ENEMY_CONFIG.CORPSE_COLLISION_GROUP_NAME,
			ASTRONAUT_COLLISION_GROUP_NAME,
		}
	do
		registerCollisionGroup(groupName)
	end

	PhysicsService:CollisionGroupSetCollidable(projectileGroup, projectileGroup, false)
	PhysicsService:CollisionGroupSetCollidable(
		projectileGroup,
		PLAYER_PROJECTILE_CONFIG.PROJECTILE_COLLISION_GROUP_NAME,
		false
	)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, ENEMY_CONFIG.LIVE_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, ENEMY_CONFIG.CORPSE_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, ASTRONAUT_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, ENEMY_CONFIG.PLAYER_COLLISION_GROUP_NAME, true)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, "Default", true)
end

local function addFilterInstance(filter: { Instance }, seen: { [Instance]: boolean }, instance: Instance?)
	if instance and not seen[instance] then
		seen[instance] = true
		table.insert(filter, instance)
	end
end

local function createRaycastParams(source: Model): RaycastParams
	local runtime = ensureRuntimeFolder()
	local filter: { Instance } = {}
	local seen: { [Instance]: boolean } = {}
	addFilterInstance(filter, seen, source)
	addFilterInstance(filter, seen, runtime:FindFirstChild(ENEMY_CONFIG.RUNTIME_FOLDER_NAME))
	addFilterInstance(filter, seen, runtime:FindFirstChild(ASTRONAUT_FOLDER_NAME))
	addFilterInstance(filter, seen, WorldItemSystem.GetWorldItemsContainer())
	addFilterInstance(filter, seen, runtime:FindFirstChild(PLAYER_PROJECTILE_CONFIG.PROJECTILE_FOLDER_NAME))
	addFilterInstance(filter, seen, ensureProjectilesFolder())
	for _, corpse in CollectionService:GetTagged(ENEMY_CONFIG.CORPSE_TAG_NAME) do
		if corpse:IsDescendantOf(Workspace) then
			addFilterInstance(filter, seen, corpse)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = false
	params.CollisionGroup = CONFIG.COLLISION_GROUP_NAME
	return params
end

local function isLiveSource(source: Model): boolean
	if
		source.Parent == nil
		or not source:IsDescendantOf(Workspace)
		or not CollectionService:HasTag(source, ENEMY_CONFIG.TAG_NAME)
		or source:GetAttribute("EnemyDead") == true
	then
		return false
	end
	local humanoid = source:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function updateProjectilePart(projectile: ActiveProjectile)
	-- The simulated position is the collision tip; the visible bolt trails behind it.
	local center = projectile.position - projectile.direction * (projectile.length / 2)
	projectile.part.CFrame = CFrame.lookAt(center, center + projectile.direction)
end

local function destroyProjectileAt(index: number)
	local projectile = activeProjectiles[index]
	if projectile == nil then
		return
	end

	table.remove(activeProjectiles, index)
	local sourceCount = activeCountsBySource[projectile.source] or 0
	if sourceCount <= 1 then
		activeCountsBySource[projectile.source] = nil
	else
		activeCountsBySource[projectile.source] = sourceCount - 1
	end
	if projectile.part.Parent ~= nil then
		projectile.part:Destroy()
	end
end

local function clearAllProjectiles()
	for index = #activeProjectiles, 1, -1 do
		destroyProjectileAt(index)
	end
	table.clear(activeCountsBySource)
end

local function broadcastExplosion(projectile: ActiveProjectile, position: Vector3, normal: Vector3)
	if not isFiniteVector3(position) then
		return
	end
	local normalMagnitude = normal.Magnitude
	local safeNormal = if isFiniteVector3(normal)
			and isFiniteNumber(normalMagnitude)
			and normalMagnitude > VECTOR_EPSILON
		then normal / normalMagnitude
		else -projectile.direction
	Packets.RangedExplosion.sendToAll({
		weaponId = projectile.weaponId,
		position = position,
		normal = safeNormal,
	})
end

local function detonateProjectileAt(index: number, projectile: ActiveProjectile, position: Vector3, normal: Vector3)
	broadcastExplosion(projectile, position, normal)
	destroyProjectileAt(index)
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

local function damageHitPlayer(player: Player?, damage: number, sourcePosition: Vector3)
	if player == nil or not RunState.CanPlayerTakeDamage(player) then
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid and humanoid.Health > 0 then
		local healthBefore = humanoid.Health
		humanoid:TakeDamage(damage)
		if humanoid.Health < healthBefore then
			Packets.CombatDamageFeedback.sendTo({
				sourcePosition = sourcePosition,
				kind = Network.CombatDamageKind.Projectile,
			}, player)
		end
	end
end

local function isShieldProtectedHit(projectile: ActiveProjectile, player: Player?): boolean
	if
		player == nil
		or not RunState.IsPlayerAliveInRun(player)
		or not ShieldGenerator.IsActive()
		or ShieldGenerator.IsPositionInsideActiveShield(projectile.position)
	then
		return false
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return root ~= nil and root:IsA("BasePart") and ShieldGenerator.IsPositionInsideActiveShield(root.Position)
end

local function getShieldIntercept(projectile: ActiveProjectile, displacement: Vector3): (number?, Vector3?, Vector3?)
	if not ShieldGenerator.IsActive() then
		return nil, nil, nil
	end
	local center = ShieldGenerator.GetShieldCenter()
	local expandedRadius = ShieldGenerator.GetShieldRadius() + projectile.radius
	local fraction =
		EnemyProjectileMath.GetEnteringSegmentFraction(projectile.position, displacement, center, expandedRadius)
	if fraction == nil then
		return nil, nil, nil
	end

	local position = projectile.position + displacement * fraction
	local fromCenter = position - center
	local normal = if fromCenter.Magnitude > VECTOR_EPSILON then fromCenter.Unit else -projectile.direction
	return fraction, position, normal
end

local function stepProjectiles(deltaTime: number)
	if not isFiniteNumber(deltaTime) or deltaTime <= 0 then
		return
	end
	if not RunState.IsActive() then
		if #activeProjectiles > 0 then
			clearAllProjectiles()
		end
		return
	end

	for index = #activeProjectiles, 1, -1 do
		local projectile = activeProjectiles[index]
		if projectile.part.Parent == nil or not isLiveSource(projectile.source) then
			destroyProjectileAt(index)
			continue
		end

		local remainingDistance = projectile.maxDistanceStuds - projectile.distanceTraveled
		if remainingDistance <= VECTOR_EPSILON then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
			continue
		end

		local stepDistance = math.min(projectile.speedStudsPerSecond * deltaTime, remainingDistance)
		if not isFiniteNumber(stepDistance) or stepDistance <= VECTOR_EPSILON then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
			continue
		end

		local displacement = projectile.direction * stepDistance
		local result =
			Workspace:Spherecast(projectile.position, projectile.radius, displacement, projectile.raycastParams)
		local shieldFraction, shieldPosition, shieldNormal = getShieldIntercept(projectile, displacement)
		local shieldDistance = if shieldFraction then stepDistance * shieldFraction else nil
		if
			shieldDistance ~= nil
			and shieldPosition ~= nil
			and shieldNormal ~= nil
			and (result == nil or shieldDistance <= result.Distance + VECTOR_EPSILON)
		then
			ShieldGenerator.DamageShield(projectile.shieldDamageRawUnits)
			detonateProjectileAt(index, projectile, shieldPosition, shieldNormal)
			continue
		end
		if result then
			local hitPlayer = getHitPlayer(result.Instance)
			if isShieldProtectedHit(projectile, hitPlayer) then
				-- Root-based shield protection also covers limbs and accessories protruding past the sphere.
				local protectedPosition = shieldPosition
				local protectedNormal = shieldNormal
				if protectedPosition == nil or protectedNormal == nil then
					local remainingDisplacement = projectile.direction * remainingDistance
					local _, futurePosition, futureNormal = getShieldIntercept(projectile, remainingDisplacement)
					protectedPosition = futurePosition
					protectedNormal = futureNormal
				end
				ShieldGenerator.DamageShield(projectile.shieldDamageRawUnits)
				detonateProjectileAt(
					index,
					projectile,
					protectedPosition or result.Position,
					protectedNormal or result.Normal
				)
				continue
			end
			damageHitPlayer(hitPlayer, projectile.damage, projectile.source:GetPivot().Position)
			detonateProjectileAt(index, projectile, result.Position, result.Normal)
			continue
		end

		projectile.position += displacement
		projectile.distanceTraveled += stepDistance
		if projectile.distanceTraveled >= projectile.maxDistanceStuds - VECTOR_EPSILON then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
		else
			updateProjectilePart(projectile)
		end
	end
end

local function createProjectile(request: FireRequest, definition: WeaponDefinition, direction: Vector3): boolean
	if
		#activeProjectiles >= CONFIG.MAX_ACTIVE
		or (activeCountsBySource[request.source] or 0) >= CONFIG.MAX_PER_ENEMY
	then
		return false
	end

	local part = Instance.new("Part")
	part.Name = `{request.weaponId}EnemyProjectile`
	part.Size = Vector3.new(
		definition.projectileRadiusStuds * 2,
		definition.projectileRadiusStuds * 2,
		definition.projectileLengthStuds
	)
	part.Color = definition.projectileColor
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CollisionGroup = CONFIG.COLLISION_GROUP_NAME
	part:SetAttribute("WeaponId", request.weaponId)
	local enemyId = request.source:GetAttribute("EnemyId")
	if type(enemyId) == "string" then
		part:SetAttribute("SourceEnemyId", enemyId)
	end

	local projectile: ActiveProjectile = {
		source = request.source,
		part = part,
		weaponId = request.weaponId,
		position = request.origin,
		direction = direction,
		damage = request.damage,
		shieldDamageRawUnits = request.shieldDamageRawUnits,
		speedStudsPerSecond = request.speedStudsPerSecond,
		maxDistanceStuds = request.maxDistanceStuds,
		distanceTraveled = 0,
		radius = definition.projectileRadiusStuds,
		length = definition.projectileLengthStuds,
		raycastParams = createRaycastParams(request.source),
	}
	updateProjectilePart(projectile)
	part.Parent = ensureProjectilesFolder()
	table.insert(activeProjectiles, projectile)
	activeCountsBySource[request.source] = (activeCountsBySource[request.source] or 0) + 1
	return true
end

function EnemyProjectileSystem.Fire(request: FireRequest): boolean
	if
		not initialized
		or not RunState.IsActive()
		or typeof(request.source) ~= "Instance"
		or not request.source:IsA("Model")
		or type(request.weaponId) ~= "string"
		or request.weaponId == ""
		or typeof(request.origin) ~= "Vector3"
		or not isFiniteVector3(request.origin)
		or typeof(request.direction) ~= "Vector3"
		or not isFiniteVector3(request.direction)
		or not isFiniteNumber(request.damage)
		or request.damage <= 0
		or not isFiniteNumber(request.shieldDamageRawUnits)
		or request.shieldDamageRawUnits < 0
		or not isFiniteNumber(request.speedStudsPerSecond)
		or request.speedStudsPerSecond <= 0
		or not isFiniteNumber(request.maxDistanceStuds)
		or request.maxDistanceStuds <= 0
		or not isLiveSource(request.source)
	then
		return false
	end
	local directionMagnitude = request.direction.Magnitude
	if not isFiniteNumber(directionMagnitude) or directionMagnitude <= VECTOR_EPSILON then
		return false
	end
	local definition = RangedWeaponCatalog.Get(request.weaponId)
	if definition == nil then
		return false
	end

	return createProjectile(request, definition, request.direction / directionMagnitude)
end

function EnemyProjectileSystem.ClearSource(source: Model)
	for index = #activeProjectiles, 1, -1 do
		if activeProjectiles[index].source == source then
			destroyProjectileAt(index)
		end
	end
	activeCountsBySource[source] = nil
end

function EnemyProjectileSystem.Init()
	if initialized then
		return
	end
	if
		type(CONFIG.RUNTIME_FOLDER_NAME) ~= "string"
		or CONFIG.RUNTIME_FOLDER_NAME == ""
		or type(CONFIG.COLLISION_GROUP_NAME) ~= "string"
		or CONFIG.COLLISION_GROUP_NAME == ""
		or not isPositiveInteger(CONFIG.MAX_ACTIVE)
		or not isPositiveInteger(CONFIG.MAX_PER_ENEMY)
		or CONFIG.MAX_PER_ENEMY > CONFIG.MAX_ACTIVE
	then
		error("[EnemyProjectileSystem] GameConfig.ENEMIES.PROJECTILES is invalid", 2)
	end

	initializeCollisionGroups()
	ensureProjectilesFolder()
	RunState.OnStateChanged(function(state)
		if state == "Won" or state == "Lost" then
			clearAllProjectiles()
		end
	end)
	initialized = true
end

function EnemyProjectileSystem.Start()
	RunService.Heartbeat:Connect(stepProjectiles)
end

return EnemyProjectileSystem
