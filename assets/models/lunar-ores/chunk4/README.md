# Chunk 4 bold angular ore library

This is an import-ready **art source**, not a live Roblox template library. It contains nine resource families at five forms each: `Large`, `Medium`, `Small`, `Fragment`, and `Chunk`. The gameplay resource `Rosalite` deliberately uses its existing authored asset name `Rosalight`.

`LunarOreChunk4_All45.glb` has 45 named template roots. Each root has exactly one `HOST_` visual mesh, one `MINERAL_` visual mesh, and one `COLLIDER_` carrier mesh. The same 45 templates are also exported as individual GLBs for selective reimport. `LunarOreChunk4_All45.blend` is the editable Blender 4.4 source. One Blender unit equals one stud; visual and collider feet are at Blender Z=0. The combined scene arranges templates in a gallery, while every individual GLB has its own origin at zero. Normalize the `COLLIDER_` carrier to one direct `GameplayCollider` in each final Roblox Model; the exported carrier is not a ready configured Roblox collision part.

Node colliders match the 45 current Studio template sizes recorded in the chunk4 baseline inventory. The visual mass fits inside each collider and decreases in volume from Large to Medium to Small. Metal Small is a short, broad collider in the existing library, so its visual width is about the same as Medium while its height and total volume shrink substantially. Pickups are chipped miniatures with the same host/mineral identity; rewards, stage health, and pickup values remain governed by runtime code.

Every host uses the frozen rough-pass bedrock color, normal, and roughness maps. Mineral faces have one matte color map per resource and share the rough-pass bedrock normal and roughness maps. All materials are opaque, white tinted, nonmetallic, and nonemissive. Host UVs are dominant-face projected at one tile per 12 studs after stage sizing; the 12-stud density is preserved across all forms. The combined GLB deduplicates to 10 materials and 12 embedded images. The mineral layer can be visually camouflaged by a separate client presentation layer without changing the authored near mineral maps. Pickups use the normal near mineral appearance.

`contact_sheet.png` shows all nine Large nodes against rough-pass regolith under one neutral studio-like light rig. `manifest.json` lists every template, collider envelope, visual bounds, triangle count, coverage, and GLB SHA256. `verification.json` records fresh Blender reimport checks across all 45 templates; `image-verification.json` proves full embedded PNG pixel parity (roughness is packed into glTF green). The preview is art evidence only; Studio import and engine/mobile appearance must still be reviewed.

Rebuild from the repo root:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' -b -t 4 --python-exit-code 1 --python assets/models/lunar-ores/chunk4/build_chunk4_ores.py
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' -b -t 4 --python-exit-code 1 --python assets/models/lunar-ores/chunk4/render_chunk4_previews.py
& 'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe' -b -t 4 --python-exit-code 1 --python assets/models/lunar-ores/chunk4/verify_chunk4_ores.py
python assets/models/lunar-ores/chunk4/verify_chunk4_images.py
```
