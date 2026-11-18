# 99 Nights in the Forest: mechanical design teardown (as of November 2026)

Researcher notes. All sources read 2026-11-17 unless a different read date is given. The date after each link is the page's own publish or last-edit date.

**Tags.** `[official]` Roblox's own APIs, Roblox staff, or the developers' own words. `[press]` an established outlet (PC Gamer, Pocket Tactics, Pocket Gamer, PCGamesN, Gamezebo, Beebom, GosuGamers, games.gg). `[community]` two or more fan wikis or guide sites agree. `[single source]` one guide or one wiki page. `[analysis]` my reasoning, not a sourced fact. `(verify)` means check in-game before relying on it.

**Source-quality warning.** Most guide sites (rblxguide, bloxodes, the pages.dev sites) say they compile from the Fandom wiki, and several say they are AI-assisted. So "several guides agree" often means "the wiki said it once". The Fandom wiki itself still returns a payment error to the fetch tool; I read its Miraheze mirror (`99nightsintheforestroblox.miraheze.org`, pages last edited between August 2025 and August 2026) and a second independent wiki (`99nightsintheforest.wiki`, bylined October 2026). PC Gamer article bodies still do not load; anything from PC Gamer is from a search-result summary. Destructoid, theclick.gg, ExitLag, Pro Game Guides and Sportskeeda returned 403/405. No YouTube transcript could be read; where a video is mentioned I saw only its title.

**Prior file.** `C:\Users\sreek\roblox-kb\07-survival-genre-and-100-days.md` (lines 36-83 and Open questions) was read first. These notes do not repeat it; the first section lists what it got wrong or what has changed.

---

## 0. Corrections and updates to the prior research file

### Takeaway
The prior file's revive prices, reroll price, class-level description, hard-mode payout and update cadence are out of date or incomplete, and two of its open questions (player-count scaling, launch date) can now be narrowed. The live product list from Roblox's own API is the most reliable new evidence.

