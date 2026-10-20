# MK3 / Exposed core - six reference views

Date: 2026-10-19. Game: 100 Days on the Moon.

## Status and authority

The six requested PNGs and labelled 3x2 sheet are present. The approved master is an exact byte copy of `../lineup-v2/mk3.png`. No master redesign. All intentional project writes for this job are inside this `mk3/` folder; no commit, Studio edit, source edit, or other level-folder edit was performed.

**These generated views are a review set, not a geometrically exact Blender blueprint.** The silhouette footprint check passes the requested approximately 10% tolerance, but the images still contain the differences listed below. They do not yet satisfy "exactly as the images show, not even slightly different" as a single reconstructable solid. Human approval must resolve those differences before a modeller treats every view as equally authoritative. No unseen master part count is presented as proven.

Sources: approved image `../lineup-v2/mk3.png`; family overview `../lineup-v2/lineup.png`; identity and original design prompt `../lineup-v2/notes.md`. These sources establish MK3 as a 14.7-stud exposed crystal, one waist hoop and four-arm low cradle. The output renders are generated concepts, not screenshots of an implemented Roblox model.

## Files and orientation

- `view-three-quarter.png`: approved master, unchanged, 1254 x 1254.
- `view-front.png`: intake and indicator face; indicator on image right, 1254 x 1254.
- `view-back.png`: plain rear panel, 1315 x 1196; no controls/vents added to rear.
- `view-left.png`: physical left side, front at image right, 1254 x 1254.
- `view-right.png`: physical right side, front at image left, 1254 x 1254.
- `view-top.png`: top plan, front at image bottom, 1254 x 1254.
- `sheet.png`: 3840 x 2680, rows [master, front, back] and [left, right, top]. Uses the six complete existing rasters with uniform scaling and letterboxing, never redraws or nonuniformly stretches them. This is a labelled contact sheet, not a common model-space scale drawing.
- `compose-and-measure.ps1`: reproducible System.Drawing composition and silhouette measurement only; no machine geometry is drawn by script.
- `measurements.json`: inclusive pixel bounds, ratios and SHA-256 hashes.
- `notes.md`: this audit, part inventory and every exact generation prompt.

Master SHA-256, checked against original: `B237A43579220E3A16B41C9B74C83EBD13AA8D6A7849AF0B3BC1E8909FFBF095`.

## Numbered master part inventory

"Observed" refers to the approved raster, not hidden 3D geometry. Counts marked inferred remain (verify). Repeated fasteners do not imply a separately approved hidden layout.

1. **Sage service body: 1** low broad clipped-corner/octagonal body, with sloped walls and panel seams. Eight perimeter faces are a geometric interpretation (verify); the rear is unseen.
2. **Charcoal lower plinth: 1**, one broad bottom step with bevelled perimeter.
3. **Sand upper rim: 1 segmented assembly.** Several separate plates are visibly divided by seams. An exact total of individual rim panels cannot be recovered from the master; rear sections are occluded (verify). Do not convert "one rim" into one seamless monolithic plate.
4. **Dark inner deck: 1**, surrounding the crystal seat.
5. **Central structural crystal seat: 1** low octagonal socket/trim. This fixed seat is separate from the floating waist ring and is not a second emitter.
6. **Cyan crystal: 1**, tall prismatic middle with pointed top and bottom. Six sides are specified by the approved family notes and consistent with the visible facets; the whole cross-section is not directly seen in the master.
7. **Floating horizontal waist ring: 1**, charcoal structure with one continuous cyan luminous strip. The master visibly shows cyan across the near outside-facing band and inside at the rear arc.
8. **Ring connector blocks: 3 clearly visible, 4 total inferred (verify)** at cardinal positions. **Ring radial hex bolts: 3 visible, 4 total inferred (verify)**, one per connector. The fourth rear connector/bolt is hidden by the crystal in the master.
9. **Cradle arms: 4 observed**, short angled charcoal/steel members at four quadrants: two broad near arms, two partially hidden far arms. No tall emitter prongs.
10. **Yellow clamp hooks/pads: 4 observed**, one per cradle arm. Each hook is one continuous bent shape, not separate duplicated inner and outer yellow blocks.
11. **Core-frame/cradle arm bolts: at least 4 clearly face-visible** on the two near arms, one upper side pivot and one lower foot bolt each. **8 total intended/inferred (verify)** by repeating that pair on all four arms. The master does not independently expose every rear bolt.
12. **Black hoses: 2 observed**, left and right shoulder loops feeding the far/rear cradle area. **Steel hose collars: 4 observed**, two per hose. **Lower hose sockets: 2**.
13. **Auxiliary pylons: 0. Additional emitters/canisters: 0.** The central crystal and the one hoop are the entire exposed emitter assembly.
14. **Fuel intake: 1**, left of front-face center, dark rectangular recess; **sand canopy/lip: 1**; **charcoal lower sill: 1**.
15. **Yellow intake guard posts: 2**, one each side of intake. **Guard silver bolts: 2**, one visible upper bolt per guard.
16. **Indicator plate: 1**, charcoal rectangle on front to intake's right. **Cyan indicator bars: exactly 3**; **indicator corner fasteners: 4**.
17. **Vent plates: 2 observed**, one on each visible front chamfer. **Slots: exactly 3 per plate, 6 total. Vent corner fasteners: 4 per plate, 8 total**. No evidence for more rear vents, so none were added.
18. **Faded orange stripe: 1 continuous belt**, interrupted/occluded by intake and panel hardware; continuation onto hidden rear is inferred (verify).
19. **Projecting charcoal foot lugs: 3 visible, 4 total inferred (verify)**. **Yellow anchor bolts: 3 visible, 4 total inferred (verify)**, one per foot. The fourth rear corner is hidden in the approved perspective.
20. **Rim/body fasteners and shallow arm marks:** repeated silver rim bolts and restrained shallow rectangular marks are observed. The master does not reveal an exact full-machine count or hidden seam schedule (verify). Generated counts and positions here are not approved dimensions.

