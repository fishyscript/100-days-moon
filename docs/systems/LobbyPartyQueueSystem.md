# Lobby party queue

## Purpose

Build a party from authored lobby queue zones, let its leader choose capacity, count down, reserve a run, and teleport the party. [PartyQueueSystem](../../src/lobby/server/Systems/PartyQueueSystem.luau) owns membership and travel; [PartyQueueController](../../src/lobby/client/Controllers/PartyQueueController.luau) owns capacity selection. Related references: [LOBBY_UI_VERIFICATION](../LOBBY_UI_VERIFICATION.md) and [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [PartyQueueSystem](../../src/lobby/server/Systems/PartyQueueSystem.luau): priority 10; zone phases `Available`, `Selecting`, `Open`, `Teleporting`; authored barriers/collision proxies; touch admission; membership cleanup; countdown and teleport failure handling.
- [PartyQueueController](../../src/lobby/client/Controllers/PartyQueueController.luau): binds authored `PartySizeSelection` after avatar spawn; selection, confirm/cancel, pending timeout, touch targets, controller feedback, and viewport layout.
- [RunSessionRouting](../../src/server-shared/RunSessionRouting.luau) reserves the server and route with the party's equipped class IDs. [LobbyPlayerListController](LobbyPlayerListController.md) presents the roster; [RunSessionSystem](RunSessionSystem.md) authorizes arrival.
- Retained alternate presentation sources: [PartyMenuPresentation](../../src/lobby/client/UI/PartyMenuPresentation.luau), [PartyMenuStyle](../../src/lobby/client/UI/PartyMenuStyle.luau), [PartySizeSelectUI template](../../src/lobby/client/UI/PartyMenuTemplates/PartySizeSelectUI.model.json), and [LobbyPlayerListUI template](../../src/lobby/client/UI/PartyMenuTemplates/LobbyPlayerListUI.model.json). The active controllers above bind authored UI directly.

## Remotes and data

[Network](../../src/shared/Modules/Network.luau) defines `PartyQueueRequest {action, partySize}`, `PartyRosterRequest {action, targetUserId}`, and `PartyRosterState {active, locked, capacity, leaderUserId, members}`. The [server](../../src/lobby/server/Systems/PartyQueueSystem.luau) checks cooldowns, queue readiness, finite integer party size, zone phase, membership, and leader authority; roster removal permits leader kick/disband or member self-leave only while open. Zone entry checks a living character and root overlap rather than trusting a client queue command.

The [queue](../../src/lobby/server/Systems/PartyQueueSystem.luau) blocks profiles that are unready, saving classes, traveling, awaiting rejoin checks, holding a rejoin option, or awaiting recap checks/acknowledgement. It publishes selection/zone attributes, reserves via [RunSessionRouting](../../src/server-shared/RunSessionRouting.luau), and sends `kind/version/runId/rejoin=false` TeleportData to the game place. In Studio it uses a mock reservation, skips teleport, and resets the queue. Party membership itself is server memory, not profile persistence.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `LOBBY_QUEUE`: map/zone/UI names, zone/party bounds, countdown duration/rates/polling, barriers/collision groups/proxy geometry, overlap/exit offsets, reentry/request/character timeouts, teleport retries/arrival buffer, and `UI` presentation settings. Reservation payload and storage timing use `FOUNDATION.RUN_SESSION` from [FoundationConfig](../../src/shared/Config/FoundationConfig.luau); the [queue](../../src/lobby/server/Systems/PartyQueueSystem.luau) also reads `PLACE_IDS.GAME` and `RUN.PLAYER_READY_TIMEOUT_SECONDS`.

## Billboard styling (2026-11-07)

The server writes only the zone billboards' text: the party count or status on
`ZoneBillboard.PartyText`, and the countdown on `Countdown.PartyText`. Font, colours and
strokes are the artist's, as set in Studio.
- **What changed:** the countdown used to be forced to white, and red for its last 5
  seconds. That overwrote the authored colour, so it was removed on request (chat,
  2026-11-07: "remove whatever code is overwriting the font and color of the billboard
  UIs for the queuing system").
- **Config removed:** `COUNTDOWN_WARNING_SECONDS`, `COUNTDOWN_NORMAL_COLOR` and
  `COUNTDOWN_WARNING_COLOR`.
- **Tests:** [the queue tests](../../tools/bug-reports/lobby-queue-tests.luau) assert that
  the authored colour never changes.

## Infinite zones (2026-11-05)

Zones listed in `LOBBY_QUEUE.INFINITE_ZONE_INDICES` (5 and 6) launch infinite runs
([spec](../specs/infinite-mode.md)).
- `getZoneMode(state)` passes the mode to `RunSessionRouting.ReserveRunAsync`, which
  stores it on the route. Teleport data is unchanged.
- The billboard's `PartyText` reads `INFINITE` while available and `INFINITE n / m`
  while open; only the text changes.
- **Tests:** `tools/bug-reports/run-lobby-queue-tests.mjs` (80) covers zones 5 and 6
  against 1 and 4.
- A published lobby-to-game teleport is (verify): Studio mocks the reservation.

## Known issues

- `IsTeleportPending(player)` is a read-only check for [RejoinSystem](LobbyRejoinSystem.md): it's true only while the player's zone is `Teleporting` and still lists them as a pending member. Source: [queue](../../src/lobby/server/Systems/PartyQueueSystem.luau).
- (verify) Published multi-player tests must cover failed/partial arrivals and retry deadlines; the [Studio branch](../../src/lobby/server/Systems/PartyQueueSystem.luau) intentionally skips real teleports.
- (verify) `PartyMenuPresentation` has no require consumer in the current `src` snapshot; confirm whether the alternate [templates/helper](../../src/lobby/client/UI/PartyMenuPresentation.luau) should remain. The active selector/roster expect different authored hierarchies.
