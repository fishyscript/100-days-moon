--!strict
-- UI sound feedback in both places: HUD views, the fabricator menu, Foundation commands
-- and the lobby queue and class shop. Cues are SoundCueConfig.CUES names played through
-- Shared.Modules.SoundCues; volume and pitch here scale or replace a cue's base values.

return table.freeze({
	PANELS = table.freeze({
		TOGGLE_ON_PITCH = 1.1,
		TOGGLE_OFF_PITCH = 0.9,
		-- Volume sliders tick once per step of this size while dragged or tapped.
		SLIDER_DETENT_STEP = 0.1,
	}),
	NOTIFICATIONS = table.freeze({
		KIND_CUES = table.freeze({
			Tip = "notify_tip",
			Good = "notify_good",
			Problem = "notify_problem",
		} :: { [string]: string }),
	}),
	HOTBAR = table.freeze({
		-- Lower than menu clicks so slot taps read as a different control.
		SLOT_TAP_PITCH = 0.85,
	}),
	TOUCH_BUTTON = table.freeze({
		PRESS_VOLUME = 0.6,
	}),
	ITEM_INFO = table.freeze({
		OPEN_VOLUME = 0.6,
	}),
	RESULTS = table.freeze({
		-- The return countdown ticks from this many seconds left.
		COUNTDOWN_TICK_SECONDS = 5,
	}),
	LOBBY = table.freeze({
		-- Party size cards rise in pitch with the size picked.
		PARTY_SIZE_BASE_PITCH = 0.95,
		PARTY_SIZE_PITCH_STEP = 0.05,
		-- Back already played the close cue; the server-driven panel close stays quiet.
		BACK_CLOSE_DEDUPE_SECONDS = 1.5,
		COUNTDOWN_TICK_FROM_SECONDS = 10,
		COUNTDOWN_FINAL_SECONDS = 3,
		COUNTDOWN_FINAL_PITCH = 1.25,
	}),
})
