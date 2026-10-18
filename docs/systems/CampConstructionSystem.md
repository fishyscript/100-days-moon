# CampConstructionSystem

## Purpose

Coordinates opening generator/machine physical readiness, client construction visuals and the generator construction cinematic. See [opening QA/history](../OnboardingCombatQA.md) and [CampPresentationSystem](CampPresentationSystem.md). Sources: [server](../../src/server/Systems/CampConstructionSystem.luau), [visual client](../../src/client/Controllers/CampConstructionController.luau), [camera client](../../src/client/Controllers/GeneratorConstructionCameraController.luau).

## Code

- [CampConstructionSystem](../../src/server/Systems/CampConstructionSystem.luau) captures authored collision/query/touch state for generator visuals/collision/intake and the craft area, disables it until the timestamp duration completes, then restores it. It checks players overlapping newly enabled colliders and asks `RunOpeningSystem.GetRecoveryCFrame` for a safe relocation.
- [CampConstructionRules](../../src/shared/Modules/CampConstructionRules.luau) computes `Hidden`/`Building`/`Visible`, bottom-height part delays/progress and the construction camera timeline.
- [CampConstructionController](../../src/client/Controllers/CampConstructionController.luau) suppresses original visuals/effects, creates temporary nonphysical part clones for a staggered rise/fade and restores authored visibility/effects on completion/removal. It watches streamed descendants and workspace/root timestamps. `ReducedHudMotion` presents visible parts immediately after start.
- [GeneratorConstructionCameraController](../../src/client/Controllers/GeneratorConstructionCameraController.luau) reads the shared server-time timeline, frames generator bounds for viewport aspect ratio, acquires camera and [CinematicVisibilityLease](../../src/client/Modules/CinematicVisibilityLease.luau), suspends crafting/interaction/spectate/helmet presentation and sinks movement/touch/mouse input during the cinematic. Cleanup releases leases/restores control; camera/character/run changes trigger reconciliation.

## Remotes and data

No custom remote/save write. Workspace start attributes drive server readiness and visuals; per-generator start attributes can override client generator animation for an upgrade. The server publishes generator/machine ready attributes after the configured duration. Camera start/end Workspace timestamps drive a cinematic for alive run participants; the camera controller publishes a local active attribute and handles reduced motion. Sources: [server](../../src/server/Systems/CampConstructionSystem.luau), [visual client](../../src/client/Controllers/CampConstructionController.luau), [camera client](../../src/client/Controllers/GeneratorConstructionCameraController.luau).

## Config

`RUN_OPENING.CONSTRUCTION` supplies start/ready attributes, duration, part tween/rise, update interval and local visual ownership/names. `CONSTRUCTION.CAMERA` supplies timestamps/active attribute, approach/return/lead timings, FOV, framing padding/direction and minimum distance. Server overlap checks use `RUN_OPENING.INITIAL_SPAWN.CLEARANCE_SIZE`; roots come from `RAIDS.GAME_MAP_NAME`, generator visual/collision/intake and crafting map/area settings. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [server](../../src/server/Systems/CampConstructionSystem.luau), [rules](../../src/shared/Modules/CampConstructionRules.luau) and linked controllers.

## Known issues

- Settings step 9: [construction presentation](../../src/client/Controllers/CampConstructionController.luau)
  uses [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau) desired
  Enabled state and an independent construction-hidden mask. Completing a
  build cannot resurrect an effect suppressed by Performance Mode, and
  switching Performance Mode off cannot expose a still-hidden construction
  effect. Streamed descendants use the same path. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Late join/streamed-part construction, reduced motion, portrait camera framing and cleanup after death/camera replacement need runtime acceptance.
- Overlap relocation is conditional on `GetRecoveryCFrame` returning a pose; verify occupied construction completion against the actual authored camp. Source: [clearPlayersFromNewColliders](../../src/server/Systems/CampConstructionSystem.luau). No Play pass was performed for this note.