### Cited Findings
- **Revive prices have gone up and there are now four revive products.** List prices on 2026-11-17: Self Revive 55 Robux, Self Revive Again 95, Revive Friend 95, Revive Everyone 230. The prior file had 45 and 200 (from 2025 guides) and no "Revive Friend". `[official]` [Roblox developer-products API](https://apis.roblox.com/developer-products/v2/universes/7326934954/developerproducts?limit=100), read 2026-11-17; 2025 prices per [allthings.how, 2025-10-01](https://allthings.how/revive-in-99-nights-in-the-forest-bandages-medkits-self-revive/) and [Beebom, 2025-09-29](https://beebom.com/how-to-revive-in-99-nights-in-the-forest/).
- **Class-stock rerolls are a six-step price ladder,** not a flat 99: 99, 129, 129, 250, 250, 400 Robux for rerolls 1-6. `[official]` same API.
- **Class levels can be bought.** "Skip to Level 2" 290 Robux and "Skip to Level 3" 400 Robux; the wiki had 250 and 400 in August 2025. `[official]` same API; older figure `[single source]` [Miraheze wiki, Classes, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Classes).
- **Class count on 2026-11-17: 39 active, 9 limited or event, 1 removed (Decorator).** The most expensive permanent classes cost 600 diamonds; the limited Engineer costs 1,000. `[single source]` [bloxodes class wiki, 2026-11-17](https://bloxodes.com/wiki/99-nights-in-the-forest/classes); 39 active also per [rblxguide, 2026-06-04](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-all-classes-how-to-unlock-2026). History: the first Classes Update was 2025-06-27; the wiki listed 19 classes on 2025-08-26. `[single source]` [Miraheze Update Log, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Update_Log).
- **Hard mode pays 4 diamonds at day 50 and 8 at day 99** (normal: 2 and 3), so a full hard run pays 12 against 5, and day 99 is more than doubled. `[single source]` [rblxguide, 2026-06-17](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-biome-vs-hardcore-mode-guide-2026).
- **Updates are every two weeks, not weekly,** since the June 2026 "The Forest Wakes Up" patch. The current build is "Halloween is Over" (2026-11-14, bug fixes, Halloween content removed). `[press]` [Pocket Tactics, 2026-11-15](https://www.pockettactics.com/99-nights-in-the-forest-update); the API's `updated` field is 2026-11-14 `[official]` [Roblox games API](https://games.roblox.com/v1/games?universeIds=7326934954).
- **Launch date.** The place was created 2025-03-04 `[official]` (games API). That supports reading "March 2025" as place creation and June 2025 as the public launch the staff spotlight describes.
- **Player-count scaling is now read from the wiki text itself,** not a snippet: difficulty is set by how many players join at the start and is not lowered when players leave; a five-player run that loses four players stays at five-player difficulty. `[community]` [Miraheze wiki, Tips And Tricks, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Tips_And_Tricks); [roonby, 2025-06-20](https://roonby.com/2025/06/20/ultimate-beginner-guide-99-nights-in-the-forest-tips-tricks/); [99nightsintheforest.wiki](https://99nightsintheforest.wiki/), which adds that larger teams face more enemy health and frequency `[single source]`. Still no numbers and no developer statement.
- **Kids Have Jobs was two releases.** Dino Kid's levels, trinkets and "protect him" badges came in a July 2026 set; Kraken, Squid and Koala followed in August 2026. `[single source]` [rblxguide 2026 badges, 2026-10-11](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-all-new-2026-badges-ranked-by-difficulty).
- **The first cultist raid is scripted on day 4;** later raids come about every four nights (one wiki says about 20 minutes of play). `[community]` [Gamezebo, 2025-07-31](https://www.gamezebo.com/walkthroughs/99-nights-in-the-forest-cultist/); [99nightsintheforest.wiki, Cultists, 2026-10-13](https://99nightsintheforest.wiki/Cultists). One guide says every three nights and more often after day 50 `[single source]` [findingdulcinea, 2025-10-21](https://findingdulcinea.com/all-mobs-and-npcs-99-nights-in-the-forest/).
- **Wipe screen detail:** PC Gamer's revive guide describes a message that the whole party has died with a 25-second countdown and two choices, restart from day one or revive everyone; Beebom adds that when the timer runs out the game sends players back to the lobby. `[press]` PC Gamer via search summary only ([URL](https://www.pcgamer.com/games/survival-crafting/roblox-99-nights-in-the-forest-revive/), body not readable); [Beebom, 2025-09-29](https://beebom.com/how-to-revive-in-99-nights-in-the-forest/).

### Inferences
- `[analysis]` The 45 to 55 and 200 to 230 moves, plus the new 95-Robux "again" and "friend" tiers, show the team has kept tuning the fail-moment products for a year. The second self-revive costing 73% more than the first is a deliberate escalating price for repeat failure.
- `[analysis]` API list prices are what the developer set; Roblox can show a given player a different price (regional or optimised pricing), so in-game numbers may differ slightly.

### Gaps
- Whether the 45/200 prices were ever official or whether the 2025 guides saw regional prices. Not resolvable from here.
- The DevForum Creator Spotlight page returned an empty body on two fetch routes (`/t/...` and `/raw/4036940`), so no new developer quotes were extracted from it; the prior file's summary stands.

---

## 1. The first five minutes of a brand-new player's first run

### Takeaway
The opening is: lobby, step into a matchmaking box, pick a team size of 1-5, spawn at a camp with an Old Axe and a five-slot sack, chop, feed the fire, open the chests by camp, and reach a first night at minute three in which the Deer is visible but does not attack. An in-game tutorial exists but no source I could read documents its wording.

### Cited Findings
**Lobby and run start**
- The lobby is a shared server (the API reports `maxPlayers` 25). `[official]` [Roblox games API](https://games.roblox.com/v1/games?universeIds=7326934954). The game's whole store description is three short lines: build a camp with friends, something is watching you, the title. `[official]` same.
- A run starts when a player walks into a matchmaking box in the lobby and selects a team size from 1 to 5. `[community]` [Miraheze wiki, Tutorial page, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/99_Nights_in_the_Forest_Tutorial); [99nightsintheforest.wiki](https://99nightsintheforest.wiki/); [99nightsintheforest.space, undated](https://99nightsintheforest.space/games/99-nights/how-to-play/).
- Also in the lobby: the general store with the daily class stock, "to the left" on joining, and a Classes button on the left of the screen `[community]` [Miraheze, Classes, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Classes), [rblxguide, 2026-06-04](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-all-classes-how-to-unlock-2026); a large white slot machine behind the spawn area that rolls daily quests `[single source]` [roonby, 2025-11-14](https://roonby.com/2025/11/14/all-daily-quests-how-to-finish-them-in-99-nights-in-the-forest/amp/); and, only for players whose best run reached 10 days, biome selection and a Hardcore toggle `[single source]` [rblxguide, 2026-06-17](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-biome-vs-hardcore-mode-guide-2026).

**Spawn, kit and first prompts**
- The player spawns "in a tiny forest" and is told to follow the in-game tutorial. `[single source]` Miraheze Tutorial page (a stub). The tutorial's steps and text are not documented there or anywhere else I could read.
- Every player starts with an Old Sack (5 slots) and an Old Axe; a class can add or replace items (Lumberjack swaps in a Good Axe). `[single source]` [rblxguide beginner guide, 2026-05-20](https://rblxguide.com/games/99-nights-in-the-forest/updates/beginner-guide-survive-day-1-10).
- The camp already contains the campfire, a Crafting Bench at level 1, and a grinder beside the bench that turns junk into scrap. `[community]` [rblxguide map guide, 2026-04-28](https://rblxguide.com/games/99-nights-in-the-forest/updates/map-locations-guide); [blobloxpedia, 2026-10-27](https://blobloxpedia.com/99-nights-in-the-forest-beginner-guide/). A missing-children poster at camp gives a clue to each child when clicked. `[community]` [Miraheze, Missing Children, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Missing_Children); roonby 2025-06-20.

**First actions and first rewards**
- A chopped tree gives 3 logs and 1 sapling. `[single source]` roonby 2025-06-20.
- About 6 logs take the campfire from level 1 to level 2. `[community]` [Miraheze, Campfire, 2026-07-25](https://99nightsintheforestroblox.miraheze.org/wiki/Campfire); rblxguide 2026-05-20. One fan page says a coal pile or 6 logs is always guaranteed near a level-1 fire. `[single source]` 99nightsintheforest.space.
- Level 2 changes the fire's look: three log benches appear around it. `[single source]` Miraheze Campfire.
- Common Chests stand near camp and can hold a Bandage, Good Sack (15 slots), Good Axe, Old Flashlight, Spear, Revolver with ammo, fuel canister, seeds, an Old Rod, or 1 Diamond. `[single source]` [rblxguide chests, 2026-05-18](https://rblxguide.com/games/99-nights-in-the-forest/updates/all-chests-loot-tables-ranked) and beginner guide.
- First crafts at the level-1 bench: Map (3 Wood, opened with M), Old Bed (20 Wood, adds 1 to the day counter's advance), Bunny Trap (5 Wood), and Bench level 2 (5 Wood + 1 Scrap). `[press]` [Beebom crafting list, 2025-09-29](https://beebom.com/99-nights-in-the-forest-crafting-recipes/).
- Food: raw meat is cooked by dropping it on the campfire; berries and carrots grow wild. `[community]` Miraheze Tutorial page; roonby 2025-06-20.

**Clock**
- A day lasts 3 minutes and a night 1 minute 30 seconds. `[single source]` [Miraheze, Days, 2026-01-31](https://99nightsintheforestroblox.miraheze.org/wiki/Days). One undated store-affiliated guide says 6-7 and 3-5 minutes instead; I weight it low. `[single source]` [SSEGold, undated](https://www.ssegold.com/99-nights-in-the-forest-beginner-survival-guide).
- On night 1 the Deer does not attack: it watches from a distance and runs if approached; wolves and alpha wolves do not spawn that night. `[community]` Miraheze Tips And Tricks; [itemlevel, 2025-07-01](https://itemlevel.net/ultimate-guide-to-roblox-99-nights-in-the-forest/); blobloxpedia 2026-10-27; [obbydesk, 2026-10-10](https://www.obbydesk.com/blog/99-nights-in-the-forest-beginner-guide).
- On night 2 one of four short cutscenes can play (the Deer dragging an alpha wolf, the Deer eating a bear, a child crying, cultists worshipping glowing eyes); after it, the Deer hunts on every later night. `[community]` [99nightsintheforest.wiki, The Deer, 2026-10-13](https://99nightsintheforest.wiki/The_Deer_Monster); [Miraheze, The Deer, 2026-08-06](https://99nightsintheforestroblox.miraheze.org/wiki/The_Deer).
- The Pelt Trader always arrives on day 2 and asks for a Bunny Foot; the first trade offers a Good Axe, Good Sack or Old Flashlight. `[community]` Miraheze Days; [Pixel Twelve, 2026-09-10](https://pixeltwelve.com/articles/99-nights-in-the-forest-beginner-guide).

### Inferences
- `[analysis]` **Timeline from the wiki timings (no day multipliers):** 0:00 spawn; about 0:30-1:30 first trees, first fire feed, level 2; 1:30-3:00 chests and map; 3:00 first nightfall and first sight of the Deer; 4:30 day 2 and the Pelt Trader; 7:30 night 2, the cutscene and the first real threat; 16:30 the first raid (night 4). So the first five minutes contain one full day, one safe night and the start of day 2.
- `[analysis]` **The world teaches, the tutorial only points.** The starting kit is one verb (axe) and one container (sack); the only lit, animated object is the fire; the bench sits next to it with a 3-wood recipe. A player who does the obvious thing gets a visible reward within a minute (the fire grows benches). Mechanism: clear goals and immediate feedback.
- `[analysis]` **Night 1 is a rehearsal.** Showing the monster while removing its attack lets a child learn "night = stay by the fire" without dying, then the night-2 cutscene announces that the rule is now real. Mechanism: anticipation and safe mastery before loss is possible. This is the single most copyable onboarding beat.
- `[analysis]` **The first chest is a variable reward placed inside the safe radius,** and it can contain the meta currency (1 Diamond). The player learns in minute two that chests are a gamble worth walking to. Mechanism: variable rewards.
- `[analysis]` **The first upgrade is nearly free** (6 logs, or 5 wood + 1 scrap), so every new player owns an upgrade before the first night. Mechanism: endowed progress.
- `[analysis]` Rolimon's average playtime of about 16 minutes (prior file) is almost exactly the time to the first raid at base speed. Average playtime mixes in short lobby visits, so this is weak evidence, but it suggests many sessions end before or at the first set piece.

### Gaps
- **Tutorial text: not found.** Tried the Miraheze Tutorial page (stub), two independent wikis, eight beginner guides, PC Gamer tips (title only), Destructoid, theclick.gg and Sportskeeda (blocked), and searches for objective or info-bar wording. One low-quality fan page mentions a "practice lesson"; one low-quality review says the game lacks detailed tutorials. Needs a five-minute in-game recording.
- Exact spawn position relative to the fire, whether the class kit is in hand or in the sack, and whether the first objective is shown as text or a marker: not found.
- Whether the lobby shows a countdown in the matchmaking box, and how long it takes: not found.

---

## 2. The day/night loop, its timings, and how it changes over a run

### Takeaway
A 4.5-minute cycle (3 minutes day, 1.5 night) is the heartbeat, but the day counter can advance up to 9 per night once beds and children are in, so "99 nights" shrinks from about 7.4 hours to under an hour. The loop moves from "feed the fire" to "run expeditions and manage a base" as the fire's cost rises steeply and automation arrives.

### Cited Findings
- Cycle: 3 minutes day, 1 minute 30 seconds night. The multiplier starts at 1 day per night; rescued children and crafted beds raise it to a maximum of 9. `[single source]` [Miraheze, Days, 2026-01-31](https://99nightsintheforestroblox.miraheze.org/wiki/Days).
- Four beds exist, one per bench level 1-4 (Old 20 Wood; Regular 5 Scrap; Good 10 Scrap + 10 Wood; Giant 30 Scrap + 20 Wood + 1 Cultist Gem); each adds 1. `[press]` [Beebom, 2025-09-29](https://beebom.com/99-nights-in-the-forest-crafting-recipes/). Four children add 1 each. `[community]` Miraheze Missing Children.
- A Sundial (5 Scrap, bench 2) shows time to the next day or night. A Temporal Accelerometer (bench 5) skips the next night for 1 Cultist Gem. `[press]` Beebom; Miraheze Days.
- Day 99 plays a cutscene and shows the time taken; the run then continues without end, and the Deer is "hungry" much more often after day 99. `[community]` Miraheze Days and The Deer.
- Day-triggered changes: Pelt Trader on day 2; first raid on day 4; rain possible after day 5 and thunder after day 10 ("without multipliers"); Owl or Ram can first appear on night 3 if their biome is present (one guide says a 50% chance). `[community]` Miraheze Days, Campfire; Gamezebo 2025-07-31; `[single source]` for the 50% figure, [findingdulcinea, 2025-10-21](https://findingdulcinea.com/all-mobs-and-npcs-99-nights-in-the-forest/).
- Guide pacing targets: campfire level 2 on days 3-4 and level 6 by days 60-80; the Cultist Stronghold on days 7-10; Crock Pot on days 3-5. Expert solo advice is campfire level 3-4 on day 1. `[single source]` each: [rblxguide campfire path, 2026-05-04](https://rblxguide.com/games/99-nights-in-the-forest/updates/campfire-upgrade-path); rblxguide beginner 2026-05-20; Miraheze Tips And Tricks.
- Badges define the long tail: Survive 10...100 days, Determined I (250 days in one run) and II (500). `[press]` [allthings.how badges, 2026-07-25](https://allthings.how/99-nights-in-the-forest-how-to-get-all-badges-full-badge-guide/).

**What a day and a night look like at five points** (facts cited above or in sections 3-6; the stage descriptions themselves are `[analysis]`)

| Counter | Day activity | Night activity | New at this stage |
|---|---|---|---|
| Night 1 | Chop, feed fire to level 2, open camp chests, craft map and first bed | Free work time: the Deer watches, no wolves | Fire level 2; first chest roll |
| About night 10 | Scrap runs to cabins, bench 2-3 (farm plots, crock pot, biofuel), first child (5 wolves), Stronghold attempt | Stay in the light or carry a flashlight; raid every fourth night or so with axe then spear cultists and crossbows | Rain; the biome's second monster; Pelt Trader chain |
| About night 30 | Expeditions into the secondary biome, bench 4 (teleporters, oil drill, ammo crate), second and third child (alpha wolves, bears) | Raids with stronger weapons; nights now advance the counter by several days each | Each cycle is worth 4-6 days; children working at camp |
| About night 60 | Fuel logistics for campfire 5-6 (hundreds of logs, coal, oil), bosses (Cultist King, Frog King, Mothership), bench 5 | Larger raids (cap of 8 cultists per one wiki), Juggernauts and bombers | Whole map revealed at fire level 6; respawn capsule, weather machine, night skip |
| Night 99 | Final preparation; all four children needed for the good ending | Ending cutscene, run time shown, 3 diamonds (8 on hard) | Endless mode toward 250 and 500 days |

### Inferences
- `[analysis]` **Raw run length:** 99 x 4.5 min = 7 h 25 min at 1x; at the 9x cap, 11 cycles = about 50 minutes. The Swiftness badge (99 days in 90 minutes) needs an average multiplier of about 5, so a run that rescues children and builds beds early lands at roughly 60-100 minutes. This matches the prior file's "1-3 hours" guide estimates.
- `[analysis]` **The multiplier converts skill into time.** Beds and children do not make the run easier; they make it shorter. That is an unusual reward: it pays the player in session length, which is what a young audience with 16-minute average sessions is shortest of. Mechanism: goal-gradient (the counter visibly accelerates toward 99).
- `[analysis]` **Night is short on purpose.** At 90 seconds, night is a third of the cycle: long enough to be tense, short enough that a player who made a mistake is seconds from dawn. The Deer leaving at sunrise is a built-in rescue.
- `[analysis]` **The loop inverts over a run.** Early, the fire is the task. Mid-run, the fire's cost (50-120 logs a level) is too high to hand-feed, so biofuel, oil drills, the kids' jobs and teleporters turn the player from a gatherer into a logistics manager; the reason to leave camp shifts from wood to keys, gems and bosses.

### Gaps
- Whether raid cadence and weather follow the displayed day or the number of nights actually played: not stated anywhere. The wiki's "without multipliers" wording for rain suggests displayed day `(verify)`.
- Real median run length and where players stop: no public data.
- What a typical multiplier is at day 30 or 60: no data; the table's "4-6" is my estimate.

---

## 3. Campfire and crafting bench: levels, costs, unlocks, map reveal, goal structure

### Takeaway
Two upgrade tracks sit side by side at spawn. The campfire (6 levels) gates the map and the children and costs fuel on a steep curve; the bench (5 levels) gates recipes and costs wood, scrap and then raid and boss drops. Together they keep a short, a medium and a long goal on screen at all times.

### Cited Findings
**Campfire** (costs per the wiki; "+" marks are the wiki's own)

| Level | Look | Cost to reach the next level |
|---|---|---|
| 1 | Bare logs | 6 logs (plus small items) |
| 2 | Three log benches | 11 logs, coal (2+ or 7+, sources differ), 2+ fuel canisters |
| 3 | 6 border rocks | 50-75+ logs, 23+ coal, 9-12+ canisters, about 30 biofuel |
| 4 | 12 border rocks | 70-120+ logs, 45+ coal, 19-25+ canisters, 4+ oil barrels |
| 5 | Stone base | 275-350+ logs, 170+ coal, 35+ canisters, 8+ oil barrels, about 80 biofuel |
| 6 | Bigger stone base | Maximum; earns Firemaking IV |

`[community]` [Miraheze, Campfire, 2026-07-25](https://99nightsintheforestroblox.miraheze.org/wiki/Campfire); [rblxguide, 2026-05-04](https://rblxguide.com/games/99-nights-in-the-forest/updates/campfire-upgrade-path).

- The fire is a single progress bar that both drains over time and fills toward the next level; from level 3 a log adds less than 1%. `[single source]` Miraheze Campfire.
- Each level widens the safe zone and opens more of the map; level 6 reveals the whole map. Safe-zone radii are not published. `[community]` Miraheze Campfire; Pixel Twelve 2026-09-10; allthings.how badges 2026-07-25.
- Level gates: Dino Kid's cave after level 2 (other guides say 3), Kraken Kid at 3-4, Squid Kid at 5, Koala Kid at 5-6; Bee biome at 2+; Tool Workshop at 3+; Fishing Hut near camp at 3-4; Iron Chests in level-4+ areas; oil barrels in level 5-6 areas. `[community]`, sources disagree by one level: Miraheze Missing Children; findingdulcinea 2025-10-21; [rblxguide map guide, 2026-04-28](https://rblxguide.com/games/99-nights-in-the-forest/updates/map-locations-guide); rblxguide chests 2026-05-18.
- Weather attacks the fire: rain and snow "drastically" raise the burn rate, chopped logs come out wet and cannot be burned (dry them in a Wood Rain Storage or turn them into biofuel); higher fire levels resist weather. `[single source]` Miraheze Campfire.
- Standing near the fire heals. `[single source]` obbydesk 2026-10-10.
- **Fire out:** not a loss. The safe zone ends, the campfire icon disappears and the Map cannot be opened, and after day 1 the Deer spawns next to the fire already hungry. `[single source]` Miraheze Campfire and The Deer. Two low-quality guides say a dead fire ends the run; nothing else supports that. `[single source]` blobloxpedia 2026-10-27.
- Firemaking I-IV badges pay 2, 2, 2 and 4 diamonds at levels 3, 4, 5 and 6. `[press]` allthings.how badges 2026-07-25.

**Crafting bench**

| Level | Upgrade cost | Recipes it unlocks (selection) |
|---|---|---|
| 1 | Start | Map 3 Wood; Old Bed 20 Wood; Bunny Trap 5 Wood |
| 2 | 5 Wood, 1 Scrap | Sun Dial; Farm Plot; Regular Bed; Compass; Wood Rain Storage; Shelf (2 Scrap); Freezer; Log Wall (12 Wood); Bear Trap (3 Scrap) |
| 3 | 15 Wood, 10 Scrap | Crock Pot; Good Bed; Radar; Boost Pad; Biofuel Processor; Torch (expands the safe zone); Lightning Rod |
| 4 | 30 Wood, 20 Scrap, 2 Cultist Gems | Ammo Crate; Giant Bed; Oil Drill; Teleporter (needs two) |
| 5 | 50 Wood, 50 Scrap, 1 Gem of the Forest | Respawn Capsule; Temporal Accelerometer; Weather Machine |

`[press]` [Beebom, 2025-09-29](https://beebom.com/99-nights-in-the-forest-crafting-recipes/); upgrade costs corroborated by blobloxpedia 2026-10-27 and a search summary of GamesRadar and Sixstoreys. Farm Plot is 10 Wood in Beebom and 20 in rblxguide (conflict). Recipes have been added since (Supply Crate, Sawmill planks in June 2026, Chef station, defence blueprints), so the 2025 list is incomplete.

- A separate Tool Workshop (anvil, rebuilt from Anvil Pieces found at a guarded structure) crafts Hammer, Bandage (2 Bunny Foot + 2 Wolf Pelt), Chainsaw, Riot Shield, Tactical Shotgun, armour and trim kits, mostly from pelts and Cultist Gems. `[press]` Beebom 2025-09-29; rblxguide map guide.
- Cultist Gems drop from the last cultist of each raid and from cultist structures; the Gem of the Forest is assembled from fragments (Stronghold Ruby Chest, Gold Chests, and raids after night 99). `[community]` Gamezebo 2025-07-31; 99nightsintheforest.wiki Cultists 2026-10-13; rblxguide chests 2026-05-18.
- Crafting badge: bench level 4, 2 diamonds. `[press]` allthings.how badges.

### Inferences
- `[analysis]` **Three horizons, always visible.** Short: the fire bar and the next bench level (minutes). Medium: the next child's cave, opened by a fire level, guarded by a known enemy that drops the key (one or two sessions' worth of nights). Long: the 99 on the counter, then badges. A player never has to ask what to do next. Mechanism: nested clear goals.
- `[analysis]` **The fire is one bar doing three jobs** (timer, health of the safe zone, XP to the next map ring). Feeding it is never wasted, and letting it drop costs both safety and progress. Mechanism: loss aversion on a resource the player built.
- `[analysis]` **The cost curve changes the verb.** 6 logs, then 11, then 50+, then 275+. The jump at level 3 is where hand-chopping stops being viable and the bench-3 Biofuel Processor appears: the game introduces the problem and the tool in the same minute.
- `[analysis]` **Bench 4 is locked behind the raid.** Two Cultist Gems are needed, and a gem drops from the last cultist of a raid, so the scary set piece is also the key to teleporters and the fourth bed. Bench 5 is locked behind the Stronghold or late raids. Mechanism: the threat is reframed as a reward source.
- `[analysis]` **Map reveal is the reward for fuel.** The world literally gets bigger when the fire does, which is the same structure as the Moon game's generator regions; 99 Nights adds a named, guarded objective (a child) in each new ring.

### Gaps
- Safe-zone and reveal radii per level; burn rate; fuel value of each item: not published (the wiki gives only relative statements).
- A current, complete recipe list for late 2026 (the readable full list is from September 2025).

---

## 4. Exploration and loot

### Takeaway
Loot is tiered by distance and danger: common chests by camp, better chests in rings opened by the fire, biome chests behind biome hazards, and fixed-reward chests behind dungeons and bosses. One secondary biome out of three is rolled per run, which is the main thing that differs between runs.

### Cited Findings
- **Chest tiers** (about 18-20 types): Common and Good near camp and through the forest; Iron in campfire-4+ areas (Rifle, Strong Flashlight); Gold and Legendary deeper (Strong Axe, Iron Body, Giant Sack, Medkit, Oil Barrel, Morningstar, Cultist Gem, Gem fragment); Ruby and Diamond in the Cultist Stronghold (Chainsaw, Kunai, Riot Shield, Tactical Shotgun; Diamond Chest is a fixed 5 Diamonds); biome chests (Cold/Ice, Hot/Infernal, Vine/Jungle); Frog, Alien, Miner's, Obsidiron (crafted), and seasonal chests. Most ordinary chests can contain 1 Diamond. `[single source]` [rblxguide chests, 2026-05-18](https://rblxguide.com/games/99-nights-in-the-forest/updates/all-chests-loot-tables-ranked); diamonds in chests also `[community]` [Miraheze, Diamonds, 2025-08-26](https://99nightsintheforestroblox.miraheze.org/wiki/Diamonds), [Gamezebo, 2025-08-22](https://www.gamezebo.com/walkthroughs/how-to-get-diamonds-in-99-nights-in-the-forest).
- **Sack sizes:** Old 5, Good 15, Giant 25 (Infernal Sack 20, cooks meat inside its biome). `[single source]` rblxguide beginner 2026-05-20 and chests.
- **Biomes:** every run is the Forest plus one secondary biome drawn from Snow, Volcanic and Jungle, about one in three each; a newly released biome is forced for about a week; players with 10 "highest days" can pick the biome in the lobby. Each biome has its own unkillable monster (Owl in Snow, Ram in Volcanic, Cat in Jungle), its own hazard (a freeze meter in Snow, lava in Volcanic, trapped temples in Jungle), animals, chests and a boss or temple. `[single source]` [rblxguide, 2026-06-17](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-biome-vs-hardcore-mode-guide-2026) and map guide 2026-04-28.
- **Structures** (about 72 documented locations per one guide, via search summary): Watchtower (5 Old Flashlights), Fishing Cabin (5 Old Rods, dock chest), Mineshaft (5 coal, chest), Abandoned Pillars (coal, oil, rifle), Cultist Church, Cultist Base and Laboratory (4 melee + 2 crossbow cultists, gems), Tool Workshop (guarded; anvil pieces), gun cabinets (a revolver or rifle with ammo), Gunsmith Shed, Sawmill (logs to planks, June 2026), Bee and Fairy mini-areas. `[single source]` rblxguide map guide; [rblxguide Forest Wakes Up, June 2026](https://rblxguide.com/games/99-nights-in-the-forest/updates/99-nights-the-forest-wakes-up-update-2026).
- **Cultist Stronghold:** three floors of cultists; Ruby Chest, Diamond Chest (5 Diamonds), Cultist Gems, Gem fragment; the Deer cannot attack inside; it resets on about a 20-minute cycle, which makes it the repeatable diamond farm the developers described. `[community]` rblxguide beginner and map guides; Miraheze Tips And Tricks; cooldown also in the [Change.org petition text](https://www.change.org/p/remove-the-stocks-system-in-roblox-s-99-nights-in-a-forest).
- **Caves:** four locked child caves (keys: wolves drop Red, alpha wolves Blue, bears Yellow and Grey); the Caverns (added November 2025) with four statue sections, a Blessings system, the Bat, and Miner's chests; the Frog Cave (Frog Keys, Frog King). `[single source]` rblxguide map guide; rblxguide chests.
- **Traders:** Pelt Trader (from day 2; a trade ladder Bunny Foot, Wolf Pelt, Alpha Wolf Pelt, Bear Pelt for revolvers, giant sacks, a rifle); Fairy (flowers, a shared team inventory, for seeds; price rises 20 per purchase to a cap of 80); Tool Trader (rods, flutes, bandages, a hammer for Mossy Coins; Old Rod 20); Furniture Trader (cosmetic furniture for Mossy Coins); Sketchy Salesman (offerings, appears near camp around night 3). `[community]` roonby 2025-06-20; findingdulcinea 2025-10-21; rblxguide beginner; [allthings.how offerings, 2026-04-20](https://allthings.how/99-nights-in-the-forest-offerings-guide-and-effects/).
- **Fishing:** rods have levels and an upgrade station; fish include mackerel, salmon, clownfish, char, eel, swordfish, shark; badges for 100 fish, the fish index, 30 sharks and a maxed rod. `[community]` [Miraheze, Hunger, 2026-07-31](https://99nightsintheforestroblox.miraheze.org/wiki/Hunger); allthings.how badges 2026-07-25.
- **Farming:** Farm Plots grow food every 2 days; seeds come from the Fairy and chests; a Watering Can and class perks change yields (Farmer). `[community]` Beebom 2025-09-29; [Pocket Tactics classes, 2026-04-24](https://www.pockettactics.com/99-nights-in-the-forest-classes).
- **Taming:** a Taming Flute (Old, Good, Strong) is played near an animal to fill a bar, then the animal is fed what it asks for, repeating for several "hearts" (wolf 3, alpha wolf 4). Wolf: 3 steak + 3 morsel; bear: 5 steak, 5 pumpkin, 5 salmon; mammoth: 10 pumpkin, 5 cake. Cap of 2 pets (Zookeeper 3, Beastmaster 5). Tamed wolves fight and defend camp. `[single source]` [rblxguide taming, 2026-11-02](https://rblxguide.com/games/99-nights-in-the-forest/updates/how-to-tame-animals).
- **Trinkets:** items found on the map that level the rescued kids (see the prior file's Kids Have Jobs entry); Dino Kid has 10 items he reacts to uniquely. `[single source]` rblxguide 2026 badges, 2026-10-11.
- **Random events:** Alien invasion (UFO, Mothership), meteor shower (Meteor Anvil, obsidiron), frog invasion, "Deer is hungry" nights, weather. Owned Modifier Flames can force a chosen event on day 3. `[community]` findingdulcinea 2025-10-21; [Beebom flames, 2026-02-22](https://beebom.com/99-nights-in-the-forest-modifier-flames-guide).
- **Fog and the map:** the crafted Map shows explored and unexplored ground, the campfire, biome borders and landmarks; the Explorer class gets a speed boost after clearing fog and a larger map radius; a Radar (bench 3) spends scrap to detect key locations. `[community]` itemlevel 2025-07-01; Pocket Tactics classes; Beebom crafting.

### Inferences
- `[analysis]` **Why go further out:** each ring has something the ring before cannot give. Camp ring: wood and common chests. Ring 2: scrap buildings, the first child, a flashlight tower. Ring 3-4: coal, fuel canisters, iron chests with guns, the anvil. Outer: oil (the only way to finish the fire), gold chests, the Stronghold's guaranteed diamonds, biome bosses. The design never lets the inner ring satisfy the next upgrade. Mechanism: escalating commitment with visible payoff.
- `[analysis]` **Risk is priced in time, not just damage.** The Deer makes distance dangerous only at night, so every expedition is a 3-minute bet: how far can I go and still be back by dark? The Sundial, Compass, Boost Pad and Teleporter are all purchases that widen that bet. Mechanism: self-set risk and near-miss tension.
- `[analysis]` **Variable reward with a floor.** Chests roll from a table (the Gambler class makes this literal), but the Stronghold's Diamond Chest and the children are fixed rewards. Players get both the slot-machine pull and a dependable plan.
- `[analysis]` **Collection sets spread across runs.** Fish index, pelts, tamed animals, kid trinkets, furniture and 18+ chest types are each a small checklist. Mechanism: collection and completion.
- `[analysis]` **How random is a run?** The biome roll (1 of 3), chest contents, which random events fire, trader arrival and some building spawns vary. The forest's structure types, the Stronghold, the child caves and their guards do not. So a second run feels like the same place with a different neighbour, and knowledge carries over almost fully.

### Gaps
- Whether structure positions are randomised per run or fixed: one guide calls the map "randomly generated", another lists "fixed" landmarks; not resolved `(verify)`.
- Chest spawn rules by ring beyond "Iron in level-4+ areas"; drop rates; the size of the map in studs: not found.
- Pets and eggs as cosmetics (mentioned in the prior file): I found only run-scoped tamed animals; nothing on a persistent pet collection.

---

## 5. Building and base

### Takeaway
The base is a set of placeable utilities around the fire rather than free-form construction: beds that speed the counter, storage, food production, fuel automation, traps and walls, travel, and late-game "break a rule" machines. Its look changes with fire level, rescued children and furniture.

### Cited Findings
- **Counter:** four beds, +1 each. **Storage:** Shelf, Freezer, Wood Rain Storage. **Food:** Farm Plot, Crock Pot (stew restores half the hunger bar), Bunny Trap. **Fuel:** Biofuel Processor (meat and logs into biofuel), Oil Drill, Sawmill. **Defence:** Log Wall, Log Gate, Bear Trap, Torch (extends the safe zone), Lightning Rod; defence blueprints from chests and the Base Defender class (Spikes, Barbed Wire, Lava Mine); the limited Engineer class's Candy Turret. **Travel:** Boost Pad, Teleporter pairs. **Utility:** Sundial, Compass, Radar, Ammo Crate. **Rule-breakers at bench 5:** Respawn Capsule (revives the most recently dead player, recharged with Cultist Gems), Temporal Accelerometer (skips a night), Weather Machine (no rain or storms for 3 days). `[press]` [Beebom, 2025-09-29](https://beebom.com/99-nights-in-the-forest-crafting-recipes/) and [Beebom revive, 2025-09-29](https://beebom.com/how-to-revive-in-99-nights-in-the-forest/); `[single source]` rblxguide chests 2026-05-18 and beginner 2026-05-20 for blueprints and Log Gate.
- A Hammer (anvil, 5 Scrap + 5 Wood) moves placed structures. `[press]` Beebom.
- The fire's model changes at every level (benches, 6 rocks, 12 rocks, stone base, bigger stone base). `[single source]` Miraheze Campfire 2026-07-25.
- Each rescued child walks to the edge of the firelight and pitches a tent; tent colours follow rescue order (red, blue, yellow, purple). `[single source]` Miraheze Missing Children 2025-08-26. Since mid-2026 each child also has a job and a workplace at camp (prior file).
- Furniture is cosmetic, bought from the Furniture Trader with Mossy Coins or awarded by badges (Icy Throne, Fishbowl, Bearskin Rug, Lava Fountain, Meteor Lamp, Happy's Cart). The 199-Robux Decorator Pass adds a hammer and paintbrush in the day-1 supply crate, remote buying from the Furniture Trader and discounts. `[community]` findingdulcinea 2025-10-21; allthings.how badges 2026-07-25; `[official]` [Roblox game-passes API](https://apis.roblox.com/game-passes/v1/universes/7326934954/game-passes?passView=Full&pageSize=100) for the pass.
- "Deer Buddy" is a craftable furniture item that buffs nearby players and stacks; its Robux products are currently off sale. `[official]` developer-products API descriptions.
- Engineering badge: build 50 structures (5 diamonds plus three Blue Flames). `[press]` allthings.how badges.
- Cultists that survive a raid until morning speed up the campfire's drain in proportion to how many are left. `[single source]` 99nightsintheforest.wiki Cultists 2026-10-13.

### Inferences
- `[analysis]` **Every placeable answers a pain the player has already felt:** wet logs, a full sack, a long walk, a dead friend, a rainy week. Building is therefore always a relief purchase, not decoration. Mechanism: competence and autonomy (the player fixes their own problem).
- `[analysis]` **The base is a visible save of effort inside an unsaved run.** At minute 40 the camp has a stone hearth, four coloured tents, beds, plots and a teleporter. That accumulated picture is what makes a wipe hurt and a 230-Robux revive tempting. Mechanism: sunk cost and loss aversion.
- `[analysis]` **Bench-5 machines sell rule breaks for in-run currency** (a free revive, a skipped night, no weather). They are the earned versions of things that are otherwise paid or impossible, which keeps the paid revive from being the only way back.
- `[analysis]` Walls and traps exist but the genre's defensive depth is modest; the safe zone, not fortification, is the main defence. The base is mostly an economy.

### Gaps
- Whether structures can be destroyed by cultists, and repair rules: not found.
- Whether furniture unlocked by badges is placed free in every later run or must be re-bought: not found.
- How kids' job stations look and are placed: see the prior file's sources; not re-read here.

---

## 6. Threats

### Takeaway
There is one rule-making threat (the Deer: darkness kills, light saves), a small set of readable animals that double as key-holders, a scheduled group threat (cultist raids announced twice before they land), and per-biome unkillable monsters that each ask for a different skill. Escalation is mostly "the same things, armed better and more often", plus weather and hunger as slow pressure.

### Cited Findings
**The Deer**
- Unkillable; 25+ damage per hit, rising with day count and when hungry; walkspeed listed as 35+. Starts slower than a sprinting player and gets faster the longer it chases and after each stun. `[community]` [Miraheze, The Deer, 2026-08-06](https://99nightsintheforestroblox.miraheze.org/wiki/The_Deer); [99nightsintheforest.wiki, 2026-10-13](https://99nightsintheforest.wiki/The_Deer_Monster); [rblxguide entity page, undated](https://rblxguide.com/games/99-nights-in-the-forest/entities/the-deer). (The "35, faster than a player" and "slower than a sprinting player at first" statements conflict.)
- Tells: rustling leaves before it spawns nearby; twitching ears; a server message on nights when it is "hungry"; red eyes and a run on all fours when hungry. `[community]` [Roblox Den, 2026-05-19](https://robloxden.com/game-codes/99-nights-in-the-forest/guides/the-deer-in-99-nights-in-the-forest-everything-you-need-to-know); Miraheze The Deer; 99nightsintheforest.wiki.
- Counters: the lit campfire (it will not enter, and is stunned and flees if a chased player reaches it); a flashlight stun that gets shorter with each use; sunrise; the Cultist Stronghold; ladders and rooftops; doorways it cannot fit through. If it gets stuck on a building, the game spawns wolves to push the player out. `[community]` Roblox Den; Miraheze Tips And Tricks and The Deer.
- During a raid it stands outside the firelight and watches, and only attacks players far from camp. `[community]` Miraheze The Deer; Gamezebo 2025-07-31.
- Roblox staff's spotlight says the Deer was designed to be scary without putting off younger players (prior file); a search summary of the same post describes it running at players on two legs. `[official]`, via the prior file and a search summary (page body not readable today).

**Animals**
- Wolf about 70-75 HP, 19-20 damage, packs, from night 2; Alpha Wolf 90-125 HP; Bear 300-350 HP, 35-40 damage; biome animals (Arctic Fox 80, Polar Bear 500, Mammoth 800 neutral, Scorpion 50, Hellephant 800, Boar 125). Each drops meat and a pelt; the wolves and bears guarding a child's cave drop its key. `[community]`, figures differ slightly: rblxguide beginner 2026-05-20 and map guide; findingdulcinea 2025-10-21.

**Cultists and raids**
- First raid: day 4, scripted. A red message in the day says something evil will arrive that night; a second at nightfall tells players to return to the fire; drums and a cutscene open the raid. Only axe cultists come. `[community]` [Gamezebo, 2025-07-31](https://www.gamezebo.com/walkthroughs/99-nights-in-the-forest-cultist/) (quoting the first message as "Something evil is approaching your campfire… it arrives tonight"); [99nightsintheforest.wiki, Cultists, 2026-10-13](https://99nightsintheforest.wiki/Cultists).
- Cadence after that: about every four nights (about 18-20 minutes at base speed); one guide says three, and more often after day 50. `[community]` 99nightsintheforest.wiki; [rblxguide cultist page, undated](https://rblxguide.com/games/99-nights-in-the-forest/entities/cultist); `[single source]` findingdulcinea for "after day 50".
- Escalation: melee weapons step from Old Axe (7 damage) to Spear (15) to Morningstar (30); Crossbow cultists (15 per shot), Juggernauts and bombers join later; the count per raid rises to a maximum of 8; HP about 100-120. `[community]` 99nightsintheforest.wiki Cultists; findingdulcinea; Gamezebo.
- Reward: the last cultist of each raid drops a Cultist Gem; after night 99 also a Gem of the Forest fragment; corpses can be burned as fuel. Penalty: cultists alive at dawn drain the fire faster. `[single source]` 99nightsintheforest.wiki Cultists.
- Hard mode adds corrupted wolves, Darkstring cultists and earlier, larger raids. `[single source]` rblxguide 2026-06-17.

**Other unkillable monsters**
- Owl (Snow): its eyes fill red while the player moves and it attacks when they fill, a "red light, green light" rule. `[single source]` findingdulcinea 2025-10-21.
- Ram (Volcanic): arrives after a cutscene; walks at the player, then winds up a charge at one random player; a flashlight stuns it while walking but not once the charge starts; teams dodge sideways together because it turns slowly; its charge destroys trees. `[press]` [PCGamesN, 2025-09-24](https://www.pcgamesn.com/99-nights-in-the-forest/ram).
- Cat (Jungle; one guide lists 78 damage and walkspeed 60) and Bat (Caverns, November 2025). `[single source]` rblxguide map guide 2026-04-28. Behaviour details not found.
- Bosses: Cultist King (Volcanic palace), Frog King, Alien Mothership, each with a badge. `[press]` allthings.how badges 2026-07-25.

**Hunger and weather**
- Hunger is a bar measured in "forks" that drains constantly; it can kill; raw meat damages the eater. Food values: carrot, berry, apple 1; morsel or steak 1 raw and 2 cooked; ribs 2 and 4; pumpkin 4; stew 4 (half the bar). No drain rate is published. `[community]` [Miraheze, Hunger, 2026-07-31](https://99nightsintheforestroblox.miraheze.org/wiki/Hunger); rblxguide beginner; itemlevel 2025-07-01.
- Weather: rain (after day 5), thunderstorms with targeted lightning (after day 10), snow and blizzards; all raise fire drain. `[single source]` Miraheze Campfire.

### Inferences
- `[analysis]` **One rule, taught once, never broken:** dark outside the ring is death, light is safety. Every later system is a variation on it (torch extends it, flashlight carries a little of it, rain shrinks it, the Stronghold is a second pocket of it). A seven-year-old can state the rule. Mechanism: clear, learnable threat model, which produces mastery rather than helplessness.
- `[analysis]` **Each monster is one verb.** Deer: get to light. Owl: stop moving. Ram: sidestep together. Cultists: stand and fight at the fire. These are easy to teach a friend and easy to read in a clip, the same "one tell, one counter" pattern the prior file drew from DOORS.
- `[analysis]` **Raids are telegraphed at three distances** (daytime message, nightfall message, drums), which hands the away team a decision instead of a surprise, and the first one is tuned to be won. Mechanism: anticipation, then early competence.
- `[analysis]` **The stun that weakens with use** and the Deer that speeds up while chasing are anti-mastery brakes: the escape tool works, but leaning on it fails. That keeps the monster frightening at hour 20.
- `[analysis]` **Late-game novelty comes from outside the core loop** (biome monsters, bosses, events, hard mode) rather than from the raid, whose composition tops out at 8 better-armed cultists. The developers told PC Gamer (via games.gg) that they planned to expand the late game, which suggests they see the same thinness.
- `[analysis]` **Hunger is a leash, not a killer.** With no published drain rate and food everywhere near camp, its job is to force periodic returns and give the Cook, Farmer and Fisherman classes a reason to exist.

### Gaps
- Raid composition by night, raid size by player count, and whether raids scale with fire level: not found. The "maximum of 8" is from one wiki.
- Hunger drain rate and starvation damage: not found.
- Cat and Bat behaviour; Owl and Ram damage: not found.
- Whether the "Deer is hungry" nights are random or scheduled: sources say random.

---

## 7. Death, revive and failure

### Takeaway
Death is personal and reversible by a friend for free (bandage, medkit, late-game capsule) or by the player for Robux on the spot; only a full-party wipe ends the run, and that screen sells a 25-second chance to buy everyone back. Nothing in the run is saved; only meta progress survives.

### Cited Findings
- A dead player sees a "Dead" panel with a green Self Revive button; paying revives them where they fell. `[press]` [allthings.how, 2025-10-01](https://allthings.how/revive-in-99-nights-in-the-forest-bandages-medkits-self-revive/); Beebom 2025-09-29. List prices now: Self Revive 55, Self Revive Again 95. `[official]` developer-products API, 2026-11-17.
- Free revive: a teammate equips a Bandage or Medkit, stands by the body and holds the interact key; a Medkit returns more health. The body shows on the map, can be stored in a sack, carried to camp and revived there. The revived player's gear stays with them. `[press]` allthings.how; Beebom; itemlevel 2025-07-01 for gear.
- Bandage heals about 40 HP and Medkit about 100 `[single source]` rblxguide beginner 2026-05-20; a Bandage is crafted at the anvil from 2 Bunny Foot + 2 Wolf Pelt `[press]` Beebom.
- "Revive Friend" exists as a 95-Robux product. `[official]` API. Where its button appears (on the body, or on the dead player's screen for a teammate to buy) is not documented.
- Respawn Capsule (bench 5; 40 Scrap, 40 Wood, 1 Gem of the Forest): revives fallen players when activated with a Cultist Gem, then needs recharging. `[press]` Beebom.
- Class interactions: Medic revives 5x faster and levels by reviving; Berserker auto-revives once at low health and hunger; Undead gains a permanent in-run bonus each time a teammate revives them, and at level 3 can move for 8 seconds after death. `[press]` [Pocket Tactics classes, 2026-04-24](https://www.pockettactics.com/99-nights-in-the-forest-classes).
- **Full wipe:** a message that everyone in the party has died, a 25-second countdown, and two options: restart from day one or revive everyone (list price 230 Robux today). If nobody pays in time the game returns players to the lobby. `[press]` PC Gamer revive guide via search summary; Beebom 2025-09-29; `[official]` API for the price. The prior file adds that the screen shows a close-up of the Deer.
- Two more Robux products are named "Revolver (single life)" (40) and "Rifle (single life)" (80), and one "Starter Survival Kit" (299). `[official]` API. No guide describes where they are offered; the names suggest a weapon that lasts until the buyer's next death `(verify)`.
- **Endings:** the good ending needs night 99 survived with all four children rescued; dying before 99 or missing a child is the bad ending. `[press]` [Pocket Gamer, 2025-10-01](https://www.pocketgamer.com/roblox/99-nights-in-the-forest-endings).
- **Kept after a run:** diamonds, classes and class-level progress (tasks accumulate across runs), badges, talents, flames and offerings, furniture rewards, the "highest days" record. `[community]` rblxguide 2026-06-04 (class tasks persist); allthings.how offerings 2026-04-20 (offerings persist); prior file (no saved runs).
- Badges that turn death into a goal or a joke: First Aid (revive a teammate), Durability (99 days with no death), Humiliation (die on a bear trap), Resourcefulness (drop a dead teammate in lava). `[press]` allthings.how badges 2026-07-25.

### Inferences
- `[analysis]` **Three recovery tiers, each priced differently:** a friend's bandage (costs an item and a walk), the player's wallet (55 then 95 Robux, instant), the team's wallet at the wipe (230, 25 seconds). The free path needs another person, so co-op is the cheapest insurance. Mechanism: social obligation on the reviver, loss aversion on the payer.
- `[analysis]` **Carrying a body is the game's best social verb.** The dead player is a physical object a friend must fetch through the dark, which makes rescues stories and makes abandoning someone visible. It is also slapstick (the lava badge).
- `[analysis]` **The wipe screen is the highest-pressure sale in the game:** maximum sunk cost (the whole base), a short timer, a single button, and a social audience. The price rising from 200 to 230 suggests it converts.
- `[analysis]` **Nothing saved, something kept.** Because a run cannot be resumed, the things that do persist (class task counters ticking up, a badge popping, a diamond in a chest) are what make a failed run feel paid. Daily quests and class tasks are completable in runs that end on night 6.

### Gaps
- Late joiners and rejoining a run in progress: still anecdote only (prior file).
- What happens to a dead player's sack contents and how long a body persists: not found.
- Whether dead players can spectate or act: not found.
- Whether the countdown and layout of the wipe screen changed in 2026: the description is from 2025 press.

---

## 8. Co-op

### Takeaway
Co-op is opt-in at the matchmaking box (1-5 players), tuned to the starting head-count, and rewarded by roles that only work with other people. Classes are kits and verbs with three levels earned by cumulative tasks, and several of those tasks cannot be done alone.

### Cited Findings
- Team size 1-5, chosen at the matchmaking box; difficulty is fixed by the number who start. `[community]` Miraheze Tips And Tricks 2025-08-26; roonby 2025-06-20; 99nightsintheforest.wiki.
- The wiki's own advice by team size: solo, rush the fire to level 3-4 and a bed on day 1; duo, one on wood and one on scrap; team, assign roles at once and send a small group for the first child. It recommends playing alone or with trusted friends because leavers leave the difficulty behind. `[single source]` Miraheze Tips And Tricks.
- Things that need or reward two or more players: Teamwork badge (99 days with a team of 5, 8 diamonds); a co-op badge called Dream Team added June 2026 (requirement not found); First Aid; Supporting (kill 50 enemies near a teammate); the Support class (bonds to a partner, absorbs part of their damage, both hit harder when close, can eat for both); Medic and Undead level tasks (25 then 40 revives; 30 then 60 revives received); hard-mode activation needing every player's lever; flowers pooled in a shared team inventory. `[press]` allthings.how badges 2026-07-25; Pocket Tactics classes 2026-04-24; [allthings.how hard mode, 2026-01-27](https://allthings.how/99-nights-in-the-forest-hard-mode-and-corruption-explained/); `[single source]` rblxguide Forest Wakes Up (Dream Team); roonby (flowers).
- Kieft's description: the game is very active and very collaborative, peaks on weekends when groups push nights together, and the gathering phase leaves downtime for socialising. `[official, via press]` [games.gg summary of the PC Gamer interview, 2026-05-07](https://games.gg/news/99-nights-forest-14-million-roblox/); PC Gamer piece by Jody Macgregor, 2026-05-07, per [Wikipedia's citation](https://en.wikipedia.org/wiki/List_of_Roblox_games).

**Class system**
- Classes are bought with diamonds from a daily stock, equipped in the lobby, and have three levels. Level 1 is the kit and base perk; levels 2 and 3 unlock by class-specific tasks that count across runs; a level can be skipped for 290 or 400 Robux. `[community]` Pocket Tactics 2026-04-24; rblxguide 2026-06-04; `[official]` API for skip prices.
- A Talent adds one random perk from another class to a class the player owns: 60 diamonds for the first roll (rerolls 30 per the petition text; one press guide says 60 each), one talent per class, rated 1-5 stars by source class. Added about September 2025. `[community]` [Gamezebo talents, 2025-09-04](https://www.gamezebo.com/walkthroughs/99-nights-in-the-forest-talents/); Change.org petition text; search summary of Pro Game Guides and others.

**Selected kits, perks and level tasks** `[press]` Pocket Tactics 2026-04-24, prices cross-checked with `[single source]` bloxodes 2026-11-17

| Class | Diamonds | Kit | Level 1 | Level 2 (task) | Level 3 (task) |
|---|---|---|---|---|---|
| Camper | 10 | Flashlight | Slower hunger | Better night vision (75 food cooked, 200 logs burned) | Starts with a stew (150, 350) |
| Scavenger | 25 | none | +2 sack slots | Chests open 20% faster (450 scrap, 2.5k studs) | Bonus scrap from chests (1k scrap, 10k studs) |
| Medic | 40 | 2 bandages | Revives 5x faster | Revives restore more (25 revives) | Starts with a medkit (40 revives) |
| Base Defender | 40 | 2 defence blueprints | as kit | Upgradable defences (60 built, 80 kills) | Defences hit harder (150, 200) |
| Hunter | 40 | 2 bear traps | More meat | More pelts (120 bunnies, 120 wolves) | Extra pelt trade |
| Support | 45 | Bandage | Bonded partner | Eats for both (500 damage absorbed) | Sees partner at any distance |
| Ranger | 70 | Flashlight, revolver, 18 ammo | as kit | 10% ammo refund (10 children rescued, 200 kills) | 30 ammo (35 children) |
| Lumberjack | 70 | Good Axe | 20% bonus log | Double saplings (200 trees) | 1-2 bonus logs (500 trees) |
| Explorer | 80 | Compass, map | +2 sack, fog speed boost, larger map | Hunger tied to distance from fire | Sees chests through walls |
| Berserker | 100 | Medkit | One auto-revive | Strength on revive (50 low-HP kills) | More damage at low HP (150) |
| Blacksmith | 200 | Hammer | Crafts one bench tier ahead | Two recipes cheaper (20 bench upgrades) | Extra scrap from grinder |
| Beastmaster | 400 | Good flute, steaks | Summons wolves, 5 pets | Faster wolves (5k pet damage) | First wolf is an alpha |
| Assassin | 500 | Katana, 120 knives | +10% sprint, -15% HP | First hit crits (100 no-damage kills) | Knives in chests |
| Cyborg, Pyromaniac, Big Game Hunter, Gunslinger, Necromancer, Vampire, Woodsman, Alien Scientist | 600 | A signature weapon each (laser cannon, flamethrower, rifle, upgrading revolver, summoning staff, scythe and cloak, special axe, alien guns) | A unique rule (overheat, refuel from canisters, eat pelts for permanent stats, raise dead cultists, lifesteal at night) | Kill-count tasks of 150-250 | 350-500 |

Limited classes use event currency and leave with the event: Trick or Treater and Witch (Candy), Santa's Helper and Gifting Elf (Candy Canes), Egg Hunter and Bunny (Eggs), Ghost Ranger and Fancy Dressed (Candy), Engineer (1,000 diamonds in a 10-day window). `[single source]` bloxodes 2026-11-17; rblxguide 2026-06-04.

### Inferences
- `[analysis]` **Scaling by starting head-count punishes leavers' teammates, not leavers.** That is harsh, but it also makes a friend group that stays together the optimal way to play and makes strangers a risk. It nudges players toward the developers' stated audience: friends on a weekend. Mechanism: social commitment.
- `[analysis]` **Classes are identities, then to-do lists.** The kit gives a role in the first minute (the one with the flashlight, the one with the gun). The level tasks then give that player a private counter that ticks in every run regardless of outcome. Mechanism: mastery and progress that survives failure.
- `[analysis]` **Some classes are social contracts.** Medic, Support and Undead cannot level without other players dying or being near. Owning one is a reason to queue with others, and to be useful when you do.
- `[analysis]` **How it works without text chat** (no source addresses this; inferred from documented mechanics): the shared fire bar is a common objective readable at a glance; raids are announced to everyone by server message; a dead teammate appears on the map; roles are implied by class kits; the matchmaking box needs no words; carrying and dropping (bodies, logs, children) is communication by action; the Support class draws a beam to its partner. The design leans on shared visible state instead of talk.
- `[analysis]` **Talents are a second gacha layered on the class gacha,** priced in the same scarce currency. They deepen builds for veterans but are also the second-largest diamond sink.

### Gaps
- How strangers are matched (whether a box fills from whoever is in the lobby, any timer, any invite flow): not documented.
- Private server price and whether a private server changes anything: not found (the vip-servers API needs authentication; search returned nothing relevant).
- What exactly scales with head-count (enemy count, HP, raid frequency, fuel costs): one wiki says health and frequency; no numbers.
- Whether the class level skip and talent rules changed in 2026: the talent sources are from 2025.

---

## 9. Meta progression and return hooks

### Takeaway
Diamonds are scarce by design (about 10 from a full normal run) while the class catalogue costs about 8,600, so the return hooks are the things that drip diamonds or reset daily: the class stock, daily quests, badges, the Stronghold farm, codes and biweekly events with their own currencies and expiring classes.

### Cited Findings
**Diamond sources**
- Chests: 1 diamond as a possible roll in most chest types. Stronghold Diamond Chest: 5, repeatable about every 20 minutes or by re-running. Passing day 50: 2; day 99: 3 (hard mode 4 and 8). `[community]` Miraheze Diamonds 2025-08-26; Gamezebo 2025-08-22; rblxguide 2026-06-17.
- Badges: one-time, usually 2-15 diamonds each. Counts vary by source and date: 56 badges and 238 diamonds in one July 2026 list; 51 and 227, 67 badges, or 208 diamonds in others; a separate list of 24 badges added in 2026 totals 190 diamonds. `[press]` allthings.how 2026-07-25; `[single source]` rblxguide 2026-10-11; search summary for the other totals.
- Daily quests: three per day rolled on the lobby slot machine, one per tier; Tier 1 pays 5 diamonds, Tiers 2 and 3 pay 5 diamonds plus one random Flame; examples range from "collect 50 flowers" to "revive others 5 times" to "defeat the Cultist King"; badges at 10, 50 and 100 quests completed. First documented November 2025. `[single source]` [roonby, 2025-11-14](https://roonby.com/2025/11/14/all-daily-quests-how-to-finish-them-in-99-nights-in-the-forest/amp/); search summary of Deltia's and others.
- Codes (for example `forestwakesup26`, 15 diamonds and three Flames, June 2026; one guide counts 45 diamonds from three live codes in October 2026). `[single source]` [rocodes, 2026](https://rocodes.gg/guides/99-nights-in-the-forest-the-forest-wakes-up); blobloxpedia 2026-10-27.
- Update parties (a sandbox match an hour before an update where admins hand out diamonds; 20 in one) and Double Diamond weekends. `[single source]` Miraheze Diamonds and Random Events; Gamezebo talents 2025-09-04.
- Robux packs: 20 for 99, 100 for 400, 250 for 900, 700 for 2,500, each also sold as a gift. `[official]` developer-products API.

**Diamond sinks**
- Classes: 10 to 600 (1,000 for limited Engineer). My sum of the 39 permanent classes in the bloxodes table is 8,575 diamonds `[analysis]` from `[single source]` bloxodes 2026-11-17; the wiki's sum was 2,905 for 19 classes in August 2025 `[single source]` Miraheze Classes.
- Talents: 60 per first roll, 30 or 60 per reroll. Offerings: 10 "gems" each from the Sketchy Salesman (the guide's word; whether this means diamonds or Cultist Gems is unclear `(verify)`). `[press]` Gamezebo talents; allthings.how offerings 2026-04-20.

**Daily and scheduled hooks**
- The class stock re-rolls every 24 hours; one free reroll a day (per Pocket Tactics and rblxguide), then the paid ladder. In place since about 2025-07-25. `[community]` Pocket Tactics 2026-04-24; rblxguide 2026-06-04; Miraheze Classes.
- Daily quests refresh every 24 hours (above).
- Updates every two weeks, on Saturdays; each seasonal event brings a currency (Candy, Candy Canes, Eggs), an event shop, event-only classes that cannot be obtained afterwards, event badges that tend to pay more diamonds, and a Flame that can re-trigger the event later. `[press]` Pocket Tactics classes and update pages; Beebom flames 2026-02-22; `[single source]` search summary of Deltia's event-badges guide.
- 2026 examples: Alien's Revenge (June 27), Dino Kid and Bee Biome (July), Kids Have Jobs and Biome Refresh (August), three new classes with quest badges (September), Helping Happy (a six-part scavenger quest with a choice of one of three rewards and a furniture prize for all three badges) and the Halloween maze (October), Halloween removed 2026-11-14. `[single source]` rblxguide 2026 badges 2026-10-11; `[press]` [GosuGamers, about October 2026](https://www.gosugamers.net/entertainment/news/79290-99-nights-in-the-forest-launches-helping-happy-update-with-new-quests-and-rewards).

**Modes and unlocks**
- Biome selection and the Hardcore toggle unlock at 10 "highest days". Hard mode: corruption rises nightly, rifts spawn, up to three debuffs (no passive healing at about 25% corruption, stronger and earlier raids at about 50%, food rot at about 75%, hungry Deer); one-way once on; a one-time badge worth 10 diamonds. `[single source]` rblxguide 2026-06-17; `[press]` allthings.how hard mode 2026-01-27.
- Modifier Flames: owned consumables chosen from a Supply Crate crafted once on day 1; they force an event on day 3 (Alien, Meteor, Frog, Carnival, Valentine's, Thanksgiving) or buff the fire (Blue Flame: less drain in weather). Sources: events, event shops, daily quests, badges, codes. `[press]` Beebom 2026-02-22.
- Offerings (April 2026): nine consumables burned in the fire for a run-long effect (more coins, more red chests, apple trees, fishing or taming boosts, or a seasonal event on demand); kept between runs. `[press]` allthings.how 2026-04-20.
- Badge rewards beyond diamonds: furniture pieces and Blue Flames. `[press]` allthings.how badges.

### Inferences
- `[analysis]` **Earn rate against catalogue.** A normal full run pays 5 diamonds in milestones, 5 from one Stronghold clear and perhaps 1-3 from chests. If daily quests are live they pay up to 15 a day, more than a whole run. One-time badges total a few hundred. Against 8,575 for the permanent classes (about 30,600 Robux through the largest pack), a free player is choosing a handful of classes over months. Scarcity makes each class purchase a considered event; it is also what the petition objects to.
- `[analysis]` **The daily stock is appointment design.** The class a player wants may not be on sale today, so the cheapest way to get it is to come back tomorrow; the fastest is the reroll ladder. Mechanism: variable reward on a fixed schedule, plus fear of missing the window.
- `[analysis]` **Daily quests point players at systems they have skipped** (taming, the Cultist King, reviving), which doubles as content discovery, and the easy tier can be finished in a short failed run.
- `[analysis]` **Flames and offerings are the bridge from meta to run.** They let a veteran decide what kind of run this will be (an alien run, a fishing run) before it starts. That is authored variety, owned by the player. Mechanism: autonomy and collection.
- `[analysis]` **What a 50-hour player has that a new player lacks:** several classes, some at level 3 with stronger kits; talents; a stock of Flames and offerings; biome choice and Hardcore; badge furniture; and, above all, knowledge (safe spots, the Deer's pathing, key colours, which chest is worth a detour). None of it removes the Deer or the fire. Power is mostly a head start in minute one and a wider menu.
- `[analysis]` **Event classes that expire** are the sharpest return hook for lapsed players, and the biweekly rhythm matches the 10x update-day spikes the prior file recorded.

### Gaps
- **Are daily quests a permanent system in November 2026?** Guides from November 2025 describe it; two undated or oddly dated pages describe a "Nov 8-22" window. Not confirmed either way `(verify)`.
- Any login-streak or daily-reward system besides quests: none found.
- Lobby leaderboards, and whether "highest days" is shown to others: not found.
- The Diamond Hunter Pass (listed in the game-passes API but off sale): what it did is not documented.
- Hardcore versus Hard: rblxguide treats the lobby "Hardcore" toggle as the same corruption ruleset; whether it adds anything (for example no revives) is unconfirmed.

---

## 10. Monetization

### Takeaway
Everything sold is either recovery at a moment of failure, speed through the meta (diamonds, class rerolls, level skips), or a small convenience; nothing is required to finish a run. The products most criticised are the ones that put a Robux price on access to classes players had already earned the diamonds for.

### Cited Findings
**Full live product list** `[official]` [developer-products API](https://apis.roblox.com/developer-products/v2/universes/7326934954/developerproducts?limit=100) and [game-passes API](https://apis.roblox.com/game-passes/v1/universes/7326934954/game-passes?passView=Full&pageSize=100), read 2026-11-17 (28 products, no further page; list prices in Robux)

| Type | Product | Price | Offered when |
|---|---|---|---|
| Recovery | Self Revive | 55 | On the player's death panel |
| Recovery | Self Revive Again | 95 | Presumably a repeat death `(verify)` |
| Recovery | Revive Friend | 95 | Not documented `(verify)` |
| Recovery | Revive Everyone | 230 | Full-party wipe screen, 25 s timer |
| In-run power | Revolver (single life) | 40 | Not documented `(verify)` |
| In-run power | Rifle (single life) | 80 | Not documented `(verify)` |
| In-run power | Starter Survival Kit | 299 | Not documented `(verify)` |
| Currency | 20 / 100 / 250 / 700 Diamonds | 99 / 400 / 900 / 2,500 | Lobby currency shop |
| Currency (gift) | Gift 20 / 100 / 250 / 700 Diamonds | same | Gifting to another player |
| Meta speed | Reroll Classes 1-6 | 99, 129, 129, 250, 250, 400 | Daily class stock, after the free reroll |
| Meta speed | Skip to Level 2 / Level 3 | 290 / 400 | Class screen |
| Consumable | 3 Offerings (random) | 99 | Campfire offerings |
| Game pass | Decorator Pass | 199 | Store |
| Off sale | Diamond Hunter Pass, Ranger Class pass, Medic Class pass, three Deer Buddy products | n/a | Legacy |

- Diamond value per Robux: 0.20 (20 pack), 0.25 (100), 0.278 (250), 0.28 (700). `[analysis]` from the prices.
- Self-revive must be paid again on each later death, and Robux, not diamonds, is the only paid route. `[press]` allthings.how 2025-10-01; PC Gamer via search summary.
- **Criticism.** A Change.org petition started 2025-07-28 (89 signatures when read) asks for the stock system's removal: classes rotate daily, a paid reroll does not guarantee the wanted class, the price rises with each reroll, and cheap classes a child could afford in diamonds are effectively paywalled or delayed by days; it cites a Discord thread titled "REMOVE STOCKS" with several hundred reactions and calls the game at risk of becoming a cash grab. `[single source]` [Change.org](https://www.change.org/p/remove-the-stocks-system-in-roblox-s-99-nights-in-a-forest). RoWatcher's analysis calls stocks a paywall around core gameplay (prior file).
- Other recorded friction: the children's redesigned faces were reverted after complaints (2025) `[single source]` Miraheze Missing Children; the August 2026 Fortnite collaboration drew mixed reactions `[single source]` Wikipedia citing Vice and GameBeat.

### Inferences
- `[analysis]` **Moment-of-need products:** all four revives (failure), the reroll ladder (the class you want is not in stock today), level skips (a task counter at 30 of 200), and probably the single-life guns (just died, about to return unarmed). Each appears exactly when the player's alternative is waiting or losing.
- `[analysis]` **Escalators everywhere.** Second self-revive 95 after 55; rerolls 99 to 400. Escalating prices cap how far one player goes in one sitting while extracting more from the keenest moment. They are also the pattern most likely to draw complaints from parents.
- `[analysis]` **The petition's real target is the combination,** not the stock alone: scarce diamonds, a random daily window, and a Robux fee to re-roll the window. Any one of these alone is ordinary; together they read as charging for the chance to spend what you earned. For the Moon game's planned stock and "Lucky Reroll" this is the specific thing to avoid (a design note, not a sourced fact).
- `[analysis]` **Nothing sold shortens the 99.** There is no paid day skip, no paid fuel, no paid campfire level. Robux buys continuation and breadth, not the win. That keeps the core achievement (the badge, the clip) honest, which protects the game's social value.
- `[analysis]` Gift products exist for every diamond pack, which fits a friend-group game: the natural buyer is the friend who wants a teammate to own Medic.

### Gaps
- Private server price: not found.
- Whether any product uses Roblox's paid-random-item disclosure (offerings are random): not checked.
- Conversion or revenue figures: none public.
- Where "Starter Survival Kit" and the single-life guns are shown, and what the kit contains: no guide mentions them. They may be recent.

---

## 11. Replayability

### Takeaway
A second run differs by biome, class and events; a tenth differs by self-chosen rules. The game supplies those rules as badges, modes, Flames and class tasks, so replay is a menu of authored challenges on a mostly familiar map.

### Cited Findings
- Per-run variation: one of three secondary biomes; chest rolls; random events and weather; trader timing. `[single source]` rblxguide 2026-06-17 and sources in section 4.
- Player-chosen variation: 39+ classes with different kits and rules; one talent per class; Modifier Flames that force an event on day 3; offerings; team size 1-5; hard mode; from 10 highest days, biome choice. Sources in sections 8 and 9.
- Challenge badges that redefine the goal: Teamwork (five players), Self-Preservation (no children rescued), Vegetarian (no meat), Swiftness (under 90 minutes), Durability (no deaths), Determined I and II (250 and 500 days), the hard-mode badge. `[press]` allthings.how badges 2026-07-25; rblxguide 2026-06-17.
- Cross-run counters: class level tasks; "protect Dino Kid for 5, 25, 60 nights" and similar badges that count across runs; daily-quest milestone badges. `[single source]` rblxguide 2026 badges 2026-10-11.
- New content every two weeks. `[press]` Pocket Tactics 2026-11-15.
- Kieft: younger players expect near-weekly content while older players will return to a game they already like; the game held near the top of daily active users through a two-week update break. `[official, via press]` games.gg 2026-05-07.

### Inferences
- `[analysis]` **Run 2** is driven by knowledge: the player now knows night 1 is safe, where the flashlight tower is, and that the raid drops a gem. The same map feels faster, and the multiplier makes that literally true. Mechanism: mastery.
- `[analysis]` **Run 10** is driven by a private goal: level this class, finish this badge, try the Snow biome, go for speed. The 99 itself is no longer the point. The badge list works as a challenge catalogue that players and YouTubers copy.
- `[analysis]` **Variety is bought cheaply.** One biome slot with three options, plus events that can be forced, gives the feel of a different run without procedural generation. For a small team this is the efficient pattern: a fixed core, one swappable region, and toggles.
- `[analysis]` **Class tasks make even bad runs count,** which lowers the cost of starting another.

### Gaps
- How many players actually replay, and how often: no public retention data.
- Whether map layout itself differs between runs (see section 4).

---

## 12. Memorable and shareable moments

### Takeaway
The design produces four kinds of clip: the chase, the rescue, the slapstick death, and the self-imposed challenge. Several are encouraged directly by badges and by developer-run events.

### Cited Findings
- Challenge videos exist in the "no campfire, solo" format; one title pairs it with a wheel that adds a new restriction every 10 days. I saw only titles and a search summary, not the videos. `[single source]` [video digest page, title only](https://recapio.com/digest/surviving-99-nights-in-the-forest-without-a-campfire-solo-by-firefrogsstudios).
- Badges that script a funny or dramatic moment: Humiliation (die on a bear trap), Resourcefulness (drop a dead teammate in lava), Volcanology (put 150 cultists in lava), Escape Artist's Quest (be chased by 7 alpha wolves at once), Woodsman's Quest (40 trees in 30 seconds). `[press]` allthings.how badges 2026-07-25; `[single source]` rblxguide 2026 badges.
- The Deer gets stuck in doorways and runs in place; standing on a ladder or rooftop edge defeats it; the game answers by sending wolves. `[community]` Roblox Den 2026-05-19; Miraheze Tips And Tricks.
- Bodies can be picked up, stored in a sack and carried. `[press]` allthings.how 2025-10-01.
- The night-2 cutscenes, the raid drums and cutscene, the Ram's arrival cutscene and the day-99 ending (with the run time on screen) are fixed, recognisable set pieces. `[community]` sources in sections 1, 2 and 6.
- Update Parties: a pre-update sandbox match with admins spawning diamonds and an admin-only Mega Cultist. `[single source]` Miraheze Diamonds; 99nightsintheforest.wiki Cultists; the practice is `[official]` per the staff spotlight (prior file).
- The run time displayed at day 99 and the Swiftness badge support speedrun framing. `[single source]` Miraheze Days.
- Kieft links the game to "friendslop" and calls that his favourite recent genre while noting the name is a little derogatory. `[official, via press]` games.gg 2026-05-07.
- Outside the game: a film in development at 20th Century Studios (writer Josh Cooley; producers Sam Raimi and Rob Tapert, reported 2026-09-17) and a Fortnite collaboration (August 2026). `[single source]` Wikipedia citing The Hollywood Reporter, Vice.

### Inferences
- `[analysis]` **The chase is a ready-made thumbnail:** a tall two-legged deer, red eyes, a flashlight beam, a ring of firelight. It is frightening in a way a parent will allow, and it resolves in seconds.
- `[analysis]` **The rescue is a story with a hero.** "I carried you back through the dark" is a sentence children repeat to each other. The design creates it by making the body an object and the bandage a tool someone else must hold.
- `[analysis]` **Slapstick is rewarded, not just tolerated.** A badge for dying on your own bear trap tells players the developers are laughing with them. Without voice chat, the comedy is physical: bodies in lava, a monster jammed in a door.
- `[analysis]` **Constraint challenges are free content.** A title with a number in it invites "X days without Y". The badge list seeds the format and the day-99 timer scores it.
- `[analysis]` **Mastery exploits are social currency.** Knowing the ladder spot or the door trick is something to show a friend, which is the knowledge-as-progression loop the prior file noted in DOORS.

### Gaps
- No video transcript, view count or creator statement was readable; the claim that these formats are common rests on titles and search summaries.
- Whether the game has any built-in sharing, photo or replay feature: none found.

---

## Source list (most used)

Official
- Roblox games API, universe 7326934954 — https://games.roblox.com/v1/games?universeIds=7326934954 — read 2026-11-17 (83,194 playing; 30.57 B visits; 10.3 M favourites; created 2025-03-04; updated 2026-11-14; lobby maxPlayers 25)
- Roblox developer-products API — https://apis.roblox.com/developer-products/v2/universes/7326934954/developerproducts?limit=100 — read 2026-11-17
- Roblox game-passes API — https://apis.roblox.com/game-passes/v1/universes/7326934954/game-passes?passView=Full&pageSize=100 — read 2026-11-17
- Kieft interview as summarised by games.gg — https://games.gg/news/99-nights-forest-14-million-roblox/ — 2026-05-07 (the PC Gamer original, Jody Macgregor, 2026-05-07, was not readable)
- DevForum Creator Spotlight — https://devforum.roblox.com/t/creator-spotlight-the-story-behind-99-nights-in-the-forest/4036940 — 2025-10-31 (body not readable today; cited through the prior file)

Wikis
- Miraheze mirror: Tips And Tricks, Tutorial, Classes, Diamonds, Missing Children, Update Log (2025-08-26); Days (2026-01-31); Campfire (2026-07-25); Hunger (2026-07-31); The Deer (2026-08-06) — https://99nightsintheforestroblox.miraheze.org/wiki/
- 99nightsintheforest.wiki: home, Cultists and The Deer (2026-10-13) — https://99nightsintheforest.wiki/

Press and guides
- Pocket Tactics: classes (2026-04-24), update tracker (2026-11-15)
- Beebom: crafting (2025-09-29), revive (2025-09-29), modifier flames (2026-02-22)
- allthings.how: badges (2026-07-25), hard mode (2026-01-27), revive (2025-10-01), offerings (2026-04-20)
- Gamezebo: cultists (2025-07-31), diamonds (2025-08-22), talents (2025-09-04)
- PCGamesN Ram guide (2025-09-24); Pocket Gamer endings (2025-10-01); GosuGamers Helping Happy (about October 2026); Roblox Den Deer guide (2026-05-19)
- rblxguide: beginner (2026-05-20), chests (2026-05-18), map (2026-04-28), campfire (2026-05-04), classes (2026-06-04), class levels (2026-11-02), biome and hardcore (2026-06-17), 2026 badges (2026-10-11), taming (2026-11-02)
- bloxodes class wiki (2026-11-17); findingdulcinea mobs (2025-10-21); roonby beginner (2025-06-20) and daily quests (2025-11-14); itemlevel (2025-07-01); blobloxpedia (2026-10-27); obbydesk (2026-10-10); Pixel Twelve (2026-09-10)
- Change.org petition (started 2025-07-28)

Could not be read: Fandom wiki (402), PC Gamer article bodies (titles only), GamesRadar crafting (title only), Destructoid, theclick.gg, ExitLag, Pro Game Guides (403), Sportskeeda (405), any YouTube transcript.
