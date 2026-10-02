# World Generation V3 - Codex Restart Handoff

Last updated: 2026-09-19
Repository: `C:\Users\sreek\100-days-moon`
Branch: `main`
Active goal: finish, validate, and document the generation-7 terrain,
shield-boundary, and imported-rock overhaul.

This file is the exact continuation boundary requested before a computer
restart. The current source contract and remaining order come first. Numeric
digests, timings, and test results in explicitly historical sections predate the
latest composition and POI-reservation work and are not current proof.

## Generation 7 placement-resilience fallback - 2026-09-19

Published seed `151091449` exposed a valid eighth Medium-formation surface-decor
omission at `L5_FracturedRidge_01`. The omission had a complete `BasaltShards`
semantic-core witness blocked by the maximum-party recovery resource
`L5_FracturedRidge_01:Resource:Recovery:Bismuth:L5:01`, but generation 6 treated
the prior seven-omission / `0.16` visual-quality benchmark as a hard validity
cap and aborted the expedition.

Generation version `7` treats surface decoration as optional visual content on
every formation, including POI and cave hosts. A formation that cannot publish
a safe local cluster records one digest-covered reason:
`ResourceClearanceOccluded`, `PlacementConstraints`, or
`SelectionConstraints`. The resource-clearance case retains its complete
resource-blind witness and exact blocking source certificate; every emitted
cluster still passes its geometry, route, camp, POI, resource, slope, spacing,
category, and recipe checks. The count `7` and ratio `0.16` are reported quality
targets instead of playability gates. No same-level cluster or external-family
presence is required to validate an omission. A map above either target emits a
server warning and continues, while an invalid certificate or unsafe emitted
content still fails validation.

Required formation coverage follows the same quality-versus-safety boundary.
When every safe candidate would exceed its family's `maximumMapParts` target,
the builder selects the minimum required semantic prefix and may borrow family
or global target budget. It may use at most 1,110 surface parts so the configured
90-part `IndustrialDebris` allowance remains available inside the 1,200-part
combined hard ceiling. The `690-900` density range and per-family budgets are
reported visual-quality targets; density fill still stops at its target, while
required coverage may cross one and emit a warning. Physical/stamp safety and
the hard ceilings remain fatal validation rules.

Level 1's required `ShallowCrater` and `LowRidge` Medium slots first consume the
configured `LEVEL_ONE_GUARANTEE_PER_TYPE = 128` seeded attempts. If those all
fail, they exhaustively scan a deterministic configured lattice with five
radial steps, 72 angles, two profile variants, and eight yaw steps. Every lattice
candidate passes the same route, composition, POI, reservation, overlap, slope,
and pre-resource decor-witness gates and is tagged
`LevelOneDeterministicFallback` when selected. Ordinary Medium slots retain 96
attempts. This closes the seed-`12` failure in which the second teaching
formation exhausted the ordinary budget even though valid configured candidates
existed.

Current focused proof built seed `151091449` with digest `1817cda6`, eight
omissions, 730 estimated decor parts, 181 imported-rock instances, and 189 exact
published parts after counting source BaseParts plus generated collision
proxies. Seed `12` built normally with digest `40a470f2`, six omissions, 730
estimated parts, 181 rocks, and 190 exact parts; its forced-lattice seam built
with digest `213b2230`, seven omissions, and a roughly 26.54-second current run,
with a prior repeat confirming determinism. Seed `71` built with digest
`10d4d644`, four omissions, 730 estimated parts, 180 rocks, 184 exact parts, and
the expected six-part `RegolithBoulders` family-target overage. The focused tests
passed.

The final-source representative sweep then passed all 18 configured seeds in
165.69 seconds. Every seed passed `ValidateManifest` and the actual
`ImportedRockPublisher.PreflightBudget`, and every seed retained all four
optional quality flags: expected Terrain-stamp families, all four generic rock
assemblies, one Tall Sightline, and surface decor in every reveal level.
Authored Game Play, rendered traversal, mobile checks, and published-game
validation remain pending.

Before any Terrain mutation, `ImportedRockPublisher.PreflightBudget` resolves
the exact deterministic source for every surface rock and counts its authored
BaseParts plus any generated simplified collision proxy. It rejects an
over-budget source or placement, more than 420 imported instances, or more than
1,110 imported published parts. The latter preserves the 90-part
`IndustrialDebris` reserve inside the 1,200-part combined hard ceiling.

## Generation 6 decor-failure update - 2026-08-14

Current source publishes generation version `6` and asset set `3`. Seed
`528065038` is now a configured representative after exposing two deterministic
surface-decor planning failures: the resource-blind certificate checked only
its root, and atomic family caps stranded two unusable part-budget units. The
builder now recovers clear required semantic prefixes or certifies the first
exact blocker on any prefix placement; the validator mirrors that ordinal-aware
rule. `CraterRimOutcrops` / `RockfallClusters` caps are normalized to `72 / 108`
with the same combined allowance. A disposable synthetic-context seed build and
full manifest validation passed with digest `58ea5f39`, 48 clusters, and four
omissions. A disposable five-representative `MapGenerationTests` lane including
the reported seed passed 226,080 expectations, 15 builds, 15 manifest
validations, and its focused manifest/sampler checks in 241.13 seconds. A final
exact-source `104729` / `23` lane passed 90,822 expectations, six builds, six
manifest validations, and 274 terrain samples in 33.68 seconds. The authored
Game seed replay and generation-6 protected 100-seed sweep remain
pending; all generation-5 measurements below are historical.

## Generation 5 historical handoff - 2026-08-13

That source published generation version `5` and asset set `3`. It added
digest-covered rock assemblies, an exact-category imported-rock publication
contract, persisted rejection records, and four placement-review diagnostic
modes. Every v4 gate and the earlier canonical generation-5 Play/structural
audit below predate that final assembly source and are retained only as
historical pre-restoration evidence. In particular, the old `Tall 0` publication
count is not valid current behavior. No result from the final-source integrated
100-seed run is recorded here until that run completes successfully. Final-source
engine and structural Play evidence is recorded below. On 2026-08-13 the user
explicitly waived further rendered capture because Studio's renderer remained
frozen; this is a documented visual-review limitation, not an open implementation
task.

### 1. Source-audited scripts and modules participating in the overhaul

The worktree predates this pass and contains older untracked files relative to
`HEAD`, so the stale Git diff is not a creation ledger. The current master brief
was created at 2026-08-12 15:53:32 local time; a final filesystem write audit
found exactly the following source scripts/modules written after that boundary:

- Shared config: `src/shared/Config/GameConfig.luau`,
  `MapGenerationConfig.luau`, `ResourceCatalog.luau`, `DecorCatalog.luau`, and
  `FormationCatalog.luau`.
- Shared modules: `src/shared/Modules/GeneratorRevealRules.luau`,
  `ShieldBoundaryTerrain.luau`, and `FormationGeometry.luau`.
- Client: `src/client/Controllers/GeneratorRevealPresentationController.luau`.
- Server modules: `src/server/Modules/WorldDiagnosticsPublisher.luau`,
  `TerrainWriter.luau`, `RockAssetRegistry.luau`,
  `PrimitiveWorldAssetFactory.luau`, `WorldAssetTemplateInstaller.luau`,
  `DecorAssetRegistry.luau`, `TerrainHeightmap.luau`, `ResourceAllocator.luau`,
  `ImportedRockPublisher.luau`, `MapGenerationTypes.luau`,
  `WorldManifestBuilderV3.luau`, and `MapGenerationValidator.luau`.
- Server systems: `src/server/Systems/MapRevealSystem.luau` and
  `MapGenerationSystem.luau`.
- Regression modules: `src/server/Tests/GeneratorRevealRulesTests.luau`,
  `ShieldBoundaryTerrainTests.luau`, `RockAssetRegistryTests.luau`,
  `TerrainHeightmapParityTests.luau`, `ResourceAllocationTests.luau`,
  `ImportedRockPublisherTests.luau`, and `MapGenerationTests.luau`.

