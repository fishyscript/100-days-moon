--!strict

export type ResourceId =
	"Coal"
	| "Iron"
	| "Silver"
	| "Bismuth"
	| "Gold"
	| "Rosalite"
	| "Veridite"
	| "Lunacite"
	| "Crimsonite"
export type ResourceCategory = "Metal" | "Crystal"
export type ImpactFamily = "Rock" | "Metal" | "Crystal"
export type DepositClass = "Small" | "Standard" | "Rich"

local ResourceCatalog = {
	ORDER = {
		"Coal",
		"Iron",
		"Silver",
		"Bismuth",
		"Gold",
		"Rosalite",
		"Veridite",
		"Lunacite",
		"Crimsonite",
	},

	DEFINITIONS = {
		Coal = {
			id = "Coal",
			category = "Metal",
			firstReliableLevel = 1,
			primaryHabitats = { "CarbonaceousMeteoriteField", "DarkRegolithBasin" },
			secondaryHabitats = { "ShallowEjectaScatter" },
			discoveryHint = "Look for dark meteorite fields and low regolith basins.",
			impactFamily = "Rock",
			rareAmbience = false,
			assetPrefix = "Ore_Coal_",
		},
		Iron = {
			id = "Iron",
			category = "Metal",
			firstReliableLevel = 1,
			primaryHabitats = { "BasaltRidge", "CraterRim", "MetallicBoulder" },
			secondaryHabitats = { "RidgeBaseRockfall" },
			discoveryHint = "Search basalt crests, crater rims, and metallic fragments.",
			impactFamily = "Metal",
			rareAmbience = false,
			assetPrefix = "Ore_Iron_",
		},
		Silver = {
			id = "Silver",
			category = "Metal",
			firstReliableLevel = 2,
			primaryHabitats = { "FreshCraterWall", "PaleEjectaRidge" },
			secondaryHabitats = { "BrokenCraterRim" },
			discoveryHint = "Inspect bright fresh-impact walls and pale ejecta ridges.",
			impactFamily = "Metal",
			rareAmbience = false,
			assetPrefix = "Ore_Silver_",
		},
		Bismuth = {
			id = "Bismuth",
			category = "Metal",
			firstReliableLevel = 3,
			primaryHabitats = { "FracturedRilleWall", "Escarpment", "DrillExcavation" },
			secondaryHabitats = { "DeepFracturePocket", "DrillSiteChamber" },
			discoveryHint = "Follow fractured rille walls and exposed excavation faces.",
			impactFamily = "Metal",
			rareAmbience = false,
			assetPrefix = "Ore_Bismuth_",
		},
		Gold = {
			id = "Gold",
			category = "Metal",
			firstReliableLevel = 4,
			primaryHabitats = { "CentralUplift", "LargeCraterWall", "HighlandExposure" },
			secondaryHabitats = { "IndustrialExcavation" },
			discoveryHint = "Climb central uplifts and search exposed highland impact walls.",
			impactFamily = "Metal",
			rareAmbience = false,
			assetPrefix = "Ore_Gold_",
		},
		Rosalite = {
			id = "Rosalite",
			category = "Crystal",
			firstReliableLevel = 2,
			primaryHabitats = { "FreshCraterFloor", "PaleEjectaPocket" },
			secondaryHabitats = { "ShallowImpactFracture" },
			discoveryHint = "Scan fresh crater floors and pale ejecta pockets.",
			impactFamily = "Crystal",
			rareAmbience = true,
			assetPrefix = "Ore_Rosalite_",
		},
		Veridite = {
			id = "Veridite",
			category = "Crystal",
			firstReliableLevel = 3,
			primaryHabitats = { "DarkRille", "BasaltFracture", "TrenchWall" },
			secondaryHabitats = { "DrillSiteChamber" },
			discoveryHint = "Search dark rilles, trench walls, and split basalt.",
			impactFamily = "Crystal",
			rareAmbience = true,
			assetPrefix = "Ore_Veridite_",
		},
		Lunacite = {
			id = "Lunacite",
			category = "Crystal",
			firstReliableLevel = 4,
			primaryHabitats = { "DeepCraterShadow", "CaveEntrance", "HighlandPocket" },
			secondaryHabitats = { "SubsurfaceChamber" },
			discoveryHint = "Probe deep crater shadows, cave mouths, and highland pockets.",
			impactFamily = "Crystal",
			rareAmbience = true,
			assetPrefix = "Ore_Lunacite_",
		},
		Crimsonite = {
			id = "Crimsonite",
			category = "Crystal",
			firstReliableLevel = 5,
			primaryHabitats = { "MajorOuterAnomaly", "AlteredImpactChamber" },
			secondaryHabitats = { "OuterFracturePocket" },
			discoveryHint = "Enter the crimson anomaly, then check a separate outer fracture.",
			impactFamily = "Crystal",
			rareAmbience = true,
			assetPrefix = "Ore_Crimsonite_",
		},
	},

	DEPOSIT_CLASS_ORDER = { "Small", "Standard", "Rich" },
	DEPOSIT_CLASSES = {
		Small = {
			nodeSize = "Small",
			templateSuffix = "Small_A",
			integerRewardMultiplier = 1,
			selectionWeight = 35,
			visiblePieceCount = { minimum = 4, maximum = 6 },
		},
		Standard = {
			nodeSize = "Medium",
			templateSuffix = "Standard_A",
			integerRewardMultiplier = 2,
			selectionWeight = 45,
			visiblePieceCount = { minimum = 6, maximum = 9 },
		},
		Rich = {
			nodeSize = "Large",
			templateSuffix = "Rich_A",
			integerRewardMultiplier = 3,
			selectionWeight = 20,
			visiblePieceCount = { minimum = 9, maximum = 12 },
		},
	},

	ALLOCATION = {
		GUARANTEED_RATIO = 0.7,
		BONUS_RATIO = 0.3,
		RATIO_TOLERANCE = 0.05,
		DEMAND_SAFETY_MULTIPLIER = 1.5,
		MAX_PARTY_SIZE = 6,
		MINIMUM_DISTINCT_SECTORS = 3,
		MAX_GUARANTEED_SECTOR_SHARE = 0.45,
		MINIMUM_INDEPENDENT_DEPOSITS = 2,
		INTRODUCTION_DEPOSIT_COUNT = 1,
	},

	CRIMSONITE = {
		MINIMUM_INDEPENDENT_SITES = 2,
		PRIMARY_ANOMALY_SITE_COUNT = 1,
		BACKUP_SITE_COUNT = 1,
		BACKUP_MINIMUM_SECTOR_SEPARATION = 2,
		PRIMARY_HABITAT = "AlteredImpactChamber",
		BACKUP_HABITAT = "OuterFracturePocket",
		INNER_PRIMARY_SOCKET_COUNT = 5,
		INNER_PRIMARY_SOCKET_REACH_MARGIN_STUDS = 12,
		INNER_PRIMARY_SOCKET_SPACING_STUDS = 18,
	},

	TRACE_POLICY = {
		ENABLED = true,
		MAXIMUM_LEVELS_EARLY = 1,
		MAXIMUM_DEPOSITS_PER_LEVEL = 1,
		MAXIMUM_YIELD_UNITS = 1,
		DEPOSIT_CLASS = "Small",
	},

	BONUS_DEPOSIT_COUNT_BY_LEVEL = {
		[1] = 4,
		[2] = 5,
		[3] = 5,
		[4] = 6,
		[5] = 4,
	},

	-- These normalized yield floors keep every material represented even before
	-- recipes create an economic demand for it.
	NON_ECONOMIC_CONTENT_FLOORS = {
		Coal = 12,
		Iron = 12,
		Silver = 9,
		Bismuth = 7,
		Gold = 6,
		Rosalite = 8,
		Veridite = 7,
		Lunacite = 6,
		Crimsonite = 4,
	},

	ACCESSIBILITY = {
		PLACEMENT_ATTEMPTS_PER_DEPOSIT = 192,
		-- Every declared introduction/continuation level keeps at least one
		-- post-layout surface witness. Recovery sockets are isolated from every
		-- generic socket and use a habitat exclusive to their resource, so one
		-- witness cannot be consumed or spacing-blocked by another material.
		REQUIRED_LEVEL_SAFE_SOCKET_FLOOR = 1,
		RECOVERY_BOUNDARY_ATTEMPTS_PER_FORMATION = 64,
		RECOVERY_INTERIOR_ATTEMPTS_PER_FORMATION = 128,
		MAX_ALLOCATION_RECOVERY_SOCKETS = 32,
		RECOVERY_INFLUENCE_INSET_RATIO = 0.9,
		MAX_SLOPE_DEGREES = 24,
		MINIMUM_STANDING_RADIUS_STUDS = 5,
		STANDING_SAMPLE_COUNT = 8,
		MINIMUM_ACCESSIBLE_APPROACH_COUNT = 2,
		APPROACH_RADIUS_STUDS = 7,
		-- Keep deposits beyond the entire 56-stud camp pad and its 28-stud
		-- terrain blend, with an additional readable margin inside Level 1.
		CAMP_CLEARANCE_STUDS = 92,
		RAID_ROUTE_CLEARANCE_STUDS = 10,
		-- Exceeds the 10-stud POI terrain-pad blend so final-surface slope proof
		-- cannot be invalidated after resource allocation samples base terrain.
		POI_CLEARANCE_STUDS = 12,
		DECOR_CLEARANCE_STUDS = 8,
		MINIMUM_SURFACE_EXPOSURE_RATIO = 0.65,
		MAXIMUM_BURIAL_STUDS = 1.5,
		MAXIMUM_FLOAT_STUDS = 0.5,
		MAXIMUM_INTERACTION_HEIGHT_DELTA_STUDS = 4,
		INTRODUCTION_MAX_DISTANCE_RATIO = 0.72,
		INTRODUCTION_SOCKET_SPACING_STUDS = 14,
		RICH_MINIMUM_DISTANCE_RATIO = 0.58,
		MINIMUM_DEPOSIT_SPACING_STUDS = 12,
	},
}

return table.freeze(ResourceCatalog)
