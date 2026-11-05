--!strict

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemySystem = require(script.Parent.EnemySystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type WeaponDefinition = RangedWeaponCatalog.WeaponDefinition
export type RejoinChargeSnapshot = { [string]: number }

type FireRequest = {
	sequence: number,
	aimPosition: Vector3,
}

type RechargeRequest = {
	sequence: number,
	item: Instance,
	revision: number,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type ActiveProjectile = {
	part: BasePart,
	owner: Player,
	sequence: number,
	definition: WeaponDefinition,
	position: Vector3,
	direction: Vector3,
	distanceTraveled: number,
	lifetimeRemaining: number,
	raycastParams: RaycastParams,
}

local CONFIG = GameConfig.RANGED_WEAPONS
local Packets = Network.Packets
local RejectReason = Network.RangedRejectReason
local DAMAGE_OPTIONS: EnemySystem.DamageOptions = table.freeze({
	applyKnockback = false,
})
local ASTRONAUT_COLLISION_GROUP_NAME = "RescueAstronauts"
local HOTBAR_SLOT_ATTRIBUTE_PREFIX = "HotbarSlot"
local HOTBAR_SLOT_ATTRIBUTE_SUFFIX = "ItemType"
local VECTOR_EPSILON = 1e-4

local RangedWeaponSystem = {
	Priority = 87,
}

local chargeByPlayer: { [Player]: { [string]: number } } = {}
local nextFireAllowedAt: { [Player]: number } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local activeProjectileCounts: { [Player]: number } = {}
local batteryUsedCallbacks: { (Player, string) -> () } = {}
local activeProjectiles: { ActiveProjectile } = {}
local projectilesFolder: Folder? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function getHotbarSlotAttributeName(slot: number): string
	return `{HOTBAR_SLOT_ATTRIBUTE_PREFIX}{slot}{HOTBAR_SLOT_ATTRIBUTE_SUFFIX}`
end

local function ensureProjectilesFolder(): Folder
	if projectilesFolder and projectilesFolder.Parent then
		return projectilesFolder
	end
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime == nil then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = Workspace
	elseif not runtime:IsA("Folder") then
		error("[RangedWeaponSystem] Workspace.Runtime must be a Folder", 2)
	end

	local existing = runtime:FindFirstChild(CONFIG.PROJECTILE_FOLDER_NAME)
	if existing and not existing:IsA("Folder") then
		error(`[RangedWeaponSystem] {existing:GetFullName()} must be a Folder`, 2)
	end
	local folder = existing :: Folder?
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = CONFIG.PROJECTILE_FOLDER_NAME
		folder.Parent = runtime
	end
	projectilesFolder = folder
	return folder
end

local function registerCollisionGroup(groupName: string)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(groupName)
	end)
end

local function initializeCollisionGroups()
	local projectileGroup = CONFIG.PROJECTILE_COLLISION_GROUP_NAME
	for _, groupName in
		{
			projectileGroup,
			GameConfig.ENEMIES.PLAYER_COLLISION_GROUP_NAME,
			GameConfig.ENEMIES.LIVE_COLLISION_GROUP_NAME,
			GameConfig.ENEMIES.CORPSE_COLLISION_GROUP_NAME,
			ASTRONAUT_COLLISION_GROUP_NAME,
		}
	do
		registerCollisionGroup(groupName)
	end

	PhysicsService:CollisionGroupSetCollidable(projectileGroup, projectileGroup, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, GameConfig.ENEMIES.PLAYER_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, GameConfig.ENEMIES.CORPSE_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, ASTRONAUT_COLLISION_GROUP_NAME, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, GameConfig.ENEMIES.LIVE_COLLISION_GROUP_NAME, true)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, "Default", true)
end

local function syncToolAttributes(player: Player, weaponId: string, charge: number, maximumCharge: number)
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if container == nil then
			continue
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("ItemType") == weaponId then
				child:SetAttribute(CONFIG.TOOL_CHARGE_ATTRIBUTE_NAME, charge)
				child:SetAttribute(CONFIG.TOOL_MAX_CHARGE_ATTRIBUTE_NAME, maximumCharge)
			end
		end
	end
