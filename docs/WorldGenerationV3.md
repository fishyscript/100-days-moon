# World Generation V3

This document is the architectural handoff for the V3 lunar world. The
implementation is deterministic, server-authored, and split into a pure
manifest phase followed by staged Terrain and content publication. Detailed
POI authoring contracts remain in [MAP_GENERATION.md](MAP_GENERATION.md),
resource guarantees are in [ResourceProgression.md](ResourceProgression.md),
and replacement-ready asset specifications are in
[WorldAssetManifest.md](WorldAssetManifest.md).

## Architecture

`MapGenerationSystem` owns orchestration. Its pure inputs are the normalized
world seed, camp center, six authored raid directions, party size, configuration
catalogs, and validated POI metadata. `MapManifestBuilder` selects the V3
builder and returns one deeply frozen `WorldManifest` before Terrain is
mutated.

Production art is persistent and authored in the Game place:
`ServerStorage.Assets.POIs` contains POI variants, while
`ServerStorage.Assets.MapDecor.Debris` contains eight IndustrialDebris Models
and `ServerStorage.Assets.Rocks` contains the imported natural-rock library.
The dedicated registries validate those active libraries before Terrain
mutation. Runtime publishers clone them and never alter their source. On
2026-08-13, a strict allowlisted Edit-mode cleanup removed the 21 retired
primitive natural Models after their references were audited. The required
`MapDecor.Rocks` and `MapDecor.Landmarks` shells remain empty. This is confirmed
live Edit state, not yet a claim that the place was saved or published.
`PrimitiveWorldAssetFactory` is
retained only behind the explicit Studio Edit-mode `WorldAssetTemplateInstaller`
for POIs and IndustrialDebris; it is not a
runtime fallback.

The manifest contains:

- five named reveal regions and twelve angular sectors;
- six curved, sampled raid routes;
- twelve required major landmarks and the configured medium formations;
- exact formation, resource, decoration, and POI sockets, or a digest-marked
  surface-decor omission where the narrow resource-occlusion contract permits;
- sixteen POIs across eight types, retaining the ten existing astronaut rescues;
- up to fifty finite biome outcrops with shared intact/exposed/spent ground anchors;
- guaranteed, fuel-reserve, and bonus resource deposits;
- deterministic decoration clusters and placements with digest-covered exact
  rock category, assembly type, and assembly role;
- the drill-site and Crimson chamber carve plans; and
- metadata, subsystem seeds, resource demand, and a canonical digest.

The primary module boundaries are:

| Module | Responsibility |
|---|---|
| `WorldManifestBuilderV3` | Builds all deterministic geography and gameplay placement data without writing instances or Terrain. |
| `MapGenerationValidator` | Rejects incomplete, unsafe, over-budget, non-walkable, or economically invalid manifests before mutation. |
| `TerrainHeightmap` | Pure layered surface sampler for base geology, formations, pads, and route grading. |
| `ShieldBoundaryTerrain` | Builds and samples deterministic irregular reveal-boundary highlands, arc breaks, and flat-cored passes. |
| `TerrainWriter` | Creates a prioritized chunk plan, clears only the owned box, and writes selected stages. |
| `ResourceAllocator` | Converts current recipes and generator demand into stable exact deposits for party sizes one through six. |
| `POIAssetRegistry` / `DecorAssetRegistry` | Fail-closed validation and stable lookup of persistent authored world templates. |
| `RockAssetRegistry` | Recursively validates and stably sorts the six imported Model/MeshPart categories without cloning the complete library. |
| `ImportedRockPublisher` | Resolves a source only inside each placement's exact manifest category, tints, grounds, spatially validates, records deterministic rejection details, and transactionally publishes the imported rocks used by a ready level. |
| `POIRuntimePublisher` | Transactionally publishes POIs and gameplay sockets, then enables each POI with its reveal band. |
| `OutcropManifestBuilder` / `OutcropManifestValidator` | Fit and validate seeded buried supplies against the final surface; reserve resource clearance for the maximum party size. |
| `OutcropSystem` | Publish each band through the readiness barrier; validate mining access and release finite rewards transactionally. |
| `POILODController` | Select near/intermediate/far expedition visuals, with reveal gating and streaming cleanup; never modifies collision. |
| `SubsurfaceCarver` | Purely preflights and then applies the two bounded, level-gated chamber plans. |
| `WorldDecorationPublisher` | Publishes the active IndustrialDebris prefab clusters after supporting Terrain is ready. |
| `WorldDiagnosticsPublisher` | Publishes bounded, non-colliding Studio overlays for world-design inspection. |

Existing gameplay systems register synchronous per-level publishers during
`Init()`. This keeps resource nodes, encounters, loot, rescues, consumables,
meteorites, and decor behind one readiness authority instead of independent
distance checks.

## Generation order

`MapGenerationSystem.Init()` reaches the playable gate:

1. Validate configuration and resolve the camp and raid directions.
2. Normalize and publish the world seed.
3. Strictly load and validate persistent POIs and IndustrialDebris, then scan
   the imported-rock categories under `ServerStorage.Assets`. Invalid rock
   sources are warned and skipped deterministically; no primitive fallback is
   synthesized.
