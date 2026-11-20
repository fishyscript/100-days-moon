# World Generation V3 and POI Authoring

This is the handoff contract for the seeded lunar world. The repo owns all
scripts through Rojo. Studio owns approved resource models and any future final
art placed below `ServerStorage.Assets`; never edit script source in Studio.

World Generation V3 is a hybrid generator: one deterministic 2.5D heightfield,
recognizable geological formations, formation-derived gameplay sockets, a
small number of localized Terrain chambers, and clustered imported-rock scenery.
The complete manifest exists before Terrain is changed, while Terrain and
level-gated content become ready in stages.

See [WorldAssetManifest.md](WorldAssetManifest.md) for the current imported-rock
and primitive POI/debris assets, replacement priorities, collision budgets, and
unassigned audio hooks.

## Player-facing world contract

The five generator levels remain the progression structure, but the bands are
not presented as perfect visual rings. Twelve deterministic angular sectors,
overlapping formations, material changes, and clustered props break up each
band. Older materials continue to appear farther from camp.

Generation 8 places exactly three cargo landers at level 2, three drill sites
at level 3, four rover wrecks at level 4, and two Crimson sites at level 5.
Each type uses both existing major landmarks in its reveal band. The rille
hosts drill sites 1 and 3; only site 1 has a cave. A separate
seeded namespace selects two rescue sites per non-Crimson type: two astronauts
per selected cargo/drill site and one per selected rover site. The other six
sites have no astronauts. Each non-Crimson site retains its food and encounter
profile, yielding ten food markers; rescue rewards and day bonuses are unchanged.
Only `AbandonedDrillSite_01` and `CrimsonImpactAnomaly_01` host the two existing
caves. Repeated sites do not reserve chamber space or acquire cave dressing.

While placing formations, POI reservation rechecks use the changed formation's
bounded influence to revisit only affected foundations and sockets. Every prior
POI pad remains in the sampler input. A final full reservation pass and the
manifest/sampler validators still check all sites before Terrain mutation.

| Generator level | Reveal radius | Region identity | Newly reliable resources | Required world beat |
|---:|---:|---|---|---|
| 1 | 128 | Landing Basin | Coal, Iron | A shallow crater and low ridge are guaranteed near camp. |
| 2 | 256 | Ejecta Fields | Silver, Rosalite | Fresh-impact crater, ejecta fan, and crashed cargo lander. |
| 3 | 400 | Fracture Belt | Bismuth, Veridite | Long rille, broken basalt escarpment, drill site, and excavation chamber. |
| 4 | 640 | Shattered Highlands | Gold, Lunacite | Central-peak crater, highland arc, and rover convoy wreck. |
| 5 | 1,024 | Deep Frontier / Crimson Anomaly | Crimsonite | Outer anomaly, collapsed basin, anomaly POI, and open chamber. |

The intended exploration language is geological: crater rims and basalt
ridges suggest Iron, pale fresh impacts suggest Silver and Rosalite, rilles and
excavations suggest Bismuth and Veridite, highland uplifts and deep shadow
suggest Gold and Lunacite, and altered outer-impact terrain suggests
Crimsonite.

V3 explicitly overrides the intermediate reveal diameters to 512, 800, and
1,280 studs (Levels 2-4). The resulting 128/256/400/640/1,024-stud radii give
large physical POIs and major formations enough room to remain behind the
correct fog boundary while clearing all six raid corridors. Level 5 remains a
2,048-stud playable diameter.

## Startup and progressive readiness

`MapGenerationSystem` has `Priority = 15`. Bootstrap completes every system's
`Init()` before any system's `Start()`, so manifest consumers can register their
level-content publisher during `Init()` and receive band-ready callbacks during
`Start()`.

### `Init()` - reach a playable world

1. Validate V3 config and resolve the authored camp, map center, and six raid
   direction markers.
2. Choose and publish the run seed.
3. Strictly load the persistent authored POI and IndustrialDebris templates and
   scan the imported-rock categories under `ServerStorage.Assets`.
4. Validate every POI variant, configured content socket, and all eight
   IndustrialDebris templates before Terrain mutation. `RockAssetRegistry`
   deterministically sorts valid Model/MeshPart sources, warns and skips
   missing, empty, duplicate, or invalid rock sources, and never synthesizes
   fallback geology.
5. Build the complete immutable manifest for the current party size.
6. Publish `ManifestReady`, then validate the manifest, base sampler, final
   sampler, POI slopes, resource surfaces, decoration surfaces, cave metadata,
   and raid corridors before Terrain mutation.
7. Prepare the rollback-safe camp and POI transactions.
8. Clear only the generator-owned Terrain region and write the 272-stud
   playable radius in prioritized 128-stud chunks.
9. Ground the central camp, commit all POI/gameplay markers, and align the six
   authored raid markers. Outer POI visuals and collision remain disabled.
10. Invoke the validated cave stage for Levels 1 and 2, finalize the
    rollback-safe camp/POI transactions, and return from `Init()` while the
    state remains `WritingPlayableArea`. Registered gameplay publishers and
    decor do not run until `Start()`.

### `Start()` - stream the complete world

1. Invoke registered downstream content publishers, publish early decor, mark
   Levels 1 and 2 ready, and only then publish `Playable`.
2. Enter `WritingOuterWorld`; `RunState` cannot become active before the
   playable-level readiness attribute is true.
3. For each level from 3 through 5, write its Terrain, carve its localized
   chamber when applicable, invoke downstream publishers such as resource
   placement, publish its decor, expose its POI, then mark the level ready.
4. Write the remaining 64-stud backing band, combine timing statistics, and
   publish `Ready`.

The world-state sequence is:

```text
Initializing
  -> ManifestReady
  -> WritingPlayableArea
  -> Playable
  -> WritingOuterWorld
  -> Ready

Any stage may transition to Failed.
```

`Playable` is the gameplay startup gate. `Ready` means all five reveal bands
and the backing Terrain are complete. Generator progression, map reveal, POI
activation, and resource publication must use per-level readiness; a radial
distance check alone is not authority to expose a band.

### Runtime attributes

`Workspace.GameMap` publishes:

| Attribute | Meaning |
|---|---|
| `WorldSeed` | Normalized integer run seed. |
| `WorldGenerationVersion` | Manifest/Terrain semantic version; the current V3 pipeline publishes `7`. |
| `WorldAssetSetVersion` | Placement-contract version; the current imported-rock contract publishes `3`. |
| `WorldManifestDigest` | Digest of every gameplay-relevant manifest category. |
| `WorldGenerationState` | Current state from the sequence above. |
| `WorldManifestSeconds` | Manifest computation time. |
| `WorldPlayableSeconds` | Time from generation start to `Playable`. |
| `WorldReadySeconds` | Time from generation start to full `Ready`. |
| `WorldGenerationSeconds` | Latest aggregate startup time. |
| `WorldGenerationSlowestChunkSeconds` | Slowest Terrain chunk observed. |
| `WorldRevealLevelReady_<n>` | Whether reveal level `n` has all required content. |
| `WorldRevealLevelReadySeconds_<n>` | Time at which reveal level `n` became ready. |
| `WorldRevealHint` | Preparing status or the ready band's short geology clue. |
| `WorldRevealHintRevision` | Monotonic hint revision for client presentation. |
| `WorldDiagnosticsEnabled` | Studio-only diagnostics switch. |
| `WorldDiagnosticMode` | Selected overlay group or controlled lighting mode. |

Code consumers use `MapGenerationSystem.IsLevelReady`,
`GetLevelReadiness`, `OnLevelReady`, or `WaitForLevelReady`. A system that must
finish work before the band is exposed registers a synchronous callback with
`RegisterLevelContentPublisher` during its own `Init()`.

## Deterministic manifest

`MapManifestBuilder` is a compatibility facade over
`WorldManifestBuilderV3`. The immutable manifest includes:

- seed, generation and asset versions, center, party size, party-size tier,
  named subsystem seeds, and digest;
- five region identities and twelve complete angular sectors;
- six sampled raid routes;
- major and medium formations plus their resource, decoration, and POI sockets,
  or an explicit digest-covered surface-decor omission where allowed;
- four POI placements and content references;
- exact guaranteed and bonus resource deposits plus demand input;
- decoration clusters and every deterministic placement, including the exact
  imported-rock category, assembly type, and assembly role;
- the drill and Crimson chamber carve plans; and
- a seven-entry legacy ore-region projection for rolling compatibility only.

The digest domain is the literal `WorldManifest`, normalized world seed,
generation version, party size, party-size tier, then the canonical encoding of
all of those categories. Explicitly including the seed and party inputs makes
cross-seed and cross-party identity part of the contract. It is not a visual
hash of mesh vertices or textures.

### Named seed streams

These top-level seeds are published in `manifest.subsystemSeeds`:

| Manifest key | Seed namespace |
|---|---|
| `TerrainRegional` | `Terrain:Regional` |
| `TerrainBroad` | `Terrain:Broad` |
| `TerrainDetail` | `Terrain:Detail` |
| `Formations` | `Formations` |
| `RaidRoutes` | `RaidRoutes` |
| `Resources` | `ResourceAllocator` |
| `Decor` | `WorldDecor` |
| `Caves` | `Subsurface` |
| `POIs` | `POIs` |

