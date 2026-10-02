# Crimson Containment Site

Four-to-six tall damaged shield baffles surround an exposed basalt/Crimson deposit and a fallen sample probe. The raised service ring has separate west and south approaches and descents. Two enterable observation huts provide cover, equipment and distinct loot-marker locations.

## Delivery

- `Crimson_Containment_Site.blend`: editable source pieces, removable hut roofs, packed textures, named cameras, hidden export copies and separate collision/marker collections.
- `Crimson_Containment_Site_LOD0.glb` and `Crimson_Containment_Site.fbx`: near art, 40,656 triangles in 13 named assemblies.
- `Crimson_Containment_Site_LOD1.glb`: mid art, 15,800 triangles in 13 assemblies.
- `Crimson_Containment_Site_LOD2.glb`: far art, 1,288 triangles in 12 assemblies. Broad deck and roof solids retain their authored shape; fine equipment and rails drop out.
- `Crimson_Containment_Collision.glb` and `collision-manifest.json`: 56 simple oriented collision boxes, separate from visual art.
- `mesh-report.json`: geometry counts, 108 by 100 stud conservative footprint, ground origin, entrances, loot/enemy guide markers, and corridor audit.
- `validation.json`: fresh independent imports of all three GLBs, near FBX and collision GLB. Status: PASS.
- `preview-hero.png`, `preview-reverse.png`, `preview-layout.png`, `preview-detail.png`: original modeled views.
- `preview-reimport.png`, `preview-lod1.png`, `preview-lod2.png`: renders of actual exported files freshly imported into empty Blender scenes.

One Blender unit is one intended Roblox stud; Blender source is Z up. Standard FBX/glTF conversion round-trips back to the measured source bounds (maximum error below 0.000004 studs). Source art uses the Frontier Utility palette; basalt uses the repository lunar terrain maps at 12 studs per UV tile. Textures are packed/embedded. Presentation ground, lighting, cameras and marker empties are excluded from visible exports.

## Inspection and repairs

The four authored views, exported near view, and both reduced LOD views were visually inspected. Repairs include a unified UV layer for mixed palette/terrain assemblies, shorter broken foreground baffles to expose the focal probe, visible Crimson blades, segmented liner panels and grounded braces, more detailed hut shells, corrected loot/enemy guide locations, and conservative bevel widths for thin panels. A diagnostic reproduced collapsed bevel triangles and verified their removal. The first far simplification perforated the ring deck; far geometry now uses complete simple solids.

Fresh GLB/FBX validation checks actual triangle areas, finite geometry, UV layers, linked/resolvable texture images, mesh identity, counts and bounds. It reports no degenerate triangles. Source mesh checks report no nonmanifold edges or zero-area faces. A sampled 4.2/4.4-stud-wide corridor clears the four documented ground approaches against authored box proxies. Collision proxies cover ground traversal and major obstacles, not every small fitting or roof-climbing surface.

## Rebuild

Run Blender 4.4 with `--background --threads 3 --python build.py`, then `--background --threads 3 --python verify_exports.py`. The small `diagnose_bevel.py` and `finalize_markers.py` files preserve the review steps; normal regeneration already includes both fixes.

These are offline Blender/model checks. Studio import, Humanoid traversal, terrain placement, mobile performance and runtime POI/LOD/loot integration remain untested and unchanged.
