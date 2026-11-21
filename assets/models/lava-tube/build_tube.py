"""Repair the generated Lava Tube and get it ready for Roblox.

Run in Blender with assets/models/lava-tube/lava-tube.blend open:
    exec(open(r"<repo>/assets/models/lava-tube/build_tube.py").read(),
         {"__name__": "__main__", "__file__": r"<repo>/assets/models/lava-tube/build_tube.py"})

Source: LavaTube_source.glb, the human's text-to-3D output from the Lava Tube prompt in
assets/concepts/models-to-make-2026-11-20/prompts.md (5,098 triangles, one material with
2048 px base colour, packed metallic-roughness and normal maps, unit scale, mouth at -X).

What the generator made, and what this does about it (the human chose "repair it here" in
chat on 2026-11-21):
- A cutaway: for about 30 studs in the middle, the right wall and the right half of the roof
  are missing. Closed by keeping the intact half (cut at MIRROR_U, where its broken roof still
  reaches) and mirroring it. The mouth's stone arch and the end cap become symmetric too.
- An inside too small for the game (about 10 studs wide, an 11-wide end, 6-8-stud walls).
  The generator's inner surfaces are deleted and replaced by a new lining sized to the
  contract (LINING below: a 14-wide tunnel, an 18.5-wide end chamber, floor top at 1), which
  is textured by baking the generator's own inner surfaces onto it.
- The hill is widened where the lining needs it (most round the chamber, so the back bulges
  like the prompt's domed chamber); the length and height keep one scale.

Coordinates while building: "along" and "u" are studs at MEASURE_SCALE from the source's
mouth end and across it (u = -Y of the import, so +u is the open side), "v" up from its base.
Output axes are the POI kit's: 1 BU = 1 stud, Z up, front (the mouth) -Y, origin at the
PlacementRoot on the ground, Roblox (-X, Z, Y).
"""
import importlib
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
SOURCE = os.path.join(HERE, "LavaTube_source.glb")
REPORT = os.path.join(HERE, "tube-report.json")
WELD = 1e-5
MEASURE_SCALE = 58.4   # the source at 26 studs wide: the frame "along", "u" and "v" are measured in
MIRROR_U = -2.6        # the intact half's broken roof reaches u = -1.6 or further everywhere
SCALE = 64.7           # length and height: 61.9 studs long, about 18 high
BACK_Y = 30.5          # the end cap's outer face (footprint 26 x 64: Y within +-32)
OUTER_MARGIN = 2.25    # outer half-width at the base >= lining half-width + this
WIDEN_LIMITS = (1.05, 1.7)
FOOTPRINT_HALF = 12.6  # the 26-stud footprint less 0.4

# The lining (Blender axes; X across, Y along, Z up). Floor top at 1, as the placeholder, so the
# ore and loot sockets keep their heights. Half-widths and heights by Y. The run's crown clears the
# mouth arch's opening (12.9 at its back), so the lining's first section hides behind the arch.
LINING = {
    "start_y": -18.0,     # the back of the mouth's stone arch
    "run_half": 7.0, "run_wall": 7.5, "run_crown": 13.0,
    "flare": (6.0, 8.0),
    "chamber_half": 9.25, "chamber_wall": 8.0, "chamber_crown": 13.5,
    "end_y": 28.0, "corner_radius": 3.0,
    "floor": 1.0,
    "floor_overlap": 0.8,  # the floor runs this far under the walls (the walls' bumps stay over it)
    "ramp_front_y": -22.5,  # the sill: ground at the arch's front to the floor top at start_y
    "ramp_half": 6.0,
}
BUMP = {"amplitude": 0.45, "frequency": 0.22, "detail_amplitude": 0.18, "detail_frequency": 0.7}
DELETE_MARGIN = 0.4    # the generator's inner surfaces within this of the lining go too
COLLAR_TUCK = 0.1      # the collar reaches this far inside the arch's opening
WALL_STEPS, ARCH_STEPS, FLOOR_STEPS = 3, 16, 6


def import_source():
    for o in list(bpy.data.objects):
        if o.name.startswith(("LT_", "Mesh_0")):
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
    src = meshes[0]
    for o in new:
        if o is not src:
            bpy.data.objects.remove(o, do_unlink=True)
    src.parent = None
    src.data.transform(src.matrix_world)
    src.matrix_world.identity()
    src.name = "LT_Source"
    src.data.name = "LT_Source"
    return src


