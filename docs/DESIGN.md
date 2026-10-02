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
- Dome collapses if fuel runs out — air and defense both gone
- After depletion or destruction, normal fuel must complete a separate restart
  charge equal to the 50-raw onboarding requirement. Partial charge grants no
  air or protection and does not drain. At 100%, power returns at the same
  generator level with 20% fuel. This also applies at level 5: passive
  regeneration cannot revive a broken shield, but resumes after restart.
  Existing class fuel-credit bonuses apply just as they do during onboarding.
- Players regain oxygen inside the dome
- A new run opens at onboarding level 0 with 0% fuel and no dome. Partial
  onboarding fuel remains stored but cannot activate the shield. Accumulating
  50 raw fuel completes startup, advances the generator to active level 1, and
  seeds that level at 50%. Level 1 then uses its normal 100-raw requirement;
  later upgrades retain their configured requirements and also begin at 50%.
- Each of the five generator levels has its own high-fidelity lunar-industrial
  model. Only the current level is present in the map at runtime.
- The authored shield-startup cue plays once for every authoritative generator
  level increase. Restoring power at the same level retains that cue, while
  initial replication and duplicate state publications do not replay it.
- The models use their authored cyan/blue energy cores and lights; the retired
  floating-crystal, rotor, and six-bar placeholder presentation is not used.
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

Before the opening generator charge is complete, a separate invisible,
player-only ring uses the inactive level-1 shield radius (48 studs). It confines
the crew only during Blackout and Restore Generator, then disappears as soon as
Preparation begins; the configured fallback fuel offsets remain reachable while
generated ore stays outside the startup area.

- Terrain reaches a playable 272-stud radius first, then streams outer bands.
  A reveal level is authoritative only after its Terrain, POI state, chamber,
  exact resource deposits, gameplay markers, and critical decoration are
  ready. Generator fuel is never consumed to expose an unfinished band.
- Resource clues describe geology rather than marking every deposit. The camp
  remains the strong cyan home landmark; difficulty comes from travel, danger,
  scarcity, and return pressure rather than pixel hunting.

Four additional expedition sites spawn once each: Buried Research Habitat and
Broken Ridge Relay in level 4, Broken Mass Driver and Crimson Containment Site
in level 5. They use existing Sword/Rifle Alien encounters, finite food/battery
loot, independent collision and three visual detail levels. Existing ten
astronaut rescues and two chambers remain unchanged.

### Oxygen
- Each player has a personal O2 tank; depletes at a universal rate outside
  the dome, regenerates inside it
- The base tank capacity is 45, and each run or character recovery starts with
  45 units. Oxygen depletion is 20% slower while that player's tutorial is
  active.
- Oxygen capacity upgrades are fabricated in exact order during a run:
  45 base, then 90, 165, and 300 maximum oxygen. Using one changes only the
  maximum; current oxygen continues draining or regenerating naturally.
- Required-content placement reserves round-trip reach for the implemented
  300-unit final capacity.
- Oxygen and hunger are protected during Blackout, Restore Generator, and the
  fixed Preparation phase. Normal survival pressure begins with First Contact;
  the central camp remains low-gravity until the level-0 startup charge is
  complete.
- At 25% oxygen or below, the existing oxygen meter pulses red and shows explicit
  low/depleted text; the authored suit warning loop remains active. Reduced HUD
  motion uses a steady warning. There is no separate oxygen warning frame.
- The first shield collapse during First Contact gives each living participant
  one announced emergency reserve: a full tank and 30 seconds without oxygen
  drain. It cannot refill on repeated collapses or activate in later raids.
  Three nearby emergency fuel cells provide 60 raw fuel toward the 50-raw
  restart. Nearby enemies still block intake; guidance changes from clearing
  aliens to refueling once that restriction clears.
