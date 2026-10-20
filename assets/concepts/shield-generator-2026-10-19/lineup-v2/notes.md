# Shield generator lineup v2 — 2026-10-19

## Scope and method

Requested redo of MK2–MK5 with dramatic silhouette/core/material progression. Original MK1 is an exact byte copy of `../view-three-quarter.png`. All project writes for this task are in this folder. No commit, Studio edit, gameplay code, or prior artwork change.

MK2–MK5 were produced with the built-in image generation tool, each using the original MK1 master as a local reference. These are generated visual concepts, not screenshots of implemented Roblox models. No machine was drawn with code.

## Final identities

| Level | Name | Height | Silhouette change | Core change | Materials |
|---|---|---:|---|---|---|
| MK1 | Field unit | 11.8 studs | Unchanged squat bolted field unit | Cyan core behind circular porthole | Sage lower body, sand housing, charcoal plinth |
| MK2 | Reinforced | 12.9 studs | Enclosed two-tier cabinet with tall flat-topped upper tier | Tall cyan column visible through large vertical glass window | More glass, steel capacitor banks and yellow vertical guards; painted sage/sand remains dominant |
| MK3 | Exposed core | 14.7 studs | Broad low octagonal base and open clamp cradle, pointed crystal peak | Large exposed faceted crystal with one waist ring | Sand housing reduced to a low rim; more exposed metal, yellow clamps and cyan |
| MK4 | Projector | 16.2 studs | Tall mast between two long upward emitter prongs; open fork-shaped crown | Smaller raised faceted sphere inside two tilted gimbal rings | Dark charcoal upper structure with long cyan strips; sage service base and small sand plates |
| MK5 | Aegis spire | 24.1 studs | Tall tapered spire on broad stepped platform with four low corner pylons | Diamond crown and three orbit rings above the tower | Charcoal/steel tower and platform, extensive cyan channels, retained sage/sand lower armor |

Sources: `mk1.png` through `mk5.png`; exact generation prompts below. Names and target heights come from the user's task brief.

## Composition and measured scale

`compose.ps1` was copied from `../lineup/compose.ps1` and adapted only in this folder. It extracts the existing raster subjects, scales each uniformly and places their lowest visible feet on one ground line. It does not redraw, reshape or stretch the machines. Labels, ground line and the requested plain grey human box are the only drawn elements.

