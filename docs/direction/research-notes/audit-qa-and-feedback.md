# Audit: QA record, outside feedback and DESIGN.md

Written 2026-11-17 by Claude (read-only audit for the game-direction report). No raw tester
text is reproduced; testers are cited by message ID (M…) and issue ID (I…, P…).

**Labels.** RECORD = a document says so. CODE = checked in source on 2026-11-17.
INFERENCE = my reading. Unverified items are marked (verify).

**Short names.** R = the QA lead's review, `C:\Users\sreek\AI-Archive\qa\2026-10-17-moon-review\qa-review.html`
(cited by section or ID). QT = `docs/qa/2026-10-17-qa-test.md`. RL = `docs/qa/2026-11-05-release-list.md`.
SL = `docs/session-log.md`. D = `docs/DESIGN.md`. GC = `src/shared/Config/GameConfig.luau`.
GEN = `docs/specs/generator-health-and-oxygen-bubble.md`. TUT = `docs/specs/tutorial-overhaul.md`.

**The test.** Paid QA Central test, October 12–13: 250 Robux for 30 minutes and at least
three suggestions; the brief asked where the game "gets boring" (R M001, "Build provenance").
113 messages, 11 testers with real feedback. Build unknown; all 28 attachments unavailable
(R "Build provenance").

## A. Every issue

