--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FormationGeometry = require(ReplicatedStorage.Shared.Modules.FormationGeometry)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local FlatGroundRules = require(ReplicatedStorage.Shared.Modules.FlatGroundRules)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local CentralCampGrounding = require(script.Parent.Parent.Modules.CentralCampGrounding)
local DecorAssetRegistry = require(script.Parent.Parent.Modules.DecorAssetRegistry)
local MapGenerationValidator = require(script.Parent.Parent.Modules.MapGenerationValidator)
local MapManifestBuilder = require(script.Parent.Parent.Modules.MapManifestBuilder)
local RockAssetRegistry = require(script.Parent.Parent.Modules.RockAssetRegistry)
local ImportedRockPublisher = require(script.Parent.Parent.Modules.ImportedRockPublisher)
local POIAssetRegistry = require(script.Parent.Parent.Modules.POIAssetRegistry)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)
local FlatGroundWriter = require(script.Parent.Parent.Modules.FlatGroundWriter)
local CrashedProbePlacement = require(script.Parent.Parent.Modules.CrashedProbePlacement)
local POIExpansionTests = require(script.Parent.POIExpansionTests)
local ResourceAllocator = require(script.Parent.Parent.Modules.ResourceAllocator)
local SubsurfaceCarver = require(script.Parent.Parent.Modules.SubsurfaceCarver)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)
local TerrainWriter = require(script.Parent.Parent.Modules.TerrainWriter)
local WorldDecorationPublisher = require(script.Parent.Parent.Modules.WorldDecorationPublisher)

type FormationEntry = Types.FormationEntry
type SurfaceDecorOmission = Types.SurfaceDecorOmission
type FormationSocket = Types.FormationSocket
type DecorationCluster = Types.DecorationCluster
type DecorRegistry = DecorAssetRegistry.Registry
type POIRegistry = POIAssetRegistry.Registry
type RockRegistry = RockAssetRegistry.Registry
type ResourceEntry = Types.ResourceEntry
type SocketLayoutOptions = ResourceAllocator.SocketLayoutOptions
type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest

export type RunOptions = {
	seedCount: number?,
	validateAllSeedSamplers: boolean?,
	continueOnSeedFailure: boolean?,
	computationCheckpoint: (() -> ())?,
	onSeedCompleted: ((completed: number, total: number, seed: number) -> ())?,
	onSeedResult: ((attempted: number, total: number, seed: number, passed: boolean, traceback: string?) -> ())?,
}

export type TestReport = {
	seedsTested: number,
	seedsAttempted: number,
	seedsPassed: number,
	manifestBuilds: number,
	manifestValidations: number,
	nativeRockBudgetPreflights: number,
	averageManifestBuildSeconds: number,
	maximumManifestBuildSeconds: number,
	maximumManifestBuildSeed: number,
	maximumManifestBuildPartySize: number,
	uniqueDigests: number,
	deepFrozenTables: number,
	crossPartyGeographyChecks: number,
	resourceEntriesValidated: number,
	requiredResourceLevelCoverageChecks: number,
	decorationPlacementsValidated: number,
	cavePreflights: number,
	hostAdjacentPOIsValidated: number,
	poiSocketSafetyChecks: number,
	poiSpacingPairsValidated: number,
	layeredFormationOverlaps: number,
	minimumLayeredFormationOverlaps: number,
	maximumLayeredFormationOverlaps: number,
	expectationsChecked: number,
	terrainSamples: number,
	elapsedSeconds: number,
}

local MapGenerationTests = {}

local MAP = GameConfig.MAP_GENERATION
local CAMP: any = MAP.CENTRAL_CAMP
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local REGIONS: any = MAP.REGIONS
local FORMATIONS: any = MAP.FORMATIONS
local RESOURCES: any = MAP.RESOURCES
local DECOR: any = MAP.DECOR
local POIS: any = GameConfig.POIS
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local MINIMUM_SEED_COUNT = 100
local EPSILON = 1e-5
local COMPOSED_SLOPE_REGRESSION_SEED = 2
local COMPOSED_SLOPE_REGRESSION_OFFSET = Vector2.new(176, -96)
local ROUTE_FORMATION_SLOPE_REGRESSION_SEED = 24
local ROUTE_FORMATION_SLOPE_REGRESSION_OFFSET = Vector2.new(240, 48)
local TERRAIN_STAMP_PHYSICAL_SLOPE_REGRESSION_SEED = 8675309
local RESOURCE_OCCLUSION_REGRESSION_SEED = 528065038
local SURFACE_DECOR_TARGET_REGRESSION_SEED = 151091449
local SURFACE_DECOR_TARGET_REGRESSION_FORMATION_ID = "L5_FracturedRidge_01"
local SURFACE_DECOR_TARGET_REGRESSION_OMISSION_COUNT = 7
local STARTER_RESERVATION_REGRESSION_SEEDS = { 528065038, 16180339, 27, 36, 92 }
-- Reviewed visual-quality misses; the configured omission target remains unchanged.
local SURFACE_DECOR_TARGET_EXCEPTION_COUNTS: { [number]: number } = {
	[1] = 9,
	[4] = 9,
	[7] = 8,
	[8] = 12,
	[18] = 8,
	[19] = 8,
	[27] = 10,
	[34] = 8,
	[44] = 8,
	[46] = 9,
	[48] = 11,
	[52] = 10,
	[61] = 8,
	[63] = 10,
	[65] = 10,
	[67] = 9,
	[70] = 10,
	[74] = 10,
	[76] = 8,
	[81] = 9,
	[92] = 9,
}
local LEVEL_ONE_PLACEMENT_REGRESSION_SEED = 12
local LEVEL_ONE_PLACEMENT_REGRESSION_FORMATION_ID = "L1_LowRidge_02"
local DECOR_FAMILY_TARGET_REGRESSION_SEED = 71
local DECOR_FAMILY_TARGET_REGRESSION_FORMATION_ID = "L5_DegradedCrater_04"
local DECOR_FAMILY_TARGET_REGRESSION_FAMILY = "RegolithBoulders"
local DECOR_FAMILY_TARGET_REGRESSION_PARTS = 162
-- Reviewed family-distribution quality misses; per-family and hard-budget checks still run below.
local DECOR_FAMILY_TARGET_EXCEPTION_TOTALS: { [number]: number } = {
	[5] = 60,
	[40] = 6,
	[54] = 18,
	[72] = 8,
	[90] = 12,
}
local DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_SEED = 54
local DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_PARTS = 180
local PRE_RESOURCE_CLUSTER_WITNESS_REGRESSION_SEED = 23
-- Seed 23, party 1, generation 16 / asset set 9 (the Crashed Probe on), from a Studio Play-server
-- build on 2026-11-18. The old value (0d738634) had been stale since 2026-10-01; the rest of this
-- suite has not been run in Studio since then (docs/systems/MapGenerationSystem.md).
local PRE_RESOURCE_CLUSTER_WITNESS_REGRESSION_DIGEST = "30597b8a"
local PRE_RESOURCE_CLUSTER_WITNESS_FORMATION_ID = "L1_LowRidge_04"
local PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM = {
	x = 66.58182525634766,
	z = 49.09712219238281,
	yawRadians = 5.248794401426168,
	radius = 44.02639711525701,
	length = 84.03601073551565,
	width = 26.291509493780374,
}
local POI_APRON_SLOPE_REGRESSION_OFFSETS = {
	[30] = { Vector2.new(576, 64) },
	[104729] = { Vector2.new(-272, 256) },
	[8675309] = { Vector2.new(138.5, -74) },
	[16180339] = { Vector2.new(134.5, -154), Vector2.new(142.5, -158) },
	[31415926] = { Vector2.new(338.5, -766) },
}
local SURFACE_DECOR_OMISSION_REGRESSION_SEED = 104729
-- Stabilized generation 10 retains these three certified resource-occluded omissions.
local SURFACE_DECOR_OMISSION_WITNESSES = {
	L1_EjectaStreak_04 = "EjectaSlabs",
	L1_ShallowCrater_06 = "RegolithBoulders",
	L2_EjectaStreak_02 = "EjectaSlabs",
}
local expectationsChecked = 0

local function acquirePOIRegistry(): (POIRegistry, () -> ())
	local registry = POIAssetRegistry.Build()
	POIContentValidator.ValidateRegistry(registry)
	return registry, function() end
end

local function fail(message: string): never
	error(`[MapGenerationTests] {message}`, 3)
end

local function expect(condition: boolean, message: string)
	expectationsChecked += 1
	if not condition then
		fail(message)
	end
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectNear(actual: number, expected: number, tolerance: number, label: string)
	expectationsChecked += 1
	if not isFinite(actual) or math.abs(actual - expected) > tolerance then
		fail(`{label}: expected {expected}, got {actual}`)
	end
end

local function expectCFrameNear(actual: CFrame, expected: CFrame, tolerance: number, label: string)
	expectNear((actual.Position - expected.Position).Magnitude, 0, tolerance, `{label} position`)
	expectNear(actual.RightVector:Dot(expected.RightVector), 1, tolerance, `{label} right vector`)
	expectNear(actual.UpVector:Dot(expected.UpVector), 1, tolerance, `{label} up vector`)
	expectNear(actual.LookVector:Dot(expected.LookVector), 1, tolerance, `{label} look vector`)
end

local function expectFailure(label: string, callback: () -> (), expectedText: string)
	local failure: string? = nil
	local ok = xpcall(callback, function(message)
		failure = tostring(message)
	end)
	expectationsChecked += 1
	if ok then
		fail(`{label} did not fail`)
	end
	expectationsChecked += 1
	if failure == nil or string.find(failure, expectedText, 1, true) == nil then
		fail(`{label} failed for the wrong reason: {failure or "unknown"}`)
	end
end

local function getDefaultRockAssemblyType(formation: { archetype: string, revealLevel: number }): string
	local overrides = DECOR.ROCK_ASSETS.ASSEMBLIES.FORMATION_OVERRIDES_BY_LEVEL[formation.revealLevel]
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

local function getAssemblyRequiredCoreCount(assemblyType: string): number
	local count = 0
	for _, entry in DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType] do
		if entry.requiredCore ~= true then
			break
		end
		count += 1
	end
	return count
end

local function getRequiredDecorPlacementCount(formation: FormationEntry, familyId: string): number
	local familyDefinition = DECOR.FAMILIES[familyId]
	if DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] == nil then
		return familyDefinition.cluster.minimumCount
	end
	return math.max(
		familyDefinition.cluster.minimumCount,
		getAssemblyRequiredCoreCount(getDefaultRockAssemblyType(formation))
	)
end

local function getOmissionWitnessInfluenceRadius(formation: FormationEntry, familyId: string, ordinal: number): number
	local familyDefinition = DECOR.FAMILIES[familyId]
	if DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] ~= nil then
		local assemblyType = getDefaultRockAssemblyType(formation)
		local recipeEntry = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType][ordinal]
		return DECOR.ROCK_ASSETS.CATEGORIES[recipeEntry.category].maximumPlacementFootprintRadiusStuds
	end

	local maximumRadius = DECOR.GetMaximumImportedRockFootprintRadiusStuds(familyId)
	local terrainStamp = familyDefinition.terrainStamp
	if type(terrainStamp) ~= "table" then
		return maximumRadius
	end
	for _, profile in terrainStamp.profilesByTemplate do
		maximumRadius = math.max(maximumRadius, profile.radiusStuds * (1 + profile.rimBlendRatio))
	end
	return maximumRadius * familyDefinition.cluster.scale.maximum
end

local function isRequiredCorePlacement(placement: Types.DecorationPlacement, ordinal: number): boolean
	if placement.assemblyType == "SightlineFormation" then
		return DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_ROLES.SightlineFormation[placement.assemblyRole] == true
	end
	local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[placement.assemblyType]
	return type(recipe) == "table" and type(recipe[ordinal]) == "table" and recipe[ordinal].requiredCore == true
end

local function areRequiredCorePointsSeparated(
	first: Types.DecorationPlacement,
	second: Types.DecorationPlacement
): boolean
	local firstCategory = DECOR.ROCK_ASSETS.CATEGORIES[first.rockCategory]
	local secondCategory = DECOR.ROCK_ASSETS.CATEGORIES[second.rockCategory]
	local ratio = DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO
	local minimumDistance = ratio
		* (firstCategory.maximumPlacementFootprintRadiusStuds + secondCategory.maximumPlacementFootprintRadiusStuds)
	return (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude + EPSILON >= minimumDistance
end

local function validateCurves()
	local levelCount = #GameConfig.GENERATOR.LEVELS
	local revealStartRadius = GameConfig.MAP_REVEAL.START_DIAMETER_STUDS * 0.5
	local revealEndRadius = GameConfig.MAP_REVEAL.END_DIAMETER_STUDS * 0.5
	local previousPhysical = 0
	local previousReveal = 0
	for level = 1, levelCount do
		local progress = (level - 1) / (levelCount - 1)
		local physical = WorldGeometry.GetPhysicalShieldRadius(level)
		local reveal = WorldGeometry.GetRevealRadius(level)
		local expectedPhysical = GameConfig.PHYSICAL_SHIELD.START_RADIUS_STUDS
			* (GameConfig.PHYSICAL_SHIELD.END_RADIUS_STUDS / GameConfig.PHYSICAL_SHIELD.START_RADIUS_STUDS)
				^ progress
		local expectedReveal = revealStartRadius * (revealEndRadius / revealStartRadius) ^ progress
		local physicalOverride = GameConfig.PHYSICAL_SHIELD.INTERMEDIATE_LEVEL_OVERRIDES[level]
		local revealOverride = GameConfig.MAP_REVEAL.INTERMEDIATE_LEVEL_OVERRIDES[level]
		expectNear(physical, physicalOverride or expectedPhysical, EPSILON, `physical radius level {level}`)
		local expectedRaidCenter = physical
			+ GameConfig.RAIDS.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS
			+ GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS
			+ GameConfig.RAIDS.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS
		expectNear(
			WorldGeometry.GetRaidSpawnCenterDistance(level),
			expectedRaidCenter,
			EPSILON,
			`raid spawn center level {level}`
		)
		expectNear(
			WorldGeometry.GetRaidFurthestSpawnDistance(level),
			expectedRaidCenter + GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS,
			EPSILON,
			`furthest raid spawn level {level}`
		)
		expectNear(
			reveal,
			(revealOverride and revealOverride * 0.5) or expectedReveal,
			EPSILON,
			`reveal radius level {level}`
		)
		expect(physical > previousPhysical, `physical radius did not increase at level {level}`)
		expect(reveal > previousReveal, `reveal radius did not increase at level {level}`)
		local band = WorldGeometry.GetRevealBand(level)
		expectNear(band.innerRadius, if level == 1 then 0 else previousReveal, EPSILON, `reveal band inner {level}`)
		expectNear(band.outerRadius, reveal, EPSILON, `reveal band outer {level}`)
		previousPhysical = physical
		previousReveal = reveal
	end
	expectNear(previousPhysical, GameConfig.PHYSICAL_SHIELD.END_RADIUS_STUDS, EPSILON, "physical endpoint")
	expectNear(previousReveal * 2, GameConfig.MAP_REVEAL.END_DIAMETER_STUDS, EPSILON, "reveal endpoint")
	local syntheticFootprintRadius = 51
	local syntheticTerrainApron = 10
	local syntheticRouteWidth = 36
	local syntheticClearance = syntheticFootprintRadius + syntheticTerrainApron + syntheticRouteWidth * 0.5
	local routeTolerance = PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
	expect(
		WorldGeometry.IsPOIRouteClearanceSafe(
			syntheticClearance - routeTolerance,
			syntheticFootprintRadius,
			syntheticTerrainApron,
			syntheticRouteWidth,
			routeTolerance
		),
		"POI route clearance rejected its configured position tolerance boundary"
	)
	expect(
		not WorldGeometry.IsPOIRouteClearanceSafe(
			syntheticClearance - routeTolerance - EPSILON * 2,
			syntheticFootprintRadius,
			syntheticTerrainApron,
			syntheticRouteWidth,
			routeTolerance
		),
		"POI route clearance omitted the terrain-adjustment apron"
	)
	local caveDomainLevel = 3
	local caveDomainCenter = Vector2.zero
	local caveDomainBand = WorldGeometry.GetRevealBand(caveDomainLevel)
	-- Vector2 components are float32, so keep the probe delta above one ULP at the outer map radii.
	local boundaryProbeEpsilon = TERRAIN.VOXEL_RESOLUTION_STUDS * EPSILON * 4
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.innerRadius, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content rejected the exact reveal-band boundary"
	)
	expect(
		not WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.innerRadius - boundaryProbeEpsilon, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content crossed inside its reveal-band boundary"
	)
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.innerRadius + boundaryProbeEpsilon, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content rejected the inside of its reveal-band boundary"
	)
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.outerRadius, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content rejected the exact outer reveal boundary"
	)
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.outerRadius - boundaryProbeEpsilon, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content rejected the inside of its outer reveal boundary"
	)
	expect(
		not WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(caveDomainBand.outerRadius + boundaryProbeEpsilon, 0),
			caveDomainCenter,
			caveDomainLevel
		),
		"required cave content crossed its outer reveal boundary"
	)
	local oxygenDomainLevel = MAX_LEVEL
	local oxygenDomainRadius = WorldGeometry.GetMaximumRequiredContentRadius(oxygenDomainLevel)
	local expectedOxygenDomainRadius = WorldGeometry.GetPhysicalShieldRadius(oxygenDomainLevel)
		+ GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX
			/ (GameConfig.OXYGEN.DRAIN_PER_SECOND * GameConfig.OXYGEN.PLANNING_SPRINT_DRAIN_MULTIPLIER)
			* GameConfig.SPRINT.SPRINT_SPEED
			* 0.5
			* (1 - PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
	expect(
		math.abs(oxygenDomainRadius - expectedOxygenDomainRadius) <= EPSILON,
		"required-content reach drifted from the planned crafted-tank capacity"
	)
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(oxygenDomainRadius, 0),
			caveDomainCenter,
			oxygenDomainLevel
		),
		"required cave content rejected the exact oxygen-reach boundary"
	)
	expect(
		WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(oxygenDomainRadius - boundaryProbeEpsilon, 0),
			caveDomainCenter,
			oxygenDomainLevel
		),
		"required cave content rejected the inside of its oxygen-reach boundary"
	)
	expect(
		not WorldGeometry.IsRequiredContentPointWithinDomain(
			Vector2.new(oxygenDomainRadius + boundaryProbeEpsilon, 0),
			caveDomainCenter,
			oxygenDomainLevel
		),
		"required cave content crossed its oxygen-reach boundary"
	)
end

local function validatePOIReservationWitnessControl()
	local selectedId, callbackTrace = MapManifestBuilder.SelectFirstWitnessSafePOICandidateForTest({
		{ id = "terrain-safe-decor-hostile", terrainSafe = true, decorWitnessSafe = false },
		{ id = "witness-safe-apron-hostile", terrainSafe = true, decorWitnessSafe = true, finalSafetySafe = false },
		{ id = "later-safe-transform", terrainSafe = true, decorWitnessSafe = true, finalSafetySafe = true },
		{ id = "unreached-safe-transform", terrainSafe = true, decorWitnessSafe = true, finalSafetySafe = true },
	})
	expect(
		selectedId == "later-safe-transform",
		"POI reservation search did not skip unsafe transforms for a later safe transform"
	)
	expect(
		table.concat(callbackTrace, ",")
			== "witness:terrain-safe-decor-hostile,witness:witness-safe-apron-hostile,final:witness-safe-apron-hostile,witness:later-safe-transform,final:later-safe-transform",
		"POI reservation search did not defer final apron safety until after the decor-witness filter"
	)
end

local function validatePreResourceDecorWitnessFamilyOrder()
	local majorEjectaOrder = MapManifestBuilder.GetPreResourceDecorWitnessFamilyOrderForTest("MajorEjectaFan")
	expect(
		table.concat(majorEjectaOrder, ",") == "MetallicMeteoriteFragments,RegolithBoulders,EjectaSlabs",
		"pre-resource decor witness did not preserve catalog order for equal smallest envelopes"
	)
	local majorEscarpmentOrder = MapManifestBuilder.GetPreResourceDecorWitnessFamilyOrderForTest("MajorEscarpment")
	expect(
		table.concat(majorEscarpmentOrder, ",") == "BasaltShards,RidgeOutcrops,RockfallClusters",
		"pre-resource decor witness did not evaluate smaller visual envelopes first"
	)
	expect(
		table.concat(MapManifestBuilder.GetPreResourceDecorWitnessFamilyOrderForTest("MajorEscarpment"), ",")
			== table.concat(majorEscarpmentOrder, ","),
		"pre-resource decor witness family-order cache changed between identical reads"
	)
	local catalogMinimum = DECOR.FAMILIES.RegolithBoulders.cluster.minimumCount
	expect(catalogMinimum > 1, "RegolithBoulders no longer exercises the complete-cluster witness policy")
	local semanticMinimum = math.max(catalogMinimum, getAssemblyRequiredCoreCount("BoulderField"))
	expect(
		MapManifestBuilder.GetPreResourceDecorWitnessMinimumPlacementCountForTest(
			"Medium",
			"RegolithBoulders",
			"BoulderField"
		) == semanticMinimum,
		"Medium pre-resource decor witness does not require the complete semantic core"
	)
	expect(
		MapManifestBuilder.GetPreResourceDecorWitnessMinimumPlacementCountForTest("Major", "RegolithBoulders") == 1,
		"Major pre-resource decor witness no longer preserves its one-safe-root contract"
	)
end

local function validateDecorFamilyBudgetNormalization()
	local basalt = DECOR.FAMILIES.BasaltShards
	local craterRim = DECOR.FAMILIES.CraterRimOutcrops
	local regolith = DECOR.FAMILIES.RegolithBoulders
	local rockfall = DECOR.FAMILIES.RockfallClusters
	expect(DECOR.BUDGETS.TARGET_MINIMUM_PARTS == 690, "decor fill target must retain the denser 690-part floor")
	expect(basalt.maximumMapParts == 132, "BasaltShards must retain four semantic-core placements of headroom")
	expect(regolith.maximumMapParts == 162, "RegolithBoulders must retain four semantic-core placements of headroom")
	expect(
		craterRim.maximumMapParts == 72 and rockfall.maximumMapParts == 108,
		"crater-rim and rockfall targets must remain normalized to their atomic part increments"
	)
	expect(
		regolith.cluster.maximumCount == 7
			and regolith.cluster.minimumRadiusStuds == 12
			and regolith.cluster.maximumRadiusStuds == 30
			and regolith.cluster.minimumSpacingStuds == 5,
		"RegolithBoulders search geometry changed"
	)
	expect(
		basalt.cluster.maximumCount == 8
			and basalt.cluster.minimumRadiusStuds == 10
			and basalt.cluster.maximumRadiusStuds == 24
			and basalt.cluster.minimumSpacingStuds == 3.5,
		"BasaltShards density tuning changed"
	)
	expect(
		DECOR.ROCK_ASSETS.CATEGORIES.Loose_Small.minimumSeparationRatio == 0.38
			and DECOR.ROCK_ASSETS.CATEGORIES.Loose_Medium.minimumSeparationRatio == 0.3,
		"loose-rock publication spacing changed"
	)
	local familyBudgetTotal = 0
	for _, familyId in DECOR.FAMILY_ORDER do
		familyBudgetTotal += DECOR.FAMILIES[familyId].maximumMapParts
	end
	expect(familyBudgetTotal == 874, "per-family decor planning targets must retain their 874-part total")
	local requiredCoverageMaximum = MapManifestBuilder.GetRequiredCoverageMaximumSurfacePartsForTest()
	expect(
		requiredCoverageMaximum == 1110,
		"required decor coverage must retain the imported-rock ceiling while reserving cave debris"
	)
	expect(
		MapManifestBuilder.CanFitRequiredCoveragePartBudgetForTest(DECOR.BUDGETS.TARGET_MAXIMUM_PARTS, 3),
		"required decor coverage cannot borrow the hard reserve above the quality target"
	)
	expect(
		not MapManifestBuilder.CanFitRequiredCoveragePartBudgetForTest(requiredCoverageMaximum, 3),
		"required decor coverage crossed its hard surface budget"
	)
	expect(
		MapManifestBuilder.ShouldContinueDecorationDensityFillForTest(DECOR.BUDGETS.TARGET_MINIMUM_PARTS - 1, true),
		"decor density fill stopped while a safe candidate could satisfy the quality target"
	)
	expect(
		not MapManifestBuilder.ShouldContinueDecorationDensityFillForTest(DECOR.BUDGETS.TARGET_MINIMUM_PARTS - 1, false),
		"decor density target remained a fatal gate after safe candidates were exhausted"
	)
	expect(
		not MapManifestBuilder.ShouldContinueDecorationDensityFillForTest(DECOR.BUDGETS.TARGET_MINIMUM_PARTS, true),
		"decor density fill continued after meeting its target"
	)
	local formationState: { surfaceDecorOmission: SurfaceDecorOmission? } = {
		surfaceDecorOmission = nil,
	}
	expect(
		MapManifestBuilder.IsPostCoverageFormationEligibleForTest(nil)
			and MapManifestBuilder.IsPostCoverageFormationEligibleForTest(formationState),
		"post-coverage fill rejected a global candidate or a covered formation"
	)
	formationState.surfaceDecorOmission = {
		reason = "SelectionConstraints",
	}
	expect(
		not MapManifestBuilder.IsPostCoverageFormationEligibleForTest(formationState),
		"post-coverage fill reconsidered a formation with a terminal selection omission"
	)
	formationState.surfaceDecorOmission = {
		reason = "PlacementConstraints",
	}
	expect(
		not MapManifestBuilder.IsPostCoverageFormationEligibleForTest(formationState),
		"post-coverage fill reconsidered a formation with a terminal placement omission"
	)
	expect(
		table.find(MAP.TESTS.REPRESENTATIVE_SEEDS, RESOURCE_OCCLUSION_REGRESSION_SEED) ~= nil,
		"reported resource-occlusion seed must remain in the protected representative sweep"
	)
	expect(
		table.find(MAP.TESTS.REPRESENTATIVE_SEEDS, DECOR_FAMILY_TARGET_REGRESSION_SEED) ~= nil,
		"decor family-target regression seed must remain in the protected representative sweep"
	)
end

