# MK4 Projector reference views — 2026-10-19

## Status and scope

**Review concepts, not an exact-build release.** All requested files exist. The measured footprint agreement and core comparison pass the checks described below, but the six generated views still do not define one provably identical 3D object. Do not instruct a modeller to reproduce every image literally without reconciling the discrepancies listed here.

Built-in image generation was used for every machine image. The master is a new generated edit, not a copy of the lineup image. Every orthographic attempt included `view-three-quarter.png` as a reference. Scripts only composite existing rasters, measure pixels, and add sheet labels. They do not draw or reshape machines. All task-authored files are confined to this `mk4/` directory; no commit, Studio operation, game code edit, or sibling-folder edit.

Sources: user brief for this job; `../lineup-v2/mk4.png`, `../lineup-v2/mk3.png`, `../lineup-v2/lineup.png`, `../lineup-v2/notes.md`; the six delivered PNGs. These are generated concepts, not screenshots of implemented Roblox assets.

## Files

- `view-three-quarter.png`: selected master-v3, front-right and slightly above.
- `view-front.png`: selected front-v2; intake faces camera.
- `view-back.png`: selected back-v4; plain bolted rear access panel.
- `view-left.png`: selected left-v2; front points image right.
- `view-right.png`: selected right-v3; front points image left.
- `view-top.png`: selected top-v8; front at bottom.
- `sheet.png`: labelled 3-column by 2-row composite of these exact six files.
- `core-check.png`: MK3 and new master on a common ground line at 60 pixels/stud.
- `compose.ps1`, `measure.ps1`: reproducible composition and core measurement.
- `core-scale.json`, `core-measurements.json`, `footprint-measurements.json`: numeric evidence.
- `prompts.json`: machine-readable exact prompt archive; all prompt text is also below.

## Core comparison

The first two enlarged-core drafts were still too small. Master-v3 is selected. Its two rings enlarge with the sphere and rise above the original fork tips.

The comparison uses **MK3 14.7 studs = 882 px**, **MK4 16.2 studs = 972 px**. Each complete silhouette is uniformly scaled; no independent core scaling, stretching, or redrawing. Subject crops retain their original neutral backgrounds. The assigned heights are silhouette-based presentation scales, not measured model-space geometry.

A hand-traced visible-core mask and cyan pixel classifier measured:

| Metric | MK3 | MK4 |
|---|---:|---:|
| Visible cyan core pixels in source mask | 125,411 | 147,643 |
| Source silhouette height used | 1,144 px | 1,192 px |
| Mean encoded-RGB luma, 0–255 | 202.33 | 220.83 |
| Peak encoded-RGB luma, 0–255 | 251.53 | 252.45 |

MK4/MK3 core-area ratio after normalizing by each object's height squared: **1.084**. At the true relative height scale in `core-check.png`: **1.317**. Mean pixel brightness ratio: **1.091**.

This interprets “as large on screen” as **visible projected core area**, not longest dimension. MK3's elongated crystal remains taller than MK4's sphere diameter; MK4 is wider and has more visible cyan area. Mask boundaries are approximate and occlusion affects counts. This is not a physical emission/luminance measurement. Sources: `measure.ps1`, `core-measurements.json`, `core-scale.json`.

## Numbered master part inventory

Counts below describe visible evidence and intended continuations separately. A single three-quarter image cannot establish hidden fasteners.

1. **Core: 1** faceted cyan sphere, raised above the mast. Facet topology is not reliably locked across generated views.
2. **Gimbal rings: 2**, dark steel with **2** cyan inner-rim strips, one per ring. **2** round silver side axle-cap assemblies. These round caps are not additional hex bolts. Ring-plane angles, depth ordering and clearance are not validated in 3D.
3. **Central mast: 1** tapered steel mast on **1** dark polygonal pedestal. **1** short upper socket, **1** sand collar, **1** front cyan vertical slit.
4. **Mast armor: 1** lower front sand plate with **2** dark hex bolts. **2** silver shoulder bolts are visible near the mast top; hidden shoulder-fastener total is unspecified.
5. **Emitter arms: 2** bent/tapered steel prongs, each with **1** long cyan strip on its inward/front-visible face; **2** cyan emitter strips total. No additional arms.
6. **Emitter reinforcement plates: 4**, two per arm; **2** dark hex bolts per plate = **8**. Thus the visible sand-plated structural frame has **10** dark hex bolts: 8 arm bolts + 2 mast-front-plate bolts, plus the 2 separate silver mast-shoulder bolts. Other hidden bolts are not invented.
7. **Auxiliary pylons: 0**. The two emitter arms are the only flanking upright structures.
8. **Hoses: 2** black curved hoses; **4** silver end ferrules total; **2** dark deck sockets. They connect the front shoulders to the lower mast. No rear hose pair.
9. **Service body: 1** low sage clipped-corner housing with segmented/sloping armor faces; **1** continuous faded-orange lower stripe. Exact hidden panel subdivision is not established by the master.
10. **Fuel intake: 1** rectangular dark opening, **1** sand hood, **1** steel sill; **2** yellow upright guards with **1** exposed dark bolt each.
11. **Indicator: 1** charcoal panel to the right of intake when facing front; **3** cyan horizontal bars and **4** corner fasteners.
12. **Vent panels: 2**. Left has **3** dark slots; right has **4**. Each has **4** corner screws, so **7** slots and **8** vent screws total. Master and generated views disagree about exact panel-face placement; see discrepancies.
13. **Plinth: 1** continuous charcoal perimeter base. **4** corner feet intended, **1** yellow anchor bolt per foot. Master directly shows 3 feet; fourth is occluded and is shown in the top view. Exact plinth bevel segmentation remains image-dependent.
14. **Other panel fasteners:** a small number of isolated sage-body seam bolts are visible, including on the blank panel beside the right vent. Hidden total is indeterminate. They must not be treated as a fully specified repeat pattern.

Source: visual inspection of `view-three-quarter.png`, with occlusion clarified by `view-top.png`. Counts are not an assertion that every generated projection obeys the same mesh topology.

## Footprint measurements

Manual silhouette extents exclude background/shadow. Inclusive coordinates and approximate 2–4 px edge uncertainty are recorded in `footprint-measurements.json`. “Footprint” here includes the outer plinth/feet bounds, not just body armor.

| View | Measured extent | Ratio |
|---|---|---:|
| Front | Width 1,070 px / height 1,162 px | W/H = **0.9208** |
| Right | Depth 547 px / height 1,171 px | D/H = **0.4671** |
| Left | Depth 549 px / height 1,172 px | D/H = **0.4684** |
| Back | Width 1,072 px / height 1,144 px | W/H = **0.9371** |
| Top | Width 1,550 px / depth 779 px | W/D = **1.9897** |

Front/right imply **W/D = 1.9713**; front/left imply **1.9658**. Top differs by **0.94%** and **1.22%**, respectively, below the requested approximately 10% limit. Left/right normalized depths differ about **0.28%**. Back W/H is about **1.76%** above front W/H.

