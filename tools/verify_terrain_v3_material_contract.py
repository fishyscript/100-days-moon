"""Check Bold V3 PBR bindings and 12-stud UVs in exported GLBs.

Run with Blender 4.4: blender --background --factory-startup --python-exit-code 1 --python tools/verify_terrain_v3_material_contract.py
The ignored JSON report is offline evidence, not proof of a Studio import.
"""

from array import array
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parent.parent
REVISION = "bold-v3"
MAPS = ROOT / "assets/materials/lunar-terrain" / REVISION
GEO = ROOT / "assets/models/lunar-geology" / REVISION / "exports"
ORE = ROOT / "assets/models/lunar-ores" / REVISION
BUNDLE = ROOT / "assets/models/lunar-art-sample" / REVISION / "import/MoonTerrainArtSample_BoldV3.glb"
REPORT = ROOT / ".superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/v3-material-contract-verification.json"
FAMILIES = {
    "fractured_slab": "bedrock", "broad_boulder": "bedrock",
    "low_rim_shelf": "basalt", "rubble_cluster": "basalt",
    "Coal": "bedrock", "Iron": "bedrock", "Lunacite": "bedrock",
}
SWATCHES = {f"Preview{family.title()}": family for family in ("regolith", "bedrock", "basalt")}
UV_TOLERANCE_STUDS = 0.02


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def triangle_uv_error(points, uvs, studs_per_tile):
    """Best world-space UV delta error across planar axes, signs and U/V swaps."""
    require(len(points) == len(uvs) == 3 and studs_per_tile > 0, "Invalid UV triangle fixture")
    best = math.inf
    for axes in ((0, 1), (0, 2), (1, 2)):
        for u_axis, v_axis in (axes, axes[::-1]):
            for u_sign in (-1, 1):
                for v_sign in (-1, 1):
                    error = 0.0
                    for corner in (1, 2):
                        actual_u = (uvs[corner][0] - uvs[0][0]) * studs_per_tile
                        actual_v = (uvs[corner][1] - uvs[0][1]) * studs_per_tile
                        expected_u = (points[corner][u_axis] - points[0][u_axis]) * u_sign
                        expected_v = (points[corner][v_axis] - points[0][v_axis]) * v_sign
                        error = max(error, abs(actual_u - expected_u), abs(actual_v - expected_v))
                    best = min(best, error)
    return best


def self_test():
    points = ((0.0, 0.0, 0.0), (6.0, 0.0, 0.0), (0.0, 4.0, 0.0))
    proper = ((0.5, 0.5), (1.0, 0.5), (0.5, 0.8333333333))
    mirrored = ((-0.5, 0.5), (-1.0, 0.5), (-0.5, 0.1666666667))
    require(triangle_uv_error(points, proper, 12) < 1e-5, "Correct UV rejected")
    require(triangle_uv_error(points, mirrored, 12) < 1e-5, "Mirrored UV rejected")
    require(triangle_uv_error(points, ((0, 0), (1, 0), (0, 1)), 12) > 0.1, "Atlas UV accepted")
    six_stud_uv = ((0.5, 0.5), (1.5, 0.5), (0.5, 1.1666666667))
    require(triangle_uv_error(points, six_stud_uv, 12) > 0.1, "6-stud UV density accepted")
    document = {
        "images": [{"name": f"bedrock_{kind}", "mimeType": "image/png", "bufferView": index}
                   for index, kind in enumerate(("color", "normal", "roughness"))],
        "samplers": [{"wrapS": 10497, "wrapT": 10497}],
        "textures": [{"source": index, "sampler": 0} for index in range(3)],
        "materials": [{"pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0,
                                                  "baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 2}},
                       "normalTexture": {"index": 1, "scale": 1}}],
    }
    check_material(document, 0, "bedrock", "fixture")
    for mutation, label in ((("pbrMetallicRoughness", "baseColorFactor", [0.8, 1, 1, 1]), "nonwhite factor"),
                            (("normalTexture", "scale", 0.5), "weak normal")):
        section, key, bad_value = mutation
        original = document["materials"][0][section][key]
        document["materials"][0][section][key] = bad_value
        try:
            check_material(document, 0, "bedrock", "fixture")
        except AssertionError:
            pass
        else:
            raise AssertionError(f"Accepted {label}")
        finally:
            document["materials"][0][section][key] = original
    print("PASS synthetic 12-to-6-stud UV, nonwhite-factor, and normal-strength rejection fixtures")


