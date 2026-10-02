# Chunk 2 — selected B / Bold V3

The user selected B (Bold Angular Rock) and specifically requested texture continuity with the future terrain. The new sample kit lives in separate `bold-v3` folders. The earlier source kits and the existing Studio library remain available for comparison.

## Art and material decisions

- Four angular geology samples: fractured slab, broad boulder, low rim shelf and rubble cluster. Their original bounds and simple collider envelopes are retained.
- Three ore samples: a descending Coal split, offset Iron terraces and an asymmetric Lunacite wedge. Broad mineral surfaces remain separate from host geometry for the approved distance reveal. These are three large appearance samples, not the complete resource/mining-stage library.
- One shared nine-map 1024px PBR set for regolith, bedrock and basalt. The maps contain surface detail without baked lighting. Mineral color maps remain separate.
- Shared-mapped meshes and future Terrain use 12 studs per tile, white color factors, normal strength 1 and nonmetallic materials. This removes V2's inconsistent Smart UV scale and rock-only dark tint.

The [material contract](../assets/materials/lunar-terrain/bold-v3/material-contract.json) is the source for future Terrain MaterialVariants. All V3 review art uses scale 1; later scaled production variants must bake scale and regenerate UVs to retain matching grain size.

## Verified file evidence

The final combined GLB passed a fresh Blender import: seven prototypes, ten visual meshes, 5,380 visual triangles, six box colliders and three material swatches. All eighteen individual ore GLB/FBX/OBJ visual/collider reimports and all four geology GLB reimports passed. The geology contributes 1,220 visual triangles; Coal, Iron and Lunacite contribute 1,410 / 1,400 / 1,350.

All twelve embedded textures match their source pixels exactly: 9,486,336 pixels compared, with zero relevant channel error. Color and normal maps use full RGBA comparisons; glTF-packed roughness uses its green channel with nonmetallic factors checked. The independent material audit checked every shared-mapped host/prop/swatch triangle in the combined kit: 4,406 triangles at the 12-stud scale, maximum projection error 0.0000148 studs. Negative probes correctly rejected doubled UV density, a nonwhite material factor and reduced normal strength.

All 172 preexisting V1/V2 asset files remain byte-identical. The final bundle SHA-256 is `7191489064db28891cd7845b122577accc7c8d507aff38a6e34baeadf88775ef`. See the [compact handoff evidence](../assets/models/lunar-art-sample/bold-v3/import/handoff-verification.json), [pixel comparisons](../assets/models/lunar-art-sample/bold-v3/import/texture-embedding-verification.json), and [material contract audit](../assets/models/lunar-art-sample/bold-v3/import/material-contract-verification.json). These are source/export checks, not proof of Roblox import or mobile performance.

## Actual asset previews

These are Blender renders of the exported meshes using the shared maps. They are not generated concept art or Studio screenshots. The ground is a material continuity study, not a replacement for the planned procedural terrain implementation.

![V3 assets on matching ground](../assets/models/lunar-art-sample/bold-v3/terrain-material-match.png)

![V3 ore specimens](../assets/models/lunar-ores/bold-v3/contact_sheet.png)

## Native import and current review checkpoint

The user imported [MoonTerrainArtSample_BoldV3.glb](../assets/models/lunar-art-sample/bold-v3/import/MoonTerrainArtSample_BoldV3.glb) into **Game (114300851838412)** under **FishyStudio (751477154)**. The original import remains in a Studio-only backup. A separate `ServerStorage.LunarTerrainArtSamplesV3` now holds seven ground-anchored prototypes: ten visual MeshParts with ten SurfaceAppearances, six simple Part colliders, and three MaterialVariants. The old V1 library was preserved. The normalized [source snapshot](../assets/models/lunar-art-sample/bold-v3/LunarTerrainArtSamplesV3.model.json) and [Rojo-built RBXMX](../assets/models/lunar-art-sample/bold-v3/LunarTerrainArtSamplesV3.rbxmx) are saved separately; source-to-RBXMX verification matched all 39 instances and 328 authored properties, including IDs, CFrames and the exact V3 scale-1, white-tint layout recipe. The main project mapping has not been switched to V3.

