--!strict

-- The way back to base (QA hotfix 5, docs/decisions/hotfix-prompts.md: testers got lost outside
-- the shield, especially in the dark). One small marker points at the generator, with its distance,
-- while the player is outside the shield. Client only (ReturnWaypointController).

local ReturnWaypointConfig = table.freeze({
	ENABLED = true,
	-- Player attribute the Settings toggle writes; false hides the marker.
	ENABLED_ATTRIBUTE_NAME = "ReturnWaypoint",
	-- The generator marker under Workspace.GameMap, and the point above it the marker aims at.
	GAME_MAP_NAME = "GameMap",
	GENERATOR_MARKER_NAME = "GeneratorMarker",
	TARGET_LIFT_STUDS = 6,
	-- Shown only past this distance from the generator, so a downed shield (IsInsideShield reads
	-- false everywhere then) doesn't put it on screen at the base itself.
	HIDE_WITHIN_STUDS = 30,
	-- While the base is on screen within this share of the screen's half-size from the centre,
	-- the marker hides: the player is already looking at it, and the centre stays clear.
	CENTER_HIDE_FRACTION = 0.35,
	-- How often visibility is re-checked; the marker itself moves every frame while shown.
	CHECK_SECONDS = 0.25,
	SCREEN_GUI_NAME = "ReturnWaypointGui",
	DISPLAY_ORDER = 4,
	-- Inset from the screen edges, as a share of the screen (clears the PC key hints on the left,
	-- the hotbar and touch buttons below and the cards on top), never under the minimum.
	EDGE_MARGIN_FRACTION = Vector2.new(0.17, 0.2),
	EDGE_MARGIN_MIN_PIXELS = 56,
	STYLE = table.freeze({
		SIZE_PIXELS = 34,
		ARM_LENGTH_PIXELS = 18,
		ARM_THICKNESS_PIXELS = 5,
		ARM_ANGLE_DEGREES = 40,
		COLOR = Color3.fromRGB(69, 229, 255),
		TEXT_COLOR = Color3.fromRGB(237, 247, 255),
		STROKE_TRANSPARENCY = 0.35,
		TEXT_SIZE = 16,
		FONT = Enum.Font.GothamBold,
		LABEL_FORMAT = "BASE %d",
		LABEL_HEIGHT_PIXELS = 18,
		LABEL_WIDTH_PIXELS = 90,
		TRANSPARENCY = 0.1,
	}),
	-- Attributes the controller reads.
	RUN_STATE_ATTRIBUTE_NAME = "RunState",
	RUN_ACTIVE_STATE = "Active",
	OPENING_PHASE_ATTRIBUTE_NAME = "RunOpeningPhase",
	NORMAL_RUN_PHASE = "NormalRun",
	INSIDE_SHIELD_ATTRIBUTE_NAME = "IsInsideShield",
	ALIVE_ATTRIBUTE_NAME = "IsAlive",
})

return ReturnWaypointConfig
