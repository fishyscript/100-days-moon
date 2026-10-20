# MK5 Aegis Spire

Status: **unfinished reference-matching draft; the required all-view 0.92 gate is not met**.
The exports and animation setup are verified, but this is not an exact or approved replica.

## Geometry

- Bounds: [-9.7, -9.7, 0.0] to [9.7, 9.05, 18.08].
- Dimensions: [19.4, 18.75, 18.08] studs; 17688 triangles; 55 mesh objects.
- Collection MK5. Origin at ground center, +X right, -Y front, +Z up.
- One material per object. Exact MK1 palette from ../palette.json; no new colors.
- Applied edge bevels, weighted normals and triangles; no textures or unapplied modifiers.
- Near-vertical lower belt plus two separate inward armor steps; 48 closed housing plates with visible seams.
- Bolder ring rails, 12/10/8 joiners, four broad cyan pylon rims, enlarged guards/indicator, grounded hose pedestals.
- Four anchor feet follow the master-visible front/side arrangement; square platform tiers and four stepped corner seats support the pylons.
- Crystal clearance above highest spire tab: 0.300 stud.

## Comparison

| View | Before fix | After fix | 0.92 gate |
|---|---:|---:|---|
| front | 0.771279 | 0.857343 | BELOW TARGET |
| back | 0.789567 | 0.813751 | BELOW TARGET |
| left | 0.733051 | 0.772476 | BELOW TARGET |
| right | 0.717911 | 0.751017 | BELOW TARGET |
| top | 0.934163 | 0.920154 | PASS |
| three-quarter | 0.823673 | 0.733254 | BELOW TARGET |

All six cameras are orthographic. Alignment and IoU are the unchanged parent
gen_kit.compare: uniform longest-bounding-dimension fit and centering.
The table uses the reference notes' chroma/darkness mask with boundary-padded
flood filling. The original MK1 mask is also run unchanged and preserved:

| View | Original MK1-mask IoU |
|---|---:|
| front | 0.764201 |
| back | 0.826541 |
| left | 0.423719 |
| right | 0.769498 |
| top | 0.920442 |
| three-quarter | 0.729465 |

MK1's flood fill starts at pixel (0,0); on the left reference that seed is
classified as foreground, so its filled mask includes most of the background.
The notes-mask result is therefore explicitly separate. Both versions fail the
overall gate. See compare.json and raw-mk1-mask/; root compare PNGs use the notes mask.
Reference / render / 50% overlay; masks saved separately. No image distortion,
mask dilation or per-camera geometry. IoU does not measure internal details.

## Remaining differences and reference conflicts

- This fix pass remains an unapproved reference-matching draft. The all-view 0.92 gate and exact visual match are not achieved.
- Rest width is now 19.4 studs versus 15.132 before. The square platform tiers remain square; asymmetric master-led feet give an overall depth of 18.75. This wider physical footprint improves elevation proportions but reduces master-view silhouette agreement at the unchanged orthographic camera.
- The mesh has not resolved the proportions indicated by the master and front views. Camera projection and physical proportions remain uncertain; all comparison cameras and mask/alignment rules are unchanged from before-fix.
- The lower housing now has a near-vertical segmented belt, two separate inward shoulder steps, 48 closed armor panels and recessed seams. Shoulder slopes, terrace widths and the transition around the proud sand plates still differ from the master.
- The two charcoal tiers, chamfers, orange housing belt and pylon bands are rebuilt/exposed. Four stepped corner seats now support the pylons down to ground. Platform overhang, corner-seat contours and four anchor-foot positions remain approximate.
- Spire yaw remains 20 degrees to expose the master's central channel. Front/back elevations therefore show asymmetric brace/channel presentation. The cyan channel and both center vent slots remain exposed after removing an unsuccessful nonlinear taper experiment.
- Rings have bolder stepped frames, continuous cyan inner/outer bands and 12/10/8 joiners. Their radii are 4.10/2.96/2.28 studs and centers are at Z 12.60/14.88/16.70. Exact projected ellipse, segment phase, thickness and heights still differ from the master; hidden joiner counts are inferred.
- The four clipped-square pylon caps now have broad top-facing cyan rims. Pylon height, front/side armor proportions and cap bevels remain approximate, especially the master's different near/far apparent sizes.
- Hoses have grounded supports and four ferrules, but curvature, end angles and thickness remain approximate. Vent counts are 3/4/2; side vent exposure and backing shapes still differ from the master/front references.
- Sand braces and short plates stand proud; brace widths/taper, rail lengths, seven visible main-bolt placement and occlusion still require visual refinement.
- Intake guards and three-bar indicator are larger and the display is upright. Hood bevel, sill projection and side-wall depth differ; the aperture is backed by a recessed dark surface rather than a boolean cavity.
- Crystal-to-highest-static-tip clearance remains exactly 0.30 stud, with +0.18-stud demonstrated bob. Master appears near-contact. Crystal width/faceting, glow and tip window/tab shapes remain approximate.
- The shared MK1 palette is unchanged. Material shading and cyan saturation differ from the master, and hidden/rear plate details remain interpretations rather than established master geometry.

