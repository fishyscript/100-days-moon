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

No client packet handler. Workspace attributes `CurrentDay`, `DayTimeRemaining`, `DayLengthSeconds`, `DayEndsAt` and configured transition/opening timestamps drive presentation. `OnDayAdvanced` uses a server BindableEvent. Elapsed full days are caught up in the loop; the counter is run-local. [DayCycle.luau](../../src/server/Systems/DayCycle.luau)

`DayEndsAt` (2026-11-05) is the server time (`GetServerTimeNow`) the current day ends, for the
[HUD day clock](HUDController.md#day-clock-2026-11-05).
- **When it's 0:** at init, through the opening, and once the run is no longer Active (Won,
  Lost, or the loop exiting).
- **When it's set:** `CompleteOpening` sets it, and every day boundary moves it by a day.
- **Republishing:** it is rewritten only when it moves more than
  `RUN.DAY_ENDS_AT_TOLERANCE_SECONDS`, so a normal day writes it once.
- **Boundaries:** the loop now sleeps `min(interval, time left)`, floored at
  `RUN.DAY_BOUNDARY_MIN_WAIT_SECONDS`, so a day ends on time instead of up to one
  `STATE_REPLICATION_INTERVAL_SECONDS` late. In Play, 0:00 turned into the next day within
  0.02 s; it had been about 0.7 s.
- **Tests:** `StudioDebugCommandRulesTests` covers opening, quiet ticks against a jittering
  server clock, the boundary wake, EndDay, Lost and Won.

Sources: [DayCycle.luau](../../src/server/Systems/DayCycle.luau),
[tests](../../src/server/Tests/StudioDebugCommandRulesTests.luau).

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `RUN.DAY_LENGTH_SECONDS`, `TOTAL_DAYS_TO_WIN`, `STATE_REPLICATION_INTERVAL_SECONDS`, `DAY_ENDS_AT_ATTRIBUTE`, `DAY_ENDS_AT_TOLERANCE_SECONDS`, `DAY_BOUNDARY_MIN_WAIT_SECONDS`; `STUDIO_TEST.ATTRIBUTE_NAME`, `DAY_LENGTH_SECONDS`; `RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT`, `DAY_ONE_REVISION`; `HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE` and `DAY_TRANSITION_FADE_IN_SECONDS`, `DAY_TRANSITION_TICK_SECONDS`, `DAY_TRANSITION_HOLD_SECONDS`, `DAY_TRANSITION_FADE_OUT_SECONDS`. [DayCycle](../../src/server/Systems/DayCycle.luau), [duration rules](../../src/shared/Modules/DayTransitionRules.luau)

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

## Infinite mode (2026-11-05)

Infinite runs ([spec](../specs/infinite-mode.md)) don't win on day 100.
- Every boundary goes through `RunModeRules.AdvanceDay`. In a normal run it clamps to 100
  and ends the run as Won, as before. In an infinite run it keeps counting, with rescue
  skips, up to 65535.
- Passing `INFINITE_MODE.MILESTONE_DAY` sets the Workspace attribute
  `InfiniteMilestoneReached` and fires `DayCycle.OnInfiniteMilestone(day)` once, even
  when a skip jumps over 100. `InfiniteModeSystem` listens to start resupply.
- `StudioSetDayBeforeBoundary` fires the milestone too when a Studio jump crosses 100, so
  `JumpToDay` tests match a played run.
- Source: [DayCycle](../../src/server/Systems/DayCycle.luau),
  [RunModeRules](../../src/shared/Modules/RunModeRules.luau).

## Known issues

- (verify) Check skipped-day animation and opening Day 1 reveal in Studio; the controller aligns transitions to the server deadline, but this pass only read that implementation. [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau)

## Raids pause the day (2026-11-15)

From the approved [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md) (TromsDev: "pause the time while there is an alien attack").
- While Workspace `RaidState` is one of `RUN.DAY_PAUSE_RAID_STATES` (Cinematic, Warning,
  Dropping, Active, Intermission), the main loop stops counting:
  - it records `pausedAtClock` and publishes `DayTimeRemaining` once;
  - it sets `DayPaused = true` and `DayEndsAt = 0`.
- When the raid ends, the day start moves forward by the paused time and `DayPaused` goes
  false, so the day resumes where it stopped.
- `RaidState` is read from the Workspace attribute, because RaidDirector requires DayCycle.
- A long raid no longer brings the next one sooner: day changes, and therefore raid
  cadence, stop during it.
- [HUDClock](../../src/client/UI/HUD/HUDClock.luau) shows `RAID` and the frozen time in red
  while paused (clock tests 148).
- **(verify)** In Studio: the clock stops for a raid and resumes after it.

## Dev panel day hold (2026-11-22)

From the [dev-panel spec](../specs/dev-panel.md) ([DevPanel](DevPanel.md)).
- `DayCycle.SetDevHold(held)` pauses the day timer through the same branch as a raid pause
  (`DayPaused`, no `DayEndsAt`), so the day doesn't end and no recurring raid comes; releasing resumes
  where it stopped. Gated on `DevAccess.CanUseDebugHelpers()` and an active run. `IsDevHeld()` reads
  it; the Workspace attribute `DevDayHeld` mirrors it for the panel. A new opening clears both.
- The Studio helpers `StudioEndDayNow` and `StudioSetDayBeforeBoundary` now gate on
  `DevAccess.CanUseDebugHelpers()` (fast mode, or a dev run); `getDayLength` still uses fast mode only.
- Checked in Studio: hold on set `DayPaused`; Jump to day 12 released it and landed on day 12.
