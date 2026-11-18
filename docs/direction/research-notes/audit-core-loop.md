# Audit: core loop, resources, crafting, meters, exploration, pacing

2026-11-17, Claude subagent, read-only audit of branch `codex/lobby-roster-balance-20261008`.
Labels: **CODE** (read in source/config), **DOC** (doc says so, not verified), **INFERENCE** (my arithmetic or reasoning).
Path legend: `GC` = `src/shared/Config/GameConfig.luau`, `MC` = `src/shared/Config/MiningConfig.luau`, `SG` = `src/server/Systems/ShieldGenerator.luau`, `Sys/` = `src/server/Systems/`, `Mod/` = `src/shared/Modules/`, `Cfg/` = `src/shared/Config/`.
Liveness: every module in `Sys/` is required and `Init`-ed at boot (`src/server/init.server.luau:26-60`), so the systems below are live unless noted.

## Headline

**INFERENCE:** the progression content (5 generator levels, 13 recipes, 5 regions) can be finished in roughly the first 10–25 minutes of a run that lasts about 50–70 minutes with rescues and 4+ hours without. After generator level 5 the fuel loop switches off in code, and the goal ladder itself degrades to "Day 50 / 75 / 100" (`Cfg/FoundationConfig.luau:202-205`).

## 1. Resources, mining, carrying

| Ore | Fuel mult (raw Frag 3 / Chunk 15) | Reliable from | Recipe use | Verdict |
|---|---|---|---|---|
| Coal | 1.0 | L1 | 9 recipes | core |
| Iron | 1.05 | L1 | 8 recipes | core |
| Silver | 1.1 | L2 | none | fuel only |
| Bismuth | 1.15 | L3 | none | fuel only |
| Gold | 1.25 | L4 | none | fuel only |
| Lunacite | 0 | L4 | 3 recipes | key for L4–L5 gear |
| Crimsonite | 0 | L5 | 1 recipe | key for Pickaxe T4 |
| Rosalite | 0 | L2 | none | **no use** |
| Veridite | 0 | L3 | none | **no use** |

CODE: `MC:5-8, 94-104`; fabricator uses only Coal, Iron, Lunacite, Crimsonite (`GC:3186`, recipes `GC:3191-3369`); reliable levels `Cfg/ResourceCatalog.luau:30-129`. Rosalite/Veridite appear in no gameplay consumer outside config, generation and the Index (grep of `src`).

- **Sources (CODE):** fixed manifest deposits, one material and class each (`Sys/OreSpawner.luau:740-791, 1520-1524`). **No respawn** in normal runs (`MC:52`, `Sys/OreSpawner.luau:1448-1454`); infinite mode past day 100 respawns nodes after 120 s (`GC:281`, `Sys/InfiniteModeSystem.luau:20-25`). Other sources: buried-supply outcrops (25 % chance of one Fragment, `Cfg/OutcropConfig.luau:26, 35-41`), POI caches (Chunks in the roll pools, `Cfg/CacheCatalog.luau:50-108`), alien corpses as fuel (raw 20/20/35, `GC:1470, 1515, 1556`).
- **Node maths (CODE):** every stage has 75 HP (`MC:51`). Small/Standard/Rich deposit = 1/2/3 stages; each stage drops 1 Fragment, and the last drops 1/2/3 Chunks (`MC:177-194`, `Sys/OreSpawner.luau:1297-1306`). So each stage is worth 1 Fragment + 1 Chunk. Overflow damage does not carry to the next stage (`Sys/OreSpawner.luau:1396-1432`).

| Pickaxe | Damage / cooldown | Hits per stage | Seconds per stage | Gate |
|---|---|---|---|---|
| T1 (ground pickup) | 25 / 0.8 s | 3 | 2.4 | start |
| T2 | 38 / 0.7 s | 2 | 1.4 | L2 |
| T3 | 55 / 0.6 s | 2 | 1.2 | L3 |
| T4 | 75 / 0.5 s | 1 | 0.5 | L5 |

CODE `GC:1080-1110`. One stage = 3 grinder units (Fragment 1 + Chunk 2, `GC:39-42`), so T1 mines a crafting unit every 0.8 s of swinging.

