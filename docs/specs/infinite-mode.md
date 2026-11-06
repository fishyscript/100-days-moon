# Infinite mode

Status: **approved** by the human ("Approve, build it", chat, 2026-11-05) and **built**
the same day. See "Build notes" at the end.

## Goal

Release list item 12: "An 'infinite' mode past day 100: the last two starting areas
become infinite, and the normal mode stays as it is"
([release list](../qa/2026-11-05-release-list.md)). A party that queues on lobby zone 5
or 6 plays a run that does not end at day 100. It keeps going, getting harder, until the
whole party is down. Zones 1-4 stay exactly as they are.

## Decisions (chat, 2026-11-05)

| Question | The human picked |
|---|---|
| What keeps a run going past day 100 | "Harder raids + resupply": raids keep coming and get tougher every 10 days past 100; ore and food respawn past day 100 |
| Saved data | "Share the normal BestDay": no new saved field |
| "Or gets a history" | "Leave normal as is": no history feature |
| Rescue day skips past 100 | "Keep skipping" |

## Today (facts the design rests on)

Found by a code survey on 2026-11-05.
- **Zones:** the lobby has six identical Studio-built zones,
  `Workspace.GameMap.QueueZones.QueueZone1..6`, indexed by name number
  (`GameConfig.LOBBY_QUEUE.ZONE_COUNT = 6`;
  [PartyQueueSystem](../../src/lobby/server/Systems/PartyQueueSystem.luau) `resolveZones`).
  "The last two" are QueueZone5 and QueueZone6.
- **Routes:** a queue teleports through a server-written MemoryStore route
  (`RunSessionRouting.ReserveRunAsync`). Teleport data carries only
  `{kind, version, runId, rejoin}`. `RunRouteRules.NormalizeRoute` and `copyRoute` rebuild
  routes from a fixed field list.
- **The win:** `DayCycle` loops while `CurrentDay < RUN.TOTAL_DAYS_TO_WIN (100)`, adds
  `1 + rescues delivered` days per boundary clamped to 100, and calls
  `RunState.EndRun("Won")` at 100. A full-party wipe ends the run as `"Lost"`.
- **Raids:** `RaidCadenceRules` schedules nothing at or past `finalDay = 100`. Past the
  day-95 tier, raids stay at "LastStand". Enemy stats don't scale with the day.
- **Resources:** ore never respawns (`MINING.NODE_RESPAWN_ENABLED = false`), and food
  spawns once per marker. Starvation deals 5 damage every 3 s.
- **HUD:** it clamps the day to 100 in `HUDDay`, `HUDClock` and `SurvivalHUDController`.
  The counter is three digits (`%03d`). Results know only `Won` and `Lost`, with the
  text "DAY 100 SURVIVED!" and "RUN LOST / Day %d Reached".
- **Settlement:** it saves StarDust and `Stats.RunsPlayed`, `Wins` (on Won) and
  `BestDay = max(...)`. There is no per-day reward.

## Design

### Mode plumbing (lobby → game)

- Config: `LOBBY_QUEUE.INFINITE_ZONE_INDICES = { 5, 6 }` and
  `RUN.MODES = { NORMAL = "Normal", INFINITE = "Infinite" }`.
- **Lobby (server):**
  - A zone's mode comes from its index.
  - `beginPartyTeleport` passes the mode to `ReserveRunAsync`, which stores `mode` on
    the route. The teleport data is unchanged.
  - The zone billboard's existing `PartyText` reads `INFINITE` while available and
    `INFINITE 2 / 4` while open. It changes text only, not the artist's layout. A
    dedicated sign is the artist's call (verify).
- **Route:**
  - `mode` is added to the `RunRoute` type, `NormalizeRoute` and `copyRoute`.
  - Only `"Normal"` or `"Infinite"` is accepted. Anything else, including a missing
    field from a route written before this change, becomes `"Normal"`.
- **Game (server):**
  - `RunSessionSystem.routeForThisJob` reads `route.mode` and calls
    `RunState.SetMode(mode)` before the run goes Active.
  - RunState publishes the Workspace attribute `RunMode`, and the clients read only
    that.
  - The mode can't change once the run is Active.
  - In Studio, which skips routing, the Workspace attribute `StudioRunMode = "Infinite"`
    selects it.
- **Trust:** the mode comes only from the server-written route, never from teleport
  data or a remote. No new remotes.

### Past day 100 (server)

- **DayCycle:**
  - In infinite mode it keeps looping past 100 with no clamp, and never calls
    `EndRun("Won")`.
  - Rescue skips continue (decision). The day is capped at 65535, the existing uint16
    limit of the recap and `BestDay`.
  - Crossing day 100 (even by a skip, e.g. 95 → 106) fires `OnInfiniteMilestone` once.
    Clients show "Day 100 Survived — Infinite Mode Continues" through the existing
    notification path.
