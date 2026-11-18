# 100 Days on the Moon — Executive Game Direction Report

2026-11-17 · Claude (director's review requested by Sree) · branch `codex/lobby-roster-balance-20261008`

**Status: proposal.** Nothing here changes a game rule. Every change below needs its own spec in [specs/](../specs/README.md) and approval before any code, per `AGENTS.md`.

**How to read the evidence labels**

- **CODE**: read in source or config on 2026-11-17 by a read-only audit. Each audit note carries the `path:line` citations.
- **RECORD**: a project document says so.
- **SOURCED**: outside research, with the URL in the research note.
- **JUDGMENT**: my own reasoning. Every minute figure about our game is arithmetic from config, not a stopwatch, and is marked (verify).

**Evidence base** (all in [research-notes/](research-notes/))

| Note | Covers |
|---|---|
| [audit-first-session](research-notes/audit-first-session.md) | Joining to the end of the first real raid, second by second |
| [audit-core-loop](research-notes/audit-core-loop.md) | Resources, generator, oxygen, hunger, crafting, world, time, content exhaustion |
| [audit-threat-death-coop](research-notes/audit-threat-death-coop.md) | Enemies, raids, difficulty curve, death, day 100, co-op, session rules |
| [audit-meta-lobby-monetization](research-notes/audit-meta-lobby-monetization.md) | Saved data, coins, classes, shop, daily systems, analytics |
| [audit-qa-and-feedback](research-notes/audit-qa-and-feedback.md) | The October QA review (I01–I39), all outside feedback, DESIGN.md contradictions |
| [audit-session-log](research-notes/audit-session-log.md) | Design chronology, human play evidence, testing debt, where effort went |
| [research-99n-design-teardown](research-notes/research-99n-design-teardown.md) | 99 Nights in the Forest, system by system |
| [research-99n-audience-sentiment](research-notes/research-99n-audience-sentiment.md) | Who plays 99 Nights, badge funnel, sentiment, creator formats |
| [research-lane-and-benchmarks](research-notes/research-lane-and-benchmarks.md) | The "survive N days" lane in November 2026, space entries, benchmarks, audience gate |
| [research-99n-history-growth](research-notes/research-99n-history-growth.md) | 99 Nights launch timeline, growth, update cadence, decline, team |

**Limits of this review**

- No QA report was attached to the request. I used the October 12–13 review and backlog ([qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)), the archived source report, and the November 5 release list. If a newer report exists, section 3 needs a second pass.
- Studio was not connected, so nothing was played. The first-five-minutes review is reconstructed from code.
- Nobody could read the 99 Nights tutorial text, PC Gamer article bodies or any video transcript. A five-minute recording of a fresh 99 Nights run would close that gap.

---

## 1. Executive summary

**The game is a well-presented 20-minute game stretched across 100 days.** The opening is polished and the atmosphere is the thing testers praised most. But the audits show the run's content ends early and the rest is waiting:

- All five generator levels, all 13 recipes and all five regions can be finished in roughly the first 10–25 minutes (CODE + JUDGMENT, verify).
- At generator level 5 the fuel loop switches off in code. The campfire stops needing wood.
- The last new enemy arrives on day 35. Day 100 has no finale; the counter ticks over and the run ends.
- Death is permanent. There is no revive, no ping and nothing two players must do together.
- A run pays coins only for rescues and caches. Dying on day 5 pays 0. Winning pays nothing extra.

**The competitor's players quit for the reason we are about to ship.** Lapsed 99 Nights players say "nothing left to do" and "the same thing every run", not "too hard" (SOURCED). That game has two upgrade tracks, about 40 classes, chests, a biome roll, bosses and a biweekly update, and still gets that complaint. We have one linear ladder.

**The Moon setting will not carry the game.** Ten space or sci-fi entries already exist in this lane with under 600 players between them. Two describe our exact verbs (SOURCED). What separated the follow-ups that held players was a new core verb, a like ratio near 92% or higher, and updates that kept coming.

**The process, not only the design, needs to change.** About 49% of logged sessions went to presentation and about 9% to rules, balance and content. No human session past day 10 is on record, no real-phone session by the owner or an agent, and no two-client test. The core rules changed five times in the last ten days with no play validation (RECORD).

**My recommendation: delay launch, stop polishing, and spend the time on the middle of the run.** In order:

1. Measure before changing anything else: real playtests, a full analytics funnel, a stopwatch on the numbers in this report.
2. Make the first five minutes playable within 30 seconds and losable only on purpose.
3. Make death recoverable by a friend.
4. Rebuild the mid-game around the one thing that is ours: air. Let players extend the air bubble outward with what they mine.
5. Give every 10–15 minutes a milestone that pays, and give day 100 an ending.
6. Give players a reason to return that is not a login reward.

The lunar atmosphere, first-person mining, the oxygen tether, the generator reveals, the rescue carry and the raid landing are worth keeping. Hunger, the daily class stock, the repeated opening and the +1 Bracelet Slot pass are not.

---

## 2. Current game state assessment

### 2.1 What is built and good

- A complete lobby-to-run-to-lobby loop with server-authoritative systems, reserved servers and sound receipt handling (CODE).
- A distinctive look. Six of eleven QA testers praised atmosphere, graphics and UI, including the critical ones (RECORD, P01).
- Oxygen as a tether. Each tank just reaches the next region's edge. Deciding how far to go and when to turn back is the best decision in the game (CODE + JUDGMENT).
- Generator levels that push the fog back to a new named region. This is the same backbone 99 Nights uses (campfire level opens map rings).
- A rebuilt tutorial with arrows, a ground trail and three-word step cards, written after the owner watched a new player read none of the old text (RECORD).

### 2.2 What the run actually is

| Track | Last new thing | When it arrives |
|---|---|---|
| Generator levels | Level 5 | About 8–15 minutes of play (verify) |
| Map regions | Deep Frontier | Same moment |
| Recipes | Pickaxe T4 | About 15–25 minutes (verify) |
| Astronauts | Seventh, in the level-4 ring | About 30–45 minutes solo (verify) |
| Enemy types | Brute | Day 35; three types in total |
| Raid tiers | "Last Stand" | Day 95; counts only |
| Goal ladder | "Day 50 / 75 / 100" | After generator level 5 |

Source: [audit-core-loop](research-notes/audit-core-loop.md) sections 2, 5 and 9; [audit-threat-death-coop](research-notes/audit-threat-death-coop.md) section 5.

Facts behind that table (CODE unless marked):

- **Fuel is about 6.6 times over-supplied.** Levels 1–5 need 1,345 credited fuel in total. One rich coal node credits 202.5. The three opening alien bodies alone take the generator to level 2. This is the result of the ×1.5 and ×2.5 fuel buffs of November 5–6.
- **Level 5 neither drains nor accepts fuel.** Silver, Bismuth and Gold are fuel only, so they lose their only use at that point. Rosalite and Veridite have no use at all. Five of nine ores are dead or near-dead.
- **Crafting is one ladder with no branches.** The whole catalog costs 18 Coal, 10 Iron, 7 Lunacite and 2 Crimsonite. The last pickaxe unlocks when nothing is left to mine for.
- **Astronauts are the real clock.** Each of the seven adds a day to every 120-second day change for the rest of the run. A run is about 4.5 hours solo with no rescues, 65–70 minutes solo with rescues, and about 50 minutes for four players (JUDGMENT, verify). After the rescues, days pass seven or eight at a time while players wait at the generator.
- **Rescues also remove raids.** Raids follow day changes, not displayed days. A full-rescue run sees about 12 raids, not 49.
- **No variety systems exist.** No weather, events, modifiers or rare finds. Only the map layout differs between runs; POI types and counts are fixed.
- **Hunger is a standalone meter.** It gates sprint and nothing else. Food is finite and does not scale with party size.

### 2.3 Threat, death and co-op

- **Three enemies, one behaviour.** All walk at the generator or the player and hit; the Rifle alien keeps its distance. No hazards, bosses or area attacks.
- **Generator threat is flat.** At most three aliens strike it at once, about 7–9 health a second whatever the raid size. One hammer repairs faster than any raid can damage, and repair is free. A raid older than 300 seconds is deleted. Holding Repair may trivialise every raid (JUDGMENT, verify in play).
- **Combat is a stat check with light spacing.** No block, dodge, weak point or weapon upgrade. The only healing in code is the Medic's aura.
- **Death is final after the opening.** Weapons are destroyed, not dropped. Dead players spectate and still count toward raid size.
- **Day 100 has no fight.** The day change that reaches 100 ends the run as a win. Winning grants a Wins count and Best Day. No coins, no unlock.
- **Nothing needs two players.** No revive, two-person carry or role gate. Classes are 5–15% stat changes. The Salvager's +15% mining never saves a swing, and the −10% classes cost 33–100% more swings at some tiers.
- **No communication tools.** No pings, Quick Words or player markers. About a third of Roblox's daily players cannot use text chat at all, and age bands block much of the rest (SOURCED).
- **Leaving is final,** no friend can join a run in progress, and there is no AFK handling.

### 2.4 Meta and the reason to return

- **Coins ignore days and wins.** Rescues pay 25 each and caches 15–50. The ceiling is 565 a run. A loss on day 5 pays 0.
- **The coin economy ends in one to two weeks.** Five classes cost 3,400 coins in total. Daily logins pay 1,100 a week and quests up to 240 a day (JUDGMENT).
- **A 20-run player has almost nothing a new player lacks.** No unlock tree, cosmetics, titles or badges. `BadgeService` is not used anywhere.
- **The shop is built** (13 products, 3 passes, live prices) and untested with a real purchase. The +1 Bracelet Slot pass is direct in-run power. VIP sells a gold tag that no code draws. Gift product ids are all 0. Launch codes are placeholders.
- **Analytics see the opening and save health only.** Nothing logs the lobby, cutscene skips, lessons, raid outcomes, cause of death, day reached, or the shop.

### 2.5 Process

Source: [audit-session-log](research-notes/audit-session-log.md).

- **Human play on record:** 11 paid testers for 30 minutes each on an unknown build; one measured owner run that died around day 3; a handful of owner sessions with no recorded length, device or day reached. Nothing past day 24. Every later-day check was an agent jumping days in fast mode.
- **Open checks never closed:** about 60 real-phone or touch items, 20 two-client items, 14 long-run items, 8 purchase items. No frame rate, memory or heartbeat figure exists for any device.
- **Rework counts:** tutorial 11 passes, run intro about 17 sessions, fabricator menu 8 passes and 4 looks, generator and fuel rules 6 passes (5 of them in ten days).
- **The game was published on 2026-11-05.** No publish is recorded since; 97 commits are unpushed and three carry deploy-order hazards. The state of the live build is unknown.
- **DESIGN.md is stale.** It contradicts itself on the dome, mid-raid fuelling and oxygen thresholds, and still says "Phase 1 (NOW — gray boxes only)". Its Phase 2, "stranger playtests; iterate on the loop", is the phase the record shows least of.

---

## 3. QA report findings and independent evaluation

Full table of all 39 issues and 4 positives: [audit-qa-and-feedback](research-notes/audit-qa-and-feedback.md) section A.

### 3.1 What the test could and could not tell us

- 11 testers, paid 250 Robux for 30 minutes and three suggestions, briefed to say where the game "gets boring". Build unknown; all attachments lost (RECORD).
- Farthest anyone got: Day 24 in 38 minutes. One more reached about Day 20. At least three never passed Day 3–5.
- So the test covered the first fifth of the run. It says nothing about generator levels 4–5, the Brute, late POIs, the win, a second session or unpaid interest.

### 3.2 The significant issues

| Issue | Player impact | Underlying cause | Bug or symptom | Priority | Did the fix solve the cause? |
|---|---|---|---|---|---|
| I02–I06 confusion (8 of 11 testers) | Did not know what to do or what machines were for | Guidance was text nobody reads; the bracelet is a single gate hiding storage, weapons and oxygen upgrades | Design symptom | Critical | Half. The tutorial was rebuilt. The gate is unchanged, and no stranger has played the new tutorial |
| I07 no food lesson (4 testers; one starved) | Death by an untaught meter | Food is hidden, finite and untaught. The food-making path was removed with no replacement | Design symptom | High | No. No status, no lesson in code |
| I19 first-raid deaths | Repeated deaths around day 3 | Fuel was air, defence and upgrade progress at once | Design symptom | Critical | Probably over-corrected. Five overlapping levers landed (damage ×0.35, gentler tiers, mid-raid fuelling, fuel buffs, generator health). Early difficulty is now unknown and may be too low |
| I20 raids too frequent | No time to recover | Raids run on a clock, not on readiness | Design symptom | High | Partly. Day pauses in raids and a countdown exists. Cadence is unchanged and the measurement plan never ran |
| I23 repetition by day 20, I24 nothing to craft after level 3 | Boredom | The loop adds no new verb after generator level 3 | Design symptom | **Critical** | No. Parked |
| I26 run length | One tester projected three hours; another found rescues skip too much | Run length is undefined: 50 minutes to 4.5 hours depending on rescues | Design symptom | High | No. Parked and never measured |
| I27 classes unappealing | No wish to grind | Small stat trades with a drawback on every paid class; a run barely pays coins | Design symptom | High | No. More classes were added with the same shape |
| I28 no premise | "Why am I here?" | — | Clarity | Medium | Answered with a 63.9-second cutscene, which created the largest first-minute problem (section 6) |
| I10, I32 phone UI and one slow phone | Unreadable shop, a 10-second freeze | No real-device testing | Process | High | No. "Fix the mobile UI" is blank on the release list; the phone was never profiled |
| I12, I15, I17, I18 cursor trap, tap-per-swing, melee misses, health bars | Friction | Isolated | Bugs | Done | Yes, verified in code |

### 3.3 Where I disagree with the QA lead

- **The lead was right about method** (reproduce first, one lever at a time, do not redesign from one report) and the project then did not follow it.
- **"Clearer wording" (priority 1) treats a symptom.** Players who do not read are not helped by better text. The cause is the single gate and text-first teaching.
- **"Prototype one enemy or event" for I23/I24 treats boredom as a content count.** The cause is structural: the run's goals end at minute 20.
- **The Park list was the retention list.** I23, I24, I26 and I27 are the four issues that decide whether a player comes back. They were parked while the cheap single-tester issues were fixed. That ordering should be reversed.
- **Too thin to act on:** I22 (solo hard), I25 (level-3 drain), I13 (first person). One tester each. Do not tune from them; measure.

---

## 4. 99 Nights in the Forest: competitive analysis

Sources: [research-99n-design-teardown](research-notes/research-99n-design-teardown.md), [research-99n-audience-sentiment](research-notes/research-99n-audience-sentiment.md), [research-lane-and-benchmarks](research-notes/research-lane-and-benchmarks.md), and the earlier knowledge-base note on the genre. Reliability: prices and counts from Roblox's own APIs are solid; mechanics come mostly from fan wikis and guide sites that copy each other; developer intent comes from one staff spotlight and one press interview.

### 4.1 History and scale (SOURCED)

- Three developers in New Zealand; built in about three months from March 2025; public launch June 2025. The place was created 2025-03-04, which explains sources that say "released March".
- Peak 14.15 million concurrent on 2025-10-04 (tracker). Now about 83,000 playing, with update days at 1.4–1.9 million. Approval near 90–91% for 16 months.
- Concept in the developers' words: the "survive N days" trend, plus Dead Rails, plus a cozy forest. Small scope, fast iteration, watch players who do not know they are watched.
- Updates every two weeks since June 2026 (weekly for 43 weeks before, then an eight-week pause that cost almost nothing). Update days run about nine times the ordinary daily peak.
- **It was public before it broke out.** An archived page shows it live as "99 Days in the Forest" on 2025-05-28. It was renamed and took off in the week of June 9: 6,846 playing on June 12, about 114 thousand on June 19, a million on July 18. No evidence of featuring, ads or one causal video was found.
- **It reached about 190 thousand concurrent players before classes and diamonds existed.** The run itself carried the breakout; the meta came after.
- **The 14 million peak was a one-hour Saturday "Update Party" spike.** The weekday baseline peaked near 2 million in late August 2025 and was already falling. Daily visits are down about 92% from September 2025, mostly while updates were still weekly. No update type visibly lifted the baseline. The like ratio never moved.
- **Not a first hit.** The designer's earlier Break In games have 3.0 and 1.05 billion visits, and he discarded five prototypes just before this one.
- **The rotating class stock appears to have been removed on 2026-09-19** (one wiki; verify in game).

What this adds (JUDGMENT): the core run must hold players on its own before any meta is worth building; a scheduled community event creates spikes more reliably than new content does; and even the leader could not stop decay with weekly content, so plan for a floor, not a plateau.

### 4.2 Why players stay: the mechanisms

| What it does | Why it works (JUDGMENT) | Behaviour it produces |
|---|---|---|
| **A goal a seven-year-old can say**, in the title, on a counter | Clear goal | Players set "one more night" targets |
| **Night 1 is a rehearsal.** The Deer is visible but does not attack; a night-2 cutscene then makes it hunt | Safe mastery before loss is possible; anticipation | Players learn "night means stay by the fire" without dying |
| **The first upgrade costs six logs** and visibly changes the fire. A chest inside the safe ring can hold a diamond | Endowed progress; variable reward | Every new player owns an upgrade before the first night |
| **Two upgrade tracks at spawn.** Campfire (6 levels, steep fuel curve) gates the map and the children. Bench (5 levels) gates recipes; levels 4 and 5 need raid and boss drops | Nested short, medium and long goals; the threat becomes a reward source | Nobody asks "what next" |
| **The fire's cost curve changes the verb.** 6 logs, then 11, then 50+, then 275+. Automation (biofuel, oil, children's jobs) arrives at the same moment hand-feeding stops working | Problem and tool introduced together | Gatherers become logistics managers |
| **Each map ring holds something the last cannot give**, and a named, guarded objective (a child) | Escalating commitment with visible payoff | Players push outward |
| **One rule-making threat.** Dark outside the firelight is death; light is safety. Each other monster is one verb (stop moving, sidestep together) | A learnable threat model; knowledge is progression | Players teach friends; clips are readable |
| **Raids are announced three times and the first is tuned to be won** | Anticipation, then early competence | The away team gets a decision, not a surprise |
| **Death is personal and a friend can reverse it for free.** Bodies can be carried. Paid revives exist beside the free path | Social obligation; rescue stories | Friends are the cheapest insurance |
| **Beds and children speed the counter** (up to 9 days a night). They make the run shorter, not easier | Pays skill in time; goal gradient | A 7.4-hour run becomes 60–90 minutes |
| **Placeables answer a pain the player has felt** (wet logs, full sack, long walk, dead friend) | Competence and autonomy | The camp at minute 40 looks different from minute 10 |
| **Class tasks count across runs.** Three levels per class; some cannot level solo | Progress that survives failure | A run that ends on night 6 still counted |
| **Badges redefine the goal** (no deaths, under 90 minutes, five players, no meat) | Authored challenges | Run 10 has a private goal; creators copy the formats |
| **One biome of three is rolled per run**; events can be forced with owned items | Cheap variety | "Same place, different neighbour" |