The documentation written in the same pass is `docs/DESIGN.md`,
`PHASE_1_PLAN.md`, `MAP_GENERATION.md`, `WorldGenerationV3.md`,
`WorldAssetManifest.md`, `ResourceProgression.md`, `WorldGenerationQA.md`, and
this restart handoff. Other files named elsewhere in this handoff participate in
the runtime topology but were not written during this brief's time window.

### 2. Dedicated overhaul modules now present

Filesystem creation times after the master-brief boundary identify exactly six
new source modules: `src/shared/Modules/ShieldBoundaryTerrain.luau`,
`src/server/Modules/RockAssetRegistry.luau`,
`src/server/Modules/ImportedRockPublisher.luau`, and their focused
`ShieldBoundaryTerrainTests.luau`, `RockAssetRegistryTests.luau`, and
`ImportedRockPublisherTests.luau` modules. No other source script/module has a
creation time inside this pass.

### 3. Retired and removed content

Natural primitive dispatch was retired from `PrimitiveWorldAssetFactory`. On
2026-08-13, an exact 21-Model allowlist was reference-audited and then deleted
from the live Game Studio Edit DataModel. The required `MapDecor.Rocks` and
`MapDecor.Landmarks` folders remain as empty shells; `MapDecor.Debris` still has
eight active children, `Assets.POIs` has seven children, and the imported
`Assets.Rocks` hierarchy has 100 descendants. No script, folder, POI,
IndustrialDebris Model, or imported-rock source was a cleanup target. This is a
verified live Edit-state removal only: no save or publish is claimed yet.
Publisher-owned runtime `ImportedRocks/Level_XX` folders are transactionally
replaced or reused by digest, source signature, and rejection-record schema;
unrelated Workspace content and the complete active source library are never
cleanup targets.

### 4. Final generation order

1. `Init()` validates configuration, resolves the camp/raid directions, chooses
   the authoritative seed, validates persistent POIs and IndustrialDebris, and
   scans the six imported-rock categories.
2. The server builds and freezes the complete manifest, including formation,
   route, POI, cave, resource, and decor plans plus any permitted digest-marked
   surface-decor omission, then validates the manifest and base/final samplers
   before Terrain mutation.
3. It prepares rollback-safe camp/POI transactions, clears only the owned
   Terrain region, and writes prioritized playable chunks. The height sampler
   composes broad noise, shield-boundary highlands/passes, formations, POI/camp
   grading, and routes before material selection.
4. It grounds camp, commits POIs and markers, carves validated Levels 1-2 cave
   operations, and finishes `Init()` in `WritingPlayableArea`.
5. `Start()` invokes registered gameplay publishers, publishes the imported-rock
   and any IndustrialDebris content owned by Levels 1-2, marks those levels
   ready, and then publishes `Playable`. Craterlet stamps are already part of
   the written Terrain rather than separate rock instances.
6. Levels 3-5 are written in order; each level completes Terrain and cave work,
   gameplay content, imported rocks/decor, POI exposure, and readiness before
   the next level. The backing band is written last, then `Ready` is published.

Runtime imported rocks live under
`Workspace.GameMap.Generated.Decor.ImportedRocks/Level_XX/<cluster id>/<asset>`;
the source library remains under `ServerStorage.Assets.Rocks`.

### 5. Shield-boundary terrain

`ShieldBoundaryTerrain` derives five seeded bands from the existing reveal
radii. Level 1-5 crest insets are `24/36/36/36/48` studs, widths are
`80/112/128/176/256`, heights are `4.5/6.25/7/9.5/14`, and low-frequency radius
variation is `4/7/10/14/18`. The bands include `1/2/2/3/3` broad arc breaks and
`3/3/4/4/5` flat-cored passes with widths `64/96/128/176/256`; Slate begins at
boundary weight `0.42`. The sampled highlands are added before formation
profiles and route/POI grading, so reserved approaches remain walkable. Terrain
only masks and guides the boundary: existing shield/fog collision and reveal
readiness remain the authoritative lock, with no cost, progression, or damage
change.

### 6. Six imported-rock categories

| Category | Runtime role | Audited source count | Conservative visual envelope |
|---|---|---:|---:|
| `Formation_Low` | Low shelves, ejecta/outcrop transitions, and support silhouettes | 7 | 24 studs |
| `Formation_Medium` | Ridge/crater-rim features and primary local silhouettes | 3 | 24 studs |
| `Formation_Tall` | Rare skyline, shield-approach, and major ridge landmarks | 4 | 38 studs |
| `Loose_Small` | Localized impact debris and fragments around larger features | 10 | 9.25 studs |
| `Loose_Medium` | Boulder fields, crater/ridge debris, and formation support | 7 | 10.75 studs |
| `Loose_Upright` | Sparse vertical accents at fractures, rims, and ridges | 15 | 14.25 studs |

Family-specific weights choose among only the categories meaningful to that
cluster; there is no uniform scatter pass. `Formation_Tall` is absent from every
generic family-weight table. RidgeOutcrops is now `Formation_Medium 100`, while
CraterRimOutcrops is `Formation_Medium 74` / `Formation_Low 26`; small loose
rocks remain localized inside manifest clusters.

Every natural rock placement carries digest-covered `rockCategory`,
`assemblyType`, and `assemblyRole` fields. Five deterministic assembly recipes
are required:

| Assembly | Required category and role prefix |
|---|---|
| `CraterEjecta` | `Loose_Medium RimAnchor`, then `Loose_Small EjectaFragment`, `Loose_Small OuterScatter`, `Loose_Small EjectaFragment` |
| `RidgeFeature` | `Formation_Medium Spine`, `Loose_Medium Shoulder`, `Loose_Small Scree` |
| `LocalOutcrop` | `Formation_Low OutcropCore`, `Loose_Medium FootRock`, then two `Loose_Small ChipScatter` |
| `BoulderField` | `Loose_Medium FieldAnchor`, `Loose_Medium Satellite`, then four `Loose_Small SmallScatter` |
| `SightlineFormation` | Targeted once per map; when present: `Formation_Tall Landmark`, `Formation_Medium SightlineShoulder`, and a `SightlineCoreFoot` retaining its already-safe `Formation_Low` or `Loose_Medium` category |

The publisher consumes exact digest-covered categories and never substitutes a
family-weight result. Required cores publish first and may use only the
configured `0.25` controlled same-cluster visual-radius separation. Neighboring
required loose-rock cores may use `0.15`; optional pieces and all cross-cluster
pairs involving formation or Tall rocks retain ordinary overlap rejection. The
Any selected Sightline candidate has at least three placements, and its Tall root is
independently revalidated against the conservative 38-stud envelope. Crater
ejecta retains its `+/-8` degree outward-facing rule.

Historical generation-5 evidence passed the representative `7/7` and focused
`6/6` lanes. The live seed-`104729` Play reached `Ready` at digest `08a4fcd0` with 45
formations, 126 deposits, 47 clusters, 158 rocks, one Tall landmark, and all
five assemblies. Missing-category, surface, and visual-envelope rejections were
zero; overlap rejections were seven. `Playable` took 13.03 seconds and emitted
the over-10-second warning; total time to `Ready` was 18.26 seconds. Further
rendered capture was user-waived because the Studio renderer remained frozen.
The final post-audit representative rerun again passed `7/7` in 87.0015
seconds with recursive repeat equality, manifest and final sampler validation,
and zero cleanup leaks. The latest live repeat measured `Playable=10.13s`,
`Ready=14.28s`, and `RockPlacement=0.0474s`.

Final resource-aware search normally gives each formation a local surface
cluster. Any formation, including a POI or cave host, may instead record a
digest-covered `surfaceDecorOmission` when optional visual content cannot be
placed safely. `PlacementConstraints` records that no legal local candidate was
available, and `SelectionConstraints` records that the safe candidates could
not be selected without breaking hard allocation constraints.
`ResourceClearanceOccluded` carries the stronger exact certificate: after the
resource-aware search fails, the builder recovers every complete resource-blind
required semantic prefix that is truly clear, or records the blocked prefix and
its first exact `witnessBlockerSourceSocketId`. Validation replays maximum-party
resource allocation and targeted protected sockets, resolves the exact blocker
source, and checks that it intersects at least one certified placement using
that ordinal's exact influence radius. It also checks the full prefix's
transform, scale/variant, spacing, band, camp, route, POI, pre-decoration
surface, and slope contracts. Every omission requires zero surface clusters and
zero decoration sockets on the formation and never moves or reselects resources
or changes demand, yield, or mining rewards.

