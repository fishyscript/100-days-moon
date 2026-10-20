# MK3 Exposed Core

Measured reconstruction; **not an exact reference match and not art-approved**.
Source authority: `../../../concepts/shield-generator-2026-10-19/mk3/notes.md`
and its six reference PNGs. Master, front, agreeing sides, then top govern conflicts.

## Asset

- Bounds: [-6.1835, -5.6065, 0.0] to [6.1835, 5.6065, 11.03] studs.
- Dimensions: [12.367, 11.213, 11.03] studs; 11,866 triangles; 48 MeshParts.
- One material per mesh, collection MK3, front -Y, up +Z, ground centre origin.
- MK1 palette `../palette.json` used verbatim; no new colours and no MK3 palette override.
- Two-segment major bevels, baked weighted normals, no textures.
- Blender, FBX and GLB verified by fresh reimport: names, per-object triangle counts,
  bounds, materials, origins and full animation pivot matrices all pass.
- No Studio work, no game code changes, no commit.

## Evidence

| View | Raw silhouette IoU | 0.92 gate |
|---|---:|---|
| front | 0.929623 | PASS |
| back | 0.910503 | BELOW TARGET |
| left | 0.925938 | PASS |
| right | 0.923666 | PASS |
| top | 0.890701 | BELOW TARGET |
| three-quarter | 0.854710 | BELOW TARGET |

`compare.json`, `compare-*.png` and `mask-*.png` retain the unmodified MK1 comparison
method (uniform bounding-box fitting only). A high silhouette score is not a
detail-accuracy claim. Reference | model | 50% overlay. No floor/shadow in masks.
Final resolution 1000 px, 48 Cycles samples, denoising on.
Six orthographic cameras; parameters are recorded in compare.json.

## Moving parts

| Group | Pivot XYZ studs | Single-material objects |
|---|---|---:|
| Core | [0.0, 0.0, 7.585] | 1 |
| Ring_1 | [0.0, 0.0, 7.66] | 3 |
| Clamp_1 | [-2.43, -2.28, 4.01] | 4 |
| Clamp_2 | [2.43, -2.28, 4.01] | 4 |
| Clamp_3 | [2.43, 2.28, 4.01] | 5 |
| Clamp_4 | [-2.43, 2.28, 4.01] | 5 |
| Hose_1 | [-4.25, 1.1, 4.06] | 1 |
| Hose_2 | [4.25, 1.1, 4.06] | 1 |
| IntakeFlap | [-0.8, -4.5, 1.47] | 1 |
| Indicator_Low | [1.98, -4.994758, 1.997718] | 1 |
| Indicator_Medium | [1.98, -4.933736, 2.301653] | 1 |
| Indicator_Full | [1.98, -4.872714, 2.605588] | 1 |

`pivots.json` includes every member, full rest matrix, local axes and motion.
Core hovers/spins about Z. Ring_1 includes frame, neon and radial bolts at one
pivot. Each clamp's tangent local X hinge opens outward; coloured pad, bolts and
marks follow the same pivot. Intake flap hinges about X. Three indicator bars
have independent brightness. `anim-check.png` records actual keyed Blender
frames 1/9/17/25; all keys are removed and the rest pose re-opened and checked.
Ring inner radius minus core circumradius: 0.954 studs.
Ring bottom to highest clamp: 1.060 studs.
In elevation the ring's near arc necessarily occludes the crystal; physical air
clearance is distinct from projected overlap.

## Remaining visible differences

