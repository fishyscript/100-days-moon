"""Author all nine resource families and five mining forms as Blender-native meshes.

Run: blender -b -t 4 --python-exit-code 1 --python build_chunk4_ores.py
No Roblox place or accepted V1-V3 asset is modified by this builder.
"""

import bpy
import bmesh
import hashlib
import json
import math
import random
import sys
from pathlib import Path

from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from geometry_chunk4 import (
    faceted_solid,
    finish_mesh,
    join_group,
    front_coverage,
    resource_recipe,
)


OUT = Path(__file__).resolve().parent
WORKTREE = OUT.parents[3]
MAPS = WORKTREE / "assets/materials/lunar-terrain/bold-v3/rough-pass"
BASELINE = WORKTREE / ".superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk4-evidence/studio-asset-baseline.json"
RESOURCES = ("Coal", "Iron", "Silver", "Bismuth", "Gold", "Rosalight", "Veridite", "Lunacite", "Crimsonite")
STAGES = ("Large", "Medium", "Small", "Fragment", "Chunk")
PALETTE = {
    "Coal": (0.135, 0.147, 0.158),
    "Iron": (0.44, 0.235, 0.15),
    "Silver": (0.40, 0.46, 0.49),
    "Bismuth": (0.47, 0.36, 0.52),
    "Gold": (0.60, 0.43, 0.18),
    "Rosalight": (0.61, 0.34, 0.43),
    "Veridite": (0.27, 0.52, 0.39),
    "Lunacite": (0.34, 0.59, 0.69),
    "Crimsonite": (0.52, 0.20, 0.24),
}


def required_image(name, colorspace):
    path = MAPS / name
    assert path.is_file(), f"Missing frozen rough-pass map: {path}"
    image = bpy.data.images.load(str(path), check_existing=True)
    image.colorspace_settings.name = colorspace
    return image


def material(name, color_image, normal_image, roughness_image):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (1, 1, 1, 1)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Metallic"].default_value = 0
    bsdf.inputs["Roughness"].default_value = 0.91
    bsdf.inputs["Emission Strength"].default_value = 0
    c = nodes.new("ShaderNodeTexImage")
    c.name = "ColorMap"
    c.image = color_image
    links.new(c.outputs["Color"], bsdf.inputs["Base Color"])
    r = nodes.new("ShaderNodeTexImage")
    r.name = "RoughnessMap"
    r.image = roughness_image
    links.new(r.outputs["Color"], bsdf.inputs["Roughness"])
    n = nodes.new("ShaderNodeTexImage")
    n.name = "NormalMap"
    n.image = normal_image
    converter = nodes.new("ShaderNodeNormalMap")
    converter.inputs["Strength"].default_value = 1
    links.new(n.outputs["Color"], converter.inputs["Color"])
    links.new(converter.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def mineral_image(resource, seed):
    path = OUT / f"{resource.lower()}_mineral_color.png"
    rng = random.Random(seed)
    rgb = PALETTE[resource]
    size = 256
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        for x in range(size):
            u, v = x / size, y / size
            cleavage = math.sin(28 * (u * 0.72 + v * 0.28) + 0.7 * math.sin(19 * v))
            chips = math.sin(53 * u + 31 * v) * math.sin(29 * v - 17 * u)
            grit = rng.uniform(-0.03, 0.03)
            shade = 0.89 + 0.115 * max(0, cleavage) + 0.045 * chips + grit
            if resource == "Iron":
                # Gunmetal fractured center, rusty ochre edges; no glowing orange.
                center = abs(u - (0.46 + 0.12 * math.sin(v * 8)))
                rust = min(0.92, max(0.12, center * 2.5 + 0.1 * chips))
                color = tuple((0.22, 0.23, 0.24)[i] * (1-rust) + rgb[i] * rust for i in range(3))
            elif resource == "Coal":
                band = 0.10 * max(0, cleavage)
                color = tuple(min(0.25, c + band * (0.75 if i == 0 else 0.85)) for i, c in enumerate(rgb))
            else:
                color = rgb
            k = (y * size + x) * 4
            for channel in range(3):
                pixels[k + channel] = min(1, max(0, color[channel] * shade))
            pixels[k + 3] = 1
    image = bpy.data.images.new(f"{resource}_MineralColor", width=size, height=size, alpha=True)
    image.pixels[:] = pixels
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)
    image = bpy.data.images.load(str(path), check_existing=True)
    image.colorspace_settings.name = "sRGB"
    return image


def load_baseline():
    records = json.loads(BASELINE.read_text())["resources"]
    sizes = {}
    for record in records:
        sizes[record["name"]] = tuple(float(v) for v in record["colliderSize"])
    expected = {f"{resource}_Node_{stage}" for resource in RESOURCES for stage in STAGES[:3]}
    expected |= {f"{resource}_{stage}" for resource in RESOURCES for stage in STAGES[3:]}
    assert set(sizes) == expected, f"Studio inventory mismatch: missing={expected-set(sizes)}, extra={set(sizes)-expected}"
    return sizes


