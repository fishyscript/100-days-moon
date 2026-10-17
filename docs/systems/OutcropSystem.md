# OutcropSystem

## Purpose

Publishes mineable buried-supply caches from the world manifest and releases deterministic food/material rewards after two stages. See [MapGenerationSystem](MapGenerationSystem.md), [MiningSystem](MiningSystem.md) and [world authoring](../MAP_GENERATION.md). Source: [OutcropSystem](../../src/server/Systems/OutcropSystem.luau).

## Code

- [OutcropSystem](../../src/server/Systems/OutcropSystem.luau) validates the biome/stage asset library, registers `BuriedSupplies` as a level publisher and creates anchored visual models with an invisible `MiningTarget`. Access requires generator level (at least the first active band) and generation readiness.
- [OutcropRules](../../src/shared/Modules/OutcropRules.luau) rolls seeded rewards and applies `Intact -> Exposed -> Spent` transitions. [OutcropPlacement](../../src/shared/Modules/OutcropPlacement.luau) supplies the normal/yaw basis and contact-fit rules; [OutcropRewardTransaction](../../src/server/Modules/OutcropRewardTransaction.luau) rolls back all newly spawned rewards on a failed non-yielding batch.

## Remotes and data

No direct remote; [MiningSystem](../../src/server/Systems/MiningSystem.luau) supplies the authorized hit/player. Target APIs expose radius/position and required capacity. A busy guard prevents reentrant damage. Final-stage reward creation must succeed before committing the stage/visual change. Spent caches lose mining tags. Attributes publish `NodeId`, `OreType`, `ResourceCategory`, required level, radius, health/stage and `WorldBandReady`; folder counts expose planned versus placed caches. Sources: [OutcropSystem](../../src/server/Systems/OutcropSystem.luau), [rules](../../src/shared/Modules/OutcropRules.luau), [transaction](../../src/server/Modules/OutcropRewardTransaction.luau).

## Config

`GameConfig.OUTCROPS` maps to [OutcropConfig](../../src/shared/Config/OutcropConfig.luau): asset/runtime names, biome/count by level, collider/radius, stage health, food pool/count and material chance/pools. Current stages have 60/45/0 health. Placement helpers read its slope/contact settings. Reward offsets use `MINING.DROP_SCATTER_RADIUS/DROP_HEIGHT`; access reads `GENERATOR.FIRST_ACTIVE_LEVEL`. Sources: [system](../../src/server/Systems/OutcropSystem.luau), [rules](../../src/shared/Modules/OutcropRules.luau), [placement](../../src/shared/Modules/OutcropPlacement.luau), [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- Safe placement may produce fewer caches than `COUNT_BY_LEVEL`; the runtime folder reports actual totals and logs shortfalls. Source: [OutcropSystem.Init](../../src/server/Systems/OutcropSystem.luau).
- (verify) Confirm the current Studio library has all biome `Intact`/`Exposed`/`Spent` Models with PrimaryParts, and test rollback under spawn failure. No live verification accompanies this note.
