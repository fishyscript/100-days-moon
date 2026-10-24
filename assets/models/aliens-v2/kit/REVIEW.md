# Alien kit independent review

Reviewed 2026-10-24 against `tmp/codex-briefs/alien-kit-v2.md`,
`tmp/codex-briefs/alien-rig2-schema.md`, and `docs/specs/alien-remake.md`.
Scope: all new kit Python files; production files were not modified.

## Scoped re-review, 2026-10-24

The original parenting and curved-frame findings below are **resolved**:
`create_empties` now walks canonical `JOINTS` order, with a passing reversed-order
headless Blender regression recorded in `_selftest/blender-regressions.log`;
`_taper` projects the previous radial axis into each new tangent plane, with an
oblique-curve continuity regression. The original nonlinear-marker example is
also corrected by sampled/adaptive export. A read-only probe of Cubic/Out 0 to
90 degrees with a marker at 0.5 now reports 47 exported frames and maximum
probed angular error 0.048750000006270174 degrees, below the 0.05-degree gate.
This is explicitly a sampled approximation, not an exact/native interpolation
claim. The new XML regression independently evaluates the literal cubic formula.

The re-review additionally found and then verified correction of a fractional-time
step issue: rounding an authored Constant step at `1/3` down to 12 decimal places
sampled the old pose and prevented adaptive convergence. `export_timeline` now
preserves exact authored/marker anchors, generated samples defer to nearby anchors,
and XML Time uses `.17g`. A fresh read-only bundled-Python probe confirmed 31 keys,
zero probed angular/position error, the correct 90-degree pose at `1/3`, and exact
parsed marker equality (`0.3333333333333333`) in the regression artifact.

**Current scoped verdict: accepted; no remaining findings in the three reviewed
fixes.** Spec and code quality are acceptable for this offline kit scope. Adaptive
interpolation tolerance is a bound at the stated interior probes, not a continuous
mathematical guarantee or native Roblox playback evidence. The final full synthetic
rerun remains the parent agent's responsibility; this review did not duplicate it.

## Original findings (all resolved above)

1. **P2 — Marker insertion changes nonlinear animation curves.**
   `anim.py:135-149` inserts a full interpolated pose at every marker and copies
   the containing source key's easing to that pose. This restarts the easing
   across the new subintervals. A Cubic/In elbow rotation from 0 to 90 degrees
   over one second, with a marker at 0.5 seconds, has an authored/preview angle
   of 37.96875 degrees at 0.75 seconds. Reinterpolating the exported keys with
   the same easing yields 21.09375 degrees. Root translation has the equivalent
   discrepancy without any quaternion-versus-Euler complication. XML validation
   only compares poses at exported key times, so it misses this error. Preserve
   the authored curve when adding markers, and test the exported curve between
   keys. At minimum, reject unsupported nonlinear interior-marker combinations
   explicitly rather than reporting matching motion. The existing attack test
   puts its marker in a constant-pose linear interval, so it does not cover this.

2. **P2 — Valid joint mappings fail unless declared in hierarchy order.**
   `rig.py:117-125` creates each parent while walking dictionary insertion order,
   immediately looking up `empties[spec['part0']]`. `BuildContext.joint` preserves
   author call order, while `validate_rig` and `pose_matrices` correctly accept
   any mapping order. Declaring the exact required joints in alphabetical order
   passes topology validation but starts with `LeftAnkle` and fails looking up
   `LeftLowerLeg`. Iterate the canonical parent-first `JOINTS` order or perform
   a topological traversal. Add a shuffled-joint-order assembly check.

3. **P2 — Curved detail frames can jump by more than 90 degrees between rings.**
   `details.py:29-32`, using `_basis` at `details.py:12-18`, chooses the least
   aligned world helper axis independently for every tangent. When that helper
   changes, corresponding ring vertices abruptly rotate around the curve, so
   the connecting faces twist and pinch instead of following the taper.
   `claw([0,0,0], [1,1,1], .3, .3, part='Head')` produces consecutive radial-frame
   dot products `[0.9966, 0.9924, -0.3941, -0.3941, 0.9924, 0.9966]`: approximately
   113-degree jumps despite a smooth centerline. The same implementation serves
   tusks. Maintain a continuous transported/projected radial frame across rings;
   verify an oblique curve crossing a helper-axis boundary. Positive volume and
   edge-count manifold checks alone do not detect this shape defect.

## Original review evidence and verdict

The marker-angle and taper-frame examples were reproduced with Blender 4.4's
bundled Python using read-only inline probes. The joint-order failure is directly
established by the unconditional parent lookup and a valid alphabetically ordered
mapping. No full build or animation run was duplicated.

Existing artifacts report all four rest-view IoUs around 0.98, 4,620 triangles,
15 objects, and a passing FBX round trip. During review, both existing animation
reports passed XML and Blender action validation; walk average slide was
0.14117647058823854 studs/s. These support the exercised synthetic path, not the
three uncovered cases. Existing attack pose IoU is approximately 0.97.

**Spec verdict:** substantial implementation coverage, but the generalized kit
needs the marker/export and declaration-order corrections before acceptance.
**Quality verdict:** coherent separation of calibration, geometry, paint, rigid
poses, exports and validation; request changes for the three issues above.
No Studio, runtime interpolation, native import, mobile or final alien visual
acceptance was performed by this review.
