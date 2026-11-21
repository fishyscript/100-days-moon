# Prompts for the models to make (2026-11-20)

One prompt per model for the human's 3D model generator, written by Claude from
[models-to-make](../../../docs/assets/models-to-make.md). Each prompt stands alone, because
generators don't remember earlier calls. Paste the **Prompt** block, and the **Avoid** block too if
the tool takes a negative prompt. The **After** notes are for scaling and fitting it in Studio.

Style sources:
- Aliens and the Nest: the approved alien family
  ([burrower-stalker prompts](../burrower-stalker-2026-11-18/prompts.md), "Shared style block").
- Machines and the shuttle: the camp-machine family ([poi-v4](../../../docs/assets/poi-v4.md),
  [shuttle](../../../docs/assets/shuttle-selene-12.md)).
- Lava Tube rock: the placeholder palette in `src/shared/Config/ExplorationPhase2Config.luau`.

You rejected blocky "made of Studio parts", soft rounded toy shapes and chunky looks
(asset feedback, 2026-10-18), so every prompt asks for clean, faceted, realistic-leaning shapes.

**Scale:** generators don't know studs. A player is 5 studs tall, so each prompt gives sizes in
"people". The After notes give the stud sizes to scale to.

No prompt is needed for:
- **the Repair Hammer display model**: reuse the hammer already in the game;
- **the Stalker**: it's already built in Blender (its image prompts are in the burrower-stalker
  file);
- **Stranded Excavator 05**: it's already modelled and only needs uploading.

---

## 1. Alien Nest mound

**Prompt**
```text
A large alien hive mound for a sci-fi survival game set on the Moon. A low, wide, roughly round dome of hardened dark-maroon alien resin and near-black chitin plates, growing out of grey moon rock. About 6 people wide and 1.5 people tall at the top. Thick ridged resin buttresses flow down its sides like roots into the ground. Clusters of smooth bone-white egg pods sit in hollows around the base. The top is an empty raised cradle, a shallow cup where a glowing orb will rest. Thin glowing crimson veins run along the resin seams toward the top. One side slopes gently enough to walk up. Stylized-realistic, clean sculpted faceted surfaces with crisp bevels, simple silhouette, game-ready low poly, single mesh, flat bottom.
```
**Avoid**
```text
cartoon, cute, toy-like, chunky, blocky, wet slime, goo, tentacles, hair, gore, photoreal, tiny noisy detail, floating parts, ground plane, text
```
**After:** scale to a 30 × 30 stud footprint, with the top cradle about 7 studs up. Keep the walkable
slope: players with melee weapons climb up to hit the core. Colours if the tool asks: chitin
#2B2326, resin #603A3E, dark resin #40262C, egg/bone #C9BBA6, glow #FF2A34.

## 2. Nest Core (three damage stages)

Generate all three with the same wording so they match. The game will swap between them as the core
loses health. That swap is a small code change, not built yet.

**Prompt, stage 1 (full health)**
```text
A glowing alien power core for a sci-fi game: a faceted crimson crystal orb, about as tall as a person's chest, held in a cage of curved near-black chitin ribs that grip it from below like fingers. The crystal glows bright crimson from inside, with darker crimson at the facet edges. Stylized-realistic, clean faceted planes with crisp bevels, simple readable silhouette, game-ready low poly, single object, no base.
```
**Prompt, stage 2 (damaged)**
```text
A glowing alien power core for a sci-fi game: a faceted crimson crystal orb, about as tall as a person's chest, held in a cage of curved near-black chitin ribs that grip it from below like fingers. The crystal is cracked: deep jagged fractures across its surface glow brighter than the rest, two facets are chipped away, and one rib is snapped. Stylized-realistic, clean faceted planes with crisp bevels, game-ready low poly, single object, no base.
```
**Prompt, stage 3 (nearly destroyed)**
```text
A glowing alien power core for a sci-fi game: a faceted crimson crystal orb, about as tall as a person's chest, held in a cage of curved near-black chitin ribs. It is nearly destroyed: a third of the crystal shell is broken away, exposing a dim flickering crimson heart, wide glowing cracks over the rest, and half the ribs are snapped or bent outward. Stylized-realistic, clean faceted planes with crisp bevels, game-ready low poly, single object, no base.
```
**Avoid (all three)**
```text
cartoon, cute, toy-like, chunky, blocky, robot, machinery, wires, cyan, blue, green, yellow glow, gore, floating shards, ground plane, text
```
**After:** scale to about 4.5 studs across so it sits in the mound's cradle. It installs as
`ServerStorage.Assets.Enemies.NestCore`. Glow colours: #FF2A34 with dark rims #5A0C14.

