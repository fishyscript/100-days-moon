--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local OrganicOreGeometry = require(ReplicatedStorage.Shared.Modules.OrganicOreGeometry)
local OrganicOrePlacement = require(ReplicatedStorage.Shared.Modules.OrganicOrePlacement)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)

type ResourceEntry = Types.ResourceEntry

export type ResourceCategory = "Metal" | "Crystal"
export type NodeSize = "Large" | "Medium" | "Small"

export type RewardEntry = {
	itemType: string,
	count: number,
}

export type DamageResult = {
	applied: boolean,
	destroyed: boolean,
	nodeId: string?,
	currentSize: NodeSize?,
	hitSize: NodeSize?,
	stageBroken: boolean?,
	healthRatio: number?,
	material: string?,
	replacementTarget: Model?,
	rewards: { RewardEntry }?,
	dropPosition: Vector3?,
}

-- A circle a transient node must stay out of (GetDepositKeepouts).
export type DepositKeepout = {
	position: Vector3,
	radius: number,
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
	minimumLiveMaterials: { [string]: number }?,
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
	spacingPosition: Vector3?,
	stageAnchors: { [NodeSize]: CFrame }?,
	groundingFallbacks: { [NodeSize]: string }?,
}

type RegionRecord = {
	part: BasePart?,
	id: string,
	regionType: string,
	requiredLevel: number,
	nodeCount: number,
	minimumLiveMaterials: { [string]: number },
	liveMaterialCounts: { [string]: number },
	weightedResources: { WeightedEntry },
	totalWeight: number,
	maximumFootprintRadius: number,
	liveCount: number,
	exhaustedCount: number,
	pendingRespawns: number,
	placementRetryScheduled: boolean,
	published: boolean,
	eligible: boolean,
	-- Transient: one node outside the seeded manifest (meteor showers), never respawned.
	placementMode: "LegacyRegion" | "Deposit" | "Transient",
	fixedMaterial: string?,
	fixedSize: NodeSize?,
	fixedX: number?,
	fixedY: number?,
	fixedZ: number?,
	fixedNormal: Vector3?,
	fixedYawRadians: number?,
	-- Site: a rock at a POI's socket (RegisterSiteDeposits), outside the seeded manifest.
	depositPlacementMode: "Surface" | "Chamber" | "Site"?,
	caveId: string?,
	-- The POI instance a Site deposit belongs to. Its rocks keep NODE_MIN_SPACING from every other
	-- rock but not from each other (the overlap check still keeps them apart).
	siteId: string?,
	depositClass: string?,
	yieldMultiplier: number,
	formationId: string?,
	habitat: string?,
	sectorId: string?,
	guaranteed: boolean,
	openingCoal: boolean?,
	-- A CollectionService tag added to every stage model (transient nodes).
	extraTag: string?,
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
	spacingPosition: Vector3,
	stageAnchors: { [NodeSize]: CFrame }?,
	groundingFallbacks: { [NodeSize]: string }?,
	nodeId: string,
	targetRadius: number,
	rewardMultiplier: number,
	-- Marks other systems put on the rock (SetNodeFlag): attributes and tags re-applied to every
	-- stage's model. The Burrower ambush uses one.
	flags: { [string]: any },
	flagTags: { [string]: boolean },
}

-- A rock as other systems see it (GetNodeInfo, GetNodesNear, OnNodeCreated).
export type NodeInfo = {
	nodeId: string,
	model: Model,
	position: Vector3,
	targetRadius: number,
	material: string,
	originalSize: NodeSize,
	currentSize: NodeSize,
	-- Still at its starting stage and full health.
	unmined: boolean,
	requiredLevel: number,
	placementMode: string,
	transient: boolean,
	openingCoal: boolean,
	-- Its band is shown and it can be mined.
	eligible: boolean,
	-- The POI instance of a site deposit (RegisterSiteDeposits); nil for every other rock.
	siteId: string?,
}

-- One rock at a POI's socket (RegisterSiteDeposits): it stands on the floor under `position`,
-- turned `yawRadians`, and opens with the other deposits of `requiredLevel`.
export type SiteDeposit = {
	id: string,
	resourceType: string,
	depositClass: string,
	position: Vector3,
	yawRadians: number,
	requiredLevel: number,
}

local MINING = GameConfig.MINING
local RESOURCES: { [string]: ResourceDefinition } = MINING.RESOURCES :: any
local REGION_POOLS: { [string]: { [string]: number } } = MINING.REGION_POOLS :: any
local REGION_TYPES: { [string]: RegionTypeDefinition } = MINING.REGION_TYPES :: any
local SIZE_WEIGHTS: { [ResourceCategory]: { [NodeSize]: number } } = MINING.SIZE_WEIGHTS :: any
local REWARDS: { [NodeSize]: RewardDefinition } = MINING.REWARDS :: any

local ORE_NODE_TAG = "OreNode"
local MINEABLE_ORE_TAG = "MineableOre"
local ORE_REVEAL = GameConfig.ORE_REVEAL
local WEIGHT_TOTAL = 100
local WEIGHT_EPSILON = 1e-6
local DIRECTION_EPSILON = 1e-4

local RESOURCE_ORDER = MINING.RESOURCE_ORDER :: { string }
local CONFIG_NODE_SIZE_ORDER: { string } = MINING.NODE_SIZE_ORDER :: any
local NODE_SIZE_ORDER: { NodeSize } = { "Large", "Medium", "Small" }
local PICKUP_FORM_ORDER = MINING.PICKUP_FORM_ORDER :: { string }
local FUEL_BASE_VALUES: { [string]: number } = MINING.FUEL_BASE_VALUES :: any
local FIRST_ACTIVE_GENERATOR_LEVEL = GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
local SIZE_INDEX: { [NodeSize]: number } = {
	Large = 1,
	Medium = 2,
	Small = 3,
}
local DEPOSIT_SIZE_BY_CLASS: { [string]: NodeSize } = {
	Small = "Small",
	Standard = "Medium",
	Rich = "Large",
}

local OreSpawner = {
	Priority = 60,
}