Placement code derives narrower stable namespaces such as
`Formation:Major:<id>`, `Formation:Medium:L<level>:<ordinal>`,
`Formation:Major:<id>:RouteYawFallback`, `POI:<id>:1`, `ResourceAllocator:Guaranteed`,
`ResourceAllocator:FuelReserve`, `ResourceAllocator:Bonus`, and a stream per
decoration cluster. Changing decor density therefore does not move a guaranteed
ore, POI, raid route, or unrelated formation.

Stable IDs are part of the versioned contract. Do not rename formation plans,
POI IDs, socket IDs, or allocation stream names without incrementing
`GENERATION_VERSION`.

## Sectors, formations, and routes

### Formation hierarchy

Each successful manifest contains exactly eight required major landmarks:

- Level 2: `EjectaFreshImpactCrater`, `EjectaFanLandmark`;
- Level 3: `FractureRilleLandmark`, `BrokenBasaltEscarpment`;
- Level 4: `HighlandCentralPeakCrater`, `ShatteredHighlandArc`;
- Level 5: `CrimsonAnomaly`, `CollapsedFrontierBasin`.

It also contains the configured 37 medium formations: eight each in Levels
1-3, seven in Level 4, and six in Level 5. Level 1's first two medium slots are
always a `ShallowCrater` and `LowRidge`. If any required major, either Level 1
teaching landmark, or the configured medium count cannot be placed, validation
fails instead of publishing a weaker world.

The medium count is a hard quota. The two required Level 1 teaching slots each
use 128 seeded attempts. If those fail, the slot exhaustively scans a
deterministic configured lattice with five radial steps, 72 angle steps, two
profile variants, and eight yaw steps. Lattice candidates pass the identical
route, composition, POI, reservation, overlap, slope, and decor-witness gates;
an accepted one is tagged `LevelOneDeterministicFallback`. Every other slot first
gives its selected archetype 96 attempts. If a non-required weighted slot
exhausts those attempts, every
other positive-weight archetype for that level is tried in deterministic
derived-rank order, with a separate fallback stream and the same 96-attempt
budget. Required slots are never substituted. If every allowed alternative
exhausts, generation fails instead of dropping the slot.

Required rille/trench Majors retain their normal 192 sampled candidates and
placement order. Only after every normal candidate is rejected does the
separate `Formation:Major:<id>:RouteYawFallback` stream retry those same sampled
centers and profiles through 16 evenly spaced yaw strata. Every retry uses the
same route-capsule, composition, reservation, and decor gates; the fallback
changes search coverage, not safety limits, and records `RouteYawFallback` in
the accepted formation's navigation tags.

`MajorRille` samples an 80-180 stud profile width. This archetype-local envelope
keeps its hosted drill site, protected sockets, and full imported-rock visual
footprints on one coherent fracture without widening every rille or trench.

Major-to-major placement keeps the catalog center-spacing floor. Medium
formations can be composed over major history, and small details/decor may
overlap where protected zones allow it. Every proposed Major or Medium that
overlaps existing geology is checked against a provisional geology-only
`TerrainHeightmap` before acceptance. The guard samples the overlap on two
four-stud lattices: one anchored to the world center and one on
TerrainWriter's global half-voxel cell-center phase. It also probes circular
profile radii, oriented-profile grids, and the extra shoulders of rilles,
trenches, and fractures. The allowed composition slope is 34 degrees: the
35-degree general traversal cap minus the configured one-degree guard. Any
non-finite or steeper sample rejects that candidate and deterministically
advances to the next placement attempt. Camp, critical POI foundation, and
raid-route-core classes stay protected.

Before any Major or Medium is accepted, it must also retain at least one safe
decor anchor among its configured families. This pre-resource witness
uses the same normal and fallback anchor visitor against the provisional
formations, routes, reserved POIs, and padded sampler. It runs before resource
socket recovery or allocation, so a formation that is already decor-blanketed
cannot enter the manifest and fail much later during cluster construction. The
witness does not let decor displace or reselect an authoritative resource after
allocation.

Every formation records its archetype, profile, dimensions, yaw, reveal level,
sector, material family, optional parent, navigation tags, and exact habitat
sockets. Terrain is resampled after formation composition before socket-based
objects are accepted.

### Curved raid corridors

The six authored raid directions remain the source of direction. V3 converts
each into a 180-stud route with seven control points, a 36-stud navigation core,
and at most 14 studs of seeded lateral displacement. Target height follows the
raw local surface and is slope-clamped to 8 degrees; final corridor validation
permits no more than 12 degrees at the center and both edges. The height sampler
blends toward this sampled profile instead of flattening a straight spoke to one
world elevation. The target profile uses its configured 24-stud shoulder while
formation deltas recover independently over 80 studs, preventing a sharp
formation seam without grading the route target across the surrounding level.
Routes are compiled once into stable ID-sorted groups of cached segments and a
chunk-sized spatial index. The hot sampler then uses scalar accumulators rather
than allocating a per-sample route list. Where route supports overlap, each
group contributes its strongest segment target and those stable per-route
targets are weight-averaged, so manifest order cannot create a bisector
discontinuity.

Formations, POIs, resource deposits, caves, and decor all validate clearance
from the route core. Raid markers are moved vertically to the final surface but
retain their authored horizontal direction.

## Terrain composition and ownership

V3 writes a four-stud voxel heightfield from `Y = -32` through `Y = 80`. Normal
surface output is clamped to `Y = 8..72`; the base surface is `Y = 32`, which
keeps the buried Baseplate below normal Terrain and leaves safe depth for the
localized chambers.

The base height uses three independently seeded scales:

| Layer | Wavelength | Amplitude |
|---|---:|---:|
| Regional | 640 studs | 6 studs |
| Broad | 288 studs | 9 studs |
| Detail | 60 studs | 2.25 studs |

Crater, basin, ridge/escarpment, rille/fracture, ejecta, central-uplift, broken
rim, and anomaly profiles are then composed over the base. Materials are
formation-aware: Slate for regolith, Basalt for exposed ridges/fractures, Rock
for ejecta/craters, and CrackedLava for altered anomaly ground. The Studio
place may override the first three with the authored lunar material variants.
Elongated formations use tapered elliptical material footprints instead of
painting their complete oriented bounds. A seeded transition band then warps
each material edge, preventing the voxel material regions from reading as
perfect rectangles while remaining deterministic for a given world seed. This
terrain-material semantic change advanced the generation version to `4`; the
shield-ridge/pass and imported-rock overhaul advances the current contract to
`5`, and the decor-certificate recovery plus atomic cap normalization advances
it to `6`. The quality-target resilience rules for optional decoration,
deterministic Level 1 lattice fallback, required decor coverage, and exact
pre-publication rock budgeting advance the current contract to `7`.

The camp uses a stable 56-stud reserve plus a 28-stud natural blend. This is the
smallest current footprint that safely contains the authored camp and keeps
recognizable Level 1 terrain visible nearby. POIs receive only a 10-stud local
footprint blend; their foundations and debris conceal the remaining transition.

### Shield-boundary highlands and passes

`ShieldBoundaryTerrain` builds one deterministic terrain band near each of the
five existing reveal radii. The configured Level 1-5 values are:

| Level | Crest inset | Band width | Crest height | Radius variation | Arc breaks | Passes | Pass width |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 24 | 80 | 4.5 | 4 | 1 | 3 | 64 |
| 2 | 36 | 112 | 6.25 | 7 | 2 | 3 | 96 |
| 3 | 36 | 128 | 7 | 10 | 2 | 4 | 128 |
| 4 | 36 | 176 | 9.5 | 14 | 3 | 4 | 176 |
| 5 | 48 | 256 | 14 | 18 | 3 | 5 | 256 |

Separate seeded streams produce the slowly varying crest radius/profile, the
broad low arc-break sectors, and the approximately even pass angles with bounded
jitter. A pass has a truly flat 15%-width core; arc breaks are feathered and kept
clear of those cores. The height contribution is added to broad Terrain before
formation profiles, POI/camp grading, and route targets. That ordering lets
geology hide most of a barrier while required approaches remain graded by the
existing safety pipeline. Boundary weight at or above `0.42` paints Slate.

These highlands are presentation and navigation guidance, not the lock. The
existing shield/fog collision, reveal readiness, and server-authoritative
progression remain unchanged; generated Terrain does not change a band's locked
or unlocked state. `ShieldBoundaryTerrainTests` pins deterministic same/different-seed
behavior, flat pass cores, broken arcs, slopes, and angular seam continuity.

The owned Terrain box is the Level 5 radius plus a 64-stud backing margin. The
writer never calls global `Terrain:Clear()`. It clears and rolls back only this
aligned region.

### Chunk priority and performance targets

Chunks are 128 studs square and are sorted camp first, then raid approaches,
Level 1, the rest of the 272-stud playable radius, later reveal levels, and the
backing band. Both playable and outer writes yield after each chunk.

Configured Studio warning targets are:

- `Playable` at or below 10 seconds;
- full `Ready` at or below 22 seconds; and
- no Terrain chunk above 0.1 seconds.

