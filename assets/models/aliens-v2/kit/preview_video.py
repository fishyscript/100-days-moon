"""Render an MP4 preview of a baked alien clip (run anim.py / run_anim.py first).

Run through Blender:
    blender --background --factory-startup --python kit/preview_video.py -- <body folder> <clip> <out.mp4>
        [--view three-quarter|left|front] [--travel <studs/s>] [--seconds <length>]
It opens <folder>/anims/<clip>.blend, loops the baked action, moves the rig across
a checkered ground at --travel studs/s (so planted feet read as planted), follows
it with a perspective camera and writes a 30 fps H.264 MP4. Preview only; nothing
here is exported to Roblox.
"""
import argparse
import sys
from pathlib import Path

import bpy
from mathutils import Vector

VIEWS = {"three-quarter": (-0.85, -1.0, 0.42), "left": (-1.0, 0.0, 0.18), "front": (0.0, -1.0, 0.2)}


def loop_action():
    for obj in bpy.data.objects:
        ad = obj.animation_data
        if not ad or not ad.action:
            continue
        for layer in ad.action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        if not any(m.type == "CYCLES" for m in curve.modifiers):
                            curve.modifiers.new("CYCLES")


def ground(scene):
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    plane = bpy.context.active_object
    mat = bpy.data.materials.new("PreviewGround")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    checker = nodes.new("ShaderNodeTexChecker")
    checker.inputs["Scale"].default_value = 100.0  # 4-stud squares on the 400-stud plane
    checker.inputs["Color1"].default_value = (0.42, 0.42, 0.44, 1)
    checker.inputs["Color2"].default_value = (0.30, 0.30, 0.32, 1)
    mat.node_tree.links.new(checker.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    plane.data.materials.append(mat)


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :]
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("clip")
    parser.add_argument("out")
    parser.add_argument("--view", default="three-quarter", choices=sorted(VIEWS))
    parser.add_argument("--travel", type=float, default=0.0)
    parser.add_argument("--seconds", type=float, default=2.0)
    parser.add_argument("--stills", default="", help="comma-separated frames to save as PNGs instead of a video")
    opts = parser.parse_args(argv)
    folder = Path(opts.folder).resolve()
    bpy.ops.wm.open_mainfile(filepath=str(folder / "anims" / f"{opts.clip}.blend"))
    scene = bpy.context.scene
    scene.render.fps = 30
    loop_action()
    root = bpy.data.objects["HumanoidRootPart"]
    start = root.location.copy()
    frames = max(2, round(opts.seconds * 30))
    scene.frame_start, scene.frame_end = 1, frames
    if opts.travel:
        for frame in (1, frames):
            root.location = start + Vector((0, -opts.travel * (frame - 1) / 30, 0))
            root.keyframe_insert("location", frame=frame)
        for curve in root.animation_data.action.layers[0].strips[0].channelbags[-1].fcurves:
            for point in curve.keyframe_points:
                point.interpolation = "LINEAR"
    # The saved clip keeps the build's beauty lights and cameras; light the preview alone.
    for obj in [o for o in scene.objects if o.type in ("LIGHT", "CAMERA")]:
        bpy.data.objects.remove(obj, do_unlink=True)
    ground(scene)
    if scene.world is None:
        scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.color = (0.05, 0.05, 0.07)
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 16
    scene.view_settings.view_transform = "Standard"
    lights = []
    for name, offset, power in (("Key", (-4, -6, 9), 1100), ("Fill", (6, -2, 4), 450), ("Rim", (0, 7, 6), 1200)):
        light = bpy.data.lights.new(name, "AREA")
        light.energy, light.size = power, 6
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.location = Vector(offset)
        obj.rotation_euler = (Vector((0, 0, 3)) - obj.location).to_track_quat("-Z", "Y").to_euler()
        lights.append((obj, Vector(offset)))
    cam_data = bpy.data.cameras.new("PreviewCamera")
    cam_data.lens = 50
    cam = bpy.data.objects.new("PreviewCamera", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    offset = Vector(VIEWS[opts.view]).normalized() * 17
    for frame in (1, frames):
        travel = Vector((0, -opts.travel * (frame - 1) / 30, 0))
        target = Vector((0, -1.0, 3.6)) + travel
        cam.location = target + offset
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.keyframe_insert("location", frame=frame)
        cam.keyframe_insert("rotation_euler", frame=frame)
        # Lights travel with the creature so the shading stays the same.
        for light, base in lights:
            light.location = base + travel
            light.keyframe_insert("location", frame=frame)
    for obj in [cam] + [light for light, _ in lights]:
        for layer in obj.animation_data.action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for point in curve.keyframe_points:
                            point.interpolation = "LINEAR"
    scene.render.resolution_x, scene.render.resolution_y = 720, 540
    if opts.stills:
        scene.render.image_settings.file_format = "PNG"
        out = Path(opts.out).resolve()
        out.parent.mkdir(parents=True, exist_ok=True)
        for frame in [int(f) for f in opts.stills.split(",")]:
            scene.frame_set(frame)
            scene.render.filepath = str(out.with_name(f"{out.stem}-f{frame:03d}.png"))
            bpy.ops.render.render(write_still=True)
        print("STILLS", opts.stills, flush=True)
        return
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "HIGH"
    scene.render.filepath = str(Path(opts.out).resolve())
    Path(opts.out).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(animation=True)
    print("VIDEO", opts.out, frames, "frames", flush=True)


main()
