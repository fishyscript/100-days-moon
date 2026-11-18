# Alien rigs and types

Status: **implemented** (2026-10-21): config, factory, rigs, installer and
docs are in; the meshes await the human's Studio import
([aliens brief](../assets/aliens.md)). Approved by the agent overnight
(2026-10-21). The human asked for
"new rigs for the aliens and ... multiple types of them, 2 melee ones and 1
ranged" and delegated approval for the night. Revert in the morning if the
call is wrong.

## Goal

Replace the two placeholder R6 avatars (a default Roblox body with an "Alien"
hat) with three authored alien bodies built in Blender, and add a third enemy
type so raids and sites mix two melee aliens and one ranged alien:

| Config key | Role | Body | Weapon part |
|---|---|---|---|
| `SwordAlien` (kept) | fast melee | **Scythe**: lean, hunched, long arms, blade grown from the right forearm | `SwordHandle` on `Right Arm` |
| `BruteAlien` (new) | heavy melee | **Brute**: broad, armoured, short legs, oversized right fist and shoulder plates | `ClubHandle` on `Right Arm` |
| `RifleAlien` (kept) | ranged | **Lancer**: mid build, head crest, a bone cannon fused to the right arm | `CannonHandle` on `Right Arm`, `Muzzle` Attachment at its tip |

Config keys, template names and display names of the two existing types stay
(`SWORD ALIEN`, `RIFLE ALIEN`; tests pin them). The new type shows `BRUTE
ALIEN`.

## Look

Crimson is the alien colour in this game (Crimson anomaly, Crimsonite,
`POI_VISUALS.CRIMSON_PULSE`). The three bodies share one family: dark
chitin plates (`#2B2326`) over a maroon under-body (`#5E2B3A`), bone-coloured
blades, claws and crest (`#C9BBA6`), and crimson Neon in the eye slit, chest
core and cannon charge (`#FF2A34`). Same construction language as the camp
machines (flat colours, one material per MeshPart, wide chamfers, no
textures), so they read as part of the same world; no hats, decals, shirts or
CharacterMeshes. Palette: `assets/models/aliens/palette.json` (inherits the
generator palette and adds the alien colours).

## Rig contract

Every body is an **R6-topology** rig so the existing animation ids keep
working (walk/jump/fall are the public R6 clips; the custom idle and strike
clips were made for R6):

- Parts named exactly `HumanoidRootPart` (invisible), `Torso`, `Head`,
  `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`. Each is one leader
  MeshPart (one material). Extra single-material detail objects (eye, core,
  plates, blade) are welded to their body part with `WeldConstraint` and
  carry no joints of their own.
- Motor6Ds `RootJoint` (root→Torso, under the root), `Neck`, `Left Shoulder`,
  `Right Shoulder`, `Left Hip`, `Right Hip` (under Torso). Their C0/C1 use
  the standard R6 rotation frames with the translation moved to the authored
  joint position, so R6 clips bend the limbs at the authored shoulders and
  hips.
- `Humanoid` with `RigType = R6`, `RequiresNeck = false`. R6 derives hip
  height from the leg part height, so legs are authored 2–3 studs tall and the
  root sits at (leg height + root height / 2) above the ground.
- Collision: root, torso and head collide; limbs and detail parts do not.
  `EnemyFactory` still puts every part in the live enemy collision group.
- Equipment: the weapon is part of the body. Melee bodies carry a BasePart
  named by `equipment.handleName` welded to `Right Arm` (the factory re-welds
  it). The ranged body's `CannonHandle` holds one Attachment named `Muzzle`
  (`GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME`) looking down −Z of the
  handle.
- Sizes: Scythe about 6.4 studs tall, Lancer 6.0, Brute 8.0 (`agentHeight`
  and `agentRadius` follow).
