--!strict

local GameConfig = require(script.Parent.GameConfig)

export type Stage = "Opening" | "RestorePower" | "Full"
export type Group =
	"hotbar"
	| "vitals"
	| "day"
	| "notifications"
	| "crewmates"
	| "hints"
	| "drop"
	| "itemName"
	| "buttons"
	| "lines"

local STAGES = table.freeze({
	OPENING = "Opening" :: Stage,
	RESTORE_POWER = "RestorePower" :: Stage,
	FULL = "Full" :: Stage,
})
local phaseStages: { [string]: Stage } = {
	[GameConfig.RUN_OPENING.PHASES.BLACKOUT] = STAGES.OPENING,
	[GameConfig.RUN_OPENING.PHASES.COLLECT_PICKAXES] = STAGES.OPENING,
	[GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT] = STAGES.OPENING,
	[GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR] = STAGES.RESTORE_POWER,
	[GameConfig.RUN_OPENING.PHASES.NORMAL_RUN] = STAGES.FULL,
}
local groupNames: { [string]: Group } = {
	HotBar = "hotbar",
	Bars = "vitals",
	DaysHolder = "day",
	Notifications = "notifications",
	CrewmatesH = "crewmates",
	Shortcuts = "hints",
	BottomDropH = "drop",
	ButtonsH = "buttons",
	Line = "lines",
}
local stageGroups: { [Stage]: { [Group]: boolean } } = {
	Opening = table.freeze({ hotbar = true, notifications = true, drop = true, itemName = true }),
	RestorePower = table.freeze({ hotbar = true, notifications = true, drop = true, itemName = true, vitals = true }),
	Full = table.freeze({
		hotbar = true,
		notifications = true,
		drop = true,
		itemName = true,
		vitals = true,
		day = true,
		crewmates = true,
		hints = true,
		buttons = true,
		lines = true,
	}),
}
local spectatingHidden: { [Group]: boolean } = {
	hotbar = true,
	vitals = true,
	hints = true,
	drop = true,
	itemName = true,
}
local outputGroups: { [Group]: boolean } = { hotbar = true, notifications = true, hints = true }
local runEndedStates: { [string]: boolean } = { Won = true, Lost = true }

return table.freeze({
	PRIORITY = 34,
	NAMES = table.freeze({
		SCREEN_GUI = "HUD",
		MAIN = "Main",
		LINE = "Line",
		NOTIFICATIONS = "Notifications",
		NOTIFICATION_TEMPLATE = "Bck",
		CREWMATES_HOLDER = "CrewmatesH",
		CREWMATES = "Crewmates",
		CREWMATE_TEMPLATE = "Template1",
		SETTINGS = "SettingsF",
		GUIDE = "GuideF",
		SETTINGS_TEMPLATE = "Template",
		GAME_MAP = "GameMap",
		GENERATOR_MARKER = "GeneratorMarker",
	}),
	ATTRIBUTES = table.freeze({
		PHASE = GameConfig.RUN_OPENING.ATTRIBUTES.PHASE,
		STARTUP_POWER_RESTORED = GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME,
		RUN_PARTICIPANT = "RunParticipant",
		IS_ALIVE = "IsAlive",
		RUN_STATE = "RunState",
		CINEMATIC_ACTIVE = GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME,
		RAID_CUTSCENE_ACTIVE = GameConfig.RAIDS.PRESENTATION.UFO.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME,
		CONSTRUCTION_CAMERA_ACTIVE = GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE,
		CRAFTING_ACTIVE = GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME,
		CRAFTING_PRESENTATION_ACTIVE = GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME,
		CRAFTING_OUTPUT_ACTIVE = GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME,
		RECAP_VISIBLE = "HUDRunRecapVisible",
	}),
	RUN_ENDED_STATES = table.freeze(runEndedStates),
	STAGES = STAGES,
	PHASE_STAGES = table.freeze(phaseStages),
	GROUP_NAMES = table.freeze(groupNames),
	STAGE_GROUPS = table.freeze(stageGroups),
	SPECTATING_HIDDEN = table.freeze(spectatingHidden),
	CRAFTING_OUTPUT_GROUPS = table.freeze(outputGroups),
	MISSING_WARNING = "[HUDController] PlayerGui.HUD is missing; waiting for the artist HUD.",
	LEGACY_ENABLED = table.freeze({
		HOTBAR = true,
		VITALS = true,
		HUNGER_BANNER = true,
		DAY_PANEL = true,
		DAY_TRANSITION = true,
		CURSOR_BUTTON = true,
		DESKTOP_PROMPTS = true,
		DROP_HINT = true,
		FIELD_MANUAL = true,
		NOTICES = true,
		ENEMY_TARGET = false,
		DAMAGE_FLASH = false,
	}),
	MOTION = table.freeze({}),
})
