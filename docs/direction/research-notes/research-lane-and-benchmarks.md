# The "survive N days" co-op lane on Roblox, and launch benchmarks (November 2026)

Research notes, read date 2026-11-17 (2026-11-18 UTC for the last API reads). Agent: Claude.

**How to read this file**

- Tags: `[official]` Roblox docs, staff posts, newsroom, or Roblox's own public APIs (live player counts, visits, votes, created and updated dates). `[tracker]` Rolimon's, RoWatcher and similar third-party estimates (peaks, average playtime). `[press]`. `[practitioner]` analytics vendors, blogs, developers. `[single source]` one unconfirmed source. `[inference]` my reasoning from the cited facts.
- Every live number is one snapshot on a Tuesday. Concurrent counts move by 2x within a day and by 10x on update days.
- Most pages were read through a summarizing fetch tool. Anything marked (verify) was seen only in a search summary or could not be opened.
- Like ratios not shown by a tracker are computed from the official vote counts: up / (up + down).
- Prior notes in `~/roblox-kb/` (files 05, 06, 07, 08) are not repeated here. What changed since they were written is listed under "Corrections to prior notes" at the end.

## 1. Which "survive N days/nights" games are live and meaningful, and is the lane growing, saturated or declining?

### Takeaway
The lane is past its peak and crowded with dead name-clones, but it is not closed: the leader still idles at about 80–160K a day with update spikes above 1.4M, and two new entries with a new fantasy (a prison dig, a river raft) reached 17–19K concurrent within five weeks of launch in October–November 2026. Every game in the lane, including the hits, now sits at roughly 1–16% of its own peak.

### Cited Findings

