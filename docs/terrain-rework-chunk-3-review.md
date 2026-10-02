# Chunk 3 — procedural elevation and composition

Status: the user accepted the elevation and movement with “Yes they feel good, the textures could be a bit rougher though.” Geography is approved. The rougher material follow-up is imported, saved and verified in the Studio gallery and fresh Play terrain. Ready for chunk 4. Focused, three full-party, checkpoint, three normal Play and local walking checks pass. The 18-seed matrix passes 16 seeds; two hosted cargo-lander reservation failures also occur on the untouched version-8 Game baseline. Full continuous traversal remains an integration check.

The user approved B / Bold V3 and authorized chunk 3. This chunk changes seeded geography while preserving camp, reveal radii, POI foundations, raid corridors, chambers and resource guarantees. The full geology kit and production ore lifecycle remain chunk 4.

## Current source revision

- Preserve the inner regional/broad amplitudes of 6/9 studs through radius 400, then smoothly increase to 12/12 by radius 640. Existing long wavelengths and fine detail remain. This protects the starter and lander placement domains while strengthening outer relief.
- Escarpments widen from 80–150 to 180–260 studs. A new explicit profile preserves the authored crest height and a flat central shelf, with smooth shoulders budgeted against the existing 24-degree feature limit.
- Major rilles widen from 80–180 to 180–240 studs, with a steadier width and a separate conservative depth budget. Existing placement and slope rejection remain authoritative.
- Ejecta fans now widen along their local direction while staying inside the existing influence envelope.
- Major crater rim transitions widen from a 0.25 to 0.35 radius ratio only in reveal levels 4–5. The starter impact crater and medium craters retain their previous settings.
- Surface maximum 72 to 104 and voxel-write top 80 to 112 move together. Generation version advances from 8 to 9. Added ratios are validated before generation.

Raising the write top adds eight voxel layers. The focused engine and sample Play timings below support this revision, but three local Play runs are not a performance benchmark.

Wide escarpments can use the existing deterministic yaw fallback, with every candidate still passing the full geometry, slope, POI and decor checks. Seed 16180339 demonstrated the need: its original orientation candidates exhausted placement, while the rotated candidate passed.

Resource allocation now samples POI-padded ground for both party sizes. Seed 8675309 exposed a deposit centre 12.024 studs beyond a POI footprint whose four-stud slope stencil reached into the ten-stud pad blend. Its stored slope was 12.616 degrees while the final ground was 13.573. Sampling the padded terrain fixes that discrepancy and preserves the existing 12-stud clearance. A tested clearance increase was discarded because it unnecessarily removed a Coal bonus site on seed 10. ResourceCatalog is byte-identical to the baseline; rewards and demand targets are unchanged.

The baseline startup timeout reproduced after an 8.09-second manifest computation, before validation completed. Runtime generation now supplies an optional 0.08-second checkpoint callback at candidate and phase boundaries, and Init yields between computation and validation. Init still waits for completion, all reveal readiness remains false during computation, and seeded Random draws are unchanged. Seed 104729 made 491 checkpoint calls and 46 yields; its digest `59ad9e67` matched the no-yield calculation.

## Verification record

Before changes, TerrainHeightmapParityTests passed 8,260 indexed/full-scan checks and ShieldBoundaryTerrainTests passed 9,264 samples across all five levels. ResourceAllocationTests failed before changes on its existing `per-player Coal recipes no longer total 2` fixture; the economy is outside this chunk.

The new TerrainReliefTests first failed against the old sampler: the escarpment crest reached 16.239 studs instead of its authored 20. Final-source engine reruns now pass all 23 cases, reaching exactly 20 studs with maximum feature slope 17.744 degrees. They also pass 8,260 sampler-parity checks and 9,264 shield-boundary samples across all five levels. After the Studio restart, all nine scoped source files matched the running Game scripts byte-for-byte.

The current revision passes StyLua, diff whitespace checks, the scoped Rojo build and the full Game project build. Fresh-sourcemap Luau analysis reports no diagnostics on the new terrain implementation lines, but still reports preexisting errors elsewhere in the builder, validator, existing tests and dependencies; it is not a clean project type check. The read-only seed harness uses the production 16-stud validation grid, actual POI registry, manifest/resource/accessibility checks, and separate 24-stud height histograms.

The final-source 18-seed engine matrix passes 16 seeds on the production 16-stud validation grid. Seeds 23 and 25 fail while reserving the `EjectaFanLandmark` for its hosted `CrashedCargoLander`; the same failure occurs on the untouched version-8 Game baseline, so these are not new terrain regressions. The [seed-23 baseline record](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk3-evidence/seed23-baseline-limitation.json) includes a discarded fan-yaw probe; no source change from that experiment was retained. Some matrix runs execute repository source as local console closures to avoid Edit-mode require caching; they never assign `Script.Source`. These are engine calculation checks, not normal-bootstrap or traversal proof.

Full-party (six-player) engine checks pass on seeds 10, 8675309 and 16180339. Three normal Play runs of seed 104729 produced the same `59ad9e67` digest. Playable/ready times were 13.090/17.386, 11.388/15.677 and 12.455/17.474 seconds. Recorded slowest-chunk times for the first two runs were 0.04501 and 0.04635 seconds. The single pre-change baseline run measured 18.454/26.490/0.14386 seconds; this is context, not a benchmark or speedup claim.

