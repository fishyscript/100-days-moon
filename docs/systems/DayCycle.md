# DayCycle

## Purpose

Starts normal Day 1 only when `CompleteOpening` succeeds, advances days by one plus delivered astronauts, and ends the run as Won at the configured final day. [DayCycle.luau](../../src/server/Systems/DayCycle.luau)

## Code

- Day announcements: [Banners (2026-10-19)](HUDController.md#banners-2026-10-19), implemented by [HUDBanner](../../src/client/UI/HUD/HUDBanner.luau) from the DayCycle attributes.

- Server: [DayCycle.luau](../../src/server/Systems/DayCycle.luau), with [RescueSystem.luau](../../src/server/Systems/RescueSystem.luau) providing the delivered count and [RunState.luau](../../src/server/Systems/RunState.luau) receiving the win.
- Client: [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau) renders day transitions and generator status.
- Shared: [DayTransitionRules.luau](../../src/shared/Modules/DayTransitionRules.luau) calculates transition duration. The HUD also imports [CampHudRules.luau](../../src/shared/Modules/CampHudRules.luau), [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau), and [RunOpeningPresentationRules.luau](../../src/shared/Modules/RunOpeningPresentationRules.luau).
- Related: [core loop](../DESIGN.md#core-loop-player-facing), [RunOpeningSystem](RunOpeningSystem.md), [ShieldGenerator](ShieldGenerator.md).

## Remotes and data

No client packet handler. Workspace attributes `CurrentDay`, `DayTimeRemaining`, `DayLengthSeconds`, and configured transition/opening timestamps drive presentation. `OnDayAdvanced` uses a server BindableEvent. Elapsed full days are caught up in the loop; the counter is run-local. [DayCycle.luau](../../src/server/Systems/DayCycle.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `RUN.DAY_LENGTH_SECONDS`, `TOTAL_DAYS_TO_WIN`, `STATE_REPLICATION_INTERVAL_SECONDS`; `STUDIO_TEST.ATTRIBUTE_NAME`, `DAY_LENGTH_SECONDS`; `RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT`, `DAY_ONE_REVISION`; `HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE` and `DAY_TRANSITION_FADE_IN_SECONDS`, `DAY_TRANSITION_TICK_SECONDS`, `DAY_TRANSITION_HOLD_SECONDS`, `DAY_TRANSITION_FADE_OUT_SECONDS`. [DayCycle](../../src/server/Systems/DayCycle.luau), [duration rules](../../src/shared/Modules/DayTransitionRules.luau)

The HUD additionally reads `HUD.LUNAR_STYLE`, `HUD.GENERATOR_BILLBOARD`, transition scale settings, `GENERATOR`, `RESCUE.MAX_DELIVERED`, `FOUNDATION.TUTORIAL`, `ONBOARDING_PRESENTATION`, and opening/cinematic visibility attributes. [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau)

## Studio debug hook

Studio/fast-mode-gated `StudioEndDayNow` requests exactly one elapsed day through
the existing loop; it uses the same captured day length as CompleteOpening.
`StudioSetDayBeforeBoundary` changes only the module day, leaving the final
boundary to publish CurrentDay and fire OnDayAdvanced. The
[hook](../../src/server/Systems/StudioDebugHook.luau) checks the opening,
cinematic and banner gates first, subtracts cumulative rescue bonuses from
JumpToDay's pre-boundary day, synchronizes cadence and requests the boundary
without yielding. It does not wait for raids: the boundary crosses a running or
queued raid the way a natural one does. Sources:
[DayCycle](../../src/server/Systems/DayCycle.luau),
[usage and corrections](StudioDebugHook.md).
(verify) One-banner presentation on native phone/tablet/desktop remains pending.

## Known issues

- (verify) Check skipped-day animation and opening Day 1 reveal in Studio; the controller aligns transitions to the server deadline, but this pass only read that implementation. [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau)