This checks overall bounds only. It does not prove correct depth placement of internal parts or dead-level cameras.

## Per-view consistency table

“Partial” is intentional: no view is being certified as an exact orthographic projection of a shared mesh.

| View | Major visible parts | Count/placement check | Match to master |
|---|---|---|---|
| Three-quarter | Sphere, 2 rings, 2 caps, 2 arms, 4 sand arm plates/8 bolts, mast/front plate/slit, 2 hoses, intake/2 guards, 3 indicator bars, 3-slot left/4-slot right vents, 3 feet | Establishes selected design; fourth foot hidden | Master, but lower assembly proportions drift from approved lineup MK4 |
| Front | Both arms and all 4 arm plates, both hoses, full intake and indicator, both vents, 2 near feet, sphere/2 rings/2 caps | 3 indicator bars; left 3/right 4 slots; front sand-plate bolts retained | Partial: vent panels presented more frontally, residual top-plane visibility, ring and lower-body proportions differ |
| Back | Sphere/2 rings/2 caps, bare arm backs, plain mast back, broad four-bolt sage panel, side vents, 2 near feet | No invented rear intake/indicator/hoses; image-left 4/image-right 3 slots | Partial: ring tilts reverse but do not exactly reproduce master planes; rear panel is inferred |
| Left | Sphere, edge/arc projections of 2 rings, 1 axle cap, near arm profile (far arm occluded), 1 hose, intake edge, 3-slot vent, 2 near feet | Mirrors right broadly; correct 3-slot side; added rear sand plate removed | Partial: ring/emitter/mast overlaps do not determine unique geometry; mast shoulder detail simplified |
| Right | Sphere, edge/arc projections of 2 rings, 1 axle cap, near arm profile, 1 hose, intake edge, 4-slot vent, 2 near feet | Correct 4-slot side; added rear sand plate removed | Partial: same unresolved overlaps and shoulder simplification as left |
| Top | Circular sphere, 2 crossed ring bands, 2 axle assemblies, projected arms/plates, partial hoses, intake hood/guards, left 3/right 4 vents, 4 feet | 4 yellow anchors; front indicator hidden; mast occluded | Partial: footprint passes, but core/body scale and ring/arm projection differ; front intake dark recess remains slightly visible |

Sources: the six PNGs, `sheet.png`, `footprint-measurements.json`.

## Remaining differences and modelling limitations

These are the remaining discrepancies I could identify after regeneration; microscopic or hidden differences cannot be exhaustively certified from generated rasters.

1. **Master versus approved lineup:** the enlarged assembly dominates height and rises above emitter tips as intended, but the generator also compressed the mast/fork/lower-body vertical proportions relative to their widths. The lower hardware is recognizable and retains major counts, but “everything else exactly unchanged” was not fully achieved.
2. **Camera:** front and back still expose thin horizontal top surfaces of hood/collar/feet/deck despite zero-pitch correction requests. Side views are much closer to true elevations but retain small top/bevel exposure. Top retains a small dark intake recess beneath its hood. Treat these as orthographic-style concepts, not camera-calibrated tracing images.
3. **Gimbals:** there are consistently two rings, but apparent ring tilt, thickness, clearance to the sphere, and crossing/occlusion order do not reconcile exactly across master/front/back/side/top. Top's crossed bands and sides' near-vertical band cannot be claimed to be proven projections of the master. Axle center height/spacing changes slightly. Top can read as though axle assemblies attach to emitter tips, whereas the master gives them clearance.
4. **Sphere:** faceting and highlight distribution vary. Top sphere diameter relative to overall base width is approximately 0.35 versus roughly 0.40 in front; enlarging/correcting the footprint did not preserve exact core-to-footprint scale. Side cores also appear slightly larger relative to total height. Area/brightness acceptance applies to the selected master, not every projection.
5. **Lower proportions:** mast length, collar thickness/socket clearance, arm elbow angle, emitter tip height relative to core, hose curve/ferrule size, and armor plate aspect ratios shift slightly. Their normalized vertical landmarks are not identical. The core frame shoulder bolts are hidden or simplified in side/top views.
6. **Panels and vents:** slot counts are now left 3/right 4 in each relevant view, but the master makes the right vent look farther around the side; front/back show both vents on frontal chamfers, and top shows them on front-corner slopes. Their exact face ownership and location are unresolved. Vent slot length/spacing and screw placement differ. Small isolated body fasteners and panel seam spacing are not stable.
7. **Front controls:** intake hood/sill/guard proportions and indicator spacing are not exact copies between master and front. Top guard bolt faces remain more visible than a strict overhead projection would justify; indicator is correctly occluded.
8. **Rear definition:** the plain four-bolt rear access panel and rear deck seams are conservative inferred geometry, not visible master evidence. Back hoses were removed because they are front-mounted, but exact rear occlusion is not proven.
9. **Feet/plinth:** four total feet are consistent with the top view and other-view occlusions, but their bevel outlines, bolt head sizes and plinth seam positions shift. Side front base lip/foot overlaps differ slightly under mirroring.
10. **Materials:** the sage, sand, charcoal, yellow, orange and cyan identities remain, but numeric paint shades, metal highlights and glow softness vary between renders. No claim of identical material values.

**Result:** useful visual concepts with matching major counts and a checked overall footprint; **not ready for the requirement “exactly as the images show, not even slightly different.”** A single agreed 3D reconstruction, followed by actual orthographic renders from that same mesh, is needed to remove the residual contradictions. No such model was created in this image-only job.

## Regeneration record

22 image-generation calls total. Only selected final views are copied here; rejected drafts remain at the image tool's default output locations.

| Image | Attempts | Selected | Reason for regeneration |
|---|---:|---|---|
| Master | 3 | v3 | First two spheres remained too small relative to MK3; enlarged sphere and both rings twice more |
| Front | 2 | v2 | Requested removal of elevated-camera/top-plane visibility; improvement incomplete |
| Back | 4 | v4 | Removed duplicated front plates/hoses, corrected ring tilt asymmetry, fixed left vent to four slots |
| Right | 3 | v3 | Corrected near-side camera toward 90 degrees, then removed invented rear mast sand plate |
| Left | 2 | v2 | Removed the corresponding invented rear mast sand plate; retained three-slot vent |
| Top | 8 | v8 | Repeatedly corrected oblique camera, ring projection, base width/depth, then vent count regressions; v3 was rejected for new detail drift |

## Exact generation prompts

Tool: built-in `image_gen__imagegen`; `transparent_background: false` for every call. Paths are relative to `assets/concepts/shield-generator-2026-10-19/` where listed. Master-v1 used approved MK4 + MK3. Master-v2 used preceding master draft + MK3. Master-v3 used preceding master draft + approved MK4 + MK3. Each subsequent view used the final selected master, plus the stated intermediate/reference views. Intermediate paths were overwritten only after their new image had been returned and inspected. The prompt archive is design instructions, not proof that the tool followed every instruction.


