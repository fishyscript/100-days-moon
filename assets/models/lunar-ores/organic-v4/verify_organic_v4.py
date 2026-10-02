"""Independently reimport all nine GLBs and verify geometry/material contracts."""

import bpy
import bmesh
import hashlib
import json
import struct
from pathlib import Path

from mathutils import Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ROUGH = ROOT / "assets/materials/lunar-terrain/bold-v3/rough-pass"
OLD = ROOT / "assets/models/lunar-ores/chunk4"


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def glb_json(path):
    data = path.read_bytes()
    assert data[:4] == b"glTF"
    assert struct.unpack_from("<I", data, 8)[0] == len(data)
    length = struct.unpack_from("<I", data, 12)[0]
    assert data[16:20] == b"JSON"
    offset = 20 + length
    assert data[offset+4:offset+8] == b"BIN\0"
    binary = data[offset+8:offset+8+struct.unpack_from("<I", data, offset)[0]]
    return json.loads(data[20:offset]), binary


def embedded_bytes(doc, binary, image):
    view = doc["bufferViews"][image["bufferView"]]
    start = view.get("byteOffset", 0)
    return binary[start:start+view["byteLength"]]


def texture_name(doc, index):
    return doc["images"][doc["textures"][index]["source"]]["name"]


def verify_materials(doc, binary):
    assert len(doc["materials"]) == 4, len(doc["materials"])
    assert len(doc["images"]) == 6, len(doc["images"])
    checked = []
    for material in doc["materials"]:
        name = material["name"]
        pbr = material["pbrMetallicRoughness"]
        assert material.get("alphaMode", "OPAQUE") == "OPAQUE"
        assert pbr.get("baseColorFactor", [1, 1, 1, 1]) == [1, 1, 1, 1]
        assert pbr.get("metallicFactor", 0) == 0
        assert material.get("emissiveFactor", [0, 0, 0]) == [0, 0, 0]
        assert "emissiveTexture" not in material
        assert material["normalTexture"].get("scale", 1) == 1
        color = texture_name(doc, pbr["baseColorTexture"]["index"])
        normal = texture_name(doc, material["normalTexture"]["index"])
        rough = texture_name(doc, pbr["metallicRoughnessTexture"]["index"])
        assert normal == "bedrock_normal" and rough == "bedrock_roughness", name
        if name.startswith("OrganicBedrock"):
            assert color == "bedrock_color"
        else:
            assert color == f"{name.split('_')[0].lower()}_mineral_color", name
        checked.append({"material": name, "color": color, "normal": normal, "roughness": rough})
    embedded = {}
    for entry in doc["images"]:
        name = entry["name"]
        source = (ROUGH if name.startswith("bedrock_") else OLD) / f"{name}.png"
        assert source.is_file()
        embedded[name] = {"sourceSha256": sha(source),
                          "embeddedSha256": hashlib.sha256(embedded_bytes(doc, binary, entry)).hexdigest()}
    return checked, embedded


def bounds(root, objects):
    inv = root.matrix_world.inverted()
    points = [inv @ obj.matrix_world @ vertex.co for obj in objects for vertex in obj.data.vertices]
    return [[min(p[i] for p in points), max(p[i] for p in points)] for i in range(3)]


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def verify_uv(root, obj):
    mesh = obj.data
    assert mesh.uv_layers.active is not None, (root.name, obj.name)
    uv = mesh.uv_layers.active
    transform = root.matrix_world.inverted() @ obj.matrix_world
    edges = 0
    for face in mesh.polygons:
        loops = list(face.loop_indices)
        assert len(loops) == 3
        for i in range(3):
            a, b = loops[i], loops[(i+1) % 3]
            pa = transform @ mesh.vertices[mesh.loops[a].vertex_index].co
            pb = transform @ mesh.vertices[mesh.loops[b].vertex_index].co
            delta = pa - pb
            du = abs(uv.data[a].uv.x - uv.data[b].uv.x) * 12
            dv = abs(uv.data[a].uv.y - uv.data[b].uv.y) * 12
            axes = [abs(delta.x), abs(delta.y), abs(delta.z)]
            assert any(abs(du-value) < 0.003 for value in axes), (root.name, obj.name, "u", du, axes)
            assert any(abs(dv-value) < 0.003 for value in axes), (root.name, obj.name, "v", dv, axes)
            edges += 1
    return edges


