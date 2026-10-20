# Shield generator MK1 - measured reconstruction

**Status: pass 2 built and export-verified; NOT an exact reference match.**
Side-profile depth replaces the earlier square footprint. All six raw silhouette
scores and remaining visible differences are listed below. Not art-approved.

## MK1 build

- Bounds: `[-5.0, -3.595, 0.0]` to `[5.0, 3.595, 8.85]` studs.
- Dimensions: **10.000 X x 7.190 Y x 8.850 Z studs**.
- **7,984 triangles; 31 mesh objects**, each with exactly one material.
- Collection `MK1`; model ground origin `(0,0,0)`, front `-Y`, up `+Z`.
- Two-segment large-edge bevels and applied weighted normals; small trim uses simpler chamfers.
- No textures, grime, external dependencies or game code.
- `MK1_Preview` contains cameras, area lights and a ground plane excluded from exports/reports.

Sources: `build_mk1.py`, `mesh-report.json`, `palette.json`, `pivots.json`.

## Four approved resolutions

1. **CHANGED in pass 2 by reviewer instruction:** 10 x 7.19 stud footprint.
   Left/right profiles and the master agree on a shallower body; the square top
   reference is the outlier. Mirrored side landmarks govern Y positions and
   slopes. Overhead layout is compressed to the revised depth. Width and
   front-derived height remain unchanged. The raw square-top IoU is still reported.
2. Three-bar indicator on the front face, right of the intake.
3. Front-left vent has exactly three slots on the front face. Each side vent has four.
4. Overall feet-to-feet X width is 10 studs. The reference front silhouette measures
   1228 x 1086 pixels (soft shadow excluded),
   giving about 8.844 studs projected height.
   Authored physical height is 8.85 studs, rather than the preliminary 9.2 estimate.

The master is preferred over the front for other conflicts, followed by remaining
views. A single `MODEL_SCALE` at the top of `build_mk1.py` uniformly scales geometry,
origins, camera placement and lights. Source: user brief and supplied concept PNGs.

## Rebuild headlessly

```powershell
python -B assets/models/shield-generator/run_mk1.py
```

The launcher runs Blender 4.4 with `--factory-startup --background --python
build_mk1.py`; config, extension, temp and log paths stay under this folder.
`--quick` uses 640px/16 samples; the default uses 1000px/48 samples.
`--low-memory` uses 1000px/128 samples without OpenImageDenoise and four render
threads. The final evidence used 128 samples with denoising off.
This option avoids the observed denoiser allocation failure at 98% host memory
use (296 MiB available); it preserves resolution and mesh detail. The failure
log is retained as `pass2-denoiser-failure.log`.
`--geometry-only` skips rendered evidence and therefore does not refresh the PNGs,
comparison scores or this README. The default rebuild refreshes all deliverables.

`pass1/` preserves the prior source, comparisons and reports for the before values.
`pass2-measurements.json` records manual reference landmarks and chamfer estimates.
`--quick --compare-only` renders six diagnostic comparisons without final exports.
It leaves the final mesh/pivot/palette reports alone. Use `--compare-only --legacy-cameras`
for the original-camera control; its PNGs are isolated in `pass2-fixed-camera/`.
Run `python -B assets/models/shield-generator/verify_mk1.py` after a full build.

The interrupted 23:09 log is preserved in `pass2-resume-baseline/mk1-build.log`.
It ends at the first render's sample 1/16 with no Python exception. The identical
command completed on resumption; interruption is consistent with the evidence,
but the original termination cause is not recoverable from that log.

`gen_kit.py` contains reusable beveled boxes, chamfered/tapered lofts, rings,
hoses, bolts, single-material grouping, pivot reporting, PNG sheets, masking and
IoU tools. `fit_mk1.py` is an optional read-only camera-angle diagnostic; its
silhouette-only optimum is not used to disguise mismatched detail projections.

## Comparison evidence

