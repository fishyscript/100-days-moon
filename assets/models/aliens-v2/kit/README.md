# Alien v2 Blender kit

This kit implements `tmp/codex-briefs/alien-kit-v2.md` and `alien-rig2-schema.md`
for the approved `docs/specs/alien-remake.md`. It uses the standard library,
Blender 4.4's bpy/mathutils and its bundled numpy. No pip packages are required.
The old alien/prop kits are read-only conventions; this kit does not import them.

## Commands

Run from the repository root:

```powershell
python -B assets/models/aliens-v2/kit/run.py scythe
python -B assets/models/aliens-v2/kit/run.py scythe --quick
python -B assets/models/aliens-v2/kit/run.py scythe --no-export
python -B assets/models/aliens-v2/kit/run_anim.py scythe walk
python -B assets/models/aliens-v2/kit/run_anim.py scythe all
python -B assets/models/aliens-v2/kit/selftest.py --quick
```

The launchers use `C:\Program Files\Blender Foundation\Blender 4.4\blender.exe`
with `--background --factory-startup --python-exit-code 1`. All temp/config files
stay under the target body's `.runtime/`; stdout is also kept in build/animation
logs. `--quick` lowers Eevee samples but retains 800 x 800 beauty images.
`--no-export` saves the .blend and reports/renders, skips FBX/GLB/roundtrip, and
records that skip. Nothing calls Studio, uploads assets, commits, or pushes.

## Body folder and build script

Create `assets/models/aliens-v2/<slug>/` containing:

```text
body.json                 metadata, root box, palette path, calibrated images
segments.json             list of silhouette loft definitions
build.py                  def build(ctx): ...
refs/*.png                clean orthographic reference images
anims/<clip>.json          optional animation sources
```

Minimal `body.json` structure (replace every measurement with the reference's
actual dimensions and origin):

```json
{
  "name": "SwordAlien", "body": "Scythe", "importModelName": "Alien_Scythe",
  "displayName": "SWORD ALIEN", "height": 6.6,
  "root": {"center": [0, 0, 3.9], "size": [2, 1, 2]},
  "palette": "../../aliens/palette.json",
  "refs": {
    "front": {"image": "refs/front.png", "center_px": 512},
    "back": {"image": "refs/back.png", "center_px": 512},
    "left": {"image": "refs/left.png", "center_px": 512},
    "top": {"image": "refs/top.png", "studs_per_pixel": 0.01, "origin_px": [512, 512]}
  }
}
```

`BuildContext` exposes `folder`, `config`, `metadata`, `references`, `palette`,
`meshes`, `root`, `joints`, `equipment`, `attachments`, and these methods:

```python
from details import claw, eye_slit, blade

def build(ctx):
    ctx.loft_segments()              # segments.json; each segment is painted unless disabled
    ctx.joint("Root", [0, 0, 3.9])
    # Declare all other 14 joint positions from the rig contract.
    ctx.equip("SwordHandle", "RightLowerArm")
    ctx.add(blade([(0, 0), (1, .1), (.5, 1)], .12, "xz",
                  center=[1.3, -.2, 4.2], part="SwordHandle", region="Blade"))
    ctx.add(eye_slit([0, -.5, 6], .65, .07, part="Head"))
```

The example illustrates the API; it is not a complete Scythe. All 15 parts must
have geometry, every joint must be declared, and the equipment must have meshes.
The complete runnable image-only example is `../_selftest/build.py` with its JSONs.

## Axes and reference calibration

One Blender unit is one stud. +X is character right, -Y front, +Z up. The origin
is on the ground under the root. Images use top-down rows and pixel-edge
coordinates; pixel `(col,row)` is sampled at `(col+.5,row+.5)`.

| View | Camera looks | Image right | Image up |
|---|---|---|---|
| front | +Y | +X | +Z |
| back | -Y | -X | +Z |
| left | +X | +Y | +Z |
| top | -Z | +X | +Y |

Camera right is `forward cross up`. Thus a character facing -Y points LEFT in
the left view and DOWN in the top view. `test_core.py` checks signs numerically.
Roblox vectors become `(-Bx, Bz, By)`; rotations are conjugated by that same
proper rotation matrix, preserving triangle winding.

`refs.Reference.load(path, view, height=...)` estimates the pale neutral grey
background from median border pixels, thresholds RGB distance (default 28 in
8-bit RGB), keeps the largest 4-connected foreground component, and fills holes.
It returns a Reference containing `mask`, half-open `bbox`, `rgb`, scale and origin.
This deliberately discards detached components, background labels and noise;
use connected body silhouettes on a plain background. Contact shadows or
foreground touching the image boundary can bias segmentation; inspect overlays.

