--!strict

local CacheCatalog = {
	TEMPLATE_FOLDER_NAME = "Caches",
	TAG_NAME = "LootCache",
	RUNTIME_FOLDER_NAME = "LootCaches",
	ATTRIBUTES = {
		STATE = "CacheState",
		OPENED_AT = "CacheOpenedAt",
		OPENED_BY = "CacheOpenedByUserId",
		CACHE_ID = "CacheId",
	},
	PROMPT = {
		ACTION_TEXT = "Open",
		OBJECT_TEXT = "Supply Cache",
		HOLD_SECONDS = 0.6,
		MAX_DISTANCE_STUDS = 8,
		DISTANCE_PADDING_STUDS = 4,
		TRIGGER_COOLDOWN_SECONDS = 0.5,
		KEYBOARD_KEY = Enum.KeyCode.E,
		GAMEPAD_KEY = Enum.KeyCode.ButtonX,
	},
	PLACEMENT = { GROUND_RAY_UP_STUDS = 8, GROUND_RAY_DOWN_STUDS = 32 },
	SPAWN = {
		ARC_RADIUS_STUDS = 3.5,
		ARC_DEGREES = 110,
		HEIGHT_STUDS = 1.5,
		STAGGER_SECONDS = 0.15,
		RETRY_SECONDS = 2,
	},
	LID = {
		OPEN_DEGREES = 105,
		OPEN_SECONDS = 0.45,
		EASING = Enum.EasingStyle.Back,
		DIRECTION = Enum.EasingDirection.Out,
		GROUP_ATTRIBUTE = "AnimGroup",
		GROUP_NAME = "Lid",
		PIVOT_ATTACHMENT_NAME = "AnimPivot",
	},
	STATUS = {
		STRIP_NAME = "StatusStrip",
		LIGHT_NAME = "StatusLight",
		SEALED_COLOR = Color3.fromRGB(90, 225, 235),
		OPEN_COLOR = Color3.fromRGB(203, 191, 161),
		PULSE_SECONDS = 1.6,
		PULSE_MIN = 0.6,
		PULSE_MAX = 1.8,
		OPEN_SOUND_NAME = "OpenSFX",
	},
	DEFINITIONS = {
		FieldCache = {
			displayName = "Field Cache",
			templateName = "SupplyCache",
			starDust = 15,
			guaranteed = { { spawnKind = "Consumable", itemType = "RationBar" } },
			rolls = {
				count = 2,
				pool = {
					{ spawnKind = "Consumable", itemType = "ProteinTin", weight = 1 },
					{ spawnKind = "Consumable", itemType = "DriedFruitPouch", weight = 1 },
					{ spawnKind = "Consumable", itemType = "CrackerPack", weight = 1 },
					{ spawnKind = "Consumable", itemType = "NutrientPasteTube", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Battery", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Coal_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Iron_Chunk", weight = 1 },
				},
			},
		},
		ExpeditionCache = {
			displayName = "Expedition Cache",
			templateName = "SupplyCache",
			starDust = 30,
			guaranteed = {
				{ spawnKind = "Consumable", itemType = "ExpeditionMealTray" },
				{ spawnKind = "WorldItem", itemType = "Battery" },
			},
			rolls = {
				count = 2,
				pool = {
					{ spawnKind = "Consumable", itemType = "ProteinTin", weight = 1 },
					{ spawnKind = "Consumable", itemType = "Lunar_MRE", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Battery", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Gold_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Bismuth_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Coal_Chunk", weight = 1 },
				},
			},
		},
		CrimsonCache = {
			displayName = "Crimson Cache",
			templateName = "SupplyCache",
			starDust = 50,
			guaranteed = {
				{ spawnKind = "Consumable", itemType = "ExpeditionMealTray" },
				{ spawnKind = "WorldItem", itemType = "Battery" },
			},
			rolls = {
				count = 2,
				pool = {
					{ spawnKind = "WorldItem", itemType = "Crimsonite_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Lunacite_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Gold_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Battery", weight = 1 },
					{ spawnKind = "Consumable", itemType = "Lunar_MRE", weight = 1 },
				},
			},
		},
	},
}

return table.freeze(CacheCatalog)
