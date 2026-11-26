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
		-- The authored Sky keeps Roblox's default moon, which rises opposite the sun at night. The
		-- run is on the Moon, so it's drawn at 0 (nothing).
		MOON_ANGULAR_SIZE = 0,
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
	-- Day and night, step 1 (docs/specs/day-night.md): DayNightController moves the sun through
	-- each day and darkens raids, on the client, over the NORMAL profile below. Clock times are
	-- Lighting.ClockTime hours. The look values are first guesses for the human's look review.
	DAY_NIGHT = {
		ENABLED = true,
		CONTROLLER_PRIORITY = 68,
		-- The sun's path through a counting day, then through the dusk window to the horizon.
		DAY_START_CLOCK = 9,
		DUSK_START_CLOCK = 17,
		SUNSET_CLOCK = 18.5,
		-- Where the sky is held through a raid night (moonlight).
		NIGHT_CLOCK = 0,
		-- Darkness is a 0-1 weight from this profile's NORMAL lighting toward NIGHT.
		DUSK_DARKNESS = 0.3,
		SHORT_NIGHT_DARKNESS = 0.6,
		-- A day change with no raid is a time-lapse night through the day banner, never shorter
		-- than this.
		SHORT_NIGHT_MIN_SECONDS = 4,
		DAWN_SECONDS = 8,
		-- The raid dusk lasts the raid callout (RAIDS.WARNING.CALLOUT_SECONDS), capped to this share
		-- of the day (Studio fast mode's 30 s days).
		RAID_DUSK_MAX_DAY_FRACTION = 0.25,
		-- When the run's light starts moving after the opening, it blends from the fixed profile.
		ACTIVATE_BLEND_SECONDS = 3,
		-- Fastest darkness change per second; smooths an attribute arriving a frame late.
		MAX_DARKNESS_RATE_PER_SECOND = 1,
		-- Fastest the sun moves forward (the short night's time-lapse is about 3.3 h/s). It never
		-- moves back: when the target falls behind (a rescue cancels a raid dusk, a Studio jump),
		-- the sun waits for it.
		MAX_CLOCK_RATE_HOURS_PER_SECOND = 6,
		-- Only a target this close behind is waited for (a cancelled raid dusk is about 2 h); one
		-- further behind is really ahead after a long hitch, and the sun chases it forward.
		MAX_CLOCK_HOLD_HOURS = 3,
		-- Stepped from a task loop, not a RunService callback: a moving sun redraws shadows.
		STEP_SECONDS = 0.25,
		LAPSE_STEP_SECONDS = 0.1,
		PERFORMANCE_STEP_SECONDS = 1,
		-- Lighting values below this change are not written.
		CLOCK_EPSILON_HOURS = 0.005,
		DARKNESS_EPSILON = 0.005,
		-- Moonlit blue, readable without the flashlight (picked by the human, 2026-11-19).
		NIGHT = {
			ambient = Color3.fromRGB(40, 46, 74),
			outdoorAmbient = Color3.fromRGB(60, 70, 108),
			brightness = 0.6,
		},
	},
	-- Clear days, foggy nights (docs/specs/day-night-fog-chunks.md, decisions B1(a) and B2(a)):
	-- DayNightController carries a 0-1 fog weight from the clear NORMAL profile (CLEAR_DAY)
	-- toward this night profile. The weight is 1 on raid nights (RaidDusk, RaidNight), a shallow
	-- SHORT_NIGHT_WEIGHT through the short day-change time-lapse, and 0 otherwise. First guesses
	-- for the human's look review.
	NIGHT_FOG = {
		ENABLED = true,
		-- A full 0-1 change takes this long (the spec's 10-20 s tween); the ShortNight dip is
		-- shorter than this, so it only reaches part of SHORT_NIGHT_WEIGHT.
		TRANSITION_SECONDS = 15,
		SHORT_NIGHT_WEIGHT = 0.3,
		-- Weight changes below this are not written (the end points always are).
		WEIGHT_EPSILON = 0.005,
		atmosphere = {
			color = Color3.fromRGB(70, 78, 112),
			decay = Color3.fromRGB(46, 52, 86),
			-- The night's short view comes from this density alone: Roblox ignores the classic
			-- FogEnd/FogStart while Lighting has an Atmosphere. Thick enough to shorten the view to
			-- roughly the starter area (verify in Studio).
			density = 0.62,
			haze = 1.6,
			offset = 0.05,
		},
	},
	-- A soft local light at the generator so the starter shield stays a little lit at night.
	-- DayNightController creates it on the client and scales it by the fog weight.
	HOME_LIGHT = {
		ENABLED = true,
		MARKER_NAME = "GeneratorMarker",
		ATTACHMENT_NAME = "NightHomeLight",
		HEIGHT_OFFSET_STUDS = 10,
		BRIGHTNESS = 1.2,
		RANGE_STUDS = 44,
		COLOR = Color3.fromRGB(176, 200, 255),
		SHADOWS = false,
	},
	-- ShieldGenerator scales each generator template light once when its runtime clone is set
	-- up (the generator glare in the spec); the Studio templates are not edited.
	GENERATOR_LIGHT_SCALE = {
		BRIGHTNESS = 0.6,
		RANGE = 0.8,
	},
	PROFILES = {
		-- The "misty moonlight" look (picked by the human from Studio screenshots,
		-- 2026-11-05): a lit silver-lavender haze that hides the distance, a glowing sun
		-- and a black starry sky. The atmosphere needs sunlight to glow, so Brightness
		-- is no longer 0. Bloom only shows with Performance Mode off (GraphicsQuality).
		-- Clear days (decision B1(a), docs/specs/day-night-fog-chunks.md, 2026-11-25): the
		-- daytime Atmosphere is thinned from 0.5 density / 2 haze to the values below, so the
		-- distance and the stars read; the night haze now comes from NIGHT_FOG above.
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
				-- Was 0.5 (misty moonlight, 2026-11-05).
				density = 0.25,
				glare = 0.5,
				-- Above about 2 the haze climbs the sky and hides the stars. Was 2.
				haze = 0.5,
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
			-- Intensity was 0.5 and threshold 1.2; lowered and raised a little against the
			-- generator glare (docs/specs/day-night-fog-chunks.md).
			bloom = {
				enabled = true,
				intensity = 0.4,
				size = 32,
				threshold = 1.4,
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

-- The spec's name for the clear daytime profile.
(WorldLightingConfig :: any).CLEAR_DAY = WorldLightingConfig.PROFILES.NORMAL

return deepFreeze(WorldLightingConfig)
