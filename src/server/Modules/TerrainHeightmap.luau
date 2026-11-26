--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FlatGroundRules = require(ReplicatedStorage.Shared.Modules.FlatGroundRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local ShieldBoundaryTerrain = require(ReplicatedStorage.Shared.Modules.ShieldBoundaryTerrain)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)

type FormationEntry = Types.FormationEntry
type POIManifestEntry = Types.POIManifestEntry
type RaidRoute = Types.RaidRoute
type TerrainFeature = Types.TerrainFeature
type WorldManifest = Types.WorldManifest

export type Sampler = {
	GetSurfaceHeight: (self: Sampler, x: number, z: number) -> number?,
	GetMaterial: (self: Sampler, x: number, z: number) -> Enum.Material,
	GetSlopeDegrees: (self: Sampler, x: number, z: number, sampleDistance: number?) -> number,
	GetSurfaceNormal: (self: Sampler, x: number, z: number, sampleDistance: number?) -> Vector3,
}

export type POIPadGeometry = {
	x: number,
	z: number,
	yawRadians: number,
	footprintSize: Vector2,
	targetHeight: number,
}

export type POIFootprintGeometry = {
	x: number,
	z: number,
	yawRadians: number,
	footprintSize: Vector2,
}

type Pad = {
	poi: POIManifestEntry,
	targetHeight: number,
}

type Bounds = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

type RouteSegment = {
	first: Vector2,
	second: Vector2,
	firstTargetY: number,
	secondTargetY: number,
	halfWidth: number,
}

type RouteGroup = {
	id: string,
	segments: { RouteSegment },
	bounds: Bounds,
}

type TerrainStamp = {
	placement: Types.DecorationPlacement,
	profile: any,
}

type SpatialGrid<T> = { [number]: { [number]: { T } } }

-- Base terrain per exact point: { baseHeight, routeWeight, routeTargetY, distanceFromRouteCore,
-- boundaryHeight }, by x then z.
type BaseColumns = { [number]: { [number]: { number } } }

local TerrainHeightmap = {}
local SamplerMethods = {}

-- A shared base-terrain cache for one map generation (BeginBaseCache to EndBaseCache).
-- Noise, raid-route grading and the shield boundary depend only on the seed, the centre and
-- the routes, never on formations, and the manifest builder samples the same lattice points
-- through hundreds of candidate samplers (about 3x repeats). While a session is open,
-- samplers with the same inputs reuse those exact values instead of recomputing them, so
-- heights stay bit-identical. Keyed weakly by the routes table, so a session never mixes
-- terrains, and closed before terrain writing so it can't grow with every voxel column.
local activeBaseCache: { [any]: { [string]: BaseColumns } }? = nil

local MAP = GameConfig.MAP_GENERATION
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local DECOR = MAP.DECOR
local EPSILON = 1e-6
local PLAYABLE_RADIUS = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
local TERRAIN_RADIUS = PLAYABLE_RADIUS + TERRAIN.BACKING_MARGIN_STUDS
local SPATIAL_CELL_SIZE = TERRAIN.CHUNK_SIZE_STUDS
local FLAT_GROUND = MAP.FLAT_GROUND
local FLAT_RING_INNER_RADIUS = PLAYABLE_RADIUS + FLAT_GROUND.EDGE_RING.INSET_STUDS
local FLAT_RING_HEIGHT = if FLAT_GROUND.EDGE_RING.ENABLED then FLAT_GROUND.EDGE_RING.HEIGHT_STUDS else 0
-- Tests that exercise Terrain relief pin the mode (SetGroundModeOverrideForTests).
local groundModeOverride: string? = nil
-- A generation attempt reads the mode once and holds it here until it ends, so a test override
-- set partway can't switch the samplers it builds (BeginGroundModeSession).
local sessionGroundMode: string? = nil
local TERRAIN_SLOPE_OFFSETS = table.freeze({
	Vector2.new(TERRAIN.VOXEL_RESOLUTION_STUDS, 0),
	Vector2.new(-TERRAIN.VOXEL_RESOLUTION_STUDS, 0),
	Vector2.new(0, TERRAIN.VOXEL_RESOLUTION_STUDS),
	Vector2.new(0, -TERRAIN.VOXEL_RESOLUTION_STUDS),
})

local function getCellCoordinate(value: number): number
	return math.floor(value / SPATIAL_CELL_SIZE)
end

local function addToSpatialGrid<T>(grid: SpatialGrid<T>, bounds: Bounds, value: T)
	local minimumX = getCellCoordinate(bounds.minX)
	local maximumX = getCellCoordinate(bounds.maxX)
	local minimumZ = getCellCoordinate(bounds.minZ)
	local maximumZ = getCellCoordinate(bounds.maxZ)
	for xCell = minimumX, maximumX do
		local column = grid[xCell]
		if column == nil then
			column = {}
			grid[xCell] = column
		end
		for zCell = minimumZ, maximumZ do
			local candidates = column[zCell]
			if candidates == nil then
				candidates = {}
				column[zCell] = candidates
			end
			table.insert(candidates, value)
		end
	end
end

local function getSpatialCandidates<T>(grid: SpatialGrid<T>, x: number, z: number): { T }?
	local column = grid[getCellCoordinate(x)]
	return if column == nil then nil else column[getCellCoordinate(z)]
end

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function rotateIntoLocal(delta: Vector2, yawRadians: number): Vector2
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	return Vector2.new(delta.X * cosine + delta.Y * sine, -delta.X * sine + delta.Y * cosine)
end

local function distanceToSegment(point: Vector2, startPoint: Vector2, endPoint: Vector2): (number, number)
	local segment = endPoint - startPoint
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - startPoint).Magnitude, 0
	end
	local progress = math.clamp((point - startPoint):Dot(segment) / lengthSquared, 0, 1)
	return (point - (startPoint + segment * progress)).Magnitude, progress
end

local function distanceToOrientedSegment(point: Vector2, feature: TerrainFeature): number
	local direction = Vector2.new(math.cos(feature.yawRadians), math.sin(feature.yawRadians))
	local center = Vector2.new(feature.x, feature.z)
	local halfLength = feature.length * 0.5
	local distance = distanceToSegment(point, center - direction * halfLength, center + direction * halfLength)
	return distance
