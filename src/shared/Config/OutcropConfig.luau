--!strict

local OutcropConfig = {
	ASSET_FOLDER_NAME = "ExpeditionOutcrops",
	RUNTIME_FOLDER_NAME = "ExpeditionOutcrops",
	DISPLAY_NAME = "Buried Supplies",
	HEALTH_BY_STAGE = { Intact = 60, Exposed = 45, Spent = 0 },
	COUNT_BY_LEVEL = { 6, 8, 10, 12, 14 },
	ASSET_BY_LEVEL = { "LandingBasin", "EjectaFields", "FractureBelt", "ShatteredHighlands", "DeepFrontier" },
	PLACEMENT_ATTEMPTS_PER_NODE = 192,
	MINIMUM_SPACING_STUDS = 36,
	CAMP_CLEARANCE_STUDS = 84,
	BOUNDARY_CLEARANCE_STUDS = 16,
	POI_CLEARANCE_STUDS = 14,
	RESOURCE_CLEARANCE_STUDS = 12,
	DECOR_CLEARANCE_STUDS = 18,
	PREFERRED_OUTCROPS_PER_POI = 2,
	POI_SEARCH_WIDTH_STUDS = 48,
	MAXIMUM_SLOPE_DEGREES = 8,
	CONTACT_BURIAL_STUDS = 0.08,
	MAXIMUM_CONTACT_HEIGHT_SPREAD_STUDS = 0.65,
	COLLIDER_SIZE = Vector3.new(11, 2.6, 8),
	COLLIDER_CENTER = Vector3.new(0, 1.0, 0),
	TARGET_RADIUS_STUDS = 6,
	FOOD_COUNT = { minimum = 1, maximum = 3 },
	MATERIAL_CHANCE = 0.25,
	FOOD_ITEMS = {
		"RationBar",
		"DriedFruitPouch",
		"ProteinTin",
		"NutrientPasteTube",
		"CrackerPack",
		"ExpeditionMealTray",
	},
	MATERIAL_ITEMS_BY_LEVEL = {
		{ "Coal_Fragment", "Iron_Fragment" },
		{ "Coal_Fragment", "Iron_Fragment", "Silver_Fragment" },
		{ "Iron_Fragment", "Silver_Fragment", "Bismuth_Fragment", "Veridite_Fragment" },
		{ "Silver_Fragment", "Bismuth_Fragment", "Gold_Fragment", "Lunacite_Fragment" },
		{ "Bismuth_Fragment", "Gold_Fragment", "Lunacite_Fragment", "Crimsonite_Fragment" },
	},
}

return table.freeze(OutcropConfig)
