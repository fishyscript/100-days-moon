# 100 Days on the Moon — Design Reference

Source of truth for game design. AI agents and contractors: read this before
building anything gameplay-related. Conventions live in [AGENTS.md](../AGENTS.md);
current build scope lives at the bottom of this file.

## Concept

A survival game and genre successor to *99 Nights in the Forest*: the proven
"defend a central fire, venture out, survive N days" loop relocated to the Moon,
with survival pressure doubled by oxygen and hunger systems. Win by surviving
100 days.

Two experiences in one universe:

- **Lobby place** — all players spawn here. Parties (max 6), queue system, shops,
  daily rewards, quests, leaderboards.
- **Game place** — one reserved server per party. The survival run.

**Mobile is the primary platform.** Touch input and UI come first, always.

## Core loop (player-facing)

1. Join game → spawn in lobby → collect daily rewards, check quests
2. Create or join a party → teleport into a run
3. Mine ore → fuel the shield generator → keep the dome up
4. Explore for resources, craft gear, survive raids
5. Rescue astronauts for perks and daily bonuses
6. Reach day 100 → win → return to lobby with rewards

## Systems

### Shield generator (the campfire, reinvented)
- Consumes physical metal Fragments and Chunks; projects a dome ("bubble") over
  the base. Crystal pickups are not fuel.
