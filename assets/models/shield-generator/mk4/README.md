# Shield Generator MK4 / Projector

Built in Blender 4.4 headlessly. **Not an exact reference match.**
The 0.92 all-view gate is **NOT MET**.
The master `view-three-quarter.png` takes priority, then `view-front.png`.

- Bounds: [-4.58708, -3.540857, 0.0] to [4.58708, 3.085565, 12.15] studs.
- Dimensions: [9.17416, 6.626422, 12.15] studs; ground centre origin; front -Y, up +Z.
- 11,284 triangles; 44 mesh objects; one material each.
- Read-only family palette: `../palette.json`. No new colours or textures.
- MK1 `gen_kit.py` primitives, two-segment chamfers, weighted normals, hose/ferrule,
  foot-pocket, intake, stripe and indicator construction. No shared file edited.
- Collection `MK4` contains the export. `MK4_Preview` contains lights and cameras.
  Presentation renders use a clean neutral backdrop without a ground shadow.
- Shared palette and mesh-helper checksums are recorded in
  `fix-pass-protected-hashes.json`; the independent verifier checks they are unchanged.

## Fix-pass changes and measurements

Narrowed the tapered, chamfered housing and kept its controls, stripe and vents
attached to its surfaces. Body dimensions changed from
[9.94695, 4.874098, 2.4800000000000004] to
[8.156498, 4.48417, 2.232] studs. It is taller relative to its
width, not taller in absolute Z. The faceted core circumdiameter increased from
4.96 to 5.40 studs. Bent forks have broader segments, larger armor plates
and thicker cyan strips. Hoops have rounded steel cross sections, wider cyan inner
bands and enlarged side axle caps; axes and offsets changed with them.
The mast, hose fittings, front intake and corner-foot details were checked against
the master. The socket is shortened to clear the enlarged, pulsing core.

World-space geometry ratios (source: `mesh-report.json` and baseline report):

| Ratio | Before | After |
|---|---:|---:|
| Body width / height | 4.011 | 3.654 |
| Body width / core width | 2.011 | 1.543 |
| Body width / fork span | 1.135 | 0.918 |

Approximate visible reference ratios, manually traced in the supplied 1254px images:

| Reference | Body W/H | Body W/core W | Body W/fork span |
|---|---:|---:|---:|
| three-quarter | 2.777 | 1.786 | 1.014 |
| front | 3.462 | 2.157 | 1.094 |

