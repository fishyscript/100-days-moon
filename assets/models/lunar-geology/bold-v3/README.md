# Bold angular geology sample (V3)

This separate, editable Blender kit implements the selected angular lunar rock direction. `BoldGeologyV3.blend` contains all four prototypes and a comparison scene. `preview.png` renders the rocks over the exact shared V3 regolith map with an adjacent bedrock patch. The material maps remain in `assets/materials/lunar-terrain/bold-v3/`.

| Prototype | Visual tris | Shared material | Collider |
| --- | ---: | --- | --- |
| fractured_slab | 244 | bedrock | 12-triangle cube |
| broad_boulder | 332 | bedrock | 12-triangle cube |
| low_rim_shelf | 332 | basalt | 12-triangle cube |
| rubble_cluster | 312 | basalt | none |

The four visual meshes total **1,220 triangles**; the three separate collider proxies add 36 triangles.

Each export has one visual Mesh, at its local origin with its base at Blender Z=0. One Blender unit equals one Roblox stud. The first three collider envelopes and all four visual bounds match the V1 prototypes; see `manifest.json` for exact dimensions and bounds. `exports/` contains per-prototype GLB and FBX files plus a triangle/UV/normal JSON in Roblox `(x,z,-y)` basis. The GLBs have the correct shared color, normal, and roughness maps embedded. Visual materials use white tint, metallic 0, and normal strength 1.

UVs are dominant-face planar projections of object coordinates divided by **12 studs per texture tile**. They are not independently normalized per rock, so the texel density can match future Terrain MaterialVariants using the same maps and tile scale. The rocks have broad cut planes, staggered heights, broken top faces, and gaps between offset masses. Their simple collider proxies are kept separate. The preview uses neutral white illumination to reveal the actual material palette and geometry.

Rebuild with Blender 4.4: `blender -b --python build_bold_geology.py`. Reimport-check the GLBs with `blender -b --python verify_bold_geology.py`; the check writes `verification.json` and asserts source bounds, collider bounds, visual counts, UV projection scale, texture links, and outward aggregate face winding. Studio appearance, collision behavior, and mobile performance still need native review.