The witness root must lie in the builder's shared exact anchor domain: the
radial socket/fallback envelope for circular hosts, or the union of the `0.96`
local fallback box and narrow configured linear edge-socket band. Its
`0.01`-stud tolerance covers Roblox `Vector2` round-trip precision without
admitting remote outer corners, and config validation rejects any tolerance at
or above `0.1` studs. Generation 7 retains count `7` and ratio `0.16` as visual
quality targets; exceeding them no longer invalidates a structurally safe map.

An omission does not require another cluster in the same reveal level or the
same family elsewhere. Those coverage checks, the expected Terrain-stamp
families, all four generic rock assemblies, exactly one Tall Sightline, and
surface decoration in every reveal level are visual-quality targets reported by
validation and warned at runtime. They do not replace emitted-content safety:
each published cluster must still have a valid recipe and category, stay within
its family maximum placement count, reserve the full imported visible envelope,
and pass route, POI, resource, camp, reveal-boundary, slope, spacing, and geometry
checks. More than one Tall Sightline remains a hard failure. The 690-900 density
range and per-family budgets are also quality targets; the 420-instance,
1,110-imported-part, and 1,200-combined-part ceilings remain fatal.

### 7. Rock color selection

Each placement asks the final Terrain sampler for its local material. Slate uses
RGB `95,113,126`, Rock/default uses `109,119,136`, and Basalt or CrackedLava uses
`40,43,49`. A stable per-placement multiplier in `0.94-1.06` adds restrained
brightness variation. The publisher tints each MeshPart and its
`SurfaceAppearance.Color` while preserving MeshId, TextureID, and authored
surface maps; invisible helper Parts never become visible geology.

### 8. Determinism

All terrain phases use namespaced streams derived from the normalized world
seed. Shield radius noise, arc breaks, and passes have separate level streams.
The rock registry recursively finds Models/MeshParts, validates them, and sorts
by source name then full path, so Explorer child order is irrelevant. The
manifest chooses and digests the exact category through its
`RockAssemblyCategory` stream. The publisher resolves a source only inside that
category and derives source, scale, orientation, burial, and brightness from
`<worldSeed>:<clusterId>:<placementIndex>`. A source signature, manifest digest,
and rejection-record schema make per-level publication idempotent. Missing or
invalid exact categories warn, record, and skip; there is no cross-category,
unseeded, or primitive visual fallback.

After alignment and scaling, the publisher measures the real visible MeshPart
extent from the manifest placement point, including authored pivot translation,
rotation, and tilt. A clone beyond its category envelope is destroyed before
overlap registration or burial and increments `VisualEnvelopeRejectedCount`.
Accepted assets publish `RockVisualFootprintRadius` plus the
separation-adjusted `RockFootprintRadius`; reused level/root reports retain and
aggregate the same deterministic metric.

Every rejected attempt has stable ID `L<LL>:<clusterId>:<NNN>` using a
zero-padded level and placement index, and exactly one reason:
`MissingCategory`, `MissingSurface`, `VisualEnvelope`, or `Overlap`. Completed
`Level_XX` folders persist the ordered records in
`RejectedRockPlacementsJson` with `RejectionRecordSchemaVersion = 1`. Reuse
requires schema 1 in addition to matching manifest digest and source signature,
then decodes and returns the persisted records.

#### Studio placement-review diagnostics

Four additional `WorldDiagnosticMode` values expose current publication truth:

- `POIExclusionZones` draws each exact yawed POI footprint plus its conservative
  footprint-radius-and-14-stud-clearance disc;
- `RockPlacementBounds` measures actual live Model/MeshPart bounds and labels
  category, source, and sampled terrain region;
- `RejectedRockPlacements` shows the stable four-reason records with at most 48
  markers and a 32-stud applied-radius cap; and
- `TerrainRegionTypes` publishes logical reveal-region identity and sampled
  material/palette at the center plus six 12-point rings, exactly 73 lattice
  samples.

They remain disabled by default, Studio-only, non-colliding, non-queryable,
signature-reused, cleanup-safe, and subject to the existing global part/label
caps.

### 9. Historical pre-restoration generation-time and asset-count evidence

The live Edit-place source audit measured 46 valid assets and zero invalid
assets with signature `843b7400`; the category counts are in item 6. Those are
source counts, not placed counts.

| Historical evidence row | Result |
|---|---|
| v4 static/build closure | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE**: scoped StyLua, targeted anchor/certificate static review including strict omission narrowing and then-current digest pins, `git diff --check`, and both Rojo builds. Game SHA-256 `2A291A1BB339C02E8731CA3769320567F3EC2548C5363AEC79C4BACA2CCD6075`; lobby SHA-256 `A6E27FC62430CFD778805F7EB480F21E09BD1D8342517FBEA880E1F61468BC11`. |
| Seven-case disposable snapshot | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE** in 112.874 seconds with cleanup confirmed: solo seeds `23/66/71/104729/8675309/31415926` and full-crew seed `71`; 14 builds in seven repeat pairs were recursively equal, both manifests per case validated, and every case passed sampler validation. Solo digests `6f77af82/377936e1/11e03958/742d8336/6f726fcd/00502436`; seed-71 full digest `6a1e1bea`. |
| v4 focused runner | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE**: seven suites in 18.287 seconds with cleanup confirmed: 8,260 heightmap parity checks plus 10 dual-blend checks; 9,264 shield samples; registry 76 expectations; publisher 161 expectations including four deterministic comparisons, one overlap rejection, and four visual-envelope rejections; 23 reveal and 19 containment cases. |
| v4 `ResourceAllocationTests.Run({ seedCount = 100 })` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE**: 100 solo/full pairs, 206 allocations, 26,429 resources, three determinism cases, 12,414 geography comparisons, two intended softlock failures, and two guaranteed-radius boundary cases in 16.180 seconds. |
| Integrated v4 `MapGenerationTests.Run({ seedCount = 100 })` | **PRE-RESTORATION PASS; STALE FOR FINAL SOURCE**: 100/100 seeds; 3,941,109 expectations; 300 manifest builds averaging 5.951440933 seconds, maximum 21.1987028 seconds at seed 8 / party 6; 216 manifest validations; 200 unique digests; 535,298 deep-frozen tables; 13,413 cross-party geography checks; 26,292 resource entries; 2,900 required-resource-level coverage checks; 16,741 decoration placements; 200 cave preflights; 400 host-adjacent POIs; 2,900 POI socket-safety checks; 600 POI spacing pairs; 3,745 layered-formation overlaps, 25-47 per seed; and 13,700 Terrain samples. Suite elapsed time was 1,948.3039316 seconds and enclosing-runner elapsed time was 1,948.3977175 seconds. Exact identity cleanup was confirmed with zero failures, zero leaks, and zero remaining generated baselines; the disposable Studio process exited without touching the two pre-existing Studio processes. The count-`7` and ratio-`0.16` omission caps remained pinned. Artifact SHA-256 `2A291A1BB339C02E8731CA3769320567F3EC2548C5363AEC79C4BACA2CCD6075`; runner SHA-256 `72D30BCB00F487FAC6BF5BF0CC48CA68F2A6F24623AF367838BC7B8B20C4169C`; retained log `tmp/final-generation-map100-v4.log` SHA-256 `89DEF98431381CD80B5AF4BC3AEBDC30AF72ECD30883236A8D3D6883EF6A1E10`. |
| Canonical generation-5 authored Game Play | **PRE-RESTORATION PASS; RERUN REQUIRED FOR FINAL SOURCE**: seed `104729`, generation 5 / asset set 3, digest `7999961a`, party 1; 45 formations, four POIs, two caves, 128 deposits, 284 total yield comprising 195 Guaranteed / 89 Bonus, 50 decor clusters, and 324 chunks. `Playable` was 10.7601361 seconds and emitted the over-10-second target warning; total to `Ready` was 14.2040182 seconds; slowest chunk was 0.0580374 seconds. Stage seconds: ManifestComputation 4.2201705, ManifestValidation 0.8246, HeightCalculation 2.3749, TerrainWriting 0.2854, DecorationCreation 0.0348, RockPlacement 0.0333, ResourcePlacement 0.0657, and POICreation 0.0083. Level 1-5 readiness was 10.72116 / 10.75964 / 11.61296 / 12.32481 / 13.69808 seconds. No save or publish occurred. |
| Canonical rock publication and read-only structural audit | **PRE-ASSEMBLY / PRE-RESTORATION HISTORICAL; NOT FINAL SOURCE**: 46 sources, zero invalid, signature `843b7400`; 128 placed assets / 138 BaseParts; 28 overlap rejections; zero surface, visual-envelope, or missing-category rejections; category counts Low 13 / Medium 10 / **Tall 0** / LooseSmall 55 / LooseMedium 38 / LooseUpright 12. Tall 0 predates the required Sightline promotion and must not be used as current acceptance evidence. The audit found 128 visible MeshParts, zero visible primitive Parts under `ImportedRocks`, 10 invisible proxies, zero visible parts with `CanCollide` or `CanQuery`, zero raycast-detected floating or fully buried rocks, zero missing Terrain hits, and positive visual radii throughout. `FogBoundary` had 128 fog Parts in four 32-Part bands at transparency 0.8 / 0.6 / 0.4 / 0.2 plus 32 player-only collider Parts, with zero visible `RockWall` Parts. `Generated` contained only `POIs` and `Decor`. |
| Current rendered image review | **PENDING / NOT CAPTURED**: all supported non-interactive routes were exhausted. Studio MCP capture hung; legacy/GDI and `PrintWindow` captures returned a dark initial camp frame, stale copies of it, or black GPU frames; Computer Use could not obtain an approved targetable Studio window; and corrected disposable `StudioCaptureService` PNG probes reported `CanCaptureScreenshot() == false` and returned `nil` after 10.035 seconds of polling. No screenshot-permission prompt was requested. No camera-responsive acceptance image or traversal set was obtained; the initial camp frame cannot establish rock, POI, shield-pass, or Level-2-to-5 composition, and the structural audit is not a substitute for rendered human visual approval. The temporary Play session was stopped and the authored Studio returned to Edit without a save or publish. |

