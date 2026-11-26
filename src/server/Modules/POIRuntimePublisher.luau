--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local Types = require(script.Parent.MapGenerationTypes)
local POIAssetRegistry = require(script.Parent.POIAssetRegistry)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)

type Registry = POIAssetRegistry.Registry
type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest

export type StagedOutput = {
	root: Folder,
}

export type PublishTransaction = {
	AlignRaidMarkers: (self: PublishTransaction, raidMarkers: { BasePart }) -> (),
	Finalize: (self: PublishTransaction) -> (),
	Rollback: (self: PublishTransaction) -> (),
}

local POIRuntimePublisher = {}
local TransactionMethods = {}

local MAP = GameConfig.MAP_GENERATION
local POIS: any = GameConfig.POIS
local OWNED_ATTRIBUTE = MAP.OWNED_ATTRIBUTE
local MARKER_SIZE = Vector3.new(1, 1, 1)
local BAND_READY_ATTRIBUTE = "WorldBandReady"
local ORIGINAL_TRANSPARENCY_ATTRIBUTE = "WorldOriginalTransparency"
local ORIGINAL_CAN_COLLIDE_ATTRIBUTE = "WorldOriginalCanCollide"
local ORIGINAL_CAN_QUERY_ATTRIBUTE = "WorldOriginalCanQuery"

local function setOwned(instance: Instance)
	instance:SetAttribute(OWNED_ATTRIBUTE, true)
end

local function makeFolder(name: string, parent: Instance?): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	setOwned(folder)
	folder.Parent = parent
	return folder
end

local function configureMarker(part: BasePart)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	setOwned(part)
end

local function makeMarker(name: string, cframe: CFrame, parent: Instance): Part
	local marker = Instance.new("Part")
	marker.Name = name
	marker.Size = MARKER_SIZE
	marker.CFrame = cframe
	configureMarker(marker)
	marker.Parent = parent
	return marker
end