These are warning thresholds, not license to publish partial content. Report
the measured `WorldPlayableSeconds`, `WorldReadySeconds`, slowest chunk, and
stage timings for the actual machine and seed; never infer a performance win
from the staged architecture alone.

`MapGenerationSystem.GetStageTimings()` reports config, POI-asset, manifest, and
cave-preflight validation; manifest computation; height calculation; Terrain
writing; cave carving; POI preparation/commit and their `POICreation` aggregate;
decoration creation; diagnostics; and named level-content publication. The
per-publisher timing keys are
`LevelContentPublication.ResourcePlacement`,
`LevelContentPublication.RescuePlacement`, and
`LevelContentPublication.BuriedSupplies`; their aggregate is
`LevelContentPublication`. The top-level `ResourcePlacement` key aliases its
named publisher total. Sources:
[MapGenerationSystem](../src/server/Systems/MapGenerationSystem.luau),
[OreSpawner](../src/server/Systems/OreSpawner.luau),
[RescueSystem](../src/server/Systems/RescueSystem.luau),
[OutcropSystem](../src/server/Systems/OutcropSystem.luau).

`MapGenerationSystem.GetGenerationReport()` returns a new deeply frozen
snapshot with seed/version/digest/party, current state, total/Playable/Ready and
slowest-chunk timings, all stage timings, and every reveal level's readiness
timestamp. Its `manifestValidationReport` field is a separate deep-frozen clone
of the exact final `ValidateSampler()` report, so the same runtime artifact also
contains formation/POI/cave/decor counts, deposit counts and yield by
resource/reveal, the surface-decor omission count, guaranteed-versus-bonus totals
and ratio, guaranteed sector distribution and maximum single-sector share.
`validationCoverage` says whether
each placement proof is `ManifestOnly`, `SamplerValidated`, or `NotMeasured`.
The final report returns zero accessibility, route, and slope failures only
after their fail-closed sampler checks pass, and `samplerValidationMetrics`
records the exact approach, POI, placement, Terrain-grid, route, and total slope
sample counts. Surface-node floating and burial depend on the published ore
model's bounds and pivot, which are absent from a surface `ResourceEntry`; those
coverage fields remain `NotMeasured` and their counters remain `nil` instead of
claiming zero. `FormatGenerationReport()` emits timing/readiness, compact
content totals, and proof coverage in deterministic order for Studio logs.
Invalid manifests still throw and never masquerade as a successful report.

Studio's Server Command Bar can execute a ModuleScript through a separate
module cache from the production bootstrap. During `Init()`, the authoritative
system therefore installs the read-only
`ServerStorage.MapGenerationRuntimeReport` `BindableFunction` (schema `2`). A
fresh server-side `GetGenerationReport()` or parameterless
`FormatGenerationReport()` automatically uses that endpoint only when its local
module instance was never initialized. Because BindableFunction transport can
thaw a table across Studio's separate Command Bar context, the endpoint accepts
no arguments and returns only an opaque JSON string containing the schema and a
detached snapshot. The public getter bounds, decodes, validates, clones, and
deep-freezes that payload before returning it. No transported table can alias
the production report or mutate generation authority. The endpoint is rebound
on authoritative initialization and exposes no setter or manifest reference.
It lives in `ServerStorage`, so clients cannot discover or invoke it. A missing,
renamed, unowned, wrong-class, wrong-schema, oversized, malformed, or
wrong-shaped payload never masquerades as live authority.

## Exact resource geology

V3 no longer chooses a random material from an invisible region after spawn.
The manifest allocates an exact resource, class, formation socket, habitat,
sector, surface position, yaw, slope, reveal level, yield multiplier, and
guaranteed/bonus role. `OreSpawner` retains that deposit ID and material across
its staged lifecycle, then permanently exhausts the deposit for that run.

| Resource | First reliable level | Primary search language |
|---|---:|---|
| Coal | 1 | Carbonaceous meteorite fields and dark regolith basins |
| Iron | 1 | Basalt ridges, crater rims, and metallic boulders |
| Silver | 2 | Fresh crater walls and pale ejecta ridges |
| Rosalite | 2 | Fresh crater floors and pale ejecta pockets |
| Bismuth | 3 | Fractured rille walls, escarpments, and drill excavation |
| Veridite | 3 | Dark rilles, basalt fractures, and trench walls |
| Gold | 4 | Central uplifts, large crater walls, and highland exposures |
| Lunacite | 4 | Deep crater shadows, cave entrances, and highland pockets |
| Crimsonite | 5 | The outer anomaly/altered chamber plus an independent outer fracture |

The three deposit classes deliberately reuse the existing layered mining
contract:

| Deposit class | Initial authored node | Manifest yield units | Total physical payout |
|---|---|---:|---:|
| Small | `Small` | 1 | 1 Fragment + 1 Chunk |
| Standard | `Medium` | 2 | 2 Fragments + 2 Chunks |
| Rich | `Large` | 3 | 3 Fragments + 3 Chunks |

The node still degrades Large -> Medium -> Small where applicable. Each stage
drops one Fragment, and the final Small stage drops one Chunk for every stage
in the deposit lifecycle. This keeps physical drops, crafting output, and raw
fuel linear with normalized manifest yield while the node retains one stable
deposit identity and anchor. Runtime node attributes include
`DepositId`, `DepositClass`, `YieldMultiplier`, `FormationId`, `Habitat`,
`SectorId`, `GuaranteedDeposit`, `RequiredGeneratorLevel`, and
`WorldBandReady`.

### Demand and anti-softlock allocation

`ResourceAllocator.BuildDemandModel` reads central crafting and generator
config. It does not multiply shared generator demand by party size.

Current recipe demand per player is 2 Coal and 4 Iron (one Energy Rifle and one
Space Knife). The content floors and resulting material-reserve targets are:

| Resource | Content floor | Solo guaranteed material target | Six-player guaranteed material target | Solo bonus target | Six-player bonus target |
|---|---:|---:|---:|---:|---:|
| Coal | 12 | 12 | 18 | 6 | 8 |
| Iron | 12 | 12 | 36 | 6 | 16 |
| Silver | 9 | 9 | 9 | 4 | 4 |
| Bismuth | 7 | 7 | 7 | 3 | 3 |
| Gold | 6 | 6 | 6 | 3 | 3 |
| Rosalite | 8 | 8 | 8 | 4 | 4 |
| Veridite | 7 | 7 | 7 | 3 | 3 |
| Lunacite | 6 | 6 | 6 | 3 | 3 |
| Crimsonite | 4 | 4 | 4 | 2 | 2 |

These are normalized yield units, not raw fragment counts. The allocator may
add guaranteed metal deposits above this table for the separate fuel reserve.
With the current generator requirements, the shared fill plus one normal day of
drain is 1,583 raw fuel; the 1.5x safety target is 2,375 raw fuel. Authored
opening fuel cells cover onboarding startup and are intentionally excluded from
that mined reserve.

Allocation reserves the party-six geography first, then takes a stable prefix
for the actual party. Increasing party size can add deposits but must not move
the solo core. Guaranteed material and fuel-reserve deposits are allocated
before bonus discoveries. The target split is 70% guaranteed / 30% bonus, with
validation accepting only the 65-75% safety band.

For each material, the allocator enforces multiple deposits, up to three
distinct eligible sectors, no more than 45% of guaranteed yield in one sector,
12 studs between deposit centers, camp/POI/raid clearance, a declared five-stud
standing radius, and no sampled slope above 24 degrees. Crimsonite additionally
requires an anomaly site and a sector-separated outer-fracture backup. If
demand, fuel, habitat, sampled surface, or distribution cannot be satisfied,
manifest generation fails.

After POIs are fixed and before either party-size allocation, the builder
publishes one targeted recovery witness for each of the 29 declared
new-or-continuing resource/level pairs. Each witness uses a globally exclusive
habitat on a guaranteed formation, stays at least 12 studs from every
allocator-accepted generic or recovery socket, and passes the allocator's normal
layout filter plus the final heightfield root and approach-ring checks. All
protected witnesses participate in decor-stamp clearance and are revalidated
against the true post-decor sampler. The resource target prevents another
material from claiming the witness; ordinary formation sockets remain generic
unless they conflict with a fully validated protected witness, in which case the
target takes deterministic priority and only the conflicting generic socket is
removed. Crimsonite retains its stronger targeted anomaly-primary and
sector-separated outer-fracture pair, so the current manifest adds 30 recovery
witnesses in total. Recovery fails closed when no exact safe site exists.

The final sampler probes eight evenly spaced Terrain approaches seven studs
from each surface deposit and requires at least two to satisfy the configured
slope and four-stud interaction-height limits. Deterministic decor placement
also honors the configured eight-stud deposit clearance. These checks prove the
generated heightfield and manifest geometry, not collision-aware avatar
pathfinding. Published-node surface exposure, burial, and floating therefore
require fixed-seed Studio checks because surface manifest entries do not contain
an authored Y or ore-model bounds. The final canonical audit recorded in
[WorldGenerationQA.md](WorldGenerationQA.md) now supplies that bounded live
proof for all 125 deposits; it does not claim every-camera visibility or
continuous avatar pathfinding. Likewise, the data permits at most one one-unit
Small bonus trace deposit one level early, but the current allocator does not
emit early traces.

