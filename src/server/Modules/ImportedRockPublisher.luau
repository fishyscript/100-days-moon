--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local FogOfWarConfig = require(ReplicatedStorage.Shared.Config.FogOfWarConfig)

type RockAsset = Model | MeshPart
type SurfaceSampler = {
	GetSurfaceHeight: (self: SurfaceSampler, x: number, z: number) -> number?,
	GetSurfaceNormal: (self: SurfaceSampler, x: number, z: number, sampleDistance: number?) -> Vector3,
	GetMaterial: (self: SurfaceSampler, x: number, z: number) -> Enum.Material,
}

export type Registry = {
	assetsByCategory: { [string]: { RockAsset } },
	assetCount: number,
	invalidAssetCount: number,
	categoryCounts: { [string]: number },
	sourceSignature: string,
}

export type DecorationPlacement = {
	placementMode: "Surface" | "Chamber",
	x: number,
	y: number?,
	z: number,
	normal: Vector3?,
	yawRadians: number,
	scale: number,
	variantIndex: number,
	rockCategory: string?,
	assemblyType: string?,
	assemblyRole: string?,
}

export type DecorationCluster = {
	id: string,
	assetFamily: string,
	formationId: string?,
	caveId: string?,
	revealLevel: number,
	sectorId: string,
	collisionClass: string,
	placements: { DecorationPlacement },
}

export type PublishRequest = {
	parent: Instance,
	revealLevel: number,
	manifestDigest: string,
	worldSeed: number,
	clusters: { DecorationCluster },
	registry: Registry,
	sampler: SurfaceSampler,
	-- Flat ground: surface placements this returns true for are left out (walking paths kept clear).
	skipSurfacePlacement: ((x: number, z: number) -> boolean)?,
}

export type BudgetPreflightRequest = {
	worldSeed: number,
	clusters: { DecorationCluster },
	registry: Registry,
}

export type BudgetPreflightReport = {
	maximumPublishedInstanceCount: number,
	maximumPublishedPartCount: number,
}

export type RejectedRockPlacement = {
	id: string,
	reason: "MissingCategory" | "MissingSurface" | "VisualEnvelope" | "Overlap",
	x: number,
	z: number,
	y: number?,
	radiusStuds: number?,
}

export type PublishReport = {
	revealLevel: number,
	reused: boolean,
	placedCount: number,
	placedCountByCategory: { [string]: number },
	partCount: number,
	skippedMissingCategoryCount: number,
	visualEnvelopeRejectedCount: number,
	overlapRejectedCount: number,
	surfaceRejectedCount: number,
	rejectedPlacements: { RejectedRockPlacement },
	seconds: number,
}

type OccupiedEntry = {
	position: Vector2,
	radius: number,
	visualRadius: number,
	clusterId: string,
	requiredCore: boolean,
	categoryId: string,
}

type SpatialGrid = { [number]: { [number]: { OccupiedEntry } } }

local ImportedRockPublisher = {}

local ROCK_CONFIG: any = DecorCatalog.ROCK_ASSETS
local ROOT_NAME = "ImportedRocks"
local OWNED_ATTRIBUTE = "ImportedRockPublisherOwned"
local COMPLETE_ATTRIBUTE = "ImportedRockPublicationComplete"
local REJECTION_RECORDS_ATTRIBUTE = "RejectedRockPlacementsJson"
local REJECTION_RECORD_SCHEMA_ATTRIBUTE = "RejectionRecordSchemaVersion"
local REJECTION_RECORD_SCHEMA_VERSION = 1
local EPSILON = 1e-5

local function getCategoryCountAttribute(categoryId: string): string
	return `PlacedCategory_{categoryId}`
end

local function getLevelFolderName(revealLevel: number): string
	return `Level_{string.format("%02d", revealLevel)}`
end

local function hashUnit(key: string): number
	local hash = 2_166_136_261
	for index = 1, #key do
		hash = bit32.bxor(hash, string.byte(key, index))
		hash = (hash * 16_777_619) % 4_294_967_296
	end
	return (hash % 1_000_003) / 1_000_002
end

local function normalizeSourceScale(source: RockAsset, clone: RockAsset, scaleMultiplier: number)
	if clone:IsA("Model") then
		local sourceScale = if source:IsA("Model") then source:GetScale() else 1
		clone:ScaleTo(sourceScale * scaleMultiplier)
	else
		local sourceMesh = source :: MeshPart
		clone.Size = sourceMesh.Size * scaleMultiplier
		local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = sourceMesh.PivotOffset:GetComponents()
		clone.PivotOffset = CFrame.new(
			x * scaleMultiplier,
			y * scaleMultiplier,
			z * scaleMultiplier,
			r00,
			r01,
			r02,
			r10,
			r11,
			r12,
			r20,
			r21,
			r22
		)
	end
end