- At zero oxygen, health drains at 15 damage per second until the player reaches
  air or dies, giving a full-health player about 6.7 seconds to recover.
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
- The renewable food loop is the camp's Organic Processor. It accepts finite
  Carbon Cores, enemy corpses, and Coal as carbon feedstock, then spends ten
  stored fuel every 30 seconds to produce a `Lunar_MRE`. Up to six unclaimed
  MREs stack vertically at the authored output attachment; production pauses
  when the rack is full or fuel is insufficient.
- The processor is server-authoritative. Its authored `Visible` column mirrors
  stored fuel from zero to its 120-fuel capacity, and MREs use the standard
  world-item, bracelet-storage, and hunger contracts. `Lunar_MRE` restores 35 hunger.
- The Organic Processor cannot accept fuel or produce MREs while the shield is
  unpowered. Existing finished outputs remain ordinary world items.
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
- Carbon meteorites are a separate finite organic-resource family. Their five
  authored shell sections each take one normal Pickaxe hit; the fifth releases
  one large draggable `CarbonCore` for the Organic Processor. Carbon meteorites
  use deterministic region placement and never respawn.

### Run equipment upgrades
- Players start each run with the base Pickaxe in hotbar slot 1 and the
  `LunarBraceletT1` storage tool in slot 2. Bracelet capacities are 5, 10, and
  15 objects across tiers 1-3.
- The fabricator unlocks `LunarTechPickaxeT2` and Oxygen T1 at shield level 1;
  Bracelet T2, Pickaxe T3, and Oxygen T2 at level 2; and Bracelet T3, Pickaxe
  T4, and Oxygen T3 at level 3. Each temporary release recipe costs one Coal.
- An upgrade can be used only while its exact previous tier is owned. Duplicate
  use and tier skipping are rejected on the server. Bracelet and pickaxe tools
  replace the prior tier in the same slot; oxygen capacity items are consumed.

### Astronaut rescues
- Five stranded-astronaut markers are generated from configured POI sockets for
  each seeded run. Holding an astronaut's Rescue prompt ragdolls them so any
  teammate can physically transport them or store them in one bracelet slot.
- Releasing a rescued astronaut inside the active shield restores them. They
  then idle and pathfind around the current shield area, with at most three
  astronauts walking at once.
- Each delivered astronaut awards every connected run participant 50 pending
  StarDust and adds +1 to every completed real-day advance. Three delivered
  astronauts therefore make the day counter advance by four per cycle.
- First-run training does not require an astronaut rescue and never reveals an
  undiscovered astronaut location. The persistent Field Manual explains the
  search, carry/store, and shield-return loop without a highlight, distance, or
  offscreen arrow.
- All astronauts are identical in the first pass. Later variants can provide
  perks inside the bubble (Medic: faster healing; Mechanic: auto-repairs
  machines when resources suffice; etc.).

### Alien raids
- Raids are the pressure that forces defense upgrades and progression.
- Day 1 is the shared run opening, not a normal 120-second day. Once generator
  startup succeeds, every crew receives the same fixed 60-second Preparation
  countdown. Player progress never delays it. At ten seconds remaining, every
  living player without a weapon receives and equips a Space Knife that remains
  for the run. Ready crafted weapons are collected first, and a weapon received
  from a teammate also counts. This is checked again when First Contact begins;
  occupied hotbar slots are never overwritten. Passive generator fuel drain
  pauses during Preparation, preserving the first fight's fuel budget.
- First Contact starts at the end of Preparation. Its existing warning and
  deployment path still provides the configured warning-plus-drop lead before
  the first hostile model. Clearing it completes the opening and advances the
  shared clock to day 2; normal 120-second days begin from there.
- Three server-timed, noncombat beats foreshadow contact: a distant screech ten
  seconds before warning, motion/radio interference five seconds before, and a
  client-only primitive silhouette one second before. The silhouette points
  toward the actual First Contact approach.
- After First Contact, Raid Director v1 schedules one attack after every second
  completed normal day cycle. The opening day-1-to-day-2 transition does not
  count, so the first normal cycle is quiet and the next one triggers a raid.
  Cadence follows elapsed cycles rather than the displayed day number, so
  astronaut day bonuses cannot skip or multiply raids.
