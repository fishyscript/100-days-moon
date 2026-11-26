--!strict

local DecorCatalog = require(script.Parent:WaitForChild("DecorCatalog"))
local FormationCatalog = require(script.Parent:WaitForChild("FormationCatalog"))
local RegionCatalog = require(script.Parent:WaitForChild("RegionCatalog"))
local ResourceCatalog = require(script.Parent:WaitForChild("ResourceCatalog"))
local CrashedProbeConfig = require(script.Parent:WaitForChild("CrashedProbeConfig"))
local ExplorationPhase2Config = require(script.Parent:WaitForChild("ExplorationPhase2Config"))

-- "FlatParts": the run map is flat anchored plates (FlatGroundWriter, docs/specs/flat-ground.md).
-- "Terrain": the generated voxel Terrain. Setting "Terrain" here is the whole rollback; nothing
-- Terrain is saved in the place.
local GROUND_MODE: "FlatParts" | "Terrain" = "FlatParts"
local FLAT_GROUND_VERSION_OFFSET = 10

local MapGenerationConfig = {
	-- 15: rescue sites chosen by position around the camp, 7 astronauts (2026-11-14).
	-- 16: the Crashed Probe, an ungraded level-1 site (2026-11-18), only when it is enabled
	-- (CrashedProbeConfig.ENABLED); with it off the world is generation 15's.
	-- 17: the Lava Tube and the Alien Nest, two hosted sites on graded pads (2026-11-20), only
	-- when they are enabled (ExplorationPhase2Config.SITES_ENABLED); with them off the version is
	-- the Probe's. The Probe ships on, so 17 means the Probe plus both sites; with the sites on and
	-- the Probe off it is still 17, and only the digest tells those worlds apart.
	-- +10 on the flat part ground (GROUND_MODE "FlatParts", 2026-11-25): the same seed builds a
	-- different, flat world, so 27 is generation 17 on flat ground.
	GENERATION_VERSION = (
		if ExplorationPhase2Config.SITES_ENABLED then 17 elseif CrashedProbeConfig.ENABLED then 16 else 15
	) + (if GROUND_MODE == "FlatParts" then FLAT_GROUND_VERSION_OFFSET else 0),
	-- 9: the Crashed Probe's template (code-built placeholder until a model is installed).
	-- 10: the Lava Tube's and the Alien Nest's templates (code-built placeholders until installed).
	ASSET_SET_VERSION = if ExplorationPhase2Config.SITES_ENABLED then 10 elseif CrashedProbeConfig.ENABLED then 9 else 8,
	SEED_OVERRIDE_ATTRIBUTE = "WorldSeedOverride",
	GROUND_MODE = GROUND_MODE,
	FLAT_GROUND_VERSION_OFFSET = FLAT_GROUND_VERSION_OFFSET,
	FLAT_GROUND = {
		FOLDER_NAME = "Ground",
		PLATES_FOLDER_NAME = "Plates",
		BACKSTOP_FOLDER_NAME = "Backstop",
		EDGE_RING_FOLDER_NAME = "EdgeRing",
		CAVES_FOLDER_NAME = "Caves",
		-- The camp's grounded height: Terrain mode grounds the camp on TERRAIN.BASE_SURFACE_Y (32).
		SURFACE_Y = 32,
		-- 128-stud plates on a grid whose corners sit on the generator, so every 64-stud fog-chunk
		-- line is a plate edge or a plate's midline (decision C1(a)).
		PLATE_STUDS = 128,
		PLATE_THICKNESS_STUDS = 4,
		-- One thin layer right under the plates so nothing falls through a seam; split to fit the
		-- 2048-stud part limit and cut away under the caves.
		BACKSTOP_THICKNESS_STUDS = 2,
		MAX_PART_STUDS = 2048,
		MATERIAL = Enum.Material.Rock,
		-- The Terrain palette's regolith variant (TERRAIN.MATERIAL_PALETTE); MaterialVariants work on parts.
		MATERIAL_VARIANT = "LunarV3_Regolith",
		BASE_COLOR = Color3.new(1, 1, 1),
		-- Seeded per-plate shift: darker by up to VALUE_JITTER, warmer or cooler by up to TINT_JITTER.
		VALUE_JITTER = 0.08,
		TINT_JITTER = 0.025,
		PARTS_PER_YIELD = 96,
		-- Decision C2(a): a low ring of wedges just outside the level-5 reveal boundary, cosmetic.
		EDGE_RING = {
			ENABLED = true,
			INSET_STUDS = 16,
			HEIGHT_STUDS = 8,
			SEGMENT_STUDS = 48,
			-- One colour for every wedge (neighbours overlap, so per-wedge colours would flicker).
			COLOR = Color3.new(0.96, 0.96, 0.96),
		},
		-- Decor and imported rocks keep clear of the base and the raid routes.
		CLEAR_PATHS = {
			-- Added to the level-1 physical shield radius.
			BASE_MARGIN_STUDS = 24,
			-- Added to half of each route's width.
			RAID_ROUTE_MARGIN_STUDS = 6,
		},
		-- Decision C3(a): the two chambers become part shells sunk below the plates.
		CAVES = {
			CRIMSON_ENABLED = true,
			WALL_THICKNESS_STUDS = 3,
			FLOOR_THICKNESS_STUDS = 2,
			RAMP_THICKNESS_STUDS = 1.5,
			RAMP_SLOPE_DEGREES = 40,
			-- Clear height over the ramp before it passes under the plates.
			HEADROOM_STUDS = 7,
			CAP_STUDS = 3,
			-- Fill tiles around an opening; walls must be thicker than a tile's diagonal.
			OPENING_TILE_STUDS = 2,
			SAMPLE_STEP_STUDS = 0.5,
			MATERIAL = Enum.Material.Rock,
			MATERIAL_VARIANT = "LunarV3_Regolith",
			COLOR = Color3.fromRGB(196, 190, 182),
		},
	},
	RECOVERY = {
		-- Shuffled per server; pool size does not increase the retry budget.
		-- Every seed here must build in both ground modes at party sizes 1 and 6
		-- (tools/world-generation/run-fallback-seed-tests.mjs). 528065038 and 2147483629 failed on
		-- flat ground and were replaced by 14 and 11 (2026-11-26).
		FALLBACK_SEEDS = { 104729, 8675309, 31415926, 151091449, 14, 16180339, 11, 2 },
		MAX_FALLBACK_ATTEMPTS = 3,
		LOADING_TIMEOUT_SECONDS = 120,
	},
	ATTRIBUTES = {
		SEED = "WorldSeed",
		REQUESTED_SEED = "WorldRequestedSeed",
		ATTEMPT = "WorldGenerationAttempt",
		FALLBACK_USED = "WorldGenerationFallbackUsed",
		LAST_FAILURE_STAGE = "WorldGenerationLastFailureStage",
		GENERATION_VERSION = "WorldGenerationVersion",
		ASSET_SET_VERSION = "WorldAssetSetVersion",
		STATE = "WorldGenerationState",
		DIGEST = "WorldManifestDigest",
		GENERATION_SECONDS = "WorldGenerationSeconds",
		MANIFEST_SECONDS = "WorldManifestSeconds",
		PLAYABLE_SECONDS = "WorldPlayableSeconds",
		READY_SECONDS = "WorldReadySeconds",
		SLOWEST_CHUNK_SECONDS = "WorldGenerationSlowestChunkSeconds",
		LEVEL_READY_PREFIX = "WorldRevealLevelReady_",
		LEVEL_READY_SECONDS_PREFIX = "WorldRevealLevelReadySeconds_",
		DIAGNOSTIC_MODE = "WorldDiagnosticMode",
		DIAGNOSTICS_ENABLED = "WorldDiagnosticsEnabled",
		REVEAL_HINT = "WorldRevealHint",
		REVEAL_HINT_REVISION = "WorldRevealHintRevision",
	},
	DISCOVERY = {
		PLAYER_NOTICE_ATTRIBUTE = "WorldResourceDiscoveryNotice",
		PLAYER_NOTICE_REVISION_ATTRIBUTE = "WorldResourceDiscoveryRevision",
		TITLE_PREFIX = "DISCOVERED // ",
	},
	STATES = {
		-- Compatibility alias for systems migrating from V2 in this same change.
		LOADING = "Initializing",
		INITIALIZING = "Initializing",
		MANIFEST_READY = "ManifestReady",
		WRITING_PLAYABLE_AREA = "WritingPlayableArea",
		PLAYABLE = "Playable",
		WRITING_OUTER_WORLD = "WritingOuterWorld",
		READY = "Ready",
		FAILED = "Failed",
	},
	OWNED_ATTRIBUTE = "MapGenerationOwned",
	RUNTIME_FOLDER_NAME = "Generated",
	POI_RUNTIME_FOLDER_NAME = "POIs",
	DECOR_RUNTIME_FOLDER_NAME = "Decor",
	ASSETS = {
		ROOT_FOLDER_NAME = "Assets",
		POI_FOLDER_NAME = "POIs",
		DECOR_FOLDER_NAME = "MapDecor",
		REQUIRED_DECOR_FOLDERS = { "Rocks", "Debris", "Landmarks" },
		DECOR_FOLDER_BY_FAMILY = {
			RegolithBoulders = "Rocks",
			BasaltShards = "Rocks",
			EjectaSlabs = "Rocks",
			MetallicMeteoriteFragments = "Rocks",
			RockfallClusters = "Rocks",
			RidgeOutcrops = "Landmarks",
			FractureOutcrops = "Landmarks",
			CraterRimOutcrops = "Landmarks",
			IndustrialDebris = "Debris",
		},
		PREFAB_SCHEMA_VERSION = 1,
		POSITION_TOLERANCE_STUDS = 0.01,
		ORIENTATION_DOT_TOLERANCE = 0.0001,
		PLACEMENT_ROOT_NAME = "PlacementRoot",
		FOOTPRINT_NAME = "Footprint",
		VISUALS_FOLDER_NAME = "Visuals",
		COLLISION_FOLDER_NAME = "Collision",
		OPTIONAL_CAVE_FOLDER_NAME = "OptionalCave",
		SOCKETS_FOLDER_NAME = "Sockets",
		SOCKET_FOLDER_NAMES = {
			"Entrances",
			"EnemySpawns",
			"LootSpawns",
			"ConsumableSpawns",
			"AstronautSpawns",
			"OreRegions",
		},
		OPTIONAL_SOCKET_FOLDER_NAMES = {
			"NarrativeProps",
			"GameplaySockets",
		},
	},
	CENTRAL_CAMP = {
		AUTHORED_GROUND_Y = 2.5,
		ROOTS = {
			{ parent = "GameMap", name = "Generator", expectedClass = "Model", required = true },
			{ parent = "GameMap", name = "GeneratorMarker", expectedClass = "BasePart", required = true },
			{ parent = "GameMap", name = "ShieldVisual", expectedClass = "Model", required = true },
			{ parent = "GameMap", name = "CraftArea", expectedClass = "Folder", required = true },
			{ parent = "GameMap", name = "Cams", expectedClass = "Folder", required = true },
			{ parent = "GameMap", name = "PlayerSpawns", expectedClass = "Folder", required = true },
			{
				parent = "GameMap",
				name = "OpeningFuelSpawns",
				expectedClass = "Folder",
				required = false,
			},
			{
				parent = "GameMap",
				name = "OpeningPresentation",
				expectedClass = "Model",
				required = false,
			},
			{ parent = "Workspace", name = "DELETERIG", expectedClass = "BasePart", required = true },
			{
				parent = "GameMap",
				name = "GeneratorVisualAnchor",
				expectedClass = "BasePart",
				required = false,
			},
			{
				parent = "GameMap",
				name = "GeneratorCollision",
				expectedClass = "BasePart",
				required = false,
			},
			{ parent = "GameMap", name = "FuelIntake", expectedClass = "BasePart", required = false },
		},
	},
	TERRAIN = {
		VOXEL_RESOLUTION_STUDS = 4,
		VOXEL_SURFACE_OFFSET_STUDS = 1.5,
		CHUNK_SIZE_STUDS = 128,
		BACKING_MARGIN_STUDS = 64,
		BOTTOM_Y = -32,
		TOP_Y = 112,
		BASE_SURFACE_Y = 32,
		MIN_SURFACE_Y = 8,
		MAX_SURFACE_Y = 104,
		MAX_GENERAL_SLOPE_DEGREES = 35,
		MAX_FEATURE_SLOPE_DEGREES = 24,
		MAX_RAID_CORRIDOR_SLOPE_DEGREES = 12,
		TARGET_RAID_CORRIDOR_SLOPE_DEGREES = 8,
		CRATER_RIM_BLEND_RATIO = 0.25,
		DEFAULT_FORMATION_RIM_BLEND_RATIO = 0.28,
		FRACTURE_INFLUENCE_WIDTH_RATIO = 1.35,
		CENTRAL_RESERVE_RADIUS_STUDS = 56,
		CENTRAL_BLEND_WIDTH_STUDS = 28,
		REGIONAL_AMPLITUDE_STUDS = 12,
		INNER_REGIONAL_AMPLITUDE_STUDS = 6,
		INNER_BROAD_AMPLITUDE_STUDS = 9,
		RELIEF_BLEND_START_RADIUS_STUDS = 400,
		RELIEF_BLEND_END_RADIUS_STUDS = 640,
		REGIONAL_WAVELENGTH_STUDS = 640,
		BROAD_AMPLITUDE_STUDS = 12,
		BROAD_WAVELENGTH_STUDS = 288,
		DETAIL_AMPLITUDE_STUDS = 2.25,
		DETAIL_WAVELENGTH_STUDS = 60,
		-- V2 compatibility aliases. New sampling uses Regional/Broad/Detail.
		MACRO_AMPLITUDE_STUDS = 9,
		MACRO_WAVELENGTH_STUDS = 288,
		POI_PAD_BLEND_STUDS = 10,
		CAMP_MATERIAL = Enum.Material.Slate,
		CAMP_MATERIAL_RADIUS_STUDS = 96,
		PRIMARY_MATERIAL = Enum.Material.Rock,
		HIGHLAND_MATERIAL = Enum.Material.Slate,
		DARK_MATERIAL = Enum.Material.Basalt,
		ALTERED_MATERIAL = Enum.Material.CrackedLava,
		MATERIAL_PALETTE = {
			{ material = Enum.Material.Slate, color = Color3.new(1, 1, 1), variantName = "LunarV3_Bedrock" },
			{ material = Enum.Material.Rock, color = Color3.new(1, 1, 1), variantName = "LunarV3_Regolith" },
			{ material = Enum.Material.Basalt, color = Color3.new(1, 1, 1), variantName = "LunarV3_Basalt" },
			{ material = Enum.Material.CrackedLava, color = Color3.new(1, 1, 1), variantName = "LunarV3_Altered" },
		},
		-- Smooth Terrain cannot alpha-blend materials. Formation footprints use
		-- this seeded transition band to create a soft, irregular material seam.
		MATERIAL_BLEND_WIDTH_STUDS = 20,
		MATERIAL_BLEND_NOISE_WAVELENGTH_STUDS = 28,
		CHUNKS_PER_YIELD = 1,
		TARGET_MAX_CHUNK_SECONDS = 0.1,
		TARGET_MAX_PLAYABLE_STUDIO_SECONDS = 10,
		TARGET_MAX_TOTAL_STUDIO_SECONDS = 22,
	},
	SHIELD_BOUNDARY_TERRAIN = {
		ENABLED = true,
		CREST_INSET_STUDS = { 24, 36, 36, 36, 48 },
		WIDTH_STUDS = { 80, 112, 128, 176, 256 },
		HEIGHT_STUDS = { 4.5, 6.25, 7, 9.5, 14 },
		RADIUS_VARIATION_STUDS = { 4, 7, 10, 14, 18 },
		ANGULAR_NOISE_FREQUENCY = 2.25,
		PROFILE_NOISE_FREQUENCY = 4.5,
		MINIMUM_ARC_HEIGHT_RATIO = 0.62,
		-- Broad low sectors keep the shield highlands from reading as complete
		-- concentric rings. They are fitted between, and kept clear of, passes.
		ARC_BREAK_COUNT = { 1, 2, 2, 3, 3 },
		ARC_BREAK_CORE_WIDTH_STUDS = { 48, 80, 112, 128, 224 },
		ARC_BREAK_FEATHER_WIDTH_STUDS = { 32, 48, 64, 80, 128 },
		ARC_BREAK_MINIMUM_HEIGHT_RATIO = 0.04,
		ARC_BREAK_PASS_CLEARANCE_STUDS = { 16, 24, 32, 48, 64 },
		ARC_BREAK_CENTER_JITTER_RATIO = 0.12,
		PASS_COUNT = { 3, 3, 4, 4, 5 },
		PASS_WIDTH_STUDS = { 64, 96, 128, 176, 256 },
		-- A truly flat center separates each irregular ridge span into a distinct
		-- crescent instead of leaving a faint continuous ring through the pass.
		PASS_MINIMUM_HEIGHT_RATIO = 0,
		PASS_CORE_WIDTH_RATIO = 0.15,
		PASS_ANGLE_JITTER_RATIO = 0.2,
		MATERIAL = Enum.Material.Slate,
		MATERIAL_WEIGHT_THRESHOLD = 0.42,
	},
	PROGRESSIVE = {
		-- Manifest work between scheduler yields. Each yield costs a frame, and players are on
		-- the loading screen throughout, so longer slices cut waiting without a visible
		-- hitch: 0.08 s spent about 3.9 s yielding in a Studio build, 0.25 s about 1.9 s.
		MANIFEST_COMPUTE_SLICE_SECONDS = 0.25,
		PLAYABLE_RADIUS_STUDS = 272,
		PLAYABLE_REVEAL_LEVEL = 2,
		OUTER_CHUNKS_PER_YIELD = 1,
		READINESS_POLL_SECONDS = 0.1,
		REVEAL_WAIT_WARNING_SECONDS = 2,
	},
	SUBSURFACE = {
		MINIMUM_BASEPLATE_CLEARANCE_STUDS = 4,
		MINIMUM_ROOF_THICKNESS_STUDS = 3,
		ROOF_SAFETY_MARGIN_STUDS = 1,
		INNER_TUNNEL_HEIGHT_STUDS = 14,
		RAID_ROUTE_CLEARANCE_STUDS = 8,
		POI_CLEARANCE_STUDS = 10,
		DRILL_CHAMBER_SIZE = Vector3.new(42, 16, 42),
		CRIMSON_CHAMBER_SIZE = Vector3.new(56, 22, 56),
		DRILL_CHAMBER_DEPTH_STUDS = 28,
		CRIMSON_CHAMBER_DEPTH_STUDS = 34,
		CRIMSON_FLOOR_DEPTH_STUDS = 20,
		DRILL_ENTRANCE_WIDTH_STUDS = 16,
		CRIMSON_ENTRANCE_WIDTH_STUDS = 24,
		CONTENT = {
			WALL_SOCKET_INSET_STUDS = 0.75,
			WALL_SOCKET_HEIGHT_STUDS = 5,
			WALL_STANDING_OFFSET_STUDS = 6,
			CRIMSON_FOCAL_DEPTH_STUDS = 8,
			CRIMSON_STANDING_OFFSET_STUDS = 8,
			MINIMUM_VERTICAL_CLEARANCE_STUDS = 3,
			SOCKET_SURFACE_TOLERANCE_STUDS = 1,
			RESOURCE_SNAP_DISTANCE_STUDS = 6,
			RESOURCE_NORMAL_DOT_TOLERANCE = 0.35,
			AXIS_ALIGNMENT_DOT_MINIMUM = 0.9,
			ORTHOGONAL_DOT_MAXIMUM = 0.1,
			INDUSTRIAL_SUPPORT_LOCAL_Z = { -10, 10 },
			INDUSTRIAL_PROP_LOCAL_LAYOUT = {
				{ x = -12, z = -11, yawDegrees = 18, variantIndex = 6 },
				{ x = 12, z = -11, yawDegrees = -12, variantIndex = 1 },
				{ x = -12, z = 10, yawDegrees = 76, variantIndex = 3 },
				{ x = 12, z = 11, yawDegrees = -32, variantIndex = 4 },
				{ x = -9, z = 0, yawDegrees = 4, variantIndex = 7 },
				{ x = 10, z = 1, yawDegrees = 103, variantIndex = 2 },
			},
		},
		MAXIMUM_CAVES_PER_LEVEL = 1,
		MAXIMUM_OPERATIONS_PER_CAVE = 4,
		MAXIMUM_OPERATIONS_PER_LEVEL = 4,
	},
	DIAGNOSTICS = {
		DEFAULT_ENABLED_IN_STUDIO = false,
		DEFAULT_MODE = "Formations",
		MAXIMUM_REJECTION_MARKERS = 48,
		MAXIMUM_REJECTION_RADIUS_STUDS = 32,
		TERRAIN_REGION_RADIAL_SAMPLE_COUNT = 6,
		TERRAIN_REGION_ANGULAR_SAMPLE_COUNT = 12,
		TERRAIN_REGION_MARKER_SIZE_STUDS = 12,
		MODES = {
			"Off",
			"Formations",
			"Sectors",
			"RaidRoutes",
			"Resources",
			"Decor",
			"ShieldBoundaries",
			"POIExclusionZones",
			"RockPlacementBounds",
			"RejectedRockPlacements",
			"TerrainRegionTypes",
			"Caves",
			"Readiness",
		},
	},
	FEATURES = {
		ORDER = { "FlatBasin", "ShallowCrater", "LowRidge", "ShallowTrench" },
		PLACEMENT_ATTEMPTS_PER_FEATURE = 96,
		EDGE_MARGIN_STUDS = 32,
		FlatBasin = {
			densityPerMillionSquareStuds = 1.5,
			minimumRadiusStuds = 48,
			maximumRadiusStuds = 112,
		},
		ShallowCrater = {
			densityPerMillionSquareStuds = 7,
			minimumRadiusStuds = 28,
			maximumRadiusStuds = 88,
			minimumMagnitudeStuds = 4,
			maximumMagnitudeStuds = 14,
			minimumRimStuds = 2,
			maximumRimStuds = 6,
		},
		LowRidge = {
			densityPerMillionSquareStuds = 3,
			minimumLengthStuds = 96,
			maximumLengthStuds = 240,
			minimumWidthStuds = 28,
			maximumWidthStuds = 64,
			minimumMagnitudeStuds = 6,
			maximumMagnitudeStuds = 18,
		},
		ShallowTrench = {
			densityPerMillionSquareStuds = 2,
			minimumLengthStuds = 120,
			maximumLengthStuds = 280,
			minimumWidthStuds = 24,
			maximumWidthStuds = 52,
			minimumMagnitudeStuds = 4,
			maximumMagnitudeStuds = 12,
		},
	},
	PLACEMENT = {
		POI_CANDIDATE_POOL_SIZE = 1280,
		POI_FULL_SAFETY_CHECK_CAP = 192,
		POI_FALLBACK_BOUNDARY_ANGLE_STEPS = 13,
		POI_FALLBACK_BOUNDARY_YAW_STEPS = 5,
		POI_FALLBACK_INTERSECTION_MARGIN_RATIO = 0.02,
		POI_FALLBACK_MAX_YAW_DEGREES = 24,
		ORE_REGION_PLACEMENT_ATTEMPTS = 192,
		ORE_REGION_CLEARANCE_STUDS = 8,
		ORE_FALLBACK_BASIN_PADDING_STUDS = 16,
		POI_EDGE_MARGIN_STUDS = 8,
		DEFAULT_MINIMUM_SPACING_STUDS = 160,
		CENTRAL_EXCLUSION_RADIUS_STUDS = 120,
		RAID_CORRIDOR_WIDTH_STUDS = 36,
		RAID_CORRIDOR_CORE_BUFFER_STUDS = 2,
		RAID_CORRIDOR_SHOULDER_STUDS = 24,
		RAID_CORRIDOR_TERRAIN_BLEND_WIDTH_STUDS = 24,
		RAID_CORRIDOR_FORMATION_BLEND_WIDTH_STUDS = 80,
		RAID_CORRIDOR_LENGTH_STUDS = 180,
		RAID_CORRIDOR_END_BLEND_STUDS = 32,
		RAID_ROUTE_CONTROL_POINT_COUNT = 7,
		RAID_ROUTE_MAX_LATERAL_OFFSET_STUDS = 14,
		RAID_ROUTE_POSITION_TOLERANCE_STUDS = 0.01,
		RAID_ROUTE_SAMPLE_SPACING_STUDS = 16,
		RAID_MARKER_HEIGHT_ABOVE_GROUND_STUDS = 4.75,
		MAX_ENTRANCE_GROUND_OFFSET_STUDS = 4,
		-- An ungraded site (POIManifestEntry.gradesTerrain = false) is tilted to the ground's
		-- average slope across its footprint and set this far into it, so no edge floats.
		UNGRADED_POI_SINK_STUDS = 0.2,
		REQUIRED_CONTENT_OXYGEN_RESERVE_RATIO = 0.2,
	},
	ORE_REGIONS = {
		{ id = "StarterSurface", regionType = "StarterSurface", requiredLevel = 1, size = Vector3.new(48, 24, 48) },
		{ id = "SurfaceNorth", regionType = "Surface", requiredLevel = 2, size = Vector3.new(72.5, 24, 48.5) },
		{ id = "SurfaceSouth", regionType = "Surface", requiredLevel = 2, size = Vector3.new(72.5, 24, 48.5) },
		{ id = "SurfaceWest", regionType = "Surface", requiredLevel = 2, size = Vector3.new(72.5, 24, 48.5) },
		{
			id = "Cave",
			regionType = "Cave",
			requiredLevel = 3,
			size = Vector3.new(56, 24, 56),
			preferredPOIId = "AbandonedDrillSite",
			preferredSocketName = "OreRegion_01",
		},
		{ id = "Crater", regionType = "Crater", requiredLevel = 4, size = Vector3.new(60, 24, 60) },
		{ id = "DeepCrater", regionType = "DeepCrater", requiredLevel = 5, size = Vector3.new(60, 24, 60) },
	},
	CONTENT = {
		ASTRONAUT_COUNT = 7,
		CONSUMABLE_COUNT = 10,
		MAX_LIVING_POI_ENEMIES = 4,
		ENCOUNTER_MINIMUM_DAY = 2,
		ENCOUNTER_SCAN_INTERVAL_SECONDS = 0.5,
		ENCOUNTER_RETRY_SECONDS = 2,
		DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS = 72,
		ASTRONAUT_TAG = "AstronautSpawn",
		DEFAULT_ASTRONAUT_VARIANT = "Default",
		DEFAULT_ASTRONAUT_SPAWN_WEIGHT = 1,
	},
	TESTS = {
		SEED_SWEEP_COUNT = 250,
		REPRESENTATIVE_SEEDS = {
			104729,
			151091449,
			528065038,
			8675309,
			31415926,
			16180339,
			2147483629,
			2,
			10,
			12,
			18,
			23,
			25,
			35,
			51,
			59,
			66,
			71,
		},
		RANDOM_TERRAIN_SAMPLES_PER_SEED = 96,
		REPRESENTATIVE_GRID_STEP_STUDS = 16,
	},
	REGIONS = RegionCatalog,
	FORMATIONS = FormationCatalog,
	RESOURCES = ResourceCatalog,
	DECOR = DecorCatalog,
}

return table.freeze(MapGenerationConfig)
