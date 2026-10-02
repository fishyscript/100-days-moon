"""Compare every embedded GLB texture with source pixels; optional --bold-v3."""

import hashlib
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image, ImageChops


ROOT = Path(__file__).resolve().parent.parent
if sys.argv[1:] not in ([], ["--bold-v3"]):
    raise ValueError("Supported argument: --bold-v3 (default is detail-v2)")
BOLD_V3 = sys.argv[1:] == ["--bold-v3"]
REVISION = "bold-v3" if BOLD_V3 else "detail-v2"
OUT = ROOT / f"assets/models/lunar-art-sample/{REVISION}/import"
BUNDLE = OUT / ("MoonTerrainArtSample_BoldV3.glb" if BOLD_V3 else "MoonTerrainArtSample_DetailV2.glb")
MAPS = ROOT / f"assets/materials/lunar-terrain/{REVISION}"
ORES = ROOT / f"assets/models/lunar-ores/{REVISION}"


def verify():
    raw = BUNDLE.read_bytes()
    magic, version, size = struct.unpack_from("<III", raw)
    assert magic == 0x46546C67 and version == 2 and size == len(raw), "Invalid GLB header"
    chunks = {}
    offset = 12
    while offset < len(raw):
        length, kind = struct.unpack_from("<II", raw, offset)
        offset += 8
        assert offset + length <= len(raw), "Truncated GLB chunk"
        chunks[kind] = raw[offset:offset + length]
        offset += length
    document = json.loads(chunks[0x4E4F534A])
    binary = chunks[0x004E4942]
    sources = {p.stem: p for p in MAPS.glob("*.png")}
    sources.update({p.stem: p for p in ORES.glob("*_mineral_color.png")})
    assert len(sources) == 12, "Expected nine shared maps and three mineral colors"
    images = document["images"]
    assert len(images) == len(sources), "Wrong embedded image count"
    assert {image["name"] for image in images} == set(sources), "Wrong embedded image names"
    results = []
    for image_index, entry in enumerate(images):
        assert entry["mimeType"] == "image/png" and "uri" not in entry, "Texture is not an embedded PNG"
        view = document["bufferViews"][entry["bufferView"]]
        assert view.get("buffer", 0) == 0, "Unexpected image buffer"
        start = view.get("byteOffset", 0)
        image_bytes = binary[start:start + view["byteLength"]]
        source = sources[entry["name"]]
        with Image.open(io.BytesIO(image_bytes)) as packed, Image.open(source) as original:
            packed_pixels, source_pixels = packed.convert("RGBA"), original.convert("RGBA")
            assert packed_pixels.size == source_pixels.size, f"Image size changed: {entry['name']}"
            channels = "RGBA"
            if entry["name"].endswith("_roughness"):
                # glTF packs roughness into G; its R/B channels are not roughness data.
                references = []
                for material in document["materials"]:
                    pbr = material.get("pbrMetallicRoughness", {})
                    texture = pbr.get("metallicRoughnessTexture")
                    if texture and document["textures"][texture["index"]]["source"] == image_index:
                        references.append(pbr)
                assert references, f"Unbound roughness map: {entry['name']}"
                assert all(pbr.get("metallicFactor", 1) == 0 and pbr.get("roughnessFactor", 1) == 1 for pbr in references), "Unexpected roughness/metalness factor"
                difference = ImageChops.difference(packed_pixels.getchannel("G"), source_pixels.getchannel("G"))
                max_channel_error = difference.getextrema()[1]
                channels = "G (glTF roughness); nonmetallic material factors verified"
            else:
                difference = ImageChops.difference(packed_pixels, source_pixels)
                max_channel_error = max(high for low, high in difference.getextrema())
            assert max_channel_error == 0, f"Image pixels changed: {entry['name']}"
            results.append({"name": entry["name"], "source": source.relative_to(ROOT).as_posix(),
                            "size": list(packed_pixels.size), "pixelsCompared": packed_pixels.width * packed_pixels.height,
                            "channelsCompared": channels, "maxChannelError": max_channel_error, "sourceSha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                            "rgbaSha256": hashlib.sha256(source_pixels.tobytes()).hexdigest()})
    report = {"status": "passed", "revision": REVISION, "method": "Every pixel: RGBA for color/normal; glTF G channel for roughness, with nonmetallic factors verified. Not sampling.",
              "bundleSha256": hashlib.sha256(raw).hexdigest(), "textures": results, "studioVerified": False}
    (OUT / "texture-embedding-verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"PASS all {len(results)} embedded textures match source pixels exactly")


if __name__ == "__main__":
    verify()
