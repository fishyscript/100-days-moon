"""Author the separate V3 bold-angular lunar geology kit in Blender 4.4.

Only writes beside this script. Shared PBR maps are read from
assets/materials/lunar-terrain/bold-v3 and are authored separately.
"""

import json
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector


MODEL_DIR = Path(__file__).resolve().parent
ASSETS_DIR = MODEL_DIR.parent.parent.parent
MAP_DIR = ASSETS_DIR / "materials" / "lunar-terrain" / "bold-v3"
V1 = json.loads((MODEL_DIR.parent / "manifest.json").read_text(encoding="utf-8"))
EXPORT_DIR = MODEL_DIR / "exports"
TILE_STUDS = 12.0
SEED = 260926


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    missing = [str(MAP_DIR / f"{family}_{kind}.png") for family in ("regolith", "bedrock", "basalt") for kind in ("color", "normal", "roughness") if not (MAP_DIR / f"{family}_{kind}.png").is_file()]
    if missing:
        raise FileNotFoundError("V3 shared maps must be built first: " + ", ".join(missing))


def material(family):
    mat = bpy.data.materials.new(f"BoldV3_{family.title()}")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Metallic"].default_value = 0
    images = {}
    for kind in ("color", "normal", "roughness"):
        image = bpy.data.images.load(str(MAP_DIR / f"{family}_{kind}.png"), check_existing=True)
        image.name = f"{family}_{kind}"
        image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        node = nodes.new("ShaderNodeTexImage")
        node.label = f"SHARED_{family}_{kind}"
        node.image = image
        node.extension = "REPEAT"
        images[kind] = node
    links.new(images["color"].outputs["Color"], bsdf.inputs["Base Color"])
    links.new(images["roughness"].outputs["Color"], bsdf.inputs["Roughness"])
    normal = nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 1.0
    links.new(images["normal"].outputs["Color"], normal.inputs["Color"])
    links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


# Unequal straight cuts replace the rounded twelve-sided perimeter. The upper
# rings shear toward a crest, exposing broad diagonal cleaved planes.
FOOTPRINT = (
    (-1.00, -0.54), (-0.55, -1.00), (0.13, -0.89),
    (0.96, -0.70), (0.80, 0.08), (1.00, 0.69),
    (0.27, 1.00), (-0.76, 0.74), (-0.94, 0.13),
)


def add_mass(vertices, faces, *, cx, cy, hx, hy, height, yaw, seed, z0=0.0, top_shear=(0.0, 0.0), tilt=(0.0, 0.0), chip=2, shard=False):
    rng = random.Random(SEED + seed)
    ring_specs = ((0.0, 0.75), (0.25, 1.00), (1.0, 0.64)) if shard else ((0.0, 0.78), (0.20, 1.00), (0.70, 0.94), (1.0, 0.72))
    count = len(FOOTPRINT)
    footprint = []
    for index, (px, py) in enumerate(FOOTPRINT):
        chip_weight = 0.64 if index in (chip % count, (chip + 1) % count) else 1.0
        footprint.append((px * chip_weight * rng.uniform(0.93, 1.06), py * chip_weight * rng.uniform(0.93, 1.06)))
    start = len(vertices)
    cos_yaw, sin_yaw = math.cos(yaw), math.sin(yaw)
    for level, scale in ring_specs:
        for index, (px, py) in enumerate(footprint):
            # One cleaved side recedes through upper strata, forming a wide fault.
            fault = 0.64 if index in ((chip + 4) % count, (chip + 5) % count) and level >= 0.70 else 1.0
            local_x = px * hx * scale * fault + (top_shear[0] + hx * 0.16) * level
            local_y = py * hy * scale * fault + (top_shear[1] - hy * 0.11) * level
            x = cx + local_x * cos_yaw - local_y * sin_yaw
            y = cy + local_x * sin_yaw + local_y * cos_yaw
            z = z0 + height * level + level * (tilt[0] * px + tilt[1] * py)
            if level >= 1.0:
                # Broad chipped corners and uneven fracture planes break up the
                # skyline without adding small disconnected render objects.
                if index in (chip % count, (chip + 1) % count):
                    z -= 0.42 * height
                elif index in ((chip + 3) % count, (chip + 4) % count):
                    z -= 0.19 * height
                elif index == (chip + 7) % count:
                    z += 0.08 * height
            vertices.append((x, y, max(0.0, z)))
    for ring in range(len(ring_specs) - 1):
        for index in range(count):
            next_index = (index + 1) % count
            faces.append((start + ring * count + index, start + ring * count + next_index, start + (ring + 1) * count + next_index, start + (ring + 1) * count + index))
    last = start + (len(ring_specs) - 1) * count
    faces.append(tuple(start + index for index in range(count - 1, -1, -1)))
    # An off-center crest makes the exposed upper face a series of large
    # cleaved planes, rather than a single smooth polygonal tabletop.
    crest_x = cx + hx * 0.35 * cos_yaw - hy * -0.22 * sin_yaw
    crest_y = cy + hx * 0.35 * sin_yaw + hy * -0.22 * cos_yaw
    crest = len(vertices)
    vertices.append((crest_x, crest_y, z0 + height * 1.19))
    for index in range(count):
        faces.append((last + index, last + (index + 1) % count, crest))


