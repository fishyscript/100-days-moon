# Expedition POIs and buried supplies implementation plan

> For agentic workers: use superpowers:executing-plans for inline execution.

**Goal:** Integrate the four approved expedition POIs, biome outcrops and six food models into a 3,072-stud survival map.

**Architecture:** Extend the existing seeded world manifest and POI prefab pipeline. Reuse existing terrain archetypes, encounters, mining requests and world-item storage/consumption. Outcrop rewards and depletion remain server owned. Client LOD selection changes visuals only; collision, sockets, encounters and reveal eligibility remain authoritative.

**Tech stack:** Strict Luau, Rojo, native Roblox mesh assets, Blender import preparation, existing Luau CLI test harness and Studio validation.

**Spec:** User approved 3,072 diameter, one of each new POI alongside current sites, mainly food with occasional existing materials, and oxygen upgrade rebalance without refill stations. Habitat/Relay belong to level 4; Mass Driver/Containment to level 5. Existing ten astronaut rescues remain unchanged. On October 1 the user authorized committing existing work first, implementing in the current main checkout, then committing the new work separately. Baseline commit: `617e61d910a04fece12fa3fa915e847c82e52aaa`.

## Global constraints

- Preserve existing scripts, art and unrelated systems. No script Source edits through Studio. No place publication or remote push is part of this request.
- Use the approved Blender exports; retain independent collision and marker contracts. Import into the confirmed survival place, then export repo-owned native models.
- First two reveal diameters remain 256/512. Later bands expand to 1,024/1,792/3,072, subject to placement tests.
- Starting oxygen remains 45. Initial upgrade balance is 90/165/300; the planned maximum used by world generation must match the final upgrade.
- Four additional hosts reuse existing formation archetypes. Their existence, placement, count and readiness must be validated; never quietly drop a required POI.
- No astronaut additions, outcrop respawns, new enemy archetypes, refill station feature or new currency.
- All tuning belongs in GameConfig or its required configuration catalogs. No new client reward remote.

## Review focus

- Seed determinism and exact 16-POI/10-astronaut counts; the original two caves survive.
- Large footprint placement and terrain grounding; one fit across intact/exposed/spent outcrop states.
- Unrevealed content cannot be mined or made visible by LOD changes.
- Two simultaneous mining requests cannot duplicate rewards. Capacity rejection cannot consume a stage.
- Six foods work through pickup, bracelet storage, release and consumption.
- Collision remains active while visual LOD changes; mobile mining uses existing input and reach checks.
- Report source, build, native asset and Play verification separately.

## Tasks

### 1. Capture the existing project

- [x] Review pending files and exclude local scratch, dependencies and Blender backups.
- [x] Build game and lobby, run existing class integration tests, format source.
- [x] Commit existing project work on main before integration.

### 2. Prepare and install native assets

Files: `tools/expedition-integration/`, new native models beneath the two existing art-pack directories, `default.project.json`.

- [x] Build a native-import bundle with unique model/LOD/stage names and measurable axes/scale. All 33 asset groups / 391 visual meshes pass FBX round-trip bounds and UV checks.
- [x] Import four POIs with three visual LODs each, fifteen outcrop stages and six foods.
- [x] Build canonical PlacementRoot/Footprint/Visuals/Collision/Sockets prefabs from supplied metadata; preserve bottom-centered food/outcrop roots.
- [x] Validate templates and geometry, serialize native asset libraries, map them into Rojo.
- [x] Do not enable required definitions before their assets are available.

### 3. Expand world placement and balance

Files: `src/shared/Config/{GameConfig,POICatalog,FormationCatalog,MapGenerationConfig}.luau`, `src/server/Modules/{WorldManifestBuilderV3,MapGenerationValidator}.luau`, `src/server/Tests/{POIExpansionTests,MapGenerationTests,UpgradeCatalogTests}.luau`.

- [x] First add failing tests for exact new totals, reveal bands, host uniqueness, oxygen reach and unchanged rescues/caves.
- [x] Add one new POI per approved ID; use existing sword/rifle enemy types with bounded encounter counts.
- [x] Add four unique hosts using existing terrain archetypes and update explicit generation contracts.
- [x] Increase outer reveal bands and tank capacities; bump generation/asset-set versions.
- [x] Run configuration tests and representative seeded generation checks before broader sweeps.

### 4. Implement buried supplies and foods

Files: new `src/shared/Config/OutcropConfig.luau`, `src/shared/Modules/OutcropRules.luau`, `src/server/Systems/OutcropSystem.luau`, relevant manifest/validation types, `MiningSystem.luau`, `GameConfig.luau`, new `src/server/Tests/OutcropRulesTests.luau`.

- [x] Add failing deterministic reward, state transition, reveal, finite-value and capacity regressions.
- [x] Register six foods and readable descriptions using existing consumption/storage routes.
- [x] Generate seeded regional outcrop locations with bounded placement attempts, terrain contact fitting, POI/route/resource clearance and explicit diagnostics.
- [x] Register outcrop publication before the corresponding level is declared ready.
- [x] Route existing validated mining requests to server-owned outcrop state. Expose on the first break, release finite rewards on depletion, retain spent ground dressing.
- [x] Food predominates; material pools contain only existing resources available in that region. Preserve existing renewable organic-processor food loop.

### 5. Add POI visual LOD selection

