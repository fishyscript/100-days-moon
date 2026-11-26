# Run sessions and routes

## Purpose

Authorize arrival into a reserved expedition, freeze participant class choices, and maintain route/participant state. Current route protocol uses final departure; older routes retain supported same-server rejoin handling. [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) owns game authorization and snapshots; [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau) chooses route semantics. See [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau): priority 5; validates join routing, binds classes, configures expected party, restores legacy snapshots, handles final departure, publishes settlement summaries, and heartbeats active routes.
- [RunSessionRouting](../../src/server-shared/RunSessionRouting.luau): MemoryStore route/user-route records, reservation/activation/heartbeat/claim/expiration/close operations, with Studio mock routes. [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau): route/user/class normalization, membership and rejoin eligibility.
- [ExpeditionClassState](../../src/server/Modules/ExpeditionClassState.luau), [LoadoutSystem](../../src/server/Systems/LoadoutSystem.luau), [SackSystem](../../src/server/Systems/SackSystem.luau), [CraftingSystem](../../src/server/Systems/CraftingSystem.luau), [RangedWeaponSystem](../../src/server/Systems/RangedWeaponSystem.luau), [HungerSystem](../../src/server/Systems/HungerSystem.luau), and [UpgradeCatalog](../../src/shared/Modules/UpgradeCatalog.luau) supply snapshot/restore contracts.
- [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md) reserves arrivals; [LobbyRejoinSystem](LobbyRejoinSystem.md) presents legacy rejoin options; [RunState](RunState.md) owns participation; [BraceletOnboardingSystem](BraceletOnboardingSystem.md) receives the frozen crew and final departures.
- `GetEffectiveRunId()` returns the routed run id, or one `local-<GUID>` per server when there is none (Studio). [RunSettlementSystem](RunSettlementSystem.md) and [IndexSystem](IndexSystem.md) both use it, so index writes match the run recap (added 2026-11-03). [Server](../../src/server/Systems/RunSessionSystem.luau).

## Remotes and data

No direct client remote in the [system](../../src/server/Systems/RunSessionSystem.luau). Live joins must originate from the configured lobby with valid TeleportData kind/version/run ID, match this job's live route and roster, and load their profile. Legacy rejoin additionally requires a live Grace user route and matching unexpired in-memory snapshot, then an atomic claim. Rejected players are returned to lobby with bounded retry handling. Studio authorizes ready profiles using their saved equipped class.

[RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) publishes authorization/rejoin/grace/run/class attributes. Legacy snapshots contain alive/health/oxygen/capacity tier/hunger/pending StarDust/position/loadout/sack/crafting/weapon-charge state; they are in memory, not cross-server character persistence. On protocol-3 final departure it records immutable departure facts, emits `OnParticipantDeparted`, removes bracelet demand, and expires the user route. [RunSettlementSystem](RunSettlementSystem.md) uses those facts for receipts. `AwardPendingStarDust` credits each connected/grace/restoring user once per call.

## Config

[FoundationConfig](../../src/shared/Config/FoundationConfig.luau) `FOUNDATION.RUN_SESSION`: route/user map names, protocol version/legacy threshold, payload kind/version, TTL/heartbeat, authorization/read/write/restore/rejoin/reject-return timings, map/spawn names, and safe height. The [system](../../src/server/Systems/RunSessionSystem.luau) also reads profile-load/player-ready timeouts, `PLACE_IDS.LOBBY`, party limits, oxygen/hunger defaults from [GameConfig](../../src/shared/Config/GameConfig.luau), and oxygen tier definitions through [UpgradeCatalog](../../src/shared/Modules/UpgradeCatalog.luau).

## Infinite mode (2026-11-05)

- `ensureActiveRoute` calls `RunState.SetMode(route.mode)` before
  `ConfigureExpectedParty`, so the mode is set while RunState still waits.
- `RunRouteRules.NormalizeRoute` and `copyRoute` keep `mode`, normalized to `"Normal"`
  when it is missing or unknown, so older routes still read.
- Spec: [infinite mode](../specs/infinite-mode.md). Source:
  [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau),
  [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau).

## Known issues

- (verify) Live MemoryStore/TeleportService handoff, failed authorization, rolling protocol compatibility, and departure receipts require published-server checks; Studio paths bypass live routing.
- [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau) deliberately disables rejoin for newer routes. Legacy restoration depends on the original server and in-memory snapshot surviving; it is not server-crash recovery.

## Rematch arrivals (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md).
- **Accepted sources:** `parseJoinRoute` accepts `SourcePlaceId == PLACE_IDS.GAME` when
  TeleportData `source == "Rematch"` (`PlayAgainRules.IsAcceptedJoinSource`). The route check after
  it is unchanged: a Reserved route for this job that lists the player.
- **`WaitForRouteClosed(timeout, attempts)`:** waits for the terminal `CloseRunAsync` and retries a
  failed close, so [RematchSystem](RematchSystem.md) can reserve the same players.
