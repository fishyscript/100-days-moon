"""One-time, read-only extraction of the excavator's reusable mesh kit.

All outputs stay beside this script. sample_mk1.py uses only the local copies.
"""
import ast
import hashlib
import json
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "stranded-excavator-05"


def extract(filename, names):
    source = (SOURCE / filename).read_text(encoding="utf-8")
    lines = source.splitlines()
    found = []
    for node in ast.parse(source).body:
        name = getattr(node, "name", None)
        if isinstance(node, ast.Assign):
            name = getattr(node.targets[0], "id", None)
        if name in names:
            found.append("\n".join(lines[node.lineno - 1:node.end_lineno]))
    return "\n\n\n".join(found)


header = '''"""Mesh primitives copied verbatim from stranded-excavator-05/build_excavator.py.
Only reusable definitions are included; there are no excavator scene builders.
"""
import math
import random
from pathlib import Path
import bpy
import bmesh
from mathutils import Matrix, Vector
HERE = Path(__file__).resolve().parent
ROOT = "Shield_Generator_MK1"

'''
(HERE / "mesh_kit.py").write_text(header + extract("build_excavator.py", {
    "COLORS", "PALETTE_ORDER", "_state", "material", "xform", "rounded_rect", "Mesh", "finish", "side_faces"
}) + "\n", encoding="utf-8")
(HERE / "real_helpers.py").write_text('''"""Plate, flange and hose helpers copied from the realistic excavator sample."""
from mathutils import Vector
import mesh_kit as b

''' + extract("sample_real.py", {"plate", "offset", "band", "along", "hoses"}) + "\n", encoding="utf-8")
(HERE / "palette_helpers.py").write_text('''"""Palette UV mapping copied from the excavator export kit; no export code."""
import mesh_kit as b

''' + extract("export_excavator.py", {"_palette_uvs"}) + "\n", encoding="utf-8")
shutil.copyfile(SOURCE / "frontier-utility-palette.png", HERE / "frontier-utility-palette.png")
hashes = {name: hashlib.sha256((SOURCE / name).read_bytes()).hexdigest() for name in
          ("build_excavator.py", "sample_real.py", "export_excavator.py", "frontier-utility-palette.png")}
(HERE / "reference-hashes.json").write_text(json.dumps(hashes, indent=2) + "\n", encoding="utf-8")
print("Copied reusable helpers and palette into", HERE)
