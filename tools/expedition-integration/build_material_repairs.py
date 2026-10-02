"""Split only the seven imported assemblies with incompatible texture maps."""
import bpy, bmesh, hashlib, json
from pathlib import Path
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"
manifest = json.loads((OUT / "import-manifest.json").read_text())
contract = json.loads((OUT / "texture-contract.json").read_text())
needed = {x["mesh"] for x in contract["conflicts"]}
bpy.ops.wm.read_factory_settings(use_empty=True)
repairs = []
for asset in manifest["assets"]:
    targets = [m for m in asset["meshes"] if m["name"] in needed]
    if not targets:
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / asset["source"]))
    created = set(bpy.data.objects) - before
    meshes = sorted((o for o in created if o.type == "MESH"), key=lambda o: o.name)
    for target in targets:
        index = int(target["name"].rsplit("M", 1)[1])
        source = meshes[index]
        groups = {}
        for slot, material in enumerate(source.data.materials):
            maps = {}
            for node in material.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image:
                    img = node.image
                    assert img.packed_file, img.name
                    blob = bytes(img.packed_file.data)
                    digest = hashlib.sha256(blob).hexdigest()
                    file = "map-" + digest[:16] + ".png"
                    assert (OUT / file).read_bytes() == blob, img.name
                    img.filepath_raw = str(OUT / file)
                    img.name = file.removesuffix(".png")
            def upstream_images(socket):
                result = set()
                for link in socket.links:
                    node = link.from_node
                    if node.type == "TEX_IMAGE":
                        result.add(Path(node.image.filepath_raw).name)
                    else:
                        for input_socket in node.inputs:
                            result.update(upstream_images(input_socket))
                return result
            shader = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            for socket, role in [("Base Color", "ColorMap"), ("Normal", "NormalMap"), ("Roughness", "RoughnessMap")]:
                files = upstream_images(shader.inputs[socket])
                assert len(files) <= 1, (material.name, socket, files)
                if files:
                    maps[role] = next(iter(files))
            key = tuple(sorted(maps.items()))
            groups.setdefault(key, []).append(slot)
        for number, (maps, slots) in enumerate(groups.items()):
            obj = source.copy()
            obj.data = source.data.copy()
            bpy.context.collection.objects.link(obj)
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in slots], context="FACES")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bm.to_mesh(obj.data)
            bm.free()
            # Apply authoring transforms to vertices before native import.
            obj.data.transform(source.matrix_world)
            obj.matrix_world = Matrix.Identity(4)
            obj.parent = None
            obj.name = f"{target['name']}_R{number}"
            points = [v.co for v in obj.data.vertices]
            repairs.append({"name": obj.name, "replaces": target["name"], "asset": asset["key"],
                            "maps": dict(maps), "min": [min(v[i] for v in points) for i in range(3)],
                            "max": [max(v[i] for v in points) for i in range(3)]})
    for obj in created:
        bpy.data.objects.remove(obj, do_unlink=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.fbx(filepath=str(OUT / "Expedition_Material_Repairs.fbx"), use_selection=True,
    object_types={"MESH"}, global_scale=0.01, axis_forward="-Z", axis_up="Y", apply_unit_scale=True,
    path_mode="COPY", embed_textures=True, add_leaf_bones=False, bake_anim=False)
(OUT / "material-repairs.json").write_text(json.dumps({"replaced": sorted(needed), "meshes": repairs}, indent=2) + "\n")
print(f"Prepared {len(repairs)} texture-compatible replacements for {len(needed)} assemblies")