## Animation pivots

| Object | Group | Pivot XYZ | Motion |
|---|---|---|---|
| `GEN_Anim_PylonLight_1_Neon` | PylonLight_1 | [-7.55, -7.55, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_2_Neon` | PylonLight_2 | [7.55, -7.55, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_3_Neon` | PylonLight_3 | [7.55, 7.55, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_PylonLight_4_Neon` | PylonLight_4 | [-7.55, 7.55, 4.12] | pulse emission; fixed geometric band |
| `GEN_Anim_SpireStrip_Neon` | SpireStrip | [0.0, 0.0, 9.0] | pulse emission across tower channels; no scale |
| `GEN_Anim_IntakeFlap_Charcoal` | - | [0.0, -6.4, 2.64] | hinge 0 to +25 degrees about local X; front edge lowers |
| `GEN_Indicator_Low_Neon` | - | [3.179, -6.763426, 3.132017] | emission enable bottom to top with power level |
| `GEN_Indicator_Medium_Neon` | - | [3.179, -6.731505, 3.470515] | emission enable bottom to top with power level |
| `GEN_Indicator_Full_Neon` | - | [3.179, -6.699585, 3.809013] | emission enable bottom to top with power level |
| `GEN_Anim_EmitterStrip_Neon` | EmitterStrip | [0.0, 0.0, 12.22] | pulse emission in tip collar windows |
| `GEN_Anim_Core_Neon` | - | [0.0, 0.0, 15.58] | hover bob +0.00 to +0.18 stud along local Z; slow spin about local Z |
| `GEN_Anim_Ring_1_Charcoal` | Ring_1 | [0.0, 0.0, 12.6] | spin about local Z / own normal; positive direction |
| `GEN_Anim_Ring_1_Neon` | Ring_1 | [0.0, 0.0, 12.6] | follow same Ring group rotation and pivot; pulse emission |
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

Iteration: add --quick --low-memory --compare-only (640px/16 samples, no denoiser); --focus renders front/master only.
The launcher limits Blender to two threads. Before-fix metrics/source/evidence are retained in before-fix/.
Default final evidence: 1000px, up to 48 samples with denoising; adaptive sampling
uses threshold 0.10 and at least 8 samples to limit CPU use. --low-memory at final
resolution uses the MK1 128-sample path. --geometry-only skips PNGs.
All caches, config, logs and temp files stay in mk5/. Shared helpers are imported
read-only with bytecode writing disabled. No dependencies installed.

Sources: user MK5 fix-pass brief (2026-10-20), supplied MK5 reference PNGs and notes.md; parent MK1 build_mk1.py,
gen_kit.py, palette.json and README.md. Geometry and results: build_mk5.py,
kit_mk5.py, compare.json, pivots.json, mesh-report.json.
