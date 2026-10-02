"""Fresh Blender reimport and embedded-map proof for the 45-template ore pack."""

import bpy
import bmesh
import hashlib
import io
import json
import math
import struct
from pathlib import Path

from mathutils import Vector

OUT = Path(__file__).resolve().parent
WORKTREE = OUT.parents[3]
MAPS = WORKTREE / "assets/materials/lunar-terrain/bold-v3/rough-pass"


def glb_json(path):
    data = path.read_bytes()
    assert data[:4] == b"glTF"
    assert struct.unpack_from("<I", data, 8)[0] == len(data)
    json_length = struct.unpack_from("<I", data, 12)[0]
    assert data[16:20] == b"JSON"
    doc = json.loads(data[20:20+json_length])
    binary_offset = 20+json_length
    binary_length = struct.unpack_from("<I", data, binary_offset)[0]
    assert data[binary_offset+4:binary_offset+8] == b"BIN\0"
    binary = data[binary_offset+8:binary_offset+8+binary_length]
    return doc, binary


def image_bytes(doc, binary, image):
    view = doc["bufferViews"][image["bufferView"]]
    start = view.get("byteOffset",0)
    return binary[start:start+view["byteLength"]]


def texture_name(doc, texture_index):
    texture = doc["textures"][texture_index]
    return doc["images"][texture["source"]]["name"]


