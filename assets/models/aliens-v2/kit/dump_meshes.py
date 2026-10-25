"""Dump a built alien's rest meshes to <slug>/.runtime/meshes.npz for numpy-only tools.

Run through Blender (it opens <importModelName>.blend):
    blender --background --factory-startup --python kit/dump_meshes.py -- <body folder>
The archive holds per-object vertices, triangles, part, colour and name, so gait
authoring and previews can run in Blender's bundled Python without bpy.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from build_common import meshes_from_scene  # noqa: E402


def main():
    folder = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    config = json.loads((folder / "body.json").read_text())
    bpy.ops.wm.open_mainfile(filepath=str(folder / f"{config['importModelName']}.blend"))
    data = {}
    meta = []
    for i, mesh in enumerate(meshes_from_scene()):
        data[f"v{i}"] = np.asarray(mesh.vertices, float)
        data[f"t{i}"] = np.asarray(mesh.triangles(), np.int32)
        meta.append({"name": mesh.name, "part": mesh.part, "colour": mesh.colour})
    data["meta"] = np.array(json.dumps(meta))
    out = folder / ".runtime" / "meshes.npz"
    out.parent.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(out, **data)
    print("DUMPED", len(meta), "meshes to", out, flush=True)


main()
