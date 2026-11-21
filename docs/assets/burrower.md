# Burrower model and rig

The Burrower alien from [exploration-content](../specs/exploration-content.md#burrower-new-alien-and-alien-nest-new-site)
(phase 2, **not approved yet**). Art only so far: nothing is in Studio or the game.
Built 2026-11-18 with Claude through the live Blender MCP (session log 2026-11-18).

## Source

- The human generated the mesh with an image-to-3D tool from a reference image
  and imported it into Blender (chat, 2026-11-18). Reference prompts:
  [burrower-stalker-2026-11-18](../../assets/concepts/burrower-stalker-2026-11-18/prompts.md).
- Kept untouched and hidden in [burrower.blend](../../assets/models/burrower/burrower.blend)
  as `output_unwrapped`: 7,396 triangles, one baked material (base colour,
  metallic-roughness and normal maps, 2048 px, packed).

## Build

Run in Blender with `burrower.blend` open, in order:

```python
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\burrower\build_segments.py").read(), {"__name__": "__main__"})
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\burrower\build_rig.py").read(), {"__name__": "__main__"})
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\burrower\author_anims.py").read(), {"__name__": "__main__"})
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\burrower\author_crawl.py").read(), {"__name__": "__main__"})
```

- [build_segments.py](../../assets/models/burrower/build_segments.py) welds the
  UV-split vertices, scales the mesh to 8 studs long with its feet on the ground
  (2.97 studs tall, 4.86 wide including claws), decimates by half and runs the cut list.
- [segment_lib.py](../../assets/models/creature-kit/segment_lib.py) (shared creature kit) does each plane cut,
  refuses a cut whose loop doesn't close, and caps the cut faces. Caps use a
  flat, matte near-black texel of the baked texture (the jaw cap uses the
  inner-mouth red), so every part keeps one material.
- [build_rig.py](../../assets/models/burrower/build_rig.py) puts each part
  under a world-aligned empty at its joint pivot (the centre of its cut; the
  jaw hinge is set by hand) and writes
  [rig-Burrower.json](../../assets/models/burrower/rig-Burrower.json)
  (schema `creature-rig-1`).
- Axes match the alien kit: 1 Blender unit = 1 stud, +X right, -Y front, +Z up
  ([aliens brief](aliens.md#units-and-contract)).

## Parts (27) and joints (26)

| Group | Parts | Joints |
|---|---|---|
| Spine | Torso (root), Chest, Abdomen1–3, Tail1–2 | Root, Spine1–4, Tail1–2 (cuts in the gaps between back plates) |
| Head | Head, Jaw | Neck, JawHinge |
| Front arms | ArmUpper, ArmFore, Claws (×2) | Shoulder, Elbow, Wrist |
| Middle legs | MidThigh, MidShin, MidFoot (×2) | MidHip, MidKnee, MidAnkle |
| Rear legs | RearThigh, RearShin, RearFoot (×2) | RearHip, RearKnee, RearAnkle (rear hips hang from Abdomen3) |

5,958 triangles in total (`rig-Burrower.json`), under the aliens' 7,000 budget.
The three claws on each arm move as one part.

Previews: [exploded](../../assets/models/burrower/preview-exploded.png),
[test pose](../../assets/models/burrower/preview-test-pose.png) (jaw open, spine and tail curled, arms raised).

## Animations (2026-11-18)

Authored in [author_anims.py](../../assets/models/burrower/author_anims.py) as keyed
tracks plus additive wobble, sampled at 30 fps into
[anims/](../../assets/models/burrower/anims/) (schema `creature-anim-1`) and baked
into one Blender action per clip (`BUR_<clip>`). Timings follow the spec's
encounter: a 1.2 s bulge, damage on the eruption, 3 s exposed.

| Clip | Length | Loop | Marker | What it does |
|---|---|---|---|---|
| BuriedIdle | 3.0 s | yes | | Only the shell shows (top about 0.4 studs above the ground); slow breathing |
| Bulge | 1.2 s | no | | Rises under the surface with a tremor that builds; the head stays under |
| Erupt | 0.85 s | no | `Strike` 0.50 s | Squashes, bursts up at 35° with the jaw wide and claws forward, slams down, settles |
| ExposedIdle | 1.5 s | yes | | Dazed: low head, slack jaw, swaying; play twice for the 3 s window |
| Bite | 0.9 s | no | `Strike` 0.45 s | Rears back with the jaw wide, lunges low and snaps shut. Not in the spec; spare for later |
| DigAway | 1.15 s | no | | Rears, dives head first with the claws scrabbling and a tail flick, ends fully under |
| Death | 1.5 s | no | | Rears in pain, collapses rolling onto the side with the `_R` parts (its anatomical left; see the contract below), limbs splayed |
| Crawl | 0.4 s | yes | | The above-ground chase at 10 studs/s (added 2026-11-20, below) |

### Crawl (2026-11-20)

The chase clip for exploration phase 2 ([spec](../specs/exploration-phase-2.md), open
question 1, recommended answer approved 2026-11-20), authored with the creature kit in
[author_crawl.py](../../assets/models/burrower/author_crawl.py) and sampled at 60 fps
(the other clips are 30 fps). Look approved by the human in chat on 2026-11-20 ("Crawl looks
right"); preview [preview-crawl.mp4](../../assets/models/burrower/preview-crawl.mp4) from
[render_crawl_preview.py](../../assets/models/burrower/render_crawl_preview.py) (a checker
ground slides back at 10 studs/s).

- In place at 10 studs/s, a 0.4 s cycle, Movement priority. The legs reach through only
  about a stud at this body height (hip 0.87 studs up), so it scuttles: each limb is down for
  about a quarter of the cycle, in a wave gait running rear to front on each side, the sides
  half a cycle apart, so a limb is always down. Strokes: legs 0.95 studs, claws 0.9 (the
  elbow can't fold the claws closer in); the claws lift 0.5 studs as they reach.
- The body rides 0.22 studs below its rest pose, head up, jaw chattering, with a sideways
  wave down the abdomen and tail.
- Each foot and claw is placed by a two-joint solve in its parent's frame, with a turn
  about Z so the limb's plane passes through the target; the ankle or wrist holds the rest
  orientation in the world.
- Slip check (the kit's `report_slip`, as for the Stalker's walk): 0.75–1.24 studs/s
  (Stalker Prowl 0.8–1.1). Over the frames the gait has a limb planted: back-speed error
  0–0.04 studs/s, sideways drift 0–0.011 studs. The shins dip 0.007 studs below the ground at
  the end of a stroke; nothing else touches it. A review on 2026-11-20 caught the rear feet
  sliding 0.16 studs sideways (the spine's wave turning their parent); the Z turn fixed it.

Root motion is in the clips (`Root` `pos`): BuriedIdle sits at z −2.55 and
DigAway ends at z −4.5. Whether the game moves the model or lets the clip do it
is a phase-2 spec decision (verify). Preview: [preview-anims.mp4](../../assets/models/burrower/preview-anims.mp4), made by `render_preview.py` (headless), which
renders an encounter with a label per clip.

## Open (verify)

- Not this rig's job yet: the Roblox export. The alien kit's exporter is
  R15-only (`rig.py`); this rig needs its own Motor6D export and a root part
  for `EnemySystem`, decided when phase 2 is specced.
- The mesh isn't symmetric, so left and right cuts differ slightly
  (`build_segments.py` comments).
- The jaw cut runs through the sides of the mouth, so a thin red line shows
  on the cheeks when the jaw opens.
- The clips aren't exported to Roblox KeyframeSequences yet; that needs the
  Motor6D export above. The alien kit's `anim.py` XML writer is the model for it.
- Not checked: the clips on a phone or in Roblox, or how the Erupt `Strike`
  timing feels against the server's damage timing.
