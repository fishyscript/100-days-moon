--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)

-- These checks describe the Terrain sampler, so they pin Terrain mode whatever GROUND_MODE ships
-- (docs/specs/flat-ground.md); the flat ground has its own tests.
local function inTerrainMode<T>(run: () -> T): T
	TerrainHeightmap.SetGroundModeOverrideForTests("Terrain")
	local ok, result = xpcall(run, debug.traceback)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(result, 0)
	end
	return result
end

type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest

export type TestReport = {
	seed: number,
	fixedCoordinatesTested: number,
	randomCoordinatesTested: number,
	parityChecks: number,
	baseCacheChecks: number,
	materialBlendChecks: number,
	dualBlendChecks: number,
	routeOrderChecks: number,
	deepCraterMaximumSlopeDegrees: number,
	ridgeAsymmetryMaximumSlopeDegrees: number,
	benchmarkCoordinates: number,
	indexedSeconds: number,
	fullScanSeconds: number,
	speedupRatio: number,
}

local TerrainHeightmapParityTests = {}

local MAP = GameConfig.MAP_GENERATION
local TERRAIN = MAP.TERRAIN
local CANONICAL_SEED = 104729
local RANDOM_COORDINATE_COUNT = 2_048
local BENCHMARK_GRID_STEP_STUDS = 32
local EPSILON = 1e-12
local BOUNDARY_EPSILON = 1e-6

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[TerrainHeightmapParityTests] {message}`, 3)
	end
end

local function makeFormation(index: number, random: Random): any
	local archetypes = {
		"ImpactCrater",
		"BrokenRidge",
		"FractureTrench",
		"DarkBasin",
		"CrimsonAnomaly",
	}
	local angle = (index - 1) * math.pi * 2 / 45 + random:NextNumber(-0.04, 0.04)
	local distance = 100 + (index % 9) * 100 + random:NextNumber(-24, 24)
	local scaleClass = if index <= 8 then "Major" else "Medium"
	return {
		id = `ParityFormation_{index}`,
		archetype = archetypes[(index - 1) % #archetypes + 1],
		scaleClass = scaleClass,
		x = math.cos(angle) * distance,
		z = math.sin(angle) * distance,
		yawRadians = angle + random:NextNumber(-1.2, 1.2),
		radius = random:NextNumber(32, if scaleClass == "Major" then 128 else 76),
		length = random:NextNumber(70, if scaleClass == "Major" then 270 else 150),
		width = random:NextNumber(30, if scaleClass == "Major" then 110 else 70),
		depth = random:NextNumber(4, 18),
		height = random:NextNumber(5, 24),
		rimHeight = random:NextNumber(1, 7),
		revealLevel = math.clamp(math.ceil(distance / 205), 1, 5),
		sectorId = `Sector_{(index - 1) % 12 + 1}`,
		parentFormationId = nil,
		profileVariant = "Parity",
		profileParameters = {
			rimBlendRatio = random:NextNumber(0.2, 0.42),
			rimBreakAngleRadians = angle + math.pi,
			rimBreakWidthRadians = random:NextNumber(0.18, 0.4),
			centralUpliftRadiusRatio = random:NextNumber(0.12, 0.23),
			centralUpliftHeightStuds = random:NextNumber(1, 6),
			slopeAsymmetry = random:NextNumber(0.08, 0.28),
		},
		materialFamily = if index % 7 == 0
			then "AlteredCrimson"
			elseif index % 3 == 0 then "DarkBasalt"
			else "PaleEjecta",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
end

local function makeRoutes(): { any }
	local routes = {}
	for routeIndex = 1, 6 do
		local angle = (routeIndex - 1) * math.pi * 2 / 6
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		local points = {}
		for pointIndex = 1, 7 do
			local progress = (pointIndex - 1) / 6
			local along = progress * 1_040
			local lateral = math.sin(progress * math.pi * 2 + routeIndex) * 12
			local point = direction * along + perpendicular * lateral
			table.insert(points, {
				x = point.X,
				z = point.Y,
				targetY = TERRAIN.BASE_SURFACE_Y + math.sin(progress * math.pi) * 2,
			})
		end
		table.insert(routes, {
			id = `ParityRoute_{routeIndex}`,
			directionIndex = routeIndex,
			revealLevel = 5,
			widthStuds = MAP.PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS,
			points = points,
			maximumSlopeDegrees = TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES,
			slopeValidated = true,
			obstructionStatus = "Parity",
		})
	end
	return routes
end

local function makeManifest(): WorldManifest
	local random = SeedUtil.NewRandom(CANONICAL_SEED, "TerrainHeightmapParityTests:Manifest")
	local formations = table.create(45)
	for index = 1, 45 do
		table.insert(formations, makeFormation(index, random))
	end
	local raidDirections = table.create(6)
	for index = 1, 6 do
		local angle = (index - 1) * math.pi * 2 / 6
		table.insert(raidDirections, Vector2.new(math.cos(angle), math.sin(angle)))
	end
	local craterletPlacements = table.create(12)
	for index = 1, 12 do
		local angle = (index - 1) * math.pi * 2 / 12 + 0.13
		local distance = 140 + index * 63
		table.insert(craterletPlacements, {
			placementMode = "Surface",
			x = math.cos(angle) * distance,
			z = math.sin(angle) * distance,
			yawRadians = angle,
			scale = 0.7 + (index % 4) * 0.2,
			variantIndex = (index - 1) % 3 + 1,
		})
	end
	return (
		{
			worldSeed = CANONICAL_SEED,
			center = Vector2.zero,
			formations = formations,
			terrainFeatures = {},
			raidDirections = raidDirections,
			raidRoutes = makeRoutes(),
			decorationClusters = {
				{
					id = "ParityCraterlets",
					assetFamily = "Craterlets",
					formationId = nil,
					caveId = nil,
					revealLevel = 5,
					sectorId = "Sector_1",
					collisionClass = "None",
					placements = craterletPlacements,
				},
			},
			pois = {
				{
					instanceId = "ParityPOI_1",
					x = 216,
					z = 188,
					yawRadians = 0.31,
					footprintSize = Vector2.new(60, 42),
				},
				{
					instanceId = "ParityPOI_2",
					x = -402,
					z = 274,
					yawRadians = -0.72,
					footprintSize = Vector2.new(84, 58),
				},
				{
					instanceId = "ParityPOI_3",
					x = 526,
					z = -318,
					yawRadians = 1.21,
					footprintSize = Vector2.new(72, 72),
				},
				{
					instanceId = "ParityPOI_4",
					x = -716,
					z = -480,
					yawRadians = 2.04,
					footprintSize = Vector2.new(96, 64),
				},
			},
		} :: any
	) :: WorldManifest
end

local function compareCoordinate(indexed: Sampler, fullScan: Sampler, point: Vector2): number
	local indexedHeight = indexed:GetSurfaceHeight(point.X, point.Y)
	local fullScanHeight = fullScan:GetSurfaceHeight(point.X, point.Y)
	expect(indexedHeight == fullScanHeight, `height mismatch at ({point.X}, {point.Y})`)
	expect(
		indexed:GetMaterial(point.X, point.Y) == fullScan:GetMaterial(point.X, point.Y),
		`material mismatch at ({point.X}, {point.Y})`
	)
	local indexedNormal = indexed:GetSurfaceNormal(point.X, point.Y)
	local fullScanNormal = fullScan:GetSurfaceNormal(point.X, point.Y)
	expect(indexedNormal == fullScanNormal, `normal mismatch at ({point.X}, {point.Y})`)
	expect(
		indexed:GetSlopeDegrees(point.X, point.Y) == fullScan:GetSlopeDegrees(point.X, point.Y),
		`slope mismatch at ({point.X}, {point.Y})`
	)
	return 4
end

local function benchmark(sampler: Sampler, coordinates: { Vector2 }): (number, number)
	local startedAt = os.clock()
	local checksum = 0
	for _, point in coordinates do
		checksum += sampler:GetSurfaceHeight(point.X, point.Y) or 0
		checksum += sampler:GetMaterial(point.X, point.Y).Value
	end
	local elapsed = os.clock() - startedAt
	expect(checksum == checksum and math.abs(checksum) < math.huge, "benchmark checksum is invalid")
	return elapsed, checksum
end

local function smoothstep(value: number): number
	local clamped = math.clamp(value, 0, 1)
	return clamped * clamped * (3 - 2 * clamped)
end

local function makeStraightRoute(id: string, z: number, targetY: number): any
	return {
		id = id,
		directionIndex = 1,
		revealLevel = 1,
		widthStuds = MAP.PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS,
		points = {
			{ x = 0, z = z, targetY = targetY },
			{ x = 1_040, z = z, targetY = targetY },
		},
		maximumSlopeDegrees = TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES,
		slopeValidated = true,
		obstructionStatus = "Clear",
	}
end

local function makeSyntheticManifest(formations: { any }, routes: { any }): WorldManifest
	return (
		{
			worldSeed = CANONICAL_SEED,
			center = Vector2.zero,
			formations = formations,
			terrainFeatures = {},
			raidDirections = {},
			raidRoutes = routes,
			decorationClusters = {},
			pois = {},
		} :: any
	) :: WorldManifest
end

local function validateDualRouteBlend(): number
	local route = makeStraightRoute("DualBlendRoute", 0, TERRAIN.BASE_SURFACE_Y)
	local formation = {
		id = "DualBlendRidge",
		archetype = "BrokenRidge",
		scaleClass = "Major",
		x = 420,
		z = 0,
		yawRadians = 0,
		radius = 180,
		length = 300,
		width = 200,
		depth = 0,
		height = 24,
		rimHeight = 0,
		revealLevel = 3,
		sectorId = "Sector_1",
		parentFormationId = nil,
		profileVariant = "Ridge",
		profileParameters = { slopeAsymmetry = 0 },
		materialFamily = "DarkBasalt",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
	local routeBase = TerrainHeightmap.new(makeSyntheticManifest({}, { route }), false)
	local routeFormation = TerrainHeightmap.new(makeSyntheticManifest({ formation }, { route }), false)
	local plainBase = TerrainHeightmap.new(makeSyntheticManifest({}, {}), false)
	local plainFormation = TerrainHeightmap.new(makeSyntheticManifest({ formation }, {}), false)
	local coreHalfWidth = route.widthStuds * 0.5
		+ MAP.PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
		+ TERRAIN.VOXEL_RESOLUTION_STUDS
	local checks = 0
	for _, distanceFromCore in
		{
			0,
			MAP.PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS * 0.5,
			MAP.PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS,
			MAP.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS * 0.5,
			MAP.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS,
		}
	do
		local z = coreHalfWidth + distanceFromCore
		local baseHeight = plainBase:GetSurfaceHeight(formation.x, z) :: number
		local fullFormationHeight = plainFormation:GetSurfaceHeight(formation.x, z) :: number
		local actualRouteBaseHeight = routeBase:GetSurfaceHeight(formation.x, z) :: number
		local actualRouteFormationHeight = routeFormation:GetSurfaceHeight(formation.x, z) :: number
		local targetWeight = 1 - smoothstep(distanceFromCore / MAP.PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS)
		local formationWeight = smoothstep(distanceFromCore / MAP.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS)
		local expectedRouteBaseHeight = baseHeight + (TERRAIN.BASE_SURFACE_Y - baseHeight) * targetWeight
		local expectedRouteFormationHeight = expectedRouteBaseHeight
			+ (fullFormationHeight - baseHeight) * formationWeight
		expect(
			math.abs(actualRouteBaseHeight - expectedRouteBaseHeight) <= 1e-9,
			`route-target blend mismatch {distanceFromCore} studs outside the core`
		)
		expect(
			math.abs(actualRouteFormationHeight - expectedRouteFormationHeight) <= 1e-9,
			`formation blend mismatch {distanceFromCore} studs outside the core`
		)
		checks += 2
	end
	return checks
end

local function validateRouteTargetOrderIndependence(): number
	local lowerRoute = makeStraightRoute("A_LowerTarget", -20, 20)
	local upperRoute = makeStraightRoute("B_UpperTarget", 20, 40)
	local firstOrder = TerrainHeightmap.new(makeSyntheticManifest({}, { lowerRoute, upperRoute }), false)
	local reverseOrder = TerrainHeightmap.new(makeSyntheticManifest({}, { upperRoute, lowerRoute }), false)
	local firstHeight = firstOrder:GetSurfaceHeight(420, 0) :: number
	local reverseHeight = reverseOrder:GetSurfaceHeight(420, 0) :: number
	expect(math.abs(firstHeight - 30) <= 1e-9, "overlapping route targets were not weight-averaged")
	expect(math.abs(reverseHeight - firstHeight) <= 1e-9, "overlapping route target changed with manifest order")
	return 2
end

local function validateDeepCraterRouteTransition(): number
	local route = makeStraightRoute("DeepCraterRoute", 0, TERRAIN.BASE_SURFACE_Y)
	local crater = {
		id = "DeepCraterTransition",
		archetype = "ImpactCrater",
		scaleClass = "Major",
		x = 420,
		z = 64,
		yawRadians = 0,
		radius = 220,
		length = 0,
		width = 0,
		depth = 32,
		height = 0,
		rimHeight = 0,
		revealLevel = 3,
		sectorId = "Sector_1",
		parentFormationId = nil,
		profileVariant = "Crater",
		profileParameters = { rimBlendRatio = TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO },
		materialFamily = "PaleEjecta",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
	local sampler = TerrainHeightmap.new(makeSyntheticManifest({ crater }, { route }), false)
	local coreHalfWidth = route.widthStuds * 0.5
		+ MAP.PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
		+ TERRAIN.VOXEL_RESOLUTION_STUDS
	local maximumSlope = 0
	for x = crater.x - 40, crater.x + 40, 8 do
		for z = coreHalfWidth, coreHalfWidth + MAP.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS, 2 do
			maximumSlope = math.max(maximumSlope, sampler:GetSlopeDegrees(x, z))
		end
	end
	expect(
		maximumSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES,
		`deep crater route transition slope {maximumSlope} exceeds {TERRAIN.MAX_GENERAL_SLOPE_DEGREES}`
	)
	return maximumSlope
end

local function validateRidgeAsymmetryTransition(): number
	local ridge = {
		id = "AsymmetricRidgeTransition",
		archetype = "BrokenRidge",
		scaleClass = "Major",
		x = 420,
		z = 0,
		yawRadians = 0,
		radius = 180,
		length = 300,
		width = 200,
		depth = 0,
		height = 24,
		rimHeight = 0,
		revealLevel = 3,
		sectorId = "Sector_1",
		parentFormationId = nil,
		profileVariant = "Ridge",
		profileParameters = { slopeAsymmetry = 0.28 },
		materialFamily = "DarkBasalt",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
	local sampler = TerrainHeightmap.new(makeSyntheticManifest({ ridge }, {}), false)
	local maximumSlope = 0
	for z = -8, 8, 4 do
		maximumSlope = math.max(maximumSlope, sampler:GetSlopeDegrees(ridge.x, z))
	end
	expect(
		maximumSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES,
		`ridge asymmetry center slope {maximumSlope} exceeds {TERRAIN.MAX_GENERAL_SLOPE_DEGREES}`
	)
	return maximumSlope
end

local function validateMaterialBlendFootprint(): number
	local ridge = {
		id = "MaterialBlendRidge",
		archetype = "BrokenRidge",
		scaleClass = "Medium",
		x = 420,
		z = 0,
		yawRadians = 0,
		radius = 1,
		length = 160,
		width = 80,
		depth = 0,
		height = 12,
		rimHeight = 0,
		revealLevel = 3,
		sectorId = "Sector_1",
		parentFormationId = nil,
		profileVariant = "Ridge",
		profileParameters = { slopeAsymmetry = 0 },
		materialFamily = "DarkBasalt",
		resourceSockets = {},
		decorationSockets = {},
		poiSockets = {},
		navigationTags = {},
	}
	local manifest = makeSyntheticManifest({ ridge }, {})
	local indexed = TerrainHeightmap.new(manifest, false)
	local fullScan = TerrainHeightmap.new(manifest, false, false)
	local checks = 0

	expect(indexed:GetMaterial(ridge.x, ridge.z) == TERRAIN.DARK_MATERIAL, "ridge center lost its material")
	checks += 1

	-- This point sits inside the old oriented rectangle but outside the new
	-- tapered footprint. It guards against square material islands returning.
	local oldRectangleCorner = Vector2.new(ridge.x + ridge.length * 0.45, ridge.z + ridge.width * 0.45)
	expect(
		indexed:GetMaterial(oldRectangleCorner.X, oldRectangleCorner.Y) == TERRAIN.PRIMARY_MATERIAL,
		"ridge material still paints the corner of its oriented rectangle"
	)
	checks += 1

	for offset = -12, 12, 4 do
		local point = Vector2.new(ridge.x + ridge.length * 0.5 + offset, ridge.z)
		expect(
			indexed:GetMaterial(point.X, point.Y) == fullScan:GetMaterial(point.X, point.Y),
			`material blend spatial-index mismatch at offset {offset}`
		)
		checks += 1
	end
	return checks
end

local function runTerrainChecks(): TestReport
	local manifest = makeManifest()
	local indexed = TerrainHeightmap.new(manifest, true)
	local fullScan = TerrainHeightmap.new(manifest, true, false)
	local stampedBase = TerrainHeightmap.new(manifest, false)
	local withoutTerrainStamps = TerrainHeightmap.new(manifest, false, nil, false)
	local stampExclusionChangedHeight = false
	for _, craterlet in manifest.decorationClusters[1].placements do
		local stampedHeight = stampedBase:GetSurfaceHeight(craterlet.x, craterlet.z)
		local unstampedHeight = withoutTerrainStamps:GetSurfaceHeight(craterlet.x, craterlet.z)
		if stampedHeight ~= nil and unstampedHeight ~= nil and math.abs(stampedHeight - unstampedHeight) > EPSILON then
			stampExclusionChangedHeight = true
			break
		end
	end
	expect(
		stampExclusionChangedHeight,
		"Terrain-stamp exclusion sampler did not remove any synthetic Craterlet height contribution"
	)
	local fixedCoordinates = {
		Vector2.zero,
		Vector2.new(TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS, 0),
		Vector2.new(TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS, 0),
		Vector2.new(-128 - EPSILON, 128 + EPSILON),
		Vector2.new(-128, 128),
		Vector2.new(-128 + EPSILON, 128 - EPSILON),
		Vector2.new(216, 188),
		Vector2.new(-402, 274),
		Vector2.new(1_024, 0),
		Vector2.new(1_088, 0),
		Vector2.new(1_088 + EPSILON, 0),
	}
	local firstRoute = manifest.raidRoutes[1]
	local first = Vector2.new(firstRoute.points[1].x, firstRoute.points[1].z)
	local second = Vector2.new(firstRoute.points[2].x, firstRoute.points[2].z)
	local midpoint = (first + second) * 0.5
	local direction = (second - first).Unit
	local perpendicular = Vector2.new(-direction.Y, direction.X)
	local coreHalfWidth = firstRoute.widthStuds * 0.5
		+ MAP.PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS
		+ TERRAIN.VOXEL_RESOLUTION_STUDS
	for _, supportRadius in
		{
			coreHalfWidth + MAP.PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS,
			coreHalfWidth + MAP.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS,
		}
	do
		for _, offset in { -BOUNDARY_EPSILON, 0, BOUNDARY_EPSILON } do
			table.insert(fixedCoordinates, midpoint + perpendicular * (supportRadius + offset))
		end
	end
	local parityChecks = 0
	for _, point in fixedCoordinates do
		parityChecks += compareCoordinate(indexed, fullScan, point)
	end

	local random = SeedUtil.NewRandom(CANONICAL_SEED, "TerrainHeightmapParityTests:Coordinates")
	for _ = 1, RANDOM_COORDINATE_COUNT do
		local point = Vector2.new(random:NextNumber(-1_100, 1_100), random:NextNumber(-1_100, 1_100))
		parityChecks += compareCoordinate(indexed, fullScan, point)
	end

	-- The shared base-terrain session (map generation) must not change a single height. The
	-- first sampler in a session computes and stores each point and the second reads it back.
	-- Samplers that share the routes table but not the seed, centre or index mode get their own
	-- entries, and a sampler whose manifest swapped its routes stays out of the cache.
	local cacheCoordinates = table.clone(fixedCoordinates)
	local cacheRandom = SeedUtil.NewRandom(CANONICAL_SEED, "TerrainHeightmapParityTests:BaseCache")
	for _ = 1, RANDOM_COORDINATE_COUNT do
		table.insert(
			cacheCoordinates,
			Vector2.new(cacheRandom:NextNumber(-1_100, 1_100), cacheRandom:NextNumber(-1_100, 1_100))
		)
	end
	local function manifestWith(changes: { [string]: any }): WorldManifest
		local copy = table.clone(manifest :: any)
		for key, value in changes do
			copy[key] = value
		end
		return copy :: WorldManifest
	end
	local cacheCases: { { name: string, manifest: WorldManifest, fullScan: boolean } } = {
		{ name = "first sampler", manifest = manifest, fullScan = false },
		{ name = "second sampler", manifest = manifest, fullScan = false },
		{ name = "another seed", manifest = manifestWith({ worldSeed = CANONICAL_SEED + 1 }), fullScan = false },
		{ name = "another centre", manifest = manifestWith({ center = Vector2.new(37.5, -12.25) }), fullScan = false },
		{ name = "full scan", manifest = manifest, fullScan = true },
	}
	local function newCacheSampler(case: { manifest: WorldManifest, fullScan: boolean }): Sampler
		return TerrainHeightmap.new(case.manifest, true, if case.fullScan then false else nil)
	end
	local function heightsOf(sampler: Sampler): { number | false }
		local heights: { number | false } = {}
		for index, point in cacheCoordinates do
			heights[index] = sampler:GetSurfaceHeight(point.X, point.Y) or false
		end
		return heights
	end
	local baseCacheChecks = 0
	local function expectHeights(sampler: Sampler, expected: { number | false }, label: string)
		for index, point in cacheCoordinates do
			expect(
				(sampler:GetSurfaceHeight(point.X, point.Y) or false) == expected[index],
				`{label} changed the height at {point}`
			)
			baseCacheChecks += 1
		end
	end
	local uncachedHeights: { { number | false } } = {}
	for index, case in cacheCases do
		uncachedHeights[index] = heightsOf(newCacheSampler(case))
	end
	local swappedManifest: any = manifestWith({})
	local swappedSampler = TerrainHeightmap.new(swappedManifest, true)
	swappedManifest.raidRoutes = table.clone((manifest :: any).raidRoutes)

	local cachedSamplers: { any } = {}
	TerrainHeightmap.BeginBaseCache()
	local ok, failure = pcall(function()
		for index, case in cacheCases do
			local sampler = newCacheSampler(case)
			cachedSamplers[index] = sampler
			expectHeights(sampler, uncachedHeights[index], `base-terrain cache ({case.name})`)
		end
		local shared = cachedSamplers[1].baseColumns
		expect(shared ~= nil and next(shared) ~= nil, "a sampler in a base-terrain session cached nothing")
		expect(rawequal(cachedSamplers[2].baseColumns, shared), "samplers with the same inputs don't share a cache")
		for index = 3, #cacheCases do
			local columns = cachedSamplers[index].baseColumns
			expect(
				columns ~= nil and not rawequal(columns, shared),
				`a sampler with {cacheCases[index].name} shares the first sampler's cache`
			)
		end
		expectHeights(swappedSampler, uncachedHeights[1], "base-terrain cache (swapped routes)")
		expect((swappedSampler :: any).baseColumns == nil, "a sampler whose routes were swapped used the cache")
	end)
	local sharedColumns = cachedSamplers[1] and cachedSamplers[1].baseColumns
	TerrainHeightmap.EndBaseCache()
	if not ok then
		error(failure, 0)
	end
	-- Closing the session empties it, even for samplers that are never sampled again.
	expect(sharedColumns ~= nil and next(sharedColumns) == nil, "closing the base-terrain session kept its entries")
	expectHeights(cachedSamplers[1], uncachedHeights[1], "a closed base-terrain session")
	expect(cachedSamplers[1].baseColumns == nil, "a sampler kept its cache after the session closed")

	local benchmarkCoordinates = {}
	for x = -1_024, 1_024, BENCHMARK_GRID_STEP_STUDS do
		for z = -1_024, 1_024, BENCHMARK_GRID_STEP_STUDS do
			table.insert(benchmarkCoordinates, Vector2.new(x, z))
		end
	end
	local indexedSeconds, indexedChecksum = benchmark(indexed, benchmarkCoordinates)
	local fullScanSeconds, fullScanChecksum = benchmark(fullScan, benchmarkCoordinates)
	expect(indexedChecksum == fullScanChecksum, "benchmark checksums differ")
	local report: TestReport = table.freeze({
		seed = CANONICAL_SEED,
		fixedCoordinatesTested = #fixedCoordinates,
		randomCoordinatesTested = RANDOM_COORDINATE_COUNT,
		parityChecks = parityChecks,
		baseCacheChecks = baseCacheChecks,
		materialBlendChecks = validateMaterialBlendFootprint(),
		dualBlendChecks = validateDualRouteBlend(),
		routeOrderChecks = validateRouteTargetOrderIndependence(),
		deepCraterMaximumSlopeDegrees = validateDeepCraterRouteTransition(),
		ridgeAsymmetryMaximumSlopeDegrees = validateRidgeAsymmetryTransition(),
		benchmarkCoordinates = #benchmarkCoordinates,
		indexedSeconds = indexedSeconds,
		fullScanSeconds = fullScanSeconds,
		speedupRatio = fullScanSeconds / math.max(indexedSeconds, EPSILON),
	})
	print(
		`[TerrainHeightmapParityTests] Passed {report.parityChecks} exact parity and {report.dualBlendChecks} dual-blend checks at seed {report.seed}; {report.benchmarkCoordinates} height/material benchmark coordinates took {string.format(
			"%.4f",
			report.indexedSeconds
		)}s indexed vs {string.format("%.4f", report.fullScanSeconds)}s full scan ({string.format(
			"%.2f",
			report.speedupRatio
		)}x)`
	)
	return report
end

function TerrainHeightmapParityTests.Run(): TestReport
	return inTerrainMode(runTerrainChecks)
end

return table.freeze(TerrainHeightmapParityTests)