### 4.3 Where 99 Nights is weak (SOURCED)

- **The daily class stock is its most criticised system.** The complaint is the combination: scarce diamonds, a random daily window, and an escalating Robux fee to re-roll the window.
- **The late game is thin.** Raids top out at eight better-armed cultists. Novelty comes from biome monsters, bosses and events.
- **Scaling is fixed by starting head-count** and never drops when players leave.
- **Quitting reasons:** "nothing left to do", "the same thing every run", random-feeling weekly events.

### 4.4 The lane in November 2026 (SOURCED)

- Past its peak, not closed. Every game sits at 1–16% of its own peak.
- Re-skins are dead: of 40 search results for "99 nights", 28 have under 50 players.
- Two October 2026 launches with a new verb reached 17–19 thousand players in five weeks (a prison dig; a river raft).
- **Space has been tried ten times and has not worked for anyone.** "Lunar Escape" (Moon, mining fuel and ore, crew, rescues) sits empty at 46% likes. "Survive 7 Days on Mars" (ore, oxygen, aliens) has 95% likes and no players.
- Holders average 18–19 minutes of playtime per visit on Rolimon's measure; faders 12–15.
- An 85% like ratio is a warning line: every older entry at or below it has under 600 players.

---

## 5. Player demographics and audience analysis

