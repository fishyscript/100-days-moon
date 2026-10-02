"""Render the authored nine-model contact sheet and an Iron slope view."""

import bpy
import math
from pathlib import Path

from mathutils import Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ROUGH = ROOT / "assets/materials/lunar-terrain/bold-v3/rough-pass"


def ground_material():
    mat = bpy.data.materials.new("PreviewRegolith_RoughPass")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Metallic"].default_value = 0
    bsdf.inputs["Roughness"].default_value = 0.94
    for suffix, socket, colorspace in (
        ("color", "Base Color", "sRGB"),
        ("roughness", "Roughness", "Non-Color"),
    ):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(ROUGH / f"regolith_{suffix}.png"), check_existing=True)
        tex.image.colorspace_settings.name = colorspace
        links.new(tex.outputs["Color"], bsdf.inputs[socket])
    return mat


def aim(obj, point):
    direction = Vector(point) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def lighting():
    world = bpy.context.scene.world
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.35, 0.37, 0.40, 1)
    background.inputs["Strength"].default_value = 0.45
    for name, location, energy, size in (
        ("SoftKey", (5, -10, 18), 3100, 10),
        ("WideFill", (-13, -5, 10), 1400, 11),
        ("RearRim", (7, 11, 18), 1200, 8),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = location
        aim(obj, (10, 7, 1))


def floor(size):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, -0.09))
    obj = bpy.context.object
    obj.name = "PreviewTerrain"
    obj.data.materials.append(ground_material())
    uv = obj.data.uv_layers.active
    for loop in uv.data:
        loop.uv = (loop.uv.x * size / 12, loop.uv.y * size / 12)
    return obj


def camera(location, target, ortho):
    data = bpy.data.cameras.new("ReviewCamera")
    obj = bpy.data.objects.new("ReviewCamera", data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = location
    aim(obj, target)
    data.type = "ORTHO"
    data.ortho_scale = ortho
    bpy.context.scene.camera = obj
    return obj


def render(path, width, height, samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(path)
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.open_mainfile(filepath=str(HERE / "MoonOrganicOrePrototypeV4.blend"))
    roots = {obj.name: obj for obj in bpy.data.objects if obj.type == "EMPTY" and "_Node_" in obj.name}
    assert len(roots) == 9, len(roots)
    floor(90)
    lighting()
    camera((11, -34, 24), (11, 10, 1.5), 42)
    render(HERE / "contact_sheet.png", 1500, 1125, 18)

    for root in roots.values():
        show = root.name == "Iron_Node_Large"
        root.hide_render = not show
        for child in root.children:
            child.hide_render = not show or child.name.startswith("COLLIDER_")
    iron = roots["Iron_Node_Large"]
    iron.location = (0, 0, 0)
    iron.rotation_euler = (math.radians(11), math.radians(-4), math.radians(5))
    ground = bpy.data.objects["PreviewTerrain"]
    ground.rotation_euler = (math.radians(11), math.radians(-4), 0)
    ground.location = (0, 0, -0.10)
    bpy.context.scene.camera.location = (8, -13, 7)
    aim(bpy.context.scene.camera, (0, 0, 2.5))
    bpy.context.scene.camera.data.ortho_scale = 11
    render(HERE / "hero_iron_slope.png", 1200, 900, 28)


if __name__ == "__main__":
    main()