- **Class breakpoints (INFERENCE from `Sys/MiningSystem.luau:422`, `Cfg/ClassConfig.luau:124-157`):** Salvager's +15 % never changes hits per ore stage at any tier (28.75→3, 43.7→2, 63.3→2, 86→1). Medic/Engineer's −10 % costs a whole extra hit at T1 (4, +33 %), T2 (3, +50 %) and T4 (2, +100 %).
- **Carrying (CODE):** storage is 0 until a Bracelet T1 is crafted; 5/10/15 slots by tier plus pass slots (`GC:1060-1079`, `Sys/SackSystem.luau:140-150`). One item can also be dragged by hand. Every item is a physical pickup: one store action each (0.15 s cooldown, `GC:2170`), one drop action each (`GC:2171`).
- **Grinder (CODE):** one item at a time, 2 s each, only while the generator is powered (`GC:3070`, `Sys/GrinderSystem.luau:408-413, 483-511`); output goes to a party-shared pool (`Sys/CraftingSystem.luau:49, 566-585`).
- **"Piles"** are only a pickup-targeting fix for overlapping items (DOC `docs/specs/pile-targeting.md:1-23`), not a storage feature.
- **Rock → fuelled generator:** swing ×3 per stage → tap each drop into the bracelet → walk back → drop each item at the generator (`SG:1091-1141`). One station.
- **Rock → crafted item:** same, then drop each item into the grinder → open fabricator → pick card → Craft (3 s reveal, `GC:3106`) → grab output → equip. Two stations, both inside the 48-stud bubble (`GC:3528-3529`).
- **Map supply (DOC, older seed run):** 128 deposits / 284 stages, solo (`docs/WorldGenerationQA.md:171-175`). INFERENCE: the whole map is about 850 T1 swings, 11 minutes of swing time.

## 2. Generator

Fuel credit = raw × 1.5 × (2.5 if ore) × class (`SG:999-1005`, `GC:3415, 3420`). Coal Fragment 11.25, Coal Chunk 56.25, Sword/Rifle corpse 30, Brute 52.5, emergency cell 30. One Coal stage = **67.5**; one Rich Coal node = **202.5**.

| Level | Fuel requirement | Drain (%/s → units/s) | Health | Unlocks (region radius, recipes, astronauts) |
|---|---|---|---|---|
| 0→1 | 20 (startup) | none | — | — |
| 1 | 100 | 0.2 → 0.2 | 250 | Landing Basin 128; Bracelet T1, Knife, O2 T1, Repair Hammer |
| 2 | 300 | 0.15 → 0.45 | 450 | Ejecta Fields 256; Rifle, Battery, Pickaxe T2, Bracelet T2; 3 landers, 1 astronaut |
| 3 | 750 | 0.1 → 0.75 | 700 | Fracture Belt 512; Pickaxe T3, O2 T2; 3 drill sites, 2 astronauts |
| 4 | 1,500 | 0.05 → 0.75 | 1,000 | Shattered Highlands 896; Bracelet T3, O2 T3; 4 rover wrecks (4 astronauts), habitat, relay |
| 5 | 0 | 0 | 1,400 (regen 10/s after 10 s) | Deep Frontier 1,536; Pickaxe T4; mass driver, containment, 2 anomalies |

CODE: `GC:3404-3410, 3517-3523, 3535-3547, 3735-3742`; `Cfg/POICatalog.luau:21-146`; recipes `GC:3191-3369`.

- Each level-up starts the next bar at 50 % and discards overflow (`Mod/ShieldFuelRules.luau:56-69`); a level-up waits for the next terrain band to be ready (`SG:242-245`) and fully heals the generator (`SG:1193-1195`).
- **At level 5 fuel neither drains nor is accepted** (`SG:1456-1467`, `Mod/ShieldFuelRules.luau:24-35`). Metal ore then has no sink except Coal/Iron for batteries and spare weapons.
- Fuel at 0 (levels 1–4): bubble air, grinder and fabricator stop (`SG:682-684`); restart needs 50 credited and returns only what was paid (`SG:1164-1177`). `GENERATOR.RESTART_FUEL_PERCENT = 20` is validated but no longer applied (`SG:73, 773-775`), so the old restart arbitrage (50 fuel buying back 20 % of the bar) is closed.
- **Health and repair (CODE, built 2026-11-15):** alien hits remove health, never fuel (`SG:1216-1246`). At 0: 60 s Life Support Critical, recover at 30 % or lose the run (`GC:3536-3537`, `SG:1490-1501`). Repair is a free hold within 18 studs: 1.5 %/s by hand, 4.5 %/s with the hammer (`GC:3541-3544`), so 20 s / 6.7 s to clear critical and 67 s / 22 s for a full bar (INFERENCE). The hammer is lost on death (`Sys/GeneratorRepairSystem.luau:76-82`).

