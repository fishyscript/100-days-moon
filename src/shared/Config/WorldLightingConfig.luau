--!strict

local MapGenerationConfig = require(script.Parent:WaitForChild("MapGenerationConfig"))

local WorldLightingConfig = {
	SYSTEM_PRIORITY = 14,
	GAME_MAP_NAME = "GameMap",
	GAME_MAP_WAIT_SECONDS = 20,
	OWNED_ATTRIBUTE_NAME = "WorldLightingOwned",
	ATTRIBUTES = {
		DIAGNOSTICS_ENABLED = MapGenerationConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED,
		DIAGNOSTIC_MODE = MapGenerationConfig.ATTRIBUTES.DIAGNOSTIC_MODE,
	},
	MODES = {
		NORMAL = "Normal",
		NEUTRAL_TERRAIN = "NeutralTerrain",
		NO_ATMOSPHERE = "NoAtmosphere",
		NO_POST_PROCESSING = "NoPostProcessing",
	},
	DIAGNOSTICS = {
		-- Diagnostic lighting is intentionally unavailable in live production servers.
		ALLOW_OUTSIDE_STUDIO = false,
	},
	EFFECT_NAMES = {
		ATMOSPHERE = "Atmosphere",
		COLOR_CORRECTION = "ColorCorrection",
		BLOOM = "Bloom",
		BLUR = "Blur",
		DEPTH_OF_FIELD = "DepthOfField",
		SUN_RAYS = "SunRays",
	},
	STARS = {
		STAR_COUNT = 3000,
		SHOOTING_STARS = {
			ENABLED = true,
			RETRY_SECONDS = 1,
			FOLDER_NAME = "NightSkyShootingStars",
			PART_NAME = "ShootingStar",
			TRAIL_NAME = "MeteorTrail",
			INTERVAL_MIN = 2,
			INTERVAL_MAX = 4.2,
			BURST_CHANCE = 0.25,
			BURST_MIN = 2,
			BURST_MAX = 3,
			BURST_GAP_MIN = 0.08,
			BURST_GAP_MAX = 0.2,
			SPAWN_DISTANCE_MIN = 220,
			SPAWN_DISTANCE_MAX = 300,
			SPAWN_HORIZONTAL_MIN = -0.42,
			SPAWN_HORIZONTAL_MAX = 0.42,
			SPAWN_VERTICAL_MIN = 0.22,
			SPAWN_VERTICAL_MAX = 0.55,
			TRAVEL_DISTANCE_MIN = 150,
			TRAVEL_DISTANCE_MAX = 230,
			TRAVEL_DOWN_MIN = -0.32,
			TRAVEL_DOWN_MAX = -0.18,
			REVERSE_DIRECTION_CHANCE = 0.18,
			DURATION_MIN = 0.32,
			DURATION_MAX = 0.52,
			CORE_SIZE_MIN = 1.2,
			CORE_SIZE_MAX = 2,
			CORE_COLOR = Color3.fromRGB(225, 242, 255),
			CORE_TRANSPARENCY = 0.04,
			CORE_FADE_START_FRACTION = 0.65,
			CORE_FADE_DURATION_FRACTION = 0.35,
			ATTACHMENT_OFFSET_SCALE = 0.52,
			TRAIL_LIFETIME_MIN = 0.25,
			TRAIL_LIFETIME_MAX = 0.38,
			TRAIL_LIGHT_EMISSION = 1,
			TRAIL_LIGHT_INFLUENCE = 0,
			TRAIL_BRIGHTNESS = 2.5,
			TRAIL_COLOR_START = Color3.fromRGB(245, 251, 255),
			TRAIL_COLOR_END = Color3.fromRGB(125, 175, 235),
			TRAIL_TRANSPARENCY_START = 0.03,
			TRAIL_TRANSPARENCY_MID_TIME = 0.18,
			TRAIL_TRANSPARENCY_MID = 0.08,
			TRAIL_WIDTH_MID_TIME = 0.7,
			TRAIL_WIDTH_MID = 0.38,
			CLEANUP_PADDING_SECONDS = 0.2,
		},
	},
	FLASHLIGHT = {
		ENABLED = true,
		CONTROLLER_PRIORITY = 66,
		RENDER_STEP_NAME = "CameraFlashlightController",
		RENDER_PRIORITY_OFFSET = 10,
		RIG_NAME = "LocalCameraFlashlight",
		LIGHT_NAME = "Beam",
		OWNED_ATTRIBUTE_NAME = "CameraFlashlightOwned",
		ORIGIN_FORWARD_OFFSET_STUDS = 0.35,
		RIG_SIZE_STUDS = 0.05,
		BRIGHTNESS = 8,
		RANGE_STUDS = 28,
		ANGLE_DEGREES = 44,
		COLOR = Color3.fromRGB(235, 245, 255),
		SHADOWS = false,
	},
	PROFILES = {
		-- The "misty moonlight" look (picked by the human from Studio screenshots,
		-- 2026-11-05): a lit silver-lavender haze that hides the distance, a glowing sun
		-- and a black starry sky. The atmosphere needs sunlight to glow, so Brightness
		-- is no longer 0. Bloom only shows with Performance Mode off (GraphicsQuality).
		NORMAL = {
			lighting = {
				ambient = Color3.fromRGB(70, 72, 96),
				brightness = 1.2,
				clockTime = 15.25,
				colorShiftBottom = Color3.fromRGB(2, 4, 8),
				colorShiftTop = Color3.fromRGB(3, 8, 14),
				environmentDiffuseScale = 0.58,
				environmentSpecularScale = 0.65,
				exposureCompensation = 0.15,
				fogColor = Color3.fromRGB(78, 86, 105),
				fogEnd = 100000,
				fogStart = 0,
				globalShadows = true,
				outdoorAmbient = Color3.fromRGB(96, 100, 128),
				shadowSoftness = 0.18,
			},
			atmosphere = {
				color = Color3.fromRGB(205, 210, 232),
				-- The haze away from the sun; kept light so that side glows too.
				decay = Color3.fromRGB(188, 182, 232),
				density = 0.5,
				glare = 0.5,
				-- Above about 2 the haze climbs the sky and hides the stars.
				haze = 2,
				-- Keeps the haze to a band at the horizon; 0 leaves no band, 0.5 fills the sky.
				offset = 0.15,
			},
			colorCorrection = {
				brightness = 0,
				contrast = -0.04,
				enabled = true,
				saturation = -0.05,
				tintColor = Color3.fromRGB(230, 232, 255),
			},
			bloom = {
				enabled = true,
				intensity = 0.5,
				size = 32,
				threshold = 1.2,
			},
			blur = {
				enabled = false,
				size = 0,
			},
			depthOfField = {
				enabled = false,
				farIntensity = 0.1,
				focusDistance = 64,
				inFocusRadius = 120,
				nearIntensity = 0,
			},
			sunRays = {
				enabled = false,
				intensity = 0,
				spread = 0.18,
			},
		},
		NEUTRAL_TERRAIN = {
			lighting = {
				ambient = Color3.fromRGB(96, 96, 96),
				-- Neutral sun for slope reads in terrain QA (docs/WorldGenerationQA.md).
				brightness = 2,
				clockTime = 14.5,
				colorShiftBottom = Color3.new(0, 0, 0),
				colorShiftTop = Color3.new(0, 0, 0),
				environmentDiffuseScale = 0.7,
				environmentSpecularScale = 0.35,
				exposureCompensation = 0,
				fogColor = Color3.fromRGB(128, 128, 128),
				fogEnd = 1000000,
				fogStart = 0,
				globalShadows = true,
				outdoorAmbient = Color3.fromRGB(128, 128, 128),
				shadowSoftness = 0.25,
			},
		},
	},
	NO_ATMOSPHERE = {
		DENSITY = 0,
		GLARE = 0,
		HAZE = 0,
		LEGACY_FOG_END = 1000000,
		LEGACY_FOG_START = 0,
	},
}

local function deepFreeze(value: any): any
	if type(value) ~= "table" or table.isfrozen(value) then
		return value
	end
	for _, child in value do
		deepFreeze(child)
	end
	table.freeze(value)
	return value
end

return deepFreeze(WorldLightingConfig)
