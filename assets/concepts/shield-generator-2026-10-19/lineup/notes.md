# Shield generator MK1-MK5 lineup — 2026-10-19

## Files and scope

- `mk1.png`: byte-for-byte copy of `../view-three-quarter.png`.
- `mk2.png` through `mk5.png`: selected PNGs from the built-in image-generation tool; copied without raster edits.
- `lineup.png`: 5821 x 1806 PNG assembled by `compose.ps1`.
- `compose.ps1`: reproducible PowerShell / System.Drawing compositor. Run from any directory with `powershell -NoProfile -ExecutionPolicy Bypass -File <path-to-compose.ps1>`.
- `scale-measurements.json`: source-object bounding boxes, uniform scale factors, output sizes and ground-line placements.

All five individual PNGs are 1254 x 1254, with opaque neutral gray backgrounds. Only this new lineup folder was written in the repository. No commit, Studio edit, model creation or publication was performed. The built-in image tool also maintains its own generated-image cache; selected outputs were copied here.

Source of design and requested dimensions: the user's lineup brief in this session, `../view-three-quarter.png`, and `../notes.md` (part list). These are raster concepts, not images rendered from validated Roblox meshes.

## Upgrade additions

| Level | Nominal W x H, studs | Adds over previous level |
|---|---|---|
| MK1 | 10 x 11.8 | Unchanged master: sage tapered casing, charcoal bolted plinth, sand core housing, six-bolt cyan porthole, two hoses, guarded front intake, three-bar indicator, orange stripe and cyan-slit emitter cap. |
| MK2 | 11.7 x 12.9 | Two shoulder capacitor packs with cyan charge windows; stronger shoulder shelves; thicker stepped emitter cap. |
| MK3 | 13.4 x 14.7 | Two taller rear pylons with cyan strips; a supported physical containment ring around the upper housing; carries forward MK2 capacitors and cap. |
| MK4 | 14.8 x 16.2 | Broad outward radiator-fin banks on the pylons; three-prong roof emitter/antenna array; more cyan in the upper hardware. |
| MK5 | 26 x 24.1 | Wider buttressed platform with additional anchoring feet; larger housing and biggest physical core at lineup scale; tall central emitter spire; second, upper orbit ring on supports; expanded earlier hardware. |

The MK5 orbit ring is depicted as a supported rotating assembly, not an unsupported magic halo. Motion and bearing construction are not verified by a still image.

## Scale and assembly

The script removes connected neutral-gray background pixels, including explicit background-hole seeds for upper hardware, then keeps the largest connected foreground object. It uses those measured object bounds rather than the full square canvas. The source individual images are never modified. Only background masking, uniform image resampling, positioning, labels, a ground line and the requested plain gray human box are applied to the composite. No machine parts are drawn or synthesized by code. Soft source ground shadows are removed with the background.

Scale is **60 pixels per stud**. For each machine:
`output height = target stud height * 60`
`uniform scale = output height / measured source object height`
`output width = round(measured source object width * uniform scale)`

| Level | Source bounds x,y,w,h in px | Displayed object H in px | Uniform scale |
|---|---|---:|---:|
| MK1 | 30, 51, 1196, 1115 | 708 | 0.634978 |
| MK2 | 24, 36, 1216, 1154 | 774 | 0.670711 |
| MK3 | 41, 21, 1183, 1184 | 882 | 0.744932 |
| MK4 | 65, 30, 1136, 1183 | 972 | 0.821640 |
| MK5 | 48, 127, 1166, 985 | 1446 | 1.468020 |

All machine bounds end at ground coordinate y=1606. The human box is 330 px tall, exactly 5.5 studs at this scale. MK5/MK1 height ratio is 1446/708 = 24.1/11.8 = approximately 2.04237.

**Width limitation:** the dimension captions are requested model targets. True 3D widths cannot be recovered or certified from these independent perspective concept images. The compositor enforces the requested height ratios exactly and preserves each render's aspect ratio; it does not stretch images horizontally to manufacture nominal widths. In the composite, MK5's projected silhouette is about 2.26 times MK1's projected width, rather than the nominal 3D-width ratio of 2.6. MK2-MK4 also become taller relative to their base width than the nominal targets suggest. Model dimensions should be set during 3D construction.

## Visual review and remaining drift

