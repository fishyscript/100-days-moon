"""Build three editable, review-only BOLD V3 lunar ore specimens with ground at Blender Z=0.

Run with Blender 4.4: blender --background --python build_specimens.py
One Blender unit is one Roblox stud. These are Large-stage art probes, not runtime templates.
"""

import bpy
import bmesh
import json
import math
import os
import random
import sys
from pathlib import Path
from mathutils import Vector


OUT = Path(__file__).resolve().parent
MAPS = OUT.parents[2] / "materials" / "lunar-terrain" / "bold-v3"
SPECS = ("Coal", "Iron", "Lunacite")
RENDER_SIZE = 900
sys.path.insert(0, str(OUT))
from geometry_v3 import build_geometry, finish_mesh


def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = "BLENDER_EEVEE_NEXT"


def load_map(stem, colorspace):
    path = MAPS / stem
    assert path.is_file(), f"Missing required lunar terrain map: {path}"
    image = bpy.data.images.load(str(path), check_existing=True)
    image.colorspace_settings.name = colorspace
    return image


def textured_material(name, color, roughness, color_image=None, normal_image=None, rough_image=None):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    if color_image:
        tex = nodes.new("ShaderNodeTexImage")
        tex.name = "BaseColorMap"
        tex.image = color_image
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if rough_image:
        tex = nodes.new("ShaderNodeTexImage")
        tex.name = "RoughnessMap"
        tex.image = rough_image
        links.new(tex.outputs["Color"], bsdf.inputs["Roughness"])
    if normal_image:
        tex = nodes.new("ShaderNodeTexImage")
        tex.name = "NormalMap"
        tex.image = normal_image
        converter = nodes.new("ShaderNodeNormalMap")
        converter.inputs["Strength"].default_value = 1.0
        links.new(tex.outputs["Color"], converter.inputs["Color"])
        links.new(converter.outputs["Normal"], bsdf.inputs["Normal"])
    return material


def mineral_image(name, rgb, seed):
    path = OUT / f"{name.lower()}_mineral_color.png"
    rng = random.Random(seed)
    image = bpy.data.images.new(name, width=128, height=128, alpha=True)
    pixels = [0.0] * (128 * 128 * 4)
    for y in range(128):
        for x in range(128):
            world_x = (x / 127.0 - 0.5) * 12.0
            world_z = (y / 127.0 - 0.5) * 12.0
            grain = rng.uniform(-0.035, 0.035)
            if name == "Coal":
                bedding = math.sin(world_z * 4.1 + world_x * 1.7)
                color = tuple(component * (0.86 + 0.22 * max(0.0, bedding) + grain) for component in rgb)
            elif name == "Iron":
                centerline = 0.18 + 0.34 * math.sin(world_z * 1.5)
                rust = min(0.93, max(0.20, abs(world_x - centerline) / 1.35))
                rust += 0.09 * math.sin(world_x * 4.2 + world_z * 2.9)
                rust = min(0.95, max(0.14, rust))
                gunmetal = (0.20, 0.21, 0.22)
                ochre = (0.46, 0.24, 0.14)
                color = tuple((gunmetal[i] * (1-rust) + ochre[i] * rust) * (1+grain) for i in range(3))
            else:
                fracture = math.sin(world_x * 3.6 - world_z * 1.7)
                value = 0.87 + 0.15 * max(0.0, fracture) + grain
                color = tuple(component * value for component in rgb)
            index = (y * 128 + x) * 4
            for channel in range(3):
                pixels[index + channel] = max(0.0, min(1.0, color[channel]))
            pixels[index + 3] = 1.0
    image.pixels[:] = pixels
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)
    image = bpy.data.images.load(str(path), check_existing=True)
    image.colorspace_settings.name = "sRGB"
    return image


