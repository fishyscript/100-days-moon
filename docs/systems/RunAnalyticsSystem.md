# RunAnalyticsSystem and GameAnalytics

The analytics funnel from [specs/analytics-funnel.md](../specs/analytics-funnel.md)
(approved 2026-11-17). Both increments were built 2026-11-17: the game place first,
then the lobby, shop and economy.

## What it owns

- **`GameAnalytics`** ([src/server-shared/Analytics/GameAnalytics.luau](../../src/server-shared/Analytics/GameAnalytics.luau)):
  the one sender for the funnel's events, usable from both places' servers.
  - `LogOnboardingStep`, `LogFunnelStep`, `LogCustom`, `LogEconomy`.
  - Every send is wrapped in `pcall`, skipped in Studio (unless
    `AnalyticsConfig.LOG_IN_STUDIO`), skipped for a player who has left, and
    rate-limited by a token bucket at 80% of the platform limit
    (120 + 20 × players a minute), with a burst of a quarter of a minute's allowance.
    Dropped events are counted and warned about at most once a minute.
  - Fields are an array of up to three strings, mapped to `CustomField01`–`03`.
  - `Configure(environment)` swaps the service, clock and Studio check for tests.
- **`AnalyticsBuckets`** ([src/shared/Modules/AnalyticsBuckets.luau](../../src/shared/Modules/AnalyticsBuckets.luau)):
  pure functions that turn raw values into fixed sets of strings (party size, day
  band, death cause, run-end cause) and find which day marks a day change crosses.
- **`AnalyticsConfig`** ([src/shared/Config/AnalyticsConfig.luau](../../src/shared/Config/AnalyticsConfig.luau)):
  step tables, funnel and event names, rate numbers, the damage-cause attribute name.
- **`RunAnalyticsSystem`** ([src/server/Systems/RunAnalyticsSystem.luau](../../src/server/Systems/RunAnalyticsSystem.luau)):
  listens to the run's systems and sends the events below. It changes no game state.
  `Bind(sources)` takes every event source and query as a function, like
  `QuestTrackingSystem`, so the tests drive it with fakes.

## Events sent (game place)

| Kind | Event | When |
|---|---|---|
| Onboarding 4, 6–9 | Arrived In Run, First Contact Started, First Contact Cleared, Generator Started, Bracelet Equipped | Unchanged triggers in [OnboardingAnalyticsSystem](OnboardingAnalyticsSystem.md); renumbered from 1–5 |
| Onboarding 5 | Intro Finished (field 2: `Skipped` or `Watched`) | The run intro ends, for players on their first run |
| Onboarding 10 | Oxygen Tank Crafted | A first-run player uses an oxygen-capacity upgrade |
| Onboarding 11 | First Raid Survived | A raid after First Contact is cleared while the first-run player is alive |
| Onboarding 12 | Reached Day 10 | The displayed day reaches or passes 10 |
| Onboarding 13 | First Run Ended | The run ends (Won or Lost) for a first-run player |
| Onboarding 14 | Second Run Started | The run goes Active for a player with exactly one run played |
| Funnel `Run` | Started, Day 3, 5, 10, 20, 35, 50, 75, 100 (fields: party size, class, mode) | Run goes Active; the first time the day reaches or passes each mark |
| Custom | `PartyAtStart` | Once per run |
| Custom | `GeneratorLevel` (value: minutes since run start; field 1: level) | Each generator level-up |
| Custom | `RaidResult` (value: seconds; fields: day band, outcome, party size) and `RaidGeneratorLost` (value: share of maximum health lost) | Each raid that ends Cleared or Aborted, or `RunLost` if the run ends during it |
| Custom | `PlayerDeath` (value: day; fields: cause, day band, party size) | Each final death in the normal run |
| Custom | `AstronautRescued` | Each delivery |
| Custom | `RunLeftEarly` | A participant leaves an active run while someone remains |
| Custom | `RunEnded` (value: day; fields: cause, party size, mode) and `RunMinutes` | Once per connected participant at run end |
| Custom | `ChunksRevealed` (value: fog chunks the team revealed; fields: share of the grid in 10% bands, day band) | Once per connected participant at run end, when fog of war is on ([FogOfWarSystem](FogOfWarSystem.md), added 2026-11-25) |

