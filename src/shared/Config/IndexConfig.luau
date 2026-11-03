--!strict

-- The lobby Items & Aliens Index (docs/specs/items-aliens-index.md). Names,
-- descriptions, levels and sources are read from the game's config through
-- IndexRules; this file holds only the entry order and the index's own text.

export type EntryKind = "Ore" | "Food" | "Item" | "Alien"
export type FixedSource = "StartingGear"

export type EntryDefinition = {
	id: string,
	kind: EntryKind,
	-- The in-run notice title-cases the card name; set this when that would lose an acronym.
	noticeName: string?,
	-- Items without a recipe or world item definition.
	typeText: string?,
	description: string?,
	fixedSources: { FixedSource }?,
	-- Aliens only.
	specialty: string?,
	counter: string?,
}

local function entries(list: { EntryDefinition }): { EntryDefinition }
	for _, entry in list do
		if entry.fixedSources ~= nil then
			table.freeze(entry.fixedSources)
		end
		table.freeze(entry)
	end
	return table.freeze(list)
end

local IndexConfig = {
	ENABLED = true,
	STAGES = table.freeze({ Discovered = 1, Defeated = 2 }),
	-- Matches GameConfig.ENEMIES.HEALTH_BAR.MAX_DISTANCE_STUDS (checked by IndexRulesTests).
	ENCOUNTER_RADIUS_STUDS = 60,
	ENCOUNTER_POLL_SECONDS = 0.5,
	-- Minimum gap between forced saves per player; DataStore allows one write per key per 6 s.
	SAVE_THROTTLE_SECONDS = 15,
	MAX_ENTRY_ID_LENGTH = 64,
	-- Matches RunSessionSystem's run-id bound.
	MAX_RUN_ID_LENGTH = 96,
	-- A saved Revision above this resets to 0; far beyond any real count, and well inside exact float range.
	MAX_REVISION = 2_147_483_647,

	TABS = table.freeze({ "Ores", "Items", "Aliens" }),
	ENTRIES = table.freeze({
		Ores = entries({
			{ id = "Coal", kind = "Ore" },
			{ id = "Iron", kind = "Ore" },
			{ id = "Silver", kind = "Ore" },
			{ id = "Rosalite", kind = "Ore" },
			{ id = "Bismuth", kind = "Ore" },
			{ id = "Veridite", kind = "Ore" },
			{ id = "Gold", kind = "Ore" },
			{ id = "Lunacite", kind = "Ore" },
			{ id = "Crimsonite", kind = "Ore" },
		}),
		Items = entries({
			{ id = "RationBar", kind = "Food" },
			{ id = "DriedFruitPouch", kind = "Food" },
			{ id = "ProteinTin", kind = "Food" },
			{ id = "NutrientPasteTube", kind = "Food" },
			{ id = "CrackerPack", kind = "Food" },
			{ id = "ExpeditionMealTray", kind = "Food" },
			{ id = "Lunar_MRE", kind = "Food", noticeName = "Lunar MRE" },
			{
				id = "Pickaxe",
				kind = "Item",
				typeText = "MINING TOOL",
				description = "The standard-issue mining pickaxe every crew member lands with.",
				fixedSources = { "StartingGear" :: FixedSource },
			},
			{ id = "LunarTechPickaxeT2", kind = "Item" },
			{ id = "LunarTechPickaxeT3", kind = "Item" },
			{ id = "LunarTechPickaxeT4", kind = "Item" },
			{ id = "LunarBraceletT1", kind = "Item" },
			{ id = "LunarBraceletT2", kind = "Item" },
			{ id = "LunarBraceletT3", kind = "Item" },
			{ id = "SpaceKnife", kind = "Item" },
			{ id = "EnergyRifle", kind = "Item" },
			{ id = "OxygenCapacityUpgradeT1", kind = "Item" },
			{ id = "OxygenCapacityUpgradeT2", kind = "Item" },
			{ id = "OxygenCapacityUpgradeT3", kind = "Item" },
			{ id = "Battery", kind = "Item" },
		}),
		Aliens = entries({
			{
				id = "SwordAlien",
				kind = "Alien",
				specialty = "A fast blade fighter that arrives in numbers and goes for players and the shield alike.",
				counter = "Its swing has a short wind-up. Step back when it raises the blade, then strike before it recovers.",
			},
			{
				id = "RifleAlien",
				kind = "Alien",
				specialty = "Carries an energy rifle and fights from range, backing away when you close in.",
				counter = "Use rocks to break its line of fire, then rush it, or answer with an Energy Rifle of your own.",
			},
			{
				id = "BruteAlien",
				kind = "Alien",
				specialty = "A slow, heavy alien with a club. Its smash hits players and the shield harder than any other alien.",
				counter = "Its overhead smash has a long wind-up. Back off when it lifts the club, hit it after the smash, or wear it down from range.",
			},
		}),
	}),

	COPY = table.freeze({
		LOCKED_NAME = "???",
		RANGE = "Comes into range at Shield Level %d",
		SOURCE_CRAFTED = "Crafted at the fabricator",
		SOURCE_FOUND = "Found in %s",
		SOURCE_CLASS_KIT = "Packed in every class kit",
		SOURCE_SOME_CLASS_KITS = "Packed in some class kits",
		SOURCE_STARTING_GEAR = "Issued to every crew member at landing",
		SOURCE_SEPARATOR = " · ",
		-- Cache display names are singular ("Field Cache"); the source line lists them as plurals.
		CACHE_PLURAL = "%ss",
		SITE_SOURCE_NAME = "expedition sites",
		LIST_SEPARATOR = ", ",
		LIST_LAST_SEPARATOR = " and ",
		FUELS = "Fuels the shield generator.",
		USED_TO_CRAFT = "Used to craft: %s",
		TYPE_ORE = "ORE · %s",
		TYPE_FOOD = "FOOD",
		TYPE_ALIEN = "ALIEN",
		ALIEN_STATS = "Health %d · %s",
		ATTACK_MODES = table.freeze({ Melee = "Melee", Projectile = "Ranged" }),
		ALIEN_WHERE_BOTH = "Raids from day %d · sites from Shield Level %d",
		ALIEN_WHERE_RAIDS = "Raids from day %d",
		ALIEN_WHERE_SITES = "Sites from Shield Level %d",
		COUNTER_LOCKED = "Defeat one to learn how to counter it.",
		PROGRESS = "%d/%d",
		RECAP_NEW_ENTRY = "1 new index entry",
		RECAP_NEW_ENTRIES = "%d new index entries",
	}),

	UI = table.freeze({
		HUD_GUI_NAME = "LobbyHUD",
		SCREEN_GUI_NAME = "IndexUI",
		OPEN_SECONDS = 0.2,
		OPEN_SCALE = 0.96,
		CLOSE_SECONDS = 0.15,
		PRESS_SECONDS = 0.08,
		PRESS_SCALE = 0.94,
		TAB_FADE_SECONDS = 0.12,
		TAB_SWITCH_SCALE = 0.98,
		-- A touch that moves farther than this scrolls the grid instead of opening a card.
		TAP_SLOP_PIXELS = 12,
		EASING_STYLE = Enum.EasingStyle.Quad,
		EASING_DIRECTION = Enum.EasingDirection.Out,
		SPIN_DEGREES_PER_SECOND = 30,
		LOCKED_IMAGE_COLOR = Color3.new(0, 0, 0),
		UNLOCKED_IMAGE_COLOR = Color3.new(1, 1, 1),
		CAMERA_FIELD_OF_VIEW = 30,
		CAMERA_PADDING = 1.15,
		-- From the model toward the camera, before the per-entry yaw: front and a little above.
		CAMERA_DIRECTION = Vector3.new(0, 0.35, 1),
	}),

	MODELS = table.freeze({
		FOLDER_NAME = "IndexModels",
		-- Optional per-entry turn, in degrees, so a model faces the camera.
		YAW_DEGREES = table.freeze({} :: { [string]: number }),
		COLLIDER_PART_NAME = "GameplayCollider",
	}),
}

return table.freeze(IndexConfig)
