# Audit: meta-progression, lobby, monetization, analytics

Read-only audit, 2026-11-17, branch `codex/lobby-roster-balance-20261008` (working tree; `ShopSystem.luau` has a small uncommitted edit). Labels: **CODE** read in source or config, **DOC** stated in a doc and not verified, **INFERENCE** my reasoning. Nothing was run: no Studio, no tests. Lobby UI lives in the Studio place, so "UI exists" is DOC at best.

## 1. Saved data

One ProfileStore profile per player, store `HundredDaysMoon_PlayerData_v1`, key `Player_<userId>`, schema 3 (CODE `src/shared/Config/FoundationConfig.luau:5-7`). Studio uses the mock store (CODE `src/server-shared/Data/PlayerDataService.luau:88`). Template: `src/server-shared/Data/ProfileTemplate.luau:82-121`.

| Field | Written by (CODE) |
|---|---|
| `Currencies.StarDust` ("Coins") | Run settlement `ProfileMutationRules.luau:61`; tutorial grant `:93`; class buy `ClassRules.luau:145`; reroll `ClassRules.luau:277`; purchases, codes, gifts, daily rewards `ShopRules.luau:114-121`; quests `QuestRules.luau:115-121` |
| `Stats.RunsPlayed, Wins, BestDay, TotalAstronautsReturned, TotalEnemyKills` | Settlement only, `ProfileMutationRules.luau:62-68` |
| `Settings` (2 volumes, reduced motion, performance mode, camera shake) | `PlayerDataService.luau:604-636` |
| `Tutorial` (status, masks, reward state) | Game `TutorialProgressSystem`; `ProfileMutationRules.luau:97-148` |
| `Classes.Owned / Equipped / Revision` | Class shop `ClassRules.luau:126-188`; Day 7 grant `DailyRewardRules.luau:214` |
| `ClassShop` (personal daily stock) | `ClassRules.luau:248, 278` |
| `Unlocks` | Only a once-only grant ledger (`Grant:TutorialV1`), `ProfileMutationRules.luau:87-95`. Not an unlock tree |
| `RecentSettledRunIds`, `RecentAcknowledgedRunRecapIds`, `PendingRunRecap` | Settlement and lobby recap acknowledgement, `ProfileMutationRules.luau:29-85` |
| `Index` (33 entries, stage 1-2) | Game `IndexSystem.luau:115-128`; lobby mark-seen `IndexLobbySystem.luau:57` |
| `Shop` (Lucky Rerolls, starter bought, deal day, codes, receipt ids, gift state) | `ShopRules.luau:35-47`, via receipts, codes, gifts |
| `Quests` (day, progress, claimed) | Game `QuestProgress.luau:15-26`; lobby `QuestSystem.luau:89-131` |
| `DailyRewards` (NextDay, LastClaimDay, Weeks) | `DailyRewardRules.luau:187-241` |

No class levels, cosmetics, titles, badges or per-run history are saved.

## 2. Coins: sources and sinks

**Run formula (CODE).** There is none based on days or winning. A run pays only what the party picked up: `receipt.starDust = pendingStarDust` (`src/server/Systems/RunSettlementSystem.luau:172-182`). Only two calls award coins: a rescue (`RescueSystem.luau:758`) and a supply cache (`LootCacheSystem.luau:246`). Every participant gets the full award, not a split, times their own pass multiplier (`RunSessionSystem.luau:1082-1123`). A player who leaves keeps pending coins through a Departed receipt (`RunSettlementSystem.luau:314-332`).

| Source | Amount | Count per run | Ref (CODE) |
|---|---|---|---|
| Astronaut rescue | 25 | 7 max | `GameConfig.luau:3629-3630` |
| Field Cache | 15 | 10 (3 landers, 3 drill sites, 4 rovers) | `CacheCatalog.luau:54`; `POICatalog.luau:82-83, 100-101, 121-122, 205-232` |
| Expedition Cache | 30 | 3 | `CacheCatalog.luau:72`; `POICatalog.luau:157-180` |
| Crimson Cache | 50 | 3 | `CacheCatalog.luau:92`; `POICatalog.luau:136-137, 192, 242` |
| **Run ceiling** | **565** | (x2 pass 1,130; VIP 613; both 1,243) | `ShopRules.luau:754-777` |