def materials_for(kind):
    bedrock = textured_material(
        "Host_Bedrock_PBR",
        (1.0, 1.0, 1.0),
        0.89,
        load_map("bedrock_color.png", "sRGB"),
        load_map("bedrock_normal.png", "Non-Color"),
        load_map("bedrock_roughness.png", "Non-Color"),
    )
    palette = {
        "Coal": ((0.105, 0.113, 0.121), 0.91),
        "Iron": ((0.40, 0.205, 0.13), 0.87),
        "Lunacite": ((0.34, 0.58, 0.69), 0.76),
    }
    color, roughness = palette[kind]
    mineral = textured_material(
        f"{kind}_Inset_Matte",
        (1.0, 1.0, 1.0),
        roughness,
        mineral_image(kind, color, 113 + SPECS.index(kind) * 29),
        load_map("bedrock_normal.png", "Non-Color"),
        load_map("bedrock_roughness.png", "Non-Color"),
    )
    return bedrock, mineral


def make_collider(kind):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 1.95))
    obj = bpy.context.object
    obj.name = f"COLLIDER_{kind}_Large"
    obj.dimensions = (5.9, 4.6, 3.9)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish_mesh(obj)
    obj.hide_render = True
    obj.hide_set(True)
    return obj


def object_bounds(objects):
    points = [obj.matrix_world @ Vector(corner) for obj in objects for corner in obj.bound_box]
    return {axis: [round(min(p[index] for p in points), 4), round(max(p[index] for p in points), 4)] for index, axis in enumerate("XYZ")}


def meshjson_group(objects, label):
    positions_blender = []
    positions_roblox = []
    triangles = []
    corner_uvs = []
    corner_normals_roblox = []
    source_objects = []
    for obj in objects:
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv_layer = mesh.uv_layers.active
        assert uv_layer is not None, f"{obj.name} has no UV layer"
        base = len(positions_blender)
        source_objects.append(obj.name)
        for vertex in mesh.vertices:
            world = obj.matrix_world @ vertex.co
            positions_blender.append([round(world.x, 6), round(world.y, 6), round(world.z, 6)])
            positions_roblox.append([round(world.x, 6), round(world.z, 6), round(-world.y, 6)])
        for tri in mesh.loop_triangles:
            triangles.append([base + index for index in tri.vertices])
            corner_uvs.append([[round(uv_layer.data[loop].uv.x, 6), round(uv_layer.data[loop].uv.y, 6)] for loop in tri.loops])
            n = tri.normal
            corner_normals_roblox.append([[round(n.x, 6), round(n.z, 6), round(-n.y, 6)] for _ in range(3)])
    return {
        "group": label,
        "objects": source_objects,
        "positions_xyz_blender_z_up": positions_blender,
        "positions_xyz_roblox_y_up": positions_roblox,
        "triangles": triangles,
        "corner_uvs_blender": corner_uvs,
        "corner_normals_xyz_roblox_y_up": corner_normals_roblox,
        "triangle_count": len(triangles),
    }


def export_selection(objects, path, kind):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if kind == "glb":
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True)
    elif kind == "fbx":
        bpy.ops.export_scene.fbx(filepath=str(path), use_selection=True, axis_forward="-Z", axis_up="Y", path_mode="COPY", embed_textures=True, add_leaf_bones=False)
    else:
        original_paths = [(image, image.filepath) for image in bpy.data.images if image.source == "FILE"]
        for image, original in original_paths:
            image.filepath = "//" + os.path.relpath(bpy.path.abspath(original), OUT).replace("\\", "/")
        bpy.ops.wm.obj_export(filepath=str(path), export_selected_objects=True, forward_axis="NEGATIVE_Z", up_axis="Y", export_materials=True)
        for image, original in original_paths:
            image.filepath = original
    bpy.ops.object.select_all(action="DESELECT")


