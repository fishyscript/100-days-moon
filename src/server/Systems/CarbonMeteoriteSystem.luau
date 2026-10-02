--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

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

type CarbonMeteoriteConfig = {
	ASSET_ROOT_FOLDER_NAME: string,
	RESOURCES_FOLDER_NAME: string,
	ORGANICS_FOLDER_NAME: string,
	MODEL_NAME: string,
	COLLIDER_NAME: string,
	SHELLS_FOLDER_NAME: string,
	CORE_NAME: string,
	NODULES_NAME: string,
	ORE_TYPE: string,
	ITEM_TYPE: string,
	SHELL_HEALTH: number,
	PLACEMENT_ATTEMPTS: number,
	GROUND_CLEARANCE_STUDS: number,
	MIN_NODE_SPACING_STUDS: number,
	DRAG_CLEARANCE_RADIUS_STUDS: number,
	REGION_COUNTS: { [string]: number },
}

type TemplateMetadata = {
	template: Model,
	colliderSize: Vector3,
	footprintRadius: number,
	targetRadius: number,
	maximumHeight: number,
}

type RegionRecord = {
	part: BasePart,
	id: string,
	regionType: string,
	requiredLevel: number,
	count: number,
}

type NodeRecord = {
	model: Model,
	collider: BasePart,
	shellsContainer: Instance,
	shells: { Model },
	nextShellIndex: number,
	shellHealth: number,
	nodeId: string,
	regionId: string,
	requiredLevel: number,
	anchor: CFrame,
	targetRadius: number,
	pendingCoreRelease: boolean,
	destroyingConnection: RBXScriptConnection?,
}

local CONFIG: CarbonMeteoriteConfig = GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES :: any
local EXPECTED_SHELL_COUNT = 5
local DIRECTION_EPSILON = 1e-4
local ORE_NODE_TAG = "OreNode"
local MINEABLE_ORE_TAG = "MineableOre"
local RUNTIME_FOLDER_NAME = "CarbonMeteorites"
local CARBON_STAGE_NAME = "CarbonShell"
local RELEASED_STAGE_NAME = "Released"
local RELEASED_WELD_NAME = "CarbonCoreWeld"

local CarbonMeteoriteSystem = {
	Priority = 61,
}

local initialized = false
local enabled = false
local templateMetadata: TemplateMetadata? = nil
local runtimeFolder: Folder? = nil
local oreRegionsFolder: Instance? = nil
local placementRaycastParams: RaycastParams? = nil
local nodesByModel: { [Model]: NodeRecord } = {}
local spawnedRegionIds: { [string]: boolean } = {}

local function isRecordAccessible(record: NodeRecord): boolean
	local contentAccessLevel = math.max(ShieldGenerator.GetLevel(), GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL)
	return contentAccessLevel >= record.requiredLevel and MapGenerationSystem.IsLevelReady(record.requiredLevel)
end

local function refreshNodeAccessibility()
	for model, record in nodesByModel do
		model:SetAttribute("WorldBandReady", isRecordAccessible(record))
	end
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function requireNonemptyString(value: any, label: string)
	if type(value) ~= "string" or value == "" then
		error(`[CarbonMeteoriteSystem] {label} must be a non-empty string`, 2)
	end
end

local function requirePositiveNumber(value: any, label: string)
	if not isFiniteNumber(value) or value <= 0 then
		error(`[CarbonMeteoriteSystem] {label} must be a positive finite number`, 2)
	end
end

local function requireNonnegativeNumber(value: any, label: string)
	if not isFiniteNumber(value) or value < 0 then
		error(`[CarbonMeteoriteSystem] {label} must be a nonnegative finite number`, 2)
	end
end

local function requirePositiveInteger(value: any, label: string)
	requirePositiveNumber(value, label)
	if value % 1 ~= 0 then
		error(`[CarbonMeteoriteSystem] {label} must be an integer`, 2)
	end
end

local function requireNonnegativeInteger(value: any, label: string)
	requireNonnegativeNumber(value, label)
	if value % 1 ~= 0 then
		error(`[CarbonMeteoriteSystem] {label} must be an integer`, 2)
	end
end

