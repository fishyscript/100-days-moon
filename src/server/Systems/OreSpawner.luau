--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type ResourceCategory = "Metal" | "Crystal"
export type NodeSize = "Large" | "Medium" | "Small"

export type RewardEntry = {
	itemType: string,
	count: number,
}

export type DamageResult = {
	applied: boolean,
	destroyed: boolean,
	currentSize: NodeSize?,
	hitSize: NodeSize?,
	stageBroken: boolean?,
	healthRatio: number?,
	material: string?,
	replacementTarget: Model?,
	rewards: { RewardEntry }?,
	dropPosition: Vector3?,
}

type ResourceDefinition = {
	category: ResourceCategory,
	authoredName: string,
	fuelMultiplier: number,
	pickupItemTypes: {
		Fragment: string,
		Chunk: string,
	},
	fuelValues: {
		Fragment: number,
		Chunk: number,
	},
}

type RegionTypeDefinition = {
	requiredLevel: number,
	nodeCount: number,
	poolName: string,
}

type RewardDefinition = {
	fragmentCount: number,
	nextSize: NodeSize?,
	chunkCountByInitialSize: { [NodeSize]: number }?,
}

type WeightedEntry = {
	name: string,
	weight: number,
}

type TemplateMetadata = {
	template: Model,
	size: Vector3,
	footprintRadius: number,
	targetRadius: number,
}

type NodePlacement = {
	anchor: CFrame,
}

type RegionRecord = {
	part: BasePart,
	id: string,
	regionType: string,
	requiredLevel: number,
	nodeCount: number,
	weightedResources: { WeightedEntry },
	totalWeight: number,
	maximumFootprintRadius: number,
	liveCount: number,
	pendingRespawns: number,
	placementRetryScheduled: boolean,
	eligible: boolean,
}

type NodeRecord = {
	model: Model,
	collider: BasePart,
	region: RegionRecord,
	material: string,
	resourceDefinition: ResourceDefinition,
	originalSize: NodeSize,
	currentSize: NodeSize,
	health: number,
	anchor: CFrame,
	nodeId: string,
	targetRadius: number,
}

local MINING = GameConfig.MINING
local RESOURCES: { [string]: ResourceDefinition } = MINING.RESOURCES :: any
local REGION_POOLS: { [string]: { [string]: number } } = MINING.REGION_POOLS :: any
local REGION_TYPES: { [string]: RegionTypeDefinition } = MINING.REGION_TYPES :: any
local SIZE_WEIGHTS: { [ResourceCategory]: { [NodeSize]: number } } = MINING.SIZE_WEIGHTS :: any
local REWARDS: { [NodeSize]: RewardDefinition } = MINING.REWARDS :: any

local ORE_NODE_TAG = "OreNode"
local MINEABLE_ORE_TAG = "MineableOre"
local WEIGHT_TOTAL = 100
local WEIGHT_EPSILON = 1e-6
local DIRECTION_EPSILON = 1e-4

local RESOURCE_ORDER = MINING.RESOURCE_ORDER :: { string }
local CONFIG_NODE_SIZE_ORDER: { string } = MINING.NODE_SIZE_ORDER :: any
local NODE_SIZE_ORDER: { NodeSize } = { "Large", "Medium", "Small" }
local PICKUP_FORM_ORDER = MINING.PICKUP_FORM_ORDER :: { string }
local FUEL_BASE_VALUES: { [string]: number } = MINING.FUEL_BASE_VALUES :: any
local SIZE_INDEX: { [NodeSize]: number } = {
	Large = 1,
	Medium = 2,
	Small = 3,
}

local OreSpawner = {
	Priority = 60,
}

local random = Random.new()
local regions: { RegionRecord } = {}
local nodesByModel: { [Model]: NodeRecord } = {}
local nodeTemplates: { [string]: { [NodeSize]: TemplateMetadata } } = {}
local sizeEntriesByCategory: { [ResourceCategory]: { WeightedEntry } } = {}
local currentGeneratorLevel = 0
local initialized = false
local runtimeFolder: Folder? = nil
local oreNodesFolder: Folder? = nil
local oreRegionsFolder: Instance? = nil
local placementRaycastParams: RaycastParams? = nil
local nodePlacementOverlapParams: OverlapParams? = nil
local obstaclePlacementOverlapParams: OverlapParams? = nil

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function asNodeSize(value: any): NodeSize?
	if value == "Large" then
		return "Large"
	elseif value == "Medium" then
		return "Medium"
	elseif value == "Small" then
		return "Small"
	end
	return nil
end

local function requirePositiveNumber(value: any, label: string)
	if type(value) ~= "number" or not isFiniteNumber(value) or value <= 0 then
		error(`[OreSpawner] {label} must be a positive finite number`, 2)
	end
end

local function requireNonnegativeNumber(value: any, label: string)
	if type(value) ~= "number" or not isFiniteNumber(value) or value < 0 then
		error(`[OreSpawner] {label} must be a nonnegative finite number`, 2)
	end
end

local function requirePositiveInteger(value: any, label: string)
	requirePositiveNumber(value, label)
	if type(value) ~= "number" or value % 1 ~= 0 then
		error(`[OreSpawner] {label} must be an integer`, 2)
	end
end

