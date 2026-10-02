--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local MapGenerationConfig = require(ReplicatedStorage.Shared.Config.MapGenerationConfig)
local RegionCatalog = require(ReplicatedStorage.Shared.Config.RegionCatalog)
local ShieldBoundaryTerrain = require(ReplicatedStorage.Shared.Modules.ShieldBoundaryTerrain)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local MapGenerationTypes = require(script.Parent.MapGenerationTypes)

export type CategoryName =
	"FormationBounds"
	| "FormationIds"
	| "RevealLevels"
	| "Sectors"
	| "ResourceSockets"
	| "GuaranteedDeposits"
	| "BonusDeposits"
	| "POISockets"
	| "RaidRouteCores"
	| "SlopeViolations"
	| "CaveCarveVolumes"
	| "DecorationClusters"
	| "ShieldBoundaryBands"
	| "ShieldBoundaryPasses"
	| "POIExclusionZones"
	| "RockPlacementBounds"
	| "RejectedRockPlacements"
	| "TerrainRegionTypes"
	| "PlayableBoundary"
	| "LevelReadiness"

export type FormationSocket = MapGenerationTypes.FormationSocket
export type POISocket = MapGenerationTypes.POISocket
export type FormationEntry = MapGenerationTypes.FormationEntry
export type SectorDefinition = MapGenerationTypes.SectorDefinition
export type ResourceEntry = MapGenerationTypes.ResourceEntry
export type RaidRoutePoint = MapGenerationTypes.RaidRoutePoint
export type RaidRoute = MapGenerationTypes.RaidRoute
export type CaveCarveOperation = MapGenerationTypes.CaveCarveOperation
export type CaveManifestEntry = MapGenerationTypes.CaveManifestEntry
export type DecorationPlacement = MapGenerationTypes.DecorationPlacement
export type DecorationCluster = MapGenerationTypes.DecorationCluster
export type DiagnosticManifest = MapGenerationTypes.WorldManifest

export type SurfaceSampler = {
	GetSurfaceHeight: (self: SurfaceSampler, x: number, z: number) -> number?,
	GetMaterial: (self: SurfaceSampler, x: number, z: number) -> Enum.Material,
}

export type RejectedRockPlacement = {
	id: string,
	reason: string,
	x: number,
	z: number,
	y: number?,
	radiusStuds: number?,
}

export type LevelReadiness = {
	ready: boolean,
	seconds: number?,
}

export type DiagnosticLimits = {
	maximumParts: number,
	maximumLabels: number,
	maximumRouteSegments: number,
	boundarySegments: number,
	maximumRenderDistanceStuds: number,
}

export type PublishRequest = {
	parent: Instance,
	enabled: boolean?,
	developerAuthorized: boolean?,
	categories: { [string]: boolean }?,
	manifest: DiagnosticManifest,
	sampler: SurfaceSampler,
	playableRadiusStuds: number,
	slopeViolationDegrees: number?,
	levelReadiness: { [number]: LevelReadiness }?,
	rockRoot: Instance?,
	rejectedRockPlacements: { RejectedRockPlacement }?,
	limits: DiagnosticLimits?,
}

export type PublishReport = {
	enabled: boolean,
	reused: boolean,
	partCount: number,
	labelCount: number,
	droppedPartCount: number,
	droppedLabelCount: number,
	categoryCounts: { [string]: number },
	seconds: number,
}

type BuilderState = {
	root: Folder,
	limits: DiagnosticLimits,
	partCount: number,
	labelCount: number,
	droppedPartCount: number,
	droppedLabelCount: number,
	categoryCounts: { [string]: number },
}

type PublishedRock = Model | MeshPart

local WorldDiagnosticsPublisher = {}

local DIAGNOSTICS: any = MapGenerationConfig.DIAGNOSTICS
local ROOT_NAME = "WorldDiagnostics"
local OWNED_ATTRIBUTE = "WorldDiagnosticsOwned"
local COMPLETE_ATTRIBUTE = "WorldDiagnosticsComplete"
local ABSOLUTE_MAXIMUM_PARTS = 512
local ABSOLUTE_MAXIMUM_LABELS = 256
local ABSOLUTE_MAXIMUM_ROUTE_SEGMENTS = 192
local ABSOLUTE_MAXIMUM_BOUNDARY_SEGMENTS = 48
local EPSILON = 1e-5

local DEFAULT_LIMITS: DiagnosticLimits = {
	maximumParts = 320,
	maximumLabels = 128,
	maximumRouteSegments = 96,
	boundarySegments = 24,
	maximumRenderDistanceStuds = DecorCatalog.VFX.DIAGNOSTIC.MAX_RENDER_DISTANCE_STUDS,
}

local ALL_CATEGORIES: { [string]: boolean } = {
	FormationBounds = true,
	FormationIds = true,
	RevealLevels = true,
	Sectors = true,
	ResourceSockets = true,
	GuaranteedDeposits = true,
	BonusDeposits = true,
	POISockets = true,
	RaidRouteCores = true,
	SlopeViolations = true,
	CaveCarveVolumes = true,
	DecorationClusters = true,
	ShieldBoundaryBands = true,
	ShieldBoundaryPasses = true,
	POIExclusionZones = true,
	RockPlacementBounds = true,
	RejectedRockPlacements = true,
	TerrainRegionTypes = true,
	PlayableBoundary = true,
	LevelReadiness = true,
}

local CATEGORY_COLORS: { [string]: Color3 } = {
	FormationBounds = Color3.fromRGB(92, 178, 230),
	Sectors = Color3.fromRGB(148, 116, 224),
	ResourceSockets = Color3.fromRGB(100, 220, 225),
	GuaranteedDeposits = Color3.fromRGB(92, 230, 132),
	BonusDeposits = Color3.fromRGB(231, 190, 79),
	POISockets = Color3.fromRGB(233, 116, 75),
	RaidRouteCores = Color3.fromRGB(238, 84, 84),
	SlopeViolations = Color3.fromRGB(255, 38, 38),
	CaveCarveVolumes = Color3.fromRGB(190, 88, 232),
	DecorationClusters = Color3.fromRGB(147, 160, 170),
	ShieldBoundaryBands = Color3.fromRGB(95, 113, 126),
	ShieldBoundaryPasses = Color3.fromRGB(109, 225, 194),
	POIExclusionZones = Color3.fromRGB(255, 149, 76),
	RockPlacementBounds = Color3.fromRGB(106, 214, 255),
	RejectedRockPlacements = Color3.fromRGB(255, 72, 92),
	TerrainRegionTypes = Color3.fromRGB(211, 218, 226),
	PlayableBoundary = Color3.fromRGB(75, 215, 227),
	LevelReadiness = Color3.fromRGB(236, 236, 236),
}

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function requirePositiveInteger(value: number, path: string)
	if not isFinite(value) or value < 1 or value % 1 ~= 0 then
		error(`[WorldDiagnosticsPublisher] {path} must be a positive integer`, 3)
	end
