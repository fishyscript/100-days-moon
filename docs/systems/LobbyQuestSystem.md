# Lobby Daily Quests

## Purpose

Three daily quests per player, counted in runs and claimed in the lobby for
coins, shown in the artist's `LobbyHUD.QuestsF`. Spec:
[lobby-quests](../specs/lobby-quests.md) (approved 2026-11-07, "Approve as is").

## Code

- [QuestConfig](../../src/shared/Config/QuestConfig.luau) (`GameConfig.QUESTS`):
  the 12-quest pool by tier, rewards (15 / 30 / 50 since the 2026-11-22 [economy rebalance](../specs/economy-rebalance.md); were 40 / 75 / 125), cooldowns, panel timings
  and text.
- [QuestRules](../../src/shared/Modules/QuestRules.luau) (pure):
  - `PickQuests(userId, day)`: one quest per tier. A small integer generator
    keeps every product under 2^53, so the server and client pick the same.
  - `Normalize`, `EnsureDay` (the day rollover pays finished, unclaimed
    quests, and only ever moves forwards, so a server clock a little behind
    at midnight can't reset a newer day), `AddProgress`, `Claim`, `GetQuests`,
    `SavedHasClaim` (a save from a later day also holds an earlier claim).
- **Profile:** `Quests = { Day, Progress, Claimed }` in
  [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau);
  `PlayerDataService.UpdateQuests` and the `QuestClaim:<day>:<id>` save
  marker.
- [QuestProgress](../../src/server-shared/Quests/QuestProgress.luau):
  `Add(player, kind, amount)` in memory; it saves with the run's saves.
- [QuestTrackingSystem](../../src/server/Systems/QuestTrackingSystem.luau)
  (game place):
  - **Events:** food eaten, mining hits, fuel accepted, caches opened (new
    `LootCacheSystem.OnOpened`), aliens defeated, items crafted, rescues (new
    `RescueSystem.OnDelivered`, for every participant), days advanced and
    raids finished.
  - **Who counts:** participants only. Days and raids count only players
    alive in the run.
  - **Days** follow the game's day counter, so a night that adds rescue bonus
    days counts each of them. **Raids** count only when cleared (not aborted
    or cancelled).
  - `Bind(sources)` takes the event sources, so tests can pass fakes; `Init`
    wires the real systems.
- [QuestSystem](../../src/lobby/server/Systems/QuestSystem.luau) (lobby):
  - **Requests:** Sync and Claim through
    [QuestNetwork](../../src/shared/Modules/QuestNetwork.luau). A claim saves
    with its marker before answering `Claimed`. Claims are rate-limited per
    quest, so claiming two finished quests in a row doesn't wait. A claim on
    yesterday's quest that the rollover just paid answers as paid.
  - **Snapshots:** sent on every profile publish and at midnight UTC.
  - **Studio only:** the `StudioQuestsComplete` player attribute finishes
    today's quests, so claims can be tested in the lobby.
- **Client:**
  - [QuestsController](../../src/lobby/client/Controllers/QuestsController.luau)
    attaches the LobbyHUD Quest button with `LobbyHUDController.SetHandler`.
  - **Closing:** "Close Quests", gamepad B, the class menu or party picker
    opening, or the shop opening.
  - **Timer:** the countdown to the next day ticks once a second while open.
  - **"!":** [QuestLink](../../src/lobby/client/Modules/QuestLink.luau)
    carries it for the Quest button.
  - [QuestsView](../../src/lobby/client/UI/QuestsView.luau) binds `QuestsF`
    by name, checks the artist's classes, and turns the first sample row
    into the template. Each row shows the bar, "4/15", the reward, and
    CLAIM! / Not Ready / Claimed from the row's `ReadyID` / `NotReadyID` art.
    Motion follows the spec, and reduced motion shows end states.
  - **Scales:** one script UIScale per node (press on ClaimB, the ready pulse
    and claim pop on GlowH, the open pop on the row), and none on a node that
    has an artist UIScale.

## Tests

- [QuestRulesTests](../../src/server/Tests/QuestRulesTests.luau) (83 cases)
  and [QuestTrackingTests](../../src/server/Tests/QuestTrackingTests.luau) (19,
  fake event sources) in the default list of
  `tools/expedition-integration/run-rules-tests.mjs`.
- The profile suite checks the `QuestClaim:` marker, including a later day's
  save.
- The class-shop runners bundle `QuestConfig` and `QuestRules`, because
  `ProfileTemplate` needs them.

## Studio check (2026-11-07, lobby dev place)

- **Panel:** Play built three rows from the server ("Open a supply cache",
  "Craft 3 items", "Rescue 5 astronauts"). The Quest button opened the panel,
  and the countdown ticked.
- **Claims:** after `StudioQuestsComplete`, every row showed CLAIM!. Claiming
  one raised the coin label from 0 to 40 and showed Claimed. A second press
  did nothing, and Close Quests closed the panel.
- **Console:** no errors from the quest code.

## Known issues

- **(verify)** The Quest button's "!" with a finished quest. The frame and the
  `LobbyHUDController` hookup exist (2026-11-08), but no Play has finished a
  quest since.
- Not yet played: progress counting in a real run (game place).
- **Picks aren't saved:** they're worked out from the user id and day. A
  `POOL` edit, or a lobby and game server on different versions, gives
  different picks for that day, and progress on the old picks is lost.
- **Second Play check (after the review fixes):** the rows built with one
  UIScale per node and no console errors, but Studio's input tool timed out,
  so the claims weren't pressed again.
- Old servers drop the `Quests` table when saving; publish both places
  together.

## Bigger panel (2026-11-21)

- `QuestConfig.UI.PANEL_SIZE_SCALE` (1.3) grows the artist's `QuestsF` when QuestsController binds
  ([LobbyPanelScale](../../src/lobby/client/UI/LobbyPanelScale.luau): it multiplies Size once per
  copy, since QuestsView animates a UIScale on the panel). Human, chat: "scale up the quest and
  settings UI for the lobby". Studio: 0.275 x 0.574 to 0.357 x 0.747 of the screen.
