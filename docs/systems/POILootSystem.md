# POILootSystem

## Purpose

Spawns configured POI loot at authored sockets once its generator band is ready. Loot spawning is independent of [POI encounter](POIEncounterSystem.md) clearance and player proximity. See [POI authoring](../MAP_GENERATION.md). Source: [POILootSystem](../../src/server/Systems/POILootSystem.luau).

## Code

[POILootSystem](../../src/server/Systems/POILootSystem.luau) binds generated POI Models during `Init`, validates unique `POIInstanceId`, content profiles, required levels and nonduplicated `LootSpawns` sockets, then scans active-run records. Each profile selects `WorldItemSystem.SpawnConsumable`, `SpawnLoadoutPickup` or `SpawnItem`. The loop checks generator level and [MapGenerationSystem](MapGenerationSystem.md) readiness before spawning.

## Remotes and data

No direct remote or save write. Model `LootState` is `Empty`, `Dormant`, `Pending`, `Spawned` or `Failed`; `GetState(instanceId)` exposes it server-side. Spawned items receive `POIInstanceId`, `LootProfileId` and `SocketName`. World-item capacity exhaustion schedules a retry; spawn errors/nil results mark that socket failed. A spawned socket is never refilled when its item is collected, and terminal `Spawned`/`Failed` records are skipped. Source: [POILootSystem](../../src/server/Systems/POILootSystem.luau).

## Config

Reads `GameConfig.MAP_GENERATION.RUNTIME_FOLDER_NAME`, `POI_RUNTIME_FOLDER_NAME`, `ASSETS.SOCKETS_FOLDER_NAME`, `CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS/ENCOUNTER_RETRY_SECONDS`, generator level count, and `POIS.CONTENT_PROFILES/LOOT_PROFILES`. Loot profiles define spawn kind, item type and socket names. Sources: [POILootSystem](../../src/server/Systems/POILootSystem.luau), [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau), [POICatalog](../../src/shared/Config/POICatalog.luau), [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- The generated POI folder is bound once at `Init`; there is no child-added/rebinding path in this module. Source: [bindRuntimePOIs](../../src/server/Systems/POILootSystem.luau).
- (verify) Confirm current authored socket counts, item templates and spawn-failure behavior in Studio. No runtime loot/capacity checks were performed for this note.