local function validateConfig()
	for _, fieldName in
		{
			"ASSET_ROOT_FOLDER_NAME",
			"RESOURCES_FOLDER_NAME",
			"ORGANICS_FOLDER_NAME",
			"MODEL_NAME",
			"COLLIDER_NAME",
			"SHELLS_FOLDER_NAME",
			"CORE_NAME",
			"NODULES_NAME",
			"ORE_TYPE",
			"ITEM_TYPE",
		}
	do
		requireNonemptyString((CONFIG :: any)[fieldName], `GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.{fieldName}`)
	end
	requirePositiveNumber(CONFIG.SHELL_HEALTH, "GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.SHELL_HEALTH")
	requirePositiveInteger(
		CONFIG.PLACEMENT_ATTEMPTS,
		"GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.PLACEMENT_ATTEMPTS"
	)
	requireNonnegativeNumber(
		CONFIG.GROUND_CLEARANCE_STUDS,
		"GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.GROUND_CLEARANCE_STUDS"
	)
	requireNonnegativeNumber(
		CONFIG.MIN_NODE_SPACING_STUDS,
		"GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.MIN_NODE_SPACING_STUDS"
	)
	requirePositiveNumber(
		CONFIG.DRAG_CLEARANCE_RADIUS_STUDS,
		"GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.DRAG_CLEARANCE_RADIUS_STUDS"
	)
	if type(CONFIG.REGION_COUNTS) ~= "table" then
		error("[CarbonMeteoriteSystem] GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.REGION_COUNTS must be a table", 2)
	end
	for regionType, count in CONFIG.REGION_COUNTS do
		requireNonemptyString(regionType, "GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.REGION_COUNTS key")
		requireNonnegativeInteger(
			count,
			`GameConfig.ORGANIC_PROCESSOR.CARBON_METEORITES.REGION_COUNTS.{tostring(regionType)}`
		)
	end
end

local function containsBasePart(instance: Instance): boolean
	if instance:IsA("BasePart") then
		return true
	end
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") then
			return true
		end
	end
	return false
end

local function getShellSortKey(shell: Model): string
	local position = shell:GetPivot().Position
	return string.format("%s|%+.6f|%+.6f|%+.6f", shell.Name, position.X, position.Y, position.Z)
end

local function resolveTemplateMetadata(): (TemplateMetadata?, string?)
	local assets = ServerStorage:FindFirstChild(CONFIG.ASSET_ROOT_FOLDER_NAME)
	local resources = if assets then assets:FindFirstChild(CONFIG.RESOURCES_FOLDER_NAME) else nil
	local organics = if resources then resources:FindFirstChild(CONFIG.ORGANICS_FOLDER_NAME) else nil
	local template = if organics then organics:FindFirstChild(CONFIG.MODEL_NAME) else nil
	local expectedPath =
		`ServerStorage.{CONFIG.ASSET_ROOT_FOLDER_NAME}.{CONFIG.RESOURCES_FOLDER_NAME}.{CONFIG.ORGANICS_FOLDER_NAME}.{CONFIG.MODEL_NAME}`
	if template == nil then
		return nil, `Missing {expectedPath}`
	elseif not template:IsA("Model") or not template.Archivable then
		return nil, `{expectedPath} must be an Archivable Model`
	end

	for _, descendant in template:GetDescendants() do
		if not descendant.Archivable then
			return nil, `{descendant:GetFullName()} must be Archivable`
		elseif descendant:IsA("LuaSourceContainer") then
			return nil, `{expectedPath} cannot contain scripts`
		elseif descendant:IsA("BasePart") then
			local size = descendant.Size
			if size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
				return nil, `{descendant:GetFullName()} must have positive size`
			end
		end
	end

	local collider = template:FindFirstChild(CONFIG.COLLIDER_NAME)
	if collider == nil or not collider:IsA("BasePart") then
		return nil, `{expectedPath} must contain one direct BasePart named {CONFIG.COLLIDER_NAME}`
	end
	local shellsContainer = template:FindFirstChild(CONFIG.SHELLS_FOLDER_NAME)
	if shellsContainer == nil then
		return nil, `{expectedPath} must contain a direct child named {CONFIG.SHELLS_FOLDER_NAME}`
	end

	local shells: { Model } = {}
	local seenSortKeys: { [string]: boolean } = {}
	for _, child in shellsContainer:GetChildren() do
		if child:IsA("Model") then
			if not containsBasePart(child) then
				return nil, `{child:GetFullName()} must contain at least one BasePart`
			end
			local sortKey = getShellSortKey(child)
			if seenSortKeys[sortKey] then
				return nil, `{expectedPath}.{CONFIG.SHELLS_FOLDER_NAME} shell sort keys must be unique`
			end
			seenSortKeys[sortKey] = true
			table.insert(shells, child)
		end
	end
	if #shells ~= EXPECTED_SHELL_COUNT then
		return nil,
			`{expectedPath}.{CONFIG.SHELLS_FOLDER_NAME} must contain exactly {EXPECTED_SHELL_COUNT} direct child Models; found {#shells}`
	end
	for _, childName in { CONFIG.CORE_NAME, CONFIG.NODULES_NAME } do
		local child = template:FindFirstChild(childName)
		if child == nil or not containsBasePart(child) then
			return nil, `{expectedPath} must contain a direct {childName} with at least one BasePart`
		end
	end

	local _, boundingSize = template:GetBoundingBox()
	local halfColliderSize = collider.Size / 2
	return {
		template = template,
		colliderSize = collider.Size,
		footprintRadius = Vector2.new(halfColliderSize.X, halfColliderSize.Z).Magnitude,
		targetRadius = halfColliderSize.Magnitude,
		maximumHeight = math.max(boundingSize.Y, collider.Size.Y),
	},
		nil