end

local function setCharge(player: Player, definition: WeaponDefinition, value: number): number
	local playerCharges = chargeByPlayer[player]
	if playerCharges == nil then
		playerCharges = {}
		chargeByPlayer[player] = playerCharges
	end
	local charge = math.clamp(math.floor(value), 0, definition.maxCharge)
	playerCharges[definition.id] = charge
	player:SetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id), charge)
	player:SetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id), definition.maxCharge)
	syncToolAttributes(player, definition.id, charge, definition.maxCharge)
	return charge
end

local function getCharge(player: Player, definition: WeaponDefinition): number
	local playerCharges = chargeByPlayer[player]
	local charge = if playerCharges then playerCharges[definition.id] else nil
	if charge == nil then
		return setCharge(player, definition, definition.maxCharge)
	end
	return charge
end

local function playerOwnsWeapon(player: Player, weaponId: string): boolean
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		if player:GetAttribute(getHotbarSlotAttributeName(slot)) == weaponId then
			return true
		end
	end
	return false
end

local function syncOwnedWeapons(player: Player)
	if player.Parent ~= Players then
		return
	end
	local playerCharges = chargeByPlayer[player]
	if playerCharges == nil then
		playerCharges = {}
		chargeByPlayer[player] = playerCharges
	end
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		if playerOwnsWeapon(player, definition.id) then
			local charge = getCharge(player, definition)
			syncToolAttributes(player, definition.id, charge, definition.maxCharge)
		else
			playerCharges[definition.id] = nil
			player:SetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id), nil)
			player:SetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id), nil)
		end
	end
end

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player]
	if window == nil or now - window.startedAt >= CONFIG.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end
	if window.count >= CONFIG.MAX_REQUESTS_PER_SECOND then
		return false
	end
	window.count += 1
	return true
end

local function getMuzzlePosition(tool: Tool): Vector3?
	local muzzle: Attachment? = nil
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("Attachment") and descendant.Name == CONFIG.MUZZLE_ATTACHMENT_NAME then
			if muzzle ~= nil then
				return nil
			end
			muzzle = descendant
		end
	end
	if muzzle == nil then
		return nil
	end

	local parent = muzzle.Parent
	if parent and (parent:IsA("BasePart") or parent:IsA("Bone")) then
		return muzzle.WorldPosition
	elseif parent == tool then
		local handle = tool:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return (handle.CFrame * muzzle.CFrame).Position
		end
	end
	return nil
end

local function createProjectileRaycastParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {
		character,
		ensureProjectilesFolder(),
		WorldItemSystem.GetWorldItemsContainer(),
	}
	params.IgnoreWater = false
	params.CollisionGroup = CONFIG.PROJECTILE_COLLISION_GROUP_NAME
	return params
end

local function validateMuzzle(player: Player, tool: Tool): (Vector3?, RaycastParams?, RaycastResult?)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character == nil or root == nil or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	local muzzlePosition = getMuzzlePosition(tool)
	if
		muzzlePosition == nil
		or not isFiniteVector3(muzzlePosition)
		or (muzzlePosition - root.Position).Magnitude > CONFIG.MAX_MUZZLE_DISTANCE_STUDS
	then
		return nil, nil, nil
	end

	local params = createProjectileRaycastParams(character)
	local head = character:FindFirstChild("Head")
	local clearanceOrigin = if head and head:IsA("BasePart") then head.Position else root.Position
	local clearanceDirection = muzzlePosition - clearanceOrigin
	if clearanceDirection.Magnitude > VECTOR_EPSILON then
		local obstruction = Workspace:Raycast(clearanceOrigin, clearanceDirection, params)
		if obstruction ~= nil then
			local enemy = EnemySystem.ResolveEnemy(obstruction.Instance)
			if enemy == nil or not EnemySystem.IsAlive(enemy) then
				return nil, nil, nil
			end
			return muzzlePosition, params, obstruction
		end
	end
	return muzzlePosition, params, nil
end

