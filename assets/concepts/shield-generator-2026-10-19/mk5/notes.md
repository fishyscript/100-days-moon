# MK5 Aegis Spire reference views — 2026-10-19

## Status and authority

**Review draft; NOT an exact, geometrically consistent construction drawing.** All requested images exist. The footprint check passes the requested approximately 10% tolerance, but this does not prove agreement of internal geometry. The remaining differences below prevent a truthful claim that a modeller can build every image exactly as shown.

The authority is [../lineup-v2/mk5.png](../lineup-v2/mk5.png). [view-three-quarter.png](view-three-quarter.png) is a byte-identical copy, SHA-256 **72416817543650B660BA6F7FC178399EDE687E5A61A6CF7089784D096D09DC7E**. Family identity, four pylons, three orbit rings and nominal dimensions come from [../lineup-v2/notes.md](../lineup-v2/notes.md). Hidden faces are not established by that single master.

The five new views used the built-in image generation tool, always with the copied master as image 1. Later attempts also received a draft as specified below. These are AI-generated Roblox-style concept renders, not screenshots of an existing Studio model or renders of one shared 3D mesh. No machine geometry was drawn in code.

## Files and orientation

- [view-three-quarter.png](view-three-quarter.png): copied front-right master, slightly above.
- [view-front.png](view-front.png): intake and indicator face.
- [view-back.png](view-back.png): opposite face, plain bolted service panel.
- [view-left.png](view-left.png): front at image right.
- [view-right.png](view-right.png): front at image left.
- [view-top.png](view-top.png): front at image bottom.
- [sheet.png](sheet.png): labelled 3-column × 2-row grid, **3850 × 2702**. Master/front/back, then left/right/top.
- Every individual PNG is **1254 × 1254**.
- [compose-and-measure.ps1](compose-and-measure.ps1) pastes PNGs at native size, drawing only external labels/background. No rescaling, stretching or retouching.
- [measurements.json](measurements.json) records bounds, ratios and hashes.
- [generation-record.json](generation-record.json) records every prompt, input lineage, generated file and selected attempt.

## Numbered part list of the master

Visible counts are distinguished from inferred totals. A single perspective raster cannot certify hidden fasteners or back-side plates.

1. **Platform: 1 assembly, 2 stepped charcoal tiers.** Clipped-square/octagonal outline. A near-square footprint is the working interpretation; exact W:D cannot be recovered from perspective.
2. **Lower service housing: 1 sage assembly**, faceted shoulders, **1 continuous faded-orange lower stripe**.
3. **Central spire: 1 tapered charcoal tower.** Full radial facet/panel count is not established.
4. **Floating crown: 1 elongated faceted cyan diamond**, without a cage or stem.
5. **Orbit rings: 3**: largest lower horizontal hoop, medium inclined hoop, smallest upper inclined hoop. Charcoal structural segments and cyan inner trim. Exact segment/joiner totals are obscured and not certified.
6. **Corner pylons: 4**, three clearly readable and far-left partly hidden. **4 dark caps / 4 cyan emitter bands**, one each per pylon, with sage/charcoal armor and orange bands.
7. **Anchor feet: 4 visibly identifiable yellow-bolted feet**, **1 yellow bolt each**. Their exact corner correspondence and whether further feet are hidden are ambiguous. Generated views assume **4 physical feet**, one per corner: an inference.
8. **Hoses: 2 black hoses**, **4 visible steel ferrules**, two per hose, with dark end fittings.
9. **Freestanding cradle/emitter arms: 0.** Instead: **2 visible tall sand outer braces**, **2 shorter sand front armor plates**, **2 narrow sand backing strips**, **2 visible sage cyan-inset rails**. Hidden radial armor counts unconfirmed.
10. **Visible main spire/core-support frame bolts: 7**: **1 large hex bolt** beneath central cyan strip; **2 top bolts** on tall sand braces; **4 bolts** on the two short lower sand plates. **0 floating-crystal bolts / 0 crystal cage.** Excludes service, pylon, hose and anchor hardware. Hidden frame bolts unknown.
11. **Cyan tower channels: 5 visible elongated channels**: central long channel, two upper flanking channels, two lower sage-rail channels. Back-side count not established.
12. **Tip collar: 1**, with **2 visible upright tabs** and **3 visible small cyan windows**. Full hidden window/tab count not established.
13. **Fuel intake: 1 rectangular opening**, **1 sand hood/lip**, **1 dark sill**, **2 yellow guards**, **2 visible guard bolts**.
14. **Status indicator: 1 panel**, immediately right of intake in front view, **3 cyan bars**, **4 corner screws**.
15. **Vent surfaces: 3**: left bevel **3 slots / 4 corner bolts**; right sloped face **4 slots / 4 corner bolts**; front-center shoulder **2 slots / no separate visible corner screws**. **9 visible slots total**. No rear vent justified.
16. **Pylon/miscellaneous housing bolts:** partly occluded; full-machine total cannot be reliably recovered. This is not a complete fastener schedule.

## Consistency table

“Partial” means identified major features agree, but exact reproduction is not certified.

