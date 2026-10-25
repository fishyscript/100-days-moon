# Scythe organic surface review

Authority: `tmp/codex-briefs/alien-surface-v3.md`, `docs/specs/alien-remake.md`,
and `assets/concepts/aliens-2026-10-24/scythe/master.png`.

## Baseline / round 0

The current carve has severe horizontal extrusion terraces, a vertical box for
the crest, webbed claws, and scattered colour patches. Its silhouette numbers
do not establish visual acceptance. The master has a swept longitudinal crest,
egg-shaped muscles, separate chest halves, narrow waist, five dorsal spines,
three long left claws, three tucked right claws, three toe claws per foot, and
a curved bone blade with a thin red inset.

## Work ledger

- Approved steps: dense bone-aligned sampling; per-part union and faceting;
  colour-family paint and regional relief; thin details; master iteration;
  regression/export/rig/animation checks and final self-review.
- Ruling: modify this assigned folder in the shared checkout, preserving a
  `.runtime/surface-baseline/`; the user explicitly requests this in-place
  rebuild and no commit. No worktree or commit workflow is needed.
- Ruling: master camera is estimated because no calibrated master camera exists.
  A separate display pose may match the master; authored clip JSONs and rig
  pivots remain unchanged. Any such pose will be saved as explicit input.
- Initial surface tests: four fail because the new module does not yet exist.
- Graphify covers `src/` only; the named asset kit files are read directly.
- No Studio, dependency installation, upload, commit or push is authorized.

## Round 1

Evidence: `.runtime/surface-round-1/compare-master.png`, its preview report and
`compare.json`. 10,244 triangles, 48 objects; IoUs front 0.829281, left 0.827970,
back 0.802578, top 0.690564. Fails all silhouette gates and the triangle budget.
No export attempted. Rounded muscles replace the carve stairs, but the broad
rear crest is incorrect, the shoulder plate borders are jagged and the inherited
idle pose turns the blade/claws edge-on. Relief has six pinched boundary edges
that need split vertex fans. Next: isolate the crown from the neck in the top
sampling clip, reduce redundant relief/detail facets, fix rim topology, fit a
separate master display pose and correct remaining silhouette anatomy.

## Round 2

Evidence: `.runtime/surface-round-2/`. 7,050 triangles, 47 objects, geometry
checks pass after splitting pinched plate fans. IoUs: front 0.854138,
left 0.839306, back 0.813352, top 0.688620. Still fails all gates. Display pose
now exposes the blade and three claws, but the head narrows into a beak because
the top nose is much shorter than the side nose at the fixed calibration.
The chest needs shaped separate panels, the eyes need to follow the face, and
the feet need broader digitigrade knuckles. Next: explicit measured crown
profile, thin-detail correction, continuous silhouette boundary fitting, and
more deliberate chest/shoulder plate shapes. These remain surface geometry,
not intersecting orthographic voxel extrusions.

## Round 3 (rejected silhouette-fitting experiment)

Evidence: `.runtime/surface-round-3/`. 6,946 triangles, 51 objects, geometry
passes. IoUs front 0.854417, left 0.830215, back 0.835668, top 0.743536.
Still below every gate. Continuous projection fitting visibly damages the jaw,
claws and blade because the reference silhouettes disagree. Reject fitting for
the Scythe: master anatomy takes priority. Keep the coherent original solids and
author exact plate boundaries on the rounded flesh, rather than coarse triangles
chosen at region edges. Lighting was also too bright on the bone and glow.

Independent code review found and fixed surface/carve leader-policy leakage,
the hardcoded preview rig filename, and loss of ChitinLight labels in a plate.
The 7,000/64 shared export limits predate this task; they were not changed here.

## Round 4

Evidence: `.runtime/surface-round-4/`. 5,474 triangles, 46 objects; geometry
passes. IoUs front 0.845649, left 0.813068, back 0.797404, top 0.666726.
The silhouette regressed, so this is not accepted. Explicit plate borders are
cleaner but cover too little thigh/shoulder; chest collar plates are absent,
the blade root intersects the hand, and the crown/eye band still look assembled.
Next: restore wrapped thigh/instep armour, add shoulder domes and collar/rib
plates, spread the three claws in depth, and reconcile the toe/crest depth.

## Round 5

Evidence: `.runtime/surface-round-5/`. 6,766 triangles, 48 objects; geometry
passes. IoUs front 0.858921, left 0.744495, back 0.808716, top 0.702529.
Reject the shortened crest and compressed hocks: the side-view regression is
large. The collar patches were pushing inward due to winding and remained
hidden; correct their normals. The eye band needs a continuous wrapped strip
and a supporting jaw rim. Retain uncompressed anatomy, fit the display blade
angle, and reduce Neon brightness while keeping the palette unchanged.

## Round 6

Evidence: `.runtime/surface-round-6/`. 6,922 triangles, 48 objects; geometry
passes. IoUs front 0.853939, left 0.827763, back 0.808939, top 0.673404.
Wrapped eye and full crest are more coherent; the collar and rib plates now
show. Still not master acceptance: neck/shoulder musculature is missing, the
near-frontal camera hides the head length and back spines, three hand claws
overlap in projection, and plate sizes/tones remain simplified. Next: add
bounded neck-to-shoulder muscle lofts and fit the master camera toward the side.

## Round 7

