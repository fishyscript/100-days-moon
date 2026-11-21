"""Clean a generated Nest Core damage stage so it lines up with stage 1 for a swap.

Run in Blender with assets/models/nest-core/nest-core-stage<N>.blend open, STAGE set:
    exec(open(r"<repo>/assets/models/nest-core/build_core_stage.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/nest-core/build_core_stage.py", "STAGE": 3})

Source: NestCore_Stage<N>_source.glb, the human's image-to-3D output from a damage-stage prompt
in section 2 of assets/concepts/models-to-make-2026-11-20/prompts.md (one material: 2048 px
base colour, packed metallic-roughness, normal; unit scale). Welded, it falls into pieces,
told apart by size and texture colour:
- the chitin cage, the largest piece (dark), plus any other non-red piece (stage 3: a snapped
  rib tip resting 0.15 studs off the shell) -> N<N>_Cage (`Cage`: textured);
- the brightest red piece, the outer crystal shell -> N<N>_Head (`Head`: keeps its cracked
  texture in Roblox, the human's choice, so the glow fades with damage);
- a second, darker red piece if there is one, the inner heart seen through the breaks ->
  N<N>_Heart (`Heart`: Neon, a dimmer red).
If the source comes as one fused piece (stage 2 does), the crystal is told from the cage by
texture colour instead: each face starts as crystal if its texture is strongly red, a sphere
is fitted to those faces, a face stays crystal only if it is red-ish and not outside that sphere
(cracks and chips sit inside it, the ribs wrap round the outside),
and a few rounds of neighbour voting clean up stray faces.
Stage 3 (chosen by the human, 2026-11-20): 5,287 triangles; a third of the shell gone, a dim
heart inside, one snapped rib tip. Stage 2: 5,148 triangles in one piece; the shell cracked all
over with glowing fractures and chipped facets, some ribs snapped.

To line up with stage 1 (build_core.py) for a swap, it uses stage 1's scale (the generator
normalises every output, and the two models' bounds agree within 3%) and stage 1's pivot rule
for height: the pivot sits stage 1's baseBelowPivot above the cage's base, centred on the model,
so the base rests on the same cup floor at the mound's Core socket. Each piece is decimated
(collapse) so the whole core is under 3,000 triangles.

Writes NestCoreStage<N>.fbx and export-report-stage<N>.json (through the creature kit's
export_fbx), and core-report-stage<N>.json.
"""
import importlib
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
STAGE = int(globals().get("STAGE", 3))
SOURCE = os.path.join(HERE, f"NestCore_Stage{STAGE}_source.glb")
PREFIX = f"N{STAGE}_"
STAGE1_REPORT = os.path.join(HERE, "core-report.json")
TRIANGLE_BUDGET = 3000
# share of the triangle target for each part (the source has 1,060 / 414 / 3,813)
SHARES = {"Head": 0.24, "Heart": 0.08, "Cage": 0.68}
TRIANGLE_TARGET = 2900
SHARP_DEGREES = 35.0


def import_source():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)
    bpy.ops.import_scene.gltf(filepath=SOURCE)
    obj = [o for o in bpy.data.objects if o.type == "MESH"][0]
    obj.data.transform(obj.matrix_world)
    obj.matrix_world.identity()
    return obj


