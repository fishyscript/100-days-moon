# Alien rigs (Scythe, Brute, Lancer)

Three enemy bodies: **Scythe** is the `SwordAlien` (fast melee), **Brute**
the `BruteAlien` (heavy melee), **Lancer** the `RifleAlien` (ranged). Remade
on 2026-10-24/25 at the human's request ("remake the models and animations
for the aliens, please make references with codex, then build those
references 1 to 1 in blender"). Spec: [alien-remake](../specs/alien-remake.md);
the first 2026-10-21 versions are in [alien-rigs](../specs/alien-rigs.md).

## References

Codex's image tool made a family lineup, a three-quarter master per alien,
strict orthographic T-pose turnarounds (front, back, left, top) and key-pose
sheets for every clip (`assets/concepts/aliens-2026-10-24/`, prompts and
measured joint notes beside them). The views of one alien do not agree
exactly; each folder's `notes.md` lists where (front/back silhouette overlap
88-93%).

## Look

- One chitin species: dark chitin armour plates over dark-red flesh, bone
  claws, spines, tusks and blades, crimson Neon eyes and cores. Palette
  `assets/models/aliens/palette.json` (Chitin, ChitinLight, Flesh, Bone,
  Crimson, CrimsonDark).
- Scythe: lean digitigrade hunter, swept head crest with a glow band, bone
  scythe blade from the right forearm, three-claw hand. Brute: huge
  pauldrons and forearm guards, tusks, cracked glowing chest plate, bone and
  crystal club. Lancer: tall and slim, swept crest, two visor eyes, the right
  forearm is a ribbed bone cannon with a glowing bore, glowing back sacs.
- Renders: `assets/models/aliens-v2/<slug>/beauty-*.png`, `sheet-*.png` and
  `compare-master.png` (master | build).

## Units and contract

- 1 Blender unit = 1 stud, Z up, front -Y, origin on the ground; Roblox
  `(-Bx, Bz, By)`. Rest pose is a T-pose.
- 15 rigid segments with R15 names and R15 Motor6Ds, axis-aligned joint
  frames, `Humanoid.RigType = R15` and `HipHeight` from the legs (contract:
  `tmp/codex-briefs/alien-rig2-schema.md`, schema `alien-rig-2` in
  `rig-<Body>.json`). Rigid chitin needs no skinning.
- Weapons are welded `AuthoredPart` handles: `SwordHandle` on
  `RightLowerArm`, `ClubHandle` on `RightHand`, `CannonHandle` on
  `RightLowerArm` with one `Muzzle` (`GameConfig.ENEMIES.<Type>.equipment`).
- Built with the kit in `assets/models/aliens-v2/kit/` (surface path:
  bone-aligned dense loft from the reference silhouettes, colour-family
  paint, raised armour plates, detail primitives); per-alien inputs are
  `body.json`, `segments.json`, `surface.json` and `build.py`.

## Status (2026-10-25)

From each alien's `mesh-report-*.json`, `compare.json` and `anims/*-report.json`:

| Body | Triangles | Objects | Height | Silhouette IoU front / left / back / top |
|---|---:|---:|---:|---|
| Scythe | 6,770 | 49 | 6.6 | 0.88 / 0.83 / 0.83 / 0.67 |
| Brute | 6,716 | 51 | 7.6 | 0.90 / 0.87 / 0.88 / 0.77 |
| Lancer | 6,914 | 43 | 7.2 | 0.88 / 0.90 / 0.85 / 0.75 |

They follow the references in silhouette, plates, colours, glow, weapons and
claw counts, but the surfaces are simpler than the generated renders; they are
not pixel-identical. Earlier attempts (coarse lofts, then voxel visual hulls)
were rejected on review as crude or boxy.

Animations (fitted to the pose references, 60 fps linear keys):

| Clip | Scythe | Brute | Lancer | Notes |
|---|---|---|---|---|
| idle | 2.4 s | 2.5 s | 2.4 s | loops |
| walk | 0.65 s run | 0.6 s | 0.54 s | stride matched to walk speed 12 / 9 / 10; both feet plant. Brute and Lancer: fitted walks with the arms held in a forward carry and a small counter-swing (2026-10-25, `kit/calm_walk_arms.py`). Scythe: procedural run (`scythe/author_run.py`, see below) |
| attack | 1.15 s, `Strike` 0.50 s | 1.65 s, `Strike` 0.80 s | 0.75 s, `Fire` 0.40 s | markers match the server windups. Scythe: edge-first overhead chop (`scythe/author_attack.py`, see below) |
| jump, fall | yes | yes | yes | |
| toolHold | – | – | 2.4 s | upper-body aim hold over walk |

Key-pose IoU against the pose references: Scythe 0.60-0.78, Brute 0.76-0.86,
Lancer 0.65-0.85 except the side aim hold (0.48), where the reference
disagrees with the turnaround. The exported KeyframeSequences reproduce the
Blender poses exactly under Roblox's Motor6D rule (offline check, 2026-10-24).

### Scythe run and chop (2026-10-25)

