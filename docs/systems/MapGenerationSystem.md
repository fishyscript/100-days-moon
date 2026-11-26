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

## The Crashed Probe (2026-11-18)

A seventeenth POI, `CrashedProbe`: one small, unguarded wreck 80-110 studs from the generator in
the level-1 region, with one supply cache and no astronaut. Spec:
[exploration-content](../specs/exploration-content.md), phase 1. Contract details:
[MAP_GENERATION](../MAP_GENERATION.md#the-crashed-probe-one-unhosted-ungraded-level-1-site-2026-11-18).

- **On since 2026-11-18.** `ENABLED = true` in
  [CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau). That one flag switches
  the catalog entry (`enabled`, `minCount` and `maxCount` 1 or 0), the ninth tape, the Flare's
  blueprint site and recipe level, and the generation and asset-set versions (16 / 9 on,
  15 / 8 off). In Studio, 2026-11-18 (Play server, fast mode, solo, seed 104729) the live world built with 17 sites, versions 16 / 9, using the installed `CrashedProbe_V3`.
- **Where it goes in `Build`.** After the six-crew deposit allocation, before decor and buried
  supplies (`placeCampRingPOIs` in
  [WorldManifestBuilderV3](../../src/server/Modules/WorldManifestBuilderV3.luau); rules in
  [CrashedProbePlacement](../../src/server/Modules/CrashedProbePlacement.luau), numbers in
  `CrashedProbeConfig.PLACEMENT`). The Probe is placed without taking level 1's starter rock
  core, and decor and supplies then keep clear of it (below). If no site is found the build
  fails and seed recovery picks another seed.
- **No pad.** `gradesTerrain = false`: no heights change, so deposits, decor, corridors and
  caves validated before it stay valid. The publisher tilts the model to the ground's average
  slope and sinks it 0.2 studs ([POIRuntimePublisher](../../src/server/Modules/POIRuntimePublisher.luau)).
- **Party-independent.** It is placed from the six-crew deposits, so every party size of a seed
  gets the same site (checked by the sweep below).
- **Model.** `POIAssetRegistry` builds a code placeholder when no `CrashedProbe_*` Model is
  installed and the site is enabled ([brief](../assets/crashed-probe.md)); an installed one
  always wins, and the game has `CrashedProbe_V3`.
- **Validator.** `validatePOICatalogConfig`, `validateManifestPOIs` and the new
  `validateCampRingPOIs` in [MapGenerationValidator](../../src/server/Modules/MapGenerationValidator.luau).

### Offline seed sweep (2026-11-18)

New tool: [manifest-sweep.mjs](../../tools/world-generation/manifest-sweep.mjs) runs the real
`WorldManifestBuilderV3` and `MapGenerationValidator` (`POIContentValidator.ValidateManifest`
and `ValidateSampler`, as `MapGenerationSystem.Init` does) in luau-cli with engine doubles:
real Vector2/Vector3/CFrame math (single-precision vectors since the edge fix below), but a
mulberry32 `Random` instead of Roblox's generator, so a
seed builds a representative world, **not the world Studio builds** for it, and digests differ
from Studio. Raid directions are six evenly spaced unit vectors; POI asset metadata comes from
`tools/model-install/poi-install-spec.json` and the placeholder layout. Terrain writing,
publication and assets are not covered. `--probe on` turns the Probe on in the bundle only.
Usage: `node tools/world-generation/manifest-sweep.mjs --seeds 100 --party 1,6 --jobs 10 --probe on --out <file>`.

Seeds 1-100, party sizes 1 and 6 (200 builds), once with the Probe and once without, same
machine, 10 parallel jobs. Raw results were written to `tmp/world-generation/` (gitignored), so
rerun the command above to reproduce them.

- **Without the Probe:** 180 of 200 builds pass (90 seeds). The other 10 seeds fail at both
  party sizes with "Resource allocation is invalid" in this harness (its RNG differs from
  Studio's, so not necessarily a Studio failure), and fail with the same error with the Probe.
- **With the Probe:** 164 of 200 pass (82 seeds); every passing build has the Probe, at 80-110
  studs (median 90), on the same spot for party sizes 1 and 6 (no mismatches). 148 builds
  placed it on the first search; 16 needed two to four (starter-core retries, then the
  after-decor fallback); none needed the relaxed pass. No seed that failed without the Probe
  passes with it.
- **New failures: 8 seeds (7, 8, 13, 24, 32, 47, 73, 74), both party sizes.** In each, every
  early site lost level 1's starter rock core (or no other site lay 40 studs from those
  tried), and the after-decor search then rejected all
  3,744 candidates (13 x 144, strict and relaxed). Seed 7's rejections: raid corridors 2,028,
  deposits 723, decor 371, landing lanes 265, terrain stamps 249, lesson walk 108; the other
  seven are similar. About half the 80-110 ring is raid corridor (six 36-stud corridors with
  up to 14 studs of wiggle), and deposits and decor fill most of the rest once the decor is
  final.
- **Cost:** the Probe search takes a median 0.09 s per build offline (max 0.48 s), about 0.2 %
  of a build (max 0.5 %). Build times with the Probe were a median 0.94x the baseline's, which
  is noise from the parallel jobs. Studio is faster than luau-cli, so this is an upper bound on
  the share, not a Studio time (verify).
- **What turning it on needs** (done the same day: next section). Reserve level 1's starter
  rock core before the Probe is placed
  (as `reserveStarterRockCore` pins it today), so the Probe avoids the core rather than decor
  losing it, and build decor once; then rerun this sweep and require zero new failures. If a
  seed still fails, widen `MAXIMUM_DISTANCE_STUDS` (110 is the spec's) or allow the Probe in
  a corridor's wiggle margin. Seed recovery would absorb a failure with a fallback seed, but
  `RECOVERY.FALLBACK_SEEDS` is a fixed pool, so a world-breaking seed there is not acceptable.
- (verify) Not run in Studio: `MapGenerationTests` (it now checks the Probe's ring, ungraded
  entry, sockets and spacing) and `tools/terrain-rework/chunk5-seed-sweep.luau` (now records
  `crashedProbeDistance`) should be run in the dev place with the flag on, and a fixed-seed
  Play should show the wreck sitting on the ground, its cache, and `WorldPlayableSeconds`
  against the last measurement.

### Starter core pinned first (2026-11-18)

The fix the first sweep called for, revised the same day after review. Source: `Build`,
`placeCampRingPOIs`, `newCampRingSearch`, `buildCampRingStarterCores` and
`trimCampRingCoreToSites` in [WorldManifestBuilderV3](../../src/server/Modules/WorldManifestBuilderV3.luau);
`PlanStarterCore` and `NewSiteConfirmer` in
[CrashedProbePlacement](../../src/server/Modules/CrashedProbePlacement.luau). Every change runs
only while a camp-ring site is enabled (`hasEnabledCampRingPOI`, one rule shared with
`placeCampRingPOIs`).

- **Cores.** After deposits are allocated, every level-1 rock cluster that could hold the
  starter rock core (the repair's CompactRidge formations first, then the other level-1
  formations' rock families: `hasStarterRockCore` takes any complete rock-assembly core, and
  natural decor often uses a crater or basin) builds the cluster its decor would, against the
  existing deposits, so no deposit moves. A core's required rocks are measured with the rock
  category each will publish with (its formation's assembly recipe, or the sightline landmark's
  if the formation could host it and that is larger), as the validator measures them.
- **Plan** (`PlanStarterCore`), in order:
  - **Natural:** the Probe keeps clear of every complete core, and decor is built as usual with
    the Probe in place, so the camp area keeps its natural decor. Only if that decor has no
    complete core is the first core pinned and decor built again.
  - **CoreFirst:** the first core that leaves the Probe a site is pinned.
  - **ProbeFirst:** the Probe on its own, then the first complete core built around it.
  - **Repair:** no complete core clears the deposits (seeds whose natural decor has none, which
    run the same repair with the Probe off; checked on seeds 7, 9, 12 and 13), or nothing above
    worked: the core is pinned the starter-core repair's way (`reserveStarterRockCore`, which
    moves deposits) and the Probe placed around it; the build fails if that finds no site.
- **Pinned decor.** A core pinned for the Probe keeps its optional density-fill rocks up to the
  first that would break the POI decor rule with the Probe, and the starter formation keeps its
  other decor families for the density fill (`keepStarterFormationDecor`). The flag-off repair
  still pins only the core, as before.
- **Unused resource sockets.** `ResourceAllocator` drops any socket inside a POI's clearance from
  its pool, so a Probe beside an unused socket can change the six-crew allocation the validator
  re-runs with the Probe in place (`buildMaximumPartyDecorBlockers`); seed 56 failed validation
  that way. The Probe prefers to keep clear of every formation resource socket (kind
  `ResourceSocket`, a soft rule). A relaxed-pass site inside that clearance (or within
  `ALLOCATION_CHECK_EPSILON_STUDS` of it) stands only if the validator's allocation, re-run with
  the site in place, keeps exactly the same deposits. Results are cached per site, at most
  `MAXIMUM_ALLOCATION_CHECKS` (6) allocations run per build, and once those are spent such sites
  are refused before their terrain is sampled. As a hard rule it left seed 47 no site.
- **Yields.** The build checkpoints before each core, each placement search and each allocation.
- **Removed.** The first version's retry loop, its after-decor placement that trimmed optional
  rocks (`GetDecorTrims`) and `STARTER_CORE_RETRIES` / `RETRY_EXCLUSION_STUDS`.
- **Flag off is unchanged.** With `ENABLED = false` the builder makes the same calls in the same
  order (the repair block is now a shared local function). Offline digests of seeds 1-100 at
  party sizes 1 and 6 match HEAD (`3c4d2bc`) on all 180 passing builds, and the 20
  failing builds fail with the same error.
- **Tests.** `CrashedProbeTests` covers the plan order (`PlanStarterCore`), the per-build
  allocation cache and cap and the early refusal (`NewSiteConfirmer`, `Surface.admit`), and the
  category-measured core rocks. The builder paths (plan taken, allocation checks, decor builds)
  are recorded per build by the sweep tool through `BuildOptions.campRingObserver`.

Sweep: seeds 1-100, party sizes 1 and 6, Probe on and Probe off at the same time on 5 jobs each,
final code (offline tool above; not the worlds Studio builds for these seeds):

| | Probe off | Probe on |
|---|---:|---:|
| Builds that pass | 180 of 200 | 180 of 200 |
| New failures | | 0 |
| Probe placed, in passing builds | | 180 of 180 |
| Distance from the generator | | 80-110 studs, median 95 |
| Natural / CoreFirst / ProbeFirst / Repair | | 160 / 0 / 0 / 20 builds |
| Decor built twice (natural decor lost its core) | | 0 builds |
| Relaxed pass / allocation checks run | | 26 builds / 28 checks |
| Same site for party sizes 1 and 6 | | all 90 seeds |
| Total build time | 10161 s | 10172 s (1.00x) |

- The 20 builds that fail without the Probe (seeds 5, 27, 28, 40, 50, 65, 83, 90, 93, 100; "Resource allocation is
  invalid" in this tool) fail with the same error with it. No seed passes only with the Probe.
- The repair path ran on seeds 7, 9, 12, 13, 32, 47, 69, 70, 74 and 77; no build needed CoreFirst or
  ProbeFirst, and natural decor never lost its core. In a test copy with the natural step
  switched off, seeds 2, 3, 4 and 6 took CoreFirst, seed 1 ProbeFirst and seed 8 the repair at
  both party sizes, and all 12 builds passed, so the pinned-decor paths work in a real build.
- **Cost.** Per build, Probe on over off: median 1.01x (range 0.83-1.19x;
  mostly parallel-job noise). The Probe search takes a median 0.09 s (max 3.73 s).
  These are luau-cli times, not Studio times (verify).
- **Distance band.** The spec's 80-110 studs gives zero new failures, so
  `MAXIMUM_DISTANCE_STUDS` stays 110.
- Switched on 2026-11-18 after the Studio checks below.

### Single-precision edges (2026-11-18)

Studio found what the offline tool could not (coordinator's Studio sweep, seeds 1-50 at party
sizes 1 and 6, Roblox's own RNG): with the flag on, seed 46 failed at both party sizes with "POI
CrashedProbe_01 lies outside its camp ring". The lattice's outermost ring sat exactly on the
band's 110-stud edge; the builder measures in double precision, but `validateManifestPOIs`
re-measures with single-precision `Vector2`s and a 1e-6 epsilon, and read 110.0000076. 22 of
Studio's 87 placements sat exactly on 80 or 110 studs.

- **Fix.** The lattice's innermost and outermost rings now sit `RING_EDGE_INSET_STUDS` (0.05)
  inside the band (`CrashedProbePlacement.GetCandidates`); interior rings do not move. The
  validator's epsilon is unchanged.
- **Audit** of the Probe's other limits against the validator's single-precision re-checks:
  - Reveal boundary and First Contact ring: part of the band, so covered by the inset; the
    reveal-band check also has the 6-stud `REVEAL_BOUNDARY_MARGIN_STUDS`.
  - Raid corridors: the validator allows `RAID_ROUTE_POSITION_TOLERANCE_STUDS` (0.01), far above
    single-precision error.
  - Spacing from other sites: no margin before; the Probe now keeps `RULE_MARGIN_STUDS` (0.25)
    here too, like deposits, protected sockets and decor already did.
  - Decor habitats: builder and validator evaluate the same `Vector2` expression from the same
    stored position, so they agree exactly. `validateCampRingPOIs` re-runs the builder's own
    double-precision rules (raid landings, deposits, sockets), so those agree too.
  - Unused sockets: checked by re-running the allocator itself; the near-socket test errs
    towards checking by `ALLOCATION_CHECK_EPSILON_STUDS`.
- **Offline tool.** The sweep shim's `Vector2` and `Vector3` now keep single-precision components
  and compute `Magnitude`, `Unit`, `Dot` and `Cross` in single precision
  ([manifest-sweep-prelude](../../tools/world-generation/manifest-sweep-prelude.luau)). With the
  inset set to 0 it reproduces the failure (seed 34: "lies outside its camp ring"). Flag-off
  digests are compared with HEAD under the same shim. `CrashedProbeTests` also checks every
  lattice candidate in emulated single precision.

Sweep with the single-precision shim (seeds 1-100, party sizes 1 and 6, Probe on and off at the
same time on 5 jobs each):

| | Probe off | Probe on |
|---|---:|---:|
| Builds that pass | 180 of 200 | 180 of 200 |
| New failures | | 0 |
| Distance from the generator | | 80.05-109.95 studs, median 95 |
| Natural / CoreFirst / ProbeFirst / Repair | | 160 / 0 / 0 / 20 builds |
| Total build time | 17199 s | 17285 s (1.00x) |

- Flag-off digests match HEAD (`c4f7ae9`, same shim) on all 180 passing builds; the
  20 failing builds (seeds 5, 27, 28, 40, 50, 65, 83, 90, 93, 100) fail with the same error with the Probe on and off.
- No placement sits exactly on the band edge any more; natural decor never lost its core
  (decor built once in every build), and the repair ran on seeds 9, 12, 13, 32, 47, 61, 69, 70,
  74 and 77.

Switched on (2026-11-18):

- `ENABLED = true` in [CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau);
  the default offline runs now test the Probe on, and `--probe off` (rules runner, crafting
  harness, sweep tool) tests the old state.
- **Studio seed sweep** (Studio, 2026-11-18; fresh Play server, seeds 1-50 at party sizes 1 and 6,
  `Build` then both validators, before the edge inset): flag off, 11 failures (seeds 9, 19, 27,
  36 and 37 at both party sizes, seed 23 at party size 6); flag on, the same 11 plus seed 46,
  the single-precision ring-edge failure fixed below. The Probe sat 80-110 studs out (median
  92.5), on the same site at both party sizes. (verify) A Studio check of the inset is pending.
- **Live check** (Studio, 2026-11-18, seed 104729): 17 sites, versions 16 / 9, `CrashedProbe_V3`
  installed; the Probe's `ProbeCache` spawned Sealed at Shield Level 1; `OpenCache` spilled
  CrackerPack, DriedFruitPouch, RationBar and Rosalite_Fragment; `BlueprintFound_Flare` went
  true; `IndexStatus` showed `TapeCrashedProbe` saved.
- Seed 23's golden digest in `MapGenerationTests` is the human's to update; it has been stale
  since 2026-10-01 for flag-off worlds too (Studio, 2026-11-18).

## The Lava Tube and the Alien Nest (2026-11-20)

Two more POI types from exploration phase 2 ([spec](../specs/exploration-phase-2.md), build step
3): `LavaTube`, one per run in the level-3 ring, and `AlienNest`, one in the level-4 ring. This
step only places them, with code-built placeholders and empty content; steps 4 and 5 add the
nest's fight and the tube's cache, ore pocket and air pocket. Contract details:
[MAP_GENERATION](../MAP_GENERATION.md#the-lava-tube-and-the-alien-nest-two-hosted-sites-on-shared-hosts-2026-11-20).

- **Off by default.** `SITES_ENABLED = false` in
  [ExplorationPhase2Config](../../src/shared/Config/ExplorationPhase2Config.luau), exposed as
  `GameConfig.EXPLORATION_PHASE_2`. That one flag switches both
  [POICatalog](../../src/shared/Config/POICatalog.luau) entries (`enabled`, `minCount` /
  `maxCount` 1 or 0, and the host list, which is empty when off), `POICatalog.MAX_TOTAL` (19 on,
  17 off) and `GENERATION_VERSION` / `ASSET_SET_VERSION` (17 / 10 on, 16 / 9 off) in
  [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau). Both types are in
  `EXCLUDED_SITE_TYPES` in [TapeCatalog](../../src/shared/Config/TapeCatalog.luau) until step 6,
  which gave each its tape (on with the flag; [TapeSystem](TapeSystem.md#the-phase-2-tapes-2026-11-20)).
- **Hosted, on graded pads.** The tube is hosted by `BrokenBasaltEscarpment` (the level-3
  escarpment, which also hosts the second Abandoned Drill Site) and the nest by
  `HighlandCentralPeakCrater` (which also hosts the second and fourth Rover Convoy Wrecks). Both
  go through the normal host search (`findHostPOIReservation` in
  [WorldManifestBuilderV3](../../src/server/Modules/WorldManifestBuilderV3.luau)) with the
  hosted sites' 160-stud catalog spacing (200 next to the level-4 and level-5 expedition sites)
  and a graded pad, so the tube's floor sits on flat ground. Why these two: an escarpment suits
  a tube and a crater suits a nest; the escarpment hosts one drill site where the rille hosts
  two plus the drill cave; and the crater's rovers need 160 studs where `ResearchBasin`'s
  habitat needs 200. That is a judgment from the catalog: no other host pair was swept.
- **A formation can host more than one type.** The builder's `POI_ID_BY_HOST_FORMATION` (one type
  per formation) became `POI_IDS_BY_HOST_FORMATION`, the enabled types each formation hosts in
  `POIS.ORDER`. A Major candidate reserves each hosted type's sites in that order, each clear of
  the ones before, and fails if any does not fit. With the flag off every formation hosts one
  type, so the loop, its RNG draws and its order are what they were. The validator's "Host
  formation is shared by different POI types" config rule is gone (`validatePOICatalogConfig` in
  [MapGenerationValidator](../../src/server/Modules/MapGenerationValidator.luau));
  [ExpeditionIntegrationTests](../../src/server/Tests/ExpeditionIntegrationTests.luau) still
  refuses sharing for every other type.
- **Last in `POIS.ORDER`.** Both types are appended after `CrimsonContainmentSite`, so with them
  off every other type keeps its order index (reservation sort, publication order).
- **Placeholders.** [POIPlaceholderLayout](../../src/shared/Modules/POIPlaceholderLayout.luau)
  holds the data, metadata and checks, and
  [POIPlaceholderModelFactory](../../src/server/Modules/POIPlaceholderModelFactory.luau) builds the
  Model. [POIAssetRegistry](../../src/server/Modules/POIAssetRegistry.luau) uses them only while
  the type is enabled and no `<POIId>_*` Model is installed, like the Probe's. Numbers live in
  `LAVA_TUBE.PLACEHOLDER` and `NEST.PLACEHOLDER`.
  - **Lava Tube** (39 of 40 parts, 11 colliders): footprint 26 x 64 studs. Inside, a run 10
    wide from the mouth at Z -26 to Z 8, then an end chamber 18 wide to Z 28 (54 studs from the
    mouth to the end wall); floor top at Y 1, roof underside at Y 11 (10 studs of headroom). A
    6-stud porch lies in front of the mouth, and the shell stays 2.5 studs inside the footprint,
    so the graded pad is flat under all of it. The 11 colliders mirror the 11 shell parts (floor,
    walls, shoulders, end wall, roof). Sockets: `Entrance_01` on the porch, `Loot_01` against the
    chamber's left wall facing in, and `Ore_01`..`Ore_06` along the chamber walls and `AirPocket`
    by the vent in `GameplaySockets`.
  - **Alien Nest** (27 parts counting markers, 4 colliders; Studio, 2026-11-20): footprint 30 x 30. Three stacked resin discs (22,
    15 and 9 studs across, 5.5 studs tall in all) with a 4-stud `Core` ball on top. Sockets:
    `Entrance_01` and `Loot_01` on the pad in front (-Z), and `Core` (the Core part's centre),
    `Guard_01`..`Guard_03` and `Drop_01`..`Drop_04` around the mound in `GameplaySockets`.
  - Optional `GameplaySockets` are bounds-checked by the registry but not published in the asset
    metadata, so the builder never sees them.
- **Empty content.** The `LavaTube` and `AlienNest` content profiles hold no enemies,
  consumables, astronauts or loot, so `POIEncounterSystem` and `POILootSystem` bind them with
  nothing to spawn (the Probe's empty folders are the precedent). No validator required content.
  Since step 4 (2026-11-20) the `AlienNest` profile holds a held Crimson cache (`NestCache`) and an
  activation radius of 100, and [NestSystem](NestSystem.md) runs its fight from the
  GameplaySockets; it still has no POI enemies.
- **The drill cave.** `SubsurfaceCarver.validatePOIs` already refuses any cave operation within
  its radius + the site's footprint radius + `SUBSURFACE.POI_CLEARANCE_STUDS` (10) of an
  unrelated site, and runs for every site in Studio's cave preflight
  ([SubsurfaceCarver](../../src/server/Modules/SubsurfaceCarver.luau), `preflightCaves` in
  [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau)), so it covers the
  tube. In practice the hosted spacing keeps the tube 160 studs from the cave's drill site; the
  sweep measures the margin (below).
- **Tests.** New [ExplorationSitesTests](../../src/server/Tests/ExplorationSitesTests.luau) (rules
  runner): the catalog and flag, the shared hosts, tapes, both placeholders' prefab checks and
  budgets, and the tube's solid floor, walls and roof with an open mouth and 10 studs of
  headroom. Flag-aware counts in [TapeRulesTests](../../src/server/Tests/TapeRulesTests.luau),
  [CrashedProbeTests](../../src/server/Tests/CrashedProbeTests.luau),
  [POIExpansionTests](../../src/server/Tests/POIExpansionTests.luau),
  [ExpeditionIntegrationTests](../../src/server/Tests/ExpeditionIntegrationTests.luau) and
  [ExpeditionStudioChecks](../../src/server/Tests/ExpeditionStudioChecks.luau). The rules runner
  and the sweep tool take `--sites on|off`, like `--probe`.

### Offline seed sweep (2026-11-20)

Command: `node tools/world-generation/manifest-sweep.mjs --seeds 100 --party 1,6 --sites on --jobs 10`
([manifest-sweep](../../tools/world-generation/manifest-sweep.mjs); the row now carries each
phase-2 site's position, host and cave margin). Raw results were written to
`tmp/sweep-sites-on/` (gitignored). Baseline: `tmp/sweep-on6/sweep-on6.json`, the same sweep at
`ea05eb3` with the sites not yet in the code (generation 16).

| | Baseline (`ea05eb3`) | Sites on |
|---|---:|---:|
| Builds that pass | 180 of 200 | 180 of 200 |
| New failures | | 0 |
| Both sites on every passing build | | yes (19 sites each) |
| Lava Tube from the camp centre | | 284.1-473.5 studs, median 442.7 |
| Alien Nest from the camp centre | | 537.5-870.8 studs, median 787.1 |
| Same spot at party sizes 1 and 6 | | yes, both sites |
| Smallest cave margin (tube / nest) | | 429.5 / 255.0 studs |
| Total build time | 18714 s | 16254 s (0.87x) |
| Wall time (10 jobs) | 4920 s | 2291 s |

- The 20 failing builds are the baseline's (seeds 5, 27, 28, 40, 50, 65, 83, 90, 93 and 100 at
  both party sizes), with the same "Resource allocation is invalid" error and the same level-1
  bonus-deposit shortfall; only the guaranteed ratio in the message moves slightly (for example
  seed 28: 0.6043 to 0.6026), since two more sites change the allocation.
- Every tube was on `BrokenBasaltEscarpment` and every nest on `HighlandCentralPeakCrater`.
- Cave margin is the distance left under `SubsurfaceCarver`'s POI rule (operation radius +
  footprint radius + 10 studs) from any cave operation; it must stay at or above 0.
- The time rows compare loosely: the baseline ran on another day under other load, and this run
  shared the machine with the rules suites and the runners for its first minutes.
- Flag off (`--sites off`): seeds 1-12 at party sizes 1 and 6 give the baseline's digests
  (24 of 24 builds: 22 digests equal, and seed 5 fails at both party sizes with the baseline's error; 2026-11-20, `tmp/sweep-sites-on/off-seeds1-12.json`).
### Studio check (2026-11-20)

Game place, `SITES_ENABLED` switched on for the check only, fast mode, solo, Play server. Session
log 2026-11-20.

- **Live world,** seed 104729: generation 17 / asset set 10, digest `70bbc8b8`, 19 sites,
  playable in 13.2 s and Ready in 22.3 s. `LavaTube_01` (39 parts, 11 colliders) and
  `AlienNest_01` (27 parts, 4 colliders) were published, both level-upright.
- **The tube's inside:** Terrain voxels read at 300 points inside it (run and chamber, 2-10 studs
  up) and 27 on the porch: none solid. Terrain sits 0.36-0.98 studs under the floor's top, so it
  stays inside the 1.5-stud floor slab. The Nest's pad sits 0.2-0.7 studs above its root under the
  mound and sockets.
- **Seed set:** `MapManifestBuilder.Build`, `POIContentValidator.ValidateManifest` and
  `MapGenerationValidator.ValidateSampler` in the Play server, seeds 1-10 at party size 1 and 1-3
  at party size 6. 12 of 13 build, each with 19 sites. Seed 9 at party size 1 fails with
  `BONUS_SHORTFALL: Iron bonus yield 25 is below 39`, one of the seeds that also fail with the
  flag off (2026-11-18 Studio sweep above).
- **Console:** no errors, and no warnings beyond the ones every build prints (decor targets, the
  outcrop supply-cache fit).
- (verify) Not run in Studio: `MapGenerationTests` and `ExpeditionStudioChecks` with the flag on,
  the third-person camera inside the tube on a phone, walking in, two clients.

## Debris and wreck collision (2026-11-23)

QA (6 testers): players walk through the spaceship, broken ship parts and other parts.

- **Cause in code:** `IndustrialDebris` (the only primitive decor family, placed only in the
  Abandoned Drill Site's chamber, `MapGenerationConfig.SUBSURFACE.CONTENT`) had
  `collisionClass = "None"`, so every placed copy was visual-only
  ([DecorCatalog](../../src/shared/Config/DecorCatalog.luau)).
- **Fix:** the family is now `"Simplified"` with `generatedColliders`: one invisible box per
  template, matching its main piece in
  [PrimitiveWorldAssetFactory](../../src/server/Modules/PrimitiveWorldAssetFactory.luau).
  [WorldDecorationPublisher](../../src/server/Modules/WorldDecorationPublisher.luau) adds the box
  (`GeneratedDecorCollider`, CanCollide and CanQuery, not CanTouch) to each placed copy, like
  `ImportedRockPublisher`'s rock proxies. The persistent templates in
  `ServerStorage.Assets.MapDecor.Debris` stay visual-only (`CollisionClass = "None"`, empty
  `Collision`; `DecorCatalog.GetTemplateCollisionClass`), so no reinstall is needed. The publisher
  picks its path from the template's class, not the family's: a visual-only template never reaches
  the authored-collider check. The first version did, and failed Studio generation on the Beam
  copy (`Cave_DrillExcavation:Cluster:IndustrialDebris_01 ... requires exactly one simple
  collider`, coordinator, 2026-11-23); fixed the same day. The part budget with the generated box
  is checked in `MapGenerationTests`, not at startup.
- **Boxes (template frame, before scale):** Panel 5 x 0.6 x 3.5, Hull 7 x 0.6 x 4, Crate
  4.2 x 3.4 x 4.2, Light 3.4 x 1.6 x 2, Track 3 x 0.8 x 7. Walk-through on purpose: Tube and Cable
  (they render as 1.1-stud pucks: a Cylinder's diameter is its smaller Y/Z size) and Beam (the
  support arch on the chamber's centre line; one box would close the walkway, and two post boxes
  would exceed the 5-part template budget).
- **Cutoffs** (`DecorCatalog.PLACEMENT`): `TINY_PROP_MAX_AXIS_STUDS = 3` (moved from the publisher)
  and `MINIMUM_COLLIDER_EXPOSED_HEIGHT_STUDS = 0.5`. A placed copy's `CollisionClass` attribute
  now says `None` when it got no box.
- **Authored POIs** (Blender `markers.json`, installed in Studio; not changed): an offline check of
  each GLB against its boxes found the hulls covered. Gaps at walking height on
  `CrashedCargoLander`: the beacon pole at (24, -4) (1 x 1 x 4.2, no collider), the comms lattice
  mast at (-24, 4) (13 tall, only the 0.8-stud `CommsMastBase`), the floodlight pole at (-8, 20)
  (6.5 tall, only `FloodBase`), the fuel tank's end caps (about 1 stud past `FuelTank` at each end)
  and both engine nozzles (about 1.5 studs aft of `EnginePodP`/`EnginePodS`). `RoverConvoyWreck` and
  `CrashedProbe` showed only thin trim. Fixing these means `build.py`, re-export, upload and
  reinstall ([poi-v4](../assets/poi-v4.md)). Coordinates are Blender (front -Y).
- **Tests:** `MapGenerationTests` gained a publish probe (one copy per template; Studio only, not
  run). Offline: `CrashedProbeTests`, `ExplorationSitesTests`, `POIExpansionTests` pass; manifest
  sweep below. (verify) Walk the drill chamber in Studio and on a phone; why testers walk through
  the cargo lander's covered hull is unconfirmed (collider/mesh alignment after install).

## Flat part ground (2026-11-25)

The run map is now flat parts, not Terrain, when `MapGenerationConfig.GROUND_MODE` is
`"FlatParts"` (the shipped value). Spec: [flat-ground](../specs/flat-ground.md), approved with all
recommended options (human, chat, 2026-11-25). Builder: [FlatGroundWriter](FlatGroundWriter.md).
**Rollback:** set `GROUND_MODE = "Terrain"`; the Terrain path is unchanged.

- **Sampler.** `TerrainHeightmap.new` returns a flat sampler in flat mode (height 32, up normal,
  one material inside the level-5 boundary; the edge ring's slope just outside; nil past 1600).
  The manifest builder and validator therefore build and check a flat world, and every placer
  that trusts `GetSurfaceHeight` / `GetSurfaceNormal` lands on the plates. The digest and
  `GENERATION_VERSION` change: flat ground adds `FLAT_GROUND_VERSION_OFFSET` (10), so 27 is
  generation 17 on flat ground. Source: [TerrainHeightmap](../../src/server/Modules/TerrainHeightmap.luau),
  [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau).
- **Init.** `initializeAttempt` reads the ground mode once (`TerrainHeightmap.BeginGroundModeSession`,
  ended after the attempt) and keeps it for `Start`, cave carving and the clear-path test, so a test
  override set partway can't switch modes (review fix, 2026-11-26). `FlatGroundWriter.Clear` runs
  before the protected-children snapshot. At the
  `FlatGround` stage (was `PlayableTerrain`) the palette is still applied (its base-material
  overrides style parts too) and the owned Terrain region is cleared once (a place with saved
  Terrain can't double up); then `FlatGroundWriter.Build` makes the whole ground, caves included,
  and a `Flat ground parts=...` line is printed. A failed attempt clears the ground with the rest.
  `CaveCarving` and the outer-band and remaining Terrain writes in `Start` are skipped; levels
  still become ready in order. Source: `initializeAttempt`, `prepareLevelContent` and `Start` in
  [MapGenerationSystem](../../src/server/Systems/MapGenerationSystem.luau).
- **Clear walking paths.** Flat mode passes `skipSurfacePlacement` to
  [WorldDecorationPublisher](../../src/server/Modules/WorldDecorationPublisher.luau) and
  [ImportedRockPublisher](../../src/server/Modules/ImportedRockPublisher.luau): surface decor and
  rocks inside the level-1 physical shield radius + 24 studs, or within half a raid route's width
  + 6 studs of it, are left out (`ClearPathSkippedCount` on the rock folder). Chamber props stay.
  The Landmark tag from the fog change is kept.
- **Ground checks** now go through [GroundQuery](../../src/shared/Modules/GroundQuery.luau), at
  every "Yes" row of the spec's table:

| Row | Change |
|---|---|
| Raid markers | `POIRuntimePublisher` `AlignRaidMarkers` includes the ground folder, so it no longer errors |
| Meteor showers | `MeteorShowerSystem` sets `terrain = GroundQuery.IsGround(...)`; `MeteorShowerRules` "NotTerrain" unchanged, field documented as "ground" |
| Signal beacon | attacker spawns accept a ground hit; the clearance box skips the ground |
| Client visuals | ground mist (`AmbienceFXController`), boundary line (`RevealBoundarySurface`), first-contact silhouette, intro crew (`RunIntroCrew`) and `RunIntroSystem` camera rays include the ground |
| Buried checks | `OpeningCoalSystem` buried check and `WorldItemSystem` footprint (sinking) rays include the ground |
| Box checks | `WorldItemSystem` (drop and drag), `OreSpawner`, `RaidArrival`, `SignalBeaconSystem`, `RunOpeningSystem` (spawn and lost-item probe), `StudioDebugHook` and `GrinderSystem` (drag assist, added 2026-11-26) skip the ground. `CampConstructionSystem` needed nothing (it includes only construction colliders) |
| Site rocks | `OreSpawner` site rays and site box checks skip the ground as they skipped Terrain; a surface rock's fit samples every ground part, not just the plate its ray hit |
| Caves | part shells (C3(a)); `OreSpawner`'s chamber snap rays hit the shell walls and floor, and its box check skips the shell |
| Fog | `FogOfWarController.sampleGroundY` includes the ground |
| Pathfinding | no change: `EnemySystem` uses no `Costs` or materials |

- **Offline manifest sweep** (`manifest-sweep.mjs --ground flat`, engine doubles and a different
  RNG, so not the worlds Studio builds; 2026-11-25): seeds 1-30 at party sizes 1 and 6, 50 of 60
  builds pass. Seeds 5, 27 and 28 also fail in Terrain mode (the 2026-11-18 sweep above); seeds 10
  and 29 fail only on flat ground (`BONUS_SHORTFALL: Iron bonus yield 35 is below 39`; both pass
  in Terrain mode at party size 1). Of the eight `RECOVERY.FALLBACK_SEEDS`, 528065038 (Iron bonus
  38 below 39) and 2147483629 (level-1 bonus deposits 3 below 4) fail on flat ground at both party
  sizes and pass in Terrain mode; the other six pass. Cause (review, 2026-11-26): the flat sampler
  changes how many random draws `WorldManifestBuilderV3`'s rejection loops take, so a seed builds a
  different world.
- **Fallback pool (2026-11-26).** 528065038 and 2147483629 were replaced by 14 and 11, which pass in
  both modes at party sizes 1 and 6; the other six were rechecked in both modes (offline sweep, 16
  builds per mode, all pass). New runner
  [run-fallback-seed-tests.mjs](../../tools/world-generation/run-fallback-seed-tests.mjs) builds
  every `FALLBACK_SEEDS` seed at party sizes 1 and 6 in the shipping `GROUND_MODE` (or
  `--ground flat|terrain`) and fails if any build fails. It is a tools runner, not a rules test,
  because the sweep needs real vector math and takes a few minutes. Offline worlds differ from
  Studio's, so a Studio check of the new seeds is still worth doing **(verify)**.
- **Tests:** [FlatGroundRulesTests](../../src/server/Tests/FlatGroundRulesTests.luau) and
  [GroundQueryTests](../../src/server/Tests/GroundQueryTests.luau) (default rules runner);
  `MapGenerationTests` pins Terrain for its seed sweep and adds flat checks; the Terrain relief,
  parity, camp-material and chamber tests pin Terrain; the recovery harness has flat scenarios.
  (verify) None of the Studio tests has run.

## Known issues

- Settings step 9: client [POILODController](../../src/client/Controllers/POILODController.luau)
  passes a 120-stud near threshold while Performance Mode is on, instead of
  the normal 180. [POILODRules](../../src/shared/Modules/POILODRules.luau)
  retains the far threshold/hysteresis, and the controller retains
  missing-variant fallback, reveal and collision behavior. The server
  generator is unchanged. See [HUD settings](HUDController.md#settings-applied-step-9).

- (verify) Current-source timings, seed recovery and mobile visual acceptance require fresh Studio/runtime evidence; this note records code inspection only. Older [QA results](../WorldGenerationQA.md) identify their own generation versions.
- (verify) Exercise a content-publisher failure after playable startup and confirm joining players observe the intended playable-area fallback; the failure path exists in [Start](../../src/server/Systems/MapGenerationSystem.luau), but was not run for this note.
- **Studio check (2026-11-23, game dev place):** world generation completed with no publisher error
  (an earlier draft that made the template carry the collider crashed outer-world generation and was
  fixed before commit); 4 of the drill chamber's 8 IndustrialDebris copies got a collider, the rest
  being Beam, Tube, Cable or small pieces. A ray probe of `CrashedCargoLander_02` at 1, 3 and 5 studs
  above the ground from 36 directions found no point where the visible hull sits more than 1.5 studs
  in front of a collider (76 hits), so the run's ship hull is solid at walking height; only the thin
  poles and nozzles listed above remain walk-through. Quick review: no certain bugs.
