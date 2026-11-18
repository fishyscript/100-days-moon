# Session-log audit (2026-10-17 to 2026-11-15)

**Sources.** `L123` = `docs/session-log.md:123` (5,167 lines, about 144 entries, all read). PLAN = `docs/PHASE_1_PLAN.md`; GATE = `docs/FOUNDATION_GATE.md`; QA = `docs/qa/2026-10-17-qa-test.md`; REL = `docs/qa/2026-11-05-release-list.md`. "git" = read-only git queries run on 2026-11-17. My own conclusions are marked **INFERENCE**. Counts in sections 3, 5 and 10 are my tallies.

## 0. Original scope

- PLAN: a gray-box co-op run with mining, a sack, generator fuel, oxygen, hunger, five astronauts, SwordAlien raids and day 100 (PLAN:13-24). Out of scope: final raid art, cinematic arrivals, more enemy types, crafting, classes, shops, monetization (PLAN:26-28). Changes to ownership, death, spectating, parties or shared items need two Studio clients (PLAN:705-706).
- GATE: a published test-universe pass is "required before this gate can be signed off" (GATE:183-190). None is claimed (GATE:276-279).
- INFERENCE: the log starts after the big scope growth. By 10-17 the game has classes, crafting, bracelets and an opening of corpse fuel, coal, grinder and fabricator (QA:40-41; L156; L736-739). 153 earlier Codex sessions sit outside the log (L37).

## 1. Chronology of design changes