- **MK1:** exact original master; no design change.
- **MK2:** close family match. Capacitors and the stepped cap are clean additions. Minor housing/panel proportions, bolt placement and bevel widths vary from the original.
- **MK3:** close family match with a clearly stronger upper silhouette. The ring crowds the upper hose connections and sand shoulders. Its thickness and seams are illustrative rather than a verified assembly.
- **MK4:** keeps all recognizable family features. The radiator/antenna silhouette is much busier; some inner hose/pylon connections are partially occluded. Fin mounting brackets and cap proportions are not exact continuations of a shared mesh.
- **MK5:** strongest proportional departure: a broader station-like platform with extra buttresses and feet, a wider sand facade and relocated shoulder hardware. The upper orbit ring is supported by angled arms instead of the originally suggested sparse radial spokes. The larger porthole, intake, original two hoses, three-bar indicator, orange stripe, lower ring, capacitor pair, pylon pair and emitter slit remain identifiable. The final correction restored the cyan slit after an intermediate edit lost it.
- All upgrades preserve the same front-right, slightly elevated presentation by visual inspection, but camera intrinsics, elevation and lighting are not numerically locked across generations. Small apparent changes in material tone, face proportions, side exposure and reflectivity remain.
- No severe palette or machine-family departure was found in the selected outputs. Exact small fastener/fin details and concealed connections need a modelling pass. These images suggest Roblox-style materials and geometry; they are not proof of Studio rendering, topology, mobile readability or mechanical functionality.
- Background masking may trim a few neutral anti-aliased edge/highlight pixels in the composite. The five individual source PNGs remain unretouched.

## Verification

- SHA-256 comparison against the pre-work snapshot passed for all eight existing files directly in the parent folder, including all six MK1 views, its sheet and notes.
- `mk1.png` is byte-identical to the master, SHA-256 `BD8FB8DF0EB6DA24D5A035AD2735C3A593758C339DB0B9A0C38344896870743A`.
- MK2-MK5 copies match the selected tool-cache PNG hashes exactly.
- All five individual files decode as 1254 x 1254 PNGs; the final lineup decodes as 5821 x 1806.
- All five recorded output heights equal the target height times 60, and all five placements end at y=1606.
- Visually inspected each generated selection and the final assembled lineup.

## Generation history

Seven built-in image-generation calls were used: one each for MK2, MK3 and MK4, then four MK5 calls (initial, width correction, framing/lower-ring correction, emitter-slit restoration). Every call used `../view-three-quarter.png` as Image 1.

| Call | References after the master | Selected/cache output |
|---|---|---|
| MK2 | none | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-ccade18a-48a4-428d-a5ed-827e5f14cb02.png` |
| MK3 | selected MK2 | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-7ca65345-7f88-4554-aa35-d0d1b6d3cbf0.png` |
| MK4 | selected MK3 | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-7cf17118-232e-4a81-9bf8-f1ccd2246a25.png` |
| MK5 initial | selected MK4 | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-276aeaba-ea18-4e61-aea0-5bfa8477b396.png` |
| MK5 width correction | MK5 initial | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-8490ef53-a18a-4d9b-bcc3-e38d6ba871f5.png` |
| MK5 framing/collar correction | MK5 width correction | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-2027c6cb-6b52-4400-85ae-4408893714f3.png` |
| MK5 slit restoration, selected final | MK5 framing/collar correction | `C:/Users/sreek/.codex/generated_images/01a156b8-6e77-7833-b1d8-97c5c7471b2a/exec-eb23733a-33ef-4b14-adf3-89d2651ea4e1.png` |

All calls used `transparent_background: false` and `referenced_image_paths`; there was no CLI/API fallback or code-drawn substitute.

## Exact prompts

The first four prompts are the common block below followed immediately by the appropriate level block. The three MK5 correction prompts are standalone full prompts. No prompt was used for MK1: it was copied.

### Common block for initial MK2, MK3, MK4 and MK5

