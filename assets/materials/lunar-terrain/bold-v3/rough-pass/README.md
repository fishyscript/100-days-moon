# V3 rougher shared materials

The user accepted chunk 3's elevation and movement, requesting slightly rougher textures. This separate material revision makes grain and pits broader, strengthens rock normals modestly, and raises matte roughness while preserving the palette and 12-stud repeat shared by terrain, geology and ore hosts. It does not replace game geometry or change gameplay.

## Native import complete

Imported into Game under FishyStudio and verified. All nine 1024px images are readable, group-owned, and match 576 source pixel samples exactly. The existing V3 library now uses the rough maps on its terrain variants, rock surfaces and ore hosts; the three mineral color maps remain intact. The source JSON and RBXMX are saved and verified. Studio gallery and fresh Play terrain appearance were inspected with unchanged lighting. The review Play session was stopped after inspection.

Three extra white metalness maps from the importer were excluded from the normalized materials. The raw import remains at `ServerStorage.LunarTerrainRoughV3_ImportedOriginal`; the prior library is preserved at `ServerStorage.LunarTerrainArtSamplesV3_PreRough`. Studio backups are not production dependencies.

## Reimport if needed

1. In Game (place **114300851838412**), use Studio's **3D Importer** to open `MoonTerrainRoughV3_MaterialsOnly.glb` in this folder.
2. Choose **FishyStudio**, group **751477154**, as the creator. Retain materials/textures and all three named swatches: `MoonRoughV3_regolith`, `MoonRoughV3_bedrock`, `MoonRoughV3_basalt`.
3. Import into Workspace and leave the imported model there. Reply **imported**. These three small planes carry the nine texture maps; existing rocks and ores do not need reimporting.

When reimporting, verify the SurfaceAppearances, group ownership and texture retention, exclude importer-generated metalness, and assign all three map slots together. Coal/Iron/Lunacite mineral colors remain unchanged, but their shared bedrock normal and roughness slots use this update. Keep white tint, normal strength 1 and `StudsPerTile=12`.

The original PNGs and original geometry GLB remain unchanged. The active native V3 library points to these rougher maps and records both its original geometry-bundle hash and new material-bundle hash. Future chunk-4 geometry exports must use this folder's maps, not silently revert to the original PNGs one directory above. Production world geology and ore lifecycle integration remain chunk 4.

## Evidence and reproduction

- `material-contract.json`: nine opaque 1024px map hashes, periodic-border checks, palette and normal statistics.
- `import-verification.json`: all 9,437,184 embedded pixels compared with source (RGBA for color/normal, glTF G channel for roughness), zero differences. Three material carriers, six triangles; nonmetallic, white factors and normal strength 1.
- `material-comparison.png`: actual Blender comparison under identical neutral lighting. Original above, rough pass below. This is not a Studio screenshot.
- `native-bindings.json`, `studio-texture-verification.json`, `source-binding-changes.json`: exact native IDs, source comparisons and 36 saved-library texture changes. Geometry, collision and mineral colors are unchanged.
- `studio-play-verification.json`, `studio-gallery.jpg`, `studio-terrain.jpg`: native appearance and runtime map-binding evidence. All three variants replicated with 12-stud tiles, white Terrain tint and no metalness map. Full Game build and 39-instance/328-property JSON-to-RBXMX checks pass. Native image checks are bounded samples; published-server and physical-device behavior are unverified.
- Original nine source PNG hashes remain unchanged. Mean RGB drift is below 0.001 per channel. Rock normal p95 angles increase from about 11.1 to 13.0 degrees; this measures encoded relief, not geometric displacement.

Generate maps with `python ../build_materials_v3.py --profile rough` from this folder. The no-argument generator retains the original profile. Build the import and comparison with Blender 4.4: `blender --background --python build_import_swatches.py`.

The earlier automated upload limitation was resolved by the user's native group import. One unused personal pilot image was created during that attempt, but no personal image was bound to the library or terrain. No commit, push or place publish occurred.
