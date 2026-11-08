# Lobby Leaderboards

Status: **approved 2026-11-07** (chat: "Yes lets do wins, best day, and aliens
defeated"), and built the same day (see [Build notes](#build-notes-2026-11-07)). The
other questions were left at the drafted recommendations, which the approval prompt said
"Approve as drafted" would accept: all time, top 10, a code stand-in layout, and Wins on
the left, Best Day in the centre, Aliens Defeated on the right.

The user asked in chat on 2026-11-07: "can you get started on the leaderboards? We have 3
in the game that need to be implemented. What should the leaderboards measure?"

## Goal

Fill the three lobby boards with global top-10 rankings, so players have something to
chase between runs and new players see what a good run looks like. Today each board
shows a placeholder.

## Recommendation: what the boards measure

| Board | Stat | Saved field | Why |
|---|---|---|---|
| Centre | **Best Day**: highest day reached in any run | `Stats.BestDay` | This is the game's goal, and every player understands it. Infinite mode lets it pass 100, so the top never caps out. It matches the best-day tag already shown over each lobby player. |
| Left | **Wins**: runs survived to day 100 | `Stats.Wins` | Rewards mastery that repeats, not one lucky run. An infinite run that wipes past the milestone also counts (`RunModeRules.GetWipeResult`). |
| Right | **Aliens Defeated**, all time | `Stats.TotalEnemyKills` | A big, fast-growing number that rewards play time and raids. It's the most common "grind" board players expect. |

**Alternative for the third board: Astronauts Rescued** (`Stats.TotalAstronautsReturned`).
- **For it:** rescue is this game's own mechanic, and it rewards team play.
- **Against it:** the numbers are smaller and climb slowly, so the board changes less.
- Either is a one-line config change.

**Not recommended:**
- **Star Dust:** it's spendable, so the balance goes down after purchases. It would also
  turn into a pay-to-rank board if Star Dust is ever sold.
- **Runs Played:** it rewards losing.

All four stats already exist in the profile. A run settlement updates them through
[ProfileMutationRules.ApplySettlement](../../src/server-shared/Data/ProfileMutationRules.luau),
so no new tracking is needed.

## Questions for approval

1. **Stats:** approve Best Day, Wins and Aliens Defeated, or swap in Astronauts Rescued.
2. **Time window:** all time (recommended for launch: simplest, and the boards fill
   faster), or weekly resets (better for newcomers later; adds a week key to each store
   name).
3. **Rows:** top 10 per board (recommended; readable on a phone from the lobby floor).
   - **Changed 2026-11-08 to the top 100** (human, chat: "it should show top 100"). The
     board shows ten rows at a time and each player scrolls the rest. See
     [LeaderboardSystem](../systems/LeaderboardSystem.md#board-design-2026-11-08).
4. **Board layout:** the boards' SurfaceGuis are placeholders. Either the artist builds
   one board template (names under [UI handoff](#ui-handoff)), or code builds a plain
   stand-in in the meantime, the way the Index did on 2026-11-03.
   - Recommended: the stand-in first, so the data path can be tested now; the artist's
     template replaces it with no code change.
5. **Order:** left Wins, centre Best Day, right Aliens Defeated. Or another order.

## What exists today

- **The boards:** three models in the lobby place: `Workspace.GameMap.Model`, each with a
  `Part.SurfaceGui`.
  - They stand side by side at x ≈ 241, 278 and 319, and z ≈ −134 (Studio Edit,
    2026-11-07).
  - Each SurfaceGui uses PixelsPerStud 50 and holds one `Frame.TextLabel` reading
    "Leaderboards Coming Soon".
  - The three models share the name `Model`, so code can't tell them apart yet. See
    [UI handoff](#ui-handoff).
- **Saved stats:** in [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau)
  and clamped in
  [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) `sanitize`:
  - `BestDay`: 0 to 65535;
  - the counters: 0 to 4,000,000,000.
- **Settlement:** happens in the game place. `RunSettlementSystem` calls
  `PlayerDataService.ApplySettlementReceipt`.
- **Studio:** profiles use `ProfileStore.Mock` (`PlayerDataService.luau:70`), so Studio
  play never saves.
- **Existing OrderedDataStores:** none in `src/`.

## Server and client split

### Both servers (`src/server-shared`): writing scores

New `Data/LeaderboardScores.luau`, called from `PlayerDataService`:

- **When the profile loads** (either place): submit all three stats. This backfills
  players who earned stats before the boards existed.
- **After a settlement is applied** (the game place): submit the stats that changed.
- **The write:** each submit is `UpdateAsync(tostring(userId), max(old, new))`.
  - The stats only ever rise, so a stale or out-of-order write can't lower a score.
  - Run off the calling thread, with up to 3 retries and backoff.
- **Skips:** a submit is skipped when the value equals the last one written this session.
- **Studio:** writes nothing (`RunService:IsStudio()`), the same as the profile mock.
- **Sanity:** the values are already server-clamped profile data, and nothing comes from
  a client. A value is skipped if it isn't a whole number in range.
  - A Wins value above `RunsPlayed` is skipped as impossible.

### Lobby server: reading and drawing

New `src/lobby/server/Systems/LeaderboardSystem.luau`:

- **Reading:** every `REFRESH_SECONDS` (120), read each store with
  `GetSortedAsync(false, 10)`, one board at a time, spaced out.
- **Names:** resolved with `UserService:GetUserInfosByUserIdsAsync` (display name), cached
  for the server's life. Unknown or failed lookups show `@<userId>`.
- **Avatars:** `rbxthumb://type=AvatarHeadShot&id=<userId>&w=150&h=150`, with no web call.
- **Drawing:** the server writes the rows into the boards' SurfaceGuis in Workspace, so
  they replicate to every client. No client code or remote is needed.
- **Failure:**
  - A failed read keeps the last rows.
  - A board that has never loaded says "Loading…".
  - An empty store says "No runs yet".
- **Studio:** reads the live stores when Studio has API access. With the
  `StudioLeaderboardFixture` Workspace attribute set, it fills fixed sample rows so the
  layout can be checked without data.

### Clients

None. The boards are world UI drawn by the server.

## Remotes

None.

## Data saved

Three new OrderedDataStores. The key is the userId as a string, and the value is a whole
number:

- `HundredDaysMoon_LB_BestDay_v1`
- `HundredDaysMoon_LB_Wins_v1`
- `HundredDaysMoon_LB_Kills_v1` (or `_Rescues_v1`)

The player profile is unchanged.

**Removal (right to be forgotten):** an erasure request must also call `RemoveAsync` on
each store for that userId. Check how profile erasures are handled today and add the
stores to that step. **(verify)**

**Budget:** per minute, the lobby makes 3 reads per 120 s. Writes are at most 3 per
player per profile load or settlement. Both are far inside Roblox's per-server limits.
**(verify)** the exact limits against the current DataStore docs before release.

## Config

New `src/shared/Config/LeaderboardConfig.luau`:

- `BOARDS`: an ordered list. Each entry has:
  - `key`;
  - `statField`;
  - `storeName`;
  - `title` ("BEST DAY", "WINS", "ALIENS DEFEATED");
  - `valueFormat` ("Day %d", "%s");
  - `boardName`, the model name it binds to.
- `ROWS = 10`, `REFRESH_SECONDS = 120`, the read spacing, and the retry count and backoff.
- The avatar thumbnail size, the loading and empty text, and `STUDIO_FIXTURE_ATTRIBUTE`.

## UI handoff

For the artist, or for the code stand-in to follow:

- Rename the three board models to `LeaderboardBestDay`, `LeaderboardWins` and
  `LeaderboardKills`.
  - Or keep the names and add a `Leaderboard` attribute (string key) to each `Model`.
  - The attribute is safer, since a map edit can't silently swap boards.
- In each board's `Part.SurfaceGui`:
  - `TitleT`: the board title (code sets the text from config);
  - `RowsF`: holds one hidden `RowTemplateF`. It contains:
    - `RankT`;
    - `AvatarI` (ImageLabel);
    - `NameT`;
    - `ValueT`.
    Code clones it per row, and `RowsF`'s UIListLayout orders the rows.
  - `StatusT`: the loading, empty and error line.
- Rows 1–3 may get an attribute-driven highlight (`Rank` attribute on the row) for the
  artist to style.
- Text must stay readable from the lobby floor on a phone (verify by screenshot at phone
  size).

## Tests

- `src/server-shared/Tests` (offline runner): the score rules.
  - Values that aren't whole numbers, are out of range, or are NaN are rejected.
  - A Wins value above RunsPlayed is rejected.
  - Max-merge never lowers a stored value.
  - The same value is skipped.
- The board formatting rules: rank and name fallback, the value format, thousands
  separators.

## Playtest acceptance

1. **Studio, fixture on:** all three boards show 10 rows with their titles. From the
   spawn, at desktop, tablet and phone sizes, the names and values are readable.
2. **Studio, fixture off, no data:** each board says "No runs yet" or keeps loading, and
   there are no errors.
3. **Live test server:**
   - A new player joins the lobby, and their stats are submitted.
   - Within `REFRESH_SECONDS` they appear on a board if they rank.
   - After a run, the game place's write shows on the lobby board within one refresh.
4. **DataStore failure:** forcing a read error leaves the last rows and logs one warning.

## Out of scope

- Weekly or seasonal boards, unless chosen in question 2.
- Friends-only boards, and showing the viewer's own rank.
- Rewards for top ranks.
- Any leaderboard in the game place.

## Risks

- **Ties at the top:** Best Day will tie at 100 until infinite-mode runs pass it.
  OrderedDataStore orders ties arbitrarily. Acceptable for launch.
- **Ban and reset:** max-merge means a reset profile keeps its old board score. Removing
  someone needs `RemoveAsync` (an admin step).
- **Existing data:** players who never return to the lobby after launch aren't backfilled
  until they do.

## Build order

1. Config, the score rules and tests.
2. Score writes in `PlayerDataService`.
3. The lobby read and draw, with the Studio fixture and the code stand-in layout.
4. Studio playtest and screenshots, review, docs, commit.

## Build notes (2026-11-07)

How the build differs from the plan above, and why:

- **Score writes:** they follow `PlayerDataService.OnSnapshotChanged` instead of calls
  added inside `PlayerDataService`.
  - Another session (the lobby shop build) had `PlayerDataService.luau` open, uncommitted.
  - The signal fires from `PublishSnapshot`, which every load and settlement path already
    calls.
  - [LeaderboardScores](../../src/server-shared/Data/LeaderboardScores.luau) is started by
    the lobby's [LeaderboardSystem](../../src/lobby/server/Systems/LeaderboardSystem.luau)
    and the game's
    [LeaderboardScoreSystem](../../src/server/Systems/LeaderboardScoreSystem.luau).
- **Zero scores:** never submitted, so new players don't fill the stores with zeros.
  Reads also skip them (`GetSortedAsync(false, 10, 1)`).
- **Board models:** the three are all named `Model`, so they're found as the `GameMap`
  models with a `Part` child that holds a SurfaceGui.
  - A `Leaderboard` attribute (`Wins`, `BestDay` or `Kills`) pins a model.
  - Only when exactly three are found do unpinned models take the board order, left to
    right by X. In Studio that put Wins at x ≈ 241, Best Day at x ≈ 278 and Aliens
    Defeated at x ≈ 319.
  - With any other count, only pinned models are drawn, so a new sign can't be drawn
    over, and one warning is logged.
- **Stand-in layout:** uses the placeholder sign's font (`rbxassetid://12187365364`, Bold).
  It hides the placeholder's `Frame`, leaving it in the place.
- **Artist template:** if the SurfaceGui holds a `RowsF.RowTemplateF` (searched
  recursively, with `TitleT` and `StatusT`), that template is used instead and podium
  colours are left to the artist.
- **Studio:** setting the Workspace attribute `StudioLeaderboardFixture` in a Play server
  fills each board with ten "Sample Player" rows.

**Checks:**
- `node tools/leaderboards/run-leaderboard-tests.mjs` passes 50 checks.
- `luau-lsp analyze` is clean for all new files.
- **Lobby Studio Play:**
  - the boards bound in the approved order;
  - the live stores read as empty ("No runs yet");
  - the fixture rows rendered with avatars, display names and grouped values;
  - `UserService` resolved display names;
  - turning the fixture off returned the boards to "No runs yet".
- **Game Studio Play:** `LeaderboardScoreSystem` initialized and started without errors.
- **Not testable in Studio:** writes (skipped by design). The first live server will show
  them.

### Review (2026-11-07)

A fresh Claude reviewer found no critical or high issues.

**Fixed:**
- **Board detection guessed (medium):** a fourth sign of the same shape could have been
  drawn over. Assignment is now fail-closed, as described above, and every `Part` child is
  checked.
- **Incomplete artist template:** now logs a warning before the stand-in is drawn.
- **Refresh loop:** a refresh error can no longer freeze the boards. Each board refreshes
  under `xpcall`.
- **Config typo:** a missing snapshot field now logs a warning, where before that board
  silently never wrote.
- **Display names:** they now expire after 30 minutes.

**Logged in the system note instead:**
- extra `UpdateAsync` calls on each profile load;
- the manual removal step for erasures.

**Re-played in the lobby Studio:**
- **Sample rows:** they now draw at once, even while live reads yield.
- **Order:** the boards still bind in the approved order.
- **DataStore stall:** the same session hit a Studio-wide DataStore stall, where
  ProfileStore's API check and a probe `GetAsync` never returned. The live "No runs yet"
  check is from the first Play, before the stall.
