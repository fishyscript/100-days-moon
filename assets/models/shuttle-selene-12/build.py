"""Shuttle_Selene12: the intact ship behind the Crashed Cargo Lander wreck.

Blender coords: X right, -Y nose, +Z up, one unit = one stud, origin on the ground under the
hull centre. Roblox conversion (-Bx, Bz, By), so the nose is -Z, as in the run intro's landing
frame. Hull envelope, ramp hinge, pods and legs follow RunIntroConfig's timing-pass stand-in.

The hull is one parametric skin. Panels, frames, stripes and windows are sampled from that skin
instead of being boxes laid on it, which keeps it from reading as stacked parts.

    python -B assets/models/poi-kit/run_build.py assets/models/shuttle-selene-12/build.py [--quick --geometry-only --no-export]
"""
import sys
import math
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc  # noqa: E402
import poi_kit as pk  # noqa: E402

k = pk.k
F = pk.Frame

STEM = "Shuttle_Selene12"
MAX_TRIANGLES = 12000
MAX_MESHES = 16
HINGE = (0.0, 31.0, 2.4)
RAMP_LENGTH = 10.3          # closes against the door top; the stand-in's 14 would stand proud of the roof
RAMP_WIDTH = 10.0
RAMP_OPEN_DEGREES = 13.5    # 10.3 * sin(13.5) reaches the ground from the hinge height
DOOR_TOP = 12.7
HOLD_END = 9.0
POD_X = 10.4
POD_Z = 8.0
POD_R = 2.7

# Half-profile indices. Belly to S_BELLY, sage skirt to S_WAIST, sand above it.
S_BELLY, S_WAIST, S_WALL, S_ROOF, S_TOP = 2, 5, 7, 11, 13

# y, belly z, waist z, roof z, waist half width, belly half width, roof half width
KEYS = (
    (-31.0, 5.4, 6.1, 7.0, 1.5, .8, .8),
    (-30.2, 4.3, 6.2, 8.2, 3.0, 1.7, 1.5),
    (-28.6, 3.4, 6.4, 9.5, 4.6, 2.7, 2.2),
    (-26.5, 2.8, 6.5, 10.8, 5.6, 3.4, 2.8),
    (-24.0, 2.4, 6.6, 12.8, 6.2, 3.9, 3.3),
    (-21.0, 2.1, 6.6, 13.9, 6.6, 4.3, 3.7),
    (-17.0, 2.0, 6.6, 14.0, 6.8, 4.6, 3.9),
    (-9.0, 2.0, 6.6, 13.7, 6.9, 4.7, 4.0),
    (8.0, 2.0, 6.6, 13.7, 7.0, 4.8, 4.1),
    (24.0, 2.0, 6.6, 13.6, 7.0, 4.8, 4.1),
    (31.0, 2.0, 6.6, 13.6, 7.0, 4.8, 4.1),
)
STATIONS = (-31, -30.4, -29.6, -28.6, -27.4, -26, -24.4, -22.6, -20.6, -18, -14, -9, -4, 1, 6, 11, 16, 21, 26, 31)
RINGS = (-19.5, -6.2, 6.8, 18.6, 29.7)


def monotone(xs, ys):
    """Monotone cubic (Fritsch-Carlson), so the hull lines curve without overshooting."""
    xs, ys = np.array(xs, float), np.array(ys, float)
    h, delta = np.diff(xs), np.diff(ys) / np.diff(xs)
    m = np.zeros(len(xs))
    m[0], m[-1] = delta[0], delta[-1]
    for i in range(1, len(xs) - 1):
        if delta[i - 1] * delta[i] > 0:
            w0, w1 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w0 + w1) / (w0 / delta[i - 1] + w1 / delta[i])

    def at(x):
        x = min(max(x, xs[0]), xs[-1])
        i = min(int(np.searchsorted(xs, x, side="right")) - 1, len(xs) - 2)
        t = (x - xs[i]) / h[i]
        a, b = t * t * (3 - 2 * t), t * t * (t - 1)
        return ys[i] * (1 - a) + ys[i + 1] * a + h[i] * (m[i] * (t * (t - 1) ** 2) + m[i + 1] * b)
    return at


class Shell(k.Mesh):
    """Open skin. Keeps its authored winding, since it has no inside for recalc to find."""

    def finish(self, pivot=(0, 0, 0), basis=None, scale=1):
        basis = Matrix.Identity(3) if basis is None else Matrix(basis).transposed()
        inv = basis.inverted()
        data = bpy.data.meshes.new(self.name)
        data.from_pydata([(inv @ (Vector(p) - Vector(pivot))) * scale for p in self.v], [], self.f)
        data.materials.append(self.mat)
        data.update()
        bm = bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
        bm.to_mesh(data)
        bm.free()
        obj = bpy.data.objects.new(self.name, data)
        self.collection.objects.link(obj)
        obj.location = Vector(pivot) * scale
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = basis.to_euler()
        obj["RobloxMaterial"] = self.mat["RobloxMaterial"]
        obj["sRGBHex"] = self.mat["sRGBHex"]
        return obj


def shell(site, name, colour):
    mesh = site.mesh(name, colour, smooth_radial=True)
    mesh.__class__ = Shell
    return mesh


def oriented(mesh, points, normal):
    """One face from world points, wound to face `normal`."""
    a, b, c = (Vector(p) for p in points[:3])
    points = list(points)
    if (b - a).cross(c - a).dot(Vector(normal)) < 0:
        points.reverse()
    mesh.add(points, [tuple(range(len(points)))])


def grid_lines(start, end, lines):
    return [start] + [v for v in lines if start + 1e-3 < v < end - 1e-3] + [end]