4. Build and freeze the complete manifest for the authoritative party size.
5. Validate manifest structure, base/final samplers, routes, resources, decor,
   POIs, and every cave operation.
6. Prepare rollback-safe camp and POI transactions.
7. Clear only the owned Terrain box and write the prioritized playable chunks.
8. Ground camp, commit runtime markers, and invoke the validated cave stage for
   Levels 1 and 2.
9. Finalize the rollback-safe transactions and finish `Init()` while the world
   remains `WritingPlayableArea`; registered gameplay publishers and decor do
   not run until `Start()`.

After all systems have completed `Init()`, `MapGenerationSystem.Start()`:

1. Invokes registered publishers, creates early decor, marks Levels 1 and 2
   ready, and publishes the honest `Playable` gate and timing.
2. Allows `RunState` to become active, then writes Levels 3, 4, and 5 in order.
3. For each level, writes Terrain, carves its chamber if applicable, publishes
   gameplay content and decor, exposes its POIs, then marks the level ready.
4. Writes the backing band and publishes full `Ready`.

The state sequence is `Initializing -> ManifestReady -> WritingPlayableArea ->
Playable -> WritingOuterWorld -> Ready`. Any stage can enter `Failed`.

### Startup seed recovery

Before dependent systems initialize, a failed seed-dependent startup attempt
rolls back its camp transforms, POI transaction, owned runtime, Terrain, and
material palette. It then tries up to three distinct fallback seeds from
`GameConfig.MAP_GENERATION.RECOVERY.FALLBACK_SEEDS`: `104729`, `8675309`,
`31415926`, `151091449`, `528065038`, `16180339`, `2147483629`, and `2`.
The original seed gets the first attempt. The server normalizes and deduplicates
the fallback pool, excludes the original seed, and shuffles a private copy with
fresh server randomness independent of the failed seed. Repeated failures of the
same original seed therefore do not force the same fallback order.
`MAX_FALLBACK_ATTEMPTS = 3` keeps startup bounded to four total attempts even as
the pool grows. Every attempt runs the same safety and resource validations.

Invalid shared configuration, assets, party routing, or authored camp structure
remain terminal errors. Cleanup errors and errors after transaction finalization
also stop retries. Recovery applies to `Init()` only: an active world's seed is
never replaced, and outer-world failures still retain the already playable area.
This does not guarantee recovery from engine hangs or failures in later systems.

`WorldRequestedSeed`, `WorldSeed`, `WorldGenerationAttempt`,
`WorldGenerationFallbackUsed`, and `WorldGenerationLastFailureStage` expose the
selected outcome. The server generation report includes immutable per-attempt
seed, stage, elapsed time, outcome, and traceback snapshots. Only terminal
exhaustion/failure publishes `Failed`; an intermediate failed attempt does not
release the existing readiness barrier. The loading screen allows up to 120
seconds from readiness polling start while initial generation/recovery is pending,
including when the first attempt fails after the ordinary loading timeout. Its
timeout warning includes the world state, seed, attempt, and last failure stage.

Run `node tools/world-generation/run-recovery-tests.mjs` for injected startup,
rollback, exhaustion, and loading-deadline regressions against the real source
with engine dependencies doubled. Set `LUAU_BIN` if the standalone Luau CLI is
not at the runner's default local path. On 2026-10-04, native Edit-mode preflight
passed all eight fallback seeds for parties of 1 and 6 against the authored Game
topology and generation-12 configuration: manifest, sampler, and imported-rock
budgets passed. These checks do not exercise Terrain writes or the new retry
lifecycle in Play. Rojo sync and a full Game Play test remain required before
publication.

## Formation and traversal system

The base surface combines independently seeded regional, broad, and detail
noise. V3 composes crater, basin, ridge/escarpment, rille/fracture, ejecta,
central-uplift, broken-rim, and anomaly profiles over that surface. Major
landmarks establish the skyline; medium formations create local traversal and
resource habitats; clustered imported assets add foreground scale and explicit
category-owned collision without changing the deterministic Terrain heightfield.

Formation materials follow circular or tapered elliptical profile footprints,
with a seeded transition band around their edges. This avoids rectangular
material patches without adding another runtime object or changing placement
RNG streams. Because material-profile math is part of the reproducibility
contract, that update advanced the V3 pipeline's generation version to `4`.
The shield-ridge/pass and imported-rock overhaul advanced the contract to `5`
with asset set `3`; resource-aware decor recovery advanced it to `6`; and the
placement-resilience rules described below advance the current contract to `7`.

One seeded highland band follows each existing reveal radius. Low-frequency
angular variation makes the crest drift rather than form a perfect circle;
separate streams cut broad broken-arc sectors and three to five flat-cored
passes per level. The Level 1-5 bands use crest insets
`24/36/36/36/48`, widths `80/112/128/176/256`, heights
`4.5/6.25/7/9.5/14`, and radius variation `4/7/10/14/18` studs. Pass widths are
`64/96/128/176/256`. Boundary weight at or above `0.42` selects Slate. The
height contribution precedes formation profiles and route/POI grading. It masks
and guides the functional barrier; shield/fog collision and server reveal
readiness remain authoritative and are not replaced by climbable terrain.