## Consistency by view

| View | Visible major parts and counts | Match assessment |
|---|---|---|
| Three-quarter | 1 crystal, 1 waist ring; 3 ring bolts; 4 arms/pads, near-arm bolts clear; 2 hoses/4 collars; intake/2 guards; indicator/3 bars/4 screws; 2 vents/3 slots each; 3 feet/anchors | Exact byte-identical authority. Hidden geometry/counts remain unknown. |
| Front | 1 crystal/ring; 1 face-on ring bolt plus 2 edge profiles; 2 broad foreground arms and 2 partial far arms/pads; 2 hoses; intake/2 guards; 3 indicator bars; both 3-slot vents; 2 foreground foot anchors | Major counts and front-face layout match. Rear pads appear higher rather than cleanly overlapping; camera/proportion/fastener differences below remain. |
| Back | 1 crystal/ring; center radial bolt and edge profiles; 4 partially overlapping arms/pads; 2 hoses connecting near rear arm region; 2 foreground foot anchors; plain four-bolt sage rear panel | Plausible inferred rear with no new functional feature. Rear panel/bolts are inferred, not proven by master. Hose occlusion improved but is not an exact reconstructable turn-around. |
| Left | 1 crystal/ring; 2 near arms with far pad edges; 1 visible hose on image left/back, second occluded; 1 three-slot front chamfer vent on image right; intake profile at right; 2 foreground foot anchors; plain side panel | Mirrors right semantically; indicator remains hidden on correct front-right face. Small unequal curves, vent angles, arm spacing/marks and silhouettes remain. |
| Right | 1 crystal/ring; 2 near arms with far pad edges; 1 visible hose on image right/back; 1 three-slot vent on image left/front; intake profile at left; 2 foreground foot anchors; plain side panel | Same major assemblies; far feet partly peek out. Camera remains slightly raised; side-panel hardware is inferred. |
| Top | 1 six-facet crystal top, 1 nearly circular ring, 4 cardinal blocks/bolt edges, 4 arms/yellow hooks, 2 hoses/4 collars, 4 feet/anchors; two 3-slot vents; intake canopy/2 guard tops; indicator correctly hidden | Best overhead candidate, all intended major counts visible. Ring/core scale, intake offset, collar/bolt/panel details and residual front-edge exposure still differ. |

Palette remains sage, sand, charcoal/steel, yellow, orange and cyan throughout. Light-dependent brightness and gloss vary; no deliberately new material or color. The family silhouette stays an open low reactor cradle; no new pylons, extra rings, bars, hoses or rear controls were accepted.

## Measured footprint check

Measured the solid object silhouette including projecting feet, excluding neutral background and soft shadow. Bounds are inclusive and obtained by `compose-and-measure.ps1`: saturated or dark pixels, with at least five pixels of support per extremal row/column. Visually checked against the six PNGs. Approximate pixel evidence, not a claim of exact physical dimensions or calibrated camera projection. The original perspective master is not used as a flat width/depth measurement.

