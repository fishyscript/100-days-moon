"""Build twelve category-sized regional lunar rocks with the shared rough V3 maps.

Run with Blender 4.4: blender -b --python build_chunk4_geology.py
All outputs stay beside this script. The per-category collider exports are review
references only: ImportedRockPublisher generates its own Medium/Tall proxies.
"""

import hashlib
import json
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MAPS = ROOT / "materials" / "lunar-terrain" / "bold-v3" / "rough-pass"
EXPORTS = HERE / "exports"
TILE = 12.0
SEED = 4260926

# Roblox X, Y, Z dimensions, close to the existing category medians.
ASSETS = (
    ("Formation_Low_PaleEjectaLedge", "Formation_Low", "bedrock", "PaleEjecta", (15.2, 9.3, 15.3), "shelf"),
    ("Formation_Low_DarkFractureSlab", "Formation_Low", "basalt", "DarkFracture", (15.4, 7.7, 13.8), "split"),
    ("Formation_Medium_BrokenHighlandRidge", "Formation_Medium", "bedrock", "BrokenHighland", (15.8, 16.0, 15.7), "ridge"),
    ("Formation_Medium_BasaltFaultWall", "Formation_Medium", "basalt", "DarkFracture", (14.8, 16.5, 15.5), "fault"),
    ("Formation_Tall_ShatteredRidgeline", "Formation_Tall", "bedrock", "BrokenHighland", (16.0, 23.5, 17.2), "spire"),
    ("Formation_Tall_AnomalyMonolith", "Formation_Tall", "basalt", "RestrainedAnomaly", (15.0, 22.0, 14.0), "anomaly"),
    ("Loose_Small_EjectaChips", "Loose_Small", "bedrock", "PaleEjecta", (6.8, 3.5, 6.2), "chips"),
    ("Loose_Small_BasaltSplinters", "Loose_Small", "basalt", "DarkFracture", (6.2, 4.0, 5.8), "splinters"),
    ("Loose_Medium_RegolithBlock", "Loose_Medium", "regolith", "LandingBasin", (5.7, 5.2, 5.8), "block"),
    ("Loose_Medium_EjectaBoulder", "Loose_Medium", "bedrock", "PaleEjecta", (6.2, 4.8, 5.5), "boulder"),
    ("Loose_Upright_BasaltFaultShard", "Loose_Upright", "basalt", "DarkFracture", (6.2, 9.2, 5.2), "blade"),
    ("Loose_Upright_HighlandBlade", "Loose_Upright", "bedrock", "BrokenHighland", (5.7, 9.8, 5.0), "highland_blade"),
)

CATEGORY_LIMITS = {
    "Formation_Low": (24.0, 1.25, 18),
    "Formation_Medium": (24.0, 1.20, 15),
    "Formation_Tall": (38.0, 1.15, 10),
    "Loose_Small": (9.25, 1.30, 24),
    "Loose_Medium": (10.75, 1.25, 22),
    "Loose_Upright": (14.25, 1.15, 12),
}

FOOTPRINT = (
    (-1.0, -0.48), (-0.59, -0.94), (0.17, -1.0), (0.89, -0.70),
    (1.0, 0.12), (0.66, 0.89), (-0.14, 1.0), (-0.87, 0.62),
)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    EXPORTS.mkdir(parents=True, exist_ok=True)
    contract = json.loads((MAPS / "material-contract.json").read_text(encoding="utf-8"))
    assert contract["studsPerTile"] == TILE and contract["profile"] == "rough"
    for family in ("regolith", "bedrock", "basalt"):
        for role in ("color", "normal", "roughness"):
            path = MAPS / f"{family}_{role}.png"
            assert hashlib.sha256(path.read_bytes()).hexdigest() == contract["families"][family]["maps"][role]["sha256"]
    return contract


