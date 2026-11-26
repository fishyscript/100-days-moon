# Flat part-based ground instead of Terrain

Status: **built, then reverted on 2026-11-26** (human, chat: "This looks awful, can you revert all the terrain and lighting related changes? keep everything else"). The flat-ground code (commit ebd4a20) was reverted; this spec is kept as a record. Originally approved, all recommended options (human, chat, 2026-11-25: "Approve all"). (task C of the human's early-game
prompts, 2026-11-25). Nothing is edited until the human OKs it. Build after task B, so the fog
chunks and ground tiles share one grid.

Goal: the bumpy terrain hurts movement, carrying and alien pathing. Make the run map flat, textured
parts, aligned to the 64-stud fog-chunk grid. No art pass.

## Step 1: how the map is built today

### Generation

- **Terrain is written by code on every server start; none of it is saved in the place.** The place
  provides only the four `LunarV3_*` MaterialVariants and the authored camp in `Workspace.GameMap`.
- **Order of work in `MapGenerationSystem`:**
  1. Build the manifest and two height samplers (`TerrainHeightmap`).
  2. Ground the authored camp at the centre height (`CentralCampGrounding`).
  3. Apply the material palette, clear the region, and write the playable Terrain
     (`TerrainWriter.WriteVoxels`, 4-stud voxels in 128-stud chunks).
  4. Carve the caves (`SubsurfaceCarver`).
  5. Write the outer bands in `Start`.

  A failed seed clears the region and retries.
- **Region and height:** about 3,200 × 3,200 studs centred on the generator (level-5 reveal radius
  1,536 + 64). The surface sits between Y 8 and 104, shaped from noise plus craters, ridges,
  escarpments, ejecta fans, fractures and basins, with pads flattened under sites and raid routes.
- **Everything placed by the sampler:** sites, rocks, decor, deposits, camp grounding, intro
  landing and raid markers all trust `GetSurfaceHeight` / `GetSurfaceNormal`, not raycasts.

### Who depends on Terrain

| Area | Dependency | Breaks without Terrain? |
|---|---|---|
| Generation | `TerrainWriter`, palette, rollback, validator material checks, golden digests | Replaced |
| Cave sites | Drill site chamber and crimson chamber carved from Terrain (`SubsurfaceCarver`); cave ore wall sockets (`OreSpawner` ~L1100) | **Yes**, see decision C3 |
| Raid markers | `POIRuntimePublisher` ~L380 ray hits only Terrain/Baseplate and **errors** if it misses | Yes, startup error |
| Meteor showers | `MeteorShowerRules` ~L362 refuses landings that aren't Terrain | Yes, never land |
| Signal beacon | `SignalBeaconSystem` ~L458 spawns attackers only on Terrain | Yes, no attackers |
| Client visuals | Terrain-only rays: ground mist (`AmbienceFXController`), boundary line (`RevealBoundarySurface`), first-contact silhouette, intro crew grounding (`RunIntroCrew`, `RunIntroSystem`) | Yes, silently |
| Buried checks | `OpeningCoalSystem` ~L173 coal buried, `WorldItemSystem` ~L1119 item sinking | Yes, never fire |
| Box checks | `GetPartBoundsInBox` spawn/drop checks never see Terrain today but would see ground parts: `WorldItemSystem`, `OreSpawner`, `RaidArrival`, `SignalBeaconSystem`, `RunOpeningSystem`, `CampConstructionSystem`, `StudioDebugHook` | Yes, every spot rejected |
| Site rocks | `OreSpawner` ~L1112/L2079 rays that exclude Terrain would hit ground parts | Yes, wrong floor |
| Pathfinding | `EnemySystem` `CreatePath` (radius, height, jump/climb, spacing), no `Costs` table, no material rules; probes exclude only `Runtime` | **No**, works on parts |
| Exclude-style rays | Footstep dust, item drop, field items, loot cache, astronaut placement, opening, dev tools | No |
| Tests and tools | `MapGenerationTests`, terrain palette/relief/parity/boundary tests, `tools/world-generation`, `tools/terrain-rework` | Need updating |
| Lobby | No Terrain use (shared `SoundCues` only parents attachments to Terrain) | No |

