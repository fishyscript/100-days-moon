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
- Players regain oxygen inside the dome
- Each of the five generator levels has its own high-fidelity lunar-industrial
  model. Only the current level is present in the map at runtime.
- The models use their authored cyan/blue energy cores and lights; the retired
  floating-crystal, rotor, and six-bar placeholder presentation is not used.
- Generator level gates workbench tiers (see Crafting)

### Oxygen
- Each player has a personal O2 tank; depletes at a universal rate outside
  the dome, regenerates inside it
- At zero oxygen, health drains rapidly until the player reaches air or dies
- Some classes may deplete slower
- All rates in `GameConfig` — never inline

### Hunger, health, and sprint
- Hunger depletes throughout an active run. Sprinting is unlimited, but moving
  while sprinting accelerates hunger loss.
- Empty hunger disables sprint and causes periodic health damage.
- Physical food found in the world restores hunger. Food can be consumed
  directly or transported in a sack, but it is not a hotbar item.
- All drain, movement, restoration, warning, and damage values live in
  `GameConfig`; the server owns the authoritative state.

### Mining
- Nine resources spawn from authored node models: Coal, Iron, Silver, Bismuth,
  Gold, Crimsonite, Rosalite, Veridite, and Lunacite.
- Surface, Cave, Crater, and Deep Crater pools determine material rarity. The
  four generated surface regions share one pool; generator levels still gate
  all seven runtime region markers. Their seeded placements are rebuilt before
  the ore spawner initializes.
- Nodes begin as Large, Medium, or Small. Every size has 75 health. Breaking a
  Large node drops one Fragment and replaces it with Medium; breaking Medium
  drops two Fragments and replaces it with Small; breaking Small drops one
  Fragment plus the final Chunks and begins the normal respawn timer.
- A node keeps one stable identity, ground anchor, and region slot while it
  degrades. Material rarity changes selection probability, not mining time.
- Fragments and Chunks are physical server-created world items. They use the
  existing drag, sack, expiry, drop, and death-spill flow.
- Every metal pickup fuels the shield at its configured value, while crystals
  have zero fuel. All Fragment and Chunk pickups are accepted by the grinder.
- All mining balance and authored asset mappings live under `GameConfig.MINING`.

### Astronaut rescues
- Five stranded-astronaut markers are generated from configured POI sockets for
  each seeded run. Holding an astronaut's Rescue prompt ragdolls them so any
  teammate can physically transport them or store them in one sack slot.
- Releasing a rescued astronaut inside the active shield restores them. They
  then idle and pathfind around the current shield area, with at most three
  astronauts walking at once.
- Each delivered astronaut awards every connected run participant 50 pending
  StarDust and adds +1 to every completed real-day advance. Three delivered
  astronauts therefore make the day counter advance by four per cycle.
- All astronauts are identical in the first pass. Later variants can provide
  perks inside the bubble (Medic: faster healing; Mechanic: auto-repairs
  machines when resources suffice; etc.).

### Alien raids
- Raids are the pressure that forces defense upgrades and progression.
- A normal day lasts 120 seconds. `FirstContact` begins only when the
  authoritative day advances from day 1 to day 2, approximately 120 seconds
  after a normal run starts; no raid begins during day 1.
- Raid Director v1 schedules SwordAlien attacks on days 2, 10, 20, 35, 50,
  70, 85, and 95. Later raids add more waves and raise the simultaneous-enemy
  cap.
- The server owns the schedule, party-size scaling, deployment, wave completion,
  and cleanup. Clients only render replicated warning, drop, active-wave,
  intermission, cleared, and aborted presentation states.
- V1 keeps six authored perimeter markers as candidate fronts, but each raid
  snapshots one primary direction and, when a wave needs multiple groups, one
  opposite secondary direction. Every wave and retry stays on those same
  fronts. The markers supply direction only; each wave projects them to a
  configured distance for the current shield level so early raids do not begin
  at the level-five perimeter. Scaled counts are divided into balanced groups
  of at most three, and each group receives one arrival cue before its members
  deploy one at a time across randomized, separated ground positions.
- The reusable temporary `RaidDrop` presentation is tracked in
  [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md). Moon rovers, ships,
  additional enemy types, and cinematic arrivals can replace that presentation
  without changing the raid lifecycle.
- SwordAliens remove three raw shield units per successful shield strike.

### Crafting
- **Material processor:** every Fragment produces one unit of its matching
  crafting material, while every Chunk produces three. The crafting hologram
  shows all nine material balances in a touch-friendly horizontal resource
  strip; recipes only spend the materials listed in their configured costs.
- **Workbench**: spends refined materials to craft items; tier locked to
  shield generator level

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