local function updateProjectilePart(projectile: ActiveProjectile)
	-- position is the leading collision tip; the visible bolt trails behind it.
	local center = projectile.position - projectile.direction * (projectile.definition.projectileLengthStuds / 2)
	projectile.part.CFrame = CFrame.lookAt(center, center + projectile.direction)
end

local function destroyProjectileAt(index: number)
	local projectile = activeProjectiles[index]
	if projectile == nil then
		return
	end
	table.remove(activeProjectiles, index)
	local ownerCount = activeProjectileCounts[projectile.owner] or 0
	activeProjectileCounts[projectile.owner] = math.max(0, ownerCount - 1)
	if projectile.part.Parent ~= nil then
		projectile.part:Destroy()
	end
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
		weaponId = projectile.definition.id,
		position = position,
		normal = safeNormal,
	})
end

local function detonateProjectileAt(index: number, projectile: ActiveProjectile, position: Vector3, normal: Vector3)
	broadcastExplosion(projectile, position, normal)
	destroyProjectileAt(index)
end

local function clearProjectiles(owner: Player?)
	for index = #activeProjectiles, 1, -1 do
		if owner == nil or activeProjectiles[index].owner == owner then
			destroyProjectileAt(index)
		end
	end
	if owner == nil then
		table.clear(activeProjectileCounts)
	else
		activeProjectileCounts[owner] = nil
	end
end

local function createProjectile(
	player: Player,
	sequence: number,
	definition: WeaponDefinition,
	position: Vector3,
	direction: Vector3,
	raycastParams: RaycastParams
): number?
	if
		#activeProjectiles >= CONFIG.MAX_ACTIVE_PROJECTILES
		or (activeProjectileCounts[player] or 0) >= CONFIG.MAX_ACTIVE_PROJECTILES_PER_PLAYER
	then
		return nil
	end

	local part = Instance.new("Part")
	part.Name = `{definition.id}Projectile`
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
	part.CollisionGroup = CONFIG.PROJECTILE_COLLISION_GROUP_NAME
	part:SetAttribute("WeaponId", definition.id)
	part:SetAttribute("OwnerUserId", player.UserId)

	local projectile: ActiveProjectile = {
		part = part,
		owner = player,
		sequence = sequence,
		definition = definition,
		position = position,
		direction = direction,
		distanceTraveled = 0,
		lifetimeRemaining = definition.projectileLifetimeSeconds,
		raycastParams = raycastParams,
	}
	updateProjectilePart(projectile)
	part.Parent = ensureProjectilesFolder()
	table.insert(activeProjectiles, projectile)
	activeProjectileCounts[player] = (activeProjectileCounts[player] or 0) + 1
	return #activeProjectiles
end

local function handleProjectileImpact(index: number, projectile: ActiveProjectile, result: RaycastResult)
	local target = EnemySystem.ResolveEnemy(result.Instance)
	local killed = false
	local healthRatio = 0
	if target and EnemySystem.IsAlive(target) then
		local humanoid = target:FindFirstChildOfClass("Humanoid")
		local previousHealth = if humanoid then humanoid.Health else 0
		local sourceId = target:GetAttribute(GameConfig.RAIDS.PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME)
		local damageResult = EnemySystem.Damage(target, projectile.definition.damage, projectile.owner, DAMAGE_OPTIONS)
		if damageResult.applied then
			killed = damageResult.killed
			healthRatio = damageResult.healthRatio
			TutorialProgressSystem.RecordAcceptedAction(projectile.owner, "HitEnemy", {
				weaponId = projectile.definition.id,
			})
			OnboardingAnalyticsSystem.RecordCombatAction(
				projectile.owner,
				"Hit",
				if humanoid then math.max(0, previousHealth - humanoid.Health) else 0,
				if type(sourceId) == "string" then sourceId else nil
			)
			if damageResult.killed then
				OnboardingAnalyticsSystem.RecordCombatAction(
					projectile.owner,
					"Kill",
					nil,
					if type(sourceId) == "string" then sourceId else nil
				)
			end
		else
			target = nil
		end
	else
		target = nil
	end

	if projectile.owner.Parent == Players then
		Packets.RangedImpact.sendTo({
			sequence = projectile.sequence,
			position = result.Position,
			normal = result.Normal,
			target = target,
			killed = killed,
			healthRatio = healthRatio,
		}, projectile.owner)
	end
	detonateProjectileAt(index, projectile, result.Position, result.Normal)
