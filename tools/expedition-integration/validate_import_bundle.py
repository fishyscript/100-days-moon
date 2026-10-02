"""Check FBX round-trip bounds before using Studio's importer."""
import json
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"
manifest = json.loads((OUT / "import-manifest.json").read_text())
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.fbx(filepath=str(OUT / "Expedition_Import.fbx"))
failures = []
count = 0
for asset in manifest["assets"]:
    offset = Vector(asset["offset"])
    for spec in asset["meshes"]:
        mesh = bpy.data.objects.get(spec["name"])
        if mesh is None or mesh.type != "MESH":
            failures.append(f"Missing {spec['name']}")
            continue
        corners = [mesh.matrix_world @ Vector(c) - offset for c in mesh.bound_box]
        for axis in range(3):
            for key, actual in [("min", min(c[axis] for c in corners)), ("max", max(c[axis] for c in corners))]:
                if abs(actual - spec[key][axis]) > 0.002:
                    failures.append(f"{spec['name']} axis {axis} {key}: {actual} vs {spec[key][axis]}")
        if len(mesh.data.uv_layers) != 1:
            failures.append(f"{spec['name']} needs one UV layer, got {len(mesh.data.uv_layers)}")
        count += 1
report = {"status": "PASS" if not failures else "FAIL", "assets": len(manifest["assets"]), "meshes": count, "failures": failures}
(OUT / "import-bundle-validation.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps({**report, "failures": failures[:10]}))
assert not failures, failures[:10]
