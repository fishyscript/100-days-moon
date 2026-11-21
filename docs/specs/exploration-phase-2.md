# Exploration phase 2: the Burrower, the Alien Nest and the Lava Tube

Status: **approved** by the human in chat on 2026-11-20 ("Approve, your picks"), with the
recommended answer to each open question: the Burrower crawls after the player (one new
Crawl clip), Bismuth as the Lava Tube's second ore, the Nest's Burrower guards wake at
18 studs, the enemy cap rises to 25 after a phone measurement, and a kill drops a full
rock's worth of ore (6, 4 or 2 items). The design was agreed
in chat on 2026-11-19: decisions 1–9 and two follow-ups in
[exploration-content](exploration-content.md#design-decisions-for-phases-2-and-3). This
spec adds the numbers, the server/client split and the build order. Written 2026-11-19 by
Claude from three code surveys (mining, enemies and raids, world generation), each cited
below.

## Goal

- Some ore rocks in the level-3 ring and beyond hide a **Burrower**. A small, irregular shake
  gives it away. Mining the rock sets it off. It erupts, dives and resurfaces near the player
  once or twice, and fights until killed. A kill drops extra ore.
- One **Alien Nest** per run in the level-4 ring. While it lives, rocks can be occupied.
  Destroying its core takes a fight that calls in reinforcements. It pays a Crimson cache,
  empties every rock and makes the next raid one tier easier.
- One **Lava Tube** per run in the level-3 ring: the first walk-in space. It holds an ore
  pocket with one occupied rock, an Expedition cache, a Data Tape, and a pocket of air that
  refills each player's oxygen once per run.

## What exists today

- **Ore rocks** are `OreNode` models in `Workspace.Runtime.OreNodes` (`OreSpawner.luau:1095`,
  :1770).
  - They're tagged `OreNode`, `MineableOre` and `OreReveal`, with `NodeId`, `OreType`,
    `Stage`, `Health`, `RegionId`, `RequiredGeneratorLevel` and other attributes (:1117-1145,
    :1178-1183).
  - Breaking a stage swaps in a new model with the same `NodeId`. Server-record fields carry
    across the swap (:1347-1377, :1357).
  - Rocks are finite per run (`MiningConfig.NODE_RESPAWN_ENABLED = false`); only infinite mode
    after day 100 brings them back.
  - A full rock drops 6, 4 or 2 items by starting size: Large for a Rich deposit, Medium for
    Standard, Small for Small (`OreSpawner.luau:1319-1345`, :174-178).
  - Level 3 adds Bismuth and Veridite, level 4 adds Gold and Lunacite, level 5 adds Crimsonite
    (`RegionCatalog.luau:14-100`).
  - The per-region `extraTag` (today only `MeteorOreNode`) is the model for marking a rock
    (:1180-1182).
- **Mining** comes in through `Packets.MiningRequest`.
  - It's validated in `MiningSystem.handleMiningRequest`: rate limit, tool, a 10-stud reach,
    a 120° cone and line of sight (`MiningSystem.luau:190-253`, :394-416, :481).
  - Then `applyAcceptedHit` calls `OreSpawner.TryDamage` (:418-479).
  - There's no first-hit event, but `validatedTarget.node` is available just before :437.
  - `MiningImpact` already reaches every other client with the `nodeId` (:337-345).
- **Enemies** are Humanoid models spawned by `EnemySystem.Spawn(type, cframe, options)`
  (`EnemySystem.luau:2909`; `EnemyFactory.luau:327-396`).
  - They move with `MoveTo`, or pathfinding when the line is blocked (:1580-1715).
  - `EnemyState` is a string set from one if/else chain (:2281-2477).
  - All damage goes through `EnemySystem.Damage` (:2949-3002). There's no damage multiplier
    and no invulnerability.
  - Animation slots are fixed (idle, walk, jump, fall, attack), loaded from asset IDs
    (:608-648). Death stops every track and ragdolls (:2653-2656).
  - The rig install tool accepts only R15 and R6 (`tools/model-install/enemy_install_common.luau:134-135`),
    so the Burrower's `creature-rig-1` won't pass.
  - The only area damage to players is meteors (`MeteorShowerSystem.luau:325-362`).
- **Enemy budgets:** the global cap is 19 = raid 12 + POI guards 4 + beacon 3
  (`GameConfig.luau:1313-1316`). Each source enforces its own budget. POI guards spawn once,
  with no reinforcements (`POIEncounterSystem.luau:156-189`).
- **The raid drop effect** is published by a private `RaidArrival.publishDrop` through
  Workspace attributes (`RaidArrival.luau:350-358`). The client plays it only during a raid
  (`RaidPresentationController.luau:773-787`).
- **Raid tiers:** `RaidDirector.getRecurringDifficulty` picks the last tier whose day has
  been reached (`RaidDirector.luau:926-936`). Tiers run Scouts (day 3) → Probes (7) → … →
  LastStand (95) (`GameConfig.luau:1983-2102`).
- **Sites:**
  - `POICatalog.MAX_TOTAL` is 17 across 9 types. A hosted type needs one host formation per
    site (`MapGenerationValidator.luau:2119-2124`).
  - The generation version is part of every world digest (`WorldManifestBuilderV3.luau:7009-7016`).
  - The Crashed Probe's custom camp-ring placement is Probe-specific
    (`MapGenerationValidator.luau:2098-2118`).
  - Two caves are carved today, at most one per level. The level-3 one sits under the first
    Abandoned Drill Site (`WorldManifestBuilderV3.luau:4790-4811`), and no cave may cross another
    site (`SubsurfaceCarver.luau:327`).
  - POI V4 models allow 40 objects and 40 colliders (`docs/assets/poi-v4.md:39-42`).
  - No walk-in interior exists yet.
- **Caches:** `ExpeditionCache` and `CrimsonCache` exist (`CacheCatalog.luau:106-157`). A
  site's cache spawns Sealed at its `Loot_01` socket once the site's level is reached, and a
  tape is granted when it's opened (`POILootSystem.luau:273-280`; `TapeSystem.luau:69`).
  Every enabled site type needs a tape or an exclusion, or loading fails
  (`TapeRules.luau:106-114`).
- **Oxygen:** it refills only inside the dome (`Oxygen.luau:155-217`). There's no refill API.
- **Gold first appears at level 4** (`ResourceCatalog.luau:78`).

## The Burrower

### Where, and how many

- **Which rocks:** ore-deposit rocks at level 3 or higher, except meteor, transient and
  opening rocks.
- **The roll:** each rock rolls `BURROWER.OCCUPIED_CHANCE` (0.12) when its region activates,
  seeded from the map seed and its `NodeId`, so a run is reproducible.
- **The cap:** at most `BURROWER.MAX_OCCUPIED` (6) rocks are occupied at once.
- **The Nest gate:** rocks are occupied only while the Alien Nest lives. Destroying it clears
  every mark.
- **The mark** is a server-record field. It's also replicated as a `BurrowerRock` tag and a
  `BurrowerOccupied` attribute, re-applied on every stage swap, for the client's tell. An
  exploiter could read it, but the shake already shows the same thing.
- **Cost while hidden:** a hidden Burrower is only that mark. No model and no budget until it
  erupts.

### The tell (client)

- An occupied rock shakes slightly every 4–7 s (jittered), with a small amplitude (about 0.08
  studs, 0.25 s).
- A wisp of dust rises at its base.
- A quiet scrape plays, heard only within about 12 studs.
- Nothing on the HUD and no outline. The tween moves only the rock's visual parts, never the
  `GameplayCollider`.

### The fight (server)

| State | What happens | Exit |
|---|---|---|
| **Hidden** | A mark on the rock | The first pickaxe hit (any player). Walking past never triggers it. |
| **Windup** | The rock shakes hard for 1.2 s (`BurrowerWindupAt` attribute; the client also uses `MiningImpact`). The hit itself mines as normal. | The Burrower spawns at the rock's base. If the budget is full, the rock goes back to Hidden and the next hit tries again. |
| **Erupt** | Erupt clip; 30 damage within 6 studs on its `Strike` marker | Exposed |
| **Exposed** | 3 s dazed; takes ×2 damage | Contact (a player within 12 studs): Dive while dives remain, otherwise Fight. Nobody near: Relocate. |
| **Dive** | DigAway clip, then the model travels underground toward the nearest player at 14 studs/s for at most 3 s. A dust trail runs along the surface. Can't be hit. | Surfaces 3–5 studs from the player |
| **Bulge** | 1.2 s ground bulge with dust and a rumble at the spot. Can't be hit. | Erupt |
| **Fight** | Above ground until killed: bite (15 damage, 5.5 reach, every 1.6 s); see open question 1 | Death; or Relocate if every player is beyond 25 studs for 3 s |
| **Relocate** | DigAway, then it marks the nearest unmined, unoccupied eligible rock within 60 studs (or its own rock if still standing), carrying its extra ore. The model despawns. | Hidden, in the new rock |

- **Dives:** 1 or 2 per encounter, rolled when it erupts.
- **Health:** 120. Its health carries through a relocation.
- **The eruption** can't kill a player from full health (30 of 100).
- **Raids:** Burrowers never come with raids. A rock mined during a raid still goes off.
- **Kill:** the normal rewards apply: fuel corpse, Defeat quests, kill count and Index. It also
  drops extra ore at the body through `WorldItemSystem.SpawnItem`: a full rock's worth of
  that rock's ore (6, 4 or 2 items by the rock's starting size; open question 5), within world-item capacity.
