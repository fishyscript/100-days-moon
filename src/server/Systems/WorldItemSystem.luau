--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local GrinderIntakeRules = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
local CraftingOutputRules = require(ReplicatedStorage.Shared.Modules.CraftingOutputRules)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldItemReleaseRules = require(ReplicatedStorage.Shared.Modules.WorldItemReleaseRules)
local ItemModelFactory = require(script.Parent.Parent.Modules.ItemModelFactory)
local WorldItemPlacementRules = require(script.Parent.Parent.Modules.WorldItemPlacementRules)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)

type WorldItemState = GameTypes.WorldItemState
type StoredItem = GameTypes.StoredItem

type CarryPartState = {
	anchored: boolean,
	canCollide: boolean,
	canTouch: boolean,
}

type ResourcePickupDefinition = {
	categoryName: string,
	assetMaterialName: string,
	assetPickupName: string,
	fuelValue: number,
	-- MINING.PICKUP_SCALE for this resource's category and pickup form.
	scale: number,
}

type ItemDefinition = {
	color: Color3,
	material: Enum.Material,
	fuelValue: number?,
	hungerRestore: number?,
	storable: boolean,
	consumable: boolean,
	loadoutPickup: boolean,
	toolModel: boolean,
	expires: boolean,
	resourcePickup: ResourcePickupDefinition?,
}

type WorldItemRecord = {
	part: BasePart,
	root: Instance,
	itemType: string,
	storedItem: StoredItem?,
	storable: boolean,
	loadoutItemType: string?,
	hungerRestore: number?,
	fuelValue: number?,
	state: WorldItemState,
	owner: Player?,
	lastInteractorUserId: number,
	pickupOwnerUserId: number,
	revision: number,
	lastUpdateAt: number,
	lastActivityAt: number,
	releaseMotionState: WorldItemReleaseRules.State?,
	lastClearDragPosition: Vector3?,
	-- The carrier link (see resolveDragClearance): the carrier's root at the last accepted
	-- update, and whether it got there without passing through anything solid.
	carrierAnchor: Vector3?,
	carrierLinked: boolean?,
	idleSince: number,
	idleCleanupScheduled: boolean,
	expires: boolean,
	countsTowardGlobalCap: boolean,
	destroyOnConsume: boolean,
	clearanceRadius: number,
	moveWholeModel: boolean,
	rigidCarry: boolean,
	carryPartStates: { [BasePart]: CarryPartState }?,
	originalAnchored: boolean,
	originalCanCollide: boolean,
	originalCanTouch: boolean,
	onDragStarted: ((Player) -> boolean)?,
	onStored: ((Player) -> boolean)?,
	onReleased: ((Player, Vector3) -> ())?,
	destroyingConnection: RBXScriptConnection?,
}

export type ExternalItemRegistration = {
	root: Instance,
	handle: BasePart,
	storedItem: StoredItem,
	storable: boolean?,
	onDragStarted: ((Player) -> boolean)?,
	onStored: ((Player) -> boolean)?,
	onReleased: ((Player, Vector3) -> ())?,
	expires: boolean?,
	countsTowardGlobalCap: boolean?,
	clearanceRadius: number?,
	moveWholeModel: boolean?,
	rigidCarry: boolean?,
	fuelValue: number?,
}

