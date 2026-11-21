--!strict

-- Run intro cutscene, revision 2 (docs/specs/run-intro-cutscene.md). Times are seconds from
-- StartAt. Poses are in the landing frame unless a shot names another space: the origin is
-- the hull centre on the ground, -Z is the ship's nose (away from camp), +Z is toward camp,
-- and +X is right when facing the nose.

type SoundCue = { CLIP: string, AT: number, SEEKS: boolean?, FADE_OUT_AT: number?, FADE_SECONDS: number? }
type Shot = {
	id: string,
	space: string?,
	tracksShuttle: boolean?,
	trackBlendSeconds: number?,
	blendInSeconds: number?,
	startsAt: number,
	endsAt: number,
	fieldOfView: number,
	moveStartsAt: number?,
	followsWalk: boolean?,
	showsCamp: boolean?,
	fromPosition: Vector3,
	fromTarget: Vector3,
	toPosition: Vector3,
	toTarget: Vector3,
}
type ShakeWindow = {
	STARTS_AT: number,
	ENDS_AT: number,
	AMPLITUDE_STUDS: number,
	AMPLITUDE_DEGREES: number,
	FREQUENCY: number,
	DECAYS: boolean,
}

return table.freeze({
	ENABLED = true,
	-- True keeps the intro Studio-only. Off since 2026-11-05: the human published and wants the
	-- cutscene live. The falling ship is the authored wreck since 2026-11-21 (SKY_STAGE.WRECK).
	USE_STAND_IN = false,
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
	-- Lead from the server publishing the plan to the scene's first frame. It covers the
	-- loading screen's exit (fill to 100%, details out, linger, fade: about 1.45 s) plus
	-- replication, so the scene starts as the loader leaves (RunIntroTimelineTests checks it).
	START_LEAD_SECONDS = 1.6,
	REQUEST_MIN_INTERVAL_SECONDS = 0.25,
	SKIP_ENABLED_AFTER_SECONDS = 1.5,
	-- Catches hair and suit parts that arrive while the real characters are hidden.
	CHARACTER_HIDE_REFRESH_SECONDS = 1,
	OPENING_FADE_SECONDS = 0.5,
	FADE_OUT_STARTS_AT = 61.9,
	FADE_OUT_SECONDS = 1,
	SKIP_FADE_SECONDS = 0.4,
	RETURN_HOLD_SECONDS = 0.5,
	RETURN_FADE_SECONDS = 0.5,
	MAX_CREW = 6,
	REFERENCE_ASPECT = 16 / 9,
	MAX_FIELD_OF_VIEW = 85,

	-- `space` is the frame a shot's poses are in: Landing (default), Ship (follows the shuttle)
	-- or Cabin. `tracksShuttle` aims at the falling ship instead of the targets, which stand in
	-- for its path in checks.
	SHOTS = {
		{
			id = "Chase",
			space = "Ship",
			startsAt = 0.8,
			endsAt = 5.8,
			fieldOfView = 62,
			-- Behind and to the right, dropping back as the ship pulls ahead.
			fromPosition = Vector3.new(16, 6, 34),
			fromTarget = Vector3.new(0, 2, -6),
			toPosition = Vector3.new(22, 9, 78),
			toTarget = Vector3.new(0, 2, -12),
		},
		{
			id = "CabinCrew",
			space = "Cabin",
			startsAt = 5.8,
			endsAt = 12.3,
			fieldOfView = 70,
			-- From the cockpit doorway, looking back along the crew bay.
			fromPosition = Vector3.new(0, 7.2, -3.4),
			fromTarget = Vector3.new(0, 3, 12),
			toPosition = Vector3.new(0, 6.6, -1.2),
			toTarget = Vector3.new(0, 3.2, 12),
		},
		{
			id = "Cockpit",
			space = "Cabin",
			startsAt = 12.3,
			endsAt = 18.8,
			fieldOfView = 62,
			-- Over the pilot's right shoulder, toward the window.
			fromPosition = Vector3.new(0.6, 5.5, -4.8),
			fromTarget = Vector3.new(-2.2, 4.3, -16),
			toPosition = Vector3.new(0.3, 5.3, -5.6),
			toTarget = Vector3.new(-2.4, 4.2, -16),
		},
		{
			id = "FinalApproach",
			startsAt = 18.8,
			endsAt = 24.8,
			fieldOfView = 58,
			fromPosition = Vector3.new(24, 3, 56),
			fromTarget = Vector3.new(58, 120, -90),
			toPosition = Vector3.new(20, 3, 54),
			toTarget = Vector3.new(2, 12, 0),
		},
		{
			id = "Touchdown",
			startsAt = 24.8,
			endsAt = 28.3,
			fieldOfView = 50,
			fromPosition = Vector3.new(38, 2.5, 6),
			fromTarget = Vector3.new(0, 5, -3),
			toPosition = Vector3.new(36, 2.5, 6),
			toTarget = Vector3.new(0, 4, -3),
		},
		{
			id = "Ramp",
			startsAt = 28.3,
			endsAt = 35.3,
			fieldOfView = 52,
			fromPosition = Vector3.new(20, 5, 56),
			fromTarget = Vector3.new(0, 6, 30),
			toPosition = Vector3.new(15, 4.5, 53),
			toTarget = Vector3.new(0, 5, 36),
		},
		{
			id = "Liftoff",
			startsAt = 35.3,
			endsAt = 41.3,
			fieldOfView = 60,
			fromPosition = Vector3.new(3, 6, 58),
			fromTarget = Vector3.new(0, 12, 0),
			toPosition = Vector3.new(3, 5, 58),
			toTarget = Vector3.new(0, 150, -110),
		},
		{
			id = "TheHit",
			startsAt = 41.3,
			endsAt = 45.8,
			fieldOfView = 62,
			fromPosition = Vector3.new(6, 2.2, 56),
			fromTarget = Vector3.new(-60, 190, -260),
			toPosition = Vector3.new(6, 2.2, 56),
			toTarget = Vector3.new(-60, 190, -260),
		},
		{
			id = "TheFall",
			startsAt = 45.8,
			endsAt = 52.3,
			fieldOfView = 58,
			-- Same spot as the hit, so the sky stage keeps its line of sight; it only turns. It
			-- opens on the hit's framing and turns onto the ship, instead of jumping to it.
			tracksShuttle = true,
			trackBlendSeconds = 1.2,
			fromPosition = Vector3.new(6, 2.2, 56),
			fromTarget = Vector3.new(-60, 190, -260),
			toPosition = Vector3.new(6, 2.2, 56),
			toTarget = Vector3.new(10, 0, -1150),
		},
		{
			id = "TheWalk",
			startsAt = 52.3,
			endsAt = 62.9,
			fieldOfView = 60,
			-- Glides in from the fall camera instead of cutting (the human found the cut abrupt,
			-- chat 2026-11-05): both look toward the crash, and the crew stand in front of it.
			-- It settles close behind the centre astronaut (the local player), then pulls back
			-- and up as the title comes in. The crew walk away from camp, toward the crash, so
			-- the camp's red emergency light stays behind the camera.
			blendInSeconds = 2.4,
			moveStartsAt = 55.5,
			followsWalk = true,
			-- The pull-back rises over the camp, so the real characters are hidden anyway.
			showsCamp = true,
			fromPosition = Vector3.new(-1.6, 5.8, 54.4),
			fromTarget = Vector3.new(0.4, 4.6, 36),
			toPosition = Vector3.new(0, 46, 96),
			toTarget = Vector3.new(0, 10, 13),
		},
	} :: { Shot },

	-- Shakes are sampled from scene time, so every client shakes the same way.
	SHAKE = {
		WINDOWS = {
			{
				STARTS_AT = 0.8,
				ENDS_AT = 5.8,
				AMPLITUDE_STUDS = 0.12,
				AMPLITUDE_DEGREES = 0.25,
				FREQUENCY = 6,
				DECAYS = false,
			},
			{
				STARTS_AT = 43.2,
				ENDS_AT = 46.2,
				AMPLITUDE_STUDS = 0.5,
				AMPLITUDE_DEGREES = 1.6,
				FREQUENCY = 11,
				DECAYS = true,
			},
		} :: { ShakeWindow },
		RAMP_IN_SECONDS = 0.1,
	},
	BLUR = {
		NAME = "RunIntroBlur",
		STARTS_AT = 43.2,
		RISE_SECONDS = 0.25,
		HOLD_SECONDS = 0.6,
		FALL_SECONDS = 2.15,
		SIZE = 22,
		REDUCED_MOTION_SCALE = 0.5,
	},

	-- The crew bay and cockpit, built far above the map so the window looks out on space.
	-- Cabin frame: origin on the floor centre, -Z toward the cockpit.
	CABIN = {
		OFFSET = Vector3.new(0, 2500, 0),
		-- The installed set (docs/assets/cabin-selene-12.md), beside the shuttle template. The
		-- parts below the stand-in line only build the fallback when it's missing.
		TEMPLATE_NAME = "Cabin_Selene12",
		WINDOW_PART = "CAB_Window_Glass",
		-- Lights at the model's markers; the Moon's global light is zero, so these are all of it.
		MODEL_LIGHTS = {
			{ ATTACHMENT = "BayLight", RANGE = 22, BRIGHTNESS = 1.3, COLOR = Color3.fromRGB(214, 228, 255) },
			{ ATTACHMENT = "BayLightFore", RANGE = 16, BRIGHTNESS = 0.9, COLOR = Color3.fromRGB(214, 228, 255) },
			{ ATTACHMENT = "BayLightAft", RANGE = 16, BRIGHTNESS = 0.9, COLOR = Color3.fromRGB(214, 228, 255) },
			{ ATTACHMENT = "CockpitLight", RANGE = 16, BRIGHTNESS = 1.3, COLOR = Color3.fromRGB(255, 196, 140) },
			{ ATTACHMENT = "ConsoleLight", RANGE = 8, BRIGHTNESS = 1, COLOR = Color3.fromRGB(150, 230, 255) },
			{ ATTACHMENT = "HatchLight", RANGE = 10, BRIGHTNESS = 0.8, COLOR = Color3.fromRGB(214, 228, 255) },
		},
		-- The fallback stand-in's shape, from here to the seats (GLASS_TRANSPARENCY also sets the
		-- model's window).
		SIZE = Vector3.new(16, 10, 26),
		COCKPIT_Z = -4,
		DOOR_WIDTH_STUDS = 5,
		WINDOW_BOTTOM = 3,
		WINDOW_TOP = 8,
		BENCH_X = 6.6,
		BENCH_SIZE = Vector3.new(1.8, 1.4, 12),
		BENCH_Z = 5,
		CONSOLE_SIZE = Vector3.new(12, 2.6, 2),
		CONSOLE_Z = -11.8,
		WALL_THICKNESS = 0.5,
		LINTEL_HEIGHT = 2,
		WALL_COLOR = Color3.fromRGB(196, 186, 160),
		TRIM_COLOR = Color3.fromRGB(54, 56, 58),
		BENCH_COLOR = Color3.fromRGB(122, 136, 112),
		GLASS_COLOR = Color3.fromRGB(150, 190, 210),
		GLASS_TRANSPARENCY = 0.85,
		LIGHTS = {
			{ POSITION = Vector3.new(0, 9.4, 5), RANGE = 24, BRIGHTNESS = 1.4, COLOR = Color3.fromRGB(214, 228, 255) },
			{
				POSITION = Vector3.new(0, 8.8, -8.5),
				RANGE = 16,
				BRIGHTNESS = 1.4,
				COLOR = Color3.fromRGB(255, 196, 140),
			},
		},
		-- Seats face across the bay; 1 is the centre seat, where the local player sits.
		SEATS = {
			{ POSITION = Vector3.new(-6.1, 1.4, 5), FACING = 1 },
			{ POSITION = Vector3.new(6.1, 1.4, 5), FACING = -1 },
			{ POSITION = Vector3.new(-6.1, 1.4, 1.8), FACING = 1 },
			{ POSITION = Vector3.new(6.1, 1.4, 1.8), FACING = -1 },
			{ POSITION = Vector3.new(-6.1, 1.4, 8.2), FACING = 1 },
			{ POSITION = Vector3.new(6.1, 1.4, 8.2), FACING = -1 },
		},
		PILOT_SEAT = Vector3.new(-2.8, 1.6, -9.2),
		PILOT_SEAT_SIZE = Vector3.new(2.2, 1.6, 2.2),
		-- A dim Moon that fills the window in the cockpit shot.
		MOON = {
			POSITION = Vector3.new(500, -700, -2600),
			DIAMETER = 2000,
			COLOR = Color3.fromRGB(118, 116, 124),
		},
	},

	SHUTTLE = {
		TEMPLATE_NAME = "Shuttle_Selene12",
		ROOT_NAME = "Root",
		PART_ATTRIBUTE = "ShuttlePart",
		-- Flies nose first in a straight line, high above the basin, for the opening chase.
		CHASE = {
			STARTS_AT = 0.8,
			ENDS_AT = 5.8,
			FROM = Vector3.new(1400, 2900, -6000),
			TO = Vector3.new(800, 1900, -3800),
		},
		-- `hold` keeps the ship still through a key, so it settles instead of overshooting.
		KEYS = {
			{ at = 17.7, position = Vector3.new(190, 340, -300), yaw = 40, pitch = 8, roll = 0 },
			{ at = 21.2, position = Vector3.new(96, 170, -150), yaw = 26, pitch = 5, roll = -4 },
			{ at = 23.9, position = Vector3.new(26, 56, -40), yaw = 10, pitch = 2, roll = -2 },
			{ at = 26.1, position = Vector3.zero, yaw = 0, pitch = 0, roll = 0, hold = true },
			{ at = 36.4, position = Vector3.zero, yaw = 0, pitch = 0, roll = 0, hold = true },
			{ at = 38.5, position = Vector3.new(0, 26, -4), yaw = 0, pitch = 4, roll = 0 },
			{ at = 41.3, position = Vector3.new(0, 150, -120), yaw = 0, pitch = 24, roll = 0 },
			{ at = 43.2, position = Vector3.new(10, 290, -260), yaw = 0, pitch = 34, roll = 0 },
		},
		-- Ends on the ground: the impact is seen on the horizon.
		FALL = {
			STARTS_AT = 43.2,
			ENDS_AT = 51,
			DISTANCE_STUDS = 900,
			END_HEIGHT_STUDS = 0,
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
			OPENS_AT = 28.6,
			OPEN_SECONDS = 2,
			CLOSES_AT = 35.5,
			CLOSE_SECONDS = 0.8,
		},
		-- Breaks away at the hit and leaves its pylon on the hull.
		POD = {
			PART = "EnginePodL",
			CENTER = Vector3.new(-10.4, 8, 18),
			BREAKS_AT = 43.2,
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
			LANDS_AT = 26.1,
			LIFTS_AT = 36.4,
			RANGE_STUDS = 50,
			BRIGHTNESS = 2.5,
			COLOR = Color3.fromRGB(255, 176, 116),
		},
		-- Lift jets fire with the thruster light; the main engines burn through the chase and
		-- join the lift jets for the climb.
		JETS = {
			TEMPLATE = "ShuttleThruster",
			LIFT_SOURCE = "Lift",
			MAIN_SOURCE = "Main",
			LIFT_PREFIX = "ThrusterLift",
			MAIN_PREFIX = "ThrusterMain",
			-- The chase's exhaust streaks (tools/vfx/effects_intro.py), on the main nozzles
			-- during the chase only.
			CHASE_TEMPLATE = "ShuttleChaseTrail",
			CHASE_SOURCE = "Main",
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
		AT = { 25.3, 36.4 },
		LATEST_START_SECONDS = 0.4,
	},

	-- Sky effects play on a stage scaled down around this shot's camera, which holds still.
	-- They keep their line of sight and apparent size, but the Atmosphere can't wash them out.
	SKY_STAGE = {
		SHOT_ID = "TheHit",
		SCALE = 0.3,
		HIT_EFFECT = "SkyStreakHit",
		HIT_AT = 43.2,
		FIRE_TRAIL_EFFECT = "ShuttleFireTrail",
		FIRE_TRAIL_AT = 43.25,
		FIRE_TRAIL_LATEST_AT = 45.4,
		-- At the left pod's torn pylon, in the shuttle's frame.
		FIRE_TRAIL_OFFSET = Vector3.new(-6, 8, 18),
		LATEST_START_SECONDS = 0.3,
		-- The falling wreck and the impact sit on a closer stage, in front of the ridges a low
		-- camera sees at the horizon: same line of sight, drawn over the terrain behind.
		NEAR_SCALE = 0.12,
		-- The falling ship on the near stage (the real ship is lost in the haze on the way down):
		-- the Selene 12's torn rear half (docs/assets/intro-shuttle-wreck.md), a client template
		-- on TEMPLATE_PATH, turned with the ship. The camera sees it nearly end-on from the engines,
		-- so its orange glow sits at the left engine, the visible end.
		WRECK = {
			TEMPLATE_NAME = "ShuttleWreck_Selene12",
			GLOW_ATTACHMENT_NAME = "EngineLeft",
			-- 1 keeps the template's 5 studs, the old fireball's size; about 0.74 is its true size
			-- against the ship seen earlier.
			SCALE = 1,
			LIGHT_COLOR = Color3.fromRGB(255, 150, 70),
			LIGHT_RANGE = 40,
			LIGHT_BRIGHTNESS = 4,
		},
		-- Falls instead when the wreck's template isn't installed (with a warning).
		FIREBALL = {
			DIAMETER = 5,
			COLOR = Color3.fromRGB(255, 150, 70),
		},
		-- Generated template (tools/vfx/effects_intro.py), on the near stage. Its smoke lingers
		-- into the walk's glide, where the stage no longer lines up exactly (verify by eye).
		IMPACT = {
			AT = 51,
			EFFECT = "ShuttleGroundImpact",
			LATEST_START_SECONDS = 0.3,
		},
	},

	MUSIC = {
		FOLDER_NAME = "RunIntroMusic",
		SOUND_NAME = "EndingMusic",
		-- sfx/intro_ending_music take 2 (assets/audio/sfx/manifest.json), uploaded 2026-10-31.
		ASSET_ID = "rbxassetid://139804600403543",
		-- Above 1 because take 2 peaks at only 0.18 of full scale.
		VOLUME = 2,
		-- Take 2 peaks 5.6 s in, so this lands the peak on the title at 59.9.
		STARTS_AT = 54.3,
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
			-- Revision 2 sounds: manifest intro_chase_flyby take 1, intro_cabin_hum take 3 and
			-- intro_crash_impact take 3, picked by the human (chat, 2026-11-05) and uploaded.
			ChaseFlyby = { ASSET_ID = "rbxassetid://94291422664532", VOLUME = 0.8, LENGTH_SECONDS = 5 },
			CabinHum = { ASSET_ID = "rbxassetid://76062655214870", VOLUME = 0.45, LENGTH_SECONDS = 8, LOOPED = true },
			CrashImpact = { ASSET_ID = "rbxassetid://135704439051544", VOLUME = 1.2, LENGTH_SECONDS = 4 },
		},
		-- AT is when the take starts. SEEKS lets a late client join a long sound part-way.
		CUES = {
			-- Take 1 builds from 0.2 s, peaks at 2.15 s and is gone by 3.3 s, so the roar
			-- peaks late in the chase as the ship pulls away.
			{ CLIP = "ChaseFlyby", AT = 1.4, SEEKS = true },
			-- Loops under the cabin shots, gone as the approach starts.
			{ CLIP = "CabinHum", AT = 5.8, SEEKS = true, FADE_OUT_AT = 18.4, FADE_SECONDS = 0.4 },
			-- Its tail dies away 5.6 s in, as the lift jets cut at touchdown (26.1).
			{ CLIP = "ShuttleDescent", AT = 20.5, SEEKS = true },
			-- The thud is 0.2 s into the take.
			{ CLIP = "Touchdown", AT = 25.9 },
			-- The latch clunk is 0.15 s in, as the ramp starts down at 28.6 and up at 35.5.
			{ CLIP = "RampHydraulics", AT = 28.45 },
			{ CLIP = "RampHydraulics", AT = 35.35 },
			-- Ignition at the first frame, with the lift jets. Faded out before its take ends.
			{ CLIP = "ShuttleLiftoff", AT = 36.4, SEEKS = true, FADE_OUT_AT = 41.9, FADE_SECONDS = 0.4 },
			-- Cuts the pilot off mid-line.
			{ CLIP = "SkyExplosion", AT = 43.2 },
			-- The radio dies as the ship hits the ground, and the boom rolls in from the horizon.
			{ CLIP = "RadioCut", AT = 51 },
			{ CLIP = "CrashImpact", AT = 51 },
		} :: { SoundCue },
	},

	CREW = {
		SOURCE_FOLDER = "RunIntroCrew",
		USER_ID_ATTRIBUTE = "UserId",
		ORDER_ATTRIBUTE = "Order",
		-- Marks a copy of the template, which the server swaps for the real character once
		-- it has loaded.
		FROM_TEMPLATE_ATTRIBUTE = "FromTemplate",
		-- Lets a model's parts replicate before the client copies it.
		REFRESH_DELAY_SECONDS = 0.5,
		-- Hidden actors wait here, under the landing site, so their tracks stay loaded.
		HIDDEN_OFFSET = Vector3.new(0, -400, 0),
		TRACK_FADE_SECONDS = 0.2,
		PILOT_NAME = "Pilot",
		-- StarterPlayer.StarterCharacter (the player suit) is copied when a crew member has no
		-- character to clone, and for the pilot. This ServerStorage.Assets placeholder is used
		-- only if StarterCharacter is missing.
		FALLBACK_TEMPLATE_NAME = "RescueAstronautTemplate",
		-- A crew model with more parts than this is ignored, and the template stands in.
		MAX_PARTS = 400,
		SIT_ANIMATION = "rbxassetid://2506281703",
		-- The walk clip's speed at a playback speed of 1, so the feet roughly keep up.
		WALK_ANIMATION_STUDS_PER_SECOND = 12,
		MIN_WALK_ANIMATION_SPEED = 0.4,
		-- Where a seated root sits above the seat top (measured in Studio, 2026-11-05: the hips
		-- rest on the bench).
		SEATED_ROOT_HEIGHT = 0.9,
		-- Seated in the cabin until the cabin shots end.
		SEATED_UNTIL = 18.8,
		FIRST_STEP_AT = 30.8,
		STAGGER_SECONDS = 0.45,
		WALK_STUDS_PER_SECOND = 8,
		TURN_AT = 35.5,
		TURN_SECONDS = 0.9,
		-- The last shot cuts to everyone already walking away from camp, toward the crash.
		WALK_OUT_DIRECTION = Vector3.new(0, 0, -1),
		WALK_OUT_AT = 52.3,
		WALK_OUT_STUDS_PER_SECOND = 2.4,
		WALK_OUT_ENDS_AT = 62.9,
		-- Along the hold, down the ramp to its foot, then on to each stand point.
		PATH = {
			Vector3.new(0, 2.4, 26),
			Vector3.new(0, 2.4, 31),
			Vector3.new(0, 0, 41),
		},
		-- 1 is the centre, where the local player stands.
		STAND_POINTS = {
			Vector3.new(0, 0, 49),
			Vector3.new(-5, 0, 47.5),
			Vector3.new(5, 0, 47.5),
			Vector3.new(-9.5, 0, 50),
			Vector3.new(9.5, 0, 50),
			-- Ahead of the centre, toward the crash, so it never stands between the walk's
			-- camera and the local player.
			Vector3.new(0, 0, 45),
		},
		GROUND_RAY_HEIGHT_STUDS = 40,
		GROUND_RAY_DEPTH_STUDS = 80,
		-- Moves with the crew, so they can be seen in the last shot.
		LIGHT = {
			OFFSET = Vector3.new(0, 9, 44),
			RANGE_STUDS = 30,
			BRIGHTNESS = 1.4,
			COLOR = Color3.fromRGB(206, 216, 240),
		},
	},

	PILOT = {
		VISOR_PART = "HelmetVisor",
		VISOR_COLOR = Color3.fromRGB(255, 140, 40),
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
})
