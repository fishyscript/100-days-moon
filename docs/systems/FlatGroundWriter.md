# FlatGroundWriter (flat part ground)

## Purpose

The run map's ground as flat, anchored, textured parts instead of generated Terrain, because the
bumpy Terrain hurt movement, carrying and alien pathing. Built 2026-11-25 from the approved spec
[flat-ground](../specs/flat-ground.md) with every recommended option (human, chat, 2026-11-25:
"Approve all"): C1(a) 128-stud plates on the 64-stud fog grid, C2(a) an edge ring only, C3(a) the
two carved chambers rebuilt as part shells. Nothing here has run in Studio yet (see Not verified).

## Code

- [FlatGroundRules](../../src/shared/Modules/FlatGroundRules.luau) (pure, plain numbers):
  - `BuildPlateGrid`: 128-stud cells whose corners sit on the generator, so every fog-chunk line
    ([FogOfWarRules](../../src/shared/Modules/FogOfWarRules.luau), centre + 64k) is a plate edge or
    a plate's midline. Cells reaching within the Terrain radius (level-5 reveal radius 1536 + the
    64-stud backing margin = 1600) are kept: **540 plates**.
  - `SubtractRect`, `SubtractAll`, `SplitToMaxSize` (parts cap at 2048 studs), `IsCovered`.
  - `RectOverlapsOriented` (separating axes), `FillAroundOpenings`: 2-stud tiles around a cave
    opening, merged into row strips, none overlapping an opening.
  - `SurfaceHeightAt`: flat ground, the edge ring's slope, nil past 1600 (as the Terrain sampler).
  - `BuildRingSegments`: wedge segments facing the centre.
  - `IsInClearPath`: the base disc and raid-route bands that decor and rocks skip.
  - `BuildCaveShell`: one chamber's parts (below).