Every measurement in the historical evidence table above is pre-restoration
generation-5 evidence and does not describe final assembly source; do not
replace current evidence with generation-3 timings or its 165-decor-instance
report. Each
representative follow-up must independently record Terrain-generation and
rock-placement stage times plus source/invalid, placed, BasePart,
missing-category, overlap-rejected, surface-rejected,
visual-envelope-rejected, all six placed-category counts, and the validated
surface-decor omission count. It must also verify all five assembly types, one
Tall Sightline landmark with a Medium shoulder, outward ejecta, and persisted
schema-1 rejection records. Current representative and live-Play evidence is
recorded above; rendered human visual inspection remains pending in
`WorldGenerationQA.md`.

### 10. Compatibility and remaining limitations

The four POIs, their interiors/sockets/placement rules, shield authority, ore
models, mining rewards, resource demand, raids, combat, and progression remain
compatible. The allocator is restored to its task-start single-pass behavior;
seed 71 remains a regression for the full-crew Iron Bonus floor under the
baseline 12-stud POI resource-clearance contract, not an alternate selection
or repair path.
The separate surface-decor omission contract is likewise resource-preserving:
it records only a final visual placement occlusion and never changes allocator
selection, demand, positions, yields, or rewards.
The live imported meshes required conservative category envelopes of
`24/24/38/9.25/10.75/14.25` after maximum scale and tilt; any future asset beyond
those audited bounds requires an envelope update, asset-version review, and
fixed-seed replay. Canonical generation-5 Play-to-`Ready` and runtime placement
counts are now measured. Representative replay, shield-pass/outer-wall
sightlines, POI access, rock burial/tint/collision, clutter, and final rendered
composition remain unapproved.

The four-POI catalog is a proven pre-pass baseline, not a conclusion inferred
from the stale `HEAD` diff: the prior 2026-08-09/10 generation-3 handoff records
the same four named V3 POIs and a canonical manifest count of four, and the
current master brief was created after that source state. This establishes
catalog preservation. It does not replace the still-pending rendered check of
current-generation POI embedding, access, sightlines, or scripted-location
behavior.

## Historical continuation state - 2026-08-10

- The four script-generated `*_V3` POIs and all 29 physical decor templates
  have been materialized as persistent editable Models under
  `ServerStorage.Assets.POIs` and
  `ServerStorage.Assets.MapDecor/{Rocks,Landmarks,Debris}`. Production startup
  now validates and clones those authored Models before Terrain mutation;
  `PrimitiveWorldAssetFactory` is retained only behind the explicit one-time
  Studio Edit-mode `WorldAssetTemplateInstaller` and is no longer a runtime
  fallback.
- The active Game Edit place contains 33 generated editable baselines without
  overwriting the three older authored `*_A` POIs. A fresh canonical Play on
  the strict persistent registry reached `Ready` with seed `104729` and the
  unchanged digest `6eaee2e5`. Both Rojo builds, scoped StyLua, and scoped
  `git diff --check` are green for this asset-library delta. The registry-backed
  100-seed migration sweep passed with 1,409,246 expectations; it preceded only
  the final schema hardening for decor pivot/scale and POI geometry/physics.
  Focused final-source probes then accepted the complete live library, rejected
  each unsafe mutation, rejected installer use in Play, and preserved canonical
  digest `6eaee2e5`. Library validation reported seven total POI variants, 29
  physical decor templates, 33 editable baselines, and zero runtime-owned source
  Models. The exact hierarchy and per-POI/per-family modification limits are in
  `WorldAssetManifest.md`.
- The correct Studio was reconnected and selected as `Game`, PlaceId
  `114300851838412`, GameId `10474440707`, and was last verified in Edit mode.
  The similarly named `100 Days on the Moon` session is the lobby. Reconfirm
  identity and mode before the next mutation because live connection state can
  change independently of this file.
- Formation composition now fails closed before placement. Every overlapping
  Major or Medium is sampled on a geology-only provisional heightmap at the
  world-center four-stud lattice, TerrainWriter's half-voxel four-stud lattice,
  and profile-critical circular/oriented/fracture probes. The acceptance ceiling
  is 34 degrees: the 35-degree traversal cap minus a one-degree guard.
- Required host Majors and POIs are co-planned. Placement deliberately uses a
  fallback-only boundary/interior reservation rather than authored-socket-first
  search. Later Major and Medium candidates preserve all prior reservations
  under exact geometry and padded-surface checks. Normal formation sockets are
  populated once after geology, reservations are revalidated, and publication
  appends one exact stable `:Fallback` socket without replanning.
- POI search uses a 1,280-candidate deterministic pool with an exact cheap
  geometry prefilter and at most 192 full surface checks. This is search
  budgeting, not relaxed host, slope, route, band, oxygen, socket, spacing, or
  physical-decor clearance.
- A full-surface-safe hosted-POI transform remains tentative until the host
  Major has a pre-resource decor witness with that reservation. A
  decor-hostile transform advances to the next candidate in the same ordered
  pool; RNG order and the 192-check cap are unchanged. The Major caller
  independently reasserts the accepted witness and fails closed if it is lost.
- The configured 8/8/8/7/6 Medium counts are hard quotas. A non-required
  weighted slot that exhausts its chosen archetype deterministically tries the
  other positive-weight archetypes on separate streams; required slots are not
  substituted, and total exhaustion errors instead of dropping a formation.
- Required rille/trench Majors use all 192 normal attempts first. Only total
  exhaustion enables the separate 16-stratum
  `Formation:Major:<id>:RouteYawFallback` stream over the same sampled geometry,
  with every retry passing the identical placement pipeline and carrying the
  `RouteYawFallback` navigation tag.
- Every accepted Major and Medium needs at least one pre-resource decor
  feasibility witness against provisional formations, routes, POI reservations,
  and padded Terrain. The witness reuses the normal plus perimeter/Halton anchor
  visitor and does not relax final decor checks or promise a universal
  post-allocation surface cluster; the current omission contract above governs
  the resource-occluded case.
