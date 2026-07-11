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

- **Lobby place** — all players spawn here. Parties (max 5), queue system, shops,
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
- Consumes fuel (refined ore/oil); projects a dome ("bubble") over the base
- Dome collapses if fuel runs out — air and defense both gone
- Players regain oxygen inside the dome
- Model has a blue flame core that lights the base
- Generator level gates workbench tiers (see Crafting)

### Oxygen
- Each player has a personal O2 tank; depletes at a universal rate outside
  the dome, regenerates inside it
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
- Ore spawns as **nodes**: a rock shell that falls away when mined, revealing
  the ore beneath (occasionally a capsule/remnant of past astronauts instead)
- Rarer ores have subtle highlight VFX on the node
- **Caves** hold rarer/larger deposits
- **Meteor crater**: concentrated rare ore in the impact bowl, with a special
  chest in the center rocks

### Astronaut rescues
- Lost astronauts can be found and rescued; each adds a per-day bonus
- Each has a perk active inside the bubble (Medic: faster healing;
  Mechanic: auto-repairs machines when resources suffice; etc.)
- Rescued astronauts sit on rocks around the shield generator flame

### Alien raids
- Escalating attacks; arrive in moon rovers and ships
- The pressure that forces defense upgrades and progression

### Crafting
- **Material processor**: drop raw ore in → refined material counts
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
  drag (touch first), day counter with win/lose, basic lobby queue.
- **Phase 2:** stranger playtests; iterate on the loop.
- **Phase 3:** contracted art (modeler, UI artist) replaces placeholders.
- **Phase 4:** raids, astronauts, crafting tiers, economy, monetization, beta.
- **Post-launch (v2 list — do not build early):** pets, podium, mutated
  animals, outfit customization, AFK pit, extra classes/astronaut variety,
  seasonal events.

Anything not listed in the current phase is out of scope. When in doubt, ask
the project lead instead of building.