| View | Before IoU | After IoU | 0.92 gate |
|---|---:|---:|---|
| front | 0.937621 | 0.926079 | PASS |
| back | 0.941378 | 0.926156 | PASS |
| left | 0.678873 | 0.947070 | PASS |
| right | 0.667071 | 0.940971 | PASS |
| top | 0.920243 | 0.709330 | BELOW TARGET |
| three-quarter | 0.840354 | 0.907656 | BELOW TARGET |

Sources: `compare.json`, `compare-<view>.png`, `mask-<view>.png`.
Reference is left, render is centre, 50% overlay is right. Each silhouette is
uniformly fitted by its longest dimension and centred. There is no anisotropic
warp. Transparent model masks exclude floor/shadow; reference segmentation uses
colour/darkness and fills only small highlight holes, preserving hose air gaps.
The five tracing cameras are orthographic. Front/back elevation changes from
1.5 to 3.5 degrees to match the visible hood/foot tops; side/top angles stay fixed.
`pass2-fixed-camera.json` preserves a control against all original camera angles.
The master uses
a 58mm perspective camera at distance 25, azimuth 25 degrees, elevation 20.5
degrees. Its roof and foot edges imply different apparent elevations, unlike an
orthographic image. Front/back and three-quarter scores include camera
corrections as well as geometry changes. No view clips the model. IoU measures silhouette,
not detail accuracy. The six generated references are not consistent CAD views.

- Left: reference depth 7.187 studs; authored 7.190.
- Right: reference depth 7.106 studs; authored 7.190.

## Pass 2 geometry and material corrections

- Side landmarks replace blanket Y scaling, preserving circular hoses, fasteners
  and the approximately 1.76-stud emitter depth.
- Main housing chamfer: 0.24 studs, bottom 0.101; main shell corner bevel request:
  0.22 (overlap-clamped locally); hood: 0.12; guards: 0.12. Two segments on
  these edges and applied weighted normals. Manual plinth top transition spans
  0.18 studs with two segments.
  BMesh bevels explicitly use profile 0.5; Blender 4.4's default 0.0 produced
  the stepped guard/hood outlines in the interrupted pass-2 previews.
- Thick plinth rises to 1.02. Feet span 1.44 X by 1.56 Y with raised nests
  to approximately 1.10; four yellow hex bolts are exposed above the chamfered foot blocks.
  Their pocket rims are continuous mitred surfaces, replacing intersecting slabs.
- A small sage step supports the housing bottom chamfer. Front-right cover
  outline removed; one seam and one upper screw retained.
- Hose diameter 0.58, collars at both ends and chamfered square sockets.
- Bezel outer radius 1.82, inner opening 1.24-1.25; six face bolts and metal
  inner lip. The core remains one separate Neon dome, radius 1.09.
- Embedded fastener backs omit an invisible chamfer to fund the 48-sided bezel
  and dome. Dark panel screws and brighter bezel bolts use separate materials.
- Smooth radial normals preserve dome/hose curvature; flat panels retain baked
  weighted normals. Small emitter lower-edge notches match the rear/side views.
- Orange stripe spans Z 1.45-1.85, clipped to the actual beveled shell triangles
  around all faces and hidden by the intake/indicator where appropriate.

Sources: `build_mk1.py`, `gen_kit.py`, `pass2-measurements.json`, comparison PNGs.

## Remaining visible differences

- Top reference retains a square footprint; the approved 7.19-stud depth deliberately produces a shallower overhead silhouette.
- Three-quarter housing, shoulder and plinth projections do not register exactly; the rendered body reads slightly taller and the reference camera is only approximated.
- Housing chamfer bands and the stepped shoulder contour remain approximate; generated highlights do not all describe consistent planar geometry.
- Foot nest wall shapes, intake hood corner profiles and tray thickness differ in small details.
- Panel seam trajectories, screw offsets, grille proportions and some collar facets remain approximate.
- The single Neon core has a physical shallow dome and metal inner lip; its cyan falloff and specular highlight differ from the reference.
- Flat materials and soft render lighting do not reproduce reference grain, fine edge highlights or every shadow.