### master-v1

```text
Use case: precise-object-edit. Image 1 is the approved MK4 Projector, the EDIT TARGET. Image 2 is MK3, ONLY a comparison for CORE SIZE AND BRIGHTNESS, never copy its body. Produce the NEW MK4 MASTER, a single front-right three-quarter view slightly above, on the same neutral gray background, complete uncropped object with generous margin. Clean low-poly game-ready Roblox Studio asset rendering with Metal, SmoothPlastic, Neon and Glass, flat colors and soft studio lighting.
ONE DESIGN CHANGE: massively enlarge MK4's raised faceted cyan SPHERE and its exactly TWO tilted steel gimbal rings. Its original sphere is far too small. Make the sphere's bright visible projected area at least as large relative to the whole machine as MK3's very large crystal; aim sphere diameter roughly 45% of the complete machine height, about 3.5-4 times the old sphere diameter. Saturated luminous cyan with almost white-cyan bright facets, at least as bright as MK3. The two rings scale up with the sphere, remain two clearly separate solid coherent hoops on differently tilted planes, one leans left and one right, thin dark steel with cyan inner strips and exactly two circular axle caps, one at each side. Keep the sphere elevated above the steel mast, floating with air clearance. Expand upward into the empty space if needed to avoid the fork/mast; do not intersect solid rings with emitter arms. Keep each ring's relative original plane and form.
EVERYTHING ELSE IS LOCKED to image 1: same two long bent upward dark emitter prongs, same narrow cyan strip on each inner face, same four sand plates on the two prongs with two dark hex bolts per plate; same central tapered steel mast with cyan front slit, sand top collar and one sand lower front plate with two bolts; same two black curved hoses with metal ferrules; same broad sage service body and sand details, same faded-orange lower stripe, same rectangular front fuel intake with sand hood and two yellow vertical guards, same single indicator panel immediately to the right of the intake with exactly three cyan bars and four fasteners; same left body vent with THREE slots and right body vent with FOUR slots; same dark plinth and four corner feet, one yellow anchor bolt per foot. Do not redesign body, reduce mast, add auxiliary pylons or additional arms. Back not exposed.
Keep original front-right viewpoint and proportional body shape. This is a real buildable Roblox-style game prop, not illustration or photoreal product. No text, logos, particles, fog, lens flare, grime, new accessories, wires, greebles, or melted geometry. Single square render.
```

### master-v2

```text
Use case: precise-object-edit. Image 1 is the MK4 draft to correct. Image 2 is MK3 only for size/brightness comparison. Generate revised MK4 master in SAME front-right slightly elevated camera, clean low-poly Roblox Studio look, neutral gray backdrop.
The sphere in image 1 is STILL MUCH TOO SMALL: it is only about 270 pixels diameter compared with the 650-pixel-tall by 300-pixel-wide MK3 crystal. REQUIRED: make the sphere and its TWO gimbal rings 2.2 TIMES THEIR CURRENT SIZE in model space, preserving all the lower structure dimensions relative to one another. Enlarge the core assembly upward and sideways from its bottom mast connection. Zoom the camera OUT enough to fit this much larger assembly with margin; do not shrink the requested sphere back down. The sphere must be the overwhelming bold visual focus, almost as WIDE AS THE SAGE SERVICE BASE, approximately 42-45% of the complete machine's top-to-bottom height. Its two huge tilted rings will extend ABOVE and OUTSIDE the emitter tips, with visible air clearance. It is acceptable and necessary that the large core crown rises higher than the two original emitter prongs. Keep the same mast top socket connected below the ring assembly, raised sphere clear above the original mast. Do not add a tall new mast extension.
Make the sphere very bright luminous cyan with near-white cyan facets, at least as bright as image 2. Keep its polygon facets simple, about the same face count as image 1.
Preserve EVERYTHING else from image 1 exactly in model space: entire low sage body, width/depth, orange stripe, charcoal plinth, four yellow-bolted feet, intake and two yellow guards, indicator to intake's right with three bars, left THREE-slot and right FOUR-slot vent panels, two bent tapered emitter arms with cyan strips, their four sand plates with two bolts each, central steel mast with one cyan slit and sand collar and lower sand plate with two bolts, two black hoses. NO additional pylons. Exactly TWO tilted dark steel rings with cyan inset rims and TWO circular outer axle caps around the core, never a third ring. Keep physical clearances, not intersections. Hidden faces remain hidden. No text/logos, grime, haze, glow clouds or particles. Crisp buildable plates cylinders bevelled boxes and pipes, soft lighting. Single complete square render.
```

### master-v3

```text
Precise object edit, final size correction. First image is the current MK4 master draft. Second is the approved original MK4 lower-machine geometry. Third is MK3 brightness and apparent core area comparison.
KEEP all MK4 lower structure (service base, plinth, feet, mast, paired bent emitters, two hoses, colors and all exact details) unchanged in 3D proportions. Keep this front-right three-quarter camera. Change ONLY the raised sphere with its exactly TWO gimbal rings and TWO circular side axle caps: enlarge entire core/ring assembly a further 1.6 times around its BOTTOM mast connection, expanding it upward and sideways. Do not alter mast. The entire core assembly is elevated ABOVE the mast, not inside the body. Rings scale with core, never add a third ring. Sphere brighter near-white cyan with crisp cyan polygon facets. It must have at least the visible projected cyan area relative to the whole machine that the huge MK3 crystal has; current 400-pixel sphere is still smaller than MK3's core by area. Make sphere diameter about 45% of total object height in final image. It will visually be a huge elevated sphere, not a little ball. The core/rings tower higher than original emitter tips and clear them physically. Do not grow the lower body or prongs. Zoom out uniformly and leave 7% margin around the whole machine, at least top and bottom. Keep fully visible base.
Exactly same four sand arm plates with two hex bolts each, two black hoses, front lower mast sand plate with two bolts, front mast cyan slit, circular sand collar, front intake with two yellow guard rails, exactly three cyan bars on single indicator to intake right, three-slot vent left and four-slot vent right, four charcoal corner feet with one yellow anchor bolt each. No auxiliary pylons. No additional ornament or hidden-face additions. Pure clean low-poly Roblox Studio game asset look, flat sage/sand/charcoal/orange/yellow/cyan colors, Metal/SmoothPlastic/Neon/Glass, soft light, neutral flat gray background. No text, logos, particles, fog, lens flare, haze or photoreal grime.
```

### front-v1