end

local function validateDiagnosticConfig()
	requirePositiveInteger(DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS, "DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS")
	requirePositiveInteger(
		DIAGNOSTICS.TERRAIN_REGION_RADIAL_SAMPLE_COUNT,
		"DIAGNOSTICS.TERRAIN_REGION_RADIAL_SAMPLE_COUNT"
	)
	requirePositiveInteger(
		DIAGNOSTICS.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT,
		"DIAGNOSTICS.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT"
	)
	if DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS > ABSOLUTE_MAXIMUM_PARTS then
		error("[WorldDiagnosticsPublisher] rejection marker cap exceeds the absolute part cap", 3)
	elseif
		1 + DIAGNOSTICS.TERRAIN_REGION_RADIAL_SAMPLE_COUNT * DIAGNOSTICS.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT
		> ABSOLUTE_MAXIMUM_PARTS
	then
		error("[WorldDiagnosticsPublisher] terrain-region lattice exceeds the absolute part cap", 3)
	elseif
		not isFinite(DIAGNOSTICS.MAXIMUM_REJECTION_RADIUS_STUDS) or DIAGNOSTICS.MAXIMUM_REJECTION_RADIUS_STUDS <= 0
	then
		error("[WorldDiagnosticsPublisher] maximum rejection radius must be positive and finite", 3)
	elseif
		not isFinite(DIAGNOSTICS.TERRAIN_REGION_MARKER_SIZE_STUDS)
		or DIAGNOSTICS.TERRAIN_REGION_MARKER_SIZE_STUDS <= 0
	then
		error("[WorldDiagnosticsPublisher] terrain-region marker size must be positive and finite", 3)
	end
end

local function cloneLimits(raw: DiagnosticLimits?): DiagnosticLimits
	local source = raw or DEFAULT_LIMITS
	local limits = {
		maximumParts = source.maximumParts,
		maximumLabels = source.maximumLabels,
		maximumRouteSegments = source.maximumRouteSegments,
		boundarySegments = source.boundarySegments,
		maximumRenderDistanceStuds = source.maximumRenderDistanceStuds,
	}
	requirePositiveInteger(limits.maximumParts, "limits.maximumParts")
	requirePositiveInteger(limits.maximumLabels, "limits.maximumLabels")
	requirePositiveInteger(limits.maximumRouteSegments, "limits.maximumRouteSegments")
	requirePositiveInteger(limits.boundarySegments, "limits.boundarySegments")
	if not isFinite(limits.maximumRenderDistanceStuds) or limits.maximumRenderDistanceStuds <= 0 then
		error("[WorldDiagnosticsPublisher] limits.maximumRenderDistanceStuds must be positive and finite", 3)
	elseif limits.maximumParts > ABSOLUTE_MAXIMUM_PARTS then
		error(`[WorldDiagnosticsPublisher] maximumParts cannot exceed {ABSOLUTE_MAXIMUM_PARTS}`, 3)
	elseif limits.maximumLabels > ABSOLUTE_MAXIMUM_LABELS then
		error(`[WorldDiagnosticsPublisher] maximumLabels cannot exceed {ABSOLUTE_MAXIMUM_LABELS}`, 3)
	elseif limits.maximumRouteSegments > ABSOLUTE_MAXIMUM_ROUTE_SEGMENTS then
		error(`[WorldDiagnosticsPublisher] maximumRouteSegments cannot exceed {ABSOLUTE_MAXIMUM_ROUTE_SEGMENTS}`, 3)
	elseif limits.boundarySegments > ABSOLUTE_MAXIMUM_BOUNDARY_SEGMENTS then
		error(`[WorldDiagnosticsPublisher] boundarySegments cannot exceed {ABSOLUTE_MAXIMUM_BOUNDARY_SEGMENTS}`, 3)
	end
	return limits
end

local function resolveCategories(raw: { [string]: boolean }?): { [string]: boolean }
	if raw == nil then
		return table.clone(ALL_CATEGORIES)
	end
	local result: { [string]: boolean } = {}
	for name, enabled in raw do
		if enabled then
			if ALL_CATEGORIES[name] ~= true then
				error(`[WorldDiagnosticsPublisher] Unknown diagnostic category {name}`, 3)
			end
			result[name] = true
		end
	end
	return result
end

local function collectPublishedRocks(rockRoot: Instance?): { PublishedRock }
	local rocks: { PublishedRock } = {}
	if rockRoot == nil then
		return rocks
	end
	for _, descendant in rockRoot:GetDescendants() do
		if descendant:GetAttribute("GeneratedEnvironmentAsset") ~= true then
			continue
		elseif descendant:IsA("Model") or descendant:IsA("MeshPart") then
			table.insert(rocks, descendant)
		end
	end
	table.sort(rocks, function(first, second)
		return first:GetFullName() < second:GetFullName()
	end)
	return rocks
end

local function getRockBounds(rock: PublishedRock): (CFrame, Vector3)
	if rock:IsA("Model") then
		return rock:GetBoundingBox()
	end
	return rock.CFrame, rock.Size
end

local function hashTokens(tokens: { string }): string
	local hash = 2_166_136_261
	for _, token in tokens do
		for index = 1, #token do
			hash = bit32.bxor(hash, string.byte(token, index))
			hash = (hash * 16_777_619) % 4_294_967_296
		end
	end
	return string.format("%08x", hash)
end

