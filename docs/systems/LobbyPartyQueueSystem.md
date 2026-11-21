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
- **Restyle in Studio (2026-11-08)** (chat: "remove their stroke, set the fontface to
  inter and remove the italicize. Also make it so that their size doesn't change based on
  how far you are from them"). It applies to every lobby billboard text: the six queue
  zones' `ZoneBillboard` and `Countdown`, plus the "Class Shop" and "Coming Soon" signs
  (`Workspace.Part.ZoneBillboard`).
  - **Text:** Inter (`rbxassetid://12187365364`), each label's weight kept, not italic.
    The `UIStroke`s were deleted.
  - **Fixed size:** sizes are in pixels, so they stay the same on screen at any distance:
    - `ZoneBillboard` is 100 x 100 and `Countdown` is 60 x 120. That's the closest look
      the artist's `UISizeConstraint`s (100 and 60) allowed before.
    - Both billboards of a zone share one `StudsOffset` (10.76, halfway between the old
      13.01 and 8.51). `SizeOffset` (0, 0.2) and (0, -1/6) push them 20 px above and below
      it, so they don't overlap from far away.
    - The two signs are 240 x 38.
  - These are Studio edits to the lobby place (no code), so they live in the saved place
    file.
  - **Checked** in lobby Play: "AVAILABLE" sits above "00:20", both the same size at
    about 23 and 120 studs, and "Class Shop" draws without its stroke.
  - The `PlayerBestDayTag` template (`ReplicatedStorage.LobbyUITemplates`) was left alone.
    It was already Inter Heavy with no stroke, and it still scales with distance over
    players' heads.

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

## Same-zone cooldown and far exits (2026-11-21)

- **Asked** (human, chat): a cooldown before rejoining the same queue zone; players who leave or
  disband a party land farther away; edge cases such as leaving the game in a solo party covered.
- **Cooldown:** the player who ends their own membership can't rejoin that zone for
  `LOBBY_QUEUE.SAME_ZONE_REJOIN_COOLDOWN_SECONDS` (5): cancelling the size menu, leaving, being
  kicked, or disbanding (the leader). Members released by someone else (a disband, the leader
  leaving the game) land far out but may queue again at once; so may a player whose teleport
  failed, and the Studio mock teleport blocks nobody. Other zones keep only the short
  `CANCEL_REENTRY_COOLDOWN_SECONDS` (0.75). A refused touch is pushed just outside with the cheap
  old exit (`getExitCFrame`), since it repeats on every touch; there is no message (the lobby has
  no toast to show one).
- **Far exit** (`getReleaseCFrame`, once per release): `LEAVE_EXIT_OFFSET_STUDS` (16) past the
  zone's edge, toward the queue centre first and then the zone's other sides, stepping inward by
  `LEAVE_EXIT_SEARCH_STEP_STUDS` until a spot would come within a zone's reach. A spot needs:
  - walkable floor (`LEAVE_EXIT_MIN_FLOOR_NORMAL_Y`) within `LEAVE_EXIT_MAX_FLOOR_STEP_STUDS` (3) of
    the real floor under the zone. The authored zones are tall volumes (about 17 studs), so their
    top face is not the floor: the first Studio run found every spot rejected until the floor was
    measured under the zone;
  - a clear straight ray from the zone at `LEAVE_EXIT_PATH_HEIGHT_STUDS` (no landing behind a wall);
  - room to stand: a `CONTAINMENT_PROXY_SIZE` box that also counts other players;
  - `LEAVE_EXIT_ZONE_CLEARANCE_STUDS` from every zone, so nobody lands in a second zone.

  A released party, or several players failing a teleport at once, are spread
  `LEAVE_EXIT_SPREAD_STUDS` apart. With no spot found it falls back to the old near exit.
- **Leaving the game:** `handlePlayerRemoving` marks the leaver (`leavingPlayers`) so their party
  is cleaned up without moving their character or giving them a cooldown; the cleanup runs in a
  `pcall`, so the per-player tables are always cleared after it. A solo leader quitting resets the
  zone (countdown stopped, nothing reserved); a leader quitting a bigger party releases the rest;
  a member quitting shrinks the party.
- **Checked:**
  - `tools/bug-reports/run-lobby-queue-tests.mjs`: 127 checks, new cases for self-leave, kick (and
    a different zone still open), cancel, disband spread (members not blocked), solo quit in Open
    and Selecting, leader and member quits, teleport failure, the Studio mock, no floor, blocked
    room, a raised counter, a wall, and a neighbouring zone.
  - Lobby Play in Studio, all six zones: enter, cancel, landed 16.0 studs past the edge with the
    root 3 studs above floor 1 stud from the zone's, clear of every zone; walking back in about 1 s
    later was refused and pushed 5 studs out; zone 1 accepted again after 5 s; leaving an open party
    the same; a solo party kicked mid-countdown left the zone AVAILABLE with its countdown off.
  - Review (a fresh subagent): its points are in (the floor window and path ray, the cheap
    refusal push, blocking only the actor, spread for teleport failures, the guarded cleanup).
- **Not checked:** two or more real players (the spread and a leader quitting with guests are
  offline only); a phone. Seen in the lobby console and older than this change:
  `[IndexController] The place ships only one of LobbyHUD and IndexUI` and asset 203785492's type
  mismatch. ByteNet "attempt to index nil with 'reader'" client errors appeared only when a test
  script required `Network` on the client (a second copy); a clean session had none.

## The cooldown walls the zone off instead of pushing out (2026-11-21)

- **Asked** (Human, chat, 2026-11-21 (playtested on mobile)): "instead of kicking the player out, just make it so that they can't walk into
  that queue zone to create a party for a second".
- A refused same-zone touch no longer teleports the player. `blockSameZone` publishes the block on
  the player (`LOBBY_QUEUE.BLOCKED_ZONE_ATTRIBUTE_NAME` = the zone's index,
  `BLOCKED_UNTIL_ATTRIBUTE_NAME` = server time it ends) and the client's
  [QueueZoneBlockController](../../src/lobby/client/Controllers/QueueZoneBlockController.luau) puts
  an invisible, client-only wall around that zone until then (the zone part grown by
  `BLOCK_WALL_PADDING_STUDS`, at least `BLOCK_WALL_MIN_HEIGHT_STUDS` tall). The server still refuses
  the zone either way.
- At expiry the server clears the attributes and admits a player whose root is inside the zone: a
  body already in a zone fires no new touch, so without this they would stand in it unseen.
- The short block on every other zone (`CANCEL_REENTRY_COOLDOWN_SECONDS`, 0.75 s) still pushes out
  to the near exit.
- Studio (lobby, desktop): after cancelling the size menu the wall went up (21.6 × 16.8 × 20.1),
  walking at the zone stopped just past its edge with no party, the wall went at 5 s, and walking in
  then opened the size menu. Tests: lobby queue tests, 133 checks (published block, no push-out,
  admitted at expiry from inside, not pulled in from outside).

- **Review fixes (2026-11-21):** the expiry admits a player only when their root is inside the zone's
  own footprint (`isRootInsideZone`, no `TOUCH_TOLERANCE_STUDS`), so someone waiting beside the zone
  or the wall isn't pulled in. The block is published after the player is moved out, and the client
  retries the wall every `BLOCK_WALL_RETRY_SECONDS` while the player still reads as inside (the move
  can replicate after the attributes). Tests: 135 checks, including a guest waiting just beside the
  zone at expiry.