local function chooseAsset(categoryId: string, family: string, key: string, registry: Registry): RockAsset
	local assets = registry.assetsByCategory[categoryId]
	local unit = hashUnit(`{key}:asset`)
	for _, preferred in ROCK_CONFIG.FAMILY_MATERIAL_PREFERENCES[family] or {} do
		local count = 0
		for _, asset in assets do
			if
				asset:GetAttribute(ROCK_CONFIG.SHARED_MATERIAL_ATTRIBUTE) == true
				and asset:GetAttribute(ROCK_CONFIG.MATERIAL_FAMILY_ATTRIBUTE) == preferred
			then
				count += 1
			end
		end
		if count > 0 then
			local remaining = math.min(count, math.floor(unit * count) + 1)
			for _, asset in assets do
				if
					asset:GetAttribute(ROCK_CONFIG.SHARED_MATERIAL_ATTRIBUTE) == true
					and asset:GetAttribute(ROCK_CONFIG.MATERIAL_FAMILY_ATTRIBUTE) == preferred
				then
					remaining -= 1
					if remaining == 0 then
						return asset
					end
				end
			end
		end
	end
	local index = math.min(#assets, math.floor(unit * #assets) + 1)
	return assets[index]
end

local function pivotRoot(root: RockAsset, target: CFrame)
	root:PivotTo(target)
end

local function getRootPivot(root: RockAsset): CFrame
	return root:GetPivot()
end

local function getBoundingBox(root: RockAsset): (CFrame, Vector3)
	if root:IsA("Model") then
		return root:GetBoundingBox()
	end
	return root.CFrame, root.Size
end

local function getWorldVerticalHalfExtent(boundsCFrame: CFrame, boundsSize: Vector3): number
	local halfSize = boundsSize * 0.5
	return math.abs(boundsCFrame.RightVector.Y) * halfSize.X
		+ math.abs(boundsCFrame.UpVector.Y) * halfSize.Y
		+ math.abs(boundsCFrame.LookVector.Y) * halfSize.Z
end

local function getHorizontalBoundsRadius(boundsCFrame: CFrame, boundsSize: Vector3, anchor: Vector2): number
	local halfSize = boundsSize * 0.5
	local maximumRadius = 0
	for xSign = -1, 1, 2 do
		for ySign = -1, 1, 2 do
			for zSign = -1, 1, 2 do
				local corner = boundsCFrame:PointToWorldSpace(
					Vector3.new(halfSize.X * xSign, halfSize.Y * ySign, halfSize.Z * zSign)
				)
				local xOffset = corner.X - anchor.X
				local zOffset = corner.Z - anchor.Y
				maximumRadius = math.max(maximumRadius, math.sqrt(xOffset * xOffset + zOffset * zOffset))
			end
		end
	end
	return maximumRadius
end

local function collectBaseParts(root: RockAsset): { BasePart }
	local parts: { BasePart } = {}
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function getPublishedPartCount(source: RockAsset, categoryId: string): number
	local partCount = #collectBaseParts(source)
	local category = ROCK_CONFIG.CATEGORIES[categoryId]
	local collision = DecorCatalog.COLLISION_CLASSES[category.collisionClass]
	if collision.usesSimpleCollider then
		partCount += 1
	end
	return partCount
end

function ImportedRockPublisher.PreflightBudget(request: BudgetPreflightRequest): BudgetPreflightReport
	local instanceCount = 0
	local partCount = 0
	for _, cluster in request.clusters do
		if ROCK_CONFIG.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily] == nil then
			continue
		end
		local familyDefinition = DecorCatalog.FAMILIES[cluster.assetFamily]
		if #cluster.placements < 1 or #cluster.placements > familyDefinition.cluster.maximumCount then
			error(`[ImportedRockPublisher] Cluster {cluster.id} has an invalid family placement count`, 2)
		end
		for placementIndex, placement in cluster.placements do
			if placement.placementMode ~= "Surface" then
				continue
			end
			local categoryId = placement.rockCategory
			local categoryAssets = if type(categoryId) == "string"
				then request.registry.assetsByCategory[categoryId]
				else nil
			if type(categoryAssets) ~= "table" or #categoryAssets == 0 then
				continue
			end
			local resolvedCategoryId = categoryId :: string
			local key = `{request.worldSeed}:{cluster.id}:{placementIndex}`
			local source = chooseAsset(resolvedCategoryId, cluster.assetFamily, key, request.registry)
			local publishedPartCount = getPublishedPartCount(source, resolvedCategoryId)
			if publishedPartCount > familyDefinition.primitivePartBudget then
				error(
					`[ImportedRockPublisher] Source {source.Name} publishes {publishedPartCount} parts for {cluster.assetFamily}, above its {familyDefinition.primitivePartBudget}-part placement budget`,
					2
				)
			end
			instanceCount += 1
			partCount += publishedPartCount
		end
	end
	if instanceCount > ROCK_CONFIG.MAXIMUM_GENERATED_INSTANCES then
		error(
			`[ImportedRockPublisher] Preflight instance budget exceeded: {instanceCount} > {ROCK_CONFIG.MAXIMUM_GENERATED_INSTANCES}`,
			2
		)
	end
	if partCount > ROCK_CONFIG.MAXIMUM_GENERATED_PARTS then
		error(
			`[ImportedRockPublisher] Preflight part budget exceeded: {partCount} > {ROCK_CONFIG.MAXIMUM_GENERATED_PARTS}`,
			2
		)
	end
	return table.freeze({
		maximumPublishedInstanceCount = instanceCount,
		maximumPublishedPartCount = partCount,
	})
