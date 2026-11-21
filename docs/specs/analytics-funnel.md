# Analytics funnel

**Status:** approved 2026-11-17 ("Approve, build it", with the recommended 14-step funnel).
Both increments were built the same day. Not sent: `Queue` step 5 and the `Shop` and
`ClassShop` "Opened" and "Viewed" steps. See
[RunAnalyticsSystem](../systems/RunAnalyticsSystem.md) for what shipped and where it
differs from this spec.

**Changed 2026-11-21, after checking against Roblox's docs:** the `Shop` funnel has two
steps (Purchase Prompted, Purchase Granted), the `ClassShop` funnel is gone, and the
intro's Skipped/Watched result is the custom event `IntroFinished`, because funnel filters
use only the first step's fields. The tables below still show the original plan. Details:
[RunAnalyticsSystem, "API check and fixes"](../systems/RunAnalyticsSystem.md#api-check-and-fixes-2026-11-21).

**Source:** Milestone 0 and proposal A1 of the
[game direction report](../direction/2026-11-17-game-direction-report.md). Current
analytics are listed in
[audit-meta-lobby-monetization](../direction/research-notes/audit-meta-lobby-monetization.md)
(section 8) and [audit-first-session](../direction/research-notes/audit-first-session.md)
(section 9). API limits are from the owner's Roblox notes (file 06, verified 2026-11-10);
check each signature against the API reference before coding (verify).

## Goal

Make every later design decision measurable. After this ships we can answer, from Creator
Hub alone:

1. Where does a new player stop between joining the lobby and starting a second run?
2. How far does a run get, by day, party size, class and mode?
3. Why does a run end, and what kills players?
4. How does each raid go?
5. Where do coins come from and where do they go?
6. Where does the shop funnel leak?

This spec changes no game rule and shows nothing to players.

## What exists today

All calls are server-side and skipped in Studio.

| Kind | Event | Where |
|---|---|---|
| Onboarding funnel | 5 steps, "Joined Expedition" to "Own Bracelet Craft Completed", game place only | `src/server/Systems/OnboardingAnalyticsSystem.luau:146`; steps in `src/shared/Config/GameConfig.luau:509-515` |
| Recurring funnel | `MoonRunOpeningV4`, 5 steps | `OnboardingAnalyticsSystem.luau:163` |
| Recurring funnel | `MoonRun`: RunStarted, RunDataSealed, PartyReturn, no fields | `src/server/Systems/RunSettlementSystem.luau:130, 155, 254, 338` |
| Economy | `StarDust` sources `RunSettlement` and `TutorialReward` | `RunSettlementSystem.luau:141`; `src/server/Systems/TutorialProgressSystem.luau:255` |
| Custom | `MoonOpening*`, `MoonGuidanceV4Cue`, save and load timings, `RunRejoin*` | `OnboardingAnalyticsSystem.luau:194`; `src/server-shared/Data/PlayerDataService.luau:124, 895, 978` |

Gaps: no lobby steps; step 1 fires before the cutscene; nothing on day reached, cause of
loss, raid outcome, death cause, party size at start, the shop, or any coin sink.

## Design

### One shared module

`src/server-shared/Analytics/GameAnalytics.luau`, used by both places' servers. It is the
only file that calls `AnalyticsService` for the events in this spec.

- Typed functions, one per event below (`LogOnboardingStep`, `LogRunDay`, `LogRunEnded`,
  `LogRaidResult`, `LogPlayerDeath`, `LogEconomy`, `LogShopStep`, …).
- Every call is wrapped in `pcall`, never yields the caller (`task.spawn`), and is skipped
  in Studio unless `ANALYTICS.LOG_IN_STUDIO` is true.
- A per-server token bucket keeps calls under the platform limit of 120 + 20 × players
  per minute. Dropped calls are counted and warned once a minute.
- Custom-field values come only from the bucket functions in
  `src/shared/Modules/AnalyticsBuckets.luau` (pure, unit-tested), so no free-form value
  reaches the 8,000-value cap.

Existing systems keep their own calls for now. `OnboardingAnalyticsSystem` and
`RunSettlementSystem` switch their funnel calls to the module; their `MoonOpening*`
custom events stay as they are.

### Buckets

| Field | Values |
|---|---|
| Party size | `1`, `2`, `3`, `4`, `5-6` |
| Day band | `1-2`, `3-6`, `7-9`, `10-19`, `20-34`, `35-49`, `50-69`, `70-84`, `85-99`, `100+` (the raid tiers) |
| Class | the class id |
| Mode | `Normal`, `Infinite` |
| Run-end cause | `Won`, `Wipe`, `GeneratorDestroyed`, `AllLeft` |
| Death cause | `Alien`, `Oxygen`, `Hunger`, `Other` |
| Raid outcome | `Cleared`, `Aborted`, `RunLost` |
| Shop surface | `Lobby`, `ClassShop` |

### A. Onboarding funnel (one-time per player)

`LogOnboardingFunnelStepEvent`. The same numbering in both places. Steps 5–9 replace
today's five steps, so the dashboard's history before this change is not comparable;
that is acceptable before launch.

| Step | Name | Fires when | Place |
|---|---|---|---|
| 1 | Lobby Loaded | Profile loaded for a player with 0 runs played | Lobby |
| 2 | Entered Launch Zone | First time the player stands in any queue zone | Lobby |
| 3 | Queue Confirmed | The party the player is in starts its countdown | Lobby |
| 4 | Arrived In Run | The player is accepted as a run participant | Game |
| 5 | Intro Finished | The run intro ends or is skipped for that player | Game |
| 6 | Pickaxe Claimed | Existing milestone | Game |
| 7 | First Contact Cleared | Existing step | Game |
| 8 | Generator Started | Existing step | Game |
| 9 | Bracelet Equipped | Existing step | Game |
| 10 | Oxygen Tank Crafted | First oxygen upgrade used | Game |
| 11 | First Raid Survived | The first recurring raid is cleared while the player is alive | Game |
| 12 | Reached Day 10 | Displayed day reaches 10 while the player is a participant | Game |
| 13 | First Run Ended | Settlement for the player's first run is confirmed | Game |
| 14 | Second Run Started | Step 4's trigger with exactly 1 run played | Game |

Custom field 1 on every step: party size. Custom field 2 on step 5: `Skipped` or
`Watched`.

Only players with 0 runs played (1 for step 14) are logged, read from the existing
`RunsPlayed` profile field, so veterans add no calls.

### B. Recurring funnels (4 of the 10 allowed)

`LogFunnelStepEvent` with a session id.

| Funnel | Session id | Steps | Fields |
|---|---|---|---|
| `Run` | run id | 1 Started · 2 Day 3 · 3 Day 5 · 4 Day 10 · 5 Day 20 · 6 Day 35 · 7 Day 50 · 8 Day 75 · 9 Day 100 | party size, class, mode |
| `Queue` | new GUID per attempt | 1 Zone Entered · 2 Size Chosen · 3 Countdown Started · 4 Teleport Started · 5 Arrived | party size |
| `Shop` | new GUID per shop open | 1 Opened · 2 Item Viewed · 3 Purchase Prompted · 4 Purchase Granted | surface, item category |
| `ClassShop` | new GUID per open | 1 Opened · 2 Class Viewed · 3 Bought | class |

- `Run` is logged per connected participant when the displayed day first reaches or
  passes each mark. It replaces `MoonRun`'s RunStarted step; RunDataSealed and
  PartyReturn stay as save-health events.
- `Queue` step 5 is logged in the game place using the session id carried in the
  server-owned run route, not in client teleport data.
- `Shop` step 4 fires only from the receipt handler after the grant is saved.
- `MoonRunOpeningV4` stays as it is.

### C. Custom events

`LogCustomEvent`. Ten new names; with the existing ones the total stays far under 100.

| Event | Value | Field 1 | Field 2 | Field 3 | Fires |
|---|---|---|---|---|---|
| `RunEnded` | day reached | cause | party size | mode | Once per participant at run end |
| `RunMinutes` | minutes since run start | cause | party size | mode | Same moment |
| `RunLeftEarly` | day | party size | alive or dead | mode | A participant leaves an active run |
| `RaidResult` | seconds from landing to end | day band | outcome | party size | Once per raid, attributed to one participant |
| `RaidGeneratorLost` | share of generator health lost, 0–100 | day band | party size | — | Same moment |
| `PlayerDeath` | day | cause | day band | party size | Each death after the opening |
| `PartyAtStart` | size | mode | — | — | Once per run, one participant |
| `AstronautRescued` | count after this rescue | day band | party size | — | Each delivery |
| `GeneratorLevel` | minutes since run start | new level | party size | — | Each level-up |
| `TeleportFailed` | 1 | error bucket | direction | — | Either place |

`GeneratorLevel` and `RaidResult` exist to check the direction report's two largest
claims against real play: that progression ends in the first 10–25 minutes, and that raids
are short and flat.

Per-server events (`RaidResult`, `PartyAtStart`, `GeneratorLevel`,
`RaidGeneratorLost`) are logged against the first connected participant by user id, so
each happens once.

### D. Economy

`LogEconomyEvent`, always after the balance change is saved, with the ending balance.
One currency: `Coins`.

| Flow | Transaction type | SKU |
|---|---|---|
| Source | `Gameplay` | `RunSettlement`, `TutorialReward`, `DailyReward`, `Quest` |
| Source | `IAP` | the coin pack id |
| Source | `Code` (custom type) | the code |
| Source | `Gift` (custom type) | the pack id |
| Sink | `Shop` (custom type) | the class id; `ClassReroll` |

The two existing source calls move to the module unchanged.

## Server and client split

Server only. The client sends nothing new.

- "Item Viewed" and "Class Viewed" are logged where the server already receives a
  request that implies the view (a price or detail request, or the purchase request
  itself). If no such request exists for a screen, that step is left out; this spec adds
  no remote for analytics.
- Death cause comes from the server's own damage source at the time of death.

## Remotes

None added or changed.

## Data saved

None. The module reads `RunsPlayed`. The queue session id travels in the existing
server-owned run route record (one new string field, validated as a GUID on read).

## Config keys

`src/shared/Config/AnalyticsConfig.luau` (new):

- `ENABLED`, `LOG_IN_STUDIO`
- `ONBOARDING_STEPS` (the table in A)
- `RUN_DAY_MARKS = { 3, 5, 10, 20, 35, 50, 75, 100 }`
- `FUNNEL_NAMES`, `EVENT_NAMES`, `ECONOMY` (types and SKUs)
- `RATE.BASE_PER_MINUTE = 120`, `RATE.PER_PLAYER_PER_MINUTE = 20`, `RATE.SAFETY = 0.8`

`GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS` is removed once the callers move.

## Risks

- **Rate limit in a full lobby.** The lobby logs at most steps 1–3 for new players and
  the queue and shop funnels. The token bucket drops and counts the excess.
- **Double counting across places.** Onboarding steps are one-time per player on
  Roblox's side; recurring funnels ignore repeated steps within a session id.
- **Analytics breaking gameplay.** Every call is `pcall`ed and spawned; a failure only
  warns.
- **Changing step numbers after launch** breaks the funnel's history. Freeze the table
  in A before the relaunch.

## Tests

- `AnalyticsBuckets`: every bucket function, including NaN, negative and out-of-range
  input.
- `GameAnalytics` with a fake `AnalyticsService`: each function sends the right name,
  step and fields; Studio is skipped; the token bucket drops over the limit; a throwing
  service does not propagate.
- Rules tests for "first time the day reaches or passes a mark" with astronaut day
  skips (day 9 to 17 logs Day 10 only once; day 48 to 56 logs Day 50).

## Acceptance checks

1. In a published test universe, one new account plays lobby → run → dies → lobby → run.
   Creator Hub "View Events" shows onboarding steps 1–9, 13 and 14 in order, once each.
2. The same account's first run shows `Run` steps for each day mark it reached, and one
   `RunEnded` with the right day and cause.
3. A two-player run shows `PartyAtStart` = 2 once, and one `RaidResult` per raid.
4. Dying to an alien, to oxygen and to hunger gives three `PlayerDeath` events with the
   right causes.
5. Buying a class logs a `Coins` sink with the class id and the correct ending balance.
6. One real test purchase of a coin pack logs `Shop` step 4 and a `Coins` source of type
   `IAP`.
7. On a phone, the run plays the same with analytics on; the console has no new errors
   or warnings.
8. In Studio with `LOG_IN_STUDIO` false, no analytics call is made.

## Open questions

1. Replace today's five onboarding steps with the 14 above (recommended), or keep the
   old numbers and add the rest after them?
2. Is a published test universe available, as `FOUNDATION_GATE.md` asks? Acceptance
   checks 1–6 need one.
3. Should `MoonOpening*` custom events be retired once the new funnel is trusted?
