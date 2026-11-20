# Day and night, step 1: a moving sun and raid nights

Status: **approved** by the human in chat on 2026-11-19 ("Approve, your picks"), with the
recommended answer to each open question: sun from 9:00 to 17:00, a moonlit-blue raid night,
and a quick time-lapse night at a day change with no raid. The design was agreed
in chat on 2026-11-19 (decisions 10, 11 and 13 in
[exploration-content](exploration-content.md#design-decisions-for-phases-2-and-3)): the
moving sun and raid nights ship first, ahead of phase 2, once the human approves the look.
Written 2026-11-19 by Claude.

Step 2, Lunar Nights, and the Stalker are phase 3 of
[exploration-content](exploration-content.md#phase-3-the-night-and-the-stalker). This step
builds the machinery they will reuse.

## Goal

- The world shows the time of day: the sun crosses the sky during each day and sets at its
  end.
- Raids are fought at night. The sun sets during the raid callout, the raid happens in the
  dark with the dome and the generator as the light, and the sun rises when the raid is
  cleared.
- No rule changes. Day length, raid timing, oxygen, damage and vision ranges stay as they
  are. This is lighting and mood-grade work only.

## What exists today

- **The sun never moves.** `WorldLightingSystem` (server) applies the `NORMAL` profile once
  at Init: clock time 15.25, brightness 1.2, ambient (70, 72, 96), outdoor ambient
  (96, 100, 128), global shadows on, Atmosphere density 0.5 and haze 2
  (`WorldLightingConfig.luau:103-160`, `WorldLightingSystem.luau:401-416`, :762-785). It
  writes again only when the Studio diagnostic mode changes (:687-736). The Sky, its 3,000
  stars, `GeographicLatitude` and `Technology` are authored in the place file.
- **Other Lighting writes** are client effects layered on top:
  - `MoodLightingController` (MoodGrade, MoodGradePulse, MoodBlur).
  - `RaidPresentationController` (a 1.25 s RaidGrade and bloom sweep when aliens drop).
  - `GraphicsQuality`: Performance Mode turns global shadows and bloom off
    (`GraphicsQuality.luau:172-181`).
  - The run intro's blur, and the night sky's shooting stars.
- **Day timing.** A day is 120 s, or 30 s in Studio fast mode (`GameConfig.luau:267`,
  :482-485). `DayCycle` publishes `DayEndsAt`, `DayLengthSeconds`, `DayTimeRemaining`,
  `DayPaused`, `CurrentDay` and `DayTransitionEndsAt` (`DayCycle.luau:47-59`, :79, :91-95,
  :123, :239). A rescue makes one day change skip several days, but the real cycle is still
  120 s (`DayCycle.luau:89`), so the sun follows the real cycle, not the day number.
- **Dusk.** The client darkens the last min(15 s, 20% of the day) toward a blue `DUSK`
  grade. This runs only in an active run after the opening (`MoodLightingController.luau:204-221`,
  `AmbienceConfig.luau:220-227`). A `DAY_START` pulse lifts the light at each day change.
- **Raid timing.**
  - When the next day change brings a raid, `RaidCyclesUntilNext` is 0. The callout plays
    30 s before that change (`GameConfig.luau:1689-1698`, `RaidWarningController.luau:41-63`).
  - The raid is queued at the day change. It starts only after the day banner plus 0.35 s
    (`RaidDirector.luau:810-822`, :840).
  - The day timer pauses from `Cinematic` through `Intermission`, and resumes at `Cleared`
    or `Aborted` (`DayCycle.luau:234-251`).
  - The opening's First Contact raid has no day change.
- **Lights that matter in the dark:**
  - A camera flashlight is always on, except in the run intro: brightness 8, range 28
    (`CameraFlashlightController.luau`, `WorldLightingConfig.luau:82-97`).
  - Dome and generator lights are authored in the models and switched with power
    (`ShieldGenerator.luau:366`, :410).
  - Flares: range 40.
  - Crimson veins and meteor nodes have lights, which Performance Mode turns off.
  - Ordinary ores have no lights.
- **The HUD already shows the time left in the day** ([day-clock](day-clock.md)), so the
  sun adds atmosphere and a hint in the world. It is not the only clock.

## The day, phase by phase

Clock times and darkness levels are first guesses for config, settled in the look review.
"Darkness" is a 0–1 weight. It moves Lighting's ambient, outdoor ambient and brightness from
the `NORMAL` profile toward a `NIGHT` set, and weights a new `NIGHT` mood grade.

| Phase | When | Sun (clock time) | Darkness |
|---|---|---|---|
| **Day** | Counting, before the dusk window | Moves from 9:00 to 17:00 with the day's progress | 0 |
| **Dusk** | The existing dusk window, when the next change brings no raid | 17:00 to 18:30 | 0 to 0.3 |
| **Short night** | From a no-raid day change to the end of its banner | Fast time-lapse through the night to the new day's own sun position | Peaks at 0.6 mid-banner, back to 0 |
| **Raid dusk** | From the raid callout (30 s, at most 25% of the day) to the raid day change | Down to 18:30, then below the horizon | 0 to 1 |
| **Raid night** | From the raid day change until the raid is `Cleared` or `Aborted` | Held at night (moonlight) | 1 |
| **Dawn** | 8 s after the raid ends | Rises to the day's own sun position | 1 to 0 |

- **No jumps.** Every phase starts from where the last one ended. The time-lapse and the
  dawn both end on the sun position the day's progress gives at that moment.
- **The sun rises in the morning after a raid.** The day timer was paused, so the remaining
  day starts almost full.
- **Daylight in the opening.** The run intro, the opening days and First Contact keep
  today's fixed light. A new player's first raid stays easy to read.
- **Life Support Critical at night** gets no special handling. The dome lights go out with
  the power, and the flashlight remains. The look review checks that it is still readable.
- **Run end** keeps whatever light it ends in; the result grades sit on top.

## Server / client split

### Server

- **`RaidDirector` publishes one more pair of attributes.** `RaidNightActive` is set true
  in `recordDayAdvance` when a raid is queued, beside `RaidStartDay`. It goes false when the
  raid publishes `Cleared` or `Aborted`, is cancelled, or the run resets. `RaidNightChangedAt`
  holds the server time of each change. The server is the only side that knows a queued raid
  exists before `Cinematic`, and a late joiner can read the pair. No rule depends on it.
- **`WorldLightingSystem` is unchanged.** It still applies the base profile and the Studio
  diagnostics.

### Client

- **`DayNightRules`** (shared, pure). Given the server time, the day attributes,
  `RaidCyclesUntilNext` and the raid-night pair, it returns the phase, the clock time and the
  darkness. Offline rules tests cover it.
- **`DayNightController`** (new):
  - Every 0.25 s (0.1 s during a time-lapse or dawn, 1 s in Performance Mode), it evaluates
    the rules and writes `Lighting.ClockTime`, `Ambient`, `OutdoorAmbient` and `Brightness`,
    only when a value has changed.
  - It works from a stepped `task` loop, not a RunService callback (hard rule 7).
  - It runs only in an active run after the opening, like dusk.
  - It stands down while a Studio diagnostic mode is on, or outside a run, and puts the
    `NORMAL` profile values back.
  - It reads the base values from `WorldLightingConfig`, so the server's single write at
    Init doesn't fight it.
- **`MoodLightingController`** gains a `NIGHT` grade, weighted by the same darkness from
  `DayNightRules`. Dusk and night don't stack: the dusk grade fades out as the night grade
  fades in. Performance Mode's half-strength grades apply as they do today.
- **Why the client draws it:** the motion stays smooth, Performance Mode can step it more
  coarsely, and nothing replicates every second. The server decides only what the client
  can't know: that a raid is queued.

## Remotes and data

- No remotes.
- Nothing saved.

## Config keys (new)

- **`WorldLightingConfig.DAY_NIGHT`:**
  - `ENABLED`
  - `DAY_START_CLOCK` 9.0, `DUSK_START_CLOCK` 17.0, `SUNSET_CLOCK` 18.5, `NIGHT_CLOCK`
  - `SHORT_NIGHT_DARKNESS` 0.6, `DUSK_DARKNESS` 0.3
  - `DAWN_SECONDS` 8, `RAID_DUSK_MAX_DAY_FRACTION` 0.25 (the raid dusk itself uses the
    existing `RAIDS.WARNING.CALLOUT_SECONDS`)
  - `NIGHT = { ambient, outdoorAmbient, brightness }`
  - `STEP_SECONDS` 0.25, `LAPSE_STEP_SECONDS` 0.1, `PERFORMANCE_STEP_SECONDS` 1
- **`AmbienceConfig.MOOD.NIGHT`:** a blue-dark grade.
- **`GameConfig.RAIDS.ATTRIBUTES`:** `NIGHT_ACTIVE` and `NIGHT_CHANGED_AT` names.

## Tests

- **Offline `DayNightRules` tests:**
  - The phase, clock and darkness at each point of a no-raid day and a raid day.
  - Continuity at every phase boundary.
  - The raid dusk starts with the callout.
  - Fast mode (30 s days).
  - No darkness in the opening.
  - Dawn after `Aborted` as well as `Cleared`.
  - A late joiner mid-raid evaluates straight to night.
- **The existing runners and the strict type check.**
- **A Studio check driven from the server:** `EndDay` and `JumpToDay` to the day before a
  raid, then `EndDay` into it, reading `Lighting` from a client. `StartRaid` has no day change,
  so it never makes a raid night. The locked screen blocks screenshots, so **the look review
  needs the human at the screen**.

## Acceptance checks (playtest, including touch)

1. On a day with no raid, the sun moves from morning to evening and the shadows move with it,
   with no visible jumps. Dusk, a short night through the day banner, then morning. The HUD
   day clock is unaffected.
2. On a raid day, the sun goes down during the 30 s callout, and it is fully dark at the day
   change. The banner, the raid cinematic and the waves happen in the dark.
3. **Readable on a phone at mid brightness during a raid night:** aliens, ore, pickups and
   prompts can be seen at 30 studs. The dome lights and the flashlight light the camp. If
   aliens can't be read, stop and ask the human before adding anything to them.
4. `Cleared` or `Aborted` brings an 8 s dawn, and the day resumes in morning light.
5. The run intro, the opening and First Contact stay in today's daylight.
6. A player who joins during a raid night sees night; one who joins during the day sees the
   right sun. Two clients see the same phase.
7. In Performance Mode the night is still readable. The test phone's frame rate doesn't drop
   compared with today (number recorded).
8. Life Support Critical at night is readable with the flashlight.
9. The Studio diagnostic modes still work and restore the light.
10. No new console errors or warnings.

## Build order

1. `DayNightRules` and its tests.
2. The `RaidDirector` attribute pair.
3. `DayNightController` and the `NIGHT` mood grade.
4. The Studio check, then the look review with the human: clock range, night darkness and
   the grade.
5. Close out: system notes for WorldLightingSystem, MoodLightingController and
   RaidDirector, plus the session log.

## Risks

- **The look changes all day.** Today's light was tuned at a fixed 15:25 afternoon. A high
  midday sun may flatten the terrain, which is why the range starts at 9:00, not at dawn.
- **Shadow cost on phones.** A moving sun redraws shadows. The client steps it rather than
  moving it every frame, and Performance Mode already turns shadows off. Measure on the test
  phone.
- **Raid readability.** The raid is the hardest moment to read, and the night makes it
  harder. The night is moonlit blue, never black. Check 3 is the gate.
- **The raid cinematic in the dark.** Its camera shots were framed in daylight. The look
  review checks them.
- **The Atmosphere needs sunlight to glow**, so the horizon haze goes dark at night. That may
  look good or flat **(verify)**.
- **Roblox switches the light from the sun to the moon** around 18:00 and 6:00. The
  time-lapse passes through both; check that it doesn't flicker **(verify)**.

## Open questions

1. **Sun range.** From 9:00 to 17:00, which keeps most of the day near today's approved
   afternoon look (recommended), or from 6:30 to 17:00 for longer, more dramatic morning
   shadows?
2. **How dark a raid night is.** Moonlit blue, readable without the flashlight
   (recommended), or near-black with flashlights and the dome as the only real light?
3. **The day change with no raid.** A quick time-lapse night through the day banner
   (recommended), or only today's dusk grade with no night at all?

## As built (2026-11-19)

The full record is in [DayNight](../systems/DayNight.md). Differences from the text above:

- **Day 1 has no banner** (`DayTransitionEndsAt` is 0), so the short night runs only when the
  banner belongs to the current day. Found in review.
- **The sun only moves forward**, at most 6 h/s. A target up to 3 h behind is waited for: this
  covers a rescue that cancels a raid dusk, or an attribute that arrives late. A target further
  behind is chased forward, so a long hitch can't freeze the sun. Found in review.
- **When the run's light starts, the sun blends in over 3 s** in a fixed direction. After the
  opening, that runs the sun back from 15.25 to about 9:00. The look review decides whether
  that stays.
- **Diagnostics:** under `NeutralTerrain` the controller stands down, and the server's profile
  replicates over the client's values. Under `NoAtmosphere` and `NoPostProcessing` it puts the
  fixed profile back, because those modes don't touch these properties.
- **The look review with the human hasn't happened yet.** Every look value is still a first
  guess.
