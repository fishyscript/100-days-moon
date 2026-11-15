--!strict
-- The lobby's run results card (docs/systems/LobbyResults.md): the game's white results
-- panel (HUD.ResultsDimF and HUD.ResultsF, docs/specs/end-of-run-results.md), copied into
-- StarterGui.LobbyResultsUI. Part names, copy, sizes and motion it shares with the game
-- come from HUDConfig.RESULTS and HUDConfig.MOTION; only the lobby's own pieces are here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

local ROWS = HUDConfig.RESULTS.ROWS

return table.freeze({
	GUI_NAME = "LobbyResultsUI",
	-- Above every other lobby ScreenGui, including the Foundation UI (80).
	DISPLAY_ORDER = 85,
	MISSING_WARNING = "[LobbyResults] StarterGui.LobbyResultsUI is missing or incomplete; acknowledging run recaps without the card",
	-- The saved recap has no mission time, so the lobby card starts at Astronauts Rescued.
	ROWS = table.freeze({ ROWS[2], ROWS[3], ROWS[4], ROWS[5] }),
	-- Coins Earned, the row with the green dot.
	EARNED_ROW = 3,
	-- The player left the run; the rest of the crew may still be playing.
	TITLE_DEPARTED = "LEFT RUN",
	CONTINUE = "Continue",
	SAVING = "Saving…",
	-- A press the server drops (its 1 s command cooldown) gets no reply; Continue comes back
	-- after this.
	ACKNOWLEDGE_RETRY_SECONDS = 3,
	SCALE_NAME = "LobbyResultsScale",
	-- Opening reuses HUDConfig.MOTION.RESULTS_*; closing is lobby only.
	CLOSE = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "In", TO_SCALE = 0.9 }),
})