## Step 2 plan (after OK)

1. **Ground mode switch, which is also the rollback.**
   - `MapGenerationConfig.GROUND_MODE = "FlatParts"` (or `"Terrain"`).
   - The Terrain path stays in the code untouched. Rolling back means changing one config value
     and republishing; there's no saved Terrain to back up.
2. **`FlatGroundWriter` (new server module).**
   - Builds anchored plates in `Workspace.GameMap.Ground`, aligned to the fog-chunk grid
     (decision C1 for tile size), all with their top at one ground Y (the camp's grounded height).
   - Uses a moon material with the existing `LunarV3_*` MaterialVariant (MaterialVariants work on
     parts), with a small seeded colour shift per tile.
   - Each plate is 4 studs thick, with a second large backstop plate under everything so nothing
     can fall through a seam.
3. **Flat sampler.**
   - In flat mode, `TerrainHeightmap` returns the constant ground Y and an up normal everywhere
     except decision C2 zones.
   - That keeps every placer working unchanged: sites, rocks, decor, camp and intro.
4. **Edges and craters (decision C2).**
   - Height variation only at the outer map edge: a low ring of wedge parts outside the level-5
     boundary, and optionally 2–3 marked shallow crater rims made of wedge rings.
   - The paths and the base stay completely flat.
5. **One ground test helper.**
   - `GroundQuery.IsGround(instance)` is true for Terrain or a part in the `Ground` folder.
   - `GroundQuery.GroundRaycastParams()` replaces the Terrain-only include lists.
   - Box checks exclude the `Ground` folder.
   - Apply these at every row marked "Yes" above (raid markers, meteors, beacon, client visuals,
     buried checks, box checks, site rocks).
6. **Clear walking paths.**
   - Decor and imported rocks skip a ring around the base (shield level-1 radius + a margin, from
     config) and the raid routes.
   - Rocks elsewhere stay as cover and landmarks.
7. **Pathfinding.**
   - Agent params stay as they are.
   - Check that aliens path from every raid spawn to the shield and to players with no stuck
     waypoints, and that plate seams don't break paths.
8. **Tests.**
   - Update the generation tests and digests for flat mode, and keep the Terrain tests running in
     Terrain mode.
   - Add rules tests for `GroundQuery` and for tile layout (grid alignment, no gaps, total part
     count).

### Decisions

- **C1, tile size:**
  - (a, recommended) 128-stud plates: about 625 parts. Every fog-chunk line is still a plate edge
    or a plate's midline, and colour varies per plate.
  - (b) 64-stud tiles, exactly one per fog chunk: about 2,500 parts. Finer colour variation, more
    parts on mobile.
- **C2, height variation:**
  - (a, recommended) Edge ring only for now; craters come with your art pass.
  - (b) Also 2–3 shallow wedge-ring craters away from paths now.
- **C3, the two carved cave sites** (Abandoned Drill Site chamber and the crimson chamber):
  - (a, recommended) In flat mode, build each chamber as a small part shell sunk below the ground
    plates, with an open ramp in the plates. The chambers keep their content and ore sockets on
    the shell walls. This is the biggest piece of work in C.
  - (b) Keep a small Terrain block under just those two sites and carve it as today. Less work,
    but Terrain stays in the run.
  - (c) Turn those two sites off in flat mode for now.

## Done when

- A full run works on the new ground:
  - ore spawns
  - aliens path to players and the base without getting stuck
  - the shield generator works
  - fog chunks line up with the ground tiles
  - no holes and nothing falls through
- The Terrain mode still generates.
- Review: full (map generation across several systems).

## What to check by eye

- The colour variation between plates (it shouldn't look like a baseplate).
- Seams at plate edges from a low camera.
- The edge ring.
- The cave entrances (C3).
- Decor sitting on the ground and not floating.
- The boundary line and ground mist still showing.
