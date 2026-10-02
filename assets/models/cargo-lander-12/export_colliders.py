"""Export curated oriented box proxies from the saved editable lander.

Run only after build_lander.py has finished writing the scene:
    blender --background Selene_Cargo_12.blend --python-exit-code 1 --python export_colliders.py

Reads the loaded .blend without changing its geometry or saving the scene.
Writes collider-manifest.json beside this script. Non-box nose geometry is
deliberately excluded; an explicit nose proxy may be added during integration.
"""

import json
import math
import re
from collections import Counter
from itertools import product
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parent
EXPECTED_BLEND = OUT / "Selene_Cargo_12.blend"
OUTPUT = OUT / "collider-manifest.json"
MAX_COLLIDERS = 45
TOLERANCE = 1e-5

# Exact base names are curated within exact source collections. Blender adds
# numeric suffixes to repeated names; no general substring matching is used.
CURATED = {
    "Hull_Deck": {
        "Keel and underfloor": 1,
        "Cargo floor": 1,
        "Crushed landing shoe": 4,
    },
    "Hull_PortPanels": {
        "Lower impact chine": 2,
        "Port white plating": 2,
        "Port roof shoulder": 2,
        "Cargo opening lintel": 1,
        "Side hatch bright jamb": 2,
        "Side threshold": 1,
    },
    "Hull_StarboardPanels": {
        "Starboard lower chine": 2,
        "Starboard plating": 2,
        "Starboard shoulder": 2,
    },
    "Hull_RemovableRoof": {
        "Aft crown panel": 1,
        "Fore crown panel": 1,
    },
    "Cockpit_Nose": {
        "Interior flight bulkhead": 1,
    },
    "Ramp_Access": {
        "Rear boarding ramp": 1,
        "Side access deck": 1,
    },
    "Cargo_Freight": {
        "Freight_01_Medical_Body": 1,
        "Freight_01_Medical_SealedLid": 1,
        "Freight_02_Industrial_Body": 1,
        "Freight_02_Industrial_SealedLid": 1,
        "Freight_03_Power_Body": 1,
        "Freight_03_Power_SealedLid": 1,
        "Freight_04_Tipped_Body": 1,
        "Freight_04_Tipped_SealedLid": 1,
    },
    "Interior_LifeSupport": {
        "FoldedSeat_01_WallFrame": 1,
        "FoldedSeat_02_WallFrame": 1,
        "FoldedSeat_01_FoldedSeatPan": 1,
        "FoldedSeat_02_FoldedSeatPan": 1,
        "FirstAidLocker_Cabinet": 1,
        "LowStorage_Base": 1,
        "LowStorage_Top": 1,
    },
}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def base_name(name):
    return re.sub(r"\.\d{3,}$", "", name)


def finite_vector(vector, label):
    require(all(math.isfinite(component) for component in vector), f"{label} is not finite")


