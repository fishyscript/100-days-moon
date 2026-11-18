"""Flare, Med Gel and Scanner world-item models (docs/assets/field-items.md).

Built through the live Blender MCP (Blender 5.3): run with
    exec(open(r"<repo>/assets/models/field-items/build_field_items.py").read(), {"__name__": "__main__"})
or headless:
    blender -b --python assets/models/field-items/build_field_items.py -- [--export]

Blender coords: one unit = one stud, Z up. Each item is one continuous skin whose faces carry
a palette material; the skin is then split into one object per material, so each becomes one
flat-coloured MeshPart in Roblox (the camp-machine family rule: no textures). The body object
of each item is named Handle, the world-item template contract (docs/ITEM_MODELS.md). Glow
regions are their own objects so the installer can make them Neon.

Items lie as they rest on the ground: long axis along X, top face +Z.
"""
import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

try:
    HERE = Path(__file__).resolve().parent
except NameError:  # exec() through the MCP
    HERE = Path(r"C:\Users\sreek\100-days-moon\.claude\worktrees\phase1-assets-34ae1f\assets\models\field-items")

COLLECTION = "FieldItems"

# Camp-machine family palette (assets/models/shield-generator/palette.json) plus the items'
# gameplay glow colours (GameConfig WORLD_ITEMS.DEFINITIONS Flare / MedGel).
# name: (sRGB hex, metallic, roughness, emissive, Roblox material)
PALETTE = {
    "Sage": ("#737A65", 0.0, 0.47, False, "SmoothPlastic"),
    "Sand": ("#B4A186", 0.0, 0.47, False, "SmoothPlastic"),
    "Charcoal": ("#3B3F42", 0.0, 0.62, False, "SmoothPlastic"),
    "Yellow": ("#D2992D", 0.0, 0.47, False, "SmoothPlastic"),
    "Orange": ("#BC6E3F", 0.0, 0.47, False, "SmoothPlastic"),
    "Steel": ("#747372", 0.3, 0.40, False, "Metal"),
    "SteelDark": ("#4D4F50", 0.3, 0.45, False, "Metal"),
    "Recess": ("#090908", 0.0, 0.60, False, "SmoothPlastic"),
    "Cyan": ("#5BF2FA", 0.0, 0.22, True, "Neon"),
    "FlareGlow": ("#FF7896", 0.0, 0.30, True, "Neon"),
    "Gel": ("#60E08E", 0.0, 0.15, True, "Neon"),
}
MATS = list(PALETTE)
M = {name: i for i, name in enumerate(MATS)}


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def socket(node, *names):
    for s in node.inputs:
        if s.identifier in names or s.name in names:
            return s
    raise KeyError(names)


def material(name):
    mat = bpy.data.materials.get("FI_" + name)
    if mat is None:
        mat = bpy.data.materials.new("FI_" + name)
    mat.use_nodes = True
    hexc, metal, rough, emissive, _ = PALETTE[name]
    lin = tuple(srgb_to_linear(c) for c in hex_rgb(hexc)) + (1.0,)
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    socket(bsdf, "Base Color").default_value = lin
    socket(bsdf, "Metallic").default_value = metal
    socket(bsdf, "Roughness").default_value = rough
    socket(bsdf, "Emission Color", "Emission").default_value = lin if emissive else (0, 0, 0, 1)
    socket(bsdf, "Emission Strength").default_value = 1.2 if emissive else 0.0
    mat.diffuse_color = lin
    return mat


# --------------------------------------------------------------------------
# Skins: rings of points lofted into quads, a material per face
# --------------------------------------------------------------------------

