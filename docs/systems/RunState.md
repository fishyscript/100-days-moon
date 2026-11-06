# Run state

## Purpose

Own the expedition lifecycle (`Waiting`, `Active`, `Won`, `Lost`), admitted/original participants, and shared action/damage/cinematic gates. [RunState](../../src/server/Systems/RunState.luau) waits for a playable world and ready players before starting; it does not own profile persistence or teleport routing.

## Code

- [RunState](../../src/server/Systems/RunState.luau): priority 10; validates/configures expected party, waits for world/readiness, freezes original crew size/IDs, reports deaths/loss, accepts terminal outcomes, and exposes state/cinematic signals.
- [RunOpeningRules](../../src/shared/Modules/RunOpeningRules.luau) supplies opening action/vital protection rules. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) supplies profile readiness.
- [RunSessionSystem](RunSessionSystem.md) authorizes participants/configures the expected party. Related consumers: [RunOpeningSystem](RunOpeningSystem.md), [ClassSystem](ClassSystem.md), and [RunSettlementSystem](RunSettlementSystem.md). Broader design: [DESIGN](../DESIGN.md).

## Remotes and data

No direct client handlers or persistent writes in [RunState](../../src/server/Systems/RunState.luau). It publishes Workspace `RunState`, `CurrentDay`, `DayTimeRemaining`, configured cinematic attribute, and player `RunParticipant`. Startup checks generated-map playable-level readiness and failure state, plus `IsAlive`, authorization, and profile readiness. Expected roster validation rejects duplicate/nonpositive/invalid IDs and oversized/sparse arrays.

[RunState](../../src/server/Systems/RunState.luau) stores participants by user ID and keeps original crew IDs/size separate from currently connected counts. All-dead participants cause loss; disconnect does not kill a legacy grace participant until session expiry. `CanPlayerAct` also rejects cinematics, active crafting, and disallowed opening actions; `CanPlayerTakeDamage` honors opening vital protection. Other systems must call these APIs to receive those restrictions.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau): `RUN` start/day length/readiness/cinematic attribute keys; `STUDIO_TEST` start-delay override; `LOBBY_QUEUE` party/payload compatibility keys; `CRAFTING.ACTIVE_ATTRIBUTE_NAME`; `RUN_OPENING.ATTRIBUTES.PHASE`. Map readiness uses `MAP_GENERATION.PROGRESSIVE`, `ATTRIBUTES`, and `STATES` from [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau). Profile wait and current route payload use [FoundationConfig](../../src/shared/Config/FoundationConfig.luau). Reads are in [RunState](../../src/server/Systems/RunState.luau).

## Infinite mode (2026-11-05)

- `RunState.SetMode(mode)` takes the mode from the server-written route, and only while
  the run is still Waiting. `GetMode()` and `IsInfinite()` read it.
- The Workspace attribute `RunMode` (`"Normal"` or `"Infinite"`) is what clients read.
- In Studio, which skips routing, `Init` reads the Workspace attribute `StudioRunMode`.
- A full-party wipe ends the run with `RunModeRules.GetWipeResult(mode, CurrentDay)`:
  Won for an infinite run at day 100 or later, Lost otherwise. Settlement then counts
  the win and the shared `BestDay`; the saved data is unchanged.
- Spec: [infinite mode](../specs/infinite-mode.md). Source: [RunState](../../src/server/Systems/RunState.luau).

## Known issues

- (verify) Delayed profiles/party arrivals, failed world generation, late admission, and simultaneous disconnect/death need integrated tests. [RunState.Start](../../src/server/Systems/RunState.luau) warns/returns without starting if no ready participants remain or the playable world fails.
- Action APIs are gates for callers, not automatic enforcement on every interaction. Current source wiring was inspected; no gameplay acceptance is claimed.
