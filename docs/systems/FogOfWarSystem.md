# FogOfWarSystem (fog-of-war chunks)

## Purpose

Fog shows where the team hasn't been: soft translucent blocks over unexplored 64-stud chunks
that fade when a teammate walks near them. Built 2026-11-25 from the approved spec
[day-night-fog-chunks](../specs/day-night-fog-chunks.md) (all recommended options, human,
2026-11-25). The collision ring of [MapRevealSystem](MapRevealSystem.md) still shows how far you
may go. The lighting half of the spec is in [DayNight](DayNight.md#clear-days-foggy-nights-2026-11-25).

## Code

- [FogOfWarRules](../../src/shared/Modules/FogOfWarRules.luau) (pure):
  - `BuildGrid`: square grid centred on the generator covering
    `WorldGeometry.GetRevealRadius(5)` (1536 studs): 48 × 48 = 2,304 chunks, an even count, so
    the generator sits on a chunk corner. Indices are 0-based, row-major (fit a uint16).
  - `ChunkAt` (NaN, infinity and out-of-grid return nil), `ChunkCenter`, `Neighbourhood` (3 × 3,
    clipped at the border, no row wrap).
  - Bitset in a `buffer` (288 bytes): `SetRevealed`, `IsRevealed`, `CountRevealed`, `Encode`,
    `Decode` (refuses the wrong length or type, clears spare bits).
  - `StarterChunks`: every chunk touching the level-1 physical shield circle (48 studs): the 4
    chunks around the generator. It never grows with upgrades.
  - `SelectRenderSet`: blocks for unrevealed chunks within `RENDER_RINGS` (Chebyshev) of any
    revealed chunk, nearest the focus chunk first and capped at `MAX_FOG_BLOCKS`; greedy
    rectangles ("shells") cover every other unrevealed chunk. A shell spans at most
    `MAX_PART_STUDS / CHUNK_STUDS` = 32 chunks per axis, since Roblox caps a part at 2048 studs
    and the grid is 3072 wide (fixed 2026-11-25 after review: whole-width shells were clipped,
    leaving unfogged strips). Its scratch tables are reused between calls and the bitset is read
    a byte at a time.
- [FogOfWarSystem](../../src/server/Systems/FogOfWarSystem.luau) (server):
  - Owns the run's bitset (one server is one run, so it starts fresh every run and rematch).
  - Every 0.25 s, for each living participant (`PlayerLifeSystem.GetAlivePlayers`) while the
    run is Active, reads the server's own HumanoidRootPart position; a newly entered chunk
    reveals itself and its 8 neighbours. Shared by the team.
  - `GetRevealedCount()` and `GetTotalCount()` for analytics; also the Workspace attribute
    `FogChunksRevealed`.
- [FogOfWarController](../../src/client/Controllers/FogOfWarController.luau) (client):
  - Draws only after the first snapshot. A snapshot or reveal marks a rebuild only when it
    changes a byte, so the 15 s resync usually costs nothing. Blocks are pooled `Part`s: Anchored, CanCollide,
    CanQuery, CanTouch and CastShadow off, Transparency 0.42, moon-dust colour, in a client
    `Workspace.FogOfWar` folder. A pooled part is unparented, never destroyed.
  - Block ground: one downward ray per chunk on creation (`sampleGroundY`, Terrain only today; the
    flat ground part from the later ground change joins its include list). A miss uses the
    generator's ground and retries 8 rays per poll, nearest to the local player first (a
    partial selection over a reused list), so misses near far teammates can't starve the
    blocks around this player. Shells use the generator's ground and
    sink 30 studs deeper.
  - A revealed block fades out over 0.5 s on a short task loop that runs only while something
    fades. One sound per batch (the existing `dome_pass` cue at half volume, pitch 1.2), only if
    a fading block is within 160 studs.
  - Landmarks: models tagged `Landmark` whose top is below the fog top over their chunk get an
    always-on-top outline while that chunk is unrevealed (decision B3(a)), at most 6, checked
    every second.
  - Aliens: `Enemy`-tagged models alive, inside an unrevealed chunk and within 64 studs of the
    local player get a red always-on-top Highlight, at most 6, nearest first. Off in Performance
    Mode (`ALIEN_HIGHLIGHT_IN_PERFORMANCE_MODE`).
  - Updates on packets and a 0.25 s poll; nothing runs per frame.