end

local function distanceToBox(point: Vector2, poi: POIManifestEntry | POIPadGeometry | POIFootprintGeometry): number
	local localPoint = rotateIntoLocal(point - Vector2.new(poi.x, poi.z), poi.yawRadians)
	local half = poi.footprintSize * 0.5
	local outside =
		Vector2.new(math.max(math.abs(localPoint.X) - half.X, 0), math.max(math.abs(localPoint.Y) - half.Y, 0))
	return outside.Magnitude
end

function TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(
	poi: POIFootprintGeometry,
	influenceCenter: Vector2,
	influenceRadius: number
): boolean
	local resolution = TERRAIN.VOXEL_RESOLUTION_STUDS
	local apronSampleRadius = TERRAIN.POI_PAD_BLEND_STUDS + resolution
	local requiredDistance = apronSampleRadius + influenceRadius
	for _, slopeOffset in TERRAIN_SLOPE_OFFSETS do
		-- If a slope sample center lies within the apron domain, each cardinal
		-- neighbor it reads must remain outside the Terrain stamp's influence disk.
		if distanceToBox(influenceCenter - slopeOffset, poi) + EPSILON < requiredDistance then
			return false
		end
	end
	return true
end

local function firstTerrainLatticePointAtOrAbove(value: number, origin: number): number
	local resolution = TERRAIN.VOXEL_RESOLUTION_STUDS
	return math.ceil((value - origin) / resolution) * resolution + origin
end

function TerrainHeightmap.VisitPOIApronWriterSamples(
	poi: POIFootprintGeometry,
	visitor: (x: number, z: number) -> boolean,
	latticeOrigin: Vector2?
): (number, boolean)
	local resolution = TERRAIN.VOXEL_RESOLUTION_STUDS
	local originX = if latticeOrigin == nil then resolution * 0.5 else latticeOrigin.X
	local originZ = if latticeOrigin == nil then resolution * 0.5 else latticeOrigin.Y
	local half = poi.footprintSize * 0.5
	local cosine = math.cos(poi.yawRadians)
	local sine = math.sin(poi.yawRadians)
	local worldHalfX = math.abs(cosine) * half.X + math.abs(sine) * half.Y
	local worldHalfZ = math.abs(sine) * half.X + math.abs(cosine) * half.Y
	-- Central-difference slope samples one voxel beyond the visible blend. Use
	-- the exact Terrain-writer lattice here so placement and validation cannot
	-- disagree about narrow apron corners between whole-map grid samples.
	local supportRadius = TERRAIN.POI_PAD_BLEND_STUDS + resolution
	local minimumX = poi.x - worldHalfX - supportRadius
	local maximumX = poi.x + worldHalfX + supportRadius
	local minimumZ = poi.z - worldHalfZ - supportRadius
	local maximumZ = poi.z + worldHalfZ + supportRadius
	local sampleCount = 0
	local x = firstTerrainLatticePointAtOrAbove(minimumX, originX)
	while x <= maximumX + EPSILON do
		local z = firstTerrainLatticePointAtOrAbove(minimumZ, originZ)
		while z <= maximumZ + EPSILON do
			if distanceToBox(Vector2.new(x, z), poi) <= supportRadius + EPSILON then
				sampleCount += 1
				if not visitor(x, z) then
					return sampleCount, false
				end
			end
			z += resolution
		end
		x += resolution
	end
	return sampleCount, true
end

local function angleDifference(a: number, b: number): number
	return math.abs((a - b + math.pi) % (math.pi * 2) - math.pi)
end

local function profileNumber(formation: FormationEntry, key: string, fallback: number): number
	local value = formation.profileParameters[key]
	if type(value) == "number" and value == value and math.abs(value) < math.huge then
		return value
	end
	return fallback
end

local function getFormationBounds(formation: FormationEntry): Bounds
	-- Use the union of every supported formation profile rather than trying to
	-- predict the archetype branch here. The conservative union keeps future
	-- material/archetype aliases safe while still excluding distant formations.
	local halfLength = if formation.length > 0
		then math.max(formation.length * 0.5, 1)
		else math.max(formation.radius, 1)
	local halfWidth = if formation.width > 0 then math.max(formation.width * 0.5, 1) else math.max(formation.radius, 1)
	local cosine = math.abs(math.cos(formation.yawRadians))
	local sine = math.abs(math.sin(formation.yawRadians))
	local fractureHalfWidth = halfWidth * TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO
	local orientedExtentX = cosine * halfLength + sine * fractureHalfWidth
	local orientedExtentZ = sine * halfLength + cosine * fractureHalfWidth
	local radialRadius = math.max(formation.radius, math.max(formation.length, formation.width) * 0.5, 1)
	local rimBlendRatio = profileNumber(formation, "rimBlendRatio", TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO)
	local craterRadius = radialRadius * (1 + math.abs(rimBlendRatio))
	local extentX = math.max(orientedExtentX, craterRadius)
	local extentZ = math.max(orientedExtentZ, craterRadius)
	return {
		minX = formation.x - extentX,
		maxX = formation.x + extentX,
		minZ = formation.z - extentZ,
		maxZ = formation.z + extentZ,
	}
end

local function getMaterialFormationBounds(formation: FormationEntry): Bounds
	local bounds = getFormationBounds(formation)
	local padding = TERRAIN.MATERIAL_BLEND_WIDTH_STUDS * 0.5
	return {
		minX = bounds.minX - padding,
		maxX = bounds.maxX + padding,
		minZ = bounds.minZ - padding,
		maxZ = bounds.maxZ + padding,
	}
end

local function hasWord(value: string, word: string): boolean
	return string.find(string.lower(value), string.lower(word), 1, true) ~= nil
end

