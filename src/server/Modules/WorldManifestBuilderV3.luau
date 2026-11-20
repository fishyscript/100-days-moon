--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local FormationGeometry = require(ReplicatedStorage.Shared.Modules.FormationGeometry)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local ResourceAllocator = require(script.Parent.ResourceAllocator)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)
local Types = require(script.Parent.MapGenerationTypes)
local OutcropManifestBuilder = require(script.Parent.OutcropManifestBuilder)
local CrashedProbePlacement = require(script.Parent.CrashedProbePlacement)

type CaveManifestEntry = Types.CaveManifestEntry
type CaveResourceSocket = Types.CaveResourceSocket
type DecorationCluster = Types.DecorationCluster
type DecorationSocket = Types.DecorationSocket
type SurfaceDecorOmission = Types.SurfaceDecorOmission
type DecorClearancePoint = {
	x: number,
	z: number,
	sourceSocketId: string,
}
type FormationEntry = Types.FormationEntry
type FormationSocket = Types.FormationSocket
type LocalInfluenceShape = FormationGeometry.LocalInfluenceShape
type OreRegionManifestEntry = Types.OreRegionManifestEntry
type POIAssetMetadata = Types.POIAssetMetadata
type POIManifestEntry = Types.POIManifestEntry
type POISocket = Types.POISocket
type POIPadGeometry = TerrainHeightmap.POIPadGeometry
type RaidRoute = Types.RaidRoute
type ResourceDemandSummary = Types.ResourceDemandSummary
type ResourceEntry = Types.ResourceEntry
type SocketLayoutOptions = ResourceAllocator.SocketLayoutOptions
type SectorDefinition = Types.SectorDefinition
type TerrainFeature = Types.TerrainFeature
type WorldManifest = Types.WorldManifest

export type BuildOptions = {
	worldSeed: number,
	center: Vector2,
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	raidDirections: { Vector2 },
	partySize: number?,
	coverageRepairObserver: ((depth: number, formationId: string) -> ())?,
	-- Test hook: the Crashed Probe's placement plan, allocation checks and decor builds (flag on).
	campRingObserver: ((event: string, detail: string?) -> ())?,
	levelOneRandomAttemptLimitForTest: number?,
	computationCheckpoint: (() -> ())?,
}

type FormationDefinition = { [string]: any }
type DecorClusterCandidate = {
	id: string,
	assetFamily: string,
	formation: FormationEntry?,
	revealLevel: number,
	sectorId: string,
	collisionClass: string,
	placements: { Types.DecorationPlacement },
	minimumCount: number,
	catalogMinimumSatisfied: boolean,
	primitivePartBudget: number,
	maximumMapParts: number,
	rank: number,
}
type DecorFormationPlan = {
	formation: FormationEntry,
	candidates: { DecorClusterCandidate },
}
type PostCoverageFormationState = {
	surfaceDecorOmission: SurfaceDecorOmission?,
}
type DecorCoverageSelection = {
	plan: DecorFormationPlan,
	candidate: DecorClusterCandidate,
	count: number,
}
type DecorCoverageReplacement = {
	selection: DecorCoverageSelection,
	replacement: DecorClusterCandidate,
}
type DecorFillAction = {
	candidate: DecorClusterCandidate,
	count: number,
	cost: number,
	newCluster: boolean,
	projectedUtilization: number,
	rank: number,
}
type DecorSelectionAdjustment = {
	candidate: DecorClusterCandidate,
	countDelta: number,
}
type POIReservation = {
	poiId: string,
	ordinal: number,
	formationId: string,
	point: Vector2,
	yawRadians: number,
	asset: POIAssetMetadata,
	revealLevel: number,
	minimumSpacingStuds: number,
	maximumSlopeDegrees: number,
	minimumSurfaceY: number?,
}
type ProjectedCaveResourceSocket = {
	idSuffix: string,
	resourceType: string,
	habitat: string,
	positionXZ: Vector2,
	standingXZ: Vector2,
	normalXZ: Vector2?,
	yawRadians: number,
}
type ProjectedCaveDecorationPlacement = {
	positionXZ: Vector2,
	yawRadians: number,
	variantIndex: number,
}
type CaveContentProjection = {
	caveId: string,
	kind: string,
	entranceXZ: Vector2,
	directionXZ: Vector2,
	tunnelYawRadians: number,
	chamberCenterXZ: Vector2,
	chamberYawRadians: number,
	chamberSize: Vector3,
	entranceWidthStuds: number,
	resourceSockets: { ProjectedCaveResourceSocket },
	decorationPlacements: { ProjectedCaveDecorationPlacement },
}
type FindHostPOIReservation = (
	worldSeed: number,
	center: Vector2,
	poiId: string,
	ordinal: number,
	assets: { POIAssetMetadata },
	hostFormation: FormationEntry,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	sampler: TerrainHeightmap.Sampler
) -> POIReservation?
type ReservationsRemainSafe = (
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	changedFormation: FormationEntry?
) -> boolean
type FormationHasPreResourceDecorWitness = (
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	formation: FormationEntry
) -> boolean

local WorldManifestBuilderV3 = {}

local MAP = GameConfig.MAP_GENERATION
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local FORMATIONS = MAP.FORMATIONS
local REGIONS = MAP.REGIONS
local POIS = GameConfig.POIS
local CRASHED_PROBE_PLACEMENT = GameConfig.CRASHED_PROBE.PLACEMENT
local CRIMSONITE = ResourceCatalog.CRIMSONITE
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local TAU = math.pi * 2
local EPSILON = 1e-6
-- Required surface coverage may use the global hard reserve, but it must leave
-- the configured IndustrialDebris allowance available for the cave cluster
-- that is appended after surface decoration planning.
local REQUIRED_COVERAGE_MAXIMUM_SURFACE_PARTS = math.min(
	MAP.DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_PARTS,
	MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS - MAP.DECOR.FAMILIES.IndustrialDebris.maximumMapParts
)
-- The enabled POI types each host formation carries, in POIS.ORDER. A formation may host
-- more than one type (the Lava Tube shares the level-3 escarpment with a drill site); its
-- reservations are then made type by type in this order, each clear of the ones before.
local POI_IDS_BY_HOST_FORMATION: { [string]: { string } } = {}
local POI_ORDER_INDEX: { [string]: number } = {}
for index, poiId in POIS.ORDER do
	local definition = POIS.DEFINITIONS[poiId]
	POI_ORDER_INDEX[poiId] = index
	if definition.enabled then
		for _, hostFormationId in definition.hostFormationIdsByOrdinal do
			local hosted = POI_IDS_BY_HOST_FORMATION[hostFormationId]
			if hosted == nil then
				POI_IDS_BY_HOST_FORMATION[hostFormationId] = { poiId }
			elseif not table.find(hosted, poiId) then
				table.insert(hosted, poiId)
			end
		end
	end
end

local findHostPOIReservation: FindHostPOIReservation
local reservationsRemainSafe: ReservationsRemainSafe
local formationHasPreResourceDecorWitness: FormationHasPreResourceDecorWitness
local makeReservedPOIEntries: ({ [string]: POIReservation }) -> { POIManifestEntry }

local function canFitRequiredCoveragePartBudget(estimatedParts: number, additionalParts: number): boolean
	return estimatedParts >= 0
		and additionalParts >= 0
		and estimatedParts + additionalParts <= REQUIRED_COVERAGE_MAXIMUM_SURFACE_PARTS
end

local function shouldContinueDecorationDensityFill(estimatedParts: number, hasSafeCandidate: boolean): boolean
	return estimatedParts < MAP.DECOR.BUDGETS.TARGET_MINIMUM_PARTS and hasSafeCandidate
end

local function isPostCoverageFormationEligible(formation: PostCoverageFormationState?): boolean
	return formation == nil or formation.surfaceDecorOmission == nil
end

local function getPOIReservationKey(poiId: string, ordinal: number): string
	return `{poiId}:{ordinal}`
end

local function getOrderedPOIReservations(reservations: { [string]: POIReservation }): { POIReservation }
	local ordered: { POIReservation } = {}
	for _, reservation in reservations do
		table.insert(ordered, reservation)
	end
	table.sort(ordered, function(first, second)
		local firstIndex = POI_ORDER_INDEX[first.poiId] or math.huge
		local secondIndex = POI_ORDER_INDEX[second.poiId] or math.huge
		if firstIndex ~= secondIndex then
			return firstIndex < secondIndex
		end
		return first.ordinal < second.ordinal
	end)
	return ordered
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function round(value: number): string
	return string.format("%.3f", value)
end

local function normalizeAngle(value: number): number
	return value % TAU
end

local function sampleAnnulus(random: Random, center: Vector2, minimumRadius: number, maximumRadius: number): Vector2
	if maximumRadius <= minimumRadius then
		error("[WorldManifestBuilderV3] Invalid annulus", 3)
	end
	local radius = math.sqrt(random:NextNumber(minimumRadius ^ 2, maximumRadius ^ 2))
	local angle = random:NextNumber(0, TAU)
	return center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
end

local function sampleRange(random: Random, rawRange: any, fallback: number): number
	if type(rawRange) ~= "table" then
		return fallback
	end
	local minimum = rawRange.minimum
	local maximum = rawRange.maximum
	if not isFinite(minimum) or not isFinite(maximum) or maximum < minimum then
		error("[WorldManifestBuilderV3] Formation profile contains an invalid numeric range", 3)
	end
	return random:NextNumber(minimum, maximum)
end

local function getMinimumFormationRadius(archetype: string): number
	local definition: FormationDefinition = FORMATIONS.ARCHETYPES[archetype]
	local profile = definition.profile
	local radiusRange = profile.radiusStuds
	if type(radiusRange) == "table" and radiusRange.minimum > 0 then
		return radiusRange.minimum
	end
	local lengthRange = profile.lengthStuds
	local widthRange = profile.widthStuds
	local minimumLength = if type(lengthRange) == "table" then lengthRange.minimum else 0
	local minimumWidth = if type(widthRange) == "table" then widthRange.minimum else 0
	return math.sqrt((minimumLength * 0.5) ^ 2 + (minimumWidth * 0.5) ^ 2)
end

