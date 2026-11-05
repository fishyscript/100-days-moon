# RangedWeaponSystem

## Purpose

Owns equipped ranged weapon charge, recharge consumption, and server-simulated direct-hit projectiles. Local muzzle/impact effects provide feedback while damage remains in the server projectile path. [Server](../../src/server/Systems/RangedWeaponSystem.luau), [client](../../src/client/Controllers/RangedWeaponController.luau). Related: [weapon/art contract](../RANGED_WEAPONS.md), [EnemySystem](EnemySystem.md), [MeleeSystem](MeleeSystem.md).

## Code

- [RangedWeaponSystem.luau](../../src/server/Systems/RangedWeaponSystem.luau) manages charge mirrors and projectile caps, validates muzzle/aim, advances bolts in one Heartbeat callback, calls `EnemySystem.Damage` on direct hits, and exposes charge snapshot/restore APIs for rejoin integration.
- [RangedWeaponCatalog.luau](../../src/shared/Modules/RangedWeaponCatalog.luau) validates and freezes weapon/recharge definitions against ground Tool and world-item definitions.
- [RangedWeaponController.luau](../../src/client/Controllers/RangedWeaponController.luau) predicts the displayed charge, reconciles server results, supports held mouse/right-trigger fire and contextual touch taps, and applies confirmed hit feedback.
- [RangedAimAssist.luau](../../src/client/Modules/RangedAimAssist.luau) gives a direct living-enemy ray priority; touch-only fallback candidates must pass screen radius, world range and visibility checks. [RangedShotPresentation.luau](../../src/client/Modules/RangedShotPresentation.luau) supplies the local shot presentation. [RangedExplosionController.luau](../../src/client/Controllers/RangedExplosionController.luau) pools authored particle effects for both player and enemy explosion packets.
- `OnBatteryUsed(callback(player, itemType))` fires after a ground battery recharges a rifle. [IndexSystem](IndexSystem.md) subscribes to it (added 2026-11-03). [Server](../../src/server/Systems/RangedWeaponSystem.luau).

## Remotes and data

- [Network.luau](../../src/shared/Modules/Network.luau) defines `RangedFireRequest {sequence, aimPosition}`, `RangedFireResult {sequence, accepted, reason, charge, maxCharge}`, `RangedRechargeRequest {sequence, item, revision}`, and `RangedRechargeResult` with the result fields plus `restored`. `RangedImpact` returns owner-only direct-hit details (`sequence`, position/normal, optional target, killed, healthRatio); unreliable `RangedExplosion {weaponId, position, normal}` broadcasts presentation to observers.
- Fire validation requires rate allowance, Combat action permission, an equipped catalog Tool, no drag, finite bounded aim, cadence, charge, global/per-player capacity and a valid nearby muzzle. The server spends charge only after creating the projectile. [Fire handler](../../src/server/Systems/RangedWeaponSystem.luau).
- Recharge requires action permission or the exact held crafted-output exception, an equipped rifle with missing charge, a BasePart battery, compatible drag state and successful `WorldItemSystem.ConsumeNearbyWorldItem` with the supplied revision. Charge lives in server tables and mirrors to catalog-named Player attributes and Tool `Charge`/`MaxCharge` attributes; this system delegates persistence rather than opening a datastore. [Recharge and charge lifecycle](../../src/server/Systems/RangedWeaponSystem.luau).
- Explosions are visual notifications; direct collision is the damage path. The client drops distant or unknown effects and increments `DroppedCount` when its pool cannot provide a slot. [Server impacts](../../src/server/Systems/RangedWeaponSystem.luau), [effect consumer](../../src/client/Controllers/RangedExplosionController.luau).

## Config

- [GameConfig.RANGED_WEAPONS](../../src/shared/Config/GameConfig.luau): `DEFINITIONS`, `RECHARGE_ITEMS`, charge/muzzle/projectile names, muzzle distance, capacity/aim/request/cooldown limits, pending timeout, mobile labels, `TOUCH_AIM_ASSIST`, `PRESENTATION` and `EXPLOSION_VFX`. [Catalog validation](../../src/shared/Modules/RangedWeaponCatalog.luau), [server consumer](../../src/server/Systems/RangedWeaponSystem.luau), [client consumer](../../src/client/Controllers/RangedWeaponController.luau).
- Current `EnergyRifle` is 25 damage, 0.45-second cadence, 180 studs/second, 240-stud detonation distance, 100 maximum charge and 5 charge per shot; Battery restores up to 50. [GameConfig](../../src/shared/Config/GameConfig.luau).
- **Buff (2026-11-05).** Release list item 2. The human picked "3 shots, double ammo" from three options (chat, 2026-11-05). Damage went from 20 to 25 and charge per shot from 10 to 5.
  - **Kills:** a 75 HP Sword or Rifle alien takes 3 shots (was 4) and a 150 HP Brute takes 6 (was 8). The kill time drops from 1.35 s to 0.9 s.
  - **Ammo:** a full charge is 20 shots, about 6 kills, and a Battery adds 10 shots.
  - **Why:** before, it was no faster than the free Space Knife (25 every 0.65 s) and ran dry after 2.5 kills.
  - **Guard:** `RangedWeaponTests` checks these kill and ammo counts and that the rifle out-damages the knife.
- The server also reads loadout slot configuration and enemy collision groups; the client reads crafting/cutscene lock names and `AUDIO.COMBAT`. [Server](../../src/server/Systems/RangedWeaponSystem.luau), [client](../../src/client/Controllers/RangedWeaponController.luau).

## Known issues

- Settings step 9: [explosion presentation](../../src/client/Controllers/RangedExplosionController.luau)
  scales immediate/delayed particle bursts when emitted, and
  [shot presentation](../../src/client/Modules/RangedShotPresentation.luau)
  suppresses the muzzle light in Performance Mode. Shot/tracer feedback and
  server combat remain unchanged; rifle fire/hit impacts use the CameraShake
  gate. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Confirm authored `Muzzle`, replicated projectile visibility, charge retention after Tool recreation, and nearby/carried/crafted-output battery revision handling in Studio. [Server contracts](../../src/server/Systems/RangedWeaponSystem.luau).
- (verify) Inspect effect assets and mobile pool pressure: effect initialization can disable an individual malformed effect, and the unreliable explosion channel can omit presentation without changing damage. [Explosion controller](../../src/client/Controllers/RangedExplosionController.luau), [network definition](../../src/shared/Modules/Network.luau).