**Live state of the lane (all read 2026-11-17).** Playing, visits, created, updated and votes are `[official]` from the [Roblox games API](https://games.roblox.com/v1/games?universeIds=7326934954,9167377564,8212026736,10717199977,10767201377,10148749921,9168386959) and [votes API](https://games.roblox.com/v1/games/votes?universeIds=7326934954,9167377564,8212026736,10717199977,10767201377,10148749921,9168386959). Peaks and average playtime are `[tracker]` from the linked page.

| Game (developer) | Created | Playing now | All-time peak | Visits | Likes | Avg playtime | What it changed versus 99 Nights |
|---|---|---|---|---|---|---|---|
| 99 Nights in the Forest (Grandma's Favourite Games) | place 2025-03-04 | 82,980 | 14,153,173 on 2025-10-04; 30-day peak 1,879,220; 7-day peak 1,425,362; 24-hour peak 158,964 ([Rolimon's](https://www.rolimons.com/game/79546208627805)) | 30.57 B | 90.5% | 19.3 min | The template |
| Dead Rails (RCM Games) | Jan 2025 | 15,981 | 1,476,198 on 2025-04-19; 30-day peak 64,206 ([Rolimon's](https://www.rolimons.com/game/116495829188952)) | 6.66 B | 92.5% | 17.9 min | The predecessor: moving base, distance goal |
| 100 Days at Sea (Stranded Devs) | 2025-11-14 | 13,010 | 81,186 on 2026-07-16; 30-day peak 41,644 ([Rolimon's](https://www.rolimons.com/game/70411440483149)) | 441.8 M | 97.0% | 19.3 min | Ocean, raft base, harpoon gathering, islands; description says it is inspired by 99 Nights. Updated 2026-11-13 |
| Survive the Apocalypse (Rubicon South) | 2025-11-04 | 5,065 | 199,077 on 2026-05-09; 30-day peak 29,976 ([Rolimon's](https://www.rolimons.com/game/90148635862803)) | 288.3 M | 94.1% | 27.3 min | Zombie city: loot, build defenses, escape. Adjacent, not a day-counter title |
| Animal Hospital (Anomaly) (Animal Anomaly) | 2026-05-10 | 10,105 | 0.98–1.3 M in July 2026 (trackers disagree; see prior notes 07) | 2.53 B | 92.8% | not read | Shift-based job with hidden threats |
| Raft 101 Survival (The Experimental Games) | 2025-09-07 | 1,215 | not read | 281.4 M | 89.0% | not read | Raft and 101 days; description cites 99 Nights and Dead Rails |
| 99 Nights in the Arctic (Uncle Devs) | 2025-07-20 | 202 | 13.2 K (Rotrends, per prior notes) | 48.8 M | 96.4% | not read | Arctic re-skin. **Last updated 2026-06-24** |
| 99 Nights in the Bunker (99 Bunker Games) | 2025-07-29 | 182 | not read | 79.0 M | 81.0% | not read | Bunker, supermarket looting, keep a generator running |
| 50 Days on a Raft (Ocean Survival) | 2025-09-30 | 52 | not read | 71.3 M | 89.9% | not read | Raft. Last updated 2026-08-05 |
| 30 Days in the Sky (Waymark Games) | 2025-12-23 | 25 | not read | 33.1 M | 88.9% | not read | Sky setting, random events |
| 100 Waves Later (banjo boiler room) | 2025-11-14 | 45 | not read | 60.2 M | 98.3% | not read | Wave-based zombie co-op with build rolls |

Second table source: [Roblox games API, second batch](https://games.roblox.com/v1/games?universeIds=10769941703,10770526777,9098570654,10578398333,10247797619,10696894951,8662243497,10346710435,9407559314,8840856120,8294794009,10685096236) and the Roblox search API vote counts ([query "100 days"](https://apis.roblox.com/search-api/omni-search?searchQuery=100+days&pageToken=&sessionId=1&pageType=all)).

**2026 entries (launched May–October 2026).**

| Game (developer) | Created | Playing now | Peak | Visits | Likes | Loop |
|---|---|---|---|---|---|---|
| 13 Days to Escape [ALPHA] (RoDark Studios) | 2026-10-09 | 18,566 | 47,348 about 2026-11-15 ([Rolimon's](https://www.rolimons.com/game/134117451433332)); another tracker shows 36 K on 2026-11-08 ([RoWatcher](https://rowatcher.com/games/10769941703/13-days-to-escape-alpha), via search summary) | 28.5 M | 81.5% | Prison jobs by day, dig out at night, avoid guards and roll call. Avg playtime 12.5 min |
| 100 Miles Down the River (goin with the flow) | 2026-10-12 | 17,360 | 21 K in November 2026 ([RoWatcher](https://rowatcher.com/games/10770526777)) | 1.32 M | 91.8% | Build a raft with friends, drift to mile 100, stay in the light to evade a storm hunter |
| Survive Deep in the Woods (Simple and Fiya Games) | 2026-08-13 | 1,549 | not read | 55.4 M | 90.5% | Chop trees and defend a base until morning while a beast hunts; 60-player servers |
| Survive 7 Days In Desert (Christos Studios) | 2026-07-27 | 665 | not read | 24.3 M | 92.1% | Short seven-day run: camp, purify water, wait for rescue |
| 100 Days on Chunk (Freshly Cooked Games) | 2026-08-15 | 576 | 12,061 on 2026-10-04; 30-day peak 5,083; 7-day peak 2,765 ([Rolimon's](https://www.rolimons.com/game/121780816998126)) | 27.0 M | 84.9% | One floating chunk above a void; craft new chunks, nights, raids, bosses to day 100. Avg playtime 14.6 min. Updated 2026-11-14 |
| Survive 7 Days In Arctic [Alpha] (10K Steps) | 2026-05-30 | 420 | not read | 79.3 M | 75.1% | Shelter, fire, fishing until rescue on day 7. Last updated 2026-09-22 |
| 100 Days On One Block | 2026-08-12 | 147 | not read | 7.9 M | 86.5% | Destructible-block base, nightly dangers |
| Survive 100 Days As King (2 Weeks of Survival) | 2026-09-20 | 26 | about 3 K on 2026-10-18 ([RoWatcher](https://rowatcher.com/games/10767201377/survive-100-days-as-king/dying)) | 1.45 M | 87.8% | Start as a king with two guards; recruit, defend nightly attacks, raid rivals |
| 100 Days in the Sky (SurvivalMbGames) | 2026-06-17 | 22 | not read | 7.6 M | 88.3% | Sky islands, rescue three developers over 100 days |

- A Roblox search for "99 nights" returns 40 games; 28 of them have fewer than 50 players, 7 have 50–999, and only 5 have 1,000 or more (99 Nights itself, 100 Days at Sea, Survive Overnight in a Mega Store, Mrbeast Island Escape, Raft 101). `[official]` [Roblox search API, query "99 nights"](https://apis.roblox.com/search-api/omni-search?searchQuery=99+nights&pageToken=&sessionId=1&pageType=all), read 2026-11-17.
- RoWatcher's Survival genre page tracks about 19,000 survival games. In its top 20 by current players, the day-counter lane holds four places: 99 Nights (#2, 83 K), 13 Days to Escape (#11, 19 K), 100 Miles Down the River (#13, 17 K) and 100 Days at Sea (#16, 13 K). `[tracker]` [RoWatcher Survival genre](https://rowatcher.com/genres/Survival), read 2026-11-17.
- 99 Nights' place was created on 2025-03-04. `[official]` (games API). Its 7-day peak of 1.43 M fell three days before the read, the same day the API shows its last update (2026-11-14), against a 24-hour peak of 159 K. `[tracker]` + `[official]`
- Roblox still promotes the wider horror-survival space: its platform-wide Halloween event, The Hollow (2026-10-22 to 2026-11-02), featured nine "well-known horror games" including 99 Nights in the Forest and Animal Hospital. 99 Nights was the only day-counter title in it. `[official]` [Roblox newsroom, 2026-10-21](https://about.roblox.com/newsroom/2026/10/the-hollow-halloween-survival-event). One tracker put the event hub's peak at 449 K. `[tracker]` `[single source]` (via search summary; verify)
- Developer view on decay: in May 2026, 99 Nights' designer told PC Gamer the game had not collapsed when updates paused, and credited its depth and a slightly older audience. `[press]` [PC Gamer, 2026-05-07](https://www.pcgamer.com/games/survival-crafting/with-a-peak-player-count-of-14-2-million-99-nights-in-the-forest-has-an-audience-other-multiplayer-games-would-kill-for-to-find-these-behemoth-playerbases-you-need-to-be-on-a-platform-like-roblox/) (via search summary)
- Trend-fatigue analysis: none found from Naavik, Deconstructor of Fun, GamesIndustry.biz or GameDeveloper. What exists is YouTube opinion ("is 99 Nights dying") and a fan-forum thread. `[single source]` each, low quality: [fan forum](https://99-nights-in-the-forest.fandom.com/f/p/4400000000000077101).

### Inferences
- **Declining from peak, not dead.** Share of all-time peak at the read: 99 Nights 0.6% (1.1% at its daily peak), Dead Rails 1.1%, Animal Hospital about 1%, Survive the Apocalypse 2.5%, 100 Days on Chunk 4.8% six weeks after its peak, 100 Days at Sea 16%. The normal outcome in this lane is a spike followed by a floor of a few percent of peak. `[inference]` from the tables.
- **Saturated for re-skins, open for a new fantasy.** Name-clones ("99 Nights in the X") are almost all under 250 players. The two October 2026 entries that broke 17 K changed the fantasy and the verb (dig out of prison; drift a raft and stay in the light) and kept only the counted goal in the title. `[inference]`
- **The title pattern is shifting** from "99 Nights/100 Days in a place" to a counted goal of any kind (13 days, 100 miles, 7 days). Short counts (7 and 13 days) are now common, which fits the short-session evidence in prior notes. `[inference]`
- **Update days are the business.** 99 Nights' update-day peak is about 9x its ordinary daily peak. `[inference]` from Rolimon's 7-day and 24-hour peaks.
- Four of five all-time peaks whose dates are known fell on a weekend (2025-04-19 Sat, 2025-10-04 Sat, 2026-05-09 Sat, 2026-10-04 Sun; the exception is 2026-07-16, a summer Thursday), which matches Roblox's statement that Home traffic peaks on Saturdays. `[inference]`

### Gaps
- No peak or playtime read for about half the table (Rolimon's returned 404 for several place IDs).
- No genre-level analysis of fatigue from a credible analyst. The "declining" read rests on tracker snapshots.
- Tracker disagreement persists: 13 Days to Escape peak is 47 K (Rolimon's) or 36 K (RoWatcher); Animal Hospital's peak is 0.98–1.3 M.
- The platform-wide picture (DAU down year over year in Q3 2026, per prior notes 05) was not re-checked; some of the decline is the platform lapping 2025.

## 2. Are there already space, Moon, Mars or sci-fi entries in this lane?

### Takeaway
Yes, at least eight, five of them launched between August and October 2026, and none has broken out: the largest live one, "Survive 99 Nights in Space", has about 510 players, 644 K visits and a 78.5% like ratio. Two tiny entries already use the Moon game's exact verbs (mining, oxygen, aliens, crew rescue), so the setting is not unclaimed, but nobody has made it work at scale.

### Cited Findings

All rows `[official]` from the [Roblox games API](https://games.roblox.com/v1/games?universeIds=10662078999,10766401219,10768380526,10769501304,10747538154,7368186615,9509229800,10204853658,8751492147), a [second call](https://games.roblox.com/v1/games?universeIds=10658752474,8073202528,4016462170), and the [votes API](https://games.roblox.com/v1/games/votes?universeIds=10658752474,8073202528,4016462170), read 2026-11-17. Found through Roblox's own search ([query "moon survival"](https://apis.roblox.com/search-api/omni-search?searchQuery=moon+survival&pageToken=&sessionId=1&pageType=all), [query "space survival days"](https://apis.roblox.com/search-api/omni-search?searchQuery=space+survival+days&pageToken=&sessionId=1&pageType=all)) and a web search.

| Game (developer) | Created | Playing | Visits | Likes (votes) | Loop, per its description | Reception |
|---|---|---|---|---|---|---|
| **Survive 99 Nights in Space** (GoobinGames) | 2026-08-09 | 512 | 644,368 | 78.5% (492 / 135) | 100-day run on an alien planet: craft, build defenses, fight aliens and UFOs, rescue four kids, rovers, meteor showers. Solo or teams, 50-player servers | Largest live space entry. Peak about 1 K in November 2026, labelled "active and growing" ([RoWatcher](https://rowatcher.com/games/10662078999), `[tracker]`). A direct re-skin: four kids to rescue, as in 99 Nights |
| 100 Days on Planet X (Gentle Blox) | 2026-09-14 | 19 | 124,989 | 90.9% (512 / 51) | Keep a campfire lit against nightly threats, build, craft, explore ruins to day 100 | Faded |
| [MARS] Survive 7 Days On The Moon (Hebridan) | 2026-09-27 | 2–4 | 175,188 | 85.1% (336 / 59) | Mine moon rocks and build a shelter until the rocket arrives | Faded |
| Survive 7 Days on Mars (BlackSwan Hunters) | 2026-10-05 | 0 | 76,949 | 95.1% (679 / 35) | **Mine rare ore, manage oxygen, upgrade gear, fight aliens**, repair the rocket and escape | Liked by the few who played; no traction |
| Survive Space (UnderTheBridgeGames) | 2026-08-21 | 6 | 169,164 | 86.8% (550 / 84) | Crashed ship: gather, build a base, survive hostile nights, repair the ship | Faded |
| **Lunar Escape** (HIRSTSTUDIOS, a user account) | 2026-08-08 | 0 | 54,500 | 46.2% (18 / 21) | **Stranded on the Moon with a crew: mine fuel and ore**, scavenge ship parts, **rescue baby aliens from caves**, droids and jetpacks, survive an alien hunt, launch together. 12-player servers | Disliked and empty. Last updated 2026-10-04 |
| To Space - If You Dare (Don't OOF Studios) | 2025-07-05 | 0 | 327,106 | 47.6% (129 / 142) | Alpha, up to 8-player co-op with roles: launch, cross deep space, land on the Moon, mine, return | Disliked. Last updated 2026-07-03 |
| EXODUS, Early Access (Callisto Gaming) | 2022-10-14 | 0 | 265,855 | 80.7% (689 / 165) | Crash-landed crew on an alien world: bases, **power and oxygen networks**, alien hordes and bosses, PvP modes | Long-running niche project; still updated (2026-11-15) |
| Dead Space [UPD PART2] (JadeSeal) | 2025-03-12 | 16 | 11.87 M | 97.6% (67,258 / 1,642) | Dead Rails in space: travel through alien-occupied stations toward a rocket; description cites Dead Rails and R.E.P.O. | Best-received sci-fi entry. Peak 2,708 on 2025-05-18 ([Rolimon's](https://www.rolimons.com/game/132115307692804), `[tracker]`) |
| Starship Survival (Zweistein Studios) | 2026-05-22 | 1 | 1.12 M | 59.0% (147 / 102) | Keep a starship repaired, fueled and defended through harder stages | Faded |

- Other Moon-named traffic is a different trend. A Roblox search for "moon survival" is led by "The Moon Wakes Up" (238 playing, 120.3 M visits, 78.0%, created 2025-09-19) and its roleplay variants, then "Clean the Moon!" (2,904 playing, 94.8%) and "Steal the Moon!" (660 playing). "Survive 99 Nights in Space" ranks 13th for that query and 4th for "99 nights". `[official]` (search API, read 2026-11-17)
- "The Space Simulator" (245 playing, 339 K upvotes) is an exploration and mining sandbox, not a survival run. `[official]` (search API)
- A student project, "Hold On, Mars!", is described as a first-person co-op Mars-base survival game on Roblox built for a 2026 NASA Space Apps hackathon. `[single source]` [GitHub](https://github.com/yahohulia/NasaSpaceApps) (via search summary; verify)
- Web searches for "99 Nights in Space", "100 Days in Space", "99 Nights on Mars" and similar titles returned no press coverage, guide or tracker article about any space entry. `[inference]` from null results, 2026-11-17.

### Inferences
- **The space setting alone has not carried anyone.** Ten entries, a combined live audience of under 600 players. Either the audience is not searching for it, or nobody has shipped a good one. The like ratios (46–59% for three of them, 78.5% for the biggest) point to execution: the two games with strong ratios (Dead Space 97.6%, Survive 7 Days on Mars 95.1%) are a Dead Rails variant and a seven-day game with almost no reach. `[inference]`
- **Mining plus oxygen plus aliens plus crew rescue is not a unique pitch on paper.** Lunar Escape and Survive 7 Days on Mars describe the same verbs. Uniqueness has to come from how those verbs feel in the first minutes, not from the description. `[inference]`
- **Search competition for "moon" is from other trends** (the "Moon woke up" disaster games, "Clean the Moon", "Steal the Moon"), so a Moon title will share its search results with unrelated games. Roblox says search is semantic and mismatched metadata ranks lower (prior notes 06), so the description should say "survive", "co-op" and the day goal in plain words. `[inference]`
- A space re-skin of 99 Nights that is growing slowly right now ("Survive 99 Nights in Space", +95 players in 24 hours per RoWatcher) is the nearest direct competitor to watch. `[inference]`

### Gaps
- The search API returns 40 results per query and the list has more pages; small entries beyond those pages are not counted.
- No peak history for most space entries (no Rolimon's page), so "faded" is judged from visits versus current players.
- Player reception beyond like ratios (comments, videos) was not found for any space entry.
- Queries were kept generic on purpose; an exact-title search for the project's own name was not run.

## 3. What separated the follow-ups that held players from those that faded? Any post-mortems?

### Takeaway
The follow-ups with a floor above 10 K share three things: a like ratio of roughly 92% or higher, a core verb the leader does not have, and an update within the last week. A high like ratio without continued updates did not hold (Arctic), and weekly updates with a ratio under 85% did not hold either (Chunk). No follow-up developer has published a post-mortem.

### Cited Findings
- **Held:** 100 Days at Sea, 97.0% likes, raft and harpoon, updated 2026-11-13, 13 K playing a year after launch and 81 K at its July 2026 peak. `[official]` + `[tracker]` (sources in section 1)
- **High rating, no updates, faded:** 99 Nights in the Arctic, 96.4% likes, last updated 2026-06-24, 202 playing. 50 Days on a Raft, 89.9%, last updated 2026-08-05, 52 playing. `[official]` (games API)
- **Updates, lower rating, faded:** 100 Days on Chunk, 84.9% likes, updated 2026-11-14, peaked at 12,061 on 2026-10-04 and stands at 576 six weeks later. `[official]` + `[tracker]`
- **Low rating, faded:** Survive 7 Days In Arctic, 75.1% likes, 79.3 M visits, 420 playing, last updated 2026-09-22. `[official]`
- **Strong follow-up, still decayed:** Survive the Apocalypse, 94.1% likes and the longest average playtime read (27.3 min), peaked at 199 K in May 2026 and has 5 K now. `[official]` + `[tracker]`
- **Too early to call:** 13 Days to Escape has only 81.5% likes but 18.6 K players five weeks in; RoWatcher says it is too new to call a trend. `[tracker]` [RoWatcher](https://rowatcher.com/games/10769941703/13-days-to-escape-alpha/dying) (via search summary)
- **Update lift:** one tracker reports 13 Days to Escape's average players rising from 15.4 K to 28.5 K in the 48 hours after its 2026-11-13 update. `[tracker]` `[single source]` [bloxodes](https://bloxodes.com/stats/games/13-days-to-escape-10769941703) (via search summary; verify)
- **Average playtime, Rolimon's measure:** holders 99 Nights 19.3 min, 100 Days at Sea 19.3, Dead Rails 17.9, Survive the Apocalypse 27.3; faders 100 Days on Chunk 14.6; new and unsettled 13 Days to Escape 12.5. `[tracker]` (Rolimon's pages in section 1)
- **Depth of run:** a fan wiki for 100 Days at Sea reports badge completion of 39.9% for surviving 10 days and 1.1% for day 100. The same page claims a first-week peak of 1 million, which Rolimon's all-time peak of 81,186 contradicts, so treat the page as unverified. `[single source]` [fan wiki](https://100daysatsea-wiki.pages.dev/news/launch-recap/) (via search summary)
- **Post-mortems:** none found from Stranded Devs, Uncle Devs, Freshly Cooked Games or any other follow-up developer. The only first-party accounts in the lane remain Roblox's staff spotlight on 99 Nights and the PC Gamer interview (prior notes 07).

### Inferences
- Rank order of what mattered, from this sample: (1) a new core verb or fantasy, (2) like ratio above about 92%, (3) updates that keep coming, (4) session depth near 18–19 minutes on Rolimon's measure. Setting alone and launch timing alone did not separate winners from losers: Arctic launched early with a good rating and still faded. `[inference]`
- An 85% like ratio is a warning line in this lane: every entry at or below it that is more than two months old has under 600 players. The young audience downvotes quickly; fix what causes dislikes before spending on reach. `[inference]`
- Like ratio is also a survivor's statistic: games people leave early collect few votes at all. Read it together with visits. `[inference]`

### Gaps
- No developer-side data (retention, funnel, spend) for any follow-up.
- Update cadence was read only as "date of last update", not as a history.
- Launch timing could not be tested properly: launch-week traffic is not available for most entries.

## 4. Launch mechanics in 2026: how new games get their first players, and what it costs

### Takeaway
A new game starts with age-checked 16+ players only, needs just a very small number of plays from any source before Home starts testing it, and is re-tested daily with no penalty for a weak start. Published cost figures are thin: Roblox's own cost-per-play averages are over a year old, and the only developer figure found for buying Highly Engaged Players is one anecdote of about $300 per game for less than half of the old 500 threshold.

### Cited Findings
- Home's retrieval stage needs only a very low minimum number of plays from any source; ranking then tests the game with a small set of users. New games do not wait 28 days: first-session signals count immediately, then Day 1, Day 2–7 and Day 8–28. The algorithm re-tests a game daily and does not hold a weak start against it. `[official]` [Discovery FAQ](https://create.roblox.com/docs/discovery-faq), read 2026-11-17 (page undated).
- Engagement, retention and spend from ad-acquired users are excluded from Home ranking signals, and Roblox states ads do not down-rank a game. `[official]` (same page). A developer bug report disputes this (prior notes 06).
- Ads Manager has three objectives: Plays, Earnings (Limited) and **Qualify for Kids and Select**. The third targets age-checked Highly Engaged Players whose sessions count toward the threshold, typically costs more per play because that audience is smaller, should have its own budget, and stops automatically when the goal is reached. If there is no progress after 3–5 days, Roblox says to improve onboarding first. Roblox also says many games reach the threshold organically. `[official]` [Ads Manager docs](https://create.roblox.com/docs/production/promotion/ads-manager), read 2026-11-17.
- Bidding is automatic; the doc states no minimum budget beyond 1 ad credit, no Robux-to-credit rate and no cost-per-play figure. A first-time card user is charged $5 at submission. Plays and earnings are attributed for up to 30 days and can take 48 hours to appear. `[official]` (same page)
- Developer cost anecdote: one poster in the Kids and Select launch thread said about $300 of ads on each of two games left both under halfway to the then-current threshold of 500. `[single source]` [DevForum thread, mid-2026](https://devforum.roblox.com/t/roblox-kids-and-select-global-launch-upcoming-updates-to-eligibility-ads-manager-and-expedited-review/4685717) (via search summary; verify)
- A creator replying to the September 2026 publishing post reported being stuck at 135 Highly Engaged Players. `[single source]` [DevForum, 2026-09-11 thread](https://devforum.roblox.com/t/making-publishing-easier-our-vision-and-whats-coming/4865780)
- Since 2026-10-12, age-checked creators aged 9 and up can invite up to 10 friends or group members as early testers, a one-question path publishes to 16+ audiences, and the Highly Engaged Player count updates hourly. `[official]` [A Simpler Path to Publish, Plus Invite Early Testers, 2026-10-12](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524)
- Home traffic is seasonal: weekly peak on Saturday, plus summer and holiday patterns. `[official]` (Discovery FAQ)
- Creator coverage: Roblox's Halloween event had named creators (KreekCraft and others) livestreaming from inside it. `[official]` (newsroom post in section 1). No 2026 account with numbers was found for a lane game's first players coming from creator videos, cross-promotion or a paid creator deal.
- Roblox's own older cost figures (about $0.007–0.011 per play in August 2025; "under $0.01" at RDC 2025; median +14% incremental sessions across 21 campaigns, October 2026) are in prior notes 06 and were not re-read.

### Inferences
- That anecdote implies more than about $1.20 per Highly Engaged Player (under 250 players for $300). If it holds, buying the whole current threshold of 250 would cost several hundred dollars, and the promised 100 a little over $100. This rests on one unverified forum post. `[inference]`
- The practical launch sequence in this lane is: 16+ phase as a forced soft launch, fix first-session bounce and dislikes there, clear the threshold (organically, by the dedicated ad objective, or by the refundable 50,000 Robux review), then time the first big update for a Saturday once under-16s can see the game. `[inference]`
- Launching a young-skewing co-op game during the 16+ phase means first impressions, votes and Home signals come from an older audience than the eventual one. Expect the like ratio and session shape to shift when the gate opens. `[inference]`

### Gaps
- No current official cost-per-play number and no official cost for the Qualify objective.
- No lane developer has published how their first players arrived.
- Whether sponsored tiles, creator videos or Home did the work for 13 Days to Escape and 100 Miles Down the River is unknown.

## 5. Roblox's own published benchmarks: what does Roblox say is "good"?

### Takeaway
Roblox publishes no fixed target for D1, D7, D30, session time, play-through rate or payer conversion, and no genre-specific figures. Its only yardstick is the per-game benchmark band in Creator Analytics, available from 100 daily users, and it says the band is for comparison only and does not feed recommendations.

### Cited Findings
- With 100 or more daily active users a game can compare itself against similar games; benchmarks update daily and cover D1, D7 and D30 retention, average session time, payer conversion rate and ARPPU. Roblox does not use them as a direct signal in discovery. Average session time is total play time divided by the number of sessions each day. `[official]` [Analytics docs](https://create.roblox.com/docs/production/analytics), read 2026-11-17 (page undated).
- The comparison set can be switched between "similar experiences" (games your players also play) and "genre", and retention can be broken down by acquisition source. Staff state that benchmarks do not affect recommendation impressions. The post gives no numbers for "good". `[official]` [DevForum staff post, 2025-10-16](https://devforum.roblox.com/t/analytics-view-retention-by-acquisition-source-and-select-your-benchmark-set/4010157)
- The band is described as the 50th–90th percentile for per-user metrics in the original announcement. `[official]` [DevForum, 2023-03-06](https://devforum.roblox.com/t/analytics-similar-experience-benchmarks-broader-access/2210285) (via search summary; old). The current docs page does not state the percentile range or how many games are in a set.
- The Retention doc defines D1, D7 and D30 by a new user's first play date and gives levers, not targets: D1 is core loop, first-time experience and performance, with players reaching the fun ideally in 5 minutes or less; D7 is progression; D30 is regular content (small updates every 2–4 weeks, larger ones every 2–3 months) and social mechanics. `[official]` [Retention docs](https://create.roblox.com/docs/production/analytics/retention), read 2026-11-17.
- Roblox's June 2026 discovery post explains the move to a 28-day view and the split of the old qualified play-through signal, and gives no thresholds, percentages or named case studies. `[official]` [Roblox newsroom, John Ciancutti, 2026-06-15](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)
- Experiments gained two new metric sets on 2026-11-12, Custom and Rewarded Video Ads. `[official]` [Weekly Recap, 2026-11-13](https://devforum.roblox.com/t/4989855) (recap line only; the post itself was not read; verify)

### Inferences
- "Good" in Roblox's own terms is relative: at or above the 50th percentile of your band is the floor, the 90th is the stretch. For a survival run game, switch the benchmark set to "genre" as well as "similar experiences" and record both. `[inference]`
- Because the band needs 100 daily users, the first days of the 16+ phase will have no benchmark at all; the funnel and first-play bounce buckets are the usable early measures. `[inference]`

### Gaps
- No official number for a good play-through rate or payer conversion rate; the dashboard shows them per game only.
- A Roblox conference session titled "Science of Game Discovery", said in a search summary to include a 99 Nights in the Forest case study and to be on YouTube, could not be located or dated. It may contain the only official lane-specific numbers. (verify)
- RDC 2025 and 2026 talks were not found to contain published retention percentiles.

## 6. What Roblox says Home recommendations reward in 2026

### Takeaway
The live doc lists eight signals in two tiers, measured only on players who arrived organically from Recommended for You, across Day 1, Day 2–7 and Day 8–28. The older names (qualified play-through rate, 7-day play days, 7-day intentional co-play days, D1 and D7 retention) no longer appear as such.

### Cited Findings
- **Most important:** play through rate (share of Recommended for You impressions that become a play); first play bounce rate (leaving after a short first session, reported for under 60 seconds and 61–180 seconds; higher is worse); play days per user (unique days played, in Day 1, Day 2–7 and Day 8–28 segments); playtime per user (capped at 60 minutes per user, per game, per day). `[official]` [Discovery docs](https://create.roblox.com/docs/discovery), read 2026-11-17 (page undated).
- **Important:** intentional co-play days per user (days a player comes back to play with friends, counting joins, invites and private servers); qualified play sessions per user; spend days per user; Robux spent per user. `[official]` (same page)
- Only users who joined organically from the Recommended for You sort count in ranking; engagement from users first acquired through ads, curation, friends, search or social media is not counted at that stage. `[official]` (same page)
- Benchmarks and genre are not ranking factors; the system narrows to roughly 100 games on a user's Home page; impressions move with your updates, algorithm changes, total Home traffic and competitors' performance; a strong Day 8–28 signal is unlikely if Day 1 and Day 2–7 are weak. `[official]` [Discovery FAQ](https://create.roblox.com/docs/discovery-faq), read 2026-11-17.
- The 7-day view became a 28-day view and the single qualified play-through signal was split into play-through, session quality and spend measures. `[official]` [Roblox newsroom, 2026-06-15](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)

### Inferences
- Mapping old names to new: qualified play-through rate became play through rate plus first play bounce plus qualified play sessions; 7-day play days became play days per user in three windows; D1 and D7 retention are not signals themselves, play days per user is the retention measure; session time became capped playtime per user; monetization became spend days and Robux spent per user. `[inference]`
- For a run-based co-op game the two signals the design most directly controls are first play bounce (the lobby, queue and opening all sit inside the first 180 seconds) and intentional co-play days (party invites, rejoining friends, private servers). `[inference]`

### Gaps
- Roblox does not publish weights. The tier boundary in the doc was read through a summarizer and the page layout is flat; confirm it in the dashboard, which shows each signal with its importance.
- Neither discovery page mentions Kids, Select or the 16+ phase, so how ranking treats a game during evaluation is undocumented.

## 7. Third-party and practitioner retention figures for hit games in this genre

### Takeaway
There is no defensible survival-genre retention benchmark. The best available yardstick is GameAnalytics' cross-genre sample of large Roblox games; genre tables from promotion vendors are unsourced and run two to three times higher, and no D1 or D7 figure has been published for 99 Nights, Dead Rails or any follow-up.

### Cited Findings
- GameAnalytics 2026 Roblox report (updated 2026-09-01; 500+ titles with at least 1 M monthly users; August 2025 to July 2026), re-read today and unchanged from prior notes 05: D1 median 10.3%, about 12.9% at p75 and 15.9% at p90, 22.2% at p99; D7 median 1.6%, 9.1% at p99; D30 median 0.5%, 4.7% at p99. Per-game average session: median 9.8 min, p75 12.0, p90 14.7, p95 16.6, p99 21.1. `[practitioner]` [GameAnalytics](https://www.gameanalytics.com/reports/2026-roblox-report). Source quality: good sample, but measured through its own SDK and not split by genre.
- New from the same report: 3.80% of tracked players paid anything; revenue per paying user per game is $0.70 at the median, $1.25 at p75 and $2.33 at p90; sessions per player per day per game are 1.56 at the median and 3.22 at p90. The report calls a game between p50 and p75 above average, and warns that circulated "20% good, 40% excellent" D1 charts come from small samples of promoted games. `[practitioner]` (same source)
- Promotion vendor table (BLOXG, updated March 2026, "850+ promoted games", no period or method given): Horror D1 22%, D7 8%, D30 2.8%; Adventure 27%, 10%, 3.8%; no Survival row. The vendor sells promotion. `[practitioner]` `[single source]`, low quality: [BLOXG](https://bloxg.com/statistics/roblox-retention-benchmarks)
- RoWatcher's genre article gives ranges for obby, roleplay, tycoon and shooter with no data source, date or byline, and nothing for survival, horror or co-op. `[practitioner]` `[single source]`, low quality: [RoWatcher](https://rowatcher.com/news/retention-benchmarks-by-roblox-genre-what-good-actually-looks-like)
- Session depth for lane hits, Rolimon's average playtime, read 2026-11-17: 99 Nights 19.27 min, 100 Days at Sea 19.25, Dead Rails 17.85, Survive the Apocalypse 27.33, 100 Days on Chunk 14.60, 13 Days to Escape 12.53. `[tracker]` (pages linked in section 1). Method unpublished; the 99 Nights figure was 16.3 a week earlier per prior notes, so the measure moves with update weeks.
- Run completion, 100 Days at Sea fan wiki: 39.9% reach day 10, 1.1% finish day 100. `[single source]`, unverified (see section 3).

### Inferences
- A defensible target set for a new entry, stated as ranges and not mixed across tools: in GameAnalytics terms, D1 above 10% is median for large games and 13–16% is the upper band; D7 above 1.6% is median. In Creator Hub terms, use the game's own band. On Rolimon's measure, lane holders sit at about 18–19 minutes average playtime and faders at 12–15. `[inference]`
- Lane hits appear to run about twice the cross-genre median session length (roughly 18–19 minutes on Rolimon's against GameAnalytics' 9.8-minute median). The two measures are not the same metric, so this is direction only. `[inference]`
- Ignore the vendor genre tables for goal-setting. `[inference]`

### Gaps
- No published D1, D7 or D30 for any game in this lane, from developers or analysts.
- No survival-genre split in any credible dataset.
- Rolimon's does not document how average playtime is computed.

## 8. Audience gating in 2026: threshold, window, paid review, creator requirements

### Takeaway
As of 2026-11-17 the live docs still require 250 plays by highly engaged age-checked users in a 60-day window before under-16s can see a new game. The cut to 100 has been promised twice by staff for November 2026 and no announcement that it has shipped was found. Plan against 250 and read the live number in Audience > Reach.

### Cited Findings
- The live Kids and Select doc states the entry bar as "250 unique plays by highly engaged age-checked users within a 60-day window." `[official]` [Kids and Select docs](https://create.roblox.com/docs/production/publishing/kids-and-select), read 2026-11-17 (page undated).
- During the trial phase the game is available only to age-checked users 16 and older. `[official]` (same page)
- A highly engaged player must meet account-tenure, playtime-in-your-game and platform-spend requirements; spend means a minimum purchase anywhere on Roblox in the last 60 days, not in your game. `[official]` (same page)
- Expedited Review is a one-time, refundable 50,000 Robux per game. `[official]` (same page). It was cut from 100,000 on 2026-09-11. `[official]` [Making Publishing Easier, 2026-09-11](https://devforum.roblox.com/t/making-publishing-easier-our-vision-and-whats-coming/4865780)
- Creator requirements for Kids (5–8) and Select (9–15): age-checked and verified account (facial age estimation under 18, government ID at 18+), 2-Step Verification, and either a one-time refundable per-game publishing fee or a Roblox Plus or Premium subscription at least two consecutive months old; the fee is refunded automatically 90 days after the game becomes eligible. Ratings: Minimal or Mild for Kids, up to Moderate for Select. For 16+ only: an account in good standing at least 2 days old with an age check. `[official]` (Kids and Select docs)
- Promise 1: the 2026-09-11 staff post's release table lists the threshold dropping from 250 to 100 with the date "November 2026". The post has not been edited since. `[official]` (Making Publishing Easier, link above)
- Promise 2: the 2026-10-12 staff post says the threshold comes down from 250 to 100 "next month". It gives no day. `[official]` [A Simpler Path to Publish, 2026-10-12](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524)
- No confirmation: the DevForum Announcements category shows no topic about the threshold between 2026-10-29 and 2026-11-13, and neither weekly recap for November mentions it; on 2026-11-07 a creator was still asking for it. `[official]` [Announcements listing](https://devforum.roblox.com/c/updates/announcements/36), [Weekly Recap Nov 2–6](https://devforum.roblox.com/t/4979364), [Weekly Recap Nov 9–13](https://devforum.roblox.com/t/4989855), read 2026-11-17.
- History: entry bar 500 to 250 on 2026-08-19; maintenance bar 100 to 25 on 2026-07-16. `[official]` [Highly Engaged Player Threshold Drops to 250](https://devforum.roblox.com/t/highly-engaged-player-threshold-drops-to-250/4820164) (via search summary). The live doc read today does not state the maintenance number.
- New rule on the horizon: from 2027-01-26, Kids and Select games need a completed IARC questionnaire to stay playable in Australia; Roblox reviewers will pre-fill it for existing and eligible new games and the creator reviews and accepts. `[official]` [Weekly Recap, 2026-11-13](https://devforum.roblox.com/t/4989855), summarizing [Introducing IARC Age Ratings in Australia, 2026-11-10](https://devforum.roblox.com/t/introducing-iarc-age-ratings-in-australia/4985897) (the post itself was not read)
- Ads Manager's objective for this gate is now named "Qualify for Kids and Select" and stops automatically at the goal. `[official]` (section 4)

### Inferences
- **Settled for planning: 250, 60-day window, today.** If 100 ships before the end of November the plan only gets easier. `[inference]`
- The window is a moving 60 days, so a slow trickle of qualifying players can expire before the total is reached; a concentrated push is safer than a long thin one. `[inference]`

### Gaps
- The change could have shipped silently on 16–17 November without a post; only the Audience > Reach page of a real game can confirm the live number.
- The publishing fee amount is not on the page read today (1,000 Robux per prior notes 08).
- Prior notes say the free six-month Plus grant to established creators ends about 2026-11-19. Not re-checked; if the account relies on it, the Plus-or-fee requirement applies to the next publish after that date.
- Whether an expedited review or the threshold route is faster for a game with combat was not found in any source.

## 9. Roblox's guidance on first-time experience and onboarding funnels, and the documented AnalyticsService funnel features

### Takeaway
Official guidance is unchanged from prior notes: reach the fun in five minutes or less, keep the tutorial short, and watch the under-60-second and 61–180-second bounce buckets. What is new this month is Journeys, a branching funnel announced on 2026-11-03 with published limits.

### Cited Findings
- Avoid a complex or time-consuming first-time experience; players should reach the fun ideally in 5 minutes or less; monitor crash rates, frame rates and errors with each update because performance is a D1 lever. `[official]` [Retention docs](https://create.roblox.com/docs/production/analytics/retention), read 2026-11-17.
- First play bounce is reported in two buckets, under 60 seconds and 61–180 seconds, and is one of the four most important Home signals. `[official]` [Discovery docs](https://create.roblox.com/docs/discovery), read 2026-11-17.
- The Qualify for Kids and Select ad guidance says that if a campaign shows no progress after 3–5 days, improve onboarding and the first-time experience before spending more. `[official]` [Ads Manager docs](https://create.roblox.com/docs/production/promotion/ads-manager)
- Journeys (Creator Analytics > Journeys): stages with alternative nodes, shown as a Sankey chart of every path and drop-off; logged with `AnalyticsService:LogJourneyEvent(player, journeyName, nodeName)`, with the stage taken from the published configuration; up to 10 stages and 10 nodes per stage; up to three custom fields per event; progress tracked for up to 90 days; a session ID separates repeat attempts; configurable through Open Cloud and the Studio MCP. Staff name onboarding with a choice (picking a class or starter pet) as a good fit. `[official]` [Analytics: Understand Complex Player Funnels With Journeys, 2026-11-03](https://devforum.roblox.com/t/analytics-understand-complex-player-funnels-with-journeys/4973876)
- The onboarding funnel, recurring funnel, economy and custom event APIs and their limits are as recorded in prior notes 06 (not re-fetched today).
- Roblox's design docs on onboarding and onboarding techniques were not re-fetched today; prior notes 05 read them on 2026-11-10.

### Inferences
- Class choice in the lobby is a branch, so it fits a Journey better than a linear funnel step; the linear onboarding funnel should stay for the path from lobby load to first survived day. `[inference]`
- With an average session near 12–19 minutes in this lane and a five-minute guideline to reach the fun, a lobby plus queue plus opening cinematic has to fit well inside the first three minutes to stay out of both bounce buckets. `[inference]`

### Gaps
- No official numeric target for onboarding funnel completion.
- No lane developer has published an onboarding funnel.

## Corrections to prior notes

Each row: file, old statement, new fact, source. Checked 2026-11-17.

| File | Old statement | New fact | Source |
|---|---|---|---|
| INDEX (item 1 and conflicts), 05 TL;DR, 06 TL;DR and 1.3, 08 TL;DR and section 1 | Threshold is 250 per docs; RDC said 100 "this November"; no confirming post found | **Still 250 within a 60-day window in the live doc on 2026-11-17.** A newer staff post (2026-10-12) repeated the cut to 100 for "next month". No post confirming it shipped as of the 2026-11-13 weekly recap. Treat 250 as current; 100 as promised, unconfirmed | [Kids and Select docs](https://create.roblox.com/docs/production/publishing/kids-and-select); [A Simpler Path to Publish, 2026-10-12](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524); [Weekly Recap 2026-11-13](https://devforum.roblox.com/t/4989855) |
| 06 section 1.3 and 1.6, recommendations 1 and 13; 08 section 1 and T-1 week checklist | Ads Manager objective is called "Engagement" | It is now named **"Qualify for Kids and Select"**. The objectives are Plays, Earnings (Limited), Qualify for Kids and Select | [Ads Manager docs](https://create.roblox.com/docs/production/promotion/ads-manager), read 2026-11-17 |
| 08 section 1 | The Engagement objective "does not auto-pause" | The campaign **stops automatically** once it reaches the goal; a new campaign with another objective is needed afterwards | Same |
| 07 section 3 table | 100 Days at Sea: RoWatcher peak 81 K, "other pages say 30–38 K peak", about 12 K now, "still growing eight months after launch" | Rolimon's and RoWatcher now agree: peak **81,186 on 2026-07-16**. The 30–38 K figures were stale snapshots. Now 13,010 playing, 30-day peak 41,644, 441.8 M visits, 97.0%. It is holding a floor at about 16% of peak, not growing | [Rolimon's](https://www.rolimons.com/game/70411440483149); [Roblox games API](https://games.roblox.com/v1/games?universeIds=9167377564) |
| 07 section 3 | The fan wiki's "1 million concurrent" claim is implausible | Confirmed false against the 81,186 all-time peak | Same |
| 07 TL;DR and section 1 | 99 Nights average playtime 16.3 minutes; 7-day peak 1.04 M; 30-day peak 2.14 M | **19.27 minutes** on 2026-11-17; 7-day peak 1,425,362; 30-day peak 1,879,220; 82,980 playing; 24-hour peak 158,964. Quote playtime as a range (about 16–19 minutes) | [Rolimon's](https://www.rolimons.com/game/79546208627805) |
| 07 section 1 and Open questions | 99 Nights launch date disputed (staff: June 2025; press and trackers: March 2025) | The official API shows the place was **created 2025-03-04**. Sources saying "released March 2025" are reading the creation date; staff's "built from March, launched June" is consistent with it | [Roblox games API](https://games.roblox.com/v1/games?universeIds=7326934954) (`[official]` for the date, `[inference]` for the reconciliation) |
| 07 section 3 table | 99 Nights in the Arctic: about 280–370 now | **202** playing; **last updated 2026-06-24**, so it has had no update for about five months | [Roblox games API](https://games.roblox.com/v1/games?universeIds=8212026736) |
| 07 section 3 table | 99 Nights in the Bunker grouped with negligible clones at "about 550 concurrent" | It was a mid-size clone: **79.0 M visits**, 123 K favorites, 81.0% likes; now about 182 playing, still updated (2026-11-15) | [Roblox games API](https://games.roblox.com/v1/games?universeIds=8294794009) |
| 07 section 2 | Dead Rails peak "about 1.4–1.5 M" (trackers disagree), "now tens of thousands" | Rolimon's: peak **1,476,198 on 2025-04-19**; now 15,981; 30-day peak 64,206; average playtime 17.85 min; 6.66 B visits | [Rolimon's](https://www.rolimons.com/game/116495829188952) |
| 07 section 3 and TL;DR | The clone table lists no space entries and no late-2026 entries; oxygen, low gravity and mining are presented as the Moon game's distinct equivalents | At least ten space or sci-fi entries exist (section 2 above), two with mining plus oxygen or crew-rescue loops; and two October 2026 entries (13 Days to Escape, 100 Miles Down the River) are now the lane's largest newcomers | Section 2 and section 1 sources |
| 08 section 5 | Device Simulator and Network Simulator: "Neither simulates memory or GPU" | Since 2026-11-06 a **Performance Simulator** inside the Device Simulator simulates graphics quality level and device memory (not CPU or GPU speed); memory simulation works only in playtests, on the client, with streaming enabled. Real-device testing is still needed | [DevForum staff post, 2026-11-06](https://devforum.roblox.com/t/test-graphics-and-memory-on-lower-end-devices-with-the-performance-simulator/4979313) |
| 08 section 2 and Open questions | IARC transition "not confirmed live" | Announced 2026-11-10: from **2027-01-26** Kids and Select games need a completed IARC questionnaire to stay playable in Australia; reviewers pre-fill it | [Weekly Recap 2026-11-13](https://devforum.roblox.com/t/4989855) |
| 08 section 1 | Early testers: up to 10 friends of similar age | Since 2026-10-12: age-checked creators aged 9+ can invite up to 10 **friends or group members**; testers must be of similar age or Trusted Friends | [A Simpler Path to Publish, 2026-10-12](https://devforum.roblox.com/t/a-simpler-path-to-publish-plus-invite-early-testers/4930524) |
| 06 section 2.2 | Journeys listed by API signature only | Announced as a dashboard feature on 2026-11-03 with limits: 10 stages, 10 nodes per stage, three custom fields per event, 90-day tracking; the stage comes from the published configuration | [DevForum staff post, 2026-11-03](https://devforum.roblox.com/t/analytics-understand-complex-player-funnels-with-journeys/4973876) |
| 06 section 2.1 | Benchmarks shown "against at least 50 behaviorally similar games... as a 50th–90th percentile band" | The live analytics page confirms 100+ DAU and daily refresh but states neither the 50-game minimum nor the percentile range; both come from older DevForum posts. Mark them (verify) | [Analytics docs](https://create.roblox.com/docs/production/analytics), read 2026-11-17 |
| 06 section 2.3 | Experiments: up to 3 custom metrics from custom, economy and funnel events | A 2026-11-12 post adds Custom and Rewarded Video Ads metric sets (recap line only; details not read) | [Weekly Recap 2026-11-13](https://devforum.roblox.com/t/4989855) (verify) |

**Re-checked and unchanged:** the eight Home signals and their two tiers (06 section 1.2); the 28-day view and QPTR split; ad-acquired users excluded from ranking; Expedited Review at 50,000 Robux; the 60-day window; trial phase limited to age-checked 16+; the GameAnalytics medians and percentiles (05 section 3); the retention doc's five-minute guidance; Animal Hospital at about 10 K playing.

**Not re-checked:** DevEx and Creator Rewards figures, onboarding design docs, the publishing fee amount, the Plus grant end date, Roblox's 2025 cost-per-play figures.
