# Alien rigs (Scythe, Brute, Lancer)

Three enemy bodies that replace the placeholder R6 alien rigs: **Scythe** is
the `SwordAlien` (fast melee), **Brute** is the new `BruteAlien` (heavy
melee), **Lancer** is the `RifleAlien` (ranged). Spec:
[alien-rigs](../specs/alien-rigs.md). Built by the agent overnight under the
human's delegation (session log, 2026-10-21).

## Look

- One chitin family so the three read as the same species: dark chitin with
  lighter plates, exposed flesh, bone claws, spines and tusks, a crimson Neon
  core and eyes that match the Crimson POI palette. Colours in
  `assets/models/aliens/palette.json` (Chitin, ChitinLight, Flesh, Bone,
  Crimson, CrimsonDark).
- Scythe: lean, forward-hunched, one eye, a long bone blade on the right arm.
  Brute: wide torso, tusks, a bone club. Lancer: a crest and visor, a cannon
  with an open bore on the right arm.
- Renders: `assets/models/aliens/beauty-<Name>-*.png` and `sheet-<Name>.png`.

## Units and contract

- 1 Blender unit = 1 stud, Z up, front −Y, origin on the ground under the
  root. Roblox: front −Z.
- R6 topology, because [EnemyFactory](../../src/server/Modules/EnemyFactory.luau)
  needs a Humanoid plus HumanoidRootPart and the enemy definitions keep their
  R6 animation ids: parts `Torso`, `Head`, `Left Arm`, `Right Arm`,
  `Left Leg`, `Right Leg`; Motor6Ds `RootJoint`, `Neck`, `Left Shoulder`,
  `Right Shoulder`, `Left Hip`, `Right Hip` with the standard R6 rotation
  frames and authored joint positions. Each Roblox part has one leader mesh
  and welded detail meshes (`rig-<Name>.json`, schema `alien-rig-1`).
- Equipment is an `AuthoredPart` handle welded to `Right Arm`: `SwordHandle`,
  `ClubHandle`, `CannonHandle`. The cannon carries exactly one `Muzzle`
  Attachment at the bore; `EnemyFactory.findSingleMuzzle` reads it for the
  Lancer's bolts. Config: `GameConfig.ENEMIES.DEFINITIONS.<Type>.equipment`.
- Installer: `tools/model-install/install_enemies.luau` from
  `build_enemy_install_spec.py` (see the
  [installer README](../../tools/model-install/README.md#enemy-rigs-aliens)).

## Status (2026-10-21)

From `assets/models/aliens/mesh-report-<Name>.json` and `rig-<Name>.json`:

| Body | Config key | Height | Triangles | Objects | Handle |
|---|---|---:|---:|---:|---|
| Scythe | `SwordAlien` | 6.58 | 1,316 | 22 | `SwordHandle` |
| Brute | `BruteAlien` | 7.60 | 1,880 | 23 | `ClubHandle` |
| Lancer | `RifleAlien` | 7.15 | 1,584 | 22 | `CannonHandle` |

Exported to FBX and GLB; **not yet in Studio**. Stand-in rigs built from the
same rig data were installed in the dev place (unsaved) and playtested in
fast mode: Sword and Rifle aliens walk, idle, strike and hold their tools
on the new rigs, the Lancer fires bolts from the cannon muzzle, and the Brute
spawns in the third Escalation wave with 150 health, its club and the
reused Sword clips. Brute melee damage on players was not observed because
it was generator-focused (verify). Brute swing clips are the Sword clips
until a heavier swing is authored (verify).

## Studio import (next)

The human imports `assets/models/aliens/Alien_Scythe.fbx`, `Alien_Brute.fbx`
and `Alien_Lancer.fbx` with File → Import 3D (top-level Models
`Alien_Scythe`, `Alien_Brute`, `Alien_Lancer`), then an agent sets
`MODE = "import"` in `install_enemies.luau`, rebuilds the spec and runs the
enemy commands in `tools/model-install/out/`.

- **Uploaded asset IDs:** none yet.

Sources: `assets/models/aliens/README-*.md`, `alien_kit.py`, `build_*.py`,
`rig-*.json`, `tools/model-install/enemy-install-spec.json`.