"First run" means `RunsPlayed` was 0 when the run started (read once per player and
kept, so the run's own settlement can't change it).

Server-wide events (`PartyAtStart`, `GeneratorLevel`, `RaidResult`,
`RaidGeneratorLost`, `AstronautRescued`, `RunLeftEarly`) are logged against the
participant with the lowest user id, so each happens once.

## Hooks added to other systems

- `RaidDirector.OnRaidStarted(raidId, number)`: fires when a raid begins, before its
  landing cinematic.
- `PlayerLifeSystem.OnDied(player, cause)`: fires on a final death outside the
  protected opening.
- `Oxygen.OnCapacityUpgraded(player)`: fires when an upgrade is used, not when a tier
  is restored.
- `RunIntroSystem.OnFinished(skipped)`.
- `PlayerLifeSystem` now fires the death event before `RunState.ReportDeath`, so the
  death that ends a run is logged before the run turns Lost.
- **Death cause:** each server damage source sets the player attribute
  `LastDamageCause` (`AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE`) just before it
  hurts a player: `Alien` (EnemySystem melee, EnemyProjectileSystem bolts), `Oxygen`
  (PlayerLifeSystem suffocation), `Hunger` (HungerSystem starvation). The death event
  reads and clears it. Any other death is `Other`.

## Differences from the spec

- **Raid length** is measured from the raid's start (before the landing cinematic),
  not from the first landing.
- **Onboarding step 6** keeps the name "First Contact Started", not "Pickaxe Claimed":
  in a party, First Contact starts when anyone claims a pickaxe.
- **Onboarding step 13** fires at run end, not at settlement confirmation.
- **Sends are not spawned.** `AnalyticsService` log calls don't yield; they are wrapped
  in `pcall` inline, as the existing analytics code does.
- **`RunLeftEarly`** is logged against a remaining participant, because the leaver is
  gone.
- **A solo quit may log no `RunEnded`.** When the last player leaves, the event can only
  be sent while that player is still connected; if they are already gone, nothing is
  sent. When it is sent, the cause is `AllLeft`. Such runs still show as a drop in the
  `Run` funnel (verify on a published server).
- **Run-end cause** is `GeneratorDestroyed` when ShieldGenerator set the `RunEndReason`
  attribute, `Wipe` when every participant had died this run, and `AllLeft` otherwise.
- **Two definitions of a new player share the funnel.** Steps 4 and 6–9 use
  OnboardingAnalyticsSystem's tutorial flags; steps 5 and 10–14 use `RunsPlayed == 0`.
  They agree for a first run but can differ for a player who quit their first run early.
- The intro's `Watched` value also covers a run where no landing site was found and the
  intro ended at once.

## Lobby and economy (increment 2, built 2026-11-17)

- **`LobbyAnalyticsSystem`** ([src/lobby/server/Systems/LobbyAnalyticsSystem.luau](../../src/lobby/server/Systems/LobbyAnalyticsSystem.luau)),
  with the same `Bind(sources)` shape. It sends:

| Kind | Event | When |
|---|---|---|
| Onboarding 1 | Lobby Loaded | A player with 0 runs gets their first loaded profile snapshot |
| Onboarding 2 | Entered Launch Zone | A player with 0 runs is admitted to a queue zone |
| Onboarding 3 | Queue Confirmed | Their zone's countdown starts (or they join a zone already counting down) |
| Funnel `Queue` | Zone Entered, Size Chosen, Countdown Started, Teleport Started (field: party size) | From `PartyQueueSystem.OnQueueEvent`; each zone entry is a new session id |
| Custom | `TeleportFailed` | A player's teleport to the run fails for good |
| Funnel `Shop` | Purchase Prompted (step 1; fields: `Lobby`, `Product` or `Pass`), Purchase Granted (step 2) | A purchase prompt closes; a product's receipt is saved (a grant, or a gift sent or returned); a pass prompt closes as bought. Renumbered 2026-11-21, see below |