1. **10-12/13.** Paid QA test produces a 39-issue backlog that drives the 10-17/18 work (QA:3-13; L67-69).
2. **10-17.** Touch hold-to-mine, close-range melee fallback, clearer opening copy (L78-81, L127-132). Source: QA testers; the owner confirmed both (L153-154).
3. **10-17.** Level-1 enemy shield damage x0.35 (L146-149). Evidence: the owner's measured solo run, where three aliens drained 38.6% fuel in 8 s and the player died 13 s later (L117-120).
4. **10-18.** Pickup refusals say why; refined-material notices; oxygen-upgrade hint (L177-188). QA issues, built overnight under "blanket approval" (L195-196).
5. **10-18.** The artist's new HUD replaces the old one (about 3,000 lines deleted), with touch action buttons, a custom Jump and a new results screen (L257-270, L309-316, L341-345, L403-408). Owner request. The damage flash was deleted with it and missed for a week (L1558-1561).
6. **10-19.** Hunger 600 to 900 s and sprint drain x3 to x2 (L543-544). Crosshair becomes an aim ring with item tag and info card; notifications queue (L545-559). Owner request; no data cited.
7. **10-19.** New loading screen; first-contact copy "Fight Off the Aliens!"; New Day and raid-intro banners with agent-chosen copy (L604-614, L801-825).
8. **10-19.** Organic Processor and carbon removed, with no food replacement (L682-684). Owner playtest notes.
9. **10-19/20.** Tutorial arrow, coal counter, guidance no longer paused by notices, first-contact raid marker removed (L727-745, L1135-1146, L1310). Owner: "still says pick up loose pieces after the third" (L1113-1114).
10. **10-20.** StudioDebugHook: SkipOpening, JumpToDay, StartRaid (L936-949). Reason: the Studio MCP can't hold a click while walking (L921-926). From here agent "playtests" are hook-driven.
11. **10-20.** Fabricator menu replaces the hologram crafting UI; new generator MK1-5, fabricator and grinder models (L988-993, L1176-1190, L1237-1241). The owner rejected three reference directions (L1185-1187).
12. **10-21.** Supply caches replace loose expedition loot; V4 POI art; a Brute alien replaces one Sword per late wave (L1405-1426, L1473-1477). Specs were "written and approved by the agent" while the owner slept (L1401-1404).
13. **10-24/25.** Aliens remade (Scythe, Brute, Lancer), with walks redone after owner comments (L1519-1536, L1553-1557, L1602-1614). A red screen-edge damage warning returns after the owner noticed damage no longer showed (L1558-1561).
14. **10-25/26.** Raid arrival: a landing effect replaces RaidDropFX, UFO carriers go, and every raid opens with an 8.6 s landing cinematic (L1683-1692, L1726-1737, L1751-1760). Shield-collapse effect and sound (L1792-1800, L1948-1956). Owner requests.
15. **10-26 to 11-05.** Polish pass: 45 sounds, effect pools, ambience, mood lighting, Performance Mode on by default on touch devices (L1989-2008, L2789-2822). Two sound reviews remove `rescue_chime`, `player_hurt` and voice alerts (L2969-2985, L3004-3024).
16. **10-30 to 11-05.** Run intro cutscene on every run, skippable: 26 s, then 33.4 s, then 63.9 s (L2085-2090, L2133-2136, L2715-2733). The owner disliked revision 1: block crew, "too fast", an ending that "made no sense" (L2715-2717).
17. **11-02.** Always-on enemy health bars from a Discord suggestion (L2280-2283, L2294-2296); doubled and extended to ores on 11-05 (L3403-3408, L3416-3424).
18. **11-02/03.** Items & Aliens Index: 32 saved entries and a lobby screen (L2321-2326, L2354-2369). Discord suggestion; the owner took the recommendation on all 19 questions (L2323-2324).
19. **11-05.** Dark visor for everyone (L2895-2897); misty-moonlight lighting (L2918-2931).
20. **11-05, release list.** Day clock (L3120-3128); Energy Rifle 20 to 25 damage at half the charge cost (L3207-3214); fuelling allowed mid-raid and fuel x1.5 (L3272-3275); hold to attack (L3308-3316); Oxygen Low notice at 30% (L3336-3337); wave gap 6 to 2 s (L3360-3362); drop food on touch (L3382-3384); infinite mode in queue zones 5-6 (L3458-3471). Source: the owner's list (REL:3-6). The feel of each is unverified (L3227-3228, L3293, L3371).
21. **11-05.** First recorded publish. Live play exposed a Studio-only intro, a 4.3 s loader gap, a hidden cursor and slow map generation (L3513-3515, L3525-3551, L3573-3593).
22. **11-06.** Ore fuel x2.5 on top of x1.5; a coal chunk goes 22.5 to 56.25 (L3633-3636). Owner: "progression right now feels too slow" (L3628-3629).
23. **11-07.** Bracelet fuel drops feed the generator directly; released items fall without a pause (L3674-3685, L3837-3856). Owner bug reports.
24. **11-07/08.** Lobby layer: HUD buttons and invite, leaderboards, shop, gifting, daily quests, a 7-day reward track with the exclusive Pioneer class, settings (L3767-3778, L3886-3895, L3975-3987, L4126-4142, L4160-4167, L4210-4226, L4365-4370).
25. **11-08.** Gentler early raids: Scouts (day 3) and Probes (day 7). Two players get 4, 4, 6, 6, then 8 from day 11; it was 8 from day 3 (L4408-4410). Fabricator auto-exit and a carry snap-back fix (L4399-4414). Source: owner feedback "after playing a similar game with a new player" (L4390-4397).
26. **11-08 to 11-14.** Tutorial overhaul: one yellow guidance colour, arrows, ground trail, 3-word step cards (L4536-4547); six Day 1 lessons, quiet from the third run (L4606-4610); a goal ladder to Day 100 (L4666-4674).
27. **11-14.** Astronauts 5 to 7, placed 1/2/4 by generator level, with a tutorial rescue lesson; a "RAID IN m:ss" clock and 30 s callout (L4748-4776; PLAN:104). Mobile Jump fixed (L4703-4706).
28. **11-14.** Three Discord bugs fixed: multiplayer pickaxe drop at First Contact, carry snap-back at the fabricator, banner over notices on mobile (L4811-4832).
29. **11-15.** Generator health separate from fuel; a fixed 48-stud air bubble; no defence dome; Life Support Critical for 60 s, then loss; a repair prompt; raids pause the day (L4872-4898). Craftable Repair Hammer (L4943-4954). Source: a Discord member's post. The owner was asleep: "go with your recommendations" (L4862-4865).
30. **11-15.** Fabricator menu v3 (level tabs, card grid, colour icons), white Rescue prompt, colour hotbar icons (L5072-5101, L5140-5146).

