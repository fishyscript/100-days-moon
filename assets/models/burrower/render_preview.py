"""Bake the Burrower's clips and render one preview video of an encounter.

Headless (no MCP needed):
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup ^
        assets\\models\\burrower\\burrower.blend --python assets\\models\\burrower\\render_preview.py -- <out_dir> [--save]

Bakes every clip with author_anims.py, renders the sequence below with EEVEE
into <out_dir>/frames, assembles <out_dir>/burrower-preview.mp4 with a label
per clip, removes the preview camera, ground and light, and with --save
writes burrower.blend back with the baked actions.
"""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(HERE, "preview")
SAVE = "--save" in argv
FRAMES = os.path.join(OUT, "frames")
FPS = 30

# (clip, repeats); HOLD repeats the last frame. Mirrors the spec's encounter:
# buried, ground bulges, erupts, dazed for 3 s, then digs away; a death after.
SEQUENCE = [("BuriedIdle", 1), ("Bulge", 1), ("Erupt", 1), ("ExposedIdle", 2), ("Bite", 1),
            ("ExposedIdle", 1), ("DigAway", 1), ("HOLD", 12), ("ExposedIdle", 1), ("Death", 1), ("HOLD", 20)]
LOOPS = {"BuriedIdle", "ExposedIdle"}


def bake():
    ns = {"__name__": "lib"}
    exec(open(os.path.join(HERE, "author_anims.py"), encoding="utf-8").read(), ns)
    ns["run"]()
    return ns


def preview_stage():
    sc = bpy.context.scene
    made = []
    cd = bpy.data.cameras.new("PREVIEW_Cam")
    cd.lens = 32
    cam = bpy.data.objects.new("PREVIEW_Cam", cd)
    sc.collection.objects.link(cam)
    cam.location = Vector((15.5, -12.0, 5.0))
    cam.rotation_euler = (Vector((0, -0.8, 1.0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    made.append(cam)

    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=36, fill_type="NGON", location=(0, 0, 0))
    ground = bpy.context.object
    ground.name = "PREVIEW_Ground"
    mat = bpy.data.materials.new("PREVIEW_Regolith")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.32, 0.32, 0.33, 1)
    bsdf.inputs["Roughness"].default_value = 0.95
    ground.data.materials.append(mat)
    made.append(ground)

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
    sc.render.fps = FPS
    sc.render.image_settings.file_format = "PNG"
    return made, world_was


def render_frames(ns):
    os.makedirs(FRAMES, exist_ok=True)
    for f in os.listdir(FRAMES):
        os.remove(os.path.join(FRAMES, f))
    sc = bpy.context.scene
    n = 0
    labels = []

    def shot():
        nonlocal n
        sc.render.filepath = os.path.join(FRAMES, f"f{n:04d}.png")
        bpy.ops.render.render(write_still=True)
        n += 1

    for name, rep in SEQUENCE:
        if name == "HOLD":
            for _ in range(rep):
                shot()
            continue
        ns["use"](name)
        act = bpy.data.actions[f"BUR_{name}"]
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        labels.append((n, name))
        for _ in range(rep):
            for f in range(f0, f1 + (0 if name in LOOPS else 1)):
                sc.frame_set(f)
                shot()
        print(f"rendered {name} -> {n} frames", flush=True)
    return n, labels


def assemble(n, labels):
    vs = bpy.data.scenes.new("PREVIEW_Video")
    vs.render.resolution_x, vs.render.resolution_y, vs.render.resolution_percentage = 960, 540, 100
    vs.render.fps = FPS
    vs.frame_start, vs.frame_end = 1, n
    ed = vs.sequence_editor_create()
    strips = ed.strips if hasattr(ed, "strips") else ed.sequences
    files = sorted(os.listdir(FRAMES))
    img = strips.new_image("frames", os.path.join(FRAMES, files[0]), 1, 1)
    for f in files[1:]:
        img.elements.append(f)
    ends = [s for s, _ in labels[1:]] + [n]
    for (start, name), end in zip(labels, ends):
        try:
            txt = strips.new_effect(name, "TEXT", 2, start + 1, length=end - start)
        except TypeError:
            txt = strips.new_effect(name, "TEXT", 2, start + 1, frame_end=end + 1)
        txt.text = name
        txt.font_size = 34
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
    vs.render.filepath = os.path.join(OUT, "burrower-preview.mp4")
    bpy.ops.render.render(animation=True, scene=vs.name)
    bpy.data.scenes.remove(vs)


def cleanup(made, world_was):
    sc = bpy.context.scene
    for o in made:
        data = o.data
        bpy.data.objects.remove(o)
        if data is not None and data.users == 0:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Camera):
                bpy.data.cameras.remove(data)
            elif isinstance(data, bpy.types.Light):
                bpy.data.lights.remove(data)
    mat = bpy.data.materials.get("PREVIEW_Regolith")
    if mat and mat.users == 0:
        bpy.data.materials.remove(mat)
    w = sc.world
    sc.world = world_was
    if w and w.name.startswith("PREVIEW_") and w.users == 0:
        bpy.data.worlds.remove(w)
    # leave the rig in its rest pose with no clip assigned
    for o in bpy.data.objects:
        if o.name.startswith("RIG_") and o.animation_data:
            o.animation_data.action = None
            o.rotation_euler = (0, 0, 0)
            if "rest_location" in o:
                o.location = o["rest_location"]


def main():
    ns = bake()
    made, world_was = preview_stage()
    n, labels = render_frames(ns)
    try:
        assemble(n, labels)
        print("video", os.path.join(OUT, "burrower-preview.mp4"), flush=True)
    except Exception as err:  # frames are still useful without the video
        print("VIDEO FAILED:", repr(err), flush=True)
    cleanup(made, world_was)
    if SAVE:
        bpy.ops.wm.save_mainfile()
        print("saved", bpy.data.filepath, flush=True)


main()
