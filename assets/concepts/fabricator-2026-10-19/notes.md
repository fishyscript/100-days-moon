# Fabricator concept reference - 2026-10-19

**Status: generated concept draft, NOT an exact-model-ready turnaround.** The requested PNG set is present, but the strict requirement that all views describe exactly one unchanged object has not been met. Do not tell a modeller to reproduce all views literally: they conflict in the ways listed below. User acceptance has not been received.

## Scope and provenance

- All machine images were made with the built-in image generation tool: 17 generation/edit calls, seven selected image outputs and ten retained rejected attempts. No machine was drawn with code.
- Both supplied generator images were inspected first. The MK1 master was attached to **every** generation/edit call. The lineup was also attached to the initial generation.
- The existing generator master is read-only input: [MK1 reference](../shield-generator-2026-10-19/view-three-quarter.png). Its [lineup](../shield-generator-2026-10-19/lineup-v2/lineup.png) is a style reference; its printed height labels are not used for this job.
- The user's requested heights, fabricator 8.50 and generator 8.85 studs, drive the family composite.
- The original generated images are copied here unwarped. Only the two requested composites use scripted crop, uniform resizing and labels. Source backgrounds are retained to avoid altering low-saturation machine panels.
- No Studio work, source-code changes, repository docs changes, commit or push. Task-authored repository files are confined to this folder. The image tool also retains its automatic originals in its standard generated-images cache.

## Deliverables

| File | Purpose |
|---|---|
| [view-three-quarter.png](view-three-quarter.png) | Selected front-right master, generation 4 |
| [view-front.png](view-front.png) | Front elevation, third attempt |
| [view-back.png](view-back.png) | Back elevation, second attempt |
| [view-left.png](view-left.png) | Left elevation, front at image right, second attempt |
| [view-right.png](view-right.png) | Right elevation, front at image left, second attempt |
| [view-top.png](view-top.png) | Top plan, front at image bottom, second attempt |
| [arms-pose.png](arms-pose.png) | Raised working arms, second attempt |
| [family.png](family.png) | Script composite of original fabricator and supplied generator masters |
| [sheet.png](sheet.png) | Labelled 3-column x 2-row composite of the six selected views |

Additional reproducibility files: [prompts.json](prompts.json), [measurements.json](measurements.json), [build-composites.ps1](build-composites.ps1). The ten `*-attempt-*.png` files are rejected iterations, not additional design variants.

## Master part inventory

Counts below distinguish what is **visible in the master** from hidden geometry that the image cannot prove. A prompt count is not evidence that a hidden part exists.

1. **Main structure:** one charcoal plinth; two raised sage side pods; one recessed central platform with a sand deck. One faded orange band across the lower body, continuing around the visible right end.
2. **Feet:** three chunky corner feet and three yellow hex caps visible. Four feet/one cap each are intended; the fourth rear-left foot is hidden in the master and visible in the top concept.
3. **Build plate:** one round dark plate, one cyan annular light, **seven visible silver clamp blocks**. Seven is the observed master count, although early prompts requested six. No hovering item is drawn.
4. **Deck fixings:** three dark corner fasteners clearly visible in the master; a fourth is intended but obscured. The top view shows four. The exact rear deck outline is not established by the master.
5. **Output:** one thin front slot, one sand lintel, one dark lower tray/lip, two short yellow side guards with one dark hex bolt each: **two guard bolts**.
6. **Front status:** one charcoal panel to the slot's right, **three cyan bars**, **four corner bolts**.
7. **Console:** one attached left-front charcoal support; one sage base shelf; one sand screen bezel; one dark screen with a cyan faceted polygon and four cyan corner marks. **Four bezel bolts**, **two visible upper bolts on its charcoal support face**.
8. **Robot arms:** exactly **two arm assemblies**. Each has one rotating charcoal shoulder turret, one sage proximal/upper link, one elbow, one sand distal/forearm link, one wrist and one tool. Totals: **two turrets, two upper links, two forearms, two elbows, two wrists, two tools**. The final colours follow the image, not the reversed colour order in early prompts.
9. **Arm pin bosses:** **six prominent round joint boss faces**, three per arm (shoulder pitch, elbow, wrist), with charcoal rims and silver centres. Two vertical-axis turret rotations are separate. Opposite-side pin heads and hidden internal pivot hardware are not countable from the master.
10. **Arm mounting ledges:** two sage ledges with **two visible front bolts each**, four front bolts total. Turret perimeter fasteners are partially occluded; no reliable total can be inferred from the master. The top view adds a more explicit fastener pattern, which is unconfirmed.
11. **Left tool:** one segmented dark welding/laser nozzle with one cyan tip.
12. **Right tool:** one charcoal palm and **three yellow bent fingers with three dark fingertips**. The final master visibly resolves three fingers. Exact finger pivot construction/hidden hinge counts are not established.
13. **Arm hoses:** **two black hoses**, one per arm, with **two prominent silver end collars each**, four main collars total. Dark base adapters are separate; additional small rings/fasteners vary slightly across views.
14. **Rear gantry:** **two sand pillars**, **two yellow lower mounting collars**, **one charcoal crossrail**, two darker rail-end blocks. Two pillar-front upper bolts plus two rail-end front bolts are visible, four upper front bolts total. At least two lower-collar bolts are visible; hidden flank fasteners are not proven.
15. **Print carriage:** one centered sage carriage with **four front bolts**, one cyan rectangular front indicator, one short dark print nozzle and one cyan nozzle tip. No second print head.
16. **Vent:** one visible sage right-end vent panel, **three horizontal slots**, **four corner bolts**. No left-end vent is visible in the master; the generated left view is plain, an inferred hidden surface rather than confirmed master geometry.
17. **Rear panels:** not visible in the master. The rear concept introduces **two plain service panels with four bolts each**, eight rear panel bolts. These are proposed hidden-face details and cannot be called master-matched.
18. **Lighting:** **eight emitting groups**: plate ring (1), status bars (3), console display (1 composite graphic), welding tip (1), carriage display (1), print-nozzle tip (1). No extra floodlights or particles.

