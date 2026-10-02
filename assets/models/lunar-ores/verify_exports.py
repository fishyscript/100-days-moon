"""Independently reimport specimen exports and verify mesh, UV and scale contracts.

Run with Blender 4.4: blender --background --python verify_exports.py
This verifies source/export integrity, not Roblox Studio import or runtime mining.
"""

import bpy
import json
import math
from pathlib import Path
from mathutils import Vector


OUT = Path(__file__).resolve().parent
REPORT = json.loads((OUT / "mesh_report.json").read_text(encoding="utf-8"))
RESULTS = {"status": "running", "checks": {}, "studio_verified": False, "runtime_verified": False}


def bounds(objects):
    points = [obj.matrix_world @ Vector(corner) for obj in objects for corner in obj.bound_box]
    return {axis: [min(p[index] for p in points), max(p[index] for p in points)] for index, axis in enumerate("XYZ")}


def assert_bounds(actual, expected, label):
    for axis in "XYZ":
        for value, target in zip(actual[axis], expected[axis]):
            assert abs(value - target) < 0.025, f"{label}: {axis} bound {value:.4f} != {target:.4f}"


def validate_meshes(meshes, expected_count, expected_tris, label, require_material=True):
    assert len(meshes) == expected_count, f"{label}: mesh count {len(meshes)} != {expected_count}"
    total = 0
    for obj in meshes:
        mesh = obj.data
        mesh.calc_loop_triangles()
        assert len(mesh.uv_layers) >= 1, f"{label}: {obj.name} lacks UVs"
        if require_material:
            assert mesh.materials, f"{label}: {obj.name} lacks material"
        assert all(math.isfinite(component) for vertex in mesh.vertices for component in vertex.co), f"{label}: nonfinite vertex"
        uv = mesh.uv_layers.active
        for corner in uv.data:
            assert all(math.isfinite(component) and -0.001 <= component <= 1.001 for component in corner.uv), f"{label}: bad UV"
        for triangle in mesh.loop_triangles:
            length = triangle.normal.length
            assert 0.99 <= length <= 1.01, f"{label}: invalid triangle normal in {obj.name}"
        total += len(mesh.loop_triangles)
    assert total == expected_tris, f"{label}: triangle count {total} != {expected_tris}"
    return total


def import_file(path, extension):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if extension == "glb":
        bpy.ops.import_scene.gltf(filepath=str(path))
    elif extension == "fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    else:
        bpy.ops.wm.obj_import(filepath=str(path))
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def verify_meshjson(spec):
    path = OUT / spec["source"].replace(".blend", ".meshjson")
    data = json.loads(path.read_text(encoding="utf-8"))
    assert data["schema"] == "lunar_ore_specimen_mesh_v1"
    assert {group["group"] for group in data["meshes"]} == {"HOST", "MINERAL"}
    triangle_count = 0
    for group in data["meshes"]:
        vertices = group["positions_xyz_blender_z_up"]
        roblox = group["positions_xyz_roblox_y_up"]
        triangles = group["triangles"]
        assert len(vertices) == len(roblox)
        assert len(triangles) == len(group["corner_uvs_blender"]) == len(group["corner_normals_xyz_roblox_y_up"])
        for position, converted in zip(vertices, roblox):
            assert all(math.isfinite(value) for value in position + converted)
            assert all(abs(a - b) < 1e-5 for a, b in zip(converted, (position[0], position[2], -position[1])))
        for triangle, uvs, normals in zip(triangles, group["corner_uvs_blender"], group["corner_normals_xyz_roblox_y_up"]):
            assert len(triangle) == len(uvs) == len(normals) == 3
            assert all(0 <= index < len(vertices) for index in triangle)
            assert all(math.isfinite(component) and -0.001 <= component <= 1.001 for uv in uvs for component in uv)
            assert all(0.99 <= math.sqrt(sum(component * component for component in normal)) <= 1.01 for normal in normals)
        triangle_count += len(triangles)
    assert triangle_count == spec["triangle_count"]
    return triangle_count


for spec in REPORT["specimens"]:
    kind = spec["kind"]
    assert verify_meshjson(spec) == spec["triangle_count"]
    for extension in ("glb", "fbx", "obj"):
        visual_path = OUT / spec["visual_exports"][("glb", "fbx", "obj").index(extension)]
        meshes = import_file(visual_path, extension)
        tris = validate_meshes(meshes, len(spec["visual_objects"]), spec["triangle_count"], f"{kind} visual {extension}")
        assert_bounds(bounds(meshes), spec["visual_bounds_blender_z_up"], f"{kind} visual {extension}")
        RESULTS["checks"][f"{kind}_visual_{extension}"] = {"passed": True, "mesh_count": len(meshes), "triangles": tris}
        collider_path = OUT / spec["collider_exports"][("glb", "fbx", "obj").index(extension)]
        meshes = import_file(collider_path, extension)
        validate_meshes(meshes, 1, 12, f"{kind} collider {extension}", require_material=False)
        assert_bounds(bounds(meshes), spec["collider_bounds_blender_z_up"], f"{kind} collider {extension}")
        RESULTS["checks"][f"{kind}_collider_{extension}"] = {"passed": True, "mesh_count": 1, "triangles": 12}
    print("SPECIMEN_ROUNDTRIP_PASS", kind, flush=True)

RESULTS["status"] = "passed"
(OUT / "verification.json").write_text(json.dumps(RESULTS, indent=2), encoding="utf-8")
print("ALL_SPECIMENS_VERIFIED", flush=True)
