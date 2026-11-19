"""Plane cuts that split a generated creature mesh into rigid segments (shared kit).

Run inside Blender (live MCP or background). Units: 1 BU = 1 stud, +X is the
creature's right, -Y front, +Z up, origin on the ground (same as the alien kit).

cut() bisects only the faces in an optional box, flood fills from a seed
point on the positive side of the plane without crossing the new cut edges,
and moves that component into a new object. If the flood leaves the box the cut didn't close
a loop around the limb, so it aborts without changing anything. Cut faces are
capped and mapped to a dark texel of the baked texture, so every segment stays
a closed shell with one material.
"""
import bmesh
import bpy
import numpy as np
from mathutils import Vector

CAP_RGB = (0.035, 0.03, 0.032)  # near-black chitin, matches the gaps between plates
MOUTH_RGB = (0.54, 0.17, 0.32)  # median inner-mouth colour sampled from the jaw, for the jaw cut
_cap_uv = {}


def _texture_pixels(obj, want):
    """Pixels of the material's base colour ('base') or metallic-roughness ('mr') image."""
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        for node in mat.node_tree.nodes:
            if node.type != "TEX_IMAGE" or not node.image:
                continue
            name = node.image.name.lower()
            is_mr = "metallic" in name or "rough" in name
            if (want == "mr") == is_mr and "normal" not in name:
                img = node.image
                w, h = img.size
                return np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4), w, h
    if want == "mr":
        return None, 0, 0
    raise RuntimeError("no base colour texture found")


