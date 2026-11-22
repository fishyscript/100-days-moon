--!strict

-- Signal Beacon (docs/specs/exploration-content.md, phase 1 "Signal Beacon"). Server:
-- SignalBeaconSystem. Rules and config validation: Shared.Modules.SignalBeaconRules. Effects:
-- SignalBeaconController. Art contract: docs/assets/signal-beacon.md. Every number here is a
-- starting value for playtests; the damage reasoning is in docs/systems/SignalBeaconSystem.md.

export type PaletteEntry = { rgb: { number }, material: string }
-- One placeholder part, in the mast's local frame (Y up, front -Z, origin at the base centre on
-- the ground). `rotation` is degrees applied as CFrame.fromEulerAnglesYXZ.
export type PartSpec = {
	name: string,
	shape: "Block" | "Cylinder" | "Ball",
	size: { number },
	position: { number },
	rotation: { number }?,
	palette: string,
	attributes: { [string]: any }?,
	-- A disabled PointLight named MODEL.LIGHT_NAME (the TopLight only).
	light: boolean?,
}
export type AttachmentSpec = { name: string, part: string, position: { number } }
export type SpawnSpec = { enemyType: string, delaySeconds: number, firstOffset: number }

local SignalBeaconConfig = {
	-- The site type that gets a mast (one per site), and where the mast stands in that site's
	-- PlacementRoot frame: open ground behind the lander's court, clear of its geometry (Roblox
	-- local studs; the installed lander's footprint is 82 x 62). Yaw 0: the mast's front (-Z, the
	-- prompt face) faces the court.
	HOST_POI_ID = "CrashedCargoLander",
	MAST_LOCAL_OFFSET = Vector3.new(-4, 0, 25),
	MAST_LOCAL_YAW_DEGREES = 0,
	-- Ground raycasts for the mast, the attackers and the supply pod start this far up and reach
	-- this far down.
	GROUND_RAY_UP_STUDS = 40,
	GROUND_RAY_DOWN_STUDS = 120,

	PROMPT = {
		ACTION_TEXT = "Switch On",
		OBJECT_TEXT = "Signal Beacon",
		HOLD_SECONDS = 1,
		MAX_DISTANCE_STUDS = 10,
		-- The server accepts a trigger up to MAX + PADDING from the prompt anchor.
		DISTANCE_PADDING_STUDS = 4,
		TRIGGER_COOLDOWN_SECONDS = 0.5,
		KEYBOARD_KEY = Enum.KeyCode.E,
		GAMEPAD_KEY = Enum.KeyCode.ButtonX,
	},

	HOLD = {
		SECONDS = 45,
		-- Progress counts only while a living crew member is this close to the mast (horizontal),
		-- and no more than HEIGHT_TOLERANCE above or below its base.
		RING_RADIUS_STUDS = 30,
		RING_HEIGHT_TOLERANCE_STUDS = 20,
		-- With nobody in the ring for longer than this, the beacon is lost ("LeftRing").
		GRACE_SECONDS = 3,
		-- The server's hold step. Not per frame.
		TICK_SECONDS = 0.25,
		-- A step longer than this (a stalled scheduler) counts as this long, so a hitch can't hand
		-- out seconds of progress or drain at once.
		MAX_STEP_SECONDS = 1,
		-- After a loss the mast can be switched on again this much later.
		-- Whole seconds (the notice prints it with %d), like SECONDS.
		COOLDOWN_SECONDS = 60,
	},

	MAST = {
		MAX_HEALTH = 300,
		-- Health a melee strike removes, by enemy type. SwordAlien strikes every ~1.6 s
		-- (ENEMIES.SwordAlien.attackCooldownSeconds), so two unattended ones remove 15 a second
		-- and destroy a full mast in 20 s.
		STRIKE_DAMAGE = { SwordAlien = 12 } :: { [string]: number },
		-- Health drained per second by each latched alien, by enemy type: a Sapper alone empties a
		-- full mast in 30 s.
		DRAIN_PER_SECOND = { SapperAlien = 10 } :: { [string]: number },
		-- Horizontal radius of the mast's body for alien reach: about half the base collider of
		-- both the installed mast (1.6 x 1.8) and the placeholder (2.6 x 2.6).
		HIT_RADIUS_STUDS = 1.5,
	},

	ATTACKERS = {
		-- The beacon's own living-enemy budget, so raids and POI guards are never short:
		-- RAIDS.GLOBAL_LIVING_ENEMY_CAP + MAP_GENERATION.CONTENT.MAX_LIVING_POI_ENEMIES + this, plus
		-- BURROWER.BUDGET and NEST.BUDGET, must not exceed ENEMIES.GLOBAL_LIVING_CAP
		-- (12 + 4 + 3 + 2 + 4 = 25).
		ENEMY_BUDGET = 3,
		-- One attempt's attackers, in spawn order: seconds after switch-on, and the offset each one
		-- tries first. The spec's "Scythes" are the game's Sword Aliens. Staggered so the Sapper
		-- arrives while the crew is busy with the first two.
		SPAWNS = {
			{ enemyType = "SwordAlien", delaySeconds = 2, firstOffset = 1 },
			{ enemyType = "SwordAlien", delaySeconds = 2, firstOffset = 2 },
			{ enemyType = "SapperAlien", delaySeconds = 12, firstOffset = 3 },
		} :: { SpawnSpec },
		-- Spawn points in the mast's local frame, 40-50 studs out on the far side from the lander
		-- (+Z) and its flanks. A blocked or unusable point (no terrain under it, too steep, something
		-- in the way) falls through to the next one in the list.
		OFFSETS = {
			Vector3.new(0, 0, 45),
			Vector3.new(-35, 0, 30),
			Vector3.new(35, 0, 30),
			Vector3.new(-20, 0, 42),
			Vector3.new(20, 0, 42),
			Vector3.new(-45, 0, 5),
			Vector3.new(45, 0, 5),
		} :: { Vector3 },
		-- A Sword Alien turns on an unprovoked crew member within the aggro radius of it (one who
		-- hits it always, for ENEMIES.DAMAGE_AGGRO_SECONDS), and keeps chasing them within the leash.
		-- Either way the player must be within the anchor radius of the mast, so it never follows
		-- anyone away from the mast; past it, it goes back to the mast. The Sapper never targets
		-- players. Confirmed by the human (chat, 2026-11-18).
		-- * Aggro 10: a Sword Alien striking the mast stands up to MAST.HIT_RADIUS_STUDS + its reach
		--   (1.5 + 5.25) from the axis, so a crew member hugging the far side (HIT_RADIUS +
		--   PLAYER_HALF_WIDTH_STUDS from the axis) is 9.25 studs away. Validated.
		-- * Leash 14: 4 more, so the target doesn't flip at the edge.
		-- * Anchor 30: the ring. It must also fit inside each attacker's spawn leash from its spawn
		--   point, or strikes on that player would fail: the farthest offset is 46.5 studs, so with
		--   the 4-stud lift a player at the anchor's edge is at most about 76.6 studs (3D) from the
		--   spawn point, against ENEMIES.<type>.leashRadius 100. Validated.
		PLAYER_AGGRO_RADIUS_STUDS = 10,
		PLAYER_LEASH_RADIUS_STUDS = 14,
		PLAYER_ANCHOR_RADIUS_STUDS = 30,
		-- Half a character's width, for the far-side check above.
		PLAYER_HALF_WIDTH_STUDS = 1,
		-- The rig is placed this far above the ground hit and drops onto it.
		SPAWN_LIFT_STUDS = 4,
		MIN_GROUND_NORMAL_Y = 0.6,
		-- A box this size standing on the ground at the point must hold no colliding part.
		CLEARANCE_SIZE = Vector3.new(4, 6, 4),
		-- Clearance boxes (attackers and pods) start this far above the ground hit, so the ground
		-- itself never counts as in the way.
		CLEARANCE_LIFT_STUDS = 0.25,
	},

	REWARD = {
		-- RunCurrencySystem.AwardParty on success. 30 until the economy rebalance
		-- (docs/specs/economy-rebalance.md, approved 2026-11-22).
		COINS = 15,
		-- A change from the spec ("for the rest of the run"), confirmed by the human (chat,
		-- 2026-11-18): the beam over a marked site goes out once the crew has visited it, so beams
		-- don't pile up on sites already found.
		CLEAR_BEAM_ON_VISIT = true,
	},

	-- A finished beacon's air zone (docs/specs/beacon-oxygen-zone.md, approved 2026-11-22): the
	-- server refills oxygen inside it for the rest of the run (Oxygen.SetAirZone), with the
	-- generator on or off. Same circle as the hold ring the crew defended; never adds to the dome.
	AIR_ZONE = {
		RADIUS_STUDS = 30,
		HEIGHT_TOLERANCE_STUDS = 20,
		-- Empty to full at any tank size; the dome's rate (OXYGEN.REFILL_SECONDS).
		REFILL_SECONDS = 3,
		-- The column's origin above the mast base when the model has no BeamOrigin attachment (the
		-- installed mast's is 16.9 studs up).
		FALLBACK_BEAM_HEIGHT_STUDS = 16.9,
		-- Oxygen's zone id is this plus the site id.
		ZONE_ID_PREFIX = "Beacon:",
	},

	-- One supply pod per success, at the next recorded day change, through LootCacheSystem
	-- (CacheCatalog.DEFINITIONS.SupplyPod) on the supply cache model.
	POD = {
		CACHE_ID = "SupplyPod",
		-- Deterministic camp spots around the generator: each radius in turn, at ANGLE_STEPS evenly
		-- spaced bearings starting at START_ANGLE_DEGREES plus ANGLE_STAGGER_DEGREES per pod landed.
		RADII_STUDS = { 20, 16, 24 },
		ANGLE_STEPS = 12,
		START_ANGLE_DEGREES = 0,
		ANGLE_STAGGER_DEGREES = 47,
		-- Kept this far beyond the generator collider's half-width (GENERATOR.COLLISION).
		GENERATOR_MARGIN_STUDS = 3,
		-- A box this size on the ground at the spot must hold no colliding part (players included).
		CLEARANCE_SIZE = Vector3.new(6, 5, 6),
		MIN_GROUND_NORMAL_Y = 0.7,
		-- Clients see the streak this long before the pod appears.
		FALL_SECONDS = 1.5,
		-- The landing waits for the day banner and any cinematic, retrying this often, up to MAX.
		WAIT_RETRY_SECONDS = 0.5,
		MAX_WAIT_SECONDS = 20,
		-- A spot taken during the fall (a player walked in) picks a new spot, at most this many
		-- times; then the pod waits for the next day change.
		MAX_RELANDS = 3,
		-- Between pods when several are owed.
		SPACING_SECONDS = 1,
		-- On the pod's cache Root: Workspace:GetServerTimeNow() it landed.
		LANDED_AT_ATTRIBUTE = "SupplyPodLandedAt",
		CONTEXT_PREFIX = "SupplyPod_",
		SOCKET_NAME = "SupplyPod",
	},

	-- Server notices, upper case (the client shows them in notice case). They go to each crew
	-- member as player attributes, text and kind then a bumped revision, under their own notice key.
	NOTICE = {
		TEXT_ATTRIBUTE_NAME = "BeaconNoticeText",
		KIND_ATTRIBUTE_NAME = "BeaconNoticeKind",
		REVISION_ATTRIBUTE_NAME = "BeaconNoticeRevision",
	},
	TEXT = {
		-- Arg: HOLD.SECONDS.
		SWITCHED_ON = "BEACON ON: STAY NEAR IT FOR %d SECONDS",
		-- Arg: this player's share of REWARD.COINS.
		-- The pod announces itself when it lands (POD_LANDED), so these name the air instead
		-- (docs/specs/beacon-oxygen-zone.md).
		SIGNAL_SENT = "SIGNAL SENT: AIR ON HERE. A SITE IS MARKED. +%d COINS",
		NO_SITE = "SIGNAL SENT: AIR ON HERE. +%d COINS",
		-- Arg: HOLD.COOLDOWN_SECONDS.
		LOST = "BEACON LOST: TRY AGAIN IN %d SECONDS",
		POD_LANDED = "SUPPLY POD LANDED AT CAMP",
	},

	-- Replicated state under Workspace.Runtime.<FOLDER_NAME>: the masts (Models, atomic
	-- streaming), one Folder per marked site and one per incoming supply pod.
	STATE = {
		FOLDER_NAME = "SignalBeacons",
		OWNED_ATTRIBUTE = "SignalBeaconOwned",
		MAST_PREFIX = "Mast_",
		MARK_PREFIX = "Mark_",
		POD_PREFIX = "Pod_",
		-- A finished beacon's air zone, for the client's column and ring.
		AIR_PREFIX = "Air_",
		-- On each mast Model.
		STATE_ATTRIBUTE = "BeaconState",
		PROGRESS_ATTRIBUTE = "BeaconProgress",
		HEALTH_ATTRIBUTE = "BeaconHealth",
		MAX_HEALTH_ATTRIBUTE = "BeaconMaxHealth",
		COOLDOWN_ENDS_AT_ATTRIBUTE = "BeaconCooldownEndsAt",
		SITE_ATTRIBUTE = "BeaconSiteId",
		RING_RADIUS_ATTRIBUTE = "BeaconRingRadius",
		-- Replicated progress moves in steps of this (0..1), so a tick that changes nothing sends
		-- nothing.
		PROGRESS_STEP = 0.01,
		-- On mark and pod Folders.
		POSITION_ATTRIBUTE = "Position",
		SITE_ID_ATTRIBUTE = "SiteId",
		LAND_AT_ATTRIBUTE = "LandAt",
		-- A pod's flat unit direction (toward the generator), for the landing effect's facing.
		FACING_ATTRIBUTE = "Facing",
		-- On air Folders, beside Position (the zone centre on the ground) and SiteId.
		BEAM_ORIGIN_ATTRIBUTE = "BeamOrigin",
		RADIUS_ATTRIBUTE = "Radius",
		-- Server time the zone opened: a client seeing it within PRESENTATION.AIR_COLUMN's delay
		-- waits for the success burst to peak before showing the column.
		OPENED_AT_ATTRIBUTE = "OpenedAt",
		-- A pod's Folder is removed this long after it lands.
		POD_CLEANUP_SECONDS = 4,
		-- On the state folder, for Studio checks.
		STATUS_ATTRIBUTE = "Status",
		ACTIVE_SITE_ATTRIBUTE = "ActiveSite",
		COMPLETED_ATTRIBUTE = "Completed",
		PENDING_PODS_ATTRIBUTE = "PendingPods",
		MAST_COUNT_ATTRIBUTE = "MastCount",
		LAST_REASON_ATTRIBUTE = "LastReason",
		AIR_ZONES_ATTRIBUTE = "AirZones",
	},

	-- The mast model contract (docs/assets/signal-beacon.md). An installed template always wins;
	-- an invalid one warns once and the placeholder below is used. Attachments are found anywhere
	-- in the model (the installed mast keeps all four under Root; the placeholder puts them in its
	-- parts).
	MODEL = {
		TEMPLATE_FOLDER_NAME = "Props",
		TEMPLATE_NAME = "SignalBeacon",
		ROOT_NAME = "Root",
		COLLISION_FOLDER_NAME = "Collision",
		VISUALS_FOLDER_NAME = "Visuals",
		CHARGE_PREFIX = "Charge_",
		CHARGE_INDEX_ATTRIBUTE = "ChargeIndex",
		CHARGE_COUNT = 6,
		TOP_LIGHT_NAME = "TopLight",
		LIGHT_NAME = "BeaconLight",
		LIGHT_RANGE_STUDS = 16,
		ANIM_GROUP_ATTRIBUTE = "AnimGroup",
		DISH_GROUP_NAME = "Dish",
		DISH_PIVOT_NAME = "DishPivot",
		PROMPT_ANCHOR_NAME = "PromptAnchor",
		HEALTH_ANCHOR_NAME = "HealthAnchor",
		BEAM_ORIGIN_NAME = "BeamOrigin",
		-- The brief's size: 16-18 studs tall, at most 30 parts in the placeholder.
		MIN_HEIGHT_STUDS = 16,
		MAX_HEIGHT_STUDS = 18,
		MAX_PLACEHOLDER_PARTS = 30,
	},

	-- Studio debug hook `StartBeacon`: where the player is stood, in the mast frame (in front of
	-- the prompt face, inside the ring), and how far above the ground.
	STUDIO = {
		STAND_OFFSET = Vector3.new(0, 0, -8),
		STAND_LIFT_STUDS = 3,
	},

	-- The code-built mast used while no template is installed: plain Parts in the camp-machine
	-- palette (assets/models/poi-v4/palette.json), 26 parts with Root and colliders, 17.95 studs tall.
	PLACEHOLDER = {
		-- Thinner pieces cast no shadow; it only costs draw time on a phone.
		SHADOW_MINIMUM_STUDS = 0.3,
		PALETTE = {
			Sand = { rgb = { 180, 161, 134 }, material = "SmoothPlastic" },
			Sage = { rgb = { 115, 122, 101 }, material = "SmoothPlastic" },
			Charcoal = { rgb = { 59, 63, 66 }, material = "SmoothPlastic" },
			Orange = { rgb = { 188, 110, 63 }, material = "SmoothPlastic" },
			Yellow = { rgb = { 210, 153, 45 }, material = "SmoothPlastic" },
			Steel = { rgb = { 116, 115, 114 }, material = "Metal" },
		} :: { [string]: PaletteEntry },
		PARTS = {
			-- Three splayed feet (back, front-left, front-right) with buried pads.
			{
				name = "Foot_1",
				shape = "Block",
				size = { 0.6, 0.5, 2.2 },
				position = { 0, 0.75, 1.9 },
				rotation = { 15, 0, 0 },
				palette = "Sage",
			},
			{
				name = "Foot_2",
				shape = "Block",
				size = { 0.6, 0.5, 2.2 },
				position = { -1.645, 0.75, -0.95 },
				rotation = { 15, -120, 0 },
				palette = "Sage",
			},
			{
				name = "Foot_3",
				shape = "Block",
				size = { 0.6, 0.5, 2.2 },
				position = { 1.645, 0.75, -0.95 },
				rotation = { 15, 120, 0 },
				palette = "Sage",
			},
			{
				name = "Pad_1",
				shape = "Block",
				size = { 0.9, 0.4, 0.9 },
				position = { 0, 0.1, 2.55 },
				palette = "Charcoal",
			},
			{
				name = "Pad_2",
				shape = "Block",
				size = { 0.9, 0.4, 0.9 },
				position = { -2.208, 0.1, -1.275 },
				palette = "Charcoal",
			},
			{
				name = "Pad_3",
				shape = "Block",
				size = { 0.9, 0.4, 0.9 },
				position = { 2.208, 0.1, -1.275 },
				palette = "Charcoal",
			},
			-- Control box at the base; its front (-Z) is the prompt face with the yellow handle.
			{
				name = "ControlBox",
				shape = "Block",
				size = { 2.4, 3, 2.4 },
				position = { 0, 1.5, 0 },
				palette = "Sand",
			},
			{
				name = "Handle",
				shape = "Block",
				size = { 1.2, 0.25, 0.3 },
				position = { 0, 2.1, -1.35 },
				palette = "Yellow",
			},
			{
				name = "Stripe",
				shape = "Block",
				size = { 2.45, 0.3, 2.45 },
				position = { 0, 2.7, 0 },
				palette = "Orange",
			},
			-- The mast, with collars at both ends and the charge column up its front.
			{
				name = "Column",
				shape = "Cylinder",
				size = { 13, 0.8, 0.8 },
				position = { 0, 9.5, 0 },
				rotation = { 0, 0, 90 },
				palette = "Steel",
			},
			{
				name = "CollarLow",
				shape = "Cylinder",
				size = { 0.35, 1.1, 1.1 },
				position = { 0, 3.3, 0 },
				rotation = { 0, 0, 90 },
				palette = "Orange",
			},
			{
				name = "CollarHigh",
				shape = "Cylinder",
				size = { 0.35, 1.1, 1.1 },
				position = { 0, 15.6, 0 },
				rotation = { 0, 0, 90 },
				palette = "Orange",
			},
			{
				name = "Charge_1",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 4.6, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 1 },
			},
			{
				name = "Charge_2",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 6.45, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 2 },
			},
			{
				name = "Charge_3",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 8.3, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 3 },
			},
			{
				name = "Charge_4",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 10.15, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 4 },
			},
			{
				name = "Charge_5",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 12, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 5 },
			},
			{
				name = "Charge_6",
				shape = "Block",
				size = { 0.5, 1.1, 0.22 },
				position = { 0, 13.85, -0.45 },
				palette = "Charcoal",
				attributes = { ChargeIndex = 6 },
			},
			-- Head, the turning dish and the emitter light on its antenna.
			{ name = "Head", shape = "Block", size = { 1.4, 0.7, 1.4 }, position = { 0, 16.35, 0 }, palette = "Sage" },
			{
				name = "DishArm",
				shape = "Block",
				size = { 0.25, 0.5, 0.6 },
				position = { 0, 16.85, 0.85 },
				palette = "Charcoal",
				attributes = { AnimGroup = "Dish" },
			},
			{
				name = "DishBowl",
				shape = "Cylinder",
				size = { 0.25, 2.6, 2.6 },
				position = { 0, 17, 1.1 },
				rotation = { 35, 0, 90 },
				palette = "Steel",
				attributes = { AnimGroup = "Dish" },
			},
			{
				name = "Antenna",
				shape = "Cylinder",
				size = { 0.7, 0.18, 0.18 },
				position = { 0, 17.05, 0 },
				rotation = { 0, 0, 90 },
				palette = "Steel",
			},
			{
				name = "TopLight",
				shape = "Ball",
				size = { 0.7, 0.7, 0.7 },
				position = { 0, 17.6, 0 },
				palette = "Charcoal",
				light = true,
			},
		} :: { PartSpec },
		-- Invisible boxes the aliens strike and players bump into: the base and the mast column.
		COLLIDERS = {
			{
				name = "BaseCollider",
				shape = "Block",
				size = { 2.6, 3.2, 2.6 },
				position = { 0, 1.6, 0 },
				palette = "Charcoal",
			},
			{
				name = "ColumnCollider",
				shape = "Block",
				size = { 1, 14, 1 },
				position = { 0, 10, 0 },
				palette = "Charcoal",
			},
		} :: { PartSpec },
		-- Positions are in the mast frame; the factory converts them to the part's frame.
		ATTACHMENTS = {
			{ name = "PromptAnchor", part = "ControlBox", position = { 0, 2.4, -1.25 } },
			{ name = "HealthAnchor", part = "TopLight", position = { 0, 19, 0 } },
			{ name = "BeamOrigin", part = "TopLight", position = { 0, 17.6, 0 } },
			{ name = "DishPivot", part = "Head", position = { 0, 16.7, 0 } },
		} :: { AttachmentSpec },
	},

	-- Client presentation (SignalBeaconController).
	PRESENTATION = {
		-- A charge segment or the top light, lit.
		LIT_COLOR = Color3.fromRGB(91, 242, 250),
		LIT_MATERIAL = Enum.Material.Neon,
		-- One full turn of the dish while the beacon charges.
		DISH_TURN_SECONDS = 4,
		-- The hold ring on the ground while Active: the meteor ring texture
		-- (MeteorConfig.PRESENTATION.RING_TEXTURE) tinted RING_COLOR, or a Neon disc without it.
		RING_COLOR = Color3.fromRGB(91, 242, 250),
		RING_DECAL_TRANSPARENCY = 0.2,
		RING_DISC_TRANSPARENCY = 0.8,
		RING_THICKNESS_STUDS = 0.15,
		RING_LIFT_STUDS = 0.12,
		-- A finished beacon's air ring: the same ring for the rest of the run, fainter, so it reads as
		-- the air's edge rather than a hold in progress.
		AIR_RING_DECAL_TRANSPARENCY = 0.6,
		AIR_RING_DISC_TRANSPARENCY = 0.9,
		-- The light column rising from a finished beacon's tip (VFX.AIR_COLUMN). It appears this long
		-- into BeaconComplete when the success is seen live, at once otherwise.
		AIR_COLUMN = {
			APPEAR_DELAY_SECONDS = 1,
			-- Fallback column without the template: a thin semi-transparent Neon cylinder.
			FALLBACK_HEIGHT_STUDS = 150,
			FALLBACK_WIDTH_STUDS = 1.5,
			FALLBACK_TRANSPARENCY = 0.6,
		},
		-- Client-only parent for the ring, site beams and fallback effects.
		CLIENT_FOLDER_NAME = "SignalBeaconFX",
		-- The mast's health bar (WorldHealthBar) while Active; during the cooldown the same bar
		-- fills back up under COOLDOWN_LABEL.
		HEALTH_BAR_NAME = "SignalBeaconHealthBar",
		HEALTH_LABEL = "SIGNAL BEACON",
		-- Arg: whole seconds left.
		COOLDOWN_LABEL = "RECHARGING %d",
		HEALTH_BAR_MAX_DISTANCE_STUDS = 120,
		-- The hit cue plays at most this often.
		HIT_SOUND_MIN_INTERVAL_SECONDS = 0.35,
		-- The charge loop's pitch from the start of the hold to the end.
		CHARGE_PITCH_START = 0.85,
		CHARGE_PITCH_END = 1.35,
		LOOP_FADE_SECONDS = 0.4,
		LOOP_ROLL_OFF_MIN_STUDS = 10,
		LOOP_ROLL_OFF_MAX_STUDS = 160,
		-- SoundCueConfig cues and loop.
		CUES = {
			ACTIVATE = "beacon_activate",
			HIT = "beacon_hit",
			FAIL = "beacon_fail",
			COMPLETE = "beacon_complete",
			POD_LAND = "supply_pod_land",
			CHARGE_LOOP = "beacon_charge",
		},
		-- ReplicatedStorage.Shared.Assets.VFX templates (docs/assets/signal-beacon.md, section 3).
		VFX = {
			ACTIVATE = "BeaconActivate",
			COMPLETE = "BeaconComplete",
			FAIL = "BeaconFail",
			POD_LANDING = "SupplyPodLanding",
			SITE_BEAM = "SiteBeam",
			-- Persistent, like SiteBeam: kept until its air Folder goes.
			AIR_COLUMN = "BeaconAirColumn",
		},
		-- The pod landing template's attribute: seconds from the play to its impact (0.6 on the
		-- installed SupplyPodLanding). It starts at the landing time minus this, like RaidLanding
		-- (RaidPresentationController); a template without it plays at the landing.
		IMPACT_TIME_ATTRIBUTE = "ImpactTime",
		-- Fallback flash for a missing switch-on, success or failure template.
		FLASH_GOOD_COLOR = Color3.fromRGB(91, 242, 250),
		FLASH_BAD_COLOR = Color3.fromRGB(255, 170, 60),
		FLASH_START_STUDS = 1,
		FLASH_END_STUDS = 8,
		FLASH_SECONDS = 0.45,
		FLASH_START_TRANSPARENCY = 0.2,
		-- Fallback site beam: a semi-transparent Neon column with no collision, query, touch or
		-- shadow.
		BEAM_HEIGHT_STUDS = 250,
		BEAM_WIDTH_STUDS = 3,
		BEAM_COLOR = Color3.fromRGB(91, 242, 250),
		BEAM_TRANSPARENCY = 0.55,
		-- Fallback pod streak: a Neon block falling from this high over POD.FALL_SECONDS.
		POD_STREAK_HEIGHT_STUDS = 80,
		POD_STREAK_SIZE = Vector3.new(1.2, 6, 1.2),
		POD_STREAK_COLOR = Color3.fromRGB(255, 214, 150),
		POD_STREAK_TRANSPARENCY = 0.15,
		-- Client-built effect parts are removed this long after their tween ends.
		EFFECT_CLEANUP_PADDING_SECONDS = 0.1,
		-- A pod whose landing is this far past is not drawn (late join).
		LATE_TOLERANCE_SECONDS = 0.5,
	},
}

return table.freeze(SignalBeaconConfig)