Files: new `src/shared/Modules/POILODRules.luau`, `src/client/Controllers/POILODController.luau`, `POIRuntimePublisher.luau`, GameConfig and dedicated tests.

- [x] Test distance bands, hysteresis, reveal gating, removal and streaming reattachment.
- [x] Keep collision/sockets separate from client visuals. Use bounded periodic updates and cached records instead of per-frame hierarchy scans.
- [x] Check near/intermediate/far selection and reveal transitions with native client fixtures; record actual network streaming stress as manual release QA.

### 6. Verify and commit integration

- [x] Format touched source and run focused tests, Rojo builds and seeded manifest checks.
- [x] Inspect native asset bounds, sockets, ground support and sampler accessibility through all four sites; full player traversal remains manual QA.
- [x] Run native mining/food API smoke checks and LOD reveal fixtures, test capacity/rollback rules, and record unverified combat, touch input and network streaming stress.
- [x] Update design/world-generation/asset documentation to the final behavior.
- [x] Review the scoped diff, fix findings and prepare the integration for the separately authorized main commit. No push or publication.

## Verified implementation

The prior-work checkpoint is commit `617e61d`. The integration is prepared for
the separately authorized commit on main; no push or publication is authorized.

Nineteen native roots are installed and pass native serialization round trips.
The final source implements the 3,072-stud map, four additional POIs/hosts,
oxygen capacities 90/165/300, up to fifty finite outcrops, six recovered foods and
client visual LOD selection. The original ten rescues and two caves remain.

Fresh whole-change review found a Battery loot validator defect; its regression
and the native asset registry now pass. Native generation found competing
Crimsonite primary hosts and an overconstrained starting cache ring; both were
reproduced and corrected. Two loot sockets below voxel Terrain were raised and
their native prefabs re-exported. All 2,208 skirt probes pass on seed 104729, and
all fourteen enemy sockets and eight entrances have physical support.

The user enabled the finite ordinary server Script launcher. It passed all six
food storage/release/consumption paths, one complete cache mining cycle, finite
reward release and rejection at all 44 locked caches. Seeds 104729, 151091449
and 9302026 passed native manifest/sampler validation, with sixteen POIs, two
caves and 46/46/49 caches. Repeating 104729 preserved digest 28fee41f. Client
fixtures passed near/mid/far LOD selection, reveal/readiness gating and removal/
reattachment for all four native libraries. Source tests, compilation, formatting,
the disabled launcher artifact and both Rojo builds pass.

Evidence is saved under `assets/models/expedition-runtime/` in
`native-server-checks.json`, `play-verification.json` and
`checkpoint-verification.json`. Full combat/player traversal, touch controls and
bracelet UI, actual network streaming stress, oxygen/food tuning and device
performance remain manual release QA. The measured roughly 13-second Playable /
24-second Ready startup exceeds the existing 10/22-second warning targets.

## Correct diagnostic execution

The earlier Play Command Bar instructions were wrong. Its independent module
cache lacks the normal server's initialized systems, so waiting or repeating
the command cannot fix the apparent readiness failure. No gameplay initialization
should be changed to satisfy that separate test environment.

For future checks, import `assets/models/expedition-runtime/ExpeditionPlayQA.rbxmx`
under ServerScriptService during server Play and manually enable its Script.
It is disabled on disk, guarded to Studio and the exact Game place, finite,
and outside both normal Rojo projects. It waits for the initialized world and
active player, runs the existing tests, and reports State on the Script and
ServerStorage.ExpeditionIntegrationChecks. It does not move the player/camera.
MCP does not install or enable it, and no module capabilities are changed.

## Implementation decisions

These preserve the chronological rulings from the execution ledger, including
their limitations and what a wrong decision would cost:

1. Recover textures from original embedded GLB bytes after FBX dropped their
   paths. A wrong map assignment would require an appearance repair; native
   texture and asset checks passed.
2. Split seven mixed-map assemblies into fourteen native meshes. A wrong split
   could introduce seams or added rendering cost; geometry/UV checks passed.
3. Generate contact footprints from every authored excavation stage and keep
   one anchor across depletion; prefer nearby POI locations before regional
   fallback. A bad fit would expose seams or move scraps. Native anchors and
   actual terrain skirts passed. Originally strict counts were superseded by
   decision 9 after a native generation failure.
4. Reserve clearance against the maximum-party resource allocation. This keeps
   cache geography independent of crew size, at the cost of fewer valid sites.
5. Use the approved initial oxygen/food balance, while leaving travel enjoyment
   for gameplay observation. If too generous or restrictive, tuning is needed.
6. Require native engine evidence before the integration commit. The targeted
   generation, grounding, interaction and LOD gates now pass. Full combat,
   touch, actual network streaming stress and device performance remain release
   QA; source/native fixtures cannot establish safe release behavior by themselves.
7. Exclude push and publication, as the user authorized local commits only.
   These changes remain unpublished until a separate release action.
8. Reuse CollapsedBasin for containment so the existing Crimson anomaly retains
   its unique guaranteed primary resource. A silhouette mismatch would require
   terrain tuning; the allocator is unchanged and native seeds pass.
9. Treat cache counts as reported targets and widen starter clearance from
   100 to 84 studs. Unfit optional caches are omitted instead of aborting world
   generation. The cost is fewer food finds on some seeds; all clearance rules
   and required POI/cave/resource guarantees remain intact.

No minor code-review findings were deferred. The manual release checks above
are explicitly unverified, not represented as passing tests.
