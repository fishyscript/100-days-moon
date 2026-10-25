# Alien remake (models and animations)

Status: **implemented** (2026-10-25): references, kit, three models, 16 clips, installer and config are in and verified in the dev place ([aliens brief](../assets/aliens.md)). Budgets were raised during the build to <= 7,000 triangles and <= 64 objects. Approved by the human's direct request (2026-10-24): "remake the
models and animations for the aliens, please make references with codex,
then build those references 1 to 1 in blender. Don't stop till you finish
this." Replaces the art and clips of [alien-rigs](alien-rigs.md); enemy
types, stats, raid schedule and POI placement are unchanged.

## Goal

The current Scythe, Brute and Lancer read as stacked boxes
(`assets/models/aliens/sheet-*.png`), the look the human rejected on the
first excavator (memory note, 2026-10-18). They also move on stock R6 clips
with no elbows or knees. The remake gives each type a designed creature,
built to match Codex reference images view for view, plus its own
animations.

## Style

Grounded sci-fi creatures for a stylized-realistic survival game: believable
anatomy under segmented chitin armour, faceted low-poly forms with clean
planes, flat palette colours, crimson glow tying them to the Crimson POIs.
Not cartoon, not chunky toy, not stacked boxes. Palette
(`assets/models/aliens/palette.json`): Chitin #2B2326, ChitinLight #4A3A40,
Flesh #5E2B3A, Bone #C9BBA6, Crimson #FF2A34 (Neon), CrimsonDark #5A0C14.

| Type | Body | Role read | Height |
|---|---|---|---|
| Scythe (`SwordAlien`) | Lean, hunched, digitigrade legs, long head with one crimson eye slit, bone scythe blade growing from the right forearm, three-claw left hand | Fast melee | ~6.6 studs |
| Brute (`BruteAlien`) | Massive shoulders and forearms, short legs, spined back carapace, tusked jaw, bone-and-crystal club in the right hand | Heavy melee | ~7.6 studs |
| Lancer (`RifleAlien`) | Tall and upright, crested head with visor eyes, right forearm fused into a bone plasma cannon with a glowing bore, glowing back sac | Ranged | ~7.2 studs |

## References (Codex image tool)

Folder `assets/concepts/aliens-2026-10-24/`: a family lineup, then per type
a three-quarter master, strict orthographic T-pose views (front, back,
left side, top) at one scale, and orthographic key-pose sheets: idle (front,
side), walk (contact, passing, front), attack (windup, strike,
follow-through), jump (crouch, airborne), fall; the Lancer adds aim and
fire-recoil. Every generation after the master attaches the master and the
front T-pose. Each folder keeps `prompts.json`, `generated-sources.json`
and `notes.md` with joint heights measured in pixels.

## Build (Blender, 1 to 1)

- **Rig:** 15 rigid segments with R15 names (`Head`, `UpperTorso`,
  `LowerTorso`, `Left/RightUpperArm`, `LowerArm`, `Hand`, `UpperLeg`,
  `LowerLeg`, `Foot`) and R15 Motor6D names (`Root`, `Waist`, `Neck`,
  `Left/RightShoulder`, `Elbow`, `Wrist`, `Hip`, `Knee`, `Ankle`), rest pose
  T-pose, `Humanoid.RigType = R15` with `HipHeight` from the legs. Chitin is
  rigid, so segments need no skinning. Weapons are welded `AuthoredPart`
  handles (`SwordHandle`, `ClubHandle`, `CannonHandle` with one `Muzzle`).
- **Matching:** each segment is lofted from cross-sections sampled from the
  front and side T-pose silhouettes, then detailed (plates, claws, glow) to
  the master. Acceptance: silhouette IoU against the reference ≥ 0.85 in
  front and side and ≥ 0.80 in back and top, with overlays saved beside
  the build.
- Budgets: ≤ 7,000 triangles and ≤ 64 single-material objects per alien (raised from 6,000/40 for the raised armour plates).

## Animations

| Clip | Loop | Marker | Notes |
|---|---|---|---|
| idle | yes | – | Breathing, weight shifts |
| walk | yes | – | Stride matched to `walkSpeed` (Scythe 12, Lancer 10, Brute 9) so feet do not slide |
| attack | no | `Strike` (melee) / `Fire` (Lancer) | Marker at the contact or shot frame; length fits windup + recovery |
| jump | no | – | Crouch to extension |
| fall | yes | – | Airborne hold |
| toolHold | yes | – | Lancer only: upper-body aim overlay (required by `EnemySystem` for projectile types) |

Key poses are set to match the pose references; in-betweens come from
keyframe interpolation. Clips are exported as `KeyframeSequence` `.rbxmx`
and uploaded as group-owned Animation assets with the Open Cloud script,
then their ids go into `GameConfig.ENEMIES.DEFINITIONS`.

## Server/client split, remotes, data

No change. Animations play on the server-owned Animator as today
(`EnemySystem.loadTrack`). No new remotes and no saved data.

## Config keys

`GameConfig.ENEMIES.DEFINITIONS.<Type>`: the six animation ids,
`attackAnimationMarker` (`Strike`/`Fire`), `equipment.limbName`
(`RightLowerArm` for the Scythe blade and the Lancer cannon, `RightHand` for
the Brute club), `agentHeight` if the new heights need it.

## Install

`tools/model-install/install_enemies.luau` and `enemy_install_common.luau`
move from the R6 contract to the 15-segment one. Studio import through
`upload_fbx_open_cloud.py` as on 2026-10-24.

## Acceptance (playtest, fast mode)

- `verify_enemies` PASS for all three; no EnemyFactory, EnemySystem or
  RagdollUtility warnings.
- Each type idles, walks without visible foot sliding, attacks with the hit
  or shot landing on its marker, ragdolls on death and can be carried as a
  corpse.
- Phone, tablet and desktop views of a raid read clearly.
