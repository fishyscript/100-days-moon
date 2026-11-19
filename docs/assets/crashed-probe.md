# Crashed Probe (model installed 2026-11-18; see the end)

An unmanned survey probe that crashed in the Landing Basin before Selene 11 came. It is
the first site a new player walks to: one small wreck 80-110 studs from the generator,
inside the level-1 region, with a supply cache and no guards. Spec:
[exploration-content](../specs/exploration-content.md) (phase 1, "Crashed Probe").
Built 2026-11-18. The game uses the installed model, `CrashedProbe_V3` (end of this note); the
site is on (`CRASHED_PROBE.ENABLED` in
[CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau)), and in Studio, 2026-11-18
(seed 104729) the live world built with `CrashedProbe_V3`.

## Code-built placeholder (fallback only)

Built only when no `CrashedProbe_*` Model is installed: a code-built placeholder,
[CrashedProbeModelFactory](../../src/server/Modules/CrashedProbeModelFactory.luau), from
the part list in [CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau)
`PLACEHOLDER` (geometry helpers and checks in
[CrashedProbeLayout](../../src/shared/Modules/CrashedProbeLayout.luau)). 25 visual parts,
2 colliders, 2 socket markers, 31 BaseParts in all (budget 40):

- a dark scorch disc (10.4 studs across) on the ground;
- a sand cylinder body (5.4 long, 2.8 across) lying nose-down, dug in toward +X+Z, with
  two charcoal bands, an orange stripe, a sage nose ball, a charcoal engine and bell, a
  crumpled top panel, two yellow handles, a cyan Neon beacon and a bent steel antenna;
- one solar panel still on its arm, bent down to the ground on the body's -Z side;
- the other panel snapped off and folded in two behind the wreck;
- a steel dish torn off and tipped against a charcoal mount;
- four small torn plates.

It is plain Parts (Block, Cylinder, Ball, Wedge) in SmoothPlastic, Metal, Glass and Neon:
cheap on phones, no meshes, no textures, no lights.

`POIAssetRegistry` builds the placeholder only while `ServerStorage.Assets.POIs` holds no
`CrashedProbe_*` Model. **An installed model always wins**: install
`CrashedProbe_V3` (or any `CrashedProbe_<VariantId>`) and the placeholder is never built.
Source: `PLACEHOLDER_FACTORIES` in
[POIAssetRegistry](../../src/server/Modules/POIAssetRegistry.luau).

## Brief for the modeller

- **Look:** the camp-machine / POI V4 family ([poi-v4](poi-v4.md)): flat palette colours,
  one material per mesh, soft chamfers, bolted panels. Palette: Sand `#B4A186`, Sage
  `#737A65`, Charcoal `#3B3F42`, Orange `#BC6E3F` stripes, Yellow `#D2992D` hardware,
  Steel `#747372`, Solar `#1F2B48` (Glass), one Cyan `#5BF2FA` Neon light
  (`assets/models/shield-generator/palette.json`, `assets/models/poi-v4/palette.json`).
  It should read as smaller and older than the cargo lander, and friendly: a lost robot,
  not a disaster.
- **Size:** footprint 10 x 10 studs, square (front is -Z). Debris and the scorch may reach
  into the 10-stud apron the prefab contract allows. Keep the main wreck about 3 studs tall
  so it is visible from the camp at 100 studs without hiding the horizon.
- **Ground:** the site is **not graded**: it sits on natural ground up to 15 degrees steep
  and is tilted to the average slope across its footprint, then sunk 0.2 studs
  (`MAP_GENERATION.PLACEMENT.UNGRADED_POI_SINK_STUDS`). Give the underside a buried skirt,
  not a flat base, so no edge floats on a curved slope.