## Measured proportions

Measured on the original selected PNGs, not the sheet. Coordinates and dimensions are in pixels; boxes include feet and all machine extremities but approximately exclude ground shadows. The script detects dark or chromatic machine pixels (`max RGB <125 OR max RGB-min RGB >30`), then the boxes were checked against the rendered silhouettes. Expect a few pixels of anti-aliasing uncertainty.

| View | Image size | Object box x,y,w,h | Required ratio | Measured |
|---|---|---|---|---|
| Front | 1254 x 1254 | 21,257,1213,697 | W/H | **1.740316** |
| Left | 1176 x 1338 | 51,54,1069,1171 | D/H | **0.912895** |
| Right | 1174 x 1340 | 45,54,1078,1192 | D/H | **0.904362** |
| Top | 1649 x 954 | 88,58,1473,810 | W/D | **1.818519** |
| Back (extra check) | 1548 x 1016 | 9,87,1528,812 | W/H | **1.881773** |

- Front/left implies W/D **1.906370**: **4.831%** above the top-view ratio.
- Front/right implies W/D **1.924358**: **5.820%** above the top-view ratio.
- Left versus right D/H differs by **0.944%**.
- Thus the requested approximately 10% *cross-view footprint* check passes for the selected front/sides/top. This does **not** establish exact geometric consistency.
- Nominal 13 x 7.5 x 8.5 implies W/H **1.529412**, D/H **0.882353**, W/D **1.733333**. The front remains **13.79% too wide** against that nominal ratio; left and right are about **3.46% / 2.50%** above nominal D/H, and top about **4.91%** above nominal W/D.
- At a nominal 8.5-stud total height, the front silhouette implies about **14.79 studs wide**, and the side silhouettes imply **7.76 / 7.69 studs deep**. Do not silently label those silhouettes dimensionally exact.
- The front plate top is around y=730 versus bottom y=954 and top y=257: roughly **2.7 studs** high if total height is 8.5. It does **not** meet the requested approximately 1.3-stud height despite two lowering edits. This is a material outstanding design issue.
- The console also reads taller than the intended hand-height target. Its exact practical reach needs resolution in a dimensioned model.
- Back W/H is about **8.13%** above front W/H; its panel/plinth proportions drift.

## Per-view consistency audit

| View | Preserved/readable | Remaining differences or uncertainty against master |
|---|---|---|
| Master | Strong generator-family resemblance; two distinct arms/tools; three-finger hand; clear central plate; left console; rear gantry; three-bar light; three-slot vent | Plate too high for the brief; total dimensions unproven in perspective; only three of four feet visible; some hidden fastener and rear-face details undefined. |
| Front | Correct tool handedness; console left; same palette and principal modules; slot/three-bar indicator present; plate closer to edge-on | Still some side/top-face visibility: right vent appears in what should be a pure front elevation. Width/height too large against nominal dimensions. Arm/tool spacing and thicknesses shift; clamp positions are not an exact projection. |
| Back | Tool handedness reversed correctly for rear camera; console rear at image right; no duplicated front slot/status; plate corrected toward edge-on | Two rear service panels are invented hidden-face completion; back is wider relative to height; gripper fingers/arm angles and rear plate position differ; hidden frame fastener pattern is not proven. |
| Left | Front at image right; near-side console profile; corrected narrow arm end projection; rear gantry end-on; two foot silhouettes | Cyan nozzle end faces camera even though the parked master points inward; tool orientation is therefore not exact. Some extraneous far-arm/finger visibility and boss stacking remain. Plain left panel and gantry flank bolt are inferred. Body/deck/console depth relationships do not precisely match the opposite view. |
| Right | Front at image left; three-slot/four-bolt near vent; corrected narrow arm end projection; two foot silhouettes | A cyan far-nozzle glimpse remains beside the gripper. Small top/front faces and build-plate ellipse still visible, so this is not strictly level orthographic. Finger stacking, joint hardware and console occlusion are not exact projections. |
| Top | Four feet; correct tool/console sides; rear rail location; seven ring clamps; most vertical front faces removed | Ring clamp angular positions change (two front clamps versus one central front clamp in master). Extra turret/deck/carriage fasteners appear; top shows carriage fasteners that were not defined by master. Arm foreshortening/pose and screen angle differ. Footprint/chamfer shape and deck shape drift. |
| Arms pose | Both elbows clearly raised; both tools over central plate region; fixed major body/gantry/console layout closely follows master | Upper-link apparent lengths and shoulder attachment hardware change; a longer dark support/stem appears at the right shoulder. Gripper/nozzle scale and hoses differ somewhat. Small fixed fasteners/shading vary; this is not a pixel-locked body with a rigorous same-link-length rig. |
| Family | Original two masters, uniformly scaled, single ground line, labelled 8.50/8.85 | Height scaling is by the visible 2D silhouette, not a verified 3D camera/physical measurement. Original source background crops remain visible. No machine pixels intentionally erased/redrawn. |
| Sheet | Correct six selected views in labelled 3x2 grid, uniform scale within each image | Each panel is fit independently; panel sizes are not a shared physical scale. It exposes, rather than resolves, the above discrepancies. |