## POIs, decor, and localized chambers

The persistent POI library contains four preferred playtest-ready V3 variants.
The primitive factory can install a missing baseline only through the explicit
Studio Edit-mode installer; production startup never calls it:

| POI | Level | Host formation | Footprint | Cave |
|---|---:|---|---:|---|
| `CrashedCargoLander_V3` | 2 | Ejecta fresh-impact crater | 82 x 62 | None |
| `AbandonedDrillSite_V3` | 3 | Fracture rille landmark | 88 x 68 | Drill excavation |
| `RoverConvoyWreck_V3` | 4 | Shattered highland arc | 108 x 72 | None |
| `CrimsonImpactAnomaly_V3` | 5 | Crimson anomaly | 112 x 92 | Altered-impact chamber |

All four are required. POI placement deliberately uses fallback-only host
reservation; it does not try an authored formation socket first. Each required
host Major is accepted only when a deterministic boundary/interior candidate
exists in the exact intersection of its host, reveal-band, and oxygen-safe
domains. The bounded 1,280-candidate pool first applies exact oriented
host/footprint geometry, band, route, spacing, and physical decor-habitat rules.
The separate 192-candidate cap counts geometry-safe candidates entering the
cheap/full terrain prefilter. That prefilter checks raw root, foundation, and
content-socket height/slope safety without the complete apron sweep. A survivor
must then retain the host's decor witness before the exact half-voxel-centered
four-stud Terrain-writer-lattice sweep covers the rotated footprint, its
10-stud apron, and the cardinal slope-stencil inputs. Any non-finite or
over-limit provisional padded slope rejects final acceptance. Later Major and
Medium candidates must preserve every accepted reservation under exact geometry
and provisional padded-surface validation.

A cheap-prefilter-safe hosted-POI transform is still tentative. The search
inserts that reservation into a clone of the prior reservations and requires
the host Major's pre-resource decor witness against the tentative layout before
spending the exact apron sweep. A decor-hostile transform is skipped and the
existing ordered pool continues; the 1,280-candidate pool, 192 prefilter-entry
cap, RNG draws, and boundary-then-Halton order are unchanged. The Major caller
independently reasserts the witness after selection and fails closed if it is
ever lost.

After all formations are accepted, normal formation sockets are populated once
and resampled. Reservations are then validated again against the cumulative
geology. POI publication materializes the reserved transform without searching
again and appends one stable `<FormationId>:POI:<POIId>:Fallback` socket with
matching provenance. The footprint plus bounded 10-stud grading apron must
still overlap its host formation. The final validator independently repeats the
same exact Terrain-writer-lattice apron sweep against the completed final
sampler, so every placement must pass the final-surface slope cap as well.
They publish the existing enemy, consumable, astronaut, loot, and legacy
ore-region sockets needed by downstream systems. POI content totals
remain five astronaut markers and three consumable markers; the Crimson POI has
two hostile sockets and no mandatory rescue or consumable.

Decor is generated as deterministic formation-aware clusters. Eight persistent
primitive templates remain active for IndustrialDebris; natural clusters use
the imported rock library, while craterlets remain Terrain stamps. Visual
pieces are non-queryable; collision uses the imported category or
IndustrialDebris contract. Imported rocks publish under
`Workspace.GameMap.Generated.Decor.ImportedRocks`, split into `Level_XX`
folders, then manifest cluster folders and selected assets. This is runtime-owned
state; the source library stays in `ServerStorage.Assets.Rocks`. The normal
density target is 690-900 published BaseParts. Ordinary density fill and each
family stop at their visual-quality targets. Required formation coverage may
borrow beyond a family target and beyond 900 by selecting the minimum required
semantic prefix, but surface planning may not exceed 1,110 parts so the
90-part `IndustrialDebris` allowance remains available inside the 1,200-part
combined hard ceiling. Target misses are reported and warned rather than
treated as invalid maps; hard-ceiling and placement-safety failures still abort.
Tiny props do not collide or cast unnecessary shadows.

### Digest-covered rock assemblies

Every natural surface-rock placement records three manifest fields:
`rockCategory`, `assemblyType`, and `assemblyRole`. All three are part of the
canonical manifest digest. The five assembly types are:

| Assembly | Required deterministic prefix | Required roles |
|---|---|---|
| `CraterEjecta` | `Loose_Medium`, then three `Loose_Small` | `RimAnchor`, `EjectaFragment`, `OuterScatter`, `EjectaFragment` |
| `RidgeFeature` | `Formation_Medium`, `Loose_Medium`, `Loose_Small` | `Spine`, `Shoulder`, `Scree` |
| `LocalOutcrop` | `Formation_Low`, `Loose_Medium`, then two `Loose_Small` | `OutcropCore`, `FootRock`, then two `ChipScatter` |
| `BoulderField` | Two `Loose_Medium`, then four `Loose_Small` | `FieldAnchor`, `Satellite`, then four `SmallScatter` |
| `SightlineFormation` | Targeted once per map; when present, `Formation_Tall`, `Formation_Medium`, and one lower core foot retaining an already-safe `Formation_Low` or `Loose_Medium` category | `Landmark`, `SightlineShoulder`, `SightlineCoreFoot` |

The builder uses explicit categories for every generic recipe ordinal; it does
not roll roles and family weights independently. The publisher consumes those
exact digest-covered categories without substitution. Required cores publish
first and may use controlled same-cluster overlap at the configured `0.25`
minimum visual-radius ratio. Required loose-rock cores from neighboring clusters
may use a tighter `0.15` ratio so compact fields can merge; formation rocks,
Tall rocks, and optional pieces retain ordinary cross-cluster rejection. Any selected Sightline candidate has at least three
placements and rechecks Tall's conservative 38-stud envelope. Crater ejecta
retains its outward orientation with at most `+/-8` degrees of deterministic
yaw jitter. These composition rules do not change authoritative resources or
gameplay placement.

Historical generation-5 evidence passed the representative `7/7` and focused
`6/6` lanes. Live seed `104729` reached `Ready` with digest `08a4fcd0`, 45 formations,
126 deposits, 47 clusters, 158 rocks, one Tall landmark, and all five assembly
types. Missing-category, surface, and visual-envelope rejections were zero;
overlap rejections were seven. `Playable` took 13.03 seconds and emitted the
over-10-second warning; total time to `Ready` was 18.26 seconds. Human rendered
visual approval remains pending.

If all 64 normal socket-derived anchor attempts for a physical family produce
no safe placement, the builder uses a separate deterministic fallback stream.
It probes 64 evenly distributed formation-perimeter anchors followed by 64
base-2/base-3 Halton interior anchors, all inset to 96% of the exact circular or
oriented formation influence. Every fallback anchor still passes the normal
slope, band, route, camp, POI, resource, and spacing checks; the fallback adds
coverage, not a safety exception.

The final resource-aware search normally gives every formation at least one
formation-local surface cluster. Because this is optional visual content, any
formation, including a POI or cave host, may instead record one digest-covered
`surfaceDecorOmission` reason: `ResourceClearanceOccluded`,
`PlacementConstraints`, or `SelectionConstraints`. The resource-clearance form
is used only after the resource-blind fallback finds a complete candidate whose
required semantic prefix intersects a protected resource clearance. Its
certificate stores the prefix in `witnessPlacements`, its witness family, and
the first exact blocking resource `sourceSocketId` in
`witnessBlockerSourceSocketId`. Every omitted formation publishes zero surface
clusters and zero decoration sockets. An omission never moves or reselects a
resource and never changes demand, selection, yield, or mining rewards.

Seven omissions and a `0.16` share of all formations are visual-quality targets,
not playability caps. A certified map above either target is reported and warns
at runtime instead of aborting. For every certificate, validation reconstructs
the deterministic maximum-party resource allocation plus protected targeted
resource sockets, resolves the recorded blocker by `sourceSocketId`, and checks
the witness root against the formation's exact configured decor-anchor domain:
the formation-local fallback domain or, where authored for the archetype, its
edge-socket band. That geometry uses the configured `0.01`-stud asset-position
tolerance, and configuration validation requires the tolerance to remain below
`0.1` stud. The recorded blocker must intersect at least one certified placement
using that placement ordinal's exact influence radius. The rest of the witness
must still pass the existing reveal, Terrain-stamp, slope, band, route, camp,
POI, and spacing rules. No same-level or external-family surface cluster is
required. The validator reports the `690-900` estimated-part range, per-family
budgets, expected Terrain-stamp families, all four generic rock assemblies, one
Tall Sightline, and surface decoration in every reveal level as visual-quality
targets. A miss warns and continues. Emitted-content geometry, exact categories
and recipes, resources, POIs, routes, placement counts, slope/spacing safety,
and a maximum of one Sightline remain fatal. The 420 imported-instance,
1,110 imported-part, and 1,200 combined-part ceilings are also hard gates.

An omission never reduces the safety radius of a rock that is emitted: every
imported placement, including a noncolliding category, retains its full
configured pivot-to-visible-envelope clearance from all protected placement
classes.

Before any Terrain mutation, `ImportedRockPublisher.PreflightBudget` resolves
the exact deterministic source for every surface rock. It counts all source
BaseParts plus the generated simplified proxy, enforces the family's
per-placement budget, and rejects a manifest above 420 imported instances or
1,110 exact imported published parts. The 1,110 ceiling leaves 90 parts for
`IndustrialDebris` inside the 1,200-part combined limit.