def template_name(resource, stage):
    return f"{resource}_Node_{stage}" if stage in STAGES[:3] else f"{resource}_{stage}"


def pickup_recipe(stage):
    if stage == "Fragment":
        host = [("SharpHost", [(-2.5,0),(-2.35,1.45),(-1.34,3.55),(0.22,3.90),(2.18,2.57),(2.53,0)], -1.10, 1.77)]
        mineral = [("SplitFace", [(-1.45,0.62),(-1.19,2.60),(-0.18,3.42),(1.22,2.57),(1.80,0.90),(0.18,0.34)], -1.52, 0.62)]
    else:
        host = [("ChippedHost", [(-2.75,0),(-2.58,1.80),(-1.35,3.45),(0.38,3.70),(2.42,2.53),(2.78,0)], -1.17, 1.84)]
        mineral = [("BrokenFace", [(-1.42,0.53),(-1.08,2.38),(0.09,3.29),(1.54,2.79),(2.05,0.92),(0.44,0.25)], -1.57, 0.64)]
    return host, mineral


def project_uv(obj):
    mesh = obj.data
    mesh.update()
    uv = mesh.uv_layers.active or mesh.uv_layers.new(name="WorldProjected12Studs")
    for polygon in mesh.polygons:
        n = polygon.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop_index in polygon.loop_indices:
            p = mesh.vertices[mesh.loops[loop_index].vertex_index].co
            if ax >= ay and ax >= az:
                u, v = p.y, p.z
            elif ay >= ax and ay >= az:
                u, v = p.x, p.z
            else:
                u, v = p.x, p.y
            uv.data[loop_index].uv = (0.5 + u / 12, 0.5 + v / 12)
        polygon.use_smooth = False


def make_visuals(resource, stage, host_mat, mineral_mat, collider_size):
    if stage in STAGES[:3]:
        _, host_recipe, mineral_recipe = resource_recipe(resource)
    else:
        host_recipe, mineral_recipe = pickup_recipe(stage)
    host_objs = [faceted_solid(f"HOST_{name}", outline, front, back, 100+i*17, host_mat)
                 for i, (name, outline, front, back) in enumerate(host_recipe)]
    mineral_objs = [faceted_solid(f"MINERAL_{resource}_{name}", outline, front, back, 600+i*23, mineral_mat)
                    for i, (name, outline, front, back) in enumerate(mineral_recipe)]
    host_objs = [finish_mesh(obj) for obj in host_objs]
    mineral_objs = [finish_mesh(obj) for obj in mineral_objs]
    if len(host_objs) == 1:
        host = host_objs[0]
        host.name = f"HOST_{resource}_{stage}_Bedrock"
    else:
        host = join_group(host_objs, f"HOST_{resource}_{stage}_Bedrock")
    if len(mineral_objs) == 1:
        mineral = mineral_objs[0]
        mineral.name = f"MINERAL_{resource}_{stage}_ExposedFace"
    else:
        mineral = join_group(mineral_objs, f"MINERAL_{resource}_{stage}_ExposedFace")
    objects = (host, mineral)
    all_coords = [v.co.copy() for obj in objects for v in obj.data.vertices]
    minimum = Vector(tuple(min(v[i] for v in all_coords) for i in range(3)))
    maximum = Vector(tuple(max(v[i] for v in all_coords) for i in range(3)))
    center = (minimum + maximum) * 0.5
    width, height, depth = collider_size  # Roblox XYZ -> Blender XZY
    if stage == "Large":
        factors = (0.94, 0.93, 0.92)
    elif stage == "Medium":
        factors = (0.92, 0.90, 0.88)
    elif stage == "Small":
        factors = (0.83 if resource in RESOURCES[:5] else 0.90, 0.89, 0.90)
    elif stage == "Fragment":
        factors = (0.86, 0.84, 0.88)
    else:
        factors = (0.90, 0.87, 0.86)
    scale = Vector((width * factors[0] / (maximum.x-minimum.x),
                    depth * factors[1] / (maximum.y-minimum.y),
                    height * factors[2] / (maximum.z-minimum.z)))
    for obj in objects:
        for vertex in obj.data.vertices:
            p = vertex.co
            vertex.co = ((p.x-center.x)*scale.x, (p.y-center.y)*scale.y, (p.z-minimum.z)*scale.z)
        obj.data.update()
        project_uv(obj)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bad_edges = sum(not edge.is_manifold for edge in bm.edges)
        bm.free()
        assert bad_edges == 0, f"Nonmanifold {resource}/{stage}/{obj.name}: {bad_edges}"
    coords = [v.co for obj in objects for v in obj.data.vertices]
    bounds = [[min(v[i] for v in coords), max(v[i] for v in coords)] for i in range(3)]
    assert bounds[0][0] >= -width/2-1e-5 and bounds[0][1] <= width/2+1e-5
    assert bounds[1][0] >= -depth/2-1e-5 and bounds[1][1] <= depth/2+1e-5
    assert bounds[2][0] >= -1e-5 and bounds[2][1] <= height+1e-5
    coverage = front_coverage(host, mineral, (bounds[0][0],bounds[0][1],0,bounds[2][1]), 112, 84)
    assert coverage["outwardMineralFraction"] >= 0.99, (resource, stage, coverage)
    return objects, bounds, coverage


