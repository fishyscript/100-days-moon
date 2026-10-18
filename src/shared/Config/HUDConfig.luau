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
	HOTBAR = table.freeze({
		NAME = "HotBar",
		SLOT_NAME_FORMAT = "Slot%d",
		SLOT_ATTRIBUTE_FORMAT = "HotbarSlot%dItemType",
		BUTTON_NAME = "SlotButton",
		ICON_NAME = "ItemIcon",
		NUMBER_NAME = "SlotNumberT",
		DROP_HOLDER_NAME = "BottomDropH",
		DROP_NAME = "Drop",
		DROP_TEXT_NAME = "T",
		LEGACY_CAPTION_NAME = "LunarItemCaption",
		EQUIPPED_SLOT_ATTRIBUTE = "EquippedSlot",
		EQUIPPED_ITEM_ATTRIBUTE = "EquippedItemType",
		SACK_COUNT_ATTRIBUTE = "SackCount",
		SACK_CAPACITY_ATTRIBUTE = "SackCapacity",
		EMERGENCY_WEAPON_NAME = "EMERGENCY SPACE KNIFE",
		EMPTY_ITEM_TYPE = "",
		FIRST_SLOT = 1,
		SELECTED_STYLE_SLOT = 1,
		UNSELECTED_STYLE_SLOT = 2,
		CONTENT_ZINDEX_GAP = 1,
		DETAIL = table.freeze({
			NAME = "HotbarDetail",
			COUNT_FORMAT = "%d/%d",
			CHARGE_FORMAT = "%d%%",
			WIDTH_SCALE = 1,
			HEIGHT_SCALE = 0.28,
			GAP_PIXELS = 2,
			BOTTOM_OVERLAP_SCALE = 0.8,
		}),
		ITEM_NAME = table.freeze({
			NAME = "HotbarItemName",
			WIDTH_SCALE = 0.8,
			HEIGHT_SCALE = 0.035,
			GAP_PIXELS = 4,
			HOLD_SECONDS = GameConfig.LOADOUT.PRESENTATION.NAME_HOLD_SECONDS,
		}),
	}),
	VITALS = table.freeze({
		NAME = "Bars",
		HEALTH_NAME = "HealthH",
		HUNGER_NAME = "HungerH",
		OXYGEN_NAME = "OxygenH",
		FILL_NAME = "Fill",
		NUMBER_NAME = "SlotNumberT",
		HUNGER_ATTRIBUTE = "Hunger",
		MAX_HUNGER_ATTRIBUTE = "MaxHunger",
		OXYGEN_ATTRIBUTE = "Oxygen",
		MAX_OXYGEN_ATTRIBUTE = "MaxOxygen",
		IS_LOW_ATTRIBUTE = "HUDVitalIsLow",
		HEALTH_LOW_RATIO = 0.25,
		LOW_COLOR = table.freeze({ R = 255, G = 92, B = 92 }),
		LOW_TINT_ALPHA = 0.65,
	}),
	DAY = table.freeze({
		NAME = "DaysHolder",
		NUMBER_NAME = "DaysT",
		TEXT_FORMAT = "%03d",
		CURRENT_DAY_ATTRIBUTE = "CurrentDay",
		FIRST_DAY = 1,
	}),
	LEGACY_ENABLED = table.freeze({
		HOTBAR = false,
		VITALS = false,
		HUNGER_BANNER = false,
		DAY_PANEL = false,
		DAY_TRANSITION = false,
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