For upright views, mask bottom is z=0, `height / mask_pixel_height` is the single
studs-per-pixel scale, and `center_px` is world horizontal zero (default bbox
midpoint). A top view cannot infer depth from the alien's height. Supply explicit
`studs_per_pixel` or `span_studs` (the mask's total world Y depth), and `origin_px`
or `center_px`/`center_y_px` to locate world x=y=0. Top defaults to bbox centre
only when no origin is supplied. Logs and compare.json record implied spans.

`ref.project(points)` returns pixel x/y and forward depth.
`ref.extent(axis, coordinate, clip={"x": [lo,hi]})` samples a row/column at a world
station and returns the min/max world extent on the other visible axis, or None.
It rejects an invisible station axis. `clip` may restrict either visible axis.

## Segment definitions

```json
{
  "name": "UpperTorso", "part": "UpperTorso", "region": "",
  "axis": "z", "range": [3.9, 5.4], "rings": 9, "sides": 10,
  "exponent": 2.4, "width_view": "front", "depth_view": "left",
  "clip": {"x": [-1.3, 1.3]}, "offset": [0, 0, 0],
  "colour": "Chitin", "cap": ["start", "end"], "paint": true
}
```

- `name`: diagnostic segment label; `part`: exact R15 part or declared equipment handle.
- `region`: optional object-name suffix, necessary when two segments share part/colour.
- `axis`: `z` for upright segments or `x` for T-pose arms. `range` increases in world studs,
  including left arms (negative X). At least 2 rings and 4 sides are required.
- `width_view`/`depth_view`: for z, normally front (X) and left (Y); for x, front (Z)
  and top (Y). Each view must expose the long axis and a different cross-section axis.
- `clip`: per-world-axis bounds to isolate a leg/limb from adjacent silhouette pixels.
- `offset`: world translation applied after sampling. Range/clip remain in image-world coordinates.
- `exponent`: positive superellipse exponent; 2 is ellipse, larger is boxier. Cardinal
  radii are preserved best with a side count divisible by four.
- `cap`: start/end endcaps. Keep both for a closed manifold loft; omitted caps are
  an explicit open-surface choice. Flat face normals preserve facets.
- `colour`: fallback/forced palette colour. `paint: false` bypasses projection.
- `paint_radius`: sample neighbourhood radius in pixels (default 1).
- `min_island_faces`: merge smaller connected colour islands into adjacent colours (default 3).

No-foreground stations copy the nearest valid station; a wholly missing profile
raises an error. Interior radii get a 1:2:1 smoothing pass. Projection chooses the
most opposing camera, samples face centres, and snaps to the weighted-RGB nearest
palette colour. Right-side faces mirror the left image when no right view exists.
Paint splits are grouped by colour into single-material objects named
`ALN_<Part><Region>_<Colour>`. Individual paint pieces can have open boundaries;
the unsplit loft is the closed manifold. The largest-area member is the leader.

## Details

Every helper returns a Mesh; add it using `ctx.add(mesh)`. All positions are world
studs, and every call accepts keyword-only `part`, `colour`, `region`:

```python
claw(base, tip, width, curve=.15, *, part, colour="Bone", region="Claw")
spike(base, tip, radius, *, part, colour="Bone", region="Spike")
tusk(base, tip, radius, curve=.3, *, part, colour="Bone", region="Tusk")
blade(points_2d, thickness, plane="xz", *, part, colour="Bone", region="Blade", center=(0,0,0))
plate(center, size, bevel=.04, rotation=(0,0,0), *, part, colour="Chitin", region="Plate")
glow_patch(center, size, normal, *, part, colour="Crimson", region="Glow", thickness=.025)
eye_slit(center, width, height, normal=(0,-1,0), *, part="Head", colour="Crimson", region="Eye")
```

`curve` is a scalar perpendicular bend or a world-vector mid-arc offset.
`rotation` is XYZ Euler degrees. Blade planes are `xy`, `xz`, `yz`; thickness runs
along their right-handed cross product. Outlines must be simple, not self-crossing;
concave caps are ear-clipped. Glow uses the palette's Neon material. Give repeated
details distinct region names; duplicates fail instead of receiving Blender `.001` suffixes.

## Rig, exports and comparisons

The kit creates one Empty per part, at its incoming joint pivot, in the contract
tree. All rest frames are world aligned. The HumanoidRootPart viewport box is
non-exported. Bounds and `objectCenters` use vertex bounds, not object origins.
Rig validation enforces exact edges, collision policy, members, equipment and
the Lancer's single `CannonHandle.Muzzle` attachment.

Body `Scythe` requires `SwordHandle` on `RightLowerArm`; `Brute` requires
`ClubHandle` on `RightHand`; `Lancer` requires `CannonHandle` on `RightLowerArm`.
Declare attachments with `ctx.attachment(name, parent, position, look)` in world axes.

Outputs include `rig-<Body>.json`, `mesh-report-<Body>.json`, `Alien_<Body>.blend`,
FBX, GLB, four `beauty-<Body>-<view>.png` images, `sheet-<Body>.png`, `compare.json`,
`overlay-<view>.png`, `compare-<view>.png` and `README-<Body>.md`.
The rig uses metadata's `importModelName` for the three native export basenames.
Budget gates are <=7000 triangles and <=64 objects (superseded by `tmp/codex-briefs/alien-carve.md`). FBX is re-imported and checks
names, object count, triangles, single materials and world bounds. GLB is exported;
the required round-trip gate is FBX.

Comparison is a numpy orthographic z-buffer at the original image resolution,
scale and placement. Red is reference-only, cyan build-only, grey intersection.
The paired image is reference | palette-colour build. `compare.rasterize` accepts
a Reference, Camera, or camera specification, with optional `pose` and `rig`.
Custom cameras use `direction` (into scene), `up`, `target`, `width`, `height`,
`studs_per_pixel`, `origin_px`; named views use the table above.

## Animation sources

```json
{
  "schema": "alien-anim-1", "body": "Scythe", "clip": "attack",
  "loop": false, "priority": "Action",
  "keyframes": [
    {"time": 0, "easing": "Cubic", "direction": "InOut", "joints": {}},
    {"time": 0.4, "easing": "Linear", "direction": "InOut",
      "joints": {"RightShoulder": [15,45,0], "Root": {"rot": [0,0,0], "pos": [0,0,-0.1]}}},
    {"time": 1, "joints": {"RightShoulder": [0,0,0], "Root": {"rot": [0,0,0], "pos": [0,0,0]}}}
  ],
  "markers": [{"name": "Strike", "time": 0.42}],
  "refs": [{"time": 0.42, "image": "../refs/strike-left.png", "view": "left"}]
}
```

Times start at zero and strictly increase. Missing joints hold the previous
value; rest starts at zero. Only Root supports positional offsets. Euler XYZ
means `Rz @ Ry @ Rx` on column vectors. Angles interpolate numerically, allowing
deliberate rotations beyond 180 degrees. Keys specify outgoing easing; defaults
are Linear/InOut. Preview easing is analytic; legacy Cubic and CubicV2 use the
same cubic preview curve. Native Roblox easing/interpolation parity remains
unverified without Studio. XML preserves the requested enum tokens.

Supported clip names: idle, walk, attack, jump, fall, toolHold. Priorities and
easing tokens follow Roblox's [AnimationPriority](https://create.roblox.com/docs/reference/engine/enums/AnimationPriority),
[PoseEasingStyle](https://create.roblox.com/docs/reference/engine/enums/PoseEasingStyle),
and [PoseEasingDirection](https://create.roblox.com/docs/reference/engine/enums/PoseEasingDirection).

The action is sampled at 30 fps into one Blender 4.4 layered Action with 15 slots.
Each clip gets `anims/<clip>.blend`, front/left eight-frame contact strips,
per-reference overlays, `.rbxmx`, and `<clip>-report.json`. Blender evaluated world
vertices are checked against the numpy joint transforms at every sampled frame.

The XML has KeyframeSequence > Keyframe > HumanoidRootPart Pose > the 15-part
Pose tree. Pose CFrame is the converted Motor6D.Transform. Animated channels have
Weight 1; never-authored channels and the root container have Weight 0 so partial
clips can layer. Export includes at least 30 fps samples plus authored and exact
marker times. Authored easing tokens are preserved; generated keys use Linear
(Constant for held steps). Adding a marker therefore does not restart an entire
nonlinear segment. Adaptive subdivision tests shortest-rotation/position
interpolation at quarter, half and three-quarter points of every interval,
requiring <=0.05 degrees and <=0.0005 studs error against the source curve.
`xml_validation.interpolation_validation` records the measured probe maxima.
This is a sampled approximation with explicit probes, not an exhaustive or native
playback guarantee. Re-parsing
checks the tree, flags, weights, numeric tokens, orthonormal CFrames, transformed
values and marker times. This is file validation, not a Roblox import/playback test.

Pose references inherit the matching rest calibration by default; override with
`studs_per_pixel` and `origin_px` for a different pose camera. They never rescale
a crouched pose to full standing height. Image paths are relative to the clip JSON.

For walks, add positive `walkSpeed` (studs/s). Forward world travel is -Y. The
check tracks the foot's lowest material vertices over adjacent contact samples,
adds root travel and measures horizontal velocity. `stanceHeight` defaults to
0.06 studs around z=0. Both feet need stance samples; no contact cannot pass.
Reports include per-foot counts, mean/peak slide, tolerance and ground penetration.
The average target is <0.3 studs/s; a passing mean can still include a high peak.

## Procedural clips and previews

Hand-keyed or reference-fitted Eulers drift into neck yaw, ankle twists and
rolled forearms. `gait.py` instead authors poses in world terms and converts them
to joint Eulers: `Body.set_world` gives a segment a world rotation (a head can
hold still however the torso moves), `Body.leg` is two-bone IK with a hinge knee
and a world foot rotation, and `Body.arm` places an arm by its segments'
directions with the forearm's rest -Z side (a blade, claws) facing a given way.
It also has a shaded numpy preview renderer and `save_clip`. It needs only numpy,
so it runs in Blender's bundled Python against a mesh dump:

```powershell
& "C:\Program Files\Blender Foundation\Blender 4.4\blender.exe" --background --factory-startup --python assets/models/aliens-v2/kit/dump_meshes.py -- assets/models/aliens-v2/scythe
& "C:\Program Files\Blender Foundation\Blender 4.4\4.4\python\bin\python.exe" -B assets/models/aliens-v2/scythe/author_run.py --preview
python -B assets/models/aliens-v2/kit/run_anim.py scythe walk
& "C:\Program Files\Blender Foundation\Blender 4.4\blender.exe" --background --factory-startup --python assets/models/aliens-v2/kit/preview_video.py -- assets/models/aliens-v2/scythe walk tmp/preview/run.mp4 --travel 12 --seconds 2.6
```

The Scythe's run (`scythe/author_run.py`) and chop (`scythe/author_attack.py`)
are written this way; `--preview` writes contact sheets to `<slug>/.runtime/run-preview/`.
Re-run `dump_meshes.py` after a body rebuild. `preview_video.py` loops the baked
`anims/<clip>.blend` action, moves the rig over a checkered floor at `--travel`
studs/s and writes a 30 fps MP4, or PNGs with `--stills 1,10,20`.

## Synthetic acceptance

`selftest.py` generates 15 dense analytic capsules without using the loft code,
renders four rest references plus an independently transformed attack reference,
and writes a separate image-only build script and segment definitions. It authors
a cyclic two-link walk and a marked attack. It then invokes both public launchers
and all kit regression/artifact tests. Its final exit status and
`../_selftest/selftest-results.json` combine actual subprocess and assertion results.
It leaves PNGs, native files, XML, logs and reports in `_selftest/`.

Acceptance requires four IoUs >=0.90, budgets, exact rig, FBX roundtrip, both XML
clips re-parsed, evaluated Blender actions, walk mean slide <0.3 and posed IoU
>=0.90. The fixture is deliberately simple and is not acceptance of the future
Scythe/Brute/Lancer art. No live/native/mobile claim follows from it.


## Opt-in visual-hull carving

Source: `tmp/codex-briefs/alien-carve.md`. Add `"carve": "carve.json"` to a body's
`body.json` to choose `BuildContext.carve_parts()`. Remove that key to use the
unchanged `build.py` and `loft_segments()` API. No new dependency is required.

`carve.json` records the grid step, per-view 0-2 pixel dilation, optional
`overrides` (`box: [min,max]`, `ignore: [view]`, and a required source/reason),
weighted bone segments with anatomical clip boxes, overlap radius per joint,
facet budget, palette filtering, preserved rig contract and master image path.
`carve-details.json` holds editable thin details and raised plate outlines copied
from each original builder. Reference PNGs, calibration and animation clip JSONs
are never rewritten by carving.

The four calibrated masks intersect at voxel centres; back projection uses the
existing mirrored camera basis. Each occupied voxel goes to a clipped nearest
bone. Child meshes also contain parent-owned voxels within the joint sphere.
Per-label closed surfaces are voxel-remeshed, smoothed, collapse-decimated by
surface-area budget and planar-decimated. Degenerate zero-volume fragments are
removed; parts lost to planar simplification retry without planar merging.
Closed-surface topology and positive volume are checked before palette splitting.

Paint uses seven sub-triangle samples, camera-facing weights, hull depth to reject
occluded samples, chroma-family classification and CIELAB lightness relative to
nearby reference pixels. Face adjacency majority and small-island merging reduce
bands. Explicit plates/glow/claw details are fitted to the carved surfaces and
constrained to reference silhouettes; a missing detail is reported rather than
silently counted as preserved. Parts split into single-material objects; the
largest Chitin member is preferred as leader. The loft leader rule is unchanged.

Replay from repository root:

```powershell
python -B assets/models/aliens-v2/kit/rebuild_carved.py scythe
```

Repeat for `brute` and `lancer`. This wrapper calls `run.py <slug>`,
`run_anim.py <slug> all`, then the master comparison and animation audit.
After all three finish, run `python -B assets/models/aliens-v2/kit/finalize_carve.py`
to regenerate the delivery JSON and body READMEs. `review_carve.py` runs through `run.launch` in
Blender and produces `beauty-<Body>-master-angle.png`, `compare-master.png`,
`master-camera.json`, `reference-consistency.json`, and, with `--audit-anims`,
`carve-animation-audit.json`. The master camera angle is estimated; its pose uses
unchanged `idle.json` time zero. The saved model stays in T-pose.
`preview_carve.py` makes geometry-only iterations in the body's `.runtime/`.
`analyze_carve.py` measures raw-hull coverage before simplification using Blender's
bundled Python. `capture_carve_details.py` is a one-time migration helper; existing
`carve-details.json` files are the editable inputs after that migration.

`test_carve.py` covers analytic mask intersection, spatial exceptions, dilation,
part ownership, overlap, chroma families, paint occlusion, and collapsed fragments.
Original loft/core and animation tests remain applicable. `CARVE-PROGRESS.md`
and each body's final `carve-acceptance.json` distinguish exported artifacts from
unmet silhouette, master-art, and animation checks. Baseline source hashes and
reports are retained in each body's `.runtime/carve-baseline/`; this baseline is
required for before/after animation comparisons.
The current carve evidence is `carve-acceptance.json` and the reports it names;
older `delivery-audit.json` or `review-final.json` files describe preceding loft
iterations and are not acceptance of these carved exports.

## Opt-in organic surface path

Source: `tmp/codex-briefs/alien-surface-v3.md`. Add `"surface": "surface.json"`
to `body.json`. Dispatch order is **surface, carve, original build.py loft**.
Removing only `surface` restores a body's existing carve/loft route. The original
`loft.py`, `paint.py` and `carve.py` algorithms are unchanged.

`surface.py` transports perpendicular frames along a bone or polyline, samples
four asymmetric extents in calibrated reference views, smooths them with a
five-tap filter, and builds dense superellipse rings. Scythe uses .05-stud
stations, 16 sides, exponent 2.4 and .03-stud voxel union, followed by a separate
collapse budget per part. Optional measured four-radius `profile` landmarks
record anatomy where overlapping or conflicting references need explicit input.
Profiles do not move rig joints or change reference calibration.

Colour-family voting uses eleven interior face samples and view-facing weights,
then adjacency majority and island merging below four faces. Connected armour
regions retain Chitin/ChitinLight face labels, receive .04-.08-stud relief and
closed rims, with Flesh beneath. `raised_patch` conforms an authored boundary
onto an existing Flesh surface without duplicating that skin. Curved tapered
detail primitives handle small claws, teeth, glow and similar anatomy.

Scythe's `author_surface.py` regenerates its editable `surface.json`;
`surface_details.py` owns body-specific contours and thin details. The separate
`surface-master-pose.json` is only for the master comparison: exported rest pose,
joint pivots, equipment ownership and animation source JSONs remain unchanged.
The master camera is estimated, not an original calibrated camera.

Replay from the repository root:

```powershell
python -B assets/models/aliens-v2/scythe/author_surface.py
python -B assets/models/aliens-v2/kit/rebuild_surface.py scythe
```

The wrapper runs the standard build/export, `run_anim.py`'s underlying `all`
processing, master render and `audit_surface.py`. It returns nonzero while art
or silhouette gates remain unmet. The audit requires the task's preserved
`.runtime/surface-baseline/` and intentionally does not infer visual acceptance
from numbers. Run `preview_surface.py` through `run.launch` for iterations that
do not replace final exports. `test_surface.py` covers frames, asymmetric radii,
colour families, relief topology/material preservation and tapered details.

**Current Scythe surface art is not accepted.** Read `scythe/surface-review.md`
and `scythe/surface-acceptance.json`; older carve/loft acceptance files describe
earlier geometry. No Studio or published verification is implied.
