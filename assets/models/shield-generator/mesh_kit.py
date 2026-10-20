"""Mesh primitives copied verbatim from stranded-excavator-05/build_excavator.py.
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

COLORS = {
    "ivory": (0.72, 0.73, 0.65),
    "sage": (0.33, 0.40, 0.32),
    "sand": (0.48, 0.40, 0.27),
    "charcoal": (0.085, 0.105, 0.105),
    "steel": (0.30, 0.35, 0.34),
    "yellow": (0.83, 0.55, 0.12),
    "orange": (0.72, 0.25, 0.085),
    "cyan": (0.12, 0.56, 0.60),
    "rock": (0.24, 0.26, 0.25),
    "black": (0.025, 0.034, 0.036),
}


PALETTE_ORDER = list(COLORS)


_state = {"col": None, "xf": Matrix.Identity(4)}


def material(name):
    key = "FU_" + name
    mat = bpy.data.materials.get(key)
    if mat is None:
        mat = bpy.data.materials.new(key)
        mat.use_nodes = True
    rgb = COLORS[name]
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.5 if name in ("steel", "black", "ivory") else 0.7
    if name == "cyan":
        emit = bsdf.inputs.get("Emission Color") or bsdf.inputs.get("Emission")
        emit.default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    mat.diffuse_color = (*rgb, 1.0)
    return mat


class xform:
    """Apply a transform to everything built inside the block."""

    def __init__(self, matrix):
        self.matrix = matrix

    def __enter__(self):
        self.prev = _state["xf"]
        _state["xf"] = self.prev @ self.matrix

    def __exit__(self, *exc):
        _state["xf"] = self.prev


def rounded_rect(u0, v0, u1, v1, r, steps=4):
    """Rectangle outline with round corners; r is clamped to fit (pills)."""
    r = min(r, (u1 - u0) / 2, (v1 - v0) / 2)
    corners = ((u1 - r, v0 + r, -90), (u1 - r, v1 - r, 0), (u0 + r, v1 - r, 90), (u0 + r, v0 + r, 180))
    pts = []
    for cu, cv, start in corners:
        for k in range(steps + 1):
            a = math.radians(start + 90 * k / steps)
            pts.append((cu + r * math.cos(a), cv + r * math.sin(a)))
    return pts


class Mesh:
    """One object built from primitives, with soft bevels and paint.

    color is the base palette color; primitives, paint bands and cuts can use
    other palette colors, which become extra material slots.
    """

    def __init__(self, name, color, bevel=0.35, seg=3, angle=40.0, flat=False):
        self.name = name
        self.colors = [color]
        self.bevel, self.seg, self.angle = bevel, seg, angle
        # flat: plate-style shading; only cylinder sides and spheres stay smooth.
        self.flat = flat
        self.bm = bmesh.new()
        self.cuts = bmesh.new()
        self.cut_colors = []
        self._tmp = bpy.data.meshes.new("_se_tmp")

    def __enter__(self):
        return self

    def __exit__(self, exc_type, *exc):
        bpy.data.meshes.remove(self._tmp)
        if exc_type is None:
            self.obj = finish(self)
        else:
            self.bm.free()
            self.cuts.free()

    def _slot(self, color, colors=None):
        colors = self.colors if colors is None else colors
        if color not in colors:
            colors.append(color)
        return colors.index(color)

    def _merge(self, tb, matrix=None, color=None, into=None, smooth=None):
        tb.normal_update()
        for f in tb.faces:
            f.smooth = smooth(f) if smooth else not self.flat
        if matrix is not None:
            tb.transform(matrix)
        if into is None:
            idx, into = (self._slot(color) if color else 0), self.bm
        else:
            idx = self._slot(color or "charcoal", self.cut_colors)
        for f in tb.faces:
            f.material_index = idx
        tb.to_mesh(self._tmp)
        tb.free()
        into.from_mesh(self._tmp)

    # primitives --------------------------------------------------------

    def box(self, lo, hi, color=None, taper=0.0):
        lo, hi = Vector(lo), Vector(hi)
        self.cbox((lo + hi) / 2, hi - lo, color=color, taper=taper)

    def cbox(self, center, size, rot=None, color=None, taper=0.0, into=None):
        tb = bmesh.new()
        bmesh.ops.create_cube(tb, size=1.0)
        bmesh.ops.scale(tb, vec=Vector(size), verts=tb.verts)
        if taper:
            for v in tb.verts:
                if v.co.z > 0:
                    v.co.x -= math.copysign(taper, v.co.x)
                    v.co.y -= math.copysign(taper, v.co.y)
        m = Matrix.Translation(Vector(center)) @ (rot.to_4x4() if rot is not None else Matrix.Identity(4))
        self._merge(tb, m, color, into)

    def prism(self, pts, a0, a1, axis="y", color=None, into=None):
        """Extrude a polygon. axis y: pts (x, z); axis x: pts (y, z); axis z: pts (x, y)."""

        def co(p, a):
            if axis == "z":
                return (p[0], p[1], a)
            return (p[0], a, p[1]) if axis == "y" else (a, p[0], p[1])

        tb = bmesh.new()
        ring0 = [tb.verts.new(co(p, a0)) for p in pts]
        ring1 = [tb.verts.new(co(p, a1)) for p in pts]
        tb.faces.new(ring0[::-1])
        tb.faces.new(ring1)
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            tb.faces.new((ring0[i], ring0[j], ring1[j], ring1[i]))
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        self._merge(tb, color=color, into=into)

    def cyl(self, p0, p1, r, sides=12, r1=None, color=None):
        p0, p1 = Vector(p0), Vector(p1)
        axis = p1 - p0
        tb = bmesh.new()
        bmesh.ops.create_cone(
            tb, cap_ends=True, cap_tris=False, segments=sides, radius1=r, radius2=r if r1 is None else r1, depth=axis.length
        )
        up = "X" if abs(axis.normalized().y) > 0.9 else "Y"
        rot = axis.to_track_quat("Z", up).to_matrix().to_4x4()
        sides_only = (lambda f: abs(f.normal.z) < 0.5) if self.flat else None
        self._merge(tb, Matrix.Translation((p0 + p1) / 2) @ rot, color, smooth=sides_only)

    def sphere(self, center, r, scale=(1, 1, 1), color=None, segs=(12, 7)):
        tb = bmesh.new()
        bmesh.ops.create_uvsphere(tb, u_segments=segs[0], v_segments=segs[1], radius=r)
        bmesh.ops.scale(tb, vec=scale, verts=tb.verts)
        self._merge(tb, Matrix.Translation(Vector(center)), color, smooth=lambda f: True)

    def tube(self, pts, r, sides=8, color=None, knobs=False):
        """Polyline of round bars with ball joints at the bends."""
        pts = [Vector(p) for p in pts]
        for a, b in zip(pts, pts[1:]):
            self.cyl(a, b, r, sides, color=color)
        joints = pts if knobs else pts[1:-1]
        for p in joints:
            self.sphere(p, r * 1.25, color=color, segs=(8, 5))

    def rock(self, center, size, seed, squash=0.62, detail=2):
        rnd = random.Random(seed)
        tb = bmesh.new()
        bmesh.ops.create_icosphere(tb, subdivisions=detail, radius=0.5)
        for v in tb.verts:
            v.co *= rnd.uniform(0.9, 1.1)
        sx, sy = size * rnd.uniform(0.85, 1.25), size * rnd.uniform(0.85, 1.25)
        bmesh.ops.scale(tb, vec=(sx, sy, size * squash), verts=tb.verts)
        tilt = Matrix.Rotation(rnd.uniform(-0.2, 0.2), 4, "X") @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z")
        c = Vector(center)
        self._merge(tb, Matrix.Translation((c.x, c.y, c.z + size * squash * 0.36)) @ tilt, smooth=lambda f: True)

    # paint and cuts -----------------------------------------------------

    def paint(self, color, center, normal, half, where=None):
        """Paint a straight band onto the faces chosen by where(face)."""
        n, c = Vector(normal).normalized(), Vector(center)
        bm = self.bm

        def chosen():
            bm.normal_update()
            return [f for f in bm.faces if where is None or where(f)]

        for off in (-half, half):
            faces = chosen()
            geom = list({*faces, *(e for f in faces for e in f.edges), *(v for f in faces for v in f.verts)})
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=c + n * off, plane_no=n)
        idx = self._slot(color)
        for f in chosen():
            if abs((f.calc_center_median() - c).dot(n)) < half:
                f.material_index = idx

    def cut(self, lo, hi, color="charcoal", rot=None):
        """Subtract a box; the new inner faces take the given color."""
        lo, hi = Vector(lo), Vector(hi)
        self.cbox((lo + hi) / 2, hi - lo, rot=rot, color=color, into=self.cuts)

    def cut_prism(self, pts, a0, a1, axis="y", color="charcoal"):
        self.prism(pts, a0, a1, axis=axis, color=color, into=self.cuts)


def finish(m):
    xf = _state["xf"]
    m.bm.transform(xf)
    me = bpy.data.meshes.new("SE_" + m.name)
    m.bm.to_mesh(me)
    m.bm.free()
    for c in m.colors:
        me.materials.append(material(c))
    ob = bpy.data.objects.new("SE_" + m.name, me)
    ob["palette"] = m.colors[0]
    _state["col"].objects.link(ob)
    if len(m.cuts.faces):
        m.cuts.transform(xf)
        cme = bpy.data.meshes.new("_se_cut")
        m.cuts.to_mesh(cme)
        for c in m.cut_colors:
            cme.materials.append(material(c))
        cutter = bpy.data.objects.new("_se_cutter", cme)
        _state["col"].objects.link(cutter)
        mod = ob.modifiers.new("Cut", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        # Parts of one Mesh may overlap (a beam plus its flange strips).
        mod.use_self = True
        mod.object = cutter
        mod.material_mode = "TRANSFER"
        dg = bpy.context.evaluated_depsgraph_get()
        baked = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.remove(mod)
        old = ob.data
        ob.data = baked
        bpy.data.meshes.remove(old)
        baked.name = "SE_" + m.name
        bpy.data.objects.remove(cutter, do_unlink=True)
        bpy.data.meshes.remove(cme)
    m.cuts.free()
    if m.bevel > 0:
        bev = ob.modifiers.new("Round", "BEVEL")
        bev.width = m.bevel
        bev.segments = m.seg
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(m.angle)
        bev.use_clamp_overlap = True
        bev.miter_outer = "MITER_ARC"
        # Flat faces stay flat next to the rounded edges.
        bev.harden_normals = not m.flat
    return ob


def side_faces(sign):
    """Face filter: faces pointing towards +Y (sign 1) or -Y (sign -1)."""
    return lambda f: f.normal.y * sign > 0.6
