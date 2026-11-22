# Playtest feedback, 2026-11-21: plan for the design items

Status: **proposal, waiting for the human's approval.** The bug fixes from the same playtest are in
the session log entry of 2026-11-21 ("Playtest batch"). These items change game rules, saved data,
art or the run's pacing, so AGENTS.md's spec-first rule applies.

Source for every request: the human's chat message of 2026-11-21 ("all of this stuff was for
mobile"). Facts below were read from code; file paths are given.

## 1. Raids on fixed days

**Now.** A raid every 3rd day change after the opening (`GameConfig.RAIDS.RECURRING_CADENCE.CYCLES_PER_RAID`,
[RaidCadenceRules](../../src/server/Modules/RaidCadenceRules.luau)), first on day 4: about 33 raids a
run ([RaidDirector](../systems/RaidDirector.md)). A day is 120 s (`GameConfig.RUN.DAY_LENGTH_SECONDS`)
and the clock stops during raids (`RUN.DAY_PAUSE_RAID_STATES`), so day 100 is about 3 h 18 min of clock. Strength already comes from fixed
day tiers (`GameConfig.RAIDS.SCHEDULE`): Scouts d3, Probes d7, Second Contact d10, Outer Pressure d20
(first Rifle Alien), Sappers d25, Escalation d35 (first Brute, 3 waves), Midpoint Siege d50, Red
Alert d70, Final Approach d85, Last Stand d95.

**Progression to plan around** (estimates from `docs/direction/research-notes/audit-core-loop.md`,
no stopwatch playtest): all five generator levels can fall within 10–25 minutes, the direction report
targets level 5 at 30–45 minutes, and fuel is heavily oversupplied.

**Proposed schedule: 14 raids instead of about 33.**

| Raid | Day | Clock time (about) | Tier | Why there |
| --- | --- | --- | --- | --- |
| 1 | 4 | 8 min | Scouts | Keeps the Day 1 lesson's raid warning honest; player has the bracelet and a first upgrade |
| 2 | 9 | 18 min | Probes | Generator level 2–3, Rifle craftable |
| 3 | 15 | 30 min | Second Contact | |
| 4 | 20 | 40 min | Outer Pressure | First Rifle Alien |
| 5 | 27 | 54 min | Sappers | First Sappers |
| 6 | 35 | 70 min | Escalation | First Brute |
| 7 | 43 | 86 min | Escalation | |
| 8 | 50 | 100 min | Midpoint Siege | Halfway milestone |
| 9 | 60 | 2 h | Midpoint Siege | |
| 10 | 70 | 2 h 20 | Red Alert | |
| 11 | 78 | 2 h 36 | Red Alert | |
| 12 | 85 | 2 h 50 | Final Approach | |
| 13 | 92 | 3 h 04 | Final Approach | |
| 14 | 98 | 3 h 16 | Last Stand | The finale before day 100 |

Gaps run 5–10 days (10–20 minutes of play) and tighten toward the end. Each raid uses the tier its
day already maps to, so `RAIDS.SCHEDULE` stays as it is.

**Rules that come with it**
- Rescued astronauts can move the day forward more than one at a time. A raid fires on the first day
  change that reaches or passes a scheduled day not yet raided, so a rescue never skips a raid.
- Infinite mode past day 100: a raid every 5 days at the Last Stand tier, with the existing +10% per
  10 days scaling (`RunModeRules.GetRaidStatMultiplier`).
- What reads the cadence today and would read the next scheduled day instead: the raid warning, HUD
  clock and banner (`RaidCyclesUntilNext`, `RaidStartDay`), the day/night tint, the Day 1 lesson
  payoff "Aliens Attack Every 3 Days" (becomes "Next Raid: Day 4"), and meteor showers (never on a raid
  day). Corpse fuel (1.5x, raised for the 3-day cadence) stays for now; fuel is oversupplied anyway.
- Config: `RAIDS.FIXED_DAYS = { 4, 9, 15, ... 98 }`, `RAIDS.INFINITE_EVERY_DAYS = 5`. Tests:
  RaidCadenceRulesTests, MeteorShowerRulesTests, the HUD banner/clock tests and the notification copy.
- With 14 raids and alien damage cut about 40% today, raids may now feel easy. Retune tier sizes
  after a playtest, not before.