class Skin:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.mats = []

    def loft(self, rings, paint, cap0=None, cap1=None):
        """rings: list of equal-length point lists. paint(j, i) -> material name for the
        face between ring j and j+1 at segment i. cap0 / cap1: fan cap material or None."""
        base = len(self.verts)
        n, m = len(rings[0]), len(rings)
        for ring in rings:
            self.verts.extend(tuple(p) for p in ring)
        for j in range(m - 1):
            for i in range(n):
                q = (i + 1) % n
                self.faces.append((base + j * n + i, base + j * n + q, base + (j + 1) * n + q, base + (j + 1) * n + i))
                self.mats.append(paint(j, i))
        for cap, j, flip in ((cap0, 0, True), (cap1, m - 1, False)):
            if cap is None:
                continue
            centre = sum((Vector(p) for p in rings[j]), Vector()) / n
            c = len(self.verts)
            self.verts.append(tuple(centre))
            for i in range(n):
                a, b = base + j * n + i, base + j * n + (i + 1) % n
                self.faces.append((c, b, a) if flip else (c, a, b))
                self.mats.append(cap)

    def build(self, name, collection, offset, sharp_degrees=40.0):
        mesh = bpy.data.meshes.new(name + "_skin")
        mesh.from_pydata([tuple(Vector(v) + offset) for v in self.verts], [], self.faces)
        for mname in MATS:
            mesh.materials.append(material(mname))
        for poly, mname in zip(mesh.polygons, self.mats):
            poly.material_index = M[mname]
        mesh.validate()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        mesh.shade_smooth()
        _sharpen(mesh, math.radians(sharp_degrees))
        return split_by_material(mesh, name, collection)


def _sharpen(mesh, angle):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    for e in bm.edges:
        if len(e.link_faces) == 2:
            f1, f2 = e.link_faces
            if f1.normal.angle(f2.normal, 0) > angle or f1.material_index != f2.material_index:
                e.smooth = False
    bm.to_mesh(mesh)
    bm.free()


def split_by_material(mesh, name, collection):
    """One object per material used. Returns {material name: object}."""
    out = {}
    used = sorted({p.material_index for p in mesh.polygons})
    for idx in used:
        mname = MATS[idx]
        part = mesh.copy()
        bm = bmesh.new()
        bm.from_mesh(part)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != idx], context="FACES")
        bm.to_mesh(part)
        bm.free()
        part.materials.clear()
        part.materials.append(material(mname))
        for p in part.polygons:
            p.material_index = 0
        part.name = f"{name}_{mname}"
        obj = bpy.data.objects.new(f"{name}_{mname}", part)
        collection.objects.link(obj)
        out[mname] = obj
    bpy.data.meshes.remove(mesh)
    return out


def ring_x(x, ry, rz=None, n=24, power=2.0, cy=0.0, cz=0.0, phase=0.0):
    """Ring in the YZ plane at x: a superellipse with half sizes ry, rz."""
    rz = ry if rz is None else rz
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n + phase
        c, s = math.cos(t), math.sin(t)
        y = ry * math.copysign(abs(c) ** (2 / power), c)
        z = rz * math.copysign(abs(s) ** (2 / power), s)
        pts.append((x, cy + y, cz + z))
    return pts


def angle_of(i, n, phase=0.0):
    return (2 * math.pi * i / n + phase) % (2 * math.pi)


# --------------------------------------------------------------------------
# Flare: a hand flare, orange tube, charcoal ribbed grip, steel collar, pink glass head
# --------------------------------------------------------------------------