Across the generated views, exact fastener shape/count on partly hidden faces, bevel widths, panel seams, clamp spacing, hose routing/collar details, tool size and lighting vary. These are visual observations, not a certified exhaustive mesh comparison. No underlying mesh exists from which exact views can be derived.

## Regeneration history

| Output | Additional attempts | Why regenerated; outcome |
|---|---:|---|
| Master | 3 | Original plate too high / two-finger claw; two lowering edits reduced central bay and slot, then a dedicated claw edit produced three fingers. Plate still too high numerically. |
| Front | 2 | First W/H about 1.82 and elevated camera; second still about 1.81. Third square-canvas elevation reduced W/H to 1.740 but did not reach nominal 1.529 and retained visible side geometry. |
| Back | 1 | Elevated camera exposed plate/deck top; regenerated as level elevation, much flatter plate projection. Other drift remains. |
| Left | 1 | First turned the arm toward camera. Targeted edit restored narrow edge-on arm appearance; tool facing remains wrong. |
| Right | 1 | First turned the arm toward camera. Targeted edit restored narrow edge-on arm appearance; residual perspective/occlusion differences remain. |
| Top | 1 | First was oblique and showed eight clamps. Regenerated closer to a top plan with seven clamps. Clamp phase and other detail drift remain. |
| Arms pose | 1 | First moved tools inward but did not clearly raise elbows. Second raises both elbows, with the linkage differences noted above. |
| Composites | script rebuild | Initial colour-key cutout damaged pale sage edges. Rebuilt from untouched rectangular source crops; final composites inspected and the damage is gone. |

## Composite reproduction

Run from any directory:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<this-folder>/build-composites.ps1"
```

The script only writes `family.png`, `sheet.png` and `measurements.json` in its own directory and only reads the reference generator outside it. It uses existing Windows System.Drawing; no dependency installation.

Family scale: **90 pixels per nominal stud**; fabricator silhouette target height **765 px**, generator target height **796.5 px**, ratio **0.960452** (8.5/8.85). One ground baseline at y=1015. No nonuniform stretching. The reference generator image remains unchanged.

## Exact prompts used

The complete chronological record is also in [prompts.json](prompts.json), including reference-image order. Every call used `transparent_background=false`. Dimensions in prompts are requests to the image tool; actual returned dimensions above take precedence.


<details>
<summary>1. master-attempt-01.png</summary>

Reference inputs in order: `../shield-generator-2026-10-19/view-three-quarter.png`, `../shield-generator-2026-10-19/lineup-v2/lineup.png`.

```text
Use case: stylized-concept. Create one master reference render of a FABRICATOR crafting machine for the Roblox game 100 Days on the Moon. Input image 1 is the shield generator MK1: mandatory exact style-family reference. Input image 2 is its family lineup, secondary style only. The new machine must look manufactured alongside that MK1: identical sage green and sand flat panel colours, charcoal structural plinth, broad soft bevels, exposed simple hex bolts, black hoses with metal collars, yellow hardware/bolt caps, one faded orange wraparound stripe at the lower body, cyan emissive light. Clean buildable low-poly Roblox asset made of bevelled boxes, plates, cylinders and pipes. Neutral pale grey background, soft Studio lighting, no texture grime, text, logos, particles, lens flare or haze.

CAMERA: front-right three-quarter, slightly elevated, like reference 1; full object with generous margin, no cropped feet. Landscape image. Wide low machine total W13 x D7.5 x H8.5 studs. Front is the long 13-stud side facing viewer, rear is opposite. Console is on machine's LEFT end (viewer-left in front view). Keep human hand-height console roughly 3.6 studs. Gantry top H8.5.

