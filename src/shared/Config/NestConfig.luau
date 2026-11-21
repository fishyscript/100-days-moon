--!strict

-- The Alien Nest's fight (docs/specs/exploration-phase-2.md, "The Alien Nest"). The site itself
-- (placement, placeholder model, sockets) is ExplorationPhase2Config.NEST; NestSystem runs the
-- fight from these numbers and NestRules holds its pure decisions. Exposed as GameConfig.NEST.
-- Nothing here runs without a Nest in the world (ExplorationPhase2Config.SITES_ENABLED).

local NestConfig = {
	-- The target at the Core socket: GameConfig.ENEMIES.NestCore, an inert enemy (no movement, no
	-- attack, no kill rewards, outside ENEMIES.GLOBAL_LIVING_CAP).
	CORE_ENEMY_TYPE = "NestCore",
	CORE_HEALTH = 300,
	-- The dead core's body stays this long before it's hidden: NestCoreDestroy's ImpactTime, so its
	-- glow implodes into the orb before the burst instead of over an empty cup. Under
	-- ENEMIES.OBJECTIVE_CORPSE_SECONDS, when EnemySystem removes the body.
	CORE_HIDE_DELAY_SECONDS = 0.25,
	-- The core's damage looks (docs/assets/nest-core.md, "Damage stages"): swap-source Models in
	-- ServerStorage.Assets.Enemies.<FOLDER>, each with a PIVOT_NAME part where the template's root
	-- falls. The authored template is the full-health look; the core takes a stage's look once its
	-- health is at or below that fraction of its max. Highest fraction first.
	CORE_STAGES = {
		FOLDER = "NestCoreStages",
		PIVOT_NAME = "Pivot",
		STAGES = {
			{ model = "Stage2", atOrBelowHealthFraction = 2 / 3 },
			{ model = "Stage3", atOrBelowHealthFraction = 1 / 3 },
		},
	},
	-- Every Nest enemy's EnemySourceId is "<prefix>/<POIInstanceId>".
	SOURCE_ID_PREFIX = "Nest",
	-- How often NestSystem checks activation, the guards' wake and spawn retries.
	SCAN_SECONDS = 0.25,

	-- Sockets in the site model's Sockets.GameplaySockets folder (ExplorationPhase2Config.NEST).
	SOCKETS = {
		FOLDER = "GameplaySockets",
		CORE = "Core",
		-- Two Burrowers wait buried here; the Rifle Alien stands at the third.
		BURROWER_GUARDS = { "Guard_01", "Guard_02" },
		RIFLE_GUARD = "Guard_03",
		-- Reinforcements land at these in turn.
		DROPS = { "Drop_01", "Drop_02", "Drop_03", "Drop_04" },
	},

	-- The buried guards wake when a living run player comes this close to the core (3D distance).
	WAKE_RADIUS_STUDS = 18,
	-- Each hit a player lands on the core sets every living Nest alien on that player for this
	-- long, past their posts (EnemySystem.Provoke); a guard or reinforcement that comes up during it
	-- joins in. Each hit starts it again, so a rifle can't take the core from beyond their reach.
	CORE_HIT_CHASE_SECONDS = 8,
	RIFLE_GUARD_TYPE = "RifleAlien",

	-- Where the Rifle guard and the reinforcements appear: LIFT_STUDS over the ground found under
	-- their socket (a ray from PROBE_UP_STUDS above it to PROBE_DOWN_STUDS below). The sockets sit
	-- about half a stud over the floor and a fighter's root stands up to 3.91 studs over its feet
	-- (the Rifle Alien), so spawning at the socket buried their legs.
	SPAWN = {
		LIFT_STUDS = 4.5,
		PROBE_UP_STUDS = 3,
		PROBE_DOWN_STUDS = 20,
	},

	-- Nest aliens alive at once (the guards and reinforcements, not the core): the Nest's own share
	-- of ENEMIES.GLOBAL_LIVING_CAP.
	BUDGET = 4,

	REINFORCEMENTS = {
		-- Each Nest alien killed calls in one more, landing this long after the kill.
		DELAY_SECONDS = 2.5,
		-- At most BASE_TOTAL + PER_EXTRA_PLAYER for each run participant after the first land.
		BASE_TOTAL = 6,
		PER_EXTRA_PLAYER = 2,
		-- Types come from the current day's recurring raid tier, without these (Sappers only go for
		-- the generator).
		EXCLUDED_TYPES = { "SapperAlien" },
		-- Used only if a tier ever has nothing left after the exclusions.
		FALLBACK_TYPE = "SwordAlien",
		-- A landing that finds the Nest's budget or the global cap full tries again this much later.
		RETRY_SECONDS = 1,
	},

	-- When the core dies, the next recurring raid uses the tier this many steps lower (never below
	-- the first recurring tier, Scouts), once.
	RAID_RELIEF_TIERS = 1,
	-- To every run participant through the field-notice path (FieldNotice).
	NOTICE_TEXT = "Nest destroyed. The ground goes quiet, and the next raid will be lighter.",

	-- A reinforcement's landing outside raids (NestArrival -> RaidPresentationController): the
	-- RaidLanding effect and its sound at the drop socket, with no camera kick.
	ARRIVAL = {
		POSITION_ATTRIBUTE = "NestArrivalPosition",
		AT_ATTRIBUTE = "NestArrivalAt",
		FACING_ATTRIBUTE = "NestArrivalFacing",
		REVISION_ATTRIBUTE = "NestArrivalRevision",
		-- The effect is published this long before the alien appears (RaidLanding's ImpactTime is
		-- 1.18 s, so the whole fall plays). Must not exceed REINFORCEMENTS.DELAY_SECONDS.
		LEAD_SECONDS = 1.5,
		-- Landings at least this far apart, so two from one moment both reach the clients.
		MIN_GAP_SECONDS = 0.5,
		-- The raid lighting sweep plays only for a player whose character is this close.
		LIGHTING_RADIUS_STUDS = 40,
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

return deepFreeze(NestConfig)