- Final composite: **5480 × 1806 px**, `lineup.png`.
- Scale: **60 px per stud**.
- Subject heights: **708, 774, 882, 972, 1446 px** for MK1–MK5.
- Shared ground: **y = 1606**.
- Human box: **330 px tall = 5.5 studs**, 120 px wide.
- MK5 height / MK1 height: **2.04237**.
- Widths retain each generated image's perspective proportions; there is no independent width stretch or claim of measured 3D footprint.
- These are exact target ratios of the 2D silhouette heights, following the prior compositor; model-space dimensions still require actual modeling.
- Numeric records: `scale-measurements.json`.
- Rebuild: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\compose.ps1`.

The inherited background threshold clipped some light steel highlights in the first composite. The v2 copy uses a higher threshold above the lower 40% floor region and keeps substantial disconnected components so floating rings/cores survive. New enclosed-background seed points match these new renders. No source PNG is modified by compositing.

## Side-by-side phone review

Inspected `lineup.png` side by side and the direct **390-pixel-wide** downsample `phone-preview.png`.

Self-check: **could a player tell MK2 from MK3 from MK4 instantly at phone size?** My visual judgment is yes: MK2 has a rectangular yellow-framed glass cabinet; MK3 has a big pointed exposed cyan crystal and horizontal ring; MK4 has an open fork silhouette with a small raised sphere. Their dominant shapes remain readable even when the labels are too small to read. This is a visual thumbnail review, not a native mobile gameplay test.

No pair required regeneration for similarity after this check.

## Regeneration and remaining drift

- MK2, MK3 and MK4: first new v2 generation retained.
- MK5: regenerated **once** after its first v2 draft. The correction made the viewpoint more front-right, broadened the platform steps, brought four corner pylons into the design, and separated the core from the tower collar. Only the corrected render is delivered as `mk5.png`.
- Camera yaw is not perfectly locked across AI renders: MK3 reads slightly more frontal than MK1. MK5's corrected render is closer to the intended front-right angle.
- Higher tiers retain somewhat more sage/sand service armor than the prompts' darkest material targets; their upper structures still become progressively steely and cyan.
- MK5's hovering core sits close to the emitter collar. The visual clearance is small and should be checked/increased when modeling.
- Vent slot counts, bolt placements and panel proportions vary from MK1. The defining family motifs remain: rectangular intake with yellow guards, three-bar indicator, orange stripe, black hoses, bolts, charcoal plinth and anchored feet.
- Original MK1 cyan top slit is replaced by the new core/emitter architecture in higher tiers; it is not copied as a second redundant cap.
- Static renders show the intended two gimbal rings on MK4 and three orbit rings on MK5; rotation is a future Roblox implementation, not something verified by these images.

## File integrity

MK1 SHA-256: `BD8FB8DF0EB6DA24D5A035AD2735C3A593758C339DB0B9A0C38344896870743A`.

Verified byte-identical to `../view-three-quarter.png`. All **17 pre-existing files** under the parent shield-generator concept folder (including the prior `lineup/` folder and all MK1 views) retained their original SHA-256 hashes after this work. Detailed scope/scale evidence is in `verification.json`.

## Exact prompts used

For every initial generation, the sole image reference was:

`C:\Users\sreek\100-days-moon\assets\concepts\shield-generator-2026-10-19\view-three-quarter.png`

Tool option: `transparent_background: false`. Individual renders retain their neutral gray background; only the scripted composite uses extracted cutouts.

### MK2 — Reinforced

```text
Use case: stylized-concept. Produce ONE standalone 3D concept render of a shield generator upgrade for the Roblox game "100 Days on the Moon". Input image 1 is the original MK1 master: use it as the authoritative family, material, camera and lighting reference, but substantially REDESIGN the main housing and core for this new tier. It must look like a real buildable Roblox Studio asset: clean low-poly bevelled boxes, flat plates, cylinders, pipes, Metal / SmoothPlastic / Neon / Glass, simple flat colors, soft Studio lighting. Same front-right three-quarter camera slightly above, showing front and right faces, same neutral light gray background and subtle contact shadow. Entire machine centered, ample 10% blank margin on every side, no cropping. Square image.
Family invariants at the base: chunky sage green bolted service housing with faded orange horizontal stripe, rectangular dark intake with sand lip and TWO yellow upright guard blocks, a charcoal status plate to its right with EXACTLY THREE cyan horizontal bars, large simple hex bolts, two curved black hoses with steel ferrules, charcoal plinth with projecting feet and yellow anchor bolts. Retain practical plate seams and vents. Sand, sage, charcoal/steel, yellow, faded orange, cyan palette. No text, letters, logos, numbers, people, scenery, particles, haze, bloom clouds, lens flare, painterly brushwork, realistic grime, complex greebles, wires everywhere or impossible intersecting geometry. Cyan should have crisp visible edges and mild controlled glow.
Critical: identification at a 100-pixel phone thumbnail must come from the main SILHOUETTE and CORE, not bolt-on accessories. Do not retain MK1's trapezoid-with-round-porthole main body. No circular porthole at all in this upgrade. All visible rings and cores have coherent solid geometry and open air clearances.