| View | Visible parts / occlusion | Match |
|---|---|---|
| Three-quarter | Original tower, diamond, 3 rings, 4 pylons including partial rear pylon, 2 hoses, intake, 3-bar panel, 3/4/2 vents, 4 visible feet | **Exact byte copy.** Original tight/ambiguous core clearance unchanged. |
| Front | 3 rings; diamond; 2 hoses; 2 near pylons/feet; intake/2 guards; indicator 3 bars/4 screws; vents 3-left/4-right/2-center; 7 main frame bolts | **Partial.** Key counts and indicator side correct. Crown/pylon proportions, collar, camera cues and inferred foot mapping differ. |
| Back | 3 rings; diamond; 2 hoses; 2 near pylons/feet; plain rear panel/4 bolts; no intake/display/vents | **Partial / inferred rear.** Simple back; upper armor/channels not specified by master. Normalized width 3.7% narrower than front. |
| Left | 3 rings; diamond; 1 hose; 2 pylons/feet; side vent 3 slots/4 bolts; intake edge at right; no indicator | **Partial.** Silhouette matches right; cyan-rail count corrected to mirror right. Fine armor, fasteners, hose projection and ring planes approximate. |
| Right | 3 rings; diamond; 1 hose; 2 pylons/feet; side vent 4 slots/4 bolts; intake edge at left; no indicator | **Partial.** Side vent/intake direction correct. Radial armor, hose curve/front edge exposure and projection approximate. |
| Top | 3 nested rings; compact crown cross-section; 4 pylons/feet; 2 hoses; 3/4/2 vents; intake hood/guards; indicator hidden | **Partial.** Key counts and footprint threshold pass. Ring geometry/segments, axis position, caps, panel/bolt mapping and residual vertical faces differ. |

Left/right silhouette bounds are identical; front direction reverses; asymmetric 3-slot left versus 4-slot right remains. Ring slants reverse between opposing views. This is a visual check, not proof of one shared 3D ring-plane solution.

## Measured footprint check

Actual delivered PNGs, including feet, excluding most neutral floor shadow. Pixel classification: chroma > 35 OR RGB sum < 384; row/column requires at least 3 matching pixels. Approximate boundary uncertainty ±4 px. Height includes floating diamond.

| View | Inclusive pixel bounds | Span | Ratio |
|---|---|---|---:|
| Front | x14–1238, y28–1168 | W1225 / H1141 | **W/H 1.073620** |
| Left | x11–1241, y28–1177 | D1231 / H1150 | **D/H 1.070435** |
| Right | x11–1241, y28–1177 | D1231 / H1150 | **D/H 1.070435** |
| Top | x57–1196, y81–1159 | W1140 / D1079 | **W/D 1.056534** |
| Back | x29–1223, y24–1179 | W1195 / H1156 | **W/H 1.033737** |

Front/side imply **W/D 1.002975**. Relative disagreement with top is **5.069%**, either side: abs((front W/H ÷ side D/H) ÷ top W/D − 1). **Passes approximately 10% footprint threshold.** Top remains about 5.7% wider than deep; elevations imply approximately square.

Initial right was roughly 0.94 D/H, exceeding 10% discrepancy against front; regeneration widened its base. No script stretched images to force agreement.

## Regenerations

**18 generation calls: 5 initial views + 13 regeneration attempts.** Master copied.

| View | Regenerations | Selected attempt | Why |
|---|---:|---:|---|
| Master | 0 | source | Immutable approved image. |
| Front | **3** | 4 | Camera cues; right vent 3→4 slots; remove two extra interior feet for four-corner interpretation. |
| Back | **0** | 1 | Plain bolted rear retained, inferred geometry flagged. |
| Right | **2** | 3 | Yaw/elevation exposed far pylons/front; depth too narrow; widen base without stretching tower. |
| Left | **2** | 3 | Extra cyan rail; next edit removed too much; restore one intended inner rail. |
| Top | **6** | **6** | Oblique camera, invented/moved vents, oversized/off-center rings, pylon caps, ring diameter relationships. Attempt 7 did not improve smallest ring and was rejected. |

## Remaining observed differences and unresolved specifications

These are not silently approved changes.

1. **Projection:** elevations retain some top/ledge/cap visibility and side front-edge exposure despite level-camera prompts. Top retains some vertical face depth. Generated views are not guaranteed mathematical orthographic renders.
2. **Footprint:** top W:D1.0565 versus elevation-implied1.0030; back normalized width about3.7% narrower than front. Master 3D footprint cannot be proven from one perspective.
3. **Proportions:** diamond occupies roughly26–27% of generated elevation height versus about24% in master. Upper ring spans, shoulder heights, pylon proportions, intake/guards, armor taper and top crown cross-section are not exact.
4. **Clearance:** copied master keeps near-contact appearance. New elevations show slightly differing small separations. Directly overhead hides vertical clearance, so top cannot show/prove the gap. Offsetting crystal to expose it would change design.
5. **Rings:** count3 everywhere, but inclination/ellipse geometry is not verified across cameras. Segment/joiner counts and locations drift. Top smallest ring remains undersized relative to outer ring despite corrections. Top axis sits approximately45–50px toward back of footprint center, around4–5% of depth.
6. **Collar/pylons:** lower ring obscures/simplifies collar; master's3 visible collar windows are not reproduced as the same arrangement. Tip-tab shape/height differs. Top pylon emitters read as broad top-facing cyan rims rather than only the master's side band. Caps, armor and pylon bolts differ.
7. **Armor/hoses/fasteners:** side radial plates/rails are inferred. Left/right broadly mirror, but bevels, rail lengths, bolt centers and hex/round shapes vary. Side hoses appear almost straight; their curves/fittings are not verified against one 3D path. Top hood/guards expose more depth than a pure plan.
8. **Top small details:** 3/4/2 vent counts correct but panel positions/orientations approximate. Center2-slot panel gains screws absent in master; master's large central tower bolt lacks a matching top mapping. Rear top panels/bolts are simple inventions. Four radial cyan rail faces appear overhead; full arrangement inferred.
9. **Feet/rear:** master's4 visible anchors do not establish full3D pattern. Set chooses4 corner anchors with2 hidden per elevation. Rear4-bolt panel and repeated upper armor/channels are plausible closures, not approved visible details.
10. **Appearance:** minor sage/sand/charcoal hue, cyan intensity, highlights, gray background and shadow variation; top darker. No new palette, logos, text, grime, haze or particles.

