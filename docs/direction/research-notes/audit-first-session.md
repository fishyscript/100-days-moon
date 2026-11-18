# First-session audit: joining to the end of the first real raid

**Method.** Read-only source audit, 2026-11-17, branch `codex/lobby-roster-balance-20261008`. Nothing was run in Studio, on a phone or on a published server. Every duration is a sum of config values. Labels: **CODE** (read in source or config; the default when a line has no label), **DOC** (a doc says so), **INFERENCE** (my reasoning).

**Path legend.** GC = `src/shared/Config/GameConfig.luau` · HC = `src/shared/Config/HUDConfig.luau` · FC = `src/shared/Config/FoundationConfig.luau` · RIC = `src/shared/Config/RunIntroConfig.luau` · ROS = `src/server/Systems/RunOpeningSystem.luau` · ROR = `src/shared/Modules/RunOpeningRules.luau` · RIS = `src/server/Systems/RunIntroSystem.luau` · RD = `src/server/Systems/RaidDirector.luau` · SG = `src/server/Systems/ShieldGenerator.luau` · OAS = `src/server/Systems/OnboardingAnalyticsSystem.luau` · PQS = `src/lobby/server/Systems/PartyQueueSystem.luau` · AG = `src/shared/UI/Foundation/AdaptiveGuidance.luau` · OCA = `src/shared/Modules/OpeningCueArbiter.luau`. Bare file names: `RunState.luau` is in `src/server/Systems/`, `MiningConfig.luau` and `DailyRewardConfig.luau` in `src/shared/Config/`, the rest in `src/shared/Modules/`.

## 1. Lobby, first join

- **What shows.** Six HUD buttons: Shop, Quest, Daily, Invite, Coins, Settings (`src/shared/Config/LobbyHUDConfig.luau:27-34`).
- **Forced UI.** Daily Rewards opens itself 2 s after joining when a claim is waiting, once per session (`src/lobby/client/Controllers/DailyRewardsController.luau:277-295, 310-317`; `src/shared/Config/DailyRewardConfig.luau:132-133`). INFERENCE: a new profile always has a claim, so it covers the screen on first join. Day 1 pays 100 coins (`DailyRewardConfig.luau:56`). No class-shop or other forced screen was found.
- **No "how do I start" pointer.** `src/lobby/client` has no guidance code; a search for hint, tutorial, arrow and guide found only the Index screen's hint (`src/lobby/client/UI/IndexLayout.luau:419-424`). The lobby tutorial system only publishes saved status (DOC `docs/systems/LobbyTutorialStatusSystem.md:5`). The only run-start signal in code is the zone billboard text `AVAILABLE` or `INFINITE` (GC:101, 106). Signage authored in the place file is not in the repo (unverified).
- **Starting a run.** Six zones (GC:93). Walking into an Available zone makes that player leader (PQS:889-898). A party-size modal (1 to 6; GC:99-100) reads `AWAITING SELECTION`, then `READY FOR CREATION` (GC:165-166). Confirm opens the zone and starts a 20 s countdown that runs 3 times faster when full (PQS:916-934, 387-388; GC:108-110). Then a reserved server and teleport (PQS:735-765).
- **Solo.** Allowed. A party of 1 is full at once, so the countdown is about 6.7 s (INFERENCE from the lines above).
- **Strangers.** No matchmaking. Anyone can walk into an Open zone that has room (PQS:901-905).
- **Infinite zones.** Zones 5 and 6 launch Infinite mode with no check on the player's history (GC:105; PQS:169-173).

## 2. Teleport and loading screen

- No custom teleport screen in `src` (no `SetTeleportGui`), so Roblox's default shows (INFERENCE). Its length is not measurable from the repo.
- Loading screen: title `100 DAYS / ON THE MOON`, a percentage then `Ready!` (GC:2368-2369, 2425-2428), input blocked (GC:2329). Tips rotate every 2.8 s (GC:2400-2408): "Keep the Generator Fuelled and Repaired!", "Air Only Flows Near the Generator", "Mine Ore and Fuel the Generator", "Rescue the Missing Astronauts", "Defend the Generator When Aliens Raid", "Survive 100 Days!".
- Duration: it leaves when the map is generated; "Playable took 16.7 s" in Studio (DOC `docs/systems/LoadingScreen.md:60`). It holds up to 8 s more for the intro (GC:2336); failsafe 45 s (`src/loading/init.client.luau:21`). A party waits up to 30 s for its roster (GC:250).
- Nothing must be read. The tips are the only teaching before the cutscene.

