# CameraMode

## Purpose

Owns local gameplay camera mode, cursor locking, first-person body/motion presentation, impact feedback, and token-based handoff to external or cinematic cameras. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Code

- Client system: [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau); there is no corresponding server camera module.
- UI/helpers imported by the controller: [LunarControls.luau](../../src/client/UI/LunarControls.luau), [VisualSystem.luau](../../src/client/UI/VisualSystem.luau), [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).
- Camera consumers include [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau) and [GeneratorConstructionCameraController.luau](../../src/client/Controllers/GeneratorConstructionCameraController.luau).
- Related: [crafting design](../DESIGN.md#crafting), [HelmetPresentation](HelmetPresentation.md), [RaidUFOPresentationSystem](RaidUFOPresentationSystem.md).

## Remotes and data

No packet listener or persistent write. Local APIs acquire/release external-camera tokens; cinematic acquisition rejects an existing cinematic or external owner, saves the camera snapshot, and requires the matching token for updates/release. The controller observes participant/life/sprint/oxygen/input state; reduced HUD motion suppresses camera impacts. Init binds V and middle mouse to its toggle action. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CAMERA` including `MOTION`, `NECK_COVER`, `FIRST_PERSON_BODY_CLEARANCE`, `CURSOR_TOGGLE`, and `FIRST_PERSON_FIELD_OF_VIEW`; `MINING.PRESENTATION`, `MELEE.FEEDBACK`, `RANGED_WEAPONS.PRESENTATION`, `RAIDS.PRESENTATION.UFO.CUTSCENE`, `FOUNDATION.HUD` colors, and tutorial guidance settings. [Controller reads](../../src/client/Controllers/CameraModeController.luau); responsive thresholds/scales come from `FOUNDATION.TUTORIAL` and `HUD` in [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).

Additional direct config reads are `OXYGEN.MAX`, `OXYGEN.LOW_WARNING_RATIO`, `HUD.CONTROLS.CURSOR_SIZE`, `CRAFTING.ACTIVE_ATTRIBUTE_NAME`, and `CRAFTING.PRESENTATION_ATTRIBUTE_NAME`. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Known issues

- Settings step 9: `PlayerSettingsClient.Get("CameraShake") == false` blocks
  the shared impact gate and its Changed event clears an active impact.
  Reduced motion keeps its existing gate/cleanup; walking bob, landing,
  breathing and cinematic ownership are unchanged. Sources:
  [controller](../../src/client/Controllers/CameraModeController.luau),
  [offline impact tests](../../tools/hud/settings-camera-tests.mjs),
  [HUD settings](HUDController.md#settings-applied-step-9).

- End-of-run results hold their own cursor claim
  (`SetResultsOpen`) next to `SetHudPanelOpen`. Either claim frees the
  cursor; HUDPanels closing a panel can't re-lock it under the results.
  Sources: [controller](../../src/client/Controllers/CameraModeController.luau),
  [HUD results](HUDController.md#end-of-run-results-2026-10-18).

- (verify) Check camera restoration across crafting, generator construction, raid cinematics, and spectating on touch and mouse. Token ownership is implemented, but cross-flow visual acceptance requires running those consumers. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)