```text
Use case: identity-preserve / stylized-concept.
Asset: ONE single upgraded shield-generator machine for the Roblox game "100 Days on the Moon". Image 1 is ALWAYS the authoritative existing MK1 master. Inherit its exact design language and core construction.
MANDATORY family features at every upgrade: sage-green tapered lower base, shallow charcoal clipped-corner plinth with projecting bolted anchoring feet and yellow hex bolts; tapered sand upper reactor housing; centered circular front porthole cyan glass core in a charcoal bezel with SIX silver hex bolts; front sand-framed black fuel mouth with charcoal lower lip and TWO yellow safety guards; black status plate immediately right of intake with exactly THREE cyan bars; front-left vent with THREE slots; outer right service vent with FOUR slots; faded orange stripe around lower green skirt; TWO bowed black hoses, one either side, with silver metal end clamps. Retain these features while adding and enlarging hardware. Do not replace the lower machine with an unrelated design. Keep intake accessible and visually recognizable. Preserve top cap's cyan slit as part of the upgraded emitter.
CAMERA and presentation: match Image 1 front-right three-quarter view, slightly above, same amount of right side and top visibility, same near-orthographic perspective, same soft neutral Studio-style light, same plain light neutral gray seamless background and soft ground contact shadow. Entire machine including all feet and highest hardware must fit with clear margins (about 6 percent); center one machine in a square image. Camera may pull back to fit upgrades but must NOT rotate or change elevation. No human, no labels, no text, no logo, no ground grid.
STYLE: must look like a real buildable Roblox Studio game asset, crisp clean low-poly mesh of bevelled boxes, plates, low-sided cylinders, rings and pipes. Simple flat sage #737E69, sand #B1A58B, charcoal #30383B, safety yellow #D4A72C, faded orange #B96635, cyan #52DCE1. Roblox-style Metal, SmoothPlastic, inset Glass and restrained Neon. Broad readable functional hardware. No painterly illustration, no photoreal dirt, no weathering, no lens flare, no volumetric haze, no particles, no impossible melted geometry, no decorative nonsense greebles. Cyan light surfaces are bounded solid materials with minimal bloom.
```

### MK2 level block

```text

LEVEL TO GENERATE: MK2, target overall 11.7 studs wide x 12.9 studs tall (MK1 is 10 x11.8). This should feel like a satisfying but modest first upgrade.
ADD: a matched pair of compact vertical charcoal capacitor canisters on the sage shoulder platforms, OUTBOARD of the existing black hoses so hoses remain visible. Each canister has a sage protective lower shroud, sand top collar, a single narrow cyan vertical charge window and a short functional bracket fastening it to the shoulder. Canisters rise to approximately the middle-to-upper portion of the sand housing, below its roof, and do not become towers yet. Widen/reinforce the shoulders slightly to carry them. Enlarge the existing low charcoal rectangular emitter cap into a thicker stepped two-tier cap with one wide cyan front slit; keep it rectangular, no antenna, no ring yet. Modestly enlarge the porthole core and housing, preserving six bezel bolts. KEEP all MK1 features, visual weight, orange stripe and exact front arrangement; cap and capacitor packs supply the new silhouette.
```

### MK3 level block

```text

Image 2 is the selected MK2 predecessor: inherit its capacitor pair, reinforced shoulders and stepped emitter cap in addition to the Image 1 MK1 family.
LEVEL TO GENERATE: MK3, target overall 13.4 studs wide x14.7 studs tall. Stronger silhouette than MK2, still a compact industrial machine.
ADD TWO slender square-section sage-and-charcoal rear side pylons with sand top caps, standing outboard and slightly BEHIND the capacitor canisters, anchored onto widened green shoulders. Pylons rise a little higher than the top of the main sand housing, and each has a recessed cyan vertical strip on its front. Existing short capacitor canisters stay in front of the pylons, clearly readable as different hardware; existing two curved black hoses remain between core housing and capacitors.
ADD ONE thick physical segmented charcoal containment collar/ring wrapping horizontally around the upper sand housing at approximately shoulder/upper-core height, supported mechanically from the two pylons. It has a clean cyan inset strip around its outer edge. This is solid buildable hardware, not floating magical light. The ring's front arc should route ABOVE the core porthole so the core stays fully visible; side arcs flank housing. Keep the same front porthole with six bolts, intake and status plate. Increase housing/core modestly. Existing stepped top emitter remains visible above the containment ring. No antennas, radiator banks or spire yet. Make upgrades balanced, readable and structurally attached, no cage hiding the core. Match camera, background and light of Image 1.
```

### MK4 level block