MK2 "REINFORCED", 12.9 studs tall (MK1 is 11.8). Main silhouette is an ENCLOSED TWO-TIER INDUSTRIAL TOWER: chunky wide sage lower service tier, then a clearly narrower tall sand rectangular reactor cabinet with clipped corners and a FLAT charcoal cap. A strong stepped shoulder between tiers changes the top profile. The upper housing dominates its height, no giant top accessory. Replace the round porthole completely with ONE LARGE TALL RECTANGULAR VERTICAL GLASS WINDOW that fills most of the upper cabinet's front and wraps slightly around its right corner, revealing a tall cyan cylindrical energy COLUMN inside, capped by simple steel collars. No cyan orb. Four chunky yellow safety corner rails protect this window. Pair of short ribbed charcoal capacitor banks flush into the shoulders; do not make them towers or side wings. Original paired black hoses curve from the lower sage shoulders into the sand cabinet. Materials still mostly painted sage/sand, with a noticeably larger glass area and yellow guards. This is a sealed reliable reinforced machine, visibly a blocky tiered cabinet, not a trapezoid. Broad footprint, height only modestly above MK1. All family intake/three bars/orange stripe/feet visible.
```

### MK3 — Exposed core

```text
Use case: stylized-concept. Produce ONE standalone 3D concept render of a shield generator upgrade for the Roblox game "100 Days on the Moon". Input image 1 is the original MK1 master: use it as the authoritative family, material, camera and lighting reference, but substantially REDESIGN the main housing and core for this new tier. It must look like a real buildable Roblox Studio asset: clean low-poly bevelled boxes, flat plates, cylinders, pipes, Metal / SmoothPlastic / Neon / Glass, simple flat colors, soft Studio lighting. Same front-right three-quarter camera slightly above, showing front and right faces, same neutral light gray background and subtle contact shadow. Entire machine centered, ample 10% blank margin on every side, no cropping. Square image.
Family invariants at the base: chunky sage green bolted service housing with faded orange horizontal stripe, rectangular dark intake with sand lip and TWO yellow upright guard blocks, a charcoal status plate to its right with EXACTLY THREE cyan horizontal bars, large simple hex bolts, two curved black hoses with steel ferrules, charcoal plinth with projecting feet and yellow anchor bolts. Retain practical plate seams and vents. Sand, sage, charcoal/steel, yellow, faded orange, cyan palette. No text, letters, logos, numbers, people, scenery, particles, haze, bloom clouds, lens flare, painterly brushwork, realistic grime, complex greebles, wires everywhere or impossible intersecting geometry. Cyan should have crisp visible edges and mild controlled glow.
Critical: identification at a 100-pixel phone thumbnail must come from the main SILHOUETTE and CORE, not bolt-on accessories. Do not retain MK1's trapezoid-with-round-porthole main body. No circular porthole at all in this upgrade. All visible rings and cores have coherent solid geometry and open air clearances.

MK3 "EXPOSED CORE", 14.7 studs tall. RADICALLY OPEN MAIN SILHOUETTE: a LOW WIDE OCTAGONAL PLATFORM with one broad step and a low sage service base containing the exact family intake, three-bar panel, orange stripe and feet. There is NO upper cabinet, no glass enclosure, no cap, no sand trapezoid, no tower. A VERY LARGE VERTICAL FACETED CYAN CRYSTAL, a simple six-sided elongated energy prism with angular ends, fills the OPEN AIR above the low base. Four chunky short angled charcoal/steel cradle arms rise from the octagonal platform and grip only the lower quarter of the crystal using yellow clamp pads. Crystal's middle and pointed top completely exposed and visible from all sides. ONE thin floating horizontal charcoal hoop with cyan inner stripe circles the crystal around its waist, with generous air gap; ring never intersects crystal or clamps. The uppermost silhouette is the crystal's pointed peak, framed low by outward-slanting cradle arms; recognizable as an OPEN REACTOR BOWL, not a tall projector. Paired black hoses run from sage service panels to the cradle feet. Small sand armor plates retained only around the low base. Balance materials roughly painted sage/sand base one-third, dark structural metal and exposed bright cyan core two-thirds. Visually much more exposed cyan and open negative space than MK2, broad rather than narrow. No auxiliary pylons or extra side canisters.
```

### MK4 — Projector

```text
Use case: stylized-concept. Produce ONE standalone 3D concept render of a shield generator upgrade for the Roblox game "100 Days on the Moon". Input image 1 is the original MK1 master: use it as the authoritative family, material, camera and lighting reference, but substantially REDESIGN the main housing and core for this new tier. It must look like a real buildable Roblox Studio asset: clean low-poly bevelled boxes, flat plates, cylinders, pipes, Metal / SmoothPlastic / Neon / Glass, simple flat colors, soft Studio lighting. Same front-right three-quarter camera slightly above, showing front and right faces, same neutral light gray background and subtle contact shadow. Entire machine centered, ample 10% blank margin on every side, no cropping. Square image.
Family invariants at the base: chunky sage green bolted service housing with faded orange horizontal stripe, rectangular dark intake with sand lip and TWO yellow upright guard blocks, a charcoal status plate to its right with EXACTLY THREE cyan horizontal bars, large simple hex bolts, two curved black hoses with steel ferrules, charcoal plinth with projecting feet and yellow anchor bolts. Retain practical plate seams and vents. Sand, sage, charcoal/steel, yellow, faded orange, cyan palette. No text, letters, logos, numbers, people, scenery, particles, haze, bloom clouds, lens flare, painterly brushwork, realistic grime, complex greebles, wires everywhere or impossible intersecting geometry. Cyan should have crisp visible edges and mild controlled glow.
Critical: identification at a 100-pixel phone thumbnail must come from the main SILHOUETTE and CORE, not bolt-on accessories. Do not retain MK1's trapezoid-with-round-porthole main body. No circular porthole at all in this upgrade. All visible rings and cores have coherent solid geometry and open air clearances.

