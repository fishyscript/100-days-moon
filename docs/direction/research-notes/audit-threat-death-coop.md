# Audit: threat, death and co-op

Read-only code audit, 2026-11-17, branch `codex/lobby-roster-balance-20261008`. Nothing was run in Studio.

**Labels:** CODE = read in source or config. DOC = a doc says so, not checked in code. INFERENCE = my reasoning or arithmetic from cited numbers.

**Path tags:** GC `src/shared/Config/GameConfig.luau` · CC `src/shared/Config/ClassConfig.luau` · HC `src/shared/Config/HUDConfig.luau` · ES `src/server/Systems/EnemySystem.luau` · RD `src/server/Systems/RaidDirector.luau` · RS `src/server/Systems/RunState.luau` · SG `src/server/Systems/ShieldGenerator.luau` · GR `src/server/Systems/GeneratorRepairSystem.luau` · PL `src/server/Systems/PlayerLifeSystem.luau` · DC `src/server/Systems/DayCycle.luau` · RSet `src/server/Systems/RunSettlementSystem.luau` · RSess `src/server/Systems/RunSessionSystem.luau` · RCR `src/server/Modules/RaidCadenceRules.luau` · RMR `src/shared/Modules/RunModeRules.luau` · SPEC `docs/specs/generator-health-and-oxygen-bubble.md`.

Every module in `src/server/Systems/` is loaded and initialised (CODE `src/server/init.server.luau:26-60`), so each system cited is live.

## 1. Enemies

Three types exist (CODE GC:1297).

| | Sword Alien | Rifle Alien | Brute Alien |
|---|---|---|---|
| Health | 75 (GC:1453) | 75 (GC:1493) | 150 (GC:1539) |
| Walk speed | 12 (GC:1454) | 10 (GC:1494) | 9 (GC:1540) |
| Damage to player | 20 (GC:1464) | 15 (GC:1506) | 35 (GC:1550) |
| Attack every | 1.6 s (GC:1465) | 1.4 s (GC:1507) | 2.4 s (GC:1551) |
| Windup (the tell) | 0.5 s (GC:1466) | 0.4 s (GC:1508) | 0.8 s (GC:1552) |
| Reach | 4.5 studs, 100° cone (GC:1463,1468) | 45, holds at 32, backs off under 24 (GC:1503-1505) | 5.5, 90° cone (GC:1549,1554) |
| Generator damage per hit | 3 (GC:1469) | 2 (GC:1514) | 5 (GC:1555) |
| Corpse fuel | 20 (GC:1470) | 20 (GC:1515) | 35 (GC:1556) |
| First raid tier | day 3 | day 20 | day 35 |

- **Player speed** is 10 walking and 24 sprinting (CODE GC:894-895). A sprinting player outruns every alien; a walking one is caught by Swords.
- **Behaviour (CODE).** Once the generator has powered up, raid aliens walk to it and strike it (ES:866-872, ES:2061-2125). They turn on a player only within 12 studs (GC:1322, ES:837-844) or for 8 s after being hit (GC:1299, ES:2589-2596). While the generator is critical they hunt players at any range (ES:896-897).
- **Tell (CODE).** Windup state, windup sound and "Charge" particles (ES:1731-1734). Facing is locked at windup (ES:1740); the strike re-checks range, cone and line of sight (ES:1571-1607). The rifle's aim is locked at windup and corrected by at most 12° (GC:1510, ES:1888-1893); the bolt flies at 150 studs/s (GC:1512).
- **Counter (CODE + INFERENCE).** A melee hit cancels the alien's attack, knocks it back 3.5 studs and locks it for 0.3 s, at most once per 0.8 s (ES:1254-1299, GC:1393-1397). Rifle hits don't knock back (`src/server/Systems/RangedWeaponSystem.luau:53-55`). The knife's 8-stud reach beats the Sword's 5.25 (GC:1160, GC:1463, GC:1333). INFERENCE: step out of reach during the windup; sprint sideways to dodge a bolt (walking is not enough at 32 studs).
- **Crowd limits (CODE).** At most 2 melee and 3 ranged attackers, 3 in total, on one player (GC:1342-1344). At most 3 aliens strike the generator at once (GC:1345, ES:1658-1660).
- **POI guards (CODE).** One-shot groups spawn when a living player comes within 72–100 studs, from day 2, at most 4 alive, and never attack the generator (`src/server/Systems/POIEncounterSystem.luau:85-103,154,162-165`; `src/shared/Config/MapGenerationConfig.luau:376-380`). Compositions: 1 Sword at level 2–3 rescue sites, 2 Swords at level 4, Sword+Rifle+Sword at level 4 landmarks, plus a Brute at level 5 (`src/shared/Config/POICatalog.luau:148-243`).
- **Anything else?** No. The only non-"walk and hit" behaviour is the Rifle Alien keeping its distance (ES:2017-2041). No hazards, traps, bosses, flyers, area attacks or status effects were found (INFERENCE from the config and system list). Oxygen and hunger are the only other threats (GC:846-867, GC:879-890).

