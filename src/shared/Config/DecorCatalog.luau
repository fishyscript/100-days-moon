--!strict

export type DecorFamilyId =
	"RegolithBoulders"
	| "BasaltShards"
	| "EjectaSlabs"
	| "MetallicMeteoriteFragments"
	| "RidgeOutcrops"
	| "FractureOutcrops"
	| "CraterRimOutcrops"
	| "RockfallClusters"
	| "Craterlets"
	| "IndustrialDebris"
export type CollisionClass = "None" | "Simplified" | "Cover"
-- One invisible box in a decor template's frame (PlacementRoot at the origin, before the
-- placement's scale). Rotation is CFrame.Angles(x, y, z) in degrees.
export type ColliderSpec = { size: { number }, position: { number }, rotationDegrees: { number }? }
export type RockAssemblyType =
	"CraterEjecta"
	| "CompactRidge"
	| "RidgeFeature"
	| "LocalOutcrop"
	| "BoulderField"
	| "SightlineFormation"

local DecorCatalog = {
	ROCK_ASSETS = {
		SHARED_MATERIAL_ATTRIBUTE = "LunarSharedMaterial",
		MATERIAL_FAMILY_ATTRIBUTE = "LunarMaterialFamily",
		SHARED_MATERIAL_SCALE = 1,
		SHARED_MATERIAL_COLOR = Color3.new(1, 1, 1),
		FAMILY_MATERIAL_PREFERENCES = {
			RegolithBoulders = { "regolith", "bedrock" },
			BasaltShards = { "basalt" },
			EjectaSlabs = { "bedrock", "regolith" },
			MetallicMeteoriteFragments = { "basalt", "bedrock" },
			RidgeOutcrops = { "bedrock" },
			FractureOutcrops = { "basalt" },
			CraterRimOutcrops = { "bedrock", "regolith" },
			RockfallClusters = { "bedrock", "basalt", "regolith" },
		},
		ASSEMBLIES = {
			-- Required-core entries form a contiguous semantic prefix. Their
			-- controlled overlap is narrower than ordinary decor separation and is
			-- still bounded against the authored visual envelopes.
			REQUIRED_CORE_MINIMUM_SEPARATION_RATIO = 0.25,
			CROSS_CLUSTER_LOOSE_CORE_MINIMUM_SEPARATION_RATIO = 0.15,
			REQUIRED_CORE_ROLES = {
				SightlineFormation = {
					Landmark = true,
					SightlineShoulder = true,
					SightlineCoreFoot = true,
				},
			},
			FORMATION_OVERRIDES_BY_LEVEL = {
				[1] = { LowRidge = "CompactRidge" },
			},
			ORDER = {
				"CraterEjecta",
				"CompactRidge",
				"RidgeFeature",
				"LocalOutcrop",
				"BoulderField",
				"SightlineFormation",
			},
			DEFINITIONS = {
				-- Recipes cover the full ten-placement catalog maximum, so every
				-- selected prefix has an explicit category and role. Final post-resource
				-- placement safety uses each ordinal's exact category envelope.
				CraterEjecta = {
					{ role = "RimAnchor", category = "Loose_Medium", requiredCore = true },
					{ role = "EjectaFragment", category = "Loose_Small", requiredCore = true },
					{ role = "OuterScatter", category = "Loose_Small", requiredCore = true },
					{ role = "EjectaFragment", category = "Loose_Small", requiredCore = true },
					{ role = "SecondaryAnchor", category = "Loose_Medium" },
					{ role = "EjectaFragment", category = "Loose_Small" },
					{ role = "OuterScatter", category = "Loose_Small" },
					{ role = "OutwardSlab", category = "Formation_Low" },
					{ role = "OuterScatter", category = "Loose_Small" },
					{ role = "EjectaFragment", category = "Loose_Small" },
				},
				-- A smaller spine fits the starter band without reducing route or camp clearance.
				CompactRidge = {
					{ role = "Spine", category = "Loose_Medium", requiredCore = true },
					{ role = "Shoulder", category = "Loose_Medium", requiredCore = true },
					{ role = "Scree", category = "Loose_Small", requiredCore = true },
					{ role = "Scree", category = "Loose_Small", requiredCore = false },
					{ role = "Support", category = "Loose_Medium", requiredCore = false },
					{ role = "UprightShard", category = "Loose_Upright", requiredCore = false },
					{ role = "Scree", category = "Loose_Small", requiredCore = false },
					{ role = "LowerShoulder", category = "Formation_Low", requiredCore = false },
					{ role = "Scree", category = "Loose_Small", requiredCore = false },
					{ role = "Scree", category = "Loose_Small", requiredCore = false },
				},
				RidgeFeature = {
					{ role = "Spine", category = "Formation_Medium", requiredCore = true },
					{ role = "Shoulder", category = "Loose_Medium", requiredCore = true },
					{ role = "Scree", category = "Loose_Small", requiredCore = true },
					{ role = "Scree", category = "Loose_Small" },
					{ role = "Support", category = "Loose_Medium" },
					{ role = "UprightShard", category = "Loose_Upright" },
					{ role = "Scree", category = "Loose_Small" },
					{ role = "LowerShoulder", category = "Formation_Low" },
					{ role = "Scree", category = "Loose_Small" },
					{ role = "Scree", category = "Loose_Small" },
				},
				LocalOutcrop = {
					{ role = "OutcropCore", category = "Formation_Low", requiredCore = true },
					{ role = "FootRock", category = "Loose_Medium", requiredCore = true },
					{ role = "ChipScatter", category = "Loose_Small", requiredCore = true },
					{ role = "ChipScatter", category = "Loose_Small", requiredCore = true },
					{ role = "ChipScatter", category = "Loose_Small" },
					{ role = "ChipScatter", category = "Loose_Small" },
					{ role = "ChipScatter", category = "Loose_Small" },
					{ role = "ChipScatter", category = "Loose_Small" },
					{ role = "SecondaryFoot", category = "Loose_Medium" },
					{ role = "SecondaryOutcrop", category = "Formation_Low" },
				},
				BoulderField = {
					{ role = "FieldAnchor", category = "Loose_Medium", requiredCore = true },
					{ role = "Satellite", category = "Loose_Medium", requiredCore = true },
					{ role = "SmallScatter", category = "Loose_Small", requiredCore = true },
					{ role = "SmallScatter", category = "Loose_Small", requiredCore = true },
					{ role = "SmallScatter", category = "Loose_Small", requiredCore = true },
					{ role = "SmallScatter", category = "Loose_Small", requiredCore = true },
					{ role = "Satellite", category = "Loose_Medium" },
					{ role = "SmallScatter", category = "Loose_Small" },
					{ role = "OptionalOutcrop", category = "Formation_Low" },
					{ role = "SmallScatter", category = "Loose_Small" },
				},
				SightlineFormation = {
					{ role = "Landmark", category = "Formation_Tall" },
					{ role = "SightlineShoulder", category = "Formation_Medium" },
					-- Support categories retain their already-validated underlying generic
					-- recipe category; these rows declare roles, not forced envelopes.
					{ role = "SightlineCoreFoot" },
					{ role = "SightlineFoot" },
				},
			},
			CRATER_OUTWARD_YAW_JITTER_DEGREES = 8,
			SIGHTLINE_CATEGORY = "Formation_Tall",
			SIGHTLINE_MAXIMUM_COUNT = 1,
		},
		CATEGORY_ORDER = {
			"Formation_Low",
			"Formation_Medium",
			"Formation_Tall",
			"Loose_Small",
			"Loose_Medium",
			"Loose_Upright",
		},
		CATEGORIES = {
			-- These radii are conservative authored-pivot-to-visible-envelope bounds
			-- after each category's maximum scale and tilt, not collision radii.
			Formation_Low = {
				path = { "Rocks", "Formation", "Formation_Low" },
				scale = { minimum = 0.85, maximum = 1.25 },
				burialRatio = { minimum = 0.15, maximum = 0.3 },
				normalAlignmentRatio = 0.58,
				maximumTiltDegrees = 18,
				collisionClass = "None",
				minimumSeparationRatio = 0.65,
				maximumPlacementFootprintRadiusStuds = 24,
			},
			Formation_Medium = {
				path = { "Rocks", "Formation", "Formation_Medium" },
				scale = { minimum = 0.9, maximum = 1.2 },
				burialRatio = { minimum = 0.18, maximum = 0.32 },
				normalAlignmentRatio = 0.42,
				maximumTiltDegrees = 15,
				collisionClass = "Simplified",
				minimumSeparationRatio = 0.8,
				maximumPlacementFootprintRadiusStuds = 24,
			},
			Formation_Tall = {
				path = { "Rocks", "Formation", "Formation_Tall" },
				scale = { minimum = 0.9, maximum = 1.15 },
				burialRatio = { minimum = 0.18, maximum = 0.35 },
				normalAlignmentRatio = 0.22,
				maximumTiltDegrees = 10,
				collisionClass = "Cover",
				minimumSeparationRatio = 1,
				maximumPlacementFootprintRadiusStuds = 38,
			},
			Loose_Small = {
				path = { "Rocks", "Loose", "Loose_Small" },
				scale = { minimum = 0.75, maximum = 1.3 },
				burialRatio = { minimum = 0.1, maximum = 0.3 },
				normalAlignmentRatio = 0.7,
				maximumTiltDegrees = 24,
				collisionClass = "None",
				minimumSeparationRatio = 0.38,
				maximumPlacementFootprintRadiusStuds = 9.25,
			},
			Loose_Medium = {
				path = { "Rocks", "Loose", "Loose_Medium" },
				scale = { minimum = 0.8, maximum = 1.25 },
				burialRatio = { minimum = 0.12, maximum = 0.25 },
				normalAlignmentRatio = 0.62,
				maximumTiltDegrees = 22,
				collisionClass = "None",
				minimumSeparationRatio = 0.3,
				maximumPlacementFootprintRadiusStuds = 10.75,
			},
			Loose_Upright = {
				path = { "Rocks", "Loose", "Loose_Upright" },
				scale = { minimum = 0.85, maximum = 1.15 },
				burialRatio = { minimum = 0.12, maximum = 0.22 },
				normalAlignmentRatio = 0.32,
				maximumTiltDegrees = 12,
				collisionClass = "None",
				minimumSeparationRatio = 0.65,
				maximumPlacementFootprintRadiusStuds = 14.25,
			},
		},
		FAMILY_CATEGORY_WEIGHTS = {
			RegolithBoulders = {
				{ category = "Loose_Medium", weight = 70 },
				{ category = "Loose_Small", weight = 30 },
			},
			BasaltShards = {
				{ category = "Loose_Small", weight = 70 },
				{ category = "Loose_Upright", weight = 30 },
			},
			EjectaSlabs = {
				{ category = "Formation_Low", weight = 65 },
				{ category = "Loose_Medium", weight = 35 },
			},
			MetallicMeteoriteFragments = {
				{ category = "Loose_Small", weight = 75 },
				{ category = "Loose_Medium", weight = 25 },
			},
			RidgeOutcrops = {
				{ category = "Formation_Medium", weight = 100 },
			},
			FractureOutcrops = {
				{ category = "Formation_Medium", weight = 75 },
				{ category = "Loose_Upright", weight = 25 },
			},
			CraterRimOutcrops = {
				{ category = "Formation_Medium", weight = 74 },
				{ category = "Formation_Low", weight = 26 },
			},
			RockfallClusters = {
				{ category = "Loose_Medium", weight = 55 },
				{ category = "Loose_Small", weight = 30 },
				{ category = "Formation_Low", weight = 15 },
			},
		},
		PALETTE = {
			Slate = Color3.fromRGB(95, 113, 126),
			Rock = Color3.fromRGB(109, 119, 136),
			Basalt = Color3.fromRGB(40, 43, 49),
		},
		BRIGHTNESS_MULTIPLIER = { minimum = 0.94, maximum = 1.06 },
		SPATIAL_HASH_CELL_SIZE_STUDS = 48,
		-- IndustrialDebris retains a separate 90-part prefab allowance, so the
		-- imported-rock ceiling reserves that capacity inside the 1,200-part
		-- global decor budget.
		MAXIMUM_GENERATED_PARTS = 1110,
		MAXIMUM_GENERATED_INSTANCES = 420,
	},

	FAMILY_ORDER = {
		"RegolithBoulders",
		"BasaltShards",
		"EjectaSlabs",
		"MetallicMeteoriteFragments",
		"RidgeOutcrops",
		"FractureOutcrops",
		"CraterRimOutcrops",
		"RockfallClusters",
		"Craterlets",
		"IndustrialDebris",
	},

	FAMILIES = {
		RegolithBoulders = {
			templateNames = { "World_RegolithBoulder_A", "World_RegolithBoulder_B", "World_RegolithBoulder_C" },
			habitats = { "DarkRegolithBasin", "MeteoriteScatter", "HighlandPocket", "GeneralTerrain" },
			collisionClass = "Simplified",
			primitivePartBudget = 3,
			maximumMapParts = 162,
			cluster = {
				densityPerMillionSquareStuds = 10,
				minimumCount = 3,
				maximumCount = 7,
				minimumRadiusStuds = 12,
				maximumRadiusStuds = 30,
				minimumSpacingStuds = 5,
				maximumSlopeDegrees = 24,
				sinkDepthStuds = { minimum = 0.5, maximum = 2.2 },
				scale = { minimum = 0.55, maximum = 1.65 },
				normalAlignmentRatio = 0.55,
				yawJitterDegrees = 180,
			},
		},
		BasaltShards = {
			templateNames = { "World_BasaltShard_A", "World_BasaltShard_B", "World_BasaltShard_C" },
			habitats = { "BasaltRidge", "BasaltFracture", "DarkRille", "TrenchWall" },
			collisionClass = "None",
			primitivePartBudget = 3,
			maximumMapParts = 132,
			cluster = {
				densityPerMillionSquareStuds = 8,
				minimumCount = 3,
				maximumCount = 8,
				minimumRadiusStuds = 10,
				maximumRadiusStuds = 24,
				minimumSpacingStuds = 3.5,
				maximumSlopeDegrees = 34,
				sinkDepthStuds = { minimum = 0.25, maximum = 1.4 },
				scale = { minimum = 0.5, maximum = 1.45 },
				normalAlignmentRatio = 0.72,
				yawJitterDegrees = 180,
			},
		},
		EjectaSlabs = {
			templateNames = { "World_EjectaSlab_A", "World_EjectaSlab_B", "World_EjectaSlab_C" },
			habitats = { "PaleEjectaRidge", "PaleEjectaPocket", "ShallowEjectaScatter", "BrokenCraterRim" },
			collisionClass = "None",
			primitivePartBudget = 3,
			maximumMapParts = 100,
			cluster = {
				densityPerMillionSquareStuds = 6,
				minimumCount = 3,
				maximumCount = 7,
				minimumRadiusStuds = 14,
				maximumRadiusStuds = 34,
				minimumSpacingStuds = 5,
				maximumSlopeDegrees = 28,
				sinkDepthStuds = { minimum = 0.35, maximum = 1.25 },
				scale = { minimum = 0.65, maximum = 1.6 },
				normalAlignmentRatio = 0.82,
				yawJitterDegrees = 180,
			},
		},
		MetallicMeteoriteFragments = {
			templateNames = {
				"World_MetallicMeteoriteFragment_A",
				"World_MetallicMeteoriteFragment_B",
				"World_MetallicMeteoriteFragment_C",
			},
			habitats = { "CarbonaceousMeteoriteField", "MetallicBoulder", "MeteoriteScatter" },
			collisionClass = "None",
			primitivePartBudget = 3,
			maximumMapParts = 70,
			cluster = {
				densityPerMillionSquareStuds = 4,
				minimumCount = 3,
				maximumCount = 6,
				minimumRadiusStuds = 10,
				maximumRadiusStuds = 25,
				minimumSpacingStuds = 4,
				maximumSlopeDegrees = 25,
				sinkDepthStuds = { minimum = 0.3, maximum = 1.35 },
				scale = { minimum = 0.55, maximum = 1.4 },
				normalAlignmentRatio = 0.58,
				yawJitterDegrees = 180,
			},
		},
		RidgeOutcrops = {
			templateNames = { "World_RidgeOutcrop_A", "World_RidgeOutcrop_B" },
			habitats = { "BasaltRidge", "ExposedRidgeFace", "HighlandExposure" },
			collisionClass = "Cover",
			primitivePartBudget = 6,
			maximumMapParts = 70,
			cluster = {
				densityPerMillionSquareStuds = 3,
				minimumCount = 1,
				maximumCount = 3,
				minimumRadiusStuds = 16,
				maximumRadiusStuds = 34,
				minimumSpacingStuds = 10,
				maximumSlopeDegrees = 30,
				sinkDepthStuds = { minimum = 1.4, maximum = 4 },
				scale = { minimum = 0.8, maximum = 1.5 },
				normalAlignmentRatio = 0.45,
				yawJitterDegrees = 150,
			},
		},
		FractureOutcrops = {
			templateNames = { "World_FractureOutcrop_A", "World_FractureOutcrop_B" },
			habitats = { "FracturedRilleWall", "BasaltFracture", "DeepFracturePocket", "OuterFracturePocket" },
			collisionClass = "Simplified",
			primitivePartBudget = 6,
			maximumMapParts = 70,
			cluster = {
				densityPerMillionSquareStuds = 3,
				minimumCount = 2,
				maximumCount = 4,
				minimumRadiusStuds = 10,
				maximumRadiusStuds = 24,
				minimumSpacingStuds = 6,
				maximumSlopeDegrees = 38,
				sinkDepthStuds = { minimum = 0.8, maximum = 2.8 },
				scale = { minimum = 0.7, maximum = 1.35 },
				normalAlignmentRatio = 0.8,
				yawJitterDegrees = 165,
			},
		},
		CraterRimOutcrops = {
			templateNames = { "World_CraterRimOutcrop_A", "World_CraterRimOutcrop_B" },
			habitats = { "CraterRim", "BrokenCraterRim", "FreshCraterWall", "LargeCraterWall" },
			collisionClass = "Simplified",
			primitivePartBudget = 6,
			maximumMapParts = 72,
			cluster = {
				densityPerMillionSquareStuds = 3,
				minimumCount = 2,
				maximumCount = 4,
				minimumRadiusStuds = 12,
				maximumRadiusStuds = 28,
				minimumSpacingStuds = 7,
				maximumSlopeDegrees = 32,
				sinkDepthStuds = { minimum = 0.9, maximum = 3 },
				scale = { minimum = 0.75, maximum = 1.45 },
				normalAlignmentRatio = 0.68,
				yawJitterDegrees = 170,
			},
		},
		RockfallClusters = {
			templateNames = { "World_RockfallCluster_A", "World_RockfallCluster_B", "World_RockfallCluster_C" },
			habitats = { "RidgeBaseRockfall", "DeepFracturePocket", "LargeCraterWall", "Escarpment" },
			collisionClass = "Simplified",
			primitivePartBudget = 12,
			maximumMapParts = 108,
			cluster = {
				densityPerMillionSquareStuds = 4,
				minimumCount = 4,
				maximumCount = 10,
				minimumRadiusStuds = 14,
				maximumRadiusStuds = 32,
				minimumSpacingStuds = 3.5,
				maximumSlopeDegrees = 36,
				sinkDepthStuds = { minimum = 0.35, maximum = 2 },
				scale = { minimum = 0.55, maximum = 1.45 },
				normalAlignmentRatio = 0.62,
				yawJitterDegrees = 180,
			},
		},
		Craterlets = {
			templateNames = { "World_Craterlet_A", "World_Craterlet_B", "World_Craterlet_C" },
			habitats = { "GeneralTerrain", "DarkRegolithBasin", "ShallowEjectaScatter" },
			collisionClass = "None",
			primitivePartBudget = 0,
			maximumMapParts = 0,
			terrainStamp = {
				maximumMapStamps = 12,
				profilesByTemplate = {
					World_Craterlet_A = {
						radiusStuds = 6,
						depthStuds = 1.4,
						rimHeightStuds = 0.35,
						rimBlendRatio = 0.38,
					},
					World_Craterlet_B = {
						radiusStuds = 8,
						depthStuds = 1.8,
						rimHeightStuds = 0.45,
						rimBlendRatio = 0.35,
					},
					World_Craterlet_C = {
						radiusStuds = 10,
						depthStuds = 2.2,
						rimHeightStuds = 0.55,
						rimBlendRatio = 0.32,
					},
				},
			},
			cluster = {
				densityPerMillionSquareStuds = 6,
				minimumCount = 1,
				maximumCount = 3,
				minimumRadiusStuds = 8,
				maximumRadiusStuds = 22,
				minimumSpacingStuds = 10,
				maximumSlopeDegrees = 18,
				sinkDepthStuds = { minimum = 0, maximum = 0 },
				scale = { minimum = 0.65, maximum = 1.45 },
				normalAlignmentRatio = 1,
				yawJitterDegrees = 180,
			},
		},
		IndustrialDebris = {
			templateNames = {
				"World_IndustrialDebris_Panel",
				"World_IndustrialDebris_Tube",
				"World_IndustrialDebris_Cable",
				"World_IndustrialDebris_Crate",
				"World_IndustrialDebris_Hull",
				"World_IndustrialDebris_Light",
				"World_IndustrialDebris_Track",
				"World_IndustrialDebris_Beam",
			},
			habitats = { "IndustrialFootprint", "IndustrialExcavation", "DrillExcavation", "DrillSiteChamber" },
			-- Players walked through these (QA, 2026-11-23). The persistent Studio templates
			-- (ServerStorage.Assets.MapDecor.Debris) stay visual-only, CollisionClass "None";
			-- WorldDecorationPublisher adds one box from `generatedColliders` to each placed copy, so
			-- no template needs reinstalling. Each box matches the template's main piece
			-- (PrimitiveWorldAssetFactory.buildIndustrialDebris). Not listed, so walk-through:
			-- Tube and Cable render as 1.1-stud pucks (a Cylinder's diameter is its smaller Y/Z
			-- size), and Beam is the support arch on the drill chamber's centre line, where one box
			-- would close the walkway. Copies under PLACEMENT.TINY_PROP_MAX_AXIS_STUDS, or whose box
			-- stands under PLACEMENT.MINIMUM_COLLIDER_EXPOSED_HEIGHT_STUDS out of the ground, get none.
			collisionClass = "Simplified",
			generatedColliders = {
				World_IndustrialDebris_Panel = {
					size = { 5, 0.6, 3.5 },
					position = { 0, 0.35, 0 },
					rotationDegrees = { 8, 21, -4 },
				},
				World_IndustrialDebris_Hull = {
					size = { 7, 0.6, 4 },
					position = { 0, 0.35, 0 },
					rotationDegrees = { 8, 21, -4 },
				},
				World_IndustrialDebris_Crate = {
					size = { 4.2, 3.4, 4.2 },
					position = { 0, 1.7, 0 },
					rotationDegrees = { 0, 17, 0 },
				},
				World_IndustrialDebris_Light = {
					size = { 3.4, 1.6, 2 },
					position = { 0, 0.8, 0 },
					rotationDegrees = { 8, 31, 0 },
				},
				-- The track plate and its treads (top 0.775 studs).
				World_IndustrialDebris_Track = {
					size = { 3, 0.8, 7 },
					position = { 0, 0.4, 0 },
					rotationDegrees = { 0, 16, 0 },
				},
			} :: { [string]: ColliderSpec },
			primitivePartBudget = 5,
			maximumMapParts = 90,
			cluster = {
				densityPerMillionSquareStuds = 2,
				minimumCount = 4,
				maximumCount = 10,
				minimumRadiusStuds = 10,
				maximumRadiusStuds = 30,
				minimumSpacingStuds = 3,
				maximumSlopeDegrees = 24,
				sinkDepthStuds = { minimum = 0.1, maximum = 1.25 },
				scale = { minimum = 0.75, maximum = 1.25 },
				normalAlignmentRatio = 0.7,
				yawJitterDegrees = 180,
			},
		},
	},

	COLLISION_CLASSES = {
		None = {
			visualCanCollide = false,
			visualCanTouch = false,
			visualCanQuery = false,
			usesSimpleCollider = false,
		},
		Simplified = {
			visualCanCollide = false,
			visualCanTouch = false,
			visualCanQuery = false,
			usesSimpleCollider = true,
			colliderCanCollide = true,
			colliderCanTouch = false,
			colliderCanQuery = true,
			colliderSizeRatio = 0.72,
		},
		Cover = {
			visualCanCollide = false,
			visualCanTouch = false,
			visualCanQuery = false,
			usesSimpleCollider = true,
			colliderCanCollide = true,
			colliderCanTouch = false,
			colliderCanQuery = true,
			colliderSizeRatio = 0.84,
			minimumCoverHeightStuds = 5,
		},
	},

	BUDGETS = {
		TARGET_MINIMUM_PARTS = 690,
		TARGET_MAXIMUM_PARTS = 900,
		HARD_MAXIMUM_PARTS = 1200,
		TYPICAL_PLAYER_VISIBLE_TARGET_PARTS = 180,
		BUDGET_WARNING_RATIO = 0.9,
	},

	PLACEMENT = {
		CLUSTER_ATTEMPTS = 64,
		STARTER_RESERVATION_MAX_ATTEMPTS = 12,
		FORMATION_LOCAL_FALLBACK_BOUNDARY_ATTEMPTS = 64,
		FORMATION_LOCAL_FALLBACK_INTERIOR_ATTEMPTS = 64,
		FORMATION_LOCAL_FALLBACK_INSET_RATIO = 0.96,
		-- These are visual-quality targets, not playability gates. Resource-caused
		-- omissions retain an exact blocker certificate; placement or selection
		-- constraints may omit optional surface decor without aborting the run.
		TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT = 7,
		TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO = 0.16,
		INSTANCE_ATTEMPTS = 24,
		BLUE_NOISE_CANDIDATES_PER_INSTANCE = 16,
		POI_CLEARANCE_STUDS = 14,
		DEPOSIT_CLEARANCE_STUDS = 8,
		ROUTE_CORE_CLEARANCE_STUDS = 10,
		CAMP_PATH_CLEARANCE_STUDS = 10,
		STATION_CLEARANCE_STUDS = 12,
		CLUSTER_ROUTE_GAP_STUDS = 12,
		DEFAULT_MAXIMUM_SLOPE_DEGREES = 30,
		DEFAULT_NORMAL_ALIGNMENT_RATIO = 0.65,
		MAXIMUM_NORMAL_TILT_DEGREES = 24,
		TINY_SHADOW_DISABLE_DISTANCE_STUDS = 80,
		-- A placed primitive decor copy whose bounding box is at most this long on every axis casts
		-- no shadow and gets no collider: players walk through it.
		TINY_PROP_MAX_AXIS_STUDS = 3,
		-- A generated collider whose top stands less than this far out of the ground (after scale
		-- and sink) is dropped: a foot sinks that far into regolith anyway, and a lower box would
		-- only add a step.
		MINIMUM_COLLIDER_EXPOSED_HEIGHT_STUDS = 0.5,
		LEVEL_DENSITY_MULTIPLIER = {
			[1] = 0.72,
			[2] = 1,
			[3] = 1.08,
			[4] = 0.92,
			[5] = 0.68,
		},
	},

	VFX = {
		RARE_AMBIENCE = {
			MAX_DISTANCE_STUDS = 90,
			FADE_START_DISTANCE_STUDS = 64,
			MAX_ACTIVE_DEPOSITS_PER_CLIENT = 6,
			MAX_ACTIVE_LIGHTS_PER_CLIENT = 2,
			PARTICLE_RATE_PER_SECOND = 1.5,
			PULSE_MINIMUM_INTERVAL_SECONDS = 2.8,
			PULSE_MAXIMUM_INTERVAL_SECONDS = 5,
			PULSE_DURATION_SECONDS = 0.9,
			CRIMSON_FLOATING_FRAGMENT_COUNT = 3,
			CRIMSON_SHIMMER_RATE_PER_SECOND = 0.8,
			LIGHT_BRIGHTNESS = 0.35,
			LIGHT_RANGE_STUDS = 8,
		},
		DIAGNOSTIC = {
			MARKER_SIZE_STUDS = 2,
			SOCKET_MARKER_SIZE_STUDS = 1.25,
			LINE_THICKNESS_STUDS = 0.18,
			SURFACE_OFFSET_STUDS = 0.2,
			MAX_RENDER_DISTANCE_STUDS = 1024,
			FORMATION_TRANSPARENCY = 0.7,
			PROTECTED_ZONE_TRANSPARENCY = 0.82,
			RESOURCE_MARKER_TRANSPARENCY = 0.15,
		},
		REVEAL = {
			RUNTIME_FOLDER_NAME = "GeneratorRevealPresentation",
			RUNTIME_OWNED_ATTRIBUTE = "GeneratorRevealOwned",
			COLOR = Color3.fromRGB(213, 205, 183),
			UPDATE_SECONDS = 0.1,
			ENERGY_WAVE_DURATION_SECONDS = 1.8,
			ENERGY_WAVE_START_TRANSPARENCY = 0.3,
			ENERGY_WAVE_HEIGHT_STUDS = 0.12,
			ENERGY_WAVE_THICKNESS_STUDS = 0.6,
			ENERGY_WAVE_SEGMENT_COUNT = 48,
			ENERGY_WAVE_SAMPLE_SPACING_STUDS = 3,
			DUST_EMIT_COUNT = 24,
			DUST_LIFETIME_SECONDS = 0.9,
			REVEAL_RADIUS_TOLERANCE_STUDS = 0.5,
			AUDIO_ROLL_OFF_MIN_DISTANCE_STUDS = 16,
			AUDIO_ROLL_OFF_MAX_DISTANCE_STUDS = 120,
			MAX_PRESENTATION_SECONDS = 2.6,
			AUDIO_HOOK = "GeneratorReveal",
		},
	},

	AUDIO_HOOKS = {
		ROCK_MINING = "GeneralRockMining",
		METAL_MINING = "MetalMining",
		CRYSTAL_MINING = "CrystalMining",
		RICH_DEPOSIT_IMPACT = "RichDepositImpact",
		DEPOSIT_BREAK = "DepositBreak",
		ORE_DISCOVERY = "OreDiscovery",
		GENERATOR_REVEAL = "GeneratorReveal",
		DISTANT_LUNAR_RUMBLE = "DistantLunarRumble",
		DRILL_SITE_MACHINERY_AMBIENCE = "DrillSiteMachineryAmbience",
		CRIMSON_ANOMALY_AMBIENCE = "CrimsonAnomalyAmbience",
	},
}

