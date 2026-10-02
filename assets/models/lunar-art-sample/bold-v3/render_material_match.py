"""Render the actual V3 meshes against terrain using the same PBR maps and scale."""

import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parent
ASSETS = OUT.parents[2]
MAPS = ASSETS / "materials/lunar-terrain/bold-v3"
GEO = ASSETS / "models/lunar-geology/bold-v3/exports"
ORE = ASSETS / "models/lunar-ores/bold-v3"
TILE = json.loads((MAPS / "material-contract.json").read_text(encoding="utf-8"))["studsPerTile"]


def material(family):
    result = bpy.data.materials.new("Terrain_" + family)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
    shader.inputs["Metallic"].default_value = 0
    for kind in ("color", "normal", "roughness"):
        node = result.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(MAPS / f"{family}_{kind}.png"), check_existing=True)
        node.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        if kind == "normal":
            convert = result.node_tree.nodes.new("ShaderNodeNormalMap")
            convert.inputs["Strength"].default_value = 1
            result.node_tree.links.new(node.outputs["Color"], convert.inputs["Color"])
            result.node_tree.links.new(convert.outputs["Normal"], shader.inputs["Normal"])
        else:
            result.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color" if kind == "color" else "Roughness"])
    return result


def ground_height(x, y):
    rise = max(0, y - 5) * 0.12
    return rise + math.sin(x * 0.20) * math.sin(y * 0.18) * 0.15


def ground():
    vertices, faces, assignments = [], [], []
    nx, ny, step = 121, 105, 0.75
    for j in range(ny):
        for i in range(nx):
            x, y = (i - 60) * step, (j - 42) * step
            vertices.append((x, y, ground_height(x, y) - 0.04))
    for j in range(ny - 1):
        for i in range(nx - 1):
            a = j * nx + i
            faces.append((a, a + 1, a + 1 + nx, a + nx))
            x, y, _ = vertices[a]
            exposed = y > 5 and x < 9
            assignments.append(1 if exposed else 2 if x > 11 and y > 6 else 0)
    mesh = bpy.data.meshes.new("PreviewTerrain_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("PreviewTerrain_12StudSharedMaps", mesh)
    bpy.context.collection.objects.link(obj)
    for family in ("regolith", "bedrock", "basalt"):
        mesh.materials.append(material(family))
    uv = mesh.uv_layers.new(name="12StudTerrainUV")
    for polygon, index in zip(mesh.polygons, assignments):
        polygon.material_index = index
        polygon.use_smooth = True
        for loop in polygon.loop_indices:
            vertex = mesh.vertices[mesh.loops[loop].vertex_index].co
            uv.data[loop].uv = (vertex.x / TILE, vertex.y / TILE)


def place(path, x, y, rotation=0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    loaded = list(set(bpy.data.objects) - before)
    holder = bpy.data.objects.new("Preview_" + path.stem, None)
    bpy.context.collection.objects.link(holder)
    for obj in loaded:
        if obj.type == "MESH":
            world = obj.matrix_world.copy()
            obj.parent = holder
            obj.matrix_world = world
            obj.hide_render = obj.name.startswith("COLLIDER_")
    for obj in loaded:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    holder.location = (x, y, ground_height(x, y))
    holder.rotation_euler.z = math.radians(rotation)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ground()
    for kind, x in (("Coal", -8), ("Iron", 0), ("Lunacite", 8)):
        place(ORE / f"Ore_{kind}_BoldV3_Large.glb", x, 0)
    for name, x, y, angle in (("fractured_slab", -12, 9, -15), ("broad_boulder", -2, 10, 25),
                               ("low_rim_shelf", 7.5, 11, 10), ("rubble_cluster", -13, -5, 0)):
        place(GEO / f"{name}.glb", x, y, angle)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 1800
    scene.render.resolution_y = 1100
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.world = bpy.data.worlds.new("PreviewSpace")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.3, 0.32, 0.36, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(28), math.radians(-32), math.radians(-25)))
    bpy.context.object.data.energy = 1.5
    bpy.context.object.data.angle = math.radians(6)
    for position, energy, size in (((-12, -15, 22), 2500, 13), ((12, 2, 18), 1300, 16)):
        bpy.ops.object.light_add(type="AREA", location=position)
        lamp = bpy.context.object
        lamp.data.energy, lamp.data.size = energy, size
        lamp.rotation_euler = (Vector((0, 2, 1)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add(location=(3, -32, 22))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((-1, 3.2, 1.3)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 36
    scene.camera = camera
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "V3MaterialMatchPreview.blend"))
    scene.render.filepath = str(OUT / "terrain-material-match.png")
    bpy.ops.render.render(write_still=True)
    print("Rendered actual V3 geometry with shared rock/Terrain maps, neutral factors, 12-stud density")


if __name__ == "__main__":
    build()
