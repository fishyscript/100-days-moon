# World Generation QA Record

Last updated: 2026-09-19
Game place: `Game`, PlaceId `114300851838412`, GameId `10474440707`
Canonical seed: `104729`
Historical measured baseline: generation `3`, asset set `2`
Current source: generation `7`, asset set `3`

## Acceptance status

The digest `6eaee2e5`, timing tables, 125-deposit audit, and representative Play
matrix below are historical generation-3 / asset-set-2 measurements. They must
not be presented as current generation-7 evidence. Generation-5 and generation-6
gates are recorded in their own dated sections as historical provenance; no
historical timing, count, or visual result is transplanted into the
current-source section.

The historical generation-3 lane was **not a complete visual acceptance pass**.
Initial capture paths wedged, and the terminal Windows, Roblox `CaptureService`,
and `StudioCaptureService` investigation found no targetable or extractable
image path. Earlier desktop and phone sessions exposed a `1x1` viewport, but the
final iPhone controller pass acquired a physical node and proved touch-mode
interaction readiness at 749x361. A subsequent instance-targeted action on the
real authored MineButton passed its `Activated` -> controller -> server path
with Touch still preferred. The final published-node audit passed its
conservative exposure/contact/query/line-of-sight checks. Rendered traversal was
the remaining gap in that evidence era. Generation 7 additionally requires the
fresh source gates and Play evidence tracked below. None of these limitations
may be reinterpreted as passes.

## Generation 7 placement-resilience repair - 2026-09-19

Generation `7` separates optional visual-quality targets from the hard safety
rules that make a manifest playable. Any formation, including a POI or cave
host, may omit its local surface cluster with one digest-covered reason:
`ResourceClearanceOccluded`, `PlacementConstraints`, or
`SelectionConstraints`. The resource-clearance reason retains its exact blocked
prefix and source-socket certificate. Every omission requires zero local surface
clusters and zero decoration sockets, but no same-level or external-family
presence is a hard requirement. More than seven records or ratio `0.16` sets
`surfaceDecorOmissionsWithinTarget = false` and emits a runtime warning instead
of aborting generation.

Required formation coverage may similarly borrow beyond a family's
`maximumMapParts` visual target and beyond the global `690-900` density target.
The deterministic fallback selects only the minimum required semantic prefix.
It remains bounded by each physical/stamp safety rule, the imported-rock surface
ceiling of 1,110 parts, and the 1,200-part combined hard ceiling, which reserves
90 parts for `IndustrialDebris`. The validator reports
`decorationFamiliesWithinTarget` and `decorationWithinTarget`; target misses warn
at runtime, while a hard-ceiling or safety violation still fails closed.
Ordinary density fill still stops at its configured quality target.

The expected Terrain-stamp families, all four generic rock assemblies, one Tall
Sightline, and surface decoration in every reveal level are also warning-only
quality targets. Emitted cluster geometry, exact categories and recipes,
resources, POIs, routes, slope/spacing clearances, per-cluster placement maxima,
and a maximum of one Sightline remain fatal contracts.

`ImportedRockPublisher.PreflightBudget` now runs before any Terrain mutation.
It resolves the exact deterministic source for each manifest rock, counts all
authored BaseParts plus a generated simplified proxy where applicable, and
fails before publication if a source exceeds its per-placement budget, the map
would exceed 420 imported instances, or exact imported publication would exceed
1,110 parts. The 90-part debris reserve keeps the combined hard ceiling at
1,200.

Three exact seeds protect the failure paths:

- Seed `151091449` reproduces the published eighth certified omission at
  `L5_FracturedRidge_01`. Current focused proof built digest `1817cda6` with
  eight omissions, 730 estimated decor parts, 181 imported instances, and 189
  exact published parts; the focused manifest, sampler, and source-budget checks
  passed.
- Seed `12` protects the two Level 1 teaching formations. Required Level 1
  Medium slots use 128 seeded attempts, then a deterministic five-radial by
  72-angle by two-profile by eight-yaw lattice that applies the identical
  safety gates. The normal targeted manifest built with digest `40a470f2`, six
  omissions, 730 estimated decor parts, 181 imported instances, and 190 exact
  published parts. A forced-lattice run built digest `213b2230` with seven
  omissions in roughly 26.54 seconds; an earlier repeat matched deterministically.
- Seed `71` protects required coverage when every safe candidate would exceed a
  family target. Current focused proof built with digest `10d4d644`, four
  omissions, 730 estimated decor parts, 180 imported instances, and 184 exact
  published parts. It reported the expected six-part `RegolithBoulders`
  family-target overage while remaining below the hard ceilings.

Focused current-source tests passed. The final-source representative sweep then
passed all 18 configured seeds in 165.69 seconds. Every seed passed
`ValidateManifest` and the actual `ImportedRockPublisher.PreflightBudget`, and
every seed retained the expected Terrain-stamp families, all four generic rock
assemblies, one Tall Sightline, and surface decoration in every reveal level.
Authored Game Play, rendered traversal, mobile checks, and published-game
validation remain pending.

The current representative set is `104729`, `151091449`, `528065038`,
`8675309`, `31415926`, `16180339`, `2147483629`, `2`, `10`, `12`, `18`, `23`,
`25`, `35`, `51`, `59`, `66`, and `71`.

## Generation 6 decor-failure repair - 2026-08-14

Seed `528065038` exposed a resource-occluded surface-decor certificate hole and
atomic family-budget fragmentation. The source now recovers complete
resource-blind semantic prefixes that are actually clear, accepts an exact
resource blocker on any certified placement using that ordinal's radius, and
normalizes `CraterRimOutcrops` / `RockfallClusters` caps to `72 / 108` without
changing their combined allowance. A disposable Edit-mode build using the
repo-owned synthetic center and stable six-direction fixture passed `Build()`
plus `ValidateManifest()` for seed `528065038`: digest `58ea5f39`, 48 clusters,
and four certified omissions. A disposable five-representative
`MapGenerationTests` lane including `528065038` also passed 226,080
expectations, 15 builds, 15 manifest validations, 10 party-aware digests, 202
layered overlaps, 1,313 deposits, 968 decor placements, 10 cave preflights, and
685 terrain samples in 241.13 seconds. After the final ordinal-aware forged
certificate fixture and seed-23 regression repin, an exact-source
`104729` / `23` lane passed 90,822 expectations, six builds, six manifest
validations, and 274 terrain samples in 33.68 seconds. This is focused structural
evidence, not the authored Game topology from the reported Play. The protected
generation-6
100-seed sweep and a live authored seed-`528065038` Play remain pending because
no Studio was connected to MCP during this repair.

