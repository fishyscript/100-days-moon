# Lancer turnaround and pose reference handoff

All 17 requested individual views, the turnaround sheet and the 13-pose sheet are present. **The artifact set is complete; exact common-geometry / orthographic acceptance is NOT established.** Read the unresolved section before a literal 1-to-1 Blender build.

Sources: [step-2 brief](../../../../tmp/codex-briefs/alien-refs-views.md), [approved spec](../../../../docs/specs/alien-remake.md), [unchanged master](master.png), individual PNGs below, [prompts](prompts.json), [generated sources](generated-sources.json), [measurements](measurements.json), [transforms](transforms.json). Step-1 [parent notes](../notes.md) were initially absent, then read once they appeared. Those parent notes say four left claws, but the image has five visible tips; the user's instruction to keep the master as drawn takes precedence. No parent, Scythe or Brute files were authored here. No Studio, commits or code integration.

## Authoritative anatomy and inventory

The original master SHA-256 is `8F1BD60D219C567E0F54A2A194D30E526F5358EBF13A43F3D17E5DBF1455B951`. It remains unchanged.

- One long-necked, upright Lancer; one swept chitin crown with two dominant backward points and smaller nape projections; two separate crimson visor eyes with a dark bridge; closed pointed jaw. No bone dorsal-spine row, tail, wings or added chest core.
- **Five bone tips on the normal anatomical LEFT hand**, directly visible in [master-hand-detail.png](master-hand-detail.png): four long finger claws and one shorter opposing claw. The small foreground central tip overlaps other long claws in the master and was missed by the step-1 written count. The front/back/top/left turnarounds and open-hand poses were corrected to retain five. Grip poses occlude some tips; do not infer missing digits from occlusion.
- One cannon fused to the anatomical RIGHT forearm, replacing the visible right hand: broad dark barrel, one forward crimson bore with dark rim, longitudinal ivory ribs and narrow crimson recesses. Approximately five prominent rib faces appear in the master, but total circumference/rib topology is not observable. No separate rifle, trigger, grip or visible right hand.
- One upper-back crimson bio-sac with a smaller lower exposed strip, enclosed by dark chitin. The front shows its lateral red edges; the rear interpretation makes it one centrally connected assembly. Hidden rear enclosure geometry is inferred, not proven by the master.
- Three forward ivory toe claws per foot; rear heel/ankle projections. Some toes overlap in side/airborne views. Each leg has a thigh shell, knee plate, upper shin/hock shell and long instep guard, with maroon joints.
- At least 18 major armor regions: crown, back enclosure, two shoulders, two pectorals, left forearm guard, right cannon casing, left hand-back guard, pelvic shell, two thighs, two knees, two shins/hocks and two insteps. Small cheek/rib/abdomen tiles and cannon ribs have view-dependent boundaries; an exact plate count cannot be recovered consistently.
- Target rig contract from the spec: 15 rigid R15 segments, with the hidden right wrist/hand transform resolved under the cannon. This is a modelling requirement, not a verified rig.
- Material source palette: Chitin #2B2326, ChitinLight #4A3A40, Flesh #5E2B3A, Bone #C9BBA6, Crimson #FF2A34, CrimsonDark #5A0C14. Pixel lighting is not an exact swatch assignment.

## Pixel coordinates and scale

Every final single view is 1536 x 1536. Coordinates start at the upper-left, x rightward and y downward. Bboxes are inclusive [xmin, ymin, xmax, ymax]. Detection in [process-refs.ps1](process-refs.ps1): foreground if alpha >100 and either (RGB channel spread >12 and minimum channel <225) or maximum channel <155. This rejects the pale neutral background and most soft neutral shadows; antialiasing can move an edge about 1-2 px.

Front/back/left standing heights are exactly 1280 px, from y=160 through y=1439, with the ground boundary immediately below at y=1440. The nominal 7.2-stud scale is 177.7778 px/stud. Front/back horizontal margins are about 6.4%; vertical margins are 10.4% top and 6.25% bottom. A narrow side view necessarily has larger horizontal margins.