- **RunState:**
  - In infinite mode, a full-party wipe at day 100 or later ends the run as `"Won"`, so
    `Stats.Wins` counts it and `BestDay` records the day reached (shared, decision).
  - A wipe before day 100 is `"Lost"`, as in normal mode.
- **Raids:**
  - `RaidDirector` passes `finalDay = math.huge` in infinite mode, so the cadence
    continues: one raid every 2 normal days, LastStand composition.
  - Raid aliens scale by `steps = floor((day - 100) / STEP_DAYS)` past 100: health and
    damage are multiplied by `1 + steps × PER_STEP`.
    - Applied through a new optional `SpawnOptions.statMultiplier` in
      [EnemySystem](../../src/server/Systems/EnemySystem.luau), covering melee and
      projectile damage.
    - The alien health bar reads the scaled `MaxHealth`, so it still shows a correct
      ratio.
  - Party-size scaling and the 12-alien cap are unchanged.
  - Because rescue skips continue, a crew with many rescues reaches harder raids sooner.
    That's the cost of the faster day count.
- **Resupply,** from the day-100 crossing onward:
  - **Ore:** OreSpawner schedules respawns for depleted nodes, including those used up
    before day 100, after `ORE_RESPAWN_SECONDS`, through its existing `scheduleRespawn`
    path.
  - **Food:** when a spawned consumable is used, its marker respawns one after
    `FOOD_RESPAWN_SECONDS`. Markers already emptied before day 100 are scheduled at the
    crossing.
  - Generator, loot caches, outcrops and rescues are unchanged.
- **Studio debug:**
  - In infinite mode, `JumpToDay:<n>` accepts days past 100 (up to 65535).
  - DayCycle's and RaidDirector's Studio guards allow past-100 days in infinite mode
    only.

### Client

- **Day clamps:** `HUDDay`, `HUDClock` and `SurvivalHUDController` stop clamping at 100
  when `RunMode` is Infinite.
- **Day counter:** it grows to four digits from day 1000, which rescue skips can reach
  in about three hours. The roll animation is unchanged.
- **Start notice:** a one-line notice when the run starts: "Infinite Mode — Survive as
  Long as You Can".
- **Results:**
  - Infinite mode reads `INFINITE RUN OVER` with `Day %d Reached`.
  - A wipe before day 100 shows the normal `RUN LOST`.
  - Copy lives in `HUDConfig`.
- The UI artist's layouts are not changed. These are text and digit-count changes.

### Data saved

Nothing new. The profile schema and the settlement receipt are unchanged. An infinite
run past day 100 saves as a Won run with its day reached.

## Config keys

- `GameConfig.LOBBY_QUEUE.INFINITE_ZONE_INDICES = { 5, 6 }`, plus
  `INFINITE_AVAILABLE_TEXT = "INFINITE"` and `INFINITE_PARTY_FORMAT = "INFINITE %d / %d"`.
- `GameConfig.RUN.MODES` and `RUN.MODE_ATTRIBUTE = "RunMode"`.
- `GameConfig.INFINITE_MODE`:
  - `MILESTONE_DAY = 100`
  - `RAID_SCALING = { STEP_DAYS = 10, PER_STEP = 0.1 }`
  - `ORE_RESPAWN_SECONDS = 120` (one day)
  - `FOOD_RESPAWN_SECONDS = 240` (two days)
  - `MAX_DAY = 65535`
  - `STUDIO_MODE_ATTRIBUTE = "StudioRunMode"`
- `HUDConfig` copy: `RESULTS.TITLE_INFINITE`, `SUBTITLE_INFINITE`, `COPY.INFINITE_START`,
  `COPY.INFINITE_MILESTONE`.

## Playtest acceptance checks

1. **Normal mode unchanged:** in a Studio normal run, `JumpToDay:99`, then `EndDay`, wins
   at day 100 with "DAY 100 SURVIVED!", as today.
2. **Past 100:** with `StudioRunMode = "Infinite"`, `JumpToDay:99` then `EndDay` reaches
   day 100 without a win. The milestone notice shows, the HUD reads 100 and then 101,
   and the clock keeps counting.
3. **Raids:** at day 120 in infinite mode, `StartRaid` spawns LastStand aliens with
   1.2x MaxHealth, and their hits deal 1.2x damage.
4. **Resupply:** a depleted coal node respawns after `ORE_RESPAWN_SECONDS` past day 100.
   Eaten food returns at its marker after `FOOD_RESPAWN_SECONDS`. Neither happens
   before 100 or in normal mode.
5. **End:** killing the solo player at day 130 shows the `INFINITE RUN OVER` banner,
   then the panel `RUN OVER / Day 130 Reached`. The profile gets `Wins + 1` and `BestDay = max(old, 130)`. At day 50 in
   infinite mode, the same death shows `RUN LOST`.
