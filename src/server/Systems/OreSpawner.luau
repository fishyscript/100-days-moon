--!strict

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type OreStage = "Shell" | "Core" | "Depleted"

type OreDefinition = {
	rarity: number,
	fuelValue: number,
	dropCount: number,
	color: Color3,
	highlightColor: Color3?,
}

type OreRegionDefinition = {
	requiredLevel: number,
	nodeCount: number,
	weights: { [string]: number },
}

type WeightedOre = {
	oreType: string,
	weight: number,
}

type RegionRecord = {
	part: BasePart,
	id: string,
	regionType: string,
	requiredLevel: number,
	nodeCount: number,
	weightedOres: { WeightedOre },
	totalWeight: number,
	liveCount: number,
	pendingRespawns: number,
	placementRetryScheduled: boolean,
	eligible: boolean,
}

type NodeRecord = {
	model: Model,
	core: BasePart,
	shell: Model?,
	region: RegionRecord,
	oreType: string,
	oreDefinition: OreDefinition,
	stage: OreStage,
	shellHealth: number,
	coreHealth: number,
}

type DamageResult = {
	applied: boolean,
	destroyed: boolean,
	stage: OreStage?,
	oreType: string?,
	dropCount: number?,
	dropPosition: Vector3?,
}

local ORES: { [string]: OreDefinition } = GameConfig.ORES :: any
local ORE_REGION_TYPES: { [string]: OreRegionDefinition } = GameConfig.ORE_REGION_TYPES :: any
local MINING = GameConfig.MINING

local ORE_NODE_TAG = "OreNode"
local MINEABLE_ORE_TAG = "MineableOre"
local ROCK_COLOR = BrickColor.new("Dark stone grey")

local OreSpawner = {
	Priority = 60,
}

local random = Random.new()
local regions: { RegionRecord } = {}
local nodesByModel: { [Model]: NodeRecord } = {}
local currentGeneratorLevel = 0
local initialized = false

local runtimeFolder: Folder? = nil
local oreNodesFolder: Folder? = nil
local placementRaycastParams: RaycastParams? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function requirePositiveNumber(value: number, label: string)
	if not isFiniteNumber(value) or value <= 0 then
		error(`[OreSpawner] {label} must be a finite number greater than zero`)
	end
end

local function requireNonnegativeNumber(value: number, label: string)
	if not isFiniteNumber(value) or value < 0 then
		error(`[OreSpawner] {label} must be a finite nonnegative number`)
	end
end

local function requirePositiveInteger(value: number, label: string)
	requirePositiveNumber(value, label)
	if value % 1 ~= 0 then
		error(`[OreSpawner] {label} must be an integer`)
	end
end

local function readStringAttribute(instance: Instance, attributeName: string): string
	local value = instance:GetAttribute(attributeName)
	if type(value) ~= "string" or value == "" then
		error(`[OreSpawner] {instance:GetFullName()}.{attributeName} must be a non-empty string attribute`)
	end
	return value
end

local function parseNonnegativeInteger(value: unknown): (number?, string?)
	if type(value) ~= "number" then
		return nil, "must be a number"
	end
	if not isFiniteNumber(value) then
		return nil, "must be finite"
	end
	if value < 0 or value % 1 ~= 0 then
		return nil, "must be a nonnegative integer"
	end
	return value, nil
end

local function readIntegerAttribute(instance: Instance, attributeName: string): number
	local level, reason = parseNonnegativeInteger(instance:GetAttribute(attributeName))
	if level == nil then
		error(`[OreSpawner] {instance:GetFullName()}.{attributeName} {reason}`)
	end
	return level
