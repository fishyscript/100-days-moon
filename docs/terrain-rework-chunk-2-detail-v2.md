# Chunk 2: detail revision 2

**Superseded for import:** the user selected B (Bold Angular Rock). Use the [V3 handoff](terrain-rework-chunk-2-v3.md). This document preserves the V2 evidence; its import instructions and prototype checkpoint are historical.

The user requested a little more detail after reviewing the first Studio sample. The revised Blender assets and import bundle are ready. Native Studio import, texture retention and appearance checks for this revision remain pending; chunk 3 has not started.

**Current checkpoint:** hold this import while reviewing the approved [distance-based ore prototype](terrain-rework-chunk-2-ore-reveal.md) in Studio. The V2 Iron seam winding has now been corrected and re-exported: 28 front-facing triangles, zero inward front triangles. The corrected combined bundle SHA-256 is `F8E40B6765A6CE571BD45086D20F2A90F4A9132827C5F3BE3BEE52B1FA48A363`; it supersedes the earlier V2 hash. Individual and combined reimports, collider checks and all 12 embedded texture comparisons passed again.

## Changes

- Rocks have additional chipped ledges, split planes, edge damage and less repetitive shelf lips. Their dimensions and simple collider envelopes match the first sample.
- Shared 1024px maps add restrained fractures, pits and roughness variation while keeping the existing lunar palette.
- Coal has layered cleaved faces; Iron has a connected branching vein with small raised facets; Lunacite has an asymmetric embedded crystal cleft. Mineral colors remain restrained and do not emit light.
- Each ore's visual pieces are merged into one host mesh and one mineral mesh. The whole seven-prototype kit now uses 10 visual meshes instead of 26. More surface geometry does not imply verified mobile performance; that requires a new Studio/device check.

| Prototype | First sample triangles | Detail V2 triangles |
| --- | ---: | ---: |
| Fractured slab | 558 | 920 |
| Broad boulder | 1280 | 1894 |
| Low rim shelf | 684 | 1262 |
| Rubble cluster | 336 | 576 |
| Coal | 676 | 1251 |
| Iron | 552 | 1192 |
| Lunacite | 650 | 1345 |

The six box proxies remain 12 triangles each. Ore collider dimensions remain 5.9 × 4.6 × 3.9 studs, with the base at zero. Ore visual bounds stay within 0.35 stud of the first sample; these remain art specimens, not production mining stages.

## Verification

Fresh Blender GLB reimports passed for all four geology prototypes. All 18 ore GLB/FBX/OBJ visual and collider checks passed. The final combined GLB was independently reimported and retained seven prototype parents, ten visual meshes, six colliders, three swatches, UVs and all twelve embedded images.

Every decoded pixel was compared with the new source PNGs: all RGBA channels for colors/normals, and the glTF green channel for roughness with nonmetallic material factors checked. All twelve texture comparisons passed with zero relevant channel error. glTF stores unused packed channels differently; a full RGBA comparison is not appropriate for the packed roughness images. The native importer may still create white MetalnessMaps, which must be checked and cleared as in the first import.

The 92 original art/source files remain byte-identical. The original imported source library and default Rojo mapping still point to the first sample. No Studio library replacement, gameplay script change, commit or place publish was performed for this revision.

Evidence: [bundle handoff](../assets/models/lunar-art-sample/detail-v2/import/handoff-verification.json), [Blender bundle reimport](../assets/models/lunar-art-sample/detail-v2/import/verification.json), and [full texture-channel comparison](../assets/models/lunar-art-sample/detail-v2/import/texture-embedding-verification.json).

## Next action

In **Game (114300851838412)**, use **File > Import 3D** for [MoonTerrainArtSample_DetailV2.glb](../assets/models/lunar-art-sample/detail-v2/import/MoonTerrainArtSample_DetailV2.glb), with **FishyStudio (751477154)** as creator. Keep hierarchy and textures enabled and import a new model. The available asset-upload API could not complete native uploads during the first import, so this remains a user-operated Studio step.

After import, verify new asset ownership and texture pixels, normalize the revised prototypes, save their mappings, and rebuild the same disposable review route. Gate 2 remains open until the revised Studio appearance is accepted.

Blender previews below use the previous camera and lighting setup. They are not Studio screenshots.

![Detailed ore specimens](../assets/models/lunar-ores/detail-v2/preview_contact_sheet.png)

![Detailed geology kit](../assets/models/lunar-geology/detail-v2/preview.png)