After playing the calmer walk, the human asked for a run instead: the legs moved
unnaturally, the head swung left/right and jerked forward/back each step, the
arms barely moved, the back was "perfectly straight", the hips swayed, and the
attack's blade "swings down flat instead of using the sharp side" (chat,
2026-10-25). Fitting to the pose references had caused much of this. The
reference-fitted walk had a 25° neck yaw and a 110° ankle twist on its first key
(`scythe/.runtime/walk-before-run.json`, not committed). Both clips are now
authored procedurally with `kit/gait.py` and no longer follow the pose
references (the attack's reference IoUs drop to 0.17-0.34, on purpose):

- **Run** (`scythe/author_run.py`, the `walk` clip): 0.65 s cycle, duty 0.42
  (a short flight phase each step), 3.28-stud stance at 12 studs/s. Chest leans
  34° (pelvis 12° plus waist 22°) and flexes 4° at each landing. The pelvis
  turns ±6° with the stride and the chest counter-turns; there is no sideways
  sway or roll. The head holds one world orientation (14° down), so it neither
  nods nor swings. Feet land heel-first ahead of the hip, roll flat, push off
  on the claw tips, kick up and drive the knee forward. Arms pump against the
  legs; the blade arm keeps its forearm near level and its blade upright, so
  it clears the ground (≥ 0.77 studs) and the legs. Kit checks: foot slide
  0.044 studs/s average (`anims/walk-report.json`).
- **Chop** (`scythe/author_attack.py`): steps into a split stance, coils with
  the blade raised over the head, chops down and lunges, recovers to the idle.
  The forearm's blade side always faces the way the forearm sweeps, so the tip
  and the crimson inner edge lead from the windup to the follow-through
  (before, the forearm rolled onto the edge only halfway down). `Strike` stays
  at 0.50 s; the blade stays ≥ 0.12 studs off the ground. The head eases out of
  the idle's head tilt over 0.26 s instead of snapping.
- Previews: `kit/preview_video.py` renders MP4s or stills of a baked clip
  (Blender, not exported). The shaded numpy contact sheets come from the
  authoring scripts' `--preview` flag.

In Studio (dev place, 2026-10-25): installed with `install_enemies.luau`
(`EnemyRigInstaller = Enemies_2026_10_24_v2`, import mode), `verify_enemies`
PASS, `EnemyCombatTests` PASS. Fast-mode raid on day 95: all three spawn on
the R15 rigs and play only their own clips, attack through windup/recovery
(the Lancer fires), and ragdoll on all 14 joints as corpses; no EnemyFactory,
EnemySystem or RagdollUtility warnings.

## Uploaded asset IDs (group 751477154, `tools/model-install/uploaded-assets.json`)

| | Scythe | Brute | Lancer |
|---|---|---|---|
| Model | 80745676282908 | 87079656730276 | 72854705657164 |
| idle | 79576327891423 | 138602306396605 | 102151579414662 |
| walk | 83376480029221 | 71111409977382 | 127141903599974 |
| attack | 112208216679368 | 83502932505830 | 122295626754570 |
| jump | 93426427170207 | 98844561695762 | 114067415430027 |
| fall | 124398676887659 | 99897369333634 | 108002659925496 |
| toolHold | – | – | 125187408448022 |

## Lancer toolHold keyed the whole body (found 2026-11-22)

- **Report** (human, 2026-11-22): "rifle alien animations are not working".
- **Cause:** `toolHold` is meant to be an upper-body aim hold over walk and idle. Its source keyed 8
  joints (Waist, Neck, both arms), but
  [resample_clips.py](../../assets/models/aliens-v2/kit/resample_clips.py) wrote every joint into
  each key, so the export gave Root and all six leg joints Weight 1 at rest pose. `EnemySystem`
  loops it at Action priority for the whole life of a Projectile enemy, above walk (Movement) and
  idle (Idle), so the Lancer slid around in one stiff pose and only its attack showed. Studio: the
  live Lancer's tracks were EnemyIdle (Idle), EnemyToolHold (Action, looped), EnemyWalk (Movement),
  EnemyAttack; R15 with 15 Motor6Ds. No other clip lost its joint mask (all 16 checked against
  their `.runtime/resample` sources).
- **Fixed in the source:** the resample keeps only the joints a clip keys (`clip.active`), and
  `lancer/anims/toolHold.json` and `.rbxmx` were regenerated: Waist, Neck and arms at Weight 1,
  HumanoidRootPart, LowerTorso and legs at 0 (193 keyframes, export validation passed).
- **Upload pending:** the human runs
  `python -B tools/model-install/upload_fbx_open_cloud.py --animations --only Lancer/toolHold`; then
  `RifleAlien.toolHoldAnimationId` in [GameConfig](../../src/shared/Config/GameConfig.luau) and the
  table above take the new ID. Until then the game still plays 125187408448022.

## Open (verify)

- How the rigs read on a rendering client in daylight, and on phone, tablet
  and desktop.
- Brute melee damage on players; Lancer bolt origin at the cannon muzzle
  during the firing clip; corpse carry with the larger bodies.
- Whether the fitted key poses read well in motion where their IoU is low.
- Scythe run and chop in game at full speed; whether the Brute and Lancer
  walks need the same treatment (their walks are still reference-fitted).

Sources: `assets/models/aliens-v2/<slug>/README-*.md`, `surface-review.md`,
`rig-*.json`, `anims/*-report.json`; session log 2026-10-24/25.