## 3. Run intro cutscene

- **Length: 63.9 s** (61.9 + 1 + 0.5 + 0.5; RIC:79-83; `src/shared/Modules/RunIntroTimeline.luau:89-91`), after up to 6 s of ready wait and a 1.6 s lead (RIC:68, 73). Movement is locked (RIS:473).
- **Every run.** `shouldPlay` checks only config, Studio fast mode and the template; there is no "seen" flag (RIS:68-83).
- **Skip.** A `Skip` button appears about 1.7 s in (RIC:75; HC:180-190). Solo: one press. Party: every connected participant must press; the button reads `Waiting for Crew %d/%d` (RIS:98-139; HC:181). Control returns 1.4 s later (`RunIntroTimeline.luau:44-56`; RIC:81-83). Skip goes when the title starts at 56.7 s (HC:196; DOC `docs/systems/RunIntro.md:47`). Minimum intro about 3.1 s (INFERENCE).
- **Shows:** chase, cabin, cockpit, approach, touchdown, ramp, liftoff, the shuttle shot down at 43.2 s, the fall, the crew walking off under the title (DOC `RunIntro.md:5-10, 65`). Captions only, no voice (DOC `RunIntro.md:12`).

| On screen (s) | Caption (HC:132-157) |
|---|---|
| 1.6–5.6 | "CONTROL: Selene 12, Control. The signals from the basin haven't stopped." |
| 6.2–11 | "PILOT: Copy. Crew, that's why you're here. Something's down there, and it isn't human." |
| 11.4–15.1 | "CONTROL: Set up camp, find out what they are, and keep the shield running." |
| 15.4–18.7 | "PILOT: Relief ship reaches you in 100 days. Hold on, we're going in." |
| 20–23.4 | "CONTROL: Selene 12, you're clear to land." |
| 35.8–38.4 | "PILOT: Good luck down there." |
| 41.3–43.2 | "PILOT: Control, something's coming up fast—" |
| 46.4–50.9 | "CONTROL: Selene 12, respond. Selene 12?" |

Captions type at 40 characters a second, 14 px minimum (HC:164, 175). Title `100 DAYS / ON THE MOON` from 56.7 s (HC:193-197).

## 4. The opening, step by step

Phases: Blackout → CollectPickaxes → FirstContact → RestoreGenerator → NormalRun (ROR:8-14). Card text is from HC:1037-1081.