Studio import checks passed FishyStudio ownership and all twelve texture dimensions. A bounded source comparison matched 768 sampled pixels across the twelve maps; this is a sample check, not a full-image hash. After removing importer-generated MetalnessMap bindings, the normalized texture audit reported no binding warnings. Native MeshPart triangle/UV inspection matched all 5,380 visual triangles and the 12-stud tile scale, with zero mismatched triangles and maximum density error 0.0000145 studs. The saved prototype bounds differ from the authored manifest by at most 0.0000076 studs. Local evidence is in `chunk2-evidence/v3-studio-normalization.json`, `v3-normalized-texture-comparison.json`, and `v3-native-mesh-uv-verification.json`.

The V3 preview reveal path passed 40 rules checks and five client harness checks in Studio Play. Medium, Small and Large replacement checks also confirmed both mineral layers resize together while host/collider sizes and transforms remain unchanged. `default.project.json` maps the separate V3 library alongside V1; `Build()` still selects V1 and `BuildV3()` explicitly selects V3. Production ore spawning is unchanged.

The 16-art, three-ore review route passed its three-lane slope check (17.866 degrees, below the 24-degree limit). The screenshot tool subsequently returned a blank 3D view in Play and Edit, so lighting appearance, near-ore readability, distance camouflage, and phone-sized review are **not verified**. Play is stopped; temporary camera, health and movement fixtures were discarded and graphics quality restored. See [native Studio verification](../assets/models/lunar-art-sample/bold-v3/import/studio-verification.json). Gate 2 remains open; chunk 3 has not started. No commit or place publish is included in this checkpoint.

Final review restart: a fresh Play attempt timed out in ServerScriptService.Server line 56 before world readiness (WorldGenerationState Failed). The V3 review was not rebuilt in that failed session. Play was stopped again; final Studio state is Edit. Earlier import/rules/stage evidence remains valid, but appearance review is pending. No startup code changed. User was asked whether the viewport is visible manually and to bring Game to the foreground.

2026-09-26 visibility fix: the user's selected Coal mesh was inside ServerStorage, explaining the Workspace/WorldModel framing warning. Seven scale-1 prototype clones now appear in Workspace.LunarTerrainV3_EditPreview with ten visual meshes/SurfaceAppearances, seven matching 12-stud material pads and one local neutral review light. A Studio screenshot confirms all seven samples render. The gallery is selected and framed in Edit mode; the source library, global Lighting and Terrain overrides were unchanged. This was static full-mineral art review. The user subsequently accepted it and authorized chunk 3. Remove the owned preview Model and three MaterialService.V3EditReview_* variants when finished. No scripts, commit or publish changed in this fix.

## Runtime closeout after user acceptance

A fresh Play reached Ready for seed 104729, generation version 8, digest 16a0c29b. The earlier startup timeout did not reproduce; no startup fix is claimed. Playable took 18.455 seconds and Ready 26.490 seconds, above the existing 10/22-second targets; the slowest terrain chunk was 0.144 seconds against 0.1 seconds. These are the pre-chunk-3 timing baseline.

BuildV3 produced 16 art placements, three ore specimens, 15 collider instances and 1,920 terrain columns. The three-lane route maximum slope remained 17.866 degrees. High-quality Coal, Iron and Lunacite views were inspected with native lighting and the real flashlight. A temporary inspection camera ran before the flashlight update; the earlier dark captures were not evidence of failed textures.

The Lunacite player-root distance check passed at 120, 100, 80, 60 and 40 studs: observed mineral alpha was 0.00923, 0, 0.49578, 0.99506 and 1 respectively. The small residuals are consistent with the configured 0.22-second smoothing. iPhone 17 Pro landscape emulation at 749x361 and graphics Level01 kept nearby Lunacite recognizable. This verifies emulator appearance, not physical-phone performance or production ore integration.

Play was stopped, discarding temporary health, anchoring, camera, fuel and distance fixtures. Average-laptop emulation and graphics Level21 were restored. The accepted Edit gallery remains available. Durable local captures and distance results are under chunk3-evidence/v3-*. Gate 2 is closed; Gate 3 implementation is underway.