## 2. Raids

- **Schedule rule (CODE).** A raid starts on every second completed day cycle (GC:1580-1583, RCR:23-24). A day is 120 s (GC:254). The tier is the last schedule entry whose day is at or below the displayed day (RD:893-903). No raid starts on a day change that lands on day 100 or later (RCR:24).
- **Astronauts (CODE).** Each day change adds 1 + delivered astronauts (DC:89), up to 7 (GC:3630). Cadence counts day changes, not displayed days, so rescues cut the number of raids while tiers arrive sooner in real time.

| Rescues (INFERENCE from the rules above) | Day changes to 100 | Day-clock time | Raids |
|---|---|---|---|
| None | 99 | 198 min | 49 |
| 1 from day 10 | 54 | 108 min | 26 |
| 1 at day 10, 3 at 20, 7 at 30 | 26 | 52 min | 12 |

The day clock also stops during every raid (GC:262, DC:234-252), so real time is longer. SPEC:54 says "Runs here last 40+ minutes".

- **Tiers (CODE GC:1876-1985), with total enemies by party size (INFERENCE, computed from `src/server/Modules/RaidWaveScaling.luau:45-67`).** S = Sword, R = Rifle, B = Brute.

| Tier (days) | Solo waves | 1 | 2 | 4 | 6 |
|---|---|---|---|---|---|
| First Contact (opening, 45 HP each: GC:1602) | 1S / 2S | 3 | 3 | 5 | 6 |
| Scouts (3–6) | 2S / 2S | 4 | 4 | 6 | 8 |
| Probes (7–9) | 2S / 3S | 5 | 6 | 8 | 10 |
| SecondContact (10–19) | 3S / 3S | 6 | 8 | 10 | 12 |
| OuterPressure (20–34) | 2S+1R / 3S+1R | 7 | 9 | 11 | 14 |
| Escalation (35–49) | 2S+1R / 3S+1R / 2S+1R+1B | 11 | 14 | 17 | 22 |
| MidpointSiege (50–69) | 3S+1R / 3S+1R / 3S+1R+1B | 13 | 16 | 20 | 26 |
| RedAlert (70–84) | 3S+1R / 4S+1R / 3S+2R+1B | 15 | 18 | 24 | 30 |
| FinalApproach (85–94) | 4S+1R / 4S+2R / 4S+2R+1B | 18 | 21 | 29 | 34 |
| LastStand (95–99) | 4S+2R / 4S+2R+1B / 4S+3R+1B | 21 | 24 | 32 | 36 |

