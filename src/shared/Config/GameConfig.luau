--!strict

local GameConfig = {
	PLACE_IDS = {
		LOBBY = 92212675925524,
		GAME = 114300851838412,
	},

	RUN = {
		START_DELAY_SECONDS = 0,
		PLAYER_READY_TIMEOUT_SECONDS = 30,
		PLAYER_READY_CHECK_INTERVAL_SECONDS = 0.05,
		TOTAL_DAYS_TO_WIN = 100,
		DAY_LENGTH_SECONDS = 240,
		STATE_REPLICATION_INTERVAL_SECONDS = 1,
	},

	STUDIO_TEST = {
		ATTRIBUTE_NAME = "StudioFastMode",
		RUN_START_DELAY_SECONDS = 0,
		DAY_LENGTH_SECONDS = 2,
	},

	OXYGEN = {
		MAX = 100,
		DRAIN_PER_SECOND = 0.5,
		REGEN_PER_SECOND = 5,
		UPDATE_INTERVAL_SECONDS = 0.25,
	},

	LOADOUT = {
		HOTBAR_SIZE = 5,
		PICKAXE_SLOT = 1,
		SACK_SLOT = 2,
		EQUIP_COOLDOWN_SECONDS = 0.1,
	},

	MINING = {
		PICKAXE_DAMAGE = 25,
		SWING_COOLDOWN_SECONDS = 0.8,
		REACH = 10,
		HIT_CONE_DEGREES = 120,
		ANIMATION_ID = "rbxassetid://126022285109645",
		ANIMATION_MARKER = "Hit",
		ANIMATION_HIT_FALLBACK_SECONDS = 0.6,
		SHELL_HEALTH = 100,
		CORE_HEALTH = 75,
		SHELL_PIECE_COUNT = 6,
		SHELL_DEBRIS_LIFETIME_SECONDS = 2,
		NODE_RESPAWN_SECONDS = 45,
		NODE_PLACEMENT_RETRY_SECONDS = 5,
		NODE_MIN_SPACING = 12,
		NODE_PLACEMENT_ATTEMPTS = 30,
		NODE_CORE_SIZE = 4,
		NODE_SHELL_RADIUS = 3.6,
		DROP_SCATTER_RADIUS = 3,
		DROP_HEIGHT = 2,
	},

	WORLD_ITEMS = {
		GRAB_DISTANCE = 12,
		SELECTION_RAY_DISTANCE = 1000,
		MAX_DRAG_DISTANCE = 18,
		DESKTOP_MAX_DRAG_DISTANCE = 14,
		DESKTOP_HOVER_UPDATE_HZ = 30,
		DESKTOP_DRAG_DEPTH_BIAS = 2,
		DESKTOP_MIN_DRAG_DEPTH = 4,
		DESKTOP_DRAG_RESPONSIVENESS = 30,
		DESKTOP_HOVER_HIGHLIGHT_FILL_COLOR = Color3.fromRGB(75, 178, 255),
		DESKTOP_HOVER_HIGHLIGHT_FILL_TRANSPARENCY = 0.75,
		DESKTOP_HOVER_HIGHLIGHT_OUTLINE_COLOR = Color3.fromRGB(75, 178, 255),
		DESKTOP_HOVER_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0,
		DESKTOP_HIGHLIGHT_FILL_COLOR = Color3.fromRGB(255, 255, 255),
		DESKTOP_HIGHLIGHT_FILL_TRANSPARENCY = 0.75,
		DESKTOP_HIGHLIGHT_OUTLINE_COLOR = Color3.fromRGB(255, 255, 255),
		DESKTOP_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0,
		MOBILE_CARRY_RADIUS = 8,
		MOBILE_CARRY_HEIGHT = 2.5,
		DRAG_UPDATE_HZ = 15,
		DRAG_TIMEOUT_SECONDS = 1,
		IDLE_LIFETIME_SECONDS = 180,
		GLOBAL_CAP = 150,
		DROP_DISTANCE = 8,
		SPILL_RADIUS = 6,
		ITEM_SIZE = 2,
	},

	SACK = {
		STARTING_CAPACITY = 5,
		STORE_COOLDOWN_SECONDS = 0.15,
		DROP_COOLDOWN_SECONDS = 0.2,
		QUICK_RIGHT_CLICK_SECONDS = 0.2,
		QUICK_RIGHT_CLICK_MAX_MOVEMENT = 6,
	},

	NETWORK = {
		MAX_REQUESTS_PER_SECOND = 20,
		MAX_DRAG_UPDATES_PER_SECOND = 20,
	},

	HUD = {
		STORE_PROMPT_SHOW_SECONDS = 0.14,
		STORE_PROMPT_HIDE_SECONDS = 0.1,
		DAY_TRANSITION_FADE_IN_SECONDS = 0.24,
		DAY_TRANSITION_TICK_SECONDS = 0.1,
		DAY_TRANSITION_HOLD_SECONDS = 0.75,
		DAY_TRANSITION_FADE_OUT_SECONDS = 0.32,
	},

	GENERATOR = {
		STARTING_LEVEL = 1,
		STARTING_FUEL_PERCENT = 50,
		MAX_FUEL_PERCENT = 100,
		INTAKE_SCAN_INTERVAL_SECONDS = 0.25,
		INTAKE_SIZE = Vector3.new(12, 10, 12),
		INTAKE_OFFSET = Vector3.new(10, 1, 0),
		LEVELS = {
			[1] = { fuelRequirement = 100, shieldRadius = 36, drainPercentPerSecond = 0.2 },
			[2] = { fuelRequirement = 300, shieldRadius = 60, drainPercentPerSecond = 0.15 },
			[3] = { fuelRequirement = 750, shieldRadius = 90, drainPercentPerSecond = 0.1 },
			[4] = { fuelRequirement = 1500, shieldRadius = 125, drainPercentPerSecond = 0.05 },
			[5] = { fuelRequirement = 0, shieldRadius = 165, drainPercentPerSecond = 0 },
		},
	},

	MAP_REVEAL = {
		BOUNDARY_SEGMENTS = 48,
		BOUNDARY_HEIGHT = 24,
		BOUNDARY_THICKNESS = 4,
		BOUNDARY_OVERLAP = 1.15,
	},

	ORES = {
		Iron = {
			rarity = 1,
			fuelValue = 5,
			dropCount = 3,
			color = Color3.fromRGB(116, 124, 132),
			highlightColor = nil,
		},
		Crystal = {
			rarity = 3,
			fuelValue = 15,
			dropCount = 3,
			color = Color3.fromRGB(76, 208, 226),
			highlightColor = Color3.fromRGB(138, 244, 255),
		},
	},

	ORE_REGION_TYPES = {
		StarterSurface = {
			requiredLevel = 1,
			nodeCount = 6,
			weights = { Iron = 100 },
		},
		Surface = {
			requiredLevel = 2,
			nodeCount = 4,
			weights = { Iron = 100 },
		},
		Cave = {
			requiredLevel = 3,
			nodeCount = 6,
			weights = { Iron = 60, Crystal = 40 },
		},
		Crater = {
			requiredLevel = 4,
			nodeCount = 6,
			weights = { Iron = 20, Crystal = 80 },
		},
		DeepCrater = {
			requiredLevel = 5,
			nodeCount = 8,
			weights = { Crystal = 100 },
		},
	},

	RAGDOLL = {
		BODY_LIFETIME_SECONDS = 0,
		SOCKET_UPPER_ANGLE = 45,
		SOCKET_TWIST_LOWER_ANGLE = -45,
		SOCKET_TWIST_UPPER_ANGLE = 45,
	},
}

return table.freeze(GameConfig)