```text
Use case: precise-object-edit. The first image is the SINGLE AUTHORITATIVE MK4 master. Generate a rotated camera view of this EXACT SAME machine, not a variant. Keep identical parts, counts, 3D proportions, colors, ring pose, panels and details. Single standalone square clean low-poly Roblox Studio render, flat colors, Metal/SmoothPlastic/Neon/Glass, soft studio illumination, solid neutral light gray background, NO perspective, no lens distortion, no cast floor shadow for easy tracing, complete object and 7% margin. No labels or text, people, logos, grime, haze, particles or invented detail.
Part inventory LOCKED: one large bright faceted cyan sphere about 39% of total height, raised on a narrow central tapered dark mast; exactly TWO large tilted gimbal rings with cyan inner rims (one steeply slanted left, other slanted right), exactly TWO round silver side axle caps. One round sand mast-top collar and short dark socket. Two tall bent dark fork emitter arms with one long cyan INNER-FACE strip each. Exactly FOUR sand arm reinforcement plates total, two per arm, TWO dark hex bolts each (8 total). One sand mast lower FRONT plate with TWO bolts and one vertical cyan slit on mast FRONT. TWO black curved hoses connecting base front shoulders to lower mast, each two silver end ferrules and dark hexagonal base sockets. No extra pylons.
Same low broad sage trapezoidal service body with clipped corners, faded orange stripe around lower body, single charcoal stepped plinth with FOUR corner feet each one yellow anchor bolt. Front rectangular dark fuel intake, one sand hood, metal sill, TWO yellow upright guard blocks each one bolt. One charcoal indicator just RIGHT of intake when looking at FRONT, EXACTLY THREE cyan horizontal bars and FOUR corner screws. Left side vent panel has THREE dark horizontal slots and four corner screws; RIGHT vent panel has FOUR slots and four corner screws. Do not mirror-copy the asymmetric front intake/indicator or unequal vent counts. All other panels plain bolted sage/dark steel. No rear ports/controls.
Spatial orientation: FRONT is fuel intake and indicator side. RIGHT means machine's right side as seen in the master (viewer right when facing its front). Arms are across width, mast centered, hoses on front half. Total target height16.2 studs; overall foot-to-foot width12.0, depth9.0 (4:3 footprint), use the SAME bounds in all orthographic views. Broad base about .74 of total height, depth about .556 of total height. Large sphere and rings dominate upper half, emitter tips below core center as in master. Do not shrink core, lengthen mast or extend prongs.
CAMERA FOR THIS IMAGE: FRONT ORTHOGRAPHIC elevation. Camera looks directly at intake dead level, exactly 0 yaw and 0 pitch, parallel projection. Width horizontal, height vertical. Left and right feet at same baseline, vertical lines straight, horizontal edges dead horizontal. Do NOT see top of hood, base deck, feet or mast collar: elevation not three-quarter. Both fork arms visible symmetrically; both hoses visible. Indicator remains on image RIGHT of intake. Outer sloped side panels may foreshorten but do not move vents to front. Two gimbal rings retain their master 3D tilted pose, may overlap sphere according to proper occlusion. Do not rotate gimbals independently to suit view. Exactly same lower shape and huge core-to-base proportions.
```

### front-v2

```text
Use case: precise-object-edit. The first image is the SINGLE AUTHORITATIVE MK4 master. Generate a rotated camera view of this EXACT SAME machine, not a variant. Keep identical parts, counts, 3D proportions, colors, ring pose, panels and details. Single standalone square clean low-poly Roblox Studio render, flat colors, Metal/SmoothPlastic/Neon/Glass, soft studio illumination, solid neutral light gray background, NO perspective, no lens distortion, no cast floor shadow for easy tracing, complete object and 7% margin. No labels or text, people, logos, grime, haze, particles or invented detail.
Part inventory LOCKED: one large bright faceted cyan sphere about 39% of total height, raised on a narrow central tapered dark mast; exactly TWO large tilted gimbal rings with cyan inner rims (one steeply slanted left, other slanted right), exactly TWO round silver side axle caps. One round sand mast-top collar and short dark socket. Two tall bent dark fork emitter arms with one long cyan INNER-FACE strip each. Exactly FOUR sand arm reinforcement plates total, two per arm, TWO dark hex bolts each (8 total). One sand mast lower FRONT plate with TWO bolts and one vertical cyan slit on mast FRONT. TWO black curved hoses connecting base front shoulders to lower mast, each two silver end ferrules and dark hexagonal base sockets. No extra pylons.
Same low broad sage trapezoidal service body with clipped corners, faded orange stripe around lower body, single charcoal stepped plinth with FOUR corner feet each one yellow anchor bolt. Front rectangular dark fuel intake, one sand hood, metal sill, TWO yellow upright guard blocks each one bolt. One charcoal indicator just RIGHT of intake when looking at FRONT, EXACTLY THREE cyan horizontal bars and FOUR corner screws. Left side vent panel has THREE dark horizontal slots and four corner screws; RIGHT vent panel has FOUR slots and four corner screws. Do not mirror-copy the asymmetric front intake/indicator or unequal vent counts. All other panels plain bolted sage/dark steel. No rear ports/controls.
Spatial orientation: FRONT is fuel intake and indicator side. RIGHT means machine's right side as seen in the master (viewer right when facing its front). Arms are across width, mast centered, hoses on front half. Total nominal height16.2 studs; preserve master proportions. Orthographic overall front foot-to-foot width/height approximately .92 and side depth/height approximately .69, width/depth4:3, use the SAME bounds in all orthographic views. Large sphere and rings dominate upper half, emitter tips below core center as in master. Do not shrink core, lengthen mast or extend prongs.
Image2 is an almost-front draft with wrong camera pitch. Correct its camera ONLY, use first image as design master. TRUE ZERO-PITCH FRONT ORTHOGRAPHIC SHADED 3D ELEVATION, not perspective rendering. Parallel rays horizontal at 90degrees to the front panel. Show the exact front, machine symmetric about vertical except original three vs four vent slots and right indicator. NO top-facing horizontal surfaces visible: sand intake HOOD TOP, flat base DECK, foot TOPS and mast COLLAR TOP should be fully OCCLUDED by front edges. Yellow anchor bolts on foot tops only visible by their vertical SIDE profile. Bottom plinth front horizontal edge perfectly horizontal full width. Ring tilt and ALL detail counts stay unchanged. Same huge sphere as master, no decorative additions. Match image2 width/height silhouette .92 but fix camera pitch.
```

### right-v1

