"""Review sheet for the Alien Nest mound: beauty and gameplay overlays (Blender, EEVEE).

Run in Blender with alien-nest.blend open, after build_nest.py and
tools/model-install/build_nest_install_spec.py:
    exec(open(r"<repo>/assets/models/alien-nest/render_nest.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/alien-nest/render_nest.py"})

Writes review-sheet.png next to this script: (1) three-quarter beauty with a 5-stud figure at
the foot of the ramp, (2) the same view with the colliders (white wire), sockets (Core red,
Guard blue, Drop orange, Loot yellow, Entrance green; cones show the facing), the authored
Nest Core's orb and the ring of its cage's base (red wire, from core-report.json) and the supply
cache's box and front clearance (yellow wire), (3) top view with the 30 x 30 footprint, (4) side view from +X showing the ramp
profile. Everything it adds is removed afterwards.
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
SPEC = os.path.join(REPO, "tools", "model-install", "alien-nest-install-spec.json")
CORE_REPORT = os.path.join(REPO, "assets", "models", "nest-core", "core-report.json")
OUT = os.path.join(HERE, "review-sheet.png")
TMP = os.path.join(bpy.app.tempdir or HERE, "nest-review")
M = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox <-> Blender, its own inverse
SOCKET_COLOURS = {"Core": (1, 0.1, 0.12), "Guard": (0.2, 0.45, 1), "Drop": (1, 0.55, 0.1),
                  "Loot": (1, 0.85, 0.1), "Entrance": (0.2, 0.85, 0.3)}


def to_blender(position):
    return Vector((-position[0], position[2], position[1]))


def roblox_matrix(cf):
    r = Matrix(((cf[3], cf[4], cf[5]), (cf[6], cf[7], cf[8]), (cf[9], cf[10], cf[11])))
    rb = M @ r @ M
    m = rb.to_4x4()
    m.translation = to_blender(cf[:3])
    return m


def material(name, colour, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*colour, 1)
    bsdf.inputs["Roughness"].default_value = 0.8
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*colour, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


class Stage:
    def __init__(self):
        self.objects, self.materials, self.meshes = [], [], []
        self.coll = bpy.data.collections.new("REVIEW_Overlay")
        bpy.context.scene.collection.children.link(self.coll)

    def mat(self, name, colour, emission=0.0):
        m = material("REVIEW_" + name, colour, emission)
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

    def cylinder_x(self, name, length, diameter, matrix, mat, wire=None, segments=32):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=diameter / 2, radius2=diameter / 2,
                              depth=length)
        bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "Y"))  # axis Z -> X
        return self.obj(name, bm, matrix, mat, wire)

    def sphere(self, name, radius, location, mat, wire=None):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=radius)
        return self.obj(name, bm, Matrix.Translation(location), mat, wire)

    def cone(self, name, location, yaw_roblox, mat):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.45, radius2=0.0, depth=1.2)
        # point along Roblox -Z (CFrame forward) turned by yaw, converted to Blender
        bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 2, 3, "X"))  # +Z -> -Y
        yaw = math.radians(yaw_roblox)
        fwd_r = Vector((-math.sin(yaw), 0, -math.cos(yaw)))
        fwd_b = Vector((-fwd_r.x, fwd_r.z, fwd_r.y))
        rot = Vector((0, -1, 0)).rotation_difference(fwd_b).to_matrix().to_4x4()
        return self.obj(name, bm, Matrix.Translation(location + fwd_b * 0.9) @ rot, mat)

    def cleanup(self):
        for o in self.objects:
            bpy.data.objects.remove(o, do_unlink=True)
        for me in self.meshes:
            if me.users == 0:
                bpy.data.meshes.remove(me)
        for m in self.materials:
            bpy.data.materials.remove(m)
        bpy.data.collections.remove(self.coll)


def build_overlays(stage, spec, overlay):
    ground_mat = stage.mat("Ground", (0.30, 0.30, 0.31))
    stage.box("Ground", (70, 70, 0.2), Matrix.Translation((0, 0, -0.11)), ground_mat)
    edge = stage.mat("Footprint", (0.75, 0.75, 0.7))
    for name, size, loc in (("FpN", (30.4, 0.2, 0.05), (0, 15, 0.01)), ("FpS", (30.4, 0.2, 0.05), (0, -15, 0.01)),
                            ("FpE", (0.2, 30.4, 0.05), (15, 0, 0.01)), ("FpW", (0.2, 30.4, 0.05), (-15, 0, 0.01))):
        stage.box(name, size, Matrix.Translation(loc), edge)
    figure = stage.mat("Figure", (0.35, 0.55, 0.85))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.9, radius2=0.9, depth=5.0)
    stage.obj("Figure", bm, Matrix.Translation(to_blender([3.2, 2.5, -12.5])), figure)
    if not overlay:
        return []
    wire = stage.mat("Collider", (0.95, 0.95, 0.95), 0.6)
    for c in spec["colliders"]:
        m = roblox_matrix(c["cframe"])
        if c["shape"] == "Cylinder":
            stage.cylinder_x(c["name"], c["size"][0], c["size"][1], m, wire, wire=0.06)
        else:
            size = c["size"]  # Roblox local (X, Y, Z) is Blender-local (x, z, y)
            stage.box(c["name"], (size[0], size[2], size[1]), m, wire, wire=0.06)
    shown = []
    for folder, items in spec["sockets"].items():
        for s in items:
            kind = next((k for k in SOCKET_COLOURS if s["name"].startswith(k)), None)
            if kind is None:
                continue
            mat = stage.mat("Socket" + s["name"], SOCKET_COLOURS[kind], 2.0)
            loc = to_blender(s["position"])
            if kind == "Core":
                with open(CORE_REPORT, encoding="utf-8") as fh:
                    core = json.load(fh)
                stage.sphere("CoreOrb", core["orbDiameter"] / 2, loc, mat, wire=0.05)
                base = loc - Vector((0, 0, core["baseBelowPivot"]))
                stage.cylinder_x("CoreCageBase", 0.6, 2 * core["baseRadius"],
                                 Matrix.Translation(base + Vector((0, 0, 0.3))) @ Matrix.Rotation(1.5707963, 4, "Y"),
                                 mat, wire=0.05)
            stage.sphere("S" + s["name"], 0.45, loc, mat)
            if kind in ("Loot", "Entrance"):
                stage.cone("C" + s["name"], loc, s["yawDegrees"], mat)
            shown.append(s["name"])
    loot = spec["sockets"]["LootSpawns"][0]
    cache = stage.mat("Cache", (1, 0.85, 0.1), 1.0)
    lp = loot["position"]
    stage.box("CacheBox", (6.0, 4.5, 3.0), Matrix.Translation(to_blender([lp[0], 1.5, lp[2]])), cache, wire=0.06)
    stage.box("CacheClear", (6.0, 4.0, 0.1), Matrix.Translation(to_blender([lp[0], 0.05, lp[2] - 4.25])), cache, wire=0.05)
    return shown


def render(views):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 960, 720
    sc.render.image_settings.file_format = "PNG"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("REVIEW_World")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.08, 0.085, 0.1, 1)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    ld = bpy.data.lights.new("REVIEW_Sun", "SUN")
    ld.energy = 3.5
    ld.angle = 0.15
    sun = bpy.data.objects.new("REVIEW_Sun", ld)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.15, 0.6)
    cd = bpy.data.cameras.new("REVIEW_Cam")
    cd.clip_end = 1000
    cam = bpy.data.objects.new("REVIEW_Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    paths = []
    os.makedirs(TMP, exist_ok=True)
    for i, (setup, pos, look, lens, ortho) in enumerate(views):
        setup()
        cd.type = "ORTHO" if ortho else "PERSP"
        if ortho:
            cd.ortho_scale = ortho
        cd.lens = lens
        cam.location = Vector(pos)
        cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(TMP, f"view{i}.png")
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.cameras.remove(cd)
    bpy.data.objects.remove(sun, do_unlink=True)
    bpy.data.lights.remove(ld)
    return paths


def sheet(paths):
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


def run():
    with open(SPEC, encoding="utf-8") as fh:
        spec = json.load(fh)
    state = {"stage": None}

    def stage_for(overlay):
        def setup():
            if state["stage"] is not None:
                state["stage"].cleanup()
            state["stage"] = Stage()
            build_overlays(state["stage"], spec, overlay)
        return setup

    views = [
        (stage_for(False), (19, -26, 13), (0, -1.5, 2.5), 40, None),
        (stage_for(True), (19, -26, 13), (0, -1.5, 2.5), 40, None),
        (stage_for(True), (0, -0.01, 60), (0, 0, 0), 50, 38),
        (stage_for(True), (40, -3, 3.5), (0, -3, 3.0), 50, 34),
    ]
    try:
        paths = render(views)
        sheet(paths)
    finally:
        if state["stage"] is not None:
            state["stage"].cleanup()
    print("sheet", OUT)


if __name__ == "__main__":
    run()