type ReleaseGrace = {
	startedAt: number,
	groups: { [BasePart]: string },
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type WorldItemRequestData = {
	action: number,
	item: Instance?,
	revision: number,
	position: Vector3?,
}

type WorldItemUpdateData = {
	revision: number,
	position: Vector3,
}

type ItemReleasedCallback = (Player, BasePart, Vector3, number) -> ()
type LoadoutItemPickedUpCallback = (Player, BasePart, string) -> ()
type DragStartedCallback = (Player, string) -> ()
type UpgradeCanReceiveCallback = (Player, string) -> boolean
type UpgradeApplyCallback = (Player, string) -> boolean
type FieldItemUseCallback = (Player, BasePart, number, Vector3?) -> (boolean, number)

local WORLD_ITEM_TAG = "WorldItem"
local WORLD_ITEM_ROOT_TAG = "WorldItemRoot"
local WORLD_ITEM_HANDLE_REFERENCE_NAME = "WorldItemHandle"
local CONSUMABLE_TAG = "Consumable"
local MAX_REVISION = 65535
local RESOURCE_DEFINITIONS: { [string]: any } = GameConfig.MINING.RESOURCES :: any
local RESOURCE_ORDER: { string } = GameConfig.MINING.RESOURCE_ORDER :: any
local PICKUP_FORM_ORDER: { string } = GameConfig.MINING.PICKUP_FORM_ORDER :: any
local CATEGORY_FOLDER_NAMES: { [string]: string } = GameConfig.MINING.ASSETS.CATEGORY_FOLDER_NAMES :: any
local PICKUP_SCALE: { [string]: { [string]: number } } = GameConfig.MINING.PICKUP_SCALE :: any
local CONSUMABLE_DEFINITIONS: { [string]: any } = GameConfig.CONSUMABLES :: any
local RELEASE_MOTION_CONFIG: WorldItemReleaseRules.Config = table.freeze({
	minSampleSeconds = GameConfig.WORLD_ITEMS.THROW_MIN_SAMPLE_SECONDS,
	maxSampleSeconds = GameConfig.WORLD_ITEMS.THROW_MAX_SAMPLE_SECONDS,
	response = GameConfig.WORLD_ITEMS.THROW_VELOCITY_RESPONSE,
	maxSpeed = GameConfig.WORLD_ITEMS.THROW_MAX_SPEED_STUDS_PER_SECOND,
	minReleaseSpeed = GameConfig.WORLD_ITEMS.THROW_MIN_SPEED_STUDS_PER_SECOND,
})
local RELEASE_GRACE_CONFIG: WorldItemReleaseRules.GraceConfig = table.freeze({
	minSeconds = GameConfig.WORLD_ITEMS.RELEASE_GRACE_MIN_SECONDS,
	maxSeconds = GameConfig.WORLD_ITEMS.RELEASE_GRACE_MAX_SECONDS,
	restSpeed = GameConfig.WORLD_ITEMS.RELEASE_GRACE_REST_SPEED_STUDS_PER_SECOND,
})
local RELEASE_GRACE_COLLISION_GROUP = GameConfig.WORLD_ITEMS.RELEASE_GRACE_COLLISION_GROUP_NAME
local PLAYER_COLLISION_GROUP = GameConfig.ENEMIES.PLAYER_COLLISION_GROUP_NAME
local GROUND_TOOL_DEFINITIONS: { [string]: any } = GameConfig.GROUND_TOOLS :: any
local GENERIC_ITEM_DEFINITIONS: { [string]: any } = GameConfig.WORLD_ITEMS.DEFINITIONS :: any
local RESOURCE_PICKUP_DEFINITIONS: { [string]: ResourcePickupDefinition } = {}

local Packets = Network.Packets
local WorldItemAction = Network.WorldItemAction
local DragReason = Network.DragReason

local WorldItemSystem = {
	Priority = 30,
}

local recordsByPart: { [BasePart]: WorldItemRecord } = {}
local draggedByPlayer: { [Player]: WorldItemRecord } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local lastLoadoutDropAt: { [Player]: number } = {}
local itemReleasedCallbacks: { ItemReleasedCallback } = {}
local loadoutItemPickedUpCallbacks: { LoadoutItemPickedUpCallback } = {}
local dragStartedCallbacks: { DragStartedCallback } = {}
local upgradeCanReceiveCallback: UpgradeCanReceiveCallback? = nil
local upgradeApplyCallback: UpgradeApplyCallback? = nil
local fieldItemUseCallback: FieldItemUseCallback? = nil
local dragPositionChanged = Instance.new("BindableEvent")
local dragRaycastParams = RaycastParams.new()
dragRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
dragRaycastParams.IgnoreWater = false
dragRaycastParams.RespectCanCollide = true
local dropRaycastParams = RaycastParams.new()
dropRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
dropRaycastParams.IgnoreWater = false
dropRaycastParams.RespectCanCollide = true
local releaseGraces: { [WorldItemRecord]: ReleaseGrace } = {}
local releaseGraceCharacters: { Instance } = {}
local finishedReleaseGraces: { WorldItemRecord } = {}
local releaseGraceOverlapParams = OverlapParams.new()
releaseGraceOverlapParams.FilterType = Enum.RaycastFilterType.Include
releaseGraceOverlapParams.RespectCanCollide = false
local worldItemsFolder: Instance? = nil
local liveItemCount = 0
local initialized = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function validateResourcePickupDefinitions()
	local validationErrors: { string } = {}
	table.clear(RESOURCE_PICKUP_DEFINITIONS)

	for _, resourceType in RESOURCE_ORDER do
		local resourceDefinition = RESOURCE_DEFINITIONS[resourceType]
		if type(resourceType) ~= "string" or resourceType == "" or type(resourceDefinition) ~= "table" then
			table.insert(validationErrors, `Invalid resource definition for {tostring(resourceType)}`)
			continue
		end

		local categoryName = CATEGORY_FOLDER_NAMES[resourceDefinition.category]
		local authoredName = resourceDefinition.authoredName
		if type(categoryName) ~= "string" or categoryName == "" then
			table.insert(validationErrors, `{resourceType} has an invalid category`)
			continue
		elseif type(authoredName) ~= "string" or authoredName == "" then
			table.insert(validationErrors, `{resourceType} has an invalid authoredName`)
			continue
		end

		for _, pickupForm in PICKUP_FORM_ORDER do
			local itemType = resourceDefinition.pickupItemTypes[pickupForm]
			local fuelValue = resourceDefinition.fuelValues[pickupForm]
			if type(itemType) ~= "string" or itemType == "" then
				table.insert(validationErrors, `{resourceType}.{pickupForm} has an invalid pickup item type`)
				continue
			elseif type(fuelValue) ~= "number" or not isFiniteNumber(fuelValue) or fuelValue < 0 then
				table.insert(validationErrors, `{itemType} has an invalid fuel value`)
				continue
			elseif RESOURCE_PICKUP_DEFINITIONS[itemType] ~= nil then
				table.insert(validationErrors, `Duplicate resource pickup item type {itemType}`)
				continue
			end

			local categoryScales = PICKUP_SCALE[resourceDefinition.category]
			local scale = if categoryScales ~= nil then categoryScales[pickupForm] else nil
			if type(scale) ~= "number" or not isFiniteNumber(scale) or scale <= 0 then
				table.insert(validationErrors, `{itemType} has no valid MINING.PICKUP_SCALE`)
				continue
			end

			local assetPickupName = `{authoredName}_{pickupForm}`
			RESOURCE_PICKUP_DEFINITIONS[itemType] = {
				categoryName = categoryName,
				assetMaterialName = authoredName,
				assetPickupName = assetPickupName,
				fuelValue = fuelValue,
				scale = scale,
			}
		end
	end

	if #validationErrors > 0 then
		error(
			`[WorldItemSystem] Invalid resource pickup configuration:\n - {table.concat(validationErrors, "\n - ")}`,
			2
		)
	end
end

local function validateConsumableDefinitions()
	for itemType, definition in CONSUMABLE_DEFINITIONS do
		if
			type(itemType) ~= "string"
			or typeof(definition.color) ~= "Color3"
			or typeof(definition.material) ~= "EnumItem"
			or definition.material.EnumType ~= Enum.Material
			or type(definition.hungerRestore) ~= "number"
			or not isFiniteNumber(definition.hungerRestore)
			or definition.hungerRestore <= 0
			or type(definition.storable) ~= "boolean"
			or type(definition.expires) ~= "boolean"
			or (
				definition.fuelValue ~= nil
				and (
					type(definition.fuelValue) ~= "number"
					or not isFiniteNumber(definition.fuelValue)
					or definition.fuelValue <= 0
				)
			)
		then
			error(`[WorldItemSystem] Invalid consumable definition for {tostring(itemType)}`, 2)
		end
	end
end

local function validateGroundToolDefinitions()
	for itemType, definition in GROUND_TOOL_DEFINITIONS do
		if
			type(itemType) ~= "string"
			or itemType == ""
			or typeof(definition.color) ~= "Color3"
			or typeof(definition.material) ~= "EnumItem"
			or definition.material.EnumType ~= Enum.Material
			or typeof(definition.spawnOffsetFromGenerator) ~= "Vector3"
			or not isFiniteVector3(definition.spawnOffsetFromGenerator)
			or (definition.spawnInWorld ~= nil and type(definition.spawnInWorld) ~= "boolean")
			or (definition.droppable ~= nil and type(definition.droppable) ~= "boolean")
		then
			error(`[WorldItemSystem] Invalid ground-tool definition for {tostring(itemType)}`, 2)
		end
	end
end

local function validateGenericItemDefinitions()
	for itemType, definition in GENERIC_ITEM_DEFINITIONS do
		if
			type(itemType) ~= "string"
			or itemType == ""
			or typeof(definition.color) ~= "Color3"
			or typeof(definition.material) ~= "EnumItem"
			or definition.material.EnumType ~= Enum.Material
			or type(definition.storable) ~= "boolean"
			or type(definition.expires) ~= "boolean"
			or (definition.fuelValue ~= nil and (type(definition.fuelValue) ~= "number" or not isFiniteNumber(
				definition.fuelValue
			) or definition.fuelValue <= 0))
			or RESOURCE_PICKUP_DEFINITIONS[itemType] ~= nil
			or CONSUMABLE_DEFINITIONS[itemType] ~= nil
			or GROUND_TOOL_DEFINITIONS[itemType] ~= nil
		then
			error(`[WorldItemSystem] Invalid generic world-item definition for {tostring(itemType)}`, 2)
		end
	end
end

local function validateDropConfiguration()
	local config = GameConfig.WORLD_ITEMS
	if
		type(config.COLLISION_GROUP_NAME) ~= "string"
		or config.COLLISION_GROUP_NAME == ""
		or type(config.DROP_DISTANCE) ~= "number"
		or not isFiniteNumber(config.DROP_DISTANCE)
		or config.DROP_DISTANCE <= 0
		or type(config.DROP_FALLBACK_DISTANCE) ~= "number"
		or not isFiniteNumber(config.DROP_FALLBACK_DISTANCE)
		or config.DROP_FALLBACK_DISTANCE < 0
		or config.DROP_FALLBACK_DISTANCE > config.DROP_DISTANCE
		or type(config.DROP_SURFACE_PROBE_UP_STUDS) ~= "number"
		or not isFiniteNumber(config.DROP_SURFACE_PROBE_UP_STUDS)
		or config.DROP_SURFACE_PROBE_UP_STUDS <= 0
		or type(config.DROP_SURFACE_PROBE_DOWN_STUDS) ~= "number"
		or not isFiniteNumber(config.DROP_SURFACE_PROBE_DOWN_STUDS)
		or config.DROP_SURFACE_PROBE_DOWN_STUDS <= 0
		or type(config.DROP_SURFACE_CLEARANCE_STUDS) ~= "number"
		or not isFiniteNumber(config.DROP_SURFACE_CLEARANCE_STUDS)
		or config.DROP_SURFACE_CLEARANCE_STUDS < 0
		or type(config.DROP_ORIGIN_UP_STUDS) ~= "number"
		or not isFiniteNumber(config.DROP_ORIGIN_UP_STUDS)
		or config.DROP_ORIGIN_UP_STUDS < 0
		or type(config.DROP_SEARCH_STEP_STUDS) ~= "number"
		or not isFiniteNumber(config.DROP_SEARCH_STEP_STUDS)
		or config.DROP_SEARCH_STEP_STUDS <= 0
		or type(config.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS) ~= "number"
		or not isFiniteNumber(config.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS)
		or config.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS <= 0
		or type(config.GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS) ~= "number"
		or not isFiniteNumber(config.GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS)
		or config.GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS < config.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS
		or type(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME) ~= "string"
		or GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME == ""
		or type(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME) ~= "string"
		or GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME == ""
		or not WorldItemReleaseRules.IsConfigValid(RELEASE_MOTION_CONFIG)
		or type(PLAYER_COLLISION_GROUP) ~= "string"
		or PLAYER_COLLISION_GROUP == ""
		or type(RELEASE_GRACE_COLLISION_GROUP) ~= "string"
		or RELEASE_GRACE_COLLISION_GROUP == ""
		or RELEASE_GRACE_COLLISION_GROUP == config.COLLISION_GROUP_NAME
		or RELEASE_GRACE_COLLISION_GROUP == PLAYER_COLLISION_GROUP
		or type(config.RELEASE_GRACE_MIN_SECONDS) ~= "number"
		or type(config.RELEASE_GRACE_MAX_SECONDS) ~= "number"
		or type(config.RELEASE_GRACE_REST_SPEED_STUDS_PER_SECOND) ~= "number"
		or not WorldItemReleaseRules.IsGraceConfigValid(RELEASE_GRACE_CONFIG)
		or type(config.RELEASE_GRACE_POLL_SECONDS) ~= "number"
		or not isFiniteNumber(config.RELEASE_GRACE_POLL_SECONDS)
		or config.RELEASE_GRACE_POLL_SECONDS <= 0
		or type(config.RELEASE_GRACE_CHARACTER_MARGIN_STUDS) ~= "number"
		or not isFiniteNumber(config.RELEASE_GRACE_CHARACTER_MARGIN_STUDS)
		or config.RELEASE_GRACE_CHARACTER_MARGIN_STUDS < 0
	then
		error("[WorldItemSystem] Invalid world-item drop configuration", 2)
	end
end

local function getItemDefinition(itemType: string): (string?, ItemDefinition?)
	local resourcePickupDefinition = RESOURCE_PICKUP_DEFINITIONS[itemType]
	if resourcePickupDefinition ~= nil then
		return itemType,
			{
				color = Color3.new(1, 1, 1),
				material = Enum.Material.Slate,
				fuelValue = resourcePickupDefinition.fuelValue,
				hungerRestore = nil,
				storable = true,
				consumable = false,
				loadoutPickup = false,
				toolModel = false,
				expires = true,
				resourcePickup = resourcePickupDefinition,
			}
	end

	local consumableDefinition = CONSUMABLE_DEFINITIONS[itemType]
	if consumableDefinition ~= nil then
		return itemType,
			{
				color = consumableDefinition.color,
				material = consumableDefinition.material,
				fuelValue = nil,
				hungerRestore = consumableDefinition.hungerRestore,
				storable = consumableDefinition.storable,
				consumable = true,
				loadoutPickup = false,
				toolModel = false,
				expires = consumableDefinition.expires,
			}
	end

	local genericDefinition = GENERIC_ITEM_DEFINITIONS[itemType]
	if genericDefinition ~= nil then
		return itemType,
			{
				color = genericDefinition.color,
				material = genericDefinition.material,
				fuelValue = genericDefinition.fuelValue,
				hungerRestore = nil,
				storable = genericDefinition.storable,
				consumable = false,
				loadoutPickup = false,
				toolModel = false,
				expires = genericDefinition.expires,
			}
	end

	local groundToolDefinition = GROUND_TOOL_DEFINITIONS[itemType]
	if groundToolDefinition ~= nil then
		return itemType,
			{
				color = groundToolDefinition.color,
				material = groundToolDefinition.material,
				fuelValue = nil,
				hungerRestore = nil,
				storable = false,
				consumable = false,
				loadoutPickup = true,
				toolModel = true,
				expires = false,
			}
	end

	return nil, nil
end

local function ensureWorldItemsFolder(): Instance
	if worldItemsFolder and worldItemsFolder.Parent then
		return worldItemsFolder
	end

	local runtime = Workspace:FindFirstChild("Runtime")
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = Workspace
	end

	local folder = runtime:FindFirstChild("WorldItems")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WorldItems"
		folder.Parent = runtime
	end

	worldItemsFolder = folder
	return folder
end

local function findSupportedDropSurface(player: Player, root: BasePart): RaycastResult?
	local filters: { Instance } = { ensureWorldItemsFolder() }
	local character = player.Character
	if character then
		table.insert(filters, character)
	end
	dropRaycastParams.FilterDescendantsInstances = filters

	local function probe(distance: number): RaycastResult?
		local desiredPosition = root.Position + root.CFrame.LookVector * distance
		local upwardDistance = GameConfig.WORLD_ITEMS.DROP_SURFACE_PROBE_UP_STUDS
		local downwardDistance = GameConfig.WORLD_ITEMS.DROP_SURFACE_PROBE_DOWN_STUDS
		local origin = desiredPosition + Vector3.new(0, upwardDistance, 0)
		return Workspace:Raycast(origin, Vector3.new(0, -(upwardDistance + downwardDistance), 0), dropRaycastParams)
	end

	return probe(GameConfig.WORLD_ITEMS.DROP_DISTANCE) or probe(GameConfig.WORLD_ITEMS.DROP_FALLBACK_DISTANCE)
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function WorldItemSystem.ResolveDropPosition(player: Player, itemSize: Vector3): Vector3?
	local root = getRootPart(player)
	if
		root == nil
		or not isFiniteVector3(root.Position)
		or not isFiniteVector3(itemSize)
		or itemSize.X <= 0
		or itemSize.Y <= 0
		or itemSize.Z <= 0
	then
		return nil
	end
	local config = GameConfig.WORLD_ITEMS
	local forward = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if forward.Magnitude <= 1e-5 then
		return nil
	end
	forward = forward.Unit
	local origin = root.Position + Vector3.new(0, config.DROP_ORIGIN_UP_STUDS, 0)
	local destination = origin + forward * config.DROP_DISTANCE
	local filters: { Instance } = { ensureWorldItemsFolder() }
	if player.Character then
		table.insert(filters, player.Character)
	end
	dropRaycastParams.FilterDescendantsInstances = filters
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	-- Box checks never saw Terrain; the flat ground plates are skipped the same way.
	overlap.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(filters))
	overlap.RespectCanCollide = true
	local function occupied(point: Vector3): boolean
		return #Workspace:GetPartBoundsInBox(CFrame.new(point), itemSize, overlap) > 0
	end
	local function sweep(start: Vector3, size: Vector3, direction: Vector3): number?
		local hit = Workspace:Blockcast(CFrame.new(start), size, direction, dropRaycastParams)
		return if hit then hit.Distance else nil
	end
	local function support(point: Vector3): Vector3?
		local up = config.DROP_SURFACE_PROBE_UP_STUDS
		local surface = Workspace:Raycast(
			point + Vector3.new(0, up, 0),
			Vector3.new(0, -(up + config.DROP_SURFACE_PROBE_DOWN_STUDS), 0),
			dropRaycastParams
		)
		if surface == nil then
			return nil
		end
		return WorldItemPlacementRules.ResolveSurfacePosition(
			surface.Position,
			surface.Normal,
			CFrame.new(),
			itemSize,
			config.DROP_SURFACE_CLEARANCE_STUDS
		)
	end
	local crafting = GameConfig.CRAFTING
	local map = Workspace:FindFirstChild(crafting.GAME_MAP_NAME)
	local area = if map then map:FindFirstChild(crafting.CRAFT_AREA_NAME) else nil
	local grinderModel = if area then area:FindFirstChild(crafting.GRINDER.MODEL_NAME) else nil
	local intake = if grinderModel then grinderModel:FindFirstChild(crafting.GRINDER.VISUAL_HITBOX_NAME) else nil
	if intake and intake:IsA("BasePart") then
		-- Facing targets the elevated tray even when the character/drop hand is above or below it.
		-- Clearance still sweeps from the actual server origin, so this projection cannot bypass walls.
		local intakeOrigin = Vector3.new(origin.X, intake.Position.Y, origin.Z)
		local crossing = GrinderIntakeRules.IntersectFrontSegment(
			intakeOrigin,
			intakeOrigin + forward * config.DROP_DISTANCE,
			intake.CFrame,
			intake.Size
		)
		if crossing then
			-- Use the tray floor, not the taller machine body behind it, as support.
			local localPoint = intake.CFrame:PointToObjectSpace(crossing)
			local half = intake.Size * 0.5
			localPoint = Vector3.new(
				localPoint.X,
				-half.Y + itemSize.Y * 0.5 + config.DROP_SURFACE_CLEARANCE_STUDS,
				-half.Z + itemSize.Z * 0.5 + config.DROP_SURFACE_CLEARANCE_STUDS
			)
			local candidate = intake.CFrame:PointToWorldSpace(localPoint)
			local horizontal = Vector3.new(candidate.X - origin.X, 0, candidate.Z - origin.Z).Magnitude
			if
				horizontal <= config.DROP_DISTANCE
				and GrinderIntakeRules.IsInside(candidate, intake.CFrame, intake.Size)
				and not occupied(origin)
				and not occupied(candidate)
				and sweep(origin, itemSize, candidate - origin) == nil
			then
				return candidate
			end
		end
	end
	return WorldItemPlacementRules.ResolveReachableSegment(
		origin,
		destination,
		itemSize,
		config.DROP_SURFACE_CLEARANCE_STUDS,
		config.DROP_SEARCH_STEP_STUDS,
		sweep,
		occupied,
		support
	)
