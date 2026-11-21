--!strict
-- The lobby Settings panel (docs/specs/lobby-settings.md): the game's HUD.SettingsF,
-- copied into StarterGui.LobbySettingsUI and cut to Music and Sound Effects. The panel's
-- row and control names are the game panel's (HUDConfig.PANELS).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FoundationConfig = require(ReplicatedStorage.Shared.Config.FoundationConfig)

return table.freeze({
	GUI_NAME = "LobbySettingsUI",
	PANEL_NAME = "SettingsF",
	-- The artist's SettingsF grows by this when it binds (LobbyPanelScale; human, 2026-11-21).
	PANEL_SIZE_SCALE = 1.3,
	-- LobbyHUDConfig's key for SideButtons.SettingsBH.
	HUD_BUTTON_KEY = "Settings",
	CLOSE_ACTION_NAME = "LobbySettingsClose",
	REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
	-- Turning Sound Effects back on restores the last volume above 0 this session saw
	-- (spec decision 2); this when there was none.
	SOUNDS_RESTORE_DEFAULT = FoundationConfig.SETTINGS.DEFAULTS.SoundEffectsVolume,
	MOTION = table.freeze({
		OPEN_SECONDS = 0.2,
		OPEN_FROM_SCALE = 0.9,
		CLOSE_SECONDS = 0.12,
		CLOSE_TO_SCALE = 0.9,
		PRESS_SECONDS = 0.08,
		PRESS_SCALE = 0.95,
		TOGGLE_POP_SCALE = 1.12,
		TOGGLE_POP_SECONDS = 0.1,
		-- A tap on the track glides the knob there.
		KNOB_TAP_SECONDS = 0.12,
		OPEN_SCALE_NAME = "LobbySettingsOpenScale",
		PRESS_SCALE_NAME = "LobbySettingsPressScale",
	}),
})
