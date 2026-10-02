"""Independent Blender 4.4 fresh-import geometry and texture audit.

Run: blender --background --python validate.py
This script never reuses authoring meshes to validate an export. Boundary edges
are diagnostic only: raised markings may intentionally contain open geometry.
"""

import hashlib
import json
import math
import traceback
from pathlib import Path

import bmesh
import bpy


OUT = Path(__file__).resolve().parent
NAMES = (
    "Ration_Bar",
    "Dried_Fruit_Pouch",
    "Cracker_Pack",
    "Protein_Tin",
    "Nutrient_Paste_Tube",
    "Expedition_Meal_Tray",
)
BOUNDS_TOLERANCE = 0.0001
BOTTOM_TOLERANCE = 0.0001
AREA_THRESHOLD = 1e-10
PALETTE_ORDER = (
    "ivory", "sage", "sand", "orange", "yellow", "cyan", "blue",
    "steel", "charcoal", "ink", "foil", "brown", "cream", "red",
)
UV_TOLERANCE = 0.00001
FAILURES = []
RESULT = {
    "blender_version": bpy.app.version_string,
    "validation_scope": "Offline fresh Blender imports and editable source audit; no Roblox runtime proof.",
    "files": {},
    "comparisons": {},
    "hashes_sha256": {},
}


def fail(message):
    FAILURES.append(message)


def finite(values):
    return all(math.isfinite(float(value)) for value in values)


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def image_audit(image, export_path):
    packed_at_import = bool(image.packed_file or image.packed_files)
    embedded_fbx = False
    if export_path.suffix.lower() == ".fbx":
        # FBX imports may extract embedded PNGs to .fbm instead of marking the
        # loaded image packed. Check the complete PNG payload in the FBX itself.
        palette_bytes = (OUT / "FoodPalette.png").read_bytes()
        embedded_fbx = palette_bytes in export_path.read_bytes()
    pixels_readable = False
    pixel_finite = False
    pixel_count = 0
    try:
        pixel_count = len(image.pixels)
        pixels_readable = pixel_count > 0 and image.has_data
        pixel_finite = finite(image.pixels[:])
    except Exception:
        pass
    # Pack only after original embedding has been recorded. This verifies that
    # the resolved image is genuinely available, without masking missing embeds.
    if pixels_readable and not packed_at_import:
        try:
            image.pack()
        except Exception:
            pass
    return {
        "name": image.name,
        "filepath": image.filepath,
        "size": list(image.size),
        "pixels_readable": pixels_readable,
        "pixels_finite": pixel_finite,
        "pixel_count": pixel_count,
        "packed_at_import": packed_at_import,
        "embedded_png_payload_in_fbx": embedded_fbx,
        "packed_after_resolution": bool(image.packed_file or image.packed_files),
    }