```text

Image 2 is the selected MK3 predecessor: inherit its short capacitor pair, TWO taller rear side pylons with cyan windows, solid supported cyan containment collar around upper housing, enlarged stepped emitter cap, reinforced shoulders and all MK1 details.
LEVEL TO GENERATE: MK4, target overall 14.8 studs wide x16.2 studs tall. A substantially engineered high-power version, recognizable as a direct upgrade of Image 2.
ADD: compact angled banks of FOUR broad separated charcoal radiator plates/fins on the OUTER sides of the rear pylons, mechanically bolted to them, with sage mounting brackets. Keep these as simple widely spaced plates with a clear cooling function, not many tiny vanes. They angle out slightly to widen the upper silhouette and remain above the green shoulder base. Keep the short front capacitor pair unobscured.
ADD: a small roof-mounted emitter/antenna array consisting of one central short chunky sand-and-charcoal vertical emitter mast rising out of the existing stepped cap, flanked by TWO shorter matching emitter prongs. Each of these THREE prongs has one cyan inset strip. The center mast rises just above the tops of the pylons. This is a physically mounted solid antenna assembly, not lightning, not beams. Keep cap's original broad cyan front slit below the prongs.
Increase thickness and the cyan inset of the existing containment collar modestly, keeping it in its MK3 position ABOVE the porthole. Enlarge porthole slightly, six bezel bolts remain. Add tasteful cyan energy channels on pylon inner faces; retain main sand/green/charcoal color blocking with only controlled cyan. Do not replace old hardware: all original hoses, guards, indicator and vents remain. No tall spire or floating orbit ring yet. Same camera as Image 1, fully in frame, full feet and antenna tips.
```

### MK5 level block

```text

Image 2 is the selected MK4 predecessor: inherit ALL its hardware categories. The MK5 must immediately look like the ultimate version of THIS exact machine, not a different sci-fi generator.
LEVEL TO GENERATE: MK5 SHOWPIECE, target overall 26 studs wide x24.1 studs tall, versus MK1 10 x11.8 and MK4 14.8 x16.2. It is about TWICE MK1's height, 2.6 times its physical width. Broad monumental footprint, largest core in the family. Make the generator wider and taller through added hardware, not by stretching the image.
ENLARGE the sage tapered lower body and the sand core housing, with a dramatically bigger single circular cyan porthole and larger six-bolt charcoal bezel. Keep exactly one main front core. Broaden the charcoal base platform significantly, with stepped side extensions, large yellow-bolted anchoring feet and sage mechanical buttresses that support the heavier machine. Retain full orange skirt stripe. Keep a clearly accessible front intake with the same sand hood, charcoal lip, two yellow guards, three-bar black status panel and original vent identity.
RETAIN and ENLARGE: pair of short shoulder capacitor canisters; pair of taller rear pylons; two bowed black hoses (wider bore, silver clamps); lower cyan containment collar encircling upper housing; outward banks of FOUR broad charcoal radiator fins per side; original rectangular emitter cap with its cyan front slit; two short flanking antenna prongs. Each should still be identifiable in the finished machine, with correct solid connections.
UPGRADE MK4's central short mast into a tall iconic tapering EMITTER SPIRE, sand and charcoal segmented plates with a long straight inset cyan spine and a simple capped tip. It stands on the original stepped emitter cap. The spire adds roughly the upper quarter of total machine height.
ADD a SECOND distinct LARGE ORBITING RING around the spire, above the housing and separate from the lower MK3 containment collar. This upper orbit ring is a broad low-poly charcoal segmented solid hoop with a cyan inset band, displayed nearly horizontal so its elliptical opening and the spire through its center are clear. Mount it on a simple circular bearing collar and three sparse radial spokes around the spire, a believable rotating emitter assembly. The ring never cuts through the spire or existing pylons, and no energy cloud hides the connections. Keep the lower containment ring visible below it.
The broad new platform, big core, radiator/pylon silhouette, tall spire and upper orbit ring make a proud level-five landmark. No giant dish, no floating ball, no alien organic geometry. Match MK1's simple practical industrial Roblox appearance, no ornate excess. Same front-right slightly-above camera, same grey background and soft light. Pull camera back enough to show every foot, entire ring and spire tip with generous blank margins.
```

### MK5 width correction