end

local function sendFireResult(
	player: Player,
	request: FireRequest,
	accepted: boolean,
	reason: number,
	definition: WeaponDefinition?
)
	if player.Parent ~= Players then
		return
	end
	local charge = if definition then getCharge(player, definition) else 0
	Packets.RangedFireResult.sendTo({
		sequence = request.sequence,
		accepted = accepted,
		reason = reason,
		charge = charge,
		maxCharge = if definition then definition.maxCharge else 0,
	}, player)
end

local function handleFireRequest(player: Player, request: FireRequest)
	if player.Parent ~= Players or not allowRequest(player) then
		return
	end
	if not RunState.CanPlayerAct(player, "Combat") then
		sendFireResult(player, request, false, RejectReason.InvalidState, nil)
		return
	end

	local weaponId, tool = LoadoutSystem.GetEquippedItem(player)
	local definition = if weaponId then RangedWeaponCatalog.Get(weaponId) else nil
	if definition == nil or tool == nil then
		sendFireResult(player, request, false, RejectReason.NotEquipped, nil)
		return
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		sendFireResult(player, request, false, RejectReason.Busy, definition)
		return
	end
	if not isFiniteVector3(request.aimPosition) then
		sendFireResult(player, request, false, RejectReason.InvalidAim, definition)
		return
	end

	local now = os.clock()
	local nextAllowedAt = nextFireAllowedAt[player] or -math.huge
	if now < nextAllowedAt - CONFIG.SERVER_COOLDOWN_GRACE_SECONDS then
		sendFireResult(player, request, false, RejectReason.Cooldown, definition)
		return
	end
	local charge = getCharge(player, definition)
	if charge < definition.chargePerShot then
		sendFireResult(player, request, false, RejectReason.Empty, definition)
		return
	end
	if
		#activeProjectiles >= CONFIG.MAX_ACTIVE_PROJECTILES
		or (activeProjectileCounts[player] or 0) >= CONFIG.MAX_ACTIVE_PROJECTILES_PER_PLAYER
	then
		sendFireResult(player, request, false, RejectReason.Capacity, definition)
		return
	end

	local muzzlePosition, raycastParams, muzzleImpact = validateMuzzle(player, tool)
	if muzzlePosition == nil or raycastParams == nil then
		sendFireResult(player, request, false, RejectReason.InvalidMuzzle, definition)
		return
	end
	local aimOffset = request.aimPosition - muzzlePosition
	local aimDistance = aimOffset.Magnitude
	local maximumAimDistance = definition.detonationDistanceStuds + CONFIG.MAX_AIM_DISTANCE_PADDING_STUDS
	if
		not isFiniteVector3(aimOffset)
		or not isFiniteNumber(aimDistance)
		or aimDistance <= VECTOR_EPSILON
		or aimDistance > maximumAimDistance
	then
		sendFireResult(player, request, false, RejectReason.InvalidAim, definition)
		return
	end
	local direction = aimOffset / aimDistance
	if not isFiniteVector3(direction) or direction.Magnitude <= VECTOR_EPSILON then
		sendFireResult(player, request, false, RejectReason.InvalidAim, definition)
		return
	end
	local projectileIndex =
		createProjectile(player, request.sequence, definition, muzzlePosition, direction, raycastParams)
	if projectileIndex == nil then
		sendFireResult(player, request, false, RejectReason.Capacity, definition)
		return
	end

	nextFireAllowedAt[player] = now + definition.fireIntervalSeconds
	setCharge(player, definition, charge - definition.chargePerShot)
	sendFireResult(player, request, true, RejectReason.None, definition)
	if muzzleImpact ~= nil then
		local projectile = activeProjectiles[projectileIndex]
		if projectile ~= nil then
			handleProjectileImpact(projectileIndex, projectile, muzzleImpact)
		end
	end
end