The top view uses the front arm span (1339 px) to retain projected scale: its depth is 435 px, not 1280. Forcing overhead depth to the standing height would distort the anatomy. Its front points toward the image bottom.

Only crops, uniform resampling, padding and labelled composites were performed with scripts. No nonuniform scaling, warping or procedural creature drawing. The generator's original 1254-square images are retained as attempts. Pose heights were calibrated to estimated standing-equivalent heights (paired idle/aim/walk views share overall heights); crouch/air use same-view head-span calibration. **These are layout calibrations, not proof of invariant limb lengths.** Full transform factors and head-span audits are in transforms.json; remaining ratio drift is disclosed below.

| View | Foreground bbox, inclusive | Width x height | W/H | H / front H |
| --- | --- | --- | --- | --- |
| master.png | 107, 42, 941, 1427 | 835 x 1386 | 0.60245 | 1.08281 |
| pose-aim-front.png | 477, 200, 1058, 1439 | 582 x 1240 | 0.46935 | 0.96875 |
| pose-aim-left.png | 251, 200, 1284, 1439 | 1034 x 1240 | 0.83387 | 0.96875 |
| pose-attack-follow-left.png | 337, 240, 1197, 1439 | 861 x 1200 | 0.71750 | 0.93750 |
| pose-attack-strike-left.png | 173, 220, 1361, 1439 | 1189 x 1220 | 0.97459 | 0.95312 |
| pose-attack-windup-left.png | 289, 220, 1246, 1439 | 958 x 1220 | 0.78525 | 0.95312 |
| pose-fall-left.png | 211, 160, 1323, 1359 | 1113 x 1200 | 0.92750 | 0.93750 |
| pose-idle-front.png | 352, 180, 1182, 1439 | 831 x 1260 | 0.65952 | 0.98438 |
| pose-idle-left.png | 551, 180, 984, 1439 | 434 x 1260 | 0.34444 | 0.98438 |
| pose-jump-air-left.png | 249, 267, 1286, 1209 | 1038 x 943 | 1.10074 | 0.73672 |
| pose-jump-crouch-left.png | 299, 626, 1235, 1439 | 937 x 814 | 1.15111 | 0.63594 |
| pose-walk-contact-left.png | 299, 260, 1235, 1439 | 937 x 1180 | 0.79407 | 0.92188 |
| pose-walk-front.png | 450, 260, 1084, 1439 | 635 x 1180 | 0.53814 | 0.92188 |
| pose-walk-passing-left.png | 534, 190, 1000, 1439 | 467 x 1250 | 0.37360 | 0.97656 |
| tpose-back.png | 98, 160, 1437, 1439 | 1340 x 1280 | 1.04688 | 1.00000 |
| tpose-front.png | 98, 160, 1436, 1439 | 1339 x 1280 | 1.04609 | 1.00000 |
| tpose-left.png | 594, 160, 940, 1439 | 347 x 1280 | 0.27109 | 1.00000 |
| tpose-top.png | 98, 551, 1436, 985 | 1339 x 435 | 3.07816 | 0.33984 |

Master is a preserved 1024 x 1536 three-quarter reference, not normalized to turnaround camera/scale.

## Front landmarks

Source: [tpose-front.png](tpose-front.png) and [landmark-guide-front.png](landmark-guide-front.png). Except exact bbox limits, these are manually read image landmarks, approximately +/- 8-15 px. Joint centers are inferred under armor, not measured rig pivots. Anatomical right is image left.