end

function WorldItemSystem.ResolveModelDropOffset(player: Player, model: Model): Vector3?
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local size = WorldItemPlacementRules.ResolveWorldAlignedSize(boundsCFrame, boundsSize)
	if size == nil then
		return nil
	end
	local position = WorldItemSystem.ResolveDropPosition(player, size)
	return if position then position - boundsCFrame.Position else nil
end

local function setServerNetworkOwner(part: BasePart)
	local canSetOwnership = part:CanSetNetworkOwnership()
	if canSetOwnership then
		part:SetNetworkOwner(nil)
	end
end

local function beginRigidCarry(record: WorldItemRecord): boolean
	if not record.rigidCarry then
		return true
	end
	if record.carryPartStates ~= nil then
		return true
	end
	if not record.root:IsA("Model") then
		return false
	end

	local states: { [BasePart]: CarryPartState } = {}
	local partCount = 0
	for _, descendant in record.root:GetDescendants() do
		if descendant:IsA("BasePart") then
			states[descendant] = {
				anchored = descendant.Anchored,
				canCollide = descendant.CanCollide,
				canTouch = descendant.CanTouch,
			}
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			partCount += 1
		end
	end
	if partCount == 0 then
		return false
	end

	record.carryPartStates = states
	record.root:SetAttribute("RigidCarryActive", true)
	return true
end

local function finishRigidCarry(record: WorldItemRecord, releaseVelocity: Vector3?)
	local states = record.carryPartStates
	if states == nil then
		return
	end

	for part, state in states do
		if part.Parent ~= nil then
			part.Anchored = state.anchored
			part.CanCollide = state.canCollide
			part.CanTouch = state.canTouch
			if part:IsDescendantOf(Workspace) then
				setServerNetworkOwner(part)
			end
		end
	end
	if releaseVelocity ~= nil then
		local releasedAssemblies: { [BasePart]: boolean } = {}
		for part, state in states do
			if part.Parent ~= nil and not state.anchored and part:IsDescendantOf(Workspace) then
				local assemblyRoot = part.AssemblyRootPart or part
				if not assemblyRoot.Anchored and releasedAssemblies[assemblyRoot] ~= true then
					releasedAssemblies[assemblyRoot] = true
					setServerNetworkOwner(assemblyRoot)
					assemblyRoot.AssemblyLinearVelocity = releaseVelocity
				end
			end
		end
	end
	record.carryPartStates = nil
	record.root:SetAttribute("RigidCarryActive", false)
end

local function isRecordRootInWorkspace(record: WorldItemRecord): boolean
	return record.root:IsDescendantOf(Workspace)
		and (record.part == record.root or record.part:IsDescendantOf(record.root))
end

local function getInteractionAction(record: WorldItemRecord?): RunOpeningRules.Action?
	if
		record ~= nil
		and record.loadoutItemType == UpgradeCatalog.GetStartingPickaxeItemType()
		and record.part:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME) == true
	then
		return "StarterPickaxe"
	end
	return nil
end

local function isReservedCraftingOutputInteraction(player: Player, record: WorldItemRecord): boolean
	if not RunOpeningRules.CanPerformAction(Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)) then
		return false
	end
	local authorizedUserIdAttribute =
		record.part:GetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME)
	local authorizedUserId = if type(authorizedUserIdAttribute) == "number" then authorizedUserIdAttribute else 0
	return CraftingOutputRules.CanUseDragAuthorization(
		authorizedUserId,
		player.UserId,
		record.part:GetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME) == true,
		RunState.IsPlayerAliveInRun(player),
		RunState.IsCinematicActive()
	)
end

local function linkPresentationRoot(root: Instance, handle: BasePart)
	if root == handle then
		return
	end

	CollectionService:AddTag(root, WORLD_ITEM_ROOT_TAG)
	local existing = root:FindFirstChild(WORLD_ITEM_HANDLE_REFERENCE_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local reference = Instance.new("ObjectValue")
	reference.Name = WORLD_ITEM_HANDLE_REFERENCE_NAME
	reference.Value = handle
	reference.Parent = root
end

local function unlinkPresentationRoot(root: Instance, handle: BasePart)
	if root == handle then
		return
	end

	CollectionService:RemoveTag(root, WORLD_ITEM_ROOT_TAG)
	local reference = root:FindFirstChild(WORLD_ITEM_HANDLE_REFERENCE_NAME)
	if reference ~= nil and reference:IsA("ObjectValue") and reference.Value == handle then
		reference:Destroy()
	end
end

local function setRecordPosition(record: WorldItemRecord, position: Vector3)
	if record.moveWholeModel and record.root:IsA("Model") then
		record.root:TranslateBy(position - record.part.Position)
	else
		record.part.Position = position
	end
end

local function sendDragState(player: Player, accepted: boolean, item: BasePart?, revision: number, reason: number)
	if player.Parent ~= Players then
		return
	end
	Packets.DragState.sendTo({
		accepted = accepted,
		item = item,
		revision = revision,
		reason = reason,
		position = if accepted and item and isFiniteVector3(item.Position) then item.Position else nil,
	}, player)
end

local function notifyItemReleased(player: Player, item: BasePart, position: Vector3, reason: number)
	for _, callback in itemReleasedCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, item, position, reason)
		end, debug.traceback)
		if not succeeded then
			warn(`[WorldItemSystem] Item-release callback failed:\n{message}`)
		end
	end
end

local function notifyLoadoutItemPickedUp(player: Player, item: BasePart, itemType: string)
	for _, callback in loadoutItemPickedUpCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, item, itemType)
		end, debug.traceback)
		if not succeeded then
			warn(`[WorldItemSystem] Loadout-pickup callback failed:\n{message}`)
		end
	end
end

local function notifyDragStarted(player: Player, itemType: string)
	for _, callback in dragStartedCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, itemType)
		end, debug.traceback)
		if not succeeded then
			warn(`[WorldItemSystem] Drag-start callback failed:\n{message}`)
		end
	end
end

local function allowReliableRequest(player: Player): boolean
	local now = os.clock()
	local requestWindow = requestWindows[player]
	if not requestWindow or now - requestWindow.startedAt >= GameConfig.NETWORK.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end

	if requestWindow.count >= GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND then
		return false
	end
	requestWindow.count += 1
	return true
end