- **`CoinFlowAnalytics`** ([src/server-shared/Analytics/CoinFlowAnalytics.luau](../../src/server-shared/Analytics/CoinFlowAnalytics.luau)):
  logs every change in a player's Coins once, in both places, as an economy event
  with currency `Coins`.
  - It watches the balance in every profile snapshot
    (`PlayerDataService.OnSnapshotChanged`), so no path can be missed.
  - The code that changes the balance says why with `Tag(player, type, sku)` just
    before it publishes, or with `Explain` just after (class shop). A change nobody
    explains within `ECONOMY.REASON_GRACE_SECONDS` (5 s) is logged as `Other`.
  - `Baseline` records a loading profile's balance before waiting messages are
    applied, so coins that arrive that way are logged.
  - Reasons: `Gameplay` / `RunSettlement`, `TutorialReward`, `DailyReward`, `Quest`;
    `IAP` / the product key; `Code` / `Code`; `Gift` / `Gift`; `Shop` / the class id or
    `ClassReroll`.
  - The three older direct economy calls (currency `StarDust`) were removed.

Hooks added: `PartyQueueSystem.OnQueueEvent`, `ShopSystem.OnPurchaseGranted`
(`ClassShopSystem.OnClassBought` was removed on 2026-11-21 with the `ClassShop` funnel).

Differences from the spec:

- **Queue step 5, "Arrived", is not sent.** It needs a session id carried in the run
  route; onboarding step 4 covers arrival for new players.
- **The `Shop` funnel has two steps, and there is no `ClassShop` funnel** (since
  2026-11-21). The shop opens on the client and the spec adds no remote for analytics,
  so "Opened" and "Viewed" are not sent.
- **Economy events are logged when the new balance is published, not after the save
  is confirmed.** A change whose save later fails stays in memory and is saved by the
  autosave.
- **Code and gift SKUs are the constants `Code` and `Gift`,** not the code text or
  pack, to stay under the SKU limit.
- **The leader's Queue steps carry the chosen party size;** a joiner's carry the member
  count at that moment.

Review (a fresh Claude subagent): no blockers, and nothing that changes gameplay,
purchases or saved data. Fixed: coins applied from a waiting profile message were never
logged; the purchase reason was set after the save and could miss the 5 s window;
game-place purchases and gifts had no reason; reasons could be left waiting when no coins
moved (class or Lucky-only rewards, a free class); quest rollover pay had no reason.
Left: `TutorialProgressSystem`'s `pendingRewardEconomyEvent` flag no longer does
anything.

## Not built

- Queue step 5 and the shop's "Opened" and "Viewed" steps (see above).
- The older `MoonRun` and `MoonRunOpeningV4` funnels and `MoonOpening*` events are
  unchanged.

## Tests

