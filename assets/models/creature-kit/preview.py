"""Preview stage, chunked frame rendering and video assembly (shared kit).

Use from a script or the live add-on socket, in short calls:
    st = preview.stage(cam_loc, cam_target, lens)          # camera, ground, sun, world
    plan = preview.plan(rig, [("Watch", 1), ("HOLD", 12), ...])
    preview.render_range(rig, plan, frames_dir, start, stop)   # repeat in chunks
    preview.assemble(frames_dir, plan, out_mp4)
    preview.unstage(st)
Derived from assets/models/burrower/render_preview.py.
"""
import os

import bpy
from mathutils import Vector

FPS = 30


def stage(cam_loc, cam_target, lens=32, res=(960, 540)):
    sc = bpy.context.scene
    made = []
    cam = bpy.data.objects.new("PREVIEW_Cam", bpy.data.cameras.new("PREVIEW_Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = lens
    cam.location = Vector(cam_loc)
    cam.rotation_euler = (Vector(cam_target) - cam.location).to_track_quat("-Z", "Y").to_euler()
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
    sun = bpy.data.objects.new("PREVIEW_Sun", bpy.data.lights.new("PREVIEW_Sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.5, 0.1
    sc.collection.objects.link(sun)
    sun.rotation_euler = (0.75, 0.15, 0.9)
    made.append(sun)
    state = {"made": [o.name for o in made], "world": sc.world.name if sc.world else None,
             "camera": sc.camera.name if sc.camera else None, "engine": sc.render.engine}
    w = bpy.data.worlds.new("PREVIEW_World")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.065, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.2
    sc.world = w
    sc.camera = cam
    sc.render.engine = "BLENDER_EEVEE"
    sc.eevee.taa_render_samples = 16
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = res[0], res[1], 100
    sc.render.fps = FPS
    sc.render.image_settings.file_format = "PNG"
    return state


def plan(rig, sequence, loops=()):
    """Flatten [(clip, repeats) | ("HOLD", n)] into [(clip or None, frame)] plus labels."""
    shots, labels, last = [], [], None
    for name, rep in sequence:
        if name == "HOLD":
            shots += [last] * rep
            continue
        act = bpy.data.actions[rig.action_prefix + name]
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        labels.append((len(shots), name))
        for _ in range(rep):
            for f in range(f0, f1 + (0 if name in loops else 1)):
                shots.append((name, f))
        last = shots[-1]
    return {"shots": shots, "labels": labels}


def render_range(rig, pl, frames_dir, start, stop):
    os.makedirs(frames_dir, exist_ok=True)
    sc = bpy.context.scene
    current = None
    for i in range(start, min(stop, len(pl["shots"]))):
        name, f = pl["shots"][i]
        if name != current:
            rig.use(name)
            current = name
        sc.frame_set(f)
        sc.render.filepath = os.path.join(frames_dir, f"f{i:04d}.png")
        bpy.ops.render.render(write_still=True)
    return min(stop, len(pl["shots"]))


def assemble(frames_dir, pl, out_path, res=(960, 540)):
    n = len(pl["shots"])
    vs = bpy.data.scenes.new("PREVIEW_Video")
    vs.render.resolution_x, vs.render.resolution_y, vs.render.resolution_percentage = res[0], res[1], 100
    vs.render.fps = FPS
    vs.frame_start, vs.frame_end = 1, n
    ed = vs.sequence_editor_create()
    strips = ed.strips if hasattr(ed, "strips") else ed.sequences
    files = [f"f{i:04d}.png" for i in range(n)]
    img = strips.new_image("frames", os.path.join(frames_dir, files[0]), 1, 1)
    for f in files[1:]:
        img.elements.append(f)
    ends = [s for s, _ in pl["labels"][1:]] + [n]
    for (start, name), end in zip(pl["labels"], ends):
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
    vs.render.filepath = out_path
    bpy.ops.render.render(animation=True, scene=vs.name)
    bpy.data.scenes.remove(vs)


def unstage(state):
    sc = bpy.context.scene
    for name in state["made"]:
        o = bpy.data.objects.get(name)
        if o is None:
            continue
        data = o.data
        bpy.data.objects.remove(o)
        if data is not None and data.users == 0:
            for coll in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights):
                if data.name in coll and coll[data.name] == data:
                    coll.remove(data)
                    break
    for coll, name in ((bpy.data.materials, "PREVIEW_Regolith"),):
        if name in coll and coll[name].users == 0:
            coll.remove(coll[name])
    w = sc.world
    sc.world = bpy.data.worlds.get(state["world"]) if state["world"] else None
    if w and w.name.startswith("PREVIEW_") and w.users == 0:
        bpy.data.worlds.remove(w)
    sc.camera = bpy.data.objects.get(state["camera"]) if state["camera"] else None
    sc.render.engine = state["engine"]