## 3. Lava Tube kit (four pieces)

All four share one tunnel cross-section so they join. Generate them one at a time with the shared
look in every prompt.

**Prompt, piece A: entrance**
```text
The entrance to a lunar lava tube for a sci-fi game: a dark arched cave mouth opening into the side of a low rocky lunar hill. The opening is about 3 people wide and 2 people tall, with a slightly collapsed rocky arch. A gentle ramp of rubble and grey moon dust slopes down from the surface onto a flat tunnel floor just inside. A few loose boulders at the sides. Dark grey basalt with smooth ropy lava-flow ridges and some lighter grey cooled-lava ledges. Hollow and open at the back so it continues into a tunnel. Stylized-realistic, clean faceted rock with crisp bevels, game-ready low poly.
```
**Prompt, piece B: straight tunnel**
```text
A straight section of a lunar lava tube for a sci-fi game, seen as a hollow tunnel piece open at both ends: a smooth rounded arched ceiling about 2 people tall and a flat, easy-to-walk floor about 3 people wide, about 3 people long. Dark grey basalt walls with smooth ropy lava-flow ridges, a few lighter grey cooled-lava ledges along the walls, a thin layer of grey dust on the floor. Thick solid walls with the outside left rough and simple. Stylized-realistic, clean faceted rock with crisp bevels, game-ready low poly.
```
**Prompt, piece C: bend**
```text
A curved section of a lunar lava tube for a sci-fi game, a hollow tunnel piece open at both ends that turns 45 degrees: a smooth rounded arched ceiling about 2 people tall and a flat, easy-to-walk floor about 3 people wide. Dark grey basalt walls with smooth ropy lava-flow ridges that follow the curve, a few lighter grey cooled-lava ledges, grey dust on the floor. Thick solid walls with the outside left rough and simple. Stylized-realistic, clean faceted rock with crisp bevels, game-ready low poly.
```
**Prompt, piece D: end chamber**
```text
The dead-end chamber at the back of a lunar lava tube for a sci-fi game: a wider rounded cavern open at the front where the tunnel joins, about 4 people wide, 2 people tall and 4 people deep, with a domed basalt ceiling and a flat floor with clear space along both side walls. In the back wall, a narrow vertical crack leaks a faint cyan-blue glowing haze of air. Dark grey basalt with smooth ropy lava-flow ridges and lighter grey cooled-lava ledges, grey dust on the floor. Stylized-realistic, clean faceted rock with crisp bevels, game-ready low poly.
```
**Avoid (all four)**
```text
cartoon, toy-like, chunky, blocky, stalactites, crystals, glowing lava, fire, water, plants, machinery, closed ends, ground plane, text
```
**After:**
- The whole site must fit 26 × 64 studs, with about 10–11 studs of headroom and a tunnel about 14
  studs wide.
- The end chamber must be at least 18 studs wide: six small ore rocks line its walls with a walkway
  between them, plus a supply cache and the vent.
- At most 40 parts and 40 colliders. I'll add simple box colliders for the roof and walls; the air
  pocket and the camera read them.
- The vent's crack sits at the back, about 3 studs to one side of centre. Colours: basalt #4A4846,
  light basalt #686460, rubble #5C5650, vent glow #5BF2FA.

## 4. Intro fireball (the falling shuttle wreck)

In the run intro the Selene 12 shuttle is hit and falls, burning, to the horizon. Today a plain
sphere stands in. It's seen far away and moving, so it needs a strong shape, not detail. The fire and
smoke trail are effects I'll add, not part of the model.

**Prompt**
```text
The broken rear half of a long sleek lunar shuttle, falling: sand-colored hull panels over a sage-green lower skirt, charcoal frame lines and one faded orange stripe along the side, two small engine pods at the back. The front end is torn off, with a jagged ripped edge, bent frame ribs sticking out and loose hull panels peeling back. The hull near the torn edge is scorched black and glowing orange-hot. Realistic-leaning clean sci-fi hard-surface with panel seams, crisp edges, simple strong silhouette, game-ready low poly, single object.
```
**Avoid**
```text
cartoon, toy-like, chunky, rounded blobby shapes, stacked boxes, fire, smoke, flames, people, ground, text
```
**After:** about 20–30 studs long; I'll attach the fire trail. Hull colours: sand #B4A186, sage
#737A65, charcoal #3B3F42.

## 5. Astronaut get-up animation

This one is an animation, not a model: use an animation generator, or keyframe it. The rescued
astronaut is dropped at camp as a limp ragdoll, then gets up.

**Prompt**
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