| Acceptance area | Recorded result / evidence era |
|---|---|
| Exact-source manifest, allocation, parity, static, strict, and build gates | PASS |
| Canonical seed Play-to-`Ready` and schema-2 runtime report | PASS |
| Protected nine-case live lane | PASS, no failures |
| Level 1 to Level 2 reveal lifecycle and cleanup | PASS on desktop-shaped, iPhone, and Galaxy sessions |
| Compact-phone HUD bounds and touch bindings | PASS on iPhone 17 Pro and Samsung Galaxy A06 presets |
| Mining authority, stage replacement, cracks, and final break | PASS through the validated controller-shaped packet fallback; the new finite no-respawn policy has static/build coverage and still needs a fresh live wait-window check |
| iPhone controller target acquisition, touch aim mode, target presentation, and Mine-button readiness | PASS against a live physical node |
| Authored MineButton `Activated` -> controller -> accepted server hit under compact Touch-mode layout | PASS through one instance-targeted Studio input; not claimed as a physical touchscreen finger event |
| Published-node exposure, contact, query contract, conservative standing LOS, and chamber domain | PASS, all 125 canonical V3 deposits; zero anomalies |
| Lighting profile application and diagnostic restoration | PASS numerically |
| Final-lighting appearance, landmark readability, POI/chamber traversal, and screenshots | NOT VERIFIED; all supported read-only capture/extraction paths exhausted without an image |
| Historical generation-3 representative Play matrix | PASS, 15 runs / 14 distinct seeds; asset set 2; not the current configured matrix |
| Owned V3 proof/helper artifact cleanup | PASS, all named targets removed; unrelated temporary content preserved |

## Generation 5 historical validation - 2026-08-13

The v4 artifact evidence below predates the final strict scope restoration,
which returned the allocator and POI blend/resource-clearance contract to the
task-start 10/12-stud values. It remains useful provenance. Current final-source
evidence now includes the representative seven-case snapshot, focused suites,
and structural Play described below. Further rendered capture was explicitly
waived by the user because Studio's renderer remained frozen.

| Current generation-5 gate | Status on final source |
|---|---|
| Final-source seven-case generation snapshot | **PASS** - solo seeds `23/66/71/104729/8675309/31415926` plus full-crew seed `71`; every manifest built twice with recursive equality and matching digest, both manifests validated, every case passed final sampler accessibility/raid-route/slope validation, cleanup was confirmed with zero leaks, and total elapsed time was 87.0015 seconds. |
| Final-source focused suites | **PASS** - config validation, rock registry, imported-rock publisher, diagnostics publisher, seed-104729 assembly witness, and `ResourceAllocationTests.Run({ seedCount = 100 })`; cleanup confirmed. |
| Final-source live Game Play, seed `104729` | **PASS (STRUCTURAL)** - generation 5 / asset set 3 reached `Ready`, digest `08a4fcd0`; 45 formations, 126 deposits, 47 decor clusters, 158 imported rocks, all five assembly types, exactly one Tall landmark, and zero missing-category/surface/visual-envelope rejections. Latest repeat measured `Playable=10.13s`, `Ready=14.28s`, and `RockPlacement=0.0474s`; Playable emitted the configured over-10-second warning. |
| `MapGenerationTests.Run({ seedCount = 100 })` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - 100/100 seeds; 3,941,109 expectations; 300 manifest builds averaging 5.951440933 seconds, maximum 21.1987028 seconds at seed 8 / party 6; 216 manifest validations; 200 unique digests; 535,298 deep-frozen tables; 13,413 cross-party geography checks; 26,292 resource entries; 2,900 required-resource-level coverage checks; 16,741 decoration placements; 200 cave preflights; 400 host-adjacent POIs; 2,900 POI socket-safety checks; 600 POI spacing pairs; 3,745 layered-formation overlaps, 25-47 per seed; and 13,700 Terrain samples. Suite elapsed time was 1,948.3039316 seconds and enclosing-runner elapsed time was 1,948.3977175 seconds. Exact identity cleanup was confirmed with zero failures, zero leaks, and zero remaining generated baselines; the disposable Studio process exited without touching the two pre-existing Studio processes. Artifact SHA-256 `2A291A1BB339C02E8731CA3769320567F3EC2548C5363AEC79C4BACA2CCD6075`; runner SHA-256 `72D30BCB00F487FAC6BF5BF0CC48CA68F2A6F24623AF367838BC7B8B20C4169C`; retained log `tmp/final-generation-map100-v4.log` SHA-256 `89DEF98431381CD80B5AF4BC3AEBDC30AF72ECD30883236A8D3D6883EF6A1E10`. The configured sweep includes all 16 representative seeds before its remaining deterministic seeds; this is manifest/sampler coverage, not a 16-seed Play matrix. |
| Disposable seven-case generation snapshot | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - seeds `23/66/71/104729/8675309/31415926` at solo demand plus seed `71` at full-crew demand; 14 builds in seven repeat pairs were recursively equal, both manifests per case validated, every case passed sampler validation, and cleanup was confirmed. Total elapsed time was 112.874 seconds. Solo digests were `6f77af82/377936e1/11e03958/742d8336/6f726fcd/00502436`; seed-71 full-crew digest was `6a1e1bea`. |
| `ResourceAllocationTests.Run({ seedCount = 100 })` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - 100 solo/full-crew pairs, 206 allocations, 26,429 resources, three determinism cases, 12,414 geography comparisons, two intended softlock failures, and two guaranteed-radius boundary cases in 16.180 seconds; enclosing runner cleanup confirmed. |
| `ShieldBoundaryTerrainTests.Run()` and `TerrainHeightmapParityTests.Run()` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - shield: five levels, 9,264 samples, 33 near-zero arc samples, maximum pass/profile slopes 16.419804/9.453048 degrees. Parity: 8,260 parity checks, 10 dual-blend checks, two route-order checks, and a 4,225-coordinate benchmark at 9.84x for that run only. |
| `RockAssetRegistryTests.Run()` and `ImportedRockPublisherTests.Run()` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - registry: 76 expectations across six categories, four registered and eight rejected synthetic assets. Publisher: 161 expectations, four published assets, four deterministic comparisons, one overlap rejection, four visual-envelope rejections, and cleanup confirmed. |
| `GeneratorRevealRulesTests.Run()` and `LevelBoundaryRulesTests.Run()` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - 23 reveal-presentation cases and 19 containment cases. |
| Scoped StyLua, targeted anchor/certificate static review, both Rojo builds, and `git diff --check` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** - game SHA-256 `2A291A1BB339C02E8731CA3769320567F3EC2548C5363AEC79C4BACA2CCD6075`; lobby SHA-256 `A6E27FC62430CFD778805F7EB480F21E09BD1D8342517FBEA880E1F61468BC11`. The review included strict optional-omission narrowing and then-current digest pins. |
| Current Game Play for canonical seed 104729 and the required representative follow-ups | **PRE-RESTORATION CANONICAL PASS; RERUN AND REPRESENTATIVE FOLLOW-UPS PENDING** - the live authored Game Play reached `Ready` on generation 5 / asset set 3 with digest `7999961a`, party size 1, and the exact timings, manifest counts, publication metrics, and structural audit recorded below. The correct Game Studio/Rojo source was live-current for that pre-restoration pass; no save or publish occurred. |
| Rendered camp-to-Level-5 traversal, shield-pass visibility, POI access, rock tint/burial/collision, and screenshots | **LIMITATION ACCEPTED / USER-WAIVED 2026-08-13** - all supported non-interactive routes were exhausted. Studio MCP capture hung; legacy/GDI and `PrintWindow` captures returned a dark initial camp frame, stale copies of it, or black GPU frames; Computer Use could not obtain a targetable Studio window; and corrected disposable `StudioCaptureService` PNG probes reported `CanCaptureScreenshot() == false` and returned `nil`. Structural Play inspection remains recorded, but no camera-responsive acceptance set exists. The user explicitly asked to wrap up without further visual capture because Studio remained frozen. |

