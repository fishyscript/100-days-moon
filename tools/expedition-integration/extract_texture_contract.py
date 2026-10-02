"""Recover exact embedded GLB texture bytes independently of FBX paths."""
import hashlib, json, re, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"
manifest = json.loads((OUT / "import-manifest.json").read_text())
textures, meshes, conflicts = {}, {}, []
for asset in manifest["assets"]:
    data = (ROOT / asset["source"]).read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + length])
    binary = data[28 + length:]
    image_files = []
    for img in gltf["images"]:
        view = gltf["bufferViews"][img["bufferView"]]
        blob = binary[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]
        assert blob.startswith(b"\x89PNG"), img
        digest = hashlib.sha256(blob).hexdigest()
        filename = "map-" + digest[:16] + ".png"
        (OUT / filename).write_bytes(blob)
        textures[filename] = {"file": filename, "sourceName": img["name"], "sha256": digest}
        image_files.append(filename)
    source_meshes = {n["name"]: gltf["meshes"][n["mesh"]] for n in gltf["nodes"] if "mesh" in n}
    def image_for(texture):
        return image_files[gltf["textures"][texture["index"]]["source"]]
    for mesh in asset["meshes"]:
        name = mesh["source_name"]
        if name not in source_meshes:
            name = re.sub(r"\.\d{3}$", "", name)
        source = source_meshes[name]
        maps = {"ColorMap": set(), "NormalMap": set(), "RoughnessMap": set()}
        for primitive in source["primitives"]:
            material = gltf["materials"][primitive["material"]]
            pbr = material["pbrMetallicRoughness"]
            maps["ColorMap"].add(image_for(pbr["baseColorTexture"]))
            if "normalTexture" in material:
                maps["NormalMap"].add(image_for(material["normalTexture"]))
            if "metallicRoughnessTexture" in pbr:
                maps["RoughnessMap"].add(image_for(pbr["metallicRoughnessTexture"]))
        if any(len(v) > 1 for v in maps.values()):
            conflicts.append({"mesh": mesh["name"], "maps": {k: sorted(v) for k, v in maps.items()}})
        meshes[mesh["name"]] = {k: sorted(v) for k, v in maps.items() if v}
assert len(meshes) == 391
(OUT / "texture-contract.json").write_text(json.dumps({"textures": list(textures.values()), "meshes": meshes, "conflicts": conflicts}, indent=2) + "\n")
print(f"Recovered maps for {len(meshes)} meshes: {len(textures)} unique images; {len(conflicts)} multi-texture meshes")
print(json.dumps(conflicts))