def make_material(family):
    mat = bpy.data.materials.new(f"Chunk4_{family.title()}_RoughV3")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.0
    textures = {}
    for role in ("color", "normal", "roughness"):
        image = bpy.data.images.load(str(MAPS / f"{family}_{role}.png"), check_existing=True)
        image.name = f"{family}_{role}_rough"
        image.colorspace_settings.name = "sRGB" if role == "color" else "Non-Color"
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        node.extension = "REPEAT"
        textures[role] = node
    links.new(textures["color"].outputs["Color"], bsdf.inputs["Base Color"])
    links.new(textures["roughness"].outputs["Color"], bsdf.inputs["Roughness"])
    normal = nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 1.0
    links.new(textures["normal"].outputs["Color"], normal.inputs["Color"])
    links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def add_cleaved_mass(vertices, faces, *, x, y, hx, hy, height, yaw=0.0, shear=(0.0, 0.0), lean=(0.0, 0.0), seed=0, sharp=False, base=0.0):
    """Make a faceted, closed geological chunk with a deliberately offset crest."""
    rng = random.Random(SEED + seed)
    if sharp:
        rings = ((0.0, 0.70), (0.22, 0.94), (0.72, 0.72), (1.0, 0.32))
    else:
        rings = ((0.0, 0.75), (0.18, 1.0), (0.70, 0.90), (1.0, 0.64))
    count = len(FOOTPRINT)
    chip = seed % count
    start = len(vertices)
    c, s = math.cos(yaw), math.sin(yaw)
    outline = []
    for index, (px, py) in enumerate(FOOTPRINT):
        cut = 0.58 if index == chip else (0.76 if index == (chip + 1) % count else 1.0)
        outline.append((px * cut * rng.uniform(0.94, 1.05), py * cut * rng.uniform(0.94, 1.05)))
    for level, scale in rings:
        for index, (px, py) in enumerate(outline):
            fracture = 0.68 if index in ((chip + 4) % count, (chip + 5) % count) and level >= 0.70 else 1.0
            local_x = px * hx * scale * fracture + shear[0] * level
            local_y = py * hy * scale * fracture + shear[1] * level
            z = base + level * height + level * (lean[0] * px + lean[1] * py)
            if level >= 1.0 and index in (chip, (chip + 1) % count):
                z -= height * (0.22 if sharp else 0.31)
            vertices.append((x + local_x * c - local_y * s, y + local_x * s + local_y * c, max(0.0, z)))
    faces.append(tuple(start + i for i in range(count - 1, -1, -1)))
    for ring in range(len(rings) - 1):
        for index in range(count):
            nxt = (index + 1) % count
            faces.append((start + ring * count + index, start + ring * count + nxt,
                          start + (ring + 1) * count + nxt, start + (ring + 1) * count + index))
    last = start + (len(rings) - 1) * count
    crest = len(vertices)
    vertices.append((x + shear[0] + hx * 0.13, y + shear[1] - hy * 0.16, base + height * 1.10))
    for index in range(count):
        faces.append((last + index, last + (index + 1) % count, crest))