Level 1 uses a 56-stud stable camp reserve and 28-stud blend, leaving meaningful
terrain inside its 128-stud radius. POIs use local oriented footprint grading
with a 10-stud blend. Placement deliberately reserves a fallback-only transform
for each required host Major; it does not try an authored formation socket
first. A two-stage search applies exact host, footprint, band, route, spacing,
and physical-decor geometry first. The 192-candidate cap counts geometry-safe
candidates entering the cheap/full terrain prefilter, which checks raw root,
foundation, and content-socket safety without the full apron sweep. A survivor
must retain the host's pre-resource decor witness before final candidate safety
walks the rotated footprint, its 10-stud apron, and cardinal slope-stencil inputs
on TerrainWriter's exact half-voxel-centered four-stud lattice. A non-finite or
over-limit provisional padded slope rejects acceptance. A decor-hostile
transform advances through the same ordered search instead of discarding the
Major; the candidate pool, prefilter-entry cap, and RNG order do not change.
Later Major and Medium candidates must preserve every prior reservation
against provisional padded Terrain. Normal formation sockets are populated once
after geology is complete, then each reservation is revalidated and materialized
as one matching stable `:Fallback` socket without replanning. The caller
independently reasserts the accepted hosted-POI witness as a fail-closed
invariant. Final manifest validation independently repeats the exact
Terrain-writer-lattice apron slope sweep against the completed final sampler.

Formation placement protects the camp, POI foundations, and the complete raid
corridor including its grading shoulder. Every overlapping Major or Medium is
checked on a provisional geology-only sampler at four-stud spacing. One lattice
is world-center anchored and the other matches TerrainWriter's global
half-voxel cell-center phase. Circular profile radii, oriented grids, and the
extra rille/trench/fracture shoulders are also probed. The candidate is rejected
if any overlap sample is non-finite or exceeds 34 degrees: the 35-degree global
cap minus the one-degree composition guard.

The configured 8/8/8/7/6 Medium counts are hard quotas. Level 1's required
`ShallowCrater` and `LowRidge` teaching slots first use 128 seeded attempts. If
those all fail, each slot exhaustively scans a deterministic configured lattice
of five radial steps, 72 angles, two profile variants, and eight yaw steps. The
lattice uses the same route, composition, POI, reservation, overlap, slope, and
decor-witness gates and tags an accepted candidate
`LevelOneDeterministicFallback`. A non-required weighted slot that exhausts 96
attempts for its chosen archetype tries the other positive-weight archetypes in deterministic
derived-rank order, each on its own
stream and with the same placement gates. Required slots are never substituted,
and exhaustion of every allowed alternative fails generation. Rille/trench
Majors likewise keep all 192 normal attempts; only total normal exhaustion
enables an independently namespaced 16-stratum yaw retry over the same sampled
centers and profiles. Those retries pass the identical route, composition, POI,
and decor gates and are tagged `RouteYawFallback`.

`MajorRille` samples an 80-180 stud profile width. This archetype-local envelope
keeps its hosted drill site, protected sockets, and full imported-rock visual
footprints on one coherent fracture without widening every rille or trench.

Every proposed Major and Medium also needs at least one safe decor
anchor before resource recovery or allocation. The witness uses the same normal
and perimeter/Halton fallback anchor visitor against provisional formations,
routes, reserved POIs, and padded Terrain. This rejects formations whose decor
domain is already blanketed rather than deferring the failure to final cluster
construction.

Each of the six authored raid directions becomes a seven-point curved route.
The route follows the raw surface, clamps its target grade, and blends the route
target over 24 studs rather than flattening a straight spoke. Formation deltas
recover independently over 80 studs. Route segments are cached in stable
ID-sorted groups and a chunk-sized spatial index; hot height samples use scalar
accumulators and create no per-sample route collections. Where supports overlap,
each group contributes its strongest segment target and the group targets are
weight-averaged independent of manifest order. Validation samples the center
and both route edges against the configured traversal cap.

Physical decor normally derives anchors from formation sockets. If all 64
normal anchor attempts for a family produce no safe placement, a separate
deterministic fallback probes 64 formation-perimeter positions and then 64
base-2/base-3 Halton interior positions at a 0.96 influence inset. The same
slope, band, route, camp, POI, resource, and spacing checks still apply.

Natural surface rocks are not an unstructured scatter. Every placement carries
digest-covered `rockCategory`, `assemblyType`, and `assemblyRole` fields, and
the builder consumes an explicit deterministic category/role recipe. Required
prefixes are `CraterEjecta = Loose_Medium + Loose_Small x3`, `RidgeFeature =
Formation_Medium + Loose_Medium + Loose_Small`, `LocalOutcrop = Formation_Low +
Loose_Medium + Loose_Small x2`, and `BoulderField = Loose_Medium x2 +
Loose_Small x4`. Crater ejecta faces outward with no more than `+/-8` degrees of
deterministic yaw jitter.