local function applyCrater(height: number, point: Vector2, formation: FormationEntry): number
	local delta = point - Vector2.new(formation.x, formation.z)
	local radius = math.max(formation.radius, math.max(formation.length, formation.width) * 0.5, 1)
	local ratio = delta.Magnitude / radius
	local rimRatio = profileNumber(formation, "rimBlendRatio", TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO)
	if ratio > 1 + rimRatio then
		return height
	end

	local depth = math.max(formation.depth, 0)
	local bowl = if ratio < 1 then -depth * (1 - smoothstep(ratio)) else 0
	local rim = math.max(formation.rimHeight, 0) * (1 - smoothstep(math.abs(ratio - 1) / math.max(rimRatio, EPSILON)))
	local breakAngle = profileNumber(formation, "rimBreakAngleRadians", formation.yawRadians)
	local breakWidth = profileNumber(formation, "rimBreakWidthRadians", 0.28)
	if delta.Magnitude > EPSILON and angleDifference(math.atan2(delta.Y, delta.X), breakAngle) < breakWidth then
		local breakWeight = smoothstep(angleDifference(math.atan2(delta.Y, delta.X), breakAngle) / breakWidth)
		rim *= breakWeight
	end

	local upliftRadiusRatio = profileNumber(formation, "centralUpliftRadiusRatio", 0.18)
	local uplift = 0
	if ratio < upliftRadiusRatio then
		uplift = profileNumber(formation, "centralUpliftHeightStuds", formation.height * 0.35)
			* (1 - smoothstep(ratio / math.max(upliftRadiusRatio, EPSILON)))
	end
	return height + bowl + rim + uplift
end

local function orientedFalloff(point: Vector2, formation: FormationEntry): (Vector2, number, number, number, number)
	local localPoint = rotateIntoLocal(point - Vector2.new(formation.x, formation.z), formation.yawRadians)
	local halfLength = if formation.length > 0
		then math.max(formation.length * 0.5, 1)
		else math.max(formation.radius, 1)
	local halfWidth = if formation.width > 0 then math.max(formation.width * 0.5, 1) else math.max(formation.radius, 1)
	local along = math.abs(localPoint.X) / halfLength
	local across = math.abs(localPoint.Y) / halfWidth
	return localPoint, along, across, halfLength, halfWidth
end

local function applyRidge(height: number, point: Vector2, formation: FormationEntry): number
	local localPoint, along, across = orientedFalloff(point, formation)
	if along >= 1 or across >= 1 then
		return height
	end
	local lengthWeight = smoothstep(1 - along)
	local crossWeight = smoothstep(1 - across)
	local asymmetry = profileNumber(formation, "slopeAsymmetry", 0.18)
	local signedAcross = math.sign(localPoint.Y) * across
	local asymmetricWeight = math.clamp(1 + signedAcross * asymmetry, 0.55, 1.45)
	local brokenCrest = 0.84
		+ 0.16
			* math.noise(localPoint.X / math.max(formation.length * 0.24, 12), formation.x / 197, formation.z / 211)
	return height + math.max(formation.height, 0) * lengthWeight * crossWeight * asymmetricWeight * brokenCrest
end

local function applyEscarpment(height: number, point: Vector2, formation: FormationEntry): number
	local _, along, across = orientedFalloff(point, formation)
	if along >= 1 or across >= 1 then
		return height
	end
	local plateauRatio = math.clamp(
		profileNumber(formation, "crestPlateauRatio", MAP.FORMATIONS.ESCARPMENT_CREST_PLATEAU_RATIO),
		0,
		1 - EPSILON
	)
	local crossWeight = 1 - smoothstep((across - plateauRatio) / (1 - plateauRatio))
	return height + math.max(formation.height, 0) * smoothstep(1 - along) * crossWeight
end

local function applyEjectaFan(height: number, point: Vector2, formation: FormationEntry): number
	local localPoint, along, across, halfLength = orientedFalloff(point, formation)
	if along >= 1 or across >= 1 then
		return height
	end
	local narrowWidthRatio = math.clamp(
		profileNumber(formation, "narrowWidthRatio", MAP.FORMATIONS.EJECTA_FAN_NARROW_WIDTH_RATIO),
		EPSILON,
		1
	)
	local progress = smoothstep((localPoint.X / halfLength + 1) * 0.5)
	local widthRatio = narrowWidthRatio + (1 - narrowWidthRatio) * progress
	local crossWeight = 1 - smoothstep(across / widthRatio)
	return height + math.max(formation.height, 0) * smoothstep(1 - along) * crossWeight
end

local function applyFracture(height: number, point: Vector2, formation: FormationEntry): number
	local localPoint, along, across = orientedFalloff(point, formation)
	if along >= 1 or across >= TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO then
		return height
	end
	local widthVariationBase =
		profileNumber(formation, "widthVariationBase", MAP.FORMATIONS.FRACTURE_WIDTH_VARIATION_BASE)
	local widthVariationAmplitude =
		profileNumber(formation, "widthVariationAmplitude", MAP.FORMATIONS.FRACTURE_WIDTH_VARIATION_AMPLITUDE)
	local widthVariation = widthVariationBase
		+ widthVariationAmplitude
			* math.noise(localPoint.X / math.max(formation.length * 0.18, 10), formation.z / 173, 0.37)
	local trenchAcross = across / math.max(widthVariation, 0.45)
	local trench = if trenchAcross < 1
		then -math.max(formation.depth, 0) * smoothstep(1 - trenchAcross) * smoothstep(1 - along)
		else 0
	local lipDistance = math.abs(across - 1.03)
	local lip = if lipDistance < 0.28
		then math.max(formation.rimHeight, formation.height * 0.18) * (1 - smoothstep(lipDistance / 0.28))
		else 0
	return height + trench + lip * smoothstep(1 - along)
end

local function applyBasin(height: number, point: Vector2, formation: FormationEntry): number
	local delta = point - Vector2.new(formation.x, formation.z)
	local radius = math.max(formation.radius, math.max(formation.length, formation.width) * 0.5, 1)
	local ratio = delta.Magnitude / radius
	if ratio >= 1 then
		return height
	end
	local interior = smoothstep(1 - ratio)
	return height - math.max(formation.depth, 0) * interior
end

