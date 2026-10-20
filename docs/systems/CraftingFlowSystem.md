# CraftingFlowSystem

## Purpose

Owns the exclusive fabricator session, server character anchoring and cleanup, and client camera/UI transitions between recipe browsing and output interaction. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau)

## Code

- Server: [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau).
- Client: [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau), cooperating with [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), and [InteractionController.luau](../../src/client/Controllers/InteractionController.luau).
- Shared: [Network.luau](../../src/shared/Modules/Network.luau), [CraftingOutputRules.luau](../../src/shared/Modules/CraftingOutputRules.luau), [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).
- Related: [CraftingSystem](CraftingSystem.md), [crafting design](../DESIGN.md#crafting).

## Remotes and data

An authored ProximityPrompt starts the session after checks for action permission, exclusive ownership, power/readiness, reentry cooldown, living character, valid markers, and prompt distance plus tolerance. The root is anchored; finishing restores its prior anchoring and clears the configured active attribute. Death, leaving the run, cinematics, power loss, and player removal close sessions. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau)

Handles `CraftingSessionRequest` only for Exit and `CraftingRequest` after request cooldown and operator/session checks; sends `CraftingResult`. Sessions and timestamps are in-memory, with no direct persistent save. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [Network.luau](../../src/shared/Modules/Network.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING` authored paths, active/presentation/output attributes, `ENTRY_DISTANCE_TOLERANCE_STUDS`, `ENTRY_KEY_CODE`, `REENTRY_COOLDOWN_SECONDS`, `CRAFT_REQUEST_COOLDOWN_SECONDS`, `NOTIFICATION`, camera/exit/parallax/touch settings. Other client reads include `HUD.SCREEN_EFFECT`, `HUD.CROSSHAIR_OVERLAY.SCREEN_GUI_NAME`, `WORLD_ITEMS.INFO`, and `FOUNDATION.HUD.SCREEN_GUI_NAME`; server readiness uses `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`. [Server reads](../../src/server/Systems/CraftingFlowSystem.luau), [client reads](../../src/client/Controllers/CraftingFlowController.luau)

## Arm animation

The auto-discovered `FabricatorArmController` independently observes
`GameMap.CraftArea.Fabricator`; incomplete/unrigged models stay silent.
Each anchored animated MeshPart needs `AnimGroup`, `AnimParent`, `AnimKind`
(strings), `AnimAxis` (unit Vector3 in the attachment's local axes),
`AnimCraftValue`, `AnimMin`, `AnimMax` (finite numbers), and a direct child
`AnimPivot` Attachment. Its `WorldCFrame` at rest defines the joint; no
`AnimRestPivot` or `AnimCraftAngle` attribute is consumed. Roots use `AnimParent=""`.
All material pieces in a group must describe the same joint and world pivot.
Limits must include zero; angles are degrees, slides studs, and pulses are
0–1 added transparency (zero is authored opacity). Hinge/yaw group names
containing `finger` (case-insensitive) use the finger-close amplitude.
[Rig](../../src/shared/Modules/FabricatorArmRig.luau),
[attribute reader](../../src/client/Controllers/FabricatorArmController.luau).

Server timestamps determine every pose, including late arrivals and return
inside the 120-stud camera range. One RenderStepped connection exists only
during a clip; hierarchy changes rebuild cached joints/part offsets outside it.
Completion/removal restores rest poses and pulse transparency. Rest poses are
stored relative to the model pivot, which is re-read when a clip starts and on
restore: map generation lifts the camp after the client binds, and absolute
rests left the arms ~29.5 studs underground (playtest 2026-10-20, `911f155`). Pulse
groups inherit parent motion but add no motion or resizing of their own.
Camera/UI ownership and reduced-HUD-motion settings are unchanged.
[Controller](../../src/client/Controllers/FabricatorArmController.luau),
[timings/easing/attribute constants](../../src/shared/Config/GameConfig.luau),
[offline math/lifecycle tests](../../src/server/Tests/FabricatorArmRigTests.luau).
Real streaming, MicroProfiler idle cost, two-client playback and
phone/tablet/desktop visuals remain (verify), including acceptance of world
motion with reduced HUD motion enabled. [Spec](../specs/fabricator-arm-animation.md).

## Fabricator menu (2026-10-20)

Built from the approved [fabricator menu spec](../specs/fabricator-menu.md), steps 1, 3 and 4:

- Rules: [FabricatorMenuRules.luau](../../src/shared/Modules/FabricatorMenuRules.luau)
  (craft-button state, grouped list, material rows; commit 3e8dfa9).
- View and motion: [FabricatorMenuView.luau](../../src/client/UI/FabricatorMenuView.luau),
  [FabricatorMenuReveal.luau](../../src/client/UI/FabricatorMenuReveal.luau), driven by
  [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau) (commit 859a700).
- Camera and preview: [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau)
  frames the fabricator front from `GameMap.Cams.FabricatorMarker`, spins a client-only
  preview on the build plate and no longer moves the camera between stages; API
  `SetSelectedRecipe(recipeId, locked)` / `ClearPreview()` (commit a709506).
- **Menu UI (step 3, rebuilt):** the approved design is built in code by
  [FabricatorMenuLayout.luau](../../src/client/UI/FabricatorMenuLayout.luau); the ClassUI copy is
  no longer used. Details, tree and config: [FabricatorMenu](FabricatorMenu.md).
- **Camera fix:** the camera now sits on `FabricatorMarker`'s side of the machine
  ([FabricatorMenu](FabricatorMenu.md#camera-fix-2026-10-20)).
- The former `TODO(config)` constants now live in `CRAFTING.MENU.UI` and `CRAFTING.MENU.CAMERA`.
- **Hologram retired (spec step 5, 2026-10-20):** the world-space `ResourceMatrixHologramUI`
  menu and its client fallback are gone; `FabricatorUI` is the only crafting menu. If it
  fails to build, the client warns and exits every session it is put in. The server now
  gates sessions on `GameMap.Cams.FabricatorMarker`; `CraftingUIMarker` is unused. The
  flow's exit button shows only in the Output stage. Details and Studio leftovers:
  [FabricatorMenu](FabricatorMenu.md#hologram-retired-2026-10-20).

## Known issues

- (verify) Confirm the authored console prompt and `FabricatorMarker` resolve, and touch Exit/output controls restore normal input after a cinematic or power loss. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau)
- The fabricator prompt reads `FABRICATOR` / `CRAFT GEAR` (`PROMPT_OBJECT_TEXT` / `PROMPT_ACTION_TEXT` in its GameConfig section) (QA I06, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- The fabricator prompt's object text lists non-zero shared refined totals (`FABRICATOR · COAL 3 · IRON 1`), observing one player's mirrored `CraftingMaterial_*` attributes and reading the authoritative counts (QA I05, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