- **Movement:** the server holds the HumanoidRootPart at ground level and anchors it while
  Hidden, Dive or Bulge. It moves the root itself underground. The clips' vertical root motion
  (BuriedIdle, DigAway) plays on the `Root` joint, as authored (`docs/assets/burrower.md`).

### EnemySystem changes

- A `BurrowerAlien` type in `ENEMIES`, with a Burrower branch early in `updateAliveRecord`,
  the way the Sapper's latch and the objective target were added.
- **A damage rule in `Damage`:** ×2 while Exposed. 0 while Dive or Bulge, with no hit marker.
- **New animation slots** (erupt, exposed, dig, bulge, bite, death, and crawl if chosen).
  Placeholders are allowed for jump and fall, and there's no weapon-handle rule for this type.
- **A Death clip** for this type instead of the ragdoll.
- **A player-area damage helper**, shared with meteors where it fits.

## The Alien Nest

- **Site:** `AlienNest`, one per run, level-4 ring, hosted like the other level-4 sites.
- **Model:** a nest mound with sockets:
  - `Core`: the target to destroy, with its own glow.
  - `Guard_01..03`.
  - `Drop_01..04`: landing spots.
  - `Loot_01`.
- **Guards:**
  - Two Burrowers wait buried at guard sockets. They wake when a player comes within 18 studs
    of the core (guards, not rocks; open question 3), then fight as above. They have no dives
    and never relocate.
  - One Rifle Alien stands guard, as POI guards do.
- **Reinforcements:**
  - Each Nest alien killed calls in one more 2.5 s later. It lands at a drop socket with the
    raid drop effect, without the cutscene.
  - Types come from the current day's raid tier, without Sappers (they only go for the
    generator).
  - They stop when the core dies, or when 6 + 2 per extra crew member have landed.
  - At most 4 Nest aliens are alive at once, from the Nest's own budget.
  - Kills pay normal rewards. The cap stops farming.
- **The core:** 300 health. It's an inert enemy type (`NestCore`) with no movement, no attack
  and no kill rewards. Melee, rifles, health bars and hit feedback then work as they already
  do, with no new hit path.
- **When the core dies:**
  - A Crimson cache appears at `Loot_01`. The Nest's tape is granted when it's opened.
  - Every occupied rock on the map goes quiet. Burrowers already above ground keep fighting.
  - The next recurring raid uses the previous tier, never below Scouts. It's used once
    (`RaidDirector`, at `getRecurringDifficulty`).
  - The crew gets a notice: "Nest destroyed. The ground goes quiet, and the next raid will
    be lighter."
- **Drop effect outside raids:** a small `NestArrival` publisher with its own attributes. The
  client plays `RaidLanding` and its sound at the spot. No camera kick, and no lighting sweep
  unless the player is within 40 studs.

## The Lava Tube

- **Site:** `LavaTube`, one per run, level-3 ring, hosted like the other sites. It must keep
  clear of the drill site's cave.