def source_frame(bm):
    co = np.array([v.co[:] for v in bm.verts])
    lo, hi = co.min(axis=0), co.max(axis=0)
    return {"lo": lo, "hi": hi, "cy": (lo[1] + hi[1]) / 2}


def mirror_close(src):
    """Weld, cut at MIRROR_U, drop the open side and mirror the intact one onto it."""
    bm = bmesh.new()
    bm.from_mesh(src.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    frame = source_frame(bm)
    plane_y = frame["cy"] - MIRROR_U / MEASURE_SCALE   # u = -(y - cy) * MEASURE_SCALE
    # normal +Y points at the kept (intact, u < MIRROR_U) side: clear the other
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-7,
                           plane_co=(0, plane_y, 0), plane_no=(0, 1, 0), clear_inner=True)
    kept = bm.faces[:]
    dup = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + kept)
    new_verts = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMVert)]
    new_faces = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMFace)]
    for v in new_verts:
        v.co.y = 2 * plane_y - v.co.y
    bmesh.ops.reverse_faces(bm, faces=new_faces)
    seam = [v for v in bm.verts if abs(v.co.y - plane_y) < 1e-6]
    bmesh.ops.remove_doubles(bm, verts=seam, dist=1e-5)
    bm.to_mesh(src.data)
    bm.free()
    src.data.update()
    return frame, plane_y


def place(src, frame, plane_y):
    """Rotate the mouth to -Y, scale, widen along the length where the lining needs it."""
    me = src.data
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    lo = frame["lo"]
    along = (co[:, 0] - lo[0]) * MEASURE_SCALE
    half = -(co[:, 1] - plane_y) * MEASURE_SCALE      # across, from the mirror plane
    v = (co[:, 2] - lo[2]) * MEASURE_SCALE
    k_len = SCALE / MEASURE_SCALE
    length = (frame["hi"][0] - lo[0]) * MEASURE_SCALE * k_len
    y0 = BACK_Y - length
    # half-widths per stud of final Y: at the base (low vertices) and anywhere (the footprint cap)
    ys = np.arange(math.floor(y0), math.ceil(BACK_Y) + 1)
    yv = y0 + along * k_len
    base = np.zeros(len(ys))
    full = np.zeros(len(ys))
    low = v < 4.0
    for i, y in enumerate(ys):
        near = np.abs(yv - y) < 0.75
        sel = low & near
        base[i] = np.abs(half[sel]).max() * k_len if sel.any() else 0.0
        full[i] = np.abs(half[near]).max() * k_len if near.any() else 0.0
    need = np.array([section(min(y, LINING["end_y"]))[0] + OUTER_MARGIN
                     if LINING["start_y"] <= y <= LINING["end_y"] + 3 else 0.0 for y in ys])
    k = np.where(base > 0, need / np.maximum(base, 1e-3), WIDEN_LIMITS[0])
    k = np.clip(k, *WIDEN_LIMITS)
    # spread (running max over +-3 studs) then smooth (running mean over +-3) so the widening has no kinks
    spread = np.array([k[max(0, i - 3):i + 4].max() for i in range(len(k))])
    smooth = np.array([spread[max(0, i - 3):i + 4].mean() for i in range(len(k))])
    # never past the footprint: cap each stud at FOOTPRINT_HALF / its widest point, smoothed the same way
    cap = np.where(full > 0, FOOTPRINT_HALF / np.maximum(full, 1e-3), WIDEN_LIMITS[1])
    cap = np.array([cap[max(0, i - 3):i + 4].min() for i in range(len(cap))])
    smooth = np.maximum(1.0, np.minimum(smooth, cap))
    smooth = np.array([smooth[max(0, i - 1):i + 2].mean() for i in range(len(smooth))])
    smooth = np.minimum(smooth, cap)
    widen = np.interp(yv, ys, smooth)
    out = np.column_stack([half * k_len * widen, yv, v * k_len])
    me.vertices.foreach_set("co", out.ravel())
    me.update()
    return {"y0": y0, "length": length, "widen": [[float(y), round(float(w), 3)] for y, w in zip(ys, smooth)],
            "base_half": [[float(y), round(float(b), 2)] for y, b in zip(ys, base)]}