Class: BUG = isolated bug. CLR = clarity. DES = symptom of a design problem (named).
THIN = too little evidence. "n" = distinct testers who raised it (my count from R's message index).
Status is RECORD from QT unless marked.

| ID | What testers experienced | n | QA lead's direction | Status | Class |
|---|---|---|---|---|---|
| I01 | Route from lobby into a run unclear; lobby felt empty | 3 (2 disagree) | One clear route; no long lobby tutorial | UI artist + spec (QT:84). No first-time route recorded since | CLR |
| I02 | Opening text doesn't name the action (alien body is the fuel); "confusing" overall | 8 (1 disagrees) | Name object, action, destination | Fixed (QT:40). CODE ok: `src/shared/Modules/OpeningCueArbiter.luau:64`. Tutorial rebuilt since (TUT:3-10) | CLR, and DES: teaching by text |
| I03 | Coal step repeats after one deposit | 2 | Show the remaining count | Fixed; live run not played (QT:41). CODE: copy at `OpeningCueArbiter.luau:78-79` (counter prefix not traced) | CLR |
| I04 | Wanted to carry several items; didn't know the bracelet exists | 3 (+M110) | Teach craft → equip → store; earlier storage only as an experiment | No status (QT:73). "Store 2 ore" lesson added (TUT:83). Gate unchanged (D:592-594) | DES: one gate hides the rest of the game |
| I05 | Can't find earned materials | 1 | Show where the shared pool lives | Implemented (QT:74) | CLR |
| I06 | Machines and inspect text don't say what they do | 3 | Names plus input → output | Partly; grinder label needs the artist (QT:42) | CLR |
| I07 | No food found or taught; one starved by about Day 5 | 4 | Teach a reachable food source before hunger is critical | **No status** (QT:68). CODE: no food lesson (`src/shared/Modules/DayOneLessonRules.luau` has none; manual says only to eat what you find, `src/shared/Config/HUDConfig.luau:551-552`). Hunger slowed 600 → 900 s (GC:881-884). The processor food path was removed with no replacement (D:201-203) | DES: food is hidden, finite and untaught |
| I08 | Hunger popup can't be closed | 1 | Brief or dismissible | "Fixed" (QT:43), but CODE: the banner was deleted with the old HUD (`src/client/Controllers/VitalsHUDController.luau:6`); `HUNGER.WARNING_DURATION_SECONDS` (GC:887) has no reader, and no hunger notice copy was found in `HUDConfig` or `HUDNotificationSources` (search). The meter is the only hunger cue (verify) | BUG (moot) |
| I09 | Coal and Iron look alike; buried supplies hard to spot | 2 | Distinct shapes or labels first | Needs art (QT:85). Ore name on ore bars (RL:24) | CLR |
| I10 | Phone shop text and buttons too small; HUD crowds the screen | 3 | Artist layouts; real-touch tests | UI artist (QT:82). New HUD since (SL:307). RL item 16 "Fix the mobile UI" blank (RL:30) | Device |
| I11 | No automatic landscape | 2 | Verify on a device | Config only (QT:86). CODE ok: `default.project.json:450`, `lobby.project.json:99` | BUG (verify) |
| I12 | Class shop traps the PC cursor | 2 (1 no repro) | Release gate | Fixed, replayed in lobby Play (QT:56). CODE ok: `src/lobby/client/Controllers/ClassMenuController.luau:95-104`, `:208` | BUG |
| I13 | Dislikes first-person only | 1 | Third-person experiment, later | No status (QT:76) | THIN (preference) |
| I14 | Pickup and drop feel unfamiliar | 2–3 | Verify per device; one binding | Partly (QT:60). Controls spec still "proposed" (`docs/specs/consistent-pickup-controls.md:3`) | CLR, controls |
| I15 | One tap per mining swing on touch | 1 | Hold to mine | Fixed, emulator playtest (QT:44). CODE ok: `src/client/Controllers/InteractionController.luau:2871-2875`. Hold to attack added (RL:20) | Controls |
| I16 | Some piled items can't be picked up | 2 | Replay; say why | Partly (QT:59) | CLR |
| I17 | Melee misses, worst at point-blank | 3 | Log the rejection, fix only that | Fixed (QT:57). CODE ok: `src/shared/Modules/MeleeHitRules.luau:135-161` | BUG |
| I18 | Enemy health missing or detached | 2 | Verify; try bars on the target | Fixed (QT:58); per-enemy bars built later (`docs/specs/enemy-health-bars.md:3-14`). CODE: `src/client/Controllers/EnemyHealthBarController.luau` exists | CLR |
| I19 | Repeated deaths at about Day 3; refuel blocked; air lost during the raid | 2 repeated, 2 related | Reproduce, then one lever at a time | x0.35 shield damage; follow-up numbers lost (QT:62, 69). CODE ok: GC:3518. Then stacked: gentler tiers (GC:1887-1909), mid-raid fueling (GC:3451-3453), fuel ×1.5 and ore ×2.5 (GC:3415-3420), generator health and no dome (GEN:37-58), day pause (GC:262) | DES: fuel was air, defence and progress at once |
| I20 | Raids too frequent or unannounced | 3 | Measure usable recovery first | Plan never run (`docs/specs/raid-pacing-measurement.md:3`, `:44-46`). CODE ok: day pauses in raids (`src/server/Systems/DayCycle.luau:64-66`, `:234`). Day clock (RL:15). Cadence unchanged (D:318-320) | DES: raids run on a clock, not on readiness |
| I21 | Oxygen budget too short; upgrade unknown | 1 | Show capacity and the upgrade | Implemented (QT:71); lesson added (`src/shared/Config/FoundationConfig.luau:172`) | CLR |
| I22 | Solo hard, pairs fine, big crews slow | 1 | Separate party-size tests | None (QT:72) | THIN |
| I23 | Raids and days repeat "by day 20" | 3 | Later: prototype one behaviour or event | Park (QT:93) | DES: thin mid-game |
| I24 | Nothing new to craft after generator level 3 | 1 | Verify later recipes are visible | Park (QT:93-94). Three recipes remain after level 3, all tier bumps (`docs/CRAFTING_BALANCE.md:18-20`) | DES: thin mid-game |
| I25 | Level-3 generator drains fast, costly | 1 | Compare upkeep per level | None (QT:75). Fuel buffed (D:36-44); drain unchanged (GC:3520) | THIN; DES: upkeep treadmill |
| I26 | Run too long (a 3-hour estimate) versus rescues skip too many days | 2, opposed | Measure; change neither | Park. Astronauts cut 10 → 7 (`docs/specs/astronaut-tutorial-and-raid-warning.md:6-7`, `:35-50`) | DES: run length is undefined |
| I27 | Classes unappealing; drawbacks put players off | 2 (+1) | Later: test role clarity | Park. Seven classes now; every paid one keeps a drawback (D:659-668; `src/shared/Config/ClassConfig.luau:98-202`) | DES: weak reason to earn |
| I28 | No reason given for the Moon or 100 days | 3 | One brief premise in an existing transition | "Human's call" (QT:88). Intro cutscene built and live (D:527-531; SL:3513-3517) | Purpose |
| I29 | Wants quests, machines, planets | 1 | Insufficient evidence | Park | THIN |
| I30 | Lobby blank; wants shops, boards | 3 | Verify, defer monetization | Park. Built since: leaderboards, shop, quests, daily rewards (SL:3877, 3969, 4154, 4203) | Purpose (meta) |
| I31 | Wants icon and thumbnail | 1 | Lower priority | Thumbnail kit (SL:4081) | Not gameplay |
| I32 | About 10 s freeze and spikes on one phone | 1 (4 smooth) | Profile a comparable phone | Not done (QT:87) | THIN; device |
| I33 / I34 | Blur; an unidentified bar | 1 each | Insufficient | Park (QT:95-96) | THIN |
| I35 | Sprint icon looks wrong | 1 | Verify, fix | Confirmed; needs art (QT:61) | BUG (art) |
| I36 | Fabricator prompt looks generic | 1 | Artist, later | UI artist (QT:83) | Cosmetic |
| I37 | Food shows no restore value | 1 | Show it | Fixed (QT:45). CODE ok: `src/shared/Modules/WorldItemInfoRules.luau:55` | CLR |
| I38 | Loading goals vanish too fast | 1 | Keep goals available in play | Fixed (QT:46); goal line since (`FoundationConfig.luau:195-206`) | CLR |
| I39 | Suggests an ore with two competing uses | 1 | Later | Park | DES signal: five of nine ores have no recipe (`docs/CRAFTING_BALANCE.md:35`) |
| P01 | Atmosphere, graphics and UI praised, even by critics | 6 | Preserve | Goal line of QT (QT:23-24) | — |
| P02 | Solo-or-friends survival, crafting and rescue progression liked | 5 | Preserve; no genre change | Same | — |
| P03 | Some understood without help; Guide Me liked | 3–4 | Keep guidance optional | Same | — |
| P04 | Smooth play on most devices | 4 | Use as controls | Same | — |

## B. Themes

**1. Not understanding (largest group): I01–I07, I09, I14, I16, I18, I21, I37, I38.**
- 8 of 11 testers reported confusion (my count from the voices R lists under I02; a ninth
  disagreed).
- INFERENCE: two causes sit under it.
  - Guidance was text. The owner's later playtest with a new player found she read none of it,
    and after the bracelet did not know why the generator mattered (TUT:12-17).
  - The storage bracelet is a single gate. Until it is crafted the player carries one item
    and sees one recipe (D:592-594), so storage, weapons, oxygen upgrades and food all look
    missing (R summary; I04, I05, I07, I21).
- Since: Batch 1 copy fixes, then the tutorial overhaul Parts 1–3 (TUT:3-10). No stranger has
  played the new tutorial (no record).

**2. Difficulty: I19, I20, I22, I25.**
- RECORD: one measured owner run showed aliens draining 38.6 % shield fuel in 8 s, then death
  13 s later (QT:62).
- INFERENCE: the cause was structural. Fuel was air, defence and upgrade progress at once.
  GEN split them a month later (GEN:37-47).

**3. Boredom and repetition: I23, I24, I39 (and I29).** Three testers; only two demonstrably
reached about Day 20 (M038, M099).

**4. Missing purpose: I26, I27, I28, I30.** Why 100 days, how long that is, what a class or a
win is for.

**5. Controls and device: I10–I15, I32–I35.** Phone readability (3 mobile testers), one PC
cursor trap, one slow phone.

**The Park items: what was said, and what happened since**

| ID | What testers said (paraphrased) | Since (RECORD) |
|---|---|---|
| I23 | Raids come on most days with largely the same enemies; the game repeats "by day 20" and gets worse; wants events between raids (M038, M099, M055) | Not worked as I23. Side effects of other work: a Brute from day 35 and Rifle Aliens from day 20 (D:332-336), POI supply caches (D:144-150). No between-raid events |
| I24 | After the third generator there is nothing left to unlock (M099) | Fabricator menu v3 with level tabs drafted (SL:5025). Catalog still 13 recipes (`docs/CRAFTING_BALANCE.md:7-21`) |
| I26 | One tester extrapolated Day 7 in 13 minutes to a 3-hour run; another found rescue bonus days too generous (M039, M038) | Astronauts 10 → 7; infinite mode past day 100 (RL:26). Run length never measured |
| I27 | Four classes, none appealing; a drawback on every class kills the wish to grind (M099, M093) | More classes; drawbacks kept; "No perks" label (RL:18) |
| I28 | The game never says why you are on the Moon or why 100 days (M039, M099, M100) | 33 s skippable intro cutscene, live (D:527-531). Storyline spec on hold (`docs/specs/story-raid-cutscenes.md:3-4`) |
| I29 | A list of new activities, from quests to other planets (M055) | Lobby daily quests only |
| I30 | Lobby looked blank; wants class, economy and leaderboard surfaces (M039, M073) | Built (SL:3765-4358) |

INFERENCE: I28 and I30 were answered with features. I23, I24, I26 and I27 (the in-run
mid-game and the reason to return) have had no direct work and no measurement.

## C. Evaluation of the QA lead's recommendations

**Where the lead was right.** Investigate before tuning (melee, raid, performance). Refuse
to turn single reports into redesigns. State the cohort's limits plainly (R "Build provenance").

**Where the fix treats a symptom**
- **Priority 1 (wording, labels, a food lesson).** Clearer text does not help players who do
  not read (TUT:12-17), and it leaves the bracelet gate in place. The lead listed "start with
  storage" only as a larger alternative. Cause: one gate, taught by text.
- **Priority 4 (first raid).** The levers offered (gentler encounter, reserve, recovery
  allowance) tune one fight. Cause: fuel doing three jobs. The lead's process advice (one
  lever per variant) was sound and was then not followed: five overlapping changes landed by
  November 15, and the only planned measurement never ran (`docs/specs/raid-pacing-measurement.md:3`).
  INFERENCE: current early difficulty is unknown and may now be too low.
