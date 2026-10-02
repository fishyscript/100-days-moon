"""Round-trip the exported GLB samples in Blender and check import geometry."""

import json
import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parent
manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
v1 = json.loads((ROOT.parent / "manifest.json").read_text(encoding="utf-8"))
report = {}

for name in ("fractured_slab", "broad_boulder", "low_rim_shelf", "rubble_cluster"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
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
    minima = [min(vertex[axis] for vertex in coordinates) for axis in range(3)]
    maxima = [max(vertex[axis] for vertex in coordinates) for axis in range(3)]
    assert all(abs(minima[axis] - v1[name]["visual"]["bounds_min"][axis]) < 0.002 for axis in range(3)), f"{name}: V1 visual minimum changed"
    assert all(abs(maxima[axis] - v1[name]["visual"]["bounds_max"][axis]) < 0.002 for axis in range(3)), f"{name}: V1 visual maximum changed"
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
        for axis in range(3):
            assert abs(min(vertex[axis] for vertex in collider_coords) - v1[name]["collider"]["bounds_min"][axis]) < 0.002, f"{name}: V1 collider minimum changed"
            assert abs(max(vertex[axis] for vertex in collider_coords) - v1[name]["collider"]["bounds_max"][axis]) < 0.002, f"{name}: V1 collider maximum changed"
    materials = list(visual.data.materials)
    assert len(materials) == 1 and materials[0].use_nodes, f"{name}: material import changed"
    images = {node.image.name: node.image for node in materials[0].node_tree.nodes if node.type == "TEX_IMAGE"}
    family = "basalt" if name in ("broad_boulder", "rubble_cluster") else "bedrock"
    assert set(images) == {f"{family}_{kind}" for kind in ("color", "normal", "roughness")}, f"{name}: PBR image links changed"
    assert all(tuple(image.size) == (1024, 1024) and image.packed_file is not None for image in images.values()), f"{name}: texture missing from GLB"
    ratio = triangle_count / v1[name]["visual"]["triangles"]
    assert 1.45 <= ratio <= 2.5 and triangle_count <= 3200, f"{name}: mobile triangle budget drifted"
    report[name] = {"imported_visual_triangles": triangle_count, "v1_visual_triangles": v1[name]["visual"]["triangles"], "triangle_ratio": round(ratio, 3), "imported_visual_dimensions": [round(value, 4) for value in dimensions], "uv_layers": len(visual.data.uv_layers), "visual_meshes": len(visuals), "separate_colliders": len(colliders), "collider_envelope_matches_v1": True, "source_envelope_matches_v1": True, "packed_pbr_images": sorted(images), "minimum_z": round(minimum_z, 6)}

for family in ("regolith", "bedrock", "basalt"):
    for kind in ("color", "normal", "roughness"):
        image_path = ROOT.parent.parent.parent / "materials" / "lunar-terrain" / "detail-v2" / f"{family}_{kind}.png"
        assert image_path.is_file(), f"Missing shared V2 map: {image_path}"
        image = bpy.data.images.load(str(image_path), check_existing=True)
        assert tuple(image.size) == (1024, 1024), f"Wrong V2 map size: {image_path}"

(ROOT / "verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
print("Lunar geology GLB round-trip PASS")
