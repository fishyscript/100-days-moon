# EnemySystem

## Purpose

Owns live enemy creation, targeting/navigation, attack coordination, damage reactions and conversion into carryable fuel corpses. Melee attacks resolve here; RifleAlien shots delegate to [EnemyProjectileSystem](EnemyProjectileSystem.md). [Implementation](../../src/server/Systems/EnemySystem.luau). Related: [raids](RaidDirector.md), [player melee](MeleeSystem.md), [ranged weapons](RangedWeaponSystem.md), [opening QA](../OnboardingCombatQA.md).

## Code

- [EnemySystem.luau](../../src/server/Systems/EnemySystem.luau) exposes `Spawn`, enemy resolution/alive/damage/capacity APIs, enemy-defeat subscriptions and opening-corpse registration/fallback APIs. Its timed loop updates live records; terminal runs destroy tracked models.
- [EnemyFactory.luau](../../src/server/Modules/EnemyFactory.luau) supplies rigs, equipment and collision setup. There are three types, `SwordAlien` and `BruteAlien` (melee) and `RifleAlien` (projectile). Since 2026-10-25 their templates are the remade 15-segment R15 rigs in the [aliens brief](../assets/aliens.md) ([spec](../specs/alien-remake.md)), with authored idle, walk, attack, jump and fall clips (plus the Lancer's toolHold); the stock R6 clips are no longer used. `configureEquipment` welds the template's `AuthoredPart` handle (`SwordHandle` and `CannonHandle` on `RightLowerArm`, `ClubHandle` on `RightHand`) to the configured limb; for Projectile mode `configureAuthoredPart` resolves the handle's single `Muzzle` Attachment (`findSingleMuzzle`) as the shot origin, so the rifle no longer needs a Tool. [EnemyCombatRules.luau](../../src/server/Modules/EnemyCombatRules.luau) bounds final ranged aim correction and full-reaction cooldown; [EnemyCoordinationRules.luau](../../src/server/Modules/EnemyCoordinationRules.luau) handles combined attack limits and melee slot leases.
- [EnemyGeneratorFocusRules.luau](../../src/server/Modules/EnemyGeneratorFocusRules.luau) governs shield-breach commitment; [EnemyStuckRules.luau](../../src/server/Modules/EnemyStuckRules.luau) measures no-progress escalation. The consumer repaths, changes retry side and requests a jump as recovery progresses. [Movement implementation](../../src/server/Systems/EnemySystem.luau).
- [EnemyHUDController.luau](../../src/client/Controllers/EnemyHUDController.luau) chooses an aimed enemy, a briefly focused enemy, or a nearby threat targeting the local user. Nothing reads its choice since the old target panel was deleted (its header comment).
- [EnemyHealthBarController.luau](../../src/client/Controllers/EnemyHealthBarController.luau) puts a name and health bar over every living `Enemy`-tagged model within 60 studs of the camera (added 2026-11-02, [spec](../specs/enemy-health-bars.md); doubled to a 128x14 bar under a 200x24 name on 2026-11-05 because the original read as a sliver on fast aliens). Each bar is a `BillboardGui` in PlayerGui with `ResetOnSpawn = false`, adorned to the root part and placed above the Head. It reads the replicated `Humanoid.Health`/`MaxHealth`, `EnemyDisplayName` and `EnemyDead`, so the server is unchanged. It hides at health 0 before the tag swap, re-adorns when streaming replaces the root part, follows `HUDController.IsVisible()`, and never writes `Enabled`, which `CinematicVisibilityLease` owns. Pure rules are in [EnemyHealthBarRules](../../src/shared/Modules/EnemyHealthBarRules.luau), and config is `GameConfig.ENEMIES.HEALTH_BAR`. Since 2026-11-05 the BillboardGui itself is built by [WorldHealthBar](../../src/client/UI/WorldHealthBar.luau), which the ore bars share ([MiningSystem](MiningSystem.md)); the enemy behaviour is unchanged. Tests: [rules](../../src/server/Tests/EnemyHealthBarRulesTests.luau) in the default rules run, and [controller](../../tools/hud/run-enemy-health-bar-tests.mjs) offline.
- [CombatDamageController.luau](../../src/client/Controllers/CombatDamageController.luau) validates display-only damage cues and feeds [CombatDamageStore.luau](../../src/shared/UI/Foundation/CombatDamageStore.luau); [CombatDirectionRules.luau](../../src/shared/Modules/CombatDirectionRules.luau) resolves a camera-relative horizontal angle.

## Remotes and data

- No client request remote directly calls `EnemySystem.Damage`. Its trusted server callers must supply positive finite damage during an active run; the method reports applied/killed/healthRatio, aggro and optional knockback. [Damage API](../../src/server/Systems/EnemySystem.luau).
- Enemy melee checks attack validity again at contact and calls `RunState.CanPlayerTakeDamage`; actual health loss sends owner-only `CombatDamageFeedback {sourcePosition, kind=Melee}`. The packet is display-only and also serves projectiles. [Strike resolution](../../src/server/Systems/EnemySystem.luau), [schema](../../src/shared/Modules/Network.luau).
- Models replicate `EnemyId`, `EnemySourceId`, `EnemyState`, `EnemyDead`, `TargetUserId`, health, shield-target eligibility and generator-focus attributes. Enemy/corpse tags distinguish live models from remains; the HUD follows the live tag. [Server](../../src/server/Systems/EnemySystem.luau), [factory](../../src/server/Modules/EnemyFactory.luau), [HUD](../../src/client/Controllers/EnemyHUDController.luau).
- Death cancels attacks/navigation/source projectiles, ragdolls the model and registers a rigid-carry external world item with `{kind="EnemyCorpse", corpseId, enemyType, fuelValue}`. Sack storage moves that existing model to server storage and restores through a registered restorer, which returns the corpse's handle; its `Feed` context (a bracelet drop into the generator, 2026-11-07) keeps the exact spot and records the feeder. Opening remains carry separate identity/required-fuel attributes and notify the opening system. These are run-local identities, not enemy-owned datastore records. [Corpse lifecycle](../../src/server/Systems/EnemySystem.luau).

## Config

- [GameConfig.ENEMIES](../../src/shared/Config/GameConfig.luau) owns enemy types/definitions, runtime/template/tag/collision names, living cap, aggro/update/path/raycast settings, `GENERATOR_BREACH_FOCUS`, `STUCK_RECOVERY`, `COORDINATION`, `HIT_REACTION`, `PRESENTATION` and `HUD`. [Server consumer](../../src/server/Systems/EnemySystem.luau), [HUD consumer](../../src/client/Controllers/EnemyHUDController.luau).
- Coordination currently caps combined attackers per player at 3 with a 0.25-second shared attack-start floor; melee inner slots use leases and a separate cap. [Config](../../src/shared/Config/GameConfig.luau), [rules](../../src/server/Modules/EnemyCoordinationRules.luau).
- `BruteAlien` (added 2026-10-21): Melee, "BRUTE ALIEN", 150 health, walk speed 9, attack range 5.5, 35 damage, 2.4 s cooldown, 0.8 s windup, 0.9 s recovery, 90° cone, 5 raw shield units per strike, 35-fuel corpse, agent radius 3 and height 8. Its clips are its own since 2026-10-25 (overhead club smash, `Strike` at 0.80 s). `ENEMIES.TYPES` lists all three types; [POICatalog](../../src/shared/Config/POICatalog.luau) places Brutes at BrokenMassDriver and CrimsonContainmentSite `Enemy_04` and CrimsonImpactAnomaly `Enemy_02`, and [RAIDS.SCHEDULE](RaidDirector.md) adds one to late waves.
- `CombatFeedbackConfig.SERVER_HIT_SOUNDS_ENABLED` (false since the 2026-10-26 polish pass) makes `playOptionalSound` skip the replicated `HitSFX`/`KillSFX` and the `SoundService.Combat.bladeHit` fallback, because the client cues in [SoundCues](SoundCues.md) now own hit and death audio. Windup and swing sounds still play from the server. [Server](../../src/server/Systems/EnemySystem.luau), [config](../../src/shared/Config/CombatFeedbackConfig.luau).
- Additional reads include `RANGED_WEAPONS` projectile definition linkage, `RAIDS.SCHEDULE`/presentation source attribute, `GENERATOR.FIRST_ACTIVE_LEVEL`, `RUN_OPENING.CORPSE_FUEL`, and `HUD.DIRECTIONAL_DAMAGE` in the damage-cue client. [Server](../../src/server/Systems/EnemySystem.luau), [damage controller](../../src/client/Controllers/CombatDamageController.luau).

## Known issues

- (verify) Exercise authored enemy navigation, windup/marker timing and combined melee/rifle pressure on multiple players; static rules do not establish in-game fairness or path recovery. [AI/attacks](../../src/server/Systems/EnemySystem.luau).
- (verify) Check shield breach commitment and restored-shield behavior for raid enemies versus POI enemies with `canTargetShield=false`; preserve opening corpse identity through drag, loss and recovery. [Focus rules](../../src/server/Modules/EnemyGeneratorFocusRules.luau), [corpse code](../../src/server/Systems/EnemySystem.luau).
- (verify) Health bars at phone, tablet and desktop sizes in a real raid. The 2026-11-02 Studio check ran with a 1×1 viewport and confirmed only the logic (see the [spec's results](../specs/enemy-health-bars.md#studio-results-2026-11-02)).
- (verify) Confirm the configured EnemyTargetPanel hierarchy and directional cue on touch screen sizes. [Enemy HUD](../../src/client/Controllers/EnemyHUDController.luau), [damage cue](../../src/client/Controllers/CombatDamageController.luau).
- Studio fast mode on 2026-10-25 (remade rigs installed, dev place): on a day-95 raid all three types spawn on the R15 rigs, play only their authored tracks (`EnemyIdle`, `EnemyWalk`, `EnemyAttack`, and `EnemyToolHold` for the RifleAlien), cycle Windup/Recovering, the RifleAlien fires, and killed enemies ragdoll on all 14 non-root joints as `EnemyCorpse` models; no EnemyFactory, EnemySystem or RagdollUtility warnings. `EnemyCombatTests` passes when required from the Edit command bar (it cannot run in the offline harness). (verify) Brute melee damage on players, the Lancer bolt leaving the cannon muzzle mid-clip, corpse carry with the larger bodies, the 3-stud Brute agent on ramps and doorways, and phone/desktop readability. [Factory](../../src/server/Modules/EnemyFactory.luau), [tests](../../src/server/Tests/EnemyCombatTests.luau).

## No defence dome: aliens strike the generator (2026-11-15)

From the approved [generator-health-and-oxygen-bubble](../specs/generator-health-and-oxygen-bubble.md)
spec. Built by a subagent and checked in Studio; the hold fix below came from that Studio run.
- **No barrier:**
  - the dome checks in `isPlayerTargetValid`, `canHitPlayer` and `canShootPlayer` are gone,
    so aliens outside can hit players inside;
  - the shield-surface helpers, states and slots are gone;
  - the `ActiveShield` path cost is gone;
  - the old breach phase is gone.

  `ShieldGenerator.IsBarrierActive()` is always false.
- **Always generator focus.** Once `ShieldGenerator.HasEverActivated()` is true and the run
  is active, shield-capable raid aliens commit to the generator. This happens at spawn, on
  target refresh, and on `OnPowerChanged`. Before the first activation (First Contact),
  they still hold on `STOP_RADIUS_STUDS`.
  - The rules are in [EnemyGeneratorFocusRules](../../src/server/Modules/EnemyGeneratorFocusRules.luau)
    (`IsFocusActive`, `ShouldTargetGenerator`, `CanAttackGenerator`, `ShouldHuntPlayers`,
    `GetPlayerAcquireRadius`, `IsWithinStrikeReach`, `IsGeneratorContact`).
- **Striking.**
  - **Hold:** an alien holds once it can reach the generator body (`IsWithinStrikeReach`,
    `GENERATOR_HIT_RADIUS_STUDS` 5, its attack range plus padding). Until then it walks to a
    ring at the hit radius plus `APPROACH_REACH_SHARE` (0.6) of its reach.
  - **Why the share:** Studio, 2026-11-15. Walking to the fixed 10-stud ring left Sword
    Aliens 0.8 studs short, so they never held or struck.
  - **Blocked:** an alien in reach whose strike can't land (`canHitGenerator`: a blocked
    line, a rifle's muzzle) closes in to `min(STOP_RADIUS_STUDS, its approach ring)`
    instead of idling. Idling would also hold the raid open and the day paused (review,
    2026-11-15). The melee line-of-sight filter ignores loose world items.
  - **Attack:** `tryAttackGenerator` attacks on the normal cooldown, under the old
    shield-attacker coordination limits. `canHitGenerator` checks reach and a clear line,
    before the attack and again at the strike, which calls `ShieldGenerator.DamageShield`.
  - **Rifles** aim at the generator centre. Bolts that reach `GeneratorCollision`, or the hit
    radius, damage it in [EnemyProjectileSystem](../../src/server/Systems/EnemyProjectileSystem.luau).
- **Players.**
  - A committed alien fights back when hit on the way in, and turns on an unprovoked player
    within `PLAYER_ENGAGE_RADIUS_STUDS` (12, tune by feel).
  - While the generator is critical, aliens hunt living players at any range. After it
    recovers, they drop targets they weren't provoked by.
- **Studio (solo, fast mode, level 1):** two Sword Aliens walked in, held about 9 studs out
  and struck on cooldown. Health fell about 1.05 per hit (×0.35 at level 1); fuel didn't
  change.
- **Tests:** `EnemyCombatTests.testGeneratorFocusRules` (48 cases) and
  `EnemyProjectileTests`. They normally run only in Studio; offline they ran in a scratch
  copy of the rules runner.
- **Unused keys left in config:** `shieldAcquireRadius`, `shieldLoseRadius`, and
  `COORDINATION.SHIELD_SLOT_COUNT` / `SHIELD_SLOT_SPACING_STUDS` /
  `SHIELD_REPOSITION_DISTANCE_STUDS`.
- **(verify)** Rifle and Brute raids against the generator. Also check bolts aimed at
  players that hit the generator on the way.

## Sapper alien: latches on and drains fuel (2026-11-17)

From the [exploration-content](../specs/exploration-content.md) spec, phase 1, Sapper only.
Nothing was run in Studio.
- **Type:** `GameConfig.ENEMIES.SapperAlien` is the fourth entry in `ENEMIES.TYPES`: 40
  health, walk speed 16, `generatorFuelDrainPerSecond` 3, `attackDamage` 0,
  `shieldDamageRawUnits` 0, corpse fuel 20 (as a Sword Alien's).
  [Config](../../src/shared/Config/GameConfig.luau).
- **Latcher:** a definition with `generatorFuelDrainPerSecond` is a latcher. The pure rules
  are in [EnemyLatchRules](../../src/server/Modules/EnemyLatchRules.luau) (`IsLatcher`,
  `CanTargetPlayers`, `ShouldLatch`, `GetDefinitionError`).
  - **Never a player:** `refreshTarget` clears the target and returns before any player
    search; `Damage` does not provoke it; `beginAttack` refuses. So it is not lured, does not
    hunt during Life Support Critical, and never damages players or generator health.
    [Server](../../src/server/Systems/EnemySystem.luau).
  - **Latch:** it walks in as other committed aliens do. In reach of the generator body
    with a clear line (`canHitGenerator`) it latches: `EnemyState` is `ENEMIES.LATCH.STATE_NAME`
    (`Latched`), and the rig's windup sound and particles play once.
  - **Unlatch:** death, cleanup, the run ending, Life Support Critical (it waits where it
    stands) and a knockback (it walks back).
  - **No strike slot:** `hasAttackSlot` counts only records with `attacking` set, which a
    latcher never has, so `MAX_SHIELD_ATTACKERS` is untouched. It counts toward
    `GLOBAL_LIVING_CAP` and the raid's living count like any alien.
- **Drain:** `publishLatches` recounts latched aliens every update (0.1 s). It sets the
  Workspace attribute `ENEMIES.LATCH.COUNT_ATTRIBUTE_NAME` (`GeneratorLatchedSapperCount`)
  and calls `ShieldGenerator.SetEnemyFuelDrain` with the total. The
  [generator](ShieldGenerator.md) applies it with the passive drain.
- **Art, no new asset:** [EnemyFactory](../../src/server/Modules/EnemyFactory.luau) reads two
  optional definition keys. `modelScale` (0.7) calls `Model:ScaleTo` on the clone and scales
  `HipHeight` if the engine left it alone. `coreTintColor` (green) recolours the rig's Neon
  parts. The Sapper uses the `SwordAlien` template and clips; `walkAnimationSpeed` (1.9)
  speeds the run to match the smaller, faster body.
- **Client:** the enemy health bar and the Index pick it up from the `Enemy` tag and
  `EnemyType`. No fuel-bar marker was built: the generator panel is the artist's layout, so
  the attribute is published and nothing reads it yet.
- **Tell (client, 2026-11-18):** [SapperTellController](../../src/client/Controllers/SapperTellController.luau)
  gives a model whose `EnemyState` is `Latched` a breathing green Highlight, the `SapperLatchFX`
  template on its root part and the `sapper_drain` loop rising in pitch, from
  `ENEMIES.LATCH.PRESENTATION` ([brief](../assets/field-items.md#sapper-tell)). Not seen in a
  playtest yet (verify); the loop is silent until its take is uploaded.
- **Index:** `IndexConfig` gains the `SapperAlien` entry (34 entries, 4 aliens); its stats
  line reads "Drains fuel" (`COPY.ATTACK_MODE_FUEL_DRAIN`). There is no
  `ReplicatedStorage.IndexModels.SapperAlien`, so its viewport is empty, as for the Repair
  Hammer ([IndexSystem](IndexSystem.md)).
- **Tests:** `SapperRulesTests` (1,283 checks, in the default rules run): definition,
  targeting, latch truth table, config validation, drain by generator level, and the raid
  schedule at every party size. `EnemyCombatTests` now expects 4 types, 11 tiers and 162
  scaling cases; offline it passed in a scratch copy of the runner without its aim rules.
- **(verify) in Studio:**
  - the 0.7 rig stands on the ground, walks without sliding, and ragdolls and carries as a
    corpse;
  - the Neon recolour turns the eyes and core green (it assumes they use the Neon material);
  - a Sapper walks past players, latches, drains the bar, is knocked off by a hit and dies
    to two knife hits;
  - it lets go during Life Support Critical and latches again after the repair.

## Flare stun (2026-11-17)

- `EnemySystem.StunInRadius(position, radius, seconds)` holds every living alien in range still:
  it cancels the attack in progress, clears the path, sets `knockbackUntil` and the `Staggered`
  state, and returns the number stunned. It reuses the hit reaction's control lock, with no shove.
  While the lock runs `updateAliveRecord` keeps the alien idle and unlatched, so a latched Sapper
  lets go and its drain stops. Called by [FieldItemSystem](FieldItemSystem.md) when a Flare lands.
- `applyKnockback` now extends `knockbackUntil` instead of overwriting it, so hitting a stunned
  alien cannot shorten the stun. [EnemySystem.luau](../../src/server/Systems/EnemySystem.luau)
- **(verify)** in Studio, for each type: Sword, Rifle, Brute and Sapper freeze for 2 s and then
  carry on; a Rifle alien mid-shot does not fire; a Sapper re-latches after the stun.

## Meteor damage query (2026-11-18)

`EnemySystem.GetLivingNear(position, radius)` returns the living aliens whose root is within
`radius` studs, with that root position. It is read-only;
[MeteorShowerSystem](MeteorShowerSystem.md) applies its own circle and then calls
`EnemySystem.Damage(model, 35, nil, { applyKnockback = false })`, so a meteor gives no kill
credit and no shove. Source: [EnemySystem](../../src/server/Systems/EnemySystem.luau).

## Objective targets (2026-11-18)

Added for the [Signal Beacon](SignalBeaconSystem.md). It lets a system send aliens at something
other than the generator. Sources: [EnemySystem](../../src/server/Systems/EnemySystem.luau),
[EnemyObjectiveRules](../../src/server/Modules/EnemyObjectiveRules.luau).

- **API:**
  - `SpawnOptions.objective = { id, position, hitRadius, model?, onStrike(enemyType) }`.
    `position` is the objective's ground centre; reach is measured horizontally to it less
    `hitRadius`. `model` is what a strike's line of sight must reach.
  - `EnemySystem.CountObjectiveLiving(id)`, `EnemySystem.CountObjectiveLatched(id, enemyType?)`
    and `EnemySystem.EndObjective(id)`.
- **Spawn checks:** the spawn refuses a malformed objective, a ranged alien, or one also told
  `forceShieldTarget` or `canTargetShield = true` (`GetObjectiveError`, `GetSpawnError`). With an
  objective, `canTargetShield` is forced false. Every generator branch (focus commit on spawn or
  power-up, `ShouldTargetGenerator`, Critical hunting) keys off it, so an objective alien never
  goes for the generator. The model carries `EnemyObjectiveId`.
- **Targeting** (`refreshObjectiveTarget`, via `EnemyObjectiveRules.ChooseTarget`):
  - A fighter keeps the player who last hit it while `DAMAGE_AGGRO_SECONDS` lasts, using the
    existing provoke path in `Damage` and the existing player-chase code.
  - Otherwise, with the objective's `playerAggroRadius`, `playerLeashRadius` and
    `playerAnchorRadius` set, the pure `EnemyObjectiveRules.ChooseNearbyPlayer` decides. The
    radii are worked out once at spawn (`record.objectiveReach`). The 10 Hz scan runs the same two
    checks (`KeepsTarget`, `CanTakeTarget`) with plain-math distances, building no tables, and
    skips the scan while the current target still qualifies:
    - it keeps the player it is chasing while they are alive, within the leash of it and within
      the anchor of `objective.position` (horizontal);
    - otherwise it takes the nearest living player within the aggro radius and the anchor.

    When a hit's 8 s aggro runs out, the same rule takes over, so a player who stops hitting it and
    leaves the anchor loses it.
  - The Signal Beacon uses 10, 14 and 30 studs (2026-11-18, confirmed by the human; anchored after
    review).
  - `EnemySystem.Spawn` refuses an objective whose anchor, from that spawn point, reaches past the
    alien's spawn leash (`GetAnchorError`, in 3D like `canHitPlayer`), so the two agree.
  - Otherwise it goes for the objective.
  - `GetPlayerReach(objective, canTargetPlayers)` returns nil without an objective, for a latcher,
    or with no radii, so raid, POI and generator-Sapper targeting never reach it.
  - A latcher (the Sapper) only ever goes for the objective.
- **At the objective** (`updateObjectiveApproach`): the alien walks to `hitRadius` plus 60% of its
  reach (`GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE`), or closes to a stud outside the body when
  in reach but blocked.
  - In reach with a clear level line at head height to `model`, a fighter strikes on its own
    cooldown: `beginAttack(..., attackObjective = true)`. There is no player or generator slot;
    range and line are re-checked when the strike lands, then `onStrike` runs inside `pcall`, and
    a failure warns once per objective.
  - A latcher sets `latched` (state `Latched`, so the Sapper tell shows on the mast) and faces the
    objective. `EnemyObjectiveRules.ShouldLatch(isLatcher, inReach, clearLine)` decides; the knockback
    and run-end branches unlatch it first, as for the generator Sapper.
- **Drain:** objective latchers are left out of `publishLatches`, so they never count in
  `GeneratorLatchedSapperCount` and never feed `ShieldGenerator.SetEnemyFuelDrain`. The owner
  drains through `CountObjectiveLatched`. Knockback, Flare stuns and death unlatch them as for the
  generator Sapper.
- **`EndObjective`** destroys the objective's living aliens (no corpse); there is no retreat or
  despawn presentation to reuse.
- **No kill rewards (review fix, 2026-11-18):** `EnemyObjectiveRules.GrantsKillRewards(hasObjective)`
  is false for objective aliens, so repeated beacon attempts can't farm fuel or kills.
  - `handleDeath` ragdolls them and keeps the corpse tag, so the death presentation plays. It
    doesn't register a carryable fuel corpse; `Debris` removes the body after
    `ENEMIES.OBJECTIVE_CORPSE_SECONDS`.
  - `Damage` doesn't fire `OnEnemyDefeated`, which feeds daily quests and the settlement kill count.
  - The new `OnEnemyKilled` fires for every player-credited kill. IndexSystem moved to it, so the
    Index's Defeated stage still counts a beacon kill.
  - With no objective the gate is true, and both signals and the corpse behave as before.
- **The old path is unchanged without an objective:**
  - Every new branch is guarded by `record.objective ~= nil` or `attackObjective == true`.
  - Every old caller of `beginAttack` / `beginMeleeAttack` / `prepareAttack` passes nothing for
    the new argument.
  - The only edits to old lines:
    - those three signatures gained the optional `attackObjective`;
    - `prepareAttack`'s slot check became `attackObjective ~= true and not hasAttackSlot(...)`,
      which is the same test when it is nil;
    - the facing target gained an `elseif` that nil skips;
    - `resolveStrike` gained an `elseif attackObjective == true` between the generator and player
      branches;
    - `setLatched` faces `objective.position` only when an objective exists;
    - `publishLatches` added `and record.objective == nil`.

  The git diff removes 10 lines, all of them these.
- **(verify)** In Studio: pathing to the mast at a real lander; strikes landing through the
  installed mast's colliders; the Sapper latching and the tell showing on the mast; a provoked
  Sword Alien returning to the mast after its 8 s aggro; raids, POI guards and the generator
  Sapper behaving as before.
- **Living cap:** `ENEMIES.GLOBAL_LIVING_CAP` went from 16 to 19 for the beacon's own budget of 3
  (raid 12 + POI 4 + beacon 3).

## External control, damage scale and home (2026-11-20)

These were added for the Burrower ([BurrowerSystem](BurrowerSystem.md),
[spec](../specs/exploration-phase-2.md)).
- **`SetExternalControl(model, controlled)`** hands an alien's behaviour to another system. While
  controlled, the AI loop skips it, its own tracks are stopped, hits don't knock it back, and the
  Flare doesn't stun it. It can still be damaged and killed. Released, it resumes from Idle.
- **`SetDamageTakenScale(model, scale)`** scales the damage it takes from every source. At 0, hits
  do nothing and give no feedback.
- **`SetHome(model, cframe)`** moves the point its leash, wander and return-home are measured from.
- **Definition fields:**
  - `allowMissingAnimations`: empty clip IDs are allowed and simply not played.
  - `damageCause`: the death cause its strikes tag, "Alien" when unset.
- **EnemyFactory:**
  - Equipment kind `None` means a weaponless biter.
  - `codePlaceholder = true` builds a code stand-in when the template isn't installed. It has a
    ground-level root, a non-colliding box body, `Root` and `Neck` joints, and the
    `CodePlaceholder` attribute.

Source: [EnemySystem](../../src/server/Systems/EnemySystem.luau),
[EnemyFactory](../../src/server/Modules/EnemyFactory.luau).

## Inert enemies and the Nest core (2026-11-20)

Added for the Alien Nest's core ([NestSystem](NestSystem.md), spec step 4). Sources:
[EnemySystem](../../src/server/Systems/EnemySystem.luau),
[EnemyFactory](../../src/server/Modules/EnemyFactory.luau),
[GameConfig](../../src/shared/Config/GameConfig.luau).
- **`inert = true`** on a definition makes the enemy a target, not a fighter:
  - **Validation:** `validateDefinition` checks only its name, template and positive `maxHealth`, so
    no AI, animation or attack fields are needed.
  - **No AI:** the record starts `externallyControlled`, so the AI loop, knockback and Flare stuns
    skip it. `SetExternalControl(model, false)` won't release it, and it builds no animation set,
    wander or locomotion.
  - **Anchored:** its root is anchored where it spawns, and `canTargetShield` is forced false.
  - **No rewards:** `Damage` doesn't provoke it and fires neither `OnEnemyKilled` (Index) nor
    `OnEnemyDefeated` (quests, kill count). `handleDeath` skips the ragdoll and the fuel corpse;
    `Debris` removes it after `OBJECTIVE_CORPSE_SECONDS`.
  - **Outside the cap:** it doesn't count toward `GLOBAL_LIVING_CAP` (`getLivingEnemyCount`, so also
    `GetLivingCount` and `HasLivingCapacity`), and its spawn skips the capacity check. It has no AI
    cost, so it can always spawn and never takes a fighter's slot. This is the "small explicit
    option" chosen over reserving a slot.
- **What stays the same:** health, hit flash, health bar and hit feedback use the normal paths
  (melee and rifles go through `ResolveEnemy` and `Damage`). Every new branch keys on
  `definition.inert == true`, so other types behave as before.
- **`ENEMIES.NestCore`:**
  - `inert`, 300 health (`NEST.CORE_HEALTH`), "NEST CORE".
  - `attackMode = "Melee"`, equipment `None` and `walkSpeed = 0`, only so the shared definition
    checks pass.
  - **Not in `ENEMIES.TYPES`:** those are the fighters that the Index, the Signal Beacon and
    `EnemyCombatTests` iterate.
- **EnemyFactory `placeholderBall`** (removed 2026-11-21): the core's code stand-in, a 4.6-stud Neon
  ball `Head` on a hidden root, used until the authored `NestCore` template was installed
  ([NestSystem](NestSystem.md#the-authored-mound-and-core-wired-2026-11-21)).
- **The cap:** `GLOBAL_LIVING_CAP` went from 21 to 25 for the Nest's own budget of 4 (raid 12 + POI
  4 + beacon 3 + Burrower 2 + Nest 4).
- **Only a player hurts it:** `Damage` scales an inert enemy's damage to 0 without a source player,
  so meteors (`GetLivingNear` still returns it) can't destroy the core unseen. Added after the step 4
  build.

## Provoke and OnHitByPlayer (2026-11-20)

Added so a hit on the Nest's core sets the Nest on the shooter ([NestSystem](NestSystem.md#a-core-hit-sets-the-nest-on-the-shooter-2026-11-20)).
Source: [EnemySystem](../../src/server/Systems/EnemySystem.luau).
- **`EnemySystem.Provoke(model, player, seconds)`** sets `provokedPlayer` / `provokedUntil` as a hit
  in `Damage` does, so the alien chases past its leash and lose radius until the time runs out or the
  player dies. Refused for a dead, inert or latching alien, a player not alive in the run, a
  non-positive or non-finite time, or outside an active run. An alien under external control keeps
  the provocation and takes it up when released; otherwise its target switches at once. It never
  shortens a longer provocation by the same player (review fix); a different player replaces it, so
  two players hitting in turn make the alien switch between them.
- **`EnemySystem.OnHitByPlayer(callback(model, player))`** fires for every hit by a living run
  player that lands and doesn't kill, inert enemies included.

## Death clips and hipHeight (2026-11-20)

Added for the Burrower's rig ([BurrowerSystem](BurrowerSystem.md#the-rig-and-its-clips-2026-11-20)).
Sources: [EnemySystem](../../src/server/Systems/EnemySystem.luau),
[EnemyFactory](../../src/server/Modules/EnemyFactory.luau), [GameConfig](../../src/shared/Config/GameConfig.luau).
- **`deathAnimationId`** (optional): loaded with the other clips (`EnemyDeath`, Action, not looped).
  On death a type that has one skips the ragdoll: `playDeathClip` turns on the root part's collision
  (so the corpse rests on its root: only for a rig whose root lies on the ground), plays the clip
  with `DEATH_CLIP.FADE_SECONDS`, and freezes it `DEATH_CLIP.HOLD_BEFORE_END_SECONDS` before its end
  (once its length is known if it was still loading). `holdDeathPose` does the freeze, replaying the
  clip first if it already ended, and also runs when a corpse comes back out of the sack
  (`restoreStoredCorpse`). Corpse registration is unchanged.
- **`hipHeight`** (optional, non-negative): EnemyFactory sets the clone's `Humanoid.HipHeight` to it,
  after `modelScale`.
- Only the Burrower uses either today; every other type behaves as before.

## Alien damage lowered about 40% (2026-11-21)

- **Asked** (Human, chat, 2026-11-21 (playtested on mobile)): "the aliens do way too much damage".
- `attackDamage` in `GameConfig.ENEMIES`: SwordAlien 20 → 12, RifleAlien 15 → 9, BruteAlien
  35 → 21, BurrowerAlien 15 → 9 (Sapper stays 0). Before day 100 nothing scales it
  (`RunModeRules.GetRaidStatMultiplier` is 1), so these are what players take. Shield damage is
  unchanged.
- Tests: EnemyCombatTests (Brute, Rifle) and BurrowerRulesTests updated. EnemyCombatTests needs the
  engine, so it runs in Studio only (verify: not run this session).
- Retune with the fixed raid days ([plan](../specs/playtest-2026-11-21-plan.md#1-raids-on-fixed-days)).

## Melee keeps pressing and hits moving players (QA hotfix 2, 2026-11-23)

- **Bug** ([hotfix-prompts](../decisions/hotfix-prompts.md) item 2, 6+ testers): aliens stopped
  attacking after a few hits, backed off or dealt no damage, and couldn't hit a moving player.
- **Causes** (code read): the alien locked its facing at windup start and checked the hit against
  the player's position at the strike, so a walking strafe (10 studs/s for the 0.5 s windup) left
  the ±50° cone or the 5.25-stud reach; a player's hit cancelled the windup but the alien still paid
  the full attack cooldown, so steady pickaxe hits meant it never landed one; and it stepped back to
  the outer ring after every swing, which read as backing off.
- **Fix** (`ENEMIES.MELEE_STRIKE`, `COORDINATION.REPOSITION_AFTER_PLAYER_STRIKE`,
  `HIT_REACTION.REFUND_CANCELLED_ATTACK` in [GameConfig](../../src/shared/Config/GameConfig.luau)):
  `trackWindupTarget` turns the committed facing toward the target at up to 200°/s during the
  windup and steps after a target walking out of range (stopping when the windup ends); a sprint
  (24 vs 12) still escapes. `canHitPlayer` measures range on the ground with a 6-stud height
  allowance. A cancelled windup gives its cooldown back (next attack after `CONTROL_LOCK_SECONDS`).
  Player strikes no longer reposition. Health, damage and raid frequency are unchanged; range,
  windup and cone stay per enemy (`attackRange`, `attackWindupSeconds`, `attackConeDegrees`).
- **Checks:** all 64 rules suites, survival and first-raid runners, luau-lsp clean. Studio (game dev
  place, fast mode, a raid with 2 Sword Aliens, player placed beside them): 17 hits in 15 s standing,
  16 hits in 15 s strafing side to side at 10 studs/s, no alien idle while within 8 studs. Quick
  review: the windup chase wasn't stopped at the strike (fixed). **Not verified:** a real player
  dodging by sprinting; a before/after comparison in the same raid.
