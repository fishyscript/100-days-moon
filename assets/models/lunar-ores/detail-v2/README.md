# Lunar ore DETAIL V2 review specimens

This folder is an independent art iteration of the Coal, Iron, and Lunacite Large specimens. V1 in the parent folder remains untouched. These are review meshes, not the live 45-template mining set.

Coal uses recessed, layered dark cleaves; Iron uses one connected branching mineral seam laid against the host face; Lunacite has a shorter asymmetric fractured cluster. The host has shallow geometric chips and small shoulder fractures. None of the minerals emits light. Each specimen keeps the V1 foot at Blender Z=0, near-identical visual bounds, and an identical separate 5.9 × 4.6 × 3.9 stud collider. One Blender unit equals one Roblox stud.

Each ore has an editable `.blend`, visual `.glb`, `.fbx`, `.obj`, separate `COLLIDER_` exports, and `.meshjson` containing HOST/MINERAL vertices, triangle indices, UVs, and normals. The final visuals are two mesh objects per ore, one HOST and one MINERAL, for a modest draw-call count. Their triangle counts are Coal 1251, Iron 1192, Lunacite 1345.

The host material reads the frozen shared PBR maps in `../../../materials/lunar-terrain/detail-v2/`; the mineral has its own 128px albedo. Review renders use the same camera, lighting, and framing as V1. `preview_contact_sheet.png` shows all three. `mesh_report.json` records export bounds and materials; `verification.json` records independent Blender GLB/FBX/OBJ reimports, UV/normal/scale checks, and V1 collider and bounds parity. No Studio import, runtime mining, or mobile appearance is claimed by these checks.

Rebuild with Blender 4.4 using `blender -b -t 4 --python-exit-code 1 --python build_specimens_v2.py`; verify using `blender -b -t 4 --python-exit-code 1 --python verify_exports_v2.py` from this directory.