| View | Pixel bounds (left, top)-(right, bottom) | Subject width x height | Ratio |
|---|---|---:|---:|
| Front | (21,68)-(1232,1148) | 1212 x 1081 | W/H = **1.121184** |
| Back | (43,53)-(1270,1147) | 1228 x 1095 | W/H = **1.121461** |
| Left | (67,52)-(1173,1138) | 1107 x 1087 | D/H = **1.018399** |
| Right | (77,51)-(1179,1137) | 1103 x 1087 | D/H = **1.014719** |
| Top | (64,67)-(1191,1162) | 1128 x 1096 | W/D = **1.029197** |

- Front/left imply W/D = **1.100928**. Compared with top: **6.970%** disagreement.
- Front/right imply W/D = **1.104921**. Compared with top: **7.358%** disagreement.
- Formula: `abs(((front W/H)/(side D/H))/(top W/D)-1) * 100`.
- Left/right ratio disagreement: **0.363%**.
- Front/back width/height agreement is within **0.03%**.
- **Passes the requested approximately 10% silhouette-footprint tolerance. Does not establish exact 3D consistency.**
- First prompts used a provisional square 16.2 x 16.2 footprint with 14.7 height to constrain an otherwise unseen depth. That square size was an inference, not a measured fact from the master; generated elevations instead imply width about 1.10x depth. The delivered top is about 1.03x. Use the measured values above, not the original prompt's dimensional guess, when judging this set.

## Regenerations

Eleven image-tool calls total. Five initial views, then six correction calls. Master was only copied.

- **Front: 1 regeneration, attempt 2 retained.** Corrected the side ring bolts from face-on hexagons to edge profiles; also requested a dead-level camera and proper rear-arm overlap. The bolt correction succeeded; residual camera/overlap issues remain.
- **Back: 1 regeneration, attempt 2 retained.** Initial back placed hoses on the far arms as though still seen from the front. Corrected their visible connection toward the near rear arm region, retained plain rear panel and requested a level camera.
- **Left: 1 regeneration, attempt 2 retained.** First left was broader, with different vent size/location and arm spacing versus right. Used master plus right as geometric reference; final normalized side silhouette differs only 0.363%, though details are not a literal mirror.
- **Right: no regeneration, attempt 1 retained.** Used as the side proportion reference.
- **Top: 3 regenerations, attempt 4 retained.** Attempt 1 was tilted, exposed front indicator and intake, and made the ring elliptical. Attempt 2 hid indicator but still tilted and suggested split/duplicated yellow pads. Attempt 3 achieved a much better true-plan ring/core arrangement but centered intake and added raised fore/aft deck plates and connector marks. Attempt 4 shifted intake left, removed invented plates/connector marks, and made rim bolts more hexagonal. Remaining tilt/offset/proportion differences are listed below.

## Remaining differences and unresolved geometry

This is the complete set of differences I identified visually; it is not a claim that image generation can certify the absence of every subpixel inconsistency.