- **Model:** a self-contained hard-surface rock kit: entrance, straight, bend and end chamber.
  It's about 50–60 studs long and 10 studs high inside, within the POI V4 budget.
- **Ore pocket:**
  - Six fixed ore sockets, registered as site-bound deposits like the cave chambers'
    `buildChamberResources`.
  - Veridite plus a second ore (open question 2).
  - One rock is always occupied while the Nest lives, and it doesn't count toward
    `MAX_OCCUPIED`.
- **Cache and tape:** an Expedition cache at `Loot_01`, Sealed until level 3. The tube's tape
  is granted when the cache is opened.
- **Air pocket:**
  - A vent at the far end, with an `AirPocket` zone of radius 6.
  - The server checks positions every 0.5 s. A player inside gets their oxygen refilled to
    full once per run, through a new `Oxygen.Refill(player)`, with the existing
    `oxygen_refill` cue.
  - A per-player attribute tells that player's client to dim the vent once they've used it.
- **The dark:** the camera flashlight lights the way. A Flare lights the whole chamber. No
  lighting zones.
- **Camera:** the third-person camera must work inside on a phone. Check the game's camera
  against the roof early (risk).

## World generation

- **Both sites in one change**, behind `ExplorationPhase2Config.SITES_ENABLED`, which switches
  together:
  - their counts;
  - their tapes;
  - the world versions (generation 17 / asset set 10 on).
- **Totals:** `MAX_TOTAL` goes from 17 to 19.
- **Placement:** the hosted path first. If host formations can't fit them on every seed, the
  fallback is a custom placement on the Probe's pattern.
- **Placeholders:** the sites start with code-built placeholders, so generation and the sweep
  can be checked before the models exist.
- **Checks:**
  - The offline manifest sweep, once: seeds 1–100 at party sizes 1 and 6. Zero new failures
    against the flag off.
  - Then a targeted Studio set of about 10 seeds.
  - I'll give the time for each before starting it.
  - `MapGenerationTests`' pinned digest stays the human's to update.

## Server / client split

- **Server:**
  - rock marks and rolls;
  - the Burrower's states, movement, damage and rewards;
  - Nest guards, reinforcements, the core, and clearing the rocks;
  - raid relief;
  - the air pocket and the refill;
  - caches and tapes.
- **Client:**
  - the rock shake, dust and scrape;
  - the hard windup shake (from `MiningImpact` and `BurrowerWindupAt`);
  - the dust trail and bulge;
  - the eruption burst;
  - Nest landings;
  - the core's damage glow;
  - the vent's state per player.

## Remotes

None new.
- Mining uses `MiningRequest`, with its existing validation.
- Hits on the core use the existing melee and rifle paths against an enemy.
- The air pocket is detected on the server.
- Caches use their existing prompts.

## Data saved

- An Index entry for the Burrower.
- Two tapes (Lava Tube, Nest), each with its own once-only Coins grant.
- Nothing else: rock marks, the Nest, raid relief and air-pocket use are per run.

## Config keys (new)

- **`ENEMIES.BurrowerAlien` and `ENEMIES.NestCore`.**
- **`BURROWER.*`:**
  - `OCCUPIED_CHANCE`, `MAX_OCCUPIED`, `MIN_LEVEL`
  - the tell's timing and amplitude
  - windup, erupt damage and radius, exposed time and multiplier
  - dive count, speed and time
  - bite numbers
  - contact, run-away and relocate radii
  - `BUDGET` (2)
- **`NEST.*`:**
  - core health and wake radius
  - reinforcement delay, base total and per extra player
  - `BUDGET` (4)
  - raid relief tiers (1)
- **`LAVA_TUBE.*`:** air-pocket radius and check interval.
- **`ENEMIES.GLOBAL_LIVING_CAP`:** 19 → 25 (open question 4).
- **POI definitions** for both sites; **`TapeCatalog`** entries; **`ExplorationPhase2Config`**.
- **Debug commands:**
  - `OccupyNearestRock`: marks the nearest eligible rock near the first player.
  - `GoToSite:<type>`.
  - `DestroyNestCore`.
  - `NestStatus`.

## Analytics

- `BurrowerEncounter`: outcome (killed, escaped, player died), dives used.
- `NestDestroyed`: day, crew size, reinforcements landed.
- `AirPocketUsed`.
- `PlayerDeath` gets the cause `Burrower`.
- Site visits are already counted by `SiteVisited`.

## Art and sound

- **Burrower:**
  - a Roblox export of its rig: Motor6Ds, a HumanoidRootPart, and a creature exporter
    modelled on the alien kit's `anim.py`;
  - its seven clips uploaded as animations;
  - a Crawl clip if chosen;
  - a lobby Index model.
- **Nest mound:** organic. I write the reference prompts and the human generates the mesh.
  The core is a separate glowing part.
- **Lava Tube kit:** scripted in Blender, with a sample for the human's look before the full
  build.
- **Effects:**
  - the rock's dust wisp;
  - a crack-and-debris burst;
  - the dust trail;
  - the ground bulge;
  - the core's hit and destroy;
  - the vent's air.
- **Sounds:**
  - rock scrape (quiet);
  - windup rumble;
  - eruption;
  - bite;
  - Burrower hurt and death;
  - dig;
  - core hit and core destroyed;
  - vent hiss.

## Build order

Each step is its own commit, with its own checks and review:

1. **Burrower export and install.** The human uploads the clips and the model.
2. **The Burrower's behaviour and the rock tell**, behind `BURROWER.ENABLED`. The Nest gate
   reads "alive" until the Nest exists. Debug commands; Studio check.
3. **Both sites in world generation**, with placeholders, behind the sites flag. Sweep.
4. **The Nest fight:** core, guards, reinforcements, clearing the rocks, raid relief. Studio
   check.
5. **The Lava Tube's contents:** ore pocket, cache, air pocket. Studio check.
6. **Tapes, Index, analytics and sounds.** Real models in. Flags on. Acceptance pass.

## Acceptance checks (playtest, including touch)

1. **Rocks:**
   - occupied only at level 3 and beyond, at most 6 on the map;
   - the shake reads on a phone at 15 studs, but isn't obvious;
   - the scrape is heard only up close.
2. **Trigger:**
   - walking past or standing by a rock never triggers it;
   - the first pickaxe hit, from the touch button too, gives a 1.2 s hard shake, then 30
     damage within 6 studs;
   - a full-health player survives.
