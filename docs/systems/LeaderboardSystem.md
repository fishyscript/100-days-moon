# Lobby Leaderboards

## Purpose

Three global all-time top-10 boards in the lobby: **Wins** (left), **Best Day** (centre)
and **Aliens Defeated** (right). Specified and approved in
[lobby-leaderboards](../specs/lobby-leaderboards.md) (chat, 2026-11-07).

## Code

- [LeaderboardScores](../../src/server-shared/Data/LeaderboardScores.luau) (both places):
  - **Trigger:** follows `PlayerDataService.OnSnapshotChanged`. A profile load backfills
    old stats, and every settlement path is covered.
  - **The write:** each board score that changed since this server last wrote it goes
    through `UpdateAsync` with a max-merge, so a stored score never drops. There are 3
    attempts with backoff.
  - **Failure:** clears the "written" mark so the next snapshot retries.
  - **Skips:** zeros, invalid values and Wins above RunsPlayed.
  - **Studio:** never writes.
- [LeaderboardSystem](../../src/lobby/server/Systems/LeaderboardSystem.luau) (lobby,
  priority 90):
  - **Startup:** starts the writer, then binds the three board SurfaceGuis under
    `Workspace.GameMap`.
  - **Reading:** every 120 s, reads each store's top 100 (`ROWS`, one
    `GetSortedAsync` page), with 2 s between boards.
  - **Names:** display names come in one `UserService` batch and are cached. A failed
    lookup shows `@userId` and retries on the next refresh.
  - **Drawing:** the rows go into Workspace on the server and replicate to clients. A
    failed read keeps the rows already shown.
- [LeaderboardScoreSystem](../../src/server/Systems/LeaderboardScoreSystem.luau) (game):
  only starts the writer, since runs settle there.
- [LeaderboardRules](../../src/server-shared/Data/LeaderboardRules.luau): pure rules for
  scores, merge, page parsing, value text and board assignment. Tested by
  [LeaderboardRulesTests](../../src/server-shared/Tests/LeaderboardRulesTests.luau) through
  `node tools/leaderboards/run-leaderboard-tests.mjs`.

## Remotes and data

- **No remotes:** nothing comes from a client.
- **Stores:** `HundredDaysMoon_LB_Wins_v1`, `HundredDaysMoon_LB_BestDay_v1` and
  `HundredDaysMoon_LB_Kills_v1` are OrderedDataStores. The key is the userId as a string,
  and the value is a whole number.
- **Sources:** the saved profile stats `Wins`, `BestDay` and `TotalEnemyKills`, read
  through the profile snapshot.

## Board models and layout

- **Which model is which:** the boards are the `GameMap` models with a child named `Part`
  that holds a SurfaceGui. Every `Part` child is checked.
  - A `Leaderboard` string attribute on the model (`Wins`, `BestDay` or `Kills`) pins it to
    a board key.
  - Only when exactly three such models exist do the unpinned ones take the config order,
    left to right (+X).
  - With any other count, only pinned models are drawn and one warning is logged. A
    fourth sign built the same way therefore can't be drawn over. If the map gains one,
    add the attribute to the three boards.
- **Artist template:** when a board's SurfaceGui has `RowsF.RowTemplateF` (with `RankT`,
  `AvatarI`, `NameT` and `ValueT`, plus `TitleT` and `StatusT`), it's used as is.
  - Each row gets a `Rank` attribute.
  - **Per-position rows:** a `Row1TemplateF`, `Row2TemplateF` and so on beside
    `RowTemplateF` (`RANK_TEMPLATE_FORMAT`) is cloned for that position instead. Rows are
    drawn in rank order, so that's the podium styling.
- **Stand-in:** otherwise code builds a plain `LeaderboardStandIn` layout and hides the
  "Leaderboards Coming Soon" placeholder. It doesn't scroll, so it draws only the first
  `STAND_IN.MAX_ROWS` (10).

## Board design (2026-11-08)

