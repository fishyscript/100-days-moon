"""Convert glTF's packed green roughness channel to Roblox's grayscale map."""
import json
from pathlib import Path
from PIL import Image
OUT = Path(__file__).resolve().parents[2] / "assets/models/expedition-runtime"
contract = json.loads((OUT / "texture-contract.json").read_text())
names = sorted({f for maps in contract["meshes"].values() for f in maps.get("RoughnessMap", [])})
result = {}
for name in names:
    image = Image.open(OUT / name).convert("RGB")
    channel = image.getchannel("G")
    destination = "roughness-" + name.removeprefix("map-")
    channel.convert("RGB").save(OUT / destination)
    assert Image.open(OUT / destination).getchannel("R").tobytes() == channel.tobytes()
    result[name] = destination
(OUT / "roughness-conversion.json").write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result))