- **Scaling (CODE).** Multipliers 1 / 1.2 / 1.4 / 1.6 / 1.8 / 2 for 1–6 players (GC:1685-1692). Each wave is capped at min(12, maxAlive + players − 1) (RD:535-538, GC:1681). `maxAlive` is only this wave cap; nothing limits concurrent aliens beyond wave size.
- **Who counts (CODE).** Party size is read when the raid starts (RD:829) and counts connected participants whether alive or dead (RS:280-288). It is neither the living players nor the original crew: a dead spectator still enlarges the raid, and a player who left does not.
- **Timings (CODE).** The raid waits for the day banner plus 0.35 s (RD:796-808, GC:2202). Then an unskippable landing cinematic of 8.6 s (GC:1573, GC:1818, `src/shared/Modules/RaidCutsceneTimeline.luau:51-57`), during which players take no damage and can't act (RD:708, RS:272-274, RS:323-328). Drops: 2 s lead, groups of 3, 0.9 s between members, 0.5 s between groups (GC:1574-1577, GC:1664-1667). 2 s between waves (GC:1677). A raid older than 300 s is aborted and its aliens deleted (GC:1684, RD:480-482, RD:861-862).
- **Announcement (CODE).** The clock reads "RAID IN" the day before (HC:755); a callout and alarm fire 30 s before the day change (GC:1589-1595, `src/client/Controllers/RaidWarningController.luau:46-57`).
- **Spawn distance (CODE)** is the old dome radius for the level (48 to 96) plus 35 studs (`src/shared/Modules/WorldGeometry.luau:176-182`, GC:3372-3375), from 1–2 directions (GC:1662-1663).

## 3. Player combat

| Weapon | Damage | Interval | DPS | Cost and limits (CODE) |
|---|---|---|---|---|
| Space Knife | 25 (GC:1144) | 0.65 s (GC:1162) | 38 | 1 Iron, level 1, stock 2 per crew member (GC:3217-3229); one is granted in the opening (GC:294) |
| Pickaxe, any tier | 15 (GC:1146) | 0.9 s (GC:1151) | 17 | Tiers change mining only (GC:1080-1110) |
| Energy Rifle | 25 (GC:1269) | 0.45 s (GC:1270) | 56 | 2 Iron + 3 Coal, level 2, stock 2 per crew member (GC:3230-3243); 5 of 100 charge per shot (GC:1278-1279) |
| Battery | restores 50 charge (GC:1260-1262) | | | 1 Iron + 2 Coal, stock 24 per crew member (GC:3203-3216) |

- Only these melee profiles exist (CODE `src/shared/Modules/MeleeWeaponRules.luau:21-28`). A swing hits one target (`src/server/Systems/MeleeSystem.luau:251-272,393-397`). Fabricator stock is one shared pool sized on the original crew (`src/server/Systems/CraftingSystem.luau:89-95`).
- INFERENCE: one crew member's whole rifle allowance is 2 × 500 + 24 × 250 = 7,000 damage. A no-rescue solo run has 45,675 raid health, so most kills must be melee.
- **Player health** is the Humanoid default times the class multiplier (CODE `src/server/Modules/ExpeditionClassState.luau:57`): 100, or 90 for the Scout (CC:171).
- **Healing (CODE).** The only healing in the code is the Medic's 1 HP every 2 s within 10 studs after 10 s without damage (CC:123-129, `src/server/Systems/ClassSystem.luau:90-118`). Food restores hunger only (GC:3803-3852) and no recipe heals (GC:3191-3369). INFERENCE (verify in Studio): `StarterCharacterScripts` is empty in `default.project.json:507-510`, so Roblox's default regeneration (about 1% of health per second) is probably active and would make the Medic's aura minor.

| Hits to kill, seconds from first hit (INFERENCE) | Sword / Rifle (75) | Brute (150) | First Contact (45) |
|---|---|---|---|
| Knife | 3, 1.3 s | 6, 3.25 s | 2, 0.65 s |
| Pickaxe | 5, 3.6 s | 10, 8.1 s | 3, 1.8 s |
| Rifle | 3, 0.9 s (15 charge) | 6, 2.25 s (30 charge) | 2, 0.45 s |

- **Skill or stats? (INFERENCE)** Mostly a stat check with a light spacing game. There is no block, dodge, parry, critical hit, weak point or weapon upgrade; damage is one flat number (`src/server/Systems/MeleeSystem.luau:393-397`, `src/server/Systems/RangedWeaponSystem.luau:408`). The skill that exists is spacing, stagger timing, sprint-strafing bolts and target order.

## 4. Death and failure