local function applyFormation(height: number, point: Vector2, formation: FormationEntry): number
	local kind = formation.archetype
	if hasWord(kind, "crater") or hasWord(kind, "impact") or hasWord(kind, "anomaly") then
		return applyCrater(height, point, formation)
	elseif hasWord(kind, "rille") or hasWord(kind, "trench") or hasWord(kind, "fracture") then
		return applyFracture(height, point, formation)
	elseif hasWord(kind, "escarpment") then
		return applyEscarpment(height, point, formation)
	elseif hasWord(kind, "ejecta") then
		return applyEjectaFan(height, point, formation)
	elseif hasWord(kind, "ridge") or hasWord(kind, "highland") then
		return applyRidge(height, point, formation)
	elseif hasWord(kind, "basin") then
		return applyBasin(height, point, formation)
	elseif hasWord(kind, "meteor") then
		return applyCrater(height, point, formation)
	end
	return height
end

local function applyTerrainStamp(
	height: number,
	point: Vector2,
	placement: Types.DecorationPlacement,
	profile: any
): number
	local scale = placement.scale
	local radius = profile.radiusStuds * scale
	local rimBlendRatio = profile.rimBlendRatio
	local ratio = (point - Vector2.new(placement.x, placement.z)).Magnitude / radius
	if ratio > 1 + rimBlendRatio then
		return height
	end
	local bowl = if ratio < 1 then -profile.depthStuds * scale * (1 - smoothstep(ratio)) else 0
	local rimDistance = math.abs(ratio - 1)
	local rim = profile.rimHeightStuds * scale * (1 - smoothstep(rimDistance / math.max(rimBlendRatio, EPSILON)))
	return height + bowl + rim
end

local function applyTerrainStamps(height: number, point: Vector2, stamps: { TerrainStamp }?): number
	if stamps == nil then
		return height
	end
	for _, stamp in stamps do
		height = applyTerrainStamp(height, point, stamp.placement, stamp.profile)
	end
	return height
end

local function applyLegacyFeature(height: number, point: Vector2, feature: TerrainFeature): number
	local center = Vector2.new(feature.x, feature.z)
	if feature.kind == "FlatBasin" then
		local ratio = (point - center).Magnitude / feature.radius
		if ratio < 1 then
			return height + (TERRAIN.BASE_SURFACE_Y - height) * (1 - smoothstep(ratio))
		end
	elseif feature.kind == "ShallowCrater" then
		local ratio = (point - center).Magnitude / feature.radius
		if ratio <= 1 + TERRAIN.CRATER_RIM_BLEND_RATIO then
			local bowl = if ratio < 1 then -feature.magnitude * (1 - smoothstep(ratio)) else 0
			local rim = feature.rimHeight * (1 - smoothstep(math.abs(ratio - 1) / TERRAIN.CRATER_RIM_BLEND_RATIO))
			return height + bowl + rim
		end
	elseif feature.kind == "LowRidge" or feature.kind == "ShallowTrench" then
		local halfWidth = feature.width * 0.5
		local distance = distanceToOrientedSegment(point, feature)
		if distance < halfWidth then
			local signedMagnitude = if feature.kind == "LowRidge" then feature.magnitude else -feature.magnitude
			return height + signedMagnitude * smoothstep(1 - distance / halfWidth)
		end
	end
	return height
end

local function getRouteAdjustment(point: Vector2, self: any): (number, number, number)
	local bestWeight = 0
	local bestTargetY = TERRAIN.BASE_SURFACE_Y
	local minimumDistanceFromCore = math.huge
	local manifest: WorldManifest = self.manifest
	local routes = (manifest :: any).raidRoutes
	if type(routes) == "table" and #routes > 0 then
		local routeGroups = if self.useSpatialIndex
			then getSpatialCandidates(self.routeGroupGrid, point.X, point.Y)
			else self.routeGroups
		if routeGroups == nil then
			return bestWeight, bestTargetY, math.huge
		end
		local totalWeight = 0
		local weightedTargetY = 0
		for _, routeGroup: RouteGroup in routeGroups do
			local routeWeight = 0
			local routeTargetY = TERRAIN.BASE_SURFACE_Y
			local routeDistance = math.huge
			for _, segment in routeGroup.segments do
				local distance, progress = distanceToSegment(point, segment.first, segment.second)
				minimumDistanceFromCore = math.min(minimumDistanceFromCore, math.max(distance - segment.halfWidth, 0))
				local weight = 1
					- smoothstep(
						(distance - segment.halfWidth) / math.max(PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS, 1)
					)
				if
					weight > routeWeight + EPSILON
					or (math.abs(weight - routeWeight) <= EPSILON and distance < routeDistance)
				then
					routeWeight = weight
					routeDistance = distance
					routeTargetY = segment.firstTargetY + (segment.secondTargetY - segment.firstTargetY) * progress
				end
			end
			if routeWeight > 0 then
				bestWeight = math.max(bestWeight, routeWeight)
				totalWeight += routeWeight
				weightedTargetY += routeTargetY * routeWeight
			end
		end
		if totalWeight > 0 then
			bestTargetY = weightedTargetY / totalWeight
		end
		return bestWeight, bestTargetY, minimumDistanceFromCore
	end

	for _, rawDirection in manifest.raidDirections do
		if rawDirection.Magnitude > EPSILON then
			local direction = rawDirection.Unit
			local delta = point - manifest.center
			local along = delta:Dot(direction)
			if along >= 0 and along <= PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS then
				local perpendicular = math.abs(delta:Dot(Vector2.new(-direction.Y, direction.X)))
				local halfWidth = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5
					+ PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
					+ TERRAIN.VOXEL_RESOLUTION_STUDS
				local weight = 1
					- smoothstep(
						(perpendicular - halfWidth) / math.max(PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS, 1)
					)
				bestWeight = math.max(bestWeight, weight)
				minimumDistanceFromCore = math.min(minimumDistanceFromCore, math.max(perpendicular - halfWidth, 0))
			end
		end
	end
	return bestWeight, bestTargetY, minimumDistanceFromCore
end

