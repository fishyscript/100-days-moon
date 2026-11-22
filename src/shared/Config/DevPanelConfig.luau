--!strict

-- Dev panel tunables (docs/specs/dev-panel.md). The allowlist itself is server-only, in
-- src/server-shared/DevAccessConfig.luau, so clients never see it.

export type Choice = {
	id: string,
	label: string,
}

local DevPanelConfig = {
	ATTRIBUTES = table.freeze({
		-- Player attribute, set by the server for a listed player (any player in Studio).
		ALLOWED = "DevPanelAllowed",
		-- Workspace attribute: true once a game-changing command made this run a dev run.
		DEV_RUN = "DevRun",
		-- Player attribute, server-set; RunState.IsDevGodMode honours it only in a dev run.
		GOD_MODE = "DevGodMode",
		-- Workspace attribute: true while the panel holds the day timer.
		DAY_HELD = "DevDayHeld",
		-- Workspace attribute (Studio only): true makes Studio use the live allowlist.
		LIVE_RULES_IN_STUDIO = "DevPanelLiveRulesInStudio",
		-- Client-local Lighting attribute read by DayNightController: a ClockTime (0-24) to show,
		-- or nil for the real day/night.
		CLOCK_OVERRIDE = "DevClockOverride",
		-- Enemy model attribute marking aliens the panel spawned (for the alive cap).
		SPAWNED_ENEMY = "DevPanelSpawned",
	}),

	KEYS = table.freeze({
		TOGGLE_PANEL = Enum.KeyCode.F8,
		TOGGLE_UI = Enum.KeyCode.F7,
		TOGGLE_FREECAM = Enum.KeyCode.F6,
	}),

	REQUESTS = table.freeze({
		-- Per player: at most this many requests in any rolling second.
		PER_SECOND = 5,
		SPAWN_COOLDOWN_SECONDS = 0.5,
		-- Choice strings longer than this are refused before any lookup.
		MAX_CHOICE_LENGTH = 32,
	}),

	RUN = table.freeze({
		JUMP_DAY_MIN = 2,
		-- Jump to 99, then End day, wins the run (TOTAL_DAYS_TO_WIN is 100).
		JUMP_DAY_MAX = 99,
		FUEL_STEPS = table.freeze({ 20, 100 }),
		-- RepairGenerator:<seconds> of hand repair; the hook caps it at MAX_REPAIR_SECONDS.
		REPAIR_SECONDS = 600,
	}),

	ALIENS = table.freeze({
		MAX_PER_SPAWN = 10,
		MAX_ALIVE = 30,
		-- Spawned aliens stand on a ring of this radius around the aim point.
		SPREAD_STUDS = 6,
		-- Never frozen by the panel: BurrowerSystem steers these itself (dives) and would undo it.
		NO_FREEZE = table.freeze({ "BurrowerAlien" }),
		TYPES = table.freeze({
			table.freeze({ id = "SwordAlien", label = "Scythe" }),
			table.freeze({ id = "RifleAlien", label = "Lancer" }),
			table.freeze({ id = "BruteAlien", label = "Brute" }),
			table.freeze({ id = "SapperAlien", label = "Sapper" }),
			table.freeze({ id = "BurrowerAlien", label = "Burrower" }),
		}) :: { Choice },
	}),

	PLAYER = table.freeze({
		-- Ground tools (GameConfig.GROUND_TOOLS) spawn as loadout pickups; the rest as world items.
		ITEMS = table.freeze({
			table.freeze({ id = "SpaceKnife", label = "Space Knife" }),
			table.freeze({ id = "EnergyRifle", label = "Energy Rifle" }),
			table.freeze({ id = "Pickaxe", label = "Pickaxe" }),
			table.freeze({ id = "LunarTechPickaxeT2", label = "Pickaxe T2" }),
			table.freeze({ id = "LunarTechPickaxeT3", label = "Pickaxe T3" }),
			table.freeze({ id = "LunarTechPickaxeT4", label = "Pickaxe T4" }),
			table.freeze({ id = "LunarBraceletT1", label = "Bracelet T1" }),
			table.freeze({ id = "LunarBraceletT2", label = "Bracelet T2" }),
			table.freeze({ id = "LunarBraceletT3", label = "Bracelet T3" }),
			table.freeze({ id = "OxygenCapacityUpgradeT1", label = "Oxygen T1" }),
			table.freeze({ id = "OxygenCapacityUpgradeT2", label = "Oxygen T2" }),
			table.freeze({ id = "OxygenCapacityUpgradeT3", label = "Oxygen T3" }),
			table.freeze({ id = "RepairHammer", label = "Repair Hammer" }),
			table.freeze({ id = "MedGel", label = "Med Gel" }),
			table.freeze({ id = "Battery", label = "Battery" }),
			table.freeze({ id = "Flare", label = "Flare" }),
			table.freeze({ id = "Scanner", label = "Scanner" }),
			table.freeze({ id = "EmergencyFuelCell", label = "Fuel Cell" }),
			table.freeze({ id = "RationBar", label = "Ration Bar" }),
			table.freeze({ id = "Lunar_MRE", label = "MRE" }),
		}) :: { Choice },
		-- Items drop this far in front of the player's feet.
		ITEM_DROP_FORWARD_STUDS = 4,
		MATERIAL_STEPS = table.freeze({ 10, 50 }),
		-- Teleport and spawn targets must lie within the last reveal ring (WorldGeometry) plus this.
		MAP_MARGIN_STUDS = 40,
		-- Grounding a target: a ray from just above it (so aiming under a roof stays under it), then,
		-- over a hole, one from high above. The rays reach this far down.
		GROUND_RAY_LIFT_STUDS = 3,
		GROUND_RAY_UP_STUDS = 300,
		GROUND_RAY_DOWN_STUDS = 600,
		-- Lift above the ground hit so the character lands on its feet.
		TELEPORT_LIFT_STUDS = 4,
	}),

	FREECAM = table.freeze({
		-- Studs per second; scroll moves the base speed through this range.
		SPEED_DEFAULT = 24,
		SPEED_MIN = 2,
		SPEED_MAX = 160,
		SPEED_SCROLL_FACTOR = 1.15,
		FAST_MULTIPLIER = 3,
		SLOW_MULTIPLIER = 0.25,
		-- Radians per pixel of mouse movement, and per second at full gamepad stick.
		LOOK_MOUSE_SENSITIVITY = 0.0035,
		LOOK_GAMEPAD_SPEED = 2.4,
		GAMEPAD_DEADZONE = 0.15,
		-- Pitch is clamped short of straight up and down.
		PITCH_LIMIT_RADIANS = math.rad(85),
		-- Smoothing 0 is snappy, 1 a slow glide: the response half-life goes up to this.
		SMOOTHING_DEFAULT = 0.35,
		MAX_HALF_LIFE_SECONDS = 0.6,
		FOV_DEFAULT = 70,
		FOV_MIN = 20,
		FOV_MAX = 100,
		-- ContextActionService priority for the free camera's input sink (above cutscene locks).
		INPUT_PRIORITY_OFFSET = 200,
	}),

	MOVES = table.freeze({
		MAX_MARKS = 6,
		DURATION_DEFAULT = 6,
		DURATION_MIN = 1,
		DURATION_MAX = 30,
		ORBIT_RADIUS_DEFAULT = 20,
		ORBIT_RADIUS_MIN = 4,
		ORBIT_RADIUS_MAX = 120,
		-- Degrees per second.
		ORBIT_SPEED_DEFAULT = 12,
		ORBIT_SPEED_MIN = 2,
		ORBIT_SPEED_MAX = 90,
		-- The orbit centre is where the camera ray hits, or this far ahead when it hits nothing.
		ORBIT_FALLBACK_DISTANCE = 30,
		AIM_RAY_DISTANCE = 1000,
	}),

	THIRD_PERSON = table.freeze({
		ZOOM_DEFAULT = 12,
		ZOOM_MIN = 4,
		ZOOM_MAX = 40,
	}),

	-- The time-of-day override's night darkness: full day from dawn to dusk (the HUD clock's sun
	-- hours), full night outside, blended over this many hours around each.
	TIME_OF_DAY = table.freeze({
		DAWN_HOUR = 6,
		DUSK_HOUR = 18,
		BLEND_HOURS = 1.5,
	}),

	DEPTH_OF_FIELD = table.freeze({
		FOCUS_DEFAULT = 30,
		FOCUS_MIN = 2,
		FOCUS_MAX = 300,
		STRENGTH_DEFAULT = 0.5,
		IN_FOCUS_RADIUS = 12,
	}),

	UI = table.freeze({
		WIDTH = 340,
		-- The panel never takes more than this share of the screen height. Short screens (phones in
		-- landscape) get a taller panel and a one-line status, so more rows fit.
		MAX_HEIGHT_SCALE = 0.86,
		SMALL_SCREEN_HEIGHT = 420,
		SMALL_MAX_HEIGHT_SCALE = 0.96,
		ROW_HEIGHT = 30,
		PADDING = 8,
		CORNER_RADIUS = 8,
		TEXT_SIZE = 15,
		-- Above the cutscene overlays (RaidCutsceneOverlay 1000001, RunIntroOverlay 1000002) and
		-- their input blocker, so the panel works during cutscenes.
		DISPLAY_ORDER = 2000000,
		OPEN_TWEEN_SECONDS = 0.18,
		PRESS_TWEEN_SECONDS = 0.08,
		-- The touch DEV button, and its opacity while all UI is hidden.
		DEV_BUTTON_SIZE = 44,
		DEV_BUTTON_HIDDEN_TRANSPARENCY = 0.85,
		COLORS = table.freeze({
			BACKGROUND = Color3.fromRGB(16, 18, 24),
			ROW = Color3.fromRGB(30, 34, 44),
			ROW_ON = Color3.fromRGB(52, 120, 92),
			ACCENT = Color3.fromRGB(240, 170, 60),
			TEXT = Color3.fromRGB(235, 238, 245),
			TEXT_DIM = Color3.fromRGB(150, 156, 170),
			DANGER = Color3.fromRGB(170, 60, 60),
		}),
		BACKGROUND_TRANSPARENCY = 0.08,
	}),
}

return table.freeze(DevPanelConfig)