No claim is made that hidden detail was exhaustively recovered. Exact agreement would require a shared 3D blockout and orthographic renders plus decisions on ambiguous hidden features; this job generated image references only.

## Scope and verification

All deliberate project writes confined to this new mk5/ folder. No commit, code/Studio edit or other-level/lineup-file changes. Built-in image generation also wrote its unavoidable default cache outside the repo; selected images were copied here.

Master hash equality passed. Six PNGs inspected, labelled sheet inspected. Sheet pastes native rasters unchanged. The geometric limitations above remain.

Rebuild sheet and measurements: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\compose-and-measure.ps1

## Exact prompts used

All calls: transparent_background=false. Image1 always view-three-quarter.png. Supplemental references identify earlier generations in generation-record.json. Verbatim prompts follow, including provisional assumptions later corrected.

### front — attempt 1

References: view-three-quarter.png.

```text
Use case: precise-object-edit. Make ONE orthographic asset reference view of the EXACT SAME MK5 Aegis Spire machine in image 1, the approved immutable master. This is a camera rotation of one existing object, not a redesign. Roblox Studio asset render, low poly bevelled metal plates, flat sage green/sand/charcoal/steel, yellow hardware, faded orange stripes, cyan Neon, soft neutral lighting, uniform light gray background. No text, logos, dimensions, scenery, haze, grime or particles. Square image, entire object and all feet inside frame with margins.
LOCKED MASTER PARTS: one broad two-step clipped-square/octagonal charcoal platform, essentially equal width and depth; four short square corner pylons total with charcoal caps and ONE cyan horizontal emitter band each; FOUR low projecting yellow-bolted anchor feet; one central tapering charcoal spire with long cyan inset channels and sand/sage lower armor; one elongated vertical faceted cyan diamond floating over the small notched spire tip; EXACTLY THREE separate thin segmented charcoal orbit rings with cyan inner edges: small upper inclined ring, medium inclined middle ring, largest horizontal low ring around the upper spire collar. Preserve the rings' actual orientation in world space while rotating camera. Rings never intersect each other. Two short metal tabs at the top collar, no crystal cage, no extra arms/prongs. Exactly TWO thick black side hoses with steel ferrules, one per left/right side of the lower tower. One front rectangular dark fuel intake with sand hood and sill, exactly TWO yellow vertical guard blocks. One small dark rectangular indicator to the VIEWER'S RIGHT of intake when looking at front, with exactly THREE cyan horizontal bars and FOUR corner screws. Orange stripe circles lower sage housing and pylons. Front center shoulder has exactly TWO horizontal black vents; side sloped shoulder vent panels have exactly FOUR black slots with four corner bolts. Keep all bolts/armor boundaries from the master: one large hex bolt below central long cyan tower strip, two sand lower flank armor plates with two bolts each, outer tall sand braces with one visible top bolt each. Hidden back stays simple bolted panels, no new intake, display, vents, hoses or accessories.
PROPORTIONS: target outer base width and depth each about 1.08 times overall height from sole to crystal tip (26:24.1), footprint W:D = 1.00. The master is the design authority. Preserve vertical placement and relative scale of every tier: tall spire, short pylons, large diamond, progressively smaller upper rings. Maintain a CLEAR SMALL NEUTRAL BACKGROUND AIR GAP between crystal lower tip and the top collar in elevation views. Do not attach the diamond or add a stem.
REQUESTED CAMERA: FRONT orthographic elevation, looking dead level straight at the fuel intake, zero yaw, zero pitch, zero roll, no perspective, no top surfaces visible on base, symmetric platform silhouette. Intake centered in the front face, indicator immediately to its right as in master. Side hoses symmetrically flank tower, front two pylons visible while rear pylons/feet occlude directly behind them. Correct foreshortening of rings, largest horizontal ring seen EDGE-ON as a thin horizontal band, upper two rings keep master slant. Never fake an elevated three-quarter camera. Put crystal tip near y=140 and foot soles near y=1400 in a 1536-square canvas; object physical width should be about 1360 px.
```

### front — attempt 2

References: view-three-quarter.png; generation front-1.