def section(y):
    """The lining's (half-width, wall top, crown) at Y: run, flare, chamber, rounded back corners."""
    L = LINING
    f0, f1 = L["flare"]
    t = min(1.0, max(0.0, (y - f0) / (f1 - f0)))
    t = t * t * (3 - 2 * t)
    half = L["run_half"] + (L["chamber_half"] - L["run_half"]) * t
    wall = L["run_wall"] + (L["chamber_wall"] - L["run_wall"]) * t
    crown = L["run_crown"] + (L["chamber_crown"] - L["run_crown"]) * t
    r, e = L["corner_radius"], L["end_y"]
    if y > e - r:
        d = min(r, y - (e - r))
        half = half - r + math.sqrt(max(0.0, r * r - d * d))
    return half, wall, crown


def profile_top(x, y):
    half, wall, crown = section(y)
    if abs(x) >= half:
        return wall
    return wall + (crown - wall) * math.sqrt(1 - (x / half) ** 2)


def inside_lining(p, margin):
    L = LINING
    if p.y < L["start_y"] or p.y > L["end_y"] + margin or p.z < -1.0:
        return False
    half, wall, crown = section(min(p.y, L["end_y"]))
    if abs(p.x) > half + margin:
        return False
    return p.z <= profile_top(min(abs(p.x), half), min(p.y, L["end_y"])) + margin


def delete_inner(shell):
    """Drop the generator's inner surfaces inside the new lining, and its floor under the sill."""
    L = LINING
    bm = bmesh.new()
    bm.from_mesh(shell.data)
    # cut at the lining's start first, so the arch's inner face ends exactly where the collar is
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6,
                           plane_co=(0, L["start_y"], 0), plane_no=(0, 1, 0))

    def under_ramp(p):
        if not (L["ramp_front_y"] - 0.5 <= p.y <= L["start_y"]) or abs(p.x) > L["ramp_half"] - 1.0:
            return False
        return p.z <= ramp_z(p.y) + 0.15

    def doomed_face(f):
        if f.calc_center_median().y > L["start_y"] + 1e-4:
            return any(inside_lining(v.co, DELETE_MARGIN) for v in f.verts)
        return any(under_ramp(v.co) for v in f.verts)

    doomed = [f for f in bm.faces if doomed_face(f)]
    n = len(doomed)
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(shell.data)
    bm.free()
    shell.data.update()
    return n


def ramp_z(y):
    L = LINING
    t = (y - L["ramp_front_y"]) / (L["start_y"] - L["ramp_front_y"])
    return 0.1 + (L["floor"] - 0.1) * min(1.0, max(0.0, t))


def bump(p):
    from mathutils import noise
    a = BUMP["amplitude"] * (0.5 + 0.5 * noise.noise(p * BUMP["frequency"]))
    d = BUMP["detail_amplitude"] * (0.5 + 0.5 * noise.noise(p * BUMP["detail_frequency"] + Vector((17.3, 5.1, 9.7))))
    return a + d


def section_ys():
    L = LINING
    ys = set(np.round(np.arange(L["start_y"], L["flare"][0], 1.0), 4))
    ys |= set(np.round(np.arange(L["flare"][0], L["flare"][1], 0.5), 4))
    e, r = L["end_y"], L["corner_radius"]
    ys |= set(np.round(np.arange(L["flare"][1], e - r, 1.0), 4))
    ys |= {round(e - r + r * math.sin(math.radians(a)), 4) for a in range(0, 91, 15)}
    return sorted(ys)


def profile_points(y):
    """Floor-left, up the wall, over the arch, down to floor-right, with outward in-plane normals."""
    half, wall, crown = section(y)
    F = LINING["floor"]
    pts = []
    for i in range(WALL_STEPS + 1):
        pts.append(((-half, F + (wall - F) * i / WALL_STEPS), (-1.0, 0.0)))
    b = crown - wall
    for j in range(1, ARCH_STEPS + 1):
        t = math.pi - math.pi * j / ARCH_STEPS
        n = Vector((b * math.cos(t), half * math.sin(t))).normalized()
        pts.append(((half * math.cos(t), wall + b * math.sin(t)), (n.x, n.y)))
    for i in range(1, WALL_STEPS + 1):
        pts.append(((half, wall - (wall - F) * i / WALL_STEPS), (1.0, 0.0)))
    return pts