class Hull:
    def __init__(self):
        columns = list(zip(*KEYS))
        self.curves = [monotone(columns[0], c) for c in columns[1:]]
        self.lines_y = list(STATIONS)
        self.lines_s = list(range(S_TOP + 1))

    def half(self, y):
        zb, zw, zt, hw, bw, tw = (c(y) for c in self.curves)
        tuck = .07 * hw
        rise = min(2.6, (zt - zw) * .46)
        ax, az = hw - tuck, zt - rise
        points = [(0, zb), (bw * .5, zb), (bw, zb),
                  (bw + (hw - bw) * .12, zb + (zw - zb) * .07),
                  (bw + (hw - bw) * .56, zb + (zw - zb) * .52),
                  (hw, zw),
                  (hw - tuck * .4, zw + (az - zw) * .5),
                  (ax, az)]
        for t in (.25, .5, .75, 1):
            a = t * math.pi / 2
            points.append((tw + (ax - tw) * math.cos(a) ** .8, az + (zt - az) * math.sin(a) ** .8))
        crown = .22 * min(1, tw / 3)
        points += [(tw * .5, zt + crown * .7), (0, zt + crown)]
        return np.array(points)

    def point(self, y, s, side=1, lift=0.0):
        h = self.half(y)
        n = len(h) - 1
        i = min(int(s), n - 1)
        t = s - i
        p = h[i] * (1 - t) + h[i + 1] * t
        if lift:
            def normal(j):
                a, b = h[max(j - 1, 0)], h[min(j + 1, n)]
                d = b - a
                return np.array((d[1], -d[0])) / max(np.hypot(*d), 1e-6)
            nrm = normal(i) * (1 - t) + normal(i + 1) * t
            p = p + nrm / max(np.hypot(*nrm), 1e-6) * lift
        return Vector((side * p[0], y, p[1]))

    def normal(self, y, s, side=1):
        return (self.point(y, s, side, 1.0) - self.point(y, s, side)).normalized()

    def height_s(self, y, z):
        """Skin index at height z on the side wall."""
        h = self.half(y)
        for i in range(S_BELLY, S_ROOF):
            if h[i][1] <= z <= h[i + 1][1]:
                return i + (z - h[i][1]) / (h[i + 1][1] - h[i][1])
        return float(S_ROOF)

    def s_step(self, y, s, distance):
        h = self.half(y)
        i = min(int(s), len(h) - 2)
        return distance / max(np.hypot(*(h[i + 1] - h[i])), 1e-3)

    def patch(self, mesh, ys, ss, side, lift=.0):
        """Grid on the skin. `lift` is a number, or f(i, j) for per-vertex height."""
        rows = len(ys)
        cols = len(ss)
        height = lift if callable(lift) else (lambda i, j: lift)
        verts = [self.point(y, s, side, height(i, j)) for i, y in enumerate(ys) for j, s in enumerate(ss)]
        faces = []
        for i in range(rows - 1):
            for j in range(cols - 1):
                a, b, c, d = i * cols + j, (i + 1) * cols + j, (i + 1) * cols + j + 1, i * cols + j + 1
                faces.append((a, b, c, d) if side > 0 else (d, c, b, a))
        mesh.add(verts, faces)

    def band(self, mesh, lo, hi, side, cols):
        """Skin between two index curves over the stations, for colour lines that run across s."""
        ys = list(STATIONS)
        verts = [self.point(y, lo(y) + (hi(y) - lo(y)) * j / cols, side) for y in ys for j in range(cols + 1)]
        faces = []
        stride = cols + 1
        for i in range(len(ys) - 1):
            for j in range(cols):
                a, b, c, d = i * stride + j, (i + 1) * stride + j, (i + 1) * stride + j + 1, i * stride + j + 1
                faces.append((a, b, c, d) if side > 0 else (d, c, b, a))
        mesh.add(verts, faces)

    def plate(self, mesh, y0, y1, s0, s1, side, height=.05, edge=.07):
        """Raised plate following the skin, with a chamfered edge."""
        es = self.s_step(.5 * (y0 + y1), .5 * (s0 + s1), edge)
        ys = [y0] + grid_lines(y0 + edge, y1 - edge, self.lines_y) + [y1]
        ss = [s0] + grid_lines(s0 + es, s1 - es, self.lines_s) + [s1]
        last_i, last_j = len(ys) - 1, len(ss) - 1
        self.patch(mesh, ys, ss, side, lambda i, j: .01 if i in (0, last_i) or j in (0, last_j) else height)

    def seam_along(self, mesh, y0, y1, s, side, width=.09):
        ds = self.s_step(.5 * (y0 + y1), s, width * .5)
        self.patch(mesh, grid_lines(y0, y1, self.lines_y), [s - ds, s + ds], side, .012)

    def seam_across(self, mesh, y, s0, s1, side, width=.09):
        self.patch(mesh, [y - width / 2, y + width / 2], grid_lines(s0, s1, self.lines_s), side, .012)

    def ring(self, y):
        h = self.half(y)
        right = [Vector((p[0], y, p[1])) for p in h]
        left = [Vector((-p[0], y, p[1])) for p in h[-2:0:-1]]
        return right + left

    def surface_frame(self, y, s, side, lift=0.0):
        """Frame on the skin: local +Z out of the hull, +X toward the tail."""
        n = self.normal(y, s, side)
        x = Vector((0, 1, 0))
        x = (x - n * x.dot(n)).normalized()
        return F(self.point(y, s, side, lift), rotation=Matrix((x, n.cross(x), n)).transposed())


def build_skin(site, hull):
    belly = shell(site, "Belly_Charcoal", "Charcoal")
    skirt = shell(site, "Skirt_Sage", "Sage")
    sand = shell(site, "Hull_Sand", "Sand")
    # The heat shield climbs the nose, so the ship reads as something that re-enters.
    def shield(y):
        t = min(max((-21 - y) / 10, 0), 1)
        return S_BELLY + 2.5 * t * t * (3 - 2 * t)

    for side in (1, -1):
        hull.band(belly, lambda y: 0, shield, side, 5)
        hull.band(skirt, shield, lambda y: S_WAIST, side, 4)
        hull.patch(sand, STATIONS, list(range(S_WAIST, S_TOP + 1)), side)
    cap = site.mesh("NoseCap_Charcoal", "Charcoal", smooth_radial=True)
    ring = hull.ring(-31)
    centre = sum(ring, Vector()) / len(ring)
    rows = [ring]
    for dy, sc in ((.34, .82), (.56, .52), (.66, .18)):
        rows.append([centre + (p - centre) * sc - Vector((0, dy, 0)) for p in ring])
    cap.loft(rows, cap=True)