`fix-pass-measurements.json` records the pixel landmarks, approximately +/-6px
uncertainty, source hashes and camera-plane model extents. Projected model extents
include occluded vertices; they are not equivalent to traced visible envelopes.
The front and master proportions conflict. The model prioritizes the compact
master housing and core dominance, and does not match every ratio exactly.
The pre-fix source/report snapshot and two comparison images are preserved in
`fix-pass-before/`; that folder does not contain the original binary exports.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk4/run_mk4.py
python -B assets/models/shield-generator/mk4/verify_mk4.py
```

Default: 1000px, 48 Cycles samples, denoising, four threads.
`--quick --compare-only --focus`: 480px, 8 samples, only front/master comparisons.
`--quick --low-memory --compare-only`: 480px, 8 samples, no denoiser, six comparisons.
`--low-memory`: 1000px, 128 samples, no denoiser. All runtime files stay in `.runtime/`.
`--geometry-only`: exports/reimports without refreshing render evidence.
`--draft` bypasses clearance assertions only when combined with `--compare-only`;
it never exports. Final deliverables use the default strict build, without these flags.
The launcher runs only Blender 4.4 `--factory-startup --background --threads 4`.

## Measured silhouette comparisons

| View | Before adjusted IoU | After adjusted IoU | After raw MK1 IoU | Adjusted 0.92 gate |
|---|---:|---:|---:|---|
| front | 0.802912 | 0.744381 | 0.742951 | BELOW TARGET |
| back | 0.773237 | 0.720740 | 0.462371 | BELOW TARGET |
| left | 0.818870 | 0.740889 | 0.326101 | BELOW TARGET |
| right | 0.819501 | 0.752872 | 0.323443 | BELOW TARGET |
| top | 0.928623 | 0.776995 | 0.768613 | BELOW TARGET |
| three-quarter | 0.694128 | 0.824858 | 0.725474 | BELOW TARGET |

`compare-<view>.png`: reference / render / 50% overlay. MK1's IoU computation,
uniform longest-axis fitting, centering and small-hole fill are unchanged.
Reference segmentation adds an explicit blue-gray background exclusion and
neutral-metal inclusion in `kit_mk4.py`; MK4's blue-gray background otherwise
passes MK1's saturation threshold. No warping or mask dilation is used.
`raw-mk1-threshold/` and `compare.json.raw_mk1_threshold_views` retain the
unmodified MK1 classifier results as a control. Automatic masks still miss a
small metallic highlight and can include cyan-lit background; inspect the
provided masks rather than treating the score as exact ground truth.
`mask-<view>.png` retains the scored masks. Transparent model alpha excludes
background/shadows. All final cameras are orthographic. The master uses azimuth
24 degrees, elevation 20 degrees and scale 14.8. The baseline master used
perspective 48mm at distance 26, azimuth 15/elevation 12.
**The before/after master improvement includes camera alignment, not geometry
alone.** The five other camera specifications are unchanged. Full parameters are
in `compare.json`; the source concept is not camera-calibrated.

## Remaining visible differences and reference conflicts

- The master silhouette is closer, but it is still not an exact match. The lower housing is narrower than the front/back concepts; those comparisons regress because the master's compact body takes precedence.
- The left hoop retains too much visible air below/left of the core, and the right hoop's lower crossing differs. The clearance-safe ovals, axle orientation, rear arcs and depth do not reproduce the side/top concepts. No claim of a 0.92 all-view match.
- The core is larger relative to the housing, but facet topology/orientation, highlight placement, saturated cyan shading and soft bloom differ. Blender lighting is not Roblox Neon evidence, and there is no new verified physical MK3 brightness comparison.
- Fork elbows, segment seams, upper-plate proportions and tip-to-core spacing remain approximations. The four original animation material members per fork are retained.
- Mast taper, socket/collar profile, hose curvature and ferrule angles differ. The core and rings are slightly offset from the mast as seen in the master; the hidden attachment is not mechanically specified by the concept.
- Intake/hood/guards, indicator, panel seams, vent proportions and small screws are reconstructed, not pixel-identical. Two vents remain on front chamfers; the rear concept's repeated vents are not added.
- Plinth bevels, corner-foot pockets, anchor sizes and the flat common ground plane differ from the concepts. The hidden rear details are inferred.

Source: supplied `../../../concepts/shield-generator-2026-10-19/mk4/notes.md`,
the six reference PNGs, comparison PNGs, and this build script. The original
front/side-based dimensions were 11.188 x 5.68 x 12.15 studs; the revised geometry
no longer follows that footprint. The taller leaning rings determine the new depth.

## Animation contract

| Object | Group | Pivot XYZ studs | Suggested motion |
|---|---|---|---|
| `GEN_Anim_MastStrip_Neon` | `MastStrip` | [0.0, -0.545176, 4.600606] | pulse brightness |
| `GEN_Anim_Fork_L_Charcoal` | `Fork_L` | [-2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to -10 degrees; all Fork_L materials follow |
| `GEN_Anim_Fork_L_Sand` | `Fork_L` | [-2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to -10 degrees; all Fork_L materials follow |
| `GEN_Anim_Fork_L_Metal` | `Fork_L` | [-2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to -10 degrees; all Fork_L materials follow |
| `GEN_Anim_EmitterStrip_L_Neon` | `Fork_L` | [-2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to -10 degrees; all Fork_L materials follow; independent brightness pulse |
| `GEN_Anim_Fork_R_Charcoal` | `Fork_R` | [2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to +10 degrees; all Fork_R materials follow |
| `GEN_Anim_Fork_R_Sand` | `Fork_R` | [2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to +10 degrees; all Fork_R materials follow |
| `GEN_Anim_Fork_R_Metal` | `Fork_R` | [2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to +10 degrees; all Fork_R materials follow |
| `GEN_Anim_EmitterStrip_R_Neon` | `Fork_R` | [2.7075, 0.0, 3.05] | hinge outward about local Y, 0 to +10 degrees; all Fork_R materials follow; independent brightness pulse |
| `GEN_Anim_Core_Neon` | `Core` | [0.4, -0.22, 8.531802] | slow spin about local Z; pulse uniform scale 1.00 to 1.025 |
| `GEN_Anim_Ring_1_Charcoal` | `Ring_1` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_Ring_1_Neon` | `Ring_1` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_Ring_1_Metal` | `Ring_1` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_Ring_2_Charcoal` | `Ring_2` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_Ring_2_Neon` | `Ring_2` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_Ring_2_Metal` | `Ring_2` | [0.4, -0.22, 8.531802] | synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared |
| `GEN_Anim_IntakeFlap_Charcoal` | `IntakeFlap` | [0.0, -1.978, 1.071] | hinge 0 to +20 degrees about local X; lowers the front edge |
| `GEN_Indicator_Low_Neon` | `Indicator_Low` | [1.8368, -2.212352, 1.385199] | brightness enable bottom to top with power level |
| `GEN_Indicator_Medium_Neon` | `Indicator_Medium` | [1.8368, -2.163895, 1.58661] | brightness enable bottom to top with power level |
| `GEN_Indicator_Full_Neon` | `Indicator_Full` | [1.8368, -2.115439, 1.788021] | brightness enable bottom to top with power level |

