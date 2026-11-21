"""Review sheet for a Nest Core damage stage, next to stage 1 (Blender, EEVEE).

Run in Blender with nest-core-stage<N>.blend open, after build_core_stage.py, STAGE set:
    exec(open(r"<repo>/assets/models/nest-core/render_core_stage.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/nest-core/render_core_stage.py", "STAGE": 3})

Writes review-sheet-stage<N>.png: (1) the damaged core as Roblox will show it (the shell
textured, the human's choice, so the glow fades with damage; the heart, if any, dim Neon) (was: shell Neon
#FF2A34, heart a dimmer Neon red, cage textured); (2) with the generated textures, for
comparison; (3) stage 1 (left, appended from nest-core.blend) and the damaged core (right) on
the same ground line, to show they line up; (4) a close-up of the damage.
"""
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
STAGE1_BLEND = os.path.join(HERE, "nest-core.blend")
STAGE = int(globals().get("STAGE", 3))
OUT = os.path.join(HERE, f"review-sheet-stage{STAGE}.png")
TMP = os.path.join(bpy.app.tempdir or HERE, "core-damaged-review")
GLOW = (1.0, 0.0232, 0.0343)  # #FF2A34 linear
HEART = (0.25, 0.006, 0.012)  # #8A1520 linear, the dim heart


def emissive(name, colour, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Emission Color"].default_value = (*colour, 1)
    b.inputs["Emission Strength"].default_value = strength
    return m


def run():
    sc = bpy.context.scene
    head, cage = bpy.data.objects[f"N{STAGE}_Head"], bpy.data.objects[f"N{STAGE}_Cage"]
    heart = bpy.data.objects.get(f"N{STAGE}_Heart") or head  # stage 2 may have no heart
    original = head.material_slots[0].material
    glow, dim = emissive("REVIEW_Glow", GLOW, 1.4), emissive("REVIEW_Heart", HEART, 1.0)
    added = []
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((60, 60, 0.2)), verts=bm.verts)
    me = bpy.data.meshes.new("REVIEW_Ground")
    bm.to_mesh(me)
    bm.free()
    ground = bpy.data.objects.new("REVIEW_Ground", me)
    ground.location.z = -4.3
    sc.collection.objects.link(ground)
    ld = bpy.data.lights.new("REVIEW_Sun", "SUN")
    ld.energy = 3.0
    sun = bpy.data.objects.new("REVIEW_Sun", ld)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.15, 0.6)
    cd = bpy.data.cameras.new("REVIEW_Cam")
    cam = bpy.data.objects.new("REVIEW_Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    added += [ground, sun, cam]
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 960, 720
    sc.render.image_settings.file_format = "PNG"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("REVIEW_World")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.08, 0.085, 0.1, 1)
    view_was = sc.view_settings.view_transform
    sc.view_settings.view_transform = "Standard"
    os.makedirs(TMP, exist_ok=True)
    paths = []

    def shoot(i, pos, look, lens=50):
        cam.location = Vector(pos)
        cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.lens = lens
        sc.render.filepath = os.path.join(TMP, f"view{i}.png")
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)

    def roblox_look(on):
        # the human's choice: a damage stage's shell keeps its texture; only the heart glows (dim)
        head.material_slots[0].material = original
        if heart is not head:
            heart.material_slots[0].material = dim if on else original

    stage1 = []
    try:
        roblox_look(True)
        shoot(0, (9, -11, 4), (0, 0, -0.8))
        roblox_look(False)
        shoot(1, (9, -11, 4), (0, 0, -0.8))
        with bpy.data.libraries.load(STAGE1_BLEND, link=False) as (src, dst):
            dst.objects = ["NC_Head", "NC_Cage"]
        stage1 = list(dst.objects)
        for o in stage1:
            sc.collection.objects.link(o)
            o.location.x = 3.4  # Blender +X is the viewer's left from -Y; stage 1 on the left
        for o in (head, heart, cage):
            o.location.x = -3.4
        stage1[0].material_slots[0].material = glow
        roblox_look(True)
        shoot(2, (0, -20, 0.5), (0, 0, -0.9), 45)
        for o in stage1:
            bpy.data.objects.remove(o, do_unlink=True)
        stage1 = []
        for o in (head, heart, cage):
            o.location.x = 0
        roblox_look(False)
        if STAGE == 2:  # stage 2's damage is the crack texture: show the whole core textured too
            shoot(3, (9, -11, 4), (0, 0, -0.8))
        else:
            shoot(3, (3.2, -5.2, 2.6), (0.4, -0.6, 0.6), 55)
    finally:
        sc.view_settings.view_transform = view_was
        roblox_look(False)
        for o in (head, heart, cage):
            o.location = (0, 0, 0)
        for o in stage1 + added:
            bpy.data.objects.remove(o, do_unlink=True)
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
    print("sheet", OUT, sorted(o.name for o in bpy.data.objects))


if __name__ == "__main__":
    run()