- Recurring raids use the latest configured difficulty for the displayed day;
  the day-10 definition is the baseline before its marker. First Contact and
  the baseline remain SwordAlien-only,
  and recurring raids from the day-20 difficulty onward mix both types.

| Difficulty marker | Wave compositions (Sword / Rifle) |
| ---: | --- |
| First Contact | 1 / 0, 2 / 0 |
| Baseline / day 10 | 3 / 0, 3 / 0 |
| 20 | 2 / 1, 3 / 1 |
| 35 | 2 / 1, 3 / 1, 3 / 1 |
| 50 | 3 / 1, 3 / 1, 4 / 1 |
| 70 | 3 / 1, 4 / 1, 4 / 2 |
| 85 | 4 / 1, 4 / 2, 5 / 2 |
| 95 | 4 / 2, 5 / 2, 5 / 3 |

- The server owns the schedule, party-size scaling, cinematic timeline,
  deployment, wave completion, and cleanup. Clients only render replicated
  cinematic, drop, active-wave, intermission, cleared, and aborted
  presentation states.
- First Contact uses one approach for both waves. The second wave waits for the
  first wave to be defeated and the existing intermission to finish. Party
  scaling still applies; no individual crafting or hit requirement delays a crew.
- First Contact guidance follows the actual carrier approach during warning,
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
- At warning time, the server publishes one revisioned, absolute-time cinematic
  plan containing every `UFOSmall` carrier front the raid will use. Every
  connected run participant sees the same serial sequence: gameplay UI and
  controls are suspended under a black fade, a client-owned cinematic camera
  visits each front, and each carrier sweeps in along its curved,
  sigmoid-timed path before deploying its rotating tractor beam. The final
  black transition restores the participant's current gameplay or spectator
  camera and exact UI state before the server permits deployment. The sequence
  is data-driven for any configured carrier count, late clients seek the active
  shot instead of replaying expired arrivals, and no client acknowledgement can
  delay or accelerate combat.
- Oxygen and hunger drain pause while the mandatory raid cinematic owns player
  control. The server releases active crafting/item-drag leases, clears sprint,
  and anchors each living participant's character root for the same interval;
  server gameplay requests are rejected until the root is restored.
  The cinematic lasts at least the existing warning duration, so First Contact
  retains its warning-plus-drop hostile timing floor. Carrier visuals remain
  client-local and cosmetic; UFO state never determines enemy creation, damage,
  placement, or raid completion.
- The reusable temporary `RaidDrop` presentation is tracked in
  [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md). Moon rovers, ships,
  additional enemy types, and cinematic arrivals can replace that presentation
  without changing the raid lifecycle.
- SwordAliens remove three raw shield units per successful shield strike.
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
- The current RifleAlien is a temporary R6 body using the default R6 movement
  and tool-hold animations. Custom art and firing animations may replace that
  presentation later without changing the ranged-combat contract.

### Combat V2 baseline

- Every pickaxe tier doubles as a permanent fallback melee tool: 15 damage per
  0.9 seconds, using the existing mining swing and shared server melee validation.
  Ore targets retain mining behavior; enemy targets use melee, with a STRIKE
  action on touch. The opening's emergency Space Knife is also permanent for
  that run; it is not removed after First Contact.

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
  crafting material, while every Chunk produces two. The crafting hologram
  shows all nine team-wide material balances in a touch-friendly horizontal
  resource strip; every crew member contributes to and crafts atomically from
  the same server-owned pool, and recipes only spend their configured costs.
- **Workbench**: spends refined materials to craft items; tier locked to
  shield generator level and unavailable whenever the shield is unpowered. The
  shared opening does not lock the catalog or wait for a specific crafted item;
  the permanent pickaxe protects the fixed combat start. Its output slot becomes free
  as soon as the finished item is successfully grabbed; that exact player keeps
  the drag lease until release, then the dropped output becomes an ordinary
  team pickup. Grab alone does not count as true equipment collection for
  onboarding analytics. Recipe cards remain absent throughout the hologram's
  opening tween, then populate in catalog order with a short visual stagger.
  Entering the hologram keeps the authoritative character at the console while only that player's
  client presents their rig at `DELETERIG`, restoring the local presentation
  immediately when the menu closes.