Ceiling by generator level reached (POI reveal levels, `POICatalog.luau:29-139`; rescue sites `:93, 109, 129`): L2 70, L3 165, L4 385, L5 565. Infinite mode respawns only ore and food (`InfiniteModeSystem.luau:21-24`), so it pays no more.

| Other source | Amount | Ref (CODE) |
|---|---|---|
| Tutorial (once) | 50 | `FoundationConfig.luau:56` |
| Daily Rewards, per 7 claims | 1,100 coins + 6 Lucky (week 1, plus Pioneer class); 1,100 + 11 Lucky after | `DailyRewardConfig.luau:55-66` |
| Daily quests | 40 + 75 + 125 = 240 per day | `QuestConfig.luau:34` |
| Codes | `RELEASE` 150 coins, `MOON` 1 Lucky (placeholders) | `ShopCodes.luau:10, 16-19` |
| Robux coin packs | section 5 | |

**Sinks (CODE).** Five classes, 3,400 coins in total (`ClassConfig.luau:119-181`), and a 25-coin stock reroll (`ClassConfig.luau:225`). Nothing else spends coins.

**Run scenarios (INFERENCE).** Day reached does not set coins; exploration does. I tie days to generator level using the designers' own goal order: L3 before day 10, L4 before day 25, L5 before day 50 (CODE `FoundationConfig.luau:196-206`). Figures are ceilings with every reachable cache and rescue taken, no pass.

| Run ends | Assumed level | Coins | Runs for Salvager 100 | Medic or Scout 750 | Engineer or Security 900 | All five 3,400 |
|---|---|---|---|---|---|---|
| Day 5 | L2 | ≤70 | 2 | 11 | 13 | 49 |
| Day 30 | L4 | ≤385 | 1 | 2 | 3 | 9 |
| Day 100 (win) | L5 | ≤565 | 1 | 2 | 2 | 7 |

**Hours (INFERENCE, unmeasured).** A day is 120 s (CODE `GameConfig.luau:254`); the timer stops during raids (`:262`); a raid comes every 2 day cycles (`:1581`). The day counter advances by `1 + astronauts rescued` at each boundary (CODE `DayCycle.luau:89`), so 7 rescues make each 120 s worth 8 days. Day 100 is 198 minutes of timer with no rescues and well under an hour with all 7. Assuming 350-550 coins per hour: Salvager about 20 minutes, a 750 class 1.5-2 h, a 900 class 2-2.5 h, all five 6-10 h. Logins and quests give up to about 2,900 coins in week one with no run coins at all, so most players own every class in one to two weeks, and coins then have no use.

## 3. Classes

CODE `src/shared/Config/ClassConfig.luau:96-204`. All start with the same kit, one Ration Bar.

| Class (display) | Cost | Effect | In stock per day (normal / Lucky) |
|---|---|---|---|
| Astronaut (Recruit) | 0 | none | always |
| Prospector (Salvager) | 100 | +15% mining, hunger +10% | 50% / 90% |
| Medic | 750 | heals crew 1 HP per 2 s within 10 studs after 10 s unhurt; -10% mining | 35% / 75% |
| Scout | 750 | +8% speed, -10% max health | 35% / 75% |
| Engineer | 900 | fuel deposits +15%, -10% mining | 25% / 60% |
| Security | 900 | +10% melee, -8% speed | 25% / 60% |
| Pioneer | Daily Day 7 only | -15% oxygen use, +5% speed, no drawback | never in shop |

- **Stock (CODE):** personal, saved, rolled once per UTC day (`ClassConfig.luau:224-233`; `ClassStockRules.luau:51-59`). A class can be bought only while in stock (`ClassRules.luau:258-265`). Reroll costs 25 coins; a Lucky Reroll costs one token and uses the higher odds (`ClassRules.luau:267-280`). Where paid random items are banned, rerolls are refused and every class is buyable (`ClassRules.luau:230-232, 252-254`). Odds are shown in the menu (`ClassMenuView.luau:532-538`).
- **Live in runs (CODE):** each modifier is read by its system (`MiningSystem.luau:422`, `HungerSystem.luau:159`, `ShieldGenerator.luau:1000`, `SprintSystem.luau:77`, `MeleeSystem.luau:395`, `Oxygen.luau:195`, `ExpeditionClassState.luau:57`; Medic tick `ClassSystem.luau:73-120`).
- **No levels or mastery (CODE):** `Classes` holds only Owned, Equipped, Revision (`ProfileTemplate.luau:52-56`).
- **Verdict (INFERENCE):** small stat changes of 5-15%. Only the Medic changes behaviour. The free Pioneer beats the 750-coin Scout: speed with no drawback.