def build_frames(site, hull):
    frames = shell(site, "Frames_Charcoal", "Charcoal")
    for side in (1, -1):
        for y in RINGS:
            half = .3
            ys = [y - half, y - half + .06, y + half - .06, y + half]
            hull.patch(frames, ys, [2, 3, 5, 7, 8, 9, 10, 11, 13], side,
                       lambda i, j: .11 if i in (1, 2) else .01)
        # A rail along the waist gives the hull one long hard line and breaks up the tube.
        spans = ((-23.5, 29.2),) if side > 0 else ((-23.5, -13.0), (-7.8, 29.2))    # stops at the crew door
        for y0, y1 in spans:
            hull.plate(frames, y0, y1, 4.84, 5.14, side, .17, .05)


def build_panels(site, hull):
    seams = shell(site, "Seams_Glass", "Glass")
    bone = shell(site, "Panels_Bone", "Bone")
    orange = shell(site, "Stripe_Orange", "Orange")
    skirt = shell(site, "SkirtPanels_Sage", "Sage")
    rnd = pk.seeded("selene-panels")
    # Each band splits at its own spacing, so the seams don't line up into a tile grid.
    bands = ((5.9, 7.0, 2), (7.0, 9.1, 3), (9.1, 11.0, 2), (11.0, 12.9, 4))
    for side in (1, -1):
        # Painted stripe just above the skirt, like the wreck's.
        hull.patch(orange, grid_lines(-19.2, 29.4, hull.lines_y), [5.16, 5.5], side, .03)
        hull.seam_along(seams, -20.8, 29.1, 7.0, side)
        hull.seam_along(seams, -20.8, 29.1, 11.0, side)
        hull.seam_along(seams, -20.8, 29.1, 5.9, side, .06)
        for a, b in zip(RINGS, RINGS[1:]):
            for lo, hi, count in bands:
                span = (b - a - .6) / count
                shift = rnd(-.22, .22)
                cuts = [a + .3] + [a + .3 + span * (c + shift) for c in range(1, count)] + [b - .3]
                for y0, y1 in zip(cuts, cuts[1:]):
                    if y0 > a + .4:
                        hull.seam_across(seams, y0, lo, hi, side)
                    if rnd() < .22:
                        hull.plate(bone, y0 + .1, y1 - .1, lo + .08, hi - .08, side, .04, .06)
            # Skirt access panels: long raised sage plates split by seams.
            for c in range(2):
                y0 = a + .6 + c * (b - a) / 2
                y1 = y0 + (b - a) / 2 - .8
                hull.plate(skirt, y0, y1, 3.5, 4.7, side, .05, .08)


def build_cockpit(site, hull):
    mask = shell(site, "CockpitMask_Charcoal", "Charcoal")
    glass = shell(site, "Windows_Glass", "Glass")
    ys = (-27.3, -22.1)
    for side in (1, -1):
        hull.plate(mask, ys[0], ys[1], 7.4, S_TOP, side, .05, .1)
        for s0, s1, y0 in ((12.15, 12.95, -26.9), (10.65, 11.95, -26.8), (9.2, 10.45, -26.5), (7.75, 8.95, -25.6)):
            hull.patch(glass, grid_lines(y0, -22.5, hull.lines_y), grid_lines(s0, s1, hull.lines_s), side, .075)
    # The centre post sits on the join, so the two halves of the mask read as one piece.
    posts = shell(site, "Mullion_Sand", "Sand")
    for side in (1, -1):
        hull.patch(posts, grid_lines(-27.25, -22.15, hull.lines_y), [12.97, S_TOP], side, .09)


def porthole(ring_mesh, glass_mesh, hull, y, s, side, radius=.62):
    c = hull.point(y, s, side, .02)
    n = hull.normal(y, s, side)
    ring_mesh.cylinder(c, radius, .2, n, 10, 0)
    glass_mesh.cylinder(c + n * .1, radius * .68, .06, n, 10, 0)


def build_side_details(site, hull):
    trim = site.mesh("Trim_Charcoal", "Charcoal")
    glass = site.mesh("Ports_Glass", "Glass")
    handles = site.mesh("Hardware_Orange", "Orange")
    cyan = site.mesh("Lights_Cyan", "Cyan")
    crimson = site.mesh("NavPort_Crimson", "Crimson")
    door = shell(site, "Door_Sage", "Sage")
    frames = shell(site, "DoorFrame_Charcoal", "Charcoal")
    seams = site.meshes[f"{site.prefix}_Seams_Glass"]
    bolts = site.mesh("Fasteners_Steel", "Steel")

    for y in (-17.4, -15):
        porthole(trim, glass, hull, y, 6.55, -1)
    for y in (-17.4, -15, -12.6, -10.2):
        porthole(trim, glass, hull, y, 6.55, 1)

    # Crew door on the -X side (Roblox +X), which the touchdown shot looks at.
    y0, y1, side = -12.4, -8.4, -1
    s0, s1 = hull.height_s(-10, 3.5), hull.height_s(-10, 9.6)
    hull.plate(frames, y0 - .42, y1 + .42, s0 - .3, s1 + .3, side, .11, .08)
    hull.plate(door, y0, y1, s0, s1, side, .17, .07)
    f = hull.surface_frame(-10.4, hull.height_s(-10, 8.0), side, .19)
    f.cylinder(trim, (0, 0, .0), .62, .16, (0, 0, 1), 14, .04)
    f.cylinder(glass, (0, 0, .09), .42, .06, (0, 0, 1), 12, 0)
    f = hull.surface_frame(-10.4, hull.height_s(-10, 5.9), side, .19)
    f.box(handles, (1.35, 0, .05), (.22, .9, .14), .03)
    f.box(trim, (-.2, 0, .02), (2.2, .1, .05), 0)
    f = hull.surface_frame(-10.4, hull.height_s(-10, 9.6) + .2, side, .1)
    f.box(cyan, (0, 0, .08), (2.3, .12, .05), 0)
    for y in (y0 - .2, y1 + .2):
        for z in (4.0, 6.5, 9.0):
            s = hull.height_s(-10, z)
            pk.bolt(bolts, hull.point(y, s, side, .1), hull.normal(y, s, side), .07, .05)

    # Vent slats ahead of the pods, on the skirt.
    for sd in (1, -1):
        for i in range(5):
            y = 1.2 + i * .62
            hull.patch(seams, [y, y + .3], [3.65, 4.6], sd, .02)

    # Status strip and nav lights.
    for sd, mesh in ((1, cyan), (-1, crimson)):
        f = hull.surface_frame(-24.5, 5.0, sd, .02)
        f.box(mesh, (0, 0, .06), (1.2, .32, .12), .03)
    for y in (-16, 6.5):
        f = hull.surface_frame(y, 5.75, -1, .03)
        f.box(cyan, (0, 0, .04), (1.5, .07, .05), 0)


