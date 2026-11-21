"""Clean the generated Alien Nest mound and get it ready for Roblox.

Run in Blender with assets/models/alien-nest/alien-nest.blend open:
    exec(open(r"<repo>/assets/models/alien-nest/build_nest.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/alien-nest/build_nest.py"})

Source: AlienNest_Mound_source.glb, the human's image-to-3D output from section 1 of
assets/concepts/models-to-make-2026-11-20/prompts.md (2,836 triangles, one material with
2048 px base colour, packed metallic-roughness and normal maps, unit scale).

What the generator left, and what this does about it:
- Vertices split along every UV seam (264 islands): welded (UVs are per corner, so they
  survive). Then 25 islands remain: the mound and 24 egg pods, open-backed shells sitting
  on the surface (all within 0.05 studs of it), kept as they are.
- One 4-edge hole at the foot of the mound (left side): filled.
- Unit scale: scaled 23x, so the mound is 22 studs across, like the placeholder's 22-stud
  base, which leaves flat ground for the sockets at 13 studs and beyond in the 30 x 30
  footprint. The empty cup on top is then 4.6 studs wide, its floor 4.4 studs up and its
  rim 6.5. The Nest Core (6.6 studs tall, docs/assets/nest-core.md) stands in it with its base
  at the cup floor and its pivot at 8.61; its lower claws sink into the bowl's sides.
- Centred on its base, base on the ground (z = 0), front -Y kept: the smooth resin band
  that runs from the cup down to the ground on the -Y side is the walkable slope.
- Hard edges kept: faces shade smooth with edges sharper than SHARP_DEGREES marked sharp.

Writes the object AN_Mound (one mesh, one material), and through the creature kit's
export_fbx: AlienNest_Mound.fbx (1024 px maps, metalness and roughness split for Open
Cloud) and export-report.json; heightmap.json (top-surface height on a 0.5-stud grid,
Blender axes) for tools/model-install/build_nest_install_spec.py, which places the
colliders and checks the sockets.
"""
import importlib
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
SOURCE = os.path.join(HERE, "AlienNest_Mound_source.glb")
SCALE = 23.0
SHARP_DEGREES = 35.0
WELD = 1e-5
GRID_STEP = 0.5
GRID_HALF = 15.0  # the 30 x 30 footprint


def import_source():
    for o in list(bpy.data.objects):
        if o.name.startswith(("AN_", "Mesh_0")):
            mesh = o.data if o.type == "MESH" else None
            bpy.data.objects.remove(o, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)  # earlier imports
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=SOURCE)
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if len(new) != 1:
        raise RuntimeError(f"expected one mesh in the GLB, got {[o.name for o in new]}")
    obj = new[0]
    obj.name = obj.data.name = "AN_Mound"
    return obj


def clean(obj):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    report = {"sourceVerts": len(bm.verts), "sourceTris": sum(len(f.verts) - 2 for f in bm.faces)}
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    # the main island is the mound; fill its holes (the egg pods' open backs are left alone)
    bm.verts.ensure_lookup_table()
    island = {}
    for v in bm.verts:
        if v in island:
            continue
        stack, members = [v], []
        island[v] = v.index
        while stack:
            x = stack.pop()
            members.append(x)
            for e in x.link_edges:
                w = e.other_vert(x)
                if w not in island:
                    island[w] = v.index
                    stack.append(w)
    sizes = {}
    for v, key in island.items():
        sizes[key] = sizes.get(key, 0) + 1
    main = max(sizes, key=sizes.get)
    holes = [e for e in bm.edges if e.is_boundary and island[e.verts[0]] == main]
    filled = bmesh.ops.holes_fill(bm, edges=holes, sides=0)["faces"]
    bmesh.ops.triangulate(bm, faces=filled)
    for f in bm.faces:
        f.smooth = True
    sharp = 0
    for e in bm.edges:
        if len(e.link_faces) == 2 and math.degrees(e.calc_face_angle(0.0)) > SHARP_DEGREES:
            e.smooth = False
            sharp += 1
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if island[f.verts[0]] == main])
    bm.to_mesh(me)
    report.update({"weldedVerts": len(bm.verts), "islands": len(sizes), "holesFilled": len(holes),
                   "filledFaces": len(filled), "sharpEdges": sharp})
    bm.free()
    me.update()
    return report


def place(obj):
    obj.data.transform(obj.matrix_world)
    obj.matrix_world.identity()
    co = [v.co for v in obj.data.vertices]
    base = [c for c in co if c.z < min(v.z for v in co) + 0.004]
    cx = (min(c.x for c in base) + max(c.x for c in base)) / 2
    cy = (min(c.y for c in base) + max(c.y for c in base)) / 2
    lowest = min(c.z for c in co)
    from mathutils import Matrix
    obj.data.transform(Matrix.Scale(SCALE, 4) @ Matrix.Translation((-cx, -cy, -lowest)))
    obj.data.update()


def heightmap(obj):
    me = obj.data
    tree = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])
    n = int(round(2 * GRID_HALF / GRID_STEP)) + 1
    rows = []
    for j in range(n):
        y = -GRID_HALF + j * GRID_STEP
        row = []
        for i in range(n):
            x = -GRID_HALF + i * GRID_STEP
            hit = tree.ray_cast(Vector((x, y, 50.0)), Vector((0, 0, -1)))
            row.append(round(hit[0].z, 3) if hit[0] is not None else 0.0)
        rows.append(row)
    # the cup: lowest top-surface point within 2 studs of the centre, and the rim around it
    cup = min(tree.ray_cast(Vector((x * 0.25, y * 0.25, 50.0)), Vector((0, 0, -1)))[0].z
              for x in range(-8, 9) for y in range(-8, 9) if math.hypot(x, y) <= 8)
    return {"schema": "heightmap-1", "axes": "Blender studs: +X right, -Y front, +Z up; z of the top surface",
            "step": GRID_STEP, "origin": [-GRID_HALF, -GRID_HALF], "size": n, "rows": rows,
            "cupFloorZ": round(cup, 3)}


def run():
    if KIT not in sys.path:
        sys.path.insert(0, KIT)
    import export_fbx
    importlib.reload(export_fbx)
    obj = import_source()
    report = clean(obj)
    place(obj)
    me = obj.data
    me.calc_loop_triangles()
    co = [v.co for v in me.vertices]
    report.update({"triangles": len(me.loop_triangles),
                   "size": [round(max(c[i] for c in co) - min(c[i] for c in co), 3) for i in range(3)],
                   "min": [round(min(c[i] for c in co), 3) for i in range(3)],
                   "max": [round(max(c[i] for c in co), 3) for i in range(3)]})
    hm = heightmap(obj)
    report["cupFloorZ"] = hm["cupFloorZ"]
    with open(os.path.join(HERE, "heightmap.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(hm, fh, separators=(",", ":"))
        fh.write("\n")
    exported = export_fbx.export("AN_", os.path.join(HERE, "AlienNest_Mound.fbx"),
                                 os.path.join(HERE, "export-report.json"))
    report["exportedTriangles"] = exported["triangles"]
    print(json.dumps(report, indent=1))
    return report


if __name__ == "__main__":
    run()
