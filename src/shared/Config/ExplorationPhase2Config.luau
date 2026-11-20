--!strict

-- Exploration phase 2's two sites (docs/specs/exploration-phase-2.md, "The Alien Nest", "The Lava
-- Tube" and "World generation"): POICatalog types `LavaTube` (one per run, level 3) and
-- `AlienNest` (one per run, level 4). Each is hosted by a level's Major formation, which it shares
-- with that formation's existing site, and sits on a graded pad like the other hosted sites. Until
-- an authored `<POIId>_*` Model is installed, POIAssetRegistry builds the placeholder below in code
-- (POIPlaceholderLayout, POIPlaceholderModelFactory). Every number here is a starting value.

-- Colours: the camp-machine palette (assets/models/shield-generator/palette.json) plus the POI V4
-- additions (assets/models/poi-v4/palette.json), as in CrashedProbeConfig. sRGB 0-255.
export type PaletteEntry = { rgb: { number }, material: string }
-- One BasePart of a code-built placeholder, relative to the PlacementRoot (front -Z, +Y up):
-- rotation is CFrame.Angles(x, y, z) in degrees. A Cylinder's axis is its X axis.
export type PartSpec = {
	name: string,
	shape: "Block" | "Cylinder" | "Ball" | "Wedge",
	size: { number },
	position: { number },
	rotationDegrees: { number }?,
	palette: string,
}
export type SocketSpec = { name: string, position: { number }, yawDegrees: number }
-- The supply cache's box at Loot_01 (CACHE_KEEP_OUT in CrashedProbeConfig, the poi-v4 brief's 4.4 x
-- 3.8 studs) plus a clear strip in front of it, from the floor the cache drops onto (its ground ray,
-- CacheCatalog.PLACEMENT) up HEIGHT_STUDS. No collider may enter it, or stop the cache above its
-- socket, so the cache and its prompt stay reachable.
export type KeepOut = {
	WIDTH_STUDS: number,
	DEPTH_STUDS: number,
	FRONT_CLEARANCE_STUDS: number,
	HEIGHT_STUDS: number,
}
export type Placeholder = {
	VARIANT_ID: string,
	-- Footprint X x Z. The graded pad is flat across it.
	FOOTPRINT_SIZE: { number },
	PALETTE: { [string]: PaletteEntry },
	PARTS: { PartSpec },
	COLLIDERS: { PartSpec },
	-- The six standard socket folders plus GameplaySockets.
	SOCKETS: { [string]: { SocketSpec } },
	-- Socket names later steps read; the layout check refuses a placeholder without them.
	REQUIRED_SOCKETS: { [string]: { string } },
	CACHE_KEEP_OUT: KeepOut,
	-- Phone budgets (docs/assets/poi-v4.md: 40 objects, 40 colliders per site): the visible parts
	-- plus the PlacementRoot, Footprint and socket markers count against MAXIMUM_BASE_PARTS; the
	-- invisible colliders against MAXIMUM_COLLIDERS.
	MAXIMUM_BASE_PARTS: number,
	MAXIMUM_COLLIDERS: number,
}