At most one selected major crater/ridge cluster with at least three placements
becomes `SightlineFormation`. Its required core, when selected, is one `Formation_Tall`
`Landmark`, one `Formation_Medium` `SightlineShoulder`, and one
`SightlineCoreFoot` that retains its already-safe `Formation_Low` or
`Loose_Medium` category. The publisher consumes every exact manifest category
without substitution. Required cores publish first and use the configured
`0.25` controlled same-cluster visual-radius separation. Neighboring required
loose-rock cores may use `0.15`; optional pieces and all cross-cluster pairs
involving formation or Tall rocks retain ordinary overlap rejection. Tall is absent from
generic recipes, and promotion revalidates its root against the conservative
38-stud envelope.

Historical generation-5 evidence passed the representative `7/7` and focused
`6/6` lanes. Live seed `104729` reached `Ready` at digest `08a4fcd0` with 45
formations, 126 deposits, 47 clusters, 158 rocks, one Tall landmark, and all
five assemblies. Missing-category, surface, and visual-envelope rejections were
zero; overlap rejections were seven. `Playable` took 13.03 seconds, triggering
the over-10-second warning, and total time to `Ready` was 18.26 seconds. This
does not replace pending human rendered visual approval.

Final resource-aware search normally leaves every formation with a local
surface cluster. Because that is optional visual content, any formation,
including a POI or cave host, may instead carry a digest-covered
`surfaceDecorOmission` reason: `ResourceClearanceOccluded`,
`PlacementConstraints`, or `SelectionConstraints`. After a resource-aware search
fails, each complete resource-blind fallback contributes its required semantic
prefix. A prefix clear of every protected resource is recovered as a real
cluster; a resource-clearance omission stores its blocked prefix in
`witnessPlacements` and the first exact blocking resource `sourceSocketId` in
`witnessBlockerSourceSocketId`. Placement- and selection-constraint omissions do
not invent a resource witness. Every omitted formation emits no surface cluster
and no decoration sockets. Resource selection, demand, yields, positions, and
mining rewards are unchanged by this visual compatibility path.

The active visual-quality targets are exactly seven omissions and `0.16` of all
formations. A structurally valid omission above either target is reported but
does not abort the expedition.

Required formation coverage may also exceed a per-family target and the global
900-part quality target. The builder chooses the minimum safe required prefix
and may use the hard reserve up to 1,110 surface parts, preserving the configured
90-part `IndustrialDebris` allowance inside the 1,200-part combined ceiling.
Ordinary density fill stops at the quality targets, and the validator reports
both family and global target status. Hard-ceiling and placement-safety failures
still abort generation.

Manifest validation reconstructs the deterministic maximum-party resource
allocation plus protected targeted resource sockets, resolves the recorded
blocker, and requires the witness root to lie inside the formation's configured
decor-anchor domain: its fallback domain or an authored edge-socket band. The
shared asset-position tolerance is `0.01` stud and must remain below `0.1` stud.
The blocker may intersect any certified placement and is checked with that
ordinal's exact influence radius. Another surface cluster in the same witness
family or reveal level is not required. Validation reports the 690-900 density
range, family budgets, expected Terrain-stamp families, all four generic rock
assemblies, one Tall Sightline, and surface decoration in every reveal level as
warning-only quality targets. Emitted cluster geometry, exact categories and
recipes, resources, POIs, routes, slope/spacing checks, family maximum placement
counts, and a maximum of one Sightline remain fatal. Every emitted rock still
reserves its full configured imported pivot-to-visible envelope, including
categories whose collision class is `None`; the omission path never shrinks a
clearance radius.

Before any Terrain mutation, `ImportedRockPublisher.PreflightBudget` resolves
the exact deterministic source for every surface rock, counts every authored
BasePart plus the generated simplified collision proxy, and enforces the
per-placement family budget. More than 420 imported instances or 1,110 exact
imported published parts fails before Terrain changes. The 1,110 ceiling leaves
90 parts for `IndustrialDebris` inside the 1,200-part combined hard ceiling.

Physical decor keeps the 14-stud POI clearance baseline plus its influence
radius. Terrain stamps instead clear their full influence disk from every
height sample used by the rotated POI apron's four-stud slope stencil. Both
candidate selection and independent final manifest validation enforce this
distinction.

## Determinism and seed streams

The manifest publishes stable top-level streams for regional, broad, and detail
Terrain; formations; raid routes; resources; decor; caves; and POIs. Narrower
operations derive namespaced streams such as `Formation:Major:<id>`,
`Formation:Major:<id>:RouteYawFallback`,
`Formation:Medium:L<level>:<ordinal>`, `ResourceAllocator:Guaranteed`, and
`WorldDecor:<family>:<formation>`.

Changing one decoration density therefore does not move a POI, guaranteed
deposit, route, or unrelated formation. Stable IDs and namespace strings are a
versioned compatibility contract. The digest domain is, in order, the literal
`WorldManifest`, normalized world seed, generation version, party size,
party-size tier, and the canonical gameplay-relevant manifest payload. It
intentionally does not hash final mesh vertices or texture pixels.