local function rockRootSignature(rockRoot: Instance?): string
	if rockRoot == nil then
		return "rocks=missing"
	end
	local rocks = collectPublishedRocks(rockRoot)
	local tokens = {
		`rocks={#rocks}:{tostring(rockRoot:GetAttribute("SourceSignature"))}:{tostring(
			rockRoot:GetAttribute("PlacedCount")
		)}`,
	}
	for _, rock in rocks do
		local boundsCFrame, boundsSize = getRockBounds(rock)
		local right = boundsCFrame.RightVector
		local up = boundsCFrame.UpVector
		table.insert(
			tokens,
			string.format(
				"%s:%s:%s:%s:%.3f,%.3f,%.3f:%.3f,%.3f,%.3f:%.4f,%.4f,%.4f:%.4f,%.4f,%.4f",
				rock:GetFullName(),
				tostring(rock:GetAttribute("SourceAssetName")),
				tostring(rock:GetAttribute("RockCategory")),
				tostring(rock:GetAttribute("TerrainRegionType")),
				boundsCFrame.Position.X,
				boundsCFrame.Position.Y,
				boundsCFrame.Position.Z,
				boundsSize.X,
				boundsSize.Y,
				boundsSize.Z,
				right.X,
				right.Y,
				right.Z,
				up.X,
				up.Y,
				up.Z
			)
		)
	end
	return `{tokens[1]}:{hashTokens(tokens)}`
end

local function compareOptionalNumber(first: number?, second: number?): boolean?
	if first == second then
		return nil
	elseif first == nil then
		return true
	elseif second == nil then
		return false
	end
	return first < second
end

local function sortedRejectedPlacements(request: PublishRequest): { RejectedRockPlacement }
	local rejections = table.clone(request.rejectedRockPlacements or {})
	table.sort(rejections, function(first, second)
		if first.id ~= second.id then
			return first.id < second.id
		elseif first.reason ~= second.reason then
			return first.reason < second.reason
		elseif first.x ~= second.x then
			return first.x < second.x
		elseif first.z ~= second.z then
			return first.z < second.z
		end
		local yOrder = compareOptionalNumber(first.y, second.y)
		if yOrder ~= nil then
			return yOrder
		end
		return compareOptionalNumber(first.radiusStuds, second.radiusStuds) == true
	end)
	return rejections
end

local function categoriesSignature(categories: { [string]: boolean }, limits: DiagnosticLimits): string
	local names: { string } = {}
	for name, enabled in categories do
		if enabled then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return table.concat(names, ",")
		.. string.format(
			"|%d|%d|%d|%d|%.2f",
			limits.maximumParts,
			limits.maximumLabels,
			limits.maximumRouteSegments,
			limits.boundarySegments,
			limits.maximumRenderDistanceStuds
		)
end

local function requestSignature(
	request: PublishRequest,
	categories: { [string]: boolean },
	limits: DiagnosticLimits
): string
	local tokens = {
		categoriesSignature(categories, limits),
		string.format("radius=%.3f", request.playableRadiusStuds),
		string.format("slope=%.3f", request.slopeViolationDegrees or 30),
	}
	if categories.LevelReadiness then
		local readiness = request.levelReadiness or {}
		for level = 1, 5 do
			local entry = readiness[level]
			table.insert(
				tokens,
				if entry == nil
					then `{level}:missing`
					else `{level}:{tostring(entry.ready)}:{if entry.seconds == nil
						then "pending"
						else string.format("%.3f", entry.seconds)}`
			)
		end
	end
	if categories.RockPlacementBounds then
		table.insert(tokens, rockRootSignature(request.rockRoot))
	end
	if categories.RejectedRockPlacements then
		local rejections = sortedRejectedPlacements(request)
		table.insert(tokens, `rejections={#rejections}`)
		local rejectionLimit = math.min(#rejections, DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS)
		for index = 1, rejectionLimit do
			local rejection = rejections[index]
			table.insert(
				tokens,
				string.format(
					"%s:%s:%.3f,%.3f,%s,%s",
					rejection.id,
					rejection.reason,
					rejection.x,
					rejection.z,
					if rejection.y == nil then "surface" else string.format("%.3f", rejection.y),
					if rejection.radiusStuds == nil then "default" else string.format("%.3f", rejection.radiusStuds)
				)
			)
		end
	end
	return table.concat(tokens, "|")
end

local function cleanupOwned(parent: Instance)
	local existing = parent:FindFirstChild(ROOT_NAME)
	if existing ~= nil and existing:GetAttribute(OWNED_ATTRIBUTE) == true then
		existing:Destroy()
	end
end

local function makePart(
	state: BuilderState,
	category: string,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	shape: Enum.PartType?
): Part?
	if state.partCount >= state.limits.maximumParts then
		state.droppedPartCount += 1
		return nil
	end
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = math.clamp(transparency, 0, 1)
	part.Shape = shape or Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Locked = true
	part:SetAttribute("DiagnosticCategory", category)
	part.Parent = state.root
	state.partCount += 1
	state.categoryCounts[category] = (state.categoryCounts[category] or 0) + 1
	return part
end

local function addLabel(state: BuilderState, adornee: BasePart?, text: string, color: Color3)
	if adornee == nil then
		return
	elseif state.labelCount >= state.limits.maximumLabels then
		state.droppedLabelCount += 1
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DiagnosticLabel"
	billboard.Adornee = adornee
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = state.limits.maximumRenderDistanceStuds
	billboard.Size = UDim2.fromOffset(220, 44)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, math.max(adornee.Size.Y * 0.5 + 1, 2), 0)
	billboard.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundColor3 = Color3.fromRGB(12, 16, 20)
	label.BackgroundTransparency = 0.22
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamMedium
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.5
	label.TextWrapped = true
	label.Parent = billboard
	state.labelCount += 1
end

local function surfacePosition(sampler: SurfaceSampler, x: number, z: number, offset: number): Vector3
	local height = sampler:GetSurfaceHeight(x, z)
	return Vector3.new(x, (height or 0) + offset, z)
end