### Canonical generation-5 Game Play and structural audit (pre-restoration)

The live authored Game Play used canonical seed `104729`, resolved generation 5
/ asset set 3, digest `7999961a`, and party size 1. The correct Game Studio and
Rojo source were live-current for that pre-restoration pass. The session reached
`Ready`; no place save or publish occurred. These measurements require a rerun
on final restored source.

| Canonical manifest/runtime field | Measured value |
|---|---:|
| Formations / POIs / caves | 45 / 4 / 2 |
| Deposits / total yield | 128 / 284 |
| Guaranteed / Bonus yield | 195 / 89 |
| Decor clusters / chunks | 50 / 324 |
| `Playable` | 10.7601361 seconds; emitted the over-10-second target warning |
| Total to `Ready` | 14.2040182 seconds |
| Slowest chunk | 0.0580374 seconds |

| Timed generation stage | Seconds |
|---|---:|
| `ManifestComputation` | 4.2201705 |
| `ManifestValidation` | 0.8246 |
| `HeightCalculation` | 2.3749 |
| `TerrainWriting` | 0.2854 |
| `DecorationCreation` | 0.0348 |
| `RockPlacement` | 0.0333 |
| `ResourcePlacement` | 0.0657 |
| `POICreation` | 0.0083 |

Level readiness was `10.72116 / 10.75964 / 11.61296 / 12.32481 / 13.69808`
seconds for Levels 1-5 respectively.

The imported-rock report found 46 sources, zero invalid sources, source
signature `843b7400`, 128 placed assets, and 138 BaseParts. Rejections were 28
overlap, zero surface, and zero visual-envelope, with zero missing-category
skips. Placed-category counts were `Formation_Low = 13`,
`Formation_Medium = 10`, `Formation_Tall = 0`, `Loose_Small = 55`,
`Loose_Medium = 38`, and `Loose_Upright = 12`.

The live read-only structural audit found 128 visible MeshParts and zero visible
primitive Parts under `ImportedRocks`, plus 10 invisible proxies. Zero visible
parts had `CanCollide` or `CanQuery` enabled. Raycast checks found zero floating
or fully buried rocks, zero missing Terrain hits, and positive visual radii on
every placed rock. `FogBoundary` contained 128 fog Parts in four 32-Part bands
at transparency `0.8 / 0.6 / 0.4 / 0.2`, plus 32 player-only collider Parts;
there were zero visible `RockWall` Parts. `Workspace.GameMap.Generated` contained
only `POIs` and `Decor`.

This structural audit proves instance, collision/query, Terrain-contact, radius,
and hierarchy contracts. It is not a substitute for rendered image review.
During this current generation-5 attempt Studio MCP capture hung, legacy/GDI
and `PrintWindow` captures returned a dark initial camp frame, stale copies, or
black GPU frames, and Computer Use
could not obtain an approved targetable Studio window. Corrected disposable
`StudioCaptureService` probes used `Format = PNG`, polled for 10.035 seconds,
reported `CanCaptureScreenshot() == false`, and returned `nil`; the permission
request API was intentionally not called because it prompts the user. The
initial camp frame cannot establish rock, POI, shield-pass, or Level-2-to-5
composition; no rendered visual approval is claimed. The temporary Play session was stopped and
the authored Studio returned to Edit without a save or publish.

The four-POI catalog is independently established as a pre-pass baseline: the
2026-08-09/10 generation-3 handoff records the same four named V3 POIs and a
canonical manifest count of four, before the current master brief was created.
This proves that the current pass preserved the catalog rather than adding the
fourth POI merely because the dirty worktree differs from stale `HEAD`. It does
not prove rendered current-generation POI access, embedding, sightlines, or
scripted-location behavior; those remain part of the visual traversal gate.

The current manifest contract normally publishes a formation-local surface
cluster, but that content is optional on every formation, including POI and cave
hosts. When safe local content cannot be emitted, the builder records
`PlacementConstraints` or `SelectionConstraints`. When a protected resource is
the blocker, it records `ResourceClearanceOccluded` with a resource-blind
required prefix and the first exact `witnessBlockerSourceSocketId`. Validation
deterministically replays maximum-party resource allocation plus targeted
protected sockets, resolves that exact source ID, and requires it to intersect
at least one certified placement using that ordinal's influence radius. It also
validates every certificate placement's mode, finite transform, family
scale/variant, spacing, reveal band, camp, route, and POI clearances; sampler
validation rechecks the pre-decoration surface and slope.

The witness root must remain in the exact formation anchor domain used by the
builder: radial socket/fallback extent for circular formations, or the union of
the `0.96` local fallback box and the narrow configured linear edge-socket band.
The shared predicate uses the audited `0.01`-stud position tolerance needed for
Roblox `Vector2` round-trip precision, while config validation rejects a
tolerance of `0.1` studs or greater. Remote outer corners remain outside the
domain. An omitted formation must expose zero surface clusters and zero
decoration sockets. Resource selection, demand, positions, yield, and mining
rewards remain untouched.

The configured omission targets are exactly seven formations and ratio `0.16`;
tests pin both values. No same-level or external-family coverage is needed to
make an omission valid. The validator reports those coverage goals together
with the 690-900 estimated-part range, Terrain-stamp family coverage, all four
generic rock assemblies, one Tall Sightline, and per-level surface decoration as
visual-quality targets. Target misses warn and continue. Emitted imported rocks
still retain the full configured pivot-to-visible-envelope clearance even when
their collision class is `None`; invalid recipes, unsafe placement, more than
one Sightline, or hard-budget violations fail closed.

