# WorldLightingSystem

## Purpose

Applies the configured lunar Lighting/post-processing profile and authorized diagnostic modes, with an authored-scene restore path. The related client flashlight provides camera-local illumination. See [World Generation V3](../WorldGenerationV3.md) and its [QA record](../WorldGenerationQA.md). Source: [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau).

## Code

- [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau) validates profiles, snapshots authored Lighting/effects, applies the normal profile and watches the map's diagnostics attributes. It resolves or creates named atmosphere/post effects, marks owned instances and restores captured properties/removes owned effects on `BindToClose` or `RestoreAuthored()`. Brightness comes from each profile, so a restore puts back the snapshot's own brightness. It used to be locked at 0 by `LOCKED_BRIGHTNESS`, which was removed on 2026-11-05 for the misty moonlight look: the Atmosphere only glows when the sun gives light (Studio screenshots, session log 2026-11-05).
- Diagnostic modes are `NeutralTerrain` (neutral light at Brightness 2, no atmosphere/fog or post processing), `NoAtmosphere`, and `NoPostProcessing`; mode changes restore a normal snapshot before applying the next override. Source: [resolveRequestedMode / applyMode](../../src/server/Systems/WorldLightingSystem.luau).
- [CameraFlashlightController](../../src/client/Controllers/CameraFlashlightController.luau) creates an invisible, nonphysical Part/SpotLight beneath `CurrentCamera`, follows camera CFrame at a render priority after camera updates, and recreates its rig on camera replacement/removal. Its normal frame work copies one CFrame.

## Remotes and data

No custom remote or persistent write. Server diagnostic authorization requires Studio or `DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO`, plus the map's diagnostics-enabled attribute and a recognized mode. The flashlight is client-local and enabled by configuration; it does not implement a player toggle or battery here. Sources: [server](../../src/server/Systems/WorldLightingSystem.luau), [flashlight](../../src/client/Controllers/CameraFlashlightController.luau).

## Config

`GameConfig.WORLD_LIGHTING` maps to [WorldLightingConfig](../../src/shared/Config/WorldLightingConfig.luau): system priority, map/wait settings, ownership/effect names, normal/neutral profiles, no-atmosphere values, diagnostics attributes/modes and authorization. `ALLOW_OUTSIDE_STUDIO` is currently false.

The normal profile is the "misty moonlight" look the human picked from Studio screenshots (chat, 2026-11-05):
- Brightness 1.2 and exposure 0.15, with lavender ambient light.
- Atmosphere density 0.5, offset 0.15, haze 2 and glare 0.5, in pale silver-lavender, so the distance fades into a lit haze while the sky stays black and starry. Haze above about 2 climbs the sky and hides the stars; offset 0 leaves no horizon band.
- Softer colour correction, and Bloom 0.5 / 32 / 1.2, which shows only with Performance Mode off.
- **Changed 2026-11-25** ([day-night-fog-chunks](../specs/day-night-fog-chunks.md), decision B1(a)): the daytime Atmosphere is now density 0.25 and haze 0.5 ("clear days"), and Bloom is 0.4 / 32 / 1.4 against the generator glare. The night haze now comes from `NIGHT_FOG`; see [DayNight](DayNight.md#clear-days-foggy-nights-2026-11-25).

The motes and ground mist that go with it live in [AmbienceFXController](../../src/client/Controllers/AmbienceFXController.luau) ([SoundCues and EffectPool](SoundCues.md)). Before this, the profile was a dark night (brightness 0, density 0.3, haze 0.72).

`FLASHLIGHT` supplies enablement, priority, offset/rig size, brightness/range/angle/color/shadows and names. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [WorldLightingSystem](../../src/server/Systems/WorldLightingSystem.luau), [CameraFlashlightController](../../src/client/Controllers/CameraFlashlightController.luau).

## Day and night (2026-11-19)

The NORMAL profile's clock time 15.25 is now the starting point, not the run's light.
[DayNightController](DayNight.md) moves `ClockTime`, `Ambient`, `OutdoorAmbient` and
`Brightness` on each client during an active run after the opening, over the values this
system writes at Init. This system is unchanged. Under the `NeutralTerrain` diagnostic the
controller stands down, and its profile replicates over the client's values. Under
`NoAtmosphere` and `NoPostProcessing` it puts the NORMAL values back. Config:
`WorldLightingConfig.DAY_NIGHT`. Source:
[DayNightController](../../src/client/Controllers/DayNightController.luau).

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
- (verify) With the brighter world, the camera flashlight matters less outside camp; check whether its brightness and range still suit play.

## The Sky's moon is hidden (2026-11-22)

The human asked "why is there a moon in the sky if we are on the moon lol" (chat, 2026-11-22). The
authored Sky (`Space - made by flufffybuns`) kept Roblox's default moon (`rbxasset://sky/moon.jpg`,
`MoonAngularSize` 11), which rises opposite the sun when [DayNightController](DayNight.md) takes the
clock to night. [NightSkyGFX](../../src/client/NightSkyGFX.client.luau) now sets `MoonAngularSize`
from `WorldLightingConfig.STARS.MOON_ANGULAR_SIZE` (0) next to the star count. Studio (raid night,
camera on `Lighting:GetMoonDirection()`): stars only; set back to 11 for comparison, the moon sat in
the centre of the frame. The lobby place's Sky has `CelestialBodiesShown` off, so it draws no
sun or moon (checked in Edit, 2026-11-22).