def classify(obj):
    """Weld, find the four pieces, and name each face's part."""
    img = bpy.data.images[[n.image.name for n in obj.data.materials[0].node_tree.nodes
                           if n.type == "TEX_IMAGE" and n.image.colorspace_settings.name == "sRGB"][0]]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    uv = bm.loops.layers.uv.active
    bm.faces.ensure_lookup_table()
    piece = {}
    for f in bm.faces:
        if f in piece:
            continue
        stack = [f]
        piece[f] = f.index
        while stack:
            x = stack.pop()
            for e in x.edges:
                for g in e.link_faces:
                    if g not in piece:
                        piece[g] = f.index
                        stack.append(g)
    groups = {}
    for f, k in piece.items():
        groups.setdefault(k, []).append(f)
    if not 1 <= len(groups) <= 6:
        raise RuntimeError(f"expected the cage, the shell and a few more pieces, found {len(groups)}")

    def face_colour(f):
        cols = []
        for loop in f.loops:
            u, v = loop[uv].uv
            cols.append(px[int(min(h - 1, max(0, v * h))), int(min(w - 1, max(0, u * w))), :3])
        c = np.mean(cols, axis=0)
        return float(c[0] - (c[1] + c[2]) / 2)

    if len(groups) == 1:
        labels = by_colour(bm, face_colour)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
        return labels, [{"pieces": 1, "split": "by colour", "crystalFaces": labels.count("Head"),
                         "cageFaces": labels.count("Cage")}]

    def colour(faces):
        cols = []
        for f in faces[:: max(1, len(faces) // 300)]:
            u, v = f.loops[0][uv].uv
            cols.append(px[int(min(h - 1, max(0, v * h))), int(min(w - 1, max(0, u * w))), :3])
        return np.mean(cols, axis=0)

    info = []
    for k, faces in groups.items():
        c = colour(faces)
        info.append({"key": k, "faces": len(faces), "red": float(c[0] - (c[1] + c[2]) / 2), "bright": float(c.sum())})
    info.sort(key=lambda i: -i["faces"])
    cage_key = info[0]["key"]  # the cage is by far the largest piece
    reds = sorted(info[1:], key=lambda i: -i["red"])
    # strongly red pieces: the brightest is the shell, a second (darker) one the heart; the rest join the cage
    crystals = sorted([i for i in reds if i["red"] > 0.2], key=lambda i: -i["bright"])
    if not 1 <= len(crystals) <= 2:
        raise RuntimeError(f"expected one or two red crystal pieces, got {info}")
    part_of = {cage_key: "Cage", crystals[0]["key"]: "Head"}
    if len(crystals) == 2:
        part_of[crystals[1]["key"]] = "Heart"
    labels = [part_of.get(piece[f], "Cage") for f in bm.faces]
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return labels, info


def by_colour(bm, face_colour, strong=0.25, weak=0.12, band=0.07, votes=3):
    """Crystal (Head) or Cage for each face of a fused core: colour, then the orb's sphere, then votes."""
    reds = [face_colour(f) for f in bm.faces]
    centres = [f.calc_center_median() for f in bm.faces]
    seed = [c for c, r in zip(centres, reds) if r > strong]
    if len(seed) < 20:
        raise RuntimeError("too few strongly red faces to find the crystal")
    # least-squares sphere through the seed centres: |p|^2 = 2 p.c + (r^2 - |c|^2)
    a = np.array([[2 * p.x, 2 * p.y, 2 * p.z, 1.0] for p in seed])
    b = np.array([p.length_squared for p in seed])
    sol = np.linalg.lstsq(a, b, rcond=None)[0]
    centre = Vector(sol[:3])
    radius = math.sqrt(max(1e-9, sol[3] + centre.length_squared))
    # red-ish and not outside the orb: the ribs wrap round the outside, while cracks and chips sit inside
    label = ["Head" if r > weak and (1 - 4 * band) * radius < (c - centre).length < (1 + band / 2) * radius else "Cage"
             for c, r in zip(centres, reds)]
    bm.faces.ensure_lookup_table()
    for _ in range(votes):  # majority of edge neighbours, so lone faces follow their surroundings
        nxt = list(label)
        for f in bm.faces:
            near = [label[g.index] for e in f.edges for g in e.link_faces if g is not f]
            if near:
                heads = near.count("Head")
                if heads * 2 > len(near) + 1:
                    nxt[f.index] = "Head"
                elif heads * 2 < len(near) - 1:
                    nxt[f.index] = "Cage"
        label = nxt
    return label


def split(obj, labels):
    out = {}
    for part in [p for p in ("Head", "Heart", "Cage") if p in labels]:
        me = obj.data.copy()
        b = bmesh.new()
        b.from_mesh(me)
        b.faces.ensure_lookup_table()
        bmesh.ops.delete(b, geom=[f for f in b.faces if labels[f.index] != part], context="FACES")
        b.to_mesh(me)
        b.free()
        me.name = PREFIX + part
        o = bpy.data.objects.new(PREFIX + part, me)
        bpy.context.scene.collection.objects.link(o)
        out[part] = o
    me = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(me)
    return out


def triangles(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def decimate(parts):
    ratios = {}
    shares = dict(SHARES)
    if "Heart" not in parts:
        shares["Head"] += shares.pop("Heart")
    for name, o in parts.items():
        want = int(TRIANGLE_TARGET * shares[name])
        have = triangles(o)
        if have <= want:
            ratios[name] = 1.0
            continue
        mod = o.modifiers.new("decimate", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = want / have
        mod.use_collapse_triangulate = True
        with bpy.context.temp_override(object=o, active_object=o):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        ratios[name] = round(want / have, 3)
    return ratios


def shade(o, flat):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for f in bm.faces:
        f.smooth = not flat
    if not flat:
        for e in bm.edges:
            if len(e.link_faces) == 2 and math.degrees(e.calc_face_angle(0.0)) > SHARP_DEGREES:
                e.smooth = False
    bm.to_mesh(o.data)
    bm.free()


def run():
    if KIT not in sys.path:
        sys.path.insert(0, KIT)
    import export_fbx
    importlib.reload(export_fbx)
    with open(STAGE1_REPORT, encoding="utf-8") as fh:
        stage1 = json.load(fh)
    obj = import_source()
    source_tris = triangles(obj)
    labels, info = classify(obj)
    parts = split(obj, labels)
    ratios = decimate(parts)
    # stage 1's scale; pivot centred on the model, stage 1's base offset above the cage's base
    co = [v.co for o in parts.values() for v in o.data.vertices]
    lo = Vector([min(c[i] for c in co) for i in range(3)])
    hi = Vector([max(c[i] for c in co) for i in range(3)])
    scale = stage1["scale"]
    pivot = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + stage1["baseBelowPivot"] / scale))
    m = Matrix.Scale(scale, 4) @ Matrix.Translation(-pivot)
    for o in parts.values():
        o.data.transform(m)
        o.data.update()
    for name, o in parts.items():
        shade(o, flat=name != "Cage")
    allv = [v.co for o in parts.values() for v in o.data.vertices]
    report = {
        "schema": "nest-core-report-1",
        "stage": STAGE,
        "sourceTriangles": source_tris,
        "pieces": info,
        "decimateRatios": ratios,
        "scale": scale,
        "triangles": {name: triangles(o) for name, o in parts.items()},
        "size": [round(max(c[i] for c in allv) - min(c[i] for c in allv), 3) for i in range(3)],
        "baseBelowPivot": round(-min(c.z for c in allv), 3),
        "topAbovePivot": round(max(c.z for c in allv), 3),
        "shellSize": [round(max(v.co[i] for v in parts["Head"].data.vertices) - min(v.co[i] for v in parts["Head"].data.vertices), 3)
                      for i in range(3)],
        "axes": "Blender studs, pivot as stage 1 (base offset matched); Roblox (-Bx, Bz, By)",
    }
    report["triangles"]["total"] = sum(report["triangles"].values())
    if report["triangles"]["total"] > TRIANGLE_BUDGET:
        raise RuntimeError(f"{report['triangles']['total']} triangles over {TRIANGLE_BUDGET}")
    with open(os.path.join(HERE, f"core-report-stage{STAGE}.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    export_fbx.export(PREFIX, os.path.join(HERE, f"NestCoreStage{STAGE}.fbx"),
                      os.path.join(HERE, f"export-report-stage{STAGE}.json"))
    print(json.dumps({k: v for k, v in report.items() if k != "pieces"}, indent=1))
    return report


if __name__ == "__main__":
    run()