local function readStringAttribute(instance: Instance, attributeName: string): string
	local value = instance:GetAttribute(attributeName)
	if type(value) ~= "string" or value == "" then
		error(`[OreSpawner] {instance:GetFullName()}.{attributeName} must be a non-empty string`, 2)
	end
	return value
end

local function readIntegerAttribute(instance: Instance, attributeName: string): number
	local value = instance:GetAttribute(attributeName)
	if type(value) ~= "number" or not isFiniteNumber(value) or value < 0 or value % 1 ~= 0 then
		error(`[OreSpawner] {instance:GetFullName()}.{attributeName} must be a nonnegative integer`, 2)
	end
	return value
end

local function parseNonnegativeInteger(value: any): (number?, string)
	if type(value) ~= "number" then
		return nil, "must be a number"
	elseif not isFiniteNumber(value) then
		return nil, "must be finite"
	elseif value < 0 or value % 1 ~= 0 then
		return nil, "must be a nonnegative integer"
	end
	return value, ""
end

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing then
		if not existing:IsA("Folder") then
			error(`[OreSpawner] {existing:GetFullName()} must be a Folder`, 2)
		end
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function buildWeightedEntries(
	weights: { [string]: number },
	orderedNames: { string },
	label: string
): ({ WeightedEntry }, number)
	local entries: { WeightedEntry } = {}
	local totalWeight = 0
	local seen: { [string]: boolean } = {}
	for _, name in orderedNames do
		local weight = weights[name]
		if weight ~= nil then
			requirePositiveNumber(weight, `{label}.{name}`)
			table.insert(entries, {
				name = name,
				weight = weight,
			})
			totalWeight += weight
			seen[name] = true
		end
	end
	for name in weights do
		if not seen[name] then
			error(`[OreSpawner] {label} contains unordered or unknown key "{name}"`, 2)
		end
	end
	if #entries == 0 then
		error(`[OreSpawner] {label} must not be empty`, 2)
	end
	if math.abs(totalWeight - WEIGHT_TOTAL) > WEIGHT_EPSILON then
		error(`[OreSpawner] {label} weights must total {WEIGHT_TOTAL}; got {totalWeight}`, 2)
	end
	return entries, totalWeight
end