def build_lining(shell_tree):
    """The new inside: walls and roof (lofted arches with outward-only bumps), the floor, the end
    wall, the collar that closes the gap behind the mouth arch, and the sill ramp."""
    L = LINING
    F = L["floor"]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    ys = section_ys()
    rings = []
    arcs = []
    for y in ys:
        ring = []
        for (x, z), (nx, nz) in profile_points(y):
            p = Vector((x, y, z))
            d = bump(p)
            ring.append(bm.verts.new((x + nx * d, y, z + nz * d)))
        rings.append(ring)
        arc = [0.0]
        for a, b2 in zip(ring, ring[1:]):
            arc.append(arc[-1] + (Vector((a.co.x, a.co.z)) - Vector((b2.co.x, b2.co.z))).length)
        arcs.append(arc)
    # UV layout in studs, normalised at the end: walls+roof strip | floor strip, caps above
    wall_w = max(a[-1] for a in arcs)
    floor_w = 2 * (L["chamber_half"] + L["floor_overlap"])
    span = ys[-1] - ys[0]
    faces = {"wall": [], "floor": [], "cap": [], "collar": [], "ramp": []}

    def face(verts, uvs, kind):
        f = bm.faces.new(verts)
        for loop, t in zip(f.loops, uvs):
            loop[uv].uv = t
        faces[kind].append(f)
        return f

    for s in range(len(ys) - 1):
        r0, r1 = rings[s], rings[s + 1]
        a0, a1 = arcs[s], arcs[s + 1]
        v0, v1 = ys[s] - ys[0], ys[s + 1] - ys[0]
        o0, o1 = (wall_w - a0[-1]) / 2, (wall_w - a1[-1]) / 2
        for k in range(len(r0) - 1):
            face([r0[k], r1[k], r1[k + 1], r0[k + 1]],
                 [(o0 + a0[k], v0), (o1 + a1[k], v1), (o1 + a1[k + 1], v1), (o0 + a0[k + 1], v0)], "wall")
    # floor rows (their own vertices, running under the walls)
    frows = []
    for y in ys:
        half = section(y)[0] + L["floor_overlap"]
        frows.append([bm.verts.new((-half + 2 * half * i / FLOOR_STEPS, y, F)) for i in range(FLOOR_STEPS + 1)])
    fx0 = wall_w + 1.0
    for s in range(len(ys) - 1):
        a, b2 = frows[s], frows[s + 1]
        for i in range(FLOOR_STEPS):
            face([a[i], a[i + 1], b2[i + 1], b2[i]],
                 [(fx0 + floor_w / 2 + a[i].co.x, ys[s] - ys[0]), (fx0 + floor_w / 2 + a[i + 1].co.x, ys[s] - ys[0]),
                  (fx0 + floor_w / 2 + b2[i + 1].co.x, ys[s + 1] - ys[0]), (fx0 + floor_w / 2 + b2[i].co.x, ys[s + 1] - ys[0])],
                 "floor")
    # end wall: a flat fan at end_y
    last = rings[-1]
    zc = (F + section(ys[-1])[2]) / 2
    centre = bm.verts.new((0.0, ys[-1], zc))
    cap_u0, cap_v0 = 0.0, span + 1.0
    half_e = section(ys[-1])[0] + BUMP["amplitude"] + BUMP["detail_amplitude"]

    def cap_uv(v):
        return (cap_u0 + half_e + v.co.x, cap_v0 + v.co.z)

    loop = last + [last[0]]
    for a, b2 in zip(loop, loop[1:]):
        face([centre, b2, a], [cap_uv(centre), cap_uv(b2), cap_uv(a)], "cap")
    # collar at start_y: from the first ring in to the mouth arch's opening (less COLLAR_TUCK)
    first = rings[0]
    inner = []
    y_probe = L["start_y"] - 0.05
    for v in first:
        x, z = v.co.x, v.co.z
        wall_point = abs(x) >= section(ys[0])[0] - 1e-6 and z <= section(ys[0])[1] + 1e-6
        if wall_point:
            o = Vector((0.0, y_probe, z))
            d = Vector((1.0 if x > 0 else -1.0, 0.0, 0.0))
        else:
            o = Vector((0.0, y_probe, section(ys[0])[1]))
            d = Vector((x, 0.0, z - o.z)).normalized()
        target = (Vector((x, y_probe, z)) - o).length
        hit = shell_tree.ray_cast(o, d, target + 2.0)
        r = target if hit[0] is None else min(target, max(0.0, hit[3] - COLLAR_TUCK))
        p = o + d * r
        inner.append(bm.verts.new((p.x, L["start_y"], p.z)))
    col_u0 = cap_u0 + 2 * half_e + 1.0

    def col_uv(v):
        return (col_u0 + L["run_half"] + 1.0 + v.co.x, cap_v0 + v.co.z)

    for k in range(len(first) - 1):
        a, b2, c, d2 = first[k], first[k + 1], inner[k + 1], inner[k]
        if (a.co - d2.co).length < 1e-4 and (b2.co - c.co).length < 1e-4:
            continue
        face([a, d2, c, b2], [col_uv(a), col_uv(d2), col_uv(c), col_uv(b2)], "collar")
    # the sill: ramp from the ground at the arch's front up to the floor top
    rh = L["ramp_half"]
    ry = [L["ramp_front_y"] + (L["start_y"] - L["ramp_front_y"]) * i / 4 for i in range(5)]
    rrows = [[bm.verts.new((-rh + 2 * rh * i / 4, y, ramp_z(y))) for i in range(5)] for y in ry]
    ramp_v0 = cap_v0 + 15.0
    for s in range(4):
        a, b2 = rrows[s], rrows[s + 1]
        for i in range(4):
            face([a[i], a[i + 1], b2[i + 1], b2[i]],
                 [(fx0 + v.co.x + rh, ramp_v0 + v.co.y - L["ramp_front_y"]) for v in (a[i], a[i + 1], b2[i + 1], b2[i])],
                 "ramp")
    # normals: walls, cap and collar face the tunnel; floor and ramp face up
    bm.normal_update()
    axis_z = (F + L["run_crown"]) / 2
    for f in faces["wall"]:
        c = f.calc_center_median()
        if f.normal.dot(Vector((0, c.y, axis_z)) - c) < 0:
            f.normal_flip()
    for f in faces["floor"] + faces["ramp"]:
        if f.normal.z < 0:
            f.normal_flip()
    for f in faces["cap"]:
        if f.normal.y > 0:
            f.normal_flip()
    for f in faces["collar"]:
        if f.normal.y < 0:
            f.normal_flip()
    # normalise the UVs into 0..1 (one scale, so texel density is even)
    size = max(fx0 + floor_w + 0.5, ramp_v0 + 6.0)
    for f in bm.faces:
        for lp in f.loops:
            lp[uv].uv = (lp[uv].uv[0] / size, lp[uv].uv[1] / size)
    me = bpy.data.meshes.new("LT_Lining")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("LT_Lining", me)
    bpy.context.scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    counts = {k: len(v) for k, v in faces.items()}
    return obj, {"uv_size_studs": size, "faces": counts, "sections": len(ys)}


