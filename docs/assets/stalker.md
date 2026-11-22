# Stalker model, rig and animations

The Stalker from [exploration-content](../specs/exploration-content.md#phase-3-the-stalker)
(phase 3, **not approved yet**): an unkillable creature that circles outside the
air, hunts lone players and is stunned by a Flare. Art only so far: nothing is
in Studio or the game. Built 2026-11-18 with Claude in the live Blender
(session log 2026-11-18).

## Source

- The human generated the mesh with an image-to-3D tool from the "Long Watcher"
  reference prompt ([burrower-stalker-2026-11-18](../../assets/concepts/burrower-stalker-2026-11-18/prompts.md))
  and imported it into Blender (chat, 2026-11-18).
- Kept untouched and hidden in [stalker.blend](../../assets/models/stalker/stalker.blend)
  as `output_source`: 7,373 triangles, one baked material (2048 px maps,
  packed), already modelled as armour segments with maroon joint bands.
  [setup_source.py](../../assets/models/stalker/setup_source.py) made the file a
  normal scene around it.

## Build

Run in Blender with `stalker.blend` open, in order:

```python
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\stalker\build_segments.py").read(), {"__name__": "__main__"})
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\stalker\build_rig.py").read(), {"__name__": "__main__"})
exec(open(r"C:\Users\sreek\100-days-moon\assets\models\stalker\author_anims.py").read(), {"__name__": "__main__"})
```

- [build_segments.py](../../assets/models/stalker/build_segments.py): weld,
  scale to **10 studs tall** (twice a player, per the concept prompt; one
  constant, `HEIGHT_STUDS`), feet on the ground, facing -Y, decimate, then cut.
  Joint band centres were found by grouping maroon-textured vertices; every
  plane sits just past a band where a section scan gives one closed loop. Caps
  use a matte maroon texel, so a bent joint shows band colour.
- [build_rig.py](../../assets/models/stalker/build_rig.py): empties at each
  pivot (cut centres; shoulders and hips at their band centres), writes
  [rig-Stalker.json](../../assets/models/stalker/rig-Stalker.json).
- Shared tools in [creature-kit](../../assets/models/creature-kit/):
  `segment_lib` (cuts), `rig_lib` (empties rig), `anim_lib` (clips, grounding,
  foot-slip report), `views` (grid renders), `preview` (chunked preview video).

## Parts (24) and joints (24)

| Group | Parts | Joints |
|---|---|---|
| Body | LowerTorso (root), UpperTorso, Neck, Head | Root, Waist, Neck, HeadTilt |
| Arms (×2) | ArmUpper, ArmLower, Hand, Finger1, Finger2, Thumb | Shoulder, Elbow, Wrist, Finger1, Finger2, Thumb |
| Legs (×2) | Thigh, Shin, Shank (long foot bone), Foot | Hip, Knee, Ankle, Toe |

6,335 triangles in total, under the aliens' 7,000 budget.

## Animations

Authored in [author_anims.py](../../assets/models/stalker/author_anims.py),
sampled at 30 fps into [anims/](../../assets/models/stalker/anims/) (schema
`creature-anim-1`), baked as actions `STK_<clip>`. Preview:
[preview-anims.mp4](../../assets/models/stalker/preview-anims.mp4).

| Clip | Length | Loop | Notes |
|---|---|---|---|
| Watch | 4.0 s | yes | Ridge idle: slight hunch, breathing, a slow head tilt, one claw twitch per hand |
| Prowl | 1.3 s | yes | Circling walk, 6 studs/s |
| Stalk | 2.2 s | yes | Low creep with the claws raised, 2.5 studs/s |
| Lunge | 1.15 s | no | `Strike` marker at 0.55 s: rears with the claws spread, slashes forward 2.2 studs, recovers to the creep |
| Stunned | 2.0 s | no | Flare reaction: recoils with the arms over its face, cowers trembling, recovers |
| Flee | 0.72 s | yes | Hunched loping run, 13 studs/s |

- Walks are in place with the stride matched to the speed above; the root is
  grounded every frame so the lowest foot touches the ground. Planted-foot slip
  (anim_lib report): Prowl 0.8–1.1, Stalk 0.8, Flee about 3.5 studs/s, mostly
  at contact frames.
- Claws stay above the ground in every clip except grazes of up to 0.07 studs
  in Watch and Prowl.
- Legs use a linear stance sweep and a Hermite swing that lands at the planted
  speed, so the foot doesn't skate at contact.

## Reference still

[render_beauty.py](../../assets/models/stalker/render_beauty.py) renders the rest pose
headless (no live Blender needed) to `beauty-three-quarter.png`: 1024x1280, transparent
background, front three-quarter view, EEVEE, about 90 seconds. It adds a camera and
lights only in memory, so `stalker.blend` isn't changed.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b assets\models\stalker\stalker.blend --python assets\models\stalker\render_beauty.py
```

`tools/forgegui/prep_refs.ps1` flattens it into the ForgeGUI reference `stalker` (see
[forgegui-references](forgegui-references.md)). First used for the event teaser
thumbnail, 2026-11-22.

## Open (verify)

- **Not exported to Roblox.** Like the Burrower, it needs a Motor6D export for
  a non-R15 rig; that and the root part for `EnemySystem` belong in the
  phase-3 spec.
- Walk speeds (6 / 2.5 / 13) are placeholders until the spec sets them.
- The mesh isn't symmetric; left and right cuts were measured separately.
- Not checked on a phone or in Roblox; clip-to-clip blending is untested (the
  preview cuts straight between clips).