```text
Use case: precise-object-edit. The first image is the SINGLE AUTHORITATIVE MK4 master. Generate a rotated camera view of this EXACT SAME machine, not a variant. Keep identical parts, counts, 3D proportions, colors, ring pose, panels and details. Single standalone square clean low-poly Roblox Studio render, flat colors, Metal/SmoothPlastic/Neon/Glass, soft studio illumination, solid neutral light gray background, NO perspective, no lens distortion, no cast floor shadow for easy tracing, complete object and 7% margin. No labels or text, people, logos, grime, haze, particles or invented detail.
Part inventory LOCKED: one large bright faceted cyan sphere about 39% of total height, raised on a narrow central tapered dark mast; exactly TWO large tilted gimbal rings with cyan inner rims (one steeply slanted left, other slanted right), exactly TWO round silver side axle caps. One round sand mast-top collar and short dark socket. Two tall bent dark fork emitter arms with one long cyan INNER-FACE strip each. Exactly FOUR sand arm reinforcement plates total, two per arm, TWO dark hex bolts each (8 total). One sand mast lower FRONT plate with TWO bolts and one vertical cyan slit on mast FRONT. TWO black curved hoses connecting base front shoulders to lower mast, each two silver end ferrules and dark hexagonal base sockets. No extra pylons.
Same low broad sage trapezoidal service body with clipped corners, faded orange stripe around lower body, single charcoal stepped plinth with FOUR corner feet each one yellow anchor bolt. Front rectangular dark fuel intake, one sand hood, metal sill, TWO yellow upright guard blocks each one bolt. One charcoal indicator just RIGHT of intake when looking at FRONT, EXACTLY THREE cyan horizontal bars and FOUR corner screws. Left side vent panel has THREE dark horizontal slots and four corner screws; RIGHT vent panel has FOUR slots and four corner screws. Do not mirror-copy the asymmetric front intake/indicator or unequal vent counts. All other panels plain bolted sage/dark steel. No rear ports/controls.
Spatial orientation: FRONT is fuel intake and indicator side. RIGHT means machine's right side as seen in the master (viewer right when facing its front). Arms are across width, mast centered, hoses on front half. Total nominal height16.2 studs; preserve master proportions. Orthographic overall front foot-to-foot width/height approximately .92 and side depth/height approximately .69, width/depth4:3, use the SAME bounds in all orthographic views. Large sphere and rings dominate upper half, emitter tips below core center as in master. Do not shrink core, lengthen mast or extend prongs.
CAMERA: EXACT RIGHT SIDE ORTHOGRAPHIC elevation, yaw+90deg from front and pitch0deg. FRONT OF MACHINE POINTS TO IMAGE LEFT; BACK is image right. Camera dead level, all verticals parallel, no frontal or back face visible, no deck or foot-top visibility. Silhouette foot-to-foot DEPTH divided by total HEIGHT must be .69. The intake is on the LEFT PROFILE EDGE and seen only edge-on, indicator is front-mounted and hidden edge-on (do not put bars on side panel). RIGHT SIDE is the FOUR-SLOT sage vent, on upper sloping side wall. Only one near emitter arm is fully seen; far arm lines up directly behind it and is OCCLUDED because both arms share the same depth coordinate. Front-facing sand bolted arm plates are edge-on, inner cyan strips largely occluded. Arm's sideways bend across machine width disappears in side projection, it should be a narrow tall dark upright profile, NOT a sideways U. One near black hose is visible on left/front half, other hidden. One near circular core axle cap visible, far axle cap occluded. TWO tilted ring hoops seen from their side, obey rotated planes with sphere at same height/diameter. This is a 90-degree turn of the master, never another front view. Plain rear panels, no invented details.
```

### back-v1

```text
Use case: precise-object-edit. The first image is the SINGLE AUTHORITATIVE MK4 master. Generate a rotated camera view of this EXACT SAME machine, not a variant. Keep identical parts, counts, 3D proportions, colors, ring pose, panels and details. Single standalone square clean low-poly Roblox Studio render, flat colors, Metal/SmoothPlastic/Neon/Glass, soft studio illumination, solid neutral light gray background, NO perspective, no lens distortion, no cast floor shadow for easy tracing, complete object and 7% margin. No labels or text, people, logos, grime, haze, particles or invented detail.
Part inventory LOCKED: one large bright faceted cyan sphere about 39% of total height, raised on a narrow central tapered dark mast; exactly TWO large tilted gimbal rings with cyan inner rims (one steeply slanted left, other slanted right), exactly TWO round silver side axle caps. One round sand mast-top collar and short dark socket. Two tall bent dark fork emitter arms with one long cyan INNER-FACE strip each. Exactly FOUR sand arm reinforcement plates total, two per arm, TWO dark hex bolts each (8 total). One sand mast lower FRONT plate with TWO bolts and one vertical cyan slit on mast FRONT. TWO black curved hoses connecting base front shoulders to lower mast, each two silver end ferrules and dark hexagonal base sockets. No extra pylons.
Same low broad sage trapezoidal service body with clipped corners, faded orange stripe around lower body, single charcoal stepped plinth with FOUR corner feet each one yellow anchor bolt. Front rectangular dark fuel intake, one sand hood, metal sill, TWO yellow upright guard blocks each one bolt. One charcoal indicator just RIGHT of intake when looking at FRONT, EXACTLY THREE cyan horizontal bars and FOUR corner screws. Left side vent panel has THREE dark horizontal slots and four corner screws; RIGHT vent panel has FOUR slots and four corner screws. Do not mirror-copy the asymmetric front intake/indicator or unequal vent counts. All other panels plain bolted sage/dark steel. No rear ports/controls.
Spatial orientation: FRONT is fuel intake and indicator side. RIGHT means machine's right side as seen in the master (viewer right when facing its front). Arms are across width, mast centered, hoses on front half. Total nominal height16.2 studs; preserve master proportions. Orthographic overall front foot-to-foot width/height approximately .92 and side depth/height approximately .69, width/depth4:3, use the SAME bounds in all orthographic views. Large sphere and rings dominate upper half, emitter tips below core center as in master. Do not shrink core, lengthen mast or extend prongs.
CAMERA: EXACT BACK ORTHOGRAPHIC elevation, yaw180deg, pitch0deg, parallel horizontal projection. Rear body consists ONLY of a broad plain bolted sage access panel (four corner fasteners), orange stripe wraps across its lower edge. NO intake, NO indicator, NO new rear hoses, NO rear vents, NO new cyan mast slit, NO sand mast front plate visible from back. The existing side vent with FOUR slots is now at image LEFT, side vent with THREE slots image RIGHT; only visible if side slopes actually expose them, don't move them onto rear panel. Two original emitters show plain dark rear plates, front-facing sand reinforcement plates and front cyan details concealed except physically visible slivers at edges. Both huge gimbal rings and raised cyan sphere remain identical, mirrored projected tilt compared with front, exactly TWO rings and TWO rear faces of original axle caps if visible. Paired hoses are on front side and mostly hidden by mast/base, don't duplicate them on rear. Four total feet, two near feet visible and rear pair occluded behind. Keep front width/height .92 and same vertical intervals as master. No top horizontal surfaces visible. Hidden faces plain bolted panels. A modeler needs the genuine rear of same object, not a redesigned clone.
```

### right-v2

References: `mk4/view-three-quarter.png`, `mk4/view-right.png`.