def rcs_block(site, hull, y, s, side):
    body = site.mesh("Rcs_Charcoal", "Charcoal")
    steel = site.mesh("RcsNozzles_Steel", "Steel")
    f = hull.surface_frame(y, s, side, .02)
    f.box(body, (0, 0, .16), (1.5, 1.1, .34), .1)
    f.cylinder(steel, (0, 0, .4), .16, .18, (0, 0, 1), 6, 0)
    for sy in (-1, 1):
        f.cylinder(steel, (0, sy * .62, .18), .13, .16, (0, 1, 0), 6, 0)


def build_nose(site, hull):
    for side in (1, -1):
        rcs_block(site, hull, -27.2, 5.0, side)
        rcs_block(site, hull, 26.3, 8.4, side)
    steel = site.mesh("Antenna_Steel", "Steel")
    tip = Vector((0, -31.6, 6.2))
    steel.hose([tip, tip + Vector((0, -3.4, .15))], .07, 6)
    steel.cylinder(tip + Vector((0, -.6, .03)), .17, .9, (0, 1, 0), 8, .03)
    # Chin landing lights.
    cyan = site.meshes[f"{site.prefix}_Lights_Cyan"]
    trim = site.meshes[f"{site.prefix}_Trim_Charcoal"]
    for sx in (-1, 1):
        f = hull.surface_frame(-27.6, 2.9, sx, .01)
        f.cylinder(trim, (0, 0, .06), .5, .14, (0, 0, 1), 12, .03)
        f.cylinder(cyan, (0, 0, .15), .36, .05, (0, 0, 1), 12, 0)


def build_dorsal(site, hull):
    body = site.mesh("Dorsal_Sage", "Sage")
    seams = shell(site, "Radiator_Glass", "Glass")
    steel = site.meshes.get(f"{site.prefix}_Antenna_Steel")
    trim = site.meshes[f"{site.prefix}_Trim_Charcoal"]

    def section(y, w, h):
        z = hull.point(y, S_TOP)[2] - .15
        c = min(.5, h * .55)
        return [(x, y, z + dz) for x, dz in ((-w, 0), (w, 0), (w, h - c), (w - c, h), (c - w, h), (-w, h - c))]

    rows = [section(-14.5, .3, .06), section(-11.5, 1.5, .6), section(-9, 1.8, 1.0), section(6, 1.8, 1.15),
            section(23.5, 1.8, 1.25), section(25.2, 1.5, .7), section(26.8, .3, .06)]
    body.loft(rows)
    # Radiator slats on top of the spine.
    for y0 in (-7.5, 8.0):
        for i in range(12):
            y = y0 + i * 1.08
            top = .85 + (i * 1.08 + y0 + 7.5) * .0085
            z = hull.point(y, S_TOP)[2] + top + .01
            oriented(seams, [(-1, y - .28, z), (1, y - .28, z), (1, y + .28, z), (-1, y + .28, z)], (0, 0, 1))
    # Comm dish and mast.
    z = hull.point(-3.5, S_TOP)[2]
    trim.cylinder((0, -3.5, z + 1.0), .32, .7, (0, 0, 1), 10, .05)
    base = Vector((0, -3.5, z + 1.42))
    dish = site.mesh("Dish_Sand", "Sand", smooth_radial=True)
    n = Vector((.45, -.5, .74)).normalized()
    u = n.orthogonal().normalized()
    v = n.cross(u).normalized()
    profile = [(.0, .0), (.56, .12), (1.05, .4), (1.07, .44), (.56, .19), (.0, .08)]
    dish.ring(base, [(r, d) for r, d in profile], (u, v, n), 14, smooth=True)
    steel.hose([base, base + n * .85], .05, 6)
    # Whip antennas.
    steel.hose([(1.3, 15.5, 14.3), (1.3, 16.0, 17.6)], .05, 5)
    steel.hose([(-1.3, 18.5, 14.3), (-1.3, 19.0, 16.4)], .05, 5)
    # Handrail along the spine, for the crew on a hull walk.
    for sx in (-1, 1):
        points = []
        for y in (-12, -2, 8, 18):
            z = hull.point(y, S_TOP)[2]
            points.append((sx * 2.5, y, z + .32))
            trim.box((sx * 2.5, y, z + .1), (.12, .12, .46), 0)
        steel.hose(points, .05, 5)

    beacon = site.mesh("Beacon_Charcoal", "Charcoal")
    lens = site.mesh("BeaconLens_Crimson", "Crimson")
    z = hull.point(22.4, S_TOP)[2] + .55
    beacon.cylinder((0, 22.4, z + .15), .6, .36, (0, 0, 1), 12, .05)
    beacon.cylinder((0, 22.4, z + .5), .34, .4, (0, 0, 1), 10, .03)
    lens.cylinder((0, 22.4, z + .9), .3, .5, (0, 0, 1), 10, .05)


