--!strict

-- The Crashed Probe (docs/specs/exploration-content.md, phase 1 "Crashed Probe"): a small wreck in
-- the first region, near camp, with one supply cache and no guards. POICatalog defines it as the
-- POI type `CrashedProbe` with placementRule "CampRing"; WorldManifestBuilderV3 places it with
-- CrashedProbePlacement once deposits are fixed and before decor and buried supplies, on natural
-- ground (no graded pad). Every number here is a starting value for playtests.

-- Colours: the camp-machine palette (assets/models/shield-generator/palette.json) plus the POI V4
-- additions (assets/models/poi-v4/palette.json). sRGB 0-255.
export type PaletteEntry = { rgb: { number }, material: string }
-- One BasePart of the code-built placeholder. `position` and `rotationDegrees` are in the frame
-- named by `frame` (the PlacementRoot when nil): rotation is CFrame.Angles(x, y, z) in degrees.
-- A Cylinder's axis is its X axis.
export type PartSpec = {
	name: string,
	shape: "Block" | "Cylinder" | "Ball" | "Wedge",
	size: { number },
	position: { number },
	rotationDegrees: { number }?,
	frame: string?,
	palette: string,
}
export type SocketSpec = { name: string, position: { number }, yawDegrees: number }

local CrashedProbeConfig = {
	POI_ID = "CrashedProbe",
	-- On since 2026-11-18 (Studio, 2026-11-18: 17 sites, versions 16 / 9, CrashedProbe_V3 installed;
	-- docs/systems/MapGenerationSystem.md). This flag switches the site, its cache, the ninth tape,
	-- the Flare's blueprint there and the level-1 Flare recipe together, and MAP_GENERATION's
	-- versions (16 / 9 on, 15 / 8 off).
	ENABLED = true,

	PLACEMENT = {
		REVEAL_LEVEL = 1,
		-- The site's centre lies this far from the generator (the spec: 80-110 studs).
		MINIMUM_DISTANCE_STUDS = 80,
		MAXIMUM_DISTANCE_STUDS = 110,
		-- The footprint circle stays this far inside the level-1 reveal boundary.
		REVEAL_BOUNDARY_MARGIN_STUDS = 6,
		-- The footprint circle stays this far outside First Contact's deployment ring
		-- (RAIDS.FIRST_CONTACT.COMBAT.SPAWN_MAX_DISTANCE_STUDS).
		FIRST_CONTACT_MARGIN_STUDS = 8,
		-- Added to the validator's raid-corridor rule for an ungraded site (footprint + half
		-- width). A preference, like RAID_SPAWN_MARGIN_STUDS.
		ROUTE_MARGIN_STUDS = 2,
		-- Added to the validator's clearance from deposits, protected sockets, decor and other sites.
		RULE_MARGIN_STUDS = 0.25,
		-- Clear of every raid group's landing disc (RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS around the
		-- projected front) at every generator level, by this much.
		RAID_SPAWN_MARGIN_STUDS = 4,
		-- Buried supplies are placed after the Probe and keep their own POI clearance; the
		-- validator re-checks that none ends up closer than this beyond both footprints.
		OUTCROP_CLEARANCE_STUDS = 6,
		-- Clear of the straight walk from the air to the nearest Coal (the bracelet lesson's
		-- target, for every crew size) by this much beyond the footprint. A preference.
		LESSON_PATH_CLEARANCE_STUDS = 6,
		-- A relaxed-pass site within an unused resource socket's clearance stands only if the
		-- six-crew deposit allocation re-run with it in place is unchanged; at most this many such
		-- allocations are run per build (each is a full ResourceAllocator run).
		MAXIMUM_ALLOCATION_CHECKS = 6,
		-- A site this close to that clearance's edge counts as inside it (the allocator measures
		-- with single-precision vectors).
		ALLOCATION_CHECK_EPSILON_STUDS = 0.01,
		-- The lattice's innermost and outermost rings sit this far inside the band, well above
		-- single-precision error at ~110 studs (the validator re-measures with Vector2s).
		RING_EDGE_INSET_STUDS = 0.05,
		-- Candidate lattice over the ring: radial rings x angles (2.5 studs x 2.5 degrees),
		-- visited in a seeded order; a second pass drops the preferences.
		RADIAL_STEPS = 13,
		ANGLE_STEPS = 144,
		-- The cache side faces camp, turned by up to this much (seeded).
		YAW_JITTER_DEGREES = 20,
		-- Candidates that pass the cheap checks (geometry and a gentle footprint) and get the
		-- full terrain sweep (sockets, the ring around it, the walk), at most.
		MAXIMUM_SURFACE_CHECKS = 48,
		-- Walk proof: the straight line from the air's edge to the footprint, sampled this often,
		-- never steeper than RESOURCES.ACCESSIBILITY.MAX_SLOPE_DEGREES.
		WALK_SAMPLE_SPACING_STUDS = 4,
		-- A base-tank player must reach the cache and get back to the air walking, with this
		-- share of OXYGEN.MAX left.
		BASE_TANK_RESERVE_RATIO = 0.5,
		SEED_NAMESPACE = "POI:CrashedProbe:Placement",
	},

	-- The cache's extra loot, on top of the field cache: one Rosalite Fragment (one refined
	-- unit, one Flare) so a crew that finds the Flare blueprint here can craft a Flare on day 1.
	CACHE_ID = "ProbeCache",

	-- Code-built placeholder (CrashedProbeLayout, CrashedProbeModelFactory), used only while no
	-- `CrashedProbe_*` Model is installed in ServerStorage.Assets.POIs. Brief:
	-- docs/assets/crashed-probe.md.
	PLACEHOLDER = {
		VARIANT_ID = "Placeholder",
		-- Footprint X x Z: the wreck's core. Front (the cache side) is -Z. Debris and the scorch
		-- reach a little past it, into the 10-stud apron the prefab contract allows. Square, so
		-- the footprint box reads the same whichever way the site turns.
		FOOTPRINT_SIZE = { 10, 10 },
		PALETTE = {
			Sand = { rgb = { 180, 161, 134 }, material = "SmoothPlastic" },
			Sage = { rgb = { 115, 122, 101 }, material = "SmoothPlastic" },
			Charcoal = { rgb = { 59, 63, 66 }, material = "SmoothPlastic" },
			Orange = { rgb = { 188, 110, 63 }, material = "SmoothPlastic" },
			Yellow = { rgb = { 210, 153, 45 }, material = "SmoothPlastic" },
			Steel = { rgb = { 116, 115, 114 }, material = "Metal" },
			Solar = { rgb = { 31, 43, 72 }, material = "Glass" },
			Cyan = { rgb = { 91, 242, 250 }, material = "Neon" },
			Recess = { rgb = { 9, 9, 8 }, material = "SmoothPlastic" },
			Scorch = { rgb = { 30, 31, 32 }, material = "SmoothPlastic" },
		} :: { [string]: PaletteEntry },
		-- Named frames other parts can be placed in. The body lies nose-down, dug in to +X+Z.
		FRAMES = {
			Body = { position = { 2.6, 1.15, 2.2 }, rotationDegrees = { 0, -30, -12 } },
		},
		PARTS = {
			-- A dark scorch disc on the graded pad.
			{
				name = "Scorch",
				shape = "Cylinder",
				size = { 0.1, 10.4, 10.4 },
				position = { 0.4, 0.05, 0.6 },
				rotationDegrees = { 0, 0, 90 },
				palette = "Scorch",
			},
			{
				name = "Body",
				shape = "Cylinder",
				size = { 5.4, 2.8, 2.8 },
				position = { 0, 0, 0 },
				frame = "Body",
				palette = "Sand",
			},
			{
				name = "BandFront",
				shape = "Cylinder",
				size = { 0.35, 3, 3 },
				position = { 1.5, 0, 0 },
				frame = "Body",
				palette = "Charcoal",
			},
			{
				name = "BandRear",
				shape = "Cylinder",
				size = { 0.35, 3, 3 },
				position = { -1.5, 0, 0 },
				frame = "Body",
				palette = "Charcoal",
			},
			{
				name = "Stripe",
				shape = "Cylinder",
				size = { 0.3, 2.9, 2.9 },
				position = { 0.6, 0, 0 },
				frame = "Body",
				palette = "Orange",
			},
			{
				name = "Nose",
				shape = "Ball",
				size = { 2.5, 2.5, 2.5 },
				position = { 2.7, 0, 0 },
				frame = "Body",
				palette = "Sage",
			},
			{
				name = "Engine",
				shape = "Cylinder",
				size = { 0.9, 1.9, 1.9 },
				position = { -3.1, 0, 0 },
				frame = "Body",
				palette = "Charcoal",
			},
			{
				name = "EngineBell",
				shape = "Cylinder",
				size = { 0.2, 1.3, 1.3 },
				position = { -3.6, 0, 0 },
				frame = "Body",
				palette = "Recess",
			},
			-- A crumpled top panel.
			{
				name = "DentPanel",
				shape = "Wedge",
				size = { 1.8, 0.5, 1.4 },
				position = { -0.4, 1.35, 0.2 },
				rotationDegrees = { 0, 90, 14 },
				frame = "Body",
				palette = "Sand",
			},
			{
				name = "HandleA",
				shape = "Block",
				size = { 0.9, 0.25, 0.25 },
				position = { -0.8, 1.45, -0.6 },
				frame = "Body",
				palette = "Yellow",
			},
			{
				name = "HandleB",
				shape = "Block",
				size = { 0.9, 0.25, 0.25 },
				position = { 0.4, 1.45, -0.6 },
				frame = "Body",
				palette = "Yellow",
			},
			{
				name = "Beacon",
				shape = "Ball",
				size = { 0.45, 0.45, 0.45 },
				position = { -1.1, 1.45, 0.4 },
				frame = "Body",
				palette = "Cyan",
			},
			{
				name = "Antenna",
				shape = "Cylinder",
				size = { 3.4, 0.14, 0.14 },
				position = { -1.9, 2.4, 0.3 },
				rotationDegrees = { 0, 0, 62 },
				frame = "Body",
				palette = "Steel",
			},
			-- Solar panel still on its arm, bent down to the ground on the body's -Z side.
			{
				name = "PanelArmFrame",
				shape = "Block",
				size = { 1.7, 0.16, 3.2 },
				position = { -0.3, -0.35, -2.75 },
				rotationDegrees = { -28, 0, 0 },
				frame = "Body",
				palette = "Charcoal",
			},
			{
				name = "PanelArmCells",
				shape = "Block",
				size = { 1.5, 0.08, 3 },
				position = { -0.3, -0.24, -2.72 },
				rotationDegrees = { -28, 0, 0 },
				frame = "Body",
				palette = "Solar",
			},
			-- The other panel snapped off and lies folded on the ground behind the wreck.
			{
				name = "PanelLooseA",
				shape = "Block",
				size = { 1.6, 0.12, 1.6 },
				position = { -2.6, 0.25, 4 },
				rotationDegrees = { 0, 20, 8 },
				palette = "Solar",
			},
			{
				name = "PanelLooseB",
				shape = "Block",
				size = { 1.6, 0.12, 1.6 },
				position = { -1.15, 0.5, 4.5 },
				rotationDegrees = { 0, 20, -22 },
				palette = "Solar",
			},
			{
				name = "PanelLooseFrame",
				shape = "Block",
				size = { 3.2, 0.14, 0.2 },
				position = { -1.9, 0.18, 3.55 },
				rotationDegrees = { 0, 20, 0 },
				palette = "Charcoal",
			},
			-- The dish, torn off and tipped against its mount.
			{
				name = "DishMount",
				shape = "Block",
				size = { 0.7, 0.9, 0.7 },
				position = { -4.2, 0.45, 1.3 },
				rotationDegrees = { 0, 15, 0 },
				palette = "Charcoal",
			},
			{
				name = "Dish",
				shape = "Cylinder",
				size = { 0.25, 2.8, 2.8 },
				position = { -3.9, 1.35, 1.6 },
				rotationDegrees = { 0, 70, 55 },
				palette = "Steel",
			},
			{
				name = "DishFeed",
				shape = "Cylinder",
				size = { 1.3, 0.18, 0.18 },
				position = { -3.55, 1.75, 1.4 },
				rotationDegrees = { 0, 70, 55 },
				palette = "Steel",
			},
			-- Torn plates thrown out by the impact.
			{
				name = "DebrisA",
				shape = "Block",
				size = { 1.1, 0.25, 0.8 },
				position = { 4.6, 0.12, -2.6 },
				rotationDegrees = { 0, 35, 6 },
				palette = "Sand",
			},
			{
				name = "DebrisB",
				shape = "Block",
				size = { 0.8, 0.2, 0.6 },
				position = { -1.4, 0.1, 5.1 },
				rotationDegrees = { 0, -20, 0 },
				palette = "Charcoal",
			},
			{
				name = "DebrisC",
				shape = "Block",
				size = { 0.7, 0.3, 0.5 },
				position = { 5.3, 0.15, 0.4 },
				rotationDegrees = { 0, 60, 0 },
				palette = "Orange",
			},
			{
				name = "DebrisD",
				shape = "Wedge",
				size = { 0.6, 0.4, 0.9 },
				position = { 1.2, 0.2, -4.6 },
				rotationDegrees = { 0, 110, 0 },
				palette = "Charcoal",
			},
		} :: { PartSpec },
		-- Invisible collision boxes (Collision folder). Nothing collides inside the cache's
		-- keep-out (CACHE_KEEP_OUT) so the cache and its prompt stay reachable.
		COLLIDERS = {
			{
				name = "BodyCollider",
				shape = "Block",
				size = { 5.4, 2.8, 2.8 },
				position = { 0, 0, 0 },
				frame = "Body",
				palette = "Scorch",
			},
			{
				name = "DishCollider",
				shape = "Block",
				size = { 1.4, 2.4, 2.6 },
				position = { -3.9, 1.2, 1.5 },
				rotationDegrees = { 0, 15, 0 },
				palette = "Scorch",
			},
		} :: { PartSpec },
		SOCKETS = {
			Entrances = { { name = "Entrance_01", position = { 0, 0.5, -6 }, yawDegrees = 180 } },
			EnemySpawns = {},
			LootSpawns = { { name = "Loot_01", position = { -3.4, 1, -2.2 }, yawDegrees = 0 } },
			ConsumableSpawns = {},
			AstronautSpawns = {},
			OreRegions = {},
		} :: { [string]: { SocketSpec } },
		-- The supply cache's box at Loot_01 plus this far in front of it (poi-v4 brief: 4.4 x 3.8
		-- and 4 studs) holds no collider.
		CACHE_KEEP_OUT = { WIDTH_STUDS = 4.4, DEPTH_STUDS = 3.8, FRONT_CLEARANCE_STUDS = 4 },
		-- Phone budget for the whole model, markers included.
		MAXIMUM_BASE_PARTS = 40,
	},
}

return table.freeze(CrashedProbeConfig)