- **On death (CODE).** `IsAlive` goes false, bracelet contents spill at the body, the class kit closes and the death is reported (PL:151-167). Hotbar tools, weapons included, are destroyed, not dropped (`src/server/Systems/LoadoutSystem.luau:206-223,415-423`). The Repair Hammer flag clears (GR:78-82).
- **Respawn or revive (CODE).** Only in the opening: in the protected phases, or once during RestoreGenerator, after 5 s (`src/server/Systems/RunOpeningSystem.luau:779-802`, GC:435). Nothing in the normal run. A search for revive and respawn found no other path (INFERENCE).
- **Dead players** can spectate living teammates (DOC `docs/systems/PlayerLifeSystem.md:20-28`). They can't repair (GR:39-47) or act (RS:323-328).
- **What ends a run (CODE).** Every participant dead or gone: Lost (RS:81-92, RS:435-444). Life Support Critical expiring: Lost, "Generator Destroyed" (SG:1490-1500). Reaching day 100: Won (DC:101-105).
- **Generator (CODE).**
  - Health by level 250 / 450 / 700 / 1000 / 1400 (GC:3535). Level 1 takes 35% damage (GC:3518).
  - Health 0 starts a 60 s countdown and turns off the air (GC:3536, SG:1236-1242, SG:682-684). It takes no further damage while critical (SG:1217-1224). Repair to 30% ends it (GC:3537, SG:1266-1270). The countdown waits during cinematics (SG:1485-1489).
  - A level-up heals fully (SG:1193-1201). Level 5 regenerates 10 HP/s after 10 quiet seconds (GC:3546-3547, SG:1469-1482).
  - Repair is a free hold within 18 studs: 1.5% of maximum per second by hand, 4.5% with the hammer, and repairers stack (GC:3541-3544, GR:39-53, GR:151-159, SG:1251-1276).
  - Fuel is separate. Out of fuel means no air, with no countdown (SG:682-684); suffocation is 5 HP/s once the 45 oxygen is gone (GC:847, GC:866). A restart needs 50 fuel (GC:3407, SG:1164-1182).
- **INFERENCE: generator threat is flat.** With 3 attackers at most, damage tops out near 7–9 HP/s whatever the raid size. Undefended from full: about 90 s at level 1, 55 s at level 2, 90 s at 3, 125 s at 4, 175 s at 5. One hammer repairs 11–63 HP/s, more than any raid can deal; hands beat it from level 3. Full repair between raids is free, so damage never accumulates. Verify whether holding Repair for the 300 s failsafe trivialises a raid.
- **Repair Hammer: merged on this branch (CODE).** Recipe, 2 Coal, level 1 (GC:3356-3368); grant path (GR:68-74, `src/server/Systems/UpgradeSystem.luau:21-34`); commit 6459c01.
- **Phase 2 items in code:** none. No respawn, no quiet window after raids (cadence is the only rule, RCR:23-24), no relief after a bad raid. The solo/duo curve got two gentler early tiers (GC:1887-1909) but the multipliers are unchanged (GC:1685-1692). SPEC:290-294 lists all four as open; astronaut guard posts are also unbuilt (SPEC:85-88).

## 5. Difficulty curve

Total enemy health and estimated raid length (INFERENCE). Length = 8.6 s cinematic + drops + about 6 s walk-in per wave + health ÷ (players × 25 effective DPS) + gaps. Treat lengths as ±40%.

| Day | Solo | 2 players | 4 players | 6 players |
|---|---|---|---|---|
| 3 | 300 HP, 42 s | 300, 36 s | 450, 37 s | 600, 41 s |
| 7 | 375, 46 s | 450, 43 s | 600, 42 s | 750, 44 s |
| 10 | 450, 50 s | 600, 49 s | 750, 47 s | 900, 47 s |
| 20 | 525, 56 s | 675, 52 s | 825, 48 s | 1050, 51 s |
| 35 | 900, 85 s | 1125, 76 s | 1425, 70 s | 1800, 76 s |
| 50 | 1050, 94 s | 1275, 81 s | 1650, 77 s | 2100, 85 s |
| 70 | 1200, 102 s | 1425, 87 s | 1950, 87 s | 2400, 92 s |
| 85 | 1425, 116 s | 1650, 96 s | 2325, 98 s | 2700, 99 s |
| 95 | 1725, 132 s | 1950, 106 s | 2625, 105 s | 3000, 103 s |

