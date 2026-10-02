"""Require exact repair topology, texture paths and native-scale export bounds."""
import bpy, json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(OUT / "Expedition_Material_Repairs.fbx"))
spec = json.loads((OUT / "material-repairs.json").read_text())
actual = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
assert set(actual) == {s["name"] for s in spec["meshes"]}
errors = []
for s in spec["meshes"]:
    o = actual[s["name"]]
    ps = [o.matrix_world @ v.co / 0.01 for v in o.data.vertices]
    for k, fn in [("min", min), ("max", max)]:
        for i in range(3):
            error = abs(fn(p[i] for p in ps) - s[k][i])
            assert error < 0.002, (s["name"], error)
            errors.append(error)
    assert len(o.data.uv_layers) == 1
for img in bpy.data.images:
    assert Path(bpy.path.abspath(img.filepath)).is_file(), img.filepath
    img.reload()
    assert len(img.pixels) > 0, img.name
    assert img.has_data and img.size[0] > 0, img.name
report = {"status": "PASS", "assembliesReplaced": len(spec["replaced"]), "meshes": len(actual),
          "textureImages": len(bpy.data.images), "maxBoundsErrorStuds": max(errors)}
(OUT / "material-repairs-validation.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report))