[AnalyticsFunnelTests](../../src/server/Tests/AnalyticsFunnelTests.luau), run by
`node tools/expedition-integration/run-rules-tests.mjs AnalyticsFunnelTests AnalyticsLobbyTests`
(the second is [AnalyticsLobbyTests](../../src/lobby/server/Tests/AnalyticsLobbyTests.luau):
the coin tracker's rules and the lobby system): buckets,
day-mark crossing with rescue skips, the two step tables agreeing, the sender with a
fake service (Studio skip, left player, throwing service, rate limit), and the run
system across three fake runs.

## Not checked (verify)

- **Review:** a fresh Claude subagent found no blockers and no gameplay change. Fixed:
  the run-ending death was dropped, `GeneratorDestroyed` could never be reported, the
  last player leaving read as a wipe, the rate bucket could burst over the limit, and a
  stale death cause could be reused. Left as documented above: the solo quit, the
  intro's `Watched`, raid length including the cinematic, the two new-player
  definitions.
- Nothing was run in Studio or on a published server: no Studio was connected. The
  acceptance checks in the spec all need a published test universe and Creator Hub
  "View Events".
- ~~The `AnalyticsService` argument order was not re-checked against the API
  reference.~~ Checked on 2026-11-21: see the next section.

## API check and fixes (2026-11-21)

Every `AnalyticsService` call was compared with Roblox's API reference and analytics guides,
read from the official `Roblox/creator-docs` repo (commit `a23352b`, 2026-11-21):
`AnalyticsService.yaml`, `MarketplaceService.yaml`, and the `funnel-events`,
`custom-fields`, `custom-events`, `economy-events` and `event-types` guides.

- **Argument order and types match** for `LogOnboardingFunnelStepEvent`,
  `LogFunnelStepEvent`, `LogCustomEvent` and `LogEconomyEvent`, in `GameAnalytics` and in
  the older direct calls. Custom transaction types (`Code`, `Gift`) are allowed; `Shop`,
  `IAP` and `Gameplay` are Roblox's own names.
- **Fixed: field keys Roblox ignores.** Only `CustomField01`–`03` are kept; other keys
  are dropped silently (custom-fields guide). The older calls used `status`, `result`,
  `marker`, `outcome`, `store` and `setting`, and now use `CustomField01`:
  `RunRejoin*` ([RejoinSystem](../../src/lobby/server/Systems/RejoinSystem.luau),
  [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau)),
  `RunSaveConfirmedMilliseconds`
  ([RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau)),
  `TutorialSaveRetry`
  ([TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau)), and in
  [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau)
  `ProfileLoadMilliseconds` (`Ready` / `Failed`), `RunMessageSaveConfirmed` and the
  save-health events (`logSaveHealth` now takes one detail string).
- **Fixed: funnel filters use only the first step's fields** (funnel-events guide, "Use
  funnel filters"). Onboarding step 1 sends no fields, so the party size on later steps
  and step 5's `Skipped` / `Watched` never reach a chart. They are still sent but do
  nothing. The intro result is now the custom event `IntroFinished`, once per participant
  when the intro ends: value 1; fields `Skipped` or `Watched`, `FirstRun`, `Returning` or
  `Unknown` (profile not loaded), and the party size.
  [RunAnalyticsSystem.luau](../../src/server/Systems/RunAnalyticsSystem.luau)
- **Fixed: the `Shop` funnel.**
  - Renumbered to 1 Purchase Prompted, 2 Purchase Granted. With steps 3 and 4, Roblox
    counted the unseen steps 1–2 as done, so they always read 100%.
  - A product's prompt closes only when the player taps OK on the success message
    (`PromptProductPurchaseFinished` docs), usually after the receipt was saved. The old
    code then logged two sessions per purchase: a completed one and an abandoned one. Now
    a receipt and a prompt closed as bought are one purchase in either order, within
    `FUNNELS.Shop.MATCH_SECONDS` (120 s), matched **per developer product id**, oldest
    first. Per product because a player can close one prompt with OK and open another
    while the first receipt is still saving. `ShopSystem.OnPurchaseGranted` now passes the
    product id (the same id `PromptProductPurchaseFinished` reports), and grants for a
    player who has left are ignored, so no `Player` is kept.
  - A receipt with no open prompt (it came first, or was retried after a rejoin) logs
    step 2 in a new session; Roblox counts the skipped step 1 as done. It waits for its
    product's close only if no expired prompt for that product was dropped. A cancelled
    prompt always logs step 1 and leaves other waiting prompts alone.
  - Passes have no receipt, so a pass prompt closed as bought logs both steps. Before,
    every bought pass read as abandoned.
  - Gift receipts (sent, or returned to the buyer) now fire `ShopSystem.OnPurchaseGranted`,
    so a bought gift is a granted purchase.
- **Removed: the `ClassShop` funnel and `ClassShopSystem.OnClassBought`.** Only step 3 was
  ever logged, so it always read 100% and used one of the 10 funnel slots. Class
  purchases still show as `Coins` sinks with the class id (`CoinFlowAnalytics`).
- **Funnels in use:** onboarding, `MoonRun`, `MoonRunOpeningV4`, `Run`, `Queue`, `Shop`: 6
  of 10, or 7 if the live build still sends `MoonRunOpeningV3` (verify in Creator Hub).
- **Review** (a fresh Claude subagent): no blockers; the API calls match the docs. Fixed:
  one matching slot per player lost overlapping purchases (now per product), and a late
  grant could keep a `Player` after they left. Left, all analytics accuracy only:
  - A gift whose first save confirm timed out is confirmed on Roblox's retry through
    `ShopReceipts`' `confirmEarlier`, which finds no product key for a gift id and fires
    nothing, so that purchase stays at step 1. The buyer's "Sent" notice is also skipped
    there, which predates this change. **Fixed 2026-11-21** in the receipt path, together
    with the same gap for any receipt whose timed-out save landed late: see
    [LobbyShopSystem](LobbyShopSystem.md#callbacks-on-a-retry-2026-11-21). Roblox retries
    only on the buyer's rejoin or next purchase, so step 2 is logged at their next purchase
    in the same server; after a rejoin, or with no further purchase, it is still missing.
  - If Roblox runs one receipt twice at once, both calls can fire a grant and the second
    logs an extra session. Rare; predates this change. **Fixed 2026-11-21** by the same
    change: each receipt's callback fires once per server.
  - No published build sent the old four-step `Shop` funnel (published 2026-11-05, funnel
    built 2026-11-17, no publish logged since), so renumbering under the same name mixes
    no history.
  - A session that starts at step 2 relies on Roblox applying filters from it; the docs
    don't say. Both steps carry the same fields (verify in Creator Hub).
- **Checks:** `AnalyticsFunnelTests` 150 and `AnalyticsLobbyTests` 65 (the Shop matching
  cases rewritten, with overlapping products, one product twice and expiry);
  `ShopReceiptsTests` 93; class-shop profile tests 73; 71 of 72 `tools/*/run-*.mjs`
  runners pass. The failing one, `run-grinder-tests.mjs`, slices `EnemySystem.luau` text and stops
  in `CorpseRestore`; it reads no file this change touched. `luau-lsp analyze` reports
  nothing new in the changed files (TutorialProgressSystem's older errors and one in
  RunSessionSystem's `getNumberAttribute` remain). Still not run on a published server.

## Data Tapes (2026-11-18)

- Custom event `TapeFound` (`AnalyticsConfig.EVENTS`): once per tape per run, logged by
  [TapeSystem](TapeSystem.md) against the cache's opener (or one crew member if the opener has
  left). Value is the day; fields are the site type, the day band and the party size.
- Coin reason `Gameplay` / `Tape` (`ECONOMY.SKUS.Tape`): a tape's once-per-account Coins, paid
  straight into the saved balance during a run and tagged just before the grant.
  [TapeSystem.luau](../../src/server/Systems/TapeSystem.luau)

## Meteor deaths (2026-11-18)

`AnalyticsBuckets.DeathCause` now maps `Meteor`, set by
[MeteorShowerSystem](MeteorShowerSystem.md) just before an impact's damage, so `PlayerDeath`
reports it instead of `Other`. The showers' own events, `MeteorShower` and `MeteorNodeMined`,
are logged by MeteorShowerSystem. Source:
[AnalyticsBuckets](../../src/shared/Modules/AnalyticsBuckets.luau).

## Exploration phase 2 events (2026-11-20)

Three custom events in `AnalyticsConfig.EVENTS`, logged by their own systems through
[RunEventLog](../../src/server/Modules/RunEventLog.luau) (a reporter that prefers the named
player, then a living crew member, then any; nothing without a crew member). Spec:
[exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20).

| Event | Logged by | Against | Value | Fields |
|---|---|---|---|---|
| `BurrowerEncounter` | [BurrowerSystem](BurrowerSystem.md#analytics-and-sounds-2026-11-20), an ambush encounter's end | the miner who set it off | dives used | outcome (`Killed`, `PlayerDied`, `Escaped`, `Vanished`, `Ended`; an escaped Burrower set off again logs again), `Rock` or `Pocket`, day band |
| `NestDestroyed` | [NestSystem](NestSystem.md#analytics-and-the-tape-2026-11-20), the core's death | a crew member | day | party size, reinforcements landed, day band |
| `AirPocketUsed` | [LavaTubeSystem](LavaTubeSystem.md#step-6-tape-analytics-and-the-vent-hiss-2026-11-20), each refill | the refilled player | tank percent before | day band, party size |

`PlayerDeath`'s `Burrower` cause dates from step 2. All three are behind the sites flag in practice:
with it off there is no tube, no Nest and no occupied rock outside Studio debug commands.
