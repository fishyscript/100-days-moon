--!strict

-- The lobby Items & Aliens Index (docs/specs/items-aliens-index.md). Names,
-- descriptions, levels and sources are read from the game's config through
-- IndexRules; this file holds only the entry order and the index's own text.

local TapeCatalog = require(script.Parent:WaitForChild("TapeCatalog"))
local BurrowerConfig = require(script.Parent:WaitForChild("BurrowerConfig"))

export type EntryKind = "Ore" | "Food" | "Item" | "Alien" | "Tape"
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

-- One entry per Data Tape, in story order. The titles and text stay in TapeCatalog, so adding
-- a tape there adds its entry here.
local function tapeEntries(): { EntryDefinition }
	local list: { EntryDefinition } = {}
	for _, tapeId in TapeCatalog.ORDER do
		table.insert(list, { id = tapeId, kind = "Tape" :: EntryKind })
	end
	return entries(list)
end

-- The aliens in order; the Burrower joins once its ambush is switched on
-- (BurrowerConfig.ENABLED, docs/specs/exploration-phase-2.md).
local function alienEntries(list: { EntryDefinition }, burrower: EntryDefinition): { EntryDefinition }
	if BurrowerConfig.ENABLED then
		table.insert(list, burrower)
	end
	return entries(list)
end

