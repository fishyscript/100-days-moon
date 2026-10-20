# MK5 Aegis Spire

Status: **unfinished reference-matching draft; the required all-view 0.92 gate is not met**.
The exports and animation setup are verified, but this is not an exact or approved replica.

## Geometry

- Bounds: [-7.566, -7.566, 0.0] to [7.566, 7.566, 18.08].
- Dimensions: [15.132, 15.132, 18.08] studs; 18638 triangles; 53 mesh objects.
- Collection MK5. Origin at ground center, +X right, -Y front, +Z up.
- One material per object. Exact MK1 palette from ../palette.json; no new colors.
- Wide two-segment chamfers, applied weighted normals and triangles. No textures.
- Crystal clearance above highest spire tab: 0.300 stud.

## Comparison

| View | Silhouette IoU | 0.92 gate |
|---|---:|---|
| front | 0.771279 | BELOW TARGET |
| back | 0.789567 | BELOW TARGET |
| left | 0.733051 | BELOW TARGET |
| right | 0.717911 | BELOW TARGET |
| top | 0.934163 | PASS |
| three-quarter | 0.823673 | BELOW TARGET |

All six cameras are orthographic. Alignment and IoU are the unchanged parent
gen_kit.compare: uniform longest-bounding-dimension fit and centering.
The table uses the reference notes' chroma/darkness mask with boundary-padded
flood filling. The original MK1 mask is also run unchanged and preserved:

| View | Original MK1-mask IoU |
|---|---:|
| front | 0.706619 |
| back | 0.806533 |
| left | 0.361528 |
| right | 0.734331 |
| top | 0.935687 |
| three-quarter | 0.817266 |

MK1's flood fill starts at pixel (0,0); on the left reference that seed is
classified as foreground, so its filled mask includes most of the background.
The notes-mask result is therefore explicitly separate. Both versions fail the
overall gate. See compare.json and raw-mk1-mask/; root compare PNGs use the notes mask.
Reference / render / 50% overlay; masks saved separately. No image distortion,
mask dilation or per-camera geometry. IoU does not measure internal details.

## Remaining differences and reference conflicts

- The 0.92 all-view gate is not met. This is an unfinished reference-matching draft, not an approved exact replica.
- Master-led footprint is 15.132 by 15.132 studs. Front implies 19.411 studs wide and sides 19.354 deep at 18.08 height. The delivered draft is about 22 percent narrower; its elevation silhouettes are visibly too slender.
- Master lower silhouette still differs: near pylon is too far left, left pylon too low in projection, and anchor feet/tongues differ in outline, size, and corner mapping. The far pylon is too occluded.
- Housing slopes and shoulders are too broad and continuous, with fewer visible panel seams. Some lower sand armor remains occluded; shoulder/vent intersections and the two tier outlines do not register exactly.
- Front/side imply square footprint; top reference width/depth is 1.0565. Authored footprint is square. Back reference normalized width is 3.7 percent narrower than front.
- Spire is yawed 20 degrees to favor the master. Front elevation therefore has asymmetric channel, brace, plate and central-vent presentation relative to its reference.
- Tall braces, short sand plates, sage rails, cyan channel lengths/widths, taper and fastener positions remain approximate. The master-visible seven frame bolts are authored, but matching visibility/occlusion is not certified.
- Two hoses and four ferrules are present, but hose curvature, spacing, end angles and fitting thickness differ from master and sides.
- Ring diameters are close in the master, but ellipse openings, vertical positions, inclination and segment/joiner placement differ. Rings are fixed planar geometry with 16/12/10 joiners; reference joiner counts are not certified.
- Crystal facets, width/length ratio and apparent brightness differ. Elevations show a 26-27 percent-height diamond versus about 24 percent in the master; this crystal spans 27.65 percent of rest height.
- Tip collar window arrangement and upright-tab shape differ. Clear separation is geometrically enforced, but projected separation varies with occlusion.
- Crystal-to-tip clearance is 0.30 stud. Master appears near-contact; selected explicit safety gap is 0.30 stud above highest tip tab.
- True top view occludes vertical clearance. Crystal is not offset to manufacture a visible top-view gap.
- Intake hood depth/bevel, guard proportions, sill projection, indicator position and panel screw placement differ. The aperture uses a dark recess surface rather than a boolean interior cavity.
- The 3/4/2 vent counts are preserved, but right-side panel orientation and exposure do not match front and side references simultaneously; center vent height and width differ.
- Pylon caps, armor faces, cyan band thickness and bolt locations differ. Top reference shows a broad top-facing cyan rim; model retains the master's side emitter band.
- Top spire/ring axis is centered; reference axis is about 45-50 pixels rearward (4-5 percent of depth). Top rings/rails/caps and intake exposure differ even where silhouette IoU passes.
- Rear service panel and hidden radial armor follow the back/side interpretation; fine plate boundaries and fastener positions remain approximate and are not approved by the master alone.
- MK1 palette is reused verbatim. Lighting, cyan facet shading and highlights differ from the generated references.

