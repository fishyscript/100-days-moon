"""Review sheet for the Nest Core (Blender, EEVEE).

Run in Blender with nest-core.blend open, after build_core.py and
tools/model-install/build_nest_install_spec.py (for the mound's Core socket):
    exec(open(r"<repo>/assets/models/nest-core/render_core.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/nest-core/render_core.py"})

Writes review-sheet.png next to this script: (1) the core three-quarter, the crystal glowing in
#FF2A34 as Neon will show it in Roblox; (2) the crystal with its generated texture instead, for
comparison; (3) the core seated in the Alien Nest mound's cup at the Core socket (the mound is
appended from alien-nest.blend for the render); (4) side view with a 5-stud figure (the
placeholder mound's 4-stud Core ball is drawn inside the orb but hidden by it). Everything added is removed.
"""
import json
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
NEST_BLEND = os.path.join(os.path.dirname(HERE), "alien-nest", "alien-nest.blend")
NEST_SPEC = os.path.join(REPO, "tools", "model-install", "alien-nest-install-spec.json")
OUT = os.path.join(HERE, "review-sheet.png")
TMP = os.path.join(bpy.app.tempdir or HERE, "core-review")
GLOW = (1.0, 0.0232, 0.0343)  # #FF2A34 in linear


def run():
    with open(NEST_SPEC, encoding="utf-8") as fh:
        nest = json.load(fh)
    core_y = next(s for s in nest["sockets"]["GameplaySockets"] if s["name"] == "Core")["position"][1]
    sc = bpy.context.scene
    head, cage = bpy.data.objects["NC_Head"], bpy.data.objects["NC_Cage"]
    added_objects, added_data = [], []

    glow = bpy.data.materials.new("REVIEW_Glow")
    glow.use_nodes = True
    bsdf = glow.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*GLOW, 1)
    bsdf.inputs["Emission Color"].default_value = (*GLOW, 1)
    bsdf.inputs["Emission Strength"].default_value = 1.4
    added_data.append(glow)
    original = head.material_slots[0].material

    def obj(name, bm, matrix, colour, wire=None, emission=0.0):
        me = bpy.data.meshes.new("REVIEW_" + name)
        bm.to_mesh(me)
        bm.free()
        mat = bpy.data.materials.new("REVIEW_" + name)
        mat.use_nodes = True
        b = mat.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*colour, 1)
        if emission:
            b.inputs["Emission Color"].default_value = (*colour, 1)
            b.inputs["Emission Strength"].default_value = emission
        me.materials.append(mat)
        o = bpy.data.objects.new("REVIEW_" + name, me)
        o.matrix_world = matrix
        if wire:
            mod = o.modifiers.new("wire", "WIREFRAME")
            mod.thickness = wire
            mod.use_replace = True
        sc.collection.objects.link(o)
        added_objects.append(o)
        added_data.extend([me, mat])
        return o

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((60, 60, 0.2)), verts=bm.verts)
    ground = obj("Ground", bm, Matrix.Translation((0, 0, -4.3)), (0.3, 0.3, 0.31))

    ld = bpy.data.lights.new("REVIEW_Sun", "SUN")
    ld.energy = 3.0
    sun = bpy.data.objects.new("REVIEW_Sun", ld)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.15, 0.6)
    pl = bpy.data.lights.new("REVIEW_CoreLight", "POINT")
    pl.energy = 400
    pl.color = GLOW
    lamp = bpy.data.objects.new("REVIEW_CoreLight", pl)
    sc.collection.objects.link(lamp)
    cd = bpy.data.cameras.new("REVIEW_Cam")
    cd.clip_end = 1000
    cam = bpy.data.objects.new("REVIEW_Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    added_objects += [sun, lamp, cam]
    added_data += [ld, pl, cd]

    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 960, 720
    sc.render.image_settings.file_format = "PNG"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("REVIEW_World")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.08, 0.085, 0.1, 1)
    os.makedirs(TMP, exist_ok=True)
    view_was = sc.view_settings.view_transform
    sc.view_settings.view_transform = "Standard"  # closer to how Roblox shows a Neon colour
    paths = []
    mound = None
    try:
        def shoot(i, pos, look, lens=50):
            cam.location = Vector(pos)
            cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
            cd.lens = lens
            sc.render.filepath = os.path.join(TMP, f"view{i}.png")
            bpy.ops.render.render(write_still=True)
            paths.append(sc.render.filepath)

        head.material_slots[0].material = glow
        lamp.location = (0, 0, 0)
        ground.location.z = -4.3
        shoot(0, (9, -11, 4), (0, 0, -0.8))
        head.material_slots[0].material = original
        shoot(1, (9, -11, 4), (0, 0, -0.8))
        head.material_slots[0].material = glow

        # in the mound's cup: append the mound, move the core to the Core socket
        with bpy.data.libraries.load(NEST_BLEND, link=False) as (src, dst):
            dst.objects = ["AN_Mound"]
        mound = dst.objects[0]
        sc.collection.objects.link(mound)
        ground.location.z = -0.11
        for o in (head, cage):
            o.location = (0, 0, core_y)
        lamp.location = (0, 0, core_y)
        shoot(2, (22, -30, 16), (0, -1, 5), 40)
        bpy.data.objects.remove(mound, do_unlink=True)
        mound = None
        for o in (head, cage):
            o.location = (0, 0, 0)
        lamp.location = (0, 0, 0)

        # side view: 5-stud figure on the ground at the core's base, the 4-stud ball inside the orb
        ground.location.z = -4.3
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.9, radius2=0.9, depth=5.0)
        figure = obj("Figure", bm, Matrix.Translation((5.5, 0, -4.2 + 2.5)), (0.35, 0.55, 0.85))
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=2.0)
        ball = obj("Ball4", bm, Matrix.Identity(4), (1, 1, 1), wire=0.04, emission=2.0)
        head.hide_render = False
        head.material_slots[0].material = original
        head.data.materials[0] = original
        shoot(3, (0, -16, 0.2), (2.2, 0, -0.8), 50)
    finally:
        sc.view_settings.view_transform = view_was
        head.material_slots[0].material = original
        for o in (head, cage):
            o.location = (0, 0, 0)
        if mound is not None:
            bpy.data.objects.remove(mound, do_unlink=True)
        for o in added_objects:
            bpy.data.objects.remove(o, do_unlink=True)
        # the review meshes, materials, lights and camera, and what the appended mound brought along
        bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)

    tiles = []
    for p in paths:
        im = bpy.data.images.load(p)
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4))
        bpy.data.images.remove(im)
    h, w = tiles[0].shape[:2]
    out = np.zeros((2 * h, 2 * w, 4), dtype=np.float32)
    for i, t in enumerate(tiles):
        row, col = divmod(i, 2)
        out[(1 - row) * h:(2 - row) * h, col * w:(col + 1) * w] = t
    img = bpy.data.images.new("REVIEW_Sheet", 2 * w, 2 * h)
    img.pixels = out.ravel()
    img.filepath_raw = OUT
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("sheet", OUT, "core socket y", core_y)


if __name__ == "__main__":
    run()
