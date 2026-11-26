--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)

export type DecorationPlacement = {
	placementMode: "Surface" | "Chamber",
	x: number,
	y: number?,
	z: number,
	normal: Vector3?,
	yawRadians: number,
	scale: number,
	variantIndex: number,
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

export type SurfaceSampler = {
	GetSurfaceHeight: (self: SurfaceSampler, x: number, z: number) -> number?,
	GetSurfaceNormal: (self: SurfaceSampler, x: number, z: number, sampleDistance: number?) -> Vector3,
}

export type BudgetConfig = {
	TARGET_MAXIMUM_PARTS: number,
	HARD_MAXIMUM_PARTS: number,
	BUDGET_WARNING_RATIO: number,
}

export type PublishRequest = {
	parent: Instance,
	revealLevel: number,
	manifestDigest: string,
	clusters: { DecorationCluster },
	templatesByName: { [string]: Model },
	sampler: SurfaceSampler,
	budgets: BudgetConfig?,
	maximumInstances: number?,
	-- Flat ground: surface placements this returns true for are left out (walking paths kept clear).
	skipSurfacePlacement: ((x: number, z: number) -> boolean)?,
}

export type PublishReport = {
	revealLevel: number,
	reused: boolean,
	clusterCount: number,
	decorationInstanceCount: number,
	decorationPartCount: number,
	terrainStampCount: number,
	totalPublishedInstanceCount: number,
	totalPublishedPartCount: number,
	budgetWarning: boolean,
	seconds: number,
}

local WorldDecorationPublisher = {}

local OWNED_ATTRIBUTE = "WorldDecorationOwned"
local PUBLISHED_ATTRIBUTE = "WorldDecorationPublished"
local EPSILON = 1e-5

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function requireFinite(value: number, path: string)
	if not isFinite(value) then
		error(`[WorldDecorationPublisher] {path} must be finite`, 3)
	end
end

local function requirePositiveInteger(value: number, path: string)
	if not isFinite(value) or value < 1 or value % 1 ~= 0 then
		error(`[WorldDecorationPublisher] {path} must be a positive integer`, 3)
	end
end

local function getLevelFolderName(revealLevel: number): string
	return `Level_{string.format("%02d", revealLevel)}`
end

local function countBaseParts(root: Instance): number
	local count = if root:IsA("BasePart") then 1 else 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local function countPublishedInstances(root: Instance): number
	local count = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("DecorInstanceId") ~= nil then
			count += 1
		end
	end
	return count
end

local function getExistingTotals(parent: Instance, replacedLevelName: string): (number, number, { [string]: number })
	local instanceCount = 0
	local partCount = 0
	local familyParts: { [string]: number } = {}
	for _, child in parent:GetChildren() do
		if child.Name ~= replacedLevelName and child:GetAttribute(OWNED_ATTRIBUTE) == true then
			instanceCount += countPublishedInstances(child)
			partCount += countBaseParts(child)
			for _, descendant in child:GetDescendants() do
				if descendant:IsA("Model") then
					local familyId = descendant:GetAttribute("DecorFamily")
					if type(familyId) == "string" then
						familyParts[familyId] = (familyParts[familyId] or 0) + countBaseParts(descendant)
					end
				end
			end
		end
	end
	return instanceCount, partCount, familyParts
end

local function deterministicUnit(key: string): number
	local hash = 2_166_136_261
	for index = 1, #key do
		hash = bit32.bxor(hash, string.byte(key, index))
		hash = (hash * 16_777_619) % 4_294_967_296
	end
	return (hash % 1_000_003) / 1_000_002
end

local function getPlacementCFrame(
	position: Vector3,
	surfaceNormal: Vector3,
	yawRadians: number,
	normalAlignmentRatio: number,
	maximumTiltDegrees: number
): CFrame
	local normalized = if surfaceNormal.Magnitude > EPSILON then surfaceNormal.Unit else Vector3.yAxis
	if normalized.Y < 0 then
		normalized = -normalized
	end
	local blended = Vector3.yAxis:Lerp(normalized, math.clamp(normalAlignmentRatio, 0, 1))
	local up = if blended.Magnitude > EPSILON then blended.Unit else Vector3.yAxis
	local tilt = math.acos(math.clamp(up:Dot(Vector3.yAxis), -1, 1))
	local maximumTilt = math.rad(math.clamp(maximumTiltDegrees, 0, 89))
	if tilt > maximumTilt and tilt > EPSILON then
		local ratio = maximumTilt / tilt
		up = Vector3.yAxis:Lerp(up, ratio).Unit
	end

	local yawLook = CFrame.Angles(0, yawRadians, 0).LookVector
	local look = yawLook - up * yawLook:Dot(up)
	if look.Magnitude <= EPSILON then
		look = Vector3.zAxis:Cross(up)
	end
	return CFrame.lookAt(position, position + look.Unit, up)
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[WorldDecorationPublisher] Missing Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function validateNoBehavior(template: Model)
	if not template.Archivable then
		error(`[WorldDecorationPublisher] Template {template:GetFullName()} must be Archivable`, 3)
	end
	for _, descendant in template:GetDescendants() do
		if not descendant.Archivable then
			error(`[WorldDecorationPublisher] {descendant:GetFullName()} must be Archivable`, 3)
		elseif
			descendant:IsA("LuaSourceContainer")
			or descendant:IsA("ProximityPrompt")
			or descendant:IsA("ClickDetector")
		then
			error(`[WorldDecorationPublisher] Decor templates cannot contain behavior: {descendant:GetFullName()}`, 3)
		end
	end
end

local function validatePlacementRoot(part: BasePart)
	if
		not part.Anchored
		or part.Transparency < 1
		or part.CanCollide
		or part.CanTouch
		or part.CanQuery
		or part.CastShadow
	then
		error(
			`[WorldDecorationPublisher] PlacementRoot {part:GetFullName()} must be anchored, invisible, noninteractive, and shadowless`,
			3
		)
	end
	local pivotOffset = part.PivotOffset
	if
		pivotOffset.Position.Magnitude > EPSILON
		or pivotOffset.RightVector:Dot(Vector3.xAxis) < 1 - EPSILON
		or pivotOffset.UpVector:Dot(Vector3.yAxis) < 1 - EPSILON
		or pivotOffset.LookVector:Dot(-Vector3.zAxis) < 1 - EPSILON
	then
		error(`[WorldDecorationPublisher] PlacementRoot {part:GetFullName()} must have an identity PivotOffset`, 3)
	end
end

local function validateTemplate(
	template: Model,
	expectedTemplateName: string,
	expectedFamily: string,
	expectedCollisionClass: string,
	maximumPartCount: number
)
	validateNoBehavior(template)
	if template.Name ~= expectedTemplateName then
		error(`[WorldDecorationPublisher] Expected template {expectedTemplateName}, got {template:GetFullName()}`, 3)
	end
	if math.abs(template:GetScale() - 1) > EPSILON then
		error(`[WorldDecorationPublisher] {template:GetFullName()} must use canonical Model scale 1`, 3)
	end
	local placementRoot = template:FindFirstChild("PlacementRoot")
	if placementRoot == nil or not placementRoot:IsA("BasePart") then
		error(`[WorldDecorationPublisher] {template:GetFullName()} must contain a direct PlacementRoot BasePart`, 3)
	elseif template.PrimaryPart ~= placementRoot then
		error(`[WorldDecorationPublisher] {template:GetFullName()} must use PlacementRoot as PrimaryPart`, 3)
	end
	validatePlacementRoot(placementRoot :: BasePart)
	local familyAttribute = template:GetAttribute("DecorFamily")
	if familyAttribute ~= expectedFamily then
		error(
			`[WorldDecorationPublisher] {template:GetFullName()}.DecorFamily must be {expectedFamily}, got {tostring(
				familyAttribute
			)}`,
			3
		)
	end
	if template:GetAttribute("CollisionClass") ~= expectedCollisionClass then
		error(`[WorldDecorationPublisher] {template:GetFullName()}.CollisionClass must be {expectedCollisionClass}`, 3)
	end
	if template:GetAttribute("GroundPivotSchemaVersion") ~= 1 then
		error(`[WorldDecorationPublisher] {template:GetFullName()}.GroundPivotSchemaVersion must equal 1`, 3)
	end
	local visuals = expectFolder(template, "Visuals")
	local collision = expectFolder(template, "Collision")
	local visualPartCount = countBaseParts(visuals)
	local collisionPartCount = countBaseParts(collision)
	if visualPartCount < 1 then
		error(`[WorldDecorationPublisher] Physical template {template:GetFullName()} has no visual BaseParts`, 3)
	end
	if expectedCollisionClass == "None" then
		if collisionPartCount ~= 0 then
			error(
				`[WorldDecorationPublisher] {template:GetFullName()} collision class None requires an empty Collision folder`,
				3
			)
		end
	elseif collisionPartCount ~= 1 then
		error(
			`[WorldDecorationPublisher] {template:GetFullName()} collision class {expectedCollisionClass} requires exactly one simple collider`,
			3
		)
	end
	for _, descendant in template:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= placementRoot then
			if not descendant:IsDescendantOf(visuals) and not descendant:IsDescendantOf(collision) then
				error(
					`[WorldDecorationPublisher] BasePart {descendant:GetFullName()} must be inside Visuals or Collision`,
					3
				)
			end
		end
	end
	local runtimePartCount = countBaseParts(template) - 1
	if runtimePartCount > maximumPartCount then
		error(
			`[WorldDecorationPublisher] {template:GetFullName()} uses {runtimePartCount} parts; {expectedFamily} permits {maximumPartCount}`,
			3
		)
	end
end

local function getColliderLocalCFrame(spec: DecorCatalog.ColliderSpec, scale: number): CFrame
	local rotation = spec.rotationDegrees or { 0, 0, 0 }
	return CFrame.new(spec.position[1] * scale, spec.position[2] * scale, spec.position[3] * scale)
		* CFrame.Angles(math.rad(rotation[1]), math.rad(rotation[2]), math.rad(rotation[3]))
end

-- Height of the box's highest corner above its PlacementRoot, along the copy's up axis.
local function getColliderTopStuds(localCFrame: CFrame, size: Vector3): number
	local top = -math.huge
	for _, x in { -0.5, 0.5 } do
		for _, y in { -0.5, 0.5 } do
			for _, z in { -0.5, 0.5 } do
				top = math.max(top, localCFrame:PointToWorldSpace(size * Vector3.new(x, y, z)).Y)
			end
		end
	end
	return top
end

-- Adds the configured invisible box to a placed copy of a visual-only template. Returns whether
-- it was kept: tiny copies and boxes buried almost to the top stay walk-through.
local function addGeneratedCollider(
	clone: Model,
	collision: Folder,
	collisionClass: string,
	spec: DecorCatalog.ColliderSpec,
	scale: number,
	sinkDepth: number
): boolean
	local classDefinition = (DecorCatalog.COLLISION_CLASSES :: any)[collisionClass]
	if classDefinition == nil or classDefinition.usesSimpleCollider ~= true then
		return false
	end
	local localCFrame = getColliderLocalCFrame(spec, scale)
	local size = Vector3.new(spec.size[1], spec.size[2], spec.size[3]) * scale
	if
		getColliderTopStuds(localCFrame, size) - sinkDepth
		< DecorCatalog.PLACEMENT.MINIMUM_COLLIDER_EXPOSED_HEIGHT_STUDS
	then
		return false
	end
	local collider = Instance.new("Part")
	collider.Name = "GeneratedDecorCollider"
	collider.Size = size
	collider.CFrame = clone:GetPivot() * localCFrame
	collider.Anchored = true
	collider.Transparency = 1
	collider.CanCollide = classDefinition.colliderCanCollide
	collider.CanTouch = classDefinition.colliderCanTouch
	collider.CanQuery = classDefinition.colliderCanQuery
	collider.CastShadow = false
	collider.Parent = collision
	return true
end

-- Returns the copy's BasePart count and whether it collides. `templateCollisionClass` is what the
-- template declares (DecorCatalog.GetTemplateCollisionClass): "None" means a visual-only template,
-- which collides only through `generatedCollider` and is walk-through without one, whatever the
-- family's collisionClass.
local function configureRuntimeClone(
	clone: Model,
	collisionClass: string,
	templateCollisionClass: string,
	generatedCollider: DecorCatalog.ColliderSpec?,
	appliedScale: number,
	sinkDepth: number
): (number, boolean)
	local visuals = expectFolder(clone, "Visuals")
	local collision = expectFolder(clone, "Collision")
	local _, boundsSize = clone:GetBoundingBox()
	local tiny = math.max(boundsSize.X, boundsSize.Y, boundsSize.Z) <= DecorCatalog.PLACEMENT.TINY_PROP_MAX_AXIS_STUDS
	local collides = false

	for _, descendant in visuals:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			if tiny then
				descendant.CastShadow = false
			end
		end
	end

	if templateCollisionClass == "None" then
		-- Visual-only template (validated: empty Collision folder).
		for _, descendant in collision:GetChildren() do
			descendant:Destroy()
		end
		if generatedCollider ~= nil and not tiny then
			collides =
				addGeneratedCollider(clone, collision, collisionClass, generatedCollider, appliedScale, sinkDepth)
		end
	elseif collisionClass == "None" or tiny then
		for _, descendant in collision:GetChildren() do
			descendant:Destroy()
		end
	else
		collides = true
		local colliderCount = 0
		for _, descendant in collision:GetDescendants() do
			if descendant:IsA("BasePart") then
				colliderCount += 1
				descendant.Anchored = true
				descendant.Transparency = 1
				descendant.CanCollide = true
				descendant.CanTouch = false
				descendant.CanQuery = true
				descendant.CastShadow = false
			end
		end
		if colliderCount ~= 1 then
			error(
				`[WorldDecorationPublisher] {clone.Name} collision class {collisionClass} requires exactly one simple collider`,
				3
			)
		end
	end

	local placementRoot = clone:FindFirstChild("PlacementRoot")
	if placementRoot ~= nil then
		placementRoot:Destroy()
	end
	return countBaseParts(clone), collides
end

local function validateRequest(request: PublishRequest, budgets: BudgetConfig, maximumInstances: number)
	requirePositiveInteger(request.revealLevel, "revealLevel")
	if request.manifestDigest == "" then
		error("[WorldDecorationPublisher] manifestDigest must not be empty", 3)
	end
	requirePositiveInteger(budgets.TARGET_MAXIMUM_PARTS, "budgets.TARGET_MAXIMUM_PARTS")
	requirePositiveInteger(budgets.HARD_MAXIMUM_PARTS, "budgets.HARD_MAXIMUM_PARTS")
	if budgets.TARGET_MAXIMUM_PARTS > budgets.HARD_MAXIMUM_PARTS then
		error("[WorldDecorationPublisher] Target part budget cannot exceed the hard part budget", 3)
	elseif
		not isFinite(budgets.BUDGET_WARNING_RATIO)
		or budgets.BUDGET_WARNING_RATIO <= 0
		or budgets.BUDGET_WARNING_RATIO > 1
	then
		error("[WorldDecorationPublisher] BUDGET_WARNING_RATIO must be in (0, 1]", 3)
	end
	requirePositiveInteger(maximumInstances, "maximumInstances")
end

local function readReusedReport(folder: Instance, revealLevel: number, startedAt: number): PublishReport
	return {
		revealLevel = revealLevel,
		reused = true,
		clusterCount = folder:GetAttribute("ClusterCount") :: number,
		decorationInstanceCount = folder:GetAttribute("DecorationInstanceCount") :: number,
		decorationPartCount = folder:GetAttribute("DecorationPartCount") :: number,
		terrainStampCount = folder:GetAttribute("TerrainStampCount") :: number,
		totalPublishedInstanceCount = folder:GetAttribute("TotalPublishedInstanceCount") :: number,
		totalPublishedPartCount = folder:GetAttribute("TotalPublishedPartCount") :: number,
		budgetWarning = folder:GetAttribute("BudgetWarning") == true,
		seconds = os.clock() - startedAt,
	}
end

function WorldDecorationPublisher.ValidateTemplate(
	template: Model,
	expectedTemplateName: string,
	expectedFamily: string,
	expectedCollisionClass: string,
	maximumPartCount: number
)
	validateTemplate(template, expectedTemplateName, expectedFamily, expectedCollisionClass, maximumPartCount)
end

function WorldDecorationPublisher.PublishLevel(request: PublishRequest): PublishReport
	local startedAt = os.clock()
	local budgets: BudgetConfig = request.budgets or (DecorCatalog.BUDGETS :: any)
	local maximumInstances = request.maximumInstances or budgets.HARD_MAXIMUM_PARTS
	validateRequest(request, budgets, maximumInstances)

	local levelName = getLevelFolderName(request.revealLevel)
	local existing = request.parent:FindFirstChild(levelName)
	if existing ~= nil then
		if existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			error(`[WorldDecorationPublisher] Refusing to replace unowned {existing:GetFullName()}`, 2)
		elseif
			existing:GetAttribute(PUBLISHED_ATTRIBUTE) == true
			and existing:GetAttribute("ManifestDigest") == request.manifestDigest
		then
			return readReusedReport(existing, request.revealLevel, startedAt)
		end
	end

	local existingInstances, existingParts, existingFamilyParts = getExistingTotals(request.parent, levelName)
	local staging = Instance.new("Folder")
	staging.Name = levelName
	staging:SetAttribute(OWNED_ATTRIBUTE, true)
	staging:SetAttribute("ManifestDigest", request.manifestDigest)
	staging:SetAttribute("RevealLevel", request.revealLevel)

	local clusters = table.clone(request.clusters)
	table.sort(clusters, function(first, second)
		return first.id < second.id
	end)
	local claimedClusterIds: { [string]: boolean } = {}
	local levelInstanceCount = 0
	local levelPartCount = 0
	local terrainStampCount = 0
	local levelClusterCount = 0
	local levelFamilyParts: { [string]: number } = {}

	local ok, failure = xpcall(function()
		for _, cluster in clusters do
			if cluster.revealLevel ~= request.revealLevel then
				continue
			end
			if cluster.id == "" or claimedClusterIds[cluster.id] then
				error(`[WorldDecorationPublisher] Duplicate or empty cluster ID {cluster.id}`, 2)
			end
			claimedClusterIds[cluster.id] = true
			levelClusterCount += 1

			local family = (DecorCatalog.FAMILIES :: any)[cluster.assetFamily]
			if family == nil then
				error(`[WorldDecorationPublisher] Cluster {cluster.id} uses unknown family {cluster.assetFamily}`, 2)
			elseif (DecorCatalog.COLLISION_CLASSES :: any)[cluster.collisionClass] == nil then
				error(
					`[WorldDecorationPublisher] Cluster {cluster.id} uses unknown collision class {cluster.collisionClass}`,
					2
				)
			end
			if cluster.sectorId == "" then
				error(`[WorldDecorationPublisher] Cluster {cluster.id} must name a sector`, 2)
			elseif #cluster.placements < 1 or #cluster.placements > family.cluster.maximumCount then
				error(
					`[WorldDecorationPublisher] Cluster {cluster.id} placement count {#cluster.placements} is outside the publishable 1-{family.cluster.maximumCount} range`,
					2
				)
			end
			if family.primitivePartBudget == 0 then
				terrainStampCount += #cluster.placements
				continue
			end

			local clusterFolder = Instance.new("Folder")
			clusterFolder.Name = cluster.id
			clusterFolder:SetAttribute("DecorationClusterId", cluster.id)
			clusterFolder:SetAttribute("DecorFamily", cluster.assetFamily)
			clusterFolder:SetAttribute("FormationId", cluster.formationId)
			clusterFolder:SetAttribute("SectorId", cluster.sectorId)
			clusterFolder.Parent = staging

			for placementIndex, placement in cluster.placements do
				requireFinite(placement.x, `{cluster.id}.placements[{placementIndex}].x`)
				requireFinite(placement.z, `{cluster.id}.placements[{placementIndex}].z`)
				local skipSurfacePlacement = request.skipSurfacePlacement
				if
					placement.placementMode == "Surface"
					and skipSurfacePlacement ~= nil
					and skipSurfacePlacement(placement.x, placement.z)
				then
					continue
				end
				requireFinite(placement.yawRadians, `{cluster.id}.placements[{placementIndex}].yawRadians`)
				requireFinite(placement.scale, `{cluster.id}.placements[{placementIndex}].scale`)
				if placement.scale <= 0 then
					error(
						`[WorldDecorationPublisher] {cluster.id} placement {placementIndex} scale must be positive`,
						2
					)
				elseif placement.variantIndex < 1 or placement.variantIndex % 1 ~= 0 then
					error(
						`[WorldDecorationPublisher] {cluster.id} placement {placementIndex} variantIndex must be a positive integer`,
						2
					)
				end
				local appliedScale =
					math.clamp(placement.scale, family.cluster.scale.minimum, family.cluster.scale.maximum)
				local templateCount = #family.templateNames
				if templateCount < 1 then
					error(
						`[WorldDecorationPublisher] Physical family {cluster.assetFamily} has no configured templates`,
						2
					)
				end
				local normalizedVariantIndex = 1 + ((placement.variantIndex - 1) % templateCount)
				local templateName = family.templateNames[normalizedVariantIndex]
				if templateName == nil then
					error(
						`[WorldDecorationPublisher] {cluster.id} family {cluster.assetFamily} has no template for normalized variant {normalizedVariantIndex}`,
						2
					)
				end
				local template: Model? = request.templatesByName[templateName]
				if template == nil then
					error(`[WorldDecorationPublisher] Missing template {templateName} for cluster {cluster.id}`, 2)
				end
				local templateCollisionClass = DecorCatalog.GetTemplateCollisionClass(cluster.assetFamily)
				validateTemplate(
					template,
					templateName,
					cluster.assetFamily,
					templateCollisionClass,
					family.primitivePartBudget
				)

				local sinkRange = family.cluster.sinkDepthStuds
				local sinkDepth = 0
				local targetPosition: Vector3
				local surfaceNormal: Vector3
				if placement.placementMode == "Chamber" then
					if cluster.caveId == nil or placement.y == nil or placement.normal == nil then
						error(
							`[WorldDecorationPublisher] Chamber placement {cluster.id}:{placementIndex} lacks a 3D anchor`,
							2
						)
					end
					targetPosition = Vector3.new(placement.x, placement.y, placement.z)
					surfaceNormal = placement.normal
				elseif placement.placementMode == "Surface" then
					local surfaceY = request.sampler:GetSurfaceHeight(placement.x, placement.z)
					if surfaceY == nil then
						error(
							`[WorldDecorationPublisher] No supporting Terrain surface at ({placement.x}, {placement.z}) for {cluster.id}`,
							2
						)
					end
					surfaceNormal = request.sampler:GetSurfaceNormal(placement.x, placement.z, nil)
					local sinkUnit = deterministicUnit(`{cluster.id}:{placementIndex}:sink`)
					sinkDepth = sinkRange.minimum + (sinkRange.maximum - sinkRange.minimum) * sinkUnit
					targetPosition = Vector3.new(placement.x, surfaceY - sinkDepth, placement.z)
				else
					error(`[WorldDecorationPublisher] Unknown placement mode for {cluster.id}:{placementIndex}`, 2)
				end
				local targetCFrame = getPlacementCFrame(
					targetPosition,
					surfaceNormal,
					placement.yawRadians,
					family.cluster.normalAlignmentRatio,
					DecorCatalog.PLACEMENT.MAXIMUM_NORMAL_TILT_DEGREES
				)

				local clone = template:Clone()
				clone.Name = `{cluster.id}_{string.format("%02d", placementIndex)}`
				clone:ScaleTo(appliedScale)
				clone:PivotTo(targetCFrame)
				local clonePartCount, collides = configureRuntimeClone(
					clone,
					cluster.collisionClass,
					templateCollisionClass,
					DecorCatalog.GetGeneratedCollider(cluster.assetFamily, templateName),
					appliedScale,
					sinkDepth
				)
				clone:SetAttribute("DecorInstanceId", `{cluster.id}:{placementIndex}`)
				clone:SetAttribute("DecorationClusterId", cluster.id)
				clone:SetAttribute("DecorFamily", cluster.assetFamily)
				clone:SetAttribute("FormationId", cluster.formationId)
				clone:SetAttribute("CaveId", cluster.caveId)
				clone:SetAttribute("RequiredGeneratorLevel", cluster.revealLevel)
				clone:SetAttribute("SectorId", cluster.sectorId)
				clone:SetAttribute("CollisionClass", if collides then cluster.collisionClass else "None")
				clone:SetAttribute("TemplateName", templateName)
				clone:SetAttribute("RequestedScale", placement.scale)
				clone:SetAttribute("AppliedScale", appliedScale)
				clone:SetAttribute("RequestedVariantIndex", placement.variantIndex)
				clone:SetAttribute("AppliedVariantIndex", normalizedVariantIndex)
				clone:SetAttribute("SinkDepthStuds", sinkDepth)
				clone:SetAttribute("PlacementMode", placement.placementMode)
				clone.Parent = clusterFolder

				levelInstanceCount += 1
				levelPartCount += clonePartCount
				levelFamilyParts[cluster.assetFamily] = (levelFamilyParts[cluster.assetFamily] or 0) + clonePartCount
				if existingInstances + levelInstanceCount > maximumInstances then
					error(
						`[WorldDecorationPublisher] Instance budget exceeded: {existingInstances + levelInstanceCount} > {maximumInstances}`,
						2
					)
				elseif existingParts + levelPartCount > budgets.HARD_MAXIMUM_PARTS then
					error(
						`[WorldDecorationPublisher] Hard part budget exceeded: {existingParts + levelPartCount} > {budgets.HARD_MAXIMUM_PARTS}`,
						2
					)
				end
				local familyMapParts = (existingFamilyParts[cluster.assetFamily] or 0)
					+ (levelFamilyParts[cluster.assetFamily] or 0)
				if familyMapParts > family.maximumMapParts then
					error(
						`[WorldDecorationPublisher] {cluster.assetFamily} part budget exceeded: {familyMapParts} > {family.maximumMapParts}`,
						2
					)
				end
			end
		end
	end, debug.traceback)
	if not ok then
		staging:Destroy()
		error(failure, 2)
	end

	local totalInstances = existingInstances + levelInstanceCount
	local totalParts = existingParts + levelPartCount
	local budgetWarning = totalParts >= budgets.TARGET_MAXIMUM_PARTS * budgets.BUDGET_WARNING_RATIO
	staging:SetAttribute("ClusterCount", levelClusterCount)
	staging:SetAttribute("DecorationInstanceCount", levelInstanceCount)
	staging:SetAttribute("DecorationPartCount", levelPartCount)
	staging:SetAttribute("TerrainStampCount", terrainStampCount)
	staging:SetAttribute("TotalPublishedInstanceCount", totalInstances)
	staging:SetAttribute("TotalPublishedPartCount", totalParts)
	staging:SetAttribute("BudgetWarning", budgetWarning)
	staging:SetAttribute(PUBLISHED_ATTRIBUTE, true)
	if existing ~= nil then
		existing:Destroy()
	end
	staging.Parent = request.parent

	if budgetWarning then
		warn(
			`[WorldDecorationPublisher] Published {totalParts}/{budgets.HARD_MAXIMUM_PARTS} decor parts; target ceiling is {budgets.TARGET_MAXIMUM_PARTS}`
		)
	end
	return {
		revealLevel = request.revealLevel,
		reused = false,
		clusterCount = levelClusterCount,
		decorationInstanceCount = levelInstanceCount,
		decorationPartCount = levelPartCount,
		terrainStampCount = terrainStampCount,
		totalPublishedInstanceCount = totalInstances,
		totalPublishedPartCount = totalParts,
		budgetWarning = budgetWarning,
		seconds = os.clock() - startedAt,
	}
end

function WorldDecorationPublisher.CleanupLevel(parent: Instance, revealLevel: number)
	requirePositiveInteger(revealLevel, "revealLevel")
	local existing = parent:FindFirstChild(getLevelFolderName(revealLevel))
	if existing == nil then
		return
	elseif existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
		error(`[WorldDecorationPublisher] Refusing to remove unowned {existing:GetFullName()}`, 2)
	end
	existing:Destroy()
end

function WorldDecorationPublisher.CleanupAll(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:GetAttribute(OWNED_ATTRIBUTE) == true then
			child:Destroy()
		end
	end
end

return table.freeze(WorldDecorationPublisher)