Fixed layout: charcoal bevelled rectangular base with exactly FOUR chunky corner feet, one large yellow hex bolt cap per foot. Broad low sage body with sand panel inserts. Exactly ONE circular charcoal build plate at FRONT-CENTRE, top 1.3 studs off the ground, diameter 4.4 studs, inset cyan ring around plain dark flat centre. In front of and directly ABOVE this plate leave a completely clear visible volume so an item can hover; show NO item. One low front output drawer slot directly below plate, sand upper lip, two short yellow side guards, dark opening. One dark rectangular status panel immediately to the front RIGHT of slot, exactly THREE cyan horizontal bars and FOUR corner bolts. Lower body orange stripe, as in MK1.
Exactly TWO robot arms mounted on the body to either side and rearward of plate, folded BACK in a static parked pose beside the plate so nothing crosses the open plate centre. Left arm ends in a short dark welding/laser nozzle with cyan tip. Right arm ends in a clearly countable THREE-finger yellow-and-charcoal gripper. Each arm has exactly one round rotating shoulder turret, one sand upper-arm rigid box segment, one large visible circular elbow pin boss, one sage forearm rigid box segment, one round wrist pin boss and one tool. Show round pin joints with charcoal rings and silver pin centres; mechanically articulateable; no extra links. Elbows point back, tools point diagonally inward toward plate, tools remain outside its centre. One black hose with silver collar at each end per arm, two arm hoses total.
At REAR only: one inverted-U gantry with two sand vertical pillars and one charcoal horizontal top rail, width roughly 10 studs, top at 8.5; NO front frame or front bars. One small sage print-head carriage centered on rail, short cyan-lit nozzle beneath, staying at rear behind plate. Gantry pillars each have a simple yellow lower mounting collar. Keep frame open.
LEFT console: one short charcoal pedestal attached to left end, one sand chamfered screen housing tilted up, dark screen with simple cyan geometric display and no text; no extra consoles.
Visible end vent panel on RIGHT body side: exactly THREE horizontal dark vent slots with four corner hex bolts. Match same panel vocabulary on left where unobscured by console. Two black collared side utility hoses may NOT be added: only the two arm hoses specified. Keep details simple and countable; don't decorate with random greebles.
This master will define an exact Blender modelling turnaround. Prioritize clean unambiguous joints, exact repeated counts, unobstructed low front plate and family resemblance.
```

</details>

<details>
<summary>2. master-attempt-02.png</summary>

Reference inputs in order: `master-attempt-01.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Precise-object-edit. Image 1 is FABRICATOR draft to correct; image 2 is mandatory shield generator family style. Keep camera, lighting, palette, broad soft chamfers and overall 13 wide x7.5 deep x8.5 tall proportions. Correct only these construction faults in image 1 for the MASTER:
1. The circular build plate is much too high. LOWER ONLY the entire CENTRAL bay (sand deck, circular plate, output slot and front status panel) so build plate TOP is just 1.3 studs from ground, versus gantry height 8.5. This is a low recessed front-centre platform, about 15 percent of total height. Keep side arm pedestals higher at about 3.2 studs and console at 3.6. This makes a broad shallow U-shaped base body: high left and right machinery shoulders with a low wide central platform; no high wall in front of plate. The tiny low output slot is directly under the plate with two short yellow side guards and shallow sand lip, and the three-bar status light sits on the lower front-right face beside that slot. Reduce slot size to fit. Round plate remains 4.4 studs diameter with cyan ring and exactly SIX silver outer ring clamp blocks, equally spaced. Plate is fully visible and unobstructed.
2. Keep BOTH robot arms parked back outside plate centre. Make each exact kinematic chain: charcoal rotating turret, SAND upper arm up to a visible round silver-pin elbow, SAGE GREEN forearm folding inward/down toward round wrist, tool. Thus recolour the proximal green links sand, and distal sand links sage. Preserve one black collared hose for each arm. Exactly TWO rigid segments per arm. Left cyan nozzle; right explicitly THREE yellow articulated fingers (two opposing side fingers plus a clearly visible rear third finger), do not make a two-jaw claw.
3. No invented new parts or text. Retain four corner feet with one yellow bolt cap each, inverted-U rear gantry with one central print-head, left console, orange lower stripe, THREE slots on right vent and FOUR corner screws on that vent, same generator-family look. Return one full object landscape master front-right view.
```

</details>

<details>
<summary>3. master-attempt-03.png</summary>

Reference inputs in order: `master-attempt-02.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Precise-object-edit of reference image 1 (fabricator). Reference image 2 is the generator MK1 and is mandatory STYLE ONLY. Keep the fabricator as image1 exactly EXCEPT dramatically lower the central build platform and make the gripper third finger visible.
The machine gantry overall is 8.5 studs tall. The round platform surface must be only 1.3 studs tall, extremely low, at ankle/knee height: its front rim at only about ONE SIXTH of gantry height off the floor. Existing platform is far too high. Carve away another 60 percent of the vertical height of the front-central green body below the plate, making a VERY LOW flat central tray between tall side pods. SHRINK the drawer opening below it to a thin horizontal slot and SHRINK its two yellow guards to short square brackets; shrink adjacent three-bar cyan status panel. Thin charcoal central plinth. Preserve full circular cyan build plate diameter and all six ring clamps. Side pods, console, arms and gantry keep existing heights. The low central U-shaped step must be obvious. Six silver clamps equally spaced on ring, not seven.
Right hand MUST have THREE distinct yellow fingers in a radial tripod arrangement, dark tips: two lower side fingers and a visible third finger above/in between, all attached to same wrist. Don't change arm pose or link colours (sage proximal links, sand distal links as in fabricator reference).
All other geometry, four yellow-capped corner feet, two hoses, three-slot right vent, orange stripe, one left console, two arm chains, one rear gantry print head, colours, no text, neutral background, original three-quarter camera unchanged. No floating object on plate.
```

</details>

<details>
<summary>4. view-three-quarter.png</summary>

Reference inputs in order: `master-attempt-03.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Edit reference image1 fabricator. Image2 generator MK1 exact material/style reference. ONLY correct the right-hand yellow claw so it has THREE distinct articulated fingers, not two fingers and a bolt. It is a radial three-finger robot gripper, three identical yellow L-shaped two-segment fingers with charcoal fingertips, fingers spaced 120 degrees around a round wrist housing. Rotate the TOOL WRIST only slightly toward camera to clearly expose all THREE splayed fingers. The third full finger must extend visibly to upper-left from the tool palm, ending in its own black tip, distinct from the current two lower fingers. Every pixel/part of the rest of the machine stays visually fixed: same ring clamps as reference, lowered front platform, two identical arms in same rest pose, left console, gantry, rail nozzle, palette, same camera same framing. No extra arm, no redesign, no labels. Produce exact fabricator master with countable three-finger gripper.
```

</details>

<details>
<summary>5. front-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
Requested camera: EXACT FRONT ORTHOGRAPHIC, dead level, no visible left or right side faces, gantry crossbeam horizontal. Console is viewer LEFT, cyan nozzle arm viewer LEFT, gripper viewer RIGHT. Four feet project into two front corner silhouettes because rear ones align; don't spread rear feet sideways. Recessed round plate appears edge-on as a narrow cyan lit horizontal oval/line, NOT a top-view circle. Preserve master plate height and deck design. Full silhouette desired width about 1170 px and height about 765 px in a landscape 1536x1024 frame; W/H about1.53.
```