def flare():
    s = Skin()
    n = 20
    # (x, r, material of the band from this ring to the next)
    profile = [
        (-0.74, 0.050, "Charcoal"),   # grip end, chamfered
        (-0.76, 0.118, "Charcoal"),
        (-0.745, 0.132, "Charcoal"),
        (-0.70, 0.132, "Charcoal"),   # rib
        (-0.69, 0.122, "Charcoal"),
        (-0.64, 0.122, "Charcoal"),
        (-0.63, 0.132, "Charcoal"),   # rib
        (-0.58, 0.132, "Charcoal"),
        (-0.57, 0.122, "Charcoal"),
        (-0.52, 0.122, "Charcoal"),
        (-0.51, 0.132, "Charcoal"),   # rib
        (-0.46, 0.132, "Charcoal"),
        (-0.45, 0.118, "Orange"),     # step down to the tube
        (-0.12, 0.118, "Yellow"),     # yellow band
        (-0.06, 0.118, "Orange"),
        (0.30, 0.118, "SteelDark"),   # seam
        (0.31, 0.118, "Orange"),
        (0.38, 0.118, "Steel"),
        (0.39, 0.136, "Steel"),       # collar
        (0.47, 0.136, "Steel"),
        (0.48, 0.120, "FlareGlow"),
        (0.50, 0.116, "FlareGlow"),   # glass head, domed
        (0.60, 0.108, "FlareGlow"),
        (0.66, 0.090, "FlareGlow"),
        (0.70, 0.062, "FlareGlow"),
        (0.72, 0.030, "FlareGlow"),
        (0.725, 0.0, None),
    ]
    rings = [ring_x(x, max(r, 1e-4), n=n) for x, r, _ in profile]
    s.loft(rings, lambda j, i: profile[j][2], cap0="Charcoal")
    # Steel pull ring at the grip end, in the XZ plane.
    ring_n, tube_n = 18, 6
    R, rr, cx = 0.075, 0.016, -0.83
    rings = []
    for a in range(ring_n + 1):
        t = 2 * math.pi * a / ring_n
        centre = Vector((cx + R * math.cos(t), 0.0, R * math.sin(t)))
        radial = Vector((math.cos(t), 0.0, math.sin(t)))
        ring = []
        for b in range(tube_n):
            u = 2 * math.pi * b / tube_n
            ring.append(tuple(centre + radial * (rr * math.cos(u)) + Vector((0, 1, 0)) * (rr * math.sin(u))))
        rings.append(ring)
    s.loft(rings, lambda j, i: "Steel")
    # Eyelet from the end cap to the ring.
    eyelet = [ring_x(x, 0.022, n=8) for x in (-0.77, -0.745)]
    s.loft(eyelet, lambda j, i: "Steel", cap0="Steel")
    return s


# --------------------------------------------------------------------------
# Med Gel: an auto-injector, sand body, recessed green gel window, charcoal grip, orange cap
# --------------------------------------------------------------------------