local function chooseFromArray(random: Random, values: { any }, fallback: any): any
	if #values == 0 then
		return fallback
	end
	return values[random:NextInteger(1, #values)]
end

local function chooseWeighted(random: Random, weights: { [string]: number }, order: { string }): string
	local total = 0
	for _, id in order do
		local weight = weights[id]
		if type(weight) == "number" and weight > 0 then
			total += weight
		end
	end
	if total <= 0 then
		error("[WorldManifestBuilderV3] Weighted selection has no positive candidates", 3)
	end
	local roll = random:NextNumber(0, total)
	local cumulative = 0
	for _, id in order do
		local weight = weights[id]
		if type(weight) == "number" and weight > 0 then
			cumulative += weight
			if roll <= cumulative then
				return id
			end
		end
	end
	return order[#order]
end

local function distanceToRouteSegment(point: Vector2, first: Vector2, second: Vector2): number
	local segment = second - first
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - first).Magnitude
	end
	local progress = math.clamp((point - first):Dot(segment) / lengthSquared, 0, 1)
	return (point - (first + segment * progress)).Magnitude
end

local function distanceToRoutePaths(point: Vector2, routes: { RaidRoute }): number
	local best = math.huge
	for _, route in routes do
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			best = math.min(
				best,
				distanceToRouteSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
			)
		end
	end
	return best
end

local function cross2D(first: Vector2, second: Vector2): number
	return first.X * second.Y - first.Y * second.X
end

local function segmentsIntersect(
	firstStart: Vector2,
	firstEnd: Vector2,
	secondStart: Vector2,
	secondEnd: Vector2
): boolean
	local firstDirection = firstEnd - firstStart
	local secondDirection = secondEnd - secondStart
	local denominator = cross2D(firstDirection, secondDirection)
	if math.abs(denominator) <= EPSILON then
		return false
	end
	local delta = secondStart - firstStart
	local firstProgress = cross2D(delta, secondDirection) / denominator
	local secondProgress = cross2D(delta, firstDirection) / denominator
	return firstProgress >= 0 and firstProgress <= 1 and secondProgress >= 0 and secondProgress <= 1
end

local function distanceBetweenSegments(
	firstStart: Vector2,
	firstEnd: Vector2,
	secondStart: Vector2,
	secondEnd: Vector2
): number
	if segmentsIntersect(firstStart, firstEnd, secondStart, secondEnd) then
		return 0
	end
	return math.min(
		distanceToRouteSegment(firstStart, secondStart, secondEnd),
		distanceToRouteSegment(firstEnd, secondStart, secondEnd),
		distanceToRouteSegment(secondStart, firstStart, firstEnd),
		distanceToRouteSegment(secondEnd, firstStart, firstEnd)
	)
end

local function isSharpFormationClearOfRouteShoulders(candidate: FormationEntry, routes: { RaidRoute }): boolean
	if candidate.profileVariant ~= "Rille" and candidate.profileVariant ~= "Trench" then
		return true
	end
	local direction = Vector2.new(math.cos(candidate.yawRadians), math.sin(candidate.yawRadians))
	local center = Vector2.new(candidate.x, candidate.z)
	local halfLength = candidate.length * 0.5
	local firstFormationEnd = center - direction * halfLength
	local secondFormationEnd = center + direction * halfLength
	local formationHalfWidth = candidate.width * 0.5 * TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO
	for _, route in routes do
		local protectedDistance = route.widthStuds * 0.5
			+ PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
			+ PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS
			+ formationHalfWidth
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			if
				distanceBetweenSegments(
					firstFormationEnd,
					secondFormationEnd,
					Vector2.new(first.x, first.z),
					Vector2.new(second.x, second.z)
				) < protectedDistance
			then
				return false
			end
		end
	end
	return true
end

local function buildSectors(center: Vector2): { SectorDefinition }
	local count = REGIONS.SECTOR_COUNT
	if type(count) ~= "number" or count < 6 or count % 1 ~= 0 then
		error("[WorldManifestBuilderV3] REGIONS.SECTOR_COUNT must be an integer of at least six", 2)
	end
	local sectors: { SectorDefinition } = table.create(count)
	local width = TAU / count
	for index = 1, count do
		local dominantLevel = 1 + ((index - 1) % MAX_LEVEL)
		sectors[index] = {
			id = `Sector_{string.format("%02d", index)}`,
			index = index,
			startAngleRadians = -math.pi + (index - 1) * width,
			centerAngleRadians = -math.pi + (index - 0.5) * width,
			endAngleRadians = -math.pi + index * width,
			dominantRevealLevel = dominantLevel,
			regionId = REGIONS.BY_LEVEL[dominantLevel],
		}
	end
	return sectors
end

local function getSectorId(point: Vector2, center: Vector2, sectors: { SectorDefinition }): string
	local angle = normalizeAngle(math.atan2(point.Y - center.Y, point.X - center.X) + math.pi)
	local index = math.clamp(math.floor(angle / TAU * #sectors) + 1, 1, #sectors)
	return sectors[index].id
end

local function getPartySizeTier(partySize: number): string
	if partySize <= 1 then
		return "Solo"
	elseif partySize <= 3 then
		return "SmallCrew"
	elseif partySize < MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE then
		return "LargeCrew"
	end
	return "FullCrew"
end

local function makeEmptyDemand(partySize: number): ResourceDemandSummary
	return {
		partySize = partySize,
		partySizeTier = getPartySizeTier(partySize),
		sharedFuelRawDemand = 0,
		targetFuelRawYield = 0,
		perPlayerRecipeDemand = {},
		guaranteedYieldByResource = {},
		bonusYieldByResource = {},
	}
end

local function makeProvisionalManifest(
	worldSeed: number,
	center: Vector2,
	partySize: number,
	sectors: { SectorDefinition },
	raidDirections: { Vector2 },
	raidRoutes: { RaidRoute },
	formations: { FormationEntry },
	pois: { POIManifestEntry }?
): WorldManifest
	return (
		{
			worldSeed = worldSeed,
			generationVersion = MAP.GENERATION_VERSION,
			assetSetVersion = MAP.ASSET_SET_VERSION,
			center = center,
			partySize = partySize,
			partySizeTier = getPartySizeTier(partySize),
			subsystemSeeds = {},
			sectors = sectors,
			raidDirections = raidDirections,
			raidRoutes = raidRoutes,
			digest = "",
			formations = formations,
			terrainFeatures = {},
			pois = pois or {},
			resources = {},
			resourceDemand = makeEmptyDemand(partySize),
			decorationClusters = {},
			caves = {},
			oreRegions = {},
			outcrops = {},
		} :: any
	) :: WorldManifest
end

local function buildRaidRoutes(
	worldSeed: number,
	center: Vector2,
	partySize: number,
	sectors: { SectorDefinition },
	raidDirections: { Vector2 }
): { RaidRoute }
	local rawManifest = makeProvisionalManifest(worldSeed, center, partySize, sectors, {}, {}, {})
	local rawSampler = TerrainHeightmap.new(rawManifest, false)
	local result: { RaidRoute } = {}
	local pointCount = PLACEMENT.RAID_ROUTE_CONTROL_POINT_COUNT
	for directionIndex, rawDirection in raidDirections do
		if rawDirection.Magnitude <= EPSILON then
			error(`[WorldManifestBuilderV3] Raid direction {directionIndex} has no length`, 2)
		end
		local direction = rawDirection.Unit
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		local random = SeedUtil.NewRandom(worldSeed, `RaidRoute:{directionIndex}`)
		local firstWave = random:NextNumber(
			-PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS,
			PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS
		)
		local secondWave = random:NextNumber(
			-PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS * 0.45,
			PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS * 0.45
		)
		local points = table.create(pointCount)
		local previousPoint: Vector2? = nil
		local previousHeight = TERRAIN.BASE_SURFACE_Y
		for pointIndex = 1, pointCount do
			local progress = (pointIndex - 1) / (pointCount - 1)
			local along = progress * PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS
			local lateral = math.sin(progress * math.pi) * firstWave + math.sin(progress * math.pi * 2) * secondWave
			lateral = math.clamp(
				lateral,
				-PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS,
				PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS
			)
			local point = center + direction * along + perpendicular * lateral
			local sampledHeight = rawSampler:GetSurfaceHeight(point.X, point.Y) or TERRAIN.BASE_SURFACE_Y
			if previousPoint ~= nil then
				local maximumDelta = (point - (previousPoint :: Vector2)).Magnitude
					* math.tan(math.rad(TERRAIN.TARGET_RAID_CORRIDOR_SLOPE_DEGREES))
				sampledHeight = math.clamp(sampledHeight, previousHeight - maximumDelta, previousHeight + maximumDelta)
			else
				sampledHeight = TERRAIN.BASE_SURFACE_Y
			end
			points[pointIndex] = {
				x = point.X,
				z = point.Y,
				targetY = sampledHeight,
			}
			previousPoint = point
			previousHeight = sampledHeight
		end
		table.insert(result, {
			id = `RaidRoute_{string.format("%02d", directionIndex)}`,
			directionIndex = directionIndex,
			revealLevel = 1,
			widthStuds = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS,
			points = points,
			maximumSlopeDegrees = TERRAIN.TARGET_RAID_CORRIDOR_SLOPE_DEGREES,
			slopeValidated = true,
			obstructionStatus = "Clear",
		})
	end
	return result
end

local function makeFormation(
	id: string,
	archetype: string,
	revealLevel: number,
	point: Vector2,
	yawRadians: number,
	sectorId: string,
	random: Random
): FormationEntry
	local definition: FormationDefinition = FORMATIONS.ARCHETYPES[archetype]
	if type(definition) ~= "table" then
		error(`[WorldManifestBuilderV3] Unknown formation archetype {archetype}`, 3)
	end
	local profile = definition.profile
	local radius = sampleRange(random, profile.radiusStuds, 0)
	local length = sampleRange(random, profile.lengthStuds, 0)
	local width = sampleRange(random, profile.widthStuds, 0)
	if radius <= 0 then
		radius = math.sqrt((length * 0.5) ^ 2 + (width * 0.5) ^ 2)
	end
	local depth = sampleRange(random, profile.depthStuds, sampleRange(random, profile.groundDepressionStuds, 0))
	local height = sampleRange(random, profile.heightStuds, 0)
	local rimHeight = sampleRange(random, profile.rimHeightStuds, sampleRange(random, profile.edgeHeightStuds, 0))
	local centralUpliftHeight = sampleRange(random, profile.centralPeakHeightStuds, 0)
	local gapDegrees = sampleRange(random, profile.brokenRimGapDegrees, 18)
	if rimHeight <= 0 and (definition.profileKind == "Rille" or definition.profileKind == "Trench") then
		rimHeight = depth * 0.18
	end
	local halfWidth = if width > 0 then width * 0.5 else radius
	local isMajor = definition.scaleClass == "Major"
	local isMajorCrater = isMajor
		and revealLevel >= FORMATIONS.MAJOR_CRATER_RIM_MINIMUM_LEVEL
		and (definition.profileKind == "Crater" or definition.profileKind == "AnomalyCrater")
	local rimBlendRatio = if isMajorCrater
		then FORMATIONS.MAJOR_CRATER_RIM_BLEND_RATIO
		else TERRAIN.CRATER_RIM_BLEND_RATIO
	local featureSlopeRatio = math.tan(math.rad(TERRAIN.MAX_FEATURE_SLOPE_DEGREES * 0.72))
	local safeRise = featureSlopeRatio * math.max(halfWidth, 1) / 1.5
	local safeRadialRise = featureSlopeRatio * math.max(radius * rimBlendRatio, 1) / 1.5
	if definition.profileKind == "Escarpment" then
		-- The shelf reserves a flat crest; the remaining shoulder carries the rise.
		-- Smoothstep has a maximum derivative of 1.5, and this profile has no crest gain.
		local shoulderWidth = halfWidth * (1 - FORMATIONS.ESCARPMENT_CREST_PLATEAU_RATIO)
		local slopeRatio =
			math.tan(math.rad(TERRAIN.MAX_FEATURE_SLOPE_DEGREES * FORMATIONS.ESCARPMENT_SLOPE_BUDGET_RATIO))
		safeRise = slopeRatio * math.max(math.min(shoulderWidth, length * 0.5), 1) / 1.5
	end
	height = math.min(height, safeRise)
	local widthVariationBase = if isMajor
		then FORMATIONS.MAJOR_RILLE_WIDTH_VARIATION_BASE
		else FORMATIONS.FRACTURE_WIDTH_VARIATION_BASE
	local widthVariationAmplitude = if isMajor
		then FORMATIONS.MAJOR_RILLE_WIDTH_VARIATION_AMPLITUDE
		else FORMATIONS.FRACTURE_WIDTH_VARIATION_AMPLITUDE
	if definition.profileKind == "Rille" or definition.profileKind == "Trench" then
		-- Fractures change across their narrow width, not across their much larger
		-- bounding radius. Budget both the trench wall and lip against that axis.
		local fractureSlopeRatio = math.tan(
			math.rad(
				TERRAIN.MAX_FEATURE_SLOPE_DEGREES * (if isMajor then FORMATIONS.MAJOR_RILLE_SLOPE_BUDGET_RATIO else 0.5)
			)
		)
		local minimumWidthVariation = widthVariationBase - widthVariationAmplitude
		local safeFractureDepth = fractureSlopeRatio * math.max(halfWidth * minimumWidthVariation, 1) / 1.5
		local lipSlopeRatio = math.tan(math.rad(TERRAIN.MAX_FEATURE_SLOPE_DEGREES * 0.5))
		local safeLipHeight = lipSlopeRatio * math.max(halfWidth * 0.28, 1) / 1.5
		depth = math.min(depth, safeFractureDepth)
		rimHeight = math.min(rimHeight, safeLipHeight)
	else
		depth = math.min(depth, math.max(safeRise, safeRadialRise * 1.4))
		rimHeight = math.min(rimHeight, safeRadialRise)
	end
	local upliftRadius = math.max(radius * 0.2, 1)
	local safeUpliftHeight = featureSlopeRatio * upliftRadius / 1.5
	centralUpliftHeight = math.min(centralUpliftHeight, safeUpliftHeight)
	local materialFamily = chooseFromArray(random, definition.materials, "LunarRegolith")
	if archetype == "OuterAnomalyCrater" then
		materialFamily = "AlteredRegolith"
	end
	return {
		id = id,
		archetype = archetype,
		scaleClass = definition.scaleClass,
		x = point.X,
		z = point.Y,
		yawRadians = yawRadians,
		radius = radius,
		length = length,
		width = width,
		depth = depth,
		height = height,
		rimHeight = rimHeight,
		revealLevel = revealLevel,
		sectorId = sectorId,
		parentFormationId = nil,
		profileVariant = definition.profileKind,
		profileParameters = {
			rimBlendRatio = rimBlendRatio,
			crestPlateauRatio = FORMATIONS.ESCARPMENT_CREST_PLATEAU_RATIO,
			narrowWidthRatio = FORMATIONS.EJECTA_FAN_NARROW_WIDTH_RATIO,
			widthVariationBase = widthVariationBase,
			widthVariationAmplitude = widthVariationAmplitude,
			rimBreakAngleRadians = yawRadians + math.pi,
			rimBreakWidthRadians = math.rad(gapDegrees),
			centralUpliftHeightStuds = centralUpliftHeight,
			centralUpliftRadiusRatio = if centralUpliftHeight > 0 then 0.2 else 0,
			slopeAsymmetry = random:NextNumber(-0.22, 0.22),
		},
		materialFamily = materialFamily,
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {
			WalkableRoutes = true,
			AllowsCover = true,
			MajorLandmark = definition.scaleClass == "Major",
		},
	}
end

local function cloneFormationWithRouteFallbackYaw(source: FormationEntry, yawRadians: number): FormationEntry
	local candidate = table.clone(source)
	candidate.yawRadians = normalizeAngle(yawRadians)
	candidate.profileParameters = table.clone(source.profileParameters)
	candidate.profileParameters.rimBreakAngleRadians = candidate.yawRadians + math.pi
	candidate.resourceSockets = {}
	candidate.decorationSockets = {}
	candidate.poiSockets = {}
	candidate.navigationTags = table.clone(source.navigationTags)
	candidate.navigationTags.RouteYawFallback = true
	return candidate
end

local function canPlaceFormation(
	candidate: FormationEntry,
	center: Vector2,
	existing: { FormationEntry },
	routes: { RaidRoute }
): boolean
	local point = Vector2.new(candidate.x, candidate.z)
	local distanceFromCamp = (point - center).Magnitude
	local protectedRadius = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS
		+ TERRAIN.CENTRAL_BLEND_WIDTH_STUDS
		+ math.min(candidate.radius * 0.24, 36)
	if distanceFromCamp < protectedRadius then
		return false
	end
	local terrainRadius = WorldGeometry.GetRevealRadius(MAX_LEVEL) + TERRAIN.BACKING_MARGIN_STUDS
	if distanceFromCamp + candidate.radius * 0.55 > terrainRadius then
		return false
	end
	if
		(candidate.id == "FractureRilleLandmark" or candidate.id == "CrimsonAnomaly")
		and distanceToRoutePaths(point, routes)
			< 64 + PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + MAP.RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS
	then
		return false
	end
	if not isSharpFormationClearOfRouteShoulders(candidate, routes) then
		return false
	end
	for _, placed in existing do
		local centerDistance = (point - Vector2.new(placed.x, placed.z)).Magnitude
		local factor = if candidate.scaleClass == "Major" and placed.scaleClass == "Major"
			then FORMATIONS.OVERLAP_RULES.MAJOR_MINIMUM_CENTER_SPACING_SCALE
			else FORMATIONS.OVERLAP_RULES.MEDIUM_MINIMUM_CENTER_SPACING_SCALE
		if centerDistance < (candidate.radius + placed.radius) * factor then
			return false
		end
	end
	return true
end

type CachedFormationInfluence = {
	formation: FormationEntry,
	shape: LocalInfluenceShape,
	center: Vector2,
	cosine: number,
	sine: number,
}

local function cacheFormationInfluence(formation: FormationEntry): CachedFormationInfluence
	return {
		formation = formation,
		shape = FormationGeometry.GetLocalInfluenceShape(formation),
		center = Vector2.new(formation.x, formation.z),
		cosine = math.cos(formation.yawRadians),
		sine = math.sin(formation.yawRadians),
	}
end

local function getFormationInfluenceExtents(cached: CachedFormationInfluence): Vector2
	local shape = cached.shape
	if shape.kind == "Circle" then
		return Vector2.new(shape.radius, shape.radius)
	end
	local halfSize = shape.halfSize :: Vector2
	local cosine = math.abs(cached.cosine)
	local sine = math.abs(cached.sine)
	return Vector2.new(cosine * halfSize.X + sine * halfSize.Y, sine * halfSize.X + cosine * halfSize.Y)
end

local function pointIsWithinFormationInfluence(
	cached: CachedFormationInfluence,
	point: Vector2,
	paddingStuds: number
): boolean
	local delta = point - cached.center
	local shape = cached.shape
	if shape.kind == "Circle" then
		return delta.Magnitude <= shape.radius + paddingStuds
	end
	local localX = delta.X * cached.cosine + delta.Y * cached.sine
	local localZ = -delta.X * cached.sine + delta.Y * cached.cosine
	local halfSize = shape.halfSize :: Vector2
	return math.abs(localX) <= halfSize.X + paddingStuds and math.abs(localZ) <= halfSize.Y + paddingStuds
end

local function formationLocalPointToWorld(cached: CachedFormationInfluence, localPoint: Vector2): Vector2
	return cached.center
		+ Vector2.new(
			localPoint.X * cached.cosine - localPoint.Y * cached.sine,
			localPoint.X * cached.sine + localPoint.Y * cached.cosine
		)
end

local function formationArchetypeHasWord(formation: FormationEntry, word: string): boolean
	return string.find(string.lower(formation.archetype), string.lower(word), 1, true) ~= nil
end

local function formationProfileNumber(formation: FormationEntry, key: string, fallback: number): number
	local value = formation.profileParameters[key]
	return if type(value) == "number" and isFinite(value) then value else fallback
end

local function cacheCandidateSampler(sampler: TerrainHeightmap.Sampler): TerrainHeightmap.Sampler
	local uncached = sampler.GetSurfaceHeight
	local columns: { [number]: { [number]: number } } = {}
	-- Adjacent lattice slopes share stencil heights. This exact-coordinate cache
	-- belongs only to one immutable candidate sampler and dies with its proof.
	sampler.GetSurfaceHeight = function(self: TerrainHeightmap.Sampler, x: number, z: number): number?
		local column = columns[x]
		if column ~= nil then
			local value = column[z]
			if value ~= nil then
				return value
			end
		else
			column = {}
			columns[x] = column
		end
		local value = uncached(self, x, z)
		if value ~= nil then
			column[z] = value
		end
		return value
	end
	return sampler
end

local function isFormationCompositionSlopeSafe(
	worldSeed: number,
	center: Vector2,
	existing: { FormationEntry },
	candidate: FormationEntry,
	routes: { RaidRoute }?
): boolean
	local sampleSpacing = TERRAIN.VOXEL_RESOLUTION_STUDS
	local candidateCenter = Vector2.new(candidate.x, candidate.z)
	local candidateBroadRadius = FormationGeometry.GetHostBroadPhaseRadius(candidate)
	local candidateInfluence = cacheFormationInfluence(candidate)
	local overlapping: { CachedFormationInfluence } = {}
	for _, formation in existing do
		local centerDistance = (candidateCenter - Vector2.new(formation.x, formation.z)).Magnitude
		local broadRadius = FormationGeometry.GetHostBroadPhaseRadius(formation)
		if centerDistance <= candidateBroadRadius + broadRadius + sampleSpacing * 2 then
			table.insert(overlapping, cacheFormationInfluence(formation))
		end
	end
	local routeInfluences: { { first: Vector2, second: Vector2, radius: number } } = {}
	local resolvedRoutes: { RaidRoute } = routes or {}
	local candidateRouteBroadRadius = if candidateInfluence.shape.kind == "Circle"
		then (candidateInfluence.shape.radius :: number) + sampleSpacing
		else ((candidateInfluence.shape.halfSize :: Vector2) + Vector2.new(sampleSpacing, sampleSpacing)).Magnitude
	for _, route in resolvedRoutes do
		local radius = route.widthStuds * 0.5
			+ PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
			+ sampleSpacing * 2
			+ math.max(
				PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS,
				PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS
			)
		for index = 1, #route.points - 1 do
			local firstPoint = route.points[index]
			local secondPoint = route.points[index + 1]
			local first = Vector2.new(firstPoint.x, firstPoint.z)
			local second = Vector2.new(secondPoint.x, secondPoint.z)
			if distanceToRouteSegment(candidateCenter, first, second) <= candidateRouteBroadRadius + radius then
				table.insert(routeInfluences, { first = first, second = second, radius = radius })
			end
		end
	end
	if #overlapping == 0 and #routeInfluences == 0 then
		return true
	end

	local formations = table.clone(existing)
	table.insert(formations, candidate)
	local provisionalManifest: any = {
		worldSeed = worldSeed,
		center = center,
		formations = formations,
		terrainFeatures = {},
		decorationClusters = {},
		raidDirections = {},
		raidRoutes = {},
		pois = {},
	}
	local sampler = if #overlapping > 0
		then cacheCandidateSampler(TerrainHeightmap.new(provisionalManifest, false))
		else nil
	local routedSampler: TerrainHeightmap.Sampler? = nil
	if #routeInfluences > 0 then
		local routedManifest = table.clone(provisionalManifest)
		routedManifest.raidRoutes = resolvedRoutes
		routedSampler = cacheCandidateSampler(TerrainHeightmap.new(routedManifest, false))
	end
	local maximumSlope = TERRAIN.MAX_GENERAL_SLOPE_DEGREES
		- FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_SLOPE_GUARD_DEGREES

	local function samplePoint(point: Vector2): boolean
		if not pointIsWithinFormationInfluence(candidateInfluence, point, sampleSpacing) then
			return true
		end
		local insideOverlap = false
		for _, formationInfluence in overlapping do
			if pointIsWithinFormationInfluence(formationInfluence, point, sampleSpacing) then
				insideOverlap = true
				break
			end
		end
		if insideOverlap and sampler ~= nil then
			local slope = sampler:GetSlopeDegrees(point.X, point.Y)
			if not isFinite(slope) or slope > maximumSlope then
				return false
			end
		end
		-- Flattening a route can steepen its feather even when the uncut terrain
		-- passes. Preserve the original overlap proof and check that final blend.
		if routedSampler ~= nil then
			for _, influence in routeInfluences do
				if distanceToRouteSegment(point, influence.first, influence.second) <= influence.radius then
					local slope = routedSampler:GetSlopeDegrees(point.X, point.Y)
					return isFinite(slope) and slope <= maximumSlope
				end
			end
		end
		return true
	end

	local extents = getFormationInfluenceExtents(candidateInfluence) + Vector2.new(sampleSpacing, sampleSpacing)
	local minimum = candidateCenter - extents
	local maximum = candidateCenter + extents
	local function sampleLattice(origin: Vector2): boolean
		local x = origin.X + math.ceil((minimum.X - origin.X) / sampleSpacing) * sampleSpacing
		while x <= maximum.X do
			local z = origin.Y + math.ceil((minimum.Y - origin.Y) / sampleSpacing) * sampleSpacing
			while z <= maximum.Y do
				if not samplePoint(Vector2.new(x, z)) then
					return false
				end
				z += sampleSpacing
			end
			x += sampleSpacing
		end
		return true
	end

	if not sampleLattice(center) then
		return false
	end
	-- TerrainWriter samples voxel-cell centers on this global half-step phase.
	-- Probe it separately when the validation lattice is not already congruent.
	local writerOrigin = Vector2.new(sampleSpacing * 0.5, sampleSpacing * 0.5)
	local phaseDelta = (center - writerOrigin) / sampleSpacing
	local sameWriterPhase = math.abs(phaseDelta.X - math.round(phaseDelta.X)) <= EPSILON
		and math.abs(phaseDelta.Y - math.round(phaseDelta.Y)) <= EPSILON
	if not sameWriterPhase and not sampleLattice(writerOrigin) then
		return false
	end

	local function sampleCriticalProfilePoints(cached: CachedFormationInfluence): boolean
		local formation = cached.formation
		local shape = cached.shape
		if shape.kind == "Circle" then
			local radialRadius = math.max(formation.radius, formation.length * 0.5, formation.width * 0.5, 1)
			local rimBlendRatio =
				math.abs(formationProfileNumber(formation, "rimBlendRatio", TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO))
			for _, radiusRatio in { 0.5, math.max(0, 1 - rimBlendRatio * 0.5), 1, 1 + rimBlendRatio * 0.5 } do
				for probeIndex = 1, FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_RADIAL_PROBE_COUNT do
					local angle = (probeIndex - 1) * TAU / FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_RADIAL_PROBE_COUNT
					local point = Vector2.new(formation.x, formation.z)
						+ Vector2.new(math.cos(angle), math.sin(angle)) * (radialRadius * radiusRatio)
					if not samplePoint(point) then
						return false
					end
				end
			end
			return true
		end

		local halfSize = shape.halfSize :: Vector2
		for _, alongRatio in { -1, -2 / 3, -1 / 3, 0, 1 / 3, 2 / 3, 1 } do
			for _, acrossRatio in { -1, -0.5, 0, 0.5, 1 } do
				if
					not samplePoint(
						formationLocalPointToWorld(
							cached,
							Vector2.new(halfSize.X * alongRatio, halfSize.Y * acrossRatio)
						)
					)
				then
					return false
				end
			end
			if
				formationArchetypeHasWord(formation, "rille")
				or formationArchetypeHasWord(formation, "trench")
				or formationArchetypeHasWord(formation, "fracture")
			then
				for _, acrossRatio in { -1.31, -1.03, 1.03, 1.31 } do
					if
						not samplePoint(
							formationLocalPointToWorld(
								cached,
								Vector2.new(halfSize.X * alongRatio, formation.width * 0.5 * acrossRatio)
							)
						)
					then
						return false
					end
				end
			end
		end
		return true
	end

	if not sampleCriticalProfilePoints(candidateInfluence) then
		return false
	end
	for _, formationInfluence in overlapping do
		if not sampleCriticalProfilePoints(formationInfluence) then
			return false
		end
	end
	return true
end

-- Pure diagnostic seam used by deterministic formation-composition regressions.
function WorldManifestBuilderV3.IsFormationCompositionSlopeSafe(
	worldSeed: number,
	center: Vector2,
	existing: { FormationEntry },
	candidate: FormationEntry,
	routes: { RaidRoute }?
): boolean
	return isFormationCompositionSlopeSafe(worldSeed, center, existing, candidate, routes)
end

local function buildMajorFormations(
	worldSeed: number,
	center: Vector2,
	sectors: { SectorDefinition },
	routes: { RaidRoute },
	result: { FormationEntry },
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	reservations: { [string]: POIReservation },
	computationCheckpoint: (() -> ())?
)
	local indexedPlans = table.create(#FORMATIONS.MAJOR_LANDMARK_PLAN)
	for originalIndex, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
		table.insert(indexedPlans, { originalIndex = originalIndex, plan = plan })
	end
	table.sort(indexedPlans, function(first, second)
		if first.plan.placementPriority ~= second.plan.placementPriority then
			return first.plan.placementPriority < second.plan.placementPriority
		end
		return first.originalIndex < second.originalIndex
	end)
	for _, indexedPlan in indexedPlans do
		local planIndex = indexedPlan.originalIndex
		local plan = indexedPlan.plan
		local random = SeedUtil.NewRandom(worldSeed, `Formation:Major:{plan.id}`)
		local band = WorldGeometry.GetRevealBand(plan.revealLevel)
		local placed: FormationEntry? = nil
		local placedReservations: { POIReservation } = {}
		local sampledCandidates: { FormationEntry } = {}
		local function tryCandidate(candidate: FormationEntry): (boolean, { POIReservation })
			if computationCheckpoint ~= nil then
				computationCheckpoint()
			end
			if not canPlaceFormation(candidate, center, result, routes) then
				return false, {}
			end
			local candidateFormations = table.clone(result)
			table.insert(candidateFormations, candidate)
			if not reservationsRemainSafe(worldSeed, center, candidateFormations, routes, reservations, candidate) then
				return false, {}
			end
			local hostedPOIIds: { string } = POI_IDS_BY_HOST_FORMATION[candidate.id] or {}
			local candidateReservations = table.clone(reservations)
			local newReservations: { POIReservation } = {}
			for _, hostedPOIId in hostedPOIIds do
				local assets = assetsByPOIId[hostedPOIId]
				if assets == nil or #assets == 0 then
					error(`[WorldManifestBuilderV3] POI {hostedPOIId} has no asset registry entry`, 2)
				end
				for ordinal = 1, POIS.DEFINITIONS[hostedPOIId].minCount do
					if POIAllocationRules.GetHostFormationId(hostedPOIId, ordinal) ~= candidate.id then
						continue
					end
					local provisionalManifest: any = {
						worldSeed = worldSeed,
						center = center,
						formations = candidateFormations,
						terrainFeatures = {},
						decorationClusters = {},
						raidDirections = {},
						raidRoutes = routes,
						pois = makeReservedPOIEntries(candidateReservations),
					}
					local reservation = findHostPOIReservation(
						worldSeed,
						center,
						hostedPOIId,
						ordinal,
						assets,
						candidate,
						candidateFormations,
						routes,
						candidateReservations,
						cacheCandidateSampler(TerrainHeightmap.new(provisionalManifest, false))
					)
					if reservation == nil then
						return false, {}
					end
					candidateReservations[getPOIReservationKey(hostedPOIId, ordinal)] = reservation
					table.insert(newReservations, reservation)
				end
			end
			-- findHostPOIReservation only returns a reservation after this exact
			-- formation/reservation combination passes its decoration witness.
			-- Re-running the proof here was especially expensive for large visual
			-- footprints and cannot change the accepted candidate.
			local hasDecorWitness = #newReservations > 0
				or formationHasPreResourceDecorWitness(
					worldSeed,
					center,
					candidateFormations,
					routes,
					candidateReservations,
					candidate
				)
			if not hasDecorWitness then
				if #newReservations > 0 then
					error(
						`[WorldManifestBuilderV3] Accepted POI reservations for {table.concat(hostedPOIIds, ", ")} lost their host decoration witness`,
						2
					)
				end
				return false, {}
			end
			-- Reject infeasible POI/decor placements before the dense slope proof.
			if not isFormationCompositionSlopeSafe(worldSeed, center, result, candidate, routes) then
				return false, {}
			end
			return true, newReservations
		end
		for attempt = 1, FORMATIONS.PLACEMENT_ATTEMPTS.MAJOR_PER_SLOT do
			local slotAngle = (plan.silhouetteSlot - 1)
					* (math.pi * 2 / FORMATIONS.MAJOR_COUNT_BY_LEVEL[plan.revealLevel])
				+ (plan.revealLevel - 2) * (math.pi * 0.43)
				+ planIndex * 0.19
			local angle = slotAngle + random:NextNumber(-0.34, 0.34) + attempt * 0.0031
			local minimumDistance = math.max(band.innerRadius + 18, TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + 48)
			local maximumDistance = math.max(minimumDistance + 1, band.outerRadius - 10)
			local distance = random:NextNumber(minimumDistance, maximumDistance)
			local point = center + Vector2.new(math.cos(angle), math.sin(angle)) * distance
			local candidate = makeFormation(
				plan.id,
				plan.archetype,
				plan.revealLevel,
				point,
				angle + random:NextNumber(-0.5, 0.5),
				getSectorId(point, center, sectors),
				random
			)
			table.insert(sampledCandidates, candidate)
			local accepted, reservationsForCandidate = tryCandidate(candidate)
			if accepted then
				placed = candidate
				placedReservations = reservationsForCandidate
				break
			end
		end
		if
			placed == nil
			and #sampledCandidates > 0
			and (
				sampledCandidates[1].profileVariant == "Rille"
				or sampledCandidates[1].profileVariant == "Trench"
				or sampledCandidates[1].profileVariant == "Escarpment"
			)
		then
			local fallbackRandom = SeedUtil.NewRandom(worldSeed, `Formation:Major:{plan.id}:RouteYawFallback`)
			local yawRotation = fallbackRandom:NextNumber(0, TAU)
			local yawSteps = FORMATIONS.PLACEMENT_ATTEMPTS.MAJOR_ROUTE_FALLBACK_YAW_STEPS
			for _, sampled in sampledCandidates do
				for yawIndex = 1, yawSteps do
					local yawRadians = yawRotation + (yawIndex - 1) * TAU / yawSteps
					local candidate = cloneFormationWithRouteFallbackYaw(sampled, yawRadians)
					local accepted, reservationsForCandidate = tryCandidate(candidate)
					if accepted then
						placed = candidate
						placedReservations = reservationsForCandidate
						break
					end
				end
				if placed ~= nil then
					break
				end
			end
		end
		if placed == nil then
			local hostedPOIIds = POI_IDS_BY_HOST_FORMATION[plan.id]
			if hostedPOIIds ~= nil then
				local hostedText = table.concat(hostedPOIIds, ", ")
				error(
					`[WorldManifestBuilderV3] Seed {worldSeed} could not place required landmark {plan.id} with a safe reservation for hosted POI {hostedText}`,
					2
				)
			end
			error(`[WorldManifestBuilderV3] Seed {worldSeed} could not place required landmark {plan.id}`, 2)
		end
		table.insert(result, placed :: FormationEntry)
		for _, reservation in placedReservations do
			reservations[getPOIReservationKey(reservation.poiId, reservation.ordinal)] = reservation
		end
	end
end

local function buildMediumFormations(
	worldSeed: number,
	center: Vector2,
	sectors: { SectorDefinition },
	routes: { RaidRoute },
	result: { FormationEntry },
	reservations: { [string]: POIReservation },
	levelOneRandomAttemptLimitForTest: number?,
	computationCheckpoint: (() -> ())?
)
	for revealLevel = 1, MAX_LEVEL do
		local levelDefinition = FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[revealLevel]
		if type(levelDefinition) ~= "table" then
			error(`[WorldManifestBuilderV3] Missing medium formation plan for level {revealLevel}`, 2)
		end
		local band = WorldGeometry.GetRevealBand(revealLevel)
		local requiredArchetypes: { string } = levelDefinition.requiredArchetypes or {}
		local requiredSectorIds: { [string]: boolean } = {}
		if revealLevel == MAX_LEVEL and #requiredArchetypes > 0 then
			for _, existing in result do
				if existing.revealLevel == revealLevel then
					requiredSectorIds[existing.sectorId] = true
				end
			end
		end
		for ordinal = 1, levelDefinition.count do
			local namespace = `Formation:Medium:L{revealLevel}:{ordinal}`
			local random = SeedUtil.NewRandom(worldSeed, namespace)
			local isLevelOneRequired = revealLevel == 1 and ordinal <= #FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES
			local isConfiguredRequired = ordinal <= #requiredArchetypes
			local archetype = if isLevelOneRequired
				then FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES[ordinal]
				elseif isConfiguredRequired then requiredArchetypes[ordinal]
				else chooseWeighted(random, levelDefinition.weights, FORMATIONS.ARCHETYPE_ORDER)
			local isRequired = isLevelOneRequired or isConfiguredRequired
			local maximumRequiredContentRadius = WorldGeometry.GetMaximumRequiredContentRadius(revealLevel)
			local function tryArchetype(candidateArchetype: string, candidateRandom: Random): FormationEntry?
				local minimumDistance = math.max(
					band.innerRadius + 6,
					TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS + 8
				)
				local maximumDistance = band.outerRadius - 5
				if isLevelOneRequired then
					minimumDistance = math.max(minimumDistance, 92)
					maximumDistance = math.min(maximumDistance, 122)
				elseif revealLevel == MAX_LEVEL and isConfiguredRequired then
					maximumDistance = math.min(
						maximumDistance,
						maximumRequiredContentRadius - getMinimumFormationRadius(candidateArchetype)
					)
				end
				if maximumDistance <= minimumDistance then
					error(
						`[WorldManifestBuilderV3] Required Level {revealLevel} {candidateArchetype} has no reachable placement domain`,
						2
					)
				end
				local id = `L{revealLevel}_{candidateArchetype}_{string.format("%02d", ordinal)}`
				local function isCandidateSafe(candidate: FormationEntry): boolean
					if computationCheckpoint ~= nil then
						computationCheckpoint()
					end
					local point = Vector2.new(candidate.x, candidate.z)
					local preservesRequiredSectorSpread = not (
						revealLevel == MAX_LEVEL
						and isConfiguredRequired
						and requiredSectorIds[candidate.sectorId] == true
					)
					local preservesRequiredContentReach = not (revealLevel == MAX_LEVEL and isConfiguredRequired)
						or (point - center).Magnitude + candidate.radius <= maximumRequiredContentRadius
					local preservesStarterRouteClearance = not isLevelOneRequired
						or distanceToRoutePaths(point, routes)
							>= PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + MAP.RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS + MAP.RESOURCES.ACCESSIBILITY.INTRODUCTION_SOCKET_SPACING_STUDS
					if
						not preservesRequiredSectorSpread
						or not preservesRequiredContentReach
						or not preservesStarterRouteClearance
						or not canPlaceFormation(candidate, center, result, routes)
					then
						return false
					end
					local candidateFormations = table.clone(result)
					table.insert(candidateFormations, candidate)
					return reservationsRemainSafe(
						worldSeed,
						center,
						candidateFormations,
						routes,
						reservations,
						candidate
					) and formationHasPreResourceDecorWitness(
						worldSeed,
						center,
						candidateFormations,
						routes,
						reservations,
						candidate
					) and isFormationCompositionSlopeSafe(worldSeed, center, result, candidate, routes)
				end
				local placementAttempts = if isLevelOneRequired
					then levelOneRandomAttemptLimitForTest or FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_GUARANTEE_PER_TYPE
					else FORMATIONS.PLACEMENT_ATTEMPTS.MEDIUM_PER_SLOT
				for _ = 1, placementAttempts do
					local point = sampleAnnulus(candidateRandom, center, minimumDistance, maximumDistance)
					local candidate = makeFormation(
						id,
						candidateArchetype,
						revealLevel,
						point,
						candidateRandom:NextNumber(0, TAU),
						getSectorId(point, center, sectors),
						candidateRandom
					)
					if isCandidateSafe(candidate) then
						return candidate
					end
				end
				if isLevelOneRequired then
					local fallback = FORMATIONS.PLACEMENT_ATTEMPTS
					local fallbackRandom =
						SeedUtil.NewRandom(worldSeed, `{namespace}:DeterministicFallback:{candidateArchetype}`)
					local angleOffset = fallbackRandom:NextNumber(0, TAU / fallback.LEVEL_ONE_FALLBACK_ANGLE_STEPS)
					for radialIndex = 1, fallback.LEVEL_ONE_FALLBACK_RADIAL_STEPS do
						local radialRatio = (radialIndex - 0.5) / fallback.LEVEL_ONE_FALLBACK_RADIAL_STEPS
						local distance = minimumDistance + (maximumDistance - minimumDistance) * radialRatio
						for angleIndex = 1, fallback.LEVEL_ONE_FALLBACK_ANGLE_STEPS do
							local angle = angleOffset + (angleIndex - 1) * TAU / fallback.LEVEL_ONE_FALLBACK_ANGLE_STEPS
							local point = center + Vector2.new(math.cos(angle), math.sin(angle)) * distance
							if
								distanceToRoutePaths(point, routes)
								< PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5
									+ MAP.RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS
									+ MAP.RESOURCES.ACCESSIBILITY.INTRODUCTION_SOCKET_SPACING_STUDS
							then
								continue
							end
							for profileVariant = 1, fallback.LEVEL_ONE_FALLBACK_PROFILE_VARIANTS do
								local shapeRandom = SeedUtil.NewRandom(
									worldSeed,
									`{namespace}:DeterministicFallback:{candidateArchetype}:{radialIndex}:{angleIndex}:{profileVariant}`
								)
								local sampled = makeFormation(
									id,
									candidateArchetype,
									revealLevel,
									point,
									0,
									getSectorId(point, center, sectors),
									shapeRandom
								)
								local yawOffset = shapeRandom:NextNumber(0, TAU / fallback.LEVEL_ONE_FALLBACK_YAW_STEPS)
								for yawIndex = 1, fallback.LEVEL_ONE_FALLBACK_YAW_STEPS do
									local yawRadians = yawOffset
										+ (yawIndex - 1) * TAU / fallback.LEVEL_ONE_FALLBACK_YAW_STEPS
									local candidate = cloneFormationWithRouteFallbackYaw(sampled, yawRadians)
									candidate.navigationTags.LevelOneDeterministicFallback = true
									if isCandidateSafe(candidate) then
										return candidate
									end
								end
							end
						end
					end
				end
				return nil
			end

			local placed = tryArchetype(archetype, random)
			if placed == nil and not isRequired then
				local fallbackArchetypes: { { archetype: string, rank: number } } = {}
				for _, fallbackArchetype in FORMATIONS.ARCHETYPE_ORDER do
					local weight = levelDefinition.weights[fallbackArchetype]
					if fallbackArchetype ~= archetype and type(weight) == "number" and weight > 0 then
						table.insert(fallbackArchetypes, {
							archetype = fallbackArchetype,
							rank = SeedUtil.DeriveSeed(worldSeed, `{namespace}:FallbackRank:{fallbackArchetype}`),
						})
					end
				end
				table.sort(fallbackArchetypes, function(first, second)
					if first.rank == second.rank then
						return first.archetype < second.archetype
					end
					return first.rank < second.rank
				end)
				for _, fallback in fallbackArchetypes do
					local fallbackRandom = SeedUtil.NewRandom(worldSeed, `{namespace}:Fallback:{fallback.archetype}`)
					placed = tryArchetype(fallback.archetype, fallbackRandom)
					if placed ~= nil then
						break
					end
				end
			end
			if placed == nil then
				error(
					`[WorldManifestBuilderV3] Seed {worldSeed} could not place Level {revealLevel} medium slot {ordinal} after configured archetype fallbacks`,
					2
				)
			end
			table.insert(result, placed :: FormationEntry)
			if revealLevel == MAX_LEVEL and isConfiguredRequired then
				requiredSectorIds[(placed :: FormationEntry).sectorId] = true
			end
		end
	end
end

local function socketLocalPosition(random: Random, formation: FormationEntry, socketClass: string): Vector2
	local profileKind = string.lower(formation.profileVariant)
	local angle = random:NextNumber(0, TAU)
	local usesRadialProfile = string.find(profileKind, "crater", 1, true) ~= nil
		or string.find(profileKind, "basin", 1, true) ~= nil
		or (formation.radius > 0 and formation.length <= 0 and formation.width <= 0)
	if usesRadialProfile then
		local ratio = 0.58
		if string.find(socketClass, "Rim", 1, true) then
			ratio = 0.94
		elseif socketClass == "OuterEjecta" then
			ratio = FORMATIONS.RESOURCE_SOCKET_GEOMETRY.RADIAL_OUTER_EJECTA_RATIO
		elseif socketClass == "Floor" or socketClass == "LowCenter" then
			ratio = random:NextNumber(0.15, 0.48)
		elseif socketClass == "CentralUplift" then
			ratio = random:NextNumber(0.05, 0.18)
		elseif socketClass == "BrokenEdge" or socketClass == "BrokenRimGap" then
			ratio = 0.9
		end
		local radius = formation.radius * ratio
		return Vector2.new(math.cos(angle), math.sin(angle)) * radius
	end

	local halfLength = math.max(formation.length * 0.5, 10)
	local halfWidth = math.max(formation.width * 0.5, 8)
	local socketGeometry = FORMATIONS.RESOURCE_SOCKET_GEOMETRY
	local localX = random:NextNumber(
		-halfLength * socketGeometry.LINEAR_MAXIMUM_ALONG_RATIO,
		halfLength * socketGeometry.LINEAR_MAXIMUM_ALONG_RATIO
	)
	local localZ = random:NextNumber(
		-halfWidth * socketGeometry.LINEAR_MAXIMUM_ACROSS_RATIO,
		halfWidth * socketGeometry.LINEAR_MAXIMUM_ACROSS_RATIO
	)
	if socketClass == "Crest" or socketClass == "Bottom" then
		localZ *= 0.22
	elseif socketClass == "Base" or socketClass == "UpperLip" or socketClass == "RockfallField" then
		localZ = math.sign(localZ)
			* halfWidth
			* random:NextNumber(
				socketGeometry.LINEAR_EDGE_MINIMUM_ACROSS_RATIO,
				socketGeometry.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO
			)
	elseif socketClass == "Wall" or socketClass == "ExposedFace" or socketClass == "SideShelf" then
		localZ = math.sign(localZ) * halfWidth * random:NextNumber(0.35, 0.68)
	elseif socketClass == "EntrancePocket" then
		local entranceAlpha = math.abs(localX) / (halfLength * socketGeometry.LINEAR_MAXIMUM_ALONG_RATIO)
		localX = math.sign(localX)
			* halfLength
			* (
				socketGeometry.ENTRANCE_POCKET_MINIMUM_ALONG_RATIO
				+ (
						socketGeometry.ENTRANCE_POCKET_MAXIMUM_ALONG_RATIO
						- socketGeometry.ENTRANCE_POCKET_MINIMUM_ALONG_RATIO
					)
					* entranceAlpha
			)
		localZ *= socketGeometry.ENTRANCE_POCKET_ACROSS_SCALE
	end
	return Vector2.new(localX, localZ)
end

local function localToWorldXZ(formation: FormationEntry, localPoint: Vector2): Vector2
	local cosine = math.cos(formation.yawRadians)
	local sine = math.sin(formation.yawRadians)
	return Vector2.new(formation.x, formation.z)
		+ Vector2.new(localPoint.X * cosine - localPoint.Y * sine, localPoint.X * sine + localPoint.Y * cosine)
end

local function addCrimsonInnerPrimarySockets(formation: FormationEntry, center: Vector2)
	if formation.id ~= "CrimsonAnomaly" then
		return
	end

	local radial = Vector2.new(formation.x, formation.z) - center
	if radial.Magnitude <= EPSILON then
		error("[WorldManifestBuilderV3] CrimsonAnomaly cannot be centered on camp", 2)
	end
	local count = CRIMSONITE.INNER_PRIMARY_SOCKET_COUNT
	local spacing = CRIMSONITE.INNER_PRIMARY_SOCKET_SPACING_STUDS
	local maximumRadius = WorldGeometry.GetMaximumRequiredContentRadius(formation.revealLevel)
		- CRIMSONITE.INNER_PRIMARY_SOCKET_REACH_MARGIN_STUDS
	local maximumTangentOffset = (count - 1) * spacing * 0.5
	if maximumRadius <= maximumTangentOffset then
		error("[WorldManifestBuilderV3] Crimsonite inner socket layout exceeds its reach budget", 2)
	end
	local radialDistance = math.sqrt(maximumRadius ^ 2 - maximumTangentOffset ^ 2)
	local outward = radial.Unit
	local tangent = Vector2.new(-outward.Y, outward.X)
	for ordinal = 1, count do
		local tangentOffset = (ordinal - (count + 1) * 0.5) * spacing
		local point = center + outward * radialDistance + tangent * tangentOffset
		local socket: FormationSocket = {
			id = `{formation.id}:Resource:InnerPrimary:{string.format("%02d", ordinal)}`,
			formationId = formation.id :: string,
			habitat = CRIMSONITE.PRIMARY_HABITAT,
			revealLevel = formation.revealLevel,
			sectorId = formation.sectorId,
			x = point.X,
			z = point.Y,
			yawRadians = math.atan2(-outward.Y, -outward.X),
			slopeDegrees = 0,
			standingRadiusStuds = MAP.RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
		}
		table.insert(formation.resourceSockets, socket)
	end
end

local function populateFormationSockets(worldSeed: number, center: Vector2, formations: { FormationEntry })
	for _, formation in formations do
		local definition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
		local random = SeedUtil.NewRandom(worldSeed, `FormationSockets:{formation.id}`)
		local socketClasses: { string } = definition.socketClasses
		local habitats: { string } = definition.habitats
		local density: any = FORMATIONS.RESOURCE_SOCKET_DENSITY[formation.scaleClass]
		if density == nil then
			error(`[WorldManifestBuilderV3] Formation {formation.id} has no resource socket density`, 2)
		end
		local resourceCount = math.max(density.minimumCount, #socketClasses * density.perSocketClass)
		for index = 1, resourceCount do
			local socketClass = socketClasses[1 + ((index - 1) % #socketClasses)]
			local habitat = habitats[1 + ((index - 1) % #habitats)]
			local point = localToWorldXZ(formation, socketLocalPosition(random, formation, socketClass))
			table.insert(formation.resourceSockets, {
				id = `{formation.id}:Resource:{string.format("%02d", index)}`,
				formationId = formation.id,
				habitat = habitat,
				revealLevel = formation.revealLevel,
				sectorId = formation.sectorId,
				x = point.X,
				z = point.Y,
				yawRadians = random:NextNumber(0, TAU),
				slopeDegrees = 0,
				standingRadiusStuds = MAP.RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
			})
		end
		local introductionHabitat = if formation.revealLevel == 1
			then FORMATIONS.LEVEL_ONE_INTRODUCTION_HABITATS[formation.archetype]
			else nil
		if introductionHabitat ~= nil then
			-- The first reveal is intentionally compact. Preserve several readable,
			-- formation-derived sockets around each feature center so the guaranteed
			-- allocations and configured bonus sites survive band/route clearances.
			local radial = Vector2.new(formation.x, formation.z) - center
			local tangent = if radial.Magnitude > EPSILON
				then Vector2.new(-radial.Y, radial.X).Unit
				else Vector2.new(1, 0)
			local spacing = MAP.RESOURCES.ACCESSIBILITY.INTRODUCTION_SOCKET_SPACING_STUDS
			for ordinal, offset in { -spacing, 0, spacing } do
				local point = Vector2.new(formation.x, formation.z) + tangent * offset
				table.insert(formation.resourceSockets, ordinal, {
					id = `{formation.id}:Resource:Introduction:{string.format("%02d", ordinal)}`,
					formationId = formation.id,
					habitat = introductionHabitat,
					revealLevel = formation.revealLevel,
					sectorId = formation.sectorId,
					x = point.X,
					z = point.Y,
					yawRadians = formation.yawRadians,
					slopeDegrees = 0,
					standingRadiusStuds = MAP.RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
				})
			end
		end
		if formation.id == "CollapsedFrontierBasin" and #formation.resourceSockets > 0 then
			-- Crimsonite's recovery site must be a genuinely separate outer pocket,
			-- not a second node inside the primary anomaly landmark.
			formation.resourceSockets[1].habitat = "OuterFracturePocket"
		end
		addCrimsonInnerPrimarySockets(formation, center)

		local decorFamilies: { string } = definition.decorFamilies
		local decorOrdinal = 0
		for _, family in decorFamilies do
			local familyDefinition: any = MAP.DECOR.FAMILIES[family]
			if familyDefinition == nil then
				error(`[WorldManifestBuilderV3] Formation {formation.id} references unknown decor family {family}`, 2)
			end
			local clusterDefinition = familyDefinition.cluster
			local familyCount = math.clamp(
				clusterDefinition.minimumCount + if formation.scaleClass == "Major" then 1 else 0,
				clusterDefinition.minimumCount,
				clusterDefinition.maximumCount
			)
			for _ = 1, familyCount do
				decorOrdinal += 1
				local point = localToWorldXZ(
					formation,
					socketLocalPosition(random, formation, socketClasses[1 + ((decorOrdinal - 1) % #socketClasses)])
				)
				table.insert(formation.decorationSockets, {
					id = `{formation.id}:Decor:{string.format("%02d", decorOrdinal)}`,
					formationId = formation.id,
					family = family,
					revealLevel = formation.revealLevel,
					sectorId = formation.sectorId,
					x = point.X,
					z = point.Y,
					yawRadians = random:NextNumber(0, TAU),
					scale = random:NextNumber(clusterDefinition.scale.minimum, clusterDefinition.scale.maximum),
				})
			end
		end

		for _, poiId in POIS.ORDER do
			local poiDefinition = POIS.DEFINITIONS[poiId]
			if poiDefinition.enabled and table.find(poiDefinition.hostFormationIdsByOrdinal, formation.id) then
				local point = localToWorldXZ(formation, socketLocalPosition(random, formation, "IndustrialFootprint"))
				table.insert(formation.poiSockets, {
					id = `{formation.id}:POI:{poiId}`,
					formationId = formation.id,
					poiType = poiId,
					revealLevel = formation.revealLevel,
					sectorId = formation.sectorId,
					x = point.X,
					z = point.Y,
					yawRadians = formation.yawRadians,
					maximumSlopeDegrees = POIS.DEFINITIONS[poiId].maximumSlopeDegrees,
				})
			end
		end
	end
end

local function resampleFormationSockets(
	worldSeed: number,
	formations: { FormationEntry },
	center: Vector2,
	sampler: TerrainHeightmap.Sampler
)
	for _, formation in formations do
		local band = WorldGeometry.GetRevealBand(formation.revealLevel)
		local definition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
		local kept: { FormationSocket } = {}
		local firstRemovedByClass: { [string]: FormationSocket } = {}
		local survivingClasses: { [string]: boolean } = {}
		for _, socket in formation.resourceSockets do
			local distanceFromCenter = (Vector2.new(socket.x, socket.z) - center).Magnitude
			local height = sampler:GetSurfaceHeight(socket.x, socket.z)
			local slope = sampler:GetSlopeDegrees(socket.x, socket.z)
			local ordinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
			local socketClass = if ordinal ~= nil
				then definition.socketClasses[1 + ((ordinal - 1) % #definition.socketClasses)]
				else nil
			if
				height ~= nil
				and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES
				and distanceFromCenter >= band.innerRadius
				and distanceFromCenter <= band.outerRadius
			then
				socket.slopeDegrees = slope
				table.insert(kept, socket)
				if socketClass ~= nil then
					survivingClasses[socketClass] = true
				end
			elseif socketClass ~= nil and firstRemovedByClass[socketClass] == nil then
				firstRemovedByClass[socketClass] = socket
			end
		end

		for _, socketClass in definition.socketClasses do
			if survivingClasses[socketClass] then
				continue
			end
			local replacement = firstRemovedByClass[socketClass]
			if replacement == nil then
				error(
					`[WorldManifestBuilderV3] Formation {formation.id} has no authored {socketClass} resource socket to repair`,
					2
				)
			end
			local random = SeedUtil.NewRandom(worldSeed, `FormationSocketRepair:{formation.id}:{socketClass}`)
			local repaired = false
			for _ = 1, FORMATIONS.PLACEMENT_ATTEMPTS.SOCKETS_PER_FORMATION do
				local point = localToWorldXZ(formation, socketLocalPosition(random, formation, socketClass))
				local distanceFromCenter = (point - center).Magnitude
				local height = sampler:GetSurfaceHeight(point.X, point.Y)
				local slope = sampler:GetSlopeDegrees(point.X, point.Y)
				if
					height ~= nil
					and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES
					and distanceFromCenter >= band.innerRadius
					and distanceFromCenter <= band.outerRadius
				then
					replacement.x = point.X
					replacement.z = point.Y
					replacement.yawRadians = random:NextNumber(0, TAU)
					replacement.slopeDegrees = slope
					table.insert(kept, replacement)
					survivingClasses[socketClass] = true
					repaired = true
					break
				end
			end
			if not repaired then
				error(
					`[WorldManifestBuilderV3] Formation {formation.id} could not repair a safe {socketClass} resource socket`,
					2
				)
			end
		end
		formation.resourceSockets = kept
	end
end

local function distanceToSegment(point: Vector2, first: Vector2, second: Vector2): number
	local segment = second - first
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - first).Magnitude
	end
	local progress = math.clamp((point - first):Dot(segment) / lengthSquared, 0, 1)
	return (point - (first + segment * progress)).Magnitude
end

local function distanceToRoutes(point: Vector2, routes: { RaidRoute }): number
	local best = math.huge
	for _, route in routes do
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			best =
				math.min(best, distanceToSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z)))
		end
	end
	return best
end

local function choosePreferredAsset(assets: { POIAssetMetadata }): POIAssetMetadata
	if #assets == 0 then
		error("[WorldManifestBuilderV3] Required POI has no validated asset", 3)
	end
	local sorted = table.clone(assets)
	table.sort(sorted, function(a, b)
		local aV3 = string.find(string.lower(a.variantId), "v3", 1, true) ~= nil
		local bV3 = string.find(string.lower(b.variantId), "v3", 1, true) ~= nil
		if aV3 ~= bV3 then
			return aV3
		end
		return a.assetName < b.assetName
	end)
	return sorted[1]
end

local function getMaximumHorizontalSocketOffset(asset: POIAssetMetadata): number
	local maximumOffset = 0
	for _, socketCFrames in asset.socketLocalCFramesByFolder do
		for _, localCFrame in socketCFrames do
			local position = localCFrame.Position
			maximumOffset = math.max(maximumOffset, Vector2.new(position.X, position.Z).Magnitude)
		end
	end
	return maximumOffset
end

local function getHostIntersectionAngles(
	center: Vector2,
	hostFormation: FormationEntry,
	campDistance: number,
	maximumHostDistance: number
): (number, number)
	local hostOffset = Vector2.new(hostFormation.x, hostFormation.z) - center
	local hostDistance = hostOffset.Magnitude
	if hostDistance <= EPSILON then
		error(`[WorldManifestBuilderV3] POI host formation {hostFormation.id} is centered on camp`, 3)
	end
	local denominator = 2 * hostDistance * campDistance
	if denominator <= EPSILON then
		error(`[WorldManifestBuilderV3] POI host intersection for {hostFormation.id} is degenerate`, 3)
	end
	local minimumDirectionDot = (hostDistance ^ 2 + campDistance ^ 2 - maximumHostDistance ^ 2) / denominator
	local angularHalfWidth = math.acos(math.clamp(minimumDirectionDot, -1, 1))
	local hostAngle = math.atan2(hostOffset.Y, hostOffset.X)
	return hostAngle, angularHalfWidth
end

local function pointInHostIntersection(
	center: Vector2,
	hostFormation: FormationEntry,
	campDistance: number,
	maximumHostDistance: number,
	normalizedAngle: number
): Vector2
	local hostAngle, angularHalfWidth =
		getHostIntersectionAngles(center, hostFormation, campDistance, maximumHostDistance)
	local angle = hostAngle + math.clamp(normalizedAngle, -1, 1) * angularHalfWidth
	return center + Vector2.new(math.cos(angle), math.sin(angle)) * campDistance
end

local function fractional(value: number): number
	return value - math.floor(value)
end

local function radicalInverse(index: number, base: number): number
	local value = 0
	local placeValue = 1 / base
	local remaining = index
	while remaining > 0 do
		value += (remaining % base) * placeValue
		remaining = math.floor(remaining / base)
		placeValue /= base
	end
	return value
end

local function formationHasPhysicalDecor(formation: FormationEntry): boolean
	local definition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
	for _, family in definition.decorFamilies do
		local familyDefinition = MAP.DECOR.FAMILIES[family]
		if familyDefinition.primitivePartBudget > 0 and type(familyDefinition.terrainStamp) ~= "table" then
			return true
		end
	end
	return false
end

local function projectIndustrialDebrisLayout(
	chamberCenterXZ: Vector2,
	chamberYawRadians: number
): { ProjectedCaveDecorationPlacement }
	local chamberRoot = CFrame.new(chamberCenterXZ.X, 0, chamberCenterXZ.Y) * CFrame.Angles(0, chamberYawRadians, 0)
	local placements: { ProjectedCaveDecorationPlacement } = {}
	local function addPlacement(localX: number, localZ: number, yawDegrees: number, variantIndex: number)
		local position = chamberRoot:PointToWorldSpace(Vector3.new(localX, 0, localZ))
		table.insert(placements, {
			positionXZ = Vector2.new(position.X, position.Z),
			yawRadians = normalizeAngle(chamberYawRadians + math.rad(yawDegrees)),
			variantIndex = variantIndex,
		})
	end
	for _, localZ in MAP.SUBSURFACE.CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z do
		addPlacement(0, localZ, 0, 8)
	end
	for _, profile in MAP.SUBSURFACE.CONTENT.INDUSTRIAL_PROP_LOCAL_LAYOUT do
		addPlacement(profile.x, profile.z, profile.yawDegrees, profile.variantIndex)
	end
	return placements
end

local function projectCaveContent(
	poiId: string,
	caveId: string?,
	point: Vector2,
	yawRadians: number,
	hostFormation: FormationEntry,
	asset: POIAssetMetadata
): CaveContentProjection?
	local isCrimson = poiId == "CrimsonImpactAnomaly"
	if caveId == nil then
		return nil
	end

	local entranceCFrames = asset.socketLocalCFramesByFolder.Entrances
	local entranceLocal = if entranceCFrames == nil then nil else entranceCFrames.Entrance_01
	if entranceLocal == nil then
		error(`[WorldManifestBuilderV3] Cave host {asset.assetName} has no Entrance_01 socket`, 3)
	end
	local placementRoot = CFrame.new(point.X, 0, point.Y) * CFrame.Angles(0, yawRadians, 0)
	local entranceWorld = placementRoot * (entranceLocal :: CFrame)
	local entranceXZ = Vector2.new(entranceWorld.Position.X, entranceWorld.Position.Z)
	local inward = point - entranceXZ
	if inward.Magnitude <= EPSILON then
		error(`[WorldManifestBuilderV3] Cave host {asset.assetName} entrance direction is degenerate`, 3)
	end
	local directionXZ = inward.Unit
	local tunnelYawRadians = math.atan2(-directionXZ.X, -directionXZ.Y)
	local chamberDepthStuds = if isCrimson
		then MAP.SUBSURFACE.CRIMSON_CHAMBER_DEPTH_STUDS
		else MAP.SUBSURFACE.DRILL_CHAMBER_DEPTH_STUDS
	local chamberCenterXZ = entranceXZ + directionXZ * chamberDepthStuds
	local chamberSize = if isCrimson then MAP.SUBSURFACE.CRIMSON_CHAMBER_SIZE else MAP.SUBSURFACE.DRILL_CHAMBER_SIZE
	local content = MAP.SUBSURFACE.CONTENT
	local resourceSockets: { ProjectedCaveResourceSocket } = {}
	local decorationPlacements: { ProjectedCaveDecorationPlacement } = {}
	if isCrimson then
		local focalXZ = chamberCenterXZ + directionXZ * content.CRIMSON_FOCAL_DEPTH_STUDS
		table.insert(resourceSockets, {
			idSuffix = "Socket:CrimsoniteFocal",
			resourceType = "Crimsonite",
			habitat = "AlteredImpactChamber",
			positionXZ = focalXZ,
			standingXZ = focalXZ - directionXZ * content.CRIMSON_STANDING_OFFSET_STUDS,
			normalXZ = nil,
			yawRadians = tunnelYawRadians,
		})
	else
		local halfWidth = chamberSize.X * 0.5
		local wallInset = content.WALL_SOCKET_INSET_STUDS
		local standingOffset = content.WALL_STANDING_OFFSET_STUDS
		local chamberRoot = CFrame.new(chamberCenterXZ.X, 0, chamberCenterXZ.Y)
			* CFrame.Angles(0, hostFormation.yawRadians, 0)
		for index, definition in
			{
				{ resourceType = "Bismuth", localX = -halfWidth + wallInset, localZ = 4, normalX = 1 },
				{ resourceType = "Veridite", localX = halfWidth - wallInset, localZ = -4, normalX = -1 },
			}
		do
			local position = chamberRoot:PointToWorldSpace(Vector3.new(definition.localX, 0, definition.localZ))
			local standingPosition = chamberRoot:PointToWorldSpace(
				Vector3.new(definition.localX + definition.normalX * standingOffset, 0, definition.localZ)
			)
			local normal = chamberRoot:VectorToWorldSpace(Vector3.new(definition.normalX, 0, 0))
			table.insert(resourceSockets, {
				idSuffix = `Socket:{definition.resourceType}:{string.format("%02d", index)}`,
				resourceType = definition.resourceType,
				habitat = "DrillSiteChamber",
				positionXZ = Vector2.new(position.X, position.Z),
				standingXZ = Vector2.new(standingPosition.X, standingPosition.Z),
				normalXZ = Vector2.new(normal.X, normal.Z),
				yawRadians = 0,
			})
		end
		decorationPlacements = projectIndustrialDebrisLayout(chamberCenterXZ, hostFormation.yawRadians)
	end

	return {
		caveId = if isCrimson then "Cave_CrimsonChamber" else "Cave_DrillExcavation",
		kind = if isCrimson then "AlteredImpactChamber" else "ExcavationChamber",
		entranceXZ = entranceXZ,
		directionXZ = directionXZ,
		tunnelYawRadians = tunnelYawRadians,
		chamberCenterXZ = chamberCenterXZ,
		chamberYawRadians = hostFormation.yawRadians,
		chamberSize = chamberSize,
		entranceWidthStuds = if isCrimson
			then MAP.SUBSURFACE.CRIMSON_ENTRANCE_WIDTH_STUDS
			else MAP.SUBSURFACE.DRILL_ENTRANCE_WIDTH_STUDS,
		resourceSockets = resourceSockets,
		decorationPlacements = decorationPlacements,
	}
end

local function caveProjectionIsWithinRequiredDomain(
	projection: CaveContentProjection,
	center: Vector2,
	revealLevel: number
): boolean
	for _, socket in projection.resourceSockets do
		if
			not WorldGeometry.IsRequiredContentPointWithinDomain(socket.positionXZ, center, revealLevel)
			or not WorldGeometry.IsRequiredContentPointWithinDomain(socket.standingXZ, center, revealLevel)
		then
			return false
		end
	end
	for _, placement in projection.decorationPlacements do
		if not WorldGeometry.IsRequiredContentPointWithinDomain(placement.positionXZ, center, revealLevel) then
			return false
		end
	end
	return true
end

local function isPOICandidateGeometrySafe(
	point: Vector2,
	yawRadians: number,
	asset: POIAssetMetadata,
	caveId: string?,
	hostFormation: FormationEntry,
	formations: { FormationEntry },
	revealLevel: number,
	minimumSpacingStuds: number,
	center: Vector2,
	routes: { RaidRoute },
	placed: { POIManifestEntry }
): boolean
	local band = WorldGeometry.GetRevealBand(revealLevel)
	local distance = (point - center).Magnitude
	if
		FormationGeometry.GetPOIHostGap(hostFormation, point, asset.footprintSize, yawRadians)
		> TERRAIN.POI_PAD_BLEND_STUDS + EPSILON
	then
		return false
	end
	local physicalDecorClearance = asset.footprintRadius + MAP.DECOR.PLACEMENT.POI_CLEARANCE_STUDS
	local influenceInset = MAP.DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
	for _, formation in formations do
		if formation.id == hostFormation.id or not formationHasPhysicalDecor(formation) then
			continue
		end
		if
			FormationGeometry.GetFarthestInfluenceDistance(formation, point, influenceInset) + EPSILON
			< physicalDecorClearance
		then
			return false
		end
	end
	if distance < math.max(band.innerRadius, PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS) + 4 then
		return false
	end
	if distance + asset.footprintRadius > band.outerRadius - 4 then
		return false
	end
	local terrainAdjustmentRadius = TERRAIN.POI_PAD_BLEND_STUDS
	if
		not WorldGeometry.IsPOIRouteClearanceSafe(
			distanceToRoutes(point, routes),
			asset.footprintRadius,
			terrainAdjustmentRadius,
			PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS,
			PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
		)
	then
		return false
	end
	for _, existing in placed do
		local existingDefinition = POIS.DEFINITIONS[existing.poiId]
		local requiredSpacing = math.max(
			PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS,
			minimumSpacingStuds,
			existingDefinition.minimumSpacingStuds,
			asset.footprintRadius + existing.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS * 2
		)
		if (point - Vector2.new(existing.x, existing.z)).Magnitude < requiredSpacing then
			return false
		end
	end
	local placementRoot = CFrame.new(point.X, 0, point.Y) * CFrame.Angles(0, yawRadians, 0)
	local maximumRequiredContentRadius = WorldGeometry.GetMaximumRequiredContentRadius(revealLevel)
	for folderName, socketCFrames in asset.socketLocalCFramesByFolder do
		for _, localCFrame in socketCFrames do
			local worldPosition = (placementRoot * localCFrame).Position
			local socketDistance = (Vector2.new(worldPosition.X, worldPosition.Z) - center).Magnitude
			if socketDistance >= band.outerRadius or socketDistance > maximumRequiredContentRadius then
				return false
			end
			if folderName == "Entrances" and socketDistance < band.innerRadius then
				return false
			end
		end
	end
	local caveProjection = projectCaveContent(asset.poiId, caveId, point, yawRadians, hostFormation, asset)
	if caveProjection ~= nil and not caveProjectionIsWithinRequiredDomain(caveProjection, center, revealLevel) then
		return false
	end
	return true
end

local function isPOIApronSlopeSafe(
	candidatePad: POIPadGeometry,
	pads: { POIPadGeometry },
	sampler: TerrainHeightmap.Sampler,
	center: Vector2
): boolean
	local function slopeSafe(sampleX: number, sampleZ: number): boolean
		local slope =
			TerrainHeightmap.GetPaddedSlopeDegrees(sampler, pads, sampleX, sampleZ, TERRAIN.VOXEL_RESOLUTION_STUDS)
		return isFinite(slope) and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01
	end
	local _, writerSafe = TerrainHeightmap.VisitPOIApronWriterSamples(candidatePad, slopeSafe)
	if not writerSafe then
		return false
	end
	local resolution = TERRAIN.VOXEL_RESOLUTION_STUDS
	local halfResolution = resolution * 0.5
	local xPhase = (center.X - halfResolution) / resolution
	local zPhase = (center.Y - halfResolution) / resolution
	if math.abs(xPhase - math.round(xPhase)) <= EPSILON and math.abs(zPhase - math.round(zPhase)) <= EPSILON then
		return true
	end
	local _, centeredSafe = TerrainHeightmap.VisitPOIApronWriterSamples(candidatePad, slopeSafe, center)
	return centeredSafe
end

local function isPOICandidateSafe(
	point: Vector2,
	yawRadians: number,
	asset: POIAssetMetadata,
	caveId: string?,
	hostFormation: FormationEntry,
	formations: { FormationEntry },
	revealLevel: number,
	minimumSpacingStuds: number,
	maximumSlopeDegrees: number,
	minimumSurfaceY: number?,
	center: Vector2,
	routes: { RaidRoute },
	placed: { POIManifestEntry },
	sampler: TerrainHeightmap.Sampler,
	includeApronWriterSweep: boolean?
): boolean
	if
		not isPOICandidateGeometrySafe(
			point,
			yawRadians,
			asset,
			caveId,
			hostFormation,
			formations,
			revealLevel,
			minimumSpacingStuds,
			center,
			routes,
			placed
		)
	then
		return false
	end
	local rootHeight = sampler:GetSurfaceHeight(point.X, point.Y)
	if rootHeight == nil or (minimumSurfaceY ~= nil and rootHeight < minimumSurfaceY) then
		return false
	end
	-- Reject an uneven raw foundation before constructing pad geometry or
	-- evaluating every content socket. This preserves placement truth while
	-- keeping failed host-reservation attempts bounded.
	local half = asset.footprintSize * 0.5
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	local maximumPadHeightDelta = math.tan(math.rad(TERRAIN.MAX_GENERAL_SLOPE_DEGREES))
		* TERRAIN.POI_PAD_BLEND_STUDS
		/ 1.5
	for _, offset in
		{
			Vector2.zero,
			Vector2.new(half.X, 0),
			Vector2.new(-half.X, 0),
			Vector2.new(0, half.Y),
			Vector2.new(0, -half.Y),
			Vector2.new(half.X, half.Y),
			Vector2.new(half.X, -half.Y),
			Vector2.new(-half.X, half.Y),
			Vector2.new(-half.X, -half.Y),
		}
	do
		local rotated = Vector2.new(offset.X * cosine - offset.Y * sine, offset.X * sine + offset.Y * cosine)
		local sampleHeight = sampler:GetSurfaceHeight(point.X + rotated.X, point.Y + rotated.Y)
		if
			sampleHeight == nil
			or (minimumSurfaceY ~= nil and sampleHeight < minimumSurfaceY)
			or math.abs((sampleHeight :: number) - rootHeight) > maximumPadHeightDelta
		then
			return false
		end
		if sampler:GetSlopeDegrees(point.X + rotated.X, point.Y + rotated.Y) > maximumSlopeDegrees then
			return false
		end
	end
	local pads: { POIPadGeometry } = {}
	for _, existing in placed do
		local existingTargetHeight = sampler:GetSurfaceHeight(existing.x, existing.z)
		if existingTargetHeight == nil then
			return false
		end
		table.insert(pads, {
			x = existing.x,
			z = existing.z,
			yawRadians = existing.yawRadians,
			footprintSize = existing.footprintSize,
			targetHeight = existingTargetHeight,
		})
	end
	local candidatePad: POIPadGeometry = {
		x = point.X,
		z = point.Y,
		yawRadians = yawRadians,
		footprintSize = asset.footprintSize,
		targetHeight = rootHeight,
	}
	table.insert(pads, candidatePad)
	local placementRoot = CFrame.new(point.X, 0, point.Y) * CFrame.Angles(0, yawRadians, 0)
	for folderName, socketCFrames in asset.socketLocalCFramesByFolder do
		for _, localCFrame in socketCFrames do
			local worldPosition = (placementRoot * localCFrame).Position
			local horizontal = Vector2.new(worldPosition.X, worldPosition.Z)
			local groundHeight = TerrainHeightmap.GetPaddedSurfaceHeight(sampler, pads, horizontal.X, horizontal.Y)
			if groundHeight == nil then
				return false
			end
			if folderName == "Entrances" and minimumSurfaceY ~= nil and groundHeight < minimumSurfaceY then
				return false
			end
			if folderName == "Entrances" and caveId == "Cave_CrimsonChamber" then
				-- The inner tunnel extends below its roof by its full height;
				-- the chamber's clamped floor alone cannot prove carve clearance.
				local minimumTunnelEntranceY = MAP.CENTRAL_CAMP.AUTHORED_GROUND_Y
					+ MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
					+ MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS
					+ MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS
					+ MAP.SUBSURFACE.INNER_TUNNEL_HEIGHT_STUDS
				if groundHeight < minimumTunnelEntranceY then
					return false
				end
			end
			local slope = TerrainHeightmap.GetPaddedSlopeDegrees(sampler, pads, horizontal.X, horizontal.Y)
			if slope > maximumSlopeDegrees + 0.01 then
				return false
			end
			if
				folderName == "Entrances"
				and math.abs(rootHeight + worldPosition.Y - groundHeight)
					> PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS
			then
				return false
			end
		end
	end
	if includeApronWriterSweep ~= false then
		if not isPOIApronSlopeSafe(candidatePad, pads, sampler, center) then
			return false
		end
	end
	return true
end

local function isPOICandidateApronWriterSweepSafe(
	point: Vector2,
	yawRadians: number,
	asset: POIAssetMetadata,
	placed: { POIManifestEntry },
	sampler: TerrainHeightmap.Sampler,
	center: Vector2
): boolean
	local rootHeight = sampler:GetSurfaceHeight(point.X, point.Y)
	if rootHeight == nil then
		return false
	end
	local pads: { POIPadGeometry } = {}
	for _, existing in placed do
		local existingTargetHeight = sampler:GetSurfaceHeight(existing.x, existing.z)
		if existingTargetHeight == nil then
			return false
		end
		table.insert(pads, {
			x = existing.x,
			z = existing.z,
			yawRadians = existing.yawRadians,
			footprintSize = existing.footprintSize,
			targetHeight = existingTargetHeight,
		})
	end
	local candidatePad: POIPadGeometry = {
		x = point.X,
		z = point.Y,
		yawRadians = yawRadians,
		footprintSize = asset.footprintSize,
		targetHeight = rootHeight,
	}
	table.insert(pads, candidatePad)
	return isPOIApronSlopeSafe(candidatePad, pads, sampler, center)
end

local function getPOIMinimumSurfaceY(poiId: string, ordinal: number): number?
	local caveId = POIAllocationRules.GetCaveId(poiId, ordinal)
	if caveId == "Cave_CrimsonChamber" then
		-- The open chamber floor is clamped above the Baseplate. Its entrance
		-- still needs roof clearance plus a margin above that clamped floor.
		return MAP.CENTRAL_CAMP.AUTHORED_GROUND_Y
			+ MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
			+ MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS
			+ MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS * 2
	end
	if caveId ~= "Cave_DrillExcavation" then
		return nil
	end
	return MAP.CENTRAL_CAMP.AUTHORED_GROUND_Y
		+ MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
		+ MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS
		+ MAP.SUBSURFACE.DRILL_CHAMBER_SIZE.Y
		+ MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS
end

makeReservedPOIEntries = function(reservations: { [string]: POIReservation }): { POIManifestEntry }
	local placed: { POIManifestEntry } = {}
	for _, reservation in getOrderedPOIReservations(reservations) do
		table.insert(
			placed,
			(
					{
						poiId = reservation.poiId,
						x = reservation.point.X,
						z = reservation.point.Y,
						yawRadians = reservation.yawRadians,
						footprintSize = reservation.asset.footprintSize,
						footprintRadius = reservation.asset.footprintRadius,
					} :: any
				) :: POIManifestEntry
		)
	end
	return placed
end

local function selectFirstWitnessSafeCandidate<T>(
	candidateCount: number,
	evaluateCandidate: (number) -> (T?, boolean),
	hasDecorWitness: (T) -> boolean,
	isFinalCandidateSafe: ((T) -> boolean)?
): T?
	for ordinal = 1, candidateCount do
		local candidate, shouldStop = evaluateCandidate(ordinal)
		if shouldStop then
			return nil
		end
		if candidate ~= nil and hasDecorWitness(candidate :: T) then
			if isFinalCandidateSafe == nil or isFinalCandidateSafe(candidate :: T) then
				return candidate
			end
		end
	end
	return nil
end

-- Pure diagnostic seam that pins the production loop's continue-after-hostile-witness behavior.
function WorldManifestBuilderV3.SelectFirstWitnessSafePOICandidateForTest(orderedCandidates: {
	{
		id: string,
		terrainSafe: boolean,
		decorWitnessSafe: boolean,
		finalSafetySafe: boolean?,
	}
}): (string?, { string })
	local callbackTrace: { string } = {}
	local selected = selectFirstWitnessSafeCandidate(#orderedCandidates, function(ordinal)
		local candidate = orderedCandidates[ordinal]
		if candidate.terrainSafe then
			return candidate, false
		end
		return nil, false
	end, function(candidate)
		table.insert(callbackTrace, `witness:{candidate.id}`)
		return candidate.decorWitnessSafe
	end, function(candidate)
		table.insert(callbackTrace, `final:{candidate.id}`)
		return candidate.finalSafetySafe ~= false
	end)
	return if selected == nil then nil else selected.id, table.freeze(callbackTrace)
end

findHostPOIReservation = function(
	worldSeed: number,
	center: Vector2,
	poiId: string,
	ordinal: number,
	assets: { POIAssetMetadata },
	hostFormation: FormationEntry,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	sampler: TerrainHeightmap.Sampler
): POIReservation?
	local definition = POIS.DEFINITIONS[poiId]
	local asset = choosePreferredAsset(assets)
	local caveId = POIAllocationRules.GetCaveId(poiId, ordinal)
	local band = WorldGeometry.GetRevealBand(hostFormation.revealLevel)
	local maximumHostDistance = FormationGeometry.GetHostBroadPhaseRadius(hostFormation)
		+ asset.footprintRadius
		+ TERRAIN.POI_PAD_BLEND_STUDS
	local hostDistance = (Vector2.new(hostFormation.x, hostFormation.z) - center).Magnitude
	local minimumCampDistance = math.max(
		math.max(band.innerRadius, PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS) + 4,
		hostDistance - maximumHostDistance
	)
	local maximumCampDistance = math.min(
		band.outerRadius - asset.footprintRadius - 4,
		WorldGeometry.GetMaximumRequiredContentRadius(hostFormation.revealLevel)
			- getMaximumHorizontalSocketOffset(asset),
		hostDistance + maximumHostDistance
	)
	if maximumCampDistance <= minimumCampDistance then
		return nil
	end

	local random = SeedUtil.NewRandom(worldSeed, `POI:{poiId}:{ordinal}`)
	local boundaryAngleSteps = PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS
	local boundaryYawSteps = PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS
	local boundaryCandidateCount = boundaryAngleSteps * boundaryYawSteps
	local intersectionMargin = PLACEMENT.POI_FALLBACK_INTERSECTION_MARGIN_RATIO
	local maximumYawOffset = math.rad(PLACEMENT.POI_FALLBACK_MAX_YAW_DEGREES)
	local radiusRotation = random:NextNumber()
	local angleRotation = random:NextNumber()
	local yawRotation = random:NextNumber()
	local fullSafetyChecks = 0
	local placed = makeReservedPOIEntries(reservations)
	return selectFirstWitnessSafeCandidate(PLACEMENT.POI_CANDIDATE_POOL_SIZE, function(attempt)
		local fallbackOrdinal = attempt
		local candidate: Vector2
		local yawRadians: number
		if fallbackOrdinal <= boundaryCandidateCount then
			local yawIndex = (fallbackOrdinal - 1) % boundaryYawSteps
			local angleIndex = math.floor((fallbackOrdinal - 1) / boundaryYawSteps)
			local angleAlpha = angleIndex / (boundaryAngleSteps - 1)
			local normalizedAngle = (angleAlpha * 2 - 1) * (1 - intersectionMargin)
			candidate = pointInHostIntersection(
				center,
				hostFormation,
				maximumCampDistance,
				maximumHostDistance,
				normalizedAngle
			)
			local yawAlpha = yawIndex / (boundaryYawSteps - 1)
			yawRadians = hostFormation.yawRadians + (yawAlpha * 2 - 1) * maximumYawOffset
		else
			local interiorOrdinal = fallbackOrdinal - boundaryCandidateCount
			local radiusAlpha = fractional(radicalInverse(interiorOrdinal, 2) + radiusRotation)
			local angleAlpha = fractional(radicalInverse(interiorOrdinal, 3) + angleRotation)
			local yawAlpha = fractional(radicalInverse(interiorOrdinal, 5) + yawRotation)
			local campDistance = minimumCampDistance + (maximumCampDistance - minimumCampDistance) * radiusAlpha
			yawRadians = hostFormation.yawRadians + (yawAlpha * 2 - 1) * maximumYawOffset
			candidate = pointInHostIntersection(
				center,
				hostFormation,
				campDistance,
				maximumHostDistance,
				(angleAlpha * 2 - 1) * (1 - intersectionMargin)
			)
		end
		if
			not isPOICandidateGeometrySafe(
				candidate,
				yawRadians,
				asset,
				caveId,
				hostFormation,
				formations,
				hostFormation.revealLevel,
				definition.minimumSpacingStuds,
				center,
				routes,
				placed
			)
		then
			return nil, false
		end
		if fullSafetyChecks >= PLACEMENT.POI_FULL_SAFETY_CHECK_CAP then
			return nil, true
		end
		fullSafetyChecks += 1
		if
			isPOICandidateSafe(
				candidate,
				yawRadians,
				asset,
				caveId,
				hostFormation,
				formations,
				hostFormation.revealLevel,
				definition.minimumSpacingStuds,
				definition.maximumSlopeDegrees,
				getPOIMinimumSurfaceY(poiId, ordinal),
				center,
				routes,
				placed,
				sampler,
				false
			)
		then
			return {
				poiId = poiId,
				ordinal = ordinal,
				formationId = hostFormation.id,
				point = candidate,
				yawRadians = yawRadians,
				asset = asset,
				revealLevel = hostFormation.revealLevel,
				minimumSpacingStuds = definition.minimumSpacingStuds,
				maximumSlopeDegrees = definition.maximumSlopeDegrees,
				minimumSurfaceY = getPOIMinimumSurfaceY(poiId, ordinal),
			},
				false
		end
		return nil, false
	end, function(reservation)
		local candidateReservations = table.clone(reservations)
		candidateReservations[getPOIReservationKey(reservation.poiId, reservation.ordinal)] = reservation
		return formationHasPreResourceDecorWitness(
			worldSeed,
			center,
			formations,
			routes,
			candidateReservations,
			hostFormation
		)
	end, function(reservation)
		return isPOICandidateApronWriterSweepSafe(
			reservation.point,
			reservation.yawRadians,
			reservation.asset,
			placed,
			sampler,
			center
		)
	end)
end

reservationsRemainSafe = function(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	changedFormation: FormationEntry?
): boolean
	if next(reservations) == nil then
		return true
	end
	local affectedReservationKeys: { [string]: boolean }? = nil
	if changedFormation ~= nil then
		local changedCenter = Vector2.new(changedFormation.x, changedFormation.z)
		local changedRadius = FormationGeometry.GetHostBroadPhaseRadius(changedFormation)
		local affected: { [string]: boolean } = {}
		for key, reservation in reservations do
			local clearance = math.max(
				reservation.asset.footprintRadius,
				getMaximumHorizontalSocketOffset(reservation.asset)
			) + TERRAIN.POI_PAD_BLEND_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS * 2
			if (reservation.point - changedCenter).Magnitude <= changedRadius + clearance then
				affected[key] = true
			end
		end
		if next(affected) == nil then
			return true
		end
		affectedReservationKeys = affected
	end

	local formationById: { [string]: FormationEntry } = {}
	for _, formation in formations do
		formationById[formation.id] = formation
	end
	local provisionalManifest: any = {
		worldSeed = worldSeed,
		center = center,
		formations = formations,
		terrainFeatures = {},
		decorationClusters = {},
		raidDirections = {},
		raidRoutes = routes,
		pois = {},
	}
	local sampler = cacheCandidateSampler(TerrainHeightmap.new(provisionalManifest, false))
	local placed: { POIManifestEntry } = {}
	for _, reservation in getOrderedPOIReservations(reservations) do
		local hostFormation = formationById[reservation.formationId]
		if hostFormation == nil then
			return false
		end
		-- Existing reservations already passed this check before the candidate was
		-- added. Its bounded influence cannot change a distant foundation/socket.
		-- Keep all prior pads in `placed`; the final nil-change pass still checks all.
		local mustRevalidate = affectedReservationKeys == nil
			or affectedReservationKeys[getPOIReservationKey(reservation.poiId, reservation.ordinal)] == true
		if
			mustRevalidate
			and not isPOICandidateSafe(
				reservation.point,
				reservation.yawRadians,
				reservation.asset,
				POIAllocationRules.GetCaveId(reservation.poiId, reservation.ordinal),
				hostFormation,
				formations,
				reservation.revealLevel,
				reservation.minimumSpacingStuds,
				reservation.maximumSlopeDegrees,
				reservation.minimumSurfaceY,
				center,
				routes,
				placed,
				sampler
			)
		then
			return false
		end
		table.insert(
			placed,
			(
					{
						poiId = reservation.poiId,
						x = reservation.point.X,
						z = reservation.point.Y,
						yawRadians = reservation.yawRadians,
						footprintSize = reservation.asset.footprintSize,
						footprintRadius = reservation.asset.footprintRadius,
					} :: any
				) :: POIManifestEntry
		)
	end
	return true
end

local function buildPOIs(
	worldSeed: number,
	center: Vector2,
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	formations: { FormationEntry },
	reservations: { [string]: POIReservation }
): { POIManifestEntry }
	local result: { POIManifestEntry } = {}
	local formationById: { [string]: FormationEntry } = {}
	for _, formation in formations do
		formationById[formation.id] = formation
	end
	local orderedReservations = getOrderedPOIReservations(reservations)
	-- Rescue sites depend on where every site of a type landed around the camp.
	local rescueSites: { POIAllocationRules.POISitePoint } = {}
	for _, reservation in orderedReservations do
		table.insert(rescueSites, {
			poiId = reservation.poiId,
			ordinal = reservation.ordinal,
			x = reservation.point.X,
			z = reservation.point.Y,
		})
	end
	local rescueOrdinalsByPOIId = POIAllocationRules.RescueOrdinalsByPOI(worldSeed, rescueSites, center)
	for _, reservation in orderedReservations do
		local poiId = reservation.poiId
		local definition = POIS.DEFINITIONS[poiId]
		local formationId = POIAllocationRules.GetHostFormationId(poiId, reservation.ordinal)
		local formation = formationById[formationId]
		if formation == nil then
			error(`[WorldManifestBuilderV3] POI {poiId} has no required formation {formationId}`, 2)
		end
		local assets = assetsByPOIId[poiId]
		if assets == nil or #assets == 0 then
			error(`[WorldManifestBuilderV3] POI {poiId} has no asset registry entry`, 2)
		end
		local asset = choosePreferredAsset(assets)
		if reservation.formationId ~= formation.id or reservation.asset.assetName ~= asset.assetName then
			error(`[WorldManifestBuilderV3] POI {poiId} reservation provenance changed`, 2)
		end
		-- Build() just revalidated every reservation against this exact sampler,
		-- placement order, and formation set. Avoid repeating the full apron sweep
		-- here; provenance remains fail-closed before manifest publication.
		local point = reservation.point
		local yawRadians = reservation.yawRadians
		local ordinalText = string.format("%02d", reservation.ordinal)
		local placementSocketId = `{formation.id}:POI:{poiId}:{ordinalText}:Fallback`
		for _, existingSocket in formation.poiSockets do
			if existingSocket.id == placementSocketId then
				error(`[WorldManifestBuilderV3] Duplicate derived POI socket {placementSocketId}`, 2)
			end
		end
		table.insert(formation.poiSockets, {
			id = placementSocketId,
			formationId = formation.id,
			poiType = poiId,
			revealLevel = formation.revealLevel,
			sectorId = formation.sectorId,
			x = point.X,
			z = point.Y,
			yawRadians = yawRadians,
			maximumSlopeDegrees = definition.maximumSlopeDegrees,
		})
		table.insert(result, {
			instanceId = `{poiId}_{ordinalText}`,
			poiId = poiId,
			variantId = asset.variantId,
			assetName = asset.assetName,
			contentProfileId = POIAllocationRules.GetContentProfileId(
				poiId,
				reservation.ordinal,
				rescueOrdinalsByPOIId[poiId]
			),
			revealLevel = formation.revealLevel,
			localSeed = SeedUtil.DeriveSeed(worldSeed, `POI:{poiId}:{reservation.ordinal}`),
			x = point.X,
			z = point.Y,
			yawRadians = yawRadians,
			footprintSize = asset.footprintSize,
			footprintRadius = asset.footprintRadius,
			formationId = formation.id,
			placementSocketId = placementSocketId,
			terrainAdjustmentRadiusStuds = TERRAIN.POI_PAD_BLEND_STUDS,
			caveId = POIAllocationRules.GetCaveId(poiId, reservation.ordinal),
		})
	end
	return result
end

local maximumDecorInfluenceRadiusByDefinition: { [any]: number } = {}

local function maximumDecorInfluenceRadius(familyDefinition: any): number
	local cachedRadius = maximumDecorInfluenceRadiusByDefinition[familyDefinition]
	if cachedRadius ~= nil then
		return cachedRadius
	end

	local maximumRadius = 0
	for _, familyId in MAP.DECOR.FAMILY_ORDER do
		if MAP.DECOR.FAMILIES[familyId] == familyDefinition then
			maximumRadius = MAP.DECOR.GetMaximumImportedRockFootprintRadiusStuds(familyId)
			break
		end
	end
	local terrainStamp = familyDefinition.terrainStamp
	if type(terrainStamp) ~= "table" then
		maximumDecorInfluenceRadiusByDefinition[familyDefinition] = maximumRadius
		return maximumRadius
	end
	for _, profile in terrainStamp.profilesByTemplate do
		maximumRadius = math.max(maximumRadius, profile.radiusStuds * (1 + profile.rimBlendRatio))
	end
	maximumRadius *= familyDefinition.cluster.scale.maximum
	maximumDecorInfluenceRadiusByDefinition[familyDefinition] = maximumRadius
	return maximumRadius
end

type DecorWitnessFamilyRank = {
	family: string,
	influenceRadius: number,
	originalIndex: number,
}

local preResourceDecorWitnessFamiliesByArchetype: { [string]: { string } } = {}

local function getPreResourceDecorWitnessFamilies(archetype: string): { string }
	local cachedFamilies = preResourceDecorWitnessFamiliesByArchetype[archetype]
	if cachedFamilies ~= nil then
		return cachedFamilies
	end

	local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[archetype]
	local rankedFamilies: { DecorWitnessFamilyRank } = table.create(#formationDefinition.decorFamilies)
	for originalIndex, family in formationDefinition.decorFamilies do
		table.insert(rankedFamilies, {
			family = family,
			influenceRadius = maximumDecorInfluenceRadius(MAP.DECOR.FAMILIES[family]),
			originalIndex = originalIndex,
		})
	end
	table.sort(rankedFamilies, function(first, second)
		if first.influenceRadius ~= second.influenceRadius then
			return first.influenceRadius < second.influenceRadius
		end
		return first.originalIndex < second.originalIndex
	end)

	local families: { string } = table.create(#rankedFamilies)
	for _, rankedFamily in rankedFamilies do
		table.insert(families, rankedFamily.family)
	end
	preResourceDecorWitnessFamiliesByArchetype[archetype] = families
	return families
end

-- Pure diagnostic seam that pins the production witness's smallest-envelope-
-- first cache without exposing or mutating the cached table itself.
function WorldManifestBuilderV3.GetPreResourceDecorWitnessFamilyOrderForTest(archetype: string): { string }
	if FORMATIONS.ARCHETYPES[archetype] == nil then
		error(`[WorldManifestBuilderV3] Unknown formation archetype {archetype}`, 2)
	end
	return table.freeze(table.clone(getPreResourceDecorWitnessFamilies(archetype)))
end

local function getDefaultRockAssemblyType(formation: FormationEntry): Types.RockAssemblyType
	local overrides = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.FORMATION_OVERRIDES_BY_LEVEL[formation.revealLevel]
	if overrides ~= nil and overrides[formation.archetype] ~= nil then
		return overrides[formation.archetype]
	end
	local profileKind = FORMATIONS.ARCHETYPES[formation.archetype].profileKind
	if
		profileKind == "Crater"
		or profileKind == "AnomalyCrater"
		or profileKind == "EjectaFan"
		or profileKind == "EjectaStreak"
	then
		return "CraterEjecta"
	elseif profileKind == "Ridge" or profileKind == "Escarpment" then
		return "RidgeFeature"
	elseif profileKind == "Rille" or profileKind == "Trench" then
		return "LocalOutcrop"
	end
	return "BoulderField"
end

local function getAssemblyRecipeEntry(assemblyType: Types.RockAssemblyType, ordinal: number): any
	local recipe = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
	local entry = if type(recipe) == "table" then recipe[ordinal] else nil
	if type(entry) ~= "table" or type(entry.category) ~= "string" or type(entry.role) ~= "string" then
		error(`[WorldManifestBuilderV3] Rock assembly {assemblyType} has no explicit recipe entry {ordinal}`, 2)
	end
	return entry
end

local function getAssemblyRequiredCoreCount(assemblyType: Types.RockAssemblyType): number
	local recipe = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
	local count = 0
	for _, entry in recipe do
		if entry.requiredCore ~= true then
			break
		end
		count += 1
	end
	return count
end

local function getRequiredDecorPlacementCount(formation: FormationEntry, familyDefinition: any): number
	return math.max(
		familyDefinition.cluster.minimumCount,
		getAssemblyRequiredCoreCount(getDefaultRockAssemblyType(formation))
	)
end

local function getPreResourceDecorWitnessMinimumPlacementCount(
	scaleClass: string,
	familyDefinition: any,
	assemblyType: Types.RockAssemblyType?
): number
	if scaleClass ~= "Medium" then
		return 1
	end
	local requiredCoreCount = if assemblyType == nil then 0 else getAssemblyRequiredCoreCount(assemblyType)
	return math.max(familyDefinition.cluster.minimumCount, requiredCoreCount)
end

-- Pure policy seam: Medium transforms must be capable of the same complete
-- cluster later required to distinguish resource occlusion from bad geometry;
-- Major transforms retain their historical one-safe-root feasibility contract.
function WorldManifestBuilderV3.GetPreResourceDecorWitnessMinimumPlacementCountForTest(
	scaleClass: string,
	family: string,
	assemblyType: Types.RockAssemblyType?
): number
	local familyDefinition = MAP.DECOR.FAMILIES[family]
	if familyDefinition == nil then
		error(`[WorldManifestBuilderV3] Unknown decoration family {family}`, 2)
	end
	return getPreResourceDecorWitnessMinimumPlacementCount(scaleClass, familyDefinition, assemblyType)
end

local function isDecorPointClearOfRoutes(point: Vector2, routes: { RaidRoute }, additionalClearance: number): boolean
	for _, route in routes do
		local clearance = route.widthStuds * 0.5 + MAP.DECOR.PLACEMENT.ROUTE_CORE_CLEARANCE_STUDS + additionalClearance
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			if
				distanceToRouteSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
				< clearance
			then
				return false
			end
		end
	end
	return true
end

local function isDecorPointGeometrySafeForInfluence(
	point: Vector2,
	revealLevel: number,
	decorInfluenceRadius: number,
	isTerrainStamp: boolean,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint }
): boolean
	local band = WorldGeometry.GetRevealBand(revealLevel)
	local distanceFromCenter = (point - center).Magnitude
	if
		distanceFromCenter - decorInfluenceRadius < band.innerRadius
		or distanceFromCenter + decorInfluenceRadius > band.outerRadius
	then
		return false
	end
	if
		distanceFromCenter
		< TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS
			+ MAP.DECOR.PLACEMENT.CAMP_PATH_CLEARANCE_STUDS
			+ decorInfluenceRadius
	then
		return false
	end
	if not isDecorPointClearOfRoutes(point, routes, decorInfluenceRadius) then
		return false
	end
	for _, poi in pois do
		local violatesClearance = if isTerrainStamp
			then not TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(poi, point, decorInfluenceRadius)
			else (point - Vector2.new(poi.x, poi.z)).Magnitude
				< poi.footprintRadius + MAP.DECOR.PLACEMENT.POI_CLEARANCE_STUDS + decorInfluenceRadius
		if violatesClearance then
			return false
		end
	end
	for _, resource in resources do
		if
			(point - Vector2.new(resource.x, resource.z)).Magnitude
			< MAP.DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS + decorInfluenceRadius
		then
			return false
		end
	end
	return true
end

local function isDecorPointGeometrySafe(
	point: Vector2,
	revealLevel: number,
	familyDefinition: any,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint }
): boolean
	return isDecorPointGeometrySafeForInfluence(
		point,
		revealLevel,
		maximumDecorInfluenceRadius(familyDefinition),
		type(familyDefinition.terrainStamp) == "table",
		center,
		routes,
		pois,
		resources
	)
end

local function isDecorPointSurfaceSafe(
	point: Vector2,
	familyDefinition: any,
	sampler: TerrainHeightmap.Sampler
): boolean
	local surfaceHeight = sampler:GetSurfaceHeight(point.X, point.Y)
	if surfaceHeight == nil then
		return false
	end
	return sampler:GetSlopeDegrees(point.X, point.Y) <= familyDefinition.cluster.maximumSlopeDegrees
end

local function isDecorPointSafe(
	point: Vector2,
	revealLevel: number,
	familyDefinition: any,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler
): boolean
	return isDecorPointGeometrySafe(point, revealLevel, familyDefinition, center, routes, pois, resources)
		and isDecorPointSurfaceSafe(point, familyDefinition, sampler)
end

local function makeLazyTerrainSampler(factory: () -> TerrainHeightmap.Sampler): () -> TerrainHeightmap.Sampler
	local sampler: TerrainHeightmap.Sampler? = nil
	return function(): TerrainHeightmap.Sampler
		local resolvedSampler = sampler
		if resolvedSampler == nil then
			resolvedSampler = factory()
			sampler = resolvedSampler
		end
		return resolvedSampler
	end
end

local function nearestDecorPlacementDistance(point: Vector2, placements: { Types.DecorationPlacement }): number
	local nearest = math.huge
	for _, placement in placements do
		nearest = math.min(nearest, (point - Vector2.new(placement.x, placement.z)).Magnitude)
	end
	return nearest
end

local function makeDecorPlacement(
	random: Random,
	point: Vector2,
	formation: FormationEntry,
	familyDefinition: any
): Types.DecorationPlacement
	local scaleRange = familyDefinition.cluster.scale
	local yawJitter = math.rad(familyDefinition.cluster.yawJitterDegrees)
	return {
		placementMode = "Surface",
		x = point.X,
		z = point.Y,
		yawRadians = normalizeAngle(formation.yawRadians + random:NextNumber(-yawJitter, yawJitter)),
		scale = random:NextNumber(scaleRange.minimum, scaleRange.maximum),
		variantIndex = random:NextInteger(1, #familyDefinition.templateNames),
	}
end

local function getDecorPlacementInfluenceRadius(
	formation: FormationEntry,
	family: string,
	ordinal: number,
	useAssemblyRecipeSafety: boolean
): number
	if useAssemblyRecipeSafety and MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] ~= nil then
		local entry = getAssemblyRecipeEntry(getDefaultRockAssemblyType(formation), ordinal)
		return MAP.DECOR.ROCK_ASSETS.CATEGORIES[entry.category].maximumPlacementFootprintRadiusStuds
	end
	return maximumDecorInfluenceRadius(MAP.DECOR.FAMILIES[family])
end

local function areRequiredCorePointsSeparated(
	firstPoint: Vector2,
	firstCategoryId: string,
	secondPoint: Vector2,
	secondCategoryId: string
): boolean
	local firstCategory = MAP.DECOR.ROCK_ASSETS.CATEGORIES[firstCategoryId]
	local secondCategory = MAP.DECOR.ROCK_ASSETS.CATEGORIES[secondCategoryId]
	local ratio = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO
	local minimumDistance = ratio
		* (firstCategory.maximumPlacementFootprintRadiusStuds + secondCategory.maximumPlacementFootprintRadiusStuds)
	return (firstPoint - secondPoint).Magnitude + EPSILON >= minimumDistance
end

local function isRequiredCoreSeparationSafe(
	point: Vector2,
	formation: FormationEntry,
	ordinal: number,
	placements: { Types.DecorationPlacement }
): boolean
	local assemblyType = getDefaultRockAssemblyType(formation)
	local entry = getAssemblyRecipeEntry(assemblyType, ordinal)
	if entry.requiredCore ~= true then
		return true
	end
	for priorOrdinal, priorPlacement in placements do
		local priorEntry = getAssemblyRecipeEntry(assemblyType, priorOrdinal)
		if priorEntry.requiredCore ~= true then
			continue
		end
		if
			not areRequiredCorePointsSeparated(
				point,
				entry.category,
				Vector2.new(priorPlacement.x, priorPlacement.z),
				priorEntry.category
			)
		then
			return false
		end
	end
	return true
end

local function isDecorPointGeometrySafeForOrdinal(
	point: Vector2,
	formation: FormationEntry,
	family: string,
	ordinal: number,
	useAssemblyRecipeSafety: boolean,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint }
): boolean
	local familyDefinition = MAP.DECOR.FAMILIES[family]
	return isDecorPointGeometrySafeForInfluence(
		point,
		formation.revealLevel,
		getDecorPlacementInfluenceRadius(formation, family, ordinal, useAssemblyRecipeSafety),
		type(familyDefinition.terrainStamp) == "table",
		center,
		routes,
		pois,
		resources
	)
end

local function isDecorPointSafeForOrdinal(
	point: Vector2,
	formation: FormationEntry,
	family: string,
	ordinal: number,
	useAssemblyRecipeSafety: boolean,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler
): boolean
	return isDecorPointGeometrySafeForOrdinal(
		point,
		formation,
		family,
		ordinal,
		useAssemblyRecipeSafety,
		center,
		routes,
		pois,
		resources
	) and isDecorPointSurfaceSafe(point, MAP.DECOR.FAMILIES[family], sampler)
end

local function isRequiredCoreClearOfStarterReservation(
	point: Vector2,
	formation: FormationEntry,
	family: string,
	ordinal: number,
	reservation: DecorClusterCandidate
): boolean
	if reservation.formation == formation or MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] == nil then
		return true
	end
	local entry = getAssemblyRecipeEntry(getDefaultRockAssemblyType(formation), ordinal)
	if entry.requiredCore ~= true then
		return true
	end
	local radius = MAP.DECOR.ROCK_ASSETS.CATEGORIES[entry.category].maximumPlacementFootprintRadiusStuds
	for reservedOrdinal, placement in reservation.placements do
		local reservedEntry =
			getAssemblyRecipeEntry(getDefaultRockAssemblyType(reservation.formation :: FormationEntry), reservedOrdinal)
		local reservedRadius =
			MAP.DECOR.ROCK_ASSETS.CATEGORIES[reservedEntry.category].maximumPlacementFootprintRadiusStuds
		-- Native publication admits controlled overlap between loose required cores.
		-- Catalog envelopes conservatively cover every authored variant and tilt.
		local bothLoose = string.sub(entry.category, 1, 6) == "Loose_"
			and string.sub(reservedEntry.category, 1, 6) == "Loose_"
		local ratio = if bothLoose
			then MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO
			else 1
		if (point - Vector2.new(placement.x, placement.z)).Magnitude < ratio * (radius + reservedRadius) + EPSILON then
			return false
		end
	end
	return true
end

local function chooseNextDecorClusterPoint(
	random: Random,
	anchor: Vector2,
	placements: { Types.DecorationPlacement },
	formation: FormationEntry,
	family: string,
	familyDefinition: any,
	useAssemblyRecipeSafety: boolean,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler,
	additionalPointSafe: ((Vector2, number) -> boolean)?
): Vector2?
	local clusterDefinition = familyDefinition.cluster
	local minimumRadius = clusterDefinition.minimumRadiusStuds
	local maximumRadius = clusterDefinition.maximumRadiusStuds
	local minimumSpacing = clusterDefinition.minimumSpacingStuds
	for _ = 1, MAP.DECOR.PLACEMENT.INSTANCE_ATTEMPTS do
		local bestPoint: Vector2? = nil
		local bestDistance = -math.huge
		for _ = 1, MAP.DECOR.PLACEMENT.BLUE_NOISE_CANDIDATES_PER_INSTANCE do
			local radius = math.sqrt(random:NextNumber(minimumRadius ^ 2, maximumRadius ^ 2))
			local angle = random:NextNumber(0, TAU)
			local point = anchor + Vector2.new(math.cos(angle), math.sin(angle)) * radius
			local nearest = nearestDecorPlacementDistance(point, placements)
			if
				nearest >= minimumSpacing
				and nearest > bestDistance
				and (additionalPointSafe == nil or additionalPointSafe(point, #placements + 1))
				and (not useAssemblyRecipeSafety or isRequiredCoreSeparationSafe(
					point,
					formation,
					#placements + 1,
					placements
				))
				and isDecorPointSafeForOrdinal(
					point,
					formation,
					family,
					#placements + 1,
					useAssemblyRecipeSafety,
					center,
					routes,
					pois,
					resources,
					sampler
				)
			then
				bestPoint = point
				bestDistance = nearest
			end
		end
		if bestPoint ~= nil then
			return bestPoint
		end
	end
	return nil
end

local function decorFallbackLocalPosition(
	shape: LocalInfluenceShape,
	attempt: number,
	boundaryAttemptCount: number,
	boundaryRotation: number,
	firstInteriorRotation: number,
	secondInteriorRotation: number
): Vector2
	local insetRatio = MAP.DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
	if attempt <= boundaryAttemptCount then
		local perimeterAlpha = fractional((attempt - 1) / boundaryAttemptCount + boundaryRotation)
		if shape.kind == "Circle" then
			local angle = perimeterAlpha * TAU
			return Vector2.new(math.cos(angle), math.sin(angle)) * shape.radius * insetRatio
		end

		local halfSize = (shape.halfSize :: Vector2) * insetRatio
		local edgePosition = perimeterAlpha * 4
		local edgeIndex = math.floor(edgePosition)
		local edgeAlpha = (edgePosition - edgeIndex) * 2 - 1
		if edgeIndex == 0 then
			return Vector2.new(edgeAlpha * halfSize.X, -halfSize.Y)
		elseif edgeIndex == 1 then
			return Vector2.new(halfSize.X, edgeAlpha * halfSize.Y)
		elseif edgeIndex == 2 then
			return Vector2.new(-edgeAlpha * halfSize.X, halfSize.Y)
		end
		return Vector2.new(-halfSize.X, -edgeAlpha * halfSize.Y)
	end

	local interiorOrdinal = attempt - boundaryAttemptCount
	local firstAlpha = fractional(radicalInverse(interiorOrdinal, 2) + firstInteriorRotation)
	local secondAlpha = fractional(radicalInverse(interiorOrdinal, 3) + secondInteriorRotation)
	if shape.kind == "Circle" then
		local radius = shape.radius * insetRatio * math.sqrt(firstAlpha)
		local angle = secondAlpha * TAU
		return Vector2.new(math.cos(angle), math.sin(angle)) * radius
	end
	local halfSize = (shape.halfSize :: Vector2) * insetRatio
	return Vector2.new((firstAlpha * 2 - 1) * halfSize.X, (secondAlpha * 2 - 1) * halfSize.Y)
end

local function visitFormationDecorAnchors(
	worldSeed: number,
	formation: FormationEntry,
	family: string,
	tryAnchor: (Vector2, Random) -> boolean,
	shouldVisitFallback: () -> boolean,
	reservationPhase: number?
): boolean
	local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
	local socketClasses: { string } = formationDefinition.socketClasses
	local suffix = if reservationPhase ~= nil and reservationPhase > 0
		then `:StarterReservation:{reservationPhase}`
		else ""
	local random = SeedUtil.NewRandom(worldSeed, `WorldDecor:Cluster:{formation.id}:{family}{suffix}`)
	for anchorAttempt = 1, MAP.DECOR.PLACEMENT.CLUSTER_ATTEMPTS do
		local socketClass = socketClasses[1 + ((anchorAttempt - 1) % #socketClasses)]
		local anchor = localToWorldXZ(formation, socketLocalPosition(random, formation, socketClass))
		if tryAnchor(anchor, random) then
			return true
		end
	end
	if not shouldVisitFallback() then
		return false
	end

	local fallbackRandom = SeedUtil.NewRandom(worldSeed, `WorldDecor:ClusterFallback:{formation.id}:{family}{suffix}`)
	local boundaryAttempts = MAP.DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_BOUNDARY_ATTEMPTS
	local interiorAttempts = MAP.DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INTERIOR_ATTEMPTS
	local totalAttempts = boundaryAttempts + interiorAttempts
	local shape = FormationGeometry.GetLocalInfluenceShape(formation)
	local boundaryRotation = fallbackRandom:NextNumber()
	local firstInteriorRotation = fallbackRandom:NextNumber()
	local secondInteriorRotation = fallbackRandom:NextNumber()
	for attempt = 1, totalAttempts do
		local localAnchor = decorFallbackLocalPosition(
			shape,
			attempt,
			boundaryAttempts,
			boundaryRotation,
			firstInteriorRotation,
			secondInteriorRotation
		)
		if tryAnchor(localToWorldXZ(formation, localAnchor), fallbackRandom) then
			return true
		end
	end
	return false
end

local function findBestFormationDecorPlacements(
	worldSeed: number,
	formation: FormationEntry,
	family: string,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	getSampler: () -> TerrainHeightmap.Sampler,
	minimumPlacementCount: number,
	stopAtMinimum: boolean,
	useAssemblyRecipeSafety: boolean,
	reservationPhase: number?,
	starterReservation: DecorClusterCandidate?
): { Types.DecorationPlacement }
	local familyDefinition: any = MAP.DECOR.FAMILIES[family]
	local clusterDefinition = familyDefinition.cluster
	local bestPlacements: { Types.DecorationPlacement } = {}
	local additionalPointSafe: ((Vector2, number) -> boolean)? = nil
	if starterReservation ~= nil then
		additionalPointSafe = function(point: Vector2, ordinal: number): boolean
			return isRequiredCoreClearOfStarterReservation(
				point,
				formation,
				family,
				ordinal,
				starterReservation :: DecorClusterCandidate
			)
		end
	end
	local function tryAnchor(anchor: Vector2, anchorRandom: Random): boolean
		if additionalPointSafe ~= nil and not additionalPointSafe(anchor, 1) then
			return false
		end
		if
			not isDecorPointGeometrySafeForOrdinal(
				anchor,
				formation,
				family,
				1,
				useAssemblyRecipeSafety,
				center,
				routes,
				pois,
				resources
			)
		then
			return false
		end
		local sampler = getSampler()
		if not isDecorPointSurfaceSafe(anchor, familyDefinition, sampler) then
			return false
		end

		local placements: { Types.DecorationPlacement } = {
			makeDecorPlacement(anchorRandom, anchor, formation, familyDefinition),
		}
		-- The Major pre-resource contract intentionally remains a one-safe-root
		-- proof. Only Medium formations may later omit surface decor for resource
		-- occlusion, so only they need the exact catalog-minimum cluster proof here.
		if stopAtMinimum and minimumPlacementCount == 1 then
			bestPlacements = placements
			return true
		end
		while #placements < clusterDefinition.maximumCount do
			local nextPoint = chooseNextDecorClusterPoint(
				anchorRandom,
				anchor,
				placements,
				formation,
				family,
				familyDefinition,
				useAssemblyRecipeSafety,
				center,
				routes,
				pois,
				resources,
				sampler,
				additionalPointSafe
			)
			if nextPoint == nil then
				break
			end
			table.insert(placements, makeDecorPlacement(anchorRandom, nextPoint, formation, familyDefinition))
		end
		if #placements > #bestPlacements then
			bestPlacements = placements
		end
		return #bestPlacements >= (if stopAtMinimum then minimumPlacementCount else clusterDefinition.maximumCount)
	end

	visitFormationDecorAnchors(worldSeed, formation, family, tryAnchor, function(): boolean
		return #bestPlacements < minimumPlacementCount
	end, reservationPhase)
	return bestPlacements
end

formationHasPreResourceDecorWitness = function(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	reservations: { [string]: POIReservation },
	formation: FormationEntry
): boolean
	local pois = makeReservedPOIEntries(reservations)
	local getSampler = makeLazyTerrainSampler(function(): TerrainHeightmap.Sampler
		local provisionalManifest: any = {
			worldSeed = worldSeed,
			center = center,
			formations = formations,
			terrainFeatures = {},
			decorationClusters = {},
			raidDirections = {},
			raidRoutes = routes,
			pois = pois,
		}
		return TerrainHeightmap.new(provisionalManifest, true)
	end)
	local resources: { DecorClearancePoint } = {}
	for _, family in getPreResourceDecorWitnessFamilies(formation.archetype) do
		local familyDefinition = MAP.DECOR.FAMILIES[family]
		local assemblyType = if MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] ~= nil
			then getDefaultRockAssemblyType(formation)
			else nil
		local minimumPlacementCount =
			getPreResourceDecorWitnessMinimumPlacementCount(formation.scaleClass, familyDefinition, assemblyType)
		local placements = findBestFormationDecorPlacements(
			worldSeed,
			formation,
			family,
			center,
			routes,
			pois,
			resources,
			getSampler,
			minimumPlacementCount,
			true,
			formation.scaleClass == "Medium"
		)
		if #placements >= minimumPlacementCount then
			return true
		end
	end
	return false
end

local function buildDecorClusterCandidate(
	worldSeed: number,
	formation: FormationEntry,
	family: string,
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler,
	reservationPhase: number?,
	starterReservation: DecorClusterCandidate?
): DecorClusterCandidate?
	local familyDefinition: any = MAP.DECOR.FAMILIES[family]
	local clusterDefinition = familyDefinition.cluster
	local importedRock = MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] ~= nil
	local requiredPlacementCount = if importedRock
		then getRequiredDecorPlacementCount(formation, familyDefinition)
		else clusterDefinition.minimumCount
	local bestPlacements = findBestFormationDecorPlacements(
		worldSeed,
		formation,
		family,
		center,
		routes,
		pois,
		resources,
		function(): TerrainHeightmap.Sampler
			return sampler
		end,
		requiredPlacementCount,
		false,
		true,
		reservationPhase,
		starterReservation
	)
	if #bestPlacements < requiredPlacementCount then
		return nil
	end
	local minimumCount = requiredPlacementCount
	local id = `{formation.id}:Cluster:{family}`
	return {
		id = id,
		assetFamily = family,
		formation = formation,
		revealLevel = formation.revealLevel,
		sectorId = formation.sectorId,
		collisionClass = familyDefinition.collisionClass,
		placements = bestPlacements,
		minimumCount = minimumCount,
		catalogMinimumSatisfied = #bestPlacements >= clusterDefinition.minimumCount,
		primitivePartBudget = familyDefinition.primitivePartBudget,
		maximumMapParts = familyDefinition.maximumMapParts,
		rank = SeedUtil.DeriveSeed(worldSeed, `WorldDecor:Select:{id}`),
	}
end

local function buildTerrainStampFallbackCandidate(
	worldSeed: number,
	family: string,
	revealLevel: number,
	fallbackIndex: number,
	center: Vector2,
	sectors: { SectorDefinition },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler,
	occupiedPlacements: { Types.DecorationPlacement }
): DecorClusterCandidate?
	local familyDefinition: any = MAP.DECOR.FAMILIES[family]
	local clusterDefinition = familyDefinition.cluster
	local random =
		SeedUtil.NewRandom(worldSeed, `WorldDecor:TerrainStampFallback:{family}:Reveal{revealLevel}:{fallbackIndex}`)
	local placements: { Types.DecorationPlacement } = {}
	local minimumSpacing = clusterDefinition.minimumSpacingStuds
	local band = WorldGeometry.GetRevealBand(revealLevel)
	local influenceRadius = maximumDecorInfluenceRadius(familyDefinition)
	local minimumRadius = band.innerRadius + influenceRadius
	local maximumRadius = band.outerRadius - influenceRadius
	if maximumRadius <= minimumRadius then
		return nil
	end

	for _ = 1, MAP.DECOR.PLACEMENT.CLUSTER_ATTEMPTS * MAP.DECOR.PLACEMENT.INSTANCE_ATTEMPTS do
		local radius = math.sqrt(random:NextNumber(minimumRadius ^ 2, maximumRadius ^ 2))
		local angle = random:NextNumber(0, TAU)
		local point = center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
		if
			nearestDecorPlacementDistance(point, occupiedPlacements) >= minimumSpacing
			and nearestDecorPlacementDistance(point, placements) >= minimumSpacing
			and isDecorPointSafe(point, revealLevel, familyDefinition, center, routes, pois, resources, sampler)
		then
			table.insert(placements, {
				placementMode = "Surface",
				x = point.X,
				z = point.Y,
				yawRadians = random:NextNumber(-math.pi, math.pi),
				scale = random:NextNumber(clusterDefinition.scale.minimum, clusterDefinition.scale.maximum),
				variantIndex = random:NextInteger(1, #familyDefinition.templateNames),
			})
			if #placements >= clusterDefinition.minimumCount then
				break
			end
		end
	end
	if #placements == 0 then
		return nil
	end

	local id = `World:Reveal{revealLevel}:Cluster:{family}:Fallback:{string.format("%02d", fallbackIndex)}`
	return {
		id = id,
		assetFamily = family,
		formation = nil,
		revealLevel = revealLevel,
		sectorId = getSectorId(Vector2.new(placements[1].x, placements[1].z), center, sectors),
		collisionClass = familyDefinition.collisionClass,
		placements = placements,
		minimumCount = math.min(clusterDefinition.minimumCount, #placements),
		catalogMinimumSatisfied = #placements >= clusterDefinition.minimumCount,
		primitivePartBudget = familyDefinition.primitivePartBudget,
		maximumMapParts = familyDefinition.maximumMapParts,
		rank = SeedUtil.DeriveSeed(worldSeed, `WorldDecor:Select:{id}`),
	}
end

-- Whether a formation can host the sightline landmark (a SIGHTLINE_CATEGORY rock) at publication.
local function canHostSightline(formation: FormationEntry): boolean
	if formation.scaleClass ~= "Major" then
		return false
	end
	local profileKind = FORMATIONS.ARCHETYPES[formation.archetype].profileKind
	return profileKind == "Crater"
		or profileKind == "AnomalyCrater"
		or profileKind == "Ridge"
		or profileKind == "Escarpment"
end

type SightlineWitness = {
	candidate: DecorClusterCandidate,
	placementIndex: number,
	shoulderPlacementIndex: number,
	coreFootPlacementIndex: number,
	height: number,
	rank: number,
}

local function buildDecorationClusters(
	worldSeed: number,
	center: Vector2,
	sectors: { SectorDefinition },
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	resources: { DecorClearancePoint },
	sampler: TerrainHeightmap.Sampler,
	coverageRepairObserver: ((depth: number, formationId: string) -> ())?,
	starterReservation: DecorClusterCandidate?,
	keepStarterFormationDecor: boolean?
): { DecorationCluster }
	local formationPlans: { DecorFormationPlan } = {}
	local candidates: { DecorClusterCandidate } = {}
	local terrainStampCandidates: { DecorClusterCandidate } = {}
	for _, formation in formations do
		local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
		local formationCandidates: { DecorClusterCandidate } = {}
		if starterReservation ~= nil and starterReservation.formation == formation then
			table.insert(candidates, starterReservation)
			-- A core pinned for the camp-ring sites (flag on only) leaves the formation's other
			-- decor families to the density fill, as natural decor does; the repair's does not.
			if keepStarterFormationDecor == true then
				for _, family in formationDefinition.decorFamilies do
					if family == starterReservation.assetFamily then
						continue
					end
					local candidate = buildDecorClusterCandidate(
						worldSeed,
						formation,
						family,
						center,
						routes,
						pois,
						resources,
						sampler,
						nil,
						starterReservation
					)
					if candidate ~= nil then
						table.insert(candidates, candidate)
						if candidate.primitivePartBudget == 0 then
							table.insert(terrainStampCandidates, candidate)
						end
					end
				end
			end
			-- This exact core is selected below and cannot be displaced by coverage repair.
			continue
		end
		for _, family in formationDefinition.decorFamilies do
			local candidate = buildDecorClusterCandidate(
				worldSeed,
				formation,
				family,
				center,
				routes,
				pois,
				resources,
				sampler,
				nil,
				starterReservation
			)
			if candidate ~= nil then
				table.insert(formationCandidates, candidate)
				table.insert(candidates, candidate)
				if candidate.primitivePartBudget == 0 then
					table.insert(terrainStampCandidates, candidate)
				end
			end
		end
		if #formationCandidates == 0 then
			-- Resource-aware blue-noise probes can follow a different greedy path after
			-- a blocked point is removed. Recheck the exact resource-blind semantic core:
			-- publish it when every placement is actually clear, or retain its first
			-- exact resource blocker as a certified omission proof. If no semantic
			-- core is safe even without resources, surface decor remains optional and
			-- the formation records a placement-quality omission instead.
			local witnessFamily: string? = nil
			local witnessPlacements: { Types.DecorationPlacement }? = nil
			local witnessBlockerSourceSocketId: string? = nil
			for _, family in formationDefinition.decorFamilies do
				local candidate = buildDecorClusterCandidate(
					worldSeed,
					formation,
					family,
					center,
					routes,
					pois,
					{},
					sampler,
					nil,
					starterReservation
				)
				if candidate ~= nil and candidate.catalogMinimumSatisfied then
					local certifiedMinimum = candidate.minimumCount
					local blockerSourceSocketId: string? = nil
					local placementCertificate: { Types.DecorationPlacement } = table.create(certifiedMinimum)
					for placementIndex = 1, certifiedMinimum do
						local placement = candidate.placements[placementIndex]
						placementCertificate[placementIndex] = {
							placementMode = placement.placementMode,
							x = placement.x,
							z = placement.z,
							yawRadians = placement.yawRadians,
							scale = placement.scale,
							variantIndex = placement.variantIndex,
						}
						local influenceRadius =
							getDecorPlacementInfluenceRadius(formation, family, placementIndex, true)
						local resourceClearance = MAP.DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS + influenceRadius
						local point = Vector2.new(placement.x, placement.z)
						if blockerSourceSocketId == nil then
							for _, resource in resources do
								if (point - Vector2.new(resource.x, resource.z)).Magnitude < resourceClearance then
									blockerSourceSocketId = resource.sourceSocketId
									break
								end
							end
						end
					end
					if blockerSourceSocketId == nil then
						candidate.placements = placementCertificate
						table.insert(formationCandidates, candidate)
						table.insert(candidates, candidate)
						if candidate.primitivePartBudget == 0 then
							table.insert(terrainStampCandidates, candidate)
						end
						continue
					end
					if witnessFamily == nil then
						witnessFamily = family
						witnessPlacements = placementCertificate
						witnessBlockerSourceSocketId = blockerSourceSocketId
					end
				end
			end

			if #formationCandidates == 0 then
				local canOmit = witnessFamily ~= nil
					and witnessPlacements ~= nil
					and witnessBlockerSourceSocketId ~= nil
				if canOmit then
					formation.surfaceDecorOmission = {
						reason = "ResourceClearanceOccluded",
						witnessFamily = witnessFamily :: string,
						witnessPlacements = witnessPlacements :: { Types.DecorationPlacement },
						witnessBlockerSourceSocketId = witnessBlockerSourceSocketId :: string,
					}
				else
					formation.surfaceDecorOmission = {
						reason = "PlacementConstraints",
					}
				end
				continue
			end
		end
		table.insert(formationPlans, {
			formation = formation,
			candidates = formationCandidates,
		})
	end
	table.sort(formationPlans, function(first, second)
		if #first.candidates ~= #second.candidates then
			return #first.candidates < #second.candidates
		end
		return first.formation.id < second.formation.id
	end)

	local selectedCounts: { [string]: number } = {}
	local selectedCandidates: { DecorClusterCandidate } = {}
	local familyParts: { [string]: number } = {}
	local familyInstances: { [string]: number } = {}
	local coverageSelections: { DecorCoverageSelection } = {}
	local estimatedParts = 0
	local maximumTargetParts = math.min(MAP.DECOR.BUDGETS.TARGET_MAXIMUM_PARTS, MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS)
	local selectedTerrainStampCount = 0
	local cachedSelectedTerrainSampler: TerrainHeightmap.Sampler? = nil

	local function isTerrainStampCandidate(candidate: DecorClusterCandidate): boolean
		return type(MAP.DECOR.FAMILIES[candidate.assetFamily].terrainStamp) == "table"
	end

	local function getAdjustedSelectionCount(
		candidate: DecorClusterCandidate,
		adjustments: { DecorSelectionAdjustment }
	): number
		local count = selectedCounts[candidate.id] or 0
		for _, adjustment in adjustments do
			if adjustment.candidate.id == candidate.id then
				count += adjustment.countDelta
			end
		end
		return count
	end

	local function getAdjustedSelectionCandidates(adjustments: { DecorSelectionAdjustment }): { DecorClusterCandidate }
		local candidateById: { [string]: DecorClusterCandidate } = {}
		for _, candidate in selectedCandidates do
			candidateById[candidate.id] = candidate
		end
		for _, adjustment in adjustments do
			candidateById[adjustment.candidate.id] = adjustment.candidate
		end

		local adjustedCandidates: { DecorClusterCandidate } = {}
		for _, candidate in candidateById do
			local count = getAdjustedSelectionCount(candidate, adjustments)
			if count < 0 or count > #candidate.placements then
				return {}
			end
			if count > 0 then
				table.insert(adjustedCandidates, candidate)
			end
		end
		table.sort(adjustedCandidates, function(first, second)
			return first.id < second.id
		end)
		return adjustedCandidates
	end

	local function makeAdjustedTerrainSampler(adjustments: { DecorSelectionAdjustment }): TerrainHeightmap.Sampler
		local stampClusters: { any } = {}
		for _, candidate in getAdjustedSelectionCandidates(adjustments) do
			if not isTerrainStampCandidate(candidate) then
				continue
			end
			local count = getAdjustedSelectionCount(candidate, adjustments)
			local placements: { Types.DecorationPlacement } = table.create(count)
			for index = 1, count do
				placements[index] = candidate.placements[index]
			end
			table.insert(stampClusters, {
				id = candidate.id,
				assetFamily = candidate.assetFamily,
				placements = placements,
			})
		end

		local stampManifest: any = {
			worldSeed = worldSeed,
			center = center,
			formations = formations,
			raidDirections = {},
			raidRoutes = routes,
			pois = pois,
			decorationClusters = stampClusters,
		}
		return TerrainHeightmap.new(stampManifest, true)
	end

	local function areAdjustedPhysicalSlopesSafe(adjustments: { DecorSelectionAdjustment }): boolean
		local adjustedCandidates = getAdjustedSelectionCandidates(adjustments)
		local expectedCandidateCount = 0
		for _, candidate in selectedCandidates do
			if getAdjustedSelectionCount(candidate, adjustments) > 0 then
				expectedCandidateCount += 1
			end
		end
		for _, adjustment in adjustments do
			if
				selectedCounts[adjustment.candidate.id] == nil
				and getAdjustedSelectionCount(adjustment.candidate, adjustments) > 0
			then
				expectedCandidateCount += 1
			end
		end
		if #adjustedCandidates ~= expectedCandidateCount then
			return false
		end

		local slopeSampler = makeAdjustedTerrainSampler(adjustments)
		for _, candidate in adjustedCandidates do
			if isTerrainStampCandidate(candidate) then
				continue
			end
			local maximumSlope = MAP.DECOR.FAMILIES[candidate.assetFamily].cluster.maximumSlopeDegrees
			local count = getAdjustedSelectionCount(candidate, adjustments)
			for index = 1, count do
				local placement = candidate.placements[index]
				local height = slopeSampler:GetSurfaceHeight(placement.x, placement.z)
				local slope = slopeSampler:GetSlopeDegrees(placement.x, placement.z)
				if height == nil or not isFinite(height) or not isFinite(slope) or slope > maximumSlope + 0.25 then
					return false
				end
			end
		end
		return true
	end

	local function getSelectedTerrainSampler(): TerrainHeightmap.Sampler
		if selectedTerrainStampCount == 0 then
			return sampler
		end
		local cached = cachedSelectedTerrainSampler
		if cached == nil then
			cached = makeAdjustedTerrainSampler({})
			cachedSelectedTerrainSampler = cached
		end
		return cached
	end

	local function isPhysicalAdditionSlopeSafe(candidate: DecorClusterCandidate, count: number): boolean
		local firstIndex = (selectedCounts[candidate.id] or 0) + 1
		local lastIndex = firstIndex + count - 1
		if lastIndex > #candidate.placements then
			return false
		end
		local maximumSlope = MAP.DECOR.FAMILIES[candidate.assetFamily].cluster.maximumSlopeDegrees
		local slopeSampler = getSelectedTerrainSampler()
		for index = firstIndex, lastIndex do
			local placement = candidate.placements[index]
			local height = slopeSampler:GetSurfaceHeight(placement.x, placement.z)
			local slope = slopeSampler:GetSlopeDegrees(placement.x, placement.z)
			if height == nil or not isFinite(height) or not isFinite(slope) or slope > maximumSlope + 0.25 then
				return false
			end
		end
		return true
	end

	local function arePhysicalOnlyAdjustmentsSlopeSafe(adjustments: { DecorSelectionAdjustment }): boolean
		local candidateById: { [string]: DecorClusterCandidate } = {}
		local countDeltaById: { [string]: number } = {}
		for _, adjustment in adjustments do
			local candidate = adjustment.candidate
			if isTerrainStampCandidate(candidate) then
				return false
			end
			candidateById[candidate.id] = candidate
			countDeltaById[candidate.id] = (countDeltaById[candidate.id] or 0) + adjustment.countDelta
		end

		for candidateId, countDelta in countDeltaById do
			local candidate = candidateById[candidateId]
			local priorCount = selectedCounts[candidateId] or 0
			local adjustedCount = priorCount + countDelta
			if adjustedCount < 0 or adjustedCount > #candidate.placements then
				return false
			end
			-- Removing a physical suffix cannot invalidate retained placements. With
			-- the selected stamp set unchanged, only the newly added suffix needs to
			-- be sampled against the cached selected-terrain surface.
			if countDelta > 0 and not isPhysicalAdditionSlopeSafe(candidate, countDelta) then
				return false
			end
		end
		return true
	end

	local function canAdd(candidate: DecorClusterCandidate, count: number): boolean
		local cost = count * candidate.primitivePartBudget
		local familyDefinition = MAP.DECOR.FAMILIES[candidate.assetFamily]
		local terrainStamp = familyDefinition.terrainStamp
		local withinTerrainStampCap = type(terrainStamp) ~= "table"
			or (familyInstances[candidate.assetFamily] or 0) + count <= terrainStamp.maximumMapStamps
		local withinBudgets = withinTerrainStampCap
			and (familyParts[candidate.assetFamily] or 0) + cost <= candidate.maximumMapParts
			and estimatedParts + cost <= maximumTargetParts
		if not withinBudgets then
			return false
		end
		if isTerrainStampCandidate(candidate) then
			return areAdjustedPhysicalSlopesSafe({ {
				candidate = candidate,
				countDelta = count,
			} })
		end
		return isPhysicalAdditionSlopeSafe(candidate, count)
	end

	local function canAddRequiredCoverageBeyondFamilyTarget(candidate: DecorClusterCandidate, count: number): boolean
		local cost = count * candidate.primitivePartBudget
		if not canFitRequiredCoveragePartBudget(estimatedParts, cost) then
			return false
		end
		local familyDefinition = MAP.DECOR.FAMILIES[candidate.assetFamily]
		local terrainStamp = familyDefinition.terrainStamp
		if
			type(terrainStamp) == "table"
			and (familyInstances[candidate.assetFamily] or 0) + count > terrainStamp.maximumMapStamps
		then
			return false
		end
		if isTerrainStampCandidate(candidate) then
			return areAdjustedPhysicalSlopesSafe({ {
				candidate = candidate,
				countDelta = count,
			} })
		end
		return isPhysicalAdditionSlopeSafe(candidate, count)
	end

	local function selectCandidate(candidate: DecorClusterCandidate, count: number)
		if selectedCounts[candidate.id] == nil then
			table.insert(selectedCandidates, candidate)
		end
		selectedCounts[candidate.id] = (selectedCounts[candidate.id] or 0) + count
		familyInstances[candidate.assetFamily] = (familyInstances[candidate.assetFamily] or 0) + count
		if isTerrainStampCandidate(candidate) then
			selectedTerrainStampCount += count
			cachedSelectedTerrainSampler = nil
		end
		local cost = count * candidate.primitivePartBudget
		familyParts[candidate.assetFamily] = (familyParts[candidate.assetFamily] or 0) + cost
		estimatedParts += cost
	end

	local function unselectCandidate(candidate: DecorClusterCandidate, count: number)
		local priorCount = selectedCounts[candidate.id]
		if priorCount == nil or count <= 0 or count > priorCount then
			error(`[WorldManifestBuilderV3] Decoration selection bookkeeping drifted for {candidate.id}`, 2)
		end
		local remainingCount = priorCount - count
		local familyId = candidate.assetFamily
		local cost = count * candidate.primitivePartBudget
		local remainingFamilyInstances = (familyInstances[familyId] or 0) - count
		local remainingFamilyParts = (familyParts[familyId] or 0) - cost
		local remainingEstimatedParts = estimatedParts - cost
		if remainingFamilyInstances < 0 or remainingFamilyParts < 0 or remainingEstimatedParts < 0 then
			error(`[WorldManifestBuilderV3] Decoration budget bookkeeping became negative for {candidate.id}`, 2)
		end
		familyInstances[familyId] = remainingFamilyInstances
		familyParts[familyId] = remainingFamilyParts
		estimatedParts = remainingEstimatedParts
		if isTerrainStampCandidate(candidate) then
			selectedTerrainStampCount -= count
			cachedSelectedTerrainSampler = nil
		end
		if remainingCount > 0 then
			selectedCounts[candidate.id] = remainingCount
			return
		end
		selectedCounts[candidate.id] = nil
		for index = #selectedCandidates, 1, -1 do
			if selectedCandidates[index].id == candidate.id then
				table.remove(selectedCandidates, index)
				return
			end
		end
		error(`[WorldManifestBuilderV3] Decoration candidate index drifted for {candidate.id}`, 2)
	end

	local function commitCoverageRepair(current: DecorClusterCandidate, replacements: { DecorCoverageReplacement })
		for _, replacement in replacements do
			unselectCandidate(replacement.selection.candidate, replacement.selection.count)
		end
		for _, replacement in replacements do
			selectCandidate(replacement.replacement, replacement.replacement.minimumCount)
		end
		selectCandidate(current, current.minimumCount)
		for _, replacement in replacements do
			replacement.selection.candidate = replacement.replacement
			replacement.selection.count = replacement.replacement.minimumCount
		end
	end

	local function orderedCoverageCandidates(
		candidatesToOrder: { DecorClusterCandidate },
		familyPartAdjustments: { [string]: number }?
	): { DecorClusterCandidate }
		local remaining: { DecorClusterCandidate } = table.clone(candidatesToOrder)
		local ordered: { DecorClusterCandidate } = table.create(#remaining)
		while #remaining > 0 do
			local bestIndex = 1
			local bestCandidate = remaining[1]
			local bestPhysical = bestCandidate.primitivePartBudget > 0
			local bestComplete = bestCandidate.catalogMinimumSatisfied
			local bestProjectedParts = (familyParts[bestCandidate.assetFamily] or 0)
				+ ((familyPartAdjustments and familyPartAdjustments[bestCandidate.assetFamily]) or 0)
				+ bestCandidate.minimumCount * bestCandidate.primitivePartBudget
			local bestUtilization = if bestCandidate.maximumMapParts > 0
				then bestProjectedParts / bestCandidate.maximumMapParts
				else 0
			for index = 2, #remaining do
				local candidate = remaining[index]
				local physical = candidate.primitivePartBudget > 0
				local complete = candidate.catalogMinimumSatisfied
				local projectedParts = (familyParts[candidate.assetFamily] or 0)
					+ ((familyPartAdjustments and familyPartAdjustments[candidate.assetFamily]) or 0)
					+ candidate.minimumCount * candidate.primitivePartBudget
				local utilization = if candidate.maximumMapParts > 0
					then projectedParts / candidate.maximumMapParts
					else 0
				local better = (physical and not bestPhysical)
					or (physical == bestPhysical and complete and not bestComplete)
					or (physical == bestPhysical and complete == bestComplete and utilization < bestUtilization - EPSILON)
					or (
						physical == bestPhysical
						and complete == bestComplete
						and math.abs(utilization - bestUtilization) <= EPSILON
						and candidate.rank < bestCandidate.rank
					)
				if better then
					bestIndex = index
					bestCandidate = candidate
					bestPhysical = physical
					bestComplete = complete
					bestUtilization = utilization
				end
			end
			table.insert(ordered, bestCandidate)
			table.remove(remaining, bestIndex)
		end
		return ordered
	end

	local function canApplyCoverageAdjustments(adjustments: { DecorSelectionAdjustment }): boolean
		local totalPartDelta = 0
		local instanceDeltaByFamily: { [string]: number } = {}
		local partDeltaByFamily: { [string]: number } = {}
		local physicalOnly = true
		for _, adjustment in adjustments do
			local candidate = adjustment.candidate
			local familyId = candidate.assetFamily
			local partDelta = adjustment.countDelta * candidate.primitivePartBudget
			totalPartDelta += partDelta
			instanceDeltaByFamily[familyId] = (instanceDeltaByFamily[familyId] or 0) + adjustment.countDelta
			partDeltaByFamily[familyId] = (partDeltaByFamily[familyId] or 0) + partDelta
			physicalOnly = physicalOnly and not isTerrainStampCandidate(candidate)
		end
		local projectedTotal = estimatedParts + totalPartDelta
		if projectedTotal < 0 or projectedTotal > maximumTargetParts then
			return false
		end

		for familyId, instanceDelta in instanceDeltaByFamily do
			local projectedInstances = (familyInstances[familyId] or 0) + instanceDelta
			local projectedParts = (familyParts[familyId] or 0) + (partDeltaByFamily[familyId] or 0)
			local familyDefinition = MAP.DECOR.FAMILIES[familyId]
			if projectedInstances < 0 or projectedParts < 0 or projectedParts > familyDefinition.maximumMapParts then
				return false
			end
			local terrainStamp = familyDefinition.terrainStamp
			if type(terrainStamp) == "table" and projectedInstances > terrainStamp.maximumMapStamps then
				return false
			end
		end
		return if physicalOnly
			then arePhysicalOnlyAdjustmentsSlopeSafe(adjustments)
			else areAdjustedPhysicalSlopesSafe(adjustments)
	end

	local function makeOneHopCoverageAdjustments(
		current: DecorClusterCandidate,
		displaced: DecorClusterCandidate,
		displacedCount: number,
		replacement: DecorClusterCandidate
	): { DecorSelectionAdjustment }
		local currentCount = current.minimumCount
		local replacementCount = replacement.minimumCount
		return {
			{
				candidate = displaced,
				countDelta = -displacedCount,
			},
			{
				candidate = current,
				countDelta = currentCount,
			},
			{
				candidate = replacement,
				countDelta = replacementCount,
			},
		}
	end

	local function tryOneHopCoverageRepair(plan: DecorFormationPlan): DecorClusterCandidate?
		for _, current in orderedCoverageCandidates(plan.candidates, nil) do
			for selectionIndex = #coverageSelections, 1, -1 do
				local selection = coverageSelections[selectionIndex]
				local displaced = selection.candidate
				if displaced.assetFamily ~= current.assetFamily then
					continue
				end
				local displacedCost = selection.count * displaced.primitivePartBudget
				local adjustments = { [displaced.assetFamily] = -displacedCost }
				for _, replacement in orderedCoverageCandidates(selection.plan.candidates, adjustments) do
					local replacementCost = replacement.minimumCount * replacement.primitivePartBudget
					if
						replacement.id == displaced.id
						or replacement.assetFamily == current.assetFamily
						or (replacement.primitivePartBudget > 0) ~= (displaced.primitivePartBudget > 0)
						or (displaced.catalogMinimumSatisfied and not replacement.catalogMinimumSatisfied)
						or replacementCost > displacedCost
					then
						continue
					end
					if
						not canApplyCoverageAdjustments(
							makeOneHopCoverageAdjustments(current, displaced, selection.count, replacement)
						)
					then
						continue
					end

					-- Coverage is a constrained assignment, not a density fill. When a
					-- family cap strands a later formation, move one earlier formation to
					-- an already-safe alternative without increasing its placement cost.
					commitCoverageRepair(
						current,
						{ {
							selection = selection,
							replacement = replacement,
						} }
					)
					if coverageRepairObserver ~= nil then
						coverageRepairObserver(1, plan.formation.id)
					end
					return current
				end
			end
		end
		return nil
	end

	local function addFamilyPartAdjustment(
		adjustments: { [string]: number },
		candidate: DecorClusterCandidate,
		countDelta: number
	)
		adjustments[candidate.assetFamily] = (adjustments[candidate.assetFamily] or 0)
			+ countDelta * candidate.primitivePartBudget
	end

	local function makeTwoHopCoverageAdjustments(
		current: DecorClusterCandidate,
		firstDisplaced: DecorClusterCandidate,
		firstDisplacedCount: number,
		firstReplacement: DecorClusterCandidate,
		secondDisplaced: DecorClusterCandidate,
		secondDisplacedCount: number,
		secondReplacement: DecorClusterCandidate
	): { DecorSelectionAdjustment }
		return {
			{
				candidate = firstDisplaced,
				countDelta = -firstDisplacedCount,
			},
			{
				candidate = firstReplacement,
				countDelta = firstReplacement.minimumCount,
			},
			{
				candidate = secondDisplaced,
				countDelta = -secondDisplacedCount,
			},
			{
				candidate = secondReplacement,
				countDelta = secondReplacement.minimumCount,
			},
			{
				candidate = current,
				countDelta = current.minimumCount,
			},
		}
	end

	local function tryTwoHopCoverageRepair(plan: DecorFormationPlan): DecorClusterCandidate?
		for _, current in orderedCoverageCandidates(plan.candidates, nil) do
			for firstSelectionIndex = #coverageSelections, 1, -1 do
				local firstSelection = coverageSelections[firstSelectionIndex]
				local firstDisplaced = firstSelection.candidate
				if firstDisplaced.assetFamily ~= current.assetFamily then
					continue
				end

				local firstOrderingAdjustments: { [string]: number } = {}
				addFamilyPartAdjustment(firstOrderingAdjustments, firstDisplaced, -firstSelection.count)
				addFamilyPartAdjustment(firstOrderingAdjustments, current, current.minimumCount)
				for _, firstReplacement in
					orderedCoverageCandidates(firstSelection.plan.candidates, firstOrderingAdjustments)
				do
					if
						firstReplacement.id == firstDisplaced.id
						or firstReplacement.assetFamily == current.assetFamily
						or (firstReplacement.primitivePartBudget > 0) ~= (firstDisplaced.primitivePartBudget > 0)
						or (firstDisplaced.catalogMinimumSatisfied and not firstReplacement.catalogMinimumSatisfied)
					then
						continue
					end

					for secondSelectionIndex = #coverageSelections, 1, -1 do
						if secondSelectionIndex == firstSelectionIndex then
							continue
						end
						local secondSelection = coverageSelections[secondSelectionIndex]
						local secondDisplaced = secondSelection.candidate
						if
							secondDisplaced.assetFamily ~= firstReplacement.assetFamily
							or secondDisplaced.id == firstReplacement.id
						then
							continue
						end

						local secondOrderingAdjustments = table.clone(firstOrderingAdjustments)
						addFamilyPartAdjustment(
							secondOrderingAdjustments,
							firstReplacement,
							firstReplacement.minimumCount
						)
						addFamilyPartAdjustment(secondOrderingAdjustments, secondDisplaced, -secondSelection.count)
						for _, secondReplacement in
							orderedCoverageCandidates(secondSelection.plan.candidates, secondOrderingAdjustments)
						do
							if
								secondReplacement.id == secondDisplaced.id
								or secondReplacement.assetFamily == current.assetFamily
								or secondReplacement.assetFamily == firstReplacement.assetFamily
								or (secondReplacement.primitivePartBudget > 0) ~= (secondDisplaced.primitivePartBudget > 0)
								or (
									secondDisplaced.catalogMinimumSatisfied
									and not secondReplacement.catalogMinimumSatisfied
								)
							then
								continue
							end

							local coverageAdjustments = makeTwoHopCoverageAdjustments(
								current,
								firstDisplaced,
								firstSelection.count,
								firstReplacement,
								secondDisplaced,
								secondSelection.count,
								secondReplacement
							)
							if not canApplyCoverageAdjustments(coverageAdjustments) then
								continue
							end

							-- The complete transaction passes total, family, stamp, and composed-slope
							-- checks before any shared selection bookkeeping is mutated.
							commitCoverageRepair(current, {
								{
									selection = firstSelection,
									replacement = firstReplacement,
								},
								{
									selection = secondSelection,
									replacement = secondReplacement,
								},
							})
							if coverageRepairObserver ~= nil then
								coverageRepairObserver(2, plan.formation.id)
							end
							return current
						end
					end
				end
			end
		end
		return nil
	end

	if starterReservation ~= nil then
		assert(
			canAdd(starterReservation, starterReservation.minimumCount),
			"Starter core exceeds decoration safety or budget"
		)
		selectCandidate(starterReservation, starterReservation.minimumCount)
	end
	for _, plan in formationPlans do
		local best: DecorClusterCandidate? = nil
		local bestPhysical = false
		local bestComplete = false
		local bestUtilization = math.huge
		for _, candidate in plan.candidates do
			if not canAdd(candidate, candidate.minimumCount) then
				continue
			end
			local physical = candidate.primitivePartBudget > 0
			local complete = candidate.catalogMinimumSatisfied
			local projectedParts = (familyParts[candidate.assetFamily] or 0)
				+ candidate.minimumCount * candidate.primitivePartBudget
			local utilization = if candidate.maximumMapParts > 0 then projectedParts / candidate.maximumMapParts else 0
			local better = best == nil
				or (physical and not bestPhysical)
				or (physical == bestPhysical and complete and not bestComplete)
				or (physical == bestPhysical and complete == bestComplete and utilization < bestUtilization - EPSILON)
				or (
					physical == bestPhysical
					and complete == bestComplete
					and math.abs(utilization - bestUtilization) <= EPSILON
					and candidate.rank < (best :: DecorClusterCandidate).rank
				)
			if better then
				best = candidate
				bestPhysical = physical
				bestComplete = complete
				bestUtilization = utilization
			end
		end
		if best == nil then
			local repaired = tryOneHopCoverageRepair(plan)
			if repaired == nil then
				repaired = tryTwoHopCoverageRepair(plan)
			end
			if repaired == nil then
				local overflowCandidate: DecorClusterCandidate? = nil
				local overflowPhysical = false
				local overflowComplete = false
				local overflowIncrementalParts = math.huge
				local overflowCost = math.huge
				for _, candidate in plan.candidates do
					if not canAddRequiredCoverageBeyondFamilyTarget(candidate, candidate.minimumCount) then
						continue
					end
					local physical = candidate.primitivePartBudget > 0
					local complete = candidate.catalogMinimumSatisfied
					local cost = candidate.minimumCount * candidate.primitivePartBudget
					local currentFamilyParts = familyParts[candidate.assetFamily] or 0
					local currentOverage = math.max(0, currentFamilyParts - candidate.maximumMapParts)
					local projectedOverage = math.max(0, currentFamilyParts + cost - candidate.maximumMapParts)
					local incrementalOverage = projectedOverage - currentOverage
					local better = overflowCandidate == nil
						or (physical and not overflowPhysical)
						or (physical == overflowPhysical and complete and not overflowComplete)
						or (physical == overflowPhysical and complete == overflowComplete and incrementalOverage < overflowIncrementalParts)
						or (physical == overflowPhysical and complete == overflowComplete and incrementalOverage == overflowIncrementalParts and cost < overflowCost)
						or (
							physical == overflowPhysical
							and complete == overflowComplete
							and incrementalOverage == overflowIncrementalParts
							and cost == overflowCost
							and candidate.rank < (overflowCandidate :: DecorClusterCandidate).rank
						)
					if better then
						overflowCandidate = candidate
						overflowPhysical = physical
						overflowComplete = complete
						overflowIncrementalParts = incrementalOverage
						overflowCost = cost
					end
				end
				if overflowCandidate ~= nil then
					local resolvedOverflow = overflowCandidate :: DecorClusterCandidate
					selectCandidate(resolvedOverflow, resolvedOverflow.minimumCount)
					table.insert(coverageSelections, {
						plan = plan,
						candidate = resolvedOverflow,
						count = resolvedOverflow.minimumCount,
					})
					continue
				end
				plan.formation.surfaceDecorOmission = {
					reason = "SelectionConstraints",
				}
				continue
			end
			table.insert(coverageSelections, {
				plan = plan,
				candidate = repaired,
				count = repaired.minimumCount,
			})
			continue
		end
		local resolved = best :: DecorClusterCandidate
		selectCandidate(resolved, resolved.minimumCount)
		table.insert(coverageSelections, {
			plan = plan,
			candidate = resolved,
			count = resolved.minimumCount,
		})
	end

	table.sort(terrainStampCandidates, function(first, second)
		return if first.rank == second.rank then first.id < second.id else first.rank < second.rank
	end)
	local terrainStampCountByFamily: { [string]: number } = {}
	for _, candidate in terrainStampCandidates do
		terrainStampCountByFamily[candidate.assetFamily] = (terrainStampCountByFamily[candidate.assetFamily] or 0)
			+ (selectedCounts[candidate.id] or 0)
	end
	for _, candidate in terrainStampCandidates do
		if selectedCounts[candidate.id] ~= nil then
			continue
		end
		if not isPostCoverageFormationEligible(candidate.formation) then
			continue
		end
		local terrainStamp = MAP.DECOR.FAMILIES[candidate.assetFamily].terrainStamp
		local currentCount = terrainStampCountByFamily[candidate.assetFamily] or 0
		local remaining = terrainStamp.maximumMapStamps - currentCount
		if remaining <= 0 then
			continue
		end
		local count = math.min(candidate.minimumCount, remaining)
		if not canAdd(candidate, count) then
			continue
		end
		selectCandidate(candidate, count)
		terrainStampCountByFamily[candidate.assetFamily] = currentCount + count
	end
	for _, family in MAP.DECOR.FAMILY_ORDER do
		local familyDefinition = MAP.DECOR.FAMILIES[family]
		local terrainStamp = familyDefinition.terrainStamp
		if type(terrainStamp) ~= "table" then
			continue
		end
		local targetCount = math.min(terrainStamp.maximumMapStamps, familyDefinition.cluster.minimumCount * MAX_LEVEL)
		local occupiedPlacements: { Types.DecorationPlacement } = {}
		for _, candidate in selectedCandidates do
			if candidate.assetFamily == family then
				local selectedCount = selectedCounts[candidate.id] or 0
				for index = 1, selectedCount do
					table.insert(occupiedPlacements, candidate.placements[index])
				end
			end
		end
		for fallbackIndex = 1, terrainStamp.maximumMapStamps do
			local currentCount = terrainStampCountByFamily[family] or 0
			if currentCount >= targetCount then
				break
			end
			local revealLevel = 1 + ((fallbackIndex - 1) % MAX_LEVEL)
			local candidate = buildTerrainStampFallbackCandidate(
				worldSeed,
				family,
				revealLevel,
				fallbackIndex,
				center,
				sectors,
				routes,
				pois,
				resources,
				sampler,
				occupiedPlacements
			)
			if candidate == nil or not canAdd(candidate, candidate.minimumCount) then
				continue
			end
			selectCandidate(candidate, candidate.minimumCount)
			terrainStampCountByFamily[family] = currentCount + candidate.minimumCount
			for index = 1, candidate.minimumCount do
				table.insert(occupiedPlacements, candidate.placements[index])
			end
		end
	end

	while estimatedParts < MAP.DECOR.BUDGETS.TARGET_MINIMUM_PARTS do
		local bestAction: DecorFillAction? = nil
		for _, candidate in candidates do
			if not isPostCoverageFormationEligible(candidate.formation) then
				continue
			end
			local selectedCount = selectedCounts[candidate.id]
			local isNew = selectedCount == nil
			local count = if isNew then candidate.minimumCount else 1
			if not isNew and (selectedCount :: number) >= #candidate.placements then
				continue
			end
			local cost = count * candidate.primitivePartBudget
			if cost <= 0 or not canAdd(candidate, count) then
				continue
			end
			local projectedFamilyParts = (familyParts[candidate.assetFamily] or 0) + cost
			local utilization = projectedFamilyParts / candidate.maximumMapParts
			local rank = SeedUtil.DeriveSeed(worldSeed, `WorldDecor:Fill:{candidate.id}:{(selectedCount or 0) + count}`)
			local action: DecorFillAction = {
				candidate = candidate,
				count = count,
				cost = cost,
				newCluster = isNew,
				projectedUtilization = utilization,
				rank = rank,
			}
			local better = bestAction == nil
				or utilization < (bestAction :: DecorFillAction).projectedUtilization - EPSILON
				or (math.abs(utilization - (bestAction :: DecorFillAction).projectedUtilization) <= EPSILON and isNew and not (
					bestAction :: DecorFillAction
				).newCluster)
				or (
					math.abs(utilization - (bestAction :: DecorFillAction).projectedUtilization) <= EPSILON
					and isNew == (bestAction :: DecorFillAction).newCluster
					and rank < (bestAction :: DecorFillAction).rank
				)
			if better then
				bestAction = action
			end
		end
		if not shouldContinueDecorationDensityFill(estimatedParts, bestAction ~= nil) then
			break
		end
		local action = bestAction :: DecorFillAction
		selectCandidate(action.candidate, action.count)
	end

	if not areAdjustedPhysicalSlopesSafe({}) then
		error("[WorldManifestBuilderV3] Decoration selection changed a physical placement beyond its slope limit", 2)
	end

	-- Promote exactly one already-selected major crater/ridge composition. The
	-- placement planner remains untouched; the landmark root is separately
	-- revalidated against Formation_Tall's conservative 38-stud envelope.
	local tallCategoryId = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_CATEGORY
	local tallCategory = MAP.DECOR.ROCK_ASSETS.CATEGORIES[tallCategoryId]
	local sightlineWitness: SightlineWitness? = nil
	for _, candidate in selectedCandidates do
		local selectedCount = selectedCounts[candidate.id] or 0
		local formation = candidate.formation
		if
			formation == nil
			or not canHostSightline(formation)
			or selectedCount < 3
			or candidate.primitivePartBudget <= 0
		then
			continue
		end
		for placementIndex = 1, selectedCount do
			local placement = candidate.placements[placementIndex]
			local point = Vector2.new(placement.x, placement.z)
			if
				not isDecorPointGeometrySafeForInfluence(
					point,
					candidate.revealLevel,
					tallCategory.maximumPlacementFootprintRadiusStuds,
					false,
					center,
					routes,
					pois,
					resources
				)
			then
				continue
			end
			local shoulderPlacementIndex: number? = nil
			local coreFootPlacementIndex: number? = nil
			for shoulderIndex = 1, selectedCount do
				if shoulderIndex == placementIndex then
					continue
				end
				local shoulder = candidate.placements[shoulderIndex]
				local shoulderPoint = Vector2.new(shoulder.x, shoulder.z)
				if
					isDecorPointGeometrySafeForInfluence(
						shoulderPoint,
						candidate.revealLevel,
						MAP.DECOR.ROCK_ASSETS.CATEGORIES.Formation_Medium.maximumPlacementFootprintRadiusStuds,
						false,
						center,
						routes,
						pois,
						resources
					)
					and areRequiredCorePointsSeparated(point, tallCategoryId, shoulderPoint, "Formation_Medium")
				then
					for footIndex = 1, selectedCount do
						if footIndex == placementIndex or footIndex == shoulderIndex then
							continue
						end
						local footRecipeEntry = getAssemblyRecipeEntry(getDefaultRockAssemblyType(formation), footIndex)
						if
							footRecipeEntry.category ~= "Formation_Low"
							and footRecipeEntry.category ~= "Loose_Medium"
						then
							continue
						end
						local foot = candidate.placements[footIndex]
						local footPoint = Vector2.new(foot.x, foot.z)
						if
							areRequiredCorePointsSeparated(point, tallCategoryId, footPoint, footRecipeEntry.category)
							and areRequiredCorePointsSeparated(
								shoulderPoint,
								"Formation_Medium",
								footPoint,
								footRecipeEntry.category
							)
						then
							shoulderPlacementIndex = shoulderIndex
							coreFootPlacementIndex = footIndex
							break
						end
					end
					if coreFootPlacementIndex ~= nil then
						break
					end
				end
			end
			if shoulderPlacementIndex == nil or coreFootPlacementIndex == nil then
				continue
			end
			local height = sampler:GetSurfaceHeight(point.X, point.Y)
			if height == nil then
				continue
			end
			local rank = SeedUtil.DeriveSeed(worldSeed, `RockAssembly:Sightline:{candidate.id}:{placementIndex}`)
			local current = sightlineWitness
			if
				current == nil
				or height > current.height + EPSILON
				or (math.abs(height - current.height) <= EPSILON and rank < current.rank)
			then
				sightlineWitness = {
					candidate = candidate,
					placementIndex = placementIndex,
					shoulderPlacementIndex = shoulderPlacementIndex,
					coreFootPlacementIndex = coreFootPlacementIndex,
					height = height,
					rank = rank,
				}
			end
		end
	end
	for _, formation in formations do
		formation.decorationSockets = {}
	end
	table.sort(selectedCandidates, function(first, second)
		return first.id < second.id
	end)
	local clusters: { DecorationCluster } = {}
	for _, candidate in selectedCandidates do
		local selectedCount = selectedCounts[candidate.id] or 0
		if selectedCount <= 0 then
			continue
		end
		local placements: { Types.DecorationPlacement } = table.create(selectedCount)
		local formation = candidate.formation
		local importedRock = MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[candidate.assetFamily] ~= nil
		local isSightline = sightlineWitness ~= nil and candidate == sightlineWitness.candidate
		local defaultAssemblyType = if formation == nil then nil else getDefaultRockAssemblyType(formation)
		for index = 1, selectedCount do
			local source = candidate.placements[index]
			local placement = {
				placementMode = source.placementMode,
				x = source.x,
				y = source.y,
				z = source.z,
				normal = source.normal,
				yawRadians = source.yawRadians,
				scale = source.scale,
				variantIndex = source.variantIndex,
				rockCategory = nil,
				assemblyType = nil,
				assemblyRole = nil,
			}
			if importedRock then
				if formation == nil or defaultAssemblyType == nil then
					error(
						`[WorldManifestBuilderV3] Natural rock cluster {candidate.id} has no formation assembly host`,
						2
					)
				end
				if isSightline then
					placement.assemblyType = "SightlineFormation"
					if index == (sightlineWitness :: SightlineWitness).placementIndex then
						placement.rockCategory = tallCategoryId
						placement.assemblyRole = "Landmark"
					elseif index == (sightlineWitness :: SightlineWitness).shoulderPlacementIndex then
						placement.rockCategory = "Formation_Medium"
						placement.assemblyRole = "SightlineShoulder"
					else
						local recipeEntry = getAssemblyRecipeEntry(defaultAssemblyType :: Types.RockAssemblyType, index)
						placement.rockCategory = recipeEntry.category
						placement.assemblyRole = if index
								== (sightlineWitness :: SightlineWitness).coreFootPlacementIndex
							then "SightlineCoreFoot"
							else "SightlineFoot"
					end
				else
					local assemblyType = defaultAssemblyType :: Types.RockAssemblyType
					local recipeEntry = getAssemblyRecipeEntry(assemblyType, index)
					placement.rockCategory = recipeEntry.category
					placement.assemblyType = assemblyType
					placement.assemblyRole = recipeEntry.role
					if assemblyType == "CraterEjecta" then
						local outward = Vector2.new(placement.x - formation.x, placement.z - formation.z)
						if outward.Magnitude > EPSILON then
							local yawRandom = SeedUtil.NewRandom(worldSeed, `RockAssemblyYaw:{candidate.id}:{index}`)
							local jitterDegrees = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.CRATER_OUTWARD_YAW_JITTER_DEGREES
							placement.yawRadians = normalizeAngle(
								math.atan2(-outward.X, -outward.Y)
									+ math.rad(yawRandom:NextNumber(-jitterDegrees, jitterDegrees))
							)
						end
					end
				end
			end
			placements[index] = placement
			if formation ~= nil then
				table.insert(formation.decorationSockets, {
					id = `{formation.id}:Decor:{candidate.assetFamily}:{string.format("%02d", index)}`,
					formationId = formation.id,
					family = candidate.assetFamily,
					revealLevel = candidate.revealLevel,
					sectorId = candidate.sectorId,
					x = placement.x,
					z = placement.z,
					yawRadians = placement.yawRadians,
					scale = placement.scale,
				})
			end
		end
		local formation = candidate.formation
		table.insert(clusters, {
			id = candidate.id,
			assetFamily = candidate.assetFamily,
			formationId = if formation == nil then nil else formation.id,
			revealLevel = candidate.revealLevel,
			sectorId = candidate.sectorId,
			collisionClass = candidate.collisionClass,
			placements = placements,
		})
	end
	return clusters
end

local function buildCaves(
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	sampler: TerrainHeightmap.Sampler
): { CaveManifestEntry }
	local plans = {
		{
			id = "Cave_DrillExcavation",
			kind = "ExcavationChamber",
			formationId = "FractureRilleLandmark",
			poiId = "AbandonedDrillSite",
		},
		{
			id = "Cave_CrimsonChamber",
			kind = "AlteredImpactChamber",
			formationId = "CrimsonAnomaly",
			poiId = "CrimsonImpactAnomaly",
		},
	}
	local byId: { [string]: FormationEntry } = {}
	for _, formation in formations do
		byId[formation.id] = formation
	end
	local caves: { CaveManifestEntry } = {}
	for _, plan in plans do
		local formation = byId[plan.formationId]
		if formation == nil then
			error(`[WorldManifestBuilderV3] Missing cave host formation {plan.formationId}`, 2)
		end
		local isCrimson = plan.kind == "AlteredImpactChamber"
		local hostPOI: POIManifestEntry? = nil
		for _, poi in pois do
			if poi.poiId == plan.poiId and poi.caveId == plan.id then
				hostPOI = poi
				break
			end
		end
		if hostPOI == nil then
			error(`[WorldManifestBuilderV3] Cave {plan.id} has no host POI {plan.poiId}`, 2)
		end
		local resolvedHost = hostPOI :: POIManifestEntry
		local hostAsset: POIAssetMetadata? = nil
		local hostAssets: { POIAssetMetadata } = assetsByPOIId[resolvedHost.poiId] or {}
		for _, asset in hostAssets do
			if asset.assetName == resolvedHost.assetName then
				hostAsset = asset
				break
			end
		end
		if hostAsset == nil then
			error(`[WorldManifestBuilderV3] Cave {plan.id} cannot resolve its host POI asset`, 2)
		end
		local projection = projectCaveContent(
			resolvedHost.poiId,
			resolvedHost.caveId,
			Vector2.new(resolvedHost.x, resolvedHost.z),
			resolvedHost.yawRadians,
			formation,
			hostAsset :: POIAssetMetadata
		)
		if projection == nil or projection.caveId ~= plan.id or projection.kind ~= plan.kind then
			error(`[WorldManifestBuilderV3] Cave {plan.id} has invalid projected content provenance`, 2)
		end
		local resolvedProjection = projection :: CaveContentProjection
		if not caveProjectionIsWithinRequiredDomain(resolvedProjection, center, formation.revealLevel) then
			error(`[WorldManifestBuilderV3] Cave {plan.id} projected content leaves its required domain`, 2)
		end
		local hostSurfaceY = sampler:GetSurfaceHeight(resolvedHost.x, resolvedHost.z)
		if hostSurfaceY == nil then
			error(`[WorldManifestBuilderV3] Cave host {resolvedHost.instanceId} has no terrain`, 2)
		end
		local resolvedEntrance = resolvedProjection.entranceXZ
		local resolvedSurfaceY = sampler:GetSurfaceHeight(resolvedEntrance.X, resolvedEntrance.Y)
		if resolvedSurfaceY == nil then
			error(`[WorldManifestBuilderV3] Cave {plan.id} authored entrance has no terrain`, 2)
		end
		local resolvedDirection = resolvedProjection.directionXZ
		local tunnelYaw = resolvedProjection.tunnelYawRadians
		local chamberCenter = resolvedProjection.chamberCenterXZ
		local entranceWidth = resolvedProjection.entranceWidthStuds
		local chamberSize = resolvedProjection.chamberSize
		local minimumAllowedFloorY = MAP.CENTRAL_CAMP.AUTHORED_GROUND_Y
			+ MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
		local floorY: number
		if isCrimson then
			floorY = math.max(
				resolvedSurfaceY - MAP.SUBSURFACE.CRIMSON_FLOOR_DEPTH_STUDS,
				minimumAllowedFloorY + MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS
			)
		else
			local minimumChamberSurface = math.huge
			for _, offset in
				{
					Vector2.zero,
					Vector2.new(chamberSize.X * 0.28, 0),
					Vector2.new(-chamberSize.X * 0.28, 0),
					Vector2.new(0, chamberSize.Z * 0.28),
					Vector2.new(0, -chamberSize.Z * 0.28),
				}
			do
				local sampled = sampler:GetSurfaceHeight(chamberCenter.X + offset.X, chamberCenter.Y + offset.Y)
				if sampled == nil then
					error(`[WorldManifestBuilderV3] Cave {plan.id} chamber leaves generated terrain`, 2)
				end
				minimumChamberSurface = math.min(minimumChamberSurface, sampled)
			end
			floorY = minimumChamberSurface
				- MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS
				- chamberSize.Y
				- MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS
		end
		if floorY < minimumAllowedFloorY then
			error(
				`[WorldManifestBuilderV3] Cave {plan.id} floor {round(floorY)} violates Baseplate clearance {round(
					minimumAllowedFloorY
				)}`,
				2
			)
		end
		local operations: { Types.CaveCarveOperation } = {
			{
				kind = "TunnelSegment",
				x = resolvedEntrance.X + resolvedDirection.X * 5,
				y = resolvedSurfaceY - 4,
				z = resolvedEntrance.Y + resolvedDirection.Y * 5,
				yawRadians = tunnelYaw,
				size = Vector3.new(entranceWidth, 12, 14),
			},
			{
				kind = "TunnelSegment",
				x = resolvedEntrance.X + resolvedDirection.X * 18,
				y = resolvedSurfaceY
					- MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS
					- MAP.SUBSURFACE.ROOF_SAFETY_MARGIN_STUDS
					- MAP.SUBSURFACE.INNER_TUNNEL_HEIGHT_STUDS * 0.5,
				z = resolvedEntrance.Y + resolvedDirection.Y * 18,
				yawRadians = tunnelYaw,
				size = Vector3.new(entranceWidth, MAP.SUBSURFACE.INNER_TUNNEL_HEIGHT_STUDS, 18),
			},
			{
				kind = "Chamber",
				x = chamberCenter.X,
				y = floorY + chamberSize.Y * 0.5,
				z = chamberCenter.Y,
				yawRadians = resolvedProjection.chamberYawRadians,
				size = chamberSize,
			},
		}
		local content = MAP.SUBSURFACE.CONTENT
		local resourceSockets: { CaveResourceSocket } = {}
		for _, projectedSocket in resolvedProjection.resourceSockets do
			local normalXZ = projectedSocket.normalXZ
			local normal = if normalXZ == nil then Vector3.yAxis else Vector3.new(normalXZ.X, 0, normalXZ.Y)
			local socketY = if isCrimson then floorY else floorY + content.WALL_SOCKET_HEIGHT_STUDS
			table.insert(resourceSockets, {
				id = `{plan.id}:{projectedSocket.idSuffix}`,
				resourceType = projectedSocket.resourceType,
				habitat = projectedSocket.habitat,
				position = Vector3.new(projectedSocket.positionXZ.X, socketY, projectedSocket.positionXZ.Y),
				normal = normal,
				yawRadians = projectedSocket.yawRadians,
				standingPosition = Vector3.new(projectedSocket.standingXZ.X, floorY, projectedSocket.standingXZ.Y),
				standingRadiusStuds = MAP.RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
			})
		end
		local socketIds: { string } = table.create(#resourceSockets)
		for index, socket in resourceSockets do
			socketIds[index] = socket.id
		end
		table.insert(caves, {
			id = plan.id,
			kind = plan.kind,
			formationId = formation.id,
			revealLevel = formation.revealLevel,
			sectorId = formation.sectorId,
			entranceX = resolvedEntrance.X,
			entranceZ = resolvedEntrance.Y,
			entranceYawRadians = tunnelYaw,
			floorY = floorY,
			operations = operations,
			resourceSockets = resourceSockets,
			resourceSocketIds = socketIds,
			navigationValidated = true,
		})
	end
	return caves
end

local function findCave(caves: { CaveManifestEntry }, caveId: string): CaveManifestEntry
	for _, cave in caves do
		if cave.id == caveId then
			return cave
		end
	end
	error(`[WorldManifestBuilderV3] Missing chamber {caveId}`, 3)
end

local function findCaveSocket(cave: CaveManifestEntry, resourceType: string): CaveResourceSocket
	for _, socket in cave.resourceSockets do
		if socket.resourceType == resourceType then
			return socket
		end
	end
	error(`[WorldManifestBuilderV3] Chamber {cave.id} has no {resourceType} socket`, 3)
end

local function placeResourceInChamber(
	source: ResourceEntry,
	cave: CaveManifestEntry,
	socket: CaveResourceSocket
): ResourceEntry
	return {
		id = source.id,
		resourceType = source.resourceType,
		depositClass = source.depositClass,
		placementMode = "Chamber",
		sourceSocketId = socket.id,
		caveId = cave.id,
		x = socket.position.X,
		y = socket.position.Y,
		z = socket.position.Z,
		normal = socket.normal,
		yawRadians = socket.yawRadians,
		formationId = cave.formationId,
		habitat = socket.habitat,
		revealLevel = cave.revealLevel,
		sectorId = cave.sectorId,
		guaranteed = source.guaranteed,
		yieldUnits = source.yieldUnits,
		yieldMultiplier = source.yieldMultiplier,
		slopeDegrees = 0,
		standingRadiusStuds = socket.standingRadiusStuds,
	}
end

local function buildChamberResources(
	worldSeed: number,
	surfaceResources: { ResourceEntry },
	caves: { CaveManifestEntry }
): { ResourceEntry }
	local drill = findCave(caves, "Cave_DrillExcavation")
	local crimson = findCave(caves, "Cave_CrimsonChamber")
	local crimsonSocket = findCaveSocket(crimson, "Crimsonite")
	local resources: { ResourceEntry } = table.create(#surfaceResources + #drill.resourceSockets)
	local movedCrimsonPrimary = false
	for _, resource in surfaceResources do
		if
			resource.guaranteed
			and resource.resourceType == "Crimsonite"
			and resource.formationId == crimson.formationId
			and resource.habitat == CRIMSONITE.PRIMARY_HABITAT
		then
			if movedCrimsonPrimary then
				error(
					"[WorldManifestBuilderV3] Multiple guaranteed Crimson anomaly primaries cannot share one focal socket",
					2
				)
			end
			table.insert(resources, placeResourceInChamber(resource, crimson, crimsonSocket))
			movedCrimsonPrimary = true
		else
			table.insert(resources, resource)
		end
	end
	if not movedCrimsonPrimary then
		error("[WorldManifestBuilderV3] Guaranteed Crimson anomaly primary was not allocated", 2)
	end

	for _, socket in drill.resourceSockets do
		local digest = SeedUtil.MakeDigest({
			tostring(SeedUtil.NormalizeSeed(worldSeed)),
			"ChamberResource",
			drill.id,
			socket.id,
			socket.resourceType,
		})
		local entry: ResourceEntry = {
			id = `Resource-C-{digest}`,
			resourceType = socket.resourceType,
			depositClass = "Standard",
			placementMode = "Chamber",
			sourceSocketId = socket.id,
			caveId = drill.id,
			x = socket.position.X,
			y = socket.position.Y,
			z = socket.position.Z,
			normal = socket.normal,
			yawRadians = socket.yawRadians,
			formationId = drill.formationId,
			habitat = socket.habitat,
			revealLevel = drill.revealLevel,
			sectorId = drill.sectorId,
			guaranteed = false,
			yieldUnits = 2,
			yieldMultiplier = 2,
			slopeDegrees = 0,
			standingRadiusStuds = socket.standingRadiusStuds,
		}
		table.insert(resources, entry)
	end
	return resources
end

local function findChamberOperation(cave: CaveManifestEntry): Types.CaveCarveOperation
	for _, operation in cave.operations do
		if operation.kind == "Chamber" then
			return operation
		end
	end
	error(`[WorldManifestBuilderV3] Cave {cave.id} has no chamber operation`, 3)
end

local function buildChamberDecorationCluster(center: Vector2, caves: { CaveManifestEntry }): DecorationCluster
	local cave = findCave(caves, "Cave_DrillExcavation")
	local chamber = findChamberOperation(cave)
	local placements: { Types.DecorationPlacement } = {}
	local projectedPlacements = projectIndustrialDebrisLayout(Vector2.new(chamber.x, chamber.z), chamber.yawRadians)
	for _, projected in projectedPlacements do
		if not WorldGeometry.IsRequiredContentPointWithinDomain(projected.positionXZ, center, cave.revealLevel) then
			error(`[WorldManifestBuilderV3] Cave {cave.id} industrial decoration leaves its required domain`, 2)
		end
		table.insert(placements, {
			placementMode = "Chamber",
			x = projected.positionXZ.X,
			y = chamber.y - chamber.size.Y * 0.5,
			z = projected.positionXZ.Y,
			normal = Vector3.yAxis,
			yawRadians = projected.yawRadians,
			scale = 1,
			variantIndex = projected.variantIndex,
		})
	end
	return {
		id = `{cave.id}:Cluster:IndustrialDebris`,
		assetFamily = "IndustrialDebris",
		formationId = cave.formationId,
		caveId = cave.id,
		revealLevel = cave.revealLevel,
		sectorId = cave.sectorId,
		collisionClass = MAP.DECOR.FAMILIES.IndustrialDebris.collisionClass,
		placements = placements,
	}
end

local function findPOI(pois: { POIManifestEntry }, poiId: string): POIManifestEntry?
	for _, poi in pois do
		if poi.poiId == poiId then
			return poi
		end
	end
	return nil
end

local function findAsset(assetsByPOIId: { [string]: { POIAssetMetadata } }, poi: POIManifestEntry): POIAssetMetadata?
	local assets: { POIAssetMetadata } = assetsByPOIId[poi.poiId] or {}
	for _, asset in assets do
		if asset.assetName == poi.assetName then
			return asset
		end
	end
	return nil
end

local function buildLegacyOreRegions(
	worldSeed: number,
	center: Vector2,
	pois: { POIManifestEntry },
	assetsByPOIId: { [string]: { POIAssetMetadata } }
): { OreRegionManifestEntry }
	local result: { OreRegionManifestEntry } = {}
	for index, rawDefinition in MAP.ORE_REGIONS do
		local definition: any = rawDefinition
		local random = SeedUtil.NewRandom(worldSeed, `LegacyOreRegion:{definition.id}`)
		local band = WorldGeometry.GetRevealBand(definition.requiredLevel)
		local point: Vector2? = nil
		local yawRadians = random:NextNumber(0, TAU)
		local preferredPOI = if type(definition.preferredPOIId) == "string"
			then findPOI(pois, definition.preferredPOIId)
			else nil
		if preferredPOI ~= nil then
			local asset = findAsset(assetsByPOIId, preferredPOI)
			local socketName = definition.preferredSocketName
			local localSocket = if asset ~= nil and type(socketName) == "string"
				then asset.socketLocalCFramesByFolder.OreRegions[socketName]
				else nil
			if localSocket ~= nil then
				local worldSocket = CFrame.new(preferredPOI.x, 0, preferredPOI.z)
					* CFrame.Angles(0, preferredPOI.yawRadians, 0)
					* localSocket
				point = Vector2.new(worldSocket.Position.X, worldSocket.Position.Z)
				local _, socketYaw, _ = worldSocket:ToOrientation()
				yawRadians = socketYaw
			end
		end
		if point == nil then
			local radius = if definition.requiredLevel == 1
				then math.max(96, TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + 34)
				else random:NextNumber(band.innerRadius + 24, band.outerRadius - 24)
			local angle = normalizeAngle((index - 1) / #MAP.ORE_REGIONS * TAU + random:NextNumber(-0.18, 0.18))
			point = center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
		end
		table.insert(result, {
			id = definition.id,
			regionType = definition.regionType,
			requiredLevel = definition.requiredLevel,
			x = (point :: Vector2).X,
			z = (point :: Vector2).Y,
			yawRadians = yawRadians,
			size = definition.size,
			preferredPOIInstanceId = if preferredPOI ~= nil then preferredPOI.instanceId else nil,
			preferredSocketName = if preferredPOI ~= nil then definition.preferredSocketName else nil,
		})
	end
	return result
end

local function buildTerrainCompatibilityProjection(formations: { FormationEntry }): { TerrainFeature }
	local result: { TerrainFeature } = {}
	for _, formation in formations do
		local kind: Types.TerrainFeatureKind
		local profile = string.lower(formation.profileVariant)
		if string.find(profile, "crater", 1, true) then
			kind = "ShallowCrater"
		elseif string.find(profile, "ridge", 1, true) or string.find(profile, "escarpment", 1, true) then
			kind = "LowRidge"
		elseif string.find(profile, "rille", 1, true) or string.find(profile, "trench", 1, true) then
			kind = "ShallowTrench"
		else
			kind = "FlatBasin"
		end
		table.insert(result, {
			id = `FormationProjection:{formation.id}`,
			kind = kind,
			x = formation.x,
			z = formation.z,
			radius = formation.radius,
			length = formation.length,
			width = formation.width,
			magnitude = math.max(formation.depth, formation.height),
			rimHeight = formation.rimHeight,
			yawRadians = formation.yawRadians,
			formationId = formation.id,
			revealLevel = formation.revealLevel,
			sectorId = formation.sectorId,
		})
	end
	return result
end

local function resourceAllowsHabitat(resourceId: string, habitat: string): boolean
	local definition: any = MAP.RESOURCES.DEFINITIONS[resourceId]
	if definition == nil then
		return false
	end
	return table.find(definition.primaryHabitats, habitat) ~= nil
		or table.find(definition.secondaryHabitats, habitat) ~= nil
end

local function resourceExclusivelyClaimsHabitat(resourceId: string, habitat: string): boolean
	if not resourceAllowsHabitat(resourceId, habitat) then
		return false
	end
	for _, otherResourceId in MAP.RESOURCES.ORDER do
		if otherResourceId ~= resourceId and resourceAllowsHabitat(otherResourceId, habitat) then
			return false
		end
	end
	return true
end

local function resourceRecoveryLocalPosition(
	shape: LocalInfluenceShape,
	attempt: number,
	boundaryAttemptCount: number,
	insetRatio: number,
	boundaryRotation: number,
	firstInteriorRotation: number,
	secondInteriorRotation: number
): Vector2
	if attempt <= boundaryAttemptCount then
		local perimeterAlpha = fractional((attempt - 1) / boundaryAttemptCount + boundaryRotation)
		if shape.kind == "Circle" then
			local angle = perimeterAlpha * TAU
			return Vector2.new(math.cos(angle), math.sin(angle)) * shape.radius * insetRatio
		end

		local halfSize = (shape.halfSize :: Vector2) * insetRatio
		local edgePosition = perimeterAlpha * 4
		local edgeIndex = math.floor(edgePosition)
		local edgeAlpha = (edgePosition - edgeIndex) * 2 - 1
		if edgeIndex == 0 then
			return Vector2.new(edgeAlpha * halfSize.X, -halfSize.Y)
		elseif edgeIndex == 1 then
			return Vector2.new(halfSize.X, edgeAlpha * halfSize.Y)
		elseif edgeIndex == 2 then
			return Vector2.new(-edgeAlpha * halfSize.X, halfSize.Y)
		end
		return Vector2.new(-halfSize.X, -edgeAlpha * halfSize.Y)
	end

	local interiorOrdinal = attempt - boundaryAttemptCount
	local firstAlpha = fractional(radicalInverse(interiorOrdinal, 2) + firstInteriorRotation)
	local secondAlpha = fractional(radicalInverse(interiorOrdinal, 3) + secondInteriorRotation)
	if shape.kind == "Circle" then
		local radius = shape.radius * insetRatio * math.sqrt(firstAlpha)
		local angle = secondAlpha * TAU
		return Vector2.new(math.cos(angle), math.sin(angle)) * radius
	end
	local halfSize = (shape.halfSize :: Vector2) * insetRatio
	return Vector2.new((firstAlpha * 2 - 1) * halfSize.X, (secondAlpha * 2 - 1) * halfSize.Y)
end

local function isRequiredResourceSocketLayoutSafe(
	socket: FormationSocket,
	center: Vector2,
	baseSampler: TerrainHeightmap.Sampler,
	finalSampler: TerrainHeightmap.Sampler,
	layoutOptions: SocketLayoutOptions
): (boolean, number)
	local point = Vector2.new(socket.x, socket.z)
	local revealLevel = socket.revealLevel
	local distanceFromCenter = (point - center).Magnitude
	local band = WorldGeometry.GetRevealBand(revealLevel)
	if
		distanceFromCenter + EPSILON < band.innerRadius
		or distanceFromCenter > band.outerRadius + EPSILON
		or distanceFromCenter > WorldGeometry.GetMaximumRequiredContentRadius(revealLevel) + EPSILON
	then
		return false, 0
	end

	local normalized = ResourceAllocator.NormalizeSocketForLayout(socket, layoutOptions)
	if normalized == nil then
		return false, 0
	end
	local baseHeight = baseSampler:GetSurfaceHeight(point.X, point.Y)
	local finalHeight = finalSampler:GetSurfaceHeight(point.X, point.Y)
	if baseHeight == nil or not isFinite(baseHeight) or finalHeight == nil or not isFinite(finalHeight) then
		return false, 0
	end
	local finalSlope = finalSampler:GetSlopeDegrees(point.X, point.Y)
	if
		not isFinite(finalSlope)
		or finalSlope > MAP.RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
		or math.abs(finalSlope - normalized.slopeDegrees) > 0.25
	then
		return false, 0
	end

	local accessibleApproaches = 0
	for sampleIndex = 1, MAP.RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT do
		local angle = (sampleIndex - 1) * TAU / MAP.RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT
		local approach = point
			+ Vector2.new(math.cos(angle), math.sin(angle)) * MAP.RESOURCES.ACCESSIBILITY.APPROACH_RADIUS_STUDS
		local approachHeight = finalSampler:GetSurfaceHeight(approach.X, approach.Y)
		if approachHeight == nil or not isFinite(approachHeight) then
			continue
		end
		local approachSlope = finalSampler:GetSlopeDegrees(approach.X, approach.Y)
		if
			isFinite(approachSlope)
			and approachSlope <= MAP.RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
			and math.abs(approachHeight - finalHeight)
				<= MAP.RESOURCES.ACCESSIBILITY.MAXIMUM_INTERACTION_HEIGHT_DELTA_STUDS
		then
			accessibleApproaches += 1
		end
	end
	return accessibleApproaches >= MAP.RESOURCES.ACCESSIBILITY.MINIMUM_ACCESSIBLE_APPROACH_COUNT,
		normalized.slopeDegrees
end

local function makeRequiredResourceSocketLayoutOptions(
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	baseSampler: TerrainHeightmap.Sampler
): SocketLayoutOptions
	local accessibility = MAP.RESOURCES.ACCESSIBILITY
	return {
		center = center,
		raidRoutes = routes,
		pois = pois,
		sampleSurface = function(x: number, z: number)
			local height = baseSampler:GetSurfaceHeight(x, z)
			if height == nil or not isFinite(height) then
				return nil
			end
			local slope = baseSampler:GetSlopeDegrees(x, z)
			return {
				slopeDegrees = slope,
				standingRadiusStuds = accessibility.MINIMUM_STANDING_RADIUS_STUDS,
				accessible = isFinite(slope) and slope <= accessibility.MAX_SLOPE_DEGREES,
			}
		end,
	}
end

-- The ResourceAllocator options MapGenerationValidator re-runs for decor blockers: the build's
-- options without a surface sampler (formation sockets already carry their sampled slopes).
local function makeValidatorAllocationOptions(
	worldSeed: number,
	partySize: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { any }
): ResourceAllocator.AllocationOptions
	local maximumGuaranteedRadiusByLevel: { [number]: number } = {}
	for level = 1, MAX_LEVEL do
		maximumGuaranteedRadiusByLevel[level] = WorldGeometry.GetMaximumRequiredContentRadius(level)
	end
	return {
		worldSeed = worldSeed,
		partySize = partySize,
		center = center,
		gameConfigLike = GameConfig,
		formations = formations,
		raidRoutes = routes,
		pois = pois,
		maximumGuaranteedRadiusByLevel = maximumGuaranteedRadiusByLevel,
	}
end

local function makeResourceAllocationOptions(
	worldSeed: number,
	partySize: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	sampler: TerrainHeightmap.Sampler
): ResourceAllocator.AllocationOptions
	local options = makeValidatorAllocationOptions(worldSeed, partySize, center, formations, routes, pois)
	options.sampleSurface = function(x: number, z: number)
		local height = sampler:GetSurfaceHeight(x, z)
		if height == nil then
			return nil
		end
		local slope = sampler:GetSlopeDegrees(x, z)
		return {
			slopeDegrees = slope,
			standingRadiusStuds = MAP.RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
			accessible = slope <= MAP.RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES,
		}
	end
	return options
end

local function isOutsideStarterReservation(point: Vector2, reservation: DecorClusterCandidate?): boolean
	if reservation == nil then
		return true
	end
	for ordinal, placement in reservation.placements do
		local radius = MAP.DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS
			+ getDecorPlacementInfluenceRadius(
				reservation.formation :: FormationEntry,
				reservation.assetFamily,
				ordinal,
				true
			)
		if (point - Vector2.new(placement.x, placement.z)).Magnitude < radius then
			return false
		end
	end
	return true
end

local function ensureRequiredResourceLevelSockets(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	baseSampler: TerrainHeightmap.Sampler,
	finalSampler: TerrainHeightmap.Sampler,
	computationCheckpoint: (() -> ())?,
	starterReservation: DecorClusterCandidate?
): ({ FormationSocket }, ResourceAllocator.AllocationResult)
	local accessibility = MAP.RESOURCES.ACCESSIBILITY
	local function infeasible(message: string)
		if starterReservation ~= nil then
			error({ kind = "StarterReservationInfeasible", message = message }, 0)
		end
		error(message, 2)
	end
	local layoutOptions = makeRequiredResourceSocketLayoutOptions(center, routes, pois, baseSampler)
	local safeSocketIds: { [string]: boolean } = {}
	local usedSocketIds: { [string]: boolean } = {}
	local allocatorBlockerPositionsById: { [string]: Vector2 } = {}
	local protectedSocketPositionsById: { [string]: Vector2 } = {}
	local requiredGenericSocketClassesByFormationId: { [string]: { [string]: boolean } } = {}
	for _, formation in formations do
		local requiredClasses: { [string]: boolean } = {}
		requiredGenericSocketClassesByFormationId[formation.id] = requiredClasses
		local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
		for _, socket in formation.resourceSockets do
			if usedSocketIds[socket.id] then
				error(`[WorldManifestBuilderV3] Duplicate resource socket ID {socket.id} before recovery`, 2)
			end
			usedSocketIds[socket.id] = true
			local ordinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
			if socket.targetResourceType == nil and ordinal ~= nil then
				local socketClass =
					formationDefinition.socketClasses[1 + ((ordinal - 1) % #formationDefinition.socketClasses)]
				requiredClasses[socketClass] = true
			end
			if ResourceAllocator.NormalizeSocketForLayout(socket, layoutOptions) ~= nil then
				allocatorBlockerPositionsById[socket.id] = Vector2.new(socket.x, socket.z)
			end
			if socket.targetResourceType ~= nil then
				local safe =
					isRequiredResourceSocketLayoutSafe(socket, center, baseSampler, finalSampler, layoutOptions)
				if safe then
					safeSocketIds[socket.id] = true
					protectedSocketPositionsById[socket.id] = Vector2.new(socket.x, socket.z)
				end
			end
		end
	end

	local function pointIsIsolatedFromProtectedSockets(point: Vector2): boolean
		for _, existingPoint in protectedSocketPositionsById do
			if (point - existingPoint).Magnitude + EPSILON < accessibility.MINIMUM_DEPOSIT_SPACING_STUDS then
				return false
			end
		end
		return true
	end

	local function cullConflictingGenericSockets(point: Vector2): boolean
		local keptByFormationId: { [string]: { FormationSocket } } = {}
		local removedSocketIds: { string } = {}
		for _, formation in formations do
			local kept: { FormationSocket } = {}
			local survivingClasses: { [string]: boolean } = {}
			local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
			for _, socket in formation.resourceSockets do
				local blockerPosition: Vector2? = allocatorBlockerPositionsById[socket.id]
				if
					socket.targetResourceType == nil
					and blockerPosition ~= nil
					and (point - Vector2.new(socket.x, socket.z)).Magnitude + EPSILON
						< accessibility.MINIMUM_DEPOSIT_SPACING_STUDS
				then
					table.insert(removedSocketIds, socket.id)
					continue
				end
				table.insert(kept, socket)
				local ordinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
				if socket.targetResourceType == nil and ordinal ~= nil then
					local socketClass =
						formationDefinition.socketClasses[1 + ((ordinal - 1) % #formationDefinition.socketClasses)]
					survivingClasses[socketClass] = true
				end
			end
			for socketClass in requiredGenericSocketClassesByFormationId[formation.id] do
				if not survivingClasses[socketClass] then
					return false
				end
			end
			keptByFormationId[formation.id] = kept
		end
		for _, formation in formations do
			formation.resourceSockets = keptByFormationId[formation.id]
		end
		for _, socketId in removedSocketIds do
			allocatorBlockerPositionsById[socketId] = nil
		end
		return true
	end

	local function assertProtectedSocketHasNoBlocker(socketId: string, point: Vector2)
		for otherSocketId, otherPoint in allocatorBlockerPositionsById do
			if
				otherSocketId ~= socketId
				and (point - otherPoint).Magnitude + EPSILON < accessibility.MINIMUM_DEPOSIT_SPACING_STUDS
			then
				error(
					`[WorldManifestBuilderV3] Protected resource socket {socketId} remained blocked by {otherSocketId}`,
					2
				)
			end
		end
	end

	for socketId, point in protectedSocketPositionsById do
		if not cullConflictingGenericSockets(point) then
			infeasible(
				`[WorldManifestBuilderV3] Protected resource socket {socketId} would remove a required socket class`
			)
		end
		assertProtectedSocketHasNoBlocker(socketId, point)
	end

	local function countSafeTargetedSockets(resourceId: string, revealLevel: number): number
		local count = 0
		for _, formation in formations do
			if formation.revealLevel ~= revealLevel then
				continue
			end
			for _, socket in formation.resourceSockets do
				if
					safeSocketIds[socket.id]
					and resourceAllowsHabitat(resourceId, socket.habitat)
					and socket.targetResourceType == resourceId
					and (
						resourceId ~= "Coal"
						or revealLevel ~= 1
						or (Vector2.new(socket.x, socket.z) - center).Magnitude
							<= GameConfig.BRACELET_ONBOARDING.SUPPLY_MAX_RADIUS_STUDS + EPSILON
					)
				then
					count += 1
				end
			end
		end
		return count
	end

	local function appendRecoverySocket(
		resourceId: string,
		revealLevel: number,
		formation: FormationEntry,
		habitat: string,
		recoveryOrdinal: number,
		preserveExistingSockets: boolean?
	): boolean
		local random =
			SeedUtil.NewRandom(worldSeed, `ResourceRecovery:{resourceId}:L{revealLevel}:{formation.id}:{habitat}`)
		local boundaryRotation = random:NextNumber()
		local firstInteriorRotation = random:NextNumber()
		local secondInteriorRotation = random:NextNumber()
		local shape = FormationGeometry.GetLocalInfluenceShape(formation)
		local boundaryAttempts = accessibility.RECOVERY_BOUNDARY_ATTEMPTS_PER_FORMATION
		local totalAttempts = boundaryAttempts + accessibility.RECOVERY_INTERIOR_ATTEMPTS_PER_FORMATION
		for attempt = 1, totalAttempts do
			local localPoint = resourceRecoveryLocalPosition(
				shape,
				attempt,
				boundaryAttempts,
				accessibility.RECOVERY_INFLUENCE_INSET_RATIO,
				boundaryRotation,
				firstInteriorRotation,
				secondInteriorRotation
			)
			local point = localToWorldXZ(formation, localPoint)
			if not isOutsideStarterReservation(point, starterReservation) then
				continue
			end
			if
				resourceId == "Coal"
				and revealLevel == 1
				and (point - center).Magnitude > GameConfig.BRACELET_ONBOARDING.SUPPLY_MAX_RADIUS_STUDS + EPSILON
			then
				continue
			end
			local candidate: FormationSocket = {
				id = `RecoveryCandidate:{resourceId}:L{revealLevel}`,
				formationId = formation.id,
				habitat = habitat,
				targetResourceType = resourceId,
				revealLevel = revealLevel,
				sectorId = formation.sectorId,
				x = point.X,
				z = point.Y,
				yawRadians = math.atan2(formation.z - point.Y, formation.x - point.X),
				slopeDegrees = 0,
				standingRadiusStuds = accessibility.MINIMUM_STANDING_RADIUS_STUDS,
			}
			local safe, slope =
				isRequiredResourceSocketLayoutSafe(candidate, center, baseSampler, finalSampler, layoutOptions)
			if not safe or not pointIsIsolatedFromProtectedSockets(point) then
				continue
			end
			if preserveExistingSockets then
				local overlapsExisting = false
				for _, existing in allocatorBlockerPositionsById do
					if (point - existing).Magnitude + EPSILON < accessibility.MINIMUM_DEPOSIT_SPACING_STUDS then
						overlapsExisting = true
						break
					end
				end
				if overlapsExisting then
					continue
				end
			end

			local recoverySuffix = if preserveExistingSockets
				then `Supply:{string.format("%02d", recoveryOrdinal)}`
				else string.format("%02d", recoveryOrdinal)
			local socketId = `{formation.id}:Resource:Recovery:{resourceId}:L{revealLevel}:{recoverySuffix}`
			if usedSocketIds[socketId] then
				error(`[WorldManifestBuilderV3] Recovery resource socket ID collision {socketId}`, 2)
			end
			if not preserveExistingSockets and not cullConflictingGenericSockets(point) then
				continue
			end
			local socket: FormationSocket = {
				id = socketId,
				formationId = formation.id,
				habitat = habitat,
				targetResourceType = resourceId,
				revealLevel = revealLevel,
				sectorId = formation.sectorId,
				x = point.X,
				z = point.Y,
				yawRadians = candidate.yawRadians,
				slopeDegrees = slope,
				standingRadiusStuds = accessibility.MINIMUM_STANDING_RADIUS_STUDS,
			}
			table.insert(formation.resourceSockets, socket)
			usedSocketIds[socketId] = true
			safeSocketIds[socketId] = true
			allocatorBlockerPositionsById[socketId] = point
			protectedSocketPositionsById[socketId] = point
			assertProtectedSocketHasNoBlocker(socketId, point)
			return true
		end
		return false
	end

	local function sectorsAreSeparated(firstId: string, secondId: string): boolean
		local firstOrdinal = tonumber(string.match(firstId, "(%d+)$"))
		local secondOrdinal = tonumber(string.match(secondId, "(%d+)$"))
		if firstOrdinal == nil or secondOrdinal == nil then
			return firstId ~= secondId
		end
		local direct = math.abs(firstOrdinal - secondOrdinal)
		return math.min(direct, REGIONS.SECTOR_COUNT - direct) >= CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION
	end

	for revealLevel = 1, MAX_LEVEL do
		local regionId = REGIONS.BY_LEVEL[revealLevel]
		local regionDefinition = REGIONS.DEFINITIONS[regionId]
		local requiredResources: { string } = {}
		for _, resourceId in regionDefinition.newResources do
			table.insert(requiredResources, resourceId)
		end
		for _, resourceId in regionDefinition.continuingResources do
			table.insert(requiredResources, resourceId)
		end

		for _, resourceId in requiredResources do
			local requiredFloor = accessibility.REQUIRED_LEVEL_SAFE_SOCKET_FLOOR
			if resourceId == "Coal" and revealLevel == 1 then
				local opening = GameConfig.BRACELET_ONBOARDING
				requiredFloor += math.ceil(
					MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE
						* opening.COAL_COST
						/ (opening.SUPPLY_PROCESSED_COAL_PER_UNIT * opening.SUPPLY_MAX_DEPOSIT_UNITS)
				)
			end
			local safeCount = countSafeTargetedSockets(resourceId, revealLevel)
			if safeCount >= requiredFloor then
				continue
			end

			if resourceId == "Crimsonite" then
				local primaryFormation: FormationEntry? = nil
				for _, formation in formations do
					if formation.id == "CrimsonAnomaly" and formation.revealLevel == revealLevel then
						primaryFormation = formation
						break
					end
				end
				if
					primaryFormation == nil
					or not appendRecoverySocket(
						resourceId,
						revealLevel,
						primaryFormation :: FormationEntry,
						CRIMSONITE.PRIMARY_HABITAT,
						1
					)
				then
					infeasible("[WorldManifestBuilderV3] Crimsonite primary recovery socket search exhausted")
				end
				local primarySectorId = (primaryFormation :: FormationEntry).sectorId
				local backupPlaced = false
				for _, formation in formations do
					if
						formation.revealLevel ~= revealLevel
						or formation.id == "CrimsonAnomaly"
						or not sectorsAreSeparated(primarySectorId, formation.sectorId)
					then
						continue
					end
					local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
					if table.find(formationDefinition.habitats, CRIMSONITE.BACKUP_HABITAT) == nil then
						continue
					end
					if appendRecoverySocket(resourceId, revealLevel, formation, CRIMSONITE.BACKUP_HABITAT, 2) then
						backupPlaced = true
						break
					end
				end
				if not backupPlaced then
					infeasible(
						"[WorldManifestBuilderV3] Crimsonite independent backup recovery socket search exhausted"
					)
				end
				continue
			end

			local recoveryOrdinal = safeCount
			for _, formation in formations do
				if formation.revealLevel ~= revealLevel or safeCount >= requiredFloor then
					continue
				end
				local formationDefinition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
				local recoveryHabitat: string? = nil
				local resourceDefinition: any = MAP.RESOURCES.DEFINITIONS[resourceId]
				for _, habitat in resourceDefinition.primaryHabitats do
					if
						table.find(formationDefinition.habitats, habitat) ~= nil
						and resourceExclusivelyClaimsHabitat(resourceId, habitat)
					then
						recoveryHabitat = habitat
						break
					end
				end
				if recoveryHabitat == nil then
					for _, habitat in resourceDefinition.secondaryHabitats do
						if
							table.find(formationDefinition.habitats, habitat) ~= nil
							and resourceExclusivelyClaimsHabitat(resourceId, habitat)
						then
							recoveryHabitat = habitat
							break
						end
					end
				end
				if recoveryHabitat == nil then
					continue
				end
				while safeCount < requiredFloor do
					recoveryOrdinal += 1
					if
						appendRecoverySocket(
							resourceId,
							revealLevel,
							formation,
							recoveryHabitat :: string,
							recoveryOrdinal
						)
					then
						safeCount += 1
					else
						recoveryOrdinal -= 1
						break
					end
				end
			end

			if safeCount < requiredFloor then
				infeasible(
					`[WorldManifestBuilderV3] Resource {resourceId} Level {revealLevel} has only {safeCount} protected recovery sockets after deterministic search`
				)
			end
		end
	end

	-- Continuation witnesses prove access, not enough weighted yield for a full
	-- crew. Repair only measured supply shortfalls, keeping existing sockets.
	local nextFormationIndex = 1
	local maximumAllocation: ResourceAllocator.AllocationResult? = nil
	for recoveryCount = 0, accessibility.MAX_ALLOCATION_RECOVERY_SOCKETS do
		if computationCheckpoint ~= nil then
			computationCheckpoint()
		end
		local allocation = ResourceAllocator.Allocate(
			makeResourceAllocationOptions(
				worldSeed,
				MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE,
				center,
				formations,
				routes,
				pois,
				finalSampler
			)
		)
		maximumAllocation = allocation
		local deficientResource: string? = nil
		for _, resourceId in MAP.RESOURCES.ORDER do
			if
				(allocation.achievedGuarantees.materialReservedYieldByResource[resourceId] or 0)
					< (allocation.demand.guaranteedYieldByResource[resourceId] or 0)
				or (allocation.achievedGuarantees.bonusYieldByResource[resourceId] or 0)
					< (allocation.demand.bonusYieldByResource[resourceId] or 0)
			then
				deficientResource = resourceId
				break
			end
		end
		if deficientResource == nil or recoveryCount == accessibility.MAX_ALLOCATION_RECOVERY_SOCKETS then
			break
		end
		local resourceId = deficientResource :: string
		local resourceDefinition = MAP.RESOURCES.DEFINITIONS[resourceId]
		local appended = false
		for offset = 0, #formations - 1 do
			local index = 1 + (nextFormationIndex + offset - 1) % #formations
			local formation = formations[index]
			if formation.revealLevel < resourceDefinition.firstReliableLevel then
				continue
			end
			if computationCheckpoint ~= nil then
				computationCheckpoint()
			end
			local definition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
			for _, habitat in definition.habitats do
				if
					resourceAllowsHabitat(resourceId, habitat)
					and resourceExclusivelyClaimsHabitat(resourceId, habitat)
				then
					if
						appendRecoverySocket(
							resourceId,
							formation.revealLevel,
							formation,
							habitat,
							recoveryCount + 1,
							true
						)
					then
						appended = true
						nextFormationIndex = index % #formations + 1
						break
					end
				end
			end
			if appended then
				break
			end
		end
		if not appended then
			break -- The normal allocation validator reports the unresolved deficit.
		end
	end

	local protectedSockets: { FormationSocket } = {}
	for _, formation in formations do
		for _, socket in formation.resourceSockets do
			if socket.targetResourceType ~= nil and safeSocketIds[socket.id] then
				table.insert(protectedSockets, socket)
			end
		end
	end
	table.sort(protectedSockets, function(first, second)
		return first.id < second.id
	end)
	return protectedSockets, maximumAllocation :: ResourceAllocator.AllocationResult
end

local function validateProtectedResourceSocketsAfterDecor(
	protectedSockets: { FormationSocket },
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	baseSampler: TerrainHeightmap.Sampler,
	finalSampler: TerrainHeightmap.Sampler
)
	local layoutOptions = makeRequiredResourceSocketLayoutOptions(center, routes, pois, baseSampler)
	for _, socket in protectedSockets do
		local safe = isRequiredResourceSocketLayoutSafe(socket, center, baseSampler, finalSampler, layoutOptions)
		if not safe then
			error(
				`[WorldManifestBuilderV3] Protected recovery socket {socket.id} became unsafe after decoration placement`,
				2
			)
		end
	end
end

local function canonicalEncode(value: any): string
	local kind = typeof(value)
	if kind == "number" then
		return round(value)
	elseif kind == "string" then
		return string.format("%q", value)
	elseif kind == "boolean" or kind == "nil" then
		return tostring(value)
	elseif kind == "Vector2" then
		return `v2({round(value.X)},{round(value.Y)})`
	elseif kind == "Vector3" then
		return `v3({round(value.X)},{round(value.Y)},{round(value.Z)})`
	elseif kind == "table" then
		local keys: { any } = {}
		for key in value do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			if type(a) == type(b) then
				return a < b
			end
			return type(a) < type(b)
		end)
		local parts: { string } = {}
		for _, key in keys do
			table.insert(parts, `{canonicalEncode(key)}:{canonicalEncode(value[key])}`)
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return tostring(value)
end

local function deepFreeze(value: any, seen: { [any]: boolean })
	if type(value) ~= "table" or seen[value] then
		return
	end
	seen[value] = true
	for _, child in value do
		deepFreeze(child, seen)
	end
	if not table.isfrozen(value) then
		table.freeze(value)
	end
end

local function allocateResources(
	worldSeed: number,
	partySize: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	sampler: TerrainHeightmap.Sampler,
	precomputedAllocation: ResourceAllocator.AllocationResult?
): ({ ResourceEntry }, ResourceDemandSummary)
	local allocation = precomputedAllocation
		or ResourceAllocator.Allocate(
			makeResourceAllocationOptions(worldSeed, partySize, center, formations, routes, pois, sampler)
		)
	if not allocation.validation.valid then
		local issues: { string } = {}
		for _, issue in allocation.validation.issues do
			table.insert(issues, `{issue.code}: {issue.message}`)
		end
		error(`[WorldManifestBuilderV3] Resource allocation is invalid:\n - {table.concat(issues, "\n - ")}`, 2)
	end
	return allocation.resources, allocation.demand
end

local function copyResourceSockets(sockets: { FormationSocket }): { FormationSocket }
	local result: { FormationSocket } = table.create(#sockets)
	for index, socket in sockets do
		result[index] = table.clone(socket)
	end
	return result
end

-- The one rule for an enabled camp-ring POI type (the Crashed Probe, CrashedProbeConfig.ENABLED).
local function isEnabledCampRingPOI(poiId: string): boolean
	local definition = POIS.DEFINITIONS[poiId]
	return definition.enabled and definition.minCount > 0 and POIAllocationRules.GetPlacementRule(poiId) == "CampRing"
end

local function hasEnabledCampRingPOI(): boolean
	for _, poiId in POIS.ORDER do
		if isEnabledCampRingPOI(poiId) then
			return true
		end
	end
	return false
end

-- The footprint radius a starter-core rock will publish with: its formation's default assembly
-- recipe category (buildDecorationClusters), or the sightline landmark's when the formation could
-- host it and that is larger. Candidates carry no category yet.
local function getCampRingCoreRockRadius(formation: FormationEntry, ordinal: number): (number, string)
	local categories = MAP.DECOR.ROCK_ASSETS.CATEGORIES
	local category: string = getAssemblyRecipeEntry(getDefaultRockAssemblyType(formation), ordinal).category
	local tall: string = MAP.DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_CATEGORY
	if
		canHostSightline(formation)
		and categories[tall].maximumPlacementFootprintRadiusStuds
			> categories[category].maximumPlacementFootprintRadiusStuds
	then
		category = tall
	end
	return categories[category].maximumPlacementFootprintRadiusStuds, category
end

-- The pinned cores' required rocks, as decor the camp-ring sites must keep clear of, each with
-- the rock category it will publish with so the site is measured as the validator measures it.
local function getCampRingBlockingDecor(reservedDecor: { DecorClusterCandidate }): { any }
	local blocking: { any } = table.create(#reservedDecor)
	for _, reserved in reservedDecor do
		local formation = reserved.formation :: FormationEntry
		local placements: { any } = table.create(reserved.minimumCount)
		for ordinal = 1, reserved.minimumCount do
			local placement = reserved.placements[ordinal]
			local _, category = getCampRingCoreRockRadius(formation, ordinal)
			placements[ordinal] = {
				placementMode = placement.placementMode,
				x = placement.x,
				z = placement.z,
				scale = placement.scale,
				variantIndex = placement.variantIndex,
				rockCategory = category,
			}
		end
		table.insert(blocking, { assetFamily = reserved.assetFamily, placements = placements })
	end
	return blocking
end

type CampRingSearch = {
	checkpoint: () -> (),
	confirmer: CrashedProbePlacement.SiteConfirmer,
}

-- One deposit layout's state for placing camp-ring sites: the build's yield, and the gate for a
-- site inside an unused resource socket's POI clearance. ResourceAllocator drops such a socket
-- from its pool, which can change the six-crew allocation MapGenerationValidator re-runs with the
-- site in place (buildMaximumPartyDecorBlockers), so such a site stands only if that allocation
-- keeps exactly `maximumPartyResources`. Results and the MAXIMUM_ALLOCATION_CHECKS cap hold for
-- every search on this layout.
local function newCampRingSearch(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	maximumPartyResources: { ResourceEntry },
	checkpoint: () -> ()
): CampRingSearch
	local keptSocketIds: { [string]: boolean } = {}
	for _, resource in maximumPartyResources do
		keptSocketIds[resource.sourceSocketId] = true
	end
	local function isNearSocket(site: CrashedProbePlacement.Site): boolean
		-- The allocator compares single-precision Vector2 distances; err towards checking.
		local clearance = site.footprintRadius
			+ MAP.RESOURCES.ACCESSIBILITY.POI_CLEARANCE_STUDS
			+ CRASHED_PROBE_PLACEMENT.ALLOCATION_CHECK_EPSILON_STUDS
		for _, formation in formations do
			for _, socket in formation.resourceSockets do
				if math.sqrt((socket.x - site.x) ^ 2 + (socket.z - site.z) ^ 2) < clearance then
					return true
				end
			end
		end
		return false
	end
	local function allocationUnchanged(site: CrashedProbePlacement.Site): boolean
		local withSite: { any } = table.clone(pois)
		table.insert(withSite, { x = site.x, z = site.z, footprintRadius = site.footprintRadius })
		local allocation = ResourceAllocator.Allocate(
			makeValidatorAllocationOptions(
				worldSeed,
				MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE,
				center,
				formations,
				routes,
				withSite
			)
		)
		if not allocation.validation.valid or #allocation.resources ~= #maximumPartyResources then
			return false
		end
		for _, resource in allocation.resources do
			if not keptSocketIds[resource.sourceSocketId] then
				return false
			end
		end
		return true
	end
	return {
		checkpoint = checkpoint,
		confirmer = CrashedProbePlacement.NewSiteConfirmer(
			CRASHED_PROBE_PLACEMENT.MAXIMUM_ALLOCATION_CHECKS,
			isNearSocket,
			allocationUnchanged,
			checkpoint
		),
	}
end

-- POIs with placementRule "CampRing" (the Crashed Probe) have no host formation. Build places
-- them once the deposits are fixed and before decor and buried supplies, which then keep clear
-- of them like any site. The site must clear the formations, corridors, raid landings, sites,
-- deposits and the required rocks of `reservedDecor` (starter rock cores, measured as they will
-- publish). The sites grade no terrain, so no height changes. The six-crew allocation is used
-- for every party size, so a site does not move with the crew (smaller crews' deposits are a
-- prefix of it). Appends to `pois` and returns nil, or a message naming the site it found no
-- room for (nothing appended for it).
local function placeCampRingPOIs(
	worldSeed: number,
	center: Vector2,
	assetsByPOIId: { [string]: { POIAssetMetadata } },
	raidDirections: { Vector2 },
	routes: { RaidRoute },
	formations: { FormationEntry },
	pois: { POIManifestEntry },
	maximumPartyResources: { ResourceEntry },
	protectedResourceSockets: { FormationSocket },
	baseSampler: TerrainHeightmap.Sampler,
	placementSampler: TerrainHeightmap.Sampler,
	reservedDecor: { DecorClusterCandidate },
	search: CampRingSearch
): string?
	for _, poiId in POIS.ORDER do
		if not isEnabledCampRingPOI(poiId) then
			continue
		end
		search.checkpoint()
		local definition = POIS.DEFINITIONS[poiId]
		local asset = choosePreferredAsset(assetsByPOIId[poiId] or {})
		local context = CrashedProbePlacement.BuildContext({
			worldSeed = worldSeed,
			center = center,
			raidDirections = raidDirections,
			routes = routes,
			formations = formations,
			pois = pois,
			resources = maximumPartyResources,
			protectedSockets = protectedResourceSockets,
			outcrops = {},
			decorationClusters = getCampRingBlockingDecor(reservedDecor),
		}, asset)
		-- The Probe sits on natural ground (gradesTerrain = false); terrain stamps placed later
		-- keep clear of it, so this is the ground it ends up on.
		local surface: CrashedProbePlacement.Surface = {
			baseSlope = function(x: number, z: number): number
				return baseSampler:GetSlopeDegrees(x, z)
			end,
			baseHeight = function(x: number, z: number): number?
				return baseSampler:GetSurfaceHeight(x, z)
			end,
			finalHeight = function(x: number, z: number): number?
				return placementSampler:GetSurfaceHeight(x, z)
			end,
			finalSlope = function(x: number, z: number): number
				return placementSampler:GetSlopeDegrees(x, z, TERRAIN.VOXEL_RESOLUTION_STUDS)
			end,
			-- The writer lattice the validator sweeps, and the centre-anchored one hosted POIs add.
			visitApron = function(site: CrashedProbePlacement.Site, visitor: (number, number) -> boolean): boolean
				local _, writerSafe = TerrainHeightmap.VisitPOIApronWriterSamples(site, visitor)
				if not writerSafe then
					return false
				end
				local _, centeredSafe = TerrainHeightmap.VisitPOIApronWriterSamples(site, visitor, center)
				return centeredSafe
			end,
			admit = search.confirmer.admit,
			confirm = search.confirmer.confirm,
		}
		local site, report = CrashedProbePlacement.Find(context, surface)
		if site == nil then
			return `Seed {worldSeed} found no safe site for {poiId} after {report.candidates} candidates ({report.reason})`
		end
		local placed = site :: CrashedProbePlacement.Site
		local ordinal = 1
		table.insert(pois, {
			instanceId = `{poiId}_{string.format("%02d", ordinal)}`,
			poiId = poiId,
			variantId = asset.variantId,
			assetName = asset.assetName,
			contentProfileId = POIAllocationRules.GetContentProfileId(poiId, ordinal, nil),
			revealLevel = definition.minimumRevealLevel,
			localSeed = SeedUtil.DeriveSeed(worldSeed, `POI:{poiId}:{ordinal}`),
			x = placed.x,
			z = placed.z,
			yawRadians = placed.yawRadians,
			footprintSize = asset.footprintSize,
			footprintRadius = asset.footprintRadius,
			gradesTerrain = false,
			caveId = POIAllocationRules.GetCaveId(poiId, ordinal),
		})
	end
	return nil
end

-- The formations and rock families the starter-core repair can pin (reserveStarterRockCore):
-- level-1 formations whose default rock assembly is CompactRidge, in formation order.
local function getStarterCoreChoices(formations: { FormationEntry }): { { formation: FormationEntry, family: string } }
	local choices: { { formation: FormationEntry, family: string } } = {}
	for _, formation in formations do
		if formation.revealLevel == 1 and getDefaultRockAssemblyType(formation) == "CompactRidge" then
			for _, family in FORMATIONS.ARCHETYPES[formation.archetype].decorFamilies do
				if MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] ~= nil then
					table.insert(choices, { formation = formation, family = family })
				end
			end
		end
	end
	return choices
end

-- Every level-1 rock cluster that could hold the starter rock core (hasStarterRockCore takes any
-- complete rock-assembly core, not only CompactRidge): the repair's choices first, then the other
-- level-1 formations' rock families, in formation order.
local function getCampRingStarterCoreChoices(
	formations: { FormationEntry }
): { { formation: FormationEntry, family: string } }
	local choices = getStarterCoreChoices(formations)
	for _, formation in formations do
		if formation.revealLevel == 1 and getDefaultRockAssemblyType(formation) ~= "CompactRidge" then
			for _, family in FORMATIONS.ARCHETYPES[formation.archetype].decorFamilies do
				if MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[family] ~= nil then
					table.insert(choices, { formation = formation, family = family })
				end
			end
		end
	end
	return choices
end

-- The cluster a choice's decor would build against `pois` and the existing deposits (so no
-- deposit moves), optional density-fill rocks included; nil unless its required prefix
-- (minimumCount) is a complete rock-assembly core on the surface, the hasStarterRockCore test.
-- Candidates carry no assembly yet: publication gives each rock its formation's default one.
local function buildCampRingStarterCore(
	worldSeed: number,
	choice: { formation: FormationEntry, family: string },
	center: Vector2,
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	decorClearancePoints: { DecorClearancePoint },
	placementSampler: TerrainHeightmap.Sampler
): DecorClusterCandidate?
	local core = buildDecorClusterCandidate(
		worldSeed,
		choice.formation,
		choice.family,
		center,
		routes,
		pois,
		decorClearancePoints,
		placementSampler
	)
	if core == nil then
		return nil
	end
	local first = core.placements[1]
	if first == nil or first.placementMode ~= "Surface" then
		return nil
	end
	local requiredCount = getAssemblyRequiredCoreCount(getDefaultRockAssemblyType(choice.formation))
	if requiredCount <= 0 or core.minimumCount < requiredCount then
		return nil
	end
	return core
end

-- Every complete starter core (buildCampRingStarterCore) in choice order, yielding between them.
local function buildCampRingStarterCores(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	decorClearancePoints: { DecorClearancePoint },
	placementSampler: TerrainHeightmap.Sampler,
	checkpoint: () -> (),
	firstOnly: boolean
): { DecorClusterCandidate }
	local cores: { DecorClusterCandidate } = {}
	for _, choice in getCampRingStarterCoreChoices(formations) do
		checkpoint()
		local core =
			buildCampRingStarterCore(worldSeed, choice, center, routes, pois, decorClearancePoints, placementSampler)
		if core ~= nil then
			table.insert(cores, core)
			if firstOnly then
				break
			end
		end
	end
	return cores
end

-- A core to pin once the camp-ring sites are placed: its optional density-fill rocks are kept, as
-- natural decor keeps them, up to the first that would break the POI decor rule with a site.
local function trimCampRingCoreToSites(core: DecorClusterCandidate, pois: { POIManifestEntry }): DecorClusterCandidate
	local formation = core.formation :: FormationEntry
	local trimmed = table.clone(core)
	trimmed.placements = table.clone(core.placements)
	for ordinal = core.minimumCount + 1, #core.placements do
		local placement = core.placements[ordinal]
		local radius = getCampRingCoreRockRadius(formation, ordinal)
		local clear = true
		for _, poi in pois do
			if POIAllocationRules.GetPlacementRule(poi.poiId) == "CampRing" then
				local reach = poi.footprintRadius
					+ MAP.DECOR.PLACEMENT.POI_CLEARANCE_STUDS
					+ radius
					+ CRASHED_PROBE_PLACEMENT.RULE_MARGIN_STUDS
				if math.sqrt((placement.x - poi.x) ^ 2 + (placement.z - poi.z) ^ 2) < reach then
					clear = false
					break
				end
			end
		end
		if not clear then
			for index = #trimmed.placements, ordinal, -1 do
				table.remove(trimmed.placements, index)
			end
			break
		end
	end
	return trimmed
end

-- Takes the camp-ring sites back out of `pois`.
local function removeCampRingPOIs(pois: { POIManifestEntry })
	for index = #pois, 1, -1 do
		if POIAllocationRules.GetPlacementRule(pois[index].poiId) == "CampRing" then
			table.remove(pois, index)
		end
	end
end

local function hasStarterRockCore(clusters: { DecorationCluster }): boolean
	for _, cluster in clusters do
		if cluster.revealLevel ~= 1 or MAP.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily] == nil then
			continue
		end
		local first = cluster.placements[1]
		if first ~= nil and first.placementMode == "Surface" and first.assemblyType ~= nil then
			local requiredCount = getAssemblyRequiredCoreCount(first.assemblyType)
			if requiredCount > 0 and #cluster.placements >= requiredCount then
				return true
			end
		end
	end
	return false
end

local function relocateStarterConflicts(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	baseSampler: TerrainHeightmap.Sampler,
	placementSampler: TerrainHeightmap.Sampler,
	reservation: DecorClusterCandidate
): boolean
	local accessibility = MAP.RESOURCES.ACCESSIBILITY
	local layoutOptions = makeRequiredResourceSocketLayoutOptions(center, routes, pois, baseSampler)
	for _, formation in formations do
		for index, socket in formation.resourceSockets do
			if isOutsideStarterReservation(Vector2.new(socket.x, socket.z), reservation) then
				continue
			end
			-- Socket identity/habitat and the ordinary population RNG stay unchanged.
			local random = SeedUtil.NewRandom(worldSeed, `StarterResourceRelocation:{socket.id}`)
			local boundaryRotation = random:NextNumber()
			local firstInteriorRotation = random:NextNumber()
			local secondInteriorRotation = random:NextNumber()
			local shape = FormationGeometry.GetLocalInfluenceShape(formation)
			-- Generic IDs retain their authored socket bands, inside the broader recovery influence.
			local genericOrdinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
			local definition: FormationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
			local socketClass = if genericOrdinal ~= nil
				then definition.socketClasses[1 + ((genericOrdinal - 1) % #definition.socketClasses)]
				else nil
			local boundaryAttempts = accessibility.RECOVERY_BOUNDARY_ATTEMPTS_PER_FORMATION
			local totalAttempts = boundaryAttempts + accessibility.RECOVERY_INTERIOR_ATTEMPTS_PER_FORMATION
			local relocated = false
			for attempt = 1, totalAttempts do
				local point = localToWorldXZ(
					formation,
					if socketClass ~= nil
						then socketLocalPosition(random, formation, socketClass)
						else resourceRecoveryLocalPosition(
							shape,
							attempt,
							boundaryAttempts,
							accessibility.RECOVERY_INFLUENCE_INSET_RATIO,
							boundaryRotation,
							firstInteriorRotation,
							secondInteriorRotation
						)
				)
				if not isOutsideStarterReservation(point, reservation) then
					continue
				end
				local candidate = table.clone(socket)
				candidate.x = point.X
				candidate.z = point.Y
				candidate.yawRadians = math.atan2(formation.z - point.Y, formation.x - point.X)
				local safe, slope =
					isRequiredResourceSocketLayoutSafe(candidate, center, baseSampler, placementSampler, layoutOptions)
				if safe then
					candidate.slopeDegrees = slope
					formation.resourceSockets[index] = candidate
					relocated = true
					break
				end
			end
			if not relocated then
				return false
			end
		end
	end
	return true
end

local function reserveStarterRockCore(
	worldSeed: number,
	center: Vector2,
	formations: { FormationEntry },
	routes: { RaidRoute },
	pois: { POIManifestEntry },
	baseSampler: TerrainHeightmap.Sampler,
	placementSampler: TerrainHeightmap.Sampler,
	originalSockets: { [string]: { FormationSocket } },
	checkpoint: () -> ()
): (DecorClusterCandidate, { FormationSocket }, ResourceAllocator.AllocationResult)
	local choices = getStarterCoreChoices(formations)
	assert(#choices > 0, "Starter rock reservation has no eligible formation")
	local lastFailure = "No complete starter core passed terrain and clearance checks"
	for attempt = 1, MAP.DECOR.PLACEMENT.STARTER_RESERVATION_MAX_ATTEMPTS do
		checkpoint()
		local choice = choices[1 + (attempt - 1) % #choices]
		local phase = math.floor((attempt - 1) / #choices)
		local reservation = buildDecorClusterCandidate(
			worldSeed,
			choice.formation,
			choice.family,
			center,
			routes,
			pois,
			{},
			placementSampler,
			phase
		)
		if reservation == nil then
			continue
		end
		-- Reserve only the complete recipe core, not optional density-fill rocks.
		while #reservation.placements > reservation.minimumCount do
			table.remove(reservation.placements)
		end
		reservation.catalogMinimumSatisfied = #reservation.placements
			>= MAP.DECOR.FAMILIES[reservation.assetFamily].cluster.minimumCount
		for _, formation in formations do
			formation.resourceSockets = copyResourceSockets(originalSockets[formation.id])
		end
		if
			not relocateStarterConflicts(
				worldSeed,
				center,
				formations,
				routes,
				pois,
				baseSampler,
				placementSampler,
				reservation
			)
		then
			lastFailure = `Starter core {reservation.id} leaves no legal alternative for a resource socket`
			continue
		end
		local ok, protectedOrError, maximumAllocation = pcall(
			ensureRequiredResourceLevelSockets,
			worldSeed,
			center,
			formations,
			routes,
			pois,
			baseSampler,
			placementSampler,
			checkpoint,
			reservation
		)
		if not ok then
			local failure: any = protectedOrError
			if
				type(failure) ~= "table"
				or failure.kind ~= "StarterReservationInfeasible"
				or type(failure.message) ~= "string"
			then
				error(failure, 0)
			end
			lastFailure = failure.message
			continue
		end
		local allocation = maximumAllocation :: ResourceAllocator.AllocationResult
		local feasible = allocation.validation.valid
		-- The reservation choice must be identical for every party size, including
		-- intermediate crews whose material and fuel demands differ from the endpoints.
		for partySize = 1, MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE - 1 do
			if not feasible then
				break
			end
			checkpoint()
			local partyAllocation = ResourceAllocator.Allocate(
				makeResourceAllocationOptions(worldSeed, partySize, center, formations, routes, pois, placementSampler)
			)
			feasible = partyAllocation.validation.valid
		end
		if not feasible then
			lastFailure = `Starter core {reservation.id} cannot preserve resource guarantees for every crew size`
			continue
		end
		return reservation, protectedOrError :: { FormationSocket }, allocation
	end
	error(
		`[WorldManifestBuilderV3] Seed {worldSeed} exhausted {MAP.DECOR.PLACEMENT.STARTER_RESERVATION_MAX_ATTEMPTS} starter reservations: {lastFailure}`,
		2
	)
end

function WorldManifestBuilderV3.Build(options: BuildOptions): WorldManifest
	local worldSeed = SeedUtil.NormalizeSeed(options.worldSeed)
	local partySize = math.clamp(math.floor(options.partySize or 1), 1, MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE)
	local levelOneRandomAttemptLimitForTest = options.levelOneRandomAttemptLimitForTest
	local computationCheckpoint = options.computationCheckpoint
	local function checkpoint()
		if computationCheckpoint ~= nil then
			computationCheckpoint()
		end
	end
	if levelOneRandomAttemptLimitForTest ~= nil then
		if
			not isFinite(levelOneRandomAttemptLimitForTest)
			or levelOneRandomAttemptLimitForTest ~= math.floor(levelOneRandomAttemptLimitForTest)
			or levelOneRandomAttemptLimitForTest < 0
			or levelOneRandomAttemptLimitForTest > FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_GUARANTEE_PER_TYPE
		then
			error(
				"[WorldManifestBuilderV3] levelOneRandomAttemptLimitForTest must be an integer within the configured Level 1 attempt budget",
				2
			)
		end
	end
	if #options.raidDirections ~= GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT then
		error(`[WorldManifestBuilderV3] Expected {GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT} raid directions`, 2)
	end
	for _, poiId in POIS.ORDER do
		if POIS.DEFINITIONS[poiId].enabled and #(options.assetsByPOIId[poiId] or {}) == 0 then
			error(`[WorldManifestBuilderV3] Enabled POI {poiId} has no validated variants`, 2)
		end
	end

	local sectors = buildSectors(options.center)
	local raidDirections = table.clone(options.raidDirections)
	local routes = buildRaidRoutes(worldSeed, options.center, partySize, sectors, raidDirections)
	-- TerrainHeightmap's base-terrain cache trusts that a routes table never changes.
	deepFreeze(routes, {})
	checkpoint()
	local formations: { FormationEntry } = {}
	local poiReservations: { [string]: POIReservation } = {}
	buildMajorFormations(
		worldSeed,
		options.center,
		sectors,
		routes,
		formations,
		options.assetsByPOIId,
		poiReservations,
		computationCheckpoint
	)
	checkpoint()
	buildMediumFormations(
		worldSeed,
		options.center,
		sectors,
		routes,
		formations,
		poiReservations,
		levelOneRandomAttemptLimitForTest,
		computationCheckpoint
	)
	checkpoint()
	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		-- Camp-ring sites are placed later in Build (placeCampRingPOIs), not reserved by a host formation.
		if definition.enabled and POIAllocationRules.GetPlacementRule(poiId) == "Formation" then
			for ordinal = 1, definition.minCount do
				if poiReservations[getPOIReservationKey(poiId, ordinal)] == nil then
					error(`[WorldManifestBuilderV3] Required POI {poiId} reservation {ordinal} is missing`, 2)
				end
			end
		end
	end
	populateFormationSockets(worldSeed, options.center, formations)
	local formationManifest =
		makeProvisionalManifest(worldSeed, options.center, partySize, sectors, raidDirections, routes, formations)
	local baseSampler = TerrainHeightmap.new(formationManifest, false)
	resampleFormationSockets(worldSeed, formations, options.center, baseSampler)
	checkpoint()
	if not reservationsRemainSafe(worldSeed, options.center, formations, routes, poiReservations, nil) then
		error(
			`[WorldManifestBuilderV3] Seed {worldSeed} changed a required POI reservation after formation placement`,
			2
		)
	end
	local pois = buildPOIs(worldSeed, options.center, options.assetsByPOIId, formations, poiReservations)
	local manifestWithPOIs =
		makeProvisionalManifest(worldSeed, options.center, partySize, sectors, raidDirections, routes, formations, pois)
	local placementSampler = TerrainHeightmap.new(manifestWithPOIs, true)
	local originalResourceSockets: { [string]: { FormationSocket } } = {}
	for _, formation in formations do
		originalResourceSockets[formation.id] = copyResourceSockets(formation.resourceSockets)
	end
	-- Recovery roots are farther from every POI than the complete pad blend,
	-- so their base slope is the allocator's exact slope. The POI-inclusive
	-- sampler additionally proves the final root and interaction ring contract.
	local protectedResourceSockets, maximumAllocation = ensureRequiredResourceLevelSockets(
		worldSeed,
		options.center,
		formations,
		routes,
		pois,
		baseSampler,
		placementSampler,
		computationCheckpoint
	)
	checkpoint()
	local terrainFeatures = buildTerrainCompatibilityProjection(formations)
	-- POI pads can affect the slope stencil beyond their centre-height blend.
	-- Record the surface deposits will actually occupy, before decor exclusion.
	local surfaceResources, resourceDemand = allocateResources(
		worldSeed,
		partySize,
		options.center,
		formations,
		routes,
		pois,
		placementSampler,
		if partySize == MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE then maximumAllocation else nil
	)
	checkpoint()
	local decorExclusionResources = surfaceResources
	local maximumPartySize = MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE
	if partySize ~= maximumPartySize then
		decorExclusionResources = (
			allocateResources(
				worldSeed,
				maximumPartySize,
				options.center,
				formations,
				routes,
				pois,
				placementSampler,
				maximumAllocation
			)
		)
	end
	checkpoint()
	local decorClearancePoints: { DecorClearancePoint } =
		table.create(#decorExclusionResources + #protectedResourceSockets)
	for _, resource in decorExclusionResources do
		table.insert(decorClearancePoints, {
			x = resource.x,
			z = resource.z,
			sourceSocketId = resource.sourceSocketId,
		})
	end
	for _, socket in protectedResourceSockets do
		table.insert(decorClearancePoints, {
			x = socket.x,
			z = socket.z,
			sourceSocketId = socket.id,
		})
	end
	-- The starter-core repair: pin an exact core and redo final ore placement around it (it moves
	-- deposits). The flag-off path runs it only for a bare starter region; the camp-ring path when
	-- no complete core clears the deposits.
	local function pinStarterCoreByRepair(): DecorClusterCandidate
		local reservation: DecorClusterCandidate
		reservation, protectedResourceSockets, maximumAllocation = reserveStarterRockCore(
			worldSeed,
			options.center,
			formations,
			routes,
			pois,
			baseSampler,
			placementSampler,
			originalResourceSockets,
			checkpoint
		)
		surfaceResources, resourceDemand = allocateResources(
			worldSeed,
			partySize,
			options.center,
			formations,
			routes,
			pois,
			placementSampler,
			if partySize == maximumPartySize then maximumAllocation else nil
		)
		table.clear(decorClearancePoints)
		for _, resource in maximumAllocation.resources do
			table.insert(
				decorClearancePoints,
				{ x = resource.x, z = resource.z, sourceSocketId = resource.sourceSocketId }
			)
		end
		for _, socket in protectedResourceSockets do
			table.insert(decorClearancePoints, { x = socket.x, z = socket.z, sourceSocketId = socket.id })
		end
		return reservation
	end
	local campRingObserver = options.campRingObserver
	local function observeCampRing(event: string, detail: string?)
		if campRingObserver ~= nil then
			campRingObserver(event, detail)
		end
	end
	-- The Crashed Probe (camp-ring sites) goes in once deposits are fixed and before decor and
	-- buried supplies, which then keep clear of it like any site, without taking level 1's
	-- starter rock core (CrashedProbePlacement.PlanStarterCore). "Natural": the Probe keeps clear
	-- of every complete core and decor is built as usual; a core is pinned only if that decor
	-- ends up without one. Otherwise one core is pinned before decor is built. With the Probe
	-- disabled none of this runs and the world is unchanged.
	local campRingStarterCore: DecorClusterCandidate? = nil
	local campRingNaturalCores: { DecorClusterCandidate }? = nil
	if hasEnabledCampRingPOI() then
		local search =
			newCampRingSearch(worldSeed, options.center, formations, routes, pois, decorExclusionResources, checkpoint)
		local function placeAround(reserved: { DecorClusterCandidate }): boolean
			return placeCampRingPOIs(
				worldSeed,
				options.center,
				options.assetsByPOIId,
				raidDirections,
				routes,
				formations,
				pois,
				decorExclusionResources,
				protectedResourceSockets,
				baseSampler,
				placementSampler,
				reserved,
				search
			) == nil
		end
		local cores = buildCampRingStarterCores(
			worldSeed,
			options.center,
			formations,
			routes,
			pois,
			decorClearancePoints,
			placementSampler,
			checkpoint,
			false
		)
		local plan, core = CrashedProbePlacement.PlanStarterCore(cores, placeAround, function()
			return buildCampRingStarterCores(
				worldSeed,
				options.center,
				formations,
				routes,
				pois,
				decorClearancePoints,
				placementSampler,
				checkpoint,
				true
			)[1]
		end, function()
			removeCampRingPOIs(pois)
		end)
		observeCampRing("Plan", plan)
		observeCampRing("AllocationChecks", tostring(search.confirmer.getChecks()))
		if plan == "Natural" then
			campRingNaturalCores = cores
		elseif plan == "Repair" then
			local reservation = pinStarterCoreByRepair()
			local failure = placeCampRingPOIs(
				worldSeed,
				options.center,
				options.assetsByPOIId,
				raidDirections,
				routes,
				formations,
				pois,
				maximumAllocation.resources,
				protectedResourceSockets,
				baseSampler,
				placementSampler,
				{ reservation },
				newCampRingSearch(
					worldSeed,
					options.center,
					formations,
					routes,
					pois,
					maximumAllocation.resources,
					checkpoint
				)
			)
			if failure ~= nil then
				error(`[WorldManifestBuilderV3] {failure}`, 2)
			end
			campRingStarterCore = reservation
		else
			campRingStarterCore = trimCampRingCoreToSites(core :: DecorClusterCandidate, pois)
		end
	end
	checkpoint()
	local decorationClusters = buildDecorationClusters(
		worldSeed,
		options.center,
		sectors,
		formations,
		routes,
		pois,
		decorClearancePoints,
		placementSampler,
		options.coverageRepairObserver,
		campRingStarterCore,
		campRingStarterCore ~= nil
	)
	observeCampRing("DecorBuild", nil)
	if campRingNaturalCores ~= nil and not hasStarterRockCore(decorationClusters) then
		-- Decor built around the Probe chose no complete core; every core in the list was kept
		-- clear of the Probe, so pin the first.
		campRingStarterCore = trimCampRingCoreToSites(campRingNaturalCores[1], pois)
		for _, formation in formations do
			formation.surfaceDecorOmission = nil
			formation.decorationSockets = {}
		end
		decorationClusters = buildDecorationClusters(
			worldSeed,
			options.center,
			sectors,
			formations,
			routes,
			pois,
			decorClearancePoints,
			placementSampler,
			options.coverageRepairObserver,
			campRingStarterCore,
			true
		)
		observeCampRing("DecorBuild", "NaturalLostCore")
	end
	if campRingStarterCore ~= nil and not hasStarterRockCore(decorationClusters) then
		error(`[WorldManifestBuilderV3] Seed {worldSeed} lost its pinned starter rock core`, 2)
	end
	if not hasStarterRockCore(decorationClusters) then
		-- Preserve established layouts; only a bare starter region redoes final ore
		-- placement around an exact, pinned physical core.
		local reservation = pinStarterCoreByRepair()
		for _, formation in formations do
			formation.surfaceDecorOmission = nil
			formation.decorationSockets = {}
		end
		decorationClusters = buildDecorationClusters(
			worldSeed,
			options.center,
			sectors,
			formations,
			routes,
			pois,
			decorClearancePoints,
			placementSampler,
			options.coverageRepairObserver,
			reservation
		)
	end
	checkpoint()
	manifestWithPOIs.decorationClusters = decorationClusters
	local finalSampler = TerrainHeightmap.new(manifestWithPOIs, true)
	validateProtectedResourceSocketsAfterDecor(
		protectedResourceSockets,
		options.center,
		routes,
		pois,
		baseSampler,
		finalSampler
	)
	local caves = buildCaves(options.center, formations, routes, pois, options.assetsByPOIId, finalSampler)
	checkpoint()
	local resources = buildChamberResources(worldSeed, surfaceResources, caves)
	table.insert(decorationClusters, buildChamberDecorationCluster(options.center, caves))
	local oreRegions = buildLegacyOreRegions(worldSeed, options.center, pois, options.assetsByPOIId)
	local outcrops = OutcropManifestBuilder.Build(
		worldSeed,
		options.center,
		finalSampler,
		pois,
		maximumAllocation.resources,
		routes,
		decorationClusters
	)
	local subsystemSeeds = {
		TerrainRegional = SeedUtil.DeriveSeed(worldSeed, "Terrain:Regional"),
		TerrainBroad = SeedUtil.DeriveSeed(worldSeed, "Terrain:Broad"),
		TerrainDetail = SeedUtil.DeriveSeed(worldSeed, "Terrain:Detail"),
		Formations = SeedUtil.DeriveSeed(worldSeed, "Formations"),
		RaidRoutes = SeedUtil.DeriveSeed(worldSeed, "RaidRoutes"),
		Resources = SeedUtil.DeriveSeed(worldSeed, "ResourceAllocator"),
		Decor = SeedUtil.DeriveSeed(worldSeed, "WorldDecor"),
		Caves = SeedUtil.DeriveSeed(worldSeed, "Subsurface"),
		POIs = SeedUtil.DeriveSeed(worldSeed, "POIs"),
	}
	local digestPayload = {
		worldSeed = worldSeed,
		generationVersion = MAP.GENERATION_VERSION,
		assetSetVersion = MAP.ASSET_SET_VERSION,
		center = options.center,
		partySize = partySize,
		partySizeTier = resourceDemand.partySizeTier,
		subsystemSeeds = subsystemSeeds,
		sectors = sectors,
		raidDirections = raidDirections,
		raidRoutes = routes,
		formations = formations,
		terrainFeatures = terrainFeatures,
		pois = pois,
		resources = resources,
		resourceDemand = resourceDemand,
		decorationClusters = decorationClusters,
		caves = caves,
		oreRegions = oreRegions,
		outcrops = outcrops,
	}
	local digest = SeedUtil.MakeDigest({
		"WorldManifest",
		tostring(worldSeed),
		tostring(MAP.GENERATION_VERSION),
		tostring(partySize),
		resourceDemand.partySizeTier,
		canonicalEncode(digestPayload),
	})
	checkpoint()
	local manifest: WorldManifest = {
		worldSeed = worldSeed,
		generationVersion = MAP.GENERATION_VERSION,
		assetSetVersion = MAP.ASSET_SET_VERSION,
		center = options.center,
		partySize = partySize,
		partySizeTier = resourceDemand.partySizeTier,
		subsystemSeeds = subsystemSeeds,
		sectors = sectors,
		raidDirections = raidDirections,
		raidRoutes = routes,
		digest = digest,
		formations = formations,
		terrainFeatures = terrainFeatures,
		pois = pois,
		resources = resources,
		resourceDemand = resourceDemand,
		decorationClusters = decorationClusters,
		caves = caves,
		oreRegions = oreRegions,
		outcrops = outcrops,
	}
	deepFreeze(manifest, {})
	return manifest
end

function WorldManifestBuilderV3.GetRequiredCoverageMaximumSurfacePartsForTest(): number
	return REQUIRED_COVERAGE_MAXIMUM_SURFACE_PARTS
end

function WorldManifestBuilderV3.CanFitRequiredCoveragePartBudgetForTest(
	estimatedParts: number,
	additionalParts: number
): boolean
	return canFitRequiredCoveragePartBudget(estimatedParts, additionalParts)
end

function WorldManifestBuilderV3.ShouldContinueDecorationDensityFillForTest(
	estimatedParts: number,
	hasSafeCandidate: boolean
): boolean
	return shouldContinueDecorationDensityFill(estimatedParts, hasSafeCandidate)
end

function WorldManifestBuilderV3.IsPostCoverageFormationEligibleForTest(formation: PostCoverageFormationState?): boolean
	return isPostCoverageFormationEligible(formation)
end

return table.freeze(WorldManifestBuilderV3)