local function resourceDiagnosticPosition(request: PublishRequest, resource: ResourceEntry, offset: number): Vector3
	local y = resource.y
	if y == nil then
		return surfacePosition(request.sampler, resource.x, resource.z, offset)
	end
	local normal: Vector3 = resource.normal or Vector3.yAxis
	if normal.Magnitude <= EPSILON then
		normal = Vector3.yAxis
	end
	return Vector3.new(resource.x, y, resource.z) + normal.Unit * offset
end

local function makeLine(
	state: BuilderState,
	category: string,
	name: string,
	first: Vector3,
	second: Vector3,
	width: number,
	color: Color3,
	transparency: number
): Part?
	local delta = second - first
	if delta.Magnitude <= EPSILON then
		return nil
	end
	return makePart(
		state,
		category,
		name,
		Vector3.new(width, width, delta.Magnitude),
		CFrame.lookAt((first + second) * 0.5, second),
		color,
		transparency,
		nil
	)
end

local function publishFormations(state: BuilderState, request: PublishRequest, categories: { [string]: boolean })
	if not categories.FormationBounds and not categories.FormationIds and not categories.RevealLevels then
		return
	end
	for _, formation in request.manifest.formations do
		local surfaceY = request.sampler:GetSurfaceHeight(formation.x, formation.z) or 0
		local height = math.max(formation.height + formation.depth, 2)
		local horizontalX = math.max(formation.length, formation.radius * 2, 4)
		local horizontalZ = math.max(formation.width, formation.radius * 2, 4)
		local part: Part?
		if categories.FormationBounds then
			part = makePart(
				state,
				"FormationBounds",
				`Formation_{formation.id}`,
				Vector3.new(horizontalX, height, horizontalZ),
				CFrame.new(formation.x, surfaceY + (formation.height - formation.depth) * 0.5, formation.z)
					* CFrame.Angles(0, formation.yawRadians, 0),
				CATEGORY_COLORS.FormationBounds,
				DecorCatalog.VFX.DIAGNOSTIC.FORMATION_TRANSPARENCY,
				nil
			)
		else
			part = makePart(
				state,
				if categories.FormationIds then "FormationIds" else "RevealLevels",
				`Formation_{formation.id}`,
				Vector3.one * DecorCatalog.VFX.DIAGNOSTIC.MARKER_SIZE_STUDS,
				CFrame.new(formation.x, surfaceY + 2, formation.z),
				CATEGORY_COLORS.FormationBounds,
				0.15,
				Enum.PartType.Ball
			)
		end
		local labels: { string } = {}
		if categories.FormationIds then
			table.insert(labels, `{formation.id} ({formation.archetype})`)
		end
		if categories.RevealLevels then
			table.insert(labels, `L{formation.revealLevel} / {formation.sectorId}`)
		end
		if #labels > 0 then
			addLabel(state, part, table.concat(labels, "\n"), CATEGORY_COLORS.FormationBounds)
		end
	end
end

