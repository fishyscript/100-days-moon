# MapGenerationSystem

## Purpose

Owns seeded world startup, staged Terrain/content publication, per-level readiness and generation diagnostics. The full manifest is computed before Terrain is changed; playable bands finish before the outer world. See [World Generation V3](../WorldGenerationV3.md), [POI authoring](../MAP_GENERATION.md) and the dated [QA record](../WorldGenerationQA.md). Source: [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).

## Code

- [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau): `Init` validates assets/config, resolves seed and party size, prepares camp/POIs, writes playable Terrain and carves playable caves. `Start` invokes registered content publishers, publishes decor, marks each band ready, then writes outer bands and remaining Terrain.
- [MapManifestBuilder](../../src/server/Modules/MapManifestBuilder.luau) is the compatibility entrypoint forwarding to [WorldManifestBuilderV3](../../src/server/Modules/WorldManifestBuilderV3.luau). [TerrainWriter](../../src/server/Modules/TerrainWriter.luau) exposes chunk plans/write stats; [POIRuntimePublisher](../../src/server/Modules/POIRuntimePublisher.luau) exposes staged output and commit/rollback transactions.
- Content publishers register during system `Init`, before generation `Start`. Ore, supplies and astronauts are covered in [OreSpawner](OreSpawner.md), [OutcropSystem](OutcropSystem.md) and [RescueSystem](RescueSystem.md). Source: `RegisterLevelContentPublisher` / `completeLevelReadiness` in [orchestrator](../../src/server/Systems/MapGenerationSystem.luau).
- V2 ore-region types and validation remain for legacy compatibility; `OreSpawner` still resolves the region container. Sources: [MapGenerationTypes](../../src/server/Modules/MapGenerationTypes.luau), [MapGenerationValidator](../../src/server/Modules/MapGenerationValidator.luau), [OreSpawner](../../src/server/Systems/OreSpawner.luau).

## Remotes and data

No client request remote is registered here. Public server APIs expose seed, manifest/digest, surface sampling, timing/report snapshots, readiness queries, `OnLevelReady` and `WaitForLevelReady`. A `BindableFunction` runtime-report bridge supports reading the runtime generation report. `GameMap` attributes publish seed, attempt/fallback status, generation state, timings and per-level readiness. These are runtime diagnostics; this module does not save a world to a DataStore. Source: [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).

The configured seed override attribute is honored only in Studio and must be a finite integer; other runs choose a random positive seed. Source: `chooseWorldSeed` in [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).

Startup tries the requested seed followed by a shuffled, deduplicated, bounded fallback pool. Only failures inside retryable phases with successful cleanup advance to another seed; config/assets/party setup and finalized transactions remain terminal. Cleanup rolls back POIs/camp, clears owned Terrain and restores the material palette. Outer-world `Start` failures set `Failed` and report that the prepared playable area remains available. Source: `initializeAttempt`, `Init` and `Start` in [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) exposes [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau) as `MAP_GENERATION`. Direct orchestration reads include `ATTRIBUTES`, `STATES`, `SEED_OVERRIDE_ATTRIBUTE`, `RECOVERY.FALLBACK_SEEDS/MAX_FALLBACK_ATTEMPTS`, `PROGRESSIVE` slice/readiness/playable-level settings, `TERRAIN` timing targets, `DECOR` quality/budget/diagnostic settings and generator level count. Current recovery cap is three fallback attempts; playable reveal level is two. Source: [orchestrator](../../src/server/Systems/MapGenerationSystem.luau) and [configuration](../../src/shared/Config/MapGenerationConfig.luau).

## Known issues

- Settings step 9: client [POILODController](../../src/client/Controllers/POILODController.luau)
  passes a 120-stud near threshold while Performance Mode is on, instead of
  the normal 180. [POILODRules](../../src/shared/Modules/POILODRules.luau)
  retains the far threshold/hysteresis, and the controller retains
  missing-variant fallback, reveal and collision behavior. The server
  generator is unchanged. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Current-source timings, seed recovery and mobile visual acceptance require fresh Studio/runtime evidence; this note records code inspection only. Older [QA results](../WorldGenerationQA.md) identify their own generation versions.
- (verify) Exercise a content-publisher failure after playable startup and confirm joining players observe the intended playable-area fallback; the failure path exists in [Start](../../src/server/Systems/MapGenerationSystem.luau), but was not run for this note.