</details>

<details>
<summary>6. front-attempt-02.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`, `front-attempt-01.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
FRONT ORTHOGRAPHIC MODEL SHEET. Camera precisely on machine front centre at midheight, zero pitch, yaw, roll, infinite focal length. NOT slightly above. HORIZONTAL build plate MUST appear ONLY as a thin cyan-lit horizontal rectangular edge, NO VISIBLE TOP ELLIPSE. Roof/deck tops not visible. Console tilted screen does remain visible.
Image3 is REJECTED earlier front view for diagnostic comparison: it is too wide and elevated, do NOT match its proportions or camera. It has width/height1.82 instead of correct1.53. Generate correct dead-level front from master image1 with silhouette width about1250 pixels and height about820 pixels, centered in1536x1024 canvas. Do not merely crop image3. Geometry is the13x7.5x8.5 machine shown in master. Shoulders turrets tools retain their master poses. Gantry height8.5; console3.6; plate surface1.3. Left nozzle and console on viewer left, gripper viewer right. Complete four corner feet with aligned front/back feet in this exact orthographic projection. No labels.
```

</details>

<details>
<summary>7. right-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
Requested view: DEAD-LEVEL ORTHOGRAPHIC RIGHT SIDE elevation, camera looking across the WIDTH from the right end. Machine FRONT is on image LEFT, machine BACK on image RIGHT. Narrow side silhouette width/depth-to-height ratio0.88. Full object vertical render, extent approximately700 pixels wide by800 pixels high. No front or rear faces should be visible, no deck tops, strictly no perspective.
Nearest right body end has the three-slot vent panel with four screws. The right gripper arm appears mostly END-ON because its links lie in the left-right-width/height plane, same parked pose as master, round joint boss faces are NOT facing camera in this projection; don't rotate arm sideways. LEFT nozzle arm partly hidden behind it. Rear gantry is on image RIGHT: two pillars overlap in this side elevation, and wide horizontal rail recedes directly away from camera appearing END-ON, NOT drawn as a rail extending forward across machine depth. Console belongs to far LEFT END of machine so is mostly occluded by near body from right; can peek beyond front edge, NEVER relocate it to near side. Build plate front-left edge visible above recessed deck. Two near-side corner feet separated by7.5-stud overall depth. No duplicate front slot on side. No text.
```

</details>