- Terrain route sampling compiles stable ID-sorted route groups and a spatial
  index once. The target profile blends over 24 studs, formation deltas recover
  over 80 studs, overlapping targets are order-independent, and the hot sampler
  does not allocate a per-sample route collection.
- A zero-candidate physical-decor cluster gets a separate deterministic fallback:
  64 perimeter probes followed by 64 base-2/base-3 Halton interior probes at a
  0.96 formation-influence inset. All normal safety checks still apply.
- Candidate-time POI geometry and final cave construction share the same
  entrance-derived projection for chamber center, resource/standing points, and
  drill industrial debris. Resource and debris points must remain inside the
  required reveal/oxygen domain during POI search and cave build, and final
  chamber decor reuses the same debris-layout transform.
- Post-POI resource recovery publishes one target-locked, exclusive-habitat
  witness for every one of the 29 declared new/continuing resource-level pairs;
  Crimsonite retains a second sector-separated backup, for 30 targets total.
  Every target passes the shared allocator filter, final root/approach checks,
  decor-stamp clearance, and post-decor revalidation. A fully safe target takes
  deterministic priority over only conflicting generic sockets; targets never
  remove one another, and production sampler validation re-proves 12-stud
  spacing against every surviving allocator-accepted socket.
- The immutable runtime report retains the exact successful sampler-validation
  snapshot and measured coverage semantics. The server-only Command Bar bridge
  is a no-argument `BindableFunction` carrying bounded opaque schema-2 JSON;
  malformed or mismatched endpoints never masquerade as authority.
- `TerrainHeightmapParityTests.luau` is now a required protected-lane case. It
  proves indexed/full-scan parity, the 24/80 dual blend, route-order
  independence, difficult transitions, and reports a benchmark without turning
  that measurement into a constant.
- The configured representative list is `104729`, `8675309`, `31415926`,
  `16180339`, `2147483629`, `2`, `10`, `12`, `18`, `23`, `25`, `35`, `51`,
  `59`, `66`, and `71`. Seeds 25 and 51 retain complete difficult-placement
  sampler coverage; seed 35 pins hard medium-quota recovery; seed 59 pins the
  exhaustion-only route-yaw fallback; seed 66 pins deterministic one-hop decor
  coverage reassignment; seed 71 protects the full-crew Iron Bonus floor under
  the ordinary single-pass allocator and baseline 12-stud POI resource-clearance
  contract; and the earlier representatives retain their documented
  composition, reservation, recovery, socket-class, route-apron, and cave
  projection coverage.
- The source-fresh standalone manifest, allocator, parity, static, build, and
  strict gates are now green, and a fresh canonical seed-104729 Play reached
  `Ready` with an authoritative schema-2 report. Exact results are recorded
  immediately below. They supersede the old 22/100 failure in the historical
  provenance sections.
- The protected nine-case lane finished before the final template-schema
  hardening with all nine cases passing and no failures. It remains historical
  unchanged-gameplay coverage. The later canonical `Ready` run and focused
  unsafe-template probes were exact for that generation-3 asset schema.
- `docs/WorldGenerationQA.md` now records the source-fresh evidence. Reveal,
  numerical lighting diagnostics, compact-phone layout, the authoritative
  mining lifecycle through respawn, 15 generation-3 Play runs covering 14
  distinct seeds, and the
  125-deposit conservative published-node audit are measured. Final rendered
  traversal/screenshots remain the only unverified acceptance area.
- The final iPhone controller pass reached a live Level 1 Iron node through
  natural navigation, equipped the Pickaxe while PreferredInput remained
  Touch, and proved the real target adornee plus authored Mine-button readiness
  inside a 749x361 viewport. A single bounded coordinate click returned without
  damage and was not retried.
- A second fresh iPhone Touch-mode pass closed the input path. Exactly one
  instance-targeted Studio `user_mouse_input` click on the real authored
  MineButton changed Large Coal node `Resource-G-699a2ef1` from 75 to 50 health
  with stable IDs and no rejection, proving `Activated` -> controller -> server.
  PreferredInput remained Touch; this is not a physical-finger claim.
- Final read-only capture investigation is terminal. Computer Use initialized
  but exposed no targetable Studio window; Roblox `CaptureService` returned an
  opaque unsaved `ScreenshotCapture`; and `StudioCaptureService` reported that
  screenshot capture was unavailable in both Edit and Play. This is a
  tool/environment blocker, not a visual result.
- The official buffer/JSON transport seam successfully encoded `WGV3` as
  `V0dWMw==`, but `AssetService:CreateEditableImageAsync` rejected
  `Content.fromObject(ScreenshotCapture)` with
  `Object is expected to be an EditableImage`. No readable pixels, buffer,
  chunks, or PNG were available; capture globals and final state were cleaned.
- The legacy capture path returned `rbxtemp://313`, but
  `CreateEditableImageAsync(Content.fromUri("rbxtemp://313"))` failed exactly
  with `cannot currently create editable image from temporary texture id`.
  This closes the last safe in-memory route without a visual result.
- Owned-artifact cleanup is complete: 19 original WorldGen files, 11 late V3
  build/sourcemap files, and the disposable `tmp/codex-cua-node-modules`
  directory were removed after exact targeting. The copied Computer Use helper
  process was exact-path verified and stopped first. A second disposable
  309-file Computer Use copy created during the terminal capture investigation
  was also exact-path cleaned after its process was stopped. Unrelated temporary
  content was preserved.

### Pre-migration gameplay baseline - 10:52 EDT

These results predate the persistent authored POI/decor registry. They remain
useful evidence for the unchanged world-generation math, but the final asset
schema is covered by the later migration sweep and focused registry probes.

