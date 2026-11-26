--!strict

local GameConfig = require(script.Parent.GameConfig)

export type Stage = "Opening" | "RestorePower" | "Full"
export type SettingName =
	"MusicVolume"
	| "SoundEffectsVolume"
	| "PerformanceMode"
	| "CameraShake"
	| "CameraSensitivity"
	| "ReturnWaypoint"
export type SettingValue = number | boolean
export type Group =
	"hotbar"
	| "vitals"
	| "day"
	-- The day clock: the day counter's stage rules and arrival, in its own group so neither
	-- piece's registration reveals the other (HUDController shows unregistered group members).
	| "clock"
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
-- The Guide and Settings buttons show through the playable opening too, so a new player can skip the
-- tutorial from Settings there (human, 2026-11-21: "Yes, allow it"; docs/specs/skip-tutorial.md).
-- Cutscenes still hide the whole HUD.
local stageGroups: { [Stage]: { [Group]: boolean } } = {
	Opening = table.freeze({ hotbar = true, notifications = true, drop = true, itemName = true, buttons = true }),
	RestorePower = table.freeze({
		hotbar = true,
		notifications = true,
		drop = true,
		itemName = true,
		vitals = true,
		buttons = true,
	}),
	Full = table.freeze({
		hotbar = true,
		notifications = true,
		drop = true,
		itemName = true,
		vitals = true,
		day = true,
		clock = true,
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
-- The top notices (goal line, lesson card, alerts) sit where the banner lands on a phone.
local bannerHiddenGroups: { [Group]: boolean } = { notifications = true }
local runEndedStates: { [string]: boolean } = { Won = true, Lost = true }
local vitalLowColor = table.freeze({ R = 255, G = 92, B = 92 })
local vitalLowTintAlpha = 0.65
-- Colour item icons (tools/ui/color_icons.mjs, assets/ui/icons/color/png), uploaded 2026-11-15.
-- The hotbar and the fabricator menu show these.
local itemIcons = table.freeze({
	Pickaxe = "rbxassetid://133150333064620",
	LunarTechPickaxeT2 = "rbxassetid://112911316779623",
	LunarTechPickaxeT3 = "rbxassetid://72678199151609",
	LunarTechPickaxeT4 = "rbxassetid://114686035717319",
	LunarBraceletT1 = "rbxassetid://131697232125701",
	LunarBraceletT2 = "rbxassetid://109116064539431",
	LunarBraceletT3 = "rbxassetid://77948237780863",
	SpaceKnife = "rbxassetid://89776598387953",
	EnergyRifle = "rbxassetid://98024371625733",
	Battery = "rbxassetid://89017467277212",
	OxygenCapacityUpgradeT1 = "rbxassetid://86941043346569",
	OxygenCapacityUpgradeT2 = "rbxassetid://116517501842493",
	OxygenCapacityUpgradeT3 = "rbxassetid://113242690907829",
	RepairHammer = "rbxassetid://93935024368704",
	-- Field items (docs/assets/field-items.md#icons), uploaded 2026-11-18.
	Flare = "rbxassetid://80757747852860",
	MedGel = "rbxassetid://132806921870714",
	Scanner = "rbxassetid://128437403053580",
})
-- Flat white item icons (tools/ui/item_icons.py, assets/ui/icons/). The touch action buttons
-- tint these.
local flatItemIcons = table.freeze({
	Pickaxe = "rbxassetid://105480575011379",
	LunarTechPickaxeT2 = "rbxassetid://139396077065060",
	LunarTechPickaxeT3 = "rbxassetid://133793170017462",
	LunarTechPickaxeT4 = "rbxassetid://72620905261647",
	LunarBraceletT1 = "rbxassetid://109536019482850",
	LunarBraceletT2 = "rbxassetid://84517003771875",
	LunarBraceletT3 = "rbxassetid://104340079521872",
	SpaceKnife = "rbxassetid://104822160103732",
	EnergyRifle = "rbxassetid://77418672623454",
})
local touchWhite = table.freeze({ R = 255, G = 255, B = 255 })
local touchBlack = table.freeze({ R = 0, G = 0, B = 0 })
local touchDark = table.freeze({ R = 45, G = 45, B = 44 })
local touchIcons = table.freeze({
	Mine = flatItemIcons.Pickaxe,
	Strike = flatItemIcons.Pickaxe,
	Swing = flatItemIcons.SpaceKnife,
	Fire = flatItemIcons.EnergyRifle,
	Store = flatItemIcons.LunarBraceletT1,
	Eat = "rbxassetid://108384149559811",
	PickUp = "rbxassetid://123200264192526",
	Drop = "rbxassetid://74842936663944",
	Equip = "rbxassetid://92123338028702",
	Recharge = "rbxassetid://94747299071737",
	Insert = "rbxassetid://74343981852580",
	Sprint = "rbxassetid://120863399400479",
})

return table.freeze({
	-- Timing-pass look for the run intro; the final captions and Skip go through Figma.
	RUN_INTRO = table.freeze({
		SCREEN_GUI_NAME = "RunIntroOverlay",
		FONT_ASSET = "rbxassetid://12187365364",
		-- The draft voice script (docs/specs/run-intro-cutscene.md, revision 2). The voice takes
		-- will set the final timing.
		-- Five lines since 2026-11-21 (human, 2026-11-21: "just looking through the first 5
		-- minutes, there is way too much text on the players screen"): the opening signal report,
		-- "clear to land" and "Good luck down there" are cut, and the pilot's first line no longer
		-- answers the first.
		CAPTIONS = table.freeze({
			table.freeze({
				startsAt = 6.2,
				endsAt = 11,
				text = "PILOT: Crew, something's down there, and it isn't human. That's why you're here.",
			}),
			table.freeze({
				startsAt = 11.4,
				endsAt = 15.1,
				text = "CONTROL: Set up camp, find out what they are, and keep the shield running.",
			}),
			table.freeze({
				startsAt = 15.4,
				endsAt = 18.7,
				text = "PILOT: Relief ship reaches you in 100 days. Hold on, we're going in.",
			}),
			table.freeze({ startsAt = 41.3, endsAt = 43.2, text = "PILOT: Control, something's coming up fast—" }),
			table.freeze({ startsAt = 46.4, endsAt = 50.9, text = "CONTROL: Selene 12, respond. Selene 12?" }),
		}),
		-- Infinite runs have no relief ship and no day 100, so these lines replace the caption at the
		-- same index (same window and radio squelch). Read by RunIntroController.
		INFINITE_CAPTION_TEXT = table.freeze({
			[3] = "PILOT: No relief is coming. Hold out as long as you can. Going in.",
		}),
		-- Keeps clear of Skip on both sides, so the caption stays centred on a phone.
		CAPTION_SIDE_INSET = 174,
		CAPTION_MAX_WIDTH = 900,
		CAPTION_HEIGHT_SCALE = 0.16,
		CAPTION_BOTTOM_OFFSET = 16,
		-- 14 fits the longest line in three rows on a 667 x 375 phone.
		CAPTION_MIN_TEXT_SIZE = 14,
		CAPTION_MAX_TEXT_SIZE = 30,
		-- No box behind the text (the human disliked it, chat 2026-11-05): an outline keeps it
		-- readable over stars, terrain and the bright cabin alike.
		CAPTION_STROKE_THICKNESS = 2.5,
		CAPTION_STROKE_TRANSPARENCY = 0.1,
		CAPTION_SPEAKER_COLORS = table.freeze({
			CONTROL = table.freeze({ R = 120, G = 220, B = 255 }),
			PILOT = table.freeze({ R = 255, G = 190, B = 110 }),
		}),
		-- The speaker shows at once, then the line types out at this rate.
		CAPTION_TYPE_CHARS_PER_SECOND = 40,
		-- SoundCues cue for each typed letter (throttled by the cue's minInterval).
		CAPTION_TYPE_CUE = "ui_type_tick",
		CAPTION_CORNER_RADIUS = 8,
		CAPTION_PADDING = 8,
		SKIP_TEXT = "Skip",
		SKIP_WAITING_FORMAT = "Waiting for Crew %d/%d",
		SKIP_WIDTH = 150,
		-- The batch-2 secondary touch size (docs/ui/figma-workflow.md).
		SKIP_HEIGHT = 64,
		SKIP_MARGIN = 16,
		SKIP_TEXT_SIZE = 18,
		SKIP_BACKGROUND_TRANSPARENCY = 0.35,
		-- The server opens skipping at SKIP_ENABLED_AFTER_SECONDS; a press just before it counts
		-- for nothing, so the button comes up a moment later.
		SKIP_BUTTON_MARGIN_SECONDS = 0.2,
		-- Loading-screen look, larger. It fades in with the music's crescendo, so its peak (full
		-- visibility) should sit on the chosen take's peak.
		TITLE = table.freeze({
			TOP_TEXT = "100 DAYS",
			BOTTOM_TEXT = "ON THE MOON",
			FADE_IN_AT = 56.7,
			FADE_IN_SECONDS = 3.2,
			LINE_AT = 58.7,
			LINE_SECONDS = 1.2,
			FADE_OUT_SECONDS = 0.4,
			SKIP_FADE_SECONDS = 0.2,
			-- Roblox caps TextSize at 100, so the title is laid out at this fixed size and a UIScale
			-- blows it up to FIT_* of the screen, whichever is reached first.
			DESIGN_WIDTH = 480,
			DESIGN_HEIGHT = 176,
			FIT_WIDTH_SCALE = 0.62,
			FIT_HEIGHT_SCALE = 0.6,
			CENTER_Y_SCALE = 0.44,
			TOP_TEXT_SIZE = 100,
			TOP_HEIGHT = 100,
			BOTTOM_TEXT_SIZE = 52,
			BOTTOM_Y = 96,
			BOTTOM_HEIGHT = 56,
			LINE_CENTER_Y = 166,
			LINE_WIDTH = 430,
			LINE_HEIGHT = 7,
			LINE_IMAGE = "rbxassetid://81067042279771",
			FADE_EASING_STYLE = Enum.EasingStyle.Quad,
			FADE_EASING_DIRECTION = Enum.EasingDirection.In,
			LINE_EASING_STYLE = Enum.EasingStyle.Quart,
			LINE_EASING_DIRECTION = Enum.EasingDirection.Out,
		}),
	}),
	BANNER = table.freeze({
		FONT_ASSET = "rbxassetid://12187365364",
		LINE_IMAGE = "rbxassetid://81067042279771",
		DOT_IMAGE = "rbxassetid://101128459493541",
		DAY_COLOR = table.freeze({ R = 93, G = 255, B = 5 }),
		RAID_COLOR = table.freeze({ R = 255, G = 75, B = 75 }),
		SHOT_ATTRIBUTE = "HUDBannerRaidShotId",
		-- These HUD groups leave while a banner shows and come back as it fades.
		HIDDEN_GROUPS = table.freeze(bannerHiddenGroups),
		CENTER_Y = 0.30,
		MAX_WIDTH_SCALE = 0.9,
		DISPLAY_ORDER_OFFSET = 1,
		TITLE_HEIGHT_SCALE = 0.07,
		SUBTITLE_HEIGHT_SCALE = 0.032,
		TITLE_MIN = 30,
		TITLE_MAX = 144,
		SUBTITLE_MIN = 16,
		SUBTITLE_MAX = 64,
		TEXT_HEIGHT_RATIO = 1.25,
		-- Spare width on measured title/subtitle text. Rendered glyphs can run a pixel or two past
		-- GetTextBoundsAsync, and a wrapped label in a one-line group silently drops its last word.
		FIT_PADDING_RATIO = 0.04,
		LINE_HEIGHT_RATIO = 0.12,
		LINE_WIDTH_RATIO = 0.8,
		LINE_MIN_WIDTH_TITLE_RATIO = 6,
		GAP_RATIO = 0.15,
		DOT_RATIO = 1.3,
		SHADOW_OFFSET = 2,
		SHADOW_TRANSPARENCY = 0.5,
		DAY_HOLD_SECONDS = 2.6,
		-- The raid banner's longest hold (4 until 2026-11-21). In a raid cutscene the final fade hides it
		-- first, about 2.45 s after it appears; 3 leaves the typed subtitle readable without one.
		RAID_MAX_SECONDS = 3,
		COPY = table.freeze({
			DAY_TITLE = "Day {n}",
			-- A plain day shows just "Day N" ("A New Day Begins" until 2026-11-21; human,
			-- 2026-11-21: "just looking through the first 5 minutes, there is way too much text on
			-- the players screen"). Raid days keep their subtitles.
			DAY_SUBTITLE = "",
			-- A day that ends in a raid, and a day that starts with one.
			PRE_RAID_SUBTITLE = "Raid When This Day Ends",
			RAID_DAY_SUBTITLE = "Raid Incoming!",
			RAID_TITLE = "The Aliens Are Attacking!",
			RAID_SUBTITLE = "Defend the Generator!",
			FIRST_CONTACT_SUBTITLE = "Fight Off the Aliens!",
		}),
		MOTION = table.freeze({
			TYPE_CHARS_PER_SECOND = 30,
			TYPE_LINE_STYLE = Enum.EasingStyle.Linear,
			TYPE_LINE_DIRECTION = Enum.EasingDirection.Out,
			LINE_STYLE = "Quart",
			TITLE_STYLE = "Quint",
			DOT_STYLE = "Bounce",
			FADE_STYLE = "Quad",
			DIRECTION = "Out",
			LINE_SECONDS = 0.35,
			TITLE_SECONDS = 0.3,
			RISE_PIXELS = 14,
			SUBTITLE_DELAY = 0.1,
			DOT_SECONDS = 0.4,
			DOT_START_SCALE = 0.1,
			FADE_SECONDS = 0.4,
			REPLACE_SECONDS = 0.1,
		}),
	}),
	PRIORITY = 34,
	RESULTS = table.freeze({
		DIM_NAME = "ResultsDimF",
		BANNER_NAME = "ResultBannerF",
		PANEL_NAME = "ResultsF",
		ROW_NAME_FORMAT = "ResultStat%d",
		MISSING_WARNING = "[HUDResults] Results templates are missing or incomplete; waiting for the artist HUD",
		BANNER_SECONDS = 2,
		COUNTDOWN_SECONDS = 1,
		HEIGHT_SCALE = 0.55,
		MIN_HEIGHT = 340,
		MAX_HEIGHT_SCALE = 0.9,
		TEXT_MIN_SIZE = 11,
		-- Row text as a share of panel height. The panel keeps its aspect ratio, so this sits just
		-- under the size where "Astronauts Rescued" still fits (about 0.052 measured on an
		-- iPhone 17 Pro simulator) and every row matches.
		ROW_TEXT_SCALE = 0.049,
		DIM_TRANSPARENCY = 0.45,
		DISABLED_ALPHA = 0.5,
		MARK_GAP_PIXELS = 4,
		DIM_ZINDEX = 20,
		CONTENT_ZINDEX = 21,
		GOOD_COLOR = table.freeze({ R = 93, G = 255, B = 5 }),
		PROBLEM_COLOR = table.freeze({ R = 255, G = 75, B = 75 }),
		RETRY_MESSAGE = "RETRYING DATA LINK",
		BANNER_WON = "DAY 100 SURVIVED!",
		BANNER_LOST = "RUN LOST",
		-- A run lost to Life Support Critical (RunEndReason, docs/specs/generator-health-and-oxygen-bubble.md).
		BANNER_DESTROYED = "GENERATOR DESTROYED",
		SUBTITLE_DESTROYED = "Generator Destroyed on Day %d",
		TITLE_WON = "SURVIVED!",
		TITLE_LOST = "RUN LOST",
		SUBTITLE_WON = "All 100 Days",
		SUBTITLE_LOST = "Day %d Reached",
		-- An infinite run that ended past day 100 (docs/specs/infinite-mode.md); before day
		-- 100 it shows the normal RUN LOST text.
		BANNER_INFINITE = "INFINITE RUN OVER",
		TITLE_INFINITE = "RUN OVER",
		SUBTITLE_INFINITE = "Day %d Reached",
		SAVING = "Saving Run…",
		RETRYING = "Retrying Save…",
		READY = "Return to Lobby · %d",
		WAITING = "Waiting for Crew · %d",
		CREW = "Crew Ready %d/%d",
		-- Play Again (Same Team) (spec starter-bracelet-and-replay, part 3). Until the artist adds
		-- PlayAgainB to ResultsF, HUDResults clones ReturnB into the left half of BottomH.
		PLAY_AGAIN_NAME = "PlayAgainB",
		PLAY_AGAIN_GAP_SCALE = 0.02,
		PLAY_AGAIN = "Play Again (Same Team)",
		PLAY_AGAIN_COUNT = "Play Again · %d/%d",
		PLAY_AGAIN_VOTED = "Ready %d/%d",
		STATUS = "Saving Failed — Retrying",
		PENDING_VALUE = "—",
		EARNED_FORMAT = "+%s",
		MINUTES_FORMAT = "%d:%02d",
		HOURS_FORMAT = "%d:%02d:%02d",
		ROWS = table.freeze({ "Mission Time", "Astronauts Rescued", "Aliens Defeated", "Coins Earned", "Coin Balance" }),
	}),
	TOUCH_BUTTONS = table.freeze({
		TEMPLATE_NAME = "TouchButtonTemplate",
		DEFAULT_LABEL = "Interact",
		BLOCKED_LABEL = "Blocked",
		LABELS = table.freeze({
			INTERACT = "Interact",
			MINE = "Mine",
			PICK_UP = "Pick Up",
			DROP = "Drop",
			INSERT = "Insert",
			RECHARGE = "Recharge",
			EAT = "Eat",
			EQUIP = "Equip",
			USE = "Use",
			GRABBING = "Grabbing",
			RELEASING = "Releasing",
			STORE = "Store",
			DROP_ITEM = "Drop Item",
			DROP_LAST = "Take Out",
			BRACELET_FULL = "Bracelet Full",
			SPRINT = "Sprint",
		}),
		LABEL_OVERRIDES = table.freeze({}),
		ICONS = touchIcons,
		LABEL_ICONS = table.freeze({
			MINE = touchIcons.Mine,
			STRIKE = touchIcons.Strike,
			SWING = touchIcons.Swing,
			FIRE = touchIcons.Fire,
			SHOOT = touchIcons.Fire,
			["NO CHARGE"] = touchIcons.Fire,
			STORE = touchIcons.Store,
			EAT = touchIcons.Eat,
			["PICK UP"] = touchIcons.PickUp,
			INTERACT = touchIcons.PickUp,
			GRABBING = touchIcons.PickUp,
			RELEASING = touchIcons.PickUp,
			DROP = touchIcons.Drop,
			["DROP ITEM"] = touchIcons.Drop,
			["DROP LAST"] = touchIcons.Drop,
			EQUIP = touchIcons.Equip,
			USE = touchIcons.Equip,
			RECHARGE = touchIcons.Recharge,
			INSERT = touchIcons.Insert,
			SPRINT = touchIcons.Sprint,
		}),
		TEXT_MIN_SIZE = 6,
		PRIMARY_TEXT_MAX_SIZE = 15,
		SECONDARY_TEXT_MAX_SIZE = 11,
		FALLBACK_FONT = "rbxassetid://12187365364",
		FALLBACK_WARNING = "[MobileActionButton] HUD.TouchButtonTemplate is missing or incomplete; using text controls",
		LAYER_OFFSETS = table.freeze({ Fill = 1, Back = 2, Icon = 3, T = 3 }),
		STATES = table.freeze({
			Ready = table.freeze({
				fillColor = touchBlack,
				fillTransparency = 0.55,
				iconColor = touchWhite,
				iconTransparency = 0,
				labelColor = touchWhite,
				labelTransparency = 0,
				scale = 1,
			}),
			NotReady = table.freeze({
				fillColor = touchBlack,
				fillTransparency = 1,
				iconColor = touchWhite,
				iconTransparency = 0.5,
				labelColor = touchWhite,
				labelTransparency = 0.5,
				scale = 1,
			}),
			Blocked = table.freeze({
				fillColor = touchBlack,
				fillTransparency = 1,
				iconColor = touchWhite,
				iconTransparency = 0.5,
				labelColor = touchWhite,
				labelTransparency = 0.5,
				scale = 1,
			}),
			Pressed = table.freeze({
				fillColor = touchWhite,
				fillTransparency = 0.3,
				iconColor = touchBlack,
				iconTransparency = 0.6,
				labelColor = touchDark,
				labelTransparency = 0,
				scale = 0.91,
			}),
			On = table.freeze({
				fillColor = table.freeze({ R = 93, G = 255, B = 5 }),
				fillTransparency = 0.35,
				iconColor = touchWhite,
				iconTransparency = 0,
				labelColor = touchWhite,
				labelTransparency = 0,
				scale = 1,
			}),
		}),
		NOTIFICATION = table.freeze({ LIFETIME_SECONDS = 4, KEY_PREFIX = "touch-action:" }),
		JUMP = table.freeze({
			FALLBACK_WARNING = "[TouchJumpController] HUD.JumpButtonTemplate is missing or incomplete; keeping default jump",
			TEMPLATE_NAME = "JumpButtonTemplate",
			BUTTON_NAME = "TouchJumpButton",
			-- A held Jump is reapplied in this render step, just after ControlModule's
			-- Input-priority write (TouchJumpController).
			HOLD_RENDER_STEP_NAME = "TouchJumpHold",
			HOLD_RENDER_PRIORITY_OFFSET = 1,
			RING_IMAGE = "rbxassetid://129898023111900",
			Z_INDEX_OFFSET = 1,
			DISPLAY_ORDER_OFFSET = 1,
			PRESS_SCALE = 0.91,
			IDLE_SCALE = 1,
			LABEL = "Jump",
			FILL_READY_TRANSPARENCY = 1,
			FILL_PRESSED_TRANSPARENCY = 0.3,
			LABEL_READY_COLOR = touchWhite,
			LABEL_PRESSED_COLOR = touchDark,
			LABEL_READY_TRANSPARENCY = 0.15,
			TWEEN_TIME = 0.1,
			TWEEN_EASING_STYLE = "Quad",
			TWEEN_EASING_DIRECTION = "Out",
		}),
	}),
	CREWMATES = table.freeze({
		GROUP_NAME = "crewmates" :: Group,
		HEALTH_ATTRIBUTE = "CrewHealth",
		MAX_HEALTH_ATTRIBUTE = "CrewMaxHealth",
		ROW_NAME_PREFIX = "Crewmate_",
		ROW_IMAGE_NAME = "Template",
		ICON_NAME = "PlayerIcon",
		NAME_LABEL_NAME = "PlrNameT",
		INFO_NAME = "InfoH",
		HEALTH_LABEL_NAME = "HealthT",
		HUNGER_LABEL_NAME = "HungerT",
		OXYGEN_LABEL_NAME = "OxygenT",
		DEAD_TINT = table.freeze({ R = 150, G = 150, B = 150 }),
		DEAD_IMAGE_TRANSPARENCY = 0.45,
		DEAD_TEXT_TRANSPARENCY = 0.35,
	}),
	AUDIO = table.freeze({
		MUSIC_GROUP_NAME = "Music",
		SFX_GROUP_NAME = "SFX",
		PLAYLIST_FOLDER_NAMES = table.freeze({ "Ambience", "LobbyPlaylist", "RunIntroMusic" }),
		RAID_FOLDER_NAME = "RaidAudio",
		RAID_THEME_NAME = "theme",
		FOOTSTEPS_GROUP_NAME = "Footsteps",
		SOURCE_MUTE_GROUP_NAME = "LocalFootstepSourceMute",
	}),
	PERFORMANCE = table.freeze({
		CHANGED_EVENT_NAME = "GraphicsQualityChanged",
		PARTICLE_SCALE = 0.4,
		POI_LOD_NEAR_STUDS = 120,
	}),
	GUIDE_KEY_CODE = Enum.KeyCode.G,
	PANELS = table.freeze({
		GROUP_NAME = "buttons" :: Group,
		BUTTONS_NAME = "ButtonsH",
		GUIDE_BUTTON_NAME = "GuideB",
		SETTINGS_BUTTON_NAME = "SettingsB",
		HOLDER_NAME = "Holder",
		SCROLLING_NAME = "ScrollingFrame",
		BOTTOM_NAME = "BottomH",
		CLOSE_NAME = "CloseB",
		GUIDE_ROW_NAME = "H1",
		GUIDE_TITLE_NAME = "MainName",
		GUIDE_BODY_NAME = "T",
		GUIDE_ROW_NAME_FORMAT = "GuideSection%d",
		GUIDE_BODY_CAP_NAME = "GuideBodyTextCap",
		-- Max body text size as a share of the row height, so short bodies match long ones.
		GUIDE_BODY_MAX_TEXT_RATIO = 0.25,
		GUIDE_ACTION_NAME = "HUDToggleGuide",
		-- Gamepad B closes an open panel; its buttons hide while it is open.
		CLOSE_ACTION_NAME = "HUDClosePanel",
		CLOSE_KEY_CODE = Enum.KeyCode.ButtonB,
		GUIDE_SCALE_NAME = "HUDGuideAttentionScale",
		REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
		MUSIC_ROW_NAME = "MusicH",
		SOUNDS_ROW_NAME = "SoundsH",
		PERFORMANCE_ROW_NAME = "PerformanceH",
		CAMERA_SHAKE_ROW_NAME = "CameraShakeH",
		-- Camera Sensitivity (QA hotfix 7): the artist's row if one is authored, otherwise a copy of
		-- the Music slider row placed right after the Sound Effects row.
		CAMERA_SENSITIVITY_ROW_NAME = "CameraSensitivityH",
		CAMERA_SENSITIVITY_TITLE = "Camera Sensitivity",
		-- Base Marker (QA hotfix 5): the artist's row if one is authored, otherwise a copy of the
		-- Camera Shake toggle row placed after the Camera Sensitivity row.
		RETURN_WAYPOINT_ROW_NAME = "ReturnWaypointH",
		RETURN_WAYPOINT_TITLE = "Base Marker",
		-- The "Tutorial" row (docs/specs/skip-tutorial.md) is a copy of the artist's hidden Template
		-- row, placed after the authored rows in both places' Settings panels.
		TUTORIAL_ROW_NAME = "TutorialH",
		TUTORIAL_ROW_LAYOUT_ORDER = 5,
		-- The copied Camera Sensitivity row (QA hotfix 7) and Base Marker row (QA hotfix 5) sit after
		-- the authored rows (LayoutOrder 2 in both places' Settings panels) and before the Tutorial
		-- row, in this order, never tied with each other or either neighbour.
		CAMERA_SENSITIVITY_ROW_LAYOUT_ORDER = 3,
		RETURN_WAYPOINT_ROW_LAYOUT_ORDER = 4,
		ROW_TITLE_NAME = "T",
		BUTTON_TEXT_NAME = "T",
		TRACK_NAME = "Line",
		KNOB_NAME = "NavigatorB",
		TOGGLE_BUTTONS_NAME = "Buttons",
		ON_NAME = "OnB",
		OFF_NAME = "OffB",
		GREEN_IMAGE_NAME = "GreenV",
		GREY_IMAGE_NAME = "GreyV",
		RED_IMAGE_NAME = "RedV",
		-- Phone floor for SettingsF/GuideF, like RESULTS: grow to this height, capped at a share of the
		-- screen. Taller screens keep the authored size; the height-led aspect constraint sets the width.
		MIN_HEIGHT_PIXELS = 340,
		MAX_HEIGHT_SCALE = 0.9,
	}),
	RESPONSIVE = table.freeze({
		SCALE_NAME = "HUDResponsiveScale",
		-- Main children that get GameConfig.HUD.PHONE_HUD_SCALE on phones.
		SCALED_PIECES = table.freeze({ "HotBar", "Bars", "DayClockH" }),
		-- Top edge of Main's authored top Lines (Y 0.0664, height 0.0174, centered) as a share of
		-- Main's height. Tied to the Studio layout: Main only moves down when that edge would sit
		-- under the Roblox top bar.
		TOP_BAND_TOP_SCALE = 0.057,
		-- Extra room under the top bar. Above about 3 it starts moving the 1080p layout.
		TOPBAR_GAP_PIXELS = 0,
	}),
	GUIDE = table.freeze({
		SECTIONS = table.freeze({
			table.freeze({
				title = "1/ KEEP THE SHIELD ON",
				body = "Mine rocks with your pickaxe. Bring the pieces to the shield machine. If it runs out, the shield turns off!",
			}),
			table.freeze({
				title = "2/ WATCH YOUR AIR",
				body = "The O₂ bar is your air. It goes down outside the shield. Go back inside to fill it up.",
			}),
			table.freeze({
				title = "3/ EAT FOOD",
				body = "When your food square gets low, eat food you find.",
			}),
			table.freeze({
				title = "4/ SAVE ASTRONAUTS",
				body = "Find lost astronauts on the Moon. Bring them back inside the shield.",
			}),
			table.freeze({
				title = "5/ MAKE BETTER GEAR",
				body = "Put rocks in the grinder. Then build tools and weapons at the fabricator.",
			}),
			table.freeze({
				title = "6/ STOP THE ALIENS",
				body = "Aliens will attack the shield. Fight them with your pickaxe or weapons. Stick with your crew!",
			}),
			table.freeze({
				title = "7/ REACH DAY 100",
				body = "Stay alive for 100 days to win!",
			}),
		}),
		-- Infinite runs replace the section at the same index (HUDPanels; no day 100 to win at).
		INFINITE_SECTIONS = table.freeze({
			[7] = table.freeze({
				title = "7/ KEEP GOING",
				body = "Infinite Mode has no last day. After day 100 the aliens keep getting stronger.",
			}),
		}),
		RUN_MODE_ATTRIBUTE = GameConfig.RUN.MODE_ATTRIBUTE,
		INFINITE_RUN_MODE = GameConfig.RUN.MODES.INFINITE,
	}),
	SETTINGS = table.freeze({
		KEYS = table.freeze({
			MUSIC = "MusicVolume" :: SettingName,
			SOUNDS = "SoundEffectsVolume" :: SettingName,
			PERFORMANCE = "PerformanceMode" :: SettingName,
			CAMERA_SHAKE = "CameraShake" :: SettingName,
			CAMERA_SENSITIVITY = "CameraSensitivity" :: SettingName,
			-- Also the player attribute ReturnWaypointController reads (ReturnWaypointConfig).
			RETURN_WAYPOINT = "ReturnWaypoint" :: SettingName,
		}),
		DEFAULTS = table.freeze({
			MusicVolume = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.MusicVolume,
			SoundEffectsVolume = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.SoundEffectsVolume,
			PerformanceMode = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.PerformanceMode,
			CameraShake = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.CameraShake,
			CameraSensitivity = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.CameraSensitivity,
			ReturnWaypoint = GameConfig.FOUNDATION.SETTINGS.DEFAULTS.ReturnWaypoint,
		} :: { [SettingName]: SettingValue }),
		MIN_VOLUME = GameConfig.FOUNDATION.SETTINGS.MIN_VOLUME,
		MAX_VOLUME = GameConfig.FOUNDATION.SETTINGS.MAX_VOLUME,
		-- Each numeric setting's range; a slider's track maps 0..1 onto it.
		RANGES = table.freeze({
			MusicVolume = table.freeze({
				min = GameConfig.FOUNDATION.SETTINGS.MIN_VOLUME,
				max = GameConfig.FOUNDATION.SETTINGS.MAX_VOLUME,
			}),
			SoundEffectsVolume = table.freeze({
				min = GameConfig.FOUNDATION.SETTINGS.MIN_VOLUME,
				max = GameConfig.FOUNDATION.SETTINGS.MAX_VOLUME,
			}),
			CameraSensitivity = table.freeze({
				min = GameConfig.FOUNDATION.SETTINGS.MIN_CAMERA_SENSITIVITY,
				max = GameConfig.FOUNDATION.SETTINGS.MAX_CAMERA_SENSITIVITY,
			}),
		} :: { [SettingName]: { min: number, max: number } }),
		CHANGED_EVENT_NAME = "PlayerSettingsChanged",
		COMMITTED_EVENT_NAME = "PlayerSettingsCommitted",
	}),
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
		RAID_CUTSCENE_ACTIVE = GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME,
		CONSTRUCTION_CAMERA_ACTIVE = GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE,
		CRAFTING_ACTIVE = GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME,
		CRAFTING_PRESENTATION_ACTIVE = GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME,
		CRAFTING_OUTPUT_ACTIVE = GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME,
		RECAP_VISIBLE = "HUDRunRecapVisible",
		-- Client-only: true while the Settings or Guide panel is open (HUDPanels). Everything
		-- else on screen hides behind it until it closes.
		PANEL_OPEN = "HUDPanelOpen",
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
		-- Colour item icons (tools/ui/color_icons.mjs), the same set the fabricator menu shows
		-- (asked for on 2026-11-15). Items missing here fall back to a 3D preview.
		ITEM_ICONS = itemIcons,
		FLAT_ITEM_ICONS = flatItemIcons,
		NUMBER_NAME = "SlotNumberT",
		DROP_HOLDER_NAME = "BottomDropH",
		DROP_NAME = "Drop",
		DROP_TEXT_NAME = "T",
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
		BACK_NAME = "Back",
		ICON_NAME = "Icon",
		NUMBER_NAME = "SlotNumberT",
		HUNGER_ATTRIBUTE = "Hunger",
		MAX_HUNGER_ATTRIBUTE = "MaxHunger",
		OXYGEN_ATTRIBUTE = "Oxygen",
		MAX_OXYGEN_ATTRIBUTE = "MaxOxygen",
		IS_LOW_ATTRIBUTE = "HUDVitalIsLow",
		HEALTH_LOW_RATIO = 0.25,
		LOW_COLOR = vitalLowColor,
		LOW_TINT_ALPHA = vitalLowTintAlpha,
	}),
	DAY = table.freeze({
		NAME = "DaysHolder",
		NUMBER_NAME = "DaysT",
		TEXT_FORMAT = "%03d",
		CURRENT_DAY_ATTRIBUTE = "CurrentDay",
		FIRST_DAY = 1,
	}),
	-- Spectator controls (SpectateController): a SPECTATING title over the teammate's name at
	-- the bottom center, where the hotbar sits (the HUD hides it while spectating), between the
	-- tutorial's white chevrons as previous/next buttons. Sizes are unscaled pixels; the whole
	-- piece follows ResponsiveUIRules.GetNotificationScale, like the tutorial chevron.
	SPECTATE = table.freeze({
		SCREEN_GUI_NAME = "SpectateHUD",
		DISPLAY_ORDER = 1,
		LEGACY_HUD_NAME = "GameHUD",
		LEGACY_CONTROLS_NAME = "SpectateControls",
		FONT_ASSET = "rbxassetid://12187365364",
		TITLE_TEXT = "SPECTATING",
		NO_TARGET_TEXT = "No teammate alive",
		-- Keeps the [Q]/[E] hints above the HUD's bottom line (Main Y 0.937).
		BOTTOM_Y_SCALE = 0.9,
		NAME_WIDTH_PIXELS = 240,
		TITLE_TEXT_SIZE = 13,
		NAME_TEXT_SIZE = 24,
		-- Touch targets; the chevron art inside is the tutorial's 44 px. The notification scale
		-- shrinks the controls on phones, so a button grows to keep MIN_TOUCH_PIXELS on screen.
		BUTTON_PIXELS = 56,
		MIN_TOUCH_PIXELS = 48,
		KEY_HINT_TEXT_SIZE = 12,
		KEY_HINT_FORMAT = "[%s]",
		PREVIOUS_HINT = "Q",
		NEXT_HINT = "E",
		PREVIOUS_KEYS = table.freeze({ Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 }),
		NEXT_KEYS = table.freeze({ Enum.KeyCode.E, Enum.KeyCode.ButtonR1 }),
		-- With no teammate alive the chevrons dim and stop responding.
		DIM_TRANSPARENCY = 0.65,
		-- A press nudges the chevron outward and back (skipped with reduced motion).
		PRESS_NUDGE_PIXELS = 6,
		PRESS_NUDGE_SECONDS = 0.1,
	}),
	-- Generator health over the generator, and Life Support Critical's countdown
	-- (GeneratorHealthController, docs/specs/generator-health-and-oxygen-bubble.md). The bar is the
	-- shared WorldHealthBar, so it matches the alien and ore bars.
	GENERATOR_HEALTH = table.freeze({
		GUI_NAME = "GeneratorHealthBar",
		ANCHOR_NAME = "GeneratorVisualAnchor",
		LABEL = "Generator Health",
		-- %s is the time left.
		CRITICAL_LABEL = "Life Support Critical %s",
		CRITICAL_NOTICE = "Life Support Critical — Repair the Generator! %s",
		NOTICE_KEY = "generator-critical",
		CRITICAL_SOUND = "raid_alarm",
		COUNTDOWN_TICK_SECONDS = 1,
		-- Above the generator's status billboard.
		OFFSET_STUDS = 16,
		MAX_DISTANCE_STUDS = 220,
	}),
	-- Countdown to the next day, built by HUDClock under the left top Line (clear of the Roblox
	-- top bar, which HUDResponsive keeps above that Line). An artist-built frame with this name
	-- and these labels in Main is used instead.
	DAY_CLOCK = table.freeze({
		NAME = "DayClockH",
		TITLE_NAME = "T",
		TIME_NAME = "ClockT",
		TITLE_TEXT = "NEXT DAY",
		-- On the day before a raid the countdown is to the raid, in the problem red.
		RAID_TITLE_TEXT = "RAID IN",
		-- During a raid the day stops (DayCycle publishes DayPaused); the clock shows the frozen
		-- time under this title, in the raid red (docs/specs/generator-health-and-oxygen-bubble.md).
		PAUSED_TITLE_TEXT = "RAID",
		DAY_PAUSED_ATTRIBUTE = GameConfig.RUN.DAY_PAUSED_ATTRIBUTE,
		DAY_TIME_REMAINING_ATTRIBUTE = "DayTimeRemaining",
		RAID_COLOR = table.freeze({ R = 255, G = 75, B = 75 }),
		-- Fonts and colors are copied from the day counter's labels (DAY.NAME, its "T" and
		-- DAY.NUMBER_NAME); these are the fallbacks.
		STYLE_TITLE_NAME = "T",
		FALLBACK_FONT = "rbxassetid://12187365364",
		FALLBACK_COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
		-- Main space: the left top Line's bottom edge is at about 0.075, and the vitals bar's left
		-- edge at 0.0172.
		POSITION_X_SCALE = 0.0172,
		POSITION_Y_SCALE = 0.088,
		-- Height as a share of Main's height; width is ASPECT_RATIO times the height.
		HEIGHT_SCALE = 0.072,
		ASPECT_RATIO = 2.4,
		-- The title's share of the height; the time takes the rest.
		TITLE_SHARE = 0.4,
		-- The time bumps once a second in the day's last seconds.
		FINAL_SECONDS = 10,
		MIN_WAIT_SECONDS = 0.05,
		DAY_ENDS_AT_ATTRIBUTE = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE,
		-- DayCycle publishes the current day's length; the clock never shows more than it.
		DAY_LENGTH_ATTRIBUTE = "DayLengthSeconds",
		-- How far past a day out an end time may sit (client clock skew) before it's ignored.
		SKEW_SECONDS = 1,
		INCOMPLETE_WARNING = "[HUDClock] Main.DayClockH has no ClockT label; the day clock is off until it has one",
		-- Small icons just right of the time (asked for in chat, 2026-11-22): a sun while the sun is
		-- up and a moon at night, from Lighting.ClockTime (DayNightController moves it), and a
		-- meteor while a shower runs (GameConfig.METEOR.STATE.ACTIVE_WORKSPACE_ATTRIBUTE). Images
		-- from tools/ui/color_icons.mjs, uploaded through Studio's upload_image.
		STATUS_ICONS = table.freeze({
			NAME = "StatusIcons",
			SKY_NAME = "SkyIcon",
			METEOR_NAME = "MeteorIcon",
			SUN_IMAGE = "rbxassetid://84714646606291",
			MOON_IMAGE = "rbxassetid://99418896086267",
			METEOR_IMAGE = "rbxassetid://131944327527713",
			-- Roblox's sun rises at 6:00 and sets at 18:00 on the place's latitude (0).
			SUNRISE_HOUR = 6,
			SUNSET_HOUR = 18,
			-- Icon size as a share of the time line's height, and the gaps as shares of the icon.
			-- 0.78 read as a speck beside the digits in Studio (2026-11-22); the art has padding.
			SIZE_SHARE = 1,
			TEXT_GAP_SHARE = 0.2,
			SPACING_SHARE = 0.2,
			-- A size or text change queues one relayout this much later (the arrival scale tweens
			-- the frame's size every frame).
			LAYOUT_DELAY_SECONDS = 0.1,
		}),
	}),
	HINTS = table.freeze({
		SHORTCUTS_NAME = "Shortcuts",
		ROW_NAME = "Bck",
		TEXT_NAME = "T",
		TEXT_FORMAT = "[%s] %s",
		-- The cursor toggle's keys: CAMERA.CURSOR_TOGGLE_KEY_CODE and the middle mouse button, which
		-- CameraModeController also binds (human, 2026-11-22: "in the hints add that you can press middle
		-- mouse button to unlock cursor"). "Middle Mouse" in full shrank the row's text to 11 px.
		CURSOR_TOGGLE_KEYS_FORMAT = "%s/MMB",
		-- The left key hints only show for keyboard players and read small on PC screens.
		ROW_SCALE = 1.5,
		RUN_ACTIVE_STATE = "Active",
		ATTRIBUTES = table.freeze({
			EQUIPPED_ITEM = "EquippedItemType",
			SACK_COUNT = "SackCount",
		}),
		LABELS = table.freeze({
			CURSOR_UNLOCK = "Unlock Cursor",
			CURSOR_LOCK = "Lock Cursor",
			STORE = "Store",
			EAT = "Eat",
			GUIDE = "Guide",
			DROP_ITEM = "Drop Item",
			DROP_LAST = "Take Out",
		}),
	}),
	-- Center aim marker (also the cursor while it is released): not a crosshair, a brush dot at
	-- the screen center with a ring that opens over anything usable. tools/ui/reticles.py draws
	-- the art white; the tints carry meaning.
	RETICLE = table.freeze({
		ASSETS = table.freeze({
			DOT = "rbxassetid://128060028755172",
			RING = "rbxassetid://82978727776207",
			MARK_HIT = "rbxassetid://138621914483613",
			MARK_REJECTED = "rbxassetid://73088475826329",
			MARK_BLOCKED = "rbxassetid://130716381858469",
		}),
		DOT_PIXELS = 14,
		RING_PIXELS = 36,
		MARK_PIXELS = 36,
		-- Where the white strokes sit in each 128 px image, as a share of its half-width
		-- (measured from assets/ui/icons/reticle): the inside of the ring's band and the outer
		-- ends of the hit ticks.
		ART_RADII = table.freeze({ RING_INNER = 0.625, HIT_OUTER = 0.785 }),
		Z_OFFSETS = table.freeze({ RING = 1, DOT = 2, MARK = 3, TAG_BACKING = 4, TAG_TEXT = 5 }),
		TINT = table.freeze({
			NEUTRAL = table.freeze({ R = 255, G = 255, B = 255 }),
			GOOD = table.freeze({ R = 93, G = 255, B = 5 }),
			PROBLEM = table.freeze({ R = 255, G = 75, B = 75 }),
		}),
		MOTION = table.freeze({
			TINT = table.freeze({ DURATION = 0.1, STYLE = "Quad", DIRECTION = "Out" }),
			RING_IN = table.freeze({ DURATION = 0.2, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.5 }),
			RING_OUT = table.freeze({ DURATION = 0.12, STYLE = "Quad", DIRECTION = "In" }),
			-- While aimed at something the ring breathes slowly so the eye finds it.
			BREATH = table.freeze({ DURATION = 1.4, STYLE = "Sine", DIRECTION = "InOut", SCALE = 1.06 }),
			DOT_ON_TARGET_SCALE = 0.75,
			-- Hits and mining strikes ease the marker up and back rather than snapping it.
			PULSE = table.freeze({
				RISE = table.freeze({ DURATION = 0.05, STYLE = "Sine", DIRECTION = "Out" }),
				SETTLE = table.freeze({ DURATION = 0.22, STYLE = "Sine", DIRECTION = "InOut" }),
			}),
			MARK_FADE = table.freeze({ DURATION = 0.3, STYLE = "Quad", DIRECTION = "In" }),
			-- Hit ticks would cross the ring, so the ring opens just past them (by CLEARANCE_PIXELS
			-- at base size) while the mark shows, and closes back as it fades.
			RING_CLEAR = table.freeze({
				CLEARANCE_PIXELS = 2,
				OPEN = table.freeze({ DURATION = 0.06, STYLE = "Sine", DIRECTION = "Out" }),
				CLOSE = table.freeze({ DURATION = 0.3, STYLE = "Quart", DIRECTION = "In" }),
			}),
			TAG_IN = table.freeze({ DURATION = 0.18, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.85 }),
			TAG_OUT = table.freeze({ DURATION = 0.1, STYLE = "Quad", DIRECTION = "In" }),
			TAG_BUMP = table.freeze({ DURATION = 0.12, STYLE = "Quad", DIRECTION = "Out", FROM_SCALE = 0.94 }),
		}),
		-- The item tag over the marker: the name, and for keyboard players the keys below it.
		TAG = table.freeze({
			FONT_ASSET = "rbxassetid://12187365364",
			NAME_TEXT_SIZE = 19,
			KEYS_TEXT_SIZE = 14,
			KEYS_TRANSPARENCY = 0.15,
			PADDING_X_PIXELS = 16,
			PADDING_Y_PIXELS = 6,
			LINE_GAP_PIXELS = 1,
			OFFSET_PIXELS = 8,
			-- Darker than the hint pills (0.79) so the name reads over bright item highlights;
			-- matches ITEM_INFO's card.
			BACKING_TRANSPARENCY = 0.4,
			CORNER_PIXELS = 8,
		}),
		PROMPT = table.freeze({
			FORMAT = "[%s] %s",
			CARRY_KEY = "Click",
			CARRY_LABEL = "Carry",
			INFO_LABEL = "Info",
			SEPARATOR = "   ",
		}),
	}),
	-- The item info card (C on keyboard, Y on gamepad, the Info button on touch).
	ITEM_INFO = table.freeze({
		FONT_ASSET = "rbxassetid://12187365364",
		CARD_WIDTH_PIXELS = 300,
		COMPACT_CARD_WIDTH_PIXELS = 250,
		COMPACT_VIEWPORT_WIDTH_PIXELS = 700,
		OFFSET_PIXELS = 30,
		MARGIN_PIXELS = 12,
		PADDING_PIXELS = 12,
		LINE_GAP_PIXELS = 6,
		TITLE_TEXT_SIZE = 20,
		BODY_TEXT_SIZE = 15,
		HINT_TEXT_SIZE = 13,
		BODY_TRANSPARENCY = 0.08,
		HINT_TRANSPARENCY = 0.35,
		BACKGROUND_TRANSPARENCY = 0.35,
		CORNER_PIXELS = 10,
		DIVIDER_IMAGE = "rbxassetid://81067042279771",
		DIVIDER_HEIGHT_PIXELS = 6,
		DIVIDER_TRANSPARENCY = 0.4,
		BUTTON = table.freeze({ WIDTH_PIXELS = 150, HEIGHT_PIXELS = 44, TEXT_SIZE = 16, OFFSET_PIXELS = 30 }),
		COPY = table.freeze({
			KEY_FORMAT = "[%s] %s",
			INFO = "Info",
			CLOSE = "Close",
			TOUCH_OPEN = "Tap for Info",
			TOUCH_CLOSE = "Tap to Close",
		}),
		MOTION = table.freeze({
			OPEN = table.freeze({ DURATION = 0.2, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.9 }),
			CLOSE = table.freeze({ DURATION = 0.1, STYLE = "Quad", DIRECTION = "In" }),
		}),
	}),
	-- The stranded-astronaut Rescue prompt and its speech card (RescueUIController), from the
	-- Figma component Rescue/Prompt (file 8qCmbehUiwvtTiMoKdqDqU, node 220:6955, approved
	-- 2026-11-15). Pixel values are BillboardGui offsets, the same at every screen size.
	RESCUE_PROMPT = table.freeze({
		FONT_ASSET = "rbxassetid://12187365364",
		STUDS_OFFSET_Y = 3.2,
		TEXT_COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
		-- The item tag's card: black, radius 10, a faint white inner edge.
		CARD = table.freeze({
			WIDTH_PIXELS = 300,
			HEIGHT_PIXELS = 96,
			COLOR = table.freeze({ R = 0, G = 0, B = 0 }),
			BACKGROUND_TRANSPARENCY = 0.4,
			CORNER_PIXELS = 10,
			STROKE_COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
			STROKE_TRANSPARENCY = 0.85,
			STROKE_THICKNESS = 1,
		}),
		-- The hold ring; the fill sweeps over the track only while the prompt is held.
		RING = table.freeze({
			X_PIXELS = 16,
			Y_PIXELS = 16,
			SIZE_PIXELS = 64,
			TRACK_COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
			TRACK_TRANSPARENCY = 0.65,
			FILL_COLOR = table.freeze({ R = 93, G = 255, B = 5 }),
		}),
		-- The input glyph's light key cap, centred in the ring. Touch shows TAP on a pill
		-- sized to the text.
		KEY_CAP = table.freeze({
			SIZE_PIXELS = 30,
			COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
			BACKGROUND_TRANSPARENCY = 0.1,
			CORNER_PIXELS = 6,
			GAMEPAD_CORNER_PIXELS = 15,
			TEXT_COLOR = table.freeze({ R = 45, G = 45, B = 44 }),
			TEXT_SIZE = 18,
			TOUCH_TEXT_SIZE = 13,
			TOUCH_HEIGHT_PIXELS = 24,
			TOUCH_PADDING_PIXELS = 6,
		}),
		-- Text column: Title, Divider, Detail and the status row share this left edge.
		TEXT_X_PIXELS = 94,
		TEXT_RIGHT_PADDING_PIXELS = 16,
		TITLE = table.freeze({ Y_PIXELS = 12, HEIGHT_PIXELS = 29, TEXT_SIZE = 24 }),
		DIVIDER = table.freeze({
			IMAGE = "rbxassetid://81067042279771",
			Y_PIXELS = 43,
			WIDTH_PIXELS = 150,
			HEIGHT_PIXELS = 5,
			COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
			TRANSPARENCY = 0,
		}),
		DETAIL = table.freeze({ Y_PIXELS = 50, HEIGHT_PIXELS = 17, TEXT_SIZE = 14, TEXT_TRANSPARENCY = 0.15 }),
		-- The status row: a green dot (only while holding), then the status text.
		STATUS = table.freeze({
			Y_PIXELS = 70,
			HEIGHT_PIXELS = 16,
			TEXT_SIZE = 13,
			GAP_PIXELS = 6,
			DOT_PIXELS = 9,
			DOT_COLOR = table.freeze({ R = 93, G = 255, B = 5 }),
		}),
		-- Draw order among siblings (the BillboardGui uses Sibling ZIndexBehavior). The hold
		-- button sits over the whole card so a tap or click anywhere on it holds the prompt.
		Z = table.freeze({ TRACK = 1, FILL = 2, KEY_CAP = 3, HOLD_BUTTON = 10 }),
		COPY = table.freeze({
			STATUS_IDLE = "Hold to Rescue",
			STATUS_HOLDING = "Rescuing\u{2026}",
			TOUCH_GLYPH = "TAP",
		}),
		-- The rescued astronaut's text-only speech card, on the same card surface.
		SPEECH = table.freeze({
			WIDTH_PIXELS = 260,
			HEIGHT_PIXELS = 72,
			TEXT_SIZE = 14,
			PADDING_X_PIXELS = 18,
		}),
	}),
	NOTIFICATIONS = table.freeze({
		TEXT_NAME = "TaskT",
		MARK_NAME = "MarkH",
		ICON_NAME = "Icon",
		REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
		EXPLORATION_RADIUS_ATTRIBUTE = "ExplorationRadius",
		-- Pills on screen at once (3 until 2026-11-21; human, 2026-11-21: "just looking through the
		-- first 5 minutes, there is way too much text on the players screen").
		MAX_VISIBLE = 2,
		-- While a new player's Day 1 lessons run (HUDNotifications.SetQuietMode) these good-news pills
		-- aren't shown; the finds still save and show NEW in the lobby Index. (One pill at a time was
		-- tried and dropped: any notice pushed the lesson card itself off screen; review, 2026-11-21.)
		QUIET_GOOD_KEY_PREFIXES = table.freeze({ "discovery:", "index:", "refined:" }),
		-- Timed notices beyond the screen wait their turn; past this many, the oldest waiting
		-- tip is dropped.
		MAX_WAITING = 8,
		TYPE_CHARS_PER_SECOND = 40,
		GOOD_SECONDS = 3.5,
		PROBLEM_SECONDS = 3.5,
		HINT_SECONDS = 6,
		GENERATOR_REFUSAL_SECONDS = 2,
		-- A timed notice stays at least long enough to type in and be read.
		READ = table.freeze({ CHARS_PER_SECOND = 15, BASE_SECONDS = 1 }),
		-- Pills are drawn SCALE times the artist's size, and never under MIN_HEIGHT_PIXELS tall.
		SIZE = table.freeze({ SCALE = 1.75, MIN_HEIGHT_PIXELS = 27 }),
		-- A tappable pill (the goal line) gets an invisible button this much bigger on each side,
		-- so a finger finds it on a phone.
		TAP = table.freeze({ BUTTON_NAME = "TapButton", PAD_PIXELS = 10, Z_OFFSET = 5 }),
		PROBLEM_COLOR = table.freeze({ R = 255, G = 75, B = 75 }),
		-- A new tutorial step's card pops in at the screen centre, holds, then glides into
		-- its slot in the stack. New pills wait while it is centred. Off with reduced motion.
		SPOTLIGHT = table.freeze({
			CENTER_Y_SCALE = 0.36,
			SCALE = 1.7,
			HOLD_SECONDS = 1.2,
			Z_INDEX_BOOST = 20,
			-- The popped card never grows wider than this share of the HUD.
			MAX_WIDTH_SCALE = 0.9,
			-- Frames to wait for the layout to size a new row before giving up on its pop.
			LAYOUT_RETRY_FRAMES = 3,
			GHOST_NAME = "SpotlightCard",
		}),
		-- Widening a pill to fit its message. MAX_WIDTH_SCALE is a share of the HUD width.
		FIT = table.freeze({
			TEXT_HEIGHT_RATIO = 0.9,
			PADDING_RATIO = 0.08,
			MAX_WIDTH_SCALE = 0.8,
			MEASURE_WIDTH_PIXELS = 100000,
		}),
		-- Tutorial step cards (docs/specs/tutorial-overhaul.md, Part 1): a verb and a count,
		-- three words at most, so a player gets the step without reading.
		COPY = table.freeze({
			OBJECTIVE_COLLECT_PICKAXE = "Grab a Pickaxe",
			OBJECTIVE_CARRY_ALIEN_BODY = "Carry Alien Body",
			OBJECTIVE_INSERT_FUEL = "Fuel the Generator",
			OBJECTIVE_MINE_ORE = "Mine Ore",
			OBJECTIVE_REFINE_ORE = "Refine Ore",
			OBJECTIVE_CRAFT_EQUIPMENT = "Craft Gear",
			OBJECTIVE_WAIT_FOR_CREW = "Wait for Crew",
			OBJECTIVE_MINE_COAL = "Mine Coal",
			OBJECTIVE_COLLECT_COAL = "Grab Coal",
			OBJECTIVE_GRIND_COAL = "Grind Coal",
			OBJECTIVE_CRAFT_BRACELET = "Craft Bracelet",
			OBJECTIVE_EQUIP_BRACELET = "Equip Bracelet",
			OBJECTIVE_WAIT_BRACELET = "Wait for Bracelet",
			OBJECTIVE_RESTORE_POWER = "Restore Power",
			-- First contact comes before the generator is restored, so there is no shield to defend yet.
			OBJECTIVE_FIGHT_ALIENS = "Fight the Aliens",
			-- Step text, then the shared coal count.
			OBJECTIVE_COAL_PROGRESS = "%s %d/%d",
			-- A finished step flashes this before the next card.
			OBJECTIVE_DONE = "%s \u{2705}",
			-- Day 1 lessons (Part 2): the card is the action, the payoff after it is the why.
			-- The game calls the dome the Shield everywhere else, so the copy does too.
			OBJECTIVE_LESSON_MINE_ORE = "Mine Ore",
			OBJECTIVE_LESSON_PICK_UP_ORE = "Pick Up Ore",
			OBJECTIVE_LESSON_STORE_ORE = "Store Ore",
			-- The store-ore card while the player carries ore, so storing needs no guessing (QA
			-- 2026-11-23: 7 of about 20 testers were confused here, one stuck). %s is the store key
			-- (GameConfig.SACK.STORE_KEY_CODE) or the touch Store button's label
			-- (TOUCH_BUTTONS.LABELS.STORE); STORE_HINT_PROGRESS adds the count.
			OBJECTIVE_STORE_HOLD_KEY = "Hold out your bracelet and press %s to store",
			OBJECTIVE_STORE_PRESS_KEY = "Press %s to store",
			OBJECTIVE_STORE_HOLD_TOUCH = "Tap your bracelet, then tap %s",
			OBJECTIVE_STORE_TAP = "Tap %s",
			STORE_HINT_PROGRESS = "%s (%d/%d)",
			OBJECTIVE_LESSON_FUEL = "Fuel the Generator",
			OBJECTIVE_LESSON_LEAVE_SHIELD = "Step Outside",
			OBJECTIVE_LESSON_RETURN_SHIELD = "Return to Shield",
			OBJECTIVE_LESSON_GENERATOR_LEVEL = "Fill the Generator",
			OBJECTIVE_LESSON_OXYGEN = "Craft Oxygen Capacity",
			OBJECTIVE_LESSON_RESCUE = "Rescue the Astronaut",
			OBJECTIVE_LESSON_RETURN_ASTRONAUT = "Carry Them Inside",
			-- Goal line (tutorial overhaul Part 3), filled from FOUNDATION.TUTORIAL.GOAL_LADDER.
			GOAL_GENERATOR_LEVEL = "Reach Generator Lv %d",
			GOAL_DAY = "Survive to Day %d",
			-- Infinite runs go on past the day goal (HUDNotificationSources.goalText).
			GOAL_DAY_INFINITE = "Survive Past Day %d",
			GOAL_RESCUE_ONE = "Rescue an Astronaut",
			GOAL_RESCUES = "Rescue %d Astronauts",
			PAYOFF_STORE_ORE = "Carry More per Trip",
			PAYOFF_FUEL = "Fuel Keeps the Air On",
			PAYOFF_LEAVE_SHIELD = "Air Drains Outside",
			PAYOFF_RETURN_SHIELD = "The Shield Is Your Air",
			PAYOFF_GENERATOR_LEVEL = "New Area Unlocked",
			PAYOFF_OXYGEN = "Explore Farther",
			PAYOFF_RESCUE = "Rescues Make Days Pass Faster",
			RAID_SOON = "Aliens Land at the End of This Day — Defend the Generator",
			-- The raid cadence in days.
			-- %d is the next raid day (raids are on fixed days since 2026-11-21).
			PAYOFF_RAID = "Aliens Attack on Day %d — Defend the Generator!",
			PAYOFF_RAID_SOON = "Aliens Attack Soon — Defend the Generator!",
			RAID_ENEMIES = "%d Enemies Left",
			RAID_ENEMY = "1 Enemy Left",
			RAID_SURVIVED = "Raid Survived!",
			OXYGEN_LOW = "Oxygen Low — Head Back to the Generator!",
			INFINITE_START = "Infinite Mode — Survive as Long as You Can",
			INFINITE_MILESTONE = "Day 100 Survived — Infinite Mode Continues",
			OXYGEN_CRITICAL = "Oxygen Critical — Get to the Generator!",
			GENERATOR_LOW_FUEL = "Generator Fuel Low — Refuel It!",
			BOUNDARY_CONTACT = "Field Boundary — Turn Back",
			BOUNDARY_LIMIT = "Exploration Limit — Upgrade the Generator to Explore Farther",
			RESCUE_READY = "Astronaut Ready for Transport",
			RESCUE_STORED = "Astronaut Stored",
			RESCUE_DELIVERED = "Astronaut Rescued! +%d Coins",
			RESCUE_SHIELD_OFFLINE = "Shield Offline — Restore Power to Revive",
			TRAINING_COMPLETE = "Training Complete! +%d Coins",
			TRAINING_SYNCING = "Training Complete! Coins Reward — Syncing",
			TRAINING_SEALED = "Training Complete! Record Sealed — Reward Unchanged",
			BRACELET_FULL = "Bracelet Full",
			BRACELET_REQUIRED = "Equip a Bracelet First",
			TRY_AGAIN = "Wait a Moment, Then Try Again",
			CANNOT_ACT = "Can't Do That Right Now",
			PICKUP_TOO_FAR = "Move Closer to the Item",
			PICKUP_STALE = "Item Changed — Try Again",
			GENERATOR_REFUSAL = "Can't Refuel During a Raid While Aliens Are Nearby",
			DISCOVERY = "%s Discovered!",
			INDEX_ENTRY_NEW = "New Index Entry: %s",
			INDEX_ENTRY_DEFEATED = "Index Updated: %s Counter",
			-- A Data Tape's first find: its title and the Coins it pays (TapeCatalog.COIN_REWARD).
			INDEX_ENTRY_TAPE = "Data Tape Found: %s (+%d Coins)",
			REFINED_MATERIAL = "+%d %s Refined (%d Total)",
			MAP_EXPANDED = "Shield Level Increased — The Map Has Expanded!",
			EMERGENCY_KNIFE_EQUIPPED = "Emergency Knife Equipped",
			EMERGENCY_KNIFE_WEAKENING = "Emergency Knife Weakening — Get a Replacement",
			REVIVED = "Revived — Next Death Is Final",
			OXYGEN_UPGRADE = "Craft Oxygen Capacity at the Fabricator to Double Your Tank",
			OXYGEN_BRACELET_FIRST = "Craft a Storage Bracelet First, Then Oxygen Capacity",
			RESCUE_BONUS_DAY = "Rescue Bonus! +1 Day",
			RESCUE_BONUS_DAYS = "Rescue Bonus! +%d Days",
		}),
	}),
	MOTION = table.freeze({
		RESULTS_DIM = table.freeze({ DURATION = 0.25, STYLE = "Quad", DIRECTION = "Out" }),
		RESULTS_BANNER_OUT = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "In" }),
		RESULTS_PANEL = table.freeze({ DURATION = 0.3, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.85 }),
		RESULTS_ROW = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "Out", STAGGER = 0.05 }),
		TOUCH_BUTTON_COLOR = table.freeze({ DURATION = 0.13, STYLE = "Quad", DIRECTION = "Out" }),
		TOUCH_BUTTON_SCALE = table.freeze({ DURATION = 0.16, STYLE = "Back", DIRECTION = "Out" }),
		REFERENCE_SIZE = table.freeze({ X = 1920, Y = 1080 }),
		SCALE_NAME = "HUDMotionScale",
		PROXY_NAME = "HUDMotionPresentation",
		REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
		HOTBAR_IN = table.freeze({ DURATION = 0.3, STYLE = "Back", DIRECTION = "Out", OFFSET = 24 }),
		VITALS_IN = table.freeze({ DURATION = 0.3, STYLE = "Back", DIRECTION = "Out", OFFSET = 20, STAGGER = 0.06 }),
		LINES_IN = table.freeze({ DURATION = 0.45, STYLE = "Quart", DIRECTION = "Out", STAGGER = 0.08 }),
		DAY_IN = table.freeze({ DURATION = 0.3, STYLE = "Back", DIRECTION = "Out", OFFSET = 12 }),
		BUTTON_IN = table.freeze({ DURATION = 0.25, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0, STAGGER = 0.05 }),
		CREW_IN = table.freeze({ DURATION = 0.25, STYLE = "Back", DIRECTION = "Out", OFFSET = 24, STAGGER = 0.05 }),
		HINT_IN = table.freeze({ DURATION = 0.2, STYLE = "Back", DIRECTION = "Out", OFFSET = 12, STAGGER = 0.04 }),
		-- Stages overlap after the lines land so the complete reveal is about one second.
		REVEAL = table.freeze({ DAY = 0.45, BUTTONS = 0.53, CREWMATES = 0.63, HINTS = 0.7, WINDOW = 1.02 }),
		GROUP_OUT = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "In" }),
		DAY_ROLL = table.freeze({
			DURATION = 0.35,
			STYLE = "Back",
			DIRECTION = "Out",
			STAGGER = 0.06,
			DIGIT_COUNT = 3,
			-- The digit strip matches the label's rendered number plus this margin.
			CLIP_PADDING = 1.08,
			CLIP_NAME = "HUDDayDigits",
			DIGIT_NAME_PREFIX = "Digit",
			TITLE_NAME = "T",
		}),
		DAY_BUMP = table.freeze({ DURATION = 0.075, STYLE = "Back", DIRECTION = "Out", SCALE = 1.06, REVERSES = true }),
		CLOCK_TICK = table.freeze({ DURATION = 0.1, STYLE = "Back", DIRECTION = "Out", SCALE = 1.12, REVERSES = true }),
		NOTIFICATION_IN = table.freeze({ DURATION = 0.2, STYLE = "Quad", DIRECTION = "Out", OFFSET = 8 }),
		NOTIFICATION_OUT = table.freeze({ DURATION = 0.25, STYLE = "Quad", DIRECTION = "In", OFFSET = 8 }),
		-- The dot bounces in from its center once the message has finished typing.
		NOTIFICATION_DOT = table.freeze({ DURATION = 0.4, STYLE = "Bounce", DIRECTION = "Out" }),
		-- The step card's pop at the centre, then its glide into the stack.
		NOTIFICATION_SPOTLIGHT_IN = table.freeze({ DURATION = 0.28, STYLE = "Back", DIRECTION = "Out" }),
		NOTIFICATION_SPOTLIGHT_OUT = table.freeze({ DURATION = 0.3, STYLE = "Quad", DIRECTION = "InOut" }),
		NOTIFICATION_BLINK = table.freeze({
			DURATION = 0.06,
			STYLE = "Sine",
			DIRECTION = "InOut",
			REPEAT_COUNT = 1,
			REPEATS = 1,
			REVERSES = true,
		}),
		NOTIFICATION_UPDATE = table.freeze({
			DURATION = 0.075,
			STYLE = "Back",
			DIRECTION = "Out",
			SCALE = 1.1,
			REVERSES = true,
		}),
		VITAL_FILL = table.freeze({ DURATION = 0.25, STYLE = "Quad", DIRECTION = "Out" }),
		HEALTH_FLASH = table.freeze({
			DURATION = 0.1,
			STYLE = "Quad",
			DIRECTION = "Out",
			COLOR = table.freeze({ R = 255, G = 255, B = 255 }),
		}),
		VITAL_LOW = table.freeze({
			DURATION = 0.4,
			STYLE = "Sine",
			DIRECTION = "InOut",
			REPEAT_COUNT = -1,
			REVERSES = true,
			CYCLE_SECONDS = 0.8,
			SCALE = 1.1,
			COLOR = vitalLowColor,
			TINT_ALPHA = vitalLowTintAlpha,
		}),
		SLOT_SELECT = table.freeze({ DURATION = 0.15, STYLE = "Back", DIRECTION = "Out", SCALE = 1.08 }),
		SLOT_DESELECT = table.freeze({ DURATION = 0.12, STYLE = "Quad", DIRECTION = "Out", SCALE = 1 }),
		SLOT_STYLE = table.freeze({ DURATION = 0.12, STYLE = "Quad", DIRECTION = "Out" }),
		SLOT_PRESS = table.freeze({ DURATION = 0.08, STYLE = "Quad", DIRECTION = "Out", SCALE = 0.94 }),
		SLOT_RELEASE = table.freeze({ DURATION = 0.15, STYLE = "Back", DIRECTION = "Out" }),
		PREVIEW_POP = table.freeze({ DURATION = 0.2, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.8 }),
		DETAIL_FADE = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "Out" }),
		DETAIL_BUMP = table.freeze({
			DURATION = 0.075,
			STYLE = "Back",
			DIRECTION = "Out",
			SCALE = 1.1,
			REVERSES = true,
		}),
		ITEM_NAME_IN = table.freeze({ DURATION = 0.18, STYLE = "Quad", DIRECTION = "Out", OFFSET = 6 }),
		ITEM_NAME_OUT = table.freeze({
			DURATION = GameConfig.LOADOUT.PRESENTATION.NAME_FADE_SECONDS,
			STYLE = "Quad",
			DIRECTION = "In",
		}),
		ITEM_NAME_HOLD_SECONDS = GameConfig.LOADOUT.PRESENTATION.NAME_HOLD_SECONDS,
		HINT_SHOW = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "Out", OFFSET = 6 }),
		HINT_HIDE = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "In", OFFSET = 6 }),
		BUTTON_HOVER = table.freeze({ DURATION = 0.15, STYLE = "Back", DIRECTION = "Out", SCALE = 1.08 }),
		BUTTON_PRESS = table.freeze({ DURATION = 0.08, STYLE = "Quad", DIRECTION = "Out", SCALE = 0.92 }),
		BUTTON_RELEASE = table.freeze({ DURATION = 0.15, STYLE = "Back", DIRECTION = "Out" }),
		ATTENTION = table.freeze({
			DURATION = 0.18,
			STYLE = "Sine",
			DIRECTION = "InOut",
			REPEAT_COUNT = 2,
			REVERSES = true,
			SCALE = 1.15,
		}),
		PANEL_OPEN = table.freeze({ DURATION = 0.25, STYLE = "Back", DIRECTION = "Out", FROM_SCALE = 0.85 }),
		PANEL_ROW = table.freeze({ DURATION = 0.2, STYLE = "Back", DIRECTION = "Out", OFFSET = 12, STAGGER = 0.03 }),
		PANEL_CLOSE = table.freeze({ DURATION = 0.15, STYLE = "Quad", DIRECTION = "In", SCALE = 0.85 }),
		TOGGLE_PRESS = table.freeze({ DURATION = 0.08, STYLE = "Quad", DIRECTION = "Out", SCALE = 0.92 }),
		SLIDER_TAP = table.freeze({ DURATION = 0.1, STYLE = "Quad", DIRECTION = "Out" }),
		CREW_JOIN = table.freeze({ DURATION = 0.25, STYLE = "Back", DIRECTION = "Out", OFFSET = 24 }),
		CREW_DEATH = table.freeze({ DURATION = 0.3, STYLE = "Quad", DIRECTION = "Out" }),
		CREW_LEAVE = table.freeze({ DURATION = 0.2, STYLE = "Quad", DIRECTION = "In", OFFSET = 24 }),
	}),
})
