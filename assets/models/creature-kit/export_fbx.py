"""Export a creature body's rest-pose part meshes as one FBX for Open Cloud (shared kit).

Run in Blender with the body's .blend open, rig at rest:
    import export_fbx; export_fbx.export("BUR_", r"<dir>\\Burrower.fbx", r"<dir>\\export-report.json")

One mesh object per rig part, names kept (Open Cloud makes one MeshPart per object),
in the rest pose and Blender axes (1 BU = 1 stud, front -Y, up +Z). The shared baked
material is exported through a temporary copy whose maps Open Cloud can read: the
glTF-style packed metallic-roughness image (G roughness, B metallic) is split into
separate metalness and roughness images, and every map is scaled to 1024 px, Roblox's
SurfaceAppearance limit. No emissive map is written (a missing emissive gave the
Repair Hammer an EmissiveMap of rbxassetid://5 that Studio could not build;
docs/assets/repair-hammer.md). The original material is restored afterwards.
"""
import hashlib
import json
import os
import tempfile

import bpy
import numpy as np

MAP_SIZE = 1024


def _image_pixels(image):
    w, h = image.size
    px = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    return px.reshape(h, w, 4)


def _new_image(name, pixels, colorspace, folder):
    h, w = pixels.shape[:2]
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(pixels.astype(np.float32).ravel())
    if (w, h) != (MAP_SIZE, MAP_SIZE):
        img.scale(MAP_SIZE, MAP_SIZE)
    img.filepath_raw = os.path.join(folder, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img


def _source_maps(material):
    """The base colour, packed metallic-roughness and normal images of a baked material."""
    nt = material.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def upstream(socket_name, kind):
        link = bsdf.inputs[socket_name].links[0]
        node = link.from_node
        while node.type != kind:
            node = node.inputs[0].links[0].from_node
        return node

    color = upstream("Base Color", "TEX_IMAGE").image
    sep = upstream("Metallic", "SEPARATE_COLOR")
    packed = sep.inputs[0].links[0].from_node.image
    channels = {bsdf.inputs["Metallic"].links[0].from_socket.name: "metal",
                bsdf.inputs["Roughness"].links[0].from_socket.name: "rough"}
    normal = upstream("Normal", "NORMAL_MAP").inputs["Color"].links[0].from_node.image
    return color, packed, channels, normal


def export_material(material, stem, folder):
    color, packed, channels, normal = _source_maps(material)
    mr = _image_pixels(packed)
    index = {"Red": 0, "Green": 1, "Blue": 2}
    gray = {}
    for socket, role in channels.items():
        c = mr[:, :, index[socket]]
        gray[role] = np.dstack([c, c, c, np.ones_like(c)])
    images = {
        "Color": _new_image(f"{stem}_Color", _image_pixels(color), "sRGB", folder),
        "Metalness": _new_image(f"{stem}_Metalness", gray["metal"], "Non-Color", folder),
        "Roughness": _new_image(f"{stem}_Roughness", gray["rough"], "Non-Color", folder),
        "Normal": _new_image(f"{stem}_Normal", _image_pixels(normal), "Non-Color", folder),
    }
    mat = bpy.data.materials.new(f"{stem}_Export")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(role):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = images[role]
        return node

    nt.links.new(tex("Color").outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex("Metalness").outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(tex("Roughness").outputs["Color"], bsdf.inputs["Roughness"])
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("Normal").outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat, images


def _sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def export(mesh_prefix, fbx_path, report_path, texture_dir=None):
    meshes = sorted((o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(mesh_prefix)),
                    key=lambda o: o.name)
    if not meshes:
        raise RuntimeError(f"no meshes start with {mesh_prefix}")
    materials = {s.material for o in meshes for s in o.material_slots if s.material}
    if len(materials) != 1 or any(len(o.material_slots) != 1 for o in meshes):
        raise RuntimeError(f"expected one shared material, found {sorted(m.name for m in materials)}")
    source = materials.pop()
    stem = os.path.splitext(os.path.basename(fbx_path))[0]
    texture_dir = texture_dir or tempfile.mkdtemp(prefix=f"{stem}-maps-")
    os.makedirs(texture_dir, exist_ok=True)
    mat, images = export_material(source, stem, texture_dir)
    bpy.context.view_layer.update()
    parts = []
    for o in meshes:
        o.data.calc_loop_triangles()
        co = np.array([o.matrix_world @ v.co for v in o.data.vertices])
        parts.append({"name": o.name, "triangles": len(o.data.loop_triangles),
                      "bounds_min": [round(float(v), 5) for v in co.min(axis=0)],
                      "bounds_max": [round(float(v), 5) for v in co.max(axis=0)]})
    try:
        for o in meshes:
            o.material_slots[0].material = mat
        if bpy.context.object and bpy.context.object.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes:
            o.hide_set(False)
            o.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.export_scene.fbx(filepath=fbx_path, use_selection=True, object_types={"MESH"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", bake_anim=False,
                                 add_leaf_bones=False, axis_forward="-Y", axis_up="Z", apply_unit_scale=False,
                                 global_scale=1.0, path_mode="COPY", embed_textures=True, use_custom_props=False)
    finally:
        for o in meshes:
            o.material_slots[0].material = source
        bpy.data.materials.remove(mat)
        for img in images.values():
            bpy.data.images.remove(img)
    lo = np.min([p["bounds_min"] for p in parts], axis=0)
    hi = np.max([p["bounds_max"] for p in parts], axis=0)
    report = {"schema": "creature-export-1", "fbx": os.path.basename(fbx_path), "fbxSha256": _sha256(fbx_path),
              "axes": "Blender: 1 BU = 1 stud, +X right, -Y front, +Z up; rest pose",
              "material": source.name, "maps": sorted(images), "mapSize": MAP_SIZE,
              "objects": len(parts), "triangles": sum(p["triangles"] for p in parts),
              "bounds_min": [round(float(v), 5) for v in lo], "bounds_max": [round(float(v), 5) for v in hi],
              "parts": parts}
    with open(report_path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    return report
