# End-of-run results (artist style)

Status: **approved** (human, 2026-10-18), now being built. This is the
second screen from the "Remaining UI" list in
[ui/figma-workflow.md](../ui/figma-workflow.md). Players need it to leave a
run, and today it's still in the old Mission Control style.

Figma draft (section `Results screen (draft)` on `02 / Components and exports`):
<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=129-347>. It has
four states (return window, waiting for crew, saving, retrying save) at
desktop 1920×1080, tablet 1024×768 and phone 844×390.

Sources:
- the human's go-ahead on 2026-10-18 (Claude Code session); the human
  asked for desktop drafts as well as phone
- [RunSettlementSystem.luau](../../src/server/Systems/RunSettlementSystem.luau) (flow and states)
- [FoundationNetwork.luau](../../src/shared/Modules/FoundationNetwork.luau) (`RunRecapSnapshot`, `RunRecapReady`)
- [FoundationApp.luau](../../src/shared/UI/Foundation/FoundationApp.luau) (`RunRecap`)
- `MoonViews.luau` (`Views.Recap`), deleted on 2026-11-14 when the lobby moved to this
  card ([LobbyResults](../systems/LobbyResults.md))
- [SurvivalHUDController.luau](../../src/client/Controllers/SurvivalHUDController.luau) (`GameHUD.ResultOverlay`)

## Goal

Show how the run ended, what the crew did, and the coins earned, in the
artist's style. Then send everyone back to the lobby. What happens and when
stays the same. This is a presentation change only.

## What exists today

1. **The run ends.** `workspace.RunState` becomes `Won` or `Lost`.
   `GameHUD.ResultOverlay` fades in big text: "DAY 100 SURVIVED" or "RUN
   LOST" (`VisualSystem.ShowResult`).
2. **The server saves** (`RunSettlementSystem.settle`). Every player gets
   `RunRecapSnapshot` with state `Saving` ("SYNCING RUN DATA"). While a
   save fails, it repeats as "RETRYING DATA LINK" every 2 s.
3. **Saved.** The state becomes `Ready`, with `returnAt` set to now + 12 s
   (`FoundationConfig.SETTLEMENT.RETURN_COUNTDOWN_SECONDS`). The React
   `RunRecap` panel shows:
   - EXPEDITION COMPLETE / ENDED
   - mission time, team rescues, hostiles defeated, coins earned, new
     balance, crew ready (x/y)
   - a "RETURN TO LOBBY" button that sends `RunRecapReady`
4. **Return.** When every connected player is ready, or the 12 s run out,
   `RunReturnSystem.BeginReturnToLobby` teleports the crew.

Snapshot fields:
- `state` (Hidden / Saving / Ready / Failed)
- `result` (Won / Lost / Departed)
- `dayReached`, `astronautsRescued`, `enemiesDefeated`, `starDustEarned`,
  `starDustBalance`, `elapsedSeconds`
- `readyCount`, `partySize`, `returnAt`, `message`

"StarDust" is the code name for coins; players see "Coins".

## The new look

One paper panel in the middle of a dimmed screen, built from the artist's
pieces (see [hud-design-system.md](../ui/hud-design-system.md)):

- **Dim:** black at transparency 0.45 over the world. The HUD's `Main`
  hides while results show, so the hotbar and hints don't sit under the
  panel.
- **Panel (`ResultsF`):**
  - the paper (`115345156641294`)
  - the curved header arrows (`83328097324165`) around the title
  - the title in Inter Black capitals: "SURVIVED!" when won, "RUN LOST"
    when lost. "DAY 100 SURVIVED!" didn't fit between the arrows at a
    readable size.
  - a Semi Bold subtitle with the day: "All 100 Days" or "Day 37 Reached"
- **Stats (`StatsH`):** five rows on the settings row backing
  (`124443291870397`), each with a label on the left and a value on the
  right:
  - Mission Time `42:18`
  - Astronauts Rescued `3`
  - Aliens Defeated `128`
  - Coins Earned `+450`
  - Coin Balance `2,310`

  Coins Earned uses the green dot (`accent-good`) like the good-news
  notifications.
- **Crew line (`CrewT`):** "Crew Ready 1/4" (only in parties of 2 or more).
- **Button (`ReturnB`):** the "< Close …" bar art (`132072706382037`). Its
  label depends on the state:

| State (snapshot) | Button label | Button | Other |
|---|---|---|---|
| Saving | "Saving Run…" | Disabled (50%) | Stats show as soon as they arrive |
| Retrying (Saving + retry message) | "Retrying Save…" | Disabled (50%) | A red-dot status line in the panel, where Crew Ready sits: "Saving Failed — Retrying". It's not a notification pill, because on phone the panel fills the screen height and a pill would cover the title |
| Ready | "Return to Lobby · 12" (counts down) | Ready | — |
| Ready, after I pressed | "Waiting for Crew · 8" | Disabled (50%) | "Crew Ready 2/4" updates live |