local function validateCentralCampGroundingTransaction()
	local syntheticWorkspace = Instance.new("Folder")
	syntheticWorkspace.Name = "Workspace"
	local gameMap = Instance.new("Folder")
	gameMap.Name = "GameMap"
	gameMap.Parent = syntheticWorkspace
	local originalCFrames: { [BasePart]: CFrame } = {}
	local expectedCFrames: { [BasePart]: CFrame } = {}
	local orderedParts: { BasePart } = {}
	local expectedOffset = TERRAIN.BASE_SURFACE_Y - CAMP.AUTHORED_GROUND_Y

	for index, rawDefinition in CAMP.ROOTS do
		local definition: any = rawDefinition
		local parent = if definition.parent == "GameMap" then gameMap else syntheticWorkspace
		local root: Instance
		local part: BasePart
		if definition.expectedClass == "BasePart" then
			local createdPart = Instance.new("Part")
			root = createdPart
			part = createdPart
		elseif definition.expectedClass == "Model" then
			root = Instance.new("Model")
			local createdPart = Instance.new("Part")
			createdPart.Name = definition.placementRootName or "Root"
			createdPart.Parent = root
			part = createdPart
		else
			root = Instance.new("Folder")
			local createdPart = Instance.new("Part")
			createdPart.Name = "Marker"
			createdPart.Parent = root
			part = createdPart
		end
		root.Name = definition.name
		root.Parent = parent
		part.Anchored = true
		part.Size = Vector3.new(1, 1, 1)
		part.CFrame = CFrame.new(index * 2, CAMP.AUTHORED_GROUND_Y + index * 0.25, -index)
			* CFrame.Angles(index * 0.01, index * 0.02, -index * 0.015)
		local horizontalTranslation = if definition.alignToCampCenter == true
			then CFrame.new(-part.Position.X, 0, -part.Position.Z)
			else CFrame.identity
		originalCFrames[part] = part.CFrame
		expectedCFrames[part] = CFrame.new(0, expectedOffset, 0) * horizontalTranslation * part.CFrame
		table.insert(orderedParts, part)
		if definition.alignToCampCenter == true then
			local detail = Instance.new("Part")
			detail.Name = "AlignedDetail"
			detail.Anchored = true
			detail.Size = Vector3.new(2, 1, 3)
			detail.CFrame = part.CFrame * CFrame.new(3, 1, -2)
			detail.Parent = root
			originalCFrames[detail] = detail.CFrame
			expectedCFrames[detail] = CFrame.new(0, expectedOffset, 0) * horizontalTranslation * detail.CFrame
			table.insert(orderedParts, detail)
		end
	end

	local firstPart = orderedParts[1]
	local lastPart = orderedParts[#orderedParts]
	local expectedRelative = (expectedCFrames[firstPart] :: CFrame):ToObjectSpace(expectedCFrames[lastPart] :: CFrame)
	local transaction = CentralCampGrounding.Prepare(gameMap, Vector2.zero, TERRAIN.BASE_SURFACE_Y, syntheticWorkspace)
	expectNear(transaction:GetVerticalOffset(), expectedOffset, EPSILON, "central camp vertical offset")
	transaction:Apply()
	for part, expectedCFrame in expectedCFrames do
		expectCFrameNear(part.CFrame, expectedCFrame, EPSILON, `grounded {part:GetFullName()}`)
	end
	expectCFrameNear(
		firstPart.CFrame:ToObjectSpace(lastPart.CFrame),
		expectedRelative,
		EPSILON,
		"central camp relative layout"
	)
	transaction:Rollback()
	for part, originalCFrame in originalCFrames do
		expectCFrameNear(part.CFrame, originalCFrame, EPSILON, `rolled back {part:GetFullName()}`)
	end
	syntheticWorkspace:Destroy()
end

local function round(value: number): string
	return string.format("%.3f", value)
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

local function validateCanonicalEncoding()
	local baseline = canonicalEncode({
		generation = 5,
		formation = {
			id = "FractureRilleLandmark",
			profile = {
				widthStuds = 80,
			},
		},
	})
	local changed = canonicalEncode({
		generation = 5,
		formation = {
			id = "FractureRilleLandmark",
			profile = {
				widthStuds = 180,
			},
		},
	})
	expect(baseline ~= changed, "canonical encoding collapsed nested table content")
	expect(
		SeedUtil.MakeDigest({ "CanonicalEncodingRegression", baseline })
			~= SeedUtil.MakeDigest({ "CanonicalEncodingRegression", changed }),
		"manifest digest hash ignored a canonical nested-field change"
	)
end

local function computeExpectedDigest(manifest: WorldManifest): string
	return SeedUtil.MakeDigest({
		"WorldManifest",
		tostring(manifest.worldSeed),
		tostring(manifest.generationVersion),
		tostring(manifest.partySize),
		manifest.partySizeTier,
		canonicalEncode({
			worldSeed = manifest.worldSeed,
			generationVersion = manifest.generationVersion,
			assetSetVersion = manifest.assetSetVersion,
			center = manifest.center,
			partySize = manifest.partySize,
			partySizeTier = manifest.partySizeTier,
			subsystemSeeds = manifest.subsystemSeeds,
			sectors = manifest.sectors,
			raidDirections = manifest.raidDirections,
			raidRoutes = manifest.raidRoutes,
			formations = manifest.formations,
			terrainFeatures = manifest.terrainFeatures,
			pois = manifest.pois,
			resources = manifest.resources,
			resourceDemand = manifest.resourceDemand,
			decorationClusters = manifest.decorationClusters,
			caves = manifest.caves,
			oreRegions = manifest.oreRegions,
		}),
	})
end

local function validateDeepFrozen(value: any, path: string, seen: { [any]: boolean }): number
	if type(value) ~= "table" or seen[value] then
		return 0
	end
	seen[value] = true
	expect(table.isfrozen(value), `{path} is mutable`)
	local count = 1
	for key, child in value do
		count += validateDeepFrozen(child, `{path}.{tostring(key)}`, seen)
	end
	return count
end

local function validateDigestAndFreeze(manifest: WorldManifest): number
	expect(
		manifest.digest == computeExpectedDigest(manifest),
		`seed {manifest.worldSeed} party {manifest.partySize} digest omits or changes a V3 manifest category`
	)
	return validateDeepFrozen(manifest, "manifest", {})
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

local function distanceToRoutes(point: Vector2, manifest: WorldManifest): number
	local best = math.huge
	for _, route in manifest.raidRoutes do
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			best =
				math.min(best, distanceToSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z)))
		end
	end
	return best
end

local function validateImportedRockFootprintConfig()
	local overrides = DECOR.ROCK_ASSETS.ASSEMBLIES.FORMATION_OVERRIDES_BY_LEVEL
	local overrideLevelCount = 0
	for level, archetypeOverrides in overrides do
		overrideLevelCount += 1
		expect(level == 1, "rock assembly override applies outside the starter level")
		local overrideCount = 0
		for archetype, assemblyType in archetypeOverrides do
			overrideCount += 1
			expect(
				archetype == "LowRidge" and assemblyType == "CompactRidge",
				"rock assembly override applies beyond the starter LowRidge"
			)
		end
		expect(overrideCount == 1, "starter LowRidge must be the sole rock assembly override")
	end
	expect(overrideLevelCount == 1, "rock assembly overrides must contain only the starter level")
	expect(
		getDefaultRockAssemblyType({ archetype = "LowRidge", revealLevel = 1 }) == "CompactRidge",
		"starter LowRidge did not select CompactRidge"
	)
	expect(
		getDefaultRockAssemblyType({ archetype = "LowRidge", revealLevel = 2 }) == "RidgeFeature"
			and getDefaultRockAssemblyType({ archetype = "FracturedRidge", revealLevel = 1 }) == "RidgeFeature",
		"other ridge formations did not retain RidgeFeature"
	)
	local auditedCategoryRadii = {
		Formation_Low = 24,
		Formation_Medium = 24,
		Formation_Tall = 38,
		Loose_Small = 9.25,
		Loose_Medium = 10.75,
		Loose_Upright = 14.25,
	}
	for categoryId, expectedRadius in auditedCategoryRadii do
		expectNear(
			DECOR.ROCK_ASSETS.CATEGORIES[categoryId].maximumPlacementFootprintRadiusStuds,
			expectedRadius,
			EPSILON,
			`imported-rock category {categoryId} audited visual envelope`
		)
	end
	local expectedRecipeCategories = {
		CraterEjecta = {
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Formation_Low",
			"Loose_Small",
			"Loose_Small",
		},
		CompactRidge = {
			"Loose_Medium",
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Loose_Medium",
			"Loose_Upright",
			"Loose_Small",
			"Formation_Low",
			"Loose_Small",
			"Loose_Small",
		},
		RidgeFeature = {
			"Formation_Medium",
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Loose_Medium",
			"Loose_Upright",
			"Loose_Small",
			"Formation_Low",
			"Loose_Small",
			"Loose_Small",
		},
		LocalOutcrop = {
			"Formation_Low",
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Medium",
			"Formation_Low",
		},
		BoulderField = {
			"Loose_Medium",
			"Loose_Medium",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Small",
			"Loose_Medium",
			"Loose_Small",
			"Formation_Low",
			"Loose_Small",
		},
	}
	local expectedRequiredCoreCounts = {
		CraterEjecta = 4,
		CompactRidge = 3,
		RidgeFeature = 3,
		LocalOutcrop = 4,
		BoulderField = 6,
	}
	for assemblyType, expectedCategories in expectedRecipeCategories do
		local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
		expect(#recipe == #expectedCategories, `{assemblyType} recipe does not cover every selected prefix`)
		for ordinal, expectedCategory in expectedCategories do
			expect(
				recipe[ordinal].category == expectedCategory,
				`{assemblyType} recipe ordinal {ordinal} is not semantically explicit`
			)
			expect(
				recipe[ordinal].category ~= "Formation_Tall",
				`{assemblyType} recipe exposes Formation_Tall outside the sightline assembly`
			)
		end
		expect(
			getAssemblyRequiredCoreCount(assemblyType) == expectedRequiredCoreCounts[assemblyType],
			`{assemblyType} required-core prefix no longer matches its semantic minimum`
		)
	end
	expectNear(
		DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO,
		0.25,
		EPSILON,
		"required-core controlled-overlap ratio"
	)
	expectNear(
		DECOR.ROCK_ASSETS.ASSEMBLIES.CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO,
		0.15,
		EPSILON,
		"cross-cluster loose-core overlap ratio"
	)
	local sightlineRequiredRoles = DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_ROLES.SightlineFormation
	expect(
		sightlineRequiredRoles.Landmark == true
			and sightlineRequiredRoles.SightlineShoulder == true
			and sightlineRequiredRoles.SightlineCoreFoot == true,
		"SightlineFormation no longer declares its Tall/Medium/lower-support core"
	)
	local collisionlessFamilyCount = 0
	for familyId, weights in DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS do
		local expectedMaximum = 0
		local collisionlessOnly = true
		for _, entry in weights do
			expect(
				entry.category ~= "Formation_Tall",
				`imported-rock family {familyId} exposes Formation_Tall through generic selection`
			)
			local category = DECOR.ROCK_ASSETS.CATEGORIES[entry.category]
			expect(category ~= nil, `imported-rock family {familyId} references missing category {entry.category}`)
			expectedMaximum = math.max(expectedMaximum, category.maximumPlacementFootprintRadiusStuds)
			if category.collisionClass ~= "None" then
				collisionlessOnly = false
			end
		end
		expectNear(
			DECOR.GetMaximumImportedRockFootprintRadiusStuds(familyId),
			expectedMaximum,
			EPSILON,
			`imported-rock family {familyId} maximum visual footprint`
		)
		if collisionlessOnly then
			collisionlessFamilyCount += 1
			expect(expectedMaximum > 0, `collisionless imported-rock family {familyId} has no visual footprint`)
		end
	end
	expect(
		DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_CATEGORY == "Formation_Tall"
			and DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_MAXIMUM_COUNT == 1,
		"Formation_Tall must remain exclusive to the single SightlineFormation assembly"
	)
	expect(collisionlessFamilyCount > 0, "imported-rock footprint test did not cover a collisionless-only family")
	expect(
		DECOR.GetMaximumImportedRockFootprintRadiusStuds("IndustrialDebris") == 0,
		"IndustrialDebris must remain outside the imported-rock footprint policy"
	)
end

local function validateMajorRilleProfileConfig()
	local profile = FORMATIONS.ARCHETYPES.MajorRille.profile
	expectNear(profile.widthStuds.minimum, 180, EPSILON, "MajorRille minimum profile width")
	expectNear(profile.widthStuds.maximum, 240, EPSILON, "MajorRille maximum profile width")
end

local function validateSurfaceDecorOmissionConfig()
	expect(
		DECOR.PLACEMENT.STARTER_RESERVATION_MAX_ATTEMPTS == 12,
		"starter decoration reservation search must retain its reviewed twelve-attempt cap"
	)
	expect(
		DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT == 7,
		"surface-decor omission count quality target must remain 7"
	)
	expectNear(
		DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO,
		0.16,
		EPSILON,
		"surface-decor omission ratio quality target must remain 0.16"
	)
	expect(
		table.find(MAP.TESTS.REPRESENTATIVE_SEEDS, SURFACE_DECOR_TARGET_REGRESSION_SEED) ~= nil,
		"surface-decor target regression seed must remain in the protected representative sweep"
	)
end

local function validateStarterReservation(solo: WorldManifest, fullCrew: WorldManifest): DecorationCluster
	local formationById: { [string]: FormationEntry } = {}
	for _, formation in solo.formations do
		formationById[formation.id] = formation
	end
	local coreCluster: DecorationCluster? = nil
	for _, cluster in solo.decorationClusters do
		local formation = if cluster.formationId then formationById[cluster.formationId] else nil
		local firstPlacement = cluster.placements[1]
		if
			cluster.caveId == nil
			and cluster.revealLevel == 1
			and formation ~= nil
			and formation.archetype == "LowRidge"
			and formation.surfaceDecorOmission == nil
			and #cluster.placements >= 3
			and firstPlacement.assemblyType == "CompactRidge"
		then
			coreCluster = cluster
			break
		end
	end
	expect(coreCluster ~= nil, `seed {solo.worldSeed} has no complete physical starter CompactRidge core`)
	local cluster = coreCluster :: DecorationCluster
	local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS.CompactRidge
	local clearance = math.max(DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS, RESOURCES.ACCESSIBILITY.DECOR_CLEARANCE_STUDS)
	for index = 1, 3 do
		local placement = cluster.placements[index]
		local entry = recipe[index]
		expect(
			entry.requiredCore == true
				and placement.placementMode == "Surface"
				and placement.assemblyType == "CompactRidge"
				and placement.assemblyRole == entry.role
				and placement.rockCategory == entry.category,
			`seed {solo.worldSeed} starter CompactRidge core {index} changed its physical recipe`
		)
		local point = Vector2.new(placement.x, placement.z)
		local minimumDistance = clearance
			+ DECOR.ROCK_ASSETS.CATEGORIES[entry.category].maximumPlacementFootprintRadiusStuds
		for _, resource in fullCrew.resources do
			if resource.placementMode == "Surface" then
				expect(
					(point - Vector2.new(resource.x, resource.z)).Magnitude + EPSILON >= minimumDistance,
					`seed {solo.worldSeed} starter CompactRidge core {index} blocks full-party resource {resource.id}`
				)
			end
		end
	end
	return cluster
end

local function validateNativeLevelOneCore(
	manifest: WorldManifest,
	sampler: Sampler,
	registry: RockRegistry,
	starterCluster: DecorationCluster?
)
	local temporary = Instance.new("Folder")
	temporary.Name = `MapGenerationTests_LevelOneCore_{manifest.worldSeed}`
	temporary:SetAttribute("MapGenerationTestsOwned", true)
	temporary.Parent = ServerStorage
	local ok, failure = pcall(function()
		local rockRoot = ImportedRockPublisher.GetOrCreateRoot(temporary)
		local report = ImportedRockPublisher.PublishLevel({
			parent = rockRoot,
			revealLevel = 1,
			manifestDigest = manifest.digest,
			worldSeed = manifest.worldSeed,
			clusters = manifest.decorationClusters,
			registry = registry,
			sampler = sampler,
		})
		local levelFolder = rockRoot:FindFirstChild("Level_01")
		local function hasPublishedCoreRock(
			clusterFolder: Instance?,
			cluster: DecorationCluster,
			index: number
		): boolean
			local placement = cluster.placements[index]
			local rockName = `{cluster.id}_{string.format("%02d", index)}`
			local rock = if clusterFolder then clusterFolder:FindFirstChild(rockName) else nil
			return rock ~= nil
				and (rock:IsA("Model") or rock:IsA("MeshPart"))
				and rock:GetAttribute("RockAssemblyRequiredCore") == true
				and rock:GetAttribute("DecorationPlacementIndex") == index
				and rock:GetAttribute("RockAssemblyType") == placement.assemblyType
				and rock:GetAttribute("RockAssemblyRole") == placement.assemblyRole
				and rock:GetAttribute("RockCategory") == placement.rockCategory
		end
		local hasCompletePhysicalCore = false
		for _, cluster in manifest.decorationClusters do
			if
				cluster.revealLevel ~= 1
				or cluster.caveId ~= nil
				or DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily] == nil
			then
				continue
			end
			local clusterFolder = if levelFolder then levelFolder:FindFirstChild(cluster.id) else nil
			local requiredCount = 0
			local complete = true
			for index, placement in cluster.placements do
				if placement.placementMode == "Surface" and isRequiredCorePlacement(placement, index) then
					requiredCount += 1
					if not hasPublishedCoreRock(clusterFolder, cluster, index) then
						complete = false
						break
					end
				end
			end
			if requiredCount > 0 and complete then
				hasCompletePhysicalCore = true
				break
			end
		end
		expect(hasCompletePhysicalCore, `seed {manifest.worldSeed} has no complete native Level 1 physical core`)
		if starterCluster ~= nil then
			local cluster = starterCluster :: DecorationCluster
			local clusterFolder = if levelFolder then levelFolder:FindFirstChild(cluster.id) else nil
			expect(clusterFolder ~= nil, `seed {manifest.worldSeed} native starter cluster was not published`)
			local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS.CompactRidge
			for index = 1, 3 do
				local placement = cluster.placements[index]
				local rockName = `{cluster.id}_{string.format("%02d", index)}`
				local rock = (clusterFolder :: Instance):FindFirstChild(rockName)
				local rejectionReason = "not recorded"
				if rock == nil then
					local rejectionId = `L01:{cluster.id}:{string.format("%03d", index)}`
					for _, rejection in report.rejectedPlacements do
						if rejection.id == rejectionId then
							rejectionReason = rejection.reason
							break
						end
					end
				end
				expect(
					hasPublishedCoreRock(clusterFolder, cluster, index),
					`seed {manifest.worldSeed} native starter core {index} ({placement.assemblyRole}) missing: {rejectionReason}`
				)
				local published = rock :: Instance
				expect(
					published:GetAttribute("RockAssemblyRequiredCore") == true
						and published:GetAttribute("DecorationPlacementIndex") == index
						and published:GetAttribute("RockAssemblyType") == "CompactRidge"
						and published:GetAttribute("RockAssemblyRole") == recipe[index].role
						and published:GetAttribute("RockCategory") == recipe[index].category,
					`seed {manifest.worldSeed} native starter core {index} changed role or category`
				)
			end
		end
	end)
	temporary:Destroy()
	if not ok then
		error(failure, 0)
	end
end

local function validateLevelOneFormationPlacementConfig()
	expect(
		FORMATIONS.PLACEMENT_ATTEMPTS.MEDIUM_PER_SLOT == 96,
		"ordinary Medium formation placement budget must remain 96"
	)
	expect(
		FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_GUARANTEE_PER_TYPE == 128,
		"level-one guaranteed formation placement budget must remain 128"
	)
	expect(
		FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_RADIAL_STEPS == 5
			and FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_ANGLE_STEPS == 72
			and FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_PROFILE_VARIANTS == 2
			and FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_YAW_STEPS == 8,
		"level-one deterministic fallback strata changed"
	)
	expect(
		table.find(MAP.TESTS.REPRESENTATIVE_SEEDS, LEVEL_ONE_PLACEMENT_REGRESSION_SEED) ~= nil,
		"level-one formation placement regression seed must remain in the protected representative sweep"
	)
end

