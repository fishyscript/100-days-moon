--!strict
-- Combat presentation on the client: hit confirms, the local player's hurt cue,
-- enemy hurt and death cues, shield-hit ripples and rescue chimes. Cue volumes and
-- assets live in SoundCueConfig; effect looks live on the templates written by
-- tools/vfx/effects_combat.py.

local BurrowerConfig = require(script.Parent:WaitForChild("BurrowerConfig"))
local NestConfig = require(script.Parent:WaitForChild("NestConfig"))

local PITCH_BY_ENEMY_TYPE: { [string]: number } = {
	SwordAlien = 1.15,
	BruteAlien = 0.75,
	RifleAlien = 1,
	SapperAlien = 1.4,
}

-- Enemy types with their own hurt and death cues (SoundCueConfig). While a cue is blank the generic
-- alien cue plays at the type's pitch instead.
local CUES_BY_ENEMY_TYPE: { [string]: { hurt: string, death: string } } = {
	[BurrowerConfig.ENEMY_TYPE] = { hurt = "burrower_hurt", death = "burrower_death" },
	[NestConfig.CORE_ENEMY_TYPE] = { hurt = "nest_core_hit", death = "nest_core_destroyed" },
}

-- Enemy types with their own hit and death effects: templates in ReplicatedStorage.Shared.Assets.VFX
-- played through VFXEmit in place of the ichor burst and its flash (docs/assets/exploration-effects.md).
-- A missing template warns once and the ichor plays. Optional per type: how far the hit is pulled
-- toward the camera, and the least time between its hit effects on one enemy.
type TypeEffects = { hit: string, death: string, hitTowardCameraStuds: number?, hitMinIntervalSeconds: number? }
local EFFECTS_BY_ENEMY_TYPE: { [string]: TypeEffects } = {
	[NestConfig.CORE_ENEMY_TYPE] = {
		hit = "NestCoreHit",
		death = "NestCoreDestroy",
		-- Out past the orb's surface (radius about 2.1), so the burst isn't inside it.
		hitTowardCameraStuds = 2.4,
		-- Each copy has a short PointLight; with this, at most two overlap however many shoot it.
		hitMinIntervalSeconds = 0.25,
	},
}

return table.freeze({
	-- EnemySystem's server-played HitSFX/KillSFX and the SoundService.Combat.bladeHit
	-- fallback. Off while the client cues own hit and death audio, so hits don't sound twice.
	SERVER_HIT_SOUNDS_ENABLED = false,
	-- *_FLASH_EFFECT_NAME templates hold each effect's flash and light, skipped while
	-- this player setting is on.
	REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",

	HIT_CONFIRM = table.freeze({
		KILL_PITCH = 0.8,
		-- The pickaxe lands heavier than the knife.
		PICKAXE_HIT_PITCH = 0.85,
	}),

	RIFLE = table.freeze({
		-- The dry-fire click and the server's Empty reject can land close together.
		EMPTY_CLICK_MIN_INTERVAL_SECONDS = 0.35,
	}),

	PLAYER_HURT = table.freeze({
		MELEE_CAMERA_IMPACT_STRENGTH = 0.5,
		PROJECTILE_CAMERA_IMPACT_STRENGTH = 0.35,
	}),

	ENEMY = table.freeze({
		HIT_EFFECT_NAME = "AlienHit",
		HIT_FLASH_EFFECT_NAME = "AlienHitFlash",
		DEATH_EFFECT_NAME = "AlienDeath",
		DEATH_FLASH_EFFECT_NAME = "AlienDeathFlash",
		-- Enemies farther than this from the camera get no hurt or death cue.
		MAX_PRESENTATION_DISTANCE_STUDS = 180,
		HURT_SOUND_MIN_INTERVAL_SECONDS = 0.25,
		HIT_EFFECT_MIN_INTERVAL_SECONDS = 0.1,
		-- Pulls the hit burst out of the body toward the camera so it isn't hidden.
		HIT_EFFECT_TOWARD_CAMERA_STUDS = 1.2,
		-- Health changes smaller than this are rounding, not hits.
		HEALTH_EPSILON = 0.01,
		-- The Enemy tag drop and EnemyDead replicate together in either order; wait
		-- this long after the tag drops before deciding the enemy only streamed out.
		DEATH_SETTLE_SECONDS = 0.25,
		DEFAULT_PITCH = 1,
		PITCH_BY_TYPE = table.freeze(PITCH_BY_ENEMY_TYPE),
		HURT_CUE = "alien_hurt",
		DEATH_CUE = "alien_death",
		CUES_BY_TYPE = table.freeze(CUES_BY_ENEMY_TYPE),
		EFFECTS_BY_TYPE = table.freeze(EFFECTS_BY_ENEMY_TYPE),
	}),

	SHIELD = table.freeze({
		EFFECT_NAME = "ShieldRipple",
		FLASH_EFFECT_NAME = "ShieldRippleFlash",
		MARKER_NAME = "GeneratorMarker",
		-- Bolts detonate at the dome radius plus the bolt radius.
		SURFACE_TOLERANCE_STUDS = 2.5,
		-- Minimum dot of the hit normal with the outward radius; rejects ground hits at the rim.
		NORMAL_ALIGNMENT_MIN = 0.8,
		SURFACE_OFFSET_STUDS = 0.3,
	}),
})
