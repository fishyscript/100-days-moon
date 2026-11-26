--!strict

-- Fog of war chunks (docs/specs/day-night-fog-chunks.md): a 64-stud grid centred on the
-- generator covering the level-5 exploration area. The server reveals the chunk each living
-- participant enters plus its 8 neighbours, for the whole team; clients draw soft fog blocks over
-- unrevealed chunks near revealed space. First guesses for the human's look review.

local FogOfWarConfig = {
	ENABLED = true,
	SYSTEM_PRIORITY = 55,
	CONTROLLER_PRIORITY = 72,
	GAME_MAP_NAME = "GameMap",
	GENERATOR_MARKER_NAME = "GeneratorMarker",
	MARKER_WAIT_SECONDS = 20,

	-- "Fog chunks", kept apart from the 128-stud terrain-writer chunks.
	CHUNK_STUDS = 64,
	-- The grid covers this generator level's exploration radius (WorldGeometry.GetRevealRadius).
	COVER_LEVEL = 5,
	-- Chunks touching the circle of this level's physical shield start revealed; it never grows.
	STARTER_SHIELD_LEVEL = 1,

	-- Server.
	REVEAL_TICK_SECONDS = 0.25,
	-- A full snapshot to everyone this often, so a packet dropped before a client listened heals.
	SNAPSHOT_RESYNC_SECONDS = 15,
	-- Wait after a character spawns before its snapshot, so the client's listener is up.
	SNAPSHOT_SPAWN_DELAY_SECONDS = 1,
	-- A second snapshot this long after a spawn, in case the first beat the client's listener.
	SNAPSHOT_SPAWN_RETRY_SECONDS = 5,
	-- Workspace attribute with the run's revealed count, for Studio checks and the HUD later.
	REVEALED_COUNT_ATTRIBUTE = "FogChunksRevealed",

	-- Client rendering.
	-- Individual blocks only for unrevealed chunks within this many rings of revealed space.
	RENDER_RINGS = 3,
	-- Ring blocks nearest the local player are kept up to this many; the rest merge into shells.
	-- A fully explored circle needs about 350; scattered paths can ask for 1,000+ without the cap
	-- (FogOfWarRulesTests.FullCircleBlockCount and docs/systems/FogOfWarSystem.md).
	MAX_FOG_BLOCKS = 400,
	-- Roblox caps a part at this many studs per axis; shells are split to stay inside it.
	MAX_PART_STUDS = 2048,
	-- Shells are sunk this much deeper than blocks, since they span ground they never sample.
	SHELL_EXTRA_DEPTH_STUDS = 30,
	-- Fog top above the ground. Tall enough to hide the ground and normal props; landmark tops
	-- poke above, and shorter landmarks get an outline (decision B3(a)).
	FOG_HEIGHT_STUDS = 22,
	-- Blocks start this far below their ground sample, so slopes inside a chunk stay covered.
	FOG_SINK_STUDS = 10,
	TRANSPARENCY = 0.42,
	COLOR = Color3.fromRGB(176, 170, 186),
	MATERIAL = Enum.Material.SmoothPlastic,
	FADE_SECONDS = 0.5,
	-- Fading blocks are stepped this often (a task loop, not RenderStepped).
	FADE_STEP_SECONDS = 0.05,
	-- Rebuilds the render set and rechecks landmarks and aliens this often.
	POLL_SECONDS = 0.25,
	-- Ground sampling: one downward ray per block from this height, this long.
	GROUND_RAY_TOP_STUDS = 600,
	GROUND_RAY_LENGTH_STUDS = 1200,
	-- Blocks that got the fallback ground re-cast this many rays per poll.
	GROUND_RESAMPLE_PER_POLL = 8,
	-- Used when a ray misses (ground not streamed in yet); the block is re-sampled later.
	FALLBACK_GROUND_Y = 0,
	FOLDER_NAME = "FogOfWar",
	BLOCK_NAME = "FogChunk",
	SHELL_NAME = "FogShell",

	-- One soft sound per reveal batch (an existing cue reused; set "" for silence).
	REVEAL_SOUND_CUE = "dome_pass",
	REVEAL_SOUND_VOLUME_SCALE = 0.5,
	REVEAL_SOUND_PITCH = 1.2,
	-- Only reveals with a fading block this close to the local player make the sound.
	REVEAL_SOUND_STUDS = 160,

	-- Landmarks: CollectionService tag. Any landmark whose top is below the fog top gets an
	-- always-on-top outline while its chunk is unrevealed.
	LANDMARK_TAG = "Landmark",
	LANDMARK_OUTLINE_COLOR = Color3.fromRGB(226, 232, 255),
	LANDMARK_OUTLINE_TRANSPARENCY = 0.35,
	-- Roblox draws at most 31 Highlights at once and enemies already carry a damage flash each.
	MAX_LANDMARK_HIGHLIGHTS = 6,
	-- Landmarks are static; their outlines are rechecked this often.
	LANDMARK_POLL_SECONDS = 1,

	-- Aliens inside unrevealed chunks near the local player get an always-on-top outline.
	ENEMY_TAG = "Enemy",
	ALIEN_HIGHLIGHT_STUDS = 64,
	ALIEN_OUTLINE_COLOR = Color3.fromRGB(255, 92, 92),
	ALIEN_FILL_TRANSPARENCY = 0.85,
	ALIEN_OUTLINE_TRANSPARENCY = 0.1,
	MAX_ALIEN_HIGHLIGHTS = 6,
	-- Performance Mode (GraphicsQuality) turns the alien outlines off.
	ALIEN_HIGHLIGHT_IN_PERFORMANCE_MODE = false,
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

return deepFreeze(FogOfWarConfig)