def raw_shape(kind):
    v, f = [], []
    def mass(x, y, hx, hy, h, yaw=0.0, sx=0.0, sy=0.0, lx=0.0, ly=0.0, seed=1, sharp=False, base=0.0):
        add_cleaved_mass(v, f, x=x, y=y, hx=hx, hy=hy, height=h, yaw=yaw,
                         shear=(sx, sy), lean=(lx, ly), seed=seed, sharp=sharp, base=base)
    if kind == "shelf":
        mass(-3.5, -0.4, 2.9, 3.3, 5.0, -0.22, -0.8, 0.1, 0.2, -0.3, 11)
        mass(0.5, 0.1, 3.0, 3.2, 7.5, 0.10, 0.7, -0.4, -0.1, 0.5, 13)
        mass(3.8, 0.6, 2.3, 2.8, 4.6, -0.28, 0.5, 0.6, 0.4, -0.1, 17)
        mass(-0.7, -2.1, 3.2, 0.9, 2.8, -0.15, 0.0, -0.2, seed=19, sharp=True)
    elif kind == "split":
        mass(-2.8, -0.7, 2.9, 3.4, 6.7, -0.24, -1.1, 0.1, seed=23)
        mass(3.0, 0.8, 2.8, 3.2, 6.0, 0.20, 1.2, -0.3, seed=29)
        mass(-0.3, -2.7, 1.6, 0.8, 3.7, 0.40, -0.2, -0.4, seed=31, sharp=True)
        mass(0.2, 2.9, 1.8, 0.8, 4.0, -0.35, 0.2, 0.1, seed=37, sharp=True)
    elif kind == "ridge":
        for args in ((-4.0, -0.6, 2.2, 3.0, 9.6, -0.18, -0.4, -0.2, 41),
                     (-0.5, 0.5, 2.5, 3.0, 14.4, 0.18, 0.5, 0.5, 43),
                     (3.7, -0.2, 2.3, 2.8, 10.8, -0.26, 1.1, -0.1, 47)):
            x, y, hx, hy, h, yaw, sx, sy, seed = args
            mass(x, y, hx, hy, h, yaw, sx, sy, seed=seed, sharp=True)
        mass(-0.7, -2.8, 3.3, 0.9, 4.7, seed=53)
    elif kind == "fault":
        mass(-2.8, -0.2, 2.3, 3.5, 15.0, -0.19, -1.5, 0.2, seed=59, sharp=True)
        mass(2.4, 0.7, 2.5, 3.0, 12.7, 0.26, 1.4, -0.3, seed=61, sharp=True)
        mass(0.0, -2.9, 2.1, 0.8, 5.5, -0.30, seed=67)
        mass(4.3, -2.3, 1.3, 0.9, 6.5, 0.10, seed=71, sharp=True)
    elif kind == "spire":
        mass(-3.8, -0.2, 2.2, 3.0, 15.5, -0.19, -1.0, -0.4, seed=73, sharp=True)
        mass(0.3, 0.7, 2.4, 3.1, 22.0, 0.23, 0.8, 0.6, seed=79, sharp=True)
        mass(4.1, -0.6, 2.0, 2.7, 17.6, -0.28, 1.1, -0.1, seed=83, sharp=True)
        mass(-0.4, -3.3, 2.7, 0.9, 7.5, seed=89)
    elif kind == "anomaly":
        # A restrained dark cleave, not emissive or magical geometry.
        mass(-2.7, -0.5, 2.3, 2.9, 17.5, -0.25, -1.1, -0.4, seed=97, sharp=True)
        mass(2.2, 0.8, 2.1, 2.8, 20.0, 0.29, 1.6, 0.1, seed=101, sharp=True)
        mass(0.3, -3.0, 2.6, 0.8, 6.0, 0.03, seed=103)
    elif kind == "chips":
        for i, (x, y, h) in enumerate(((-1.6, -0.8, 2.2), (0.2, 0.8, 3.0), (1.8, -0.5, 1.6), (-0.6, 1.5, 1.2))):
            mass(x, y, 0.9, 0.7, h, 0.25 * (i - 1), seed=107 + i * 2, sharp=True)
    elif kind == "splinters":
        for i, (x, y, h) in enumerate(((-1.7, 0.3, 2.8), (-0.3, -0.8, 3.7), (1.4, 0.7, 2.4), (1.3, -1.2, 1.5))):
            mass(x, y, 0.7, 0.8, h, -0.22 * i, 0.2 * i, 0.1, seed=127 + i * 3, sharp=True)
    elif kind == "block":
        mass(-0.4, -0.1, 2.0, 2.1, 4.9, -0.11, 0.4, 0.2, seed=139)
        mass(1.3, 1.2, 0.8, 0.7, 2.6, 0.26, seed=149, sharp=True)
        mass(-1.4, -1.4, 0.6, 0.5, 1.6, -0.20, seed=151, sharp=True)
    elif kind == "boulder":
        mass(-0.8, -0.1, 1.6, 1.9, 4.5, -0.20, -0.3, -0.1, seed=157)
        mass(1.2, 0.4, 1.5, 1.6, 3.8, 0.25, 0.4, 0.2, seed=163)
        mass(0.0, -1.4, 0.8, 0.6, 2.3, seed=167, sharp=True)
    elif kind == "blade":
        mass(-0.8, -0.2, 1.2, 1.5, 8.8, -0.25, -0.6, 0.2, seed=173, sharp=True)
        mass(1.0, 0.3, 0.9, 1.1, 6.6, 0.28, 0.7, -0.1, seed=179, sharp=True)
        mass(-0.3, -1.2, 1.1, 0.6, 2.8, seed=181)
    elif kind == "highland_blade":
        mass(-0.6, 0.1, 1.1, 1.5, 9.2, 0.21, -0.5, 0.1, seed=191, sharp=True)
        mass(1.1, -0.5, 0.9, 1.1, 7.0, -0.28, 0.7, -0.1, seed=193, sharp=True)
        mass(-1.1, -1.3, 1.0, 0.6, 3.4, seed=197)
    else:
        raise ValueError(kind)
    return v, f


