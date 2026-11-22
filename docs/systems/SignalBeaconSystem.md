# SignalBeaconSystem

## Purpose

The Signal Beacon is the first objective out in the world that isn't "pick something up". A mast
stands beside each Crashed Cargo Lander site (level 2). A crew member holds its prompt for 1 s to
switch it on. The crew then keeps someone within 30 studs for 45 s while two Sword Aliens (the
spec's "Scythes") and a Sapper attack the mast.

- **Success:** 15 Coins to the party (30 until the 2026-11-22 economy rebalance), a light beam over the nearest unvisited site, and a supply
  pod at camp at the next day change.
- **Failure:** leaving the ring past a 3 s grace, or losing the mast, puts it on a 60 s cooldown.

Built 2026-11-18 from the [exploration-content spec](../specs/exploration-content.md) (phase 1,
"Signal Beacon") and the [art brief](../assets/signal-beacon.md).
[SignalBeaconSystem.luau](../../src/server/Systems/SignalBeaconSystem.luau)

## Code

- Server: [SignalBeaconSystem.luau](../../src/server/Systems/SignalBeaconSystem.luau), priority
  104. It owns the masts, the hold, the attackers, the rewards, the pods, the notices and the
  analytics.
- Rules: [SignalBeaconRules.luau](../../src/shared/Modules/SignalBeaconRules.luau), pure. They cover
  activation gates, the ring, the hold step (progress, grace, loss, success), damage and drain,
  site choice, spawn and pod spot order, the model contract, the placeholder checks and config
  validation.
- Mast model: [SignalBeaconModelFactory.luau](../../src/server/Modules/SignalBeaconModelFactory.luau).
  It uses the installed `ServerStorage.Assets.Props.SignalBeacon` when valid, and otherwise builds
  a code placeholder in the same contract.
- Enemy objectives: [EnemyObjectiveRules.luau](../../src/server/Modules/EnemyObjectiveRules.luau)
  and [EnemySystem](EnemySystem.md#objective-targets-2026-11-18).
- Config: [SignalBeaconConfig.luau](../../src/shared/Config/SignalBeaconConfig.luau), exposed as
  `GameConfig.BEACON`.
- Client: [SignalBeaconController.luau](../../src/client/Controllers/SignalBeaconController.luau),
  priority 62, cosmetic only.
- Supply pod: `CacheCatalog.DEFINITIONS.SupplyPod`
  ([CacheCatalog](../../src/shared/Config/CacheCatalog.luau)), spawned through
  [LootCacheSystem](LootCacheSystem.md).

## How it works

### Masts

- **One per `CrashedCargoLander` site**, spawned at run time under
  `Workspace.Runtime.SignalBeacons`, not inside the POI model. Masts are not in the world manifest,
  so world digests don't change.
- **Placement:** the site's PlacementRoot frame at local offset `(-4, 0, 25)`, yaw 0 (front -Z
  faces the court), grounded by a raycast that ignores the site model
  (`SignalBeaconConfig.MAST_LOCAL_OFFSET`).
- **When it appears:** a mast spawns once its site's `WorldBandReady` is true and the run is
  active. A hidden site gets no visible mast.
- **Streaming:** masts use atomic streaming, so a client gets the whole model or none of it.
- **Model:** an installed template must pass `SignalBeaconRules.CheckModelSummary`:
  - Archivable Model with `PrimaryPart = Root`;
  - a `Collision` folder with at least one part;
  - exactly one `Charge_1`..`Charge_6`, each with its `ChargeIndex`;
  - `TopLight` with a PointLight `BeaconLight`;
  - at least one part with `AnimGroup = "Dish"`, and a `DishPivot`;
  - `PromptAnchor`, `HealthAnchor` and `BeamOrigin` attachments;
  - no scripts, prompts, sounds or GUIs.

  Attachments are found anywhere in the model, because the installed mast keeps all four under
  Root (coordinator, 2026-11-18). An invalid or missing template warns once, and the placeholder
  is used instead.
- **Placeholder:** 26 parts including Root and two colliders, 17.95 studs tall, in the
  camp-machine palette. The offline tests check it against the same contract
  (`CheckPlaceholder`).

### States

`Dormant` → `Active` → `Done` (success; final for that mast for the rest of the run) or
`Cooldown` (60 s) → `Dormant`. The transitions are one pure state machine,
`SignalBeaconRules.Transition`, which the system drives with events:

- Only a run reset clears `Done`.
- A mast model removed by anything else (review fix, 2026-11-18) comes back in the same state:
  `Done` stays done, so it can never pay twice, and a cooldown keeps counting.
- An attempt cut off that way, or by the run ending, is logged as `Interrupted` and dropped.

- **Prompt:** "Switch On" on the `PromptAnchor`, 1 s hold. It is enabled only when all of these
  hold (`IsPromptEnabled`):
  - the mast is Dormant;
  - its site is reachable: generator level at least the site's `RequiredGeneratorLevel`, and that
    level ready (`MapGenerationSystem.IsLevelReady`), as in POIEncounterSystem;
  - no other mast is Active (one beacon at a time).
- **Trigger checks,** in the supply cache's order (`GetActivationRefusal`):
  - the player is still connected and a participant;
  - the prompt is enabled and the run is active;
  - the mast is Dormant, its site is reachable and no other mast is Active;
  - no cinematic is playing, and `RunState.CanPlayerAct` allows it;
  - the player has a living character;
  - a per-player 0.5 s cooldown has passed;
  - the player is within 10 + 4 studs of the anchor.

  The claim (state Active) happens before anything that could yield.

### The hold

- **Tick:** every 0.25 s on the server (`HOLD.TICK_SECONDS`), never per frame. A step longer than
  `HOLD.MAX_STEP_SECONDS` (1) counts as 1 s. Each tick runs inside `xpcall`; an error warns once
  per distinct message, and the loop carries on.
- **Progress** advances only while a living participant is within 30 studs of the mast root
  horizontally, and within 20 studs of its height. With nobody inside for more than 3 s, the
  attempt fails as `LeftRing`.
- **Losing the mast:** mast health at 0 fails the attempt as `MastDestroyed`. This is checked
  first, so it beats a finish in the same step.
- **Success:** 45 s of progress.
- **Run end:** when the run leaves Active, everything is cleaned up silently: survivors removed,
  masts, beams and pods destroyed, state reset.

### Attackers

- **Sword Aliens:** two spawn 2 s after switch-on.
- **The Sapper** spawns 12 s after switch-on.
- **Spawn points:** config offsets in the mast frame, 40-50 studs out on the far side from the
  lander and its flanks. Each attacker tries its first offset, then the rest in order. A point is
  used only when:
  - the ground ray hits Terrain, not a crate or the lander;
  - the ground's normal Y is at least 0.6;
  - a 4 x 6 x 4 box on it holds no colliding part.

  An attacker that can't spawn yet retries every tick.
- **Behaviour:** they spawn with `SpawnOptions.objective` (the mast), so they never go for the
  generator. A Sword Alien goes for the mast unless one of these holds:
  - a player hit it in the last `ENEMIES.DAMAGE_AGGRO_SECONDS` (8);
  - a living crew member is within `ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS` (10) of it and within
    `PLAYER_ANCHOR_RADIUS_STUDS` (30, the ring) of the mast.

  It keeps chasing an unprovoked player while they stay within `PLAYER_LEASH_RADIUS_STUDS` (14) of
  it and inside the anchor. The moment they leave the anchor, it goes back to the mast. When the 8 s
  aggro from a hit runs out, the same rules take over, so a player who stops hitting it and walks
  away from the mast loses it. The crew defends by drawing attackers off, but only within the ring.
  The Sapper never targets players; it latches onto the mast and drains its health, and never
  touches generator fuel.
  - **Proximity aggro was confirmed by the human** (chat, 2026-11-18: "Yes to all four", to "should
    a Sword Alien attack an unprovoked player standing next to it?").
  - **Aggro 10:** a Sword Alien striking the mast stops as soon as it is in reach, which is up to
    `MAST.HIT_RADIUS_STUDS` + its reach = 1.5 + 5.25 = 6.75 studs from the axis. A crew member
    hugging the far side (1.5 + `PLAYER_HALF_WIDTH_STUDS` 1 from the axis) is 9.25 studs away.
    `ValidateConfig` checks this (review fix, 2026-11-18).
  - **Leash 14:** 4 studs more than the aggro, so the target doesn't flip at the edge.
  - **Anchor 30, the ring (review fix, 2026-11-18):** without it, one crew member could walk both
    Sword Aliens away (they walk at 12, a walking player at 10) while another held the ring. Past
    100 studs from their spawn, every strike fails `canHitPlayer`'s spawn leash, so they would
    follow and whiff and the mast would only take Sapper damage. The anchor must also fit inside
    each attacker's spawn leash from every spawn point, so targeting and strikes agree.
    `canHitPlayer` measures in 3D from the spawn point, which is lifted 4 studs. The farthest offset
    (46.5) + 30 is about 76.6 studs, against a leash of 100. `ValidateConfig` checks this in 3D with
    the lift, and `EnemySystem.Spawn` checks each real spawn point (`GetAnchorError`, 3D). Terrain
    height inside the ring isn't counted; the margin is about 23 studs.
  - [EnemySystem](EnemySystem.md#objective-targets-2026-11-18) applies the radii through the pure
    `EnemyObjectiveRules.ChooseNearbyPlayer`; the beacon passes them in the objective.
- **Strikes** call the objective's `onStrike(enemyType)`, which removes
  `MAST.STRIKE_DAMAGE[type]`.
- **The Sapper's drain:** each tick removes
  `EnemySystem.CountObjectiveLatched(id, type) x MAST.DRAIN_PER_SECOND[type] x dt`.
- **On success, loss or run end,** `EnemySystem.EndObjective(id)` removes the survivors outright.
  There is no retreat presentation to reuse.
- **No kill rewards (review fix, 2026-11-18).** Without this, switching on, killing the three and
  stepping out every 60 s would be an endless tap of fuel corpses and kills. So objective aliens
  give nothing (`EnemyObjectiveRules.GrantsKillRewards`; the decision is the coordinator's):
  - no carryable fuel corpse: the ragdoll stays where it fell and is removed after
    `ENEMIES.OBJECTIVE_CORPSE_SECONDS` (4);
  - no `OnEnemyDefeated`, so no daily "Defeat" quest progress and no settlement kill count
    (`TotalEnemyKills`).

  There is no per-kill Coin payout to gate. Only the Index still records the Defeated stage, through
  the new `OnEnemyKilled`; it is a one-time discovery, not a payout. Raid and POI kills are
  unchanged.
- **Budget:** a dedicated budget of 3 (`ATTACKERS.ENEMY_BUDGET`). `ENEMIES.GLOBAL_LIVING_CAP` went
  from 16 to 19 = raid 12 + POI 4 + beacon 3 ([GameConfig](../../src/shared/Config/GameConfig.luau)).
  POIEncounterSystem's assertion and `SignalBeaconRules.ValidateConfig` both check the sum, so a
  beacon can never leave a raid or a POI guard short.

### Rewards

- **Coins:** `RunCurrencySystem.AwardParty(30)`. Each crew member's notice names their own share
  (`GetPartyShare`).
- **Site beam:** the nearest site to the mast that is unvisited (`POIEncounterSystem.HasVisited`),
  reachable, not this lander and not already marked (`ChooseSiteToMark`; ties go to the lower id).
  It is published as a `Mark_<id>` Folder with the site's position, so every client draws a beam
  even when the site's parts haven't streamed in. With no site left, there is no beam and the
  notice says so.
- **Beams clear once the site is visited** (`REWARD.CLEAR_BEAM_ON_VISIT = true`), a change from
  the spec's "for the rest of the run". The human confirmed it (chat, 2026-11-18: "Yes to all
  four").
- **Supply pod:** one is owed per success. At the next `RaidDirector.OnDayChangeRecorded` (the
  listener doesn't yield; the work is deferred), the owed pods land:
  1. The landing waits for the day banner and any cinematic, up to 20 s.
  2. The system picks a deterministic camp spot. It tries rings of 20, 16 and 24 studs around the
     generator, at 12 bearings each, rotated 47° per pod. Each spot must be outside the generator
     collider plus margin, grounded with normal Y at least 0.7, and have a clear 6 x 5 x 6 box.
     Players count as blocking.
  3. It publishes a `Pod_<n>` Folder (`Position`, `LandAt` 1.5 s later, `Facing`).
  4. At `LandAt` it checks the spot again (a player may have walked in during the fall). If the
     spot is taken, it lands at a new spot with a fresh streak, at most `POD.MAX_RELANDS` (3)
     times. Then it spawns `LootCacheSystem.Spawn("SupplyPod", ...)`, stamps the cache Root with
     `SupplyPodLandedAt` and sends the crew a notice.

  A pod with no free spot, or one LootCacheSystem refuses, stays owed for the next day change.
- **The pod's cache:** guaranteed 2 Coal Chunks and 1 Ration Bar, no draws, 0 Coins (the beacon
  pays its own).
  - It is a supply cache, so the Scanner pings it and it counts for the daily "Open a supply
    cache" quest ([lobby-quests spec](../specs/lobby-quests.md) counts "caches opened", not site
    caches). The human confirmed that it counts (chat, 2026-11-18).
  - Its opening carries no site id, so it grants no blueprint or tape (`BlueprintRules.Grant` and
    `TapeRules.Grant` return nil for nil).

## Numbers and tuning reasoning (first guesses; playtest)

| Key | Value | Why |
|---|---|---|
| `MAST.MAX_HEALTH` | 300 | Round number; only the ratios below matter |
| `MAST.STRIKE_DAMAGE.SwordAlien` | 12 | A Sword Alien strikes about every 1.6 s (`attackCooldownSeconds` 1.6 ± 0.15 jitter, windup + recovery 1.2; `prepareAttack` in [EnemySystem](../../src/server/Systems/EnemySystem.luau)), so 7.5 a second each. Two unattended remove 15 a second: a full mast in 20 s |
| `MAST.DRAIN_PER_SECOND.SapperAlien` | 10 | A latched Sapper alone empties it in 30 s |
| `MAST.HIT_RADIUS_STUDS` | 1.5 | About half the base collider (installed 1.6 x 1.8, placeholder 2.6 x 2.6) |
| Spawn delays | 2 s, 2 s, 12 s | Sword Aliens reach the mast at about 5.75 s (45 studs at walk speed 12); the Sapper at about 14.8 s (45 studs at 16), while the crew is busy with the first two |

**What that means:**

- **Unattended,** the modelled attempt loses the mast at about 21 s.
- **A solo level-2 player who fights at once** has a knife (25 damage, 0.65 s cooldown;
  `GameConfig.MELEE`). A Sword Alien takes 3 hits and a Sapper 2.
- **With the proximity aggro (2026-11-18),** who gets pulled comes from `ChooseNearbyPlayer` and the
  geometry above, not from an assumption. A player hugging the mast, even on the far side from the
  first Sword Alien, pulls both off it as they arrive, so the mast's damage is mostly the Sapper's
  drain:
  - quick (both Sword Aliens dead by about 11 s, the Sapper 3 s after it latches): about 90% of the
    mast left;
  - slow (busy with the Sword Aliens until 17 s, the Sapper dead 8 s after that): about 66%.
  - A crew member in the ring 20 studs from the mast pulls neither, and the mast is lost.
- **The "about half" target no longer holds for a defender at the mast.** The danger moved to the
  player: both Sword Aliens strike them, together about 25 damage a second (20 per strike every
  ~1.6 s each). A player who dies leaves the ring empty and the attempt fails.
  - Not retuned: a weaker mast would stack on that.
  - If playtests find it too easy, bring the Sapper in earlier (`ATTACKERS.SPAWNS[3].delaySeconds`
    6 instead of 12). It latches while the defender is still busy, without changing the unattended
    rates or the player's damage.
- `SignalBeaconRulesTests` runs these scenarios on the real config. They are a model, not the
  engine: pathing, knockback, missed swings and the player's health are not in it. **(verify)
  Playtest the hold solo and with two players.**

## Remotes and data

No new remote. Everything is under `Workspace.Runtime.SignalBeacons` (Folder,
`SignalBeaconOwned`):

- **Masts:** `Mast_<siteId>` Models with `BeaconState`, `BeaconProgress` (0-1, in 0.01 steps),
  `BeaconHealth`, `BeaconMaxHealth`, `BeaconCooldownEndsAt` (server time, Cooldown only),
  `BeaconSiteId` and `BeaconRingRadius`.
- **Beams:** `Mark_<siteId>` Folders (`Position`, `SiteId`).
- **Pods:** `Pod_<n>` Folders (`Position`, `LandAt`, `Facing`), removed 4 s after landing.
- **Folder attributes, for Studio checks:** `Status`, `ActiveSite`, `Completed`, `PendingPods`,
  `MastCount` and `LastReason` (for example `Spawned:SwordAlien:Offset1`, `SpawnBlocked:...`,
  `Refused:<reason>`, `Lost:LeftRing`, `Success:Marked=<id>`, `PodLanded:<n>`).

Nothing is saved; beacons, beams and pods are per run.

**Notices:** upper-case text to each participant as the player attributes `BeaconNoticeText`,
`BeaconNoticeKind` (Tip, Good or Problem) and `BeaconNoticeRevision`. The client shows them under
the notice key `signal-beacon` (`HUDNotificationSources.SignalBeacon`), so field-item and meteor
notices can't replace them. The text is in `SignalBeaconConfig.TEXT`: switched on, signal sent (or
"no site left to mark"), beacon lost, supply pod landed.

**Analytics,** through `GameAnalytics.LogCustom` ([AnalyticsConfig](../../src/shared/Config/AnalyticsConfig.luau),
17 custom event names of the 20 allowed):

- `BeaconStarted`, against the player who switched it on: value is the day; fields are the day band
  and party size.
- `BeaconResult` at the end of an attempt, against that player (or another participant): value is
  the seconds since switch-on; fields are the result (`Success`, `LeftRing`, `MastDestroyed`), day
  band and party size. The spec named only `BeaconResult`.

## Presentation

[SignalBeaconController](../../src/client/Controllers/SignalBeaconController.luau):

- **Charge segments** light Cyan Neon by sixths of the hold, updated on attribute change only. The
  top light and `BeaconLight` are on while Active and once Done. A Done mast stays fully lit.
- **The dish** turns about `DishPivot` (one turn per 4 s, a looping Tween on a NumberValue, not a
  RunService callback) only while Active.
  - It turns only if every dish part is anchored and no Weld, WeldConstraint, Motor6D or
    RigidConstraint joins a dish part to the rest of the mast. Otherwise setting the CFrame on the
    client would drag the mast, so it warns once and stays still.
  - The installed dish parts are anchored with no joints (Studio, 2026-11-18), so it turns.
- **The hold ring:** a 60-stud ring on the ground at the mast's base while Active. It uses the
  meteor ring texture (`MeteorConfig.PRESENTATION.RING_TEXTURE`) tinted cyan, or a translucent
  Neon disc without the texture. It is flat, so on sloped ground past the lander's graded
  footprint it can sink into the ground **(verify)**.
- **The bar:** while Active, the mast's health bar uses [WorldHealthBar](../../src/client/UI/WorldHealthBar.luau)
  on `HealthAnchor`. During the cooldown, the same bar fills back up under "RECHARGING n", updated
  once a second.
- **Cues** (empty IDs were filled 2026-11-18, [SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau)):
  - `beacon_activate` on switch-on;
  - `beacon_hit` on a health drop, at most every 0.35 s;
  - `beacon_fail` on Active → Cooldown;
  - `beacon_complete` on Active → Done;
  - `supply_pod_land` at a pod's landing;
  - the `beacon_charge` loop on the mast Root while Active, pitch 0.85 → 1.35 with progress.

  Volumes are first guesses **(verify by ear)**.
- **Effects:** `BeaconActivate`, `BeaconComplete` and `BeaconFail` play at `BeamOrigin` through
  VFXEmit. A missing template warns once and plays a small Neon flash (cyan, or amber for a
  failure).
- **Site beam:** a clone of the `SiteBeam` Model, kept until its mark goes.
  - Every part is set Anchored, with no collision, query, touch or shadow.
  - It is moved so its `Base` attachment lands on the site's ground point; the template pivot is
    used only without a `Base`. The fallback is a 250-stud semi-transparent Neon column with no collision,
  query, touch or shadow.
- **Pod landing:** `SupplyPodLanding` starts `ImpactTime` (0.6) before `LandAt`, like RaidLanding
  in RaidPresentationController. The fallback is a Neon streak falling 80 studs over the fall time.
- **Live changes only:** cues and effects play only for a state change seen live, never for a mast
  that streams in mid-state.

## Studio debug hook

See [StudioDebugHook](StudioDebugHook.md#startbeacon-and-completebeacon-2026-11-18).

- **`StartBeacon`** switches on the mast nearest the first living participant. It skips
  reachability and range, spawns the mast if its site isn't shown yet, and stands that player 8
  studs in front of it. The level boundary still applies: below the site's level the player is
  pulled straight back and the attempt fails on the ring, so raise the generator first
  (`AddFuel:40` until `Level=2`).
- **`CompleteBeacon`** forces success on the active beacon through the real success path.

## Tests

- `SignalBeaconRulesTests` (304 checks), in the default rules runner. It covers:
  - config validation and every rejection, including fractional `HOLD.SECONDS`,
    `COOLDOWN_SECONDS` and `REWARD.COINS` (the notices print them with `%d`);
  - the state machine: succeed, fail on grace expiry, fail on mast death, cooldown back to Dormant,
    Done final, Interrupted, Reset, and the same through the hold step's outcomes;
  - the kill-reward gate (none with an objective; the old rewards without one);
  - the 12 + 4 + 3 = 19 budget;
  - the damage tuning and the three modelled attempts;
  - the hold: 180 ticks to succeed, the grace edge at exactly 3 s, re-entry, destruction first,
    NaN steps;
  - the ring, activation gates and prompt rule;
  - quantizing, segments, pitch and cooldown seconds;
  - due spawns and offset order;
  - site marking;
  - pod spots: deterministic, 16-24 studs, outside the collider, staggered;
  - the pod cache;
  - the placeholder and installed-mast contracts;
  - all of `EnemyObjectiveRules`.
- `CacheLootRulesTests`: the pod is the one cache with no draws.
- `StudioDebugCommandRulesTests`: parse and validation of both commands, the offline hook runtime,
  and the gates.
- `notification-source-tests`: the `signal-beacon` key and kinds.

## Studio check (2026-11-18)

Game place, fast mode, solo, seed 104729 (digest `6deb699c`, 15/8), driven from the server with
the debug hook; the screen was locked, so nothing on a rendering client was seen. Source: this
session's Studio run (session log, 2026-11-18).

- **Masts:** three, one per lander, from the installed template (`SourceAssetId` 125717614126686),
  each about 25 studs from its lander's PlacementRoot. The installed dish parts are anchored with
  no joints, so the dish turns.
- **Left the ring:** with the player 75 studs away, the attempt went to Cooldown about 3 s after
  switch-on.
- **Mast destroyed, nobody defending:** the Sword Aliens reached the mast about 5 s after switch-on
  and hit for 12 a strike; the Sapper latched at about 16 s; the mast fell at 22 s. Then
  `Lost:MastDestroyed`, a 60 s cooldown, and no beacon aliens left a second later.
- **Kill rule:** a beacon Sword Alien killed by setting its health to 0 was gone within about 5 s.
- **Success** (`CompleteBeacon`): Done, prompt off, 60 Coins pending (30 doubled by the test
  account's 2x Coins pass), the "SIGNAL SENT" notice, the nearest unvisited site (another lander)
  marked, one pod pending, no beacon aliens left. On the client the `SiteBeam` clone was anchored
  with no collision or query, its `Base` exactly on the marked site.
- **Pod:** landed at the next day change about 18 studs from camp's centre, Sealed; `OpenCache`
  spilled 2 Coal Chunks and 1 Ration Bar, and no Coins.
- **No-objective path:** raid Sword and Rifle Aliens went to the generator and hit it as before; a
  day-25 raid (`SappersArrive`) Sapper ran to the generator and latched (latched count 1).
- **No errors** from any beacon code in the console.

## Air zone and column (2026-11-22)

From the approved [beacon-oxygen-zone spec](../specs/beacon-oxygen-zone.md) (human, chat,
2026-11-22: "when you activate a beacon that area becomes a space to regain oxygen and the cool vfx
that it shoots up stays like that forever"; "Approve as written").

- **The zone:** at a success, `succeed()` calls `openAirZone(mast)`. It registers
  `Oxygen.SetAirZone("Beacon:<siteId>", zone)` with `SignalBeaconRules.BuildAirZone(mast.position,
  AIR_ZONE)`: a flat circle of 30 studs around the mast base, 20 studs of height tolerance, empty to
  full in 3 s. It works with the generator on or off and never adds to the dome
  ([Oxygen](Oxygen.md#air-zones-2026-11-22)). Once per site per run.
- **Published:** an `Air_<siteId>` Folder under `Workspace.Runtime.SignalBeacons` with `Position`
  (the zone centre on the ground), `BeamOrigin` (the mast's `BeamOrigin` attachment in world space,
  or the base plus `AIR_ZONE.FALLBACK_BEAM_HEIGHT_STUDS`), `Radius`, `SiteId` and `OpenedAt` (server
  time). Folders don't stream, so every client draws the column even before the mast streams in. The
  state folder's `AirZones` attribute counts them.
- **A respawned Done mast** keeps its zone and folder: both belong to the site, not the model.
- **Run reset:** `resetRun()` removes each zone from Oxygen and destroys the folders. Oxygen also
  clears every zone on any run state change.
- **Client** ([SignalBeaconController](../../src/client/Controllers/SignalBeaconController.luau)):
  each `Air_` Folder gets a faint ring (the hold ring's code, `buildRing`, at
  `AIR_RING_DECAL_TRANSPARENCY` 0.6 or `AIR_RING_DISC_TRANSPARENCY` 0.9) and the `BeaconAirColumn`
  template with its `Base` on `BeamOrigin`. Its parts are made anchored with no collision, query,
  touch or shadow, and its emitters are passed to `GraphicsQuality.SuppressInPerformanceMode`. The
  column appears `AIR_COLUMN.APPEAR_DELAY_SECONDS` (1) after `OpenedAt`, at the success burst's peak,
  or at once for a late join. Both go when the folder goes. Without the template it draws a thin
  semi-transparent Neon cylinder and warns once.
- **The template** (`ReplicatedStorage.Shared.Assets.VFX.BeaconAirColumn`, built by
  [build_beacon_fx.luau](../../assets/vfx/SignalBeacon/build_beacon_fx.luau)): two Beams from the tip
  to 150 studs up (`Core`, an untextured 1.1-stud glowing line, hot at the tip; `Rise`, a 12-stud
  soft glow scrolling up) and one `Streaks` emitter at 8 a second (about 11 alive). No light (the
  mast's `BeaconLight` is already on at Done) and no billboard, so `SiteBeam` stays the far-off "go
  here" marker. A stretched streak texture on the core left most of the beam clear in Studio, so the
  core has none.
- **Notices:** `TEXT.SIGNAL_SENT` is now "SIGNAL SENT: AIR ON HERE. A SITE IS MARKED. +%d COINS" and
  `NO_SITE` "SIGNAL SENT: AIR ON HERE. +%d COINS". The supply pod's own landing notice announces it.
- **Mobile cost:** at most three columns a run (one per lander): 6 Beams, about 33 particles, 3 ring
  parts, no per-frame Lua.
- **Tests:** `SignalBeaconRulesTests` (353) gained the approved numbers, `BuildAirZone`, seven
  `AIR_ZONE` rejections and "every point of the hold ring has air"; the new `AirZoneRulesTests` (36)
  cover the rules themselves.
- **Studio check (2026-11-22)**, game place 114300851838412, Play, fast mode, Samsung Galaxy A06
  emulation (705 x 339), driven from the server with the debug hook (this session's Studio run):
  - `StartBeacon` + `CompleteBeacon`: one `Air_CrashedCargoLander_01` folder at the mast base,
    `BeamOrigin` 16.9 studs up, `Radius` 30, `AirZones=1`; the player 8 studs away had
    `IsInsideAirZone=true`, `IsInsideShield=false`.
  - Oxygen set to 5 inside: 27.9 after 1.5 s, 45 (full) after 3.3 s. At 40 studs: flag false, drain
    about 1/s. At 29.0 studs inside; at 30.8 outside. 18 studs above the base inside; 22 above
    outside.
  - Generator down (`DrainShield`, `GeneratorCritical=true`): oxygen set to 10 still rose to 21.4
    inside the zone, then the solo player died (very likely the lander's guard, see Known issues;
    not oxygen, which never reached 0).
  - That ended the run, which cleared everything: `AirZones=0`, no `Air_` folders, the flag false.
  - Client: `SignalBeaconFX` held `BeaconAirRing` and `BeaconAirColumn` (beside the marked site's
    `SiteBeam`). On the phone screen the column reads as a thin cyan line rising from the tip with
    streaks, from 24 and 55 studs; from about 120 studs in a night raid it is faint, about as faint
    as a `SiteBeam` there.
  - No errors or warnings from Oxygen, SignalBeaconSystem or SignalBeaconController.
  - Not checked: the column appearing at the burst's peak (no capture that fast), a second client
    joining late, Performance Mode removing the streaks, the refill sound by ear, the look at full
    speed by the human, and a real phone's frame rate.

## Known issues

- **(verify) Still not checked:**
  - the proximity aggro and its anchor (added after the Studio check above): a Sword Alien turning
    on a player who stands by the mast, and dropping them outside the ring;
  - anything on a rendering client: segments, dish, ring, bar, effects, the beam from 400 studs;
  - the sounds and their volumes;
  - a player defending the mast (no input on a locked screen), and a full 45 s hold;
  - the ring on uneven ground; the pod spot search at a crowded camp;
  - a phone frame rate during the fight;
  - two clients (acceptance check 7).
- **The ring texture didn't load in Play:** the client logged "No asset content representation
  found" for `MeteorRing` (`rbxassetid://122861700809480`), so the ring would fall back. This is
  the meteor shower's texture too; it may still be processing **(verify)**.
- **The lander's own guard hunts players at the beacon:** the cargo lander's Sword Alien guard
  (POIEncounterSystem) attacked the idle test player, separate from the three beacon attackers.
  That is extra pressure during a hold, as designed for POI guards.
- **`StartBeacon` below the site's level:** the level boundary pulls a teleported player straight
  back, so the attempt fails on the ring. Raise the generator to the site's level first
  (`AddFuel:40` until `Level=2`).
- **(verify) "A base tank can't finish it" is unchecked.** The spec relies on oxygen. The tank is
  45 s and the hold 45 s plus the walk, so it should hold, but nobody has timed it.
- **A provoked Sword Alien chases its player** for 8 s at any distance (as POI guards and raid
  aliens do). A player who kites it far away can leave the ring empty. One drawn by proximity lets
  go past the 14-stud leash or outside the 30-stud anchor around the mast.
- **Three landers make three successes per run at most:** 90 Coins and 3 pods (6 Coal Chunks). The
  human confirmed this cap (chat, 2026-11-18).
- **(verify)** The proximity aggro in Studio:
  - a player standing beside a Sword Alien, or hugging the far side of the mast, is attacked;
  - the alien returns to the mast past 14 studs or once the player leaves the ring;
  - the Sapper still ignores players.