3. **Damage:** double while Exposed; none and no hit marker while underground.
4. **The fight:** it dives once or twice with a dust trail and a bulge before each eruption,
   then fights above ground until killed.
5. **Running away:** past 25 studs it moves into another nearby rock, which starts shaking.
   Killing it later still drops its extra ore.
6. **A kill:** extra ore of the rock's type at the body, plus a fuel corpse, quest progress
   and an Index entry.
7. **A full budget:** the rock keeps shaking and doesn't erupt.
8. **The Nest:**
   - two Burrowers wake at 18 studs and the Rifle Alien guards;
   - each kill calls in an alien with the drop effect and no cutscene, up to the total;
   - the core takes 300 damage;
   - destroying it pays a Crimson cache with the tape, quiets every rock, and the next raid is
     one tier lower.
9. **The Lava Tube:**
   - it's walkable on a phone with the camera inside;
   - one rock in the pocket is occupied;
   - it holds an Expedition cache and a tape;
   - the air pocket refills oxygen to full once per player per run.
10. **Two clients:**
    - both see the shake and the eruption;
    - the air pocket is per player;
    - Nest kills by either player count.
11. **World generation:** the offline sweep shows zero new failures, and the Studio seeds
    build.
12. **No new errors or warnings.** The test phone's frame rate in the Nest fight is recorded.

## Risks

- **Phone performance.** The enemy cap rises to 25, and nothing about it has been measured.
  The Nest fight is the worst case: up to 4 Nest aliens, possibly 2 ambush Burrowers, POI
  guards, and a raid at camp. The knowledge base puts the trouble at about 30–40 moving
  Humanoids on a 2–4 GB Android phone. Measure before the flags go on.
- **The rig and animation pipeline is new work.** The install tool is R15/R6 only, and
  EnemySystem's animation slots are fixed.
- **World generation is the costliest step**, as the Probe showed. Host formations, the drill
  cave and keep-outs could fail on some seeds.
- **The camera inside the Lava Tube** is untested in this game.
- **Fuel:** a Burrower's corpse adds fuel, which is already over-supplied (direction report C1).

## Open questions

1. **Above ground, does the Burrower chase?**
   - **(recommended)** Crawl after the player, leashed to 30 studs of its rock. This needs one
     new Crawl clip.
   - Or stay put and bite anything in reach. Then a player with a rifle can kill it safely.
2. **The Lava Tube's second ore:**
   - **(recommended)** Bismuth, which keeps the order that Gold first appears at level 4.
   - Or Gold as designed, an early treat that breaks that order.
3. **The Nest's Burrower guards wake when a player comes close,** not when mined, since they're
   guarding. All right?
4. **Raise the enemy cap from 19 to 25** (ambush 2 + Nest 4), with a phone measurement before
   the flags go on?
5. **Extra ore on a kill:** a full rock's worth of that rock's ore, 6, 4 or 2 items by size?

## As built

### Step 2: the Burrower's behaviour and the rock tell (2026-11-20)

The full record is in [BurrowerSystem](../systems/BurrowerSystem.md). Differences from the text
above:

- **A separate system, not a branch in EnemySystem's AI.** `BurrowerSystem` drives the buried,
  erupting, dazed, diving, surfacing and retreating states through
  `EnemySystem.SetExternalControl`. Above ground it hands the Burrower back to the existing melee
  AI, which does the crawl, bite, pathing and leash. EnemySystem gained only small hooks: external
  control, a damage-taken scale, and a movable home.
- **Its eruption is centred on its head, and it bursts out beside the rock.** An 8-stud body
  surfacing "4 studs from the player" otherwise puts its eruption circle out of reach, and bursting
  out on the miner's side lands it on a close miner. Found in the Studio check.
- **The extra ore follows the mining config:** one full rock's worth
  (`ROCKS.BONUS_ROCK_MULTIPLIER = 1` of `MINING.REWARDS`), which is 6, 4 or 2 items today.
- **Rocks roll when the run starts and as later rocks appear,** once per rock per run. Most rocks
  exist before the run starts, and a rock that respawns in infinite mode must not re-arm. Found in
  review.
- **The Burrower's Index entry and death clip wait.** The entry appears with
  `BurrowerConfig.ENABLED`. The Death clip waits for the rig, so until then it ragdolls like the
  other aliens.
- **A code placeholder body until the rig is installed.** The asset session is making the export
  (step 1).
- **The enemy cap is 21 for now:** the Burrower's budget of 2 on top of 19. The Nest's 4 come with
  step 4.

### Step 3: both sites in world generation (2026-11-20)

