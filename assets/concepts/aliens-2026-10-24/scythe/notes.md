# Scythe reference views — 2026-10-24

## Status and authority

All four turnaround images, eleven pose images, both labelled sheets and the requested records are present. **Exact cross-view / 1:1 modelling acceptance is NOT met.** The remaining issues below must be resolved when establishing one coherent model; these images are not a validated orthographic blueprint.

Authority: `master.png` and `docs/specs/alien-remake.md`; requirements: `tmp/codex-briefs/alien-refs-views.md`. The unfinished step-1 notes were not used as design authority. Master was preserved byte-for-byte: SHA-256 `BDBBEA710B2E283BE829E85B8987647EC6DA04B4D67E8396F35262D84DF51B9E`.

Every creature image was produced with built-in `image_gen.imagegen`. Every step-2 call attached the master, and every call after the first attached the front T-pose. Some calls also attached the side or prior pose as stated in `prompts.json`. Scripts only detect pixels, crop, uniformly scale, pad and compose labelled sheets. No Blender, Roblox Studio, publishing or commit was performed.

## Files and provenance

- `sheet.png`: four turnaround views, 1536 x 1100.
- `poses.png`: all eleven poses, 2304 x 2200.
- `prompts.json`: complete prompts, attached inputs, selected/rejected/failed status and reviews; inherited master entry retains step-1 provenance.
- `generated-sources.json`: filename-to-original-generated-PNG map in the step-1 format. Originals remain in the built-in tool's generated-images folder.
- `measurements.json`: reproducible foreground measurements of master plus fifteen selected views.
- `landmarks.json`: manually estimated joint/landmark coordinates.
- `side-extents.json`: measured visible extents within explicitly stated side-view windows.
- `normalization.json`: final output height, placement and scale rationale.
- `image-workflow.ps1`: image measurement, uniform normalization and sheet assembly. No creature construction.
- `file-list.txt`: exact absolute paths for the complete folder.
- `*-attempt-NN.png`: retained iterations. Back attempt 02 and windup attempt 01 are also retained snapshots of the subsequently selected versions; they are not additional approved designs.

The selected back is generation 02. Generations 01, 03 and 04 did not improve the complete result. The final passing view is generation 04, front walk is generation 03, and follow-through is generation 02. Windup generation 02 produced no image: the image service returned `moderation_blocked` for the non-graphic fantasy arm-alignment correction; its failed prompt and request ID are recorded. Windup generation 01 remains selected with an explicit attachment warning.

## Scale and foreground method

Coordinates are zero-based, inclusive `[left, top, right, bottom]`. All selected individual views are 1536 x 1024. The master is 1024 x 1536 and is not at turnaround scale.

Foreground detection in `ScytheImages.Fore`:
- colour channel spread >= 14 and minimum channel < 235, OR maximum channel < 160.
- This separates the dark/coloured creature and warm bone from the near-neutral pale background without counting most soft shadows.
- Tiny pale highlights/antialias pixels can be missed. Bboxes are threshold measurements, not manually traced masks.
- Local padding seams, subtle background gradients and faint shadows remain visible in some images. Measurement excludes most of them.

Front, back and side height = **900 px**. Nominal height 6.6 studs gives approximately **136.36 px/stud**. Ground row is **962**; standing top row is **63**. Front margin: 100/100 px horizontally and 63/61 px vertically. Back width/front width = **1325/1336 = 0.99177** (0.823% narrower). Side height/front height = **1.00000**.

Top projection is **380 px deep**, not 900 px tall: a vertical camera foreshortens body height. Its arm-span width equals front at **1336 px**, retaining the intended horizontal scale. Scaling top depth to 900 px would inflate the creature by 2.37x and contradict one-scale orthographic projection. This is an explicit interpretation of the brief's otherwise incompatible equal-pixel-height instruction.

Poses keep approximately the same rigid-head size through uniform scaling. Their bbox heights change as joints bend; crouch and airborne images were not inflated to standing height. Exact part-by-part scale is not established. Final passing head is approximately 5% smaller than the main side reference, and fall is slightly smaller to retain margins.

### Selected foreground bboxes and ratios

`H/Hf` and `W/Hf` use front height Hf = 900 px. Values are measured after normalization.

