# Brute surface rebuild

Authority: `tmp/codex-briefs/alien-surface-apply.md` and the Brute master,
T-pose and weapon references in `assets/concepts/aliens-2026-10-24/brute/`.

Only this Brute folder is writable for this task. Kit and sibling bodies are
read-only; no Studio, commit, upload or dependency installation.

Baseline preserved in `.runtime/surface-baseline/`. The carve comparison has
severe terraces, inflated skull and fragmented chest glow. Baseline numbers do
not establish art acceptance.

## Exported surface candidate - art acceptance incomplete

The rebuild uses .05-stud bone/polyline lofts, .03-stud union, colour-family
paint, closed raised plates, rounded shoulder canopies and a domed carapace.
Large front plates recess the underlying skin to prevent visible intersections.
The club has its bone shaft, pommel, dark core, five luminous crystals and three
bone casing prongs. Its straight shaft is angled about the grip rather than
translated away from the hand. Source: `author_surface.py`, `surface.json`,
`surface_details.py`, `surface-feature-inventory.json`.

| T-pose view | IoU | Required | Result |
|---|---:|---:|---|
| Front | 0.901832 | 0.88 | PASS |
| Left | 0.873717 | 0.88 | FAIL |
| Back | 0.878013 | 0.85 | PASS |
| Top | 0.769767 | 0.80 | FAIL |
| Master, searched perspective | 0.694881 | 0.85 | FAIL |

6,716 / 7,000 triangles; 51 / 64 single-material objects. Geometry and the
15-part/15-joint rig pass. FBX round-trip passes names, triangles, materials,
object count and bounds; maximum bounds error 0.000000954 studs. Source:
`compare.json`, `mesh-report-Brute.json`, `build.log`.

The final master search evaluated 997 candidates/refinement steps: yaw -41
degrees, pitch -11 degrees, distance 44.957696 studs, focal length 217.381965 mm
on a 36 mm horizontal sensor. Blender alpha IoU is 0.694903; agreement with
the software silhouette is 0.999801. This unrestricted silhouette fit favours
the opposite three-quarter direction from the source master: further evidence
that current geometry/idle pose does not reproduce it. No image mirroring or
pose changes were used to improve the number. Source: `compare-master.json`.

Remaining visual differences: the skull/jaw and neck anatomy are simplified;
the neck lacks the master's tendon detail; chest/forearm plate shapes and face
planes remain too coarse; the prescribed palette is darker/purpler than the
lit master; the grip and toe articulation need refinement. Six dorsal spines,
four left-hand claws, six front toe claws and two tusks are present, but their
visibility in the unchanged idle pose differs substantially from the master.
This does **not** read as a 1:1 master reproduction. Source: `compare-master.png`,
the source master, and `surface-feature-inventory.json`.

The fixed top reference disagrees with the side: rear shell/spine reach is
Y=+2.489 versus +1.835 studs (side Z>=4); toe reach is Y=-2.041 versus -1.448
(side Z<=.4); the top club lies in front of its hand while the side club hangs
behind the body. These explain part of the discrepancy, not proof that the
requested gates are impossible. References/calibration were not altered.
Source: `surface-reference-landmarks.json`, `overlay-top.png`, `overlay-left.png`.

## Review and verification

Independent read-only code review checked camera/pose correctness, source
preservation and masking. Its two findings were fixed: weapon translation that
detached the grip, and an audit that could mix preview and export generations.
The solver now checks grip cross-sections (PASS at [-6.004, .35, 5.18]), and the final audit binds the master,
T-pose comparison, rig, feature inventory and build inputs by SHA-256. The
aggregate replay returns exit 2 when art/silhouette acceptance remains unmet,
even if technical export/animation checks pass. Source: `solve_master.py`,
`audit_surface_local.py`, `run_surface.py`, `surface-code-review.json`.

Final master-camera and animation results are recorded in
`compare-master.json` and `surface-acceptance.json`. The camera search uses
exactly `anims/idle.json` keyframes[0] and varies yaw, pitch, distance, focal
length and framing; no separate display pose. Blender alpha is checked against
the perspective software rasterizer. Animation XML/action correctness and
walk sliding are separate from pose-reference art agreement.

Final `kit/run_anim.py brute all` rerun completed with exit 0. Attack, fall,
idle, jump and walk all pass XML and Blender action checks. Walk mean slide
is 0.000001199 studs/s (maximum 0.000001801; limit 0.3). Pose-reference IoUs
range from 0.573970 to 0.753986, so these technical passes do not establish
animation art acceptance. All 23 protected source hashes match the captured
baseline. The local audit reports technical and animation rerun PASS, but
overall acceptance FAIL because left, top and master IoUs miss their gates.
Source: `surface-acceptance.json`, `anims/*-report.json` and
`.runtime/surface-baseline/manifest.json`.

Replay from repo root: `python -B assets/models/aliens-v2/brute/run_surface.py all`.
Older carve/delivery reports describe previous models, not this candidate.
No Studio/native/mobile acceptance, upload or commit was performed.