At publication time, the aligned and scaled clone is measured from the manifest
placement point to the farthest visible MeshPart bound, including authored pivot
translation, rotation, and tilt. A clone beyond its category's configured visual
envelope is destroyed before overlap registration or burial and increments
`VisualEnvelopeRejectedCount`; accepted instances retain both
`RockVisualFootprintRadius` and the separation-adjusted `RockFootprintRadius`.
The focused v4 publisher suite proved this guard and its deterministic/reused
metrics. The canonical Play recorded zero runtime visual-envelope rejections;
each representative follow-up must record the same publication metric set.

The live Edit-place registry audit found 46 valid imported sources, zero invalid
sources, and source signature `843b7400`: `Formation_Low = 7`,
`Formation_Medium = 3`, `Formation_Tall = 4`, `Loose_Small = 10`,
`Loose_Medium = 7`, and `Loose_Upright = 15`. These are source-library counts,
not generated instances. A generation-6 Ready log must separately record source
and invalid counts, total placed assets and BaseParts, missing-category skips,
overlap, surface, and visual-envelope rejections, all six placed-category
counts, Terrain time, and rock-placement time for each accepted Play seed. The
canonical report above now supplies those values; representative follow-ups must
still do so independently.

The then-current configured representative set had 17 distinct seeds: `104729`,
`528065038`, `8675309`, `31415926`, `16180339`, `2147483629`, `2`, `10`, `12`,
`18`, `23`, `25`, `35`, `51`, `59`, `66`, and `71`. The historical matrix later
in this file contains 15 runs over 14 distinct seeds and is not a generation-6
matrix.

## Historical pre-migration automated gameplay gates

These standalone gates established the gameplay-generation baseline before the
persistent authored-template migration. The migration did not change placement
selection, but the rows are retained as historical evidence rather than labeled
as proof of the final registry-validation source.

| Gate | Result |
|---|---|
| `MapGenerationTests.Run({ seedCount = 100 })` | PASS, 100/100 seeds; 1,409,206 expectations; 300 builds averaging 2.014 seconds, maximum 3.293 seconds at seed 36 party 1; 200 unique digests; 214 sampler validations; 26,257 resources; 2,900 required-level coverage proofs; 16,453 decor placements; 200 caves; 400 host-adjacent POIs; 2,900 socket checks; 600 spacing pairs; 3,596 layered overlaps; 13,700 Terrain samples; 634.08 seconds; exact cleanup confirmed. |
| `ResourceAllocationTests.Run({ seedCount = 100 })` | PASS, 100 solo/full-party seed pairs; 206 allocations; 26,431 resources; three determinism checks; 12,415 geography comparisons; two intended softlock cases; two radius-boundary cases; 13.9604 seconds; cleanup confirmed. |
| `TerrainHeightmapParityTests.Run()` | PASS on seed 104729; 8,260 fixed/random parity checks; 10 dual-blend checks; two route-order checks; difficult deep/ridge slopes of 33.672650 / 5.191616 degrees. The 4,225-sample benchmark measured 0.021458 seconds indexed versus 0.244293 seconds full scan, or 11.384x for that run only; cleanup confirmed. |
| Scoped source/static gates | PASS: scoped StyLua, `git diff --check`, default and lobby Rojo builds, and the fresh real-definition V3 strict lane. The only strict diagnostics were unrelated existing `GameConfig` RifleAlien wave-shape diagnostics near lines 1291/1294 and `CentralCampGrounding` CFrame comparison near line 60. |

The manifest sweep includes solo and six-player-equivalent allocation demand.
It also pins difficult-placement and recovery behavior, including hard Medium
quotas, POI terrain-apron clearance, shared chamber/debris projection,
decor-aware hosted-POI continuation, and the exhaustion-only route-yaw fallback.

## Historical persistent authored world-template migration

This section records the generation-3 / asset-set-2 authored-template migration.
At that checkpoint all 29 physical decor templates were active. Generation 5
still uses the eight IndustrialDebris templates, preserves but ignores the 21
primitive natural templates, and publishes natural scenery from the separate
46-source imported-rock library described in the dated section above.

The generated art baselines are now editable, persistent Studio assets rather
than a transient server library. The active Game Edit place contains four
`*_V3` POIs plus 29 physical decor Models under
`ServerStorage.Assets.POIs` and
`ServerStorage.Assets.MapDecor/{Rocks,Landmarks,Debris}`. The one-time installer
did not overwrite the three older authored `*_A` POI variants. All 33 installed
baselines carry `EditableWorldTemplate = true`, `GeneratedBaseline = true`, and
`TemplateContractVersion = 1`; none is marked as a runtime-owned map instance.

Production now builds `POIAssetRegistry` and `DecorAssetRegistry` before any
Terrain mutation, then passes the persistent template maps to the existing
publishers. Missing/invalid assets fail closed, source Models are cloned rather
than mutated, and the primitive factory is no longer a startup fallback. The
registry contract rejects wrong names/families/collision classes, missing
placement roots/folders, stray geometry, over-budget BaseParts, and embedded
scripts/prompts/click detectors.

A source-fresh canonical Play on the strict authored library reached `Ready`
at seed `104729`, generation 3 / asset set 2, with the unchanged digest
`6eaee2e5`. The measured report contained 45 formations, four POIs, 125
deposits, 51 decor clusters, and a 0.0005-second `DecorAssetValidation` stage;
there were no errors. Both game/lobby Rojo builds, scoped StyLua, and scoped
`git diff --check` passed.

The post-migration registry-backed `MapGenerationTests` sweep passed 100/100
seeds with 1,409,246 expectations, 300 builds averaging 2.433542 seconds and a
maximum of 8.014708 seconds at seed `8675309` / party 6, 200 unique digests,
214 sampler validations, 26,257 resource entries, 2,900 required-level proofs,
16,453 decor placements, 200 caves, 400 host-adjacent POIs, 2,900 POI socket
checks, 600 POI spacing pairs, 3,596 layered overlaps, and 13,700 Terrain
samples in 769.955381 seconds (770.010621 seconds for the asynchronous job).
That sweep proves the persistent-registry runtime migration, but it preceded the
final schema-only hardening for decor pivot/scale and POI geometry/physics.
Against the final hardened source, a fresh canonical Play reached `Ready` with
unchanged digest `6eaee2e5`; the complete seven-variant POI and 29-template decor
registries validated, cloned negative probes rejected unsafe POI visual and
collider physics, rotated out-of-envelope geometry, reserved reveal state,
optional-marker physics/bounds, nested marker descendants, decor pivot offset,
and noncanonical decor scale, and the installer rejected a Play-mode call. A
separate post-migration `ChamberContentTests` run passed 266
expectations, two caves, three embedded
sockets/resources, two retained surface guarantees, eight industrial-debris
placements, and two support frames. Final library validation reported seven
total POI variants, 29 physical decor templates, 33 generated editable
baselines, and zero runtime-owned source Models.

