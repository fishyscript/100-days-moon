# OrganicProcessorSystem

## Purpose

Converts accepted organic/fuel inputs into an internal fuel buffer and produces physical food while the run and shield are active and an output slot is free. [OrganicProcessorSystem.luau](../../src/server/Systems/OrganicProcessorSystem.luau)

## Code

- Server: [OrganicProcessorSystem.luau](../../src/server/Systems/OrganicProcessorSystem.luau), using [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau) and [BraceletOnboardingSystem.luau](../../src/server/Systems/BraceletOnboardingSystem.luau).
- Shared: [OrganicProcessorRules.luau](../../src/shared/Modules/OrganicProcessorRules.luau) resolves input values, capacity/fuel checks, and output placement.
- No dedicated client controller; food handling belongs to [HungerSystem](HungerSystem.md) and [WorldItemSystem](WorldItemSystem.md).
- Related: [food design](../DESIGN.md#hunger-health-and-sprint), [CarbonMeteoriteSystem](CarbonMeteoriteSystem.md).

## Remotes and data

No processor request packet. Overlap scans and validated drag-release callbacks drive intake. Claims require power/readiness, acceptable value/capacity, physical overlap, and a world-item lock; opening-required fuel and Coal reserved for unfunded bracelets are excluded. Fuel increases only after destroying the accepted item. [OrganicProcessorSystem.luau](../../src/server/Systems/OrganicProcessorSystem.luau)

Fuel, capacity, status, and output count are replicated on the processor using configured attributes; output items carry slot/marker attributes. Failed output creation refunds fuel and retries. Server state resets for a run and is not directly saved. [OrganicProcessorSystem.luau](../../src/server/Systems/OrganicProcessorSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `ORGANIC_PROCESSOR` owns model/hitbox/output names, `INPUT_VALUES`, `ENEMY_CORPSE_FUEL_VALUE`, `CAPACITY`, `FUEL_PER_MRE`, `OUTPUT_ITEM_TYPE`, `MAX_OUTPUTS`, output spacing, fuel-bar settings, status/attribute names, and scan/retry/production timing. Studio uses `STUDIO_PRODUCTION_SECONDS` instead of `PRODUCTION_SECONDS`. Also reads `CRAFTING.GAME_MAP_NAME`, `CRAFTING.CRAFT_AREA_NAME`, and `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`. [Reads](../../src/server/Systems/OrganicProcessorSystem.luau)

## Known issues

- (verify) Check authored `Organic_Processor`, `Hitbox`, `MRE1Att`, fuel bar, and output stacking. Studio production timing differs from live timing by design. [Instance resolution/producer](../../src/server/Systems/OrganicProcessorSystem.luau), [configured names/timing](../../src/shared/Config/GameConfig.luau)
- Same as the grinder: no prompt, so no visible station name until the UI artist adds a label (QA I06, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