```text
Use case: precise-object-edit. Image 1 is the immutable approved MK5 Aegis Spire master, image 2 is its FRONT elevation draft needing camera/detail corrections. Return ONE full-object FRONT ORTHOGRAPHIC ELEVATION on uniform light gray, no writing. The camera must be absolutely dead level, zero pitch/yaw, parallel rays. Render it like a CAD front elevation with Roblox Studio materials. No base/pylon cap top faces may be visible. Do not copy master camera elevation.
Keep image 2's overall width/height 1.08, height of every section, 3 ring sizes and 4 pylons/4 feet total. Keep image 1's exact shapes and materials. Exactly three orbit rings: largest perfectly horizontal and seen edge-on, two smaller inclined rings above surrounding the diamond. Clear tiny air gap under diamond. Keep two existing hoses, two sand lower front plates with two bolts each, one large hex bolt on central tower panel; one centered fuel intake with two yellow guards and exactly one three-bar cyan indicator immediately to viewer RIGHT. IMPORTANT vent counts: the left sloped front-corner panel has THREE slots, the right sloped front-corner panel has FOUR slots, front center shoulder TWO slots. No new features or lost parts. Make footer cross-section straight, top ledges occluded by dead-level camera. Equal full width and depth physical footprint. Full object fits canvas. Preserve palette, flat low-poly Metal/SmoothPlastic/Neon render.
```

### front — attempt 3

References: view-three-quarter.png; generation front-2.

```text
Use case: precise-object-edit. Image1 approved master, image2 is front view to edit. Preserve image2 pixel composition, colors, shapes and entire camera. ONLY change the black vent slots on the sloped green panel at image RIGHT between right hose and right pylon (panel roughly x865..987,y807..930). It currently has THREE horizontal black vent slots. It MUST have FOUR horizontal black vent slots, matching the master right panel. Insert one additional matching slot, evenly space all FOUR within same panel. Leave left panel THREE slots, center TWO slots. No other change. Do not alter the three status bars or ring count or any other geometry. Single complete front render, no text, gray background.
```

### front — attempt 4 (DELIVERED)

References: view-three-quarter.png; generation front-3.

```text
Use case precise-object-edit. Image1 approved MK5 master; image2 current FRONT orthographic elevation. Correct image2 to have TWO VISIBLE ANCHOR FEET, the ones at far LEFT and far RIGHT beside the two visible front pylons. There are four feet physically, one at each corner, but rear pair occlude directly behind the front pair in this view. Remove the TWO EXTRA INNER front-edge yellow-bolted feet near x290,y1100 and x965,y1100 and replace their footprint with continuous plain charcoal step matching surrounding plinth. Keep OUTERMOST left and right feet with their yellow bolts. Do not change outer silhouette width or height. Preserve EVERY OTHER detail, particularly left vent3slots, right vent4slots, center2slots, display3bars, two hoses, three rings and crystalgap. Front orthographic deadlevel, neutral gray, no text. Keep image1 as authority for shape/materials.
```

### back — attempt 1 (DELIVERED)

References: view-three-quarter.png.

```text
Use case: precise-object-edit. Make ONE orthographic asset reference view of the EXACT SAME MK5 Aegis Spire machine in image 1, the approved immutable master. This is a camera rotation of one existing object, not a redesign. Roblox Studio asset render, low poly bevelled metal plates, flat sage green/sand/charcoal/steel, yellow hardware, faded orange stripes, cyan Neon, soft neutral lighting, uniform light gray background. No text, logos, dimensions, scenery, haze, grime or particles. Square image, entire object and all feet inside frame with margins.
LOCKED MASTER PARTS: one broad two-step clipped-square/octagonal charcoal platform, essentially equal width and depth; four short square corner pylons total with charcoal caps and ONE cyan horizontal emitter band each; FOUR low projecting yellow-bolted anchor feet; one central tapering charcoal spire with long cyan inset channels and sand/sage lower armor; one elongated vertical faceted cyan diamond floating over the small notched spire tip; EXACTLY THREE separate thin segmented charcoal orbit rings with cyan inner edges: small upper inclined ring, medium inclined middle ring, largest horizontal low ring around the upper spire collar. Preserve the rings' actual orientation in world space while rotating camera. Rings never intersect each other. Two short metal tabs at the top collar, no crystal cage, no extra arms/prongs. Exactly TWO thick black side hoses with steel ferrules, one per left/right side of the lower tower. One front rectangular dark fuel intake with sand hood and sill, exactly TWO yellow vertical guard blocks. One small dark rectangular indicator to the VIEWER'S RIGHT of intake when looking at front, with exactly THREE cyan horizontal bars and FOUR corner screws. Orange stripe circles lower sage housing and pylons. Front center shoulder has exactly TWO horizontal black vents; side sloped shoulder vent panels have exactly FOUR black slots with four corner bolts. Keep all bolts/armor boundaries from the master: one large hex bolt below central long cyan tower strip, two sand lower flank armor plates with two bolts each, outer tall sand braces with one visible top bolt each. Hidden back stays simple bolted panels, no new intake, display, vents, hoses or accessories.
PROPORTIONS: target outer base width and depth each about 1.08 times overall height from sole to crystal tip (26:24.1), footprint W:D = 1.00. The master is the design authority. Preserve vertical placement and relative scale of every tier: tall spire, short pylons, large diamond, progressively smaller upper rings. Maintain a CLEAR SMALL NEUTRAL BACKGROUND AIR GAP between crystal lower tip and the top collar in elevation views. Do not attach the diamond or add a stem.
REQUESTED CAMERA: BACK orthographic elevation, rotate camera 180 degrees from the front to look straight at the rear, zero yaw offset, dead level, zero pitch and roll, no perspective. No top surfaces visible on platform or pylons. Front intake and indicator on far side completely OCCLUDED; do not duplicate them on the rear. Back is a simple sage bolted service panel with orange stripe, no extra controls or gratings. Keep lower sand armor, tower cyan channels, existing pair of side hoses; preserve original geometry. Front ring tilts reverse in this back projection. Largest horizontal ring is EDGE-ON, a thin straight horizontal band. Square 1536 canvas, same vertical framing and W:H=1.08 silhouette as front. Rear two pylons fully visible, front two hidden directly behind them.
```

