"""Build a compact, editable lunar geology sample with shared procedural PBR maps.

Run with Blender 4.4: blender --background --python build_lunar_geology.py
One Blender unit is one Roblox stud. Each export has its base at Z=0 in Blender.
"""

import json
import math
import random
import struct
import zlib
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector


MODEL_DIR = Path(__file__).resolve().parent
MATERIAL_DIR = MODEL_DIR.parent.parent / "materials" / "lunar-terrain"
EXPORT_DIR = MODEL_DIR / "exports"
SIZE = 1024
SEED = 270922


def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in list(bpy.data.collections):
        if collection.name != bpy.context.scene.collection.name:
            bpy.data.collections.remove(collection)
    MATERIAL_DIR.mkdir(parents=True, exist_ok=True)
    EXPORT_DIR.mkdir(parents=True, exist_ok=True)


def periodic_height(family_index):
    def tile_noise(grid_size, seed):
        grid = np.random.default_rng(seed).random((grid_size, grid_size), dtype=np.float32)
        positions = np.arange(SIZE, dtype=np.float32) * grid_size / SIZE
        indices = np.floor(positions).astype(np.int32)
        blend = positions - indices
        blend = blend * blend * (3 - 2 * blend)
        next_indices = (indices + 1) % grid_size
        a = grid[indices[:, None], indices[None, :]]
        b = grid[indices[:, None], next_indices[None, :]]
        c = grid[next_indices[:, None], indices[None, :]]
        d = grid[next_indices[:, None], next_indices[None, :]]
        upper = a * (1 - blend[None, :]) + b * blend[None, :]
        lower = c * (1 - blend[None, :]) + d * blend[None, :]
        return upper * (1 - blend[:, None]) + lower * blend[:, None]

    height = np.zeros((SIZE, SIZE), dtype=np.float32)
    for octave, amplitude in ((8, 0.42), (23, 0.27), (61, 0.18), (151, 0.09), (347, 0.04)):
        height += amplitude * (tile_noise(octave, SEED + family_index * 97 + octave) - 0.5)

    # A few wrapped pits and narrow crooked breaks give the shared maps geology
    # without a repeated diagonal brush pattern or a unique texture per mesh.
    rng = random.Random(SEED + family_index * 503)
    axis = np.arange(SIZE, dtype=np.float32) / SIZE
    u, v = np.meshgrid(axis, axis)
    for _ in range(12 if family_index == 0 else 22):
        cx, cy = rng.random(), rng.random()
        radius = rng.uniform(0.004, 0.016)
        dx = (u - cx + 0.5) % 1 - 0.5
        dy = (v - cy + 0.5) % 1 - 0.5
        squared = (dx * dx + dy * dy) / (radius * radius)
        height -= (0.018 if family_index == 0 else 0.045) * np.exp(-squared * 2.4)
    for _ in range(2 if family_index == 0 else 8):
        cx, cy = rng.random(), rng.random()
        angle = rng.random() * math.tau
        length = rng.uniform(0.05, 0.16)
        width = rng.uniform(0.0008, 0.0022)
        dx = (u - cx + 0.5) % 1 - 0.5
        dy = (v - cy + 0.5) % 1 - 0.5
        along = dx * math.cos(angle) + dy * math.sin(angle)
        across = -dx * math.sin(angle) + dy * math.cos(angle)
        across += 0.0018 * np.sin(along * 120 + rng.random() * math.tau)
        taper = np.clip((length * 0.5 - np.abs(along)) / (length * 0.16), 0, 1)
        height -= (0.015 if family_index == 0 else 0.065) * np.exp(-(across / width) ** 2) * taper
    height = (height - height.min()) / max(1e-5, height.max() - height.min())
    if family_index == 0:
        height = 0.4 + (height - 0.5) * 0.55
    return np.clip(height, 0, 1)


def save_image(name, rgba, color_space):
    pixels = np.clip(rgba * 255, 0, 255).astype(np.uint8)
    payload = b"".join(b"\x00" + pixels[row].tobytes() for row in range(SIZE))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    path = MATERIAL_DIR / f"{name}.png"
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(payload, level=6))
        + chunk(b"IEND", b"")
    )
    image = bpy.data.images.load(str(path))
    image.name = name
    image.colorspace_settings.name = color_space
    return image


