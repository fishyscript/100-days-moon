# POI remodel (V4 art)

Status: **implemented** (2026-10-21): kit, eight site builds, installer and
docs are in; the meshes await the human's Studio import
([poi-v4 brief](../assets/poi-v4.md)). Approved by the agent overnight
(2026-10-21). The human: "Look at
the POIs in the game currently, they don't look good. I like how the new
fabricator and grinder look, so use those as a reference for the style."
Approval was delegated for the night; revert in the morning if the call is
wrong.

## Goal

Rebuild all eight POI sites in the camp-machine family (shield generator,
fabricator, grinder): flat palette colours, one material per MeshPart, wide
soft chamfers, bolted panels, hoses with collars, charcoal plinths on chunky
bolted feet, yellow safety hardware, a faded orange stripe and cyan
indicators. No textures. Keep every gameplay socket where it is so world
generation, caves, rescues and encounters are untouched. Each site gets a
supply cache socket ([poi-supply-caches](poi-supply-caches.md)).

## Today

The eight `ServerStorage.Assets.POIs.<POIId>_V3` templates are the September
textured Blender models (cargo lander, drill, rover, Crimson impact) and the
October expedition set (habitat, relay, mass driver, containment), mapped by
Rojo from `.rbxm` files. Their art is a different language from the new camp
machines (packed palette textures, soft rounded forms, 13–49 MeshParts each).
See `assets/models/POI_MODEL_REVIEW.md` and
`docs/WorldAssetManifest.md`.

## Style and kit

- Palette: `assets/models/poi-v4/palette.json` inherits
  `assets/models/shield-generator/palette.json` and adds `Crimson` (Neon
  `#FF2A34`), `Rubber` (`#1E1F20`), `Basalt` (`#4A4B4E`), `Solar` (`#1F2B48`),
  `Glass` (`#1B2A30`). Nothing else.
- Shared kit `assets/models/poi-kit/poi_kit.py` on top of
  `assets/models/shield-generator/gen_kit.py`: chamfered panel boxes with
  bolt rows and recessed seams, plinth and splayed foot nests, cargo crates,
  tanks with collars, hoses, solar panels (intact and broken), masts and
  floodlights, railings and grate decks, truss beams, wheels and rover
  chassis parts, hab module rings and hatches, dish segments, mass-driver
  coil arches and rail segments, drill mast and head, basalt slabs, crimson
  crystal shards, the supply cache. Every piece is a function that appends
  to named material meshes so a site exports as few single-material
  objects per module (target 20–40 MeshParts per site).
- Budgets per site: ≤ 18,000 triangles, ≤ 40 visual MeshParts, ≤ 40
  collision boxes. Hardware (bolts) only on hero pieces.
- Each site: `assets/models/poi-v4/<slug>/build_<slug>.py`, `run_<slug>.py`,
  `markers.json`, `mesh-report.json`, `<POIId>.fbx/.glb`, six beauty
  renders and a README (what changed, measured size, triangles, remaining
  differences from the concept sheet).

## Per-site direction

Concept sheets: `assets/concepts/poi-expansion-2026-09-20/` and
`assets/concepts/late-game-pois-2026-09-30/` (approved layouts). Rebuild the
same layouts in the family style; keep ground paths open.

| Site | Footprint | Modules |
|---|---|---|
| CrashedCargoLander | 82 × 62 | Broken-backed hull on a charcoal keel, nose cone, two exhaust bells, open rear ramp, side hatch, four cargo crates, fuel rack, antenna mast, beacon light, hose runs, impact trail of plates |
| AbandonedDrillSite | 88 × 68 | Tripod drill tower with mast and head, control shelter (open front, console), generator unit with hose, tipped hopper, sample racks, floodlight; cave portal frame in `OptionalCave` |
| RoverConvoyWreck | 108 × 72 | Six-wheel rover with cabin and open hatch ramp, detached wheel, overturned cargo trailer, three spilled crates, route marker |
| CrimsonImpactAnomaly | 112 × 92 | Fractured meteor core with crimson crystal crown, impact ridges of basalt slabs, scattered fragments, survey tripod and sample case, warning beacon; the centre vein is one Neon object named `Crimson_CenterVein` (tagged `CrimsonCenterVein` by the installer); cave portal in `OptionalCave` |
| BuriedResearchHabitat | 80 × 72 | Three octagonal pressure modules (living, lab, stores) joined by two passages, half-buried in regolith berms, two solar wings (one broken), comms mast, crates at the court |
| BrokenRidgeRelay | 80 × 82 | Tilted lattice dish on a pedestal, control shelter, relay cabinet, power converter, fallen mast, raised grate decks and walkways, broken solar array |
| BrokenMassDriver | 120 × 60 | Five coil arches on a trench rail, stationary cargo sled, loading slab with canopy, leaning control tower with stairs, two power cabinets, trench walls |
| CrimsonContainmentSite | 108 × 100 | Sixteen-segment ring deck around a crimson exposure with five rocks and a fallen sampler, six shield panels on frames, two shelters (observation, sampling), two power units, cases |