def read_glb(path):
    raw = path.read_bytes()
    require(len(raw) >= 20, f"Short GLB: {path}")
    magic, version, length = struct.unpack_from("<III", raw)
    require((magic, version, length) == (0x46546C67, 2, len(raw)), f"Invalid GLB: {path}")
    offset, document = 12, None
    while offset < len(raw):
        size, kind = struct.unpack_from("<II", raw, offset)
        offset += 8
        require(offset + size <= len(raw), f"Truncated GLB chunk: {path}")
        if kind == 0x4E4F534A:
            document = json.loads(raw[offset:offset + size])
        offset += size
    require(document is not None, f"Missing GLB JSON: {path}")
    return document, hashlib.sha256(raw).hexdigest()


def check_source_maps(contract):
    require(contract["revision"] == REVISION and contract["studsPerTile"] == 12, "Wrong material revision or tile size")
    for key in ("surfaceAppearanceColor", "meshPartColor", "terrainMaterialColor"):
        require(contract[key] == [255, 255, 255], f"Nonwhite {key}")
    require(contract["normalStrength"] == 1 and contract["metallicFactor"] == 0, "Wrong shader contract")
    hashes = {}
    for family in ("regolith", "bedrock", "basalt"):
        for kind in ("color", "normal", "roughness"):
            spec = contract["families"][family]["maps"][kind]
            path = MAPS / spec["file"]
            require(path.is_file(), f"Missing source map: {path}")
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            require(digest == spec["sha256"] and spec["dimensions"] == [1024, 1024], f"Changed source map: {path}")
            hashes[path.stem] = digest
    return hashes


def targets(document, source_label):
    found = []
    for node in document.get("nodes", []):
        mesh_index = node.get("mesh")
        if mesh_index is None:
            continue
        name = node.get("name", "")
        if source_label == "bundle":
            label, family = name, SWATCHES.get(name)
            if family is None:
                label = next((key for key in FAMILIES if name.startswith(key + "__VISUAL_")), None)
                if label is None or (label in ("Coal", "Iron", "Lunacite") and "__HOST_" not in name):
                    continue
                family = FAMILIES[label]
        else:
            label, family = source_label, FAMILIES[source_label]
            if name.upper().startswith("COLLIDER_") or (label in ("Coal", "Iron", "Lunacite") and "HOST_" not in name):
                continue
        found.append((name, label, family, mesh_index))
    expected = set(FAMILIES) | set(SWATCHES) if source_label == "bundle" else {source_label}
    labels = [label for _, label, _, _ in found]
    require(set(labels) == expected and len(labels) == len(expected), f"{source_label}: target mesh labels {labels} != {expected}")
    return found


def image_name(document, texture_info, label):
    require(texture_info is not None, f"{label}: missing texture")
    texture = document["textures"][texture_info["index"]]
    sampler_index = texture.get("sampler")
    if sampler_index is not None:
        sampler = document["samplers"][sampler_index]
        require(sampler.get("wrapS", 10497) == sampler.get("wrapT", 10497) == 10497, f"{label}: map does not repeat")
    image = document["images"][texture["source"]]
    require(image.get("mimeType") == "image/png" and "bufferView" in image and "uri" not in image, f"{label}: map not embedded PNG")
    return image.get("name")


def check_material(document, material_index, family, label):
    material = document["materials"][material_index]
    pbr = material.get("pbrMetallicRoughness", {})
    white = pbr.get("baseColorFactor", [1, 1, 1, 1])
    require(len(white) == 4 and all(abs(value - 1) < 1e-5 for value in white), f"{label}: nonwhite baseColorFactor")
    require(abs(pbr.get("metallicFactor", 1)) < 1e-5, f"{label}: metallic material")
    require(abs(pbr.get("roughnessFactor", 1) - 1) < 1e-5, f"{label}: roughnessFactor not one")
    normal = material.get("normalTexture")
    require(normal is not None and abs(normal.get("scale", 1) - 1) < 1e-5, f"{label}: normal scale not one")
    bound = {
        "color": image_name(document, pbr.get("baseColorTexture"), f"{label}/color"),
        "normal": image_name(document, normal, f"{label}/normal"),
        "roughness": image_name(document, pbr.get("metallicRoughnessTexture"), f"{label}/roughness"),
    }
    expected = {kind: f"{family}_{kind}" for kind in bound}
    require(bound == expected, f"{label}: texture triplet {bound} != {expected}")
    return {"material": material.get("name"), "family": family, "images": bound, "baseColorFactor": white, "metallicFactor": pbr.get("metallicFactor", 1), "normalScale": normal.get("scale", 1)}