-- Shared palette for both placeholders (grey basalt, the camp's charcoal, crimson for the nest).
local PALETTE: { [string]: PaletteEntry } = {
	Basalt = { rgb = { 74, 72, 70 }, material = "Slate" },
	BasaltLight = { rgb = { 104, 100, 96 }, material = "Slate" },
	Rubble = { rgb = { 92, 86, 80 }, material = "Rock" },
	Charcoal = { rgb = { 59, 63, 66 }, material = "SmoothPlastic" },
	Vent = { rgb = { 91, 242, 250 }, material = "Neon" },
	Resin = { rgb = { 96, 58, 62 }, material = "SmoothPlastic" },
	ResinDark = { rgb = { 64, 38, 44 }, material = "SmoothPlastic" },
	Crimson = { rgb = { 168, 32, 48 }, material = "SmoothPlastic" },
	Egg = { rgb = { 150, 120, 110 }, material = "SmoothPlastic" },
}

local CACHE_KEEP_OUT: KeepOut = {
	WIDTH_STUDS = 4.4,
	DEPTH_STUDS = 3.8,
	FRONT_CLEARANCE_STUDS = 4,
	HEIGHT_STUDS = 5,
}

-- The Lava Tube's walls, floor, roof and mouth (one list, used for both the visible rock and the
-- invisible collision so they always match). Inside: a straight run 10 wide from the mouth at
-- Z = -26 to Z = 8, then an end chamber 18 wide to Z = 28; floor top at Y = 1, roof underside at
-- Y = 11 (10 studs of headroom). A 6-stud flat porch lies in front of the mouth, and the shell
-- stays 2.5 studs inside the footprint, so the graded pad is flat under all of it.
local TUBE_SHELL: { PartSpec } = {
	{ name = "FloorRun", shape = "Block", size = { 13, 1.5, 34 }, position = { 0, 0.25, -9 }, palette = "Basalt" },
	{
		name = "FloorChamber",
		shape = "Block",
		size = { 21, 1.5, 21.5 },
		position = { 0, 0.25, 18.75 },
		palette = "Basalt",
	},
	{ name = "WallRunLeft", shape = "Block", size = { 1.5, 10, 34 }, position = { -5.75, 6, -9 }, palette = "Basalt" },
	{ name = "WallRunRight", shape = "Block", size = { 1.5, 10, 34 }, position = { 5.75, 6, -9 }, palette = "Basalt" },
	{
		name = "ShoulderLeft",
		shape = "Block",
		size = { 4, 10, 1.5 },
		position = { -8.5, 6, 7.25 },
		palette = "Basalt",
	},
	{
		name = "ShoulderRight",
		shape = "Block",
		size = { 4, 10, 1.5 },
		position = { 8.5, 6, 7.25 },
		palette = "Basalt",
	},
	{
		name = "WallChamberLeft",
		shape = "Block",
		size = { 1.5, 10, 23 },
		position = { -9.75, 6, 18 },
		palette = "Basalt",
	},
	{
		name = "WallChamberRight",
		shape = "Block",
		size = { 1.5, 10, 23 },
		position = { 9.75, 6, 18 },
		palette = "Basalt",
	},
	{ name = "EndWall", shape = "Block", size = { 18, 10, 1.5 }, position = { 0, 6, 28.75 }, palette = "Basalt" },
	{
		name = "RoofRun",
		shape = "Block",
		size = { 13, 1.5, 32.5 },
		position = { 0, 11.75, -9.75 },
		palette = "BasaltLight",
	},
	{
		name = "RoofChamber",
		shape = "Block",
		size = { 21, 1.5, 23 },
		position = { 0, 11.75, 18 },
		palette = "BasaltLight",
	},
	-- The mouth: a heavier frame so the entrance reads from a distance (solid, so nobody walks
	-- through a jamb), and a sill that ramps from the porch up to the floor's top across the opening
	-- (the ground sits 0.4-1 stud under it, a ledge on touch controls). A wedge rises toward +Z.
	{
		name = "MouthLintel",
		shape = "Block",
		size = { 15, 2, 2 },
		position = { 0, 12.5, -26.5 },
		palette = "BasaltLight",
	},
	{
		name = "MouthJambLeft",
		shape = "Block",
		size = { 2.4, 11.5, 2 },
		position = { -6.2, 6.25, -26.5 },
		palette = "BasaltLight",
	},
	{
		name = "MouthJambRight",
		shape = "Block",
		size = { 2.4, 11.5, 2 },
		position = { 6.2, 6.25, -26.5 },
		palette = "BasaltLight",
	},
	{ name = "MouthSill", shape = "Wedge", size = { 10, 1.5, 3 }, position = { 0, 0.25, -27.5 }, palette = "Basalt" },
}

local function shellWith(suffix: string, extra: { PartSpec }): { PartSpec }
	local parts: { PartSpec } = {}
	for _, spec in TUBE_SHELL do
		local copy = table.clone(spec)
		copy.name = spec.name .. suffix
		table.insert(parts, copy)
	end
	for _, spec in extra do
		table.insert(parts, spec)
	end
	return parts
end

local function sockets(prefix: string, count: number, positions: { { number } }): { SocketSpec }
	local result: { SocketSpec } = {}
	for index = 1, count do
		table.insert(
			result,
			{ name = `{prefix}_{string.format("%02d", index)}`, position = positions[index], yawDegrees = 0 }
		)
	end
	return result
end