end

local function getOrCreateFolder(parent: Instance, name: string): (Folder?, string?)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if not existing:IsA("Folder") then
			return nil, `{existing:GetFullName()} must be a Folder`
		end
		return existing, nil
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder, nil
end

local function resolveRegions(container: Instance): { RegionRecord }
	local regions: { RegionRecord } = {}
	local seenIds: { [string]: boolean } = {}
	for _, descendant in container:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end
		local regionId = descendant:GetAttribute("RegionId")
		local regionType = descendant:GetAttribute("OreRegionType")
		local requiredLevel = descendant:GetAttribute("RequiredGeneratorLevel")
		if type(regionId) ~= "string" or regionId == "" or type(regionType) ~= "string" or regionType == "" then
			warn(`[CarbonMeteoriteSystem] Skipping invalid OreRegion {descendant:GetFullName()}`)
			continue
		elseif type(requiredLevel) ~= "number" or requiredLevel < 1 or requiredLevel % 1 ~= 0 then
			warn(`[CarbonMeteoriteSystem] Skipping OreRegion {descendant:GetFullName()} with invalid reveal level`)
			continue
		elseif seenIds[regionId] then
			warn(`[CarbonMeteoriteSystem] Skipping duplicate OreRegion RegionId "{regionId}"`)
			continue
		end
		seenIds[regionId] = true
		local count = CONFIG.REGION_COUNTS[regionType] or 0
		if count > 0 then
			table.insert(regions, {
				part = descendant,
				id = regionId,
				regionType = regionType,
				requiredLevel = requiredLevel,
				count = count,
			})
		end
	end
	table.sort(regions, function(a, b)
		return if a.id == b.id then a.part:GetFullName() < b.part:GetFullName() else a.id < b.id
	end)
	return regions
end

local function createGroundAnchor(position: Vector3, normal: Vector3, yaw: number): CFrame
	local up = normal.Unit
	local forward = Vector3.zAxis - up * Vector3.zAxis:Dot(up)
	if forward.Magnitude <= DIRECTION_EPSILON then
		forward = Vector3.xAxis - up * Vector3.xAxis:Dot(up)
	end
	return CFrame.lookAt(position, position + forward.Unit, up) * CFrame.Angles(0, yaw, 0)
end

local function getDesiredColliderCFrame(anchor: CFrame, colliderSize: Vector3): CFrame
	return anchor * CFrame.new(0, colliderSize.Y / 2, 0)
end

local function hasMinimumSpacing(position: Vector3): boolean
	for _, record in nodesByModel do
		if (record.anchor.Position - position).Magnitude < CONFIG.MIN_NODE_SPACING_STUDS then
			return false
		end
	end
	return true
end

