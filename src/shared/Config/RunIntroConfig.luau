--!strict

-- Run intro cutscene (docs/specs/run-intro-cutscene.md). Times are seconds from StartAt.
-- Poses are in the landing frame: the origin is the hull centre on the ground, -Z is the
-- ship's nose (away from camp), +Z is toward camp, and +X is right when facing the nose.

type SoundCue = { CLIP: string, AT: number, SEEKS: boolean?, FADE_OUT_AT: number?, FADE_SECONDS: number? }

return table.freeze({
	ENABLED = true,
	-- Timing pass: Parts stand in for the shuttle and crew, and only Studio plays the intro.
	USE_STAND_IN = true,
	TEMPLATE_PATH = { "Assets", "Cinematics", "RunIntro" },

	ATTRIBUTES = {
		STATE = "RunIntroState",
		REVISION = "RunIntroRevision",
		START_AT = "RunIntroStartAt",
		FADE_OUT_AT = "RunIntroFadeOutAt",
		RESTORE_AT = "RunIntroRestoreAt",
		GAMEPLAY_AT = "RunIntroGameplayAt",
		LANDING_CFRAME = "RunIntroLandingCFrame",
		WRECK_YAW = "RunIntroWreckYaw",
		CREW_COUNT = "RunIntroCrewCount",
		CAMP_DISTANCE = "RunIntroCampDistance",
		SKIP_COUNT = "RunIntroSkipCount",
		SKIP_NEEDED = "RunIntroSkipNeeded",
	},
	STATES = {
		OFF = "Off",
		IDLE = "Idle",
		PENDING = "Pending",
		PLAYING = "Playing",
		FINISHED = "Finished",
	},
	LOCAL_ACTIVE_ATTRIBUTE_NAME = "RunIntroActive",
	STUDIO_FORCE_ATTRIBUTE = "StudioPlayRunIntro",
	BACKDROP_SCREEN_GUI_NAME = "RunIntroBackdrop",
	SCENE_FOLDER_NAME = "RunIntroScene",

	POLL_SECONDS = 0.05,
	READY_TIMEOUT_SECONDS = 6,
	PRELOAD_TIMEOUT_SECONDS = 4,
	START_LEAD_SECONDS = 0.35,
	REQUEST_MIN_INTERVAL_SECONDS = 0.25,
	SKIP_ENABLED_AFTER_SECONDS = 1.5,
	-- Catches hair and suit parts that arrive while the real characters are hidden.
	CHARACTER_HIDE_REFRESH_SECONDS = 1,
	OPENING_FADE_SECONDS = 0.5,
	FADE_OUT_STARTS_AT = 31.4,
	FADE_OUT_SECONDS = 1,
	SKIP_FADE_SECONDS = 0.4,
	RETURN_HOLD_SECONDS = 0.5,
	RETURN_FADE_SECONDS = 0.5,
	MAX_CREW = 6,
	REFERENCE_ASPECT = 16 / 9,
	MAX_FIELD_OF_VIEW = 85,

	SHOTS = {
		{
			id = "FinalApproach",
			startsAt = 0.8,
			endsAt = 5.3,
			fieldOfView = 58,
			fromPosition = Vector3.new(24, 3, 56),
			fromTarget = Vector3.new(58, 120, -90),
			toPosition = Vector3.new(20, 3, 54),
			toTarget = Vector3.new(2, 12, 0),
		},
		{
			id = "Touchdown",
			startsAt = 5.3,
			endsAt = 8.3,
			fieldOfView = 50,
			fromPosition = Vector3.new(38, 2.5, 6),
			fromTarget = Vector3.new(0, 5, -3),
			toPosition = Vector3.new(36, 2.5, 6),
			toTarget = Vector3.new(0, 4, -3),
		},
		{
			id = "Ramp",
			startsAt = 8.3,
			endsAt = 12.8,
			fieldOfView = 52,
			fromPosition = Vector3.new(20, 5, 56),
			fromTarget = Vector3.new(0, 6, 30),
			toPosition = Vector3.new(15, 4.5, 53),
			toTarget = Vector3.new(0, 5, 36),
		},
		{
			id = "Liftoff",
			startsAt = 12.8,
			endsAt = 17.3,
			fieldOfView = 60,
			fromPosition = Vector3.new(3, 6, 58),
			fromTarget = Vector3.new(0, 12, 0),
			toPosition = Vector3.new(3, 5, 58),
			toTarget = Vector3.new(0, 150, -110),
		},
		{
			id = "TheHit",
			startsAt = 17.3,
			endsAt = 21.8,
			fieldOfView = 62,
			fromPosition = Vector3.new(6, 2.2, 56),
			fromTarget = Vector3.new(-60, 190, -260),
			toPosition = Vector3.new(6, 2.2, 56),
			toTarget = Vector3.new(-60, 190, -260),
		},
		{
			id = "TheWalk",
			startsAt = 21.8,
			endsAt = 32.4,
			fieldOfView = 60,
			-- Follows close behind the crew, then pulls back and up as the title comes in.
			moveStartsAt = 25.2,
			followsWalk = true,
			-- Faces camp, so the real characters are hidden for this shot.
			showsCamp = true,
			fromPosition = Vector3.new(2.5, 6.5, 37),
			fromTarget = Vector3.new(0, 4, 62),
			toPosition = Vector3.new(0, 46, 2),
			toTarget = Vector3.new(0, 10, 85),
		},
	},

	SHUTTLE = {
		TEMPLATE_NAME = "Shuttle_Selene12",
		ROOT_NAME = "Root",
		PART_ATTRIBUTE = "ShuttlePart",
		-- `hold` keeps the ship still through a key, so it settles instead of overshooting.
		KEYS = {
			{ at = 0, position = Vector3.new(190, 340, -300), yaw = 40, pitch = 8, roll = 0 },
			{ at = 2.6, position = Vector3.new(96, 170, -150), yaw = 26, pitch = 5, roll = -4 },
			{ at = 4.6, position = Vector3.new(26, 56, -40), yaw = 10, pitch = 2, roll = -2 },
			{ at = 6.4, position = Vector3.zero, yaw = 0, pitch = 0, roll = 0, hold = true },
			{ at = 13.6, position = Vector3.zero, yaw = 0, pitch = 0, roll = 0, hold = true },
			{ at = 15.2, position = Vector3.new(0, 26, -4), yaw = 0, pitch = 4, roll = 0 },
			{ at = 17.3, position = Vector3.new(0, 150, -120), yaw = 0, pitch = 24, roll = 0 },
			{ at = 19.2, position = Vector3.new(10, 290, -260), yaw = 0, pitch = 34, roll = 0 },
		},
		FALL = {
			STARTS_AT = 19.2,
			ENDS_AT = 24.9,
			DISTANCE_STUDS = 900,
			END_HEIGHT_STUDS = 30,
			DROP_EXPONENT = 1.6,
			MAX_TURN_DEGREES = 25,
			END_PITCH_DEGREES = -30,
			ROLL_DEGREES_PER_SECOND = 70,
		},
		RAMP = {
			PART = "Ramp",
			HINGE = Vector3.new(0, 2.4, 31),
			LENGTH_STUDS = 10.3,
			CLOSED_DEGREES = -90,
			OPEN_DEGREES = 13.5,
			OPENS_AT = 8.5,
			OPEN_SECONDS = 1.3,
			CLOSES_AT = 12.9,
			CLOSE_SECONDS = 0.6,
		},
		-- Breaks away at the hit and leaves its pylon on the hull.
		POD = {
			PART = "EnginePodL",
			CENTER = Vector3.new(-10.4, 8, 18),
			BREAKS_AT = 19.2,
			DROP_STUDS_PER_SECOND = Vector3.new(-14, -26, 10),
			TUMBLE_DEGREES_PER_SECOND = 140,
		},
		BEACON = {
			PART = "Beacon",
			ATTACHMENT = "BeaconLight",
			PERIOD_SECONDS = 1.2,
			ON_SECONDS = 0.3,
			OFF_COLOR = Color3.fromRGB(70, 18, 22),
			RANGE_STUDS = 18,
			BRIGHTNESS = 2.5,
			COLOR = Color3.fromRGB(255, 52, 60),
		},
		-- The Moon's global light is zero, so the ship needs its own to be seen moving.
		WASH_LIGHT = {
			OFFSET = Vector3.new(24, 18, 24),
			RANGE_STUDS = 60,
			BRIGHTNESS = 1.2,
			COLOR = Color3.fromRGB(255, 240, 222),
		},
		-- Lights the belly and the ground under the ship while it's in the air.
		THRUSTER_LIGHT = {
			OFFSET = Vector3.new(0, -4, 14),
			LANDS_AT = 6.4,
			LIFTS_AT = 13.6,
			RANGE_STUDS = 50,
			BRIGHTNESS = 2.5,
			COLOR = Color3.fromRGB(255, 176, 116),
		},
		-- Lift jets fire with the thruster light; the main engines join them for the climb.
		JETS = {
			TEMPLATE = "ShuttleThruster",
			LIFT_SOURCE = "Lift",
			MAIN_SOURCE = "Main",
			LIFT_PREFIX = "ThrusterLift",
			MAIN_PREFIX = "ThrusterMain",
		},
		-- On while the ramp is open.
		CABIN_LIGHTS = {
			{ ATTACHMENT = "HoldLight", RANGE_STUDS = 26, BRIGHTNESS = 2.5, COLOR = Color3.fromRGB(166, 235, 255) },
			{ ATTACHMENT = "RampLight", RANGE_STUDS = 18, BRIGHTNESS = 1.5, COLOR = Color3.fromRGB(166, 235, 255) },
		},
	},

	-- Regolith blown out from under the ship as it comes down and as it lifts off.
	GROUND_DUST = {
		EFFECT = "ShuttleGroundDust",
		AT = { 5.6, 13.6 },
		LATEST_START_SECONDS = 0.4,
	},

	-- Sky effects play on a stage scaled down around this shot's camera, which holds still.
	-- They keep their line of sight and apparent size, but the Atmosphere can't wash them out.
	SKY_STAGE = {
		SHOT_ID = "TheHit",
		SCALE = 0.3,
		HIT_EFFECT = "SkyStreakHit",
		HIT_AT = 19.2,
		FIRE_TRAIL_EFFECT = "ShuttleFireTrail",
		FIRE_TRAIL_AT = 19.25,
		FIRE_TRAIL_LATEST_AT = 21.4,
		-- At the left pod's torn pylon, in the shuttle's frame.
		FIRE_TRAIL_OFFSET = Vector3.new(-6, 8, 18),
		LATEST_START_SECONDS = 0.3,
	},

	MUSIC = {
		FOLDER_NAME = "RunIntroMusic",
		SOUND_NAME = "EndingMusic",
		-- sfx/intro_ending_music take 2 (assets/audio/sfx/manifest.json), uploaded 2026-10-31.
		ASSET_ID = "rbxassetid://139804600403543",
		-- Above 1 because take 2 peaks at only 0.18 of full scale.
		VOLUME = 2,
		-- Take 2 peaks 5.6 s in, so this lands the peak on the title at 29.4.
		STARTS_AT = 23.8,
		SKIP_FADE_SECONDS = 0.4,
	},

	-- One-shot sound effects, timed to the picture. Takes and envelopes are in
	-- assets/audio/sfx/manifest.json; the human picked each take by ear (chat, 2026-11-05).
	-- Uploaded 2026-11-05 (tools/model-install/uploaded-assets.json).
	-- Volumes are first guesses from the decoded levels, for the human to judge by ear.
	SOUNDS = {
		FOLDER_NAME = "RunIntroSounds",
		-- A late or stalled client skips a one-shot it missed by more than this.
		LATEST_START_SECONDS = 0.3,
		SKIP_FADE_SECONDS = 0.4,
		-- Plays as each caption appears (HUDConfig.RUN_INTRO.CAPTIONS).
		CAPTION_CLIP = "RadioSquelch",
		CLIPS = {
			RadioSquelch = { ASSET_ID = "rbxassetid://84576274590819", VOLUME = 0.4, LENGTH_SECONDS = 0.8 },
			ShuttleDescent = { ASSET_ID = "rbxassetid://92534165243697", VOLUME = 0.8, LENGTH_SECONDS = 7 },
			-- Peaks at only 0.35 of full scale.
			Touchdown = { ASSET_ID = "rbxassetid://93486909615731", VOLUME = 1.6, LENGTH_SECONDS = 2.5 },
			RampHydraulics = { ASSET_ID = "rbxassetid://136181220480298", VOLUME = 0.7, LENGTH_SECONDS = 2 },
			ShuttleLiftoff = { ASSET_ID = "rbxassetid://117096235506807", VOLUME = 0.8, LENGTH_SECONDS = 6 },
			SkyExplosion = { ASSET_ID = "rbxassetid://108585866752948", VOLUME = 1, LENGTH_SECONDS = 4 },
			-- Loud all the way through, so it sits lower.
			RadioCut = { ASSET_ID = "rbxassetid://133640907666416", VOLUME = 0.5, LENGTH_SECONDS = 2 },
			-- Peaks at only 0.21 of full scale.
			CampPowerDown = { ASSET_ID = "rbxassetid://78989453096654", VOLUME = 1.5, LENGTH_SECONDS = 3 },
		},
		-- AT is when the take starts. SEEKS lets a late client join a long sound part-way.
		CUES = {
			-- Its tail dies away 5.6 s in, as the lift jets cut at touchdown (6.4).
			{ CLIP = "ShuttleDescent", AT = 0.8, SEEKS = true },
			-- The thud is 0.2 s into the take.
			{ CLIP = "Touchdown", AT = 6.2 },
			-- The latch clunk is 0.15 s in, as the ramp starts down at 8.5.
			{ CLIP = "RampHydraulics", AT = 8.35 },
			-- Ignition at the first frame, with the lift jets. Faded out before the hit.
			{ CLIP = "ShuttleLiftoff", AT = 13.6, SEEKS = true, FADE_OUT_AT = 18.8, FADE_SECONDS = 0.4 },
			{ CLIP = "SkyExplosion", AT = 19.2 },
			-- Cuts caption 3 off at the hit.
			{ CLIP = "RadioCut", AT = 19.2 },
			-- The camp lights start to flicker at 23.0 and go out at 24.4.
			{ CLIP = "CampPowerDown", AT = 23 },
		} :: { SoundCue },
	},

	CREW = {
		FIRST_STEP_AT = 9.9,
		STAGGER_SECONDS = 0.3,
		WALK_STUDS_PER_SECOND = 12,
		TURN_AT = 12.9,
		TURN_SECONDS = 0.7,
		-- The last shot cuts to everyone already walking toward camp.
		WALK_OUT_AT = 21.8,
		WALK_OUT_STUDS_PER_SECOND = 2.4,
		WALK_OUT_ENDS_AT = 32.4,
		-- Along the hold, down the ramp to its foot, then on to each stand point.
		PATH = {
			Vector3.new(0, 2.4, 26),
			Vector3.new(0, 2.4, 31),
			Vector3.new(0, 0, 41),
		},
		STAND_POINTS = {
			Vector3.new(0, 0, 49),
			Vector3.new(-5, 0, 47.5),
			Vector3.new(5, 0, 47.5),
			Vector3.new(-9.5, 0, 50),
			Vector3.new(9.5, 0, 50),
			Vector3.new(0, 0, 52.5),
		},
	},

	LANDING = {
		DISTANCE_STUDS = { 80, 88, 96 },
		BEARING_COUNT = 12,
		WRECK_PREFERENCE_DEGREES = 60,
		WRECK_POI_ID = "CrashedCargoLander",
		POI_ID_ATTRIBUTE = "POIId",
		POI_FOLDER_PATH = { "GameMap", "Generated", "POIs" },
		-- Hull centre and the four feet.
		FOOTPRINT_OFFSETS = {
			Vector3.zero,
			Vector3.new(-9, 0, -20),
			Vector3.new(9, 0, -20),
			Vector3.new(-9, 0, 20),
			Vector3.new(9, 0, 20),
		},
		CAMERA_CLEARANCE_STUDS = 0.5,
		CAMERA_CHECK_STUDS = 60,
		-- Lower is better. Flatness comes first; a blocked camera costs more than a far wreck.
		SCORE = {
			HEIGHT_SPREAD = 1,
			BLOCKED_CAMERA = 0.75,
			WRECK_OVERSHOOT = 0.5,
		},
	},

	-- Removed with USE_STAND_IN once the crew is in.
	STAND_IN = {
		BODY_SIZE = Vector3.new(2.6, 4.4, 1.6),
		BODY_CENTER_Y = 2.2,
		HELMET_DIAMETER = 2.2,
		HELMET_CENTER_Y = 5.3,
		SUIT_COLOR = Color3.fromRGB(226, 224, 218),
		HELMET_COLOR = Color3.fromRGB(214, 186, 112),
		GROUND_RAY_HEIGHT_STUDS = 40,
		GROUND_RAY_DEPTH_STUDS = 80,

		-- Moves with the crew, so they can be seen in the last shot.
		LIGHT = {
			OFFSET = Vector3.new(0, 9, 44),
			RANGE_STUDS = 30,
			BRIGHTNESS = 1.4,
			COLOR = Color3.fromRGB(206, 216, 240),
		},
		-- Offsets are from the camp centre, in the landing frame.
		CAMP_LIGHTS = {
			OFFSETS = { Vector3.new(-16, 8, 6), Vector3.new(16, 8, 6), Vector3.new(0, 11, 20) },
			SIZE_STUDS = 1.4,
			COLOR = Color3.fromRGB(235, 240, 255),
			RANGE_STUDS = 30,
			BRIGHTNESS = 2,
			FLICKER_STARTS_AT = 23,
			OUT_AT = 24.4,
			FLICKER_INTERVAL_SECONDS = 0.14,
		},
	},
})
