"""Review sheet for the repaired Lava Tube: beauty and gameplay overlays (Blender, EEVEE).

Run in Blender with lava-tube.blend open, after build_tube.py and
tools/model-install/build_tube_install_spec.py:
    exec(open(r"<repo>/assets/models/lava-tube/render_tube.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/lava-tube/render_tube.py"})

Writes review-sheet.png next to this script, nine tiles:
(1) the mouth from outside with a 5-stud figure on the porch; (2) inside from the run, looking
at the chamber, with stand-ins for the six Small ore rocks (their measured colliders), the cache
and a 5-stud figure, the vent glowing cyan as it will in game; (3) inside from the chamber,
looking out; (4) top view, shell hidden and roofs culled, with the colliders (white wire),
sockets (Entrance green, Loot yellow, Ore orange, AirPocket cyan), the rocks and the cache's
keep-out box, inside the 26 x 64 footprint (mouth on the left); (5)-(9) cross-sections looking in from the mouth,
with the colliders: the chamber (z 15), the run (z -6), the mouth arch (z -19), the flare (z 7) and the rounded
back corners (z 27). Everything it adds is
removed afterwards and the materials are restored.
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
SPEC = os.path.join(REPO, "tools", "model-install", "lava-tube-install-spec.json")
OUT = os.path.join(HERE, "review-sheet.png")
TMP = os.path.join(bpy.app.tempdir or HERE, "tube-review")
TW, TH = 800, 520
M = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox <-> Blender, its own inverse
SOCKET_COLOURS = {"Entrance": (0.2, 0.85, 0.3), "Loot": (1, 0.85, 0.1), "Ore": (1, 0.5, 0.1), "AirPocket": (0.3, 0.95, 1)}
ROCKS = {"Ore_01": (4.91, 4.24), "Ore_02": (4.91, 4.24), "Ore_03": (4.91, 4.24),
         "Ore_04": (5.69, 3.91), "Ore_05": (5.69, 3.91), "Ore_06": (5.69, 3.91)}


def to_blender(p):
    return Vector((-p[0], p[2], p[1]))


def roblox_matrix(cf):
    r = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
    m = (M @ r @ M).to_4x4()
    m.translation = to_blender(cf[:3])
    return m


class Stage:
    def __init__(self):
        self.objects, self.materials, self.meshes = [], [], []
        self.coll = bpy.data.collections.new("REVIEW_Overlay")
        bpy.context.scene.collection.children.link(self.coll)

    def mat(self, name, colour, emission=0.0, alpha=1.0):
        m = bpy.data.materials.new("REVIEW_" + name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*colour, 1)
        b.inputs["Roughness"].default_value = 0.8
        if emission:
            b.inputs["Emission Color"].default_value = (*colour, 1)
            b.inputs["Emission Strength"].default_value = emission
        if alpha < 1:
            b.inputs["Alpha"].default_value = alpha
            m.surface_render_method = "BLENDED"
        self.materials.append(m)
        return m

    def obj(self, name, bm, matrix, mat, wire=None):
        me = bpy.data.meshes.new("REVIEW_" + name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("REVIEW_" + name, me)
        o.matrix_world = matrix
        me.materials.append(mat)
        if wire:
            mod = o.modifiers.new("wire", "WIREFRAME")
            mod.thickness = wire
            mod.use_replace = True
        self.coll.objects.link(o)
        self.objects.append(o)
        self.meshes.append(me)
        return o

    def box(self, name, size, matrix, mat, wire=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        return self.obj(name, bm, matrix, mat, wire)

    def sphere(self, name, radius, location, mat):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=radius)
        return self.obj(name, bm, Matrix.Translation(location), mat)

    def figure(self, name, location, mat):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.9, radius2=0.9, depth=5.0)
        return self.obj(name, bm, Matrix.Translation(location + Vector((0, 0, 2.5))), mat)

    def cleanup(self):
        for o in self.objects:
            bpy.data.objects.remove(o, do_unlink=True)
        for me in self.meshes:
            if me.users == 0:
                bpy.data.meshes.remove(me)
        for m in self.materials:
            bpy.data.materials.remove(m)
        bpy.data.collections.remove(self.coll)


def rocks_and_cache(stage, spec, solid):
    gp = {s["name"]: s["position"] for s in spec["sockets"]["GameplaySockets"]}
    rock = stage.mat("Rock", (0.55, 0.42, 0.3)) if solid else stage.mat("RockWire", (1, 0.5, 0.1), 1.5)
    for name, (sx, sz) in ROCKS.items():
        p = gp[name]
        stage.box(name, (sx, sz, 2.6), Matrix.Translation(to_blender([p[0], 1 + 1.3, p[2]])), rock,
                  wire=None if solid else 0.07)
    loot = spec["sockets"]["LootSpawns"][0]
    lp = loot["position"]
    cache = stage.mat("Cache", (1, 0.85, 0.1), 1.0 if not solid else 0.3)
    # Loot_01 faces +X (Roblox); the 4.4 x 3.8 box and the 4 studs in front of it
    stage.box("CacheBox", (3.8, 4.4, 2.6), Matrix.Translation(to_blender([lp[0], 1 + 1.3, lp[2]])), cache,
              wire=None if solid else 0.07)
    if not solid:
        stage.box("CacheClear", (4.0, 4.4, 0.1), Matrix.Translation(to_blender([lp[0] + 1.9 + 2.0, 1.05, lp[2]])), cache,
                  wire=0.05)


def overlays(stage, spec):
    wire = stage.mat("Collider", (0.95, 0.95, 0.95), 0.8)
    for c in spec["colliders"]:
        size = c["size"]
        stage.box(c["name"], (size[0], size[2], size[1]), roblox_matrix(c["cframe"]), wire, wire=0.07)  # Roblox (X, Y, Z) is Blender-local (x, z, y)
    for items in spec["sockets"].values():
        for s in items:
            kind = next((k for k in SOCKET_COLOURS if s["name"].startswith(k)), None)
            if kind:
                stage.sphere("S" + s["name"], 0.5, to_blender(s["position"]), stage.mat("S" + s["name"], SOCKET_COLOURS[kind], 3.0))
    edge = stage.mat("Footprint", (0.8, 0.8, 0.75), 0.5)
    for name, size, loc in (("FpN", (26.4, 0.2, 0.05), (0, 32, 0.02)), ("FpS", (26.4, 0.2, 0.05), (0, -32, 0.02)),
                            ("FpE", (0.2, 64.4, 0.05), (13, 0, 0.02)), ("FpW", (0.2, 64.4, 0.05), (-13, 0, 0.02))):
        stage.box(name, size, Matrix.Translation(loc), edge)


def run():
    with open(SPEC, encoding="utf-8") as fh:
        spec = json.load(fh)
    shell, lining, vent = (bpy.data.objects[n] for n in ("LT_Shell", "LT_Lining", "LT_VentGlow"))
    sc = bpy.context.scene
    saved = {"vent": vent.material_slots[0].material,
             "cull": {m.name: m.use_backface_culling for o in (shell, lining) for m in o.data.materials}}
    for o in (shell, lining):
        for m in o.data.materials:
            m.use_backface_culling = True
    stage = None
    glow = bpy.data.materials.new("REVIEW_Vent")
    glow.use_nodes = True
    b = glow.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.36, 0.95, 0.98, 1)
    b.inputs["Emission Color"].default_value = (0.36, 0.95, 0.98, 1)
    b.inputs["Emission Strength"].default_value = 6.0
    vent.material_slots[0].material = glow
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.render.resolution_x, sc.render.resolution_y = TW, TH
    sc.render.image_settings.file_format = "PNG"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("REVIEW_World")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.08, 0.085, 0.1, 1)
    sun_d = bpy.data.lights.new("REVIEW_Sun", "SUN")
    sun_d.energy = 3.0
    sun = bpy.data.objects.new("REVIEW_Sun", sun_d)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.8, 0.15, -0.5)
    lamp_d = bpy.data.lights.new("REVIEW_Lamp", "POINT")
    lamp_d.energy = 3000
    lamp_d.shadow_soft_size = 2.0
    lamp = bpy.data.objects.new("REVIEW_Lamp", lamp_d)
    sc.collection.objects.link(lamp)
    cam_d = bpy.data.cameras.new("REVIEW_Cam")
    cam_d.clip_end = 1000
    cam = bpy.data.objects.new("REVIEW_Cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    # (camera, look at, lens, ortho scale, clip start, hide shell, lamp on, content)
    views = [
        ((-26, -62, 15), (0, -22, 5), 32, None, 0.1, False, False, "outside"),
        ((-1.5, -10, 4.5), (0, 20, 3.5), 18, None, 0.1, False, True, "inside"),
        ((2.5, 25, 4.5), (0, -20, 4.0), 18, None, 0.1, False, True, "inside"),
        ((0, 0, 90), (0, 0, 0), 50, 70, 0.1, True, False, "overlay-top"),
        ((0, -60, 7), (0, 15, 7), 50, 30, 75.0, False, False, "overlay"),
        ((0, -60, 7), (0, -6, 7), 50, 30, 54.0, False, False, "overlay"),
        ((0, -60, 7), (0, -19, 7), 50, 30, 41.0, False, False, "overlay"),
        ((0, -60, 7), (0, 7, 7), 50, 30, 67.0, False, False, "overlay"),
        ((0, -60, 7), (0, 27, 7), 50, 30, 87.0, False, False, "overlay"),
    ]
    paths = []
    os.makedirs(TMP, exist_ok=True)
    try:
        for i, (pos, look, lens, ortho, clip, hide_shell, lamp_on, content) in enumerate(views):
            if stage is not None:
                stage.cleanup()
            stage = Stage()
            ground = stage.mat("Ground", (0.3, 0.3, 0.31))
            stage.box("Ground", (90, 120, 0.2), Matrix.Translation((0, 0, -0.11)), ground)
            if content == "outside":
                stage.figure("Figure", to_blender([4, 0, -27]), stage.mat("Figure", (0.35, 0.55, 0.85)))
            elif content == "inside":
                rocks_and_cache(stage, spec, solid=True)
                stage.figure("Figure", to_blender([-1.5, 1, 4]), stage.mat("Figure", (0.35, 0.55, 0.85)))
            else:  # "overlay" and "overlay-top"
                overlays(stage, spec)
                rocks_and_cache(stage, spec, solid=False)
            shell.hide_render = hide_shell
            lamp_d.energy = 3000 if lamp_on else 0
            cam_d.type = "ORTHO" if ortho else "PERSP"
            if ortho:
                cam_d.ortho_scale = ortho
            cam_d.lens = lens
            cam_d.clip_start = clip
            cam.location = Vector(pos)
            lamp.location = Vector(pos) + Vector((0, 0, 2))
            if content == "overlay-top":  # straight down, +Y to the right: the tube along the image
                cam.rotation_euler = (0.0, 0.0, math.pi / 2)
            else:
                cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(TMP, f"view{i}.png")
            bpy.ops.render.render(write_still=True)
            paths.append(sc.render.filepath)
    finally:
        if stage is not None:
            stage.cleanup()
        shell.hide_render = False
        vent.material_slots[0].material = saved["vent"]
        bpy.data.materials.remove(glow)
        for o in (shell, lining):
            for m in o.data.materials:
                m.use_backface_culling = saved["cull"][m.name]
        for o, d in ((cam, cam_d), (sun, sun_d), (lamp, lamp_d)):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.cameras.remove(cam_d)
        bpy.data.lights.remove(sun_d)
        bpy.data.lights.remove(lamp_d)
    tiles = []
    for p in paths:
        im = bpy.data.images.load(p)
        tiles.append(np.array(im.pixels[:], dtype=np.float32).reshape(TH, TW, 4))
        bpy.data.images.remove(im)
    cols, rows = 3, (len(tiles) + 2) // 3
    out = np.zeros((rows * TH, cols * TW, 4), dtype=np.float32)
    for i, t in enumerate(tiles):
        r, c = divmod(i, cols)
        out[(rows - 1 - r) * TH:(rows - r) * TH, c * TW:(c + 1) * TW] = t
    img = bpy.data.images.new("REVIEW_Sheet", cols * TW, rows * TH)
    img.pixels = out.ravel()
    img.scale(cols * TW // 2 * 3 // 2, rows * TH // 2 * 3 // 2)
    img.filepath_raw = OUT
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("sheet", OUT)


if __name__ == "__main__":
    run()
