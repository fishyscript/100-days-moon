"""Clean the generated Nest Core (stage 1, full health) and get it ready for Roblox.

Run in Blender with assets/models/nest-core/nest-core.blend open:
    exec(open(r"<repo>/assets/models/nest-core/build_core.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/nest-core/build_core.py"})

Source: NestCore_Stage1_source.glb, the human's image-to-3D output from section 2 (stage 1) of
assets/concepts/models-to-make-2026-11-20/prompts.md: 3,154 triangles, one material with
2048 px base colour, packed metallic-roughness and normal maps, unit scale, closed.

- Welded at the UV seams, it is two pieces: the faceted crystal orb (92 vertices) and the
  chitin claw cage with its flat base. They become two objects, so the crystal can glow in
  Roblox (Neon; a SurfaceAppearance has no emissive):
  - NC_Head: the crystal. `Head` in Roblox, so the health bar sits on top.
  - NC_Cage: the cage, keeping the texture.
- The cage is decimated (collapse) so the whole core stays under TRIANGLE_BUDGET.
- The pivot is the orb's centre (the enemy's HumanoidRootPart sits there, and NestSystem
  spawns it with its pivot at the Core socket). The orb is faceted and a little uneven, so it is
  scaled by its inscribed radius (the nearest facet to the centre) to INSCRIBED_RADIUS: it then
  encloses the placeholder mound's 4-stud Core ball everywhere, so hits land on the enemy.

Writes the objects, AlienNest-style through the creature kit's export_fbx: NestCore.fbx
(1024 px maps) and export-report.json, and core-report.json (orb diameter, overall size, how
far the base sits below the pivot) for the mound's Core socket and the install spec.
"""
import importlib
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
SOURCE = os.path.join(HERE, "NestCore_Stage1_source.glb")
INSCRIBED_RADIUS = 2.1  # > 2, the placeholder mound's 4-stud Core ball
TRIANGLE_BUDGET = 3000
TRIANGLE_TARGET = 2900
SHARP_DEGREES = 35.0
WELD = 1e-5


def import_source():
    for o in list(bpy.data.objects):
        if o.name.startswith(("NC_", "Mesh_0")):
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
    obj.data.transform(obj.matrix_world)
    obj.matrix_world.identity()
    return obj


def split(obj):
    """Weld, then split into the crystal (smaller island) and the cage; returns (head, cage)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    bm.faces.ensure_lookup_table()
    island = {}
    for f in bm.faces:
        if f in island:
            continue
        stack = [f]
        island[f] = f.index
        while stack:
            x = stack.pop()
            for e in x.edges:
                for g in e.link_faces:
                    if g not in island:
                        island[g] = f.index
                        stack.append(g)
    sizes = {}
    for key in island.values():
        sizes[key] = sizes.get(key, 0) + 1
    if len(sizes) != 2:
        raise RuntimeError(f"expected the crystal and the cage, found {len(sizes)} pieces")
    crystal_key = min(sizes, key=sizes.get)
    piece = [island[f] for f in bm.faces]  # by face index, which survives to_mesh
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    # separate the crystal's faces into their own object
    head_mesh = obj.data.copy()
    cage_mesh = obj.data
    for me, keep_crystal in ((head_mesh, True), (cage_mesh, False)):
        b = bmesh.new()
        b.from_mesh(me)
        b.faces.ensure_lookup_table()
        drop = [f for f in b.faces if (piece[f.index] == crystal_key) != keep_crystal]
        bmesh.ops.delete(b, geom=drop, context="FACES")
        b.to_mesh(me)
        b.free()
        me.update()
    head = bpy.data.objects.new("NC_Head", head_mesh)
    head_mesh.name = "NC_Head"
    bpy.context.scene.collection.objects.link(head)
    obj.name = cage_mesh.name = "NC_Cage"
    return head, obj


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def decimate(cage, head):
    room = TRIANGLE_TARGET - triangles(head)
    have = triangles(cage)
    if have <= room:
        return 1.0
    ratio = room / have
    mod = cage.modifiers.new("decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = cage
    with bpy.context.temp_override(object=cage, active_object=cage):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return ratio


def shade(obj, flat=False):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for f in bm.faces:
        f.smooth = not flat
    if not flat:
        for e in bm.edges:
            if len(e.link_faces) == 2 and math.degrees(e.calc_face_angle(0.0)) > SHARP_DEGREES:
                e.smooth = False
    bm.to_mesh(obj.data)
    bm.free()


def inscribed_radius(obj, centre):
    me = obj.data
    return min(abs((centre - me.vertices[p.vertices[0]].co).dot(p.normal)) for p in me.polygons)


def place(head, cage):
    co = [v.co for v in head.data.vertices]
    lo = Vector([min(c[i] for c in co) for i in range(3)])
    hi = Vector([max(c[i] for c in co) for i in range(3)])
    centre = (lo + hi) / 2
    head.data.update()
    scale = INSCRIBED_RADIUS / inscribed_radius(head, centre)
    m = Matrix.Scale(scale, 4) @ Matrix.Translation(-centre)
    for o in (head, cage):
        o.data.transform(m)
        o.data.update()
    return scale


def run():
    if KIT not in sys.path:
        sys.path.insert(0, KIT)
    import export_fbx
    importlib.reload(export_fbx)
    src = import_source()
    source_tris = triangles(src)
    head, cage = split(src)
    ratio = decimate(cage, head)
    scale = place(head, cage)
    shade(head, flat=True)  # faceted crystal
    shade(cage)
    allv = [v.co for o in (head, cage) for v in o.data.vertices]
    hv = [v.co for v in head.data.vertices]
    report = {
        "schema": "nest-core-report-1",
        "sourceTriangles": source_tris,
        "decimateRatio": round(ratio, 3),
        "scale": round(scale, 4),
        "triangles": {"Head": triangles(head), "Cage": triangles(cage)},
        "orbDiameter": round(max(max(c[i] for c in hv) - min(c[i] for c in hv) for i in range(3)), 3),
        "orbSize": [round(max(c[i] for c in hv) - min(c[i] for c in hv), 3) for i in range(3)],
        "orbInscribedRadius": round(inscribed_radius(head, Vector()), 3),
        "size": [round(max(c[i] for c in allv) - min(c[i] for c in allv), 3) for i in range(3)],
        "baseBelowPivot": round(-min(c.z for c in allv), 3),
        "topAbovePivot": round(max(c.z for c in allv), 3),
        "baseRadius": round(max(math.hypot(c.x, c.y) for c in allv if c.z < min(v.z for v in allv) + 0.6), 3),
        "axes": "Blender studs, pivot at the orb's centre; Roblox (-Bx, Bz, By)",
    }
    report["triangles"]["total"] = report["triangles"]["Head"] + report["triangles"]["Cage"]
    if report["triangles"]["total"] > TRIANGLE_BUDGET:
        raise RuntimeError(f"{report['triangles']['total']} triangles over {TRIANGLE_BUDGET}")
    with open(os.path.join(HERE, "core-report.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    export_fbx.export("NC_", os.path.join(HERE, "NestCore.fbx"), os.path.join(HERE, "export-report.json"))
    print(json.dumps(report, indent=1))
    return report


if __name__ == "__main__":
    run()
