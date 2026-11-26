# RematchSystem

## Purpose

Handles Play Again (Same Team). It sends the end screen's voters to a fresh run together
through a reserved game server, the same way the lobby launches a run
(`PartyQueueSystem.beginPartyTeleport`). Any voter it can't send goes to the lobby.
Source: [spec starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md), part 3
(human, chat, 2026-11-25: "Approve all").

## Code

- Server: [RematchSystem.luau](../../src/server/Systems/RematchSystem.luau). It is called by
  [RunSettlementSystem](RunSettlementSystem.md#play-again-vote-2026-11-25).
- Rules: [PlayAgainRules.luau](../../src/shared/Modules/PlayAgainRules.luau) decides when the vote
  ends, who goes, and which arrivals are accepted. Tests are in
  [PlayAgainRulesTests](../../src/server/Tests/PlayAgainRulesTests.luau).
- Config: `FoundationConfig.SETTLEMENT.PLAY_AGAIN`.

## Flow

1. `Begin(voters)` runs only after every settlement receipt is durably confirmed, so rewards
   and `RunsPlayed` are saved first. `RunsPlayed` is what makes "Second Run Started" fire on the
   new server.
2. Each voter's `PendingRunRecap` for the finished run is acknowledged (decision A5). They read it
   on the end screen, so the lobby won't show it again or hold their queue for it. It is saved
   when their profile session ends.
3. `RunSessionSystem.WaitForRouteClosed` waits for the finished run's route to close and retries a
   failed close (`ROUTE_CLOSE_*`). `ReserveRunAsync` refuses users whose old route is still live.
4. `RunSessionRouting.ReserveRunAsync(voters, equipped classes, RunState.GetMode())`.
5. `TeleportAsync(PLACE_IDS.GAME, voters, options)` sends TeleportData
   `{kind, version, runId, rejoin = false, source = "Rematch"}` and tries `TELEPORT_ATTEMPTS`
   times. If every attempt fails, the reservation is cancelled.
6. Any failure sends that voter to the lobby with `RunReturnSystem.ReturnPlayer`. That includes
   no close, no reservation, failed teleports, and `TeleportInitFailed` for the game place.

- **Arrival:** `RunSessionSystem.parseJoinRoute` accepts `SourcePlaceId == GAME` only with
  `source == "Rematch"`. Whether the player may join is still decided by the MemoryStore route:
  a Reserved route for this job that lists them.
- **Studio:** the reservation is mocked and the teleport is skipped. It prints
  `[RematchSystem] Studio reserved mock rematch run ...`.

## Checks

- Studio (game dev place, 2026-11-25), one player:
  - A wipe opened the vote ("Play Again (Same Team)", then "Ready 1/1" after a client
    `PlayAgainVote`).
  - The mock rematch was reserved, and the lobby return skipped the voter.
- **Not verified (needs the published place):**
  - the real reserved-server teleport and the rematch arrival
  - "Second Run Started" on the new server
  - the lobby after an acknowledged recap
  - a two-to-three-player vote
