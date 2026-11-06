# ConsumableSpawner

## Purpose

Spawns a configured food item once for each eligible consumable marker when the run, generator level, and generated level are ready. A nil result from SpawnConsumable schedules a retry; an unknown consumable definition warns without retrying. Destroying a successfully spawned item does not reset its spawned flag. [ConsumableSpawner.luau](../../src/server/Systems/ConsumableSpawner.luau)

## Code

- Server: [ConsumableSpawner.luau](../../src/server/Systems/ConsumableSpawner.luau), using [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau), [MapGenerationSystem.luau](../../src/server/Systems/MapGenerationSystem.luau), and [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau).
- No dedicated client controller; food interactions belong to [HungerSystem](HungerSystem.md) and [WorldItemSystem](WorldItemSystem.md).
- Related: [food design](../DESIGN.md#hunger-health-and-sprint).

## Remotes and data

No packet handlers or datastore writes. Reads BasePart markers in `Workspace.GameMap.ConsumableSpawns`: `ConsumableType` selects the definition and `RequiredGeneratorLevel` must be an integer within configured generator levels. Copies `POIInstanceId` and `SocketName` onto created items when present. State and retry generations are held per marker. [ConsumableSpawner.luau](../../src/server/Systems/ConsumableSpawner.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CONSUMABLE_SPAWNER.DEFAULT_ITEM_TYPE`, `CONSUMABLE_SPAWNER.RETRY_SECONDS`, `CONSUMABLES`, and `GENERATOR.LEVELS`. [Reads](../../src/server/Systems/ConsumableSpawner.luau)

## Infinite mode resupply (2026-11-05)

`ConsumableSpawner.EnableResupply(seconds)` is called once when an infinite run passes
day 100 ([spec](../specs/infinite-mode.md)).
- Markers emptied so far respawn after `INFINITE_MODE.FOOD_RESPAWN_SECONDS` (240).
- Each item destroyed afterwards marks its marker unspawned and schedules a respawn on
  the same timer.
- Storing a consumable in the sack destroys its world item, so storing counts as using
  it. Stockpiling can't beat one item per marker per 240 s.
- The generator-level and map-readiness gates still apply at spawn time.
- Each waiting marker holds `resupplyAt`, so a generator level-up (which refills empty
  markers) can't bring it back early. A fresh reviewer found that gap.
- **Tests:** `tools/bug-reports/run-consumable-resupply-tests.mjs` (12 checks, 3 mutants
  caught). In Studio, a spot emptied before day 100 and one emptied after it each
  refilled 240 s later.
- Source: [ConsumableSpawner](../../src/server/Systems/ConsumableSpawner.luau).

## Known issues

- (verify) If generator unlock precedes generated-band readiness, confirm food eventually spawns. A readiness-gated return does not schedule a retry, and this module subscribes to run/level changes but not MapGenerationSystem.OnLevelReady. [ConsumableSpawner.luau](../../src/server/Systems/ConsumableSpawner.luau)
- (verify) Confirm authored/generated marker availability. A missing spawn folder or empty marker collection only warns; invalid required-level attributes error. [ConsumableSpawner.luau](../../src/server/Systems/ConsumableSpawner.luau)