def revolve(mesh, centre, profile, sides=16):
    """Closed solid about the Y axis through `centre`. profile: (radius, y)."""
    n, u, v = Vector((0, 1, 0)), Vector((1, 0, 0)), Vector((0, 0, 1))
    c = Vector((centre[0], 0, centre[1]))
    mesh.ring(c, [(r, y) for r, y in profile], (u, v, n), sides, smooth=True)


def build_pod(site, sx):
    tag = "L" if sx > 0 else "R"    # Roblox -X is Blender +X, and index 1 of the stand-in pods
    prefix = f"EnginePod_{tag}"
    charcoal = site.mesh(prefix + "_Charcoal", "Charcoal", smooth_radial=True)
    sand = site.mesh(prefix + "Cowl_Sand", "Sand", smooth_radial=True)
    steel = site.mesh(prefix + "Nozzle_Steel", "Steel", smooth_radial=True)
    dark = site.mesh(prefix + "Throat_Charcoal", "Charcoal", smooth_radial=True)
    orange = site.mesh(prefix + "Band_Orange", "Orange", smooth_radial=True)
    x, z = sx * POD_X, POD_Z
    c = (x, z)

    # No intake: these are rocket pods on an airless moon, so the front is a closed tank fairing.
    revolve(charcoal, c, [(.02, 6.7), (.34, 6.8), (.62, 7.1), (.62, 7.3), (.02, 7.3)], 12)
    revolve(sand, c, [(.6, 7.08), (1.2, 7.5), (1.78, 8.2), (2.28, 9.3), (2.62, 10.8), (2.76, 13.0),
                      (2.4, 13.0), (.6, 7.5)])
    revolve(orange, c, [(2.78, 13.1), (2.8, 14.0), (2.6, 14.0), (2.6, 13.1)])
    revolve(charcoal, c, [(2.8, 14.0), (2.82, 21.6), (2.62, 24.6), (2.18, 26.8), (1.9, 27.2),
                          (1.2, 27.2), (1.2, 14.0)])
    revolve(steel, c, [(1.34, 26.8), (1.52, 27.4), (1.92, 29.3), (2.06, 30.2), (1.92, 30.2),
                       (1.34, 28.0), (1.05, 27.4), (1.05, 26.8)])
    revolve(dark, c, [(.01, 27.5), (1.24, 27.5), (1.24, 27.3), (.01, 27.3)])
    # Lift nozzles under the pod: the ship lands flat, so these do the work.
    for y in (12.2, 23.4):
        charcoal.cylinder((x, y, z - 2.72), 1.18, .5, (0, 0, 1), 10, 0)
        steel.cylinder((x, y, z - 3.12), .92, .46, (0, 0, 1), 10, 0)
        dark.cylinder((x, y, z - 3.3), .68, .14, (0, 0, 1), 10, 0)
    # Swept radiator fin, canted out: it gives the ship a spacecraft silhouette from any side.
    fin = site.mesh(prefix + "Fin_Sand", "Sand")
    tip = site.mesh(prefix + "FinTip_Orange", "Orange")
    frame = F((x, 0, z), rotation=pk.rot_axis((0, 1, 0), sx * 28))
    outline = [(16.8, 2.5), (27.4, 2.5), (29.6, 6.9), (26.6, 7.1)]
    tip_line = [(28.6, 6.0), (29.6, 6.9), (26.6, 7.1), (25.9, 6.2)]
    frame.loft(fin, [[(t, y, r) for y, r in outline] for t in (-.13, .13)])
    frame.loft(tip, [[(t, y, r) for y, r in tip_line] for t in (-.16, .16)])
    # Pylon back to the hull: a tapered sage blade, not a box.
    pylon = site.mesh(f"Pylon{tag}_Sage", "Sage")    # stays on the hull when the pod breaks away
    inner, outer = sx * 6.2, sx * (POD_X - 1.6)
    rows = []
    for px, half, h in ((inner, 7.0, .95), (outer, 5.6, .62)):
        rows.append([(px, 18 + half * dy, z + h * dz) for dy, dz in
                     ((-1, -.25), (-.8, -.8), (.8, -.8), (1, -.25), (1, .25), (.8, .8), (-.8, .8), (-1, .25))])
    pylon.loft(rows)


def build_leg(site, index, sx, y):
    charcoal = site.mesh(f"Leg_{index}_Charcoal", "Charcoal", smooth_radial=True)
    steel = site.mesh(f"Leg_{index}Piston_Steel", "Steel", smooth_radial=True)
    x = sx * 9.0
    pad = F((x, y, 0))
    pad.loft(charcoal, [[(px, py, z) for px, py in pk.regular(10, r)]
                        for z, r in ((0, 1.6), (.2, 1.6), (.46, 1.2), (.84, .5))])
    top = Vector((sx * 6.05, y, 4.85))
    knee = Vector((sx * 7.75, y, 2.5))
    foot = Vector((x, y, .8))
    charcoal.hose([top, knee], .6, 8)
    steel.hose([knee, foot], .36, 6)
    for dy in (-2.5, 2.5):
        charcoal.hose([(sx * 8.2, y, 1.9), (sx * 5.1, y + dy, 2.3)], .19, 6)
    charcoal.cylinder(knee, .74, .34, knee - top, 8, 0)
    pad.cylinder(charcoal, (0, 0, .9), .5, .4, (0, 0, 1), 8, 0)
    charcoal.box(top + Vector((-sx * .1, 0, .15)), (1.1, 1.9, 1.3), .12)


def door_polygon():
    w, z0, z1, c = RAMP_WIDTH / 2, HINGE[2], DOOR_TOP, 1.5
    return [(-w, z0), (w, z0), (w, z1 - c), (w - c, z1), (c - w, z1), (-w, z1 - c)]