| # | Step and trigger | Player must | Card text | Seconds (best / slow, INFERENCE) | Fail | Paused or gated |
|---|---|---|---|---|---|---|
| 1 | CollectPickaxes: intro ends (ROS:712-723) | Walk about 6 studs and pick up a pickaxe (GC:318, 333) | "Grab a Pickaxe" | 4 / 20 | None | Oxygen, hunger and damage off (ROR:25-27); held inside camp (ROR:46-48); vitals and day HUD hidden (`RunOpeningPresentationRules.luau:42-48`) |
| 2 | First Contact cinematic: a pickaxe is claimed (ROR:54-61; ROS:626-646) | Watch | Banner "The Aliens Are Attacking!" / "Fight Off the Aliens!" (HC:261-263) | 10.25 fixed (8.25 + 2; GC:1573-1574; `RaidCutsceneTimeline.luau:51-75`) | None | Movement locked (RD:708) |
| 3 | First Contact fight | Kill 1 alien, then 2 (GC:1877-1886), 3 pickaxe hits each (GC:1146, 1151, 1602) | "Fight the Aliens"; "3 Enemies Left" (HC:1082) | 23 / 75 | Cannot be hurt (`RunState.luau:272-278`) | Only combat, equip and move allowed (ROR:29-36); no fuel accepted (ROR:38-40) |
| 4 | Clear: hold, then generator build cinematic (ROS:541-565) | Watch | "Training Complete! +50 Coins", first-timers (HC:1096; FC:56) | 5.4 fixed (1.5 + 3.9; GC:395, 356, 366-368) | None | Movement locked |
| 5 | RestoreGenerator (ROS:577) | Pick up an alien body and carry it into the generator intake (GC:3450) | "Carry Alien Body", then "Fuel the Generator" | 9 / 35 | **Yes**: 20 oxygen at 1 a second, then 5 health a second (GC:346-348, 866): dead in about 41 s. One revive, "REVIVED — NEXT DEATH IS FINAL" (ROS:789-796; GC:450) | No shield; day clock not started |
| 6 | NormalRun, Day 1 (ROS:483-492) | Mine coal (3 hits a stage; `MiningConfig.luau:34-35, 51`), grab pieces, carry to grinder, craft and equip the bracelet (3 coal; GC:2459) | "Mine Coal n/3", "Grab Coal n/3", "Grind Coal n/3", "Craft Bracelet", "Equip Bracelet" | 70 / 190 | Oxygen outside the 48-stud bubble (GC:3529) | Only the bracelet recipe until it's worn (DOC `docs/systems/BraceletOnboardingSystem.md:20`). **Day clock, fuel drain and raid cadence are now live** |
| 7 | Day 1 lessons, after the bracelet, first-timers (`DayOneLessonRules.luau:64-72`) | Seven actions in fixed order | "Store Ore n/2" → "Fuel the Generator" → "Step Outside" → "Return to Shield" → "Fill the Generator" → "Craft Oxygen Capacity" → "Rescue the Astronaut" / "Carry Them Inside"; payoffs such as "Fuel Keeps the Air On" | Open-ended | Normal rules | Paused by a raid or low oxygen (AG:1209-1213) |
| 8 | Goal line, once lessons are done (AG:1232-1237) | Nothing | "Reach Generator Lv 3", "Survive to Day 10", … (FC:195-206) | — | — | — |

- **Guidance marks.** Yellow highlight, arrow, ground trail and edge chevron (FC:100-141). On opening steps they show at once for a player's first 2 runs (FC:51; AG:1710-1712). On lessons they show only after 12 s without progress, except the rescue (FC:286, 177).
- **"Guide Me".** The Guide button (or G) opens a seven-section help panel written in simple words (HC:489-493, 540-570). There is **no off switch**: `GuidanceEnabled` is only ever set true (`src/shared/UI/Foundation/FoundationApp.luau:1247-1249`; no other writer in `src`).
- **Field Manual and Emergency Transmission** are config only, with no reader in `src` (FC:293-308, 465-516).
- **Veterans.** The whole opening repeats every run; `beginRunOpening` has no veteran branch (ROS:663-755). Only the lessons (once, saved; FC:46), the full-strength marks and the 50-coin reward are first-time. Only the cutscene can be skipped.
- **Co-op.** Each player needs their own pickaxe; once one is claimed the rest have 30 s (ROR:54-61; GC:330). The fight is shared and scaled by party size (GC:1685-1692). One body from anyone powers the generator (ROS:845-849). The bracelet is personal (OCA:197-204). The fuel, generator-level, rescue and raid lessons complete for the crew; the others are personal (`DayOneLessonRules.luau:168-203`).
- **No timeout solo at step 1:** First Contact never starts until a pickaxe is claimed (ROR:60).
- **Prelude is dead code.** The screech, radio and silhouette never play: `beginFirstContact` passes `warningAt = now` (ROS:634-636) and the prelude returns when `warningAt <= now` (`src/server/Systems/FirstContactPreludeSystem.luau:187-190`). `WEAPON_TO_HOSTILE_SECONDS = 25` (GC:1611) has no reader.

## 5. First alien contact and first real raid

**First Contact** begins the moment the pickaxe is claimed; aliens land 10.25 s later, 28–40 studs from camp (GC:1604-1605). Three Sword Aliens at 45 health for a solo player. The run cannot be lost here. A player who never lands hits waits for the 300 s failsafe, one retry, then a second 300 s before the opening moves on without the reward (GC:1684, 397; ROS:594-624; ROR:63-70).

