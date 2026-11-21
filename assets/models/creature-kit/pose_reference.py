"""Sample Blender's own posed part matrices from a body's baked clip actions (shared kit).

Run in Blender with the body's .blend open, after the clips are baked:
    import pose_reference; pose_reference.write(rig, clip_names, r"<dir>\\anims\\pose-reference.json")

For every clip, every `every`-th sample of anims/<clip>.json and its last one, the
scene is set to that frame of the action and each part mesh's matrix_world is
recorded (Blender axes; rest world -> posed world, since each mesh sits at its rest
position under its joint empty). tools/model-install/build_creature_export.py
compares its KeyframeSequences against these, so its Euler order, axis conversion
and root translation are checked against Blender's evaluation, not against
themselves.
"""
import json
import os

import bpy


def write(rig, clip_names, path, every=6):
    meshes = sorted((o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(rig.mesh_prefix)),
                    key=lambda o: o.name)
    out = {"schema": "creature-pose-reference-1", "body": rig.body,
           "matrix": "per part mesh: rotation rows r (3x3) and translation t, Blender axes, rest world -> posed world",
           "clips": {}}
    sc = bpy.context.scene
    for name in clip_names:
        with open(os.path.join(rig.out_dir, f"{name}.json"), encoding="utf-8") as fh:
            clip = json.load(fh)
        rig.use(name)
        n = len(clip["keyframes"])
        samples = []
        for i in sorted(set(range(0, n, every)) | {n - 1}):
            sc.frame_set(1 + i)
            parts = {}
            for o in meshes:
                m = o.matrix_world
                parts[o.name] = {"r": [[round(m[r][c], 6) for c in range(3)] for r in range(3)],
                                 "t": [round(m[r][3], 5) for r in range(3)]}
            samples.append({"time": clip["keyframes"][i]["time"], "parts": parts})
        out["clips"][name] = samples
    rig.rest()
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(out, fh, separators=(",", ":"))
        fh.write("\n")
    return {k: len(v) for k, v in out["clips"].items()}