local function configureReleaseGraceCollisionGroup()
	-- This Init runs before RescueSystem and GrinderSystem, whose own registrations of
	-- the player group are pcall-guarded, so registering it here first is safe.
	for _, groupName in { RELEASE_GRACE_COLLISION_GROUP, PLAYER_COLLISION_GROUP } do
		if not PhysicsService:IsCollisionGroupRegistered(groupName) then
			PhysicsService:RegisterCollisionGroup(groupName)
		end
	end
	-- Every other pair keeps the engine default, so terrain, intakes, projectiles and
	-- Default-group queries treat a released item exactly like a Default part.
	-- MapRevealSystem.Start excludes this group from the player boundary after all Inits.
	PhysicsService:CollisionGroupSetCollidable(RELEASE_GRACE_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
end

local function collidesWithPlayers(collisionGroup: string): boolean
	-- Treat an unknown group as player-collidable instead of erroring mid-release.
	return not PhysicsService:IsCollisionGroupRegistered(collisionGroup)
		or PhysicsService:CollisionGroupsAreCollidable(collisionGroup, PLAYER_COLLISION_GROUP)
end

local function beginReleaseGrace(record: WorldItemRecord)
	local existing = releaseGraces[record]
	if existing ~= nil then
		existing.startedAt = os.clock()
		return
	end

	local groups: { [BasePart]: string } = {}
	local function applyToPart(part: BasePart)
		-- CanCollide is deliberately ignored: rigid-carry parts are still non-collidable here.
		local collisionGroup = part.CollisionGroup
		if collisionGroup ~= RELEASE_GRACE_COLLISION_GROUP and collidesWithPlayers(collisionGroup) then
			groups[part] = collisionGroup
			part.CollisionGroup = RELEASE_GRACE_COLLISION_GROUP
		end
	end

	local root = record.root
	if root:IsA("BasePart") then
		applyToPart(root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			applyToPart(descendant)
		end
	end
	if next(groups) ~= nil then
		releaseGraces[record] = {
			startedAt = os.clock(),
			groups = groups,
		}
	end
end

local function endReleaseGrace(record: WorldItemRecord)
	local grace = releaseGraces[record]
	if grace == nil then
		return
	end
	releaseGraces[record] = nil
	for part, collisionGroup in grace.groups do
		-- A group another system assigned during the grace is left untouched.
		if part.Parent ~= nil and part.CollisionGroup == RELEASE_GRACE_COLLISION_GROUP then
			part.CollisionGroup = collisionGroup
		end
	end
end

local function overlapsReleaseGraceCharacter(grace: ReleaseGrace, margin: Vector3): boolean
	for part in grace.groups do
		if
			part.CanCollide
			and part.Parent ~= nil
			and #Workspace:GetPartBoundsInBox(part.CFrame, part.Size + margin, releaseGraceOverlapParams) > 0
		then
			return true
		end
	end
	return false
end

local function updateReleaseGraces()
	table.clear(releaseGraceCharacters)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character ~= nil then
			table.insert(releaseGraceCharacters, character)
		end
	end
	releaseGraceOverlapParams.FilterDescendantsInstances = releaseGraceCharacters

	local margin = Vector3.one * (2 * GameConfig.WORLD_ITEMS.RELEASE_GRACE_CHARACTER_MARGIN_STUDS)
	local now = os.clock()
	table.clear(finishedReleaseGraces)
	for record, grace in releaseGraces do
		if recordsByPart[record.part] ~= record then
			table.insert(finishedReleaseGraces, record)
		elseif record.state == "World" and isRecordRootInWorkspace(record) then
			local overlapsCharacter = #releaseGraceCharacters > 0 and overlapsReleaseGraceCharacter(grace, margin)
			if
				WorldItemReleaseRules.CanRestorePlayerCollision(
					now - grace.startedAt,
					record.part.AssemblyLinearVelocity.Magnitude,
					overlapsCharacter,
					RELEASE_GRACE_CONFIG
				)
			then
				table.insert(finishedReleaseGraces, record)
			end
		end
	end
	for _, record in finishedReleaseGraces do
		endReleaseGrace(record)
	end
	table.clear(finishedReleaseGraces)
end

local function runReleaseGracePass()
	-- Start runs once, so an uncaught error would end the poll and strand every later
	-- release in the grace group for the rest of the server.
	local succeeded, message = xpcall(updateReleaseGraces, debug.traceback)
	if not succeeded then
		table.clear(finishedReleaseGraces)
		warn(`[WorldItemSystem] Release-grace pass failed:\n{message}`)
	end
end

local function transition(record: WorldItemRecord, expected: WorldItemState, nextState: WorldItemState): boolean
	if record.state ~= expected or recordsByPart[record.part] ~= record then
		return false
	end
	if expected == "World" and nextState ~= "World" then
		-- Grace only protects loose items. Ending it on regrab or lock hands later
		-- group snapshots (the next release, GrinderSystem) the item's real groups.
		endReleaseGrace(record)
	end
	record.state = nextState
	record.part:SetAttribute("State", nextState)
	return true
end

local function removeRecord(record: WorldItemRecord)
	if recordsByPart[record.part] ~= record then
		return
	end
	-- Covers storage, consumption, destruction and reusable external models.
	endReleaseGrace(record)
	if record.destroyingConnection then
		record.destroyingConnection:Disconnect()
		record.destroyingConnection = nil
	end
	CollectionService:RemoveTag(record.part, WORLD_ITEM_TAG)
	unlinkPresentationRoot(record.root, record.part)
	recordsByPart[record.part] = nil
	if record.countsTowardGlobalCap then
		liveItemCount -= 1
		if liveItemCount < 0 then
			liveItemCount = 0
		end
	end
end

local function destroyRecord(record: WorldItemRecord, nextState: WorldItemState)
	local owner = record.owner
	if owner and draggedByPlayer[owner] == record then
		draggedByPlayer[owner] = nil
	end
	record.owner = nil
	record.part:SetAttribute("DragOwnerUserId", 0)
	record.state = nextState
	record.part:SetAttribute("State", nextState)
	removeRecord(record)
	if record.root.Parent then
		record.root:Destroy()
	end

	if owner then
		sendDragState(owner, false, nil, record.revision, DragReason.None)
	end
end

local function scheduleIdleCleanup(record: WorldItemRecord)
	if not record.expires or record.idleCleanupScheduled then
		return
	end
	record.idleCleanupScheduled = true
	local elapsed = os.clock() - record.idleSince
	local remaining = math.max(0, GameConfig.WORLD_ITEMS.IDLE_LIFETIME_SECONDS - elapsed)
	task.delay(remaining, function()
		record.idleCleanupScheduled = false
		if recordsByPart[record.part] ~= record or record.state ~= "World" then
			return
		end
		if
			record.part:GetAttribute("OpeningRequiredFuel") == true
			or record.part:GetAttribute("OpeningStarterPickaxe") == true
			or (
				record.part:GetAttribute("OpeningRequiredCoal") == true and BraceletOnboardingSystem.HasUnfundedDemand()
			)
		then
			record.idleSince = os.clock()
			scheduleIdleCleanup(record)
			return
		end
		if os.clock() - record.idleSince >= GameConfig.WORLD_ITEMS.IDLE_LIFETIME_SECONDS then
			destroyRecord(record, "Consumed")
		else
			scheduleIdleCleanup(record)
		end
	end)
end

-- Whether solid geometry (world items, characters and the carried item ignored) stands
-- between two points. Accepted drag updates and drag starts only, never per frame.
local function carrierBlocked(record: WorldItemRecord, from: Vector3, to: Vector3): boolean
	-- Astronauts stay outside the WorldItems folder, and their ragdoll is solid until carried.
	local reachFilters: { Instance } = { WorldItemSystem.GetWorldItemsContainer(), record.root }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(reachFilters, player.Character)
		end
	end
	local reach = RaycastParams.new()
	reach.FilterType = Enum.RaycastFilterType.Exclude
	reach.FilterDescendantsInstances = reachFilters
	reach.RespectCanCollide = true
	return Workspace:Raycast(from, to - from, reach) ~= nil
end

local function resolveDragClearance(
	record: WorldItemRecord,
	owner: Player,
	destination: Vector3,
	carrierAnchor: Vector3?
): Vector3?
	-- Executed only for accepted network drag updates/releases, never per-frame.
	-- The carrier link: the carrier has moved from update to update without passing through
	-- anything solid since the item last had a clear line to it. A linked carrier that walks
	-- round the fabricator still pulls a stuck item after it (Discord bug report,
	-- 2026-11-10); a noclipped one stepping through a wall breaks the link.
	if carrierAnchor ~= nil then
		local previous = record.carrierAnchor
		if record.carrierLinked == true and previous ~= nil and carrierBlocked(record, previous, carrierAnchor) then
			record.carrierLinked = false
		end
		record.carrierAnchor = carrierAnchor
	end
	-- A carried item is non-colliding, so no character (a teammate included) blocks it.
	local filters: { Instance } = { record.root }
	if owner.Character then
		table.insert(filters, owner.Character)
	end
	for _, player in Players:GetPlayers() do
		if player ~= owner and player.Character then
			table.insert(filters, player.Character)
		end
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	-- The ground plates are checked by the footprint rays below, as Terrain is.
	overlap.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(filters))
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	local cast = RaycastParams.new()
	cast.FilterType = Enum.RaycastFilterType.Exclude
	cast.FilterDescendantsInstances = filters
	cast.RespectCanCollide = true
	local rotation = record.part.CFrame.Rotation
	local size = record.part.Size
	local alignedSize = WorldItemPlacementRules.ResolveWorldAlignedSize(record.part.CFrame, size)
	local terrainCast = GroundQuery.GroundRaycastParams()
	local function occupied(point: Vector3): boolean
		if #Workspace:GetPartBoundsInBox(CFrame.new(point) * rotation, size, overlap) > 0 then
			return true
		end
		-- Bounds queries exclude the ground and shapecasts ignore initial overlap. A bounded
		-- footprint check catches a settling item penetrating the ground before its first drag.
		if alignedSize then
			local half = alignedSize / 2
			local lift = GameConfig.WORLD_ITEMS.DRAG_RECOVERY_LIFT_STUDS
			local clearance = GameConfig.WORLD_ITEMS.DROP_SURFACE_CLEARANCE_STUDS
			for x = -1, 1 do
				for z = -1, 1 do
					local origin = point + Vector3.new(x * half.X, half.Y + lift, z * half.Z)
					local hit =
						Workspace:Raycast(origin, -Vector3.yAxis * (alignedSize.Y + lift + clearance), terrainCast)
					if hit and hit.Position.Y > point.Y - half.Y - clearance then
						return true
					end
				end
			end
		end
		return false
	end
	local function sweep(origin: Vector3, direction: Vector3): number?
		local hit = Workspace:Blockcast(CFrame.new(origin) * rotation, size, direction, cast)
		return if hit then hit.Distance else nil
	end
	local resolved = WorldItemPlacementRules.ResolveDragPosition(
		record.lastClearDragPosition,
		destination,
		GameConfig.WORLD_ITEMS.DROP_SURFACE_CLEARANCE_STUDS,
		GameConfig.WORLD_ITEMS.DRAG_RECOVERY_LIFT_STUDS,
		GameConfig.WORLD_ITEMS.DROP_SEARCH_STEP_STUDS,
		occupied,
		sweep
	)
	-- Follow the carrier only when the carry is fully stuck, and only if nothing solid stands
	-- between the item and the carrier or the carrier is still linked. The root is
	-- client-owned, so a noclipped character on the far side of a wall must not pull an item
	-- through it.
	local stuckAt = record.lastClearDragPosition or record.part.Position
	if
		carrierAnchor ~= nil
		and resolved ~= destination
		and (resolved == nil or (resolved - stuckAt).Magnitude <= GameConfig.WORLD_ITEMS.DRAG_STUCK_TOLERANCE_STUDS)
	then
		if not carrierBlocked(record, stuckAt, carrierAnchor) then
			record.carrierLinked = true
		elseif record.carrierLinked ~= true then
			return resolved
		end
		local followed = WorldItemPlacementRules.ResolveCarrierPath(
			carrierAnchor,
			destination,
			GameConfig.WORLD_ITEMS.DRAG_RECOVERY_LIFT_STUDS,
			GameConfig.WORLD_ITEMS.DROP_SEARCH_STEP_STUDS,
			occupied,
			sweep
		)
		if followed ~= nil then
			return followed
		end
	end
	return resolved
end

local function releaseDrag(record: WorldItemRecord, reason: number, notifyPlayer: boolean)
	local owner = record.owner
	if not owner or draggedByPlayer[owner] ~= record then
		return
	end
	local safePosition = resolveDragClearance(record, owner, record.part.Position)
	if safePosition == nil then
		local size = WorldItemPlacementRules.ResolveWorldAlignedSize(record.part.CFrame, record.part.Size)
		safePosition = if size then WorldItemSystem.ResolveDropPosition(owner, size) else nil
	end
	if safePosition ~= nil then
		setRecordPosition(record, safePosition)
		record.lastClearDragPosition = safePosition
	end
	-- Publish the neutral owner before World so client guidance never observes a
	-- released item as both loose and still owned by the previous dragger.
	record.part:SetAttribute("DragOwnerUserId", 0)
	if not transition(record, "Dragged", "World") then
		record.part:SetAttribute("DragOwnerUserId", owner.UserId)
		return
	end
	-- The release point can sit under or inside the releasing character. Switch groups
	-- before any part becomes collidable again and before release callbacks can lock it.
	beginReleaseGrace(record)
	if record.part:GetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME) == true then
		record.part:SetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME, false)
		record.part:SetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME, 0)
		record.part:SetAttribute(GameConfig.CRAFTING.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, false)
		record.part:SetAttribute("CraftedOutput", false)
		record.pickupOwnerUserId = 0
		record.part:SetAttribute("PickupOwnerUserId", 0)
	end

	draggedByPlayer[owner] = nil
	record.owner = nil
	local releaseVelocity = Vector3.zero
	local releaseMotionState = record.releaseMotionState
	if reason == DragReason.None and releaseMotionState ~= nil then
		local refreshedState =
			WorldItemReleaseRules.Update(releaseMotionState, record.part.Position, os.clock(), RELEASE_MOTION_CONFIG)
		releaseVelocity = WorldItemReleaseRules.ResolveVelocity(refreshedState, RELEASE_MOTION_CONFIG)
	end
	record.releaseMotionState = nil
	finishRigidCarry(record, releaseVelocity)
	local onReleased = record.onReleased
	if onReleased then
		local ok, message = xpcall(function()
			onReleased(owner, record.part.Position)
		end, debug.traceback)
		if not ok then
			warn(`[WorldItemSystem] External release callback failed:\n{message}`)
		end
	end
	record.part.CanCollide = record.originalCanCollide
	record.part.CanTouch = record.originalCanTouch
	record.part.Anchored = record.originalAnchored
	if safePosition == nil then
		-- A completely enclosed item remains queryable and recoverable instead of
		-- enabling physics inside solid geometry and losing it below the map.
		record.part.Anchored = true
	end
	setServerNetworkOwner(record.part)
	if not record.rigidCarry and not record.originalAnchored and record.part:IsDescendantOf(Workspace) then
		record.part.AssemblyLinearVelocity = releaseVelocity
	end
	record.idleSince = os.clock()
	scheduleIdleCleanup(record)
	notifyItemReleased(owner, record.part, record.part.Position, reason)

	if notifyPlayer then
		sendDragState(owner, false, nil, record.revision, reason)
	end
end

local function startDragWatchdog(record: WorldItemRecord)
	local revision = record.revision
	task.spawn(function()
		while recordsByPart[record.part] == record and record.state == "Dragged" and record.revision == revision do
			task.wait(GameConfig.WORLD_ITEMS.DRAG_TIMEOUT_SECONDS)
			if recordsByPart[record.part] ~= record or record.state ~= "Dragged" or record.revision ~= revision then
				return
			end

			local owner = record.owner
			if not owner then
				return
			elseif
				not RunState.CanPlayerAct(owner, getInteractionAction(record))
				and not isReservedCraftingOutputInteraction(owner, record)
			then
				releaseDrag(record, DragReason.NotAlive, true)
				return
			elseif os.clock() - record.lastActivityAt >= GameConfig.WORLD_ITEMS.DRAG_TIMEOUT_SECONDS then
				releaseDrag(record, DragReason.Stale, true)
				return
			end
		end
	end)
end

local function nextRevision(revision: number): number
	if revision >= MAX_REVISION then
		return 1
	end
	return revision + 1
end

