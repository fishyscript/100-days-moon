--!strict

-- Meteor showers (docs/specs/exploration-content.md, phase 1 "Meteor shower (event)"). Server:
-- MeteorShowerSystem. Rules and config validation: Shared.Modules.MeteorShowerRules. Effects:
-- MeteorShowerController. Every number here is a starting value for playtests.

local MeteorConfig = {
	SCHEDULE = {
		-- The first displayed day a shower may fall on.
		FIRST_DAY = 5,
		-- Day changes are counted (RaidCadenceRules), not displayed days, so an astronaut's day
		-- skip can't add showers. A shower day change is never one that starts a raid (raids are on
		-- fixed days, RaidScheduleRules). At least MIN changes separate two showers; once MAX have passed, the
		-- next allowed change always gets one.
		MIN_CHANGES_BETWEEN = 4,
		MAX_CHANGES_BETWEEN = 8,
		-- Chance that an allowed change between MIN and MAX gets a shower, rolled from the
		-- run's map seed and the change number, so a run's showers are reproducible.
		SLOT_CHANCE = 0.5,
		SEED_NAMESPACE = "MeteorShower",
	},

	-- Seconds into the shower's day before it starts, well after the day banner. The shower must
	-- be over before the raid callout (RAIDS.WARNING.CALLOUT_SECONDS before the day ends): with a
	-- 120 s day and a 30 s callout, 20 + 60 leaves 10 s for a blocked start to wait.
	START_DELAY_SECONDS = 20,
	-- A start blocked by a raid, a cinematic or Life Support Critical retries this often until it
	-- would run into the raid callout, then gives up.
	START_RETRY_SECONDS = 2,
	-- The announcement waits for the day banner and for any raid that day change started.
	ANNOUNCE_RETRY_SECONDS = 2,

	SHOWER = {
		MIN_METEORS = 3,
		MAX_METEORS = 5,
		-- Impacts are spread over this many seconds from the start, at least MIN_IMPACT_GAP
		-- apart, the first no sooner than FIRST_IMPACT.
		DURATION_SECONDS = 60,
		FIRST_IMPACT_SECONDS = 5,
		MIN_IMPACT_GAP_SECONDS = 6,
		-- The ground ring shows this long before each impact. Shorter than the gap, so one
		-- meteor lands before the next ring appears.
		WARNING_SECONDS = 2,
	},

	-- Studio fast mode has 30 s days, so the shower is squeezed into one day, ending at least
	-- RAIDS.WARNING.CALLOUT_MIN_SECONDS before the day change (the whole fast day is inside the
	-- callout window).
	STUDIO_FAST = {
		START_DELAY_SECONDS = 5,
		DURATION_SECONDS = 20,
		FIRST_IMPACT_SECONDS = 2,
		MIN_IMPACT_GAP_SECONDS = 3.5,
	},

	LANDING = {
		-- Kept this far outside the fixed air bubble (ShieldGenerator.GetShieldRadius()).
		BUBBLE_MARGIN_STUDS = 16,
		-- Kept this far inside the reveal boundary, which is a hard wall for players.
		BOUNDARY_INSET_STUDS = 14,
		-- Clearance from the generator, and beyond each site's footprint radius.
		GENERATOR_CLEARANCE_STUDS = 40,
		POI_CLEARANCE_STUDS = 12,
		-- From the other meteors of the same shower and from live meteor nodes.
		SPACING_STUDS = 30,
		-- The first NEAR_PLAYER_ATTEMPTS tries land within this range of a living crew member,
		-- so the shower matters to someone; later tries land anywhere valid.
		NEAR_PLAYER_MIN_STUDS = 0,
		NEAR_PLAYER_MAX_STUDS = 60,
		NEAR_PLAYER_ATTEMPTS = 16,
		-- A meteor with no valid point after this many tries is skipped.
		MAX_ATTEMPTS = 40,
		-- Terrain flatter than this (the ground normal's Y) only.
		MIN_GROUND_NORMAL_Y = 0.5,
	},

	HAZARD = {
		RADIUS_STUDS = 10,
		PLAYER_DAMAGE = 35,
		-- A target this far above or below the impact point is out of reach.
		HEIGHT_TOLERANCE_STUDS = 12,
		-- Aliens in the circle take damage too, so a meteor can help in a pinch.
		DAMAGE_ALIENS = true,
		ALIEN_DAMAGE = 35,
		-- AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE value, an AnalyticsBuckets.DeathCause.
		DAMAGE_CAUSE = "Meteor",
	},

	NODES = {
		LIFETIME_SECONDS = 150,
		-- One stage: 1 Fragment and 1 Chunk.
		SIZE = "Small",
		MAX_ALIVE = 6,
		-- No node when a living crew member stands within its footprint plus this (the impact
		-- still happens).
		PLAYER_CLEARANCE_STUDS = 2,
		-- Ore by generator level: the newest material a fabricator recipe unlocked by that level
		-- uses (docs/CRAFTING_BALANCE.md). Level 2 is Rosalite for the Flare (a level-1 recipe
		-- since 2026-11-18, but Rosalite is reliable only from the level-2 region), not Silver,
		-- which is first used by the level-4 Scanner. A level outside the table uses the nearest.
		ORE_BY_LEVEL = { "Iron", "Rosalite", "Veridite", "Lunacite", "Crimsonite" },
		-- On the node model, for the client's glow.
		TAG = "MeteorOreNode",
		-- Workspace:GetServerTimeNow() time the node goes away.
		EXPIRES_AT_ATTRIBUTE = "MeteorNodeExpiresAt",
	},

	-- Server notices, upper case (the client shows them in notice case). They go to each crew
	-- member as these player attributes, text then a bumped revision, and show under their own
	-- notice key, so a field-item or blueprint notice can't replace them.
	NOTICE = {
		TEXT_ATTRIBUTE_NAME = "MeteorNoticeText",
		REVISION_ATTRIBUTE_NAME = "MeteorNoticeRevision",
	},
	TEXT = {
		ANNOUNCE = "METEOR SHOWER TOMORROW",
		STARTED = "METEOR SHOWER: WATCH FOR RED RINGS",
	},

	-- Replicated state. Each meteor is a Folder under Workspace.Runtime.<FOLDER_NAME>, added at
	-- its warning and removed CLEANUP_SECONDS after it lands.
	STATE = {
		FOLDER_NAME = "MeteorShower",
		OWNED_ATTRIBUTE = "MeteorShowerOwned",
		METEOR_PREFIX = "Meteor_",
		POSITION_ATTRIBUTE = "Position",
		NORMAL_ATTRIBUTE = "Normal",
		FACING_ATTRIBUTE = "Facing",
		IMPACT_AT_ATTRIBUTE = "ImpactAt",
		RADIUS_ATTRIBUTE = "Radius",
		CLEANUP_SECONDS = 3,
		-- A Workspace boolean, true from a shower's start to its end; the HUD clock shows the
		-- meteor shower icon while it's set.
		ACTIVE_WORKSPACE_ATTRIBUTE = "MeteorShowerActive",
		-- On the state folder, for Studio checks.
		STATUS_ATTRIBUTE = "Status",
		PLANNED_ATTRIBUTE = "MeteorsPlanned",
		LANDED_ATTRIBUTE = "MeteorsLanded",
		NODES_ALIVE_ATTRIBUTE = "NodesAlive",
		SHOWERS_ATTRIBUTE = "ShowersStarted",
		ANNOUNCED_CHANGE_ATTRIBUTE = "AnnouncedChange",
		LAST_REASON_ATTRIBUTE = "LastReason",
	},

	PRESENTATION = {
		-- The meteor's own streak and impact (Shared.Assets.VFX.MeteorImpact, built 2026-11-18 from
		-- the raid landing at 0.42 scale with its colours baked in; docs/assets/meteor-shower-vfx.md).
		-- TINT_BLEND recolours a template at load (each colour keeps its brightness and moves toward
		-- TINT_COLOR); 0 keeps the template's own colours. RaidLanding with blend 0.8 was the stand-in.
		TEMPLATE_NAME = "MeteorImpact",
		IMPACT_TIME_ATTRIBUTE = "ImpactTime",
		TINT_COLOR = Color3.fromRGB(255, 132, 48),
		TINT_BLEND = 0,
		-- The ground ring: a translucent disc of the damage radius, and a brighter disc that
		-- grows to fill it at the impact.
		RING_COLOR = Color3.fromRGB(255, 72, 40),
		RING_TRANSPARENCY = 0.6,
		FILL_COLOR = Color3.fromRGB(255, 150, 70),
		FILL_TRANSPARENCY = 0.35,
		RING_THICKNESS_STUDS = 0.15,
		RING_LIFT_STUDS = 0.08,
		FILL_START_SCALE = 0.1,
		-- The fill grows over the warning; Linear so its edge reads as a countdown.
		FILL_EASING_STYLE = Enum.EasingStyle.Linear,
		-- Client-only parent for the rings.
		RING_FOLDER_NAME = "MeteorRings",
		-- A meteor whose impact is this far past is not drawn (late join).
		LATE_TOLERANCE_SECONDS = 0.25,
		-- SoundCueConfig cue reused for the impact.
		IMPACT_SOUND_CUE = "raid_drop_impact",
		IMPACT_SOUND_PITCH = 1.15,
		-- Ring textures (assets/vfx/MeteorRing, uploaded 2026-11-18): when set, the ring and its
		-- fill are textured squares (a Decal on a hidden part, tinted RING_COLOR / FILL_COLOR)
		-- instead of Neon discs. Empty keeps the discs.
		RING_TEXTURE = "rbxassetid://122861700809480",
		FILL_TEXTURE = "rbxassetid://116102451247335",
		RING_DECAL_TRANSPARENCY = 0.1,
		FILL_DECAL_TRANSPARENCY = 0.3,
		-- Camera kick at the impact for a player within range, fading to 0 at the range.
		CAMERA_IMPACT_STRENGTH = 0.45,
		CAMERA_IMPACT_RANGE_STUDS = 80,
		-- The glow on a meteor node; off in Performance Mode, like the crimson vein lights.
		NODE_LIGHT_COLOR = Color3.fromRGB(255, 150, 80),
		NODE_LIGHT_BRIGHTNESS = 2,
		NODE_LIGHT_RANGE_STUDS = 14,
		NODE_LIGHT_NAME = "MeteorGlow",
	},
}

return table.freeze(MeteorConfig)
