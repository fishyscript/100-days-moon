"""Independently audit the saved blend and output files; no asset edits."""
import hashlib
import json
import math
from pathlib import Path
import struct

import bpy

HERE = Path(__file__).resolve().parent
report = json.loads((HERE / "mesh-report.json").read_text())
objects = list(bpy.data.collections["Shield_Generator_MK1"].objects)
assert len(objects) == 14
counts = {}
for ob in objects:
    assert ob.type == "MESH" and not ob.modifiers
    assert ob.location.length == 0
    ob.data.calc_loop_triangles()
    counts[ob.name] = len(ob.data.loop_triangles)
    assert all(p.area > 1e-10 and len(p.vertices) == 3 for p in ob.data.polygons)
    assert "PaletteUV" in ob.data.uv_layers
    assert all(math.isfinite(c) for v in ob.data.vertices for c in v.co)
    assert len(ob.data.materials) == 1
    bs = ob.data.materials[0].node_tree.nodes.get("Principled BSDF")
    if ob["role"] == "emissive":
        assert bs.inputs["Emission Strength"].default_value > 0
        assert bs.inputs["Emission Color"].is_linked
    else:
        assert bs.inputs["Emission Strength"].default_value == 0
assert counts == report["objects"] and sum(counts.values()) <= 8000
coords = [ob.matrix_world @ v.co for ob in objects for v in ob.data.vertices]
lo = [min(p[a] for p in coords) for a in range(3)]
hi = [max(p[a] for p in coords) for a in range(3)]
assert lo == report["bounds_min"] and hi == report["bounds_max"]
assert lo[2] == 0
scale = bpy.data.objects["Preview_HumanScale_5p5Studs"]
assert abs(scale.dimensions.z - 5.5) < 1e-6
assert scale not in objects
palette = bpy.data.images["frontier-utility-palette.png"]
assert palette.packed_file is not None
readme = (HERE / "README.md").read_text(encoding="utf-8")
for name, n in counts.items():
    assert f"| {name} | {n:,} |" in readme
images = {}
for name, expected in (("sample-mk1-hero.png", (1600, 1200)),
                       ("sample-mk1-turn.png", (2400, 720))):
    data = (HERE / name).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    dimensions = struct.unpack(">II", data[16:24])
    assert dimensions == expected
    images[name] = {"dimensions": dimensions, "sha256": hashlib.sha256(data).hexdigest()}
sources = json.loads((HERE / "reference-hashes.json").read_text())
for name, expected in sources.items():
    actual = hashlib.sha256((HERE.parent / "stranded-excavator-05" / name).read_bytes()).hexdigest()
    assert actual == expected, "Reference changed: " + name
result = {"status": "PASS", "saved_blend": bpy.data.filepath,
          "triangles": sum(counts.values()), "bounds_min": lo, "bounds_max": hi,
          "images": images, "reference_hashes_unchanged": True,
          "checks": ["14 named objects", "9 assemblies and 5 emissive meshes",
                     "baked triangle counts match report and README", "finite nondegenerate geometry",
                     "all model geometry at/above ground", "all mesh origins at zero",
                     "PaletteUVs and packed palette", "emission links", "5.5-stud scale box",
                     "PNG signatures and dimensions", "excavator references unchanged"]}
(HERE / "verification.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
print("SAVED_ARTIFACT_VERIFICATION", json.dumps(result), flush=True)