local function chooseWeighted(entries: { WeightedEntry }, totalWeight: number): string
	local roll = random:NextNumber(0, totalWeight)
	local accumulatedWeight = 0
	for _, entry in entries do
		accumulatedWeight += entry.weight
		if roll < accumulatedWeight then
			return entry.name
		end
	end
	return entries[#entries].name
end

local function validateConfig()
	requirePositiveNumber(MINING.STAGE_HEALTH, "GameConfig.MINING.STAGE_HEALTH")
	requireNonnegativeNumber(MINING.NODE_RESPAWN_SECONDS, "GameConfig.MINING.NODE_RESPAWN_SECONDS")
	requirePositiveNumber(MINING.NODE_PLACEMENT_RETRY_SECONDS, "GameConfig.MINING.NODE_PLACEMENT_RETRY_SECONDS")
	requireNonnegativeNumber(MINING.NODE_MIN_SPACING, "GameConfig.MINING.NODE_MIN_SPACING")
	requirePositiveInteger(MINING.NODE_PLACEMENT_ATTEMPTS, "GameConfig.MINING.NODE_PLACEMENT_ATTEMPTS")
	requireNonnegativeNumber(
		MINING.NODE_PLACEMENT_OVERLAP_SHRINK_STUDS,
		"GameConfig.MINING.NODE_PLACEMENT_OVERLAP_SHRINK_STUDS"
	)
	requireNonnegativeNumber(MINING.DROP_SCATTER_RADIUS, "GameConfig.MINING.DROP_SCATTER_RADIUS")
	requireNonnegativeNumber(MINING.DROP_HEIGHT, "GameConfig.MINING.DROP_HEIGHT")

	if
		#CONFIG_NODE_SIZE_ORDER ~= 3
		or CONFIG_NODE_SIZE_ORDER[1] ~= "Large"
		or CONFIG_NODE_SIZE_ORDER[2] ~= "Medium"
		or CONFIG_NODE_SIZE_ORDER[3] ~= "Small"
	then
		error("[OreSpawner] GameConfig.MINING.NODE_SIZE_ORDER must be Large, Medium, Small", 2)
	end
	if #PICKUP_FORM_ORDER ~= 2 or PICKUP_FORM_ORDER[1] ~= "Fragment" or PICKUP_FORM_ORDER[2] ~= "Chunk" then
		error("[OreSpawner] GameConfig.MINING.PICKUP_FORM_ORDER must be Fragment, Chunk", 2)
	end
	for _, form in PICKUP_FORM_ORDER do
		requirePositiveNumber(FUEL_BASE_VALUES[form], `GameConfig.MINING.FUEL_BASE_VALUES.{form}`)
	end

	local seenResources: { [string]: boolean } = {}
	local seenPickupItemTypes: { [string]: boolean } = {}
	for _, material in RESOURCE_ORDER do
		if seenResources[material] then
			error(`[OreSpawner] Duplicate material "{material}" in GameConfig.MINING.RESOURCE_ORDER`, 2)
		end
		seenResources[material] = true
		local definition = RESOURCES[material]
		if definition == nil then
			error(`[OreSpawner] Missing GameConfig.MINING.RESOURCES.{material}`, 2)
		end
		if definition.category ~= "Metal" and definition.category ~= "Crystal" then
			error(`[OreSpawner] Invalid category for resource "{material}"`, 2)
		end
		if type(definition.authoredName) ~= "string" or definition.authoredName == "" then
			error(`[OreSpawner] Resource "{material}" needs a non-empty authoredName`, 2)
		end
		requireNonnegativeNumber(definition.fuelMultiplier, `GameConfig.MINING.RESOURCES.{material}.fuelMultiplier`)
		if definition.category == "Metal" and definition.fuelMultiplier <= 0 then
			error(`[OreSpawner] Metal resource "{material}" must have a positive fuel multiplier`, 2)
		elseif definition.category == "Crystal" and definition.fuelMultiplier ~= 0 then
			error(`[OreSpawner] Crystal resource "{material}" must have a zero fuel multiplier`, 2)
		end
		for _, form in PICKUP_FORM_ORDER do
			local itemType = definition.pickupItemTypes[form]
			local fuelValue = definition.fuelValues[form]
			if type(itemType) ~= "string" or itemType == "" then
				error(`[OreSpawner] Resource "{material}" has an invalid {form} item type`, 2)
			end
			if type(fuelValue) ~= "number" or not isFiniteNumber(fuelValue) or fuelValue < 0 then
				error(`[OreSpawner] Resource "{material}" has an invalid {form} fuel value`, 2)
			end
			if seenPickupItemTypes[itemType] then
				error(`[OreSpawner] Duplicate resource pickup item type "{itemType}"`, 2)
			end
			seenPickupItemTypes[itemType] = true
			local expectedFuelValue = FUEL_BASE_VALUES[form] * definition.fuelMultiplier
			if math.abs(fuelValue - expectedFuelValue) > WEIGHT_EPSILON then
				error(`[OreSpawner] Resource "{material}" {form} fuel must equal base value times its multiplier`, 2)
			end
		end
	end
	for material in RESOURCES do
		if not seenResources[material] then
			error(`[OreSpawner] Resource "{material}" is missing from RESOURCE_ORDER`, 2)
		end
	end

	local function cacheSizeWeights(category: ResourceCategory)
		local weights = SIZE_WEIGHTS[category]
		if weights == nil then
			error(`[OreSpawner] Missing size weights for {category}`, 2)
		end
		local orderedSizes: { string } = {}
		for index = 1, #NODE_SIZE_ORDER do
			local size: NodeSize = NODE_SIZE_ORDER[index]
			table.insert(orderedSizes, size)
		end
		local entries = buildWeightedEntries(weights :: any, orderedSizes, `GameConfig.MINING.SIZE_WEIGHTS.{category}`)
		sizeEntriesByCategory[category] = entries
	end
	cacheSizeWeights("Metal")
	cacheSizeWeights("Crystal")

	for poolName, weights in REGION_POOLS do
		buildWeightedEntries(weights, RESOURCE_ORDER, `GameConfig.MINING.REGION_POOLS.{poolName}`)
		for material in weights do
			if RESOURCES[material] == nil then
				error(`[OreSpawner] Region pool "{poolName}" references unknown resource "{material}"`, 2)
			end
		end
	end
	for regionType, definition in REGION_TYPES do
		requirePositiveInteger(definition.requiredLevel, `GameConfig.MINING.REGION_TYPES.{regionType}.requiredLevel`)
		requirePositiveInteger(definition.nodeCount, `GameConfig.MINING.REGION_TYPES.{regionType}.nodeCount`)
		if REGION_POOLS[definition.poolName] == nil then
			error(`[OreSpawner] Region type "{regionType}" references unknown pool "{definition.poolName}"`, 2)
		end
	end

	for sizeIndex = 1, #NODE_SIZE_ORDER do
		local size: NodeSize = NODE_SIZE_ORDER[sizeIndex]
		local reward = REWARDS[size]
		if reward == nil then
			error(`[OreSpawner] Missing reward definition for {size}`, 2)
		end
		requirePositiveInteger(reward.fragmentCount, `GameConfig.MINING.REWARDS.{size}.fragmentCount`)
		if size == "Large" then
			if reward.nextSize ~= "Medium" then
				error("[OreSpawner] Large reward must transition to Medium", 2)
			end
		elseif size == "Medium" then
			if reward.nextSize ~= "Small" then
				error("[OreSpawner] Medium reward must transition to Small", 2)
			end
		else
			if reward.nextSize ~= nil or reward.chunkCountByInitialSize == nil then
				error("[OreSpawner] Small reward must be final and define chunk counts", 2)
			end
			for initialSizeIndex = 1, #NODE_SIZE_ORDER do
				local initialSize: NodeSize = NODE_SIZE_ORDER[initialSizeIndex]
				requirePositiveInteger(
					reward.chunkCountByInitialSize[initialSize],
					`GameConfig.MINING.REWARDS.Small.chunkCountByInitialSize.{initialSize}`
				)
			end
		end
	end
end

local function resolveGameplayCollider(model: Model): (BasePart?, string?)
	local colliderName = MINING.ASSETS.GAMEPLAY_COLLIDER_NAME
	local matches: { Instance } = {}
	for _, child in model:GetChildren() do
		if child.Name == colliderName then
			table.insert(matches, child)
		end
	end
	if #matches ~= 1 or not matches[1]:IsA("BasePart") then
		return nil, `must contain exactly one direct BasePart named {colliderName}`
	end
	local collider = matches[1] :: BasePart
	local size = collider.Size
	if size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
		return nil, `{collider:GetFullName()} must have positive size`
	end
	return collider, nil
end

local function validateTemplate(template: Instance, expectedPath: string): (Model?, BasePart?, string?)
	if not template:IsA("Model") or not template.Archivable then
		return nil, nil, `{expectedPath} must be an Archivable Model`
	end
	local partCount = 0
	for _, descendant in template:GetDescendants() do
		if not descendant.Archivable then
			return nil, nil, `{descendant:GetFullName()} must be Archivable`
		elseif descendant:IsA("LuaSourceContainer") then
			return nil, nil, `{template:GetFullName()} cannot contain scripts`
		elseif descendant:IsA("BasePart") then
			partCount += 1
		end
	end
	if partCount == 0 then
		return nil, nil, `{template:GetFullName()} must contain at least one BasePart`
	end
	local collider, reason = resolveGameplayCollider(template)
	if collider == nil then
		return nil, nil, `{template:GetFullName()} {reason}`
	end
	return template, collider, nil
end

local function validateAndCacheTemplates()
	local errors: { string } = {}
	local rootName = MINING.ASSETS.ROOT_FOLDER_NAME
	local resourcesName = MINING.ASSETS.RESOURCES_FOLDER_NAME
	local assets = ServerStorage:FindFirstChild(rootName)
	local resourcesRoot = if assets then assets:FindFirstChild(resourcesName) else nil
	if assets == nil then
		table.insert(errors, `Missing ServerStorage.{rootName}`)
	elseif not assets:IsA("Folder") then
		table.insert(errors, `ServerStorage.{rootName} must be a Folder`)
	end
	if resourcesRoot == nil then
		table.insert(errors, `Missing ServerStorage.{rootName}.{resourcesName}`)
	elseif not resourcesRoot:IsA("Folder") then
		table.insert(errors, `ServerStorage.{rootName}.{resourcesName} must be a Folder`)
	end

	if resourcesRoot and resourcesRoot:IsA("Folder") then
		for _, material in RESOURCE_ORDER do
			local definition = RESOURCES[material]
			local categoryFolderName = MINING.ASSETS.CATEGORY_FOLDER_NAMES[definition.category]
			local categoryFolder = resourcesRoot:FindFirstChild(categoryFolderName)
			local materialRoot = if categoryFolder then categoryFolder:FindFirstChild(definition.authoredName) else nil
			local basePath = `ServerStorage.{rootName}.{resourcesName}.{categoryFolderName}.{definition.authoredName}`
			if categoryFolder == nil or not categoryFolder:IsA("Folder") then
				table.insert(errors, `{basePath} category Folder is missing`)
				continue
			elseif materialRoot == nil or not materialRoot:IsA("Model") then
				table.insert(errors, `{basePath} must be a Model`)
				continue
			end

			local cachedSizes: { [NodeSize]: TemplateMetadata } = {}
			for sizeIndex = 1, #NODE_SIZE_ORDER do
				local size: NodeSize = NODE_SIZE_ORDER[sizeIndex]
				local templateName = `{definition.authoredName}_Node_{size}`
				local expectedPath = `{basePath}.{templateName}`
				local instance = materialRoot:FindFirstChild(templateName)
				if instance == nil then
					table.insert(errors, `Missing {expectedPath}`)
					continue
				end
				local template, collider, reason = validateTemplate(instance, expectedPath)
				if template == nil or collider == nil then
					table.insert(errors, reason or `Invalid {expectedPath}`)
					continue
				end
				local halfSize = collider.Size / 2
				cachedSizes[size] = {
					template = template,
					size = collider.Size,
					footprintRadius = Vector2.new(halfSize.X, halfSize.Z).Magnitude,
					targetRadius = halfSize.Magnitude,
				}
			end
			nodeTemplates[material] = cachedSizes

			for _, form in PICKUP_FORM_ORDER do
				local templateName = `{definition.authoredName}_{form}`
				local expectedPath = `{basePath}.{templateName}`
				local instance = materialRoot:FindFirstChild(templateName)
				if instance == nil then
					table.insert(errors, `Missing {expectedPath}`)
					continue
				end
				local template, collider, reason = validateTemplate(instance, expectedPath)
				if template == nil or collider == nil then
					table.insert(errors, reason or `Invalid {expectedPath}`)
				end
			end
		end
	end

	if #errors > 0 then
		error(`[OreSpawner] Resource template validation failed:\n - {table.concat(errors, "\n - ")}`, 2)
	end
end

local function getTemplateMetadata(material: string, size: NodeSize): TemplateMetadata
	local bySize = nodeTemplates[material]
	local metadata = if bySize then bySize[size] else nil
	if metadata == nil then
		error(`[OreSpawner] Missing validated template metadata for {material} {size}`, 2)
	end
	return metadata
end

local function getLifecycleBounds(material: string, initialSize: NodeSize): (number, number)
	local maximumFootprintRadius = 0
	local maximumHeight = 0
	local startIndex = SIZE_INDEX[initialSize]
	for index = startIndex, #NODE_SIZE_ORDER do
		local metadata = getTemplateMetadata(material, NODE_SIZE_ORDER[index])
		maximumFootprintRadius = math.max(maximumFootprintRadius, metadata.footprintRadius)
		maximumHeight = math.max(maximumHeight, metadata.size.Y)
	end
	return maximumFootprintRadius, maximumHeight
end

local function getPoolMaximumFootprint(poolName: string): number
	local maximumFootprintRadius = 0
	local pool = REGION_POOLS[poolName]
	for material, weight in pool do
		if weight > 0 then
			local definition = RESOURCES[material]
			for sizeIndex = 1, #NODE_SIZE_ORDER do
				local size: NodeSize = NODE_SIZE_ORDER[sizeIndex]
				if SIZE_WEIGHTS[definition.category][size] > 0 then
					local footprintRadius = getLifecycleBounds(material, size)
					maximumFootprintRadius = math.max(maximumFootprintRadius, footprintRadius)
				end
			end
		end
	end
	return maximumFootprintRadius
end

local function buildRegionRecord(part: BasePart, seenRegionIds: { [string]: boolean }): RegionRecord
	local regionId = readStringAttribute(part, "RegionId")
	if seenRegionIds[regionId] then
		error(`[OreSpawner] Duplicate RegionId attribute "{regionId}" at {part:GetFullName()}`, 2)
	end
	seenRegionIds[regionId] = true

	local regionType = readStringAttribute(part, "OreRegionType")
	local definition = REGION_TYPES[regionType]
	if definition == nil then
		error(`[OreSpawner] {part:GetFullName()}.OreRegionType references unknown type "{regionType}"`, 2)
	end
	local requiredLevel = readIntegerAttribute(part, "RequiredGeneratorLevel")
	if requiredLevel ~= definition.requiredLevel then
		error(
			`[OreSpawner] {part:GetFullName()}.RequiredGeneratorLevel ({requiredLevel}) must match configured {regionType} level ({definition.requiredLevel})`,
			2
		)
	end

	local pool = REGION_POOLS[definition.poolName]
	local weightedResources, totalWeight =
		buildWeightedEntries(pool, RESOURCE_ORDER, `GameConfig.MINING.REGION_POOLS.{definition.poolName}`)
	local maximumFootprintRadius = getPoolMaximumFootprint(definition.poolName)
	if part.Size.X < maximumFootprintRadius * 2 or part.Size.Z < maximumFootprintRadius * 2 then
		error(
			`[OreSpawner] {part:GetFullName()} is too small for the largest configured {definition.poolName} resource node`,
			2
		)
	end

	return {
		part = part,
		id = regionId,
		regionType = regionType,
		requiredLevel = requiredLevel,
		nodeCount = definition.nodeCount,
		weightedResources = weightedResources,
		totalWeight = totalWeight,
		maximumFootprintRadius = maximumFootprintRadius,
		liveCount = 0,
		pendingRespawns = 0,
		placementRetryScheduled = false,
		eligible = false,
	}
end

local function getNodeRecord(target: Instance?): NodeRecord?
	local current = target
	while current and current ~= Workspace do
		if current:IsA("Model") then
			local record = nodesByModel[current]
			if record then
				return record
			end
		end
		current = current.Parent
	end
	return nil
end

local function hasMinimumSpacing(position: Vector3): boolean
	for _, record in nodesByModel do
		if (record.anchor.Position - position).Magnitude < MINING.NODE_MIN_SPACING then
			return false
		end
	end
	return true
end

local function createGroundAnchor(position: Vector3, normal: Vector3, yaw: number): CFrame
	local up = normal.Unit
	local forward = Vector3.zAxis - up * Vector3.zAxis:Dot(up)
	if forward.Magnitude <= DIRECTION_EPSILON then
		forward = Vector3.xAxis - up * Vector3.xAxis:Dot(up)
	end
	return CFrame.lookAt(position, position + forward.Unit, up) * CFrame.Angles(0, yaw, 0)
end

local function getPlacementQuerySize(size: Vector3): Vector3
	local shrink = MINING.NODE_PLACEMENT_OVERLAP_SHRINK_STUDS
	return Vector3.new(
		math.max(size.X - shrink, DIRECTION_EPSILON),
		math.max(size.Y - shrink, DIRECTION_EPSILON),
		math.max(size.Z - shrink, DIRECTION_EPSILON)
	)
end

local function isLifecyclePlacementClear(
	material: string,
	initialSize: NodeSize,
	anchor: CFrame,
	groundInstance: Instance
): boolean
	local nodeParams = assert(nodePlacementOverlapParams, "OreSpawner has not initialized node overlap parameters")
	local obstacleParams =
		assert(obstaclePlacementOverlapParams, "OreSpawner has not initialized obstacle overlap parameters")
	local regionsContainer = assert(oreRegionsFolder, "OreSpawner has not initialized its region container")
	local runtime = assert(runtimeFolder, "OreSpawner has not initialized Workspace.Runtime")
	obstacleParams.FilterDescendantsInstances = { regionsContainer, runtime, groundInstance }

	local startIndex = SIZE_INDEX[initialSize]
	for sizeIndex = startIndex, #NODE_SIZE_ORDER do
		local size: NodeSize = NODE_SIZE_ORDER[sizeIndex]
		local metadata = getTemplateMetadata(material, size)
		local colliderCFrame = anchor * CFrame.new(0, metadata.size.Y / 2, 0)
		local querySize = getPlacementQuerySize(metadata.size)
		if #Workspace:GetPartBoundsInBox(colliderCFrame, querySize, nodeParams) > 0 then
			return false
		end
		if #Workspace:GetPartBoundsInBox(colliderCFrame, querySize, obstacleParams) > 0 then
			return false
		end
	end
	return true
end

local function findNodePlacement(
	region: RegionRecord,
	material: string,
	initialSize: NodeSize,
	footprintRadius: number,
	maximumHeight: number
): NodePlacement?
	local raycastParams = assert(placementRaycastParams, "OreSpawner has not initialized raycast parameters")
	local part = region.part
	local halfWidth = part.Size.X / 2 - footprintRadius
	local halfDepth = part.Size.Z / 2 - footprintRadius
	if halfWidth < 0 or halfDepth < 0 then
		return nil
	end
	local partCFrame = part.CFrame
	local verticalHalfExtent = (
		math.abs(partCFrame.RightVector.Y) * part.Size.X
		+ math.abs(partCFrame.UpVector.Y) * part.Size.Y
		+ math.abs(partCFrame.LookVector.Y) * part.Size.Z
	) / 2
	local rayHalfLength = verticalHalfExtent + maximumHeight + footprintRadius

	for _ = 1, MINING.NODE_PLACEMENT_ATTEMPTS do
		local localSample =
			Vector3.new(random:NextNumber(-halfWidth, halfWidth), 0, random:NextNumber(-halfDepth, halfDepth))
		local samplePosition = partCFrame:PointToWorldSpace(localSample)
		local result = Workspace:Raycast(
			samplePosition + Vector3.yAxis * rayHalfLength,
			-Vector3.yAxis * (rayHalfLength * 2),
			raycastParams
		)
		if result and result.Normal:Dot(Vector3.yAxis) > 0 and hasMinimumSpacing(result.Position) then
			local anchor = createGroundAnchor(result.Position, result.Normal, random:NextNumber(-math.pi, math.pi))
			if not isLifecyclePlacementClear(material, initialSize, anchor, result.Instance) then
				continue
			end
			return {
				anchor = anchor,
			}
		end
	end
	return nil
end

local function alignModelToAnchor(model: Model, collider: BasePart, anchor: CFrame)
	local desiredColliderCFrame = anchor * CFrame.new(0, collider.Size.Y / 2, 0)
	local transform = desiredColliderCFrame * collider.CFrame:Inverse()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CFrame = transform * descendant.CFrame
			descendant.Anchored = true
			descendant.CanTouch = false
			if descendant == collider then
				descendant.CanCollide = true
				descendant.CanQuery = true
				descendant.Transparency = 1
			else
				descendant.CanCollide = false
				descendant.CanQuery = false
			end
		end
	end
	model.PrimaryPart = collider
end

local function createRuntimeNodeModel(material: string, size: NodeSize, anchor: CFrame): (Model, BasePart, number)
	local metadata = getTemplateMetadata(material, size)
	local clone = metadata.template:Clone()
	local collider, reason = resolveGameplayCollider(clone)
	if collider == nil then
		clone:Destroy()
		error(`[OreSpawner] Validated {material} {size} clone {reason}`, 2)
	end
	clone.Name = "OreNode"
	alignModelToAnchor(clone, collider, anchor)
	return clone, collider, metadata.targetRadius
end

local function setNodeAttributes(record: NodeRecord)
	local model = record.model
	model:SetAttribute("NodeId", record.nodeId)
	model:SetAttribute("OreType", record.material)
	model:SetAttribute("ResourceCategory", record.resourceDefinition.category)
	model:SetAttribute("Stage", record.currentSize)
	model:SetAttribute("OriginalSize", record.originalSize)
	model:SetAttribute("Health", record.health)
	model:SetAttribute("MaxHealth", MINING.STAGE_HEALTH)
	model:SetAttribute("RegionId", record.region.id)
	model:SetAttribute("TargetRadius", record.targetRadius)
end

local function createNode(
	region: RegionRecord,
	material: string,
	initialSize: NodeSize,
	placement: NodePlacement
): NodeRecord
	local folder = assert(oreNodesFolder, "OreSpawner has not initialized Workspace.Runtime.OreNodes")
	local definition = RESOURCES[material]
	local model, collider, targetRadius = createRuntimeNodeModel(material, initialSize, placement.anchor)
	local record: NodeRecord = {
		model = model,
		collider = collider,
		region = region,
		material = material,
		resourceDefinition = definition,
		originalSize = initialSize,
		currentSize = initialSize,
		health = MINING.STAGE_HEALTH,
		anchor = placement.anchor,
		nodeId = HttpService:GenerateGUID(false),
		targetRadius = targetRadius,
	}
	setNodeAttributes(record)
	nodesByModel[model] = record
	region.liveCount += 1
	CollectionService:AddTag(model, ORE_NODE_TAG)
	CollectionService:AddTag(model, MINEABLE_ORE_TAG)
	model.Parent = folder
	return record
end

local function chooseStartingSize(category: ResourceCategory): NodeSize
	local entries = sizeEntriesByCategory[category]
	local selected: NodeSize? = asNodeSize(chooseWeighted(entries, WEIGHT_TOTAL)) :: any
	if selected == nil then
		error(`[OreSpawner] Selected an invalid {category} node size`, 2)
	end
	return selected
end

local function spawnNode(region: RegionRecord): boolean
	local material = chooseWeighted(region.weightedResources, region.totalWeight)
	local definition = RESOURCES[material]
	local initialSize: NodeSize = chooseStartingSize(definition.category) :: any
	local footprintRadius, maximumHeight = getLifecycleBounds(material, initialSize)
	local placement = findNodePlacement(region, material, initialSize, footprintRadius, maximumHeight)
	if placement == nil then
		warn(
			`[OreSpawner] Could not place a {material} {initialSize} node in region "{region.id}" after {MINING.NODE_PLACEMENT_ATTEMPTS} attempts`
		)
		return false
	end
	createNode(region, material, initialSize, placement)
	return true
end

local spawnAvailableNodes: (RegionRecord) -> ()

local function schedulePlacementRetry(region: RegionRecord)
	if region.placementRetryScheduled then
		return
	end
	region.placementRetryScheduled = true
	task.delay(MINING.NODE_PLACEMENT_RETRY_SECONDS, function()
		region.placementRetryScheduled = false
		if initialized and region.eligible then
			spawnAvailableNodes(region)
		end
	end)
end

spawnAvailableNodes = function(region: RegionRecord)
	local availableSlots = region.nodeCount - region.liveCount - region.pendingRespawns
	for _ = 1, math.max(availableSlots, 0) do
		if not spawnNode(region) then
			schedulePlacementRetry(region)
			break
		end
	end
end

local function refreshRegionEligibility()
	for _, region in regions do
		local wasEligible = region.eligible
		region.eligible = currentGeneratorLevel >= region.requiredLevel
		if region.eligible then
			if not wasEligible then
				print(
					`[OreSpawner] Activating region "{region.id}" ({region.regionType}) at generator level {currentGeneratorLevel}`
				)
			end
			spawnAvailableNodes(region)
		end
	end
end

local function scheduleRespawn(region: RegionRecord)
	region.pendingRespawns += 1
	task.delay(MINING.NODE_RESPAWN_SECONDS, function()
		region.pendingRespawns -= 1
		if initialized and currentGeneratorLevel >= region.requiredLevel and region.liveCount < region.nodeCount then
			if not spawnNode(region) then
				schedulePlacementRetry(region)
			end
		end
	end)
end

local function getRewardCounts(record: NodeRecord): (number, number)
	local definition = REWARDS[record.currentSize]
	local fragmentCount = definition.fragmentCount
	local chunkCount = 0
	if record.currentSize == "Small" then
		local counts = definition.chunkCountByInitialSize
		chunkCount = if counts then counts[record.originalSize] else 0
	end
	return fragmentCount, chunkCount
end

local function buildRewards(record: NodeRecord): { RewardEntry }
	local fragmentCount, chunkCount = getRewardCounts(record)
	local rewards: { RewardEntry } = {
		{
			itemType = record.resourceDefinition.pickupItemTypes.Fragment,
			count = fragmentCount,
		},
	}
	if chunkCount > 0 then
		table.insert(rewards, {
			itemType = record.resourceDefinition.pickupItemTypes.Chunk,
			count = chunkCount,
		})
	end
	return rewards
end

local function replaceNodeStage(record: NodeRecord, nextSize: NodeSize): Model
	local folder = assert(oreNodesFolder, "OreSpawner has not initialized Workspace.Runtime.OreNodes")
	local oldModel = record.model
	local newModel, newCollider, targetRadius = createRuntimeNodeModel(record.material, nextSize, record.anchor)
	record.model = newModel
	record.collider = newCollider
	record.currentSize = nextSize
	record.health = MINING.STAGE_HEALTH
	record.targetRadius = targetRadius
	setNodeAttributes(record)
	CollectionService:AddTag(newModel, ORE_NODE_TAG)
	CollectionService:AddTag(newModel, MINEABLE_ORE_TAG)
	newModel.Parent = folder

	nodesByModel[oldModel] = nil
	nodesByModel[newModel] = record
	CollectionService:RemoveTag(oldModel, ORE_NODE_TAG)
	CollectionService:RemoveTag(oldModel, MINEABLE_ORE_TAG)
	oldModel:Destroy()
	return newModel
end

function OreSpawner.IsNodeTarget(target: Instance): boolean
	return getNodeRecord(target) ~= nil
end

function OreSpawner.GetTargetRadius(target: Instance?): number?
	local record = getNodeRecord(target)
	return if record then record.targetRadius else nil
end

function OreSpawner.GetTargetPosition(target: Instance?): Vector3?
	local record = getNodeRecord(target)
	return if record then record.collider.Position else nil
end

function OreSpawner.GetRequiredRewardCapacity(target: Instance?, damage: number): number?
	if not isFiniteNumber(damage) or damage <= 0 then
		return nil
	end
	local record = getNodeRecord(target)
	if record == nil then
		return nil
	end
	if damage < record.health then
		return 0
	end
	local fragmentCount, chunkCount = getRewardCounts(record)
	return fragmentCount + chunkCount
end

function OreSpawner.TryDamage(target: Instance?, damage: number, _impactPosition: Vector3?): DamageResult
	if not isFiniteNumber(damage) or damage <= 0 then
		return {
			applied = false,
			destroyed = false,
		}
	end
	local record = getNodeRecord(target)
	if record == nil then
		return {
			applied = false,
			destroyed = false,
		}
	end

	local hitSize: NodeSize = record.currentSize
	local nextHealth = math.max(0, record.health - damage)
	if nextHealth > 0 then
		record.health = nextHealth
		record.model:SetAttribute("Health", nextHealth)
		return {
			applied = true,
			destroyed = false,
			currentSize = record.currentSize,
			hitSize = hitSize,
			stageBroken = false,
			healthRatio = nextHealth / MINING.STAGE_HEALTH,
			material = record.material,
			replacementTarget = record.model,
			rewards = {},
		}
	end

	local rewards = buildRewards(record)
	local dropPosition = record.collider.Position
	local rewardDefinition = REWARDS[record.currentSize]
	local nextSize: NodeSize? = asNodeSize(rewardDefinition.nextSize) :: any
	if nextSize ~= nil then
		local replacement = replaceNodeStage(record, nextSize)
		return {
			applied = true,
			destroyed = false,
			currentSize = nextSize,
			hitSize = hitSize,
			stageBroken = true,
			healthRatio = 1,
			material = record.material,
			replacementTarget = replacement,
			rewards = rewards,
			dropPosition = dropPosition,
		}
	end

	local oldModel = record.model
	record.health = 0
	oldModel:SetAttribute("Health", 0)
	oldModel:SetAttribute("Stage", "Depleted")
	nodesByModel[oldModel] = nil
	record.region.liveCount -= 1
	CollectionService:RemoveTag(oldModel, ORE_NODE_TAG)
	CollectionService:RemoveTag(oldModel, MINEABLE_ORE_TAG)
	oldModel:Destroy()
	scheduleRespawn(record.region)
	return {
		applied = true,
		destroyed = true,
		currentSize = nil,
		hitSize = hitSize,
		stageBroken = true,
		healthRatio = 0,
		material = record.material,
		replacementTarget = nil,
		rewards = rewards,
		dropPosition = dropPosition,
	}
end

function OreSpawner.Init()
	if initialized then
		error("[OreSpawner] Init may only be called once", 2)
	end
	validateConfig()
	validateAndCacheTemplates()

	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[OreSpawner] Missing required Workspace.GameMap", 2)
	end
	local oreRegionsContainer = gameMap:FindFirstChild("OreRegions")
	if oreRegionsContainer == nil then
		error("[OreSpawner] Missing required Workspace.GameMap.OreRegions", 2)
	end
	local generatorMarker = gameMap:FindFirstChild("GeneratorMarker")
	if generatorMarker == nil then
		error("[OreSpawner] Missing required Workspace.GameMap.GeneratorMarker", 2)
	end
	local generatorLevel, generatorLevelReason = parseNonnegativeInteger(generatorMarker:GetAttribute("Level"))
	if generatorLevel == nil then
		error(`[OreSpawner] Workspace.GameMap.GeneratorMarker.Level {generatorLevelReason}`, 2)
	end

	local seenRegionIds: { [string]: boolean } = {}
	for _, descendant in oreRegionsContainer:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(regions, buildRegionRecord(descendant, seenRegionIds))
		end
	end
	if #regions == 0 then
		error("[OreSpawner] Workspace.GameMap.OreRegions must contain at least one BasePart", 2)
	end
	table.sort(regions, function(a, b)
		return a.id < b.id
	end)

	local runtime = getOrCreateFolder(Workspace, "Runtime")
	local nodesFolder = getOrCreateFolder(runtime, "OreNodes")
	local staleNodeCount = #nodesFolder:GetChildren()
	if staleNodeCount > 0 then
		warn(`[OreSpawner] Removing {staleNodeCount} stale children from Workspace.Runtime.OreNodes`)
		nodesFolder:ClearAllChildren()
	end

	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { oreRegionsContainer, runtime }
	raycastParams.IgnoreWater = false
	oreNodesFolder = nodesFolder
	placementRaycastParams = raycastParams

	local nodeOverlapParams = OverlapParams.new()
	nodeOverlapParams.FilterType = Enum.RaycastFilterType.Include
	nodeOverlapParams.FilterDescendantsInstances = { nodesFolder }
	nodeOverlapParams.MaxParts = 1
	local obstacleOverlapParams = OverlapParams.new()
	obstacleOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
	obstacleOverlapParams.MaxParts = 1
	runtimeFolder = runtime
	oreRegionsFolder = oreRegionsContainer
	nodePlacementOverlapParams = nodeOverlapParams
	obstaclePlacementOverlapParams = obstacleOverlapParams
	currentGeneratorLevel = generatorLevel
	initialized = true

	generatorMarker:GetAttributeChangedSignal("Level"):Connect(function()
		local nextLevel, reason = parseNonnegativeInteger(generatorMarker:GetAttribute("Level"))
		if nextLevel == nil then
			warn(`[OreSpawner] Ignoring invalid Workspace.GameMap.GeneratorMarker.Level: {reason}`)
			return
		end
		currentGeneratorLevel = nextLevel
		refreshRegionEligibility()
	end)

	refreshRegionEligibility()
end

return OreSpawner