Physical decor retains the configured 14-stud POI clearance baseline, expanded
by the placed asset's influence radius. Terrain stamps use a stronger
shape-aware rule: the complete stamp-influence disk must clear every height
sample used by the rotated POI apron's four-stud slope stencil. Candidate
selection enforces that rule, and final manifest validation repeats it.

V3 carves exactly two localized chambers after their supporting band is
written:

- `Cave_DrillExcavation` at Level 3 uses two 16-stud-wide stepped tunnel
  segments and a 42 x 16 x 42 chamber. It enforces a three-stud roof.
- `Cave_CrimsonChamber` at Level 5 uses two 24-stud-wide approach segments and
  a 56 x 22 x 56 intentionally partially open chamber.

Each cave has three Air `FillBlock` operations, embedded 3D resource sockets, a
clear entrance direction, Baseplate clearance, owned-region bounds, raid-route
clearance, and host-POI validation. Every embedded socket records an explicit
position, mount normal, yaw, reachable standing position/radius, habitat, and
stable ID. The drill chamber uses two wall sockets for deterministic Standard
Bismuth and Veridite bonus deposits and publishes six industrial floor props
plus two support frames. The Crimson chamber moves the allocated guaranteed
anomaly-primary Crimsonite to its floor focal socket; the independent outer
surface backup is unchanged. These contents publish after carving and before
the reveal level becomes Ready. There is no general cave network.

POI candidate selection and final cave construction share one cave-content
projection derived from the selected POI entrance and host transform. That
projection includes the chamber center, embedded resource/standing points, and
the drill chamber's exact industrial-debris layout. Resource and debris points
must remain inside the reveal/oxygen-required domain during POI geometry search
and are checked again when the cave is built. Final chamber decor reuses the
same industrial layout transform, so reservation-time clearance and published
content cannot silently diverge.

## Runtime output and failure behavior

```text
Workspace.GameMap
|- Generated [MapGenerationOwned = true]
|  |- POIs
|  |  `- <POIInstanceId> [Model]
|  `- Decor
|     |- RevealLevel_1
|     |- ...
|     `- RevealLevel_5
|- OreRegions                 # V2 compatibility projection
|- AstronautSpawns
|- ConsumableSpawns
|- RaidSpawns
|  `- Perimeter               # six authored directions
`- WorldDiagnostics           # only when explicitly enabled

Workspace.Runtime
`- OreNodes                   # exact V3 deposit instances
```

All preflight validation happens before Terrain changes. Initial publication is
transactional. A failure during `Init()` sets `Failed`, rolls back generated
folders and marker transforms, clears only the owned Terrain region, restores
the camp, and aborts later system initialization. Persistent authored assets
are never mutated or deleted. A failure while streaming the outer world also sets `Failed` and
reports that the already-published playable area remains available for
diagnosis. Do not add a silent flat-map, random-ore, or missing-prefab fallback.

The initial camp/POI publication is transactional. Per-level downstream
publishers, decor publication, POI exposure, and readiness marking during
`Start()` are synchronous but are not a cross-system transaction and are not
retried. An outer-stage failure leaves the validated playable area available,
sets the world to `Failed`, and requires a fresh server to regenerate.

## Authoring and tuning seams

| Change | Source of truth | Version rule |
|---|---|---|
| Reveal radii and shield geometry | `GameConfig` / `WorldGeometry` | Generation version if layout changes |
| Terrain, staged writing, camp, route, cave, diagnostics budgets | `MapGenerationConfig.luau` | Generation version for deterministic semantics |
| Region identity and reveal hint | `RegionCatalog.luau` | Generation version if manifest changes |
| Formation profiles, counts, sockets, and overlap | `FormationCatalog.luau` | Generation version |
| Resource habitats, classes, floors, and allocation rules | `ResourceCatalog.luau` | Generation version; re-run both party sizes |
| Decor families, collision, placement, VFX/audio hook names | `DecorCatalog.luau` | Asset version for template contract; generation version for placement |
| Final and diagnostic lighting profiles | `WorldLightingConfig.luau` | Presentation-only unless visibility changes gameplay assumptions |
| POI count, level, content, and socket references | `POICatalog.luau` | Generation version; asset version for socket/footprint changes |
| Persistent POI/IndustrialDebris templates and imported rocks | `ServerStorage.Assets.POIs`, `ServerStorage.Assets.MapDecor.Debris`, and `ServerStorage.Assets.Rocks` | Asset version when footprint/socket/pivot/collision/variant or imported-source contract changes |
| One-time missing-template bootstrap | `WorldAssetTemplateInstaller.luau` / `PrimitiveWorldAssetFactory.luau` | Studio Edit tool for POIs and IndustrialDebris only; never a production fallback |
| Exact allocation | `ResourceAllocator.luau` | Generation version and deterministic seed sweep |
| Terrain profile math | `TerrainHeightmap.luau` | Generation version |
| Staging order | `TerrainWriter.luau`, `MapGenerationSystem.luau` | Preserve per-level readiness contract |

### POI prefab contract

Every POI variant under `ServerStorage.Assets.POIs` must be an Archivable Model
named `<POIId>_<VariantId>`, with `PrefabSchemaVersion`, `POIId`, and
`VariantId` attributes. Since 2026-10-21 the templates are Studio-owned V4
builds installed by `tools/model-install/install_pois.luau` from Blender
`markers.json` files ([poi-v4 brief](assets/poi-v4.md)); Rojo no longer maps
them. It must use this direct-child structure:

```text
<POIId>_<VariantId> [Model; PrimaryPart = PlacementRoot]
|- PlacementRoot [invisible BasePart]
|- Footprint [invisible BasePart]
|- Visuals [Folder]
|- Collision [Folder]
`- Sockets [Folder]
   |- Entrances
   |- EnemySpawns
   |- LootSpawns
   |- ConsumableSpawns
   |- AstronautSpawns
   |- OreRegions
   |- NarrativeProps [optional]
   `- GameplaySockets [optional]
```

The V3 primitive models also expose `NarrativeProps` and `GameplaySockets`.
Placement markers are anchored, transparent, noncolliding, nontouching,
nonqueryable, shadowless, and leaf-only. Prefabs may not contain scripts,
`ProximityPrompt`s, or `ClickDetector`s. `Visuals` is rendered art;
`Collision` is deliberate simplified gameplay collision. The registry rejects
extra direct children, unknown socket folders, runtime reveal attributes,
unsafe visual/collider physics, and any visual/collision BasePart whose rotated
corners exceed the Footprint's 10-stud Terrain apron or radial reserve.

The current builder deliberately prefers a validated variant whose `VariantId`
contains `V3`. Edit the persistent `*_V3` Model when replacing its art;
changing only an older `*_A` sibling will not affect generation. Preserve
`PlacementRoot`, `Footprint`, the six standard socket folders, and every
referenced socket. Keep backups and drafts outside the active `POIs` folder.
Changing footprint, pivot, sockets, collision, or the selected variant requires
an `ASSET_SET_VERSION` bump and fixed-seed replay.

### Decor and ore replacement seams

IndustrialDebris templates persist under
`ServerStorage.Assets.MapDecor.Debris` and are cloned without mutating their
source. Preserve each exact template name, direct
`PlacementRoot` PrimaryPart, `Visuals`, `Collision`, `DecorFamily`,
`CollisionClass`, `GroundPivotSchemaVersion = 1`, and family BasePart budget.
`None` collision requires no collider; `Simplified` and `Cover` require exactly
one. All non-root BaseParts must be inside `Visuals` or `Collision`, and no
scripts/prompts/click detectors are allowed. `PlacementRoot` must retain its
marker physics and identity `PivotOffset`, and each Model must be saved at
canonical scale 1. The active fixed Drill-chamber layout uses scale 1, an upward
normal, and zero sink.

Natural scenery is published from `ServerStorage.Assets.Rocks`. On 2026-08-13,
a strict allowlisted live Edit-mode cleanup removed the 21 retired primitive
natural Models after reference audit. The required `MapDecor.Rocks` and
`MapDecor.Landmarks` folders remain as empty hierarchy shells. This records live
Edit state only; it does not claim the place has been saved or published.

Imported sources may be MeshParts or Models containing at least one MeshPart;
their names are not required to use A/B/C suffixes. Category paths and source
names must remain unique. The source registry recursively scans each category,
rejects visible ordinary Parts and embedded runtime behavior, then sorts valid
sources by name and full path. Missing, empty, duplicate, or invalid sources warn
and skip instead of generating visible primitive fallback geology.

The planner uses conservative pivot-to-visible-envelope radii measured after
maximum configured scale and tilt: `Formation_Low = 24`,
`Formation_Medium = 24`, `Formation_Tall = 38`, `Loose_Small = 9.25`,
`Loose_Medium = 10.75`, and `Loose_Upright = 14.25` studs. Imported-rock
collision is category-owned: Low and all Loose categories remain visual-only;
Medium receives one generated simplified proxy; Tall receives one generated
cover proxy. IndustrialDebris instead keeps its strict authored
`PlacementRoot/Visuals/Collision` shell. Future imported sources that exceed an
audited envelope require config, asset-version, and fixed-seed review.

