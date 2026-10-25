# Lancer surface review

**Not visually accepted.** This continuation resumed the interrupted surface
build; it did not restart the model or change `build.py`, rig pivots, reference
calibration or animation source clips. Only this Lancer folder was written.

The final rest build has **6,914 triangles / 7,000** and **43 objects / 64**.
Source: `mesh-report-Lancer.json` and `surface-report.json`.

| View | IoU | Required | Result |
|---|---:|---:|---|
| Front | 0.883620 | 0.88 | PASS |
| Left | 0.897861 | 0.88 | PASS |
| Back | 0.851643 | 0.85 | PASS |
| Top | 0.747585 | 0.80 | FAIL |

Source: `compare.json`; compare/overlay images use the unchanged calibration.
The resumed checkpoint was 0.894601 / 0.848581 / 0.825414 / 0.747505
(front / left / back / top), at 7,072 triangles. A measured front/back contour
compromise trades some front score to bring the back above its gate.

What improved: the crest regains its lateral sweep; visor and neck ridges
follow the skin; shoulder armor wraps onto the arm; pectorals meet in a V;
the back sac exposes lateral red windows; toes taper down to points; the
cannon casing reaches the muzzle cap. The long neck, two visor eyes, two
crest sweeps, five left claws, three toes per foot, six nape points, five
cannon ribs and single Muzzle are retained. Hidden nape details remain an
inference from the references. Source: `surface_details.py`,
`author_surface.py`, `surface-report.json` and the concept `notes.md`.

Remaining differences: the head still reads too helmet-like; plate boundaries
and muscular transitions are simpler than the master; broad shoulder/cannon
planes remain too regular; the crest, jaw, hand presentation and feet do not
match the master's sculpted shapes. The fixed first idle keyframe has a much
narrower, more parallel leg stance and different arm/hand rotations than the
master. Camera fitting cannot change those joint rotations. The top reference
places toes inward and its 2.446875-stud Y span is 25% larger than the side's
1.957500-stud span. These conflicts explain some mismatch, but do not establish
that the requested thresholds are impossible. Source: comparisons, source idle
clip and reference calibrations.

Independent GPT-6 Astra review found inward cannon detail normals, a separated
cannon cap, weak shoulder/pectoral/sac shapes and the fixed-pose mismatch.
The technical findings were fixed locally. A new component audit then caught
two inconsistent rear enclosure caps; their winding was corrected too.
`surface-geometry-audit.json` now passes all 82 closed components, explicitly
reports 33 open color partitions, and verifies one aligned Muzzle (transverse
error 0.000000172 studs). Rig validation passes 15 parts / 15 joints. FBX
round-trip passes object names/count, triangles, materials and bounds, with
maximum bounds error 0.000000954 studs. Sources: the two geometry reports and
`build.log`. The peer review was read-only; its remaining art findings are
not considered resolved merely because export checks pass.

The final `compare-master.png` uses the unchanged first idle keyframe and
the best camera found in 1,764 deterministic search evaluations. Master IoU
is **0.605861 / 0.85 (FAIL)**. Blender's alpha silhouette scores 0.605863;
its agreement with the independent raster is 0.999614. Camera: yaw 14.4135
degrees, pitch -4.0264 degrees, distance 88.7464 studs, focal length 615.9186 mm
on a 36 mm horizontal sensor. Exact location, target, bounds, trace, model and
pose hashes are in `compare-master.json`. This is a numerical best within the
recorded bounds, not proof of the original camera or a global optimum. The
reference mask includes a small shadow bridge between the feet. It was not
edited to improve the score.

The final paired image still does **not** read as the master at a glance:
the fitted near-frontal view exposes the parallel stance, face patches,
flat sac windows, squared shoulder transitions and simplified pectorals.
The cannon and claws remain less sculpted. These are remaining art failures,
not waived checks.

`python -B assets/models/aliens-v2/kit/run_anim.py lancer all` completed with
exit 0. All six clips (idle, walk, attack, jump, fall, toolHold) pass XML and
Blender action validation; their sources are unchanged and every report was
regenerated after the final model. Walk mean slide is 0.065200 studs/s against
0.3, peak 1.042688 studs/s, minimum foot Z -0.000520 studs. Pose-reference IoUs
range from 0.389203 to 0.797556 and are not visual acceptance. Sources:
`animation-all.log`, `anims/*-report.json`, `surface-acceptance.json`.

Final result: technical checks and animation rerun pass; top silhouette,
master silhouette and master-art acceptance fail. The next art pass needs
better head/armor/foot anatomy and a resolved stance/reference mismatch;
changing source idle poses or reference calibration was outside this brief.

All 56 protected source/reference hashes match the saved baseline. No Studio,
import, upload, mobile test, publish or commit was performed.
