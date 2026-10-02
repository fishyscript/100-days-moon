"""Independently reimport the 57-prototype Studio package in Blender 4.4."""

import hashlib
import json
import math
from pathlib import Path

import bpy


HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[2]
GEO = ASSETS / "models" / "lunar-geology" / "chunk4"
ORE = ASSETS / "models" / "lunar-ores" / "chunk4"
BUNDLE = json.loads((HERE / "manifest.json").read_text(encoding="utf-8"))
GEO_MANIFEST = json.loads((GEO / "manifest.json").read_text(encoding="utf-8"))
ORE_MANIFEST = json.loads((ORE / "manifest.json").read_text(encoding="utf-8"))


def close(a, b, tolerance=0.005):
    return all(abs(x - y) <= tolerance for x, y in zip(a, b))


def local_points(root, part):
    inverse = root.matrix_world.inverted()
    return [inverse @ part.matrix_world @ vertex.co for vertex in part.data.vertices]


def bounds(points):
    return [(min(p[axis] for p in points), max(p[axis] for p in points)) for axis in range(3)]


def triangle_count(part):
    return sum(len(face.vertices) - 2 for face in part.data.polygons)


def uv_signature(part):
    layer = part.data.uv_layers.active
    assert layer is not None, (part.name, "missing UV0")
    pairs = []
    for loop in layer.data:
        pair = (round(loop.uv[0], 4), round(loop.uv[1], 4))
        assert all(math.isfinite(v) for v in pair)
        pairs.append(pair)
    pairs.sort()
    return hashlib.sha256(repr(pairs).encode("utf-8")).hexdigest(), len(pairs)


def source_ore_uvs():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ORE / "LunarOreChunk4_All45.glb"))
    signatures = {}
    for entry in ORE_MANIFEST["templates"]:
        root = bpy.data.objects[entry["templateName"]]
        signatures[root.name] = {part.name: uv_signature(part) for part in root.children
                                  if part.type == "MESH" and not part.name.startswith("COLLIDER_")}
    return signatures


def check_geology_projection(root, visual):
    uv = visual.data.uv_layers.active.data
    inverse = root.matrix_world.inverted()
    checked = 0
    for face in visual.data.polygons:
        checked += 1
        assert any(all(abs(uv[li].uv[0] - (inverse @ visual.matrix_world @ visual.data.vertices[visual.data.loops[li].vertex_index].co)[axes[0]] / 12) <= 0.001
                       and abs(uv[li].uv[1] - (inverse @ visual.matrix_world @ visual.data.vertices[visual.data.loops[li].vertex_index].co)[axes[1]] / 12) <= 0.001
                       for li in face.loop_indices)
                   for axes in ((0, 1), (0, 2), (1, 2))), (root.name, face.index)
    return checked


def main():
    ore_source_uv = source_ore_uvs()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(HERE / "LunarChunk4All57.glb"))
    roots = {obj.name: obj for obj in bpy.context.scene.objects if obj.parent is None and obj.type == "EMPTY"}
    expected = {entry["name"] for entry in BUNDLE["prototypes"]}
    assert set(roots) == expected, (len(roots), sorted(set(roots) ^ expected))
    geo_lookup = {entry["name"]: entry for entry in GEO_MANIFEST["assets"]}
    ore_lookup = {entry["templateName"]: entry for entry in ORE_MANIFEST["templates"]}
    geo_count = ore_count = visual_count = collider_count = total_triangles = projection_faces = 0
    for entry in BUNDLE["prototypes"]:
        root = roots[entry["name"]]
        assert close(root.location, entry["parentTranslationBlender"]), (root.name, root.location)
        children = [obj for obj in root.children if obj.type == "MESH"]
        colliders = [obj for obj in children if obj.name.startswith("COLLIDER_")]
        visuals = [obj for obj in children if obj not in colliders]
        assert len(visuals) == (1 if entry["kind"] == "geology" else 2)
        assert len(colliders) == (0 if entry["kind"] == "geology" else 1)
        assert {obj.name for obj in visuals} == set(entry["visualMeshNames"])
        assert {obj.name for obj in colliders} == ({entry["colliderMeshName"]} if colliders else set())
        visual_count += len(visuals)
        collider_count += len(colliders)
        tris = sum(triangle_count(obj) for obj in visuals)
        assert tris == entry["sourceVisualTriangles"], (root.name, tris)
        total_triangles += tris
        if entry["kind"] == "geology":
            geo_count += 1
            visual = visuals[0]
            source = geo_lookup[root.name]
            points = local_points(root, visual)
            box = bounds(points)
            dimensions = (box[0][1]-box[0][0], box[2][1]-box[2][0], box[1][1]-box[1][0])
            assert close(dimensions, source["visual"]["dimensionsRoblox"]), (root.name, dimensions)
            assert abs(box[2][0]) <= 0.005, (root.name, "ground anchor", box[2][0])
            projection_faces += check_geology_projection(root, visual)
            assert len(visual.data.materials) == 1
        else:
            ore_count += 1
            source = ore_lookup[root.name]
            points = [point for obj in visuals for point in local_points(root, obj)]
            box = bounds(points)
            assert all(close(box[axis], source["visualBoundsBlenderXYZ"][axis]) for axis in range(3)), (root.name, box)
            for visual in visuals:
                assert uv_signature(visual) == ore_source_uv[root.name][visual.name], (root.name, visual.name, "UV changed")
            collider = colliders[0]
            assert triangle_count(collider) == 12
            collider_box = bounds(local_points(root, collider))
            dimensions = (collider_box[0][1]-collider_box[0][0],
                          collider_box[2][1]-collider_box[2][0],
                          collider_box[1][1]-collider_box[1][0])
            assert close(dimensions, source["studioColliderXYZ"]), (root.name, dimensions)
            assert collider_box[2][0] >= -0.005
    assert (geo_count, ore_count, visual_count, collider_count) == (12, 45, 102, 45)
    assert total_triangles == BUNDLE["totalVisualTriangles"]
    result = {"status": "PASS", "prototypeParents": 57, "geologyPrototypes": geo_count,
              "orePrototypes": ore_count, "visualMeshes": visual_count, "oreColliderMeshes": collider_count,
              "visualTriangles": total_triangles, "geologyProjectionFacesChecked": projection_faces,
              "oreUVSignaturesMatched": 90, "boundsAndBaseChecked": 57,
              "pixelReport": "pixel-verification.json"}
    (HERE / "verification.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("PASS 57 prototype reimports; 102 visuals, 45 colliders; bounds, base, UV, triangles")


if __name__ == "__main__":
    main()