local function createItem(
	itemType: string,
	position: Vector3,
	fromStored: boolean,
	bypassGlobalCap: boolean?,
	sourcePlayer: Player?
): BasePart?
	local validatedItemType, definition = getItemDefinition(itemType)
	if not validatedItemType or not definition or not isFiniteVector3(position) then
		return nil
	end
	if not bypassGlobalCap and liveItemCount >= GameConfig.WORLD_ITEMS.GLOBAL_CAP then
		return nil
	end

	local visual: ItemModelFactory.WorldItemClone
	if definition.resourcePickup ~= nil then
		local pickup = definition.resourcePickup
		visual = ItemModelFactory.CreateResourcePickup(
			validatedItemType,
			pickup.categoryName,
			pickup.assetMaterialName,
			pickup.assetPickupName,
			pickup.scale
		)
	elseif definition.toolModel then
		visual = ItemModelFactory.CreateGroundTool(
			validatedItemType,
			definition.color,
			definition.material,
			GameConfig.WORLD_ITEMS.ITEM_SIZE
		)
	else
		visual = ItemModelFactory.CreateWorldItem(
			validatedItemType,
			definition.color,
			definition.material,
			GameConfig.WORLD_ITEMS.ITEM_SIZE
		)
	end
	local root = visual.root
	local item = visual.handle
	local moveWholeModel = root:IsA("Model")
	if moveWholeModel then
		(root :: Model):TranslateBy(position - item.Position)
	else
		item.Position = position
	end
	local clearanceSize = if definition.resourcePickup ~= nil
		then item.Size
		elseif root:IsA("Model") then root:GetExtentsSize()
		else item.Size
	local clearanceRadius = math.max(clearanceSize.X, clearanceSize.Y, clearanceSize.Z) / 2

	local initialState: WorldItemState = if fromStored then "Stored" else "World"
	local sourceUserId = if sourcePlayer and sourcePlayer.Parent == Players then sourcePlayer.UserId else 0
	item:SetAttribute("ItemId", HttpService:GenerateGUID(false))
	item:SetAttribute("ItemType", validatedItemType)
	item:SetAttribute("FuelValue", definition.fuelValue or 0)
	item:SetAttribute("HungerRestore", definition.hungerRestore or 0)
	item:SetAttribute("Storable", definition.storable)
	item:SetAttribute("PickupToHotbar", definition.loadoutPickup)
	item:SetAttribute("LoadoutItemType", if definition.loadoutPickup then validatedItemType else "")
	item:SetAttribute("State", initialState)
	item:SetAttribute("DragOwnerUserId", 0)
	item:SetAttribute("PickupOwnerUserId", 0)
	item:SetAttribute("SpawnSourceUserId", sourceUserId)
	item:SetAttribute("SpawnedAtServerTime", Workspace:GetServerTimeNow())
	item:SetAttribute("Revision", 0)
	item:SetAttribute("DragClearanceRadius", clearanceRadius)
	item:SetAttribute("DragWholeModel", moveWholeModel)
	item:SetAttribute("RigidCarry", false)
	item:SetAttribute("OriginalAnchored", item.Anchored)
	item:SetAttribute("OriginalCanCollide", item.CanCollide)
	item:SetAttribute("OriginalCanTouch", item.CanTouch)
	CollectionService:AddTag(item, WORLD_ITEM_TAG)
	linkPresentationRoot(root, item)
	if definition.consumable then
		CollectionService:AddTag(item, CONSUMABLE_TAG)
	end

	local storedItem: StoredItem? = nil
	if definition.storable then
		storedItem = {
			kind = "WorldItem",
			itemType = validatedItemType :: GameTypes.StorableItemType,
		}
	end

	local record: WorldItemRecord = {
		part = item,
		root = root,
		itemType = validatedItemType,
		storedItem = storedItem,
		storable = definition.storable,
		loadoutItemType = if definition.loadoutPickup then validatedItemType else nil,
		hungerRestore = definition.hungerRestore,
		fuelValue = definition.fuelValue,
		state = initialState,
		owner = nil,
		lastInteractorUserId = sourceUserId,
		pickupOwnerUserId = 0,
		revision = 0,
		lastUpdateAt = 0,
		lastActivityAt = 0,
		releaseMotionState = nil,
		idleSince = os.clock(),
		idleCleanupScheduled = false,
		expires = definition.expires,
		countsTowardGlobalCap = true,
		destroyOnConsume = true,
		clearanceRadius = clearanceRadius,
		moveWholeModel = moveWholeModel,
		rigidCarry = false,
		carryPartStates = nil,
		originalAnchored = item.Anchored,
		originalCanCollide = item.CanCollide,
		originalCanTouch = item.CanTouch,
		onDragStarted = nil,
		onStored = nil,
		onReleased = nil,
		destroyingConnection = nil,
	}
	recordsByPart[item] = record
	liveItemCount += 1
	if fromStored then
		transition(record, "Stored", "World")
	end

	record.destroyingConnection = root.Destroying:Connect(function()
		if recordsByPart[item] ~= record then
			return
		end
		local owner = record.owner
		if owner and draggedByPlayer[owner] == record then
			draggedByPlayer[owner] = nil
			sendDragState(owner, false, nil, record.revision, DragReason.Invalid)
		end
		record.owner = nil
		removeRecord(record)
	end)

	root.Parent = ensureWorldItemsFolder()
	setServerNetworkOwner(item)
	scheduleIdleCleanup(record)
	return item
end

function WorldItemSystem.RegisterExternalItem(definition: ExternalItemRegistration): boolean
	local root = definition.root
	local handle = definition.handle
	local storedItem = definition.storedItem
	local countsTowardGlobalCap = definition.countsTowardGlobalCap == true
	local moveWholeModel = definition.moveWholeModel == true
	local rigidCarry = definition.rigidCarry == true
	local storable = definition.storable ~= false
	local itemType = ""
	local storedFuelValue: number? = nil
	if storedItem.kind == "WorldItem" then
		itemType = storedItem.itemType
	elseif storedItem.kind == "Astronaut" then
		if storedItem.astronautId == "" then
			return false
		end
	else
		if storedItem.corpseId == "" or storedItem.enemyType == "" then
			return false
		end
		itemType = storedItem.enemyType
		storedFuelValue = storedItem.fuelValue
	end
	local fuelValue = definition.fuelValue or storedFuelValue
	if
		recordsByPart[handle] ~= nil
		or not root:IsDescendantOf(Workspace)
		or (handle ~= root and not handle:IsDescendantOf(root))
		or not handle:IsDescendantOf(Workspace)
		or (storable and definition.onStored == nil)
		or (moveWholeModel and not root:IsA("Model"))
		or (rigidCarry and (not moveWholeModel or not root:IsA("Model")))
		or (fuelValue ~= nil and (not isFiniteNumber(fuelValue) or fuelValue <= 0))
	then
		return false
	end
	if countsTowardGlobalCap and liveItemCount >= GameConfig.WORLD_ITEMS.GLOBAL_CAP then
		return false
	end

	local clearanceRadius = definition.clearanceRadius or math.max(handle.Size.X, handle.Size.Y, handle.Size.Z) / 2
	if not isFiniteNumber(clearanceRadius) or clearanceRadius <= 0 then
		return false
	end

	handle:SetAttribute("State", "World")
	handle:SetAttribute("DragOwnerUserId", 0)
	handle:SetAttribute("PickupOwnerUserId", 0)
	handle:SetAttribute("Revision", 0)
	handle:SetAttribute("StoredKind", storedItem.kind)
	handle:SetAttribute("ItemType", itemType)
	handle:SetAttribute("DragClearanceRadius", clearanceRadius)
	handle:SetAttribute("DragWholeModel", moveWholeModel)
	handle:SetAttribute("RigidCarry", rigidCarry)
	handle:SetAttribute("OriginalAnchored", handle.Anchored)
	handle:SetAttribute("OriginalCanCollide", handle.CanCollide)
	handle:SetAttribute("OriginalCanTouch", handle.CanTouch)
	handle:SetAttribute("FuelValue", fuelValue or 0)
	handle:SetAttribute("HungerRestore", 0)
	handle:SetAttribute("Storable", storable)
	handle:SetAttribute("PickupToHotbar", false)
	handle:SetAttribute("LoadoutItemType", "")
	CollectionService:AddTag(handle, WORLD_ITEM_TAG)
	linkPresentationRoot(root, handle)

	local record: WorldItemRecord = {
		part = handle,
		root = root,
		itemType = itemType,
		storedItem = storedItem,
		storable = storable,
		loadoutItemType = nil,
		hungerRestore = nil,
		fuelValue = fuelValue,
		state = "World",
		owner = nil,
		lastInteractorUserId = 0,
		pickupOwnerUserId = 0,
		revision = 0,
		lastUpdateAt = 0,
		lastActivityAt = 0,
		releaseMotionState = nil,
		idleSince = os.clock(),
		idleCleanupScheduled = false,
		expires = definition.expires == true,
		countsTowardGlobalCap = countsTowardGlobalCap,
		destroyOnConsume = false,
		clearanceRadius = clearanceRadius,
		moveWholeModel = moveWholeModel,
		rigidCarry = rigidCarry,
		carryPartStates = nil,
		originalAnchored = handle.Anchored,
		originalCanCollide = handle.CanCollide,
		originalCanTouch = handle.CanTouch,
		onDragStarted = definition.onDragStarted,
		onStored = definition.onStored,
		onReleased = definition.onReleased,
		destroyingConnection = nil,
	}
	recordsByPart[handle] = record
	if countsTowardGlobalCap then
		liveItemCount += 1
	end
	record.destroyingConnection = root.Destroying:Connect(function()
		if recordsByPart[handle] ~= record then
			return
		end
		local owner = record.owner
		if owner and draggedByPlayer[owner] == record then
			draggedByPlayer[owner] = nil
			sendDragState(owner, false, nil, record.revision, DragReason.Invalid)
		end
		record.owner = nil
		removeRecord(record)
	end)
	setServerNetworkOwner(handle)
	scheduleIdleCleanup(record)
	return true
end

function WorldItemSystem.UnregisterExternalItem(handle: BasePart): boolean
	local record = recordsByPart[handle]
	if not record or record.destroyOnConsume or record.state ~= "World" or record.owner ~= nil then
		return false
	end
	record.state = "Consumed"
	handle:SetAttribute("State", "Consumed")
	handle:SetAttribute("DragOwnerUserId", 0)
	handle:SetAttribute("PickupOwnerUserId", 0)
	removeRecord(record)
	return true
end

function WorldItemSystem.SpawnItem(itemType: string, position: Vector3, sourcePlayer: Player?): BasePart?
	return createItem(itemType, position, false, false, sourcePlayer)
end

function WorldItemSystem.SpawnRequiredOpeningItem(itemType: string, position: Vector3): BasePart?
	local coalTypes = GameConfig.MINING.RESOURCES.Coal.pickupItemTypes
	if
		itemType ~= UpgradeCatalog.GetStartingPickaxeItemType()
		and itemType ~= coalTypes.Fragment
		and itemType ~= coalTypes.Chunk
	then
		return nil
	end
	-- Callers bound these pools by original crew supply and stable recovery receipts.
	return createItem(itemType, position, false, true, nil)
end

function WorldItemSystem.SpawnConsumable(itemType: string, position: Vector3): BasePart?
	local _, definition = getItemDefinition(itemType)
	if definition == nil or not definition.consumable then
		return nil
	end
	return createItem(itemType, position, false, false, nil)
end

function WorldItemSystem.SpawnLoadoutPickup(itemType: string, position: Vector3, sourcePlayer: Player?): BasePart?
	local _, definition = getItemDefinition(itemType)
	if definition == nil or not definition.loadoutPickup then
		return nil
	end
	return createItem(itemType, position, false, false, sourcePlayer)
end