- Fuel goes in at any time, including mid-raid with aliens beside the generator.
  Every fuel item credits `GENERATOR.FUEL_CREDIT_MULTIPLIER` (1.5) times its raw
  value, on top of class bonuses. Ore pickups credit
  `GENERATOR.ORE_FUEL_CREDIT_MULTIPLIER` (2.5) times more again, so mining outpaces
  corpses: a Coal Chunk credits 56.25, a Coal Fragment 11.25, a Sword or Rifle Alien
  corpse 30 and a Brute 52.5. The startup and restart charges below are met in
  credited fuel. The release list (2026-11-05) asked for mid-raid fueling and the
  first buff, and chat (2026-11-06) for the ore buff; see
  [ShieldGenerator](systems/ShieldGenerator.md#ore-fuel-buff-2026-11-06).
- Dome collapses if fuel runs out — air and defense both gone
- **Superseded 2026-11-15** by the approved
  [generator health spec](specs/generator-health-and-oxygen-bubble.md):
  - the generator has health, separate from fuel, and alien hits remove health;
  - one fixed 48-stud air bubble gives air while the generator is powered;
  - there is no defence dome: aliens walk in and strike the generator;
  - health 0 starts a 60 s Life Support Critical countdown; repairing to 30 % saves the
    run, otherwise it is lost;
  - anyone repairs by holding Repair at the generator;
  - a restart credits only the fuel paid;
  - day time pauses during raids.
  The bullets above and below describe the earlier dome.
- **Level 5 burns fuel (2026-11-22,** [playtest spec](specs/playtest-2026-11-22-features.md)
  part 4**):** a 1500-fuel tank draining 0.05 % a second (0.75 fuel a second, levels 3 and 4's
  rate), refilled to full but never past level 5. A piece goes in only when it fits whole.
  Running dry is the same as at levels 1–4: power and air off until a 50-fuel restart. Sappers
  drain it too; health regenerates only while powered.
- After depletion or destruction, normal fuel must complete a 50-raw restart
  charge, separate from the 20-raw opening charge. Partial charge grants no
  air or protection and does not drain. At 100%, power returns at the same
  generator level with 20% fuel. This also applies at level 5: passive
  regeneration cannot revive a broken shield, but resumes after restart.
  Existing class fuel-credit bonuses apply just as they do during onboarding.
- Players regain oxygen inside the dome
- A new run opens at onboarding level 0 with 0% fuel and no dome. Partial
  onboarding fuel remains stored but cannot activate the shield. Accumulating
  20 raw fuel (one opening alien corpse) completes startup, advances the generator
  to active level 1, and seeds that level at 50%. Level 1 then uses its normal
  100-raw requirement;
  later upgrades retain their configured requirements and also begin at 50%.
- Each of the five generator levels has its own high-fidelity lunar-industrial
  model. Only the current level is present in the map at runtime.
- The authored shield-startup cue plays once for every authoritative generator
  level increase. Restoring power at the same level retains that cue, while
  initial replication and duplicate state publications do not replay it.
- The models use their authored cyan/blue energy cores and lights; the retired
  floating-crystal, rotor, and six-bar placeholder presentation is not used.
- The invisible fuel intake follows the current model's oriented bounds plus
  a 2-stud margin on every face, allowing delivery from all sides without
  pushing fuel through the solid generator. Protected opening corpses require
  a successful crew pickup before intake consumption; untouched nearby raid
  deaths cannot automatically finish the refueling lesson.
- Generator level gates workbench tiers (see Crafting)

### World geography and generator reveals

- World Generation V3 builds one immutable seeded manifest before Terrain is
  written. Twelve angular sectors, twelve required skyline landmarks, 37 medium
  formations, six curved raid corridors, sixteen formation-hosted POIs, two
  localized chambers, and clustered environmental props make geology readable
  without turning reveal progression into five visible circular biomes.
- The camp uses a 56-stud stable reserve and a 28-stud blend. Level 1 always
  places a shallow crater and low ridge close enough to teach the world's
  visual language without obstructing onboarding or raid navigation.
- Each generator level unlocks a distinct expedition identity and reliable new
  materials. Older materials continue farther out so a crew is not forced back
  to one early node whenever it needs basics.

| Level | Reveal radius | Region identity | Newly reliable materials |
| ---: | ---: | --- | --- |
| 1 | 128 | Landing Basin | Coal, Iron |
| 2 | 256 | Ejecta Fields | Silver, Rosalite |
| 3 | 512 | Fracture Belt | Bismuth, Veridite |
| 4 | 896 | Shattered Highlands | Gold, Lunacite |
| 5 | 1,536 | Deep Frontier / Crimson Anomaly | Crimsonite |

The intermediate reveal diameters are 512, 1,024, and 1,792 studs so the large
physical POIs and major formations fit behind their fog boundary while clearing
all six raid corridors. The complete map is 3,072 studs across.

The current reveal radius is a hard boundary for living players and expands
only after the next generator level's world content is ready. Its inner 48
studs are split into four server-generated Part layers (0.8, 0.6, 0.4, then
0.2 transparency). A valid participant touch tweens that fog segment to 1
transparency (fully invisible in Roblox) before removing it. No visible
primitive rock wall is generated: irregular Terrain highlands and ridges form
the natural silhouette. A fully invisible player-only collider plus periodic
server correction remains the authoritative hard boundary. Enemy raids, world
items, projectiles, and pathfinding may cross it.

During Blackout and Collect Pickaxes, a separate invisible, player-only ring
uses the inactive level-1 shield radius (48 studs). It disappears when First
Contact begins and stays removed during corpse refueling. Players can reach
the raid and its corpses within the normal level-1 exploration boundary while
the generator remains inactive.

- Terrain reaches a playable 272-stud radius first, then streams outer bands.
  A reveal level is authoritative only after its Terrain, POI state, chamber,
  exact resource deposits, gameplay markers, and critical decoration are
  ready. Generator fuel is never consumed to expose an unfinished band.
- Resource clues describe geology rather than marking every deposit. The camp
  remains the strong cyan home landmark; difficulty comes from travel, danger,
  scarcity, and return pressure rather than pixel hunting.

Four additional expedition sites spawn once each: Buried Research Habitat and
Broken Ridge Relay in level 4, Broken Mass Driver and Crimson Containment Site
in level 5. They use Sword/Rifle Alien encounters (the mass driver and the
containment site each add one Brute), finite food/battery loot and
independent collision. The two chambers remain unchanged. Astronaut rescues
are now seven, one per site (see Astronaut rescues).

All eight POI types were remodeled in the camp-machine art style on
2026-10-21 ([poi-remodel spec](specs/poi-remodel.md),
[poi-v4 brief](assets/poi-v4.md)); the V4 art keeps every V3 socket and
ships a single near detail level instead of the earlier three. Every POI also
holds one sealed supply cache at its `Loot_01` socket
([poi-supply-caches spec](specs/poi-supply-caches.md)): a player holds the
prompt for 0.6 seconds, the lid opens, a guaranteed item plus two pool draws
land in an arc in front of the chest, and the whole party is paid 8, 15 or
25 StarDust (field, expedition and Crimson caches; 15, 30 and 50 until the
[economy rebalance](specs/economy-rebalance.md), 2026-11-22). Caches open with their site's
generator level: the level-1 [Crashed Probe](systems/MapGenerationSystem.md)'s at Shield
Level 1 (Studio, 2026-11-18), every other site's at level 2 or later. They are one-shot per run.

### Oxygen
- Each player has a personal O2 tank; depletes at a universal rate outside
  the dome, regenerates inside it. Every tank refills from empty in 3 seconds;
  partial refills take proportionally less time, with one continuous HUD fill.
- The base tank capacity is 45. The post-raid refueling lesson seeds 20 oxygen
  once per participant after the generator construction camera returns control,
  then drains exactly one unit per second after the 0.65-second Status reveal.
  Camera approach, construction and return spend none of the refueling budget.
  Normal drain multipliers resume after startup.
- Oxygen capacity upgrades are fabricated in exact order during a run:
  45 base, then 90, 165, and 300 maximum oxygen. Using one changes only the
  maximum; current oxygen continues draining or regenerating naturally.
- Required-content placement reserves round-trip reach for the implemented
  300-unit final capacity.
- Health damage, oxygen, and hunger are protected during Blackout, Collect
  Pickaxes, and First Contact, including post-raid generator construction.
  Survival pressure begins after camera control returns and the Status reveal;
  camp remains low-gravity until the level-0 startup charge is complete.
- At 25% oxygen or below, the existing oxygen meter pulses red and shows explicit
  low/depleted text; the authored suit warning loop remains active. Reduced HUD
  motion uses a steady warning. There is no separate oxygen warning frame.
- Opening fuel comes from defeated aliens: the solo encounter yields 60 raw
  fuel; one 20-raw corpse completes initial startup. Later shield restarts still
  require 50 raw fuel. One refueling death recovery
  restores health and 20 oxygen; protected resets do not spend this recovery.
- At zero oxygen, health drains at 5 damage per second until the player reaches
  air or dies, giving a full-health player about 20 seconds to recover.
- Outside an active shield, character gravity remains at the configured lunar
  scale while jump launch is limited to roughly half its former apex. Entering
  the active shield restores that character's exact normal jump settings.
- Some classes may deplete slower
- All rates in `GameConfig` — never inline

### Hunger, health, and sprint
- Hunger depletes throughout an active run. Sprinting is unlimited, but moving
  while sprinting accelerates hunger loss.
- Empty hunger disables sprint and causes periodic health damage.
- Physical food found in the world restores hunger. Food can be consumed
  directly or transported in bracelet storage, but it is not a hotbar item. Authored
  ground-food spawns are one-shot and never replace a consumed pickup.
- Buried-supply outcrops target 50 finite caches across the five regions
  (6/8/10/12/14). Crowded regions report fewer caches instead of blocking the
  required world or weakening terrain/route clearance. Mining removes the intact mound, then uncovers the cache;
  depletion leaves spent ground dressing. Each cache yields 1�3 sealed foods
  and has a 25% chance of one existing regional material fragment. These do
  not respawn; a full world-item limit preserves the final mining stage.
- Recovered foods are Ration Bar (25 hunger), Dried Fruit Pouch (18), Protein
  Tin (30), Nutrient Paste Tube (20), Cracker Pack (22), and Expedition Meal
  Tray (45). All use the existing consumption and bracelet-storage paths.
- Removed 2026-10-19: the Organic Processor/carbon food path, pending new food
  POIs. No replacement food source was added. Existing recovered foods, buried
  supplies, POI loot and class food kits remain; `Lunar_MRE` remains a consumable
  restoring 35 hunger. Sources: [GameConfig](../src/shared/Config/GameConfig.luau),
  [food sources](systems/HungerSystem.md#code), and the user removal request
  dated 2026-10-19.
- All drain, movement, restoration, warning, and damage values live in
  `GameConfig`; the server owns the authoritative state.

### Mining
- Nine resources spawn from authored node models: Coal, Iron, Silver, Bismuth,
  Gold, Crimsonite, Rosalite, Veridite, and Lunacite.
- V3 allocates exact deposits from visible formation habitats instead of
  choosing a material from an invisible region pool. A deposit keeps its
  material, formation, habitat, sector, reveal level, class, and guaranteed or
  bonus role through its one-time staged depletion.
- Small, Standard, and Rich deposits begin from the authored Small, Medium, and
  Large node stages. Their one, two, or three lifecycle stages produce exactly
  1x, 2x, or 3x the normalized payout. Formation-derived placement preserves
  the existing layered mining and mobile targeting contracts.
- Approximately 70% of normalized yield is progression-guaranteed and 30% is
  bonus discovery. Guarantees cover current recipes plus shared generator fuel
  with a 1.5x safety factor, support solo through six-player crews without
  multiplying shared costs by six, span multiple sectors, and cap one sector at
  45% of a material's guaranteed yield. Crimsonite always has an anomaly site
  and an independent outer-fracture backup.
- Nodes begin as Large, Medium, or Small. Every size has 75 health. Breaking a
  Large or Medium stage drops one Fragment before replacing itself with the
  next size. Breaking Small drops one Fragment plus one Chunk per lifecycle
  stage—one for Small, two for Standard, or three for Rich—and permanently
  exhausts that deposit for the run. Total physical payouts are therefore 2,
  4, and 6 items. Ore deposits return only when a new run generates a new world.
- A node keeps one stable identity, ground anchor, and region slot while it
  degrades. Material rarity changes selection probability, not mining time.
- Server-accepted mining feedback is contextual onboarding evidence only. It
  unlocks layered-node coaching and resets assistance escalation, but mining
  hits or layer breaks cannot complete a persistent training mission.
- Fragments and Chunks are physical server-created world items. They use the
  existing drag, bracelet-storage, expiry, drop, and death-spill flow.
- Every metal pickup fuels the shield at its configured value, while crystals
  have zero fuel. All Fragment and Chunk pickups are accepted by the grinder.
- The grinder converts a Fragment into one crafting-material unit and a Chunk
  into two units. Shield-fuel values remain separate from crafting yield, and
  the grinder cannot accept or finish processing items while the shield is down.
- All mining balance and authored asset mappings live under `GameConfig.MINING`.
- Removed 2026-10-19: carbon meteorites and their core item as part of the
  retired food path above. Mining retains ordinary ore and buried supplies.
  Source: [MiningSystem](../src/server/Systems/MiningSystem.luau).

### Run equipment upgrades
- Players start with empty equipment. Acquiring one ground Pickaxe permanently
  fills slot 1; a server claim prevents a second starter pickup. Slot 2 stays
  empty with zero storage until a fabricated LunarBraceletT1 is equipped.
  Bracelet capacities are 5, 10, and 15 objects across tiers 1-3. Class food
  kits remain pending until storage acquisition and deliver once.
- Fabricator recipes span all five shield levels. Level 1 offers T1 Bracelet,
  Space Knife and Oxygen T1; level 2 the Energy Rifle, Pickaxe T2, Bracelet T2,
  and Rifle Battery; level 3 Pickaxe T3 and Oxygen T2; level 4 Bracelet T3 and
  Oxygen T3; level 5 Pickaxe T4. See CRAFTING_BALANCE.md for costs.
- T1 Bracelet costs 3 Coal and equips into empty storage. Hovered or carried
  bracelets expose EQUIP through the desktop E action and touch contextual
  button. Coaching calls this a storage bracelet; oxygen-capacity upgrades are
  separate. The client normalizes the replicated empty-slot string before
  evaluating upgrade eligibility. Other upgrades require their exact previous
  tier. Duplicate equipment and tier skipping are rejected on the server.
  Bracelets and pickaxes replace the prior tier in the same slot.

### Astronaut rescues
- Seven stranded-astronaut markers are generated from configured POI sockets for
  each seeded run, one per site: the cargo lander nearest the camp in the
  generator level 2 zone, the two most spread-out drill sites at level 3 and all
  four rover wrecks at level 4
  ([spec](specs/astronaut-tutorial-and-raid-warning.md), approved 2026-11-14).
  Stranded astronauts start ragdolled at their POI sockets;
  the complete rig is placed before entering Workspace. Holding the Rescue
  prompt lets teammates transport them or store them in one bracelet slot.
- Releasing a rescued astronaut inside the active shield restores them. They
  then idle and pathfind around the current shield area, with at most three
  astronauts walking at once.
- Each delivered astronaut awards every connected run participant 15 pending
  Coins (25 until the [economy rebalance](specs/economy-rebalance.md), 2026-11-22) and adds +1 to every completed real-day advance. Three delivered
  astronauts therefore make the day counter advance by four per cycle.
- The Day 1 lessons include rescuing the level 2 (tutorial) astronaut, right
  after the oxygen tank: it is marked with the highlight, arrow and trail from
  the start of the lesson. Training reveals the tutorial astronaut only; every
  other astronaut stays unmarked, and so does the goal line's rescue goal
  ([spec](specs/astronaut-tutorial-and-raid-warning.md), approved 2026-11-14).
  The persistent Field Manual explains the search, carry/store, and
  shield-return loop.
- All astronauts are identical in the first pass. Later variants can provide
  perks inside the bubble (Medic: faster healing; Mechanic: auto-repairs
  machines when resources suffice; etc.).

### Alien raids
- Raids are the pressure that forces defense upgrades and progression.
- First Contact requires at least one connected, living participant to have
  picked up their ground pickaxe. Once that is true, it begins when everyone
  has claimed a pickaxe or 30 seconds have passed since the first pickup
  (the window starts once and later pickups don't shorten it; QA hotfix 4,
  2026-11-23).
  With no pickups, collection waits indefinitely. Starter pickaxes lie flat
  on the ground, and unclaimed tools remain available. The actual generator
  stays at level 0; approach, deployment and the landing shot use level-1 geometry. Opening
  Sword Aliens have 45 health, and deployment stays within a validated
  28-40-stud ring around camp (34-stud preferred center). These values apply
  only to First Contact; ordinary enemy health and later raid ranges remain.
- The existing warning and landing cinematic precede combat. Health and survival
  drain remain protected while the crew fights. There is no preparation
  countdown, emergency knife, or fuel-cell reserve.
- First Contact permits movement, weapon selection and combat, plus claiming
  an unclaimed tutorial pickaxe. Mining and other item interactions remain
  disabled until the post-raid refueling phase; the server enforces this too.
- The generator and all three camp machines are invisible through the fight.
  After victory and the raid cinematic release, a mandatory camera moves to
  frame the generator, watches its 2.4-second bottom-to-top construction, and
  returns control before oxygen pressure starts. Players remain protected
  throughout this sequence, then fuel it with a corpse. Startup ends the shared
  opening and starts a full normal 120-second Day 1; the fabricator and Material
  Grinder construct over the next 2.4 seconds.
- Recurring attacks come on fixed days: 4, 9, 15, 20, 27, 35, 43, 50, 60, 70, 78, 85, 92 and 98
  (`RAIDS.RECURRING_SCHEDULE`, since 2026-11-21; before that one every third, earlier every second,
  normal day change; [RaidDirector](systems/RaidDirector.md#raids-on-fixed-days-2026-11-21)). A day
  change that passes a raid day, as astronaut day bonuses can, still starts that raid; one that passes
  two raids for the first and the next change raids for the second, so no raid is skipped. Infinite
  runs raid every 5 days past day 100. The server
  publishes a day-announcement deadline covering fade-in, every increment, hold
  and fade-out before advancing the replicated day. Recurring raid warnings
  wait for that deadline plus 0.35 seconds and any active cinematic to finish.
  Delayed ordinary announcements bound every animation stage to the remaining
  window and skip an expired presentation. First Contact and the initial Day 1
  presentation retain their separate opening schedules.
- Recurring raids use the latest configured difficulty for the displayed day;
  the first recurring definition (day 3) is the baseline before its marker. Two
  gentler tiers on days 3 and 7 ease the step from First Contact to the day-10
  tier, which used to start on Day 3 (chat 2026-11-08, "the second raid already
  has more than 6 aliens"; [RaidDirector](systems/RaidDirector.md#gentler-early-raids-2026-11-08)).
  First Contact and every tier before day 20 remain SwordAlien-only, recurring raids from the day-20
  difficulty onward mix Sword and Rifle, and from day 35 the last wave of
  each raid (waves 2 and 3 at day 95) brings one Brute in place of a Sword,
  so wave totals are unchanged (2026-10-21,
  [alien-rigs spec](specs/alien-rigs.md)).

| Difficulty marker | Wave compositions (Sword / Rifle / Brute) |
| ---: | --- |
| First Contact | 1 / 0, 2 / 0 |
| Baseline / day 3 | 2 / 0, 2 / 0 |
| 7 | 2 / 0, 3 / 0 |
| 10 | 3 / 0, 3 / 0 |
| 20 | 2 / 1, 3 / 1 |
| 35 | 2 / 1, 3 / 1, 2 / 1 / 1 |
| 50 | 3 / 1, 3 / 1, 3 / 1 / 1 |
| 70 | 3 / 1, 4 / 1, 3 / 2 / 1 |
| 85 | 4 / 1, 4 / 2, 4 / 2 / 1 |
| 95 | 4 / 2, 4 / 2 / 1, 4 / 3 / 1 |

- The server owns the schedule, party-size scaling, cinematic timeline,
  deployment, wave completion, and cleanup. Clients only render replicated
  cinematic, drop, active-wave, intermission, cleared, and aborted
  presentation states.
- First Contact uses one approach for both waves. The second wave waits for the
  first wave to be defeated and the existing intermission to finish. Party
  scaling still applies; no individual crafting or hit requirement delays a crew.
- First Contact guidance follows the first landing's drop during warning (verify),
  then live enemies during combat. It stays available even near camp, including
  offscreen targets, and shrinks when the nearby threat is visible and unobscured.
- During dropping, active waves, and intermissions, a participant at least 120
  studs from the nearest live raid front sees a mobile-safe `RAID AREA` marker.
  It becomes a screen-edge direction arrow when that front is offscreen or
  behind the camera, hides once the player returns within 90 studs, and
  reappears only after they stray back beyond 120 studs. Its client position
  follows the rendered camera every frame, while nearest-front selection and
  distance refresh remain capped at 30 Hz.
- The authored `RaidAudio.theme` Sound loops for the full raid lifecycle. Clear,
  abort, and direct cancellation transitions fade its volume to zero over two
  seconds before stopping and restoring its authored baseline volume.
- V1 keeps six authored perimeter markers as candidate fronts, but each raid
  snapshots one primary direction and, when a wave needs multiple groups, one
  opposite secondary direction. Every wave and retry stays on those same
  fronts. The markers supply direction only; each wave projects them to a
  configured distance for the current shield level so early raids do not begin
  at the level-five perimeter. Scaled counts are divided into balanced groups
  of at most three, and each group receives one arrival cue before its members
  deploy one at a time across randomized, separated ground positions.
- At warning time, the server publishes one revisioned, absolute-time landing
  cinematic (decided 2026-10-25; it replaced the `UFOSmall` carrier sequence).
  Every connected run participant sees the same shot: gameplay UI and controls
  are suspended under a black fade, a client-owned camera off to the side of
  wave 1's first front holds on the empty sky while the alarm sounds, then the
  first group lands (sky glow, streak, impact, dust column). The final black
  transition restores the participant's gameplay or spectator camera and UI,
  and the first aliens appear in the hanging dust as control returns. Late
  clients seek the active shot instead of replaying it, and no client
  acknowledgement can delay or accelerate combat.
  [Spec](specs/raid-landing-cinematic.md), [system](systems/RaidCutsceneSystem.md).
- Oxygen and hunger drain pause while the mandatory raid cinematic owns player
  control. The server releases active crafting/item-drag leases, clears sprint,
  and anchors each living participant's character root for the same interval;
  server gameplay requests are rejected until the root is restored.
  The cinematic lasts at least the existing warning duration, so First Contact
  retains its hostile timing floor: no alien spawns before control returns.
  The landing visuals are client-local and cosmetic; they never determine
  enemy creation, damage, placement, or raid completion.
- Every alien group lands with the full landing effect (`RaidLanding`,
  2026-10-25), replacing the temporary `RaidDrop` presentation; see
  [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md) and
  [assets/test-raid-drop-landing.md](assets/test-raid-drop-landing.md).
- SwordAliens remove three raw shield units per successful shield strike.
- BruteAliens (day 35 and later, plus late expedition POIs) are the slow,
  heavy melee type: 150 health, walk speed 9, a 5.5-stud reach, 35 damage per
  hit after a 0.8-second windup, five raw shield units per shield strike and
  a 35-fuel corpse. They share the Sword coordination rules and swing an
  overhead club smash (2026-10-21, [alien-rigs spec](specs/alien-rigs.md);
  clips 2026-10-25).
- RifleAliens keep their distance and fire straight, server-authoritative
  Energy Rifle bolts at 150 studs per second. The active shield intercepts an
  incoming bolt before it can hit a protected player and loses two raw units.
- Successful nonlethal player damage provokes either alien type onto the latest
  damaging player for eight seconds. Later valid hits replace and refresh that
  target; the server remains authoritative over damage and targeting.
- Fuel intake is server-locked while a live hostile remains inside the current
  shield bounds or within 16 horizontal studs of the generator. Fuel items stay
  intact and can be accepted after the nearby threat is cleared.
- Once a previously active shield collapses, every shield-capable alien commits
  to the generator and stops within ten horizontal studs. New shield-capable
  aliens also commit while the dome remains down; restoring it closes the breach
  phase without releasing aliens already committed. The initial offline
  onboarding state cannot trigger a breach. A newly committed alien ignores
  player lures until it reaches the generator, with a four-stud arrival tolerance
  around the ten-stud stop ring so collision or crowding cannot leave its combat
  AI permanently locked. After that, it can engage nearby players without its
  original spawn leash, but resumes the generator objective as soon as its target
  leaves normal targeting limits. If the dome is restored while a
  committed alien remains outside, it pressures the shield normally instead of
  walking through it; generator focus resumes once the alien is inside or the
  shield falls again. POI-bound enemies remain excluded.
- All three aliens were remade on 2026-10-25 as designed creatures on
  15-segment R15 rigs (the Scythe, Brute and Lancer in the
  [aliens brief](assets/aliens.md), [spec](specs/alien-remake.md)): one
  chitin species with crimson cores, a bone scythe blade, a bone and crystal
  club and an arm cannon whose muzzle is the Lancer's shot origin. Each has
  its own idle, walk, attack, jump and fall clips (the Lancer adds an aim
  hold); the hit or shot lands on the attack clip's marker.

### Combat V2 baseline

- Every pickaxe tier doubles as a permanent fallback melee tool: 15 damage per
  0.9 seconds, using the existing mining swing and shared server melee validation.
  Ore targets retain mining behavior; enemy targets use melee, with a STRIKE
  action on touch. The opening teaches combat with the acquired ground pickaxe.

- The Space Knife uses one input for one slash and one damage attempt. Its
  authored `Hit` marker aligns presentation with contact, while the server
  independently enforces cooldown, equipment, drag state, range, cone, and
  line of sight before applying 25 damage. Mouse, touch, and right-trigger
  input share this contract.
- Melee readiness and server validation share body-facing and target-surface
  geometry. The server allows one stud of extra reach and five degrees of total
  cone width for position differences, while retaining obstruction, ownership,
  cooldown, and one-hit checks. Weapon damage and advertised reach are unchanged.
- Swing animation/audio begins locally. Impact and kill feedback follow accepted
  server damage. Missing authored mining or enemy cues fall back to the existing
  Combat blade sounds, with a lower pitch for kills.
- The Energy Rifle retains its visible server-owned bolt, charge, cadence, and
  damage authority. The firing client adds only a short pooled muzzle streak,
  flash, light recoil, and confirmed-hit feedback. Touch aim assistance runs
  only when the direct crosshair ray misses a living enemy, and candidates must
  remain within the configured screen radius, world range, and line of sight.
- Enemy pressure is coordinated per target across both attack types: no more
  than three aliens may actively attack one player, attack starts have a shared
  0.25-second floor, and only the nearest two SwordAliens receive short-lived
  inner engagement leases. Existing melee/ranged caps still apply inside that
  combined limit.
- RifleAliens commit their windup direction and may make only the configured
  small final correction when firing. Navigation now escalates from a measured
  no-progress sample to a repath, then an alternate-side/jump retry; ordinary
  recovery never teleports an enemy.
- Every accepted enemy hit retains its authored flash, sound, and particle
  feedback. Full knockback/control reactions have a per-enemy cooldown so rapid
  hits cannot repeatedly lock an alien. Enemy melee and projectile damage also
  send the damaged player a display-only source/kind signal for the subtle
  React directional cue; health and damage remain server-owned.

### Crafting
- **Material processor:** every Fragment produces one unit of its matching
  crafting material, while every Chunk produces two. The fabricator menu's
  Required Materials rows show the selected recipe's Coal, Iron, Lunacite or
  Crimsonite costs as have / need from the shared pool; every crew member
  contributes to and crafts atomically from the same server-owned pool, and
  recipes only spend their configured costs. Undiscovered material names display
  `???` in those rows.
  A successful mining hit or a positive refined balance reveals that material
  for the rest of the client session. Other ores still exist in world generation
  and refining, but are not shown or required by fabricator recipes.
- **Workbench**: spends refined materials to craft items; tier locked to
  shield generator level and unavailable whenever the shield is unpowered. The
  personal catalog initially contains only T1 Bracelet. Equipping one's own
  bracelet reveals the complete configured catalog, including locked recipes.
  Teammates may mine, process, and craft for each other. Its output slot becomes free
  as soon as the finished item is successfully grabbed; that exact player keeps
  the drag lease until release, then the dropped output becomes an ordinary
  team pickup. Grab alone does not count as true equipment collection for
  onboarding analytics. On open, the menu's panels slide in and the recipe rows
  stagger in. Opening the fabricator keeps the authoritative character at the console while only that player's
  client presents their rig at `DELETERIG`, restoring the local presentation
  immediately when the menu closes.
- The output view stays active while that exact output is held. Successful
  equip/use/storage, explicit drop, or destruction completes the view; failed
  equipment pickup keeps it open. Output IDs and exact drag revisions prevent
  delayed feedback from completing a later output.
- Every recipe has shared expedition stock based on the original crew size,
  frozen when the run becomes active. Per crew member, each upgrade permits one
  successful craft, Space Knife and Energy Rifle permit two each, and Battery
  permits 24. Successful production spends stock once; consumption, loss,
  destruction, and teammate departure never restore it. Previously paid output
  restoration does not spend it again. These are initial balance ceilings.
- Players may craft spare weapons for teammates even with an occupied weapon
  slot. Personal equipment limits and upgrade prerequisites still apply when
  using items. The details panel shows remaining expedition stock. Recipes sit
  in one list grouped into Weapons, Mining and Suit; each row is marked ready,
  locked (`LV n`) or out of stock, and the Craft button and status line say why
  a recipe can't be crafted ([FabricatorMenu](systems/FabricatorMenu.md)).

- Rifle batteries are craftable at shield level 2 for 1 Iron and 2 Coal.
  Each restores 50 rifle charge and uses the normal carry and bracelet-storage
  interactions. The three camp test spawns are removed; expedition POI battery
  loot remains available.

### Shared run opening and adaptive onboarding

- Every expedition uses Blackout -> Collect Pickaxes -> First Contact ->
  Restore Generator -> Normal Run. Returning players repeat this gameplay.
- A skippable 33-second cutscene plays inside Blackout on every run: the shuttle
  lands, the crew walks out, the shuttle is shot down as it leaves, and the crew
  walks toward camp as the camera pulls out over the game title
  ([spec](specs/run-intro-cutscene.md), [system](systems/RunIntro.md); Studio
  only until its art is in).
- Blackout lasts one second. Players spawn beside the inactive generator with
  empty equipment and hidden health, oxygen, hunger, and day UI. Each original
  participant can acquire one physical ground pickaxe; acquisition fills slot 1
  atomically. Grabbing or dragging does not complete the objective, but a player
  still dragging their starter pickaxe when the raid cinematic starts is given it
  as a tool instead of having it set down (Discord bug report, 2026-11-10;
  [WorldItemSystem](systems/WorldItemSystem.md)). Departures
  leave readiness; late original arrivals join it without extending the deadline.
- The 30-second deadline starts once. Raid deployment removes startup confinement
  before combat, keeps the generator offline, and uses active-level geometry.
  Fuel intake rejects early attempts without consuming items. Unclaimed pickaxes
  remain on the ground during later phases, and missing supply is recovered.
- All health damage and survival drain are disabled through the fight. Protected
  reset/void recovery preserves both later recovery and pending class food kits.
- Generator and CraftArea artwork, effects, and world UI stay hidden initially.
  After confirmed raid clearance and the raid cinematic release, the server
  publishes one construction-camera timeline: a 0.35-second replication lead,
  0.65-second camera approach, 2.4-second bottom-to-top build, then a 0.5-second
  return. Existing cinematic camera/input ownership prevents competing camera
  writes. Players remain protected through control return; refueling cannot
  begin during the shot. Generator UI requires authoritative build readiness,
  no server cinematic, and no local construction camera, including its
  PlayerGui hologram and fallback panel.
- Status then slides and fades in over 0.65 seconds with full health/hunger and
  20/45 oxygen. A server timestamp starts exactly 1 oxygen/second after the
  reveal. No client ack gates it, and the camera/build sequence uses none of
  the 20 seconds.
- Opening corpses are tracked independently of live enemies, cannot expire or be
  processed/stored before startup, and recover the same unconsumed identity if
  lost. Carrying valid fuel redirects guidance to the intake. Any valid crew fuel
  may complete the 20-raw startup requirement; one opening corpse is sufficient.
  Corpse protections end when the actual shield activates.
- One technical raid abort retries. A second advances to refueling with sufficient
  recoverable corpse fuel but no victory credit. Genuine victory retains the
  existing one-time 50 Coins award. Shared opening completion is shield startup.
- One refueling death recovery restores full health and 20 oxygen. An approved
  recovery finishes even if a teammate activates the shield during its delay.
- Shield activation starts a separate 2.4-second construction of the whole
  CraftArea: fabricator, Material Grinder and their adjunct artwork.
  Fabricator sessions/crafts and grinder intake transactions remain
  server-gated until construction completes. Machine collisions are disabled
  while absent and restored to their authored states afterward; a player caught
  inside a restored collider moves to a validated clear opening spawn pose.
- Clients animate temporary anchored, non-colliding, non-queryable visual parts;
  original machine transforms, support surfaces, and intake contracts never move.
  Local effects/UI return after completion, with generator UI also waiting for
  camera release. Absolute server timestamps let late arrivals seek the current
  shot without replaying a completed introduction. Camera replacement, character
  loss and run termination release ownership safely. Reduced motion uses a static
  construction view/artwork without shortening server protection or readiness.
- Startup begins a full normal Day 1. The existing day animation runs explicitly
  even though the internal number was already 1. The counter stays hidden until
  actual local animation completion, waits one second, then slides/fades in over
  0.4 seconds. Revision state survives UI remounts; reduced motion is supported.
- Each unequipped player is coached through Coal -> loose drops -> Material
  Grinder -> T1 Bracelet fabrication -> equipment acquisition. The nearest
  reachable sufficient-yield vein and every relevant drop retain stable source
  IDs across mining stages. Carried Coal targets the grinder, using an edge arrow
  when offscreen. Teammate contributions redirect useful help without fabricating
  personal mining/processing evidence. Survival warnings take priority.
- Only T1 Bracelet (3 Coal, shield level 1) appears or can be requested before
  personal equipment acquisition. After acquisition, the complete configured
  catalog appears using existing templates, colors, opening tween, and stagger.
  An equipped player may craft T1 for an unfinished teammate.
- Shared refined Coal reserves 3 * max(0, U - P), where U is the original crew
  still missing bracelets excluding final departures/eliminations, and P is paid
  unredeemed T1 outputs, including missing outputs awaiting recovery. Other recipes
  cannot spend that reserve. Paid receipts and physical output IDs are distinct;
  replacement spends neither stock nor materials and stale copies cannot redeem.
- Deterministic nearby Coal supplies at least 3 refined units per original crew
  member in addition to progression demand. Required raw pieces cannot be burned
  or stored while unfunded demand remains, but can be dragged into the Material
  Grinder. Lost unprocessed identities recover; processed material never respawns.
- Guide Me remains optional and affects coaching/highlights only. Recipe gates,
  shared phases, equipment limits, and material protections remain authoritative.
  The legacy tutorial component does not own this sequence; AdaptiveGuidance and
  OpeningCueArbiter do. The shared clock never waits for personal bracelet lessons.
- Analytics version 4 separates genuine raid victory, startup, actual personal
  crafts, teammate-provided equipment, and individual bracelet acquisition. New
  progress is run-local; existing lifetime completion remains reward history.
- Fabricator support is derived from the authored build plate and created
  idempotently. Drag release checks collider volume and retains a clear pose.
  First pickup resolves the actual rigid carry pose before initializing the
  release-motion cache, so a corpse partly resting in terrain does not snap
  back to its old pose on the first update. The existing DragState acknowledgement
  includes the accepted server position; the client preserves its correction in
  camera space while physical replication catches up. Terrain footprint checks
  complement part overlap and swept-volume checks, using bounded recovery without
  weakening wall blocking or valid free-air throws. The HoverPart display
  contract and decorative query settings stay separate. Item-selection rays
  ignore descendants of the Fabricator and Material Grinder
  so machine artwork cannot hide tray items. Direct pickup and touch aim assist
  share this filter, which refreshes when machine roots arrive or are replaced.
  Mining, carry obstruction and release clearance retain physical machine
  blocking, and unrelated walls still block pickup selection.
- Occupied hotbar slots use small 3D ViewportFrame item previews and preserve
  storage/charge details. Empty-slot labels are hidden in viewport mode. Preview,
  count and capacity-meter regions remain separate at compact, touch and desktop
  slot sizes. Previews use existing craft art
  or the starting pickaxe Tool, update on source/viewport changes, and dispose
  their clones and connections when the HUD is replaced. Selecting a different
  equipped item shows its name above the hotbar for 1.35 seconds, then fades it
  over 0.4 seconds; rapid changes cancel the previous caption.

### Departure and lobby recap

- On a V3 route, leaving or disconnecting from an active expedition is immediate
  and final. The server freezes that player's earned run values, settles them by
  `runId`, and expires their route; there is no active-run rejoin window.
- The next lobby session presents an `EXPEDITION ENDED` recap with day reached,
  rescues, kills, Coins earned, and the current balance. Party queueing stays
  blocked until the player confirms the recap and its acknowledgement is saved.
- Rejoin records and UI for protocol-2 routes remain only while older published
  servers drain. They are not part of the V3 player contract.

### Supply drops
- Every few days the ISS sends a blueprint/catalog; players send money up by
  drone; the airdrop lands about a day later

### Animals
- Passive: MoonCow, MoonSheep, MoonRabbit (mutated variants possible later)
- Aggressive: TBD

## Economy (design now, build in Phase 4)

- **Coins** — visible soft-currency name; internal StarDust keys, balances,
  pending rewards, receipts, and reward amounts retain their existing identity.
- The lobby class shop sells six classes, each a permanent unlock that
  auto-equips after confirmed saving ([ClassConfig](../src/shared/Config/ClassConfig.luau),
  [lobby-shop spec](specs/lobby-shop.md#before-the-shop-four-more-classes-on-sale)):
  - Recruit (internal Astronaut): free, always owned, no bonuses or drawbacks.
  - Salvager (internal Prospector), 100 Coins: 15% more mining damage, hunger
    drains 10% faster.
  - Medic, 750: heals nearby crew; 10% less mining damage.
  - Scout, 750: moves 8% faster; 10% less maximum health.
  - Engineer, 900: deposited fuel counts 15% more; 10% less mining damage.
  - Security, 900: 10% more melee damage; moves 8% slower.

  Frozen expedition bindings are preserved.
- Personal stock resets at midnight UTC. Recruit is always in stock. Each other
  class is in stock on its own chance, normal / Lucky: Salvager 50% / 90%,
  Medic and Scout 35% / 75%, Engineer and Security 25% / 60%. Normal rerolls
  cost 25 Coins. Lucky is a free Studio simulation labeled TEST; published
  clients show COMING SOON until the shop sells Lucky Rerolls. Owned classes
  equip regardless of stock.
- Rescues pay 15 Coins per eligible participant; the one-time tutorial
  reward remains 50.
- **Earning pace** ([economy-rebalance](specs/economy-rebalance.md), approved
  2026-11-22): run payouts were about halved and lobby freebies cut harder,
  so a Medic takes about six runs instead of three; class and coin pack prices
  stay matched (Medic = the 249 R$ Cargo Pod, all five paid classes = the
  999 R$ ISS Shipment). Opening a NEW Index card pays 5 Coins.
- **Void Crystals** — hard currency, scarce (think gems): daily rewards,
  quests, surviving 100 days; tiny amounts obtainable in-game
- **StarDrops shop** — Robux storefront; classes, pets, cosmetics
- **Classes** — permanent expedition perks; current lobby test values are above.
- **Game pass** — one strong weapon
- Status/retention: "coolest class" podium, donation + survival leaderboards,
  daily quests, AFK pit (Void Crystal trickle)

## Build phases

- **Phase 1 (NOW — gray boxes only):** ore spawning/mining, shield fuel loop,
  oxygen and hunger survival, health, sprint, ground food, hotbar + bag, item
  drag (touch first), astronaut rescue, day counter with win/lose, the completed
  basic lobby queue, and Raid Director v1.
- **Phase 2:** stranger playtests; iterate on the loop.
- **Phase 3:** contracted art (modeler, UI artist) replaces placeholders.
- **Phase 4:** expanded raid content and arrival vehicles, astronaut classes,
  crafting tiers, economy, monetization, beta.
- **Post-launch (v2 list — do not build early):** pets, podium, mutated
  animals, outfit customization, AFK pit, extra classes/astronaut variety,
  seasonal events.

Anything not listed in the current phase is out of scope. When in doubt, ask
the project lead instead of building.


Related system notes: [ShieldGenerator](systems/ShieldGenerator.md), [Oxygen](systems/Oxygen.md), [HungerSystem](systems/HungerSystem.md), [SprintSystem](systems/SprintSystem.md), [DayCycle](systems/DayCycle.md), [RunOpeningSystem](systems/RunOpeningSystem.md), [BraceletOnboardingSystem](systems/BraceletOnboardingSystem.md), [TutorialProgressSystem](systems/TutorialProgressSystem.md), [ClassSystem](systems/ClassSystem.md), [MiningSystem](systems/MiningSystem.md), [OreSpawner](systems/OreSpawner.md), [CraftingSystem](systems/CraftingSystem.md), [CraftingFlowSystem](systems/CraftingFlowSystem.md), [GrinderSystem](systems/GrinderSystem.md), [SackSystem](systems/SackSystem.md), [LoadoutSystem](systems/LoadoutSystem.md), [UpgradeSystem](systems/UpgradeSystem.md), [WorldItemSystem](systems/WorldItemSystem.md), [RescueSystem](systems/RescueSystem.md), [EnemySystem](systems/EnemySystem.md), [MeleeSystem](systems/MeleeSystem.md), [RangedWeaponSystem](systems/RangedWeaponSystem.md), [RaidDirector](systems/RaidDirector.md), [CameraMode](systems/CameraMode.md), [HelmetPresentation](systems/HelmetPresentation.md).