| File | Bbox [L,T,R,B] | W x H | H/Hf | W/Hf |
|---|---|---:|---:|---:|
| master.png | [46,73,960,1442] | 915 x 1370 | 1.5222 | 1.0167 |
| tpose-front.png | [100,63,1435,962] | 1336 x 900 | 1.0000 | 1.4844 |
| tpose-back.png | [105,63,1429,962] | 1325 x 900 | 1.0000 | 1.4722 |
| tpose-left.png | [598,63,937,962] | 340 x 900 | 1.0000 | 0.3778 |
| tpose-top.png | [100,322,1435,701] | 1336 x 380 | 0.4222 | 1.4844 |
| pose-idle-front.png | [438,83,1097,962] | 660 x 880 | 0.9778 | 0.7333 |
| pose-idle-left.png | [593,83,942,962] | 350 x 880 | 0.9778 | 0.3889 |
| pose-walk-contact-left.png | [328,90,1206,962] | 879 x 873 | 0.9700 | 0.9767 |
| pose-walk-passing-left.png | [460,76,1074,962] | 615 x 887 | 0.9856 | 0.6833 |
| pose-walk-front.png | [468,90,1066,962] | 599 x 873 | 0.9700 | 0.6656 |
| pose-attack-windup-left.png | [309,126,1226,962] | 918 x 837 | 0.9300 | 1.0200 |
| pose-attack-strike-left.png | [220,214,1315,962] | 1096 x 749 | 0.8322 | 1.2178 |
| pose-attack-follow-left.png | [346,124,1189,962] | 844 x 839 | 0.9322 | 0.9378 |
| pose-jump-crouch-left.png | [259,375,1276,962] | 1018 x 588 | 0.6533 | 1.1311 |
| pose-jump-air-left.png | [300,129,1235,820] | 936 x 692 | 0.7689 | 1.0400 |
| pose-fall-left.png | [269,71,1266,910] | 998 x 840 | 0.9333 | 1.1089 |

### Front/back contour comparison

Whole-canvas foreground intersection-over-union after horizontally reflecting the back: **0.8809214796** for selected generation 02. Difference occupies **11.91% of the union**. This is NOT the brief's within-a-few-percent silhouette match, despite close bbox dimensions. Generation 03 scored 0.7690; generation 04 scored 0.8405. No nonuniform warp or local shape manipulation was used to improve these scores.

## Landmark rows and columns

Manual visual estimates on final normalized images. Allow approximately +/-10 px for visible landmarks and +/-25 px for joints hidden under armour/overlapping limbs. Head top and sole rows are anchored by the measured silhouette. These are annotation estimates, not solved 3D joint centres. R/L always means anatomical right/left.

### Front T-pose

| Landmark | Pixel column x / row y |
|---|---|
| Head top | (794,63) |
| Chin, lower prong end | (794,226) |
| Neck base | (794,264) |
| Shoulder line | y275; R (698,275), L (890,275) |
| Elbows | R (527,275), L (1063,275) |
| Wrists | R approximately (395,301), L (1254,268) |
| Small right-hand fingertip | (336,349), beneath blade root |
| Right blade tip | (107,585) |
| Left three claw tips | approximately (1435,326), (1406,369), (1336,356) |
| Waist | (794,427) |
| Hips | R (749,476), L (839,476) |
| Knees | R (711,641), L (876,641) |
| Raised ankle/hock hinges | R (706,755), L (881,755) |
| Distal foot/toe knuckles | R (695,910), L (891,910) |
| Soles | R (695,962), L (891,962) |

The visible right wrist is below the horizontal shoulder/elbow line because the tucked hand and blade mount are not a perfectly straight, open-palm rest pose. Preserve this as a discrepancy, not a new required hinge.

### Left T-pose

| Landmark | Pixel column x / row y |
|---|---|
| Head top, rear crown | (852,63) |
| Chin, lower prong end | approximately (600,238) |
| Neck base | (803,272) |
| Shoulder line | approximately (824,285), partly hidden by near hand |
| Elbows | projected near (824,285), occluded/end-on |
| Wrists | projected near (824,285), occluded/end-on |
| Near left claw tips | approximately (786,328), (826,346), (860,330) |
| Far right blade tip | occluded; not measurable from this view |
| Waist | (809,421) |
| Hips | (819,469) |
| Knees | (803,641) |
| Raised ankle/hock | (899,764) |
| Distal toe knuckle | (815,909) |
| Soles | y962; approximately x803 |