1. **Projection is still approximate.** Front/back/left/right show some horizontal top surfaces of rim, feet, guards and collars despite dead-level prompts. Far clamp pads remain visibly higher than near pads. They are orthographic-style elevations, not proven zero-elevation orthographic renders. Top is much closer to overhead but retains slight front-edge/guard-bolt exposure and small front/back asymmetry; it is not a mathematically perfect plan.
2. **Footprint discrepancy remains 6.97-7.36%.** Elevations imply W/D about 1.10; top gives 1.029. This passes the requested tolerance but cannot define one exact footprint. Four feet are inferred from three visible master feet; foot bevel/outline and how rear feet peek out differ among elevations and top.
3. **Vertical proportions vary.** Side/back base-and-rim height occupies a slightly greater fraction of total height than front. Ring elevation and axial thickness, crystal shoulder/bottom-point heights, clamp angle/spacing and crystal-to-seat clearance vary slightly. Some renders make the lower point touch the seat more clearly. The six-facet top crystal and the similarly sized front/side crystal outlines are not verified to be projections of one identical hexagonal prism. Top's core/ring relative size also differs somewhat from the apparent master proportion.
4. **Front detail placement is close, not exact.** Intake remains left of center and three-bar indicator remains on its right in front. The final top canopy shifted left but is still closer to center than the front view implies (roughly 4% versus 7% of total width offset). Canopy slope, guard thickness/bolt orientation, sill projection, panel width, indicator spacing/insets and vent-plate angle/slot proportions vary slightly. Slot COUNT stays three per vent and indicator COUNT stays three.
5. **Left/right are semantically mirrored, not pixel-exact or proven solid-consistent.** Hose bend/collar thickness, clamp face marks, small bolt positions, vent skew, canopy side profile and far-foot exposure differ. Their overall normalized depth/height differs only 0.363%.
6. **Hose/back reconstruction remains inferred.** Back regeneration moved hose entries toward near rear arms, but exact attachment points, obscured collars and overlaps cannot be uniquely recovered from the master. Generated back/side plain four-bolt panels, their seams and hidden rear fasteners are plausible additions, not approved master-visible evidence.
7. **Small hardware is not locked.** Rim segmentation and bolt placement/count, arm shallow rectangular marks, clamp bolt orientation/size, hose socket profiles and ring connector thickness differ. The top shows bolts around clamp sides rather than a fully resolved repeat of the master's upper-pivot/lower-foot pair. It cannot prove all eight inferred frame bolts. Some small fasteners read round or octagonal where the master reads hexagonal. Do not model every tiny generated fastener independently.
8. **Waist-ring surface interpretation remains uncertain.** Master shows a front outward cyan band and far inner cyan stripe; top shows a prominent inner/top-visible cyan band. These are compatible with a band wrapping the ring edge, but the exact emitting faces, channel depth and radial bolt axes are not resolved by these images.
9. **Shading/material variation.** Top deck and crystal look darker/more cyan-blue in places; highlights, glow strength, sage brightness, bevel softness and reflections vary. Palette categories remain the same; matching flat shader values cannot be inferred from render RGB alone.
10. **Unknown hidden counts remain unknown.** Rear ring block/bolt and fourth foot/anchor, total rim panel/fastener count and eight total cradle bolts are inferred where occluded. No honest exact master count is possible from the one approved perspective for those items.

## Exact generation prompts and references

Built-in `image_gen.imagegen` used for every generated view; `transparent_background: false` each time. No coded drawing substitutes, no generated composite. Every call includes the unchanged approved master as input image 1.

Master input path:
`C:\Users\sreek\100-days-moon\assets\concepts\shield-generator-2026-10-19\mk3\view-three-quarter.png`.

First five calls used the common prefix below followed by the exact per-view suffix. Correction calls used their complete replacement prompt. Intermediate rejected drafts are not delivered as extra view PNGs. Their provenance and prompts are retained here.

### Shared prefix for first attempts

```text
Use case: precise-object-edit. Create one faithful orthographic reference render of the EXACT approved MK3 Exposed Core Roblox shield generator in input image 1. Input image 1 is the immutable master. Change camera only, never redesign. Simple buildable low-poly bevelled box/plate/cylinder geometry, Roblox Studio Metal/SmoothPlastic/Neon/Glass materials, flat sage green, sand, charcoal steel, yellow safety hardware, faded orange horizontal stripe and crisp cyan core/glow. Neutral flat light grey background, soft Studio light, no text/logos/scenery/particles/haze/grime/lens flare. One object, entire silhouette uncropped, square image with comfortable margins.
LOCKED ASSEMBLY: one low wide octagonal sage service base on one broad charcoal plinth; sand segmented low rim around upper deck; one central exposed vertical six-sided cyan crystal with pointed pyramidal top and bottom, tall prismatic middle; exactly ONE horizontal charcoal waist ring with cyan stripe, generous air gap to crystal. Ring has FOUR cardinal connector blocks each with ONE big radial silver hex bolt: front, rear, left, right; hidden/occluded bolts must not be relocated to face camera. Exactly FOUR short angled charcoal clamp arms with yellow hooked pads, one on each diagonal quadrant around lower crystal; two large silver bolts per arm (one upper side pivot, one lower outer foot), eight in all though not all visible. ZERO pylons or added emitters. Exactly TWO black curved hoses with two steel collars each, on opposite left/right shoulders, connecting rim to rear pair of clamp arms. Exactly FOUR diagonal corner projecting charcoal feet, each ONE yellow hex anchor. Low base front has ONE rectangular deep black intake slightly LEFT of center, a sand awning/lip, charcoal lower sill, TWO yellow upright guard blocks each with ONE silver bolt. ONE charcoal status plate to intake's RIGHT has exactly THREE short cyan horizontal bars stacked vertically and FOUR small silver corner fasteners. Preserve this asymmetry, never center intake and move indicator onto another side. Exactly TWO vent plates, on the front-left and front-right angled corner faces; each has THREE horizontal dark vent slots and FOUR corner screws. Other base faces are plain bolted sage panels with continuous orange stripe; no rear intake, rear indicator or extra vents. Keep existing restrained shallow rectangular marks on arms; no invented greebles.
PROPORTIONS: total physical height H=14.7 units. Overall horizontal footprint including four feet is approximately square W=D=16.2 units, W/H=D/H=1.10. This is a conservative consistent hidden-depth interpretation of master, NOT an invitation to reshape its visible front. Base body excluding feet ~14.2 units wide/deep. Lowest plinth ~0.9 high; sage body/rim rise to about H*0.36. Crystal tip at H, bottom tip at H*0.36, prism upper shoulder at H*0.84; crystal max width ~H*0.29. Ring outside diameter ~H*0.56 at height ~H*0.69, axial thickness ~H*0.05. Clamp yellow tops ~H*0.55. Ring and crystal must retain master proportions and colors.
CAMERA: true parallel orthographic projection; no perspective, no artist's three-quarter view, no tilted horizon, no camera elevation for side elevations. Vertical edges vertical, horizontal ring edge-on and straight in elevations (NO visible ellipse or upper ring surface), tops of horizontal decks not revealed. Occlusion must follow physical camera direction.
```

