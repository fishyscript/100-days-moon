# POI sites (V4 art)

New models for all eight point-of-interest sites, built in the camp-machine
family style the human liked on the [fabricator](fabricator.md) and
[grinder](grinder.md). Spec: [poi-remodel](../specs/poi-remodel.md). The
runtime variant stays `V3` and every gameplay socket keeps its V3 position,
so generation, caves, rescues and loot tables are unchanged. Built by the
agent overnight under the human's delegation (session log, 2026-10-21).

## Look

- Flat palette colours, one material per mesh, wide soft chamfers, bolted
  panels, charcoal plinths, sage and sand panels, yellow hardware, faded
  orange stripes, cyan Neon indicators. Palette:
  `assets/models/poi-v4/palette.json` (inherits the generator palette, adds
  Crimson, CrimsonDark, Rubber, Basalt, Solar, Glass, Bone).
- Layouts follow the approved concept sheets in
  `assets/concepts/poi-expansion-2026-09-20/` and
  `assets/concepts/late-game-pois-2026-09-30/`; each site README ends with a
  "Differences from the concept" list.
- Kit: `assets/models/poi-kit/poi_kit.py` (Frame/Site/pieces, render,
  export) and `build_common.py` (runner: socket clearance, bounds, budgets,
  `markers.json`, `mesh-report.json`, renders, FBX/GLB, README). Per site:
  `assets/models/poi-v4/<slug>/build.py` + `run.py`.

## Units and contract

- 1 Blender unit = 1 stud, Z up, front −Y, origin at `PlacementRoot` on the
  ground. Roblox conversion `(-Bx, Bz, By)`; front −Z.
- Prefab contract ([MAP_GENERATION](../MAP_GENERATION.md#poi-prefab-contract),
  [POIAssetRegistry](../../src/server/Modules/POIAssetRegistry.luau)):
  `<POIId>_V3` Model with `PlacementRoot`, `Footprint`, `Visuals`,
  `Collision`, `Sockets`; attributes `PrefabSchemaVersion = 1`, `POIId`,
  `VariantId`. Collision is authored as invisible boxes listed in
  `markers.json` (schema `poi-markers-1`), walkable ramps use `pitch`; cave
  portal pieces for the drill site and the Crimson anomaly sit in
  `OptionalCave` folders. The Crimson anomaly's centre vein is one Neon
  object that the installer tags `CrimsonCenterVein`.
- Budgets asserted by the runner: 18,000 triangles, 40 single-material
  objects, 40 colliders per site; geometry inside the footprint plus a
  10-stud apron; every socket clear of colliders (standing on a box top is
  allowed, inside or under a box is not).
- `Loot_01` at every site is the [supply cache](supply-cache.md) spot: the
  4.4 × 3.8 stud box and 4 studs in front of it stay clear.
- Installer: `tools/model-install/install_pois.luau` from
  `build_poi_install_spec.py` (see the
  [installer README](../../tools/model-install/README.md#poi-sites-v4)).
  V4 ships no `ExpeditionPOILODs` libraries; the client LOD controller
  falls back to the near visuals.

## Status (2026-10-21)

From each site's `mesh-report.json` and `markers.json` (spec builder
output):

| Site | Footprint | Objects | Triangles | Colliders | Sockets | Built by |
|---|---|---:|---:|---:|---:|---|
| CrashedCargoLander | 82 × 62 | 38 | 10,026 | 35 | 8 | Claude |
| AbandonedDrillSite | 88 × 68 | 32 | 12,752 | 35 | 9 | Codex |
| RoverConvoyWreck | 108 × 72 | 30 | 15,241 | 35 | 8 | Codex |
| CrimsonImpactAnomaly | 112 × 92 | 26 | 6,594 | 22 | 10 | Codex |
| BuriedResearchHabitat | 80 × 72 | 27 | 16,080 | 39 | 8 | Codex |
| BrokenRidgeRelay | 80 × 82 | 40 | 17,344 | 27 | 8 | Codex |
| BrokenMassDriver | 120 × 60 | 27 | 16,596 | 40 | 9 | Codex |
| CrimsonContainmentSite | 108 × 100 | 34 | 17,302 | 40 | 9 | Codex |
| CrashedProbe (added 2026-11-18, [brief](crashed-probe.md)) | 10 × 10 | 28 | 3,832 | 2 | 2 | Claude |

All eight sites are exported to FBX and GLB with a round-trip check;
installed in Studio on 2026-10-24 (below). Before that, the installer was dry-run in the dev place on
the cargo lander in stand-in mode (install, verify, restore) and left the
original template in place. Renders: `sheet.png` and
`beauty-three-quarter.png` in each site folder (the other views are not
committed).

## In Studio (2026-10-24)

All eight FBX files were uploaded through Open Cloud with
`tools/model-install/upload_fbx_open_cloud.py`, inserted into the dev place
and installed with `install_pois.luau` in `import` mode; `verify_pois`
printed PASS for all eight. The Open Cloud importer shrank each site so its
largest part fits the 2048-stud MeshPart limit, so the shared scale step now
accepts any uniform scale (session log 2026-10-24). The originals are in
`ServerStorage.ModelBackups.POIs_Pre2026_10_21`. In a fast-mode playtest
with seed 104729, generation reached Ready, all 16 placements used the mesh
art, and no POI registry warnings appeared.

Uploaded Model assets (group 751477154, `tools/model-install/uploaded-assets.json`):

| Site | Asset ID |
|---|---|
| CrashedCargoLander | 135732677944684 |
| AbandonedDrillSite | 107421737727307 |
| RoverConvoyWreck | 135446742697482 |
| CrimsonImpactAnomaly | 96264565912068 |
| BuriedResearchHabitat | 116534689673677 |
| BrokenRidgeRelay | 133188141786968 |
| BrokenMassDriver | 140120328770632 |
| CrimsonContainmentSite | 114104090158525 |
| CrashedProbe (2026-11-18) | 73101057109547 |

(verify) Walk every entrance and ramp, the Crimson pulse, cave variants,
and phone/tablet/desktop views and frame time.

Sources: `assets/models/poi-v4/<slug>/README.md`, `markers.json`,
`mesh-report.json`, `assets/models/poi-v4/socket-baseline-2026-10-21.json`,
`tools/model-install/poi-install-spec.json`.