| Question | What is verified | What is a proxy or estimate |
|---|---|---|
| Age | 99 Nights is labelled Maturity: Minimal. Its designer says the players are kids (SOURCED) | No age split for the game exists. Platform, age-checked users, Q3 2026: 34% under 13, 37% 13–17, 29% 18+. Only 64% of daily users have age-checked |
| Geography | The game ships in 19 languages | Platform: US and Canada about 17% of daily users; APAC plus Rest of World about 59% |
| Device | Players report mobile crashes after heavy updates | No current official split. Treat as mobile-majority. About 65% of a typical game's players are on Android, most with 2–4 GB of memory |
| Session | Average playtime per visit 14–19 minutes for 16 months (tracker) | — |
| How far players get | **Badge funnel (Roblox API):** of accounts that got the campfire to level 3, 55% reached day 10, 19% day 50, 12% day 100. Two-thirds of finishers have a sub-90-minute run | Roughly 45% are tourists who never reach day 10; about 12% finish; about 4% go on to 250 days |
| Solo or group | At least 44% of accounts past the opening have revived a teammate. Only about one finisher in ten has finished with five players | Group play is common, not universal. Solo is a real mode |
| Who writes feedback | — | Dedicated niches (challenge runners, builders) are each under 1% but write nearly all the feedback |

**What this means for us (JUDGMENT)**

- Design the first 15 minutes as a complete arc. Most visits end there.
- Half of players who pass the opening never see day 10. The first ten days must contain the game's best moments, not its tutorial.
- Solo must work. Co-op must work without text chat.
- The audience gate matters more than marketing: a new game is shown only to age-checked players aged 16 and over until it logs 250 plays by "highly engaged" players in 60 days (still 250 in the live doc on 2026-11-17; a cut to 100 is promised and unconfirmed). First impressions and votes will come from an older audience than the eventual one.

---

## 6. First-five-minute experience evaluation

Source: [audit-first-session](research-notes/audit-first-session.md). All times are sums of config values (verify with a stopwatch on a phone).

### 6.1 What happens today

| Moment | Fast player who skips | Slow new player who watches |
|---|---|---|
| Daily Rewards popup covers the lobby | 0:02 | 0:02 |
| Queue confirmed | 0:08 | 1:10 |
| Cutscene starts | 0:40 | 1:50 |
| **First control in the run** | **0:43** | **2:54** |
| First alien hit | about 1:00 | about 3:25 |
| First death risk (20-second oxygen clock) | 1:26 | 4:46 |
| First craft (bracelet) | 2:45 | 8:20 |
| First real raid lands | 5:48 | 9:33 |

### 6.2 Assessment against the questions asked

**First 30 seconds**

- *Premise understood?* No. It is carried by eight typed captions inside a skippable cutscene. A weak reader gets none of it.
- *Visually compelling?* Probably, once the run starts. The lobby opens with a reward popup.
- *Reason to care?* Not yet.
- *Friction?* Yes: a popup at two seconds, no pointer to the launch pads, a party-size modal that reads `AWAITING SELECTION`, and two Infinite-mode pads open to brand-new players.

**30 seconds to 2 minutes**