def source_envelope(vertices, name):
    old_min = [min(point[axis] for point in vertices) for axis in range(3)]
    old_max = [max(point[axis] for point in vertices) for axis in range(3)]
    target = V1[name]["visual"]
    low, high = target["bounds_min"], target["bounds_max"]
    return [tuple(low[axis] + (point[axis] - old_min[axis]) * (high[axis] - low[axis]) / (old_max[axis] - old_min[axis]) for axis in range(3)) for point in vertices]


def projected_uv(obj):
    layer = obj.data.uv_layers.new(name="WorldProjected_12StudTile")
    for polygon in obj.data.polygons:
        normal = polygon.normal
        major = max(range(3), key=lambda axis: abs(normal[axis]))
        for loop_index in polygon.loop_indices:
            vertex = obj.data.vertices[obj.data.loops[loop_index].vertex_index].co
            if major == 2:
                uv = (vertex.x / TILE_STUDS, vertex.y / TILE_STUDS)
            elif major == 1:
                uv = (vertex.x / TILE_STUDS, vertex.z / TILE_STUDS)
            else:
                uv = (vertex.y / TILE_STUDS, vertex.z / TILE_STUDS)
            layer.data[loop_index].uv = uv


def mesh_object(name, prototype, vertices, faces, mat):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(source_envelope(vertices, prototype), [], faces)
    mesh.update(calc_edges=True)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    projected_uv(obj)
    return obj


def build_slab(mat):
    vertices, faces = [], []
    # The lower collars nearly meet, while their displaced crests expose a
    # deep diagonal fissure between the two major fractured slabs.
    add_mass(vertices, faces, cx=-2.25, cy=0.31, hx=2.50, hy=1.79, height=2.82, yaw=-0.18, seed=11, top_shear=(-0.22, -0.13), tilt=(0.21, -0.12), chip=2)
    add_mass(vertices, faces, cx=2.10, cy=-0.20, hx=2.56, hy=1.83, height=2.64, yaw=0.17, seed=29, top_shear=(0.27, 0.19), tilt=(-0.17, 0.15), chip=7)
    add_mass(vertices, faces, cx=-0.33, cy=0.67, hx=1.34, hy=0.91, height=1.69, yaw=0.33, seed=42, top_shear=(0.16, 0.07), tilt=(0.10, 0.11), chip=4, shard=True)
    add_mass(vertices, faces, cx=2.94, cy=1.02, hx=0.74, hy=0.66, height=1.48, yaw=-0.27, seed=57, chip=4, shard=True)
    return mesh_object("FracturedSlab", "fractured_slab", vertices, faces, mat)


def build_boulder(mat):
    vertices, faces = [], []
    add_mass(vertices, faces, cx=-1.40, cy=0.37, hx=2.43, hy=2.22, height=3.78, yaw=-0.19, seed=71, top_shear=(-0.24, 0.22), tilt=(0.18, -0.12), chip=5)
    add_mass(vertices, faces, cx=1.82, cy=-0.12, hx=2.42, hy=2.00, height=3.46, yaw=0.27, seed=73, top_shear=(0.32, -0.14), tilt=(-0.21, 0.07), chip=1)
    add_mass(vertices, faces, cx=-2.18, cy=-1.07, hx=1.51, hy=1.24, height=2.18, yaw=-0.33, seed=79, top_shear=(-0.20, -0.08), tilt=(-0.06, 0.16), chip=8)
    add_mass(vertices, faces, cx=-0.93, cy=1.65, hx=1.48, hy=1.43, height=2.58, yaw=0.10, seed=83, chip=3)
    add_mass(vertices, faces, cx=1.64, cy=1.37, hx=1.20, hy=1.10, height=2.06, yaw=-0.32, seed=89, chip=10, shard=True)
    return mesh_object("BroadBoulder", "broad_boulder", vertices, faces, mat)