-- The formation-independent part of a height sample, unchanged from sampleUnpadded, which
-- caches it per point during a base-terrain session.
local function sampleBase(
	self: any,
	point: Vector2,
	x: number,
	z: number,
	distanceFromCenter: number
): (number, number, number, number, number)
	local regional = math.noise(
		(x + self.regionalOffset.X) / TERRAIN.REGIONAL_WAVELENGTH_STUDS,
		(z + self.regionalOffset.Y) / TERRAIN.REGIONAL_WAVELENGTH_STUDS,
		self.regionalZ
	)
	local broad = math.noise(
		(x + self.broadOffset.X) / TERRAIN.BROAD_WAVELENGTH_STUDS,
		(z + self.broadOffset.Y) / TERRAIN.BROAD_WAVELENGTH_STUDS,
		self.broadZ
	)
	local detail = math.noise(
		(x + self.detailOffset.X) / TERRAIN.DETAIL_WAVELENGTH_STUDS,
		(z + self.detailOffset.Y) / TERRAIN.DETAIL_WAVELENGTH_STUDS,
		self.detailZ
	)
	-- Preserve the tightly packed starter/lander terrain; stronger broad relief
	-- grows smoothly toward the highlands without adding a material ring.
	local reliefWeight = smoothstep(
		(distanceFromCenter - TERRAIN.RELIEF_BLEND_START_RADIUS_STUDS)
			/ (TERRAIN.RELIEF_BLEND_END_RADIUS_STUDS - TERRAIN.RELIEF_BLEND_START_RADIUS_STUDS)
	)
	local regionalAmplitude = TERRAIN.INNER_REGIONAL_AMPLITUDE_STUDS
		+ (TERRAIN.REGIONAL_AMPLITUDE_STUDS - TERRAIN.INNER_REGIONAL_AMPLITUDE_STUDS) * reliefWeight
	local broadAmplitude = TERRAIN.INNER_BROAD_AMPLITUDE_STUDS
		+ (TERRAIN.BROAD_AMPLITUDE_STUDS - TERRAIN.INNER_BROAD_AMPLITUDE_STUDS) * reliefWeight
	local baseHeight = TERRAIN.BASE_SURFACE_Y
		+ regional * regionalAmplitude
		+ broad * broadAmplitude
		+ detail * TERRAIN.DETAIL_AMPLITUDE_STUDS
	local routeWeight, routeTargetY, distanceFromRouteCore = getRouteAdjustment(point, self)
	local boundaryHeight = ShieldBoundaryTerrain.Sample(self.shieldBoundaryLayout, x, z)
	return baseHeight, routeWeight, routeTargetY, distanceFromRouteCore, boundaryHeight
end

-- This sampler's columns in the open base-terrain session, or nil when there is none or its
-- manifest has swapped the routes it was built from.
local function getBaseColumns(self: any): BaseColumns?
	local session = activeBaseCache
	if session == nil then
		if self.baseSession ~= nil then
			self.baseSession = nil
			self.baseColumns = nil
		end
		return nil
	end
	local routes = self.baseCacheRoutes
	if routes == nil or (self.manifest :: any).raidRoutes ~= routes then
		return nil
	end
	if self.baseSession == session then
		return self.baseColumns
	end
	local byKey = session[routes]
	if byKey == nil then
		byKey = {}
		session[routes] = byKey
	end
	local columns = byKey[self.baseCacheKey]
	if columns == nil then
		columns = {}
		byKey[self.baseCacheKey] = columns
	end
	self.baseSession = session
	self.baseColumns = columns
	return columns
end

local function sampleUnpadded(self: any, x: number, z: number): number?
	local point = Vector2.new(x, z)
	local distanceFromCenter = (point - self.manifest.center).Magnitude
	if distanceFromCenter > TERRAIN_RADIUS then
		return nil
	end
	if distanceFromCenter <= TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS then
		return TERRAIN.BASE_SURFACE_Y
	end

	local baseHeight: number
	local routeWeight: number
	local routeTargetY: number
	local distanceFromRouteCore: number
	local boundaryHeight: number
	-- Table keys can't hold NaN or tell -0 from +0, whose atan2 in the shield boundary
	-- differs, so those points are never cached.
	local columns = if x ~= 0 and z ~= 0 and x == x and z == z then getBaseColumns(self) else nil
	local column = if columns ~= nil then columns[x] else nil
	local cached = if column ~= nil then column[z] else nil
	if cached ~= nil then
		baseHeight, routeWeight, routeTargetY, distanceFromRouteCore, boundaryHeight =
			cached[1], cached[2], cached[3], cached[4], cached[5]
	else
		baseHeight, routeWeight, routeTargetY, distanceFromRouteCore, boundaryHeight =
			sampleBase(self, point, x, z, distanceFromCenter)
		if columns ~= nil then
			local target: { [number]: { number } } = column or {}
			if column == nil then
				columns[x] = target
			end
			target[z] = { baseHeight, routeWeight, routeTargetY, distanceFromRouteCore, boundaryHeight }
		end
	end
	local formationHeight = baseHeight + boundaryHeight

	local formations = (self.manifest :: any).formations
	if type(formations) == "table" and #formations > 0 then
		local candidates = if self.useSpatialIndex
			then getSpatialCandidates(self.formationGrid, x, z)
			else self.formations
		if candidates ~= nil then
			for _, formation: FormationEntry in candidates do
				formationHeight = applyFormation(formationHeight, point, formation)
			end
		end
	else
		local terrainFeatures = (self.manifest :: any).terrainFeatures
		if type(terrainFeatures) == "table" then
			for _, feature in terrainFeatures do
				formationHeight = applyLegacyFeature(formationHeight, point, feature)
			end
		end
	end
	local formationDelta = formationHeight - baseHeight
	local terrainStamps = if self.useSpatialIndex
		then getSpatialCandidates(self.terrainStampGrid, x, z)
		else self.terrainStamps
	local terrainHeight = applyTerrainStamps(baseHeight, point, terrainStamps)

	local blendProgress = (distanceFromCenter - TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS)
		/ TERRAIN.CENTRAL_BLEND_WIDTH_STUDS
	if blendProgress < 1 then
		local campWeight = smoothstep(blendProgress)
		terrainHeight = TERRAIN.BASE_SURFACE_Y + (terrainHeight - TERRAIN.BASE_SURFACE_Y) * campWeight
		formationDelta *= campWeight
	end

	local height = terrainHeight
	if routeWeight > 0 then
		height += (routeTargetY - terrainHeight) * routeWeight
	end
	local formationWeight = if distanceFromRouteCore == math.huge
		then 1
		else smoothstep(distanceFromRouteCore / PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS)
	height += formationDelta * formationWeight
	return math.clamp(height, TERRAIN.MIN_SURFACE_Y, TERRAIN.MAX_SURFACE_Y)