def _blocks(px, size):
    """Mean and spread of each size x size pixel block."""
    h, w = px.shape[:2]
    b = px[: h // size * size, : w // size * size, :3].reshape(h // size, size, w // size, size, 3)
    return b.mean(axis=(1, 3)), b.std(axis=(1, 3)).sum(axis=2)


def find_cap_uv(obj, rgb=CAP_RGB, matte=True, block=16):
    """UV of the centre of a flat-coloured texture block near rgb (matte if asked).

    Caps are flat, so a glossy texel reflects the environment and reads grey;
    the glTF metallic-roughness map stores roughness in G and metallic in B.
    A whole uniform block is required so texture filtering can't bleed in a
    neighbouring colour. Image pixels are bottom-up, matching UV v.
    """
    key = (tuple(rgb), matte)
    if key in _cap_uv:
        return _cap_uv[key]
    px, w, h = _texture_pixels(obj, "base")
    mean, spread = _blocks(px, block)
    err = np.abs(mean - np.array(rgb)).sum(axis=2) + 2.0 * spread
    mr, mw, mh = _texture_pixels(obj, "mr")
    if matte and mr is not None:
        mr_mean, _ = _blocks(mr, max(1, block * mw // w))
        mr_mean = mr_mean[: err.shape[0], : err.shape[1]]
        err = err + np.maximum(0.0, 0.85 - mr_mean[..., 1]) + np.maximum(0.0, mr_mean[..., 2] - 0.05)
    row, col = np.unravel_index(np.argmin(err), err.shape)
    uv = Vector(((col + 0.5) * block / w, (row + 0.5) * block / h))
    _cap_uv[key] = uv
    print(f"cap uv for {rgb}: {tuple(round(v, 4) for v in uv)} colour {np.round(mean[row, col], 3)} error {err[row, col]:.3f}")
    return uv


def _in_box(co, box):
    if box is None:
        return True
    return all(box[a][0] <= co[a] <= box[a][1] for a in range(3) if box[a] is not None)


def _component(seed_face, barrier):
    """Faces reachable from seed without crossing a cut edge."""
    seen = {seed_face}
    stack = [seed_face]
    while stack:
        f = stack.pop()
        for e in f.edges:
            if e in barrier:
                continue
            for g in e.link_faces:
                if g not in seen:
                    seen.add(g)
                    stack.append(g)
    return seen


def _cap(bm, plane_co, plane_no, uv_layer, cap_uv, eps=1e-4):
    """Fill boundary loops lying on the plane; returns the new faces."""
    d = plane_no.dot(plane_co)
    edges = [e for e in bm.edges if e.is_boundary and all(abs(plane_no.dot(v.co) - d) < eps for v in e.verts)]
    if not edges:
        return []
    res = bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=edges, normal=plane_no)
    faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    for f in faces:
        for loop in f.loops:
            loop[uv_layer].uv = cap_uv
    if faces:
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return faces


def cut(src_name, new_name, plane_co, plane_no, seed, box=None, keep=None, margin=0.15, cap=True, cap_rgb=CAP_RGB, cap_matte=True):
    """Split src along a plane; the seed's side (positive normal side) becomes new_name.

    box limits which faces the plane cuts; keep is the box the new part must
    stay inside (defaults to box), which catches a cut that didn't close.
    """
    keep = keep if keep is not None else box
    src = bpy.data.objects[src_name]
    plane_co = Vector(plane_co)
    plane_no = Vector(plane_no).normalized()
    seed = Vector(seed)
    cap_uv = find_cap_uv(src, cap_rgb, cap_matte)

    bm = bmesh.new()
    bm.from_mesh(src.data)
    uv_layer = bm.loops.layers.uv.active
    region = [f for f in bm.faces if any(_in_box(v.co, box) for v in f.verts)]
    geom = set(region)
    for f in region:
        geom.update(f.edges)
        geom.update(f.verts)
    # A vertex lying on the plane can leave a straddling face unsplit (seen on the
    # Stalker's thumb), so slide the plane a hair off any vertex that's on it.
    for _ in range(5):
        near = min((abs(plane_no.dot(v.co - plane_co)) for v in geom if isinstance(v, bmesh.types.BMVert)), default=1)
        if near > 5e-4:
            break
        plane_co = plane_co + plane_no * 1e-3
    res = bmesh.ops.bisect_plane(bm, geom=list(geom), dist=1e-6, plane_co=plane_co, plane_no=plane_no)
    cut_edges = {g for g in res["geom_cut"] if isinstance(g, bmesh.types.BMEdge)}
    bm.faces.ensure_lookup_table()

    d = plane_no.dot(plane_co)
    candidates = [f for f in bm.faces if plane_no.dot(f.calc_center_median()) - d > 1e-5]
    if not candidates:
        bm.free()
        raise RuntimeError(f"{new_name}: no faces on the positive side")
    seed_face = min(candidates, key=lambda f: (f.calc_center_median() - seed).length)
    comp = _component(seed_face, cut_edges)

    if keep is not None:
        grown = [(b[0] - margin, b[1] + margin) if b is not None else None for b in keep]
        leaked = [f for f in comp if not all(_in_box(v.co, grown) for v in f.verts)]
        if leaked:
            co = np.array([v.co[:] for f in leaked for v in f.verts])
            bm.free()
            raise RuntimeError(f"{new_name}: flood left the box through {len(leaked)} faces (cut loop not closed); "
                               f"leaked area {np.round(co.min(0), 2).tolist()}..{np.round(co.max(0), 2).tolist()}")
    if len(comp) >= len(bm.faces) * 0.9:
        bm.free()
        raise RuntimeError(f"{new_name}: component is the whole mesh")

    comp_idx = {f.index for f in comp}
    bm_new = bm.copy()
    bm_new.faces.ensure_lookup_table()
    bmesh.ops.delete(bm_new, geom=[f for f in bm_new.faces if f.index not in comp_idx], context="FACES")
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index in comp_idx], context="FACES")
    for b, no in ((bm, plane_no), (bm_new, -plane_no)):
        loose = [v for v in b.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(b, geom=loose, context="VERTS")
        if cap:
            _cap(b, plane_co, no, b.loops.layers.uv.active, cap_uv)

    new_me = src.data.copy()
    new_me.name = new_name
    bm_new.to_mesh(new_me)
    bm.to_mesh(src.data)
    bm.free()
    bm_new.free()
    new_obj = bpy.data.objects.new(new_name, new_me)
    for coll in src.users_collection:
        coll.objects.link(new_obj)
    new_obj.matrix_world = src.matrix_world.copy()
    src.data.update()
    new_me.update()
    return new_obj


def tri_count(name):
    me = bpy.data.objects[name].data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def section_loops(obj_name, plane_no, offset, y_range=None):
    """Diagnostic: the closed or open loops where a full plane meets the mesh."""
    obj = bpy.data.objects[obj_name]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    no = Vector(plane_no).normalized()
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6,
                                 plane_co=no * offset, plane_no=no)
    edges = {g for g in res["geom_cut"] if isinstance(g, bmesh.types.BMEdge)}
    seen = set()
    out = []
    for e in edges:
        if e in seen:
            continue
        stack, group = [e], []
        seen.add(e)
        while stack:
            a = stack.pop()
            group.append(a)
            for v in a.verts:
                for b in v.link_edges:
                    if b in edges and b not in seen:
                        seen.add(b)
                        stack.append(b)
        verts = {v for a in group for v in a.verts}
        closed = all(sum(1 for b in v.link_edges if b in edges) == 2 for v in verts)
        co = np.array([v.co[:] for v in verts])
        if y_range and not (y_range[0] <= co[:, 1].mean() <= y_range[1]):
            continue
        out.append(("closed" if closed else "OPEN", np.round(co.min(0), 2).tolist(), np.round(co.max(0), 2).tolist(), len(group)))
    bm.free()
    return out


def islands(obj):
    """Connected face groups as (face count, bbox min, bbox max), largest first."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen = set()
    out = []
    for f in bm.faces:
        if f in seen:
            continue
        group = _component(f, set())
        seen |= group
        co = np.array([v.co[:] for g in group for v in g.verts])
        out.append((len(group), np.round(co.min(0), 2), np.round(co.max(0), 2)))
    bm.free()
    return sorted(out, key=lambda t: -t[0])


def report(prefix):
    out = []
    for o in sorted((o for o in bpy.data.objects if o.name.startswith(prefix) and o.type == "MESH"), key=lambda o: o.name):
        co = np.array([v.co[:] for v in o.data.vertices])
        o.data.calc_loop_triangles()
        isl = islands(o)
        extra = "" if len(isl) == 1 else f"  ISLANDS {len(isl)}: " + "; ".join(f"{n} {lo}..{hi}" for n, lo, hi in isl[1:4])
        out.append(f"{o.name:18s} tris {len(o.data.loop_triangles):5d}  min {np.round(co.min(0), 2)}  max {np.round(co.max(0), 2)}{extra}")
    print("\n".join(out))