def resize_to_category(vertices, dimensions):
    # Object local origin is the footprint center at ground level. Baking here
    # retains exact UV density when Studio scales model instances later.
    mins = [min(v[a] for v in vertices) for a in range(3)]
    maxs = [max(v[a] for v in vertices) for a in range(3)]
    target = (dimensions[0], dimensions[2], dimensions[1])
    return [((v[0] - (mins[0] + maxs[0]) * 0.5) * target[0] / (maxs[0] - mins[0]),
             (v[1] - (mins[1] + maxs[1]) * 0.5) * target[1] / (maxs[1] - mins[1]),
             (v[2] - mins[2]) * target[2] / (maxs[2] - mins[2])) for v in vertices]


def projected_uv(obj):
    layer = obj.data.uv_layers.new(name="WorldProjected_12StudTile")
    for poly in obj.data.polygons:
        major = max(range(3), key=lambda axis: abs(poly.normal[axis]))
        for loop in poly.loop_indices:
            point = obj.data.vertices[obj.data.loops[loop].vertex_index].co
            axes = (0, 1) if major == 2 else ((0, 2) if major == 1 else (1, 2))
            layer.data[loop].uv = (point[axes[0]] / TILE, point[axes[1]] / TILE)


def make_visual(name, dimensions, kind, material):
    vertices, faces = raw_shape(kind)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(resize_to_category(vertices, dimensions), [], faces)
    mesh.update(calc_edges=True)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(material)
    projected_uv(obj)
    return obj


def make_reference_collider(name, dimensions):
    bpy.ops.mesh.primitive_cube_add(size=1)
    obj = bpy.context.object
    obj.name = "COLLIDER_" + name
    obj.dimensions = (dimensions[0] * 0.66, dimensions[2] * 0.66, dimensions[1] * 0.72)
    obj.location.z = dimensions[1] * 0.72 * 0.5
    bpy.context.view_layer.update()
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
    obj.hide_render = True
    return obj


def stats(obj):
    points = [obj.matrix_world @ v.co for v in obj.data.vertices]
    lo = [min(p[a] for p in points) for a in range(3)]
    hi = [max(p[a] for p in points) for a in range(3)]
    return {"triangles": sum(len(p.vertices) - 2 for p in obj.data.polygons),
            "boundsMinBlender": [round(v, 6) for v in lo],
            "boundsMaxBlender": [round(v, 6) for v in hi],
            "dimensionsRoblox": [round(hi[0]-lo[0], 6), round(hi[2]-lo[2], 6), round(hi[1]-lo[1], 6)],
            "meshObjects": 1, "uvLayers": len(obj.data.uv_layers)}


