"""Round-trip the exported GLB samples in Blender and check import geometry."""

import json
import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parent
manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
report = {}

for name in ("fractured_slab", "broad_boulder", "low_rim_shelf", "rubble_cluster"):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / manifest[name]["glb"]))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    visuals = [obj for obj in meshes if not obj.name.startswith("COLLIDER_")]
    colliders = [obj for obj in meshes if obj.name.startswith("COLLIDER_")]
    assert len(visuals) == 1, f"{name}: expected one visual mesh, found {len(visuals)}"
    assert len(colliders) == (0 if name == "rubble_cluster" else 1), f"{name}: collider separation failed"
    visual = visuals[0]
    visual.data.calc_loop_triangles()
    triangle_count = len(visual.data.loop_triangles)
    assert triangle_count == manifest[name]["visual"]["triangles"], f"{name}: triangle count changed"
    assert len(visual.data.uv_layers) > 0, f"{name}: UVs missing"
    coordinates = [visual.matrix_world @ vertex.co for vertex in visual.data.vertices]
    minimum_z = min(vertex.z for vertex in coordinates)
    assert abs(minimum_z) < 0.001, f"{name}: base is not at Blender Z=0"
    dimensions = [max(vertex[axis] for vertex in coordinates) - min(vertex[axis] for vertex in coordinates) for axis in range(3)]
    expected = manifest[name]["visual"]["dimensions"]
    assert all(abs(dimensions[axis] - expected[axis]) < 0.002 for axis in range(3)), f"{name}: bounds changed"
    assert all(math.isfinite(value) for vertex in coordinates for value in vertex), f"{name}: non-finite vertex"
    for triangle in visual.data.loop_triangles:
        a, b, c = (coordinates[index] for index in triangle.vertices)
        assert (b - a).cross(c - a).length > 1e-8, f"{name}: degenerate triangle"
    if colliders:
        collider_coords = [colliders[0].matrix_world @ vertex.co for vertex in colliders[0].data.vertices]
        assert abs(min(vertex.z for vertex in collider_coords)) < 0.001, f"{name}: collider base is not at Z=0"
    report[name] = {"imported_visual_triangles": triangle_count, "imported_visual_dimensions": [round(value, 4) for value in dimensions], "uv_layers": len(visual.data.uv_layers), "separate_colliders": len(colliders), "minimum_z": round(minimum_z, 6)}

(ROOT / "verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
print("Lunar geology GLB round-trip PASS")