def make_maps(family, family_index, base_rgb, roughness_base):
    height = periodic_height(family_index)
    broad = np.clip((height - 0.5) * (0.28 if family == "regolith" else 0.58), -0.32, 0.32)
    color = np.empty((SIZE, SIZE, 4), dtype=np.float32)
    for channel in range(3):
        color[:, :, channel] = np.clip(base_rgb[channel] * (1 + broad), 0, 1)
    color[:, :, 3] = 1

    dx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    dy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    normal_strength = 1.6 if family == "regolith" else 3.1
    nx = -dx * normal_strength
    ny = -dy * normal_strength
    nz = np.ones_like(nx)
    magnitude = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack((nx / magnitude * 0.5 + 0.5, ny / magnitude * 0.5 + 0.5, nz / magnitude * 0.5 + 0.5, np.ones_like(nx)), axis=2)

    rough = np.clip(roughness_base + (height - 0.5) * 0.09, 0.65, 0.98)
    roughness = np.stack((rough, rough, rough, np.ones_like(rough)), axis=2)
    return {
        "color": save_image(f"{family}_color", color, "sRGB"),
        "normal": save_image(f"{family}_normal", normal, "Non-Color"),
        "roughness": save_image(f"{family}_roughness", roughness, "Non-Color"),
    }


def material_from_maps(family, images):
    material = bpy.data.materials.new(f"Lunar_{family.title()}")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0
    for name, location in (("color", (-700, 200)), ("roughness", (-700, -50)), ("normal", (-700, -300))):
        node = nodes.new("ShaderNodeTexImage")
        node.label = f"SHARED_{family}_{name}"
        node.image = images[name]
        node.location = location
        if name == "color":
            links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        elif name == "roughness":
            links.new(node.outputs["Color"], bsdf.inputs["Roughness"])
        else:
            normal = nodes.new("ShaderNodeNormalMap")
            normal.location = (-400, -300)
            normal.inputs["Strength"].default_value = 0.55
            links.new(node.outputs["Color"], normal.inputs["Color"])
            links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return material