MK4 "PROJECTOR", 16.2 studs tall. RADICALLY DIFFERENT TUNING-FORK/ANTENNA SILHOUETTE: low broad angular DARK CHARCOAL STEEL service base, then one TALL NARROW CENTRAL MAST of solid steel lifts the reactor HIGH ABOVE THE BODY. The bottom half above the base is a clearly visible solid structural mast, not a giant crystal. At its top floats a small bright cyan FACETED SPHERICAL CORE with a clear air gap. TWO slim separated GIMBAL RINGS surround the raised sphere, one tilted up-left and the other tilted up-right on different planes with generous separation, suitable for counter-rotation. No third ring. Two LONG tapered steel EMITTER PRONGS rooted at the base flank the mast, leaning outward then angling upward, with cyan inner edge strips. These give a broad U-shaped tuning-fork crown with open sky between the prongs and mast; the raised sphere and gimbals sit between the upper prongs. Make this mostly DARK STEEL with crisp cyan trim and small sage/sand service panels. Preserve the exact MK1 yellow-guarded rectangular intake, three cyan status bars, orange stripe, paired hoses at the lower mast, and bolted feet. Distinguish from an open crystal cradle: the large central shape is a tall steel mast, the cyan core is SMALLER and lifted to the top, rings are TILTED, emitter prongs are tall and upward. Coherent mechanical parts, not wings. No porthole, no glass cabinet, no exposed crystal column.
```

### MK5 — Aegis spire

```text
Use case: stylized-concept. Produce ONE standalone 3D concept render of a shield generator upgrade for the Roblox game "100 Days on the Moon". Input image 1 is the original MK1 master: use it as the authoritative family, material, camera and lighting reference, but substantially REDESIGN the main housing and core for this new tier. It must look like a real buildable Roblox Studio asset: clean low-poly bevelled boxes, flat plates, cylinders, pipes, Metal / SmoothPlastic / Neon / Glass, simple flat colors, soft Studio lighting. Same front-right three-quarter camera slightly above, showing front and right faces, same neutral light gray background and subtle contact shadow. Entire machine centered, ample 10% blank margin on every side, no cropping. Square image.
Family invariants at the base: chunky sage green bolted service housing with faded orange horizontal stripe, rectangular dark intake with sand lip and TWO yellow upright guard blocks, a charcoal status plate to its right with EXACTLY THREE cyan horizontal bars, large simple hex bolts, two curved black hoses with steel ferrules, charcoal plinth with projecting feet and yellow anchor bolts. Retain practical plate seams and vents. Sand, sage, charcoal/steel, yellow, faded orange, cyan palette. No text, letters, logos, numbers, people, scenery, particles, haze, bloom clouds, lens flare, painterly brushwork, realistic grime, complex greebles, wires everywhere or impossible intersecting geometry. Cyan should have crisp visible edges and mild controlled glow.
Critical: identification at a 100-pixel phone thumbnail must come from the main SILHOUETTE and CORE, not bolt-on accessories. Do not retain MK1's trapezoid-with-round-porthole main body. No circular porthole at all in this upgrade. All visible rings and cores have coherent solid geometry and open air clearances.