end

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing then
		if not existing:IsA("Folder") then
			error(`[OreSpawner] {existing:GetFullName()} must be a Folder`)
		end
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function validateMiningConfig()
	requirePositiveNumber(MINING.SHELL_HEALTH, "GameConfig.MINING.SHELL_HEALTH")
	requirePositiveNumber(MINING.CORE_HEALTH, "GameConfig.MINING.CORE_HEALTH")
	requirePositiveInteger(MINING.SHELL_PIECE_COUNT, "GameConfig.MINING.SHELL_PIECE_COUNT")
	requireNonnegativeNumber(MINING.SHELL_DEBRIS_LIFETIME_SECONDS, "GameConfig.MINING.SHELL_DEBRIS_LIFETIME_SECONDS")
	requireNonnegativeNumber(MINING.NODE_RESPAWN_SECONDS, "GameConfig.MINING.NODE_RESPAWN_SECONDS")
	requirePositiveNumber(MINING.NODE_PLACEMENT_RETRY_SECONDS, "GameConfig.MINING.NODE_PLACEMENT_RETRY_SECONDS")
	requireNonnegativeNumber(MINING.NODE_MIN_SPACING, "GameConfig.MINING.NODE_MIN_SPACING")
	requirePositiveInteger(MINING.NODE_PLACEMENT_ATTEMPTS, "GameConfig.MINING.NODE_PLACEMENT_ATTEMPTS")
	requirePositiveNumber(MINING.NODE_CORE_SIZE, "GameConfig.MINING.NODE_CORE_SIZE")
	requirePositiveNumber(MINING.NODE_SHELL_RADIUS, "GameConfig.MINING.NODE_SHELL_RADIUS")

	if MINING.NODE_SHELL_RADIUS <= MINING.NODE_CORE_SIZE / 2 then
		error("[OreSpawner] GameConfig.MINING.NODE_SHELL_RADIUS must exceed the core radius")
	end
end

local function validateOreDefinition(oreType: string, definition: OreDefinition)
	requirePositiveNumber(definition.rarity, `GameConfig.ORES.{oreType}.rarity`)
	requireNonnegativeNumber(definition.fuelValue, `GameConfig.ORES.{oreType}.fuelValue`)
	requirePositiveInteger(definition.dropCount, `GameConfig.ORES.{oreType}.dropCount`)

	if typeof(definition.color) ~= "Color3" then
		error(`[OreSpawner] GameConfig.ORES.{oreType}.color must be a Color3`)
	end
	if definition.highlightColor ~= nil and typeof(definition.highlightColor) ~= "Color3" then
		error(`[OreSpawner] GameConfig.ORES.{oreType}.highlightColor must be nil or a Color3`)
	end
end

local function buildRegionRecord(part: BasePart, seenRegionIds: { [string]: boolean }): RegionRecord
	local regionId = readStringAttribute(part, "RegionId")
	if seenRegionIds[regionId] then
		error(`[OreSpawner] Duplicate RegionId attribute "{regionId}" at {part:GetFullName()}`)
	end
	seenRegionIds[regionId] = true

	local regionType = readStringAttribute(part, "OreRegionType")
	local regionDefinition = ORE_REGION_TYPES[regionType]
	if regionDefinition == nil then
		error(`[OreSpawner] {part:GetFullName()}.OreRegionType references unknown type "{regionType}"`)
	end

	requirePositiveInteger(regionDefinition.requiredLevel, `GameConfig.ORE_REGION_TYPES.{regionType}.requiredLevel`)
	requirePositiveInteger(regionDefinition.nodeCount, `GameConfig.ORE_REGION_TYPES.{regionType}.nodeCount`)

	local requiredLevel = readIntegerAttribute(part, "RequiredGeneratorLevel")
	if requiredLevel ~= regionDefinition.requiredLevel then
		error(
			`[OreSpawner] {part:GetFullName()}.RequiredGeneratorLevel ({requiredLevel}) must match GameConfig.ORE_REGION_TYPES.{regionType}.requiredLevel ({regionDefinition.requiredLevel})`
		)
	end

	local minimumRegionDiameter = MINING.NODE_SHELL_RADIUS * 2
	if part.Size.X < minimumRegionDiameter or part.Size.Z < minimumRegionDiameter then
		error(
			`[OreSpawner] {part:GetFullName()} must be at least {minimumRegionDiameter} studs wide and deep for configured ore nodes`
		)
	end

	local weightedOres: { WeightedOre } = {}
	local totalWeight = 0
	for oreType, weight in regionDefinition.weights do
		local oreDefinition = ORES[oreType]
		if oreDefinition == nil then
			error(`[OreSpawner] GameConfig.ORE_REGION_TYPES.{regionType}.weights references unknown ore "{oreType}"`)
		end
		requirePositiveNumber(weight, `GameConfig.ORE_REGION_TYPES.{regionType}.weights.{oreType}`)
		validateOreDefinition(oreType, oreDefinition)
		table.insert(weightedOres, {
			oreType = oreType,
			weight = weight,
		})
		totalWeight += weight
	end

	if #weightedOres == 0 then
		error(`[OreSpawner] GameConfig.ORE_REGION_TYPES.{regionType}.weights must not be empty`)
	end

	table.sort(weightedOres, function(a, b)
		return a.oreType < b.oreType
	end)

	return {
		part = part,
		id = regionId,
		regionType = regionType,
		requiredLevel = requiredLevel,
		nodeCount = regionDefinition.nodeCount,
		weightedOres = weightedOres,
		totalWeight = totalWeight,
		liveCount = 0,
		pendingRespawns = 0,
		placementRetryScheduled = false,
		eligible = false,
	}