### front - attempt 1

Image 1: immutable master. Append this suffix to shared prefix above.

```text
REQUESTED VIEW: FRONT elevation. Camera exactly on the front normal at zero elevation, dead level. See the intake and indicator on the large broad front face, indicator on viewer RIGHT. Front two clamp arms are foreground and may occlude the rear two, but do not create extra arms. Same horizontally symmetrical structure except asymmetrical intake/indicator. Footprint silhouette width to total height =1.10 within 5%. Do not show the tops of the feet, rim, intake awning or ring. Flat tracable elevation.
```

### right - attempt 1

Image 1: immutable master. Append this suffix to shared prefix above.

```text
REQUESTED VIEW: RIGHT elevation. Camera dead level along object's RIGHT side normal, ninety degrees clockwise from front. The FRONT of machine is on image LEFT, BACK on image RIGHT. The intake/indicator are on front plane perpendicular to view and largely hidden: ONLY narrow edge-profile of yellow intake guard/awning may project at far LEFT silhouette. No frontal indicator screen on side. Nearest side has ONE black hose curving on shoulder. Opposite hose is occluded, not duplicated on the back. Two nearest clamp arms (front and rear) stand side by side with identical height and scale; far two occluded. Ring is a perfectly straight edge-on horizontal band, one central radial side bolt visible face-on; front/rear connector hex bolts point away left/right and are edge-on at ring endpoints. One continuous ring, not multiple bars. Side width D/H=1.10, same overall height and shared assembly. Do not elevate camera to reveal top deck. Only the front chamfer vent can be visible as a FORESHORTENED narrow plate toward image LEFT with THREE slots; main right face is a plain sage bolted panel, NO side controls. Plain rear chamfer at image RIGHT. No new parts.
```

### back - attempt 1

Image 1: immutable master. Append this suffix to shared prefix above.

```text
REQUESTED VIEW: BACK elevation. Camera exactly on rear normal, dead level, 180 degrees from front. Rear is one plain broad sage bolted panel, continuous orange stripe, simple panel seams; no intake, no yellow intake guards, no indicator bars, no vents on rear or rear chamfers. Keep two hoses at opposite sides; rear two clamp arms in foreground, forward two arms naturally occluded. One ring dead edge-on, only the REAR central radial hex bolt shows its hex face; left/right endpoint bolts are EDGE-ON thin slivers, not three face-on bolts. Keep near rear clamp arms same shape and height as master front pair, each upper pivot/lower foot bolts where physically visible. Exactly four feet; front feet occluded behind rear feet. Overall width/height 1.10. Camera must not see into ring or top of deck.
```

### left - attempt 1

Image 1: immutable master. Append this suffix to shared prefix above.