function WorldItemSystem.DropEquippedLoadoutItem(player: Player): boolean
	if
		player.Parent ~= Players
		or not RunState.CanPlayerAct(player)
		or player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or draggedByPlayer[player] ~= nil
	then
		return false
	end

	local itemType, tool = LoadoutSystem.GetEquippedItem(player)
	local definition = if itemType ~= nil then GROUND_TOOL_DEFINITIONS[itemType] else nil
	local root = getRootPart(player)
	if itemType == nil or tool == nil or definition == nil or definition.droppable ~= true or root == nil then
		return false
	end

	local now = os.clock()
	if now - (lastLoadoutDropAt[player] or -math.huge) < GameConfig.LOADOUT.DROP_COOLDOWN_SECONDS then
		return false
	end

	-- The player's root height can be inside an upslope several studs ahead, so resolve a
	-- supported surface before creating an unanchored pickup there.
	local dropSurface = findSupportedDropSurface(player, root)
	if dropSurface == nil then
		return false
	end

	local pickup = WorldItemSystem.SpawnLoadoutPickup(itemType, dropSurface.Position, player)
	if pickup == nil then
		return false
	end
	local record = recordsByPart[pickup]
	local supportedPosition = WorldItemPlacementRules.ResolveSurfacePosition(
		dropSurface.Position,
		dropSurface.Normal,
		pickup.CFrame,
		pickup.Size,
		GameConfig.WORLD_ITEMS.DROP_SURFACE_CLEARANCE_STUDS
	)
	if record == nil or supportedPosition == nil then
		WorldItemSystem.DestroyItem(pickup)
		return false
	end

	setRecordPosition(record, supportedPosition)
	pickup.AssemblyLinearVelocity = Vector3.zero
	pickup.AssemblyAngularVelocity = Vector3.zero
	setServerNetworkOwner(pickup)

	local chargeAttribute = GameConfig.RANGED_WEAPONS.TOOL_CHARGE_ATTRIBUTE_NAME
	local maximumChargeAttribute = GameConfig.RANGED_WEAPONS.TOOL_MAX_CHARGE_ATTRIBUTE_NAME
	local charge = tool:GetAttribute(chargeAttribute)
	local maximumCharge = tool:GetAttribute(maximumChargeAttribute)
	if type(charge) == "number" and type(maximumCharge) == "number" then
		pickup:SetAttribute(chargeAttribute, charge)
		pickup:SetAttribute(maximumChargeAttribute, maximumCharge)
	end

	if not LoadoutSystem.TryRemoveEquippedItem(player, itemType, tool) then
		WorldItemSystem.DestroyItem(pickup)
		return false
	end
	lastLoadoutDropAt[player] = now
	return true
end

function WorldItemSystem.TryBeginDrag(player: Player, item: BasePart): (boolean, number, number)
	local currentDrag = draggedByPlayer[player]
	if currentDrag then
		return false, currentDrag.revision, DragReason.Busy
	end

	local record = recordsByPart[item]
	if
		record ~= nil
		and item:GetAttribute("OpeningStarterPickaxe") == true
		and not LoadoutSystem.CanAcquireStarterPickaxe(player)
	then
		return false, record.revision, DragReason.Invalid
	end
	if
		not RunState.CanPlayerAct(player, getInteractionAction(record))
		and (record == nil or not isReservedCraftingOutputInteraction(player, record))
	then
		return false, if record then record.revision else 0, DragReason.NotAlive
	end
	if
		not record
		or record.state ~= "World"
		or record.owner ~= nil
		or (record.pickupOwnerUserId ~= 0 and record.pickupOwnerUserId ~= player.UserId)
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return false, if record then record.revision else 0, DragReason.Invalid
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return false, record.revision, DragReason.Invalid
	end
	if (item.Position - root.Position).Magnitude > GameConfig.WORLD_ITEMS.GRAB_DISTANCE then
		return false, record.revision, DragReason.TooFar
	end

	record.revision = nextRevision(record.revision)
	record.owner = player
	record.lastInteractorUserId = player.UserId
	record.lastUpdateAt = os.clock() - (1 / GameConfig.NETWORK.MAX_DRAG_UPDATES_PER_SECOND)
	record.lastActivityAt = os.clock()
	record.releaseMotionState = nil
	record.lastClearDragPosition = nil
	if not beginRigidCarry(record) then
		record.owner = nil
		return false, record.revision, DragReason.Invalid
	end
	local initialClearPosition = resolveDragClearance(record, player, item.Position)
	if initialClearPosition then
		-- A fresh ragdoll can rest partly inside Terrain. Start its actual carry at
		-- the recovered pose so the first update does not snap back to a hidden lift.
		setRecordPosition(record, initialClearPosition)
		record.lastClearDragPosition = initialClearPosition
	end
	-- From the recovered pose, not one embedded in Terrain. The grab range keeps the carrier
	-- beside the item, so this is only false through a wall.
	record.carrierAnchor = root.Position
	record.carrierLinked = not carrierBlocked(record, item.Position, root.Position)
	record.releaseMotionState = WorldItemReleaseRules.Begin(item.Position, os.clock())
	if not transition(record, "World", "Dragged") then
		record.owner = nil
		finishRigidCarry(record)
		return false, record.revision, DragReason.Busy
	end

	draggedByPlayer[player] = record
	item:SetAttribute("DragOwnerUserId", player.UserId)
	item:SetAttribute("Revision", record.revision)
	item.AssemblyLinearVelocity = Vector3.zero
	item.AssemblyAngularVelocity = Vector3.zero
	item.Anchored = true
	item.CanCollide = false
	item.CanTouch = false
	local onDragStarted = record.onDragStarted
	if onDragStarted then
		local succeeded, acceptedOrMessage = xpcall(function()
			return onDragStarted(player)
		end, debug.traceback)
		if not succeeded or acceptedOrMessage ~= true then
			if not succeeded then
				warn(`[WorldItemSystem] External drag-start callback failed:\n{acceptedOrMessage}`)
			end
			releaseDrag(record, DragReason.Invalid, false)
			return false, record.revision, DragReason.Invalid
		end
	end
	if record.fuelValue ~= nil then
		TutorialProgressSystem.RecordAcceptedAction(player, "PickUpFuel", {
			itemType = record.itemType,
		})
	end
	OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "FirstMeaningfulInteraction")
	notifyDragStarted(player, record.itemType)
	startDragWatchdog(record)
	return true, record.revision, DragReason.None
end

function WorldItemSystem.UpdateDrag(player: Player, revision: number, position: Vector3, bypassRateLimit: boolean?)
	local record = draggedByPlayer[player]
	if
		not record
		or record.state ~= "Dragged"
		or record.owner ~= player
		or record.revision ~= revision
		or not isFiniteVector3(position)
	then
		return
	end
	if
		not RunState.CanPlayerAct(player, getInteractionAction(record))
		and not isReservedCraftingOutputInteraction(player, record)
	then
		releaseDrag(record, DragReason.NotAlive, true)
		return
	end

	local now = os.clock()
	local minimumUpdateInterval = 1 / GameConfig.NETWORK.MAX_DRAG_UPDATES_PER_SECOND
	if bypassRateLimit ~= true and now - record.lastUpdateAt < minimumUpdateInterval then
		return
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) then
		releaseDrag(record, DragReason.Invalid, true)
		return
	end

	local offset = position - root.Position
	local offsetMagnitude = offset.Magnitude
	if not isFiniteNumber(offsetMagnitude) then
		return
	end
	local clampedPosition = position
	if offsetMagnitude > GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE then
		clampedPosition = root.Position + offset.Unit * GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	end
	local unobstructedPosition = clampedPosition

	local dragOffset = clampedPosition - root.Position
	if dragOffset.Magnitude > 0 then
		local filter: { Instance } = { record.root }
		local character = player.Character
		if character then
			table.insert(filter, character)
		end
		dragRaycastParams.FilterDescendantsInstances = filter
		local obstruction = Workspace:Raycast(root.Position, dragOffset, dragRaycastParams)
		if obstruction then
			local clearance = record.clearanceRadius
			local travelDistance = math.max(0, obstruction.Distance - clearance)
			clampedPosition = root.Position + dragOffset.Unit * travelDistance
		end
	end

	local safePosition = resolveDragClearance(record, player, clampedPosition, root.Position)
	if safePosition == nil then
		return
	end
	clampedPosition = safePosition
	record.lastClearDragPosition = safePosition
	record.lastUpdateAt = now
	record.lastActivityAt = now
	local releaseMotionState = record.releaseMotionState
	if releaseMotionState == nil then
		releaseMotionState = WorldItemReleaseRules.Begin(record.part.Position, now)
	end
	if releaseMotionState ~= nil then
		record.releaseMotionState =
			WorldItemReleaseRules.Update(releaseMotionState, clampedPosition, now, RELEASE_MOTION_CONFIG)
	end
	setRecordPosition(record, clampedPosition)
	dragPositionChanged:Fire(player, record.part, clampedPosition, unobstructedPosition)
end

function WorldItemSystem.EndDrag(player: Player, revision: number, finalPosition: Vector3?)
	local record = draggedByPlayer[player]
	if not record then
		sendDragState(player, false, nil, revision, DragReason.Stale)
		return
	end
	if record.state ~= "Dragged" or record.owner ~= player then
		sendDragState(player, false, nil, record.revision, DragReason.Invalid)
		return
	end
	if record.revision ~= revision then
		sendDragState(player, true, record.part, record.revision, DragReason.Stale)
		return
	end
	if
		not RunState.CanPlayerAct(player, getInteractionAction(record))
		and not isReservedCraftingOutputInteraction(player, record)
	then
		releaseDrag(record, DragReason.NotAlive, true)
		return
	end
	if finalPosition ~= nil then
		-- The release request is reliable, so apply its final validated position even if the latest
		-- unreliable drag update was lost or arrived out of order.
		WorldItemSystem.UpdateDrag(player, revision, finalPosition, true)
		if draggedByPlayer[player] ~= record then
			return
		end
	end
	releaseDrag(record, DragReason.None, true)
end

function WorldItemSystem.GetDraggedItem(player: Player): BasePart?
	local record = draggedByPlayer[player]
	if record and record.state == "Dragged" and record.owner == player then
		return record.part
	end
	return nil
end

function WorldItemSystem.ReleaseParticipantDragsForCinematic()
	local recordsToRelease: { WorldItemRecord } = {}
	for player, record in draggedByPlayer do
		if RunState.IsParticipant(player) and record.state == "Dragged" and record.owner == player then
			table.insert(recordsToRelease, record)
		end
	end
	for _, record in recordsToRelease do
		local owner = record.owner :: Player
		local itemType = record.loadoutItemType
		local starterPickaxe = itemType == UpgradeCatalog.GetStartingPickaxeItemType()
			and record.part:GetAttribute("OpeningStarterPickaxe") == true
		releaseDrag(record, DragReason.NotAlive, true)
		-- A player still dragging their starter pickaxe when the first raid's cinematic starts
		-- would find it on the floor with no weapon for the fight. They get it as a tool instead,
		-- under the same rules as picking it up.
		if
			starterPickaxe
			and recordsByPart[record.part] == record
			and record.state == "World"
			and LoadoutSystem.TryAcquireStarterPickaxe(owner)
		then
			notifyLoadoutItemPickedUp(owner, record.part, itemType :: string)
			destroyRecord(record, "Consumed")
		end
	end
end

function WorldItemSystem.GetWorldItemsContainer(): Instance
	return ensureWorldItemsFolder()
end

function WorldItemSystem.HasSpawnCapacity(count: number): boolean
	return isFiniteNumber(count)
		and count >= 0
		and count % 1 == 0
		and liveItemCount + count <= GameConfig.WORLD_ITEMS.GLOBAL_CAP
end

function WorldItemSystem.ResolveItemHandle(instance: Instance): BasePart?
	if instance:IsA("BasePart") and recordsByPart[instance] ~= nil then
		return instance
	end

	local current: Instance? = instance
	while current and current ~= Workspace do
		local reference = current:FindFirstChild(WORLD_ITEM_HANDLE_REFERENCE_NAME)
		local handle = if reference and reference:IsA("ObjectValue") then reference.Value else nil
		if handle and handle:IsA("BasePart") and recordsByPart[handle] ~= nil then
			return handle
		end
		current = current.Parent
	end
	return nil
end

function WorldItemSystem.GetFuelValue(instance: Instance): number?
	local handle = WorldItemSystem.ResolveItemHandle(instance)
	local record = if handle then recordsByPart[handle] else nil
	if
		handle
		and handle:GetAttribute("OpeningRequiredCoal") == true
		and BraceletOnboardingSystem.HasUnfundedDemand()
	then
		return nil
	end
	if
		record == nil
		or (record.state ~= "World" and record.state ~= "Dragged")
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(record.part, WORLD_ITEM_TAG)
	then
		return nil
	end

	local fuelValue = record.fuelValue
	if fuelValue == nil or not isFiniteNumber(fuelValue) or fuelValue <= 0 then
		return nil
	end
	return fuelValue