### left — attempt 1

References: view-three-quarter.png; generation right-3.

```text
Use case: precise-object-edit. Image1 is the immutable approved MK5 master. Image2 is its established RIGHT orthographic elevation. Produce the LEFT orthographic elevation of the same machine: spatially mirror image2's body composition exactly so front intake edge moves from LEFT to RIGHT. Same camera dead-level, same full silhouette depth1140-to-height? Specifically preserve outer depth/fullheight ratio1.075 of image2. Two near corner pylons visible, two far pylons directly behind occluded. One hose centered on near side, other hidden. Three rings, one cyan diamond, same clear gap, same heights, same foot/step/armor placement, no new parts. Ring tilts reverse horizontally as viewpoint reverses to opposite side. Deliberate asymmetric difference from right: on this LEFT side the sloped hose-base vent panel has exactly THREE horizontal slots as seen in master, NOT four. Front-only three-bar indicator stays hidden on far front-right face, do not add one. Only thin edge of yellow intake guard and sand hood at image RIGHT. All other geometry mirror-consistent with image2. Use same simple lowpoly Roblox Metal/SmoothPlastic/Neon, gray background, no text.
```

### left — attempt 2

References: view-three-quarter.png; generation right-3; generation left-1.

```text
Use case precise-object-edit. Image1 approved MK5 master; image2 RIGHT elevation reference; image3 LEFT elevation to correct. Edit image3 only. Remove the EXTRA OUTERMOST cyan strip and its narrow sage housing at viewer LEFT of tower (approximatelyx414..465,y590..720). The opposite surface in image2 is plain charcoal/sand; image3 must be its geometrical horizontal mirror. Keep the two main lower sage/cyan rails and the outermost cyan rail at viewer RIGHT. Preserve everything else: THREE slots in left-side vent, one visible hose, two visible pylons, intake guard at right,3rings,diamondgap,footprint,camera,colors. Do not change ring orientations, which already reverse correctly. Same full render, no writing.
```

### left — attempt 3 (DELIVERED)

References: view-three-quarter.png; generation right-3; generation left-2.

```text
Use case precise-object-edit. Image1 is master, image2 RIGHT elevation for mirror comparison, image3 LEFT elevation to edit. In image3 restore ONE green-and-cyan rail on the wide plain dark plate just LEFT of the hose at x490..550, y590..740. This should mirror image2's green cyan rail just RIGHT of the hose. Make that one plate sage green with one bright inset cyan strip. Keep the further OUTERMOST left sand/charcoal brace without cyan. End result has THREE lower sage/cyan rails visible: one left of hose, two right of hose. Do not change anything else. Keep3ventslots,3rings,clearcoregap,2visiblepylons,frontguardatrighthandedge. Single full LEFT elevation ongray, no text.
```

### right — attempt 1

References: view-three-quarter.png.

```text
Use case: precise-object-edit. Make ONE orthographic asset reference view of the EXACT SAME MK5 Aegis Spire machine in image 1, the approved immutable master. This is a camera rotation of one existing object, not a redesign. Roblox Studio asset render, low poly bevelled metal plates, flat sage green/sand/charcoal/steel, yellow hardware, faded orange stripes, cyan Neon, soft neutral lighting, uniform light gray background. No text, logos, dimensions, scenery, haze, grime or particles. Square image, entire object and all feet inside frame with margins.
LOCKED MASTER PARTS: one broad two-step clipped-square/octagonal charcoal platform, essentially equal width and depth; four short square corner pylons total with charcoal caps and ONE cyan horizontal emitter band each; FOUR low projecting yellow-bolted anchor feet; one central tapering charcoal spire with long cyan inset channels and sand/sage lower armor; one elongated vertical faceted cyan diamond floating over the small notched spire tip; EXACTLY THREE separate thin segmented charcoal orbit rings with cyan inner edges: small upper inclined ring, medium inclined middle ring, largest horizontal low ring around the upper spire collar. Preserve the rings' actual orientation in world space while rotating camera. Rings never intersect each other. Two short metal tabs at the top collar, no crystal cage, no extra arms/prongs. Exactly TWO thick black side hoses with steel ferrules, one per left/right side of the lower tower. One front rectangular dark fuel intake with sand hood and sill, exactly TWO yellow vertical guard blocks. One small dark rectangular indicator to the VIEWER'S RIGHT of intake when looking at front, with exactly THREE cyan horizontal bars and FOUR corner screws. Orange stripe circles lower sage housing and pylons. Front center shoulder has exactly TWO horizontal black vents; side sloped shoulder vent panels have exactly FOUR black slots with four corner bolts. Keep all bolts/armor boundaries from the master: one large hex bolt below central long cyan tower strip, two sand lower flank armor plates with two bolts each, outer tall sand braces with one visible top bolt each. Hidden back stays simple bolted panels, no new intake, display, vents, hoses or accessories.
PROPORTIONS: target outer base width and depth each about 1.08 times overall height from sole to crystal tip (26:24.1), footprint W:D = 1.00. The master is the design authority. Preserve vertical placement and relative scale of every tier: tall spire, short pylons, large diamond, progressively smaller upper rings. Maintain a CLEAR SMALL NEUTRAL BACKGROUND AIR GAP between crystal lower tip and the top collar in elevation views. Do not attach the diamond or add a stem.
REQUESTED CAMERA: RIGHT orthographic elevation from the object's right side. Front is at image LEFT and back at image RIGHT. Dead level, precisely 90 degrees around from front, zero pitch/roll, no perspective; no top surfaces of base. Do not move the front intake or three-bar indicator onto the side: only edge of protruding yellow intake guard/sand hood near the LEFT edge may show. One existing black hose on this near side must be visible, opposite hose occluded. Near side has the exact FOUR-slot sloped vent panel shown on the master's right face, four panel corner bolts, sage lower armor with orange stripe. Rear hidden surfaces plain bolted panels. Pylons at front/rear corners, far pylons behind. Preserve three ring sizes/angles in world coordinates (do NOT just reuse front projected ring tilts). Lower horizontal ring edge-on. Base depth is 1.00 times width and 1.08 times entire object height; 1536-square framing.
```