| Landmark | Pixel row y | Pixel column x / extent |
| --- | --- | --- |
| Head top | 160 | crest near x690 |
| Chin / jaw tip | 310 | x780 |
| Neck, head attachment | 302 | x765 |
| Neck, torso attachment | 445 | x765; neck spans roughly x703-824 |
| Shoulder joint line | 472 | right x644, left x887 |
| Elbows | right 475, left 477 | right x435, left x1075 |
| Normal left wrist | 473 | x1223 |
| Right wrist | not separately visible | hidden by fused cannon; do not add a visible hand |
| Cannon rear/forearm transition | 490 | x425 |
| Cannon outer tip / muzzle | y449-551, center about 500 | x98-149; outermost x98 |
| Left fingertips | approximately 484, 530, 582, 593, 579 | approximately x1424, 1436, 1406, 1360, 1315 respectively; five tips |
| Waist hinge / narrow lower torso | 650 | x766; shell spans about x699-827 |
| Hip joints | 745 | right x687, left x843 |
| Knees | 949 | right x659, left x864 |
| Ankles | 1324 | right x613, left x912 |
| Soles | 1439 | right foot roughly x526-697, left x824-998 |

## Left landmarks and depths

Source: [tpose-left.png](tpose-left.png) and [landmark-guide-left.png](landmark-guide-left.png). Facing image LEFT; smaller x is forward. Most far-side anatomy is occluded. Values are manual +/-8-15 px observations unless labelled inferred. Do not use the near hand silhouette as chest depth.

| Landmark | Pixel row y | Pixel column x / visibility |
| --- | --- | --- |
| Head top | 160 | rear crest near x858 |
| Chin / beak lowest edge | 331 | x625 |
| Neck head attachment | 315 | x733 |
| Neck torso attachment | 451 | x738 |
| Shoulder center line | about 469 | x791, inferred under foreshortened arm |
| Elbow axis | about 500 | x789, occluded and inferred; not separately measurable |
| Wrist / palm endcap | about 520 | x792 |
| Five claw ends | approximately y551, 558, 570, 572, 586 | x744, 772, 814, 850, 714 respectively; endcap foreshortening |
| Far cannon tip | hidden behind near arm/torso | do not use a forward-projecting barrel in the side T-pose |
| Waist | 657 | x752 |
| Hip | 744 | x770 |
| Knee | 971 | x759 |
| Ankle | 1333 | x791 |
| Sole | 1439 | foot silhouette x594-889 |

| Body region | Rows sampled / region | Front extent xmin | Back extent xmax | Interpretation |
| --- | --- | --- | --- | --- |
| Head including crest | y160-332 | 606 | 932 | full crown/beak envelope |
| Chest and upper back | y340-615 | 654 | 940 | includes sac enclosure; arm/hand overlaps x700-865 |
| Chest shell excluding sac/arm | about y480-600 | 654 | about 826 | rear torso surface partly occluded (verify) |
| Belly / waist | y610-717 | 686 | 811 | exposed flesh and abdominal shell |
| Thigh | y710-951 | 694 | 846 | near thigh/hip plate |
| Shin / hock / ankle spurs | y983-1335 | 741 | 899 | includes rear chitin spur |
| Feet | y1320-1439 | 594 | 889 | includes heel bone; full toe roots overlap |

## Cross-view checks and unresolved inconsistencies