- [FlatGroundWriter](../../src/server/Modules/FlatGroundWriter.luau) (server): builds
  `Workspace.GameMap.Ground`, a **Model with `ModelStreamingMode = Persistent`** (review fix,
  2026-11-26: the game place's `StreamingMinRadius` is 64, so a 128-stud plate under a player could
  otherwise be streamed out; every ground part now always exists on every client). Inside it are
  `Plates` (plates and opening fill strips), `Backstop`, `EdgeRing` and `Caves/<caveId>` folders,
  built in batches of `PARTS_PER_YIELD`, replacing any ground from an earlier attempt (it refuses
  a `Ground` it doesn't own). Lookups go by name (`FindFirstChild`, `IsDescendantOf`), never by
  class. Every part is Anchored, CanCollide, CanQuery, not CanTouch, no shadow, `Rock` with the
  `LunarV3_Regolith` variant. Plates get a seeded per-plate colour shift; the edge ring has one
  colour (`EDGE_RING.COLOR`, its wedges overlap); a cave's fill strips and every shell part whose
  top is at ground level share the colour of the plate cell around the cave (they are coplanar).
  `GetLastReport()` returns the part counts; the model also gets `PartCount`, `PlateCount` and
  `GroundY` attributes.
- [TerrainHeightmap](../../src/server/Modules/TerrainHeightmap.luau): in flat mode `new` returns a
  flat sampler (`newFlat`): height `SURFACE_Y` (32) and an up normal inside the ring, one material.
  The manifest builder, validator and every placer (sites, rocks, decor, deposits, camp grounding,
  intro landing, raid markers) use it unchanged. `BeginGroundModeSession` /
  `EndGroundModeSession` pin the mode for one generation attempt (MapGenerationSystem reads it
  once per attempt, so a test override set partway can't switch modes), `IsFlatGround`, and
  `SetGroundModeOverrideForTests` for tests that must pin a mode.
- [GroundQuery](../../src/shared/Modules/GroundQuery.luau) (server and client): `IsGround`
  (Terrain or anything in the `Ground` folder), `GroundRaycastParams` / `SyncGroundRaycastParams`
  (Include Terrain + the folder; re-synced cheaply when the folder appears, since it streams in),
  `AppendGroundExclusion` (box checks) and `AppendGroundInstances` (rays that skipped Terrain).
- Wiring in [MapGenerationSystem](MapGenerationSystem.md#flat-part-ground-2026-11-25).

### Cave shells (C3(a))

`BuildCaveShell` takes the manifest's chamber operation, entrance and floor (`SubsurfaceCarver`
data, unchanged) and makes:

- a floor slab and four walls around the chamber; the walls stop under the ramp where it crosses
  them, so drill-wall sockets keep a wall behind them;
- a 1.5-stud slab ramp at `RAMP_SLOPE_DEGREES` (40) from the ground at the entrance down to the
  floor (about 23.8 studs long for the 20-stud drop), instead of the Terrain carve's 10-stud drop;
- corridor walls, a back wall and a floor under the ramp outside the chamber;
- roofed drill chamber: the plates are its roof (its top, 28, is the plates' underside). The opening
  runs until the ramp has `HEADROOM_STUDS` (7) under the plates, with rails beside the ramp and a cap
  at the far edge;
- open crimson pit: its whole footprint is open, with walls up to the ground.

The plates are cut by the openings' bounds plus every ground-level shell top, and refilled with
strips that never overlap an opening; walls (3 studs) are thicker than a tile's diagonal (2.83),
so no gap is left. A roofed corridor's side walls reach the ground only beside the opening; past
it they stop under the plates. The backstop is cut by the shell's footprint box and refilled the
same way around the shell's rotated interiors (room, corridor, openings), so plates over the box
corners of a rotated cave still have backstop under them (review fix, 2026-11-26; the tiled
option, not the inscribed one). Offline counts: drill 15 shell parts + 26 fill strips + 58
backstop strips, crimson 13 + 78 + 78.
`CAVES.CRIMSON_ENABLED = false` drops the crimson shell (its Crimsonite focal deposit would then
have no floor to snap to).

## Config

`MapGenerationConfig` ([source](../../src/shared/Config/MapGenerationConfig.luau)):
`GROUND_MODE` (`"FlatParts"` or `"Terrain"`), `FLAT_GROUND_VERSION_OFFSET` (10) and `FLAT_GROUND`:
folder names, `SURFACE_Y` 32 (Terrain mode's camp height, `TERRAIN.BASE_SURFACE_Y`),
`PLATE_STUDS` 128, `PLATE_THICKNESS_STUDS` 4, `BACKSTOP_THICKNESS_STUDS` 2, `MAX_PART_STUDS`,
`MATERIAL`, `MATERIAL_VARIANT`, `BASE_COLOR`, `VALUE_JITTER` 0.08, `TINT_JITTER` 0.025,
`PARTS_PER_YIELD`, `EDGE_RING` (inset 16 past the level-5 boundary, height 8, 48-stud segments),
`CLEAR_PATHS` (base margin 24 past the level-1 shield radius, route margin 6) and `CAVES` (wall 3,
floor 2, ramp 1.5 thick at 40°, headroom 7, cap 3, tile 2, sample step 0.5, material and colour).

## Rollback

Set `GROUND_MODE = "Terrain"` and republish. The Terrain path is untouched; nothing Terrain is saved
in the place. The generation version drops back to 17 and digests return to the Terrain worlds'.

## Part counts (offline)

540 plates, a few extra plate pieces around the two cut-outs, about 104 fill strips, about 10
backstop pieces plus about 136 backstop strips around the caves, 204 edge-ring wedges and about
28 shell parts: **about 1,030 parts** (893 measured in Studio before the backstop refill).

## Tests

- [FlatGroundRulesTests](../../src/server/Tests/FlatGroundRulesTests.luau) and
  [GroundQueryTests](../../src/server/Tests/GroundQueryTests.luau) in the default rules runner
  (`node tools/expedition-integration/run-rules-tests.mjs`): grid alignment for three centres, no
  gaps on a 16-stud lattice, 540 plates, subtraction, splitting, fills, ring, hash, clear paths,
  and four shell cases (ramp ends, sockets backed by walls, no wall through the ramp, no backstop
  inside a shell and none missing outside it, every ground-level shell top inside the cut-out).
- `MapGenerationTests` (Studio) now runs its seed sweep pinned to Terrain mode and adds flat checks
  on seeds 104729 and 8675309 (validator passes, flat everywhere, shells for both chambers, drill
  sockets backed). The Terrain relief, parity, camp material and chamber tests pin Terrain mode.
- Offline manifest sweep (`manifest-sweep.mjs --ground flat`, engine doubles, not Studio worlds)
  and the fallback-seed runner (`tools/world-generation/run-fallback-seed-tests.mjs`): see
  [MapGenerationSystem](MapGenerationSystem.md#flat-part-ground-2026-11-25).

## Not verified

- **Studio, 2026-11-25 (main session, before the review fixes):** flat generation 5.3 s, 893
  parts, ore on plates, meteors land, raid aliens reach the base, both caves pathable with ore,
  Terrain rollback works. Not yet seen in Studio: the Persistent model, the backstop refill
  (about 136 more parts, about 1,030 in all), the shared colours, plate seams from a low camera
  and the wedge orientation **(verify)**.
- Cave shells: walking in and out on a phone, the ramp's slope for players and aliens, drill
  sockets' rocks, the drill chamber's props near the ramp (a support can stand where the ramp lands)
  **(verify)**.
- Base-material overrides: the Terrain palette is still applied in flat mode because it also
  styles every part using those materials **(verify the look either way)**.
- Pathfinding across plate seams and up the ramps **(verify)**.