local function publishSectors(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.Sectors
	for _, sector in request.manifest.sectors do
		local direction = Vector2.new(math.cos(sector.startAngleRadians), math.sin(sector.startAngleRadians))
		local first = surfacePosition(request.sampler, request.manifest.center.X, request.manifest.center.Y, 1)
		local x = request.manifest.center.X + direction.X * request.playableRadiusStuds
		local z = request.manifest.center.Y + direction.Y * request.playableRadiusStuds
		local second = surfacePosition(request.sampler, x, z, 1)
		local line = makeLine(state, "Sectors", `Sector_{sector.id}`, first, second, 0.2, color, 0.3)
		addLabel(state, line, `{sector.id} / L{sector.dominantRevealLevel}`, color)
	end
end

local function publishResourceSockets(state: BuilderState, request: PublishRequest)
	local markerSize = Vector3.one * DecorCatalog.VFX.DIAGNOSTIC.SOCKET_MARKER_SIZE_STUDS
	for _, formation in request.manifest.formations do
		for _, socket in formation.resourceSockets do
			local part = makePart(
				state,
				"ResourceSockets",
				`ResourceSocket_{socket.id}`,
				markerSize,
				CFrame.new(surfacePosition(request.sampler, socket.x, socket.z, 1)),
				CATEGORY_COLORS.ResourceSockets,
				0.12,
				Enum.PartType.Ball
			)
			addLabel(state, part, `{socket.id}\n{socket.habitat}`, CATEGORY_COLORS.ResourceSockets)
		end
	end
	for _, cave in request.manifest.caves do
		for _, socket in cave.resourceSockets do
			local part = makePart(
				state,
				"ResourceSockets",
				`ResourceSocket_{socket.id}`,
				markerSize,
				CFrame.new(socket.position),
				CATEGORY_COLORS.ResourceSockets,
				0.12,
				Enum.PartType.Ball
			)
			addLabel(state, part, `{socket.id}\n{socket.habitat}`, CATEGORY_COLORS.ResourceSockets)
		end
	end
end

local function publishResources(state: BuilderState, request: PublishRequest, guaranteed: boolean)
	local category = if guaranteed then "GuaranteedDeposits" else "BonusDeposits"
	local color = CATEGORY_COLORS[category]
	for _, resource in request.manifest.resources do
		if resource.guaranteed ~= guaranteed then
			continue
		end
		local part = makePart(
			state,
			category,
			`Deposit_{resource.id}`,
			Vector3.one * DecorCatalog.VFX.DIAGNOSTIC.MARKER_SIZE_STUDS,
			CFrame.new(resourceDiagnosticPosition(request, resource, 1.5)),
			color,
			0.1,
			Enum.PartType.Ball
		)
		addLabel(
			state,
			part,
			`{resource.resourceType} {resource.depositClass}\nyield={resource.yieldUnits} L{resource.revealLevel}`,
			color
		)
	end
end

local function publishPOISockets(state: BuilderState, request: PublishRequest)
	local markerSize = Vector3.one * DecorCatalog.VFX.DIAGNOSTIC.SOCKET_MARKER_SIZE_STUDS
	for _, formation in request.manifest.formations do
		for _, socket in formation.poiSockets do
			local part = makePart(
				state,
				"POISockets",
				`POISocket_{socket.id}`,
				markerSize,
				CFrame.new(surfacePosition(request.sampler, socket.x, socket.z, 1)),
				CATEGORY_COLORS.POISockets,
				0.1,
				Enum.PartType.Ball
			)
			addLabel(state, part, `{socket.id}\n{socket.poiType}`, CATEGORY_COLORS.POISockets)
		end
	end
end

local function publishPOIExclusionZones(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.POIExclusionZones
	local clearanceStuds = DecorCatalog.PLACEMENT.POI_CLEARANCE_STUDS
	for _, poi in request.manifest.pois do
		local surfaceY = request.sampler:GetSurfaceHeight(poi.x, poi.z) or 0
		local footprint = makePart(
			state,
			"POIExclusionZones",
			`POIFootprint_{poi.instanceId}`,
			Vector3.new(poi.footprintSize.X, 0.18, poi.footprintSize.Y),
			CFrame.new(poi.x, surfaceY + 0.32, poi.z) * CFrame.Angles(0, poi.yawRadians, 0),
			color,
			0.68,
			nil
		)
		if footprint ~= nil then
			footprint:SetAttribute("POIInstanceId", poi.instanceId)
			footprint:SetAttribute("POIZoneKind", "OrientedFootprint")
		end

		-- The circle encloses the yawed rectangular footprint before applying the
		-- configured decor clearance, so it is intentionally conservative.
		local exclusionRadius = poi.footprintRadius + clearanceStuds
		local exclusion = makePart(
			state,
			"POIExclusionZones",
			`POIExclusion_{poi.instanceId}`,
			Vector3.new(0.14, exclusionRadius * 2, exclusionRadius * 2),
			CFrame.new(poi.x, surfaceY + 0.18, poi.z) * CFrame.Angles(0, 0, math.pi * 0.5),
			color,
			0.86,
			Enum.PartType.Cylinder
		)
		if exclusion ~= nil then
			exclusion:SetAttribute("POIInstanceId", poi.instanceId)
			exclusion:SetAttribute("POIZoneKind", "ConservativeExclusion")
			exclusion:SetAttribute("POIFootprintRadiusStuds", poi.footprintRadius)
			exclusion:SetAttribute("POIClearanceStuds", clearanceStuds)
			exclusion:SetAttribute("POIExclusionRadiusStuds", exclusionRadius)
		end
		addLabel(state, exclusion or footprint, `{poi.poiId}\nfootprint + {clearanceStuds} stud clearance`, color)
	end
end

local function publishRockPlacementBounds(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.RockPlacementBounds
	for index, rock in collectPublishedRocks(request.rockRoot) do
		local boundsCFrame, boundsSize = getRockBounds(rock)
		local part = makePart(
			state,
			"RockPlacementBounds",
			`RockBounds_{string.format("%03d", index)}_{rock.Name}`,
			boundsSize,
			boundsCFrame,
			color,
			0.82,
			nil
		)
		if part == nil then
			continue
		end
		local sourceName = rock:GetAttribute("SourceAssetName")
		local category = rock:GetAttribute("RockCategory")
		local regionType = rock:GetAttribute("TerrainRegionType")
		part:SetAttribute("ObservedRockName", rock.Name)
		part:SetAttribute("ObservedSourceAssetName", sourceName)
		part:SetAttribute("ObservedRockCategory", category)
		part:SetAttribute("ObservedTerrainRegionType", regionType)
		part:SetAttribute("ObservedPlacementX", rock:GetAttribute("PlacementX"))
		part:SetAttribute("ObservedPlacementZ", rock:GetAttribute("PlacementZ"))
		part:SetAttribute("ObservedFootprintRadiusStuds", rock:GetAttribute("RockFootprintRadius"))
		part:SetAttribute("ObservedVisualFootprintRadiusStuds", rock:GetAttribute("RockVisualFootprintRadius"))
		addLabel(state, part, `{tostring(category)} / {tostring(sourceName)}\nregion={tostring(regionType)}`, color)
	end
end

local function publishRejectedRockPlacements(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.RejectedRockPlacements
	local rejections = sortedRejectedPlacements(request)
	local markerLimit = math.min(#rejections, DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS)
	state.droppedPartCount += #rejections - markerLimit
	for index = 1, markerLimit do
		local rejection = rejections[index]
		if rejection.id == "" or rejection.reason == "" then
			error("[WorldDiagnosticsPublisher] rejected placement id and reason must not be empty", 2)
		elseif not isFinite(rejection.x) or not isFinite(rejection.z) then
			error("[WorldDiagnosticsPublisher] rejected placement coordinates must be finite", 2)
		elseif rejection.y ~= nil and not isFinite(rejection.y) then
			error("[WorldDiagnosticsPublisher] rejected placement height must be finite", 2)
		elseif rejection.radiusStuds ~= nil and (not isFinite(rejection.radiusStuds) or rejection.radiusStuds <= 0) then
			error("[WorldDiagnosticsPublisher] rejected placement radius must be positive and finite", 2)
		end
		local requestedRadius = rejection.radiusStuds or DecorCatalog.VFX.DIAGNOSTIC.MARKER_SIZE_STUDS * 0.5
		local radius = math.min(requestedRadius, DIAGNOSTICS.MAXIMUM_REJECTION_RADIUS_STUDS)
		local supportingY = rejection.y or request.sampler:GetSurfaceHeight(rejection.x, rejection.z)
		if supportingY == nil then
			supportingY = request.sampler:GetSurfaceHeight(request.manifest.center.X, request.manifest.center.Y) or 0
		end
		local y = supportingY + radius
		local part = makePart(
			state,
			"RejectedRockPlacements",
			`RejectedRock_{string.format("%03d", index)}_{rejection.id}`,
			Vector3.one * radius * 2,
			CFrame.new(rejection.x, y, rejection.z),
			color,
			0.08,
			Enum.PartType.Ball
		)
		if part ~= nil then
			part:SetAttribute("RejectedPlacementId", rejection.id)
			part:SetAttribute("RejectionReason", rejection.reason)
			part:SetAttribute("RequestedRadiusStuds", requestedRadius)
			part:SetAttribute("AppliedRadiusStuds", radius)
		end
		addLabel(state, part, `{rejection.id}\n{rejection.reason}`, color)
	end
end

local function getTerrainRegionPresentation(material: Enum.Material): (string, Color3)
	if material == Enum.Material.Slate then
		return "Slate", DecorCatalog.ROCK_ASSETS.PALETTE.Slate
	elseif material == Enum.Material.Basalt or material == Enum.Material.CrackedLava then
		return "Basalt", DecorCatalog.ROCK_ASSETS.PALETTE.Basalt
	end
	return "Rock", DecorCatalog.ROCK_ASSETS.PALETTE.Rock
end

local function getLogicalRegionId(request: PublishRequest, x: number, z: number): string
	local distance = (Vector2.new(x, z) - request.manifest.center).Magnitude
	for revealLevel = 1, #RegionCatalog.ORDER do
		if distance <= WorldGeometry.GetRevealRadius(revealLevel) + EPSILON then
			return RegionCatalog.BY_LEVEL[revealLevel]
		end
	end
	return RegionCatalog.BY_LEVEL[#RegionCatalog.ORDER]
end

local function publishTerrainRegionTypes(state: BuilderState, request: PublishRequest)
	local center = request.manifest.center
	local worldRadius = WorldGeometry.GetRevealRadius(#RegionCatalog.ORDER)
	local radialSampleCount = DIAGNOSTICS.TERRAIN_REGION_RADIAL_SAMPLE_COUNT
	local angularSampleCount = DIAGNOSTICS.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT
	local markerSize = DIAGNOSTICS.TERRAIN_REGION_MARKER_SIZE_STUDS
	local labeledRegionTypes: { [string]: boolean } = {}
	local sampleIndex = 0
	local function publishSample(x: number, z: number)
		sampleIndex += 1
		local material = request.sampler:GetMaterial(x, z)
		local paletteName, color = getTerrainRegionPresentation(material)
		local regionId = getLogicalRegionId(request, x, z)
		local part = makePart(
			state,
			"TerrainRegionTypes",
			`TerrainRegion_{string.format("%03d", sampleIndex)}_{regionId}`,
			Vector3.new(markerSize, 0.16, markerSize),
			CFrame.new(surfacePosition(request.sampler, x, z, 0.22)),
			color,
			0.34,
			nil
		)
		if part ~= nil then
			part:SetAttribute("RegionId", regionId)
			part:SetAttribute("TerrainPaletteName", paletteName)
			part:SetAttribute("SampledTerrainMaterial", material.Name)
		end
		if not labeledRegionTypes[regionId] then
			labeledRegionTypes[regionId] = true
			addLabel(state, part, `{regionId}\n{paletteName} / {material.Name}`, CATEGORY_COLORS.TerrainRegionTypes)
		end
	end

	publishSample(center.X, center.Y)
	for radialIndex = 1, radialSampleCount do
		local radius = worldRadius * radialIndex / radialSampleCount
		local angularOffset = if radialIndex % 2 == 0 then math.pi / angularSampleCount else 0
		for angularIndex = 1, angularSampleCount do
			local angle = ((angularIndex - 1) / angularSampleCount) * math.pi * 2 + angularOffset
			publishSample(center.X + math.cos(angle) * radius, center.Y + math.sin(angle) * radius)
		end
	end
end

local function publishRoutes(state: BuilderState, request: PublishRequest)
	local segmentCount = 0
	for _, route in request.manifest.raidRoutes do
		for index = 1, #route.points - 1 do
			if segmentCount >= state.limits.maximumRouteSegments then
				state.droppedPartCount += (#route.points - 1) - index + 1
				break
			end
			local firstPoint = route.points[index]
			local secondPoint = route.points[index + 1]
			local first = surfacePosition(request.sampler, firstPoint.x, firstPoint.z, 0.35)
			local second = surfacePosition(request.sampler, secondPoint.x, secondPoint.z, 0.35)
			local delta = second - first
			if delta.Magnitude > EPSILON then
				local part = makePart(
					state,
					"RaidRouteCores",
					`{route.id}_{index}`,
					Vector3.new(route.widthStuds, 0.25, delta.Magnitude),
					CFrame.lookAt((first + second) * 0.5, second),
					CATEGORY_COLORS.RaidRouteCores,
					0.82,
					nil
				)
				if index == 1 then
					addLabel(
						state,
						part,
						`{route.id}\nslope={tostring(route.slopeValidated)} / {route.obstructionStatus}`,
						CATEGORY_COLORS.RaidRouteCores
					)
				end
				segmentCount += 1
			end
		end
	end
end

local function publishSlopeViolations(state: BuilderState, request: PublishRequest, maximumSlope: number)
	local color = CATEGORY_COLORS.SlopeViolations
	for _, formation in request.manifest.formations do
		for _, socket in formation.resourceSockets do
			if socket.slopeDegrees > maximumSlope then
				local part = makePart(
					state,
					"SlopeViolations",
					`Slope_{socket.id}`,
					Vector3.one * 2.5,
					CFrame.new(surfacePosition(request.sampler, socket.x, socket.z, 1.5)),
					color,
					0.05,
					Enum.PartType.Ball
				)
				addLabel(state, part, `{socket.id}: {string.format("%.1f", socket.slopeDegrees)} deg`, color)
			end
		end
	end
	for _, resource in request.manifest.resources do
		if resource.slopeDegrees > maximumSlope then
			local part = makePart(
				state,
				"SlopeViolations",
				`Slope_{resource.id}`,
				Vector3.one * 2.5,
				CFrame.new(
					if resource.y == nil
						then surfacePosition(request.sampler, resource.x, resource.z, 1.5)
						else Vector3.new(resource.x, resource.y + 1.5, resource.z)
				),
				color,
				0.05,
				Enum.PartType.Ball
			)
			addLabel(state, part, `{resource.id}: {string.format("%.1f", resource.slopeDegrees)} deg`, color)
		end
	end
end

local function publishCaves(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.CaveCarveVolumes
	for _, cave in request.manifest.caves do
		for operationIndex, operation in cave.operations do
			local shape = if operation.kind == "FillBall" then Enum.PartType.Ball else Enum.PartType.Block
			local part = makePart(
				state,
				"CaveCarveVolumes",
				`{cave.id}_{operationIndex}`,
				operation.size,
				CFrame.new(operation.x, operation.y, operation.z) * CFrame.Angles(0, operation.yawRadians, 0),
				color,
				0.78,
				shape
			)
			if operationIndex == 1 then
				addLabel(state, part, `{cave.id}\n{cave.kind} / L{cave.revealLevel}`, color)
			end
		end
	end
end

local function publishDecorationClusters(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.DecorationClusters
	for _, cluster in request.manifest.decorationClusters do
		if #cluster.placements < 1 then
			continue
		end
		local sum = Vector2.zero
		local explicitYSum = 0
		local explicitYCount = 0
		for _, placement in cluster.placements do
			sum += Vector2.new(placement.x, placement.z)
			if placement.y ~= nil then
				explicitYSum += placement.y
				explicitYCount += 1
			end
		end
		local center = sum / #cluster.placements
		local markerPosition = if explicitYCount == #cluster.placements
			then Vector3.new(center.X, explicitYSum / explicitYCount + 1.5, center.Y)
			else surfacePosition(request.sampler, center.X, center.Y, 1.5)
		local part = makePart(
			state,
			"DecorationClusters",
			`Decor_{cluster.id}`,
			Vector3.one * DecorCatalog.VFX.DIAGNOSTIC.MARKER_SIZE_STUDS,
			CFrame.new(markerPosition),
			color,
			0.2,
			Enum.PartType.Ball
		)
		addLabel(state, part, `{cluster.assetFamily}: {#cluster.placements}\nL{cluster.revealLevel}`, color)
	end
end

local function publishBoundary(state: BuilderState, request: PublishRequest)
	local color = CATEGORY_COLORS.PlayableBoundary
	local center = request.manifest.center
	for index = 1, state.limits.boundarySegments do
		local firstAngle = ((index - 1) / state.limits.boundarySegments) * math.pi * 2
		local secondAngle = (index / state.limits.boundarySegments) * math.pi * 2
		local firstX = center.X + math.cos(firstAngle) * request.playableRadiusStuds
		local firstZ = center.Y + math.sin(firstAngle) * request.playableRadiusStuds
		local secondX = center.X + math.cos(secondAngle) * request.playableRadiusStuds
		local secondZ = center.Y + math.sin(secondAngle) * request.playableRadiusStuds
		local first = surfacePosition(request.sampler, firstX, firstZ, 1)
		local second = surfacePosition(request.sampler, secondX, secondZ, 1)
		local line = makeLine(state, "PlayableBoundary", `Boundary_{index}`, first, second, 0.35, color, 0.2)
		if index == 1 then
			addLabel(state, line, `Playable radius {request.playableRadiusStuds}`, color)
		end
	end
end

local function publishShieldBoundaries(state: BuilderState, request: PublishRequest, categories: { [string]: boolean })
	if not categories.ShieldBoundaryBands and not categories.ShieldBoundaryPasses then
		return
	end
	local layout = ShieldBoundaryTerrain.Build(request.manifest.worldSeed, request.manifest.center)
	for level, band in layout.bands do
		if categories.ShieldBoundaryBands then
			for index = 1, state.limits.boundarySegments do
				local firstAngle = ((index - 1) / state.limits.boundarySegments) * math.pi * 2
				local secondAngle = (index / state.limits.boundarySegments) * math.pi * 2
				local firstRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(layout, level, firstAngle) :: number
				local secondRadius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(layout, level, secondAngle) :: number
				local firstX = layout.center.X + math.cos(firstAngle) * firstRadius
				local firstZ = layout.center.Y + math.sin(firstAngle) * firstRadius
				local secondX = layout.center.X + math.cos(secondAngle) * secondRadius
				local secondZ = layout.center.Y + math.sin(secondAngle) * secondRadius
				local line = makeLine(
					state,
					"ShieldBoundaryBands",
					`ShieldBoundary_L{level}_{index}`,
					surfacePosition(request.sampler, firstX, firstZ, 1.5),
					surfacePosition(request.sampler, secondX, secondZ, 1.5),
					0.5,
					CATEGORY_COLORS.ShieldBoundaryBands,
					0.12
				)
				if index == 1 then
					addLabel(
						state,
						line,
						`Shield terrain L{level}\ncrest ~{math.floor(band.crestRadius)} studs`,
						CATEGORY_COLORS.ShieldBoundaryBands
					)
				end
			end
		end
		if categories.ShieldBoundaryPasses then
			for passIndex, pass in band.passes do
				local radius = ShieldBoundaryTerrain.GetBandRadiusAtAngle(layout, level, pass.angle) :: number
				local x = layout.center.X + math.cos(pass.angle) * radius
				local z = layout.center.Y + math.sin(pass.angle) * radius
				local marker = makePart(
					state,
					"ShieldBoundaryPasses",
					`ShieldPass_L{level}_{passIndex}`,
					Vector3.one * 2,
					CFrame.new(surfacePosition(request.sampler, x, z, 2)),
					CATEGORY_COLORS.ShieldBoundaryPasses,
					0.05,
					Enum.PartType.Ball
				)
				addLabel(state, marker, `L{level} PASS {passIndex}`, CATEGORY_COLORS.ShieldBoundaryPasses)
			end
		end
	end
end

local function publishReadiness(state: BuilderState, request: PublishRequest)
	local readiness = request.levelReadiness or {}
	for level = 1, 5 do
		local entry = readiness[level]
		local ready = entry ~= nil and entry.ready
		local seconds = if entry ~= nil and entry.seconds ~= nil
			then string.format("%.2fs", entry.seconds)
			else "pending"
		local position =
			surfacePosition(request.sampler, request.manifest.center.X + (level - 3) * 8, request.manifest.center.Y, 4)
		local color = if ready then Color3.fromRGB(93, 229, 135) else Color3.fromRGB(234, 91, 78)
		local part = makePart(
			state,
			"LevelReadiness",
			`Readiness_{level}`,
			Vector3.one * 1.5,
			CFrame.new(position),
			color,
			0.1,
			Enum.PartType.Ball
		)
		addLabel(state, part, `L{level}: {if ready then "READY" else "WAIT"}\n{seconds}`, color)
	end
end

local function reportFromExisting(existing: Instance, startedAt: number): PublishReport
	local categoryCounts: { [string]: number } = {}
	local publishedCategories = existing:GetAttribute("PublishedCategories")
	if type(publishedCategories) == "string" then
		for categoryName in string.gmatch(publishedCategories, "[^,]+") do
			local count = existing:GetAttribute(`CategoryCount_{categoryName}`)
			if type(count) == "number" then
				categoryCounts[categoryName] = count
			end
		end
	end
	return {
		enabled = true,
		reused = true,
		partCount = existing:GetAttribute("PartCount") :: number,
		labelCount = existing:GetAttribute("LabelCount") :: number,
		droppedPartCount = existing:GetAttribute("DroppedPartCount") :: number,
		droppedLabelCount = existing:GetAttribute("DroppedLabelCount") :: number,
		categoryCounts = categoryCounts,
		seconds = os.clock() - startedAt,
	}
end

function WorldDiagnosticsPublisher.Publish(request: PublishRequest): PublishReport
	local startedAt = os.clock()
	if request.enabled ~= true then
		cleanupOwned(request.parent)
		return {
			enabled = false,
			reused = false,
			partCount = 0,
			labelCount = 0,
			droppedPartCount = 0,
			droppedLabelCount = 0,
			categoryCounts = {},
			seconds = os.clock() - startedAt,
		}
	elseif not RunService:IsStudio() and request.developerAuthorized ~= true then
		error(
			"[WorldDiagnosticsPublisher] Diagnostics require Studio or explicit server-side developer authorization",
			2
		)
	elseif request.manifest.digest == "" then
		error("[WorldDiagnosticsPublisher] Manifest digest must not be empty", 2)
	elseif not isFinite(request.playableRadiusStuds) or request.playableRadiusStuds <= 0 then
		error("[WorldDiagnosticsPublisher] playableRadiusStuds must be positive and finite", 2)
	end

	validateDiagnosticConfig()
	local limits = cloneLimits(request.limits)
	local categories = resolveCategories(request.categories)
	local signature = requestSignature(request, categories, limits)
	local existing = request.parent:FindFirstChild(ROOT_NAME)
	if existing ~= nil then
		if existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			error(`[WorldDiagnosticsPublisher] Refusing to replace unowned {existing:GetFullName()}`, 2)
		elseif
			existing:GetAttribute(COMPLETE_ATTRIBUTE) == true
			and existing:GetAttribute("ManifestDigest") == request.manifest.digest
			and existing:GetAttribute("DiagnosticSignature") == signature
		then
			return reportFromExisting(existing, startedAt)
		end
	end

	local root = Instance.new("Folder")
	root.Name = ROOT_NAME
	root:SetAttribute(OWNED_ATTRIBUTE, true)
	root:SetAttribute("ManifestDigest", request.manifest.digest)
	root:SetAttribute("DiagnosticSignature", signature)
	local state: BuilderState = {
		root = root,
		limits = limits,
		partCount = 0,
		labelCount = 0,
		droppedPartCount = 0,
		droppedLabelCount = 0,
		categoryCounts = {},
	}

	local ok, failure = xpcall(function()
		publishFormations(state, request, categories)
		if categories.Sectors then
			publishSectors(state, request)
		end
		if categories.ResourceSockets then
			publishResourceSockets(state, request)
		end
		if categories.GuaranteedDeposits then
			publishResources(state, request, true)
		end
		if categories.BonusDeposits then
			publishResources(state, request, false)
		end
		if categories.POISockets then
			publishPOISockets(state, request)
		end
		if categories.POIExclusionZones then
			publishPOIExclusionZones(state, request)
		end
		if categories.RockPlacementBounds then
			publishRockPlacementBounds(state, request)
		end
		if categories.RejectedRockPlacements then
			publishRejectedRockPlacements(state, request)
		end
		if categories.TerrainRegionTypes then
			publishTerrainRegionTypes(state, request)
		end
		if categories.RaidRouteCores then
			publishRoutes(state, request)
		end
		if categories.SlopeViolations then
			local maximumSlope = request.slopeViolationDegrees or 30
			if not isFinite(maximumSlope) or maximumSlope < 0 or maximumSlope > 90 then
				error("[WorldDiagnosticsPublisher] slopeViolationDegrees must be in [0, 90]", 2)
			end
			publishSlopeViolations(state, request, maximumSlope)
		end
		if categories.CaveCarveVolumes then
			publishCaves(state, request)
		end
		if categories.DecorationClusters then
			publishDecorationClusters(state, request)
		end
		publishShieldBoundaries(state, request, categories)
		if categories.PlayableBoundary then
			publishBoundary(state, request)
		end
		if categories.LevelReadiness then
			publishReadiness(state, request)
		end
	end, debug.traceback)
	if not ok then
		root:Destroy()
		error(failure, 2)
	end

	local publishedCategories: { string } = {}
	for categoryName, count in state.categoryCounts do
		table.insert(publishedCategories, categoryName)
		root:SetAttribute(`CategoryCount_{categoryName}`, count)
	end
	table.sort(publishedCategories)
	root:SetAttribute("PublishedCategories", table.concat(publishedCategories, ","))
	root:SetAttribute("PartCount", state.partCount)
	root:SetAttribute("LabelCount", state.labelCount)
	root:SetAttribute("DroppedPartCount", state.droppedPartCount)
	root:SetAttribute("DroppedLabelCount", state.droppedLabelCount)
	root:SetAttribute(COMPLETE_ATTRIBUTE, true)
	if existing ~= nil then
		existing:Destroy()
	end
	root.Parent = request.parent

	return {
		enabled = true,
		reused = false,
		partCount = state.partCount,
		labelCount = state.labelCount,
		droppedPartCount = state.droppedPartCount,
		droppedLabelCount = state.droppedLabelCount,
		categoryCounts = state.categoryCounts,
		seconds = os.clock() - startedAt,
	}
end

function WorldDiagnosticsPublisher.Cleanup(parent: Instance)
	local existing = parent:FindFirstChild(ROOT_NAME)
	if existing == nil then
		return
	elseif existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
		error(`[WorldDiagnosticsPublisher] Refusing to remove unowned {existing:GetFullName()}`, 2)
	end
	existing:Destroy()
end

return table.freeze(WorldDiagnosticsPublisher)
