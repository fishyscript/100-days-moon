# Lunar ore review specimens

Three Large-scale Blender specimens for art review: Coal, Iron, and Lunacite. These are **not** the live 45-template mining set. No Roblox assets have been uploaded or runtime templates changed.

Each `Ore_<Kind>_Specimen_Large.blend` contains anchored-at-origin visual meshes named `HOST_...` and `MINERAL_...`, plus a separately named `COLLIDER_<Kind>_Large` block. Blender Z is up, the lowest visual point is Z=0, and one Blender unit is one Roblox stud. The specimen visuals are approximately 5.9 studs wide, 4.2–4.6 deep, and 3.7–3.8 high. The simple separate collider is 5.9 × 4.6 × 3.9 studs. It is a review proxy, not tuned live mining collision.

For each specimen, `.glb`, `.fbx`, and `.obj` are visual-only exports. `COLLIDER_<Kind>_Large.{glb,fbx,obj}` are collider-only exports. `.meshjson` provides HOST and MINERAL vertex positions, triangle indices, and UV/normal values per triangle corner, including Roblox axis-converted coordinates. `mesh_report.json` is the manifest; `verification.json` records independent Blender reimports and mesh checks.

The host uses the shared `../../materials/lunar-terrain/bedrock_{color,normal,roughness}.png` 1024² tileable maps; mineral surfaces have their own small color texture and no emission. Reopen the `.blend` from this folder with the shared materials folder intact. The `.obj` MTL files reference these textures by relative path. All visual meshes use explicit UVs and triangulated normals.

For any Roblox review import, preserve HOST/MINERAL colors, keep the visual pieces anchored and non-colliding, and put **one** direct child part named `GameplayCollider` under the ore instance if testing through OreSpawner. The live mining templates also require stage-specific geometry, ground sockets/placement and targeting validation; these specimens do not supply those contracts. Imported geometry and texture appearance have not been checked in Roblox Studio or on mobile.

Rebuild in Blender 4.4 with `blender -b -t 4 --python build_specimens.py`; verify with `blender -b -t 4 --python verify_exports.py`. The scripts write only this folder, except that they read the shared bedrock maps.