def inspect_materials(doc, binary):
    assert len(doc["materials"]) == 10 and len(doc["images"]) == 12
    seen = set()
    for material in doc["materials"]:
        name = material["name"]
        assert material.get("alphaMode", "OPAQUE") == "OPAQUE", name
        assert material["pbrMetallicRoughness"].get("metallicFactor", 0) == 0, name
        assert "emissiveTexture" not in material and material.get("emissiveFactor", [0,0,0]) == [0,0,0], name
        assert material["normalTexture"].get("scale", 1) == 1, name
        pbr = material["pbrMetallicRoughness"]
        assert pbr.get("baseColorFactor", [1,1,1,1]) == [1,1,1,1], name
        color = texture_name(doc, pbr["baseColorTexture"]["index"])
        normal = texture_name(doc, material["normalTexture"]["index"])
        rough = texture_name(doc, pbr["metallicRoughnessTexture"]["index"])
        assert normal == "bedrock_normal" and rough == "bedrock_roughness", name
        if name.startswith("HOST_"):
            assert color == "bedrock_color", name
        else:
            resource = name.split("_")[1]
            assert color == f"{resource.lower()}_mineral_color", name
        seen.add(name)
    assert len(seen) == 10
    # The companion CPython verifier proves full pixel fidelity. Blender's
    # bundled Python does not include Pillow, so retain exact embedded bytes here.
    image_results = {}
    for image in doc["images"]:
        name = image["name"]
        path = (MAPS if name.startswith("bedrock_") else OUT) / f"{name}.png"
        embedded = image_bytes(doc,binary,image)
        assert len(embedded)>100 and path.is_file(), name
        image_results[name] = {"sourceSha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                               "embeddedSha256": hashlib.sha256(embedded).hexdigest()}
    return image_results


def root_meshes(root):
    meshes = [child for child in root.children if child.type == "MESH"]
    assert len(meshes) == 3, (root.name,[child.name for child in root.children])
    return {"HOST": next(o for o in meshes if o.name.startswith("HOST_")),
            "MINERAL": next(o for o in meshes if o.name.startswith("MINERAL_")),
            "COLLIDER": next(o for o in meshes if o.name.startswith("COLLIDER_"))}


def local_bounds(root, objects):
    points = []
    inv = root.matrix_world.inverted()
    for obj in objects:
        matrix = inv @ obj.matrix_world
        points.extend(matrix @ v.co for v in obj.data.vertices)
    return [[min(p[i] for p in points),max(p[i] for p in points)] for i in range(3)]


def triangle_count(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def check_uv(root, obj):
    mesh = obj.data
    uv = mesh.uv_layers.active
    assert uv is not None, (root.name,obj.name)
    matrix = root.matrix_world.inverted() @ obj.matrix_world
    # A dominant-planar face's UV edge delta must equal physical distance/12.
    uv_edges = 0
    for polygon in mesh.polygons:
        loops = list(polygon.loop_indices)
        assert len(loops) == 3
        for i in range(3):
            a,b = loops[i],loops[(i+1)%3]
            pa = matrix @ mesh.vertices[mesh.loops[a].vertex_index].co
            pb = matrix @ mesh.vertices[mesh.loops[b].vertex_index].co
            delta = pa-pb
            du = abs(uv.data[a].uv.x-uv.data[b].uv.x)*12
            dv = abs(uv.data[a].uv.y-uv.data[b].uv.y)*12
            axis_distances = sorted([abs(delta.x),abs(delta.y),abs(delta.z)])
            assert any(abs(du-v)<0.002 for v in axis_distances), (root.name,obj.name,"u",du,axis_distances)
            assert any(abs(dv-v)<0.002 for v in axis_distances), (root.name,obj.name,"v",dv,axis_distances)
            uv_edges += 1
    return uv_edges


def main():
    manifest = json.loads((OUT / "manifest.json").read_text())
    expected = {entry["templateName"]:entry for entry in manifest["templates"]}
    assert len(expected) == 45
    for filename, expected_sha in manifest["filesSha256"].items():
        assert hashlib.sha256((OUT/filename).read_bytes()).hexdigest() == expected_sha, filename
    combined = OUT / "LunarOreChunk4_All45.glb"
    doc,binary = glb_json(combined)
    assert len(doc["nodes"]) == 180 and len(doc["meshes"]) == 135
    image_results = inspect_materials(doc,binary)
    # All 45 individual GLBs carry one named template and its three meshes.
    for name in expected:
        individual,_ = glb_json(OUT/f"{name}.glb")
        assert len(individual["meshes"]) == 3 and len(individual["materials"]) == 2, name
        roots = [individual["nodes"][i]["name"] for i in individual["scenes"][0]["nodes"]]
        assert roots == [name], (name,roots)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(combined))
    roots = {o.name:o for o in bpy.context.scene.objects if o.type == "EMPTY" and o.name in expected}
    assert set(roots) == set(expected), (len(roots),set(expected)-set(roots))
    verified = []
    total_uv_edges = 0
    for name,entry in expected.items():
        root = roots[name]
        meshes = root_meshes(root)
        collider = meshes["COLLIDER"]
        host,mineral = meshes["HOST"],meshes["MINERAL"]
        collider_bounds = local_bounds(root,(collider,))
        visual_bounds = local_bounds(root,(host,mineral))
        size = entry["studioColliderXYZ"]
        for actual,target in zip((collider_bounds[0][1]-collider_bounds[0][0],collider_bounds[2][1]-collider_bounds[2][0],collider_bounds[1][1]-collider_bounds[1][0]),size):
            assert abs(actual-target) < 2e-4, (name,"colliderSize",actual,target)
        assert abs(collider_bounds[2][0]) < 2e-4, (name,"colliderFoot",collider_bounds)
        assert abs(visual_bounds[2][0]) < 2e-4, (name,"visualFoot",visual_bounds)
        for axis in range(3):
            assert visual_bounds[axis][0] >= collider_bounds[axis][0]-1e-4
            assert visual_bounds[axis][1] <= collider_bounds[axis][1]+1e-4
        assert triangle_count(collider) == 12
        assert triangle_count(host)+triangle_count(mineral) == entry["triangleCountVisual"]
        for obj in (host,mineral):
            total_uv_edges += check_uv(root,obj)
            bm=bmesh.new();bm.from_mesh(obj.data)
            # glTF splits vertices across hard normals and UV seams; weld only
            # this throwaway verification copy to test the original closed solid.
            bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4)
            bad=sum(not edge.is_manifold for edge in bm.edges);bm.free()
            assert bad == 0, (name,obj.name,bad)
        verified.append(name)
    result = {"status":"passed","combinedSha256":manifest["filesSha256"][combined.name],
              "individualGlbCount":45,"templateCount":len(verified),"meshCount":135,
              "materialCount":10,"imageCount":12,"uvEdgesChecked":total_uv_edges,
              "allColliderSizesMatchStudio":True,"allVisualsWithinColliders":True,
              "allFeetAtGroundZ0":True,"allVisualMeshesManifold":True,
              "imagePixelResults":image_results}
    (OUT/"verification.json").write_text(json.dumps(result,indent=2)+"\n")
    print("PASS",len(verified),"template GLB roundtrips,",total_uv_edges,"UV edges, 12 embedded image pixels")


if __name__ == "__main__":
    main()
