# NestSystem

## Purpose

The Alien Nest's fight, phase 2 step 4 of [exploration-phase-2](../specs/exploration-phase-2.md),
built 2026-11-20 by a Claude subagent. The Nest site itself (placement, placeholder, sockets) is
step 3 ([MapGenerationSystem](MapGenerationSystem.md#the-lava-tube-and-the-alien-nest-2026-11-20)).
- One Nest per run, in the level-4 ring. Its core is a 300-health target guarded by two buried
  Burrowers and a Rifle Alien.
- Each Nest alien killed calls in another, dropped in with the raid landing effect, up to a total.
- Destroying the core:
  - releases a Crimson cache;
  - quiets every occupied rock;
  - makes the next raid one tier lighter;
  - tells the crew.

It exists only with `ExplorationPhase2Config.SITES_ENABLED` (**false**). With the flag off there is
no Nest in the world, so `NestSystem` binds nothing and its loop never starts. Sources:
[NestSystem](../../src/server/Systems/NestSystem.luau),
[NestRules](../../src/shared/Modules/NestRules.luau),
[NestConfig](../../src/shared/Config/NestConfig.luau),
[NestArrival](../../src/server/Modules/NestArrival.luau).

## How it works

- **Binding:** at `Init` (priority 94) it looks in `Workspace.GameMap.Generated.POIs` for the Model
  whose `POIId` is `AlienNest` (`EXPLORATION_PHASE_2.NEST.POI_ID`). It reads that site's `Core`,
  `Guard_01..03` and `Drop_01..04` sockets from `Sockets.GameplaySockets`. With none, `HasNest()`
  is false and nothing else runs. Source: `bindSite` in
  [NestSystem](../../src/server/Systems/NestSystem.luau).
- **Activation:** a 0.25 s scan (`SCAN_SECONDS`). The site wakes once these all hold:
  - the run is active and past `CONTENT.ENCOUNTER_MINIMUM_DAY`;
  - the generator has reached the site's `RequiredGeneratorLevel` (4);
  - the level's band is ready;
  - a living run player is within the content profile's `encounterActivationRadiusStuds` (100) of
    the site's PlacementRoot.

  This is POIEncounterSystem's gate. Then:
  - **The core** spawns at the `Core` socket: `EnemySystem.Spawn("NestCore", ...)`, the inert
    enemy ([EnemySystem](EnemySystem.md#inert-enemies-and-the-nest-core-2026-11-20)). It never
    despawns; a failed spawn warns once and retries each scan. It takes its damage looks as it loses
    health (see "The authored mound and core wired" below).
  - **The reinforcement total** is fixed: `NestRules.ReinforcementTotal(6, 2, participants)`, so 6 +
    2 per run participant after the first.
  - **The Rifle Alien** stands at `Guard_03`, facing out from the core, spawned as POI guards are
    (`canTargetShield = false`, source `Nest/<POIInstanceId>`), `SPAWN.LIFT_STUDS` over the ground
    under the socket (`standingSpot`; reinforcements too).
- **The buried guards:**
  - They wake once, while the core lives, when a living player comes within `WAKE_RADIUS_STUDS` (18)
    of the core socket (3D distance; `NestRules.ShouldWake`), or when the core first loses health
    (its Humanoid's `HealthChanged`, in `spawnCore`), so a rifle can't take it from out of range
    without waking them. A hit also sets them on the shooter (below).
  - Each wakes through `BurrowerSystem.SpawnGuard` at `Guard_01` / `Guard_02`
    ([BurrowerSystem](BurrowerSystem.md#nest-guards-2026-11-20)). It bulges up, erupts, is dazed,
    then fights at its post with no dives and never moves to a rock.
  - A guard with no room yet (Nest budget or global cap) retries each scan.
  - If the core dies first, the guards still buried never wake: they go quiet with the rocks.
- **Reinforcements:**
  - When any Nest alien dies (guard or reinforcement, not the core), one more is called while the
    core lives and `landed + pending < total` (`NestRules.ShouldCallReinforcement`).
  - Its landing is published `REINFORCEMENTS.DELAY_SECONDS` (2.5) minus `ARRIVAL.LEAD_SECONDS` (1.5)
    after the death, at the next drop socket in turn (`NestRules.DropSocketIndex`). The alien spawns
    at the drop time, so it lands 2.5 s after the kill.
  - Landings wait for room. Living Nest aliens plus landings still falling must be under `BUDGET`
    (4), and `EnemySystem.HasLivingCapacity(1)` must hold. Landings are at least
    `ARRIVAL.MIN_GAP_SECONDS` (0.5) apart, so each reaches the clients.
  - A spawn that fails at the drop time retries `RETRY_SECONDS` (1) later with a fresh landing.
  - **The type** comes from `RaidDirector.GetRecurringTierWaves(current day)`: the day's recurring
    tier, without relief. It is a weighted pick by each type's count across the tier's waves,
    without `EXCLUDED_TYPES` (Sappers) (`NestRules.ReinforcementComposition`,
    `PickReinforcementType`).
  - Kills pay normal rewards. When the core dies, landings in flight give up: one already falling
    has shown its effect and spawns nothing.
- **When the core dies** (its Humanoid's `Died`, whatever killed it), in `onCoreDied`:
  1. Its glowing body turns invisible at once, leaving the site's own dull `Core` part. EnemySystem
     removes the body after `ENEMIES.OBJECTIVE_CORPSE_SECONDS`.
  2. `POILootSystem.Release(instanceId)`: the held `NestCache` (a `CrimsonCache` at `Loot_01`)
     spawns on POILootSystem's next scan ([POILootSystem](POILootSystem.md#held-loot-2026-11-20)).
     Opening it grants the Nest's tape (`TapeAlienNest`, since step 6).
  3. `BurrowerSystem.SetNestAlive(false)`: every occupied rock goes quiet. Burrowers already out,
     guards included, keep fighting.
  4. `RaidDirector.GrantRaidRelief()`: the next recurring raid is one tier lower, never below
     Scouts, once ([RaidDirector](RaidDirector.md#nest-raid-relief-2026-11-20)).
  5. Every run participant gets `NOTICE_TEXT` through
     [FieldNotice](../../src/server/Modules/FieldNotice.luau), the field-item notice path: "Nest
     destroyed. The ground goes quiet, and the next raid will be lighter."
- **The Nest gate:** with a Nest in the world, `SetNestAlive(true)` when the run goes Active, until
  the core dies. BurrowerSystem already resets to alive itself, so with no Nest the step-2 default is
  unchanged.
- **Per run:** every run state change runs `resetRun`, which clears the core, guards, counts, landings
  and token, and calls `NestArrival.Clear()`. A run token stops delayed landings and death handlers
  from an earlier run. The relief flag resets in RaidDirector.

### The landing effect outside raids

[NestArrival](../../src/server/Modules/NestArrival.luau) publishes four Workspace attributes:
`NestArrivalPosition`, `NestArrivalAt` (server time), `NestArrivalFacing` (flat, toward the core)
and then `NestArrivalRevision`. This is `RaidArrival.publishDrop`'s pattern with its own names.
[RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau)
(`reconcileNestArrival`) handles them:
- It plays the `RaidLanding` template through VFXEmit at `NestArrivalAt - ImpactTime`, then the drop
  sound at the spot at the drop time, at any raid state.
- There is no camera kick and no helmet interference.
- The raid lighting sweep plays only when the local character is within `LIGHTING_RADIUS_STUDS` (40)
  (`NestRules.ShouldSweepLighting`).
- A late revision (past `RAIDS.STATE_POLL_INTERVAL_SECONDS`) plays nothing.
- The run ending stops a landing in progress.

## Remotes and data

No new remotes and nothing saved. Hits on the core use the existing melee and rifle paths. Workspace
attributes: the four `NestArrival*` above. POI model: `LootState` gains `Held`
([POILootSystem](POILootSystem.md)).

## Debug commands

In [StudioDebugHook](StudioDebugHook.md#nest-commands-2026-11-20):
- `NestStatus` (read-only, any active-run phase), for example
  `site=AlienNest_01 active=true core=300/300 guards=Buried pendingGuards=0 rifle=Spawned living=1/4
  landed=0/6 calling=0 relief=false nestAlive=true cache=Held`. `active=false(<why>)` gives the
  reason, such as `Level=2/4`, `BandNotReady` or `NoPlayerInRange`. `site=None` means no Nest.
- `DestroyNestCore` damages the core to death through `EnemySystem.Damage` as the first living
  participant. Done is `CoreKilled`; the death handler lands a moment later, so read `NestStatus`.
  Refusals: `NestRefused:NoNest|NotActive|CoreAlreadyDead|CoreNotSpawned`.
- `WakeNest` wakes the buried guards as if a player had come close. Done is
  `NestWoken:Spawned=<n>:Pending=<m>`. Refusals: `NoNest`, `NotActive`, `CoreDead`, `AlreadyAwake`.
- `HitNestCore` lands one 1-point hit on the core through `EnemySystem.Damage` as the first living
  participant, so the wake and the chase run. Done is `CoreHit:<health>/<max>`. Refusals: `NoNest`,
  `NotActive`, `CoreDead`, `NoPlayer`, `CoreNotSpawned`, `CoreTooLow`, `DamageRefused`. A first
  participant with no HumanoidRootPart still gets `CoreHit` but starts no chase (the hit signal needs
  a living player with a root); `chase=None` in `NestStatus` shows it.
  `NestStatus` ends with `chase=<UserId>:<seconds left>s` or `chase=None`.
- `GoToSite:<POIId>` stands the first living participant 10 studs beyond the site's first entrance.
  At the Nest that is about 25 studs from the core: outside the wake radius, inside activation.

## Config

[NestConfig](../../src/shared/Config/NestConfig.luau), as `GameConfig.NEST`:
- `CORE_ENEMY_TYPE` (`NestCore`) and `CORE_HEALTH` (300). `ENEMIES.NestCore.maxHealth` reads it.
- `SOURCE_ID_PREFIX`, `SCAN_SECONDS`.
- `SOCKETS`: the folder and socket names.
- `WAKE_RADIUS_STUDS` (18) and `RIFLE_GUARD_TYPE`.
- `BUDGET` (4).
- `REINFORCEMENTS`: delay 2.5, base 6, per extra player 2, excluded `SapperAlien`, fallback
  `SwordAlien`, retry 1 s.
- `RAID_RELIEF_TIERS` (1) and `NOTICE_TEXT`.
- `ARRIVAL`: the attribute names, lead 1.5 s, gap 0.5 s, lighting radius 40.
- `CORE_STAGES` (2026-11-21): the stage folder (`NestCoreStages`), the pivot part's name (`Pivot`),
  and the stages, highest threshold first: `Stage2` at 2/3 health or less, `Stage3` at 1/3.
- `SPAWN` (2026-11-21): `LIFT_STUDS` 4.5, `PROBE_UP_STUDS` 3, `PROBE_DOWN_STUDS` 20.

`NestRules.ValidateConfig` checks it at `Init`. The content profile `AlienNest`
([POICatalog](../../src/shared/Config/POICatalog.luau)) holds `encounterActivationRadiusStuds = 100`
and the held `NestCache`. The global living cap rose 21 to 25 for `BUDGET`.

## Tests

[NestRulesTests](../../src/server/Tests/NestRulesTests.luau) (158 checks since 2026-11-21, in the
default rules run; passes with `--sites on` too):
- config validation and the agreed numbers;
- the core and guard definitions;
- the budget sum;
- wake;
- totals by crew size, and a simulated solo fight landing exactly 6;
- the composition and weighted pick for every tier;
- drop sockets;
- relief tiers;
- the lighting rule;
- the core's damage stages (`CoreStageIndex` at and around 200 and 100 of 300, bad input) and their
  config checks;
- the spawn lift above the Rifle Alien's 3.91-stud legs;
- the site's held cache and sockets.

[RaidPresentationRuntimeTests](../../src/server/Tests/RaidPresentationRuntimeTests.luau) covers the
client landing: timing, outside a raid, no kick, the sweep by distance, late and run-ended landings.
[StudioDebugCommandRulesTests](../../src/server/Tests/StudioDebugCommandRulesTests.luau) covers the
four commands' parsing, gates and hook paths.

## Studio check (2026-11-20)

Game place, sites flag on for the check, fast mode, solo, seed 104729, code placeholders, driven
from the server with the test player's health raised. Full record in the spec's
[step 4 notes](../specs/exploration-phase-2.md#step-4-the-nest-fight-2026-11-20).
- Activation at day 2 within 24 studs: the core at 300/300 and the Rifle Alien at its post.
- A hit on the core woke both guards. They fell through the ground on erupting until
  `BurrowerSystem.setAnchored` stood a falling Humanoid back up
  ([BurrowerSystem](BurrowerSystem.md#nest-guards-2026-11-20)); after it they held the pad and bit
  a player stood beside them.
- A guard kill landed a Sword Alien at a drop socket 2.5 s later (landing published at 1.1 s).
- `DestroyNestCore`: the ball hidden, relief pending, the gate off, the Crimson cache Sealed at
  `Loot_01` with its prompt, and the notice on the player.
- No errors or warnings besides the code-placeholder notices.

## Known issues

- **Not checked in Studio** (verify):
  - the landing effect and sound on screen (locked screen), the health bar over the core and
    after a stage swap;
  - melee reach on the mound: the core's centre sits 8.61 studs up, so a player must climb;
  - rock marks clearing when the core dies (none were occupied in the check);
  - relief dropping a higher tier (the check's next raid was Scouts, the floor);
  - a phone; two clients.
- **Ranged play:** answered 2A, see "A core hit sets the Nest on the shooter" below.
- **Meteors can't hurt the core:** EnemySystem gives an inert enemy no damage without a source
  player ([EnemySystem](../../src/server/Systems/EnemySystem.luau), `EnemySystem.Damage`).
- **Crimsonite at level 4:** the Nest's Crimson cache can roll Crimsonite, so with the flag on the
  Index shows it in range from Shield Level 4, not 5 (`IndexRulesTests` is flag-aware). Kept on
  purpose: the human answered 3A ([spec](../specs/exploration-phase-2.md#the-three-open-questions-from-the-build-answered-2026-11-20)).
- **Phone performance:** the cap rise to 25 is unmeasured (spec risk). Measure the Nest fight before
  the flag goes on.
- **The core sounds like an alien:** hits play the generic `alien_hurt` / `alien_death` cues and the
  ichor burst ([EnemyPresentationController](../../src/client/Controllers/EnemyPresentationController.luau)
  presents every Enemy-tagged model). Step 6 added `nest_core_hit` and `nest_core_destroyed`
  (`CombatFeedbackConfig.ENEMY.CUES_BY_TYPE`); until their takes are uploaded the generic cues
  still play. The ichor burst stays.

## Analytics and the tape (2026-11-20)

Step 6, first part ([exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20)).
- **`NestDestroyed`** is logged in `onCoreDied` through
  [RunEventLog](../../src/server/Modules/RunEventLog.luau), against a living crew member (an inert
  enemy credits no killer). Value: the day. Fields: the party size, the reinforcements landed so
  far (`landed`, as text) and the day band.
- **The tape:** the Nest's Crimson cache grants `TapeAlienNest` ("The Nest") when opened
  ([TapeSystem](TapeSystem.md#the-phase-2-tapes-2026-11-20)).
- **Studio check** (both flags on for the check, seed 104729, day 3, level 4): `DestroyNestCore`
  logged `NestDestroyed` value 3 with `1,0,3-6`; `OpenCache` at the released cache logged `TapeFound`
  for `AlienNest`.

## A core hit sets the Nest on the shooter (2026-11-20)

The human answered the ranged-play question with 2A ([spec](../specs/exploration-phase-2.md#the-three-open-questions-from-the-build-answered-2026-11-20)). Sources:
[NestSystem](../../src/server/Systems/NestSystem.luau), [NestConfig](../../src/shared/Config/NestConfig.luau),
[EnemySystem](../../src/server/Systems/EnemySystem.luau).
- **What happens:** every hit a player lands on the core (`EnemySystem.OnHitByPlayer`, filtered to the
  core) sets each living Nest alien on that player for `CORE_HIT_CHASE_SECONDS` (8) through
  `EnemySystem.Provoke`. That is the chase a direct hit already gives an alien: it ignores their
  leash and lose radius. Each hit starts the 8 seconds again, and the last player to hit wins.
- **Late arrivals join:** `track` calls `joinChase`, so a guard woken by the hit, the Rifle Alien or
  a reinforcement that comes up during the chase gets the time left (`NestRules.ChaseSecondsLeft`).
  A guard still erupting keeps it and takes it up when BurrowerSystem hands it back.
- **When it ends:** they go back to their posts, as before. The core dying, the run changing or the
  chase target leaving clears the chase target; aliens already provoked keep the rest of their time.
  A target who dies stays named in `NestStatus` until the chase runs out, but `Provoke` refuses a
  dead player, so no alien joins after that.
- **Two players:** the last to hit the core wins, so aliens can switch between a player hitting the
  core and one hitting them (verify how that plays).
- **Studio check** (game place, both flags on for the check only, seed 104729, solo, level 4):
  - The player stood 60 studs from the core, past the guards' 30-stud leash. One `HitNestCore`:
    the Rifle Alien took the player at once, the two guards erupted and joined about 4.5 s later, ran
    from about 14 to 28 studs from the core toward the player, and went back when the 8 s ran out.
  - A hit every 3 s for 14 s: both guards followed to 66 studs from the core and bit the player;
    `NestStatus` read `chase=<UserId>:6.8s`. No errors.
- **Found in the check, not caused by this change:** the Nest's Rifle Alien was stuck before the
  first hit, so the check didn't show it closing in. See "Known bug: Nest aliens spawn buried".

## Known bug: Nest aliens spawn buried (found 2026-11-20, fixed 2026-11-21)

**Fixed 2026-11-21:** they now spawn `SPAWN.LIFT_STUDS` over the ground found under the socket. See
"The authored mound and core wired" below. The original notes follow.

Parked by the human ("if it's not game breaking let's worry about it later"). Must be fixed
before the flags go on. Found by Claude in Studio (game place, both flags on for the check only,
seed 104729, level 4).
- **What happens:** the Rifle Alien is in `Freefall` with `FloorMaterial = Air` from its first
  frame. It slides about 30 studs downhill at up to 24 studs/s (its walk speed is 10), then stays in
  `Freefall` for good with its root 0.4 studs above Rock terrain. It never moves or reaches its
  post again.
- **Cause:** `NestSystem.spawnAlien` passes the socket's position as the spawn pivot, and the
  templates' pivot is the HumanoidRootPart: 3.91 studs above the feet for the Rifle Alien, 3.57 for
  the Sword Alien, 2.91 for the Brute. The Nest's `Guard_03` and `Drop_01..04` sockets are 0.5 studs
  above the site floor (`NEST.PLACEHOLDER` in ExplorationPhase2Config), and the terrain under them
  sits within about 0.2 studs of the socket (36.07 over `Guard_03` at 35.91). So the legs start about
  4 studs underground: the 7 colliding body parts get pushed out sideways (the slide), and the
  Humanoid's floor check starts below the surface, so it never lands. Stuck recovery only re-paths
  and jumps, and a Humanoid in `Freefall` can't jump.
- **Also hits reinforcements:** they land at the `Drop_*` sockets through the same `spawnAlien`, so
  each one should spawn buried too (not seen: no guard was killed in the checks; verify). The
  Burrower guards are fine: `BurrowerSystem.SpawnGuard` probes the ground itself.
- **For comparison:** other sites' `EnemySpawns` sockets sit about 2-3 studs above the ground, and
  SignalBeaconSystem lifts its attackers `SPAWN_LIFT_STUDS` (4) above a ground hit.
- **Likely fix:** in `spawnAlien`, raycast down from the socket to the ground and lift by the
  template's pivot-above-feet plus a little clearance (or a config lift, as the beacon does), then
  re-run the Studio check including a killed guard's reinforcement.

## The authored mound and core wired (2026-11-21)

The human's models, cleaned up and installed by the asset session ([alien-nest](../assets/alien-nest.md),
[nest-core](../assets/nest-core.md)), merged as a fast-forward to f3768c2 at the human's request
("Yes, wire the Nest"). Sources: [NestSystem](../../src/server/Systems/NestSystem.luau),
[NestCoreStages](../../src/server/Modules/NestCoreStages.luau), [NestRules](../../src/shared/Modules/NestRules.luau),
[NestConfig](../../src/shared/Config/NestConfig.luau), [GameConfig](../../src/shared/Config/GameConfig.luau)
(`ENEMIES.NestCore`), [EnemyFactory](../../src/server/Modules/EnemyFactory.luau).
- **The mound:** `ServerStorage.Assets.POIs.AlienNest_Mound`, the registry's only AlienNest variant,
  so `NEST.PLACEHOLDER` isn't built with the flag on. The same 30 × 30 footprint. Its `Core` socket
  rose from 7 to 8.61 (the authored core's centre, its cage on the cup floor) and `Loot_01` moved
  6.5 studs left. No code reads those positions except through the sockets. It has no `Core` part,
  so when the core dies the cup is left empty (step 6's destroy effect isn't built).
- **The core:** `ENEMIES.NestCore` lost `codePlaceholder` and `placeholderBall`. EnemyFactory's
  ball builder and its validation are gone (the box placeholder stays for other types).
  The template is `HumanoidRootPart` (the orb's centre), `Head` (Neon) and `Cage`.
- **Damage stages:** `NestRules.CoreStageIndex(health, max, fractions)` gives how many stages the
  health has reached. The core's `HealthChanged` handler (`updateCoreStage`) applies a new one
  through `NestCoreStages.Apply`:
  - It clones the stage's parts (all but `Pivot`) to the same offsets from the live root as from the
    stage's `Pivot`, unanchored, massless, non-colliding, in the root's collision group, and welds
    each to the root.
  - It removes the old parts and the root's welds to them.
  - The health bar re-measures from the new `Head` (EnemyHealthBarController listens for it).

  Stages only go forward, a big hit can skip one, and the killing hit doesn't swap. The guards'
  wake runs first, and a swap that throws or finds no stage is caught, keeps the old look and is
  retried on the next hit. A missing stage or core template warns at `Init`. `NestStatus` shows
  `stage=` (1 to 3).
- **Buried spawns fixed:** the Rifle guard and reinforcements spawn through `standingSpot`. It
  raycasts down from `PROBE_UP_STUDS` over the socket to `PROBE_DOWN_STUDS` under it, colliding
  parts only (`RespectCanCollide`), skipping characters and `Workspace.Runtime`. It spawns them
  `LIFT_STUDS` (4.5) over the hit, or over the socket if nothing is found, facing out from the core.
  The tallest root over its feet among the types that can land here is the Rifle Alien's 3.91,
  measured on the templates 2026-11-21 (Sword 3.57, Brute 2.90, Sapper 2.50, excluded anyway). The
  Burrower guards were never affected (`BurrowerSystem.SpawnGuard`).
- **Checks:**
  - **Offline:** the rules runner passes 60 suites with defaults, `--sites on` and `--probe off`.
    luau-lsp shows no errors in touched files.
  - **Studio** (game place, sites flag on for the check only, fast mode, solo, seed 104729,
    level 4 by `AddFuel`, `GoToSite:AlienNest`):
    - Variant `Mound`; the core at the `Core` socket at 300/300, stage 1.
    - The Rifle Alien `Running` on Slate with its root 3.9 studs over the ground, not buried.
    - Health set to 200: stage 2's `Head` and `Cage` swapped in, their offsets from the root matching
      the stage model to 0.0001 studs, two welds (the template's two gone). Guards woke as before.
    - A real `HitNestCore` after the swap landed (200 → 199).
    - Health set to 100: stage 3's `Head`, `Cage` and `Heart`, three welds, `NestStatus` stage=3.
    - The Rifle Alien killed: a Sword Alien landed 2.6 s later and stood `Running` on Slate, root
      3.5 studs over the ground. The run then ended because the player died to the woken guards.
    - No errors from these systems.
- **Not checked:** how the stages and the health bar look on a rendering client (locked screen); the
  core's death with a swapped stage (the run had ended; `onCoreDied` hides every part as before);
  walking up the mound; a phone; two players.

## The core's hit and destroy effects (2026-11-21)

`CombatFeedbackConfig.ENEMY.EFFECTS_BY_TYPE` gives the core `NestCoreHit` and `NestCoreDestroy`
(templates in `ReplicatedStorage.Shared.Assets.VFX`), which
[EnemyPresentationController](../../src/client/Controllers/EnemyPresentationController.luau) plays
through VFXEmit in place of the ichor burst and its flash: the hit pulled `hitTowardCameraStuds`
(2.4) toward the camera, past the orb's surface (radius about 2.1), at most every
`hitMinIntervalSeconds` (0.25) per core so at most two copies and their lights overlap; the destroy
at the core's centre. The server now hides the dead core after `NEST.CORE_HIDE_DELAY_SECONDS` (0.25,
the destroy effect's `ImpactTime`), so its glow implodes into the orb rather than over an empty cup
(`onCoreDied`; checked under `ENEMIES.OBJECTIVE_CORPSE_SECONDS` in NestRulesTests). A missing template
warns once and the ichor plays. With the cup left empty when the core dies, the destroy effect
(its glow implodes, a flash and shards, smoke from the cup) carries that moment.
- **Studio check** (game place, sites flag on for the check only, seed 104729, solo, the player kept at full health,
the client camera pinned at the Nest (the locked screen doesn't move it); a client listener logged
each effect copy appearing): two `HitNestCore` hits each played `NestCoreHit` at the core; the kill
  played `NestCoreDestroy`. No warnings. The looks weren't seen. The hit offset, the 0.25 s limit and
  the hide delay came after this check and were checked offline only.
- The damage stages' glow fading is the stages themselves (stage 2's crystal is textured, stage 3's
  heart a dim Neon).

## Spawn check (2026-11-22)

- **Asked** (human, via the main session): "ensure the alien nest is actually spawning".
- **It spawns.** `ExplorationPhase2Config.SITES_ENABLED` is true. World generation places
  `Workspace.GameMap.Generated.POIs.AlienNest_01` at run start (attributes `RequiredGeneratorLevel=4`,
  `AssetName=AlienNest_Mound`, mound and 25 collision parts), with its guards buried.
- **It wakes only at generator level 4, with a player in range** (by design): `NestStatus` read
  `active=false(Day=1/2)` on day 1, `active=false(Level=1/4)` at level 1, `active=false(NoPlayerInRange)`
  at level 5 away from it, and `active=true core=300/300 rifle=Spawned living=1/4` once the player stood
  25 studs from it (NestCore, a Lancer guard and two Sword guards present).
- **Below level 4 the player can't reach it:** this run's Nest stood 435 studs from camp, outside the
  revealed area, and [MapRevealSystem](MapRevealSystem.md) pulled a teleported player straight back.
  `GoToSite:AlienNest` then reports `AtSite:...:25studs` although the player never arrived; raise the
  generator to level 4 first (`AddFuel`). A player who never reached level 4, or never went to the
  outer band, sees no Nest.