local function sendRechargeResult(
	player: Player,
	request: RechargeRequest,
	accepted: boolean,
	reason: number,
	definition: WeaponDefinition?,
	restored: number
)
	if player.Parent ~= Players then
		return
	end
	local charge = if definition then getCharge(player, definition) else 0
	Packets.RangedRechargeResult.sendTo({
		sequence = request.sequence,
		accepted = accepted,
		reason = reason,
		charge = charge,
		maxCharge = if definition then definition.maxCharge else 0,
		restored = restored,
	}, player)
end

local function handleRechargeRequest(player: Player, request: RechargeRequest)
	if player.Parent ~= Players or not allowRequest(player) then
		return
	end
	local canUseHeldCraftedOutput = WorldItemSystem.CanUseHeldCraftedOutput(player, request.item, request.revision)
	if not RunState.CanPlayerAct(player) and not canUseHeldCraftedOutput then
		sendRechargeResult(player, request, false, RejectReason.InvalidState, nil, 0)
		return
	end

	local weaponId, tool = LoadoutSystem.GetEquippedItem(player, canUseHeldCraftedOutput)
	local definition = if weaponId then RangedWeaponCatalog.Get(weaponId) else nil
	if definition == nil or tool == nil then
		sendRechargeResult(player, request, false, RejectReason.NotEquipped, nil, 0)
		return
	end
	local charge = getCharge(player, definition)
	if charge >= definition.maxCharge then
		sendRechargeResult(player, request, false, RejectReason.FullCharge, definition, 0)
		return
	end
	if not request.item:IsA("BasePart") then
		sendRechargeResult(player, request, false, RejectReason.InvalidBattery, definition, 0)
		return
	end
	local draggedItem = WorldItemSystem.GetDraggedItem(player)
	if draggedItem ~= nil and draggedItem ~= request.item then
		sendRechargeResult(player, request, false, RejectReason.Busy, definition, 0)
		return
	end

	local rechargeDefinition = RangedWeaponCatalog.GetRechargeItem(definition.rechargeItemType)
	if rechargeDefinition == nil then
		sendRechargeResult(player, request, false, RejectReason.InvalidBattery, definition, 0)
		return
	end
	local consumedItemType =
		WorldItemSystem.ConsumeNearbyWorldItem(player, request.item, rechargeDefinition.itemType, request.revision)
	if consumedItemType ~= rechargeDefinition.itemType then
		sendRechargeResult(player, request, false, RejectReason.InvalidBattery, definition, 0)
		return
	end

	local restored = math.min(rechargeDefinition.chargeRestore, definition.maxCharge - charge)
	setCharge(player, definition, charge + restored)
	sendRechargeResult(player, request, true, RejectReason.None, definition, restored)
	for _, callback in batteryUsedCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, rechargeDefinition.itemType)
		end, debug.traceback)
		if not succeeded then
			warn(`[RangedWeaponSystem] Battery-used callback failed:\n{message}`)
		end
	end
end

local function stepProjectiles(deltaTime: number)
	if not isFiniteNumber(deltaTime) or deltaTime <= 0 then
		return
	end
	for index = #activeProjectiles, 1, -1 do
		local projectile = activeProjectiles[index]
		if projectile.part.Parent == nil then
			destroyProjectileAt(index)
			continue
		end

		local remainingDetonationDistance = projectile.definition.detonationDistanceStuds - projectile.distanceTraveled
		if projectile.lifetimeRemaining <= 0 or remainingDetonationDistance <= VECTOR_EPSILON then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
			continue
		end

		local stepDuration = math.min(deltaTime, projectile.lifetimeRemaining)
		local stepDistance =
			math.min(projectile.definition.projectileSpeedStudsPerSecond * stepDuration, remainingDetonationDistance)
		if stepDistance <= VECTOR_EPSILON then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
			continue
		end
		local displacement = projectile.direction * stepDistance
		local result = Workspace:Spherecast(
			projectile.position,
			projectile.definition.projectileRadiusStuds,
			displacement,
			projectile.raycastParams
		)
		if result then
			handleProjectileImpact(index, projectile, result)
			continue
		end

		projectile.position += displacement
		projectile.distanceTraveled += stepDistance
		projectile.lifetimeRemaining -= stepDistance / projectile.definition.projectileSpeedStudsPerSecond
		if
			projectile.lifetimeRemaining <= 0
			or projectile.distanceTraveled >= projectile.definition.detonationDistanceStuds - VECTOR_EPSILON
		then
			detonateProjectileAt(index, projectile, projectile.position, -projectile.direction)
		else
			updateProjectilePart(projectile)
		end
	end
