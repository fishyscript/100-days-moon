"""Check every embedded V4 image against its frozen source PNG pixels."""

import io
import json
import struct
from pathlib import Path

from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ROUGH = ROOT / "assets/materials/lunar-terrain/bold-v3/rough-pass"
MINERAL = ROOT / "assets/models/lunar-ores/chunk4"


def images_in_glb(path):
    data = path.read_bytes()
    assert data[:4] == b"glTF" and struct.unpack_from("<I", data, 8)[0] == len(data)
    json_size = struct.unpack_from("<I", data, 12)[0]
    assert data[16:20] == b"JSON"
    doc = json.loads(data[20:20 + json_size])
    binary_start = 20 + json_size
    binary_size = struct.unpack_from("<I", data, binary_start)[0]
    assert data[binary_start + 4:binary_start + 8] == b"BIN\0"
    binary = data[binary_start + 8:binary_start + 8 + binary_size]
    for entry in doc["images"]:
        view = doc["bufferViews"][entry["bufferView"]]
        offset = view.get("byteOffset", 0)
        yield entry["name"], binary[offset:offset + view["byteLength"]]


def main():
    manifest = json.loads((HERE / "manifest.json").read_text())
    paths = [HERE / manifest["combinedGlb"]] + [HERE / item["individualGlb"] for item in manifest["templates"]]
    compared = 0
    for path in paths:
        images = list(images_in_glb(path))
        assert len(images) == (6 if path.name == manifest["combinedGlb"] else 4), (path.name, len(images))
        for name, embedded in images:
            source = (ROUGH if name.startswith("bedrock_") else MINERAL) / f"{name}.png"
            assert source.is_file(), source
            with Image.open(source) as original, Image.open(io.BytesIO(embedded)) as imported:
                assert original.size == imported.size, (path.name, name, original.size, imported.size)
                difference = ImageChops.difference(original.convert("RGBA"), imported.convert("RGBA"))
                errors = [band.getextrema()[1] for band in difference.split()]
                # glTF stores roughness in G; R/B are unrelated packed channels.
                if name == "bedrock_roughness":
                    assert errors[1] == 0, (path.name, name, errors)
                else:
                    assert max(errors) == 0, (path.name, name, errors)
            compared += 1
    print(f"PASS: {len(paths)} GLBs, {compared} embedded images, exact color/normal RGBA and sampled roughness-G pixels")


if __name__ == "__main__":
    main()