1. Front/back height ratio 1.00000; width ratio 1340/1339 = 1.00075 (0.075% difference). Left/front height ratio 1.00000. Top/front arm-span ratio 1.00000. These extent checks pass.
2. **Front versus horizontally mirrored back foreground IoU = 0.831747**; filled-area difference = 1.41985%. The actual outlines do not meet a few-percent shape-match requirement despite nearly identical extents. Rear forearms, calf/ankle widths, toe/heel outlines, crest facets and shoulder/hand positioning remain different after four back attempts. Do not mistake matching bboxes or area for matching silhouettes.
3. Side/front joint rows differ: side elbow/hand endcap hangs lower; side knees are roughly 22 px lower, ankles roughly 9 px lower. The side leg retains a slight knee/hock bend; fully straight legs were requested but not achieved exactly. The far cannon/arm is naturally occluded.
4. Crest profile, chin thickness, armor edge counts, cannon-rib lengths/overlap and rear heel-bone shapes vary. The back sac is one intended assembly, but its red aperture and dark rim shape change across front/back/side/top. Hidden rear and overhead surfaces were inferred by generation.
5. The top camera was corrected from an oblique failed attempt and now occludes torso/legs plausibly. The visible toes, sac depth and crown taper still cannot be certified as the same 3D projection as the elevations. Front and several side images expose part of the cannon bore where a perfectly side-on barrel would show almost only its rim; some side poses also expose chest/feet in a slight three-quarter angle.
6. Pose proportions and same-camera pairing remain approximate. Uniform resampling cannot reconcile all generated segment lengths. Same-view head-span ratios relative to the rest anchor range from 0.87240 to 1.14995. Ratios below list the observed residual; 1.0 would match the anchor span exactly.
7. Idle/front versus idle/left and aim/front versus aim/left share overall calibrated heights but not exact foot yaw, stance depth or cannon foreshortening. Walk front implies a stronger front-foot size difference than strict parallel projection permits. Passing has a bent far leg under the body after correction; foot/toe occlusion differs from contact.
8. Fire/recoil hand support occludes some fingers; all five intended digits must be retained in the build. Fire extends the cannon more than windup. Recoil is approximately 20 degrees upward, but exact shoulder and elbow rotation magnitudes are not measured rig values. The fall pose's near/far arm ownership is harder to read because the torso is slightly turned.
9. No ground shadow blobs were retained in finals, but the generator produced faint neutral background gradients; cropping/padding leaves subtle rectangular tonal boundaries. The single-view creature images have no text; only requested sheets and coordinate guides have labels.
10. The first step's written four-claw statement is a source inconsistency. The actual master crop and corrected final open-hand views are the count authority: **five**. Original erroneous prompts/reviews remain in the provenance record rather than being silently rewritten.

| Pose | Head-span ratio to corresponding rest view |
| --- | --- |
| pose-idle-front.png | 0.87240 |
| pose-idle-left.png | 0.99361 |
| pose-walk-contact-left.png | 1.01913 |
| pose-walk-passing-left.png | 0.89581 |
| pose-walk-front.png | 0.89110 |
| pose-attack-windup-left.png | 1.00470 |
| pose-attack-strike-left.png | 1.14995 |
| pose-attack-follow-left.png | 0.92059 |
| pose-jump-crouch-left.png | 1.00000 |
| pose-jump-air-left.png | 1.00000 |
| pose-fall-left.png | 0.87579 |
| pose-aim-front.png | 0.91288 |
| pose-aim-left.png | 1.04004 |

## Deliverables and replay

- [sheet.png](sheet.png): labelled 2x2 turnaround, 1536 x 1632.
- [poses.png](poses.png): labelled 13-pose composite, 2048 x 2240; all tiles use one uniform 1/3 display reduction of the final 1536 images.
- [selection.json](selection.json): selected raw attempt for every final.
- [prompts.json](prompts.json): original master record plus all generation prompts, references, selection/rejection status and historical front-anchor generation.
- [generated-sources.json](generated-sources.json): generated source paths for raw images and their derived finals. Final PNG bytes differ from generator bytes only through the recorded uniform crop/scale/padding.
- [measurements.json](measurements.json), [transforms.json](transforms.json), [verification.json](verification.json), [files.txt](files.txt): measured bboxes, processing factors, final verification and full file list.
- [master-hand-detail.png](master-hand-detail.png) is a direct master crop. [front-hand-detail.png](front-hand-detail.png) documents the rejected four-claw front before correction.
- Every generated try, selected or rejected, remains as `*-attempt-NN.png`. No rejected generation was deleted.
- Final file verification: 17 selected individual views, 2 labelled sheets, 31 complete prompt/source records (30 new generations plus the original master), 31 raw/source SHA-256 matches, and 54 PNGs decoded. The original master hash matches. This is artifact completeness only; the exact-reference gate remains false.
- Rerun `powershell -NoProfile -ExecutionPolicy Bypass -File build-delivery.ps1 -Mode build`, then `process-refs.ps1 -Mode measure` and `process-refs.ps1 -Mode sheets`, from this folder or with their full paths. These utilities only crop, uniformly scale, pad, measure and compose existing generated images.

