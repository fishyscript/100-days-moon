# Ranged weapons

The ranged framework is server-authoritative and intentionally small: equip a
Tool, press or hold fire, and a visible physical bolt damages the first enemy it
hits. There is no ADS, magazine, reload animation, headshot multiplier, falloff,
attachment system, or client-owned damage.

## Energy Rifle defaults

- Damage: 20
- Fire interval: 0.45 seconds
- Projectile speed: 180 studs/second
- Detonation distance: 240 studs
- Projectile lifetime safety limit: 1.5 seconds
- Charge: 100 maximum, 10 per shot
- Battery: restores 50 charge and is consumed only after a valid recharge
- Crafting: 2 Coal and 1 Iron

Desktop fires with primary mouse and recharges a held rifle by pressing `E` on
a nearby or personally dragged Battery. Gamepad uses right trigger to fire.
Touch uses the contextual `FIRE`, `RECHARGE`, and `PICK UP` buttons. Enter the
crafting menu with `T`; this is intentionally separate from world interaction.

## Runtime flow

1. `GameConfig.RANGED_WEAPONS` owns weapon, projectile, charge, and request-rate values.
2. `RangedWeaponCatalog` validates and freezes those definitions at startup.
3. `RangedWeaponController` sends only an aim point and an input sequence.
   On touch, a direct living-enemy ray wins; only a miss can select a
   line-of-sight-valid candidate inside the configured screen and world radii.
4. `RangedWeaponSystem` verifies the equipped Tool, muzzle, state, drag state,
   cadence, charge, aim, and projectile caps.
5. One server Heartbeat advances all visible bolts with swept sphere casts and
   detonates them on contact or at their configured travel distance.
6. `EnemySystem` applies the configured damage only after an authoritative bolt hit.
7. The server broadcasts a separate unreliable explosion event so every nearby
   client can play the effect without receiving another player's hit confirmation.

The firing client also plays one short pooled muzzle flash/streak and light
camera impulse immediately. This is intentionally not a predicted projectile:
the authoritative bolt remains the only full-distance shot, and confirmed
enemy impacts return to the owner over a reliable packet before hit/kill camera
and haptic feedback plays.

Charge lives on the server and is mirrored to Player and Tool attributes for
the hotbar. Re-equipping or recreating a managed Tool does not refill it.

Distance detonations are visual only. The explosion does not deal radial damage;
direct-hit damage remains tied to the physical projectile collision.

## NPC Energy Rifle use

The player Energy Rifle remains a 180-stud-per-second weapon managed by
`RangedWeaponSystem`. RifleAliens instead fire 150-stud-per-second straight
bolts through the server-owned `EnemyProjectileSystem`; this does not alter the
player weapon definition.

The NPC bolt reuses the Energy Rifle's projectile appearance and `Explosion`
presentation only. It has no charge cost, recharge flow, homing, or area
damage. A direct player collision deals the configured RifleAlien damage, while
the active shield intercepts an incoming bolt and applies the configured raw
shield damage before the bolt can reach a protected player.

## Explosion VFX contract

Explosion presentation is Studio-authored under:

```text
ReplicatedStorage
`-- Shared
    `-- Assets
        `-- VFX
            `-- Explosion [Part]
```

The Part may contain any number of Attachments. Every descendant
`ParticleEmitter` requires:

- `EmitCount`: a non-negative integer particle count.
- `EmitDelay`: a finite non-negative delay in seconds.

Emitters remain disabled and are emitted manually from pooled local clones.
Emitters with the same delay share one scheduled callback. The pool is
observer-distance culled and drops presentation when saturated instead of
allocating more effects. Missing or malformed presentation assets warn and
disable that effect without stopping gameplay or the loading lifecycle.

## Adding another straight energy weapon

For a weapon that uses the same single-bolt behavior:

1. Add its appearance/fallback entry to `GameConfig.GROUND_TOOLS`.
2. Add one definition to `GameConfig.RANGED_WEAPONS.DEFINITIONS`, including its
   `detonationDistanceStuds` and `explosionEffectName`.
3. Add the ID to `GameTypes.LoadoutItemType` and `GameTypes.ItemType`.
4. Add a same-named Tool under `ServerStorage.Assets.ItemModels.Tools` with a
   direct `Handle` and exactly one valid `Muzzle` Attachment.
5. Optionally add a crafting recipe to `GameConfig.CRAFTING.RECIPES`.
6. If it uses a new explosion style, add a contract-compliant Part with the
   matching effect name under `ReplicatedStorage.Shared.Assets.VFX`.

No placement, projectile, damage, input, charge, hotbar, or networking changes
are required. New firing modes such as burst, spread, penetration, or status
effects should be introduced as explicit catalog behavior fields before adding
weapons that use them; do not infer behavior from an item name.

## Adding another recharge item

1. Add a `storable = true` entry to `GameConfig.WORLD_ITEMS.DEFINITIONS`.
2. Add its restore amount to `GameConfig.RANGED_WEAPONS.RECHARGE_ITEMS`.
3. Point a weapon's `rechargeItemType` to it.
4. Add a same-named world model under
   `ServerStorage.Assets.ItemModels.WorldItems` and choose how it enters the run.

Recharge items must be real server-registered world items. A request is accepted
only when the item is unowned and nearby, or when it is the requesting player's
currently dragged item. Full weapons reject recharge without consuming it.


Related system notes: [RangedWeaponSystem](systems/RangedWeaponSystem.md), [EnemyProjectileSystem](systems/EnemyProjectileSystem.md).