-- Every tape shows the one Data Tape model (docs/assets/field-items.md).
local function tapeModelNames(): { [string]: string }
	local names: { [string]: string } = {}
	for _, tapeId in TapeCatalog.ORDER do
		names[tapeId] = "DataTape"
	end
	return table.freeze(names)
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
	-- Opening a NEW card pays these Coins, once per entry per stage (an alien pays when met and
	-- again after its first kill), through the profile's once-only grant ledger with ids
	-- "<GRANT_ID_PREFIX><entryId>:<stage>" (docs/specs/economy-rebalance.md, approved 2026-11-22).
	REWARD = table.freeze({
		COINS = 5,
		GRANT_ID_PREFIX = "Index:",
	}),
	-- Studio only: set this player attribute from the server command bar to "<entryId>" or
	-- "<entryId>:<stage>" to mark that entry discovered and NEW in the live profile, so the NEW
	-- card reward can be tested in a lobby Play (Studio profiles are empty mocks).
	STUDIO_DISCOVER_ATTRIBUTE = "StudioIndexDiscover",

	TABS = table.freeze({ "Ores", "Items", "Aliens", "Tapes" }),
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
			{ id = "RepairHammer", kind = "Item" },
			{ id = "Flare", kind = "Item" },
			{ id = "MedGel", kind = "Item" },
			{ id = "Scanner", kind = "Item" },
		}),
		Aliens = alienEntries({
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
			{
				id = "SapperAlien",
				kind = "Alien",
				specialty = "Small and fast. It ignores the crew, runs to the generator and latches on, draining fuel until it is killed.",
				counter = "Kill it first. It never fights back and two knife hits finish it; a hit also knocks it off the generator.",
			},
		}, {
			id = "BurrowerAlien",
			kind = "Alien",
			specialty = "Hides inside ore rocks from Shield Level 3. Mine its rock and it bursts out, dives under the ground and comes up beside you.",
			counter = "Watch for a rock that shakes now and then. Step back when the rock trembles, then hit it while it's dazed: it takes double damage. A kill drops a rock's worth of extra ore.",
		}),
		Tapes = tapeEntries(),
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
		TYPE_TAPE = "DATA TAPE",
		-- Arg: the tape's site name with its article ("a Crashed Cargo Lander").
		TAPE_SOURCE = "Found in a supply cache at %s",
		ALIEN_STATS = "Health %d · %s",
		ATTACK_MODES = table.freeze({ Melee = "Melee", Projectile = "Ranged" }),
		-- Shown in place of the attack mode for an alien that drains the generator's fuel.
		ATTACK_MODE_FUEL_DRAIN = "Drains fuel",
		ALIEN_WHERE_BOTH = "Raids from day %d · sites from Shield Level %d",
		ALIEN_WHERE_RAIDS = "Raids from day %d",
		ALIEN_WHERE_SITES = "Sites from Shield Level %d",
		COUNTER_LOCKED = "Defeat one to learn how to counter it.",
		PROGRESS = "%d/%d",
		RECAP_NEW_ENTRY = "1 new index entry",
		RECAP_NEW_ENTRIES = "%d new index entries",
		-- Lobby screen labels (IndexLayout).
		TITLE = "INDEX",
		CLOSE = "Close",
		BACK = "Back",
		NEW_BADGE = "NEW",
		-- The coin amount beside NEW, and the pop over the entry panel when it pays (REWARD.COINS).
		NEW_BADGE_REWARD = "+%d",
		REWARD_POP = "+%d",
		HINT = "Tap a card to read its entry",
		BUTTON_LABEL = "Index",
	}),

	UI = table.freeze({
		HUD_GUI_NAME = "LobbyHUD",
		SCREEN_GUI_NAME = "IndexUI",
		-- The artist's LobbyHUD has no Index button, so LobbyIndexButton copies their Quest button into
		-- the side column (human, 2026-11-21). Names are the artist's.
		HUD_BUTTON = table.freeze({
			COLUMN_NAME = "SideButtons",
			TEMPLATE_HOLDER_NAME = "QuestBH",
			-- The tile art comes from this button instead: the Index icon is flat white and barely shows
			-- on the Quest tile's light orange (Studio, 2026-11-21). nil keeps the template's tile.
			TILE_FROM_HOLDER_NAME = "DailyBH",
			HOLDER_NAME = "IndexBH",
			BUTTON_NAME = "Button",
			ICON_NAME = "Icon",
			LABEL_NAME = "BName",
			ALERT_NAME = "AlertF",
			ALERT_TEXT_NAME = "T",
			FITTED_ATTRIBUTE = "IndexButtonFitted",
			-- Every side button shrinks to this so five fit in the column's own space: at 0.8 the column
			-- keeps its height, clear of the coin counter below and the top bar above (a full-size fifth
			-- button covered the coins, and 0.9 still overlapped them by 10 px; Studio, 2026-11-21).
			ROW_SCALE = 0.8,
			-- Set on the local player while the index is open, so LobbyHUDController hides the artist's
			-- HUD like it does for the class menu and party picker. Otherwise the side column shows
			-- through the dim and the Settings gear overlaps the index's Close button (Studio,
			-- 2026-11-21; the dim already blocks taps on it).
			OPEN_ATTRIBUTE = "LobbyIndexOpen",
		}),
		OPEN_SECONDS = 0.2,
		OPEN_SCALE = 0.96,
		CLOSE_SECONDS = 0.15,
		PRESS_SECONDS = 0.08,
		PRESS_SCALE = 0.94,
		TAB_FADE_SECONDS = 0.12,
		TAB_SWITCH_SCALE = 0.98,
		-- A touch that moves farther than this scrolls the grid instead of opening a card.
		TAP_SLOP_PIXELS = 12,
		-- The "+5" and coin over the entry panel when opening a NEW card pays
		-- (docs/specs/economy-rebalance.md). Placed at the panel's top right as fractions of the
		-- panel (X is its right edge); its width is ASPECT times its height, and the amount starts
		-- at TEXT_X of that width, clear of the square coin. It rises by RISE while it fades in,
		-- holds, then rises again as it fades out. It is never Active, so taps and scrolls pass.
		REWARD_POP = table.freeze({
			X = 0.96,
			Y = 0.035,
			H = 0.085,
			ASPECT = 2.6,
			TEXT_X = 0.42,
			RISE = 0.04,
			IN_SECONDS = 0.12,
			HOLD_SECONDS = 0.6,
			OUT_SECONDS = 0.3,
			Z_INDEX = 20,
			SOUND = "item_acquired",
		}),
		EASING_STYLE = Enum.EasingStyle.Quad,
		EASING_DIRECTION = Enum.EasingDirection.Out,
		SPIN_DEGREES_PER_SECOND = 30,
		LOCKED_IMAGE_COLOR = Color3.new(0, 0, 0),
		UNLOCKED_IMAGE_COLOR = Color3.new(1, 1, 1),
		CAMERA_FIELD_OF_VIEW = 30,
		CAMERA_PADDING = 1.15,
		-- From the model toward the camera, before the per-entry yaw: front and a little above.
		CAMERA_DIRECTION = Vector3.new(0, 0.35, 1),
		-- The code-built LobbyHUD and IndexUI (IndexLayout), from the approved Figma draft
		-- (docs/specs/items-aliens-index.md). Colours and transparencies match the
		-- fabricator menu (GameConfig.CRAFTING.MENU.UI).
		LAYOUT = table.freeze({
			FONT_ASSET = "rbxassetid://12187365364",
			HUD_DISPLAY_ORDER = 5,
			SCREEN_DISPLAY_ORDER = 50,
			MIN_TARGET_PIXELS = 44,
			-- The dim reaches past the safe area so it also covers notches.
			DIM_BLEED_PIXELS = 200,
			HUD_MARGIN_PIXELS = 12,
			-- IndexB is 108 x 120 in the Figma component.
			HUD_BUTTON_ASPECT = 108 / 120,
			-- Extra stroke pixels on the open card and the Close and Back buttons.
			EMPHASIS_STROKE = 1,
			MIN_LINE_PIXELS = 4,
			-- The underline under an entry's name, as a share of the title's brush lines.
			UNDERLINE_SHARE = 0.8,
			BADGE_STROKE = 2,
			CARD_RADIUS = 6,
			MODEL_RADIUS = 4,
			BUTTON_RADIUS = 6,
			TAB_RADIUS = 4,
			DETAIL_RADIUS = 10,
			COUNTER_RADIUS = 6,
			-- "INDEX" in Inter Heavy is about 3.3 em wide; the brush lines sit this far from the centre.
			TITLE_HALF_WIDTH_EM = 1.65,
			-- TitleT's box: wide enough for "INDEX" with room to spare.
			TITLE_BOX_EM = 4,
			COLORS = table.freeze({
				WHITE = Color3.fromRGB(255, 255, 255),
				DARK = Color3.fromRGB(45, 45, 44),
				BLACK = Color3.fromRGB(0, 0, 0),
				GREEN = Color3.fromRGB(93, 255, 5),
				CRAFT_FILL = Color3.fromRGB(26, 82, 10),
				-- The reward pop's amount: the Pioneer emblem's gold.
				COIN = Color3.fromRGB(255, 211, 31),
			}),
			-- Roblox transparency (1 - the Figma alpha).
			ALPHA = table.freeze({
				DIM = 0.45,
				ROW_IDLE = 0.45,
				FRAME = 0.40,
				FRAME_DIM = 0.65,
				ROW_SELECTED = 0.10,
				CARD = 0.40,
				CARD_EDGE = 0.85,
				TEXT_SOFT = 0.15,
				TEXT_DIM = 0.40,
				CRAFT_FILL = 0.15,
				ICON = 0.24,
				MODEL_BACKING = 0.65,
				MODEL_BACKING_OPEN = 0.80,
				PROGRESS_SELECTED = 0.35,
				SCROLLBAR = 0.4,
			}),
			ASSETS = table.freeze({
				LINE_LEFT = "rbxassetid://84314909871181",
				LINE_RIGHT = "rbxassetid://81067042279771",
				UNDERLINE = "rbxassetid://81067042279771",
				-- assets/ui/icons/IndexBook.png, uploaded 2026-11-05.
				INDEX_ICON = "rbxassetid://84759990844435",
				-- The lobby artist's coin (ShopConfig.ART.COIN), on the NEW badge and the reward pop.
				COIN = "rbxassetid://122702067758564",
			}),
			-- Pieces inside a card, as fractions of the card (Figma 200 x 236).
			CARD = table.freeze({
				MODEL = table.freeze({ X = 0.05, Y = 0.042, W = 0.9, H = 0.678 }),
				NAME = table.freeze({ X = 0.04, Y = 0.745, W = 0.92, H = 0.22 }),
				BADGE = table.freeze({ X = 0.04, Y = 0.034, W = 0.33, H = 0.119 }),
				-- The badge while NEW cards pay (REWARD.COINS > 0): wide enough for "NEW", the coin
				-- and "+5". Its parts are fractions of the badge; the coin is square (SizeConstraint
				-- RelativeYY, so its W is a share of the badge's height).
				BADGE_REWARD = table.freeze({ X = 0.04, Y = 0.034, W = 0.52, H = 0.119 }),
				BADGE_TEXT = table.freeze({ X = 0.05, Y = 0, W = 0.47, H = 1 }),
				BADGE_COIN = table.freeze({ X = 0.53, Y = 0.15, W = 0.7, H = 0.7 }),
				BADGE_AMOUNT = table.freeze({ X = 0.72, Y = 0, W = 0.26, H = 1 }),
				-- Square: H is a share of the card's width (SizeConstraint RelativeXX).
				DEFEATED = table.freeze({ X = 0.78, Y = 0.034, W = 0.18, H = 0.18 }),
			}),
			-- Pieces inside IndexB, as fractions of the button (Figma 108 x 120).
			BUTTON = table.freeze({
				ICON = table.freeze({ X = 0.13, Y = 0.033, W = 0.74, H = 0.667 }),
				LABEL = table.freeze({ X = 0, Y = 0.733, W = 1, H = 0.25 }),
				-- Square, like the card's defeated badge.
				BADGE = table.freeze({ X = 0.63, Y = -0.05, W = 0.37, H = 0.37 }),
			}),
			-- Pixel sizes at each reference screen, from the Figma frames. Sizes in
			-- between are interpolated, like the fabricator menu.
			PHONE = table.freeze({
				WIDTH = 844,
				HEIGHT = 390,
				SIDE_MARGIN = 28,
				TOP = 8,
				BOTTOM = 10,
				HEADER_HEIGHT = 44,
				HEAD_GAP = 8,
				TITLE_TEXT = 30,
				LINE_WIDTH = 151,
				LINE_HEIGHT = 5,
				LINE_GAP = 13,
				CLOSE_WIDTH = 120,
				CLOSE_HEIGHT = 44,
				CLOSE_TEXT = 14,
				TAB_HEIGHT = 44,
				TAB_TEXT = 14,
				TAB_PAD = 12,
				TAB_GAP = 7,
				TAB_DOT = 9,
				TAB_INNER_GAP = 6,
				CARD_WIDTH = 108,
				CARD_HEIGHT = 127,
				CARD_GAP = 13,
				CARD_TEXT = 12,
				BADGE_TEXT = 10,
				DETAIL_WIDTH = 293,
				COLUMN_GAP = 16,
				DETAIL_PAD = 12,
				DETAIL_MODEL = 100,
				TYPE_TEXT = 11,
				NAME_TEXT = 20,
				BODY_TEXT = 12,
				BODY_GAP = 5,
				BLOCK_GAP = 10,
				BACK_WIDTH = 100,
				BACK_HEIGHT = 44,
				BACK_TEXT = 13,
				SHOW_BACK = 1,
				COUNTER_PAD = 8,
				STROKE = 1,
				SCROLLBAR = 3,
				HUD_BUTTON_WIDTH = 59,
				HUD_LABEL_TEXT = 12,
				HUD_BADGE_TEXT = 12,
			}),
			TABLET = table.freeze({
				WIDTH = 1024,
				HEIGHT = 768,
				SIDE_MARGIN = 36,
				TOP = 20,
				BOTTOM = 24,
				HEADER_HEIGHT = 50,
				HEAD_GAP = 12,
				TITLE_TEXT = 40,
				LINE_WIDTH = 190,
				LINE_HEIGHT = 7,
				LINE_GAP = 16,
				CLOSE_WIDTH = 166,
				CLOSE_HEIGHT = 46,
				CLOSE_TEXT = 17,
				TAB_HEIGHT = 46,
				TAB_TEXT = 18,
				TAB_PAD = 15,
				TAB_GAP = 8,
				TAB_DOT = 11,
				TAB_INNER_GAP = 8,
				CARD_WIDTH = 136,
				CARD_HEIGHT = 160,
				CARD_GAP = 16,
				CARD_TEXT = 14,
				BADGE_TEXT = 10,
				DETAIL_WIDTH = 326,
				COLUMN_GAP = 20,
				DETAIL_PAD = 16,
				DETAIL_MODEL = 116,
				TYPE_TEXT = 13,
				NAME_TEXT = 24,
				BODY_TEXT = 15,
				BODY_GAP = 7,
				BLOCK_GAP = 14,
				BACK_WIDTH = 120,
				BACK_HEIGHT = 44,
				BACK_TEXT = 15,
				SHOW_BACK = 0,
				COUNTER_PAD = 10,
				STROKE = 2,
				SCROLLBAR = 4,
				HUD_BUTTON_WIDTH = 70,
				HUD_LABEL_TEXT = 14,
				HUD_BADGE_TEXT = 14,
			}),
			DESKTOP = table.freeze({
				WIDTH = 1920,
				HEIGHT = 1080,
				SIDE_MARGIN = 72,
				TOP = 36,
				BOTTOM = 40,
				HEADER_HEIGHT = 70,
				HEAD_GAP = 20,
				TITLE_TEXT = 56,
				LINE_WIDTH = 280,
				LINE_HEIGHT = 10,
				LINE_GAP = 24,
				CLOSE_WIDTH = 230,
				CLOSE_HEIGHT = 60,
				CLOSE_TEXT = 23,
				TAB_HEIGHT = 64,
				TAB_TEXT = 26,
				TAB_PAD = 22,
				TAB_GAP = 12,
				TAB_DOT = 16,
				TAB_INNER_GAP = 12,
				CARD_WIDTH = 200,
				CARD_HEIGHT = 236,
				CARD_GAP = 24,
				CARD_TEXT = 20,
				BADGE_TEXT = 15,
				DETAIL_WIDTH = 624,
				COLUMN_GAP = 40,
				DETAIL_PAD = 28,
				DETAIL_MODEL = 260,
				TYPE_TEXT = 20,
				NAME_TEXT = 44,
				BODY_TEXT = 22,
				BODY_GAP = 10,
				BLOCK_GAP = 20,
				BACK_WIDTH = 160,
				BACK_HEIGHT = 56,
				BACK_TEXT = 22,
				SHOW_BACK = 0,
				COUNTER_PAD = 14,
				STROKE = 2,
				SCROLLBAR = 5,
				HUD_BUTTON_WIDTH = 86,
				HUD_LABEL_TEXT = 18,
				HUD_BADGE_TEXT = 18,
			}),
		}),
	}),

	MODELS = table.freeze({
		FOLDER_NAME = "IndexModels",
		-- Optional per-entry turn, in degrees, so a model faces the camera. The
		-- camera sits on the +Z side; the alien rigs face -Z, and these three
		-- tools lie along Z, so without a turn they'd show their back or an end.
		YAW_DEGREES = table.freeze({
			SwordAlien = 180,
			RifleAlien = 180,
			BruteAlien = 180,
			SapperAlien = 180,
			BurrowerAlien = 180,
			-- The ores' veins and crystals face +Z (Studio, 2026-11-21).
			Coal = 180,
			Iron = 180,
			Silver = 180,
			Bismuth = 180,
			Gold = 180,
			Rosalite = 180,
			Veridite = 180,
			Lunacite = 180,
			Crimsonite = 180,
			Pickaxe = 90,
			SpaceKnife = 90,
			EnergyRifle = 90,
			-- The tape's label is on its +Z half; turned so the tilt below brings it to the top.
			DataTape = 180,
		} :: { [string]: number }),
		-- Optional per-entry (or shared model name) tilt toward the camera, in degrees, applied
		-- after the turn: the Scanner's screen and the tape's label face up as they lie.
		PITCH_DEGREES = table.freeze({
			Scanner = 55,
			DataTape = 70,
			-- The metal ores show their node rock, tipped so its vein faces the camera (2026-11-21).
			Coal = 30,
			Iron = 30,
			Silver = 30,
			Bismuth = 30,
			Gold = 30,
		} :: { [string]: number }),
		COLLIDER_PART_NAME = "GameplayCollider",
		-- The lobby server rebuilds MeshParts that have no native mesh size this many at a time
		-- (IndexModelMeshes; the aliens drew at 100x scale without it).
		MESH_REBUILD_CONCURRENCY = 16,
		-- A metal ore's vein texture is dark grey at Index size, so the metals read as plain grey rocks
		-- (Studio, 2026-11-21; human: "they look really flat"). The Index's metal copies show their
		-- parts named MINERAL_PREFIX... untextured, visible and in the ore's MiningConfig uiColor. The
		-- crystal ores' textures read well once turned (YAW_DEGREES), so they keep them.
		ORE_VIEWPORT = table.freeze({
			MINERAL_PREFIX = "Mineral",
			-- Vein colours that differ from the ore's UI colour: Coal's is a pale blue-grey and read as
			-- Silver.
			VEIN_COLORS = table.freeze({
				Coal = Color3.fromRGB(38, 38, 42),
			} :: { [string]: Color3 }),
		}),
		-- Entries that show a shared model under another name (all the tapes).
		MODEL_NAMES = tapeModelNames(),
	}),
}

return table.freeze(IndexConfig)
