# Run settlement

## Purpose

Seal expedition rewards/stats into durable per-player receipts, then show the recap and return the crew to the lobby. [RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau) also sends pending recaps for final departures. Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau): priority 22; counts personal enemy defeats, builds Won/Lost receipts at run end, delivers final-departure receipts, retries confirmation, publishes recap state, and waits for ready/countdown before return.
- [RunSettlementRules](../../src/shared/Modules/RunSettlementRules.luau): bounds/normalizes receipts and pending recaps; builds current/legacy departure envelopes.
- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) and [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau): apply/dedupe receipts, confirm saved markers, or queue ProfileStore messages for disconnected players.
- [RunSessionSystem](RunSessionSystem.md) supplies pending StarDust/departure facts; [EnemySystem](../../src/server/Systems/EnemySystem.luau) supplies defeat events; [RunState](RunState.md) supplies outcome/participant roster; [RunReturnSystem](RunReturnSystem.md) performs transport; [FoundationUIController](FoundationUIController.md) presents recap snapshots.
- `settle` takes its run id from `RunSessionSystem.GetEffectiveRunId()` instead of making its own `local-<GUID>`, so a Studio recap matches the [IndexSystem](IndexSystem.md) writes (2026-11-03). [Server](../../src/server/Systems/RunSettlementSystem.luau).

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines server `RunRecapSnapshot` (result/day/rescues/personal kills/earned and balance StarDust/elapsed/ready count/return clock) and client `RunRecapReady` boolean. The [server](../../src/server/Systems/RunSettlementSystem.luau) only accepts true from a participant after settlement readiness and enforces a cooldown. Clients never submit reward totals.

The [system](../../src/server/Systems/RunSettlementSystem.luau) waits for every receipt to be confirmed on an active profile or durably queued through ProfileStore before publishing Ready. Current final departures receive V1 compatibility then V2 pending-recap messages for the same run; [mutation rules](../../src/server-shared/Data/ProfileMutationRules.luau) deduplicate rewards and retain the pending recap. Return starts when connected participants are ready or the server clock reaches its deadline. BindToClose allows a bounded wait for outstanding settlement/departure delivery and warns on timeout. Analytics calls are skipped in Studio.

## Config

`FOUNDATION.SETTLEMENT` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau): return countdown, retry delay, ready-command cooldown, countdown polling, shutdown confirmation timeout/polling. Persistent receipt retention/save timings come from `FOUNDATION.PROFILE` through [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).

## Known issues

- (verify) Durable queue acceptance for an offline user means the message is queued, not that their next profile load has already applied/saved it. Test both sides of the [message path](../../src/server-shared/Data/PlayerDataService.luau) in published servers.
- [RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau) retries while running but warns if shutdown confirmation times out. Failure/retry and duplicate-message cases have not been exercised in this documentation pass.

## Dev runs (2026-11-22)

From the [dev-panel spec](../specs/dev-panel.md) ([DevPanel](DevPanel.md)).
- When `DevRun.IsActive()` at settlement, `buildRecap` marks the recap `devRun`: receipts are built
  for the recap screen only, none is applied or messaged, StarDust shows 0 and the Ready message reads
  "DEV RUN - NOT SAVED". `receiptsDurablyConfirmed` is set at once, so `BindToClose` doesn't wait.
- A departure during a dev run sends no receipt. The run funnel logs nothing in a dev run.
- Not checked in Studio: a dev run's end screen (verify).

## Play Again vote (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md), part 3. 59% of players who finished a test-launch run never started another.

- **Vote window:** after every receipt is durably confirmed, the end screen opens a
  `PLAY_AGAIN.VOTE_SECONDS` (15) vote in place of the 12 s return countdown. `returnAt` is the
  vote's end.
- **`PlayAgainVote(true)`** (FoundationNetwork, client -> server) is accepted only while the vote is
  open, from a participant, once, with `VOTE_COOLDOWN_SECONDS`.
- **The latest choice counts:** Play Again and Back to Lobby (`RunRecapReady`) replace each other.
- **Attributes:**
  - `PlayAgainVotes` / `PlayAgainRemaining` on Workspace
  - `PlayAgainVoted` on the voter
  - analytics event `PlayAgainPressed` (fields: votes, crew left)
- **When it ends** (`PlayAgainRules.Resolve`: everyone chose, nobody left, or time ran out):
  - `RunReturnSystem.BeginReturnToLobby(0, voterUserIds)` sends the others.
  - [RematchSystem](RematchSystem.md) takes the voters.
  - With no votes, everyone goes to the lobby as before.
- **HUD:** `HUDResults` clones the artist's `ReturnB` into `PlayAgainB` on the left half of
  `BottomH`, and ReturnB takes the right half (decision A4). The artist should place a real
  PlayAgainB (verify).