end

function SamplerMethods.GetSurfaceHeight(self: any, x: number, z: number): number?
	local height = sampleUnpadded(self, x, z)
	if height == nil then
		return nil
	end
	local point = Vector2.new(x, z)
	for _, pad in self.pads do
		local distance = distanceToBox(point, pad.poi)
		if distance <= TERRAIN.POI_PAD_BLEND_STUDS then
			local weight = 1 - smoothstep(distance / TERRAIN.POI_PAD_BLEND_STUDS)
			height += (pad.targetHeight - height) * weight
		end
	end
	return math.clamp(height, TERRAIN.MIN_SURFACE_Y, TERRAIN.MAX_SURFACE_Y)
end

function TerrainHeightmap.GetPaddedSurfaceHeight(
	baseSampler: Sampler,
	pads: { POIPadGeometry },
	x: number,
	z: number
): number?
	local height = baseSampler:GetSurfaceHeight(x, z)
	if height == nil then
		return nil
	end
	local point = Vector2.new(x, z)
	for _, pad in pads do
		local distance = distanceToBox(point, pad)
		if distance <= TERRAIN.POI_PAD_BLEND_STUDS then
			local weight = 1 - smoothstep(distance / TERRAIN.POI_PAD_BLEND_STUDS)
			height += (pad.targetHeight - height) * weight
		end
	end
	return math.clamp(height, TERRAIN.MIN_SURFACE_Y, TERRAIN.MAX_SURFACE_Y)
end

function TerrainHeightmap.GetPaddedSlopeDegrees(
	baseSampler: Sampler,
	pads: { POIPadGeometry },
	x: number,
	z: number,
	sampleDistance: number?
): number
	local distance = sampleDistance or TERRAIN.VOXEL_RESOLUTION_STUDS
	local left = TerrainHeightmap.GetPaddedSurfaceHeight(baseSampler, pads, x - distance, z)
	local right = TerrainHeightmap.GetPaddedSurfaceHeight(baseSampler, pads, x + distance, z)
	local back = TerrainHeightmap.GetPaddedSurfaceHeight(baseSampler, pads, x, z - distance)
	local front = TerrainHeightmap.GetPaddedSurfaceHeight(baseSampler, pads, x, z + distance)
	if left == nil or right == nil or back == nil or front == nil then
		return 0
	end
	local normal = Vector3.new(left - right, distance * 2, back - front).Unit
	return math.deg(math.acos(math.clamp(normal:Dot(Vector3.yAxis), -1, 1)))
end

local function getFormationMaterial(formation: FormationEntry): Enum.Material?
	local family = string.lower(formation.materialFamily)
	if string.find(family, "altered", 1, true) or string.find(family, "crimson", 1, true) then
		return TERRAIN.ALTERED_MATERIAL
	elseif string.find(family, "basalt", 1, true) or string.find(family, "dark", 1, true) then
		return TERRAIN.DARK_MATERIAL
	elseif
		string.find(family, "ejecta", 1, true)
		or string.find(family, "pale", 1, true)
		or string.find(family, "highland", 1, true)
	then
		return TERRAIN.HIGHLAND_MATERIAL
	end
	return nil
end

local function buildFormationMaterialById(formations: { FormationEntry }): { [string]: Enum.Material }
	local materialById: { [string]: Enum.Material } = {}
	for _, formation in formations do
		local material = getFormationMaterial(formation)
		if material ~= nil then
			materialById[formation.id] = material
		end
	end
	return materialById
end

local function getFormationMaterialBlendWeight(point: Vector2, formation: FormationEntry): number
	local kind = formation.archetype
	local signedDistance: number
	if
		hasWord(kind, "crater")
		or hasWord(kind, "impact")
		or hasWord(kind, "anomaly")
		or hasWord(kind, "basin")
		or hasWord(kind, "meteor")
	then
		local radius = math.max(formation.radius, math.max(formation.length, formation.width) * 0.5, 1)
		signedDistance = (point - Vector2.new(formation.x, formation.z)).Magnitude - radius
	else
		local _, along, across, halfLength, halfWidth = orientedFalloff(point, formation)
		-- An ellipse follows the tapered formation influence instead of painting
		-- the entire oriented bounding box, which produced square material islands.
		local normalizedDistance = math.sqrt(along * along + across * across)
		signedDistance = (normalizedDistance - 1) * math.min(halfLength, halfWidth)
	end

	local blendWidth = TERRAIN.MATERIAL_BLEND_WIDTH_STUDS
	local blendProgress = (signedDistance + blendWidth * 0.5) / blendWidth
	return 1 - smoothstep(blendProgress)
end

function SamplerMethods.GetMaterial(self: any, x: number, z: number): Enum.Material
	local point = Vector2.new(x, z)
	if (point - self.manifest.center).Magnitude <= TERRAIN.CAMP_MATERIAL_RADIUS_STUDS then
		return TERRAIN.CAMP_MATERIAL
	end
	local formations = (self.manifest :: any).formations
	if type(formations) == "table" then
		local candidates = if self.useSpatialIndex
			then getSpatialCandidates(self.materialFormationGrid, x, z)
			else self.formations
		local candidateCount = if candidates == nil then 0 else #candidates
		for index = candidateCount, 1, -1 do
			local formation: FormationEntry = (candidates :: { FormationEntry })[index]
			local material = self.materialByFormationId[formation.id]
			if material == nil then
				continue
			end
			local blendWeight = getFormationMaterialBlendWeight(point, formation)
			if blendWeight >= 1 then
				return material
			elseif blendWeight > 0 then
				local noise = math.noise(
					(x + self.detailOffset.X) / TERRAIN.MATERIAL_BLEND_NOISE_WAVELENGTH_STUDS,
					(z + self.detailOffset.Y) / TERRAIN.MATERIAL_BLEND_NOISE_WAVELENGTH_STUDS,
					self.detailZ
				)
				local threshold = math.clamp(noise + 0.5, 0, 1)
				if blendWeight >= threshold then
					return material
				end
			end
		end
	end
	local _, boundaryWeight = ShieldBoundaryTerrain.Sample(self.shieldBoundaryLayout, x, z)
	if boundaryWeight >= MAP.SHIELD_BOUNDARY_TERRAIN.MATERIAL_WEIGHT_THRESHOLD then
		return MAP.SHIELD_BOUNDARY_TERRAIN.MATERIAL
	end
	return TERRAIN.PRIMARY_MATERIAL
