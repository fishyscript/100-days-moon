"""Curated source-derived collision boxes; run in Blender 4.4 background mode.
Loads only the adjacent editable source. Writes this manifest without saving the
scene. Proxy checks establish source-space evidence, not Roblox avatar proof.
"""
import hashlib
import json
import math
import re
from collections import Counter
from itertools import product
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

OUT = Path(__file__).resolve().parent
RECORDS = []
SOURCE_BOUNDS = {}
I3 = Matrix.Identity(3)


def require(ok, message):
    if not ok:
        raise AssertionError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def base(name):
    return re.sub(r"\.\d{3,}$", "", name)


def objects(collection, names, count=None):
    col = bpy.data.collections.get(collection)
    require(col is not None, "Missing collection " + collection)
    selected = sorted([o for o in col.objects if base(o.name) in names], key=lambda o: o.name)
    require(selected and set(base(o.name) for o in selected) == set(names),
            "Missing curated source in " + collection + ": " + str(names))
    if count is not None:
        require(len(selected) == count, "Curated source count changed: " + str(names))
    return selected


def verts(obj):
    require(obj.type == "MESH", "Expected mesh: " + obj.name)
    result = [obj.matrix_world @ v.co for v in obj.data.vertices]
    require(result, "Empty source: " + obj.name)
    SOURCE_BOUNDS[obj.name] = {
        "source_collection": obj.users_collection[0].name,
        "blender_world": bounds(result),
        "roblox_relative_at_scale_2": bounds([Vector((-p.x, p.z, p.y)) * 2 for p in result]),
    }
    return result


def bounds(points):
    return {axis: [min(p[i] for p in points), max(p[i] for p in points)]
            for i, axis in enumerate("XYZ")}


def record(name, sources, rotation=None, optional=False, custom_points=None, policy=None):
    require(sources, "No geometry for " + name)
    if rotation is None:
        rotation = sources[0].matrix_world.to_quaternion().to_matrix()
    require(abs(rotation.determinant() - 1) < 1e-5, "Invalid proper rotation: " + name)
    for a in range(3):
        for b in range(3):
            require(abs(rotation.col[a].dot(rotation.col[b]) - (1 if a == b else 0)) < 1e-5,
                    "Non-orthogonal basis: " + name)
    original_points = [p for obj in sources for p in verts(obj)]
    points = custom_points if custom_points is not None else original_points
    local = [rotation.transposed() @ p for p in points]
    lo = Vector([min(p[i] for p in local) for i in range(3)])
    hi = Vector([max(p[i] for p in local) for i in range(3)])
    size = hi - lo
    require(min(size) > 1e-5, "Degenerate box " + name)
    center = rotation @ ((lo + hi) / 2)
    require(all(math.isfinite(v) for v in [*center, *size]), "Nonfinite " + name)
    item = {
        "name": name,
        "source_collection": sources[0].users_collection[0].name,
        "source_objects": [obj.name for obj in sources],
        "center": list(center),
        "size": list(size),
        "rotation3x3": [list(row) for row in rotation],
        "optional_cave": optional,
        "derivation": policy or "Unbeveled source vertex envelope in the object's rigid world orientation",
    }
    RECORDS.append(item)
    return item


def one(collection, name, optional=False):
    source = objects(collection, [name], 1)
    return record(name, source, optional=optional)


def segment_hit(item, a, b):
    rot = Matrix(item["rotation3x3"])
    center = Vector(item["center"])
    a = rot.transposed() @ (Vector(a) - center)
    b = rot.transposed() @ (Vector(b) - center)
    delta = b - a
    t0, t1 = 0.0, 1.0
    for i in range(3):
        half = item["size"][i] / 2
        if abs(delta[i]) < 1e-8:
            if abs(a[i]) > half + 1e-6:
                return None
        else:
            near, far = sorted(((-half - a[i]) / delta[i], (half - a[i]) / delta[i]))
            t0, t1 = max(t0, near), min(t1, far)
            if t0 > t1 + 1e-6:
                return None
    return t0