## 4. What a 20-run player has

- **Has (CODE):** coins, up to 6 more classes, Lucky Rerolls, 5 lifetime stats, Index entries, a best-day number over their head in the lobby (`LobbyBestDayTagController.luau:62-68`), a leaderboard row if in the top 100.
- **Does not have:** permanent power beyond class percentages, an unlock tree, cosmetics, titles, badges, prestige, class mastery (CODE: none in `ProfileTemplate.luau`; no `BadgeService` anywhere in `src/`).
- **Goals after the first win:** Infinite mode on pads 5-6 (CODE `GameConfig.luau:105`), open to everyone with no win required (`PartyQueueSystem.luau:441-449`); it shares `BestDay`, and a wipe after day 100 counts as a win (`RunModeRules.luau:71-73`). Beyond that, leaderboard rank and Index completion, which pays nothing. No authored long-term goal (INFERENCE).

## 5. Shop and monetization

Catalog CODE `src/shared/Config/ShopConfig.luau:72-233`; `ENABLED = true` (`:236`). `basePrice` is the dashboard price; the shown price is read live.

| Item | Robux | Grants |
|---|---|---|
| Starter Pack (once) | 99 | 750 coins + 3 Lucky |
| Daily Deal (one of four, rotates by UTC day) | 49 or 99 | 300 coins; 5 Lucky; 650 coins; 400 coins + 2 Lucky |
| Pouch / Supply Crate / Cargo Pod / Freighter / ISS Shipment | 49 / 99 / 249 / 499 / 999 | 125 / 275 / 750 / 1,600 / 3,400 coins |
| Lucky x1 / x5 / x15 | 29 / 119 / 299 | Lucky Rerolls |
| 2x Coins pass | 349 | run coins x2 |
| VIP pass | 249 | run coins x1.1; "gold VIP tag" |
| +1 Bracelet Slot pass | 199 | one more storage slot on every bracelet tier (`SackSystem.luau:149`) |

- **Pay to win (INFERENCE):** the bracelet slot is the only direct in-run advantage. The coin passes speed up class unlocks. Lucky Rerolls are a paid random item, gated by `PolicyService` (CODE `ShopPolicy.luau:28-30`).
- **Spend ceiling (INFERENCE):** ISS Shipment's 3,400 coins equals the price of all five classes. After that and three passes (797 R$) there is nothing left to buy.
- **Prices (CODE):** read at runtime with `GetProductInfoAsync` (`ShopController.luau:192-220`). Hard-coded copy still quotes prices and discounts: "Usually 119 Robux", "18% OFF", "+36%" (`ShopConfig.luau:99, 138-199`).
- **ProcessReceipt (CODE):** one handler set in both places (`ShopReceipts.luau:294-303`; `ShopSystem.luau:355`; `ShopReceiptSystem.luau:28`). Grants once per `PurchaseId`, returns `PurchaseGranted` only after a confirmed save (`ShopReceipts.luau:79-134`), unknown ids stay `NotProcessedYet` (`:107-108`).
- **Codes (CODE):** server-only list, 5 tries per 60 s (`ShopConfig.luau:259-265`; `ShopSystem.luau:276-343`). Changing codes needs a publish.
- **Gifting (CODE):** fully coded, but all 12 gift product ids are 0, so the button is hidden and the server refuses (`ShopConfig.luau:42-55`; `ShopSystem.luau:193`). The recipient must be in the same lobby server (`:223-227`).
- **In-run purchases:** none. No revive or continue; the only purchase prompts are in the lobby (`ShopController.luau:484, 502, 822`).
- **Doc vs code:** the spec says the name tag shows a VIP marker (DOC `docs/specs/lobby-shop.md:395`) and VIP gets a bigger daily reward (`:122`). No client code reads `ShopPass_VIP` (CODE: only `ShopConfig.luau:220` and server code), and the daily claim takes no pass input (`DailyRewardRules.luau:187`). The pass text sells the tag (`ShopConfig.luau:219`).
- **Untested (DOC):** a real purchase end to end, a coin award with passes, the bracelet slot on rejoin (`docs/systems/LobbyShopSystem.md:255-259`).

