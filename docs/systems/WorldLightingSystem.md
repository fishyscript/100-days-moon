# WorldLightingSystem

## Purpose

Applies the configured lunar Lighting/post-processing profile and authorized diagnostic modes, with an authored-scene restore path. The related client flashlight provides camera-local illumination. See [World Generation V3](../WorldGenerationV3.md) and its [QA record](../WorldGenerationQA.md). Source: [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau).

## Code

- [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau) validates profiles, snapshots authored Lighting/effects, applies the normal profile and watches the map's diagnostics attributes. It resolves or creates named atmosphere/post effects, marks owned instances and restores captured properties/removes owned effects on `BindToClose` or `RestoreAuthored()`. Brightness remains governed by `LOCKED_BRIGHTNESS`, including the shared restore path.
- Diagnostic modes are `NeutralTerrain` (neutral light, no atmosphere/fog or post processing), `NoAtmosphere`, and `NoPostProcessing`; mode changes restore a normal snapshot before applying the next override. Source: [resolveRequestedMode / applyMode](../../src/server/Systems/WorldLightingSystem.luau).
- [CameraFlashlightController](../../src/client/Controllers/CameraFlashlightController.luau) creates an invisible, nonphysical Part/SpotLight beneath `CurrentCamera`, follows camera CFrame at a render priority after camera updates, and recreates its rig on camera replacement/removal. Its normal frame work copies one CFrame.

## Remotes and data

No custom remote or persistent write. Server diagnostic authorization requires Studio or `DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO`, plus the map's diagnostics-enabled attribute and a recognized mode. The flashlight is client-local and enabled by configuration; it does not implement a player toggle or battery here. Sources: [server](../../src/server/Systems/WorldLightingSystem.luau), [flashlight](../../src/client/Controllers/CameraFlashlightController.luau).

## Config

`GameConfig.WORLD_LIGHTING` maps to [WorldLightingConfig](../../src/shared/Config/WorldLightingConfig.luau): system priority, map/wait settings, ownership/effect names, normal/neutral profiles, no-atmosphere values, diagnostics attributes/modes and authorization. `ALLOW_OUTSIDE_STUDIO` is currently false. `FLASHLIGHT` supplies enablement, priority, offset/rig size, brightness/range/angle/color/shadows and names. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau), [CameraFlashlightController](../../src/client/Controllers/CameraFlashlightController.luau).

## Known issues

- Settings step 9 adds a client-only [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau)
  overlay for GlobalShadows and Bloom in both places. Property observers
  reapply suppression after external writes while cached desired states
  survive quality toggles; raid numeric Bloom tweens retain their values.
  Existing authorized map diagnostics attributes also mask Bloom in
  NoPostProcessing/NeutralTerrain, covering server false writes that equal
  an already suppressed value and therefore produce no property change.
  [NightSkyGFX](../../src/client/NightSkyGFX.client.luau) cancels existing
  shooting stars and skips new ones in Performance Mode, resuming its existing
  scheduler when off. The server lighting system is unchanged. See
  [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Third-party equal-value writes cannot be distinguished from an
  unchanged property through property signals alone. The known construction,
  raid and diagnostics writers have explicit composition paths; confirm any
  additional Studio-authored lighting/effect writers during Play acceptance.
  Source: [GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau).

- (verify) Current graphics tiers, touch-device visibility and flashlight framing need visual/runtime acceptance. Profile application in source does not prove the final scene appearance.
- The diagnostics share map attribute names with world generation; verify tooling chooses the intended mode for both systems. Source: [WorldLightingConfig](../../src/shared/Config/WorldLightingConfig.luau).
- (verify) Is retaining locked brightness during `RestoreAuthored()` intentional? `restoreScene` calls `applyLightingProfile`, which writes `CONFIG.LOCKED_BRIGHTNESS` rather than the snapshot's brightness. Source: [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau).