```text
REQUESTED VIEW: LEFT elevation. Camera dead level along object's LEFT normal. FRONT of machine is on image RIGHT, BACK on image LEFT. This is the geometrical mirror counterpart of a right-side elevation: same silhouette dimensions, same pair of nearest clamp arms, same single visible near-side hose at BACK (image LEFT); opposite hose hidden. Only the edge/profile of the front yellow intake guard and sand hood appears at image RIGHT. The front indicator stays on its original front-right position, fully hidden from left view. Main left panel plain sage with four plain small corner bolts, NO controls or extra vents. Front chamfer at image RIGHT has exactly one three-slot vent plate; rear chamfer image LEFT plain. Ring strictly edge-on, one centered radial bolt facing camera; other endpoint bolts thin edge-on profiles. 1.10 depth-to-height silhouette ratio. No camera elevation or visible horizontal deck tops. Same proportions as master.
```

### top - attempt 1

Image 1: immutable master. Append this suffix to shared prefix above.

```text
REQUESTED VIEW: TOP PLAN, camera EXACTLY VERTICAL DOWN, pure orthographic parallel projection, zero tilt in either axis, axis-aligned. FRONT/intake edge at BOTTOM of image; REAR edge at TOP; object's right is image right. This is NOT an elevated three-quarter illustration: no vertical crystal shaft visible; see ONLY its SIX triangular top facets converging to center apex, hexagonal plan silhouette, no elongated diamond. The ONE horizontal waist ring appears exactly CIRCULAR concentric around crystal (not ellipse), with FOUR connector blocks at 12, 3, 6, 9 o'clock. Their radial hex bolt faces are VERTICAL so overhead shows only narrow bolt-head edges, never hexagons on top of ring blocks. FOUR clamp arms at diagonal quadrants 1:30/4:30/7:30/10:30, their four yellow pads visible just outside crystal; TWO curved black hoses only, one on left shoulder from side rim to REAR-LEFT clamp, one on right shoulder to REAR-RIGHT clamp, no extra front hoses. Octagonal base and sand rim has approximately square plan W/D=1.00, including FOUR feet at four diagonal corners, all visible with ONE yellow hex anchor atop each. Intake awning and TWO yellow guards project from bottom/front slightly to image LEFT of center; slim indicator belongs to front vertical wall to its right and is occluded overhead, NEVER relocate three cyan bars onto deck. TWO three-slot vent plates on sloping FRONT diagonal chamfers can show foreshortened at bottom-left/bottom-right; no rear vents. Rear and side panels simple/plain. Show same master parts and materials, no top-only new decoration. Match relative ring diameter/base width ~0.52, crystal width/ring diameter~0.50. Footprint width/depth exactly 1.00 +/-3%. Full machine centered with 8% margin, neutral grey.
```

### top - attempt 2

Image 1: immutable master. Image 2: top attempt 1 (failed tilted view). Full prompt below.

```text
Precise object camera edit. Image 1 is the immutable approved MK3 master. Image 2 is a FAILED top attempt, provided only to show the error to correct. Produce one TOP ORTHOGRAPHIC PLAN image of exactly the master, NOT a three-quarter or tilted perspective. Camera optical axis points vertically DOWN, perpendicular to flat horizontal ground. All parallel horizontal planes project at identical scale. DO NOT SHOW ANY VERTICAL FRONT WALL, no visible intake opening, NO VISIBLE INDICATOR BARS, no frontal guard bolts. Those all stay on the original front vertical wall and are occluded from true overhead. Front at BOTTOM, rear TOP. Crystal top is a REGULAR HEXAGON with SIX triangular cyan faces whose shared apex projects to EXACT geometric center. Absolutely zero view of crystal vertical prism faces. One waist ring is a PERFECT CIRCLE, not ellipse, centered on crystal. Four cardinal connector blocks on ring, radial bolts edge-on. Four and only four diagonal clamp arms and four yellow clamp pads, one each at NW NE SE SW. Do not double each yellow clamp or invent smaller inner pads. Two black hoses with silver collars lie left and right, arching from mid-side rim toward REAR diagonal clamps. One octagonal sage base with sand rim and dark plinth, plan overall width=depth including FOUR diagonal feet, each yellow top bolt. Same proportions as image 1: ring outside diameter half total footprint width, crystal diameter half ring diameter; preserve low-poly clean Roblox Studio metal and neon style, exact sage/sand/charcoal/yellow/cyan/orange palette. Plain hidden rear panels. Front hood visible only as a sand rectangle at BOTTOM slightly left of center, yellow vertical guard tops as two yellow narrow rectangles. Front chamfer vents very foreshortened, exactly THREE slots each if visible. Neutral light-grey background, soft lighting, no text/no overlays/no scenery. Entire subject with 7% margin. This is an engineering reference to trace: strictly DEAD OVERHEAD means no front-facing control or intake imagery; never tilt to make the front features visible. Correct the camera and extra pad ambiguity of image 2 while retaining all image 1 parts.
```

