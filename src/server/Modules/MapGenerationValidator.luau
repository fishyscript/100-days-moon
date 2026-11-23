--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FormationGeometry = require(ReplicatedStorage.Shared.Modules.FormationGeometry)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local POIAssetRegistry = require(script.Parent.POIAssetRegistry)
local ResourceAllocator = require(script.Parent.ResourceAllocator)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)
local OutcropManifestValidator = require(script.Parent.OutcropManifestValidator)
local CrashedProbePlacement = require(script.Parent.CrashedProbePlacement)

type Registry = POIAssetRegistry.Registry
type Sampler = TerrainHeightmap.Sampler
type CaveManifestEntry = Types.CaveManifestEntry
type CaveResourceSocket = Types.CaveResourceSocket
type DecorationCluster = Types.DecorationCluster
type FormationEntry = Types.FormationEntry
type FormationSocket = Types.FormationSocket
type POIManifestEntry = Types.POIManifestEntry
type POISocket = Types.POISocket
type RaidRoute = Types.RaidRoute
type ResourceEntry = Types.ResourceEntry
type WorldManifest = Types.WorldManifest
type AllocationReport = ResourceAllocator.AllocationReport

export type ValidationCoverage = "ManifestOnly" | "SamplerValidated" | "NotMeasured"

export type PlacementValidationCoverage = {
	accessibility: ValidationCoverage,
	raidRoutes: ValidationCoverage,
	slopes: ValidationCoverage,
	floatingPlacement: ValidationCoverage,
	buriedPlacement: ValidationCoverage,
}

export type SamplerValidationMetrics = {
	surfaceResourceCount: number,
	chamberResourceCount: number,
	resourceApproachSampleCount: number,
	accessibleResourceApproachCount: number,
	poiSlopeSampleCount: number,
	placementSurfaceSampleCount: number,
	terrainGridSampleCount: number,
	raidRouteSampleCount: number,
	slopeSampleCount: number,
}

export type ManifestValidationReport = {
	worldSeed: number,
	generationVersion: number,
	assetSetVersion: number,
	digest: string,
	sectorCount: number,
	formationCount: number,
	formationCountByLevel: { [number]: number },
	majorFormationCount: number,
	mediumFormationCount: number,
	requiredMajorLandmarkCount: number,
	poiCount: number,
	poiCountByType: { [string]: number },
	resourceCount: number,
	resourceCountByResource: { [string]: number },
	resourceCountByRevealLevel: { [number]: number },
	resourceYieldByResource: { [string]: number },
	resourceYieldByRevealLevel: { [number]: number },
	guaranteedDepositCount: number,
	bonusDepositCount: number,
	totalYieldUnits: number,
	guaranteedYieldUnits: number,
	bonusYieldUnits: number,
	guaranteedRatio: number,
	guaranteedYieldByResource: { [string]: number },
	bonusYieldByResource: { [string]: number },
	guaranteedYieldBySector: { [string]: { [string]: number } },
	maximumGuaranteedSectorShareByResource: { [string]: number },
	validationCoverage: PlacementValidationCoverage,
	samplerValidationMetrics: SamplerValidationMetrics?,
	accessibilityFailureCount: number?,
	raidRouteFailureCount: number?,
	invalidSlopeCount: number?,
	floatingPlacementCount: number?,
	buriedPlacementCount: number?,
	floatingOrBuriedPlacementCount: number?,
	resourceAllocatorReport: AllocationReport,
	decorationClusterCount: number,
	decorationInstanceCount: number,
	surfaceDecorOmissionCount: number,
	surfaceDecorOmissionsWithinTarget: boolean,
	estimatedDecorationPartCount: number,
	decorationWithinTarget: boolean,
	decorationFamiliesWithinTarget: boolean,
	estimatedDecorationPartsByFamily: { [string]: number },
	decorationFamilyTargetOverageByFamily: { [string]: number },
	decorationFamilyTargetOveragePartCount: number,
	terrainStampCount: number,
	terrainStampFamiliesWithinTarget: boolean,
	missingTerrainStampFamilies: { string },
	rockAssemblyTypesWithinTarget: boolean,
	missingRockAssemblyTypes: { string },
	sightlineFormationWithinTarget: boolean,
	decorationLevelsWithinTarget: boolean,
	missingDecorationLevels: { number },
	importedRockInstanceCount: number,
	estimatedImportedRockPartCount: number,
	caveCount: number,
	raidRouteCount: number,
}

type DecorValidationSummary = {
	decorationInstanceCount: number,
	estimatedPartCount: number,
	withinTarget: boolean,
	familiesWithinTarget: boolean,
	estimatedPartsByFamily: { [string]: number },
	familyTargetOverageByFamily: { [string]: number },
	familyTargetOveragePartCount: number,
	terrainStampCount: number,
	terrainStampFamiliesWithinTarget: boolean,
	missingTerrainStampFamilies: { string },
	rockAssemblyTypesWithinTarget: boolean,
	missingRockAssemblyTypes: { string },
	sightlineFormationWithinTarget: boolean,
	decorationLevelsWithinTarget: boolean,
	missingDecorationLevels: { number },
	importedRockInstanceCount: number,
	estimatedImportedRockPartCount: number,
	surfaceDecorOmissionCount: number,
	surfaceDecorOmissionsWithinTarget: boolean,
}

export type WorldContext = {
	gameMap: Instance,
	generatorMarker: BasePart,
	raidMarkers: { BasePart },
	center: Vector2,
	raidDirections: { Vector2 },
}

local MapGenerationValidator = {}

local MAP = GameConfig.MAP_GENERATION
local CAMP: any = MAP.CENTRAL_CAMP
local TERRAIN = MAP.TERRAIN
local PLACEMENT = MAP.PLACEMENT
local PROGRESSIVE: any = MAP.PROGRESSIVE
local REGIONS: any = MAP.REGIONS
local FORMATIONS: any = MAP.FORMATIONS
local RESOURCES: any = MAP.RESOURCES
local DECOR: any = MAP.DECOR
local POIS: any = GameConfig.POIS
local CRASHED_PROBE = GameConfig.CRASHED_PROBE
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local EPSILON = 1e-6
local TAU = math.pi * 2