<details>
<summary>8. left-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
Requested camera DEAD LEVEL ORTHOGRAPHIC LEFT SIDE, machine FRONT on image RIGHT, BACK on image LEFT. Depth/height silhouette ratio0.88. Side image must be nearly square slightly taller than wide. Exactly90 degrees rotated from front. Console on near side toward image RIGHT, screen housing appears thin edge-on in depth profile, its display points forward (image right) and up, not toward the camera. Both arm rigs are built in transverse XZ width-height planes, so when seen from side, their joint axes point along image horizontal depth and joint pin faces are edge-on: the arm segments largely overlap into a narrow upright stack near the rear pillar, NOT a broad arm extending from back to front. The left cyan nozzle is closest, right gripper largely hidden behind, do not rotate either turret to face camera. Rear gantry pillars exactly overlap at image LEFT and crossbeam seen end-on, NOT spanning the depth. Near LEFT body end behind console has a simple plain sage panel without extra invented front-like details; keep orange stripe and two near side feet one at either end of7.5-stud depth. Plate mostly occluded behind console/side pod, expected. NO visible front face. No perspective, no camera elevation, no text.
```

</details>

<details>
<summary>9. back-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
Requested view EXACT DEAD-LEVEL BACK orthographic elevation. Turn camera around180 degrees; do not mirror front mechanically. Seen from behind, console and welding-nozzle arm now on viewer RIGHT, gripper on viewer LEFT. Screen display and front output/status cannot be visible on back, console rear is plain sage casing. Rear gantry foreground occludes backs of arms as geometrically appropriate. Gantry rail back has plain charcoal surface; center carriage back sage with four bolts and no duplicate cyan rectangular display (cyan nozzle below still glows). Back body plain sage panel surfaces, one continuous orange stripe, two modest side service panels four bolts each, NO added vent banks, no hatch/console front copied onto back. Four feet two mostly overlapped. Preserve transverse parked arm pose (tools extend inward toward centre, forearms angle down). W/H=1.529; frame the complete object at approximately1250px wide x820px high. Pure parallel projection camera level with no tops visible. Neutral grey no text.
```

</details>

<details>
<summary>10. top-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Use case: precise-object-edit, exact mechanical turnaround of the FABRICATOR in image1. Image1 is the LOCKED fabricator master, absolutely binding for geometry, colours, part counts, tool handedness and ARM POSE. Image2 is the SHIELD GENERATOR MK1, mandatory matching family materials/bevel/render style only, do not draw the generator. Render only same fabricator from requested new orthographic camera, full object margin plain neutral grey background, soft Studio lighting. ZERO perspective, no camera roll, no labels or arrows. Rotate CAMERA ONLY, NOT parts.
Physical bounding envelope W13 x D7.5 x H8.5 studs. Thus front W/H=1.529, side D/H=0.882, top W/D=1.733. Do not make side as wide as front.
LOCKED layout: front-centre low round cyan-ring build plate on recessed sand deck between higher sage side pods. One thin front output slot with sand lintel and two short yellow guards directly below plate, one three-bar cyan indicator front-right of slot. Plate ring has SEVEN silver clamp blocks visible in master: keep seven, not earlier requested six. Four yellow-capped charcoal corner feet; only visibility changes by viewpoint. Sage sloped side body, sand deck, charcoal plinth, one orange stripe wrapping lower body. Right end has one sage vent panel: three horizontal dark slots and four corner bolts. Left end has console assembly fixed near front-left, sand tilted screen housing on charcoal support, cyan polygon and four cyan corner brackets, four screen-frame bolts. Rear gantry: two sand pillars, yellow bases, charcoal rail with one central sage four-bolt carriage, rectangular cyan display and short cyan nozzle. No rear duplicate console or output slot.
Two arms stay EXACT same parked pose as master. Each chain has charcoal round turret, SAGE proximal upper arm, SAND distal forearm, three circular pin bosses at shoulder/elbow/wrist with silver centres, one tool. Left welding nozzle cyan tip; right THREE radial yellow bent fingers with dark tips. One black hose each shoulder-to-elbow with two silver collar fittings, two hoses total. Do not swap tools left/right; left/right always defined looking at machine FRONT. No moving fingers or links to improve visibility, occlusion is expected. No extra decorative details or text. Hidden faces should be minimally detailed matching plain panel construction, no invented modules. Model geometry is unchanged across every view.
Requested view EXACT TOP PLAN ORTHOGRAPHIC. Camera straight down along vertical axis, zero perspective. FRONT at image BOTTOM, REAR at TOP; LEFT console image LEFT. Ground footprint W/D=1.733, including four corner feet. Show full top object approx1300px wide x750px deep. All circles lying horizontally render as perfect CIRCLES, especially plate and shoulder turrets, no ellipses. Circular plate at front-centre, seven silver ring clamps spaced as locked master, plain grey centre with cyan ring.
At far back top edge, horizontal charcoal gantry beam spans LEFT TO RIGHT, only its TOP face visible with sage carriage top centered. Two pillars underneath beam are largely hidden from above. Arm shoulder turrets lie one on each side at rear-middle; sage proximal links and sand distal links extend primarily INWARD across width (left toward right, right toward left), their raised/folded heights invisible/foreshortened from above; elbow pin round front faces hidden; don't point both arms forward along depth. Tools terminate near left/right outside plate edges, centre above plate clear. Two black hoses at outer sides. Console tilted display on LEFT FRONT pod faces forward at bottom. Front slot and cyan indicator are on vertical front fascia, only thin edge glimpses from above, not painted on top. Four yellow bolt caps in four feet at corners. No front or side vertical panels seen from directly overhead. No new extra deck control boxes. Same machine only camera changed.
```

</details>

<details>
<summary>11. view-top.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Generate a precise TOP DOWN ORTHOGRAPHIC ENGINEERING PLAN of the fabricator in image1. This is an architectural plan seen from exactly90 degrees overhead, NOT an oblique or isometric illustration. Image2 generator provides colours and bevel style only. Plain grey background. Every vertical side face is INVISIBLE. The gantry appears as only ONE THIN HORIZONTAL CHARCOAL RECTANGLE across the back with a small green rectangular carriage in middle: NO tall pillars visible, no cyan rail display visible. No front orange stripe or front slot/status light visible because they are vertical. Broad machine footprint13 wide by7.5 deep, a1.733:1 rectangle with four corner feet. Image should be LANDSCAPE approx1536x1024 and object 1300x750 pixels. The front is BOTTOM. Console at front LEFT seen from above. Two arms in original master parked pose fixed across left-right direction, same green proximal and sand distal segments, left cyan tool, right yellow THREE-finger tool. Their round shoulder/elbow/wrist pin faces are vertical and therefore INVISIBLE from above. Only tops of arm segment boxes visible, foreshortened. Left and right turrets horizontal circles. At front-centre one PERFECTLY CIRCULAR cyan build plate (equal width and height), with SEVEN silver clamp blocks around edge as master, not eight. Exactly two black hoses. Keep all geometry and placement as image1, simply rotate camera to perfectly overhead orthographic. No text, no new pieces. Rendering is a FLAT COLOURED PLAN VIEW with only very soft shading, not a beauty shot.
```