- **I23/I24 ("prototype one enemy or event").** Treats boredom as a content count.
  INFERENCE on the cause: after generator level 3 the loop adds no new verb. Raids keep one
  format with bigger numbers (GC:1876-1985). Crafting is tier bumps. Silver, Bismuth and Gold
  are fuel only, and Rosalite and Veridite are crystals with no fuel value and no recipe
  (D:34-35, 240-241; `docs/CRAFTING_BALANCE.md:35`; CODE: `src/shared/Config/ResourceCatalog.luau:54-99`).
- **I26 ("measure").** Right, but the cause is visible in the rules. Days are 120 s and the
  win is day 100 (GC:253-254). Each rescue adds +1 to every day advance (D:280-282). Raids
  follow elapsed cycles while difficulty follows the displayed day (D:318-328). INFERENCE: a
  run needs about 3.3 hours of day time with no rescues (99 advances of 120 s, plus paused
  raid time), and each rescue shortens it, down to 8 days per cycle with all seven. It must
  be one sitting, because leaving is final (D:638-640).
- **I27 ("test whether roles are understood").** INFERENCE: the cause is the reward
  structure. A run pays 25 Coins per rescue plus caches (D:148-150, 280). Days survived pay
  nothing (`docs/specs/infinite-mode.md:45-46`), and no win-reward key was found in
  `src/shared/Config` (search). Classes cost 100–900 (D:662-668).

