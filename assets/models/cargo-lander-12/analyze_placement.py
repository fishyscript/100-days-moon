"""Offline cargo placement search. Does not alter art, Studio, or gameplay files."""

import itertools
import json
import math
import struct
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
SOCKETS = {
    "Entrance": (-29, 1, 0), "Enemy": (23, 3, 18),
    "Food": (-17, 3, 14), "Astro1": (-4, 3, -9),
    "Astro2": (14, 3, 8), "Loot": (-8, 2, 10),
    "Ore": (24, 3, -17), "Narrative": (32, .5, 0),
}
SIGNS = np.array(list(itertools.product((-1, 1), repeat=3)))
EDGES = [(i, j) for i in range(8) for j in range(i+1, 8)
         if sum(SIGNS[i] != SIGNS[j]) == 1]
BASE = np.array([[-2, 0, 0], [0, 0, 2], [0, 2, 0]])
COLLIDERS = json.loads((HERE / "collider-manifest.json").read_text())["colliders"]
for name, center, size in [
    ("Approx nose", (10.5, 0, 2.3), (5.5, 6.7, 4)),
    ("Approx port engine", (-7.65, -5.75, 2.63), (8, 3.1, 3.1)),
    ("Approx starboard engine", (-7.65, 5.75, 2.63), (8, 3.1, 3.1)),
]:
    COLLIDERS.append(dict(name=name, center=center, size=size, rotation3x3=np.eye(3).tolist()))


def box_corners(box):
    return (SIGNS * np.array(box["size"]) / 2) @ np.array(box["rotation3x3"]).T + box["center"]


def hull(points):
    points = sorted(set(map(tuple, points)))
    if len(points) <= 2:
        return np.array(points)
    def cross(a, b, c):
        return (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])
    lower, upper = [], []
    for p in points:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 1e-10:
            lower.pop()
        lower.append(p)
    for p in reversed(points):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 1e-10:
            upper.pop()
        upper.append(p)
    return np.array(lower[:-1] + upper[:-1])


def horizontal_slice(corners, low, high):
    pts = [p for p in corners if low <= p[1] <= high]
    for i, j in EDGES:
        a, b = corners[i], corners[j]
        if abs(a[1]-b[1]) < 1e-9:
            continue
        for y in (low, high):
            t = (y-a[1])/(b[1]-a[1])
            if 0 <= t <= 1:
                pts.append(a+t*(b-a))
    return hull(np.array(pts)[:, [0, 2]]) if pts else np.empty((0, 2))


def distances(points, poly):
    if len(poly) == 0:
        return np.full(len(points), np.inf)
    if len(poly) == 1:
        return np.linalg.norm(points-poly[0], axis=1)
    minimum = np.full(len(points), np.inf)
    inside = np.ones(len(points), dtype=bool)
    for a, b in zip(poly, np.roll(poly, -1, axis=0)):
        edge = b-a
        rel = points-a
        inside &= (edge[0]*rel[:, 1]-edge[1]*rel[:, 0]) >= -1e-8
        t = np.clip(rel @ edge / (edge @ edge), 0, 1)
        d = np.linalg.norm(rel-t[:, None]*edge, axis=1)
        minimum = np.minimum(minimum, d)
    minimum[inside] = 0
    return minimum


def module_boxes():
    data = (HERE / "Selene_Cargo_12.glb").read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20+length])
    result = {}
    for node in gltf["nodes"]:
        assert not any(k in node for k in ("matrix", "translation", "rotation", "scale"))
        accessors = [gltf["accessors"][p["attributes"]["POSITION"]]
                     for p in gltf["meshes"][node["mesh"]]["primitives"]]
        lo = np.min([p["min"] for p in accessors], axis=0)
        hi = np.max([p["max"] for p in accessors], axis=0)
        gltf_corners = (SIGNS+1)/2*(hi-lo)+lo
        # glTF XYZ = Blender X,Z,-Y; map back to Blender world.
        result[node["name"]] = gltf_corners[:, [0, 2, 1]] * [1, -1, 1]
    return result


def transform(yaw):
    angle = math.radians(yaw)
    c, s = round(math.cos(angle)), round(math.sin(angle))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]) @ BASE