Sources: inspected comparisons and `compare.json`; these limitations are retained
instead of labelling a visual approximation exact.

## Animation-ready parts and rest pivots

| Object | Pivot XYZ, studs | Suggested motion |
|---|---|---|
| `GEN_Anim_Core_Neon` | (0.000000, -2.457107, 5.909551) | pulse uniform scale 1.0 to 1.08 and brightness |
| `GEN_Anim_EmitterStrip_Neon` | (0.000000, -1.877000, 8.490000) | pulse brightness; optional scale local X |
| `GEN_Anim_IntakeFlap_Charcoal` | (0.000000, -2.495000, 1.620000) | hinge 0 to +30 degrees about local X; positive lowers the front edge; stop before plinth contact |
| `GEN_Anim_Bezel_Charcoal` | (0.000000, -2.163606, 5.880000) | optional service removal along local Z or rotation about local Z; six bolts follow |
| `GEN_Indicator_Low_Neon` | (2.670000, -2.561088, 2.057412) | brightness enable bottom to top with power level |
| `GEN_Indicator_Medium_Neon` | (2.670000, -2.506183, 2.291047) | brightness enable bottom to top with power level |
| `GEN_Indicator_Full_Neon` | (2.670000, -2.451278, 2.524682) | brightness enable bottom to top with power level |

`pivots.json` includes orthonormal local axes and complete rest matrices. The
bezel's six bolts are a separate material object parented to it; in Roblox, move
that follower with the bezel. No gameplay animation or Studio work is included.

`anim-check.png` contains actual renders of keyed frames 1, 9, 17 and 25: flap
0 to 30 degrees, core 1.0 to 1.08, strip pulse, then low/medium/full bars enabled
in order. The blend is saved at rest after keys/actions and temporary animated
materials are removed. Reopening the saved blend verifies zero actions, no
object/material animation, no unapplied modifiers, matching rest matrices, and
centred origins for every pulse/bar object. Sources: `pivots.json`, `mesh-report.json`.
The thicker pass-2 slab intersects the old 35-degree flap travel. The demo and
suggested range now stop at 30 degrees; `pivot-export-check.json`
records a sampled clearance audit of every integer degree against the actual
saved plinth mesh. This is offline Blender evidence, not a Roblox runtime test.

## Exports and files

- `Shield_Generator_MK1.blend`: rest-pose authoring scene.
- `Shield_Generator_MK1.fbx`: Z up / -Y forward, applied geometry, retained nodes/origins/materials.
- `Shield_Generator_MK1.glb`: standard glTF Y-up conversion; Blender reimport restores Z-up coordinates.
- Both reimports pass object names/counts, per-object/total triangles, bounds,
  origins, material names, one material per mesh, bezel-bolt hierarchy and no actions.
- `mk1-three-quarter.png`, `mk1-sheet.png`, `compare-*.png`, `anim-check.png`: visual evidence.
- `palette.json`, `pivots.json`, `mesh-report.json`, `compare.json`: measured metadata.

The exports use one authored unit per stud; Roblox importer scale/material/custom
pivot behaviour has not been tested because this job explicitly excludes Studio.
Material names and JSON identify intended Roblox materials; interchange PBR
materials are not a native Roblox enum assignment.

## Rejected earlier sample - preserved

**REJECTED:** `sample_mk1.py`, `sample-mk1-hero.png`, `sample-mk1-turn.png`,
`Shield_Generator.blend`. They belong to the earlier cage/column/dish design and
are retained unchanged for history. `run_sample.py`, old helper copies,
`verification.json` and `build.log` also refer to that rejected sample.
Do not use their old 10 x 10.7 x 11.8 dimensions or claims for this MK1 build.

No commit, push, Studio work, src edits or docs edits were performed for this build.