local ExplorationPhase2Config = {
	-- Off until phase 2 is finished (the spec's build order, step 6). This one flag switches both
	-- POICatalog entries (enabled, counts and hosts), POICatalog.MAX_TOTAL (17 -> 19), their tape
	-- exclusions in TapeCatalog, and MapGenerationConfig's versions (generation 17 / asset set 10
	-- on, 16 / 9 off).
	SITES_ENABLED = false,

	LAVA_TUBE = {
		POI_ID = "LavaTube",
		REVEAL_LEVEL = 3,
		-- The level-3 escarpment, which also hosts the second Abandoned Drill Site (the first, with
		-- the drill cave, is on FractureRilleLandmark). Spacing to every other site is the hosted
		-- rule (the larger of the two sites' catalog spacing); the drill sites use 160.
		HOST_FORMATION_ID = "BrokenBasaltEscarpment",
		MINIMUM_SPACING_STUDS = 160,
		MAXIMUM_SLOPE_DEGREES = 12,
		PLACEHOLDER = {
			VARIANT_ID = "Placeholder",
			FOOTPRINT_SIZE = { 26, 64 },
			PALETTE = PALETTE,
			PARTS = shellWith("", {
				-- The air-pocket vent at the far end (LavaTubeSystem; each player's client dims
				-- VentGlow once they have used it).
				{
					name = "VentBase",
					shape = "Block",
					size = { 4, 1, 2 },
					position = { 3, 1.5, 26.5 },
					palette = "Charcoal",
				},
				{
					name = "VentGlow",
					shape = "Block",
					size = { 3, 0.4, 1.2 },
					position = { 3, 2.2, 26.5 },
					palette = "Vent",
				},
				-- Loose rock on the porch.
				{
					name = "PorchRubble",
					shape = "Wedge",
					size = { 2.5, 1.5, 3 },
					position = { -8.5, 0.75, -29 },
					rotationDegrees = { 0, 35, 0 },
					palette = "Rubble",
				},
			}),
			COLLIDERS = shellWith("Collider", {}),
			SOCKETS = {
				Entrances = { { name = "Entrance_01", position = { 0, 1, -28 }, yawDegrees = 180 } },
				EnemySpawns = {},
				-- Faces into the chamber (+X), against the left wall. The cache's ground ray starts
				-- 8 studs above the socket (CacheCatalog.PLACEMENT), under the 11-stud roof.
				LootSpawns = { { name = "Loot_01", position = { -6, 2, 23 }, yawDegrees = -90 } },
				ConsumableSpawns = {},
				AstronautSpawns = {},
				OreRegions = {},
				-- The ore pocket (LavaTubeConfig.ORE_POCKET): Ore_01..03 along the right wall,
				-- Ore_04..06 along the left, each rock on the floor under its socket with its long
				-- side along the wall (yaw 0). Spaced for the Small rocks' colliders (Veridite 4.9 x
				-- 4.2 studs, Bismuth 5.7 x 3.9) clear of the walls, the shoulders, each other and the
				-- cache. AirPocket by the vent.
				GameplaySockets = (function(): { SocketSpec }
					local list = sockets("Ore", 6, {
						{ 6.2, 2, 10.6 },
						{ 6.2, 2, 15.3 },
						{ 6.2, 2, 20 },
						{ -5.9, 2, 10.3 },
						{ -5.9, 2, 14.4 },
						{ -5.9, 2, 18.5 },
					})
					table.insert(list, { name = "AirPocket", position = { 3, 2, 24.5 }, yawDegrees = 0 })
					return list
				end)(),
			},
			REQUIRED_SOCKETS = {
				Entrances = { "Entrance_01" },
				LootSpawns = { "Loot_01" },
				GameplaySockets = { "Ore_01", "Ore_02", "Ore_03", "Ore_04", "Ore_05", "Ore_06", "AirPocket" },
			},
			CACHE_KEEP_OUT = CACHE_KEEP_OUT,
			MAXIMUM_BASE_PARTS = 40,
			MAXIMUM_COLLIDERS = 40,
		} :: Placeholder,
	},

	NEST = {
		POI_ID = "AlienNest",
		REVEAL_LEVEL = 4,
		-- The level-4 central-peak crater, which also hosts the second and fourth Rover Convoy
		-- Wrecks (their 160-stud spacing applies).
		HOST_FORMATION_ID = "HighlandCentralPeakCrater",
		MINIMUM_SPACING_STUDS = 160,
		MAXIMUM_SLOPE_DEGREES = 12,
		PLACEHOLDER = {
			VARIANT_ID = "Placeholder",
			FOOTPRINT_SIZE = { 30, 30 },
			PALETTE = PALETTE,
			-- A low stepped mound with the Core on top (step 4 makes it glow and gives it health).
			PARTS = {
				{
					name = "MoundBase",
					shape = "Cylinder",
					size = { 2, 22, 22 },
					position = { 0, 1, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "Resin",
				},
				{
					name = "MoundMid",
					shape = "Cylinder",
					size = { 2, 15, 15 },
					position = { 0, 3, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "ResinDark",
				},
				{
					name = "MoundTop",
					shape = "Cylinder",
					size = { 1.5, 9, 9 },
					position = { 0, 4.75, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "Resin",
				},
				{ name = "Core", shape = "Ball", size = { 4, 4, 4 }, position = { 0, 7, 0 }, palette = "Crimson" },
				{
					name = "SpineNorth",
					shape = "Wedge",
					size = { 1.5, 4, 3 },
					position = { 0, 4, 6.5 },
					palette = "ResinDark",
				},
				{
					name = "SpineSouth",
					shape = "Wedge",
					size = { 1.5, 4, 3 },
					position = { 0, 4, -6.5 },
					rotationDegrees = { 0, 180, 0 },
					palette = "ResinDark",
				},
				{
					name = "SpineEast",
					shape = "Wedge",
					size = { 1.5, 4, 3 },
					position = { 6.5, 4, 0 },
					rotationDegrees = { 0, 90, 0 },
					palette = "ResinDark",
				},
				{
					name = "SpineWest",
					shape = "Wedge",
					size = { 1.5, 4, 3 },
					position = { -6.5, 4, 0 },
					rotationDegrees = { 0, -90, 0 },
					palette = "ResinDark",
				},
				{
					name = "EggA",
					shape = "Ball",
					size = { 1.6, 1.6, 1.6 },
					position = { 4.5, 4.6, 3 },
					palette = "Egg",
				},
				{
					name = "EggB",
					shape = "Ball",
					size = { 1.4, 1.4, 1.4 },
					position = { -4, 4.5, 3.8 },
					palette = "Egg",
				},
				{
					name = "EggC",
					shape = "Ball",
					size = { 1.5, 1.5, 1.5 },
					position = { -3.6, 4.55, -4.2 },
					palette = "Egg",
				},
			},
			COLLIDERS = {
				{
					name = "MoundBaseCollider",
					shape = "Cylinder",
					size = { 2, 22, 22 },
					position = { 0, 1, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "Resin",
				},
				{
					name = "MoundMidCollider",
					shape = "Cylinder",
					size = { 2, 15, 15 },
					position = { 0, 3, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "Resin",
				},
				{
					name = "MoundTopCollider",
					shape = "Cylinder",
					size = { 1.5, 9, 9 },
					position = { 0, 4.75, 0 },
					rotationDegrees = { 0, 0, 90 },
					palette = "Resin",
				},
				{
					name = "CoreCollider",
					shape = "Ball",
					size = { 4, 4, 4 },
					position = { 0, 7, 0 },
					palette = "Crimson",
				},
			},
			SOCKETS = {
				Entrances = { { name = "Entrance_01", position = { 0, 0.5, -14.5 }, yawDegrees = 180 } },
				EnemySpawns = {},
				-- On the pad in front of the mound, facing out (-Z).
				LootSpawns = { { name = "Loot_01", position = { 0, 1, -13.5 }, yawDegrees = 0 } },
				ConsumableSpawns = {},
				AstronautSpawns = {},
				OreRegions = {},
				GameplaySockets = (function(): { SocketSpec }
					local list: { SocketSpec } = { { name = "Core", position = { 0, 7, 0 }, yawDegrees = 0 } }
					for _, socket in sockets("Guard", 3, { { 13, 0.5, 0 }, { -13, 0.5, 0 }, { 0, 0.5, 13 } }) do
						table.insert(list, socket)
					end
					for _, socket in
						sockets(
							"Drop",
							4,
							{ { 10.5, 0.5, -10.5 }, { -10.5, 0.5, -10.5 }, { 10.5, 0.5, 10.5 }, { -10.5, 0.5, 10.5 } }
						)
					do
						table.insert(list, socket)
					end
					return list
				end)(),
			},
			REQUIRED_SOCKETS = {
				Entrances = { "Entrance_01" },
				LootSpawns = { "Loot_01" },
				GameplaySockets = {
					"Core",
					"Guard_01",
					"Guard_02",
					"Guard_03",
					"Drop_01",
					"Drop_02",
					"Drop_03",
					"Drop_04",
				},
			},
			CACHE_KEEP_OUT = CACHE_KEEP_OUT,
			MAXIMUM_BASE_PARTS = 40,
			MAXIMUM_COLLIDERS = 40,
		} :: Placeholder,
	},
}

return table.freeze(ExplorationPhase2Config)