def make_collider(resource, stage, size):
    width, height, depth = size
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, height/2))
    obj = bpy.context.object
    obj.name = f"COLLIDER_{resource}_{stage}"
    obj.dimensions = (width, depth, height)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish_mesh(obj)
    obj.hide_render = True
    return obj


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def scene_root(resource, stage, objects):
    root = bpy.data.objects.new(template_name(resource, stage), None)
    bpy.context.scene.collection.objects.link(root)
    for obj in objects:
        obj.parent = root
    return root


def select_hierarchy(root):
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for child in root.children:
        child.select_set(True)
    bpy.context.view_layer.objects.active = root


def export_model(root, path):
    # Each single-template GLB has its source pivot at (0,0,0).
    saved = root.location.copy()
    root.location = (0, 0, 0)
    bpy.context.view_layer.update()
    select_hierarchy(root)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True)
    root.location = saved
    bpy.context.view_layer.update()


def export_combined(roots):
    bpy.ops.object.select_all(action="DESELECT")
    for root in roots:
        root.select_set(True)
        for child in root.children:
            child.select_set(True)
    bpy.context.view_layer.objects.active = roots[0]
    bpy.ops.export_scene.gltf(filepath=str(OUT / "LunarOreChunk4_All45.glb"), export_format="GLB", use_selection=True, export_yup=True)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.engine = "BLENDER_EEVEE_NEXT"
    sizes = load_baseline()
    contract = json.loads((MAPS / "material-contract.json").read_text())
    assert contract["studsPerTile"] == 12 and contract["revision"] == "bold-v3-rough-pass"
    for family in ("regolith", "bedrock", "basalt"):
        for channel in ("color", "normal", "roughness"):
            info = contract["families"][family]["maps"][channel]
            assert sha(MAPS / info["file"]) == info["sha256"], info["file"]
    bedrock_normal = required_image("bedrock_normal.png", "Non-Color")
    bedrock_rough = required_image("bedrock_roughness.png", "Non-Color")
    host_mat = material("HOST_Bedrock_RoughPass_12Studs", required_image("bedrock_color.png", "sRGB"), bedrock_normal, bedrock_rough)
    mineral_mats = {r: material(f"MINERAL_{r}_Matte", mineral_image(r, 401+index*43), bedrock_normal, bedrock_rough)
                    for index,r in enumerate(RESOURCES)}
    roots = []
    entries = []
    for row, resource in enumerate(RESOURCES):
        for col, stage in enumerate(STAGES):
            name = template_name(resource, stage)
            size = sizes[name]
            visuals, bounds, coverage = make_visuals(resource, stage, host_mat, mineral_mats[resource], size)
            collider = make_collider(resource, stage, size)
            root = scene_root(resource, stage, (*visuals, collider))
            # Scene is an editable gallery; per-template exports reset each pivot to origin.
            root.location = (col * 12, row * 11, 0)
            roots.append(root)
            entries.append({
                "resource": resource, "stage": stage, "templateName": name,
                "category": "Metals" if resource in RESOURCES[:5] else "Crystals",
                "studioColliderXYZ": [round(v,6) for v in size],
                "visualBoundsBlenderXYZ": [[round(v,5) for v in axis] for axis in bounds],
                "visualMeshes": [visuals[0].name, visuals[1].name],
                "colliderMesh": collider.name,
                "triangleCountVisual": sum(triangles(obj) for obj in visuals),
                "triangleCountCollider": triangles(collider),
                "frontCoverage": coverage,
                "galleryOffsetBlenderXYZ": [col*12,row*11,0],
            })
            print("BUILT", name, "visualTris", entries[-1]["triangleCountVisual"], "coverage", coverage["mineralFraction"])
            export_model(root, OUT / f"{name}.glb")
    export_combined(roots)
    bpy.ops.file.pack_all()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "LunarOreChunk4_All45.blend"))
    files = {path.name: sha(path) for path in sorted(OUT.glob("*.glb"))}
    report = {
        "revision": "chunk4-bold-angular-rough-pass",
        "studioPlaceId": 114300851838412,
        "groundBlenderZ": 0,
        "units": "one Blender unit equals one Roblox stud",
        "sharedHost": "bedrock rough-pass color/normal/roughness at 12 studs per UV tile",
        "mineralNormalRoughness": "same bedrock rough-pass normal/roughness; resource-specific matte color maps",
        "meshTintRGB": [255,255,255], "metallicFactor": 0, "emission": 0,
        "names": {"RosaliteGameplayId": "Rosalight authored folder and mesh/template prefix"},
        "templates": entries,
        "filesSha256": files,
    }
    (OUT / "manifest.json").write_text(json.dumps(report, indent=2) + "\n")
    print("DONE", len(entries), "templates", "combinedSHA", files["LunarOreChunk4_All45.glb"])


if __name__ == "__main__":
    main()
