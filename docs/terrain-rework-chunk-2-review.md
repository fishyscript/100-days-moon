# Chunk 2 art sample: Gate 2 Studio review

Current checkpoint: the user selected B (Bold Angular Rock), superseding the V2 art direction. Follow the separate [V3 handoff](terrain-rework-chunk-2-v3.md) for the new sample kit and shared terrain texture contract. V3 native import, texture retention and Studio appearance are pending; chunk 3 remains on hold. The historical first-sample evidence below does not verify V3. No commit or place publish was made.

## Prepared

- Four Blender geology prototypes: fractured slab (558 triangles), broad boulder (1280), low rim/shelf (684), rubble cluster (336). The first three have separate simple collision proxies.
- Shared 1024px color, normal and roughness maps for regolith, bedrock and basalt: nine maps total.
- Coal (676 triangles), Iron (552) and Lunacite (650) specimens with small mineral regions in neutral host rock and separate 12-triangle proxy colliders. These are appearance specimens, not replacements for production mining stages.
- A single [Studio import bundle](../assets/models/lunar-art-sample/import/MoonTerrainArtSample.glb), its Blender scene, manifest and verification report. The three extra material swatches ensure every shared map is included.
- An explicit Studio-only [review module](../src/server/Tests/TerrainArtSampleReview.luau) and [layout recipe](../assets/models/lunar-art-sample/review-layout.json). Once the imported library is assembled, the module sculpts a disposable 240 by 128 stud upper terrain patch, places 16 geology pieces and three ores, and measures a 12-stud-wide route across three lanes. It is never automatically loaded by the game bootstrap.

## Verified source evidence

Blender 4.4.3 exported and independently reimported the final assets. Geometry, UVs, normals, dimensions, ground-level bases and separate colliders passed. The final combined GLB passed a fresh reimport checking all seven parent names, six collision objects beginning COLLIDER_, three material swatches, and twelve embedded images (nine shared maps plus three mineral color maps).

Combined GLB SHA-256: `122A942FAC8DFD3169B8BB515686F6F57ACE94409723B4B21CF3183E4F52291A`.

The review helper passed StyLua and Luau strict analysis using the local Roblox definitions. The full default Rojo project built before the final preview-tint adjustment; that adjustment passed strict analysis and the fresh Studio Play build below. Independent code review caught collision-name and terrain-material-edge issues; both were corrected before packaging.

## Resolved native import step

The confirmed Game edit model (114300851838412) can create an EditableMesh, but the supported group upload call failed with `CreateAssetAsync and CreateAssetVersionAsync are not available yet`. That attempted call uploaded no mesh or image. The short-lived loopback transfer server was stopped and HttpService.HttpEnabled was restored to its original false. The user then completed the native Studio import.

All 26 visual meshes and all 15 imported image assets were verified as FishyStudio group 751477154 assets. The original imported Scene remains at `ServerStorage.LunarTerrainArtImportOriginal` in the Studio place; this backup is not a repo-owned Rojo source asset.

## Texture verification and import correction

All 12 authored textures survived the import. EditableImage successfully loaded every image; four 4x4 RGBA windows per image were compared with the original PNGs. The nine regolith/bedrock/basalt PBR maps remain 1024px, and the three mineral color maps remain 128px. All 64 sampled pixels per authored map match exactly (maximum channel error 0). This is a distributed pixel sample, not a full-image hash. All 35 imported MeshPart bindings match the intended material family, including the three swatches and six untextured collision proxies.

The importer also generated three white MetalnessMaps despite the source materials using metallicFactor=0. Those unnecessary maps were cleared from the 16 PBR SurfaceAppearances and three preview MaterialVariants. The original imported backup retains the original bindings for comparison.

| Material | Color map | Normal map | Roughness map |
| --- | --- | --- | --- |
| Regolith | 75679113664149 | 115805104230685 | 113565099251694 |
| Bedrock | 101440630695907 | 117755292674354 | 111378333540608 |
| Basalt | 80576170721502 | 76979382990353 | 108570659438101 |

Mineral color maps: Coal 100095803846366; Iron 86721878185951; Lunacite 129192222050646.