- A new player who does not skip is still watching. Roblox reports first-play bounce in two buckets, under 60 seconds and 61–180 seconds, and both sit inside our lobby, loader and cutscene.
- The cutscene is 63.9 seconds, plays every run, and in a party needs every member to press Skip.
- Control then comes in slices: about 20 seconds of play, a 10.25-second cinematic, a fight, 5.4 seconds more.

**2 to 5 minutes**

- The first fight cannot be lost, which is right. Its build-up (screech, radio, silhouette) is dead code and never plays.
- The first death risk is the least familiar action in the game: carry an alien body to a switched-off generator on a 20-second oxygen clock, while the HUD says "Head Back to the Generator!".
- By five minutes a slow player has not crafted anything, has not left camp and has not seen the oxygen tether, which is the game's best idea.

**After five minutes**

- The first real raid lands about 253 seconds after power-up, whatever the tutorial progress. A slow player meets it with a pickaxe, at lesson 2 or 3, and death is permanent.
- A stuck lesson (Iron for the oxygen tank; the rescue walk) blocks the goal line. No "Day N of 100" display exists.
- Veterans replay pickaxe, fight, body and bracelet on every run.

### 6.3 Proposed first five minutes

Principle: one verb, one visible reward, one safe scare, then the tether. Borrow 99 Nights' rehearsal beat; do not borrow its forest.

| Time | Player does | Sees and hears | Teaches | Reward |
|---|---|---|---|---|
| Lobby, first visit only | Nothing. A first-time player with no party is placed straight into a solo run (or walks a lit path to one pad). No popups before the first run | — | — | — |
| 0:00–0:15 | Watches a 10–12 second crash: shuttle hit, hard landing, visor cracks, air hisses. First run only; later runs get a three-second title card | The generator, dark, with one red light. A suit voice: air low | Premise without reading: stranded, air matters | — |
| 0:15–0:45 | Walks to the pickaxe lying in the wreck's light and hits the glowing coal beside it. Three swings | Coal breaks into pieces that glow the same colour as the generator's empty slot | The one verb: swing | A piece of coal |
| 0:45–1:15 | Carries the coal to the generator. No timer | The generator starts, the bubble blooms, the helmet readout turns from red to blue, music comes in | Coal means air. The bubble is home | The game's first big visual; "+50 Coins" |
| 1:15–2:30 | Mines two more coal for the bracelet. The fabricator builds itself as they return | Bracelet card and nothing else on the menu | Storage; the fabricator | Bracelet, five slots |
| 2:30–3:30 | Follows the trail out of the bubble to an iron vein about 60 studs away | Oxygen ticks down for the first time. A silhouette stands on the ridge and watches. It does not approach | The tether. Something is out here | Iron; a safe scare |
| 3:30–4:30 | Returns, air refills in three seconds, crafts the oxygen tank | Tank doubles on the HUD. Goal pill: "Reach the lander" with a distance | Upgrades extend your reach | Tank 45 → 90 |
| 4:30–5:00 | Day 1 ends with a banner: "Day 2 of 100". Clock shows "They land tomorrow" | Three falling lights on the horizon | The counter; anticipation | — |
| About 6:00–7:00 | First landing: three weak aliens, cannot be lost, generator cannot be destroyed | Landing cinematic, three seconds, once | Fighting; bodies are fuel | A body to burn; a Knife recipe lights up |

Rules that go with it:

- **Multiplayer:** each player gets their own pickaxe and coal; the first coal from anyone starts the generator. A crewmate's marker shows on the HUD from second one.
- **The first real raid waits for readiness:** not before the player owns a weapon, or minute eight, whichever is first.
- **Veterans:** from the third run, start at "generator on, bracelet in hand" with a ten-second arrival.

### 6.4 What to remove, shorten, reorder or redesign

| Item | Action |
|---|---|
| 63.9-second cutscene on every run | Cut to 10–12 seconds, first run only. Keep the long version as a lobby "Watch intro" button |
| Party skip needs everyone | Majority, or auto-skip after everyone has seen it once |
| Daily Rewards auto-open at two seconds | Never before the first completed run; later, a badge on the button |
| Infinite pads open to new players | Lock until one day-100 win (or a best day of 25) |
| Alien-body-on-a-timer as the first fuelling | Replace with coal, no timer. Teach corpse fuel after the first landing |
| First Contact before the generator exists | Move after power-up, so the bubble is the first reward and the fight defends something |
| "Head Back to the Generator!" while it is off | Fix the copy whatever else changes |
| Dead prelude code | Use it for the ridge silhouette, or delete it |
| Strict lesson chain that blocks the goal line | Lessons become independent hints; the goal pill shows from minute one |
| Bracelet as a gate that hides the whole catalog | Show the catalog greyed out from the start; the bracelet is simply the first card |

---

## 7. Retention and progression analysis

### 7.1 The lifecycle today

| Stage | What motivates | What makes players leave | Goals and rewards | Anticipation for next session | Social pull |
|---|---|---|---|---|---|
| First session (0–15 min) | Atmosphere; a guided opening | 1–3 minutes without control; a permanent death at the first raid; 0 coins for a day-5 loss | Lessons; goal pill | None. The results card shows time, rescues, kills, coins | Invite button |
| First return | A daily reward (100 coins) | The full opening again; nothing new unlocked; the same map kinds | A class costs 100–900 coins against a 0–565 run | None | None |
| Early progression (runs 2–5) | Generator levels, new regions, first rifle | Everything is seen by minute 25 | Classes as ±10% trades | None | Shared coins |
| Mid-game (day 20–100 of a run) | The counter | Waiting at the generator while days pass eight at a time; raids that differ by count | "Day 50 / 75 / 100" | None | None needed |
| Long term | Leaderboard rank; Infinite mode | The coin economy is finished in one to two weeks; no badges, cosmetics, unlocks or events | The Index, which pays nothing | None | None |

### 7.2 Retention opportunities, judged

| Opportunity | Verdict | Why |
|---|---|---|
| Session-to-session progression | **Build** | Class tasks that count across runs make a failed run pay. Cheap, proven in the lane |
| Persistent goals | **Build** | Badges. Zero exist. They are free, they are challenge formats, and they give a public funnel |
| Unlockable content | **Build, small** | Start-of-run choices earned by play (a biome-style modifier, a starting kit), not power |
| Base upgrades | **Build, as the core of the mid-game** | Air relays and stations (section 9, B1). This is our differentiator |
| Meaningful crafting | **Rebuild** | Two tracks, real choices, every ore used |
| Randomised encounters | **Build, cheap first** | Two or three events on existing systems before any new enemy |
| Exploration rewards | **Build** | One unique find per POI type; trinkets for astronauts |
| Difficulty scaling | **Fix** | Scale to living players; flatten solo; let losses shrink the next raid |
| Co-op objectives | **Build** | Revive and carry first; then roles |
| Replayability | **Build** | Challenge badges, one rolled region feature, modifiers |
| Daily incentives | **Keep what exists, do not add** | Daily reward and quests are built. More logins will not fix an empty run |
| Long-term systems | **Later** | Season pass only after a steady update rhythm |

### 7.3 Weak points by the list in the brief

- **Run out of objectives:** yes, by minute 25.
- **Gathering becomes repetitive:** it becomes unnecessary, which is worse. Ore never respawns and fuel is not needed at level 5.
- **Progression too fast:** yes since the fuel buffs, by about six times.
- **Overwhelmed:** not after the opening. Before it, yes (lobby, modal, cutscene).
- **No reason to return:** yes.
- **Nothing for experienced players:** yes.
- **New players in experienced groups:** the opening repeats for everyone, raids scale by head-count including the dead, and a new player's death is final. There is no catch-up and no way to help them.

---

## 8. Critical gameplay design weaknesses

Systemic problems, not feature bugs.