def evaluate(yaw, offsets, details=False):
    rotation = transform(yaw)
    cols = {b["name"]: box_corners(b) @ rotation.T for b in COLLIDERS}
    meshes = {n: c @ rotation.T for n, c in module_boxes().items()}
    all_corners = np.concatenate(list(cols.values())+list(meshes.values()))[:, [0, 2]]
    apron_use = np.zeros(len(offsets))
    radial_use = np.zeros(len(offsets))
    for corner in all_corners:
        p = offsets+corner
        apron_use = np.maximum(apron_use, np.linalg.norm(np.maximum(np.abs(p)-[41, 31], 0), axis=1))
        radial_use = np.maximum(radial_use, np.linalg.norm(p, axis=1))
    feasible = (apron_use <= 10+1e-8) & (radial_use <= math.hypot(41,31)+10+1e-8)
    clearances, nearest = {}, {}
    for name, socket in SOCKETS.items():
        points = np.array(socket)[[0, 2]]-offsets
        ds = np.array([distances(points, horizontal_slice(c, socket[1], socket[1]+5))
                       for c in cols.values()])
        clearances[name] = ds.min(axis=0)
        nearest[name] = np.array(list(cols))[ds.argmin(axis=0)]
        feasible &= clearances[name] >= 2
    ray_clearance = {}
    for name in ("Astro1", "Astro2"):
        socket = SOCKETS[name]
        points = np.array(socket)[[0, 2]]-offsets
        ds = np.array([distances(points, horizontal_slice(c, socket[1]+1e-4, socket[1]+80))
                       for c in cols.values()])
        ray_clearance[name] = ds.min(axis=0)
        feasible &= ray_clearance[name] > .05
    rear_tip = np.array([-16.4, 0, 0]) @ rotation.T
    ramp_distance = np.linalg.norm(offsets+rear_tip[[0,2]]-np.array([-29,0]), axis=1)
    minimum_clearance = np.min(list(clearances.values()), axis=0)
    # Prefer margin for nearby approach, then rear-ramp/entrance proximity.
    score = np.minimum(minimum_clearance, 5) * 10 - ramp_distance * .12 - apron_use * .05
    if not details:
        return feasible, score, minimum_clearance, ramp_distance
    return {
        "yaw_degrees": yaw, "offset_xz": offsets[0].tolist(), "feasible": bool(feasible[0]),
        "apron_used_studs": float(apron_use[0]), "radial_extent_studs": float(radial_use[0]),
        "radius_limit_studs": math.hypot(41,31)+10,
        "rear_tip_xz": (rear_tip[[0,2]]+offsets[0]).tolist(),
        "rear_tip_to_entrance_studs": float(ramp_distance[0]),
        "clearance_to_character_axis_studs": {n: float(v[0]) for n,v in clearances.items()},
        "nearest_character_obstacle": {n: str(v[0]) for n,v in nearest.items()},
        "astronaut_grounding_ray_horizontal_clearance_studs": {n: float(v[0]) for n,v in ray_clearance.items()},
        "visual_bounds_xyz": {"min": (np.concatenate(list(meshes.values())).min(axis=0)+[offsets[0,0],0,offsets[0,1]]).tolist(),
                              "max": (np.concatenate(list(meshes.values())).max(axis=0)+[offsets[0,0],0,offsets[0,1]]).tolist()},
    }


if __name__ == "__main__":
    grid = np.arange(-32, 32.001, .25)
    candidates = np.array(list(itertools.product(grid, repeat=2)))
    winners = []
    counts = {}
    for yaw in (0, 90, 180, 270):
        feasible, score, clearance, ramp = evaluate(yaw, candidates)
        inds = np.flatnonzero(feasible)
        counts[yaw] = len(inds)
        print("YAW", yaw, "FEASIBLE", len(inds), flush=True)
        if len(inds):
            ranked = inds[np.argsort(score[inds])[::-1]]
            selected = []
            for idx in ranked:
                if all(np.linalg.norm(candidates[idx]-candidates[old]) >= 2 for old in selected):
                    selected.append(idx)
                    winners.append((float(score[idx]), yaw, candidates[idx]))
                    if len(selected) == 3:
                        break
    winners.sort(key=lambda w:w[0], reverse=True)
    report = {
        "method": "Offline conservative mesh AABB / exact clipped OBB projections; Blender->Roblox=(-x,z,y)*2 then positive Roblox yaw; no Studio edits",
        "grid_step_studs": .25, "feasible_count_by_yaw": counts,
        "character_cylinder": "radius 2; Y spans socket Y to socket Y+5; clearance >=4 also proves two-stud all-direction approach",
        "roof_ray": "vertical shaft socket Y to socket Y+80; collision proxies only, visuals must be CanQuery=false",
        "ranked": [evaluate(yaw, np.array([offset]), details=True) for _,yaw,offset in winners],
    }
    (HERE / "placement-analysis.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