The human asked to "make it look nicer" and said the placeholder sign was minimal effort,
"so don't use that as a style" (chat, 2026-11-08). Then: "it should show top 100".
- **Builder:** [build-leaderboard-ui](../../tools/ui/build-leaderboard-ui.luau) builds
  `BoardF` in each board's SurfaceGui (Studio Edit mode, then save the place).
  - It pins each model with its `Leaderboard` attribute (Wins, BestDay, Kills, by +X).
  - It hides the placeholder `Frame`, leaving it in the place.
  - Re-running it rebuilds `BoardF`.
- **Look:**
  - Dark slate panels, each board with its own accent: amber for Wins, cyan for Best Day,
    green for Aliens Defeated.
  - The header has the title, an "ALL-TIME TOP 100" tag, an accent glow and a divider.
  - Rows have a rank pill, a round avatar, the name and a value pill.
  - `Row1TemplateF` to `Row3TemplateF` are gold, silver and bronze, with a crown on #1.
- **Colours are low-saturation** because the lobby's `ColorCorrection` adds +0.4
  saturation. The first navy draft read as royal blue on the board.
- **Scrolling:** `RowsF` is a ScrollingFrame showing ten rows. `CanvasPosition` is local,
  so each player scrolls their own view while the server fills all 100 rows.
  - The SurfaceGui has `Active` on, with `LightInfluence` 0 and `Brightness` 1.
- **Checked in lobby Play (2026-11-08, Studio fixture):**
  - all three boards drew 100 rows, the podium rows and the crown;
  - setting `CanvasPosition` showed rows 44-53;
  - a simulated mouse-wheel scroll over the Wins board moved the list (0 to 300 px).
- **(verify)** Touch-drag scrolling on a phone, and whether a drag on the board fights
  the camera.
- **Cost:** each client loads up to 300 avatar headshots (`THUMBNAIL_FORMAT`, 150 px),
  and one refresh resolves up to 100 names per board in one `UserService` batch (its
  limit is 200).

## Config

[LeaderboardConfig](../../src/shared/Config/LeaderboardConfig.luau) holds:
- `BOARDS`: key, snapshot field, store, title, value format and clamp for each board;
- the rows, refresh, spacing and write retries;
- the board lookup names, text, the thumbnail format and the `Rank` attribute;
- the Studio fixture;
- the stand-in layout.

## Testing in Studio

- **Sample rows:** during a lobby Play, set the Workspace attribute
  `StudioLeaderboardFixture` to true from the server. The sample rows draw at once, even
  while a live read is still yielding. Clear the attribute to go back to the live stores.
- **Stuck on "Loading...":** on 2026-11-07 Studio's DataStore calls stalled after several
  Plays. ProfileStore's "Roblox API services available" line stopped printing, and a
  probe `GetAsync` never returned, so the boards stayed on "Loading...". Restarting
  Studio clears this. See the `studio-http-stall` memory note.

## Known issues

- **(verify)** Text size on a phone from the lobby floor. The board rows are one stud
  (50 px) tall, with 32 px names.
- **(verify)** The first live writes and reads. Studio can't write, so the end-to-end path
  is unproven until the lobby and game places are published.
- **Right to be forgotten:** an erasure request must also `RemoveAsync` the user's key in
  all three stores. Nothing automates that yet.
- **Resets:** a reset or banned profile keeps its board score until removed by hand
  (max-merge).
- **Extra DataStore calls:** each profile load makes up to three `UpdateAsync` calls even
  when nothing changed, because the server can't know what's stored without a read.
  - A lobby → game → lobby round trip costs about 9 calls for at most 3 real writes.
  - Fine at launch scale. If DataStore budget ever runs short, record the last submitted
    scores in the profile.
- **Display names:** cached for `NAME_CACHE_SECONDS` (30 min), so a rename shows up within
  that time.
- **Errors:** a refresh error in one board is caught and logged, and the other boards and
  later refreshes carry on.
