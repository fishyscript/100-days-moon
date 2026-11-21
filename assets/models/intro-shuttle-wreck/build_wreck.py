"""Clean the generated shuttle wreck for the run intro's falling shot.

Run in Blender with assets/models/intro-shuttle-wreck/intro-shuttle-wreck.blend open:
    exec(open(r"<repo>/assets/models/intro-shuttle-wreck/build_wreck.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/intro-shuttle-wreck/build_wreck.py"})

Source: IntroShuttleWreck_source.glb, the human's output from section 4 of
assets/concepts/models-to-make-2026-11-20/prompts.md: the torn rear half of the Selene 12
(5,050 triangles, one material with 2048 px base colour, packed metallic-roughness and normal
maps, no emissive map, unit scale, torn end at -X).

It replaces the falling fireball stand-in in RunIntroEffects, which sits on the sky shot's near
stage (RUN_INTRO.SKY_STAGE.NEAR_SCALE 0.12) and is FIREBALL.DIAMETER (5) studs across. So the
wreck is built at that stage's size, LENGTH studs long, not at the ship's real size.

- Welded (the generator splits vertices along UV seams; UVs are per corner, so they survive).
- Turned so the torn end faces -Y (Roblox -Z, where the ship's nose was) and the engines +Y,
  scaled to LENGTH along its length, centred on its bounding box (the pivot).
- Shaded smooth with edges over SHARP_DEGREES marked sharp (hard-surface hull).
- Attachment points written to wreck-report.json: the torn edge's centre (fire and smoke trail,
  glow light) and the two engine exhausts.
- Exported through the creature kit's export_fbx as one object, ISW_Hull (1024 px maps,
  metalness and roughness split for Open Cloud): IntroShuttleWreck.fbx and export-report.json.
"""
import importlib
import json
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
SOURCE = os.path.join(HERE, "IntroShuttleWreck_source.glb")
REPORT = os.path.join(HERE, "wreck-report.json")
LENGTH = 5.0           # studs, torn tip to engine nozzles, on the near stage
SHARP_DEGREES = 30.0
WELD = 1e-5
TORN_ZONE = 0.12       # the trail sits this far back from the torn tip (fraction of the length)
ENGINE_ZONE = 0.05     # the rearmost slice that holds the engine nozzles


def import_source():
    for o in list(bpy.data.objects):
        if o.name.startswith(("ISW_", "Mesh_0")):
            mesh = o.data if o.type == "MESH" else None
            bpy.data.objects.remove(o, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=SOURCE)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    if len(meshes) != 1:
        raise RuntimeError(f"expected one mesh in the source, got {len(meshes)}")
    obj = meshes[0]
    for o in new:
        if o is not obj:
            bpy.data.objects.remove(o, do_unlink=True)
    obj.parent = None
    obj.data.transform(obj.matrix_world)
    obj.matrix_world.identity()
    obj.name = obj.data.name = "ISW_Hull"
    return obj


def clean(obj):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    before = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    welded = before - len(bm.verts)
    # torn end from -X to -Y: a quarter turn about Z
    bmesh.ops.transform(bm, matrix=Matrix.Rotation(np.pi / 2, 4, "Z"), verts=bm.verts)
    co = np.array([v.co[:] for v in bm.verts])
    lo, hi = co.min(axis=0), co.max(axis=0)
    scale = LENGTH / (hi[1] - lo[1])
    centre = (lo + hi) / 2
    for v in bm.verts:
        v.co = (v.co - type(v.co)(centre)) * scale
    bm.normal_update()
    for e in bm.edges:
        e.smooth = True
        if len(e.link_faces) == 2 and e.calc_face_angle(0) > np.radians(SHARP_DEGREES):
            e.smooth = False
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(me)
    bm.free()
    if hasattr(me, "use_auto_smooth"):
        me.use_auto_smooth = False
    me.update()
    return {"welded": welded, "scale": scale}


def attachments(obj):
    co = np.array([v.co[:] for v in obj.data.vertices])
    lo, hi = co.min(axis=0), co.max(axis=0)
    length = hi[1] - lo[1]
    # the torn edge: the cross-section's centre a little behind the tip
    y_trail = lo[1] + TORN_ZONE * length
    ring = co[np.abs(co[:, 1] - y_trail) < 0.04 * length]
    trail = [float((ring[:, 0].min() + ring[:, 0].max()) / 2), y_trail, float((ring[:, 2].min() + ring[:, 2].max()) / 2)]
    # the engine nozzles: the rearmost slice, split left and right
    rear = co[co[:, 1] > hi[1] - ENGINE_ZONE * length]
    engines = {}
    # the ship faces -Y (Roblox -Z), so its left is Blender +X (Roblox -X), like FIRE_TRAIL_OFFSET's left pod
    for name, side in (("EngineLeft", 1), ("EngineRight", -1)):
        pts = rear[rear[:, 0] * side > 0.05 * length]
        if len(pts) == 0:
            raise RuntimeError(f"no {name} vertices in the rear slice")
        engines[name] = [float(pts[:, 0].mean()), float(hi[1]), float(pts[:, 2].mean())]
    points = {"Trail": trail, **engines}
    return {name: {"blender": [round(v, 4) for v in p], "roblox": [round(-p[0], 4), round(p[2], 4), round(p[1], 4)]}
            for name, p in points.items()}


def run():
    obj = import_source()
    info = clean(obj)
    points = attachments(obj)
    if KIT not in sys.path:
        sys.path.insert(0, KIT)
    import export_fbx
    importlib.reload(export_fbx)
    export = export_fbx.export("ISW_", os.path.join(HERE, "IntroShuttleWreck.fbx"), os.path.join(HERE, "export-report.json"))
    report = {
        "schema": "intro-shuttle-wreck-1",
        "source": os.path.basename(SOURCE),
        "axes": "Blender: 1 BU = 1 stud, torn end -Y, engines +Y, +Z up; Roblox (-X, Z, Y); origin = bounding-box centre",
        "length": LENGTH, "scale": round(info["scale"], 6), "welded_vertices": info["welded"],
        "triangles": export["triangles"], "bounds_min": export["bounds_min"], "bounds_max": export["bounds_max"],
        "attachments": points,
    }
    with open(REPORT, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    print("wreck", report["triangles"], "triangles, bounds", report["bounds_min"], report["bounds_max"])
    print("attachments", {k: v["roblox"] for k, v in points.items()})
    return obj


if __name__ == "__main__":
    run()