end

function SamplerMethods.GetSurfaceNormal(self: any, x: number, z: number, sampleDistance: number?): Vector3
	local distance = sampleDistance or TERRAIN.VOXEL_RESOLUTION_STUDS
	local left = self:GetSurfaceHeight(x - distance, z)
	local right = self:GetSurfaceHeight(x + distance, z)
	local back = self:GetSurfaceHeight(x, z - distance)
	local front = self:GetSurfaceHeight(x, z + distance)
	if left == nil or right == nil or back == nil or front == nil then
		return Vector3.yAxis
	end
	return Vector3.new(left - right, distance * 2, back - front).Unit
end

function SamplerMethods.GetSlopeDegrees(self: any, x: number, z: number, sampleDistance: number?): number
	local normal = self:GetSurfaceNormal(x, z, sampleDistance)
	return math.deg(math.acos(math.clamp(normal:Dot(Vector3.yAxis), -1, 1)))
end

local function makeNoiseState(worldSeed: number, namespace: string): (Vector2, number)
	local seed = SeedUtil.DeriveSeed(worldSeed, namespace)
	return Vector2.new(seed % 100_003, math.floor(seed / 97) % 100_019), (seed % 10_000) / 100
end

local function buildTerrainStamps(manifest: WorldManifest): ({ TerrainStamp }, SpatialGrid<TerrainStamp>)
	local stamps: { TerrainStamp } = {}
	local grid: SpatialGrid<TerrainStamp> = {}
	for _, cluster in manifest.decorationClusters do
		local familyDefinition = DECOR.FAMILIES[cluster.assetFamily]
		local terrainStamp = if type(familyDefinition) == "table" then familyDefinition.terrainStamp else nil
		if type(terrainStamp) ~= "table" then
			continue
		end
		for _, placement in cluster.placements do
			local templateName = familyDefinition.templateNames[placement.variantIndex]
			local profile = terrainStamp.profilesByTemplate[templateName]
			if type(profile) ~= "table" then
				error(
					`[TerrainHeightmap] Terrain-stamp family {cluster.assetFamily} has no profile for variant {placement.variantIndex}`,
					2
				)
			end
			local stamp: TerrainStamp = {
				placement = placement,
				profile = profile,
			}
			table.insert(stamps, stamp)
			local radius = math.abs(profile.radiusStuds * placement.scale) * (1 + math.abs(profile.rimBlendRatio))
			addToSpatialGrid(grid, {
				minX = placement.x - radius,
				maxX = placement.x + radius,
				minZ = placement.z - radius,
				maxZ = placement.z + radius,
			}, stamp)
		end
	end
	return stamps, grid
end

local function buildRouteGroups(manifest: WorldManifest): ({ RouteGroup }, SpatialGrid<RouteGroup>)
	local groups: { RouteGroup } = {}
	local grid: SpatialGrid<RouteGroup> = {}
	for _, route: RaidRoute in manifest.raidRoutes do
		-- Corridor slopes use central differences one voxel to either side. Keep
		-- that complete support area on the flat core before shoulder blending.
		local halfWidth = route.widthStuds * 0.5
			+ PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
			+ TERRAIN.VOXEL_RESOLUTION_STUDS
		local influenceRadius = halfWidth
			+ math.max(
				PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS,
				PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS
			)
		local group: RouteGroup = {
			id = route.id,
			segments = {},
			bounds = {
				minX = math.huge,
				maxX = -math.huge,
				minZ = math.huge,
				maxZ = -math.huge,
			},
		}
		local bounds = group.bounds
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			local segment: RouteSegment = {
				first = Vector2.new(first.x, first.z),
				second = Vector2.new(second.x, second.z),
				firstTargetY = first.targetY,
				secondTargetY = second.targetY,
				halfWidth = halfWidth,
			}
			table.insert(group.segments, segment)
			bounds.minX = math.min(bounds.minX, first.x, second.x)
			bounds.maxX = math.max(bounds.maxX, first.x, second.x)
			bounds.minZ = math.min(bounds.minZ, first.z, second.z)
			bounds.maxZ = math.max(bounds.maxZ, first.z, second.z)
		end
		bounds.minX -= influenceRadius
		bounds.maxX += influenceRadius
		bounds.minZ -= influenceRadius
		bounds.maxZ += influenceRadius
		table.insert(groups, group)
	end
	table.sort(groups, function(first, second)
		return first.id < second.id
	end)
	for _, group in groups do
		addToSpatialGrid(grid, group.bounds, group)
	end
	return groups, grid
end

local function buildFormationGrid(formations: { FormationEntry }): SpatialGrid<FormationEntry>
	local grid: SpatialGrid<FormationEntry> = {}
	for _, formation in formations do
		addToSpatialGrid(grid, getFormationBounds(formation), formation)
	end
	return grid
end

local function buildMaterialFormationGrid(formations: { FormationEntry }): SpatialGrid<FormationEntry>
	local grid: SpatialGrid<FormationEntry> = {}
	for _, formation in formations do
		addToSpatialGrid(grid, getMaterialFormationBounds(formation), formation)
	end
	return grid
end

-- Opens the shared base-terrain cache for one map generation; see activeBaseCache.
function TerrainHeightmap.BeginBaseCache(): ()
	activeBaseCache = setmetatable({}, { __mode = "k" }) :: any
end