## 6. Recurring hooks

| Hook | State (CODE unless noted) |
|---|---|
| Daily Rewards | 7-day track, one claim per UTC day; a missed day pauses, nothing resets (`DailyRewardRules.luau:202-232`). Amounts in section 2 |
| Daily quests | 3 per day, one per tier, picked by user id and day from 12 (`QuestRules.luau:69-83`; pool `QuestConfig.luau:36-49`). Progress in runs, claim in lobby; finished unclaimed quests auto-pay at rollover (`QuestRules.luau:129-152`) |
| Leaderboards | Wins, Best Day, Aliens Defeated; global, all-time, top 100, 120 s refresh (`LeaderboardConfig.luau:39-47`). No weekly or seasonal board. Code-built stand-in until the artist template ships (`:86-88`). First live read and write unverified (DOC `docs/systems/LeaderboardSystem.md:120`) |
| Index | 9 ores, 21 items and foods, 3 aliens (`IndexConfig.luau:48-110`). No completion reward in code. No lobby button yet (DOC `docs/systems/LobbyHUDController.md:167-170`; CODE `LobbyHUDConfig.luau:27-34` lists no Index button) |
| Badges, experience notifications, events, seasons, remote config | None. No `BadgeService`, `ExperienceNotificationService` or `ConfigService` in `src/`. Only time-limited pieces: code `expiresAt` (`ShopRules.luau:424`) and the deal rotation (`:279-282`) |

## 7. Lobby flow and social

- **Queue (CODE):** 6 pads; the first player in becomes leader and picks size 1-6; the pad opens to anyone in that lobby server; 20 s countdown, 3x faster when full (`GameConfig.luau:90-117`; `PartyQueueSystem.luau:862-934`). Leader can remove members (`:1021-1033`). The party teleports to a reserved server (`:686-803`).
- **Matching:** no cross-server matchmaking and no friends-only lock. Strangers join by walking onto an open pad. Solo is allowed.
- **Private servers:** no handling in code.
- **Invites (CODE):** a HUD button calls `SocialService:PromptGameInvite` with a message only (`LobbyHUDController.luau:419-456`). No join-a-friend's-run path.
- **Rejoin is retired (CODE):** new routes use protocol 3, above the legacy rejoin limit of 2 (`FoundationConfig.luau:386-387`; `RunRouteRules.luau:144-146`). A rejoin attempt is rejected (`RunSessionSystem.luau:584-587`; `RejoinSystem.luau:313-316`). A disconnect ends that player's run.
- **Shown about others:** best-day tag within 72 studs (`GameConfig.luau:231-238`), the three boards, class badge in the party roster (`GameConfig.luau:203-204`).

## 8. Analytics

All calls are server-side and skipped in Studio.

| Call | Event | Where (CODE) |
|---|---|---|
| Onboarding funnel | 5 steps, Joined Expedition to Own Bracelet Craft | `OnboardingAnalyticsSystem.luau:146`; steps `GameConfig.luau:509-515` |
| Recurring funnel | `MoonRunOpeningV4`, 5 steps | `OnboardingAnalyticsSystem.luau:163` |
| Recurring funnel | `MoonRun`: RunStarted, RunDataSealed, PartyReturn, no fields | `RunSettlementSystem.luau:130, 155, 254, 338` |
| Economy source | `StarDust` / `RunSettlement` | `RunSettlementSystem.luau:141`; `PlayerDataService.luau:884` |
| Economy source | `StarDust` / `TutorialReward` | `TutorialProgressSystem.luau:255` |
| Custom | Opening actions, combat, hints (`MoonOpening*`, `MoonGuidanceV4Cue`) | `OnboardingAnalyticsSystem.luau:194` |
| Custom | Save and load health (`ProfileLoadMilliseconds`, `RunSaveConfirmedMilliseconds` with result, retries) | `PlayerDataService.luau:124, 895, 978`; `RunSettlementSystem.luau:152, 280` |
| Custom | `RunRejoin*` | `RejoinSystem.luau:56`; `RunSessionSystem.luau:104` |