local random = Random.new()
local regions: { RegionRecord } = {}
-- Reveal levels whose deposits have been published (a site deposit registered later spawns at once).
local publishedLevels: { [number]: boolean } = {}
local nodesByModel: { [Model]: NodeRecord } = {}
local nodeTemplates: { [string]: { [NodeSize]: TemplateMetadata } } = {}
local sizeEntriesByCategory: { [ResourceCategory]: { WeightedEntry } } = {}
local currentGeneratorLevel = 0
local initialized = false
local runtimeFolder: Folder? = nil
local oreNodesFolder: Folder? = nil
local oreRegionsFolder: Instance? = nil
local placementRaycastParams: RaycastParams? = nil
-- placementRaycastParams plus Terrain, for site rocks (below).
local sitePlacementRaycastParams: RaycastParams? = nil
local nodePlacementOverlapParams: OverlapParams? = nil
local obstaclePlacementOverlapParams: OverlapParams? = nil
-- Transient nodes by NodeId (meteor showers). Not in `regions`, so they are never published,
-- re-checked for eligibility, respawned or counted as exhausted.
local transientNodes: { [string]: NodeRecord } = {}
local transientSerial = 0
-- Every live node by NodeId (stage swaps keep the record).
local nodesById: { [string]: NodeRecord } = {}
local nodeCreatedCallbacks: { (NodeInfo) -> () } = {}

local function getContentAccessLevel(): number
	-- Level 0 is an onboarding power state, not a locked exploration tier.
	return math.max(currentGeneratorLevel, FIRST_ACTIVE_GENERATOR_LEVEL)
end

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

function OreSpawner.ApplyRevealTag(model: Model)
	local material = model:GetAttribute("OreType")
	local nodeId = model:GetAttribute("NodeId")
	local ready = ORE_REVEAL.ENABLED == true
		and model:GetAttribute(ORE_REVEAL.TEMPLATE_ATTRIBUTE) == true
		and type(material) == "string"
		and RESOURCES[material] ~= nil
		and type(nodeId) == "string"
		and nodeId ~= ""
		and asNodeSize(model:GetAttribute("Stage")) ~= nil
	if ready then
		CollectionService:AddTag(model, ORE_REVEAL.TAG)
	else
		CollectionService:RemoveTag(model, ORE_REVEAL.TAG)
	end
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
	if type(MINING.NODE_RESPAWN_ENABLED) ~= "boolean" then
		error("[OreSpawner] GameConfig.MINING.NODE_RESPAWN_ENABLED must be a boolean", 2)
	end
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
		local minimumLiveMaterials = definition.minimumLiveMaterials
		if minimumLiveMaterials ~= nil then
			if type(minimumLiveMaterials) ~= "table" then
				error(
					`[OreSpawner] GameConfig.MINING.REGION_TYPES.{regionType}.minimumLiveMaterials must be a table`,
					2
				)
			end
			local minimumNodeCount = 0
			for material, minimumCount in minimumLiveMaterials do
				requirePositiveInteger(
					minimumCount,
					`GameConfig.MINING.REGION_TYPES.{regionType}.minimumLiveMaterials.{tostring(material)}`
				)
				if type(material) ~= "string" or (REGION_POOLS[definition.poolName][material] or 0) <= 0 then
					error(
						`[OreSpawner] Region type "{regionType}" guarantees material "{tostring(material)}" outside its pool`,
						2
					)
				end
				minimumNodeCount += minimumCount
			end
			if minimumNodeCount > definition.nodeCount then
				error(
					`[OreSpawner] Region type "{regionType}" guarantees {minimumNodeCount} nodes but only has {definition.nodeCount} slots`,
					2
				)
			end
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
				local geometry = OrganicOreGeometry.Get(material, size)
				if geometry then
					if
						template:GetAttribute("LunarArtRevision") ~= OrganicOreGeometry.Revision
						or template:GetAttribute("SourceBundleSha256") ~= OrganicOreGeometry.SourceBundleSha256
						or (collider.Size - geometry.colliderSize).Magnitude > DIRECTION_EPSILON
					then
						table.insert(errors, `{expectedPath} does not match its organic grounding geometry`)
						continue
					end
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
		minimumLiveMaterials = table.clone(definition.minimumLiveMaterials or {}),
		liveMaterialCounts = {},
		weightedResources = weightedResources,
		totalWeight = totalWeight,
		maximumFootprintRadius = maximumFootprintRadius,
		liveCount = 0,
		exhaustedCount = 0,
		pendingRespawns = 0,
		placementRetryScheduled = false,
		published = false,
		eligible = false,
		placementMode = "LegacyRegion",
		fixedMaterial = nil,
		fixedSize = nil,
		fixedX = nil,
		fixedY = nil,
		fixedZ = nil,
		fixedNormal = nil,
		fixedYawRadians = nil,
		depositPlacementMode = nil,
		caveId = nil,
		depositClass = nil,
		yieldMultiplier = 1,
		formationId = nil,
		habitat = nil,
		sectorId = nil,
		guaranteed = false,
	}
end

