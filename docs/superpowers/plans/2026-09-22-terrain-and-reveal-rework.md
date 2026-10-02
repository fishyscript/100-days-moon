# Lunar Terrain and Reveal Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking. User checkpoints below are explicit pauses requested by the user; continue past each only after acceptance.

**Goal:** Deliver the approved lunar terrain, ore, and reveal direction through five playable review gates.

**Architecture:** Extend the existing generation and publication systems with a reusable Blender geology/material kit. Keep access and resource gameplay server-owned, while a dedicated client boundary presentation follows the authoritative exploration radius and terrain. Prove the highest-risk appearance first, then expand only accepted work.

**Tech Stack:** Blender 4.4.3; Roblox Studio; Luau; Rojo 7.7.0; StyLua 2.5.2; existing PBR materials, particles, beams/meshes, and test modules. No new dependency is currently required.

**Spec:** ../specs/2026-09-22-terrain-and-reveal-rework.md

**Plan level:** Gated delivery roadmap. Each production phase starts from the previous accepted playable result; visual tuning is measured in Studio rather than invented from concept images. This document does not authorize a publish.

## Global Constraints

- All script changes live in the repository and sync through Rojo.
- Preserve existing uncommitted work. Establish the baseline from the full current working tree.
- Confirm the Game place/test copy and Rojo source before any Studio edits.
- Keep server access/readiness, startup confinement, seeded generation, POI sockets, raid paths, oxygen reach, resource coverage, and mining lifecycle contracts.
- Preserve the current reveal radii: 128, 256, 400, 640, and 1024 studs.
- Preserve the rock ceilings: 420 imported instances; 1110 imported published parts; 1200 combined decor parts.
- Use --!strict and existing GameConfig configuration ownership.
- No automatic commits or publication.
- Gate 1 through Gate 5 require explicit user acceptance. Technical verification is the agent's responsibility before presenting each gate.

## Review Focus

1. Boundary visibility on high ridges and at the lowest graphics settings: no floating edge, gaps or invisible collision surprise. Owned by Tasks 1 and 5.
2. Joining, respawning, rapid upgrades and generation delay: no stale frontier, replayed transition or access before readiness. Owned by Tasks 1 and 5.
3. Added vertical travel: no oxygen-trap route, impassable camp approach, blocked POI or stranded raid path. Owned by Tasks 3 and 5.
4. Mineral camouflage: a nearby ore remains recognizable and mineable on touch; every stage matches its anchor and collider. Owned by Tasks 2, 4 and 5.
5. Dense views and distant content loading: preserve mobile readability, bounded transparent effects, deterministic output and stable publication budgets. Owned by Tasks 2 through 5.

## File and asset ownership

- assets/models/lunar-geology/: new Blender scene/build/export artifacts for the modular geology kit; reusable export reports and material maps.
- assets/materials/lunar-terrain/: new terrain material maps and their imported-material registration records.
- assets/models/lunar-ores/: new ore source scenes and exported Large/Medium/Small/Fragment/Chunk assemblies.
- assets/vfx/reveal-boundary/: new dust/shimmer textures and import records if existing suitable assets cannot cover the approved effect.
- default.project.json: only accepted game-place asset mappings; preserve ignoreUnknownInstances for authored branches.
- src/shared/Config/MapGenerationConfig.luau: terrain envelope, broad relief and protected area configuration.
- src/shared/Config/FormationCatalog.luau and RegionCatalog.luau: formation composition and existing region identities.
- src/shared/Config/DecorCatalog.luau: rock categories, material palette, geometry limits and presentation budgets.
- src/shared/Config/MiningConfig.luau: existing authored resource naming and presentation settings; preserve gameplay values.
- src/shared/Config/GameConfig.luau: existing MAP_REVEAL configuration ownership.
- src/server/Modules/TerrainHeightmap.luau and TerrainWriter.luau: consistent sampled/generated elevation and material selection.
- src/server/Modules/WorldManifestBuilderV3.luau, RockAssetRegistry.luau and ImportedRockPublisher.luau: deterministic placement, accepted asset validation and bounded publication.
- src/server/Systems/MapRevealSystem.luau: authoritative readiness/containment and removal of obsolete visible fog publication.
- src/client/Controllers/RevealBoundaryController.luau (new): persistent nearby boundary visuals and proximity feedback.
- src/client/Controllers/GeneratorRevealPresentationController.luau: one-shot upgrade presentation and removal of its dependency on visible fog Parts.
- src/shared/Modules/GeneratorRevealRules.luau: shared pure reveal-state calculations; add separate pure visual rules only when needed by both tests and presentation.
- src/server/Systems/OreSpawner.luau and current mining/interaction controllers: preserve their contracts; change only if required to integrate approved models.
- docs/WorldAssetManifest.md, WorldGenerationV3.md and WorldGenerationQA.md: final asset contracts and current evidence.

