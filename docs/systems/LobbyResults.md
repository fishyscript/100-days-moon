# Lobby Results

## Purpose

A player back from a run sees the same white results card in the lobby as at the end
of the run, filled with their saved recap. **Continue** acknowledges it. It replaced the
old blue React recap (`MoonViews.PendingRecap` with a CLAIM button). The human asked on
2026-11-14 to "wire the run ending UI to the lobby as well since the lobby still uses
the old one" (chat, relayed by the main session). The game's card and its rules are in
[end-of-run-results](../specs/end-of-run-results.md) and
[HUDController](HUDController.md).

## UI

- **`StarterGui.LobbyResultsUI`** (lobby place, Studio): a ScreenGui holding the game's
  `HUD.ResultsDimF` and `HUD.ResultsF`, copied unchanged from the game place by Claude
  on 2026-11-14 with `SerializationService`. The game's `ResultBannerF` was not copied,
  because the lobby shows no banner.
- **ScreenGui settings:** like the game's `HUD`: `IgnoreGuiInset` on,
  `DeviceSafeInsets`, `SafeAreaCompatibility` FullscreenExtension, `ResetOnSpawn` off,
  `Enabled` off until a recap shows. `DisplayOrder` is 85, above every other lobby
  screen, including the Foundation UI (80). The view sets it from config, and sets the
  dim and panel ZIndex from `HUDConfig.RESULTS` (20 and 21) so the dim never covers
  Continue.
- **Must be saved with the code.** If the place's `StarterGui` has no complete copy,
  the controller warns and acknowledges recaps with no card, so returning players can
  still queue (see Known issues).

## What it shows

| Piece | Lobby card | Game card |
|---|---|---|
| Title | `RUN LOST`, `SURVIVED!`, `RUN OVER` (a won run past day 100, which only infinite mode can do) or `LEFT RUN` (the player left the run) | the same, without `LEFT RUN` |
| Subtitle | `Day N Reached`, or `All 100 Days` for a win | the same |
| Rows | Astronauts Rescued, Aliens Defeated, Coins Earned (green dot), Coin Balance | the same, plus Mission Time first |
| Line under the stats (`CrewT`) | "3 New Index Entries" when the run added any | "Crew Ready 2/4" in parties |
| Retry line (`StatusT`) | "Saving Failed — Retrying" with the red dot while the server retries the save | the same |
| Button (`ReturnB`) | `Continue`; `Saving…` (50%, disabled) after a press or while saving; `Retrying Save…` while retrying | `Return to Lobby · 12` and its countdown |

- **No Mission Time:** the saved recap (`PendingRunRecap` in the profile) has no
  elapsed time, so the lobby leaves that row out. Adding it would change the saved
  profile shape, which needs the human's approval first. The four rows sit at the top of
  the artist's five-row space.
- **Copy and numbers** come from `HUDConfig.RESULTS`; the lobby-only strings are in
  `LobbyResultsConfig`. The index line uses `IndexConfig.COPY.RECAP_NEW_ENTRY` and
  `RECAP_NEW_ENTRIES`, now in Title Case like the card.
- **Sizes:** the same as the game: panel height `max(0.55 × screen, min(340 px, 0.9 ×
  screen))`, one shared row text cap of 0.049 × panel height, an 11 px floor, and the
  coin and retry dots placed beside the rendered text.
- **Motion:** opening matches the game: the dim fades in (0.25 s), the panel pops from
  0.85 (0.3 s Back) and the rows tick in 0.05 s apart. Closing (lobby only) fades the
  dim and panel out while the panel shrinks to 0.9 over 0.15 s. Reduced motion
  (`ReducedHudMotion`) shows end states.
- **Input:** the dim is `Active` while the card shows, so the lobby HUD under it can't
  be pressed. When the last input was a gamepad, Continue holds the selection the whole
  time the card shows, also while it waits, and the panel is a selection group that
  stops navigation at its edges. **(verify)** On phones the full-screen dim probably
  takes thumbstick touches, so players can't walk until they press Continue; keyboard
  and gamepad movement still work.

## Code

- [LobbyResultsConfig](../../src/shared/Config/LobbyResultsConfig.luau): GUI name,
  display order, the lobby rows (`HUDConfig.RESULTS.ROWS` without Mission Time),
  `TITLE_DEPARTED`, `CONTINUE`, `SAVING`, the 3 s acknowledgement retry, the
  missing-card warning and the close motion.
- [PendingRecapStore](../../src/shared/UI/Foundation/PendingRecapStore.luau): holds the
  latest pending recap, like the game's `RunRecapStore`. `RequestAcknowledge` sends
  `PendingRunRecapCommand` (Acknowledge, revision, run ID) once per snapshot revision.
  Any new snapshot clears the latch. If the server drops the command (its 1 s command
  cooldown) and nothing comes back, the latch clears after 3 s, so Continue returns.
- [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau): still
  the only owner of `PendingRunRecapSnapshot`. It checks the revision, renders, and then,
  in the lobby, publishes the snapshot to the store. `FoundationApp` still hides the rejoin card while
  a recap is pending, but no longer draws a recap.
