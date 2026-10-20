# Ore grinder

The camp grinder. Players drop coal or ore into its open-front hopper; it
shakes, grinds for two seconds, and the material goes to the shared stock.
Replaces the part-built grinder (`Workspace.GameMap.CraftArea.Grinder`,
AssetName `Resource_Processor`).

## Look

- Built in the [fabricator](fabricator.md)'s style, same family as the
  [shield generator](shield-generator.md): sage body, sand roller housing,
  charcoal plinth and feet, yellow-black hopper lip, cyan strip, orange
  stripe, a green side motor with a hose, a three-bar light and a gauge.
- References: `assets/concepts/grinder-2026-10-19/` (six views, `family.png`).
  Accepted by the agent overnight under the human's delegation (session log,
  2026-10-20).

## Units and contract

- 1 Blender unit = 1 stud, Z up, front (hopper mouth) −Y, origin at the base
  centre on the ground. Roblox: front −Z.
- Code contract kept by the install tool
  ([GrinderSystem](../systems/GrinderSystem.md)): `VisualHitbox`,
  `Collision`, `Hopper` holding the flat, unrotated intake floor named
  exactly `Runtime_RSP_Hopper_DarkRubber` (in the FBX), and a PrimaryPart.
  Intake front is the model's −Z ([GrinderIntakeRules](../../src/shared/Modules/GrinderIntakeRules.luau)).
  Marker boxes are in `assets/models/grinder/markers.json`.
- Rollers counter-rotate about their axles; pivots in `pivots.json`. No
  grinder animation code exists yet.

## Status (2026-10-20)

Modeled and exported (FBX + GLB); **not yet in Studio**. From
`assets/models/grinder/mesh-report.json`, `markers.json` and `compare.json`:

- 9.0 × 5.6 × 5.07 studs, 11,950 triangles, 43 single-material objects.
  The old grinder was about 8.9 × 6.7 × 7.5.
- Hopper mouth 4.04 studs wide, floor at 2.05 studs (the old floor was
  about 2.7 above the ground). Check the tutorial's coal drop with the new
  mouth (verify).
- Silhouette IoU against the master 0.86 (front 0.71, back 0.69, left 0.81,
  right 0.79, top 0.72); the fix pass favoured the master over the other
  views.

## Studio import (next)

The human imports `Grinder.fbx` with File → Import 3D, then an agent runs
the camp-machine commands in `tools/model-install/`. Then check the
tutorial's coal-to-grinder step.

- **Uploaded asset ID:** none yet.

Sources: `assets/models/grinder/README.md`, `markers.json`, `pivots.json`.