local function buildDepositRecord(entry: ResourceEntry, seenRegionIds: { [string]: boolean }): RegionRecord
	if seenRegionIds[entry.id] then
		error(`[OreSpawner] Duplicate manifest resource ID "{entry.id}"`, 2)
	end
	seenRegionIds[entry.id] = true
	local definition = RESOURCES[entry.resourceType]
	if definition == nil then
		error(`[OreSpawner] Manifest resource {entry.id} references unknown material {entry.resourceType}`, 2)
	end
	local initialSize: NodeSize? = asNodeSize(DEPOSIT_SIZE_BY_CLASS[entry.depositClass])
	if initialSize == nil then
		error(`[OreSpawner] Manifest resource {entry.id} uses unknown deposit class {entry.depositClass}`, 2)
	end
	if not isFiniteNumber(entry.yieldMultiplier) or entry.yieldMultiplier < 1 or entry.yieldMultiplier % 1 ~= 0 then
		error(`[OreSpawner] Manifest resource {entry.id} yield multiplier must be a positive integer`, 2)
	end
	local maximumFootprintRadius = getLifecycleBounds(entry.resourceType, initialSize)
	return {
		part = nil,
		id = entry.id,
		regionType = "FormationDeposit",
		requiredLevel = entry.revealLevel,
		nodeCount = 1,
		minimumLiveMaterials = { [entry.resourceType] = 1 },
		liveMaterialCounts = {},
		weightedResources = { { name = entry.resourceType, weight = WEIGHT_TOTAL } },
		totalWeight = WEIGHT_TOTAL,
		maximumFootprintRadius = maximumFootprintRadius,
		liveCount = 0,
		exhaustedCount = 0,
		pendingRespawns = 0,
		placementRetryScheduled = false,
		published = false,
		eligible = false,
		placementMode = "Deposit",
		fixedMaterial = entry.resourceType,
		fixedSize = initialSize,
		fixedX = entry.x,
		fixedY = entry.y,
		fixedZ = entry.z,
		fixedNormal = entry.normal,
		fixedYawRadians = entry.yawRadians,
		depositPlacementMode = entry.placementMode,
		caveId = entry.caveId,
		depositClass = entry.depositClass,
		yieldMultiplier = entry.yieldMultiplier,
		formationId = entry.formationId,
		habitat = entry.habitat,
		sectorId = entry.sectorId,
		guaranteed = entry.guaranteed,
		openingCoal = entry.openingCoal,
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

-- `siteId`: a site deposit's own POI, whose other rocks don't count (they sit closer together).
local function hasMinimumSpacing(position: Vector3, siteId: string?): boolean
	for _, record in nodesByModel do
		if siteId ~= nil and record.region.siteId == siteId then
			continue
		end
		if (record.spacingPosition - position).Magnitude < MINING.NODE_MIN_SPACING then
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
	groundInstance: Instance,
	stageAnchors: { [NodeSize]: CFrame }?,
	extraExclusions: { Instance }?
): boolean
	local nodeParams = assert(nodePlacementOverlapParams, "OreSpawner has not initialized node overlap parameters")
	local obstacleParams =
		assert(obstaclePlacementOverlapParams, "OreSpawner has not initialized obstacle overlap parameters")
	local regionsContainer = assert(oreRegionsFolder, "OreSpawner has not initialized its region container")
	local runtime = assert(runtimeFolder, "OreSpawner has not initialized Workspace.Runtime")
	local exclusions: { Instance } = { regionsContainer, runtime, groundInstance }
	-- Box checks never saw Terrain; the flat ground plates and cave shells are skipped the same way.
	GroundQuery.AppendGroundExclusion(exclusions)
	if extraExclusions then
		table.move(extraExclusions, 1, #extraExclusions, #exclusions + 1, exclusions)
	end
	obstacleParams.FilterDescendantsInstances = exclusions

	local startIndex = SIZE_INDEX[initialSize]
	for sizeIndex = startIndex, #NODE_SIZE_ORDER do
		local size: NodeSize = NODE_SIZE_ORDER[sizeIndex]
		local metadata = getTemplateMetadata(material, size)
		local stageAnchor = if stageAnchors then assert(stageAnchors[size]) else anchor
		local colliderCFrame = stageAnchor * CFrame.new(0, metadata.size.Y / 2, 0)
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

local function fitSurfacePlacement(
	material: string,
	initialSize: NodeSize,
	result: RaycastResult,
	yaw: number
): (NodePlacement?, string?)
	if OrganicOreGeometry.Get(material, initialSize) == nil then
		return { anchor = createGroundAnchor(result.Position, result.Normal, yaw) }, nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	-- A rock on the flat ground can straddle two plates, so its fit samples every ground part.
	params.FilterDescendantsInstances = if GroundQuery.IsGround(result.Instance)
		then GroundQuery.GroundInstances()
		else { result.Instance }
	local terrainConfig = GameConfig.MAP_GENERATION.TERRAIN
	local function sampleGround(x: number, z: number): (number?, Vector3?)
		local hit = Workspace:Raycast(
			Vector3.new(x, terrainConfig.TOP_Y, z),
			-Vector3.yAxis * (terrainConfig.TOP_Y - terrainConfig.BOTTOM_Y),
			params
		)
		return if hit then hit.Position.Y else nil, if hit then hit.Normal else nil
	end
	-- Fit all remaining stages once. Stage changes reuse these anchors, preserving
	-- deposit X/Z and yaw while keeping smaller rocks seated on the same footprint.
	local fit = OrganicOrePlacement.FitLifecycleBestEffort(
		sampleGround,
		CFrame.new(result.Position) * CFrame.Angles(0, yaw, 0),
		material,
		initialSize,
		MINING.ORGANIC_GROUNDING,
		createGroundAnchor(result.Position, result.Normal, yaw)
	)
	if not fit.supported then
		return nil, `{fit.stage}: {fit.reason}`
	end
	return {
		anchor = assert(fit.anchors[initialSize]),
		spacingPosition = result.Position,
		stageAnchors = fit.anchors,
		groundingFallbacks = fit.fallbackReasons,
	},
		nil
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
	if part == nil then
		error(`[OreSpawner] Legacy region {region.id} is missing its authored volume`, 2)
	end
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
			local placement = fitSurfacePlacement(material, initialSize, result, random:NextNumber(-math.pi, math.pi))
			if placement == nil then
				continue
			end
			if
				not isLifecyclePlacementClear(
					material,
					initialSize,
					placement.anchor,
					result.Instance,
					placement.stageAnchors
				)
			then
				continue
			end
			return placement
		end
	end
	return nil
end

local function findSurfaceDepositPlacement(
	region: RegionRecord,
	material: string,
	initialSize: NodeSize
): NodePlacement?
	local x = region.fixedX
	local z = region.fixedZ
	local yawRadians = region.fixedYawRadians
	if x == nil or z == nil or yawRadians == nil then
		error(`[OreSpawner] Deposit {region.id} is missing its deterministic anchor`, 2)
	end
	local surfaceHeight = MapGenerationSystem.GetSurfaceHeight(x, z)
	if surfaceHeight == nil then
		return nil
	end
	local raycastParams = assert(placementRaycastParams, "OreSpawner has not initialized raycast parameters")
	local terrainConfig = GameConfig.MAP_GENERATION.TERRAIN
	local result = Workspace:Raycast(
		Vector3.new(x, terrainConfig.TOP_Y, z),
		-Vector3.yAxis * (terrainConfig.TOP_Y - terrainConfig.BOTTOM_Y),
		raycastParams
	)
	if result == nil or result.Normal:Dot(Vector3.yAxis) <= 0 or not hasMinimumSpacing(result.Position) then
		return nil
	end
	local placement, reason = fitSurfacePlacement(material, initialSize, result, yawRadians)
	if placement == nil then
		warn(`[OreSpawner] Ground fit rejected deposit {region.id}: {reason}`)
		return nil
	end
	if
		not isLifecyclePlacementClear(material, initialSize, placement.anchor, result.Instance, placement.stageAnchors)
	then
		return nil
	end
	return placement
end

-- A chamber deposit on its cave socket's surface, or a site deposit on the floor under its POI
-- socket (normal +Y): the same snap ray along the normal, spacing and clearance checks.
local function findChamberDepositPlacement(
	region: RegionRecord,
	material: string,
	initialSize: NodeSize
): NodePlacement?
	local x = region.fixedX
	local y = region.fixedY
	local z = region.fixedZ
	local normal = region.fixedNormal
	local yawRadians = region.fixedYawRadians
	local anchored = if region.depositPlacementMode == "Site" then region.siteId ~= nil else region.caveId ~= nil
	if x == nil or y == nil or z == nil or normal == nil or yawRadians == nil or not anchored then
		error(`[OreSpawner] Chamber deposit {region.id} is missing its deterministic 3D anchor`, 2)
	end
	local snapDistance = GameConfig.MAP_GENERATION.SUBSURFACE.CONTENT.RESOURCE_SNAP_DISTANCE_STUDS
	local expectedPosition = Vector3.new(x, y, z)
	local isSite = region.depositPlacementMode == "Site"
	-- A site rock snaps to the POI's floor collider. Terrain can poke a hair above that floor
	-- (Studio, seed 350273735: 0.01-0.08 studs at three of the Lava Tube's six sockets); a ray that
	-- landed on it took its bumpy normal, and the tilted rock then failed the clearance check on
	-- every retry.
	local raycastParams = assert(
		if isSite then sitePlacementRaycastParams else placementRaycastParams,
		"OreSpawner has not initialized placement raycast parameters"
	)
	if isSite then
		-- The ground plates are built during map generation; skip them like Terrain.
		raycastParams.FilterDescendantsInstances = GroundQuery.AppendGroundInstances({
			(assert(oreRegionsFolder, "OreSpawner has not initialized its region container")),
			(assert(runtimeFolder, "OreSpawner has not initialized Workspace.Runtime")),
		})
	end
	local result =
		Workspace:Raycast(expectedPosition + normal * snapDistance, -normal * (snapDistance * 2), raycastParams)
	if
		result == nil
		or result.Normal:Dot(normal) < GameConfig.MAP_GENERATION.SUBSURFACE.CONTENT.RESOURCE_NORMAL_DOT_TOLERANCE
		or (result.Position - expectedPosition).Magnitude > snapDistance
		or not hasMinimumSpacing(result.Position, region.siteId)
	then
		return nil
	end
	local anchor = createGroundAnchor(result.Position, result.Normal, yawRadians)
	-- A site rock stands on the POI's floor collider, which sits above the ground: the ground under
	-- the floor isn't in its way (and a box query can report Terrain the floor hides).
	local extraExclusions: { Instance }? = if isSite then GroundQuery.GroundInstances() else nil
	if not isLifecyclePlacementClear(material, initialSize, anchor, result.Instance, nil, extraExclusions) then
		return nil
	end
	return { anchor = anchor }
end

local function findDepositPlacement(region: RegionRecord, material: string, initialSize: NodeSize): NodePlacement?
	if region.depositPlacementMode == "Chamber" or region.depositPlacementMode == "Site" then
		return findChamberDepositPlacement(region, material, initialSize)
	elseif region.depositPlacementMode ~= "Surface" then
		error(
			`[OreSpawner] Deposit {region.id} has unsupported placement mode {tostring(region.depositPlacementMode)}`,
			2
		)
	end
	return findSurfaceDepositPlacement(region, material, initialSize)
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

local function getRemainingMaterialYield(record: NodeRecord): number
	local yieldByForm = GameConfig.CRAFTING.GRINDER.YIELD_BY_FORM
	local remaining = 0
	local size: NodeSize? = record.currentSize
	while size ~= nil do
		local reward = REWARDS[size]
		remaining += reward.fragmentCount * yieldByForm.Fragment
		if size == "Small" and reward.chunkCountByInitialSize ~= nil then
			remaining += reward.chunkCountByInitialSize[record.originalSize] * yieldByForm.Chunk
		end
		size = reward.nextSize
	end
	return remaining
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
	model:SetAttribute("RequiredGeneratorLevel", record.region.requiredLevel)
	model:SetAttribute("WorldBandReady", record.region.eligible)
	model:SetAttribute("TargetRadius", record.targetRadius)
	model:SetAttribute(MINING.GUIDANCE_POSITION_ATTRIBUTE_NAME, record.collider.Position)
	model:SetAttribute("DepositId", if record.region.placementMode == "Deposit" then record.region.id else nil)
	model:SetAttribute("DepositClass", record.region.depositClass)
	model:SetAttribute("YieldMultiplier", record.rewardMultiplier)
	model:SetAttribute("FormationId", record.region.formationId)
	model:SetAttribute("Habitat", record.region.habitat)
	model:SetAttribute("SectorId", record.region.sectorId)
	model:SetAttribute("GuaranteedDeposit", record.region.guaranteed)
	model:SetAttribute(GameConfig.BRACELET_ONBOARDING.REQUIRED_COAL_ATTRIBUTE_NAME, record.region.openingCoal == true)
	model:SetAttribute("RemainingMaterialYield", getRemainingMaterialYield(record))
	model:SetAttribute("DepositPlacementMode", record.region.depositPlacementMode)
	model:SetAttribute("CaveId", record.region.caveId)
	model:SetAttribute("SiteId", record.region.siteId)
	model:SetAttribute("TransientNode", if record.region.placementMode == "Transient" then true else nil)
	local fallbackReason = if record.groundingFallbacks then record.groundingFallbacks[record.currentSize] else nil
	model:SetAttribute(
		"OrganicGroundingMode",
		if record.stageAnchors then (if fallbackReason then "Center" else "Footprint") else nil
	)
	model:SetAttribute("OrganicGroundingFallbackReason", fallbackReason)
	for attributeName, value in record.flags do
		model:SetAttribute(attributeName, value)
	end
end

local function applyFlagTags(record: NodeRecord, model: Model)
	for tag in record.flagTags do
		CollectionService:AddTag(model, tag)
	end
end

local function removeFlagTags(record: NodeRecord, model: Model)
	for tag in record.flagTags do
		CollectionService:RemoveTag(model, tag)
	end
end

local function describeNode(record: NodeRecord): NodeInfo
	return {
		nodeId = record.nodeId,
		model = record.model,
		position = record.collider.Position,
		targetRadius = record.targetRadius,
		material = record.material,
		originalSize = record.originalSize,
		currentSize = record.currentSize,
		unmined = record.currentSize == record.originalSize and record.health >= MINING.STAGE_HEALTH,
		requiredLevel = record.region.requiredLevel,
		placementMode = record.region.placementMode,
		transient = record.region.placementMode == "Transient",
		openingCoal = record.region.openingCoal == true,
		eligible = record.region.eligible,
		siteId = record.region.siteId,
	}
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
		spacingPosition = placement.spacingPosition or placement.anchor.Position,
		stageAnchors = placement.stageAnchors,
		groundingFallbacks = placement.groundingFallbacks,
		nodeId = if region.placementMode ~= "LegacyRegion" then region.id else HttpService:GenerateGUID(false),
		targetRadius = targetRadius,
		rewardMultiplier = region.yieldMultiplier,
		flags = {},
		flagTags = {},
	}
	setNodeAttributes(record)
	nodesByModel[model] = record
	nodesById[record.nodeId] = record
	region.liveCount += 1
	region.liveMaterialCounts[material] = (region.liveMaterialCounts[material] or 0) + 1
	CollectionService:AddTag(model, ORE_NODE_TAG)
	CollectionService:AddTag(model, MINEABLE_ORE_TAG)
	if region.extraTag then
		CollectionService:AddTag(model, region.extraTag)
	end
	OreSpawner.ApplyRevealTag(model)
	model.Parent = folder
	if #nodeCreatedCallbacks > 0 then
		local info = describeNode(record)
		for _, callback in nodeCreatedCallbacks do
			local succeeded, message = xpcall(function()
				callback(info)
			end, debug.traceback)
			if not succeeded then
				warn(`[OreSpawner] Node-created callback failed:\n{message}`)
			end
		end
	end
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
	if region.placementMode == "Deposit" then
		local material = region.fixedMaterial
		local initialSize: NodeSize? = asNodeSize(region.fixedSize)
		if material == nil or initialSize == nil then
			error(`[OreSpawner] Deposit {region.id} has no fixed resource or size`, 2)
		end
		local placement = findDepositPlacement(region, material, initialSize)
		if placement == nil then
			warn(`[OreSpawner] Could not place deterministic deposit "{region.id}" at its manifest anchor`)
			return false
		end
		createNode(region, material, initialSize, placement)
		return true
	end
	local guaranteedMaterial: string? = nil
	for _, candidate in RESOURCE_ORDER do
		local minimumCount = region.minimumLiveMaterials[candidate] or 0
		if (region.liveMaterialCounts[candidate] or 0) < minimumCount then
			guaranteedMaterial = candidate
			break
		end
	end
	local material = guaranteedMaterial or chooseWeighted(region.weightedResources, region.totalWeight)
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
	local availableSlots = region.nodeCount - region.liveCount - region.exhaustedCount - region.pendingRespawns
	for _ = 1, math.max(availableSlots, 0) do
		if not spawnNode(region) then
			schedulePlacementRetry(region)
			break
		end
	end
end

local function publishLevelResources(revealLevel: number)
	publishedLevels[revealLevel] = true
	for _, region in regions do
		if region.requiredLevel ~= revealLevel or region.published then
			continue
		end
		region.published = true
		local availableSlots = region.nodeCount - region.liveCount - region.exhaustedCount - region.pendingRespawns
		for _ = 1, math.max(availableSlots, 0) do
			if not spawnNode(region) then
				if region.siteId ~= nil then
					-- A site's rock isn't part of the world's resource proof: it tries again when its
					-- region activates (spawnAvailableNodes) rather than failing generation.
					break
				end
				error(`[OreSpawner] Required reveal-level {revealLevel} resource {region.id} could not be published`, 2)
			end
		end
	end
end

local function refreshRegionEligibility()
	local contentAccessLevel = getContentAccessLevel()
	for _, region in regions do
		local wasEligible = region.eligible
		region.eligible = region.published
			and contentAccessLevel >= region.requiredLevel
			and MapGenerationSystem.IsLevelReady(region.requiredLevel)
		for model, record in nodesByModel do
			if record.region == region then
				model:SetAttribute("WorldBandReady", region.eligible)
			end
		end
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

-- Seconds before a depleted node comes back while infinite-mode resupply is on; nil until
-- an infinite run passes day 100 (InfiniteModeSystem).
local resupplySeconds: number? = nil

local function scheduleRespawn(region: RegionRecord, delaySeconds: number?)
	region.pendingRespawns += 1
	task.delay(delaySeconds or MINING.NODE_RESPAWN_SECONDS, function()
		region.pendingRespawns -= 1
		if
			initialized
			and getContentAccessLevel() >= region.requiredLevel
			and MapGenerationSystem.IsLevelReady(region.requiredLevel)
			and region.liveCount < region.nodeCount
		then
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
	local nextAnchor = if record.stageAnchors then assert(record.stageAnchors[nextSize]) else record.anchor
	local newModel, newCollider, targetRadius = createRuntimeNodeModel(record.material, nextSize, nextAnchor)
	record.model = newModel
	record.collider = newCollider
	record.currentSize = nextSize
	record.health = MINING.STAGE_HEALTH
	record.targetRadius = targetRadius
	setNodeAttributes(record)
	CollectionService:AddTag(newModel, ORE_NODE_TAG)
	CollectionService:AddTag(newModel, MINEABLE_ORE_TAG)
	local extraTag = record.region.extraTag
	if extraTag then
		CollectionService:AddTag(newModel, extraTag)
	end
	OreSpawner.ApplyRevealTag(newModel)
	applyFlagTags(record, newModel)
	newModel.Parent = folder

	removeFlagTags(record, oldModel)
	nodesByModel[oldModel] = nil
	nodesByModel[newModel] = record
	CollectionService:RemoveTag(oldModel, ORE_NODE_TAG)
	CollectionService:RemoveTag(oldModel, MINEABLE_ORE_TAG)
	CollectionService:RemoveTag(oldModel, ORE_REVEAL.TAG)
	if extraTag then
		CollectionService:RemoveTag(oldModel, extraTag)
	end
	oldModel:Destroy()
	return newModel
end

function OreSpawner.IsNodeTarget(target: Instance): boolean
	local record = getNodeRecord(target)
	return record ~= nil and record.region.eligible
end

function OreSpawner.GetTargetRadius(target: Instance?): number?
	local record = getNodeRecord(target)
	return if record and record.region.eligible then record.targetRadius else nil
end

function OreSpawner.GetTargetPosition(target: Instance?): Vector3?
	local record = getNodeRecord(target)
	return if record and record.region.eligible then record.collider.Position else nil
end

function OreSpawner.GetRequiredRewardCapacity(target: Instance?, damage: number): number?
	if not isFiniteNumber(damage) or damage <= 0 then
		return nil
	end
	local record = getNodeRecord(target)
	if record == nil or not record.region.eligible then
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
	if record == nil or not record.region.eligible then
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
			nodeId = record.nodeId,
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
			nodeId = record.nodeId,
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
	oldModel:SetAttribute("RemainingMaterialYield", 0)
	removeFlagTags(record, oldModel)
	nodesByModel[oldModel] = nil
	nodesById[record.nodeId] = nil
	record.region.liveCount -= 1
	local previousMaterialCount = record.region.liveMaterialCounts[record.material] or 0
	record.region.liveMaterialCounts[record.material] = math.max(0, previousMaterialCount - 1)
	CollectionService:RemoveTag(oldModel, ORE_NODE_TAG)
	CollectionService:RemoveTag(oldModel, MINEABLE_ORE_TAG)
	CollectionService:RemoveTag(oldModel, ORE_REVEAL.TAG)
	if record.region.extraTag then
		CollectionService:RemoveTag(oldModel, record.region.extraTag)
	end
	oldModel:Destroy()
	if record.region.placementMode == "Transient" then
		-- A meteor node is gone for good: no respawn, and not an exhausted manifest slot.
		transientNodes[record.nodeId] = nil
	elseif MINING.NODE_RESPAWN_ENABLED then
		scheduleRespawn(record.region)
	elseif resupplySeconds ~= nil then
		scheduleRespawn(record.region, resupplySeconds)
	else
		record.region.exhaustedCount += 1
	end
	return {
		applied = true,
		destroyed = true,
		nodeId = record.nodeId,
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

-- Infinite runs past day 100: every node used up so far, and every one used up from now on,
-- respawns after `seconds` (docs/specs/infinite-mode.md). Later calls do nothing.
function OreSpawner.EnableResupply(seconds: number): ()
	if resupplySeconds ~= nil or type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
		return
	end
	resupplySeconds = seconds
	for _, region in regions do
		local exhausted = region.exhaustedCount
		region.exhaustedCount = 0
		for _ = 1, exhausted do
			scheduleRespawn(region, seconds)
		end
	end
end

function OreSpawner.IsResupplyEnabled(): boolean
	return resupplySeconds ~= nil
end

-- Rocks at a POI's sockets (the Lava Tube's ore pocket), outside the seeded manifest: they never
-- enter the manifest, its digest, the world-generation proofs or the allocator's yield. Otherwise
-- each is a deposit like the manifest's: it spawns when its level's resources are published (at
-- once if that already happened), is mined and gated by level the same way, is used up for the run
-- (infinite-mode resupply brings it back) and keeps NODE_MIN_SPACING from every rock outside its
-- site. A rock that can't be placed warns and tries again when its region activates; it never fails
-- generation. Call after Init. Returns the NodeIds (each deposit's id).
function OreSpawner.RegisterSiteDeposits(siteId: string, deposits: { SiteDeposit }): { string }
	if not initialized then
		error("[OreSpawner] RegisterSiteDeposits needs OreSpawner.Init first", 2)
	end
	if type(siteId) ~= "string" or siteId == "" then
		error("[OreSpawner] A site deposit needs its POI instance id", 2)
	end
	local depositClasses: { [string]: { integerRewardMultiplier: number } } =
		GameConfig.MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES :: any
	local takenIds: { [string]: boolean } = {}
	for _, region in regions do
		takenIds[region.id] = true
	end
	local added: { RegionRecord } = {}
	local ids: { string } = {}
	for _, deposit in deposits do
		local id = deposit.id
		if type(id) ~= "string" or id == "" or takenIds[id] then
			error(`[OreSpawner] Site deposit id "{tostring(id)}" is missing or already used`, 2)
		end
		takenIds[id] = true
		local material = deposit.resourceType
		local classDefinition = depositClasses[deposit.depositClass]
		local initialSize: NodeSize? = asNodeSize(DEPOSIT_SIZE_BY_CLASS[deposit.depositClass])
		if RESOURCES[material] == nil or nodeTemplates[material] == nil then
			error(`[OreSpawner] Site deposit {id} references unknown material {tostring(material)}`, 2)
		end
		if initialSize == nil or classDefinition == nil then
			error(`[OreSpawner] Site deposit {id} uses unknown deposit class {tostring(deposit.depositClass)}`, 2)
		end
		local position = deposit.position
		if
			typeof(position) ~= "Vector3"
			or not isFiniteNumber(position.X)
			or not isFiniteNumber(position.Y)
			or not isFiniteNumber(position.Z)
			or not isFiniteNumber(deposit.yawRadians)
			or not isFiniteNumber(deposit.requiredLevel)
			or deposit.requiredLevel % 1 ~= 0
		then
			error(`[OreSpawner] Site deposit {id} needs a finite position, yaw and whole level`, 2)
		end
		local region: RegionRecord = {
			part = nil,
			id = id,
			regionType = "SiteDeposit",
			requiredLevel = deposit.requiredLevel,
			nodeCount = 1,
			minimumLiveMaterials = { [material] = 1 },
			liveMaterialCounts = {},
			weightedResources = { { name = material, weight = WEIGHT_TOTAL } },
			totalWeight = WEIGHT_TOTAL,
			maximumFootprintRadius = (getLifecycleBounds(material, initialSize)),
			liveCount = 0,
			exhaustedCount = 0,
			pendingRespawns = 0,
			placementRetryScheduled = false,
			published = false,
			eligible = false,
			placementMode = "Deposit",
			fixedMaterial = material,
			fixedSize = initialSize,
			fixedX = position.X,
			fixedY = position.Y,
			fixedZ = position.Z,
			fixedNormal = Vector3.yAxis,
			fixedYawRadians = deposit.yawRadians,
			depositPlacementMode = "Site",
			caveId = nil,
			siteId = siteId,
			depositClass = deposit.depositClass,
			yieldMultiplier = classDefinition.integerRewardMultiplier,
			guaranteed = false,
		}
		table.insert(added, region)
		table.insert(ids, id)
	end
	for _, region in added do
		table.insert(regions, region)
		if publishedLevels[region.requiredLevel] then
			region.published = true
			spawnAvailableNodes(region)
		end
	end
	refreshRegionEligibility()
	return ids
end

-- Fits a transient node on the ground under `groundPosition` with the manifest nodes' own
-- surface fit and clearance checks. `rayIgnore` (player characters) doesn't stop the ground ray;
-- `obstacleIgnore` doesn't count as an obstacle for the footprint. A spawn passes no
-- `obstacleIgnore`, so a character standing in the footprint blocks the node.
local function findTransientPlacement(
	material: string,
	size: NodeSize,
	groundPosition: Vector3,
	yawRadians: number,
	rayIgnore: { Instance },
	obstacleIgnore: { Instance }?
): (NodePlacement?, string?)
	if not initialized or placementRaycastParams == nil then
		return nil, "NotInitialized"
	end
	if RESOURCES[material] == nil or nodeTemplates[material] == nil then
		return nil, "UnknownMaterial"
	end
	if
		not isFiniteNumber(groundPosition.X)
		or not isFiniteNumber(groundPosition.Z)
		or not isFiniteNumber(yawRadians)
	then
		return nil, "NotFinite"
	end
	local regionsContainer = assert(oreRegionsFolder, "OreSpawner has not initialized its region container")
	local runtime = assert(runtimeFolder, "OreSpawner has not initialized Workspace.Runtime")
	local exclusions: { Instance } = { regionsContainer, runtime }
	table.move(rayIgnore, 1, #rayIgnore, #exclusions + 1, exclusions)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclusions
	params.IgnoreWater = false
	local terrainConfig = GameConfig.MAP_GENERATION.TERRAIN
	local result = Workspace:Raycast(
		Vector3.new(groundPosition.X, terrainConfig.TOP_Y, groundPosition.Z),
		-Vector3.yAxis * (terrainConfig.TOP_Y - terrainConfig.BOTTOM_Y),
		params
	)
	if result == nil or result.Normal:Dot(Vector3.yAxis) <= 0 then
		return nil, "NoGround"
	end
	if not hasMinimumSpacing(result.Position) then
		return nil, "NearNode"
	end
	local placement, reason = fitSurfacePlacement(material, size, result, yawRadians)
	if placement == nil then
		return nil, `GroundFit:{reason}`
	end
	if
		not isLifecyclePlacementClear(
			material,
			size,
			placement.anchor,
			result.Instance,
			placement.stageAnchors,
			obstacleIgnore
		)
	then
		return nil, "Blocked"
	end
	return placement, nil
end

-- Whether a transient node of `material` and `size` would fit at `groundPosition` now (see
-- findTransientPlacement for the two ignore lists).
function OreSpawner.CanPlaceTransientNode(
	material: string,
	size: string,
	groundPosition: Vector3,
	yawRadians: number,
	rayIgnore: { Instance }?,
	obstacleIgnore: { Instance }?
): boolean
	local nodeSize: NodeSize? = asNodeSize(size)
	if nodeSize == nil then
		return false
	end
	local placement =
		findTransientPlacement(material, nodeSize, groundPosition, yawRadians, rayIgnore or {}, obstacleIgnore)
	return placement ~= nil
end

-- The horizontal radius a transient node of `material` and `size` covers, or nil if unknown.
function OreSpawner.GetTransientFootprintRadius(material: string, size: string): number?
	local nodeSize: NodeSize? = asNodeSize(size)
	if nodeSize == nil or nodeTemplates[material] == nil then
		return nil
	end
	local footprintRadius = getLifecycleBounds(material, nodeSize)
	return footprintRadius
end

-- Circles around every manifest deposit's fixed anchor that a transient node of `material` and
-- `size` must stay out of: NODE_MIN_SPACING plus both footprints. A transient node inside one
-- would fail that deposit's spacing or overlap check when infinite-mode resupply re-places it, and
-- it would warn on every retry. (Letting deposits ignore transient nodes instead would put two
-- rocks inside each other.) Empty for the legacy randomized regions, which try other spots.
function OreSpawner.GetDepositKeepouts(material: string, size: string): { DepositKeepout }
	local keepouts: { DepositKeepout } = {}
	local transientRadius = OreSpawner.GetTransientFootprintRadius(material, size)
	if transientRadius == nil then
		return keepouts
	end
	for _, region in regions do
		local x, z = region.fixedX, region.fixedZ
		if region.placementMode == "Deposit" and x ~= nil and z ~= nil then
			table.insert(keepouts, {
				position = Vector3.new(x, 0, z),
				radius = MINING.NODE_MIN_SPACING + region.maximumFootprintRadius + transientRadius,
			})
		end
	end
	return keepouts
end

-- One node outside the seeded manifest (meteor showers, docs/specs/exploration-content.md). It
-- is mined through the normal MiningSystem path, never respawns, and stays out of the manifest,
-- the world-generation proofs, the allocator's yield and save data. The caller removes it with
-- RemoveTransientNode (mining it out removes it too). Returns the model and its NodeId, or nil
-- and a reason; a bad spot never errors.
function OreSpawner.SpawnTransientNode(
	material: string,
	size: string,
	groundPosition: Vector3,
	yawRadians: number,
	tag: string?,
	rayIgnore: { Instance }?
): (Model?, string)
	local nodeSize: NodeSize? = asNodeSize(size)
	if nodeSize == nil then
		return nil, "UnknownSize"
	end
	local placement, reason =
		findTransientPlacement(material, nodeSize, groundPosition, yawRadians, rayIgnore or {}, nil)
	if placement == nil then
		return nil, reason or "NoPlacement"
	end
	transientSerial += 1
	local region: RegionRecord = {
		part = nil,
		id = `Transient_{transientSerial}`,
		regionType = "Transient",
		requiredLevel = getContentAccessLevel(),
		nodeCount = 1,
		minimumLiveMaterials = {},
		liveMaterialCounts = {},
		weightedResources = { { name = material, weight = WEIGHT_TOTAL } },
		totalWeight = WEIGHT_TOTAL,
		maximumFootprintRadius = (getLifecycleBounds(material, nodeSize)),
		liveCount = 0,
		exhaustedCount = 0,
		pendingRespawns = 0,
		placementRetryScheduled = false,
		published = true,
		eligible = true,
		placementMode = "Transient",
		fixedMaterial = material,
		fixedSize = nodeSize,
		yieldMultiplier = 1,
		guaranteed = false,
		extraTag = tag,
	}
	local record = createNode(region, material, nodeSize, placement)
	transientNodes[record.nodeId] = record
	return record.model, record.nodeId
end

-- Removes a transient node now, mined or not. A swing already on its way finds no target and is
-- refused, so nothing drops. False when the node is already gone.
function OreSpawner.RemoveTransientNode(nodeId: string): boolean
	local record = transientNodes[nodeId]
	if record == nil then
		return false
	end
	transientNodes[nodeId] = nil
	local model = record.model
	nodesByModel[model] = nil
	nodesById[nodeId] = nil
	removeFlagTags(record, model)
	record.region.liveCount = math.max(0, record.region.liveCount - 1)
	record.region.liveMaterialCounts[record.material] = 0
	record.region.eligible = false
	CollectionService:RemoveTag(model, ORE_NODE_TAG)
	CollectionService:RemoveTag(model, MINEABLE_ORE_TAG)
	CollectionService:RemoveTag(model, ORE_REVEAL.TAG)
	if record.region.extraTag then
		CollectionService:RemoveTag(model, record.region.extraTag)
	end
	model:Destroy()
	return true
end

function OreSpawner.IsTransientNodeAlive(nodeId: string): boolean
	return transientNodes[nodeId] ~= nil
end

function OreSpawner.GetNodeInfo(nodeId: string): NodeInfo?
	local record = nodesById[nodeId]
	return if record then describeNode(record) else nil
end

-- Live nodes whose collider is within `radius` studs of `position` (horizontal). Walks every node,
-- so it's for occasional queries (a Burrower picking a rock), not per-frame work.
function OreSpawner.GetNodesNear(position: Vector3, radius: number): { NodeInfo }
	local found: { NodeInfo } = {}
	if not isFiniteNumber(radius) or radius < 0 then
		return found
	end
	for _, record in nodesById do
		local offset = record.collider.Position - position
		if offset.X * offset.X + offset.Z * offset.Z <= radius * radius then
			table.insert(found, describeNode(record))
		end
	end
	return found
end

-- Every live node (the Burrower's roll when a run starts). Walks every node.
function OreSpawner.GetAllNodes(): { NodeInfo }
	local found: { NodeInfo } = {}
	for _, record in nodesById do
		table.insert(found, describeNode(record))
	end
	return found
end

-- Called for each node as it is created (deposits when their level activates, meteor nodes), not
-- for a stage swap. Callbacks must not yield.
function OreSpawner.OnNodeCreated(callback: (NodeInfo) -> ()): ()
	table.insert(nodeCreatedCallbacks, callback)
end

-- Puts a mark on a rock that every later stage's model carries: the attribute, and `tag` while the
-- value is set. A nil value removes both. Returns false for an unknown node.
function OreSpawner.SetNodeFlag(nodeId: string, attributeName: string, value: any, tag: string?): boolean
	local record = nodesById[nodeId]
	if record == nil then
		return false
	end
	record.flags[attributeName] = value
	record.model:SetAttribute(attributeName, value)
	if tag ~= nil then
		if value ~= nil then
			record.flagTags[tag] = true
			CollectionService:AddTag(record.model, tag)
		else
			record.flagTags[tag] = nil
			CollectionService:RemoveTag(record.model, tag)
		end
	end
	return true
end

function OreSpawner.GetNodeFlag(nodeId: string, attributeName: string): any
	local record = nodesById[nodeId]
	return if record then record.flags[attributeName] else nil
end

-- The world item types a material drops (its Fragment and Chunk forms).
function OreSpawner.GetPickupItemTypes(material: string): (string?, string?)
	local definition = RESOURCES[material]
	if definition == nil then
		return nil, nil
	end
	return definition.pickupItemTypes.Fragment, definition.pickupItemTypes.Chunk
end

function OreSpawner.Init()
	if initialized then
		error("[OreSpawner] Init may only be called once", 2)
	end
	validateConfig()
	validateAndCacheTemplates()
	local worldSeed = MapGenerationSystem.GetWorldSeed()
	if worldSeed == nil then
		error("[OreSpawner] MapGenerationSystem has no resolved world seed", 2)
	end
	random = SeedUtil.NewRandom(worldSeed, "OreSpawner")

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
	local manifest = MapGenerationSystem.GetManifest()
	if manifest ~= nil and #manifest.resources > 0 then
		for _, resource in manifest.resources do
			table.insert(regions, buildDepositRecord(resource, seenRegionIds))
		end
	else
		warn("[OreSpawner] V3 manifest deposits are unavailable; using legacy randomized ore regions")
		for _, descendant in oreRegionsContainer:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(regions, buildRegionRecord(descendant, seenRegionIds))
			end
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
	local siteRaycastParams = RaycastParams.new()
	siteRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
	siteRaycastParams.FilterDescendantsInstances = GroundQuery.AppendGroundInstances({ oreRegionsContainer, runtime })
	siteRaycastParams.IgnoreWater = false
	sitePlacementRaycastParams = siteRaycastParams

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
	MapGenerationSystem.OnLevelReady(function(_level)
		refreshRegionEligibility()
	end)
	MapGenerationSystem.RegisterLevelContentPublisher("ResourcePlacement", publishLevelResources)

	refreshRegionEligibility()
end

return OreSpawner