**Approved and built** (human, chat, 2026-11-21: "Yes"). See
[RaidDirector](../systems/RaidDirector.md#raids-on-fixed-days-2026-11-21).

## 2. Less text in the first five minutes

About 30 different strings reach the screen in the first five minutes: intro captions (8 lines over
62 s), the First Contact pills and banner, six bracelet steps, nine Day 1 lessons each with a
4-second payoff line, the day banner, and reactive pills (oxygen, discoveries, Index finds, refined
ore). Up to three pills show at once (`HUDConfig.NOTIFICATIONS.MAX_VISIBLE`).

**Proposed**
- **One message at a time in a first run.** Problems (raid, oxygen, fuel) first, then the current
  objective; everything else waits or is dropped. `MAX_VISIBLE` 3 → 1 while the Day 1 lessons run,
  2 after.
- **Drop the payoff lines.** Keep the green done tick; cut the eight second lines ("Carry More per
  Trip", "Fuel Keeps the Air On", ...) except "Air Drains Outside" and the raid warning.
- **Good news goes quiet.** "X Discovered!", Index finds and "Refined +N" become the Index button's
  NEW badge and a sound, not pills, until Day 1's lessons are done.
- **Day banner** says just "Day N" unless something happens that day (raid, meteor shower).
- **Intro captions** 8 → 5 lines (the skip button stays).
- Remove the unused `EMERGENCY_TRANSMISSION` lines in FoundationConfig (no code reads them; verify).

**Approved and built** (human, chat, 2026-11-21: "Less early text"). See
[HUDController](../systems/HUDController.md#less-text-in-the-first-five-minutes-2026-11-21) and
[RunIntro](../systems/RunIntro.md#five-captions-2026-11-21).

**Built differently:** two pills throughout, not one: in review, one at a time pushed the lesson
card itself off screen. Quiet mode only hides finds, needs Guide Me on, and ends after day 3 even
with a lesson open. Finds are simply not shown during it (no sound added); they still save and show
NEW in the lobby Index. Raid days keep their banner subtitle; meteor-shower days use the plain
banner (verify whether they should get one).

## 3. A "skip tutorial" button

**What exists.** Saved data already supports `Tutorial.Status = "Skipped"`, which forfeits the
50 StarDust completion reward unless it was granted (`TutorialRules.ResolveSkippedRewardState`). The
old skip action is retired and its number reserved (`FoundationNetwork`). The client-only
`GuidanceEnabled` attribute already hides adaptive cues, lesson cards and the goal line, but nothing
sets it any more. The opening mechanics (First Contact, the pickaxe, the bracelet) are run phases for
everyone and would still happen; only the guidance text goes.

**Proposed**
- A **"Skip Tutorial"** button on the in-run Settings panel and the lobby Settings panel, with a
  confirm ("You'll lose the 50 StarDust tutorial reward").
- It sends a new `TutorialCommandAction` (8, `SkipGuidance`). The server sets `Status = "Skipped"`
  and the forfeited reward state with a critical save, and the client sets `GuidanceEnabled = false`
  for this and later runs.
- A **"Guide Me"** toggle replaces the button once skipped, so a player can turn hints back on
  (client-side, not saved).

This writes saved data (an existing field and value, no schema change). **Decision needed:** approve,
and confirm losing the 50 StarDust reward on skip is right.

**Approved and built** (human, chat, 2026-11-21: "Skip tutorial button", then "Skipped status, as
planned" over a reversible saved setting, label "Tutorial"). See
[skip-tutorial](skip-tutorial.md). Built differently: the confirm is in the row itself (the title
warns, Off reads YES), not a dialog; one Tutorial row serves as the skip and, afterwards, the
per-server hints toggle; in the lobby it reads "Tutorial Skipped" once skipped.

## 4. Mobile action buttons

**Found and fixed first:** the "just white text" was mostly a load-order bug. Buttons styled before
the HUD reached PlayerGui fell back to a plain text label and kept it; they now pick up the artist's
template when it arrives ([HUDController](../systems/HUDController.md#touch-buttons-that-stayed-white-text-2026-11-21)).
Play again on the phone before deciding on the rest.

**Now (with the template).** Sprint, Equip, Pick Up, Store, Eat and the rest are a white silhouette
icon and white label on a dark plate, as `docs/specs/touch-action-buttons.md` asked; Repair and Grab
have no icon, only text. The jump button has its own ring art.

**Proposed:** colour icons per action (the pipeline in `tools/ui/color_icons.mjs`, which the
human preferred for the fabricator icons), a coloured ring per action group like the jump button
(green for interact, blue for sprint, yellow for pick-up), and the label as a small caption. New icons
need image uploads.

The AGENTS.md UI rule leaves button art to the UI artist. **Decision needed:** restyle in code now,
or send it to the artist.

## 5. Lobby "Expedition Ended" screen

**Now.** It's code-built (`MoonViews.PendingRecap` in `src/shared/UI/Foundation/MoonViews.luau`)
in the old navy and cyan (`MoonUIConfig`). Only the in-game results screen got the artist's new style
(`docs/specs/end-of-run-results.md`); there is no artist frame for the lobby one.

**Proposed:** rebuild the lobby recap in the in-game results style (paper panel, stats on the
settings-row backing, "< Close" bar), using the same assets and colours, so the two screens match.
**Decision needed:** approve that, or wait for an artist frame.

## 6. Background music for the cutscene

The intro already ends on a 12-second sting (`intro_ending_music`, take 2, from 23.8 s;
[sound effects brief](../assets/sound-effects.md#music)). **Which cutscene?**
- **A (recommended):** a quiet ~25-second ambient bed under the intro's radio chatter, leading into
  the existing sting.
- **B:** a short tense cue for the raid cutscene (now about 4.5 s of warning plus the landing).

Either is one manifest entry, three takes (three music requests from the Starter plan's monthly
minutes), auditioned by ear before upload. The music licence note in the brief applies (indie-game
revenue caps; verify before launch).

## 7. Questions

- **Repair without the hammer.** By design anyone can repair the generator by hand at 1.5% a second,
  and the Repair Hammer makes it 4.5% ([spec](repair-hammer.md)). Options: require the hammer
  (then the generator can't be repaired until it's crafted), or keep hand repair but slower.
- **Bismuth and the other ores in the Index.** All nine ores still spawn: Coal and Iron at shield
  level 1, Silver and Rosalite at 2, Bismuth and Veridite at 3 (and in the Lava Tube), Gold and
  Lunacite at 4, Crimsonite at 5 (RegionCatalog, ResourceCatalog). What looked missing is probably
  that no recipe uses Bismuth or Gold yet. Keep them, or remove them from the world too?