def mesh_object(name, vertices, faces, material):
    mesh = bpy.data.meshes.new(f"{name}_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update(calc_edges=True)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def faceted_prism(name, rx, ry, height, sides, material, seed, top_skew=0.0, detailed=False):
    rng = random.Random(seed)
    angles = [math.tau * i / sides for i in range(sides)]
    radii = [rng.uniform(0.80, 1.10) for _ in angles]
    if detailed:
        for index in rng.sample(range(sides), max(3, sides // 7)):
            radii[index] *= rng.uniform(0.72, 0.86)
    ring_specs = (
        ((0.0, 0.72), (0.10, 0.93), (0.22, 1.04), (0.49, 1.0), (0.76, 0.97), (0.91, 0.91), (1.0, 0.78), (1.02, 0.52), (1.04, 0.24))
        if detailed else ((0.0, 0.79), (0.18, 1.03), (0.82, 1.0), (1.0, 0.78))
    )
    vertices = []
    for ring, scale in ring_specs:
        for i, angle in enumerate(angles):
            x = math.cos(angle) * rx * radii[i] * scale + ring * top_skew
            y = math.sin(angle) * ry * radii[i] * scale
            z = height * ring
            if ring >= 0.91:
                z *= rng.uniform(0.91, 1.055)
            vertices.append((x, y, z))
    faces = []
    for ring in range(len(ring_specs) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((ring * sides + i, ring * sides + j, (ring + 1) * sides + j, (ring + 1) * sides + i))
    vertices.append((top_skew, 0, height * 1.03))
    top_center = len(vertices) - 1
    vertices.append((0, 0, 0))
    bottom_center = len(vertices) - 1
    for i in range(sides):
        top_ring_start = (len(ring_specs) - 1) * sides
        faces.append((top_ring_start + i, top_ring_start + (i + 1) % sides, top_center))
        faces.append(((i + 1) % sides, i, bottom_center))
    return mesh_object(name, vertices, faces, material)


def boulder(material):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1)
    obj = bpy.context.object
    obj.name = "BroadBoulder"
    obj.data.materials.append(material)
    for vertex in obj.data.vertices:
        direction = vertex.co.normalized()
        factor = 1 + 0.19 * math.sin(direction.x * 9 + direction.y * 5) + 0.12 * math.sin(direction.z * 13 - direction.x * 7)
        factor += 0.08 * math.sin(direction.y * 17 + direction.z * 11)
        vertex.co.x *= 3.5 * factor
        vertex.co.y *= 2.7 * factor
        vertex.co.z = max(-1.65, vertex.co.z * 2.25 * factor)
        if vertex.co.z > 1.1:
            vertex.co.z = 1.1 + (vertex.co.z - 1.1) * 0.68
    floor = min(vertex.co.z for vertex in obj.data.vertices)
    for vertex in obj.data.vertices:
        vertex.co.z = max(0, vertex.co.z - floor)
    return obj


def rim_shelf(material):
    vertices = []
    sections = 43
    rng = random.Random(SEED + 433)
    for i in range(sections):
        t = i / (sections - 1)
        x = (t - 0.5) * 15 + (rng.uniform(-0.10, 0.10) if 0 < i < sections - 1 else 0)
        bend = 0.68 * math.sin(t * math.pi * 1.35)
        high = 2.35 + 0.33 * math.sin(t * 15) + rng.uniform(-0.10, 0.10)
        rear = 2.5 + bend + rng.uniform(-0.08, 0.08)
        front = -2.5 + bend + rng.uniform(-0.12, 0.12)
        vertices.extend((
            (x, rear, 0),
            (x, rear, high * 0.48),
            (x, rear - 0.15, high * 0.84),
            (x, rear - 0.45, high),
            (x, front + 0.46, high * 0.97),
            (x, front + 0.15, high * 0.85),
            (x, front, high * 0.44),
            (x, front, 0),
        ))
    faces = []
    for i in range(sections - 1):
        for j in range(7):
            a = i * 8 + j
            faces.append((a, a + 1, a + 9, a + 8))
        a = i * 8
        faces.append((a + 7, a, a + 8, a + 15))
    last = (sections - 1) * 8
    faces.extend((tuple(range(7, -1, -1)), tuple(range(last, last + 8))))
    return mesh_object("LowRimShelf", vertices, faces, material)


def rubble(material):
    positions = ((-1.5, -0.5, 0.8), (-0.5, 0.7, 1.2), (0.6, -0.8, 0.65), (1.5, 0.5, 1.0), (-0.1, -0.4, 0.55), (1.0, 1.2, 0.48))
    pieces = []
    for index, (x, y, size) in enumerate(positions):
        piece = faceted_prism(f"RubblePiece{index + 1}", size * 0.72, size * 0.56, size, 7, material, SEED + index * 41)
        piece.location.x = x
        piece.location.y = y
        pieces.append(piece)
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = "RubbleCluster"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def collider_for(name, dimensions):
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.name = f"COLLIDER_{name}"
    collider_dimensions = (dimensions[0] * 0.78, dimensions[1] * 0.72, dimensions[2] * 0.78)
    obj.dimensions = collider_dimensions
    bpy.context.view_layer.update()
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location.z = collider_dimensions[2] * 0.5
    obj.display_type = "WIRE"
    obj.hide_render = True
    return obj


def unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.015)
    bpy.ops.object.mode_set(mode="OBJECT")


def object_stats(obj):
    triangles = sum(max(0, len(poly.vertices) - 2) for poly in obj.data.polygons)
    coords = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    minima = [min(co[i] for co in coords) for i in range(3)]
    maxima = [max(co[i] for co in coords) for i in range(3)]
    return {"triangles": triangles, "bounds_min": [round(v, 4) for v in minima], "bounds_max": [round(v, 4) for v in maxima], "dimensions": [round(maxima[i] - minima[i], 4) for i in range(3)], "uv_layers": len(obj.data.uv_layers)}


def geometry_payload(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    coordinates = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]

    def convert(vector):
        return [round(vector.x, 6), round(vector.z, 6), round(-vector.y, 6)]

    vertices = [convert(point) for point in coordinates]
    triangles = []
    uv_layer = mesh.uv_layers.active
    corners = mesh.corner_normals if hasattr(mesh, "corner_normals") else None
    for triangle in mesh.loop_triangles:
        uv = [[round(uv_layer.data[loop].uv[0], 6), round(uv_layer.data[loop].uv[1], 6)] for loop in triangle.loops] if uv_layer else []
        normals = [convert(corners[loop].vector) for loop in triangle.loops] if corners else [convert(mesh.polygons[triangle.polygon_index].normal)] * 3
        triangles.append({"indices": list(triangle.vertices), "uv_blender": uv, "normals_roblox": normals})
    minima = [min(vertex[axis] for vertex in vertices) for axis in range(3)]
    maxima = [max(vertex[axis] for vertex in vertices) for axis in range(3)]
    return {
        "name": obj.name,
        "basis": "Blender (x,y,z) -> Roblox (x,z,-y)",
        "units": "1 Blender unit = 1 Roblox stud",
        "local_origin_roblox": [0, 0, 0],
        "bounds_min_roblox": minima,
        "bounds_max_roblox": maxima,
        "local_center_roblox": [round((minima[axis] + maxima[axis]) * 0.5, 6) for axis in range(3)],
        "vertices_roblox": vertices,
        "triangles": triangles,
    }


def export_asset(name, visual, collider):
    selected = [visual] + ([collider] if collider else [])
    bpy.ops.object.select_all(action="DESELECT")
    for obj in selected:
        obj.select_set(True)
        obj.hide_set(False)
        obj.hide_render = False
    bpy.context.view_layer.objects.active = visual
    glb = EXPORT_DIR / f"{name}.glb"
    fbx = EXPORT_DIR / f"{name}.fbx"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True, export_apply=True)
    bpy.ops.export_scene.fbx(filepath=str(fbx), use_selection=True, apply_unit_scale=True, axis_forward="-Z", axis_up="Y", bake_anim=False)
    geometry_file = EXPORT_DIR / f"{name}_geometry.json"
    geometry_file.write_text(json.dumps({"visual": geometry_payload(visual), "collider": geometry_payload(collider) if collider else None}, separators=(",", ":")), encoding="utf-8")
    if collider:
        collider.hide_render = True
    return {"glb": glb.relative_to(MODEL_DIR).as_posix(), "fbx": fbx.relative_to(MODEL_DIR).as_posix(), "geometry_json": geometry_file.relative_to(MODEL_DIR).as_posix(), "visual": object_stats(visual), "collider": object_stats(collider) if collider else None}


def build_preview(visuals, materials):
    for image in bpy.data.images:
        if image.filepath and image.filepath.endswith(".png"):
            image.filepath = "//../../materials/lunar-terrain/" + Path(image.filepath).name
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.hide_render = True
    placements = ((-10, 0), (-3, 0), (5, 0), (12, 0))
    for visual, (x, y) in zip(visuals, placements):
        duplicate = visual.copy()
        duplicate.data = visual.data.copy()
        duplicate.name = f"PREVIEW_{visual.name}"
        bpy.context.collection.objects.link(duplicate)
        duplicate.location = (x, y, 0)
        duplicate.hide_render = False
    bpy.ops.mesh.primitive_plane_add(size=200)
    plane = bpy.context.object
    plane.name = "PREVIEW_RegolithGround"
    plane.data.materials.append(materials["regolith"])
    plane.location.z = -0.06

    bpy.ops.object.camera_add(location=(21, -31, 22))
    camera = bpy.context.object
    direction = Vector((0, 0, 2)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 32
    bpy.context.scene.camera = camera
    bpy.ops.object.light_add(type="AREA", location=(-11, -12, 20))
    bpy.context.object.data.energy = 1800
    bpy.context.object.data.size = 14
    bpy.context.object.data.color = (0.82, 0.88, 1.0)
    bpy.ops.object.light_add(type="AREA", location=(13, 9, 13))
    bpy.context.object.data.energy = 900
    bpy.context.object.data.size = 12
    bpy.context.scene.world.color = (0.015, 0.02, 0.032)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(MODEL_DIR / "preview.png")
    bpy.ops.wm.save_as_mainfile(filepath=str(MODEL_DIR / "LunarGeologySample.blend"))
    bpy.ops.render.render(write_still=True)


def main():
    reset()
    map_sets = {
        "regolith": make_maps("regolith", 0, (0.64, 0.66, 0.69), 0.92),
        "bedrock": make_maps("bedrock", 1, (0.49, 0.52, 0.57), 0.84),
        "basalt": make_maps("basalt", 2, (0.32, 0.34, 0.38), 0.81),
    }
    materials = {family: material_from_maps(family, images) for family, images in map_sets.items()}
    slab = faceted_prism("FracturedSlab", 4.3, 2.2, 2.8, 31, materials["bedrock"], SEED, top_skew=0.45, detailed=True)
    broad = boulder(materials["basalt"])
    shelf = rim_shelf(materials["bedrock"])
    chips = rubble(materials["basalt"])
    visuals = [slab, broad, shelf, chips]
    for visual in visuals:
        unwrap(visual)
    colliders = [collider_for(slab.name, object_stats(slab)["dimensions"]), collider_for(broad.name, object_stats(broad)["dimensions"]), collider_for(shelf.name, object_stats(shelf)["dimensions"]), None]
    names = ("fractured_slab", "broad_boulder", "low_rim_shelf", "rubble_cluster")
    report = {name: export_asset(name, visual, collider) for name, visual, collider in zip(names, visuals, colliders)}
    report["materials"] = {family: {kind: (MATERIAL_DIR / f"{family}_{kind}.png").relative_to(MODEL_DIR.parent.parent).as_posix() for kind in ("color", "normal", "roughness")} for family in map_sets}
    report["units"] = "1 Blender unit = 1 Roblox stud; Blender Z is vertical; bottom at 0"
    (MODEL_DIR / "manifest.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    build_preview(visuals, materials)


if __name__ == "__main__":
    main()