### left - attempt 2

Image 1: immutable master. Image 2: right attempt 1. Full prompt below.

```text
Generate the LEFT orthographic elevation of the approved generator in IMAGE 1. IMAGE 1 is immutable design master. IMAGE 2 is the RIGHT elevation of that same machine and establishes the precise side spacing, silhouette and panel layout: the new left elevation must geometrically mirror IMAGE 2 horizontally while preserving IMAGE 1 materials, part counts and assembly. Camera at zero elevation, parallel projection. FRONT on image RIGHT, back on image LEFT. Mirror the right image's two foreground clamps, one hose, front three-slot vent, four-bolt plain side panel, feet positions, ring height and crystal proportions. Preserve total D/H near 1.02 as in image 2, DO NOT stretch/widen beyond it. There is still ONE cyan crystal, ONE ring with FOUR cardinal radial bolt connector blocks (one face-on center bolt, edge-on endpoint bolts), FOUR clamp arms/yellow pads total, TWO hoses total of which only the near hose at image LEFT is visible, FOUR feet total of which two overlap/occlude the other pair, one three-slot front chamfer vent visible on image RIGHT. Intake projects from image RIGHT in side profile; no front indicator visible because it is on far front-right vertical wall. Rear chamfer image LEFT plain. EXACTLY THREE vent slots; no side control panel. Do not change locations, widen vent, add parts or raise far clamps. Plain gray background and clean low-poly Roblox Studio render. The front/back details should be edge-on and the deck horizontal planes invisible to this dead-level side camera. ONE image, square, no labels.
```

### top - attempt 3

Image 1: immutable master. Full prompt below.

```text
Create a TRUE OVERHEAD ORTHOGRAPHIC PLAN of this exact Roblox generator. CAMERA DIRECTLY ABOVE LOOKING DOWN ITS CYAN CRYSTAL LONG AXIS. No perspective and absolutely NO camera tilt. Engineering plan view of a 3D game asset. The crystal becomes a REGULAR HEXAGON with SIX equilateral triangular top faces, central point at exact image center. It is NOT an upright crystal illustration. Horizontal ring must be a mathematically CIRCULAR hoop around it. The octagonal base must be a symmetric SQUARE footprint with clipped corners, same width and depth. FRONT AT BOTTOM. NO VERTICAL FRONT WALL IS VISIBLE. Do not show intake opening or indicator bars; show only horizontal sand intake canopy at bottom edge slightly left of center. The master reference is authoritative: one exposed cyan core, ONE charcoal cyan-striped ring with four cardinal connector blocks, FOUR dark diagonal clamp arms with FOUR yellow hooks, TWO black hoses on left/right leading toward REAR clamps, one sand rim around low sage base, dark plinth, FOUR projecting diagonal feet each with a yellow bolt. No pylons. No fifth arm. Preserve exactly these parts, scale and material colors from master. Ring diameter half base width, crystal diameter half ring diameter. The yellow hook on each clamp is ONE continuous shape; the ring may occlude part of it. Top-down makes radial bolt faces edge-on. Do not turn bolt hex faces upward. Plain hidden rear rim/panels, no added vents. Front two sloping chamfer plates retain 3 vent slots each. Render like a simple clean Roblox Studio model with flat sage/sand/charcoal/yellow/orange/cyan colors, no realistic textures or grime. Neutral flat grey background. Full object fits square canvas. Most critical: CAMERA EXACTLY 90 DEGREES ABOVE GROUND, ring circle not ellipse, no visible front wall or crystal side wall. This view is a floorplan, not a bird's-eye angled view.
```

### front - attempt 2

Image 1: immutable master. Image 2: front attempt 1. Full prompt below.