### right — attempt 2

References: view-three-quarter.png; generation right-1.

```text
Use case: precise-object-edit. Image 1: immutable approved master of MK5 Aegis Spire. Image 2: rejected RIGHT draft. Make a corrected RIGHT ORTHOGRAPHIC ELEVATION from the exact 90-degree right-side direction, no yaw error, camera DEAD LEVEL zero pitch, parallel projection. Uniform neutral gray background, no words. Same single machine from image 1, no redesign. Image 2 is too narrow and sees front surfaces; correct that.
Physical dimensions are H=24.1, WIDTH=26, DEPTH=26. Target outer depth/full-height=1.08, not the narrower image 2. Center object, all margins visible. Tower/crystal/rings keep identical vertical dimensions to master and image 2. Do not stretch the tower itself.
Front of object is image LEFT; back is RIGHT. Near side four-slot panel centered beneath existing single black hose; exactly FOUR slots, four panel bolts. Left opposite side hose occluded. Far-side pylons must be directly behind near-side pylons and occluded, so only TWO pylons visible. Exactly FOUR pylons exist total. No extra cyan channels invented. Yellow intake guard is only a narrow EDGE at far LEFT; never show intake opening or three-bar display from right-side elevation. Keep sage/sand armor, orange wrap stripe, two charcoal base steps, yellow anchor feet, bevelled flat-color plates.
THREE orbit rings and single cyan diamond unchanged. Lower horizontal ring edge-on, thin horizontal bar. Upper two rings retain physical orientation rotated relative camera, not a cloned front projection. Diamond lower tip separated by visible neutral gray air gap above spire tip. No visible horizontal top faces on platform/pylons. Not three-quarter, no perspective, no elevated camera. Clean Roblox Studio soft lighting.
```

### right — attempt 3 (DELIVERED)

References: view-three-quarter.png; generation right-2.

```text
Use case: precise-object-edit. Image 1 is the immutable approved master, image 2 is the RIGHT-side elevation to correct. Output the same right elevation, camera dead level orthographic, on gray.
Make ONLY these corrections: BROADEN THE BASE AND PYLON SPACING by 12 percent horizontally, preserving full overall height, tower width, diamond size, 3 ring sizes, armor, one hose, four-slot side vent and all vertical coordinates. Target base edge to edge including feet 1220 pixels versus full crystal-tip-to-ground height1140px in this1254square. Current side depth1100px is too narrow. Physical footprint has equal width and depth. Widen lower base footprint around unchanged narrow tower; move both near-side pylons outward, keep same pylon sizes. Front is left. Keep four pylons total, only two near ones visible. Zero yaw and pitch: no horizontal top faces on steps/pylons. Keep intake edge on left and no indicator visible. Maintain clear small gray air gap under diamond. Same exact Roblox Studio materials, no added parts, no text.
```

### top — attempt 1

References: view-three-quarter.png.