| Wanted | Status |
|---|---|
| Onboarding funnel | Present, game place only; no lobby steps |
| Run start | Present, without mode, class or party size |
| Run end with day and cause | **Missing.** Only Won/Lost/Departed on a latency event |
| Raid outcome | **Missing** past the opening raid |
| Death cause | **Missing** (only a `FirstDeath` milestone, `OnboardingAnalyticsSystem.luau:501-503`) |
| Shop funnel | **Missing.** No calls in any shop or class-shop file |
| Economy sources | Partial: no daily, quest, code, Robux or gift sources |
| Economy sinks | **Missing.** Class buys and rerolls are not logged |
| Party size | Only as a field on onboarding steps (`OnboardingAnalyticsSystem.luau:128-133`) |

## 9. Implementation status

"UI in repo" means the UI tree is version-controlled. Lobby screens are bound by name from the Studio place.

| Feature | Spec | Server | Client code | UI in repo | Enabled | Tests / playtest |
|---|---|---|---|---|---|---|
| Player data, settlement | n/a | built | n/a | n/a | yes | rules tests exist; published path (verify) |
| Class shop | approved | built | built | Oct snapshot only (`assets/ui/lobby-authored-2026-10-13`) | yes | rules tests; phone (verify, DOC) |
| Robux shop | approved (`lobby-shop.md:3`) | built | built | no | yes | rules tests; no real purchase (DOC) |
| Gifting | approved | built | built | no | **off, ids 0** | never played (DOC `session-log.md` 2026-11-07) |
| Codes | in shop spec | built | built | no | yes, placeholder codes | rules tests |
| Daily Rewards | approved | built | built | no | yes | rules tests; phone (verify, DOC) |
| Daily quests | approved | built, both places | built | no | yes | rules tests |
| Leaderboards | approved | built | server-drawn | stand-in in code | yes | live path unverified (DOC) |
| Index | approved | built | built | models yes, screen no | on, **no lobby button** (DOC) | rules tests |
| Best-day tag | n/a | attribute | built | template stub | yes | formatter test |
| VIP tag | in shop spec | attribute set | **not built** | no | sold | none |
| Party queue | n/a | built | built | legacy json only (`src/studio-ui`) | yes | published teleport (verify, DOC) |
| Rejoin | n/a | built | built | n/a | **retired for new runs** | n/a |
| Infinite mode | approved, built | built | built | n/a | yes | rules tests |
| Lobby settings | approved, built | shared | built | no | yes | phone (verify, DOC) |
| Invite | n/a | n/a | built | no | yes | real invite not checked (DOC) |
| Badges, notifications, events | none | none | none | none | no | none |

## 10. Unfinished or risky for launch

1. **Coins ignore days and wins** (CODE, section 2). Reaching day 100 pays nothing extra, and a run cannot pay over 565.
2. **Economy has a hard end** (INFERENCE): 3,400 coins of sinks against up to 240 a day from quests and 1,100 a week from logins.
3. **VIP sells a tag that does not exist** (CODE, section 5).
4. **Game-pass trust** (CODE `PassOwnership.luau:132-148`): a pass is treated as owned for the session from `PromptGamePassPurchaseFinished` alone. The comment says a client can't fake it; that is unverified here and community reports have claimed otherwise. Re-check with `UserOwnsGamePassAsync` (INFERENCE, verify).
5. **Placeholders (CODE):** launch codes (`ShopCodes.luau:10`); gift ids 0; the four deals share one icon (`ShopConfig.luau:90-120`); leaderboard stand-in.
6. **Hard-coded ids (CODE):** one pair of place ids (`GameConfig.luau:85-88`) and one set of product and pass ids. A separate test universe would need its own (INFERENCE).
7. **Rescue day bonus** (CODE `DayCycle.luau:89`) inflates Best Day and shortens "100 days"; Infinite shares the same board, so normal players cannot rank on Best Day (INFERENCE).
8. **Leavers** (CODE): no rejoin, and a Departed player keeps coins while idle party members earn full shares. Combined with open pads this invites leeching (INFERENCE).
9. **No lobby or shop analytics** (section 8): launch pricing and funnel decisions would be blind.
10. **Lobby UI is not version-controlled** (CODE: no shop, daily, quest, HUD or index UI files under `assets/ui`); several entries say "done once the human saves the lobby place" (DOC `docs/session-log.md` 2026-11-08).
11. **Published-server paths unverified** (DOC): purchases, pass effects, lobby-to-game teleport (`docs/systems/LobbyPartyQueueSystem.md:69`), leaderboard writes.