def check_gltf_materials(document, source_label):
    report = {}
    for name, label, family, mesh_index in targets(document, source_label):
        primitives = document["meshes"][mesh_index]["primitives"]
        require(primitives and all("material" in item for item in primitives), f"{source_label}/{name}: unbound primitive")
        checks = [check_material(document, item["material"], family, f"{source_label}/{name}") for item in primitives]
        report[name] = {"prototype": label, "primitiveCount": len(checks), "shader": checks[0]}
    return report


def measure_mesh_uv(obj, source_label, tile):
    from mathutils import Vector

    name, mesh = obj.name, obj.data
    uv_layer = mesh.uv_layers.active
    require(uv_layer is not None, f"{source_label}/{name}: missing UV layer")
    mesh.calc_loop_triangles()
    errors = []
    for index, triangle in enumerate(mesh.loop_triangles):
        points = tuple(tuple(obj.matrix_world @ mesh.vertices[vertex].co) for vertex in triangle.vertices)
        uvs = tuple(tuple(uv_layer.data[loop].uv) for loop in triangle.loops)
        require(all(math.isfinite(value) for point in points for value in point), f"{source_label}/{name}: nonfinite position")
        require(all(math.isfinite(value) for uv in uvs for value in uv), f"{source_label}/{name}: nonfinite UV")
        area = (Vector(points[1]) - Vector(points[0])).cross(Vector(points[2]) - Vector(points[0])).length
        require(area > 1e-8, f"{source_label}/{name}: degenerate triangle {index}")
        uv_area = abs((uvs[1][0] - uvs[0][0]) * (uvs[2][1] - uvs[0][1]) - (uvs[1][1] - uvs[0][1]) * (uvs[2][0] - uvs[0][0]))
        require(uv_area > 1e-9, f"{source_label}/{name}: collapsed UV triangle {index}")
        error = triangle_uv_error(points, uvs, tile)
        errors.append(error)
        require(error <= UV_TOLERANCE_STUDS, f"{source_label}/{name}: triangle {index} UV density error {error:.6f} studs")
    require(errors, f"{source_label}/{name}: no valid UV triangles")
    return {"triangleCount": len(mesh.loop_triangles), "validTriangleUvCount": len(errors), "minDensityErrorStuds": min(errors), "maxDensityErrorStuds": max(errors)}


def check_imported_uvs(path, document, source_label, tile):
    import bpy

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    expected = {name for name, _, _, _ in targets(document, source_label)}
    meshes = {obj.name: obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj.name in expected}
    require(set(meshes) == expected, f"{source_label}: Blender import mesh mismatch: {set(meshes)} != {expected}")
    report = {name: measure_mesh_uv(meshes[name], source_label, tile) for name in sorted(expected)}
    return report


