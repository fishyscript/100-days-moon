--!strict

type ResourceCategory = "Metal" | "Crystal"

local FUEL_BASE_VALUES = table.freeze({
	Fragment = 3,
	Chunk = 15,
})

local function defineResource(
	gameplayName: string,
	authoredName: string,
	category: ResourceCategory,
	fuelMultiplier: number,
	uiColor: Color3
)
	return {
		category = category,
		authoredName = authoredName,
		fuelMultiplier = fuelMultiplier,
		uiColor = uiColor,
		pickupItemTypes = {
			Fragment = `{gameplayName}_Fragment`,
			Chunk = `{gameplayName}_Chunk`,
		},
		fuelValues = {
			Fragment = FUEL_BASE_VALUES.Fragment * fuelMultiplier,
			Chunk = FUEL_BASE_VALUES.Chunk * fuelMultiplier,
		},
	}
end

local MiningConfig = {
	PICKAXE_DAMAGE = 25,
	SWING_COOLDOWN_SECONDS = 0.8,
	SERVER_COOLDOWN_GRACE_SECONDS = 0.14,
	REQUEST_WINDOW_SECONDS = 1,
	MAX_REQUESTS_PER_SECOND = 8,
	INPUT_BUFFER_SECONDS = 0.12,
	TARGET_UPDATE_HZ = 20,
	AIM_ASSIST_DESKTOP_RADIUS_PIXELS = 42,
	AIM_ASSIST_TOUCH_RADIUS_PIXELS = 72,
	REACH = 10,
	HIT_CONE_DEGREES = 120,
	SERVER_RAYCAST_PADDING_STUDS = 0.75,
	ANIMATION_MARKER = "Hit",
	ANIMATION_PLAYBACK_SPEED = 1.45,
	ANIMATION_FADE_SECONDS = 0.06,
	ANIMATION_HIT_FALLBACK_SECONDS = 0.42,

	STAGE_HEALTH = 75,
	NODE_RESPAWN_ENABLED = false,
	NODE_RESPAWN_SECONDS = 45,
	NODE_PLACEMENT_RETRY_SECONDS = 5,
	NODE_MIN_SPACING = 12,
	NODE_PLACEMENT_ATTEMPTS = 30,
	NODE_PLACEMENT_OVERLAP_SHRINK_STUDS = 0.05,
	ORGANIC_GROUNDING = {
		maxTiltDegrees = 24,
		maxSurfaceSlopeDegrees = 35,
		maximumSinkStuds = 1.25,
		maxSinkHeightRatio = 0.3,
		minExposedHeightRatio = 0.45,
		contactToleranceStuds = 0.015,
	},
	-- Each ore node's position, set by OreSpawner. Under streaming a far node's Model replicates
	-- without its parts, so its pivot reads wrong; tutorial guidance points at this instead.
	GUIDANCE_POSITION_ATTRIBUTE_NAME = "GuidancePosition",
	DROP_SCATTER_RADIUS = 3,
	DROP_HEIGHT = 2,

	ASSETS = {
		ROOT_FOLDER_NAME = "Assets",
		RESOURCES_FOLDER_NAME = "Resources",
		CATEGORY_FOLDER_NAMES = {
			Metal = "Metals",
			Crystal = "Crystals",
		},
		GAMEPLAY_COLLIDER_NAME = "GameplayCollider",
	},

	RESOURCE_ORDER = {
		"Coal",
		"Iron",
		"Silver",
		"Bismuth",
		"Gold",
		"Crimsonite",
		"Rosalite",
		"Veridite",
		"Lunacite",
	},
	NODE_SIZE_ORDER = { "Large", "Medium", "Small" },
	PICKUP_FORM_ORDER = { "Fragment", "Chunk" },
	-- Uniform scale applied to each pickup's authored template when it spawns, by category and form.
	-- The metal chunk template (2.03 x 0.47 x 1.01) is smaller than the metal fragment
	-- (1.72 x 0.76 x 1.09), so a chunk read as the lesser piece; 1.6 makes it about 2.6 times the
	-- fragment's footprint. Crystal chunks are already bigger than their fragments (human,
	-- 2026-11-21: "make chunks bigger than fragments").
	PICKUP_SCALE = {
		Metal = { Fragment = 1, Chunk = 1.6 },
		Crystal = { Fragment = 1, Chunk = 1 },
	},
	FUEL_BASE_VALUES = FUEL_BASE_VALUES,

	RESOURCES = {
		Coal = defineResource("Coal", "Coal", "Metal", 1, Color3.fromRGB(139, 151, 164)),
		Iron = defineResource("Iron", "Iron", "Metal", 1.05, Color3.fromRGB(218, 137, 75)),
		Silver = defineResource("Silver", "Silver", "Metal", 1.1, Color3.fromRGB(210, 231, 241)),
		Bismuth = defineResource("Bismuth", "Bismuth", "Metal", 1.15, Color3.fromRGB(177, 111, 224)),
		Gold = defineResource("Gold", "Gold", "Metal", 1.25, Color3.fromRGB(244, 190, 64)),
		Crimsonite = defineResource("Crimsonite", "Crimsonite", "Crystal", 0, Color3.fromRGB(235, 76, 91)),
		Rosalite = defineResource("Rosalite", "Rosalight", "Crystal", 0, Color3.fromRGB(244, 126, 177)),
		Veridite = defineResource("Veridite", "Veridite", "Crystal", 0, Color3.fromRGB(72, 214, 139)),
		Lunacite = defineResource("Lunacite", "Lunacite", "Crystal", 0, Color3.fromRGB(91, 194, 235)),
	},

	REGION_POOLS = {
		Surface = {
			Coal = 65,
			Iron = 30,
			Rosalite = 5,
		},
		Cave = {
			Coal = 25,
			Iron = 35,
			Silver = 30,
			Veridite = 10,
		},
		Crater = {
			Silver = 40,
			Bismuth = 30,
			Rosalite = 20,
			Lunacite = 10,
		},
		DeepCrater = {
			Bismuth = 35,
			Veridite = 20,
			Lunacite = 20,
			Gold = 15,
			Crimsonite = 10,
		},
	},

	REGION_TYPES = {
		StarterSurface = {
			requiredLevel = 1,
			nodeCount = 6,
			poolName = "Surface",
			minimumLiveMaterials = {
				Iron = 1,
			},
		},
		Surface = {
			requiredLevel = 2,
			nodeCount = 4,
			poolName = "Surface",
		},
		Cave = {
			requiredLevel = 3,
			nodeCount = 6,
			poolName = "Cave",
		},
		Crater = {
			requiredLevel = 4,
			nodeCount = 6,
			poolName = "Crater",
		},
		DeepCrater = {
			requiredLevel = 5,
			nodeCount = 8,
			poolName = "DeepCrater",
		},
	},

	SIZE_WEIGHTS = {
		Metal = {
			Large = 30,
			Medium = 45,
			Small = 25,
		},
		Crystal = {
			Large = 10,
			Medium = 30,
			Small = 60,
		},
	},

	REWARDS = {
		Large = {
			fragmentCount = 1,
			nextSize = "Medium",
		},
		Medium = {
			fragmentCount = 1,
			nextSize = "Small",
		},
		Small = {
			fragmentCount = 1,
			chunkCountByInitialSize = {
				Large = 3,
				Medium = 2,
				Small = 1,
			},
		},
	},

	PRESENTATION = {
		EFFECT_POOL_SIZE = 8,
		EFFECT_SLOT_BUSY_SECONDS = 0.8,
		IMPACT_HIGHLIGHT_POOL_SIZE = 4,
		OBSERVER_MAX_DISTANCE_STUDS = 60,
		PREDICTION_TIMEOUT_SECONDS = 2,
		SURFACE_OFFSET_STUDS = 0.03,
		HIT_VFX_ASSETS_FOLDER_NAME = "Assets",
		HIT_VFX_FOLDER_NAME = "VFX",
		HIT_VFX_ATTACHMENT_NAME = "HitAtt",
		HIT_VFX_EMIT_COUNT_ATTRIBUTE_NAME = "EmitCount",
		DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds",
		DUST_COUNT = 6,
		BREAK_DUST_COUNT = 13,
		DUST_LIFETIME_MIN_SECONDS = 0.22,
		DUST_LIFETIME_MAX_SECONDS = 0.38,
		DUST_SPEED_MIN = 0.8,
		DUST_SPEED_MAX = 2.1,
		DUST_DRAG = 3.5,
		DUST_UPWARD_ACCELERATION = 0.8,
		DUST_SPREAD_DEGREES = 40,
		DUST_ROTATION_SPEED = 25,
		DUST_START_SIZE = 0.45,
		DUST_END_SIZE = 0.85,
		CHIP_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
		CHIP_COUNT = 4,
		BREAK_CHIP_COUNT = 9,
		CHIP_LIFETIME_MIN_SECONDS = 0.16,
		CHIP_LIFETIME_MAX_SECONDS = 0.28,
		CHIP_SPEED_MIN = 2.5,
		CHIP_SPEED_MAX = 5.2,
		CHIP_DOWNWARD_ACCELERATION = 10,
		CHIP_SPREAD_DEGREES = 55,
		CHIP_ROTATION_SPEED = 120,
		CHIP_START_SIZE = 0.16,
		CHIP_END_SIZE = 0.04,
		SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
		SPARK_LIFETIME_MIN_SECONDS = 0.08,
		SPARK_LIFETIME_MAX_SECONDS = 0.16,
		SPARK_SPEED_MIN = 4,
		SPARK_SPEED_MAX = 8,
		SPARK_DRAG = 1.5,
		SPARK_SPREAD_DEGREES = 32,
		SPARK_START_SIZE = 0.11,
		SPARK_END_SIZE = 0.015,
		ROCK_COLOR = Color3.fromRGB(105, 107, 110),
		TARGET_COLOR = Color3.fromRGB(255, 255, 255),
		-- *_CUE_NAME are SoundCueConfig cues; the authored *_SOUND_NAME Studio sounds play
		-- only while a cue has no upload. *_EFFECT_NAME are EffectPool templates
		-- (tools/vfx/effects_mining.py). PITCH scales both the cue and the authored sound.
		IMPACT_FAMILIES = {
			Rock = {
				DUST_COUNT_MULTIPLIER = 1.2,
				CHIP_COUNT_MULTIPLIER = 0.75,
				SPARK_COUNT = 0,
				AUTHORED_EMITTER_MULTIPLIER = 0.85,
				SOUND_VARIATION_MULTIPLIER = 0.8,
				HIT_SOUND_NAME = "rockHit",
				BREAK_SOUND_NAME = "ShellBreak",
				HIT_CUE_NAME = "ore_hit_rock",
				BREAK_CUE_NAME = "ore_break_rock",
				PITCH = 1,
				BREAK_EFFECT_NAME = "OreBreak",
				DEPLETE_EFFECT_NAME = "OreDeplete",
			},
			Metal = {
				DUST_COUNT_MULTIPLIER = 0.65,
				CHIP_COUNT_MULTIPLIER = 1.25,
				SPARK_COUNT = 2,
				AUTHORED_EMITTER_MULTIPLIER = 1,
				SOUND_VARIATION_MULTIPLIER = 1,
				HIT_SOUND_NAME = "IronHit",
				BREAK_SOUND_NAME = "IronBreak",
				HIT_CUE_NAME = "ore_hit_metal",
				BREAK_CUE_NAME = "ore_break_metal",
				PITCH = 1,
				BREAK_EFFECT_NAME = "OreBreak",
				DEPLETE_EFFECT_NAME = "OreDeplete",
			},
			Crystal = {
				DUST_COUNT_MULTIPLIER = 0.4,
				CHIP_COUNT_MULTIPLIER = 1.5,
				SPARK_COUNT = 3,
				AUTHORED_EMITTER_MULTIPLIER = 0.8,
				SOUND_VARIATION_MULTIPLIER = 1.5,
				HIT_SOUND_NAME = "CrystalHit",
				BREAK_SOUND_NAME = "CrystalBreak",
				HIT_CUE_NAME = "ore_hit_crystal",
				BREAK_CUE_NAME = "ore_break_crystal",
				PITCH = 1,
				BREAK_EFFECT_NAME = "OreBreak",
				DEPLETE_EFFECT_NAME = "OreDeplete",
			},
			-- Buried-supply outcrops (presentation only): dug regolith, so rock sounds
			-- pitched down, extra dust and no sparks or authored hit sparkle.
			Outcrop = {
				DUST_COUNT_MULTIPLIER = 1.5,
				CHIP_COUNT_MULTIPLIER = 0.6,
				SPARK_COUNT = 0,
				AUTHORED_EMITTER_MULTIPLIER = 0,
				SOUND_VARIATION_MULTIPLIER = 0.8,
				HIT_SOUND_NAME = "rockHit",
				BREAK_SOUND_NAME = "ShellBreak",
				HIT_CUE_NAME = "ore_hit_rock",
				BREAK_CUE_NAME = "ore_break_rock",
				PITCH = 0.82,
				BREAK_EFFECT_NAME = "OutcropBreak",
				DEPLETE_EFFECT_NAME = "OutcropBreak",
			},
		},
		-- The family for OutcropConfig.DISPLAY_NAME ore types.
		OUTCROP_IMPACT_FAMILY = "Outcrop",
		TARGET_FILL_TRANSPARENCY = 0.91,
		TARGET_OUTLINE_TRANSPARENCY = 0.18,
		IMPACT_FILL_TRANSPARENCY = 0.42,
		IMPACT_OUTLINE_TRANSPARENCY = 0.06,
		IMPACT_HIGHLIGHT_SECONDS = 0.18,
		-- Reticle art and tints live in HUDConfig.RETICLE.
		RETICLE_IMPACT_SCALE = 1.12,
		RETICLE_BREAK_SCALE = 1.2,
		RETICLE_PULSE_SECONDS = 0.16,
		CAMERA_KICK_PITCH_DEGREES = 0.5,
		CAMERA_KICK_VERTICAL_STUDS = 0.034,
		CAMERA_KICK_DURATION_SECONDS = 0.22,
		CAMERA_KICK_RESPONSE = 7,
		CAMERA_KICK_TOUCH_MULTIPLIER = 0.72,
		CAMERA_BREAK_STRENGTH = 1.55,
		CAMERA_SHAKE_FREQUENCY_HZ = 18,
		CAMERA_SHAKE_SECONDARY_FREQUENCY_MULTIPLIER = 1.47,
		CAMERA_SHAKE_HORIZONTAL_STUDS = 0.046,
		CAMERA_SHAKE_VERTICAL_STUDS = 0.032,
		CAMERA_SHAKE_DEPTH_STUDS = 0.018,
		CAMERA_SHAKE_PITCH_DEGREES = 0.22,
		CAMERA_SHAKE_YAW_DEGREES = 0.3,
		CAMERA_SHAKE_ROLL_DEGREES = 0.38,
		HAPTIC_RADIUS_STUDS = 12,
		SOUND_FOLDER_NAME = "MiningSFX",
		DEFAULT_HIT_SOUND_NAME = "rockHit",
		-- A full miss plays this SoundCueConfig cue on the swinger; SWING_SOUND_NAMES are
		-- the authored takes it falls back to while the cue has no upload.
		SWING_CUE_NAME = "pickaxe_swing",
		SWING_SOUND_NAMES = { "PickaxeSwing" },
		NODE_HIT_SOUND_NAMES = { "ShellHit1", "ShellHit2", "ShellHit3" },
		STAGE_BREAK_SOUND_NAME = "ShellBreak",
		METAL_HIT_SOUND_NAME = "IronHit",
		CRYSTAL_HIT_SOUND_NAME = "CrystalHit",
		METAL_BREAK_SOUND_NAME = "IronBreak",
		CRYSTAL_BREAK_SOUND_NAME = "CrystalBreak",
		-- Pooled copies per authored sound, so fallback hits stop cloning after warm-up.
		AUTHORED_SOUND_VOICES = 3,
		SOUND_PLAYBACK_VARIATION = 0.04,
		MOBILE_BUTTON_READY_COLOR = Color3.fromRGB(18, 71, 84),
		MOBILE_BUTTON_IDLE_COLOR = Color3.fromRGB(19, 28, 39),
		MOBILE_BUTTON_READY_STROKE_COLOR = Color3.fromRGB(82, 221, 227),
		MOBILE_BUTTON_IDLE_STROKE_COLOR = Color3.fromRGB(99, 112, 126),
		MOBILE_BUTTON_TEXT_COLOR = Color3.fromRGB(235, 249, 250),
		MOBILE_BUTTON_IDLE_TEXT_COLOR = Color3.fromRGB(151, 164, 176),
	},

	-- Name and layer-health bar over ores (OreHealthBarController, release list item 10). Size,
	-- colors and motion come from GameConfig.ENEMIES.HEALTH_BAR, so ore and alien bars match.
	ORE_HEALTH_BAR = {
		ENABLED = true,
		GUI_NAME = "OreHealthBar",
		NODE_TAG = "OreNode",
		HEALTH_ATTRIBUTE = "Health",
		MAX_HEALTH_ATTRIBUTE = "MaxHealth",
		ORE_TYPE_ATTRIBUTE = "OreType",
		NODE_ID_ATTRIBUTE = "NodeId",
		STAGE_ATTRIBUTE = "Stage",
		-- Final stages: OreSpawner's last layer, and OutcropSystem's opened cache.
		DEPLETED_STAGES = { "Depleted", "Spent" },
		-- After a hit the bar stays up this long, aimed at or not (anyone's hit counts).
		RECENT_HIT_SECONDS = 3,
		MAX_DISTANCE_STUDS = 60,
		-- A hidden bar returns this much closer, so it can't flicker at the edge.
		DISTANCE_HYSTERESIS_STUDS = 4,
		-- Engine cull past the fade distance, in case the poll is late.
		MAX_DISTANCE_BACKSTOP_STUDS = 70,
		VISIBILITY_POLL_SECONDS = 0.2,
		HEIGHT_MARGIN_STUDS = 0.75,
		-- A bar hidden this long is destroyed, so ores only aimed at once don't keep one.
		RELEASE_SECONDS = 2,
		-- A model arriving with a NodeId that left this recently is that node's next layer.
		HANDOFF_SECONDS = 0.5,
	},

	-- The first oxygen tank's ore near home (spec starter-bracelet-and-replay, A2): when the
	-- restored camp has no live rock of one of these within MAX_RADIUS_STUDS of the generator,
	-- StarterOreSystem adds one transient node (never respawns, not saved) on a ring just
	-- outside the level-1 shield.
	STARTER_ORE = {
		ENABLED = true,
		MATERIALS = { "Iron", "Coal" },
		MAX_RADIUS_STUDS = 64,
		-- Studs past the level-1 shield edge for the innermost candidate ring.
		SHIELD_MARGIN_STUDS = 4,
		RING_COUNT = 3,
		STEPS_PER_RING = 12,
		NODE_SIZE = "Small",
		TAG = "StarterOre",
		ATTEMPTS = 4,
		RETRY_SECONDS = 5,
	},
}

return table.freeze(MiningConfig)