def mesh_audit(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    world_points = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]
    triangles = list(mesh.loop_triangles)
    bad_triangles = 0
    bad_triangle_examples = []
    min_area = math.inf
    for triangle in triangles:
        a, b, c = (world_points[index] for index in triangle.vertices)
        area = (b - a).cross(c - a).length * 0.5
        min_area = min(min_area, area)
        if not math.isfinite(area) or area <= AREA_THRESHOLD:
            bad_triangles += 1
            if len(bad_triangle_examples) < 5:
                bad_triangle_examples.append({"triangle": triangle.index, "material_index": triangle.material_index, "area": area, "vertices_world": [list(point) for point in (a, b, c)]})
    uv = mesh.uv_layers.active
    uv_values = [tuple(entry.uv) for entry in uv.data] if uv else []
    palette_uv_mismatches = 0
    palette_uv_examples = []
    unrecognized_materials = set()
    for polygon in mesh.polygons:
        material = mesh.materials[polygon.material_index] if polygon.material_index < len(mesh.materials) else None
        material_name = material.name if material else "<missing>"
        color = material_name.removeprefix("Food_")
        if color not in PALETTE_ORDER:
            unrecognized_materials.add(material_name)
            continue
        expected_uv = ((PALETTE_ORDER.index(color) + 0.5) / 16, 0.5)
        for loop_index in polygon.loop_indices:
            actual_uv = tuple(uv.data[loop_index].uv) if uv else None
            if actual_uv is None or not finite(actual_uv) or max(abs(actual_uv[axis] - expected_uv[axis]) for axis in (0, 1)) > UV_TOLERANCE:
                palette_uv_mismatches += 1
                if len(palette_uv_examples) < 5:
                    palette_uv_examples.append({"material": material_name, "loop": loop_index, "expected": expected_uv, "actual": actual_uv})
    invalid_material_faces = sum(
        polygon.material_index >= len(mesh.materials)
        or mesh.materials[polygon.material_index] is None
        for polygon in mesh.polygons
    )
    bm = bmesh.new()
    bm.from_mesh(mesh)
    boundary = sum(edge.is_boundary for edge in bm.edges)
    nonmanifold = sum(not edge.is_manifold and not edge.is_boundary for edge in bm.edges)
    bm.free()
    return {
        "name": obj.name,
        "vertices": len(mesh.vertices),
        "triangles": len(triangles),
        "bounds": {
            "min": [min(point[axis] for point in world_points) for axis in range(3)] if world_points else [],
            "max": [max(point[axis] for point in world_points) for axis in range(3)] if world_points else [],
        },
        "origin_world": list(obj.matrix_world.translation),
        "nonfinite_vertices": sum(not finite(point) for point in world_points),
        "nonfinite_normals": sum(not finite(vertex.normal) for vertex in mesh.vertices)
        + sum(not finite(polygon.normal) for polygon in mesh.polygons)
        + sum(not finite(triangle.normal) for triangle in triangles),
        "degenerate_triangles": bad_triangles,
        "degenerate_triangle_examples": bad_triangle_examples,
        "minimum_triangle_area": min_area if triangles else None,
        "uv_layers": len(mesh.uv_layers),
        "uv_loop_count": len(uv_values),
        "uv_finite": bool(uv_values) and all(finite(value) for value in uv_values),
        "uv_unique_coordinates": len({tuple(round(component, 7) for component in value) for value in uv_values}),
        "palette_uv_mismatches": palette_uv_mismatches,
        "palette_uv_mismatch_examples": palette_uv_examples,
        "unrecognized_palette_materials": sorted(unrecognized_materials),
        "material_slots": [material.name if material else None for material in mesh.materials],
        "invalid_material_faces": invalid_material_faces,
        "boundary_edges_diagnostic": boundary,
        "nonmanifold_edges_diagnostic": nonmanifold,
    }


def inspect_scene(path, objects=None):
    meshes = [obj for obj in (objects if objects is not None else bpy.context.scene.objects) if obj.type == "MESH"]
    rows = [mesh_audit(obj) for obj in meshes]
    images = {}
    missing_textures = []
    untextured_materials = []
    disconnected_palette_materials = []
    for obj in meshes:
        for material in obj.data.materials:
            if not material:
                continue
            nodes = material.node_tree.nodes if material.use_nodes and material.node_tree else []
            texture_nodes = [node for node in nodes if node.type == "TEX_IMAGE"]
            if not texture_nodes:
                untextured_materials.append(material.name)
            links = list(material.node_tree.links) if material.node_tree else []
            color_shaders = {
                link.to_node for link in links
                if link.from_node in texture_nodes and link.to_socket.name == "Base Color"
            }
            if not any(link.from_node in color_shaders and link.to_node.type == "OUTPUT_MATERIAL" and link.to_socket.name == "Surface" for link in links):
                disconnected_palette_materials.append(material.name)
            for node in texture_nodes:
                if node.image is None:
                    missing_textures.append(material.name)
                elif node.image.name not in images:
                    images[node.image.name] = image_audit(node.image, path)
    bounds = {
        key: [function(row["bounds"][key][axis] for row in rows if row["bounds"][key]) for axis in range(3)]
        for key, function in (("min", min), ("max", max))
    } if rows and all(row["vertices"] for row in rows) else {"min": [], "max": []}
    return {
        "objects": len(meshes),
        "triangles": sum(row["triangles"] for row in rows),
        "bounds": bounds,
        "meshes": rows,
        "images": list(images.values()),
        "missing_texture_images": sorted(set(missing_textures)),
        "untextured_materials": sorted(set(untextured_materials)),
        "disconnected_palette_materials": sorted(set(disconnected_palette_materials)),
    }