local REQUIRED_REGION_IDS = { "LandingBasin", "EjectaFields", "FractureBelt", "ShatteredHighlands", "DeepFrontier" }
local REQUIRED_RESOURCE_IDS = {
	"Coal",
	"Iron",
	"Silver",
	"Bismuth",
	"Gold",
	"Rosalite",
	"Veridite",
	"Lunacite",
	"Crimsonite",
}
local REQUIRED_SUBSYSTEM_SEED_KEYS = {
	"TerrainRegional",
	"TerrainBroad",
	"TerrainDetail",
	"Formations",
	"RaidRoutes",
	"Resources",
	"Decor",
	"Caves",
	"POIs",
}
local SUBSYSTEM_SEED_NAMESPACES: { [string]: string } = {
	TerrainRegional = "Terrain:Regional",
	TerrainBroad = "Terrain:Broad",
	TerrainDetail = "Terrain:Detail",
	Formations = "Formations",
	RaidRoutes = "RaidRoutes",
	Resources = "ResourceAllocator",
	Decor = "WorldDecor",
	Caves = "Subsurface",
	POIs = "POIs",
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function expectPositive(value: any, path: string)
	if type(value) ~= "number" or not isFinite(value) or value <= 0 then
		error(`[MapGenerationValidator] {path} must be positive and finite`, 3)
	end
end

local function expectPositiveInteger(value: any, path: string)
	expectPositive(value, path)
	if value % 1 ~= 0 then
		error(`[MapGenerationValidator] {path} must be an integer`, 3)
	end
end

local function expectNonnegative(value: any, path: string)
	if not isFinite(value) or value < 0 then
		error(`[MapGenerationValidator] {path} must be finite and non-negative`, 3)
	end
end

local function expectNonnegativeInteger(value: any, path: string)
	expectNonnegative(value, path)
	if value % 1 ~= 0 then
		error(`[MapGenerationValidator] {path} must be an integer`, 3)
	end
end

local function expectNonemptyString(value: any, path: string): string
	if type(value) ~= "string" or value == "" then
		error(`[MapGenerationValidator] {path} must be a non-empty string`, 3)
	end
	return value
end

local function expectTable(value: any, path: string): { [any]: any }
	if type(value) ~= "table" then
		error(`[MapGenerationValidator] {path} must be a table`, 3)
	end
	return value
end

local function expectBoolean(value: any, path: string): boolean
	if type(value) ~= "boolean" then
		error(`[MapGenerationValidator] {path} must be a boolean`, 3)
	end
	return value
end

local function expectFiniteNumber(value: any, path: string): number
	if not isFinite(value) then
		error(`[MapGenerationValidator] {path} must be finite`, 3)
	end
	return value
end

local function expectUnitRatio(value: any, path: string, allowZero: boolean?)
	local minimum = if allowZero == true then 0 else EPSILON
	if not isFinite(value) or value < minimum or value > 1 then
		error(`[MapGenerationValidator] {path} must be in {if allowZero == true then "[0, 1]" else "(0, 1]"}`, 3)
	end
end

local function expectRevealLevel(value: any, path: string): number
	expectPositiveInteger(value, path)
	if value > MAX_LEVEL then
		error(`[MapGenerationValidator] {path} exceeds the maximum reveal level`, 3)
	end
	return value
end

local function expectStringArray(value: any, path: string, allowEmpty: boolean?): { string }
	if type(value) ~= "table" or (allowEmpty ~= true and #value == 0) then
		error(
			`[MapGenerationValidator] {path} must be {if allowEmpty == true then "an array" else "a non-empty array"}`,
			3
		)
	end
	local seen: { [string]: boolean } = {}
	for index, item in value do
		local text = expectNonemptyString(item, `{path}[{index}]`)
		if seen[text] then
			error(`[MapGenerationValidator] {path} contains duplicate value {text}`, 3)
		end
		seen[text] = true
	end
	return value
end

local function expectVector2(value: any, path: string): Vector2
	if typeof(value) ~= "Vector2" or not isFinite(value.X) or not isFinite(value.Y) then
		error(`[MapGenerationValidator] {path} must be a finite Vector2`, 3)
	end
	return value
end

local function validateRange(range: any, path: string, allowZero: boolean?)
	expectTable(range, path)
	local minimum = expectFiniteNumber(range.minimum, `{path}.minimum`)
	local maximum = expectFiniteNumber(range.maximum, `{path}.maximum`)
	if minimum < (if allowZero == true then 0 else EPSILON) or maximum < minimum then
		error(`[MapGenerationValidator] {path} has an invalid minimum/maximum range`, 3)
	end
end

local function expectPositiveRange(definition: any, minimumKey: string, maximumKey: string, path: string)
	local minimum = definition[minimumKey]
	local maximum = definition[maximumKey]
	expectPositive(minimum, `{path}.{minimumKey}`)
	expectPositive(maximum, `{path}.{maximumKey}`)
	if maximum < minimum then
		error(`[MapGenerationValidator] {path}.{maximumKey} cannot be below {minimumKey}`, 3)
	end
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[MapGenerationValidator] Expected Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function validateFeatureConfig()
	expectPositive(MAP.FEATURES.EDGE_MARGIN_STUDS, "MAP_GENERATION.FEATURES.EDGE_MARGIN_STUDS")
	if type(MAP.FEATURES.ORDER) ~= "table" or #MAP.FEATURES.ORDER == 0 then
		error("[MapGenerationValidator] MAP_GENERATION.FEATURES.ORDER must not be empty", 2)
	end
	local seen: { [string]: boolean } = {}
	for index, rawKind in MAP.FEATURES.ORDER do
		local kind = expectNonemptyString(rawKind, `MAP_GENERATION.FEATURES.ORDER[{index}]`)
		if seen[kind] then
			error(`[MapGenerationValidator] Duplicate Terrain feature kind {kind}`, 2)
		end
		seen[kind] = true
		local definition = MAP.FEATURES[kind]
		if type(definition) ~= "table" then
			error(`[MapGenerationValidator] Missing MAP_GENERATION.FEATURES.{kind}`, 2)
		end
		expectNonnegative(
			definition.densityPerMillionSquareStuds,
			`MAP_GENERATION.FEATURES.{kind}.densityPerMillionSquareStuds`
		)
		local path = `MAP_GENERATION.FEATURES.{kind}`
		if kind == "FlatBasin" then
			expectPositiveRange(definition, "minimumRadiusStuds", "maximumRadiusStuds", path)
		elseif kind == "ShallowCrater" then
			expectPositiveRange(definition, "minimumRadiusStuds", "maximumRadiusStuds", path)
			expectPositiveRange(definition, "minimumMagnitudeStuds", "maximumMagnitudeStuds", path)
			expectPositiveRange(definition, "minimumRimStuds", "maximumRimStuds", path)
		elseif kind == "LowRidge" or kind == "ShallowTrench" then
			expectPositiveRange(definition, "minimumLengthStuds", "maximumLengthStuds", path)
			expectPositiveRange(definition, "minimumWidthStuds", "maximumWidthStuds", path)
			expectPositiveRange(definition, "minimumMagnitudeStuds", "maximumMagnitudeStuds", path)
		else
			error(`[MapGenerationValidator] Unsupported Terrain feature kind {kind}`, 2)
		end
	end
end

local function validateProgressiveConfig()
	expectTable(PROGRESSIVE, "MAP_GENERATION.PROGRESSIVE")
	expectPositive(
		PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS,
		"MAP_GENERATION.PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS"
	)
	expectPositive(PROGRESSIVE.PLAYABLE_RADIUS_STUDS, "MAP_GENERATION.PROGRESSIVE.PLAYABLE_RADIUS_STUDS")
	local playableRevealLevel =
		expectRevealLevel(PROGRESSIVE.PLAYABLE_REVEAL_LEVEL, "MAP_GENERATION.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL")
	if PROGRESSIVE.PLAYABLE_RADIUS_STUDS < WorldGeometry.GetRevealRadius(playableRevealLevel) then
		error("[MapGenerationValidator] Progressive playable radius must contain its configured reveal level", 2)
	end
	if PROGRESSIVE.PLAYABLE_RADIUS_STUDS >= WorldGeometry.GetRevealRadius(MAX_LEVEL) then
		error("[MapGenerationValidator] Progressive playable radius must leave outer-world work to stream", 2)
	end
	expectPositiveInteger(PROGRESSIVE.OUTER_CHUNKS_PER_YIELD, "MAP_GENERATION.PROGRESSIVE.OUTER_CHUNKS_PER_YIELD")
	expectPositive(PROGRESSIVE.READINESS_POLL_SECONDS, "MAP_GENERATION.PROGRESSIVE.READINESS_POLL_SECONDS")
	expectPositive(PROGRESSIVE.REVEAL_WAIT_WARNING_SECONDS, "MAP_GENERATION.PROGRESSIVE.REVEAL_WAIT_WARNING_SECONDS")
	expectPositive(
		TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS,
		"MAP_GENERATION.TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS"
	)
	if TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS >= TERRAIN.TARGET_MAX_TOTAL_STUDIO_SECONDS then
		error("[MapGenerationValidator] Playable timing target must be below the full-ready target", 2)
	end

	local requiredStates = {
		"INITIALIZING",
		"MANIFEST_READY",
		"WRITING_PLAYABLE_AREA",
		"PLAYABLE",
		"WRITING_OUTER_WORLD",
		"READY",
		"FAILED",
	}
	local seenStateValues: { [string]: boolean } = {}
	for _, stateKey in requiredStates do
		local value = expectNonemptyString(MAP.STATES[stateKey], `MAP_GENERATION.STATES.{stateKey}`)
		if seenStateValues[value] then
			error(`[MapGenerationValidator] Duplicate progressive state value {value}`, 2)
		end
		seenStateValues[value] = true
	end
	expectNonemptyString(MAP.ATTRIBUTES.LEVEL_READY_PREFIX, "MAP_GENERATION.ATTRIBUTES.LEVEL_READY_PREFIX")
	expectNonemptyString(
		MAP.ATTRIBUTES.LEVEL_READY_SECONDS_PREFIX,
		"MAP_GENERATION.ATTRIBUTES.LEVEL_READY_SECONDS_PREFIX"
	)
	expectNonemptyString(MAP.ATTRIBUTES.REVEAL_HINT, "MAP_GENERATION.ATTRIBUTES.REVEAL_HINT")
	expectNonemptyString(MAP.ATTRIBUTES.REVEAL_HINT_REVISION, "MAP_GENERATION.ATTRIBUTES.REVEAL_HINT_REVISION")
	local discovery = expectTable(MAP.DISCOVERY, "MAP_GENERATION.DISCOVERY")
	expectNonemptyString(discovery.PLAYER_NOTICE_ATTRIBUTE, "MAP_GENERATION.DISCOVERY.PLAYER_NOTICE_ATTRIBUTE")
	expectNonemptyString(
		discovery.PLAYER_NOTICE_REVISION_ATTRIBUTE,
		"MAP_GENERATION.DISCOVERY.PLAYER_NOTICE_REVISION_ATTRIBUTE"
	)
	expectNonemptyString(discovery.TITLE_PREFIX, "MAP_GENERATION.DISCOVERY.TITLE_PREFIX")
	local subsurface = expectTable(MAP.SUBSURFACE, "MAP_GENERATION.SUBSURFACE")
	for _, key in
		{
			"MINIMUM_BASEPLATE_CLEARANCE_STUDS",
			"MINIMUM_ROOF_THICKNESS_STUDS",
			"ROOF_SAFETY_MARGIN_STUDS",
			"INNER_TUNNEL_HEIGHT_STUDS",
			"RAID_ROUTE_CLEARANCE_STUDS",
			"POI_CLEARANCE_STUDS",
			"DRILL_CHAMBER_DEPTH_STUDS",
			"CRIMSON_CHAMBER_DEPTH_STUDS",
			"CRIMSON_FLOOR_DEPTH_STUDS",
			"DRILL_ENTRANCE_WIDTH_STUDS",
			"CRIMSON_ENTRANCE_WIDTH_STUDS",
		}
	do
		expectPositive(subsurface[key], `MAP_GENERATION.SUBSURFACE.{key}`)
	end
	for _, key in { "MAXIMUM_CAVES_PER_LEVEL", "MAXIMUM_OPERATIONS_PER_CAVE", "MAXIMUM_OPERATIONS_PER_LEVEL" } do
		expectPositiveInteger(subsurface[key], `MAP_GENERATION.SUBSURFACE.{key}`)
	end
	if subsurface.MAXIMUM_OPERATIONS_PER_CAVE > subsurface.MAXIMUM_OPERATIONS_PER_LEVEL then
		error("[MapGenerationValidator] Per-cave operation cap exceeds the per-level cap", 2)
	end
	for _, key in { "DRILL_CHAMBER_SIZE", "CRIMSON_CHAMBER_SIZE" } do
		local size = subsurface[key]
		if typeof(size) ~= "Vector3" or size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
			error(`[MapGenerationValidator] MAP_GENERATION.SUBSURFACE.{key} must be a positive Vector3`, 2)
		end
	end

	local diagnostics = expectTable(MAP.DIAGNOSTICS, "MAP_GENERATION.DIAGNOSTICS")
	expectBoolean(diagnostics.DEFAULT_ENABLED_IN_STUDIO, "MAP_GENERATION.DIAGNOSTICS.DEFAULT_ENABLED_IN_STUDIO")
	local defaultMode = expectNonemptyString(diagnostics.DEFAULT_MODE, "MAP_GENERATION.DIAGNOSTICS.DEFAULT_MODE")
	local modes = expectStringArray(diagnostics.MODES, "MAP_GENERATION.DIAGNOSTICS.MODES")
	if not table.find(modes, defaultMode) then
		error("[MapGenerationValidator] Default diagnostic mode is missing from its mode list", 2)
	end
	expectPositiveInteger(diagnostics.MAXIMUM_REJECTION_MARKERS, "MAP_GENERATION.DIAGNOSTICS.MAXIMUM_REJECTION_MARKERS")
	expectPositive(
		diagnostics.MAXIMUM_REJECTION_RADIUS_STUDS,
		"MAP_GENERATION.DIAGNOSTICS.MAXIMUM_REJECTION_RADIUS_STUDS"
	)
	expectPositiveInteger(
		diagnostics.TERRAIN_REGION_RADIAL_SAMPLE_COUNT,
		"MAP_GENERATION.DIAGNOSTICS.TERRAIN_REGION_RADIAL_SAMPLE_COUNT"
	)
	expectPositiveInteger(
		diagnostics.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT,
		"MAP_GENERATION.DIAGNOSTICS.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT"
	)
	expectPositive(
		diagnostics.TERRAIN_REGION_MARKER_SIZE_STUDS,
		"MAP_GENERATION.DIAGNOSTICS.TERRAIN_REGION_MARKER_SIZE_STUDS"
	)
	if diagnostics.MAXIMUM_REJECTION_MARKERS > 512 then
		error("[MapGenerationValidator] Diagnostic rejection marker cap cannot exceed 512", 2)
	elseif
		1 + diagnostics.TERRAIN_REGION_RADIAL_SAMPLE_COUNT * diagnostics.TERRAIN_REGION_ANGULAR_SAMPLE_COUNT > 512
	then
		error("[MapGenerationValidator] Diagnostic terrain-region lattice cannot exceed 512 samples", 2)
	end
end

local function validateRegionCatalogConfig()
	expectTable(REGIONS, "MAP_GENERATION.REGIONS")
	if REGIONS.SECTOR_COUNT ~= 12 then
		error("[MapGenerationValidator] World Generation V3 requires exactly twelve sectors", 2)
	end
	if type(REGIONS.ORDER) ~= "table" or #REGIONS.ORDER ~= MAX_LEVEL or #REGIONS.ORDER ~= #REQUIRED_REGION_IDS then
		error("[MapGenerationValidator] Region order must contain exactly one identity per reveal level", 2)
	end
	expectTable(REGIONS.BY_LEVEL, "MAP_GENERATION.REGIONS.BY_LEVEL")
	expectTable(REGIONS.DEFINITIONS, "MAP_GENERATION.REGIONS.DEFINITIONS")

	local introducedResources: { [string]: boolean } = {}
	for level, expectedRegionId in REQUIRED_REGION_IDS do
		local regionId = expectNonemptyString(REGIONS.ORDER[level], `MAP_GENERATION.REGIONS.ORDER[{level}]`)
		if regionId ~= expectedRegionId or REGIONS.BY_LEVEL[level] ~= expectedRegionId then
			error(`[MapGenerationValidator] Reveal level {level} must use region identity {expectedRegionId}`, 2)
		end
		local definition = expectTable(REGIONS.DEFINITIONS[regionId], `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}`)
		if definition.id ~= regionId or definition.revealLevel ~= level then
			error(`[MapGenerationValidator] Region {regionId} identity or reveal level is inconsistent`, 2)
		end
		expectNonemptyString(definition.displayName, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.displayName`)
		expectNonemptyString(definition.revealHint, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.revealHint`)
		local newResources =
			expectStringArray(definition.newResources, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.newResources`)
		local continuingResources = expectStringArray(
			definition.continuingResources,
			`MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.continuingResources`,
			true
		)
		local continuingSet: { [string]: boolean } = {}
		for _, resourceId in continuingResources do
			continuingSet[resourceId] = true
		end
		for _, resourceId in REQUIRED_RESOURCE_IDS do
			local resourceDefinition = RESOURCES.DEFINITIONS[resourceId]
			if type(resourceDefinition) ~= "table" then
				error(`[MapGenerationValidator] Region catalog references missing resource definition {resourceId}`, 2)
			end
			local shouldContinue = resourceDefinition.firstReliableLevel < level
			if (continuingSet[resourceId] == true) ~= shouldContinue then
				error(
					`[MapGenerationValidator] Region {regionId} has an invalid continuation entry for {resourceId}`,
					2
				)
			end
		end
		for _, resourceId in newResources do
			local resourceDefinition = RESOURCES.DEFINITIONS[resourceId]
			if type(resourceDefinition) ~= "table" or resourceDefinition.firstReliableLevel ~= level then
				error(`[MapGenerationValidator] Region {regionId} introduces {resourceId} at the wrong reveal level`, 2)
			end
			if introducedResources[resourceId] then
				error(`[MapGenerationValidator] Resource {resourceId} is introduced by more than one region`, 2)
			end
			introducedResources[resourceId] = true
		end

		local formationWeights =
			expectTable(definition.formationWeights, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.formationWeights`)
		local weightTotal = 0
		local weightCount = 0
		for family, weight in formationWeights do
			expectNonemptyString(family, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.formationWeights key`)
			expectPositive(weight, `MAP_GENERATION.REGIONS.DEFINITIONS.{regionId}.formationWeights.{family}`)
			weightTotal += weight
			weightCount += 1
		end
		if weightCount == 0 or math.abs(weightTotal - 100) > EPSILON then
			error(`[MapGenerationValidator] Region {regionId} formation weights must total 100`, 2)
		end
	end
	for _, resourceId in REQUIRED_RESOURCE_IDS do
		if not introducedResources[resourceId] then
			error(`[MapGenerationValidator] Resource {resourceId} is missing from region introductions`, 2)
		end
	end
	for regionId in REGIONS.DEFINITIONS do
		if type(regionId) ~= "string" or not table.find(REQUIRED_REGION_IDS, regionId) then
			error(`[MapGenerationValidator] Unexpected region definition {tostring(regionId)}`, 2)
		end
	end
end

local function validateFormationCatalogConfig()
	expectTable(FORMATIONS, "MAP_GENERATION.FORMATIONS")
	expectRevealLevel(
		FORMATIONS.MAJOR_CRATER_RIM_MINIMUM_LEVEL,
		"MAP_GENERATION.FORMATIONS.MAJOR_CRATER_RIM_MINIMUM_LEVEL"
	)
	for _, key in
		{
			"ESCARPMENT_CREST_PLATEAU_RATIO",
			"ESCARPMENT_SLOPE_BUDGET_RATIO",
			"EJECTA_FAN_NARROW_WIDTH_RATIO",
			"MAJOR_CRATER_RIM_BLEND_RATIO",
			"MAJOR_RILLE_SLOPE_BUDGET_RATIO",
			"MAJOR_RILLE_WIDTH_VARIATION_BASE",
			"MAJOR_RILLE_WIDTH_VARIATION_AMPLITUDE",
			"FRACTURE_WIDTH_VARIATION_BASE",
			"FRACTURE_WIDTH_VARIATION_AMPLITUDE",
		}
	do
		local value = FORMATIONS[key]
		expectUnitRatio(value, `MAP_GENERATION.FORMATIONS.{key}`)
		if value <= 0 or value >= 1 then
			error(`[MapGenerationValidator] Formation profile ratio {key} must be strictly between zero and one`, 2)
		end
	end
	for _, prefix in { "MAJOR_RILLE", "FRACTURE" } do
		local base = FORMATIONS[prefix .. "_WIDTH_VARIATION_BASE"]
		local amplitude = FORMATIONS[prefix .. "_WIDTH_VARIATION_AMPLITUDE"]
		if base <= amplitude or base + amplitude > 1 then
			error(`[MapGenerationValidator] {prefix} width variation must stay within the formation envelope`, 2)
		end
	end
	expectTable(FORMATIONS.ARCHETYPES, "MAP_GENERATION.FORMATIONS.ARCHETYPES")
	expectStringArray(FORMATIONS.ARCHETYPE_ORDER, "MAP_GENERATION.FORMATIONS.ARCHETYPE_ORDER")
	local archetypesInOrder: { [string]: boolean } = {}
	for index, archetype in FORMATIONS.ARCHETYPE_ORDER do
		archetypesInOrder[archetype] = true
		local definition =
			expectTable(FORMATIONS.ARCHETYPES[archetype], `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}`)
		if
			definition.scaleClass ~= "Major"
			and definition.scaleClass ~= "Medium"
			and definition.scaleClass ~= "Small"
		then
			error(`[MapGenerationValidator] Formation archetype {archetype} has an invalid scale class`, 2)
		end
		expectNonemptyString(definition.profileKind, `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.profileKind`)
		local profile = expectTable(definition.profile, `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.profile`)
		local hasPositiveExtent = false
		for profileKey, range in profile do
			validateRange(
				range,
				`MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.profile.{tostring(profileKey)}`,
				true
			)
			if range.maximum > 0 then
				hasPositiveExtent = true
			end
		end
		if not hasPositiveExtent then
			error(`[MapGenerationValidator] Formation archetype {archetype} has no positive profile extent`, 2)
		end
		expectStringArray(definition.materials, `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.materials`)
		expectStringArray(definition.habitats, `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.habitats`)
		expectStringArray(definition.socketClasses, `MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.socketClasses`)
		local decorFamilies = expectStringArray(
			definition.decorFamilies,
			`MAP_GENERATION.FORMATIONS.ARCHETYPES.{archetype}.decorFamilies`
		)
		for _, family in decorFamilies do
			if type(DECOR.FAMILIES[family]) ~= "table" then
				error(
					`[MapGenerationValidator] Formation archetype {archetype} references unknown decor family {family}`,
					2
				)
			end
		end
	end
	for archetype in FORMATIONS.ARCHETYPES do
		if type(archetype) ~= "string" or not archetypesInOrder[archetype] then
			error(
				`[MapGenerationValidator] Formation archetype {tostring(archetype)} is missing from ARCHETYPE_ORDER`,
				2
			)
		end
	end

	local plans = expectTable(FORMATIONS.MAJOR_LANDMARK_PLAN, "MAP_GENERATION.FORMATIONS.MAJOR_LANDMARK_PLAN")
	if #plans ~= 12 then
		error("[MapGenerationValidator] Expedition generation requires exactly twelve planned major landmarks", 2)
	end
	local requiredPlanIds = {
		"EjectaFreshImpactCrater",
		"EjectaFanLandmark",
		"FractureRilleLandmark",
		"BrokenBasaltEscarpment",
		"HighlandCentralPeakCrater",
		"ShatteredHighlandArc",
		"CrimsonAnomaly",
		"CollapsedFrontierBasin",
		"ResearchBasin",
		"RelayEscarpment",
		"MassDriverBasin",
		"ContainmentCrater",
	}
	local planIds: { [string]: boolean } = {}
	local placementPriorities: { [number]: boolean } = {}
	local planSlotsByLevel: { [number]: { [number]: boolean } } = {}
	for index, plan in plans do
		local path = `MAP_GENERATION.FORMATIONS.MAJOR_LANDMARK_PLAN[{index}]`
		local id = expectNonemptyString(plan.id, `{path}.id`)
		if id ~= requiredPlanIds[index] then
			error(`[MapGenerationValidator] Planned major landmark {index} must be {requiredPlanIds[index]}`, 2)
		end
		if planIds[id] then
			error(`[MapGenerationValidator] Duplicate planned major landmark {id}`, 2)
		end
		planIds[id] = true
		local placementPriority = plan.placementPriority
		expectPositiveInteger(placementPriority, `{path}.placementPriority`)
		if placementPriority > #plans or placementPriorities[placementPriority] then
			error(`[MapGenerationValidator] Planned major placement priorities must permute 1 through {#plans}`, 2)
		end
		placementPriorities[placementPriority] = true
		local archetype = expectNonemptyString(plan.archetype, `{path}.archetype`)
		local archetypeDefinition = FORMATIONS.ARCHETYPES[archetype]
		if type(archetypeDefinition) ~= "table" or archetypeDefinition.scaleClass ~= "Major" then
			error(`[MapGenerationValidator] Planned landmark {id} must reference a major archetype`, 2)
		end
		local revealLevel = expectRevealLevel(plan.revealLevel, `{path}.revealLevel`)
		if revealLevel < 2 then
			error(`[MapGenerationValidator] Planned major landmark {id} cannot occupy Level 1`, 2)
		end
		if id == "CrimsonAnomaly" and (revealLevel ~= 5 or archetype ~= "OuterAnomalyCrater") then
			error("[MapGenerationValidator] CrimsonAnomaly must be the Level-5 outer anomaly landmark", 2)
		end
		expectPositiveInteger(plan.silhouetteSlot, `{path}.silhouetteSlot`)
		if plan.silhouetteSlot > FORMATIONS.MAJOR_COUNT_BY_LEVEL[revealLevel] then
			error(`[MapGenerationValidator] Planned landmark {id} exceeds its region's silhouette slots`, 2)
		end
		local slots = planSlotsByLevel[revealLevel]
		if slots == nil then
			slots = {}
			planSlotsByLevel[revealLevel] = slots
		end
		if slots[plan.silhouetteSlot] then
			error(`[MapGenerationValidator] Reveal level {revealLevel} repeats a major silhouette slot`, 2)
		end
		slots[plan.silhouetteSlot] = true
		if expectBoolean(plan.required, `{path}.required`) ~= true then
			error(`[MapGenerationValidator] Planned major landmark {id} must be required`, 2)
		end
		local associatedResources = expectStringArray(plan.associatedResources, `{path}.associatedResources`)
		for _, resourceId in associatedResources do
			local resourceDefinition = RESOURCES.DEFINITIONS[resourceId]
			if type(resourceDefinition) ~= "table" then
				error(`[MapGenerationValidator] Planned landmark {id} references unknown resource {resourceId}`, 2)
			end
			local hasCompatibleHabitat = false
			for _, habitat in resourceDefinition.primaryHabitats do
				if table.find(archetypeDefinition.habitats, habitat) then
					hasCompatibleHabitat = true
					break
				end
			end
			if not hasCompatibleHabitat then
				for _, habitat in resourceDefinition.secondaryHabitats do
					if table.find(archetypeDefinition.habitats, habitat) then
						hasCompatibleHabitat = true
						break
					end
				end
			end
			if not hasCompatibleHabitat then
				error(`[MapGenerationValidator] Planned landmark {id} cannot host associated resource {resourceId}`, 2)
			end
		end
	end
	for level = 2, MAX_LEVEL do
		local slots = planSlotsByLevel[level]
		for slot = 1, FORMATIONS.MAJOR_COUNT_BY_LEVEL[level] do
			if slots == nil or slots[slot] ~= true then
				error(`[MapGenerationValidator] Reveal level {level} is missing planned silhouette {slot}`, 2)
			end
		end
	end
	if not planIds.CrimsonAnomaly then
		error("[MapGenerationValidator] Level 5 requires the mandatory CrimsonAnomaly landmark", 2)
	end

	local levelOneGuarantees = expectStringArray(
		FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES,
		"MAP_GENERATION.FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES"
	)
	for _, archetype in levelOneGuarantees do
		local definition = FORMATIONS.ARCHETYPES[archetype]
		if type(definition) ~= "table" or definition.scaleClass ~= "Medium" then
			error(`[MapGenerationValidator] Level 1 guarantee {archetype} must reference a medium archetype`, 2)
		end
	end
	local introductionHabitats = expectTable(
		FORMATIONS.LEVEL_ONE_INTRODUCTION_HABITATS,
		"MAP_GENERATION.FORMATIONS.LEVEL_ONE_INTRODUCTION_HABITATS"
	)
	for archetype, habitat in introductionHabitats do
		local definition = FORMATIONS.ARCHETYPES[archetype]
		if type(definition) ~= "table" or definition.scaleClass ~= "Medium" then
			error(
				`[MapGenerationValidator] Level 1 introduction habitat references non-medium {tostring(archetype)}`,
				2
			)
		end
		local resolvedHabitat = expectNonemptyString(
			habitat,
			`MAP_GENERATION.FORMATIONS.LEVEL_ONE_INTRODUCTION_HABITATS.{tostring(archetype)}`
		)
		if not table.find(definition.habitats, resolvedHabitat) then
			error(
				`[MapGenerationValidator] Level 1 introduction habitat {resolvedHabitat} is invalid for {archetype}`,
				2
			)
		end
	end

	local allowedOverlapPolicies = {
		Avoid = true,
		ComposedOnly = true,
		AllowNonDestructive = true,
		Allow = true,
	}
	local overlapRules = expectTable(FORMATIONS.OVERLAP_RULES, "MAP_GENERATION.FORMATIONS.OVERLAP_RULES")
	for _, scaleClass in { "Major", "Medium", "Small" } do
		local row = expectTable(overlapRules[scaleClass], `MAP_GENERATION.FORMATIONS.OVERLAP_RULES.{scaleClass}`)
		for _, targetClass in { "Major", "Medium", "Small", "Decor" } do
			if not allowedOverlapPolicies[row[targetClass]] then
				error(`[MapGenerationValidator] Invalid overlap policy for {scaleClass}/{targetClass}`, 2)
			end
		end
	end
	expectStringArray(overlapRules.PROTECTED_CLASSES, "MAP_GENERATION.FORMATIONS.OVERLAP_RULES.PROTECTED_CLASSES")
	for _, key in
		{
			"MAJOR_MINIMUM_CENTER_SPACING_SCALE",
			"MEDIUM_MINIMUM_CENTER_SPACING_SCALE",
			"SMALL_MAXIMUM_OVERLAP_RATIO",
		}
	do
		expectUnitRatio(overlapRules[key], `MAP_GENERATION.FORMATIONS.OVERLAP_RULES.{key}`)
	end
	expectPositive(
		overlapRules.NON_DESTRUCTIVE_SLOPE_GUARD_DEGREES,
		"MAP_GENERATION.FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_SLOPE_GUARD_DEGREES"
	)
	if overlapRules.NON_DESTRUCTIVE_SLOPE_GUARD_DEGREES >= TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
		error("[MapGenerationValidator] Non-destructive slope guard leaves no usable slope budget", 2)
	end
	expectPositiveInteger(
		overlapRules.NON_DESTRUCTIVE_RADIAL_PROBE_COUNT,
		"MAP_GENERATION.FORMATIONS.OVERLAP_RULES.NON_DESTRUCTIVE_RADIAL_PROBE_COUNT"
	)
	if overlapRules.NON_DESTRUCTIVE_RADIAL_PROBE_COUNT < 8 then
		error("[MapGenerationValidator] Non-destructive radial probe count must cover every octant", 2)
	end
	for _, key in
		{
			"MAJOR_PER_SLOT",
			"MAJOR_ROUTE_FALLBACK_YAW_STEPS",
			"MEDIUM_PER_SLOT",
			"LEVEL_ONE_GUARANTEE_PER_TYPE",
			"LEVEL_ONE_FALLBACK_RADIAL_STEPS",
			"LEVEL_ONE_FALLBACK_ANGLE_STEPS",
			"LEVEL_ONE_FALLBACK_PROFILE_VARIANTS",
			"LEVEL_ONE_FALLBACK_YAW_STEPS",
			"SOCKETS_PER_FORMATION",
		}
	do
		expectPositiveInteger(FORMATIONS.PLACEMENT_ATTEMPTS[key], `MAP_GENERATION.FORMATIONS.PLACEMENT_ATTEMPTS.{key}`)
	end
	if FORMATIONS.PLACEMENT_ATTEMPTS.MAJOR_ROUTE_FALLBACK_YAW_STEPS < 4 then
		error("[MapGenerationValidator] Major route-fallback yaw strata must cover every quadrant", 2)
	end
	if FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_GUARANTEE_PER_TYPE <= FORMATIONS.PLACEMENT_ATTEMPTS.MEDIUM_PER_SLOT then
		error(
			"[MapGenerationValidator] Level-one guaranteed formations require a larger placement budget than ordinary Medium slots",
			2
		)
	end
	if
		FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_RADIAL_STEPS < 3
		or FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_ANGLE_STEPS < 24
		or FORMATIONS.PLACEMENT_ATTEMPTS.LEVEL_ONE_FALLBACK_YAW_STEPS < 4
	then
		error("[MapGenerationValidator] Level-one deterministic fallback does not cover enough spatial strata", 2)
	end
	local socketGeometry =
		expectTable(FORMATIONS.RESOURCE_SOCKET_GEOMETRY, "MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_GEOMETRY")
	expectPositive(
		socketGeometry.RADIAL_OUTER_EJECTA_RATIO,
		"MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_GEOMETRY.RADIAL_OUTER_EJECTA_RATIO"
	)
	if socketGeometry.RADIAL_OUTER_EJECTA_RATIO < 1 then
		error("[MapGenerationValidator] Radial outer-ejecta anchors must reach the authored formation edge", 2)
	end
	for _, key in
		{
			"LINEAR_MAXIMUM_ALONG_RATIO",
			"LINEAR_MAXIMUM_ACROSS_RATIO",
			"LINEAR_EDGE_MINIMUM_ACROSS_RATIO",
			"ENTRANCE_POCKET_MAXIMUM_ALONG_RATIO",
			"ENTRANCE_POCKET_ACROSS_SCALE",
		}
	do
		expectUnitRatio(socketGeometry[key], `MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_GEOMETRY.{key}`)
	end
	expectPositive(
		socketGeometry.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO,
		"MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_GEOMETRY.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO"
	)
	if socketGeometry.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO < 1 then
		error("[MapGenerationValidator] Linear edge anchors must reach the authored formation edge", 2)
	end
	if socketGeometry.LINEAR_EDGE_MINIMUM_ACROSS_RATIO >= socketGeometry.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO then
		error("[MapGenerationValidator] Linear edge-anchor across range must be increasing", 2)
	end
	expectUnitRatio(
		socketGeometry.ENTRANCE_POCKET_MINIMUM_ALONG_RATIO,
		"MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_GEOMETRY.ENTRANCE_POCKET_MINIMUM_ALONG_RATIO",
		true
	)
	if socketGeometry.ENTRANCE_POCKET_MINIMUM_ALONG_RATIO >= socketGeometry.ENTRANCE_POCKET_MAXIMUM_ALONG_RATIO then
		error("[MapGenerationValidator] Entrance-pocket along range must be increasing", 2)
	end
	local socketDensity =
		expectTable(FORMATIONS.RESOURCE_SOCKET_DENSITY, "MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_DENSITY")
	for _, scaleClass in { "Major", "Medium" } do
		local density =
			expectTable(socketDensity[scaleClass], `MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_DENSITY.{scaleClass}`)
		expectPositiveInteger(
			density.minimumCount,
			`MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_DENSITY.{scaleClass}.minimumCount`
		)
		expectPositiveInteger(
			density.perSocketClass,
			`MAP_GENERATION.FORMATIONS.RESOURCE_SOCKET_DENSITY.{scaleClass}.perSocketClass`
		)
	end

	local mediumByLevel =
		expectTable(FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL, "MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL")
	for level = 1, MAX_LEVEL do
		local levelDefinition =
			expectTable(mediumByLevel[level], `MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[{level}]`)
		expectPositiveInteger(
			levelDefinition.count,
			`MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[{level}].count`
		)
		if level == 1 and levelDefinition.count < #levelOneGuarantees then
			error("[MapGenerationValidator] Level 1 medium count cannot fit its guaranteed landmarks", 2)
		end
		if levelDefinition.requiredArchetypes ~= nil then
			local requiredArchetypes = expectStringArray(
				levelDefinition.requiredArchetypes,
				`MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[{level}].requiredArchetypes`
			)
			if #requiredArchetypes > levelDefinition.count then
				error(`[MapGenerationValidator] Level {level} required archetypes exceed its medium count`, 2)
			end
			local claimed: { [string]: boolean } = {}
			for _, archetype in requiredArchetypes do
				local definition = FORMATIONS.ARCHETYPES[archetype]
				if claimed[archetype] or type(definition) ~= "table" or definition.scaleClass ~= "Medium" then
					error(`[MapGenerationValidator] Level {level} has invalid required archetype {archetype}`, 2)
				end
				claimed[archetype] = true
			end
		end
		local weights = expectTable(
			levelDefinition.weights,
			`MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[{level}].weights`
		)
		local totalWeight = 0
		for archetype, weight in weights do
			local definition = FORMATIONS.ARCHETYPES[archetype]
			if type(definition) ~= "table" or definition.scaleClass ~= "Medium" then
				error(
					`[MapGenerationValidator] Level {level} weights reference non-medium archetype {tostring(archetype)}`,
					2
				)
			end
			expectPositive(weight, `MAP_GENERATION.FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[{level}].weights.{archetype}`)
			totalWeight += weight
		end
		if math.abs(totalWeight - 100) > EPSILON then
			error(`[MapGenerationValidator] Level {level} medium formation weights must total 100`, 2)
		end
	end
end

local function validateResourceCatalogConfig()
	expectTable(RESOURCES, "MAP_GENERATION.RESOURCES")
	if type(RESOURCES.ORDER) ~= "table" or #RESOURCES.ORDER ~= #REQUIRED_RESOURCE_IDS then
		error("[MapGenerationValidator] Resource catalog must contain all nine resources", 2)
	end
	local resourcesInOrder: { [string]: boolean } = {}
	local allowedImpactFamilies = { Rock = true, Metal = true, Crystal = true }
	for _, resourceId in RESOURCES.ORDER do
		if not table.find(REQUIRED_RESOURCE_IDS, resourceId) or resourcesInOrder[resourceId] then
			error(`[MapGenerationValidator] Resource order contains invalid or duplicate ID {tostring(resourceId)}`, 2)
		end
		resourcesInOrder[resourceId] = true
		local definition =
			expectTable(RESOURCES.DEFINITIONS[resourceId], `MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}`)
		if definition.id ~= resourceId then
			error(`[MapGenerationValidator] Resource definition {resourceId} has a mismatched id`, 2)
		end
		if definition.category ~= "Metal" and definition.category ~= "Crystal" then
			error(`[MapGenerationValidator] Resource {resourceId} has an invalid category`, 2)
		end
		expectRevealLevel(
			definition.firstReliableLevel,
			`MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}.firstReliableLevel`
		)
		local primaryHabitats = expectStringArray(
			definition.primaryHabitats,
			`MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}.primaryHabitats`
		)
		local secondaryHabitats = expectStringArray(
			definition.secondaryHabitats,
			`MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}.secondaryHabitats`
		)
		for _, habitat in secondaryHabitats do
			if table.find(primaryHabitats, habitat) then
				error(`[MapGenerationValidator] Resource {resourceId} repeats habitat {habitat}`, 2)
			end
		end
		expectNonemptyString(
			definition.discoveryHint,
			`MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}.discoveryHint`
		)
		if not allowedImpactFamilies[definition.impactFamily] then
			error(`[MapGenerationValidator] Resource {resourceId} has an invalid impact family`, 2)
		end
		expectBoolean(definition.rareAmbience, `MAP_GENERATION.RESOURCES.DEFINITIONS.{resourceId}.rareAmbience`)
		if definition.assetPrefix ~= `Ore_{resourceId}_` then
			error(`[MapGenerationValidator] Resource {resourceId} asset prefix is inconsistent`, 2)
		end
	end
	for _, resourceId in REQUIRED_RESOURCE_IDS do
		if not resourcesInOrder[resourceId] then
			error(`[MapGenerationValidator] Missing resource {resourceId}`, 2)
		end
	end

	local expectedDepositClasses = {
		Small = { nodeSize = "Small", multiplier = 1 },
		Standard = { nodeSize = "Medium", multiplier = 2 },
		Rich = { nodeSize = "Large", multiplier = 3 },
	}
	if #RESOURCES.DEPOSIT_CLASS_ORDER ~= 3 then
		error("[MapGenerationValidator] Exactly three deposit classes are required", 2)
	end
	local depositSelectionWeight = 0
	for _, classId in RESOURCES.DEPOSIT_CLASS_ORDER do
		local expected = expectedDepositClasses[classId]
		local definition = RESOURCES.DEPOSIT_CLASSES[classId]
		if expected == nil or type(definition) ~= "table" then
			error(`[MapGenerationValidator] Invalid deposit class {tostring(classId)}`, 2)
		end
		if definition.nodeSize ~= expected.nodeSize or definition.integerRewardMultiplier ~= expected.multiplier then
			error(`[MapGenerationValidator] Deposit class {classId} has an invalid node-size or reward mapping`, 2)
		end
		expectNonemptyString(
			definition.templateSuffix,
			`MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES.{classId}.templateSuffix`
		)
		expectPositive(definition.selectionWeight, `MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES.{classId}.selectionWeight`)
		depositSelectionWeight += definition.selectionWeight
		local pieceRange = expectTable(
			definition.visiblePieceCount,
			`MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES.{classId}.visiblePieceCount`
		)
		expectPositiveInteger(
			pieceRange.minimum,
			`MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES.{classId}.visiblePieceCount.minimum`
		)
		expectPositiveInteger(
			pieceRange.maximum,
			`MAP_GENERATION.RESOURCES.DEPOSIT_CLASSES.{classId}.visiblePieceCount.maximum`
		)
		if pieceRange.maximum < pieceRange.minimum then
			error(`[MapGenerationValidator] Deposit class {classId} visible-piece range is invalid`, 2)
		end
	end
	if math.abs(depositSelectionWeight - 100) > EPSILON then
		error("[MapGenerationValidator] Deposit-class selection weights must total 100", 2)
	end

	local allocation = expectTable(RESOURCES.ALLOCATION, "MAP_GENERATION.RESOURCES.ALLOCATION")
	expectUnitRatio(allocation.GUARANTEED_RATIO, "MAP_GENERATION.RESOURCES.ALLOCATION.GUARANTEED_RATIO")
	expectUnitRatio(allocation.BONUS_RATIO, "MAP_GENERATION.RESOURCES.ALLOCATION.BONUS_RATIO")
	expectPositive(allocation.RATIO_TOLERANCE, "MAP_GENERATION.RESOURCES.ALLOCATION.RATIO_TOLERANCE")
	if
		math.abs(allocation.GUARANTEED_RATIO - 0.7) > EPSILON
		or math.abs(allocation.BONUS_RATIO - 0.3) > EPSILON
		or math.abs(allocation.GUARANTEED_RATIO + allocation.BONUS_RATIO - 1) > EPSILON
	then
		error("[MapGenerationValidator] Resource allocation policy must remain 70/30", 2)
	end
	if
		allocation.RATIO_TOLERANCE >= allocation.GUARANTEED_RATIO
		or allocation.GUARANTEED_RATIO + allocation.RATIO_TOLERANCE >= 1
	then
		error("[MapGenerationValidator] Resource allocation ratio tolerance is invalid", 2)
	end
	expectPositive(allocation.DEMAND_SAFETY_MULTIPLIER, "MAP_GENERATION.RESOURCES.ALLOCATION.DEMAND_SAFETY_MULTIPLIER")
	if allocation.MAX_PARTY_SIZE ~= 6 then
		error("[MapGenerationValidator] Resource allocation must support parties of six", 2)
	end
	if allocation.MINIMUM_DISTINCT_SECTORS ~= 3 then
		error("[MapGenerationValidator] Guaranteed resources must span three sectors", 2)
	end
	if math.abs(allocation.MAX_GUARANTEED_SECTOR_SHARE - 0.45) > EPSILON then
		error("[MapGenerationValidator] Guaranteed sector share cap must remain 45 percent", 2)
	end
	expectPositiveInteger(
		allocation.MINIMUM_INDEPENDENT_DEPOSITS,
		"MAP_GENERATION.RESOURCES.ALLOCATION.MINIMUM_INDEPENDENT_DEPOSITS"
	)
	expectPositiveInteger(
		allocation.INTRODUCTION_DEPOSIT_COUNT,
		"MAP_GENERATION.RESOURCES.ALLOCATION.INTRODUCTION_DEPOSIT_COUNT"
	)

	local crimsonite = expectTable(RESOURCES.CRIMSONITE, "MAP_GENERATION.RESOURCES.CRIMSONITE")
	if crimsonite.MINIMUM_INDEPENDENT_SITES < 2 or crimsonite.BACKUP_SITE_COUNT < 1 then
		error("[MapGenerationValidator] Crimsonite requires primary and backup sites", 2)
	end
	expectPositiveInteger(
		crimsonite.PRIMARY_ANOMALY_SITE_COUNT,
		"MAP_GENERATION.RESOURCES.CRIMSONITE.PRIMARY_ANOMALY_SITE_COUNT"
	)
	expectPositiveInteger(
		crimsonite.BACKUP_MINIMUM_SECTOR_SEPARATION,
		"MAP_GENERATION.RESOURCES.CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION"
	)
	expectNonemptyString(crimsonite.PRIMARY_HABITAT, "MAP_GENERATION.RESOURCES.CRIMSONITE.PRIMARY_HABITAT")
	expectNonemptyString(crimsonite.BACKUP_HABITAT, "MAP_GENERATION.RESOURCES.CRIMSONITE.BACKUP_HABITAT")
	expectPositiveInteger(
		crimsonite.INNER_PRIMARY_SOCKET_COUNT,
		"MAP_GENERATION.RESOURCES.CRIMSONITE.INNER_PRIMARY_SOCKET_COUNT"
	)
	expectPositive(
		crimsonite.INNER_PRIMARY_SOCKET_REACH_MARGIN_STUDS,
		"MAP_GENERATION.RESOURCES.CRIMSONITE.INNER_PRIMARY_SOCKET_REACH_MARGIN_STUDS"
	)
	expectPositive(
		crimsonite.INNER_PRIMARY_SOCKET_SPACING_STUDS,
		"MAP_GENERATION.RESOURCES.CRIMSONITE.INNER_PRIMARY_SOCKET_SPACING_STUDS"
	)
	if crimsonite.PRIMARY_HABITAT == crimsonite.BACKUP_HABITAT then
		error("[MapGenerationValidator] Crimsonite backup habitat must be independent", 2)
	end

	local tracePolicy = expectTable(RESOURCES.TRACE_POLICY, "MAP_GENERATION.RESOURCES.TRACE_POLICY")
	expectBoolean(tracePolicy.ENABLED, "MAP_GENERATION.RESOURCES.TRACE_POLICY.ENABLED")
	expectPositiveInteger(
		tracePolicy.MAXIMUM_LEVELS_EARLY,
		"MAP_GENERATION.RESOURCES.TRACE_POLICY.MAXIMUM_LEVELS_EARLY"
	)
	expectPositiveInteger(
		tracePolicy.MAXIMUM_DEPOSITS_PER_LEVEL,
		"MAP_GENERATION.RESOURCES.TRACE_POLICY.MAXIMUM_DEPOSITS_PER_LEVEL"
	)
	expectPositive(tracePolicy.MAXIMUM_YIELD_UNITS, "MAP_GENERATION.RESOURCES.TRACE_POLICY.MAXIMUM_YIELD_UNITS")
	if type(RESOURCES.DEPOSIT_CLASSES[tracePolicy.DEPOSIT_CLASS]) ~= "table" then
		error("[MapGenerationValidator] Trace policy references an unknown deposit class", 2)
	end

	for level = 1, MAX_LEVEL do
		expectNonnegativeInteger(
			RESOURCES.BONUS_DEPOSIT_COUNT_BY_LEVEL[level],
			`MAP_GENERATION.RESOURCES.BONUS_DEPOSIT_COUNT_BY_LEVEL[{level}]`
		)
	end
	for _, resourceId in REQUIRED_RESOURCE_IDS do
		expectPositive(
			RESOURCES.NON_ECONOMIC_CONTENT_FLOORS[resourceId],
			`MAP_GENERATION.RESOURCES.NON_ECONOMIC_CONTENT_FLOORS.{resourceId}`
		)
	end

	local accessibility = expectTable(RESOURCES.ACCESSIBILITY, "MAP_GENERATION.RESOURCES.ACCESSIBILITY")
	for _, key in
		{
			"PLACEMENT_ATTEMPTS_PER_DEPOSIT",
			"STANDING_SAMPLE_COUNT",
			"MINIMUM_ACCESSIBLE_APPROACH_COUNT",
			"REQUIRED_LEVEL_SAFE_SOCKET_FLOOR",
			"RECOVERY_BOUNDARY_ATTEMPTS_PER_FORMATION",
			"RECOVERY_INTERIOR_ATTEMPTS_PER_FORMATION",
			"MAX_ALLOCATION_RECOVERY_SOCKETS",
		}
	do
		expectPositiveInteger(accessibility[key], `MAP_GENERATION.RESOURCES.ACCESSIBILITY.{key}`)
	end
	for _, key in
		{
			"MAX_SLOPE_DEGREES",
			"MINIMUM_STANDING_RADIUS_STUDS",
			"APPROACH_RADIUS_STUDS",
			"CAMP_CLEARANCE_STUDS",
			"RAID_ROUTE_CLEARANCE_STUDS",
			"POI_CLEARANCE_STUDS",
			"DECOR_CLEARANCE_STUDS",
			"MAXIMUM_INTERACTION_HEIGHT_DELTA_STUDS",
			"INTRODUCTION_SOCKET_SPACING_STUDS",
			"MINIMUM_DEPOSIT_SPACING_STUDS",
		}
	do
		expectPositive(accessibility[key], `MAP_GENERATION.RESOURCES.ACCESSIBILITY.{key}`)
	end
	for _, key in { "MAXIMUM_BURIAL_STUDS", "MAXIMUM_FLOAT_STUDS" } do
		expectNonnegative(accessibility[key], `MAP_GENERATION.RESOURCES.ACCESSIBILITY.{key}`)
	end
	for _, key in
		{
			"MINIMUM_SURFACE_EXPOSURE_RATIO",
			"INTRODUCTION_MAX_DISTANCE_RATIO",
			"RICH_MINIMUM_DISTANCE_RATIO",
			"RECOVERY_INFLUENCE_INSET_RATIO",
		}
	do
		expectUnitRatio(accessibility[key], `MAP_GENERATION.RESOURCES.ACCESSIBILITY.{key}`)
	end
	if accessibility.MINIMUM_ACCESSIBLE_APPROACH_COUNT > accessibility.STANDING_SAMPLE_COUNT then
		error("[MapGenerationValidator] Resource accessible-approach floor exceeds its sample count", 2)
	end
	if accessibility.MAX_SLOPE_DEGREES > TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
		error("[MapGenerationValidator] Resource slope limit exceeds the general Terrain limit", 2)
	end
	if
		accessibility.CAMP_CLEARANCE_STUDS
		< TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS
	then
		error("[MapGenerationValidator] Resource camp clearance must cover the camp Terrain blend", 2)
	end
	if accessibility.POI_CLEARANCE_STUDS < TERRAIN.POI_PAD_BLEND_STUDS then
		error("[MapGenerationValidator] Resource POI clearance must cover the POI Terrain pad blend", 2)
	end
end

local function validateGuaranteedResourceHabitats()
	local habitatClaimCount: { [string]: number } = {}
	for _, resourceId in RESOURCES.ORDER do
		local resourceDefinition = RESOURCES.DEFINITIONS[resourceId]
		local claimedByResource: { [string]: boolean } = {}
		for _, habitat in resourceDefinition.primaryHabitats do
			claimedByResource[habitat] = true
		end
		for _, habitat in resourceDefinition.secondaryHabitats do
			claimedByResource[habitat] = true
		end
		for habitat in claimedByResource do
			habitatClaimCount[habitat] = (habitatClaimCount[habitat] or 0) + 1
		end
	end

	local function addArchetypeHabitats(archetype: string, habitats: { [string]: boolean })
		local definition = FORMATIONS.ARCHETYPES[archetype]
		for _, habitat in definition.habitats do
			habitats[habitat] = true
		end
	end

	for level = 1, MAX_LEVEL do
		local guaranteedHabitats: { [string]: boolean } = {}
		for _, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
			if plan.revealLevel == level then
				addArchetypeHabitats(plan.archetype, guaranteedHabitats)
			end
		end
		local guaranteedMediumArchetypes = if level == 1
			then FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES
			else FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[level].requiredArchetypes or {}
		for _, archetype in guaranteedMediumArchetypes do
			addArchetypeHabitats(archetype, guaranteedHabitats)
		end

		local regionId = REGIONS.BY_LEVEL[level]
		local regionDefinition = REGIONS.DEFINITIONS[regionId]
		local requiredResources: { string } = {}
		for _, resourceId in regionDefinition.newResources do
			table.insert(requiredResources, resourceId)
		end
		for _, resourceId in regionDefinition.continuingResources do
			table.insert(requiredResources, resourceId)
		end
		for _, resourceId in requiredResources do
			local resourceDefinition = RESOURCES.DEFINITIONS[resourceId]
			local hasGuaranteedHabitat = false
			local hasExclusiveGuaranteedHabitat = false
			for _, habitat in resourceDefinition.primaryHabitats do
				if guaranteedHabitats[habitat] then
					hasGuaranteedHabitat = true
					hasExclusiveGuaranteedHabitat = hasExclusiveGuaranteedHabitat or habitatClaimCount[habitat] == 1
				end
			end
			for _, habitat in resourceDefinition.secondaryHabitats do
				if guaranteedHabitats[habitat] then
					hasGuaranteedHabitat = true
					hasExclusiveGuaranteedHabitat = hasExclusiveGuaranteedHabitat or habitatClaimCount[habitat] == 1
				end
			end
			if not hasGuaranteedHabitat then
				error(
					`[MapGenerationValidator] Reveal level {level} has no guaranteed formation habitat for {resourceId}`,
					2
				)
			end
			if not hasExclusiveGuaranteedHabitat then
				error(
					`[MapGenerationValidator] Reveal level {level} has no exclusive guaranteed recovery habitat for {resourceId}`,
					2
				)
			end
		end
	end
end

local function validateImportedRockConfig(familyOrder: { string })
	local rockAssets = expectTable(DECOR.ROCK_ASSETS, "MAP_GENERATION.DECOR.ROCK_ASSETS")
	local expectedCategories = {
		{ id = "Formation_Low", path = { "Rocks", "Formation", "Formation_Low" } },
		{ id = "Formation_Medium", path = { "Rocks", "Formation", "Formation_Medium" } },
		{ id = "Formation_Tall", path = { "Rocks", "Formation", "Formation_Tall" } },
		{ id = "Loose_Small", path = { "Rocks", "Loose", "Loose_Small" } },
		{ id = "Loose_Medium", path = { "Rocks", "Loose", "Loose_Medium" } },
		{ id = "Loose_Upright", path = { "Rocks", "Loose", "Loose_Upright" } },
	}
	local categoryOrder =
		expectStringArray(rockAssets.CATEGORY_ORDER, "MAP_GENERATION.DECOR.ROCK_ASSETS.CATEGORY_ORDER")
	if #categoryOrder ~= #expectedCategories then
		error("[MapGenerationValidator] Imported rock category order must contain the six authored categories", 2)
	end
	local categories = expectTable(rockAssets.CATEGORIES, "MAP_GENERATION.DECOR.ROCK_ASSETS.CATEGORIES")
	local categorySet: { [string]: boolean } = {}
	for index, expected in expectedCategories do
		local categoryId = categoryOrder[index]
		if categoryId ~= expected.id then
			error(`[MapGenerationValidator] Imported rock category {index} must be {expected.id}`, 2)
		end
		categorySet[categoryId] = true
		local path = `MAP_GENERATION.DECOR.ROCK_ASSETS.CATEGORIES.{categoryId}`
		local definition = expectTable(categories[categoryId], path)
		local sourcePath = expectStringArray(definition.path, `{path}.path`)
		if #sourcePath ~= #expected.path then
			error(`[MapGenerationValidator] {path}.path does not match the authored rock hierarchy`, 2)
		end
		for segmentIndex, expectedSegment in expected.path do
			if sourcePath[segmentIndex] ~= expectedSegment then
				error(`[MapGenerationValidator] {path}.path does not match the authored rock hierarchy`, 2)
			end
		end
		validateRange(definition.scale, `{path}.scale`)
		validateRange(definition.burialRatio, `{path}.burialRatio`, true)
		if definition.burialRatio.maximum > 0.5 then
			error(`[MapGenerationValidator] {path}.burialRatio cannot bury more than half the asset`, 2)
		end
		expectUnitRatio(definition.normalAlignmentRatio, `{path}.normalAlignmentRatio`, true)
		expectPositive(definition.maximumTiltDegrees, `{path}.maximumTiltDegrees`)
		if definition.maximumTiltDegrees > 45 then
			error(`[MapGenerationValidator] {path}.maximumTiltDegrees must stay at or below 45`, 2)
		end
		if
			definition.collisionClass ~= "None"
			and definition.collisionClass ~= "Simplified"
			and definition.collisionClass ~= "Cover"
		then
			error(`[MapGenerationValidator] {path}.collisionClass is invalid`, 2)
		end
		expectUnitRatio(definition.minimumSeparationRatio, `{path}.minimumSeparationRatio`)
		expectPositive(definition.maximumPlacementFootprintRadiusStuds, `{path}.maximumPlacementFootprintRadiusStuds`)
	end
	for categoryId in categories do
		if type(categoryId) ~= "string" or not categorySet[categoryId] then
			error(`[MapGenerationValidator] Unknown imported rock category {tostring(categoryId)}`, 2)
		end
	end

	local weightsByFamily =
		expectTable(rockAssets.FAMILY_CATEGORY_WEIGHTS, "MAP_GENERATION.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS")
	local assemblies = expectTable(rockAssets.ASSEMBLIES, "MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES")
	local overrides = expectTable(
		assemblies.FORMATION_OVERRIDES_BY_LEVEL,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.FORMATION_OVERRIDES_BY_LEVEL"
	)
	local overrideLevelCount = 0
	for level, archetypeOverrides in overrides do
		overrideLevelCount += 1
		if level ~= 1 then
			error("[MapGenerationValidator] Rock assembly override must apply only to level 1", 2)
		end
		local overrideCount = 0
		for archetype, assemblyType in expectTable(archetypeOverrides, "level 1 rock assembly overrides") do
			overrideCount += 1
			if archetype ~= "LowRidge" or assemblyType ~= "CompactRidge" then
				error(
					"[MapGenerationValidator] Level 1 rock assembly override must target only LowRidge/CompactRidge",
					2
				)
			end
		end
		if overrideCount ~= 1 then
			error("[MapGenerationValidator] Level 1 rock assembly override must contain LowRidge/CompactRidge", 2)
		end
	end
	if overrideLevelCount ~= 1 then
		error("[MapGenerationValidator] Rock assembly overrides must contain only level 1", 2)
	end
	local expectedAssemblyOrder = {
		"CraterEjecta",
		"CompactRidge",
		"RidgeFeature",
		"LocalOutcrop",
		"BoulderField",
		"SightlineFormation",
	}
	local assemblyOrder = expectStringArray(assemblies.ORDER, "MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.ORDER")
	if #assemblyOrder ~= #expectedAssemblyOrder then
		error("[MapGenerationValidator] Rock assembly library must contain exactly six assembly types", 2)
	end
	local assemblyDefinitions =
		expectTable(assemblies.DEFINITIONS, "MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS")
	expectUnitRatio(
		assemblies.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO"
	)
	expectUnitRatio(
		assemblies.CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO"
	)
	local expectedRequiredCoreCounts = {
		CraterEjecta = 4,
		CompactRidge = 3,
		RidgeFeature = 3,
		LocalOutcrop = 4,
		BoulderField = 6,
	}
	local expectedGenericRecipeCategories = {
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
	for index, assemblyType in expectedAssemblyOrder do
		if assemblyOrder[index] ~= assemblyType then
			error(`[MapGenerationValidator] Rock assembly {index} must be {assemblyType}`, 2)
		end
		local recipe = expectTable(
			assemblyDefinitions[assemblyType],
			`MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS.{assemblyType}`
		)
		if #recipe == 0 then
			error(`[MapGenerationValidator] Rock assembly {assemblyType} has no roles`, 2)
		end
		local expectedCategories = expectedGenericRecipeCategories[assemblyType]
		if expectedCategories ~= nil and #recipe ~= #expectedCategories then
			error(`[MapGenerationValidator] Rock assembly {assemblyType} must define the full ten-placement recipe`, 2)
		end
		local requiredCoreCount = 0
		local reachedOptionalEntry = false
		for recipeIndex, entry in recipe do
			expectNonemptyString(entry.role, `rock assembly {assemblyType} role {recipeIndex}`)
			if entry.requiredCore ~= nil and type(entry.requiredCore) ~= "boolean" then
				error(
					`[MapGenerationValidator] Rock assembly {assemblyType} role {recipeIndex} requiredCore is invalid`,
					2
				)
			end
			if entry.requiredCore == true then
				if reachedOptionalEntry then
					error(`[MapGenerationValidator] Rock assembly {assemblyType} required core is not a prefix`, 2)
				end
				requiredCoreCount += 1
			else
				reachedOptionalEntry = true
			end
			if entry.category ~= nil then
				local categoryId =
					expectNonemptyString(entry.category, `rock assembly {assemblyType} category {recipeIndex}`)
				if not categorySet[categoryId] then
					error(`[MapGenerationValidator] Rock assembly {assemblyType} uses unknown category {categoryId}`, 2)
				end
				if expectedCategories ~= nil and categoryId ~= expectedCategories[recipeIndex] then
					error(
						`[MapGenerationValidator] Rock assembly {assemblyType} category {recipeIndex} broke its semantic recipe`,
						2
					)
				end
				if assemblyType ~= "SightlineFormation" and categoryId == "Formation_Tall" then
					error(`[MapGenerationValidator] Rock assembly {assemblyType} cannot use Formation_Tall`, 2)
				end
			end
		end
		local expectedRequiredCoreCount = expectedRequiredCoreCounts[assemblyType]
		if expectedRequiredCoreCount ~= nil and requiredCoreCount ~= expectedRequiredCoreCount then
			error(
				`[MapGenerationValidator] Rock assembly {assemblyType} must require its first {expectedRequiredCoreCount} semantic entries`,
				2
			)
		elseif expectedRequiredCoreCount == nil and requiredCoreCount ~= 0 then
			error(`[MapGenerationValidator] {assemblyType} must declare required cores by role`, 2)
		end
	end
	local requiredCoreRoles =
		expectTable(assemblies.REQUIRED_CORE_ROLES, "MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_ROLES")
	local sightlineRequiredCoreRoles = expectTable(
		requiredCoreRoles.SightlineFormation,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_ROLES.SightlineFormation"
	)
	local expectedSightlineRequiredCoreRoles = {
		Landmark = true,
		SightlineShoulder = true,
		SightlineCoreFoot = true,
	}
	local sightlineRequiredRoleCount = 0
	for role, required in sightlineRequiredCoreRoles do
		if expectedSightlineRequiredCoreRoles[role] ~= true or required ~= true then
			error(`[MapGenerationValidator] SightlineFormation required-core role {tostring(role)} is invalid`, 2)
		end
		sightlineRequiredRoleCount += 1
	end
	if sightlineRequiredRoleCount ~= 3 then
		error("[MapGenerationValidator] SightlineFormation must declare exactly three required-core roles", 2)
	end
	if
		assemblies.SIGHTLINE_CATEGORY ~= "Formation_Tall"
		or assemblies.SIGHTLINE_MAXIMUM_COUNT ~= 1
		or assemblyDefinitions.SightlineFormation[1].category ~= "Formation_Tall"
		or assemblyDefinitions.SightlineFormation[2] == nil
		or assemblyDefinitions.SightlineFormation[2].category ~= "Formation_Medium"
	then
		error("[MapGenerationValidator] SightlineFormation must declare one Tall landmark and a Medium shoulder", 2)
	end
	expectPositive(assemblies.CRATER_OUTWARD_YAW_JITTER_DEGREES, "rock assembly crater yaw jitter")
	local familySet: { [string]: boolean } = {}
	for _, familyId in familyOrder do
		familySet[familyId] = true
		local family = DECOR.FAMILIES[familyId]
		local weights = weightsByFamily[familyId]
		local usesImportedRock = family.primitivePartBudget > 0 and familyId ~= "IndustrialDebris"
		if usesImportedRock then
			if type(weights) ~= "table" or #weights == 0 then
				error(`[MapGenerationValidator] Physical rock family {familyId} needs imported category weights`, 2)
			end
			local claimedCategories: { [string]: boolean } = {}
			for index, entry in weights do
				local path = `MAP_GENERATION.DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS.{familyId}[{index}]`
				local categoryId = expectNonemptyString(entry.category, `{path}.category`)
				if not categorySet[categoryId] or claimedCategories[categoryId] then
					error(`[MapGenerationValidator] {path}.category is unknown or duplicated`, 2)
				end
				claimedCategories[categoryId] = true
				if categoryId == assemblies.SIGHTLINE_CATEGORY then
					error(
						`[MapGenerationValidator] Formation_Tall cannot appear in generic family weights ({familyId})`,
						2
					)
				end
				expectPositive(entry.weight, `{path}.weight`)
			end
		elseif weights ~= nil then
			error(`[MapGenerationValidator] Decor family {familyId} must not publish as an imported rock`, 2)
		end
	end
	for familyId in weightsByFamily do
		if type(familyId) ~= "string" or not familySet[familyId] then
			error(`[MapGenerationValidator] Imported rock weights reference unknown family {tostring(familyId)}`, 2)
		end
	end

	local palette = expectTable(rockAssets.PALETTE, "MAP_GENERATION.DECOR.ROCK_ASSETS.PALETTE")
	local expectedPalette = {
		Slate = Color3.fromRGB(95, 113, 126),
		Rock = Color3.fromRGB(109, 119, 136),
		Basalt = Color3.fromRGB(40, 43, 49),
	}
	for name, expectedColor in expectedPalette do
		if palette[name] ~= expectedColor then
			error(`[MapGenerationValidator] Imported rock palette {name} must match the Terrain palette`, 2)
		end
	end
	for name in palette do
		if type(name) ~= "string" or expectedPalette[name] == nil then
			error(`[MapGenerationValidator] Unknown imported rock palette entry {tostring(name)}`, 2)
		end
	end
	validateRange(rockAssets.BRIGHTNESS_MULTIPLIER, "MAP_GENERATION.DECOR.ROCK_ASSETS.BRIGHTNESS_MULTIPLIER")
	expectPositive(
		rockAssets.SPATIAL_HASH_CELL_SIZE_STUDS,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.SPATIAL_HASH_CELL_SIZE_STUDS"
	)
	expectPositiveInteger(
		rockAssets.MAXIMUM_GENERATED_PARTS,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_PARTS"
	)
	expectPositiveInteger(
		rockAssets.MAXIMUM_GENERATED_INSTANCES,
		"MAP_GENERATION.DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_INSTANCES"
	)
	if
		rockAssets.MAXIMUM_GENERATED_PARTS + DECOR.FAMILIES.IndustrialDebris.maximumMapParts
		> DECOR.BUDGETS.HARD_MAXIMUM_PARTS
	then
		error("[MapGenerationValidator] Imported rocks do not reserve the IndustrialDebris part allowance", 2)
	end
end

local function validateDecorCatalogConfig()
	expectTable(DECOR, "MAP_GENERATION.DECOR")
	local familyOrder = expectStringArray(DECOR.FAMILY_ORDER, "MAP_GENERATION.DECOR.FAMILY_ORDER")
	local requiredDecorFolders =
		expectStringArray(MAP.ASSETS.REQUIRED_DECOR_FOLDERS, "MAP_GENERATION.ASSETS.REQUIRED_DECOR_FOLDERS")
	local requiredDecorFolderSet: { [string]: boolean } = {}
	for _, folderName in requiredDecorFolders do
		if requiredDecorFolderSet[folderName] then
			error(`[MapGenerationValidator] Duplicate required decor asset folder {folderName}`, 2)
		end
		requiredDecorFolderSet[folderName] = true
	end
	local decorFolderByFamily =
		expectTable(MAP.ASSETS.DECOR_FOLDER_BY_FAMILY, "MAP_GENERATION.ASSETS.DECOR_FOLDER_BY_FAMILY")
	local familySet: { [string]: boolean } = {}
	local templateNames: { [string]: boolean } = {}
	local familyBudgetTotal = 0
	for _, familyId in familyOrder do
		familySet[familyId] = true
		local definition = expectTable(DECOR.FAMILIES[familyId], `MAP_GENERATION.DECOR.FAMILIES.{familyId}`)
		local familyTemplateNames =
			expectStringArray(definition.templateNames, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.templateNames`)
		for _, templateName in familyTemplateNames do
			if templateNames[templateName] then
				error(`[MapGenerationValidator] Decor template {templateName} belongs to multiple families`, 2)
			end
			templateNames[templateName] = true
		end
		expectStringArray(definition.habitats, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.habitats`)
		if type(DECOR.COLLISION_CLASSES[definition.collisionClass]) ~= "table" then
			error(`[MapGenerationValidator] Decor family {familyId} references an unknown collision class`, 2)
		end
		expectNonnegativeInteger(
			definition.primitivePartBudget,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.primitivePartBudget`
		)
		local configuredFolder = decorFolderByFamily[familyId]
		if definition.primitivePartBudget > 0 then
			local folderName =
				expectNonemptyString(configuredFolder, `MAP_GENERATION.ASSETS.DECOR_FOLDER_BY_FAMILY.{familyId}`)
			if not requiredDecorFolderSet[folderName] then
				error(`[MapGenerationValidator] Decor family {familyId} maps to unknown asset folder {folderName}`, 2)
			end
		elseif configuredFolder ~= nil then
			error(`[MapGenerationValidator] Terrain-stamp family {familyId} cannot map to a physical asset folder`, 2)
		end
		expectNonnegativeInteger(definition.maximumMapParts, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.maximumMapParts`)
		familyBudgetTotal += definition.maximumMapParts
		if definition.primitivePartBudget == 0 then
			if definition.maximumMapParts ~= 0 or definition.collisionClass ~= "None" then
				error(`[MapGenerationValidator] Terrain-stamp family {familyId} must be zero-part and non-colliding`, 2)
			end
			local terrainStamp =
				expectTable(definition.terrainStamp, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.terrainStamp`)
			expectPositiveInteger(
				terrainStamp.maximumMapStamps,
				`MAP_GENERATION.DECOR.FAMILIES.{familyId}.terrainStamp.maximumMapStamps`
			)
			local profiles = expectTable(
				terrainStamp.profilesByTemplate,
				`MAP_GENERATION.DECOR.FAMILIES.{familyId}.terrainStamp.profilesByTemplate`
			)
			local expectedProfiles: { [string]: boolean } = {}
			for _, templateName in familyTemplateNames do
				expectedProfiles[templateName] = true
				local profile = expectTable(
					profiles[templateName],
					`MAP_GENERATION.DECOR.FAMILIES.{familyId}.terrainStamp.profilesByTemplate.{templateName}`
				)
				expectPositive(profile.radiusStuds, `terrain stamp {templateName}.radiusStuds`)
				expectPositive(profile.depthStuds, `terrain stamp {templateName}.depthStuds`)
				expectNonnegative(profile.rimHeightStuds, `terrain stamp {templateName}.rimHeightStuds`)
				expectUnitRatio(profile.rimBlendRatio, `terrain stamp {templateName}.rimBlendRatio`)
			end
			for templateName in profiles do
				if type(templateName) ~= "string" or not expectedProfiles[templateName] then
					error(`[MapGenerationValidator] Terrain-stamp family {familyId} has an unknown profile`, 2)
				end
			end
		elseif definition.terrainStamp ~= nil then
			error(`[MapGenerationValidator] Physical decor family {familyId} cannot define a Terrain stamp`, 2)
		end
		if definition.generatedColliders ~= nil then
			local generatedPath = `MAP_GENERATION.DECOR.FAMILIES.{familyId}.generatedColliders`
			local generated = expectTable(definition.generatedColliders, generatedPath)
			if
				definition.primitivePartBudget == 0
				or DECOR.COLLISION_CLASSES[definition.collisionClass].usesSimpleCollider ~= true
			then
				error(
					`[MapGenerationValidator] Decor family {familyId} generates colliders without a simple-collider class`,
					2
				)
			end
			local familyTemplateSet: { [string]: boolean } = {}
			for _, templateName in familyTemplateNames do
				familyTemplateSet[templateName] = true
			end
			for templateName, spec in generated do
				if type(templateName) ~= "string" or not familyTemplateSet[templateName] then
					error(`[MapGenerationValidator] {generatedPath} names unknown template {tostring(templateName)}`, 2)
				end
				local specPath = `{generatedPath}.{templateName}`
				local specTable = expectTable(spec, specPath)
				local size = expectTable(specTable.size, `{specPath}.size`)
				local position = expectTable(specTable.position, `{specPath}.position`)
				local rotation = if specTable.rotationDegrees == nil
					then { 0, 0, 0 }
					else expectTable(specTable.rotationDegrees, `{specPath}.rotationDegrees`)
				if #size ~= 3 or #position ~= 3 or #rotation ~= 3 then
					error(`[MapGenerationValidator] {specPath} needs three numbers per vector`, 2)
				end
				for axis = 1, 3 do
					expectPositive(size[axis], `{specPath}.size[{axis}]`)
					expectFiniteNumber(position[axis], `{specPath}.position[{axis}]`)
					expectFiniteNumber(rotation[axis], `{specPath}.rotationDegrees[{axis}]`)
				end
			end
		end
		local cluster = expectTable(definition.cluster, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster`)
		expectNonnegative(
			cluster.densityPerMillionSquareStuds,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.densityPerMillionSquareStuds`
		)
		expectPositiveInteger(cluster.minimumCount, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.minimumCount`)
		expectPositiveInteger(cluster.maximumCount, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.maximumCount`)
		if cluster.maximumCount < cluster.minimumCount then
			error(`[MapGenerationValidator] Decor family {familyId} cluster count range is invalid`, 2)
		end
		expectPositive(
			cluster.minimumRadiusStuds,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.minimumRadiusStuds`
		)
		expectPositive(
			cluster.maximumRadiusStuds,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.maximumRadiusStuds`
		)
		if cluster.maximumRadiusStuds < cluster.minimumRadiusStuds then
			error(`[MapGenerationValidator] Decor family {familyId} cluster radius range is invalid`, 2)
		end
		expectPositive(
			cluster.minimumSpacingStuds,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.minimumSpacingStuds`
		)
		expectPositive(
			cluster.maximumSlopeDegrees,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.maximumSlopeDegrees`
		)
		validateRange(cluster.sinkDepthStuds, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.sinkDepthStuds`, true)
		validateRange(cluster.scale, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.scale`)
		expectUnitRatio(
			cluster.normalAlignmentRatio,
			`MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.normalAlignmentRatio`,
			true
		)
		expectNonnegative(cluster.yawJitterDegrees, `MAP_GENERATION.DECOR.FAMILIES.{familyId}.cluster.yawJitterDegrees`)
	end
	validateImportedRockConfig(familyOrder)
	for familyId in DECOR.FAMILIES do
		if type(familyId) ~= "string" or not familySet[familyId] then
			error(`[MapGenerationValidator] Decor family {tostring(familyId)} is missing from FAMILY_ORDER`, 2)
		end
	end
	for familyId in decorFolderByFamily do
		if type(familyId) ~= "string" or not familySet[familyId] then
			error(
				`[MapGenerationValidator] Asset folder mapping references unknown decor family {tostring(familyId)}`,
				2
			)
		end
	end

	for classId, definition in expectTable(DECOR.COLLISION_CLASSES, "MAP_GENERATION.DECOR.COLLISION_CLASSES") do
		expectNonemptyString(classId, "MAP_GENERATION.DECOR.COLLISION_CLASSES key")
		expectBoolean(definition.visualCanCollide, `MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.visualCanCollide`)
		expectBoolean(definition.visualCanTouch, `MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.visualCanTouch`)
		expectBoolean(definition.visualCanQuery, `MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.visualCanQuery`)
		local usesSimpleCollider = expectBoolean(
			definition.usesSimpleCollider,
			`MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.usesSimpleCollider`
		)
		if usesSimpleCollider then
			expectBoolean(
				definition.colliderCanCollide,
				`MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.colliderCanCollide`
			)
			expectBoolean(
				definition.colliderCanTouch,
				`MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.colliderCanTouch`
			)
			expectBoolean(
				definition.colliderCanQuery,
				`MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.colliderCanQuery`
			)
			expectUnitRatio(
				definition.colliderSizeRatio,
				`MAP_GENERATION.DECOR.COLLISION_CLASSES.{classId}.colliderSizeRatio`
			)
		end
	end

	local budgets = expectTable(DECOR.BUDGETS, "MAP_GENERATION.DECOR.BUDGETS")
	if
		budgets.TARGET_MINIMUM_PARTS ~= 690
		or budgets.TARGET_MAXIMUM_PARTS ~= 900
		or budgets.HARD_MAXIMUM_PARTS ~= 1200
	then
		error("[MapGenerationValidator] Decor budgets must retain the 690-900 target and 1200 hard maximum", 2)
	end
	if familyBudgetTotal < budgets.TARGET_MINIMUM_PARTS or familyBudgetTotal > budgets.TARGET_MAXIMUM_PARTS then
		error("[MapGenerationValidator] Per-family decor budgets must land inside the configured target", 2)
	end
	expectPositive(
		budgets.TYPICAL_PLAYER_VISIBLE_TARGET_PARTS,
		"MAP_GENERATION.DECOR.BUDGETS.TYPICAL_PLAYER_VISIBLE_TARGET_PARTS"
	)
	expectUnitRatio(budgets.BUDGET_WARNING_RATIO, "MAP_GENERATION.DECOR.BUDGETS.BUDGET_WARNING_RATIO")

	local decorPlacement = expectTable(DECOR.PLACEMENT, "MAP_GENERATION.DECOR.PLACEMENT")
	for _, key in
		{
			"CLUSTER_ATTEMPTS",
			"STARTER_RESERVATION_MAX_ATTEMPTS",
			"FORMATION_LOCAL_FALLBACK_BOUNDARY_ATTEMPTS",
			"FORMATION_LOCAL_FALLBACK_INTERIOR_ATTEMPTS",
			"INSTANCE_ATTEMPTS",
			"BLUE_NOISE_CANDIDATES_PER_INSTANCE",
		}
	do
		expectPositiveInteger(decorPlacement[key], `MAP_GENERATION.DECOR.PLACEMENT.{key}`)
	end
	expectUnitRatio(
		decorPlacement.FORMATION_LOCAL_FALLBACK_INSET_RATIO,
		"MAP_GENERATION.DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO"
	)
	expectPositiveInteger(
		decorPlacement.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT,
		"MAP_GENERATION.DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT"
	)
	expectUnitRatio(
		decorPlacement.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO,
		"MAP_GENERATION.DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO"
	)
	for _, key in
		{
			"POI_CLEARANCE_STUDS",
			"DEPOSIT_CLEARANCE_STUDS",
			"ROUTE_CORE_CLEARANCE_STUDS",
			"CAMP_PATH_CLEARANCE_STUDS",
			"STATION_CLEARANCE_STUDS",
			"CLUSTER_ROUTE_GAP_STUDS",
			"DEFAULT_MAXIMUM_SLOPE_DEGREES",
			"MAXIMUM_NORMAL_TILT_DEGREES",
			"TINY_SHADOW_DISABLE_DISTANCE_STUDS",
			"TINY_PROP_MAX_AXIS_STUDS",
			"MINIMUM_COLLIDER_EXPOSED_HEIGHT_STUDS",
		}
	do
		expectPositive(decorPlacement[key], `MAP_GENERATION.DECOR.PLACEMENT.{key}`)
	end
	expectUnitRatio(
		decorPlacement.DEFAULT_NORMAL_ALIGNMENT_RATIO,
		"MAP_GENERATION.DECOR.PLACEMENT.DEFAULT_NORMAL_ALIGNMENT_RATIO",
		true
	)
	for level = 1, MAX_LEVEL do
		expectPositive(
			decorPlacement.LEVEL_DENSITY_MULTIPLIER[level],
			`MAP_GENERATION.DECOR.PLACEMENT.LEVEL_DENSITY_MULTIPLIER[{level}]`
		)
	end

	local rareAmbience = expectTable(DECOR.VFX.RARE_AMBIENCE, "MAP_GENERATION.DECOR.VFX.RARE_AMBIENCE")
	for _, key in
		{
			"MAX_DISTANCE_STUDS",
			"FADE_START_DISTANCE_STUDS",
			"PARTICLE_RATE_PER_SECOND",
			"PULSE_MINIMUM_INTERVAL_SECONDS",
			"PULSE_MAXIMUM_INTERVAL_SECONDS",
			"PULSE_DURATION_SECONDS",
			"CRIMSON_SHIMMER_RATE_PER_SECOND",
			"LIGHT_BRIGHTNESS",
			"LIGHT_RANGE_STUDS",
		}
	do
		expectPositive(rareAmbience[key], `MAP_GENERATION.DECOR.VFX.RARE_AMBIENCE.{key}`)
	end
	if rareAmbience.FADE_START_DISTANCE_STUDS >= rareAmbience.MAX_DISTANCE_STUDS then
		error("[MapGenerationValidator] Rare ambience fade must begin before its distance cap", 2)
	end
	for _, key in
		{ "MAX_ACTIVE_DEPOSITS_PER_CLIENT", "MAX_ACTIVE_LIGHTS_PER_CLIENT", "CRIMSON_FLOATING_FRAGMENT_COUNT" }
	do
		expectPositiveInteger(rareAmbience[key], `MAP_GENERATION.DECOR.VFX.RARE_AMBIENCE.{key}`)
	end
	if rareAmbience.PULSE_MAXIMUM_INTERVAL_SECONDS < rareAmbience.PULSE_MINIMUM_INTERVAL_SECONDS then
		error("[MapGenerationValidator] Rare ambience pulse interval is invalid", 2)
	end

	local diagnostics = expectTable(DECOR.VFX.DIAGNOSTIC, "MAP_GENERATION.DECOR.VFX.DIAGNOSTIC")
	for _, key in
		{ "MARKER_SIZE_STUDS", "SOCKET_MARKER_SIZE_STUDS", "LINE_THICKNESS_STUDS", "MAX_RENDER_DISTANCE_STUDS" }
	do
		expectPositive(diagnostics[key], `MAP_GENERATION.DECOR.VFX.DIAGNOSTIC.{key}`)
	end
	expectNonnegative(diagnostics.SURFACE_OFFSET_STUDS, "MAP_GENERATION.DECOR.VFX.DIAGNOSTIC.SURFACE_OFFSET_STUDS")
	for _, key in { "FORMATION_TRANSPARENCY", "PROTECTED_ZONE_TRANSPARENCY", "RESOURCE_MARKER_TRANSPARENCY" } do
		expectUnitRatio(diagnostics[key], `MAP_GENERATION.DECOR.VFX.DIAGNOSTIC.{key}`, true)
	end

	local reveal = expectTable(DECOR.VFX.REVEAL, "MAP_GENERATION.DECOR.VFX.REVEAL")
	expectNonemptyString(reveal.RUNTIME_FOLDER_NAME, "MAP_GENERATION.DECOR.VFX.REVEAL.RUNTIME_FOLDER_NAME")
	expectNonemptyString(reveal.RUNTIME_OWNED_ATTRIBUTE, "MAP_GENERATION.DECOR.VFX.REVEAL.RUNTIME_OWNED_ATTRIBUTE")
	if typeof(reveal.COLOR) ~= "Color3" then
		error("[MapGenerationValidator] Reveal VFX color must be a Color3", 2)
	end
	for _, key in
		{
			"UPDATE_SECONDS",
			"ENERGY_WAVE_DURATION_SECONDS",
			"ENERGY_WAVE_HEIGHT_STUDS",
			"ENERGY_WAVE_THICKNESS_STUDS",
			"ENERGY_WAVE_SAMPLE_SPACING_STUDS",
			"DUST_LIFETIME_SECONDS",
			"AUDIO_ROLL_OFF_MIN_DISTANCE_STUDS",
			"AUDIO_ROLL_OFF_MAX_DISTANCE_STUDS",
			"MAX_PRESENTATION_SECONDS",
		}
	do
		expectPositive(reveal[key], `MAP_GENERATION.DECOR.VFX.REVEAL.{key}`)
	end
	expectUnitRatio(
		reveal.ENERGY_WAVE_START_TRANSPARENCY,
		"MAP_GENERATION.DECOR.VFX.REVEAL.ENERGY_WAVE_START_TRANSPARENCY",
		true
	)
	expectPositiveInteger(reveal.ENERGY_WAVE_SEGMENT_COUNT, "MAP_GENERATION.DECOR.VFX.REVEAL.ENERGY_WAVE_SEGMENT_COUNT")
	if reveal.ENERGY_WAVE_SEGMENT_COUNT < 3 then
		error("[MapGenerationValidator] Reveal energy wave requires at least three segments", 2)
	end
	expectPositiveInteger(reveal.DUST_EMIT_COUNT, "MAP_GENERATION.DECOR.VFX.REVEAL.DUST_EMIT_COUNT")
	expectNonnegative(
		reveal.REVEAL_RADIUS_TOLERANCE_STUDS,
		"MAP_GENERATION.DECOR.VFX.REVEAL.REVEAL_RADIUS_TOLERANCE_STUDS"
	)
	if reveal.AUDIO_ROLL_OFF_MAX_DISTANCE_STUDS <= reveal.AUDIO_ROLL_OFF_MIN_DISTANCE_STUDS then
		error("[MapGenerationValidator] Reveal audio roll-off maximum must exceed its minimum", 2)
	end
	if
		reveal.MAX_PRESENTATION_SECONDS < reveal.ENERGY_WAVE_DURATION_SECONDS
		or reveal.MAX_PRESENTATION_SECONDS < reveal.DUST_LIFETIME_SECONDS
	then
		error("[MapGenerationValidator] Reveal presentation must last through the wave and dust", 2)
	end
	expectNonemptyString(reveal.AUDIO_HOOK, "MAP_GENERATION.DECOR.VFX.REVEAL.AUDIO_HOOK")

	local requiredAudioHooks = {
		"ROCK_MINING",
		"METAL_MINING",
		"CRYSTAL_MINING",
		"RICH_DEPOSIT_IMPACT",
		"DEPOSIT_BREAK",
		"ORE_DISCOVERY",
		"GENERATOR_REVEAL",
		"DISTANT_LUNAR_RUMBLE",
		"DRILL_SITE_MACHINERY_AMBIENCE",
		"CRIMSON_ANOMALY_AMBIENCE",
	}
	for _, hookKey in requiredAudioHooks do
		local hookName = expectNonemptyString(DECOR.AUDIO_HOOKS[hookKey], `MAP_GENERATION.DECOR.AUDIO_HOOKS.{hookKey}`)
		if string.find(string.lower(hookName), "rbxasset", 1, true) then
			error(`[MapGenerationValidator] Audio hook {hookKey} must be a name, not an asset ID`, 2)
		end
	end
	if reveal.AUDIO_HOOK ~= DECOR.AUDIO_HOOKS.GENERATOR_REVEAL then
		error("[MapGenerationValidator] Reveal VFX must reference the named generator reveal audio hook", 2)
	end

	local presentation = expectTable(GameConfig.MAP_REVEAL.PRESENTATION, "MAP_REVEAL.PRESENTATION")
	expectNonemptyString(presentation.RUNTIME_FOLDER_NAME, "MAP_REVEAL.PRESENTATION.RUNTIME_FOLDER_NAME")
	for _, key in
		{
			"UPDATE_SECONDS",
			"SURFACE_REFRESH_SECONDS",
			"SURFACE_QUERY_INTERVAL_SECONDS",
			"SHIMMER_PERIOD_SECONDS",
			"VIEW_DISTANCE_STUDS",
			"SAMPLE_SPACING_STUDS",
			"SURFACE_RAY_PADDING_STUDS",
			"MAX_SEGMENT_LENGTH_RATIO",
			"EDGE_WIDTH_STUDS",
			"EDGE_HEIGHT_STUDS",
			"REACTIVE_DISTANCE_STUDS",
			"REACTIVE_WIDTH_STUDS",
			"DUST_VIEW_DISTANCE_STUDS",
			"DUST_RATE",
			"DUST_LIFETIME_SECONDS",
			"DUST_SPEED_MIN",
			"DUST_SPEED_MAX",
			"DUST_SIZE_MIN",
			"DUST_SIZE_MAX",
			"DUST_HEIGHT_STUDS",
		}
	do
		expectPositive(presentation[key], `MAP_REVEAL.PRESENTATION.{key}`)
	end
	expectPositiveInteger(presentation.SAMPLE_COUNT, "MAP_REVEAL.PRESENTATION.SAMPLE_COUNT")
	if presentation.SAMPLE_COUNT < 3 or presentation.SAMPLE_COUNT > 128 then
		error("[MapGenerationValidator] Reveal presentation sample count must be between 3 and 128", 2)
	end
	expectPositiveInteger(presentation.DUST_EMITTER_COUNT, "MAP_REVEAL.PRESENTATION.DUST_EMITTER_COUNT")
	if presentation.DUST_EMITTER_COUNT > 16 then
		error("[MapGenerationValidator] Reveal presentation dust emitter count must not exceed 16", 2)
	end
	for _, key in
		{
			"EDGE_FAR_TRANSPARENCY",
			"EDGE_NEAR_TRANSPARENCY",
			"SHIMMER_TRANSPARENCY",
			"DUST_TRANSPARENCY",
			"ARC_FADE_FRACTION",
		}
	do
		expectUnitRatio(presentation[key], `MAP_REVEAL.PRESENTATION.{key}`, true)
	end
	if
		presentation.DUST_SPEED_MAX < presentation.DUST_SPEED_MIN
		or presentation.DUST_SIZE_MAX < presentation.DUST_SIZE_MIN
	then
		error("[MapGenerationValidator] Reveal presentation dust ranges are invalid", 2)
	end
end

local function validatePOICatalogConfig()
	expectPositiveInteger(POIS.MAX_TOTAL, "POIS.MAX_TOTAL")
	if type(POIS.ORDER) ~= "table" or #POIS.ORDER == 0 then
		error("[MapGenerationValidator] POIS.ORDER must not be empty", 2)
	end
	if type(POIS.DEFINITIONS) ~= "table" or type(POIS.CONTENT_PROFILES) ~= "table" then
		error("[MapGenerationValidator] POIS.DEFINITIONS and POIS.CONTENT_PROFILES must be tables", 2)
	end
	local tieTolerance = expectTable(POIS.RESCUE_SITE_TIE_TOLERANCE, "POIS.RESCUE_SITE_TIE_TOLERANCE")
	expectPositive(tieTolerance.DISTANCE_STUDS, "POIS.RESCUE_SITE_TIE_TOLERANCE.DISTANCE_STUDS")
	expectPositive(tieTolerance.ANGLE_RADIANS, "POIS.RESCUE_SITE_TIE_TOLERANCE.ANGLE_RADIANS")
	local seen: { [string]: boolean } = {}
	local requiredCount = 0
	local configuredAstronautCount = 0
	for index, rawPOIId in POIS.ORDER do
		local poiId = expectNonemptyString(rawPOIId, `POIS.ORDER[{index}]`)
		if seen[poiId] then
			error(`[MapGenerationValidator] Duplicate POI ID {poiId}`, 2)
		end
		seen[poiId] = true
		local definition = POIS.DEFINITIONS[poiId]
		if type(definition) ~= "table" then
			error(`[MapGenerationValidator] Missing POIS.DEFINITIONS.{poiId}`, 2)
		end
		if type(definition.enabled) ~= "boolean" then
			error(`[MapGenerationValidator] POIS.DEFINITIONS.{poiId}.enabled must be a boolean`, 2)
		end
		local assetPrefix = expectNonemptyString(definition.assetPrefix, `POIS.DEFINITIONS.{poiId}.assetPrefix`)
		if assetPrefix ~= `{poiId}_` then
			error(`[MapGenerationValidator] POIS.DEFINITIONS.{poiId}.assetPrefix must equal {poiId}_`, 2)
		end
		expectNonnegativeInteger(definition.minCount, `POIS.DEFINITIONS.{poiId}.minCount`)
		expectNonnegativeInteger(definition.maxCount, `POIS.DEFINITIONS.{poiId}.maxCount`)
		if definition.maxCount < definition.minCount then
			error(`[MapGenerationValidator] POI {poiId} maxCount cannot be below minCount`, 2)
		end
		if definition.enabled then
			if definition.maxCount == 0 then
				error(`[MapGenerationValidator] Enabled POI {poiId} must allow at least one placement`, 2)
			end
			requiredCount += definition.minCount
		elseif definition.minCount ~= 0 then
			error(`[MapGenerationValidator] Disabled POI {poiId} must use minCount = 0`, 2)
		end
		expectPositive(definition.selectionWeight, `POIS.DEFINITIONS.{poiId}.selectionWeight`)
		expectPositive(definition.minimumSpacingStuds, `POIS.DEFINITIONS.{poiId}.minimumSpacingStuds`)
		expectPositive(definition.maximumSlopeDegrees, `POIS.DEFINITIONS.{poiId}.maximumSlopeDegrees`)
		if definition.maximumSlopeDegrees > TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
			error(`[MapGenerationValidator] POI {poiId} slope limit exceeds the general Terrain limit`, 2)
		end
		expectPositiveInteger(definition.minimumRevealLevel, `POIS.DEFINITIONS.{poiId}.minimumRevealLevel`)
		expectPositiveInteger(definition.maximumRevealLevel, `POIS.DEFINITIONS.{poiId}.maximumRevealLevel`)
		if
			definition.minimumRevealLevel > definition.maximumRevealLevel
			or definition.maximumRevealLevel > #GameConfig.GENERATOR.LEVELS
		then
			error(`[MapGenerationValidator] POI {poiId} reveal range is invalid`, 2)
		end
		local hosts = definition.hostFormationIdsByOrdinal
		if definition.placementRule ~= nil and definition.placementRule ~= "CampRing" then
			error(
				`[MapGenerationValidator] POI {poiId} has unknown placementRule {tostring(definition.placementRule)}`,
				2
			)
		end
		if definition.placementRule == "CampRing" and definition.enabled then
			-- One unhosted site near camp (CrashedProbePlacement), in the reveal level it is tuned for.
			if
				type(hosts) ~= "table"
				or #hosts ~= 0
				or definition.minCount ~= 1
				or definition.maxCount ~= 1
				or definition.minimumRevealLevel ~= CRASHED_PROBE.PLACEMENT.REVEAL_LEVEL
				or definition.maximumRevealLevel ~= CRASHED_PROBE.PLACEMENT.REVEAL_LEVEL
				or definition.rescueSiteCount ~= 0
				or poiId ~= CRASHED_PROBE.POI_ID
			then
				error(
					`[MapGenerationValidator] Camp-ring POI {poiId} must be the Crashed Probe: one unhosted site at reveal level {CRASHED_PROBE.PLACEMENT.REVEAL_LEVEL} with no rescue`,
					2
				)
			end
			local minimumDistance, maximumDistance = CrashedProbePlacement.GetDistanceBand(1)
			if maximumDistance < minimumDistance then
				error("[MapGenerationValidator] CRASHED_PROBE.PLACEMENT leaves no ring to place the Probe in", 2)
			end
		elseif
			type(hosts) ~= "table"
			or #hosts ~= definition.minCount
			or definition.maxCount ~= definition.minCount
		then
			error(`[MapGenerationValidator] POI {poiId} must define one host per required placement`, 2)
		end
		for ordinal, rawHostId in hosts do
			local hostId =
				expectNonemptyString(rawHostId, `POIS.DEFINITIONS.{poiId}.hostFormationIdsByOrdinal[{ordinal}]`)
			local hostPlan: any = nil
			for _, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
				if plan.id == hostId then
					hostPlan = plan
					break
				end
			end
			if hostPlan == nil then
				error(`[MapGenerationValidator] POI {poiId} references unknown host formation {hostId}`, 2)
			end
			if
				hostPlan.revealLevel < definition.minimumRevealLevel
				or hostPlan.revealLevel > definition.maximumRevealLevel
			then
				error(`[MapGenerationValidator] POI {poiId} host formation is outside its reveal range`, 2)
			end
			-- A formation may host several types: the builder reserves them in POIS.ORDER, each clear
			-- of the ones before (WorldManifestBuilderV3, POI_IDS_BY_HOST_FORMATION).
		end
		local profileId = expectNonemptyString(definition.contentProfileId, `POIS.DEFINITIONS.{poiId}.contentProfileId`)
		if type(POIS.CONTENT_PROFILES[profileId]) ~= "table" then
			error(`[MapGenerationValidator] POI {poiId} references missing content profile {profileId}`, 2)
		end
		expectNonnegativeInteger(definition.rescueSiteCount, `POIS.DEFINITIONS.{poiId}.rescueSiteCount`)
		if definition.rescueSiteCount > definition.minCount then
			error(`[MapGenerationValidator] POI {poiId} has more rescue sites than placements`, 2)
		end
		if
			definition.rescueSiteCount > 0
			and definition.rescueSiteSelection ~= "NearestToBase"
			and definition.rescueSiteSelection ~= "SpreadAroundBase"
		then
			error(
				`[MapGenerationValidator] POI {poiId} needs a rescueSiteSelection of NearestToBase or SpreadAroundBase`,
				2
			)
		end
		local astronauts =
			expectTable(POIS.CONTENT_PROFILES[profileId].astronauts, `POIS.CONTENT_PROFILES.{profileId}.astronauts`)
		local astronautSiteCount = if definition.rescueSiteCount > 0
			then definition.rescueSiteCount
			else definition.minCount
		configuredAstronautCount += astronautSiteCount * #astronauts
		if definition.rescueSiteCount > 0 and definition.rescueSiteCount < definition.minCount then
			local emptyId = expectNonemptyString(
				definition.emptyRescueContentProfileId,
				`POIS.DEFINITIONS.{poiId}.emptyRescueContentProfileId`
			)
			local emptyProfile = POIS.CONTENT_PROFILES[emptyId]
			if
				type(emptyProfile) ~= "table"
				or type(emptyProfile.astronauts) ~= "table"
				or #emptyProfile.astronauts ~= 0
			then
				error(`[MapGenerationValidator] POI {poiId} has no valid empty rescue profile`, 2)
			end
		end
	end
	for poiId in POIS.DEFINITIONS do
		if type(poiId) ~= "string" or not seen[poiId] then
			error(`[MapGenerationValidator] POIS.DEFINITIONS.{tostring(poiId)} is missing from POIS.ORDER`, 2)
		end
	end
	if requiredCount > POIS.MAX_TOTAL then
		error(`[MapGenerationValidator] Required POI count {requiredCount} exceeds POIS.MAX_TOTAL`, 2)
	end
	if configuredAstronautCount ~= MAP.CONTENT.ASTRONAUT_COUNT then
		error(
			`[MapGenerationValidator] POI rescue sites hold {configuredAstronautCount} astronauts; expected MAP_GENERATION.CONTENT.ASTRONAUT_COUNT ({MAP.CONTENT.ASTRONAUT_COUNT})`,
			2
		)
	end
end

local function validateOreRegionConfig()
	local seenIds: { [string]: boolean } = {}
	for index, rawDefinition in MAP.ORE_REGIONS do
		if type(rawDefinition) ~= "table" then
			error(`[MapGenerationValidator] MAP_GENERATION.ORE_REGIONS[{index}] must be a table`, 2)
		end
		local definition: any = rawDefinition
		local path = `MAP_GENERATION.ORE_REGIONS[{index}]`
		local id = expectNonemptyString(definition.id, `{path}.id`)
		if seenIds[id] then
			error(`[MapGenerationValidator] Duplicate ore-region ID {id}`, 2)
		end
		seenIds[id] = true
		local regionType = expectNonemptyString(definition.regionType, `{path}.regionType`)
		local regionTypeDefinition = (GameConfig.MINING.REGION_TYPES :: any)[regionType]
		if type(regionTypeDefinition) ~= "table" then
			error(`[MapGenerationValidator] {path}.regionType references unknown type {regionType}`, 2)
		end
		expectPositiveInteger(definition.requiredLevel, `{path}.requiredLevel`)
		if
			definition.requiredLevel > #GameConfig.GENERATOR.LEVELS
			or definition.requiredLevel ~= regionTypeDefinition.requiredLevel
		then
			error(`[MapGenerationValidator] {path}.requiredLevel does not match mining config`, 2)
		end
		if typeof(definition.size) ~= "Vector3" then
			error(`[MapGenerationValidator] {path}.size must be a Vector3`, 2)
		end
		expectPositive(definition.size.X, `{path}.size.X`)
		expectPositive(definition.size.Y, `{path}.size.Y`)
		expectPositive(definition.size.Z, `{path}.size.Z`)
		local preferredPOIId = definition.preferredPOIId
		local preferredSocketName = definition.preferredSocketName
		if preferredPOIId ~= nil or preferredSocketName ~= nil then
			local poiId = expectNonemptyString(preferredPOIId, `{path}.preferredPOIId`)
			expectNonemptyString(preferredSocketName, `{path}.preferredSocketName`)
			if POIS.DEFINITIONS[poiId] == nil then
				error(`[MapGenerationValidator] {path}.preferredPOIId references unknown POI {poiId}`, 2)
			end
		end
	end
end

local function validateCentralCampConfig()
	if type(CAMP) ~= "table" then
		error("[MapGenerationValidator] MAP_GENERATION.CENTRAL_CAMP must be a table", 2)
	end
	if not isFinite(CAMP.AUTHORED_GROUND_Y) then
		error("[MapGenerationValidator] MAP_GENERATION.CENTRAL_CAMP.AUTHORED_GROUND_Y must be finite", 2)
	end
	if type(CAMP.ROOTS) ~= "table" or #CAMP.ROOTS == 0 then
		error("[MapGenerationValidator] MAP_GENERATION.CENTRAL_CAMP.ROOTS must not be empty", 2)
	end
	local allowedParents = { GameMap = true, Workspace = true }
	local allowedClasses = { BasePart = true, Folder = true, Model = true }
	local seenPaths: { [string]: boolean } = {}
	local requiredCount = 0
	for index, rawDefinition in CAMP.ROOTS do
		if type(rawDefinition) ~= "table" then
			error(`[MapGenerationValidator] MAP_GENERATION.CENTRAL_CAMP.ROOTS[{index}] must be a table`, 2)
		end
		local definition: any = rawDefinition
		local path = `MAP_GENERATION.CENTRAL_CAMP.ROOTS[{index}]`
		local parent = expectNonemptyString(definition.parent, `{path}.parent`)
		local name = expectNonemptyString(definition.name, `{path}.name`)
		local expectedClass = expectNonemptyString(definition.expectedClass, `{path}.expectedClass`)
		if not allowedParents[parent] then
			error(`[MapGenerationValidator] {path}.parent must be GameMap or Workspace`, 2)
		end
		if not allowedClasses[expectedClass] then
			error(`[MapGenerationValidator] {path}.expectedClass is unsupported`, 2)
		end
		if type(definition.required) ~= "boolean" then
			error(`[MapGenerationValidator] {path}.required must be a boolean`, 2)
		end
		local alignToCampCenter = definition.alignToCampCenter
		if alignToCampCenter ~= nil and type(alignToCampCenter) ~= "boolean" then
			error(`[MapGenerationValidator] {path}.alignToCampCenter must be a boolean when provided`, 2)
		end
		if alignToCampCenter == true then
			expectNonemptyString(definition.placementRootName, `{path}.placementRootName`)
		elseif definition.placementRootName ~= nil then
			error(`[MapGenerationValidator] {path}.placementRootName requires alignToCampCenter = true`, 2)
		end
		local rootPath = `{parent}.{name}`
		if seenPaths[rootPath] then
			error(`[MapGenerationValidator] Duplicate central-camp root {rootPath}`, 2)
		end
		seenPaths[rootPath] = true
		if definition.required then
			requiredCount += 1
		end
	end
	if requiredCount == 0 then
		error("[MapGenerationValidator] CENTRAL_CAMP.ROOTS must contain a required root", 2)
	end
end

function MapGenerationValidator.ValidateConfig()
	expectPositiveInteger(MAP.GENERATION_VERSION, "MAP_GENERATION.GENERATION_VERSION")
	if MAP.GENERATION_VERSION < 11 then
		error("[MapGenerationValidator] Expedition POIs and buried supplies require generation version 11 or later", 2)
	end
	expectPositiveInteger(MAP.ASSET_SET_VERSION, "MAP_GENERATION.ASSET_SET_VERSION")
	for _, key in
		{
			"ROOT_FOLDER_NAME",
			"POI_FOLDER_NAME",
			"DECOR_FOLDER_NAME",
			"PLACEMENT_ROOT_NAME",
			"FOOTPRINT_NAME",
			"VISUALS_FOLDER_NAME",
			"COLLISION_FOLDER_NAME",
			"SOCKETS_FOLDER_NAME",
		}
	do
		expectNonemptyString(MAP.ASSETS[key], `MAP_GENERATION.ASSETS.{key}`)
	end
	expectPositiveInteger(MAP.ASSETS.PREFAB_SCHEMA_VERSION, "MAP_GENERATION.ASSETS.PREFAB_SCHEMA_VERSION")
	expectPositive(MAP.ASSETS.POSITION_TOLERANCE_STUDS, "MAP_GENERATION.ASSETS.POSITION_TOLERANCE_STUDS")
	if MAP.ASSETS.POSITION_TOLERANCE_STUDS >= 0.1 then
		error("[MapGenerationValidator] Asset position tolerance must remain below 0.1 studs", 2)
	end
	expectPositive(MAP.ASSETS.ORIENTATION_DOT_TOLERANCE, "MAP_GENERATION.ASSETS.ORIENTATION_DOT_TOLERANCE")
	local claimedSocketFolders: { [string]: boolean } = {}
	for _, key in { "SOCKET_FOLDER_NAMES", "OPTIONAL_SOCKET_FOLDER_NAMES" } do
		local folderNames = expectStringArray(MAP.ASSETS[key], `MAP_GENERATION.ASSETS.{key}`)
		for _, folderName in folderNames do
			if claimedSocketFolders[folderName] then
				error(`[MapGenerationValidator] Duplicate POI socket folder {folderName}`, 2)
			end
			claimedSocketFolders[folderName] = true
		end
	end
	if MAP.ASSETS.ORIENTATION_DOT_TOLERANCE >= 1 then
		error("[MapGenerationValidator] Asset orientation tolerance must be below 1", 2)
	end
	if TERRAIN.VOXEL_RESOLUTION_STUDS ~= 4 then
		error("[MapGenerationValidator] Roblox Terrain WriteVoxels requires a 4-stud resolution", 2)
	end
	expectNonnegative(TERRAIN.VOXEL_SURFACE_OFFSET_STUDS, "MAP_GENERATION.TERRAIN.VOXEL_SURFACE_OFFSET_STUDS")
	if TERRAIN.VOXEL_SURFACE_OFFSET_STUDS >= TERRAIN.VOXEL_RESOLUTION_STUDS then
		error("[MapGenerationValidator] Terrain voxel surface offset must stay below one voxel", 2)
	end
	expectPositiveInteger(TERRAIN.CHUNK_SIZE_STUDS, "MAP_GENERATION.TERRAIN.CHUNK_SIZE_STUDS")
	expectPositiveInteger(TERRAIN.CHUNKS_PER_YIELD, "MAP_GENERATION.TERRAIN.CHUNKS_PER_YIELD")
	for _, key in
		{
			"REGIONAL_AMPLITUDE_STUDS",
			"INNER_REGIONAL_AMPLITUDE_STUDS",
			"INNER_BROAD_AMPLITUDE_STUDS",
			"RELIEF_BLEND_START_RADIUS_STUDS",
			"RELIEF_BLEND_END_RADIUS_STUDS",
			"REGIONAL_WAVELENGTH_STUDS",
			"BROAD_AMPLITUDE_STUDS",
			"BROAD_WAVELENGTH_STUDS",
			"MACRO_AMPLITUDE_STUDS",
			"MACRO_WAVELENGTH_STUDS",
			"DETAIL_AMPLITUDE_STUDS",
			"DETAIL_WAVELENGTH_STUDS",
			"POI_PAD_BLEND_STUDS",
			"MATERIAL_BLEND_WIDTH_STUDS",
			"MATERIAL_BLEND_NOISE_WAVELENGTH_STUDS",
			"TARGET_MAX_CHUNK_SECONDS",
			"TARGET_MAX_TOTAL_STUDIO_SECONDS",
		}
	do
		expectPositive(TERRAIN[key], `MAP_GENERATION.TERRAIN.{key}`)
	end
	for _, key in { "BOTTOM_Y", "TOP_Y", "BASE_SURFACE_Y", "MIN_SURFACE_Y", "MAX_SURFACE_Y" } do
		local value = TERRAIN[key]
		if type(value) ~= "number" or not isFinite(value) then
			error(`[MapGenerationValidator] MAP_GENERATION.TERRAIN.{key} must be finite`, 2)
		end
	end
	if TERRAIN.RELIEF_BLEND_END_RADIUS_STUDS <= TERRAIN.RELIEF_BLEND_START_RADIUS_STUDS then
		error("[MapGenerationValidator] Regional relief blend must have positive width", 2)
	end
	if TERRAIN.CHUNK_SIZE_STUDS % TERRAIN.VOXEL_RESOLUTION_STUDS ~= 0 then
		error("[MapGenerationValidator] Terrain chunk size must be divisible by voxel resolution", 2)
	end
	if TERRAIN.BOTTOM_Y >= TERRAIN.MIN_SURFACE_Y or TERRAIN.TOP_Y <= TERRAIN.MAX_SURFACE_Y then
		error("[MapGenerationValidator] Terrain vertical bounds do not contain the configured surface range", 2)
	end
	if TERRAIN.MIN_SURFACE_Y > TERRAIN.BASE_SURFACE_Y or TERRAIN.BASE_SURFACE_Y > TERRAIN.MAX_SURFACE_Y then
		error("[MapGenerationValidator] Terrain surface heights are ordered incorrectly", 2)
	end
	if
		TERRAIN.REGIONAL_WAVELENGTH_STUDS <= TERRAIN.BROAD_WAVELENGTH_STUDS
		or TERRAIN.BROAD_WAVELENGTH_STUDS <= TERRAIN.DETAIL_WAVELENGTH_STUDS
	then
		error("[MapGenerationValidator] V3 Terrain wavelengths must descend from regional to broad to detail", 2)
	end
	if #TERRAIN.MATERIAL_PALETTE ~= 4 then
		error("[MapGenerationValidator] Terrain material palette must define Slate, Rock, Basalt, and CrackedLava", 2)
	end
	local expectedTerrainPalette = {
		[Enum.Material.Slate] = "LunarV3_Bedrock",
		[Enum.Material.Rock] = "LunarV3_Regolith",
		[Enum.Material.Basalt] = "LunarV3_Basalt",
		[Enum.Material.CrackedLava] = "LunarV3_Altered",
	}
	local paletteMaterials: { [Enum.Material]: boolean } = {}
	for index, entry in TERRAIN.MATERIAL_PALETTE do
		if typeof(entry.material) ~= "EnumItem" or typeof(entry.color) ~= "Color3" then
			error(`[MapGenerationValidator] TERRAIN.MATERIAL_PALETTE[{index}] is invalid`, 2)
		elseif expectedTerrainPalette[entry.material] ~= entry.variantName or entry.color ~= Color3.new(1, 1, 1) then
			error(`[MapGenerationValidator] TERRAIN.MATERIAL_PALETTE[{index}] does not match the lunar palette`, 2)
		end
		paletteMaterials[entry.material] = true
	end
	for _, material in { Enum.Material.Slate, Enum.Material.Rock, Enum.Material.Basalt, Enum.Material.CrackedLava } do
		if not paletteMaterials[material] then
			error(`[MapGenerationValidator] Terrain material palette is missing {material.Name}`, 2)
		end
	end
	local boundaryTerrain = MAP.SHIELD_BOUNDARY_TERRAIN
	if type(boundaryTerrain.ENABLED) ~= "boolean" then
		error("[MapGenerationValidator] SHIELD_BOUNDARY_TERRAIN.ENABLED must be boolean", 2)
	elseif typeof(boundaryTerrain.MATERIAL) ~= "EnumItem" then
		error("[MapGenerationValidator] SHIELD_BOUNDARY_TERRAIN.MATERIAL must be an Enum.Material", 2)
	end
	for _, key in { "ANGULAR_NOISE_FREQUENCY", "PROFILE_NOISE_FREQUENCY" } do
		expectPositive(boundaryTerrain[key], `MAP_GENERATION.SHIELD_BOUNDARY_TERRAIN.{key}`)
	end
	if
		type(boundaryTerrain.MINIMUM_ARC_HEIGHT_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.MINIMUM_ARC_HEIGHT_RATIO)
		or boundaryTerrain.MINIMUM_ARC_HEIGHT_RATIO <= 0
		or boundaryTerrain.MINIMUM_ARC_HEIGHT_RATIO > 1
		or type(boundaryTerrain.ARC_BREAK_MINIMUM_HEIGHT_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.ARC_BREAK_MINIMUM_HEIGHT_RATIO)
		or boundaryTerrain.ARC_BREAK_MINIMUM_HEIGHT_RATIO < 0
		or boundaryTerrain.ARC_BREAK_MINIMUM_HEIGHT_RATIO >= boundaryTerrain.MINIMUM_ARC_HEIGHT_RATIO
		or type(boundaryTerrain.ARC_BREAK_CENTER_JITTER_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.ARC_BREAK_CENTER_JITTER_RATIO)
		or boundaryTerrain.ARC_BREAK_CENTER_JITTER_RATIO < 0
		or boundaryTerrain.ARC_BREAK_CENTER_JITTER_RATIO > 1
		or type(boundaryTerrain.MATERIAL_WEIGHT_THRESHOLD) ~= "number"
		or not isFinite(boundaryTerrain.MATERIAL_WEIGHT_THRESHOLD)
		or boundaryTerrain.MATERIAL_WEIGHT_THRESHOLD <= 0
		or boundaryTerrain.MATERIAL_WEIGHT_THRESHOLD > 1
		or type(boundaryTerrain.PASS_MINIMUM_HEIGHT_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.PASS_MINIMUM_HEIGHT_RATIO)
		or boundaryTerrain.PASS_MINIMUM_HEIGHT_RATIO < 0
		or boundaryTerrain.PASS_MINIMUM_HEIGHT_RATIO >= 1
		or type(boundaryTerrain.PASS_CORE_WIDTH_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.PASS_CORE_WIDTH_RATIO)
		or boundaryTerrain.PASS_CORE_WIDTH_RATIO < 0
		or boundaryTerrain.PASS_CORE_WIDTH_RATIO >= 1
		or type(boundaryTerrain.PASS_ANGLE_JITTER_RATIO) ~= "number"
		or not isFinite(boundaryTerrain.PASS_ANGLE_JITTER_RATIO)
		or boundaryTerrain.PASS_ANGLE_JITTER_RATIO < 0
		or boundaryTerrain.PASS_ANGLE_JITTER_RATIO > 0.45
	then
		error("[MapGenerationValidator] Shield-boundary ratios or pass jitter are invalid", 2)
	end
	for _, key in
		{
			"CREST_INSET_STUDS",
			"WIDTH_STUDS",
			"HEIGHT_STUDS",
			"RADIUS_VARIATION_STUDS",
			"ARC_BREAK_COUNT",
			"ARC_BREAK_CORE_WIDTH_STUDS",
			"ARC_BREAK_FEATHER_WIDTH_STUDS",
			"ARC_BREAK_PASS_CLEARANCE_STUDS",
			"PASS_COUNT",
			"PASS_WIDTH_STUDS",
		}
	do
		local values = boundaryTerrain[key]
		if type(values) ~= "table" or #values ~= #GameConfig.GENERATOR.LEVELS then
			error(`[MapGenerationValidator] SHIELD_BOUNDARY_TERRAIN.{key} must cover every reveal level`, 2)
		end
		for level, value in values do
			expectPositive(value, `MAP_GENERATION.SHIELD_BOUNDARY_TERRAIN.{key}[{level}]`)
			if key == "PASS_COUNT" and (value % 1 ~= 0 or value < 3 or value > 5) then
				error(`[MapGenerationValidator] SHIELD_BOUNDARY_TERRAIN.PASS_COUNT[{level}] must be 3 through 5`, 2)
			elseif key == "ARC_BREAK_COUNT" and value % 1 ~= 0 then
				error(`[MapGenerationValidator] SHIELD_BOUNDARY_TERRAIN.ARC_BREAK_COUNT[{level}] must be an integer`, 2)
			end
		end
	end
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		local revealRadius = WorldGeometry.GetRevealRadius(level)
		local crestRadius = revealRadius - boundaryTerrain.CREST_INSET_STUDS[level]
		local passCount = boundaryTerrain.PASS_COUNT[level]
		local breakCount = boundaryTerrain.ARC_BREAK_COUNT[level]
		if breakCount > passCount then
			error(`[MapGenerationValidator] Shield-boundary arc-break count exceeds pass count at level {level}`, 2)
		end
		local sectorArcLength = (math.pi * 2 * crestRadius) / passCount
		local minimumJitteredPassGap = sectorArcLength * (1 - boundaryTerrain.PASS_ANGLE_JITTER_RATIO * 2)
		local averageUsableGap = sectorArcLength
			- boundaryTerrain.PASS_WIDTH_STUDS[level]
			- boundaryTerrain.ARC_BREAK_PASS_CLEARANCE_STUDS[level] * 2
		local maximumGapDeviation = sectorArcLength * boundaryTerrain.PASS_ANGLE_JITTER_RATIO * 2
		local guaranteedGapOffset =
			-math.min(maximumGapDeviation, ((breakCount - 1) * maximumGapDeviation) / (passCount - breakCount + 1))
		local guaranteedBreakGap = averageUsableGap + guaranteedGapOffset
		local breakSupportWidth = boundaryTerrain.ARC_BREAK_CORE_WIDTH_STUDS[level]
			+ boundaryTerrain.ARC_BREAK_FEATHER_WIDTH_STUDS[level] * 2
		if
			boundaryTerrain.CREST_INSET_STUDS[level]
				+ boundaryTerrain.RADIUS_VARIATION_STUDS[level]
				+ boundaryTerrain.WIDTH_STUDS[level] * 0.5
			>= revealRadius
		then
			error(`[MapGenerationValidator] Shield-boundary Terrain reaches the world center at level {level}`, 2)
		elseif boundaryTerrain.PASS_WIDTH_STUDS[level] >= minimumJitteredPassGap then
			error(`[MapGenerationValidator] Shield-boundary passes can overlap after jitter at level {level}`, 2)
		elseif breakSupportWidth > guaranteedBreakGap + EPSILON then
			error(
				`[MapGenerationValidator] Shield-boundary arc breaks cannot fit safely between passes at level {level}`,
				2
			)
		end
	end
	validateCentralCampConfig()
	expectPositive(TERRAIN.BACKING_MARGIN_STUDS, "MAP_GENERATION.TERRAIN.BACKING_MARGIN_STUDS")
	expectPositive(TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS, "MAP_GENERATION.TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS")
	expectPositive(TERRAIN.CENTRAL_BLEND_WIDTH_STUDS, "MAP_GENERATION.TERRAIN.CENTRAL_BLEND_WIDTH_STUDS")
	expectPositive(TERRAIN.MAX_GENERAL_SLOPE_DEGREES, "MAP_GENERATION.TERRAIN.MAX_GENERAL_SLOPE_DEGREES")
	expectPositive(TERRAIN.MAX_FEATURE_SLOPE_DEGREES, "MAP_GENERATION.TERRAIN.MAX_FEATURE_SLOPE_DEGREES")
	expectPositive(TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES, "MAP_GENERATION.TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES")
	expectPositive(
		TERRAIN.TARGET_RAID_CORRIDOR_SLOPE_DEGREES,
		"MAP_GENERATION.TERRAIN.TARGET_RAID_CORRIDOR_SLOPE_DEGREES"
	)
	if TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES >= TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
		error("[MapGenerationValidator] Raid corridor slope must be below the general slope limit", 2)
	end
	if TERRAIN.TARGET_RAID_CORRIDOR_SLOPE_DEGREES >= TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES then
		error("[MapGenerationValidator] Raid corridor target slope must stay below its maximum", 2)
	end
	if TERRAIN.MAX_FEATURE_SLOPE_DEGREES >= TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
		error("[MapGenerationValidator] Feature slope must be below the general slope limit", 2)
	end
	if
		type(TERRAIN.CRATER_RIM_BLEND_RATIO) ~= "number"
		or not isFinite(TERRAIN.CRATER_RIM_BLEND_RATIO)
		or TERRAIN.CRATER_RIM_BLEND_RATIO <= 0
		or TERRAIN.CRATER_RIM_BLEND_RATIO > 1
	then
		error("[MapGenerationValidator] Crater rim blend ratio must be in (0, 1]", 2)
	end
	if
		type(TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO) ~= "number"
		or not isFinite(TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO)
		or TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO <= 0
		or TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO > 1
	then
		error("[MapGenerationValidator] Default formation rim blend ratio must be in (0, 1]", 2)
	end
	if
		type(TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO) ~= "number"
		or not isFinite(TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO)
		or TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO < 1
	then
		error("[MapGenerationValidator] Fracture influence width ratio must be at least one", 2)
	end
	expectPositiveInteger(
		MAP.FEATURES.PLACEMENT_ATTEMPTS_PER_FEATURE,
		"MAP_GENERATION.FEATURES.PLACEMENT_ATTEMPTS_PER_FEATURE"
	)
	validateFeatureConfig()
	expectPositiveInteger(PLACEMENT.POI_CANDIDATE_POOL_SIZE, "MAP_GENERATION.PLACEMENT.POI_CANDIDATE_POOL_SIZE")
	expectPositiveInteger(PLACEMENT.POI_FULL_SAFETY_CHECK_CAP, "MAP_GENERATION.PLACEMENT.POI_FULL_SAFETY_CHECK_CAP")
	expectPositiveInteger(
		PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS,
		"MAP_GENERATION.PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS"
	)
	expectPositiveInteger(
		PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS,
		"MAP_GENERATION.PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS"
	)
	expectPositive(
		PLACEMENT.POI_FALLBACK_INTERSECTION_MARGIN_RATIO,
		"MAP_GENERATION.PLACEMENT.POI_FALLBACK_INTERSECTION_MARGIN_RATIO"
	)
	expectPositive(PLACEMENT.POI_FALLBACK_MAX_YAW_DEGREES, "MAP_GENERATION.PLACEMENT.POI_FALLBACK_MAX_YAW_DEGREES")
	if
		PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS < 3
		or PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS % 2 == 0
		or PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS < 3
		or PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS % 2 == 0
	then
		error("[MapGenerationValidator] POI fallback boundary requires odd centered angle and yaw grids", 2)
	end
	if PLACEMENT.POI_FALLBACK_INTERSECTION_MARGIN_RATIO >= 0.5 then
		error("[MapGenerationValidator] POI fallback intersection margin must stay below one half", 2)
	end
	if
		PLACEMENT.POI_FALLBACK_BOUNDARY_ANGLE_STEPS * PLACEMENT.POI_FALLBACK_BOUNDARY_YAW_STEPS + 1
		>= PLACEMENT.POI_CANDIDATE_POOL_SIZE
	then
		error("[MapGenerationValidator] POI fallback strata must leave candidates for interior host search", 2)
	end
	if PLACEMENT.POI_FULL_SAFETY_CHECK_CAP > PLACEMENT.POI_CANDIDATE_POOL_SIZE then
		error("[MapGenerationValidator] POI full-safety cap exceeds its candidate pool", 2)
	end
	expectPositiveInteger(
		PLACEMENT.ORE_REGION_PLACEMENT_ATTEMPTS,
		"MAP_GENERATION.PLACEMENT.ORE_REGION_PLACEMENT_ATTEMPTS"
	)
	expectPositive(PLACEMENT.ORE_REGION_CLEARANCE_STUDS, "MAP_GENERATION.PLACEMENT.ORE_REGION_CLEARANCE_STUDS")
	expectPositive(
		PLACEMENT.ORE_FALLBACK_BASIN_PADDING_STUDS,
		"MAP_GENERATION.PLACEMENT.ORE_FALLBACK_BASIN_PADDING_STUDS"
	)
	expectPositive(PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS, "MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS")
	expectPositive(
		PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_CORE_BUFFER_STUDS"
	)
	expectPositive(PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS, "MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS")
	expectPositive(PLACEMENT.RAID_CORRIDOR_END_BLEND_STUDS, "MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_END_BLEND_STUDS")
	expectPositive(PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS, "MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS")
	expectPositive(
		PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS"
	)
	expectPositive(
		PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS"
	)
	if PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS < PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS then
		error("[MapGenerationValidator] Raid-corridor Terrain blend cannot be narrower than its shoulder", 2)
	end
	if PLACEMENT.RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS < PLACEMENT.RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS then
		error("[MapGenerationValidator] Raid-corridor formation blend cannot be narrower than its Terrain blend", 2)
	end
	expectPositiveInteger(
		PLACEMENT.RAID_ROUTE_CONTROL_POINT_COUNT,
		"MAP_GENERATION.PLACEMENT.RAID_ROUTE_CONTROL_POINT_COUNT"
	)
	if PLACEMENT.RAID_ROUTE_CONTROL_POINT_COUNT < 3 then
		error("[MapGenerationValidator] Curved raid routes require at least three control points", 2)
	end
	expectPositive(
		PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS"
	)
	expectPositive(
		PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS"
	)
	if PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS >= 1 then
		error("[MapGenerationValidator] Raid-route position tolerance must remain below one stud", 2)
	end
	expectPositive(
		PLACEMENT.RAID_ROUTE_SAMPLE_SPACING_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_ROUTE_SAMPLE_SPACING_STUDS"
	)
	if PLACEMENT.RAID_ROUTE_SAMPLE_SPACING_STUDS >= PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS then
		error("[MapGenerationValidator] Raid-route sampling must include interior samples", 2)
	end
	expectPositive(PLACEMENT.POI_EDGE_MARGIN_STUDS, "MAP_GENERATION.PLACEMENT.POI_EDGE_MARGIN_STUDS")
	expectPositive(PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS, "MAP_GENERATION.PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS")
	expectPositive(PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS, "MAP_GENERATION.PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS")
	expectPositive(
		PLACEMENT.RAID_MARKER_HEIGHT_ABOVE_GROUND_STUDS,
		"MAP_GENERATION.PLACEMENT.RAID_MARKER_HEIGHT_ABOVE_GROUND_STUDS"
	)
	expectPositive(
		PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS,
		"MAP_GENERATION.PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS"
	)
	if
		type(PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO) ~= "number"
		or not isFinite(PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
		or PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO < 0
		or PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO >= 1
	then
		error("[MapGenerationValidator] Required-content oxygen reserve ratio must be in [0, 1)", 2)
	end
	expectNonnegative(
		GameConfig.RAIDS.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS,
		"RAIDS.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS"
	)
	expectNonnegative(GameConfig.RAIDS.SPAWN_OFFSET_MIN_RADIUS_STUDS, "RAIDS.SPAWN_OFFSET_MIN_RADIUS_STUDS")
	expectPositive(GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS, "RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS")
	if GameConfig.RAIDS.SPAWN_OFFSET_MIN_RADIUS_STUDS > GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS then
		error("[MapGenerationValidator] Raid spawn offset minimum exceeds its maximum", 2)
	end
	expectNonnegative(GameConfig.RAIDS.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS, "RAIDS.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS")
	local maximumRaidSpawnDistance = WorldGeometry.GetRaidFurthestSpawnDistance(#GameConfig.GENERATOR.LEVELS)
	if PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS < maximumRaidSpawnDistance then
		error(
			`[MapGenerationValidator] Raid corridor length must reach the furthest level-five spawn ({maximumRaidSpawnDistance} studs)`,
			2
		)
	end
	if PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5 < GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS then
		error("[MapGenerationValidator] Raid corridor width cannot contain the configured spawn-offset disc", 2)
	end
	expectPositive(GameConfig.OXYGEN.MAX, "OXYGEN.MAX")
	expectPositive(GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX, "OXYGEN.PLANNED_CRAFTED_TANK_MAX")
	if GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX < GameConfig.OXYGEN.MAX then
		error("[MapGenerationValidator] Planned crafted-tank capacity cannot be below the live base capacity", 2)
	end
	expectPositive(GameConfig.OXYGEN.DRAIN_PER_SECOND, "OXYGEN.DRAIN_PER_SECOND")
	expectPositive(GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER, "OXYGEN.SPRINT_DRAIN_MULTIPLIER")
	expectPositive(GameConfig.OXYGEN.PLANNING_SPRINT_DRAIN_MULTIPLIER, "OXYGEN.PLANNING_SPRINT_DRAIN_MULTIPLIER")
	expectPositive(GameConfig.SPRINT.SPRINT_SPEED, "SPRINT.SPRINT_SPEED")
	validateResourceCatalogConfig()
	validateDecorCatalogConfig()
	validateFormationCatalogConfig()
	validateRegionCatalogConfig()
	validateGuaranteedResourceHabitats()
	validateProgressiveConfig()
	validatePOICatalogConfig()
	-- V2 ore regions remain validated because legacy runtime publishers
	-- still consume their compatibility projection.
	validateOreRegionConfig()
	expectPositiveInteger(MAP.CONTENT.ASTRONAUT_COUNT, "MAP_GENERATION.CONTENT.ASTRONAUT_COUNT")
	expectPositiveInteger(MAP.CONTENT.CONSUMABLE_COUNT, "MAP_GENERATION.CONTENT.CONSUMABLE_COUNT")
	expectPositiveInteger(MAP.CONTENT.MAX_LIVING_POI_ENEMIES, "MAP_GENERATION.CONTENT.MAX_LIVING_POI_ENEMIES")
	expectPositiveInteger(MAP.CONTENT.ENCOUNTER_MINIMUM_DAY, "MAP_GENERATION.CONTENT.ENCOUNTER_MINIMUM_DAY")
	expectPositive(
		MAP.CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS,
		"MAP_GENERATION.CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS"
	)
	expectPositive(MAP.CONTENT.ENCOUNTER_RETRY_SECONDS, "MAP_GENERATION.CONTENT.ENCOUNTER_RETRY_SECONDS")
	expectPositive(
		MAP.CONTENT.DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS,
		"MAP_GENERATION.CONTENT.DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS"
	)
	expectPositiveInteger(GameConfig.ENEMIES.GLOBAL_LIVING_CAP, "ENEMIES.GLOBAL_LIVING_CAP")
	expectPositiveInteger(GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP, "RAIDS.GLOBAL_LIVING_ENEMY_CAP")
	if GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP > GameConfig.ENEMIES.GLOBAL_LIVING_CAP then
		error("[MapGenerationValidator] Raid enemy cap exceeds the global enemy cap", 2)
	end
	if
		GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP + MAP.CONTENT.MAX_LIVING_POI_ENEMIES
		> GameConfig.ENEMIES.GLOBAL_LIVING_CAP
	then
		error("[MapGenerationValidator] Raid and POI enemy caps exceed the global enemy cap", 2)
	end
	if MAP.CONTENT.ASTRONAUT_COUNT ~= GameConfig.RESCUE.SPAWN_COUNT then
		error("[MapGenerationValidator] Generated astronaut count must match RESCUE.SPAWN_COUNT", 2)
	end
	expectPositiveInteger(MAP.TESTS.SEED_SWEEP_COUNT, "MAP_GENERATION.TESTS.SEED_SWEEP_COUNT")
	expectPositiveInteger(
		MAP.TESTS.RANDOM_TERRAIN_SAMPLES_PER_SEED,
		"MAP_GENERATION.TESTS.RANDOM_TERRAIN_SAMPLES_PER_SEED"
	)
	expectPositiveInteger(
		MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS,
		"MAP_GENERATION.TESTS.REPRESENTATIVE_GRID_STEP_STUDS"
	)
	if type(MAP.TESTS.REPRESENTATIVE_SEEDS) ~= "table" or #MAP.TESTS.REPRESENTATIVE_SEEDS < 5 then
		error("[MapGenerationValidator] At least five representative seeds are required", 2)
	end
	local representativeSeeds: { [number]: boolean } = {}
	for index, seed in MAP.TESTS.REPRESENTATIVE_SEEDS do
		if not isFinite(seed) or seed % 1 ~= 0 then
			error(`[MapGenerationValidator] MAP_GENERATION.TESTS.REPRESENTATIVE_SEEDS[{index}] must be an integer`, 2)
		end
		if representativeSeeds[seed] then
			error(`[MapGenerationValidator] Duplicate representative seed {seed}`, 2)
		end
		representativeSeeds[seed] = true
	end
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		local physicalRadius = WorldGeometry.GetPhysicalShieldRadius(level)
		local revealRadius = WorldGeometry.GetRevealRadius(level)
		if not isFinite(physicalRadius) or not isFinite(revealRadius) or physicalRadius >= revealRadius then
			error(`[MapGenerationValidator] Invalid physical/reveal geometry at level {level}`, 2)
		end
	end
end

function MapGenerationValidator.ResolveWorld(gameMap: Instance): WorldContext
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	if generated ~= nil and generated:GetAttribute(MAP.OWNED_ATTRIBUTE) ~= true then
		error(`[MapGenerationValidator] Refusing to replace unowned {generated:GetFullName()}`, 2)
	end
	local marker = gameMap:FindFirstChild("GeneratorMarker")
	if marker == nil or not marker:IsA("BasePart") then
		error("[MapGenerationValidator] Missing Workspace.GameMap.GeneratorMarker BasePart", 2)
	end
	for _, folderName in { "OreRegions", "AstronautSpawns", "ConsumableSpawns" } do
		local existing = gameMap:FindFirstChild(folderName)
		if existing ~= nil and not existing:IsA("Folder") then
			error(`[MapGenerationValidator] Workspace.GameMap.{folderName} must be a Folder`, 2)
		end
	end
	local shieldVisual = gameMap:FindFirstChild("ShieldVisual")
	if shieldVisual == nil or not shieldVisual:IsA("Model") then
		error("[MapGenerationValidator] Missing Workspace.GameMap.ShieldVisual Model", 2)
	end
	local raidRoot = expectFolder(gameMap, GameConfig.RAIDS.SPAWN_ROOT_FOLDER_NAME)
	local perimeter = expectFolder(raidRoot, GameConfig.RAIDS.SPAWN_GROUP_NAME)
	local center = Vector2.new(marker.Position.X, marker.Position.Z)
	local raidMarkers: { BasePart } = {}
	for _, child in perimeter:GetChildren() do
		if not child:IsA("BasePart") then
			error(`[MapGenerationValidator] Raid perimeter contains non-BasePart {child:GetFullName()}`, 2)
		end
		if not child.Anchored or child.CanCollide or child.Transparency ~= 1 then
			error(`[MapGenerationValidator] Raid marker {child:GetFullName()} has invalid physical properties`, 2)
		end
		local delta = Vector2.new(child.Position.X, child.Position.Z) - center
		if delta.Magnitude <= EPSILON then
			error(`[MapGenerationValidator] Raid marker {child:GetFullName()} does not define a direction`, 2)
		end
		table.insert(raidMarkers, child)
	end
	if #raidMarkers ~= GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT then
		error(
			`[MapGenerationValidator] Expected {GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT} raid markers, found {#raidMarkers}`,
			2
		)
	end
	table.sort(raidMarkers, function(a, b)
		local aDelta = Vector2.new(a.Position.X, a.Position.Z) - center
		local bDelta = Vector2.new(b.Position.X, b.Position.Z) - center
		local aAngle = math.atan2(aDelta.Y, aDelta.X)
		local bAngle = math.atan2(bDelta.Y, bDelta.X)
		return if aAngle == bAngle then a.Name < b.Name else aAngle < bAngle
	end)
	local raidDirections: { Vector2 } = {}
	for _, raidMarker in raidMarkers do
		local delta = Vector2.new(raidMarker.Position.X, raidMarker.Position.Z) - center
		table.insert(raidDirections, delta.Unit)
	end
	return {
		gameMap = gameMap,
		generatorMarker = marker,
		raidMarkers = raidMarkers,
		center = center,
		raidDirections = raidDirections,
	}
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

local function distanceToRaidRoutes(point: Vector2, routes: { RaidRoute }): (number, RaidRoute?)
	local minimumDistance = math.huge
	local closestRoute: RaidRoute? = nil
	for _, route in routes do
		for pointIndex = 1, #route.points - 1 do
			local first = route.points[pointIndex]
			local second = route.points[pointIndex + 1]
			local distance = distanceToSegment(point, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
			if distance < minimumDistance then
				minimumDistance = distance
				closestRoute = route
			end
		end
	end
	return minimumDistance, closestRoute
end

local function expectedPartySizeTier(partySize: number): string
	if partySize <= 1 then
		return "Solo"
	elseif partySize <= 3 then
		return "SmallCrew"
	elseif partySize < RESOURCES.ALLOCATION.MAX_PARTY_SIZE then
		return "LargeCrew"
	end
	return "FullCrew"
end

local function validateManifestMetadata(manifest: WorldManifest)
	if not isFinite(manifest.worldSeed) or manifest.worldSeed % 1 ~= 0 then
		error("[MapGenerationValidator] Manifest worldSeed must be a finite integer", 2)
	end
	if manifest.generationVersion ~= MAP.GENERATION_VERSION then
		error("[MapGenerationValidator] Manifest generation version does not match config", 2)
	end
	if manifest.assetSetVersion ~= MAP.ASSET_SET_VERSION then
		error("[MapGenerationValidator] Manifest asset-set version does not match config", 2)
	end
	expectVector2(manifest.center, "manifest.center")
	expectPositiveInteger(manifest.partySize, "manifest.partySize")
	if manifest.partySize > RESOURCES.ALLOCATION.MAX_PARTY_SIZE then
		error("[MapGenerationValidator] Manifest party size exceeds the resource allocation limit", 2)
	end
	if manifest.partySizeTier ~= expectedPartySizeTier(manifest.partySize) then
		error("[MapGenerationValidator] Manifest party-size tier is inconsistent", 2)
	end
	expectNonemptyString(manifest.digest, "manifest.digest")
	local subsystemSeeds = expectTable(manifest.subsystemSeeds, "manifest.subsystemSeeds")
	for _, key in REQUIRED_SUBSYSTEM_SEED_KEYS do
		local seed = subsystemSeeds[key]
		if not isFinite(seed) or seed % 1 ~= 0 then
			error(`[MapGenerationValidator] Manifest subsystem seed {key} must be a finite integer`, 2)
		end
		local expectedSeed = SeedUtil.DeriveSeed(manifest.worldSeed, SUBSYSTEM_SEED_NAMESPACES[key])
		if seed ~= expectedSeed then
			error(`[MapGenerationValidator] Manifest subsystem seed {key} is not stable for this world seed`, 2)
		end
	end
	for key in subsystemSeeds do
		if type(key) ~= "string" or SUBSYSTEM_SEED_NAMESPACES[key] == nil then
			error(`[MapGenerationValidator] Manifest contains unexpected subsystem seed {tostring(key)}`, 2)
		end
	end
	for _, category in
		{
			"sectors",
			"raidDirections",
			"raidRoutes",
			"formations",
			"terrainFeatures",
			"pois",
			"resources",
			"decorationClusters",
			"caves",
			"oreRegions",
		}
	do
		expectTable((manifest :: any)[category], `manifest.{category}`)
	end
end

local function validateManifestSectors(
	manifest: WorldManifest
): ({ [string]: Types.SectorDefinition }, { [string]: number })
	if #manifest.sectors ~= REGIONS.SECTOR_COUNT then
		error(`[MapGenerationValidator] Manifest must contain {REGIONS.SECTOR_COUNT} sectors`, 2)
	end
	local sectorById: { [string]: Types.SectorDefinition } = {}
	local sectorIndexById: { [string]: number } = {}
	local expectedWidth = TAU / REGIONS.SECTOR_COUNT
	local previousEnd: number? = nil
	for arrayIndex, sector in manifest.sectors do
		local path = `manifest.sectors[{arrayIndex}]`
		local sectorId = expectNonemptyString(sector.id, `{path}.id`)
		if sectorById[sectorId] ~= nil then
			error(`[MapGenerationValidator] Duplicate sector ID {sectorId}`, 2)
		end
		if sector.index ~= arrayIndex then
			error(`[MapGenerationValidator] Sector {sectorId} index is unstable`, 2)
		end
		if sectorId ~= `Sector_{string.format("%02d", arrayIndex)}` then
			error(`[MapGenerationValidator] Sector {sectorId} does not use the stable V3 ID`, 2)
		end
		local startAngle = expectFiniteNumber(sector.startAngleRadians, `{path}.startAngleRadians`)
		local centerAngle = expectFiniteNumber(sector.centerAngleRadians, `{path}.centerAngleRadians`)
		local endAngle = expectFiniteNumber(sector.endAngleRadians, `{path}.endAngleRadians`)
		if
			startAngle >= centerAngle
			or centerAngle >= endAngle
			or math.abs((endAngle - startAngle) - expectedWidth) > 1e-4
		then
			error(`[MapGenerationValidator] Sector {sectorId} angular bounds are invalid`, 2)
		end
		if previousEnd ~= nil and math.abs(startAngle - (previousEnd :: number)) > 1e-4 then
			error(`[MapGenerationValidator] Sector {sectorId} leaves an angular gap or overlap`, 2)
		end
		previousEnd = endAngle
		local dominantLevel = expectRevealLevel(sector.dominantRevealLevel, `{path}.dominantRevealLevel`)
		if sector.regionId ~= REGIONS.BY_LEVEL[dominantLevel] then
			error(`[MapGenerationValidator] Sector {sectorId} region identity is inconsistent`, 2)
		end
		sectorById[sectorId] = sector
		sectorIndexById[sectorId] = arrayIndex
	end
	if
		math.abs(manifest.sectors[1].startAngleRadians + math.pi) > 1e-4
		or math.abs(manifest.sectors[#manifest.sectors].endAngleRadians - math.pi) > 1e-4
	then
		error("[MapGenerationValidator] Manifest sectors must cover one complete revolution", 2)
	end
	return sectorById, sectorIndexById
end

local function validateManifestRaidRoutes(manifest: WorldManifest)
	local expectedCount = GameConfig.RAIDS.REQUIRED_SPAWN_MARKER_COUNT
	if #manifest.raidDirections ~= expectedCount or #manifest.raidRoutes ~= expectedCount then
		error(`[MapGenerationValidator] Manifest requires {expectedCount} raid directions and sampled routes`, 2)
	end
	for index, direction in manifest.raidDirections do
		expectVector2(direction, `manifest.raidDirections[{index}]`)
		if math.abs(direction.Magnitude - 1) > 1e-4 then
			error(`[MapGenerationValidator] Raid direction {index} must be normalized`, 2)
		end
	end

	local seenDirectionIndices: { [number]: boolean } = {}
	local seenRouteIds: { [string]: boolean } = {}
	for routeIndex, route in manifest.raidRoutes do
		local path = `manifest.raidRoutes[{routeIndex}]`
		local routeId = expectNonemptyString(route.id, `{path}.id`)
		if seenRouteIds[routeId] then
			error(`[MapGenerationValidator] Duplicate raid-route ID {routeId}`, 2)
		end
		seenRouteIds[routeId] = true
		expectPositiveInteger(route.directionIndex, `{path}.directionIndex`)
		if route.directionIndex > #manifest.raidDirections or seenDirectionIndices[route.directionIndex] then
			error(`[MapGenerationValidator] Raid route {routeId} has an invalid or duplicate direction index`, 2)
		end
		seenDirectionIndices[route.directionIndex] = true
		if routeId ~= `RaidRoute_{string.format("%02d", route.directionIndex)}` then
			error(`[MapGenerationValidator] Raid route {routeId} does not use the stable V3 ID`, 2)
		end
		if route.revealLevel ~= 1 then
			error(`[MapGenerationValidator] Raid route {routeId} must be ready with Level 1`, 2)
		end
		expectPositive(route.widthStuds, `{path}.widthStuds`)
		if math.abs(route.widthStuds - PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS) > EPSILON then
			error(`[MapGenerationValidator] Raid route {routeId} width does not match config`, 2)
		end
		expectPositive(route.maximumSlopeDegrees, `{path}.maximumSlopeDegrees`)
		if route.maximumSlopeDegrees > TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES then
			error(`[MapGenerationValidator] Raid route {routeId} slope limit exceeds the corridor maximum`, 2)
		end
		if route.slopeValidated ~= true or route.obstructionStatus ~= "Clear" then
			error(`[MapGenerationValidator] Raid route {routeId} is not validated and clear`, 2)
		end
		if type(route.points) ~= "table" or #route.points ~= PLACEMENT.RAID_ROUTE_CONTROL_POINT_COUNT then
			error(`[MapGenerationValidator] Raid route {routeId} has an invalid control-point count`, 2)
		end

		local direction = manifest.raidDirections[route.directionIndex]
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		local previousAlong = -math.huge
		local previousPoint: Vector2? = nil
		local previousTargetY: number? = nil
		local hasCurve = false
		for pointIndex, point in route.points do
			local pointPath = `{path}.points[{pointIndex}]`
			local position =
				Vector2.new(expectFiniteNumber(point.x, `{pointPath}.x`), expectFiniteNumber(point.z, `{pointPath}.z`))
			local targetY = expectFiniteNumber(point.targetY, `{pointPath}.targetY`)
			if targetY < TERRAIN.MIN_SURFACE_Y or targetY > TERRAIN.MAX_SURFACE_Y then
				error(`[MapGenerationValidator] Raid route {routeId} target height is outside Terrain bounds`, 2)
			end
			local offset = position - manifest.center
			local along = offset:Dot(direction)
			local lateral = offset:Dot(perpendicular)
			if along + PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS < previousAlong then
				error(`[MapGenerationValidator] Raid route {routeId} doubles back`, 2)
			end
			if
				math.abs(lateral)
				> PLACEMENT.RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS + PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
			then
				error(`[MapGenerationValidator] Raid route {routeId} exceeds its lateral envelope`, 2)
			end
			if
				pointIndex > 1
				and pointIndex < #route.points
				and math.abs(lateral) > PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
			then
				hasCurve = true
			end
			if previousPoint ~= nil and previousTargetY ~= nil then
				local horizontalDistance = (position - (previousPoint :: Vector2)).Magnitude
				if horizontalDistance <= EPSILON then
					error(`[MapGenerationValidator] Raid route {routeId} repeats a control point`, 2)
				end
				local slope = math.deg(math.atan2(math.abs(targetY - (previousTargetY :: number)), horizontalDistance))
				if slope > route.maximumSlopeDegrees + 0.01 then
					error(`[MapGenerationValidator] Raid route {routeId} target profile exceeds its slope limit`, 2)
				end
			end
			previousAlong = along
			previousPoint = position
			previousTargetY = targetY
		end
		local firstPoint = route.points[1]
		local lastPoint = route.points[#route.points]
		if (Vector2.new(firstPoint.x, firstPoint.z) - manifest.center).Magnitude > EPSILON then
			error(`[MapGenerationValidator] Raid route {routeId} must begin at the camp center`, 2)
		end
		local lastAlong = (Vector2.new(lastPoint.x, lastPoint.z) - manifest.center):Dot(direction)
		if lastAlong + PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS < PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS then
			error(`[MapGenerationValidator] Raid route {routeId} does not reach the configured perimeter`, 2)
		end
		if not hasCurve then
			error(`[MapGenerationValidator] Raid route {routeId} is still a straight spoke`, 2)
		end
	end
end

local function validateManifestFormations(
	manifest: WorldManifest,
	sectorById: { [string]: Types.SectorDefinition }
): (
	{ [string]: FormationEntry },
	{ [string]: FormationSocket },
	number,
	number,
	{ [number]: number }
)
	if #manifest.formations == 0 then
		error("[MapGenerationValidator] Manifest must contain V3 formations", 2)
	end
	local formationById: { [string]: FormationEntry } = {}
	local resourceSocketById: { [string]: FormationSocket } = {}
	local allSocketIds: { [string]: boolean } = {}
	local formationCountsByLevel: { [number]: number } = {}
	local mediumCountsByLevel: { [number]: number } = {}
	local levelOneArchetypes: { [string]: boolean } = {}
	local plannedMajorById: { [string]: any } = {}
	for _, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
		plannedMajorById[plan.id] = plan
	end
	local requiredMajorCount = 0
	local mediumFormationCount = 0
	local majorFormations: { FormationEntry } = {}

	for index, formation in manifest.formations do
		local path = `manifest.formations[{index}]`
		local formationId = expectNonemptyString(formation.id, `{path}.id`)
		if formationById[formationId] ~= nil then
			error(`[MapGenerationValidator] Duplicate formation ID {formationId}`, 2)
		end
		local archetype = expectNonemptyString(formation.archetype, `{path}.archetype`)
		local definition = FORMATIONS.ARCHETYPES[archetype]
		if type(definition) ~= "table" then
			error(`[MapGenerationValidator] Formation {formationId} references unknown archetype {archetype}`, 2)
		end
		if formation.scaleClass ~= definition.scaleClass then
			error(`[MapGenerationValidator] Formation {formationId} has a mismatched scale class`, 2)
		end
		local revealLevel = expectRevealLevel(formation.revealLevel, `{path}.revealLevel`)
		formationCountsByLevel[revealLevel] = (formationCountsByLevel[revealLevel] or 0) + 1
		if formation.scaleClass == "Medium" then
			mediumCountsByLevel[revealLevel] = (mediumCountsByLevel[revealLevel] or 0) + 1
			mediumFormationCount += 1
		end
		if revealLevel == 1 then
			levelOneArchetypes[archetype] = true
		end
		if sectorById[formation.sectorId] == nil then
			error(`[MapGenerationValidator] Formation {formationId} references unknown sector {formation.sectorId}`, 2)
		end
		local point =
			Vector2.new(expectFiniteNumber(formation.x, `{path}.x`), expectFiniteNumber(formation.z, `{path}.z`))
		expectFiniteNumber(formation.yawRadians, `{path}.yawRadians`)
		expectPositive(formation.radius, `{path}.radius`)
		for _, dimensionKey in { "length", "width", "depth", "height", "rimHeight" } do
			expectNonnegative((formation :: any)[dimensionKey], `{path}.{dimensionKey}`)
		end
		local distanceFromCenter = (point - manifest.center).Magnitude
		local revealBand = WorldGeometry.GetRevealBand(revealLevel)
		if
			distanceFromCenter + EPSILON < revealBand.innerRadius
			or distanceFromCenter > revealBand.outerRadius + EPSILON
		then
			error(`[MapGenerationValidator] Formation {formationId} lies outside its reveal band`, 2)
		end
		if distanceFromCenter < TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.CENTRAL_BLEND_WIDTH_STUDS then
			error(`[MapGenerationValidator] Formation {formationId} overlaps the central camp reserve`, 2)
		end
		expectNonemptyString(formation.profileVariant, `{path}.profileVariant`)
		if formation.profileVariant ~= definition.profileKind then
			error(`[MapGenerationValidator] Formation {formationId} profile variant does not match its archetype`, 2)
		end
		for parameterName, parameterValue in expectTable(formation.profileParameters, `{path}.profileParameters`) do
			expectFiniteNumber(parameterValue, `{path}.profileParameters.{tostring(parameterName)}`)
		end
		if not table.find(definition.materials, formation.materialFamily) then
			error(
				`[MapGenerationValidator] Formation {formationId} uses invalid material family {formation.materialFamily}`,
				2
			)
		end
		for tag, enabled in expectTable(formation.navigationTags, `{path}.navigationTags`) do
			expectNonemptyString(tag, `{path}.navigationTags key`)
			expectBoolean(enabled, `{path}.navigationTags.{tag}`)
		end
		if #formation.resourceSockets == 0 then
			error(`[MapGenerationValidator] Formation {formationId} must publish resource sockets`, 2)
		end
		local surfaceDecorOmission = formation.surfaceDecorOmission
		if surfaceDecorOmission ~= nil then
			local omissionPath = `{path}.surfaceDecorOmission`
			expectTable(surfaceDecorOmission, omissionPath)
			local omissionReason = expectNonemptyString(surfaceDecorOmission.reason, `{omissionPath}.reason`)
			if
				omissionReason ~= "ResourceClearanceOccluded"
				and omissionReason ~= "PlacementConstraints"
				and omissionReason ~= "SelectionConstraints"
			then
				error(
					`[MapGenerationValidator] Formation {formationId} has an invalid surface-decor omission reason`,
					2
				)
			end
			if omissionReason == "ResourceClearanceOccluded" then
				local witnessFamily =
					expectNonemptyString(surfaceDecorOmission.witnessFamily, `{omissionPath}.witnessFamily`)
				if not table.find(definition.decorFamilies, witnessFamily) then
					error(
						`[MapGenerationValidator] Formation {formationId} has an invalid surface-decor omission witness family`,
						2
					)
				end
			elseif
				surfaceDecorOmission.witnessFamily ~= nil
				or surfaceDecorOmission.witnessPlacements ~= nil
				or surfaceDecorOmission.witnessBlockerSourceSocketId ~= nil
			then
				error(
					`[MapGenerationValidator] Formation {formationId} has witness data for a non-resource surface-decor omission`,
					2
				)
			end
			if #formation.decorationSockets ~= 0 then
				error(
					`[MapGenerationValidator] Formation {formationId} omits surface decor but still publishes sockets`,
					2
				)
			end
		elseif #formation.decorationSockets == 0 then
			error(`[MapGenerationValidator] Formation {formationId} must publish decoration sockets`, 2)
		end

		if formation.scaleClass == "Major" then
			local plan = plannedMajorById[formationId]
			if plan == nil then
				error(`[MapGenerationValidator] Manifest contains unplanned major landmark {formationId}`, 2)
			end
			if plan.archetype ~= archetype or plan.revealLevel ~= revealLevel or plan.required ~= true then
				error(`[MapGenerationValidator] Major landmark {formationId} does not match its required plan`, 2)
			end
			requiredMajorCount += 1
			table.insert(majorFormations, formation)
		end

		local publishedGenericSocketClasses: { [string]: boolean } = {}
		for socketIndex, socket in formation.resourceSockets do
			local socketPath = `{path}.resourceSockets[{socketIndex}]`
			local socketId = expectNonemptyString(socket.id, `{socketPath}.id`)
			if allSocketIds[socketId] then
				error(`[MapGenerationValidator] Duplicate formation socket ID {socketId}`, 2)
			end
			allSocketIds[socketId] = true
			if
				socket.formationId ~= formationId
				or socket.revealLevel ~= revealLevel
				or socket.sectorId ~= formation.sectorId
			then
				error(`[MapGenerationValidator] Resource socket {socketId} does not match its formation`, 2)
			end
			if not table.find(definition.habitats, socket.habitat) then
				error(`[MapGenerationValidator] Resource socket {socketId} uses invalid habitat {socket.habitat}`, 2)
			end
			local targetResourceType = socket.targetResourceType
			if targetResourceType ~= nil then
				local resourceDefinition = RESOURCES.DEFINITIONS[targetResourceType]
				if resourceDefinition == nil then
					error(`[MapGenerationValidator] Resource socket {socketId} targets unknown {targetResourceType}`, 2)
				end
				if
					not table.find(resourceDefinition.primaryHabitats, socket.habitat)
					and not table.find(resourceDefinition.secondaryHabitats, socket.habitat)
				then
					error(
						`[MapGenerationValidator] Resource socket {socketId} targets {targetResourceType} through an invalid habitat`,
						2
					)
				end
			end
			if string.find(socketId, ":Resource:Recovery:", 1, true) ~= nil and targetResourceType == nil then
				error(`[MapGenerationValidator] Recovery resource socket {socketId} has no target resource`, 2)
			end
			local genericOrdinal = tonumber(string.match(socketId, ":Resource:(%d+)$"))
			if targetResourceType == nil and genericOrdinal ~= nil then
				local socketClasses: { string } = definition.socketClasses
				publishedGenericSocketClasses[socketClasses[1 + ((genericOrdinal - 1) % #socketClasses)]] = true
			end
			expectFiniteNumber(socket.x, `{socketPath}.x`)
			expectFiniteNumber(socket.z, `{socketPath}.z`)
			expectFiniteNumber(socket.yawRadians, `{socketPath}.yawRadians`)
			expectNonnegative(socket.slopeDegrees, `{socketPath}.slopeDegrees`)
			if socket.slopeDegrees > TERRAIN.MAX_GENERAL_SLOPE_DEGREES then
				error(`[MapGenerationValidator] Resource socket {socketId} exceeds the general slope limit`, 2)
			end
			expectPositive(socket.standingRadiusStuds, `{socketPath}.standingRadiusStuds`)
			resourceSocketById[socketId] = socket
		end
		for _, socketClass in definition.socketClasses do
			if not publishedGenericSocketClasses[socketClass] then
				error(
					`[MapGenerationValidator] Formation {formationId} has no surviving {socketClass} resource socket`,
					2
				)
			end
		end

		for socketIndex, socket in formation.decorationSockets do
			local socketPath = `{path}.decorationSockets[{socketIndex}]`
			local socketId = expectNonemptyString(socket.id, `{socketPath}.id`)
			if allSocketIds[socketId] then
				error(`[MapGenerationValidator] Duplicate formation socket ID {socketId}`, 2)
			end
			allSocketIds[socketId] = true
			if
				socket.formationId ~= formationId
				or socket.revealLevel ~= revealLevel
				or socket.sectorId ~= formation.sectorId
			then
				error(`[MapGenerationValidator] Decoration socket {socketId} does not match its formation`, 2)
			end
			if
				not table.find(definition.decorFamilies, socket.family)
				or type(DECOR.FAMILIES[socket.family]) ~= "table"
			then
				error(`[MapGenerationValidator] Decoration socket {socketId} uses invalid family {socket.family}`, 2)
			end
			expectFiniteNumber(socket.x, `{socketPath}.x`)
			expectFiniteNumber(socket.z, `{socketPath}.z`)
			expectFiniteNumber(socket.yawRadians, `{socketPath}.yawRadians`)
			expectPositive(socket.scale, `{socketPath}.scale`)
		end

		for socketIndex, socket in formation.poiSockets do
			local socketPath = `{path}.poiSockets[{socketIndex}]`
			local socketId = expectNonemptyString(socket.id, `{socketPath}.id`)
			if allSocketIds[socketId] then
				error(`[MapGenerationValidator] Duplicate formation socket ID {socketId}`, 2)
			end
			allSocketIds[socketId] = true
			if
				socket.formationId ~= formationId
				or socket.revealLevel ~= revealLevel
				or socket.sectorId ~= formation.sectorId
			then
				error(`[MapGenerationValidator] POI socket {socketId} does not match its formation`, 2)
			end
			if type(POIS.DEFINITIONS[socket.poiType]) ~= "table" then
				error(`[MapGenerationValidator] POI socket {socketId} references unknown type {socket.poiType}`, 2)
			end
			expectFiniteNumber(socket.x, `{socketPath}.x`)
			expectFiniteNumber(socket.z, `{socketPath}.z`)
			expectFiniteNumber(socket.yawRadians, `{socketPath}.yawRadians`)
			expectPositive(socket.maximumSlopeDegrees, `{socketPath}.maximumSlopeDegrees`)
		end

		formationById[formationId] = formation
	end

	if requiredMajorCount ~= #FORMATIONS.MAJOR_LANDMARK_PLAN or requiredMajorCount ~= 12 then
		error("[MapGenerationValidator] Manifest must contain exactly the twelve required major landmarks", 2)
	end
	for _, plan in FORMATIONS.MAJOR_LANDMARK_PLAN do
		if formationById[plan.id] == nil then
			error(`[MapGenerationValidator] Manifest is missing required major landmark {plan.id}`, 2)
		end
	end
	for level = 1, MAX_LEVEL do
		if (formationCountsByLevel[level] or 0) == 0 then
			error(`[MapGenerationValidator] Reveal level {level} has no formations`, 2)
		end
		local requiredSectorIds: { [string]: boolean } = {}
		for ordinal, archetype in FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[level].requiredArchetypes or {} do
			local requiredId = `L{level}_{archetype}_{string.format("%02d", ordinal)}`
			local requiredFormation = formationById[requiredId]
			if requiredFormation == nil or requiredFormation.archetype ~= archetype then
				error(
					`[MapGenerationValidator] Reveal level {level} is missing configured required formation {requiredId}`,
					2
				)
			end
			if level == MAX_LEVEL then
				local resolved = requiredFormation :: FormationEntry
				if requiredSectorIds[resolved.sectorId] then
					error("[MapGenerationValidator] Required Level 5 formations must occupy distinct sectors", 2)
				end
				requiredSectorIds[resolved.sectorId] = true
				local distance = (Vector2.new(resolved.x, resolved.z) - manifest.center).Magnitude
				if distance + resolved.radius > WorldGeometry.GetMaximumRequiredContentRadius(MAX_LEVEL) + EPSILON then
					error(`[MapGenerationValidator] Required Level 5 formation {requiredId} exceeds oxygen reach`, 2)
				end
			end
		end
		local expectedMediumCount = FORMATIONS.MEDIUM_FORMATIONS_BY_LEVEL[level].count
		if (mediumCountsByLevel[level] or 0) ~= expectedMediumCount then
			error(
				`[MapGenerationValidator] Reveal level {level} requires exactly {expectedMediumCount} medium formations`,
				2
			)
		end
	end
	for _, archetype in FORMATIONS.LEVEL_ONE_GUARANTEED_MEDIUM_TYPES do
		if not levelOneArchetypes[archetype] then
			error(`[MapGenerationValidator] Level 1 is missing guaranteed medium landmark {archetype}`, 2)
		end
	end
	local scaleRanks: { [string]: number } = { Small = 1, Medium = 2, Major = 3 }
	for _, formation in manifest.formations do
		local parentId = formation.parentFormationId
		if parentId ~= nil then
			local parent = formationById[parentId]
			if parent == nil then
				error(`[MapGenerationValidator] Formation {formation.id} references missing parent {parentId}`, 2)
			end
			local parentRank = scaleRanks[parent.scaleClass] or 0
			local childRank = scaleRanks[formation.scaleClass] or 0
			if parentId == formation.id or parentRank <= childRank then
				error(`[MapGenerationValidator] Formation {formation.id} has an invalid hierarchy parent`, 2)
			end
			local visited: { [string]: boolean } = { [formation.id] = true }
			local ancestor: FormationEntry? = parent
			while ancestor ~= nil do
				if visited[ancestor.id] then
					error(`[MapGenerationValidator] Formation hierarchy contains a cycle at {ancestor.id}`, 2)
				end
				visited[ancestor.id] = true
				ancestor = if ancestor.parentFormationId == nil then nil else formationById[ancestor.parentFormationId]
			end
		end
	end
	for firstIndex = 1, #majorFormations - 1 do
		local first = majorFormations[firstIndex]
		for secondIndex = firstIndex + 1, #majorFormations do
			local second = majorFormations[secondIndex]
			local distance = (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude
			local minimumDistance = (first.radius + second.radius)
				* FORMATIONS.OVERLAP_RULES.MAJOR_MINIMUM_CENTER_SPACING_SCALE
			if distance + EPSILON < minimumDistance then
				error(`[MapGenerationValidator] Major landmarks {first.id} and {second.id} overlap destructively`, 2)
			end
		end
	end
	for firstIndex = 1, #manifest.formations - 1 do
		local first = manifest.formations[firstIndex]
		for secondIndex = firstIndex + 1, #manifest.formations do
			local second = manifest.formations[secondIndex]
			if first.scaleClass ~= "Medium" and second.scaleClass ~= "Medium" then
				continue
			end
			local distance = (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude
			local minimumDistance = (first.radius + second.radius)
				* FORMATIONS.OVERLAP_RULES.MEDIUM_MINIMUM_CENTER_SPACING_SCALE
			if distance + EPSILON < minimumDistance then
				error(
					`[MapGenerationValidator] Formations {first.id} and {second.id} violate minimum center spacing`,
					2
				)
			end
		end
	end
	for socketId, socket in resourceSocketById do
		if string.find(socketId, ":Resource:Recovery:", 1, true) == nil then
			continue
		end
		local targetResourceType = socket.targetResourceType :: string
		local expectedIdFragment = `:Resource:Recovery:{targetResourceType}:L{socket.revealLevel}:`
		if string.find(socketId, expectedIdFragment, 1, true) == nil then
			error(`[MapGenerationValidator] Recovery resource socket {socketId} has unstable provenance`, 2)
		end
		for _, otherResourceId in RESOURCES.ORDER do
			if otherResourceId == targetResourceType then
				continue
			end
			local otherDefinition = RESOURCES.DEFINITIONS[otherResourceId]
			if
				table.find(otherDefinition.primaryHabitats, socket.habitat) ~= nil
				or table.find(otherDefinition.secondaryHabitats, socket.habitat) ~= nil
			then
				error(
					`[MapGenerationValidator] Recovery resource socket {socketId} habitat is claimable by {otherResourceId}`,
					2
				)
			end
		end
		local point = Vector2.new(socket.x, socket.z)
		for otherSocketId, otherSocket in resourceSocketById do
			if
				otherSocketId ~= socketId
				and string.find(otherSocketId, ":Resource:Recovery:", 1, true) ~= nil
				and (point - Vector2.new(otherSocket.x, otherSocket.z)).Magnitude + EPSILON
					< RESOURCES.ACCESSIBILITY.MINIMUM_DEPOSIT_SPACING_STUDS
			then
				error(
					`[MapGenerationValidator] Recovery resource socket {socketId} is spacing-blocked by {otherSocketId}`,
					2
				)
			end
		end
	end
	return formationById, resourceSocketById, requiredMajorCount, mediumFormationCount, formationCountsByLevel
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

local function validateManifestPOIs(
	manifest: WorldManifest,
	formationById: { [string]: FormationEntry }
): ({ [string]: POIManifestEntry }, { [string]: number })
	local poiByInstanceId: { [string]: POIManifestEntry } = {}
	local countsByPOIId: { [string]: number } = {}
	local countsByLevel: { [number]: number } = {}
	for index, poi in manifest.pois do
		local path = `manifest.pois[{index}]`
		local instanceId = expectNonemptyString(poi.instanceId, `{path}.instanceId`)
		if poiByInstanceId[instanceId] ~= nil then
			error(`[MapGenerationValidator] Duplicate POI instance ID {instanceId}`, 2)
		end
		local poiId = expectNonemptyString(poi.poiId, `{path}.poiId`)
		local definition = POIS.DEFINITIONS[poiId]
		if type(definition) ~= "table" or definition.enabled ~= true then
			error(`[MapGenerationValidator] POI {instanceId} references disabled or unknown type {poiId}`, 2)
		end
		local ordinal = POIAllocationRules.GetOrdinal(poiId, instanceId)
		if poi.caveId ~= POIAllocationRules.GetCaveId(poiId, ordinal) then
			error(`[MapGenerationValidator] POI {instanceId} cave does not match its assigned connection`, 2)
		end
		expectNonemptyString(poi.variantId, `{path}.variantId`)
		expectNonemptyString(poi.assetName, `{path}.assetName`)
		if string.find(poi.assetName, definition.assetPrefix, 1, true) ~= 1 then
			error(`[MapGenerationValidator] POI {instanceId} asset does not match its catalog prefix`, 2)
		end
		if not isFinite(poi.localSeed) or poi.localSeed % 1 ~= 0 then
			error(`[MapGenerationValidator] POI {instanceId} local seed must be a finite integer`, 2)
		end
		local revealLevel = expectRevealLevel(poi.revealLevel, `{path}.revealLevel`)
		if revealLevel < definition.minimumRevealLevel or revealLevel > definition.maximumRevealLevel then
			error(`[MapGenerationValidator] POI {instanceId} is outside its configured reveal range`, 2)
		end
		local point = Vector2.new(expectFiniteNumber(poi.x, `{path}.x`), expectFiniteNumber(poi.z, `{path}.z`))
		expectFiniteNumber(poi.yawRadians, `{path}.yawRadians`)
		if typeof(poi.footprintSize) ~= "Vector2" then
			error(`[MapGenerationValidator] POI {instanceId} footprintSize must be a Vector2`, 2)
		end
		expectPositive(poi.footprintSize.X, `{path}.footprintSize.X`)
		expectPositive(poi.footprintSize.Y, `{path}.footprintSize.Y`)
		expectPositive(poi.footprintRadius, `{path}.footprintRadius`)
		local isCampRing = POIAllocationRules.GetPlacementRule(poiId) == "CampRing"
		local terrainAdjustmentRadius = poi.terrainAdjustmentRadiusStuds or 0
		if poi.terrainAdjustmentRadiusStuds ~= nil then
			expectPositive(terrainAdjustmentRadius, `{path}.terrainAdjustmentRadiusStuds`)
			if terrainAdjustmentRadius > TERRAIN.POI_PAD_BLEND_STUDS + EPSILON then
				error(`[MapGenerationValidator] POI {instanceId} exceeds the configured terrain-blend apron`, 2)
			end
		end
		local formationId: string? = nil
		if isCampRing then
			-- The Crashed Probe has no host formation or placement socket (CrashedProbePlacement).
			if poi.formationId ~= nil or poi.placementSocketId ~= nil then
				error(`[MapGenerationValidator] Camp-ring POI {instanceId} must not name a host formation`, 2)
			end
		else
			local hostId = expectNonemptyString(poi.formationId, `{path}.formationId`)
			formationId = hostId
			if hostId ~= POIAllocationRules.GetHostFormationId(poiId, ordinal) then
				error(`[MapGenerationValidator] POI {instanceId} does not match its catalog host formation`, 2)
			end
			local formation = formationById[hostId]
			if formation == nil or formation.revealLevel ~= revealLevel then
				error(`[MapGenerationValidator] POI {instanceId} has an invalid host formation`, 2)
			end
			local placementSocketId = expectNonemptyString(poi.placementSocketId, `{path}.placementSocketId`)
			local placementSocket: POISocket? = nil
			for _, socket in formation.poiSockets do
				if socket.id == placementSocketId and socket.poiType == poiId then
					placementSocket = socket
					break
				end
			end
			if placementSocket == nil then
				error(`[MapGenerationValidator] POI {instanceId} references an invalid placement socket`, 2)
			end
			local resolvedSocket = placementSocket :: POISocket
			local yawDelta = math.atan2(
				math.sin(poi.yawRadians - resolvedSocket.yawRadians),
				math.cos(poi.yawRadians - resolvedSocket.yawRadians)
			)
			if
				math.abs(poi.x - resolvedSocket.x) > EPSILON
				or math.abs(poi.z - resolvedSocket.z) > EPSILON
				or math.abs(yawDelta) > EPSILON
			then
				error(`[MapGenerationValidator] POI {instanceId} does not match its placement socket transform`, 2)
			end
			local hostGap = FormationGeometry.GetPOIHostGap(formation, point, poi.footprintSize, poi.yawRadians)
			if hostGap > terrainAdjustmentRadius + EPSILON then
				error(`[MapGenerationValidator] POI {instanceId} is detached from its host formation`, 2)
			end
		end
		local physicalDecorClearance = poi.footprintRadius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS
		local influenceInset = DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
		for _, otherFormation in manifest.formations do
			if
				otherFormation.id == formationId
				or otherFormation.surfaceDecorOmission ~= nil
				or not formationHasPhysicalDecor(otherFormation)
			then
				continue
			end
			if
				FormationGeometry.GetFarthestInfluenceDistance(otherFormation, point, influenceInset) + EPSILON
				< physicalDecorClearance
			then
				error(
					`[MapGenerationValidator] POI {instanceId} blankets physical decor habitat of formation {otherFormation.id}`,
					2
				)
			end
		end
		local distanceFromCenter = (point - manifest.center).Magnitude
		local band = WorldGeometry.GetRevealBand(revealLevel)
		if isCampRing then
			local minimumDistance, maximumDistance = CrashedProbePlacement.GetDistanceBand(poi.footprintRadius)
			if distanceFromCenter < minimumDistance - EPSILON or distanceFromCenter > maximumDistance + EPSILON then
				error(`[MapGenerationValidator] POI {instanceId} lies outside its camp ring`, 2)
			end
		end
		if
			distanceFromCenter
				< math.max(band.innerRadius, if isCampRing then 0 else PLACEMENT.CENTRAL_EXCLUSION_RADIUS_STUDS)
			or distanceFromCenter + poi.footprintRadius > band.outerRadius
		then
			error(`[MapGenerationValidator] POI {instanceId} footprint lies outside its valid reveal band`, 2)
		end
		local routeDistance, route = distanceToRaidRoutes(point, manifest.raidRoutes)
		if
			route ~= nil
			and not WorldGeometry.IsPOIRouteClearanceSafe(
				routeDistance,
				poi.footprintRadius,
				terrainAdjustmentRadius,
				route.widthStuds,
				PLACEMENT.RAID_ROUTE_POSITION_TOLERANCE_STUDS
			)
		then
			error(`[MapGenerationValidator] POI {instanceId} obstructs raid route {route.id}`, 2)
		end
		for _, existing in poiByInstanceId do
			local existingDefinition = POIS.DEFINITIONS[existing.poiId]
			local footprintSpacing = poi.footprintRadius + existing.footprintRadius + TERRAIN.POI_PAD_BLEND_STUDS * 2
			-- The hosted sites' catalog spacing keeps them apart from each other; the camp-ring site
			-- only needs its apron clear of theirs.
			local requiredSpacing = if isCampRing
					or POIAllocationRules.GetPlacementRule(existing.poiId) == "CampRing"
				then footprintSpacing
				else math.max(
					PLACEMENT.DEFAULT_MINIMUM_SPACING_STUDS,
					definition.minimumSpacingStuds,
					existingDefinition.minimumSpacingStuds,
					footprintSpacing
				)
			if (point - Vector2.new(existing.x, existing.z)).Magnitude + EPSILON < requiredSpacing then
				error(`[MapGenerationValidator] POI {instanceId} violates catalog minimum spacing`, 2)
			end
		end
		countsByPOIId[poiId] = (countsByPOIId[poiId] or 0) + 1
		countsByLevel[revealLevel] = (countsByLevel[revealLevel] or 0) + 1
		poiByInstanceId[instanceId] = poi
	end

	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		local count = countsByPOIId[poiId] or 0
		if count < definition.minCount or count > definition.maxCount then
			error(`[MapGenerationValidator] Manifest POI count for {poiId} is outside its configured range`, 2)
		end
	end
	-- Rescue sites are chosen from every site's position, so they are checked once
	-- all sites of each type are known to be valid.
	local rescueSites: { POIAllocationRules.POISitePoint } = {}
	for _, poi in manifest.pois do
		table.insert(rescueSites, {
			poiId = poi.poiId,
			ordinal = POIAllocationRules.GetOrdinal(poi.poiId, poi.instanceId),
			x = poi.x,
			z = poi.z,
		})
	end
	local rescueOrdinalsByPOIId =
		POIAllocationRules.RescueOrdinalsByPOI(manifest.worldSeed, rescueSites, manifest.center)
	for index, poi in manifest.pois do
		local expectedProfileId = POIAllocationRules.GetContentProfileId(
			poi.poiId,
			rescueSites[index].ordinal,
			rescueOrdinalsByPOIId[poi.poiId]
		)
		if poi.contentProfileId ~= expectedProfileId then
			error(`[MapGenerationValidator] POI {poi.instanceId} content profile does not match its catalog`, 2)
		end
	end
	for level = 1, MAX_LEVEL do
		local requiredAtLevel = 0
		for _, poiId in POIS.ORDER do
			local definition = POIS.DEFINITIONS[poiId]
			if
				definition.enabled
				and definition.minimumRevealLevel == level
				and definition.maximumRevealLevel == level
			then
				requiredAtLevel += definition.minCount
			end
		end
		if (countsByLevel[level] or 0) < requiredAtLevel then
			error(`[MapGenerationValidator] Reveal level {level} is missing required POIs`, 2)
		end
	end
	return poiByInstanceId, countsByPOIId
end

local function getCaveChamberOperation(cave: CaveManifestEntry): Types.CaveCarveOperation?
	for _, operation in cave.operations do
		if operation.kind == "Chamber" then
			return operation
		end
	end
	return nil
end

local function validateVector3(value: any, path: string): Vector3
	if typeof(value) ~= "Vector3" or not isFinite(value.X) or not isFinite(value.Y) or not isFinite(value.Z) then
		error(`[MapGenerationValidator] {path} must be a finite Vector3`, 3)
	end
	return value
end

local function validateCaveResourceSocket(
	cave: CaveManifestEntry,
	socket: CaveResourceSocket,
	path: string,
	chamber: Types.CaveCarveOperation
)
	local socketId = expectNonemptyString(socket.id, `{path}.id`)
	local resourceType = expectNonemptyString(socket.resourceType, `{path}.resourceType`)
	local definition = RESOURCES.DEFINITIONS[resourceType]
	if type(definition) ~= "table" then
		error(`[MapGenerationValidator] Cave socket {socketId} references unknown resource {resourceType}`, 3)
	end
	local habitat = expectNonemptyString(socket.habitat, `{path}.habitat`)
	if
		table.find(definition.primaryHabitats, habitat) == nil
		and table.find(definition.secondaryHabitats, habitat) == nil
	then
		error(`[MapGenerationValidator] Cave socket {socketId} uses invalid habitat {habitat}`, 3)
	end
	local position = validateVector3(socket.position, `{path}.position`)
	local normal = validateVector3(socket.normal, `{path}.normal`)
	local standingPosition = validateVector3(socket.standingPosition, `{path}.standingPosition`)
	expectFiniteNumber(socket.yawRadians, `{path}.yawRadians`)
	if math.abs(normal.Magnitude - 1) > EPSILON then
		error(`[MapGenerationValidator] Cave socket {socketId} normal is not normalized`, 3)
	end
	if socket.standingRadiusStuds < RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS then
		error(`[MapGenerationValidator] Cave socket {socketId} lacks standing clearance`, 3)
	end

	local chamberRoot = CFrame.new(chamber.x, chamber.y, chamber.z) * CFrame.Angles(0, chamber.yawRadians, 0)
	local localPosition = chamberRoot:PointToObjectSpace(position)
	local localNormal = chamberRoot:VectorToObjectSpace(normal)
	local localStanding = chamberRoot:PointToObjectSpace(standingPosition)
	local half = chamber.size * 0.5
	local tolerance = MAP.SUBSURFACE.CONTENT.SOCKET_SURFACE_TOLERANCE_STUDS
	local verticalClearance = MAP.SUBSURFACE.CONTENT.MINIMUM_VERTICAL_CLEARANCE_STUDS
	if math.abs(localPosition.X) > half.X + EPSILON or math.abs(localPosition.Z) > half.Z + EPSILON then
		error(`[MapGenerationValidator] Cave socket {socketId} leaves its chamber carve`, 3)
	end
	if
		localStanding.Y < -half.Y - EPSILON
		or localStanding.Y > half.Y + EPSILON
		or math.abs(localStanding.X) + socket.standingRadiusStuds > half.X + EPSILON
		or math.abs(localStanding.Z) + socket.standingRadiusStuds > half.Z + EPSILON
	then
		error(`[MapGenerationValidator] Cave socket {socketId} standing area leaves the chamber`, 3)
	end

	if normal:Dot(Vector3.yAxis) > MAP.SUBSURFACE.CONTENT.AXIS_ALIGNMENT_DOT_MINIMUM then
		if math.abs(localPosition.Y + half.Y) > tolerance then
			error(`[MapGenerationValidator] Cave floor socket {socketId} floats above or buries below its floor`, 3)
		end
	elseif
		math.abs(localNormal.X) > MAP.SUBSURFACE.CONTENT.AXIS_ALIGNMENT_DOT_MINIMUM
		and math.abs(localNormal.Z) < MAP.SUBSURFACE.CONTENT.ORTHOGONAL_DOT_MAXIMUM
	then
		local wallDistance = half.X - math.abs(localPosition.X)
		if wallDistance < -EPSILON or wallDistance > tolerance then
			error(`[MapGenerationValidator] Cave wall socket {socketId} does not touch its wall`, 3)
		end
		if localPosition.Y < -half.Y + verticalClearance or localPosition.Y > half.Y - verticalClearance then
			error(`[MapGenerationValidator] Cave wall socket {socketId} violates floor or roof clearance`, 3)
		end
	else
		error(`[MapGenerationValidator] Cave socket {socketId} uses an unsupported mount normal`, 3)
	end
	if cave.kind == "ExcavationChamber" then
		if habitat ~= "DrillSiteChamber" then
			error(`[MapGenerationValidator] Drill cave socket {socketId} has the wrong habitat`, 3)
		end
	elseif cave.kind == "AlteredImpactChamber" then
		if habitat ~= "AlteredImpactChamber" then
			error(`[MapGenerationValidator] Crimson cave socket {socketId} has the wrong habitat`, 3)
		end
	end
end

local function validateManifestCaves(
	manifest: WorldManifest,
	formationById: { [string]: FormationEntry },
	resourceSocketById: { [string]: FormationSocket }
): ({ [string]: CaveManifestEntry }, { [string]: CaveResourceSocket })
	local caveById: { [string]: CaveManifestEntry } = {}
	local caveSocketById: { [string]: CaveResourceSocket } = {}
	local caveCountByLevel: { [number]: number } = {}
	local operationCountByLevel: { [number]: number } = {}
	for index, cave in manifest.caves do
		local path = `manifest.caves[{index}]`
		local caveId = expectNonemptyString(cave.id, `{path}.id`)
		if caveById[caveId] ~= nil then
			error(`[MapGenerationValidator] Duplicate cave ID {caveId}`, 2)
		end
		expectNonemptyString(cave.kind, `{path}.kind`)
		local formation = formationById[cave.formationId]
		if formation == nil then
			error(`[MapGenerationValidator] Cave {caveId} references missing formation {cave.formationId}`, 2)
		end
		local revealLevel = expectRevealLevel(cave.revealLevel, `{path}.revealLevel`)
		if revealLevel ~= formation.revealLevel or cave.sectorId ~= formation.sectorId then
			error(`[MapGenerationValidator] Cave {caveId} does not match its host formation`, 2)
		end
		caveCountByLevel[revealLevel] = (caveCountByLevel[revealLevel] or 0) + 1
		local entrance = Vector2.new(
			expectFiniteNumber(cave.entranceX, `{path}.entranceX`),
			expectFiniteNumber(cave.entranceZ, `{path}.entranceZ`)
		)
		expectFiniteNumber(cave.entranceYawRadians, `{path}.entranceYawRadians`)
		local floorY = expectFiniteNumber(cave.floorY, `{path}.floorY`)
		if floorY <= TERRAIN.BOTTOM_Y or floorY >= TERRAIN.MAX_SURFACE_Y then
			error(`[MapGenerationValidator] Cave {caveId} floor is outside Terrain bounds`, 2)
		end
		if cave.navigationValidated ~= true then
			error(`[MapGenerationValidator] Cave {caveId} has not passed navigation validation`, 2)
		end
		if type(cave.operations) ~= "table" or #cave.operations == 0 then
			error(`[MapGenerationValidator] Cave {caveId} has no carve operations`, 2)
		end
		if #cave.operations > MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_CAVE then
			error(`[MapGenerationValidator] Cave {caveId} exceeds its carve-operation budget`, 2)
		end
		operationCountByLevel[revealLevel] = (operationCountByLevel[revealLevel] or 0) + #cave.operations
		for operationIndex, operation in cave.operations do
			local operationPath = `{path}.operations[{operationIndex}]`
			local operationKind = expectNonemptyString(operation.kind, `{operationPath}.kind`)
			if operationKind ~= "TunnelSegment" and operationKind ~= "Chamber" then
				error(`[MapGenerationValidator] Cave {caveId} has unsupported operation {operationKind}`, 2)
			end
			for _, coordinate in { "x", "y", "z", "yawRadians" } do
				expectFiniteNumber((operation :: any)[coordinate], `{operationPath}.{coordinate}`)
			end
			if typeof(operation.size) ~= "Vector3" then
				error(`[MapGenerationValidator] Cave {caveId} operation size must be a Vector3`, 2)
			end
			expectPositive(operation.size.X, `{operationPath}.size.X`)
			expectPositive(operation.size.Y, `{operationPath}.size.Y`)
			expectPositive(operation.size.Z, `{operationPath}.size.Z`)
		end
		local socketIds = expectStringArray(cave.resourceSocketIds, `{path}.resourceSocketIds`)
		if type(cave.resourceSockets) ~= "table" or #cave.resourceSockets == 0 then
			error(`[MapGenerationValidator] Cave {caveId} has no localized resource sockets`, 2)
		end
		local chamber = getCaveChamberOperation(cave)
		if chamber == nil then
			error(`[MapGenerationValidator] Cave {caveId} has no chamber carve operation`, 2)
		end
		if #socketIds ~= #cave.resourceSockets then
			error(`[MapGenerationValidator] Cave {caveId} resource socket index is incomplete`, 2)
		end
		for socketIndex, socket in cave.resourceSockets do
			local socketPath = `{path}.resourceSockets[{socketIndex}]`
			validateCaveResourceSocket(cave, socket, socketPath, chamber :: Types.CaveCarveOperation)
			if
				not WorldGeometry.IsRequiredContentPointWithinDomain(
					Vector2.new(socket.position.X, socket.position.Z),
					manifest.center,
					revealLevel
				)
				or not WorldGeometry.IsRequiredContentPointWithinDomain(
					Vector2.new(socket.standingPosition.X, socket.standingPosition.Z),
					manifest.center,
					revealLevel
				)
			then
				error(`[MapGenerationValidator] Cave resource socket {socket.id} leaves its required domain`, 2)
			end
			if socketIds[socketIndex] ~= socket.id then
				error(`[MapGenerationValidator] Cave {caveId} resource socket IDs do not mirror embedded sockets`, 2)
			end
			if caveSocketById[socket.id] ~= nil or resourceSocketById[socket.id] ~= nil then
				error(`[MapGenerationValidator] Duplicate world resource socket ID {socket.id}`, 2)
			end
			caveSocketById[socket.id] = socket
		end
		local distanceFromCenter = (entrance - manifest.center).Magnitude
		local band = WorldGeometry.GetRevealBand(revealLevel)
		if distanceFromCenter < band.innerRadius or distanceFromCenter > band.outerRadius then
			error(`[MapGenerationValidator] Cave {caveId} entrance is outside its reveal band`, 2)
		end
		local routeDistance, route = distanceToRaidRoutes(entrance, manifest.raidRoutes)
		if route ~= nil and routeDistance < route.widthStuds * 0.5 + MAP.SUBSURFACE.RAID_ROUTE_CLEARANCE_STUDS then
			error(`[MapGenerationValidator] Cave {caveId} entrance obstructs raid route {route.id}`, 2)
		end
		caveById[caveId] = cave
	end
	for _, requiredCaveId in { "Cave_DrillExcavation", "Cave_CrimsonChamber" } do
		if caveById[requiredCaveId] == nil then
			error(`[MapGenerationValidator] Manifest is missing required localized chamber {requiredCaveId}`, 2)
		end
	end
	for level = 1, MAX_LEVEL do
		if (caveCountByLevel[level] or 0) > MAP.SUBSURFACE.MAXIMUM_CAVES_PER_LEVEL then
			error(`[MapGenerationValidator] Reveal level {level} exceeds its localized-cave budget`, 2)
		end
		if (operationCountByLevel[level] or 0) > MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_LEVEL then
			error(`[MapGenerationValidator] Reveal level {level} exceeds its cave-operation budget`, 2)
		end
	end
	for _, poi in manifest.pois do
		if poi.caveId ~= nil and caveById[poi.caveId] == nil then
			error(`[MapGenerationValidator] POI {poi.instanceId} references missing cave {poi.caveId}`, 2)
		end
	end
	return caveById, caveSocketById
end

local function validateTerrainCompatibilityProjection(
	manifest: WorldManifest,
	formationById: { [string]: FormationEntry }
)
	if #manifest.terrainFeatures ~= #manifest.formations then
		error("[MapGenerationValidator] Legacy terrain-feature projection must cover every V3 formation", 2)
	end
	local projectedFormationIds: { [string]: boolean } = {}
	local featureIds: { [string]: boolean } = {}
	for index, feature in manifest.terrainFeatures do
		local path = `manifest.terrainFeatures[{index}]`
		local featureId = expectNonemptyString(feature.id, `{path}.id`)
		if featureIds[featureId] then
			error(`[MapGenerationValidator] Duplicate compatibility Terrain feature {featureId}`, 2)
		end
		featureIds[featureId] = true
		local formationId = expectNonemptyString(feature.formationId, `{path}.formationId`)
		local formation = formationById[formationId]
		if formation == nil or projectedFormationIds[formationId] then
			error(`[MapGenerationValidator] Terrain feature {featureId} has an invalid formation projection`, 2)
		end
		projectedFormationIds[formationId] = true
		if feature.revealLevel ~= formation.revealLevel or feature.sectorId ~= formation.sectorId then
			error(`[MapGenerationValidator] Terrain feature {featureId} metadata does not match its formation`, 2)
		end
		for _, key in { "x", "z", "radius", "length", "width", "magnitude", "rimHeight", "yawRadians" } do
			expectFiniteNumber((feature :: any)[key], `{path}.{key}`)
		end
	end
end

local function validateLegacyOreRegionManifest(manifest: WorldManifest)
	if #manifest.oreRegions ~= #MAP.ORE_REGIONS then
		error("[MapGenerationValidator] Legacy ore-region projection does not match compatibility config", 2)
	end
	local configById: { [string]: any } = {}
	for _, definition in MAP.ORE_REGIONS do
		configById[definition.id] = definition
	end
	local seenIds: { [string]: boolean } = {}
	for index, region in manifest.oreRegions do
		local path = `manifest.oreRegions[{index}]`
		local regionId = expectNonemptyString(region.id, `{path}.id`)
		local definition = configById[regionId]
		if definition == nil or seenIds[regionId] then
			error(`[MapGenerationValidator] Invalid or duplicate legacy ore region {regionId}`, 2)
		end
		seenIds[regionId] = true
		if region.regionType ~= definition.regionType or region.requiredLevel ~= definition.requiredLevel then
			error(`[MapGenerationValidator] Legacy ore region {regionId} does not match compatibility config`, 2)
		end
		for _, key in { "x", "z", "yawRadians" } do
			expectFiniteNumber((region :: any)[key], `{path}.{key}`)
		end
		if typeof(region.size) ~= "Vector3" or region.size ~= definition.size then
			error(`[MapGenerationValidator] Legacy ore region {regionId} size is inconsistent`, 2)
		end
	end
end

local function validateResourceDemand(
	manifest: WorldManifest,
	guaranteedYieldByResource: { [string]: number },
	bonusYieldByResource: { [string]: number }
)
	local demand: any = expectTable(manifest.resourceDemand, "manifest.resourceDemand")
	if demand.partySize ~= manifest.partySize or demand.partySizeTier ~= manifest.partySizeTier then
		error("[MapGenerationValidator] Resource demand summary does not match manifest party size", 2)
	end
	expectNonnegative(demand.sharedFuelRawDemand, "manifest.resourceDemand.sharedFuelRawDemand")
	expectNonnegative(demand.targetFuelRawYield, "manifest.resourceDemand.targetFuelRawYield")
	if demand.targetFuelRawYield < demand.sharedFuelRawDemand then
		error("[MapGenerationValidator] Resource demand target cannot cover shared generator fuel", 2)
	end
	for key, value in expectTable(demand.perPlayerRecipeDemand, "manifest.resourceDemand.perPlayerRecipeDemand") do
		expectNonemptyString(key, "manifest.resourceDemand.perPlayerRecipeDemand key")
		expectNonnegative(value, `manifest.resourceDemand.perPlayerRecipeDemand.{key}`)
	end
	local guaranteedTargets =
		expectTable(demand.guaranteedYieldByResource, "manifest.resourceDemand.guaranteedYieldByResource")
	local bonusTargets = expectTable(demand.bonusYieldByResource, "manifest.resourceDemand.bonusYieldByResource")
	for _, resourceId in REQUIRED_RESOURCE_IDS do
		local guaranteedTarget = guaranteedTargets[resourceId] or 0
		local bonusTarget = bonusTargets[resourceId] or 0
		expectNonnegative(guaranteedTarget, `manifest.resourceDemand.guaranteedYieldByResource.{resourceId}`)
		expectNonnegative(bonusTarget, `manifest.resourceDemand.bonusYieldByResource.{resourceId}`)
		if (guaranteedYieldByResource[resourceId] or 0) + EPSILON < guaranteedTarget then
			error(`[MapGenerationValidator] Guaranteed {resourceId} yield is below its demand target`, 2)
		end
		if (bonusYieldByResource[resourceId] or 0) + EPSILON < bonusTarget then
			error(`[MapGenerationValidator] Bonus {resourceId} yield is below its demand target`, 2)
		end
	end
end

local function validateOpeningCoalSupply(manifest: WorldManifest): number
	local config = GameConfig.BRACELET_ONBOARDING
	local openingUnits = 0
	for _, resource in manifest.resources do
		if resource.openingCoal ~= true then
			continue
		end
		local radius = (Vector2.new(resource.x, resource.z) - manifest.center).Magnitude
		if
			resource.resourceType ~= "Coal"
			or resource.guaranteed ~= true
			or resource.revealLevel ~= 1
			or resource.placementMode ~= "Surface"
			or radius > config.SUPPLY_MAX_RADIUS_STUDS + EPSILON
		then
			error(`[MapGenerationValidator] Opening Coal {resource.id} is not accessible near camp`, 2)
		end
		openingUnits += resource.yieldUnits
	end
	if openingUnits * config.SUPPLY_PROCESSED_COAL_PER_UNIT < manifest.partySize * config.COAL_COST then
		error("[MapGenerationValidator] Opening Coal cannot fund the original crew's bracelets", 2)
	end
	return openingUnits
end

local function validateManifestResources(
	manifest: WorldManifest,
	formationById: { [string]: FormationEntry },
	sectorIndexById: { [string]: number },
	poiByInstanceId: { [string]: POIManifestEntry },
	caveById: { [string]: CaveManifestEntry },
	caveSocketById: { [string]: CaveResourceSocket }
): ({ [string]: number }, { [string]: number }, AllocationReport)
	if #manifest.resources == 0 then
		error("[MapGenerationValidator] Manifest contains no formation-derived resources", 2)
	end
	local resourceById: { [string]: ResourceEntry } = {}
	local entriesByResource: { [string]: { ResourceEntry } } = {}
	local guaranteedYieldByResource: { [string]: number } = {}
	local reachableGuaranteedYieldByResource: { [string]: number } = {}
	local bonusYieldByResource: { [string]: number } = {}
	local guaranteedYieldByResourceAndSector: { [string]: { [string]: number } } = {}
	local entriesByLevelAndResource: { [number]: { [string]: number } } = {}
	local earlyTraceCountByLevel: { [number]: number } = {}
	local bonusCountByLevel: { [number]: number } = {}
	local maximumGuaranteedRadiusByLevel: { [number]: number } = {}
	for level = 1, MAX_LEVEL do
		maximumGuaranteedRadiusByLevel[level] = WorldGeometry.GetMaximumRequiredContentRadius(level)
	end

	for index, resource in manifest.resources do
		local path = `manifest.resources[{index}]`
		local entryId = expectNonemptyString(resource.id, `{path}.id`)
		if resourceById[entryId] ~= nil then
			error(`[MapGenerationValidator] Duplicate resource entry ID {entryId}`, 2)
		end
		local resourceType = expectNonemptyString(resource.resourceType, `{path}.resourceType`)
		local resourceDefinition = RESOURCES.DEFINITIONS[resourceType]
		if type(resourceDefinition) ~= "table" then
			error(`[MapGenerationValidator] Resource entry {entryId} has unknown type {resourceType}`, 2)
		end
		local depositClass = expectNonemptyString(resource.depositClass, `{path}.depositClass`)
		local classDefinition = RESOURCES.DEPOSIT_CLASSES[depositClass]
		if type(classDefinition) ~= "table" then
			error(`[MapGenerationValidator] Resource entry {entryId} has unknown deposit class {depositClass}`, 2)
		end
		if
			resource.yieldMultiplier ~= classDefinition.integerRewardMultiplier
			or resource.yieldUnits ~= classDefinition.integerRewardMultiplier
		then
			error(`[MapGenerationValidator] Resource entry {entryId} has an invalid class yield multiplier`, 2)
		end
		expectPositiveInteger(resource.yieldUnits, `{path}.yieldUnits`)
		expectBoolean(resource.guaranteed, `{path}.guaranteed`)
		if resource.openingCoal ~= nil then
			expectBoolean(resource.openingCoal, `{path}.openingCoal`)
		end
		local revealLevel = expectRevealLevel(resource.revealLevel, `{path}.revealLevel`)
		local levelsEarly = resourceDefinition.firstReliableLevel - revealLevel
		if levelsEarly > 0 then
			if
				RESOURCES.TRACE_POLICY.ENABLED ~= true
				or resource.guaranteed
				or levelsEarly > RESOURCES.TRACE_POLICY.MAXIMUM_LEVELS_EARLY
				or depositClass ~= RESOURCES.TRACE_POLICY.DEPOSIT_CLASS
				or resource.yieldUnits > RESOURCES.TRACE_POLICY.MAXIMUM_YIELD_UNITS
			then
				error(`[MapGenerationValidator] Resource entry {entryId} violates the early-trace policy`, 2)
			end
			earlyTraceCountByLevel[revealLevel] = (earlyTraceCountByLevel[revealLevel] or 0) + 1
		end
		local formationId = expectNonemptyString(resource.formationId, `{path}.formationId`)
		local formation = formationById[formationId]
		if formation == nil then
			error(`[MapGenerationValidator] Resource entry {entryId} references missing formation {formationId}`, 2)
		end
		if resource.revealLevel ~= formation.revealLevel or resource.sectorId ~= formation.sectorId then
			error(`[MapGenerationValidator] Resource entry {entryId} does not match its formation metadata`, 2)
		end
		if sectorIndexById[resource.sectorId] == nil then
			error(`[MapGenerationValidator] Resource entry {entryId} references unknown sector {resource.sectorId}`, 2)
		end
		local allowedHabitat = table.find(resourceDefinition.primaryHabitats, resource.habitat) ~= nil
			or table.find(resourceDefinition.secondaryHabitats, resource.habitat) ~= nil
		if not allowedHabitat then
			error(`[MapGenerationValidator] Resource entry {entryId} uses invalid habitat {resource.habitat}`, 2)
		end
		local placementMode = expectNonemptyString(resource.placementMode, `{path}.placementMode`)
		local sourceSocketId = expectNonemptyString(resource.sourceSocketId, `{path}.sourceSocketId`)
		if placementMode == "Surface" then
			if resource.caveId ~= nil or resource.y ~= nil or resource.normal ~= nil then
				error(`[MapGenerationValidator] Surface resource {entryId} carries chamber placement metadata`, 2)
			end
			local formationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
			if not table.find(formationDefinition.habitats, resource.habitat) then
				error(`[MapGenerationValidator] Resource entry {entryId} habitat is not published by its formation`, 2)
			end
			local sourceSocket: FormationSocket? = nil
			for _, socket in formation.resourceSockets do
				if
					socket.id == sourceSocketId
					and socket.habitat == resource.habitat
					and math.abs(socket.x - resource.x) <= EPSILON
					and math.abs(socket.z - resource.z) <= EPSILON
					and math.abs(socket.yawRadians - resource.yawRadians) <= EPSILON
				then
					sourceSocket = socket
					break
				end
			end
			if sourceSocket == nil then
				error(`[MapGenerationValidator] Resource entry {entryId} is not derived from its formation socket`, 2)
			end
			local targetedResourceType = (sourceSocket :: FormationSocket).targetResourceType
			if targetedResourceType ~= nil and targetedResourceType ~= resourceType then
				error(
					`[MapGenerationValidator] Resource entry {entryId} claims socket {sourceSocketId} targeted to {targetedResourceType}`,
					2
				)
			end
		elseif placementMode == "Chamber" then
			local caveId = expectNonemptyString(resource.caveId, `{path}.caveId`)
			local cave = caveById[caveId]
			local socket = caveSocketById[sourceSocketId]
			if cave == nil or socket == nil or not table.find(cave.resourceSocketIds, sourceSocketId) then
				error(`[MapGenerationValidator] Chamber resource {entryId} references an invalid cave socket`, 2)
			end
			if
				cave.formationId ~= formationId
				or cave.revealLevel ~= revealLevel
				or cave.sectorId ~= resource.sectorId
				or socket.resourceType ~= resourceType
				or socket.habitat ~= resource.habitat
			then
				error(`[MapGenerationValidator] Chamber resource {entryId} does not match its cave socket metadata`, 2)
			end
			local y = expectFiniteNumber(resource.y, `{path}.y`)
			local normal = validateVector3(resource.normal, `{path}.normal`)
			if
				math.abs(resource.x - socket.position.X) > EPSILON
				or math.abs(y - socket.position.Y) > EPSILON
				or math.abs(resource.z - socket.position.Z) > EPSILON
				or (normal - socket.normal).Magnitude > EPSILON
				or math.abs(resource.yawRadians - socket.yawRadians) > EPSILON
			then
				error(`[MapGenerationValidator] Chamber resource {entryId} drifted from its authored socket`, 2)
			end
		else
			error(`[MapGenerationValidator] Resource entry {entryId} has unsupported placement mode {placementMode}`, 2)
		end
		local point =
			Vector2.new(expectFiniteNumber(resource.x, `{path}.x`), expectFiniteNumber(resource.z, `{path}.z`))
		expectFiniteNumber(resource.yawRadians, `{path}.yawRadians`)
		expectNonnegative(resource.slopeDegrees, `{path}.slopeDegrees`)
		if resource.slopeDegrees > RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES then
			error(`[MapGenerationValidator] Resource entry {entryId} exceeds its accessibility slope`, 2)
		end
		if resource.standingRadiusStuds < RESOURCES.ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS then
			error(`[MapGenerationValidator] Resource entry {entryId} lacks required standing room`, 2)
		end
		local distanceFromCenter = (point - manifest.center).Magnitude
		local band = WorldGeometry.GetRevealBand(revealLevel)
		if distanceFromCenter < band.innerRadius or distanceFromCenter > band.outerRadius then
			error(`[MapGenerationValidator] Resource entry {entryId} lies outside its reveal band`, 2)
		end
		if distanceFromCenter < RESOURCES.ACCESSIBILITY.CAMP_CLEARANCE_STUDS then
			error(`[MapGenerationValidator] Resource entry {entryId} violates camp clearance`, 2)
		end
		if placementMode == "Surface" then
			local routeDistance, route = distanceToRaidRoutes(point, manifest.raidRoutes)
			if
				route ~= nil
				and routeDistance < route.widthStuds * 0.5 + RESOURCES.ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS
			then
				error(`[MapGenerationValidator] Resource entry {entryId} obstructs raid route {route.id}`, 2)
			end
		end
		for _, poi in poiByInstanceId do
			if placementMode == "Chamber" and poi.caveId == resource.caveId then
				continue
			end
			local poiDistance = (point - Vector2.new(poi.x, poi.z)).Magnitude
			if poiDistance < poi.footprintRadius + RESOURCES.ACCESSIBILITY.POI_CLEARANCE_STUDS then
				error(`[MapGenerationValidator] Resource entry {entryId} violates POI {poi.instanceId} clearance`, 2)
			end
		end

		local byType = entriesByResource[resourceType]
		if byType == nil then
			byType = {}
			entriesByResource[resourceType] = byType
		end
		table.insert(byType, resource)
		local byResourceAtLevel = entriesByLevelAndResource[revealLevel]
		if byResourceAtLevel == nil then
			byResourceAtLevel = {}
			entriesByLevelAndResource[revealLevel] = byResourceAtLevel
		end
		byResourceAtLevel[resourceType] = (byResourceAtLevel[resourceType] or 0) + 1
		if resource.guaranteed then
			guaranteedYieldByResource[resourceType] = (guaranteedYieldByResource[resourceType] or 0)
				+ resource.yieldUnits
			if
				resource.openingCoal ~= true
				and distanceFromCenter <= maximumGuaranteedRadiusByLevel[revealLevel] + EPSILON
			then
				reachableGuaranteedYieldByResource[resourceType] = (
					reachableGuaranteedYieldByResource[resourceType] or 0
				) + resource.yieldUnits
			end
			local bySector = guaranteedYieldByResourceAndSector[resourceType]
			if bySector == nil then
				bySector = {}
				guaranteedYieldByResourceAndSector[resourceType] = bySector
			end
			bySector[resource.sectorId] = (bySector[resource.sectorId] or 0) + resource.yieldUnits
		else
			bonusYieldByResource[resourceType] = (bonusYieldByResource[resourceType] or 0) + resource.yieldUnits
			bonusCountByLevel[revealLevel] = (bonusCountByLevel[revealLevel] or 0) + 1
		end
		resourceById[entryId] = resource
	end

	for level, count in earlyTraceCountByLevel do
		if count > RESOURCES.TRACE_POLICY.MAXIMUM_DEPOSITS_PER_LEVEL then
			error(`[MapGenerationValidator] Reveal level {level} contains too many early-trace deposits`, 2)
		end
	end
	for level = 1, MAX_LEVEL do
		if (bonusCountByLevel[level] or 0) < RESOURCES.BONUS_DEPOSIT_COUNT_BY_LEVEL[level] then
			error(`[MapGenerationValidator] Reveal level {level} is below its configured bonus-deposit count`, 2)
		end
	end
	for _, resourceId in REQUIRED_RESOURCE_IDS do
		local entries: { ResourceEntry } = entriesByResource[resourceId] or {}
		local guaranteedCount = 0
		for _, entry in entries do
			if entry.guaranteed then
				guaranteedCount += 1
			end
		end
		if guaranteedCount < RESOURCES.ALLOCATION.MINIMUM_INDEPENDENT_DEPOSITS then
			error(`[MapGenerationValidator] Resource {resourceId} lacks independent guaranteed deposits`, 2)
		end
		local guaranteedYield = guaranteedYieldByResource[resourceId] or 0
		if guaranteedYield < RESOURCES.NON_ECONOMIC_CONTENT_FLOORS[resourceId] then
			error(`[MapGenerationValidator] Resource {resourceId} is below its guaranteed content floor`, 2)
		end
		local demandTarget = manifest.resourceDemand.guaranteedYieldByResource[resourceId] or 0
		if (reachableGuaranteedYieldByResource[resourceId] or 0) + EPSILON < demandTarget then
			error(`[MapGenerationValidator] Resource {resourceId} lacks oxygen-safe guaranteed yield`, 2)
		end
		local bySector: { [string]: number } = guaranteedYieldByResourceAndSector[resourceId] or {}
		local sectorCount = 0
		for _, sectorYield in bySector do
			sectorCount += 1
			if sectorYield / guaranteedYield > RESOURCES.ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON then
				error(`[MapGenerationValidator] Resource {resourceId} exceeds the guaranteed sector-share cap`, 2)
			end
		end
		if sectorCount < math.min(RESOURCES.ALLOCATION.MINIMUM_DISTINCT_SECTORS, #manifest.sectors) then
			error(`[MapGenerationValidator] Resource {resourceId} is not distributed across enough sectors`, 2)
		end
		local firstReliableLevel = RESOURCES.DEFINITIONS[resourceId].firstReliableLevel
		if ((entriesByLevelAndResource[firstReliableLevel] or {})[resourceId] or 0) == 0 then
			error(
				`[MapGenerationValidator] Resource {resourceId} has no introduction deposit at its reliable reveal`,
				2
			)
		end
	end
	for level = 2, MAX_LEVEL do
		local regionId = REGIONS.BY_LEVEL[level]
		for _, resourceId in REGIONS.DEFINITIONS[regionId].continuingResources do
			if ((entriesByLevelAndResource[level] or {})[resourceId] or 0) == 0 then
				error(`[MapGenerationValidator] Reveal level {level} does not continue older resource {resourceId}`, 2)
			end
		end
	end

	for firstIndex = 1, #manifest.resources - 1 do
		local first = manifest.resources[firstIndex]
		for secondIndex = firstIndex + 1, #manifest.resources do
			local second = manifest.resources[secondIndex]
			local distance = math.huge
			if first.placementMode == "Surface" and second.placementMode == "Surface" then
				distance = (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude
			elseif
				first.placementMode == "Chamber"
				and second.placementMode == "Chamber"
				and first.caveId == second.caveId
				and first.y ~= nil
				and second.y ~= nil
			then
				distance = (Vector3.new(first.x, first.y, first.z) - Vector3.new(second.x, second.y, second.z)).Magnitude
			end
			if distance + EPSILON < RESOURCES.ACCESSIBILITY.MINIMUM_DEPOSIT_SPACING_STUDS then
				error(`[MapGenerationValidator] Resource entries {first.id} and {second.id} violate deposit spacing`, 2)
			end
		end
	end

	local crimsonEntries: { ResourceEntry } = entriesByResource.Crimsonite or {}
	local primarySites: { ResourceEntry } = {}
	local backupSites: { ResourceEntry } = {}
	local independentSites: { [string]: boolean } = {}
	for _, entry in crimsonEntries do
		if
			entry.guaranteed
			and (Vector2.new(entry.x, entry.z) - manifest.center).Magnitude
				<= maximumGuaranteedRadiusByLevel[entry.revealLevel] + EPSILON
		then
			independentSites[`{entry.formationId}:{entry.sectorId}`] = true
			if entry.habitat == RESOURCES.CRIMSONITE.PRIMARY_HABITAT and entry.formationId == "CrimsonAnomaly" then
				table.insert(primarySites, entry)
			elseif entry.habitat == RESOURCES.CRIMSONITE.BACKUP_HABITAT and entry.formationId ~= "CrimsonAnomaly" then
				table.insert(backupSites, entry)
			end
		end
	end
	local independentSiteCount = 0
	for _ in independentSites do
		independentSiteCount += 1
	end
	if
		#primarySites < RESOURCES.CRIMSONITE.PRIMARY_ANOMALY_SITE_COUNT
		or #backupSites < RESOURCES.CRIMSONITE.BACKUP_SITE_COUNT
		or independentSiteCount < RESOURCES.CRIMSONITE.MINIMUM_INDEPENDENT_SITES
	then
		error("[MapGenerationValidator] Crimsonite primary and backup access sites are incomplete", 2)
	end
	local hasSeparatedBackup = false
	for _, primary in primarySites do
		for _, backup in backupSites do
			local firstIndex = sectorIndexById[primary.sectorId]
			local secondIndex = sectorIndexById[backup.sectorId]
			local directDistance = math.abs(firstIndex - secondIndex)
			local cyclicDistance = math.min(directDistance, #manifest.sectors - directDistance)
			if cyclicDistance >= RESOURCES.CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION then
				hasSeparatedBackup = true
				break
			end
		end
	end
	if not hasSeparatedBackup then
		error("[MapGenerationValidator] Crimsonite backup site is not sector-independent", 2)
	end

	local openingCoalUnits = validateOpeningCoalSupply(manifest)
	-- Opening deposits are additional supply; they cannot hide a shortfall in the
	-- ordinary material and generator budget already allocated for the run.
	local progressionYieldByResource = table.clone(guaranteedYieldByResource)
	progressionYieldByResource.Coal = (progressionYieldByResource.Coal or 0) - openingCoalUnits
	validateResourceDemand(manifest, progressionYieldByResource, bonusYieldByResource)
	local allocatorValidation: any = ResourceAllocator.Validate(manifest.resources, {
		worldSeed = manifest.worldSeed,
		partySize = manifest.partySize,
		center = manifest.center,
		gameConfigLike = GameConfig,
		demandModel = manifest.resourceDemand,
		formations = manifest.formations,
		raidRoutes = manifest.raidRoutes,
		pois = manifest.pois,
		maximumGuaranteedRadiusByLevel = maximumGuaranteedRadiusByLevel,
	})
	if type(allocatorValidation) ~= "table" or allocatorValidation.valid ~= true then
		local messages: { string } = {}
		if type(allocatorValidation) == "table" and type(allocatorValidation.issues) == "table" then
			for _, issue in allocatorValidation.issues do
				table.insert(messages, `{tostring(issue.code)}: {tostring(issue.message)}`)
			end
		end
		error(
			`[MapGenerationValidator] Resource allocator rejected manifest: {if #messages > 0
				then table.concat(messages, "; ")
				else "unknown validation failure"}`,
			2
		)
	end
	if allocatorValidation.softlockFree ~= true then
		error("[MapGenerationValidator] Resource allocator could not prove progression softlock-free", 2)
	end
	local allocatorReport: AllocationReport =
		expectTable(allocatorValidation.report, "resource allocator validation report") :: any
	return guaranteedYieldByResource, bonusYieldByResource, allocatorReport
end

local function terrainStampInfluenceRadius(familyDefinition: any, placement: Types.DecorationPlacement): number
	local terrainStamp = familyDefinition.terrainStamp
	if type(terrainStamp) ~= "table" then
		return 0
	end
	local templateName = familyDefinition.templateNames[placement.variantIndex]
	local profile = terrainStamp.profilesByTemplate[templateName]
	if type(profile) ~= "table" then
		error(`[MapGenerationValidator] Terrain-stamp variant {placement.variantIndex} has no profile`, 2)
	end
	return profile.radiusStuds * placement.scale * (1 + profile.rimBlendRatio)
end

local function maximumDecorInfluenceRadius(familyId: string, familyDefinition: any): number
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

local function getDefaultRockAssemblyType(formation: FormationEntry): string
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

local function getRequiredDecorPlacementCount(
	formation: FormationEntry,
	familyId: string,
	familyDefinition: any
): number
	if DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] == nil then
		return familyDefinition.cluster.minimumCount
	end
	return math.max(
		familyDefinition.cluster.minimumCount,
		getAssemblyRequiredCoreCount(getDefaultRockAssemblyType(formation))
	)
end

local function areRequiredCorePointsSeparated(
	firstPoint: Vector2,
	firstCategoryId: string,
	secondPoint: Vector2,
	secondCategoryId: string
): boolean
	local firstCategory = DECOR.ROCK_ASSETS.CATEGORIES[firstCategoryId]
	local secondCategory = DECOR.ROCK_ASSETS.CATEGORIES[secondCategoryId]
	local ratio = DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_MINIMUM_SEPARATION_RATIO
	local minimumDistance = ratio
		* (firstCategory.maximumPlacementFootprintRadiusStuds + secondCategory.maximumPlacementFootprintRadiusStuds)
	return (firstPoint - secondPoint).Magnitude + EPSILON >= minimumDistance
end

local function isRequiredCorePlacement(placement: Types.DecorationPlacement, ordinal: number): boolean
	local assemblyType = placement.assemblyType
	if assemblyType == "SightlineFormation" then
		return DECOR.ROCK_ASSETS.ASSEMBLIES.REQUIRED_CORE_ROLES.SightlineFormation[placement.assemblyRole] == true
	end
	local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
	return type(recipe) == "table" and type(recipe[ordinal]) == "table" and recipe[ordinal].requiredCore == true
end

local function exactDecorInfluenceRadius(
	formation: FormationEntry,
	familyId: string,
	familyDefinition: any,
	ordinal: number
): number
	if DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] ~= nil then
		local assemblyType = getDefaultRockAssemblyType(formation)
		local recipeEntry = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType][ordinal]
		if type(recipeEntry) ~= "table" or type(recipeEntry.category) ~= "string" then
			error(`[MapGenerationValidator] Rock assembly {assemblyType} has no explicit recipe entry {ordinal}`, 2)
		end
		return DECOR.ROCK_ASSETS.CATEGORIES[recipeEntry.category].maximumPlacementFootprintRadiusStuds
	end
	return maximumDecorInfluenceRadius(familyId, familyDefinition)
end

type DecorResourceBlocker = {
	x: number,
	z: number,
}

local function buildMaximumPartyDecorBlockers(manifest: WorldManifest): { [string]: DecorResourceBlocker }
	local maximumGuaranteedRadiusByLevel: { [number]: number } = {}
	for level = 1, MAX_LEVEL do
		maximumGuaranteedRadiusByLevel[level] = WorldGeometry.GetMaximumRequiredContentRadius(level)
	end
	-- Formation sockets already carry the base-terrain slope sampled by the
	-- builder. Re-running the deterministic allocator without a sampler therefore
	-- reproduces its max-party source-socket selection without introducing a
	-- decoration-stamp dependency into manifest-only validation.
	local allocation = ResourceAllocator.Allocate({
		worldSeed = manifest.worldSeed,
		partySize = RESOURCES.ALLOCATION.MAX_PARTY_SIZE,
		center = manifest.center,
		gameConfigLike = GameConfig,
		formations = manifest.formations,
		raidRoutes = manifest.raidRoutes,
		pois = manifest.pois,
		maximumGuaranteedRadiusByLevel = maximumGuaranteedRadiusByLevel,
	})
	if not allocation.validation.valid then
		error("[MapGenerationValidator] Maximum-party decor blocker allocation is invalid", 2)
	end

	local blockers: { [string]: DecorResourceBlocker } = {}
	for _, resource in allocation.resources do
		blockers[resource.sourceSocketId] = {
			x = resource.x,
			z = resource.z,
		}
	end
	for _, formation in manifest.formations do
		for _, socket in formation.resourceSockets do
			if socket.targetResourceType ~= nil then
				blockers[socket.id] = {
					x = socket.x,
					z = socket.z,
				}
			end
		end
	end
	return blockers
end

local function validateSurfaceDecorOmissionCertificate(
	manifest: WorldManifest,
	formation: FormationEntry,
	poiByInstanceId: { [string]: POIManifestEntry },
	maximumPartyDecorBlockers: { [string]: DecorResourceBlocker }
)
	local omission = formation.surfaceDecorOmission
	if omission == nil or omission.reason ~= "ResourceClearanceOccluded" then
		return
	end
	local familyId =
		expectNonemptyString(omission.witnessFamily, `formation {formation.id} surface-decor witness family`)
	local familyDefinition = DECOR.FAMILIES[familyId]
	local clusterDefinition = familyDefinition.cluster
	local placements =
		expectTable(omission.witnessPlacements, `formation {formation.id} surface-decor witness placements`)
	local expectedCount = getRequiredDecorPlacementCount(formation, familyId, familyDefinition)
	if #placements ~= expectedCount then
		error(
			`[MapGenerationValidator] Surface-decor omission formation {formation.id} must certify exactly {expectedCount} witness placements`,
			2
		)
	end
	for key in placements do
		if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > expectedCount then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} has a non-array witness placement key`,
				2
			)
		end
	end

	local band = WorldGeometry.GetRevealBand(formation.revealLevel)
	local blockerSourceSocketId = expectNonemptyString(
		omission.witnessBlockerSourceSocketId,
		`formation {formation.id} surface-decor witness blocker source socket ID`
	)
	local blocker = maximumPartyDecorBlockers[blockerSourceSocketId]
	if blocker == nil then
		error(
			`[MapGenerationValidator] Surface-decor omission formation {formation.id} has no allocated or protected resource blocker`,
			2
		)
	end
	local blockerIntersectsWitness = false
	for placementIndex = 1, expectedCount do
		local influenceRadius = exactDecorInfluenceRadius(formation, familyId, familyDefinition, placementIndex)
		local placement: any =
			expectTable(placements[placementIndex], `surface-decor witness placement {placementIndex}`)
		if placement.placementMode ~= "Surface" or placement.y ~= nil or placement.normal ~= nil then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} has a non-surface witness placement`,
				2
			)
		end
		local point = Vector2.new(
			expectFiniteNumber(placement.x, `surface-decor witness placement {placementIndex}.x`),
			expectFiniteNumber(placement.z, `surface-decor witness placement {placementIndex}.z`)
		)
		if placementIndex == 1 and not FormationGeometry.IsPointWithinDecorAnchorDomain(formation, point) then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness root lies outside its decor-anchor domain`,
				2
			)
		end
		expectFiniteNumber(placement.yawRadians, `surface-decor witness placement {placementIndex}.yawRadians`)
		local scale = expectFiniteNumber(placement.scale, `surface-decor witness placement {placementIndex}.scale`)
		if scale < clusterDefinition.scale.minimum or scale > clusterDefinition.scale.maximum then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness scale is outside its family range`,
				2
			)
		end
		expectPositiveInteger(placement.variantIndex, `surface-decor witness placement {placementIndex}.variantIndex`)
		if placement.variantIndex > #familyDefinition.templateNames then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness references a missing variant`,
				2
			)
		end

		local distanceFromCenter = (point - manifest.center).Magnitude
		if
			distanceFromCenter - influenceRadius < band.innerRadius
			or distanceFromCenter + influenceRadius > band.outerRadius
		then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness lies outside its reveal band`,
				2
			)
		end
		if
			distanceFromCenter
			< TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + DECOR.PLACEMENT.CAMP_PATH_CLEARANCE_STUDS + influenceRadius
		then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness intrudes into the camp reserve`,
				2
			)
		end
		local routeDistance, route = distanceToRaidRoutes(point, manifest.raidRoutes)
		if
			route ~= nil
			and routeDistance
				< route.widthStuds * 0.5 + DECOR.PLACEMENT.ROUTE_CORE_CLEARANCE_STUDS + influenceRadius
		then
			error(
				`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness obstructs raid route {route.id}`,
				2
			)
		end
		local isTerrainStamp = type(familyDefinition.terrainStamp) == "table"
		for _, poi in poiByInstanceId do
			local violatesClearance = if isTerrainStamp
				then not TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(poi, point, influenceRadius)
				else (point - Vector2.new(poi.x, poi.z)).Magnitude
					< poi.footprintRadius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS + influenceRadius
			if violatesClearance then
				error(
					`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness violates POI {poi.instanceId} clearance`,
					2
				)
			end
		end
		for priorIndex = 1, placementIndex - 1 do
			local prior = placements[priorIndex]
			if (point - Vector2.new(prior.x, prior.z)).Magnitude + EPSILON < clusterDefinition.minimumSpacingStuds then
				error(
					`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness placements violate family spacing`,
					2
				)
			end
			if DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] ~= nil then
				local assemblyType = getDefaultRockAssemblyType(formation)
				local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
				local entry = recipe[placementIndex]
				local priorEntry = recipe[priorIndex]
				if
					entry.requiredCore == true
					and priorEntry.requiredCore == true
					and not areRequiredCorePointsSeparated(
						point,
						entry.category,
						Vector2.new(prior.x, prior.z),
						priorEntry.category
					)
				then
					error(
						`[MapGenerationValidator] Surface-decor omission formation {formation.id} required-core witness is too tightly intersecting`,
						2
					)
				end
			end
		end

		local resourceClearance = DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS + influenceRadius
		if (point - Vector2.new((blocker :: DecorResourceBlocker).x, blocker.z)).Magnitude < resourceClearance then
			blockerIntersectsWitness = true
		end
	end
	if not blockerIntersectsWitness then
		error(
			`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness placements are not blocked by its certified resource source socket`,
			2
		)
	end
end

local function areSurfaceDecorOmissionsWithinTarget(surfaceDecorOmissionCount: number, formationCount: number): boolean
	return surfaceDecorOmissionCount <= DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT
		and surfaceDecorOmissionCount / formationCount
			<= DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO + EPSILON
end

local function validateManifestDecor(
	manifest: WorldManifest,
	formationById: { [string]: FormationEntry },
	poiByInstanceId: { [string]: POIManifestEntry },
	caveById: { [string]: CaveManifestEntry }
): DecorValidationSummary
	local clusterIds: { [string]: boolean } = {}
	local estimatedPartsByFamily: { [string]: number } = {}
	local decorationInstanceCount = 0
	local estimatedPartCount = 0
	local terrainStampCount = 0
	local terrainStampCountByFamily: { [string]: number } = {}
	local importedRockInstanceCount = 0
	local estimatedImportedRockPartCount = 0
	local surfaceClusterCountByFormationId: { [string]: number } = {}
	local surfacePlacementCountByFormationId: { [string]: number } = {}
	local surfaceClusterCountByLevel: { [number]: number } = {}
	local assemblyCountByType: { [string]: number } = {}
	local sightlineClusterCount = 0
	local formationTallPlacementCount = 0
	local depositClearanceStuds =
		math.max(DECOR.PLACEMENT.DEPOSIT_CLEARANCE_STUDS, RESOURCES.ACCESSIBILITY.DECOR_CLEARANCE_STUDS)
	local maximumPartyDecorBlockers: { [string]: DecorResourceBlocker }? = nil
	for index, cluster in manifest.decorationClusters do
		local path = `manifest.decorationClusters[{index}]`
		local clusterId = expectNonemptyString(cluster.id, `{path}.id`)
		if clusterIds[clusterId] then
			error(`[MapGenerationValidator] Duplicate decoration cluster ID {clusterId}`, 2)
		end
		clusterIds[clusterId] = true
		local familyId = expectNonemptyString(cluster.assetFamily, `{path}.assetFamily`)
		local familyDefinition = DECOR.FAMILIES[familyId]
		if type(familyDefinition) ~= "table" then
			error(`[MapGenerationValidator] Decoration cluster {clusterId} uses unknown family {familyId}`, 2)
		end
		if cluster.collisionClass ~= familyDefinition.collisionClass then
			error(`[MapGenerationValidator] Decoration cluster {clusterId} has an invalid collision class`, 2)
		end
		local revealLevel = expectRevealLevel(cluster.revealLevel, `{path}.revealLevel`)
		local cave: CaveManifestEntry? = nil
		if cluster.caveId ~= nil then
			cave = caveById[cluster.caveId]
			if cave == nil then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} references missing cave`, 2)
			end
			if
				cave.revealLevel ~= revealLevel
				or cave.sectorId ~= cluster.sectorId
				or cave.formationId ~= cluster.formationId
			then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} does not match its cave`, 2)
			end
			local requiredHabitat = if cave.kind == "ExcavationChamber"
				then "DrillSiteChamber"
				else "AlteredImpactChamber"
			if not table.find(familyDefinition.habitats, requiredHabitat) then
				error(`[MapGenerationValidator] Decoration family {familyId} is not valid in {requiredHabitat}`, 2)
			end
		end
		local formation: FormationEntry? = nil
		if cluster.formationId ~= nil then
			formation = formationById[cluster.formationId]
			if formation == nil then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} references missing formation`, 2)
			end
			if formation.revealLevel ~= revealLevel or formation.sectorId ~= cluster.sectorId then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} does not match its formation`, 2)
			end
			local formationDefinition = FORMATIONS.ARCHETYPES[formation.archetype]
			if cave == nil and not table.find(formationDefinition.decorFamilies, familyId) then
				error(`[MapGenerationValidator] Formation {formation.id} does not publish decor family {familyId}`, 2)
			end
			if cave == nil then
				surfaceClusterCountByFormationId[formation.id] = (surfaceClusterCountByFormationId[formation.id] or 0)
					+ 1
			end
		end
		if type(cluster.placements) ~= "table" or #cluster.placements == 0 then
			error(`[MapGenerationValidator] Decoration cluster {clusterId} has no placements`, 2)
		end
		if #cluster.placements > familyDefinition.cluster.maximumCount then
			error(`[MapGenerationValidator] Decoration cluster {clusterId} exceeds its family maximum count`, 2)
		end
		if cave == nil then
			surfaceClusterCountByLevel[revealLevel] = (surfaceClusterCountByLevel[revealLevel] or 0) + 1
			if formation ~= nil then
				surfacePlacementCountByFormationId[formation.id] = (
					surfacePlacementCountByFormationId[formation.id] or 0
				) + #cluster.placements
			end
		end
		decorationInstanceCount += #cluster.placements
		local familyScale = familyDefinition.cluster.scale
		local isTerrainStamp = type(familyDefinition.terrainStamp) == "table"
		local isImportedRock = cave == nil and DECOR.ROCK_ASSETS.FAMILY_CATEGORY_WEIGHTS[familyId] ~= nil
		local sightlineTallCount = 0
		local sightlineMediumCount = 0
		local sightlineShoulderCount = 0
		local sightlineCoreFootCount = 0
		local clusterUsesSightlineAssembly = false
		local clusterAssemblyType: string? = nil
		for placementIndex, placement in cluster.placements do
			local placementPath = `{path}.placements[{placementIndex}]`
			local point = Vector2.new(
				expectFiniteNumber(placement.x, `{placementPath}.x`),
				expectFiniteNumber(placement.z, `{placementPath}.z`)
			)
			expectFiniteNumber(placement.yawRadians, `{placementPath}.yawRadians`)
			local placementMode = expectNonemptyString(placement.placementMode, `{placementPath}.placementMode`)
			if cave == nil then
				if placementMode ~= "Surface" or placement.y ~= nil or placement.normal ~= nil then
					error(`[MapGenerationValidator] Surface decoration cluster {clusterId} has chamber metadata`, 2)
				end
			else
				if placementMode ~= "Chamber" then
					error(`[MapGenerationValidator] Cave decoration cluster {clusterId} is not chamber-anchored`, 2)
				end
				local y = expectFiniteNumber(placement.y, `{placementPath}.y`)
				local normal = validateVector3(placement.normal, `{placementPath}.normal`)
				if math.abs(normal.Magnitude - 1) > EPSILON or normal:Dot(Vector3.yAxis) < 1 - EPSILON then
					error(`[MapGenerationValidator] Cave decoration cluster {clusterId} has an invalid floor normal`, 2)
				end
				local chamber = getCaveChamberOperation(cave :: CaveManifestEntry)
				if chamber == nil then
					error(`[MapGenerationValidator] Cave decoration cluster {clusterId} has no chamber carve`, 2)
				end
				local root = CFrame.new(chamber.x, chamber.y, chamber.z) * CFrame.Angles(0, chamber.yawRadians, 0)
				local localPosition = root:PointToObjectSpace(Vector3.new(point.X, y, point.Y))
				local half = chamber.size * 0.5
				if
					math.abs(localPosition.Y + half.Y) > MAP.SUBSURFACE.CONTENT.SOCKET_SURFACE_TOLERANCE_STUDS
					or math.abs(localPosition.X) > half.X + EPSILON
					or math.abs(localPosition.Z) > half.Z + EPSILON
				then
					error(
						`[MapGenerationValidator] Cave decoration cluster {clusterId} floats or leaves its chamber`,
						2
					)
				end
			end
			local scale = expectFiniteNumber(placement.scale, `{placementPath}.scale`)
			if scale < familyScale.minimum or scale > familyScale.maximum then
				error(
					`[MapGenerationValidator] Decoration cluster {clusterId} placement scale is outside its family range`,
					2
				)
			end
			expectPositiveInteger(placement.variantIndex, `{placementPath}.variantIndex`)
			if placement.variantIndex > #familyDefinition.templateNames then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} references a missing variant`, 2)
			end
			local importedRockInfluenceRadius = 0
			if isImportedRock then
				local categoryId = expectNonemptyString(placement.rockCategory, `{placementPath}.rockCategory`)
				local category = DECOR.ROCK_ASSETS.CATEGORIES[categoryId]
				if type(category) ~= "table" then
					error(
						`[MapGenerationValidator] Decoration cluster {clusterId} requests unknown rock category {categoryId}`,
						2
					)
				end
				local assemblyType = expectNonemptyString(placement.assemblyType, `{placementPath}.assemblyType`)
				if clusterAssemblyType == nil then
					clusterAssemblyType = assemblyType
				elseif clusterAssemblyType ~= assemblyType then
					error(`[MapGenerationValidator] Decoration cluster {clusterId} mixes rock assembly types`, 2)
				end
				local recipe = DECOR.ROCK_ASSETS.ASSEMBLIES.DEFINITIONS[assemblyType]
				if type(recipe) ~= "table" then
					error(
						`[MapGenerationValidator] Decoration cluster {clusterId} uses unknown assembly {assemblyType}`,
						2
					)
				end
				local assemblyRole = expectNonemptyString(placement.assemblyRole, `{placementPath}.assemblyRole`)
				local roleExists = false
				for _, recipeEntry in recipe do
					if recipeEntry.role == assemblyRole then
						roleExists = true
						break
					end
				end
				if not roleExists then
					error(
						`[MapGenerationValidator] Decoration cluster {clusterId} uses invalid {assemblyType} role {assemblyRole}`,
						2
					)
				end
				if assemblyType ~= "SightlineFormation" then
					local expectedRecipeEntry = recipe[placementIndex]
					if
						type(expectedRecipeEntry) ~= "table"
						or expectedRecipeEntry.category ~= categoryId
						or expectedRecipeEntry.role ~= assemblyRole
					then
						error(
							`[MapGenerationValidator] Decoration cluster {clusterId} placement {placementIndex} broke its {assemblyType} category/role recipe`,
							2
						)
					end
				elseif
					(assemblyRole == "Landmark" and categoryId ~= "Formation_Tall")
					or (assemblyRole == "SightlineShoulder" and categoryId ~= "Formation_Medium")
					or (assemblyRole == "SightlineCoreFoot" and categoryId ~= "Formation_Low" and categoryId ~= "Loose_Medium")
					or (assemblyRole == "SightlineFoot" and categoryId == "Formation_Tall")
				then
					error(
						`[MapGenerationValidator] SightlineFormation cluster {clusterId} has an invalid {assemblyRole}/{categoryId} pairing`,
						2
					)
				end
				assemblyCountByType[assemblyType] = (assemblyCountByType[assemblyType] or 0) + 1
				importedRockInfluenceRadius = category.maximumPlacementFootprintRadiusStuds
				if categoryId == "Formation_Tall" then
					formationTallPlacementCount += 1
					if assemblyType ~= "SightlineFormation" or assemblyRole ~= "Landmark" then
						error("[MapGenerationValidator] Formation_Tall escaped the SightlineFormation landmark role", 2)
					end
				end
				if assemblyType == "SightlineFormation" then
					clusterUsesSightlineAssembly = true
					if categoryId == "Formation_Tall" then
						sightlineTallCount += 1
					elseif categoryId == "Formation_Medium" then
						sightlineMediumCount += 1
					end
					if assemblyRole == "SightlineShoulder" then
						sightlineShoulderCount += 1
					elseif assemblyRole == "SightlineCoreFoot" then
						sightlineCoreFootCount += 1
					end
				elseif assemblyType == "CraterEjecta" then
					if formation == nil then
						error(`[MapGenerationValidator] CraterEjecta cluster {clusterId} has no formation`, 2)
					end
					local outward = point - Vector2.new(formation.x, formation.z)
					if outward.Magnitude > EPSILON then
						local outwardYaw = math.atan2(-outward.X, -outward.Y)
						local yawDelta = math.abs(
							math.atan2(
								math.sin(placement.yawRadians - outwardYaw),
								math.cos(placement.yawRadians - outwardYaw)
							)
						)
						if
							yawDelta
							> math.rad(DECOR.ROCK_ASSETS.ASSEMBLIES.CRATER_OUTWARD_YAW_JITTER_DEGREES) + EPSILON
						then
							error(`[MapGenerationValidator] CraterEjecta cluster {clusterId} does not face outward`, 2)
						end
					end
				end
			elseif placement.rockCategory ~= nil or placement.assemblyType ~= nil or placement.assemblyRole ~= nil then
				error(
					`[MapGenerationValidator] Non-rock decoration cluster {clusterId} carries rock assembly metadata`,
					2
				)
			end
			local stampInfluenceRadius = terrainStampInfluenceRadius(familyDefinition, placement)
			local decorInfluenceRadius = math.max(stampInfluenceRadius, importedRockInfluenceRadius)
			if isTerrainStamp then
				terrainStampCount += 1
				terrainStampCountByFamily[familyId] = (terrainStampCountByFamily[familyId] or 0) + 1
			end
			local distanceFromCenter = (point - manifest.center).Magnitude
			local band = WorldGeometry.GetRevealBand(revealLevel)
			if
				distanceFromCenter - decorInfluenceRadius < band.innerRadius
				or distanceFromCenter + decorInfluenceRadius > band.outerRadius
			then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} lies outside its reveal band`, 2)
			end
			local campClearance = if cave == nil then DECOR.PLACEMENT.CAMP_PATH_CLEARANCE_STUDS else 0
			if distanceFromCenter < TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + campClearance + decorInfluenceRadius then
				error(`[MapGenerationValidator] Decoration cluster {clusterId} intrudes into the camp reserve`, 2)
			end
			if cave == nil then
				local routeDistance, route = distanceToRaidRoutes(point, manifest.raidRoutes)
				if
					route ~= nil
					and routeDistance
						< route.widthStuds * 0.5 + DECOR.PLACEMENT.ROUTE_CORE_CLEARANCE_STUDS + decorInfluenceRadius
				then
					error(`[MapGenerationValidator] Decoration cluster {clusterId} obstructs raid route {route.id}`, 2)
				end
			end
			for _, poi in poiByInstanceId do
				if cave ~= nil and poi.caveId == (cave :: CaveManifestEntry).id then
					continue
				end
				local violatesClearance = if isTerrainStamp
					then not TerrainHeightmap.IsInfluenceDiskClearOfPOIApronWriterSlopeStencil(
						poi,
						point,
						stampInfluenceRadius
					)
					else (point - Vector2.new(poi.x, poi.z)).Magnitude
						< poi.footprintRadius + DECOR.PLACEMENT.POI_CLEARANCE_STUDS + decorInfluenceRadius
				if violatesClearance then
					error(
						`[MapGenerationValidator] Decoration cluster {clusterId} violates POI {poi.instanceId} clearance`,
						2
					)
				end
			end
			for _, resource in manifest.resources do
				local distance = math.huge
				if cave == nil and resource.placementMode == "Surface" then
					distance = (point - Vector2.new(resource.x, resource.z)).Magnitude
				elseif
					cave ~= nil
					and resource.placementMode == "Chamber"
					and resource.caveId == (cave :: CaveManifestEntry).id
					and placement.y ~= nil
					and resource.y ~= nil
				then
					distance = (Vector3.new(point.X, placement.y, point.Y) - Vector3.new(
						resource.x,
						resource.y,
						resource.z
					)).Magnitude
				end
				if distance < depositClearanceStuds + decorInfluenceRadius then
					error(`[MapGenerationValidator] Decoration cluster {clusterId} covers resource {resource.id}`, 2)
				end
			end
		end
		if clusterUsesSightlineAssembly then
			sightlineClusterCount += 1
			if
				#cluster.placements < 3
				or sightlineTallCount ~= 1
				or sightlineMediumCount < 1
				or sightlineShoulderCount ~= 1
				or sightlineCoreFootCount ~= 1
			then
				error(
					`[MapGenerationValidator] SightlineFormation cluster {clusterId} lacks its Tall/Medium/support core`,
					2
				)
			end
		elseif isImportedRock then
			local assemblyType = clusterAssemblyType :: string
			local requiredCoreCount = getAssemblyRequiredCoreCount(assemblyType)
			if #cluster.placements < requiredCoreCount then
				error(
					`[MapGenerationValidator] {assemblyType} cluster {clusterId} is shorter than its required core prefix`,
					2
				)
			end
		end
		for firstIndex = 1, #cluster.placements - 1 do
			local first = cluster.placements[firstIndex]
			for secondIndex = firstIndex + 1, #cluster.placements do
				local second = cluster.placements[secondIndex]
				local distance = (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude
				if cave ~= nil and first.y ~= nil and second.y ~= nil then
					distance = (Vector3.new(first.x, first.y, first.z) - Vector3.new(second.x, second.y, second.z)).Magnitude
				end
				if distance + EPSILON < familyDefinition.cluster.minimumSpacingStuds then
					error(`[MapGenerationValidator] Decoration cluster {clusterId} violates family spacing`, 2)
				end
				if
					isImportedRock
					and isRequiredCorePlacement(first, firstIndex)
					and isRequiredCorePlacement(second, secondIndex)
					and not areRequiredCorePointsSeparated(
						Vector2.new(first.x, first.z),
						first.rockCategory :: string,
						Vector2.new(second.x, second.z),
						second.rockCategory :: string
					)
				then
					error(
						`[MapGenerationValidator] Decoration cluster {clusterId} required core intersects too severely`,
						2
					)
				end
			end
		end
		local clusterPartEstimate = #cluster.placements * familyDefinition.primitivePartBudget
		estimatedPartsByFamily[familyId] = (estimatedPartsByFamily[familyId] or 0) + clusterPartEstimate
		estimatedPartCount += clusterPartEstimate
		if isImportedRock then
			importedRockInstanceCount += #cluster.placements
			estimatedImportedRockPartCount += clusterPartEstimate
		end
	end
	local decorationFamiliesWithinTarget = true
	local decorationFamilyTargetOverageByFamily: { [string]: number } = {}
	local decorationFamilyTargetOveragePartCount = 0
	for _, familyId in DECOR.FAMILY_ORDER do
		local estimatedParts = estimatedPartsByFamily[familyId] or 0
		estimatedPartsByFamily[familyId] = estimatedParts
		local overage = math.max(0, estimatedParts - DECOR.FAMILIES[familyId].maximumMapParts)
		if overage > 0 then
			decorationFamiliesWithinTarget = false
			decorationFamilyTargetOverageByFamily[familyId] = overage
			decorationFamilyTargetOveragePartCount += overage
		end
	end
	table.freeze(estimatedPartsByFamily)
	table.freeze(decorationFamilyTargetOverageByFamily)
	local missingTerrainStampFamilies: { string } = {}
	for _, familyId in DECOR.FAMILY_ORDER do
		local terrainStamp = DECOR.FAMILIES[familyId].terrainStamp
		if type(terrainStamp) ~= "table" then
			continue
		end
		local count = terrainStampCountByFamily[familyId] or 0
		if count > terrainStamp.maximumMapStamps then
			error(`[MapGenerationValidator] Terrain-stamp family {familyId} exceeds its map cap`, 2)
		end
		local targetCount =
			math.min(terrainStamp.maximumMapStamps, DECOR.FAMILIES[familyId].cluster.minimumCount * MAX_LEVEL)
		if count < targetCount then
			table.insert(missingTerrainStampFamilies, familyId)
		end
	end
	if estimatedPartCount > DECOR.BUDGETS.HARD_MAXIMUM_PARTS then
		error("[MapGenerationValidator] Decoration manifest exceeds the hard part budget", 2)
	end
	if importedRockInstanceCount > DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_INSTANCES then
		error("[MapGenerationValidator] Decoration manifest exceeds the imported-rock instance budget", 2)
	end
	if estimatedImportedRockPartCount > DECOR.ROCK_ASSETS.MAXIMUM_GENERATED_PARTS then
		error("[MapGenerationValidator] Decoration manifest exceeds the imported-rock part budget", 2)
	end
	local missingRockAssemblyTypes: { string } = {}
	for _, assemblyType in DECOR.ROCK_ASSETS.ASSEMBLIES.ORDER do
		if assemblyType ~= "SightlineFormation" and (assemblyCountByType[assemblyType] or 0) == 0 then
			table.insert(missingRockAssemblyTypes, assemblyType)
		end
	end
	if
		sightlineClusterCount > DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_MAXIMUM_COUNT
		or formationTallPlacementCount > DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_MAXIMUM_COUNT
	then
		error("[MapGenerationValidator] Manifest exceeds the Tall SightlineFormation hard maximum", 2)
	end
	local sightlineFormationWithinTarget = sightlineClusterCount == DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_MAXIMUM_COUNT
		and formationTallPlacementCount == DECOR.ROCK_ASSETS.ASSEMBLIES.SIGHTLINE_MAXIMUM_COUNT
	local missingDecorationLevels: { number } = {}
	for level = 1, MAX_LEVEL do
		if (surfaceClusterCountByLevel[level] or 0) == 0 then
			table.insert(missingDecorationLevels, level)
		end
	end
	local surfaceDecorOmissionCount = 0
	for formationId, formation in formationById do
		local surfaceClusterCount = surfaceClusterCountByFormationId[formationId] or 0
		local surfacePlacementCount = surfacePlacementCountByFormationId[formationId] or 0
		local socketCount = #formation.decorationSockets
		local surfaceDecorOmission = formation.surfaceDecorOmission
		if surfaceDecorOmission == nil and surfaceClusterCount == 0 then
			error(
				`[MapGenerationValidator] Formation {formationId} has no formation-local surface decoration cluster`,
				2
			)
		end
		if surfacePlacementCount ~= socketCount then
			error(
				`[MapGenerationValidator] Formation {formationId} has {surfacePlacementCount} surface decor placements for {socketCount} decoration sockets`,
				2
			)
		end
		if surfaceDecorOmission ~= nil then
			surfaceDecorOmissionCount += 1
			if surfaceClusterCount ~= 0 or socketCount ~= 0 then
				error(`[MapGenerationValidator] Formation {formationId} has an incomplete surface-decor omission`, 2)
			end
			if surfaceDecorOmission.reason == "ResourceClearanceOccluded" then
				if maximumPartyDecorBlockers == nil then
					maximumPartyDecorBlockers = buildMaximumPartyDecorBlockers(manifest)
				end
				validateSurfaceDecorOmissionCertificate(
					manifest,
					formation,
					poiByInstanceId,
					maximumPartyDecorBlockers :: { [string]: DecorResourceBlocker }
				)
			end
		end
	end
	return table.freeze({
		decorationInstanceCount = decorationInstanceCount,
		estimatedPartCount = estimatedPartCount,
		withinTarget = estimatedPartCount >= DECOR.BUDGETS.TARGET_MINIMUM_PARTS
			and estimatedPartCount <= DECOR.BUDGETS.TARGET_MAXIMUM_PARTS,
		familiesWithinTarget = decorationFamiliesWithinTarget,
		estimatedPartsByFamily = estimatedPartsByFamily,
		familyTargetOverageByFamily = decorationFamilyTargetOverageByFamily,
		familyTargetOveragePartCount = decorationFamilyTargetOveragePartCount,
		terrainStampCount = terrainStampCount,
		terrainStampFamiliesWithinTarget = #missingTerrainStampFamilies == 0,
		missingTerrainStampFamilies = table.freeze(missingTerrainStampFamilies),
		rockAssemblyTypesWithinTarget = #missingRockAssemblyTypes == 0,
		missingRockAssemblyTypes = table.freeze(missingRockAssemblyTypes),
		sightlineFormationWithinTarget = sightlineFormationWithinTarget,
		decorationLevelsWithinTarget = #missingDecorationLevels == 0,
		missingDecorationLevels = table.freeze(missingDecorationLevels),
		importedRockInstanceCount = importedRockInstanceCount,
		estimatedImportedRockPartCount = estimatedImportedRockPartCount,
		surfaceDecorOmissionCount = surfaceDecorOmissionCount,
		surfaceDecorOmissionsWithinTarget = areSurfaceDecorOmissionsWithinTarget(
			surfaceDecorOmissionCount,
			#manifest.formations
		),
	})
end

function MapGenerationValidator.AreSurfaceDecorOmissionsWithinTargetForTest(
	surfaceDecorOmissionCount: number,
	formationCount: number
): boolean
	if
		not isFinite(surfaceDecorOmissionCount)
		or surfaceDecorOmissionCount < 0
		or surfaceDecorOmissionCount % 1 ~= 0
		or not isFinite(formationCount)
		or formationCount <= 0
		or formationCount % 1 ~= 0
	then
		error("[MapGenerationValidator] Surface-decor omission target seam requires nonnegative integer counts", 2)
	end
	return areSurfaceDecorOmissionsWithinTarget(surfaceDecorOmissionCount, formationCount)
end

-- The Crashed Probe has no host formation (CrashedProbePlacement), so its own rules are re-checked
-- here against the finished manifest: corridors, raid landings, the ring, and clearance from
-- deposits, protected sockets, buried supplies, other sites and decor habitats. Decor clearance is
-- checked exactly by validateManifestDecor, as for every site.
local function validateCampRingPOIs(manifest: WorldManifest)
	for _, poi in manifest.pois do
		if POIAllocationRules.GetPlacementRule(poi.poiId) ~= "CampRing" then
			continue
		end
		local others: { POIManifestEntry } = {}
		for _, other in manifest.pois do
			if other.instanceId ~= poi.instanceId then
				table.insert(others, other)
			end
		end
		local protectedSockets: { FormationSocket } = {}
		for _, formation in manifest.formations do
			for _, socket in formation.resourceSockets do
				if socket.targetResourceType ~= nil then
					table.insert(protectedSockets, socket)
				end
			end
		end
		local context = CrashedProbePlacement.BuildContext({
			worldSeed = manifest.worldSeed,
			center = manifest.center,
			raidDirections = manifest.raidDirections,
			routes = manifest.raidRoutes,
			formations = manifest.formations,
			pois = others,
			resources = manifest.resources,
			protectedSockets = protectedSockets,
			outcrops = manifest.outcrops,
			decorationClusters = manifest.decorationClusters,
		}, {
			footprintSize = poi.footprintSize,
			footprintRadius = poi.footprintRadius,
			socketLocalCFramesByFolder = {},
		}, { forValidation = true })
		local ok, reason = CrashedProbePlacement.CheckGeometry(context, poi.x, poi.z)
		if not ok then
			error(`[MapGenerationValidator] Camp-ring POI {poi.instanceId} breaks its placement rule ({reason})`, 2)
		end
	end
end

function MapGenerationValidator.ValidateManifest(manifest: WorldManifest): ManifestValidationReport
	OutcropManifestValidator.Validate(manifest.worldSeed, manifest.center, manifest.outcrops)
	validateManifestMetadata(manifest)
	local sectorById, sectorIndexById = validateManifestSectors(manifest)
	validateManifestRaidRoutes(manifest)
	local formationById, resourceSocketById, requiredMajorCount, mediumFormationCount, formationCountByLevel =
		validateManifestFormations(manifest, sectorById)
	local poiByInstanceId, poiCountByType = validateManifestPOIs(manifest, formationById)
	local caveById, caveSocketById = validateManifestCaves(manifest, formationById, resourceSocketById)
	validateTerrainCompatibilityProjection(manifest, formationById)
	local guaranteedYieldByResource, bonusYieldByResource, allocatorReport =
		validateManifestResources(manifest, formationById, sectorIndexById, poiByInstanceId, caveById, caveSocketById)
	local decorSummary = validateManifestDecor(manifest, formationById, poiByInstanceId, caveById)
	validateCampRingPOIs(manifest)
	validateLegacyOreRegionManifest(manifest)
	local resourceCountByRevealLevel: { [number]: number } = {}
	for _, resource in manifest.resources do
		resourceCountByRevealLevel[resource.revealLevel] = (resourceCountByRevealLevel[resource.revealLevel] or 0) + 1
	end
	local validationCoverage: PlacementValidationCoverage = {
		accessibility = "ManifestOnly",
		raidRoutes = "ManifestOnly",
		slopes = "ManifestOnly",
		floatingPlacement = "NotMeasured",
		buriedPlacement = "NotMeasured",
	}
	table.freeze(validationCoverage)

	return table.freeze({
		worldSeed = manifest.worldSeed,
		generationVersion = manifest.generationVersion,
		assetSetVersion = manifest.assetSetVersion,
		digest = manifest.digest,
		sectorCount = #manifest.sectors,
		formationCount = #manifest.formations,
		formationCountByLevel = table.freeze(formationCountByLevel),
		majorFormationCount = requiredMajorCount,
		mediumFormationCount = mediumFormationCount,
		requiredMajorLandmarkCount = requiredMajorCount,
		poiCount = #manifest.pois,
		poiCountByType = table.freeze(poiCountByType),
		resourceCount = #manifest.resources,
		resourceCountByResource = allocatorReport.countByResource,
		resourceCountByRevealLevel = table.freeze(resourceCountByRevealLevel),
		resourceYieldByResource = allocatorReport.yieldByResource,
		resourceYieldByRevealLevel = allocatorReport.yieldByRevealLevel,
		guaranteedDepositCount = allocatorReport.guaranteedDepositCount,
		bonusDepositCount = allocatorReport.bonusDepositCount,
		totalYieldUnits = allocatorReport.totalYieldUnits,
		guaranteedYieldUnits = allocatorReport.guaranteedYieldUnits,
		bonusYieldUnits = allocatorReport.bonusYieldUnits,
		guaranteedRatio = allocatorReport.guaranteedRatio,
		guaranteedYieldByResource = table.freeze(guaranteedYieldByResource),
		bonusYieldByResource = table.freeze(bonusYieldByResource),
		guaranteedYieldBySector = allocatorReport.guaranteedYieldBySector,
		maximumGuaranteedSectorShareByResource = allocatorReport.maximumGuaranteedSectorShareByResource,
		-- Manifest validation proves declared/static constraints only. Final
		-- Terrain checks populate sampler-backed counters in ValidateSampler.
		validationCoverage = validationCoverage,
		samplerValidationMetrics = nil,
		accessibilityFailureCount = nil,
		raidRouteFailureCount = nil,
		invalidSlopeCount = nil,
		floatingPlacementCount = nil,
		buriedPlacementCount = nil,
		floatingOrBuriedPlacementCount = nil,
		resourceAllocatorReport = allocatorReport,
		decorationClusterCount = #manifest.decorationClusters,
		decorationInstanceCount = decorSummary.decorationInstanceCount,
		surfaceDecorOmissionCount = decorSummary.surfaceDecorOmissionCount,
		surfaceDecorOmissionsWithinTarget = decorSummary.surfaceDecorOmissionsWithinTarget,
		estimatedDecorationPartCount = decorSummary.estimatedPartCount,
		decorationWithinTarget = decorSummary.withinTarget,
		decorationFamiliesWithinTarget = decorSummary.familiesWithinTarget,
		estimatedDecorationPartsByFamily = decorSummary.estimatedPartsByFamily,
		decorationFamilyTargetOverageByFamily = decorSummary.familyTargetOverageByFamily,
		decorationFamilyTargetOveragePartCount = decorSummary.familyTargetOveragePartCount,
		terrainStampCount = decorSummary.terrainStampCount,
		terrainStampFamiliesWithinTarget = decorSummary.terrainStampFamiliesWithinTarget,
		missingTerrainStampFamilies = decorSummary.missingTerrainStampFamilies,
		rockAssemblyTypesWithinTarget = decorSummary.rockAssemblyTypesWithinTarget,
		missingRockAssemblyTypes = decorSummary.missingRockAssemblyTypes,
		sightlineFormationWithinTarget = decorSummary.sightlineFormationWithinTarget,
		decorationLevelsWithinTarget = decorSummary.decorationLevelsWithinTarget,
		missingDecorationLevels = decorSummary.missingDecorationLevels,
		importedRockInstanceCount = decorSummary.importedRockInstanceCount,
		estimatedImportedRockPartCount = decorSummary.estimatedImportedRockPartCount,
		caveCount = #manifest.caves,
		raidRouteCount = #manifest.raidRoutes,
	})
end

local function findAssetMetadata(registry: Registry, assetName: string): Types.POIAssetMetadata
	for _, assets in registry.assetsByPOIId do
		for _, asset in assets do
			if asset.assetName == assetName then
				return asset
			end
		end
	end
	error(`[MapGenerationValidator] Missing asset metadata for {assetName}`, 3)
end

local function rotateOffset(offset: Vector2, yawRadians: number): Vector2
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	return Vector2.new(offset.X * cosine - offset.Y * sine, offset.X * sine + offset.Y * cosine)
end

local function validatePOIApronSlopes(poi: POIManifestEntry, sampler: Sampler): number
	local resolution = TERRAIN.VOXEL_RESOLUTION_STUDS
	local sampleCount = TerrainHeightmap.VisitPOIApronWriterSamples(poi, function(x: number, z: number): boolean
		local slope = sampler:GetSlopeDegrees(x, z, resolution)
		if not isFinite(slope) or slope > TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01 then
			error(
				`[MapGenerationValidator] POI {poi.instanceId} Terrain apron slope {slope} exceeds {TERRAIN.MAX_GENERAL_SLOPE_DEGREES} degrees at ({x}, {z})`,
				2
			)
		end
		return true
	end)
	return sampleCount
end

local function validatePOISlopes(
	manifest: WorldManifest,
	registry: Registry,
	baseSampler: Sampler,
	finalSampler: Sampler
): number
	local slopeSampleCount = 0
	for _, poi in manifest.pois do
		local definition = POIS.DEFINITIONS[poi.poiId]
		local asset = findAssetMetadata(registry, poi.assetName)
		local half = asset.footprintSize * 0.5
		local offsets = {
			Vector2.zero,
			Vector2.new(half.X, half.Y),
			Vector2.new(half.X, -half.Y),
			Vector2.new(-half.X, half.Y),
			Vector2.new(-half.X, -half.Y),
		}
		for _, offset in offsets do
			slopeSampleCount += 1
			local worldOffset = rotateOffset(offset, poi.yawRadians)
			local slope = baseSampler:GetSlopeDegrees(poi.x + worldOffset.X, poi.z + worldOffset.Y)
			if not isFinite(slope) or slope > definition.maximumSlopeDegrees + 0.01 then
				error(
					`[MapGenerationValidator] POI {poi.instanceId} exceeds {definition.maximumSlopeDegrees} degrees before padding ({slope})`,
					2
				)
			end
		end

		local rootHeight = baseSampler:GetSurfaceHeight(poi.x, poi.z)
		if rootHeight == nil then
			error(`[MapGenerationValidator] POI {poi.instanceId} has no Terrain surface`, 2)
		end
		local rootCFrame = CFrame.new(poi.x, rootHeight, poi.z) * CFrame.Angles(0, poi.yawRadians, 0)
		for folderName, socketCFrames in asset.socketLocalCFramesByFolder do
			for socketName, localCFrame in socketCFrames do
				local worldPosition = (rootCFrame * localCFrame).Position
				local horizontal = Vector2.new(worldPosition.X, worldPosition.Z)
				local distance = (horizontal - manifest.center).Magnitude
				if distance >= WorldGeometry.GetRevealRadius(poi.revealLevel) then
					error(
						`[MapGenerationValidator] POI {poi.instanceId} socket {folderName}.{socketName} is outside its reveal`,
						2
					)
				end
				if distance > WorldGeometry.GetMaximumRequiredContentRadius(poi.revealLevel) then
					error(
						`[MapGenerationValidator] POI {poi.instanceId} socket {folderName}.{socketName} exceeds its oxygen budget`,
						2
					)
				end
				local groundHeight = finalSampler:GetSurfaceHeight(horizontal.X, horizontal.Y)
				if groundHeight == nil then
					error(
						`[MapGenerationValidator] POI {poi.instanceId} socket {folderName}.{socketName} has no safe ground`,
						2
					)
				end
				slopeSampleCount += 1
				local slope = finalSampler:GetSlopeDegrees(horizontal.X, horizontal.Y)
				if not isFinite(slope) or slope > definition.maximumSlopeDegrees + 0.01 then
					error(
						`[MapGenerationValidator] POI {poi.instanceId} socket {folderName}.{socketName} has unsafe slope {slope}`,
						2
					)
				end
				if
					folderName == "Entrances"
					and math.abs(worldPosition.Y - groundHeight) > PLACEMENT.MAX_ENTRANCE_GROUND_OFFSET_STUDS
				then
					error(
						`[MapGenerationValidator] POI {poi.instanceId} entrance {socketName} is too far above or below ground`,
						2
					)
				end
			end
		end
		slopeSampleCount += validatePOIApronSlopes(poi, finalSampler)
	end
	return slopeSampleCount
end

local function validateTerrainGrid(manifest: WorldManifest, sampler: Sampler, step: number): number
	local slopeSampleCount = 0
	local playableRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
	local minimum = -playableRadius + step
	local maximum = playableRadius - step
	local xOffset = minimum
	while xOffset <= maximum do
		local zOffset = minimum
		while zOffset <= maximum do
			local offset = Vector2.new(xOffset, zOffset)
			local distance = offset.Magnitude
			if distance < playableRadius - step then
				local x = manifest.center.X + xOffset
				local z = manifest.center.Y + zOffset
				local height = sampler:GetSurfaceHeight(x, z)
				if
					height == nil
					or not isFinite(height)
					or height < TERRAIN.MIN_SURFACE_Y
					or height > TERRAIN.MAX_SURFACE_Y
				then
					error(`[MapGenerationValidator] Invalid Terrain height at ({x}, {z})`, 2)
				end
				slopeSampleCount += 1
				local slope = sampler:GetSlopeDegrees(x, z)
				if not isFinite(slope) or slope > TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01 then
					error(`[MapGenerationValidator] Terrain slope {slope} exceeds limit at ({x}, {z})`, 2)
				end
			end
			zOffset += step
		end
		xOffset += step
	end
	return slopeSampleCount
end

local function validatePlacementSurfaces(
	manifest: WorldManifest,
	baseSampler: Sampler,
	finalSampler: Sampler
): (number, number, number, number, number, number)
	local surfaceResourceCount = 0
	local chamberResourceCount = 0
	local resourceApproachSampleCount = 0
	local accessibleResourceApproachCount = 0
	local placementSurfaceSampleCount = 0
	local slopeSampleCount = 0
	for _, resource in manifest.resources do
		if resource.placementMode == "Chamber" then
			chamberResourceCount += 1
			if resource.y == nil or resource.normal == nil then
				error(`[MapGenerationValidator] Chamber resource {resource.id} has no explicit anchor`, 2)
			end
			continue
		end
		surfaceResourceCount += 1
		placementSurfaceSampleCount += 1
		local height = finalSampler:GetSurfaceHeight(resource.x, resource.z)
		if height == nil or not isFinite(height) then
			error(`[MapGenerationValidator] Resource {resource.id} has no final Terrain surface`, 2)
		end
		slopeSampleCount += 1
		local slope = finalSampler:GetSlopeDegrees(resource.x, resource.z)
		if
			not isFinite(slope)
			or slope > RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
			or math.abs(slope - resource.slopeDegrees) > 0.25
		then
			error(`[MapGenerationValidator] Resource {resource.id} final slope is invalid ({slope})`, 2)
		end

		local accessibleApproaches = 0
		for sampleIndex = 1, RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT do
			resourceApproachSampleCount += 1
			local angle = (sampleIndex - 1) * math.pi * 2 / RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT
			local approachX = resource.x + math.cos(angle) * RESOURCES.ACCESSIBILITY.APPROACH_RADIUS_STUDS
			local approachZ = resource.z + math.sin(angle) * RESOURCES.ACCESSIBILITY.APPROACH_RADIUS_STUDS
			local approachHeight = finalSampler:GetSurfaceHeight(approachX, approachZ)
			if approachHeight == nil or not isFinite(approachHeight) then
				continue
			end
			slopeSampleCount += 1
			local approachSlope = finalSampler:GetSlopeDegrees(approachX, approachZ)
			if
				isFinite(approachSlope)
				and approachSlope <= RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES + 0.25
				and math.abs(approachHeight - height)
					<= RESOURCES.ACCESSIBILITY.MAXIMUM_INTERACTION_HEIGHT_DELTA_STUDS
			then
				accessibleApproaches += 1
				accessibleResourceApproachCount += 1
			end
		end
		if accessibleApproaches < RESOURCES.ACCESSIBILITY.MINIMUM_ACCESSIBLE_APPROACH_COUNT then
			error(
				`[MapGenerationValidator] Resource {resource.id} has only {accessibleApproaches} accessible Terrain approaches`,
				2
			)
		end
	end

	for _, cluster in manifest.decorationClusters do
		local familyDefinition = DECOR.FAMILIES[cluster.assetFamily]
		local maximumSlope = familyDefinition.cluster.maximumSlopeDegrees
		-- A Terrain stamp intentionally changes the surface it occupies. Its family
		-- slope limit is a placement-suitability rule for the incoming Terrain;
		-- final Terrain, routes, resources, and POI aprons are validated separately.
		local slopeSampler = if type(familyDefinition.terrainStamp) == "table" then baseSampler else finalSampler
		for _, placement in cluster.placements do
			if placement.placementMode == "Chamber" then
				if placement.y == nil or placement.normal == nil then
					error(`[MapGenerationValidator] Chamber decoration cluster {cluster.id} has no explicit anchor`, 2)
				end
				continue
			end
			placementSurfaceSampleCount += 1
			local height = finalSampler:GetSurfaceHeight(placement.x, placement.z)
			if height == nil or not isFinite(height) then
				error(`[MapGenerationValidator] Decoration cluster {cluster.id} has no final Terrain surface`, 2)
			end
			slopeSampleCount += 1
			local slope = slopeSampler:GetSlopeDegrees(placement.x, placement.z)
			if not isFinite(slope) or slope > maximumSlope + 0.25 then
				error(`[MapGenerationValidator] Decoration cluster {cluster.id} exceeds its slope limit ({slope})`, 2)
			end
		end
	end

	for _, cave in manifest.caves do
		placementSurfaceSampleCount += 1
		local surfaceY = finalSampler:GetSurfaceHeight(cave.entranceX, cave.entranceZ)
		if surfaceY == nil or not isFinite(surfaceY) then
			error(`[MapGenerationValidator] Cave {cave.id} entrance has no final Terrain surface`, 2)
		end
		if cave.floorY + MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS >= surfaceY then
			error(`[MapGenerationValidator] Cave {cave.id} lacks minimum roof depth`, 2)
		end
		if cave.floorY < CAMP.AUTHORED_GROUND_Y + MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS then
			error(`[MapGenerationValidator] Cave {cave.id} violates Baseplate clearance`, 2)
		end
	end
	return surfaceResourceCount,
		chamberResourceCount,
		resourceApproachSampleCount,
		accessibleResourceApproachCount,
		placementSurfaceSampleCount,
		slopeSampleCount
end

local function validateRaidCorridors(manifest: WorldManifest, sampler: Sampler): number
	local slopeSampleCount = 0
	for _, route in manifest.raidRoutes do
		local halfWidth = route.widthStuds * 0.5
		for pointIndex = 1, #route.points - 1 do
			local firstRaw = route.points[pointIndex]
			local secondRaw = route.points[pointIndex + 1]
			local first = Vector2.new(firstRaw.x, firstRaw.z)
			local second = Vector2.new(secondRaw.x, secondRaw.z)
			local segment = second - first
			local length = segment.Magnitude
			if length <= EPSILON then
				error(`[MapGenerationValidator] Raid route {route.id} contains a zero-length segment`, 2)
			end
			local direction = segment.Unit
			local perpendicular = Vector2.new(-direction.Y, direction.X)
			local sampleCount = math.max(1, math.ceil(length / PLACEMENT.RAID_ROUTE_SAMPLE_SPACING_STUDS))
			for sampleIndex = 0, sampleCount do
				local centerPoint = first + direction * (length * sampleIndex / sampleCount)
				for _, lateral in { -halfWidth, 0, halfWidth } do
					slopeSampleCount += 1
					local point = centerPoint + perpendicular * lateral
					local height = sampler:GetSurfaceHeight(point.X, point.Y)
					if height == nil or not isFinite(height) then
						error(`[MapGenerationValidator] Raid route {route.id} has no Terrain clearance`, 2)
					end
					local slope = sampler:GetSlopeDegrees(point.X, point.Y)
					if not isFinite(slope) or slope > TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES + 0.25 then
						error(
							`[MapGenerationValidator] Raid route {route.id} slope {slope} exceeds limit at ({point.X}, {point.Y})`,
							2
						)
					end
				end
			end
		end
	end
	return slopeSampleCount
end

local function validateProtectedResourceSocketIsolation(manifest: WorldManifest, baseSampler: Sampler)
	local accessibility = RESOURCES.ACCESSIBILITY
	local layoutOptions: ResourceAllocator.SocketLayoutOptions = {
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
				standingRadiusStuds = accessibility.MINIMUM_STANDING_RADIUS_STUDS,
				accessible = isFinite(slope) and slope <= accessibility.MAX_SLOPE_DEGREES,
			}
		end,
	}
	local acceptedSockets: { FormationSocket } = {}
	local protectedSockets: { FormationSocket } = {}
	for _, formation in manifest.formations do
		for _, socket in formation.resourceSockets do
			local normalized = ResourceAllocator.NormalizeSocketForLayout(socket, layoutOptions)
			if normalized ~= nil then
				table.insert(acceptedSockets, socket)
			end
			if socket.targetResourceType ~= nil then
				if normalized == nil then
					error(`[MapGenerationValidator] Protected recovery socket {socket.id} is not allocator-eligible`, 2)
				end
				table.insert(protectedSockets, socket)
			end
		end
	end

	for _, socket in protectedSockets do
		local point = Vector2.new(socket.x, socket.z)
		for _, otherSocket in acceptedSockets do
			if
				otherSocket.id ~= socket.id
				and (point - Vector2.new(otherSocket.x, otherSocket.z)).Magnitude + EPSILON
					< accessibility.MINIMUM_DEPOSIT_SPACING_STUDS
			then
				error(
					`[MapGenerationValidator] Protected recovery socket {socket.id} is allocator-spacing-blocked by {otherSocket.id}`,
					2
				)
			end
		end
	end
end

local function validateSurfaceDecorOmissionWitnessSurfaces(manifest: WorldManifest)
	local hasSurfaceDecorOmission = false
	for _, formation in manifest.formations do
		if
			formation.surfaceDecorOmission ~= nil
			and formation.surfaceDecorOmission.reason == "ResourceClearanceOccluded"
		then
			hasSurfaceDecorOmission = true
			break
		end
	end
	if not hasSurfaceDecorOmission then
		return
	end

	local noDecorationManifest: any = {
		worldSeed = manifest.worldSeed,
		center = manifest.center,
		formations = manifest.formations,
		terrainFeatures = manifest.terrainFeatures,
		raidDirections = manifest.raidDirections,
		raidRoutes = manifest.raidRoutes,
		pois = manifest.pois,
		decorationClusters = {},
	}
	local sampler = TerrainHeightmap.new(noDecorationManifest, true)
	for _, formation in manifest.formations do
		local omission = formation.surfaceDecorOmission
		if omission == nil or omission.reason ~= "ResourceClearanceOccluded" then
			continue
		end
		local witnessFamily = omission.witnessFamily :: string
		local witnessPlacements = omission.witnessPlacements :: { Types.DecorationPlacement }
		local maximumSlope = DECOR.FAMILIES[witnessFamily].cluster.maximumSlopeDegrees
		for _, placement in witnessPlacements do
			local height = sampler:GetSurfaceHeight(placement.x, placement.z)
			local slope = sampler:GetSlopeDegrees(placement.x, placement.z)
			if height == nil or not isFinite(height) or not isFinite(slope) or slope > maximumSlope then
				error(
					`[MapGenerationValidator] Surface-decor omission formation {formation.id} witness exceeds its pre-decoration surface slope limit`,
					2
				)
			end
		end
	end
end

function MapGenerationValidator.ValidateSampler(
	manifest: WorldManifest,
	registry: Registry,
	baseSampler: Sampler,
	finalSampler: Sampler,
	gridStep: number?
): ManifestValidationReport
	if gridStep ~= nil and (not isFinite(gridStep) or gridStep <= 0 or gridStep % 1 ~= 0) then
		error("[MapGenerationValidator] Terrain validation grid step must be a positive integer", 2)
	end
	local report = MapGenerationValidator.ValidateManifest(manifest)
	OutcropManifestValidator.Validate(manifest.worldSeed, manifest.center, manifest.outcrops, function(x, z)
		return finalSampler:GetSurfaceHeight(x, z)
	end)
	validateProtectedResourceSocketIsolation(manifest, baseSampler)
	validateSurfaceDecorOmissionWitnessSurfaces(manifest)
	local poiSlopeSampleCount = validatePOISlopes(manifest, registry, baseSampler, finalSampler)
	local surfaceResourceCount, chamberResourceCount, resourceApproachSampleCount, accessibleResourceApproachCount, placementSurfaceSampleCount, placementSlopeSampleCount =
		validatePlacementSurfaces(manifest, baseSampler, finalSampler)
	local terrainGridSampleCount = validateTerrainGrid(manifest, finalSampler, gridStep or 16)
	local raidRouteSampleCount = validateRaidCorridors(manifest, finalSampler)
	local samplerValidationMetrics: SamplerValidationMetrics = table.freeze({
		surfaceResourceCount = surfaceResourceCount,
		chamberResourceCount = chamberResourceCount,
		resourceApproachSampleCount = resourceApproachSampleCount,
		accessibleResourceApproachCount = accessibleResourceApproachCount,
		poiSlopeSampleCount = poiSlopeSampleCount,
		placementSurfaceSampleCount = placementSurfaceSampleCount,
		terrainGridSampleCount = terrainGridSampleCount,
		raidRouteSampleCount = raidRouteSampleCount,
		slopeSampleCount = poiSlopeSampleCount
			+ placementSlopeSampleCount
			+ terrainGridSampleCount
			+ raidRouteSampleCount,
	})
	local samplerReport: any = {}
	for key, value in report do
		samplerReport[key] = value
	end
	local validationCoverage: PlacementValidationCoverage = {
		accessibility = "SamplerValidated",
		raidRoutes = "SamplerValidated",
		slopes = "SamplerValidated",
		floatingPlacement = "NotMeasured",
		buriedPlacement = "NotMeasured",
	}
	table.freeze(validationCoverage)
	samplerReport.validationCoverage = validationCoverage
	samplerReport.samplerValidationMetrics = samplerValidationMetrics
	-- All sampler-backed checks above are fail-closed, so reaching this report
	-- proves zero failures for those measured checks. Published surface-model
	-- exposure is not represented by the manifest and remains explicitly nil.
	samplerReport.accessibilityFailureCount = 0
	samplerReport.raidRouteFailureCount = 0
	samplerReport.invalidSlopeCount = 0
	samplerReport.floatingPlacementCount = nil
	samplerReport.buriedPlacementCount = nil
	samplerReport.floatingOrBuriedPlacementCount = nil
	return table.freeze(samplerReport) :: ManifestValidationReport
end

return table.freeze(MapGenerationValidator)