MK5 "AEGIS SPIRE", 24.1 studs tall, about twice MK1's true height and much broader: landmark endgame station with a 26-stud-wide footprint. Main silhouette is a TALL TAPERING CENTRAL SPIRE TOWER rising from a BROAD TWO-STEP OCTAGONAL CHARCOAL PLATFORM with FOUR SHORT SQUARE CORNER PYLONS, each topped by a cyan emitter block. Corner pylons remain in the bottom third of the overall height. This is a massive broad symmetrical pyramid-to-spire composition, neither an enclosed cabinet nor a tuning fork. The spire is a crisp tapered dark steel tower with broad sage/sand lower armor panels and prominent long inset cyan channels; above its point floats a LARGE elongated diamond-shaped cyan core in clear air. THREE DISTINCT ORBITING RINGS at differing heights and slants surround the floating top core and upper spire; each a clean thin segmented steel ring with luminous cyan inner rim, no tangled geometry, no continuous swirling effect. Core is the visual crown. Top third is core and orbit rings, middle third is a tapered cyan-lined tower, bottom third is an imposing broad stepped station. Keep ring widths proportional, their overall span narrower than the platform. Most advanced material balance: predominantly charcoal and steel, strong cyan channels/core/ring trims, with original sage/sand painted ancestry clearly recognizable at the FRONT BASE. Preserve the exact yellow-guarded rectangular intake, EXACTLY THREE horizontal cyan status bars, faded orange stripe, paired thick black hoses, simple bolts and projecting bolted feet. Full platform and every foot within frame with wide margins. Buildable chunky plates, bevelled boxes, low-poly cylinders, pipes and rings. No sea of tiny greebles. This must read as a grand broad SPIRE, not MK4 with one extra ring.
```

### MK5 correction — second and final generation

References: image 1 = original MK1 master; image 2 = first v2 MK5 draft generated in this task. Same tool option `transparent_background: false`.

```text
Use case: precise-object-edit. Image 1 is the mandatory original MK1 family/camera reference; Image 2 is the MK5 Aegis Spire draft to correct. Generate one revised complete MK5 render. Preserve its distinctive tall dark tapered spire, three separate orbit rings, cyan diamond crown, sage/sand ancestry, yellow intake guards, three cyan status bars, faded orange stripe, bolts, hoses and bolted charcoal feet. Retain same simple flat-colored buildable Roblox Studio Metal/SmoothPlastic/Neon materials, gray background and soft lighting.
Make these corrections together:
1. Match Image 1's FRONT-RIGHT THREE-QUARTER CAMERA: turn the entire station enough to show a substantial RIGHT SIDE, with the front intake perspective and plinth angles matching MK1. Image 2 is too frontal/symmetric. View slightly above, no change in style.
2. Make the platform visibly broader and more impressive, about 26 studs across for a 24.1-stud-tall station. Give it TWO clear wide stepped octagonal tiers around its perimeter, not a single thick plinth. Four short square corner pylons, one at each corner; near-left, near-right, far-right should be visibly readable from this view; far-left may be partially occluded. Keep them in the bottom third and do not block intake or status bars.
3. Float the cyan diamond crown with a CLEAR visible neutral-gray AIR GAP between its bottom point and the top of the steel tower. It must not touch tower metal. Keep THREE separated slim orbiting charcoal rings with cyan inner rims around the core and upper tower, with no intersections of their geometry.
4. Darken the middle tower and platform toward charcoal/steel, retain sage and sand only as recognizable lower service armor. Strong crisp cyan trim. Keep front intake at a practical human-accessible size and all three status bars.
Framing: zoom out to leave at least 80 pixels neutral background at top, bottom, left and right. Do not crop any ring, foot or pylon. Single square full object render. No text, labels, people, grime, haze, particles or lens flare. No invented accessories beyond these corrections.
```