def check_integrity(label, audit):
    if not audit["objects"] or not audit["triangles"]:
        fail(label + ": empty mesh export")
    for row in audit["meshes"]:
        prefix = label + "/" + row["name"]
        for key in ("nonfinite_vertices", "nonfinite_normals", "degenerate_triangles", "invalid_material_faces"):
            if row[key]:
                fail(prefix + ": " + key + "=" + str(row[key]))
        # Palette UVs intentionally map every face of a solid-colored editable
        # component onto one atlas texel. Unique coordinate count is diagnostic.
        if not row["uv_finite"] or row["uv_loop_count"] == 0:
            fail(prefix + ": missing or unusable UVs")
        if row["palette_uv_mismatches"] or row["unrecognized_palette_materials"]:
            fail(prefix + ": palette UV/material mismatch")
        if not row["material_slots"] or any(value is None for value in row["material_slots"]):
            fail(prefix + ": missing material assignment")
    if audit["missing_texture_images"] or audit["untextured_materials"] or audit["disconnected_palette_materials"] or not audit["images"]:
        fail(label + ": shared palette texture missing from materials")
    if len(audit["images"]) != 1:
        fail(label + ": materials do not share exactly one palette image")
    for image in audit["images"]:
        if image["size"] != [256, 16] or not image["pixels_readable"] or not image["pixels_finite"]:
            fail(label + ": invalid or unresolved palette " + image["name"])
        if not image["packed_at_import"] and not image["embedded_png_payload_in_fbx"]:
            fail(label + ": texture not embedded " + image["name"])
        if not image["packed_after_resolution"]:
            fail(label + ": resolved texture cannot be packed " + image["name"])


def bounds_difference(left, right):
    if any(len(value[key]) != 3 for value in (left, right) for key in ("min", "max")):
        return None
    return max(abs(left[key][axis] - right[key][axis]) for key in ("min", "max") for axis in range(3))