BAKE = {"size": 2048, "samples": 4, "cage_extrusion": 4.5, "max_ray_distance": 8.0, "margin": 8}
VENT = {"x": -3.0, "z0": 1.4, "z1": 8.8, "step": 0.55, "jitter": 0.38, "width0": 0.5, "width1": 0.14,
        "depth": 0.14, "embed": 0.02, "seed": 7}


def _material_signals(material):
    """Sockets in the generator's glTF material: colour, roughness, metal, raw normal-map colour."""
    nt = material.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def upstream_node(socket, kind):
        node = bsdf.inputs[socket].links[0].from_node
        while node.type != kind:
            node = node.inputs[0].links[0].from_node
        return node

    return {
        "color": upstream_node("Base Color", "TEX_IMAGE").outputs["Color"],
        "rough": bsdf.inputs["Roughness"].links[0].from_socket,
        "metal": bsdf.inputs["Metallic"].links[0].from_socket,
        "normal": upstream_node("Normal", "NORMAL_MAP").inputs["Color"].links[0].from_socket,
    }


def bake_lining(lining, bake_src):
    """Bake the generator's own inner surfaces onto the lining as raw maps (EMIT bakes, so the
    normal map carries the source's detail, not the angle between the two surfaces)."""
    sc = bpy.context.scene
    src_mat = bake_src.material_slots[0].material
    signals = _material_signals(src_mat)
    nt = src_mat.node_tree
    out_node = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
    surface_link_from = out_node.inputs["Surface"].links[0].from_socket
    emit = nt.nodes.new("ShaderNodeEmission")
    size = BAKE["size"]
    targets = {}
    for role, cs in (("color", "sRGB"), ("rough", "Non-Color"), ("metal", "Non-Color"), ("normal", "Non-Color")):
        name = f"LT_Lining_{role}"
        old = bpy.data.images.get(name)
        if old:
            bpy.data.images.remove(old)
        img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=(role != "color"))
        img.colorspace_settings.name = cs
        targets[role] = img
    mat = bpy.data.materials.get("LT_LiningBake") or bpy.data.materials.new("LT_LiningBake")
    mat.use_nodes = True
    lnt = mat.node_tree
    for n in list(lnt.nodes):
        if n.type == "TEX_IMAGE":
            lnt.nodes.remove(n)
    target_node = lnt.nodes.new("ShaderNodeTexImage")
    lining.data.materials.clear()
    lining.data.materials.append(mat)
    engine = sc.render.engine
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = BAKE["samples"]
    try:
        bpy.ops.object.select_all(action="DESELECT")
        bake_src.hide_set(False)
        bake_src.select_set(True)
        lining.select_set(True)
        bpy.context.view_layer.objects.active = lining
        for role, img in targets.items():
            nt.links.new(signals[role], emit.inputs["Color"])
            nt.links.new(emit.outputs["Emission"], out_node.inputs["Surface"])
            target_node.image = img
            lnt.nodes.active = target_node
            bpy.ops.object.bake(type="EMIT", use_selected_to_active=True, cage_extrusion=BAKE["cage_extrusion"],
                                max_ray_distance=BAKE["max_ray_distance"], margin=BAKE["margin"], use_clear=True,
                                target="IMAGE_TEXTURES")
    finally:
        nt.links.new(surface_link_from, out_node.inputs["Surface"])
        nt.nodes.remove(emit)
        sc.render.engine = engine
        bake_src.select_set(False)
    lnt.nodes.remove(target_node)
    # the final lining material, laid out like the generator's (what export_fbx reads)
    px = {r: np.empty(size * size * 4, dtype=np.float32) for r in targets}
    for r, img in targets.items():
        img.pixels.foreach_get(px[r])
    packed = np.ones((size * size, 4), dtype=np.float32)
    packed[:, 0] = 1.0
    packed[:, 1] = px["rough"].reshape(-1, 4)[:, 0]
    packed[:, 2] = px["metal"].reshape(-1, 4)[:, 0]
    mr = bpy.data.images.get("LT_Lining_mr")
    if mr:
        bpy.data.images.remove(mr)
    mr = bpy.data.images.new("LT_Lining_mr", size, size, alpha=False, float_buffer=True)
    mr.colorspace_settings.name = "Non-Color"
    mr.pixels.foreach_set(packed.ravel())
    final = bpy.data.materials.get("LT_LiningMat")
    if final:
        bpy.data.materials.remove(final)
    final = bpy.data.materials.new("LT_LiningMat")
    final.use_nodes = True
    fnt = final.node_tree
    bsdf = next(n for n in fnt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(img):
        n = fnt.nodes.new("ShaderNodeTexImage")
        n.image = img
        return n

    fnt.links.new(tex(targets["color"]).outputs["Color"], bsdf.inputs["Base Color"])
    sep = fnt.nodes.new("ShaderNodeSeparateColor")
    fnt.links.new(tex(mr).outputs["Color"], sep.inputs[0])
    fnt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    fnt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nmap = fnt.nodes.new("ShaderNodeNormalMap")
    fnt.links.new(tex(targets["normal"]).outputs["Color"], nmap.inputs["Color"])
    fnt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    lining.data.materials.clear()
    lining.data.materials.append(final)
    bpy.data.materials.remove(mat)
    stats = {r: [round(float(px[r].reshape(-1, 4)[:, c].mean()), 3) for c in range(3)] for r in px}
    return final, stats


def build_vent(material):
    """VentGlow: a thin jagged crack standing just proud of the end wall, its own object (the
    installer makes it Neon cyan and drops its texture). Roblox x = -VENT["x"]."""
    import random
    rnd = random.Random(VENT["seed"])
    y_face = LINING["end_y"] - VENT["depth"] + VENT["embed"]
    y_back = LINING["end_y"] + VENT["embed"]
    n = int((VENT["z1"] - VENT["z0"]) / VENT["step"]) + 1
    spine = []
    for i in range(n):
        t = i / (n - 1)
        z = VENT["z0"] + (VENT["z1"] - VENT["z0"]) * t
        x = VENT["x"] + (rnd.uniform(-1, 1) * VENT["jitter"] if 0 < i < n - 1 else 0.0)
        w = VENT["width0"] + (VENT["width1"] - VENT["width0"]) * t
        spine.append((x, z, w))
    bm = bmesh.new()
    left = [(x - w / 2, z) for x, z, w in spine]
    right = [(x + w / 2, z) for x, z, w in spine]
    outline = left + right[::-1]
    front = [bm.verts.new((x, y_face, z)) for x, z in outline]
    back = [bm.verts.new((x, y_back, z)) for x, z in outline]
    m = len(outline)
    for i in range(n - 1):  # the front face as quads between the two edges
        a, b2 = i, i + 1
        c, d = m - 2 - i, m - 1 - i
        bm.faces.new([front[a], front[b2], front[c], front[d]])
        bm.faces.new([back[d], back[c], back[b2], back[a]])
    for i in range(m):
        j = (i + 1) % m
        bm.faces.new([front[i], back[i], back[j], front[j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])  # a closed sliver: outward everywhere
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for lp in f.loops:
            lp[uv].uv = (0.01, 0.01)
    me = bpy.data.meshes.new("LT_VentGlow")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("LT_VentGlow", me)
    bpy.context.scene.collection.objects.link(obj)
    me.materials.append(material)
    return obj


def export_tube(objects, fbx_path, report_path):
    """One FBX, one object per MeshPart, each material exported through the creature kit's
    export_material (1024 px maps, metalness and roughness split for Open Cloud)."""
    if KIT not in sys.path:
        sys.path.insert(0, KIT)
    import export_fbx
    importlib.reload(export_fbx)
    import tempfile
    stem = os.path.splitext(os.path.basename(fbx_path))[0]
    folder = tempfile.mkdtemp(prefix=f"{stem}-maps-")
    originals = {o.name: o.material_slots[0].material for o in objects}
    exported = {}
    for o in objects:
        src = originals[o.name]
        if src.name not in exported:
            exported[src.name] = export_fbx.export_material(src, f"{stem}_{len(exported) + 1}", folder)
    try:
        for o in objects:
            o.material_slots[0].material = exported[originals[o.name].name][0]
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:
            o.hide_set(False)
            o.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.export_scene.fbx(filepath=fbx_path, use_selection=True, object_types={"MESH"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", bake_anim=False,
                                 add_leaf_bones=False, axis_forward="-Y", axis_up="Z", apply_unit_scale=False,
                                 global_scale=1.0, path_mode="COPY", embed_textures=True, use_custom_props=False)
    finally:
        for o in objects:
            o.material_slots[0].material = originals[o.name]
        for mat, images in exported.values():
            bpy.data.materials.remove(mat)
            for img in images.values():
                bpy.data.images.remove(img)
    parts = []
    for o in objects:
        o.data.calc_loop_triangles()
        co = np.array([v.co[:] for v in o.data.vertices])
        parts.append({"name": o.name, "material": originals[o.name].name, "triangles": len(o.data.loop_triangles),
                      "bounds_min": [round(float(v), 4) for v in co.min(axis=0)],
                      "bounds_max": [round(float(v), 4) for v in co.max(axis=0)]})
    report = {"schema": "creature-export-1", "fbx": os.path.basename(fbx_path), "fbxSha256": export_fbx._sha256(fbx_path),
              "axes": "Blender: 1 BU = 1 stud, +X right, -Y front, +Z up", "mapSize": export_fbx.MAP_SIZE,
              "objects": len(parts), "triangles": sum(p["triangles"] for p in parts), "parts": parts}
    with open(report_path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    return report


def sample_outer(shell):
    """The outer skin for the collider builder: half-width by (y, z) and top height by (y, x)."""
    bm = bmesh.new()
    bm.from_mesh(shell.data)
    tree = BVHTree.FromBMesh(bm)
    ys = [round(-32 + 0.5 * i, 2) for i in range(129)]
    zs = [round(0.5 * i, 2) for i in range(39)]
    xs = [round(-14 + 0.5 * i, 2) for i in range(57)]
    half = []
    for y in ys:
        row = []
        for z in zs:
            a = tree.ray_cast(Vector((40, y, z)), Vector((-1, 0, 0)))
            b = tree.ray_cast(Vector((-40, y, z)), Vector((1, 0, 0)))
            row.append(round(min(a[0].x if a[0] else -1, -b[0].x if b[0] else -1), 3) if a[0] and b[0] else -1)
        half.append(row)
    top = []
    for y in ys:
        row = []
        for x in xs:
            h = tree.ray_cast(Vector((x, y, 40)), Vector((0, 0, -1)))
            row.append(round(h[0].z, 3) if h[0] else -1)
        top.append(row)
    # the mouth arch's opening just in front of the lining: radial distances from (0, y, wall top)
    y_ring = LINING["start_y"] - 0.6
    centre = Vector((0, y_ring, LINING["run_wall"]))
    ring = []
    for deg in range(0, 181, 5):
        t = math.radians(deg)
        h = tree.ray_cast(centre, Vector((math.cos(t), 0, math.sin(t))), 30)
        ring.append([deg, round(h[3], 3) if h[0] else -1])
    jambs = []
    for z in [0.5 * i for i in range(1, 16)]:
        h = tree.ray_cast(Vector((0, y_ring, z)), Vector((1, 0, 0)), 30)
        jambs.append([z, round(h[3], 3) if h[0] else -1])
    # the arch's opening through its depth: half-width by height (both sides), and its top by x
    opening = []
    for y in [LINING["ramp_front_y"] - 1.0 + 0.5 * i for i in range(int((LINING["start_y"] - LINING["ramp_front_y"] + 1.0) / 0.5) + 1)]:
        row = {"y": round(y, 2), "half": [], "top": []}
        for z in [0.5 * i for i in range(1, 29)]:
            a = tree.ray_cast(Vector((0, y, z)), Vector((1, 0, 0)), 30)
            b = tree.ray_cast(Vector((0, y, z)), Vector((-1, 0, 0)), 30)
            row["half"].append([z, round(min(a[3] if a[0] else 99, b[3] if b[0] else 99), 3)])
        for x in [0.5 * i for i in range(0, 17)]:
            a = tree.ray_cast(Vector((x, y, 1.5)), Vector((0, 0, 1)), 30)
            b = tree.ray_cast(Vector((-x, y, 1.5)), Vector((0, 0, 1)), 30)
            row["top"].append([x, round(1.5 + min(a[3] if a[0] else 99, b[3] if b[0] else 99), 3)])
        opening.append(row)
    bm.free()
    return {"ys": ys, "zs": zs, "xs": xs, "half": half, "top": top,
            "ring": {"y": y_ring, "centre_z": LINING["run_wall"], "radial": ring, "jamb_half": jambs},
            "opening": opening}


def run(until="all"):
    shell = import_source()
    frame, plane_y = mirror_close(shell)
    placed = place(shell, frame, plane_y)
    print("placed: y0 %.2f length %.2f" % (placed["y0"], placed["length"]))
    bake_src = shell.copy()
    bake_src.data = shell.data.copy()
    bake_src.name = "LT_BakeSource"
    bake_src.data.name = "LT_BakeSource"
    bpy.context.scene.collection.objects.link(bake_src)
    bake_src.hide_render = True
    removed = delete_inner(shell)
    shell.name = "LT_Shell"
    shell.data.name = "LT_Shell"
    print("deleted inner faces", removed)
    sbm = bmesh.new()
    sbm.from_mesh(shell.data)
    tree = BVHTree.FromBMesh(sbm)
    lining, info = build_lining(tree)
    sbm.free()
    print("lining", info)
    if until == "lining":
        return shell, lining, placed
    lining_mat, bake_stats = bake_lining(lining, bake_src)
    print("baked", bake_stats)
    vent = build_vent(lining_mat)
    for o in (shell, lining):
        for p in o.data.polygons:
            p.use_smooth = True
    if until == "bake":
        return shell, lining, placed
    bpy.data.objects.remove(bake_src, do_unlink=True)
    export = export_tube([shell, lining, vent], os.path.join(HERE, "LavaTube_Main.fbx"),
                         os.path.join(HERE, "export-report.json"))
    outer = sample_outer(shell)
    report = {
        "schema": "lava-tube-report-1",
        "source": os.path.basename(SOURCE),
        "axes": "Blender: 1 BU = 1 stud, +X right, -Y front (the mouth), +Z up; Roblox (-X, Z, Y)",
        "mirror_u": MIRROR_U, "measure_scale": MEASURE_SCALE, "scale": SCALE, "back_y": BACK_Y,
        "widen_by_y": placed["widen"], "deleted_inner_faces": removed,
        "lining": LINING, "bump": BUMP, "lining_build": info, "bake": {**BAKE, "means": bake_stats},
        "vent": {**VENT, "bounds_min": [round(min(v.co[i] for v in vent.data.vertices), 3) for i in range(3)],
                 "bounds_max": [round(max(v.co[i] for v in vent.data.vertices), 3) for i in range(3)]},
        "parts": export["parts"], "triangles": export["triangles"],
        "outer": outer,
    }
    with open(REPORT, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, separators=(",", ":"))
        fh.write("\n")
    print("exported", export["triangles"], "triangles", [(p["name"], p["triangles"]) for p in export["parts"]])
    return shell, lining, placed


if __name__ == "__main__":
    run()