def build_shelf(mat):
    vertices, faces = [], []
    # Four long offset cliff masses replace V2's even cross-section ribbing.
    add_mass(vertices, faces, cx=-5.69, cy=-0.17, hx=2.48, hy=2.85, height=2.53, yaw=-0.16, seed=101, top_shear=(-0.29, -0.15), tilt=(0.08, -0.20), chip=2)
    add_mass(vertices, faces, cx=-1.92, cy=0.35, hx=2.26, hy=2.72, height=2.07, yaw=0.10, seed=103, top_shear=(0.22, 0.15), tilt=(-0.18, 0.11), chip=8)
    add_mass(vertices, faces, cx=1.91, cy=-0.26, hx=2.29, hy=2.99, height=2.75, yaw=-0.14, seed=107, top_shear=(-0.26, -0.06), tilt=(0.16, 0.19), chip=5)
    add_mass(vertices, faces, cx=5.66, cy=0.12, hx=2.41, hy=2.74, height=1.83, yaw=0.16, seed=109, top_shear=(0.23, 0.09), tilt=(-0.14, -0.09), chip=7)
    add_mass(vertices, faces, cx=-0.34, cy=-2.06, hx=2.63, hy=0.56, height=1.41, yaw=-0.04, seed=113, chip=4, shard=True)
    return mesh_object("LowRimShelf", "low_rim_shelf", vertices, faces, mat)


def build_rubble(mat):
    vertices, faces = [], []
    for seed, cx, cy, hx, hy, height, yaw, chip in (
        (131, -1.26, -0.49, 0.81, 0.62, 0.81, -0.26, 3),
        (137, -0.47, 0.58, 0.77, 0.65, 1.24, 0.18, 8),
        (139, 0.55, -0.72, 0.72, 0.59, 0.78, -0.11, 1),
        (149, 1.47, 0.43, 0.72, 0.61, 1.00, 0.33, 5),
        (151, 0.00, -0.17, 0.58, 0.54, 0.53, -0.39, 10),
        (157, 0.94, 0.95, 0.52, 0.45, 0.59, 0.19, 7),
    ):
        add_mass(vertices, faces, cx=cx, cy=cy, hx=hx, hy=hy, height=height, yaw=yaw, seed=seed, chip=chip, shard=True)
    return mesh_object("RubbleCluster", "rubble_cluster", vertices, faces, mat)


def collider_for(name, prototype):
    data = V1[prototype]["collider"]
    if data is None:
        return None
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.name = "COLLIDER_" + name
    obj.dimensions = data["dimensions"]
    bpy.context.view_layer.update()
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.location = tuple((data["bounds_min"][axis] + data["bounds_max"][axis]) * 0.5 for axis in range(3))
    obj.display_type = "WIRE"
    obj.hide_render = True
    return obj


def stats(obj):
    coords = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    low = [min(point[axis] for point in coords) for axis in range(3)]
    high = [max(point[axis] for point in coords) for axis in range(3)]
    return {"triangles": sum(len(poly.vertices) - 2 for poly in obj.data.polygons), "bounds_min": [round(v, 4) for v in low], "bounds_max": [round(v, 4) for v in high], "dimensions": [round(high[axis] - low[axis], 4) for axis in range(3)], "uv_layers": len(obj.data.uv_layers), "mesh_objects": 1}


def geometry_payload(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    coords = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]
    convert = lambda vector: [round(vector.x, 6), round(vector.z, 6), round(-vector.y, 6)]
    uv = mesh.uv_layers.active
    loops = mesh.corner_normals
    tris = []
    for triangle in mesh.loop_triangles:
        tris.append({"indices": list(triangle.vertices), "uv_blender": [[round(uv.data[index].uv[0], 6), round(uv.data[index].uv[1], 6)] for index in triangle.loops] if uv else [], "normals_roblox": [convert(loops[index].vector) for index in triangle.loops]})
    vertices = [convert(point) for point in coords]
    low = [min(v[axis] for v in vertices) for axis in range(3)]
    high = [max(v[axis] for v in vertices) for axis in range(3)]
    return {"name": obj.name, "basis": "Blender (x,y,z) -> Roblox (x,z,-y)", "units": "1 Blender unit = 1 Roblox stud", "uv_projection": "dominant face axis, object coordinates divided by 12 studs", "local_origin_roblox": [0, 0, 0], "bounds_min_roblox": low, "bounds_max_roblox": high, "local_center_roblox": [round((low[axis] + high[axis]) * 0.5, 6) for axis in range(3)], "vertices_roblox": vertices, "triangles": tris}