local function isPlacementClear(anchor: CFrame, groundInstance: Instance): boolean
	local metadata = assert(templateMetadata, "Carbon meteorite template metadata is unavailable")
	if not hasMinimumSpacing(anchor.Position) then
		return false
	end
	local regionsContainer = assert(oreRegionsFolder, "Carbon meteorite OreRegions container is unavailable")
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { regionsContainer, groundInstance }
	overlapParams.MaxParts = 1
	return #Workspace:GetPartBoundsInBox(
		getDesiredColliderCFrame(anchor, metadata.colliderSize),
		metadata.colliderSize,
		overlapParams
	) == 0
end

local function findPlacement(region: RegionRecord, random: Random): CFrame?
	local metadata = assert(templateMetadata, "Carbon meteorite template metadata is unavailable")
	local raycastParams = assert(placementRaycastParams, "Carbon meteorite raycast parameters are unavailable")
	local regionPart = region.part
	local halfWidth = regionPart.Size.X / 2 - metadata.footprintRadius
	local halfDepth = regionPart.Size.Z / 2 - metadata.footprintRadius
	if halfWidth < 0 or halfDepth < 0 then
		return nil
	end

	local regionCFrame = regionPart.CFrame
	local verticalHalfExtent = (
		math.abs(regionCFrame.RightVector.Y) * regionPart.Size.X
		+ math.abs(regionCFrame.UpVector.Y) * regionPart.Size.Y
		+ math.abs(regionCFrame.LookVector.Y) * regionPart.Size.Z
	) / 2
	local rayHalfLength = verticalHalfExtent + metadata.maximumHeight + metadata.footprintRadius
	for _ = 1, CONFIG.PLACEMENT_ATTEMPTS do
		local localSample =
			Vector3.new(random:NextNumber(-halfWidth, halfWidth), 0, random:NextNumber(-halfDepth, halfDepth))
		local samplePosition = regionCFrame:PointToWorldSpace(localSample)
		local result = Workspace:Raycast(
			samplePosition + Vector3.yAxis * rayHalfLength,
			-Vector3.yAxis * (rayHalfLength * 2),
			raycastParams
		)
		if result == nil or result.Normal:Dot(Vector3.yAxis) <= 0 then
			continue
		end
		local anchorPosition = result.Position + result.Normal * CONFIG.GROUND_CLEARANCE_STUDS
		local anchor = createGroundAnchor(anchorPosition, result.Normal, random:NextNumber(-math.pi, math.pi))
		if isPlacementClear(anchor, result.Instance) then
			return anchor
		end
	end
	return nil
end

local function alignModelToAnchor(model: Model, collider: BasePart, anchor: CFrame)
	local desiredColliderCFrame = getDesiredColliderCFrame(anchor, collider.Size)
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

local function resolveRuntimeComponents(model: Model): (BasePart?, Instance?, { Model }?)
	local collider = model:FindFirstChild(CONFIG.COLLIDER_NAME)
	local shellsContainer = model:FindFirstChild(CONFIG.SHELLS_FOLDER_NAME)
	if collider == nil or not collider:IsA("BasePart") or shellsContainer == nil then
		return nil, nil, nil
	end
	local shells: { Model } = {}
	for _, child in shellsContainer:GetChildren() do
		if child:IsA("Model") then
			table.insert(shells, child)
		end
	end
	table.sort(shells, function(a, b)
		return getShellSortKey(a) < getShellSortKey(b)
	end)
	if #shells ~= EXPECTED_SHELL_COUNT then
		return nil, nil, nil
	end
	return collider, shellsContainer, shells
end

local function setNodeAttributes(record: NodeRecord)
	local model = record.model
	model:SetAttribute("NodeId", record.nodeId)
	model:SetAttribute("OreType", CONFIG.ORE_TYPE)
	model:SetAttribute("ResourceCategory", "Organic")
	model:SetAttribute("Stage", CARBON_STAGE_NAME)
	model:SetAttribute("OriginalSize", "Large")
	model:SetAttribute("Health", record.shellHealth)
	model:SetAttribute("MaxHealth", CONFIG.SHELL_HEALTH)
	model:SetAttribute("RegionId", record.regionId)
	model:SetAttribute("RequiredGeneratorLevel", record.requiredLevel)
	model:SetAttribute("WorldBandReady", isRecordAccessible(record))
	model:SetAttribute("TargetRadius", record.targetRadius)
	model:SetAttribute(
		"ShellsRemaining",
		if record.pendingCoreRelease then 1 else #record.shells - record.nextShellIndex + 1
	)