1. **The run has no middle.** Progression ends at minute 25 of a 50-minute-to-4.5-hour run. Everything else follows from this.
2. **The campfire goes out as a mechanic.** Level 5 removes the fuel loop. The best-supplied resource has no sink and the central object needs nothing.
3. **Astronauts shorten the wait instead of filling it.** They are a day-skip and then scenery. 99 Nights added jobs for its rescued children a year after launch because the same hole existed.
4. **Failure is terminal and lonely.** One death removes a player for the rest of the run. Nobody can help. This is the opposite of the genre's most-praised feature.
5. **Co-op is parallel play.** Nothing rewards being together, and nothing lets a mixed-age party coordinate.
6. **Threat does not develop.** Three enemies, one verb. The generator can out-repair any raid. Day 100 is not an event.
7. **Meaningful decisions are few and early.** The audit found six real decisions; four are over by generator level 2.
8. **Hunger is a chore meter.** It is untaught, finite, unscaled and connected to nothing. It was the cause of one tester's death and no tester's fun.
9. **The reward loop is disconnected from the goal.** The title says survive days. Days pay nothing.
10. **Identity risk.** DESIGN.md calls the game a "genre successor to 99 Nights" and it copies that game's weakest systems (daily class stock, day-skip rescues) more faithfully than its strongest (revive, two tracks, placeables, class tasks, badges).
11. **Rules change without measurement.** Five generator and fuel passes in ten days, one built overnight from a single Discord post. The current difficulty of the first hour is unknown.

**Are we prioritising the right features?** No. The fabricator menu has had four looks and the run intro seventeen sessions. Raid pacing for one, two and four players has never been measured.

---

## 9. Proposed changes and design direction

**Direction in one line:** *Carry the air with you.* The forest game is about staying near a fire. Ours should be about pushing a breathable frontier outward across the Moon, with friends, and holding it.

Priority: Critical / High / Medium / Low. Complexity (Cx): Low / Medium / High.

### A. Critical launch blockers

| # | Proposed change | Current problem | Evidence | Expected impact | Priority | Cx | Dependencies | Acceptance criteria |
|---|---|---|---|---|---|---|---|---|
| A1 | **Instrument the whole funnel.** Onboarding steps from lobby load to second run; a `Run` funnel by day (1, 3, 5, 10, 20, 35, 50, 75, 100); `RunEnded` (day, cause, party size, class); `RaidResult`; `PlayerDeath` (cause); shop funnel; economy sources and sinks | Analytics cover the opening and save health only. Step 1 fires before the cutscene | audit-meta §analytics; audit-first-session §9 | Every later decision can be measured | Critical | Medium | None | Each event visible in Creator Hub "View Events" from a published test place; step numbers shared by both places |
| A2 | **Real-device and multi-client test pass.** One low-end Android phone (2–4 GB), one tablet, two and four clients. Record frame rate, memory, load time, touch reach | No device figure exists; about 60 phone and 20 multiplayer checks are open | audit-session-log §3–4 | Finds the bugs strangers will find | Critical | Low (time, not code) | A published test universe | A written sheet with numbers per device; every "(verify)" in the release list closed or logged as a bug |
| A3 | **Establish what is live, then hide it.** Check Creator Hub for the published build and audience state. Set "Exclude from recommendations" (or restrict access) until the relaunch build ships | Published 2026-11-05; 97 commits unpushed; deploy-order hazards; live state unknown | audit-session-log §7, §9 | Stops a weak build collecting bounce and dislike signals | Critical | Low | Owner access | Owner confirms the settings; a publish checklist exists and is followed |
| A4 | **First 60 seconds.** Short first-run-only intro; no lobby popup before the first run; first-time solo player routed straight in; Infinite pads locked | 0:43–2:54 to first control; popup at 0:02; no pointer | §6 | Lower first-play bounce in both buckets | Critical | Medium | A1 | Join to first swing ≤ 45 s on a phone for a new player who presses nothing but the stick; measured bounce under 60 s reported |
| A5 | **Friend-recoverable death.** Downed state at the body; a teammate carries the body into air to revive (uses the rescue carry); otherwise respawn at the generator at the next day change if it is powered and someone is alive; empty bracelet, half oxygen. Solo: one self-recovery per run at the generator. Scale raids to living players | Death is final; dead players spectate and inflate raids | audit-threat §4, §2; 99N teardown §7 | Rescue stories instead of quits; mixed-skill groups work | Critical | High | Spec; two-client tests | Two-client test: down, carry, revive works on touch; a dead player returns within 120 s when the generator is powered; raid size drops when a player is down |
| A6 | **Pay for days and for winning.** Bank coins at milestone days (see B3); results card shows what was banked | A day-5 loss pays 0; a win pays nothing | audit-meta §1; audit-threat §7 | A failed run still counts; the title's goal is the rewarded goal | Critical | Low | B3 | A loss at day 12 pays the day-10 milestone; a win pays a visible bonus |
| A7 | **Remove pay-for-power and placeholders before any purchase is live.** Drop or rework the +1 Bracelet Slot pass; draw the VIP tag or stop selling it; set gift product ids or hide gifting; replace placeholder codes; verify pass ownership server-side; one real test purchase per product | One pass is direct in-run power; several products are dormant; nothing test-bought | audit-meta §7–9, §12 | No refund requests or pay-to-win reviews at launch | Critical | Low–Medium | Test universe | Every product bought once in the test universe and granted once; no product grants in-run advantage |
| A8 | **Close the Repair exploit and confirm early difficulty.** Measure whether holding Repair wins any raid; measure the first three raids solo, duo and four | Generator out-repairs any raid; a 300 s failsafe deletes the raid; five stacked difficulty levers | audit-threat §4; audit-qa §C | A first hour whose difficulty is known | Critical | Low to measure | A2 | A table of raid length, generator health lost and deaths for 1, 2 and 4 players at days 3, 7 and 10 |

### B. High-impact gameplay improvements

| # | Proposed change | Current problem | Evidence | Expected impact | Priority | Cx | Dependencies | Acceptance criteria |
|---|---|---|---|---|---|---|---|---|
| B1 | **Air relays: the second upgrade track and our core verb.** Craftable relay pylons, placed by hand, each projecting a small air pocket (about 24 studs) while fed from the generator's fuel. A chain of relays is a road. Each relay adds to the generator's drain. Relays can be struck in raids and repaired. Later tiers: refill station, floodlight, turret post | No mid-game; fuel has no sink; five ores unused; air exists in one 48-stud bubble | audit-core §2, §3, §9; 99N teardown §3, §5; lane note §3 ("new core verb") | Fuel matters all run; every ore gets a use; the camp visibly grows; trips become planned routes; this is the pitch no forest game can make | **High (the centrepiece)** | High | Spec; fuel rebalance (C1); generator level 5 accepts fuel | At minute 40 of a playtest the map shows a player-built network; fuel income and drain are within 25% of each other for a four-player crew; testers describe the game with the word "air", "oxygen" or "base" unprompted |
| B2 | **Astronaut jobs.** Each rescued astronaut takes one station by being carried to it: Fuel Tech (feeds the generator from a bin), Miner (slow coal trickle), Medic (heals in air; speeds respawn), Guard (fixed post in raids), Lookout (raid direction a day early). They stop and huddle when the generator is critical. Cap total output near a fifth of a player | Astronauts are a day-skip, then scenery | audit-core §7; 99N "Kids Have Jobs" | A reason to rescue beyond the clock; the base comes alive; solo players get help | High | High | A5 (Medic); B1 (stations) | Each job observable within 30 s of assignment; a solo tester can leave base for three minutes with a Fuel Tech and return to a powered generator |
| B3 | **Milestone days 10, 25, 50, 75, 100.** The counter cannot skip past one. Each is a named set-piece landing with a banked coin reward and no raid on the next slot. Day 100 is a finale fight, then the win | Day skips vault tiers; day 100 has no fight; long flat stretches | audit-threat §5–6; audit-core §8 | A complete arc every 10–15 minutes; an ending worth a clip | High | Medium | A6 | A full-rescue run still fights at 10, 25, 50, 75 and 100; the day-100 fight cannot be skipped |
| B4 | **One always-there threat with one rule.** A stalker that hunts players who are outside air, kept off by light or air, never killable. It watches on day 1 and hunts from day 2 | Every enemy is "walks and hits"; nothing makes the outside frightening except a meter | 99N teardown §6 | The tether gains a face; a thumbnail; a rule a child can teach | High | High | B1 (air pockets are the counter) | Testers can state the rule after one session without being asked |
| B5 | **Two or three events on existing systems:** meteor shower (bonus ore falls outside air), solar flare (oxygen drains 1.5× for a day; relays flicker), dust storm (short sight; raid direction hidden) | No variety of any kind | audit-core §10 | Runs differ; mid-game days have texture | High | Medium | B3 (not on milestone days) | Three events live; each announced one day ahead; none fires in the first ten days of a first run |
| B6 | **Raid development.** A sapper that drains fuel until killed (around day 50); a carrier that drops a second front; let losses shrink the next raid, at most twice in a row; a 150 s quiet window after each raid | Nothing new after day 35; raids ignore team state | audit-threat §5; knowledge-base note on RimWorld and Left 4 Dead | Late days ask a new question; no death spirals | High | Medium–High | A5, A8 | Days 50–99 contain at least two behaviours absent before day 35 |