- References are not mutually exact projections: front/side footprint W/D is 1.1009-1.1049; top W/D is 1.0292 (6.97-7.36% disagreement). The model follows front and sides.
- Reference elevations show rear pads above front pads and visible foot/deck tops despite dead-level prompts; four identical-height physical clamps cannot reproduce those occlusions exactly.
- The top reference crystal and ring occupy a different fraction of the footprint from master/front; master/front proportions govern the model.
- The top intake is only about 4% of footprint left of centre versus about 7% in the front; the model uses the front offset.
- Ring centre inferred from front is Z 7.64 studs; back/side imply about 7.86 (0.22 higher). The authored ring is Z 7.66. Side base/rim top is about 0.35 studs higher in the images than front.
- Front crystal width is about 3.19 studs; side width is about 3.04. A regular hexagon matching the front gives only 2.77 in side view. The six-sided model uses a 1.10 Y cross-section factor, retaining master/front width; its overhead hexagon therefore differs from the top image.
- Hose base positions conflict: top places them around the side midpoints; side elevations place them about 3.3 studs toward the rear. Authored bases are Y +1.10, joining the rear clamps. Side hose silhouette and top bend locations remain different.
- Master projection remains approximate: lower-body perspective, ring ellipse, crystal framing and foot-lug positions do not all register under one physical camera. Raw IoU is reported without image warping.
- The model ring/connector assembly and crystal occupy less overhead area than the top reference. The reference top uses a larger relative emitter assembly than front/master.
- The front indicator is partly visible from directly above because its supporting wall is sloped; the generated top reference hides it despite showing the sloped front edge.
- Rim panel segmentation, hidden bolt schedule, foot pocket outlines, clamp marks, hose bends, canopy corners and small bevel highlights are inferred approximations.
- MK1 palette is reproduced exactly; reference illumination, crystal colour gradients, glow, specular highlights and shadowing are not identical to flat material renders.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk3/run_mk3.py
# Light iteration, same mesh, 640 px / 16 samples:
python -B assets/models/shield-generator/mk3/run_mk3.py --quick --low-memory --compare-only
# Full resolution without the denoiser, matching MK1's memory-safe final path:
python -B assets/models/shield-generator/mk3/run_mk3.py --low-memory
```

Launches Blender 4.4 `--factory-startup --background --python build_mk3.py`.
All runtime/temp/config/log files stay in mk3/. A memory allocation failure
retries unchanged settings after 45 seconds. `--geometry-only` refreshes meshes
and export reports only; rendered evidence must be regenerated after geometry edits.
Sources: build_mk3.py, kit_mk3.py, mesh-report.json, pivots.json, compare.json.

## Independent artifact audit

Run after rebuilding:

```powershell
python -B assets/models/shield-generator/mk3/verify_mk3.py
```

This checks exported binary geometry, MK1 palette values, part-component counts,
all source hashes, saved rest transforms, sampled motion clearances and independent
IoU recounts. `verification-mk3.json` keeps technical acceptance separate from
the failed visual acceptance gate. It also composites only the comparison model
backgrounds to neutral gray using the saved masks; object pixels and mask scores
are unchanged.

Hose animation rotates and stretches each hose along its endpoint chord. Connection
centres were checked at the four rendered demo frames; continuous tangent alignment
and physically flexible deformation were not verified.

The additional headless camera search in `camera-fit/cpu-results.json` did not
find a camera-only solution at 0.92. Its low-resolution projection scores are
diagnostics, not replacements for the six final full-resolution comparison scores.

### Final visual review

- The master render remains wider and shorter in projection, with different near-foot positions, ring ellipse and crystal framing.
- The crystal is paler and flatter than the reference: top facets have weaker contrast, the lower point is darker, and the six overhead triangular facets are largely washed out.
- The ring's luminous band/top strip, connector silhouettes and bolt profiles do not exactly match the reference thicknesses.
- Clamp beams and feet are broader/simpler; yellow hooks read as flatter top bars rather than the reference's thicker angled caps. Rear-arm overlap and shallow marks differ.
- The central seat has a simpler profile and fewer visible interior facet details.
- Hose bases, bend shapes and coupling orientations differ, especially in the side and top views.
- Foot-lug pocket outlines, slopes, bevels and anchor seating differ.
- Intake opening proportions, canopy corners, sill/lip profile and guard thickness differ; the guards read narrower.
- Indicator placement, fastener appearance and bar highlights differ. Part of the indicator remains visible overhead.
- Vent plate angles/placement, rim segmentation, panel seams and small fastener positions do not register exactly.
- The orange stripe reads lower/darker in some views; the overall lighting, neon saturation, gloss, bevel highlights and shadows differ.
- Overhead, the ring/core assembly occupies less area relative to the base; the model footprint and stretched six-sided crystal differ from the top reference.
