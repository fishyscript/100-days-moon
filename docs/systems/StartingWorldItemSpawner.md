# StartingWorldItemSpawner

## Purpose

Attempts each configured starting world-item spawn once when the active run reaches its required generator level. [StartingWorldItemSpawner.luau](../../src/server/Systems/StartingWorldItemSpawner.luau)

## Code

- Server: [StartingWorldItemSpawner.luau](../../src/server/Systems/StartingWorldItemSpawner.luau), delegating creation to [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau).
- No dedicated client; interaction is covered by [WorldItemSystem](WorldItemSystem.md).
- Related: [item models](../ITEM_MODELS.md).

## Remotes and data

No packet handler or datastore write. Validates item definitions, finite Vector3 offsets, and generator-level bounds during Init. Tracks attempted entries and created items in server tables; leaving Active destroys tracked items and clears those tables. Positions are relative to `GeneratorMarker` inside the configured game map. [StartingWorldItemSpawner.luau](../../src/server/Systems/StartingWorldItemSpawner.luau)

## Config

The current starting-spawn list is empty. [GameConfig.luau](../../src/shared/Config/GameConfig.luau)

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `WORLD_ITEMS.STARTING_SPAWNS` (`itemType`, `offsetFromGenerator`, `requiredGeneratorLevel`), `WORLD_ITEMS.DEFINITIONS`, `CRAFTING.GAME_MAP_NAME`, and `GENERATOR.LEVELS`. [Reads](../../src/server/Systems/StartingWorldItemSpawner.luau)

## Known issues

- A failed creation is already marked attempted and is not retried during that active run. (verify) Decide whether that behavior is desired for future nonempty spawn lists. [StartingWorldItemSpawner.luau](../../src/server/Systems/StartingWorldItemSpawner.luau)