def export_asset(prototype, visual, collider):
    bpy.ops.object.select_all(action="DESELECT")
    chosen = [visual] + ([collider] if collider else [])
    for obj in chosen:
        obj.select_set(True)
        obj.hide_set(False)
        obj.hide_render = False
    bpy.context.view_layer.objects.active = visual
    glb = EXPORT_DIR / f"{prototype}.glb"
    fbx = EXPORT_DIR / f"{prototype}.fbx"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    bpy.ops.export_scene.fbx(filepath=str(fbx), use_selection=True, apply_unit_scale=True, axis_forward="-Z", axis_up="Y", bake_anim=False)
    geo = EXPORT_DIR / f"{prototype}_geometry.json"
    geo.write_text(json.dumps({"visual": geometry_payload(visual), "collider": geometry_payload(collider) if collider else None}, separators=(",", ":")), encoding="utf-8")
    if collider:
        collider.hide_render = True
    return {"glb": glb.relative_to(MODEL_DIR).as_posix(), "fbx": fbx.relative_to(MODEL_DIR).as_posix(), "geometry_json": geo.relative_to(MODEL_DIR).as_posix(), "visual": stats(visual), "collider": stats(collider) if collider else None, "material_family": "basalt" if prototype in ("low_rim_shelf", "rubble_cluster") else "bedrock"}


def preview(visuals, materials):
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.hide_render = True
    for visual, (x, y) in zip(visuals, ((-10, 0), (-3, 0), (5, 0), (12, 0))):
        duplicate = visual.copy()
        duplicate.data = visual.data.copy()
        duplicate.name = "PREVIEW_" + visual.name
        bpy.context.collection.objects.link(duplicate)
        duplicate.location = (x, y, 0)
        duplicate.hide_render = False
    bpy.ops.mesh.primitive_plane_add(size=200)
    ground = bpy.context.object
    ground.name = "PREVIEW_RegolithGround"
    ground.data.materials.append(materials["regolith"])
    ground.location.z = -0.06
    projected_uv(ground)
    # Adjacent exposed bedrock patch uses the exact shared map and 12-stud UV
    # scale, making rock-versus-Terrain texture continuity visible in preview.
    patch_vertices = [(-18, 3, -0.04), (-12, 5, -0.04), (-5, 4, -0.04), (2, 6, -0.04), (10, 4, -0.04), (18, 5, -0.04), (19, 10, -0.04), (-19, 10, -0.04)]
    patch_mesh = bpy.data.meshes.new("BedrockPatch_Mesh")
    patch_mesh.from_pydata(patch_vertices, [], [tuple(range(len(patch_vertices)))])
    patch_mesh.update()
    patch = bpy.data.objects.new("PREVIEW_BedrockPatch", patch_mesh)
    bpy.context.collection.objects.link(patch)
    patch.data.materials.append(materials["bedrock"])
    projected_uv(patch)
    bpy.ops.object.camera_add(location=(21, -31, 22))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((0, 0, 2)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 32
    bpy.context.scene.camera = camera
    bpy.ops.object.light_add(type="AREA", location=(-11, -12, 20))
    bpy.context.object.data.energy = 3200
    bpy.context.object.data.size = 14
    bpy.context.object.data.color = (1.0, 1.0, 1.0)
    bpy.ops.object.light_add(type="AREA", location=(13, 9, 13))
    bpy.context.object.data.energy = 2600
    bpy.context.object.data.size = 12
    bpy.context.object.data.color = (1.0, 1.0, 1.0)
    bpy.context.scene.world = bpy.data.worlds.new("MoonPreviewWorld")
    bpy.context.scene.world.use_nodes = True
    bpy.context.scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.55, 0.55, 0.55, 1.0)
    bpy.context.scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.8
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(MODEL_DIR / "preview.png")
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(MODEL_DIR / "BoldGeologyV3.blend"))
    bpy.ops.render.render(write_still=True)


def main():
    reset()
    materials = {family: material(family) for family in ("regolith", "bedrock", "basalt")}
    prototypes = (
        ("fractured_slab", build_slab(materials["bedrock"])),
        ("broad_boulder", build_boulder(materials["bedrock"])),
        ("low_rim_shelf", build_shelf(materials["basalt"])),
        ("rubble_cluster", build_rubble(materials["basalt"])),
    )
    report = {name: export_asset(name, visual, collider_for(visual.name, name)) for name, visual in prototypes}
    report["materials"] = {family: {kind: (MAP_DIR / f"{family}_{kind}.png").relative_to(ASSETS_DIR).as_posix() for kind in ("color", "normal", "roughness")} for family in materials}
    report["tile_studs"] = TILE_STUDS
    report["version"] = "bold-v3"
    report["units"] = "1 Blender unit = 1 Roblox stud; Blender Z is up, GLB is Y-up; base Z=0"
    report["v1_bounds_contract"] = {name: {"visual": V1[name]["visual"], "collider": V1[name]["collider"]} for name, _ in prototypes}
    (MODEL_DIR / "manifest.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    preview([visual for _, visual in prototypes], materials)


if __name__ == "__main__":
    main()