```text
Image 1 is the APPROVED MK3 master, immutable design. Image 2 is its front reference draft. Refine image 2 into a strict dead-level FRONT ORTHOGRAPHIC ELEVATION of image 1, keeping every part, detail, color and proportion. This is a camera and bolt-orientation correction, never redesign. True parallel projection, no top deck planes or tops of feet visible. ONE horizontal waist ring must be entirely edge-on. Ring has four radial bolt connector blocks: front block center shows ONE face-on silver hex bolt; side bolts at image left/right ends point horizontally sideways, so show only thin rectangular EDGE PROFILES, not hex faces. Keep central crystal shape, four diagonal cradle arms and four yellow clamp pads (rear pair occluded behind front pair at same physical height), TWO hoses at left/right, ZERO pylons, four feet. All corresponding front/rear clamps are the same physical elevation; do not raise the rear pair to show them. Front intake stays slightly LEFT of center, exactly two yellow guard posts with one bolt each; exactly three cyan indicator bars on charcoal plate to its RIGHT with four corner screws. Exactly three vent slots per front-chamfer vent. Orange stripe continuous. Clean simple low-poly Roblox Studio Metal/SmoothPlastic/Neon appearance on plain grey. Overall outer width/total height about 1.10, no giant feet. Full object in square canvas. Image 2 is near-correct: preserve it and correct dead-level camera and edge-on side bolts. No labels/text.
```

### back - attempt 2

Image 1: immutable master. Image 2: back attempt 1. Full prompt below.

```text
Produce a corrected DEAD-LEVEL ORTHOGRAPHIC BACK ELEVATION of the approved MK3. Image 1 is immutable approved master. Image 2 is preliminary back view; fix its incorrect hose occlusion and high camera while retaining the same machine. The master has two hoses connecting to the REAR-left and REAR-right cradle arms. From this BACK view those two hose connections are on the NEAR pair of arms, NOT on the distant arms as image 2 accidentally shows. Two near/rear charcoal arms with yellow hooked pads should partly overlap the hoses, with hoses entering their outward sides at shoulder height. The two front arms sit behind at identical height and are mostly occluded. Do NOT add arms or hoses: four arms/yellow pads total and two hoses total. All four arms are same type with one silver upper pivot bolt and one lower foot bolt. ONE tall cyan six-sided double-pointed crystal, ONE edge-on horizontal charcoal/cyan ring (center rear radial hex bolt faces camera, left/right endpoint bolts edge-on). Plain sage rear service panel has four small corner bolts, continuous orange stripe; no intake, indicator, vent slots or yellow intake guards on rear. Sand upper rim and charcoal plinth, four corner feet only. Camera has zero elevation; no visible tops of feet or deck, no visible ring ellipse. Keep master dimensions, colors, ring/crystal proportion. Overall W/H ~1.10. Neutral gray background, soft Studio lighting, clean simple buildable Roblox low-poly bevelled pieces, no textures, no text. Match the hidden rear simply, do not invent extra hardware.
```

### top - attempt 4

Image 1: immutable master. Image 2: top attempt 3. Full prompt below.

```text
Precise targeted correction of TOP PLAN. IMAGE 1 is approved master, immutable. IMAGE 2 is the current top view and is almost correct in camera. KEEP image 2's orthographic directly-overhead camera, circular ring, regular hexagonal cyan top with six facets, four diagonal clamp arms, four yellow hooks, two hoses toward rear, four feet, palette, octagonal base, dimensions and lighting. Make only these reference-consistency corrections: (1) The front sand intake canopy and its two yellow guards are LEFT OF CENTER in master (as viewed from front). Here FRONT is BOTTOM of top plan, so translate the complete front intake canopy/guards assembly about 7% of total base width to IMAGE LEFT. Do not center it, and do not add any visible indicator; indicator remains on vertical front face, hidden from overhead. (2) Remove the invented large raised charcoal trapezoid plates at 12 and 6 o'clock between ring and rim: make those areas continuous plain flat dark deck with only the master's low central crystal seat outline. (3) Ring's four dark connector blocks have PLAIN top surfaces, no new bracket-shaped decorative marks. Radial bolt heads remain at their outer edges. (4) Sand rim fasteners are small SILVER HEX BOLTS, not circular discs. Preserve restrained geometry and no new hardware. Retain four clamp arms, four cardinal ring connector blocks, exactly ONE ring, exactly TWO hoses, exactly FOUR feet. Preserve three vent slots in each of TWO front-chamfer vents. Keep the right/left hoses mirrored and same thickness. NEVER reveal front intake opening or indicator bars, NEVER tilt the overhead camera or stretch circle to ellipse. Clean buildable Roblox Studio low-poly asset on plain grey background. NO text.
```