local function expectPart(parent: Instance, name: string): BasePart
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("BasePart") then
		error(`[POIRuntimePublisher] Missing BasePart {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[POIRuntimePublisher] Missing Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function getSocket(model: Model, folderName: string, socketName: string): BasePart
	local sockets = expectFolder(model, MAP.ASSETS.SOCKETS_FOLDER_NAME)
	local folder = expectFolder(sockets, folderName)
	return expectPart(folder, socketName)
end

local function getSurfaceHeight(sampler: Sampler, x: number, z: number): number
	local height = sampler:GetSurfaceHeight(x, z)
	if height ~= nil then
		return height
	end
	error(`[POIRuntimePublisher] No generated surface at ({x}, {z})`, 3)
end

local function setPOIBandReady(model: Model, ready: boolean)
	if model:GetAttribute(BAND_READY_ATTRIBUTE) == ready then
		return
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if descendant:GetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE) == nil then
				descendant:SetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE, descendant.Transparency)
				descendant:SetAttribute(ORIGINAL_CAN_COLLIDE_ATTRIBUTE, descendant.CanCollide)
				descendant:SetAttribute(ORIGINAL_CAN_QUERY_ATTRIBUTE, descendant.CanQuery)
			end
			if ready then
				local transparency = descendant:GetAttribute(ORIGINAL_TRANSPARENCY_ATTRIBUTE)
				local canCollide = descendant:GetAttribute(ORIGINAL_CAN_COLLIDE_ATTRIBUTE)
				local canQuery = descendant:GetAttribute(ORIGINAL_CAN_QUERY_ATTRIBUTE)
				if type(transparency) == "number" then
					descendant.Transparency = transparency
				end
				if type(canCollide) == "boolean" then
					descendant.CanCollide = canCollide
				end
				if type(canQuery) == "boolean" then
					descendant.CanQuery = canQuery
				end
			else
				descendant.Transparency = 1
				descendant.CanCollide = false
				descendant.CanQuery = false
			end
		end
	end
	model:SetAttribute(BAND_READY_ATTRIBUTE, ready)
end

local function pivotPOI(template: Model, poi: Types.POIManifestEntry, sampler: Sampler): Model
	local clone = template:Clone()
	clone.Name = poi.instanceId
	if poi.caveId == nil then
		for _, folderName in { MAP.ASSETS.VISUALS_FOLDER_NAME, MAP.ASSETS.COLLISION_FOLDER_NAME } do
			local optionalCave = expectFolder(clone, folderName):FindFirstChild(MAP.ASSETS.OPTIONAL_CAVE_FOLDER_NAME)
			if optionalCave ~= nil then
				optionalCave:Destroy()
			end
		end
	end
	local placementRoot = expectPart(clone, MAP.ASSETS.PLACEMENT_ROOT_NAME)
	local groundHeight = getSurfaceHeight(sampler, poi.x, poi.z)
	local targetRoot = CFrame.new(poi.x, groundHeight, poi.z) * CFrame.Angles(0, poi.yawRadians, 0)
	if poi.gradesTerrain == false then
		-- No graded pad (the Crashed Probe): lean the site with the ground across its footprint.
		local normal = sampler:GetSurfaceNormal(poi.x, poi.z, math.min(poi.footprintSize.X, poi.footprintSize.Y) * 0.5)
		local axis = Vector3.yAxis:Cross(normal)
		local tilt = if axis.Magnitude > 1e-4
			then CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(normal.Y, -1, 1)))
			else CFrame.identity
		targetRoot = CFrame.new(poi.x, groundHeight - MAP.PLACEMENT.UNGRADED_POI_SINK_STUDS, poi.z)
			* tilt
			* CFrame.Angles(0, poi.yawRadians, 0)
	end
	local targetPivot = targetRoot * placementRoot.CFrame:Inverse() * clone:GetPivot()
	clone:PivotTo(targetPivot)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	setOwned(clone)
	clone:SetAttribute("POIInstanceId", poi.instanceId)
	clone:SetAttribute("POIId", poi.poiId)
	clone:SetAttribute("VariantId", poi.variantId)
	clone:SetAttribute("AssetName", poi.assetName)
	clone:SetAttribute("RequiredGeneratorLevel", poi.revealLevel)
	clone:SetAttribute("ContentProfileId", poi.contentProfileId)
	clone:SetAttribute("POISeed", poi.localSeed)
	clone:SetAttribute("EncounterState", "Dormant")
	setPOIBandReady(clone, poi.revealLevel <= MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL)
	if clone:GetAttribute("HasExpeditionLOD") == true then
		clone.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		CollectionService:AddTag(clone, GameConfig.POI_LOD.TAG)
	end
	return clone
end

local function makeAstronautMarker(poi: Types.POIManifestEntry, entry: any, index: number, model: Model, parent: Folder)
	local socketName: string = entry.socketName
	local socket = getSocket(model, "AstronautSpawns", socketName)
	local marker = makeMarker(`{poi.instanceId}_Astronaut_{string.format("%02d", index)}`, socket.CFrame, parent)
	marker:SetAttribute("AstronautId", `{poi.instanceId}:{socketName}`)
	marker:SetAttribute("Variant", MAP.CONTENT.DEFAULT_ASTRONAUT_VARIANT)
	marker:SetAttribute("RequiredGeneratorLevel", poi.revealLevel)
	marker:SetAttribute("SpawnWeight", MAP.CONTENT.DEFAULT_ASTRONAUT_SPAWN_WEIGHT)
	marker:SetAttribute("POIInstanceId", poi.instanceId)
	marker:SetAttribute("SocketName", socketName)
	CollectionService:AddTag(marker, MAP.CONTENT.ASTRONAUT_TAG)
end

local function makeConsumableMarker(
	poi: Types.POIManifestEntry,
	entry: any,
	index: number,
	model: Model,
	parent: Folder
)
	local socketName: string = entry.socketName
	local socket = getSocket(model, "ConsumableSpawns", socketName)
	local marker = makeMarker(`{poi.instanceId}_Consumable_{string.format("%02d", index)}`, socket.CFrame, parent)
	marker:SetAttribute("ConsumableType", entry.itemType)
	marker:SetAttribute("RequiredGeneratorLevel", poi.revealLevel)
	marker:SetAttribute("POIInstanceId", poi.instanceId)
	marker:SetAttribute("SocketName", socketName)
end

local function buildOreRegion(
	region: Types.OreRegionManifestEntry,
	modelsByInstanceId: { [string]: Model? },
	sampler: Sampler,
	parent: Folder
)
	local cframe: CFrame
	if region.preferredPOIInstanceId ~= nil and region.preferredSocketName ~= nil then
		local model = modelsByInstanceId[region.preferredPOIInstanceId]
		if model == nil then
			error(`[POIRuntimePublisher] Missing preferred POI instance {region.preferredPOIInstanceId}`, 3)
		end
		cframe = getSocket(model, "OreRegions", region.preferredSocketName).CFrame
	else
		local groundHeight = getSurfaceHeight(sampler, region.x, region.z)
		cframe = CFrame.new(region.x, groundHeight + region.size.Y * 0.5, region.z)
			* CFrame.Angles(0, region.yawRadians, 0)
	end
	local marker = makeMarker(region.id, cframe, parent)
	marker.Size = region.size
	marker:SetAttribute("RegionId", region.id)
	marker:SetAttribute("OreRegionType", region.regionType)
	marker:SetAttribute("RequiredGeneratorLevel", region.requiredLevel)
	CollectionService:AddTag(marker, "OreRegion")
end

function POIRuntimePublisher.Prepare(manifest: WorldManifest, registry: Registry, sampler: Sampler): StagedOutput
	local root = makeFolder("MapGenerationStaging", nil)
	local generated = makeFolder(MAP.RUNTIME_FOLDER_NAME, root)
	local poisFolder = makeFolder(MAP.POI_RUNTIME_FOLDER_NAME, generated)
	makeFolder(MAP.DECOR_RUNTIME_FOLDER_NAME, generated)
	local oreRegions = makeFolder("OreRegions", root)
	local astronautSpawns = makeFolder("AstronautSpawns", root)
	local consumableSpawns = makeFolder("ConsumableSpawns", root)
	local modelsByInstanceId: { [string]: Model? } = {}

	local ok, failure = xpcall(function()
		for _, poi in manifest.pois do
			local template = registry.templatesByAssetName[poi.assetName]
			if template == nil then
				error(`[POIRuntimePublisher] Manifest references missing template {poi.assetName}`, 2)
			end
			local model = pivotPOI(template, poi, sampler)
			model.Parent = poisFolder
			modelsByInstanceId[poi.instanceId] = model
			local profile = POIS.CONTENT_PROFILES[poi.contentProfileId]
			for index, entry in profile.astronauts do
				makeAstronautMarker(poi, entry, index, model, astronautSpawns)
			end
			for index, entry in profile.consumables do
				makeConsumableMarker(poi, entry, index, model, consumableSpawns)
			end
		end
		for _, region in manifest.oreRegions do
			buildOreRegion(region, modelsByInstanceId, sampler, oreRegions)
		end
		if #astronautSpawns:GetChildren() ~= MAP.CONTENT.ASTRONAUT_COUNT then
			error("[POIRuntimePublisher] Staged astronaut marker count changed after validation", 2)
		end
		if #consumableSpawns:GetChildren() ~= MAP.CONTENT.CONSUMABLE_COUNT then
			error("[POIRuntimePublisher] Staged consumable marker count changed after validation", 2)
		end
		if #oreRegions:GetChildren() ~= #MAP.ORE_REGIONS then
			error("[POIRuntimePublisher] Staged ore-region count changed after validation", 2)
		end
	end, debug.traceback)
	if not ok then
		root:Destroy()
		error(failure, 2)
	end
	return { root = root }
end

local function getOrCreateRuntimeFolder(gameMap: Instance, name: string, createdTargets: { Folder }): Folder
	local existing = gameMap:FindFirstChild(name)
	if existing ~= nil then
		if not existing:IsA("Folder") then
			error(`[POIRuntimePublisher] {existing:GetFullName()} must be a Folder`, 3)
		end
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = gameMap
	table.insert(createdTargets, folder)
	return folder
end

local function moveChildren(source: Instance, destination: Instance)
	for _, child in source:GetChildren() do
		child.Parent = destination
	end
end

function POIRuntimePublisher.Commit(gameMap: Instance, staged: StagedOutput): PublishTransaction
	local root = staged.root
	local stagedGenerated = expectFolder(root, MAP.RUNTIME_FOLDER_NAME)
	local backupRoot = Instance.new("Folder")
	backupRoot.Name = "MapGenerationBackup"
	backupRoot.Parent = ServerStorage
	local createdTargets: { Folder } = {}
	local targetFolders: { [string]: Folder } = {}
	local markerNames = { "OreRegions", "AstronautSpawns", "ConsumableSpawns" }
	local existingGenerated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	if existingGenerated ~= nil and existingGenerated:GetAttribute(OWNED_ATTRIBUTE) ~= true then
		backupRoot:Destroy()
		error(`[POIRuntimePublisher] Refusing to replace unowned {existingGenerated:GetFullName()}`, 2)
	end

	local ok, failure = xpcall(function()
		if existingGenerated ~= nil then
			existingGenerated.Parent = backupRoot
		end
		stagedGenerated.Parent = gameMap
		for _, name in markerNames do
			local target = getOrCreateRuntimeFolder(gameMap, name, createdTargets)
			local backup = Instance.new("Folder")
			backup.Name = name
			backup.Parent = backupRoot
			moveChildren(target, backup)
			moveChildren(expectFolder(root, name), target)
			targetFolders[name] = target
		end
	end, debug.traceback)
	if not ok then
		if stagedGenerated.Parent == gameMap then
			stagedGenerated.Parent = root
		end
		if existingGenerated ~= nil and existingGenerated.Parent == backupRoot then
			existingGenerated.Parent = gameMap
		end
		for _, name in markerNames do
			local target = gameMap:FindFirstChild(name)
			local backup = backupRoot:FindFirstChild(name)
			if target ~= nil and backup ~= nil then
				target:ClearAllChildren()
				moveChildren(backup, target)
			end
		end
		for _, target in createdTargets do
			if target.Parent ~= nil and #target:GetChildren() == 0 then
				target:Destroy()
			end
		end
		backupRoot:Destroy()
		root:Destroy()
		error(failure, 2)
	end

	local transaction: any = setmetatable({
		gameMap = gameMap,
		root = root,
		backupRoot = backupRoot,
		existingGenerated = existingGenerated,
		generated = stagedGenerated,
		createdTargets = createdTargets,
		targetFolders = targetFolders,
		raidMarkerCFrames = {},
		finished = false,
	}, { __index = TransactionMethods })
	return transaction :: PublishTransaction
end

function TransactionMethods.AlignRaidMarkers(self: any, raidMarkers: { BasePart })
	if self.finished then
		error("[POIRuntimePublisher] Publish transaction is already closed", 2)
	end
	-- Terrain or the flat ground plates (GroundQuery), plus a Baseplate if the place has one.
	local includedInstances: { Instance } = GroundQuery.GroundInstances()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil and baseplate:IsA("BasePart") then
		table.insert(includedInstances, baseplate)
	end
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Include
	raycastParams.FilterDescendantsInstances = includedInstances
	raycastParams.IgnoreWater = false
	for _, marker in raidMarkers do
		self.raidMarkerCFrames[marker] = marker.CFrame
		local rayOrigin = Vector3.new(
			marker.Position.X,
			MAP.TERRAIN.TOP_Y + GameConfig.RAIDS.SPAWN_GROUND_RAY_HEIGHT_STUDS,
			marker.Position.Z
		)
		local groundResult =
			Workspace:Raycast(rayOrigin, -Vector3.yAxis * GameConfig.RAIDS.SPAWN_GROUND_RAY_DEPTH_STUDS, raycastParams)
		if groundResult == nil then
			error(`[POIRuntimePublisher] No generated ground below raid marker {marker:GetFullName()}`, 2)
		end
		local position = Vector3.new(
			marker.Position.X,
			groundResult.Position.Y + MAP.PLACEMENT.RAID_MARKER_HEIGHT_ABOVE_GROUND_STUDS,
			marker.Position.Z
		)
		marker.CFrame = CFrame.new(position) * marker.CFrame.Rotation
	end
end

function TransactionMethods.Finalize(self: any)
	if self.finished then
		return
	end
	self.backupRoot:Destroy()
	self.root:Destroy()
	self.finished = true
end

function TransactionMethods.Rollback(self: any)
	if self.finished then
		return
	end
	self.finished = true
	for marker, cframe in self.raidMarkerCFrames do
		if marker.Parent ~= nil then
			marker.CFrame = cframe
		end
	end
	if self.generated.Parent == self.gameMap then
		self.generated:Destroy()
	end
	if self.existingGenerated ~= nil and self.existingGenerated.Parent == self.backupRoot then
		self.existingGenerated.Parent = self.gameMap
	end
	for name, target in self.targetFolders do
		target:ClearAllChildren()
		local backup = self.backupRoot:FindFirstChild(name)
		if backup ~= nil then
			moveChildren(backup, target)
		end
	end
	for _, target in self.createdTargets do
		if target.Parent ~= nil and #target:GetChildren() == 0 then
			target:Destroy()
		end
	end
	self.backupRoot:Destroy()
	self.root:Destroy()
end

function POIRuntimePublisher.CleanupOwnedRuntime(gameMap: Instance)
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	if generated ~= nil and generated:GetAttribute(OWNED_ATTRIBUTE) == true then
		generated:Destroy()
	end
	for _, folderName in { "OreRegions", "AstronautSpawns", "ConsumableSpawns" } do
		local folder = gameMap:FindFirstChild(folderName)
		if folder ~= nil then
			for _, child in folder:GetChildren() do
				if child:GetAttribute(OWNED_ATTRIBUTE) == true then
					child:Destroy()
				end
			end
		end
	end
end

function POIRuntimePublisher.EnableLevelSupportQueries(gameMap: Instance, revealLevel: number)
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local poisFolder = if generated ~= nil then generated:FindFirstChild(MAP.POI_RUNTIME_FOLDER_NAME) else nil
	if poisFolder == nil then
		return
	end
	for _, child in poisFolder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("RequiredGeneratorLevel") == revealLevel then
			-- Placement rays need authored floors before this band becomes visible or collidable.
			for _, part in expectFolder(child, MAP.ASSETS.COLLISION_FOLDER_NAME):GetDescendants() do
				if part:IsA("BasePart") then
					part.CanQuery = part:GetAttribute(ORIGINAL_CAN_QUERY_ATTRIBUTE) == true
				end
			end
		end
	end
end

function POIRuntimePublisher.SetLevelReady(gameMap: Instance, revealLevel: number)
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local poisFolder = if generated ~= nil then generated:FindFirstChild(MAP.POI_RUNTIME_FOLDER_NAME) else nil
	if poisFolder == nil or not poisFolder:IsA("Folder") then
		return
	end
	for _, child in poisFolder:GetChildren() do
		if child:IsA("Model") then
			local requiredLevel = child:GetAttribute("RequiredGeneratorLevel")
			if type(requiredLevel) == "number" and requiredLevel <= revealLevel then
				setPOIBandReady(child, true)
			end
		end
	end
end

return table.freeze(POIRuntimePublisher)