## 2. Human play evidence

| When | Who, device | Length and depth | Learned |
|---|---|---|---|
| 10-12/13 | 11 paid testers, 30-minute sessions (QA:11-13). At least five phones (INFERENCE from QA:87); two PC (QA:56) | Build unknown, attachments lost (QA:14-17). Deepest references: "repetition by Day 20", "crafting after level 3" (QA:93-94) | First raid too hard, controls, mobile UI, no premise, one phone froze about 10 s (QA:62-89) |
| 10-17 | Owner, solo, Studio phone emulator | One run; dead in the first recurring raid at 280.8 s, about Day 3 (L112-120; QA:62) | Shield-hit fuel drain |
| 10-17 | Owner, second playtest | Not recorded; raid numbers lost (L153-155) | Hold-to-mine and melee work; "shield held" is unmeasured (QA:69) |
| 10-19, 10-25 | Owner | Not recorded; opening and tutorial aliens (L682-683, L727, L1553-1554, L1602) | Arrow, coal counter, animation, missing damage flash |
| 10-31 to 11-05 | Owner; once in "multiplayer" | Cutscene viewings (L2240, L2715, L2879-2880) | Pacing, visors |
| 11-05 | Owner on a live server | Start of a run (L3513, L3525-3531) | Intro, loader, cursor |
| 11-06/07 | Owner | Not recorded (L3628-3629, L3674-3675, L3837-3838) | Fuel too slow; generator drop; item pause |
| 11-08 | Owner with "a new player" | Not recorded; "the second raid already has more than 6 aliens" (L4390-4397) | Tutorial, early raids, crewmate visors |
| 11-14 | Owner and Discord members, mobile and multiplayer | Opening minutes (L4701, L4811-4828) | Jump broken on mobile; pickaxe; banner |

What the log adds up to:

- **Past day 10:** no human session is recorded. Every day-20, 95, 100 or 119 check is an agent using `JumpToDay` or fast mode (L967, L1505-1506, L3480-3481, L3507-3508). Only QA's parked "repetition by Day 20" suggests a tester got there (QA:93).
- **Real phone:** no session by the owner or an agent is recorded. Phone evidence comes from QA testers and Discord reports. The owner used Studio's emulator (L112, L1210-1214). "Touch can't be driven from Studio's tools" (L3397).
- **Two or more people:** QA mentions solo and large crews (QA:72); the owner's "multiplayer" on 11-05; the owner with a new player on 11-08; Discord on 11-14. No agent ran a two-client Studio test; every mention is a to-do (L1392, L2126, L3077, L4147, L4443, L4851).
- No owner session after 10-17 records a length, a day reached or a device. The owner's shop test ("I can handle testing", L3972-3973) has no recorded result.

## 3. Testing-debt register

Counts are log items with a check the log never closes.