## Historical generation-3 protected live regression lane

The sequential nine-case lane finished in 669.114333 seconds with no failures.
It ran after a normal canonical world reached `Ready` and left the final
V3/hot/backups cleanup counts at zero.

| Case | Result | Elapsed |
|---|---|---:|
| `MapGenerationTests` | PASS, 100 seeds; same exact-source aggregate contract | 652.786 s |
| `ResourceAllocationTests` | PASS | 13.064814 s |
| `TerrainHeightmapParityTests` | PASS; indexed/full-scan parity and route-blend coverage | 1.206241 s |
| `ChamberContentTests` | PASS, 266 expectations; two caves, three sockets/resources, two surface guarantees, eight debris placements, and two frames | 1.989502 s |
| `WorldGenerationReportTests` | PASS, 222 cases | 0.060531 s |
| `FoundationDataTests` | PASS | 0.0009115 s |
| `FoundationRunRulesTests` | PASS | 0.0020141 s |
| `TutorialFoundationTests` | PASS | 0.0035823 s |
| `GeneratorRevealRulesTests` | PASS | 0.0004096 s |

The report test intentionally exercised and logged rejection of an invalid
bridge argument. A LoadingScreen failsafe warning also appeared. Neither was a
test failure. The fresh canonical startup contained no errors; its only normal
warnings were the absent owned opening and first-contact audio hooks.

## Historical generation-3 canonical Play and runtime report

A fresh seed-104729 Game server reached `Ready` with this authoritative
schema-2 report:

| Metric | Measured value |
|---|---:|
| Requested/resolved seed | `104729` / `104729` |
| Manifest digest | `6eaee2e5` |
| Party size | 1 |
| `Playable` | 5.759315 s |
| `Ready` / total | 9.101912 s |
| Slowest Terrain chunk | 0.052413 s |
| Level 1 ready | 5.727139 s |
| Level 2 ready | 5.759288 s |
| Level 3 ready | 6.820641 s |
| Level 4 ready | 7.422667 s |
| Level 5 ready | 8.583382 s |

The measured `Playable`, `Ready`, and slowest-chunk values are inside the
current Studio warning targets of 10 seconds, 22 seconds, and 0.1 seconds.

### Manifest statistics and resource distribution

| Content | Canonical value |
|---|---:|
| Formations | 45 total: 8 major / 37 medium |
| POIs | 4 |
| Caves | 2 |
| Resource deposits | 125 |
| Resource yield | 283 total: 195 guaranteed / 88 bonus |
| Decoration clusters / instances | 51 / 165 |
| Estimated physical decor parts | 640 |
| Baked Terrain stamps | 5 |
| Raid routes | 6 |

The guaranteed yield ratio was 195/283, approximately 68.9%, inside the
configured 65-75% allocation target. The many-seed source gates, rather than
this one runtime sample alone, prove every declared new and continuing
resource-level pair, solo/full-party demand, sector distribution, oxygen-safe
progression, and Crimsonite independence.

### Authored rescue-template validation

The live authored `ServerStorage.Assets.RescueAstronautTemplate` was inspected
without mutation. It is a valid modern AnimationConstraint R15 rig: 20 direct
children / 224 descendants, an R15 Humanoid with Animator, all 16 standard
direct body parts, 18 BaseParts, zero anchored parts, zero scripts, 53
attachments, 15 enabled kinematic AnimationConstraints covering the intended
body chain, and two prop welds. The constraint graph reached all 18/18
BaseParts. A Motor6D-only validator or rig rewrite is therefore neither needed
nor authorized.

## Historical generation-3 lighting diagnostics

All four configured modes were applied live, inspected numerically, and then
restored through a guarded cleanup path. `WorldDiagnosticMode` returned to
`Normal` with diagnostics disabled.

| Mode | Measured state |
|---|---|
| `Normal` | Brightness 1.25; ExposureCompensation 0.03; Ambient RGB 58/64/78; OutdoorAmbient RGB 76/84/101; Atmosphere density 0.34; ColorCorrection, Bloom, and SunRays enabled. |
| `NeutralTerrain` | Brightness 2; ExposureCompensation 0; Ambient approximately 0.376/0.376/0.376; OutdoorAmbient approximately 0.502/0.502/0.502; Atmosphere density 0. |
| `NoAtmosphere` | Final lighting retained with Atmosphere density 0. |
| `NoPostProcessing` | Final lighting/atmosphere retained with the owned post-processing effects disabled. |

This proves profile application, ownership, and restoration. It does not prove
the subjective final-lighting appearance because no final screenshot or usable
visual capture was available.

## Historical generation-3 generator reveal QA

The client-local Level 1 to Level 2 presentation passed on the canonical run
and was repeated under both phone presets.

- The temporary reveal folder contained 18 direct BaseParts, was locally owned,
  had one emitter, and had zero unsafe physics parts.
- Thirty-two owned fog parts were hidden during the reveal.
- After 3.15 seconds the temporary folder was gone, fog modifiers were zero,
  and the original reveal level, radius, and readiness state had been restored.
- The iPhone and Galaxy runs produced the same bounded creation and exact
  cleanup result.

The optional reveal audio seam was absent, matching the startup warning; visual
presentation continued without it.

## Historical generation-3 compact-phone QA

Both device sessions started fresh on seed 104729, reached `Ready`, reported
Touch as the preferred input, exercised the reveal cleanup above, and stopped
cleanly.

| Preset | Studio preset size | Measured logical viewport | Runtime result | HUD result |
|---|---:|---:|---|---|
| iPhone 17 Pro, LandscapeLeft, FitToWindow | 874x402 | 873x401 | Digest `6eaee2e5`; `Playable` 5.728 s; `Ready` 8.767 s | Responsive layout ready; compact landscape true; `MissionControl` layout `CompactTouch`, scale 1; five visible buttons, minimum 44 px, no overlap or overflow. |
| Samsung Galaxy A06, LandscapeLeft, FitToWindow | 800x360 | 799x359 | Digest `6eaee2e5`; `Playable` 6.0457 s; `Ready` 9.0888 s | Responsive layout ready; compact landscape true; `MissionControl` layout `CompactTouch`, scale 1; five visible buttons, minimum 44 px, no overlap or overflow. |

After the Pickaxe was equipped, the initial iPhone Mine button was visible and
active. The Mine button exposed both `MissionControlPressBound = true` and
`PrimaryInteractInputBound = true`; the Galaxy session also confirmed those
bindings. Those initial sessions still reported a `1x1` viewport and could not
refresh a target. The final iPhone pass below supersedes that targetability gap,
and the subsequent authored-button pass closes the activation path.