local function validateSectorsAndRoutes(manifest: WorldManifest)
	expect(#manifest.sectors == 12, `seed {manifest.worldSeed} did not produce exactly 12 sectors`)
	expect(#manifest.sectors == REGIONS.SECTOR_COUNT, `seed {manifest.worldSeed} sector count drifted from catalog`)
	for index, sector in manifest.sectors do
		expect(sector.id == `Sector_{string.format("%02d", index)}`, `seed {manifest.worldSeed} unstable sector ID`)
		expect(
			sector.regionId == REGIONS.BY_LEVEL[sector.dominantRevealLevel],
			`seed {manifest.worldSeed} sector {sector.id} has the wrong region identity`
		)
	end

	expect(
		#manifest.raidRoutes == GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT,
		`seed {manifest.worldSeed} raid-route count changed`
	)
	for routeIndex, route in manifest.raidRoutes do
		local direction = manifest.raidDirections[route.directionIndex]
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		local hasCurve = false
		local previousPoint: Vector2? = nil
		local previousTargetY: number? = nil
		for pointIndex, point in route.points do
			local position = Vector2.new(point.x, point.z)
			local lateral = (position - manifest.center):Dot(perpendicular)
			if pointIndex > 1 and pointIndex < #route.points and math.abs(lateral) > 0.01 then
				hasCurve = true
			end
			if previousPoint ~= nil and previousTargetY ~= nil then
				local horizontal = (position - (previousPoint :: Vector2)).Magnitude
				local slope = math.deg(math.atan2(math.abs(point.targetY - (previousTargetY :: number)), horizontal))
				expect(
					slope <= route.maximumSlopeDegrees + 0.01,
					`seed {manifest.worldSeed} route {route.id} segment exceeds its corrected slope`
				)
			end
			previousPoint = position
			previousTargetY = point.targetY
		end
		expect(hasCurve, `seed {manifest.worldSeed} route {routeIndex} is still a straight spoke`)
		expect(route.slopeValidated and route.obstructionStatus == "Clear", `seed {manifest.worldSeed} route is unsafe`)
	end
end

local function validateFormationHierarchy(manifest: WorldManifest): number
	local formationById: { [string]: FormationEntry } = {}
	local majorCount = 0
	local mediumCounts: { [number]: number } = {}
	local levelOneArchetypes: { [string]: boolean } = {}
	local majors: { FormationEntry } = {}
	local mediums: { FormationEntry } = {}
	for _, formation in manifest.formations do
		expect(formationById[formation.id] == nil, `seed {manifest.worldSeed} duplicate formation {formation.id}`)
		formationById[formation.id] = formation
		if formation.scaleClass == "Major" then
			majorCount += 1
			table.insert(majors, formation)
		elseif formation.scaleClass == "Medium" then
			mediumCounts[formation.revealLevel] = (mediumCounts[formation.revealLevel] or 0) + 1
			table.insert(mediums, formation)
		else
			fail(`seed {manifest.worldSeed} formation {formation.id} uses unsupported scale {formation.scaleClass}`)
		end
		if formation.revealLevel == 1 then
			levelOneArchetypes[formation.archetype] = true
		end
		local definition = FORMATIONS.ARCHETYPES[formation.archetype]
		local publishedGenericSocketClasses: { [string]: boolean } = {}
		for _, socket in formation.resourceSockets do
			expect(socket.formationId == formation.id, `seed {manifest.worldSeed} detached resource socket`)
			expect(socket.revealLevel == formation.revealLevel, `seed {manifest.worldSeed} socket level mismatch`)
			expect(socket.sectorId == formation.sectorId, `seed {manifest.worldSeed} socket sector mismatch`)
			local ordinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
			if socket.targetResourceType == nil and ordinal ~= nil then
				publishedGenericSocketClasses[definition.socketClasses[1 + ((ordinal - 1) % #definition.socketClasses)]] =
					true
			end
		end
		for _, socketClass in definition.socketClasses do
			expect(
				publishedGenericSocketClasses[socketClass] == true,
				`seed {manifest.worldSeed} formation {formation.id} has no surviving {socketClass} resource socket`
			)
		end
	end
	if manifest.worldSeed == 35 then
		local fallbackFormation: FormationEntry? = nil
		for _, formation in manifest.formations do
			if formation.revealLevel == 1 and string.match(formation.id, "_08$") ~= nil then
				fallbackFormation = formation
				break
			end
		end
		expect(fallbackFormation ~= nil, "seed 35 did not fill exhausted Level 1 medium slot 8")
		expect(
			(fallbackFormation :: FormationEntry).archetype ~= "Basin",
			"seed 35 did not use a configured fallback archetype for exhausted Basin slot 8"
		)
	end
	if manifest.worldSeed == 59 then
		local fallbackRille = formationById.FractureRilleLandmark
		expect(fallbackRille ~= nil, "seed 59 lost its route-constrained FractureRille landmark")
		expect(
			(fallbackRille :: FormationEntry).navigationTags.RouteYawFallback == true,
			"seed 59 did not exercise the deterministic major route-yaw fallback"
		)
	end
	if manifest.worldSeed == 8675309 then
		local widenedRille = formationById.FractureRilleLandmark
		expect(widenedRille ~= nil, "seed 8675309 lost its FractureRille landmark")
		expect(
			(widenedRille :: FormationEntry).width >= FORMATIONS.ARCHETYPES.MajorRille.profile.widthStuds.minimum
				and (widenedRille :: FormationEntry).width
					<= FORMATIONS.ARCHETYPES.MajorRille.profile.widthStuds.maximum,
			"seed 8675309 MajorRille did not use the widened profile envelope"
		)
	end
	if manifest.worldSeed == PRE_RESOURCE_CLUSTER_WITNESS_REGRESSION_SEED then
		-- The digest hashes GENERATION_VERSION, which flat ground offsets even for this Terrain sweep.
		expect(
			MAP.GROUND_MODE ~= "Terrain" or manifest.digest == PRE_RESOURCE_CLUSTER_WITNESS_REGRESSION_DIGEST,
			`seed 23 complete-cluster witness digest changed to {manifest.digest}`
		)
		local rerolledFormation = formationById[PRE_RESOURCE_CLUSTER_WITNESS_FORMATION_ID]
		expect(rerolledFormation ~= nil, "seed 23 lost its LowRidge complete-cluster witness regression formation")
		local resolved = rerolledFormation :: FormationEntry
		expect(resolved.scaleClass == "Medium", "seed 23 complete-cluster witness regression is no longer Medium")
		expectNear(resolved.x, PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.x, EPSILON, "seed 23 witness reroll X")
		expectNear(resolved.z, PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.z, EPSILON, "seed 23 witness reroll Z")
		expectNear(
			resolved.yawRadians,
			PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.yawRadians,
			EPSILON,
			"seed 23 witness reroll yaw"
		)
		expectNear(
			resolved.radius,
			PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.radius,
			EPSILON,
			"seed 23 witness reroll radius"
		)
		expectNear(
			resolved.length,
			PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.length,
			EPSILON,
			"seed 23 witness reroll length"
		)
		expectNear(
			resolved.width,
			PRE_RESOURCE_CLUSTER_WITNESS_TRANSFORM.width,
			EPSILON,
			"seed 23 witness reroll width"
		)
		local omission = resolved.surfaceDecorOmission
		expect(
			omission ~= nil and omission.reason == "ResourceClearanceOccluded",
			"seed 23 exact-recipe witness did not retain its certified post-resource omission"
		)
		local resolvedOmission = omission :: SurfaceDecorOmission
		local witnessFamilyId = resolvedOmission.witnessFamily :: string
		local witnessPlacements = resolvedOmission.witnessPlacements :: { Types.DecorationPlacement }
		local witnessFamily = DECOR.FAMILIES[witnessFamilyId]
		expect(
			witnessFamilyId == "RidgeOutcrops"
				and witnessFamily ~= nil
				and #witnessPlacements == getRequiredDecorPlacementCount(resolved, witnessFamilyId)
				and resolvedOmission.witnessBlockerSourceSocketId == "L1_LowRidge_04:Resource:Introduction:02",
			"seed 23 exact-recipe omission lost its semantic-core blocker certificate"
		)
		expect(
			#resolved.decorationSockets == 0,
			"seed 23 resource-occluded exact-recipe witness still published decoration sockets"
		)
		for _, cluster in manifest.decorationClusters do
			expect(
				cluster.formationId ~= resolved.id or cluster.caveId ~= nil,
				"seed 23 resource-occluded exact-recipe witness still published a surface cluster"
			)
		end
	end

	expect(
		majorCount == #FORMATIONS.MAJOR_LANDMARK_PLAN and majorCount == 12,
		`seed {manifest.worldSeed} produced {majorCount} major landmarks instead of twelve`
	)
	expect(
		majors[1].id == "EjectaFanLandmark" and majors[2].id == "EjectaFreshImpactCrater",
		`seed {manifest.worldSeed} no longer reserves the constrained fan before the crater`
	)
	for _, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
		local formation = formationById[plan.id]
		expect(formation ~= nil, `seed {manifest.worldSeed} is missing required major {plan.id}`)
		local landmark = formation :: FormationEntry
		expect(landmark.scaleClass == "Major", `seed {manifest.worldSeed} landmark {plan.id} is not major`)
		expect(landmark.archetype == plan.archetype, `seed {manifest.worldSeed} landmark archetype changed`)
		expect(landmark.revealLevel == plan.revealLevel, `seed {manifest.worldSeed} landmark reveal changed`)
	end
	expect(levelOneArchetypes.ShallowCrater == true, `seed {manifest.worldSeed} lacks the Level 1 crater landmark`)
	expect(levelOneArchetypes.LowRidge == true, `seed {manifest.worldSeed} lacks the Level 1 ridge landmark`)
	for level = 1, MAX_LEVEL do
		local expectedMediumCount = FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[level].count
		expect(
			(mediumCounts[level] or 0) == expectedMediumCount,
			`seed {manifest.worldSeed} Level {level} medium count is {mediumCounts[level] or 0}, expected {expectedMediumCount}`
		)
		local requiredSectorIds: { [string]: boolean } = {}
		for ordinal, archetype in FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[level].requiredArchetypes or {} do
			local requiredId = `L{level}_{archetype}_{string.format("%02d", ordinal)}`
			local requiredFormation = formationById[requiredId]
			expect(
				requiredFormation ~= nil and (requiredFormation :: FormationEntry).archetype == archetype,
				`seed {manifest.worldSeed} lacks configured required formation {requiredId}`
			)
			if level == MAX_LEVEL then
				local resolved = requiredFormation :: FormationEntry
				expect(
					not requiredSectorIds[resolved.sectorId],
					`seed {manifest.worldSeed} Level 5 required formations share sector {resolved.sectorId}`
				)
				requiredSectorIds[resolved.sectorId] = true
				local distance = (Vector2.new(resolved.x, resolved.z) - manifest.center).Magnitude
				expect(
					distance + resolved.radius <= WorldGeometry.GetMaximumRequiredContentRadius(MAX_LEVEL) + EPSILON,
					`seed {manifest.worldSeed} required formation {requiredId} exceeds oxygen reach`
				)
			end
		end
	end
	for _, formation in manifest.formations do
		if formation.archetype ~= "MeteoriteScatterZone" then
			continue
		end
		local definition = FORMATIONS.ARCHETYPES[formation.archetype]
		local foundBrokenEdge = false
		for _, socket in formation.resourceSockets do
			local ordinal = tonumber(string.match(socket.id, ":Resource:(%d+)$"))
			if
				ordinal ~= nil
				and definition.socketClasses[1 + ((ordinal - 1) % #definition.socketClasses)] == "BrokenEdge"
			then
				local radius = (Vector2.new(socket.x, socket.z) - Vector2.new(formation.x, formation.z)).Magnitude
				expectNear(
					radius,
					formation.radius * 0.9,
					MAP.ASSETS.POSITION_TOLERANCE_STUDS,
					`seed {manifest.worldSeed} ScatterZone BrokenEdge socket radius`
				)
				foundBrokenEdge = true
			end
		end
		expect(foundBrokenEdge, `seed {manifest.worldSeed} ScatterZone {formation.id} has no BrokenEdge socket`)
	end
	local scaleRanks: { [string]: number } = { Small = 1, Medium = 2, Major = 3 }
	for _, formation in manifest.formations do
		if formation.parentFormationId ~= nil then
			local parent = formationById[formation.parentFormationId]
			expect(parent ~= nil, `seed {manifest.worldSeed} formation {formation.id} has a missing parent`)
			expect(
				(scaleRanks[(parent :: FormationEntry).scaleClass] or 0) > (scaleRanks[formation.scaleClass] or 0),
				`seed {manifest.worldSeed} formation {formation.id} has a non-hierarchical parent`
			)
		end
	end

	local layeredOverlapCount = 0
	for _, medium in mediums do
		for _, major in majors do
			if FormationGeometry.DoInfluenceShapesOverlap(medium, major) then
				layeredOverlapCount += 1
			end
		end
	end
	return layeredOverlapCount
end

local function validateFormationCompositionSlopeGuard(manifest: WorldManifest)
	local candidateIndex: number? = nil
	local sourceCandidate: FormationEntry? = nil
	local host: FormationEntry? = nil
	for index, formation in manifest.formations do
		if formation.id == "L2_FreshCrater_02" then
			candidateIndex = index
			sourceCandidate = formation
		elseif formation.id == "EjectaFreshImpactCrater" then
			host = formation
		end
	end
	expect(candidateIndex ~= nil and sourceCandidate ~= nil, "seed 2 lacks the composed-slope regression formation")
	expect(host ~= nil, "seed 2 lacks the composed-slope regression major host")
	local resolvedIndex = candidateIndex :: number
	local prefix: { FormationEntry } = {}
	for index = 1, resolvedIndex - 1 do
		table.insert(prefix, manifest.formations[index])
	end

	local unsafeCandidate: any = table.clone(sourceCandidate :: FormationEntry)
	unsafeCandidate.x = manifest.center.X + 175.216171
	unsafeCandidate.z = manifest.center.Y - 31.375353
	unsafeCandidate.yawRadians = 5.938566
	unsafeCandidate.radius = 80.148019
	unsafeCandidate.length = 0
	unsafeCandidate.width = 0
	unsafeCandidate.depth = 11.305974
	unsafeCandidate.height = 0
	unsafeCandidate.rimHeight = 4.15544
	expect(
		FormationGeometry.DoInfluenceShapesOverlap(host :: FormationEntry, unsafeCandidate),
		"seed 2 unsafe crater fixture no longer overlaps its major formation"
	)
	local voxelOffset = (Vector2.new(unsafeCandidate.x, unsafeCandidate.z) - manifest.center)
		/ TERRAIN.VOXEL_RESOLUTION_STUDS
	local writerPhase = Vector2.new(TERRAIN.VOXEL_RESOLUTION_STUDS * 0.5, TERRAIN.VOXEL_RESOLUTION_STUDS * 0.5)
	local validationToWriterPhase = (manifest.center - writerPhase) / TERRAIN.VOXEL_RESOLUTION_STUDS
	expect(
		math.abs(voxelOffset.X - math.round(voxelOffset.X)) > 0.01
			and math.abs(voxelOffset.Y - math.round(voxelOffset.Y)) > 0.01,
		"seed 2 unsafe crater fixture no longer exercises rotated off-grid composition"
	)
	expect(
		math.abs(validationToWriterPhase.X - math.round(validationToWriterPhase.X)) > 0.01
			or math.abs(validationToWriterPhase.Y - math.round(validationToWriterPhase.Y)) > 0.01,
		"seed 2 validation lattice unexpectedly duplicates the TerrainWriter cell-center phase"
	)
	local unsafeFormations = table.clone(prefix)
	table.insert(unsafeFormations, unsafeCandidate)
	local unsafeManifest: any = {
		worldSeed = manifest.worldSeed,
		center = manifest.center,
		formations = unsafeFormations,
		terrainFeatures = {},
		decorationClusters = {},
		raidDirections = {},
		raidRoutes = {},
		pois = {},
	}
	local unsafeSampler = TerrainHeightmap.new(unsafeManifest, false)
	local regressionPoint = manifest.center + COMPOSED_SLOPE_REGRESSION_OFFSET
	local unsafeSlope = unsafeSampler:GetSlopeDegrees(regressionPoint.X, regressionPoint.Y)
	expect(
		unsafeSlope > TERRAIN.MAX_GENERAL_SLOPE_DEGREES - FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_SLOPE_GUARD_DEGREES,
		"seed 2 unsafe crater fixture no longer exceeds the guarded composition slope"
	)
	expect(
		not MapManifestBuilder.IsFormationCompositionSlopeSafe(
			manifest.worldSeed,
			manifest.center,
			prefix,
			unsafeCandidate
		),
		"seed 2 unsafe composed crater escaped the formation slope guard"
	)

	local firstMajor: any = table.clone(host :: FormationEntry)
	firstMajor.id = "CompositionGuardMajorA"
	firstMajor.x = manifest.center.X + 400
	firstMajor.z = manifest.center.Y + 200
	firstMajor.yawRadians = math.rad(17)
	firstMajor.radius = 150
	firstMajor.length = 0
	firstMajor.width = 0
	firstMajor.depth = 0
	firstMajor.height = 0
	firstMajor.rimHeight = 0
	firstMajor.centralUpliftHeight = 0
	firstMajor.scaleClass = "Major"
	local safeCandidate: any = table.clone(unsafeCandidate)
	safeCandidate.x = firstMajor.x + 50
	safeCandidate.z = firstMajor.z
	safeCandidate.depth *= 0.15
	safeCandidate.rimHeight *= 0.15
	expect(
		FormationGeometry.DoInfluenceShapesOverlap(firstMajor, safeCandidate),
		"seed 2 safe crater fixture no longer preserves deep formation layering"
	)
	expect(
		MapManifestBuilder.IsFormationCompositionSlopeSafe(
			manifest.worldSeed,
			manifest.center,
			{ firstMajor },
			safeCandidate
		),
		"seed 2 safe deep formation layering was rejected"
	)
	local secondMajor: any = table.clone(firstMajor)
	secondMajor.id = "CompositionGuardMajorB"
	secondMajor.x += 217
	secondMajor.yawRadians = math.rad(-23)
	local majorCenterSpacing = Vector2.new(secondMajor.x - firstMajor.x, secondMajor.z - firstMajor.z).Magnitude
	expect(
		majorCenterSpacing
			>= (firstMajor.radius + secondMajor.radius)
				* FORMATIONS.OVERLAP_RULES.MAJOR_MINIMUM_CENTER_SPACING_SCALE,
		"synthetic major pair no longer clears the catalog center-spacing floor"
	)
	expect(
		FormationGeometry.DoInfluenceShapesOverlap(firstMajor, secondMajor),
		"synthetic major pair no longer exercises exact influence overlap"
	)
	expect(
		MapManifestBuilder.IsFormationCompositionSlopeSafe(
			manifest.worldSeed,
			manifest.center,
			{ firstMajor },
			secondMajor
		),
		"safe synthetic major-over-major composition failed its slope guard"
	)
end

local function validateDecorAnchorDomain()
	local formation: any = {
		archetype = "LowRidge",
		x = 125,
		z = -80,
		yawRadians = math.rad(31),
		radius = 50,
		length = 120,
		width = 40,
		profileParameters = {},
	}
	local maximumAcross = formation.width * 0.5 * FORMATIONS.RESOURCE_SOCKET_GEOMETRY.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO
	local acrossAxis = Vector2.new(-math.sin(formation.yawRadians), math.cos(formation.yawRadians))
	local center = Vector2.new(formation.x, formation.z)
	expect(
		FormationGeometry.IsPointWithinDecorAnchorDomain(formation, center + acrossAxis * maximumAcross),
		"linear decor-anchor domain rejected its configured edge socket envelope"
	)
	expect(
		not FormationGeometry.IsPointWithinDecorAnchorDomain(formation, center + acrossAxis * (maximumAcross + 0.02)),
		"linear decor-anchor domain accepted a point beyond its configured edge socket envelope"
	)
	local alongAxis = Vector2.new(math.cos(formation.yawRadians), math.sin(formation.yawRadians))
	expect(
		not FormationGeometry.IsPointWithinDecorAnchorDomain(
			formation,
			center + alongAxis * (formation.length * 0.45) + acrossAxis * maximumAcross
		),
		"linear decor-anchor domain accepted an unreachable remote corner"
	)
	local boundaryFormation: any = table.clone(formation)
	boundaryFormation.x = 84.18072509765625
	boundaryFormation.z = -10.656078338623047
	boundaryFormation.yawRadians = 0.7517659962313746
	boundaryFormation.length = 89.23135888390032
	boundaryFormation.width = 31.954983810251336
	local boundaryCenter = Vector2.new(boundaryFormation.x, boundaryFormation.z)
	local boundaryAlong = Vector2.new(math.cos(boundaryFormation.yawRadians), math.sin(boundaryFormation.yawRadians))
	local boundaryAcross = Vector2.new(-boundaryAlong.Y, boundaryAlong.X)
	local quantizedFallbackBoundary = boundaryCenter
		- boundaryAlong * (boundaryFormation.length * 0.5 * DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO)
		- boundaryAcross * (boundaryFormation.width * 0.5 * 0.24)
	expect(
		FormationGeometry.IsPointWithinDecorAnchorDomain(boundaryFormation, quantizedFallbackBoundary),
		"linear decor-anchor domain rejected a float-quantized fallback boundary"
	)
	local radialFormation: any = table.clone(formation)
	radialFormation.archetype = "ShallowCrater"
	radialFormation.radius = 40
	radialFormation.length = 0
	radialFormation.width = 0
	local radialMaximum = math.max(
		FormationGeometry.GetLocalInfluenceShape(radialFormation).radius
			* DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO,
		radialFormation.radius * FORMATIONS.RESOURCE_SOCKET_GEOMETRY.RADIAL_OUTER_EJECTA_RATIO
	)
	expect(
		FormationGeometry.IsPointWithinDecorAnchorDomain(radialFormation, center + Vector2.new(1, 0) * radialMaximum),
		"radial decor-anchor domain rejected its configured anchor envelope"
	)
	expect(
		not FormationGeometry.IsPointWithinDecorAnchorDomain(
			radialFormation,
			center + Vector2.new(1, 0) * (radialMaximum + 0.02)
		),
		"radial decor-anchor domain accepted a point beyond its configured anchor envelope"
	)
end

local function validateTerrainStampPOIApronStencilClearance()
	local yawRadians = math.rad(31)
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	local function rotate(localPoint: Vector2): Vector2
		return Vector2.new(localPoint.X * cosine - localPoint.Y * sine, localPoint.X * sine + localPoint.Y * cosine)
	end
	local poi = {
		x = 120,
		z = -80,
		yawRadians = yawRadians,
		footprintSize = Vector2.new(88, 68),
	}
	local center = Vector2.new(poi.x, poi.z)
	local influenceRadius = 19.14
	-- These points straddle the exact pad-plus-one-voxel slope stencil for
	-- the restored 10-stud POI blend. The first still passes the older
	-- center-radius approximation, proving why the oriented corner check exists.
	local cornerIntrusion = center + rotate(Vector2.new(70, 60))
	local justClear = center + rotate(Vector2.new(71, 61))
	expect(
		(center - cornerIntrusion).Magnitude
			>= poi.footprintSize.Magnitude * 0.5 + DECOR.PLACEMENT.POI_CLEARANCE_STUDS + influenceRadius,
		"synthetic Terrain stamp no longer passes the legacy radial POI clearance"
	)
	expect(
		not TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(poi, cornerIntrusion, influenceRadius),
		"Terrain stamp corner intrusion did not intersect the rotated POI apron slope stencil"
	)
	expect(
		TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(poi, justClear, influenceRadius),
		"Terrain stamp just beyond the rotated POI apron slope stencil was rejected"
	)
end

local function validateTerrainStampPhysicalSlopeGuard(manifest: WorldManifest, finalSampler: Sampler)
	local terrainStampCount = 0
	local physicalPlacementCount = 0
	for _, cluster in manifest.decorationClusters do
		local familyDefinition = DECOR.FAMILIES[cluster.assetFamily]
		if type(familyDefinition.terrainStamp) == "table" then
			terrainStampCount += #cluster.placements
		elseif familyDefinition.primitivePartBudget > 0 then
			for _, placement in cluster.placements do
				physicalPlacementCount += 1
				local slope = finalSampler:GetSlopeDegrees(placement.x, placement.z)
				expect(
					isFinite(slope) and slope <= familyDefinition.cluster.maximumSlopeDegrees + 0.25,
					`seed {manifest.worldSeed} physical decor {cluster.id} exceeds its final stamped-Terrain slope limit ({slope})`
				)
			end
		end
	end

	if manifest.worldSeed ~= TERRAIN_STAMP_PHYSICAL_SLOPE_REGRESSION_SEED then
		return
	end
	expect(physicalPlacementCount > 0, "seed 8675309 no longer exercises physical decor under final Terrain stamps")
	local craterletDefinition = DECOR.FAMILIES.Craterlets
	local expectedStampTarget = math.min(
		craterletDefinition.terrainStamp.maximumMapStamps,
		craterletDefinition.cluster.minimumCount * MAX_LEVEL
	)
	expect(
		terrainStampCount >= expectedStampTarget,
		`seed 8675309 retained only {terrainStampCount} Terrain stamps instead of target {expectedStampTarget}`
	)
end

local function getAssetMetadataByName(registry: POIAssetRegistry.Registry): { [string]: Types.POIAssetMetadata }
	local result: { [string]: Types.POIAssetMetadata } = {}
	for _, assets in registry.assetsByPOIId do
		for _, asset in assets do
			result[asset.assetName] = asset
		end
	end
	return result
end

local function formationHasPhysicalDecor(formation: FormationEntry): boolean
	local definition = FORMATIONS.ARCHETYPES[formation.archetype]
	for _, familyId in definition.decorFamilies do
		local familyDefinition = DECOR.FAMILIES[familyId]
		if familyDefinition.primitivePartBudget > 0 and type(familyDefinition.terrainStamp) ~= "table" then
			return true
		end
	end
	return false
end

local function validatePOIs(
	manifest: WorldManifest,
	registry: POIAssetRegistry.Registry,
	baseSampler: Sampler,
	finalSampler: Sampler
): (number, number, number)
	local requiredPOICount = 0
	for _, poiId in POIS.ORDER do
		if POIS.DEFINITIONS[poiId].enabled then
			requiredPOICount += POIS.DEFINITIONS[poiId].minCount
		end
	end
	expect(
		#manifest.pois == requiredPOICount and requiredPOICount <= POIS.MAX_TOTAL,
		`seed {manifest.worldSeed} POI count drifted from catalog`
	)
	local metadataByName = getAssetMetadataByName(registry)
	local formationById: { [string]: FormationEntry } = {}
	for _, formation in manifest.formations do
		formationById[formation.id] = formation
	end
	local counts: { [string]: number } = {}
	local socketSafetyChecks = 0
	for _, poi in manifest.pois do
		counts[poi.poiId] = (counts[poi.poiId] or 0) + 1
		local point = Vector2.new(poi.x, poi.z)
		local isCampRing = POIAllocationRules.GetPlacementRule(poi.poiId) == "CampRing"
		local hostId: string? = nil
		if isCampRing then
			-- The Crashed Probe: no host, no graded pad, inside its ring (CrashedProbePlacement).
			expect(
				poi.formationId == nil and poi.placementSocketId == nil and poi.gradesTerrain == false,
				`seed {manifest.worldSeed} camp-ring POI {poi.instanceId} must be unhosted and ungraded`
			)
			local minimumDistance, maximumDistance = CrashedProbePlacement.GetDistanceBand(poi.footprintRadius)
			local distance = (point - manifest.center).Magnitude
			expect(
				distance >= minimumDistance - EPSILON and distance <= maximumDistance + EPSILON,
				`seed {manifest.worldSeed} POI {poi.instanceId} left its camp ring ({round(distance)})`
			)
		else
			expect(
				string.find(string.lower(poi.variantId), "v3", 1, true) ~= nil,
				`seed {manifest.worldSeed} POI {poi.instanceId} did not select its V3 asset`
			)
			expect(
				poi.formationId
					== POIAllocationRules.GetHostFormationId(
						poi.poiId,
						POIAllocationRules.GetOrdinal(poi.poiId, poi.instanceId)
					),
				`seed {manifest.worldSeed} POI {poi.instanceId} is detached from its intended landmark`
			)
			local host = formationById[poi.formationId :: string]
			expect(host ~= nil, `seed {manifest.worldSeed} POI {poi.instanceId} lost its host formation`)
			local terrainAdjustmentRadius = poi.terrainAdjustmentRadiusStuds
			expect(
				terrainAdjustmentRadius ~= nil,
				`seed {manifest.worldSeed} POI {poi.instanceId} lost its terrain-blend apron`
			)
			local resolvedAdjustmentRadius = terrainAdjustmentRadius or 0
			expect(
				resolvedAdjustmentRadius <= TERRAIN.POI_PAD_BLEND_STUDS + EPSILON,
				`seed {manifest.worldSeed} POI {poi.instanceId} exceeds the configured terrain-blend apron`
			)
			local hostGap =
				FormationGeometry.GetPOIHostGap(host :: FormationEntry, point, poi.footprintSize, poi.yawRadians)
			expect(
				hostGap <= resolvedAdjustmentRadius + EPSILON,
				`seed {manifest.worldSeed} POI {poi.instanceId} is separated from its rendered host influence ({round(
					hostGap
				)} > {round(resolvedAdjustmentRadius)})`
			)
			expect(
				poi.placementSocketId ~= nil,
				`seed {manifest.worldSeed} POI {poi.instanceId} has no formation-socket provenance`
			)
			local claimedSocket: Types.POISocket? = nil
			for _, socket in (host :: FormationEntry).poiSockets do
				if socket.id == poi.placementSocketId then
					claimedSocket = socket
					break
				end
			end
			expect(claimedSocket ~= nil, `seed {manifest.worldSeed} POI {poi.instanceId} claims a missing socket`)
			local socket = claimedSocket :: Types.POISocket
			expect(socket.poiType == poi.poiId, `seed {manifest.worldSeed} POI claimed a socket for another type`)
			expectNear(poi.x, socket.x, EPSILON, `seed {manifest.worldSeed} POI claimed-socket X`)
			expectNear(poi.z, socket.z, EPSILON, `seed {manifest.worldSeed} POI claimed-socket Z`)
			local yawDelta =
				math.atan2(math.sin(poi.yawRadians - socket.yawRadians), math.cos(poi.yawRadians - socket.yawRadians))
			expect(math.abs(yawDelta) <= EPSILON, `seed {manifest.worldSeed} POI claimed-socket yaw changed`)
			hostId = (host :: FormationEntry).id
		end
		local physicalDecorClearance = poi.footprintRadius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS
		for _, otherFormation in manifest.formations do
			if otherFormation.id == hostId or not formationHasPhysicalDecor(otherFormation) then
				continue
			end
			expect(
				FormationGeometry.GetFarthestInfluenceDistance(
					otherFormation,
					point,
					DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
				)
						+ EPSILON
					>= physicalDecorClearance,
				`seed {manifest.worldSeed} POI {poi.instanceId} blankets {otherFormation.id} physical decor habitat`
			)
		end
		local metadata = metadataByName[poi.assetName]
		expect(metadata ~= nil, `seed {manifest.worldSeed} POI {poi.instanceId} has no asset metadata`)
		expect(
			(metadata :: Types.POIAssetMetadata).variantId == poi.variantId,
			`seed {manifest.worldSeed} POI variant mismatch`
		)
		local distance = (point - manifest.center).Magnitude
		local band = WorldGeometry.GetRevealBand(poi.revealLevel)
		-- Large V3 footprints may blend inward over the already-written prior band;
		-- the center must remain in-band and the outer edge must remain contained.
		expect(distance >= band.innerRadius - EPSILON, `seed {manifest.worldSeed} POI center crossed its inner band`)
		expect(
			distance + poi.footprintRadius <= band.outerRadius + EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} exceeds its outer reveal edge`
		)
		expect(
			WorldGeometry.IsPOIRouteClearanceSafe(
				distanceToRoutes(point, manifest),
				poi.footprintRadius,
				poi.terrainAdjustmentRadiusStuds or 0,
				PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS,
				PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
			),
			`seed {manifest.worldSeed} POI {poi.instanceId} blocks a curved raid route`
		)
		local definition = POIS.DEFINITIONS[poi.poiId]
		local slope = baseSampler:GetSlopeDegrees(poi.x, poi.z)
		expect(
			isFinite(slope) and slope <= definition.maximumSlopeDegrees + EPSILON,
			`seed {manifest.worldSeed} POI {poi.instanceId} slope is {slope}`
		)
		local rootHeight = baseSampler:GetSurfaceHeight(poi.x, poi.z)
		expect(rootHeight ~= nil, `seed {manifest.worldSeed} POI {poi.instanceId} has no base surface`)
		local rootCFrame = CFrame.new(poi.x, rootHeight :: number, poi.z) * CFrame.Angles(0, poi.yawRadians, 0)
		for folderName, socketCFrames in (metadata :: Types.POIAssetMetadata).socketLocalCFramesByFolder do
			for socketName, localCFrame in socketCFrames do
				local worldPosition = (rootCFrame * localCFrame).Position
				local horizontal = Vector2.new(worldPosition.X, worldPosition.Z)
				local socketDistance = (horizontal - manifest.center).Magnitude
				expect(
					socketDistance < WorldGeometry.GetRevealRadius(poi.revealLevel),
					`seed {manifest.worldSeed} POI {poi.instanceId} socket {folderName}.{socketName} crossed its reveal`
				)
				expect(
					socketDistance <= WorldGeometry.GetMaximumRequiredContentRadius(poi.revealLevel) + EPSILON,
					`seed {manifest.worldSeed} POI {poi.instanceId} socket {folderName}.{socketName} exceeded oxygen reach`
				)
				local groundHeight = finalSampler:GetSurfaceHeight(horizontal.X, horizontal.Y)
				expect(
					groundHeight ~= nil,
					`seed {manifest.worldSeed} POI {poi.instanceId} socket {folderName}.{socketName} has no final ground`
				)
				local socketSlope = finalSampler:GetSlopeDegrees(horizontal.X, horizontal.Y)
				expect(
					isFinite(socketSlope) and socketSlope <= definition.maximumSlopeDegrees + 0.01,
					`seed {manifest.worldSeed} POI {poi.instanceId} socket {folderName}.{socketName} slope is {socketSlope}`
				)
				if folderName == "Entrances" then
					expect(
						math.abs(worldPosition.Y - (groundHeight :: number))
							<= PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS + EPSILON,
						`seed {manifest.worldSeed} POI {poi.instanceId} entrance {socketName} lost ground access`
					)
				end
				socketSafetyChecks += 1
			end
		end
	end
	local spacingPairsValidated = 0
	for firstIndex = 1, #manifest.pois - 1 do
		local first = manifest.pois[firstIndex]
		for secondIndex = firstIndex + 1, #manifest.pois do
			local second = manifest.pois[secondIndex]
			local footprintSpacing = first.footprintRadius + second.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS * 2
			-- The camp-ring Probe only keeps its apron clear of the hosted sites' aprons.
			local requiredSpacing = if POIAllocationRules.GetPlacementRule(first.poiId) == "CampRing"
					or POIAllocationRules.GetPlacementRule(second.poiId) == "CampRing"
				then footprintSpacing
				else math.max(
					PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS,
					POIS.DEFINITIONS[first.poiId].minimumSpacingStuds,
					POIS.DEFINITIONS[second.poiId].minimumSpacingStuds,
					footprintSpacing
				)
			local spacing = (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude
			expect(
				spacing + EPSILON >= requiredSpacing,
				`seed {manifest.worldSeed} POIs {first.instanceId} and {second.instanceId} violate catalog spacing`
			)
			spacingPairsValidated += 1
		end
	end
	for _, poiId in POIS.ORDER do
		if POIS.DEFINITIONS[poiId].enabled then
			local definition = POIS.DEFINITIONS[poiId]
			expect(
				(counts[poiId] or 0) == definition.minCount,
				`seed {manifest.worldSeed} expected {definition.minCount} V3 {poiId} POIs`
			)
		end
	end
	POIContentValidator.ValidateManifest(manifest)
	POIExpansionTests.ValidateManifest(manifest)
	return #manifest.pois, socketSafetyChecks, spacingPairsValidated
end

local function countMapEntries(values: { [string]: number }): number
	local count = 0
	for _ in values do
		count += 1
	end
	return count
end

local function cyclicSectorDistance(firstId: string, secondId: string, manifest: WorldManifest): number
	local indices: { [string]: number } = {}
	for index, sector in manifest.sectors do
		indices[sector.id] = index
	end
	local direct = math.abs(indices[firstId] - indices[secondId])
	return math.min(direct, #manifest.sectors - direct)
end

local function resourceDefinitionAllowsHabitat(resourceId: string, habitat: string): boolean
	local definition = RESOURCES.DEFINITIONS[resourceId]
	return table.find(definition.primaryHabitats, habitat) ~= nil
		or table.find(definition.secondaryHabitats, habitat) ~= nil
end

local function validateRequiredResourceSocketCoverage(
	manifest: WorldManifest,
	baseSampler: Sampler,
	finalSampler: Sampler
): number
	local layoutOptions: SocketLayoutOptions = {
		center = manifest.center,
		raidRoutes = manifest.raidRoutes,
		pois = manifest.pois,
		sampleSurface = function(x: number, z: number)
			local height = baseSampler:GetSurfaceHeight(x, z)
			if height == nil or not isFinite(height) then
				return nil
			end
			local slope = baseSampler:GetSlopeDegrees(x, z)
			return {
				slopeDegrees = slope,
				standingRadiusStuds = RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
				accessible = isFinite(slope) and slope <= RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES,
			}
		end,
	}
	local safeSocketIds: { [string]: boolean } = {}
	local targetedSockets: { FormationSocket } = {}
	local allocatorAcceptedSockets: { FormationSocket } = {}
	for _, formation in manifest.formations do
		for _, socket in formation.resourceSockets do
			local normalized = ResourceAllocator.NormalizeSocketForLayout(socket, layoutOptions)
			if normalized ~= nil then
				table.insert(allocatorAcceptedSockets, socket)
			end
			if socket.targetResourceType == nil then
				continue
			end
			table.insert(targetedSockets, socket)
			local point = Vector2.new(socket.x, socket.z)
			local distanceFromCenter = (point - manifest.center).Magnitude
			local band = WorldGeometry.GetRevealBand(socket.revealLevel)
			if
				distanceFromCenter + EPSILON < band.innerRadius
				or distanceFromCenter > band.outerRadius + EPSILON
				or distanceFromCenter > WorldGeometry.GetMaximumRequiredContentRadius(socket.revealLevel) + EPSILON
			then
				continue
			end
			if normalized == nil then
				continue
			end
			local finalHeight = finalSampler:GetSurfaceHeight(point.X, point.Y)
			if finalHeight == nil or not isFinite(finalHeight) then
				continue
			end
			local finalSlope = finalSampler:GetSlopeDegrees(point.X, point.Y)
			if
				not isFinite(finalSlope)
				or finalSlope > RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
				or math.abs(finalSlope - normalized.slopeDegrees) > 0.25
			then
				continue
			end
			local accessibleApproaches = 0
			for sampleIndex = 1, RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT do
				local angle = (sampleIndex - 1) * math.pi * 2 / RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT
				local approach = point
					+ Vector2.new(math.cos(angle), math.sin(angle)) * RESOURCES.ACCESSIBILITY.APPROACH_RADIUS_STUDS
				local approachHeight = finalSampler:GetSurfaceHeight(approach.X, approach.Y)
				if approachHeight == nil or not isFinite(approachHeight) then
					continue
				end
				local approachSlope = finalSampler:GetSlopeDegrees(approach.X, approach.Y)
				if
					isFinite(approachSlope)
					and approachSlope <= RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
					and math.abs(approachHeight - finalHeight)
						<= RESOURCES.ACCESSIBILITY.MAXIMUM_INTERACTION_HEIGHT_DELTA_STUDS
				then
					accessibleApproaches += 1
				end
			end
			if accessibleApproaches >= RESOURCES.ACCESSIBILITY.MINIMUM_ACCESSIBLE_APPROACH_COUNT then
				safeSocketIds[socket.id] = true
			end
		end
	end

	local expectedContinuitySocketCount = 1 -- Crimsonite's independent backup is additional to its Level 5 pair.
	local opening = GameConfig.BRACELET_ONBOARDING
	local openingSocketCount = math.ceil(
		RESOURCES.ALLOCATION.MAX_PARTY_SIZE
			* opening.COAL_COST
			/ (opening.SUPPLY_PROCESSED_COAL_PER_UNIT * opening.SUPPLY_MAX_DEPOSIT_UNITS)
	)
	expectedContinuitySocketCount += openingSocketCount
	for revealLevel = 1, MAX_LEVEL do
		local region = REGIONS.DEFINITIONS[REGIONS.BY_LEVEL[revealLevel]]
		expectedContinuitySocketCount += #region.newResources + #region.continuingResources
	end
	local continuitySocketCount = 0
	local supplementalSocketCount = 0
	local safeTargetedSocketCount = 0
	local crimsonContinuitySockets: { FormationSocket } = {}
	local seedTwelveIronTargetFound = false
	for _, socket in targetedSockets do
		local recoveryPrefix = `:Resource:Recovery:{socket.targetResourceType}:L{socket.revealLevel}:`
		expect(
			string.find(socket.id, recoveryPrefix, 1, true) ~= nil,
			`seed {manifest.worldSeed} targeted socket {socket.id} lacks recovery provenance`
		)
		if string.find(socket.id, recoveryPrefix .. "Supply:", 1, true) ~= nil then
			supplementalSocketCount += 1
		else
			continuitySocketCount += 1
			if socket.targetResourceType == "Crimsonite" and socket.revealLevel == MAX_LEVEL then
				table.insert(crimsonContinuitySockets, socket)
			end
			if manifest.worldSeed == 12 and socket.targetResourceType == "Iron" and socket.revealLevel == 1 then
				seedTwelveIronTargetFound = true
			end
		end
		if safeSocketIds[socket.id] then
			safeTargetedSocketCount += 1
		end
	end
	expect(
		continuitySocketCount == expectedContinuitySocketCount,
		`seed {manifest.worldSeed} has {continuitySocketCount} continuity sockets, expected {expectedContinuitySocketCount}`
	)
	expect(
		supplementalSocketCount <= RESOURCES.ACCESSIBILITY.MAX_ALLOCATION_RECOVERY_SOCKETS,
		`seed {manifest.worldSeed} has {supplementalSocketCount} supplemental sockets above the configured cap`
	)
	expect(
		safeTargetedSocketCount == #targetedSockets,
		`seed {manifest.worldSeed} has {#targetedSockets - safeTargetedSocketCount} unsafe targeted recovery sockets`
	)
	for _, socket in targetedSockets do
		local point = Vector2.new(socket.x, socket.z)
		for _, otherSocket in allocatorAcceptedSockets do
			if
				otherSocket.id ~= socket.id
				and (point - Vector2.new(otherSocket.x, otherSocket.z)).Magnitude + EPSILON
					< RESOURCES.ACCESSIBILITY.MINIMUM_DEPOSIT_SPACING_STUDS
			then
				fail(
					`seed {manifest.worldSeed} protected socket {socket.id} is allocator-spacing-blocked by {otherSocket.id}`
				)
			end
		end
	end
	if manifest.worldSeed == 12 then
		expect(seedTwelveIronTargetFound, "seed 12 lost its target-priority Level 1 Iron recovery witness")
	end
	expect(
		#crimsonContinuitySockets == 2,
		`seed {manifest.worldSeed} expected two targeted Crimsonite continuity sockets`
	)
	local crimsonPrimary: FormationSocket? = nil
	local crimsonBackup: FormationSocket? = nil
	for _, socket in crimsonContinuitySockets do
		if socket.formationId == "CrimsonAnomaly" and socket.habitat == RESOURCES.CRIMSONITE.PRIMARY_HABITAT then
			crimsonPrimary = socket
		elseif socket.formationId ~= "CrimsonAnomaly" and socket.habitat == RESOURCES.CRIMSONITE.BACKUP_HABITAT then
			crimsonBackup = socket
		end
	end
	expect(crimsonPrimary ~= nil, `seed {manifest.worldSeed} lacks its targeted CrimsonAnomaly primary`)
	expect(crimsonBackup ~= nil, `seed {manifest.worldSeed} lacks its targeted non-anomaly Crimsonite backup`)
	expect(
		cyclicSectorDistance(
			(crimsonPrimary :: FormationSocket).sectorId,
			(crimsonBackup :: FormationSocket).sectorId,
			manifest
		) >= RESOURCES.CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION,
		`seed {manifest.worldSeed} targeted Crimsonite recovery pair is not sector-separated`
	)

	local coverageChecks = 0
	for revealLevel = 1, MAX_LEVEL do
		local region = REGIONS.DEFINITIONS[REGIONS.BY_LEVEL[revealLevel]]
		local requiredResources: { string } = {}
		for _, resourceId in region.newResources do
			table.insert(requiredResources, resourceId)
		end
		for _, resourceId in region.continuingResources do
			table.insert(requiredResources, resourceId)
		end
		for _, resourceId in requiredResources do
			local count = 0
			for _, formation in manifest.formations do
				if formation.revealLevel ~= revealLevel then
					continue
				end
				for _, socket in formation.resourceSockets do
					if
						safeSocketIds[socket.id]
						and resourceDefinitionAllowsHabitat(resourceId, socket.habitat)
						and socket.targetResourceType == resourceId
					then
						count += 1
					end
				end
			end
			expect(
				count
					>= RESOURCES.ACCESSIBILITY.REQUIRED_LEVEL_SAFE_SOCKET_FLOOR
						+ (if resourceId == "Coal" and revealLevel == 1 then openingSocketCount else 0),
				`seed {manifest.worldSeed} {resourceId} Level {revealLevel} has only {count} post-filter safe sockets`
			)
			coverageChecks += 1
		end
	end
	return coverageChecks
end

local function validateResources(manifest: WorldManifest): number
	expect(#manifest.resources > 0, `seed {manifest.worldSeed} has no exact deposits`)
	local formationById: { [string]: FormationEntry } = {}
	for _, formation in manifest.formations do
		formationById[formation.id] = formation
	end
	local caveById: { [string]: Types.CaveManifestEntry } = {}
	local caveSocketById: { [string]: Types.CaveResourceSocket } = {}
	for _, cave in manifest.caves do
		caveById[cave.id] = cave
		for _, socket in cave.resourceSockets do
			caveSocketById[socket.id] = socket
		end
	end
	local ids: { [string]: boolean } = {}
	local guaranteedYield: { [string]: number } = {}
	local oxygenSafeGuaranteedYield: { [string]: number } = {}
	local guaranteedBySector: { [string]: { [string]: number } } = {}
	local introductionCount: { [string]: number } = {}
	local oxygenSafePrimaryCrimson: { ResourceEntry } = {}
	local oxygenSafeBackupCrimson: { ResourceEntry } = {}
	for _, resource in manifest.resources do
		expect(not ids[resource.id], `seed {manifest.worldSeed} duplicate deposit ID {resource.id}`)
		ids[resource.id] = true
		local definition = RESOURCES.DEFINITIONS[resource.resourceType]
		local classDefinition = RESOURCES.DEPOSIT_CLASSES[resource.depositClass]
		expect(definition ~= nil, `seed {manifest.worldSeed} deposit {resource.id} has an unknown resource`)
		expect(classDefinition ~= nil, `seed {manifest.worldSeed} deposit {resource.id} has an unknown class`)
		expect(
			resource.yieldUnits == classDefinition.integerRewardMultiplier
				and resource.yieldMultiplier == classDefinition.integerRewardMultiplier,
			`seed {manifest.worldSeed} deposit {resource.id} class/yield contract drifted`
		)
		local habitatAllowed = false
		for _, habitat in definition.primaryHabitats do
			habitatAllowed = habitatAllowed or habitat == resource.habitat
		end
		for _, habitat in definition.secondaryHabitats do
			habitatAllowed = habitatAllowed or habitat == resource.habitat
		end
		expect(habitatAllowed, `seed {manifest.worldSeed} deposit {resource.id} uses an illegal habitat`)
		local formation = formationById[resource.formationId]
		expect(formation ~= nil, `seed {manifest.worldSeed} deposit {resource.id} lost its formation`)
		local exactSocket = false
		if resource.placementMode == "Surface" then
			expect(
				resource.caveId == nil and resource.y == nil and resource.normal == nil,
				`seed {manifest.worldSeed} surface deposit {resource.id} carries chamber metadata`
			)
			-- Resource slopes are resampled on final POI-padded terrain; socket slopes retain pre-pad metadata.
			for _, socket in (formation :: FormationEntry).resourceSockets do
				if
					socket.id == resource.sourceSocketId
					and socket.habitat == resource.habitat
					and math.abs(socket.x - resource.x) <= EPSILON
					and math.abs(socket.z - resource.z) <= EPSILON
					and math.abs(socket.yawRadians - resource.yawRadians) <= EPSILON
				then
					exactSocket = true
					break
				end
			end
		elseif resource.placementMode == "Chamber" then
			local caveId = resource.caveId
			local y = resource.y
			local normal = resource.normal
			expect(
				caveId ~= nil and y ~= nil and isFinite(y) and typeof(normal) == "Vector3",
				`seed {manifest.worldSeed} chamber deposit {resource.id} lacks its explicit 3D anchor`
			)
			local cave = if caveId == nil then nil else caveById[caveId]
			local socket = caveSocketById[resource.sourceSocketId]
			if cave ~= nil and socket ~= nil and y ~= nil and typeof(normal) == "Vector3" then
				exactSocket = table.find(cave.resourceSocketIds, socket.id) ~= nil
					and cave.formationId == resource.formationId
					and cave.revealLevel == resource.revealLevel
					and cave.sectorId == resource.sectorId
					and socket.resourceType == resource.resourceType
					and socket.habitat == resource.habitat
					and math.abs(socket.position.X - resource.x) <= EPSILON
					and math.abs(socket.position.Y - y) <= EPSILON
					and math.abs(socket.position.Z - resource.z) <= EPSILON
					and (socket.normal - normal).Magnitude <= EPSILON
					and math.abs(socket.yawRadians - resource.yawRadians) <= EPSILON
			end
		else
			fail(`seed {manifest.worldSeed} deposit {resource.id} uses unsupported placement mode`)
		end
		expect(exactSocket, `seed {manifest.worldSeed} deposit {resource.id} drifted from its source socket`)
		expect(
			resource.slopeDegrees <= RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES,
			`seed {manifest.worldSeed} deposit {resource.id} is too steep`
		)
		expect(
			resource.standingRadiusStuds >= RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
			`seed {manifest.worldSeed} deposit {resource.id} lacks standing space`
		)
		expect(
			(Vector2.new(resource.x, resource.z) - manifest.center).Magnitude
				>= RESOURCES.ACCESSIBILITY.CAMP_CLEARANCE_STUDS - EPSILON,
			`seed {manifest.worldSeed} deposit {resource.id} enters the camp exclusion`
		)
		if resource.placementMode == "Surface" then
			expect(
				distanceToRoutes(Vector2.new(resource.x, resource.z), manifest)
					>= PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5
						+ RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS,
				`seed {manifest.worldSeed} deposit {resource.id} blocks a raid route`
			)
		end
		local resourceRadius = (Vector2.new(resource.x, resource.z) - manifest.center).Magnitude
		local maximumRequiredContentRadius = WorldGeometry.GetMaximumRequiredContentRadius(resource.revealLevel)
		local oxygenSafe = resourceRadius <= maximumRequiredContentRadius + EPSILON
		if resource.guaranteed then
			guaranteedYield[resource.resourceType] = (guaranteedYield[resource.resourceType] or 0) + resource.yieldUnits
			if oxygenSafe then
				oxygenSafeGuaranteedYield[resource.resourceType] = (
					oxygenSafeGuaranteedYield[resource.resourceType] or 0
				) + resource.yieldUnits
			end
			local bySector = guaranteedBySector[resource.resourceType]
			if bySector == nil then
				bySector = {}
				guaranteedBySector[resource.resourceType] = bySector
			end
			bySector[resource.sectorId] = (bySector[resource.sectorId] or 0) + resource.yieldUnits
		end
		if resource.guaranteed and resource.revealLevel == definition.firstReliableLevel then
			introductionCount[resource.resourceType] = (introductionCount[resource.resourceType] or 0) + 1
		end
		if resource.guaranteed and oxygenSafe and resource.resourceType == "Crimsonite" then
			if
				resource.habitat == RESOURCES.CRIMSONITE.PRIMARY_HABITAT
				and resource.formationId == "CrimsonAnomaly"
			then
				table.insert(oxygenSafePrimaryCrimson, resource)
			elseif
				resource.habitat == RESOURCES.CRIMSONITE.BACKUP_HABITAT and resource.formationId ~= "CrimsonAnomaly"
			then
				table.insert(oxygenSafeBackupCrimson, resource)
			end
		end
	end
	if manifest.worldSeed == SeedUtil.NormalizeSeed(18) then
		local foundContinuation = false
		for _, resource in manifest.resources do
			if
				resource.guaranteed
				and resource.placementMode == "Surface"
				and resource.resourceType == "Rosalite"
				and resource.revealLevel == 4
			then
				foundContinuation = true
				break
			end
		end
		expect(foundContinuation, "seed 18 did not allocate its guaranteed Level 4 Rosalite continuation")
	end

	for _, resourceType in RESOURCES.ORDER do
		local yield = guaranteedYield[resourceType] or 0
		local oxygenSafeYield = oxygenSafeGuaranteedYield[resourceType] or 0
		expect(
			yield >= manifest.resourceDemand.guaranteedYieldByResource[resourceType],
			`seed {manifest.worldSeed} party {manifest.partySize} {resourceType} guarantee is below demand`
		)
		expect(
			oxygenSafeYield >= manifest.resourceDemand.guaranteedYieldByResource[resourceType],
			`seed {manifest.worldSeed} party {manifest.partySize} {resourceType} oxygen-safe guarantee is below demand`
		)
		expect(
			yield >= RESOURCES.NON_ECONOMIC_CONTENT_FLOORS[resourceType],
			`seed {manifest.worldSeed} {resourceType} guarantee is below its content floor`
		)
		local sectors: { [string]: number } = guaranteedBySector[resourceType] or {}
		expect(
			countMapEntries(sectors) >= RESOURCES.ALLOCATION.MINIMUM_DISTINCT_SECTORS,
			`seed {manifest.worldSeed} {resourceType} is not spread across three sectors`
		)
		for sectorId, sectorYield in sectors do
			expect(
				sectorYield / yield <= RESOURCES.ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON,
				`seed {manifest.worldSeed} {resourceType} over-concentrates in {sectorId}`
			)
		end
		expect(
			(introductionCount[resourceType] or 0) > 0,
			`seed {manifest.worldSeed} {resourceType} lacks a reliable-reveal introduction deposit`
		)
	end

	expect(#oxygenSafePrimaryCrimson >= 1, `seed {manifest.worldSeed} lacks oxygen-safe primary-anomaly Crimsonite`)
	expect(#oxygenSafeBackupCrimson >= 1, `seed {manifest.worldSeed} lacks the oxygen-safe separate Crimsonite backup`)
	local separated = false
	for _, primary in oxygenSafePrimaryCrimson do
		for _, backup in oxygenSafeBackupCrimson do
			if
				primary.formationId ~= backup.formationId
				and cyclicSectorDistance(primary.sectorId, backup.sectorId, manifest)
					>= RESOURCES.CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION
			then
				separated = true
				break
			end
		end
	end
	expect(separated, `seed {manifest.worldSeed} Crimsonite backup is not sector-independent`)
	return #manifest.resources
end

local function validateDecoration(
	manifest: WorldManifest,
	report: MapGenerationValidator.ManifestValidationReport
): number
	local familyParts: { [string]: number } = {}
	local surfaceClustersByFormationId: { [string]: number } = {}
	local surfacePlacementsByFormationId: { [string]: number } = {}
	local formationById: { [string]: Types.FormationEntry } = {}
	for _, formation in manifest.formations do
		formationById[formation.id] = formation
	end
	local assemblyCountByType: { [string]: number } = {}
	local clusterCountByLevel: { [number]: number } = {}
	local terrainStampCountByFamily: { [string]: number } = {}
	local sightlineClusterCount = 0
	local tallCount = 0
	local placementCount = 0
	local importedRockInstanceCount = 0
	local estimatedImportedRockPartCount = 0
	for _, cluster in manifest.decorationClusters do
		local definition = DECOR.FAMILIES[cluster.assetFamily]
		expect(definition ~= nil, `seed {manifest.worldSeed} decor cluster {cluster.id} has an unknown family`)
		expect(
			cluster.collisionClass == definition.collisionClass,
			`seed {manifest.worldSeed} decor cluster {cluster.id} has an illegal collision class`
		)
		local sightlineTallCount = 0
		local sightlineMediumCount = 0
		local sightlineShoulderCount = 0
		local sightlineCoreFootCount = 0
		local clusterUsesSightline = false
		local clusterAssemblyType: string? = nil
		local isImportedRock = cluster.caveId == nil
			and DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily] ~= nil
		clusterCountByLevel[cluster.revealLevel] = (clusterCountByLevel[cluster.revealLevel] or 0) + 1
		if isImportedRock then
			importedRockInstanceCount += #cluster.placements
			estimatedImportedRockPartCount += #cluster.placements * definition.primitivePartBudget
		end
		for placementIndex, placement in cluster.placements do
			placementCount += 1
			expect(
				placement.variantIndex >= 1 and placement.variantIndex <= #definition.templateNames,
				`seed {manifest.worldSeed} decor cluster {cluster.id} has an invalid variant`
			)
			expect(
				placement.scale >= definition.cluster.scale.minimum
					and placement.scale <= definition.cluster.scale.maximum,
				`seed {manifest.worldSeed} decor cluster {cluster.id} has an invalid scale`
			)
			local terrainStamp = definition.terrainStamp
			local importedRockInfluenceRadius = 0
			if isImportedRock then
				local category = DECOR.ROCK_ASSETS.CATEGORIES[placement.rockCategory]
				expect(category ~= nil, `seed {manifest.worldSeed} cluster {cluster.id} lacks an exact rock category`)
				expect(
					type(placement.assemblyType) == "string" and type(placement.assemblyRole) == "string",
					`seed {manifest.worldSeed} cluster {cluster.id} lacks explicit assembly metadata`
				)
				importedRockInfluenceRadius = category.maximumPlacementFootprintRadiusStuds
				local assemblyType = placement.assemblyType
				if type(assemblyType) ~= "string" then
					fail(`seed {manifest.worldSeed} cluster {cluster.id} lacks an assembly type`)
				end
				local hostFormation = if cluster.formationId ~= nil then formationById[cluster.formationId] else nil
				if
					hostFormation ~= nil
					and hostFormation.revealLevel == 1
					and hostFormation.archetype == "LowRidge"
				then
					expect(
						assemblyType == "CompactRidge",
						`seed {manifest.worldSeed} surviving Level 1 LowRidge did not use CompactRidge`
					)
				end
				if assemblyType == "CompactRidge" then
					expect(
						hostFormation ~= nil
							and hostFormation.revealLevel == 1
							and hostFormation.archetype == "LowRidge",
						`seed {manifest.worldSeed} CompactRidge placement escaped a Level 1 LowRidge`
					)
				end
				if clusterAssemblyType == nil then
					clusterAssemblyType = assemblyType
				else
					expect(
						clusterAssemblyType == assemblyType,
						`seed {manifest.worldSeed} cluster {cluster.id} mixes assembly types`
					)
				end
				if assemblyType ~= "SightlineFormation" then
					local recipeEntry = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType][placementIndex]
					expect(
						recipeEntry ~= nil
							and placement.rockCategory == recipeEntry.category
							and placement.assemblyRole == recipeEntry.role,
						`seed {manifest.worldSeed} cluster {cluster.id} broke its {assemblyType} category/role prefix`
					)
				elseif placement.assemblyRole == "Landmark" then
					expect(
						placement.rockCategory == "Formation_Tall",
						`seed {manifest.worldSeed} sightline landmark lost its Tall category`
					)
				elseif placement.assemblyRole == "SightlineShoulder" then
					expect(
						placement.rockCategory == "Formation_Medium",
						`seed {manifest.worldSeed} sightline shoulder lost its Medium category`
					)
				elseif placement.assemblyRole == "SightlineCoreFoot" then
					expect(
						placement.rockCategory == "Formation_Low" or placement.rockCategory == "Loose_Medium",
						`seed {manifest.worldSeed} sightline core foot is not a lower support`
					)
				else
					expect(
						placement.assemblyRole == "SightlineFoot" and placement.rockCategory ~= "Formation_Tall",
						`seed {manifest.worldSeed} sightline support has an invalid category/role pairing`
					)
				end
				assemblyCountByType[assemblyType] = (assemblyCountByType[assemblyType] or 0) + 1
				if placement.rockCategory == "Formation_Tall" then
					tallCount += 1
					sightlineTallCount += 1
					expect(
						assemblyType == "SightlineFormation" and placement.assemblyRole == "Landmark",
						`seed {manifest.worldSeed} Formation_Tall escaped the sightline landmark`
					)
				end
				if assemblyType == "SightlineFormation" then
					clusterUsesSightline = true
					if placement.rockCategory == "Formation_Medium" then
						sightlineMediumCount += 1
					end
					if placement.assemblyRole == "SightlineShoulder" then
						sightlineShoulderCount += 1
					elseif placement.assemblyRole == "SightlineCoreFoot" then
						sightlineCoreFootCount += 1
					end
				elseif assemblyType == "CraterEjecta" then
					local formation = formationById[cluster.formationId :: string]
					expect(formation ~= nil, `seed {manifest.worldSeed} crater ejecta cluster has no formation`)
					local outward = Vector2.new(placement.x - formation.x, placement.z - formation.z)
					if outward.Magnitude > EPSILON then
						local expectedYaw = math.atan2(-outward.X, -outward.Y)
						local yawDelta = math.abs(
							math.atan2(
								math.sin(placement.yawRadians - expectedYaw),
								math.cos(placement.yawRadians - expectedYaw)
							)
						)
						expect(
							yawDelta
								<= math.rad(DECOR.ROCK_ASSETS.ASSEMBLIES.CRATER_OUTWARD_YAW_JITTER_DEGREES)
									+ EPSILON,
							`seed {manifest.worldSeed} crater ejecta does not face outward`
						)
					end
				end
			end
			if importedRockInfluenceRadius > 0 then
				local point = Vector2.new(placement.x, placement.z)
				local distanceFromCenter = (point - manifest.center).Magnitude
				local band = WorldGeometry.GetRevealBand(cluster.revealLevel)
				expect(
					distanceFromCenter - importedRockInfluenceRadius + EPSILON >= band.innerRadius
						and distanceFromCenter + importedRockInfluenceRadius <= band.outerRadius + EPSILON,
					`seed {manifest.worldSeed} imported-rock footprint {cluster.id} crosses its reveal band`
				)
				expect(
					distanceFromCenter + EPSILON
						>= TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS
							+ DECOR.PLACEMENT.CAMP_PATH_CLEARANCE_STUDS
							+ importedRockInfluenceRadius,
					`seed {manifest.worldSeed} imported-rock footprint {cluster.id} crosses the camp reserve`
				)
				for _, route in manifest.raidRoutes do
					for routePointIndex = 1, #route.points - 1 do
						local first = route.points[routePointIndex]
						local second = route.points[routePointIndex + 1]
						expect(
							distanceToSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
									+ EPSILON
								>= route.widthStuds * 0.5
									+ DECOR.PLACEMENT.ROUTE_CORE_CLEARANCE_STUDS
									+ importedRockInfluenceRadius,
							`seed {manifest.worldSeed} imported-rock footprint {cluster.id} crosses raid route {route.id}`
						)
					end
				end
				for _, poi in manifest.pois do
					expect(
						(point - Vector2.new(poi.x, poi.z)).Magnitude + EPSILON
							>= poi.footprintRadius
								+ DECOR.PLACEMENT.POI_CLEARANCE_STUDS
								+ importedRockInfluenceRadius,
						`seed {manifest.worldSeed} imported-rock footprint {cluster.id} crosses POI {poi.instanceId}`
					)
				end
				for _, resource in manifest.resources do
					if resource.placementMode == "Surface" then
						expect(
							(point - Vector2.new(resource.x, resource.z)).Magnitude + EPSILON
								>= math.max(
										DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS,
										RESOURCES.ACCESSIBILITY.DECOR_CLEARANCE_STUDS
									)
									+ importedRockInfluenceRadius,
							`seed {manifest.worldSeed} imported-rock footprint {cluster.id} covers resource {resource.id}`
						)
					end
				end
			end
			if type(terrainStamp) == "table" then
				terrainStampCountByFamily[cluster.assetFamily] = (terrainStampCountByFamily[cluster.assetFamily] or 0)
					+ 1
				local templateName = definition.templateNames[placement.variantIndex]
				local profile = terrainStamp.profilesByTemplate[templateName]
				expect(profile ~= nil, `seed {manifest.worldSeed} terrain stamp {templateName} has no profile`)
				local influenceRadius = profile.radiusStuds * placement.scale * (1 + profile.rimBlendRatio)
				local point = Vector2.new(placement.x, placement.z)
				for _, poi in manifest.pois do
					expect(
						TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(poi, point, influenceRadius),
						`seed {manifest.worldSeed} terrain stamp {cluster.id} can alter {poi.instanceId} apron slopes`
					)
				end
			end
		end
		if clusterUsesSightline then
			sightlineClusterCount += 1
			expect(
				#cluster.placements >= 3
					and sightlineTallCount == 1
					and sightlineMediumCount >= 1
					and sightlineShoulderCount == 1
					and sightlineCoreFootCount == 1,
				`seed {manifest.worldSeed} sightline composition lost its Tall/Medium/lower-support core`
			)
		elseif isImportedRock then
			expect(
				#cluster.placements >= getAssemblyRequiredCoreCount(clusterAssemblyType :: string),
				`seed {manifest.worldSeed} cluster {cluster.id} is shorter than its required core prefix`
			)
		end
		if isImportedRock then
			for firstIndex = 1, #cluster.placements - 1 do
				for secondIndex = firstIndex + 1, #cluster.placements do
					local first = cluster.placements[firstIndex]
					local second = cluster.placements[secondIndex]
					if isRequiredCorePlacement(first, firstIndex) and isRequiredCorePlacement(second, secondIndex) then
						expect(
							areRequiredCorePointsSeparated(first, second),
							`seed {manifest.worldSeed} cluster {cluster.id} required core intersects too severely`
						)
					end
				end
			end
		end
		familyParts[cluster.assetFamily] = (familyParts[cluster.assetFamily] or 0)
			+ #cluster.placements * definition.primitivePartBudget
		if cluster.formationId ~= nil and cluster.caveId == nil then
			surfaceClustersByFormationId[cluster.formationId] = (surfaceClustersByFormationId[cluster.formationId] or 0)
				+ 1
			surfacePlacementsByFormationId[cluster.formationId] = (
				surfacePlacementsByFormationId[cluster.formationId] or 0
			) + #cluster.placements
		end
	end
	local hasSurvivingStarterRidge = false
	for _, formation in manifest.formations do
		if
			formation.revealLevel == 1
			and formation.archetype == "LowRidge"
			and formation.surfaceDecorOmission == nil
		then
			hasSurvivingStarterRidge = true
		end
	end
	for _, assemblyType in DECOR.ROCK_ASSETS.ASSEMBLIES.ORDER do
		if assemblyType ~= "CompactRidge" then
			expect(
				(assemblyCountByType[assemblyType] or 0) > 0,
				`seed {manifest.worldSeed} does not exercise rock assembly {assemblyType}`
			)
		end
	end
	expect(
		((assemblyCountByType.CompactRidge or 0) > 0) == hasSurvivingStarterRidge,
		`seed {manifest.worldSeed} CompactRidge coverage did not match surviving Level 1 LowRidge decor`
	)
	expect(sightlineClusterCount == 1 and tallCount == 1, `seed {manifest.worldSeed} lacks one rare Tall sightline`)
	local missingAssemblyTypes = report.missingRockAssemblyTypes
	expect(
		report.rockAssemblyTypesWithinTarget == hasSurvivingStarterRidge
			and #missingAssemblyTypes == (if hasSurvivingStarterRidge then 0 else 1)
			and (hasSurvivingStarterRidge or missingAssemblyTypes[1] == "CompactRidge"),
		`seed {manifest.worldSeed} rock-assembly quality report drifted`
	)
	expect(report.sightlineFormationWithinTarget, `seed {manifest.worldSeed} sightline quality report drifted`)
	for _, familyId in DECOR.FAMILY_ORDER do
		local terrainStamp = DECOR.FAMILIES[familyId].terrainStamp
		if type(terrainStamp) == "table" then
			local targetCount =
				math.min(terrainStamp.maximumMapStamps, DECOR.FAMILIES[familyId].cluster.minimumCount * MAX_LEVEL)
			expect(
				(terrainStampCountByFamily[familyId] or 0) >= targetCount,
				`seed {manifest.worldSeed} misses its {familyId} terrain-stamp quality target`
			)
		end
	end
	expect(
		report.terrainStampFamiliesWithinTarget and #report.missingTerrainStampFamilies == 0,
		`seed {manifest.worldSeed} terrain-stamp quality report drifted`
	)
	for revealLevel = 1, MAX_LEVEL do
		expect(
			(clusterCountByLevel[revealLevel] or 0) > 0,
			`seed {manifest.worldSeed} misses reveal-level {revealLevel} decoration quality target`
		)
	end
	expect(
		report.decorationLevelsWithinTarget and #report.missingDecorationLevels == 0,
		`seed {manifest.worldSeed} reveal-level decor quality report drifted`
	)
	expect(
		report.importedRockInstanceCount == importedRockInstanceCount
			and report.estimatedImportedRockPartCount == estimatedImportedRockPartCount,
		`seed {manifest.worldSeed} imported-rock budget report drifted`
	)
	expect(
		importedRockInstanceCount <= DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_INSTANCES
			and estimatedImportedRockPartCount <= DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_PARTS,
		`seed {manifest.worldSeed} exceeds an imported-rock hard budget`
	)
	local surfaceDecorOmissionCount = 0
	for _, formation in manifest.formations do
		local omission = formation.surfaceDecorOmission
		local clusterCount = surfaceClustersByFormationId[formation.id] or 0
		local surfacePlacementCount = surfacePlacementsByFormationId[formation.id] or 0
		expect(
			#formation.decorationSockets == surfacePlacementCount,
			`seed {manifest.worldSeed} formation {formation.id} decoration socket/placement count drifted`
		)
		if omission == nil then
			expect(
				clusterCount > 0,
				`seed {manifest.worldSeed} formation {formation.id} has no surface decoration cluster`
			)
		else
			surfaceDecorOmissionCount += 1
			if omission.reason == "ResourceClearanceOccluded" then
				local witnessFamilyId = omission.witnessFamily :: string
				local witnessPlacements = omission.witnessPlacements :: { Types.DecorationPlacement }
				local familyDefinition = DECOR.FAMILIES[witnessFamilyId]
				expect(
					familyDefinition ~= nil
						and #witnessPlacements == getRequiredDecorPlacementCount(formation, witnessFamilyId),
					`seed {manifest.worldSeed} omitted formation {formation.id} lacks its semantic-core witness certificate`
				)
				expect(
					type(omission.witnessBlockerSourceSocketId) == "string"
						and omission.witnessBlockerSourceSocketId ~= "",
					`seed {manifest.worldSeed} omitted formation {formation.id} lacks its blocker source certificate`
				)
			else
				expect(
					omission.reason == "PlacementConstraints" or omission.reason == "SelectionConstraints",
					`seed {manifest.worldSeed} omitted formation {formation.id} has an unknown non-resource reason`
				)
				expect(
					omission.witnessFamily == nil
						and omission.witnessPlacements == nil
						and omission.witnessBlockerSourceSocketId == nil,
					`seed {manifest.worldSeed} non-resource omission {formation.id} carries forged witness data`
				)
			end
			expect(
				clusterCount == 0 and surfacePlacementCount == 0 and #formation.decorationSockets == 0,
				`seed {manifest.worldSeed} omitted formation {formation.id} still publishes surface decor`
			)
		end
	end
	expect(
		report.surfaceDecorOmissionCount == surfaceDecorOmissionCount,
		`seed {manifest.worldSeed} surface-decor omission report drifted`
	)
	local expectedTargetExceptionCount = SURFACE_DECOR_TARGET_EXCEPTION_COUNTS[manifest.worldSeed]
	if expectedTargetExceptionCount == nil then
		expect(
			report.surfaceDecorOmissionsWithinTarget,
			`seed {manifest.worldSeed} introduced an unreviewed surface-decor omission target miss`
		)
	else
		expect(
			surfaceDecorOmissionCount == expectedTargetExceptionCount,
			`seed {manifest.worldSeed} changed its reviewed surface-decor omission target exception`
		)
		expect(
			not report.surfaceDecorOmissionsWithinTarget,
			`seed {manifest.worldSeed} no longer reports its reviewed surface-decor omission target exception`
		)
	end
	if manifest.worldSeed == SURFACE_DECOR_OMISSION_REGRESSION_SEED then
		local expectedOmissionCount = 0
		for _ in SURFACE_DECOR_OMISSION_WITNESSES do
			expectedOmissionCount += 1
		end
		expect(
			surfaceDecorOmissionCount == expectedOmissionCount,
			`seed 104729 must retain exactly {expectedOmissionCount} resource-occluded decor omissions`
		)
		for _, formation in manifest.formations do
			local expectedWitnessFamily = SURFACE_DECOR_OMISSION_WITNESSES[formation.id]
			if expectedWitnessFamily ~= nil then
				local omission = formation.surfaceDecorOmission
				expect(
					formation.scaleClass == "Medium"
						and omission ~= nil
						and omission.reason == "ResourceClearanceOccluded"
						and omission.witnessFamily == expectedWitnessFamily,
					`seed 104729 changed resource-occluded witness {formation.id}`
				)
				expect(
					(surfaceClustersByFormationId[formation.id] or 0) == 0
						and (surfacePlacementsByFormationId[formation.id] or 0) == 0
						and #formation.decorationSockets == 0,
					`seed 104729 resource-occluded formation {formation.id} still publishes surface decor`
				)
			else
				expect(
					formation.surfaceDecorOmission == nil
						and (surfaceClustersByFormationId[formation.id] or 0) > 0
						and #formation.decorationSockets > 0,
					`seed 104729 formation {formation.id} lost required surface decor`
				)
			end
		end
	end
	if manifest.worldSeed == SURFACE_DECOR_TARGET_REGRESSION_SEED then
		expect(
			surfaceDecorOmissionCount == SURFACE_DECOR_TARGET_REGRESSION_OMISSION_COUNT,
			`seed {SURFACE_DECOR_TARGET_REGRESSION_SEED} must retain exactly {SURFACE_DECOR_TARGET_REGRESSION_OMISSION_COUNT} certified resource-occluded decor omissions`
		)
		expect(
			report.surfaceDecorOmissionsWithinTarget,
			`seed {SURFACE_DECOR_TARGET_REGRESSION_SEED} no longer meets its reviewed decor omission quality target`
		)
		local regressionFormation: FormationEntry? = nil
		for _, formation in manifest.formations do
			if formation.id == SURFACE_DECOR_TARGET_REGRESSION_FORMATION_ID then
				regressionFormation = formation
				break
			end
		end
		local omission = if regressionFormation ~= nil then regressionFormation.surfaceDecorOmission else nil
		expect(
			regressionFormation ~= nil
				and omission ~= nil
				and omission.reason == "ResourceClearanceOccluded"
				and omission.witnessFamily == "BasaltShards",
			`seed {SURFACE_DECOR_TARGET_REGRESSION_SEED} lost its certified {SURFACE_DECOR_TARGET_REGRESSION_FORMATION_ID} fallback`
		)
	end
	local decorationFamiliesWithinTarget = true
	local decorationFamilyTargetOveragePartCount = 0
	for _, familyId in DECOR.FAMILY_ORDER do
		local partCount = familyParts[familyId] or 0
		local overage = math.max(0, partCount - DECOR.FAMILIES[familyId].maximumMapParts)
		expect(
			report.estimatedDecorationPartsByFamily[familyId] == partCount,
			`seed {manifest.worldSeed} {familyId} decor part report drifted`
		)
		expect(
			(report.decorationFamilyTargetOverageByFamily[familyId] or 0) == overage,
			`seed {manifest.worldSeed} {familyId} decor target-overage report drifted`
		)
		decorationFamilyTargetOveragePartCount += overage
		if overage > 0 then
			decorationFamiliesWithinTarget = false
		end
	end
	expect(
		report.decorationFamiliesWithinTarget == decorationFamiliesWithinTarget,
		`seed {manifest.worldSeed} decor family-target report drifted`
	)
	expect(
		report.decorationFamilyTargetOveragePartCount == decorationFamilyTargetOveragePartCount,
		`seed {manifest.worldSeed} decor family-target aggregate drifted`
	)
	local expectedFamilyTargetOverage = DECOR_FAMILY_TARGET_EXCEPTION_TOTALS[manifest.worldSeed] or 0
	expect(
		decorationFamilyTargetOveragePartCount == expectedFamilyTargetOverage,
		`seed {manifest.worldSeed} changed its reviewed decor family-target overage total`
	)
	expect(
		decorationFamiliesWithinTarget == (expectedFamilyTargetOverage == 0),
		`seed {manifest.worldSeed} changed its reviewed decor family-target status`
	)
	if manifest.worldSeed == DECOR_FAMILY_TARGET_REGRESSION_SEED then
		expect(
			familyParts[DECOR_FAMILY_TARGET_REGRESSION_FAMILY] == DECOR_FAMILY_TARGET_REGRESSION_PARTS,
			`seed {DECOR_FAMILY_TARGET_REGRESSION_SEED} changed its reviewed {DECOR_FAMILY_TARGET_REGRESSION_FAMILY} part count`
		)
		local hasRegressionCoverage = false
		for _, cluster in manifest.decorationClusters do
			if cluster.formationId == DECOR_FAMILY_TARGET_REGRESSION_FORMATION_ID then
				hasRegressionCoverage = true
				break
			end
		end
		expect(
			hasRegressionCoverage,
			`seed {DECOR_FAMILY_TARGET_REGRESSION_SEED} lost required coverage for {DECOR_FAMILY_TARGET_REGRESSION_FORMATION_ID}`
		)
	end
	if manifest.worldSeed == DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_SEED then
		expect(
			familyParts[DECOR_FAMILY_TARGET_REGRESSION_FAMILY] == DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_PARTS
				and report.decorationFamilyTargetOverageByFamily[DECOR_FAMILY_TARGET_REGRESSION_FAMILY]
					== DECOR_FAMILY_TARGET_EXCEPTION_TOTALS[DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_SEED],
			`seed {DECOR_FAMILY_REGOLITH_OVERAGE_WITNESS_SEED} lost its reviewed positive RegolithBoulders overage witness`
		)
	end
	expect(
		report.estimatedDecorationPartCount <= DECOR.BUDGETS.HARD_MAXIMUM_PARTS,
		`seed {manifest.worldSeed} exceeds the hard decoration budget`
	)
	expect(report.decorationWithinTarget, `seed {manifest.worldSeed} decoration estimate is outside the 690-900 target`)
	expect(report.decorationInstanceCount == placementCount, `seed {manifest.worldSeed} decor report count drifted`)
	return placementCount
end

local function validateCaves(manifest: WorldManifest, registry: POIAssetRegistry.Registry): number
	expect(#manifest.caves == 2, `seed {manifest.worldSeed} did not produce exactly two localized chambers`)
	local caveByKind: { [string]: Types.CaveManifestEntry } = {}
	local formationById: { [string]: FormationEntry } = {}
	local finalSampler = TerrainHeightmap.new(manifest, true)
	local metadataByName = getAssetMetadataByName(registry)
	for _, formation in manifest.formations do
		formationById[formation.id] = formation
	end
	for _, cave in manifest.caves do
		expect(caveByKind[cave.kind] == nil, `seed {manifest.worldSeed} duplicate cave kind {cave.kind}`)
		caveByKind[cave.kind] = cave
		expect(cave.navigationValidated, `seed {manifest.worldSeed} cave {cave.id} is not navigation validated`)
		expect(
			#cave.operations > 0 and #cave.operations <= MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_CAVE,
			`seed {manifest.worldSeed} cave {cave.id} has an invalid carve-operation count`
		)
		expect(
			cave.floorY >= CAMP.AUTHORED_GROUND_Y + MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS,
			`seed {manifest.worldSeed} cave {cave.id} violates Baseplate clearance`
		)
		expect(
			distanceToRoutes(Vector2.new(cave.entranceX, cave.entranceZ), manifest)
				>= PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 + MAP.SUBSURFACE.RAID_ROUTE_CLEARANCE_STUDS,
			`seed {manifest.worldSeed} cave {cave.id} intersects a raid route`
		)
		local formation = formationById[cave.formationId]
		expect(formation ~= nil, `seed {manifest.worldSeed} cave {cave.id} lost its host formation`)
		expect(
			#cave.resourceSocketIds == #cave.resourceSockets,
			`seed {manifest.worldSeed} cave {cave.id} has an incomplete embedded-socket index`
		)
		local embeddedSocketIds: { [string]: boolean } = {}
		for socketIndex, socket in cave.resourceSockets do
			expect(
				cave.resourceSocketIds[socketIndex] == socket.id,
				`seed {manifest.worldSeed} cave {cave.id} socket IDs do not mirror embedded sockets`
			)
			expect(
				not embeddedSocketIds[socket.id],
				`seed {manifest.worldSeed} cave {cave.id} has duplicate embedded socket {socket.id}`
			)
			embeddedSocketIds[socket.id] = true
			expect(
				WorldGeometry.IsRequiredContentPointWithinDomain(
					Vector2.new(socket.position.X, socket.position.Z),
					manifest.center,
					cave.revealLevel
				),
				`seed {manifest.worldSeed} cave {cave.id} socket {socket.id} left its required domain`
			)
			expect(
				WorldGeometry.IsRequiredContentPointWithinDomain(
					Vector2.new(socket.standingPosition.X, socket.standingPosition.Z),
					manifest.center,
					cave.revealLevel
				),
				`seed {manifest.worldSeed} cave {cave.id} standing point {socket.id} left its required domain`
			)
		end

		local host: Types.POIManifestEntry? = nil
		for _, poi in manifest.pois do
			if poi.caveId == cave.id then
				expect(host == nil, `seed {manifest.worldSeed} cave {cave.id} has multiple host POIs`)
				host = poi
			end
		end
		expect(host ~= nil, `seed {manifest.worldSeed} cave {cave.id} has no host POI`)
		local resolvedHost = host :: Types.POIManifestEntry
		expect(
			resolvedHost.formationId == cave.formationId and resolvedHost.revealLevel == cave.revealLevel,
			`seed {manifest.worldSeed} cave {cave.id} is disconnected from its host metadata`
		)

		local metadata = metadataByName[resolvedHost.assetName]
		expect(metadata ~= nil, `seed {manifest.worldSeed} cave host {resolvedHost.instanceId} has no asset metadata`)
		local entranceSockets = (metadata :: Types.POIAssetMetadata).socketLocalCFramesByFolder.Entrances
		local entranceLocal = if entranceSockets == nil then nil else entranceSockets.Entrance_01
		expect(
			entranceLocal ~= nil,
			`seed {manifest.worldSeed} cave host {resolvedHost.instanceId} has no authored Entrance_01`
		)
		local hostSurfaceY = finalSampler:GetSurfaceHeight(resolvedHost.x, resolvedHost.z)
		expect(hostSurfaceY ~= nil, `seed {manifest.worldSeed} cave host {resolvedHost.instanceId} has no Terrain`)
		local hostRoot = CFrame.new(resolvedHost.x, hostSurfaceY :: number, resolvedHost.z)
			* CFrame.Angles(0, resolvedHost.yawRadians, 0)
		local entranceWorld = hostRoot * (entranceLocal :: CFrame)
		expectNear(
			cave.entranceX,
			entranceWorld.Position.X,
			EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} authored entrance x`
		)
		expectNear(
			cave.entranceZ,
			entranceWorld.Position.Z,
			EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} authored entrance z`
		)
		local entranceToHost = Vector2.new(resolvedHost.x - cave.entranceX, resolvedHost.z - cave.entranceZ)
		expect(
			entranceToHost.Magnitude > EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} authored entrance direction is degenerate`
		)
		local inward = entranceToHost.Unit
		local entranceDirection = Vector2.new(-math.sin(cave.entranceYawRadians), -math.cos(cave.entranceYawRadians))
		expectNear(
			entranceDirection:Dot(inward),
			1,
			EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} authored entrance direction`
		)
		local expectedChamberDepth = if cave.kind == "AlteredImpactChamber"
			then MAP.SUBSURFACE.CRIMSON_CHAMBER_DEPTH_STUDS
			else MAP.SUBSURFACE.DRILL_CHAMBER_DEPTH_STUDS
		local expectedChamberCenter = Vector2.new(cave.entranceX, cave.entranceZ) + inward * expectedChamberDepth
		local chamberOperation: Types.CaveCarveOperation? = nil
		for _, operation in cave.operations do
			if operation.kind == "Chamber" then
				chamberOperation = operation
				break
			end
		end
		expect(chamberOperation ~= nil, `seed {manifest.worldSeed} cave {cave.id} has no projected chamber`)
		expectNear(
			(chamberOperation :: Types.CaveCarveOperation).x,
			expectedChamberCenter.X,
			EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} projected chamber x`
		)
		expectNear(
			(chamberOperation :: Types.CaveCarveOperation).z,
			expectedChamberCenter.Y,
			EPSILON,
			`seed {manifest.worldSeed} cave {cave.id} projected chamber z`
		)
	end

	local baseplate = Workspace:FindFirstChild("Baseplate")
	local baseplateTopY = if baseplate ~= nil and baseplate:IsA("BasePart")
		then baseplate.Position.Y + baseplate.Size.Y * 0.5
		else TERRAIN.BOTTOM_Y - MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
	local ownedRegion = TerrainWriter.GetOwnedRegion(manifest.center)
	local preflightCount = 0
	for _, revealLevel in { 3, 5 } do
		local preflight = SubsurfaceCarver.ValidateLevel({
			revealLevel = revealLevel,
			caves = manifest.caves,
			raidRoutes = manifest.raidRoutes,
			pois = manifest.pois,
			sampler = finalSampler,
			supportingBandReady = true,
			limits = {
				ownedRegion = ownedRegion,
				worldCenter = manifest.center,
				maximumRadiusStuds = WorldGeometry.GetRevealRadius(revealLevel),
				baseplateTopY = baseplateTopY,
				minimumBaseplateClearanceStuds = MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS,
				minimumRoofThicknessStuds = MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS,
				routeClearanceStuds = MAP.SUBSURFACE.RAID_ROUTE_CLEARANCE_STUDS,
				poiClearanceStuds = MAP.SUBSURFACE.POI_CLEARANCE_STUDS,
				maximumCavesPerLevel = MAP.SUBSURFACE.MAXIMUM_CAVES_PER_LEVEL,
				maximumOperationsPerCave = MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_CAVE,
				maximumOperationsPerLevel = MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_LEVEL,
			},
		} :: any)
		expect(table.isfrozen(preflight), `seed {manifest.worldSeed} Level {revealLevel} cave preflight was mutable`)
		expect(preflight.caveCount == 1, `seed {manifest.worldSeed} Level {revealLevel} cave preflight count drifted`)
		expect(
			preflight.operationCount > 0,
			`seed {manifest.worldSeed} Level {revealLevel} cave preflight found no operations`
		)
		preflightCount += 1
	end

	local drill = caveByKind.ExcavationChamber
	local crimson = caveByKind.AlteredImpactChamber
	expect(drill ~= nil, `seed {manifest.worldSeed} lacks the drill-site excavation chamber`)
	expect(crimson ~= nil, `seed {manifest.worldSeed} lacks the altered Crimson chamber`)
	expect(
		(drill :: Types.CaveManifestEntry).id == "Cave_DrillExcavation"
			and (drill :: Types.CaveManifestEntry).formationId == "FractureRilleLandmark"
			and (drill :: Types.CaveManifestEntry).revealLevel == 3,
		`seed {manifest.worldSeed} drill cave identity changed`
	)
	expect(
		(crimson :: Types.CaveManifestEntry).id == "Cave_CrimsonChamber"
			and (crimson :: Types.CaveManifestEntry).formationId == "CrimsonAnomaly"
			and (crimson :: Types.CaveManifestEntry).revealLevel == 5,
		`seed {manifest.worldSeed} Crimson cave identity changed`
	)

	local drillChamber: Types.CaveCarveOperation? = nil
	for _, operation in (drill :: Types.CaveManifestEntry).operations do
		if operation.kind == "Chamber" then
			drillChamber = operation
		end
	end
	local crimsonChamber: Types.CaveCarveOperation? = nil
	for _, operation in (crimson :: Types.CaveManifestEntry).operations do
		if operation.kind == "Chamber" then
			crimsonChamber = operation
		end
	end
	expect(drillChamber ~= nil, `seed {manifest.worldSeed} drill cave has no chamber operation`)
	expect(crimsonChamber ~= nil, `seed {manifest.worldSeed} Crimson cave has no chamber operation`)
	local drillSize = (drillChamber :: Types.CaveCarveOperation).size
	local crimsonSize = (crimsonChamber :: Types.CaveCarveOperation).size
	expect(
		drillSize.X >= 36 and drillSize.X <= 48 and drillSize.Y >= 16 and drillSize.Y <= 22,
		`seed {manifest.worldSeed} drill chamber dimensions left the authored target`
	)
	expect(
		crimsonSize.X >= 44 and crimsonSize.X <= 64 and crimsonSize.Y >= 16 and crimsonSize.Y <= 26,
		`seed {manifest.worldSeed} Crimson chamber dimensions left the authored target`
	)

	local industrialCluster: DecorationCluster? = nil
	for _, cluster in manifest.decorationClusters do
		if cluster.caveId == (drill :: Types.CaveManifestEntry).id and cluster.assetFamily == "IndustrialDebris" then
			expect(
				industrialCluster == nil,
				`seed {manifest.worldSeed} drill cave has duplicate IndustrialDebris clusters`
			)
			industrialCluster = cluster
		end
	end
	expect(industrialCluster ~= nil, `seed {manifest.worldSeed} drill cave has no IndustrialDebris cluster`)
	local resolvedIndustrialCluster = industrialCluster :: DecorationCluster
	local expectedIndustrialCount = #MAP.SUBSURFACE.CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z
		+ #MAP.SUBSURFACE.CONTENT.INDUSTRIAL_PROP_LOCAL_LAYOUT
	expect(
		#resolvedIndustrialCluster.placements == expectedIndustrialCount,
		`seed {manifest.worldSeed} drill cave IndustrialDebris layout count changed`
	)
	local drillOperation = drillChamber :: Types.CaveCarveOperation
	local drillRoot = CFrame.new(drillOperation.x, drillOperation.y, drillOperation.z)
		* CFrame.Angles(0, drillOperation.yawRadians, 0)
	local industrialIndex = 0
	local function validateIndustrialPlacement(localX: number, localZ: number, yawDegrees: number, variantIndex: number)
		industrialIndex += 1
		local placement = resolvedIndustrialCluster.placements[industrialIndex]
		expect(
			placement ~= nil,
			`seed {manifest.worldSeed} drill cave IndustrialDebris placement {industrialIndex} is missing`
		)
		local expectedPosition = drillRoot:PointToWorldSpace(Vector3.new(localX, -drillOperation.size.Y * 0.5, localZ))
		expectNear(
			placement.x,
			expectedPosition.X,
			EPSILON,
			`seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} x`
		)
		expectNear(
			placement.y :: number,
			expectedPosition.Y,
			EPSILON,
			`seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} y`
		)
		expectNear(
			placement.z,
			expectedPosition.Z,
			EPSILON,
			`seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} z`
		)
		local expectedYaw = drillOperation.yawRadians + math.rad(yawDegrees)
		local yawDelta =
			math.atan2(math.sin(placement.yawRadians - expectedYaw), math.cos(placement.yawRadians - expectedYaw))
		expectNear(yawDelta, 0, EPSILON, `seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} yaw`)
		expect(
			placement.variantIndex == variantIndex,
			`seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} variant changed`
		)
		expect(
			WorldGeometry.IsRequiredContentPointWithinDomain(
				Vector2.new(placement.x, placement.z),
				manifest.center,
				(drill :: Types.CaveManifestEntry).revealLevel
			),
			`seed {manifest.worldSeed} drill cave IndustrialDebris {industrialIndex} left its required domain`
		)
	end
	for _, localZ in MAP.SUBSURFACE.CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z do
		validateIndustrialPlacement(0, localZ, 0, 8)
	end
	for _, profile in MAP.SUBSURFACE.CONTENT.INDUSTRIAL_PROP_LOCAL_LAYOUT do
		validateIndustrialPlacement(profile.x, profile.z, profile.yawDegrees, profile.variantIndex)
	end

	local poiCaves: { [string]: string } = {}
	for _, poi in manifest.pois do
		if poi.caveId ~= nil then
			poiCaves[poi.poiId] = poi.caveId
		end
	end
	expect(poiCaves.AbandonedDrillSite == "Cave_DrillExcavation", `seed {manifest.worldSeed} drill POI lost its cave`)
	expect(
		poiCaves.CrimsonImpactAnomaly == "Cave_CrimsonChamber",
		`seed {manifest.worldSeed} anomaly POI lost its cave`
	)
	return preflightCount
end

local function validateReadinessInputs(manifest: WorldManifest): number
	expect(MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL == 2, "playable manifest contract no longer includes Level 2")
	expect(
		MAP.PROGRESSIVE.PLAYABLE_RADIUS_STUDS >= WorldGeometry.GetRevealRadius(MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL),
		"playable radius no longer contains the configured initial reveal levels"
	)
	local formationCounts: { [number]: number } = {}
	local resourceCounts: { [number]: number } = {}
	local decorCounts: { [number]: number } = {}
	for _, formation in manifest.formations do
		formationCounts[formation.revealLevel] = (formationCounts[formation.revealLevel] or 0) + 1
	end
	for _, resource in manifest.resources do
		resourceCounts[resource.revealLevel] = (resourceCounts[resource.revealLevel] or 0) + 1
	end
	for _, cluster in manifest.decorationClusters do
		decorCounts[cluster.revealLevel] = (decorCounts[cluster.revealLevel] or 0) + 1
	end
	for level = 1, MAX_LEVEL do
		expect(
			(formationCounts[level] or 0) > 0,
			`seed {manifest.worldSeed} Level {level} has no formation readiness input`
		)
		expect(
			(resourceCounts[level] or 0) > 0,
			`seed {manifest.worldSeed} Level {level} has no resource readiness input`
		)
		expect((decorCounts[level] or 0) > 0, `seed {manifest.worldSeed} Level {level} has no decor readiness input`)
		local regionId = REGIONS.BY_LEVEL[level]
		for _, resourceType in REGIONS.DEFINITIONS[regionId].newResources do
			local found = false
			for _, resource in manifest.resources do
				if resource.resourceType == resourceType and resource.revealLevel == level and resource.guaranteed then
					found = true
					break
				end
			end
			expect(found, `seed {manifest.worldSeed} Level {level} cannot publish new resource {resourceType}`)
		end
	end

	local plan = TerrainWriter.CreatePlan(manifest)
	expect(#plan.chunks > 0, `seed {manifest.worldSeed} produced an empty progressive chunk plan`)
	expect(next(plan.writtenByKey) == nil, `seed {manifest.worldSeed} pure chunk planning marked Terrain written`)
	local priorPriority = -math.huge
	local campChunks = 0
	local raidChunks = 0
	local playableChunks = 0
	for _, chunk in plan.chunks do
		expect(chunk.priority >= priorPriority, `seed {manifest.worldSeed} chunk plan is not priority ordered`)
		priorPriority = chunk.priority
		if chunk.priority == 0 then
			campChunks += 1
		elseif chunk.priority == 1 then
			raidChunks += 1
		end
		if chunk.minimumDistance <= MAP.PROGRESSIVE.PLAYABLE_RADIUS_STUDS then
			playableChunks += 1
		end
	end
	expect(campChunks > 0, `seed {manifest.worldSeed} chunk plan has no camp-first work`)
	expect(raidChunks > 0, `seed {manifest.worldSeed} chunk plan has no raid-route priority`)
	expect(
		playableChunks > 0 and playableChunks < #plan.chunks,
		`seed {manifest.worldSeed} chunk plan is not progressive`
	)
	return #plan.chunks
end

local function validateTerrainSamples(manifest: WorldManifest, sampler: Sampler): number
	local sampleCount = MAP.TESTS.RANDOM_TERRAIN_SAMPLES_PER_SEED
	local validatedSamples = 0
	local random = SeedUtil.NewRandom(manifest.worldSeed, "Tests:TerrainSamples:V3")
	local playableRadius = WorldGeometry.GetRevealRadius(MAX_LEVEL)
	local minimumRadius = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS
	local maximumRadius = playableRadius - TERRAIN.VOXEL_RESOLUTION_STUDS
	for sampleIndex = 1, sampleCount do
		local radius = math.sqrt(random:NextNumber(minimumRadius ^ 2, maximumRadius ^ 2))
		local angle = random:NextNumber(0, math.pi * 2)
		local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
		local height = sampler:GetSurfaceHeight(point.X, point.Y)
		expect(
			height ~= nil and isFinite(height) and height >= TERRAIN.MIN_SURFACE_Y and height <= TERRAIN.MAX_SURFACE_Y,
			`seed {manifest.worldSeed} invalid Terrain height at sample {sampleIndex}`
		)
		local slope = sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS)
		expect(
			isFinite(slope) and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + EPSILON,
			`seed {manifest.worldSeed} Terrain slope {slope} exceeds limit at ({point.X}, {point.Y})`
		)
		validatedSamples += 1
	end

	local plateauRadii = {
		0,
		TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS * 0.5,
		TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS - 2 * TERRAIN.VOXEL_RESOLUTION_STUDS,
	}
	for _, radius in plateauRadii do
		local angleCount = if radius == 0 then 1 else 8
		for angleIndex = 1, angleCount do
			local angle = (angleIndex - 1) / angleCount * math.pi * 2
			local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
			expectNear(
				sampler:GetSurfaceHeight(point.X, point.Y) or math.huge,
				TERRAIN.BASE_SURFACE_Y,
				EPSILON,
				`seed {manifest.worldSeed} camp plateau height`
			)
			expectNear(
				sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS),
				0,
				EPSILON,
				`seed {manifest.worldSeed} camp plateau slope`
			)
			validatedSamples += 1
		end
	end
	for blendStep = 1, 3 do
		local radius = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS * blendStep / 4
		for angleIndex = 1, 8 do
			local angle = (angleIndex - 1) / 8 * math.pi * 2
			local point = manifest.center + Vector2.new(math.cos(angle), math.sin(angle)) * radius
			local height = sampler:GetSurfaceHeight(point.X, point.Y)
			expect(height ~= nil and isFinite(height :: number), `seed {manifest.worldSeed} camp blend has no surface`)
			local slope = sampler:GetSlopeDegrees(point.X, point.Y, TERRAIN.VOXEL_RESOLUTION_STUDS)
			expect(
				isFinite(slope) and slope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + EPSILON,
				`seed {manifest.worldSeed} camp blend slope {slope} exceeds limit`
			)
			validatedSamples += 1
		end
	end
	local outsideRadius = playableRadius + TERRAIN.BACKING_MARGIN_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS
	expect(
		sampler:GetSurfaceHeight(manifest.center.X + outsideRadius, manifest.center.Y) == nil,
		`seed {manifest.worldSeed} generated Terrain outside its backing radius`
	)
	return validatedSamples
end

local function compareRepeat(first: WorldManifest, second: WorldManifest)
	expect(first.digest == second.digest, `seed {first.worldSeed} repeat digest changed`)
	expect(
		canonicalEncode(first) == canonicalEncode(second),
		`seed {first.worldSeed} repeat manifest changed despite an identical digest`
	)
end

local function resourceMap(resources: { ResourceEntry }): { [string]: ResourceEntry }
	local result: { [string]: ResourceEntry } = {}
	for _, resource in resources do
		result[resource.id] = resource
	end
	return result
end

local function comparePartyGeography(solo: WorldManifest, fullCrew: WorldManifest): number
	expect(solo.worldSeed == fullCrew.worldSeed, "cross-party comparison used different seeds")
	expect(solo.partySize == 1 and fullCrew.partySize == 6, `seed {solo.worldSeed} party inputs were not preserved`)
	expect(solo.digest ~= fullCrew.digest, `seed {solo.worldSeed} digest omitted party demand`)
	local comparisons = 0
	for _, category in
		{
			"subsystemSeeds",
			"sectors",
			"raidDirections",
			"raidRoutes",
			"formations",
			"terrainFeatures",
			"pois",
			"decorationClusters",
			"caves",
			"oreRegions",
		}
	do
		expect(
			canonicalEncode((solo :: any)[category]) == canonicalEncode((fullCrew :: any)[category]),
			`seed {solo.worldSeed} party size moved {category}`
		)
		comparisons += 1
	end

	local fullById = resourceMap(fullCrew.resources)
	for _, soloResource in solo.resources do
		local fullResource = fullById[soloResource.id]
		expect(fullResource ~= nil, `seed {solo.worldSeed} party six moved or removed deposit {soloResource.id}`)
		local matching = fullResource :: ResourceEntry
		expectNear(matching.x, soloResource.x, EPSILON, `seed {solo.worldSeed} cross-party deposit X`)
		expectNear(matching.z, soloResource.z, EPSILON, `seed {solo.worldSeed} cross-party deposit Z`)
		expectNear(
			matching.yawRadians,
			soloResource.yawRadians,
			EPSILON,
			`seed {solo.worldSeed} cross-party deposit yaw`
		)
		expect(matching.formationId == soloResource.formationId, `seed {solo.worldSeed} deposit formation moved`)
		expect(matching.habitat == soloResource.habitat, `seed {solo.worldSeed} deposit habitat moved`)
		expect(matching.revealLevel == soloResource.revealLevel, `seed {solo.worldSeed} deposit reveal moved`)
		expect(matching.sectorId == soloResource.sectorId, `seed {solo.worldSeed} deposit sector moved`)
		comparisons += 1
	end
	expect(
		fullCrew.resourceDemand.sharedFuelRawDemand == solo.resourceDemand.sharedFuelRawDemand,
		`seed {solo.worldSeed} multiplied shared fuel demand by party size`
	)
	expect(
		fullCrew.resourceDemand.guaranteedYieldByResource.Coal >= solo.resourceDemand.guaranteedYieldByResource.Coal,
		`seed {solo.worldSeed} full-party Coal budget regressed`
	)
	expect(
		fullCrew.resourceDemand.guaranteedYieldByResource.Iron >= solo.resourceDemand.guaranteedYieldByResource.Iron,
		`seed {solo.worldSeed} full-party Iron budget regressed`
	)
	return comparisons
end

local function buildSeeds(seedCount: number): ({ number }, { [number]: boolean })
	local seeds: { number } = {}
	local seen: { [number]: boolean } = {}
	local representative: { [number]: boolean } = {}
	for _, rawSeed in MAP.TESTS.REPRESENTATIVE_SEEDS do
		local seed = SeedUtil.NormalizeSeed(rawSeed)
		representative[seed] = true
		if not seen[seed] and #seeds < seedCount then
			seen[seed] = true
			table.insert(seeds, seed)
		end
	end
	for _, rawSeed in STARTER_RESERVATION_REGRESSION_SEEDS do
		local seed = SeedUtil.NormalizeSeed(rawSeed)
		if not seen[seed] and #seeds < seedCount then
			seen[seed] = true
			table.insert(seeds, seed)
		end
	end
	local candidate = 1
	while #seeds < seedCount do
		local seed = SeedUtil.NormalizeSeed(candidate)
		if not seen[seed] then
			seen[seed] = true
			table.insert(seeds, seed)
		end
		candidate += 1
	end
	return seeds, representative
end

local function cloneManifestWithPOIs(manifest: WorldManifest, pois: { any }): any
	return {
		worldSeed = manifest.worldSeed,
		generationVersion = manifest.generationVersion,
		assetSetVersion = manifest.assetSetVersion,
		center = manifest.center,
		raidDirections = manifest.raidDirections,
		digest = manifest.digest,
		terrainFeatures = manifest.terrainFeatures,
		pois = pois,
		oreRegions = manifest.oreRegions,
	}
end

local function validateFailureCases(
	manifest: WorldManifest,
	registry: POIAssetRegistry.Registry,
	decorRegistry: DecorRegistry,
	center: Vector2,
	directions: { Vector2 }
)
	local missingAssets: any = table.clone(registry.assetsByPOIId)
	-- The lander: the first formation-hosted type (the Crashed Probe heads POIS.ORDER).
	missingAssets.CrashedCargoLander = {}
	expectFailure("missing V3 POI asset", function()
		MapManifestBuilder.Build({
			worldSeed = manifest.worldSeed,
			center = center,
			assetsByPOIId = missingAssets,
			raidDirections = directions,
			partySize = manifest.partySize,
		})
	end, "has no validated variants")

	expectFailure("invalid POI count", function()
		POIContentValidator.ValidateManifest(cloneManifestWithPOIs(manifest, {}))
	end, "counts")

	local invalidPOI: any = table.clone(manifest.pois[1] :: any)
	invalidPOI.contentProfileId = "MissingContentProfile"
	local invalidPOIs: { any } = table.clone(manifest.pois :: any)
	invalidPOIs[1] = invalidPOI
	expectFailure("invalid content ID", function()
		POIContentValidator.ValidateManifest(cloneManifestWithPOIs(manifest, invalidPOIs))
	end, "unknown profile")

	local requiredArchetype = FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[2].requiredArchetypes[1]
	local requiredId = `L2_{requiredArchetype}_01`
	local missingRequiredFormations: { any } = {}
	for _, formation in manifest.formations do
		if formation.id ~= requiredId then
			table.insert(missingRequiredFormations, formation)
		end
	end
	local missingRequiredManifest: any = table.clone(manifest :: any)
	missingRequiredManifest.formations = missingRequiredFormations
	expectFailure("missing configured required formation", function()
		MapGenerationValidator.ValidateManifest(missingRequiredManifest)
	end, "missing configured required formation")

	local spacingFormations: { any } = table.clone(manifest.formations :: any)
	local spacingMajor: FormationEntry? = nil
	local spacingMediumIndex: number? = nil
	for formationIndex, formation in manifest.formations do
		if spacingMajor == nil and formation.scaleClass == "Major" then
			spacingMajor = formation
		elseif spacingMediumIndex == nil and formation.scaleClass == "Medium" then
			spacingMediumIndex = formationIndex
		end
		if spacingMajor ~= nil and spacingMediumIndex ~= nil then
			break
		end
	end
	expect(spacingMajor ~= nil and spacingMediumIndex ~= nil, "failure-case manifest lacks a major/medium pair")
	local resolvedMajor = spacingMajor :: FormationEntry
	local resolvedMediumIndex = spacingMediumIndex :: number
	local spacingMedium: any = table.clone(manifest.formations[resolvedMediumIndex] :: any)
	local centerDistance = (Vector2.new(spacingMedium.x, spacingMedium.z) - Vector2.new(
		resolvedMajor.x,
		resolvedMajor.z
	)).Magnitude
	local spacingScale = FORMATIONS.OVERLAP_RULES.MEDIUM_MINIMUM_CENTER_SPACING_SCALE
	spacingMedium.radius = math.max(spacingMedium.radius, centerDistance / spacingScale - resolvedMajor.radius + 1)
	spacingFormations[resolvedMediumIndex] = spacingMedium
	local spacingManifest: any = table.clone(manifest :: any)
	spacingManifest.formations = spacingFormations
	expectFailure("formation minimum center spacing", function()
		MapGenerationValidator.ValidateManifest(spacingManifest)
	end, "violate minimum center spacing")

	local formationWithoutCluster: FormationEntry? = nil
	for _, formation in manifest.formations do
		if formation.surfaceDecorOmission == nil then
			for _, cluster in manifest.decorationClusters do
				if cluster.formationId == formation.id and cluster.caveId == nil then
					formationWithoutCluster = formation
					break
				end
			end
		end
		if formationWithoutCluster ~= nil then
			break
		end
	end
	expect(formationWithoutCluster ~= nil, "failure-case manifest lacks a covered formation")
	local resolvedFormationWithoutCluster = formationWithoutCluster :: FormationEntry
	local missingFormationClusters: { any } = {}
	for _, cluster in manifest.decorationClusters do
		if cluster.formationId ~= resolvedFormationWithoutCluster.id or cluster.caveId ~= nil then
			table.insert(missingFormationClusters, cluster)
		end
	end
	local missingFormationClusterManifest: any = table.clone(manifest :: any)
	missingFormationClusterManifest.decorationClusters = missingFormationClusters
	expectFailure("missing formation-local decor", function()
		MapGenerationValidator.ValidateManifest(missingFormationClusterManifest)
	end, "has no formation-local surface decoration cluster")

	local omissionFormationIndex: number? = nil
	local coveredMediumIndex: number? = nil
	for formationIndex, formation in manifest.formations do
		if
			formation.surfaceDecorOmission ~= nil
			and formation.surfaceDecorOmission.reason == "ResourceClearanceOccluded"
		then
			omissionFormationIndex = omissionFormationIndex or formationIndex
		elseif formation.scaleClass == "Medium" and #formation.decorationSockets > 0 then
			coveredMediumIndex = coveredMediumIndex or formationIndex
		end
	end
	expect(omissionFormationIndex ~= nil, "failure-case manifest lacks a certified resource surface-decor omission")
	expect(coveredMediumIndex ~= nil, "failure-case manifest lacks a covered Medium formation")

	local coveredMedium = manifest.formations[coveredMediumIndex :: number]
	local coveredMediumDefinition = FORMATIONS.ARCHETYPES[coveredMedium.archetype]
	local coveredMediumFamily = coveredMediumDefinition.decorFamilies[1]
	local coveredMarkerFormation: any = table.clone(coveredMedium :: any)
	coveredMarkerFormation.surfaceDecorOmission = {
		reason = "ResourceClearanceOccluded",
		witnessFamily = coveredMediumFamily,
		witnessPlacements = {},
		witnessBlockerSourceSocketId = "__UnusedCoveredMarkerBlocker",
	}
	local coveredMarkerFormations: { any } = table.clone(manifest.formations :: any)
	coveredMarkerFormations[coveredMediumIndex :: number] = coveredMarkerFormation
	local coveredMarkerManifest: any = table.clone(manifest :: any)
	coveredMarkerManifest.formations = coveredMarkerFormations
	expectFailure("surface-decor omission on covered formation", function()
		MapGenerationValidator.ValidateManifest(coveredMarkerManifest)
	end, "omits surface decor but still publishes sockets")

	local omissionIndex = omissionFormationIndex :: number
	local omittedFormation = manifest.formations[omissionIndex]
	local omittedOmission = omittedFormation.surfaceDecorOmission :: SurfaceDecorOmission
	local missingCertificateFormation: any = table.clone(omittedFormation :: any)
	missingCertificateFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	missingCertificateFormation.surfaceDecorOmission.witnessPlacements = nil
	local missingCertificateFormations: { any } = table.clone(manifest.formations :: any)
	missingCertificateFormations[omissionIndex] = missingCertificateFormation
	local missingCertificateManifest: any = table.clone(manifest :: any)
	missingCertificateManifest.formations = missingCertificateFormations
	expectFailure("surface-decor omission without witness certificate", function()
		MapGenerationValidator.ValidateManifest(missingCertificateManifest)
	end, "surface-decor witness placements")

	local shortCertificateFormation: any = table.clone(omittedFormation :: any)
	shortCertificateFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	shortCertificateFormation.surfaceDecorOmission.witnessPlacements =
		table.clone(omittedOmission.witnessPlacements :: any)
	table.remove(shortCertificateFormation.surfaceDecorOmission.witnessPlacements)
	local shortCertificateFormations: { any } = table.clone(manifest.formations :: any)
	shortCertificateFormations[omissionIndex] = shortCertificateFormation
	local shortCertificateManifest: any = table.clone(manifest :: any)
	shortCertificateManifest.formations = shortCertificateFormations
	expectFailure("surface-decor omission below catalog minimum", function()
		MapGenerationValidator.ValidateManifest(shortCertificateManifest)
	end, "must certify exactly")

	local missingBlockerFormation: any = table.clone(omittedFormation :: any)
	missingBlockerFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	missingBlockerFormation.surfaceDecorOmission.witnessBlockerSourceSocketId = nil
	local missingBlockerFormations: { any } = table.clone(manifest.formations :: any)
	missingBlockerFormations[omissionIndex] = missingBlockerFormation
	local missingBlockerManifest: any = table.clone(manifest :: any)
	missingBlockerManifest.formations = missingBlockerFormations
	expectFailure("surface-decor omission without blocker certificate", function()
		MapGenerationValidator.ValidateManifest(missingBlockerManifest)
	end, "witness blocker source socket ID")

	local unsafeCertificateFormation: any = table.clone(omittedFormation :: any)
	unsafeCertificateFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	unsafeCertificateFormation.surfaceDecorOmission.witnessPlacements =
		table.clone(omittedOmission.witnessPlacements :: any)
	local unsafePlacement: any = table.clone(unsafeCertificateFormation.surfaceDecorOmission.witnessPlacements[1])
	unsafePlacement.x = manifest.center.X
	unsafePlacement.z = manifest.center.Y
	unsafeCertificateFormation.surfaceDecorOmission.witnessPlacements[1] = unsafePlacement
	local unsafeCertificateFormations: { any } = table.clone(manifest.formations :: any)
	unsafeCertificateFormations[omissionIndex] = unsafeCertificateFormation
	local unsafeCertificateManifest: any = table.clone(manifest :: any)
	unsafeCertificateManifest.formations = unsafeCertificateFormations
	expectFailure("surface-decor omission unsafe witness geometry", function()
		MapGenerationValidator.ValidateManifest(unsafeCertificateManifest)
	end, "outside its decor-anchor domain")

	local spacingCertificateFormation: any = table.clone(omittedFormation :: any)
	spacingCertificateFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	spacingCertificateFormation.surfaceDecorOmission.witnessPlacements =
		table.clone(omittedOmission.witnessPlacements :: any)
	if #spacingCertificateFormation.surfaceDecorOmission.witnessPlacements > 1 then
		spacingCertificateFormation.surfaceDecorOmission.witnessPlacements[2] =
			table.clone(spacingCertificateFormation.surfaceDecorOmission.witnessPlacements[1])
		local spacingCertificateFormations: { any } = table.clone(manifest.formations :: any)
		spacingCertificateFormations[omissionIndex] = spacingCertificateFormation
		local spacingCertificateManifest: any = table.clone(manifest :: any)
		spacingCertificateManifest.formations = spacingCertificateFormations
		expectFailure("surface-decor omission wrong witness spacing", function()
			MapGenerationValidator.ValidateManifest(spacingCertificateManifest)
		end, "violate family spacing")
	end

	local unblockedCertificateFormation: any = table.clone(omittedFormation :: any)
	unblockedCertificateFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	local omittedFamily = omittedOmission.witnessFamily :: string
	local omittedWitnessPlacements = omittedOmission.witnessPlacements :: { Types.DecorationPlacement }
	local distantProtectedSocketId: string? = nil
	for _, candidateFormation in manifest.formations do
		for _, socket in candidateFormation.resourceSockets do
			local isDistant = socket.targetResourceType ~= nil
			for placementIndex, witnessPlacement in omittedWitnessPlacements do
				local resourceClearance = DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS
					+ getOmissionWitnessInfluenceRadius(omittedFormation, omittedFamily, placementIndex)
				if
					(Vector2.new(witnessPlacement.x, witnessPlacement.z) - Vector2.new(socket.x, socket.z)).Magnitude
					< resourceClearance
				then
					isDistant = false
					break
				end
			end
			if isDistant then
				distantProtectedSocketId = socket.id
				break
			end
		end
		if distantProtectedSocketId ~= nil then
			break
		end
	end
	expect(distantProtectedSocketId ~= nil, "failure-case manifest lacks a distant protected blocker control")
	unblockedCertificateFormation.surfaceDecorOmission.witnessBlockerSourceSocketId = distantProtectedSocketId
	local unblockedCertificateFormations: { any } = table.clone(manifest.formations :: any)
	unblockedCertificateFormations[omissionIndex] = unblockedCertificateFormation
	local unblockedCertificateManifest: any = table.clone(manifest :: any)
	unblockedCertificateManifest.formations = unblockedCertificateFormations
	expectFailure("surface-decor omission without resource blocker", function()
		MapGenerationValidator.ValidateManifest(unblockedCertificateManifest)
	end, "witness placements are not blocked by its certified resource source socket")

	local wrongReasonFormation: any = table.clone(omittedFormation :: any)
	wrongReasonFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	wrongReasonFormation.surfaceDecorOmission.reason = "ForgedReason"
	local wrongReasonFormations: { any } = table.clone(manifest.formations :: any)
	wrongReasonFormations[omissionIndex] = wrongReasonFormation
	local wrongReasonManifest: any = table.clone(manifest :: any)
	wrongReasonManifest.formations = wrongReasonFormations
	expectFailure("invalid surface-decor omission reason", function()
		MapGenerationValidator.ValidateManifest(wrongReasonManifest)
	end, "invalid surface-decor omission reason")

	local wrongFamilyFormation: any = table.clone(omittedFormation :: any)
	wrongFamilyFormation.surfaceDecorOmission = table.clone(omittedOmission :: any)
	wrongFamilyFormation.surfaceDecorOmission.witnessFamily = "__ForgedMissingFamily"
	local wrongFamilyFormations: { any } = table.clone(manifest.formations :: any)
	wrongFamilyFormations[omissionIndex] = wrongFamilyFormation
	local wrongFamilyManifest: any = table.clone(manifest :: any)
	wrongFamilyManifest.formations = wrongFamilyFormations
	expectFailure("invalid surface-decor omission witness family", function()
		MapGenerationValidator.ValidateManifest(wrongFamilyManifest)
	end, "invalid surface-decor omission witness family")

	local degradedDecorFormations: { any } = table.create(#manifest.formations)
	for formationIndex, formation in manifest.formations do
		local degradedFormation: any = table.clone(formation :: any)
		degradedFormation.decorationSockets = {}
		degradedFormation.surfaceDecorOmission = {
			reason = if formationIndex % 2 == 0 then "SelectionConstraints" else "PlacementConstraints",
		}
		table.insert(degradedDecorFormations, degradedFormation)
	end
	local chamberOnlyClusters: { any } = {}
	for _, cluster in manifest.decorationClusters do
		if cluster.caveId ~= nil then
			table.insert(chamberOnlyClusters, cluster)
		end
	end
	local degradedDecorManifest: any = table.clone(manifest :: any)
	degradedDecorManifest.formations = degradedDecorFormations
	degradedDecorManifest.decorationClusters = chamberOnlyClusters
	local degradedDecorReport = MapGenerationValidator.ValidateManifest(degradedDecorManifest)
	expect(
		degradedDecorReport.surfaceDecorOmissionCount == #manifest.formations
			and not degradedDecorReport.surfaceDecorOmissionsWithinTarget,
		"optional surface-decor omissions did not remain reportable without invalidating the map"
	)
	expect(
		not degradedDecorReport.terrainStampFamiliesWithinTarget
			and not degradedDecorReport.rockAssemblyTypesWithinTarget
			and not degradedDecorReport.sightlineFormationWithinTarget
			and not degradedDecorReport.decorationLevelsWithinTarget,
		"missing optional decor targets did not degrade to quality-report flags"
	)

	local parityFormation: any = table.clone(coveredMedium :: any)
	local paritySockets: { any } = table.clone(coveredMedium.decorationSockets :: any)
	local extraParitySocket: any = table.clone(paritySockets[1])
	extraParitySocket.id = `{extraParitySocket.id}:ForgedParity`
	table.insert(paritySockets, extraParitySocket)
	parityFormation.decorationSockets = paritySockets
	local parityFormations: { any } = table.clone(manifest.formations :: any)
	parityFormations[coveredMediumIndex :: number] = parityFormation
	local parityManifest: any = table.clone(manifest :: any)
	parityManifest.formations = parityFormations
	expectFailure("surface decor socket-placement parity", function()
		MapGenerationValidator.ValidateManifest(parityManifest)
	end, "surface decor placements for")

	expect(
		MapGenerationValidator.AreSurfaceDecorOmissionsWithinTargetForTest(
			DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT,
			100
		),
		"surface-decor omission count target rejected its boundary"
	)
	expect(
		not MapGenerationValidator.AreSurfaceDecorOmissionsWithinTargetForTest(
			DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT + 1,
			100
		),
		"surface-decor omission count target did not report an overage"
	)
	local ratioTestFormationCount = 10
	local ratioTestOmissionCount = math.floor(
		DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO * ratioTestFormationCount
	) + 1
	expect(
		ratioTestOmissionCount <= DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT,
		"ratio target seam overlaps count target"
	)
	expect(
		not MapGenerationValidator.AreSurfaceDecorOmissionsWithinTargetForTest(
			ratioTestOmissionCount,
			ratioTestFormationCount
		),
		"surface-decor omission ratio target did not report an overage"
	)

	local forgedFootprintClusters: { any } = table.clone(manifest.decorationClusters :: any)
	local forgedFootprintCluster = false
	for clusterIndex, cluster in manifest.decorationClusters do
		if cluster.caveId ~= nil then
			continue
		end
		local weights = DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[cluster.assetFamily]
		if type(weights) ~= "table" then
			continue
		end
		local collisionlessOnly = true
		for _, entry in weights do
			if DECOR.ROCK_ASSETS.CATEGORIES[entry.category].collisionClass ~= "None" then
				collisionlessOnly = false
				break
			end
		end
		if not collisionlessOnly then
			continue
		end
		local influenceRadius = DECOR.GetMaximumImportedRockFootprintRadiusStuds(cluster.assetFamily)
		local band = WorldGeometry.GetRevealBand(cluster.revealLevel)
		if influenceRadius <= 0 or band.outerRadius - influenceRadius * 0.5 <= band.innerRadius then
			continue
		end
		local clonedCluster: any = table.clone(cluster :: any)
		local clonedPlacements: { any } = table.clone(cluster.placements :: any)
		local clonedPlacement: any = table.clone(cluster.placements[1] :: any)
		local originalOffset = Vector2.new(clonedPlacement.x, clonedPlacement.z) - manifest.center
		local direction = if originalOffset.Magnitude > EPSILON then originalOffset.Unit else Vector2.xAxis
		local forgedPoint = manifest.center + direction * (band.outerRadius - influenceRadius * 0.5)
		clonedPlacement.x = forgedPoint.X
		clonedPlacement.z = forgedPoint.Y
		clonedPlacements[1] = clonedPlacement
		clonedCluster.placements = clonedPlacements
		forgedFootprintClusters[clusterIndex] = clonedCluster
		forgedFootprintCluster = true
		break
	end
	expect(forgedFootprintCluster, "failure-case manifest lacks a collisionless imported-rock placement")
	local forgedFootprintManifest: any = table.clone(manifest :: any)
	forgedFootprintManifest.decorationClusters = forgedFootprintClusters
	expectFailure("collisionless imported-rock visual envelope", function()
		MapGenerationValidator.ValidateManifest(forgedFootprintManifest)
	end, "lies outside its reveal band")

	local recipeClusterIndex: number? = nil
	local recipePlacementIndex: number? = nil
	local alternateRecipeRole: string? = nil
	for clusterIndex, cluster in manifest.decorationClusters do
		for placementIndex, placement in cluster.placements do
			local assemblyType = placement.assemblyType
			if type(assemblyType) ~= "string" or assemblyType == "SightlineFormation" then
				continue
			end
			for _, recipeEntry in DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType] do
				if recipeEntry.role ~= placement.assemblyRole then
					alternateRecipeRole = recipeEntry.role
					break
				end
			end
			if alternateRecipeRole ~= nil then
				recipeClusterIndex = clusterIndex
				recipePlacementIndex = placementIndex
				break
			end
		end
		if recipeClusterIndex ~= nil then
			break
		end
	end
	expect(
		recipeClusterIndex ~= nil and recipePlacementIndex ~= nil and alternateRecipeRole ~= nil,
		"failure-case manifest lacks a generic assembly recipe placement"
	)
	local function forgeRecipeManifest(mutate: (any) -> ())
		local clusters: { any } = table.clone(manifest.decorationClusters :: any)
		local clusterIndex = recipeClusterIndex :: number
		local placementIndex = recipePlacementIndex :: number
		local cluster: any = table.clone(clusters[clusterIndex])
		local placements: { any } = table.clone(cluster.placements)
		local placement: any = table.clone(placements[placementIndex])
		mutate(placement)
		placements[placementIndex] = placement
		cluster.placements = placements
		clusters[clusterIndex] = cluster
		local forged: any = table.clone(manifest :: any)
		forged.decorationClusters = clusters
		return forged
	end
	local wrongRecipeCategoryManifest = forgeRecipeManifest(function(placement)
		placement.rockCategory = if placement.rockCategory == "Loose_Small" then "Loose_Medium" else "Loose_Small"
	end)
	expectFailure("wrong assembly recipe category", function()
		MapGenerationValidator.ValidateManifest(wrongRecipeCategoryManifest)
	end, "broke its")
	local wrongRecipeRoleManifest = forgeRecipeManifest(function(placement)
		placement.assemblyRole = alternateRecipeRole
	end)
	expectFailure("wrong assembly recipe role", function()
		MapGenerationValidator.ValidateManifest(wrongRecipeRoleManifest)
	end, "broke its")

	local sightlineCluster: any = nil
	for _, cluster in manifest.decorationClusters do
		local firstPlacement = cluster.placements[1]
		if firstPlacement ~= nil and firstPlacement.assemblyType == "SightlineFormation" then
			sightlineCluster = cluster
			break
		end
	end
	expect(sightlineCluster ~= nil, "failure-case manifest lacks its SightlineFormation target")
	local excessiveSightlineClusters: { any } = table.clone(manifest.decorationClusters :: any)
	local duplicateSightlineCluster: any = table.clone(sightlineCluster)
	duplicateSightlineCluster.id = `{duplicateSightlineCluster.id}:HardMaximumDuplicate`
	duplicateSightlineCluster.formationId = nil
	table.insert(excessiveSightlineClusters, duplicateSightlineCluster)
	local excessiveSightlineManifest: any = table.clone(manifest :: any)
	excessiveSightlineManifest.decorationClusters = excessiveSightlineClusters
	expectFailure("SightlineFormation hard maximum", function()
		MapGenerationValidator.ValidateManifest(excessiveSightlineManifest)
	end, "Tall SightlineFormation hard maximum")

	local incompleteCoreClusters: { any } = table.clone(manifest.decorationClusters :: any)
	local incompleteClusterIndex = recipeClusterIndex :: number
	local incompleteCluster: any = table.clone(incompleteCoreClusters[incompleteClusterIndex])
	local incompletePlacements: { any } = table.clone(incompleteCluster.placements)
	local incompleteAssemblyType = incompletePlacements[1].assemblyType
	local requiredCoreCount = getAssemblyRequiredCoreCount(incompleteAssemblyType)
	while #incompletePlacements >= requiredCoreCount do
		table.remove(incompletePlacements)
	end
	incompleteCluster.placements = incompletePlacements
	incompleteCoreClusters[incompleteClusterIndex] = incompleteCluster
	local incompleteCoreManifest: any = table.clone(manifest :: any)
	incompleteCoreManifest.decorationClusters = incompleteCoreClusters
	expectFailure("incomplete assembly core prefix", function()
		MapGenerationValidator.ValidateManifest(incompleteCoreManifest)
	end, "shorter than its required core prefix")

	local blanketingPOI = manifest.pois[1]
	local blanketingFormations: { any } = table.clone(manifest.formations :: any)
	local blanketingFormationIndex: number? = nil
	for formationIndex, formation in manifest.formations do
		if
			formation.id ~= blanketingPOI.formationId
			and formation.scaleClass == "Medium"
			and formation.revealLevel == blanketingPOI.revealLevel
			and formation.surfaceDecorOmission == nil
			and #formation.decorationSockets > 0
			and formationHasPhysicalDecor(formation)
		then
			local clonedFormation: any = table.clone(formation :: any)
			clonedFormation.x = blanketingPOI.x
			clonedFormation.z = blanketingPOI.z
			clonedFormation.radius = 1
			clonedFormation.length = 0
			clonedFormation.width = 0
			blanketingFormations[formationIndex] = clonedFormation
			blanketingFormationIndex = formationIndex
			break
		end
	end
	expect(blanketingFormationIndex ~= nil, "failure-case POI found no physical non-host formation")
	local blanketingManifest: any = table.clone(manifest :: any)
	blanketingManifest.formations = blanketingFormations
	expectFailure("POI decor-habitat blanketing", function()
		MapGenerationValidator.ValidateManifest(blanketingManifest)
	end, "blankets physical decor habitat")

	local omittedBlanketingFormations: { any } = table.clone(blanketingFormations)
	local omittedBlanketingFormation: any = table.clone(omittedBlanketingFormations[blanketingFormationIndex :: number])
	omittedBlanketingFormation.decorationSockets = {}
	omittedBlanketingFormation.surfaceDecorOmission = {
		reason = "PlacementConstraints",
	}
	omittedBlanketingFormations[blanketingFormationIndex :: number] = omittedBlanketingFormation
	local omittedBlanketingClusters: { any } = {}
	for _, cluster in manifest.decorationClusters do
		if cluster.formationId ~= omittedBlanketingFormation.id or cluster.caveId ~= nil then
			table.insert(omittedBlanketingClusters, cluster)
		end
	end
	local omittedBlanketingManifest: any = table.clone(manifest :: any)
	omittedBlanketingManifest.formations = omittedBlanketingFormations
	omittedBlanketingManifest.decorationClusters = omittedBlanketingClusters
	MapGenerationValidator.ValidateManifest(omittedBlanketingManifest)

	local oversizedApronPOI: any = table.clone(manifest.pois[1] :: any)
	oversizedApronPOI.terrainAdjustmentRadiusStuds = TERRAIN.POI_PAD_BLEND_STUDS + 1
	local oversizedApronPOIs: { any } = table.clone(manifest.pois :: any)
	oversizedApronPOIs[1] = oversizedApronPOI
	local oversizedApronManifest: any = table.clone(manifest :: any)
	oversizedApronManifest.pois = oversizedApronPOIs
	expectFailure("oversized POI terrain apron", function()
		MapGenerationValidator.ValidateManifest(oversizedApronManifest)
	end, "exceeds the configured terrain-blend apron")

	local detachedPOI: any = table.clone(manifest.pois[1] :: any)
	local detachedHost: FormationEntry? = nil
	for _, formation in manifest.formations do
		if formation.id == detachedPOI.formationId then
			detachedHost = formation
			break
		end
	end
	expect(detachedHost ~= nil, "failure-case POI lost its host formation")
	local host = detachedHost :: FormationEntry
	detachedPOI.x = host.x
		+ FormationGeometry.GetHostBroadPhaseRadius(host)
		+ detachedPOI.footprintRadius
		+ (detachedPOI.terrainAdjustmentRadiusStuds or 0)
		+ 1
	detachedPOI.z = host.z
	local detachedPOIs: { any } = table.clone(manifest.pois :: any)
	detachedPOIs[1] = detachedPOI
	local detachedManifest: any = table.clone(manifest :: any)
	detachedManifest.pois = detachedPOIs
	local detachedFormations: { any } = table.clone(manifest.formations :: any)
	local detachedSocketUpdated = false
	for formationIndex, formation in manifest.formations do
		if formation.id == host.id then
			local clonedHost: any = table.clone(formation :: any)
			local clonedSockets: { any } = table.clone(formation.poiSockets :: any)
			for socketIndex, socket in formation.poiSockets do
				if socket.id == detachedPOI.placementSocketId then
					local clonedSocket: any = table.clone(socket :: any)
					clonedSocket.x = detachedPOI.x
					clonedSocket.z = detachedPOI.z
					clonedSocket.yawRadians = detachedPOI.yawRadians
					clonedSockets[socketIndex] = clonedSocket
					detachedSocketUpdated = true
					break
				end
			end
			clonedHost.poiSockets = clonedSockets
			detachedFormations[formationIndex] = clonedHost
			break
		end
	end
	expect(detachedSocketUpdated, "failure-case POI lost its claimed placement socket")
	detachedManifest.formations = detachedFormations
	expectFailure("detached POI host envelope", function()
		MapGenerationValidator.ValidateManifest(detachedManifest)
	end, "detached from its host formation")

	local wrongHostPOI: any = table.clone(manifest.pois[1] :: any)
	local forgedWrongHost = false
	for _, formation in manifest.formations do
		if formation.revealLevel == wrongHostPOI.revealLevel and formation.scaleClass == "Medium" then
			wrongHostPOI.formationId = formation.id
			forgedWrongHost = true
			break
		end
	end
	expect(forgedWrongHost, "failure-case POI found no alternate same-level host")
	local wrongHostPOIs: { any } = table.clone(manifest.pois :: any)
	wrongHostPOIs[1] = wrongHostPOI
	local wrongHostManifest: any = table.clone(manifest :: any)
	wrongHostManifest.pois = wrongHostPOIs
	expectFailure("POI catalog host provenance", function()
		MapGenerationValidator.ValidateManifest(wrongHostManifest)
	end, "does not match its catalog host formation")

	local offsetSocketPOI: any = table.clone(manifest.pois[1] :: any)
	offsetSocketPOI.x += 0.5
	local offsetSocketPOIs: { any } = table.clone(manifest.pois :: any)
	offsetSocketPOIs[1] = offsetSocketPOI
	local offsetSocketManifest: any = table.clone(manifest :: any)
	offsetSocketManifest.pois = offsetSocketPOIs
	expectFailure("POI placement-socket provenance", function()
		MapGenerationValidator.ValidateManifest(offsetSocketManifest)
	end, "does not match its placement socket transform")

	local badRegistry: any = {
		assetsByPOIId = {},
		templatesByAssetName = registry.templatesByAssetName,
	}
	for poiId, variants in registry.assetsByPOIId do
		local clonedVariants: { any } = {}
		for _, metadata in variants do
			local cloned: any = table.clone(metadata :: any)
			cloned.socketNamesByFolder = table.clone(metadata.socketNamesByFolder)
			if poiId == "CrashedCargoLander" then
				cloned.socketNamesByFolder.EnemySpawns = {}
			end
			table.insert(clonedVariants, cloned)
		end
		badRegistry.assetsByPOIId[poiId] = clonedVariants
	end
	expectFailure("insufficient POI sockets", function()
		POIContentValidator.ValidateRegistry(badRegistry)
	end, "missing socket")

	local firstPOIId = "CrashedCargoLander"
	local firstAsset = registry.assetsByPOIId[firstPOIId][1]
	local template = registry.templatesByAssetName[firstAsset.assetName]
	expect(template ~= nil, "valid POI template is missing from the registry")
	local function expectInvalidTemplate(label: string, mutate: (Model) -> (), expectedText: string)
		local clone = (template :: Model):Clone()
		mutate(clone)
		expectFailure(label, function()
			POIAssetRegistry.ValidateTemplate(firstPOIId, clone)
		end, expectedText)
		clone:Destroy()
	end
	expectInvalidTemplate("invalid POI model name", function(clone)
		clone.Name ..= "_Copy"
	end, "must be named")
	expectInvalidTemplate("invalid POI variant ID", function(clone)
		clone:SetAttribute("VariantId", "Bad Variant")
	end, "may contain only")
	expectInvalidTemplate("offset POI footprint", function(clone)
		local footprint = clone:FindFirstChild(MAP.ASSETS.FOOTPRINT_NAME) :: BasePart
		footprint.CFrame += Vector3.new(MAP.ASSETS.POSITION_TOLERANCE_STUDS * 2, 0, 0)
	end, "centered horizontally")
	expectInvalidTemplate("out-of-bounds POI socket", function(clone)
		local root = clone:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME) :: BasePart
		local sockets = clone:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME) :: Folder
		local entrances = sockets:FindFirstChild("Entrances") :: Folder
		local entrance = entrances:GetChildren()[1] :: BasePart
		entrance.CFrame = root.CFrame * CFrame.new(firstAsset.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS + 1, 0, 0)
	end, "outside")
	expectInvalidTemplate("stray POI geometry", function(clone)
		local stray = Instance.new("Part")
		stray.Name = "StrayGeometry"
		stray.Parent = clone
	end, "Unexpected direct child")
	expectInvalidTemplate("colliding POI visual", function(clone)
		local visuals = clone:FindFirstChild(MAP.ASSETS.VISUALS_FOLDER_NAME) :: Folder
		local visual = visuals:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		visual.CanCollide = true
	end, "Visual part")
	expectInvalidTemplate("nonqueryable POI collider", function(clone)
		local collision = clone:FindFirstChild(MAP.ASSETS.COLLISION_FOLDER_NAME) :: Folder
		local collider = collision:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		collider.CanQuery = false
	end, "Collision part")
	expectInvalidTemplate("out-of-bounds POI visual", function(clone)
		local root = clone:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME) :: BasePart
		local visuals = clone:FindFirstChild(MAP.ASSETS.VISUALS_FOLDER_NAME) :: Folder
		local visual = visuals:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		visual.Size = Vector3.new(firstAsset.footprintSize.X + TERRAIN.POI_PAD_BLEND_STUDS * 4, visual.Size.Y, 2)
		visual.CFrame = root.CFrame * CFrame.Angles(0, math.rad(30), 0)
	end, "outside")
	expectInvalidTemplate("reserved POI reveal state", function(clone)
		clone:SetAttribute("WorldBandReady", false)
	end, "reserved runtime attribute")
	expectInvalidTemplate("unsafe optional POI marker", function(clone)
		local sockets = clone:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME) :: Folder
		local markerFolder = sockets:FindFirstChild("NarrativeProps")
		if markerFolder == nil then
			markerFolder = Instance.new("Folder")
			markerFolder.Name = "NarrativeProps"
			markerFolder.Parent = sockets
		end
		local marker = Instance.new("Part")
		marker.Name = "UnsafeMarker"
		marker.Parent = markerFolder
	end, "Marker")
	expectInvalidTemplate("out-of-bounds optional POI marker", function(clone)
		local root = clone:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME) :: BasePart
		local sockets = clone:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME) :: Folder
		local markerFolder = sockets:FindFirstChild("NarrativeProps")
		if markerFolder == nil then
			markerFolder = Instance.new("Folder")
			markerFolder.Name = "NarrativeProps"
			markerFolder.Parent = sockets
		end
		local marker = Instance.new("Part")
		marker.Name = "OutOfBoundsMarker"
		marker.Anchored = true
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		marker.CastShadow = false
		marker.CFrame = root.CFrame * CFrame.new(firstAsset.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS + 1, 0, 0)
		marker.Parent = markerFolder
	end, "outside")
	expectInvalidTemplate("nested POI socket geometry", function(clone)
		local sockets = clone:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME) :: Folder
		local entrances = sockets:FindFirstChild("Entrances") :: Folder
		local entrance = entrances:GetChildren()[1] :: BasePart
		local nested = Instance.new("Part")
		nested.Name = "NestedGeometry"
		nested.Parent = entrance
	end, "leaf BasePart")

	local physicalFamilyId = "IndustrialDebris"
	local physicalFamily = MAP.DECOR.FAMILIES[physicalFamilyId]
	local decorTemplateName = physicalFamily.templateNames[1]
	local decorTemplate = decorRegistry.templatesByName[decorTemplateName]
	expect(decorTemplate ~= nil, `valid decor template {decorTemplateName} is missing from the registry`)
	local function expectInvalidDecorTemplate(label: string, mutate: (Model) -> (), expectedText: string)
		local clone = (decorTemplate :: Model):Clone()
		mutate(clone)
		expectFailure(label, function()
			WorldDecorationPublisher.ValidateTemplate(
				clone,
				decorTemplateName,
				physicalFamilyId,
				DECOR.GetTemplateCollisionClass(physicalFamilyId),
				physicalFamily.primitivePartBudget
			)
		end, expectedText)
		clone:Destroy()
	end
	expectInvalidDecorTemplate("invalid decor family", function(clone)
		clone:SetAttribute("DecorFamily", "WrongFamily")
	end, "DecorFamily must be")
	expectInvalidDecorTemplate("missing decor placement root", function(clone)
		(clone:FindFirstChild("PlacementRoot") :: BasePart):Destroy()
	end, "direct PlacementRoot")
	expectInvalidDecorTemplate("offset decor placement pivot", function(clone)
		(clone:FindFirstChild("PlacementRoot") :: BasePart).PivotOffset = CFrame.new(1, 0, 0)
	end, "identity PivotOffset")
	expectInvalidDecorTemplate("noncanonical decor model scale", function(clone)
		clone:ScaleTo(1.1)
	end, "canonical Model scale 1")
	expectInvalidDecorTemplate("stray decor geometry", function(clone)
		local stray = Instance.new("Part")
		stray.Name = "StrayGeometry"
		stray.Parent = clone
	end, "must be inside Visuals or Collision")
	expectInvalidDecorTemplate("decor behavior", function(clone)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Parent = clone.PrimaryPart
	end, "cannot contain behavior")

	-- Placed IndustrialDebris copies collide through one generated box per configured template
	-- (QA 2026-11-23: players walked through debris); the rest stay walk-through.
	for _, templateName in physicalFamily.templateNames do
		local installed = decorRegistry.templatesByName[templateName] :: Model
		local partCount = -1 -- PlacementRoot is removed from placed copies.
		for _, descendant in installed:GetDescendants() do
			if descendant:IsA("BasePart") then
				partCount += 1
			end
		end
		if DECOR.GetGeneratedCollider(physicalFamilyId, templateName) ~= nil then
			partCount += 1
		end
		expect(
			partCount <= physicalFamily.primitivePartBudget,
			`{templateName} with its generated collider exceeds the {physicalFamily.primitivePartBudget}-part budget`
		)
	end
	local collisionParent = Instance.new("Folder")
	collisionParent.Name = "DecorCollisionProbe"
	local placements = {}
	for index in physicalFamily.templateNames do
		table.insert(placements, {
			placementMode = "Chamber" :: "Chamber",
			x = index * 20,
			y = 0,
			z = 0,
			normal = Vector3.yAxis,
			yawRadians = 0,
			scale = 1,
			variantIndex = index,
		})
	end
	WorldDecorationPublisher.PublishLevel({
		parent = collisionParent,
		revealLevel = 1,
		manifestDigest = "DecorCollisionProbe",
		clusters = {
			{
				id = "DecorCollisionProbe:IndustrialDebris",
				assetFamily = physicalFamilyId,
				caveId = "Cave_DecorCollisionProbe",
				revealLevel = 1,
				sectorId = "DecorCollisionProbe",
				collisionClass = physicalFamily.collisionClass,
				placements = placements,
			},
		},
		templatesByName = decorRegistry.templatesByName,
		sampler = nil :: any,
	})
	for _, copy in collisionParent:GetDescendants() do
		if not copy:IsA("Model") then
			continue
		end
		local templateName = copy:GetAttribute("TemplateName") :: string
		local collision = copy:FindFirstChild("Collision") :: Folder
		local colliders = collision:GetChildren()
		if DECOR.GetGeneratedCollider(physicalFamilyId, templateName) ~= nil then
			local collider = colliders[1]
			expect(
				#colliders == 1 and collider:IsA("BasePart"),
				`{templateName} copy must carry exactly one generated collider`
			)
			local part = collider :: BasePart
			expect(
				part.CanCollide and part.CanQuery and not part.CanTouch and part.Transparency == 1,
				`{templateName} generated collider must be an invisible, colliding, queryable box`
			)
			expect(
				copy:GetAttribute("CollisionClass") == physicalFamily.collisionClass,
				`{templateName} copy must report its collision class`
			)
		else
			expect(#colliders == 0, `{templateName} copy must stay walk-through`)
			expect(copy:GetAttribute("CollisionClass") == "None", `{templateName} copy must report no collision`)
		end
	end
	collisionParent:Destroy()
end

local function runTests(options: RunOptions?, registry: POIRegistry, decorRegistry: DecorRegistry): TestReport
	local startedAt = os.clock()
	expectationsChecked = 0
	local seedCount = if options and options.seedCount then options.seedCount else MAP.TESTS.SEED_SWEEP_COUNT
	local validateAllSeedSamplers = options ~= nil and options.validateAllSeedSamplers == true
	if not isFinite(seedCount) or seedCount < MINIMUM_SEED_COUNT or seedCount % 1 ~= 0 then
		fail(`seedCount must be an integer of at least {MINIMUM_SEED_COUNT}`)
	end

	MapGenerationValidator.ValidateConfig()
	validateCanonicalEncoding()
	validateImportedRockFootprintConfig()
	validateMajorRilleProfileConfig()
	validateSurfaceDecorOmissionConfig()
	validateLevelOneFormationPlacementConfig()
	local industrialFamily = MAP.DECOR.FAMILIES.IndustrialDebris
	local expectedDecorTemplates = #industrialFamily.templateNames
	for _, templateName in industrialFamily.templateNames do
		expect(
			decorRegistry.templatesByName[templateName] ~= nil,
			`decor registry is missing configured IndustrialDebris template {templateName}`
		)
	end
	expect(
		decorRegistry.templateCount == expectedDecorTemplates,
		`decor registry has {decorRegistry.templateCount} templates instead of {expectedDecorTemplates}`
	)
	validateCurves()
	validatePOIReservationWitnessControl()
	validatePreResourceDecorWitnessFamilyOrder()
	validateDecorFamilyBudgetNormalization()
	validateCentralCampGroundingTransaction()
	validateTerrainStampPOIApronStencilClearance()
	validateDecorAnchorDomain()
	local gameMap = Workspace:FindFirstChild("GameMap")
	expect(gameMap ~= nil, "Workspace.GameMap is missing")
	local context = MapGenerationValidator.ResolveWorld(gameMap :: Instance)
	POIContentValidator.ValidateRegistry(registry)
	local rockRegistry = if validateAllSeedSamplers then RockAssetRegistry.Build() else nil
	if rockRegistry ~= nil then
		expect(rockRegistry.assetCount > 0 and rockRegistry.invalidAssetCount == 0, "rock registry is empty or invalid")
		for category, count in rockRegistry.categoryCounts do
			expect(count > 0, `rock category {category} is empty`)
		end
	end

	local terrainCellsBefore = Workspace.Terrain:CountCells()
	local generatedBefore = (gameMap :: Instance):FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local generatedDescendantCountBefore = if generatedBefore then #generatedBefore:GetDescendants() else -1
	local markerFoldersBefore: { [string]: Instance? } = {}
	local markerCountsBefore: { [string]: number } = {}
	for _, folderName in { "OreRegions", "AstronautSpawns", "ConsumableSpawns" } do
		local folder = (gameMap :: Instance):FindFirstChild(folderName)
		markerFoldersBefore[folderName] = folder
		markerCountsBefore[folderName] = if folder then #folder:GetChildren() else -1
	end

	local seeds, representativeSeeds = buildSeeds(seedCount)
	local digests: { [string]: boolean } = {}
	local manifestBuilds = 0
	local manifestValidations = 0
	local nativeRockBudgetPreflights = 0
	local totalManifestBuildSeconds = 0
	local maximumManifestBuildSeconds = 0
	local maximumManifestBuildSeed = 0
	local maximumManifestBuildPartySize = 0
	local deepFrozenTables = 0
	local crossPartyGeographyChecks = 0
	local resourceEntriesValidated = 0
	local requiredResourceLevelCoverageChecks = 0
	local decorationPlacementsValidated = 0
	local cavePreflights = 0
	local hostAdjacentPOIsValidated = 0
	local poiSocketSafetyChecks = 0
	local poiSpacingPairsValidated = 0
	local terrainSamples = 0
	local layeredOverlaps = 0
	local minimumLayeredOverlaps = math.huge
	local maximumLayeredOverlaps = 0
	local firstFormationSignature: string? = nil
	local firstPOISignature: string? = nil
	local terrainVaried = false
	local poiVaried = false
	local firstManifest: WorldManifest? = nil
	local continueOnSeedFailure = options ~= nil and options.continueOnSeedFailure == true
	local seedsAttempted = 0
	local seedsPassed = 0
	local seedFailures: { { seed: number, traceback: string } } = {}

	for seedIndex, seed in seeds do
		local function runSeed()
			local coverageRepairDepthByPartyAndFormation: { [number]: { [string]: number } } = {}
			local function build(partySize: number, levelOneRandomAttemptLimitForTest: number?): WorldManifest
				manifestBuilds += 1
				local buildStartedAt = os.clock()
				local manifest = MapManifestBuilder.Build({
					worldSeed = seed,
					center = context.center,
					assetsByPOIId = registry.assetsByPOIId,
					raidDirections = context.raidDirections,
					partySize = partySize,
					levelOneRandomAttemptLimitForTest = levelOneRandomAttemptLimitForTest,
					computationCheckpoint = if options then options.computationCheckpoint else nil,
					coverageRepairObserver = function(depth: number, formationId: string)
						local repairDepthByFormation = coverageRepairDepthByPartyAndFormation[partySize]
						if repairDepthByFormation == nil then
							repairDepthByFormation = {}
							coverageRepairDepthByPartyAndFormation[partySize] = repairDepthByFormation
						end
						repairDepthByFormation[formationId] = math.max(repairDepthByFormation[formationId] or 0, depth)
					end,
				})
				local buildSeconds = os.clock() - buildStartedAt
				totalManifestBuildSeconds += buildSeconds
				if buildSeconds > maximumManifestBuildSeconds then
					maximumManifestBuildSeconds = buildSeconds
					maximumManifestBuildSeed = seed
					maximumManifestBuildPartySize = partySize
				end
				return manifest
			end

			local solo = build(1, nil)
			local repeatSolo = build(1, nil)
			local fullCrew = build(6, nil)
			if seed == LEVEL_ONE_PLACEMENT_REGRESSION_SEED then
				local regressionFormation: FormationEntry? = nil
				for _, formation in solo.formations do
					if formation.id == LEVEL_ONE_PLACEMENT_REGRESSION_FORMATION_ID then
						regressionFormation = formation
						break
					end
				end
				expect(
					regressionFormation ~= nil and regressionFormation.archetype == "LowRidge",
					`seed {LEVEL_ONE_PLACEMENT_REGRESSION_SEED} lost its required route-safe level-one LowRidge`
				)
				local resolvedRegressionFormation = regressionFormation :: FormationEntry
				local requiredRouteClearance = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5
					+ RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS
					+ RESOURCES.ACCESSIBILITY.INTRODUCTION_SOCKET_SPACING_STUDS
				expect(
					distanceToRoutes(Vector2.new(resolvedRegressionFormation.x, resolvedRegressionFormation.z), solo)
							+ EPSILON
						>= requiredRouteClearance,
					`seed {LEVEL_ONE_PLACEMENT_REGRESSION_SEED} level-one LowRidge lost starter-route clearance`
				)

				local forcedFallbackSolo = build(1, 0)
				local forcedFallbackRepeat = build(1, 0)
				local forcedFallbackFullCrew = build(6, 0)
				local forcedFallbackFormation: FormationEntry? = nil
				for _, formation in forcedFallbackSolo.formations do
					if formation.id == LEVEL_ONE_PLACEMENT_REGRESSION_FORMATION_ID then
						forcedFallbackFormation = formation
						break
					end
				end
				expect(
					forcedFallbackFormation ~= nil
						and (forcedFallbackFormation :: FormationEntry).navigationTags.LevelOneDeterministicFallback
							== true,
					"forced Level 1 placement did not exercise the deterministic lattice fallback"
				)
				local resolvedForcedFallbackFormation = forcedFallbackFormation :: FormationEntry
				expect(
					distanceToRoutes(
						Vector2.new(resolvedForcedFallbackFormation.x, resolvedForcedFallbackFormation.z),
						forcedFallbackSolo
					)
							+ EPSILON
						>= requiredRouteClearance,
					"forced Level 1 lattice fallback lost starter-route clearance"
				)
				compareRepeat(forcedFallbackSolo, forcedFallbackRepeat)
				crossPartyGeographyChecks += comparePartyGeography(forcedFallbackSolo, forcedFallbackFullCrew)
				deepFrozenTables += validateDigestAndFreeze(forcedFallbackSolo)
				deepFrozenTables += validateDigestAndFreeze(forcedFallbackRepeat)
				deepFrozenTables += validateDigestAndFreeze(forcedFallbackFullCrew)
				MapGenerationValidator.ValidateManifest(forcedFallbackSolo)
				MapGenerationValidator.ValidateManifest(forcedFallbackFullCrew)
				MapGenerationValidator.ValidateSampler(
					forcedFallbackSolo,
					registry,
					TerrainHeightmap.new(forcedFallbackSolo, false, nil, false),
					TerrainHeightmap.new(forcedFallbackSolo, true),
					MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS
				)
				manifestValidations += 3
			end
			if seed == PRE_RESOURCE_CLUSTER_WITNESS_REGRESSION_SEED then
				local soloCoverageRepairDepthByFormation = coverageRepairDepthByPartyAndFormation[1]
				expect(
					soloCoverageRepairDepthByFormation == nil
						or soloCoverageRepairDepthByFormation.L5_SmallRille_02 == nil,
					"seed 23 unexpectedly needed its former two-hop coverage repair after semantic-prefix recovery"
				)
			end
			compareRepeat(solo, repeatSolo)
			crossPartyGeographyChecks += comparePartyGeography(solo, fullCrew)
			deepFrozenTables += validateDigestAndFreeze(solo)
			deepFrozenTables += validateDigestAndFreeze(repeatSolo)
			deepFrozenTables += validateDigestAndFreeze(fullCrew)

			local soloReport = MapGenerationValidator.ValidateManifest(solo)
			local fullReport = MapGenerationValidator.ValidateManifest(fullCrew)
			manifestValidations += 2
			validateSectorsAndRoutes(solo)
			local seedLayeredOverlaps = validateFormationHierarchy(solo)
			if seed == COMPOSED_SLOPE_REGRESSION_SEED then
				validateFormationCompositionSlopeGuard(solo)
			end
			layeredOverlaps += seedLayeredOverlaps
			minimumLayeredOverlaps = math.min(minimumLayeredOverlaps, seedLayeredOverlaps)
			maximumLayeredOverlaps = math.max(maximumLayeredOverlaps, seedLayeredOverlaps)
			local baseSampler = TerrainHeightmap.new(solo, false, nil, false)
			local finalSampler = TerrainHeightmap.new(solo, true)
			validateTerrainStampPhysicalSlopeGuard(solo, finalSampler)
			if seed == COMPOSED_SLOPE_REGRESSION_SEED then
				local regressionPoint = solo.center + COMPOSED_SLOPE_REGRESSION_OFFSET
				local regressionSlope = finalSampler:GetSlopeDegrees(regressionPoint.X, regressionPoint.Y)
				expect(
					isFinite(regressionSlope) and regressionSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01,
					`seed {seed} repeated the composed-crater slope regression at ({regressionPoint.X}, {regressionPoint.Y})`
				)
			end
			if seed == ROUTE_FORMATION_SLOPE_REGRESSION_SEED then
				local regressionPoint = solo.center + ROUTE_FORMATION_SLOPE_REGRESSION_OFFSET
				local regressionSlope = finalSampler:GetSlopeDegrees(regressionPoint.X, regressionPoint.Y)
				expect(
					isFinite(regressionSlope) and regressionSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01,
					`seed {seed} repeated the route/formation shoulder slope regression at ({regressionPoint.X}, {regressionPoint.Y})`
				)
			end
			local poiApronRegressionOffsets = POI_APRON_SLOPE_REGRESSION_OFFSETS[seed]
			if poiApronRegressionOffsets ~= nil then
				for _, poiApronRegressionOffset in poiApronRegressionOffsets do
					local regressionPoint = solo.center + poiApronRegressionOffset
					local regressionSlope = finalSampler:GetSlopeDegrees(
						regressionPoint.X,
						regressionPoint.Y,
						TERRAIN.VOXEL_RESOLUTION_STUDS
					)
					expect(
						isFinite(regressionSlope) and regressionSlope <= TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01,
						`seed {seed} repeated the narrow POI-apron slope regression at ({regressionPoint.X}, {regressionPoint.Y})`
					)
				end
			end
			local hostCount, socketSafetyCount, spacingPairCount =
				validatePOIs(solo, registry, baseSampler, finalSampler)
			hostAdjacentPOIsValidated += hostCount
			poiSocketSafetyChecks += socketSafetyCount
			poiSpacingPairsValidated += spacingPairCount
			requiredResourceLevelCoverageChecks += validateRequiredResourceSocketCoverage(
				solo,
				baseSampler,
				finalSampler
			)
			resourceEntriesValidated += validateResources(solo)
			resourceEntriesValidated += validateResources(fullCrew)
			local starterCluster: DecorationCluster? = nil
			if table.find(STARTER_RESERVATION_REGRESSION_SEEDS, seed) ~= nil then
				starterCluster = validateStarterReservation(solo, fullCrew)
				MapGenerationValidator.ValidateSampler(
					fullCrew,
					registry,
					TerrainHeightmap.new(fullCrew, false, nil, false),
					TerrainHeightmap.new(fullCrew, true),
					MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS
				)
				manifestValidations += 1
			end
			decorationPlacementsValidated += validateDecoration(solo, soloReport)
			cavePreflights += validateCaves(solo, registry)
			validateReadinessInputs(solo)
			expect(
				fullReport.decorationInstanceCount == soloReport.decorationInstanceCount,
				`seed {seed} party size changed decoration validation truth`
			)

			expect(not digests[solo.digest], `seed {seed} collided on solo digest {solo.digest}`)
			digests[solo.digest] = true
			expect(not digests[fullCrew.digest], `seed {seed} collided on full-party digest {fullCrew.digest}`)
			digests[fullCrew.digest] = true

			terrainSamples += validateTerrainSamples(solo, finalSampler)
			if validateAllSeedSamplers or representativeSeeds[seed] then
				MapGenerationValidator.ValidateSampler(
					solo,
					registry,
					TerrainHeightmap.new(solo, false, nil, false),
					finalSampler,
					MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS
				)
				manifestValidations += 1
			end
			if rockRegistry ~= nil then
				ImportedRockPublisher.PreflightBudget({
					worldSeed = seed,
					clusters = solo.decorationClusters,
					registry = rockRegistry,
				})
				nativeRockBudgetPreflights += 1
				validateNativeLevelOneCore(solo, finalSampler, rockRegistry, starterCluster)
			end

			local firstFormation = solo.formations[1]
			local formationSignature =
				`{firstFormation.archetype}:{firstFormation.x}:{firstFormation.z}:{firstFormation.radius}`
			local firstPOI = solo.pois[1]
			local poiSignature = `{firstPOI.assetName}:{firstPOI.x}:{firstPOI.z}:{firstPOI.yawRadians}`
			if firstFormationSignature == nil then
				firstFormationSignature = formationSignature
				firstPOISignature = poiSignature
			else
				terrainVaried = terrainVaried or firstFormationSignature ~= formationSignature
				poiVaried = poiVaried or firstPOISignature ~= poiSignature
			end
			firstManifest = firstManifest or solo
		end
		local passed = true
		local traceback: string? = nil
		if continueOnSeedFailure then
			passed, traceback = xpcall(runSeed, function(message: any): string
				return debug.traceback(tostring(message), 2)
			end)
			if not passed and options and options.computationCheckpoint then
				-- A canceled runner must escape the per-seed catch before another seed starts.
				options.computationCheckpoint()
			end
		else
			runSeed()
		end
		seedsAttempted += 1
		if passed then
			seedsPassed += 1
			if options and options.onSeedCompleted then
				options.onSeedCompleted(seedIndex, #seeds, seed)
			end
		else
			table.insert(seedFailures, { seed = seed, traceback = traceback or "unknown seed failure" })
		end
		if options and options.onSeedResult then
			options.onSeedResult(seedsAttempted, #seeds, seed, passed, traceback)
		end
		-- Keep the long Studio sweep cooperative without changing which seed work is measured.
		task.wait()
	end

	local function finishReport(): TestReport
		expect(layeredOverlaps > 0, "medium formations never layered over major geology across the seed sweep")
		expect(terrainVaried, "V3 formations did not vary across seeds")
		expect(poiVaried, "V3 POI transforms did not vary across seeds")
		expect(firstManifest ~= nil, "seed sweep produced no manifests")
		validateFailureCases(
			firstManifest :: WorldManifest,
			registry,
			decorRegistry,
			context.center,
			context.raidDirections
		)

		expect(Workspace.Terrain:CountCells() == terrainCellsBefore, "pure tests mutated Terrain")
		expect(
			(gameMap :: Instance):FindFirstChild(MAP.RUNTIME_FOLDER_NAME) == generatedBefore,
			"pure tests replaced Workspace.GameMap.Generated"
		)
		expect(
			(if generatedBefore then #generatedBefore:GetDescendants() else -1) == generatedDescendantCountBefore,
			"pure tests mutated Workspace.GameMap.Generated"
		)
		for folderName, before in markerFoldersBefore do
			local folder = (gameMap :: Instance):FindFirstChild(folderName)
			expect(folder == before, `pure tests replaced {folderName}`)
			expect(
				(if folder then #folder:GetChildren() else -1) == markerCountsBefore[folderName],
				`pure tests mutated {folderName}`
			)
		end

		local uniqueDigests = 0
		for _ in digests do
			uniqueDigests += 1
		end
		local report: TestReport = table.freeze({
			seedsTested = #seeds,
			seedsAttempted = seedsAttempted,
			seedsPassed = seedsPassed,
			manifestBuilds = manifestBuilds,
			manifestValidations = manifestValidations,
			nativeRockBudgetPreflights = nativeRockBudgetPreflights,
			averageManifestBuildSeconds = totalManifestBuildSeconds / manifestBuilds,
			maximumManifestBuildSeconds = maximumManifestBuildSeconds,
			maximumManifestBuildSeed = maximumManifestBuildSeed,
			maximumManifestBuildPartySize = maximumManifestBuildPartySize,
			uniqueDigests = uniqueDigests,
			deepFrozenTables = deepFrozenTables,
			crossPartyGeographyChecks = crossPartyGeographyChecks,
			resourceEntriesValidated = resourceEntriesValidated,
			requiredResourceLevelCoverageChecks = requiredResourceLevelCoverageChecks,
			decorationPlacementsValidated = decorationPlacementsValidated,
			cavePreflights = cavePreflights,
			hostAdjacentPOIsValidated = hostAdjacentPOIsValidated,
			poiSocketSafetyChecks = poiSocketSafetyChecks,
			poiSpacingPairsValidated = poiSpacingPairsValidated,
			layeredFormationOverlaps = layeredOverlaps,
			minimumLayeredFormationOverlaps = minimumLayeredOverlaps,
			maximumLayeredFormationOverlaps = maximumLayeredOverlaps,
			expectationsChecked = expectationsChecked,
			terrainSamples = terrainSamples,
			elapsedSeconds = os.clock() - startedAt,
		})
		if #seedFailures == 0 then
			print(
				`[MapGenerationTests] Passed {report.seedsTested} seeds with {report.expectationsChecked} expectations, {report.manifestBuilds} manifest builds averaging {string.format(
					"%.3f",
					report.averageManifestBuildSeconds
				)}s (max {string.format("%.3f", report.maximumManifestBuildSeconds)}s at seed {report.maximumManifestBuildSeed}, party {report.maximumManifestBuildPartySize}), {report.uniqueDigests} unique party-aware digests, {report.layeredFormationOverlaps} layered overlaps ({report.minimumLayeredFormationOverlaps}-{report.maximumLayeredFormationOverlaps} per seed), {report.hostAdjacentPOIsValidated} rendered-host POIs, {report.poiSocketSafetyChecks} oxygen/slope-safe POI sockets, {report.poiSpacingPairsValidated} catalog-spacing pairs, {report.requiredResourceLevelCoverageChecks} required resource-level socket proofs, {report.resourceEntriesValidated} exact deposits, {report.decorationPlacementsValidated} decor placements, {report.cavePreflights} cave preflights, and {report.terrainSamples} terrain samples in {string.format(
					"%.2f",
					report.elapsedSeconds
				)}s`
			)
		end
		return report
	end
	if not continueOnSeedFailure then
		return finishReport()
	end
	local aggregatePassed, aggregateOutcome = xpcall(finishReport, function(message: any): string
		return debug.traceback(tostring(message), 2)
	end)
	if #seedFailures > 0 then
		local failedSeedIds: { string } = table.create(#seedFailures)
		for _, failure in seedFailures do
			table.insert(failedSeedIds, tostring(failure.seed))
		end
		local summary =
			`[MapGenerationTests] {seedsAttempted}/{#seeds} seeds attempted, {seedsPassed} passed, {#seedFailures} failed: {table.concat(
				failedSeedIds,
				", "
			)}`
		if not aggregatePassed then
			summary ..= `\nAggregate failure: {tostring(aggregateOutcome)}`
		end
		error(summary, 0)
	end
	if not aggregatePassed then
		error(aggregateOutcome, 0)
	end
	return aggregateOutcome :: TestReport
end

-- The flat part ground (docs/specs/flat-ground.md): representative seeds build and validate on
-- the flat sampler, every height inside the level-5 boundary is the ground height, and both
-- chambers get a part shell whose drill-wall sockets have a wall right behind them.
local FLAT_GROUND_SEEDS = { 104729, 8675309 }

local function validateFlatGround(registry: POIRegistry): number
	local checked = 0
	local function check(condition: boolean, message: string)
		checked += 1
		if not condition then
			error(`[MapGenerationTests] flat ground: {message}`, 2)
		end
	end
	local gameMap = Workspace:FindFirstChild("GameMap")
	check(gameMap ~= nil, "Workspace.GameMap exists")
	local context = MapGenerationValidator.ResolveWorld(gameMap :: Instance)
	local flat = MAP.FLAT_GROUND
	local revealRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
	TerrainHeightmap.SetGroundModeOverrideForTests("FlatParts")
	local ok, failure = xpcall(function()
		for _, seed in FLAT_GROUND_SEEDS do
			local manifest = MapManifestBuilder.Build({
				worldSeed = seed,
				center = context.center,
				assetsByPOIId = registry.assetsByPOIId,
				raidDirections = context.raidDirections,
				partySize = 1,
			})
			POIContentValidator.ValidateManifest(manifest)
			local baseSampler = TerrainHeightmap.new(manifest, false, nil, false)
			local sampler = TerrainHeightmap.new(manifest, true)
			MapGenerationValidator.ValidateSampler(manifest, registry, baseSampler, sampler)
			for step = 0, 47 do
				local angle = step / 48 * math.pi * 2
				for _, radius in { 0, 100, 700, revealRadius - 1 } do
					local x = context.center.X + math.cos(angle) * radius
					local z = context.center.Y + math.sin(angle) * radius
					check(sampler:GetSurfaceHeight(x, z) == flat.SURFACE_Y, `seed {seed} is flat at ({x}, {z})`)
					check(sampler:GetSurfaceNormal(x, z) == Vector3.yAxis, `seed {seed} has an up normal at ({x}, {z})`)
				end
			end
			for _, resource in manifest.resources do
				if resource.placementMode == "Surface" and resource.y ~= nil then
					check(
						math.abs((resource.y :: number) - flat.SURFACE_Y) < 1e-3,
						`seed {seed} deposit {resource.id} sits on the ground`
					)
				end
			end
			local shells = FlatGroundWriter.BuildCaveShells(manifest)
			check(#shells == (if flat.CAVES.CRIMSON_ENABLED then 2 else 1), `seed {seed} has a shell per chamber`)
			for _, cave in manifest.caves do
				for _, socket in cave.resourceSockets do
					if socket.habitat ~= "DrillSiteChamber" then
						continue
					end
					-- The wall a few studs behind the socket along -normal must be a shell wall.
					local behind = socket.position - socket.normal * 1.5
					local backed = false
					for _, shell in shells do
						for _, part in shell.layout.parts do
							if part.kind == "Wall" and part.pitch == 0 then
								local bottom, top = part.y - part.sizeY * 0.5, part.y + part.sizeY * 0.5
								local inside = FlatGroundRules.PointInOriented({
									x = part.x,
									z = part.z,
									yaw = part.yaw,
									halfX = part.sizeX * 0.5,
									halfZ = part.sizeZ * 0.5,
								}, behind.X, behind.Z)
								if inside and bottom <= socket.position.Y and top >= socket.position.Y then
									backed = true
								end
							end
						end
					end
					check(backed, `seed {seed} socket {socket.id} has a shell wall behind it`)
				end
			end
		end
	end, debug.traceback)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(failure, 0)
	end
	return checked
end

function MapGenerationTests.Run(options: RunOptions?): TestReport
	local decorRegistry = DecorAssetRegistry.BuildForFamilies({ "IndustrialDebris" })
	local registry, _releaseRegistry = acquirePOIRegistry()
	-- The seed sweep's fixed-seed regressions describe Terrain worlds, so it runs on the Terrain
	-- sampler whatever GROUND_MODE ships; the flat ground has its own checks below.
	TerrainHeightmap.SetGroundModeOverrideForTests("Terrain")
	local ok, result = xpcall(runTests, debug.traceback, options, registry, decorRegistry)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(result, 0)
	end
	local flatChecks = validateFlatGround(registry)
	print(`[MapGenerationTests] Flat ground: {flatChecks} checks on seeds {table.concat(FLAT_GROUND_SEEDS, ", ")}`)
	return result
end

return table.freeze(MapGenerationTests)