def fresh_import(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.suffix == ".glb":
        bpy.ops.import_scene.gltf(filepath=str(path))
    else:
        bpy.ops.import_scene.fbx(filepath=str(path))
    audit = inspect_scene(path)
    check_integrity(path.name, audit)
    RESULT["files"][path.name] = audit
    return audit


def run():
    report_path = OUT / "mesh-report.json"
    source = json.loads(report_path.read_text(encoding="utf-8"))
    items = source["items"]
    if isinstance(items, list):
        items = {item["name"]: item for item in items}
    if set(items) != set(NAMES):
        fail("mesh-report.json: exact six item names required")
    for name in NAMES:
        expected = items[name]
        pair = {}
        for suffix in ("glb", "fbx"):
            path = OUT / (name + "." + suffix)
            try:
                audit = fresh_import(path)
                pair[suffix] = audit
                if audit["objects"] != expected["objects"] or audit["triangles"] != expected["triangles"]:
                    fail(path.name + ": counts differ from authoring report")
                if audit["objects"] != 1:
                    fail(path.name + ": expected one pickup mesh with material slots")
                if audit["triangles"] >= 5000:
                    fail(path.name + ": exceeds 4999 triangle limit")
                difference = bounds_difference(audit["bounds"], expected["bounds"])
                if difference is None or difference > BOUNDS_TOLERANCE:
                    fail(path.name + ": bounds differ from authoring report")
                bounds = audit["bounds"]
                if len(bounds["min"]) == 3:
                    if abs(bounds["min"][2]) > BOTTOM_TOLERANCE:
                        fail(path.name + ": bottom is not Z=0")
                    if max(abs((bounds["min"][axis] + bounds["max"][axis]) * 0.5) for axis in (0, 1)) > BOTTOM_TOLERANCE:
                        fail(path.name + ": ground anchor is not horizontally centered")
                for row in audit["meshes"]:
                    if max(abs(value) for value in row["origin_world"]) > BOTTOM_TOLERANCE:
                        fail(path.name + ": mesh origin is not at ground anchor")
                if [row["name"] for row in audit["meshes"]] != [name]:
                    fail(path.name + ": imported item name mismatch")
            except Exception as error:
                fail(path.name + ": import/audit failed: " + str(error))
        if len(pair) == 2:
            difference = bounds_difference(pair["glb"]["bounds"], pair["fbx"]["bounds"])
            RESULT["comparisons"][name] = {"glb_fbx_bounds_max_abs_difference": difference}
            if difference is None or difference > BOUNDS_TOLERANCE:
                fail(name + ": GLB/FBX bounds mismatch")
            if pair["glb"]["triangles"] != pair["fbx"]["triangles"]:
                fail(name + ": GLB/FBX triangle count mismatch")
    path = OUT / "Outcrop_Food_Resources.glb"
    try:
        combined = fresh_import(path)
        if combined["objects"] != 6 or {row["name"] for row in combined["meshes"]} != set(NAMES):
            fail(path.name + ": combined item names/count incorrect")
        if combined["triangles"] != sum(items[name]["triangles"] for name in NAMES):
            fail(path.name + ": combined triangle sum mismatch")
        for row in combined["meshes"]:
            if row["name"] in items and row["triangles"] != items[row["name"]]["triangles"]:
                fail(path.name + ": item triangle mismatch for " + row["name"])
            if row["name"] in items:
                expected = items[row["name"]]
                offset = expected["gallery_offset"]
                shifted_bounds = {
                    key: [expected["bounds"][key][axis] + offset[axis] for axis in range(3)]
                    for key in ("min", "max")
                }
                difference = bounds_difference(row["bounds"], shifted_bounds)
                if difference is None or difference > BOUNDS_TOLERANCE:
                    fail(path.name + ": layout bounds mismatch for " + row["name"])
                if max(abs(row["origin_world"][axis] - offset[axis]) for axis in range(3)) > BOTTOM_TOLERANCE:
                    fail(path.name + ": layout pivot mismatch for " + row["name"])
    except Exception as error:
        fail(path.name + ": import/audit failed: " + str(error))
    # Opening the editable file is a separate audit, after every fresh import.
    path = OUT / "Outcrop_Food_Resources.blend"
    try:
        bpy.ops.wm.open_mainfile(filepath=str(path))
        art_objects = [obj for obj in bpy.context.scene.objects if any(collection.name.startswith("ART_") for collection in obj.users_collection)]
        source_audit = inspect_scene(path, art_objects)
        RESULT["editable_source"] = source_audit
        check_integrity(path.name, source_audit)
        if source_audit["objects"] <= 6:
            fail(path.name + ": editable component meshes were not retained")
        for name in NAMES:
            collection = bpy.data.collections.get("ART_" + name)
            parts = [obj for obj in collection.objects if obj.type == "MESH"] if collection else []
            if len(parts) != items[name]["editable_parts"]:
                fail(path.name + ": editable part count mismatch for " + name)
            root = bpy.data.objects.get(name + "_Root")
            if not root or any(obj.parent != root for obj in parts):
                fail(path.name + ": missing editable root hierarchy for " + name)
    except Exception as error:
        fail(path.name + ": editable source audit failed: " + str(error))
    required = [OUT / (name + "." + suffix) for name in NAMES for suffix in ("glb", "fbx")]
    required.extend([OUT / "Outcrop_Food_Resources.glb", path, OUT / "FoodPalette.png", report_path])
    for path in required:
        if path.is_file():
            RESULT["hashes_sha256"][path.name] = sha256(path)
        else:
            fail(path.name + ": missing artifact")


def json_safe(value):
    """Keep a readable failure report even when damaged geometry contains NaN."""
    if isinstance(value, float) and not math.isfinite(value):
        return str(value)
    if isinstance(value, dict):
        return {key: json_safe(entry) for key, entry in value.items()}
    if isinstance(value, (list, tuple)):
        return [json_safe(entry) for entry in value]
    return value


try:
    run()
except Exception as error:
    fail("Validator error: " + str(error))
    RESULT["exception_traceback"] = traceback.format_exc()
RESULT["failures"] = FAILURES
RESULT["status"] = "FAIL" if FAILURES else "PASS"
(OUT / "validation.json").write_text(json.dumps(json_safe(RESULT), indent=2, allow_nan=False), encoding="utf-8")
print("FOOD_VALIDATION", RESULT["status"], json.dumps(FAILURES), flush=True)
if FAILURES:
    raise SystemExit(1)
