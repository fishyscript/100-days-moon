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

## Astronaut rescue sites (2026-11-14)

Seven astronauts, one per rescue site (`Astronaut_01`), replacing 10 (2 per site at landers and drill sites). Source: [spec](../specs/astronaut-tutorial-and-raid-warning.md), section 1.

| Zone | POI type | Rescue sites | Rule (`rescueSiteSelection`) |
|---|---|---|---|
| Level 2 | CrashedCargoLander (3) | 1 | `NearestToBase`: the site nearest `manifest.center`; it is the tutorial astronaut. |
| Level 3 | AbandonedDrillSite (3) | 2 | `SpreadAroundBase`: the pair with the largest smallest angle between them around the camp (wrap-aware). |
| Level 4 | RoverConvoyWreck (4) | 4 | All sites; `RoverConvoyWreckEmptyRescue` was removed. |

- The choice is a pure function of the sites' positions and the camp centre. The world seed only breaks ties within `POIS.RESCUE_SITE_TIE_TOLERANCE`, and input order never matters (sites are scanned by ordinal). Source: `SelectRescueOrdinals`, `RescueOrdinalsByPOI` and `GetContentProfileId(poiId, ordinal, rescueOrdinals)` in [POIAllocationRules](../../src/shared/Modules/POIAllocationRules.luau).
- The builder's `buildPOIs` now takes the centre and selects from all reservations. [MapGenerationValidator](../../src/server/Modules/MapGenerationValidator.luau) and [POIContentValidator](../../src/server/Modules/POIContentValidator.luau) recompute the selection from manifest positions after placement counts pass. The catalog check also requires a valid `rescueSiteSelection` and that the catalog's astronaut total equals `CONTENT.ASTRONAUT_COUNT` (7).
- `GENERATION_VERSION` 14 → 15, since the same seed now gives different rescue sites. Source: [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau).
- Tests: [POIExpansionTests](../../src/server/Tests/POIExpansionTests.luau) (offline, 2083 cases on 2026-11-14). (verify) Not yet run in Studio through `MapGenerationTests`, which also calls `POIExpansionTests.ValidateManifest` on real manifests.

## Startup speed

The loading screen lasts as long as map generation on a fresh server, so its cost is what players wait for. Source: [LoadingScreen](LoadingScreen.md), 2026-11-05 session log.

- **Base-terrain cache.** Manifest computation and validation sample the same heights many times: one Studio build of seed 104729 made about 402k samples over 133k distinct points, and the formation-independent part (relief noise, raid-route shaping, shield boundary) was about half the sampling time. While a session is open, every `TerrainHeightmap` sampler built for the same seed, center, spatial-index flag and `raidRoutes` table shares one cache of those five values per exact `(x, z)`. Formation, stamp, POI-pad and material work is never cached. A sampler whose manifest's `raidRoutes` table has been replaced stops using the cache, and points with `x` or `z` exactly 0 (table keys can't tell -0 from +0) or NaN are never cached. The builder freezes the routes right after building them, since the cache trusts a routes table never changes. Source: `sampleBase`, `getBaseColumns`, `BeginBaseCache` / `EndBaseCache` in [TerrainHeightmap](../../src/server/Modules/TerrainHeightmap.luau), `Build` in [WorldManifestBuilderV3](../../src/server/Modules/WorldManifestBuilderV3.luau).
- **Session span.** `initializeAttempt` opens the session before `ManifestComputation` and closes it after `ManifestValidation`, and again after the attempt's `xpcall` so a failed attempt can't leave it open. Terrain writing and later public surface queries sample each column about once, so they run uncached. `EndBaseCache` empties the session, because the validator's base sampler is kept, unsampled, through terrain writing and would otherwise hold every entry until the attempt ends. Source: [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).
- **Yield slice.** Manifest computation yields one frame every `PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS` (0.25 s, was 0.08 s). At 0.08 s a Studio build spent about 3.9 s waiting on frames, at 0.25 s about 1.9 s. Source: [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau).
- **Determinism.** Neither change alters the world: Studio manifest digests stayed `5d895741` (seed 104729), `070dd39d` (8675309) and `05778bf7` (31415926) for party size 1. On 2026-11-05 every `RECOVERY.FALLBACK_SEEDS` seed at party sizes 1 and 6 built with and without a session gave the same digest and `ValidateSampler` report (16 of 16, Studio Edit mode; session log). `--!native` was tried and rejected because it changed the digests. Tests: the cache parity section of [TerrainHeightmapParityTests](../../src/server/Tests/TerrainHeightmapParityTests.luau) and the session checks in [recovery-tests](../../tools/world-generation/recovery-tests.luau).
- **Measured** (Studio, fast mode off, 2026-11-05): seed 104729 playable 16.7–19.1 s → 13.3–14.4 s; seed 31415926 12.08 → 10.61 s. The 10 s Studio target (`TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS`) is still missed on 104729.
- **Remaining cost** (verify; from one profiling pass): POI apron and formation slope proofs, `reservationsRemainSafe` re-checking every reservation per candidate, `findHostPOIReservation`, and `ManifestValidation` (about 2.4 s, unchanged by the cache). Each needs an algorithmic change that must keep digests identical.

## Known issues

- Settings step 9: client [POILODController](../../src/client/Controllers/POILODController.luau)
  passes a 120-stud near threshold while Performance Mode is on, instead of
  the normal 180. [POILODRules](../../src/shared/Modules/POILODRules.luau)
  retains the far threshold/hysteresis, and the controller retains
  missing-variant fallback, reveal and collision behavior. The server
  generator is unchanged. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Current-source timings, seed recovery and mobile visual acceptance require fresh Studio/runtime evidence; this note records code inspection only. Older [QA results](../WorldGenerationQA.md) identify their own generation versions.
- (verify) Exercise a content-publisher failure after playable startup and confirm joining players observe the intended playable-area fallback; the failure path exists in [Start](../../src/server/Systems/MapGenerationSystem.luau), but was not run for this note.