end

local function getVisualHorizontalFootprintRadius(root: RockAsset, anchor: Vector2): number
	local maximumRadius = 0
	for _, part in collectBaseParts(root) do
		if part:IsA("MeshPart") and part.Transparency < 1 then
			maximumRadius = math.max(maximumRadius, getHorizontalBoundsRadius(part.CFrame, part.Size, anchor))
		end
	end
	return maximumRadius
end

local function getPaletteName(material: Enum.Material): string
	if material == Enum.Material.Slate then
		return "Slate"
	elseif material == Enum.Material.Basalt or material == Enum.Material.CrackedLava then
		return "Basalt"
	end
	return "Rock"
end

local function scaledColor(color: Color3, multiplier: number): Color3
	return Color3.new(
		math.clamp(color.R * multiplier, 0, 1),
		math.clamp(color.G * multiplier, 0, 1),
		math.clamp(color.B * multiplier, 0, 1)
	)
end

local function configureClone(root: RockAsset, categoryId: string, paletteName: string, key: string): number
	local category = ROCK_CONFIG.CATEGORIES[categoryId]
	local collision = DecorCatalog.COLLISION_CLASSES[category.collisionClass]
	local brightnessRange = ROCK_CONFIG.BRIGHTNESS_MULTIPLIER
	local brightness = brightnessRange.minimum
		+ (brightnessRange.maximum - brightnessRange.minimum) * hashUnit(`{key}:brightness`)
	local tint = if root:GetAttribute(ROCK_CONFIG.SHARED_MATERIAL_ATTRIBUTE) == true
		then ROCK_CONFIG.SHARED_MATERIAL_COLOR
		else scaledColor(ROCK_CONFIG.PALETTE[paletteName], brightness)
	local partCount = 0
	for _, part in collectBaseParts(root) do
		partCount += 1
		part.Anchored = true
		part.CanTouch = false
		if part:IsA("MeshPart") then
			-- CollisionFidelity is PluginSecurity at runtime. Keep the authored mesh
			-- visual-only and use at most one inexpensive proxy for substantial rocks.
			part.CanCollide = false
			part.CanQuery = false
			if category.collisionClass == "None" then
				part.CastShadow = math.max(part.Size.X, part.Size.Y, part.Size.Z) > 3
			end
			part.Color = tint
			for _, child in part:GetChildren() do
				if child:IsA("SurfaceAppearance") then
					child.Color = tint
				end
			end
		else
			-- Invisible helper parts are allowed in imported models, but never become
			-- generated collision or visible primitive geometry.
			part.Transparency = 1
			part.CanCollide = false
			part.CanQuery = false
			part.CastShadow = false
		end
	end
	if collision.usesSimpleCollider then
		local boundsCFrame, boundsSize = getBoundingBox(root)
		local sizeRatio = collision.colliderSizeRatio
		local colliderSize = Vector3.new(
			boundsSize.X * sizeRatio,
			math.max(boundsSize.Y * sizeRatio, collision.minimumCoverHeightStuds or 0),
			boundsSize.Z * sizeRatio
		)
		local collider = Instance.new("Part")
		collider.Name = "GeneratedRockCollisionProxy"
		collider.Size = colliderSize
		collider.CFrame = boundsCFrame * CFrame.new(0, -(boundsSize.Y - colliderSize.Y) * 0.5, 0)
		collider.Transparency = 1
		collider.Anchored = true
		collider.CanCollide = collision.colliderCanCollide
		collider.CanTouch = collision.colliderCanTouch
		collider.CanQuery = collision.colliderCanQuery
		collider.CastShadow = false
		collider:SetAttribute("GeneratedRockCollisionProxy", true)
		CollectionService:AddTag(collider, "GeneratedRockCollisionProxy")
		collider.Parent = root
		partCount += 1
	end
	return partCount
end

local function makeAlignedCFrame(
	position: Vector3,
	surfaceNormal: Vector3,
	yaw: number,
	ratio: number,
	maxTilt: number
): CFrame
	local normalized = if surfaceNormal.Magnitude > EPSILON then surfaceNormal.Unit else Vector3.yAxis
	if normalized.Y < 0 then
		normalized = -normalized
	end
	local up = Vector3.yAxis:Lerp(normalized, math.clamp(ratio, 0, 1)).Unit
	local tilt = math.acos(math.clamp(up:Dot(Vector3.yAxis), -1, 1))
	local maximumTilt = math.rad(maxTilt)
	if tilt > maximumTilt and tilt > EPSILON then
		up = Vector3.yAxis:Lerp(up, maximumTilt / tilt).Unit
	end
	local look = CFrame.Angles(0, yaw, 0).LookVector
	look -= up * look:Dot(up)
	if look.Magnitude <= EPSILON then
		look = Vector3.zAxis:Cross(up)
	end
	return CFrame.lookAt(position, position + look.Unit, up)