- [LobbyResultsView](../../src/lobby/client/UI/LobbyResultsView.luau): binds the copied
  frames, clones one `StatH` row per lobby stat, and draws a `Model` built from the
  snapshot (`LobbyResultsView.Model`). Part names follow the game view
  ([HUDResults](../../src/client/UI/HUD/HUDResults.luau)).
- [LobbyResultsController](../../src/lobby/client/Controllers/LobbyResultsController.luau)
  (priority 88): binds each new `LobbyResultsUI` that reaches PlayerGui (a copy it
  already holds, an incomplete one or one already removed is ignored), renders on every
  store change, and plays `ui_confirm` on a successful press.
  - **Missing card:** the PlayerGui copy comes with the first character and can be late
    on a slow join, so the controller doesn't time it. Once the game has loaded it looks
    at the place's own `StarterGui.LobbyResultsUI`. If that is missing or incomplete, it
    warns once and acknowledges each recap without the card. Otherwise it waits for the
    copy.
- **Server:** unchanged. [RejoinSystem](LobbyRejoinSystem.md) sends the snapshot
  (Ready, Saving, Failed, Hidden), checks the acknowledgement's revision and run ID,
  clears the saved recap and retries the save.
- **Removed:** `FoundationApp`'s `PendingRunRecap`, `MoonViews.luau`,
  `useRecapReveal.luau` and the recap sizes in `MoonUIConfig`.

## Tests

- [run-lobby-results-tests.mjs](../../tools/hud/run-lobby-results-tests.mjs) runs the
  production view, controller, store and configs on the HUD engine doubles (90
  checks). It covers every state and label, the rows and dot, desktop, tablet and phone
  sizing, ZIndex, motion and reduced motion, one acknowledgement per press, the retry
  window, a close interrupted by a new recap, gamepad selection, a late PlayerGui copy,
  rebinding (same, new, broken and removed copies), the missing and incomplete card
  fallbacks, and the Foundation listener's revision checks. It also checks that the
  React recap is gone and the rejoin blocker stays.
- [run-results-tests.mjs](../../tools/hud/run-results-tests.mjs) (the game card) now
  checks that `FoundationApp` no longer uses `MoonViews`.

## Studio check

Lobby Studio Play on 2026-11-14 (Claude), synced from this branch's Rojo server, with
`LobbyResultsUI` copied into `StarterGui` but not saved:

- **Live binding:** the controller bound the PlayerGui copy: `DisplayOrder` 85, dim and
  panel ZIndex 20 and 21, its `LobbyResultsScale`, four rows, a selection group. The
  card stayed hidden with no recap pending. There was no missing-card warning, and a
  30 s Play logged no new errors or warnings.
- **Drawing at 1365 × 768 (the Studio viewport):** the lobby has no debug hook to plant
  a recap, and command-bar code gets its own module copies. So a command-bar script ran
  the production view module on a renamed copy of the card. For a lost run (day 37, 3
  astronauts, 41 aliens, +120 coins, 1,450 balance, 2 index entries) the card showed the
  four rows, the green coin dot, the index line and Continue, above the open Daily
  Rewards window. These states also drew as expected:
  - Saving: `Saving…` at 50%, not pressable.
  - Retrying: the status line with its red dot, and `Retrying Save…`.
  - Won: `SURVIVED!` with `All 100 Days`.
  - Left run: `LEFT RUN` with `Day 12 Reached`.
  - Closing.
- **Input:** a real mouse click on Continue fired it once. The dim was the topmost
  `Active` object over the lobby's Shop button, and a click there didn't open the shop.
  The control click after the card closed didn't open the shop either (the Daily
  Rewards window was open), so that click-through check is inconclusive.
- **Not checked in Studio (verify):**
  - The real path from a saved recap to the card. It needs a real return from a run,
    so test it on a test server after publishing.
  - Phone and tablet sizes. Only the offline sizing tests cover them.
- **Harness note:** requiring the view from the command bar also loads a second
  `FoundationNetwork`. Its ByteNet listener logged `attempt to index nil with 'reader'`
  for packets it doesn't know. Only the command-bar copy did this; a Play without it was
  clean.

## Known issues

- **Publish together:** the lobby place must be saved and published with
  `LobbyResultsUI` when this code ships. Without it, recaps are acknowledged with no
  card (a warning in the client log), so returning players can still queue but see no
  results.
- **Empty row slot:** the artist's stat area holds five rows, so one row's space stays
  empty above the index line (seen in a Studio preview on 2026-11-14).
- **Pressing twice:** `RejoinSystem` sends a new Ready revision whenever the profile
  snapshot changes. A press that crosses one is answered by Continue coming back, and
  the player presses again. The old recap behaved the same.
- **Back arrow on Continue:** the copied `ReturnB` keeps the artist's `Arrow` label
  (`<`) from "Return to Lobby", which reads oddly next to "Continue" (Studio
  screenshot, 2026-11-14). The code leaves the art alone; the human or the UI artist
  decides.
- **One-time copy:** if the game's `ResultsF` art changes, the lobby copy doesn't
  follow, as with [LobbySettings](LobbySettings.md).
- **Mission Time** needs a saved-profile change; see What it shows.