def negative_probe():
    """Mutate only in-memory copies of one frozen source export, never its GLB."""
    import bpy

    path = GEO / "fractured_slab.glb"
    original_hash = hashlib.sha256(path.read_bytes()).hexdigest()
    document, _ = read_glb(path)
    name, _, family, mesh_index = targets(document, "fractured_slab")[0]
    material_index = document["meshes"][mesh_index]["primitives"][0]["material"]
    check_material(document, material_index, family, "probe/base")
    for section, key, value in (("pbrMetallicRoughness", "baseColorFactor", [0.8, 1, 1, 1]),
                                ("normalTexture", "scale", 0.5)):
        copied = json.loads(json.dumps(document))
        copied["materials"][material_index][section][key] = value
        try:
            check_material(copied, material_index, family, "probe/mutated")
        except AssertionError:
            pass
        else:
            raise AssertionError(f"Accepted mutated {section}.{key}")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    source = next(obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj.name == name)
    base = measure_mesh_uv(source, "probe/base", 12)
    check_embedded_pixels(("bedrock",))
    clone = source.copy()
    clone.data = source.data.copy()
    clone.name = "MutatedUVOnly"
    bpy.context.scene.collection.objects.link(clone)
    for corner in clone.data.uv_layers.active.data:
        corner.uv *= 2
    try:
        measure_mesh_uv(clone, "probe/6-stud", 12)
    except AssertionError as error:
        require("UV density error" in str(error), f"Probe failed for wrong reason: {error}")
    else:
        raise AssertionError("Accepted in-memory 6-stud mesh UVs")
    finally:
        mesh_data = clone.data
        bpy.data.objects.remove(clone, do_unlink=True)
        bpy.data.meshes.remove(mesh_data)
    require(hashlib.sha256(path.read_bytes()).hexdigest() == original_hash, "Probe changed source GLB")
    print(f"PASS in-memory negative probes; original {base['validTriangleUvCount']} UV triangles; source hash preserved", flush=True)


def check_embedded_pixels(families=("regolith", "bedrock", "basalt")):
    import bpy

    report = {}
    for family in families:
        for kind in ("color", "normal", "roughness"):
            stem = f"{family}_{kind}"
            packed = bpy.data.images.get(stem)
            require(packed is not None, f"Bundle lacks imported {stem}")
            source = bpy.data.images.load(str(MAPS / f"{stem}.png"), check_existing=False)
            require(tuple(packed.size) == tuple(source.size) == (1024, 1024), f"{stem}: image size mismatch")
            packed_pixels = array("f", [0.0]) * (1024 * 1024 * 4)
            source_pixels = array("f", [0.0]) * (1024 * 1024 * 4)
            packed.pixels.foreach_get(packed_pixels)
            source.pixels.foreach_get(source_pixels)
            channels = (1,) if kind == "roughness" else (0, 1, 2, 3)
            max_error = 0
            for offset in range(0, len(packed_pixels), 4):
                for channel in channels:
                    error = abs(round(packed_pixels[offset + channel] * 255) - round(source_pixels[offset + channel] * 255))
                    max_error = max(max_error, error)
            bpy.data.images.remove(source)
            require(max_error == 0, f"{stem}: embedded map differs by {max_error}/255")
            report[stem] = {"size": [1024, 1024], "pixelsCompared": 1024 * 1024, "channels": "G" if kind == "roughness" else "RGBA", "maxChannelError": max_error}
    return report


def main():
    contract = json.loads((MAPS / "material-contract.json").read_text(encoding="utf-8"))
    source_hashes = check_source_maps(contract)
    sources = [(label, GEO / f"{label}.glb" if label[0].islower() else ORE / f"Ore_{label}_BoldV3_Large.glb") for label in FAMILIES]
    sources.append(("bundle", BUNDLE))
    results = {}
    for label, path in sources:
        require(path.is_file(), f"Missing V3 export: {path}")
        document, digest = read_glb(path)
        materials = check_gltf_materials(document, label)
        uvs = check_imported_uvs(path, document, label, contract["studsPerTile"])
        result = {"file": path.relative_to(ROOT).as_posix(), "sha256": digest, "materials": materials, "uv": uvs}
        if label == "bundle":
            result["embeddedSharedMaps"] = check_embedded_pixels()
        results[label] = result
        print(f"PASS {label}: {len(uvs)} meshes, {sum(item['validTriangleUvCount'] for item in uvs.values())} valid UV triangles", flush=True)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    evidence = {"status": "passed", "revision": REVISION, "tileStuds": contract["studsPerTile"], "sourceMapSha256": source_hashes, "uvToleranceStuds": UV_TOLERANCE_STUDS, "checks": results, "studioVerified": False}
    REPORT.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
    print(f"PASS Bold V3 material contract; evidence {REPORT}", flush=True)


if __name__ == "__main__":
    try:
        if "--self-test" in sys.argv:
            self_test()
        elif "--probe" in sys.argv:
            negative_probe()
        else:
            main()
    except Exception:
        import traceback

        traceback.print_exc()
        sys.exit(1)