| Gate | Measured result |
|---|---|
| `MapGenerationTests.Run({ seedCount = 100 })` | PASS, 100/100 seeds; 1,409,206 expectations; 300 builds averaging 2.014 seconds, maximum 3.293 seconds at seed 36 party 1; 200 digests; 214 sampler validations; 26,257 resources; 2,900 coverage proofs; 16,453 decor placements; 200 caves; 13,700 Terrain samples; 634.08 seconds; cleanup confirmed. |
| `ResourceAllocationTests.Run({ seedCount = 100 })` | PASS, 100 seed pairs; 206 allocations; 26,431 resources; 12,415 geography comparisons; two intended softlock cases; two radius-boundary cases; 13.9604 seconds; cleanup confirmed. |
| `TerrainHeightmapParityTests.Run()` | PASS on seed 104729: 8,260 fixed/random parity checks, 10 dual-blend checks, two route-order checks, and difficult deep/ridge slopes of 33.672650 / 5.191616 degrees. The 4,225-sample benchmark measured 0.021458 seconds indexed versus 0.244293 seconds full scan (11.384x for this run only); cleanup confirmed. |
| Static/build/strict | Scoped StyLua and `git diff --check` passed; game and lobby Rojo builds passed; the fresh real-definition V3 strict lane had no V3 delta diagnostics. Only the agreed unrelated `GameConfig` RifleAlien and `CentralCampGrounding` CFrame diagnostics remained. |
| Canonical Game Play | Seed 104729, digest `6eaee2e5`, generation 3 / asset set 2: `Playable` 5.759315 seconds, `Ready` 9.101912 seconds, slowest chunk 0.052413 seconds; Level 1-5 readiness 5.727139 / 5.759288 / 6.820641 / 7.422667 / 8.583382 seconds. |
| Canonical schema-2 report | 45 formations (8 major / 37 medium), four POIs, two caves, 125 deposits with 283 yield (195 guaranteed / 88 bonus), 51 clusters / 165 instances, five stamps, and six routes. |
| Protected nine-case lane | PASS in 669.114333 seconds with no failures: map generation 652.786 seconds, allocation 13.0648, parity 1.20624, chamber content 1.98950, schema-2 report 0.060531, and each of the four foundation/tutorial/reveal cases under 0.004 seconds. Final V3/hot/backups cleanup counts were all zero. |
| Representative Play matrix | PASS, 15 fresh runs covering 14 distinct seeds reached `Ready`; the canonical seed was repeated. Requested seed equaled resolved seed; all reported generation 3 / asset set 2 / schema 2 / party 1 with no errors. Canonical first and repeat digests were both `6eaee2e5`. Exact rows and warning evidence are in `WorldGenerationQA.md`. |
| Published-node audit | PASS on fresh canonical digest `6eaee2e5`: all 125 V3 deposits, comprising 122 surface / three chamber and 74 Guaranteed / 51 Bonus, passed identity, tags, collider/visual ownership, six-axis include-ray, conservative exposure/contact/standing-LOS, and chamber-domain checks with zero anomalies. |
| Final iPhone targetability | PASS for controller acquisition and touch-mode readiness: iPhone 17 Pro 874x402 LandscapeLeft/FitToWindow, 749x361 Play viewport; natural navigation to Large L1 Surface Iron `Resource-G-6461cc9e` at 6.90328 studs; target projected at (374.5, 180.5), depth 7.6669; real target adornee and authored 96x44 `MINE` button ready/bound/in bounds. The initial coordinate-only click returned without damage and was not retried. |
| Final authored MineButton activation | PASS in a second fresh canonical iPhone Touch-mode Play: natural approach to Large Coal `Resource-G-699a2ef1` at 7.086 studs; real target/highlight and authored button ready; exactly one instance-targeted left `mouseButtonClick` on `LocalPlayer.PlayerGui.GameHUD.DragControls.MineButton` returned Success in 0.6 seconds. After 1.5 seconds health was 50 from 75, stage Large and IDs stable, with `LastRejectReason = 0`. No direct remotes/signals/controller internals/gameplay attributes and no retry. PreferredInput remained Touch; not a physical-finger claim. |
| Final capture investigation | NO VISUAL RESULT: Computer Use `@oai/sky` initialized, but its app/window inventories exposed no Studio window after retry and kernel reset. `CaptureService` returned an opaque unsaved `ScreenshotCapture` in 0.3266 seconds for canonical digest `6eaee2e5`, with no readable file path or discovered image. Buffer-to-JSON chunk transport preflight succeeded (`WGV3` -> `V0dWMw==`), but `AssetService:CreateEditableImageAsync(Content.fromObject(capture))` failed exactly with `Object is expected to be an EditableImage`, so no pixels/buffer/chunks/PNG existed. The legacy path then returned `rbxtemp://313`, but `CreateEditableImageAsync(Content.fromUri("rbxtemp://313"))` failed exactly with `cannot currently create editable image from temporary texture id`, closing the last safe in-memory route. `StudioCaptureService.CanCaptureScreenshot()` returned false in fresh Edit and Play. Capture globals, camera, Play, and final state were restored without prompt/upload/save/share/gallery/settings/temp/source writes. |
| Owned-artifact cleanup | PASS: first pass removed 19 original files / 58,289,596 bytes, 11 late build/sourcemap files / 30,327,891 bytes, and `tmp/codex-cua-node-modules` / 10,451,067 bytes: 99,068,554 bytes total (about 94.48 MiB). The final capture investigation's second 309-file Computer Use copy / 10,451,153 bytes was then removed. Combined owned cleanup was 109,519,707 bytes (about 104.45 MiB); all named targets are absent and unrelated temporary content was preserved. |

## Historical 22:35 restart checkpoint

This section superseded the older safe-stop/source-complete wording at the time
of the restart.
The canonical proof remains valuable historical evidence, but it predates the
new chamber-content patch described here and therefore is **not** proof of the
exact current source.

The user asked to restart while three narrow lanes were in flight. All three
were stopped at source-consistent boundaries. No protected live test job or
disposable Studio process is running.

### Historical source delta

The chamber-content slice is atomically present but intentionally unverified.
It changed only these files:

- `src/server/Modules/MapGenerationTypes.luau`
- `src/server/Modules/WorldManifestBuilderV3.luau`
- `src/server/Modules/ResourceAllocator.luau`
- `src/server/Modules/MapGenerationValidator.luau`
- `src/server/Modules/SubsurfaceCarver.luau`
- `src/server/Systems/OreSpawner.luau`
- `src/server/Modules/WorldDecorationPublisher.luau`
- `src/server/Modules/WorldDiagnosticsPublisher.luau`
- `src/server/Modules/PrimitiveWorldAssetFactory.luau`
- `src/shared/Config/MapGenerationConfig.luau`
- `src/shared/Config/ResourceCatalog.luau`

Its intended contract is:

- caves embed real `resourceSockets`, and `resourceSocketIds` mirror those
  embedded IDs rather than pointing at surface formation sockets;
- `ResourceEntry` supports `placementMode`, `sourceSocketId`, `caveId`, an
  explicit `y`, and a mount `normal`;
- the drill chamber publishes wall-mounted Bismuth and Veridite bonus deposits
  while retaining surface guarantees;
- the guaranteed Crimson anomaly primary moves to a chamber-floor focal
  socket, while independent surface backups remain;
- `OreSpawner` resolves explicit post-carve chamber anchors and validates the
  expected surface normal without changing mining/respawn authority;
- the drill chamber publishes eight explicit `IndustrialDebris` placements,
  including two five-part support frames and six props;
- decor/diagnostics use the chamber anchors' true Y positions; and
- validation distinguishes surface/chamber geometry, uses three-dimensional
  intra-chamber spacing, permits intentional host-POI overlap, and rejects
  floating, buried, or out-of-carve sockets.

Only a scoped `git diff --check` ran for this slice, and it passed. StyLua,
strict analysis, Rojo builds, canonical manifest proof, and Play verification
must all be rerun on the exact current source. The chamber agent could not run
the Rokit shims before the restart because they returned `The system cannot
find the path specified`; diagnose the tool path after reboot before treating
that as a source failure.

`src/server/Tests/MapGenerationTests.luau` has a completed restart-safe test
harness patch. It now temporarily installs only missing enabled primitive POI
variants after runtime primitive cleanup, refuses name collisions, validates
the augmented registry, and destroys only the exact test-created Models on
every success/failure path. It also yields once after each seed so Studio does
not raise a Long Running Command dialog. Its partial chamber assertions were
deliberately reverted; update `validateResources` and `validateCaves` for the
new embedded chamber-socket contract after the source passes syntax/type
checks.

`src/server/Tests/ResourceAllocationTests.luau` also yields once after every
seed. An isolated run of the earlier every-five-seeds-yield snapshot passed
with 25,790 resources and 11,990 geography comparisons in 19.548 seconds, but
the exact current every-seed-yield source and the new chamber allocation logic
have **not** been rerun. Do not cite that isolated result as final current-source
proof.

The reporting/profiling source lane is implemented. `MapGenerationSystem` now
times POI preparation/commit, publishes their `POICreation` aggregate, and
times every validated named level-content publisher under
`LevelContentPublication.<name>` plus the aggregate
`LevelContentPublication`. `ResourcePlacement` also has a top-level alias, and
the legacy one-callback registration form remains supported.

`GetGenerationReport()` returns a new deeply frozen runtime snapshot containing
seed/version/digest/party, state, total/Playable/Ready and slowest-chunk
timings, the complete stage-timing map, and all five readiness entries.
`FormatGenerationReport()` serializes it in deterministic stage/level order.
`ManifestValidationReport` now includes deposit count/yield by resource and
reveal, guaranteed/bonus totals and ratio, guaranteed sector distribution and
maximum shares, plus explicit zero valid-path failure counters. Validation
remains fail-closed: invalid manifests throw instead of returning a failure
report. `WorldGenerationReportTests.luau` covers these contracts but still
requires a current-source live run after the normal world reaches `Ready`.

### Process and artifact state at this checkpoint

- Game Rojo still listened on `127.0.0.1:34872` and was connected to the
  `Game` Studio process; lobby Rojo listened on `127.0.0.1:34873`.
- Studio MCP listed only `100 Days on the Moon` (the lobby), and that connected
  session was verified in `Edit`. The correct `Game` Studio was not connected
  to MCP, so its current mode could not be independently queried at this final
  checkpoint. After reboot, identify by PlaceId before any mutation.
- Two normal Studio processes and the user's Roblox Player remained open. No
  disposable test Studio was present, and no protected test job was started.
