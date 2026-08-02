--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local POIAssetRegistry = require(script.Parent.POIAssetRegistry)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)

type Registry = POIAssetRegistry.Registry
type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest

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
local POIS: any = GameConfig.POIS
local EPSILON = 1e-6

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

local function validatePOICatalogConfig()
	expectPositiveInteger(POIS.MAX_TOTAL, "POIS.MAX_TOTAL")
	if type(POIS.ORDER) ~= "table" or #POIS.ORDER == 0 then
		error("[MapGenerationValidator] POIS.ORDER must not be empty", 2)
	end
	if type(POIS.DEFINITIONS) ~= "table" or type(POIS.CONTENT_PROFILES) ~= "table" then
		error("[MapGenerationValidator] POIS.DEFINITIONS and POIS.CONTENT_PROFILES must be tables", 2)
	end
	local seen: { [string]: boolean } = {}
	local requiredCount = 0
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
		local profileId = expectNonemptyString(definition.contentProfileId, `POIS.DEFINITIONS.{poiId}.contentProfileId`)
		if type(POIS.CONTENT_PROFILES[profileId]) ~= "table" then
			error(`[MapGenerationValidator] POI {poiId} references missing content profile {profileId}`, 2)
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
	expectPositiveInteger(MAP.ASSET_SET_VERSION, "MAP_GENERATION.ASSET_SET_VERSION")
	expectPositive(MAP.ASSETS.POSITION_TOLERANCE_STUDS, "MAP_GENERATION.ASSETS.POSITION_TOLERANCE_STUDS")
	expectPositive(MAP.ASSETS.ORIENTATION_DOT_TOLERANCE, "MAP_GENERATION.ASSETS.ORIENTATION_DOT_TOLERANCE")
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
			"MACRO_AMPLITUDE_STUDS",
			"MACRO_WAVELENGTH_STUDS",
			"DETAIL_AMPLITUDE_STUDS",
			"DETAIL_WAVELENGTH_STUDS",
			"POI_PAD_BLEND_STUDS",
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
	if TERRAIN.CHUNK_SIZE_STUDS % TERRAIN.VOXEL_RESOLUTION_STUDS ~= 0 then
		error("[MapGenerationValidator] Terrain chunk size must be divisible by voxel resolution", 2)
	end
	if TERRAIN.BOTTOM_Y >= TERRAIN.MIN_SURFACE_Y or TERRAIN.TOP_Y <= TERRAIN.MAX_SURFACE_Y then
		error("[MapGenerationValidator] Terrain vertical bounds do not contain the configured surface range", 2)
	end
	if TERRAIN.MIN_SURFACE_Y > TERRAIN.BASE_SURFACE_Y or TERRAIN.BASE_SURFACE_Y > TERRAIN.MAX_SURFACE_Y then
		error("[MapGenerationValidator] Terrain surface heights are ordered incorrectly", 2)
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
	expectPositiveInteger(
		MAP.FEATURES.PLACEMENT_ATTEMPTS_PER_FEATURE,
		"MAP_GENERATION.FEATURES.PLACEMENT_ATTEMPTS_PER_FEATURE"
	)
	validateFeatureConfig()
	expectPositiveInteger(PLACEMENT.POI_ATTEMPTS_PER_INSTANCE, "MAP_GENERATION.PLACEMENT.POI_ATTEMPTS_PER_INSTANCE")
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
	expectPositive(GameConfig.OXYGEN.DRAIN_PER_SECOND, "OXYGEN.DRAIN_PER_SECOND")
	expectPositive(GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER, "OXYGEN.SPRINT_DRAIN_MULTIPLIER")
	expectPositive(GameConfig.SPRINT.SPRINT_SPEED, "SPRINT.SPRINT_SPEED")
	validatePOICatalogConfig()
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
	if #MAP.ORE_REGIONS ~= 7 then
		error("[MapGenerationValidator] The initial mining balance requires exactly seven ore regions", 2)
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

local function getMaximumRequiredContentRadius(revealLevel: number): number
	local outsideTravelStuds = GameConfig.OXYGEN.MAX
		/ (GameConfig.OXYGEN.DRAIN_PER_SECOND * GameConfig.OXYGEN.SPRINT_DRAIN_MULTIPLIER)
		* GameConfig.SPRINT.SPRINT_SPEED
		* 0.5
		* (1 - PLACEMENT.REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO)
	return WorldGeometry.GetPhysicalShieldRadius(revealLevel) + outsideTravelStuds
end

local function validatePOISlopes(
	manifest: WorldManifest,
	registry: Registry,
	baseSampler: Sampler,
	finalSampler: Sampler
)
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
				if distance > getMaximumRequiredContentRadius(poi.revealLevel) then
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
	end
end

local function validateTerrainGrid(manifest: WorldManifest, sampler: Sampler, step: number)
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
				local slope = sampler:GetSlopeDegrees(x, z)
				if not isFinite(slope) or slope > TERRAIN.MAX_GENERAL_SLOPE_DEGREES + 0.01 then
					error(`[MapGenerationValidator] Terrain slope {slope} exceeds limit at ({x}, {z})`, 2)
				end
			end
			zOffset += step
		end
		xOffset += step
	end
end

local function validateRaidCorridors(manifest: WorldManifest, sampler: Sampler)
	local halfWidth = PLACEMENT.RAID_CORRIDOR_WIDTH_STUDS * 0.5
	for _, direction in manifest.raidDirections do
		local perpendicular = Vector2.new(-direction.Y, direction.X)
		for lateral = -halfWidth, halfWidth, halfWidth do
			for along = TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN.VOXEL_RESOLUTION_STUDS, PLACEMENT.RAID_CORRIDOR_LENGTH_STUDS, TERRAIN.VOXEL_RESOLUTION_STUDS do
				local point = manifest.center + direction * along + perpendicular * lateral
				local slope = sampler:GetSlopeDegrees(point.X, point.Y)
				if not isFinite(slope) or slope > TERRAIN.MAX_RAID_CORRIDOR_SLOPE_DEGREES + 0.25 then
					error(
						`[MapGenerationValidator] Raid corridor slope {slope} exceeds limit at ({point.X}, {point.Y})`,
						2
					)
				end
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
)
	if gridStep ~= nil and (not isFinite(gridStep) or gridStep <= 0 or gridStep % 1 ~= 0) then
		error("[MapGenerationValidator] Terrain validation grid step must be a positive integer", 2)
	end
	validatePOISlopes(manifest, registry, baseSampler, finalSampler)
	validateTerrainGrid(manifest, finalSampler, gridStep or 16)
	validateRaidCorridors(manifest, finalSampler)
end

return table.freeze(MapGenerationValidator)
