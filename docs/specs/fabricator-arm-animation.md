# Fabricator arm animation

Status: **approved by the agent overnight** (2026-10-20). The human asked for
this ("animate its arms") and delegated approval stops for the night, so this
decision can be reverted in the morning. Not built yet.

## Goal

The new fabricator's two robotic arms reach over the build plate and work
while an item is being crafted, then fold back and rest. Every player near the
camp sees the same motion. Nothing moves when no craft is running.

## Today

- No code animates the fabricator. `ArmL`, `ArmR`, `Printer` and the other
  groups of the current model are static art. The only motion is the crafted
  item's hover and spin, the camera, and the camp construction reveal.
  Source: fabricator contract mapping (Codex, 2026-10-20), notes in
  [CraftingSystem](../systems/CraftingSystem.md) and
  [CraftingFlowSystem](../systems/CraftingFlowSystem.md).
- A craft is accepted in `CraftingSystem`; the output unlocks after
  `CRAFTING.OUTPUT.REVEAL_SECONDS` (3 s) ([GameConfig.luau](../../src/shared/Config/GameConfig.luau)).
  There is no replicated "machine busy" signal; `CraftingResult` reaches only
  the crafting player.

## Model and rig

The new fabricator (Blender, `assets/models/fabricator/`) is built as
rigid jointed segments. Each moving piece is its own single-material
MeshPart whose pivot sits on its joint:

- per arm: Turret (yaw) → Upper (shoulder hinge) → Fore (elbow hinge) →
  Tool (wrist hinge); the gripper's three fingers hinge at their knuckles;
  the welder's Neon tip pulses;
- the gantry print head slides along its beam; its nozzle light pulses;
- the plate glow ring and the three status bars pulse or light in turn.

`assets/models/fabricator/pivots.json` lists each group, its pivot and axes,
its parent group, joint limits, and two poses: `rest` (the reference master)
and `craft` (the raised-arms reference, `assets/concepts/fabricator-2026-10-19/arms-pose.png`).
The Studio install script writes that data onto the parts as attributes
(`AnimGroup`, `AnimParent`, `AnimAxis`, `AnimRestPivot`, `AnimCraftAngle`,
limits) plus an `AnimPivot` Attachment, so the client needs no JSON.

## Server/client split

- **Server** (`CraftingSystem`): when a craft is accepted, set two
  attributes on `Workspace.GameMap.CraftArea.Fabricator`:
  `CraftAnimStartedAt` (server time, `workspace:GetServerTimeNow()`) and
  `CraftAnimSeconds` (= `CRAFTING.OUTPUT.REVEAL_SECONDS`). Server-owned,
  so no new remote and nothing for a client to spoof. A new accepted craft
  simply overwrites them.
- **Client** (`FabricatorArmController`, new, in `src/client/Controllers/`):
  - Finds the fabricator and builds the rig from part attributes. If the
    model has no rig attributes (the current model), it does nothing.
  - On `CraftAnimStartedAt` change: plays rest → craft (ease out), a
    working loop for the rest of `CraftAnimSeconds` (small joint
    oscillations, finger close/open, welder pulse, print head sweep), then
    craft → rest. Late joiners start from the right phase using the server
    time.
  - Runs one RenderStepped connection only while a clip plays and
    disconnects at rest. No per-frame allocations: joint CFrames are reused
    and composed parent → child.
  - Moves anchored visual parts with `PivotTo` on the client only. Server
    geometry and collision never move.
  - Reduced HUD motion: still plays, at the same timing (it's world
    feedback, not HUD motion). (verify) with the human.
- **Shared pure module** (`src/shared/Modules/FabricatorArmRig.luau`):
  joint math (parent-relative CFrames from angles, pose blending, clip
  timeline), unit-tested in the rules tests.

## Remotes and validation

No new remotes. The two attributes are written only by the server, after
its existing craft validation.

## Data saved

None.

## Config keys

New `GameConfig.CRAFTING.ARM_ANIMATION`: `ENTER_SECONDS`, `EXIT_SECONDS`,
`ENTER_EASING`, `EXIT_EASING`, `WORK_OSCILLATION_DEGREES`,
`WORK_OSCILLATION_HZ`, `FINGER_CLOSE_DEGREES`, `PRINT_HEAD_SWEEP_STUDS`,
`PRINT_HEAD_SWEEP_HZ`, `PULSE_HZ`, `MAX_CAMERA_DISTANCE_STUDS` (skip the
animation when the camera is far away).

## Playtest acceptance checks

1. Craft an item: both arms rise into the craft pose, work for about 3 s,
   and fold back to rest exactly where they started.
2. A second client near the camp sees the same motion; a client that joins
   mid-craft sees the remaining part, not a restart.
3. Nothing moves between crafts. The MicroProfiler shows no
   RenderStepped work at rest.
4. The arms never pass through the plate, the hovering item or the camera
   path of the crafting menu.
5. Phone, tablet and desktop: the motion reads clearly at the menu's camera
   distance.
6. Console: no new errors or warnings, including with the current (unrigged)
   model before the new one is imported.
