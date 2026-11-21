"""Render a short preview video of the Burrower's Crawl clip over a moving ground.

Run in Blender with burrower.blend open, after author_crawl.py has baked BUR_Crawl:
    exec(open(r"<repo>/assets/models/burrower/render_crawl_preview.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/burrower/render_crawl_preview.py",
          "OUT": r"<frames dir>"})
or headless with `--python` and `-- <frames dir>`.

The clip is in place, so a checker ground slides back at the walk speed (10
studs/s): a planted foot or claw should stay on its square. Writes
preview-crawl.mp4 next to this script: three-quarter and side views in real
time, then both at half speed. Removes its camera, ground and light afterwards.
"""
import os
import shutil
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
_argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = globals().get("OUT") or (_argv[0] if _argv else os.path.join(HERE, "preview"))
FRAMES = os.path.join(OUT, "crawl-frames")
VIDEO = os.path.join(HERE, "preview-crawl.mp4")
FPS = 60
SPEED = 10.0
LOOPS = 3
VIEWS = {  # name: (camera position, look-at, lens)
    "three-quarter": ((10.5, -9.0, 4.2), (0, -0.6, 0.7), 35),
    "side": ((13.0, -0.4, 1.4), (0, -0.4, 0.8), 40),
}


def stage():
    sc = bpy.context.scene
    made = []
    bpy.ops.mesh.primitive_plane_add(size=90, location=(0, 0, 0))
    ground = bpy.context.object
    ground.name = "PREVIEW_Ground"
    mat = bpy.data.materials.new("PREVIEW_Checker")
    mat.use_nodes = True
    nt = mat.node_tree
    coord = nt.nodes.new("ShaderNodeTexCoord")
    check = nt.nodes.new("ShaderNodeTexChecker")
    check.inputs["Scale"].default_value = 45.0  # 2-stud squares on the 90-stud plane's UVs
    check.inputs["Color1"].default_value = (0.36, 0.36, 0.37, 1)
    check.inputs["Color2"].default_value = (0.22, 0.22, 0.23, 1)
    nt.links.new(coord.outputs["UV"], check.inputs["Vector"])
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(check.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    ground.data.materials.append(mat)
    made.append(ground)

    cd = bpy.data.cameras.new("PREVIEW_Cam")
    cam = bpy.data.objects.new("PREVIEW_Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    made.append(cam)

    ld = bpy.data.lights.new("PREVIEW_Sun", "SUN")
    ld.energy = 3.5
    ld.angle = 0.1
    sun = bpy.data.objects.new("PREVIEW_Sun", ld)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.15, 0.9)
    made.append(sun)

    world_was = sc.world
    sc.world = bpy.data.worlds.new("PREVIEW_World")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.05, 0.055, 0.065, 1)
    bg.inputs[1].default_value = 1.2

    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 960, 540, 100
    sc.render.image_settings.file_format = "PNG"
    return made, world_was, ground, cam


def use_crawl():
    act = bpy.data.actions["BUR_Crawl"]
    for o in bpy.data.objects:
        if o.name.startswith("RIG_") and "joint" in o:
            ad = o.animation_data_create()
            ad.action = act
            if ad.action_slot is None:
                match = [s for s in act.slots if s.name_display == o.name]
                if match:
                    ad.action_slot = match[0]
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    return f0, f1 - f0  # loop length in frames (the last sample repeats the first)


def render_views(ground, cam):
    shutil.rmtree(FRAMES, ignore_errors=True)  # frames and the assembled sequence from a previous run
    os.makedirs(FRAMES)
    sc = bpy.context.scene
    f0, loop = use_crawl()
    shots = {}
    for view, (pos, look, lens) in VIEWS.items():
        cam.location = Vector(pos)
        cam.rotation_euler = (Vector(look) - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        shots[view] = []
        for i in range(loop * LOOPS):
            sc.frame_set(f0 + i % loop)
            ground.location.y = SPEED * i / FPS
            path = os.path.join(FRAMES, f"{view}-{i:03d}.png")
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
            shots[view].append(path)
        print(f"rendered {view}: {len(shots[view])} frames", flush=True)
    return shots, loop


def assemble(shots, loop):
    """Real time, then half speed (each frame twice, two loops)."""
    seq_dir = os.path.join(FRAMES, "seq")
    os.makedirs(seq_dir, exist_ok=True)
    order, labels = [], []
    for view in VIEWS:
        labels.append((len(order), f"Crawl, 10 studs/s: {view}, real time"))
        order += shots[view]
    for view in VIEWS:
        labels.append((len(order), f"{view}, half speed"))
        for p in shots[view][: loop * 2]:
            order += [p, p]
    for i, p in enumerate(order):
        shutil.copyfile(p, os.path.join(seq_dir, f"s{i:04d}.png"))
    n = len(order)
    vs = bpy.data.scenes.new("PREVIEW_Video")
    vs.render.resolution_x, vs.render.resolution_y, vs.render.resolution_percentage = 960, 540, 100
    vs.render.fps = FPS
    vs.frame_start, vs.frame_end = 1, n
    ed = vs.sequence_editor_create()
    strips = ed.strips if hasattr(ed, "strips") else ed.sequences
    files = sorted(os.listdir(seq_dir))
    img = strips.new_image("frames", os.path.join(seq_dir, files[0]), 1, 1)
    for f in files[1:]:
        img.elements.append(f)
    ends = [s for s, _ in labels[1:]] + [n]
    for (start, name), end in zip(labels, ends):
        try:
            txt = strips.new_effect(name[:60], "TEXT", 2, start + 1, length=end - start)
        except TypeError:
            txt = strips.new_effect(name[:60], "TEXT", 2, start + 1, frame_end=end + 1)
        txt.text = name
        txt.font_size = 30
        txt.location = (0.04, 0.92)
        txt.anchor_x = "LEFT"
        txt.use_shadow = True
    s = vs.render.image_settings
    if hasattr(s, "media_type"):
        s.media_type = "VIDEO"
    s.file_format = "FFMPEG"
    vs.render.ffmpeg.format = "MPEG4"
    vs.render.ffmpeg.codec = "H264"
    vs.render.ffmpeg.constant_rate_factor = "HIGH"
    vs.render.filepath = VIDEO
    bpy.ops.render.render(animation=True, scene=vs.name)
    bpy.data.scenes.remove(vs)
    return n


def cleanup(made, world_was):
    sc = bpy.context.scene
    for o in made:
        data = o.data
        bpy.data.objects.remove(o)
        if data is not None and data.users == 0:
            for coll in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights):
                if data.name in coll and coll[data.name] == data:
                    coll.remove(data)
                    break
    mat = bpy.data.materials.get("PREVIEW_Checker")
    if mat and mat.users == 0:
        bpy.data.materials.remove(mat)
    w = sc.world
    sc.world = world_was
    if w and w.name.startswith("PREVIEW_") and w.users == 0:
        bpy.data.worlds.remove(w)
    for o in bpy.data.objects:
        if o.name.startswith("RIG_") and o.animation_data:
            o.animation_data.action = None
            o.rotation_euler = (0, 0, 0)
            if "rest_location" in o:
                o.location = o["rest_location"]


def main():
    made, world_was, ground, cam = stage()
    try:
        shots, loop = render_views(ground, cam)
        n = assemble(shots, loop)
        print(f"video {VIDEO} ({n} frames at {FPS} fps)", flush=True)
    finally:
        cleanup(made, world_was)


if __name__ == "__main__":
    main()
