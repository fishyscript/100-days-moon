# Lobby RejoinSystem

## Purpose

Resolve legacy active-run rejoin options and recover pending expedition recaps in the lobby. Current protocol routes use final departure, so [RejoinSystem](../../src/lobby/server/Systems/RejoinSystem.luau) retains legacy support while suppressing new-route rejoins through [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau). See [RunSessionSystem](RunSessionSystem.md) and [RunSettlementSystem](RunSettlementSystem.md).

## Code

- [RejoinSystem](../../src/lobby/server/Systems/RejoinSystem.luau): priority 5; profile-ready polling, route refresh, rejoin/abandon, failed teleport cleanup, and recap acknowledgement/save retries.
- [RunSessionRouting](../../src/server-shared/RunSessionRouting.luau) reads/writes MemoryStore routes; [RunRouteRules](../../src/shared/Modules/RunRouteRules.luau) determines route freshness, membership, and final-departure semantics.
- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) owns pending recap persistence. [LobbyFoundationUIController](LobbyFoundationUIController.md) mounts the shared UI consuming these snapshots. Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md).
- The client draws the pending recap as the white results card and acknowledges it with Continue ([LobbyResults](LobbyResults.md), 2026-11-14).
- `sendPendingRecapSnapshot` adds `newIndexEntries`, counted at send time with `IndexRules.CountForRun(index, recap.runId)` and capped at 255, so the saved recap is unchanged ([IndexSystem](IndexSystem.md#lobby), added 2026-11-03).

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines `RejoinCommand {action, revision}` / `RejoinSnapshot` and `PendingRunRecapCommand {action, revision, runId}` / `PendingRunRecapSnapshot`. The [server](../../src/lobby/server/Systems/RejoinSystem.luau) rate limits commands, checks player/profile readiness, rereads route eligibility for rejoin/abandon, rejects class-save races, and uses a pending-join guard. Rejoin commands do not compare their revision field; recap acknowledgement requires both current revision and matching persisted run ID.

[RejoinSystem](../../src/lobby/server/Systems/RejoinSystem.luau) publishes `RejoinCheckPending`, `ActiveRunRejoinAvailable`, `ClassTravelPending`, and pending-recap attributes to gate [queueing](LobbyPartyQueueSystem.md). It teleports legacy rejoiners using the reserved access code and `rejoin=true`. Recap acknowledgement clears the record through [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau), then waits for a `PendingRunRecapCleared` save marker before hiding it. Analytics calls are skipped in Studio.

## Config

The [system](../../src/lobby/server/Systems/RejoinSystem.luau) reads `FOUNDATION.RUN_SESSION` command cooldown, refresh/poll timings, route TTL, TeleportData kind/version; `FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS` and `SAVE_RETRY_SECONDS` from [FoundationConfig](../../src/shared/Config/FoundationConfig.luau), plus `PLACE_IDS.GAME` from [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- Orphaned reserved routes: a `Reserved` route only holds the player in `RejoinCheckPending` while [PartyQueueSystem](../../src/lobby/server/Systems/PartyQueueSystem.luau)'s `IsTeleportPending` says this lobby still owns the teleport. A player who quit on the teleport screen and rejoined has none, so the route expires and queueing reopens. Refresh also stops if the player left during the route reads, because expiring that route would get them rejected on arrival. Tests: [run-rejoin-refresh-tests.mjs](../../tools/bug-reports/run-rejoin-refresh-tests.mjs) and [lobby-queue-tests.luau](../../tools/bug-reports/lobby-queue-tests.luau), offline only; a real teleport still needs a published server (verify).
- (verify) Real route-store outages, legacy rejoin expiry, cross-place profile locking, and recap acknowledgement retries require published-server verification; this pass only inspected source.
- The [rules](../../src/shared/Modules/RunRouteRules.luau) deliberately reject rejoins for final-departure routes. A missing current-run rejoin button is not by itself evidence of a regression.
