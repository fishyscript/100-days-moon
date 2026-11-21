# Prompts for the models to make (2026-11-20)

Two prompts per model for the human's tools, written by Claude from
[models-to-make](../../../docs/assets/models-to-make.md):
1. **Image prompt:** makes a clean reference image in an image generator.
2. **Model prompt:** goes to the 3D model generator with that image attached.

Every prompt stands alone, because the tools don't remember earlier calls. Sizes are given in
"people", since the tools don't know studs (a player is 5 studs tall). The **After** notes give the
stud sizes to scale to in Studio.

**Optional style references to attach to the image prompts:**
- Nest and Core: [the alien lineup](../aliens-2026-10-24/lineup.png), the approved alien family.
- Shuttle wreck: [the shuttle sheet](../../models/shuttle-selene-12/sheet.png), the intact Selene 12.

Style sources: the alien family's style block
([burrower-stalker prompts](../burrower-stalker-2026-11-18/prompts.md)), the camp-machine family
([poi-v4](../../../docs/assets/poi-v4.md), [shuttle](../../../docs/assets/shuttle-selene-12.md)) and
the placeholder palette in `src/shared/Config/ExplorationPhase2Config.luau`. Every prompt steers away
from the looks you rejected on 2026-10-18: blocky parts, soft toy shapes and chunky proportions.

No prompts are needed for:
- **the Repair Hammer display model**: reuse the in-game hammer;
- **the Stalker**: already built in Blender;
- **Stranded Excavator 05**: already modelled, only needs uploading.

The **astronaut get-up animation** is an animation, so it has one text prompt only (section 5).

---

## 1. Alien Nest mound

**Image prompt**
```text
Concept reference image of a large alien hive mound for a sci-fi survival game set on the Moon. A low, wide, roughly round dome of hardened dark-maroon alien resin and near-black chitin plates growing out of grey moon rock, about 6 people wide and 1.5 people tall at the top. Thick ridged resin buttresses flow down its sides like roots into the ground. Clusters of smooth bone-white egg pods sit in hollows around the base. On top, an empty raised cradle: a shallow cup where a glowing orb will rest, shown empty. Thin glowing crimson veins run along the resin seams toward the top. One side has a gentle slope a person could walk up.
Style: grounded sci-fi, stylized-realistic, clean flat-shaded faceted surfaces with crisp bevels, broad sculpted shapes, a simple silhouette that reads from far away. Colours only: near-black chitin, dark-maroon resin, bone-white, grey rock, glowing crimson. Not cartoon, cute, toy-like, chunky, slime, tentacles or gore.
Presentation: the mound alone, centered, front-right three-quarter view from slightly above, whole object in frame with margin on every side, plain pale grey background, soft even studio light, faint contact shadow, no scenery, no people, no text.
```
**Model prompt**
```text
3D model of the alien hive mound in the attached image, matching its shape, proportions and colours. Keep the empty cup on top and the gentle walkable slope on one side. Game-ready low poly, clean topology, single mesh, PBR textures, flat bottom, no ground plane or base.
```
**After:** scale to a 30 × 30 stud footprint, with the top cup about 7 studs up. Colours: chitin
#2B2326, resin #603A3E, dark resin #40262C, egg/bone #C9BBA6, glow #FF2A34.

## 2. Nest Core (three damage stages)

Make the stage 1 image first, then attach it to the stage 2 and 3 image prompts so all three match.
The game swaps between them as the core loses health (a small code change, not built yet).