Direct ContentProvider preloads reported failures for PBR IDs, but that is not evidence of missing maps: Roblox documents that SurfaceAppearance/MaterialVariant use processed texture packs and are not supported by this preload path. The independent EditableImage reads and source comparisons above establish content retention. See [Roblox ContentProvider documentation](https://create.roblox.com/docs/reference/engine/classes/ContentProvider).

Local evidence: [imported texture properties, pixel reads and ownership](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/imported-texture-audit.json), [source comparison](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/texture-source-comparison.json), and [mesh ownership](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/mesh-ownership.json). Files under `.superpowers/sdd` are Git-ignored; the compact repository [Gate 2 evidence report](terrain-rework-chunk-2-evidence.json) records the Play results and local screenshot references.

## Source persistence

`ServerStorage.LunarTerrainArtSamples` now contains seven normalized Models (26 visual MeshParts, six invisible anchored Part box proxies), three MaterialVariants and LayoutJson. Saved mesh and SurfaceAppearance colors are white so the authored maps are not multiplied by an unintended source tint. The disposable review fixture applies a recipe-controlled `180,180,180` SurfaceAppearance tint at runtime; all 28 cloned SurfaceAppearances in the final Play build had that tint. Collider dimensions preserve the simple authored box proxies. Source bases are within 0.000003 studs of local ground, and dimensions match the export within float precision.

The [source snapshot](../assets/models/lunar-art-sample/LunarTerrainArtSamples.model.json) builds through Rojo into [LunarTerrainArtSamples.rbxmx](../assets/models/lunar-art-sample/LunarTerrainArtSamples.rbxmx), now mapped in default.project.json. Independent parsing confirmed matching node paths, classes, geometry, texture IDs and collider properties. The library remained present after a Studio restart. A separate clean-place source-to-Studio cold-open round trip remains unverified: `InsertService:LoadLocalAsset` could not read the native RBXMX in the available RobloxScript context. The Blender scene, GLB, source snapshot and generated RBXMX are saved in the repository workspace; the original imported Scene backup exists only in Studio.

## Studio Play route and Gate 2

The fixture uses Sand/Sandstone/Asphalt as preview material channels; they were checked as absent from the current production Terrain writer/configuration before the temporary overrides. It sets their Terrain material colors to white so the default sand tint does not alter the authored maps, while the art clones receive the deliberate SurfaceAppearance tint above. `Build()` runs once per fresh Studio Play session; Stop Play discards the terrain patch, cloned art and material overrides. The patch deliberately reshapes upper terrain within its bounds, so this is an art review, not ordinary camp/combat/navigation proof.

The final fresh Play `Build()` passed under actual Game lighting (Brightness 0, ClockTime 15.25, Exposure 0.03) with the native flashlight. It modified 1,920 terrain columns and placed 16 geology props and three ore specimens with 15 active collision proxies. The 23 sampled path points across three lanes had a maximum measured slope of **17.8659604°**, below the recipe's 24° limit; center path height rose from **54.0353088** to **73.8965530** studs. A delayed independent terrain-ray audit matched all 23 reported center heights exactly, and 69 upward seven-stud clearance rays found no overhead obstruction. This confirms the final measured surface was not a stale collision read.

An earlier normal-controller walk completed all three route segments. The first segment was repeated successfully in the final Play run. During controlled review, enemies were moved away, health was boosted to 100,000, and level 1 was restored with real registered fuel cells. Oxygen is topped up for the current Play review until Stop Play. These fixtures isolate art and traversal inspection; the ore specimens are visual samples and did not replace mining gameplay. At the first-sample handoff, Studio was left in Play at the route start with the normal HUD, camera, and quality 21. The user has since stopped Play; Game is currently in Edit.

Coal, Iron and Lunacite were inspected nearby at high graphics quality 21 and low quality 1; Lunacite was also inspected from 40 studs. The review included an average-laptop emulator and an iPhone 17 Pro landscape emulator at **749 × 361**. These are Studio emulation results, not a physical-device test. A short three-second desktop frame sample occurred during an active raid and is not comparable with the chunk-0 baseline; no performance-budget claim is made here. Physical mobile performance and final integrated traversal remain later checks.

**User checkpoint 2 remains open:** the user approved a distance-based ore reveal prototype before the V2 import. The prototype is now ready in Studio; review its nearby readability and 100-to-60-stud transition first. See the [ore reveal review](terrain-rework-chunk-2-ore-reveal.md). The revised meshes and textures still need native import and verification afterward; chunk 3 has not begun. See the [Detail V2 handoff](terrain-rework-chunk-2-detail-v2.md).

Blender preview only (not a Studio screenshot):

![Ore specimens](../assets/models/lunar-ores/preview_contact_sheet.png)