```text
Use case: precise-object-edit. Make ONE orthographic asset reference view of the EXACT SAME MK5 Aegis Spire machine in image 1, the approved immutable master. This is a camera rotation of one existing object, not a redesign. Roblox Studio asset render, low poly bevelled metal plates, flat sage green/sand/charcoal/steel, yellow hardware, faded orange stripes, cyan Neon, soft neutral lighting, uniform light gray background. No text, logos, dimensions, scenery, haze, grime or particles. Square image, entire object and all feet inside frame with margins.
LOCKED MASTER PARTS: one broad two-step clipped-square/octagonal charcoal platform, essentially equal width and depth; four short square corner pylons total with charcoal caps and ONE cyan horizontal emitter band each; FOUR low projecting yellow-bolted anchor feet; one central tapering charcoal spire with long cyan inset channels and sand/sage lower armor; one elongated vertical faceted cyan diamond floating over the small notched spire tip; EXACTLY THREE separate thin segmented charcoal orbit rings with cyan inner edges: small upper inclined ring, medium inclined middle ring, largest horizontal low ring around the upper spire collar. Preserve the rings' actual orientation in world space while rotating camera. Rings never intersect each other. Two short metal tabs at the top collar, no crystal cage, no extra arms/prongs. Exactly TWO thick black side hoses with steel ferrules, one per left/right side of the lower tower. One front rectangular dark fuel intake with sand hood and sill, exactly TWO yellow vertical guard blocks. One small dark rectangular indicator to the VIEWER'S RIGHT of intake when looking at front, with exactly THREE cyan horizontal bars and FOUR corner screws. Orange stripe circles lower sage housing and pylons. Front center shoulder has exactly TWO horizontal black vents; side sloped shoulder vent panels have exactly FOUR black slots with four corner bolts. Keep all bolts/armor boundaries from the master: one large hex bolt below central long cyan tower strip, two sand lower flank armor plates with two bolts each, outer tall sand braces with one visible top bolt each. Hidden back stays simple bolted panels, no new intake, display, vents, hoses or accessories.
PROPORTIONS: target outer base width and depth each about 1.08 times overall height from sole to crystal tip (26:24.1), footprint W:D = 1.00. The master is the design authority. Preserve vertical placement and relative scale of every tier: tall spire, short pylons, large diamond, progressively smaller upper rings. Maintain a CLEAR SMALL NEUTRAL BACKGROUND AIR GAP between crystal lower tip and the top collar in elevation views. Do not attach the diamond or add a stem.
REQUESTED CAMERA: TOP orthographic plan, camera exactly vertical looking straight DOWN, zero tilt, no perspective. Front intake at BOTTOM of image, BACK at TOP, object's right at image RIGHT, left at image LEFT. Base footprint equal WIDTH and DEPTH (1.00 aspect), clipped-square octagon with two tiers. All FOUR corner pylons distinct: one at each corner, no fifth pylon. Existing front intake projects only at BOTTOM; indicator remains attached front vertical face right of intake, invisible from overhead rather than copied onto roof. TWO hoses left and right of tower. Exactly THREE concentric-looking but differently TILTED orbit rings in projection: outer largest horizontal ring perfectly circular, medium and small upper rings ovals according to their true inclination, crown faceted cyan diamond projects as compact hexagonal cross-section at CENTER. No diamond drawn standing vertically in a top view. True overhead axial projection necessarily occludes the vertical crystal/collar air gap; preserve geometric separation without moving core off-axis or adding a support. Top of two-step platform and four pylon caps visible, no vertical front/side wall faces or undercuts. No text. Square canvas 1536; complete full silhouette within broad margin.
```

### top — attempt 2

References: view-three-quarter.png; generation top-1.

```text
Use case: precise-object-edit. Image 1 is approved MK5 Aegis Spire authoritative design. Image 2 is a REJECTED supposed top view: it is OBLIQUE and WRONG. Generate a completely corrected TOP ORTHOGRAPHIC PLAN of image 1. Camera exactly 90 degrees vertically DOWN along spire axis, parallel rays, NO perspective, NO pitch tilt. It must look like a plan-view videogame asset, no words, neutral gray background.
CRITICAL GEOMETRIC PROJECTION: square clipped-corner base width=depth, center (627,627) on a 1254-square canvas. Outer footprint approximately x90..1164,y90..1164. Front at BOTTOM. All ring CENTERS and diamond center and spire center coincide at (627,627), no vertical offsets in image. The diamond viewed from above is a compact cyan faceted HEXAGON around (627,627), width about 125px; no vertical elongated diamond. Largest horizontal orbit ring is an exact CIRCLE diameter about 440px centered627,627. Medium orbit ring overhead ellipse around 320x300px; upper smaller ring ellipse around240x225px. THREE nested rings only, same segmented charcoal/cyan edges as master. These are different elevations but overhead aligns their centers; NOT three displaced or steeply inclined ovals.
Four square corner pylons and cyan band/caps, two stepped clipped-square charcoal plinth tiers. Top/slope surfaces of sage/sand lower armor, cyan inset tower channels may foreshorten naturally; do NOT expose tall vertical tower side panels to camera. Two black hoses left/right, four yellow anchor-bolt feet. Front intake only appears as sand TOP hood with yellow guards at bottom, aperture completely OCCLUDED. Three-bar status display on vertical front face is completely INVISIBLE overhead, no display on roof. Orange vertical face stripe largely occluded, do not relocate it onto top deck. Only THREE vented panels total from master: left front bevel THREE slots, right side FOUR slots, front center TWO slots; no invented rear vents. Back is plain bolted panels. Render simple Roblox Studio flat colors and bevelled low-poly buildable geometry. No shadows suggesting a camera tilt. The vertical air gap below floating diamond exists in geometry but is occluded directly overhead: do not move diamond off-axis to fake visibility.
```

### top — attempt 3

References: view-three-quarter.png; generation top-2.

```text
Use case: precise-object-edit. Image 1 is the approved immutable MK5 master; image 2 is a flawed TOP draft. Correct image2 into a precise orthographic plan of image1. One image, no text. Camera EXACTLY overhead, parallel rays. Everything centered on footprint center.
KEEP outer square-ish octagonal plinth footprint and four corner pylons, one foot each, sage/sand/charcoal/yellow/orange/cyan Roblox style. Keep existing TWO hoses and THREE vent panels: left3 slots, right4, front2.
CORRECT THESE THINGS:
1. Move projected spire/crystal center to exact center of outer footprint, about(627,615), not high up the page. This is straight overhead so crystal, three ring centers, spire base center all align on one pixel point.
2. Reduce diameter of largest ring from approximately610 to450pixels (roughly38%of platform outer width). Reduce medium/upper with matching master relative sizes: medium330px, upper250px. Keep EXACTLY THREE separate nested rings centered(627,615). Largest a perfect circular ring. Medium/upper very slightly oval reflecting20degree inclination, both about.94 minor/major ratio. The current top draft oversized these rings drastically.
3. Remove EVERY vertical wall showing on front plinth edge, pylon sides, yellow guards and intake opening. Only their TOP CAPS or horizontal top ledges visible in a dead-overhead plan. Make no false standing-up frontal elements.
4. Front intake is just sand hood TOP with two yellow guard TOP CAPS at bottom of housing; no black opening visible, no three-bar indicator visible. Orange stripe is on vertical lower sides and should not be copied onto the horizontal roof.
5. Compact six-sided cyan crystal cross-section centered inside smallest ring, about125px diameter; no offset and no elongated upright diamond. Real floating clearance is occluded from directly overhead.
Plain neutral gray, clean lowpoly bevelled plates/pipes, soft lighting, no added details. This must be a directly overhead view with square geometry, not an elevated view.
```