The full record is in [MapGenerationSystem](../systems/MapGenerationSystem.md#the-lava-tube-and-the-alien-nest-2026-11-20)
and [MAP_GENERATION](../MAP_GENERATION.md#the-lava-tube-and-the-alien-nest-two-hosted-sites-on-shared-hosts-2026-11-20).
Built by a Claude subagent. Differences from the text above, and choices the spec left open:

- **The hosted path worked; no fallback was needed.** The Lava Tube is hosted by
  `BrokenBasaltEscarpment`, the level-3 escarpment, and the Nest by `HighlandCentralPeakCrater`,
  the level-4 crater. Both sit on graded pads, so the tube's floor is on flat ground.
- **A formation can host more than one site type.** Each of those formations already hosts
  another site (a drill site; two rovers). The builder now reserves a shared host's sites type by
  type, each clear of the ones before, and the validator's "one type per host" rule is gone.
  With the flag off every formation hosts one type, and the world is byte-identical.
- **New site types go last in `POIS.ORDER`,** so switching them off changes nothing else.
- **Tapes:** both types sit in `TapeCatalog.EXCLUDED_SITE_TYPES` until step 6 writes their tapes.
- **Placeholders** are built from data in `ExplorationPhase2Config`
  (`POIPlaceholderModelFactory`, `POIPlaceholderLayout`):
  - **The tube:** 26 x 64 footprint; a 10-wide run, then an 18-wide end chamber, 54 studs from
    mouth to end wall, with 10 studs of headroom.
  - **The Nest:** 30 x 30; a stepped resin mound with a 4-stud `Core` on top.
  - The sockets are the ones the spec lists. The real models must keep them; a different
    footprint needs a new sweep.
- **Content profiles are empty** until steps 4 and 5.
- **Checks:**
  - **Offline sweep,** seeds 1-100 at party sizes 1 and 6, flag on: 180 of 200 build, the same 20
    failures as the flag-off baseline, and both sites are on every passing build. The tube sits
    284-474 studs from camp and the Nest 538-871. Wall time 38 minutes.
  - **Flag off:** seeds 1-12 at both party sizes give the baseline's digests.
  - **Studio** (game place, flag on for the check, fast mode, solo):
    - **Live world,** seed 104729: generation 17 / asset set 10, 19 sites, both placeholders
      published (tube 39 parts and 11 colliders, Nest 27 parts and 4 colliders).
    - **The tube's inside:** no Terrain at any of 300 points inside it or 27 on its porch. The
      ground sits 0.4-1.0 studs under the floor's top, inside the floor slab. The Nest's pad is
      flat to within half a stud.
    - **Seed set** (`Build` and both validators in the Play server, seeds 1-10 at party size 1 and
      1-3 at party size 6): 12 of 13 build with 19 sites. Seed 9 fails with the resource
      shortfall it has with the flag off.
    - **Console:** no new errors or warnings.
  - **Not checked:** the camera inside the tube on a phone, walking in, two clients.
- **Review** (a fresh subagent): no blockers. It traced every loop over the POI catalog and
  confirmed that flag-off generation is unchanged and that the shared host can't collide in ids,
  sockets, ordinals or rescue picks. Fixed: `ExplorationSitesTests` expected the Probe's versions
  with the Probe on only, and the version comment now says 17 also covers sites-on with the Probe
  off.
- **For step 5,** from the review:
  - **The camera will pass through the tube's roof.** Visible POI parts don't collide and
    colliders are invisible, so Roblox's default camera ignores both. The tube is the first
    walk-in site. It needs a camera rule against its `Collision` parts, or an exception to the
    prefab contract.
  - **The cache keep-out starts at `Loot_01`'s height,** a stud above the floor the cache drops
    to, so a low collider in that gap would pass the layout check.
  - **The mouth's frame has no colliders** (the placeholder is at 39 of 40 parts). There's a 0.4-1
    stud step up onto the floor slab: try it with touch controls.

### Step 4: the Nest fight (2026-11-20)

The full record is in [NestSystem](../systems/NestSystem.md). Built by a Claude subagent. Changes to
other systems: [EnemySystem](../systems/EnemySystem.md#inert-enemies-and-the-nest-core-2026-11-20),
[BurrowerSystem](../systems/BurrowerSystem.md#nest-guards-2026-11-20),
[RaidDirector](../systems/RaidDirector.md#nest-raid-relief-2026-11-20),
[POILootSystem](../systems/POILootSystem.md#held-loot-2026-11-20),
[POIEncounterSystem](../systems/POIEncounterSystem.md#alien-nest-budget-and-findfirstsite-2026-11-20)
and [StudioDebugHook](../systems/StudioDebugHook.md#nest-commands-2026-11-20). Differences from the
text above, and the choices it left open:

- **A separate system.** `NestSystem` reads the site's GameplaySockets and runs the guards,
  reinforcements and core. The `AlienNest` content profile has no POI enemies, so POIEncounterSystem
  isn't involved.
- **When the site wakes.** It wakes when the site's level is ready (generator level 4 and its band)
  and a living player first comes within the profile's `encounterActivationRadiusStuds` (100). Then
  the core spawns and the Rifle Alien takes its post. Nothing spawns at run start, and the core
  never despawns.
- **The core is the inert `NestCore` enemy**, built on a new `inert` definition flag:
  - **The rules:** no AI, anchored, no kill rewards, and outside `ENEMIES.GLOBAL_LIVING_CAP`.
    Excluding it from the cap was the smaller change than reserving a slot, and it has no AI cost.
  - **The registry:** it is not in `ENEMIES.TYPES`, the fighter list that the Index and the beacon
    iterate.
  - **Its body:** until an authored core exists, its code placeholder is a 4.6-stud Neon ball that
    encloses the site's 4-stud `Core` part, so the enemy body is the visible core. On death the
    ball turns invisible, leaving the dull site part.
  - **One credit remains:** a kill on it still logs an onboarding-analytics combat "Kill", from
    MeleeSystem and RangedWeaponSystem, which run on every kill.
- **Buried guards are not models until they wake,** like a hidden Burrower's mark.
  - **Waking** is `BurrowerSystem.SpawnGuard`. A guard goes Surfacing (the 1.2 s bulge, unhittable),
    then erupts, is dazed, and fights. The bulge before the first eruption is a choice: it gives a
    tell before 30 damage.
  - **Budget:** guards come from the Nest's budget. BurrowerSystem's `BUDGET` now counts ambush
    Burrowers only.
  - **If the core dies first,** guards that haven't woken never do. They go quiet with the rocks,
    following "buried go quiet, above ground keep fighting".
- **The Rifle Alien** is spawned by NestSystem, counted in the Nest's budget, as POI guards are
  spawned. It is not a content-profile enemy.
- **Reinforcements:**
  - **Total:** fixed when the site wakes, from the participants then:
    `6 + 2 x (participants - 1)`.
  - **Type:** a weighted random pick by each type's count across the day's natural recurring tier,
    without Sappers.
  - **Where:** drop sockets in turn, facing out from the core.
  - **Timing:** the landing is published 1.0 s after a kill with a 1.5 s lead, so it lands at 2.5 s.
    Landings are at least 0.5 s apart, and falling landings count against the budget.
  - **The core dying mid-fall:** that landing's effect plays and no alien appears.
- **The landing effect** is in `RaidPresentationController` (`reconcileNestArrival`), from
  `NestArrival`'s four attributes. It plays at any raid state, with no camera kick and no helmet
  interference. The lighting sweep plays only when the local character is within 40 studs.
- **Raid relief** applies in `recordDayAdvance` to the next raid a day change schedules.
  - A raid already queued or running keeps its tier.
  - First Contact and Studio `StartRaid` never read or use it.
  - A second grant before a raid still gives one tier.
- **The notice** goes through the existing field-notice path (`FieldNotice`).
- **The cache:** a new held loot profile, `NestCache` (a CrimsonCache at `Loot_01`, LootState
  `Held`). `POILootSystem.Release` lets it spawn on the next scan. The tape stays excluded until
  step 6.
- **Config** is a new `NestConfig` (`GameConfig.NEST`). The site's own config stays at
  `EXPLORATION_PHASE_2.NEST`.
- **The cap** is 25: raid 12 + POI 4 + beacon 3 + Burrower 2 + Nest 4. POIEncounterSystem's `Init`
  check includes the Nest.
- **Side effects of the spec's reward:**
  - With the flag on, the Index shows Crimsonite in range from Shield Level 4, because the level-4
    Nest's Crimson cache can roll it. `IndexRulesTests` is flag-aware.
- **Only a player can hurt the core.** EnemySystem gives an inert enemy no damage without a source
  player, so a meteor shower can't destroy it unseen. Added after the build.
- **Damaging the core wakes the guards,** as well as a player within 18 studs. The spec wakes them
  on proximity only, so a rifle could take the core without ever waking them. Added after the build.
  - **Open question for the human:** woken guards hold their posts (the melee AI's leash), so a
    rifle player beyond their reach can still destroy the core while the Rifle Alien shoots back.
    Reinforcements come only on kills.
- **Guards stand up when they erupt.** Found in the Studio check: a guard is anchored straight
  after it spawns, while its Humanoid is still falling. It came back `FallingDown`, and with no
  colliding parts it fell through the ground. Every unanchor in `BurrowerSystem` now returns a
  falling Humanoid to Running. Ambush Burrowers land first, so they were never affected.
- **Debug commands:** `NestStatus`, `WakeNest`, `DestroyNestCore` and `GoToSite:<POIId>` (10 studs
  beyond the site's first entrance; about 25 studs from the Nest's core).
- **Checks (offline):**
  - Rules runner: 59 suites pass with defaults and with `--sites on`. `NestRulesTests` (130) is new.
  - Extended: `RaidPresentationRuntimeTests` (100, the client landing),
    `StudioDebugCommandRulesTests` (212 + hook runtime 619), `ExplorationSitesTests` and
    `IndexRulesTests`.
  - The grinder, release-grace, settings-effects, day-order and survival runners pass.
  - `luau-lsp analyze`: no errors in any touched file.
- **Studio check** (game place, flag on for the check, fast mode, solo, seed 104729, code
  placeholders, driven from the server; the test player's health raised so the guards couldn't end
  the run):
  - **Waking:** the site stayed shut until day 2 (`ENCOUNTER_MINIMUM_DAY`). Then `GoToSite`, 24 studs
    from the core: the core spawned at 300/300 and the Rifle Alien took its post (living 1/4).
  - **Guards:** a hit on the core (to 295) woke both: living 3/4, each Surfacing, Erupting, Exposed,
    then the melee AI. Before the stand-up fix, both fell to Y -445 within 3 s of erupting. After it,
    they held Y 36.9 on the pad through every state. Stood 6 studs from one, it chased and bit
    (15 a bite).
  - **A reinforcement:** a guard killed at t 0. The landing was published at 1.1 s at a drop socket,
    facing out, and a Sword Alien (day 2's fallback type) landed there at 2.5 s. `landed=1/6`.
  - **The core:** `DestroyNestCore` killed it. The ball went invisible; `relief=true`,
    `nestAlive=false`, and the cache was `Spawned`: a `CrimsonCache` at `Loot_01`, Sealed, with its
    Open prompt. The notice reached the player (`FieldItemNoticeText`, revision 1).
  - **Relief:** the next raid, on the day-3 boundary, was `NightRaid1_Scouts`, the first tier, which
    can't go lower. A drop from a higher tier wasn't seen in Studio, only in `NestRulesTests`.
  - **Console:** no errors or warnings besides the two code-placeholder notices.
  - **First attempt:** without the raised health, the solo test player stood still near the Rifle
    Alien while I inspected the guards, died, and the run was lost.
- **Not checked:** the landing effect on screen (the screen is locked, so no client view), rock
  marks clearing (none were occupied in that run), a phone, two clients, the frame rate in the
  fight.
- **Review** (a fresh subagent): no blockers, and nothing changes with the flag off. Fixed:
  - A hit that killed the core outright woke the guards as it died (`HealthChanged` fires before
    `Died`; only Studio's `DestroyNestCore` deals that much). The wake now needs health above 0.
  - The core counted in EnemySystem's crowd separation, pushing aliens off the mound top. Inert
    enemies are now skipped there.
- **For step 6:** with the sites on and `BURROWER.ENABLED` off, the Nest still fields Burrower
  guards, but the Burrower's Index entry needs the Burrower flag. Turn both flags on together.

### Step 5: the Lava Tube's contents (2026-11-20)

The full record is in [LavaTubeSystem](../systems/LavaTubeSystem.md). Built by a Claude subagent.
Changes to other systems: [OreSpawner](../systems/OreSpawner.md#site-deposits-2026-11-20),
[BurrowerSystem](../systems/BurrowerSystem.md#the-lava-tubes-pinned-rock-2026-11-20),
[Oxygen](../systems/Oxygen.md#refill-2026-11-20),
[CameraMode](../systems/CameraMode.md#the-lava-tubes-spectator-camera-2026-11-20) and
[StudioDebugHook](../systems/StudioDebugHook.md#lavatubestatus-2026-11-20). Differences from the text
above, and the choices it left open:

- **The rocks are registered at runtime, not in the world manifest.** The manifest can't hold
  sockets inside a site: its validator only accepts chamber deposits at carved cave sockets, rejects
  resources inside a site's footprint plus 12 studs, and enforces 12-stud spacing. OreSpawner gained
  a `"Site"` placement mode instead. The world is byte-identical with the flag off and on (seeds 1–12
  x party sizes 1 and 6 off, seeds 1–4 and 6 x both on, against the step 3 baseline and HEAD).
- **All six rocks are Small,** three Veridite on the right wall and three Bismuth on the left. The
  sockets moved to fit the real rock colliders; at the step 3 positions most would have failed to
  place. Six Standard rocks don't fit beside the cache and the vent.
- **The pinned rock** is picked by the world seed and marked when it rolls; the pocket's other rocks
  never roll. Once triggered it's spent, like every rock. A relocating pinned Burrower stays outside
  `MAX_OCCUPIED`.
- **The air pocket also needs the roof overhead:** the 6-stud radius pokes about a stud through the
  end wall. A full tank doesn't use it up. It's tracked by `UserId`, so a rejoin doesn't refill again.
- **The camera:** living players are always in first person, so the spec's "third-person camera"
  is only a dead player's spectator camera. `LavaTubeCameraController` keeps it in front of the tube's
  `Collision` parts while its subject is inside.
- **Placeholder changes:** the mouth's lintel, jambs and a sill ramp now collide; the cache keep-out
  starts at the floor the cache drops to; and `CountBaseParts` no longer counts colliders against the
  40-object limit, matching [poi-v4](../assets/poi-v4.md) (the tube is at 29 of 40 objects and 15 of
  40 colliders).
- **Side effect:** with the sites on, the tube's level-3 Expedition cache can roll a Gold Chunk and a
  Lunar MRE, so the Index lists both from level 3 instead of 4. That partly undoes open question 2's
  reason for picking Bismuth. **Open question for the human.**
- **Debug command:** `LavaTubeStatus`.
- **Checks (offline):** the rules runner passes 60 suites with defaults and with `--sites on`
  (`LavaTubeRulesTests` is new); `luau-lsp analyze` shows no errors in touched files; stylua is clean.
- **Studio check** (game place, both flags on for the check, fast mode, solo, seed 104729):
  - At level 3: `rocks=6/6`, `Ore_03` pinned, the cache spawned on the floor at `Loot_01` with its Open
    prompt, and `occupied=6 pinned=1`.
  - No rock overlaps a collider. The ramp rises into the tube. The character walked in from 38 studs
    out with no hitch at the mouth.
  - The air pocket refilled oxygen from 23 to 45 on the first check in range, once: a second visit
    gave nothing. After the roof fix, a player 5.7 studs from the socket behind the end wall got
    nothing, and inside got the refill.
  - Walking past the pinned rock didn't trigger it. `TriggerBurrower`: 30 damage, then it fought in the
    walkway. Its eruption reached the roof and it came back down.
  - No new console errors or warnings.
- **Not checked:** the vent dimming and the cue on screen (Studio's locked screen freezes client
  tweens), a phone, the spectator camera (two clients), a Burrower relocating out of the pocket.
- **Review** (a fresh subagent): no blockers. Fixed:
  - the air pocket reached a player standing outside behind the end wall (the roof check);
  - a relocating pinned Burrower became a counted mark, so the occupied count could reach 7;
  - the refill cue could play again on a rejoin far from the tube (it now needs the vent nearby).
  - Left as notes: tight rock clearances checked against hand-measured footprints, the spectator
    camera close to a teammate's head, and offline tests that can't reach the server-only gates.

### Step 6, first part: tapes, analytics and sound slots (2026-11-20)

Asked in chat: "Yes go ahead" (to step 6). Built by Claude in the main session. The rest of step 6
waits on the human: picking the sounds, the real models (asset session), the phone measurement of
the Nest fight, then the flags and the acceptance pass. Both flags stay **off**.
- **Tapes:** `TapeLavaTube` ("Air in the Rock") and `TapeAlienNest` ("The Nest") in
  [TapeCatalog](../../src/shared/Config/TapeCatalog.luau), on with `SITES_ENABLED` (dropped with it
  off, like the probe's tape), so `EXCLUDED_SITE_TYPES` is empty. Story order puts each after the last
  tape of its level. Both are a Selene 11 "miner's note" rather than numbered logs, so logs 1–8 keep
  their numbers. Draft text for the human's edit. See
  [TapeSystem](../systems/TapeSystem.md#the-phase-2-tapes-2026-11-20).
- **The Burrower's Index entry** already existed (step 2), on with `BURROWER.ENABLED`. Its lobby model
  waits for the rig.
- **Analytics** ([RunAnalyticsSystem](../systems/RunAnalyticsSystem.md#exploration-phase-2-events-2026-11-20)),
  through a new [RunEventLog](../../src/server/Modules/RunEventLog.luau) helper:
  - `BurrowerEncounter` for ambush Burrowers only (a Nest guard's fight is the Nest's). The spec's
    outcomes became `Killed`, `PlayerDied` (the player who set it off died during it), `Escaped` (it
    marked another rock; set off again, it logs again), `Vanished` (it dug away with no rock to hide
    in) and `Ended` (run ended), first match wins. Value: dives used. Also a `Rock` / `Pocket`
    field.
  - `NestDestroyed`: value the day; fields party size, reinforcements landed, day band.
  - `AirPocketUsed`: value the tank's percent before the refill; fields day band, party size.
  - `PlayerDeath`'s `Burrower` cause was already in place from step 2.
- **Sounds:** the spec's ten sounds have manifest entries and three takes each (30 requests), waiting
  for the human's pick. Every slot is wired and blank:
  - the Burrower's dig and bite play from its `EnemyState`;
  - its hurt and death, and the core's hit and destruction, go through a new per-type map
    (`CombatFeedbackConfig.ENEMY.CUES_BY_TYPE`) that falls back to the generic alien cues while blank;
  - the vent hiss is a loop on the vent while it is revealed and unused by that player.
  See [SoundCues](../systems/SoundCues.md#exploration-phase-2-slots-2026-11-20).
- **Checks (offline):** the rules runner passes 60 suites with defaults and with `--sites on`.
  `luau-lsp analyze` shows no errors in touched files.
- **Studio check** (game place, both flags on for the check only, fast mode, solo, seed 104729, with a
  temporary print in `GameAnalytics.LogCustom`, removed after):
  - `TapeFound` for `LavaTube` (`OpenCache` at the tube, day 2) and for `AlienNest` (at the released
    Crimson cache, day 3).
  - `AirPocketUsed` value 31 (`1-2,1`) at the vent.
  - `BurrowerEncounter` value 1, `Killed,Pocket,1-2`, from the pinned rock.
  - `NestDestroyed` value 3, `1,0,3-6`, after `DestroyNestCore`.
  - No errors or new warnings on the server or the client.
- **Not checked:** any of the sounds (no assets yet), the `PlayerDied`, `Escaped`, `Vanished` and
  `Ended` outcomes in Studio (offline tests only), a phone, two clients.

### The three open questions from the build, answered (2026-11-20)

Asked in chat; the human answered "1A, 2A, 3A" (Claude's recommended picks).
1. **The Lava Tube's cache at level 3 (A):** the Expedition cache leaves out the Gold Chunk and the
   Lunar MRE while the shield is below level 4. Built as an optional `minimumLevel` on a cache's draw
   (`CacheCatalog`): `CacheLootRules.Roll` drops draws above the current shield level, and the Index
   counts a gated draw from its own level. Only the tube opens an Expedition cache below level 4, so
   the other Expedition sites are unchanged. With the sites on, Gold and the MRE stay level 4 in the
   Index, which keeps open question 2's reason for Bismuth.
2. **A rifle at the Nest (A):** every hit a player lands on the core sets the Nest's living aliens
   (both guards, the Rifle Alien and any reinforcements) on that player for
   `NEST.CORE_HIT_CHASE_SECONDS`, the same chase a direct hit gives an alien (it ignores their leash
   and the lose radius). Each hit restarts it; a guard or reinforcement that comes up during it joins
   it. When it runs out they go back to their posts as before. Built with a new
   `EnemySystem.Provoke` and an `EnemySystem.OnHitByPlayer` signal.
3. **Crimsonite at level 4 (A):** kept. The Nest is the hardest fight in phase 2, so its Crimson
   cache may give Crimsonite a level early. No change.

### Acceptance pass (2026-11-21)

By Claude in the main session, after the authored models, sounds and effects were in. A subagent
mapped each check to the evidence already in the docs, then one Studio session closed the gaps a solo
playtest can. Setup: game place, **both flags on for the check only** (reverted), seed 104729, solo,
the player kept at full health, debug commands standing in for play. The PC was locked, so nothing
was seen or heard, and no touch input or second client was possible.

| # | Check | Status | Where |
|---|---|---|---|
| 1 | Rocks: only at level 3+, at most 6 | **Checked (Studio)** | All 7 tagged rocks had `RequiredGeneratorLevel` 3 (six by chance plus the tube's pinned rock, outside the cap by design) |
| 1 | Shake reads on a phone at 15 studs; scrape only up close | Needs the human | The shake and wisp run (BurrowerSystem); the scrape's 12-stud gate is config |
| 2 | Walking past never triggers; 1.2 s shake then 30 damage within 6 studs; full health survives | Partly | Walk-past (step 5), the numbers (BurrowerRulesTests), the eruption timing (BurrowerSystem). A real pickaxe hit and the touch button aren't covered: `TriggerBurrower` skips `MiningSystem.OnNodeHit` |
| 3 | Double damage while Exposed; none underground | Checked (offline) | BurrowerRulesTests; the hit marker on screen needs the human |
| 4 | Dives with trail and bulge, fights until killed | **Checked (Studio)** | BurrowerSystem: the rig's clips and the effects |
| 5 | Past 25 studs it goes into another rock | **Checked (Studio)** | Both Burrowers dug back into rocks when the player stood 85 studs off (occupied 6 → 8). The kill-later ore drop was checked on 2026-11-20 |
| 6 | A kill: ore, fuel corpse, quest, Index | Partly | Ore and corpse (2026-11-20). Quest and Index need a player-credited kill; no debug command does one |
| 7 | Full budget: the rock keeps shaking, no eruption | **Checked (Studio)** | With 2 Burrowers up, a third trigger spawned nothing; its rock stayed occupied and kept its wisp every 4–7 s |
| 8 | Nest: guards wake at 18 studs; the Rifle Alien guards | **Checked (Studio)** | Buried at 24 studs, woken at 14.8 with the core at 300/300; the Rifle Alien standing at its post |
| 8 | Each kill calls one in, up to the total | **Checked (Studio)** | The 3 guards killed, then 6 Sword Aliens landed (each Running on Slate), then the calls stopped (6/6, none incoming 6 s later). The drop effect on screen needs the human |
| 8 | The core takes 300; its death pays the cache and tape, quiets rocks, lightens the next raid | **Checked (Studio)** | Core at 300/300, damage stages, `DestroyNestCore`: cache Spawned, relief set, occupied rocks 12 → 0 with no tags left. The tape (step 6). Relief from a tier above Scouts: RaidDirector tests only |
| 9 | Tube: walkable, one rock occupied, cache and tape, air once per player | **Checked (Studio)** | Walked by `MoveTo` from outside the mouth up the ramp to the end chamber, Running on the floor at every stop; `Ore_03` pinned; cache Spawned; the tape (step 6); the air pocket once. Phone and camera need the human |
| 10 | Two clients | Needs the human | No second client possible here |
| 11 | World generation | Checked | The step-3 sweep (placeholders). The authored models keep the footprints; seed 104729 builds with them |
| 12 | No new errors; the phone's frame rate in the Nest fight | Partly | No server warnings or errors in the session; the client showed only the loading-screen failsafe every Studio load shows. The frame rate needs a phone |

**Left for the human:** a phone playtest with both flags on covering the rock tell, the scrape's range,
the touch button's first hit, the hit marker, every effect's look (the dust, the eruption, the trail,
the core's hit and destroy, the vent's air, the reinforcement drop, the intro wreck), the tube's camera,
two players, and the frame rate in the Nest fight. Also quest progress and the Index entry from a real
Burrower kill.

### Flags on (2026-11-21)

- The human turned both flags on before publishing (chat: "Yes, turn them on"):
  `ExplorationPhase2Config.SITES_ENABLED` and `BurrowerConfig.ENABLED` are `true`. The two tape
  texts ("Air in the Rock", "The Nest") ship as the agent's drafts unless the human edits them in
  `TapeCatalog`.
- **Checks:** all 60 rules suites with the flags on by default; a Studio run built generation 17 /
  asset set 10 with 19 sites, the Lava Tube and the Alien Nest included.
- **Seen in that run, not caused by the flags:** the first random seed (1552995159) failed resource
  allocation (`BONUS_LEVEL_SHORTFALL`, guaranteed ratio 0.638) and the recovery built a fallback seed,
  so the world took about 30 s instead of about 12. The same seed fails the same way in Studio with
  the sites off, and builds in the offline sweep either way (with or without the Studio raid offset),
  so it depends on something only the Studio world has (verify what: the installed POI models or
  terrain). Recovery already handles it; how often seeds fail in Studio is unmeasured.