Before burial, `ImportedRockPublisher` measures the aligned clone's visible
MeshPart corners from the placement pivot. A source beyond its category's
audited radius is rejected and increments `VisualEnvelopeRejectedCount`; the
measured value is retained as `RockVisualFootprintRadius` on accepted rocks.
This is separate from overlap rejection. `RockFootprintRadius` is the
pivot-aware full aligned-clone bounds radius multiplied by the category's
minimum-separation ratio, and `OverlapRejectedCount` increments only when that
radius intersects the occupied-rock spatial grid. The two counters must not be
combined when diagnosing an asset-envelope failure versus a crowded placement.

The publisher consumes the placement's exact digest-covered `rockCategory`.
It never derives a category from the family and never substitutes another
category when the requested one is unavailable. Missing categories warn, record
the rejection, and skip that placement. Every skipped attempt emits a stable
`L<LL>:<clusterId>:<NNN>` record (zero-padded level and placement index) with
exactly one reason:
`MissingCategory`, `MissingSurface`, `VisualEnvelope`, or `Overlap`. The two
geometry reasons include their measured radius and surface height when
available.

Each completed `Level_XX` folder persists the ordered records as
`RejectedRockPlacementsJson` with `RejectionRecordSchemaVersion = 1`. Reuse
requires the same manifest digest, source signature, and rejection-record
schema, then decodes and returns the persisted records rather than fabricating
new diagnostics.

The manifest builder assigns each selected placement from its assembly's exact
deterministic category-and-role recipe, rather than using a uniform scatter or
runtime reweighting, and writes that choice into the digest-covered manifest.
Local final Terrain material chooses the exact
Slate/Rock/Basalt palette (`95,113,126`, `109,119,136`, or `40,43,49`);
CrackedLava uses Basalt. A stable `0.94-1.06` brightness multiplier tints each
MeshPart and `SurfaceAppearance.Color` while preserving its mesh, textures, and
surface maps. Clusters are ID-sorted and sources are registry-sorted. The
manifest category uses its `RockAssemblyCategory` stream; source choice,
transform, burial, and tint use
`<worldSeed>:<clusterId>:<placementIndex>`, so Explorer reorder does not affect
output. Per-level folders reuse only when manifest digest, source signature, and
rejection-record schema match. The complete category matrix is in
`docs/WorldAssetManifest.md`.

Runtime ore art still comes from
`ServerStorage.Assets.Resources.<Metals|Crystals>.<AuthoredName>` with one
`<AuthoredName>_Node_<Large|Medium|Small>` Model per stage and exactly one direct
`GameplayCollider`. Replace visual descendants while preserving those names and
the collider. `Rosalite` intentionally maps to the existing authored folder
name `Rosalight`. The primitive ore factory is an opt-in art fallback/preview
seam and is not installed by world startup.

## Diagnostics

Set `Workspace.GameMap.WorldDiagnosticsEnabled = true` in Studio, then set
`WorldDiagnosticMode` to one of:

- `Formations`
- `Sectors`
- `RaidRoutes`
- `Resources`
- `Decor`
- `ShieldBoundaries`
- `POIExclusionZones`
- `RockPlacementBounds`
- `RejectedRockPlacements`
- `TerrainRegionTypes`
- `Caves`
- `Readiness`
- `Off`

The generated overlay can show formation bounds/IDs, reveal levels, sectors,
resource sockets, guaranteed and bonus deposits, POI sockets, raid cores, slope
violations, carve volumes, decoration clusters, shield-boundary band samples and
pass markers, the playable boundary, and per-level readiness. `ShieldBoundaries`
also includes raid-route cores for comparison. It is capped at 320 Parts and 128
labels by default, with absolute caps of 512 and 256. It is Studio-only unless
server code explicitly authorizes it; no diagnostic UI is present in
production.

The four placement-review modes use published truth rather than approximate
planner icons:

- `POIExclusionZones` draws each exact yawed POI footprint plus the conservative
  enclosing disc with the configured 14-stud decor clearance.
- `RockPlacementBounds` draws the actual live Model/MeshPart bounds for every
  published imported rock and labels its category, source, and terrain region.
- `RejectedRockPlacements` consumes the stable four-reason publisher records.
  It deterministically shows at most 48 markers and clamps an individual marker
  radius to 32 studs; extra records count as dropped diagnostic parts.
- `TerrainRegionTypes` shows logical reveal-region IDs and sampled Terrain
  material/palette on a center sample plus six 12-point radial rings: exactly
  73 lattice points when the configured caps are available.

All four obey the existing global diagnostic part/label caps, reuse signature,
Studio-only gate, and non-colliding/non-queryable cleanup contract.

`WorldLightingSystem` applies the final `Normal` profile at system priority 14,
before map generation. Since 2026-11-05 it is the "misty moonlight" look: 1.2
Brightness, lavender ambient light, a lit silver-lavender Atmosphere (density
0.5, haze 2, offset 0.15, glare 0.5) under a black starry sky, a soft grade, and
Bloom that shows only with Performance Mode off; no Blur, depth-of-field blur, or
sun rays. It was a dark profile (0 Brightness, 0.3 density, 0.72 haze) before.
See [WorldLightingSystem](systems/WorldLightingSystem.md). Each client also carries a bright
camera-aligned spotlight
with a short 28-stud range and narrow 38-degree cone; it never changes shared
Lighting state.

With `WorldDiagnosticsEnabled = true` in Studio, the same
`WorldDiagnosticMode` attribute also accepts these lighting modes:

| Mode | Effect |
|---|---|
| `NeutralTerrain` | Brightness 2 and gray ambient light; disables atmosphere/fog, all post-processing, and the client mist and motes. |
| `NoAtmosphere` | Keeps the final lighting/grade but removes Atmosphere and legacy fog. |
| `NoPostProcessing` | Keeps the final lighting/atmosphere but disables color correction, Bloom, Blur, depth of field, and sun rays. |

Any other overlay mode leaves lighting in `Normal`. Because overlay groups and
lighting diagnostics share one selector, capture them as separate QA passes.
Diagnostic modes are unavailable in production, restore from the final profile
when switched, and restore the authored scene when the server closes.

## Reproducing and testing

### Fixed seed in Studio

1. Stop Play and select the **Game** place, not the lobby place.
2. Set the integer `Workspace.GameMap.WorldSeedOverride` attribute. The override
   is honored only in Studio.
3. Start a fresh server Play session.
4. Confirm `Playable` and then `Ready` output include the requested seed and the
   same digest on repeated runs.
5. Stop Play and return Studio to Edit mode.

The configured representative seeds are `104729`, `151091449`, `528065038`,
`8675309`, `31415926`, `16180339`, `2147483629`, `2`, `10`, `12`, `18`, `23`,
`25`, `35`, `51`, `59`, `66`, and `71`.
Seeds `2` and `10`
retain explicit composition and host-reservation regressions; seed `12` pins
the 128 seeded attempts and deterministic `5 x 72 x 2 x 8` lattice fallback for
both required Level 1 teaching formations;
seed `18` retains the Level 4 Rosalite
targeted-recovery regression; seed `23` retains the post-filter socket-class
repair regression; seeds `25` and `51` retain complete sampler-validated
difficult-placement coverage; seed `35` retains the exact medium-quota fallback,
POI terrain-apron route clearance, and cave-content projection regressions;
seed `59` pins the exhaustion-only major route-yaw fallback; and seed `66`
pins deterministic one-hop decor coverage reassignment when an otherwise safe
formation is stranded by atomic per-family cluster budgets; seed `71` protects
both the full-crew Iron Bonus floor and required coverage beyond the
`RegolithBoulders` family target; seed `528065038` pins ordinal-aware resource
occlusion recovery; and seed `151091449` pins a safe eighth certified omission
that warns instead of aborting. Always include
`104729`, then exercise at least three other seeds, one
difficult-placement seed, solo demand, and six-player demand.

Current focused tests passed: seed `151091449` produced digest `1817cda6`, eight
omissions, 730 estimated decor parts, 181 imported instances, and 189 exact
published parts; seed `12` produced normal digest `40a470f2`, six omissions, 730
estimated parts, 181 rocks, and 190 exact parts, while its forced-lattice seam
produced digest `213b2230`, seven omissions, and a roughly 26.54-second current
run with a prior deterministic repeat; seed `71` produced digest `10d4d644`, four
omissions, 730 estimated parts, 180 rocks, 184 exact parts, and the expected
six-part family-target overage. The final-source sweep passed all 18 configured
representatives in 165.69 seconds. Every seed passed `ValidateManifest`, the
actual imported-rock exact-source preflight, and all four optional target flags.
Authored Game Play, rendered traversal, mobile checks, and published-game
validation remain pending; see [WorldGenerationQA.md](WorldGenerationQA.md).

### Pre-migration gameplay baseline - 2026-08-10

The following gates were measured before physical POI/decor templates moved to
the persistent authored registries. They remain gameplay-generation evidence
for the unchanged search/terrain contracts, but are not labeled exact-current
proof of the final asset validators:

