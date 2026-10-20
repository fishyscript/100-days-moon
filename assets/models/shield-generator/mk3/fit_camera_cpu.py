"""Headless camera diagnosis from physical projected triangles; no image warping."""
import sys
sys.dont_write_bytecode = True
import json
import math
from pathlib import Path
import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import gen_kit as k

source = HERE / "Shield_Generator_MK3.blend"
if not source.exists():
    source = HERE / "iteration.blend"
bpy.ops.wm.open_mainfile(filepath=str(source))
verts, faces = [], []
for obj in bpy.data.collections["MK3"].objects:
    if obj.type != "MESH":
        continue
    offset = len(verts)
    verts.extend(tuple(obj.matrix_world @ v.co) for v in obj.data.vertices)
    obj.data.calc_loop_triangles()
    faces.extend(tuple(i + offset for i in tri.vertices) for tri in obj.data.loop_triangles)
verts, faces = np.array(verts), np.array(faces)
N = 160
ref_dir = HERE.parents[2] / "concepts/shield-generator-2026-10-19/mk3"
ref = k.load_image(ref_dir / "view-three-quarter.png")
_, reference, _ = k.aligned(ref, k.reference_mask(ref), N)

def silhouette(az, el, distance, target_z=5.5):
    az, el = math.radians(az), math.radians(el)
    right = np.array((math.cos(az), math.sin(az), 0))
    up = np.array((-math.sin(az)*math.sin(el), math.cos(az)*math.sin(el), math.cos(el)))
    normal = np.array((math.sin(az)*math.cos(el), -math.cos(az)*math.cos(el), math.sin(el)))
    xyz = verts - np.array((0, 0, target_z))
    xy = np.column_stack((xyz @ right, -(xyz @ up)))
    if distance:
        xy /= (distance - xyz @ normal)[:, None]
    lo, hi = xy.min(axis=0), xy.max(axis=0)
    span = hi - lo
    xy = (xy - (lo + hi)/2) * ((N-32)/max(span)) + N/2
    tris = xy[faces]
    mins = np.maximum(np.floor(tris.min(axis=1)).astype(int), 0)
    maxs = np.minimum(np.ceil(tris.max(axis=1)).astype(int), N-1)
    mask = np.zeros((N, N), bool)
    for tri, low, high in zip(tris, mins, maxs):
        x0, y0 = low
        x1, y1 = high
        if x1 < x0 or y1 < y0:
            continue
        patch = mask[y0:y1+1, x0:x1+1]
        if patch.all():
            continue
        x = np.arange(x0, x1+1)[None, :] + .5
        y = np.arange(y0, y1+1)[:, None] + .5
        a, b, c = tri
        e0 = (b[0]-a[0])*(y-a[1]) - (b[1]-a[1])*(x-a[0])
        e1 = (c[0]-b[0])*(y-b[1]) - (c[1]-b[1])*(x-b[0])
        e2 = (a[0]-c[0])*(y-c[1]) - (a[1]-c[1])*(x-c[0])
        patch |= ((e0 >= 0) & (e1 >= 0) & (e2 >= 0)) | ((e0 <= 0) & (e1 <= 0) & (e2 <= 0))
    return mask

results = []
for distance in (0, 18, 24, 35, 60):
    for az in (0, 8, 16, 24, 32):
        for el in (4, 10, 16, 22, 28):
            mask = silhouette(az, el, distance)
            iou = np.count_nonzero(mask & reference) / np.count_nonzero(mask | reference)
            row = {"azimuth":az, "elevation":el, "distance":distance, "iou":float(iou)}
            results.append(row)
    print("SEARCH", distance, json.dumps(sorted(results, key=lambda r:-r["iou"])[:3]), flush=True)
results.sort(key=lambda r:-r["iou"])
best = results[0]
for az in np.arange(max(0, best["azimuth"]-5), best["azimuth"]+5.1, 2):
    for el in np.arange(max(0, best["elevation"]-5), best["elevation"]+5.1, 2):
        for distance in ((0,) if not best["distance"] else (best["distance"]-4, best["distance"], best["distance"]+4)):
            mask = silhouette(az, el, distance)
            iou = np.count_nonzero(mask & reference) / np.count_nonzero(mask | reference)
            results.append({"azimuth":float(az),"elevation":float(el),"distance":float(distance),"iou":float(iou)})
results.sort(key=lambda r:-r["iou"])
output = HERE / "camera-fit"
output.mkdir(exist_ok=True)
(output/"cpu-results.json").write_text(json.dumps(results, indent=2), encoding="utf8")
print("BEST", json.dumps(results[:12]), flush=True)