end

local function clearPlayerState(player: Player)
	clearProjectiles(player)
	chargeByPlayer[player] = nil
	nextFireAllowedAt[player] = nil
	requestWindows[player] = nil
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		player:SetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id), nil)
		player:SetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id), nil)
	end
end

local function setupPlayer(player: Player)
	chargeByPlayer[player] = chargeByPlayer[player] or {}
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		player:GetAttributeChangedSignal(getHotbarSlotAttributeName(slot)):Connect(function()
			task.defer(syncOwnedWeapons, player)
		end)
	end
	player:GetAttributeChangedSignal("EquippedItemType"):Connect(function()
		task.defer(syncOwnedWeapons, player)
	end)
	player.CharacterAdded:Connect(function(character)
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				task.defer(syncOwnedWeapons, player)
			end
		end)
		task.defer(syncOwnedWeapons, player)
	end)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		backpack.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				task.defer(syncOwnedWeapons, player)
			end
		end)
	end
	task.defer(syncOwnedWeapons, player)
end

function RangedWeaponSystem.GetRejoinChargeSnapshot(player: Player): RejoinChargeSnapshot
	local snapshot: RejoinChargeSnapshot = {}
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		if playerOwnsWeapon(player, definition.id) then
			snapshot[definition.id] = getCharge(player, definition)
		end
	end
	return snapshot
end

function RangedWeaponSystem.RestoreRejoinChargeSnapshot(player: Player, snapshot: RejoinChargeSnapshot): boolean
	if type(snapshot) ~= "table" then
		return false
	end
	for weaponId, charge in snapshot do
		local definition = RangedWeaponCatalog.Get(weaponId)
		if
			definition == nil
			or not playerOwnsWeapon(player, weaponId)
			or type(charge) ~= "number"
			or not isFiniteNumber(charge)
		then
			return false
		end
		setCharge(player, definition, charge)
	end
	return true
end

-- Fires when a ground battery recharges a rifle, with the battery's item type.
function RangedWeaponSystem.OnBatteryUsed(callback: (Player, string) -> ())
	table.insert(batteryUsedCallbacks, callback)
end

function RangedWeaponSystem.Init()
	initializeCollisionGroups()
	ensureProjectilesFolder()
	WorldItemSystem.OnLoadoutItemPickedUp(function(player, item, itemType)
		local definition = RangedWeaponCatalog.Get(itemType)
		if definition == nil then
			return
		end
		local storedCharge = item:GetAttribute(CONFIG.TOOL_CHARGE_ATTRIBUTE_NAME)
		local storedMaximumCharge = item:GetAttribute(CONFIG.TOOL_MAX_CHARGE_ATTRIBUTE_NAME)
		if
			type(storedCharge) == "number"
			and isFiniteNumber(storedCharge)
			and storedMaximumCharge == definition.maxCharge
		then
			setCharge(player, definition, storedCharge)
		else
			setCharge(player, definition, definition.maxCharge)
		end
	end)
	Packets.RangedFireRequest.listen(function(request: FireRequest, player: Player?)
		if player then
			handleFireRequest(player, request)
		end
	end)
	Packets.RangedRechargeRequest.listen(function(request: RechargeRequest, player: Player?)
		if player then
			handleRechargeRequest(player, request)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(clearPlayerState)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			for _, player in Players:GetPlayers() do
				syncOwnedWeapons(player)
			end
		elseif state == "Won" or state == "Lost" then
			clearProjectiles(nil)
			for _, player in Players:GetPlayers() do
				clearPlayerState(player)
			end
		end
	end)
end

function RangedWeaponSystem.Start()
	RunService.Heartbeat:Connect(stepProjectiles)
end

return RangedWeaponSystem