The seed-104729 24-stud height sample spans 8–62.094 studs in version 9 versus 8–56.053 in version 8. Level 3 peaks at 55.350 versus 46.050 studs, and the Broken Basalt escarpment's authored crest rises to 23.831 from 12.485 studs. These show the intended stronger outer relief while the minimum terrain bound remains at 8 studs.

The existing MajorRille width test was updated to the new 180–240 range. The historical seed-23 digest/transform golden cannot be re-pinned while the actual version-8 registry baseline fails before a manifest is produced. The seed-59 fallback fixture remains unchanged. The full 100-seed suite is explicitly deferred to gate 5 rather than counted as passing here.

A temporary Studio-only review bridge is mapped only in chunk3.project.json. Explicit server Bindable invocations can inspect the live manifest, apply V3 sample materials, add fuel through the real generator API, or visit collision-checked region points. `MaterialVariant.BaseMaterial` cannot be changed by a Script, so three target-specific V3 variants were prepared in Edit; the Play bridge clones those variants for Rock, Slate and Basalt. All three runtime overrides applied with white Terrain tint and 12-stud tiles, without changing global Lighting. The bridge is absent from default.project.json, creates no client remote and does not automatically change gameplay. Production source is mirrored into the canonical repo only after checking its original hashes; the integration evidence records matching destination hashes.

Native screenshots of reveal levels 1–5 were inspected. Distant landforms still look quite dark, and existing production ores remain a chunk-4 concern. Real `PathfindingService` requests from camp to all 12 POI centres returned `Success` for paths 194–855 studs long; that is route feasibility evidence, not proof that each path was walked. One short outward-and-return walk at normal WalkSpeed 10 followed 25 waypoints from z −80 to −150 and back in 14.309 seconds: health stayed 100 and oxygen went 45 → 36.4 minimum → 43.9. The active first-contact tutorial used its existing 0.8 drain multiplier. An earlier depleted-oxygen capture and a navigation attempt aborted by restart are not counted as passes. The completed local level-3–5 results are recorded below.

The scoped Rojo project now restricts sync to Game place 114300851838412. The lobby place is not an authorized test target.

## Next required checks

1. Begin chunk 4's regional geology and ore lifecycle integration when the user continues. Use the [rougher shared maps](../assets/materials/lunar-terrain/bold-v3/rough-pass/README.md) consistently in new exports and native materials.
2. Complete a continuous route through all five regions during gate 5; local walks and native pathfinding do not cover that entire expedition.
3. At gate 5, resolve the preexisting hosted-cargo seed failures before re-pinning seed 23 or claiming a clean full 100-seed suite.

No commit, push or publish is included.

Local walk closeout: level 3 climbed the basalt escarpment in 9.971 seconds (15 waypoints), level 4 crossed the highland ridge in 5.444 seconds (8), and level 5 climbed out of the crater in 10.044 seconds (14). All used normal speed 10, ended with health 100 and retained at least 36.8 oxygen. The fixtures teleport between regions and refill before each short test; these are local traversal checks. See `final-walking-checks.json` beside the other chunk-3 evidence.

The temporary review materials can be rebuilt explicitly in Edit with `tools/terrain-rework/chunk3-prepare-materials.luau`; the original V3 variants and production asset file are unchanged. Three owned `Chunk3Review_*` clones are kept beside them only for the scoped review bridge. Stopping Play removes runtime overrides and test changes.

Guarded integration copied 13 scoped source, helper, plan and report files into `C:/Users/sreek/100-days-moon`, verifying every destination hash. The canonical Game build and whitespace checks pass. No commit, push or publish occurred.

The prior terrain handoff used a fresh review Play session with all five reveal levels, V3 sample materials, the existing tier-3 150-oxygen tank and an invisible temporary ForceField so idle combat could not kill the reviewer. The user has since stopped Play and accepted the geography. The measured walking/oxygen checks above preceded this protection fixture. Full five-region endurance remains pending.

Rough material source follow-up: nine separate 1024px maps retain the 12-stud density, white tint and mean palette within 0.001 RGB/channel. Grain and pits are coarser; rock normal p95 rises from about 11.1 to 13.0 degrees. The Blender comparison was inspected under unchanged lighting; all 9,437,184 embedded pixels match the source in the three-swatch GLB. Original maps and geometry are preserved. The connected image uploader created one personal-owned pilot; it was not assigned anywhere. Studio's explicit group AssetService upload returned unavailable; the user completed native FishyStudio import instead.

Native rough-material closeout: all nine imported images are owned by FishyStudio 751477154 and match 576 source pixel samples exactly (four 4x4 windows per image, not full uploaded-image hashes). Three importer-generated white metalness maps were excluded. Exactly 36 source map properties and two material provenance attributes changed; independent comparison found no other hierarchy, mesh, collision, CFrame, palette or mineral-color change. Rojo serialization passes 39 instances/328 authored properties and the full Game build passes. Studio received 81 texture-slot updates across the source library, prepared terrain variants, gallery and gallery-pad variants. A fresh seed-104729 Play reached Ready with digest 59ad9e67; all three new map families replicated at 12 studs/tile with white Terrain tint and no metalness. Native gallery and level-3 terrain images were inspected at quality 10 under the existing lighting. Nearby detail is visible; distant darkness remains a later art/lighting concern. Review fuel, teleport, oxygen refill and invisible protection were temporary; Play was stopped to discard them. This is texture verification, not a new traversal or performance benchmark. No commit, push or publish.