## Task 0: Establish a safe current baseline

**Deliverable:** an identified Game-place test target, preserved source baseline, exact asset inventory and repeatable comparison setup.

- [x] Connect Studio and identify the Game place or agreed test copy; confirm its identity before edits.
- [x] Record the current working-tree state without reverting, stashing or committing unrelated changes. If isolation is needed, preserve the complete dirty baseline rather than starting from clean HEAD.
- [x] Capture fixed-seed screenshots from camp, a basin, a ridge and the reveal edge using repeatable camera positions.
- [x] Inspect current ServerStorage.Assets.Rocks and Resources in that place. Record category/template names, MeshIds, texture mappings and source/model ownership.
- [x] Verify one mesh-and-texture import can be loaded by the intended experience owner. Record any user action needed for asset ownership or moderation.
- [x] Establish baseline generation times, imported asset counts and local performance under low/high quality. Test the reveal level-1 to level-2 path without changing gameplay.
- [x] Record exact test/build commands, the baseline source revision/snapshot and known unrelated failures.

**Baseline evidence:** [Chunk 0 report](../../terrain-rework-chunk-0-baseline.md). Existing owner-matched mesh/material loading is verified; fresh Blender uploads and published loading remain later checks.

**User involvement:** provide/connect the intended Game place/test target and confirm it. No separate aesthetic review here.

## Task 1: Prove the reveal replacement on current terrain — GATE 1

**Deliverable:** a playable reveal effect at one existing frontier, before full-map art production.

- [x] Implement the persistent effect as client presentation driven by the existing server ExplorationRadius and ExplorationCenter. Keep collision and periodic server correction authoritative.
- [x] Use the existing terrain query/sampler evidence to place the nearby edge on the surface and support slopes, elevated cameras and long sightlines.
- [x] Add bounded local dust and a restrained reactive shimmer. The edge/warning remains usable if particles are reduced or disabled.
- [x] Separate persistent edge visuals from the one-shot upgrade pulse. Remove visible fog Parts and their touch-to-delete behavior from the prototype lane; do not leave a second hidden dependency on FogLayers.
- [x] Exercise server readiness delay, level increases, rapid successive changes, cancellation, join, respawn and maximum level. Reveal territory remains monotonic.
- [x] Run GeneratorRevealRulesTests and LevelBoundaryRulesTests; extend meaningful state tests for newly added behavior.
- [x] Capture far/near/contact/upgrade views from flat ground and a ridge at low/high graphics quality. Confirm raids/items retain their boundary rules.
- [x] Present the playable result and measured cost.

**Accepted 2026-09-26:** User approved the prototype with more dust and authorized chunk 2. Dust revision completed; see the chunk-1 review report. Separate network-client late join and physical mobile checks remain deferred to integration.

**USER CHECKPOINT 1:** Does the edge look natural? Is it clear before collision? Is the dust restrained? Does an upgrade feel satisfying? Does it avoid looking like an oxygen dome? Stop here for acceptance or iteration.

## Task 2: Establish a reusable art sample — GATE 2

**Deliverable:** one small Studio crater-to-ridge route using imported Blender work.