def extract_box(obj, collection_name):
    require(obj.type == "MESH", f"{obj.name}: selected collider source is not a mesh")
    data = obj.data
    require(len(data.vertices) == 8 and len(data.polygons) == 6
            and all(len(polygon.vertices) == 4 for polygon in data.polygons),
            f"{obj.name}: expected an unapplied cube mesh; review curated geometry before export")

    lower = Vector([min(vertex.co[index] for vertex in data.vertices) for index in range(3)])
    upper = Vector([max(vertex.co[index] for vertex in data.vertices) for index in range(3)])
    local_size = upper - lower
    finite_vector(local_size, obj.name + " local size")
    require(min(local_size) > 0, f"{obj.name}: degenerate box dimensions")
    for vertex in data.vertices:
        for axis in range(3):
            require(min(abs(vertex.co[axis] - lower[axis]),
                        abs(vertex.co[axis] - upper[axis])) < TOLERANCE,
                    f"{obj.name}: source vertices no longer form an axis-aligned local box")

    matrix = obj.matrix_world.copy()
    columns = [matrix.to_3x3().col[index].copy() for index in range(3)]
    require(all(column.length > TOLERANCE for column in columns),
            f"{obj.name}: zero world scale")
    axes = [column.normalized() for column in columns]
    for first in range(3):
        for second in range(first + 1, 3):
            require(abs(axes[first].dot(axes[second])) < TOLERANCE,
                    f"{obj.name}: sheared world transform cannot be represented by an oriented box")
    _, quaternion, scale = matrix.decompose()
    rotation = quaternion.to_matrix()
    center = matrix @ ((lower + upper) * 0.5)
    size = Vector([local_size[index] * abs(scale[index]) for index in range(3)])
    finite_vector(center, obj.name + " center")
    finite_vector(size, obj.name + " world size")
    require(min(size) > 0, f"{obj.name}: invalid decomposed dimensions")
    finite_vector([value for row in rotation for value in row], obj.name + " rotation")

    corners = [center + rotation @ Vector([sign[index] * size[index] * 0.5 for index in range(3)])
               for sign in product((-1, 1), repeat=3)]
    record = {
        "name": obj.name,
        "source_collection": collection_name,
        "center": list(center),
        "size": list(size),
        "rotation3x3": [list(row) for row in rotation],
    }
    return record, corners


require(bpy.data.filepath, "Load the completed Selene_Cargo_12.blend before running this script")
require(Path(bpy.data.filepath).resolve() == EXPECTED_BLEND.resolve(),
        f"Expected {EXPECTED_BLEND}, got {bpy.data.filepath}")
bpy.context.view_layer.update()
records = []
all_corners = []
collection_counts = {}
for collection_name, expected_counts in CURATED.items():
    collection = bpy.data.collections.get(collection_name)
    require(collection is not None, f"Missing source collection {collection_name!r}")
    sources = sorted((obj for obj in collection.objects if base_name(obj.name) in expected_counts),
                     key=lambda obj: obj.name)
    actual_counts = Counter(base_name(obj.name) for obj in sources)
    require(dict(actual_counts) == expected_counts,
            f"{collection_name}: curated source mismatch; expected {expected_counts}, got {dict(actual_counts)}")
    collection_counts[collection_name] = len(sources)
    for source in sources:
        record, corners = extract_box(source, collection_name)
        records.append(record)
        all_corners.extend(corners)

require(0 < len(records) <= MAX_COLLIDERS,
        f"Curated collider count {len(records)} exceeds the {MAX_COLLIDERS}-box budget")
require(len({record['name'] for record in records}) == len(records), "Duplicate collider record names")
report = {
    "asset": "Selene Cargo 12",
    "source_blend": EXPECTED_BLEND.name,
    "blender": bpy.app.version_string,
    "coordinate_system": "Blender world coordinates, Z up; no Roblox transform or scale applied",
    "rotation_convention": "row-major 3x3; world point = center + rotation3x3 * local offset",
    "size_definition": "unmodified box mesh bounds multiplied by absolute decomposed world scale",
    "bevel_policy": "unbeveled box envelope conservatively contains each beveled source",
    "count": len(records),
    "maximum_count": MAX_COLLIDERS,
    "source_collection_counts": collection_counts,
    "bounds_blender_world": {
        axis: [min(corner[index] for corner in all_corners), max(corner[index] for corner in all_corners)]
        for index, axis in enumerate("XYZ")
    },
    "excluded": [
        "presentation geometry", "text", "thin decorative rails and cleats", "radiator blades",
        "cables", "torn non-box panels", "convex cockpit nose shell", "engine cylinders and exhausts",
        "loose salvage dressing",
    ],
    "manual_followup": "Nose and engine hulls are excluded; add deliberate simple proxies only if needed, preserving open access.",
    "colliders": records,
}
OUTPUT.write_text(json.dumps(report, indent=2, allow_nan=False), encoding="utf-8")
print("COLLISION_MANIFEST_EXPORTED", json.dumps({
    "file": str(OUTPUT), "count": len(records), "collections": collection_counts,
}), flush=True)
