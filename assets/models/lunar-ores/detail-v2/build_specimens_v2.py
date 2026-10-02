"""Build three editable, review-only DETAIL V2 lunar ore specimens with ground at Blender Z=0.

Run with Blender 4.4: blender --background --python build_specimens.py
One Blender unit is one Roblox stud. These are Large-stage art probes, not runtime templates.
"""

import bpy
import bmesh
import json
import math
import os
import random
from pathlib import Path
from mathutils import Vector


OUT = Path(__file__).resolve().parent
MAPS = OUT.parents[2] / "materials" / "lunar-terrain" / "detail-v2"
SPECS = ("Coal", "Iron", "Lunacite")
RENDER_SIZE = 900


def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = "BLENDER_EEVEE_NEXT"


def load_map(stem, colorspace):
    path = MAPS / stem
    if not path.exists():
        return None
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
        converter.inputs["Strength"].default_value = 0.35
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
            grain = 0.048 * math.sin(x * 0.19 + y * 0.13) + rng.uniform(-0.075, 0.075)
            strata = 0.07 * math.sin(y * 0.27 + x * 0.06) if name == "Coal" else 0.0
            value = 0.92 + grain + strata
            index = (y * 128 + x) * 4
            for channel in range(3):
                pixels[index + channel] = max(0.0, min(1.0, rgb[channel] * value))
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
        (0.33, 0.35, 0.37),
        0.89,
        load_map("bedrock_color.png", "sRGB"),
        load_map("bedrock_normal.png", "Non-Color"),
        load_map("bedrock_roughness.png", "Non-Color"),
    )
    palette = {
        "Coal": ((0.042, 0.048, 0.052), 0.91),
        "Iron": ((0.31, 0.13, 0.075), 0.82),
        "Lunacite": ((0.29, 0.47, 0.54), 0.72),
    }
    color, roughness = palette[kind]
    mineral = textured_material(
        f"{kind}_Inset_Matte",
        color,
        roughness,
        mineral_image(kind, color, 113 + SPECS.index(kind) * 29),
    )
    if kind == "Lunacite":
        mineral.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value = 0.05
    return bedrock, mineral


def make_rock(name, location, size, seed, material, subdivisions=1):
    rng = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=location)
    obj = bpy.context.object
    obj.name = name
    for vertex in obj.data.vertices:
        x, y, z = vertex.co
        if z > 0.55:
            z *= rng.uniform(0.75, 1.06)
        vertex.co = (
            x * size[0] * rng.uniform(0.92 if subdivisions > 1 else 0.85, 1.08),
            y * size[1] * rng.uniform(0.92 if subdivisions > 1 else 0.84, 1.08),
            z * size[2],
        )
    obj.data.materials.append(material)
    return obj


