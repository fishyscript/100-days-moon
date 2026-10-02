"""Independently reimport each V3 GLB and audit the authored import contract."""

import json
import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parent
MANIFEST = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
NAMES = ("fractured_slab", "broad_boulder", "low_rim_shelf", "rubble_cluster")


def bounds(obj):
    points = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    return [[min(p[axis] for p in points) for axis in range(3)], [max(p[axis] for p in points) for axis in range(3)]]


def nearly_equal(actual, expected, tolerance=0.003):
    return all(abs(a - b) <= tolerance for a, b in zip(actual, expected))


def projection_audit(obj):
    """Each triangle must use one dominant-axis projection at 12 studs/tile."""
    mesh = obj.data
    uv = mesh.uv_layers.active.data
    checked = 0
    wrong = 0
    for face in mesh.polygons:
        checked += 1
        if not any(
            all(
                abs(uv[li].uv[0] - mesh.vertices[mesh.loops[li].vertex_index].co[axes[0]] / 12.0) < 0.001
                and abs(uv[li].uv[1] - mesh.vertices[mesh.loops[li].vertex_index].co[axes[1]] / 12.0) < 0.001
                for li in face.loop_indices
            )
            for axes in ((0, 1), (0, 2), (1, 2))
        ):
            wrong += 1
    return {"checked_triangles": checked, "mismatched_triangles": wrong}


def signed_volume(obj):
    """A closed mesh with outward-facing winding has positive signed volume."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    total = 0.0
    for triangle in mesh.loop_triangles:
        a, b, c = (obj.matrix_world @ mesh.vertices[index].co for index in triangle.vertices)
        total += a.dot(b.cross(c)) / 6.0
    return total


def main():
    results = {}
    for name in NAMES:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(ROOT / "exports" / f"{name}.glb"))
        meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
        visuals = [obj for obj in meshes if not obj.name.startswith("COLLIDER_")]
        colliders = [obj for obj in meshes if obj.name.startswith("COLLIDER_")]
        assert len(visuals) == 1, (name, "visual mesh count", [v.name for v in visuals])
        assert len(colliders) == (0 if name == "rubble_cluster" else 1), (name, "collider count")
        visual = visuals[0]
        visual_bounds = bounds(visual)
        source = MANIFEST[name]
        assert sum(len(poly.vertices) - 2 for poly in visual.data.polygons) == source["visual"]["triangles"]
        assert source["visual"]["triangles"] < 2000
        assert nearly_equal(visual_bounds[0], source["visual"]["bounds_min"])
        assert nearly_equal(visual_bounds[1], source["visual"]["bounds_max"])
        assert nearly_equal(visual_bounds[0], MANIFEST["v1_bounds_contract"][name]["visual"]["bounds_min"])
        assert nearly_equal(visual_bounds[1], MANIFEST["v1_bounds_contract"][name]["visual"]["bounds_max"])
        assert visual.data.uv_layers.active is not None
        assert len(visual.data.materials) == 1
        family = source["material_family"]
        images = {node.image.name.split(".")[0] for node in visual.data.materials[0].node_tree.nodes if node.type == "TEX_IMAGE" and node.image}
        expected_images = {f"{family}_{role}" for role in ("color", "normal", "roughness")}
        assert images == expected_images, (name, images)
        for node in visual.data.materials[0].node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image:
                assert node.image.packed_file is not None or node.image.filepath.startswith("//"), (name, node.image.name)
                assert list(node.image.size) == [1024, 1024]
        # Imported faces may be triangulated along a nonplanar source quad;
        # use the full corner check as diagnostic, with exact UV bounds below.
        uv_values = [uv.uv for uv in visual.data.uv_layers.active.data]
        assert all(math.isfinite(value) for uv in uv_values for value in uv)
        assert max(abs(value) for uv in uv_values for value in uv) < 2
        projection = projection_audit(visual)
        assert projection["mismatched_triangles"] == 0, (name, projection)
        volume = signed_volume(visual)
        assert volume > 0, (name, "inverted winding", volume)
        collider_report = None
        if colliders:
            collider = colliders[0]
            collider_bounds = bounds(collider)
            old = MANIFEST["v1_bounds_contract"][name]["collider"]
            assert nearly_equal(collider_bounds[0], old["bounds_min"])
            assert nearly_equal(collider_bounds[1], old["bounds_max"])
            assert sum(len(poly.vertices) - 2 for poly in collider.data.polygons) == 12
            collider_report = {"name": collider.name, "bounds": collider_bounds, "triangles": 12}
        results[name] = {
            "visual": visual.name,
            "visual_bounds": visual_bounds,
            "visual_triangles": source["visual"]["triangles"],
            "visual_mesh_count": 1,
            "uv_corners": len(uv_values),
            "projection": projection,
            "signed_volume": round(volume, 4),
            "material_images": sorted(images),
            "collider": collider_report,
        }
    (ROOT / "verification.json").write_text(json.dumps({"status": "PASS", "reimport": results}, indent=2), encoding="utf-8")
    print("PASS: independent GLB reimport, V1 bounds/colliders, triangles, UVs, and packed shared textures")


if __name__ == "__main__":
    main()
