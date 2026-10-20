# Fabricator

The camp crafting machine. Players use the side console; the crafted item
appears hovering over the round build plate. Replaces the part-built
fabricator made in Studio over the summer
(`Workspace.GameMap.CraftArea.Fabricator`, AssetName `Fabricator`).

## Look

- Same family as the [shield generator](shield-generator.md): sage and sand
  panels, charcoal plinth on chunky bolted feet, yellow hardware, orange
  stripe, cyan glow. MK1's palette is reused
  (`assets/models/shield-generator/palette.json`).
- Two jointed robotic arms beside the plate (welder on the left, three-finger
  gripper on the right), a rear gantry with a sliding print head, a console
  on the left end, a raised sand deck holding the plate, a front output
  drawer and a three-bar light.
- References: `assets/concepts/fabricator-2026-10-19/` (six views,
  `arms-pose.png` for the crafting pose, `family.png`). The reference set was
  accepted by the agent overnight under the human's delegation
  (session log, 2026-10-20).

## Units and contract

- 1 Blender unit = 1 stud, Z up, front (plate side) −Y, origin at the base
  centre on the ground. Roblox: front −Z.
- Code contract kept by the install tool
  ([CraftingSystem](../systems/CraftingSystem.md), [CraftingFlowSystem](../systems/CraftingFlowSystem.md)):
  `HoverPart`, `Collision`, a part named exactly
  `Runtime_FAB_BuildPlate_LunarSilver` (the plate top, in the FBX), and
  `Console` with the existing ProximityPrompt. Positions for HoverPart,
  collision boxes, the prompt and the menu camera are in
  `assets/models/fabricator/markers.json`.
- Arm rig: per arm Turret (yaw) → Upper → Fore → Tool (hinges), gripper
  fingers, welder tip pulse, sliding print head, plate ring and status
  pulses. Groups, pivots, parents, limits and the `rest` / `craft` poses are
  in `assets/models/fabricator/pivots.json`; the install tool writes them as
  the attributes `FabricatorArmController` reads
  ([spec](../specs/fabricator-arm-animation.md)).

## Status (2026-10-20)

Modeled and exported (FBX + GLB); **not yet in Studio**. From
`assets/models/fabricator/mesh-report.json` and `compare.json`:

- 13.0 × 6.95 × 7.01 studs, 14,866 triangles, 75 single-material objects.
- Plate top at 2.32 studs; HoverPart bottom 0.3 studs above it.
- Silhouette IoU against the master 0.88 (front 0.79, back 0.81, left 0.73,
  right 0.74, top 0.94). The views disagree with each other in height and
  depth; differences are listed in the folder's README.
- Crafting pose: fitted to `arms-pose.png` with 36.9 px RMS; the forearms
  stay flatter than the image (`pose-compare.png`).
- The arm animation code is in (cb42a3b) and does nothing on the current,
  unrigged model.

## Studio import (next)

Same path as the generator: the human imports `Fabricator.fbx` with File →
Import 3D, then an agent runs the camp-machine commands in
`tools/model-install/` (README "Camp machines"). The menu camera marker
`GameMap.Cams.FabricatorMarker` is moved to `markers.json` CameraFront by
that install.

- **Uploaded asset ID:** none yet.

Sources: `assets/models/fabricator/README.md`, `pivots.json`, `markers.json`.
