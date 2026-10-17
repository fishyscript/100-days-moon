# GroundToolSpawner

## Purpose

Creates configured ground-tool pickups at offsets from the generator during an active run and clears its tracked items when the run leaves Active. [GroundToolSpawner.luau](../../src/server/Systems/GroundToolSpawner.luau)

## Code

- Server: [GroundToolSpawner.luau](../../src/server/Systems/GroundToolSpawner.luau), using [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau) and [RunState.luau](../../src/server/Systems/RunState.luau).
- Pickup/equipment clients are grouped in [WorldItemSystem](WorldItemSystem.md) and [LoadoutSystem](LoadoutSystem.md).
- Related: [equipment design](../DESIGN.md#run-equipment-upgrades), [item models](../ITEM_MODELS.md).

## Remotes and data

No packet handler or persistent save. `GROUND_TOOLS` entries with `spawnInWorld ~= false` receive in-memory spawn state. `Workspace.GameMap.GeneratorMarker` anchors placement; destroyed items clear the tracked reference, but there is no recurring respawn timer in this module. [GroundToolSpawner.luau](../../src/server/Systems/GroundToolSpawner.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `GROUND_TOOLS[*].spawnInWorld` and `spawnOffsetFromGenerator`. [Reads](../../src/server/Systems/GroundToolSpawner.luau)

## Known issues

- (verify) Confirm the generator marker and configured tool assets in Studio. Missing marker or failed item creation warns; spawning runs from Start and Active state changes. [GroundToolSpawner.luau](../../src/server/Systems/GroundToolSpawner.luau)