def medgel():
    s = Skin()
    n = 28
    win_lo, win_hi = math.radians(40), math.radians(140)   # window arc on top (+Z side)

    def in_window(t):
        return win_lo <= t <= win_hi

    # (x, r, r in window, band material, window material)
    profile = [
        (-0.62, 0.060, None, "Orange", None),
        (-0.64, 0.150, None, "Orange", None),   # safety cap
        (-0.62, 0.168, None, "Orange", None),
        (-0.46, 0.168, None, "Recess", None),
        (-0.455, 0.150, None, "Recess", None),
        (-0.44, 0.150, None, "Charcoal", None),
        (-0.43, 0.172, None, "Charcoal", None),   # grip ribs
        (-0.39, 0.172, None, "Charcoal", None),
        (-0.38, 0.164, None, "Charcoal", None),
        (-0.35, 0.164, None, "Charcoal", None),
        (-0.34, 0.172, None, "Charcoal", None),
        (-0.30, 0.172, None, "Charcoal", None),
        (-0.29, 0.164, None, "Charcoal", None),
        (-0.26, 0.164, None, "Charcoal", None),
        (-0.25, 0.172, None, "Sand", None),
        (-0.20, 0.172, 0.172, "Sand", "Sand"),
        (-0.19, 0.172, 0.150, "Sand", "Gel"),     # window wall down
        (0.21, 0.172, 0.150, "Sand", "Sand"),
        (0.22, 0.172, 0.172, "Sand", "Sand"),     # window wall up
        (0.28, 0.172, None, "Yellow", None),       # yellow dose band
        (0.32, 0.172, None, "Sand", None),
        (0.38, 0.172, None, "Sand", None),
        (0.40, 0.160, None, "Steel", None),        # tapered nose
        (0.48, 0.128, None, "Steel", None),
        (0.49, 0.112, None, "Steel", None),
        (0.56, 0.112, None, "Steel", None),        # needle shroud
        (0.57, 0.090, None, "Recess", None),
        (0.575, 0.0, None, None, None),
    ]
    rings = []
    for x, r, rw, _, _ in profile:
        ring = []
        for i in range(n):
            t = angle_of(i, n)
            radius = rw if (rw is not None and in_window(t)) else r
            ring.append((x, max(radius, 1e-4) * math.cos(t), max(radius, 1e-4) * math.sin(t)))
        rings.append(ring)

    def paint(j, i):
        x, r, rw, band, win = profile[j]
        t = angle_of(i + 0.5, n)
        if win is not None and in_window(t):
            return win
        return band

    s.loft(rings, paint, cap0="Orange")
    # A green cross on each side (+Y and -Y): an inlay wrapped round the body, 0.004 proud.
    def wrap(x, t, radius):
        return (x, radius * math.cos(t), radius * math.sin(t))

    half_arc = 0.10 / 0.172          # arm half length as an angle on the body
    half_bar = 0.022 / 0.172         # arm half width as an angle
    for centre in (0.0, math.pi):
        arms = (
            ((-0.10, 0.10), (centre - half_bar, centre + half_bar), 2),
            ((-0.022, 0.022), (centre - half_arc, centre + half_arc), 8),
        )
        for (x0, x1), (t0, t1), steps in arms:
            for k in range(steps):
                ta = t0 + (t1 - t0) * k / steps
                tb = t0 + (t1 - t0) * (k + 1) / steps
                lo = [wrap(x0, ta, 0.168), wrap(x1, ta, 0.168), wrap(x1, tb, 0.168), wrap(x0, tb, 0.168)]
                hi = [wrap(x0, ta, 0.176), wrap(x1, ta, 0.176), wrap(x1, tb, 0.176), wrap(x0, tb, 0.176)]
                s.loft([lo, hi], lambda j, i: "Gel", cap1="Gel")
    return s


# --------------------------------------------------------------------------
# Scanner: a handheld survey scanner. A slim chamfered slab, a raised screen with radar rings,
# charcoal grip sides, a small radar dish on the front, a whip antenna at the rear corner.
# --------------------------------------------------------------------------

def chamfer_rect(x, w, h, c, z0=0.0, bulge=0.0):
    """8-point ring in YZ at x. Faces (point i to i+1): 0 top-right chamfer, 1 top,
    2 top-left chamfer, 3 left side (-Y), 4 bottom-left chamfer, 5 bottom,
    6 bottom-right chamfer, 7 right side (+Y)."""
    wb = w + bulge
    return [
        (x, wb, z0 + h - c), (x, w - c, z0 + h), (x, -w + c, z0 + h), (x, -wb, z0 + h - c),
        (x, -wb, z0 - h + c), (x, -w + c, z0 - h), (x, w - c, z0 - h), (x, wb, z0 - h + c),
    ]