end

function WorldItemSystem.ConsumeFuelItem(instance: Instance): number?
	local handle = WorldItemSystem.ResolveItemHandle(instance)
	if handle == nil then
		return nil
	end
	local fuelValue = WorldItemSystem.GetFuelValue(handle)
	local record = recordsByPart[handle]
	if fuelValue == nil or record == nil then
		return nil
	end

	handle:SetAttribute("OpeningFuelConsumed", true)
	destroyRecord(record, "Consumed")
	return fuelValue
end

-- The fuel an item of this type carries, for one still in a bracelet.
function WorldItemSystem.GetStoredFuelValue(itemType: string): number?
	local _, definition = getItemDefinition(itemType)
	local fuelValue = if definition then definition.fuelValue else nil
	return if fuelValue ~= nil and isFiniteNumber(fuelValue) and fuelValue > 0 then fuelValue else nil
end

function WorldItemSystem.GetItemType(item: BasePart): string?
	local record = recordsByPart[item]
	return if record then record.itemType else nil
end

function WorldItemSystem.GetItemRoot(item: BasePart): Instance?
	local record = recordsByPart[item]
	return if record then record.root else nil
end

function WorldItemSystem.SetLastInteractor(item: BasePart, player: Player?): boolean
	local record = recordsByPart[item]
	if record == nil or (player ~= nil and player.Parent ~= Players) then
		return false
	end
	record.lastInteractorUserId = if player then player.UserId else 0
	return true
end

function WorldItemSystem.GetLastInteractor(item: BasePart): Player?
	local record = recordsByPart[item]
	if record == nil or record.lastInteractorUserId == 0 then
		return nil
	end
	return Players:GetPlayerByUserId(record.lastInteractorUserId)
end

function WorldItemSystem.IsWorldItemLocked(item: BasePart): boolean
	local record = recordsByPart[item]
	return record ~= nil and record.state == "Locked"
end

function WorldItemSystem.TryLockWorldItem(item: BasePart, expectedItemType: string?): boolean
	local record = recordsByPart[item]
	if
		record == nil
		or item:GetAttribute("OpeningRequiredFuel") == true
		or record.state ~= "World"
		or record.owner ~= nil
		or (expectedItemType ~= nil and record.itemType ~= expectedItemType)
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return false
	end

	record.revision = nextRevision(record.revision)
	item:SetAttribute("Revision", record.revision)
	return transition(record, "World", "Locked")
end

function WorldItemSystem.UnlockWorldItem(item: BasePart): boolean
	local record = recordsByPart[item]
	if record == nil or not transition(record, "Locked", "World") then
		return false
	end
	record.revision = nextRevision(record.revision)
	item:SetAttribute("Revision", record.revision)
	record.idleSince = os.clock()
	setServerNetworkOwner(item)
	scheduleIdleCleanup(record)
	return true
end

function WorldItemSystem.SetPickupOwner(item: BasePart, player: Player?): boolean
	local record = recordsByPart[item]
	if record == nil or (player ~= nil and player.Parent ~= Players) then
		return false
	end
	local userId = if player then player.UserId else 0
	record.pickupOwnerUserId = userId
	item:SetAttribute("PickupOwnerUserId", userId)
	return true
end

function WorldItemSystem.SetItemCFrame(item: BasePart, targetCFrame: CFrame): boolean
	local record = recordsByPart[item]
	if record == nil or not isRecordRootInWorkspace(record) then
		return false
	end
	if record.moveWholeModel and record.root:IsA("Model") then
		local handleToPivot = item.CFrame:ToObjectSpace(record.root:GetPivot())
		record.root:PivotTo(targetCFrame * handleToPivot)
	else
		item.CFrame = targetCFrame
	end
	setServerNetworkOwner(item)
	return true
end

function WorldItemSystem.OnItemReleased(callback: ItemReleasedCallback)
	table.insert(itemReleasedCallbacks, callback)
end

function WorldItemSystem.OnLoadoutItemPickedUp(callback: LoadoutItemPickedUpCallback)
	table.insert(loadoutItemPickedUpCallbacks, callback)
end

function WorldItemSystem.OnDragStarted(callback: DragStartedCallback)
	table.insert(dragStartedCallbacks, callback)
end

function WorldItemSystem.RegisterUpgradeHandler(
	canReceiveCallback: UpgradeCanReceiveCallback,
	applyCallback: UpgradeApplyCallback
): boolean
	if upgradeCanReceiveCallback ~= nil or upgradeApplyCallback ~= nil then
		return false
	end
	upgradeCanReceiveCallback = canReceiveCallback
	upgradeApplyCallback = applyCallback
	return true
end

-- FieldItemSystem takes the Use request for Flare and Med Gel items (the Scanner is a held
-- hotbar tool). It gets the
-- request's item, revision and aim point unchecked and validates them itself. It returns
-- whether the item is one of its own (false falls through to the upgrade path) and the
-- DragReason to report to the player (None when the use happened or it sent its own notice).
function WorldItemSystem.RegisterFieldItemHandler(callback: FieldItemUseCallback): boolean
	if fieldItemUseCallback ~= nil then
		return false
	end
	fieldItemUseCallback = callback
	return true
end

function WorldItemSystem.DestroyItem(item: BasePart): boolean
	local record = recordsByPart[item]
	if record == nil then
		return false
	end
	destroyRecord(record, "Consumed")
	return true
end

function WorldItemSystem.IsStorableItem(item: BasePart): boolean
	local record = recordsByPart[item]
	-- Crew coal is storable: OpeningCoalSystem holds it while it is in a bracelet
	-- (docs/specs/bracelet-crew-coal.md).
	if item:GetAttribute("OpeningRequiredFuel") == true then
		return false
	end
	return record ~= nil and record.storable and (record.state == "World" or record.state == "Dragged")
end

function WorldItemSystem.ConsumeWorldItem(item: BasePart): string?
	local record = recordsByPart[item]
	local storedItem = if record then record.storedItem else nil
	if
		not record
		or item:GetAttribute("OpeningRequiredFuel") == true
		or not record.destroyOnConsume
		or storedItem == nil
		or storedItem.kind ~= "WorldItem"
		or (record.state ~= "World" and record.state ~= "Dragged")
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return nil
	end

	local itemType = record.itemType
	destroyRecord(record, "Consumed")
	return itemType
end

local function snapshotStoredItem(record: WorldItemRecord): StoredItem?
	local storedItem = record.storedItem
	if storedItem ~= nil and storedItem.kind == "WorldItem" then
		local dropId = record.part:GetAttribute("OpeningCoalDropId")
		if record.part:GetAttribute("OpeningRequiredCoal") ~= true or type(dropId) ~= "string" or dropId == "" then
			return storedItem
		end
		-- Crew coal carries its identity into the bracelet, so it comes back as the same piece.
		return {
			kind = "WorldItem",
			itemType = storedItem.itemType,
			openingCoalDropId = dropId,
		}
	end
	if storedItem == nil or storedItem.kind ~= "EnemyCorpse" then
		return storedItem
	end

	local fuelValue = record.fuelValue
	if fuelValue == nil or not isFiniteNumber(fuelValue) or fuelValue <= 0 then
		return nil
	end
	return {
		kind = "EnemyCorpse",
		corpseId = storedItem.corpseId,
		enemyType = storedItem.enemyType,
		fuelValue = fuelValue,
	}
end

local function takeRecordForStorage(record: WorldItemRecord, player: Player): StoredItem?
	local storedItem = snapshotStoredItem(record)
	if
		not WorldItemSystem.IsStorableItem(record.part)
		or storedItem == nil
		or recordsByPart[record.part] ~= record
		or (record.state ~= "World" and record.state ~= "Dragged")
		or (record.owner ~= nil and record.owner ~= player)
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(record.part, WORLD_ITEM_TAG)
	then
		return nil
	end

	local carryWasActive = record.carryPartStates ~= nil
	if not beginRigidCarry(record) then
		return nil
	end
	local onStored = record.onStored
	if onStored then
		local ok, acceptedOrMessage = xpcall(function()
			return onStored(player)
		end, debug.traceback)
		if not ok then
			warn(`[WorldItemSystem] External storage callback failed:\n{acceptedOrMessage}`)
			if not carryWasActive then
				finishRigidCarry(record)
			end
			return nil
		elseif acceptedOrMessage ~= true then
			if not carryWasActive then
				finishRigidCarry(record)
			end
			return nil
		end
	end
	finishRigidCarry(record)

	local dragOwner = record.owner
	if dragOwner and draggedByPlayer[dragOwner] == record then
		draggedByPlayer[dragOwner] = nil
	end
	record.owner = nil
	record.state = "Stored"
	record.part:SetAttribute("DragOwnerUserId", 0)
	record.part:SetAttribute("State", "Stored")
	removeRecord(record)

	if not onStored and record.destroyOnConsume and record.root.Parent then
		record.root:Destroy()
	end

	if dragOwner then
		sendDragState(dragOwner, false, nil, record.revision, DragReason.None)
	end
	return storedItem
end

function WorldItemSystem.CanUseHeldCraftedOutput(player: Player, item: Instance?, revision: number?): boolean
	if player.Parent ~= Players or player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true then
		return false
	end
	local record = draggedByPlayer[player]
	if
		record == nil
		or record.state ~= "Dragged"
		or record.owner ~= player
		or recordsByPart[record.part] ~= record
		or ((item == nil) ~= (revision == nil))
		or (item ~= nil and item ~= record.part)
		or (revision ~= nil and revision ~= record.revision)
		or record.part:GetAttribute("CraftedOutput") ~= true
		or not isReservedCraftingOutputInteraction(player, record)
	then
		return false
	end
	local outputId = record.part:GetAttribute("CraftedOutputId")
	return type(outputId) == "string" and outputId ~= ""
end

function WorldItemSystem.TakeDraggedForStorage(player: Player): StoredItem?
	if
		player.Parent ~= Players
		or (not RunState.CanPlayerAct(player) and not WorldItemSystem.CanUseHeldCraftedOutput(player, nil, nil))
	then
		return nil
	end
	local record = draggedByPlayer[player]
	if not record or record.state ~= "Dragged" or record.owner ~= player then
		return nil
	end
	return takeRecordForStorage(record, player)
end

function WorldItemSystem.TakeNearbyForStorage(player: Player, item: BasePart): StoredItem?
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return nil
	end
	local record = recordsByPart[item]
	if not record or record.state ~= "World" or record.owner ~= nil then
		return nil
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > GameConfig.WORLD_ITEMS.GRAB_DISTANCE then
		return nil
	end
	return takeRecordForStorage(record, player)
end

-- Shared by the check and the consume below: the player may act, the item is a storable world
-- item of the expected type and revision that they own or nobody owns, and it is either in
-- their hands or loose within grab distance. `requireHeld` accepts only the first.
local function resolveNearbyUse(
	player: Player,
	item: BasePart,
	expectedItemType: string?,
	expectedRevision: number?,
	requireHeld: boolean
): WorldItemRecord?
	if
		player.Parent ~= Players
		or (
			not RunState.CanPlayerAct(player)
			and not (
				expectedRevision ~= nil and WorldItemSystem.CanUseHeldCraftedOutput(player, item, expectedRevision)
			)
		)
	then
		return nil
	end

	local record = recordsByPart[item]
	if
		not record
		or not record.storable
		or not record.destroyOnConsume
		or (expectedItemType ~= nil and record.itemType ~= expectedItemType)
		or (expectedRevision ~= nil and record.revision ~= expectedRevision)
		or (record.pickupOwnerUserId ~= 0 and record.pickupOwnerUserId ~= player.UserId)
		or record.root.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return nil
	end

	local maximumDistance: number
	if record.state == "World" and record.owner == nil and not requireHeld then
		maximumDistance = GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	elseif record.state == "Dragged" and record.owner == player and draggedByPlayer[player] == record then
		maximumDistance = GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	else
		return nil
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > maximumDistance then
		return nil
	end
	return record
