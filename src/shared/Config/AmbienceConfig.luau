--!strict
-- Ambience, suit, movement and mood-lighting presentation (client only; nothing here
-- changes gameplay). Cue names are SoundCueConfig.CUES keys; effect names are
-- templates in Shared.EffectTemplates, written by tools/vfx/effects_ambience.py.

local GameConfig = require(script.Parent.GameConfig)

-- A ColorCorrection offset at full weight. Weights and the mode intensity scale it;
-- TINT blends from white. BLUR is a BlurEffect size, used in cinematic mode only.
export type Grade = {
	BRIGHTNESS: number,
	CONTRAST: number,
	SATURATION: number,
	TINT: Color3,
	BLUR: number,
}

-- A short grade pulse: ease in, hold, then ease back to neutral.
export type Pulse = {
	GRADE: Grade,
	IN_SECONDS: number,
	HOLD_SECONDS: number,
	OUT_SECONDS: number,
}

local function grade(brightness: number, contrast: number, saturation: number, tint: Color3, blur: number): Grade
	return table.freeze({
		BRIGHTNESS = brightness,
		CONTRAST = contrast,
		SATURATION = saturation,
		TINT = tint,
		BLUR = blur,
	})
end

local function pulse(value: Grade, inSeconds: number, holdSeconds: number, outSeconds: number): Pulse
	return table.freeze({
		GRADE = value,
		IN_SECONDS = inSeconds,
		HOLD_SECONDS = holdSeconds,
		OUT_SECONDS = outSeconds,
	})
end

local RAID_STATES = GameConfig.RAIDS.STATES