Shield radius noise, arc breaks, and passes use independent level-namespaced
streams. Imported-rock planning has a separate deterministic seam: each exact
category is chosen in the manifest's `RockAssemblyCategory` stream and is then
covered by the digest. The registry recursively finds valid Models/MeshParts and
sorts them by source name and full path, while the publisher processes clusters
in stable order and resolves a source only inside the requested category.
Source, scale, yaw/tilt, burial, and brightness use
`<worldSeed>:<clusterId>:<placementIndex>`. Explorer child reorder therefore
does not change selection. A manifest digest, imported-source signature, and
rejection-record schema control idempotent per-level reuse; a changed source
library republishes rather than silently reusing stale runtime clones.

Resource planning preserves the shared maximum-party Material geography and
takes stable lower-party prefixes. Guaranteed material and fuel-reserve
deposits are allocated before Bonus discoveries. The ordinary single-pass
allocator validates party sizes one through six without reassigning occupied
socket roles; any unsatisfied demand, protected Bonus floor, fuel
reserve, geography, or class/yield contract remains a loud failure.

## Progressive readiness

`Playable` means the central startup area has Terrain and committed runtime
content. `Ready` means all five reveal levels and the backing band are complete.
Each reveal level has its own Boolean and timestamp attributes, and code uses
`IsLevelReady`, `GetLevelReadiness`, `OnLevelReady`, or `WaitForLevelReady`.

`MapRevealSystem` queues a requested reveal until the matching band is ready.
`ShieldGenerator` also checks readiness before applying an upgrade. This double
gate prevents a generator level, encounter, resource, or visual from exposing
unfinished Terrain.

## Localized chambers

V3 remains a 2.5D heightfield world. It does not attempt a global cave network.
Only two authored gameplay chambers are carved:

- the Level 3 drill-site excavation, connected to `Entrance_01`; and
- the Level 5 Crimson anomaly chamber, also connected to its authored entrance.

The drill chamber embeds two reachable wall sockets and publishes deterministic
Standard Bismuth and Veridite bonus deposits after carving; their surface
guarantees remain intact. Its localized `IndustrialDebris` cluster contains six
floor props plus two support frames. The Crimson chamber moves the allocated
guaranteed anomaly-primary Crimsonite onto a floor focal socket while retaining
an independent outer-fracture surface backup. Chamber resources carry explicit
Y, mount normal, standing position, cave, and source-socket provenance rather
than being projected back onto the exterior heightfield.

Every rotated carve operation is preflighted before any Terrain mutation for
owned-region bounds, reveal-band bounds, Baseplate clearance, roof thickness,
route clearance, POI rules, operation limits, and host-entrance connectivity.
The same validator is reused immediately before the idempotent runtime carve.

Candidate-time POI geometry and final cave construction share one projection
from the selected entrance and host transform. It contains the chamber center,
resource and standing points, and the drill chamber's exact industrial-debris
layout. Both resource and debris points must remain inside the required
reveal/oxygen domain during POI search and are checked again during cave build;
final chamber decor uses the same debris-layout transform.

## Performance behavior

Terrain uses four-stud voxels and 128-stud chunks. The chunk planner prioritizes
camp, route approaches, early reveal space, later bands, and finally the
64-stud backing band. Each chunk yields after its write. Decoration is planned
against per-family and global primitive-part quality targets plus independent
hard safety ceilings before publication.

`ImportedRockPublisher` measures each post-scale, post-alignment visible
MeshPart envelope from the placement pivot before burial. An envelope beyond
the selected category limit increments `VisualEnvelopeRejectedCount`; accepted
rocks retain that measurement as `RockVisualFootprintRadius`. The independent
`OverlapRejectedCount` instead reports occupied-grid intersections using
`RockFootprintRadius`, the pivot-aware full aligned-clone bounds radius after the
category minimum-separation ratio. Envelope violations and crowded placements
are therefore separate runtime diagnostics.

The publisher never substitutes a category. A missing exact category warns and
skips just like other fail-closed publication rejections. Every skipped attempt
has a stable `L<LL>:<clusterId>:<NNN>` record (zero-padded level and placement
index) whose reason is exactly `MissingCategory`, `MissingSurface`,
`VisualEnvelope`, or `Overlap`.
Completed level folders persist those records in
`RejectedRockPlacementsJson` under `RejectionRecordSchemaVersion = 1`; an
idempotent reuse must match that schema and returns the decoded persisted
records.

Studio warning targets are 10 seconds to `Playable`, 22 seconds to full
`Ready`, and 0.1 seconds for the slowest Terrain chunk. Runtime attributes
record manifest, playable, ready, and slowest-chunk timing. The immutable
runtime report additionally separates validation, height calculation, Terrain
writing, cave carving, POI creation, named resource/rescue/meteorite
publication, decoration, diagnostics, and every reveal level's readiness time.
The manifest report records resource count/yield by type and reveal,
guaranteed/bonus and sector-share metrics, and successful zero failure counts.
Final measured results and machine-specific observations belong in
`docs/WorldGenerationQA.md` once the required live QA is complete, not in
tuning constants.

