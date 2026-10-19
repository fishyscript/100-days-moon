# HelmetPresentation

## Purpose

Groups visor movement, helmet HUD/reticle presentation, and signal-driven post-processing. Visor state follows replicated shield/life attributes; visual interference uses generator exploration signal and local presentation state. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Code

- Clients: [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau).
- Helpers: [GeneratorLink.luau](../../src/shared/Modules/GeneratorLink.luau) calculates signal/distance; [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau) supplies viewport rules; post-processing delegates rendering to [SurfacePostProcessing.luau](../../src/client/Effects/SurfacePostProcessing.luau).
- Authoritative oxygen/shield state is covered in [Oxygen](Oxygen.md) and [ShieldGenerator](ShieldGenerator.md); character artwork is covered in [PlayerAppearanceSystem](PlayerAppearanceSystem.md).
- Related: [oxygen design](../DESIGN.md#oxygen), [UI implementation reference](../UI_BATCH1_IMPLEMENTATION_2026-09-15.md).

## Remotes and data

No direct remote handler or save. VisorController watches each player's `IsInsideShield` and `IsAlive`, closes outside/dead, and delays opening confirmation inside. Helmet post-processing requires a living first-person character with closed visor, and supports cinematic suspension, diagnostic suppression, and reduced-motion handling. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

The HUD exposes local target/combat/mining feedback methods and aim-position APIs. `GetAimViewportPosition` supplies camera viewport coordinates when its cursor/reticle state permits; `GetAimScreenPosition` is a compatibility alias. Generator signal reads `IsActive`, `ExplorationRadius`, and `ExplorationCenter`. [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `VISOR` rig/audio/tween names and timing, `VISOR.HUD`, `VISOR.POST_PROCESSING`, `HUD.CROSSHAIR_OVERLAY`, `MINING.PRESENTATION`, `MELEE.FEEDBACK`, and `WORLD_LIGHTING` diagnostic attributes/modes. HUD artwork also reads [MoonUIConfig.luau](../../src/shared/Config/MoonUIConfig.luau). [Visor reads](../../src/client/Controllers/VisorController.luau), [HUD reads](../../src/client/Controllers/HelmetVisorHUDController.luau), [effect reads](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Known issues

- Once `RunState` is Won or Lost, the permanent reticle is off. The
  end-of-run results cover the screen, and a centered reticle would sit on
  the stats. On desktop the system pointer returns for the results button.
  Sources: [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau),
  [HUD results](HUDController.md#end-of-run-results-2026-10-18).

- (verify) Confirm authored visor joints/poses and required GUI descendants. The visor warns about a missing rig; HelmetVisorHUDController errors on missing or wrongly typed UI instances. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau)
