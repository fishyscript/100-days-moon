# Tutorial overhaul

Status: **approved** by the human in chat on 2026-11-08: "I approve the fabricator
menu v3 and the tutorial overhaul." Every decision below takes its recommendation:
yellow `#FFD43B`, lessons once per player, nothing gated, a ground trail, and Part 1
built first. Part 1 was built and merged on 2026-11-08. Part 2 was built on 2026-11-08
(see [FoundationUIController](../systems/FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08)),
with the changes noted under "Data saved" and in "Part 2 as built" below. Part 3 was
built on 2026-11-14 (chat: "Build Part 3"); see "Part 3 as built" below and
[FoundationUIController](../systems/FoundationUIController.md#tutorial-overhaul-part-3-2026-11-14).

Requested in chat on 2026-11-08 after a
playtest with a new player: during the tutorial "the arrows and stuff blended into the
other UI and environment so she didn't know what to do… she wasn't reading any of it",
and after the bracelet "she didn't understand why we were fueling the generator, what
leveling up the generator did and just didn't really know what to do at all. The
tutorial needs to be way longer but at the same time not be too annoying."

## Goal

A first-time player always knows the next thing to do without reading, and learns why
the generator matters by seeing it, not by being told. The game should still feel
quiet to a returning player.

## What exists today (and why it failed)

- **The guided steps** are in [OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau),
  [OpeningLessonRules](../../src/shared/Modules/OpeningLessonRules.luau) and
  [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau):
  - the opening runs Pickaxe → First Contact → Carry the alien body → Insert fuel;
  - then Mine Coal → Pick up pieces → Grinder → Craft T1 Bracelet → Equip it.
- **The highlight is invisible on the Moon.** Targets use
  `GameConfig.INTERACTION_HIGHLIGHT.COLOR`, white at 0.82 fill transparency
  ([AdaptiveGuidance.luau:1217](../../src/shared/UI/Foundation/AdaptiveGuidance.luau)).
  That's the same look as the normal hover highlight, and white on grey rock. Only the
  alien body gets its own orange.
- **The off-screen chevron is also white** (`HINTS.EDGE_CHEVRON_STYLE.COLOR`,
  [FoundationConfig](../../src/shared/Config/FoundationConfig.luau)).
- **The bouncing world arrows only appear in one step**, picking up loose coal
  (`HINTS.TARGET_ARROWS.CUE_IDS = { BraceletCollectCoal = true }`).
- **Instructions are all-caps text strips**, plus an objective row that types out in the
  shared notification stack (3 rows max).
- **Guidance stops at the bracelet.** `OpeningLessonRules.ResolveStep` returns nil once
  the bracelet is acquired. After that there are only stall hints near the ore, grinder
  or fabricator, and a one-time low-oxygen tip
  ([materials-and-oxygen-discovery](materials-and-oxygen-discovery.md)). Nothing explains
  what the bracelet does, the dome, fuel drain, generator levels, raids, or the day-100
  goal.

## Design

### Part 1: show, don't tell (the current steps, visuals only)

1. **A tutorial colour.** All guidance (highlight outline and fill, world arrows, ground
   trail, edge chevron) uses one saturated colour that nothing else in the game uses.
   The outline pulses slowly. Proposed: **bright yellow `#FFD43B`**, but see decision 1.
2. **A world arrow on every step.** A bouncing arrow over the target, in the tutorial
   colour, for every step: pickaxe, alien body, generator intake, coal vein, loose
   pieces, grinder, fabricator, bracelet. It uses the existing `TargetArrows` path,
   with its cue list widened to every guided cue.
3. **A ground trail.** A glowing dashed line on the ground from the player to the
   current target, through Roblox `Beam`s between attachments sampled along the ground.
   It shows only while the target is more than `TRAIL_MIN_DISTANCE_STUDS` (12) away, and
   fades out within that distance so it never covers the target itself.
4. **The edge chevron shows straight away** in the tutorial colour whenever the target
   is off screen, rather than after `OFFSCREEN_CHEVRON_SECONDS` (8).
5. **Icon first, three words at most.** Each step shows one icon plus a verb and count,
   e.g. ⛏ **MINE COAL 1/3**. When the step changes, the card pops in at the centre for
   `STEP_CARD_CENTER_SECONDS` (1.2), then shrinks to its slot at the top. Other
   notifications wait while the card is centred.
6. **A done cue on each step:** the existing `ui_confirm` sound plus a short check-mark
   pop on the card. Players know they did it right.
7. **Text is optional.** The full sentence lives under the card in small type for
   readers. Nothing depends on reading it.

### Part 2: Day 1 lessons (after the bracelet)

Each lesson is one action the player would do anyway. The "why" shows as the payoff,
after the action, with an icon and at most five words:

| # | Do this | Payoff shown | How "done" is detected (client, from replicated state) |
|---|---|---|---|
| 1 | Store 2 ore pieces in the bracelet | "Carry more per trip" + bracelet slot glow | Bracelet contents count reaches 2 |
| 2 | Put ore in the generator | Fuel bar flash + dome pulse: "Fuel keeps the dome up" | Generator fuel rises after this player's delivery |
| 3 | Walk out of the dome, then back in | Oxygen bar highlight: outside "Air drains outside", inside "The dome is your air" | `IsInsideShield` goes false, then true |
| 4 | Fill the generator to level 2 (shared) | Short camera sweep over the fog pulling back, then new material icons: "New area unlocked" | Generator level reaches 2 |
| 5 | Craft Oxygen Capacity | "Explore farther" | Oxygen capacity tier above 0 |
| 6 | First recurring raid warning | "Aliens attack every 2 days. Defend the dome" | Raid warning starts |

- Steps 2, 4 and 6 are crew-wide: if a teammate does it, the player still gets the payoff.
- If a lesson's action already happened, it's skipped silently.
- If a raid or survival warning is active, the lesson waits.
- A player who ignores a lesson isn't nagged. The trail and arrow show only after
  `NO_PROGRESS_SECONDS` without progress, which already exists.

### Part 3: always a next goal

After the lessons, one quiet goal line stays at the top: "Reach Generator Lv 3", then
"Survive to Day 10", then "Rescue an astronaut", and so on. The list comes from config.
The arrow and trail come back only when the player has made no progress for
`GOAL_IDLE_SECONDS` (60). Tapping the line shows the arrow at once.

### Returning players

- **Part 1** stays for everyone, because the opening is shared gameplay. Its colour,
  arrows and trail show at full strength only for a player's first
  `FULL_GUIDANCE_RUNS` (2) runs. After that they appear only on a stall, as today.
- **Part 2** runs until a player completes it once (saved), then never again.
- **Part 3** is always on but quiet. The existing Guide Me toggle hides all of it.

### Part 2 as built (2026-11-08)

- The copy says "Shield" rather than "dome", to match the rest of the HUD. Cards are three
  words at most ("Return to Shield", not "Back to the Shield").
- Lesson 6's payoff shows after the raid ends, because guidance is blocked from the raid
  warning on and the payoff would cover the raid banner.
- Lesson 4's "camera sweep" is a 2.5 s camera turn toward the new area's edge, using the
  existing focus moment (any input ends it). There are no material icons yet: no ore
  icons exist.
- The "bracelet slot glow" and "oxygen bar highlight" are a scale bump and a tutorial-colour
  flash on the artist's pieces. The fuel bar flash is on the generator's world panel,
  since the HUD has no fuel bar.

### Part 3 as built (2026-11-14)

- **The ladder.** It lives in `FOUNDATION.TUTORIAL.GOAL_LADDER.GOALS`: Generator Lv 3, Day 10,
  1 rescue, Lv 4, Day 25, Lv 5, Day 50, Day 75, Day 100. The first goal not met is shown,
  and the line hides once every goal is met. The copy ("Reach Generator Lv 3", "Survive to
  Day 10", "Rescue an Astronaut") is in `HUDConfig.NOTIFICATIONS.COPY.GOAL_*`.
- **When it shows.** It starts once the bracelet is on and the lessons are done (saved
  earlier, or finished this run), and Guide Me hides it. It never pops at the centre. A
  reached goal shows its ✅ with the confirm sound, then the next goal takes the slot.
- **Marks and "progress".** The goal's highlight, arrow and trail show after `IDLE_SECONDS`
  (60) without progress. Progress is:
  - the goal moving on;
  - an item stored in the bracelet;
  - picking an item up;
  - a fuel delivery within `NEAR_FUEL_STUDS` (30) of the player.

  The fuel delivery packet doesn't say who delivered, so being near it is the closest test
  for "the player helped". The idle clock holds while the line is paused: a raid, low
  oxygen, a menu, or the HUD hidden.
- **What the marks point at.** Fuel in hand or in the bracelet leads to the generator;
  otherwise the nearest loose ore piece, or an ore node. A rescue goal has no mark, because
  astronaut locations are never revealed (DESIGN, Astronaut rescues). So does any goal
  once the generator stops taking fuel (its top level; `ShieldFuelRules.CanAcceptFuel`).
- **Tap.** The goal pill gets an invisible button (`NOTIFICATIONS.TAP`, 10 px larger on
  every side). A tap shows the marks at once for `REVEAL_SECONDS` (20), or until progress.
  The pill is tappable only when its marks would point somewhere. Gamepad can't select
  it (`Selectable = false`) **(verify)**: a key or button binding may be wanted.
- **Low oxygen keeps the line up**, without marks, so it doesn't drop and chime again on
  every trip outside the shield. A raid hides its marks but leaves the pill, as with the
  other steps.
- **No saved data and no remotes.** Part 3 is client presentation only.

## Server and client split

- **Client:** all presentation (colour, arrows, trail, cards, payoffs, goal line). Lesson
  progress is worked out from replicated attributes the server already sets: bracelet
  contents, generator level and fuel, `IsInsideShield`, oxygen tier, raid state.
- **Server:** saves "Part 2 done" and "runs started" so returning players get the quiet
  mode.

## Remotes and validation

- **Reuse `TutorialCommand {action, revision}`** with a new action `CompleteDayOneLessons`.
- The server does not trust the client's word. It accepts the action only when its own
  state shows the payoffs could have happened: the bracelet was acquired this run,
  generator level ≥ 2, and an oxygen tier above 0. It still applies the existing sync
  and command cooldowns.

## Data saved (needs approval)

- Three new bits in the **existing** tutorial observation mask (`FOUNDATION.TUTORIAL`
  observations): one for `DayOneLessonsDone`, and two for a `RunsStarted` counter capped
  at `FULL_GUIDANCE_RUNS` (0–2). The draft said two bits; the counter needs two on its
  own (review, 2026-11-08). The mask's free bits are **(verify)** when building.
- No new DataStore or profile key. The mask is already saved and migrated by
  [TutorialRules](../../src/shared/Modules/TutorialRules.luau).
- **As built (2026-11-08).** The mask's observation bits are 1 to 1024
  (`OBSERVED_ALL_MASK` 2047). Bit 2048 holds `DayOneLessonsDone`, bits 4096 and 8192 hold
  `RunsStarted` (0 to 2), and `SAVED_OBSERVED_MASK` is 16383. A run is counted once per
  player per server when the player is a participant of the active run. Profiles from
  before the counter take their saved `Stats.RunsPlayed` (settled runs) as the floor.
  Settled runs alone weren't enough: a player who leaves before a run ends is never
  settled, so they would get full guidance forever (review, 2026-11-08).

## Config keys (new, `FOUNDATION.TUTORIAL.GUIDANCE_STYLE` and `DAY_ONE_LESSONS`)

`COLOR`, `FILL_TRANSPARENCY`, `OUTLINE_PULSE_SECONDS`, `TRAIL_MIN_DISTANCE_STUDS`,
`TRAIL_SEGMENT_STUDS`, `TRAIL_REFRESH_SECONDS`, `STEP_CARD_CENTER_SECONDS`,
`FULL_GUIDANCE_RUNS`, `GOAL_IDLE_SECONDS`, the lesson list with its copy and icons, and
the goal ladder.

## Performance

- The trail refreshes at `TRAIL_REFRESH_SECONDS` (0.25), not every frame, with at most
  12 reused segments.
- Arrows use the existing `TargetArrows` pool.

## Acceptance (Studio playtest, phone, tablet and desktop)

1. A fresh profile sees a yellow arrow, highlight and ground trail on every opening step
   without reading anything. The off-screen chevron shows immediately.
2. On phone size, the step card fits and doesn't cover the action buttons.
3. Each lesson completes from the real action, and its payoff shows once:
   - step 2 credits a teammate's delivery;
   - step 4 plays the reveal sweep once per crew.
4. A profile with the lessons done sees no lesson cards on its next run, and quiet
   guidance from its third run.
5. A raid or low oxygen pauses lessons, and they resume afterwards.
6. Guide Me off hides everything.
7. No per-frame allocation, and no console errors or warnings.

## Decisions

| # | Question | Recommendation |
|---|---|---|
| 1 | Tutorial colour **(decide; the UI artist may want a say)** | Bright yellow `#FFD43B`. It's unused elsewhere and reads on grey rock and against the cyan dome. |
| 2 | Lessons for veterans | Run once per player, saved. |
| 3 | Gate anything behind lessons? | No. Guidance only, so a new player never blocks their crew. |
| 4 | Ground trail style | A dashed glowing line along the ground. A floating beam reads worse on phones. |
| 5 | Build order | Part 1 first (client only, fixes the during-tutorial problem), then Part 2, then Part 3. Each part ships separately. |