### C. Progression and content improvements

| # | Proposed change | Current problem | Evidence | Expected impact | Priority | Cx | Dependencies | Acceptance criteria |
|---|---|---|---|---|---|---|---|---|
| C1 | **Rebalance fuel around a rising curve.** Steeper level costs (in the shape 6, 11, 50, 275), lower ore credit, level 5 keeps draining and accepts fuel, relays add drain | Fuel 6.6× over-supplied; level 5 turns the loop off | audit-core §2 | Mining stays necessary; the generator stays the centre | High | Medium | Measurement (A8); B1 | Level 5 reached between minute 30 and 45 by a competent four-player crew in three playtests |
| C2 | **Use every ore.** Silver → relay wiring; Bismuth → floodlights and flares; Gold → refill stations and turret posts; Rosalite → light and stalker tools; Veridite → medical items (heal, revive kit) | Five of nine ores dead or near-dead | audit-core §1 | New regions mean new capabilities, not more fuel | High | Medium | B1, A5 | Every ore appears in at least two recipes |
| C3 | **Real choices at the fabricator.** Per-run scarcity so a crew cannot buy everything early: tank or relay, rifle or turret post. Two or three side-grade weapons | One ladder, no trade-offs | audit-core §5, §11 | Builds; arguments between friends; replay | Medium | Medium | C1, C2 | Two crews in playtests reach day 25 with visibly different bases |
| C4 | **Replace hunger with food that helps.** Remove the drain meter. Food heals (nothing else does) and gives short buffs (sprint, mining speed, oxygen efficiency) | Untaught, finite, unscaled, standalone | audit-core §4; QA I07 | Removes a death nobody enjoys; adds the missing healing; keeps food runs worthwhile | High | Medium | A5 | No hunger HUD; food use rises in playtests compared with today |
| C5 | **One unique find per POI type** (a blueprint, an astronaut trinket that levels a job, a lore tape) and one rolled region feature per run | Exploring pays food, batteries and coins | audit-core §6 | A reason to visit each site; cheap run-to-run variety | Medium | Medium | B2 | Each POI type has a find that cannot be got elsewhere |
| C6 | **Classes become verbs and cross-run tasks.** Engineer: places relays faster and sees fuel seconds. Medic: fastest revive, visible heal ring. Scout: carries bodies and astronauts at full speed, pings the nearest stranded astronaut. Salvager: bonus fragment on every third node. Security: taunt. Each class has three levels earned by tasks that count across runs. Remove drawbacks | ±10% trades; breakpoints misfire; a drawback on every paid class | audit-core §1; audit-threat §8; QA I27; 99N teardown §8 | A role in the first minute; progress that survives a failed run | High | Medium | A5, B1 | Each class has one action a teammate can see; a failed run advances at least one task |
| C7 | **Badges.** Day 10, 25, 50, 75, 100; first rescue, all seven; first revive; no-death win; win under 60 minutes; solo win; six-player win; five joke badges | None exist | audit-meta §4; 99N teardown §11 | Free long-term goals; challenge formats for creators; a public funnel | High | Low | A1 | 20 badges live and awarded in the test universe |
| C8 | **Drop the daily class stock and the Lucky Reroll.** Every class is always buyable for coins | Copies the genre leader's most criticised system, which the leader itself appears to have removed in September 2026 (verify) | 99N teardown §10; 99N history | Removes a known source of dislikes | High | Low | — | No stock, no reroll product |
| C9 | **Start-of-run choices for veterans** (after a best day of 25): pick the rolled region feature, or one modifier (longer days, tougher landings for more coins) | Nothing for experienced players | 99N teardown §9 | Authored variety owned by the player | Low | Medium | B5, C5 | Post-launch candidate |

### D. UX and onboarding improvements

| # | Proposed change | Current problem | Evidence | Expected impact | Priority | Cx | Dependencies | Acceptance criteria |
|---|---|---|---|---|---|---|---|---|
| D1 | **Rebuild the opening to the sequence in §6.3** | Slices of control; body on a timer; first reward late | §6 | The tether and the bubble inside five minutes | Critical | High | A4 | Seven of ten new testers craft the oxygen tank within six minutes, unaided |
| D2 | **Veteran start** from the third run | Full opening every run | audit-first-session §4 | Faster second and third runs | High | Low | D1 | Run three reaches free play within 20 s of loading |
| D3 | **First real raid waits for readiness** (weapon owned, or minute eight) | Lands at about 253 s whatever happened | audit-first-session §5 | No first-session wipe before the loop is understood | High | Low | A8 | No tester dies before owning a weapon |
| D4 | **Always-on goal pill with "Day N of 100" and the next unlock** | No day-of-100 display; lessons block the pill | audit-first-session §7 | Two goals on screen at all times | High | Low | — | Pill visible from minute one; shows a next goal after every completion |
| D5 | **Catalog visible from the start;** fix the "Head Back to the Generator!" copy; remove remaining "shield" wording | A single gate hides the game; wrong copy | QA I04; audit-first-session §10 | Fewer "where is storage" reports | Medium | Low | — | No "shield" string left; greyed cards show for a bracelet-less player |
| D6 | **Mobile pass with the UI artist** on the results of A2 | "Fix the mobile UI" is blank | release list item 16 | Readable shop and HUD on a phone | High | Medium | A2 | Every screen checked on a phone and a tablet with screenshots |

### E. Multiplayer and social improvements

| # | Proposed change | Current problem | Evidence | Expected impact | Priority | Cx | Dependencies | Acceptance criteria |
|---|---|---|---|---|---|---|---|---|
| E1 | **Contextual ping** (tap ore, a body, an alien, the generator, a relay: icon and distance, no text) and **custom Quick Words** (Base / Outside / Raid) | No communication tools; many players cannot chat | audit-threat §10; platform chat rules | Co-op works across ages | High | Medium | Check current preset-system rules | A run completed by two testers with chat disabled |
| E2 | **Crew status that asks for help:** a teammate under 25% oxygen or downed shows an edge marker for everyone | Crew list only | audit-threat §10 | Rescues happen | High | Low | A5 | Marker appears within one second in a two-client test |
| E3 | **Rejoin grace of 120 seconds** and late join for invited friends while the generator is powered | A phone app-switch ends a run; friends cannot join | audit-threat §9 | Fewer accidental exits; more intentional co-play days, which Roblox's ranking counts | High | High | Spec; the V3 "leaving is final" decision is reversed | A two-client disconnect and return works in the published test universe |
| E4 | **Invite at moments of need** (empty party slots; after a solo loss) with launch data so the friend lands in the party | One lobby button | audit-meta §11 | More friend sessions | Medium | Low | — | Invite prompt shown at both moments; friend lands on the pad |
| E5 | **Things that need two:** two-person carry for heavy salvage (double coins), relay links that need both ends held, a co-op badge set | Nothing rewards being together | audit-threat §8 | Co-op is better than solo, not just faster | Medium | Medium | B1 | Two co-op-only rewards in the run |
| E6 | **AFK and griefing guards:** idle players stop earning coin shares; rescues need the rescuer's party to be alive, not a vote, but log them | Idle members earn full shares | audit-meta §11 | Fairness | Low | Low | — | An idle client earns nothing after three minutes |

