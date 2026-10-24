# Brute reference views - 2026-10-24

Scope: brute only, following [step-2 brief](../../../../tmp/codex-briefs/alien-refs-views.md), approved [alien-remake spec](../../../../docs/specs/alien-remake.md), [master.png](master.png), and the subsequently available [step-1 inventory](../notes.md#brute-visible-inventory). No Studio or commits. No writes to sibling alien folders or parent records. All creature pixels came from built-in `image_gen.imagegen`; scripts only measured, cropped, uniformly scaled, padded and made labelled composites. Full call text is in [prompts.json](prompts.json); original generated paths are in [generated-sources.json](generated-sources.json).

## Status and authority

All 16 requested single-image deliverables and both labelled sheets exist. There were 25 built-in generation calls; all 25 original attempts are retained, including 9 non-selected tries. This is a reference package with unresolved inconsistencies, **not exact 1:1 multiview approval**. Use the master for identity; use the measurements below to expose conflicts rather than silently changing geometry to fit each illustration.

The supplied master was preserved byte for byte. SHA-256: `33BF6DA454E81E02B48AC783FAA31C9081420AAFEDA2499F364BE6D3B1EAB467`. Its original generator path is recorded in generated-sources.json. The final-file source mapping refers to the untouched generator file; processing.json records the crop/scale/padding used to derive each final PNG.

Every call after the first attached master.png AND the then-current tpose-front.png. Front v01 served the front correction; front v02 served most other images; front v03 added the fourth left claw and served subsequent corrections. `front_reference_version` in prompts.json identifies that history. The eventual fourth-claw correction therefore was not retrospectively attached to earlier calls; their preserved prompts and input-version records remain truthful.

## Scale, foreground detection and agreement

Source: [measurements.json](measurements.json), reproducible with [process-images.ps1](process-images.ps1) and [processing.json](processing.json).

- Pixel coordinates are zero-based, origin top-left; bbox is inclusive `left, top, right, bottom`. Mask: alpha >127 and either RGB max-min >13 or minimum RGB channel <170. This separates colored/dark creature pixels from the pale nearly neutral background; antialiasing adds roughly one-pixel uncertainty. No pixels were painted or warped to improve scores.
- Front/back/left final foreground heights are exactly **1000 px**, top row 72 and sole row 1071, on **2000 x 1140** canvases. Front width is **1727 px**; back is **1695 px** (ratio **0.981471**, 1.8529% narrower). Treating the specified 7.6-stud height as highest dorsal spine to sole gives an approximate **131.579 px/stud**; anatomical skull height differs from that total.
- The top view preserves the **1727 px lateral arm span**, rather than stretching projected body depth to standing height. Its 600 px projected depth is not a standing-height measurement. Side/top/weapon naturally have more empty space on some sides; all full silhouettes are contained.
- Weapon pair is uniformly resized to **536 px** total length, close to the approximately 534 px club length in front. Each weapon is shown at that scale; the combined pair bbox is wider than either individual weapon.
- Poses use **2000 x 1400** canvases, a shared ground row **1316**, and extra overhead room for windup. Subtract 245 from pose Y to compare ground-relative heights with turnaround Y. Airborne bottom rows are 1120 (jump) and 1160 (fall), leaving 196/156 px above that ground. Canvas padding does not change image scale.
- Pose scale is an **estimate**, using the rigid crown's long axis in side views and its width in front views, targeting about 215 px and 160 px respectively. Raw endpoints and scale factors are in processing.json. This avoids expanding crouches to standing height, but does not establish all segment dimensions are identical.
- Mirrored front/back foreground IoU: **0.92543149**; symmetric difference/union **7.4569%**; back/front foreground area **0.98498245**. Symmetric nearest-boundary distance is **6.13 px mean**, **18.14 px at P95**, **124.21 px maximum** (0.61%, 1.81%, 12.42% of standing height). The large local outlier and 7.46% union mismatch mean a strict whole-silhouette few-percent gate remains unresolved, even though overall height/width and most edge distances are close.
- Rear attempt 04 improved width ratio to 0.994210 but worsened IoU to **0.90811714**. It was rejected; final back uses attempt 03. These are image-comparison scores, not Blender model IoU or proof of shared geometry.

## Foreground bounds and ratios

Width/height ratios use final front width 1727 and standing height 1000. Includes held weapon where visible; weapon.png's bbox covers both weapon views. Individual source bboxes and uniform scale factors are in measurements.json.

| Image | Canvas | Bbox L,T,R,B | Foreground W x H | W/front W | H/front H |
|---|---:|---|---:|---:|---:|
| [tpose-front.png](tpose-front.png) | 2000 x 1140 | 136, 72, 1862, 1071 | 1727 x 1000 | 1.0000 | 1.0000 |
| [tpose-back.png](tpose-back.png) | 2000 x 1140 | 152, 72, 1846, 1071 | 1695 x 1000 | 0.9815 | 1.0000 |
| [tpose-left.png](tpose-left.png) | 2000 x 1140 | 722, 72, 1277, 1071 | 556 x 1000 | 0.3219 | 1.0000 |
| [tpose-top.png](tpose-top.png) | 2000 x 1140 | 136, 270, 1862, 869 | 1727 x 600 | 1.0000 | 0.6000 |
| [weapon.png](weapon.png) | 2000 x 1140 | 763, 302, 1236, 837 | 474 x 536 | 0.2745 | 0.5360 |
| [pose-idle-front.png](pose-idle-front.png) | 2000 x 1400 | 496, 318, 1502, 1316 | 1007 x 999 | 0.5831 | 0.9990 |
| [pose-idle-left.png](pose-idle-left.png) | 2000 x 1400 | 593, 339, 1406, 1316 | 814 x 978 | 0.4713 | 0.9780 |
| [pose-walk-contact-left.png](pose-walk-contact-left.png) | 2000 x 1400 | 429, 418, 1570, 1316 | 1142 x 899 | 0.6613 | 0.8990 |
| [pose-walk-passing-left.png](pose-walk-passing-left.png) | 2000 x 1400 | 525, 384, 1474, 1316 | 950 x 933 | 0.5501 | 0.9330 |
| [pose-walk-front.png](pose-walk-front.png) | 2000 x 1400 | 507, 349, 1492, 1316 | 986 x 968 | 0.5709 | 0.9680 |
| [pose-attack-windup-left.png](pose-attack-windup-left.png) | 2000 x 1400 | 483, 185, 1516, 1316 | 1034 x 1132 | 0.5987 | 1.1320 |
| [pose-attack-strike-left.png](pose-attack-strike-left.png) | 2000 x 1400 | 446, 511, 1552, 1316 | 1107 x 806 | 0.6410 | 0.8060 |
| [pose-attack-follow-left.png](pose-attack-follow-left.png) | 2000 x 1400 | 433, 417, 1565, 1316 | 1133 x 900 | 0.6561 | 0.9000 |
| [pose-jump-crouch-left.png](pose-jump-crouch-left.png) | 2000 x 1400 | 486, 635, 1512, 1316 | 1027 x 682 | 0.5947 | 0.6820 |
| [pose-jump-air-left.png](pose-jump-air-left.png) | 2000 x 1400 | 308, 149, 1690, 1120 | 1383 x 972 | 0.8008 | 0.9720 |
| [pose-fall-left.png](pose-fall-left.png) | 2000 x 1400 | 724, 86, 1275, 1160 | 552 x 1075 | 0.3196 | 1.0750 |

## Front landmark rows and columns

Source: visual annotation of [front attempt 03](tpose-front-attempt-03.png), transformed into [tpose-front.png](tpose-front.png). These are approximate **joint centres**, not automatic rig extraction: allow roughly 6-15 px annotation uncertainty. Source coordinates and transformations are retained in [landmarks.json](landmarks.json). Anatomical RIGHT is image left. The shoulder joint line is nearly horizontal; armor upper edges are not the joint line.

| Landmark | Column X | Row Y |
|---|---:|---:|
| Highest dorsal spine | 997 | 72 |
| Head/crown top | 997 | 155 |
| Chin (not tusk tip) | 997 | 324 |
| Neck seam | 997 | 354 |
| Right shoulder joint | 826 | 365 |
| Left shoulder joint | 1167 | 365 |
| Right elbow | 602 | 379 |
| Left elbow | 1390 | 379 |
| Right wrist (club fist) | 296 | 385 |
| Left wrist | 1688 | 385 |
| Right clenched fingertip boundary | 148 | 402 |
| Left claw 1 tip | 1859 | 373 |
| Left claw 2 tip | 1851 | 413 |
| Left claw 3 tip | 1832 | 443 |
| Left thumb tip | 1753 | 472 |
| Waist | 997 | 624 |
| Right hip | 878 | 690 |
| Left hip | 1114 | 690 |
| Right knee | 856 | 805 |
| Left knee | 1136 | 805 |
| Right ankle | 817 | 957 |
| Left ankle | 1175 | 957 |
| Right sole | 815 | 1071 |
| Left sole | 1175 | 1071 |
| Club pommel | 207 | 283 |
| Club lowest crystal tip | 222 | 815 |

The front's left palm is down but finger tips curl slightly. The right hand is a closed grip, the explicit club exception to open palms. Front dorsal spines below the highest are intentionally occluded by the head/torso; they are not meant to be removed.

## Left landmark rows and columns

Source: visual annotation of [left attempt 01](tpose-left-attempt-01.png), transformed into [tpose-left.png](tpose-left.png). Front is toward image LEFT. Because the T-pose arms point toward/away from the camera, shoulder/elbow/wrist depth cannot be solved from this image: their listed projections share a row and are **inferred (verify)**. The far fist/club projection is notably farther back than the near hand; reconcile it in 3D.

| Landmark | Column X | Row Y |
|---|---:|---:|
| Highest dorsal spine | 1087 | 72 |
| Head/crown top | 907 | 131 |
| Chin (not tusk tip) | 794 | 306 |
| Neck seam | 873 | 363 |
| Shoulder projected centre | 1017 | 379 |
| Elbow projected centre (occluded) | 1017 | 379 |
| Wrist projected centre (foreshortened) | 1017 | 379 |
| Near fingertip end cap | 1001 | 379 |
| Far club fist (occluded; inferred) | 1167 | 379 |
| Waist | 996 | 604 |
| Hip | 1017 | 679 |
| Knee | 947 | 805 |
| Ankle | 1020 | 963 |
| Soles | 975 | 1071 |

Approximate front/back envelope for each part, excluding unrelated club pixels. These envelopes are annotated visible/inferred part boundaries within the stated Y band, not a promise that every row in the band has the same width. Near arm armor occludes some chest contour; overlapping feet prevent recovery of a unique far-foot shape. Source: tpose-left.png and landmarks.json.

| Side part | Y band | Front extent X | Back extent X |
|---|---:|---:|---:|
| Head including crown/tusk | 131-348 | 723 | 912 |
| Chest + back carapace; shoulder overlaps | 394-557 | 795 | 1211 |
| Belly/waist shell | 557-627 | 828 | 1150 |
| Thigh shell | 630-790 | 895 | 1112 |
| Shin shell | 818-972 | 959 | 1119 |
| Foot including bone toes/heel | 980-1071 | 818 | 1107 |

## Part inventory to preserve

Sources: master.png, [step-1 brute inventory](../notes.md#brute-visible-inventory), tpose-front.png, tpose-back.png and tpose-left.png.

- Fifteen rigid rig segments per spec: Head; UpperTorso; LowerTorso; Left/Right UpperArm, LowerArm, Hand, UpperLeg, LowerLeg, Foot. Neck, waist, shoulder, elbow, wrist, hip, knee and ankle folds show maroon flesh. These are proposed modelling segments, not meshes already built.
- One low broad crown, cheek/jaw shells, two large curved bone tusks, two small crimson eyes and a closed tooth seam. Full tiny tooth count is not defined by the master.
- Two broad pectoral shells with one connected branching crimson fissure network; overlapping ribs/abdomen/pelvic shell. Exact crack path in generated front is more symmetric than master (see below).
- One domed back-carapace assembly with **six** bone spines on a single sagittal row, descending in size. Six visible in final back and side. No separate lateral shoulder-horn cluster.
- Two giant shoulder caps; paired upper-arm armor/joint wedges; two elongated forearm guards and undershells; two hand-back plates and segmented knuckles. Empty anatomical left hand has **four bone claw tips**: three fingers and a shorter opposing thumb. Right-hand digit total is partly hidden by its grip.
- Two thigh shells, knee caps, shin guards and instep shells. **Three forward bone toes per foot**. Side generations also suggest a pale heel/rear wedge that is not securely established by the master (verify).
- One separate bone-shaft club, gripped in RightHand. One irregular crimson/dark-crimson crystal striking head with bone prongs/casing, and a small faceted pommel. It is neither fused to the forearm nor a second weapon. Left hand supports the same handle for smash only.
- Minimum major-shell inventory from master: **19** (crown 1, back region 1, shoulders 2, pectorals 2, forearm guards 2, hand backs 2, pelvis 1, thighs 2, knees 2, shins 2, insteps 2). Triangular shading facets are not separate plate objects. Additional face/rib/abdomen/knuckle panels and hidden surfaces are unresolved.
- Requested palette: Chitin #2B2326; ChitinLight #4A3A40; Flesh #5E2B3A; Bone #C9BBA6; Crimson #FF2A34; CrimsonDark #5A0C14. Images contain lighting/antialiasing variations rather than exact six-value indexed pixels. Use the spec hex values when assigning materials.

## Unresolved inconsistencies, by view

These are visual observations of the named PNGs and the quantified comparisons above; they are explicit handoff limitations, not solved geometry.

| Image(s) | Remaining inconsistency |
|---|---|
| master vs front/side | T-pose head reads smaller relative to the shoulder span and chest than master; relaxed master is hunched, so exact rest-pose proportions cannot be reconstructed unambiguously. Shoulder/forearm plate outlines and tusk curvature drift. |
| tpose-front | Chest fissures became more symmetric with a sharper central diamond/triangle than the master's irregular branching crack. Left fingers remain slightly curled instead of perfectly flat. Tooth seam has visible dark gaps; exact closed-mouth geometry is not proven. |
| tpose-back | Mirrored width and height are close but exact contour mismatch remains: forearm edges, empty-hand fingers, calf/foot shapes, club cluster and torso edges. Rear underside/heel panels are inferred from a front-right master, so their design is provisional. |
| tpose-left | Total height matches, but skull/chin, shoulder, waist, hip and knee heights do not all match front exactly (compare landmark tables). Large near end-cap hand obscures chest. Far club is displaced rearward in the side projection even though both T-pose arms should share fore/aft depth. Pale heel wedge and slight knee/hock bend differ from a perfectly straight neutral leg. |
| tpose-top | Improved from attempt 01 but still shows some face/chest/tusk and club-side surfaces; strict nadir occlusion remains uncertain. About five distinguishable spine projections appear, with lower ones occluded/merged rather than independently countable. The hanging club still exposes more shaft/head separation than a perfect vertical end-cap projection. Do not build its depth independently from side. |
| weapon | Pair is scale-normalized, but side/front crystal lumps and bone prongs are not a demonstrably rigid 90-degree rotation of one object. Its shaft-to-head ratio and crystal planes differ somewhat from master/held versions. |
| pose-idle-front / pose-idle-left | Left side still has slight oblique torso/foot presentation; the two images differ in arm advance, stance and club angle. Height ratio 0.999 vs 0.978 is only approximate pose/scale agreement. |
| pose-walk-contact-left / pose-walk-front | Side reads a planted forward left foot and trailing right toe, but front's trailing foot appears raised farther from ground. Front/side arm swing and stride are not an exact paired projection. Side plate widths and club-head proportions drift. |
| pose-walk-passing-left | Revision moves right knee forward and makes near left hand empty; lifted foot is somewhat ahead of pelvis rather than exactly underneath. Finger/forearm silhouette differs from idle; right grip is partially occluded. |
| pose-attack-windup-left | Both hands grip the overhead club, but torso and rear foot remain oblique; rear toes point toward viewer. The camera-only retry did not solve this and was rejected. Forearms/shoulders and club are not guaranteed equal scale to strike. |
| pose-attack-strike-left / pose-attack-follow-left | Ground contact is readable; strike has shallower waist flexion than requested ~45-degree anticipation of impact. Near left grip is partly hidden, club head/shaft proportions and shoulder outlines drift. Recovery is distinct but ground contact and foot placement are not exactly identical between drawings. |
| pose-jump-crouch-left | Body/chest remains oblique; near/far arm depth makes the right-hand club assignment less clear. Empty hand reaches low/forward rather than both arms drawing back. Crouch depicts bent joints but does not prove fixed segment lengths. |
| pose-jump-air-left | Legs are bent but not tightly tucked against belly; torso/feet remain somewhat oblique. Club shape and shoulder/forearm plate shapes drift. |
| pose-fall-left | Attempt 02 improves side camera and foreshortened arm; the far club still projects behind near arm, and feet separate slightly in depth. Its head-based normalized total bbox is taller than standing because of spine/head orientation and hanging toes; joint lengths still require reconciliation. |
| All images/composites | Minor facet/material/glow variation persists. Pale backgrounds retain generated gradients/noise, so padding/crop boundaries can be visible; no creature repaint or background masking was used. Side/top and some poses have more than ~6% whitespace to preserve scale and fit raised limbs. |

The brief's exact unchanged-creature/strict-orthographic promise is therefore **not fully met**. These images supply the requested reference coverage, scale records and known conflicts; they should not be described as exact multiview reconstruction inputs without resolving those conflicts against the master.

## Selection history and files

- Front 01 rejected (crown-like spine spread); 02 fixed spines but had three clear claws; **03 selected** with four claws.
- Back 01 had five spines; 02 fixed spine count; **03 selected** with four claws; 04 rejected after worse silhouette overlap.
- Top 01 too oblique and club too long in projection; **02 selected with caveats**.
- Passing 01 trailed raised foot and confused hand depth; **02 selected with caveats**.
- Windup **01 selected**; 02 camera retry remained oblique.
- Fall 01 oblique; **02 selected** with end-on left arm.
- Other single views use attempt 01. All attempts are retained and mapped in prompts.json/generated-sources.json.
- [sheet.png](sheet.png): labelled front, back, left, top and two-view club composite.
- [poses.png](poses.png): all eleven named key poses in brief order.
- [final-file-list.txt](final-file-list.txt): exhaustive folder inventory including attempts and records.

Rebuild only derived outputs: `powershell -NoProfile -ExecutionPolicy Bypass -File assets/concepts/aliens-2026-10-24/brute/process-images.ps1`. It reads retained attempts and writes only this folder. Use `-MeasureOnly` to recalculate metrics without rebuilding PNGs. No dependency installation is required.