### Shared run opening and adaptive onboarding

- Every expedition uses the same authoritative phase sequence for the whole
  crew: Blackout -> Restore Generator -> Preparation -> First Contact -> Normal
  Run. This shared opening is gameplay, so returning players do not skip it.
- Blackout lasts one second. Restore Generator has no timer and ends only when
  the shared generator reaches active level 1. Four non-storable
  `EmergencyFuelCell` items spawn at 20 raw fuel each; any three meet the
  50-raw startup requirement and the fourth is deliberate loss protection.
- During Blackout and Restore Generator, the crew is confined inside the
  inactive 48-stud shield footprint and the Fabricator, Organic Processor, and
  Material Grinder remain unavailable. Both restrictions release when power is
  restored and Preparation begins.
- Day 1 and the operational Status HUD appear when power is restored and the
  fixed 60-second Preparation begins. First Contact resolution then plays the
  day-2 transition, advances to day 2, and enters Normal Run.
- Clearing First Contact records the player's lifetime completion milestone and
  grants the one-time 50 StarDust reward when still eligible. One aborted raid
  may retry; a second abort advances the run without granting completion so a
  presentation or deployment fault cannot deadlock the expedition.
- Personal guidance is adaptive, observational, and non-blocking. Accepted fuel,
  mining, processing, crafting, equipment, and combat actions can suppress or
  redirect help, but they never gate the shared phase sequence or authorize a
  reward. `GUIDE ME` is an explicit on/off switch, enabled by default. Turning
  it off clears instructions, coaching highlights, chevrons, and interaction
  pulses; re-enabling it uses the current situation. The choice survives UI
  remounts during that client session. The `?` button opens the manual separately.
- Preparation leaves the crew free to gather, craft, or explore. It does not
  coach players through crafting the same knife they receive as fallback.
- Opening recovery guidance can continue after victory until the shield is
  restored. Once safe, a 20-second hint explains that upgrading oxygen allows
  farther exploration while guidance is enabled. It stops at oxygen tier 1 or
  after its display window.
- At most one guidance cue and one target presentation are active at a time. A
  target can be highlighted or represented by an edge chevron, never both.
  Guidance teaches the contextual action and does not instruct or move the
  camera, joystick, or character movement controls.
- Opening status and resource discovery use compact, single-line notices.
  Discovering a resource shows its name without a search paragraph or generic
  field-update card. An active notice temporarily takes priority over coaching,
  keeping the mining view clear. Timers, threat status, vitals, and core item
  interaction controls remain available when guidance is off.
- V3 has no ordered mission checklist, tutorial recipe lock, skip flow, or
  replay expedition. Older completion/skip records and command numbers remain
  migration or rolling-deploy compatibility data only.
- One analytics system writes chronological opening milestones. Actual crafts
  and weapon acquisition sources are separate custom events, so a fallback or
  teammate weapon cannot imply a craft. First-hit timing begins when the first
  opening enemy spawns, and participation summaries include players with no hits.
  Timing, counts, and reserve duration are beta test values, not settled balance.

### Departure and lobby recap

- On a V3 route, leaving or disconnecting from an active expedition is immediate
  and final. The server freezes that player's earned run values, settles them by
  `runId`, and expires their route; there is no active-run rejoin window.
- The next lobby session presents an `EXPEDITION ENDED` recap with day reached,
  rescues, kills, StarDust earned, and the current balance. Party queueing stays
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

- **StarDust** — soft currency, earned in-game (think coins)
- **Void Crystals** — hard currency, scarce (think gems): daily rewards,
  quests, surviving 100 days; tiny amounts obtainable in-game
- **StarDrops shop** — Robux storefront; classes, pets, cosmetics
- **Classes** — purchasable perks (e.g. lower O2 drain); premium tiers gated
  by Void Crystals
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