- Blender: `assets/models/aliens/build_<name>.py` on the generator kit, Z up,
  front −Y, origin at the ground centre, one unit per stud. Objects are named
  `ALN_<PartName>_<Material>` (spaces removed, e.g. `ALN_RightArm_Chitin`).
  Each build writes `rig.json` (joint positions, root box, leader/member
  lists, equipment, muzzle), `mesh-report.json`, `Alien_<Name>.fbx/.glb` and
  renders.

## Code changes

- `GameConfig.ENEMIES`: `TYPES = { "SwordAlien", "RifleAlien", "BruteAlien" }`;
  `RifleAlien.equipment = { kind = "AuthoredPart", handleName =
  "CannonHandle", limbName = "Right Arm" }` (the Tool path stays supported
  for other templates); new `BruteAlien` definition: melee, 150 health, walk
  speed 9, attack range 5.5, damage 35, cooldown 2.4 s, windup 0.8 s,
  recovery 0.9 s, cone 90°, shield damage 5 raw units, corpse fuel 35,
  agent radius 3 / height 8, `ClubHandle` equipment, the same idle/strike
  clips as the SwordAlien for now (verify in the morning; a heavier swing
  is art work).
- `EnemyFactory`: a Projectile-mode definition may use `AuthoredPart`
  equipment; the factory then finds the single `Muzzle` Attachment under the
  handle and returns it as the rig muzzle. A Tool definition keeps the
  current path.
- `RAIDS.SCHEDULE`: the Brute joins from the day-35 difficulty: day 35 third
  wave `Sword 2 / Rifle 1 / Brute 1`; day 50 third wave `Sword 3 / Rifle 1 /
  Brute 1`; day 70 third wave `Sword 3 / Rifle 2 / Brute 1`; day 85 third wave
  `Sword 4 / Rifle 2 / Brute 1`; day 95 second wave `Sword 4 / Rifle 2 /
  Brute 1` and third wave `Sword 4 / Rifle 3 / Brute 1`. Wave totals are
  unchanged, so party scaling and caps are unchanged. `EnemyCombatTests`
  expectations move with it.
- `POICatalog`: `BrokenMassDriver.Enemy_04`, `CrimsonContainmentSite.Enemy_04`
  and `CrimsonImpactAnomaly.Enemy_02` become `BruteAlien`.
- Docs: [EnemySystem](../systems/EnemySystem.md), [RaidDirector](../systems/RaidDirector.md),
  [DESIGN](../DESIGN.md) alien list.

## Installer

`tools/model-install/build_enemy_install_spec.py` reads each alien's
`rig.json`, `mesh-report.json` and palette and generates
`install_enemies.generated.luau`, `verify_enemies.generated.luau` and
`restore_enemies.generated.luau` (same transport and ownership rules as the
camp-machine installer). `MODE = "standin"` builds the three rigs from plain
Parts sized to the Blender bounds (functional: Humanoid, Motor6Ds, welds,
handles, Muzzle) so the game can be played before the FBX import;
`MODE = "import"` uses the native imports `Alien_Scythe`, `Alien_Brute`,
`Alien_Lancer`. The old templates move to
`ServerStorage.ModelBackups.Enemies_Pre2026_10_21`.

## Remotes and validation

None new. Enemy creation, damage, projectiles and corpses stay server-side as
today.

## Playtest acceptance checks

1. Fast mode, `SkipOpening`, `StartRaid:7` (day 35; index 6 before the 2026-11-17 day-25 Sapper tier, index 4 before the 2026-11-08 early tiers): the third wave contains a
   Brute; it walks, swings, damages the player for 35 and the shield for 5
   raw units, dies, ragdolls and can be carried as a corpse worth 35 fuel.
2. A Lancer fires bolts from its cannon muzzle (not from the chest), keeps
   its distance and the active shield intercepts the bolts.
3. A Scythe walks with the R6 walk cycle bending at the authored shoulders
   and hips; the strike marker still lands.
4. No `[EnemyFactory]` or `[EnemySystem]` warnings on spawn for any type.
5. Stand-in rigs: the same checks pass with the box bodies before the FBX
   import.
6. Phone: the enemy target panel shows `BRUTE ALIEN` with its health.
