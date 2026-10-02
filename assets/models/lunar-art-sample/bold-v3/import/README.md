# Terrain art sample — B / Bold V3

Import `MoonTerrainArtSample_BoldV3.glb` into **Game (114300851838412)** with Studio's **File > Import 3D**, using **FishyStudio (751477154)** as creator. Keep the model hierarchy and textures/materials enabled, and import as a new model. Keep the three material swatches until the texture audit is complete.

The package contains four geology prototypes and Coal, Iron and Lunacite samples based on the selected B reference. Each ore retains separate `HOST_` and `MINERAL_` visual meshes for the distance reveal. Six `COLLIDER_` objects carry the existing simple collision envelopes. These are appearance samples; production mining stages and the generated map are unchanged.

## Shared terrain texture contract

The host rocks, geology props and future Terrain use the same nine 1024px color/normal/roughness maps for regolith, bedrock and basalt. Every shared-mapped mesh is authored at **12 studs per tile**, matching the future MaterialVariants. Use white MeshPart, SurfaceAppearance and Terrain colors, normal strength 1, and no metalness map. Mineral color maps are separate; mineral normal and roughness use bedrock.

Use the V3 review layout at scale 1. Scaling a mesh also scales its apparent grain; future size variants must bake the intended scale and regenerate UVs. The older review helper's 180 tint and V1 mineral enlargement/lift are not valid V3 preparation steps. Preserve the V3 mineral color maps when adapting the distance reveal, instead of replacing their near appearance with tinted rock.

The selected palette and material scale are fixed in `assets/materials/lunar-terrain/bold-v3/material-contract.json`. Matching source materials does not guarantee identical Blender and Roblox shading; the Studio review is still required.

## File checks and Studio handoff

`verification.json` records a fresh Blender bundle import. `texture-embedding-verification.json` compares every relevant embedded pixel against source PNGs. `material-contract-verification.json` independently checks materials and projected UV scale across individual GLBs and the combined bundle. `handoff-verification.json` summarizes this file evidence and pending engine checks.

After native import, verify new mesh/image ownership, texture retention and bindings, then save the normalized V3 library back to source. Check for importer-generated white MetalnessMaps and clear them if present. Rebuild the disposable review route with the V3 layout and compare near ores, distance camouflage, ground/rock texture continuity, and phone-sized views before accepting Gate 2.

Rebuild from the repository worktree:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --factory-startup --python-exit-code 1 --python tools/build_terrain_import_bundle.py -- --bold-v3
python tools/verify_terrain_detail_textures.py --bold-v3
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --factory-startup --python-exit-code 1 --python tools/verify_terrain_v3_material_contract.py
```

The V1 and V2 source kits remain separate. No Studio import or place publication is performed by these file checks. Chunk 3 waits for the V3 Studio review.