- **Real phone or touch, about 60.** HUD "phone and tablet sizes for everything" (L291-292); held Jump on a device (L396-397, L4736); touch hold for knife and rifle (L3326); drop food (L3397); fabricator touch (L1215, L5128); coal steps (L768, L1171); tutorial Parts 1-3 with a visible screen (L4599, L4637, L4686); raid clock and rescue lesson (L4803); generator health bar (L4928); lobby screens (L3801, L4253, L4356, L4386); run intro (L2127, L3109).
- **Tablet, about 22.** Nearly always paired with phone (L331, L3147, L3200, L3445, L4567).
- **Gamepad, about 5.** Fabricator (L1215, L1334, L5128); R2 hold (L3326); goal-pill reveal binding (L4689).
- **Two or more clients, about 20.** Crewmates HUD (L293); cache opening and late joins (L1392); intro skip, late join, rejoin (L2126); spectate (L3200); gifting (L4147); two-player raid size and coal carry (L4491-4493); pickaxe fix (L4851); generator health (L4924).
- **Long runs and late days, about 14.** The 1/2/4-player raid-pacing measurement was never scheduled (L197-198, L246). Fuel buffs "across a full run" (L3293, L3668-3669); wave-gap feel (L3371); quests and the Pioneer "in a real run" (L4177, L4253); third-run quiet guidance (L4618, L4688); goal idle time and raid callout at 120 s days (L4691, L4806-4807); generator critical numbers (L4927-4936).
- **Enemy types and raid tiers, about 8.** Brute damage, pathing, corpse carry and "raid balance with Brutes" (L1468-1472, L1546-1547); Lancer bolt origin (L1547); rifle and Brute raids against generator health (L4924); other fronts and slopes (L1782).
- **Performance, about 8.** Phone frame time with POI art (L1469, L1510); landing and cinematic on a phone (L1719, L1784); six or more health bars (L2314); the low-end phone freeze (QA:87); map generation target (L3621).
- **Published teleports and DataStores, about 10.** Settings persistence (L294); live return teleport (L459); teleport-screen quit (L2066); infinite-mode teleport (L3489); leaderboard writes (L3916-3917); the profile-mask deploy hazard (L4614); old servers dropping gift fields (L4149-4150); the whole GATE list (GATE:183-190).
- **Purchases, about 8.** No test purchase of any product or pass (L4054-4055, L4077-4078); gifting unplayed with ids at 0 (L4143); pass effects in a run (L4000); Starter Pack then rejoin (L4309); placeholder `ShopCodes` (L4001).
- **Audio, about 13.** The polish pass was "not heard by the human" (L2831-2832), then partly reviewed (L2969-3024). Intro volumes (L2701-2702, L3110); first-collapse lag of 0.13-0.17 s (L1981-1985); first-contact `MOTION_PING` and `ALIEN_SCREECH` blank (L2709, L4483); raid theme outliving Cleared (L4741); ElevenLabs licence for commercial use, music and voice (L1923-1924, L2147, L2788).
- **Visuals not captured, about 11.** Aliens and POIs on a rendering client (L1508, L1545); the landing at full speed (L1716-1718); generator panel in the world (L890-895); index look (L2582, L2653); visor (L4453); tutorial motion (L4594-4596); health-bar fade (L4923).

Closed later: day 1 to 2 (L970-971); startup stall (L2113-2116); re-entrancy warnings (L2049-2050); v3 menu on screen (L5157-5161).

## 4. Performance evidence

- **No frame rate, memory or server heartbeat figure appears in the log, for any device.** "Frame times were normal" carries no number (L1977, L2263).
- The only real-device note: one QA phone froze about 10 s on round entry and four were smooth (QA:87). It was never profiled.
- Map generation, Studio desktop: "Playable took 16.7 s" (L3534); 13.3-14.4 s after caching; another seed 10.61 s; the 10 s target is missed (L3592-3593, L3621). 402k height samples over 133k points (L3576-3577).
- Loader to first intro frame: 4.3 s, then 0.02 s (L3537-3538, L3559-3560).
- Client startup stalled in three of four Studio sessions (L1876-1881). The cause was a font-measure call (L2113-2116), removed in v3 (L5086). A 10 s wait that disabled generator ambience after a 16.7 s map was fixed (L3709-3711, L3723-3729).
- Budgets: RaidLanding about 384 particles (L1647-1648); ShieldCollapse about 516 (L1799); motes 40 a second, 10 in Performance Mode (L2933-2934); shuttle 11,946 triangles (L2200-2201). Global living-enemy cap 12 (PLAN:227-228).
- Studio's own HTTP stall hit 47 and 58 minutes after launch and spoils test sessions (L2159-2160, L2257-2260, L3913-3915, L4117-4118).

## 5. Areas reworked three or more times