The raised hock is the candidate R15 ankle articulation; the long distal digitigrade foot continues to the toes. Do not silently treat both the hock and toe knuckle as extra rigid leg segments: the spec requires fifteen main segments. Exact mapping needs reconciliation in the model.

### Left-view front/back extents

The camera faces the creature's left side; smaller x is front, larger x is back. The following are actual foreground bounds in stated sampling windows (`side-extents.json`). These are visible projected extents, not semantic segmentation: the head window includes nearby neck/spine overlap; chest includes the foreshortened hand and attached dorsal detail; a boundary touching the window edge is clipped by that window. Do not loft the torso through the foreground hand.

| Part | Sampling rows | Front x | Back x | Qualification |
|---|---:|---:|---:|---|
| Head | 63–240 | 598 | 890 | Rear crown itself is approximately x882; x890 includes adjacent neck/spine overlap. |
| Chest | 270–387 | 715 | 918 | Includes near hand/spine; rear core-torso boundary is visually nearer x880. |
| Belly | 388–449 | 751 | 883 | Lower end includes waist/hip armour. |
| Thighs | 450–623 | 756 | 892 | Both legs overlap. |
| Shins | 656–754 | 781 | 932 | Window clips the rear hock tip; complete overall silhouette reaches x937. |
| Feet | 780–962 | 692 | 923 | Long distal foot plus toe fan; overlapping feet. |

## Part inventory from master/spec

Fifteen rigid main segments: Head; UpperTorso; LowerTorso; LeftUpperArm, LeftLowerArm, LeftHand; RightUpperArm, RightLowerArm, RightHand; LeftUpperLeg, LeftLowerLeg, LeftFoot; RightUpperLeg, RightLowerLeg, RightFoot.

Attached visible details:
- Long swept dark wedge head, one continuous crimson eye slit, split lower jaw with two pointed chitin prongs; small bone teeth. Tooth count is not stable enough to define topology.
- Maroon neck/tendons; paired chitin chest plates around one pointed exposed crimson core; layered abdominal plates, narrow waist and pelvis armour.
- One intended dorsal midline row of five graduated bone spines, topmost root with strong crimson accent. Generated front/back projections introduce ambiguous lateral spike tips.
- Paired shoulder caps; upper-arm chitin/tendons; long forearm plates; exposed elbow and wrist regions.
- One bone crescent fused along RIGHT forearm, dark mount, thin crimson inner channel, and small right hand tucked inside arc. No separate handle, second blade or left weapon.
- LEFT hand: exactly three long separated bone claws, no added fourth thumb.
- Paired thigh plates, knee caps, shin plates, raised hocks and long digitigrade feet; three bone front toes per foot. Small rear bone-looking heel facets are visible in some side poses but are not a new fourth toe contract.
- No tail, wings, cloth, hoses, props or independent ornaments.

Palette authority: Chitin #2B2326; ChitinLight #4A3A40; Flesh #5E2B3A; Bone #C9BBA6; Crimson #FF2A34; CrimsonDark #5A0C14. Generated illumination creates shades outside exact swatches; surfaces remain faceted and untextured but are not indexed palette art.

## Per-view acceptance and unresolved differences