### Final iPhone target-acquisition pass

A fresh canonical iPhone 17 Pro session used the 874x402 LandscapeLeft /
FitToWindow preset and exposed a 749x361 Play viewport. The world reached
`Ready` with diagnostics disabled and `WorldDiagnosticMode = "Normal"`.
PreferredInput remained Touch and `TouchEnabled` was true.

Natural navigation took 3.9 seconds to reach the Large Level 1 Surface Iron
deposit `Resource-G-6461cc9e`. Its health was 75, center distance was 6.90328
studs, and target radius was 5.088701 studs. `VirtualUser` key 1 equipped the
Pickaxe in Slot 1 without changing PreferredInput away from Touch.

A temporary camera-only render lock, fully restored afterward, projected the
target on-screen at (374.5, 180.5) with depth 7.6669. The real
`LocalMiningPresentation.MiningTarget` was enabled and its Adornee matched the
expected NodeId. The authored MineButton was visible and active, had
`PrimaryInteractInputBound = true`, displayed `MINE`, occupied position
(376.5, 211) with size 96x44 entirely inside the viewport, and used the exact
configured ready background.

One bounded `VirtualUser` `MoveMouse` plus `Button1Down`/`Button1Up` sequence
returned at the button center (424.5, 233), but node health remained 75. It was
not retried. Coordinate injection is not equivalent to a Device Simulator
touch, so this is a PASS for controller target acquisition, touch aim mode,
interaction presentation, and targetability. It did not verify activation in
that attempt. No remotes, signals, controller internals, or gameplay attributes
were invoked or mutated.

### Final authored MineButton activation pass

A second fresh canonical iPhone 17 Pro Touch-mode Play closed the authored input
path. Natural navigation approached the Large Coal node
`Resource-G-699a2ef1` to 7.086 studs, and the Pickaxe was equipped. A temporary
camera-only lock projected the node at (374.5, 180.5) in the 749x361 viewport.

Immediately before input, the node was Large with 75 health. The real
`LocalMiningPresentation.MiningTarget` was enabled with the exact expected
Adornee. The authored MineButton was visible, active, bound, displayed `MINE`,
used the configured ready color, occupied position (376.5, 211) at size 96x44,
and `LastRejectReason` was 0.

Exactly one Studio MCP `user_mouse_input` action sent `mouseButtonClick` with
the left button and
`instance_path = LocalPlayer.PlayerGui.GameHUD.DragControls.MineButton`. It
returned Success in
0.6 seconds. After 1.5 seconds, health was 50, the stage remained Large,
`NodeId` and `DepositId` were stable, `LastRejectReason` remained 0, the exact
target highlight remained enabled, and the MineButton remained ready.

No RemoteEvent, signal, controller internal, or gameplay attribute was invoked
or mutated directly, and there was no retry. This is a PASS for the actual
authored GuiButton `Activated` -> controller -> server mining path under the
compact Touch-mode layout. PreferredInput remained Touch. The input was Studio
instance-targeted mouse injection, not a claim that a physical touchscreen
finger event was generated.

## Historical generation-3 mining lifecycle QA

The lifecycle below records the earlier renewable-node baseline. The current
finite-node policy intentionally stops after step 3: the exhausted deposit must
remain absent for the rest of the run. The former step-4 respawn result is
historical evidence, not current expected behavior.

A published Medium node with stable identity
`Resource-B-4a571ad6` was selected at approximately 4.8 studs after natural
character navigation. Client key input equipped the Pickaxe in slot 1. Exact
center-ray geometry was measured before the server-authoritative mining path
was exercised.

The first packet was rejected as `OutsideCone6` with a dot product of about
-0.994. After rotating only the character root to face the target, the dot
product was about 0.99998 and the server accepted the action. This confirms the
server continued enforcing equipment, reach, line of sight, aim cone, and
cooldown rather than accepting arbitrary client damage.

The accepted lifecycle was:

1. Medium 75 health -> 50 with crack level 1 -> 25 with crack level 2.
2. Medium stage replaced by Small at 75 health. The old instance was destroyed,
   the replacement retained the same `NodeId` and `DepositId`, and cracks reset
   to zero.
3. Small 75 health -> 50 with crack level 1 -> 25 with crack level 2 -> final
   destruction. The old instance was destroyed and no crack presentation
   remained.
4. A new instance with the same `NodeId` and `DepositId` respawned within the
   configured 45-55 second window. A later observation at 54.69 seconds found
   it at Medium 75 health with `WorldBandReady = true`.

This is a PASS for authoritative validation, damage presentation, stable-node
stage replacement, crack cleanup, exhaustion, and respawn. During this earlier
lifecycle pass, Studio's native keyboard/mouse tools stalled,
`VirtualInputManager` was capability-blocked, and the camera viewport remained
`1x1`. The fallback therefore used natural navigation and real client equip,
followed by the controller-shaped validated mining packet. The later iPhone
passes close controller acquisition, readiness, and the authored
`Activated` -> controller -> server path.

A final bounded desktop `VirtualUser` click on Slot 1 returned but did not equip
the Pickaxe. The Play session was stopped afterward. That failed Slot 1 attempt
is historical and does not supersede the later successful instance-targeted
MineButton path.

## Historical generation-3 published-node exposure and interaction audit

A fresh canonical seed-104729 Play produced digest `6eaee2e5`. The live audit
examined all 125 published V3 deposits: 122 surface and three chamber deposits,
with 74 Guaranteed and 51 Bonus allocations. It reported zero anomalies.

Every deposit had a unique, nonempty `NodeId` equal to its `DepositId`, both the
`OreNode` and `Mineable` tags, and a PrimaryPart collider. Every collider was
anchored, collidable, queryable, invisible, and not touchable. Every visible
BasePart was anchored, noncollidable, nonqueryable, and not touchable. Six
include-filtered rays, one from each signed world axis, hit every collider.

All 122 surface deposits passed these conservative final-Terrain checks:

- the visible AABB top was above the final Terrain surface;
- exact collider-bottom normal contact had a gap from 0 through only
  0.0000157284 studs;
- at least one of 16 conservative standing-head samples had line of sight while
  remaining inside mining reach plus the declared standing radius; and
- the maximum whole-visible-AABB bottom relative to Terrain was -0.0703 studs,
  so no entire visible model floated above Terrain under this bound.

All three chamber deposits were inside their exact reveal and oxygen domains,
had six studs of clear air along the outward normal, had visible-geometry voxel
occupancy below 0.5, and retained conservative approach line of sight.