</details>

<details>
<summary>12. view-front.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Produce a SQUARE1024x1024 image containing the EXACT FRONT ORTHOGRAPHIC ELEVATION of fabricator reference1. Use generator reference2 for same sage/sand/charcoal/yellow/orange/cyan palette and broad chamfered style. This is a flat parallel engineering elevation, not a beauty render. Camera dead level with no perspective and NO visible horizontal top surfaces. Background grey. The build plate is only a flat straight cyan horizontal edge, no ellipse or view into its centre. Keep the complete machine exactly as reference1: two arms fixed same parked pose, seven plate clamps, three-finger right yellow hand, left cyan nozzle, left console, rear sand pillars/charcoal rail/one sage carriage, thin low central output slot and three-bar light to its right, four feet, two hoses, no text.
Critical scale: machine width13 and height8.5 studs; silhouette W/H exactly1.53. Thus on this SQUARE canvas make full silhouette about920 pixels WIDE by600 pixels TALL. If machine looks excessively squat and wide it is wrong. Gantry8.5 high, arm shoulder pods3.2high, console3.6high. Plate is1.3high or15.3 percent of total height from ground. Front of central platform is a very low thin tray, not a tall cabinet. Do not change relative placement of parts. Don't add any extra equipment. Keep ample grey space above and below centered object.
```

</details>

<details>
<summary>13. view-right.png</summary>

Reference inputs in order: `right-attempt-01.png`, `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Edit image1, a rejected RIGHT SIDE elevation of fabricator. Image2 is locked FABRICATOR master showing actual unchanged arm pose; image3 is mandatory GENERATOR family style. Keep ALL body/feet/gantry/vent/console dimensions and pixel positions from image1. Correct only ARM PROJECTION: the machine's arms in master extend inward across width, NOT forward. Image1 wrongly rotated both arm turrets90degrees. From right side the arms must be viewed EDGE ON, foreshortened into a NARROW VERTICAL STACK OF RECTANGULAR LINKS located directly over the shoulder turret immediately left of the rear gantry pillar. Remove the large gripper reaching far to image left and remove the circular joint faces. Show the narrow side thickness of sage upper arm and sand forearm, one behind another in projection, about one quarter current arm visual width. Round shoulder/elbow/wrist bosses have axes along screen horizontal, so they show thin silver rectangular edges, never large circles. Gripper's fingers also seen end-on as compact yellow-and-black tips near the same x-coordinate as turret, at master's wrist height. No new pose, just correct true end-view. Far welding arm hidden. Hose stays narrow along outer edge of this assembly. No display of plate top ellipse, only its side edge; camera dead level. Same side body3-slot vent and4 screws,2 feet, orange stripe, grey background. Do not change other machine proportions. No text.
```

</details>

<details>
<summary>14. view-left.png</summary>

Reference inputs in order: `left-attempt-01.png`, `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`, `view-right.png`.

```text
Edit image1, a rejected LEFT SIDE elevation of fabricator. Image2 is locked FABRICATOR master; image3 mandatory GENERATOR family style; image4 corrected right elevation illustrates how narrow EDGE-ON arm projection should work. Keep ALL body/feet/gantry/console dimensions and pixel positions from image1. Correct ONLY ARM PROJECTION: master arms point inward across WIDTH, not forward along depth. Image1 wrongly rotated turret90degrees. Replace large arm reaching image right with narrow EDGE-ON stack of rectangular sage and sand links directly above shoulder turret, just to right of rear gantry post. Arm is about one-quarter current visual width. Shoulder/elbow/wrist pin bosses face front/back so camera sees only thin silver boss EDGES, no big circular faces. Cyan nozzle points across width away from side camera and appears end-on foreshortened at wrist height above shoulder turret; far yellow gripper mostly occluded. Sage proximal arm, sand distal link as master, same arm heights. Black hose remains curved beside narrow arm. Rest of entire machine stays as image1; plain sage left body, console near FRONT at image RIGHT shown in profile, two feet. Same orthographic LEFT elevation camera, grey background, no text, no extra pieces.
```

</details>

<details>
<summary>15. view-back.png</summary>

Reference inputs in order: `back-attempt-01.png`, `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Edit image1 back elevation of fabricator. Image2 locked FABRICATOR master for exact geometry; image3 mandatory GENERATOR family style. Correct CAMERA to perfectly DEAD-LEVEL PARALLEL ORTHOGRAPHIC rear elevation. Image1 erroneously shows plate/deck tops; remove their top faces from projection. Build plate should appear as only a thin horizontal charcoal bar with a straight cyan top edge, no oval or visible surface. No horizontal roof tops seen. Gantry rail horizontal, feet baseline horizontal. Keep rear console at image RIGHT, gripper at image LEFT, cyan laser at image RIGHT, same original parked arm pose. Preserve all colors and counts and reasonable minimally detailed unseen rear from image1: two plain sage four-bolt rear service panels, orange stripe, four feet projecting into two, no output slot or status light or extra rear lights. Keep exact same machine width/height as image1. No text. This is an ENGINEERING REAR ELEVATION not a slightly elevated3D view.
```

</details>

<details>
<summary>16. arms-attempt-01.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Precise-object-edit of image1, the LOCKED FABRICATOR MASTER. Image2 mandatory shield generator MK1 STYLE reference only. Return image1 again with ONLY BOTH ROBOTIC ARMS moved into mid-craft working pose. The entire body, feet, plate, all seven ring clamps, deck bolts, drawer slot, three-bar light, console and its display, gantry including rail carriage/nozzle, orange stripe, background, camera and lighting MUST stay identical in position/size/appearance. Do not redraw stationary parts differently, do not change framing.
Raise and articulate BOTH arms using their actual existing shoulder turret plus sage proximal link, round elbow, sand distal link, round wrist. Same link lengths thicknesses and pins, same two hoses bending to follow arms, no extra links. Elbows raised high; forearms reaching inward and forward OVER THE BUILD PLATE toward its centre. Left cyan-tipped welding nozzle points diagonally down to centre, right THREE-finger yellow gripper reaches over right half of plate with three separate black-tipped fingers half-open. Tools clearly inside projection of circular plate, do not simply raise arms while leaving tools at sides. Maintain clearance between the two tools. No crafted item, sparks or laser beams. All fixed machine parts absolutely unchanged from master. Same front-right slightly elevated3D view.
```

