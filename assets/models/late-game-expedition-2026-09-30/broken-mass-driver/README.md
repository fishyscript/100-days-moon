# Broken Mass Driver

Editable static expedition POI, matching the approved industrial five-coil silhouette. Two parallel launch rails carry an abandoned freight sled. The final rail bay is ruptured and sags onto rubble; the last housing has an exposed shoulder and hanging casing. A maintenance canopy, leaning command tower, power cabinets and supported service trench deck complete the footprint.

One Blender unit is one intended Roblox stud. Source is Z up with ground anchor `(0, 0, 0)`; portable exports convert to Y up. Near geometry bounds are approximately `111.71 × 51.78 × 19.23` units. The lowest vertices are buried rubble at `Z=-0.727`; architectural supports sit on grade. No presentation ground, lamps or cameras appear in art exports.

| Deliverable | File | Triangles |
|---|---|---:|
| Editable source | `Broken_Mass_Driver.blend` | 64,436 |
| Near GLB | `Broken_Mass_Driver_Near.glb` | 64,404 |
| Near FBX | `Broken_Mass_Driver_Near.fbx` | 64,404 |
| Mid GLB | `Broken_Mass_Driver_LOD1.glb` | 23,173 |
| Far GLB | `Broken_Mass_Driver_LOD2.glb` | 3,760 |
| Collision proxy GLB | `Broken_Mass_Driver_Collision.glb` | 612 |

The near and mid exports retain twelve named subsystem meshes, including five distinct coils. Far geometry is purpose-built as five intact casing meshes and one bulk structure mesh. It preserves rails, coil apertures, load pod, canopy and tower without collapse-decimated armor holes. Use the separate collision proxy set regardless of visual LOD.

Materials use real `PaletteUV` coordinates and the packed 512-pixel `frontier-utility-palette.png`. The Blender presentation uses the repository's packed lunar regolith color, roughness and normal maps; presentation maps stay outside the art exports. The palette texture is embedded in GLB and FBX.

`collision-proxies.json` defines simple boxes and four closed wedge access ramps. `routes-sockets-footprint.json` defines the ground anchor, footprint, two ground approaches, the service route, crossovers and suggested salvage positions. The primary deck has 4.55 units of clear width. Crossovers stop at the track shoulder, clear the coil feet and launch rails, and do not claim a crossing over the rails. Collision proxies deliberately simplify the machinery; final CanCollide settings and avatar traversal belong to Studio integration.

Visuals: `preview-hero.png`, `preview-reverse.png`, `preview-overhead.png`, `preview-detail.png`, `preview-damage-detail.png`, `preview-reimport.png`, `preview-lod1.png`, `preview-lod2.png`.

Rebuild with Blender 4.4 background mode and `--threads 3 --python build.py`; use `-- --skip-renders` to skip presentation renders. Then run a fresh background process with `--threads 3 --python validate.py`. The build resolves presentation terrain maps from the same repository layout. `authoring-report.json` records counts and bounds; `roundtrip-validation.json` records source and fresh near/mid/far/FBX/collision imports, UVs, material names, packed image resolution, mesh names, SHA-256 hashes, finite geometry and zero-area triangle checks. Validation exits with failure if a required check fails.

Final offline audit: **PASS**. Near GLB and FBX bounds match source within 0.000002 units. Every art export preserves UVs and packed palette images; source and all five fresh export imports have zero zero-area triangles. The modeler inspected all eight renders and repaired the buried tower transform, coil-to-rail clearance, crossover placement, weak rail rupture and far armor holes.

No Studio import/play test, runtime registration, loot logic, animation, publication or source-code integration is included. Gameplay socket positions are suggested metadata only.