**Too thin to act on**
- One tester each: I05, I08, I13, I15, I21, I22, I24, I25, I29, I31–I39. The cheap ones were
  fixed anyway, which is fine. Do not tune balance from I22 or I25.
- I32 (performance): one phone of unknown model. Profiling was the right call and is still
  not done.
- Everything: unknown build; the lead checked the October 17 tree, with 184 dirty paths, not
  the testers' build (R "Build provenance").
- Paid testers who needed three suggestions inflate suggestion counts, and the brief primed
  "boring". Ratings (about 4.9 to 9 out of 10; M055, M083) are not usable.

## D. Coverage gaps

- **Depth.** Farthest recorded: Day 24 in 38 minutes (M038). One more reached about Day 20
  (M099). At least three never passed Day 3–5 (M056, M075, M094). Nothing was seen of
  generator levels 4–5, the Brute (day 35), late POIs or the win. There were 10 astronauts
  then, so days ran faster than now.
- **Party size.** Not recorded per tester. One tester compared solo, pair and larger (M038).
- **Devices.** Roughly half phone, half PC; no models, no tablet, console or gamepad.
- **Motivation and return.** Paid, single session. Nothing on unpaid interest, a second
  session, D1 or D7.
- **Since the test.** Almost every later change is marked phone or two-player "(verify)"
  (RL:15-26; SL:4923-4924). No stranger has played the tutorial overhaul, generator health,
  no-dome raids, the lobby economy or the intro.