**Solo minutes to each level (INFERENCE; needs a stopwatch playtest).** Fuel to add = half the requirement (bar starts at 50 %): 50 + 150 + 375 + 750 = **1,325**, plus the 20 startup = 1,345. That is 19.9 Coal stages = 60 T1 swings = 48 s of swinging, 40 items. Trip model: sprint 4–11 s each way to deposits 92–256 studs out (`Cfg/ResourceCatalog.luau:229`), mine 2.5 stages (6 s), 5 pickups (~5 s), 5 feeds (~3 s) ≈ 25–35 s per 5-item trip carrying ~169 credited.

| Step | Add + drain during the step | Trips | Cumulative focused mining |
|---|---|---|---|
| 0→1→2 | 20 + 50 | 0: the 3 opening corpses credit 90 (30 → L1 at 50 %, +30, +30 → 110 %) | ~0 min |
| 2→3 | 150 + ~20 | 1 | ~1 min |
| 3→4 | 375 + ~65 | 3 | ~3 min |
| 4→5 | 750 + ~135 | 3 (10 slots) to 6 (5 slots) | ~6–8 min |

Raid corpses shorten this further (a day-10 solo raid drops 6 × 30 = 180, `GC:1911-1918`). The allocator plans at least 2,375 raw ore fuel per world (`src/server/Modules/ResourceAllocator.luau:267-300, 327`), which is 8,906 credited against the 1,345 needed: fuel is about 6.6× over-supplied (INFERENCE).

## 3. Oxygen

CODE: drain 1/s, ×2 sprinting (`GC:852-853`); refill empty-to-full in 3 s at any size, only inside the fixed 48-stud bubble while powered (`GC:856`, `Sys/Oxygen.luau:164, 196-198`, `SG:1324-1337`); 5 HP/s at zero (`GC:866`). Walk 10, sprint 24 studs/s (`GC:894-895`). No field refill exists.

| Tank | Cost / gate | Max one-way beyond bubble, walk (5 × tank) | Sprint (6 × tank) | Edge it just reaches | Slack at that edge (sprinting) |
|---|---|---|---|---|---|
| 45 | start | 225 | 270 | L2 edge (208 out) | 10 O2 |
| 90 | 1 Iron 1 Coal, L1 | 450 | 540 | L3 edge (464) | 13 O2 |
| 165 | 1 Iron 2 Coal, L3 | 825 | 990 | L4 edge (848) | 24 O2 |
| 300 | 2 Lunacite, L4 | 1,500 | 1,800 | L5 edge (1,488) | 52 O2 |

INFERENCE from `GC:1111-1128, 3735-3742`. Sprinting always gives more range per O2 (12 vs 10 studs) at double hunger. A trip to the L5 edge is about 124 s of pure sprinting. Content placement assumes the 300 tank at every level (`Mod/WorldGeometry.luau:145-156`).

## 4. Hunger

Live (CODE `Sys/HungerSystem.luau:129-181`). 100 → 0 in 900 s walking or standing, 450 s sprinting (`GC:880-884`); it also drains inside the bubble and during raids. At zero: no sprint (`Sys/HungerSystem.luau:199-202`, `Sys/SprintSystem.luau:88`) and 5 HP every 3 s (`GC:888-889`). Foods restore 18–45 (`GC:3803-3853`).