**First real raid** ("Scouts"):
- **When.** The second day change after power-up (GC:1581; `src/server/Modules/RaidCadenceRules.luau:17-25`): 240 s after Day 1 starts (GC:254), plus the day banner and an 8.6 s cinematic (RD:796-808; GC:2200-2205), so aliens land about 253 s after power-up (INFERENCE; 256.6 s measured, DOC `docs/specs/first-raid-shield-pressure.md:13`). It does not wait for the tutorial.
- **Composition.** Two waves of 2 Sword Aliens (GC:1890-1899), 75 health, 20 damage every 1.6 s (GC:1453, 1464-1465). The pickaxe needs 5 hits each: 20 hits, 18 s of landed swings at best (INFERENCE).
- **Warnings.** Day 2 banner "Raid When This Day Ends"; clock title `RAID IN`; 30 s before, "Aliens Land at the End of This Day — Defend the Generator" with an alarm; Day 3 banner "Raid Incoming!"; then "The Aliens Are Attacking!" / "Defend the Generator!" (HC:259-262, 755, 1079; GC:1592-1595).
- **Can a new player lose? Yes.** Death is permanent after the opening and a solo death ends the run (`RunState.luau:336-342`; ROS:789-792). Five alien hits kill a 100-health player (health 100: DOC `docs/OnboardingCombatQA.md:411`). The generator is not the risk: 250 health against 1.05 a hit at level 1 (GC:3535, 1469, 3518; `GeneratorHealthRules.luau:24-31`).
- **Fuel.** The generator starts level 1 at 50% and drains 0.2% a second, so an unfuelled one runs dry at 250 s, as the raid lands (GC:3409, 3518; `ShieldFuelRules.luau:64-67`; DOC `first-raid-shield-pressure.md:102-108`).

## 6. Timeline, 0:00 = joining the experience (all INFERENCE)

Assumes teleport 8 s; loading 17 s (best) or 25 s (slow). Best case skips the cutscene; the slow player watches it and wanders the lobby.

| Event | Best | Slow new player |
|---|---|---|
| Daily Rewards popup | 0:02 | 0:02 |
| Queue confirmed | 0:08 | 1:10 |
| Loading screen leaves, cutscene starts | 0:40 | 1:50 |
| **First player-controlled movement in the run** | **0:43** | **2:54** |
| **First meaningful action** (pickaxe) | 0:47 | 3:15 |
| **First threat** (alien lands; harmless) | 0:57 | 3:25 |
| **First reward** (+50 coins) | 1:20 | 4:40 |
| **First death risk** (20 s oxygen clock) | 1:26 | 4:46 |
| Generator on, Day 1 starts | 1:35 | 5:20 |
| **First craft** (bracelet) | 2:45 | 8:20 |
| Day 1 lessons | 2:45–5:35 | 8:30 on (reaches lesson 2 or 3) |
| First real raid lands | 5:48 | 9:33 |
| Raid over | about 6:30 | after 10:00, or dead |

## 7. After the scripted opening, to about day 10

- First-timers get the lesson cards. The chain is strictly ordered and the goal line waits for all of it, including the rescue and a raid warning (`DayOneLessonRules.luau:64-72, 136-138`; AG:1237).
- Then one quiet goal pill, the only persistent tracker: Generator Lv 3 → Day 10 → 1 rescue → Lv 4 → Day 25 → Lv 5 → Day 50 → 75 → 100 (FC:195-206; HC:1068-1071). Marks return after 60 s idle or a tap (FC:210-212).
- Always on: the day counter and a `NEXT DAY m:ss` clock (HC:749-755), "Generator Fuel Low — Refuel It!" (HC:1089), a one-time oxygen-upgrade hint (GC:862), the Guide panel.
- **Long-term goal:** no "Day N of 100" format was found in HC. Day 100 appears in one cutscene caption, a loading tip, Guide section 7 and the ladder's last rung. No "next unlock" display was found.

## 8. Mobile and touch

- One contextual primary button above Jump (Mine, Strike, Pick Up, Insert, Equip…), plus Sprint and Store or Drop Last (HC:335-356; DOC `docs/specs/touch-action-buttons.md:39-45`).
- Keyboard prompts are keyboard-only (`src/client/UI/HUD/HUDHints.luau:91`; GC:2823-2825). The rescue prompt shows a `TAP` pill on touch (`src/client/Controllers/RescueUIController.luau:127-149`).
- First-person camera (GC:573-577). Touch aim assist is 72 px for mining and 160 px for pickaxe combat (`MiningConfig.luau:42`; GC:1150). Carrying the alien body means dragging it in first person to the intake, the fiddliest touch task in the first five minutes (INFERENCE).
- Not checked on a device: the cutscene on phones (DOC `RunIntro.md:91`).