```text
Image1 is design MASTER; image2 is a right-side draft. Generate a corrected RIGHT SIDE ORTHOGRAPHIC ELEVATION of the same object. Fix image2's camera: rotate further around the RIGHT side until exactly 90 degrees from the front, lower pitch to exactly ZERO. Flat parallel projection, like a shaded 3D CAD right elevation. Front points image LEFT. Intake's open face MUST BE INVISIBLE, only its protruding side profile on extreme left. Mast's front cyan strip and sand front plate MUST BE INVISIBLE/edge-on. Sand arm plates are FRONT-mounted and must be EDGE-ON not relocated to side. The one nearer emitter projects as narrow upright dark bar, far emitter completely hidden behind. Keep only ONE side hose, between front deck and mast, same curve. Four right vent slots, four screws on vent. Front indicator NOT visible. Two near feet with yellow bolt SIDE profiles. NO visible tops of hood, base deck, feet, collar. Whole body side depth/height approx .52. Keep core globe huge, exact same TWO rings, ring orientations correctly rotated 90deg from master, one visible near axle cap. Simple flat colors same sage/sand/charcoal/orange/yellow/cyan materials, Roblox game asset mesh shading, neutral gray background no shadows, no labels, no added details. Do NOT redesign geometry. Exactly retain all sizes and positions from master, plain unfeatured rear face. Dead side camera is essential, not three quarter.
```

### back-v2

References: `mk4/view-three-quarter.png`, `mk4/view-back.png`, `mk4/view-front.png`.

```text
Image1 is MASTER. Image2 is BACK draft containing incorrectly duplicated front details. Image3 is FRONT for true widths/vertical heights. Correct the BACK. Remove ALL FOUR sand reinforcement plates and their eight bolts from backs of emitter arms: they are on front side and cannot be visible from rear; rear arms must be plain dark steel, small seams only. Remove both black hoses and sockets from rear view, they are on the FRONT side and should be occluded by body, not duplicated on back. Remove cyan stripes from emitter back faces (inner-facing edge glimpses allowed only if coherent). Mast rear remains plain charcoal, no slit, no sand plate. Broad rear sage panel stays plain with four corner bolts; orange stripe continuous. Keep same huge cyan sphere, exactly TWO rings and TWO axle caps, same master pose seen from behind (left-right projected tilt reverses). Keep left FOUR-slot and right THREE-slot lateral vents, never extra vents. TRUE ORTHOGRAPHIC BACK ELEVATION: zero pitch, dead level, parallel projection, NO horizontal tops visible. Match image3 front footprint width/total-height ratio .92, and the same tier heights. Two near feet at same baseline. Neutral gray backdrop, clean low-poly Roblox Studio style and identical material colors, no text, no logos, no grime/haze/particles. Hidden rear panels simple and plausible. Do not merely mirror front or invent components.
```

### left-v1

References: `mk4/view-three-quarter.png`, `mk4/view-right.png`.

```text
Image1 is authoritative design MASTER. Image2 is RIGHT orthographic elevation. Generate LEFT orthographic elevation of SAME MK4 by moving camera to opposite side. Make left side silhouette mirror-consistent with image2, same depth and height. Front points IMAGE RIGHT, back image left. Exact zero pitch, parallel projection, no perspective or top surfaces. Exact same huge faceted cyan sphere, two tilted gimbal rings projected from opposite side, one visible silver round axle cap. Core not resized. Near left arm occludes far right arm, narrow upright dark steel profile, front sand plates edge-on on image right. One near hose on image right/front side between shoulder and mast. Mast front cyan slit and lower sand plate are edge-on only, never repeated on left face. ONE LEFT body vent with EXACTLY THREE horizontal black slots and FOUR corner bolts, unlike image2's right FOUR-slot vent. Front intake edge-on at image right, with near yellow guard seen in profile, no frontal opening, front indicator completely occluded on far side. Sage body, faded orange stripe, charcoal plinth with two near feet and yellow anchor bolts visible side-on, four feet total. Ratio foot-to-foot side depth/total height approx .47, match image2. Keep all details same, do not add rear sand plates or extra hoses. Clean low-poly buildable Roblox asset, same flat palette and Studio soft lighting, neutral gray background, no labels or text. Generate actual opposite side with correct three slots, not another right view.
```

### top-v1

References: `mk4/view-three-quarter.png`, `mk4/view-front.png`, `mk4/view-right.png`.

```text
Image1 is MK4 MASTER, image2 FRONT and image3 RIGHT elevation. Produce exact TOP orthographic view, camera DEAD OVERHEAD, straight down along vertical axis, parallel projection, no perspective. Front/intake side of machine points DOWN page, rear UP. Whole rectangular clipped-corner footprint and FOUR charcoal corner feet with exactly ONE yellow anchor bolt per foot. Critical actual measured footprint of elevations is TWICE AS WIDE AS DEEP: overall left-right width / front-back depth = 1.97, NOT a square. The width front view ratio.92 divided by side depth ratio.47=1.96. So base silhouette must be wide horizontal rectangle with clipped corners and four feet; top view overall foot bounds width about1050pixels depth about535pixels on a 1254 square canvas. All FOUR feet at four corners (no six feet or eight feet). Front fuel intake/sand hood centered near lower edge, two yellow guards. Indicator to intake's right is vertical front-mounted, largely occluded edge-on, NOT on horizontal deck. Left vent panel3slots and right4slots on sloping side walls at exact original locations, never on roof. Two emitter arms left and right of center line, top profiles show their tips and bent sections; exactly two arms total. Center mast lies directly under large cyan sphere and must be occluded by it from above; do not lay entire elevation flat. TWO gimbal rings around sphere, see their TOP projection on different tilted planes, same 3D ring pose as master, TWO axle caps. Big cyan sphere diameter from front height about.39 means sphere top diameter relative to footprint width about .42, never giant enough to hide all footprint. Preserve same round faceted 3D sphere under top lighting, crisp near-white cyan. Two existing front hoses may partly peek beside/below sphere at front edge; don't invent new rear hoses. Hidden rear deck plain panels. No side/front vertical faces visible except upward sloping faces. Keep low-poly Roblox Metal/SmoothPlastic/Neon look, flat sage/sand/charcoal/orange/yellow/cyan colors, neutral gray backdrop no shadows, no labels, no text, no invented features. This is the genuine downward projection of exactly the same machine, not a circular redesign.
```

### top-v2

References: `mk4/view-three-quarter.png`, `mk4/view-top.png`.

