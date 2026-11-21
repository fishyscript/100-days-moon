--!strict

local CrashedProbeConfig = require(script.Parent:WaitForChild("CrashedProbeConfig"))

-- CacheLootRules.PoolItem: minimumLevel keeps a draw out of the pool below that shield level.
type Draw = { spawnKind: string, itemType: string, weight: number, minimumLevel: number? }
type Rolls = { count: number, pool: { Draw } }

-- The field tier's draws, shared by the field cache and the Crashed Probe's cache.
local FIELD_ROLLS: Rolls = {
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
}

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
	-- Blueprints (docs/specs/exploration-content.md, phase 1). Opening any cache at a site of
	-- `siteType` (a POICatalog id) unlocks `recipeId` for the whole crew for the rest of the run,
	-- if they don't have it yet. A guaranteed grant on top of the cache's loot, not a roll.
	BLUEPRINTS = {
		-- Workspace attribute per blueprint id: true once the crew has found it this run.
		FOUND_ATTRIBUTE_PREFIX = "BlueprintFound_",
		-- Arg: the recipe's display name. Shown to every crew member.
		NOTICE_FORMAT = "BLUEPRINT FOUND: %s. CRAFT IT AT THE FABRICATOR",
		ORDER = { "Flare", "MedGel", "Scanner" },
		DEFINITIONS = {
			-- At the Crashed Probe (level 1) when it is enabled, so the Flare recipe is level 1 too
			-- (BlueprintRules); otherwise at the level-2 Crashed Cargo Lander.
			Flare = if CrashedProbeConfig.ENABLED
				then { recipeId = "Flare", siteType = "CrashedProbe", siteName = "the Crashed Probe" }
				else { recipeId = "Flare", siteType = "CrashedCargoLander", siteName = "a Crashed Cargo Lander" },
			MedGel = { recipeId = "MedGel", siteType = "AbandonedDrillSite", siteName = "an Abandoned Drill Site" },
			Scanner = { recipeId = "Scanner", siteType = "RoverConvoyWreck", siteName = "a Rover Convoy Wreck" },
		},
	},
	DEFINITIONS = {
		FieldCache = {
			displayName = "Field Cache",
			templateName = "SupplyCache",
			starDust = 15,
			guaranteed = { { spawnKind = "Consumable", itemType = "RationBar" } },
			rolls = FIELD_ROLLS,
		},
		-- The Crashed Probe's cache: the field cache (same Coins and draws) plus one Rosalite
		-- Fragment, so the crew that finds the Flare blueprint there can craft its first Flare
		-- on day 1. More Rosalite comes from the level-2 region and meteor showers.
		ProbeCache = {
			displayName = "Field Cache",
			templateName = "SupplyCache",
			starDust = 15,
			guaranteed = {
				{ spawnKind = "Consumable", itemType = "RationBar" },
				{ spawnKind = "WorldItem", itemType = "Rosalite_Fragment" },
			},
			rolls = FIELD_ROLLS,
		},
		ExpeditionCache = {
			displayName = "Expedition Cache",
			templateName = "SupplyCache",
			starDust = 30,
			guaranteed = {
				{ spawnKind = "Consumable", itemType = "ExpeditionMealTray" },
				{ spawnKind = "WorldItem", itemType = "Battery" },
			},
			-- The Lava Tube opens one from level 3 (sites flag), so the Gold Chunk and Lunar MRE wait
			-- for level 4, where Gold first appears (docs/specs/exploration-phase-2.md).
			rolls = {
				count = 2,
				pool = {
					{ spawnKind = "Consumable", itemType = "ProteinTin", weight = 1 },
					{ spawnKind = "Consumable", itemType = "Lunar_MRE", weight = 1, minimumLevel = 4 },
					{ spawnKind = "WorldItem", itemType = "Battery", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Gold_Chunk", weight = 1, minimumLevel = 4 },
					{ spawnKind = "WorldItem", itemType = "Bismuth_Chunk", weight = 1 },
					{ spawnKind = "WorldItem", itemType = "Coal_Chunk", weight = 1 },
				},
			} :: Rolls,
		},
		-- The Signal Beacon's supply pod (SignalBeaconConfig.POD), landed at camp at the day change
		-- after a success: 2 Coal Chunks and 1 food, no draws. The beacon pays its own Coins, so
		-- the pod pays none.
		SupplyPod = {
			displayName = "Supply Pod",
			templateName = "SupplyCache",
			starDust = 0,
			guaranteed = {
				{ spawnKind = "WorldItem", itemType = "Coal_Chunk" },
				{ spawnKind = "WorldItem", itemType = "Coal_Chunk" },
				{ spawnKind = "Consumable", itemType = "RationBar" },
			},
			rolls = { count = 0, pool = {} } :: Rolls,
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
			} :: Rolls,
		},
	},
}

return table.freeze(CacheCatalog)
