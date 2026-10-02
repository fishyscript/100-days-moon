"""Render nine Large-stage art previews against the actual rough-pass regolith maps."""

import bpy
import math
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parent
MAPS = OUT.parents[3] / "assets/materials/lunar-terrain/bold-v3/rough-pass"
RESOURCES = ("Coal", "Iron", "Silver", "Bismuth", "Gold", "Rosalight", "Veridite", "Lunacite", "Crimsonite")


def texture_material():
    mat = bpy.data.materials.new("PREVIEW_ONLY_RegolithRoughPass")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1,1,1,1)
    bsdf.inputs["Metallic"].default_value = 0
    for stem, socket, colorspace in (("color","Base Color","sRGB"),("roughness","Roughness","Non-Color")):
        image = bpy.data.images.load(str(MAPS / f"regolith_{stem}.png"), check_existing=True)
        image.colorspace_settings.name = colorspace
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        links.new(node.outputs["Color"], bsdf.inputs[socket])
    image = bpy.data.images.load(str(MAPS / "regolith_normal.png"), check_existing=True)
    image.colorspace_settings.name = "Non-Color"
    node = nodes.new("ShaderNodeTexImage")
    node.image = image
    normal = nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 1
    links.new(node.outputs["Color"], normal.inputs["Color"])
    links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def look_at(obj, point):
    direction = Vector(point) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def main():
    bpy.ops.wm.open_mainfile(filepath=str(OUT / "LunarOreChunk4_All45.blend"))
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.color = (0.34, 0.34, 0.34)
    scene.view_settings.view_transform = "AgX"
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-0.035))
    floor = bpy.context.object
    floor.name = "PREVIEW_ONLY_RegolithGround"
    floor.data.materials.append(texture_material())
    uv = floor.data.uv_layers.active
    for loop in floor.data.loops:
        p = floor.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (0.5+p.x/12,0.5+p.y/12)
    bpy.ops.object.light_add(type="AREA", location=(-5,-7,10))
    key = bpy.context.object
    key.data.energy = 2000
    key.data.shape = "DISK"
    key.data.size = 8
    look_at(key,(0,0,2.6))
    bpy.ops.object.light_add(type="AREA", location=(5,1,8))
    fill = bpy.context.object
    fill.data.energy = 680
    fill.data.size = 6
    look_at(fill,(0,0,2.6))
    bpy.ops.object.camera_add(location=(7,-12,7))
    camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 10.8
    look_at(camera,(0,0,2.8))
    scene.camera = camera
    all_roots = [obj for obj in scene.objects if obj.type == "EMPTY" and obj.name.startswith(RESOURCES)]
    roots = {obj.name:obj for obj in all_roots if obj.name.endswith("_Node_Large")}
    for resource in RESOURCES:
        for root in all_roots:
            root.hide_render = True
            for child in root.children:
                child.hide_render = True
        root = roots[f"{resource}_Node_Large"]
        root.hide_render = False
        original = root.location.copy()
        root.location = (0,0,0)
        for child in root.children:
            child.hide_render = child.name.startswith("COLLIDER_")
        scene.render.filepath = str(OUT / f"preview_{resource.lower()}_large.png")
        bpy.ops.render.render(write_still=True)
        root.location = original
        print("RENDERED", resource)


if __name__ == "__main__":
    main()
