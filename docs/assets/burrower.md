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
```

- [build_segments.py](../../assets/models/burrower/build_segments.py) welds the
  UV-split vertices, scales the mesh to 8 studs long with its feet on the ground
  (2.97 studs tall, 4.86 wide including claws), decimates by half and runs the cut list.
- [segment_lib.py](../../assets/models/burrower/segment_lib.py) does each plane cut,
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

## Open (verify)

- Not this rig's job yet: the Roblox export. The alien kit's exporter is
  R15-only (`rig.py`); this rig needs its own Motor6D export and a root part
  for `EnemySystem`, decided when phase 2 is specced.
- The mesh isn't symmetric, so left and right cuts differ slightly
  (`build_segments.py` comments).
- The jaw cut runs through the sides of the mouth, so a thin red line shows
  on the cheeks when the jaw opens.
- No animations yet. The spec's clips: buried idle, bulge, erupt, bite,
  exposed idle (3 s), dig away.
