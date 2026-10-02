"""Build one native Studio 3D Importer GLB from the frozen terrain art samples.

Run with Blender 4.4: blender --background --factory-startup --python tools/build_terrain_import_bundle.py
Append `-- --detail-v2` to build the refined assets in a separate detail-v2/import folder.
Append `-- --bold-v3` to build the selected angular kit with its shared terrain materials.
This script reads source GLBs and PBR maps and writes only the selected import folder.
"""

import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parent.parent
arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if arguments not in ([], ["--detail-v2"], ["--bold-v3"]):
    raise ValueError("Supported Blender script arguments: --detail-v2 or --bold-v3")
DETAIL_V2 = arguments == ["--detail-v2"]
BOLD_V3 = arguments == ["--bold-v3"]
REVISION = "bold-v3" if BOLD_V3 else "detail-v2" if DETAIL_V2 else "original"
revision_folder = REVISION + "/" if REVISION != "original" else ""
OUT = ROOT / f"assets/models/lunar-art-sample/{revision_folder}import"
GEO = ROOT / f"assets/models/lunar-geology/{revision_folder}exports"
ORE = ROOT / f"assets/models/lunar-ores/{revision_folder}"
MAPS = ROOT / f"assets/materials/lunar-terrain/{revision_folder}"
BUNDLE_NAME = "MoonTerrainArtSample_BoldV3" if BOLD_V3 else "MoonTerrainArtSample_DetailV2" if DETAIL_V2 else "MoonTerrainArtSample"
ORE_VARIANT = "BoldV3" if BOLD_V3 else "DetailV2" if DETAIL_V2 else "Specimen"
OUT.mkdir(parents=True, exist_ok=True)

PROTOTYPES = (
    ("fractured_slab", GEO / "fractured_slab.glb", None, 0.0),
    ("broad_boulder", GEO / "broad_boulder.glb", None, 22.0),
    ("low_rim_shelf", GEO / "low_rim_shelf.glb", None, 44.0),
    ("rubble_cluster", GEO / "rubble_cluster.glb", None, 66.0),
    ("Coal", ORE / f"Ore_Coal_{ORE_VARIANT}_Large.glb", ORE / "COLLIDER_Coal_Large.glb", 88.0),
    ("Iron", ORE / f"Ore_Iron_{ORE_VARIANT}_Large.glb", ORE / "COLLIDER_Iron_Large.glb", 110.0),
    ("Lunacite", ORE / f"Ore_Lunacite_{ORE_VARIANT}_Large.glb", ORE / "COLLIDER_Lunacite_Large.glb", 132.0),
)


def empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.3
    if parent is not None:
        obj.parent = parent
    return obj


