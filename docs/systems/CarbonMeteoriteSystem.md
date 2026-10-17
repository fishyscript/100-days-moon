# CarbonMeteoriteSystem

## Purpose

Places carbon meteorites in ore regions, exposes five mineable shells and converts the final core into a draggable world item. See [MiningSystem](MiningSystem.md), [OreSpawner](OreSpawner.md) and [item model workflow](../ITEM_MODELS.md). Source: [CarbonMeteoriteSystem](../../src/server/Systems/CarbonMeteoriteSystem.luau).

## Code

[CarbonMeteoriteSystem](../../src/server/Systems/CarbonMeteoriteSystem.luau) validates the script-free archivable template, caches collider/shell metadata, seeds placement per region and registers `CarbonMeteoritePlacement` with [MapGenerationSystem](MapGenerationSystem.md). Placement uses ground raycasts, bounded attempts, meteorite spacing and overlap rejection. Runtime models live under `Workspace.Runtime.CarbonMeteorites`; authored ore-region ID/type/required level select counts and access.

## Remotes and data

No direct remote; [MiningSystem](../../src/server/Systems/MiningSystem.luau) calls target/capacity/damage APIs after authorizing the hit. Damage must be positive finite, and access requires the generator band and generation readiness. Each broken shell resets shell health until the last shell releases the core. The final core is unanchored, welded around its collider and registered through `WorldItemSystem.RegisterExternalItem` as non-storable, non-expiring, cap-counted, rigid-carry `CarbonCore`. A registration failure restores a mineable pending-release state for another attempt. Source: [CarbonMeteoriteSystem](../../src/server/Systems/CarbonMeteoriteSystem.luau).

Node tags/attributes expose mining identity, ore type, stage/health, shells remaining and band readiness. Release removes mining tags and moves the model to the world-items container. This module has no persistent save write. Source: `setNodeAttributes`, `releaseCore` and `TryDamage` in [CarbonMeteoriteSystem](../../src/server/Systems/CarbonMeteoriteSystem.luau).

## Config

`ORGANIC_PROCESSOR.CARBON_METEORITES` supplies template hierarchy names, ore/item IDs, shell health, region counts, placement attempts/ground clearance/spacing and drag clearance. Current shell health is 25. Access also reads `GENERATOR.FIRST_ACTIVE_LEVEL`. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau) and [CarbonMeteoriteSystem](../../src/server/Systems/CarbonMeteoriteSystem.luau).

## Known issues

- Missing/invalid templates, ore regions, world seed or runtime folders disable this system with warnings; placement exhaustion skips the slot and warns. Source: [Init / spawnRegion](../../src/server/Systems/CarbonMeteoriteSystem.luau).
- (verify) Check actual shell/core hierarchy, rigid drag behavior and final-core registration retry in the target Studio place. This is source inspection, not a physics acceptance record.