| Gate | Measured result |
|---|---|
| `MapGenerationTests.Run({ seedCount = 100 })` | PASS, 100/100 seeds; 1,409,206 expectations; 300 builds averaging 2.014 seconds, maximum 3.293 seconds at seed 36 party 1; 200 digests; 214 sampler validations; 26,257 resources; 2,900 coverage proofs; 16,453 decor placements; 200 caves; 13,700 Terrain samples; 634.08 seconds; cleanup confirmed. |
| `ResourceAllocationTests.Run({ seedCount = 100 })` | PASS, 100 seed pairs; 206 allocations; 26,431 resources; 12,415 geography comparisons; two intended softlock cases; two radius-boundary cases; 13.9604 seconds; cleanup confirmed. |
| `TerrainHeightmapParityTests.Run()` | PASS for canonical seed 104729; 8,260 fixed/random parity checks, 10 dual-blend checks, two route-order checks, and difficult deep/ridge slopes of 33.672650 / 5.191616 degrees. The 4,225-sample benchmark measured 0.021458 seconds indexed versus 0.244293 seconds full scan (11.384x on that run); this is evidence, not a tuning constant. |
| Static, build, and strict gates | Scoped StyLua and `git diff --check` passed; both game and lobby Rojo builds passed; the fresh real-definition V3 strict lane had no V3 delta diagnostics. Only the agreed unrelated `GameConfig` RifleAlien and `CentralCampGrounding` CFrame diagnostics remained. |
| Canonical Game Play and schema-2 report | Seed 104729 reached `Ready` with digest `6eaee2e5`: `Playable` 5.759315 seconds, `Ready` 9.101912 seconds, slowest chunk 0.052413 seconds, and Level 1-5 readiness at 5.727139 / 5.759288 / 6.820641 / 7.422667 / 8.583382 seconds. The schema-2 report identified generation 3 / asset set 2, 45 formations (8 major / 37 medium), four POIs, two caves, 125 deposits with 283 yield (195 guaranteed / 88 bonus), 51 clusters / 165 instances, five stamps, and six routes. |
| Protected nine-case lane | PASS on the same pre-migration source in 669.114333 seconds with no failures. Per-case times were 652.786 seconds for map generation, 13.0648 for allocation, 1.20624 for parity, 1.98950 for chamber content, 0.060531 for the schema-2 report, and under 0.004 seconds each for the four foundation/tutorial/reveal cases. Final V3/hot/backups cleanup counts were all zero. |

The protected lane, Level 1-to-2 reveal lifecycle, numerical lighting-mode
checks, compact-phone layout checks, server-authoritative mining lifecycle
through final depletion, and the historical generation-3 matrix of 15 Play runs
over 14 distinct seeds is complete. The
new finite no-respawn policy has static/build coverage and still needs a fresh
live wait-window check. Every prior Play
reached `Ready`, and canonical seed 104729 repeated digest `6eaee2e5`. The
final iPhone passes proved touch-mode target acquisition, authored Mine-button
readiness, and the actual `Activated` -> controller -> accepted server path
against a physical node. The successful action was Studio instance-targeted
input while PreferredInput remained Touch, not a physical-finger claim. A
separate live audit passed conservative exposure/contact/query/standing-LOS
checks for all 125 published deposits with zero anomalies. Exhausted capture
paths still prevented final rendered visual/traversal acceptance. Exact
measurements and limitations are recorded in
[WorldGenerationQA.md](WorldGenerationQA.md).

### Automated manifest and allocator sweeps

The latest completed full lane is historical generation-3 unchanged-gameplay
coverage. It predates generation 6, the imported-rock source contract, and the
shield-boundary terrain. Current source results belong only in the dated
generation-7 section of `WorldGenerationQA.md`; pending rows must not inherit
the historical pass. The command below remains a reusable protected contract,
with the three focused shield/rock modules also required before final
acceptance.

After Rojo sync, a normal world reaches `Ready`, and with the game place open,
run this protected sequence from the **Server** Command Bar:

```luau
local tests = game.ServerScriptService.Server.Tests
local existing = _G.__WorldgenProtectedTestLane
if existing ~= nil and existing.status == "Running" then
	error("World-generation protected test lane is already running")
end
local cases = {
	{ name = "MapGenerationTests", run = function() return require(tests.MapGenerationTests).Run({ seedCount = 100 }) end },
	{ name = "ResourceAllocationTests", run = function() return require(tests.ResourceAllocationTests).Run({ seedCount = 100 }) end },
	{ name = "TerrainHeightmapParityTests", run = function() return require(tests.TerrainHeightmapParityTests).Run() end },
	{ name = "ChamberContentTests", run = function() return require(tests.ChamberContentTests).Run() end },
	{ name = "WorldGenerationReportTests", run = function() return require(tests.WorldGenerationReportTests).Run() end },
	{ name = "FoundationDataTests", run = function() return require(tests.FoundationDataTests).Run() end },
	{ name = "FoundationRunRulesTests", run = function() return require(tests.FoundationRunRulesTests).Run() end },
	{ name = "TutorialFoundationTests", run = function() return require(tests.TutorialFoundationTests).Run() end },
	{ name = "GeneratorRevealRulesTests", run = function() return require(tests.GeneratorRevealRulesTests).Run() end },
}
local job = {
	status = "Running",
	current = "",
	startedAt = os.clock(),
	elapsedSeconds = 0,
	results = {},
	failures = {},
}
_G.__WorldgenProtectedTestLane = job
task.spawn(function()
	for _, case in cases do
		job.current = case.name
		local caseStartedAt = os.clock()
		local ok, value = xpcall(case.run, debug.traceback)
		local elapsedSeconds = os.clock() - caseStartedAt
		if ok then
			job.results[case.name] = { elapsedSeconds = elapsedSeconds, report = value }
		else
			job.failures[case.name] = { elapsedSeconds = elapsedSeconds, error = tostring(value) }
		end
	end
	job.current = ""
	job.elapsedSeconds = os.clock() - job.startedAt
	job.status = if next(job.failures) == nil then "Passed" else "Failed"
end)
return job
```

Poll without restarting the lane:

```luau
return _G.__WorldgenProtectedTestLane
```

The duplicate guard refuses to replace a running job. `MapGenerationTests.Run()`
defaults to the configured 250-seed sweep (and rejects custom sweeps below 100
seeds). It validates
determinism, versions, seeds, formations, POIs, sockets, routes, Terrain
samples, caves, decoration budgets, and exact resource allocation without
writing full Terrain. `ResourceAllocationTests.Run()` covers at least 100 seeds
as paired solo/full-crew cases, stable geography prefixes, 70/30 allocation,
fuel safety, sector distribution, Crimsonite independence, and expected
softlock failures. `TerrainHeightmapParityTests.Run()` proves exact indexed/full-
scan height and material parity, both route blend widths, route-order
independence, difficult transition slopes, and reports its benchmark rather
than treating it as a fixed performance guarantee. `ChamberContentTests.Run()`
validates the authored chamber socket/resource/decor contract.
`WorldGenerationReportTests.Run()` proves the combined runtime report's stage
aggregates, content metrics, per-level readiness, schema-2 Server Command Bar
bridge, snapshot identity, and deep immutability. It must run after `Ready`; the
module deliberately resolves the active report through the server-only bridge
when Command Bar has a separate require cache. The four existing
foundation/tutorial/reveal regression modules remain in the same protected
lane. These are nine cases total. The job records each case's exact elapsed
time and either its report or traceback without preventing later cases from
running.

### Fixed-seed Play checklist

For each required visual seed, record:

- `WorldPlayableSeconds`, `WorldReadySeconds`, slowest chunk, manifest digest,
  formation/deposit/decor/cave counts, the validated surface-decor omission
  count, and per-level readiness times;
- at least two readable natural formations from camp and a clear route home;
- distinct Level 2 ejecta, Level 3 fracture, Level 4 highland, and Level 5
  anomaly silhouettes;
- all four POIs embedded in terrain with their socket hierarchies intact;
- exactly two wide, return-readable chambers with no exposed Baseplate;
- deposits matching their visible habitats, exposed and targetable from a
  standing area;
- natural raid corridors traversable by enemies with no decor/ore/POI blockage;
- no generation, allocation, pathfinding, encounter, or publication errors;
- final lighting and each diagnostic-lighting mode; and
- desktop plus at least one compact-phone Device Emulator pass for first-person
  ore targeting and generator reveal feedback.

After source changes, run the repository's real executables where available:

```powershell
stylua --check src
rojo build default.project.json --output tmp/worldgen-v3-game.rbxlx
rojo build lobby.project.json --output tmp/worldgen-v3-lobby.rbxlx
git diff --check
```

Delete the two temporary builds after inspection. Do not commit generated place
files or `Packages`.

### Concise handoff

Before handing V3 to another developer, provide the seed/version/digest, actual
playable and ready timings, failed or skipped checks, representative screenshots
from camp through the anomaly, allocator reports for party sizes 1 and 6, and
the full runtime imported-rock summary: source/invalid, placed/Parts,
missing-category, overlap/surface rejection, and all six category counts. Include
the source-audited file ledger, removals/retirements, final generation order,
shield algorithm, six-category use, tint rule, determinism contract, and any
remaining compatibility or visual limitation. The dated 10-part structure lives
in [WORLD_GENERATION_V3_RESTART_HANDOFF.md](WORLD_GENERATION_V3_RESTART_HANDOFF.md).
Do not describe primitive geometry as final art, historical evidence as current,
or a warning target as a measured result.


