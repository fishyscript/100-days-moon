"""Orthographic reference renders with a stud grid, for placing cuts and joints.

Import inside Blender:  import views; views.ortho_set(out_dir, names, prefix)
Front looks +Y (image right = +X), side looks +X from -X (image right = -Y,
so the creature's front is on the right), top looks -Z (image up = +Y).
Grid: red every 1 stud, yellow every 0.5, blue every 0.1 or 0.25 by span.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector


def _camera():
    cam = bpy.data.objects.get("VIEW_Cam")
    if cam is None:
        cam = bpy.data.objects.new("VIEW_Cam", bpy.data.cameras.new("VIEW_Cam"))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam["non_exported"] = True
    return cam


def _bounds(names):
    pts = []
    for n in names:
        o = bpy.data.objects[n]
        if o.type == "MESH":
            pts += [o.matrix_world @ v.co for v in o.data.vertices]
    a = np.array([p[:] for p in pts])
    return a.min(0), a.max(0)


def render(view, path, names, margin=1.15, px_per_stud=None, res_long=1400):
    sc = bpy.context.scene
    lo, hi = _bounds(names)
    c = (lo + hi) / 2
    if view == "front":
        u, v = (0, 2)
    elif view == "side":
        u, v = (1, 2)
    else:
        u, v = (0, 1)
    span_u, span_v = (hi[u] - lo[u]) * margin, (hi[v] - lo[v]) * margin
    span = max(span_u, span_v)
    if span_u >= span_v:
        w, h = res_long, max(64, int(res_long * span_v / span_u))
    else:
        h, w = res_long, max(64, int(res_long * span_u / span_v))
    cam = _camera()
    cam.data.ortho_scale = span
    if view == "front":
        cam.location = (c[0], lo[1] - 50, c[2])
        cam.rotation_euler = (math.radians(90), 0, 0)
    elif view == "side":
        cam.location = (lo[0] - 50, c[1], c[2])
        cam.rotation_euler = (math.radians(90), 0, math.radians(-90))
    else:
        cam.location = (c[0], c[1], hi[2] + 50)
        cam.rotation_euler = (0, 0, 0)
    sc.camera = cam
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    sc.render.image_settings.file_format = "PNG"
    hidden = []
    for o in sc.objects:
        if o.type == "MESH" and o.name not in names and not o.hide_render:
            o.hide_render = True
            hidden.append(o)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False

    pps = max(w, h) / span
    img = bpy.data.images.load(path, check_existing=False)
    px = np.array(img.pixels[:]).reshape(h, w, 4)
    step = 0.1 if span < 4 else 0.25
    # world coordinate of image centre along each image axis
    if view == "side":
        cu, sign_u = c[1], -1  # image right = -Y
    else:
        cu, sign_u = c[0], 1
    cv = c[2] if view in ("front", "side") else c[1]
    for k in np.arange(math.floor(cu - span), math.ceil(cu + span) + 1e-9, step):
        col = int(w / 2 + sign_u * (k - cu) * pps)
        if 0 <= col < w:
            px[:, col] = _grid_colour(k)
    for k in np.arange(math.floor(cv - span), math.ceil(cv + span) + 1e-9, step):
        row = int(h / 2 + (k - cv) * pps)
        if 0 <= row < h:
            px[row, ::3] = _grid_colour(k)
    img.pixels[:] = px.ravel()
    img.save()
    bpy.data.images.remove(img)
    return {"view": view, "path": path, "px_per_stud": round(pps, 2), "w": w, "h": h,
            "centre": [round(float(x), 3) for x in c]}


def _grid_colour(k):
    if abs(k - round(k)) < 1e-6:
        return (1, 0.2, 0.2, 1)
    if abs(k * 2 - round(k * 2)) < 1e-6:
        return (1, 1, 0, 1)
    return (0.3, 0.6, 1, 1)


def ortho_set(out_dir, names, prefix, views=("front", "side", "top")):
    os.makedirs(out_dir, exist_ok=True)
    info = [render(v, os.path.join(out_dir, f"{prefix}_{v}.png"), names) for v in views]
    for i in info:
        print("view", i)
    return info
