# Generator health, a fixed oxygen bubble, repair, and raid-paused days

Status: **approved** by the human in chat on 2026-11-14, ahead of reading it: "build the
spec and go with your recommendations, even if the .md file says to get my approval, you
have my approval now to go with your recommendations." Written 2026-11-15 by Claude.

Source: TromsDev's Discord post (2026-11-10), pasted into chat as a screenshot. Summary:
- When aliens break the shield, players lose oxygen and defence together. They can't
  regenerate, oxygen drains, and the next raid can arrive straight away, because time
  keeps passing during an attack. TromsDev's fix for the timing: "pause the time while
  there is an alien attack".
- The generator gets a health bar, shown above it only when damaged.
- A small, transparent oxygen circle sits at the generator and never changes size.
- If the generator is destroyed: either end the game (TromsDev's preference), or the
  circle vanishes until it is repaired with a hammer (only if a hammer is added).
- Add a craftable repair hammer.
- Remove the second, defence circle, so players don't wonder why they aren't getting
  oxygen; "the player is the shield itself".
- Move the oxygen warning to 35%.
- Recruited astronauts should help defend; today they do nothing.

My earlier research note on the genre (`~/roblox-kb/07-survival-genre-and-100-days.md`,
2026-11-10, personal notes) also weighs in. It argues against ending a run the instant
the generator dies, for the restart-arbitrage fix, and for giving astronauts jobs. Where
it and TromsDev disagree, the decision below says which way I went and why.

## Goal

- Losing a fight at the generator costs health and time, not air and safety at once.
- Players can read one circle (air) and one bar (generator health), on a phone.
- Defending the generator is the raid's job, and a destroyed generator is a real, loud
  threat to the run, but one a crew can still save.
- A long raid no longer brings the next raid sooner.

## Decisions (my recommendations, approved in advance)

1. **The generator has health, separate from fuel.** Alien hits remove generator health.
   Fuel keeps its two jobs: it powers the generator (so the air bubble works) and it is
   the upgrade progress. Fuel never takes alien damage.
2. **One fixed oxygen bubble.** It is centred on the generator, with a radius of
   `GENERATOR.OXYGEN_BUBBLE.RADIUS_STUDS` (48 studs, today's level-1 dome, so the
   fabricator and grinder stay inside). It never grows with level. It gives air while
   the generator is powered (fuel above 0) and not destroyed.
3. **No defence dome.** Aliens are no longer stopped by a shield or made to attack its
   surface. Every raid alien heads for the generator, as they do after a collapse today,
   and fights the players it meets. Aliens that reach the generator strike it. Players,
   and later astronauts, are the defence.
4. **A destroyed generator starts "Life Support Critical", not an instant loss.**
   - When health reaches 0, the air bubble turns off, the generator smokes, and a
     `GENERATOR.HEALTH.CRITICAL_SECONDS` (60 s) countdown starts for everyone.
   - Repairing it to `CRITICAL_RECOVER_PERCENT` (30 %) health in time brings life support
     back. If the countdown runs out, the run is lost ("Generator Destroyed").
   - **Why not end the game at once, as TromsDev prefers?** Comparable games don't end a
     run because one object failed. Runs here last 40+ minutes, and an instant loss after
     one bad wave produces quits rather than stories (research note, section 1).
   - The window keeps TromsDev's point: if the generator dies, the run dies, unless the
     crew drops everything to fix it. A crew-wide countdown at the generator, under
     attack, is also the most clippable moment the game can have.
5. **Repair is a hold at the generator, and the hammer makes it fast.**
   - Anyone can hold **Repair** at the generator: `HEALTH.REPAIR_PERCENT_PER_SECOND_HANDS` (1.5 %
     of the maximum per second; see As built).
   - A player carrying the **Repair Hammer** repairs at `HEALTH.REPAIR_PERCENT_PER_SECOND_HAMMER`
     (4.5 % per second). Repairers stack.
   - The hammer is crafted at the fabricator (tier 1). Owning it is enough; there is no
     extra hotbar step on a phone. That follows the research note's caution about
     hotbar clutter, while keeping TromsDev's craftable hammer.
   - Repair costs time and attention, never ore, since ore never respawns.
6. **Health per level, full heal on level-up.** Starting values, to tune in playtests:
   - `HEALTH.MAX_BY_LEVEL = { 250, 450, 700, 1000, 1400 }`.
   - A level-up heals to the new maximum.
   - Level 5's old fuel regeneration becomes health regeneration, after the same damage
     delay.
   - Alien hits keep today's numbers (`shieldDamageRawUnits`: Sword 3, Rifle 2, Brute 5),
     scaled by `enemyShieldDamageMultiplier` (0.35 at level 1).
7. **Day time pauses during raids.** While `RaidState` is Cinematic, Warning, Dropping,
   Active or Intermission, the day timer stops. The clock shows its frozen time under
   the title `RAID`. A three-wave raid no longer eats into the gap before the next one.
8. **The low-oxygen notice moves to 35 %** (`AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO`), and
   re-arms at 40 %.
9. **Restart returns the fuel paid.** Today the 50-fuel restart charge refills 20 % of the
   level's bar: 150 fuel at level 3 and 300 at level 4. With alien damage gone from fuel,
   letting the generator run dry on purpose would be the cheapest way to fuel it.
   Restart now credits exactly the fuel paid, as a share of the level's requirement
   (research note, "Fix first").
10. **Astronauts help defend: phase 2, not built now.** Each delivered astronaut gets a
    Guard post inside the bubble during raids. The research note's caps apply: about
    8 damage per second, and astronauts are "injured", never killed. It needs its own
    spec for targeting, animation and performance on many-alien raids.
11. **Copy says "generator" and "air", not "shield".** For example:
    - the raid banner subtitle becomes "Defend the Generator!";
    - the raid callout becomes "Aliens Land at the End of This Day — Defend the
      Generator";
    - the low-oxygen notice becomes "Oxygen Low — Head Back to the Generator!".

## What exists today

Sources: a code survey on 2026-11-15 of the files cited below.

- **One dome does everything.**
  - [ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau) projects one dome. Its
    radius grows with level (`PHYSICAL_SHIELD` 48 → 96 studs,
    [WorldGeometry](../../src/shared/Modules/WorldGeometry.luau)).
  - The dome gives air ([Oxygen](../../src/server/Systems/Oxygen.luau) uses
    `IsPositionInsideActiveShield`) and normal jumping
    ([LowGravitySystem](../../src/server/Systems/LowGravitySystem.luau)).
  - It keeps outside aliens off the players inside, and aliens attack its surface
    ([EnemySystem](../../src/server/Systems/EnemySystem.luau)).
- **Fuel is also shield health.**
  - `DamageShield` removes fuel (`ShieldGenerator.luau`, `DamageShield`).
  - At 0 fuel the dome collapses: no air, no protection, crafting offline, and aliens
    commit to the generator (`EnemyGeneratorFocusRules`). They then hold there
    (`HoldingGenerator`) without striking it.
  - Restart needs 50 credited fuel and refills 20 % (`RESTART_FUEL_REQUIREMENT`,
    `RESTART_FUEL_PERCENT`, [ShieldFuelRules](../../src/shared/Modules/ShieldFuelRules.luau)).
- **A run is lost only when the whole crew dies** ([RunState](../../src/server/Systems/RunState.luau)).
- **The day timer runs through raids** ([DayCycle](../../src/server/Systems/DayCycle.luau)
  counts `os.clock()` from the day start). A raid comes every 2 day changes
  ([RaidDirector](../../src/server/Systems/RaidDirector.luau)).
- **The low-oxygen notice fires at 30 %** ([Oxygen.md](../systems/Oxygen.md)).
- **No repair, hammer or generator health bar exists** (code search, 2026-11-15).

## Server / client split

### Server (authoritative)

- **Generator health** (new state in ShieldGenerator, maths in a new pure module
  `Shared.Modules.GeneratorHealthRules` so it is testable):
  - `health`, `maxHealth` (from level), and the critical deadline.
  - `DamageShield(amount)` keeps its name and callers, but now removes health. It does
    nothing during the opening, while critical, or when the run isn't active.
  - New `ShieldGenerator.RepairGenerator(player, seconds): number` adds health, at the
    hammer rate if the player owns one. It returns the amount added.
  - New `ShieldGenerator.IsOxygenActive()`: active level, fuel above 0, and not critical.
  - New `ShieldGenerator.IsPositionInsideOxygenBubble(position)`: within the bubble
    radius of the generator centre, and oxygen active.
- **Critical:**
  - On reaching 0 health: set critical, publish the deadline, turn the bubble off, start
    smoke, and fire `OnCriticalChanged`.
  - Each repair tick checks `CRITICAL_RECOVER_PERCENT`; reaching it ends critical.
  - If the deadline passes while still critical, call `RunState` to end the run with
    reason `GeneratorDestroyed`.
- **Callers switch from the dome to the bubble:**
  - Oxygen refill, low gravity, astronaut restore and any "inside the shield" check move
    to `IsPositionInsideOxygenBubble`.
  - The alien code drops the barrier: the defence shield is never active for enemies.
    Every raid alien uses the generator-focus behaviour.
  - Holding aliens strike the generator on their attack cooldown (melee), and rifle bolts
    that reach the generator damage it.
  - Raid landing geometry keeps using `WorldGeometry` radii, unchanged.
- **Repair interaction:**
  - A `ProximityPrompt` on the generator ("Repair", hold), shown while health is below
    maximum. Validation: run active, a living participant, within range, at most one
    tick per interval.
  - While held, the server ticks `RepairGenerator` every `HEALTH.REPAIR_TICK_SECONDS`.
- **Repair Hammer:**
  - A fabricator recipe whose output, once used, sets the run-scoped player attribute
    `HasRepairHammer`. No hotbar slot.
  - Lost on death, like run equipment. Kept across a level-up.
- **Day pause:**
  - DayCycle reads Workspace `RaidState`. While it is one of
    `RUN.DAY_PAUSE_RAID_STATES`, the day stops: the day start moves forward by the paused
    time.
  - It publishes `DayPaused = true` and keeps `DayTimeRemaining`; `DayEndsAt` is set to 0
    while paused.
- **Restart fix:** in `ShieldFuelRules.ResolveRestartAddition`, the restored fuel is the
  restart charge as a share of the level's requirement, capped at the maximum.

### Client (presentation only)

- **Generator health bar:** a BillboardGui above the generator with the label "Generator"
  and a green bar, matching TromsDev's reference and the enemy health bar style. It shows
  only while health is below maximum. It turns red under 30 % and flashes during
  critical. Tween durations and colours live in config.
- **Critical:**
  - A full-crew banner, "Life Support Critical", with the subtitle "Repair the Generator!".
  - A problem notice with the countdown.
  - The alarm cue.
  - Smoke at the generator (a VFXEmit template, or the collapse effect if no smoke
    template exists).
- **The bubble:** the shield visual is drawn once at the bubble radius, more
  transparent, and never resized by level. It hides while unpowered or critical.
- **The clock:** while `DayPaused` is true, it shows `RAID` and the frozen remaining time.
- **Oxygen:** the notice moves to 35 %, with the copy changes in decision 11.

## Remotes and validation

- **No new RemoteEvent.** Repair uses a server-owned ProximityPrompt.
  - `Triggered` and `PromptButtonHoldBegan` / `Ended` are server events, so the server
    decides everything.
  - Checks: player is a run participant, alive, `RunState.CanPlayerAct(player,
    "RepairGenerator")`, within `HEALTH.REPAIR_RANGE_STUDS` of the generator, and health
    below maximum.
  - Ticks run on a server loop over current holders. A holder who walks out of range or
    dies is dropped.
- **The hammer** reuses the fabricator's existing craft and use flow, and inherits its
  validation.

## Data saved

None. Health, critical state and the hammer are run-local, like fuel.

## Config keys

New:
- `GENERATOR.OXYGEN_BUBBLE`: `RADIUS_STUDS = 48`, `VISUAL_TRANSPARENCY`.
- `GENERATOR.HEALTH`:
  - `MAX_BY_LEVEL`, `CRITICAL_SECONDS = 60`, `CRITICAL_RECOVER_PERCENT = 30`;
  - `REPAIR_PERCENT_PER_SECOND_HANDS = 1.5`, `REPAIR_PERCENT_PER_SECOND_HAMMER = 4.5`;
  - `REPAIR_TICK_SECONDS = 0.25`, `REPAIR_RANGE_STUDS`, `REPAIR_HOLD_SECONDS`;
  - `REGEN_DELAY_SECONDS`, `REGEN_PER_SECOND` (level 5);
  - the attribute names: `HEALTH`, `MAX_HEALTH`, `CRITICAL`, `CRITICAL_ENDS_AT`,
    `HAS_REPAIR_HAMMER`.
- `RUN.DAY_PAUSE_RAID_STATES`, `RUN.DAY_PAUSED_ATTRIBUTE`.
- HUD copy and colours for the bar, the critical banner and the clock's `RAID` title.
- The Repair Hammer recipe in the crafting config.

Changed:
- `AmbienceConfig.OXYGEN.LOW_NOTICE_RATIO` 0.30 → 0.35, and the hysteresis 0.35 → 0.40.

Retired:
- `RESTART_FUEL_PERCENT`.
- The level-5 fuel regeneration keys, which move to health.

## Acceptance checks (playtest, including touch)

1. A raid alien that reaches the generator strikes it. The bar appears, drops, and
   never touches the fuel bar.
2. Breathing works inside the 48-stud bubble at every level, and only there.
3. Aliens walk into camp and fight players inside the bubble.
4. Health 0 → the bubble turns off, smoke, the banner, the countdown. Repairing to 30 %
   in time restores air. Letting it run out ends the run with "Generator Destroyed" on
   the results card.
5. Holding Repair heals at 4 per second, or 12 with the hammer; two players heal faster
   together. On a phone the prompt is reachable and holdable.
6. During a raid the clock reads `RAID` and stops. After the raid it resumes from the
   same time.
7. Level-up heals fully. Level 5 regenerates health after a quiet spell.
8. Running dry and restarting refills only the fuel paid.
9. The low-oxygen notice appears at 35 %.
10. Copy no longer tells players to go to a "shield".

## Build order

1. Config and `GeneratorHealthRules`, with offline tests.
2. ShieldGenerator: health, critical, the bubble, the restart fix, and run loss.
3. Callers: Oxygen, LowGravity, Rescue, EnemySystem and projectiles (barrier off, aliens
   strike the generator).
4. DayCycle pause and the clock.
5. Repair prompt and the Repair Hammer recipe.
6. Client: health bar, critical presentation, bubble visual, oxygen 35 %, copy.
7. Studio playtest, review, docs.

## As built (2026-11-15)

Changes from the plan above, made while building:
- **No Repair Hammer yet** (built later the same day: [repair-hammer](repair-hammer.md)).
  Everyone repairs by hand at `REPAIR_PER_SECOND_HANDS`. The
  hammer rate (`REPAIR_PER_SECOND_HAMMER`) and the player attribute `HasRepairHammer` are
  wired and tested in `ShieldGenerator.RepairGenerator`, but no recipe sets the attribute.
  - **Why:** a craftable tool needs a fabricator output model and a hand model, which
    means an asset pass (Blender or mesh generation, upload, and a brief in
    `docs/assets/`).
  - It also matches the research note's advice: ship repair as an action for everyone
    first, and add the hammer once playtests show players want the role.
- **Critical presentation is a notice, not a banner.** A persistent Problem notice
  ("Life Support Critical — Repair the Generator! 0:45") counts down once a second, the
  bar's label shows the same countdown, and `raid_alarm` plays once.
  - The banner rules only know day and raid requests, and the notice already reaches
    every player.
- **The repair prompt** is a 30-second hold on `GameMap.GeneratorMarker`; holding is the
  repair, and the ring is progress. It shows only while the generator is damaged, and
  reads "Repair Now!" during critical.
- **`IsActive()` now means powered and not destroyed,** and `GetShieldRadius()` returns
  the fixed bubble radius. Oxygen, low gravity, astronaut restore, crafting and the
  grinder follow the bubble with no changes of their own.
- **Retired keys are still in config:** `RESTART_FUEL_PERCENT` and
  `MAX_LEVEL_REGEN_DELAY_SECONDS` / `MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND` are still
  validated at startup, but nothing reads them. Remove them in a cleanup pass.
- **The results card** reads `RunEndReason`: "GENERATOR DESTROYED", and "Generator
  Destroyed on Day N".
- **Fixes from review (2026-11-15):**
  - **Repair is a share of the maximum,** 1.5 % per second by hand and 4.5 % with the
    hammer. Reaching 30 % then takes 20 s solo at every level; a flat 4 per second made
    a solo recovery impossible at levels 4–5.
  - **A level-up during critical** heals fully and ends critical.
  - **The deadline** only ends a run that is still under the recover share, and it waits
    out raid cinematics, while repairs are blocked.
  - **Aliens in reach but blocked** from the generator close in instead of idling.

## Open for phase 2

- Astronaut Guard posts (decision 10).
- From the research note: a respawn tied to a powered generator, a minimum quiet window
  after raids, relief after a bad raid, and a flatter solo/duo raid curve.
- Hammer art: the craftable hammer and its output model were built 2026-11-15
  ([repair-hammer](repair-hammer.md)). An equip or repair pose is still open, if
  playtests show players want to see it.
