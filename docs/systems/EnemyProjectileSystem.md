# EnemyProjectileSystem

## Purpose

Owns server-simulated NPC bolts, direct player damage and incoming active-shield interception. It reuses catalog projectile appearance and explosion presentation while accepting NPC-specific damage/speed/range from EnemySystem. [Implementation](../../src/server/Systems/EnemyProjectileSystem.luau). Related: [EnemySystem](EnemySystem.md), [player projectile framework](RangedWeaponSystem.md), [ranged weapon contract](../RANGED_WEAPONS.md).

## Code

- [EnemyProjectileSystem.luau](../../src/server/Systems/EnemyProjectileSystem.luau) exposes `Fire` and `ClearSource`, maintains global/per-source caps, creates anchored visual bolts and advances all bolts in one Heartbeat callback using spherecasts.
- [EnemyProjectileMath.luau](../../src/server/Modules/EnemyProjectileMath.luau) computes an entering segment/sphere fraction for interception. The system compares this with world collision distance and applies shield damage before a protected player can be hit.
- [RangedWeaponCatalog.luau](../../src/shared/Modules/RangedWeaponCatalog.luau) supplies known weapon geometry/appearance; [RangedExplosionController.luau](../../src/client/Controllers/RangedExplosionController.luau) and [CombatDamageController.luau](../../src/client/Controllers/CombatDamageController.luau) consume visual feedback.

## Remotes and data

- `Fire` is a server API rather than a client packet handler. It requires initialized active-run state, a live source Model, a catalog weapon ID, finite origin/direction and positive damage/speed/range with nonnegative shield damage; direction is normalized. [Validation](../../src/server/Systems/EnemyProjectileSystem.luau).
- Actual player health loss sends reliable `CombatDamageFeedback {sourcePosition, kind=Projectile}`; detonation broadcasts unreliable `RangedExplosion {weaponId, position, normal}`. Neither packet authorizes damage. [Producer](../../src/server/Systems/EnemyProjectileSystem.luau), [schemas](../../src/shared/Modules/Network.luau).
- Runtime parts carry `WeaponId` and optional `SourceEnemyId`. Source death/removal, inactive runs, range exhaustion and impact clear projectiles; terminal run transitions clear all. No charge, recharge or persistent state is owned here. [Lifecycle](../../src/server/Systems/EnemyProjectileSystem.luau).

## Config

Direct families are `GameConfig.ENEMIES.PROJECTILES` (runtime/collision names, `MAX_ACTIVE`, `MAX_PER_ENEMY`), enemy collision/runtime settings and player `RANGED_WEAPONS` appearance-related settings. NPC damage/speed/range are supplied by the enemy attack definition at `EnemySystem`'s `Fire` call. [Projectile consumer](../../src/server/Systems/EnemyProjectileSystem.luau), [caller](../../src/server/Systems/EnemySystem.luau), [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- (verify) Check shield interception before world hits, a protected player's protruding limb/accessory, bolts fired inside the shield, source death and long Heartbeat steps. The source includes root-based shield protection and swept collision; this note contains no live collision test. [Step loop](../../src/server/Systems/EnemyProjectileSystem.luau).