6. **Lobby:** zones 5 and 6 read `INFINITE`, zones 1-4 don't, and the route written for
   a zone-5 party has `mode = "Infinite"`. Studio mocks the reservation, so a real
   lobby-to-game teleport needs a published test (verify).
7. **Touch:** on phone and tablet sizes, the four-digit day counter, the notices and the
   results text fit (verify on a phone).
8. Console is clean of new errors and warnings throughout.

## Offline tests

- Rules tests for:
  - route mode normalization (missing, bad and valid values);
  - day advance past 100, both modes, including skips over 100 and the 65535 cap;
  - the raid stat multiplier;
  - wipe result by mode and day.
- HUD runner checks for the unclamped day and the four-digit counter.

## Out of scope

- Leaderboards (item 13), a run history, a separate infinite best day, new raid tiers or
  alien types, and lobby art for the infinite zones.

## Build order

1. Route mode, RunState mode and the Studio override, with rules tests.
2. DayCycle past 100, the milestone, the wipe result, and Studio debug guards.
3. Raid cadence and stat scaling.
4. Ore and food resupply.
5. Client day clamps, counter, notices and results.
6. Lobby zone mode and billboard text.

Each step is tested and committed on its own after review.

## Build notes (2026-11-05)

**Where it differs from the plan above:**
- **Damage scope:** "damage" scales what raid aliens deal to players, melee and
  projectile alike. Shield damage per strike is unchanged.
- **Studio raids:** `StudioStartRaid` uses the same multiplier as a live raid on the
  current day.
- **Studio jumps:** a `JumpToDay` past 100 fires the milestone, so resupply and the
  notice can be tested without playing every boundary.
- **Code layout:** resupply is switched on by a small server system,
  [InfiniteModeSystem](../../src/server/Systems/InfiniteModeSystem.luau), rather than by
  OreSpawner itself, to keep OreSpawner free of a DayCycle require. The notices come
  from [InfiniteModeController](../../src/client/Controllers/InfiniteModeController.luau).
- **Commits:** the six build steps landed as one change after one review, because they
  share GameConfig and the rules module.

**Offline tests:**
- `RunModeRulesTests` (55, including Studio `JumpToDay` past 100 by mode) is added to
  the default rules run, which now has 36 suites, all passing.
- `tools/bug-reports/run-consumable-resupply-tests.mjs` (12) covers food resupply: none
  before it starts, the full wait after, no early refill on a generator level-up.
- The day HUD runner (266) covers the unclamped day and 4- and 5-digit strips.
- The results runner (173) covers the infinite and pre-100 results text.
- The lobby queue runner (80) covers zones 5 and 6 against 1 and 4.
- The class-shop route and profile runners now load the real RUN and INFINITE_MODE
  config.
- `FoundationRunRulesTests` was already failing before this change, on a stale shield
  fuel case (it expects the old 50-fuel onboarding requirement, not 20). It isn't in
  the default run.

**Studio Play (fast mode, `StudioRunMode = "Infinite"`):**
- `JumpToDay:99` then `EndDay` reached day 100 with the run still Active. The milestone
  attribute was set, the clock kept counting, the HUD read 100 and then 101.
- A solo wipe at day 101 showed `INFINITE RUN OVER`, then `RUN OVER / Day 101 Reached`,
  with RunState `Won`.
- A recurring LastStand raid queued on day 119 spawned aliens at 83 max health
  (75 × 1.1).
- Two coal nodes mined out on day 2 came back 121 s after the day-100 crossing.
- A food spot emptied before the crossing, and one emptied after it, each refilled
  240 s later.
- Console clean of new errors.

**Review:** a fresh Claude reviewer found no significant defects.
- **Fixed:** a generator level-up could refill a waiting food marker early. Each marker
  now holds `resupplyAt`.
- **Fixed:** `RunSessionSystem` now warns if `SetMode` is ever refused.
- **Fixed:** check 5 now names the banner and the panel title separately.

**Open questions for the human:**
- **Leaving vs dying:** a player who leaves an infinite run past day 100 settles as
  `Departed`, which updates BestDay but gives no Win. One who stays and dies gets the
  Win.
- **Publish order:** publish the game place before the lobby. An older game build
  drops the route's `mode`, so zone 5 and 6 parties would quietly get normal runs.
- **Colour grade:** after a past-100 wipe, the mood lighting uses the warm "won" colour
  grade (`MoodLightingController`). This is cosmetic.

**Still (verify):** acceptance check 1 (a normal run still wins at day 100) was not
replayed in Studio; it is covered by `RunModeRulesTests` and the unchanged normal path.
Also open: phone and tablet layout, and a published lobby-to-game teleport.