- **Tutorial and opening guidance, 11 passes:** 10-17 (L78), 10-19 (L725), 10-20 twice (L1133, L1308), 11-08 four times (L4529, L4574, L4602, L4623), 11-14 three times (L4660, L4694, L4743). V1, V2 and V3 came before the log (GATE:227-279).
- **Run intro cutscene, about 17 entries and two full revisions:** L2083-L2276, L2666-L2788, L2849, L3039-L3116, L3498-L3570, L4405-4407.
- **Fabricator menu, 8 passes and 4 looks:** 10-20 (L1173 with a Figma redo at L1186-1190, L1235, L1315), 11-08 (L4399), 11-14 (L4710), 11-15 twice (L5070, L5131).
- **Raid presentation, 8:** L799, L1284, L1637, L1681, L1724, L1749, L3155, L4771.
- **Raid rules, 7:** L146, L1476, L3272, L3360, L3465-3466, L4408, L4886-4891.
- **Generator and fuel rules, 6, five of them between 11-05 and 11-15:** L146, L3272-3274, L3633, L3680, L4872-4881, L4943.
- **HUD, 12 or more:** L255, L307, L339, L401, L540, L580, L601, L3118, L3401, L3642, L4827, L5140. Notification size changed three times in one day (L545, L588, L615).
- **Alien art and animation, 5 in 5 days:** L1421, L1481, L1517, L1551, L1600.
- **Loading screen, 5:** L604, L772, L2731, L3544, L3637.
- **Sound picks, 4 rounds:** L2001-2003, L2969, L3004, L3035.
- World generation has only two passes in this log: speed (L3571) and astronaut placement (L4756-4763).

## 6. Open bugs at the end of the log

- First-contact audio slots are blank and warn each run (L2709, L4483).
- `rbxassetid://203785492` is the wrong asset type at startup; source unknown (L2181-2183, L4482).
- "malformed raid cutscene revision 2" after SkipOpening (L4485-4487).
- The raid theme plays on after Cleared (L4719-4722).
- Map generation is over target (L3621, L4484).
- A corpse dropped beside a generator that can't take fuel still says "Can't Do That Right Now" (L3706-3708).
- The Index has no lobby button once the artist's LobbyHUD ships (L3803-3805). The hammer has no index model or HUD icon (L5014-5015, L5023).
- The fabricator refusal toast covers the lower grid on phones (L5117); the camera still flies to the fabricator (L5167).
- The sprint icon reads as a third arm (L84; QA:61); the grinder has no label (L141-142).
- Stale tests: `FoundationRunRulesTests` (L3490-3491), `TerrainHeightmapParityTests` (L3599-3602).
- REL rows never marked done: 3, 13-19, B1 and B2 (REL:17, 27-33, 45-46). INFERENCE: 13, 14, 15, 18 and 19 were built later (L3877, L3765, L4529, L4399, L3969). "Fix the mobile UI" (16), "loading screen at the teleport" (17) and B1 (lobby menu breaks when back/forward are spammed) have no entry.

## 7. Unmerged, unpublished, waiting

- All work is on `codex/lobby-roster-balance-20261008`: 158 commits ahead of `main` on 10-30 (L2039-2040); 326 now, 97 of them not pushed since 11-05 (git).
- `worktree-lobby-results-card` has one unmerged commit, waiting for the owner to connect the lobby Studio (L4752-4753, L4804-4805; git). The log calls `claude/repair-hammer` unmerged (L5016); git shows it merged.
- **No publish is recorded after 11-05.** A dozen later entries end "Republish ... to ship" (L3569, L3670, L3875, L3924, L4257), and three carry deploy-order hazards (L3488, L4149-4150, L4614).
- Owner: create 12 gift products (L4145-4146); replace `ShopCodes` placeholders (L4001); product thumbnails (L4056); save places (L4306, L4326); delete Studio leftovers (L1272-1275, L1122-1124); about 1,455 uncommitted asset files, 927 MB (L2068-2069); a verdict on the Excavator, which isn't in Studio (L511-518).
- UI artist: tutorial step-card and payoff icons (L4561-4562, L4619); `IndexB` and `IndexUI` (L3803-3805); leaderboard template (L3918-3919); hammer icon (L5022); sprint icon and grinder label (L84, L141-142); enemy target panel and damage indicator (L330).
- On hold or unbuilt: story raid cutscenes (L4514); generator spec phase 2 with guard posts, respawns, a quiet window and the solo/duo curve (L4930-4931).