end

local function getCell(value: number): number
	return math.floor(value / ROCK_CONFIG.SPATIAL_HASH_CELL_SIZE_STUDS)
end

local function isRequiredCorePlacement(placement: DecorationPlacement, ordinal: number): boolean
	local assemblyType = placement.assemblyType
	if assemblyType == "SightlineFormation" then
		return ROCK_CONFIG.ASSEMBLIES.REQUIRED_CORE_ROLES.SightlineFormation[placement.assemblyRole] == true
	end
	local recipe = ROCK_CONFIG.ASSEMBLIES.DEFINITIONS[assemblyType]
	return type(recipe) == "table" and type(recipe[ordinal]) == "table" and recipe[ordinal].requiredCore == true
end

local function overlaps(
	grid: SpatialGrid,
	position: Vector2,
	radius: number,
	visualRadius: number,
	clusterId: string,
	requiredCore: boolean,
	categoryId: string
): boolean
	local controlledRadius = visualRadius * ROCK_CONFIG.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO
	local cellRadius =
		math.max(1, math.ceil(math.max(radius, controlledRadius) / ROCK_CONFIG.SPATIAL_HASH_CELL_SIZE_STUDS))
	local cellX = getCell(position.X)
	local cellZ = getCell(position.Y)
	for x = cellX - cellRadius, cellX + cellRadius do
		local column = grid[x]
		if column == nil then
			continue
		end
		for z = cellZ - cellRadius, cellZ + cellRadius do
			for _, entry in column[z] or {} do
				local distance = (entry.position - position).Magnitude
				local sharesRequiredCore = requiredCore and entry.requiredCore and entry.clusterId == clusterId
				local sharesCrossClusterLooseCore = requiredCore
					and entry.requiredCore
					and entry.clusterId ~= clusterId
					and string.sub(categoryId, 1, 6) == "Loose_"
					and string.sub(entry.categoryId, 1, 6) == "Loose_"
				local minimumDistance = if sharesRequiredCore
					then ROCK_CONFIG.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO * (entry.visualRadius + visualRadius)
					elseif
						sharesCrossClusterLooseCore
					then ROCK_CONFIG.ASSEMBLIES.CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO
						* (entry.visualRadius + visualRadius)
					else entry.radius + radius
				if distance < minimumDistance then
					return true
				end
			end
		end
	end
	return false
end

local function addOccupied(grid: SpatialGrid, entry: OccupiedEntry)
	local gridRadius =
		math.max(entry.radius, entry.visualRadius * ROCK_CONFIG.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO)
	local minimumCellX = getCell(entry.position.X - gridRadius)
	local maximumCellX = getCell(entry.position.X + gridRadius)
	local minimumCellZ = getCell(entry.position.Y - gridRadius)
	local maximumCellZ = getCell(entry.position.Y + gridRadius)
	for cellX = minimumCellX, maximumCellX do
		local column = grid[cellX]
		if column == nil then
			column = {}
			grid[cellX] = column
		end
		for cellZ = minimumCellZ, maximumCellZ do
			local entries = column[cellZ]
			if entries == nil then
				entries = {}
				column[cellZ] = entries
			end
			table.insert(entries, entry)
		end
	end
end

local function getExistingTotals(parent: Instance, replacedName: string): (number, number)
	local instances = 0
	local parts = 0
	for _, folder in parent:GetChildren() do
		if folder.Name == replacedName or folder:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			continue
		end
		local placedCount = folder:GetAttribute("PlacedCount")
		local partCount = folder:GetAttribute("PartCount")
		if type(placedCount) == "number" then
			instances += placedCount
		end
		if type(partCount) == "number" then
			parts += partCount
		end
	end
	return instances, parts
end

local function readNumberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function readPlacedCountByCategory(instance: Instance): { [string]: number }
	local result: { [string]: number } = {}
	for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
		result[categoryId] = readNumberAttribute(instance, getCategoryCountAttribute(categoryId))
	end
	return table.freeze(result)
end

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function encodeRejectedPlacements(rejections: { RejectedRockPlacement }): string
	return HttpService:JSONEncode(rejections)
end