def ray_to_polygon(origin, direction, polygon):
    best = None
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        ex, ez = b[0] - a[0], b[1] - a[1]
        det = direction[0] * (-ez) + ex * direction[1]
        if abs(det) < 1e-9:
            continue
        ox, oz = a[0] - origin[0], a[1] - origin[1]
        t = (ox * (-ez) + ex * oz) / det
        u = (direction[0] * oz - direction[1] * ox) / det
        if t > 0 and -1e-6 <= u <= 1 + 1e-6 and (best is None or t < best):
            best = t
    return (origin[0] + direction[0] * best, origin[1] + direction[1] * best)


def build_tail(site, hull):
    fascia = shell(site, "Fascia_Sand", "Sand")
    liner = shell(site, "Hold_Charcoal", "Charcoal")
    deck = shell(site, "HoldDeck_Sand", "Sand")
    frame = site.mesh("DoorFrame_Trim", "Charcoal")
    ribs = site.mesh("HoldRibs_Steel", "Steel")
    cyan = site.meshes[f"{site.prefix}_Lights_Cyan"]
    handles = site.meshes[f"{site.prefix}_Hardware_Orange"]
    bolts = site.meshes[f"{site.prefix}_Fasteners_Steel"]
    bulk = site.mesh("Bulkhead_Sage", "Sage")

    polygon = door_polygon()
    centre = (0.0, 7.2)
    ring = hull.ring(31)
    inner = []
    for p in ring:
        d = (p.x - centre[0], p.z - centre[1])
        x, z = ray_to_polygon(centre, d, polygon)
        inner.append(Vector((x, 31, z)))
    for a, b, c, d in zip(ring, ring[1:] + ring[:1], inner[1:] + inner[:1], inner):
        if (a - b).length > 1e-4:
            oriented(fascia, [a, b, c, d], (0, 1, 0))

    # Hold: a liner from the door back to a bulkhead, facing in.
    y0, y1 = HOLD_END, 31.0
    mid = Vector((0, 20, 7.5))
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        q = [Vector((a[0], y0, a[1])), Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1]))]
        centroid = sum(q, Vector()) / 4
        centroid.y = mid.y
        target = deck if a[1] == b[1] == HINGE[2] else liner
        oriented(target, q, mid - centroid)
    oriented(liner, [Vector((x, y0, z)) for x, z in polygon], (0, 1, 0))
    for y in (13, 18, 23, 28):
        for sx in (-1, 1):
            ribs.box((sx * 4.86, y, 6.9), (.28, .4, 8.9), 0)
            ribs.box((sx * 2.2, y, 12.5), (3.0, .4, .28), 0)
    for sx in (-1, 1):
        cyan.box((sx * 3.2, 20.5, DOOR_TOP - .06), (.16, 19, .1), 0)
        ribs.box((sx * 4.72, 20.5, 3.4), (.14, 21, .16), 0)
    bulk.box((0, y0 + .18, 6.1), (3.8, .3, 6.4), .06)
    handles.box((1.35, y0 + .42, 5.8), (.2, .12, .9), .03)
    cyan.box((0, y0 + .4, 9.6), (2.4, .05, .14), 0)

    # Door frame: one chamfered band, proud of the fascia, so the mouth reads as a pressure door.
    outer = k.chamfer_outline(-5.75, 5.75, 1.9, 13.35, 2.1)
    bore = k.chamfer_outline(-5.02, 5.02, 2.0, DOOR_TOP + .02, 1.5)
    rows = [[(x, y, z) for x, z in outer] for y in (30.9, 31.34)]
    rows += [[(x, 31.34, z) for x, z in k.chamfer_outline(-5.5, 5.5, 2.1, 13.1, 1.9)]]
    rows += [[(x, y, z) for x, z in bore] for y in (31.34, 30.7)]
    frame.loft(rows, cap=False)
    for sx in (-1, 1):
        for z in (4.0, 7.0, 10.0):
            pk.bolt(bolts, (sx * 5.36, 31.36, z), (0, 1, 0), .08, .06)

    # Hinge knuckles at the sill.
    for x in (-3.6, 0, 3.6):
        ribs.cylinder((x, 31.1, HINGE[2] - .08), .3, 1.5, (1, 0, 0), 10, .03)


def build_ramp(site):
    names = []

    def part(name, colour):
        mesh = site.mesh(name, colour)
        names.append(mesh.name)
        return mesh

    body = part("Ramp_Charcoal", "Charcoal")
    deck = part("RampDeck_Sand", "Sand")
    edge = part("RampEdge_Yellow", "Yellow")
    outer = part("RampOuter_Sand", "Sand")
    r = F(HINGE)    # exported flat, so the game can pose it about the hinge
    w, length = RAMP_WIDTH / 2 - .06, RAMP_LENGTH
    outline = [(-w, 0), (w, 0), (w, length - 1.5), (w - 1.5, length), (1.5 - w, length), (-w, length - 1.5)]
    r.prism_z(body, outline, -.46, -.04)
    deck_out = [(x * .96, y * .985 + .05) for x, y in outline]
    r.prism_z(deck, deck_out, -.04, .04)
    for sx in (-1, 1):
        r.box(edge, (sx * (w - .24), (length - 1.6) / 2 + .1, .05), (.2, length - 1.8, .06), 0)
    for i in range(8):
        y = .9 + i * 1.04
        r.box(body, (0, y, .06), (w * 1.7, .16, .06), 0)
    r.box(edge, (0, length - .22, .05), (w * 1.28, .2, .06), 0)
    # The outside of the door, seen from behind in flight.
    r.box(outer, (0, 4.6, -.5), (7.4, 7.0, .08), .03)
    r.box(body, (0, 4.6, -.56), (.3, 7.0, .05), 0)