```text
EDIT CAMERA, NOT OBJECT. Image1 is the master machine. Image2 attempted top view is WRONG: it still shows intake opening, front panel, indicator and vertical arm faces because camera pitch is only ~60degrees. Required actual TOP DOWN PLAN: pitch exactly90degrees looking straight down, ORTHOGRAPHIC parallel projection. ALL vertical surfaces collapse to edge lines. The fuel intake opening and indicator bars MUST disappear behind the horizontal sand hood because camera is DIRECTLY ABOVE. Do NOT move indicator onto deck. The large sphere from straight above must appear ROUND, not a vertical elongated oval. Gimbal rings should appear as foreshortened tilted hoops/ellipses crossing around sphere, NOT the same two frontal upright oval loops from master. Keep two rings and two axle caps only. This is a 3D rotation, do not lay the front elevation flat.
Preserve physical object: two emitter arms rise vertically, their TOP END CAPS visible at image left/right of sphere, lower sections occluded underneath according to geometry. No full frontal sand plate faces visible from directly above, only edge profiles. Two hoses on FRONT half remain below sphere, partly occluded.
Base must be a broad shallow clipped-corner RECTANGLE, width/depth =1.97. For 1150pixel footprint WIDTH overall foot-to-foot, foot-to-foot DEPTH must be584pixels. Last image's footprint is too deep by about15%, correct to physical 1.97 ratio consistent with elevations; do NOT stretch the sphere. FOUR feet one at each corner, four yellow anchor bolts TOTAL. Front points DOWN. Horizontal deck, plain rear panel surfaces, intact orange lower perimeter stripe only visible on sloping walls. ONE left side vent with THREE slots, ONE right with FOUR slots, four bolts each, preserve side positions. These vents sit on sloping side walls, can appear foreshortened, NOT new deck panels. Same sage sand charcoal yellow orange cyan colors and plain low-poly Roblox Studio asset material rendering. No text, no labels, no shadows, gray background. Finish as a true straight-down engineering plan of same game-ready mesh, not a top-front perspective. Image1 master is mandatory identity reference.
```

### back-v3

References: `mk4/view-three-quarter.png`, `mk4/view-back.png`, `mk4/view-front.png`.

```text
Image1 MK4 master, image2 back render to edit, image3 front reference. Make ONLY these precise corrections to image2, keep its plain rear body/mast and bare rear arms:
1) BACK VIEW's image-left vent must have exactly FOUR black horizontal slots, image-right vent exactly THREE. Current left has3 incorrectly. Keep four corner bolts on each.
2) Ring assembly is not symmetric. The two rings in master have unequal projected top heights; from BACK they reverse. Make image-RIGHT gimbal hoop peak about75pixels HIGHER than image-left hoop peak in this1254square render. Copy the original master ring planes as seen from behind, DON'T rotate both upright or equal height. Both circles remain TWO clean steel/cyan rings surrounding SAME spherical core, exactly TWO axle caps.
3) Camera must be true zero-pitch rear orthographic: no top planes of feet, deck, collar. Near left and right feet baseline same. Overall foot-width/object-height .92 as front image.
Everything else fixed: no rear hoses, no sand rear reinforcement plates, no rear cyan mast strip, no rear intake, no rear indicator, plain four-bolt sage rear panel, same orange stripe, charcoal plinth, two dark bent fork arms, bright huge sphere and two rings. All colors exactly same as master, low-poly Roblox Studio asset rendering, neutral gray background no text.
```

### top-v3

References: `mk4/view-three-quarter.png`.

```text
Render this EXACT machine as a Blender/Roblox orthographic TOP viewport, looking straight DOWN from directly above its highest point. Camera pitch90deg down, yaw0, orthographic projection. FRONT of the machine at BOTTOM of page. It is essential this is NOT an elevated front view. You cannot see any front-facing vertical surface: no intake opening, no indicator bars, no front arm plates. Those are occluded from directly overhead. The ONLY part of intake visible is the horizontal sand hood at bottom edge with yellow guard top ends beside it.
A cyan faceted SPHERE in the center appears CIRCULAR from overhead. The two original near-vertical tilted gimbal rings are seen mostly EDGE ON from above, as two narrow skewed ellipse bands, not tall face-on ovals. Their exact tilted planes and count remain unchanged. Only top cap faces of the two left/right tall emitter prongs clearly visible, lower portions hide behind their top sections. Mast below sphere is occluded. Four corner feet with four yellow bolt tops. TWO hoses on FRONT HALF, mainly hidden below sphere, no rear hoses.
Do NOT flatten object's front elevation onto floor. Rotate the camera over actual three-dimensional geometry. Outer ground footprint is a WIDE SHALLOW clipped-corner rectangle exactly2:1 width to depth, including four feet. Center sphere diameter about43% of this width, rings around it. Flat top deck plain sage plates, orange stripe appears only on sloping outer walls; side vent THREE slots left and FOUR right on their original sloping side walls. No new top controls. Identical metal/smoothplastic/neon colors and low-poly clean game-ready buildable mesh. Same sage,sand,charcoal,yellow,orange,cyan palette and soft Roblox Studio light, plain gray background. Wide landscape image with full object and generous margin. No text, labels, grime or shadows. Architectural plan view rendered in 3D, exactly overhead.
```

### back-v4

References: `mk4/view-three-quarter.png`, `mk4/view-back.png`.

```text
Image1 master for identity; image2 is TARGET BACK view. Only change image2's LEFT VENT PANEL. It currently has THREE horizontal black slots. Add ONE more horizontal black slot so there are FOUR total stacked black slots, evenly spaced between existing corner bolts. This is image LEFT, the vent to the left of plain rear center access panel. Leave RIGHT vent at THREE slots. Keep every other pixel/layout/proportion/part/color/camera the same as image2, including asymmetric two-ring tilt, huge cyan sphere, two bare dark rear arms, no rear hoses, plain rear mast, same four feet with two near ones seen. Clean Roblox Studio render same neutral background. A precise small vent-slot count edit only.
```

### top-v4

References: `mk4/view-three-quarter.png`.

```text
Generate the genuine top orthographic camera view of the referenced exact same MK4 Roblox machine. Camera is straight down the world vertical axis, orthographic scale. Think of looking at a floor plan, not a front product photograph. There is ZERO vertical axis on the page: machine height goes INTO page. Accordingly the tall mast completely disappears behind its big round cyan sphere. The two tall emitter prongs appear as two small dark polygonal END CAPS to the left/right of the sphere; we cannot see their long shafts or sand front plates. The cyan sphere is a round circle with its upper polygon facets. The TWO gimbal rings are mostly EDGE-ON (two narrow diagonally crossing bands in plan), not two frontal upright oval loops; use correct geometric projection of the reference's two tilted rings. Two round axle ends project as thin rectangles near sphere sides, not front-facing circles. The machine's rectangular base occupies a footprint twice as WIDE as DEEP: width1150px depth580px including all FOUR yellow-bolted feet. Four corners each exactly one foot, one yellow bolt per foot. Front at BOTTOM edge. Fuel intake faces straight down image so its opening is invisible from above; show ONLY sand hood top and yellow guard top faces. Indicator on vertical front panel is also hidden from top. Vent panels remain original locations on inclined left/right walls, left has3slots right4slots. No vents or other new elements on horizontal roof. Two black hoses front half mostly occluded by sphere. Keep master sage, sand, dark steel, faded orange stripe, yellow and cyan palette, exactly same shape parts and counts. True top plan of low-poly shaded Roblox asset with clean Metal/SmoothPlastic/Neon, neutral light gray backdrop, no shadows or text. Do NOT reuse front-facing feature arrangement for overhead camera. Do NOT show any frontal surface, look DIRECTLY STRAIGHT DOWN. Landscape image.
```