def clear_segment(a, b, optional=False):
    hits = [item["name"] for item in RECORDS
            if item["optional_cave"] == optional and segment_hit(item, a, b) is not None]
    require(not hits, "Traversal sample blocked: " + str((a, b, hits)))


def floor_samples(points, top_height):
    samples = []
    for x, y in points:
        top = Vector((x, y, top_height))
        bottom = Vector((x, y, -1))
        hits = [(segment_hit(item, top, bottom), item) for item in RECORDS if not item["optional_cave"]]
        hits = [(t, item) for t, item in hits if t is not None]
        require(hits, "Missing sampled floor " + str((x, y)))
        t, item = min(hits, key=lambda pair: pair[0])
        point = top.lerp(bottom, t)
        samples.append({"point": list(point), "collider": item["name"]})
    return samples


def start(filename, expected_hash):
    expected = OUT / filename
    require(Path(bpy.data.filepath).resolve() == expected.resolve(),
            "Load the adjacent " + filename + " before running this script")
    require(digest(expected) == expected_hash, "Editable source changed; review curated source selections")
    bpy.context.view_layer.update()
    return expected


def finish(source, source_hash, asset, maximum, paths, cave=None, notes=None):
    require(len(RECORDS) <= maximum, "Collider budget exceeded")
    require(len({r["name"] for r in RECORDS}) == len(RECORDS), "Duplicate collider names")
    corners = [Vector(r["center"]) + Matrix(r["rotation3x3"]) @
               Vector([sign[i] * r["size"][i] / 2 for i in range(3)])
               for r in RECORDS for sign in product((-1, 1), repeat=3)]
    require(digest(source) == source_hash, "Source .blend changed while exporting")
    report = {
        "asset": asset, "source_blend": source.name, "source_sha256_before": source_hash,
        "source_sha256_after": digest(source), "source_unchanged": True,
        "blender": bpy.app.version_string,
        "coordinate_system": "Blender world coordinates, Z up; no Roblox transform or scale applied",
        "rotation_convention": "Row-major 3x3; world point = center + rotation3x3 * local offset",
        "roblox_conversion_reference": "Relative world position (-source.x, source.z, source.y) * 2; apply root placement afterwards. Box sizes remain in local-axis order and scale by 2; convert all three rotation basis columns with (-x,z,y).",
        "bevel_policy": "Read original editable vertices; unapplied bevels round corners inside these envelopes",
        "count": len(RECORDS), "main_count": sum(not r["optional_cave"] for r in RECORDS),
        "optional_cave_count": sum(r["optional_cave"] for r in RECORDS),
        "maximum_count": maximum, "bounds_blender_world": bounds(corners),
        "source_collection_counts": dict(Counter(r["source_collection"] for r in RECORDS)),
        "traversal_checks": paths, "optional_cave_alignment": cave,
        "notes": notes or [], "colliders": RECORDS,
        "representative_source_object_bounds": SOURCE_BOUNDS,
        "verification_scope": "Source OBB segment and downward-ray samples only. Studio geometry import, terrain fit, avatar movement, streaming, and live gameplay remain separate checks.",
    }
    output = OUT / "collider-manifest.json"
    output.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print("COLLISION_MANIFEST_EXPORTED", json.dumps({
        "file": str(output), "count": report["count"], "main": report["main_count"],
        "optional": report["optional_cave_count"], "source_unchanged": True,
    }), flush=True)

HASH = "26e9ebfcb5a7bffe717909baf8fbd1341a43420e39aadf9352c5159a8b5b8043"
SOURCE = start("Crimson_Impact_09_v2.blend", HASH)
# Each low core proxy is fitted to the actual first rock ring (the ground
# footprint) and reaches the first shoulder ring. Never lift a footprint box to
# the crystal crown or span the clear paths between separate meteor fragments.
meteor_names = ["Left fractured meteor mass", "Right fractured meteor mass",
                "Forward impact fragment", "Rear ejected fragment"] + [
                    "Detached meteor armor plate " + str(i) for i in range(4)]