def geometry_json(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv = mesh.uv_layers.active
    normals = mesh.corner_normals
    convert = lambda p: [round(p.x, 6), round(p.z, 6), round(-p.y, 6)]
    return {"name": obj.name, "basis": "Blender (x,y,z) -> Roblox (x,z,-y)",
            "units": "1 Blender unit = 1 Roblox stud", "tileStuds": TILE,
            "verticesRoblox": [convert(obj.matrix_world @ p.co) for p in mesh.vertices],
            "triangles": [{"indices": list(tri.vertices),
                           "uvBlender": [[round(uv.data[i].uv[0], 6), round(uv.data[i].uv[1], 6)] for i in tri.loops] if uv else [],
                           "normalsRoblox": [convert(normals[i].vector) for i in tri.loops]}
                          for tri in mesh.loop_triangles]}


def export_selected(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    obj.hide_set(False)
    obj.hide_render = False
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    obj.hide_render = True


def export_asset(name, category, family, profile, dimensions, kind, materials):
    visual = make_visual(name, dimensions, kind, materials[family])
    data = {"name": name, "category": category, "LunarMaterialFamily": family,
            "LunarSharedMaterial": True,
            "GeologyProfile": profile, "visual": stats(visual),
            "sourceVisualOnly": True, "runtimeColliderPolicy": "Generated by publisher" if category in ("Formation_Medium", "Formation_Tall") else "None"}
    limit, scale, tilt = CATEGORY_LIMITS[category]
    conservative_radius = scale * (math.hypot(dimensions[0] * 0.5, dimensions[2] * 0.5)
                                   + dimensions[1] * math.sin(math.radians(tilt)))
    data["conservativePlacementRadiusStuds"] = round(conservative_radius, 4)
    data["maximumPlacementFootprintRadiusStuds"] = limit
    assert conservative_radius <= limit, (name, conservative_radius, limit)
    export_selected(visual, EXPORTS / f"{name}.glb")
    data["visualGLB"] = f"exports/{name}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    visual.select_set(True)
    bpy.context.view_layer.objects.active = visual
    bpy.ops.export_scene.fbx(filepath=str(EXPORTS / f"{name}.fbx"), use_selection=True,
                             apply_unit_scale=True, axis_forward="-Z", axis_up="Y", bake_anim=False)
    data["visualFBX"] = f"exports/{name}.fbx"
    (EXPORTS / f"{name}_geometry.json").write_text(json.dumps({"visual": geometry_json(visual)}, separators=(",", ":")), encoding="utf-8")
    data["geometryJSON"] = f"exports/{name}_geometry.json"
    if category in ("Formation_Medium", "Formation_Tall"):
        collider = make_reference_collider(name, dimensions)
        data["referenceCollider"] = stats(collider)
        export_selected(collider, EXPORTS / f"{name}_COLLIDER.glb")
        data["referenceColliderGLB"] = f"exports/{name}_COLLIDER.glb"
    return visual, data


def make_preview(visuals, materials):
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.hide_render = True
    # Categories run left-to-right; material variants are two offset rows.
    for index, visual in enumerate(visuals):
        col, row = index // 2, index % 2
        duplicate = visual.copy()
        duplicate.data = visual.data.copy()
        duplicate.name = "PREVIEW_" + visual.name
        duplicate.location = (col * 21 - 52, row * 28 - 13, 0)
        duplicate.hide_render = False
        bpy.context.collection.objects.link(duplicate)
    bpy.ops.mesh.primitive_plane_add(size=200)
    ground = bpy.context.object
    ground.name = "PREVIEW_RegolithGround"
    ground.location.z = -0.07
    ground.data.materials.append(materials["regolith"])
    projected_uv(ground)
    bpy.ops.object.camera_add(location=(54, -99, 87))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((0, 0, 7)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 133
    bpy.context.scene.camera = camera
    for location, energy, size in (((-40, -45, 90), 4500, 50), ((52, 35, 70), 4200, 55)):
        bpy.ops.object.light_add(type="AREA", location=location)
        bpy.context.object.data.energy = energy
        bpy.context.object.data.size = size
    bpy.ops.object.light_add(type="SUN", location=(0, 0, 100))
    bpy.context.object.rotation_euler = (math.radians(22), math.radians(-18), math.radians(15))
    bpy.context.object.data.energy = 3.0
    bpy.context.object.data.angle = math.radians(8)
    world = bpy.data.worlds.new("NeutralWhitePreview")
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.55, 0.55, 0.55, 1)
    world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.8
    bpy.context.scene.world = world
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = 2200
    scene.render.resolution_y = 1300
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(HERE / "preview.png")
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "Chunk4RegionalGeology.blend"))
    bpy.ops.render.render(write_still=True)


def main():
    contract = reset()
    materials = {family: make_material(family) for family in ("regolith", "bedrock", "basalt")}
    visuals, entries = [], []
    for args in ASSETS:
        visual, entry = export_asset(*args, materials)
        visuals.append(visual)
        entries.append(entry)
    report = {"version": "chunk4-regional-geology", "units": "1 Blender unit = 1 Roblox stud",
              "materialContract": (MAPS / "material-contract.json").relative_to(ROOT).as_posix(),
              "materialSha256": {family: {role: contract["families"][family]["maps"][role]["sha256"]
                                               for role in ("color", "normal", "roughness")}
                                 for family in ("regolith", "bedrock", "basalt")},
              "tileStuds": TILE, "assets": entries,
              "totalVisualTriangles": sum(entry["visual"]["triangles"] for entry in entries),
              "runtimeVisualPartsPerAsset": 1}
    (HERE / "manifest.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    make_preview(visuals, materials)
    print("PASS built", len(entries), "assets; total triangles", report["totalVisualTriangles"])


if __name__ == "__main__":
    main()