end

local function getNodeRecord(target: Instance): NodeRecord?
	local current: Instance? = target
	while current do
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
		if (record.core.Position - position).Magnitude < MINING.NODE_MIN_SPACING then
			return false
		end
	end
	return true
end

local function findNodePosition(region: RegionRecord): Vector3?
	local raycastParams = assert(placementRaycastParams, "OreSpawner has not initialized raycast parameters")
	local part = region.part
	local halfWidth = part.Size.X / 2 - MINING.NODE_SHELL_RADIUS
	local halfDepth = part.Size.Z / 2 - MINING.NODE_SHELL_RADIUS
	local partCFrame = part.CFrame
	local verticalHalfExtent = (
		math.abs(partCFrame.RightVector.Y) * part.Size.X
		+ math.abs(partCFrame.UpVector.Y) * part.Size.Y
		+ math.abs(partCFrame.LookVector.Y) * part.Size.Z
	) / 2
	local rayHalfLength = verticalHalfExtent + MINING.NODE_SHELL_RADIUS

	for _ = 1, MINING.NODE_PLACEMENT_ATTEMPTS do
		local localSample =
			Vector3.new(random:NextNumber(-halfWidth, halfWidth), 0, random:NextNumber(-halfDepth, halfDepth))
		local samplePosition = partCFrame:PointToWorldSpace(localSample)
		local rayOrigin = samplePosition + Vector3.yAxis * rayHalfLength
		local rayDirection = -Vector3.yAxis * (rayHalfLength * 2)
		local result = workspace:Raycast(rayOrigin, rayDirection, raycastParams)

		if result and result.Normal:Dot(Vector3.yAxis) > 0 then
			local nodePosition = result.Position + result.Normal * (MINING.NODE_CORE_SIZE / 2)
			if hasMinimumSpacing(nodePosition) then
				return nodePosition
			end
		end
	end

	return nil
end

