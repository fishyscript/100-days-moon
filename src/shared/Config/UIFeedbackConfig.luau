--!strict
-- UI sound feedback in both places: HUD views, the fabricator menu, Foundation commands
-- and the lobby queue, class shop and Index. Cues are SoundCueConfig.CUES names played
-- through Shared.Modules.SoundCues; volume and pitch here scale or replace a cue's base
-- values.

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
		-- Rows that appear together play one cue: the kind ranked highest here.
		KIND_PRIORITY = table.freeze({
			Tip = 1,
			Good = 2,
			Problem = 3,
		} :: { [string]: number }),
		-- Notice keys (HUDNotificationSources) whose moment already has its own sound, and
		-- the kinds of row that stay quiet for it.
		QUIET_KINDS = table.freeze({
			-- HUDBanner's raid_alarm.
			raid = table.freeze({ Problem = true }),
			-- RaidAudio.over (RaidPresentationController, on Cleared).
			["raid-survived"] = table.freeze({ Good = true }),
			-- The human wanted these two as silent notifications (2026-11-05); the looping
			-- low-oxygen warning already sounds for critical oxygen.
			["oxygen-critical"] = table.freeze({ Problem = true }),
			["generator-low-fuel"] = table.freeze({ Problem = true }),
			-- RescueSystem's own rescue sound on Rescued and Delivered, sack_store on Stored.
			-- The Shield Offline refusal keeps its cue.
			rescue = table.freeze({ Good = true }),
			-- The skipped days land with the day banner's day_start.
			["rescue-bonus"] = table.freeze({ Good = true }),
			-- The tutorial's DingLong (FoundationUIClient).
			training = table.freeze({ Good = true }),
			-- The low-oxygen warning loop starts at the same crossing (VitalsHUDController).
			["oxygen-hint"] = table.freeze({ Tip = true }),
		} :: { [string]: { [string]: boolean } }),
	}),
	HOTBAR = table.freeze({
		-- Lower than menu clicks so slot taps read as a different control.
		SLOT_TAP_PITCH = 0.85,
		-- A pickup that fills a slot and equips it at once plays one of item_acquired and
		-- the equip sound: the first within this window wins.
		ITEM_CUE_DEDUPE_SECONDS = 0.3,
	}),
	FABRICATOR = table.freeze({
		-- The menu returning this soon after a collect skips its hologram open sound.
		QUIET_REOPEN_SECONDS = 0.5,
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
		-- Confirm and Back already played their cue; the server-driven panel close that
		-- follows this soon stays quiet.
		COMMAND_CLOSE_DEDUPE_SECONDS = 1.5,
		COUNTDOWN_TICK_FROM_SECONDS = 10,
		COUNTDOWN_FINAL_SECONDS = 3,
		COUNTDOWN_FINAL_PITCH = 1.25,
	}),
})