## Runtime report contract

`MapGenerationSystem.GetGenerationReport()` returns a newly cloned, deeply
frozen runtime snapshot. It includes seed/version/digest/party identity, state,
total/Playable/Ready/chunk timings, the complete stage map, per-level readiness
timestamps, and a detached clone of the exact final sampler-validation report.
`validationCoverage` distinguishes `ManifestOnly`,
`SamplerValidated`, and `NotMeasured`; a successful fail-closed check may report
zero failures, while unmeasured published-node floating/burial counters remain
`nil` rather than pretending to be zero.

For a fresh Server Command Bar require cache, authoritative `Init()` owns
`ServerStorage.MapGenerationRuntimeReport`, a server-only `BindableFunction`.
It accepts no arguments and returns only bounded opaque JSON containing schema
`2` plus the detached snapshot. The public getter validates, decodes, clones,
and freezes that payload. A missing, renamed, unowned, wrong-class,
wrong-schema, oversized, malformed, or wrong-shaped endpoint is not treated as
live authority.

## Historical pre-migration gameplay baseline - 2026-08-10

These source-fresh gates predate the persistent authored-template registry and
are retained as gameplay-generation baseline evidence. The post-migration
registry sweep and final focused schema checks are recorded in
`WorldGenerationQA.md` and `WorldAssetManifest.md`.

- `MapGenerationTests.Run({ seedCount = 100 })` passed 100/100 seeds with
  1,409,206 expectations and 300 builds averaging 2.014 seconds; the maximum was
  3.293 seconds at seed 36 party 1. It recorded 214 sampler validations, 26,257
  resources, 16,453 decor placements, 200 caves, and confirmed cleanup in
  634.08 seconds.
- `ResourceAllocationTests.Run({ seedCount = 100 })` passed 100 seed pairs / 206
  allocations with 26,431 resources, 12,415 geography comparisons, the two
  intended softlock cases, the two radius-boundary cases, and cleanup in
  13.9604 seconds.
- `TerrainHeightmapParityTests.Run()` passed 8,260 canonical fixed/random parity
  checks, 10 dual-blend checks, two route-order checks, and the difficult
  deep/ridge slopes at 33.672650 / 5.191616 degrees. Its 4,225-sample benchmark
  measured 0.021458 seconds indexed versus 0.244293 seconds full scan (11.384x
  for that run, not a constant).
- Scoped StyLua and diff checks passed; both game and lobby Rojo builds passed;
  and the fresh real-definition V3 strict lane had no V3 delta diagnostics. The
  agreed unrelated `GameConfig` RifleAlien and `CentralCampGrounding` CFrame
  diagnostics remain outside this V3 result.
- A fresh canonical seed-104729 Game server reached `Ready` with digest
  `6eaee2e5`: `Playable` 5.759315 seconds, `Ready` 9.101912 seconds, slowest
  chunk 0.052413 seconds, and Level 1-5 readiness at 5.727139 / 5.759288 /
  6.820641 / 7.422667 / 8.583382 seconds. Its schema-2 report identified
  generation 3 / asset set 2, 45 formations (8 major / 37 medium), four POIs,
  two caves, 125 deposits with 283 yield (195 guaranteed / 88 bonus), 51
  clusters / 165 instances, five stamps, and six routes.
- The protected nine-case lane passed on the same pre-migration source in 669.114333
  seconds with no failures: map generation 652.786 seconds, allocation 13.0648,
  parity 1.20624, chamber content 1.98950, schema-2 reporting 0.060531, and each
  of the four foundation/tutorial/reveal cases under 0.004 seconds. Final
  V3/hot/backups cleanup counts were all zero.

### Current generation-7 representative configuration

The configured representative list is `104729`, `151091449`, `528065038`, `8675309`,
`31415926`, `16180339`, `2147483629`, `2`, `10`, `12`, `18`, `23`, `25`, `35`,
`51`, `59`, `66`, and `71`. Seed `528065038` pins the resource-occluded decor
certificate/recovery path and atomic family-budget normalization. Seeds 25 and
51 remain complete difficult-placement sampler representatives; seed 59
explicitly exercises the exhaustion-only route-yaw fallback; and seed 66
exercises deterministic one-hop decor coverage reassignment across atomic
per-family cluster budgets. Seed 71 exercises both the full-crew Iron Bonus
floor under the ordinary single-pass allocator and required decor coverage that
borrows beyond the `RegolithBoulders` family quality target while staying under
the hard reserve and baseline 12-stud POI resource-clearance contract.

Seed `151091449` pins the certified eighth-omission path that remains playable
while reporting a quality-target miss. Seed `12` pins the 128 seeded attempts
and deterministic `5 x 72 x 2 x 8` lattice for the two required Level 1 teaching
formations.

