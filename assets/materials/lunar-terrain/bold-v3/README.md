# V3 shared terrain and rock materials

These nine maps are authored together for the selected B direction. Future terrain and the imported rock hosts must use these same source images, not independently generated lookalikes.

| Family | Use | Base color target | Roughness target |
| --- | --- | --- | --- |
| Regolith | Fine lunar ground and loose dust | RGB 105,107,110 | 0.93 |
| Bedrock | Exposed terrain, ore hosts, fractured slab, broad boulder | RGB 122,125,130 | 0.83 |
| Basalt | Dark terrain, low rim shelf and rubble | RGB 80,84,89 | 0.87 |

Each family has an opaque 1024px color, tangent-space normal and roughness map. Color is sRGB; normal and roughness are non-color data. The color maps contain material variation, not baked lighting or ambient shadow.

## Matching contract

- One repeat covers **12 studs**. Source meshes use projected UV coordinates at 1/12; Terrain MaterialVariants must use `StudsPerTile=12`.
- MeshPart color, SurfaceAppearance color and Terrain material color are all **white (255,255,255)**. Do not retain the V1/V2 preview's additional 180-gray SurfaceAppearance multiplier.
- Normal strength is 1 in the exported materials. Detail strength is authored directly into the normal pixels so meshes and Terrain use the same normal data.
- Materials are opaque, nonmetallic and do not emit light. Do not introduce importer-generated white MetalnessMaps.
- The density contract is for model scale 1. The V3 review recipe uses scale 1 for every sample. Final size variants should bake scale before regenerating their world-scale UVs.
- Terrain blends adjacent channels and projects material onto its surface differently from authored mesh UV seams. Exact engine appearance still requires the post-import Studio check; matching maps/density/tint are the controlled source inputs.

`material-contract.json` records mapping, tint, palette, hashes and periodic-border checks. Rebuild with Python using `build_materials_v3.py`; the resulting maps are shared by both model builders and the material-preview scene.
