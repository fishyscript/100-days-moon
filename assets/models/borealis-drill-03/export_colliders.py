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

HASH = "42cf173f57a58756d65765463d7d28b0e9296388cefbabd47d8d4eaed64a8eed"
SOURCE = start("Borealis_Drill_03.blend", HASH)
floor = record("Shelter foundation and walking floor",
               objects("Shelter_05_FloorRamp", ["Shelter dark underframe", "Shelter walking floor"], 2), I3)
# Fit a thin walkable slab to the actual wedge top. A world AABB would turn its
# upper end into a step; its original minimum toe thickness supplies slab depth.
ramp_obj = objects("Shelter_05_FloorRamp", ["Entry ramp wedge"], 1)[0]
world = verts(ramp_obj)
top_face = max(ramp_obj.data.polygons, key=lambda face: face.normal.z)
top = [ramp_obj.matrix_world @ ramp_obj.data.vertices[i].co for i in top_face.vertices]
normal = ramp_obj.matrix_world.to_3x3() @ top_face.normal
normal.normalize()
x_axis = Vector((1, 0, 0))
y_axis = normal.cross(x_axis).normalized()
basis = Matrix((x_axis, y_axis, normal)).transposed()
heights = [abs(a.z - b.z) for a in world for b in world
           if abs(a.x-b.x) < 1e-5 and abs(a.y-b.y) < 1e-5 and abs(a.z-b.z) > 1e-5]
depth = min(heights)
record("Entry ramp top slab", [ramp_obj], basis,
       custom_points=top + [p - normal * depth for p in top],
       policy="Top polygon plane and extents; slab thickness is the source wedge's minimum toe thickness")
one("Shelter_06_Walls", "Shelter rear wall")
side_sources = objects("Shelter_06_Walls", [
    "Shelter side lower wall", "Shelter side upper wall", "Shelter side solid panel",
    "Recessed long side observation glass", "Side window seal", "Side window upright",
    "Window center mullion"], 20)
for side in (-1, 1):
    selected = [o for o in side_sources if (o.location.x < -10) == (side == -1)]
    record("Shelter closed side " + str(side), selected, I3,
           policy="Closed sidewall and pressure-glass envelope; contains no traversable opening")
for obj in objects("Shelter_06_Walls", ["Front wall wing"], 2):
    record(obj.name, [obj])
one("Shelter_06_Walls", "Door broad lintel")
one("Shelter_07_RemovableRoof", "Shelter crown")
record("Control console body", objects("Shelter_08_ReachableInterior",
       ["Console plinth", "Console worktop", "Monitor frame"], 5), I3)
for obj in objects("Shelter_08_ReachableInterior", ["Tall reachable locker"], 2):
    record(obj.name, [obj])
record("Tool bench body", objects("Shelter_08_ReachableInterior", ["Tool bench", "Tool bench top"], 2), I3)
for obj in objects("Drill_02_Frame", ["Heavy tapered tower rail"], 4):
    record(obj.name, [obj])
one("Drill_03_DriveTrain", "Solid drill drive shaft")
train = objects("Drill_03_DriveTrain",
                ["Drive train / dark", "Drive train / ivory", "Drive train / metal",
                 "Drive train / orange", "Drive train / silver"], 19)
record("Upper spindle housings", [o for o in train if o.location.z >= 6], I3,
       policy="Envelope of upper solid drive housings only; shaft below remains narrow")
record("Generator solid body", objects("Site_09_PowerCables",
       ["Detached power unit", "Generator dark top", "Generator corner guard"], 4), I3)
for name in ["Hopper port cheek", "Hopper starboard cheek", "Hopper rear wall", "Hopper scuffed base"]:
    one("Site_11_TippedHopper", name)
# Two separate dense canister racks share a single low envelope only along their
# common lane. Do not join them: the diagonal gap is an actual approach route.
one("Site_10_SampleRacks", "Sealed sample crate")
for obj in objects("OptionalCave_12_Portal", ["Portal structural segment"], 5):
    record(obj.name, [obj], optional=True)

walk = floor_samples([(x, y) for x in (-11.75, -10, -8.25)
                     for y in (-10.0, -9, -8, -7, -6, -4, -2)], 4.8)
for sample in walk:
    x, y, z = sample["point"]
    expected = .09 + .46 * (y + 10.3) / 3.44 if y < -6.86 else .55
    require(abs(z - expected) < .025, "Incorrect drill walking surface")
    clear_segment((x, y, z + .1), (x, y, 4.8))
for x in (11.7, 13.45, 15.2):
    for z in (.5, 2.4, 4.2):
        clear_segment((x, 6, z), (x, 16, z), optional=True)
finish(SOURCE, HASH, "Borealis Drill 03", 30,
       {"floor_rays": walk, "walk_head_clear_to_z": 4.8,
        "entry_center": [-10, -6.86, .55], "approach_direction": [0, 1, 0],
        "aisle_centerline": [[-10, -10.3, .09], [-10, -6.86, .55], [-10, -2, .55]],
        "sampled_lane_width": 3.5, "optional_portal_through_rays_passed": 9},
       cave={"source_portal_ground_center": [13.45, 11, 0], "source_front_direction": [0, -1, 0],
             "source_passage_axis": [0, 1, 0], "source_up": [0, 0, 1],
             "sampled_clear_width": 3.5, "sampled_clear_height": 4.2,
             "placement": "Apply the same separate socket-alignment transform to optional art and optional_cave colliders."},
       notes=["Low footing pads, core-sample racks, surface cables, loose ore and tiny trim are visual-only.",
              "No chamber-fill or portal backing boxes. Hopper panels preserve the open scoop.",
              "Exact primary tower rails collide; thin upper ties and booms are visual-only."])