```text
Use case: precise-object-edit. Image 1 is the mandatory original MK1 design reference. Image 2 is the MK5 draft to correct. Generate ONE revised MK5. Preserve the exact machine-family details, material style, palette, front-right camera angle and soft lighting of both images. Same plain neutral light gray background.
The MK5 draft is TOO NARROW for the requested 26 W x24.1 H stud dimensions. Rebuild its proportions as a BROAD showpiece, with footprint side-to-side width about 35 percent GREATER relative to height than in image 2. This is a real geometry change, not a stretched picture. Keep cylinder cores and bolts round in 3D. Projected full machine silhouette should be about 1.35 TIMES AS WIDE AS IT IS TALL in this camera; for a square 1254 image, aim for approximately 1150 px full width and 850 px object height, leaving ample neutral background above and below. Do not fill the whole frame vertically.
Widen the central sand housing and sage base, greatly enlarge the single circular cyan porthole to occupy this broader sand front (the biggest main core). Push the two shoulder capacitors, the two taller rear pylons and attached four-fin radiator banks farther left/right. Broaden the plinth and buttress platform, so it feels like a powerful station rather than a narrow tower. Preserve accessible intake, two yellow guards, exact THREE-bar status panel, orange skirt stripe and bolted feet. Both original curved hoses still connect from sand housing to sage shoulders; lengthen their reach as needed.
Keep all MK5 upgrade hardware from Image 2: tall central emitter spire with cyan spine, TWO small flanking antenna prongs, original cyan-slit emitter cap, the lower cyan physical containment collar, and the separate higher physical orbit ring around the spire with simple bearing/spoke supports. Widen BOTH rings with the larger housing, preserving coherent round hoops in 3D. Spire stays roughly upper quarter of total height. Retain FOUR radiator fins per side, two capacitor canisters and two pylons; don't add random new details.
Keep front-left vent THREE slots and outer right service vent FOUR slots like MK1 (Image 2 drifted to extra vent slots, correct this). All hardware remains simple flat-colored buildable Roblox plates, boxes, cylinders, pipes and rings. No haze/particles/text/labels. No camera rotation, no change to the core identity, no crop.
```

### MK5 framing and lower-ring correction

```text
Use case: precise-object-edit. Image 1 is authoritative MK1, mandatory original family reference. Image 2 is the latest broad MK5 to FIX. Output one revised image of that same broad MK5. Preserve its materials, core, base, hardware, lighting, background, camera orientation and relative proportions. Only do these two targeted fixes:
1. ZOOM OUT at least 18 percent, so every anchoring foot, radiator fin, both rings and the spire are FULLY visible, with a generous at least 80-pixel blank neutral-gray margin on BOTH left and right sides. Nothing touches an image edge. Image 2 currently clips the far right feet. Shrink the whole pictured machine within the square canvas; do not narrow its actual design or remove feet. Center it horizontally.
2. RESTORE the FRONT ARC of the LOWER cyan containment collar. It currently disappears behind the enlarged core housing. This lower ring is one continuous physical charcoal segmented hoop with a cyan inset stripe, wrapping around the upper housing just below the cyan-slit cap and ABOVE the cyan porthole. Raise it slightly if needed so its entire front arc crosses the SAND upper shoulder ABOVE the top of the six-bolt porthole, without covering any part of that porthole. Retain the upper orbit ring unchanged.
No other changes, no extra hardware, no text or logos. Preserve the enlarged main porthole, three front vent slots, four right-side vent slots, three cyan status bars, intake with yellow guards, orange stripe, original curved black hoses, TWO short shoulder capacitors, TWO tall rear pylons, four cooling fins per side, two short antenna prongs and tall central spire with the supported upper orbit ring. Same buildable clean low-poly Roblox appearance.
```

### MK5 emitter-slit restoration

```text
Use case: precise-object-edit. Image 1 is the authoritative MK1 master. Image 2 is the FINAL MK5 render to make ONE tiny local correction to.
Keep Image 2 exactly as-is in composition, machine geometry, background, framing, camera, lighting, colors, shape, porthole, rings, spire, feet and every detail. Do not resize or rotate the machine.
ONLY restore the missing ORIGINAL CYAN EMITTER SLIT on the front face of the shallow charcoal rectangular emitter cap that sits immediately below the central spire and the two small cyan antenna prongs, and immediately ABOVE the lower containment ring. At image 2 coordinates approximately x480 to750, y440 to454, add one long, narrow recessed cyan horizontal luminous slit with a dark frame, like MK1's top cap. It belongs on the front vertical charcoal cap face and must sit ABOVE the sand strip and ABOVE the large lower ring. No text. No other modifications whatsoever. This fixes the one MK1 identity detail that was lost in the last edit. Output the same full square view with all geometry and margins preserved.
```