## 9. What analytics log

Skipped in Studio (OAS:137-139).

| Funnel | Steps |
|---|---|
| Onboarding funnel, first-time players only (OAS:141-156, 210-213; GC:509-515) | 1 "Joined Expedition", 2 "First Contact Started", 3 "First Contact Cleared", 4 "Generator Startup Completed", 5 "Own Bracelet Craft Completed" |
| `MoonRunOpeningV4`, every run (GC:505, 516-522) | 1 "Run Started", 2 "First Contact Started", 3 "First Contact Cleared", 4 "Generator Startup Completed", 5 "Normal Day One Started" |
| `MoonRun` (`src/server/Systems/RunSettlementSystem.luau:130, 155, 254, 338`) | 1 "RunStarted", 2 "RunDataSealed", 3 "PartyReturn" |

Custom events: `MoonOpeningAction` (Interaction, Craft, WeaponAcquired), `MoonOpeningFirstHitSeconds`, `MoonOpeningCombat`, `…Kills`, `…Damage`, `…Seconds`, `MoonOnboardingV4Context` (completed, death, exit), `MoonGuidanceV4Cue` (GC:499-507; OAS:252, 290, 324, 343, 481, 512).

**Gaps.** Step 1 fires when the run goes Active, before the cutscene (ROS:705-710), so loading, cutscene watch or skip (DOC `RunIntro.md:96`) and the pickaxe all sit inside the step 1 → 2 drop. Nothing is logged for the lobby, the lessons, the first real raid's outcome, the day reached or cause of death.

## 10. Friction, ranked

1. **About 100 s with no control, then control in short slices.** A non-skipper sits through teleport, loader and the 63.9 s cutscene, every run. Roughly 20 s of play later comes a 10.25 s cinematic, then 5.4 s more. First fun (hitting an alien) is about 3:25 in for a slow player.
2. **The first death risk is a 20 s oxygen timer on the least familiar action.** The HUD says "Oxygen Low — Head Back to the Generator!" at 35% and "Oxygen Critical — Get to the Generator!" at 10% (`src/shared/Config/AmbienceConfig.luau:62, 68`; HC:1085, 1088; `src/client/Controllers/VitalsHUDController.luau:172-181`), though the generator is off and the fix is to bring it a body. Two deaths solo lose the run.
3. **The first real raid ignores tutorial progress.** A slow player meets it near 9:30, at lesson 2 or 3, with only a pickaxe.
4. **Lobby:** a reward popup at 2 s, no pointer to the zones, a jargon modal, ungated Infinite zones.
5. **The premise is text only.** Eight typed captions carry who, why and "100 days"; a weak reader gets none of it.
6. **First Contact has no help beyond a card;** a child who can't hit can wait up to 10 minutes.
7. **The lesson chain can stall.** "Craft Oxygen Capacity" needs Iron (GC:3267-3270), which no mark points to, and the rescue is a long walk; either blocks the goal line.
8. **No way to turn guidance off,** and no veteran shortcut past pickaxe, fight, body and bracelet.
9. **Lost beat:** the First Contact prelude never plays.

## 11. Where docs and code disagree

- `docs/systems/FirstContactPreludeSystem.md:21` describes events 10, 5 and 1 s before the warning; they never schedule (section 4).
- `docs/specs/tutorial-overhaul.md:109, 212` says Guide Me hides all guidance; no off switch exists.
- `docs/specs/first-raid-shield-pressure.md` has aliens draining fuel; they now remove generator health, never fuel (SG:1214-1216).
- `docs/specs/run-intro-cutscene.md:694` lists a 0.35 s start lead; code uses 1.6 s (RIC:73).

## 12. Not verified

Teleport time; loading time on a phone; whether the lobby map has signs; how far the lesson coal sits from camp; the small text under step cards (DOC `docs/specs/tutorial-overhaul.md:73`); whether the two spare First Contact bodies lift the generator to level 2 (INFERENCE: 30 credit each against 100; GC:1470, 3415, 3518); anything on a real device or with two clients.