## Animation pivots

| Object | Group | Pivot XYZ | Motion |
|---|---|---|---|
| `GEN_Anim_PylonLight_1_Neon` | PylonLight_1 | [-5.889, -5.889, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_2_Neon` | PylonLight_2 | [5.889, -5.889, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_3_Neon` | PylonLight_3 | [5.889, 5.889, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_4_Neon` | PylonLight_4 | [-5.889, 5.889, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_SpireStrip_Neon` | SpireStrip | [0.0, 0.0, 9.0] | pulse emission across tower channels; no scale |
| `GEN_Anim_IntakeFlap_Charcoal` | - | [0.0, -6.075, 2.64] | hinge 0 to +25 degrees about local X; front edge lowers |
| `GEN_Indicator_Low_Neon` | - | [2.89, -5.646945, 3.241683] | emission enable bottom to top with power level |
| `GEN_Indicator_Medium_Neon` | - | [2.89, -5.498281, 3.513711] | emission enable bottom to top with power level |
| `GEN_Indicator_Full_Neon` | - | [2.89, -5.349617, 3.785739] | emission enable bottom to top with power level |
| `GEN_Anim_EmitterStrip_Neon` | EmitterStrip | [0.0, 0.0, 12.22] | pulse emission in tip collar windows |
| `GEN_Anim_Core_Neon` | - | [0.0, 0.0, 15.58] | hover bob +0.00 to +0.18 stud along local Z; slow spin about local Z |
| `GEN_Anim_Ring_1_Charcoal` | Ring_1 | [0.0, 0.0, 12.36] | spin about local Z / own normal; positive direction |
| `GEN_Anim_Ring_1_Neon` | Ring_1 | [0.0, 0.0, 12.36] | follow same Ring group rotation and pivot; pulse emission |
| `GEN_Anim_Ring_2_Charcoal` | Ring_2 | [0.0, 0.0, 14.88] | spin about local Z / own normal; negative direction |
| `GEN_Anim_Ring_2_Neon` | Ring_2 | [0.0, 0.0, 14.88] | follow same Ring group rotation and pivot; pulse emission |
| `GEN_Anim_Ring_3_Charcoal` | Ring_3 | [0.0, 0.0, 16.700001] | spin about local Z / own normal; positive direction |
| `GEN_Anim_Ring_3_Neon` | Ring_3 | [0.0, 0.0, 16.700001] | follow same Ring group rotation and pivot; pulse emission |

Local axes and full rest matrices are in pivots.json. Rings rotate around their
local Z, which is their plane normal; both colors have the identical pivot and axes.
anim-check.png is a four-frame strip of actual keyed Blender frames 1, 9, 13, 25,
with front and rear rows so rear pylon pulses are exposed. Frame 13 reaches the
full +0.18-stud crystal bob; animated peak height is 18.26 studs (rest is 18.08).
Keys, actions and demo materials were removed before saving.

## Export verification

FBX and GLB were reimported separately and verified for names, counts, total and
per-object triangles, bounds, origins, materials and complete animation rest
matrices. Saved blend reopened with no animation or unapplied modifiers.
See mesh-report.json. No Studio import or Roblox runtime verification.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk5/run_mk5.py
```

Iteration: add --quick --low-memory --compare-only (640px/16 samples, no denoiser).
Default final evidence: 1000px/48 samples with denoising. --low-memory at final
resolution uses the MK1 128-sample path. --geometry-only skips PNGs.
All caches, config, logs and temp files stay in mk5/. Shared helpers are imported
read-only with bytecode writing disabled. No dependencies installed.

Sources: supplied MK5 reference PNGs and notes.md; parent MK1 build_mk1.py,
gen_kit.py, palette.json and README.md. Geometry and results: build_mk5.py,
kit_mk5.py, compare.json, pivots.json, mesh-report.json.

## Fix pass rejected (2026-10-20, overnight)

A later fix pass widened the platform and restyled the housing; it lowered the
master three-quarter IoU from 0.824 to 0.733 because the spire and crystal read
too small. The reviewing agent restored this version by rebuilding from
`before-fix/build_mk5.py`. The rejected script, README, scores and master
comparison are kept in `rejected-fixpass/` for reference.