| View | Checked against master/spec | Remaining inconsistency |
|---|---|---|
| Front | Correct right weapon at image left, continuous eye, chest core, three left claws and three toes each, horizontal arms, complete frame. | Paired lateral neck spikes do not unambiguously represent the master's single dorsal row. Small jaw gap. Tucked right hand is not open/palm-down. Right wrist is below shoulder line. Front plate/facet layout and head frontal width are inferred. |
| Back | Correct image-right weapon, three-claw hand, posterior heel surfaces, no rear chest core, 900px height. | 0.8809 mirror IoU; shoulder, forearm, blade, knee and heel contour drift. Central five spines plus lateral tips do not reconcile exactly with master/front. Back plates and heel geometry inferred. |
| Left | Faces left; arms foreshortened to near hand/end caps; 900px height; digitigrade profile. | Jaw clearly open. Far blade hidden, so its true thickness/depth is unresolved. Legs retain natural digitigrade bend rather than literal straight rest stance. Some landmarks differ in height from front. |
| Top | Direct overhead direction, front toward bottom; correct weapon side; span matches front. | Broad blade surface, crown/shoulder depth, dorsal-spine overlap and visible toe footprint do not establish exact orthographic cross-sections. Cannot equate projected depth to standing height. |
| Idle front | Relaxed slight knee bend, arms lowered, right blade ready. | Paired spines/jaw gap; arm/foot positions are not exactly corroborated by side idle. |
| Idle left | Facing left, lowered arms, mild crouch. | Some frontal chest/foot surface exposure, open jaw, blade root/length and foot spacing differ from front. |
| Walk contact left | Left foot forward and right blade arm forward with opposite arm back; grounded feet. | Broad stride, rear heel contact ambiguous; body twist/camera yaw not separable; open jaw and local plate changes. |
| Walk passing left | Final near-left thigh connects to planted foot; far-right foot raised; closed mouth. Independently re-reviewed. | Raised right foot still slightly trails pelvis rather than passing directly under it. Faint shadow remains. Final head scale approximately5% smaller than main side. |
| Walk front | Right blade still image left; both feet closer to same ground row after correction. | Approximately15px contact-row difference remains. Stride and forward arm foreshortening read much closer to idle than side contact. Faint shadow. |
| Attack windup left | Raised blade high behind shoulder; left hand forward; knees flexed. | IMPORTANT: blade root appears rotated roughly90degrees relative to raised forearm through wrist-like junction. Violates the rigid forearm-fused blade contract. Corrective generation failed. Do not use this wrist angle as rig authority. |
| Attack strike left | Clear diagonal down/forward crescent path, braced stance. | Blade longer/broader, torso/foot presentation somewhat three-quarter, jaw open; not a proven rigid re-pose. |
| Attack follow left | Revised blade crosses low in front of near hip/thigh toward left; feet grounded. Independently re-reviewed. | Blade broadens/curves relative to passing/front; arm handedness ambiguous at shoulder overlap without substantial torso twist; slight open jaw. |
| Jump crouch left | Deep grounded crouch; arms swept back; reduced projected height at approximate reference scale. | Some three-quarter torso/feet, jaw gap, variable blade curve/root and dorsal-spine spacing. |
| Jump air left | Both feet clear ground; bent knees and compact airborne silhouette. | Unequal leg tuck; one leg extends more. Near claw arm is farther back than prompt. Some torso yaw, open jaw, variable blade thickness/length. |
| Fall left | Arms out, legs lowered, no ground contact. | Some torso/foot yaw, open jaw, slight head-scale reduction, a bone-looking neck highlight not firmly established by master. |

Across all side poses, camera yaw and intentional torso twist cannot be reliably separated. Several soles lie on different rows despite the requested level orthographic ground plane. Glow shapes, spine visibility, bone hue, face facets and armour boundaries drift. Uniform resizing fixes framing, not these geometry errors. No exact orthographic camera, shared 3D rig, rigid blade continuity or one-to-one mesh fit is claimed.

## Independent review and reproducibility

A separate GPT-6 Astra reviewer inspected the master, both sheets and individual problematic poses. It found support-side reversal and backward follow-through in earlier iterations; those were regenerated and re-reviewed. The reviewer confirmed the final left support leg and corrected low-crossing follow-through, while retaining the unresolved geometry findings above. Review is visual evidence, not model/Studio validation.

Run from repository root (no dependency install needed):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File assets/concepts/aliens-2026-10-24/scythe/image-workflow.ps1 -Action measure
powershell -NoProfile -ExecutionPolicy Bypass -File assets/concepts/aliens-2026-10-24/scythe/image-workflow.ps1 -Action iou
powershell -NoProfile -ExecutionPolicy Bypass -File assets/concepts/aliens-2026-10-24/scythe/image-workflow.ps1 -Action extents
powershell -NoProfile -ExecutionPolicy Bypass -File assets/concepts/aliens-2026-10-24/scythe/image-workflow.ps1 -Action sheets
```

For original-to-final framing, copy the chosen source from `generated-sources.json` to its local output, then invoke `-Action normalize -File <filename> -Height <height> -Baseline <bottom>` using `normalization.json`. Only whole-image uniform scaling/cropping/padding occurs. Rebuild sheets after any selected image changes and rerun measurements; the recorded tables otherwise become stale.