end

local function bindNodeDestroying(record: NodeRecord)
	local model = record.model
	record.destroyingConnection = model.Destroying:Connect(function()
		if nodesByModel[model] == record then
			nodesByModel[model] = nil
		end
	end)
end

local function createNode(region: RegionRecord, slot: number, anchor: CFrame, worldSeed: number): boolean
	local metadata = assert(templateMetadata, "Carbon meteorite template metadata is unavailable")
	local folder = assert(runtimeFolder, "Carbon meteorite runtime folder is unavailable")
	local clone = metadata.template:Clone()
	local collider, shellsContainer, shells = resolveRuntimeComponents(clone)
	if collider == nil or shellsContainer == nil or shells == nil then
		clone:Destroy()
		warn("[CarbonMeteoriteSystem] Carbon_Meteorite clone no longer matches its validated asset contract")
		return false
	end

	clone.Name = CONFIG.MODEL_NAME
	alignModelToAnchor(clone, collider, anchor)
	local record: NodeRecord = {
		model = clone,
		collider = collider,
		shellsContainer = shellsContainer,
		shells = shells,
		nextShellIndex = 1,
		shellHealth = CONFIG.SHELL_HEALTH,
		nodeId = `Carbon-{SeedUtil.MakeDigest({ tostring(worldSeed), region.id, tostring(slot) })}`,
		regionId = region.id,
		requiredLevel = region.requiredLevel,
		anchor = anchor,
		targetRadius = metadata.targetRadius,
		pendingCoreRelease = false,
		destroyingConnection = nil,
	}
	setNodeAttributes(record)
	nodesByModel[clone] = record
	CollectionService:AddTag(clone, ORE_NODE_TAG)
	CollectionService:AddTag(clone, MINEABLE_ORE_TAG)
	clone.Parent = folder
	bindNodeDestroying(record)
	return true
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