GLYPHS = {
    "S": (".####", "#....", "#....", ".###.", "....#", "....#", "####."),
    "E": ("#####", "#....", "#....", "####.", "#....", "#....", "#####"),
    "L": ("#....", "#....", "#....", "#....", "#....", "#....", "#####"),
    "N": ("#...#", "##..#", "#.#.#", "#.#.#", "#.#.#", "#..##", "#...#"),
    "1": ("..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."),
    "2": (".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"),
    " ": (".....",) * 7,
}


def stencil(mesh, hull, text, y_start, z_top, side, cell):
    """Painted lettering on the side wall. Reads left to right from outside the ship."""
    direction = 1 if side > 0 else -1
    for index, letter in enumerate(text):
        for row, line in enumerate(GLYPHS[letter]):
            z1 = z_top - row * cell
            z0 = z1 - cell
            col = 0
            while col < 5:
                if line[col] != "#":
                    col += 1
                    continue
                end = col
                while end + 1 < 5 and line[end + 1] == "#":
                    end += 1
                a = y_start + direction * (index * 6 + col) * cell
                b = y_start + direction * (index * 6 + end + 1) * cell
                y0, y1 = min(a, b), max(a, b)
                ym = .5 * (y0 + y1)
                s0, s1 = hull.height_s(ym, z0), hull.height_s(ym, z1)
                hull.patch(mesh, [y0, y1], grid_lines(s0, s1, hull.lines_s), side, .07)    # above the plates
                col = end + 1


def build_markings(site, hull):
    paint = shell(site, "Markings_Charcoal", "Charcoal")
    stencil(paint, hull, "SELENE 12", -5.2, 10.8, 1, .19)
    stencil(paint, hull, "SELENE 12", 5.2, 10.8, -1, .19)


def build(site):
    hull = Hull()
    build_skin(site, hull)
    build_frames(site, hull)
    build_panels(site, hull)
    build_cockpit(site, hull)
    build_side_details(site, hull)
    build_nose(site, hull)
    build_dorsal(site, hull)
    build_tail(site, hull)
    build_ramp(site)
    build_markings(site, hull)
    for sx in (1, -1):
        build_pod(site, sx)
    index = 1
    for y in (-20, 20):
        for sx in (1, -1):
            build_leg(site, index, sx, y)
            index += 1


def part_group(name):
    """Only these parts move on their own. Everything else merges by colour with the hull."""
    if "BeaconLens" in name or "NavPort" in name:
        return "Beacon"
    if "_Ramp" in name:
        return "Ramp"
    if "EnginePod_L" in name:
        return "EnginePodL"
    return "Hull"


def merge_parts(objects):
    """One single-colour mesh per part and colour, which is what the installers expect."""
    groups = {}
    for obj in objects:
        colour = obj.data.materials[0].name.split("_", 1)[1]
        groups.setdefault(f"SEL_{part_group(obj.name)}_{colour}", []).append(obj)
    merged = []
    for name, members in groups.items():
        for obj in bpy.context.selected_objects:
            obj.select_set(False)
        for obj in members:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = members[0]
        if len(members) > 1:
            bpy.ops.object.join()
        members[0].name = name
        members[0].data.name = name
        merged.append(members[0])
    return merged


def markers():
    """Attachment points for the installer. Thrusters are VFX sockets, the lights are the ship's own."""
    thrusters = []
    for sx, tag in ((1, "L"), (-1, "R")):
        thrusters.append({"name": f"ThrusterMain_{tag}", "position": [sx * POD_X, 30.2, POD_Z], "direction": [0, 1, 0]})
        for y, label in ((12.2, "Fore"), (23.4, "Aft")):
            thrusters.append({"name": f"ThrusterLift{label}_{tag}", "position": [sx * POD_X, y, POD_Z - 3.4], "direction": [0, 0, -1]})
    return {"schema": "shuttle-markers-1", "axis_convention": pk.AXIS_CONVENTION, "hinge": list(HINGE),
            "rampLength": RAMP_LENGTH, "rampOpenDegrees": RAMP_OPEN_DEGREES, "thrusters": thrusters,
            "lights": [{"name": "HoldLight", "position": [0, 22, 8]}, {"name": "RampLight", "position": [0, 34, 6]},
                       {"name": "BeaconLight", "position": [0, 22.4, 16.5]}]}


# --------------------------------------------------------------------------
# Renders
# --------------------------------------------------------------------------
def camera(site, name, location, target, lens=None, vfov=None, ortho=None):
    data = bpy.data.cameras.new(site.prefix + "_Cam_" + name)
    obj = bpy.data.objects.new(data.name, data)
    site.preview.objects.link(obj)
    obj.location = Vector(location)
    k.aim(obj, Vector(target))
    data.clip_end = 4000
    if ortho:
        data.type = "ORTHO"
        data.ortho_scale = ortho
    elif vfov:
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(vfov)
    else:
        data.lens = lens
    return obj


def crew_dummy(site, position, material):
    """Preview-only astronaut, 5.3 studs tall, for scale."""
    mesh = k.Mesh(site.prefix + "_Preview_Crew", material, site.preview)
    x, y, z = position
    mesh.box((x, y, z + 3.05), (1.5, .9, 1.7), .22, segments=2)
    mesh.box((x, y + .62, z + 3.15), (1.1, .5, 1.3), .12)
    mesh.cylinder((x, y, z + 4.2), .36, .3, (0, 0, 1), 10, 0)
    mesh.dome((x, y, z + 4.3), .62, 1.0, (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))), 12, 5)
    for sx in (-.42, .42):
        mesh.hose([(x + sx, y, z + .02), (x + sx, y, z + 2.3)], .34, 8)
    for sx in (-.98, .98):
        mesh.hose([(x + sx, y, z + 3.75), (x + sx * 1.1, y, z + 2.1)], .24, 8)
    mesh.finish()


