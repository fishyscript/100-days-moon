# Burrower model and rig

The Burrower alien from [exploration-content](../specs/exploration-content.md#burrower-new-alien-and-alien-nest-new-site)
(phase 2; the [exploration phase 2 spec](../specs/exploration-phase-2.md) was approved
2026-11-20). Installed in the game dev place as a template on 2026-11-20 (Roblox contract
below); not wired into the game yet.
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
| DigAway | 1.15 s authored, 1.133 s sampled | no | | Rears, dives head first with the claws scrabbling and a tail flick, ends fully under |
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
DigAway is authored to end at z −4.5 at 1.15 s, but its last sample is 1.133 s at z −4.16
(see Open; the body is still fully under). Whether the game moves the model or lets the clip do it
is decided in the phase 2 spec: the server holds the root part on the ground and
the clips' vertical motion plays on `Root` (contract below). Preview: [preview-anims.mp4](../../assets/models/burrower/preview-anims.mp4), made by `render_preview.py` (headless), which
renders an encounter with a label per clip.

## Roblox contract (2026-11-20)

Step 1 of the approved [exploration phase 2 spec](../specs/exploration-phase-2.md#build-order)
("Burrower export and install"). Built by
[build_creature_export.py](../../tools/model-install/build_creature_export.py) from
[rig-Burrower.json](../../assets/models/burrower/rig-Burrower.json) and the clip JSON;
installed by [install_creature.luau](../../tools/model-install/install_creature.luau)
with [burrower-install-spec.json](../../tools/model-install/burrower-install-spec.json).
Code that drives it (`GameConfig`, `EnemySystem`) is the main session's step, not here.

### Template

- **Path:** `ServerStorage.Assets.Enemies.BurrowerAlien` in the game dev place
  (114300851838412). A previous template of that name would move to
  `ServerStorage.ModelBackups.BurrowerAlien_Pre.BurrowerAlien`.
- **Model:** built at the origin with its feet on y = 0, facing −Z (`FrontAxis` attribute),
  like the aliens. Attributes: `SourceFBX`, `SourceAssetId`, `RigSchema = "creature-rig-1"`,
  `FrontAxis`, `CreatureSpecId`, `Brief`.
- **Humanoid:** `RigType` R15, `HipHeight` 0, `RequiresNeck` false, `BreakJointsOnDeath`
  false, name and health displays off; an `Animator` under it.
- **`HumanoidRootPart`** (`PrimaryPart`): an invisible Part lying on the ground under the
  body, **2.66 × 1 × 8 studs** (X width × Y height × Z length: the footprint of the
  centre-line parts, head tip to tail tip), centre (0, 0.5, 0.002), so its bottom face is the
  ground. Unanchored, `CanCollide` false, `CanQuery`/`CanTouch` true, not massless. With
  `HipHeight` 0 the Humanoid keeps that bottom face on the floor; the server anchors it while
  Hidden, Dive or Bulge (spec).
- **Parts:** 27 MeshParts named after the rig parts: `Torso`, `Chest`, `Head`, `Jaw`,
  `Abdomen1`–`Abdomen3`, `Tail1`, `Tail2`, and per side `ArmUpper`, `ArmFore`, `Claws`,
  `MidThigh`, `MidShin`, `MidFoot`, `RearThigh`, `RearShin`, `RearFoot` with `_R`/`_L`.
  Unanchored, massless, `CanCollide` false, `CanQuery`/`CanTouch` true, `CollisionFidelity`
  Hull. **Nothing collides**: the clips sink the body underground (BuriedIdle, Bulge, the
  start of Erupt, DigAway), and a colliding part there would shove the assembly. Hits are
  queries. 6,754 triangles; 4.86 × 2.97 × 8.0 studs at rest.
- **Material:** one texture set on every part through each part's `SurfaceAppearance`
  (`ColorMap`, `MetalnessMap`, `NormalMap`, `RoughnessMap`; 1024 px, split from the baked
  glTF-style maps by [export_fbx.py](../../assets/models/creature-kit/export_fbx.py)). No
  emissive map.
- **Sides:** `_R` is the Blender +X side, which is the creature's **left** (Roblox −X when
  it faces −Z). The aliens' `Right*` parts are on their anatomical right. Code that picks a
  claw by side should know this; Death rolls onto the `_R` side.

### Motor6Ds (27, named after the joints, parented to Part0)

C0 and C1 sit at the pivot with **no rotation** (`C0 = Part0.CFrame:ToObjectSpace(CFrame.new(pivot))`,
likewise C1): the joint frames are world-aligned at rest, which the clips assume. `Root`
drives the torso from the ground-level root part, so the clips' vertical root motion plays on
that joint while the root part stays on the ground. Pivots in Roblox studs at rest:

| Motor6D | Part0 | Part1 | Pivot (x, y, z) |
|---|---|---|---|
| `Root` | HumanoidRootPart | Torso | 0.000, 1.675, -0.119 |
| `Spine1` | Torso | Chest | 0.032, 1.675, -0.752 |
| `Neck` | Chest | Head | 0.014, 2.076, -2.020 |
| `JawHinge` | Head | Jaw | 0.000, 1.700, -2.150 |
| `Spine2` | Torso | Abdomen1 | 0.022, 1.535, 0.300 |
| `Spine3` | Abdomen1 | Abdomen2 | 0.034, 1.446, 1.200 |
| `Spine4` | Abdomen2 | Abdomen3 | 0.013, 1.259, 1.850 |
| `Tail1` | Abdomen3 | Tail1 | 0.018, 1.102, 2.550 |
| `Tail2` | Tail1 | Tail2 | 0.018, 0.927, 3.100 |
| `Shoulder_R` | Chest | ArmUpper_R | -1.150, 1.243, -1.520 |
| `Elbow_R` | ArmUpper_R | ArmFore_R | -1.533, 0.887, -1.900 |
| `Wrist_R` | ArmFore_R | Claws_R | -1.717, 0.519, -3.160 |
| `MidHip_R` | Torso | MidThigh_R | -1.073, 0.873, 0.313 |
| `MidKnee_R` | MidThigh_R | MidShin_R | -1.284, 0.520, 0.163 |
| `MidAnkle_R` | MidShin_R | MidFoot_R | -1.220, 0.220, 0.322 |
| `RearHip_R` | Abdomen3 | RearThigh_R | -0.893, 0.793, 1.889 |
| `RearKnee_R` | RearThigh_R | RearShin_R | -1.043, 0.520, 1.906 |
| `RearAnkle_R` | RearShin_R | RearFoot_R | -1.083, 0.220, 2.186 |
| `Shoulder_L` | Chest | ArmUpper_L | 1.150, 1.311, -1.468 |
| `Elbow_L` | ArmUpper_L | ArmFore_L | 1.508, 0.961, -1.850 |
| `Wrist_L` | ArmFore_L | Claws_L | 1.826, 0.518, -3.159 |
| `MidHip_L` | Torso | MidThigh_L | 1.102, 0.902, 0.343 |
| `MidKnee_L` | MidThigh_L | MidShin_L | 1.312, 0.520, 0.156 |
| `MidAnkle_L` | MidShin_L | MidFoot_L | 1.273, 0.220, 0.325 |
| `RearHip_L` | Abdomen3 | RearThigh_L | 0.944, 0.844, 1.901 |
| `RearKnee_L` | RearThigh_L | RearShin_L | 1.103, 0.520, 1.921 |
| `RearAnkle_L` | RearShin_L | RearFoot_L | 1.144, 0.220, 2.181 |

### Clips (Animation assets, group 751477154)

Uploaded by the human on 2026-11-20 with `upload_fbx_open_cloud.py --animations`
(`tools/model-install/uploaded-assets.json`, keys `Burrower/<clip>`). Model asset
**105102800964875**.

| Clip | Animation ID | Length | Loop | Priority | Markers |
|---|---|---|---|---|---|
| BuriedIdle | 109702080648794 | 3.0 s | yes | Idle | |
| Bulge | 73419927233983 | 1.2 s | no | Action | |
| Erupt | 95668543316973 | 0.85 s | no | Action | `Strike` 0.50 s |
| ExposedIdle | 87253071793232 | 1.5 s | yes | Idle | |
| Bite | 127298306902365 | 0.9 s | no | Action | `Strike` 0.45 s |
| DigAway | 98916852449754 | 1.133 s | no | Action | |
| Death | 90060638004688 | 1.5 s | no | Action | |
| Crawl | 101649494467355 | 0.4 s | yes | Movement | |

- **Markers** are `KeyframeMarker`s named `Strike` (empty `Value`), read with
  `AnimationTrack:GetMarkerReachedSignal("Strike")`. The marker keyframe is interpolated at
  the authored time, so it doesn't move to the nearest sample.
- **Root motion** plays on `Root` (Roblox y = Blender z): BuriedIdle holds the body 2.55 studs
  down, Bulge rises to 2.25 down, Erupt starts there and settles 0.12 down, DigAway ends 4.16
  down (every part below the ground line), Crawl rides 0.22 down. The root part never moves with the clips.
- **Crawl** is in place at 10 studs/s: at `WalkSpeed` 10 the planted feet don't slide; at
  another speed, scale it with `AdjustSpeed(walkSpeed / 10)`.
- Every keyframe holds every joint (Weight 1, Linear easing). Samples that Roblox's
  interpolation reproduces within 0.5° and 0.005 studs were dropped (BuriedIdle keeps 6 of
  91, Crawl and Bulge keep all).

### Checks

- Offline (`build_creature_export.py`): an unreduced copy of each sequence, posed by the
  Motor6D rule, matches Blender's own posed parts
  ([pose-reference.json](../../assets/models/burrower/anims/pose-reference.json), from
  [pose_reference.py](../../assets/models/creature-kit/pose_reference.py)) within 0.0015° and
  0.0003 studs; a wrong Euler order fails it by 27–53°. The written (reduced) files match the
  tool's own forward kinematics at every kept key within 0.00001°.
- In Studio (Edit mode, 2026-11-20, [check_creature_poses.luau](../../tools/model-install/check_creature_poses.luau)):
  a clone of the installed template played the **uploaded** clips with
  `Animator:StepAnimations`. Every part matched Blender's pose within 0.06° and 0.0004 studs
  at Crawl 0.1 s, Death 1.5 s (rolled over) and DigAway's last frame (1.133 s, 4.16 studs down), both as
  the engine placed the parts and by the Motor6D rule from each joint's Transform. `Strike`
  read back at 0.500 s (Erupt) and 0.450 s (Bite). The first DigAway sample in one batch
  came back unposed (78° off); re-run on its own, the same time matched. Most likely the clip
  hadn't loaded yet (an unposed result is what `Length == 0` gives); the check now waits for
  each clip to load. The install's fit residual passed (≤ 0.05 studs) and every
  part's SurfaceAppearance kept the same four maps; no texture errors in the output log.
- Not checked: how it reads on a rendering client in daylight, and phone, tablet and desktop.
- **Checked in Play by the main session (2026-11-20): HipHeight 0 fails.** Unanchored to erupt, the
  rig went into `Freefall` at once (its root 0.3 studs over the ground) and fell through the terrain,
  since none of its parts collide. The game now sets `HipHeight` 0.25 at spawn
  (`ENEMIES.BurrowerAlien.hipHeight`), which held it standing through erupt, dives, the crawl and
  bites. The template keeps 0 ([BurrowerSystem](../systems/BurrowerSystem.md#the-rig-and-its-clips-2026-11-20)).

### Lobby Index model

[BurrowerAlien.rbxmx](../../assets/models/index/BurrowerAlien.rbxmx), built by
[build_index_models.py](../../tools/index-models/build_index_models.py) from a dump of the
installed template ([dump_index_models.luau](../../tools/index-models/dump_index_models.luau),
Burrower only): 27 anchored, non-colliding MeshParts with their SurfaceAppearances, posed at
the first frame of ExposedIdle (the buried idle would sink it under the card). Mapped in
[lobby.project.json](../../lobby.project.json) as `IndexModels.BurrowerAlien`, turned 180° by
`IndexConfig.MODELS.YAW_DEGREES` like the other aliens. It shows once an Index entry for
`BurrowerAlien` exists (spec "Data saved"); that entry and its text are not part of this step.
Not seen in the lobby yet (verify framing). ExposedIdle's slack claws sit about 0.5 studs
below the ground line (authored pose); in the viewport that only lowers them.

### Rebuild

```powershell
python -B tools/model-install/build_creature_export.py burrower --pose-check
```

In Blender (burrower.blend open): `author_crawl.py` for the Crawl, then
`creature-kit/export_fbx.py` (`export("BUR_", ...)`) for the FBX and
`creature-kit/pose_reference.py` for the reference. After a re-upload, insert the model into
Workspace as `Burrower`, run `out/install_burrower.generated.luau`, then
`out/check_burrower_poses.generated.luau`, through the Studio MCP in Edit mode.

## Open (verify)

- **Crawl swing phase (kept by the human's choice):** the leg solve folds the claws' upper arms
  through up to about 165° (`Shoulder` X 4° → ±180°, `Elbow` to −155°) and swings the rear
  thighs over the hip (`RearHip` X to −150°) while those limbs swing forward. The upper limbs
  are short against the lower ones (upper arm 0.52 vs forearm 1.31 studs in side view; rear
  thigh 0.27 vs shin 0.41), so pulling the claw or foot in close forces a deep fold. Planted
  frames are fine, and it doesn't stand out at full speed. A rework was previewed on
  2026-11-20: claws off the ground, four legs with 0.2 s steps, hip swings of 70–79°. The human
  preferred the original ("no the old one looked way better", chat 2026-11-20), so the uploaded
  Crawl (101649494467355) stays and the rework wasn't kept.
- **Clip sampling drops a half-frame end:** `author_anims.py` (and the creature kit's
  `anim_lib.py`) sample `round(duration × fps)` frames, and Python rounds halves to even. DigAway
  (1.15 s × 30 = 34.5) gets 34, so its 1.15 s key at z −4.5 is never sampled and the clip ends
  at 1.133 s, 4.16 studs down (found by review, 2026-11-20). It still ends fully under, so
  nothing shows; fixing the sampler would change DigAway and need a re-upload. Erupt (25.5
  frames) is unaffected because the last time is clamped to its length.
- The mesh isn't symmetric, so left and right cuts differ slightly
  (`build_segments.py` comments).
- The jaw cut runs through the sides of the mouth, so a thin red line shows
  on the cheeks when the jaw opens.
- Not checked: the clips on a phone or in a Play test, or how the Erupt `Strike`
  timing feels against the server's damage timing. The template moving under a Humanoid is
  the main session's Play test (`GameConfig`/`EnemySystem` wiring).