## 8. Questions the log never shows answered

- The pickup-controls spec, and when to run the 1/2/4-player raid-pacing measurement (L191-198, L245-246).
- Should `Lunar_MRE` stay (L722-723)? Rosalite and Veridite have no use (L2336-2337).
- Arrow distance label (L770); Day 1 banner (L853); generator panel in the world or on the HUD (L902-903).
- Does leaving an infinite run past day 100 count as a win (L3486-3487)?
- Hide side buttons while the shop is open (L3942-3943)? Hide the odds panel in restricted regions (L4003-4004)?
- Generator: do 60 s critical, 30% recovery and 1.5% per second repair feel right (L4934-4936)? Hammer tab, and coal for a full crew (L4986-4987).
- Goal-ladder wording and the 60 s idle (L4689-4691); raid callout timing (L4806-4807).
- Does the polish-sound review cover release item 3 (L3152-3153, L3447-3448)?
- Hunger rate and notification size by feel (L578, L663); Excavator loot and tier (L534-535).
- Why lobby streaming was turned off (L2071).

## 9. Launch, publishing, monetization

- 10-18: publish both places together (L297-298).
- 11-05 was "the human's release day" (L2668), with a 19-item list plus two bugs (REL:13-46). A pre-publish check ran, then "the human published" (L3500-3515).
- The log says nothing about audience or age settings, the questionnaire, icon or thumbnail status, a release date, ads or marketing spend. QA flagged the icon and thumbnail (QA:89). A thumbnail artist "being hired" got a model kit on 11-07 (L4083-4113).
- Monetization was a question on the list ("Monetization?", REL:33). Two days later there was a full shop: 13 developer products with live ids (L4036-4040); passes 2x Coins at 349, VIP at 249 and +1 Bracelet Slot at 199 Robux (L4061-4065); a paid Lucky Reroll with region bans (L3978-3980); gifting (L4126-4142); a Starter Pack and a permanent Shop "!" (L4294-4295). Passes change run rewards and carry capacity (L3975-3977). Nothing has been test-bought (L4054-4055).
- Retention: daily quests paying 40/75/125 coins (L4160-4162); a 7-day track ending in the Pioneer class with oxygen x0.85 and speed x1.05 (L4210-4212); leaderboards (L3886-3889); invite (L3776).
- Gaps noted: leaderboard erasure isn't automated (L3920); run-intro analytics are absent (L2127-2128); the GATE funnels are unverified (GATE:183-190).

## 10. Development pattern (INFERENCE)

My classification of the 144 entries by main subject:

- Presentation, about 49%: UI and HUD 30, effects, sound, cutscene and lighting 30, models and animation 10.
- Lobby meta, monetization and index, about 15% (22), all between 11-02 and 11-08.
- Workflow and tooling, about 11% (16); bug fixes, about 9% (13).
- **Game rules, balance and content, about 9% (13)**; tutorial, about 6% (9); performance, one entry.

Observations:

- The run intro (about 17 entries) took more of the log than all balance work.
- Rule changes arrive in bursts without measurement: nine on release day, fuel x1.5 then x2.5 a day apart (L3274, L3633), and the generator rewrite overnight with the owner asleep (L4864-4865). Each ends with its feel unverified.
- Design decisions mostly take the agent's recommendation wholesale (L1401-1404, L2323-2324, L4507-4513, L4863-4864). The loop is Discord post, spec, build within hours, with the validating playtest deferred each time.
- Agent tests are solo, fast-mode and hook-driven, often on a locked screen (L4591-4593, L5118). They prove logic, not feel, pacing, touch or multiplayer.
- Little or no attention: pacing and content for days 10-100 (only infinite-mode scaling, L3465-3466); solo versus crew scaling (QA:72; L4931); food after the processor removal (L683-684; QA:68); class balance (QA:94); late-game POIs; phone performance; analytics; audience settings.