This closes the canonical conservative published-node exposure, Terrain
contact, collision/query ownership, standing-candidate LOS, and chamber-domain
evidence. It does not prove rendered visibility from every possible camera or
continuous avatar pathfinding from arbitrary world positions. The schema-2
runtime report's general `NotMeasured` floating/burial fields remain truthful;
this bounded live audit is the separate measured evidence.

## Historical generation-3 representative-seed Play matrix

These 15 fresh Plays covered 14 distinct seeds, with the canonical seed repeated.
Every requested seed matched the resolved seed, and every row reported
generation 3, asset set 2, schema 2, party size 1, and
`GenerationSeconds == ReadySeconds`. There were zero errors. Timings below are
seconds. They predate the 16-seed generation-5 representative list used at that
checkpoint:
`104729`, `8675309`, `31415926`, `16180339`, `2147483629`, `2`, `10`, `12`,
`18`, `23`, `25`, `35`, `51`, `59`, `66`, and `71`.

| Run | Seed | Digest | Manifest | Playable | Ready / total | Slowest chunk | L1 / L2 / L3 / L4 / L5 readiness |
|---:|---:|---|---:|---:|---:|---:|---|
| 1 | 104729 | `6eaee2e5` | 2.1847373 | 5.9541780 | 9.0368916 | 0.1277624 | 5.9226566 / 5.9541595 / 6.6959370 / 7.4922594 / 8.5350912 |
| 2 | 8675309 | `04755da4` | 2.2819587 | 5.8263094 | 8.9633836 | 0.0994090 | 5.7857548 / 5.8262860 / 6.5762985 / 7.4159537 / 8.4593028 |
| 3 | 31415926 | `61f98ded` | 2.2248270 | 5.8985171 | 9.1476813 | 0.0989169 | 5.8712439 / 5.8984950 / 6.8222274 / 7.5241525 / 8.6396120 |
| 4 | 16180339 | `113ae64d` | 2.5763845 | 6.3169405 | 9.4849078 | 0.1088714 | 6.2860402 / 6.3169213 / 7.0491698 / 7.8919526 / 8.9596876 |
| 5 | 2147483629 | `7eb019bc` | 2.3280174 | 5.9348645 | 8.9657263 | 0.1128395 | 5.8854751 / 5.9348437 / 6.8398463 / 7.4073777 / 8.4582780 |
| 6 | 2 | `70713180` | 1.9937082 | 5.7787759 | 9.0243964 | 0.1000199 | 5.7468347 / 5.7787527 / 6.7555455 / 7.3640847 / 8.5092377 |
| 7 | 10 | `3220da8f` | 2.4093640 | 6.1292123 | 9.2277767 | 0.0894299 | 6.1018045 / 6.1291917 / 6.8538060 / 7.6650961 / 8.7249334 |
| 8 | 12 | `3653cd11` | 2.0827817 | 5.5696093 | 8.7276446 | 0.0699097 | 5.5407340 / 5.5695891 / 6.3081891 / 7.1473004 / 8.2159920 |
| 9 | 18 | `42eca497` | 1.8411833 | 5.4018377 | 8.4593339 | 0.0731400 | 5.3687785 / 5.4018169 / 6.2993807 / 6.8839694 / 7.9529839 |
| 10 | 23 | `7db5e7b3` | 1.8215584 | 5.4054736 | 8.6010917 | 0.0896209 | 5.3729677 / 5.4054514 / 6.1449447 / 7.0350482 / 8.0981443 |
| 11 | 25 | `01e8da35` | 2.3037320 | 5.8679006 | 9.1401120 | 0.0808114 | 5.8346954 / 5.8678665 / 6.9217744 / 7.5288352 / 8.6350642 |
| 12 | 35 | `07317b96` | 3.2465847 | 6.8278619 | 10.0237196 | 0.1217694 | 6.7920953 / 6.8278421 / 7.5534095 / 8.3939745 / 9.5230935 |
| 13 | 51 | `095cd954` | 1.7267310 | 5.2895675 | 8.3802590 | 0.0701650 | 5.2576032 / 5.2895477 / 6.1889695 / 6.7823380 / 7.8695086 |
| 14 | 59 | `1a28a35c` | 2.2327427 | 5.8281924 | 9.1095575 | 0.1155471 | 5.7968126 / 5.8281698 / 6.7534014 / 7.4169673 / 8.5855698 |
| 15 | 104729 repeat | `6eaee2e5` | 2.1586188 | 5.8547968 | 8.9524306 | 0.1117779 | 5.8184802 / 5.8547768 / 6.7759914 / 7.3680923 / 8.4488317 |

The first and repeated canonical runs produced the exact same digest,
`6eaee2e5`, proving runtime determinism at the same party size. Seed 59 reached
`Ready` while retaining the exhaustion-only route-yaw fallback regression;
seeds 25 and 51 covered the difficult-placement representatives.

Every run warned that the opening emergency alarm was disabled pending an
owned asset ID and that first-contact `RADIO_INTERFERENCE`, `MOTION_PING`, and
`ALIEN_SCREECH` audio was missing. Slowest-chunk warnings above the 0.1-second
target occurred for canonical first (0.1277624), seed 16180339 (0.1088714),
seed 2147483629 (0.1128395), seed 2 (0.1000199), seed 35 (0.1217694), seed 59
(0.1155471), and canonical repeat (0.1117779). These warnings did not prevent
`Ready`. The final delayed desktop smoke additionally logged the LoadingScreen
global failsafe warning.

## Historical generation-3 visual findings and limitations

Runtime evidence confirms the canonical world published 45 formations, four
POIs, two caves, 51 decor clusters, 165 decor instances, five Terrain stamps,
six routes, and 125 physical deposits. Lighting profiles and reveal effects
also applied and cleaned up correctly. These counts prove publication, not
composition quality from the player's viewpoint.

Final Studio `screen_capture` calls repeatedly wedged, and the Windows capture
fallback also timed out. Consequently, this QA record contains no valid final
screenshots and does not claim visual approval for:

- two recognizable natural formations from camp;
- distinct Level 2-5 silhouettes and a landmark-readable route home;
- all four POIs appearing naturally embedded rather than pad-like;
- both chambers being visually return-readable;
- first-person route, slope, cover, decor-clutter, and Baseplate traversal;
- ore silhouette/readability under the final grade; or
- the overall lonely lunar composition under final lighting.

### Terminal capture investigation

The final read-only capture investigation exhausted the supported paths without
producing an image:

- A disposable workspace copy of the Computer Use `@oai/sky` runtime
  initialized successfully. `list_apps` returned only three system UWP apps
  with no windows, and `list_windows` returned `[]` after the prescribed
  two-second retry and a full kernel reset/reinitialize. Roblox Studio therefore
  had no targetable Windows window through that runtime.