def carve_cleft(obj, location, size, subdivisions=2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=location)
    cutter = bpy.context.object
    cutter.name = "BUILD_ONLY_CleftCutter"
    cutter.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.context.view_layer.objects.active = obj
    modifier = obj.modifiers.new("EmbeddedMineralCleft", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def front_surface_y(host, x, z):
    """Find the front of this host mesh so seams sit against actual faceted geometry."""
    origin = Vector((x, -5.0, z)) - host.location
    found, position, _, _ = host.ray_cast(origin, Vector((0, 1, 0)))
    assert found, f"No host surface for mineral at x={x}, z={z}"
    return position.y + host.location.y


def make_embedded_seam(name, host, path, widths, material):
    """One connected irregular cleft face following the host, with buried sidewalls."""
    vertices = []
    faces = []
    for i, (x, z) in enumerate(path):
        prev = path[max(0, i - 1)]
        nxt = path[min(len(path) - 1, i + 1)]
        tangent_x, tangent_z = nxt[0] - prev[0], nxt[1] - prev[1]
        length = math.hypot(tangent_x, tangent_z)
        normal_x, normal_z = -tangent_z / length, tangent_x / length
        for side in (-1, 1):
            px = x + normal_x * widths[i] * side * 0.35
            pz = z + normal_z * widths[i] * side * 0.35
            surface = front_surface_y(host, px, pz)
            raise_edge = 0.022 + 0.018 * ((i + (side + 1) // 2) % 3)
            vertices.append((px, surface - raise_edge, pz))
            vertices.append((px, surface + 0.12, pz))
    for i in range(len(path) - 1):
        a, b = i * 4, (i + 1) * 4
        # Front is Blender -Y; these two cap triangles must face outward for
        # Roblox MeshParts with DoubleSided=false.
        faces.extend(((a, b + 2, a + 2), (a, b, b + 2),
                      (a, b, b + 1), (a, b + 1, a + 1),
                      (a + 2, a + 3, b + 3), (a + 2, b + 3, b + 2)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def make_layered_inclusion(name, center, radius, material, seed):
    """Thin broken coal bed, recessed into its host cleft rather than a rounded pebble."""
    rng = random.Random(seed)
    vertices = []
    points = 7
    for depth, scale in ((0.0, 1.0), (0.12, 0.84)):
        for i in range(points):
            angle = math.tau * i / points
            wobble = rng.uniform(0.82, 1.12)
            vertices.append((center[0] + math.cos(angle) * radius[0] * scale * wobble,
                             center[1] + depth + (0.035 * math.sin(i * 2.4 + seed) if depth == 0.0 else 0.0),
                             center[2] + math.sin(angle) * radius[1] * scale * wobble))
    faces = []
    for i in range(1, points - 1):
        faces.append((0, i, i + 1))
    for i in range(points):
        nxt = (i + 1) % points
        faces.extend(((i, nxt, points + nxt), (i, points + nxt, points + i)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def make_crystal(name, center, radius, height, material, seed):
    rng = random.Random(seed)
    vertices = []
    sides = 5
    for i in range(sides):
        angle = i * math.tau / sides + 0.17
        vertices.append((center[0] + radius * math.cos(angle), center[1] + radius * math.sin(angle), center[2]))
    for i in range(sides):
        angle = i * math.tau / sides + 0.17
        vertices.append((center[0] + radius * 0.76 * math.cos(angle), center[1] + radius * 0.76 * math.sin(angle) - 0.06, center[2] + height * 0.65))
    vertices.append((center[0] + rng.uniform(-0.08, 0.08), center[1] - 0.12, center[2] + height))
    faces = [tuple(reversed(range(sides)))]
    for i in range(sides):
        nxt = (i + 1) % sides
        faces.append((i, nxt, sides + nxt, sides + i))
        faces.append((sides + i, sides + nxt, sides * 2))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def finish_mesh(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.uv.smart_project(island_margin=0.025)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.validate(clean_customdata=False)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    return obj


def join_material_group(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = name
    joined.data.calc_loop_triangles()
    return joined


def build_geometry(kind, host, mineral):
    art = []
    shapes = [
        ("Core", (0.0, 0.18, 1.88), (2.65, 1.92, 1.88), 10),
        ("LeftShoulder", (-1.96, -0.48, 1.02), (1.00, 1.12, 1.02), 21),
        ("RightShoulder", (1.96, -0.43, 1.07), (0.99, 1.09, 1.07), 27),
        ("FrontFoot", (0.16, -1.48, 0.46), (1.66, 0.60, 0.46), 33),
    ]
    offset = SPECS.index(kind) * 101
    for name, location, scale, seed in shapes:
        subdivisions = 3 if name == "Core" or name.endswith("Shoulder") else 1
        art.append(make_rock(f"HOST_{name}", location, scale, offset + seed, host, subdivisions))
    # The added fractures change silhouette and shadow, not only texture detail.
    carve_cleft(art[0], (1.20, -1.55, 3.03), (0.53, 0.45, 0.28), 1)
    carve_cleft(art[0], (-1.57, -1.51, 2.70), (0.45, 0.38, 0.25), 1)
    carve_cleft(art[1], (-1.91, -1.33, 1.58), (0.37, 0.27, 0.22), 1)
    carve_cleft(art[2], (2.03, -1.26, 1.49), (0.34, 0.26, 0.20), 1)
    if kind == "Coal":
        carve_cleft(art[0], (-0.52, -1.91, 1.72), (1.15, 0.51, 0.52))
        carve_cleft(art[0], (0.18, -1.93, 1.46), (0.62, 0.38, 0.24), 1)
    elif kind == "Lunacite":
        carve_cleft(art[0], (0.24, -1.92, 1.73), (1.02, 0.48, 0.53))
        carve_cleft(art[0], (0.75, -1.70, 1.93), (0.41, 0.39, 0.29), 1)
    if kind == "Coal":
        art.append(make_layered_inclusion("MINERAL_Coal_LowerBed", (-0.49, -1.78, 1.64), (0.66, 0.25), mineral, 71))
        art.append(make_layered_inclusion("MINERAL_Coal_UpperBed", (-0.76, -1.82, 1.88), (0.47, 0.18), mineral, 81))
        art.append(make_layered_inclusion("MINERAL_Coal_BrokenBranch", (0.15, -1.88, 1.48), (0.43, 0.10), mineral, 87))
    elif kind == "Iron":
        art.append(make_embedded_seam(
            "MINERAL_Iron_MainSeam", art[0],
            [(-1.28, 2.47), (-1.04, 2.40), (-0.76, 2.36), (-0.49, 2.19), (-0.14, 2.10),
             (0.10, 1.93), (0.37, 1.82), (0.66, 1.64), (0.91, 1.57), (1.17, 1.46)],
            [0.22, 0.35, 0.32, 0.49, 0.31, 0.39, 0.47, 0.32, 0.25, 0.18], mineral,
        ))
        art.append(make_embedded_seam(
            "MINERAL_Iron_Branch", art[0],
            [(-0.49, 2.19), (-0.56, 1.98), (-0.67, 1.79), (-0.80, 1.61)],
            [0.26, 0.22, 0.16, 0.10], mineral,
        ))
        art.append(make_embedded_seam(
            "MINERAL_Iron_Hairline", art[0],
            [(0.39, 1.81), (0.57, 2.02), (0.75, 2.17)],
            [0.19, 0.15, 0.09], mineral,
        ))
    else:
        art.append(make_layered_inclusion("MINERAL_Lunacite_FractureBed", (0.26, -1.81, 1.58), (0.64, 0.25), mineral, 141))
        for i, (center, radius, height) in enumerate([
            ((-0.26, -1.90, 1.54), 0.16, 0.43),
            ((0.07, -1.97, 1.57), 0.22, 0.64),
            ((0.36, -1.94, 1.51), 0.18, 0.51),
            ((0.65, -1.81, 1.55), 0.15, 0.36),
            ((1.00, -1.59, 1.72), 0.11, 0.29),
        ]):
            art.append(make_crystal(f"MINERAL_Lunacite_Tip_{i + 1}", center, radius, height, mineral, 150 + i))
    finished = [finish_mesh(obj) for obj in art]
    hosts = [obj for obj in finished if obj.name.startswith("HOST_")]
    minerals = [obj for obj in finished if obj.name.startswith("MINERAL_")]
    return [
        join_material_group(hosts, "HOST_FracturedBedrock"),
        join_material_group(minerals, f"MINERAL_{kind}_Inset"),
    ]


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
    floor_mat = textured_material("Preview_Dust", (0.40, 0.41, 0.42), 1)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.035))
    floor = bpy.context.object
    floor.name = "PREVIEW_ONLY_Ground"
    floor.data.materials.append(floor_mat)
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
    art = build_geometry(kind, host, mineral)
    collider = make_collider(kind)
    stem = f"Ore_{kind}_DetailV2_Large"
    meshjson = {
        "schema": "lunar_ore_specimen_mesh_v2",
        "specimen": kind,
        "units": "one unit equals one stud",
        "origin": "host foot at Blender Z=0; Roblox Y=0",
        "axis_conversion": "Roblox (x,y,z) = Blender (x,z,-y); triangle winding unchanged",
        "uv_note": "per-corner Blender UV; flip V only if the target API requires it",
        "materials": {
            "HOST": "../../../materials/lunar-terrain/detail-v2/bedrock_{color,normal,roughness}.png",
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
