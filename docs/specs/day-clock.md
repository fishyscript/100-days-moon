# Day clock

Status: asked for by the human on 2026-11-05 as item 1 of the
[release list](../qa/2026-11-05-release-list.md): "a countdown on the top
left (ensure it isn't covered by the core gui) and it should show how much
time is left before the next day" (chat). That request is the approval. The
smaller choices below (wording, size, the last-seconds pulse) are the agent's
and are open to change.

## Goal

Players can see how long the current day has left. Today the only hint is the
lighting: `MoodLightingController` reads `DayTimeRemaining`
([MoodLightingController:208](../../src/client/Controllers/MoodLightingController.luau)),
and the HUD shows only the day number
([HUDDay](../../src/client/UI/HUD/HUDDay.luau)). A day is 120 s, or 30 s in
Studio fast mode (`GameConfig.RUN.DAY_LENGTH_SECONDS`,
`STUDIO_TEST.DAY_LENGTH_SECONDS`).

## Look and place

- Two lines in the day counter's own style: a small `NEXT DAY` title over a
  large `m:ss` time, such as `1:47`. The fonts and colors are copied at
  runtime from the artist's `DaysHolder.T` and `DaysT` labels, so the clock
  matches the day counter.
- Top left of `Main`, just under the left top `Line` and in line with the
  vitals bar's left edge. The Roblox buttons sit above that line:
  [HUDResponsive](../../src/client/UI/HUD/HUDResponsive.luau) already moves
  `Main` down so the line clears `GuiService.TopbarInset` on every device. In a
  1365×768 Studio Play, the top bar's bottom was y = 58 and the line's top was
  y ≈ 59.
- On phones it gets the same 1.3× scale as the vitals and hotbar
  (`HUDConfig.RESPONSIVE.SCALED_PIECES`).
- It shows and hides with the day counter: the same reveal rule, stages,
  cinematics and day-one delay, and the same slide-in. As built, it registers its
  own `clock` group with the day group's rules, so that neither piece can reveal
  the other (review finding).
- In the last 10 s, the time gives a small scale bump each second (HUD motion
  rules: short, never blocking; off with reduced motion).
- It hides when there is no next day: before day 1 starts, after the run ends,
  or on the final day.
- If the artist later builds a `DayClockH` frame with `T` and `ClockT` labels in
  `Main`, the code uses it instead of building its own.

## Server and client

- **Server** ([DayCycle](../../src/server/Systems/DayCycle.luau)): publishes a
  `DayEndsAt` Workspace attribute, the server time the current day ends
  (`workspace:GetServerTimeNow()` based), or 0 when no day is counting down.
  It only republishes when the end time moves more than a small tolerance, so a
  normal day sets it once. Studio day skips move the end time and are picked up
  on the next tick.
- **Client** (new `HUDClock`, started by
  [HUDController](../../src/client/Controllers/HUDController.luau)): counts
  down from `DayEndsAt` against `GetServerTimeNow()`, waking once per displayed
  second, never per frame. It holds at `0:00` until the server starts the next
  day.
- **Pure rules** (new `DayClockRules` in `src/shared/Modules/`): the seconds
  shown, the text, the wait until the next change, and whether a pulse is due.
  These are covered by the shared rules tests.

## Remotes and saved data

None. It's one replicated server attribute, and nothing is saved.

## Config

- `GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE` and
  `DAY_ENDS_AT_TOLERANCE_SECONDS`.
- `HUDConfig.DAY_CLOCK`: names, title text, position, size, title share,
  fallback fonts, final-seconds window.
- `HUDConfig.MOTION.CLOCK_TICK`.

## Results (2026-11-05)

Built as described, with three review follow-ups:
- the separate `clock` group;
- the time is clamped to `DayLengthSeconds`, and absurd end times are ignored;
- DayCycle now wakes on the boundary itself, so `0:00` no longer hangs for up to a
  second.

Checks 1, 2 and 5 passed on desktop in Studio, and the human approved the look
("Looks good", chat). Check 3 passed for desktop only; phone and tablet are
(verify). Check 4 wasn't watched in Studio: the clock follows the HUD's group
visibility like the day counter, and the offline tests cover its unregistering
(verify in a raid cinematic and the results). Details are in the
[HUD note](../systems/HUDController.md#day-clock-2026-11-05).

## Acceptance checks

1. Play in Studio fast mode and skip the opening. The clock appears with the
   day counter and counts down `0:30` to `0:00`. The next day starts, and the
   clock resets to `0:30`.
2. `EndDay` from the debug hook resets the clock to a full day.
3. It never sits under the Roblox buttons: check desktop 1365×768, a phone
   device (iPhone landscape) and a tablet in Studio's device emulator.
4. It hides in cinematics and the run results, like the day counter.
5. There are no console errors or warnings from `HUDClock` or `DayCycle`.