local function getRemainingShellCount(record: NodeRecord): number
	if record.pendingCoreRelease then
		return 1
	end
	return math.max(0, #record.shells - record.nextShellIndex + 1)
end

local function prepareReleasedCore(record: NodeRecord)
	local model = record.model
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
			descendant.Anchored = false
			descendant.CanTouch = false
			if descendant == record.collider then
				descendant.CanCollide = true
				descendant.CanQuery = true
				descendant.Transparency = 1
				descendant.Massless = false
			else
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.Massless = true
				if descendant:FindFirstChild(RELEASED_WELD_NAME) == nil then
					local weld = Instance.new("WeldConstraint")
					weld.Name = RELEASED_WELD_NAME
					weld.Part0 = record.collider
					weld.Part1 = descendant
					weld.Parent = descendant
				end
			end
		end
	end
	model.PrimaryPart = record.collider
	model.Name = CONFIG.ITEM_TYPE
	model:SetAttribute("Stage", RELEASED_STAGE_NAME)
	model:SetAttribute("Health", 0)
	model:SetAttribute("ShellsRemaining", 0)
end

local function restorePendingCoreRelease(record: NodeRecord)
	local model = record.model
	record.pendingCoreRelease = true
	record.shellHealth = CONFIG.SHELL_HEALTH
	model.Name = CONFIG.MODEL_NAME
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
			descendant.Anchored = true
			descendant.CanTouch = false
			if descendant == record.collider then
				descendant.CanCollide = true
				descendant.CanQuery = true
				descendant.Transparency = 1
			else
				descendant.CanCollide = false
				descendant.CanQuery = false
			end
		end
	end
	setNodeAttributes(record)
	nodesByModel[model] = record
	CollectionService:AddTag(model, ORE_NODE_TAG)
	CollectionService:AddTag(model, MINEABLE_ORE_TAG)
	bindNodeDestroying(record)
end

local function releaseCore(record: NodeRecord): boolean
	local model = record.model
	nodesByModel[model] = nil
	local destroyingConnection = record.destroyingConnection
	if destroyingConnection then
		destroyingConnection:Disconnect()
		record.destroyingConnection = nil
	end
	CollectionService:RemoveTag(model, ORE_NODE_TAG)
	CollectionService:RemoveTag(model, MINEABLE_ORE_TAG)
	if record.shellsContainer.Parent ~= nil then
		record.shellsContainer:Destroy()
	end
	prepareReleasedCore(record)

	local registered = WorldItemSystem.RegisterExternalItem({
		root = model,
		handle = record.collider,
		storedItem = {
			kind = "WorldItem",
			itemType = CONFIG.ITEM_TYPE,
		} :: any,
		storable = false,
		expires = false,
		countsTowardGlobalCap = true,
		clearanceRadius = CONFIG.DRAG_CLEARANCE_RADIUS_STUDS,
		moveWholeModel = true,
		rigidCarry = true,
		onDragStarted = nil,
		onStored = nil,
		onReleased = nil,
	} :: any)
	if not registered then
		warn(`[CarbonMeteoriteSystem] Failed to register released {CONFIG.ITEM_TYPE} with WorldItemSystem`)
		restorePendingCoreRelease(record)
		return false
	end
	model.Parent = WorldItemSystem.GetWorldItemsContainer()
	return true
end

function CarbonMeteoriteSystem.IsNodeTarget(target: Instance): boolean
	local record = if enabled then getNodeRecord(target) else nil
	return record ~= nil and isRecordAccessible(record)
end

function CarbonMeteoriteSystem.GetTargetRadius(target: Instance?): number?
	local record = if enabled then getNodeRecord(target) else nil
	return if record and isRecordAccessible(record) then record.targetRadius else nil
end

function CarbonMeteoriteSystem.GetTargetPosition(target: Instance?): Vector3?
	local record = if enabled then getNodeRecord(target) else nil
	return if record and isRecordAccessible(record) then record.collider.Position else nil
end

function CarbonMeteoriteSystem.GetRequiredRewardCapacity(target: Instance?, damage: number): number?
	if not enabled or not isFiniteNumber(damage) or damage <= 0 then
		return nil
	end
	local record = getNodeRecord(target)
	if record == nil or not isRecordAccessible(record) then
		return nil
	elseif damage < record.shellHealth then
		return 0
	end
	return if getRemainingShellCount(record) == 1 then 1 else 0
end

function CarbonMeteoriteSystem.TryDamage(target: Instance?, damage: number, _impactPosition: Vector3?): DamageResult
	if not enabled or not isFiniteNumber(damage) or damage <= 0 then
		return {
			applied = false,
			destroyed = false,
		}
	end
	local record = getNodeRecord(target)
	if record == nil or not isRecordAccessible(record) then
		return {
			applied = false,
			destroyed = false,
		}
	end

	local nextHealth = math.max(0, record.shellHealth - damage)
	if nextHealth > 0 then
		record.shellHealth = nextHealth
		record.model:SetAttribute("Health", nextHealth)
		return {
			applied = true,
			destroyed = false,
			nodeId = record.nodeId,
			currentSize = "Large",
			hitSize = "Large",
			stageBroken = false,
			healthRatio = nextHealth / CONFIG.SHELL_HEALTH,
			material = CONFIG.ORE_TYPE,
			replacementTarget = record.model,
			rewards = {},
		}
	end

	if record.pendingCoreRelease then
		local dropPosition = record.collider.Position
		if not releaseCore(record) then
			return {
				applied = false,
				destroyed = false,
			}
		end
		return {
			applied = true,
			destroyed = true,
			nodeId = record.nodeId,
			currentSize = nil,
			hitSize = "Large",
			stageBroken = true,
			healthRatio = 0,
			material = CONFIG.ORE_TYPE,
			replacementTarget = nil,
			rewards = {},
			dropPosition = dropPosition,
		}
	end

	local shell: Model? = record.shells[record.nextShellIndex]
	if shell == nil or shell.Parent ~= record.shellsContainer then
		warn(`[CarbonMeteoriteSystem] {record.model:GetFullName()} lost its expected shell hierarchy`)
		return {
			applied = false,
			destroyed = false,
		}
	end
	shell:Destroy()
	record.nextShellIndex += 1
	local remainingShells = getRemainingShellCount(record)
	if remainingShells > 0 then
		record.shellHealth = CONFIG.SHELL_HEALTH
		record.model:SetAttribute("Health", record.shellHealth)
		record.model:SetAttribute("ShellsRemaining", remainingShells)
		return {
			applied = true,
			destroyed = false,
			nodeId = record.nodeId,
			currentSize = "Large",
			hitSize = "Large",
			stageBroken = true,
			healthRatio = 1,
			material = CONFIG.ORE_TYPE,
			replacementTarget = record.model,
			rewards = {},
			dropPosition = record.collider.Position,
		}
	end

	record.shellHealth = 0
	local dropPosition = record.collider.Position
	if not releaseCore(record) then
		return {
			applied = false,
			destroyed = false,
		}
	end
	return {
		applied = true,
		destroyed = true,
		nodeId = record.nodeId,
		currentSize = nil,
		hitSize = "Large",
		stageBroken = true,
		healthRatio = 0,
		material = CONFIG.ORE_TYPE,
		replacementTarget = nil,
		rewards = {},
		dropPosition = dropPosition,
	}
end

local function spawnRegion(region: RegionRecord, worldSeed: number)
	if spawnedRegionIds[region.id] then
		return
	end
	spawnedRegionIds[region.id] = true
	local random = SeedUtil.NewRandom(worldSeed, `CarbonMeteorites:{region.id}`)
	for slot = 1, region.count do
		local anchor = findPlacement(region, random)
		if anchor == nil then
			warn(
				`[CarbonMeteoriteSystem] Could not place Carbon meteorite {slot}/{region.count} in region "{region.id}" after {CONFIG.PLACEMENT_ATTEMPTS} attempts`
			)
		elseif not createNode(region, slot, anchor, worldSeed) then
			warn(
				`[CarbonMeteoriteSystem] Could not create Carbon meteorite {slot}/{region.count} in region "{region.id}"`
			)
		end
	end
end

function CarbonMeteoriteSystem.Init()
	if initialized then
		error("[CarbonMeteoriteSystem] Init may only be called once", 2)
	end
	initialized = true
	validateConfig()

	local metadata, templateReason = resolveTemplateMetadata()
	if metadata == nil then
		warn(`[CarbonMeteoriteSystem] {templateReason or "Carbon meteorite asset is unavailable"}; system disabled`)
		return
	end
	templateMetadata = metadata

	local gameMap = Workspace:FindFirstChild("GameMap")
	local regionsContainer = if gameMap then gameMap:FindFirstChild("OreRegions") else nil
	if regionsContainer == nil then
		warn("[CarbonMeteoriteSystem] Missing Workspace.GameMap.OreRegions; system disabled")
		return
	end
	local worldSeed = MapGenerationSystem.GetWorldSeed()
	if worldSeed == nil then
		warn("[CarbonMeteoriteSystem] MapGenerationSystem has no resolved world seed; system disabled")
		return
	end

	local runtime, runtimeReason = getOrCreateFolder(Workspace, "Runtime")
	if runtime == nil then
		warn(`[CarbonMeteoriteSystem] {runtimeReason or "Workspace.Runtime is unavailable"}; system disabled`)
		return
	end
	local carbonFolder, carbonFolderReason = getOrCreateFolder(runtime, RUNTIME_FOLDER_NAME)
	if carbonFolder == nil then
		warn(`[CarbonMeteoriteSystem] {carbonFolderReason or "Carbon runtime folder is unavailable"}; system disabled`)
		return
	end
	local staleCount = #carbonFolder:GetChildren()
	if staleCount > 0 then
		warn(`[CarbonMeteoriteSystem] Removing {staleCount} stale children from {carbonFolder:GetFullName()}`)
		carbonFolder:ClearAllChildren()
	end

	runtimeFolder = carbonFolder
	oreRegionsFolder = regionsContainer
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { regionsContainer, runtime }
	raycastParams.IgnoreWater = false
	placementRaycastParams = raycastParams
	enabled = true

	local regions = resolveRegions(regionsContainer)
	MapGenerationSystem.OnLevelReady(function(_level)
		refreshNodeAccessibility()
	end)
	ShieldGenerator.OnLevelChanged(function(_level)
		refreshNodeAccessibility()
	end)
	MapGenerationSystem.RegisterLevelContentPublisher("CarbonMeteoritePlacement", function(level)
		for _, region in regions do
			if region.requiredLevel == level then
				spawnRegion(region, worldSeed)
			end
		end
	end)
end

return CarbonMeteoriteSystem