local function chooseOre(region: RegionRecord): string
	local roll = random:NextNumber(0, region.totalWeight)
	local accumulatedWeight = 0
	for _, weightedOre in region.weightedOres do
		accumulatedWeight += weightedOre.weight
		if roll <= accumulatedWeight then
			return weightedOre.oreType
		end
	end
	return region.weightedOres[#region.weightedOres].oreType
end

local function createHighlight(node: Model, definition: OreDefinition)
	local highlightColor = definition.highlightColor
	if highlightColor == nil then
		return
	end

	local subtleTransparency = definition.rarity / (definition.rarity + 1)
	local highlight = Instance.new("Highlight")
	highlight.Name = "RareHighlight"
	highlight.Adornee = node
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = highlightColor
	highlight.FillTransparency = subtleTransparency
	highlight.OutlineColor = highlightColor
	highlight.OutlineTransparency = subtleTransparency
	highlight.Parent = node
end

local function createShell(node: Model, position: Vector3): Model
	local shell = Instance.new("Model")
	shell.Name = "Shell"

	local coreRadius = MINING.NODE_CORE_SIZE / 2
	local shellOffset = MINING.NODE_SHELL_RADIUS - coreRadius
	local goldenAngle = math.pi * (3 - math.sqrt(5))

	for index = 1, MINING.SHELL_PIECE_COUNT do
		local vertical = 1 - 2 * ((index - 0.5) / MINING.SHELL_PIECE_COUNT)
		local horizontal = math.sqrt(math.max(0, 1 - vertical * vertical))
		local angle = goldenAngle * (index - 1)
		local direction = Vector3.new(math.cos(angle) * horizontal, vertical, math.sin(angle) * horizontal)

		local piece = Instance.new("Part")
		piece.Name = `ShellPiece{index}`
		piece.Shape = Enum.PartType.Ball
		piece.Size = Vector3.one * MINING.NODE_CORE_SIZE
		piece.Position = position + direction * shellOffset
		piece.Anchored = true
		piece.CanCollide = true
		piece.CanQuery = true
		piece.CanTouch = false
		piece.Material = Enum.Material.Slate
		piece.BrickColor = ROCK_COLOR
		piece.Parent = shell
	end

	shell.Parent = node
	return shell
end

local function createNode(region: RegionRecord, oreType: string, position: Vector3): NodeRecord
	local folder = assert(oreNodesFolder, "OreSpawner has not initialized Workspace.Runtime.OreNodes")
	local definition = ORES[oreType]
	if definition == nil then
		error(`[OreSpawner] Cannot create node for unknown ore type "{oreType}"`)
	end

	local nodeId = HttpService:GenerateGUID(false)
	local node = Instance.new("Model")
	node.Name = "OreNode"
	node:SetAttribute("NodeId", nodeId)
	node:SetAttribute("OreType", oreType)
	node:SetAttribute("Stage", "Shell")
	node:SetAttribute("ShellHealth", MINING.SHELL_HEALTH)
	node:SetAttribute("CoreHealth", MINING.CORE_HEALTH)
	node:SetAttribute("RegionId", region.id)

	local core = Instance.new("Part")
	core.Name = "OreCore"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.one * MINING.NODE_CORE_SIZE
	core.Position = position
	core.Anchored = true
	core.CanCollide = true
	core.CanQuery = true
	core.CanTouch = false
	core.Material = if definition.highlightColor then Enum.Material.Glass else Enum.Material.Metal
	core.Color = definition.color
	core.Transparency = 1
	core.Parent = node
	node.PrimaryPart = core

	local shell = createShell(node, position)
	createHighlight(node, definition)

	local record: NodeRecord = {
		model = node,
		core = core,
		shell = shell,
		region = region,
		oreType = oreType,
		oreDefinition = definition,
		stage = "Shell",
		shellHealth = MINING.SHELL_HEALTH,
		coreHealth = MINING.CORE_HEALTH,
	}

	nodesByModel[node] = record
	region.liveCount += 1
	CollectionService:AddTag(node, ORE_NODE_TAG)
	CollectionService:AddTag(node, MINEABLE_ORE_TAG)
	node.Parent = folder
	return record
end

local function spawnNode(region: RegionRecord): boolean
	local position = findNodePosition(region)
	if position == nil then
		warn(
			`[OreSpawner] Could not place a node in region "{region.id}" after {MINING.NODE_PLACEMENT_ATTEMPTS} attempts`
		)
		return false
	end

	createNode(region, chooseOre(region), position)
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

local function breakShell(record: NodeRecord)
	local shell = record.shell
	if shell == nil then
		return
	end

	record.shell = nil
	record.core.Transparency = 0
	shell.Name = "OreShellDebris"
	shell.Parent = assert(runtimeFolder, "OreSpawner has not initialized Workspace.Runtime")

	for _, child in shell:GetChildren() do
		if child:IsA("BasePart") then
			local radialDirection = child.Position - record.core.Position
			local outwardDirection = if radialDirection.Magnitude > 0 then radialDirection.Unit else Vector3.yAxis
			local impulseDirection = (outwardDirection + Vector3.yAxis).Unit

			child.CanQuery = false
			child.CanCollide = true
			child.Anchored = false
			child:ApplyImpulse(impulseDirection * child.AssemblyMass * MINING.NODE_SHELL_RADIUS)
		end
	end

	Debris:AddItem(shell, MINING.SHELL_DEBRIS_LIFETIME_SECONDS)
end

function OreSpawner.IsNodeTarget(target: Instance): boolean
	return getNodeRecord(target) ~= nil
end

function OreSpawner.TryDamage(target: Instance, damage: number): DamageResult
	if not isFiniteNumber(damage) or damage <= 0 then
		return {
			applied = false,
			destroyed = false,
		}
	end

	local record = getNodeRecord(target)
	if record == nil or record.stage == "Depleted" then
		return {
			applied = false,
			destroyed = false,
		}
	end

	if record.stage == "Shell" then
		record.shellHealth = math.max(0, record.shellHealth - damage)
		record.model:SetAttribute("ShellHealth", record.shellHealth)
		if record.shellHealth == 0 then
			record.stage = "Core"
			record.model:SetAttribute("Stage", record.stage)
			breakShell(record)
		end

		return {
			applied = true,
			destroyed = false,
			stage = record.stage,
			oreType = record.oreType,
		}
	end

	record.coreHealth = math.max(0, record.coreHealth - damage)
	record.model:SetAttribute("CoreHealth", record.coreHealth)
	if record.coreHealth > 0 then
		return {
			applied = true,
			destroyed = false,
			stage = record.stage,
			oreType = record.oreType,
		}
	end

	local dropPosition = record.core.Position
	record.stage = "Depleted"
	record.model:SetAttribute("Stage", record.stage)
	nodesByModel[record.model] = nil
	record.region.liveCount -= 1
	CollectionService:RemoveTag(record.model, ORE_NODE_TAG)
	CollectionService:RemoveTag(record.model, MINEABLE_ORE_TAG)
	record.model:Destroy()
	scheduleRespawn(record.region)

	return {
		applied = true,
		destroyed = true,
		stage = "Depleted",
		oreType = record.oreType,
		dropCount = record.oreDefinition.dropCount,
		dropPosition = dropPosition,
	}
end

function OreSpawner.Init()
	if initialized then
		error("[OreSpawner] Init may only be called once")
	end

	validateMiningConfig()

	local gameMap = workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[OreSpawner] Missing required Workspace.GameMap")
	end

	local oreRegionsContainer = gameMap:FindFirstChild("OreRegions")
	if oreRegionsContainer == nil then
		error("[OreSpawner] Missing required Workspace.GameMap.OreRegions")
	end

	local generatorMarker = gameMap:FindFirstChild("GeneratorMarker")
	if generatorMarker == nil then
		error("[OreSpawner] Missing required Workspace.GameMap.GeneratorMarker")
	end

	local generatorLevel, generatorLevelReason = parseNonnegativeInteger(generatorMarker:GetAttribute("Level"))
	if generatorLevel == nil then
		error(`[OreSpawner] Workspace.GameMap.GeneratorMarker.Level {generatorLevelReason}`)
	end

	local seenRegionIds: { [string]: boolean } = {}
	for _, descendant in oreRegionsContainer:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(regions, buildRegionRecord(descendant, seenRegionIds))
		end
	end
	if #regions == 0 then
		error("[OreSpawner] Workspace.GameMap.OreRegions must contain at least one BasePart")
	end
	table.sort(regions, function(a, b)
		return a.id < b.id
	end)

	local runtime = getOrCreateFolder(workspace, "Runtime")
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

	runtimeFolder = runtime
	oreNodesFolder = nodesFolder
	placementRaycastParams = raycastParams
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
