--!strict

local FoundationConfig = {
	PROFILE = {
		STORE_NAME = "HundredDaysMoon_PlayerData_v1",
		KEY_PREFIX = "Player_",
		SCHEMA_VERSION = 3,
		SETTLEMENT_LEDGER_LIMIT = 32,
		LOAD_TIMEOUT_SECONDS = 120,
		SAVE_CONFIRM_TIMEOUT_SECONDS = 30,
		READY_POLL_SECONDS = 0.05,
		SAVE_CONFIRM_POLL_SECONDS = 0.05,
		SAVE_RETRY_SECONDS = 2,
		SETTINGS_REQUEST_COOLDOWN_SECONDS = 0.2,
		SETTINGS_RESPONSE_TIMEOUT_SECONDS = 2,
		SETTINGS_SAVE_DEBOUNCE_SECONDS = 2,
	},
	SETTINGS = table.freeze({
		DEFAULTS = table.freeze({
			ReducedHudMotion = false,
			MusicVolume = 1,
			SoundEffectsVolume = 1,
			PerformanceMode = false,
			CameraShake = true,
			-- Touch camera turn speed as a multiple of Roblox's default (1 = the old feel). QA hotfix 7
			-- (2026-11-23): mobile players found the default too fast, so new and existing saves start lower.
			CameraSensitivity = 0.8,
			-- The way-back-to-base marker (ReturnWaypointController); QA hotfix 5 asked for an Off switch.
			ReturnWaypoint = true,
		}),
		MIN_VOLUME = 0,
		MAX_VOLUME = 1,
		MIN_CAMERA_SENSITIVITY = 0.2,
		MAX_CAMERA_SENSITIVITY = 2,
		-- CameraSensitivityController finds Roblox's default camera input module at this path under
		-- PlayerScripts, waiting up to CAMERA_INPUT_WAIT_SECONDS for each piece.
		CAMERA_INPUT_PATH = table.freeze({ "PlayerModule", "CameraModule", "CameraInput" }),
		CAMERA_INPUT_WAIT_SECONDS = 15,
		-- Until a player sets Performance Mode, touch-first devices (phones, tablets)
		-- default it on and the rest (PC, console) off. The server publishes the saved
		-- choice flag as this player attribute.
		PERFORMANCE_MODE_CHOSEN_ATTRIBUTE = "PerformanceModeChosen",
		TOUCH_PERFORMANCE_MODE_DEFAULT = true,
		OTHER_PERFORMANCE_MODE_DEFAULT = false,
	}),
	TUTORIAL = {
		VERSION = 3,
		V2_VERSION = 2,
		ALL_COMPLETED_MASK = 7,
		LEGACY_VERSION = 1,
		LEGACY_ALL_COMPLETED_MASK = 127,
		OBSERVED_ALL_MASK = 2047,
		FIRST_CONTACT_OBSERVATION_BIT = 512,
		-- The saved observation mask also carries Part 2 progress above the observation bits
		-- (docs/specs/tutorial-overhaul.md, "Data saved"): one bit for the Day 1 lessons, and a
		-- two-bit count of runs started, capped at FULL_GUIDANCE_RUNS.
		DAY_ONE_LESSONS_DONE_BIT = 2048,
		RUNS_STARTED_FIRST_BIT = 12,
		RUNS_STARTED_BIT_WIDTH = 2,
		SAVED_OBSERVED_MASK = 16383,
		-- A player's first runs get the full tutorial marks; later runs get them only on a stall.
		FULL_GUIDANCE_RUNS = 2,
		CLIENT_FULL_GUIDANCE_ATTRIBUTE_NAME = "FoundationTutorialFullGuidance",
		REWARD_GRANT_ID = "TutorialV1",
		FIRST_CONTACT_RECEIPT_KIND = "TutorialFirstContact",
		FIRST_CONTACT_RECEIPT_VERSION = 1,
		COMPLETION_REWARD_STAR_DUST = 50,
		COMMAND_COOLDOWN_SECONDS = 0.35,
		CRITICAL_SAVE_RETRY_SECONDS = 2,
		-- The Settings "Tutorial" row (docs/specs/skip-tutorial.md; human, 2026-11-21: "add a skip
		-- tutorial button somewhere the player can press to not get guided").
		SKIP = {
			-- Its own cooldown, apart from the other tutorial commands, so a Day 1 lessons message
			-- sent a moment earlier can't swallow the skip.
			COMMAND_COOLDOWN_SECONDS = 1,
			-- The second tap on Off (it reads YES) must land in this window to skip.
			CONFIRM_SECONDS = 4,
			-- A second tap sooner than this is a double tap, not a decision; it is ignored.
			CONFIRM_MIN_SECONDS = 0.35,
			-- Resend the skip when the server hasn't marked it after this long, up to MAX_SENDS.
			RESEND_SECONDS = 3,
			MAX_SENDS = 3,
			-- Set by both servers from the saved record (replicated), so the client can tell a skip
			-- even while a critical save holds the snapshot status at Unavailable.
			SKIPPED_ATTRIBUTE_NAME = "TutorialSkipped",
			REWARD_ELIGIBLE_ATTRIBUTE_NAME = "TutorialRewardEligible",
			COPY = {
				TITLE = "Tutorial",
				-- %d: COMPLETION_REWARD_STAR_DUST.
				-- Short enough to stay readable on a phone row (Galaxy A06, 2026-11-21); the longer
				-- "Skip and Lose 50 StarDust?" shrank to about 10 px.
				CONFIRM_LOSE_REWARD = "Lose %d StarDust?",
				CONFIRM = "Skip the Tutorial?",
				YES = "YES",
				-- The lobby can't turn hints back on for a run, so it just says so.
				SKIPPED_LOBBY = "Tutorial Skipped",
				-- From GUIDANCE_ENDS_ON_DAY on, in the run.
				GUIDANCE_OVER = "Tutorial Done",
			},
		},
		PANEL_WIDTH_PIXELS = 320,
		COMPACT_VIEWPORT_WIDTH_PIXELS = 720,
		COMPACT_LANDSCAPE_MAX_WIDTH_PIXELS = 900,
		COMPACT_VIEWPORT_HEIGHT_PIXELS = 500,
		MOBILE_TOUCH_TARGET_PIXELS = 44,
		PANEL_ENTRY_SECONDS = 0.24,
		PANEL_EXIT_SECONDS = 0.16,
		PANEL_ENTRY_OFFSET_PIXELS = 8,
		WAYPOINT_ENTRY_SECONDS = 0.18,
		WAYPOINT_EXIT_SECONDS = 0.12,
		WAYPOINT_ENTRY_SCALE = 0.94,
		WAYPOINT_CARD_WIDTH_PIXELS = 136,
		WAYPOINT_DETAIL_CARD_WIDTH_PIXELS = 184,
		WAYPOINT_CARD_HEIGHT_PIXELS = 40,
		WAYPOINT_DETAIL_CARD_HEIGHT_PIXELS = 56,
		WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS = 16,
		WAYPOINT_EDGE_GUTTER_PIXELS = 8,
		FOCUS_GLYPH_FLIP_Y_PIXELS = 48,
		CONFIRM_SWEEP_SECONDS = 0.04,
		CHECK_POP_SECONDS = 0.03,
		CHECK_SETTLE_SECONDS = 0.05,
		NEXT_ROW_DELAY_SECONDS = 0.35,
		ACTIVE_PULSE_SECONDS = 1.6,
		COMPLETION_TOAST_SECONDS = 3.5,
		STEP_TOAST_SECONDS = 2.2,
		FUEL_GUIDANCE_RADIUS_STUDS = 50,
		RAW_IRON_GUIDANCE_RADIUS_STUDS = 50,
		FUEL_GUIDANCE_MAX_TARGETS = 8,
		FUEL_HIGHLIGHT_COLOR = Color3.fromRGB(255, 154, 54),
		FUEL_HIGHLIGHT_FILL_TRANSPARENCY = 0.72,
		FUEL_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.02,
		TOUCH_CAMERA_LANE_GUARD_NAME = "TutorialCameraSwipeGuard",
		TOUCH_CAMERA_LANE_POSITION_SCALE = Vector2.new(0.58, 0.34),
		TOUCH_CAMERA_LANE_SIZE_SCALE = Vector2.new(0.38, 0.3),
		WAYPOINT_UPDATE_SECONDS = 1 / 60,
		WORLD_TARGET_REFRESH_SECONDS = 0.25,
		HIGHLIGHT_FILL_TRANSPARENCY = 0.82,
		HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.08,
		-- One colour for every tutorial mark: target highlights, the arrows over targets, the
		-- edge chevron, the ground trail and the Mine button pulse. No other game colour uses it
		-- (docs/specs/tutorial-overhaul.md, Part 1).
		GUIDANCE_STYLE = {
			COLOR = Color3.fromRGB(255, 212, 59),
			FILL_TRANSPARENCY = 0.7,
			OUTLINE_TRANSPARENCY = 0,
			-- The outline breathes out to this transparency and back (a looping engine tween).
			OUTLINE_PULSE_TRANSPARENCY = 0.6,
			OUTLINE_PULSE_SECONDS = 1.1,
			-- A finished step's card shows its done mark this long, with this sound, before the
			-- next step's card pops in (HUDConfig.NOTIFICATIONS.SPOTLIGHT).
			STEP_DONE_SOUND = "ui_confirm",
			STEP_DONE_SECONDS = 0.7,
			-- The ground trail: glowing dashes on the ground from the player toward the target,
			-- placed at fixed distances from the target so they stay put while the player walks.
			-- It shows only while the target is farther than TRAIL_MIN_DISTANCE_STUDS (flat
			-- distance to its centre), and dashes fade out over TRAIL_FADE_STUDS before the
			-- target's footprint plus TRAIL_END_CLEARANCE_STUDS, so it never covers the target.
			TRAIL_MIN_DISTANCE_STUDS = 12,
			TRAIL_SEGMENT_STUDS = 4,
			TRAIL_MAX_SEGMENTS = 12,
			TRAIL_DASH_STUDS = 2.2,
			TRAIL_WIDTH_STUDS = 0.45,
			TRAIL_THICKNESS_STUDS = 0.08,
			TRAIL_TRANSPARENCY = 0.15,
			TRAIL_START_OFFSET_STUDS = 3,
			TRAIL_END_CLEARANCE_STUDS = 2,
			TRAIL_FADE_STUDS = 8,
			-- The dash at the player's end fades in or out over this many studs of walking, and
			-- so does the far-end dash of a capped trail, so dashes never pop at either end.
			-- Keep it at or below TRAIL_SEGMENT_STUDS.
			TRAIL_EDGE_FADE_STUDS = 3,
			TRAIL_GROUND_LIFT_STUDS = 0.06,
			-- Each dash finds the ground with one downward ray from this far above the line.
			TRAIL_RAY_HEIGHT_STUDS = 10,
			TRAIL_RAY_DEPTH_STUDS = 40,
			-- The trail follows the player every frame, but only while the player or the
			-- target has moved more than TRAIL_MOVE_EPSILON_STUDS since its last layout. The
			-- ray filter (characters, carried items) is rebuilt, and the trail laid out again,
			-- every TRAIL_REFRESH_SECONDS.
			TRAIL_MOVE_EPSILON_STUDS = 0.05,
			TRAIL_REFRESH_SECONDS = 0.25,
			TRAIL_FOLDER_NAME = "AdaptiveGuidanceTrail",
		},
		-- Day 1 lessons (docs/specs/tutorial-overhaul.md, Part 2; DayOneLessonRules). Card and
		-- payoff copy lives in HUDConfig.NOTIFICATIONS.COPY.
		DAY_ONE_LESSONS = {
			-- The ore lessons in small steps (docs/specs/day-one-ore-steps.md, human 2026-11-23):
			-- Mine Ore, Pick Up Ore, then store this many pieces, then Fuel the Generator.
			STORE_ORE_COUNT = 1,
			-- These quick steps' next card waits only this long after their done mark.
			QUICK_PAYOFFS = table.freeze({ MineOre = true, PickUpOre = true }),
			QUICK_PAYOFF_SECONDS = 1,
			REQUIRED_GENERATOR_LEVEL = 2,
			-- The next lesson's card waits this long after a payoff pops, so the payoff is read.
			PAYOFF_SECONDS = 4,
			-- Only these payoffs show text (human, 2026-11-21: "just looking through the first 5
			-- minutes, there is way too much text on the players screen"); the others keep their
			-- done mark and world effects (GuidancePayoffs) and the next card waits
			-- QUIET_PAYOFF_SECONDS.
			SHOWN_PAYOFFS = { DomeAirOutside = true, RaidWarning = true },
			-- Long enough for the generator-level camera reveal (LessonPayoffController's 2.5 s
			-- REVEAL_FOCUS_SECONDS) before the next card (review, 2026-11-21).
			QUIET_PAYOFF_SECONDS = 2.5,
			-- Good-news finds stay quiet for a new player only through this day, even if a lesson is
			-- still open (one can wait on a craft forever), so quiet means the first few minutes.
			QUIET_LAST_DAY = 3,
			-- The finished lessons are sent again if the save hasn't shown up this long after,
			-- up to this many sends in a run.
			COMPLETE_RETRY_SECONDS = 5,
			COMPLETE_MAX_SENDS = 3,
			-- Lesson marks (highlight, arrow, trail) show only after HINTS.NO_PROGRESS_SECONDS
			-- without progress, so a player who ignores a lesson isn't nagged.
			-- The payoff's highlight on the dome, in the guidance colour: it fades in and out.
			DOME_PULSE_SECONDS = 0.8,
			DOME_PULSE_FILL_TRANSPARENCY = 0.8,
			-- The fuel payoff flashes the generator panel's fuel bar to the tutorial colour and
			-- back this many extra times (TweenInfo repeat count).
			PANEL_FLASH_SECONDS = 0.25,
			PANEL_FLASH_REPEATS = 2,
			-- Which payoffs point at which HUD piece (HUDVitals, HUDHotbar).
			OXYGEN_BAR_PAYOFFS = table.freeze({ DomeAirOutside = true, DomeAirInside = true, OxygenCapacity = true }),
			BRACELET_SLOT_PAYOFFS = table.freeze({ StoreOre = true }),
			-- The generator level 2 payoff turns the camera toward the new area's edge for this
			-- long (CameraModeController.TryFocusMoment; any input ends it early).
			REVEAL_FOCUS_SECONDS = 2.5,
			-- While the oxygen lesson is up, AdaptiveGuidance sets this client-only player
			-- attribute to the lesson's recipe. CraftingUIController reads it when the menu opens:
			-- it selects the recipe and points at the status pill that names what's missing.
			FABRICATOR_FOCUS_ATTRIBUTE_NAME = "TutorialFabricatorFocus",
			OXYGEN_RECIPE_ID = "OxygenCapacityUpgradeT1",
			-- The rescue lesson (docs/specs/astronaut-tutorial-and-raid-warning.md): finding the
			-- astronaut is the lesson, so its steps get their marks at once instead of after a
			-- stall. The tutorial astronaut is the model RescueSystem tags, and its delivery sets
			-- Workspace GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME.
			MARKS_AT_ONCE_STEPS = table.freeze({ RescueAstronaut = true, ReturnAstronaut = true }),
			ASTRONAUT_STATE_ATTRIBUTE_NAME = "AstronautState",
			ASTRONAUT_STRANDED_STATE = "Stranded",
			-- Replicated state the lessons and the server check read.
			GENERATOR_MARKER_NAME = "GeneratorMarker",
			GENERATOR_LEVEL_ATTRIBUTE_NAME = "Level",
			GENERATOR_ACTIVE_ATTRIBUTE_NAME = "IsActive",
			INSIDE_SHIELD_ATTRIBUTE_NAME = "IsInsideShield",
			SACK_COUNT_ATTRIBUTE_NAME = "SackCount",
			-- The store-ore lesson counts mined ore only: the class's starting ration also goes into
			-- the bracelet the moment it has room (GameConfig.SACK).
			SACK_ORE_COUNT_ATTRIBUTE_NAME = "SackOreCount",
			SACK_FUEL_COUNT_ATTRIBUTE_NAME = "SackFuelCount",
			SACK_CAPACITY_ATTRIBUTE_NAME = "SackCapacity",
			SHIELD_VISUAL_NAME = "ShieldVisual",
			EXPLORATION_CENTER_ATTRIBUTE_NAME = "ExplorationCenter",
			EXPLORATION_RADIUS_ATTRIBUTE_NAME = "ExplorationRadius",
		},
		-- Part 3 of docs/specs/tutorial-overhaul.md: after the Day 1 lessons, one quiet goal
		-- line. The first goal here not met yet is the one shown; once all are met it hides.
		-- Kinds: GeneratorLevel (the generator marker's Level), Day (Workspace CurrentDay) and
		-- Rescues (Workspace RescuedAstronautCount).
		GOAL_LADDER = {
			GOALS = table.freeze({
				table.freeze({ id = "GeneratorLevel3", kind = "GeneratorLevel", value = 3 }),
				table.freeze({ id = "Day10", kind = "Day", value = 10 }),
				table.freeze({ id = "Rescue1", kind = "Rescues", value = 1 }),
				table.freeze({ id = "GeneratorLevel4", kind = "GeneratorLevel", value = 4 }),
				table.freeze({ id = "Day25", kind = "Day", value = 25 }),
				table.freeze({ id = "GeneratorLevel5", kind = "GeneratorLevel", value = 5 }),
				table.freeze({ id = "Day50", kind = "Day", value = 50 }),
				table.freeze({ id = "Day75", kind = "Day", value = 75 }),
				table.freeze({ id = "Day100", kind = "Day", value = 100 }),
			}),
			-- The goal's marks (highlight, arrow, trail) show after this long without progress:
			-- the goal moving on, the player storing or carrying something, or a fuel delivery
			-- near them.
			IDLE_SECONDS = 60,
			-- Tapping the goal line shows its marks at once, for this long or until progress.
			REVEAL_SECONDS = 20,
			-- A delivery (GeneratorFuelBurst) this close to the player counts as theirs.
			NEAR_FUEL_STUDS = 30,
			DAY_ATTRIBUTE_NAME = "CurrentDay",
			RESCUED_ATTRIBUTE_NAME = "RescuedAstronautCount",
			-- The generator marker's fuel, to tell whether it still takes fuel (ShieldFuelRules).
			GENERATOR_FUEL_ATTRIBUTE_NAME = "FuelPercent",
		},
		CRAFTING_RECIPE_LOCK_ATTRIBUTE_NAME = "TutorialCraftingRecipeLock",
		CLIENT_STATUS_ATTRIBUTE_NAME = "FoundationTutorialStatus",
		CLIENT_REPLAYING_ATTRIBUTE_NAME = "FoundationTutorialReplaying",
		CLIENT_ENTRY_MODE_ATTRIBUTE_NAME = "FoundationTutorialEntryMode",
		CLIENT_AUTOMATIC_ENTRY_ATTRIBUTE_NAME = "FoundationTutorialAutomaticEntry",
		CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME = "FoundationTutorialObservedMask",
		CLIENT_FIRST_CONTACT_COMPLETE_ATTRIBUTE_NAME = "FoundationTutorialFirstContactComplete",
		CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME = "FoundationCompletionSequenceActive",
		CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME = "FoundationPrimaryNoticeVisible",
		CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME = "GuidanceEnabled",
		-- From this day of a run on there is no guidance: GuidanceEnabled stays false whatever the
		-- Settings Tutorial row says (asked for in chat, 2026-11-22). DayCycle publishes the day.
		GUIDANCE_ENDS_ON_DAY = 10,
		CURRENT_DAY_ATTRIBUTE_NAME = "CurrentDay",
		ORE_TRACKED_NODE_ID_ATTRIBUTE_NAME = "TutorialOreTrackedNodeId",
		ORE_LAYERS_COMPLETED_ATTRIBUTE_NAME = "TutorialOreLayersCompleted",
		ORE_LAYERS_REQUIRED_ATTRIBUTE_NAME = "TutorialOreLayersRequired",
		HINTS = {
			FIRST_TIME_HIGHLIGHT_SECONDS = 4,
			OFFSCREEN_CHEVRON_SECONDS = 8,
			INTERACT_PULSE_SECONDS = 12,
			RETURNING_STALL_SECONDS = 20,
			FIRST_CONTACT_ACTION_SECONDS = 12,
			HELP_ASSISTANCE_AGE_SECONDS = 12,
			CONTEXT_ENCOUNTER_RADIUS_STUDS = 18,
			CONTEXT_HELP_RADIUS_STUDS = 80,
			CONTEXT_STALL_SECONDS = 6,
			SMALL_CUE_VIEWPORT_WIDTH_PIXELS = 667,
			SMALL_CUE_MAX_WIDTH_PIXELS = 288,
			LANDSCAPE_CUE_MAX_WIDTH_PIXELS = 340,
			SUBTASK_CUE_WIDTH_SCALE = 0.72,
			EDGE_CHEVRON_SIZE_PIXELS = 44,
			-- Every cue with a world target gets a bouncing arrow over each target (up to
			-- MAX_TARGETS), with the edge chevron as the fallback when none is on screen.
			TARGET_ARROWS = {
				MAX_TARGETS = 6,
				LIFT_STUDS = 0.35,
				GAP_PIXELS = 8,
				SIZE_PIXELS = 44,
			},
			EDGE_CHEVRON_GUTTER_PIXELS = 6,
			-- New-HUD arrow (2026-10-19): a heavy white chevron with a soft drop shadow and the
			-- HUD notification's green dot at its tail, nudging toward the target.
			EDGE_CHEVRON_STYLE = {
				TIP_PIXELS = Vector2.new(34, 22),
				ARM_LENGTH_PIXELS = 24,
				ARM_THICKNESS_PIXELS = 8,
				ARM_ANGLE_DEGREES = 42,
				COLOR = Color3.new(1, 1, 1),
				SHADOW_COLOR = Color3.new(0, 0, 0),
				SHADOW_TRANSPARENCY = 0.5,
				SHADOW_OFFSET_PIXELS = Vector2.new(1.5, 2.5),
				DOT_IMAGE = "rbxassetid://101128459493541",
				DOT_COLOR = Color3.fromRGB(93, 255, 5),
				DOT_PIXELS = 28,
				DOT_CENTER_PIXELS = Vector2.new(9, 22),
				NUDGE_PIXELS = 4,
				NUDGE_SECONDS = 0.6,
			},
			OCCLUSION_IGNORE_TRANSPARENCY = 0.9,
			OCCLUSION_MAX_PASSES = 4,
			OCCLUSION_RAY_ADVANCE_STUDS = 0.01,
			OPENING_STRIP_COMPACT_TOP_PIXELS = 66,
			OPENING_STRIP_DESKTOP_TOP_PIXELS = 100,
			OPENING_STRIP_HEIGHT_PIXELS = 28,
			PERSONAL_NOTICE_HEIGHT_PIXELS = 30,
			INSTRUCTION_COMPACT_TOP_PIXELS = 100,
			INSTRUCTION_DESKTOP_TOP_PIXELS = 134,
			CUE_STACK_GAP_PIXELS = 10,
			STATIONARY_SECONDS = 8,
			NO_PROGRESS_SECONDS = 12,
			CALLOUT_SECONDS = 20,
			EXACT_INPUT_SECONDS = 40,
			FABRICATOR_GUIDANCE_DELAY_SECONDS = 4,
			POSITION_RESET_STUDS = 2,
			SIGNATURE_REFRESH_SECONDS = 0.25,
		},
		OBSERVATIONS = {
			{
				id = "EquipPickaxe",
				bit = 1,
			},
			{
				id = "BreakOreStage",
				bit = 2,
			},
			{
				id = "PickUpFuel",
				bit = 4,
			},
			{
				id = "DeliverFuel",
				bit = 8,
			},
			{
				id = "ProcessMaterial",
				bit = 16,
			},
			{
				id = "OpenFabricator",
				bit = 32,
			},
			{
				id = "CraftItem",
				bit = 64,
			},
			{
				id = "CollectCraftedItem",
				bit = 128,
			},
			{
				id = "AcquireWeapon",
				bit = 256,
			},
			{
				id = "FirstContactComplete",
				bit = 512,
			},
			{
				id = "HitEnemy",
				bit = 1024,
			},
		},
		OBJECTIVES = {
			{
				id = "RestoreShieldPower",
				actionId = "UpgradeGenerator",
				label = "RESTORE SHIELD POWER",
				shortLabel = "RESTORE POWER",
				bit = 1,
				iconIndex = 3,
			},
			{
				id = "PrepareFirstContact",
				actionId = "CollectCraftedWeapon",
				label = "PREPARE FOR FIRST CONTACT",
				shortLabel = "PREPARE FOR CONTACT",
				bit = 2,
				iconIndex = 5,
				recipeId = "SpaceKnife",
			},
			{
				id = "SurviveFirstContact",
				actionId = "ClearFirstRaid",
				label = "SURVIVE FIRST CONTACT",
				shortLabel = "SURVIVE CONTACT",
				bit = 4,
				iconIndex = 7,
			},
		},
	},
	RUN_SESSION = {
		ROUTE_MAP_NAME = "HundredDaysMoon_RunRoutes_v1",
		USER_ROUTE_MAP_NAME = "HundredDaysMoon_UserRoutes_v1",
		ROUTE_PROTOCOL_VERSION = 3,
		LEGACY_REJOIN_ROUTE_PROTOCOL_MAX = 2,
		TELEPORT_DATA_KIND = "HundredDaysMoonRun",
		TELEPORT_DATA_VERSION = 2,
		HEARTBEAT_SECONDS = 30,
		ROUTE_TTL_SECONDS = 90,
		AUTHORIZATION_RETRY_SECONDS = 1,
		AUTHORIZATION_TIMEOUT_SECONDS = 10,
		REJOIN_GRACE_SECONDS = 300,
		USER_ROUTE_TTL_SECONDS = 390,
		REJOIN_COMMAND_COOLDOWN_SECONDS = 1,
		REJOIN_REFRESH_DELAY_SECONDS = 2,
		REJOIN_STATUS_POLL_SECONDS = 15,
		RESTORE_RETRY_SECONDS = 1,
		ROUTE_WRITE_RETRY_SECONDS = 5,
		REJECT_RETURN_ATTEMPT_LIMIT = 2,
		REJECT_RETURN_RETRY_SECONDS = 1,
		GAME_MAP_NAME = "GameMap",
		PLAYER_SPAWNS_FOLDER_NAME = "PlayerSpawns",
		SAFE_SPAWN_HEIGHT_STUDS = 5,
	},
	SETTLEMENT = {
		RETURN_COUNTDOWN_SECONDS = 12,
		RETRY_DELAY_SECONDS = 2,
		READY_COMMAND_COOLDOWN_SECONDS = 0.5,
		COUNTDOWN_POLL_SECONDS = 0.1,
		SHUTDOWN_CONFIRM_TIMEOUT_SECONDS = 25,
		SHUTDOWN_POLL_SECONDS = 0.1,
		-- Play Again (Same Team) on the end screen (spec starter-bracelet-and-replay, part 3). The
		-- vote replaces RETURN_COUNTDOWN_SECONDS while enabled: voters go to a fresh run together
		-- through a reserved server, everyone else to the lobby.
		PLAY_AGAIN = {
			ENABLED = true,
			VOTE_SECONDS = 15,
			VOTE_COOLDOWN_SECONDS = 0.5,
			-- The old route must be closed before ReserveRunAsync accepts the same players.
			ROUTE_CLOSE_WAIT_SECONDS = 10,
			ROUTE_CLOSE_ATTEMPTS = 3,
			TELEPORT_ATTEMPTS = 3,
			TELEPORT_RETRY_SECONDS = 2,
			-- TeleportData.source for a game-to-game rematch (RunSessionSystem accepts it).
			TELEPORT_SOURCE = "Rematch",
			VOTES_ATTRIBUTE = "PlayAgainVotes",
			REMAINING_ATTRIBUTE = "PlayAgainRemaining",
			VOTED_ATTRIBUTE = "PlayAgainVoted",
			CLOSED_ATTRIBUTE = "PlayAgainClosed",
		},
	},
	HUD = {
		SCREEN_GUI_NAME = "FoundationHUD",
		BACKGROUND_COLOR = Color3.fromRGB(4, 9, 14),
		BACKGROUND_SECONDARY_COLOR = Color3.fromRGB(8, 19, 28),
		ACCENT_COLOR = Color3.fromRGB(82, 221, 227),
		SUCCESS_COLOR = Color3.fromRGB(104, 232, 166),
		WARNING_COLOR = Color3.fromRGB(221, 105, 92),
		PRIMARY_TEXT_COLOR = Color3.fromRGB(231, 237, 240),
		MUTED_TEXT_COLOR = Color3.fromRGB(148, 160, 170),
		DIM_TEXT_COLOR = Color3.fromRGB(94, 111, 123),
		PANEL_TRANSPARENCY = 0.08,
		BORDER_TRANSPARENCY = 0.28,
		SERVER_TIME_REFRESH_SECONDS = 0.2,
		LOADING_EXIT_POLL_SECONDS = 0.1,
		SOUND_VOLUME = 0.45,
		SOUND_CLEANUP_SECONDS = 3,
		HAPTIC_STRENGTH = 0.35,
		HAPTIC_SECONDS = 0.08,
		TEXT_LIMITS = {
			METADATA_MIN_SIZE = 9,
			BODY_MIN_SIZE = 10,
			ACTION_MIN_SIZE = 11,
			TITLE_MIN_SIZE = 16,
		},
		HOTBAR = {
			OCCUPIED_TEXT_COLOR = Color3.fromRGB(226, 234, 241),
			SELECTED_TEXT_COLOR = Color3.fromRGB(255, 255, 255),
			TEXT_STROKE_COLOR = Color3.fromRGB(2, 7, 11),
			TEXT_STROKE_TRANSPARENCY = 0.34,
		},
		CONTROL_CLUSTER = {
			BUTTON_SIZE_PIXELS = 48,
			BUTTON_GAP_PIXELS = 8,
			RIGHT_INSET_PIXELS = 16,
			BOTTOM_INSET_PIXELS = 16,
			TOUCH_RIGHT_INSET_PIXELS = 144,
			TOUCH_BOTTOM_INSET_PIXELS = 72,
		},
		DROP_HINT = {
			WIDTH_PIXELS = 252,
			HEIGHT_PIXELS = 36,
			LEFT_INSET_PIXELS = 12,
			BOTTOM_INSET_PIXELS = 16,
			TEXT_SIZE = 11,
			MIN_TEXT_SIZE = 10,
			KEYBOARD_SACK_TEXT = "PRESS F TO TAKE OUT AN ITEM",
			KEYBOARD_LOADOUT_TEXT = "PRESS Q TO DROP THIS ITEM",
			GAMEPAD_SACK_TEXT = "PRESS X TO TAKE OUT AN ITEM",
			GAMEPAD_LOADOUT_TEXT = "PRESS X TO DROP THIS ITEM",
		},
		FIELD_MANUAL = {
			ATTENTION_PULSE_COUNT = 3,
			ATTENTION_PULSE_SCALE = 1.15,
			ATTENTION_PULSE_SECONDS = 0.18,
			ATTENTION_PULSE_EASING_STYLE = Enum.EasingStyle.Sine,
			ATTENTION_PULSE_EASING_DIRECTION = Enum.EasingDirection.InOut,
			NARROW_VIEWPORT_WIDTH_PIXELS = 560,
			NARROW_CONTROLS_TOP_PIXELS = 58,
			BUTTON_NAME = "FieldManualButton",
			BUTTON_LABEL = "?",
			BUTTON_SIZE_PIXELS = 44,
			BUTTON_SAFE_GAP_PIXELS = 10,
			BUTTON_ACTION_WIDTH_PIXELS = 112,
			GUIDE_ACTION_LABEL = "GUIDE ME",
			HIDE_ACTION_LABEL = "HIDE GUIDANCE",
			PANEL_LEFT_INSET_PIXELS = 12,
			PANEL_TOP_INSET_PIXELS = 64,
			PANEL_BOTTOM_INSET_PIXELS = 12,
			PANEL_WIDTH_PIXELS = 390,
			PANEL_HEIGHT_PIXELS = 360,
			COMPACT_PANEL_WIDTH_PIXELS = 340,
			CONTENT_ROW_HEIGHT_PIXELS = 66,
			KICKER = "LUNAR OPERATIONS // QUICK REFERENCE",
			TITLE = "FIELD MANUAL",
			SUBTITLE = "CORE PROCEDURES FOR EVERY EXPEDITION",
			SECTIONS = {
				{
					id = "Shield",
					iconIndex = 3,
					title = "POWER THE SHIELD",
					body = "Mine ore and deliver fuel pickups to the shield intake. Keep the dome powered.",
				},
				{
					id = "Rescue",
					iconIndex = 6,
					title = "RESCUE ASTRONAUTS",
					body = "Search lunar landmarks. Carry or store stranded crew, then return them inside the active shield.",
				},
				{
					id = "Prepare",
					iconIndex = 5,
					title = "PREPARE EQUIPMENT",
					body = "Refine ore at the grinder and craft weapons at the fabricator. Rifle batteries restore +50 charge.",
				},
				{
					id = "Survive",
					iconIndex = 7,
					title = "SURVIVE FIRST CONTACT",
					body = "Watch oxygen and hunger. Your pickaxe can fight. Craft stronger equipment and defend the shield.",
				},
			},
		},
		ASSETS = {
			PANEL_FRAME = "rbxassetid://127838710838648",
			ICONS_ATLAS = "rbxassetid://130665489803834",
			MISSION_CONTROL_EMBLEM = "rbxassetid://128799173891238",
			TELEMETRY_NOISE = "rbxassetid://139254004703258",
			OBJECTIVE_RECEIVED_SOUND = "",
			STEP_COMPLETE_SOUND = "",
			TUTORIAL_COMPLETE_SOUND = "",
			RUN_DATA_SEALED_SOUND = "",
		},
	},
}

return table.freeze(FoundationConfig)