## The Crashed Probe: one unhosted, ungraded level-1 site (2026-11-18)

Phase 1 of the [exploration-content spec](specs/exploration-content.md) adds a seventeenth
POI, `CrashedProbe`, the first site inside the level-1 region. It changes the POI contract in
four ways. Sources: [POICatalog](../src/shared/Config/POICatalog.luau),
[CrashedProbeConfig](../src/shared/Config/CrashedProbeConfig.luau),
[CrashedProbePlacement](../src/server/Modules/CrashedProbePlacement.luau),
[WorldManifestBuilderV3](../src/server/Modules/WorldManifestBuilderV3.luau),
[MapGenerationValidator](../src/server/Modules/MapGenerationValidator.luau).

- **On since 2026-11-18.** `CRASHED_PROBE.ENABLED` is true, so `GENERATION_VERSION` /
  `ASSET_SET_VERSION` are 16 / 9 (15 / 8 with it off, when the catalog entry is disabled and
  placement does nothing). In Studio, 2026-11-18 (Play server, fast mode, solo, seed 104729) the live world built with 17 sites, versions 16 / 9, using the installed `CrashedProbe_V3`. Sweeps and Studio results:
  [MapGenerationSystem](systems/MapGenerationSystem.md#starter-core-pinned-first-2026-11-18).
- **No host formation.** `placementRule = "CampRing"`, `hostFormationIdsByOrdinal = {}`, one
  per run, reveal level 1, no rescue. `POIAllocationRules.GetPlacementRule` tells the two kinds
  apart. `POICatalog.MAX_TOTAL` is 17. The manifest entry has no `formationId` or
  `placementSocketId`.
- **Placed by the builder, not reserved.** Once the deposits are allocated (the six-crew set,
  so every party size gets the same site) and before decor and buried supplies, it takes the
  first lattice point (13 rings x 144 angles over 80-110 studs, seeded order) that passes:
  the ring (narrowed so the footprint stays 6 studs inside the level-1 reveal and 8 studs
  outside First Contact's 40-stud deployment ring); clear of every raid corridor (footprint +
  half width + 2) and every raid group's landing lane at all five levels (footprint + 18 + 4);
  clear of deposits and protected recovery sockets (footprint + 12), and preferably of every
  other formation resource socket too (a relaxed site there must leave the six-crew allocation
  unchanged, since the allocator drops sockets near a POI), other sites (both
  footprints + 20) and decor habitats (the validator's blanket rule); the walk to the nearest
  Coal for every crew size; a footprint, sockets and entrance at most 15 degrees steep on the
  validator's base surface; a writable ring (35 degrees, writer and centred lattices); and a
  straight walk from the air's edge no steeper than 24 degrees, with a base-tank round trip
  using at most half the tank. The margins and the lesson walk are preferences: a second pass
  drops them if the first finds nothing. Decor and buried supplies then keep clear of the
  Probe like any site. A candidate's five footprint-slope samples are tried before the
  48-candidate cap on full terrain sweeps.
- **Starter rock core, pinned first** (revised 2026-11-18). Level 1 must get a complete
  starter rock core ([decision](terrain-rework-starter-coverage-decision.md)). Before the Probe
  is placed, the builder builds every complete core the level-1 rock clusters could hold,
  against the existing deposits, and measures their rocks with the categories they will publish
  with. If the Probe fits clear of all of them, decor is built as usual around the Probe (a core
  is pinned and decor rebuilt only if that decor has none); otherwise the first core that leaves
  room is pinned, or the Probe goes first and a core is built around it, and decor is built once
  with the core pinned, keeping its optional rocks and the formation's other families. If no
  core clears the deposits at all (seeds whose natural decor has none, which run the same repair
  with the Probe off), the core is pinned the repair's way (`reserveStarterRockCore`, which moves
  deposits) and the Probe placed around it; if that finds no site, the build fails and seed
  recovery takes over. This replaced the first version's retries and after-decor placement.
- **Ungraded.** `POIManifestEntry.gradesTerrain = false`: `TerrainHeightmap` gives it no pad,
  so placing it changes no height anything else was validated on. `POIRuntimePublisher` tilts
  the model to the ground's average slope across its footprint and sinks it
  `PLACEMENT.UNGRADED_POI_SINK_STUDS` (0.2).
- **Validator.** The config check accepts exactly one camp-ring type (the Probe). The manifest
  check skips host, socket and the 120-stud central exclusion for it, uses its ring instead,
  and spaces it from other sites by footprints and aprons only (not the hosted sites' 160-200
  studs). `validateCampRingPOIs` re-checks corridors, landing lanes, deposits, protected
  sockets, buried supplies, sites and habitats with no margins; decor is checked exactly by
  the existing decor rules.
- **Model.** The installed model is `CrashedProbe_V3` ([brief](assets/crashed-probe.md));
  `POIAssetRegistry` builds a code placeholder (`CrashedProbe_Placeholder`) only while no
  `CrashedProbe_*` Model is installed. With the Probe on, `GENERATION_VERSION` 15 to 16 and
  `ASSET_SET_VERSION` 8 to 9.
- **Evidence:** offline sweeps in
  [MapGenerationSystem](systems/MapGenerationSystem.md#offline-seed-sweep-2026-11-18)
  (first version: 8 seeds broken) and
  [after the fix](systems/MapGenerationSystem.md#starter-core-pinned-first-2026-11-18)
  (2026-11-18: 0 new failures; flag-off digests match HEAD). Studio checks: `MapGenerationTests` and
  `tools/terrain-rework/chunk5-seed-sweep.luau` now cover the Probe (verify: not run).

## The Lava Tube and the Alien Nest: two hosted sites on shared hosts (2026-11-20)

Step 3 of the [exploration phase 2 spec](specs/exploration-phase-2.md) adds two POI types,
`LavaTube` (level 3) and `AlienNest` (level 4), one each per run, behind
`ExplorationPhase2Config.SITES_ENABLED` (off). Sources:
[ExplorationPhase2Config](../src/shared/Config/ExplorationPhase2Config.luau),
[POICatalog](../src/shared/Config/POICatalog.luau),
[WorldManifestBuilderV3](../src/server/Modules/WorldManifestBuilderV3.luau),
[MapGenerationValidator](../src/server/Modules/MapGenerationValidator.luau),
[POIPlaceholderLayout](../src/shared/Modules/POIPlaceholderLayout.luau). It changes the POI
contract in three ways:

- **Host formations may be shared between types.** A hosted type still names one host Major per
  ordinal, but two types may now name the same Major: the tube shares `BrokenBasaltEscarpment`
  with the second Abandoned Drill Site, and the nest shares `HighlandCentralPeakCrater` with the
  second and fourth Rover Convoy Wrecks. The builder reserves a shared host's sites type by type
  in `POIS.ORDER`, each under the normal host search, spacing, graded-pad and decor-witness rules
  against the sites before it; a candidate fails if any of them does not fit. The config rule
  refusing a shared host is gone.
- **New types go last in `POIS.ORDER`**, so switching them off leaves every other type's order
  index, reservation order and publication order unchanged. With the flag off a disabled type
  names no host (`hostFormationIdsByOrdinal = {}`) and has count 0, and the world is generation
  16 / asset set 9; on, generation 17 / asset set 10 and `MAX_TOTAL` 19.
- **Generic code-built placeholders.** A type with `codeBuiltPlaceholder = true` and an entry in
  `POIAssetRegistry`'s `PLACEHOLDER_FACTORIES` gets a Model built from a
  `ExplorationPhase2Config.Placeholder` table (`POIPlaceholderModelFactory`) while no
  `<POIId>_*` Model is installed. `POIPlaceholderLayout.Check` applies the prefab contract's
  bounds, the required sockets, a 3D cache keep-out at `Loot_01` (a floor under the cache or a
  roof over it is allowed) and the 40-part / 40-collider budget of
  [POI V4](assets/poi-v4.md). Both placeholders publish their gameplay sockets in the optional
  `GameplaySockets` folder (tube: `Ore_01`..`Ore_06`, `AirPocket`; nest: `Core`,
  `Guard_01`..`Guard_03`, `Drop_01`..`Drop_04`), which the registry bounds-checks but does not
  put in the asset metadata.

Both content profiles are empty until steps 4 and 5. The tube's walls, floor and roof stand inside
its footprint, where the graded pad is flat, so no Terrain reaches the interior (Studio, seed 104729: none
at 300 points inside). Evidence: [MapGenerationSystem](systems/MapGenerationSystem.md#the-lava-tube-and-the-alien-nest-2026-11-20).

Related system notes: [MapGenerationSystem](systems/MapGenerationSystem.md), [MapRevealSystem](systems/MapRevealSystem.md), [POIEncounterSystem](systems/POIEncounterSystem.md), [POILootSystem](systems/POILootSystem.md), [OreSpawner](systems/OreSpawner.md), [OutcropSystem](systems/OutcropSystem.md), [RescueSystem](systems/RescueSystem.md).
