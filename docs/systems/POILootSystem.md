# POILootSystem

## Purpose

Spawns configured POI loot at authored sockets once its generator band is ready. Loot spawning is independent of [POI encounter](POIEncounterSystem.md) clearance and player proximity. See [POI authoring](../MAP_GENERATION.md). Source: [POILootSystem](../../src/server/Systems/POILootSystem.luau).

## Code

[POILootSystem](../../src/server/Systems/POILootSystem.luau) binds generated POI Models during `Init`, validates unique `POIInstanceId`, content profiles, required levels and nonduplicated `LootSpawns` sockets, then scans active-run records. Consumable, LoadoutPickup and WorldItem profiles select `WorldItemSystem.SpawnConsumable`, `SpawnLoadoutPickup` or `SpawnItem`; Cache profiles call [LootCacheSystem.Spawn](LootCacheSystem.md) with cacheId and POI/socket context, recording the returned Root. The loop checks generator level and [MapGenerationSystem](MapGenerationSystem.md) readiness before spawning.

## Remotes and data

No direct remote or save write. Model `LootState` is `Empty`, `Dormant`, `Pending`, `Spawned` or `Failed`; `GetState(instanceId)` exposes it server-side. Spawned items receive `POIInstanceId`, `LootProfileId` and `SocketName`. World-item capacity exhaustion schedules a retry; spawn errors/nil results mark that socket failed. A spawned socket is never refilled when its item is collected, and terminal `Spawned`/`Failed` records are skipped. Source: [POILootSystem](../../src/server/Systems/POILootSystem.luau).

Caches bypass the loose-item capacity check. LootCacheSystem owns capacity
retries for their contents after opening. A disabled cache spawn marks the
socket Failed without adding a warning per POI; LootCacheSystem has already
warned once. Sources: [POILootSystem](../../src/server/Systems/POILootSystem.luau),
[LootCacheSystem](../../src/server/Systems/LootCacheSystem.luau).

## Config

Reads `GameConfig.MAP_GENERATION.RUNTIME_FOLDER_NAME`, `POI_RUNTIME_FOLDER_NAME`, `ASSETS.SOCKETS_FOLDER_NAME`, `CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS/ENCOUNTER_RETRY_SECONDS`, generator level count, and `POIS.CONTENT_PROFILES/LOOT_PROFILES`. Loot profiles define spawn kind, item type and socket names. Sources: [POILootSystem](../../src/server/Systems/POILootSystem.luau), [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau), [POICatalog](../../src/shared/Config/POICatalog.luau), [GameConfig](../../src/shared/Config/GameConfig.luau).

Cache profiles use cacheId instead of itemType and all target Loot_01.
Cargo lander, drill site and rover convoy use FieldCache; habitat, relay and
mass driver use ExpeditionCache; both Crimson sites use CrimsonCache. This
replaces the three loose expedition profiles. Enemy, consumable and astronaut
profiles retain their separate content. Source:
[POICatalog](../../src/shared/Config/POICatalog.luau).

## Known issues

- The generated POI folder is bound once at `Init`; there is no child-added/rebinding path in this module. Source: [bindRuntimePOIs](../../src/server/Systems/POILootSystem.luau).
- (verify) Confirm current authored socket counts, item templates and spawn-failure behavior in Studio. No runtime loot/capacity checks were performed for this note.

## Site type on caches (2026-11-17)

`spawnLoot` passes the POI model's `POIId` attribute (set by
[POIRuntimePublisher](../../src/server/Modules/POIRuntimePublisher.luau)) to
`LootCacheSystem.Spawn` as `poiId`, so a cache knows which site type it stands at
([BlueprintSystem](BlueprintSystem.md)).
[POILootSystem.luau](../../src/server/Systems/POILootSystem.luau)

## The Crashed Probe's cache (2026-11-18)

- **On since 2026-11-18.** `CRASHED_PROBE.ENABLED`
  ([CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau)) is true. In Studio, 2026-11-18
  (seed 104729) the Probe's `ProbeCache` spawned Sealed at Shield Level 1, and `OpenCache`
  spilled CrackerPack, DriedFruitPouch, RationBar and Rosalite_Fragment. With the flag false no
  world has a Probe, and the Index keeps Battery and Rosalite at Shield Level 2.
- The Crashed Probe (level 1, [MapGenerationSystem](MapGenerationSystem.md)) uses the loot
  profile `ProbeCache`: a supply cache at `Loot_01`, cache id `ProbeCache`. Its band is ready at
  startup, so its cache spawns at generator level 1, before any other site's.
- `ProbeCache` ([CacheCatalog](../../src/shared/Config/CacheCatalog.luau)) is the field cache
  (same 15 Coins, the same `FIELD_ROLLS` pool table, the RationBar) plus one guaranteed
  `Rosalite_Fragment`, so a crew that finds the Flare blueprint there can craft its first Flare
  on day 1 ([BlueprintSystem](BlueprintSystem.md)). No other cache holds or rolls Rosalite.
- The field pool includes a Battery, so a Battery can now come from a level-1 cache; the Index
  shows Battery and Rosalite from Shield Level 1 (`IndexRulesTests`).
- Tests: the cache section of
  [CrashedProbeTests](../../src/server/Tests/CrashedProbeTests.luau).

## Held loot (2026-11-20)

For the Alien Nest's reward ([NestSystem](NestSystem.md), spec step 4). Sources:
[POILootSystem](../../src/server/Systems/POILootSystem.luau),
[POICatalog](../../src/shared/Config/POICatalog.luau),
[POIContentValidator](../../src/server/Modules/POIContentValidator.luau).
- **What it is:** a loot profile with `heldUntilReleased = true` holds its whole site's loot. The
  record binds with `held = true` and `LootState = "Held"`, and the scan skips it. A non-boolean
  value fails at bind and in the content validator.
- **Release:** `POILootSystem.Release(instanceId)` clears the hold and sets `Dormant`. The next scan
  spawns the loot like any site's, once its level is ready. It returns false for an unknown or
  unheld site.
- **The Nest:**
  - `LOOT_PROFILES.NestCache` is a `CrimsonCache` at `Loot_01`, held.
  - The `AlienNest` content profile uses it.
  - NestSystem calls `Release` when the core dies.
  - The cache carries `poiId = "AlienNest"`, so opening it grants the Nest's tape (since step 6;
    [TapeSystem](TapeSystem.md#the-phase-2-tapes-2026-11-20)).
- **Not reset:** a hold is not re-armed when a new run starts, consistent with sockets that are never
  refilled.
- **Index side effect:** with the sites flag on, the Crimson cache now has a level-4 source, so
  Crimsonite's Index range is Shield Level 4. "Crimson Caches" sorts before "Expedition Caches" in
  source lines. `IndexRulesTests` is flag-aware.
