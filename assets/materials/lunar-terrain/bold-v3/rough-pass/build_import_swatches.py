"""Blender: package only three material carriers; leave accepted game meshes intact."""

import hashlib
import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parent
FAMILIES = ("regolith", "bedrock", "basalt")


def material(family, maps, prefix):
    result = bpy.data.materials.new(prefix + family)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
    shader.inputs["Metallic"].default_value = 0
    shader.inputs["Roughness"].default_value = 1
    for kind in ("color", "normal", "roughness"):
        node = result.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(maps / f"{family}_{kind}.png"), check_existing=True)
        node.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        if kind == "normal":
            convert = result.node_tree.nodes.new("ShaderNodeNormalMap")
            convert.inputs["Strength"].default_value = 1
            result.node_tree.links.new(node.outputs["Color"], convert.inputs["Color"])
            result.node_tree.links.new(convert.outputs["Normal"], shader.inputs["Normal"])
        else:
            result.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color" if kind == "color" else "Roughness"])
    return result


def swatch(family, index, y, maps, prefix):
    bpy.ops.mesh.primitive_plane_add(size=4, location=((index - 1) * 4.7, y, 0))
    obj = bpy.context.object
    obj.name = prefix + family
    obj.data.materials.append(material(family, maps, prefix))
    for loop in obj.data.uv_layers.active.data:
        loop.uv *= 4 / 12
    return obj


def label(text, x, y):
    bpy.ops.object.text_add(location=(x, y, 0.02))
    obj = bpy.context.object
    obj.data.body = text
    obj.data.size = 0.24
    obj.data.align_x = "CENTER"
    mat = bpy.data.materials.get("Labels") or bpy.data.materials.new("Labels")
    mat.diffuse_color = (0.8, 0.84, 0.88, 1)
    obj.data.materials.append(mat)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    carriers = [swatch(family, index, 0, OUT, "MoonRoughV3_") for index, family in enumerate(FAMILIES)]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in carriers:
        obj.select_set(True)
    bundle = OUT / "MoonTerrainRoughV3_MaterialsOnly.glb"
    bpy.ops.export_scene.gltf(filepath=str(bundle), export_format="GLB", use_selection=True,
                              export_yup=True, export_materials="EXPORT", export_image_format="AUTO")
    for index, family in enumerate(FAMILIES):
        carriers[index].location.y = -2.6
        swatch(family, index, 2.6, OUT.parent, "Original_")
        label(family.upper() + " / ORIGINAL", (index - 1) * 4.7, 4.85)
        label(family.upper() + " / ROUGH PASS", (index - 1) * 4.7, -0.35)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 1000
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.world = bpy.data.worlds.new("NeutralPreview")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.25, 0.27, 0.30, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(58), math.radians(-18), math.radians(-20)))
    bpy.context.object.data.energy = 2
    bpy.context.object.data.angle = math.radians(5)
    bpy.ops.object.camera_add(location=(0, -9, 14))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((0, 0, 0)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 15
    scene.camera = camera
    scene.render.filepath = str(OUT / "material-comparison.png")
    bpy.ops.render.render(write_still=True)
    (OUT / "import-manifest.json").write_text(json.dumps({
        "revision": "bold-v3-rough-pass", "bundle": bundle.name,
        "sha256": hashlib.sha256(bundle.read_bytes()).hexdigest(),
        "purpose": "Three disposable material carriers; no replacement game meshes.",
        "creatorGroupId": 751477154, "studsPerTile": 12,
        "families": list(FAMILIES), "studioImported": False,
        "preview": "Blender comparison, identical neutral lighting, original above and rough below; not Studio proof."
    }, indent=2) + "\n", encoding="utf-8")
    print("PASS: exported three material carriers and rendered unchanged-scale comparison")


if __name__ == "__main__":
    build()
