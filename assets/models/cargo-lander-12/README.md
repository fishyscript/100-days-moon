# Selene Cargo 12

A crashed cargo lander for **100 Days on the Moon**, designed as the next
individual replacement for the temporary Aster artwork at the cargo location.

The elongated hull, hollow twin exhausts, lowered rear cargo ramp, broad side
hatch, and fractured crown give the wreck its own silhouette. The accessible
bay has freight tracks, folded emergency seats, a first-aid locker, and low
storage. A broken stabilizer, a tipped freight case, and scattered salvage
extend the crash story outside the hull.

## Deliverables

- `Selene_Cargo_12.blend`: editable component geometry, named assemblies,
  presentation lights, and three cameras. Hide `Hull_RemovableRoof` for a cutaway.
- `Selene_Cargo_12.fbx` and `Selene_Cargo_12.glb`: 13 mesh assemblies sharing a
  packed 128 x 128 palette texture. Presentation terrain, cameras, and lights
  are excluded.
- `Selene_Palette.png`: shared base-color texture.
- `preview-hero.png`, `preview-rear.png`, `preview-interior.png`: Blender views.
- `preview-export.png`: the reimported GLB, rendered for export inspection.
- `mesh-report.json` and `validation.json`: measured geometry and FBX/GLB
  round-trip results, including UV, texture, triangle, and module checks.
- `collider-manifest.json` and `export_colliders.py`: 42 original authored
  collision boxes. `collider-runtime-manifest.json` contains 33 merged boxes;
  the installer adds three nose/engine envelopes for 36 runtime colliders.
- `CrashedCargoLander_V3.rbxm`: the complete native Studio template.
- `build_lander.py`, `geometry.py`, `props.py`, `verify_exports.py`: reproducible
  authoring and verification scripts.

Total exported geometry: **22,624 triangles**, 13 modules. The largest module
is the freight assembly at 4,112 triangles. Studio traversal results are below;
mobile device performance remains unmeasured.

## Scale and integration

The source uses Z up, with the long ship axis along X. The rear cargo ramp is
at negative X, the main side hatch faces negative Y, and ground is Z=0.
Generic authoring units are intended to become approximately **2 Roblox studs
each**. The art bounds are roughly 31.04 x 21.78 x 8.89 units, or 62.07 x 43.56
x 17.77 studs. Some crash debris reaches 0.1 unit below the nominal ground.

The FBX exporter uses Y up and -Z forward. The earlier Aster native import
arrived at 100 studs per source unit, so measure this import and normalize it
before assembly. Do not assume the importer unit setting. Verify the imported
orientation against the ramp and side hatch before converting collision boxes.

Target only `ServerStorage.Assets.POIs.CrashedCargoLander_V3`. Keep its POIId,
VariantId, PlacementRoot, 82 x 62 footprint, socket hierarchy, two astronauts,
food spawn, and enemy role. The other three role templates/four world locations
remain independent. Choose the final art offset after checking all preserved
socket volumes and rescue grounding rays against the new geometry; a clear
marker center alone does not prove that the rescue will avoid the roof.

Replace both `Visuals` and `Collision`; do not keep Aster's collision boxes.
Visual meshes must be anchored, noncolliding, nontouching, and nonqueryable.
Collision proxies must be invisible, anchored, shadowless, collidable,
queryable, and nontouching. Keep the rear ramp, central aisle, and side opening
clear. Confirm the final art and all collision corners remain inside the
footprint and its allowed terrain apron.

Selene is installed in **Game place 114300851838412**, under
`ServerStorage.Assets.POIs.CrashedCargoLander_V3`. The native source is
`CrashedCargoLander_V3.rbxm`, mapped by `default.project.json`.
`ASSET_SET_VERSION` is 5; generation version remains 7.
Studio's **Save to Roblox** completed at 16:56:12 on 2026-09-20; the status bar
confirmed `Saved new changes in "Game" to Roblox.` This saved the editable
place; **Publish to Roblox was not invoked**. Temporary inspection/test copies
were removed before saving.

The normalized import uses `(-x,z,y)*2`, yaw 0 and art offset
`(15,0,-18.65)`. There are **13 visual meshes, 36 collision Parts, and 10
preserved marker Parts: 59 total**, within the 60-part target. Four tiny landing
shoes are visual only; sealed container bodies and lids share collision boxes.
Both astronaut positions remain clear on Terrain. Cargo level-2 collision is
enabled before rescue placement; actual spawned model overlap checks passed.

`studio-before.json` and `studio-after.json` verify the other three role
templates' attributes, transforms, sizes, mesh IDs, and textures are unchanged.
All cargo socket, footprint, and PlacementRoot transforms are unchanged. The old
cargo template and oversized native import are archived outside the active POI
library in `ServerStorage.RetiredCargo_PreSelene_20260920`.

### Verification completed

- Native template and content registry validation passed; four POI templates
  and eight IndustrialDebris templates validate.
- Chamber tests: **265 expectations passed**.
- Fresh Game run: seed **104729**, version **7/5**, digest **1eaf14a4**, Ready in
  **17.58 seconds**; five POIs, two caves, 124 deposits, five astronauts.
- Exactly one Selene cargo site and four Aster locations. Both actual cargo
  astronaut bounding boxes have **zero collision overlaps** with Selene.
- Instance-based `ContentProvider:PreloadAsync({poi})`: all **13 mesh assets and
  one shared palette texture** returned Success.
- Runtime-report tests: **234 cases passed**.
- A temporary standard R15 Humanoid walked from outside to the central aisle
  through **both rear and side ramps**, with both MoveTo checks succeeding.
- Rojo 7.7.0 game build passed. See `studio-validation.json` and
  `runtime-placement-analysis.json` for evidence and measured clearances.

The earlier full map suite's seed-104729 scenery assertion remains unresolved:
it expects six resource-occluded decor omissions; this run reports three.
That unrelated assertion was not changed or rerun for this import.
Single-seed engine checks do not establish mobile device performance or all-seed
terrain exposure. The place has **not been published**.

## Rebuild

From the repository root:

```powershell
& 'C:/Program Files/Blender Foundation/Blender 4.4/blender.exe' --background --threads 8 --python assets/models/cargo-lander-12/build_lander.py
& 'C:/Program Files/Blender Foundation/Blender 4.4/blender.exe' --background --threads 8 --python assets/models/cargo-lander-12/verify_exports.py
& 'C:/Program Files/Blender Foundation/Blender 4.4/blender.exe' --background assets/models/cargo-lander-12/Selene_Cargo_12.blend --python assets/models/cargo-lander-12/export_colliders.py
```

The authoring script creates a separate background scene; it does not alter
an already-open Blender scene. `-- --skip-renders` skips preview generation.
Exports use base color only. Blender lighting, material metallic response,
and any emission are not claimed to reproduce automatically in Roblox.