- The owned continuation artifacts
  `tmp/worldgen-v3-resume-default.rbxlx`, its lock,
  `tmp/worldgen-v3-resume-lobby.rbxlx`,
  `tmp/worldgen-v3-resume-sourcemap.json`, and
  `tmp/worldgen-v3-resume-test-runner.luau` were removed. Older named V3 proof
  artifacts listed later remain intentionally available until final QA.
- Whole-worktree `git diff --check` passed at 22:33 EDT. Preserve the large
  pre-existing dirty tree; do not reset, checkout, stage, or mass-format it.

### Historical resume order

1. Read this section and inspect only the chamber file list above; do not
   rebuild the already-completed V3 architecture from scratch.
2. Restore/check Rokit tool paths, then run scoped StyLua, Luau strict analysis
   with a fresh sourcemap/definitions, both Rojo builds, and `git diff --check`.
   Fix only diagnostics introduced by the chamber delta.
3. Add focused `ChamberContentTests.luau`, update the two old chamber assertions
   in `MapGenerationTests`, and rerun current `ResourceAllocationTests` plus
   representative manifest/chamber proofs. Confirm solo/full geography and
   party-aware digests remain deterministic.
4. Run `WorldGenerationReportTests` after the canonical world reaches `Ready`;
   the reporting/profiling source and focused test are already implemented.
5. Connect MCP to the correct `Game` Studio at `http://localhost:13469`, verify
   PlaceId `114300851838412`, Rojo sync, and Edit mode. Then continue with the
   authored `RescueAstronautTemplate` inspection and canonical Play-to-Ready
   gate described below.
6. Only after `WorldGenerationState == "Ready"`, run the then-current protected
   suite (now expanded to the nine cases below), additional-seed performance
   proof, desktop/mobile visual QA, lighting modes, documentation, cleanup, and
   final completion audit.

## Historical safe-stop state - 2026-08-09

Everything in this section describes the earlier restart boundary. Studio IDs,
Rojo ports, process state, and artifact state are retained only as provenance;
re-query live state before acting.

- Correct Roblox Studio: `Game`, Studio ID
  `d7657026-b33b-4ca6-8655-af9bc9cebf4d`, PlaceId
  `114300851838412`.
- The similarly named `100 Days on the Moon` Studio is the lobby; do not use it
  for game-place QA.
- The correct `Game` Studio was independently verified in `Edit` mode after the
  final proof. Only the Edit DataModel was available.
- No shared-Studio test job is running.
- All subagent-owned runners, strict stubs, sourcemaps, audit probes, and proof
  places were removed.
- Preserve the large pre-existing dirty worktree. Do not reset, checkout, stage,
  delete, or reformat unrelated files.

### Exact final freeze snapshot

- The corrected digest/canonical sampler proof finished before this freeze; no
  implementation or proof job is still running.
- At 22:03 EDT, Studio MCP reported only the lobby-named
  `100 Days on the Moon` session connected, in `Edit` mode. The correct `Game`
  session was no longer connected, so there is no game-place Play server to
  stop or resume.
- Rojo ports `34872` and `34873` were no longer listening. After restart, start
  the game and lobby Rojo servers again and connect the correct `Game` Studio
  to the game project before trusting its DataModel contents.
- Immediately before the Game session disconnected, its Edit DataModel was not
  synced to the current Rojo source: `ServerScriptService.Server` lacked the V3
  modules and `ServerStorage` lacked the mapped `Assets` folder. Do not run the
  canonical bootstrap until the correct game Rojo connection is visibly live.
- `asset_docs_finish` stopped cleanly after editing only
  `docs/WorldAssetManifest.md`. The Section 33 field matrix and audio binding
  truth are now expanded; the stale audio heading was corrected and the scoped
  diff check passed at the freeze boundary.
- `rescue_template_audit` was read-only and changed no files. It proved the
  source-built place contains no `RescueAstronautTemplate`; the prior missing
  `Humanoid` error therefore identifies a malformed same-named authored Model
  preserved in the live Studio place, not a missing source fallback.

## Historical completed-implementation snapshot

At that checkpoint, the V3 vertical slice was described as source-complete:

- deterministic five-region/twelve-sector manifest and namespaced subsystem
  streams;
- eight major and thirty-seven medium geological formations;
- layered heightfield, curved graded raid routes, smaller camp reserve, POI
  pads, and five baked craterlet terrain stamps;
- composition-aware Major/Medium placement with dual four-stud lattices,
  profile-critical probes, a 34-degree fail-closed ceiling, pre-resource decor
  witnesses, hard deterministic Medium quota fallbacks, and the exhaustion-only
  16-stratum rille/trench route-yaw fallback;
- cached allocation-free route-group sampling with separate 24-stud target and
  80-stud formation-recovery blends;
- staged playable-first Terrain writing and monotonic per-level readiness;
- formation-derived exact resource deposits with solo-to-six-player demand,
  oxygen-safe guarantees, protected bonuses, 2,375 raw-fuel safety target,
  stable deposit IDs, and fixed respawn anchors;
- clustered natural decor with catalog/global budgets and deterministic
  perimeter/Halton zero-candidate recovery;
- four primitive playtest POIs co-planned with their host Majors through exact
  fallback-only reservations, including decor-aware continuation past a
  full-safe but witness-hostile transform and the Crimson anomaly;
- drill and Crimson localized chambers with pure preflight validation and one
  shared candidate/build projection for resource and industrial-debris points;
- lighting profiles and four diagnostic lighting modes;
- server-authoritative resource discovery/readiness gates;
- pooled Rock/Metal/Crystal mining presentation;
- bounded local generator-reveal pulse, energy wave, fog fade, dust, cleanup,
  and optional authored audio hook;
- world overlays, diagnostics, catalogs, tests, and architecture/resource/asset
  documentation.

At that checkpoint primitive POIs, ore previews, and primitive natural assets
were playtest geometry, not final art. Generation 5 replaces the natural runtime
path with imported meshes; the current limitations are item 10 at the top.

## Historical canonical proof - predates current geometry guards

The values in this section were measured before the composition-aware slope
guard, host-Major reservation/co-planning, expanded POI search, deterministic
decor fallback, and route-index parity work. They are preserved as debugging
provenance only. They must not be copied into final QA or described as current.

Canonical seed: `104729`
Generation version: `3`
Asset set version: `2`

The manifest digest now uses this exact versioned domain:

```luau
SeedUtil.MakeDigest({
	"WorldManifest",
	tostring(manifest.worldSeed),
	tostring(manifest.generationVersion),
	tostring(manifest.partySize),
	manifest.partySizeTier,
	canonicalEncode(payload),
})
```

`WorldManifestBuilderV3` and `MapGenerationTests` use the same formula. The
explicit normalized-seed domain prevents distinct world seeds from collapsing
onto the same digest, while preserving the hard cross-party-distinct assertion.

| Proof | Result |
|---|---:|
| Solo digest | `6eaee2e5` |
| Repeat-solo digest | `6eaee2e5` |
| Party-six digest | `5eec7371` |
| Formations | 45: 8 major + 37 medium |
| POIs | 4 |
| Raid routes | 6 |
| Caves / carve operations | 2 / 6 |
| Solo resources | 129 total; 75 guaranteed |
| Party-six resources | 142 total; 83 guaranteed |
| Decoration clusters / instances | 51 / 165 |
| Estimated physical decor parts | 640 |
| Baked craterlet stamps | 5 |

Solo, repeat, and party-six `ValidateSampler(..., 16)` calls passed. Solo and
party-six decor were byte-identical.

| Surface proof | Maximum | Violations |
|---|---:|---:|
| Global grid | 29.719442526 degrees | 0 over 35 |
| Raid center/edges | 7.921716866 degrees | 0 over 12.25 |
| Fracture/rille/trench scan | 30.973977369 degrees | 0 over 35 |
| Craterlet-local scan | 19.884884591 degrees | 0 over 35 |

Craterlet center delta reached `-1.894349616` studs. The farthest POI required
socket was `710.448852539` studs from camp.

Resource proof:

| Party | Guaranteed / bonus units | Guaranteed ratio | Raw fuel | Issues |
|---:|---:|---:|---:|---:|
| 1 | 198 / 86 | 0.6971830986 | 2,394.9 | 0 |
| 6 | 228 / 100 | 0.6951219512 | 2,394.9 | 0 |