**Image prompt, stage 1 (full health)**
```text
Concept reference image of a glowing alien power core for a sci-fi game: a faceted crimson crystal orb, about as tall as a person's chest, held in a cage of curved near-black chitin ribs that grip it from below like fingers. The crystal glows bright crimson from inside, with darker crimson at the facet edges.
Style: grounded sci-fi, stylized-realistic, clean flat-shaded faceted planes with crisp bevels, simple readable silhouette. Colours only: near-black chitin, glowing crimson, dark crimson. No cyan, blue, green or yellow glow. Not cartoon, cute, toy-like, chunky, robotic or mechanical.
Presentation: the core alone, centered, front-right three-quarter view from slightly above, whole object in frame with margin on every side, plain pale grey background, soft even studio light, faint contact shadow, no scenery, no text.
```
**Image prompt, stage 2 (damaged)**
```text
The attached image is the approved alien power core. Show the SAME core, with the same shape, rib cage, camera angle, colours and background, now damaged: deep jagged fractures across the crimson crystal glow brighter than the rest, two facets are chipped away, and one chitin rib is snapped. Stylized-realistic, clean faceted planes with crisp bevels, plain pale grey background, soft even light, no scenery, no text.
```
**Image prompt, stage 3 (nearly destroyed)**
```text
The attached image is the approved alien power core. Show the SAME core, with the same shape, rib cage, camera angle, colours and background, now nearly destroyed: a third of the crystal shell is broken away, exposing a dim flickering crimson heart, wide glowing cracks cover the rest, and half the chitin ribs are snapped or bent outward. No loose shards floating. Stylized-realistic, clean faceted planes with crisp bevels, plain pale grey background, soft even light, no scenery, no text.
```
**Model prompt (use for each stage, attaching that stage's image)**
```text
3D model of the alien power core in the attached image, matching its shape, proportions, cracks and colours exactly. The crystal orb and its rib cage are one object. Game-ready low poly, clean topology, single mesh, PBR textures with the crimson glow as emissive, no base or ground plane.
```
**After:** scale to about 4.5 studs across so it sits in the mound's cup. It installs as
`ServerStorage.Assets.Enemies.NestCore`. Glow #FF2A34, dark rims #5A0C14.

## 3. Lava Tube kit (four pieces)

Make the entrance image first, then attach it to the other three image prompts so the rock and the
tunnel size match. Image-to-3D tools can close up hollow shapes: if a piece comes back with its ends
sealed, cut them open in Blender.

**Image prompt, piece A: entrance**
```text
Concept reference image of the entrance to a lunar lava tube for a sci-fi game: a dark arched cave mouth opening into the side of a low rocky lunar hill. The opening is about 3 people wide and 2 people tall, with a slightly collapsed rocky arch. A gentle ramp of rubble and grey moon dust slopes down from the surface onto a flat tunnel floor just inside. A few loose boulders at the sides.
Style: stylized-realistic, clean faceted rock with crisp bevels, broad simple shapes. Dark grey basalt with smooth ropy lava-flow ridges, lighter grey cooled-lava ledges, grey moon dust. Not cartoon, toy-like, chunky or blocky; no crystals, stalactites, glowing lava or plants.
Presentation: the entrance piece alone, centered, front-right three-quarter view from slightly above looking into the mouth, whole piece in frame with margin, plain pale grey background, soft even studio light, no scenery, no people, no text.
```
**Image prompt, piece B: straight tunnel**
```text
The attached image is the approved lava tube entrance: match its rock style, colours and tunnel size exactly. Concept reference image of a straight section of the same lunar lava tube: a hollow tunnel piece open at both ends, with a smooth rounded arched ceiling about 2 people tall, a flat easy-to-walk floor about 3 people wide, and about 3 people long. Dark grey basalt walls with ropy lava-flow ridges, a few lighter grey ledges along the walls, a thin layer of grey dust on the floor. Thick walls, with the outside rough and simple.
Presentation: the piece alone, three-quarter view from slightly above looking into one open end so the hollow inside and the floor show, whole piece in frame, plain pale grey background, soft even light, no scenery, no text.
```
**Image prompt, piece C: bend**
```text
The attached image is the approved lava tube entrance: match its rock style, colours and tunnel size exactly. Concept reference image of a curved section of the same lunar lava tube: a hollow tunnel piece open at both ends that turns 45 degrees, with a smooth rounded arched ceiling about 2 people tall and a flat easy-to-walk floor about 3 people wide. Dark grey basalt walls with ropy lava-flow ridges following the curve, a few lighter grey ledges, grey dust on the floor. Thick walls, with the outside rough and simple.
Presentation: the piece alone, three-quarter view from slightly above looking into one open end so the curve and the floor show, whole piece in frame, plain pale grey background, soft even light, no scenery, no text.
```
**Image prompt, piece D: end chamber**
```text
The attached image is the approved lava tube entrance: match its rock style, colours and tunnel size exactly. Concept reference image of the dead-end chamber at the back of the same lunar lava tube: a wider rounded cavern open at the front where the tunnel joins, about 4 people wide, 2 people tall and 4 people deep, with a domed basalt ceiling and a flat floor with clear space along both side walls. In the back wall, a narrow vertical crack leaks a faint cyan-blue glowing haze of air. Dark grey basalt with ropy lava-flow ridges, lighter grey ledges, grey dust on the floor.
Presentation: the chamber alone, three-quarter view from slightly above looking in through its open front so the floor, walls and the glowing crack show, whole piece in frame, plain pale grey background, soft even light, no scenery, no text.
```
**Model prompt (use for each piece, attaching that piece's image)**
```text
3D model of the lava tube piece in the attached image, matching its shape, proportions and rock colours. It must stay hollow: keep every open end open, a flat walkable floor inside, thick walls, and a simple rough outside. Game-ready low poly, clean topology, single mesh, PBR textures, no ground plane or base.
```
**After:**
- The whole site must fit 26 × 64 studs, with about 10–11 studs of headroom and a tunnel about 14
  studs wide. The end chamber needs at least 18 studs of width for six small ore rocks, a supply
  cache and the vent.
- At most 40 parts and 40 colliders; I'll add the box colliders for the roof and walls.
- The vent crack sits at the back, about 3 studs to one side of centre. Colours: basalt #4A4846,
  light basalt #686460, rubble #5C5650, vent glow #5BF2FA.

**One-piece alternative (the one used)**

The human made the tube as one model instead of the kit, with this text-to-3D prompt (no image),
target about 15,000 triangles and 1024 px textures:
```text
A lunar lava tube cave for a sci-fi survival game, made as one long hollow rock tunnel a player can walk inside. A low rocky hill about 13 people long and 5 people wide. At the front, a dark arched cave mouth about 3 people wide and 2 people tall, with a gentle rubble ramp down onto a flat floor. Inside, a straight tunnel with a smooth rounded arched ceiling about 2 people tall and a flat walkable floor about 3 people wide, opening at the back into a domed dead-end chamber about 4 people wide. A narrow crack in the back wall glows faint cyan. Dark grey basalt with smooth ropy lava-flow ridges, lighter grey ledges, grey dust on the floor. Hollow inside with thick walls, open only at the front. Stylized-realistic, clean faceted rock with crisp bevels, game-ready low poly, flat bottom.
```
It came back as a cutaway, with one wall and half the roof missing for about 30 studs, and too small
inside. Claude repaired it in Blender: [lava-tube.md](../../../docs/assets/lava-tube.md).

## 4. Intro fireball (the falling shuttle wreck)

The fire and smoke trail are effects I'll add, so both prompts leave them out of the model.

**Image prompt**
```text
Concept reference image of the broken rear half of a long sleek lunar shuttle for a sci-fi game. If an image is attached, it is the intact shuttle: match its hull shape, panel lines and colours. Sand-colored hull panels over a sage-green lower skirt, charcoal frame lines and one faded orange stripe along the side, two small engine pods at the back. The front end is torn off, with a jagged ripped edge, bent frame ribs sticking out and loose hull panels peeling back. The hull near the torn edge is scorched black and glowing orange-hot.
Style: realistic-leaning clean sci-fi hard-surface, one continuous hull skin with panel seams, crisp edges, long proportions, thin details. Not cartoon, toy-like, chunky, rounded blobby shapes or stacked boxes. No fire, smoke or flames.
Presentation: the wreck alone, centered, side three-quarter view from slightly above showing the torn end, whole object in frame with margin, plain pale grey background, soft even studio light, no scenery, no people, no text.
```
**Model prompt**
```text
3D model of the broken shuttle section in the attached image, matching its hull shape, torn edge, panel lines and colours. No fire or smoke. Game-ready low poly, clean topology, single mesh, PBR textures with the orange-hot scorch as emissive, no ground plane.
```
**After:** sized for the sky shot's near stage (`RUN_INTRO.SKY_STAGE.NEAR_SCALE` 0.12), like the
5-stud fireball stand-in it replaces: about 5 studs long, not the ship's real size (corrected
2026-11-21; this note first said 20–30 studs). The fire trail attaches in code. Hull colours: sand
#B4A186, sage #737A65, charcoal #3B3F42. Made and cleaned:
[intro-shuttle-wreck.md](../../../docs/assets/intro-shuttle-wreck.md).

## 5. Astronaut get-up animation (text only)

The rescued astronaut is dropped at camp as a limp ragdoll, then gets up. This goes to an animation
generator; there's no image or model step.

```text
An exhausted astronaut in a bulky spacesuit lies on their back on the ground, rolls onto their side, pushes up onto one knee with a hand on the ground, rests a hand on the raised knee for a beat, then stands up and straightens into a relaxed standing pose. Slightly slow and floaty, as in low lunar gravity. About 2.5 seconds, no looping, ends on a neutral standing pose. R15 humanoid rig.
```
**After:** upload it, and its ID goes in `RECOVERY_ANIMATION_ID` (`GameConfig.luau`, read by
RescueSystem).

## Optional

- **Player animation set:** run, jump, crouch, interact, damage, death, climb and swim, if you want
  to replace Roblox's defaults. Ask, and I'll write one prompt per clip.
- **Intro "crew looks up" pose:** a crew member tips their helmet up to watch the sky. Cut it if the
  idle reads well enough.