- [x] Author a compact sample kit: fractured slab, broad boulder, low rim/shelf and a small rubble cluster with simple collision where required.
- [x] Create coordinated fine-regolith, bedrock and basalt material samples with broad readable detail; produce shared maps rather than unique high-resolution sets per rock.
- [x] Build Coal, Iron and Lunacite specimen models demonstrating mostly neutral host rock and readable close-range mineral shapes.
- [x] Export and reimport the sample meshes. Verify scale, normals, UVs, buried bases, bounds and collider separation.
- [x] Import into the confirmed test place and persist the accepted source assets/mappings. Check how runtime palette tint affects the authored maps.
- [x] Assemble the short route under the actual game lighting, using Gate 1's accepted edge as context.
- [x] Verify walking/camera clearance, nearby mobile recognition and far/near views on low/high graphics settings. Studio device emulation was used; physical mobile validation remains an integration check.

**USER CHECKPOINT 2:** Approve the actual Studio material look, rock shapes, darkness, ore visibility and sense of scale. This freezes the art target before building the full kit. Stop here for acceptance or iteration.

## Task 3: Change procedural elevation and composition — GATE 3

**Deliverable:** a repeatable seeded map with meaningfully different heights and navigable region identities.

- [x] Tune broad relief and formation profiles, then adjust Terrain write bounds and validation together. Do not merely increase every noise amplitude.
- [x] Preserve the camp reserve, POI pads, raid slope constraints, chamber access and the current reveal radii.
- [x] Give each existing region the landform identity shown in the accepted references; avoid five visibly concentric biome rings. User accepted geography after the all-region review; regional art expansion remains task 4.
- [x] Use the approved sample materials/meshes to expose scale and traversal issues without requiring the complete decoration library.
- [x] Run TerrainHeightmapParityTests, ShieldBoundaryTerrainTests, resource-placement tests and the configured representative seed set. The final 18-seed matrix passed 16; seeds 23/25 also failed on the untouched version-8 baseline. See the chunk-3 report.
- [x] Check the slowest/newly constrained seeds, and inspect real walking routes to required content and back to camp under the existing oxygen rules. Local region walks, a short oxygen return and 12/12 native POI paths pass; the continuous expedition remains the next check.
- [ ] Capture a short traversal through all five reveal levels; verify all required POIs and raid corridors remain accessible.

**USER CHECKPOINT 3:** Is the elevation dramatic enough? Are routes understandable and comfortable? Does movement feel natural without constant jumping or excessive detours? Stop here for acceptance or iteration.

**Geography accepted 2026-09-26:** User said the terrain feels good and requested slightly rougher textures. The user imported the rougher maps into FishyStudio; native ownership/retention, matched terrain/mesh bindings, saved JSON/RBXMX, full Game build and fresh Play appearance checks now pass. Use `assets/materials/lunar-terrain/bold-v3/rough-pass/` for subsequent exports. The texture follow-up is complete and chunk 4 is ready to begin. Continuous five-region traversal stays on the gate-5 integration checklist. No chunk-4 production expansion has started.

## Task 4: Complete regional geology and ore integration — GATE 4

**Deliverable:** all five regions use the approved kit; all nine resources use consistent authored lifecycle models.

- [x] Expand the accepted kit into low/medium/tall formations and small/medium/upright loose rocks while respecting the current category envelopes.
- [x] Add pale ejecta faces, dark fracture slabs, elevated broken ridges and restrained anomaly geology using shared material families.
- [x] Integrate placements through the existing registry/manifest/publisher; preserve route, camp, resource and POI clearances on the reviewed seed. The wider chunk-5 sweep found placement failures requiring stabilization.
- [x] Author Large, Medium, Small, Fragment and Chunk templates for each of the nine existing resources: 45 runtime templates, with meshes/materials reused where appropriate.
- [x] Retain one direct GameplayCollider per template, correct names including the Rosalight authored mapping, stable stage anchors, visual/collider agreement and the current rewards.
- [ ] Verify the actual Large-to-Medium-to-Small-to-exhausted sequence and pickup interaction on flat and inclined hosts. Keep near-range mobile ore recognition reliable.
- [ ] Run ImportedRockPublisherTests and ResourceAllocationTests plus existing mining suites selected from the affected code paths.
- [ ] Inspect complete-region views and mine representative deposits using desktop and touch input.