local function decodeRejectedPlacements(instance: Instance): { RejectedRockPlacement }
	local encoded = instance:GetAttribute(REJECTION_RECORDS_ATTRIBUTE)
	if type(encoded) ~= "string" then
		error(`[ImportedRockPublisher] {instance:GetFullName()} is missing persisted rejection records`, 3)
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(encoded :: string)
	end)
	if not ok or type(decoded) ~= "table" then
		error(`[ImportedRockPublisher] {instance:GetFullName()} has invalid persisted rejection records`, 3)
	end
	local result: { RejectedRockPlacement } = {}
	for index, raw in decoded :: { any } do
		if
			type(raw) ~= "table"
			or type(raw.id) ~= "string"
			or raw.id == ""
			or not table.find({ "MissingCategory", "MissingSurface", "VisualEnvelope", "Overlap" }, raw.reason)
			or type(raw.x) ~= "number"
			or not isFinite(raw.x)
			or type(raw.z) ~= "number"
			or not isFinite(raw.z)
			or (raw.y ~= nil and (type(raw.y) ~= "number" or not isFinite(raw.y)))
			or (
				raw.radiusStuds ~= nil
				and (type(raw.radiusStuds) ~= "number" or not isFinite(raw.radiusStuds) or raw.radiusStuds <= 0)
			)
		then
			error(`[ImportedRockPublisher] Persisted rejection record {index} is invalid`, 3)
		end
		table.insert(result, {
			id = raw.id,
			reason = raw.reason,
			x = raw.x,
			z = raw.z,
			y = raw.y,
			radiusStuds = raw.radiusStuds,
		})
	end
	return table.freeze(result)
end

local function seedGridFromExistingLevels(parent: Instance, replacedName: string, grid: SpatialGrid)
	for _, levelFolder in parent:GetChildren() do
		if levelFolder.Name == replacedName or levelFolder:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			continue
		end
		for _, clusterFolder in levelFolder:GetChildren() do
			for _, rock in clusterFolder:GetChildren() do
				local x = rock:GetAttribute("PlacementX")
				local z = rock:GetAttribute("PlacementZ")
				local radius = rock:GetAttribute("RockFootprintRadius")
				local visualRadius = rock:GetAttribute("RockVisualFootprintRadius")
				local clusterId = rock:GetAttribute("DecorationClusterId")
				local requiredCore = rock:GetAttribute("RockAssemblyRequiredCore")
				local categoryId = rock:GetAttribute("RockCategory")
				if type(x) == "number" and type(z) == "number" and type(radius) == "number" and radius > 0 then
					addOccupied(grid, {
						position = Vector2.new(x, z),
						radius = radius,
						visualRadius = if type(visualRadius) == "number" and visualRadius > 0
							then visualRadius
							else radius,
						clusterId = if type(clusterId) == "string" then clusterId else "",
						requiredCore = requiredCore == true,
						categoryId = if type(categoryId) == "string" then categoryId else "",
					})
				end
			end
		end
	end
end

local function updateRootMetrics(root: Instance, registry: Registry)
	local placedCount = 0
	local partCount = 0
	local skippedMissingCategoryCount = 0
	local visualEnvelopeRejectedCount = 0
	local overlapRejectedCount = 0
	local surfaceRejectedCount = 0
	local placedCountByCategory: { [string]: number } = {}
	for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
		placedCountByCategory[categoryId] = 0
		root:SetAttribute(`SourceCategory_{categoryId}`, registry.categoryCounts[categoryId] or 0)
	end
	for _, child in root:GetChildren() do
		if child:GetAttribute(OWNED_ATTRIBUTE) ~= true or child:GetAttribute(COMPLETE_ATTRIBUTE) ~= true then
			continue
		end
		placedCount += readNumberAttribute(child, "PlacedCount")
		partCount += readNumberAttribute(child, "PartCount")
		skippedMissingCategoryCount += readNumberAttribute(child, "SkippedMissingCategoryCount")
		visualEnvelopeRejectedCount += readNumberAttribute(child, "VisualEnvelopeRejectedCount")
		overlapRejectedCount += readNumberAttribute(child, "OverlapRejectedCount")
		surfaceRejectedCount += readNumberAttribute(child, "SurfaceRejectedCount")
		for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
			placedCountByCategory[categoryId] += readNumberAttribute(child, getCategoryCountAttribute(categoryId))
		end
	end
	root:SetAttribute("SourceAssetCount", registry.assetCount)
	root:SetAttribute("InvalidSourceAssetCount", registry.invalidAssetCount)
	root:SetAttribute("SourceSignature", registry.sourceSignature)
	root:SetAttribute("PlacedCount", placedCount)
	root:SetAttribute("PartCount", partCount)
	root:SetAttribute("SkippedMissingCategoryCount", skippedMissingCategoryCount)
	root:SetAttribute("VisualEnvelopeRejectedCount", visualEnvelopeRejectedCount)
	root:SetAttribute("OverlapRejectedCount", overlapRejectedCount)
	root:SetAttribute("SurfaceRejectedCount", surfaceRejectedCount)
	for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
		root:SetAttribute(getCategoryCountAttribute(categoryId), placedCountByCategory[categoryId])
	end
end