Evidence: `.runtime/surface-round-7/`. 6,922 triangles, 48 objects, geometry
passes. IoUs front 0.865478, left 0.827612, back 0.820042, top 0.675366.
Neck/shoulder connection improved, but all gates still fail. More side camera
reveals the crest and spine row; a display-only wrist fit separates three claw
tips. Found another contour issue: conformed plate tips outside the flesh were
snapping sideways into the body, losing the forearm and thigh points. Retain
their authored contour and borrow only the nearby skin depth.

## Round 8

Evidence: `.runtime/surface-round-8/`. 6,922 triangles, 48 objects. Geometry and
FBX roundtrip pass (maximum bounds error 0.000000477 studs). IoUs front
0.857289, left 0.827612, back 0.823659, top 0.673989: every gate still fails.
The newly retained guard tips are oversized; remove the prior expansion.
The tucked hand is inflated by sampling the blade silhouette; give it a
separate measured profile below the blade. Collar/rib panels partly disappear
inside the torso; conform them to the flesh before adding relief. The head,
feet, and material contrast still fall short of the master. Not accepted.

## Round 9

Evidence: `.runtime/surface-round-9/`. 6,898 triangles, 48 objects; geometry
passes. IoUs front 0.865756, left 0.827068, back 0.822454, top 0.672614.
Still not accepted. Independent visual review identified duplicate sampled and
traced thigh/instep armour, excessively dark major plates, and missing torso
wrap. The right hand no longer samples blade volume, but its patch still
intersects the blade in projection. Remove duplicated armour and restore
sampled flank/back coverage. Do not mistake export validity for art acceptance.

## Round 10

Evidence: `.runtime/surface-round-10/`. 7,092 triangles, 49 objects; geometry
passes, triangle budget fails. IoUs front 0.871587, left 0.831113, back
0.827127, top 0.672996. Wrapped thighs and torso are more coherent, but the
neck inherited a stray sampled armour strip. Stronger lighting overexposes
bone; reject it and use ChitinLight on broad plate faces with the fixed palette.
The feet, jaw, chest detail and blade mount remain visibly unlike the master.
Next: remove the stray neck plate, narrow only the crown's distal width, place
the tucked hand behind its blade, and simplify tiny glow grooves for budget.

Independent fixed-reference measurements: top toe extent is Y=-1.404 while
left foot extent below Z=.35 is Y=-.928; top nose reaches Y=-1.294 while left
head reaches Y=-1.595. These conflict at the unchanged calibration. They explain
part of the top deficit; they do not excuse the other visible modelling gaps or
establish that the requested IoU thresholds are impossible.

## Round 11 - current exported candidate, NOT ACCEPTED

Evidence: `compare-master.png`, `compare.json`, `surface-report.json`,
`mesh-report-Scythe.json`, `master-camera.json` and `surface-acceptance.json`.
The comparison is rendered from the final `Alien_Scythe.blend`, using the
explicit display pose and estimated master camera. The native model stays in
its T-pose. 6,772 triangles / 7,000; 51 objects / 64. Geometry, 15-part/15-joint
rig validation and FBX roundtrip pass; maximum roundtrip bounds error is
0.000000477 studs.

| View | IoU | Required | Result |
|---|---:|---:|---|
| Front | 0.869917 | 0.88 | FAIL |
| Left | 0.830739 | 0.88 | FAIL |
| Back | 0.824811 | 0.85 | FAIL |
| Top | 0.668318 | 0.85 | FAIL |

Self-review: the body has rounded masses rather than carve terraces, and the
blade no longer has the right-hand patch protruding through its face. Broad
plate tones and wrapped thigh coverage are improved. However, **it does not
read as the master at a glance**. The neck remains too plain, the jaw and teeth
lack the master's interlocking shape, collar/chest plates look assembled and
angular, lower feet have heavy boot-like heels, and the blade needs a more
continuous tapered sweep. Three left-hand claws are distinct, but their curves
remain too uniform; five dorsal spines exist, but the posed silhouette exposes
them differently. All four silhouette gates fail. This is an incomplete art
candidate, not a finished Scythe or an accepted replacement.

Technical checks: the original loft/carve regression selftest returned
`SELFTEST PASS` (30 discovered tests, one bpy-only skip; the separate Blender
regression passed). The final focused run passed 27 tests. Independent review
fixes include preserving mixed Chitin/ChitinLight faces, splitting pinched
plate boundary fans, isolating surface leader selection from carve policy,
removing duplicate thigh/instep plates and correcting blade thickness metadata.
Animation rerun and source/contract preservation evidence is recorded in
`surface-acceptance.json`; pose-reference IoUs are reported separately from
XML/action correctness. No Studio, upload, dependency installation or commit.

Final audit: all five clips (`attack`, `fall`, `idle`, `jump`, `walk`) pass
XML/action validation; walk slide is 0.011228 studs/second against a 0.3 target.
Posed-reference IoUs still range from 0.423854 to 0.680407; these are not art
acceptance. All 29 protected source/reference hashes match the saved baseline.
Joint pivots, root, part names, attachments, equipment handle/limb and reference
calibration are unchanged. Recorded anatomy counts are 3 left claws, 3 tucked
right claws, 6 toe claws, 5 dorsal spines and 10 teeth. The rendered master
comparison has been regenerated from the same final native model as the export.

Next work: remodel the head/jaw and chest plate boundaries against the master,
then the digitigrade feet and blade sweep. Revisit the conflicting top/left
landmarks explicitly without silently changing reference calibration. Preserve
the current rig and source clips. Re-run the wrapper and update this review;
do not mark visual acceptance from budget or export checks alone.