- Landmark tags: [ImportedRockPublisher](../../src/server/Modules/ImportedRockPublisher.luau)
  adds the `Landmark` tag to every published rock whose manifest `assemblyRole` is `Landmark`.
  The terrain `MajorLandmark` formations are Terrain, not models, so they can't be tagged; they
  stand above the fog only if taller than 22 studs over the fog's ground **(verify)**.
- Analytics: `ChunksRevealed` at run end in
  [RunAnalyticsSystem](RunAnalyticsSystem.md) (value: chunks; fields: 10% band of the grid, day
  band).

## Network

In [Network](../../src/shared/Modules/Network.luau) (ByteNet 0.4.6 has `buff`):
- `FogSnapshot { bits: buff }`, server → one player: 1 s and again 5 s after each character
  spawn (late joiners, respawns), and to everyone every 15 s, which heals a snapshot sent
  before the client's listener started. A client ORs it into its own copy (reveals never go back).
- `FogReveal { chunks: array(uint16) }`, server → all: the chunks newly revealed this tick.
- No client → server packet, so there is nothing to validate. The client still checks the
  buffer length and every index.

## Config

[FogOfWarConfig](../../src/shared/Config/FogOfWarConfig.luau): `ENABLED`, `CHUNK_STUDS` 64,
`COVER_LEVEL` 5, `STARTER_SHIELD_LEVEL` 1, `REVEAL_TICK_SECONDS` 0.25, `RENDER_RINGS` 3,
`MAX_FOG_BLOCKS` 400, `MAX_PART_STUDS` 2048, `FOG_HEIGHT_STUDS` 22, `TRANSPARENCY` 0.42, `COLOR`, `FADE_SECONDS` 0.5,
`ALIEN_HIGHLIGHT_STUDS` 64, `LANDMARK_TAG`, sound, highlight caps and timings. Look values are
first guesses for the look review.

## Block counts

From `FogOfWarRules.SelectRenderSet` on the 48 × 48 grid with 3 rings and 32-chunk shells
(computed offline, 2026-11-25):

| Revealed area | Blocks without cap | Shells |
|---|---|---|
| Nothing (before the first reveal) | 0 | 4 |
| The starter 2 × 2 | 60 | 6 |
| Disc to the level-4 radius (896) | 372 | 37 |
| The whole level-5 circle | 348 | 32 |
| Annulus 1300–1536 | 792 | 56 |
| 8 radial paths, 3 chunks wide | 1,064 | 74 |
| 3 × 3 islands every 9 chunks (pathological) | 1,980 | 0 |

With the 400 cap the worst cases above are 400 blocks plus 28–73 shells (under 500 parts);
the selection takes 0.5–4 ms in the CLI Luau and runs only when a reveal arrives, or when the
local player changes chunk while the cap is hit. Tests:
[FogOfWarRulesTests](../../src/server/Tests/FogOfWarRulesTests.luau), 100 checks (including
every shell inside 2048 studs) in the default
rules runner (`FullCircleBlockCount` gives the full-circle row).

## Not verified

- **Nothing has run in Studio.** Still to check: the starter zone clear and the fog wall
  visible; a second client seeing reveals; a late joiner's snapshot; a new run fogged; the
  worst part count and the MicroProfiler frame time on a low-end phone emulation **(verify)**.
- 400 translucent parts may cost overdraw on mobile; lower `MAX_FOG_BLOCKS` or `RENDER_RINGS` if
  the frame time says so **(verify)**.
- Highlights: Roblox draws at most 31, and every enemy already carries a server damage-flash
  Highlight, so the fog outlines may hit the limit in a big raid **(verify)**.
- The reveal sound reuses `dome_pass`; a dedicated cue may suit better.
- Streaming: a chunk whose terrain isn't streamed in gets the generator's ground until a retry
  hits; blocks far from the player may float or sink until then **(verify)**.
