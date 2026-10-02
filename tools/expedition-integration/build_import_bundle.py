"""Prepare the approved exports for a single native Studio import.

Run with Blender --background --python. No new geometry is authored here.
The manifest records every mesh's source bounds for import normalization.
"""
import json
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/models/late-game-expedition-2026-09-30"
FOOD = ROOT / "assets/models/outcrop-food-resources-2026-09-30"
OUT = ROOT / "assets/models/expedition-runtime"
OUT.mkdir(parents=True, exist_ok=True)

specs = []
for identifier, folder, files in [
    ("BuriedResearchHabitat", "buried-research-habitat", ["buried-research-habitat-near.glb", "buried-research-habitat-lod1.glb", "buried-research-habitat-lod2.glb"]),
    ("BrokenRidgeRelay", "broken-ridge-relay", ["Broken_Ridge_Relay.glb", "Broken_Ridge_Relay_LOD1.glb", "Broken_Ridge_Relay_LOD2.glb"]),
    ("CrimsonContainmentSite", "crimson-containment-site", ["Crimson_Containment_Site_LOD0.glb", "Crimson_Containment_Site_LOD1.glb", "Crimson_Containment_Site_LOD2.glb"]),
    ("BrokenMassDriver", "broken-mass-driver", ["Broken_Mass_Driver_Near.glb", "Broken_Mass_Driver_LOD1.glb", "Broken_Mass_Driver_LOD2.glb"]),
]:
    for lod, filename in enumerate(files):
        specs.append((identifier, f"LOD{lod}", ART / folder / filename))
for region in ["Landing_Basin", "Ejecta_Fields", "Fracture_Belt", "Shattered_Highlands", "Deep_Frontier"]:
    for stage in ["Intact", "Exposed", "Spent"]:
        specs.append((region.replace("_", ""), stage, ART / "buried-expedition-outcrops" / f"{region}_{stage}.glb"))
for identifier in ["Ration_Bar", "Dried_Fruit_Pouch", "Protein_Tin", "Nutrient_Paste_Tube", "Cracker_Pack", "Expedition_Meal_Tray"]:
    specs.append((identifier.replace("_", ""), "Food", FOOD / f"{identifier}.glb"))
for _, _, path in specs:
    assert path.is_file(), path

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.context.scene.unit_settings.system = "NONE"
bpy.context.scene.unit_settings.scale_length = 1.0
manifest = {"units": "one source unit = one stud", "source_axes": "Z-up", "fbx_axes": "Y-up, -Z-forward", "assets": []}

for ordinal, (identifier, variant, path) in enumerate(specs):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    created = set(bpy.data.objects) - before
    meshes = sorted((o for o in created if o.type == "MESH"), key=lambda o: o.name)
    assert meshes, path
    offset = Vector(((ordinal % 6) * 180.0, (ordinal // 6) * 180.0, 0))
    key = f"EXP_{identifier}_{variant}"
    root = bpy.data.objects.new(key, None)
    bpy.context.collection.objects.link(root)
    root.location = offset
    entry = {"id": identifier, "variant": variant, "key": key, "source": str(path.relative_to(ROOT)).replace("\\", "/"), "offset": list(offset), "meshes": []}
    for index, mesh in enumerate(meshes):
        matrix = mesh.matrix_world.copy()
        source_name = mesh.name
        used_uvs = set()
        for material in mesh.data.materials:
            if material and material.use_nodes:
                for node in material.node_tree.nodes:
                    if node.type == "UVMAP" and node.outputs[0].is_linked:
                        used_uvs.add(node.uv_map)
        assert len(used_uvs) <= 1, (source_name, used_uvs)
        uv_name = next(iter(used_uvs)) if used_uvs else mesh.data.uv_layers.active.name
        for layer in list(mesh.data.uv_layers):
            if layer.name != uv_name:
                mesh.data.uv_layers.remove(layer)
        assert len(mesh.data.uv_layers) == 1, (source_name, uv_name)
        mesh.data.uv_layers[0].active_render = True
        mesh.parent = root
        mesh.matrix_parent_inverse = Matrix.Identity(4)
        mesh.matrix_basis = matrix
        mesh.name = f"{key}_M{index:03d}"
        corners = [matrix @ Vector(c) for c in mesh.bound_box]
        entry["meshes"].append({"name": mesh.name, "source_name": source_name, "min": [min(v[i] for v in corners) for i in range(3)], "max": [max(v[i] for v in corners) for i in range(3)]})
    for obj in created:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    manifest["assets"].append(entry)

for texture in bpy.data.images:
    if texture.source == "FILE" and texture.has_data:
        texture.pack()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.fbx(filepath=str(OUT / "Expedition_Import.fbx"), use_selection=True, object_types={"MESH", "EMPTY"}, axis_forward="-Z", axis_up="Y", apply_unit_scale=True, bake_space_transform=False, path_mode="COPY", embed_textures=True, add_leaf_bones=False, bake_anim=False)
(OUT / "import-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
print(f"Prepared {len(specs)} assets / {sum(len(a['meshes']) for a in manifest['assets'])} meshes")
