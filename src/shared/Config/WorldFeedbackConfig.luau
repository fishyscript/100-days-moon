--!strict
-- Client presentation for world items, loot caches, the fabricator and mining breaks:
-- the SoundCueConfig cue and EffectPool template each moment plays, and the windows
-- that keep them off joins, rebuilds and replays. Templates are written by
-- tools/vfx/effects_mining.py. Mining's per-family cues and effects live in
-- MiningConfig.PRESENTATION.IMPACT_FAMILIES.

return table.freeze({
	-- *_FLASH effects are skipped while this player setting is on.
	REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
	MINING = table.freeze({
		-- Break effects sit off the struck face so the ore doesn't swallow their dust.
		EFFECT_SURFACE_OFFSET_STUDS = 0.2,
		-- Depleting a node plays its family's break sound this much lower.
		NODE_BREAK_PITCH_SCALE = 0.9,
		-- A family without any break sound replays its hit sound this much lower.
		BREAK_FALLBACK_PITCH_SCALE = 0.8,
	}),
	ITEM_LAND = table.freeze({
		CUE = "item_land",
		EFFECT = "ItemLand",
		-- Predicted impact speed in studs/s: nothing below MIN, full volume from FULL.
		MIN_SPEED = 1.5,
		FULL_VOLUME_SPEED = 16,
		MIN_VOLUME_SCALE = 0.4,
		-- Carried astronauts land heavier.
		HEAVY_PITCH = 0.75,
	}),
	ITEM_GRAB = table.freeze({
		CUE = "item_grab",
		EFFECT = "ItemLift",
		-- Ground this far below the item's base gets the lift puff.
		GROUND_PROBE_STUDS = 1.5,
	}),
	EAT = table.freeze({
		CUE = "eat_food",
		-- Hunger must rise this soon after the local eat request; other sources are ignored.
		CONFIRM_WINDOW_SECONDS = 1.5,
	}),
	CACHE_OPEN = table.freeze({
		CUE = "cache_open",
		EFFECT = "CacheOpen",
		FLASH_EFFECT = "CacheOpenFlash",
		-- Opens older than this in server time snap open silently.
		MAX_LATE_SECONDS = 2,
	}),
	CRAFT_COMPLETE = table.freeze({
		CUE = "craft_complete",
		EFFECT = "CraftComplete",
		FLASH_EFFECT = "CraftCompleteFlash",
		-- A clip counts as watched only if its start arrives within this many seconds.
		LIVE_START_WINDOW_SECONDS = 1.5,
		-- A completion noticed later than this after the clip's end is dropped.
		MAX_LATE_SECONDS = 0.5,
	}),
})