def setup_render(kind, art):
    floor_mat = textured_material(
        "Preview_Regolith_PBR", (1, 1, 1), 0.9,
        load_map("regolith_color.png", "sRGB"),
        load_map("regolith_normal.png", "Non-Color"),
        load_map("regolith_roughness.png", "Non-Color"),
    )
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.035))
    floor = bpy.context.object
    floor.name = "PREVIEW_ONLY_Ground"
    floor.data.materials.append(floor_mat)
    uv = floor.data.uv_layers.active
    for loop in floor.data.loops:
        point = floor.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (0.5 + point.x / 12.0, 0.5 + point.y / 12.0)
    bpy.ops.object.camera_add(location=(8.6, -11.5, 7.1))
    camera = bpy.context.object
    camera.name = "PREVIEW_ONLY_Camera"
    direction = Vector((0, 0, 1.55)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 8.6
    bpy.context.scene.camera = camera
    for name, location, energy, size in (
        ("Key", (0, -5, 10), 900, 8),
        ("Fill", (-5, 1, 7), 450, 7),
    ):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.object
        light.name = "PREVIEW_ONLY_" + name
        light.data.energy = energy
        light.data.shape = "DISK"
        light.data.size = size
    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("LunarReviewWorld")
        bpy.context.scene.world = world
    world.color = (0.23, 0.24, 0.26)
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.29, 0.31, 0.34, 1)
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.7
    scene = bpy.context.scene
    scene.render.resolution_x = RENDER_SIZE
    scene.render.resolution_y = RENDER_SIZE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(OUT / f"preview_{kind.lower()}.png")
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 32


def build(kind):
    clean_scene()
    host, mineral = materials_for(kind)
    art, coverage = build_geometry(kind, host, mineral)
    collider = make_collider(kind)
    stem = f"Ore_{kind}_BoldV3_Large"
    meshjson = {
        "schema": "lunar_ore_specimen_mesh_v3",
        "specimen": kind,
        "units": "one unit equals one stud",
        "origin": "host foot at Blender Z=0; Roblox Y=0",
        "axis_conversion": "Roblox (x,y,z) = Blender (x,z,-y); triangle winding unchanged",
        "uv_note": "per-corner Blender UV; flip V only if the target API requires it",
        "materials": {
            "HOST": "../../../materials/lunar-terrain/bold-v3/bedrock_{color,normal,roughness}.png",
            "MINERAL": f"{kind.lower()}_mineral_color.png",
        },
        "meshes": [
            meshjson_group([obj for obj in art if obj.name.startswith("HOST_")], "HOST"),
            meshjson_group([obj for obj in art if obj.name.startswith("MINERAL_")], "MINERAL"),
        ],
    }
    (OUT / f"{stem}.meshjson").write_text(json.dumps(meshjson, separators=(",", ":")), encoding="utf-8")
    for extension in ("glb", "fbx", "obj"):
        export_selection(art, OUT / f"{stem}.{extension}", extension)
        export_selection([collider], OUT / f"COLLIDER_{kind}_Large.{extension}", extension)
    setup_render(kind, art)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / f"{stem}.blend"))
    bpy.ops.render.render(write_still=True)
    result = {
        "kind": kind,
        "status": "review_specimen_only",
        "source": f"{stem}.blend",
        "visual_exports": [f"{stem}.{ext}" for ext in ("glb", "fbx", "obj")],
        "collider_exports": [f"COLLIDER_{kind}_Large.{ext}" for ext in ("glb", "fbx", "obj")],
        "visual_objects": [obj.name for obj in art],
        "visual_bounds_blender_z_up": object_bounds(art),
        "collider_bounds_blender_z_up": object_bounds([collider]),
        "collider_dimensions_xyz": [5.9, 4.6, 3.9],
        "triangle_count": sum(len(obj.data.loop_triangles) for obj in art),
        "front_visible_coverage": coverage,
        "preview": f"preview_{kind.lower()}.png",
        "materials": [host.name, mineral.name],
        "textures": ["bedrock_color.png", "bedrock_normal.png", "bedrock_roughness.png", f"{kind.lower()}_mineral_color.png"],
        "ground_z": 0,
        "units": "1 Blender unit = 1 Roblox stud",
    }
    return result


if __name__ == "__main__":
    report = {"status": "built", "specimens": [build(kind) for kind in SPECS]}
    (OUT / "mesh_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print("SPECIMENS_BUILT", json.dumps({entry["kind"]: entry["triangle_count"] for entry in report["specimens"]}), flush=True)