### F. Post-launch opportunities (do not delay launch for these)

| # | Change | Why later |
|---|---|---|
| F1 | A 30-day "short expedition" queue mode | Milestones (B3) may make it unnecessary; compare funnels first |
| F2 | Paid self-revive, capped per run, never on a countdown | Only after the free paths are loved; A/B test and watch retention, not revenue |
| F3 | A second rolled biome or region (ice crater, lava tube) with its own one-rule monster | Content cadence, every two to four weeks |
| F4 | Season pass | After two or three steady updates |
| F5 | Cosmetics: suits, tool skins, relay skins, base decor | The honest thing to sell |
| F6 | Creator build: private servers, hidden names, free camera, day skip | When there is a game worth filming |
| F7 | Story raids and the storyline spec | After the mid-game exists |
| F8 | Hard mode, taming Moon animals, supply drops from DESIGN.md | Only if playtests ask for them |

---

## 10. Prioritised implementation roadmap

No dates. Each milestone ends with play, not with a commit.

### Milestone 0 — Stop, look, measure

- **Do:** A1, A2, A3, A8. Freeze presentation work. Rewrite DESIGN.md's "current state" from the audits. Run one full run by hand, to day 100, with a stopwatch.
- **Why first:** every number in this report is arithmetic. Changing rules again without measuring repeats the last ten days.
- **Systems:** analytics only; no rule changes.
- **Done when:** the funnel reports from a published test universe; a device sheet exists; one human has finished a run and timed generator levels, recipes and raids.
- **Test before moving on:** do the measured times match section 2.2 within reason? If the run is not empty after minute 25, revisit this plan.

### Milestone 1 — Foundational corrections

- **Do:** A5 (revive and respawn), A6 (pay for days), C4 (hunger out, food heals), C8 (no class stock), A7 (shop clean-up), scale raids to living players.
- **Why now:** these change what a run is. The opening, raids and economy all sit on top of them.
- **Systems:** PlayerLife, RunState, Rescue (carry), RaidDirector scaling, Hunger, ClassShop, Shop, RunSettlement.
- **Done when:** two-client and phone tests of the downed loop pass; the coin curve for a day-5, day-30 and day-100 run is written down and approved.
- **Test:** four-player playtest with one deliberately weak player. Do they stay in the run?

### Milestone 2 — First session

- **Do:** A4, D1–D5, E1 (ping only), E2.
- **Why now:** the opening must teach the rules as they now are. Building it before Milestone 1 would mean an eleventh-plus-one rework.
- **Systems:** RunIntro, RunOpening, lessons and guidance, lobby first-join, raid cadence start.
- **Done when:** the acceptance lines of A4 and D1 pass with ten strangers.
- **Test:** watch five new players without helping. Count seconds to first swing and note every pause over five seconds.

### Milestone 3 — The middle of the run

- **Do:** B1 (relays), C1 (fuel curve), C2 (ores), B2 (astronaut jobs), B3 (milestones and finale).
- **Why now and in this order:** relays define fuel demand; fuel demand defines the curve; ores and jobs hang off relays; milestones need a run long enough to pace.
- **Systems:** ShieldGenerator, Oxygen, Crafting, a new placeable system, Rescue, DayCycle, RaidDirector.
- **Done when:** the acceptance lines of B1, B3 and C1 pass.
- **Test:** three full runs (solo, duo, four). Chart what each player was doing every five minutes. No five-minute block should read "waiting".

### Milestone 4 — Threat, variety and long-term goals

- **Do:** B4 (stalker), B5 (events), B6 (raid development), C3, C5, C6, C7, E3, E5, Quick Words.
- **Why now:** these need the base and the pacing from Milestone 3 to mean anything.
- **Done when:** days 35–100 contain new behaviours; 20 badges award; class tasks count across runs.
- **Test:** second-session test. Bring Milestone 2's testers back a day later. What do they say they want to do?

### Milestone 5 — Polish, balance, QA

- **Do:** D6 (mobile pass), performance on the low-end phone at the largest raid, the security audit from the knowledge-base checklist, the data-loss tests, sounds and effects for the new systems, config clean-up.
- **Why now:** polishing earlier is how the last month went.
- **Done when:** the device sheet meets targets; no open critical bugs; every product test-bought.

### Milestone 6 — Final validation

- **Do:** the soft launch in section 12. Clear the audience gate. Thumbnails and a gameplay video.
- **Done when:** the readiness criteria in section 12 are met for two weeks running.

**Dependencies to respect**

- Do not rebuild the opening before death, hunger and fuel rules settle.
- Do not tune raids before raid scaling uses living players.
- Do not build astronaut jobs before stations (relays) exist.
- Do not add classes or shop items before C6 and A7.
- Do not spend on ads before the like ratio and D1 are known.

---

## 11. Pre-launch testing strategy

### 11.1 Metrics

Targets are given only where a source supports one. Roblox publishes no fixed targets; its per-game benchmark band appears from 100 daily users. The GameAnalytics figures are a cross-genre sample of large games measured by a different tool, so use them as a sanity range and never mix them with Creator Hub numbers.

| Metric | What it tells us | Why it matters | Initial target | How to measure | If it is poor, look at |
|---|---|---|---|---|---|
| First-play bounce, under 60 s and 61–180 s | Did the first minute hold | One of Roblox's four top ranking signals | No published target. Aim to beat the "similar experiences" band once shown; internally, under 60 s should be rare | Creator Hub, Acquisition | Lobby, loader, intro length, first control |
| First-five-minute completion | Reached "tank crafted, day 2" | The tether has been felt | 70% of players who load into a run (from §6.3; JUDGMENT) | Onboarding funnel | The step with the largest drop |
| Tutorial completion | Finished the opening steps | Clarity | Each step ≥ 90% of the one before (JUDGMENT) | Onboarding funnel | That step's copy, marker, or difficulty |
| First-session length | Depth of the first visit | Playtime per user is a top signal | Lane holders average 18–19 min per visit on Rolimon's measure; faders 12–15 (SOURCED, different metric: direction only) | Creator Hub session time; `RunDurationMinutes` | Death timing, waiting stretches |
| Early progression | Share reaching day 10 in a run | The 99 Nights badge funnel shows 49–55% of players past the opening reach day 10 | ≥ 50% of players who power the generator (SOURCED comparison) | `Run` funnel; day-10 badge | First raids, revive, guidance |
| D1 retention | Came back the next day | Core loop and first session | GameAnalytics: median 10.3%, upper band 13–16%. Aim at or above the Creator Hub band's median | Creator Hub | First session; results card; what was banked |
| D7 retention | Came back within the week | Progression | GameAnalytics median 1.6%; top 1% 9.1% | Creator Hub | Meta goals, class tasks, badges |
| D30 retention | Still here | Content cadence and social | GameAnalytics median 0.5% | Creator Hub | Update rhythm, events |
| Average session length | Typical visit | Session shape | Same as first-session length | Creator Hub | Milestone spacing |
| Repeat sessions | Runs per player per day; second-run start | Does a run make you want another | No target; track "started second run" as funnel step 13 | Onboarding funnel | Results card, return path, veteran start |
| Party formation | Party size at start; share of runs with 2+ | Co-op is the intended mode; co-play days are a ranking signal | No target. For reference, at least 44% of 99 Nights accounts past the opening have revived a teammate | `PartySizeAtStart`; first-revive badge | Lobby pads, invite prompts, rejoin |
| Abandonment points | Day and cause at run end; mid-run leaves | Where the run loses people | No target; look for cliffs | `RunEnded`, `LeftMidRun`, `PlayerDeath` | The system named by the cause |
| Progression completion | Day 25, 50, 75, 100 | Mid-game health | 99 Nights: 19% reach day 50 and 12% day 100 of those past the opening (SOURCED comparison) | `Run` funnel; badges | Milestones, relays, raids |
| Like ratio | Would players recommend it | In this lane every older entry at or below 85% has under 600 players; holders sit near 92%+ | ≥ 90% before any spend | Game page | The top complaint in testing |
| Monetization conversion (later) | Payers per player | Sustainability | GameAnalytics: 3.8% of tracked players paid anything | Creator Hub | Offer timing; never the free paths |
| Fairness | Day reached by payers against non-payers | Pay-to-win check | No material gap | `Run` funnel by segment | The product that causes it |