- **Analytics.** The game was published on 2026-11-05 (SL:3513). No funnel or retention
  number appears anywhere in the record.

## E. Other outside feedback

| Who, when | What | What was done |
|---|---|---|
| Discord bug-report forum, 12 reports, to 2026-10-08 | Grinder intake, fuel refused near aliens, crafted items stuck, clipping, lobby queue | Fixed per agreed scope (`docs/superpowers/specs/2026-10-08-discord-gameplay-bugfixes.md:43-56`; `docs/DISCORD_BUGFIX_VERIFICATION.md:9-18`). The "keep the fuel block" decision was reversed 2026-11-05 (RL:19) |
| Discord suggestion, 2026-10-22 | Health bars over aliens | Approved, built 2026-11-02, doubled 2026-11-05 (`docs/specs/enemy-health-bars.md:10-14`; RL:25) |
| Discord suggestion, 2026-10-24 (three reactions) | Items & Aliens Index in the lobby | Approved 2026-11-03; code built; lobby screen waits on the artist (`docs/specs/items-aliens-index.md:12-22`; SL:3511) |
| Discord bug, 2026-11-06 (mobile) | Day banner covers top notices | Fixed 2026-11-14 (`docs/systems/HUDController.md:1192-1193`) |
| Discord bugs, 2026-11-10 | Dragged pickaxe dropped at First Contact; items snap back behind the fabricator | Fixed 2026-11-14; not hand-tested (SL:4814-4851) |
| TromsDev, 2026-11-10 | Split generator defence from air; health bar; repair hammer; pause time in raids; end the run if the generator dies; astronauts defend | Built 2026-11-15, approved in advance while the owner slept. Changed: a 60 s repair window instead of instant loss; astronaut defenders deferred (GEN:3-20, 48-58, 85-88; SL:4862-4865) |
| Owner, 2026-10-17 | Two emulator playtests | Confirmed melee and hold-to-mine; raid numbers lost (SL:112-120, 153-155) |
| Owner, 2026-10-19 | Hunger too fast; remove the Organic Processor | Done (`docs/systems/HungerSystem.md:25-27`; D:201-206) |
| Owner, 2026-11-05 | Release list: 19 changes, 2 bugs | Items 1–2, 4–12 marked done; 13–19 blank though several are built (RL:27-33; SL:3877, 3969, 4399, 4602) |
| Owner with a new player, 2026-11-08 | Arrows blend in; nothing was read; no idea why to fuel; second raid too big; wants a storyline | Tutorial overhaul; gentler tiers; storyline on hold (TUT:12-17; SL:4390-4397, 4503) |
| Owner, 2026-11-14 | Astronaut lesson and placement; make raid timing obvious | Built (`docs/specs/astronaut-tutorial-and-raid-warning.md:3-17`) |
| UI artist | No feedback from the artist is recorded; they appear only as the owner of pending work (QT:82-85) | — |

