--!strict

-- The Burrower ore ambush (docs/specs/exploration-phase-2.md, "The Burrower"). BurrowerSystem
-- marks rocks and runs each encounter's buried states; once it is up and fighting, EnemySystem's
-- melee AI drives GameConfig.ENEMIES.BurrowerAlien. Numbers are first guesses for playtests.

local BurrowerConfig = {
	-- On since 2026-11-21 (human, chat: "Yes, turn them on", before publishing). The Studio debug
	-- commands mark and trigger rocks either way.
	ENABLED = true,
	ENEMY_TYPE = "BurrowerAlien",
	SEED_NAMESPACE = "Burrower",
	SOURCE_ID_PREFIX = "Burrower",
	-- Living ambush Burrowers at once, its own share of ENEMIES.GLOBAL_LIVING_CAP (raid 12 + POI 4 +
	-- beacon 3 + this 2 + the Nest's 4 = 25). When it is full a triggered rock keeps shaking and
	-- doesn't erupt. The Alien Nest's Burrower guards come from NEST.BUDGET instead.
	BUDGET = 2,
	STEP_SECONDS = 0.1,

	ROCKS = {
		-- Ore-deposit rocks at or past this reveal level can hold one.
		MIN_LEVEL = 3,
		OCCUPIED_CHANCE = 0.12,
		MAX_OCCUPIED = 6,
		OCCUPIED_ATTRIBUTE = "BurrowerOccupied",
		TAG = "BurrowerRock",
		-- Server time the hard windup shake started (client tell).
		WINDUP_ATTRIBUTE = "BurrowerWindupAt",
		-- A kill drops this many full rocks' worth of that rock's ore (MINING.REWARDS from its
		-- starting size: 6, 4 or 2 items today).
		BONUS_ROCK_MULTIPLIER = 1,
		-- The Studio debug command looks this far for a rock to mark.
		STUDIO_SEARCH_RADIUS_STUDS = 250,
	},

	ENCOUNTER = {
		WINDUP_SECONDS = 1.2,
		-- It bursts out this far beyond the rock's edge, on the miner's side.
		SPAWN_OFFSET_STUDS = 1.5,
		-- The ground probe starts this far above a reference height (the rock, or the player it chases),
		-- so a cave ceiling or a ledge overhead isn't taken for the floor.
		GROUND_PROBE_HEIGHT_STUDS = 4,
		GROUND_PROBE_DEPTH_STUDS = 30,
		ERUPT_DAMAGE = 30,
		ERUPT_RADIUS_STUDS = 6,
		ERUPT_HEIGHT_TOLERANCE_STUDS = 6,
		-- The circle is centred on its head: this share of its half-length ahead of its centre.
		ERUPT_FRONT_FRACTION = 0.75,
		-- When the Erupt clip (and its Strike marker) is missing, damage lands after this long.
		ERUPT_STRIKE_FALLBACK_SECONDS = 0.5,
		ERUPT_CLIP_SECONDS = 0.85,
		-- AnalyticsBuckets death cause, set on the player just before the damage.
		DAMAGE_CAUSE = "Burrower",
		EXPOSED_SECONDS = 3,
		EXPOSED_DAMAGE_SCALE = 2,
		-- Dives per encounter, rolled when it first erupts.
		DIVES_MIN = 1,
		DIVES_MAX = 2,
		DIG_SECONDS = 1.15,
		DIVE_SPEED_STUDS_PER_SECOND = 14,
		DIVE_MAX_SECONDS = 3,
		-- It surfaces once this close to the player it is chasing.
		SURFACE_DISTANCE_STUDS = 4,
		BULGE_SECONDS = 1.2,
		-- After the dazed window: a player this close is "in contact" (dive while dives remain).
		CONTACT_RADIUS_STUDS = 12,
		-- No player this close for RUN_AWAY_SECONDS (or none at all after the dazed window) and it
		-- digs into another rock.
		RUN_AWAY_RADIUS_STUDS = 25,
		RUN_AWAY_SECONDS = 3,
		RELOCATE_RADIUS_STUDS = 60,
	},

	-- EnemyState values it publishes while BurrowerSystem drives it (EnemySystem's own states take
	-- over in the fight).
	STATES = {
		ERUPTING = "Erupting",
		EXPOSED = "Exposed",
		BURROWING = "Burrowing",
		SURFACING = "Surfacing",
		RETREATING = "Retreating",
	},

	-- The creature clips BurrowerSystem plays; the fight's idle, crawl, bite and death are in
	-- ENEMIES.BurrowerAlien. Uploaded 2026-11-20 (docs/assets/burrower.md, "Clips"): BuriedIdle
	-- 3 s loop, Bulge 1.2 s, Erupt 0.85 s (Strike at 0.5 s), ExposedIdle 1.5 s loop, DigAway 1.13 s.
	-- An empty ID is allowed and skipped (the code then times the eruption itself).
	ANIMATIONS = {
		BURIED_IDLE = "rbxassetid://109702080648794",
		BULGE = "rbxassetid://73419927233983",
		ERUPT = "rbxassetid://95668543316973",
		EXPOSED_IDLE = "rbxassetid://87253071793232",
		DIG_AWAY = "rbxassetid://98916852449754",
	},
	STRIKE_MARKER = "Strike",

	-- Client tell (BurrowerPresentationController).
	PRESENTATION = {
		SHAKE_MIN_GAP_SECONDS = 4,
		SHAKE_MAX_GAP_SECONDS = 7,
		SHAKE_SECONDS = 0.25,
		SHAKE_AMPLITUDE_STUDS = 0.08,
		WINDUP_AMPLITUDE_STUDS = 0.3,
		SHAKE_STEP_SECONDS = 1 / 30,
		-- Rocks further than this from the camera don't shake (no work for rocks nobody sees).
		TELL_MAX_DISTANCE_STUDS = 140,
		SCRAPE_CUE = "burrower_scrape",
		RUMBLE_CUE = "burrower_rumble",
		ERUPT_CUE = "burrower_erupt",
		DIG_CUE = "burrower_dig",
		BITE_CUE = "burrower_bite",
		-- EnemySystem's EnemyState as a melee attack winds up (written as a literal in its attack
		-- start): the bite cue plays on it. Keep the two in step.
		BITE_STATE = "Windup",
		SCRAPE_MAX_DISTANCE_STUDS = 12,
		-- Effect templates in ReplicatedStorage.Shared.Assets.VFX, played through VFXEmit
		-- (docs/assets/exploration-effects.md): the idle tell's wisp at the rock's base, the bulge
		-- before it surfaces (the first hit's windup and each resurfacing), the eruption.
		WISP_EFFECT = "BurrowerRockWisp",
		BULGE_EFFECT = "BurrowerBulge",
		ERUPT_EFFECT = "BurrowerEruption",
		-- The dust trail while it travels underground: moved under it every TRAIL_STEP_SECONDS, and
		-- switched off (its dust left to fade) when the state changes.
		TRAIL_EFFECT = "BurrowerTrail",
		-- The template's EmitDuration: it stops emitting after this, so every dig plus the longest dive
		-- (ENCOUNTER.DIG_SECONDS + DIVE_MAX_SECONDS) must fit inside it (BurrowerRules checks).
		TRAIL_EFFECT_SECONDS = 10,
		TRAIL_STEP_SECONDS = 0.15,
		-- Once its emitters are off, the trail's copy goes after this long: its longest dust lifetime.
		TRAIL_FADE_SECONDS = 1.4,
		-- The bulge and eruption at its feet lie along the ground's slope (their cracks and ring are
		-- flat), found by a ray from this far above their spot to as far below.
		GROUND_PROBE_STUDS = 4,
		-- The model can reach the client before its root part streams in (it isn't atomic), as it
		-- does when it spawns erupting: the bulge and the eruption wait this long for the root.
		ROOT_WAIT_SECONDS = 1,
	},
}

local function deepFreeze(value: any): any
	if type(value) ~= "table" or table.isfrozen(value) then
		return value
	end
	for _, child in value do
		deepFreeze(child)
	end
	table.freeze(value)
	return value
end

return deepFreeze(BurrowerConfig)