-- Closes it. Samplers stop reading or adding entries. A sampler made during the session can
-- outlive it unsampled (the validator's base sampler lives through terrain writing) and still
-- points at its columns, so the session is emptied here rather than left to collection.
function TerrainHeightmap.EndBaseCache(): ()
	local session = activeBaseCache
	activeBaseCache = nil
	if session == nil then
		return
	end
	for _, byKey in session do
		for _, columns in byKey do
			table.clear(columns)
		end
		table.clear(byKey)
	end
	table.clear(session)
end

-- The flat part ground (docs/specs/flat-ground.md): one surface height everywhere inside the
-- level-5 reveal boundary, the edge ring's slope just outside it, nothing past the Terrain radius.
-- Every placer that trusts the sampler (sites, rocks, decor, deposits, camp, intro) then lands on
-- the plates FlatGroundWriter builds.
local FlatSamplerMethods = {}

function FlatSamplerMethods.GetSurfaceHeight(self: any, x: number, z: number): number?
	local dx = x - self.centerX
	local dz = z - self.centerZ
	return FlatGroundRules.SurfaceHeightAt(
		math.sqrt(dx * dx + dz * dz),
		FLAT_GROUND.SURFACE_Y,
		FLAT_RING_INNER_RADIUS,
		TERRAIN_RADIUS,
		FLAT_RING_HEIGHT
	)
end

function FlatSamplerMethods.GetMaterial(_self: any, _x: number, _z: number): Enum.Material
	return FLAT_GROUND.MATERIAL
end

function FlatSamplerMethods.GetSurfaceNormal(self: any, x: number, z: number, sampleDistance: number?): Vector3
	local distance = sampleDistance or TERRAIN.VOXEL_RESOLUTION_STUDS
	local dx = x - self.centerX
	local dz = z - self.centerZ
	if dx * dx + dz * dz <= (FLAT_RING_INNER_RADIUS - distance) ^ 2 then
		return Vector3.yAxis
	end
	return SamplerMethods.GetSurfaceNormal(self, x, z, sampleDistance)
end

function FlatSamplerMethods.GetSlopeDegrees(self: any, x: number, z: number, sampleDistance: number?): number
	local normal = FlatSamplerMethods.GetSurfaceNormal(self, x, z, sampleDistance)
	return math.deg(math.acos(math.clamp(normal:Dot(Vector3.yAxis), -1, 1)))
end

function TerrainHeightmap.GetGroundMode(): string
	return sessionGroundMode or groundModeOverride or MAP.GROUND_MODE
end

-- MapGenerationSystem pins the mode it read for one generation attempt; every sampler built
-- until EndGroundModeSession uses it. Returns the pinned mode.
function TerrainHeightmap.BeginGroundModeSession(): string
	local mode = TerrainHeightmap.GetGroundMode()
	sessionGroundMode = mode
	return mode
end

function TerrainHeightmap.EndGroundModeSession(): ()
	sessionGroundMode = nil
end

function TerrainHeightmap.IsFlatGround(): boolean
	return TerrainHeightmap.GetGroundMode() == "FlatParts"
end

-- Tests of Terrain relief pin "Terrain" (and restore nil) so they keep running in flat mode.
function TerrainHeightmap.SetGroundModeOverrideForTests(mode: string?)
	if mode ~= nil and mode ~= "FlatParts" and mode ~= "Terrain" then
		error(`[TerrainHeightmap] Unknown ground mode {mode}`, 2)
	end
	groundModeOverride = mode
end

function TerrainHeightmap.newFlat(manifest: WorldManifest): Sampler
	return setmetatable({
		manifest = manifest,
		centerX = manifest.center.X,
		centerZ = manifest.center.Y,
	}, { __index = FlatSamplerMethods }) :: any
end

function TerrainHeightmap.new(
	manifest: WorldManifest,
	includePOIPads: boolean?,
	useSpatialIndexForTests: boolean?,
	includeTerrainStamps: boolean?
): Sampler
	if TerrainHeightmap.IsFlatGround() then
		return TerrainHeightmap.newFlat(manifest)
	end
	local regionalOffset, regionalZ = makeNoiseState(manifest.worldSeed, "Terrain:Regional")
	local broadOffset, broadZ = makeNoiseState(manifest.worldSeed, "Terrain:Broad")
	local detailOffset, detailZ = makeNoiseState(manifest.worldSeed, "Terrain:Detail")
	local formations = manifest.formations or {}
	local terrainStamps: { TerrainStamp }
	local terrainStampGrid: SpatialGrid<TerrainStamp>
	if includeTerrainStamps == false then
		terrainStamps = {}
		terrainStampGrid = {}
	else
		terrainStamps, terrainStampGrid = buildTerrainStamps(manifest)
	end
	local routeGroups, routeGroupGrid = buildRouteGroups(manifest)
	local raidRoutes = (manifest :: any).raidRoutes
	local self: any = setmetatable({
		manifest = manifest,
		useSpatialIndex = useSpatialIndexForTests ~= false,
		-- Base-terrain session identity: the routes table, then seed, centre and index mode.
		baseCacheRoutes = if type(raidRoutes) == "table" and #raidRoutes > 0 then raidRoutes else nil,
		baseCacheKey = string.format(
			"%s|%.17g|%.17g|%s",
			tostring(manifest.worldSeed),
			manifest.center.X,
			manifest.center.Y,
			tostring(useSpatialIndexForTests ~= false)
		),
		baseSession = nil,
		baseColumns = nil,
		formations = formations,
		formationGrid = buildFormationGrid(formations),
		materialFormationGrid = buildMaterialFormationGrid(formations),
		materialByFormationId = buildFormationMaterialById(formations),
		terrainStamps = terrainStamps,
		terrainStampGrid = terrainStampGrid,
		shieldBoundaryLayout = ShieldBoundaryTerrain.Build(manifest.worldSeed, manifest.center),
		routeGroups = routeGroups,
		routeGroupGrid = routeGroupGrid,
		regionalOffset = regionalOffset,
		regionalZ = regionalZ,
		broadOffset = broadOffset,
		broadZ = broadZ,
		detailOffset = detailOffset,
		detailZ = detailZ,
		pads = {},
	}, { __index = SamplerMethods })
	local pads: { Pad } = self.pads
	if includePOIPads ~= false then
		for _, poi in manifest.pois do
			-- An ungraded site (the Crashed Probe) leaves the ground as it is.
			if poi.gradesTerrain == false then
				continue
			end
			local targetHeight = sampleUnpadded(self, poi.x, poi.z)
			if targetHeight == nil then
				error(`[TerrainHeightmap] POI {poi.instanceId} has no Terrain surface`, 2)
			end
			table.insert(pads, {
				poi = poi,
				targetHeight = targetHeight,
			})
		end
	end
	return self :: Sampler
end

return table.freeze(TerrainHeightmap)