Compositions are in the section 2 table. Damage available: knife 38 DPS per player from day 1; rifle 56 DPS from generator level 2, limited by charge.

- **Per-player load falls with party size.** Day 95: 1,725 health per player solo, 975 for two, 656 for four, 500 for six. Solo carries 3.45 times the load of a six-player crew. Solo and duo face identical First Contact and Scouts raids.
- **Spikes.** Day 3 (health per alien 45 → 75, total 135 → 300 solo). Day 20 (first Rifle: the player must leave the generator to chase it). Day 35 (third wave and Brute: 525 → 900 solo, the largest step).
- **Flat.** Days 10–19 (5 identical raids with no rescues), 50–69 (10 identical raids). At six players days 70–99 hit the 12-per-wave cap (30 / 34 / 36 enemies).
- **Nothing new after day 35** except counts; nothing changes at all after day 95.
- **Where solo likely loses.** Days 20–49: generator level 2 has about 55 s undefended while the player chases Rifles, and one death is final. Three engaged aliens can deal about 36 HP/s to a standing player. If default regeneration is not active, health attrition over up to 49 raids is the larger risk (verify).

## 6. Day 100 and infinite mode

- **No finale (CODE).** The day change that reaches 100 calls `EndRun("Won")` (DC:101-105). No raid can start on day 100 (RCR:24), and schedule days must be under 100 (RD:277-279). The last raid is on day 99 at the latest.
- **Winning shows** "DAY 100 SURVIVED!", "SURVIVED! / All 100 Days" and the same five result rows as a loss (HC:309-316, HC:333). **It grants** Wins +1 and BestDay; no bonus coins or unlock (`src/server-shared/Data/ProfileMutationRules.luau:61-68`).
- **Infinite (CODE).** Lobby zones 5 and 6 (GC:105). No win at 100 (RMR:59). Raids continue at LastStand; alien health and damage to players rise 10% per 10 days past 100, generator damage does not (GC:279, RMR:77-84, RD:952, ES:2415-2416, ES:1797). Ore respawns after 120 s and food after 240 s (GC:281-282, `src/server/Systems/InfiniteModeSystem.luau:20-24`). A wipe past day 100 counts as a win (RMR:71-73). Rescue skips continue (RMR:49-56).

## 7. End of run

- **Rewards (CODE).** Coins come only from what the party banked: 25 per rescue (GC:3629, `src/server/Systems/RescueSystem.luau:758`) and 15 / 30 / 50 per cache (`src/shared/Config/CacheCatalog.luau:54,72,92`). Every participant gets the full amount times their pass multiplier (RSess:1082-1097). Settlement adds RunsPlayed, BestDay, rescues and kills (`src/server-shared/Data/ProfileMutationRules.luau:61-68`). There is no pay per day, per kill or for winning.

| Outcome | Coins | Stats |
|---|---|---|
| Loss on day 5, no rescue or cache | 0 | RunsPlayed, BestDay 5 |
| Loss on day 30 | Rescues × 25 + caches | same |
| Win on day 100 | Same formula; at most 7 × 25 plus caches | + Wins |

- **Screen (CODE).** Rows: Mission Time, Astronauts Rescued, Aliens Defeated, Coins Earned, Coin Balance (HC:333); titles HC:309-322.
- **Getting back in (CODE).** Save, then 12 s or everyone ready (`src/shared/Config/FoundationConfig.luau:408`, RSet:239-257), teleport to the lobby (`src/server/Systems/RunReturnSystem.luau:163-185`), then a 20 s queue countdown, three times faster when full (GC:108-110). A dead player in a living party is returned only when the run ends (RSet:333-345); leaving the experience keeps banked coins through a Departed receipt (RSet:314-332).

## 8. Co-op

- **Interactions (CODE).** Shared generator fuel and health; stacked repair (GR:151-159); one shared fabricator stock (`src/server/Systems/CraftingSystem.luau:89-95`); knife and rifle can be dropped for others (GC:965, GC:973); spilled bracelet items can be picked up (PL:162); shared coins (RSess:1086-1097); the Medic aura; the shared day skip.
- **Classes (CODE).**

