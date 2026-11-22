# Economy rebalance: slower coins, class emblems, Index coins

**Status:** approved as written (human, chat, 2026-11-22: "Approve as written"). Parts 2 and 3
are built (see [Built](#built-2026-11-22)). Part 1's emblems were approved from the contact sheet
("Yes, upload them", 2026-11-22), uploaded and set in `ClassConfig`
([class-emblems](../assets/class-emblems.md)).

**Asked (human, chat, 2026-11-22):** "I want players to actually want to buy the dev products
and stuff so first of all add icons for all the classes like the pioneer class icon, then make
it harder to get coins. It should take a few runs to save up for a class. Make it so that
clicking on a newly unlocked index gives you like 5 coins or something."

## Goal

1. Every class gets a coloured shield emblem in the style of the Pioneer's.
2. Coins come about half as fast, so a mid-price class takes about six runs to save for
   instead of about three. Coin packs and passes then save more play time, so they are worth
   more to the player.
3. Opening a NEW Index card pays 5 coins.

Class prices, coin packs, passes and Robux prices don't change. Existing balances are kept.

## Part 1: class emblems

### Today

Six classes use the old flat white silhouettes
([CLASS_INTEGRATION](../CLASS_INTEGRATION.md) "white class icons"). The Pioneer uses the gold
shield emblem drawn for Daily Rewards
([daily-pioneer-emblem.svg](../../assets/ui/icons/daily/daily-pioneer-emblem.svg),
[ClassConfig](../../src/shared/Config/ClassConfig.luau) `Pioneer.icon`).

Every screen reads `ClassConfig.DEFINITIONS[id].icon`, so swapping the ids updates all of them:
- the class menu row, `PlayerIcon` ([ClassMenuView:495](../../src/lobby/client/UI/ClassMenuView.luau));
- the party menu member cards, `ClassIcon`, 32 px when compact
  ([PartyMenuPresentation:217](../../src/lobby/client/UI/PartyMenuPresentation.luau));
- the class kit preview, which falls back to the class icon (`foodKit` in ClassConfig).

Correction (2026-11-22, while building): only the class menu row is drawn today.
`PartyMenuPresentation.RenderMember` has no caller (its retained templates are unused and the
live party screens show no class icons), and nothing reads `startingItem.icon`.

### Design

Same 256 x 256 shield, dark outline and stroke weights as the Pioneer, so the set reads as one
family. The **rim colour shows the price tier** (a rarity colour), and the **field and symbol
show the class**. Gold and the sparkles stay the Pioneer's alone, so the earned class still
looks the rarest.

| Class | Price | Rim (tier) | Field | Symbol |
|---|---|---|---|---|
| Recruit | Free | Steel grey (common) | Slate blue | Plain astronaut helmet |
| Salvager | 100 | Green (uncommon) | Rock brown | Pickaxe over an ore chunk |
| Medic | 750 | Blue (rare) | Red | White cross with a heartbeat line |
| Scout | 750 | Blue (rare) | Teal | Binoculars over a moon horizon |
| Engineer | 900 | Purple (epic) | Navy | Wrench crossed with a glowing fuel cell |
| Security | 900 | Purple (epic) | Dark red | Visored helmet with a star badge |
| Pioneer | Day 7 | Gold (legendary), unchanged | Royal blue | Unchanged |

Symbols are bold, with few details, so they still read at 32 px.

### How

1. A script, `tools/ui/class_emblems.mjs`, writes the six SVGs to `assets/ui/icons/classes/`,
   reusing the Pioneer's shield paths, plus 256 px PNGs.
2. A contact sheet shows all seven at 256, 48 and 32 px. **You approve it before anything is
   uploaded** (free; no ForgeGUI credits).
3. Upload the PNGs, put the ids in `ClassConfig` (`icon` and the `foodKit` fallback), and record
   them in a short brief, `docs/assets/class-emblems.md`.

## Part 2: slower coins

### Where coins come from today

| Source | Now | Where |
|---|---|---|
| Rescue, each (up to 7 a run) | 25 | `GameConfig.RESCUE.REWARD_STARDUST` |
| Field Cache, Probe Cache (11 sites) | 15 | `CacheCatalog` |
| Expedition Cache (Lava Tube, Habitat, Relay, Mass Driver) | 30 | `CacheCatalog` |
| Crimson Cache (Nest, Containment, 2 Impact Anomalies) | 50 | `CacheCatalog` |
| Signal Beacon success | 30 | `SignalBeaconConfig.REWARD.COINS` |
| Data Tape, first find per account (11) | 10 | `TapeCatalog.COIN_REWARD` |
| Tutorial, once | 50 | tutorial reward |
| Daily quests, Easy / Medium / Hard | 40 / 75 / 125 | `QuestConfig.REWARDS` |
| Daily Rewards coins, days 1 / 3 / 5 / 7 | 100 / 200 / 300 / 500 | `DailyRewardConfig.DAYS` |
| Daily Rewards Lucky Rerolls, days 2 / 4 / 6 / 7 (repeat weeks) | 1 / 2 / 3 / 5 | `DailyRewardConfig.DAYS` |
| Code `RELEASE`, once | 150 | `ShopCodes` |

Run coins go to every participant in full (not split), and the 2x Coins and VIP passes multiply
them ([RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau)
`AwardPendingStarDust`).

### Proposed

| Source | Now | Proposed |
|---|---|---|
| Rescue, each | 25 | **15** |
| Field and Probe Cache | 15 | **8** |
| Expedition Cache | 30 | **15** |
| Crimson Cache | 50 | **25** |
| Signal Beacon | 30 | **15** |
| Daily quests | 40 / 75 / 125 | **15 / 30 / 50** |
| Daily Rewards coins | 100 / 200 / 300 / 500 | **50 / 75 / 100 / 200** |
| Daily Rewards Lucky Rerolls | 1 / 2 / 3 / 5 | **1 / 1 / 2 / 3** |
| Index card opened (new, Part 3) | none | **5** |
| Tapes, tutorial, `RELEASE` code | 10 / 50 / 150 | unchanged (one-time) |
| Normal stock reroll (a sink) | 25 | unchanged |

Run payouts drop by about half; lobby freebies drop more (quests to 40%, the Daily Rewards
week from 1,100 to 425 coins). Free Lucky Rerolls fall from 11 to 7 a week (4 in the first
week, with the Pioneer), because each one is a free copy of a 29 R$ product. Lucky icons move to
match the new counts (the icons already exist).

### Why prices stay

Class prices are matched to the coin packs: a Medic or Scout is the Cargo Pod (750, 249 R$),
and all five paid classes are exactly the ISS Shipment (3,400, 999 R$)
([lobby-shop spec](lobby-shop.md#coin-packs)). Raising prices would make each class cost more
Robux without making packs any more attractive. Slowing the earn rate keeps "one Medic = one
Cargo Pod" and makes that pack save twice the play time.

### Expected pace (estimates)

Most coin available per run, by the generator level reached, if every site in range is looted
and every astronaut delivered (beacons extra):

| Level reached | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Now | 15 | 85 | 210 | 480 | 660 |
| Proposed | 8 | 47 | 116 | 263 | 353 |

A "regular" player: 3 runs a day that reach level 3 and loot about two-thirds of it (about
140 coins now, 75 proposed), all three quests, and the daily login.

| Goal | Now | Proposed | Proposed with 2x Coins |
|---|---|---|---|
| Salvager (100) | first run | first run (tutorial + code pay it) | first run |
| Medic or Scout (750) | about 3 runs | **about 6 runs (2 days)** | about 4 runs |
| Engineer or Security (900) | about 3–4 runs | **about 7 runs** | about 4–5 runs |
| All five paid classes (3,400) | about 12 runs | about 27 runs (9 days) | about 17 runs |

A strong player (level-4 runs) gets a Medic in about 3 runs; a casual one (2 runs a day, one
quest) in about 6. These are worked from site counts in
[POICatalog](../../src/shared/Config/POICatalog.luau), not measured: there is no live data on
coins per run yet (verify after release with the Coins sources in the Economy analytics,
[analytics-funnel](analytics-funnel.md), and retune).

## Part 3: 5 coins for a NEW Index card

### Rule

Opening a card that shows **NEW** pays 5 coins, once per entry per stage. So:
- every ore, item and tape pays once when its card is first opened;
- an alien pays when first met, and again when its card turns NEW after the first kill;
- tapes still pay their 10 coins on find, plus 5 when the card is opened;
- cards already opened before this ships pay nothing; cards still NEW pay when opened.

About 47 NEW cards exist today (9 ores, 17 items, 5 aliens with two stages, 11 tapes), so this
is at most about 235 coins over a player's lifetime, paid out as they explore
([IndexConfig](../../src/shared/Config/IndexConfig.luau), [TapeCatalog](../../src/shared/Config/TapeCatalog.luau)).
The 2x Coins pass doesn't apply (it covers run coins only).

### Server (lobby)

[IndexLobbySystem](../../src/lobby/server/Systems/IndexLobbySystem.luau) `markSeen` already
checks the id's type, length, that it is in the catalog, profile readiness and the
`GameConfig.NETWORK` rate limit. New:
- Pay only when `IndexRules.MarkSeen` returns true: the entry exists (so it was discovered) and
  was NEW. Clearing NEW and paying happen in one non-yielding profile mutation (a new
  `PlayerDataService` helper), so they always save together.
- Pay through the once-only grant ledger, id `Index:<entryId>:<stage>`
  (`ProfileMutationRules.GrantStarDustOnce`, as tapes do), so a replayed or spammed request can
  never pay twice.
- Tag the change for `CoinFlowAnalytics` as an Index reward, so it shows as its own Coins source.
- No forced save. A crash before the autosave loses the cleared NEW tag and the coins together,
  so the card shows NEW again and pays once.
- Dev runs already record no Index entries ([IndexSystem](../../src/server/Systems/IndexSystem.luau)),
  so they can't create paid cards.

### Remote

New `IndexReward { entryId: string, coins: uint16 }`, lobby server to the owner only, sent after
a grant, so the client shows coins the server actually paid. No new client-to-server remote.

### Client (lobby)

- [IndexController](../../src/lobby/client/Controllers/IndexController.luau): on
  `IndexReward`, a "+5" with the coin icon rises and fades over the entry panel (about 0.6 s;
  timings in `IndexConfig`; non-interactive, so it never blocks taps or scrolling; reduced
  motion shows it without the rise). The LobbyHUD coin count updates from the `StarDust`
  attribute as it already does.
- The NEW tag gains a small coin and "+5", so players can see NEW cards pay. The Index screens
  are code-built ([IndexLayout](../../src/lobby/client/UI/IndexLayout.luau)), and this adds to
  the tag without changing the layout.

## Data saved

No schema change. New ledger keys in `Unlocks`: `Grant:Index:<entryId>:<stage>` (under 40
characters each). Balances, class ownership and saved stock are untouched.

## Config keys

| Key | Change |
|---|---|
| `GameConfig.RESCUE.REWARD_STARDUST` | 25 → 15 |
| `CacheCatalog.DEFINITIONS.*.starDust` | Field and Probe 8, Expedition 15, Crimson 25 (pod stays 0) |
| `SignalBeaconConfig.REWARD.COINS` | 30 → 15 |
| `QuestConfig.REWARDS` | 15 / 30 / 50 |
| `DailyRewardConfig.DAYS` | coins and Lucky counts above; Lucky icons to match |
| `IndexConfig.REWARD` (new) | `COINS = 5`, `GRANT_ID_PREFIX = "Index:"`, pop timings and text |
| `ClassConfig.DEFINITIONS.*.icon` | the six emblem ids |
| `ShopConfig.PASSES.TwoTimesCoins.descText` | "Doubles the coins you earn in runs." (beacons are doubled too; the old text named only rescues and caches) |

## Build order

1. Emblem contact sheet, then your approval, then upload and `ClassConfig`. Review: none.
2. Payout numbers and the tests that assert them. Review: full, together with step 3.
3. Index reward: helper, grant, packet, pop, NEW tag, tests.
4. Docs: `DESIGN.md` "Economy", the system notes touched, the lobby-shop spec's earning line,
   session log.

Publish both places together: run payouts live in the game place, quests, Daily Rewards and the
Index in the lobby.

## Acceptance checks

- **Rules tests** (`run-rules-tests.mjs`) pass, with new cases: a NEW entry pays 5 once; a seen
  entry, an unknown id or an undiscovered id pays nothing; an alien's Defeated stage pays a
  second time; a repeated request pays nothing.
- **Game place** (Studio, fast mode): a rescue shows "+15 COINS"; `OpenCache` at a field, an
  expedition and a crimson site pays 8, 15 and 25; `CompleteBeacon` pays 15; the run recap's
  "Coins earned" matches the sum.
- **Lobby** (Studio): quests show and pay 15 / 30 / 50; the Daily Rewards track shows the new
  amounts and Lucky icons; opening a NEW card adds exactly 5 and shows the pop, reopening adds
  0, rejoining keeps both, and spamming the same card pays once.
- **Emblems:** class menu list and details, and the party menu, at phone (844 x 390), tablet and
  desktop sizes; each emblem is readable at 32 px.
- **Touch:** on the phone size, tapping a NEW card pays and the pop doesn't block the next tap
  or a scroll.

## Decisions for you

1. **Pace:** a Medic in about 6 runs for a regular player (twice today's time). Right, or
   faster or slower? Every number above scales from this.
2. **Daily Rewards:** cut the week from 1,100 to 425 coins and free Lucky Rerolls from 11 to 7?
   This changes the track you approved on 2026-11-08.
3. **Index:** pay per NEW tag (aliens twice, tapes on top of their find reward), as above?
4. **Emblems:** rim colour by price tier, with gold kept for the Pioneer?

## Not in this spec (ideas for a later one)

- In the class menu, a class you can't afford could show "NEED 320 MORE" and open the
  smallest coin pack that covers it, through the existing
  [ShopLink](../../src/lobby/client/Modules/ShopLink.luau).
- The run recap could show what 2x Coins would have added ("+78 with 2x Coins").
- A run-end payout by day reached, which would reward surviving over looting
  (see the knowledge base's "milestone days" idea).

## Sources

[ShopConfig](../../src/shared/Config/ShopConfig.luau), [ClassConfig](../../src/shared/Config/ClassConfig.luau),
[QuestConfig](../../src/shared/Config/QuestConfig.luau), [DailyRewardConfig](../../src/shared/Config/DailyRewardConfig.luau),
[CacheCatalog](../../src/shared/Config/CacheCatalog.luau), [POICatalog](../../src/shared/Config/POICatalog.luau),
[SignalBeaconConfig](../../src/shared/Config/SignalBeaconConfig.luau), [TapeCatalog](../../src/shared/Config/TapeCatalog.luau),
`GameConfig.RESCUE`, [IndexRules](../../src/shared/Modules/IndexRules.luau),
[ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau),
[IndexSystem note](../systems/IndexSystem.md), [LobbyClassShopSystem note](../systems/LobbyClassShopSystem.md),
[lobby-shop spec](lobby-shop.md), [lobby-daily-rewards spec](lobby-daily-rewards.md), chat 2026-11-22.

## Built (2026-11-22)

- **Part 2:** every number in "Proposed" is in config: `GameConfig.RESCUE.REWARD_STARDUST` 15,
  `CacheCatalog` 8 / 15 / 25, `SignalBeaconConfig.REWARD.COINS` 15, `QuestConfig.REWARDS`
  15 / 30 / 50, `DailyRewardConfig.DAYS` (Lucky icons follow the counts), and the 2x Coins
  pass text. Tests that asserted the old numbers now read config or the new values
  (`DailyRewardRulesTests`, `CrashedProbeTests`, the two HUD notification tests).
- **Part 3:** `ProfileMutationRules.MarkIndexSeen` clears NEW and pays through the ledger in one
  call; `PlayerDataService.MarkIndexSeen` wraps it; `IndexLobbySystem` tags the coin change
  (`AnalyticsConfig.ECONOMY.SKUS.IndexEntry`), publishes the snapshot and sends `IndexReward`.
  The pop shows only over the entry that was paid for; a newer pop replaces an older one
  (review). Studio only: `IndexConfig.STUDIO_DISCOVER_ATTRIBUTE` marks an entry NEW in the live
  profile, because Studio profiles are empty mocks.
- **Studio (2026-11-22, the tester owns 2x Coins and VIP, so x2.2):** game place, the Crashed
  Probe's cache raised pending coins 0 → 17 (8 × 2.2) and a finished Signal Beacon 0 → 33
  (15 × 2.2). Lobby: Coal's NEW card paid 5, a second open, an undiscovered card and a made-up id
  paid 0, the Sword Alien paid 5 when met and 5 more after its Defeated stage, and the client
  received `IndexReward`. The built NEW badge holds "NEW", the coin and "+5".
- **Not verified:** the pop and the badge on screen (Studio's screen can't be captured or tapped
  here), a real phone, a quest claim and a Daily Rewards claim in Play (both covered by their
  rules tests and the config read in Studio).

### Open

- **Restricted regions** (review): where paid random items are banned, Daily Rewards' Lucky days
  pay 75 coins per reroll (`ShopConfig.LUCKY_COIN_VALUE`, unchanged), so their first week is 725
  coins against 425 coins and 4 Lucky Rerolls elsewhere, and Day 6 (150) outpays Day 5 (100). It
  is the same value at the shop's Robux rate. Changing it needs its own daily conversion, since
  the 75 also converts pack purchases. (decide)
- An alien first seen at its Defeated stage (killed before it was ever met) has one NEW card, so it
  pays 5, not 10.