### top — attempt 4

References: view-three-quarter.png.

```text
Generate exactly one straight-down ORTHOGRAPHIC TOP PLAN of the approved Aegis Spire object in image1. Rotate camera ONLY. This is a technical reference of the identical object, not a redesign. No text. Flat gray background.
TOP-DOWN, camera perpendicular to ground, absolutely no perspective: see four pylon top caps, no pylon vertical walls. Front intake at bottom, only sand hood top visible; no aperture or status screen visible. All footprint W/D=1.00. One two-step charcoal clipped-square platform with four short corner pylons, four bolted feet, sage service housing. Two existing black hoses. One central eight-faceted tapered charcoal tower with sand armor and inset cyan channels; from directly above it is a radial structure, no tall front wall. Back plain bolted panels. Master front corner left vent THREE slots, right vent FOUR, center TWO. Keep these counts.
CRITICAL RING SCALE: in master large ring is only about38% of base width. It MUST be only38% of base width in this top view too, NOT half the base width. With base outline1120pixels wide, large ring outline diameter425pixels, medium ring300pixels, small ring230pixels. All THREE ring centers EXACTLY coincide at the CENTER of the square base. Largest horizontal ring is circular, upper two slightly elliptical (about.94 minor/major axes) since mildly tilted in 3D. Same segmentation as image1. Cyan diamond projects as a small six-sided cyan cross-section at that same center,120pixels wide. All rings float over tower so simple clean separate nested circles visible from top.
Only simple low-poly bevelled plates, boxes, pipes, cylinders and hoops. Roblox Studio soft lighting and flat sage/sand/charcoal/yellow/orange/cyan. Orange stripe remains on vertical side faces, not horizontal top. Four pylon caps are clipped-SQUARES with eight edges, NOT HEXAGONS. Fully within image with comfortable margins. Overhead hides the diamond/spire vertical clearance; do not move it off-axis. No visible front walls anywhere in the image.
```

### top — attempt 5

References: view-three-quarter.png; generation top-4.

```text
Use case precise-object-edit. Image1 immutable master; image2 current TOP view. Change ONLY ring sizes and center placement in image2. All THREE orbit rings are too large. SHRINK ALL THREE complete rings uniformly to exactly80% of their current diameter, retaining their thickness and segmented charcoal/cyan design. Largest current diameter about560px must become450px; middle about380px must become304px; smallest about215px must become172px. After shrinking, place their COMMON CENTER exactly at(627,620), the footprint center, instead of current(627,540). Move cyan crystal top cross-section and central tower axis to(627,620) too, preserving diamond width120px. This is a DEAD OVERHEAD plan: all stacked components must have same center. Keep rest of body/pylons/vents/hoses/feet/hood unaltered. No regenerated redesign. Expose the appropriate underlying charcoal tower surfaces where rings become smaller. Preserve master rings' fixed count3, four corner pylons, two hoses, left3/right4/center2vents, square footprint. No text. Roblox materials, graybackground.
```

### top — attempt 6 (DELIVERED)

References: view-three-quarter.png; generation top-5.

```text
Use case precise-object-edit. Image1 approvedmaster, image2 current TOP plan to correct. Keep image2 overall composition. Outer ring size now correct and MUST NOT change. Fix only two smaller ring diameters and axial alignment. Outer ring is about425pixels diameter; MIDDLE must be320pixels not270; INNER must be240pixels not150. Three nested charcoal/cyan hoops with no intersections, same thickness as master. Keep crystal width120pixels. The entire nested ring/crystal set must MOVE DOWN60pixels as one unit to exact base plan center atx627,y615. Do not move any other part and do not change ring counts. Largest ring perfectly circular, other two slightly oval,.94 ratio. Preserve four clipped-square pyloncaps, fourfeet,twohoses,front sand intake hood,left3 right4 center2 vents,allmaterials. Zero perspective, camera directly overhead. No text. Important: do NOT shrink outer ring or shift base around rings.
```

### top — attempt 7

References: view-three-quarter.png; generation top-6.

```text
Use case precise-object-edit. Image1 approved MK5 master, image2 TOP plan to edit. Change ONLY the SMALLEST INNER orbit ring, the ring immediately surrounding cyan hexagonal crystal. Enlarge this inner ring OUTER DIAMETER from about196pixels to240pixels, retaining its existing physical thickness, charcoal/cyan colors and six joining blocks. Keep ring center exactly where it is. The middle ring remains diameter330px and largest470px. There must be exactly THREE separate rings, with open air between every pair. Leave diamond size, outertwo rings, tower, entirebase,footprint,pylons,vents,feet,hoses,camera and all colors unchanged. Full same top view, no text. This is correcting a size mismatch to the master, not redesign.
```