**USER CHECKPOINT 4:** Do the regions feel distinct and coherent? Can you identify nearby ores without finding them trivial to spot across the map? Do the mining stages look natural? Stop here for acceptance or iteration.

## Task 5: Integrate, measure and play a complete run — GATE 5

**Gate 4 accepted 2026-09-27:** User approved the integrated regional art and authorized chunk 5. Native asset, stage and fade proofs are in the chunk-4 review report. Outstanding touch-input, full expedition, pickup and performance checks carry into this final integration pass.

**Chunk 5 status:** Native desktop mining, fuel carrying/activation, coal carrying/release, normal-publisher checks, phone-emulator boundary fallback and server boundary correction are verified. Final seed testing exposes production placement/allocation failures; Gate 5 is not accepted. See the [review](../../terrain-rework-chunk-5-review.md) and [stabilization proposal](../../terrain-rework-chunk-5-stabilization-plan.md). No production generation code changed during this verification pass.

**Deliverable:** tested interaction between final terrain, assets, reveal transitions and the survival loop.

- [ ] Run all reveal levels on the final geography and imported art, including boundary contact on high ridges, rejoin/respawn, delayed readiness and fast upgrades.
- [ ] Confirm client effects stay bounded and clean up after state changes. Test low graphics with reduced particles and preserve a clear boundary cue.
- [ ] Run relevant focused suites, the configured representative seed matrix, and a final 100-seed manifest/sampler sweep on the final source. Register normal publishers for WorldGenerationReportTests.
- [ ] Measure generation/loading and dense-view rendering against Task 0. Record hardware/graphics settings and distinguish desktop emulation from a physical mobile device.
- [ ] Exercise actual ore mining, carrying, camp return, POI/chamber access and an enemy raid on representative authored runs.
- [ ] Fix discovered regressions, rerunning affected checks after fixes; avoid blanket repeats without a relevant change or unresolved issue.
- [ ] Produce a short final report separating source/build results, Studio runtime proof and untested published behavior.

**USER CHECKPOINT 5:** Play a short session covering exploration, mining, an upgrade, a return to camp and a raid. Confirm feel/readability and test a real phone or tablet before claiming mobile performance. Stop here for final acceptance.

## Release decision

After Gate 5, present the exact diff and verified asset list. Human review is required before committing. Publishing the Game place requires separate explicit authorization. Following an authorized publish, verify asset loading and representative behavior in a published server; do not infer that proof from Studio.

## Verification commands and evidence format

Run focused checks in the confirmed disposable Game test context, using the project's normal bootstrap where required. Example for already existing focused modules:

~~~luau
local tests = game:GetService("ServerScriptService").Server.Tests
for _, name in {
    "GeneratorRevealRulesTests",
    "LevelBoundaryRulesTests",
    "TerrainHeightmapParityTests",
    "ShieldBoundaryTerrainTests",
    "ImportedRockPublisherTests",
} do
    print(name, require(tests:FindFirstChild(name)).Run())
end
~~~

Run only the affected subset at intermediate gates. The final sweep is:

~~~luau
local tests = game:GetService("ServerScriptService").Server.Tests
print(require(tests.MapGenerationTests).Run({ seedCount = 100 }))
~~~

For touched Luau files, run StyLua check on those paths. Build with the verified Rojo version:

~~~powershell
rojo build default.project.json --output tmp/terrain-rework-verification.rbxlx
git diff --check
~~~

For each gate report: exact source/assets used, seed/camera/graphics settings, images or footage, checks passed/failed, known limitations, and the concrete questions requiring user acceptance.
