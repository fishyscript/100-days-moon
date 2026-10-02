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

HASH = "87d79f917dc2cad593be3eb5fdb3c7aa5cf6a77df33a6914bec28dffdc89bad2"
SOURCE = start("Wayfarer_Convoy_06.blend", HASH)
record("Rover chassis and continuous floor", objects("Rover_Chassis",
       ["Central chassis", "Cabin floor foundation", "Continuous walkable cabin floor"], 3), I3)
walls = objects("Rover_CabinShell", ["Lower navy hull belt", "Ivory cabin wall", "Lower sill rail"], 9)
for label, selected in [
    ("Closed port wall", [o for o in walls if o.location.x < 0]),
    ("Starboard forward wall", [o for o in walls if o.location.x > 0 and o.location.y < -3.9]),
    ("Starboard rear wall", [o for o in walls if o.location.x > 0 and o.location.y > 1]),
]:
    record(label, selected, I3, policy="Continuous solid body panel envelope; starboard hatch deliberately split out")
for name in ["Rear cabin wall", "Front lower angular nose", "Front windshield structural backing"]:
    one("Rover_CabinShell", name)
one("Rover_Roof", "Removable chamfered roof")
one("Rover_HatchRamp", "Hatch broad walkable ramp")
one("Rover_HatchRamp", "Wide entry threshold")
for label in ("Driver", "Navigator"):
    record(label + " seat envelope", objects("Rover_CabinInterior",
           [label + suffix for suffix in [" pedestal", " seat frame", " orange seat cushion",
                                         " high seat back", " headrest", " armrest"]], 7), I3,
           policy="One seat assembly envelope; leaves the center gap between the two distinct seats")
record("Rear bench envelope", objects("Rover_CabinInterior",
       ["Rear bench storage plinth", "Rear bench orange cushion", "Rear bench high back"], 3), I3)
for obj in objects("Rover_CabinInterior", ["Rear wall tall storage locker"], 2):
    record(obj.name, [obj])
record("Dashboard body and fascia", objects("Rover_CabinInterior",
       ["Sloping dashboard body", "Sloped dashboard fascia"], 2), I3)
for collection, names in [
    ("Rover_WheelsLeft", ["Left wheel -7.2_Tire", "Left wheel 3.2_Tire", "Left wheel 7.3_Tire"]),
    ("Rover_WheelsRight", ["Right wheel 3.2_Tire", "Right wheel 7.3_Tire"]),
    ("Rover_DetachedWheel", ["Detached front right wheel_Tire"]),
]:
    for name in names:
        one(collection, name)
# Keep each panel in its actual overturned orientation. A combined trailer
# envelope would make its ripped open loading end a fake solid obstacle.
for name in ["Trailer armored cargo floor", "Trailer rear wall", "Trailer left side wall",
             "Trailer right side wall", "Trailer roof", "Trailer entry lintel"]:
    one("Trailer_Shell", name)
for prefix in ["Spilled medical case", "Spilled industrial case", "Spilled power case",
               "Cargo visible in trailer mouth"]:
    record(prefix + " envelope", objects("Cargo_Debris", [prefix + " body", prefix + " navy lid"], 2))

walk = floor_samples([(x, y) for x in (11, 9, 7, 5, 4.22, 3, 0)
                     for y in (-2.9, -1.4, .1)], 8.1)
for sample in walk:
    x, y, z = sample["point"]
    require(.1 < z < 3.55, "Incorrect rover ramp/floor ray")
    clear_segment((x, y, z + .1), (x, y, z + 4.1))
aisle = floor_samples([(x, y) for x in (-1.5, 0, 1.5) for y in (-6.7, -5.5, -3, 0, 3, 5.8)], 8.1)
for sample in aisle:
    x, y, z = sample["point"]
    require(abs(z - 3.41) < .025, "Rover center aisle obstructed")
    clear_segment((x, y, z + .1), (x, y, z + 4.1))
finish(SOURCE, HASH, "Wayfarer Convoy 06", 32,
       {"entry_floor_rays": walk, "aisle_floor_rays": aisle, "sampled_headroom": 4.1,
        "entry_center": [4.22, -1.4, 3.47], "approach_direction": [-1, 0, 0],
        "ramp_aisle_path": [[11.9, -1.4, .25], [8, -1.4, 1.93], [4.22, -1.4, 3.47],
                           [0, -1.4, 3.41], [0, -5.5, 3.41], [0, 5.8, 3.41]],
        "sampled_lane_width": 3.0},
       notes=["Tire boxes are deliberate simple obstacle approximations; small suspension arms and lugs are visual-only.",
              "Raised canopy and tiny torn hatch skins are visual-only; roof remains solid.",
              "Five independent overturned trailer panels preserve the source opening. Four cargo cases collide separately.",
              "No box spans the hatch, central cabin volume, seat gap, or trailer mouth."])
