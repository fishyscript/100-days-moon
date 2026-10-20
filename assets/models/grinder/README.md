# Ore grinder — measured reconstruction

Status: fix pass built and export-verified. Exact-reference identity is NOT claimed.
All silhouette views pass 0.92: False.

## Size and mesh

Bounds: [-4.5, -2.8, 0.0] to [4.5, 2.8, 5.07] studs.
Dimensions X/Y/Z: [9.0, 5.6, 5.07]. 11,950 triangles,
43 mesh objects in `Grinder`, one material per object.
Origin (0,0,0) at base centre; front -Y, up +Z; one unit per stud.
`Grinder_Preview` cameras/lights are excluded from exports.

## Fix pass measurements

Width stays 9.00. Depth 7.50 -> 5.60, overall height 6.61 -> 5.07.
Plinth height .79 -> .51; front corner cuts 1.35 -> .46.
Body shoulder top 3.27 -> 2.20; body above plinth 2.48 -> 1.70.
Housing height 3.35 -> 2.81 and depth 3.18 -> 2.60.
Mouth width 5.50 -> 4.04 and depth 2.80 -> 1.85.
These are authored dimensions fitted to the master, not calibrated 3D
measurements from a single perspective image. The front-derived mouth is
preserved explicitly; incompatible height/depth evidence is documented in
`reference-parts.md`.

The tray side walls rise toward the rear. The yellow/black lip and separate
cyan strip both span the mouth. The right drive plate, two exposed caps,
motor and hose were resized/repositioned; the hose socket now overlaps the
housing. Five bands per drum use .65 center spacing, .27 width and steel
faces over charcoal drums. Plinth/feet retain separate single-material meshes.

## Reference comparisons

| View | Before IoU | After IoU | After raw MK1 IoU |
|---|---:|---:|---|
| front | 0.833713 | 0.708128 | 0.708049 |
| back | 0.847708 | 0.691847 | 0.691809 |
| left | 0.886628 | 0.814465 | 0.657378 |
| right | 0.820784 | 0.786195 | 0.626365 |
| top | 0.930004 | 0.719409 | 0.731331 |
| three-quarter | 0.734366 | 0.859923 | 0.629545 |

Before evidence is preserved under `before-fix/`. The master camera changed
from azimuth/elevation 23/8, distance 50, lens 145 to 24/8, distance 30,
lens 78. On the literal old camera the new mesh scores
0.841604; see
`compare-before-camera.png`. Geometry is identical for every view.
Front/back/top regressions are retained, not hidden or rescaled separately.

Comparisons use MK1's uniform bounding-box alignment and raster IoU. The
references have a cool blue background; the unmodified MK1 saturation test
counts parts of that backdrop as object. Both scores and masks are retained.
The only segmentation adaptation neutralizes bright blue-gray background
pixels before the same MK1 mask routine. No contour fitting, image stretching
or mask dilation is used. See `compare.json`, `compare-*.png`, `mask-*.png`
and `raw-mk1/`. IoU says nothing about detail or colour identity.

## Runtime and animation contract

`Runtime_RSP_Hopper_DarkRubber` is one unrotated box:
size [4.04, 1.85, 0.12], centre [-0.61, -1.65, 1.99],
top Z=2.05. No walls or other geometry merged.
`markers.json` contains VisualHitbox, three Collision boxes, Root and optional
Prompt. They are metadata, not meshes. Collision boxes do not intersect the
hopper volume. No Studio installation or gameplay behavior was tested.

Top and bottom rollers each have separate Charcoal and Steel objects sharing
an axle pivot with local X along the axle. Five bands per roller are visible
in both authoritative images; eight teeth around each band is the reconstruction
assumption for the hidden circumference.
Top +X and bottom -X counter-rotate, drawing into the +Y nip. `pivots.json` uses MK1 object records plus
`animation_groups`, with four-frame keyframed proof in `anim-check.png`.
Motor cap, three indicator bars, front cyan strip and gauge needle are separate.
All keys and actions were removed before saving the rest pose.

## Family construction and exports

`gen_kit.py` is imported read-only through sys.path. Exact MK1 material names,
sRGB values, bevel primitives, splayed foot nests, hex bolts, collared hose,
surface-clipped stripe, indicator construction and export flags are reused.
`palette.json` lists zero new colours. FBX and GLB reimports verify object
count/names, per-object and total triangles, bounds, origins, complete world
matrices/local axes, runtime floor identity rotation/unit scale, material names
and the single-material rule. Detailed evidence: `mesh-report.json`.

## Remaining differences

- MK1's exact muted Sand, Yellow and Orange differ visibly from the warmer, brighter grinder reference.
- The requested 4.04-stud mouth follows the front elevation. The master's mouth is substantially wider relative to its plinth; both cannot be reproduced by this one rigid model.
- The master-prioritized low body and shorter housing reduce total height to 5.07 studs. The front implies about 6.55 and back about 7.00; their silhouettes regress rather than matching exactly.
- The 5.60-stud depth prioritizes the master's shallow plinth; the top reference implies about 7.40, and its silhouette regresses.
- The housing/mouth assembly remains narrower relative to the base than in the master; cheek slopes, roof depth and hopper ramp profiles remain approximate.
- Five steel bands per roller are counted from both master and front, with 0.65-stud center spacing. Tooth chamfers and silver highlight shapes remain approximate; eight teeth around hidden circumference are a reconstruction assumption.
- The right drive cover is moved forward and its two caps exposed, but its banana outline, motor silhouette and hose arc still do not register exactly with the master.
- Gauge points upper-left as master; front reference points upper-right, about 90 degrees different.
- The hopper floor is a horizontal box per the runtime contract; reference shading suggests a slope in some views.
- Foot nests, plinth corner cuts, front panel seam locations, grille slot ends, gauge/indicator placement and screw offsets remain approximate.
- Fine chamfer highlights, collar transitions, surface shading and shadow falloff do not reproduce the references.

Full source hierarchy and prompt/image conflicts: `reference-parts.md`.

## Rebuild

```powershell
python -B assets/models/grinder/run_grinder.py
```

`--quick --compare-only`: 448px, 8 samples, six diagnostic views.
`--light`: 640px, 24 samples; used for this fix pass and export verification.
Default: 900px, 40 samples, two CPU threads, no denoiser. Animation tiles 400px.
Transparent silhouette passes use four samples; presentation renders use the
full sample count. Current artifact settings are in `mesh-report.json`.
`--geometry-only`: export and roundtrip verification, does not refresh renders.
All caches, logs, temp files and outputs stay in this folder.
`--camera-fit` checks 18 camera poses at 224px/one sample on `iteration.blend`;
it never deforms geometry and does not write exports.

Sources: supplied brief, reference PNGs, `build_grinder.py`, `kit_grinder.py`,
inherited `../shield-generator/gen_kit.py` and `palette.json`, generated reports.
No commit, Studio, source, docs or shared-helper edits.