</details>

<details>
<summary>17. arms-pose.png</summary>

Reference inputs in order: `view-three-quarter.png`, `../shield-generator-2026-10-19/view-three-quarter.png`.

```text
Edit image1 FABRICATOR MASTER. Image2 mandatory generator MK1 style reference. Make a clear MID-CRAFT EXTENDED ARM POSE by changing ONLY both arms and their hoses. Keep every fixed pixel visually unchanged: camera/framing/background, base, gantry, carriage, console, plate7clamps, feet, vents, slot3-bar indicator, orange stripe.
Raise BOTH ELBOWS much higher than in master, close beneath gantry crossbeam level. Both upper sage links rotate upwards near vertical, lifting the silver-pin elbows. Sand forearms rotate down/inwards, reaching over the centre of circular plate. Left nozzle should end above plate centre-left, right THREE-finger gripper end above plate centre-right; both lower tool tips visibly over the plate footprint. Existing link LENGTHS, colours and counts unchanged: one sage proximal link and one sand distal link each, existing shoulder/elbow/wrist joints only. Do not lengthen tool heads, do not enlarge fingers. Black hoses flex upwards without adding fittings. The pose should be visibly higher and farther extended inward than parked master, like two raised elbows arching towards each other. Both tools clear each other. No item, sparks, beams or extra machinery.
```

</details>