end

-- Whether the player could use this item right now, without spending it (a reusable item, or a
-- check before an effect is committed). `requireHeld` refuses an item that is not in their hands.
function WorldItemSystem.CanUseNearbyWorldItem(
	player: Player,
	item: BasePart,
	expectedItemType: string?,
	expectedRevision: number?,
	requireHeld: boolean?
): boolean
	return resolveNearbyUse(player, item, expectedItemType, expectedRevision, requireHeld == true) ~= nil
end

function WorldItemSystem.ConsumeNearbyWorldItem(
	player: Player,
	item: BasePart,
	expectedItemType: string?,
	expectedRevision: number?
): string?
	if resolveNearbyUse(player, item, expectedItemType, expectedRevision, false) == nil then
		return nil
	end
	return WorldItemSystem.ConsumeWorldItem(item)
end

local function validateLoadoutItemInteraction(
	player: Player,
	item: BasePart,
	revision: number
): (WorldItemRecord?, number)
	if player.Parent ~= Players then
		return nil, DragReason.NotAlive
	end

	local record = recordsByPart[item]
	local isReservedCraftingPickup = record ~= nil and isReservedCraftingOutputInteraction(player, record)
	if not RunState.CanPlayerAct(player, getInteractionAction(record)) and not isReservedCraftingPickup then
		return nil, DragReason.NotAlive
	end
	local draggedRecord = draggedByPlayer[player]
	if draggedRecord ~= nil and draggedRecord.part ~= item then
		return nil, DragReason.Busy
	end
	if
		record == nil
		or record.loadoutItemType == nil
		or not record.destroyOnConsume
		or (record.pickupOwnerUserId ~= 0 and record.pickupOwnerUserId ~= player.UserId)
		or not isRecordRootInWorkspace(record)
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return nil, DragReason.Invalid
	end
	if record.revision ~= revision then
		return nil, DragReason.Stale
	end

	local maximumDistance: number
	if record.state == "World" and record.owner == nil then
		maximumDistance = GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	elseif record.state == "Dragged" and record.owner == player and draggedByPlayer[player] == record then
		maximumDistance = GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	else
		return nil, DragReason.Busy
	end

	local root = getRootPart(player)
	if root == nil or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil, DragReason.Invalid
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > maximumDistance then
		return nil, DragReason.TooFar
	end
	return record, DragReason.None
end

function WorldItemSystem.CanReceiveLoadoutPickup(player: Player, itemType: string): boolean
	if itemType == UpgradeCatalog.GetStartingPickaxeItemType() then
		return LoadoutSystem.CanAcquireStarterPickaxe(player)
	end
	if not UpgradeCatalog.IsUpgradeOutput(itemType) then
		return LoadoutSystem.CanAddItem(player, itemType)
	end
	local callback = upgradeCanReceiveCallback
	return callback ~= nil and callback(player, itemType)
end

function WorldItemSystem.TryPickupLoadoutItem(player: Player, item: BasePart, revision: number): (boolean, number)
	local record, reason = validateLoadoutItemInteraction(player, item, revision)
	if record == nil then
		return false, reason
	end
	local itemType = record.loadoutItemType :: string
	if UpgradeCatalog.IsUpgradeOutput(itemType) then
		return false, DragReason.Invalid
	end

	local acquired = if itemType == UpgradeCatalog.GetStartingPickaxeItemType()
		then item:GetAttribute("OpeningStarterPickaxe") == true and LoadoutSystem.TryAcquireStarterPickaxe(player)
		else LoadoutSystem.TryAddItem(player, itemType)
	if not acquired then
		return false, DragReason.Busy
	end
	local weaponDefinition = GameConfig.GROUND_TOOLS[itemType]
	if
		weaponDefinition ~= nil
		and weaponDefinition.isWeapon == true
		and item:GetAttribute("CraftedRecipeId") == nil
	then
		local sourceUserId = item:GetAttribute("SpawnSourceUserId")
		local source = if type(sourceUserId) ~= "number" or sourceUserId <= 0
			then "WorldPickup"
			elseif sourceUserId == player.UserId then "OwnDrop"
			else "TeammateGift"
		OnboardingAnalyticsSystem.RecordWeaponAcquisition(player, source, itemType)
	end

	notifyLoadoutItemPickedUp(player, item, itemType)
	destroyRecord(record, "Consumed")
	return true, DragReason.None
end

function WorldItemSystem.TryUseUpgradeItem(player: Player, item: BasePart, revision: number): (boolean, number)
	local record, reason = validateLoadoutItemInteraction(player, item, revision)
	if record == nil then
		return false, reason
	end
	local itemType = record.loadoutItemType :: string
	local callback = upgradeApplyCallback
	if callback == nil or not UpgradeCatalog.IsUpgradeOutput(itemType) then
		return false, DragReason.Invalid
	end
	local applied = if itemType == UpgradeCatalog.GetStartingStorageItemType()
		then BraceletOnboardingSystem.TryRedeemOutput(player, item, function()
			return callback(player, itemType)
		end)
		else callback(player, itemType)
	if not applied then
		return false, DragReason.Busy
	end

	-- Complete the fabricator lifecycle before destroying the output. Its
	-- Destroying listener is only a cleanup fallback and does not notify the UI.
	notifyLoadoutItemPickedUp(player, item, itemType)
	destroyRecord(record, "Consumed")
	return true, DragReason.None
end

function WorldItemSystem.ConsumeConsumable(player: Player, item: BasePart): (string?, number?)
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return nil, nil
	end

	local record = recordsByPart[item]
	if
		not record
		or record.hungerRestore == nil
		or record.hungerRestore <= 0
		or record.root.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
		or not CollectionService:HasTag(item, CONSUMABLE_TAG)
	then
		return nil, nil
	end

	local maximumDistance: number
	if record.state == "World" and record.owner == nil then
		maximumDistance = GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	elseif record.state == "Dragged" and record.owner == player and draggedByPlayer[player] == record then
		maximumDistance = GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	else
		return nil, nil
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil, nil
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > maximumDistance then
		return nil, nil
	end

	local itemType = record.itemType
	local hungerRestore = record.hungerRestore
	destroyRecord(record, "Consumed")
	return itemType, hungerRestore
end

function WorldItemSystem.ConsumeDraggedItem(player: Player): string?
	if not RunState.CanPlayerAct(player) then
		return nil
	end
	local record = draggedByPlayer[player]
	if not record or not record.storable or record.state ~= "Dragged" or record.owner ~= player then
		return nil
	end

	return WorldItemSystem.ConsumeWorldItem(record.part)
end

-- exactPosition keeps the item where it was asked for, instead of re-fitting a player's drop.
function WorldItemSystem.SpawnStoredItem(
	itemType: string,
	position: Vector3,
	bypassGlobalCap: boolean?,
	sourcePlayer: Player?,
	exactPosition: boolean?
): BasePart?
	local _, definition = getItemDefinition(itemType)
	if definition == nil or not definition.storable then
		return nil
	end
	local item = createItem(itemType, position, true, bypassGlobalCap, sourcePlayer)
	if item and sourcePlayer and exactPosition ~= true then
		local record = recordsByPart[item]
		if record == nil then
			WorldItemSystem.DestroyItem(item)
			return nil
		end
		local succeeded, resolved = pcall(function(): Vector3?
			local boundsCFrame, boundsSize = item.CFrame, item.Size
			if definition.resourcePickup == nil and record.root:IsA("Model") then
				boundsCFrame, boundsSize = record.root:GetBoundingBox()
			end
			local size = WorldItemPlacementRules.ResolveWorldAlignedSize(boundsCFrame, boundsSize)
			if size == nil then
				return nil
			end
			local target = WorldItemSystem.ResolveDropPosition(sourcePlayer, size)
			-- The model's bounding-box center need not coincide with its gameplay handle.
			return if target then target + item.Position - boundsCFrame.Position else nil
		end)
		if not succeeded or resolved == nil then
			WorldItemSystem.DestroyItem(item)
			return nil
		end
		setRecordPosition(record, resolved)
	end
	return item
end

function WorldItemSystem.ConnectDragPositionChanged(
	callback: (Player, BasePart, Vector3, Vector3) -> ()
): RBXScriptConnection
	return dragPositionChanged.Event:Connect(callback)
end

local function sendCurrentDragOrRejection(player: Player, revision: number, reason: number)
	local record = draggedByPlayer[player]
	if record and record.state == "Dragged" and record.owner == player then
		sendDragState(player, true, record.part, record.revision, reason)
	else
		sendDragState(player, false, nil, revision, reason)
	end
end

function WorldItemSystem.Init()
	if initialized then
		return
	end
	initialized = true
	if
		typeof(GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE) ~= "EnumItem"
		or GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE.EnumType ~= Enum.KeyCode
	then
		error("[WorldItemSystem] GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE must be an Enum.KeyCode", 2)
	end
	validateResourcePickupDefinitions()
	validateConsumableDefinitions()
	validateGroundToolDefinitions()
	validateGenericItemDefinitions()
	validateDropConfiguration()
	configureReleaseGraceCollisionGroup()
	ensureWorldItemsFolder()

	Packets.WorldItemRequest.listen(function(data: WorldItemRequestData, player: Player?)
		if player == nil then
			return
		end
		if not allowReliableRequest(player) then
			return
		end

		if data.action == WorldItemAction.BeginDrag then
			local item = data.item
			if not item or not item:IsA("BasePart") then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
				return
			end
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) ~= "number" or itemRevision ~= data.revision then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Stale)
				return
			end

			local accepted, revision, reason = WorldItemSystem.TryBeginDrag(player, item)
			if accepted then
				sendDragState(player, true, item, revision, reason)
			else
				sendCurrentDragOrRejection(player, revision, reason)
			end
		elseif data.action == WorldItemAction.EndDrag then
			WorldItemSystem.EndDrag(player, data.revision, data.position)
		elseif data.action == WorldItemAction.Pickup then
			local item = data.item
			if not item or not item:IsA("BasePart") then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
				return
			end
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) ~= "number" or itemRevision ~= data.revision then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Stale)
				return
			end

			local accepted, reason = WorldItemSystem.TryPickupLoadoutItem(player, item, data.revision)
			if not accepted then
				sendCurrentDragOrRejection(player, data.revision, reason)
			end
		elseif data.action == WorldItemAction.Use then
			local item = data.item
			if not item or not item:IsA("BasePart") then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
				return
			end
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) ~= "number" or itemRevision ~= data.revision then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Stale)
				return
			end

			local fieldItemHandler = fieldItemUseCallback
			if fieldItemHandler ~= nil then
				local claimed, fieldReason = fieldItemHandler(player, item, data.revision, data.position)
				if claimed then
					if fieldReason ~= DragReason.None then
						sendCurrentDragOrRejection(player, data.revision, fieldReason)
					end
					return
				end
			end

			local accepted, reason = WorldItemSystem.TryUseUpgradeItem(player, item, data.revision)
			if not accepted then
				sendCurrentDragOrRejection(player, data.revision, reason)
			end
		else
			sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
		end
	end)

	Packets.WorldItemUpdate.listen(function(data: WorldItemUpdateData, player: Player?)
		if player ~= nil then
			WorldItemSystem.UpdateDrag(player, data.revision, data.position)
		end
	end)

	Packets.LoadoutDropRequest.listen(function(requested: boolean, player: Player?)
		if requested and player ~= nil and allowReliableRequest(player) then
			WorldItemSystem.DropEquippedLoadoutItem(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		requestWindows[player] = nil
		lastLoadoutDropAt[player] = nil
		local record = draggedByPlayer[player]
		if record then
			releaseDrag(record, DragReason.Stale, false)
		end
	end)
end

function WorldItemSystem.Start()
	-- Low-rate server poll, not a RunService callback. Passes only do work while
	-- recently released items still ignore player characters.
	while true do
		task.wait(GameConfig.WORLD_ITEMS.RELEASE_GRACE_POLL_SECONDS)
		if next(releaseGraces) ~= nil then
			runReleaseGracePass()
		end
	end
end

return WorldItemSystem
