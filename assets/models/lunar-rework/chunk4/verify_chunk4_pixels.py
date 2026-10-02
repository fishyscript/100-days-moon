"""Compare every image embedded in the combined GLB to its source PNG pixels."""

import io
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image


HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[2]
MAPS = ASSETS / "materials" / "lunar-terrain" / "bold-v3" / "rough-pass"
ORE = ASSETS / "models" / "lunar-ores" / "chunk4"
GLB = HERE / "LunarChunk4All57.glb"


def glb_images():
    payload = GLB.read_bytes()
    magic, version, total = struct.unpack_from("<4sII", payload)
    assert magic == b"glTF" and version == 2 and total == len(payload)
    json_length, json_type = struct.unpack_from("<I4s", payload, 12)
    assert json_type == b"JSON"
    document = json.loads(payload[20:20 + json_length])
    bin_header = 20 + json_length
    bin_length, bin_type = struct.unpack_from("<I4s", payload, bin_header)
    assert bin_type == b"BIN\0"
    binary = payload[bin_header + 8:bin_header + 8 + bin_length]
    images = {}
    for image in document["images"]:
        view = document["bufferViews"][image["bufferView"]]
        assert view.get("buffer", 0) == 0
        start = view.get("byteOffset", 0)
        encoded = binary[start:start + view["byteLength"]]
        with Image.open(io.BytesIO(encoded)) as opened:
            images[image["name"]] = np.asarray(opened.convert("RGBA"))
    return document, images


def source_path(name):
    if name.startswith(("regolith_", "bedrock_", "basalt_")):
        return MAPS / f"{name}.png"
    return ORE / f"{name}.png"


def main():
    document, images = glb_images()
    expected = {f"{family}_{role}" for family in ("regolith", "bedrock", "basalt")
                for role in ("color", "normal", "roughness")}
    expected.update(f"{name}_mineral_color" for name in
                    ("coal", "iron", "silver", "bismuth", "gold", "rosalight", "veridite", "lunacite", "crimsonite"))
    assert set(images) == expected, (set(images) - expected, expected - set(images))
    result = []
    for name, actual in sorted(images.items()):
        with Image.open(source_path(name)) as opened:
            original = np.asarray(opened.convert("RGBA"))
        assert actual.shape == original.shape, name
        expected_size = 256 if name.endswith("_mineral_color") else 1024
        assert actual.shape == (expected_size, expected_size, 4), name
        if name.endswith("_roughness"):
            # glTF packs perceptual roughness in green, metalness in blue.
            error = np.abs(actual[..., 1].astype(np.int16) - original[..., 1].astype(np.int16))
            channels = "roughness G"
        else:
            error = np.abs(actual.astype(np.int16) - original.astype(np.int16))
            channels = "RGBA"
        max_error = int(error.max())
        differing_samples = int(np.count_nonzero(error))
        assert max_error == 0, (name, max_error, differing_samples)
        result.append({"image": name, "channels": channels, "dimensions": [expected_size, expected_size],
                       "maximumPixelError": max_error, "differingSamples": differing_samples})
    report = {"status": "PASS", "imagesChecked": len(result), "materialCount": len(document["materials"]),
              "sourcePixelMatch": "exact", "images": result}
    assert len(document["materials"]) == 12
    assert all(mat["pbrMetallicRoughness"].get("metallicFactor", 1) == 0 for mat in document["materials"])
    (HERE / "pixel-verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("PASS 18 embedded images: full RGBA color/normal/mineral; roughness G exact; material metallicFactor zero")


if __name__ == "__main__":
    main()