for name in meteor_names:
    obj = objects("Meteor_FracturedShell", [name], 1)[0]
    require(len(obj.data.vertices) == 37, "Review changed fractured rock topology")
    world = verts(obj)
    ground = world[:9]
    shoulder = world[9:18]
    bottom, top = min(p.z for p in ground), min(p.z for p in shoulder)
    # Shrink to the ground-ring footprint rather than the wider raised shoulder.
    # This creates low core obstacles and keeps irregular silhouette overhangs visual.
    support = [Vector((p.x, p.y, z)) for p in ground for z in (bottom, top)]
    record(name + " low core", [obj], I3, custom_points=support,
           policy="Ground-ring XY envelope, from the source base to its lowest first-shoulder vertex; upper rock and crystals visual-only")
for collection, count in [("Basalt_West", 4), ("Basalt_East", 3),
                          ("Basalt_Fore", 3), ("Basalt_Rear", 3)]:
    for i in range(count):
        one(collection, collection + " fracture " + str(i))
# Separate left/right rock surrounds plus the actual elevated lintel. Merging
# each solid side has no effect on the middle passage; the roof begins at 5.9.
left = objects("Optional_CavePortal", ["Portal side basalt 0", "Portal side basalt 1",
               "Portal fractured outer rib 0", "Portal fractured outer rib 1"], 4)
right = objects("Optional_CavePortal", ["Portal side basalt 2", "Portal side basalt 3",
                "Portal fractured outer rib 2", "Portal fractured outer rib 3"], 4)
record("Optional portal left rock bank", left, I3, optional=True)
record("Optional portal right rock bank", right, I3, optional=True)
record("Optional portal overhead lintel", objects("Optional_CavePortal",
       ["Portal fractured lintel", "Portal roof crown"], 2), I3, optional=True)

# Approaches intentionally route around the central low meteor and broad ridges.
paths = [
    [[0, -15, 1.5], [0, -7, 1.5]],
    [[8.8, -6, 1.5], [8.8, 6.5, 1.5], [2.7, 9, 1.5]],
    [[-9, -7, 1.5], [-9, 8, 1.5], [2.7, 9, 1.5]],
    [[2.7, 9, 1.5], [2.7, 18, 1.5]],
]
for path in paths:
    for a, b in zip(path, path[1:]):
        clear_segment(a, b)
for x in (1, 2.7, 4.4):
    for z in (.5, 2.7, 5.4):
        clear_segment((x, 9, z), (x, 19, z), optional=True)
finish(SOURCE, HASH, "Crimson Impact 09 v2", 28,
       {"clear_route_centerlines": paths, "optional_portal_through_rays_passed": 9,
        "optional_portal_sampled_lane_width": 3.4, "optional_portal_sampled_clear_height": 5.4,
        "ground_support": "Existing terrain supplies walking surfaces; impact ejecta and small fragments are visual-only."},
       cave={"source_portal_ground_center": [2.7, 13.5, 0], "source_front_direction": [0, -1, 0],
             "source_passage_axis": [0, 1, 0], "source_up": [0, 0, 1],
             "box_clear_opening_x": [RECORDS[-3]["center"][0] + RECORDS[-3]["size"][0]/2,
                                    RECORDS[-2]["center"][0] - RECORDS[-2]["size"][0]/2],
             "box_clear_opening_height": 5.9,
             "placement": "Apply a separate socket-alignment transform to optional art and optional_cave colliders; never move the existing cave."},
       notes=["All crimson geometry is decorative and non-mineable; manifests add no interaction or resource logic.",
              "Meteor proxies deliberately cover only low source-derived cores. Crystal crowns, upper meteor contours, shallow debris, layered ridge shears, and survey equipment are visual-only.",
              "Thirteen separate major ridge boxes preserve routes between the ridges; no footprint-sized or maximum-height chamber box.",
              "Portal banks and overhead lintel remain three separate optional boxes."])