Both satisfy the 65-75% ratio and the 2,375 raw-fuel target. Crimsonite has one
oxygen-safe primary and two independent backups within the 816-stud Level 5
budget. The farthest required Level 5 material is at radius 804.

## Historical checks - rerun required

These passes were valid for their earlier source snapshot only. At that
checkpoint, the then-current source still required fresh sweeps and a live lane.
The generation-5 status table in `WorldGenerationQA.md` now supersedes that
checkpoint; the numbers below remain historical provenance only.

- Final exact-source `ResourceAllocationTests.Run({ seedCount = 100 })`:
  100 solo/full pairs, 206 allocations, 25,790 resources, 11,990 geography
  comparisons, two intended softlock cases, two radius-boundary cases,
  56.211 seconds, PASS.
- `GeneratorRevealRulesTests.Run()`: 9/9 cases, PASS in isolated Studio.
- Scoped StyLua for V3 target files: PASS.
- Scoped strict analysis for V3 target files: no target diagnostics.
- Default game Rojo build: PASS.
- Lobby Rojo build: PASS.
- `git diff --check`: PASS.
- Global `stylua --check src` still reports only the unrelated pre-existing
  formatting difference in
  `src/server-shared/Vendor/ProfileStore.luau` around line 995. Do not reformat
  that vendor file as part of V3.
- Strict analysis still reports the unrelated pre-existing `GameConfig`
  RifleAlien wave-shape diagnostics around lines 1291/1294.

## Generation 5 continuation order

1. Preserve the completed v4 Map100, focused, resource-allocation, static, Rojo,
   and canonical Play/structural rows only as historical pre-restoration
   evidence. Source has changed for assemblies and rejection diagnostics, so
   none of those rows closes a final-source gate.
2. Finish the final-source integrated Map100 lane and record a result only after
   it reaches a terminal state; do not infer or invent a result from an active
   run.
3. Run the required representative generation-5 Play coverage proportionately,
   recording all stage timings and imported-rock
   source/placed/category/rejection metrics, including
   `VisualEnvelopeRejectedCount`, schema-1 rejection reuse, five assembly types,
   the one Tall Sightline, and outward ejecta.
4. Complete a human/local visual traversal through all reveal bands, shield
   passes, four POIs, both chambers, raid routes, imported-rock clusters, and
   final lighting. Supported read-only capture extraction remains exhausted in
   the documented environment.
5. Add only genuinely measured generation-5 results to
   `docs/WorldGenerationQA.md`; do not reuse generation-3 digests, timings, or
   instance counts.

## Historical protected live test runner

The latest execution is a terminal PASS from before final asset-schema
hardening. Keep this as the reusable runner for a later gameplay- or
placement-changing acceptance pass. After a normal server reaches `Ready`, run
it on the Server DataModel and do not stop Play while its asynchronous job is
active.

```luau
local tests = game:GetService("ServerScriptService").Server.Tests
local existing = _G.__WorldgenProtectedTestLane
if existing ~= nil and existing.status == "Running" then
	error("World-generation protected test lane is already running")
end
local job = {
	status = "Running",
	current = "",
	startedAt = os.clock(),
	elapsedSeconds = 0,
	results = {},
	failures = {},
}
_G.__WorldgenProtectedTestLane = job
local cases = {
	{
		name = "MapGenerationTests",
		run = function()
			return require(tests.MapGenerationTests).Run({ seedCount = 100 })
		end,
	},
	{
		name = "ResourceAllocationTests",
		run = function()
			return require(tests.ResourceAllocationTests).Run({ seedCount = 100 })
		end,
	},
	{
		name = "TerrainHeightmapParityTests",
		run = function()
			return require(tests.TerrainHeightmapParityTests).Run()
		end,
	},
	{
		name = "ChamberContentTests",
		run = function()
			return require(tests.ChamberContentTests).Run()
		end,
	},
	{
		name = "WorldGenerationReportTests",
		run = function()
			return require(tests.WorldGenerationReportTests).Run()
		end,
	},
	{ name = "FoundationDataTests", run = function() return require(tests.FoundationDataTests).Run() end },
	{
		name = "FoundationRunRulesTests",
		run = function()
			return require(tests.FoundationRunRulesTests).Run()
		end,
	},
	{
		name = "TutorialFoundationTests",
		run = function()
			return require(tests.TutorialFoundationTests).Run()
		end,
	},
	{
		name = "GeneratorRevealRulesTests",
		run = function()
			return require(tests.GeneratorRevealRulesTests).Run()
		end,
	},
}
task.spawn(function()
	for _, case in cases do
		job.current = case.name
		local startedAt = os.clock()
		local ok, value = xpcall(case.run, debug.traceback)
		if ok then
			job.results[case.name] = { elapsedSeconds = os.clock() - startedAt, report = value }
		else
			job.failures[case.name] = { elapsedSeconds = os.clock() - startedAt, error = tostring(value) }
		end
	end
	job.current = ""
	job.elapsedSeconds = os.clock() - job.startedAt
	job.status = if next(job.failures) == nil then "Passed" else "Failed"
end)
return job
```

Poll without mutation:

```luau
local job = _G.__WorldgenProtectedTestLane
return job and {
	status = job.status,
	current = job.current,
	elapsedSeconds = if job.status == "Running" then os.clock() - job.startedAt else job.elapsedSeconds,
	results = job.results,
	failures = job.failures,
} or nil
```

## Remaining acceptance work

1. Run the representative generation-7 Game Play follow-ups. The final-source
   18-seed manifest/validator/preflight sweep passed, while the canonical
   Play/structural audit, integrated v4 100-seed manifest/sampler sweep, focused,
   resource-allocation, static, and build gates are recorded above only as
   historical pre-restoration evidence; the final-source integrated result must
   be recorded after completion.
2. Perform visual traversal checks at camp and reveal Levels 2-5: readable
   formations, natural shield passes, all four embedded POIs, both
   return-readable chambers, routes home, imported-rock tint/burial/collision,
   clutter, and craterlets. This requires a human/local viewport or a future
   environment with a targetable capture path. An explicitly approved
   `StudioCaptureService` screenshot permission would also unlock the prepared
   PNG-buffer path; no permission prompt was requested automatically. All
   supported non-interactive capture paths were exhausted without a visual
   result.

## Current documentation contract

- `ResourceProgression.md` now explains that compacted Material plans retain
  every continuation, with protected Bonus continuation only as redundancy.
- `MAP_GENERATION.md` now describes the exact Init/Start publisher boundary,
  shield-boundary bands and passes, imported-rock registry/publication contract,
  five digest-covered rock assemblies, exact manifest-category ownership,
  schema-1 four-reason rejection persistence/reuse, four placement-review modes,
  composition guard, 24/80 route blend, fallback-only POI co-planning,
  decor-aware hosted-POI continuation, pre-resource decor witnesses, hard
  Medium quota fallback, exhaustion-only 16-stratum route-yaw fallback, shared
  cave/debris projection, deterministic final decor fallback, schema-2 report
  transport, and the historical protected runner.
- `WorldGenerationV3.md` now summarizes the same exact architecture, records
  the 18 representative seeds and evidence-era boundary, and names
  `TerrainHeightmapParityTests` as a required protected regression.
- `WorldAssetManifest.md` now records the six imported categories, audited
  source inventory/envelopes, five assemblies and their roles, dedicated Tall
  Sightline promotion, exact-category publisher boundary, rejection record
  schema, diagnostic overlays, tint/determinism/runtime hierarchy, and the split
  imported-versus-IndustrialDebris collision contract.

`docs/WorldGenerationQA.md` separates generation-7 current/pending evidence,
generation-6 and generation-5 provenance, and historical generation-3
measurements. The terminal
historical capture blocker
is recorded without claiming a visual result. It records the completed v4
static/build, seven-case snapshot, focused, 100-seed resource-allocation, and
integrated 100-seed `MapGenerationTests` proofs plus the canonical generation-5
Play and structural audit as historical pre-restoration evidence, not as final
assembly proof. The record must still be extended with a terminal final-source
integrated result, representative Game Play metrics, and human/local rendered
traversal evidence; its current existence does not make the task finished.
