"""Check every embedded combined-GLB image against its source PNG pixels."""

import hashlib
import io
import json
import struct
from pathlib import Path

from PIL import Image, ImageChops

OUT = Path(__file__).resolve().parent
MAPS = OUT.parents[3] / "assets/materials/lunar-terrain/bold-v3/rough-pass"


def main():
    path = OUT / "LunarOreChunk4_All45.glb"
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20+n])
    offset = 20+n
    binary = data[offset+8:offset+8+struct.unpack_from("<I", data, offset)[0]]
    assert len(doc["images"]) == 12
    results = {}
    for image in doc["images"]:
        name = image["name"]
        source_path = (MAPS if name.startswith("bedrock_") else OUT) / f"{name}.png"
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset",0)
        embedded = Image.open(io.BytesIO(binary[start:start+view["byteLength"]])).convert("RGBA")
        source = Image.open(source_path).convert("RGBA")
        assert source.size == embedded.size, name
        differences = ImageChops.difference(embedded,source)
        maxima = [band.getextrema()[1] for band in differences.split()]
        # glTF repacks roughness into the green channel. Only G is sampled.
        if name.endswith("roughness"):
            assert maxima[1] == 0, (name,maxima)
        else:
            assert max(maxima) == 0, (name,maxima)
        results[name] = {"dimensions":list(source.size),"maxRgbaError":maxima,
                         "sourceSha256":hashlib.sha256(source_path.read_bytes()).hexdigest()}
    output = {"status":"passed","combinedSha256":hashlib.sha256(data).hexdigest(),
              "fullPixelsVerified":sum(v["dimensions"][0]*v["dimensions"][1] for v in results.values()),
              "results":results}
    (OUT/"image-verification.json").write_text(json.dumps(output,indent=2)+"\n")
    print("PASS",len(results),"embedded images,",output["fullPixelsVerified"],"source pixels")


if __name__ == "__main__":
    main()