## Markers contract (`markers.json`)

Written by each build script; read by the installer.

```json
{
  "schema": "poi-markers-1",
  "axis_convention": "Right +X; front -Y; up +Z. One Blender unit = one stud.",
  "poiId": "CrashedCargoLander", "variantId": "V3",
  "footprint": [82, 62],
  "collision": [ {"name": "Hull", "center": [x, y, z], "size": [sx, sy, sz], "yaw_degrees": 0, "optionalCave": false} ],
  "sockets": { "Entrances": [ {"name": "Entrance_01", "position": [x, y, z], "yaw_degrees": 0} ], "EnemySpawns": [], "LootSpawns": [], "ConsumableSpawns": [], "AstronautSpawns": [], "OreRegions": [], "NarrativeProps": [], "GameplaySockets": [] },
  "optionalCaveObjects": ["DRL_CavePortal_Charcoal"],
  "neon": ["CRM_CenterVein_Crimson"]
}
```

Rules:

- Sockets come from `assets/models/poi-v4/socket-baseline-2026-10-21.json`
  converted to Blender coordinates with `(Bx, By, Bz) = (-Rx, Rz, Ry)` and
  the same yaw; a build script may not move a gameplay socket. Each build
  asserts the socket spots are not inside its collision boxes, and keeps a
  1.5-stud clear radius around astronaut, consumable and enemy sockets.
- `LootSpawns.Loot_01` is the cache socket: on open ground with 4 studs of
  clearance in front of it (−Y), ideally sheltered by the site.
- Collision boxes may be yawed about Z; nothing else. Visible geometry stays
  inside the footprint plus the 10-stud apron and the placement radius
  (registry rule).
- The variant stays `V3` so the template name, LOD folders, manifests and
  tests keep working.

## Installer

`tools/model-install/build_poi_install_spec.py` reads the eight folders and
generates `install_pois.generated.luau`, `verify_pois.generated.luau` and
`restore_pois.generated.luau`. Import mode fits the native imports
`<POIId>` (normalised scale, rigid yaw fit, 0.05-stud gate like the camp
machines) and rebuilds the prefab: `PlacementRoot` (PrimaryPart, origin),
`Footprint`, `Visuals` (every MeshPart anchored, non-colliding,
non-queryable, `RenderFidelity = Automatic`, `CollisionFidelity = Box`,
palette material and colour, `OptionalCave` subfolder), `Collision` boxes
(invisible, collidable, queryable, shadowless), `Sockets` with the six
required folders plus `NarrativeProps`/`GameplaySockets`, attributes
`PrefabSchemaVersion = 1`, `POIId`, `VariantId`. The old template moves to
`ServerStorage.ModelBackups.POIs_Pre2026_10_21.<name>`. A missing import
skips that site. Stand-in mode is for contract checks only and is never
left in the place.

Rojo: the eight `$path` entries under `ServerStorage.Assets.POIs` and the four
`ExpeditionPOILODs` entries in `default.project.json` are removed in the same
change, so a sync no longer resurrects the old art. The old `.rbxm` files
stay in the repo for reference. Missing LOD templates fall back to the near
visuals ([POIEncounterSystem](../systems/POIEncounterSystem.md)) and
`RenderFidelity = Automatic` provides distance simplification.

## Acceptance

1. `verify_pois` passes for all eight templates in the dev place.
2. `MapGenerationSystem` validates the registry at startup with no warnings;
   generation reaches `Ready` with the same seed as before (`104729`).
3. Walk every site: paths and entrances open, no floating or buried art,
   collision matches the visible structure, astronauts and caches reachable.
4. Phone and desktop screenshots at the three LOD distances read as one
   family with the camp machines.
5. Triangles and part counts per site within budget (mesh-report).