- **Attention (INFERENCE):** one Ration Bar per 225 s walking / 112 s sprinting; under one action a minute.
- **Coupling:** sprint and the Salvager drawback only. No link to oxygen, mining, health regen or crafting. A standalone meter.
- **Supply is finite and not scaled by party size (CODE):** up to 50 outcrops (6/8/10/12/14 by level), 1–3 foods each (`Cfg/OutcropConfig.luau:8, 25`, `src/server/Modules/OutcropManifestBuilder.luau:37`); 10 POI Ration Bars (`Cfg/MapGenerationConfig.luau:375`); 16 caches; one class Ration Bar each. INFERENCE: about 3,800 hunger per world against about 10 per player-minute, so 380 player-minutes: solo 6 h, four players 95 min, six players 63 min. A large crew that skips rescues starves.

## 5. Crafting

13 recipes, one linear ladder (CODE `GC:3191-3369`; DOC table matches, `docs/CRAFTING_BALANCE.md:7-21`).

| Lv | Recipe | Cost | Effect | Stock per crew member |
|---|---|---|---|---|
| 1 | Bracelet T1 | 3 Coal | 5 slots; unlocks the catalog | 1 |
| 1 | Space Knife | 1 Iron | melee | 2 |
| 1 | O2 T1 | 1 Iron 1 Coal | 45 → 90 | 1 |
| 1 | Repair Hammer | 2 Coal | repair ×3 | 1 |
| 2 | Energy Rifle | 2 Iron 3 Coal | ranged | 2 |
| 2 | Battery | 1 Iron 2 Coal | 50 charge | 24 |
| 2 | Pickaxe T2 | 2 Iron 1 Coal | see §1 | 1 |
| 2 | Bracelet T2 | 1 Iron 2 Coal | 10 slots | 1 |
| 3 | Pickaxe T3 | 1 Iron 2 Coal | see §1 | 1 |
| 3 | O2 T2 | 1 Iron 2 Coal | 165 | 1 |
| 4 | Bracelet T3 | 2 Lunacite | 15 slots | 1 |
| 4 | O2 T3 | 2 Lunacite | 300 | 1 |
| 5 | Pickaxe T4 | 3 Lunacite 2 Crimsonite | 1 hit per stage | 1 |

- Gates (CODE `Sys/CraftingSystem.luau:624-659`): powered generator, generator level, stock (`:88-99`), previous tier, bracelet first.
- **Whole catalog once = 18 Coal, 10 Iron, 7 Lunacite, 2 Crimsonite** (INFERENCE from the table; DOC agrees, `docs/CRAFTING_BALANCE.md:123`). At 3 units per stage that is ~10 Coal/Iron stages, 3 small Lunacite nodes and 1 small Crimsonite node.
- **No branches, trade-offs or builds.** Three upgrade lines of three tiers, every tier strictly better, every player buys all of it. The level-2 "choice" (DOC `docs/CRAFTING_BALANCE.md:24-25`) costs 6 Iron + 8 Coal in total, about five stages, so it dissolves in one trip. The only build choice is the lobby class.
- **Nothing left to craft** once level 5 plus 7 Lunacite and 2 Crimsonite are in: INFERENCE about minute 15–25 solo. The last unlocks (Pickaxe T4, Bracelet T3) arrive when nothing is left to mine for.

## 6. The world

- 3,072 studs across; reveal radius 128 / 256 / 512 / 896 / 1,536 by level, a hard player boundary (CODE `GC:3735-3742`; DOC `docs/DESIGN.md:98-118`).
- **16 POIs, counts fixed every run** (min = max, `Cfg/POICatalog.luau:4, 21-146`). None at level 1.

| POI | Count | Level | Aliens (one-shot) | Cache (coins) | Astronaut | Food |
|---|---|---|---|---|---|---|
| Crashed Cargo Lander | 3 | 2 | 1 Sword | Field (15) | 1 (nearest camp) | 1 bar |
| Abandoned Drill Site | 3 | 3 | 1 Sword | Field (15) | 2 | 1 bar |
| Rover Convoy Wreck | 4 | 4 | 2 Sword | Field (15) | 4 | 1 bar |
| Buried Research Habitat / Broken Ridge Relay | 1 + 1 | 4 | 2 Sword 1 Rifle | Expedition (30) | – | – |
| Broken Mass Driver | 1 | 5 | 2 Sword 1 Rifle 1 Brute | Expedition (30) | – | – |
| Crimson Containment Site | 1 | 5 | same | Crimson (50) | – | – |
| Crimson Impact Anomaly | 2 | 5 | 1 Sword 1 Brute | Crimson (50) | – | – |

