# Burrower and Stalker reference prompts — 2026-11-18

Prompts for AI-generated reference images of the two creatures planned in
[exploration-content](../../../docs/specs/exploration-content.md) (Burrower:
phase 2; Stalker: phase 3). Neither phase is approved yet; these are concept
references only.

The style block is copied from the approved alien remake
([aliens-2026-10-24/prompts.json](../aliens-2026-10-24/prompts.json),
[alien-remake spec](../../../docs/specs/alien-remake.md#style)) so the new
creatures sit in the same family as the Scythe, Brute and Lancer.

## How to use

1. Run the **concept** prompt first and pick a direction. Attach
   `../aliens-2026-10-24/lineup.png` as a style reference to every call.
2. Run the **master** prompt, attaching the lineup plus your chosen concept.
3. Run the **orthographic** and **pose** prompts, attaching the lineup, the
   concept and the approved master each time. Each prompt is self-contained,
   because image tools don't remember earlier calls.
4. Save the picked images here as `burrower/master.png`,
   `burrower/ortho-front.png` and so on, rejects as `*-attempt-NN.png`, with a
   short `notes.md` saying which prompt made which image.

Open design points the images will settle, not decided yet (verify):

- The **Burrower's rig** isn't chosen. The spec only says "a new low, wide rig
  with emerge, idle, bite and dig clips". The prompts ask for rigid segments
  so the remake's Blender method still works.
- The **Stalker's look** is open ("needs a concept pass"). The concept
  prompt asks for four directions.

## Shared style block

Every prompt below already contains this text. It's here only so it's easy to
tweak in one place.

```text
STYLE: grounded sci-fi creature, stylized-realistic believable anatomy covered by segmented organic chitin, lean tendons visible at joints. Clean flat-shaded faceted planes with crisp bevels, broad intentionally sculpted surfaces, a simple silhouette that reads on a phone screen. Not cartoon, cute, toy-like, chunky, stacked blocks, robots, mechanical suits, photoreal skin, gore, gritty textured monster or excessive tiny detail. Palette only: near-black chitin #2B2326, lighter armor plates #4A3A40, exposed joint and mouth flesh #5E2B3A, bone #C9BBA6, emissive crimson glow #FF2A34 with dark crimson rims #5A0C14. No cyan, yellow, green, orange or white glow. Glow is restrained so each source reads clearly.
BUILDABILITY: built from rigid armored segments for a low-poly game model; every joint boundary readable, armor ends before joint folds, every detail attached to its own segment. No hair, cloth, wings, tentacles, tubes, dangling or floating parts.
PRESENTATION: pale grey #E5E5E5 studio background, soft even light, subtle contact shadow, full body with 10 percent margin on every side, no text, labels, logos, scenery or effects.
```

---

## Burrower

**Brief** (from the spec): waits under rich ore nodes. When a player mines
the node, the ground bulges for 1.2 s, then it erupts and bites in a 6-stud
circle, stays exposed for 3 s (taking double damage), and digs away. Its
warning sign is a shifting dust mound. Low and wide, about 3 studs tall at
the back and 8 studs long; a human is 5 studs. One job: *step back, then
strike*.

Design aims: a back that looks like moon rock, so the dust mound reads as a
disguise; a huge jaw for the bite; digging forelimbs; and a weak spot that
only shows while it is out of the ground, so "exposed" is visible.

### B1. Concept: three directions

```text
Use case: stylized-concept.
Asset type: creature concept lineup for a low-poly rigid-segment game model in a mobile Roblox survival game set on the Moon.

Attached image 1 is the approved alien family lineup: use it for STYLE, PALETTE AND SPECIES FAMILY ONLY (chitin plate edges, bone claws, crimson glow organs, maroon joints). Do not copy any of its creatures.

Create ONE landscape image showing THREE alternative designs of the same creature side by side on one baseline, each in a front-right three-quarter view, with a plain dark-grey human silhouette at far left for scale (human 5 units tall). No labels or text.

THE CREATURE, "Burrower": an ambush digger that hides under lunar ore deposits and bursts out of the ground to bite. Low, wide and heavy: about 3 units tall at the back and 8 units long. Four short powerful legs; the front pair are massive spade-shaped digging limbs with three thick bone claws each. A wedge-shaped armored head with an oversized hinged lower jaw that opens very wide, rows of bone teeth, and a glowing crimson throat. The back is a broad domed carapace whose top plates look like grey cratered moon rock, so it can pass for a dust mound. When it is out of the ground, a seam of crimson glow is visible along its underside and the plate gaps of its flanks: this is the weak spot.
Direction 1: armadillo-like, smooth overlapping rock plates, short snout.
Direction 2: mole-cricket-like, a flat shovel head plate and exaggerated digging forelimbs.
Direction 3: crocodile-like, long low body and the largest jaw.
Each shown with jaw half open so the teeth and throat read.

STYLE: grounded sci-fi creature, stylized-realistic believable anatomy covered by segmented organic chitin, lean tendons visible at joints. Clean flat-shaded faceted planes with crisp bevels, broad intentionally sculpted surfaces, a simple silhouette that reads on a phone screen. Not cartoon, cute, toy-like, chunky, stacked blocks, robots, mechanical suits, photoreal skin, gore, gritty textured monster or excessive tiny detail. Palette only: near-black chitin #2B2326, lighter armor plates #4A3A40, exposed joint and mouth flesh #5E2B3A, bone #C9BBA6, rock-grey back plates #8A8A8C, emissive crimson glow #FF2A34 with dark crimson rims #5A0C14. No cyan, yellow, green, orange or white glow.
BUILDABILITY: rigid armored segments: head, lower jaw, front body, rear body, and per leg an upper leg, lower leg and foot. Every joint readable, armor ends before joint folds. No hair, cloth, wings, tail longer than a short armored stub, tentacles, tubes, dangling or floating parts.
PRESENTATION: pale grey #E5E5E5 studio background, soft even light, subtle contact shadows, generous gaps between designs, all feet and claws inside the frame.
```

### B2. Master (after you pick a direction)

```text
Use case: identity-preserve / stylized-concept.
Asset type: one full-body front-RIGHT three-quarter MASTER REFERENCE for low-poly Blender modelling.

Attached image 1 is the approved alien family lineup (STYLE AND PALETTE ONLY). Attached image 2 is the approved Burrower concept: extract ONLY direction [1/2/3] and present it larger as ONE high-resolution landscape image. Preserve its proportions, head and jaw shape, carapace plates, rock-like back, digging claws and glow placement exactly. This is the same creature presented larger, not a redesign.

Pose: neutral standing on all four feet, body low, jaw slightly open to show teeth and the crimson throat. Camera on the creature's right-front, showing face and right flank. The crimson underside seam and flank plate-gap glow are visible. Three thick bone claws on each front digging limb; hind feet with three short claws each.

STYLE: grounded sci-fi creature, stylized-realistic believable anatomy covered by segmented organic chitin, lean tendons visible at joints. Clean flat-shaded faceted planes with crisp bevels, broad intentionally sculpted surfaces, a simple silhouette that reads on a phone screen. Not cartoon, cute, toy-like, chunky, stacked blocks, robots, mechanical suits, photoreal skin, gore, gritty textured monster or excessive tiny detail. Palette only: near-black chitin #2B2326, lighter armor plates #4A3A40, exposed joint and mouth flesh #5E2B3A, bone #C9BBA6, rock-grey back plates #8A8A8C, emissive crimson glow #FF2A34 with dark crimson rims #5A0C14. No cyan, yellow, green, orange or white glow.
BUILDABILITY: rigid armored segments: head, lower jaw, front body, rear body, and per leg an upper leg, lower leg and foot. Every joint readable, armor ends before joint folds, every detail attached to its own segment. No hair, cloth, wings, tentacles, tubes, dangling or floating parts.
PRESENTATION: pale grey #E5E5E5 studio background, soft even light, subtle contact shadow, 10 percent margin on every side, no text, scenery or effects.
```

### B3. Orthographic views (run once per view)

Replace `[VIEW]` with `FRONT`, `LEFT SIDE`, `TOP` or `BACK`.

```text
Use case: identity-preserve / technical orthographic reference.
Asset type: one strict ORTHOGRAPHIC [VIEW] view of a creature for 1:1 low-poly Blender modelling.

Attached image 1 is the approved alien family lineup (style only). Attached image 2 is the approved Burrower master: this is the exact design. Attached image 3 is the approved concept. Reproduce the SAME creature with identical proportions, plates, claws, teeth and glow, seen from directly [VIEW] with a true orthographic camera: no perspective, no foreshortening, no three-quarter turn.

Rest pose for modelling: standing level on all four feet, legs straight down under the body and slightly apart so every leg is separately visible, jaw CLOSED, head facing straight forward, body centered in the frame. Same scale as the other orthographic views: the body fills about 80 percent of the image width in side and top views.

Keep the rock-grey back plates, crimson underside seam and flank plate-gap glow exactly as in the master. Three bone claws on each front digging limb, three short claws on each hind foot.

STYLE: clean flat-shaded faceted planes with crisp bevels, flat untextured palette colors, no grime or photoreal texture. Palette only: #2B2326 chitin, #4A3A40 lighter plates, #5E2B3A joint and mouth flesh, #C9BBA6 bone, #8A8A8C rock-grey back plates, #FF2A34 crimson glow, #5A0C14 glow rims.
PRESENTATION: pale grey #E5E5E5 background, flat even light, no cast shadow, no text, labels, grid or measurements.
```

### B4. Key poses (run once per pose)

Each is a strict orthographic LEFT SIDE view, so the animator can read
joint angles. Replace `[POSE]` with one line from the list.

- `BURIED: only the rock-grey top of the carapace shows above a low regolith mound; a little loose dust at the edges.`
- `BULGE: the carapace pushes up through cracking ground, the head and claws still hidden, dust spilling off.`
- `ERUPT: bursting up and forward out of the ground, front digging limbs raised high, jaw wide open, body angled 35 degrees up.`
- `BITE: landed, front limbs planted wide, head thrust forward and down, jaw snapping shut.`
- `EXPOSED IDLE: standing low and dazed, head lowered, crimson underside seam and flank glow at their brightest.`
- `DIG AWAY: nose and front claws driving down into the ground, rear body tilted up, hind legs pushing.`

```text
Use case: identity-preserve / animation key pose.
Asset type: one strict ORTHOGRAPHIC LEFT SIDE key pose of a creature for game animation.

Attached image 1 is the approved alien family lineup (style only). Attached image 2 is the approved Burrower master and attached image 3 is its approved left orthographic view: this is the exact creature. Keep every proportion, plate, claw, tooth and glow identical; only the pose changes. True orthographic side camera, no perspective. Show only the creature's own segments moving at their joints; no new parts.

POSE: [POSE]

Ground: a thin flat strip of grey lunar regolith only where the pose needs it. No other scenery, particles or motion lines.
STYLE: clean flat-shaded faceted planes with crisp bevels, flat untextured palette colors. Palette only: #2B2326, #4A3A40, #5E2B3A, #C9BBA6, #8A8A8C, crimson glow #FF2A34 with #5A0C14 rims.
PRESENTATION: pale grey #E5E5E5 background, flat even light, full creature inside the frame with margin, no text or labels.
```

---

## Stalker

**Brief** (from the spec): from day 2, one creature circles outside the air
dome. It can't be killed. It only approaches a player who is alone and
outside air, a Flare stuns it, and it never enters air. On day 1 it only
watches from a ridge. One job: *get to air or light*. It is meant to be the
game's mascot.

Design aims: a silhouette you recognise from far away on a ridge and in a
9:16 thumbnail; unsettling rather than gory, for a young audience; clearly a
different, older species from the raiders, so players understand it isn't a
normal enemy; and a body that visibly shrinks from light, so the Flare stun
reads.

### S1. Concept: four directions

```text
Use case: stylized-concept.
Asset type: hero creature concept lineup for a mobile Roblox survival game set on the Moon.

Attached image 1 is the approved alien family lineup: use it for STYLE AND PALETTE ONLY. The new creature is a different, older and rarer species than those raiders: related in material language, but not one of them. Do not copy any of their creatures.

Create ONE landscape image showing FOUR alternative designs side by side on one baseline, each full-body in a front-right three-quarter view, with a plain dark-grey human silhouette at far left for scale (human 5 units tall). No labels or text.

THE CREATURE, "Stalker": an unkillable predator of the lunar dark that circles the players' oxygen dome and hunts anyone who wanders off alone. It fears light. It must be instantly recognizable as a silhouette standing on a distant ridge, and memorable enough to be the game's mascot. Unsettling and eerie, never gory: no blood, no exposed organs, no human remains. Very dark body, nearly black, so its few lit features stand out: its eyes catch light and shine pale bone-white (eyeshine reflection, not a glow), plus at most one small restrained crimson glow.
Direction 1, "Long Watcher": very tall and thin, about 10 units, forelimbs much longer than hind limbs; prowls on all fours, rises upright to watch. Small head with two large reflective eyes.
Direction 2, "Shroud": lean upright body wrapped in long folded chitin plates hanging from the shoulders like a closed cloak (rigid plates, not cloth) that can flare open wide.
Direction 3, "Crater Hound": a long low quadruped with a long neck and a smooth eyeless head carrying one thin vertical crimson sensory slit; animal-like, about 4 units tall at the shoulder.
Direction 4, "Eclipse": tall humanoid-like body with a large flat disk-shaped head crest that hides most of its face, two reflective eyes peering from beneath the rim.

STYLE: grounded sci-fi creature, stylized-realistic believable anatomy covered by segmented organic chitin, lean tendons visible at joints. Clean flat-shaded faceted planes with crisp bevels, broad intentionally sculpted surfaces. Not cartoon, cute, toy-like, chunky, stacked blocks, robots, mechanical suits, photoreal skin, gore, gritty textured monster or excessive tiny detail. Palette only: deepest chitin #161214, near-black chitin #2B2326, lighter armor plates #4A3A40, joint and mouth flesh #5E2B3A, bone #C9BBA6, pale eyeshine #E8E0D2, optional small crimson glow #FF2A34 with #5A0C14 rims. No cyan, yellow, green, orange or blue glow.
BUILDABILITY: built from rigid armored segments for a low-poly game model; every joint readable, armor ends before joint folds. No hair, cloth, wings, tentacles, tubes, dangling or floating parts.
PRESENTATION: pale grey #E5E5E5 studio background so the dark bodies read, soft even light, subtle contact shadows, generous gaps between designs, all limbs inside the frame.
```

### S2. Silhouette test (cheap; run before the master)

```text
Use case: silhouette test.
Attached image 1 is the Stalker concept lineup. Redraw ONLY direction [1/2/3/4] as a single solid black silhouette with only its eyes as two small pale points, standing on top of a low grey lunar ridge line against a plain mid-grey sky, seen from far away so the creature is about one fifth of the image height. Portrait 9:16 image. No other detail, text, stars, planets or effects. This checks that the shape is recognizable at a distance and on a phone.
```

### S3. Master (after you pick a direction)

```text
Use case: identity-preserve / stylized-concept.
Asset type: one full-body front-RIGHT three-quarter MASTER REFERENCE for low-poly Blender modelling of a hero creature.

Attached image 1 is the approved alien family lineup (STYLE AND PALETTE ONLY). Attached image 2 is the approved Stalker concept: extract ONLY direction [1/2/3/4] and present it larger as ONE high-resolution portrait image. Preserve its proportions, head, eyes, limb lengths, plate shapes and any crimson feature exactly. This is the same creature presented larger, not a redesign.

Pose: neutral watchful standing pose, weight forward, head turned slightly toward the viewer, limbs clear of the body so every digit is countable. Camera on the creature's right-front. Eyes show their pale reflective eyeshine. Unsettling and eerie, never gory.

STYLE: grounded sci-fi creature, stylized-realistic believable anatomy covered by segmented organic chitin, lean tendons visible at joints. Clean flat-shaded faceted planes with crisp bevels, broad intentionally sculpted surfaces. Not cartoon, cute, toy-like, chunky, stacked blocks, robots, mechanical suits, photoreal skin, gore, gritty textured monster or excessive tiny detail. Palette only: deepest chitin #161214, near-black chitin #2B2326, lighter armor plates #4A3A40, joint and mouth flesh #5E2B3A, bone #C9BBA6, pale eyeshine #E8E0D2, optional small crimson glow #FF2A34 with #5A0C14 rims. No cyan, yellow, green, orange or blue glow.
BUILDABILITY: rigid armored segments with readable neck, waist, shoulder, elbow, wrist, hip, knee and ankle boundaries; armor ends before joint folds; every detail attached to its own segment. No hair, cloth, wings, tentacles, tubes, dangling or floating parts.
PRESENTATION: pale grey #E5E5E5 background, soft even light with enough fill that the dark body's planes stay readable, subtle contact shadow, 10 percent margin, no text, scenery or effects.
```

### S4. Orthographic views (run once per view)

Replace `[VIEW]` with `FRONT`, `LEFT SIDE`, `TOP` or `BACK`.

```text
Use case: identity-preserve / technical orthographic reference.
Asset type: one strict ORTHOGRAPHIC [VIEW] view of a creature for 1:1 low-poly Blender modelling.

Attached image 1 is the approved alien family lineup (style only). Attached image 2 is the approved Stalker master: this is the exact design. Attached image 3 is the approved concept. Reproduce the SAME creature with identical proportions, plates, digits and eyes, seen from directly [VIEW] with a true orthographic camera: no perspective, no foreshortening, no three-quarter turn.

Rest pose for modelling: if it stands upright, a T-pose with arms straight out to the sides and legs slightly apart; if it is a quadruped, standing level on all four legs, legs straight down and slightly apart so each is separately visible. Head facing straight forward, mouth closed, body centered. Same scale in every orthographic view.

STYLE: clean flat-shaded faceted planes with crisp bevels, flat untextured palette colors, no grime or photoreal texture. Palette only: #161214, #2B2326, #4A3A40, #5E2B3A, #C9BBA6, eyeshine #E8E0D2, crimson #FF2A34 with #5A0C14 rims where the master has it.
PRESENTATION: pale grey #E5E5E5 background, flat even light bright enough to read every plane of the dark body, no cast shadow, no text, labels, grid or measurements.
```

### S5. Key poses (run once per pose)

Strict orthographic LEFT SIDE views. Replace `[POSE]` with one line.

- `RIDGE WATCH: standing tall and perfectly still, head turned toward the viewer's side, the stance of something watching from far away.`
- `PROWL: low circling walk, mid-stride, head level and forward, body close to the ground.`
- `STALK: slow approach toward the right of the frame, head lowered and pushed forward, one forelimb lifted mid-step.`
- `LUNGE: launching forward toward the right of the frame, limbs reaching, mouth open, no gore.`
- `FLINCH FROM LIGHT: recoiling backward away from the right of the frame, forelimbs raised to shield the eyes, body twisted away.`
- `RETREAT: turning away to the left of the frame at speed, low to the ground.`

```text
Use case: identity-preserve / animation key pose.
Asset type: one strict ORTHOGRAPHIC LEFT SIDE key pose of a creature for game animation.

Attached image 1 is the approved alien family lineup (style only). Attached image 2 is the approved Stalker master and attached image 3 is its approved left orthographic view: this is the exact creature. Keep every proportion, plate, digit and eye identical; only the pose changes. True orthographic side camera, no perspective. Only the creature's own segments move at their joints; no new parts. Eerie, never gory.

POSE: [POSE]

Ground: a thin flat strip of grey lunar regolith under the feet only. No other scenery, light sources, particles or motion lines.
STYLE: clean flat-shaded faceted planes with crisp bevels, flat untextured palette colors. Palette only: #161214, #2B2326, #4A3A40, #5E2B3A, #C9BBA6, eyeshine #E8E0D2, crimson #FF2A34 with #5A0C14 rims where the master has it.
PRESENTATION: pale grey #E5E5E5 background, flat even light bright enough to read the dark body, full creature inside the frame with margin, no text or labels.
```