def import_meshes(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    loaded = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in loaded if obj.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh in {path}")
    # Flatten source hierarchy while preserving the imported GLB's world-space geometry.
    for obj in meshes:
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = world
    for obj in loaded:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    return meshes


def bounds_world(objects):
    coords = [obj.matrix_world @ Vector(corner) for obj in objects for corner in obj.bound_box]
    return [round(min(v[i] for v in coords), 5) for i in range(3)], [round(max(v[i] for v in coords), 5) for i in range(3)]


def triangle_count(objects):
    total = 0
    for obj in objects:
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total


def attach(meshes, parent, label, station):
    for index, obj in enumerate(meshes, start=1):
        old_world = obj.matrix_world.copy()
        role = "COLLIDER" if obj.name.upper().startswith("COLLIDER_") else "VISUAL"
        if role == "COLLIDER":
            obj.name = f"COLLIDER_{label}_{index:02d}_{obj.name}"
        else:
            obj.name = f"{label}__VISUAL_{index:02d}__{obj.name}"
        obj.parent = parent
        obj.matrix_world = Matrix.Translation((station, 0, 0)) @ old_world


def pbr_material(family):
    material = bpy.data.materials.new(f"SWATCH_{family}_PBR")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = 0
    color = nodes.new("ShaderNodeTexImage")
    color.image = bpy.data.images.load(str(MAPS / f"{family}_color.png"), check_existing=True)
    color.label = f"{family}_color"
    roughness = nodes.new("ShaderNodeTexImage")
    roughness.image = bpy.data.images.load(str(MAPS / f"{family}_roughness.png"), check_existing=True)
    roughness.image.colorspace_settings.name = "Non-Color"
    roughness.label = f"{family}_roughness"
    normal_image = nodes.new("ShaderNodeTexImage")
    normal_image.image = bpy.data.images.load(str(MAPS / f"{family}_normal.png"), check_existing=True)
    normal_image.image.colorspace_settings.name = "Non-Color"
    normal_image.label = f"{family}_normal"
    normal = nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 1.0 if BOLD_V3 else 0.65
    links.new(color.outputs["Color"], shader.inputs["Base Color"])
    links.new(roughness.outputs["Color"], shader.inputs["Roughness"])
    links.new(normal_image.outputs["Color"], normal.inputs["Color"])
    links.new(normal.outputs["Normal"], shader.inputs["Normal"])
    return material


def add_swatch(name, family, x, parent):
    bpy.ops.mesh.primitive_cube_add(size=2)
    obj = bpy.context.object
    obj.name = name
    obj.location = (x, 18, 1)
    obj.parent = parent
    uv = obj.data.uv_layers.active
    if uv is None:
        raise RuntimeError(f"Missing UVs on {name}")
    if BOLD_V3:
        # Same physical density as Terrain; cube islands are not independently normalized.
        for polygon in obj.data.polygons:
            normal = polygon.normal
            axis = max(range(3), key=lambda i: abs(normal[i]))
            projected = ((1, 2), (0, 2), (0, 1))[axis]
            for loop_index in polygon.loop_indices:
                vertex = obj.data.vertices[obj.data.loops[loop_index].vertex_index].co
                uv.data[loop_index].uv = (vertex[projected[0]] / 12, vertex[projected[1]] / 12)
    obj.data.materials.append(pbr_material(family))
    return obj


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    models = empty("Models")
    manifest = {
        "revision": REVISION,
        "units": "1 Blender unit = 1 Roblox stud",
        "basis": "Blender (x,y,z) -> Roblox (x,z,-y); GLB stores glTF Y-up",
        "normalization": "Subtract station_translation_roblox from each imported prototype parent to return its source-local origin; child mesh offsets are retained.",
        "prototypes": {},
        "swatches": {},
    }
    if BOLD_V3:
        manifest["material_contract"] = json.loads((MAPS / "material-contract.json").read_text(encoding="utf-8"))
    for label, visual_path, collider_path, station in PROTOTYPES:
        parent = empty(label, models)
        parent.location.x = station
        imported = import_meshes(visual_path)
        if collider_path is not None:
            imported += import_meshes(collider_path)
        attach(imported, parent, label, station)
        bpy.context.view_layer.update()
        visuals = [obj for obj in imported if "__VISUAL_" in obj.name]
        colliders = [obj for obj in imported if obj.name.startswith("COLLIDER_")]
        minimum, maximum = bounds_world(imported)
        entries = []
        for obj in imported:
            local = obj.matrix_local.translation
            entries.append({"name": obj.name, "role": "collider" if obj in colliders else "visual", "triangles": triangle_count([obj]), "child_local_translation_blender": [round(v, 5) for v in local]})
        manifest["prototypes"][label] = {
            "source_visual_glb": visual_path.relative_to(ROOT).as_posix(),
            "source_collider_glb": collider_path.relative_to(ROOT).as_posix() if collider_path else None,
            "station_translation_blender": [station, 0, 0],
            "station_translation_roblox": [station, 0, 0],
            "world_bounds_min_blender": minimum,
            "world_bounds_max_blender": maximum,
            "visual_triangles": triangle_count(visuals),
            "collider_triangles": triangle_count(colliders),
            "children": entries,
        }

    swatches = empty("MaterialSwatches")
    for index, family in enumerate(("regolith", "bedrock", "basalt")):
        name = f"Preview{family.title()}"
        obj = add_swatch(name, family, index * 4.0, swatches)
        manifest["swatches"][name] = {"family": family, "translation_blender": [round(v, 5) for v in obj.location], "maps": [f"{family}_{kind}.png" for kind in ("color", "normal", "roughness")]}

    bpy.context.view_layer.update()
    bpy.ops.file.pack_all()
    blend = OUT / f"{BUNDLE_NAME}.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    bpy.ops.object.select_all(action="SELECT")
    glb = OUT / f"{BUNDLE_NAME}.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    manifest["bundle_glb"] = glb.name
    manifest["source_blend"] = blend.name
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Built {glb}")


def verify():
    expected = json.loads((OUT / "manifest.json").read_text(encoding="utf-8"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(OUT / expected["bundle_glb"]))
    models = bpy.data.objects.get("Models")
    assert models is not None and models.type == "EMPTY", "Missing Models root"
    assert {obj.name for obj in models.children} == set(expected["prototypes"]), "Prototype parent mismatch"
    actual = {}
    for label, data in expected["prototypes"].items():
        parent = bpy.data.objects[label]
        children = [obj for obj in parent.children if obj.type == "MESH"]
        assert {obj.name for obj in children} == {entry["name"] for entry in data["children"]}, f"Child mismatch: {label}"
        visuals = [obj for obj in children if "__VISUAL_" in obj.name]
        colliders = [obj for obj in children if obj.name.startswith("COLLIDER_")]
        assert triangle_count(visuals) == data["visual_triangles"], f"Visual triangles changed: {label}"
        assert triangle_count(colliders) == data["collider_triangles"], f"Collider triangles changed: {label}"
        assert all(obj.data.uv_layers.active is not None for obj in visuals), f"Missing UV: {label}"
        assert abs(parent.matrix_world.translation.x - data["station_translation_blender"][0]) < 1e-4, f"Station moved: {label}"
        actual[label] = {"visual_triangles": triangle_count(visuals), "collider_triangles": triangle_count(colliders), "mesh_children": len(children)}
    swatches = bpy.data.objects.get("MaterialSwatches")
    assert swatches is not None and {obj.name for obj in swatches.children} == set(expected["swatches"]), "Swatch mismatch"
    for name, data in expected["swatches"].items():
        obj = bpy.data.objects[name]
        images = {node.image.name: node.image for material in obj.data.materials for node in material.node_tree.nodes if node.type == "TEX_IMAGE"}
        assert set(images) == {f"{data['family']}_{kind}" for kind in ("color", "normal", "roughness")}, f"Missing PBR map: {name}"
        assert all(image.packed_file is not None and tuple(image.size) == (1024, 1024) for image in images.values()), f"Unpacked or wrong-size PBR map: {name}"
    all_images = {image.name for image in bpy.data.images}
    assert {f"{family}_{kind}" for family in ("regolith", "bedrock", "basalt") for kind in ("color", "normal", "roughness")}.issubset(all_images)
    assert all(image.packed_file is not None for image in bpy.data.images), "Unpacked image in GLB"
    report = {"status": "passed", "revision": REVISION, "prototypes": actual, "swatches": list(expected["swatches"]), "embedded_images": sorted(all_images), "studio_verified": False}
    (OUT / "verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print("MoonTerrainArtSample GLB round-trip PASS")


if __name__ == "__main__":
    build()
    verify()