def disc_loft(s, centre, axis, profile, n):
    """Lathe around an arbitrary axis: profile is [(height along axis, radius, material)]."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rings = []
    for h, r, _ in profile:
        ring = []
        for i in range(n):
            t = 2 * math.pi * i / n
            ring.append(tuple(Vector(centre) + axis * h + (u * math.cos(t) + v * math.sin(t)) * max(r, 1e-4)))
        rings.append(ring)
    s.loft(rings, lambda j, i: profile[j][2])


def scanner():
    s = Skin()
    H, C = 0.085, 0.028
    # (x, half width, bulge of the side faces) from the rear (-X) to the front (+X)
    secs = [(-0.66, 0.22, 0.0), (-0.63, 0.25, 0.0)]
    rib_x = [-0.58, -0.555, -0.53, -0.505, -0.48, -0.455, -0.43, -0.405, -0.38, -0.355, -0.33]
    for k, x in enumerate(rib_x):
        secs.append((x, 0.25, 0.010 if k % 2 == 1 else 0.0))
    secs += [(-0.20, 0.25, 0.0), (0.30, 0.215, 0.0), (0.33, 0.185, 0.0)]
    rings = []
    for idx, (x, w, b) in enumerate(secs):
        inset = idx in (0, len(secs) - 1)
        rings.append(chamfer_rect(x, w, H - (0.03 if inset else 0.0), C, bulge=b))
    grip_last = 2 + len(rib_x)          # band index where the grip ends

    def paint(j, i):
        if j == 0 or j == len(secs) - 2:
            return "Charcoal"           # rear and front chamfered ends
        if 1 <= j < grip_last and i in (3, 7):
            return "Charcoal"           # ribbed grip sides
        if i in (4, 5, 6):
            return "Charcoal"           # underside
        return "Sage"

    s.loft(rings, paint, cap0="Charcoal", cap1="Charcoal")

    top = H

    def rect(x0, x1, y, z):
        return [(x0, -y, z), (x1, -y, z), (x1, y, z), (x0, y, z)]

    # Raised screen: bezel wall from inside the shell, lip, inner wall down to the glass.
    sx0, sx1, sy = -0.56, 0.06, 0.175
    bezel = [
        rect(sx0, sx1, sy, top - 0.01),
        rect(sx0, sx1, sy, top + 0.014),
        rect(sx0 + 0.02, sx1 - 0.02, sy - 0.02, top + 0.014),
        rect(sx0 + 0.02, sx1 - 0.02, sy - 0.02, top + 0.006),
    ]
    s.loft(bezel, lambda j, i: "Charcoal")
    s.loft([rect(sx0 + 0.02, sx1 - 0.02, sy - 0.02, top + 0.006),
            rect(sx0 + 0.021, sx1 - 0.021, sy - 0.021, top + 0.006)],
           lambda j, i: "Cyan", cap1="Cyan")
    # Radar rings and a cross-hair on the glass, thin dark lines 0.002 proud.
    cx, gz = (sx0 + sx1) / 2, top + 0.008
    for r in (0.055, 0.115):
        n = 32
        outer = [(cx + r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), gz) for i in range(n)]
        inner = [(cx + (r - 0.006) * math.cos(2 * math.pi * i / n), (r - 0.006) * math.sin(2 * math.pi * i / n), gz) for i in range(n)]
        s.loft([outer, inner], lambda j, i: "Recess")
        s.loft([[(p[0], p[1], gz - 0.002) for p in outer], outer], lambda j, i: "Recess")
    for (x0, x1, y0, y1) in ((sx0 + 0.03, sx1 - 0.03, -0.003, 0.003), (cx - 0.003, cx + 0.003, -sy + 0.03, sy - 0.03)):
        lo = [(x0, y0, gz - 0.002), (x1, y0, gz - 0.002), (x1, y1, gz - 0.002), (x0, y1, gz - 0.002)]
        hi = [(x0, y0, gz), (x1, y0, gz), (x1, y1, gz), (x0, y1, gz)]
        s.loft([lo, hi], lambda j, i: "Recess", cap1="Recess")
    # Yellow bolt heads at the bezel corners.
    for bx, by in ((sx0 + 0.01, -sy + 0.01), (sx0 + 0.01, sy - 0.01), (sx1 - 0.01, -sy + 0.01), (sx1 - 0.01, sy - 0.01)):
        disc_loft(s, (bx, by, top + 0.012), (0, 0, 1), [(0.0, 0.009, "Yellow"), (0.006, 0.009, "Yellow"), (0.0065, 0.0, None)], 8)

    # Two status lamps ahead of the screen.
    for y, mat in ((-0.11, "Yellow"), (-0.05, "Orange")):
        disc_loft(s, (0.15, y, top - 0.005), (0, 0, 1), [(0.0, 0.016, mat), (0.017, 0.016, mat), (0.019, 0.0, None)], 10)

    # Radar dish on the front top, tilted forward 35 degrees on a short steel post.
    post = (0.21, 0.07, top - 0.01)
    disc_loft(s, post, (0, 0, 1), [(0.0, 0.03, "Steel"), (0.05, 0.03, "Steel"), (0.055, 0.022, "Steel"),
                                    (0.075, 0.022, "Steel"), (0.08, 0.0, None)], 10)
    tilt = math.radians(35)
    axis = Vector((math.sin(tilt), 0, math.cos(tilt)))
    hub = Vector(post) + Vector((0, 0, 0.085))
    disc_loft(s, hub, axis, [
        (0.0, 0.018, "Steel"),
        (0.008, 0.06, "Steel"),
        (0.030, 0.118, "Steel"),
        (0.040, 0.128, "Steel"),      # rim
        (0.046, 0.124, "SteelDark"),
        (0.030, 0.100, "SteelDark"),  # inner bowl
        (0.012, 0.040, "SteelDark"),
        (0.010, 0.012, "Steel"),
        (0.060, 0.010, "Steel"),      # feed stalk
        (0.062, 0.020, "Cyan"),
        (0.080, 0.020, "Cyan"),       # emitter
        (0.082, 0.0, None),
    ], 20)

    # Whip antenna at the rear left corner, orange tip.
    base = (-0.60, -0.20, top - 0.01)
    disc_loft(s, base, (0, 0, 1), [
        (0.0, 0.024, "Steel"), (0.04, 0.024, "Steel"), (0.045, 0.012, "Steel"),
        (0.40, 0.008, "Steel"), (0.402, 0.018, "Orange"), (0.44, 0.018, "Orange"), (0.445, 0.0, None),
    ], 8)
    return s


# --------------------------------------------------------------------------
# Data Tape: a data cartridge, charcoal case, sand label with a cyan stripe, a dark window with
# two steel reels, steel screws at the corners. Only the lobby Index shows it.
# --------------------------------------------------------------------------

def data_tape():
    s = Skin()
    H, C, W = 0.08, 0.025, 0.36
    xs = [(-0.55, True), (-0.525, False), (0.525, False), (0.55, True)]
    rings = [chamfer_rect(x, W - (0.025 if inset else 0.0), H - (0.025 if inset else 0.0), C) for x, inset in xs]
    s.loft(rings, lambda j, i: "Charcoal", cap0="Charcoal", cap1="Charcoal")
    top = H

    def panel(x0, x1, y0, y1, z0, z1, mat):
        lo = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]
        hi = [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        s.loft([lo, hi], lambda j, i: mat, cap1=mat)

    # Label on the +Y half, a cyan stripe along its top edge, two printed lines.
    panel(-0.44, 0.44, 0.03, 0.31, top - 0.004, top + 0.006, "Sand")
    panel(-0.44, 0.44, 0.255, 0.31, top + 0.006, top + 0.009, "Cyan")
    panel(-0.38, 0.30, 0.19, 0.205, top + 0.006, top + 0.008, "Recess")
    panel(-0.38, 0.10, 0.12, 0.135, top + 0.006, top + 0.008, "Recess")
    # Reel window on the -Y half, reels and the tape between them.
    panel(-0.32, 0.32, -0.29, -0.05, top - 0.004, top + 0.004, "Recess")
    for x in (-0.15, 0.15):
        disc_loft(s, (x, -0.17, top + 0.003), (0, 0, 1),
                  [(0.0, 0.085, "Steel"), (0.008, 0.085, "Steel"), (0.009, 0.03, "Steel"),
                   (0.009, 0.028, "Charcoal"), (0.014, 0.028, "Charcoal"), (0.015, 0.0, None)], 18)
    panel(-0.15, 0.15, -0.205, -0.135, top + 0.003, top + 0.007, "SteelDark")
    # Corner screws.
    for x in (-0.49, 0.49):
        for y in (-0.31, 0.31):
            disc_loft(s, (x, y, top - 0.003), (0, 0, 1),
                      [(0.0, 0.022, "Steel"), (0.007, 0.022, "Steel"), (0.0075, 0.0, None)], 8)
    return s


ITEMS = {
    "Flare": (flare, Vector((0, -1.2, 0.14))),
    "MedGel": (medgel, Vector((0, 0, 0.18))),
    "Scanner": (scanner, Vector((0, 1.3, 0.085))),
    "DataTape": (data_tape, Vector((0, 2.6, 0.08))),
}
HANDLE_MATERIAL = {"Flare": "Orange", "MedGel": "Sand", "Scanner": "Sage", "DataTape": "Charcoal"}


def clear_collection():
    col = bpy.data.collections.get(COLLECTION)
    if col is None:
        col = bpy.data.collections.new(COLLECTION)
        bpy.context.scene.collection.children.link(col)
    for obj in list(col.objects):
        mesh = obj.data
        bpy.data.objects.remove(obj)
        if mesh and mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    return col


def build_all():
    col = clear_collection()
    report = {}
    for name, (fn, offset) in ITEMS.items():
        # Meshes are built about the item's own origin; the empty root places it.
        parts = fn().build(name, col, Vector())
        root = bpy.data.objects.new(name, None)
        col.objects.link(root)
        root.location = offset
        for mname, obj in parts.items():
            obj.parent = root
            obj["RobloxMaterial"] = PALETTE[mname][4]
            obj["PaletteName"] = mname
        handle = parts[HANDLE_MATERIAL[name]]
        handle.name = f"{name}_Handle"
        tris = sum(len(p.vertices) - 2 for o in parts.values() for p in o.data.polygons)
        report[name] = {"objects": sorted(o.name for o in parts.values()), "tris": tris}
    return report


def export_item(name):
    """FBX for one item: its objects renamed to Handle and palette names, about the origin.
    Also returns its install spec entry (part name -> palette colour and Roblox material)."""
    import json  # noqa: F401  (kept with the export for headless runs)
    root = bpy.data.objects[name]
    saved = root.location.copy()
    root.location = (0, 0, 0)
    children = [o for o in root.children if o.type == "MESH"]
    renamed = []
    spec = {}
    for obj in children:
        palette = obj["PaletteName"]
        part_name = "Handle" if obj.name.endswith("_Handle") else palette
        renamed.append((obj, obj.name))
        obj.name = part_name
        hexc, _, _, _, roblox_material = PALETTE[palette]
        spec[part_name] = {"palette": palette, "color": [int(c * 255 + 0.5) for c in hex_rgb(hexc)],
                           "material": roblox_material}
    bpy.context.view_layer.update()
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for obj in children:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = children[0]
    path = HERE / f"{name}.fbx"
    try:
        bpy.ops.export_scene.fbx(filepath=str(path), use_selection=True, object_types={"MESH"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", bake_anim=False,
                                 add_leaf_bones=False, axis_forward="-Y", axis_up="Z", apply_unit_scale=False,
                                 global_scale=1.0, path_mode="AUTO", embed_textures=False, use_custom_props=False)
    finally:
        for obj, old in renamed:
            obj.name = old
        root.location = saved
    tris = sum(len(p.vertices) - 2 for o in children for p in o.data.polygons)
    corners = [o.matrix_world @ Vector(c) for o in children for c in o.bound_box]
    size = [round(max(p[i] for p in corners) - min(p[i] for p in corners), 4) for i in range(3)]
    folder = "IndexOnly" if name == "DataTape" else "WorldItems"
    return path, {"parts": spec, "triangles": tris, "size": size, "folder": folder}


def export_all():
    import json
    spec = {"source": "assets/models/field-items/build_field_items.py", "units": "1 Blender unit = 1 stud",
            "items": {}}
    for name in ITEMS:
        path, entry = export_item(name)
        spec["items"][name] = entry
        print("exported", path)
    (HERE / "install-spec.json").write_text(json.dumps(spec, indent=2) + "\n", encoding="utf8", newline="\n")
    return spec


if __name__ == "__main__":
    print(build_all())
    if "--export" in sys.argv:
        export_all()