These entries define the current sweep order and pinned regressions; they are
not current Play evidence. Current focused tests passed: seed `151091449` built
digest `1817cda6` with eight omissions, 730 estimated decor parts, 181 imported
instances, and 189 exact published parts; normal seed `12` built digest
`40a470f2` with six omissions, 730 estimated parts, 181 rocks, and 190 exact
parts, while its forced lattice seam built digest `213b2230` with seven
omissions in roughly 26.54 seconds and had matched on a prior deterministic
repeat; seed `71` built digest `10d4d644` with four omissions, 730 estimated
parts, 180 rocks, 184 exact parts, and the expected six-part family-target
overage. The final-source representative sweep passed all 18 entries in 165.69
seconds. Every entry passed `ValidateManifest` and the actual imported-rock
exact-source preflight while retaining all four optional target flags. The exact
final generation-5 100-seed sweep and Game Play measurements remain historical;
authored generation-7 Game Play, rendered traversal, mobile checks, and
published-game validation remain pending in `WorldGenerationQA.md`.

The historical protected lane, client-local Level 1-to-2 reveal cleanup,
numerical lighting-mode checks, compact-phone HUD bounds, the
server-authoritative mining lifecycle through final depletion, and 15
generation-3 Play runs over 14 distinct seeds are complete for that evidence
era. They are not a current generation-7 representative matrix. The new finite
no-respawn policy has static/build coverage and still needs a fresh live
wait-window check. Every historical Play reached `Ready`, and canonical seed
104729 repeated digest
`6eaee2e5`. A separate canonical live audit passed conservative
exposure/contact/query/standing-LOS checks for all 125 published deposits with
zero anomalies. Final iPhone passes proved touch-mode target acquisition,
Mine-button readiness, and the actual `Activated` -> controller -> accepted
server path against a physical node. The successful action was Studio
instance-targeted input while PreferredInput remained Touch, not a
physical-finger claim. Exhausted capture paths blocked final rendered
visual/traversal acceptance. See
[WorldGenerationQA.md](WorldGenerationQA.md) for exact measurements and
limitations.

## Historical protected regression lane

After a fresh canonical Game server reaches `Ready`, the protected sequential
lane contains exactly these nine cases:

1. `MapGenerationTests.Run({ seedCount = 100 })`
2. `ResourceAllocationTests.Run({ seedCount = 100 })`
3. `TerrainHeightmapParityTests.Run()`
4. `ChamberContentTests.Run()`
5. `WorldGenerationReportTests.Run()`
6. `FoundationDataTests.Run()`
7. `FoundationRunRulesTests.Run()`
8. `TutorialFoundationTests.Run()`
9. `GeneratorRevealRulesTests.Run()`

The recorded terminal PASS is historical unchanged-gameplay coverage and
predates generation 5. Current generation-7 acceptance additionally requires
`ShieldBoundaryTerrainTests`, `RockAssetRegistryTests`, and
`ImportedRockPublisherTests`, followed by this lane on the exact final source and
a generation-7 Game Play. Results belong in the dated current-source section of
`WorldGenerationQA.md`.

The asynchronous runner must refuse to replace an existing running
`_G.__WorldgenProtectedTestLane`, execute every later case even if an earlier
case fails, and retain each case's elapsed time plus report or traceback. Poll
the existing job; do not relaunch it. `TerrainHeightmapParityTests` compares the
spatially indexed sampler to its full-scan reference and separately covers the
24/80-stud dual route blend and route-order independence. The complete command
is maintained in [MAP_GENERATION.md](MAP_GENERATION.md).

## Debug tools

Studio-only diagnostics are controlled with `Workspace.GameMap` attributes:

- `WorldDiagnosticsEnabled = true` enables diagnostics;
- `WorldDiagnosticMode` selects bounded overlays such as formations, routes,
  reveal levels, resources, readiness, slope violations, and
  `ShieldBoundaries` band/pass markers. Four placement-review modes are
  `POIExclusionZones`, `RockPlacementBounds`, `RejectedRockPlacements`, and
  `TerrainRegionTypes`; and
- lighting comparison modes are `Normal`, `NeutralTerrain`, `NoAtmosphere`,
  and `NoPostProcessing`.

Diagnostic parts are non-colliding, non-queryable, bounded by configured part
and label caps, and removed or reused on refresh. Production diagnostic
overrides remain disabled. Return lighting to `Normal` after comparison.

`POIExclusionZones` draws the exact yawed footprint plus the conservative
footprint-radius-and-clearance disc. `RockPlacementBounds` measures actual live
Model/MeshPart bounds, not planned proxies. `RejectedRockPlacements` shows the
stable four-reason publisher records with at most 48 markers and a 32-stud
per-marker radius cap. `TerrainRegionTypes` publishes the logical reveal region
and sampled material/palette at the center plus six rings of twelve samples,
for an exact 73-point lattice. These modes share the normal diagnostic
signature, cleanup, and global part/label limits.

## Tuning guide

Keep tuning in the catalogs rather than in builder code:

- `MapGenerationConfig`: reveal radii, Terrain scales, camp/POI blends, routes,
  shield-boundary bands/passes, chambers, chunking, readiness, timing targets,
  and test sweep sizes.