- **Copy:** Title Case, as in the rest of the artist's HUD. The labels move
  to config (`HUDConfig.RESULTS`).
- **Motion (in `HUDConfig.MOTION`):**
  - the dim fades in (0.25 s)
  - the panel pops in with Back Out (0.3 s), like the other panels
  - stat rows tick in one by one (0.05 s apart)
  - the countdown number does the same digit roll as the day counter
  - reduced motion jumps straight to the end
- **Sizes:**

  | Screen | Panel height | Text |
  |---|---|---|
  | Desktop 1920×1080 | 594 px | title 44 px, rows 22 px |
  | Tablet 1024×768 | 450 px | scaled like the artist's panels |
  | Phone 844×390 | 340 px (87% of the screen height) | 11 px minimum |

  On phone the panel is much bigger than the Settings panel. That follows
  the phone text-size finding in
  [figma-workflow.md](../ui/figma-workflow.md), so every word stays
  readable.

**Banner first (human, 2026-10-18).** When `RunState` becomes `Won` or
`Lost`, the dim fades in and a banner (`HUD.ResultBannerF`) shows for 2 s
(`HUDConfig.RESULTS.BANNER_SECONDS`):
- big white Inter Black text, "DAY 100 SURVIVED!" or "RUN LOST"
- between two of the artist's brush lines

Then the banner fades out and the panel pops in. If the recap snapshot
arrives before the 2 s are up, the panel waits for the banner. The world
stays visible behind the dim; the camera doesn't change.

The old `GameHUD.ResultOverlay` reveal and the React `RunRecap` are removed
once the new screen works.

## Server / client split

Client only. The server flow, `RunRecapSnapshot` and `RunRecapReady` stay
as they are. The client keeps validating snapshot revisions the way
`FoundationUIClient` does today. Pressing the button only sends
`RunRecapReady(true)`, which the server already checks per player.

## How it gets built (after approval)

1. **Studio:** build these hidden templates from the approved frames, using
   scale sizing and `UIAspectRatioConstraint` as in the artist's panels:
   - `HUD.ResultsDimF`
   - `HUD.ResultBannerF` (`T`, `LineTop`, `LineBottom`)
   - `HUD.ResultsF`, containing:
     - `Holder` with `Top` (`T`, `SubT`, `Arrows`)
     - `StatsH` with the row template `StatH` (`T`, `ValueT`, `MarkH`)
     - `CrewT`, and `StatusT` with its own `MarkH`
     - `BottomH.ReturnB` (`Arrow`, `T`)
2. **View:** add `src/client/UI/HUD/HUDResults.luau`, following the other
   views:
   - it binds to `ResultsF` and listens to the recap snapshot. Expose it
     from `FoundationUIClient` as a small store or signal, so there's still
     one owner of the packet.
   - it drives the four states, the countdown and the ready press
   - it hides `HUD.Main` while visible
3. **Remove:** the React `RunRecap` / `Views.Recap` and the
   `GameHUD.ResultOverlay` reveal, along with their config and tests.
4. **Tests:** a `tools/hud` harness covering:
   - state to look and labels
   - countdown formatting
   - pressing ready only once
   - Crew Ready only in parties
   - number formatting (`2,310`, `42:18`)
   - reduced motion

## Acceptance checks

- **Desktop, tablet and phone:** each state looks like the Figma frames in
  Studio Play, using the Device Simulator for phone and tablet. No text
  under 11 px on phone.
- **Behavior:**
  - Return to Lobby sends one `RunRecapReady`, then shows "Waiting for
    Crew".
  - The teleport still happens when everyone is ready or after 12 s.
- **Solo:** no Crew Ready line.
- **Lost run:** the title is "RUN LOST" and the stats still show.
- **Console:** no new warnings or errors.

## Decisions (human, 2026-10-18)

- Approved as drafted.
- Show a short 2 s "DAY 100 SURVIVED!" / "RUN LOST" banner before the
  panel.
- Keep the world visible behind the dim (no camera move).

## Lobby copy (2026-11-14)

The human asked for the lobby to use this card too: "wire the run ending UI to the
lobby as well since the lobby still uses the old one" (chat, relayed by the main
session). The lobby now shows a copy of `ResultsDimF` and `ResultsF` with the saved
recap and a Continue button, and the old React recap is gone. It shows no banner, no
countdown and no Mission Time, because the saved recap has no elapsed time. See
[LobbyResults](../systems/LobbyResults.md).