Each ring's local X follows its own axle boss through the sphere centre. Each fork
uses local Y at its body mounting base. All material members of each group share
their pivot and axes. `pivots.json` includes complete rest transforms.
Original object names and animation-group membership are preserved; pivot
coordinates and ring axes are updated. Legacy ring object names ending
`_Charcoal` remain for compatibility, but now use the existing Steel palette material.
The verified ring demo is a synchronized counter-twist, Ring_1 0..+18 degrees
and Ring_2 0..-18 degrees, then reverse; **unrestricted revolutions are not
cleared**. Drive them with **one shared angle and easing parameter**. Separate
angles and full rotations are not validated. A prior iteration collided under
independent angles; that prior observation is not a test of the revised mesh.
`mesh-report.json` tests actual ring/ring, ring/fork and ring/static triangles at
73 poses, every 0.25 degree, with forks opening 0..10 degrees.
This is sampled clearance, not a continuous mathematical guarantee. The ring
surfaces do have a mathematical full-rotation clearance from the pulsing core.
The full pulsing-core bounding sphere clears all fixed surfaces, including the
mast/socket; minimum gap 0.041180 studs.
Its clearance against the opening forks is checked at the same 73 poses.
Minimum ring/core gap is 0.041881 studs.
The intake cavity and sill clear body, hood, plinth, guards and back at every
integer angle from 0 through 20 degrees.
`anim-check.png` is four actual keyed renders, frames 1/9/17/25, covering every moving
object and each glow. Keys/actions and temporary materials are removed before save.
Reopening the saved blend verifies rest matrices, shared pivots, and no animations.

## Exports

`Shield_Generator_MK4.blend`, `.fbx`, `.glb` retain names, materials and pivot transforms.
FBX: Z up, -Y forward, unit scaling disabled. GLB uses standard Y-up conversion.
Both files were reimported and checked for object names/count, total and per-object
triangles, bounds, origins, local axes, single materials, material names and no actions.
See `mesh-report.json`. This is offline Blender evidence; no Studio work.
`verification.json` is produced by the independent file/GLB verifier above;
it separately reports technical checks and the unmet reference-match gate.

`mk4-three-quarter.png`, `mk4-sheet.png`, `compare-*.png`, `anim-check.png` are render
evidence. No commit, no game-code/doc edits, no changes to other levels.