### 11.2 Playtest plan

| Group | Who | How many | What to watch | When |
|---|---|---|---|---|
| Completely new players | Never seen the game; recruited outside the Discord | 10 per round | Screen and hands recorded. Do not help. Seconds to first swing; every pause over five seconds; where they look | Every milestone |
| New to survival games | Play Roblox, not this genre; include two or three under 13 with a parent's consent | 5 | Reading load; whether the rule "air is home" is learned without text | Milestones 2 and 4 |
| Experienced survival players | Play 99 Nights or Dead Rails weekly | 5 | Day reached; what they compare it to; whether they ask "what next" | Milestones 3 and 4 |
| Solo | Any | 5 runs | Can they finish? Where do they die? How long? | Milestones 1, 3, 5 |
| Groups | Friends of 2, 4 and 6; one mixed-age group with chat disabled | 3 groups of each size | Who does what; whether anyone is idle; revive count; arguments about what to build | Milestones 1, 3, 4 |
| Return test | The same new players, next day, unprompted | All who agree | Do they come back on their own? What do they do first? | Milestones 4 and 6 |

Rules for every round:

- Unpaid where possible, or paid for time with no suggestion quota. The October brief asked for three suggestions and primed "boring".
- Record the build id. The October test's build is unknown.
- Sessions of 45–60 minutes at least once per round, so the middle is seen.
- One change set per round. Write the hypothesis first.
- Real phones for at least half the players.

---

## 12. Launch readiness criteria

**Ready to launch when all of these hold for two consecutive weeks of soft launch** (age-checked 16+ audience, excluded from recommendations lifted only at the end):

1. Ten of ten new testers reach free play without help; seven of ten craft the oxygen tank inside six minutes.
2. Three full runs (solo, duo, four) reach day 100 with no five-minute block of waiting.
3. A downed player is revived by a teammate on a phone in a two-client test, ten times out of ten.
4. Like ratio at or above 90% with at least 200 votes.
5. D1 at or above the median of the Creator Hub benchmark band (or above 10% if the band is not yet shown).
6. At least half of players who power the generator reach day 10.
7. Average session at or above 15 minutes.
8. A low-end Android phone holds a playable frame rate through the largest raid, with numbers written down.
9. Every product bought once and granted once in the test universe; no product gives in-run power.
10. The second update is already built, so the first two weeks have a rhythm.

**Findings that trigger another development cycle**

- First-play bounce does not improve after Milestone 2.
- Testers still describe a waiting stretch after Milestone 3.
- Like ratio under 85% at any point.
- D1 below the band's median after two fixes to the first session.
- Testers describe the game as "99 Nights on the Moon" and cannot name what is different.
- Any data-loss or duplicate-grant bug.

**Do not spend on ads or creators until criteria 4–7 hold.** Roblox itself advises fixing onboarding before paying to clear the audience gate.

---

## 13. Sources and research references

**Project documents**

- [DESIGN.md](../DESIGN.md), [session-log.md](../session-log.md), [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md), [qa/2026-11-05-release-list.md](../qa/2026-11-05-release-list.md)
- Specs: [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md), [tutorial-overhaul](../specs/tutorial-overhaul.md), [run-intro-cutscene](../specs/run-intro-cutscene.md), [infinite-mode](../specs/infinite-mode.md), [lobby-shop](../specs/lobby-shop.md), [raid-pacing-measurement](../specs/raid-pacing-measurement.md)
- The QA lead's source review, outside the repo: `C:\Users\sreek\AI-Archive\qa\2026-10-17-moon-review\qa-review.html`

**Audit and research notes** (each lists its own `path:line` or URL citations): see the table at the top.

**Outside sources used most** (full lists in the research notes)

- Roblox games, votes, badges, developer-products and game-passes APIs for universe 7326934954, read 2026-11-17
- Roblox Creator Hub docs: Discovery, Discovery FAQ, Retention, Analytics, Kids and Select, Ads Manager
- Roblox DevForum staff posts: Creator Spotlight on 99 Nights (2025-10-31); Making Publishing Easier (2026-09-11); A Simpler Path to Publish (2026-10-12); Journeys (2026-11-03)
- Roblox Q3 2026 shareholder letter
- GameAnalytics 2026 Roblox Report (2026-09-01)
- Rolimon's and RoWatcher tracker pages (third-party estimates)
- Fan wikis and guides for 99 Nights (Miraheze mirror, 99nightsintheforest.wiki, rblxguide, Beebom, allthings.how, Pocket Tactics, Gamezebo)
- The owner's Roblox knowledge base, files 05–08, verified 2026-11-10 and re-checked in part on 2026-11-17

**Remaining uncertainties**

- Every timing about our game until a stopwatch run is done.
- Whether default health regeneration is active (the threat audit could not confirm it).
- The live state of the published build and its audience settings.
- The 99 Nights tutorial wording, its scaling numbers, and any retention figure for any game in the lane. None is public.
- Whether the audience threshold has dropped from 250 to 100.
- Why space entries failed: execution or theme. Like ratios point to execution; nothing settles it.

---

## If I Were Directing This Game, What Would I Change?

My honest view: the team has built a handsome front door on a house with two rooms. The craft is real. The systems are clean, server-authoritative and tested. The look is the thing strangers praised. But a month of work went into how the game looks and reads, on the strength of feedback from people who played 30 minutes, and the part of the game that decides whether anyone returns has had almost no attention and no measurement.

I would not launch this build, and I would not fix it with more polish.

**What I would keep**

- The Moon's atmosphere, first-person mining and low gravity.
- Oxygen as a tether. It is the only system in the game that creates a decision every minute.
- Generator levels that open named regions.
- The rescue carry, the landing cinematic, the arrows-and-trail guidance.
- The engineering discipline: specs, tests, config, server authority.

**What I would redesign**

- Death, so a friend can undo it.
- The generator, so it needs feeding for the whole run.
- Astronauts, so they work.
- Classes, so each is a visible job with progress across runs.
- The opening, so the first reward is the bubble switching on, inside 75 seconds.
- Raids after day 35, and day 100 itself.

**What I would remove**

- Hunger as a meter.
- The daily class stock and the Lucky Reroll.
- The 64-second intro on every run.
- The +1 Bracelet Slot pass.
- The full opening for veterans.
- "Genre successor to 99 Nights" as the design brief.

**What I would introduce**

- Air relays: a base you extend across the map.
- A stalker with one rule.
- Milestone days that pay, and a finale.
- Pings and Quick Words.
- Badges.
- A habit: no rule change ships without a played test and a number.

**The ten changes I would put first, in order**

1. **Measure.** Full funnel, device sheet, one timed human run to day 100. A week of this is worth more than the next feature.
2. **Hide the live build** until the relaunch.
3. **Revive and respawn.** The single change most likely to turn quits into stories.
4. **Pay for days survived**, at milestones, and make day 100 a fight.
5. **Cut the first minute to a swing and a spark:** short intro once, no popup, coal into the generator, the bubble blooms.
6. **Air relays and a fuel curve that never ends.** This is the game's identity and its middle.
7. **Astronaut jobs.**
8. **Hunger out, food heals. Class stock out, class tasks in.**
9. **Ping, Quick Words, crew-needs-help markers.**
10. **Badges, events and one new raid behaviour**, then the second update ready before launch day.

If only three of these happen, make them 1, 3 and 6. The first tells you the truth, the second makes failure social, and the third gives the game something no forest can offer.