return table.freeze({
	GAME_MAP_NAME = GameConfig.RAIDS.GAME_MAP_NAME,
	GENERATOR_MARKER_NAME = "GeneratorMarker",
	INSTANCE_WAIT_SECONDS = 10,
	-- Raid states that count as a raid in progress for the grade and the rumble.
	RAID_STATES = table.freeze({
		RAID_STATES.WARNING,
		RAID_STATES.DROPPING,
		RAID_STATES.ACTIVE,
		RAID_STATES.INTERMISSION,
	}),

	OXYGEN = table.freeze({
		REFILL_CUE = "oxygen_refill",
		-- Below this share of the tank the critical notification repeats and the grade deepens.
		CRITICAL_RATIO = 0.1,
		CRITICAL_HYSTERESIS_RATIO = 0.03,
		CRITICAL_REPEAT_SECONDS = 10,
		-- Draining through this share of the tank shows "Oxygen Low" once (release list item 7,
		-- 2026-11-05); it shows again only after the tank refills past it plus the hysteresis.
		-- 35% (TromsDev's feedback, docs/specs/generator-health-and-oxygen-bubble.md); was 30%.
		LOW_NOTICE_RATIO = 0.35,
		LOW_NOTICE_HYSTERESIS_RATIO = 0.05,
		-- A refill cue needs a fall first. A rise above this share of the tank in one
		-- update is a respawn or reset, not the dome refilling the tank.
		REFILL_MAX_STEP_RATIO = 0.25,
		REFILL_MAX_START_RATIO = 0.9,
		REFILL_MIN_INTERVAL_SECONDS = 4,
		-- Refills start as the player enters the dome; waiting this long lets the visor's
		-- open sound (GameConfig VISOR.OPEN_CONFIRM_SECONDS) finish first.
		REFILL_DELAY_SECONDS = 0.9,
	}),

	GENERATOR = table.freeze({
		-- FuelPercent (0-100) below which an active generator shows the low-fuel
		-- notification; restarts land at 20.
		LOW_FUEL_PERCENT = 20,
		LOW_FUEL_HYSTERESIS_PERCENT = 3,
		LOW_FUEL_REPEAT_SECONDS = 20,
		HUM_FADE_IN_SECONDS = 1.5,
		HUM_FADE_OUT_SECONDS = 2,
		HUM_FADE_STYLE = Enum.EasingStyle.Sine,
		HUM_FADE_DIRECTION = Enum.EasingDirection.InOut,
		-- Hum playback speed at empty fuel, as a share of the authored speed.
		HUM_EMPTY_FUEL_SPEED_SCALE = 0.88,
		HUM_SPEED_STEP = 0.01,
		HUM_SPEED_TWEEN_SECONDS = 1.5,
	}),

	DOME = table.freeze({
		-- IsInsideShield edges this soon after a spawn, or after the shield switches on or
		-- off, are not the player walking through the membrane.
		RESPAWN_GRACE_SECONDS = 2,
		SHIELD_TOGGLE_GRACE_SECONDS = 1.5,
	}),

	-- Glowing motes and ground mist for the misty moonlight look (WorldLightingConfig),
	-- shown only in normal play. Rates are particles a second; motes live 8-12 s and mist
	-- sheets 14-20 s, so a phone holds about 100 tiny motes and 17 mist sheets.
	MOTES = table.freeze({
		TEMPLATE_NAME = "AmbientMotes",
		RUNTIME_NAME = "AmbientMotes",
		PERFORMANCE_RATE = 10,
		CINEMATIC_RATE = 40,
		INSIDE_DOME_RATE_SCALE = 0.35,
		GROUND_SCATTER = false,
		FOLLOW_INTERVAL_SECONDS = 0.25,
		-- The emitter box sits this far ahead of the camera so most motes are in view.
		FORWARD_OFFSET_STUDS = 14,
	}),

	MIST = table.freeze({
		TEMPLATE_NAME = "AmbientMist",
		RUNTIME_NAME = "AmbientMist",
		PERFORMANCE_RATE = 1,
		CINEMATIC_RATE = 4,
		INSIDE_DOME_RATE_SCALE = 0.5,
		-- Each sheet is emitted on its own patch of ground, found with one downward Terrain
		-- ray at a random point ahead of the camera (within the spread either side of the
		-- view, between the two distances).
		GROUND_SCATTER = true,
		MIN_DISTANCE_STUDS = 10,
		MAX_DISTANCE_STUDS = 90,
		SPREAD_DEGREES = 70,
		GROUND_OFFSET_STUDS = 1.5,
		-- Rays start this far above the camera, so ground higher than that (a ridge in
		-- front) gets no sheet instead of a sheet on its top.
		RAY_START_ABOVE_CAMERA_STUDS = 8,
		GROUND_RAY_STUDS = 120,
		MAX_EMITS_PER_STEP = 3,
	}),

	SUIT_AMBIENCE = table.freeze({
		LOOP_NAME = "suit_ambience",
		SOUND_NAME = "SuitAmbience",
		FADE_IN_SECONDS = 0.5,
		FADE_OUT_SECONDS = 0.3,
		FADE_STYLE = Enum.EasingStyle.Sine,
		FADE_DIRECTION = Enum.EasingDirection.InOut,
	}),

	RUMBLE = table.freeze({
		CUE = "distant_rumble",
		MIN_INTERVAL_SECONDS = 45,
		MAX_INTERVAL_SECONDS = 120,
		SKIP_DURING_RAID = true,
		TREMOR_ENABLED = true,
		TREMOR_DELAY_SECONDS = 0.35,
		TREMOR_STRENGTH = 0.18,
	}),

	MOVEMENT = table.freeze({
		CHARACTER_WAIT_SECONDS = 10,
		-- Jumps and landings this soon after a spawn are the spawn drop, not a move.
		SPAWN_GRACE_SECONDS = 1.5,
		GROUND_RAY_STUDS = 9,
		-- Inside the dome the ground is hard camp floor, so cues play a little higher.
		DOME_PITCH_SCALE = 1.08,
		JUMP = table.freeze({
			CUE = "jump_pushoff",
			EFFECT = "JumpDust",
			-- "" plays no effect.
			DOME_EFFECT = "",
			MIN_INTERVAL_SECONDS = 0.2,
		}),
		LANDING = table.freeze({
			CUE = "land_thud",
			EFFECT = "LandingDust",
			HARD_EFFECT = "LandingDustHard",
			DOME_EFFECT = "JumpDust",
			DOME_HARD_EFFECT = "LandingDust",
			MIN_SPEED = 10,
			-- Fall speeds (studs/s) that map to the softest and heaviest thud.
			SOFT_SPEED = 14,
			HEAVY_SPEED = 60,
			HARD_SPEED = 48,
			-- Full dome gravity lands an ordinary jump near 53 studs/s against about 38
			-- outside, so dome speeds are scaled onto the lunar curve.
			DOME_SPEED_SCALE = 0.72,
			SOFT_VOLUME = 0.55,
			HEAVY_VOLUME = 1.3,
			SOFT_PITCH = 1.1,
			HEAVY_PITCH = 0.86,
			MIN_INTERVAL_SECONDS = 0.2,
		}),
		-- Other players get landing dust only, estimated from airtime without polling.
		OTHERS = table.freeze({
			MAX_DISTANCE_STUDS = 90,
			PLAYER_MIN_INTERVAL_SECONDS = 0.5,
			WINDOW_SECONDS = 1,
			MAX_PER_WINDOW = 3,
			MIN_AIR_SECONDS = 0.15,
		}),
	}),

	MOOD = table.freeze({
		GRADE_NAME = "MoodGrade",
		PULSE_NAME = "MoodGradePulse",
		BLUR_NAME = "MoodBlur",
		OWNED_ATTRIBUTE_NAME = "MoodLightingOwned",
		EVALUATE_MIN_INTERVAL_SECONDS = 0.25,
		PERFORMANCE_INTENSITY = 0.5,
		CINEMATIC_INTENSITY = 1,
		BLEND_SECONDS = 1.2,
		BLEND_STYLE = Enum.EasingStyle.Sine,
		BLEND_DIRECTION = Enum.EasingDirection.InOut,
		PULSE_IN_STYLE = Enum.EasingStyle.Quad,
		PULSE_IN_DIRECTION = Enum.EasingDirection.Out,
		PULSE_OUT_STYLE = Enum.EasingStyle.Sine,
		PULSE_OUT_DIRECTION = Enum.EasingDirection.InOut,
		-- Weights step in tenths so oxygen and dusk changes do not restart tweens constantly.
		WEIGHT_STEPS = 10,
		-- The last seconds of a day darken toward dusk, never more than this share of the day.
		DUSK_SECONDS = 15,
		DUSK_MAX_DAY_FRACTION = 0.2,

		LOW_OXYGEN = grade(-0.03, 0.03, -0.22, Color3.fromRGB(238, 242, 250), 0),
		CRITICAL_OXYGEN = grade(-0.05, 0.05, -0.2, Color3.fromRGB(242, 232, 236), 5),
		LOW_FUEL_DOME = grade(-0.02, 0, -0.06, Color3.fromRGB(220, 234, 255), 0),
		RAID = grade(-0.02, 0.05, -0.04, Color3.fromRGB(255, 226, 232), 0),
		DUSK = grade(-0.05, 0.02, -0.08, Color3.fromRGB(214, 222, 255), 0),
		-- Weighted by DayNightController's darkness (docs/specs/day-night.md); the dusk grade fades
		-- out as this fades in.
		NIGHT = grade(-0.02, 0.04, -0.12, Color3.fromRGB(205, 216, 255), 0),
		DEAD = grade(-0.04, -0.02, -0.65, Color3.fromRGB(230, 230, 236), 0),
		RUN_WON = grade(0.04, 0.03, 0.1, Color3.fromRGB(255, 243, 222), 0),
		RUN_LOST = grade(-0.05, -0.03, -0.75, Color3.fromRGB(232, 232, 232), 0),

		RAID_BREATH = grade(-0.03, 0.02, 0.04, Color3.fromRGB(255, 205, 214), 0),
		RAID_BREATH_HALF_SECONDS = 2.4,
		LOW_FUEL_FLICKER = pulse(grade(-0.12, 0, -0.05, Color3.fromRGB(220, 232, 255), 0), 0.05, 0.04, 0.18),
		LOW_FUEL_FLICKER_MIN_GAP_SECONDS = 2.5,
		LOW_FUEL_FLICKER_MAX_GAP_SECONDS = 6,
		DAY_START = pulse(grade(0.05, 0.02, 0.08, Color3.fromRGB(255, 240, 220), 0), 0.8, 0.6, 2.4),
		FLASHES = table.freeze({
			DomeEnter = pulse(grade(0.06, 0, 0.06, Color3.fromRGB(255, 236, 214), 0), 0.08, 0.05, 0.45),
			DomeExit = pulse(grade(0.05, 0.03, -0.04, Color3.fromRGB(196, 236, 255), 0), 0.08, 0.05, 0.5),
		}),
	}),
})
