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
| walk | 0.48 s | 0.6 s | 0.54 s | stride matched to walk speed 12 / 9 / 10; both feet plant, slide <= 0.09 studs/s; arms held in a forward carry with a small counter-swing (2026-10-25, `kit/calm_walk_arms.py`) |
| attack | 1.15 s, `Strike` 0.50 s | 1.65 s, `Strike` 0.80 s | 0.75 s, `Fire` 0.40 s | markers match the server windups |
| jump, fall | yes | yes | yes | |
| toolHold | – | – | 2.4 s | upper-body aim hold over walk |

Key-pose IoU against the pose references: Scythe 0.60-0.78, Brute 0.76-0.86,
Lancer 0.65-0.85 except the side aim hold (0.48), where the reference
disagrees with the turnaround. The exported KeyframeSequences reproduce the
Blender poses exactly under Roblox's Motor6D rule (offline check, 2026-10-24).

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
| walk | 75257029772599 | 71111409977382 | 127141903599974 |
| attack | 89645038652977 | 83502932505830 | 122295626754570 |
| jump | 93426427170207 | 98844561695762 | 114067415430027 |
| fall | 124398676887659 | 99897369333634 | 108002659925496 |
| toolHold | – | – | 125187408448022 |

## Open (verify)

- How the rigs read on a rendering client in daylight, and on phone, tablet
  and desktop.
- Brute melee damage on players; Lancer bolt origin at the cannon muzzle
  during the firing clip; corpse carry with the larger bodies.
- Whether the fitted key poses read well in motion where their IoU is low.

Sources: `assets/models/aliens-v2/<slug>/README-*.md`, `surface-review.md`,
`rig-*.json`, `anims/*-report.json`; session log 2026-10-24/25.