function ImportedRockPublisher.PublishLevel(request: PublishRequest): PublishReport
	local startedAt = os.clock()
	local levelName = getLevelFolderName(request.revealLevel)
	local existing = request.parent:FindFirstChild(levelName)
	if existing ~= nil then
		if existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			error(`[ImportedRockPublisher] Refusing to replace unowned {existing:GetFullName()}`, 2)
		elseif
			existing:GetAttribute(COMPLETE_ATTRIBUTE) == true
			and existing:GetAttribute("ManifestDigest") == request.manifestDigest
			and existing:GetAttribute("SourceSignature") == request.registry.sourceSignature
			and existing:GetAttribute(REJECTION_RECORD_SCHEMA_ATTRIBUTE) == REJECTION_RECORD_SCHEMA_VERSION
		then
			updateRootMetrics(request.parent, request.registry)
			return {
				revealLevel = request.revealLevel,
				reused = true,
				placedCount = readNumberAttribute(existing, "PlacedCount"),
				placedCountByCategory = readPlacedCountByCategory(existing),
				partCount = readNumberAttribute(existing, "PartCount"),
				skippedMissingCategoryCount = readNumberAttribute(existing, "SkippedMissingCategoryCount"),
				visualEnvelopeRejectedCount = readNumberAttribute(existing, "VisualEnvelopeRejectedCount"),
				overlapRejectedCount = readNumberAttribute(existing, "OverlapRejectedCount"),
				surfaceRejectedCount = readNumberAttribute(existing, "SurfaceRejectedCount"),
				rejectedPlacements = decodeRejectedPlacements(existing),
				seconds = os.clock() - startedAt,
			}
		end
	end

	local priorInstances, priorParts = getExistingTotals(request.parent, levelName)
	local staging = Instance.new("Folder")
	staging.Name = levelName
	staging:SetAttribute(OWNED_ATTRIBUTE, true)
	staging:SetAttribute("ManifestDigest", request.manifestDigest)
	staging:SetAttribute("SourceSignature", request.registry.sourceSignature)
	staging:SetAttribute("RevealLevel", request.revealLevel)
	local grid: SpatialGrid = {}
	seedGridFromExistingLevels(request.parent, levelName, grid)
	local placedCount = 0
	local partCount = 0
	local skippedMissingCategoryCount = 0
	local visualEnvelopeRejectedCount = 0
	local overlapRejectedCount = 0
	local surfaceRejectedCount = 0
	local clearPathSkippedCount = 0
	local rejectedPlacements: { RejectedRockPlacement } = {}
	local placedCountByCategory: { [string]: number } = {}
	for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
		placedCountByCategory[categoryId] = 0
	end

	local clusters = table.clone(request.clusters)
	table.sort(clusters, function(first, second)
		local firstIsSightline = first.placements[1] ~= nil and first.placements[1].assemblyType == "SightlineFormation"
		local secondIsSightline = second.placements[1] ~= nil
			and second.placements[1].assemblyType == "SightlineFormation"
		if firstIsSightline ~= secondIsSightline then
			return firstIsSightline
		end
		return first.id < second.id
	end)
	local clusterFolders: { [string]: Folder } = {}
	local ok, failure = xpcall(function()
		-- Required cores publish globally before any optional placement so an
		-- earlier cluster's visual filler cannot suppress a later semantic core.
		for _, requiredCorePass in { true, false } do
			for _, cluster in clusters do
				local familyDefinition = DecorCatalog.FAMILIES[cluster.assetFamily]
				if
					familyDefinition ~= nil
					and (#cluster.placements < 1 or #cluster.placements > familyDefinition.cluster.maximumCount)
				then
					error(`[ImportedRockPublisher] Cluster {cluster.id} has an invalid family placement count`, 2)
				end
				if
					cluster.revealLevel ~= request.revealLevel
					or ROCK_CONFIG.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily] == nil
				then
					continue
				end
				local clusterFolder = clusterFolders[cluster.id]
				if clusterFolder == nil then
					clusterFolder = Instance.new("Folder")
					clusterFolder.Name = cluster.id
					clusterFolder:SetAttribute("DecorationClusterId", cluster.id)
					clusterFolder:SetAttribute("DecorFamily", cluster.assetFamily)
					clusterFolder.Parent = staging
					clusterFolders[cluster.id] = clusterFolder
				end
				local placementIndices: { number } = table.create(#cluster.placements)
				for placementIndex in cluster.placements do
					table.insert(placementIndices, placementIndex)
				end
				table.sort(placementIndices, function(first, second)
					local firstPlacement = cluster.placements[first]
					local secondPlacement = cluster.placements[second]
					local firstRole = firstPlacement.assemblyRole
					local secondRole = secondPlacement.assemblyRole
					if firstRole == "Landmark" and secondRole ~= "Landmark" then
						return true
					elseif secondRole == "Landmark" and firstRole ~= "Landmark" then
						return false
					end
					local firstRequiredCore = isRequiredCorePlacement(firstPlacement, first)
					local secondRequiredCore = isRequiredCorePlacement(secondPlacement, second)
					if firstRequiredCore ~= secondRequiredCore then
						return firstRequiredCore
					end
					return first < second
				end)
				for _, placementIndex in placementIndices do
					local placement = cluster.placements[placementIndex]
					if
						placement.placementMode ~= "Surface"
						or isRequiredCorePlacement(placement, placementIndex) ~= requiredCorePass
					then
						continue
					end
					local skipSurfacePlacement = request.skipSurfacePlacement
					if skipSurfacePlacement ~= nil and skipSurfacePlacement(placement.x, placement.z) then
						clearPathSkippedCount += 1
						continue
					end
					local key = `{request.worldSeed}:{cluster.id}:{placementIndex}`
					local rejectionId = `L{string.format("%02d", request.revealLevel)}:{cluster.id}:{string.format(
						"%03d",
						placementIndex
					)}`
					local categoryId = placement.rockCategory
					local category = if type(categoryId) == "string" then ROCK_CONFIG.CATEGORIES[categoryId] else nil
					local categoryAssets = if type(categoryId) == "string"
						then request.registry.assetsByCategory[categoryId]
						else nil
					if category == nil or type(categoryAssets) ~= "table" or #categoryAssets == 0 then
						warn(
							`[ImportedRockPublisher] Skipping {cluster.id} placement {placementIndex}: exact rock category {tostring(
								categoryId
							)} is unavailable`
						)
						skippedMissingCategoryCount += 1
						table.insert(rejectedPlacements, {
							id = rejectionId,
							reason = "MissingCategory",
							x = placement.x,
							z = placement.z,
						})
						continue
					end
					local resolvedCategoryId = categoryId :: string
					local source = chooseAsset(resolvedCategoryId, cluster.assetFamily, key, request.registry)
					local clone = source:Clone()
					local requestedScale = placement.scale
					-- Shared PBR UVs are baked at twelve studs per tile. Size variation
					-- comes from authored variants rather than stretching those UVs.
					local appliedScale = if source:GetAttribute(ROCK_CONFIG.SHARED_MATERIAL_ATTRIBUTE) == true
						then ROCK_CONFIG.SHARED_MATERIAL_SCALE
						else math.clamp(requestedScale, category.scale.minimum, category.scale.maximum)
					normalizeSourceScale(source, clone, appliedScale)
					local point = Vector2.new(placement.x, placement.z)
					local surfaceY = request.sampler:GetSurfaceHeight(placement.x, placement.z)
					if surfaceY == nil then
						clone:Destroy()
						surfaceRejectedCount += 1
						table.insert(rejectedPlacements, {
							id = rejectionId,
							reason = "MissingSurface",
							x = placement.x,
							z = placement.z,
						})
						continue
					end
					local normal = request.sampler:GetSurfaceNormal(placement.x, placement.z, nil)
					local baseCFrame = makeAlignedCFrame(
						Vector3.new(placement.x, surfaceY, placement.z),
						normal,
						placement.yawRadians,
						category.normalAlignmentRatio,
						category.maximumTiltDegrees
					)
					pivotRoot(clone, baseCFrame)
					local boundsCFrame, boundsSize = getBoundingBox(clone)
					local visualFootprintRadius = getVisualHorizontalFootprintRadius(clone, point)
					if visualFootprintRadius > category.maximumPlacementFootprintRadiusStuds + EPSILON then
						clone:Destroy()
						visualEnvelopeRejectedCount += 1
						table.insert(rejectedPlacements, {
							id = rejectionId,
							reason = "VisualEnvelope",
							x = placement.x,
							z = placement.z,
							y = surfaceY,
							radiusStuds = visualFootprintRadius,
						})
						continue
					end
					local footprintRadius = getHorizontalBoundsRadius(boundsCFrame, boundsSize, point)
						* category.minimumSeparationRatio
					local requiredCore = isRequiredCorePlacement(placement, placementIndex)
					if
						overlaps(
							grid,
							point,
							footprintRadius,
							visualFootprintRadius,
							cluster.id,
							requiredCore,
							resolvedCategoryId
						)
					then
						clone:Destroy()
						overlapRejectedCount += 1
						table.insert(rejectedPlacements, {
							id = rejectionId,
							reason = "Overlap",
							x = placement.x,
							z = placement.z,
							y = surfaceY,
							radiusStuds = footprintRadius,
						})
						continue
					end
					local burialRange = category.burialRatio
					local burialRatio = burialRange.minimum
						+ (burialRange.maximum - burialRange.minimum) * hashUnit(`{key}:burial`)
					local verticalHalfExtent = getWorldVerticalHalfExtent(boundsCFrame, boundsSize)
					local bottomY = boundsCFrame.Position.Y - verticalHalfExtent
					local verticalOffset = surfaceY - bottomY - verticalHalfExtent * 2 * burialRatio
					pivotRoot(clone, getRootPivot(clone) + Vector3.new(0, verticalOffset, 0))
					local paletteName = getPaletteName(request.sampler:GetMaterial(placement.x, placement.z))
					local clonePartCount = configureClone(clone, resolvedCategoryId, paletteName, key)
					if
						priorInstances + placedCount + 1 > ROCK_CONFIG.MAXIMUM_GENERATED_INSTANCES
						or priorParts + partCount + clonePartCount > ROCK_CONFIG.MAXIMUM_GENERATED_PARTS
					then
						clone:Destroy()
						error("[ImportedRockPublisher] Imported rock budget exceeded", 2)
					end
					clone.Name = `{cluster.id}_{string.format("%02d", placementIndex)}`
					clone:SetAttribute("GeneratedEnvironmentAsset", true)
					clone:SetAttribute("SourceAssetName", source.Name)
					clone:SetAttribute("RockCategory", resolvedCategoryId)
					clone:SetAttribute("RockAssemblyType", placement.assemblyType)
					clone:SetAttribute("RockAssemblyRole", placement.assemblyRole)
					clone:SetAttribute("RockAssemblyRequiredCore", requiredCore)
					clone:SetAttribute("DecorationPlacementIndex", placementIndex)
					clone:SetAttribute("GenerationSeed", request.worldSeed)
					clone:SetAttribute("TerrainRegionType", paletteName)
					clone:SetAttribute("DecorationClusterId", cluster.id)
					clone:SetAttribute("DecorFamily", cluster.assetFamily)
					clone:SetAttribute("FormationId", cluster.formationId)
					clone:SetAttribute("RequiredGeneratorLevel", cluster.revealLevel)
					clone:SetAttribute("SectorId", cluster.sectorId)
					clone:SetAttribute("PlacementX", placement.x)
					clone:SetAttribute("PlacementZ", placement.z)
					clone:SetAttribute("RockFootprintRadius", footprintRadius)
					clone:SetAttribute("RockVisualFootprintRadius", visualFootprintRadius)
					clone:SetAttribute("RequestedScale", requestedScale)
					clone:SetAttribute("AppliedScale", appliedScale)
					clone:SetAttribute("BurialRatio", burialRatio)
					CollectionService:AddTag(clone, "GeneratedRock")
					if string.sub(resolvedCategoryId, 1, 10) == "Formation_" then
						CollectionService:AddTag(clone, "GeneratedFormation")
					else
						CollectionService:AddTag(clone, "GeneratedLooseRock")
					end
					-- Fog of war keeps manifest landmarks readable (docs/specs/day-night-fog-chunks.md).
					if placement.assemblyRole == "Landmark" then
						CollectionService:AddTag(clone, FogOfWarConfig.LANDMARK_TAG)
					end
					clone.Parent = clusterFolder
					addOccupied(grid, {
						position = point,
						radius = footprintRadius,
						visualRadius = visualFootprintRadius,
						clusterId = cluster.id,
						requiredCore = requiredCore,
						categoryId = resolvedCategoryId,
					})
					placedCount += 1
					placedCountByCategory[resolvedCategoryId] += 1
					partCount += clonePartCount
				end
			end
		end
		for _, clusterFolder in clusterFolders do
			if #clusterFolder:GetChildren() == 0 then
				clusterFolder:Destroy()
			end
		end
	end, debug.traceback)
	if not ok then
		staging:Destroy()
		error(failure, 2)
	end

	staging:SetAttribute("PlacedCount", placedCount)
	staging:SetAttribute("PartCount", partCount)
	staging:SetAttribute("SkippedMissingCategoryCount", skippedMissingCategoryCount)
	staging:SetAttribute("VisualEnvelopeRejectedCount", visualEnvelopeRejectedCount)
	staging:SetAttribute("OverlapRejectedCount", overlapRejectedCount)
	staging:SetAttribute("SurfaceRejectedCount", surfaceRejectedCount)
	staging:SetAttribute("ClearPathSkippedCount", clearPathSkippedCount)
	staging:SetAttribute(REJECTION_RECORD_SCHEMA_ATTRIBUTE, REJECTION_RECORD_SCHEMA_VERSION)
	staging:SetAttribute(REJECTION_RECORDS_ATTRIBUTE, encodeRejectedPlacements(rejectedPlacements))
	for _, categoryId in ROCK_CONFIG.CATEGORY_ORDER do
		staging:SetAttribute(getCategoryCountAttribute(categoryId), placedCountByCategory[categoryId])
	end
	staging:SetAttribute(COMPLETE_ATTRIBUTE, true)
	if existing ~= nil then
		existing:Destroy()
	end
	staging.Parent = request.parent
	updateRootMetrics(request.parent, request.registry)
	return {
		revealLevel = request.revealLevel,
		reused = false,
		placedCount = placedCount,
		placedCountByCategory = table.freeze(placedCountByCategory),
		partCount = partCount,
		skippedMissingCategoryCount = skippedMissingCategoryCount,
		visualEnvelopeRejectedCount = visualEnvelopeRejectedCount,
		overlapRejectedCount = overlapRejectedCount,
		surfaceRejectedCount = surfaceRejectedCount,
		rejectedPlacements = table.freeze(rejectedPlacements),
		seconds = os.clock() - startedAt,
	}
end

function ImportedRockPublisher.GetOrCreateRoot(parent: Instance): Folder
	local existing = parent:FindFirstChild(ROOT_NAME)
	if existing ~= nil then
		if not existing:IsA("Folder") or existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			error(`[ImportedRockPublisher] Refusing to reuse unowned {existing:GetFullName()}`, 2)
		end
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = ROOT_NAME
	folder:SetAttribute(OWNED_ATTRIBUTE, true)
	folder.Parent = parent
	return folder
end

return table.freeze(ImportedRockPublisher)