- In a fresh canonical camp Play, Roblox
  `CaptureService:TakeScreenshotCaptureAsync({ UICaptureMode = None })`
  succeeded in 0.3266 seconds and returned a `ScreenshotCapture` for seed
  104729, digest `6eaee2e5`, PlaceId `114300851838412`, and universe
  `10474440707`. Its `LocalId` was empty, `Content.fromObject` remained opaque,
  and reading `FilePathString` failed the `RobloxScript` capability check.
  Targeted scans found no PNG, JPG, JPEG, WebP, TMP, or other recent image file.
  No save, share, gallery, or upload path was used.
- The official in-memory transport seam itself was viable:
  `HttpService:JSONEncode(buffer.fromstring("WGV3"))` produced base64
  `V0dWMw==`, so bounded chunk transport was not the blocker. In a fresh
  canonical camp capture, `TakeScreenshotCaptureAsync` again succeeded as a
  `ScreenshotCapture`, but
  `AssetService:CreateEditableImageAsync(Content.fromObject(capture))` failed
  exactly with `Object is expected to be an EditableImage`. A
  `ScreenshotCapture` therefore could not become readable EditableImage pixels,
  leaving no pixel buffer, chunks, or PNG to transport.
- The final legacy in-memory path also failed at the temporary-texture boundary.
  In a fresh canonical camp Play, `CaptureService:CaptureScreenshot` succeeded
  and returned `rbxtemp://313`.
  `AssetService:CreateEditableImageAsync(Content.fromUri("rbxtemp://313"))`
  then failed exactly with
  `cannot currently create editable image from temporary texture id`. No pixels,
  chunks, PNG, or readable path were produced.
- `StudioCaptureService` PluginSecurity lookup and preflight succeeded in both
  Edit and a fresh Play, but `CanCaptureScreenshot()` returned `false` in both
  modes. `CaptureScreenshot` and `GetBuffer` therefore offered no usable path.

`_G.__WGV3CapturePixels` and `_G.__WGV3CaptureMetadata` were cleared. The camera
was restored, Play was stopped, and the correct Game/Edit, seed override, and
diagnostic state were verified twice afterward. No upload, save, share, gallery,
prompt, settings, temporary-file, or source path was used. The `rbxtemp://`
failure closes the last safe in-memory extraction path. Visual acceptance
remains **not verified** after every supported read-only extraction path. This
is a tool/environment blocker, not a visual pass or fail. The remaining visual
questions require a human/local Studio walkthrough or a future environment with
a targetable viewport.

The canonical published-node audit proves the bounded physical exposure and
standing-candidate checks described above. It does not convert those geometric
checks into rendered visual approval or continuous pathfinding proof.

## Historical final Studio state

The final `Game` session remained selected at PlaceId `114300851838412` and was
verified in Edit mode twice. Play was stopped. `WorldSeedOverride` was the
numeric value `104729`, diagnostics were disabled, and
`WorldDiagnosticMode = "Normal"`.

The final iPhone activation pass restored the camera to `Custom` with the
Humanoid as `CameraSubject` before Play stopped.

The Device Simulator was restored to `average_laptop` / Average Laptop at
1366x768 with FitToWindow. The desktop smoke reported Touch disabled,
keyboard/mouse enabled, responsive layout ready, compact layout false, and the
Mine button hidden. The orientation getter reported `LandscapeLeft`; no desktop
orientation setter was needed. Client MCP still reported a `1x1` camera
viewport, and the terminal investigation produced no extractable image, so this
desktop-state proof does not remove the rendered visual limitation above.

## Historical owned artifact cleanup

Final cleanup removed only artifacts created for this V3 work:

- the 19 original owned WorldGen files, totaling 58,289,596 bytes, including
  the baseline/progress/integration/current builds, isolated runner and
  sourcemaps, map-host, map-final, reservation-final, slope-aware, and recovery
  proof families;
- 11 late-owned V3 build/sourcemap files, totaling 30,327,891 bytes, from the
  `cave-projection`, `codex-p1`, `codex-p1-typefix`, and `recovery-final3`
  proof families; and
- the disposable `tmp/codex-cua-node-modules` package directory, totaling
  10,451,067 bytes.

The deleted scope totaled 99,068,554 bytes, approximately 94.48 MiB. A copied
`codex-computer-use.exe` process left by the failed Computer Use fallback was
verified against its exact path and stopped before its directory was removed.
All named targets were confirmed absent afterward.

The terminal capture investigation created a second disposable Computer Use
workspace copy. Its owned process was exact-path verified and stopped, then all
309 files / 10,451,153 bytes were removed and confirmed absent. Across both
cleanup passes, 109,519,707 owned bytes, approximately 104.45 MiB, were removed.
The earlier 99,068,554-byte / 94.48-MiB cleanup remains the first-pass record;
it is not replaced by the combined total. Unrelated `tmp` artifacts and the
user's dirty worktree were preserved throughout.

## Remaining art and audio dependencies

The complete replacement contract remains in
[WorldAssetManifest.md](WorldAssetManifest.md). The active natural path now uses
the imported mesh library; POIs and IndustrialDebris retain playtest-ready
primitive baselines, and ore remains existing authored art. None is claimed as
final shipped art. The highest-value remaining work is:

- final mesh/texture passes for all four primitive POIs, with the Crimson
  anomaly's mesh, texture, and effect treatment the highest priority;
- rendered composition, tint, burial, and collision approval for the active
  imported natural-rock library, plus a final mesh/texture pass for authored
  IndustrialDebris;
- final authored visual polish for all nine ore families, especially
  Crimsonite, while preserving node pivots, colliders, attributes, and the
  `Rosalight` compatibility alias;
- authored crack treatment to replace the current primitive damage bars;
- owned/licensed Studio bindings for rock, metal, crystal, deposit-break, and
  optional generator-reveal sounds, whose live IDs/licenses/properties remain
  unmeasured;
- optional runtime hookups plus approved audio for rich-deposit impact, ore
  discovery, distant lunar rumble, drill-site ambience, and Crimson-anomaly
  ambience.

No fabricated asset ID was introduced.

## Remaining acceptance work

1. Run proportionate generation-7 Game Play follow-ups to
   `Ready`, recording the exact timing, imported-rock publication, rejection,
   category, quality-target, and omission metrics named in the current-source
   section. Canonical seed `104729` must also run on the exact final source;
   historical canonical results do not satisfy this gate.
2. Complete a real Studio visual walkthrough from camp through Levels 2-5,
   every POI, both chambers, and representative raid routes. Supported read-only
   capture/extraction is exhausted in the current environment, so this requires
   a human/local viewport or a future targetable capture environment.


Related system notes: [MapGenerationSystem](systems/MapGenerationSystem.md), [MapRevealSystem](systems/MapRevealSystem.md), [WorldLightingSystem](systems/WorldLightingSystem.md).