function DecorCatalog.GetMaximumImportedRockFootprintRadiusStuds(familyId: string): number
	local rockAssets: any = DecorCatalog.ROCK_ASSETS
	local weights = rockAssets.FAMILY_CATEGORY_WEIGHTS[familyId]
	if type(weights) ~= "table" then
		return 0
	end

	local maximumRadius = 0
	for _, entry in weights do
		local category = rockAssets.CATEGORIES[entry.category]
		if type(category) ~= "table" then
			error(
				`[DecorCatalog] Imported-rock family {familyId} references unknown category {tostring(entry.category)}`,
				2
			)
		end
		maximumRadius = math.max(maximumRadius, category.maximumPlacementFootprintRadiusStuds)
	end
	return maximumRadius
end

-- The collider WorldDecorationPublisher generates for one placed copy of this template, if any.
function DecorCatalog.GetGeneratedCollider(familyId: string, templateName: string): ColliderSpec?
	local family = (DecorCatalog.FAMILIES :: any)[familyId]
	if type(family) ~= "table" or type(family.generatedColliders) ~= "table" then
		return nil
	end
	return family.generatedColliders[templateName]
end

-- The CollisionClass a family's templates declare. A family with generated colliders keeps its
-- templates visual-only ("None", empty Collision folder); its collisionClass is what placed copies do.
function DecorCatalog.GetTemplateCollisionClass(familyId: string): string
	local family = (DecorCatalog.FAMILIES :: any)[familyId]
	if type(family) ~= "table" then
		error(`[DecorCatalog] Unknown decor family {familyId}`, 2)
	end
	if type(family.generatedColliders) == "table" then
		return "None"
	end
	return family.collisionClass
end

return table.freeze(DecorCatalog)