- **Prefab contract** ([MAP_GENERATION](../MAP_GENERATION.md#poi-prefab-contract)):
  `CrashedProbe_<VariantId>` Model, `PrimaryPart = PlacementRoot`, children
  `PlacementRoot`, `Footprint` (10 x 1 x 10, centred), `Visuals`, `Collision`, `Sockets`;
  attributes `PrefabSchemaVersion = 1`, `POIId = "CrashedProbe"`, `VariantId`.
- **Sockets** (all six folders must exist; positions relative to `PlacementRoot`):

| Folder | Socket | Position (X, Y, Z) | Yaw | Use |
|---|---|---|---:|---|
| `Entrances` | `Entrance_01` | (0, 0.5, -6) | 180 | Required by POI validation |
| `LootSpawns` | `Loot_01` | (-3.4, 1, -2.2) | 0 | The supply cache |
| `EnemySpawns`, `ConsumableSpawns`, `AstronautSpawns`, `OreRegions` | none | | | No guards, food or astronaut |

- **Cache space:** the cache's 4.4 x 3.8 box at `Loot_01` and the 4 studs in front of it
  (toward -Z) hold no collider. The placement turns the site so this side faces camp.
- **Collision:** a few invisible boxes; the placeholder uses two (body and dish).
- **Budget:** at most 40 objects and colliders together; the placeholder is 31 parts.
- Changing the footprint or a socket needs an `ASSET_SET_VERSION` bump and a seed sweep
  (`tools/world-generation/manifest-sweep.mjs`), because placement clearances use the
  footprint radius.

## Not built

- Any mesh, render, `markers.json` or install spec. The kit-bash from the cargo lander the
  spec suggested was not used: the installed lander is a few large per-material meshes
  (`CGO_Hull_Sand` and so on, `assets/models/poi-v4/crashed-cargo-lander/README.md`), so a
  scaled-down copy reads as a small lander, not a probe.
- A tape model or icon for the probe's Data Tape (the Index card's viewport is empty).

## Installed model (2026-11-18)

Built by Claude in the asset side session from this brief, approved by the human ("Probe looks
right", chat, 2026-11-18), uploaded by the human and installed by Claude. The placeholder is no
longer built: `POIAssetRegistry.Build()` in the game dev place lists `CrashedProbe_V3` as the
installed template.

- **Source:** [crashed-probe/build.py](../../assets/models/poi-v4/crashed-probe/build.py) on the
  POI kit, sampled in the live Blender 5.3 MCP and built with
  `python -B assets/models/poi-v4/crashed-probe/run.py` (headless 5.3: markers, mesh report,
  renders, FBX/GLB with a round-trip check). Renders:
  [sheet.png](../../assets/models/poi-v4/crashed-probe/sheet.png); site
  [README](../../assets/models/poi-v4/crashed-probe/README.md).
- **Look:** a small sand probe nose-down in a dark scorch: sage sensor head and glass eye dug
  into a regolith mound, charcoal bands, four charcoal thrusters with steel nozzles, an orange
  stripe, a sage hatch with yellow handles and bolts, the cyan beacon (the only Neon) and a bent
  whip antenna with an orange tip, the engine bell raised toward the cache. One solar wing is
  still on its arm, bent to the ground behind; the other lies snapped and folded further back.
  The dish is torn off and tipped against its mount, front-left. Four torn plates.
- **Numbers:** 28 single-material objects, 3,832 triangles, 2 colliders (hull 2.6 x 2.4 x 6.4
  turned 45°, dish mount), `Entrance_01` (0, 0.5, -6) and `Loot_01` (-3.4, 1, -2.2) as above.
  The build asserts that no collider and no visible part above the ground sits in the cache's
  4.4 x 3.8 box or the 4 studs in front of it. Art bounds (Roblox, about `PlacementRoot`):
  (-4.11, -0.65, -3.47) to (5.80, 4.36, 6.07), inside the footprint plus apron.
- **Upload and install:** Open Cloud Model **73101057109547** (`uploaded-assets.json`
  `CrashedProbe`). Installed with the POI installer (`install_pois`, import mode, a Probe-only
  spec) as `ServerStorage.Assets.POIs.CrashedProbe_V3`: 34 parts (28 MeshParts with Box
  collision, 2 colliders, 2 sockets, `PlacementRoot`, `Footprint`), `POISpecId` 5c5e7028...,
  the installer's own validation passed. The POI install spec lists it as a ninth site.
- **Data Tape:** `TapeCrashedProbe` shows the shared `DataTape` Index model
  (`IndexConfig.MODELS.MODEL_NAMES`), so its card is no longer empty.
- **Checked in a Play** (Studio, 2026-11-18, seed 104729): the world built with
  `CrashedProbe_V3`, and its `ProbeCache` spawned Sealed at Shield Level 1 and opened.
- **Not checked:** standing on a real 15° slope, the buried mound and skirt against curved
  ground, phone frame rate.

