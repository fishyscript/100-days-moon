"""Reimport all independent chunk-4 geology GLBs and audit production contracts."""

import json
import math
from pathlib import Path

import bpy


HERE = Path(__file__).resolve().parent
MANIFEST = json.loads((HERE / "manifest.json").read_text(encoding="utf-8"))


def bounds(obj):
    coords = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    low = [min(point[axis] for point in coords) for axis in range(3)]
    high = [max(point[axis] for point in coords) for axis in range(3)]
    return low, high


def projection_check(obj):
    mesh = obj.data
    uv = mesh.uv_layers.active.data
    checked = 0
    for face in mesh.polygons:
        checked += 1
        assert any(all(abs(uv[li].uv[0] - mesh.vertices[mesh.loops[li].vertex_index].co[axes[0]] / 12) <= 0.001
                       and abs(uv[li].uv[1] - mesh.vertices[mesh.loops[li].vertex_index].co[axes[1]] / 12) <= 0.001
                       for li in face.loop_indices)
                   for axes in ((0, 1), (0, 2), (1, 2))), (obj.name, face.index)
    return checked


def signed_volume(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    volume = 0.0
    for tri in mesh.loop_triangles:
        a, b, c = (obj.matrix_world @ mesh.vertices[index].co for index in tri.vertices)
        volume += a.dot(b.cross(c)) / 6
    return volume


def nearly_equal(a, b, tolerance=0.004):
    return all(abs(x - y) <= tolerance for x, y in zip(a, b))


def main():
    results = []
    for entry in MANIFEST["assets"]:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(HERE / entry["visualGLB"]))
        meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
        assert len(meshes) == 1, (entry["name"], [obj.name for obj in meshes])
        visual = meshes[0]
        source = entry["visual"]
        low, high = bounds(visual)
        assert nearly_equal(low, source["boundsMinBlender"]), (entry["name"], low)
        assert nearly_equal(high, source["boundsMaxBlender"]), (entry["name"], high)
        assert abs(low[2]) <= 0.004, (entry["name"], "base above ground", low[2])
        dimensions = (high[0] - low[0], high[2] - low[2], high[1] - low[1])
        assert nearly_equal(dimensions, source["dimensionsRoblox"])
        tris = sum(len(poly.vertices) - 2 for poly in visual.data.polygons)
        assert tris == source["triangles"] and tris <= 1000
        assert visual.data.uv_layers.active is not None
        projected = projection_check(visual)
        assert signed_volume(visual) > 0, (entry["name"], "inverted normals")
        assert len(visual.data.materials) == 1
        material = visual.data.materials[0]
        images = {node.image.name.split(".")[0] for node in material.node_tree.nodes
                  if node.type == "TEX_IMAGE" and node.image is not None}
        expected = {f'{entry["LunarMaterialFamily"]}_{role}' for role in ("color", "normal", "roughness")}
        assert images == expected, (entry["name"], images, expected)
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None:
                assert list(node.image.size) == [1024, 1024]
                assert node.image.packed_file is not None or node.image.filepath.startswith("//")
        collider = None
        if "referenceColliderGLB" in entry:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            bpy.ops.import_scene.gltf(filepath=str(HERE / entry["referenceColliderGLB"]))
            colliders = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
            assert len(colliders) == 1 and colliders[0].name.startswith("COLLIDER_")
            collider = colliders[0]
            assert sum(len(poly.vertices) - 2 for poly in collider.data.polygons) == 12
            low_c, _ = bounds(collider)
            assert low_c[2] >= -0.004, (entry["name"], "collider below base", low_c)
        results.append({"name": entry["name"], "category": entry["category"],
                        "triangles": tris, "uvFacesChecked": projected,
                        "materialFamily": entry["LunarMaterialFamily"],
                        "dimensionsRoblox": [round(v, 4) for v in dimensions],
                        "colliderReference": collider.name if collider else None})
    assert len(results) == 12
    assert sum(item["triangles"] for item in results) == MANIFEST["totalVisualTriangles"]
    report = {"status": "PASS", "assetsVerified": len(results), "totalVisualTriangles": MANIFEST["totalVisualTriangles"],
              "tileStuds": MANIFEST["tileStuds"], "reimport": results}
    (HERE / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("PASS 12 GLB reimports; bounds, one visual, UV/normal/material/triangles, separate collider references")


if __name__ == "__main__":
    main()