def verify_closed(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bad = sum(not edge.is_manifold for edge in bm.edges)
    volume = bm.calc_volume(signed=True)
    if bad:
        for edge in bm.edges:
            if not edge.is_manifold:
                print("BAD_EDGE", obj.name, len(edge.link_faces), [tuple(v.co) for v in edge.verts])
    bm.free()
    assert bad == 0 and volume > 0, (obj.name, bad, volume)
    return volume


def verify_root(root, entry):
    meshes = [obj for obj in root.children if obj.type == "MESH"]
    assert len(meshes) == 3, (root.name, [obj.name for obj in meshes])
    host = next(obj for obj in meshes if obj.name.startswith("HOST_"))
    mineral = next(obj for obj in meshes if obj.name.startswith("MINERAL_"))
    collider = next(obj for obj in meshes if obj.name.startswith("COLLIDER_"))
    size = entry["studioColliderXYZ"]
    cb = bounds(root, [collider])
    vb = bounds(root, [host, mineral])
    for value, expected in zip((cb[0][1]-cb[0][0], cb[2][1]-cb[2][0], cb[1][1]-cb[1][0]), size):
        assert abs(value-expected) < 2e-4, (root.name, "collider", value, expected)
    assert abs(cb[2][0]) < 2e-4
    assert abs(vb[2][0] + entry["rootDepthStuds"]) < 2e-4
    assert vb[0][0] >= cb[0][0]-1e-4 and vb[0][1] <= cb[0][1]+1e-4
    assert vb[1][0] >= cb[1][0]-1e-4 and vb[1][1] <= cb[1][1]+1e-4
    assert vb[2][1] <= cb[2][1]+1e-4
    assert triangles(collider) == 12
    assert triangles(host)+triangles(mineral) == entry["triangleCountVisual"]
    ring = entry["contactRingLocal"]
    assert len(ring) == 32 and all(len(p) == 3 and p[1] == 0 for p in ring)
    host_local = [root.matrix_world.inverted() @ host.matrix_world @ vertex.co for vertex in host.data.vertices]
    for x, y, z in ring:
        expected = Vector((x, -z, y))
        assert any((point - expected).length < 3e-4 for point in host_local), (root.name, expected)
    volumes = {"host": verify_closed(host), "mineral": verify_closed(mineral)}
    uv_edges = verify_uv(root, host) + verify_uv(root, mineral)
    return {"visualBounds": [[round(v, 6) for v in axis] for axis in vb],
            "hostVolume": volumes["host"], "mineralVolume": volumes["mineral"],
            "visualTriangles": entry["triangleCountVisual"], "uvEdges": uv_edges}


def main():
    manifest = json.loads((HERE / "manifest.json").read_text())
    entries = {entry["templateName"]: entry for entry in manifest["templates"]}
    assert len(entries) == 9
    combined = HERE / manifest["combinedGlb"]
    assert sha(combined) == manifest["combinedGlbSha256"]
    doc, binary = glb_json(combined)
    assert len(doc["meshes"]) == 27, len(doc["meshes"])
    materials, images = verify_materials(doc, binary)
    for name, entry in entries.items():
        path = HERE / entry["individualGlb"]
        assert sha(path) == entry["individualGlbSha256"]
        single, _ = glb_json(path)
        assert len(single["meshes"]) == 3 and len(single["materials"]) == 2
        assert [single["nodes"][i]["name"] for i in single["scenes"][0]["nodes"]] == [name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(combined))
    roots = {obj.name: obj for obj in bpy.context.scene.objects if obj.type == "EMPTY" and obj.name in entries}
    assert set(roots) == set(entries), (set(entries)-set(roots), set(roots)-set(entries))
    results = {name: verify_root(roots[name], entry) for name, entry in entries.items()}
    for resource in ("Coal", "Iron", "Lunacite"):
        volumes = [results[f"{resource}_Node_{stage}"]["hostVolume"] for stage in ("Large", "Medium", "Small")]
        assert volumes[0] > volumes[1] > volumes[2], (resource, volumes)
    report = {
        "status": "passed",
        "combinedSha256": sha(combined),
        "templateCount": 9,
        "visualMeshCount": 18,
        "colliderCarrierCount": 9,
        "materialCount": len(materials),
        "embeddedImageCount": len(images),
        "materials": materials,
        "embeddedImages": images,
        "uvEdgesChecked": sum(result["uvEdges"] for result in results.values()),
        "templates": results,
    }
    (HERE / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"PASS: 9 roots, 27 mesh carriers, {report['uvEdgesChecked']} UV edges, closed outward meshes")


if __name__ == "__main__":
    main()
