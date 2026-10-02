# Terrain art sample: detail revision 2

Import `MoonTerrainArtSample_DetailV2.glb` into **Game (114300851838412)** using Studio's **File > Import 3D**, with **FishyStudio (751477154)** as the asset creator. Keep the Models hierarchy and texture/material import enabled. Import as a new model so the existing sample library remains available for comparison.

This file contains the same seven prototype names and three material swatches as the first sample. The revision adds chipped rock ledges and fractures, richer shared PBR maps, layered Coal, a connected Iron vein, and an irregular Lunacite cleft. The prototypes remain at separate preview stations; normalization and placement use the bundle manifest after import.

The three Preview material cubes deliberately include all shared material maps. Do not discard them before texture verification. Collision object names begin with `COLLIDER_`; the review library converts these to invisible simple box proxies. The new meshes are appearance samples, not production mining-stage replacements.

Build and file verification:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' --background --factory-startup --python tools/build_terrain_import_bundle.py -- --detail-v2
```

The bundle's `verification.json` records a fresh Blender import. `texture-embedding-verification.json` compares embedded image pixels with the revised source PNGs. These file checks do not establish the new Roblox asset ownership, texture retention, or Studio appearance. After native import, recheck the new image/mesh IDs, remove any importer-generated white metalness maps, and update the normalized source library before presenting the next Studio review.

The original GLB, source textures, and imported source library are retained separately. No place was published.