CODE `Cfg/POICatalog.luau:147-249`, `Cfg/CacheCatalog.luau:50-108`. Encounters fire once, within 72–100 studs, from day 2 (`Sys/POIEncounterSystem.luau:85-90, 325-341`). Caches: 0.6 s hold, one guaranteed item + 2 rolls (`Sys/LootCacheSystem.luau:191-248`). Exploring pays 390 coins from caches + 175 from astronauts per run (INFERENCE).
- **Seeded per server** (`Sys/MapGenerationSystem.luau:211`): terrain and formations, positions of POIs, deposits and outcrops, deposit sizes, outcrop and cache loot rolls (`Mod/OutcropRules.luau:55-67`, `Sys/LootCacheSystem.luau:175-189`). **Fixed:** POI types and counts per level, astronaut count and levels, region order and materials, recipes, raid schedule.
- Exploration rewards beyond ore: food, batteries, a few Chunks, coins, astronauts. No blueprints, unique items, lore pickups or permanent unlocks found in the run.

## 7. Astronauts

- 7 per run: 1 at level 2, 2 at level 3, 4 at level 4 (`GC:3600-3602`, `Cfg/POICatalog.luau:93, 109, 129`). None at level 5.
- Flow (CODE `Sys/RescueSystem.luau:661-707, 770-847`): 1 s hold (needs the site's generator level) → ragdoll → drag or store in one bracelet slot → release inside the powered bubble → 0.5 s + 1.5 s recovery.
- Reward (CODE): 25 coins to the party (`GC:3629`, `Sys/RescueSystem.luau:758`) and **+1 day per day boundary for the rest of the run** (`Sys/DayCycle.luau:89`, `Mod/RunModeRules.luau:51-62`).
- Afterwards they only patrol the bubble, invulnerable, at most 3 walking (`Sys/RescueSystem.luau:734-768`, `GC:3633`). No jobs or perks. DESIGN promises "perks" and variants later (`docs/DESIGN.md:28, 290-292`).

## 8. Time

- Day = 120 s (`GC:254`). A boundary advances 1 + rescued days. The clock pauses in every raid state (`GC:262`, `Sys/DayCycle.luau:234-252`).
- Raids come every 2 boundaries, counted in boundaries, not displayed days (`GC:1580-1583`, `src/server/Modules/RaidCadenceRules.luau:5-26`); the tier is picked by displayed day (`GC:1874-1875`). So rescues mean fewer raids per run, each a bigger step up.

| Scenario (INFERENCE; raid ≈ 1.5 min assumed, not measured) | Boundaries | Raids | Real time |
|---|---|---|---|
| Solo, no rescues | 99 | ~49 | 198 min clock + raids ≈ 4.5 h |
| Solo, rescues at min 6, 16, 16, 30–42 | ~24 | ~12 | ≈ 65–70 min |
| Four players, 7 rescued by min ~18 | ~18 | ~9 | ≈ 50 min |
| Floor (8 days per boundary from the start) | 13 | 6 | ≈ 35 min |

| Day | Efficient solo (minute) | What the player is doing (INFERENCE) |
|---|---|---|
| 10 | ~12 | Generator level 4–5, Coal/Iron gear crafted, third or fourth raid (6 Swords), drill-site rescues |
| 25 | ~22 | Level 5; hunting Lunacite and Crimsonite for the last three recipes; hauling rover-wreck astronauts 500–900 studs |
| 40 | ~29 | Everything crafted. Left: remaining astronauts, level-5 POIs for coins, food runs, a raid every 4 minutes |
| 70 | ~40 | Days pass 7–8 at a time. Waiting at the generator, repairing, eating, one Red Alert raid |
| 95 | ~47 | One Last Stand raid, then day 100 on the next boundary |

Without rescues the same content is exhausted by about day 12 and 88 days (about 4 hours) remain.

## 9. Content exhaustion timeline

| Track | Last new thing | When (INFERENCE unless cited) |
|---|---|---|
| Generator levels | Level 5 | ~8–15 min of play |
| Map regions | Deep Frontier | same moment |
| Recipes | Pickaxe T4 | ~15–25 min |
| POI types | Mass Driver, Containment, Anomaly | on reaching level 5 with the 300 tank |
| Astronauts | 7th, in the level-4 ring | ~30–45 min solo |
| Enemy types | Rifle at day 20, Brute at day 35 (CODE `GC:1920-1939`) | 3 types total (`GC:1297`) |
| Raid tiers | LastStand, day 95 (`GC:1974-1984`) | counts only |
| Goal ladder | "Generator level 5", then Day 50 / 75 / 100 | `Cfg/FoundationConfig.luau:195-206` |

After that nothing new arrives. Infinite mode adds only +10 % alien stats per 10 days and respawning ore and POI food (`GC:274-290`).

## 10. Variety and surprise

- No weather, random events, run modifiers or rare spawns anywhere in `src` (grep; CODE absence).
- Run-to-run difference is map layout only (§6).
- `CampConstructionSystem` is **not base building**: it holds the generator and machines non-collidable for the 2.4 s opening build-in animation (`Sys/CampConstructionSystem.luau:98-151`, `GC:351-361`). The only visible camp change is the generator model per level (`GC:3435-3441`). The air bubble is 48 studs at every level (`SG:697-698`).

## 11. Decisions and chores

Real decisions:
1. How far to go on this tank, and when to turn back (the best tension in the loop).
2. Sprint or walk (range and time against hunger).
3. Rescue now or later: each astronaut shortens the run and steepens raid tiers.
4. Leave camp or stay to defend and repair when a raid is due (30 s callout, `GC:1592`).
5. Co-op: who gets the per-player upgrades first from the shared pool; who hauls, who guards.
6. Early only: burn Coal or grind it; craft order at levels 1–2 (short-lived, §5).

Chores with no decision: tapping each drop in and out of the bracelet; feeding the grinder; eating; holding Repair (free); crossing emptied inner rings (ore never respawns); waiting out the day clock after level 5.

## 12. Unfinished, dead or mismatched

- **Dead resources:** Rosalite, Veridite (no use); Silver, Bismuth, Gold (fuel only, and fuel ends at level 5).
- **Retired config still present:** `SACK.STARTING_CAPACITY` (`GC:2165`, unread); `GENERATOR.RESTART_FUEL_PERCENT`, `MAX_LEVEL_REGEN_*` (validated only, `SG:73-85, 773-775, 865-868`); `MC:52-53` node respawn; `MC:106-162` and `Cfg/MapGenerationConfig.luau:357-372` legacy ore regions (fallback only, `Sys/OreSpawner.luau:1525-1531`); `ResourceCatalog.TRACE_POLICY` (`Cfg/ResourceCatalog.luau:181-187`; DOC says not emitted, `docs/ResourceProgression.md:226-227`); `RESCUE.RECOVERY_ANIMATION_ID = ""` (`GC:3661`).
- `PHYSICAL_SHIELD` 48→96 (`GC:3372-3376`) still drives content reach and raid spawn distance (`Mod/WorldGeometry.luau:112-117, 155, 176-182`) though the dome it described is gone.
- **Unused or empty code:** `Mod/DayProgressionRules.luau` (referenced only by tests); `StartingWorldItemSpawner` with `STARTING_SPAWNS = {}` (`GC:2160`); `GroundToolSpawner` with every tool `spawnInWorld = false` (`GC:949-1055`).
- **In DESIGN, not in code:** astronaut perks and variants (`docs/DESIGN.md:28, 290-292`), supply drops (`:647-649`), animals (`:651-653`).
- **Stale docs:** `docs/DESIGN.md:45, 57-61` (dome collapse, restart at 20 %; still printed, though `:46-56` flags them superseded); `docs/DESIGN.md:256-259` omits the Repair Hammer; `docs/ResourceProgression.md:47-53, 191-194` (old recipe demand; says the tank plan is 150 and upgrades "not implemented", code has 300 and three live upgrades, `GC:851, 1111-1128`); `GC:865` comment says 6.7 s to suffocate, 5 HP/s gives 20 s (`docs/DESIGN.md:177-178` agrees with 20 s).
## Not verified

No playtest was run. All minute figures are arithmetic from config. Raid duration, real pickup time on touch and the live deposit count under today's recipes (the 128/284 figure is from an older generation version) need measuring.
