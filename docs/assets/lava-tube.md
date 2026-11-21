# Lava Tube

The walk-in rock tunnel of the Lava Tube site, from the
[exploration phase 2 spec](../specs/exploration-phase-2.md#the-lava-tube). The site's contents
(ore pocket, cache, air pocket) are [LavaTubeSystem](../systems/LavaTubeSystem.md); its placement and
code-built placeholder are `LAVA_TUBE` in `src/shared/Config/ExplorationPhase2Config.luau`.

## Status (2026-11-21)

- **Made by the human** as one model with the text-to-3D prompt in
  [prompts.md](../../assets/concepts/models-to-make-2026-11-20/prompts.md) (section 3, "One-piece
  alternative"), instead of the four-piece kit. Source: `assets/models/lava-tube/LavaTube_source.glb`.
- **What came back** (Claude's diagnosis, shown to the human in chat on 2026-11-21):
  - A cutaway: for about 30 studs in the middle, the right wall and the right half of the roof
    were missing, so the tube was open along one side, not only at the front.
  - Too small inside for the game: a tunnel about 10 studs wide (14 asked), an end about 11 wide
    (18 needed), walls 6–8 studs thick.
- **The human chose "repair it here"** over regenerating or keeping it narrow.
- **Uploaded** by the human: Model asset **137255899261242** (`tools/model-install/uploaded-assets.json`,
  key `LavaTube_Main`).
- **Repaired** by Claude in Blender. The human approved the review sheet in chat on 2026-11-21
  ("Looks right, upload").
- **Collider review (2026-11-21):** a fresh reviewer found holes over the mouth arch, floor gaps at
  the flare, slots at the back corners and an unchecked CollisionFidelity step in the installer.
  All are fixed, and the builder now checks each one (below).
- **Installed** by Claude in the game dev place (114300851838412) on 2026-11-21, in Edit, after
  checking that Rojo on port 34872 served the main checkout:
  - `ServerStorage.Assets.POIs.LavaTube_Main`, 40 colliders;
  - `POIAssetRegistry.ValidateTemplate` passed before parenting, and `Build()` lists it as the
    tube's only variant;
  - the visuals read CollisionFidelity Box; `VentGlow` is Neon with no texture;
  - nothing was left in Workspace.
- **Wired 2026-11-21** with no code change: the registry picks `LavaTube_Main` by itself, and
  only `Entrance_01` moved. Checked in Play by the main session
  ([LavaTubeSystem](../systems/LavaTubeSystem.md#the-authored-tube-2026-11-21)). The play check ran on
  the first install; the re-review's three collider changes (`ArchCrown`, `EndWallTop`,
  `EndCornerLeft/Right`) went in after it and weren't walked (verify).

## The repair

[build_tube.py](../../assets/models/lava-tube/build_tube.py), run in `lava-tube.blend`:

1. **Weld** the generator's mesh: 5,098 triangles, one material with 2048 px maps.
2. **Close the cutaway.** The intact half is cut at `MIRROR_U` (2.6 studs off the source's centre,
   where its broken roof still reaches everywhere) and mirrored onto the open side. The mouth's stone
   arch and the end cap become symmetric; the arch now meets in a point with a keystone.
3. **Scale and place:**
   - 64.7× along the length and height: 61.9 studs long, 18.2 high;
   - the mouth faces −Y (Roblox −Z), the back cap's outer face is at y 30.5;
   - the hill is widened along its length only where the new lining needs it (up to 1.6× round the
     chamber, so the back bulges a little), and never past 25.2 studs (`FOOTPRINT_HALF` 12.6).
4. **Delete the generator's inner surfaces:** 2,218 triangles inside the new lining's space or within
   0.4 studs of it, and its floor under the sill. The mesh is first cut at the lining's start, so the
   arch's inner face ends exactly where the lining begins.
5. **Build a new lining** (`LINING`):
   - lofted arch sections with small outward-only bumps (0–0.63 studs), so the inside is never
     smaller than the contract;
   - a flat floor (top at 1, running 0.8 studs under the walls);
   - a flat end wall, a collar that closes the gap behind the mouth arch, and a sill ramp.
6. **Texture the lining** by baking the generator's own inner surfaces onto it (Cycles,
   selected-to-active, EMIT bakes of the raw colour, roughness, metal and normal-map colour). The
   normal map carries the source's detail, not the angle between the two surfaces.
7. **Add `VentGlow`:** a jagged crack 7.4 studs tall, standing 0.12 studs proud of the end wall at
   Roblox x 3.
8. **Export** one FBX with three objects, each material through the creature kit's
   [export_fbx.py](../../assets/models/creature-kit/export_fbx.py) `export_material` (1024 px maps,
   metalness and roughness split). Then write `tube-report.json` (lining numbers, the hill's
   outside sampled for the collider builder, and the arch opening).

| Inside | Run | Chamber |
|---|---|---|
| Length along z (Roblox) | −18 to 6 (flare to 8) | 8 to 28, back corners rounded (radius 3) |
| Width | 14 | 18.5 |
| Floor top / wall top / crown | 1 / 7.5 / 13 | 1 / 8 / 13.5 |
| Headroom | 12 | 12.5 |

The doorway between the back jambs' colliders is 10.4 studs wide (the visible opening is
10.5–12.5). At the front, the arch's base stones narrow it to 7.9 studs up to 2.6 studs high.

## Prefab contract

`ServerStorage.Assets.POIs.LavaTube_Main`, built by
[install_lava_tube.luau](../../tools/model-install/install_lava_tube.luau) from
[lava-tube-install-spec.json](../../tools/model-install/lava-tube-install-spec.json)
([build_tube_install_spec.py](../../tools/model-install/build_tube_install_spec.py)).

- **Model:** attributes `PrefabSchemaVersion = 1`, `POIId = "LavaTube"`, `VariantId = "Main"`.
- **`PlacementRoot`** (PrimaryPart) at the origin; **`Footprint`** 26 × 1 × 64, unchanged from
  `LAVA_TUBE.PLACEHOLDER`, so world generation needs no new check.
- **`Visuals`**, all anchored and not colliding, touching or queryable, CollisionFidelity Box:

| Part | Triangles | Size (studs) | Notes |
|---|---|---|---|
| `Shell` | 3,276 | 25.2 × 18.2 × 61.9 | the generator's hill and arch, its texture |
| `Lining` | 2,955 | 20.1 × 13.8 × 50.5 | the new inside, its baked texture |
| `VentGlow` | 108 | 0.84 × 7.4 × 0.14 | Neon #5BF2FA, no texture, no shadow; `LavaTubeConfig.VENT.PART_NAME` |

  6,339 triangles in all (budget 15,000); 3 visual objects + 2 markers + 9 sockets = 14 of 40.
- **`Collision`:** 40 invisible boxes (the budget), anchored, colliding, queryable, not touching.
  - **Floors:** `FloorRun` (to z 6) and `FloorChamber` (from z 6, where the flare starts), top at 1
    as the placeholder's.
  - **`SillRamp`:** 12 wide, 11.3°, from the ground at the arch's front (z −22.5) up to the floor's
    edge.
  - **Mouth:**
    - `JambFront*`: the arch's base stones.
    - `JambFrontUpper*`: the ring above them.
    - `JambBack*`: the jambs at the back of the arch.
    - `ArchCrown` and `ArchHaunch*`: over the doorway. The haunches are rolled along the arch's
      underside.
    - `FrontFace*`: the hill's front face beside the arch.
  - **Walls:**
    - `WallRun*1` and `WallChamber*1–2`: thick boxes from the lining out to the hill.
    - `Flare*` and `Corner*`: yawed along the run-to-chamber flare and the rounded back corners.
      Each is as tall as the hill allows and overlaps its neighbours.
  - **End:** `EndWallLower`, `EndWallTop`, and `EndCorner*` for the back cap's upper corners.
  - **Roof:** `RoofRun*` and `RoofChamber*`, rolled boxes along the arch (wall top to 45°, 45° to
    the crown). Their inner faces sit just outside the lining, their outer faces just inside the
    hill. The rear chamber ones run past the end wall to z 29.
- **Sockets** (Roblox, `CFrame.new(p) * CFrame.Angles(0, yaw, 0)`):

| Socket | Position | Yaw | Note |
|---|---|---|---|
| `Entrances/Entrance_01` | 0, 1, **−24** | 180 | **moved 4 studs** toward the tube (placeholder −28): the authored mouth is at about z −22.5, the placeholder's at −26 |
| `LootSpawns/Loot_01` | −6, 2, 23 | −90 | as the placeholder |
| `GameplaySockets/Ore_01–03` | 6.2, 2, 10.6 / 15.3 / 20 | 0 | as the placeholder |
| `GameplaySockets/Ore_04–06` | −5.9, 2, 10.3 / 14.4 / 18.5 | 0 | as the placeholder |
| `GameplaySockets/AirPocket` | 3, 2, 24.5 | 0 | as the placeholder; 3.5 studs in front of `VentGlow` |

## Checks in the spec builder

- Footprint (meshes inside 26 × 64; colliders inside it too) and the budgets.
- No outside collider inside the lining's open space, and every outside collider's faces inside
  the visible hill (0.2 studs in). Players outside the shield jump about 12.5 studs (`LOW_GRAVITY`
  in GameConfig), so the outside matters.
- Sockets clear of every collider.
- The ore rocks: LavaTubeRulesTests' measured colliders (Veridite Small 4.91 × 4.24, Bismuth Small
  5.69 × 3.91) on the floor under each socket are clear of every collider. They clear the lining's
  walls by **0.6** (Veridite) and **0.5** (Bismuth) studs. The placeholder's walls were at ±9, the
  authored ones at ±9.25, so the tests' `CHAMBER` constants still hold.
- The cache: its keep-out box and the 4 studs in front of it (from the floor, 5 high) clear of every
  collider and inside the lining. Its drop ray from 8 studs above `Loot_01` meets `FloorChamber`
  first, at 1.
- The roof: from a standing player's root (floor + 2) everywhere inside, a 16-stud ray up meets a
  collider, as the air pocket's and the spectator camera's probes need (`ROOF_PROBE_STUDS`), and
  over the air pocket too.
- Added after review:
  - **The floor:** a collider top at the floor's height under every point inside.
  - **The doorway:** a collider overhead everywhere under the arch.
  - **The hill top:** nowhere drops into the tube's open space. A lone sample, a slit under half a
    stud, is recorded (`hillTopSlits`) but allowed. The check samples a 0.5-stud grid and skips
    points where the hill-top lookup is empty, so it misses the arch's front half-stud (below).
  - **The spectator camera:** of rays fanned from foci inside, up to its 16-stud zoom, at most 0.05%
    may leave the visible rock before meeting a collider (`cameraRays`). It's 1 of 33,000.
- How far outside colliders sit inside the visible hill is enforced by the fitting, not by a check.
  Each box is grown until a sample of its faces would leave the hill (0.2 studs in), except the
  inner strip of the jambs and the ring box, which faces the opening.

## Wiring notes

- **Placement:** with the flags on, the registry's variant list for LavaTube is `LavaTube_Main`
  alone, so the placeholder isn't built.
- **Socket moved:** only `Entrance_01` (−28 → −24 in z). Rocks, cache and air pocket are where
  LavaTubeRulesTests expects them.
- **`VentGlow`** is a MeshPart under `Visuals`. The vent controller finds any `BasePart` named
  `VentGlow` in the site, and its tween (colour and material) works on a MeshPart.
- **Collision for the camera and the air pocket:** the roof boxes cover every point inside. The
  shell has no opening a player fits through. A few slits let camera rays out, all at the back cap's
  upper corners:
  - a 87,000-ray fan from foci inside finds 1 ray out;
  - horizontal slices find two slits on each side, 0.4-0.8 studs wide: at y 9.5-10 past
    `EndCorner*`'s outer edge, and at y 12-12.5 past `EndWallTop`'s edge (reviewer's
    `holes_xz.py`, 2026-11-21).
- **Budget:** 40 of 40 colliders. A wish for a closer outside (below) needs a budget exception.

## Known limits (verify)

- **Pushing into the rock from outside** (`gapsStuds` in the spec): the colliders are boxes, so a
  player outside can push into the visible rock before one stops them. Median / 90th percentile /
  maximum, in studs:

| Stretch | Sides (in from the surface) | Top (down from the surface) |
|---|---|---|
| Run | 1.4 / 2.1 / 3.1 | 2.3 / 6.1 / 14.2 |
| Chamber | 1.0 / 1.8 / 3.1 | 2.3 / 4.0 / 12.4 |
| Mouth front and porch | 2.1 / 8.3 / 9.6 | 3.1 / 9.3 / 14.2 |
| Back cap | 3.1 / 3.7 / 7.7 | 1.6 / 9.6 / 12.6 |

  - **Climbing:** players can get onto the hill with lunar jumps, as on the real slope.
  - **The large top values:** the hill's flanks, outside the wall boxes, where a player who walks
    off the roof boxes' outer edge sinks through the rock to the ground (up to 14 studs).
  - **The mouth's:** the porch rubble and the arch's outer stones.
  - **The back's:** the back cap's top edge, behind the end wall.
  - None lands inside the tube.
- **Ceiling pockets:** under the roof boxes, a jumping player's head can go into the rock before a
  collider stops it. Over 1 stud at 165 of 11,701 points inside: up to 3.9 at the flare's edges and
  3.2 in the back corners, where the chamber's roof boxes follow the full-width arch.
- **The mouth:**
  - The arch's front half-stud (z −20.5 to −20, |x| < 2.5) has no collider. The stone there is
    0.3-0.5 thick over the opening, too thin for a box under the hill's top. A player who walks off
    the arch top's front edge drops through it onto the sill; one jumping in the doorway can rise
    through it.
  - The ring's outer stones in front of z −22, and above `JambFrontUpper*` at z −21.25 to −20.75
    (y 9.5–11.5), have no collider. A player can walk into the front of the ring.
  - The back jambs stand up to about 1.2 studs in front of the visible stone.
  - The ring box starts at the ring's widest opening, so up to 1.4 studs of its stone is visual only.
  - The crown box's underside is up to 1.4 studs above the visible crown at the back of the arch.
- **Bumps:** colliders follow the smooth lining, so at the bumps' peaks the visible wall is up to 0.6
  studs behind them.
- The porch rubble and one low block at the back of the arch (2.5 studs up, 0.9 studs further in
  than the jamb collider) are visual only; players wade through low rubble on the porch.
- The arch is now pointed (from the mirror), not round. The human approved it on the review sheet.
- Seen in Blender only: how it reads in game light, on a phone, and with the lining's texture
  scale, about 15 pixels per stud.
- The lining's floor texture has dark patches where the bake hit the source's wall bases.

## Rebuild

```powershell
python -B tools/model-install/build_tube_install_spec.py
```

In Blender, with `lava-tube.blend` open:
[build_tube.py](../../assets/models/lava-tube/build_tube.py) rebuilds everything from the GLB,
including the bake and the export.
[render_tube.py](../../assets/models/lava-tube/render_tube.py) then renders
[review-sheet.png](../../assets/models/lava-tube/review-sheet.png); run the spec builder first. After
a re-upload, insert the model into Workspace as `LavaTube_Main` with a `SourceAssetId` attribute.
Then run `out/install_lava_tube.generated.luau` through the Studio MCP in Edit mode.