| Class | In-run effect | Where applied |
|---|---|---|
| Recruit | none | CC:109 |
| Medic | heal aura; mining −10% | CC:123-129 |
| Salvager | mining +15%; hunger +10% | CC:143, `src/server/Systems/MiningSystem.luau:422` |
| Engineer | own fuel deposits +15%; mining −10% | CC:157, SG:1000 |
| Scout | speed +8%; health −10% | CC:171, `src/server/Systems/SprintSystem.luau:77` |
| Security | melee +10% (rifle unaffected); speed −8% | CC:185, `src/server/Systems/MeleeSystem.luau:395` |
| Pioneer | oxygen −15%; speed +5% | CC:201, `src/server/Systems/Oxygen.luau:195` |

- **Nothing needs two players and nothing rewards coordination (INFERENCE).** No two-person carry, revive, combo or role gate was found.
- **What six can do that one can't (INFERENCE).** Split between the generator and Rifles; keep mining through raids; spread aggro (3 attackers per player, GC:1344); six times the stock; stacked repair; survive a death.

## 9. Session rules

- Party of 1–6 (CODE GC:99-100). The roster is frozen; others are rejected (RSess:580-582). Rejoin is retired on current routes (RSess:584-587, `src/shared/Config/FoundationConfig.luau:386-387`), so leaving is final and counts as a death (RS:435-444).
- No friend can join mid-run, and there is no AFK handling (INFERENCE from a search).
- **One bad actor (INFERENCE unless marked).** Can drain the shared stock; can rescue astronauts, an irreversible party-wide day skip (CODE DC:89, GC:3630); can inflate raids by staying connected while dead (CODE RS:280-288). Can't hurt players or the generator (CODE `src/server/Systems/RangedWeaponSystem.luau:408`) and can't end the run alone.

## 10. Communication without chat

- **None of:** pings, quick words, player markers, chat hooks (INFERENCE from a search of `src/`).
- **What exists (CODE).** Crew list with health, hunger and oxygen (HC:459-473); raid chevron "RAID AREA Nm" beyond 120 studs, never in First Contact (GC:1762-1790); "RAID IN" clock, callout and alarm (GC:1589-1595); raid line with enemies left (`src/shared/Modules/RunOpeningPresentationRules.luau:104-109`); enemy health bars (GC:1407-1415). Being hit gives a camera knock only, with no direction indicator (`src/client/Controllers/CombatFeedbackController.luau:24-30`).

## 11. Dead code and mismatches

- `docs/RANGED_WEAPONS.md:10,15` says 20 damage and 10 charge; code is 25 and 5 (GC:1269, GC:1279).
- `docs/systems/EnemySystem.md:14` cites a damage-direction controller and store; neither file exists, and `CombatDirectionRules` is used only by its test.
- `tools/qa/raid-timing-findings.md:3` and `docs/DESIGN.md:61` describe the old shield-fuel model.
- "DEFEND THE SHIELD" (GC:1752), "SHIELD OFFLINE — RESTORE POWER TO REVIVE" (GC:3686) and "get me back to the shield" (GC:3673) contradict SPEC:89-93.
- `STATES.WARNING` (GC:1721) is never published by RaidDirector; `RESULT_DISPLAY_SECONDS` (GC:462) is only validated.
- Retired keys still in config: `RESTART_FUEL_PERCENT`, `MAX_LEVEL_REGEN_*` (GC:3410, GC:3422-3423), `shieldAcquireRadius` (GC:1457), `SHIELD_SLOT_*` (GC:1363-1365), the fuel-block notice (GC:3445-3454).
- Raid spawn distance still follows the removed dome's radius (`src/shared/Modules/WorldGeometry.luau:176-182`).
- The class kit text mentions "revival" (CC:83); the normal run has none.
- `EnemyHUDController`'s output is unused (DOC `docs/systems/EnemySystem.md:12`).

## Not verified

Default health regeneration; real raid lengths; the Repair-hold-versus-failsafe case; whether dead participants still bank coins; anything on a phone.