- `RegionCatalog`: identity, unlocks, continuation requirements, hints, and
  formation weights per reveal level.
- `FormationCatalog`: required landmarks, profiles, habitats, sockets,
  overlap policy, placement attempts, and medium counts.
- `ResourceCatalog`: habitat rules, content floors, 70/30 allocation policy,
  party safety multiplier, sector limits, deposit classes, accessibility, and
  deterministic required-level recovery search limits.
- `DecorCatalog`: five assembly recipes and roles, six imported categories and
  conservative visual envelopes, non-Tall family weights, the dedicated Tall
  Sightline rule, tint/scale/burial/collision, slope/spacing rules, placement
  budgets, and VFX/audio hooks.
- `WorldLightingConfig`: final lighting, diagnostic profiles, and ownership
  rules for Lighting effects.

After any geometry or economy tuning, run the pure manifest sweep for party
sizes one and six, the allocator regression suite, full sampler validation on
representative seeds, both Rojo builds, and an actual Game-place Play smoke.
Never lower a validator threshold merely to make a seed pass; change the
generator so the configured contract remains true.

Required-level recovery runs only after POIs are materialized. It publishes a
target-locked, 12-stud-isolated, final-sampler-safe witness for every declared
new or continuing resource at each level, using a habitat owned by that resource
on a guaranteed formation. Isolation is measured against every surviving socket
accepted by the allocator's shared layout filter. Non-conflicting generic
sockets are preserved, decor stamps clear every protected witness, and the
post-decor sampler is checked again. If a fully safe target has no 12-stud
opening, it deterministically takes priority and removes only conflicting
generic sockets; another target is never removed. Crimsonite keeps its
additional anomaly-primary and independent outer-fracture guarantees.


## October 1 expedition integration

Generation version 11 / asset set 8 expands the map to 3,072 studs. Reveal
diameters are 256/512/1,024/1,792/3,072. Research Basin and Relay Escarpment add
two major hosts at level 4; Mass Driver Basin and Containment Crater add two at
level 5. These reuse existing terrain archetypes and each host exactly one new
POI. The excluded stranded excavator is not registered.

All four new near prefabs and their LOD1/LOD2 libraries, fifteen outcrop stages,
and six foods are repository-owned native RBXM assets. Independent collision
and sockets remain active as the client changes visual detail. Near/mid/far
switches use 180/420 studs with 24-stud hysteresis at a 0.25-second interval.
Client visibility requires both world-band readiness and the generator reveal
level. Outcrops use the existing validated mining request, with no new reward
remote. Failed or capacity-blocked reward creation cannot spend a cache.

Verification status is tracked in `assets/models/expedition-runtime/checkpoint-verification.json`.
Native serialization and source/build checks pass. Generation version 11 native
manifest/sampler checks pass for seeds 104729, 151091449 and 9302026; repeating
104729 preserves digest 28fee41f. All have sixteen POIs and two caves, with
46/46/49 safely fitted caches respectively. Native server food/mining smoke
checks and client LOD fixtures pass; 2,208 skirt probes pass on seed 104729.
Historical validation results above apply to their recorded versions, not
automatically to generation version 11. Full combat, touch input, network
streaming stress and device performance remain manual release QA. The measured
13-second Playable / 24-second Ready startup exceeds the existing 10/22-second
warning targets; this change does not claim a startup performance pass.

Outcrop counts are regional targets rather than generation requirements. The
starter search begins at 84 studs; if a safe site cannot be found within the
bounded search, the remaining regional caches are omitted. OutcropSystem records
PlannedCount/PlacedCount and per-level counts on its runtime folder and warns
once per shortfall. Required POIs, caves and resource guarantees remain strict.
ContainmentCrater reuses CollapsedBasin; CrimsonAnomaly remains the sole primary
anomaly host so its existing cave cannot lose its guaranteed Crimsonite deposit.


### October 1 fabricator balance update

Generation version 12 / asset set 8 uses the recipes in
[CRAFTING_BALANCE.md](CRAFTING_BALANCE.md). Recipe costs feed resource demand,
so the version advances even though terrain rules and the nine-ore world roster
are unchanged. The earlier version-11 native seed reports are historical evidence,
not verification of version 12. After reducing the Iron path to 9 units per
player, native full-crew manifests passed for seeds 104729, 151091449, and
9302026, and live Studio Play reached Ready on 104729. See
[crafting balance evidence](crafting-balance-verification-2026-10-01.json).
Multiplayer pacing QA remains; source allocation tests use synthetic sockets
and a substitute RNG.


Related system notes: [MapGenerationSystem](systems/MapGenerationSystem.md), [MapRevealSystem](systems/MapRevealSystem.md), [POIEncounterSystem](systems/POIEncounterSystem.md), [POILootSystem](systems/POILootSystem.md), [OreSpawner](systems/OreSpawner.md), [OutcropSystem](systems/OutcropSystem.md), [RescueSystem](systems/RescueSystem.md), [CarbonMeteoriteSystem](systems/CarbonMeteoriteSystem.md).
