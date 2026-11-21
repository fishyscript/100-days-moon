"""Review sheet for the intro's falling shuttle wreck (Blender, EEVEE).

Run in Blender with intro-shuttle-wreck.blend open, after build_wreck.py:
    exec(open(r"<repo>/assets/models/intro-shuttle-wreck/render_wreck.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/intro-shuttle-wreck/render_wreck.py"})

Writes review-sheet.png next to this script, four tiles: (1) the torn end, three-quarter;
(2) the engines, three-quarter; (3) side view with the attachment points (Trail red, EngineLeft
and EngineRight blue) and a 5-stud bar; (4) night, with an orange light at the torn edge, as the
stand-in fireball's light would be. Everything it adds is removed afterwards.
"""
import json
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
REPORT = os.path.join(HERE, "wreck-report.json")
OUT = os.path.join(HERE, "review-sheet.png")
TMP = os.path.join(bpy.app.tempdir or HERE, "wreck-review")
TW, TH = 800, 520


def run():
    with open(REPORT, encoding="utf-8") as fh:
        report = json.load(fh)
    sc = bpy.context.scene
    made_objects, made_data, made_mats = [], [], []

    def mat(name, colour, emission=0.0):
        m = bpy.data.materials.new("REVIEW_" + name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*colour, 1)
        if emission:
            b.inputs["Emission Color"].default_value = (*colour, 1)
            b.inputs["Emission Strength"].default_value = emission
        made_mats.append(m)
        return m

    def mesh_obj(name, bm, matrix, material):
        me = bpy.data.meshes.new("REVIEW_" + name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("REVIEW_" + name, me)
        o.matrix_world = matrix
        me.materials.append(material)
        sc.collection.objects.link(o)
        made_objects.append(o)
        made_data.append(me)
        return o

    markers = []
    for name, p in report["attachments"].items():
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=0.09)
        colour = (1, 0.15, 0.1) if name == "Trail" else (0.2, 0.45, 1)
        markers.append(mesh_obj("M" + name, bm, Matrix.Translation(p["blender"]), mat("M" + name, colour, 3.0)))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((0.05, 5.0, 0.05)), verts=bm.verts)
    bar = mesh_obj("Bar", bm, Matrix.Translation((0, 0, -1.0)), mat("Bar", (1, 0.85, 0.1), 2.0))
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.render.resolution_x, sc.render.resolution_y = TW, TH
    sc.render.image_settings.file_format = "PNG"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("REVIEW_World")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"].inputs[0]
    saved_bg = tuple(bg.default_value)
    sun_d = bpy.data.lights.new("REVIEW_Sun", "SUN")
    sun = bpy.data.objects.new("REVIEW_Sun", sun_d)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.8, 0.2, -0.7)
    glow_d = bpy.data.lights.new("REVIEW_Glow", "POINT")
    glow_d.color = (1.0, 0.59, 0.27)
    glow = bpy.data.objects.new("REVIEW_Glow", glow_d)
    glow.location = Vector(report["attachments"]["Trail"]["blender"])
    sc.collection.objects.link(glow)
    cam_d = bpy.data.cameras.new("REVIEW_Cam")
    cam_d.clip_start = 0.01
    cam = bpy.data.objects.new("REVIEW_Cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    # (camera, look, lens, ortho, sun energy, glow energy, background, show markers)
    views = [
        ((-5.5, -7.5, 3.5), (0, -0.3, 0), 45, None, 3.5, 0.0, (0.25, 0.27, 0.3), False),
        ((5.5, 7.5, 3.5), (0, 0.3, 0), 45, None, 3.5, 0.0, (0.25, 0.27, 0.3), False),
        ((14, 0, 0.3), (0, 0, -0.2), 50, 6.6, 3.0, 0.0, (0.25, 0.27, 0.3), True),
        ((-7, -9, 4), (0, -0.5, 0), 50, None, 0.15, 60.0, (0.01, 0.012, 0.02), False),
    ]
    paths = []
    os.makedirs(TMP, exist_ok=True)
    try:
        for i, (pos, look, lens, ortho, sun_e, glow_e, back, show) in enumerate(views):
            for o in markers + [bar]:
                o.hide_render = not show
            sun_d.energy = sun_e
            glow_d.energy = glow_e
            bg.default_value = (*back, 1)
            cam_d.type = "ORTHO" if ortho else "PERSP"
            if ortho:
                cam_d.ortho_scale = ortho
            cam_d.lens = lens
            cam.location = Vector(pos)
            cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(TMP, f"view{i}.png")
            bpy.ops.render.render(write_still=True)
            paths.append(sc.render.filepath)
    finally:
        bg.default_value = saved_bg
        for o in made_objects + [sun, glow, cam]:
            bpy.data.objects.remove(o, do_unlink=True)
        for me in made_data:
            bpy.data.meshes.remove(me)
        for m in made_mats:
            bpy.data.materials.remove(m)
        bpy.data.lights.remove(sun_d)
        bpy.data.lights.remove(glow_d)
        bpy.data.cameras.remove(cam_d)
    tiles = []
    for p in paths:
        im = bpy.data.images.load(p)
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(TH, TW, 4))
        bpy.data.images.remove(im)
    out = np.zeros((2 * TH, 2 * TW, 4), dtype=np.float32)
    for i, t in enumerate(tiles):
        r, c = divmod(i, 2)
        out[(1 - r) * TH:(2 - r) * TH, c * TW:(c + 1) * TW] = t
    img = bpy.data.images.new("REVIEW_Sheet", 2 * TW, 2 * TH)
    img.pixels = out.ravel()
    img.scale(TW * 3 // 2, TH * 3 // 2)
    img.filepath_raw = OUT
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("sheet", OUT)


if __name__ == "__main__":
    run()