### top-v5

References: `mk4/view-three-quarter.png`, `mk4/view-top.png`.

```text
Image1 is original MK4 master (design authority). Image2 is latest TOP projection to correct. KEEP image2's overhead sphere and two crossing gimbal rings and camera, but fix only:
A) Base is too shallow front-to-back. Increase sage body/plinth depth toward the REAR (TOP OF IMAGE) by about115pixels at image2's1766x891 resolution. Do not change width or front edge. Move the two rear feet upward with rear edge. Final ground foot-to-foot base bounds should be1440pixels WIDE and730pixels DEEP, ratio1.97. Rear edge should extend to roughly same image-Y as highest point of ring projection, no ring overhang beyond rear footprint. Keep exactly FOUR feet with one yellow anchor each. Don't stretch sphere/rings/arms or front details. This aligns top footprint with front and side image dimensions.
B) Image LEFT vent currently has four black horizontal slots. REMOVE one slot so left has EXACTLY THREE. Right remains EXACTLY FOUR. Keep four screws at vent corners.
Everything else in image2 fixed: top camera exactly overhead, circular faceted bright cyan sphere with two diagonal crossing rings, two axle assemblies, two fork prongs, original four sand reinforcement plates (two bolts per plate) seen only to extent visible from top, original two hoses partly occluded. Front at image bottom, sand intake hood only no opening visible, front indicator occluded, plain rear deck panels. Same low-poly Roblox Studio material rendering and flat sage/sand/dark steel/yellow/orange/cyan palette. No text or logos. Neutral gray background with at least50pixel margin; enlarge canvas if necessary, no cropping. Do not add new parts.
```

### top-v6

References: `mk4/view-three-quarter.png`, `mk4/view-top.png`.

```text
Image1 master. Image2 TOP VIEW EDIT TARGET. Keep exact overhead view and entire upper structure from image2. Two corrections only:
1. Ground footprint measured1330 wide x751 deep =1.771, should be1.97. Increase ONLY base left-to-right width8percent, keeping depth and core/ring/arm dimensions fixed. Move feet outward with perimeter. Target ground footprint approx1435wide x751deep =1.91, within tolerance. Maintain broad rectangular footprint with4clipped-corner feet, not square.
2. Image-LEFT vent panel has FOUR black cuts. REMOVE BOTTOMMOST BLACK CUT. Final LEFT vent THREE cuts. RIGHT vent FOUR cuts untouched. Keep four bolt heads around each vent.
No other changes! Exactly the same huge circular cyan core, TWO diagonal crossing gimbal rings, two side axle assemblies, two emitters, four sand arm plates each2bolts, two black hoses, plain rear deck, front intake hood/guards. No visible front opening or front indicator from directly overhead. Same clean low-poly Roblox rendering colors and neutral background. Do not change sphere face count. Do not add any bolts, plates, arms or feet. Keep all structure complete inside frame with margins.
```

### right-v3

References: `mk4/view-three-quarter.png`, `mk4/view-right.png`.

```text
Image1 master. Image2 target RIGHT ortho. Remove the extra SAND VERTICAL PLATE with protruding dark bolts at the REAR LOWER MAST EDGE (image right, x720-ish y780-885), which was hallucinated and does not exist in master. Replace it with the existing plain dark mast contour only. Keep image2 otherwise unchanged. Front pointsLEFT. Preserve FRONT sand plate edge sliver on LEFT side of mast, preserve FRONT edge-on sand arm plates on LEFT edge of the near upright emitter, ONE near front hose, exactly4vent slots and4screws, 2nearfeet. Exactly same huge core and2rings/1visible axle cap. Same zero-pitch RIGHT elevation and sizes, no newly visible far arm. Do not change image2 shape, colors, counts or camera beyond deleting that extra REAR sand plate. Simple exact localized edit with master identity.
```

### left-v2

References: `mk4/view-three-quarter.png`, `mk4/view-left.png`.

```text
Image1 master. Image2 target LEFT ortho. Remove extra SAND VERTICAL PLATE with protruding dark bolts at the REAR LOWER MAST EDGE (image left, x520-ish y780-885), which was hallucinated and does not exist in master. Replace it with existing plain dark mast contour only. Keep image2 otherwise unchanged. Front pointsRIGHT. Preserve FRONT sand plate edge sliver on RIGHT side of mast, preserve FRONT edge-on sand arm plates on RIGHT edge of near upright emitter, ONE near front hose, exactly3vent slots and4screws, 2nearfeet. Exactly same huge core and2rings/1visible axle cap. Same zero-pitch LEFT elevation and sizes, no newly visible far arm. Do not change image2 shape, colors, counts or camera beyond deleting that extra REAR sand plate. Simple exact localized edit with master identity.
```

### top-v7

References: `mk4/view-three-quarter.png`, `mk4/view-top.png`.

```text
Image1 master design reference. Image2 TOP target. Keep EVERYTHING in image2 unchanged except the base's front-back depth. Its measured outer footprint is currently1596px wide and724px deep, ratio2.20. Required ratio2.00: increase base depth by10percent (to798px), leave width and upper mechanism sizes fixed. Extend the base perimeter and move its four corner feet in front/back direction only; zoom whole object uniformly out if necessary to fit. Do NOT change front-back positions of sphere/rings/mast/arms/hoses. Do NOT stretch sphere or rings. It should look like identical render with the sage service base only slightly deeper. Keep imageLEFT vent THREE slots and RIGHT vent FOUR slots, four screws each. Exactly same four feet, one yellow bolt each. Exact same two rings, two arms, two axle assemblies, four sand arm plates, two hoses, one sand intake hood with two yellow guards, plain rear deck. Camera dead overhead, cyan sphere round. No text or labels. No other changes, maintain clean low-poly Roblox colors/materials neutral gray background.
```

### top-v8

References: `mk4/view-three-quarter.png`, `mk4/view-top.png`.

```text
Precise localized edit. Image1 is master identity reference, IMAGE2 IS EDIT TARGET. Edit ONLY the black VENT SLOTS in image2. On IMAGE LEFT panel there are currently TWO black slots; ADD one black slot below them to give THREE total. On IMAGE RIGHT panel there are currently THREE black slots; ADD one black slot below them to give FOUR total. Keep four existing corner bolt heads on each panel unchanged. Do not change panel shape/location. Keep absolutely everything else in image2 unchanged including camera, exact base width/depth, footprint, four feet, huge cyan core and two rings, arms, yellow guards, all colors and background. THREE slots on LEFT, FOUR slots on RIGHT. This is the only change.
```

