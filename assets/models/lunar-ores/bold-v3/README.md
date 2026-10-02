# Lunar ore BOLD V3 review specimens

This folder contains a new Coal, Iron, and Lunacite Large-stage art set based on the selected bold angular rock direction. It is review art, not the live mining template library. V1 and V2 assets remain untouched.

Coal is a leaning split rock with a broad stepped black bed. Iron is built from offset terraces with rust and gunmetal exposed between steps. Lunacite is an asymmetric wedge with broad blue slabs in its fracture. The colored mineral makes up 34.1%, 31.4%, and 33.5% of the sampled front view respectively. All first visible mineral faces have outward normals. Mineral surfaces are opaque, matte, and non-emissive.

Each specimen has one `HOST_` and one `MINERAL_` visual mesh. Blender Z=0 is the ground foot; one Blender unit is one stud. Each separate `COLLIDER_` is the same 5.9 × 4.6 × 3.9 stud, 12-triangle box as V1/V2. The visuals contain 1410, 1400, and 1350 triangles respectively. The host uses the frozen shared PBR maps at `../../../materials/lunar-terrain/bold-v3/` with projected 12-stud UV tiling, white base color, normal strength 1, and metallic 0. The per-ore 128px mineral color map also uses bedrock normal and roughness maps.

The editable `.blend`, visual `.glb`/`.fbx`/`.obj`, separate collider exports, and `.meshjson` are supplied for each ore. The mesh JSON includes positions, triangle indices, per-corner UVs, and normals. `contact_sheet.png` is the material-lit review preview with the matching shared regolith map on the ground. `mesh_report.json` contains bounds and front-coverage metrics; `verification.json` records fresh Blender GLB/FBX/OBJ roundtrips, UVs, triangle counts, bounds, normals, and collider parity. Studio import and runtime appearance remain unverified.

Rebuild with Blender 4.4 using `blender -b -t 4 --python-exit-code 1 --python build_specimens_v3.py` from this folder, then verify using `blender -b -t 4 --python-exit-code 1 --python verify_exports_v3.py`.
