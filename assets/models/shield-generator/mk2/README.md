# MK2 Reinforced shield generator

Measured reconstruction; not an exact reference match or art-approved asset.

## Geometry

- Bounds `[-5.44, -3.555, 0.0]` to `[5.44, 3.555, 9.67]`.
- Dimensions **10.88 x 7.11 x 9.67 studs**.
- **9998 triangles, 32 single-material mesh objects**, collection `MK2`.
- Origin ground centre; front -Y, up Z; one unit per stud. `MODEL_SCALE` uniformly scales the model.
- MK1 material names/colours reused directly from `../palette.json`; `palette.json` adds only sampled window glass.
- Applied two-segment family bevels, weighted panel normals and triangulation. No textures.
- FBX and GLB fresh-scene reimports verify names/count, triangles, bounds, origins and material names.
- Saved blend reopened: no animation/actions/modifiers; rest matrices match `pivots.json`.

Sources: `build_mk2.py`, `kit_mk2.py`, `mesh-report.json`, reference `mk2/notes.md`.

## Comparison

| View | IoU | 0.92 gate |
|---|---:|---|
| front | 0.950198 | PASS |
| back | 0.964443 | PASS |
| left | 0.933639 | PASS |
| right | 0.930695 | PASS |
| top | 0.942790 | PASS |
| three-quarter | 0.927287 | PASS |

`compare-*.png`: reference, render, 50% overlay. Same unchanged MK1 segmentation
and uniform longest-dimension alignment, preserving hose air holes. No image warping.
IoU measures silhouette only. Five tracing cameras are orthographic; master uses 118.25mm perspective at distance55, azimuth26/elevation20 degrees. Glass is opaque only in the physical coverage mask, transparent in beauty renders.

## Animation

| Object | Pivot XYZ studs | Motion |
|---|---|---|
| `GEN_Anim_Core_Neon` | [0.0, -0.76, 6.76] | pulse brightness and uniform scale 1.0 to 1.035; local Z up |
| `GEN_Anim_IntakeFlap_Charcoal` | [0.0, -2.605, 1.53] | hinge local X from 0 to +25 degrees; positive lowers front lip |
| `GEN_Indicator_Low_Neon` | [2.817986, -2.391794, 2.048754] | brightness enable bottom to top with power level |
| `GEN_Indicator_Medium_Neon` | [2.796726, -2.344169, 2.30347] | brightness enable bottom to top with power level |
| `GEN_Indicator_Full_Neon` | [2.775465, -2.296544, 2.558185] | brightness enable bottom to top with power level |

`anim-check.png` renders actual keyed frames 1/9/17/25, then all keys are removed.
The cap has no cyan strip in the master, so no invented emitter strip is present.
Core local Z is up. Flap local X is its hinge. Indicator axes follow its face.
No Studio or Roblox animation/import acceptance is claimed.

## Remaining visible differences

- Rear rail conflict: model follows master/side glass-boundary rails at Y=-0.26. Back-view rear-face rails would require moving them about 1.5 studs rearward and rotating their bolt faces 90 degrees; the back render therefore lacks that view's two rear-facing yellow strips.
- Master has one large cap bolt on its visible side; generated sides show two. Model follows master: one per side.
- Top reference exposes vertical rail faces, indicator and an oversized rear sand ledge despite nominal overhead projection; true orthographic top render cannot reproduce those exposures.
- Intake hood top is Z=3.39 from front reference; the side reference implies approximately 3.82, a 0.43-stud conflict. Front/master priority keeps the lower hood; side hood silhouette is consequently lower.
- Master camera remains approximate: roof/top exposure, foot perspective and cabinet-to-base registration do not coincide exactly, despite passing silhouette IoU.
- Cabinet/window borders, cap lower-edge notches and sand corner transitions are simpler than the master. Side window reads flatter; core and collar highlights differ.
- Shoulder slopes and five-fin bank profiles differ; the far hose is more occluded in the model master view. Hose curvature/ferrule offsets are approximate.
- Front three-slot panel is squarer and smaller in projection; side grilles, panel seams, indicator tilt and bolt offsets are not pixel-aligned.
- Foot pocket rims/anchor heights, plinth facet breaks, intake jamb/lip profiles and local stripe foreshortening differ from the references.
- Exact inherited MK1 colours render less saturated than MK2's yellow/cyan reference appearance. Transparent glass, core emission, highlights and shadows differ; no textures or generated grain are reproduced.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk2/run_mk2.py
```

`--quick --low-memory --compare-only`: 640px/16-sample iterative comparisons.
Default: 1000px/48 samples with denoising, matching MK1 defaults.
`--low-memory`: 1000px/128 samples without denoising, same MK1 fallback.
`--geometry-only`: geometry/export checks only, does not refresh render evidence.
All temp/config/log files are confined to this folder. Parent helpers are read-only.
No commit, Studio work, src/docs edits or writes to another level.
