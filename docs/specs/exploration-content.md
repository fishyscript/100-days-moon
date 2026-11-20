# Exploration content: new aliens, sites and finds

**Status:** phase 1 approved 2026-11-17 ("Approve phase 1") and built; phases 2 and 3
are still proposals, with their design decisions agreed 2026-11-19 (see "Design
decisions for phases 2 and 3"). Phase 2's detailed spec: [exploration-phase-2](exploration-phase-2.md);
phase 3's first step: [day-night](day-night.md). With no answer to the open questions, the defaults as written apply: Sapper
from day 25, blueprints per run, tape text drafted by the agent for the human's edit.

**Built so far**

- **Sapper, 2026-11-17** ([EnemySystem](../systems/EnemySystem.md),
  [RaidDirector](../systems/RaidDirector.md), [ShieldGenerator](../systems/ShieldGenerator.md)).
  Differences from this spec and things left open:
  - A day-25 raid tier was added for it. Sappers are **not** multiplied by party size:
    one per raid from day 25, two from day 50, for any crew.
  - **At generator level 5 a Sapper drains nothing**, because the generator neither
    drains nor accepts fuel there. A crew at level 5 by day 50 meets two harmless
    Sappers. This needs the fuel rebalance in the direction report (C1), or a different
    effect at level 5 (verify with the human).
  - **The tell is partial.** The server replicates `EnemyState = "Latched"` and the
    Workspace attribute `GeneratorLatchedSapperCount`, and plays the rig's windup cue
    once on latching. The green pulse, the looped whine and the fuel-bar marker are not
    built; the bar belongs to the UI artist's layout.
  - **No lobby Index model:** the Sapper's card shows an empty viewport, like the Repair
    Hammer's.
  - A latched Sapper lets go while the generator is Critical and when knocked back.
  - Its corpse gives the same fuel as a Scythe's, so a Sapper killed quickly is a net
    gain of fuel.
  - `StartRaid:<index>` moved by one from index 6.
  - **Studio, 2026-11-18** (game place, fast mode, solo, `StartRaid:6`, driven from the
    server): the Sapper arrives in wave 2 at 0.70 scale with three green Neon parts,
    40 health and walk speed 16; it reached the generator and latched about 4 s after
    landing; generator health did not move while it was latched; fuel fell 3.2% a
    second at level 1 (3 from the Sapper, 0.2 passive) and back to 0.2% once it died;
    50 damage killed it and the latched count returned to 0. No errors in the console.
  - **Its corpse was burned at once.** It died beside the intake and the generator took
    the body, crediting 30 fuel: about ten seconds of its drain. At level 1 the drain is
    strong (a full bar in about half a minute); at level 4 it is weak.
  - Not checked: on screen (the rig's stance and clips, the tint in game lighting),
    being knocked off by a melee hit, letting go in Critical, a phone.
- **Flare, Med Gel, Scanner and blueprints, 2026-11-18**
  ([BlueprintSystem](../systems/BlueprintSystem.md),
  [FieldItemSystem](../systems/FieldItemSystem.md),
  [CRAFTING_BALANCE](../CRAFTING_BALANCE.md)). Differences from this spec and things
  left open:
  - **The Flare's blueprint is at the Crashed Cargo Lander (level 2)** until the Crashed
    Probe site exists; the site type is one config value, and the recipe's level must
    move with it.
  - **A blueprint is an instant crew unlock with a notice,** not a pickup.
  - **Items follow the Rifle Battery's path:** carried, storable in the bracelet, used
    with the primary action button. No hotbar slot and no new remote.
  - **The Flare flies in a straight line** to where the camera points, up to 45 studs.
    No arc.
  - **The Scanner is reusable** (stock 1 per crew member, 30 s cooldown).
  - **A stunned alien can't be stunned again for 3 s** after the stun ends
    (`FIELD_ITEMS.FLARE.STUN_IMMUNITY_SECONDS`), so flares can't be chained into one
    long freeze. Added after review.
  - **"The only healing item" was wrong.** The Medic's aura heals, and Roblox's default
    health regeneration looks active (verify in Studio), so 50 health may be weaker
    than intended.
  - **Level 2 now has five cards.** On an 844 x 390 phone the grid goes to five columns
    of about 74 px. The UI artist should check it.
  - **A full Flare stock is unfunded by design:** 6 Rosalite per player against about
    8-9 guaranteed per map.
  - **Missing art:** world models and icons for the three items, material icons for
    Silver, Rosalite and Veridite, lobby Index models, a flare trail and sound, a heal
    effect, a scanner sound. Placeholders warn once.
  - **Not built:** a Studio debug command to grant a blueprint or use a field item, so
    these can't be driven on a locked screen; clearing a Scanner ping when a teammate
    takes its target.
- **Data Tapes, 2026-11-18** ([TapeSystem](../systems/TapeSystem.md); text in
  [TapeCatalog](../../src/shared/Config/TapeCatalog.luau)). Differences from this spec
  and things left open:
  - **Eight tapes, one per existing site type.** The ninth comes with the Crashed Probe
    and is a config-only addition.
  - **A tape is an instant crew grant when a cache is opened,** not a pickup, like
    blueprints. A crew member whose profile is not loaded at that moment misses it for
    the run.
  - **The 10 Coins are paid directly, once per account,** through the once-only grant,
    not through run settlement (settlement would pay twice across two unsettled runs).
    So they are not doubled by the 2x Coins pass and are not in the results screen's
    run total.
  - **A new "Tapes" tab in the lobby Index,** built by the code-built screen with no
    layout change. An artist-built Index screen would need a fourth tab button.
  - **The story text is a draft for the human's edit.** It names an earlier crew
    "Selene 11" (invented, to match the intro's "Selene 12"), calls the aliens Scythe,
    Lancer, Brute and Sapper where the game shows "Sword Alien" and "Rifle Alien", and
    says "red crystal" where the ore is Crimsonite.
  - **A bad tape config stops both servers and the client from loading,** because the
    Index requires the tape rules. The default offline tests check the real config, so
    it is caught before a commit; adding a site type without a tape (or an exclusion)
    is the case to remember.
  - **Missing art:** a tape model and icon; the Index card's viewport is empty.
  - Not run in Studio.
- **Meteor showers, 2026-11-18** ([MeteorShowerSystem](../systems/MeteorShowerSystem.md);
  numbers and text in [MeteorConfig](../../src/shared/Config/MeteorConfig.luau)).
  Differences from this spec and things left open:
  - **The schedule is seeded random:** at least 4 and at most 8 day changes apart, each
    allowed change rolling 50% from the map seed, so a run is reproducible and there is
    no fixed clock. Counted with the raid cadence, so astronaut skips don't add showers.
  - **"A banner one day ahead" became a notice.** With raids every second day change,
    a shower always falls on the day before a raid, and both days' banners already
    carry a raid line. The "Meteor shower tomorrow" notice is shown when that day's raid
    ends. "Never on a raid day" holds only in the sense that a shower never starts a
    raid: it always falls on the day whose end starts one.
  - **The shower starts 20 s into its day,** not 30, and is cut off so no meteor lands
    within the raid callout before the next day change. A shower blocked too long (for
    example by Life Support Critical) is missed. An announced shower that is missed or
    stopped part-way says nothing (left as is).
  - **Ore per level:** Iron, Rosalite, Veridite, Lunacite, Crimsonite (the newest
    material a recipe uses at that level; Rosalite rather than Silver at level 2,
    because the Flare needs it).
  - **Aliens in the radius take the same damage.**
  - **A node is skipped (the impact still happens) when a player stands where it would
    appear,** and meteor nodes keep clear of manifest deposits so infinite-mode resupply
    isn't blocked.
  - **New debug command `MeteorShower`** starts one now (listed in AGENTS.md).
  - **Missing art and sound:** a warning whistle (the impact reuses the raid drop sound),
    a ring texture (two Neon discs for now). The raid landing effect may look too big
    for a meteor.
  - **Studio, 2026-11-18** (game place, fast mode, solo, server-driven): `MeteorShower`
    started five meteors; each left an Iron node 65-110 studs from camp; all five
    despawned at 150 s; a re-run after the review fixes landed five again; no console
    errors. Not checked: damage to a player (the test player had a force field), mining
    a meteor node by hand (command-bar code can't reach the running mining system), the
    effects on screen, a phone frame rate.
- **Crashed Probe, 2026-11-18: built and switched on**
  (`CrashedProbeConfig.ENABLED = true`; [MapGenerationSystem](../systems/MapGenerationSystem.md),
  [art brief](../assets/crashed-probe.md)). One flag switches the site, the Flare
  blueprint move, the Flare recipe's level (2 off, 1 on), the ninth tape and the world
  versions (15/8 off, 16/9 on) together.
  - **First version was off:** 8 offline seeds failed because the Probe took level 1's
    starter rock core. Now the Probe keeps clear of every complete core (or one core is pinned
    first), decor is built once, and the offline sweep (seeds 1-100, party sizes 1 and 6)
    has zero new failures.
  - **Studio, 2026-11-18 seed sweep** (seeds 1-50, party sizes 1 and 6): flag off, 11 failures
    (seeds 9, 19, 27, 36, 37 at both, seed 23 at party 6); flag on, the same 11 plus seed 46,
    a single-precision ring-edge bug since fixed by insetting the lattice's edge rings
    (verify in Studio). The Probe sat 80-110 studs out, median 92.5, same site at both party
    sizes.
  - **Studio, 2026-11-18 live check** (seed 104729): 17 sites, versions 16/9, `CrashedProbe_V3`
    installed; `ProbeCache` spawned Sealed at Shield Level 1; `OpenCache` spilled
    CrackerPack, DriedFruitPouch, RationBar and Rosalite_Fragment; `BlueprintFound_Flare`
    went true; `IndexStatus` showed `TapeCrashedProbe` saved.
  - **"In the camp's reserve" didn't fit:** the reserve is 56 studs and the Probe sits at
    80-110.
  - **With it on:** no guards, no terrain pad, the installed `CrashedProbe_V3` model, a
    field cache plus one guaranteed Rosalite Fragment (so the level-1 Flare can be
    crafted on day 1), and the ninth tape, "Probe Report", first in story order. Level 1
    then has five fabricator cards.
  - **No guidance to it:** the goal ladder has only generator-level, day and rescue
    goals, run in order; a Probe goal needs a new goal kind.
  - **`SiteVisited` analytics is live for every site type** even with the flag off.
  - **Tests:** the rules runner and the crafting harness take `--probe on` so the
    switched-on config is tested offline; all 54 rules suites pass in both states.
  - **Studio, flag off:** seed 104729, party 1 gave the same world as before (digest
    `6deb699c`, generation 15/8, 16 sites), no new errors.
- **Signal Beacon, 2026-11-18** ([SignalBeaconSystem](../systems/SignalBeaconSystem.md),
  [EnemySystem objective targets](../systems/EnemySystem.md#objective-targets-2026-11-18); numbers
  and text in [SignalBeaconConfig](../../src/shared/Config/SignalBeaconConfig.luau)). Differences
  from this spec and things left open:
  - **The beam goes out once its site is visited** (`REWARD.CLEAR_BEAM_ON_VISIT = true`), not
    "for the rest of the run", so beams don't pile up on sites already found. Confirmed by the
    human (chat, 2026-11-18: "Yes to all four").
  - **The attackers come in two steps:** the two Sword Aliens (the spec's "Scythes") 2 s after
    switch-on, and the Sapper at 12 s.
    - They spawn 40-50 studs out on open terrain.
    - A Sword Alien goes for the mast. It turns on a player who hits it (8 s aggro), or who stands
      within 10 studs of it inside the ring. It keeps chasing them within 14 studs while they stay
      in the ring, then goes back to the mast.
      - The crew defends by drawing attackers off, but can't lure them away from the mast.
      - The proximity aggro was added after the human's yes (chat, 2026-11-18). It is anchored to
        the ring after review.
    - The Sapper latches onto the mast and drains its health, never generator fuel.
    - Survivors are removed outright when the attempt ends; there is no retreat animation.
    - Beacon attackers give no kill rewards: no fuel corpse, no "Defeat" quest progress, no kill
      count. Otherwise failed attempts could be repeated to farm fuel (review, 2026-11-18). The
      Index still records them as Defeated.
  - **A dedicated enemy budget of 3:** `ENEMIES.GLOBAL_LIVING_CAP` went from 16 to 19 (raid 12 +
    POI 4 + beacon 3), so a beacon fight never leaves a raid or POI guard short.
  - **The pod reuses the supply cache:** a new `SupplyPod` cache (2 Coal Chunks, 1 Ration Bar, no
    draws, no Coins) through LootCacheSystem, at a deterministic clear spot 16-24 studs from the
    generator.
    - It lands after the day banner and any cinematic, with a 1.5 s streak first.
    - It counts for the daily "Open a supply cache" quest and the Scanner pings it. Confirmed by
      the human (chat, 2026-11-18).
    - A pod with no free spot waits for the next day change.
  - **The mast appears once its site is shown** (`WorldBandReady`). It is spawned at run time,
    outside the world manifest, so world digests are unchanged.
    - The prompt shows only when the site is reachable and no other beacon is charging (one at a
      time).
    - A done mast stays done for the run, so three successes at most (90 Coins, 3 pods). The
      human confirmed this cap (chat, 2026-11-18).
    - The installed mast (`ServerStorage.Assets.Props.SignalBeacon`) is used when it meets the
      contract; otherwise a 26-part code placeholder.
  - **Damage is a first guess:** two unattended Sword Aliens destroy a full mast in 20 s, a
    latched Sapper alone in 30 s.
    - Since the proximity aggro, a solo player who stays by the mast pulls both Sword Aliens off
      it. The modelled mast keeps 66-90%, and the danger is the player's own health (both Sword
      Aliens on them).
    - A player away from the mast who draws one off still keeps about 71%.
    - Not retuned; playtest it.
  - **Two analytics events,** `BeaconStarted` and `BeaconResult` (the spec named one).
  - **New debug commands** `StartBeacon` and `CompleteBeacon` (listed in AGENTS.md).
  - **Art and sound:** the code takes the installed mast and VFX templates. The six sounds were
    uploaded 2026-11-18 and are wired with first-guess volumes. Each effect has a code fallback.
  - **Studio, 2026-11-18** (game place, fast mode, solo, server-driven; details in the
    [system note](../systems/SignalBeaconSystem.md#studio-check-2026-11-18)): three installed
    masts at the landers; leaving the ring and an undefended mast (lost at 22 s) both fail into
    the 60 s cooldown with the attackers removed; a forced success paid 30 Coins (60 with the 2x
    pass), marked the nearest unvisited site and queued a pod, which landed at camp at the next day
    change with 2 Coal Chunks and 1 Ration Bar; raid aliens and a day-25 raid Sapper still went for
    the generator. No console errors. Not checked: anything on a rendering client, the sounds, a
    defended or full 45 s hold, a phone, two players. "A base tank cannot finish it" is untimed
    **(verify)**.

**Asked:** "can you work on more content (new aliens, pois, more explorational stuff in
general?" (chat, 2026-11-17).

**Sources:** the [game direction report](../direction/2026-11-17-game-direction-report.md)
(proposals B4, B5, B6, C2, C5) and its audits:
[audit-core-loop](../direction/research-notes/audit-core-loop.md) (sections 1, 6, 9, 10),
[audit-threat-death-coop](../direction/research-notes/audit-threat-death-coop.md)
(sections 1, 5) and
[research-99n-design-teardown](../direction/research-notes/research-99n-design-teardown.md)
(sections 4, 6). Numbers below are starting points for playtests and all belong in
`src/shared/Config/`.

## Why this content, and why this shape

What the audits found about exploring today:

- **Three aliens, one behaviour.** All walk at the generator or the player and hit. The
  last new one arrives on day 35.
- **No site inside the first region.** The first POI is in the level-2 ring.
- **Sites pay food, batteries and coins.** Nothing found out there changes what a
  player can do.
- **Five of nine ores have little or no use.** Silver, Bismuth and Gold are fuel only;
  Rosalite and Veridite do nothing.
- **Nothing differs between runs** except the map layout.

So more of the same would not help. Each piece below follows three rules:

1. **One alien, one verb.** A child can say the tell and the counter in a sentence.
2. **Every ring holds something the ring before cannot give.** A find, not a number.
3. **Use what is already built** before asking for new art: existing rigs, the cache
   and prompt systems, the Index, the fabricator.

This is a large change. It is split into three phases that can each ship alone, and I
recommend approving phase 1 only for now.

## Phase 1: cheap, no new models

### Sapper (new alien)

- **Verb:** kill it first.
- **What it does:** small and fast. It ignores players, runs to the generator and latches
  on. While latched it drains fuel (`SAPPER.FUEL_DRAIN_PER_SECOND = 3`) and does no
  health damage. It dies in two knife hits (`health = 40`, walk speed `16`).
- **Tell:** a green pulse and a rising whine while it is latched; a green marker on the
  generator's fuel bar.
- **Where:** one per raid from day 25, two from day 50, replacing a Scythe each time so
  wave totals do not change. One guards each Signal Beacon (below).
- **Art:** the Scythe rig at 0.7 scale with a green core. No new model or clips for the
  first pass.
- **Why:** it is the first enemy that attacks something other than health, and it gives
  fuel a reason to matter in a raid. It also makes "who stays home" a real choice.

### Crashed Probe (new site, first region)

- **What:** a small wreck 80–110 studs from camp, inside the level-1 region, one per
  run. No guards.
- **Holds:** one field supply cache and the first Data Tape (below).
- **Why:** a new player's first walk out of the air has somewhere to go, and the first
  cache is opened before the first raid. This is the "chest inside the safe ring" beat
  from 99 Nights.
- **Art:** kit-bashed from the cargo lander's existing parts.

### Signal Beacon (new site activity)

- **What:** a mast added to the three Crashed Cargo Lander sites (level 2). No new POI
  slot.
- **Activity:** hold the prompt 1 s to switch it on, then stay within 30 studs for
  `BEACON.HOLD_SECONDS = 45` while a Sapper and two Scythes attack the mast. Oxygen
  drains as normal, so a base tank cannot finish it: the oxygen upgrade is the key.
- **Reward:** the nearest undiscovered site is marked on the horizon with a light beam
  for the rest of the run, and a supply pod lands at camp at the next day change
  (2 Coal Chunks, 1 food). 30 Coins to the party.
- **Fail:** leave the ring or let the mast's health reach 0 and it resets; it can be
  tried again after 60 s.
- **Why:** the first objective out there that is not "pick something up". It teaches
  holding ground away from home, and it answers "where do I go next" in the world
  rather than on the HUD.

### Meteor shower (event)

- **What:** from day 5, at most once every four day changes and never on a raid day, a
  banner one day ahead says "Meteor shower tomorrow". Three to five meteors then land
  outside the air over 60 s, each leaving a glowing node of the current region's best
  ore that lasts `METEOR.NODE_LIFETIME_SECONDS = 150`.
- **Hazard:** a landing meteor deals damage in a 10-stud circle, shown by a ground ring
  2 s ahead.
- **Why:** the first thing in a run that is not on a fixed clock, and the first ore
  that is worth racing for.
- **Art:** the raid landing streak and impact effects, recoloured.

### Finds: Data Tapes and three recipes for the unused ores

- **Data Tapes:** one at each site type (9 with the Probe). Picking one up adds an
  Index entry with two or three lines of story about the mission and the aliens, and
  pays 10 Coins once per account. They are the collection that carries across runs.
- **Recipes** (fabricator, each unlocked for the run by a blueprint found in a site's
  cache, so a crew has to go and get it):

| Recipe | Blueprint found at | Cost | Effect |
|---|---|---|---|
| Flare | Crashed Probe | 1 Rosalite | Thrown light, 40 s. Stuns aliens within 12 studs for 2 s on landing. Stock 6 per crew member |
| Med Gel | Abandoned Drill Site | 1 Veridite | Heals 50 health over 5 s. The only healing item in the game. Stock 4 per crew member |
| Scanner | Rover Convoy Wreck | 2 Silver | Use: pings the nearest unopened cache or stranded astronaut with a distance, 30 s cooldown |

Rosalite, Veridite and Silver then each have a use, and each new region's ore means a
new ability, not more fuel.

## Phase 2: needs one new rig and one interior

### Burrower (new alien) and Alien Nest (new site)

Agreed with the human on 2026-11-19 (see "Design decisions for phases 2 and 3"); the
numbers are first guesses for config.

- **Verb:** spot the shaking rock; step back, then strike.
- **Where:** inside some ore nodes in the level-3 ring and beyond (a chance per node and
  a map cap), and only while the Alien Nest lives. Never in raids. Changed from "waits
  under rich ore" at the human's direction (chat, 2026-11-19: "I want the burrower to
  sometimes jump out of ores").
- **Tell:** an occupied rock gives a short, small shake every few seconds, jittered so
  it is not a metronome, with a little dust at its base and a quiet scrape heard only up
  close. Nothing on the HUD, no outline. The human's aim (chat, 2026-11-19): "New players
  will get scared but include subtle effects like a rock vibrating every few seconds that
  veteran players will spot."
- **The ambush:** only mining sets it off; walking past never does. The first pickaxe
  hit on an occupied rock makes it shake hard for `1.2 s`; the Burrower then bursts out
  at its base, dealing 30 damage in a 6-stud circle, and is exposed for 3 s. It has 120
  health and takes double damage while exposed. The rock pays its normal ore when mined.
- **The fight:** once it is in contact with a player it dives into the ground and
  resurfaces near that player, once or twice per encounter (rolled), each time with a
  dust trail running toward the player and a bulge before it erupts, then exposed
  again. After its last resurfacing it stays up and fights until killed (agreed
  2026-11-19).
- **If the player runs away** it digs into another rock nearby, which starts shaking,
  and keeps its extra ore. Otherwise it never leaves.
- **Reward:** killing it drops the extra ore (proposed: as much again as the rock
  holds) plus the normal kill rewards: fuel corpse, Index entry, kill quests.
- **Fair to a first-timer:** every eruption has its windup, and one eruption cannot kill
  a player from full health.
- **Cheap while hidden:** a hidden Burrower is only a mark on the node, not a living
  enemy. It becomes one, and counts against the enemy cap, only when it erupts. If the
  cap is full the rock keeps shaking and does not erupt that time.
- **Art fit:** all seven clips are used: buried and bulge for each resurfacing, then
  erupt, exposed, bite, dig away and death. The rock's shake, the dust trail and a
  crack-and-debris burst are node and effect work. The model is cut, rigged and
  animated in Blender only ([brief](../assets/burrower.md)).
- **Nest:** one per run in the level-4 ring. The core has 300 health and starts with
  two Burrowers and a Rifle Alien on guard. Each guard killed calls in more aliens,
  which land with the raid drop effect (streak and impact) but no cutscene (chat,
  2026-11-19: "Killing the aliens there should spawn more using the raid vfx just without
  a cutscene"). Destroying the core empties every rock on the map, pays a Crimson cache
  and makes the next raid one tier easier.
  - **Limit (agreed 2026-11-19):** reinforcements stop when the core dies
    or when a total per Nest is reached, scaled by crew size like raid waves, so the
    fight can't be farmed for fuel. They are drawn from the current day's raid mix and
    have their own share of the enemy cap.
  - **Art:** a nest mound; organic, so the human generates the mesh from the agent's
    reference prompts.

### Lava Tube (new site)

- **What:** an enclosed tunnel in the level-3 ring, one per run: a self-contained model
  on the surface (an entrance and a hollow rock shell), not a cave carved into the
  generated terrain.
- **Holds:** a dense Veridite and Gold pocket that always has one occupied rock, an
  Expedition cache, a Data Tape, and an air pocket at the far end that refills each
  player's oxygen once per run.
- **Dark inside:** the camera flashlight (`CameraFlashlightController`) already lights
  the way, so no Flare is needed; a Flare lights the whole chamber. In the dark the
  Burrower's scrape is heard before the shake is seen.
- **Why:** the first indoor space, and a trip that only works if someone plans the air.
- **Art:** a modular tunnel kit (hard-surface rock, three pieces), scripted in Blender
  and sampled before it is built in full.

## Phase 3: the night and the Stalker

### Day and night

Added at the human's request (chat, 2026-11-19: "just add it to phase 2 or 3"). Today
the sky is always black with stars and a fixed sun (`WorldLightingConfig`, clock time
15.25); a day is 120 s (`RUN.DAY_LENGTH_SECONDS`); its last 15 s darken toward dusk
(`AmbienceConfig.MOOD.DUSK_SECONDS`); raids come every second day change and are already
called `NightRaid` in config. So the raid already plays the genre's night.

- **Moving sun and raid nights (first step).** The sun crosses the sky during each day,
  so the world shows how much of the day is left. At a day change with no raid, a short
  dusk and dawn, as the dusk grade does now. Before a raid day change the sun sets in
  time with the raid callout, the raid is fought in the dark with the dome and the
  generator as the light, and the sun rises when the raid is cleared (the day timer is
  already paused during raids, so the night lasts exactly as long as the raid). No rule
  changes: lighting and mood-grade work only. The dark must stay readable on a dim
  phone (blue-dark, never black), the sun moves in steps rather than every frame
  (shadow cost), and the human approves the look from screenshots.
- **Lunar Nights (event).** Seeded like meteor showers and counted on the raid cadence,
  so astronaut day skips don't add more: the first around day 10, then every 8–12 day
  changes, never on a meteor-shower day. A whole day goes dark and light becomes
  something to manage: Flares matter, ore veins glow and can be seen from far off, and
  the Stalker hunts.
- **Why here:** the Stalker is what gives the dark teeth. The moving sun needs nothing
  else, so it ships first, ahead of phase 2 (agreed 2026-11-19).

### The Stalker

- **Verb:** get to air or light.
- **What it does:** one creature that cannot be killed. In daylight it only watches from
  ridges outside the air. On a Lunar Night it hunts: it approaches a player who is alone
  and outside air, is stunned by a Flare, and will not enter air. A catch is a pounce
  for half the player's health, then it backs off for about 30 s; never a one-hit kill.
  Changed from "hunts from day 2" because a solo player is always alone (agreed
  2026-11-19).
- **Why:** it gives the oxygen tether a face and the game a mascot. It doesn't wait for
  the air relays in the direction report (B1); with night-only hunting, the dome and
  Flares are enough.
- **Art:** a hero creature. The model is cut, rigged and has six clips, in Blender only
  ([brief](../assets/stalker.md)).

## Design decisions for phases 2 and 3

Agreed with the human before the detailed spec (chat, 2026-11-19: "let's keep making
decisions on phase 2 and 3 so that we both agree on the overall design choices before
you write the spec"). The agent proposed each line; the human's answer follows it, and
the sections above are written to match.

**Burrower**

1. **Only mining sets it off;** walking past never does. **Yes.**
2. **An occupied rock pays double ore.** **Changed:** "mining gives same amount, if you
   kill it then it drops the extra ore. Ensure it runs into the ground and the reappears
   near the player once or twice once the player gets into contact with it."
3. **After digging away it moves into another rock nearby.** **Changed:** "only if the
   player runs away".
4. **Never in raids.** **Yes.**
5. **Tied to the Nest:** rocks are occupied only while the Nest lives. **Yes.**

**Alien Nest**

6. **As written** (two Burrowers and a Rifle Alien on guard). **Changed:** "that's not a
   lot of aliens. Killing the aliens there should spawn more using the raid vfx just
   without a cutscene."

**Lava Tube**

7. **A self-contained model on the surface,** not a carved cave. **Yes.**
8. **The dark is mood, not a lock;** no Flare required; one occupied rock in the pocket.
   **Yes.**
9. **The air pocket refills each player's oxygen once per run.** **Yes.**

**Night and the Stalker**

10. **The moving sun and raid nights ship first,** ahead of phase 2, once the human
    approves the look. **Yes.**
11. **The Stalker hunts only on Lunar Nights;** in daylight it watches. **Yes.**
12. **A catch is a pounce for half the player's health,** then it backs off for about
    30 s. **Yes.**
13. **Lunar Nights:** the first around day 10, then every 8–12 day changes, never on a
    meteor-shower day. **Yes.**
14. **Don't wait for air relays.** **Yes.**

**Two follow-ups, agreed:** after its last resurfacing the Burrower stays up and fights
until killed; Nest reinforcements stop when the core dies or a total per Nest (scaled by
crew size) is reached, so the fight can't be farmed. **Yes to both** (chat, 2026-11-19).

**Defaults, not objected to:** the Nest and the Lava Tube each get a Data Tape
(10 and 11, text drafted by the agent); both new sites go into one world-generation
change so the seed sweep runs once, with its time cost stated before it starts; the
Nest follows the Burrower's art route (the agent writes reference prompts, the human
generates the mesh), and the tunnel kit is scripted in Blender and sampled before it
is built in full.

## Server and client split

- **Server:** all spawning, behaviour, damage, fuel drain, beacon progress, meteor
  timing and landing points, cache and blueprint grants, tape grants, recipe unlocks.
- **Client:** effects, markers, the beacon ring and progress arc, the horizon beam, the
  meteor warning ring, tape text in the Index.

## Remotes

None new. The beacon uses a server-owned prompt as supply caches do. Flare, Med Gel
and Scanner use the existing item-use path, which already validates ownership, cooldown
and state. Flare throw direction comes from the client and is clamped on the server to
a maximum range and a finite unit vector.

## Data saved

- **Index:** nine tape entries and three alien entries (Sapper, Burrower, Stalker),
  through the existing Index save.
- **Tape Coins:** a one-time grant id per tape, through the existing once-only grant.
- Nothing else. Blueprints, beacons and nests are per run.

## Config keys (new)

`ENEMIES.SapperAlien`, `ENEMIES.BurrowerAlien`; `RAID.SCHEDULE` entries from day 25;
`POI.CrashedProbe`, `POI.LavaTube`, `POI.AlienNest`; `BEACON.*`; `METEOR.*`;
`CRAFTING.RECIPES.Flare / MedGel / Scanner` with `requiresBlueprint`; `TAPES.*`;
`CacheCatalog` blueprint entries; Index entries.

## What this touches, and the risks

- **World generation.** `POICatalog.MAX_TOTAL` is 16 and every POI type is hosted by
  named formations in the seeded manifest. Adding the Probe, the Lava Tube and the Nest
  means new formation hosts and a seed sweep. This is the costliest part; phase 1 adds
  only the Probe, in the camp's reserve where there is room.
- **Enemy cap.** `ENEMIES.GLOBAL_LIVING_CAP` is 16. Beacon and nest guards must count
  against it and must not starve a raid.
- **Raid balance is unmeasured.** The direction report asks for the first raids to be
  timed before any change. The Sapper replaces a Scythe, so totals hold, but its fuel
  drain needs a played check at days 25 and 50.
- **Fuel is over-supplied today**, so a Sapper may not hurt until the fuel curve is
  rebalanced (report C1). It is still worth shipping for the behaviour.
- **Healing.** Med Gel is the first healing item. If default health regeneration is on
  (the audit could not confirm it), its numbers need another look.
- **Phone performance.** Meteors and the beacon fight add effects on the lowest device;
  no device figure exists yet.
- **Art.** Phase 1 needs none. Phase 2 needs a rig and a tunnel kit. Phase 3 needs a
  hero creature.

## Analytics

Through `GameAnalytics`: `SiteVisited` (site type, day band), `BeaconResult` (outcome),
`MeteorNodeMined`, `BlueprintFound`, `TapeFound`, and `PlayerDeath` causes `Burrower`
and `Meteor`.

## Tests

- Rules tests: Sapper targeting and drain; beacon progress, reset and retry; meteor
  schedule (never on a raid day, spacing); blueprint gating of recipes; once-only tape
  pay; Burrower trigger and exposure window.
- World generation: a seed sweep proving the Probe always places within reach of the
  base tank and clear of raid corridors.
- Offline runners and strict type check as usual.

## Acceptance checks (phase 1)

1. A new run always has a Crashed Probe 80–110 studs from camp; a base-tank player can
   walk there, open the cache and return with air to spare, on a phone.
2. The Probe's cache holds the Flare blueprint; the Flare recipe then shows in the
   fabricator for the whole crew and costs 1 Rosalite.
3. From day 25 a raid includes one Sapper. Left alone it drains fuel and the bar shows
   it; two knife hits kill it. Wave totals match the day's tier.
4. A beacon can be completed by one player with the first oxygen upgrade, and cannot
   with the base tank. On success a beam marks the next site and a pod lands at the
   next day change.
5. A meteor shower is announced a day ahead, never lands on a raid day, and its nodes
   vanish after 150 s. The landing ring is visible on a phone.
6. Each tape adds its Index entry and pays 10 Coins once; a second pickup in another
   run pays nothing.
7. Two clients: a blueprint found by one unlocks the recipe for both; a beacon's ring
   counts either player.
8. No new console errors or warnings; frame rate on the test phone does not drop
   during a meteor shower (number recorded).

## Open questions

1. Approve phase 1 only (recommended), or phases 1 and 2 together?
2. Sapper from day 25, or earlier so more players meet it? Half of 99 Nights players
   never reach day 10.
3. Should blueprints be per run (as written) or unlock for the account the first time
   they are found? Per run keeps exploring necessary; per account is a return hook.
4. Tape text: do you want to write the story lines, or should I draft them for your
   edit?
5. Is the UI artist available for three item icons, the beacon ring and the meteor
   banner?