## F. DESIGN.md

**Intended loop and fantasy (RECORD: D:9-12, 22-29, 33-35, 94-104, 130-132, 295).** A crew of
one to six is stranded on the Moon, and the generator is their campfire. They mine ore and
haul it back to fuel the generator, which keeps the air on. Each generator level pushes the
fog back to a new region with new materials. Trips are limited by oxygen and hunger. Ore
is ground into materials for a better pickaxe, storage, tank and weapons. Aliens land every
second day and the crew defends the base. Rescued astronauts speed the calendar. Reaching
day 100 wins. The fantasy is "defend a central fire, venture out, survive N days", with the
pull of home made physical by air.

**Contradictions**
1. Fuel during raids: allowed (D:36) and server-locked near aliens (D:415-417). CODE: off
   (GC:3451-3453).
2. The dome is "superseded" (D:46-56), but D:26, 57-63, 277, 402-411 and 418-430 still
   describe dome rules, including a restart at 20 % fuel that GEN:80-84 replaced. The field
   manual copy still says "shield" (`src/shared/Config/HUDConfig.luau:543-564`).
3. Oxygen warning: 25 % with "no separate oxygen warning frame" (D:170-172), a 30 % notice
   (RL:21), and 35 % (GEN:78; `src/shared/Config/AmbienceConfig.luau:68`).
4. Build phases: "Phase 1 (NOW — gray boxes only)", everything else out of scope
   (D:689-702), and economy "build in Phase 4" (D:655). The shop, gifting, quests, daily
   rewards, leaderboards and contracted art are built. Phase 2, "stranger playtests; iterate
   on the loop" (D:693), is the phase the record shows least of.
5. Classes: "six" (D:659) versus seven in code; "some classes may deplete slower" (D:182)
   matches no listed class (D:662-668).
6. Run intro: "Studio only until its art is in" (D:530-531) versus live (SL:3513-3517).
7. Astronauts: "perks and daily bonuses" (D:28) versus identical astronauts that give Coins
   and +1 day (D:280-282, 290).
8. Winning: "return to lobby with rewards" (D:29) and Void Crystals for 100 days
   (D:679-680) versus no per-day reward (`docs/specs/infinite-mode.md:45-46`) and no
   win-reward key in `src/shared/Config` (search).
9. Recipe list omits the Repair Hammer (D:256-259; `docs/CRAFTING_BALANCE.md:21`).

**Planned, with no spec or code**
- Supply drops (D:647-649) and animals (D:651-653). CODE: no match in `src/`.
- Void Crystals, the AFK pit, the "coolest class" podium, a donation leaderboard, pets
  (D:679-685, 697-699).
- Astronaut variants with perks (D:290-292) and astronaut guards (GEN:85-88).
- New food POIs to replace the removed food path (D:201-202).
- In-run respawn, a quiet window after raids, a flatter solo curve (GEN:290-294).
- A day-100 victory scene and the storyline (`docs/specs/story-raid-cutscenes.md:3-4`, `:145`).
