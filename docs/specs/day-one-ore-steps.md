# Day 1 lessons: ore in smaller steps

Status: **built, option B** (human, chat, 2026-11-23: "change the store two ore to
more steps? have it say mine ore, then pick up ore, and then fuel generator").

## Goal

Replace the first Day 1 lesson, "Store Ore 0/2" (`DayOneLessonRules` `StoreOre`, commit `7709c71`),
with smaller steps a new player can't misread:

1. **Mine Ore**: break a stage of an open ore rock until it drops pieces.
2. **Pick Up Ore**: pick up one of those pieces (carry it).
3. **Fuel the Generator**: the existing `FuelGenerator` lesson; the carried ore goes into the intake.

The rest of the lessons (Step Outside, Return to Shield, Fill the Generator, Oxygen, Rescue, Raid
warning) are unchanged.

## Open question (decide before building)

Storing in the bracelet is the current first lesson. With the flow above it stops being a lesson.

- **A (as asked):** Mine Ore → Pick Up Ore → Fuel the Generator. The bracelet isn't taught as a step;
  the always-on "[F] Store" key hint stays on PC, and the touch Store button still appears when the
  bracelet is held.
- **B:** Mine Ore → Pick Up Ore → Store Ore → Fuel the Generator. Keeps the bracelet lesson as one
  store (not two), with the "Hold out your bracelet and press F" prompt.

## Client (no server or saved-data change)

- `DayOneLessonRules.ORDER`: `MineOre`, `PickUpOre`, (`StoreOre` for B), `FuelGenerator`, then as now.
  Each finishes on a rise from the moment it starts, like the store count does now, so something
  done before the step doesn't skip it silently. A step whose action already happened when the
  lessons begin (rejoin with ore in hand) is skipped, as today.
- Signals (replicated, client side): **Mine Ore** finishes when a loose ore piece appears that this
  player's swing dropped (the drop's `SpawnSourceUserId`, to verify), or when the player picks one
  up; **Pick Up Ore** finishes when the player is carrying an ore piece (`State = Dragged`,
  `DragOwnerUserId` = them); **Fuel the Generator** is unchanged (a `GeneratorFuelBurst` delivery).
- Arrows: Mine Ore → the nearest open ore rock (the `isMineableOre` filter from `7709c71`); Pick Up
  Ore → the nearest loose ore piece; Fuel the Generator → the intake. Marks keep the 12 s stall
  rule (`HINTS.NO_PROGRESS_SECONDS`), as every lesson but the rescue does.
- Copy (HUDConfig `NOTIFICATIONS.COPY`): "Mine Ore", "Pick Up Ore", "Fuel the Generator" (existing).
  Payoffs show no text, as now (2026-11-21 "less text" decision).
- `CompleteDayOneLessons` (server) checks only the bracelet, generator level 2, the oxygen tier and
  the rescue, so it doesn't change.

## Config

`FOUNDATION.TUTORIAL.DAY_ONE_LESSONS`: drop `STORE_ORE_COUNT` (or set it to 1 for B); no new tunables.

## Tests and playtest

- `DayOneLessonRulesTests`: the new order, each step finishing only on a new action, skips on
  rejoin, NaN-safe; `HUDNotificationSources` copy tests; guidance target tests (rock, then piece,
  then intake).
- Studio, PC and Galaxy A06 emulation: craft the bracelet, mine a rock, pick up a piece, put it in the
  generator; the card goes Mine Ore → Pick Up Ore → (Store Ore) → Fuel the Generator without skipping
  and the arrow points at the right thing at each step.