def render(scene, cam, path, width, height):
    scene.camera = cam
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def moon_mode(site, scene):
    """Rough in-game lighting: no sky light, a low hard sun, and the ship's own glow."""
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .012
    for obj in site.preview.objects:
        if obj.type == "LIGHT":
            obj.hide_render = True
    sun = bpy.data.lights.new(site.prefix + "_Sun", "SUN")
    sun.energy = 1.1
    sun.angle = math.radians(.5)
    sun.color = (.82, .88, 1)
    o = bpy.data.objects.new(sun.name, sun)
    site.preview.objects.link(o)
    o.rotation_euler = (math.radians(62), 0, math.radians(-70))
    for name, loc, energy, colour in (("HoldGlow", (0, 22, 8), 2600, (.65, .92, 1)),
                                      ("RampGlow", (0, 34, 6), 700, (.65, .92, 1)),
                                      ("BeaconGlow", (0, 22.4, 16.5), 500, (1, .2, .22))):
        light = bpy.data.lights.new(site.prefix + "_" + name, "POINT")
        light.energy = energy
        light.color = colour
        light.shadow_soft_size = .6
        lo = bpy.data.objects.new(light.name, light)
        site.preview.objects.link(lo)
        lo.location = loc
    for material in site.materials.values():
        if material["RobloxMaterial"] == "Neon":
            bs = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            bs.inputs["Emission Strength"].default_value = 7


def use_gpu(scene):
    """Final passes only. Falls back to the CPU if OptiX isn't available."""
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for device in prefs.devices:
            device.use = device.type == "OPTIX"
        if any(device.use for device in prefs.devices):
            scene.cycles.device = "GPU"
    except (KeyError, TypeError, ValueError) as error:
        print("GPU unavailable:", error, flush=True)
    print("CYCLES DEVICE", scene.cycles.device, flush=True)


def sample_sheet(renders, out):
    """Studio views on top, the rough in-game lighting below them, the profile along the bottom."""
    width, height = 960, 540
    strip = int(2 * width * renders["side"][1] / renders["side"][0])
    sheet = np.full((2 * height + strip, 2 * width, 3), 24, np.uint8)
    for name, column, row in (("front", 0, 0), ("rear", 1, 0), ("moon-touchdown", 0, 1), ("moon-ramp", 1, 1)):
        image = k.load_image(renders[name][2])[:, :, :3]
        sheet[row * height:(row + 1) * height, column * width:(column + 1) * width] = k.resize(image, width, height)
    sheet[2 * height:, :] = k.resize(k.load_image(renders["side"][2])[:, :, :3], 2 * width, strip)
    k.save_png(out, sheet)


def pose_ramp(parts, degrees):
    """Lowers the flat-exported ramp about its hinge. Negative degrees raise it."""
    hinge = Vector(HINGE)
    pose = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(-degrees), 4, "X") @ Matrix.Translation(-hinge)
    for obj in parts:
        obj.matrix_world = pose


def main():
    opts = bc.flags()
    bc.reset_scene()
    site = pk.Site("SEL", STEM, [str(p) for p in bc.PALETTES])
    build(site)
    objects = merge_parts(site.build_objects())
    rep = pk.report(site, objects)
    print("MESH REPORT", {key: rep[key] for key in ("object_count", "triangles", "dimensions", "bounds_min", "bounds_max")}, flush=True)
    print("LARGEST", [(r["name"], r["triangles"]) for r in sorted(rep["objects"], key=lambda r: -r["triangles"])[:12]], flush=True)
    assert rep["triangles"] <= MAX_TRIANGLES, rep["triangles"]
    assert rep["object_count"] <= MAX_MESHES, rep["object_count"]
    assert all(r["zero_area_triangles"] == 0 for r in rep["objects"]), [(r["name"], r["zero_area_triangles"]) for r in rep["objects"]]
    assert all(len(o.data.materials) == 1 for o in objects)
    pk.k.write_json(HERE / "mesh-report.json", rep)
    pk.k.write_json(HERE / "markers.json", markers())
    if opts["geometry_only"]:
        return

    samples = 16 if opts["quick"] else 96
    scale = .5 if opts["quick"] else 1
    pk.setup_render(site, 800, samples, ground_size=2000)
    scene = bpy.context.scene
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    if not opts["quick"]:
        use_gpu(scene)
    pk.add_lights(site, (0, 0, 7), scale=1.25)
    suit = k.material("PreviewSuit", "#E2E0DA", "SmoothPlastic")
    for position in ((-2.2, 42.5, 0), (1.8, 45.5, 0), (-3.6, 48.5, 0)):
        crew_dummy(site, position, suit)

    wide, tall = int(1280 * scale), int(720 * scale)
    front = camera(site, "front", (-54, -66, 13), (0, -5, 7), lens=50)
    rear = camera(site, "rear", (-30, 74, 11), (0, 14, 6.5), lens=50)
    side = camera(site, "side", (-130, 5, 8), (0, 5, 8), ortho=92)
    out = HERE / ".runtime" / "renders"
    renders = {}

    def shot(name, cam, height=tall):
        renders[name] = (wide, height, out / f"{name}.png")
        render(scene, cam, renders[name][2], wide, height)

    ramp = [o for o in objects if o.name.startswith("SEL_Ramp_")]
    pose_ramp(ramp, RAMP_OPEN_DEGREES)
    shot("front", front)
    shot("rear", rear)
    shot("side", side, int(tall * .62))
    pose_ramp(ramp, -90)
    shot("closed", rear)
    pose_ramp(ramp, RAMP_OPEN_DEGREES)
    moon_mode(site, scene)
    shot("moon-touchdown", camera(site, "touchdown", (-38, 6, 2.5), (0, -3, 5), vfov=50))
    shot("moon-ramp", camera(site, "ramp", (-18, 56, 4.8), (0, 31, 6.2), vfov=52))
    sample_sheet(renders, HERE / "sheet.png")
    pose_ramp(ramp, 0)

    if not opts["no_export"]:
        rep["export_roundtrip_fbx"] = pk.export(site, objects, HERE, STEM, objects[0].name)
        pk.k.write_json(HERE / "mesh-report.json", rep)
    print("BUILD COMPLETE", flush=True)


if __name__ == "__main__":
    main()
