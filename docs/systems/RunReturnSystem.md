# Return to lobby

## Purpose

Move players back to the lobby after an authoritative return request, with persistent retry handling for failed teleports. [RunReturnSystem](../../src/server/Systems/RunReturnSystem.luau) is transport; settlement readiness is owned by [RunSettlementSystem](RunSettlementSystem.md).

## Code

- [RunReturnSystem](../../src/server/Systems/RunReturnSystem.luau): priority 20; `BeginReturnToLobby` starts one delayed return, attempts the connected party together, then retries remaining players individually. Late joiners are added once return teleporting has begun.
- [RunReturnPolicy](../../src/shared/Modules/RunReturnPolicy.luau): retry delay and rematch decisions for attempt exhaustion and `TeleportInitFailed` results. `GameFull` creates fresh options so retries can match another lobby instance.
- Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md); current caller: [RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau).

## Remotes and data

The [system](../../src/server/Systems/RunReturnSystem.luau) exposes a server API and handles TeleportService failure events, with no client request handler or profile writes. Pending-player, attempts, retry flags, and return-revision tables prevent stale retry tasks from acting after their state changes. Studio reaches/logs the boundary and skips real teleporting.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `RUN_RETURN`: teleport attempt limit, normal/flooded/long retry delays, plus `RESULT_DISPLAY_SECONDS` (validated by this system). The [system](../../src/server/Systems/RunReturnSystem.luau) reads `PLACE_IDS.LOBBY`; the supplied `BeginReturnToLobby` delay determines when transport starts. [RunReturnPolicy](../../src/shared/Modules/RunReturnPolicy.luau) consumes retry values.

## Known issues

- (verify) Flooded/full lobby cases, partial party failures, and late joiners require published teleports. The [Studio branch](../../src/server/Systems/RunReturnSystem.luau) deliberately does not exercise this transport.
- [RunReturnSystem](../../src/server/Systems/RunReturnSystem.luau) validates `RESULT_DISPLAY_SECONDS` but does not automatically apply it; callers supply the delay. Current settlement uses its own recap countdown.

## Leaving Play Again voters behind (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md).
- `BeginReturnToLobby(delay, exceptUserIds)` skips the voters, who leave through
  [RematchSystem](RematchSystem.md).
- `ReturnPlayer(player)` sends one of them to the lobby after all when the rematch fails. It starts
  the return if it had not begun.
