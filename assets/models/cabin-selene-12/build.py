"""Cabin_Selene12: the crew bay and cockpit inside the Selene 12, for the run intro's cabin shots.

Blender coords: X right, -Y toward the cockpit, +Z up, one unit = one stud, origin on the floor
centre. Roblox conversion (-Bx, Bz, By), so the cockpit is Roblox -Z, as in RunIntroConfig.CABIN.
The envelope, bulkhead, benches, seats, window and pilot seat follow that timing-pass stand-in;
the brief lists the one position that moved.

Same idea as the shuttle's hull: the interior is one parametric skin, and the ribs, liner panels,
lockers, consoles and overhead panel are sampled from it, so the cabin reads as the inside of a
hull and not as boxes stacked in Studio. The skin faces inward only, because Roblox culls back
faces, and the preview renders cull them too, so a wrongly wound face shows up as a hole.

    python -B assets/models/poi-kit/run_build.py assets/models/cabin-selene-12/build.py [--quick --geometry-only --no-export]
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

STEM = "Cabin_Selene12"
MAX_TRIANGLES = 12000
MAX_MESHES = 16

# Envelope and layout, from RunIntroConfig.CABIN (Roblox values converted to Blender).
NOSE_Y, TAIL_Y = -13.0, 13.0
BULKHEAD_Y, BULKHEAD_HALF = -4.0, .25         # COCKPIT_Z, WALL_THICKNESS
DOOR_HALF, DOOR_TOP, DOOR_CHAMFER = 2.5, 8.0, 1.2    # DOOR_WIDTH_STUDS; the lintel is 2 below the roof
WINDOW_BOTTOM, WINDOW_TOP, WINDOW_MARGIN = 3.0, 8.0, .55
MULLIONS = (-3.3, 3.3)
BENCH_TOP = 1.4                                # BENCH_SIZE.Y
SEAT_X = 6.1
# CABIN.SEATS order: (Blender side, y). Side +1 is Roblox -X. Every seat faces across the bay.
SEATS = ((1, 5.0), (-1, 5.0), (1, 1.8), (-1, 1.8), (1, 8.2), (-1, 8.2))
PILOT = (2.8, -9.2, 1.6)                       # PILOT_SEAT, Roblox (-2.8, 1.6, -9.2)
COPILOT = (-2.8, -9.2, 1.6)
HATCH_HALF, HATCH_TOP, HATCH_CHAMFER = 2.1, 6.6, 1.0
RECLINE = 5.0

# The cockpit narrows toward the nose, from just ahead of the bulkhead.
TAPER_START, TAPER_WIDTH, TAPER_HEIGHT = -5.0, .19, .04
COCKPIT_STATIONS = (-13.0, -11.4, -9.8, -8.2, -6.6, -5.0)
BAY_RIBS = (-3.0, 0.2, 3.4, 6.6, 9.8, 12.82)   # the seat cells sit between them
COCKPIT_RIBS = (-10.0, -6.8)
RIB_HALF = .18

# Skin index ranges on the half profile (0 at the floor edge, S_TOP on the crown).
S_TOP = 13
WALL_S = (1.6, 5.85)
BIN_S = (6.05, 8.75)
CEIL_S = (8.95, 11.75)


def bay_profile():
    """Half section of the bay: a near-upright wall, a rounded shoulder and a low crown."""
    points = [(7.70, 0.0), (7.84, .7), (7.94, 1.5), (8.0, 2.6), (8.02, 3.7), (8.0, 4.8)]
    for i in range(1, 7):
        a = i / 6 * math.pi / 2
        points.append((3.0 + 5.0 * max(math.cos(a), 0) ** .8, 4.8 + 5.2 * math.sin(a) ** .8))
    return points + [(1.5, 10.1), (0.0, 10.14)]


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def grid_lines(start, end, lines):
    return [start] + [v for v in lines if start + 1e-3 < v < end - 1e-3] + [end]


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


def tube(mesh, points, radius, sides=6):
    """Capped tube along a polyline. Parallel-transported, so it never flips on an axis."""
    pts = [Vector(p) for p in points]
    rows = []
    u = None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if u is None:
            ref = Vector((0, 0, 1)) if abs(t.z) < .9 else Vector((1, 0, 0))
            u = (ref - t * ref.dot(t)).normalized()
        else:
            u = (u - t * u.dot(t)).normalized()
        v = t.cross(u).normalized()
        rows.append([p + radius * (u * math.cos(j * math.tau / sides) + v * math.sin(j * math.tau / sides))
                     for j in range(sides)])
    mesh.loft(rows, cap=True, smooth=True)


def extrude(mesh, frame, profile, a0, a1, axis="x", chamfer=.05):
    """Closed prism of a 2D profile between a0 and a1 along a frame axis, chamfered at both ends."""
    cx = sum(p[0] for p in profile) / len(profile)
    cz = sum(p[1] for p in profile) / len(profile)

    def inset(p, d):
        dx, dz = p[0] - cx, p[1] - cz
        r = math.hypot(dx, dz)
        f = max(r - d, r * .6) / r if r > 1e-9 else 1.0
        return (cx + dx * f, cz + dz * f)

    def place(p, a):
        if axis == "x":
            return (a, p[0], p[1])
        if axis == "y":
            return (p[0], a, p[1])
        return (p[0], p[1], a)

    stations = [(a0, chamfer), (a0 + chamfer, 0), (a1 - chamfer, 0), (a1, chamfer)] if chamfer else [(a0, 0), (a1, 0)]
    frame.loft(mesh, [[place(inset(p, d), a) for p in profile] for a, d in stations])


def seat_frame(position, forward):
    """Local X to the sitter's right, +Y forward, +Z up."""
    f = Vector(forward).normalized()
    u = Vector((0, 0, 1))
    return F(position, rotation=Matrix((f.cross(u), f, u)).transposed())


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


def miter_offsets(path, closed):
    """Outward miter vectors of a counter-clockwise (x, z) path; unit offset along each edge normal."""
    edges = list(zip(path, path[1:] + (path[:1] if closed else [])))
    normals = []
    for a, b in edges:
        ex, ez = b[0] - a[0], b[1] - a[1]
        length = math.hypot(ex, ez)
        normals.append((ez / length, -ex / length))
    result = []
    for i in range(len(path)):
        if closed:
            n0, n1 = normals[i - 1], normals[i]
        else:
            n0 = normals[max(i - 1, 0)]
            n1 = normals[min(i, len(normals) - 1)]
        d = 1 + n0[0] * n1[0] + n0[1] * n1[1]
        result.append(((n0[0] + n1[0]) / d, (n0[1] + n1[1]) / d))
    return result


def offset_polygon(polygon, distance):
    return [(x + mx * distance, z + mz * distance) for (x, z), (mx, mz) in zip(polygon, miter_offsets(polygon, True))]


def sweep(mesh, path, closed, plane_y, facing, section):
    """Frame band along an (x, z) outline on a wall at plane_y. section: (outward offset, depth into the room)."""
    rings = [[(x + mx * off, plane_y + facing * depth, z + mz * off) for off, depth in section]
             for (x, z), (mx, mz) in zip(path, miter_offsets(path, closed))]
    if closed:
        mesh.loft(rings + [rings[0]], cap=False)
    else:
        mesh.loft(rings, cap=True)


def slab(mesh, polygon, y0, y1):
    F().loft(mesh, [[(x, y, z) for x, z in polygon] for y in (y0, y1)])


def door_polygon(half, top, chamfer):
    return [(-half, 0.0), (half, 0.0), (half, top - chamfer), (half - chamfer, top),
            (chamfer - half, top), (-half, top - chamfer)]


def door_path(half, top, chamfer):
    """The door outline without its sill, from the bottom right, counter-clockwise."""
    p = door_polygon(half, top, chamfer)
    return p[1:] + p[:1]


class Interior:
    def __init__(self):
        self.base = np.array(bay_profile())
        self.lines_y = list(COCKPIT_STATIONS)
        self.lines_s = list(range(S_TOP + 1))

    def scale(self, y):
        t = min(max((TAPER_START - y) / (TAPER_START - NOSE_Y), 0.0), 1.0) ** 2
        return 1 - TAPER_WIDTH * t, 1 - TAPER_HEIGHT * t

    def half(self, y):
        sx, sz = self.scale(y)
        return self.base * np.array((sx, sz))

    def floor_x(self, y):
        return float(self.half(y)[0][0])

    def point(self, y, s, side=1, lift=0.0):
        h = self.half(y)
        n = len(h) - 1
        s = min(max(s, 0.0), float(n))
        i = min(int(s), n - 1)
        t = s - i
        p = h[i] * (1 - t) + h[i + 1] * t
        if lift:
            def inward(j):
                if j >= n:
                    return np.array((0.0, -1.0))    # the crown, so both halves meet on x = 0
                a, b = h[max(j - 1, 0)], h[min(j + 1, n)]
                d = b - a
                return np.array((-d[1], d[0])) / max(np.hypot(*d), 1e-6)
            nrm = inward(i) * (1 - t) + inward(i + 1) * t
            p = p + nrm / max(np.hypot(*nrm), 1e-6) * lift
        x = 0.0 if s >= n - 1e-9 else side * p[0]
        return Vector((x, y, p[1]))

    def normal(self, y, s, side=1):
        return (self.point(y, s, side, 1.0) - self.point(y, s, side)).normalized()

    def height_s(self, y, z):
        h = self.half(y)
        for i in range(S_TOP):
            if h[i][1] <= z <= h[i + 1][1]:
                return i + (z - h[i][1]) / (h[i + 1][1] - h[i][1])
        return float(S_TOP)

    def wall_x(self, y, z):
        return self.point(y, self.height_s(y, z)).x

    def s_step(self, y, s, distance):
        h = self.half(y)
        i = min(int(s), len(h) - 2)
        return distance / max(np.hypot(*(h[i + 1] - h[i])), 1e-3)

    def patch(self, mesh, ys, ss, side, lift=0.0):
        """Grid on the skin, wound to face into the cabin. `lift` is a number or f(i, j)."""
        cols = len(ss)
        height = lift if callable(lift) else (lambda i, j: lift)
        verts = [self.point(y, s, side, height(i, j)) for i, y in enumerate(ys) for j, s in enumerate(ss)]
        faces = []
        for i in range(len(ys) - 1):
            for j in range(cols - 1):
                a, b, c, d = i * cols + j, (i + 1) * cols + j, (i + 1) * cols + j + 1, i * cols + j + 1
                faces.append((d, c, b, a) if side > 0 else (a, b, c, d))
        mesh.add(verts, faces)

    def plate(self, mesh, y0, y1, s0, s1, side, height=.05, edge=.07, open_top=False):
        """Raised panel following the skin, with a chamfered edge. height may be f(s)."""
        rise = height if callable(height) else (lambda s: height)
        es = self.s_step(.5 * (y0 + y1), .5 * (s0 + s1), edge)
        ys = [y0] + grid_lines(y0 + edge, y1 - edge, self.lines_y) + [y1]
        ss = [s0] + (grid_lines(s0 + es, s1, self.lines_s) if open_top else grid_lines(s0 + es, s1 - es, self.lines_s) + [s1])
        last_i, last_j = len(ys) - 1, len(ss) - 1
        border = (lambda i, j: i in (0, last_i) or j == 0) if open_top else \
            (lambda i, j: i in (0, last_i) or j in (0, last_j))
        self.patch(mesh, ys, ss, side, lambda i, j: .01 if border(i, j) else rise(ss[j]))

    def frame_at(self, y, s, side, lift=0.0):
        """Frame on a lifted skin: +Z into the cabin, +Y up the skin, +X along the cabin."""
        rise = lift if callable(lift) else (lambda s_: lift)
        p = self.point(y, s, side, rise(s))
        ts = self.point(y, s + .05, side, rise(s + .05)) - self.point(y, s - .05, side, rise(s - .05))
        ty = self.point(y + .05, s, side, rise(s)) - self.point(y - .05, s, side, rise(s))
        n = ty.cross(ts).normalized()
        if n.dot(self.normal(y, s, side)) < 0:
            n = -n
        up = (ts - n * ts.dot(n)).normalized()
        return F(p, rotation=Matrix((up.cross(n), up, n)).transposed())

    def ring(self, y, floor_xs):
        """Closed counter-clockwise (x, z) section at y, with extra points along the floor."""
        h = self.half(y)
        right = [(float(p[0]), float(p[1])) for p in h[:-1]] + [(0.0, float(h[-1][1]))]
        left = [(-float(p[0]), float(p[1])) for p in h[-2::-1]]
        return right + left + [(x, 0.0) for x in floor_xs]


def fascia(mesh, y, ring, opening, centre, facing):
    """A wall across the cabin at y, from the hull section in to an opening, facing +/-Y."""
    inner = [ray_to_polygon(centre, (p[0] - centre[0], p[1] - centre[1]), opening) for p in ring]
    for i in range(len(ring)):
        quad = [ring[i], ring[(i + 1) % len(ring)], inner[(i + 1) % len(ring)], inner[i]]
        clean = []
        for p in quad:
            if not clean or math.dist(p, clean[-1]) > 1e-5:
                clean.append(p)
        if len(clean) > 2 and math.dist(clean[0], clean[-1]) < 1e-5:
            clean.pop()
        if len(clean) < 3:
            continue
        area = .5 * abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(clean, clean[1:] + clean[:1])))
        if area < 1e-4:
            continue
        oriented(mesh, [(x, y, z) for x, z in clean], (0, facing, 0))


def rib_lift(s, deep):
    if not deep:
        return .26
    return .26 + .46 * min(smooth((s - 5.35) / .45), smooth((9.35 - s) / .45))


# --------------------------------------------------------------------------
# Hull, frames and liner
# --------------------------------------------------------------------------
def build_skin(site, hull):
    skin = shell(site, "Skin_Charcoal", "Charcoal")
    ys = list(COCKPIT_STATIONS) + [TAIL_Y]
    for side in (1, -1):
        hull.patch(skin, ys, hull.lines_s, side)
    deck = shell(site, "Deck_Charcoal", "Charcoal")
    for y0, y1 in zip(ys, ys[1:]):
        a, b = hull.floor_x(y0), hull.floor_x(y1)
        for u0, u1 in ((-1, 0), (0, 1)):
            oriented(deck, [(u0 * a, y0, 0), (u1 * a, y0, 0), (u1 * b, y1, 0), (u0 * b, y1, 0)], (0, 0, 1))


def build_ribs(site, hull):
    ribs = shell(site, "Ribs_Charcoal", "Charcoal")
    for y in BAY_RIBS + COCKPIT_RIBS:
        deep = y > BULKHEAD_Y      # the bay's frames deepen where the lockers hang between them
        # The wall below the shoulder is nearly straight, so the frames skip its inner lines.
        ss = sorted((set(hull.lines_s) - {1, 3, 4}) | ({5.35, 5.8, 8.9, 9.35} if deep else set()))
        ys = [y - RIB_HALF, y - RIB_HALF + .06, y + RIB_HALF - .06, y + RIB_HALF]
        for side in (1, -1):
            hull.patch(ribs, ys, ss, side, lambda i, j: .01 if i in (0, 3) else rib_lift(ss[j], deep))


def bay_spans():
    edges = [BULKHEAD_Y + BULKHEAD_HALF] + list(BAY_RIBS)
    for a, b in zip(edges, edges[1:]):
        yield a + (RIB_HALF + .07 if a in BAY_RIBS else 0), b - RIB_HALF - .07


def cockpit_spans():
    edges = [NOSE_Y + .02] + sorted(COCKPIT_RIBS) + [BULKHEAD_Y - BULKHEAD_HALF]
    for a, b in zip(edges, edges[1:]):
        yield a + (RIB_HALF + .07 if a in COCKPIT_RIBS else 0), b - (RIB_HALF + .07 if b in COCKPIT_RIBS else 0)


def build_liner(site, hull):
    bone = shell(site, "Liner_Bone", "Bone")
    lockers = shell(site, "Lockers_Sand", "Sand")
    strip = shell(site, "LockerLights_Cyan", "Cyan")
    latches = site.mesh("LockerLatches_Orange", "Orange")
    for lo, hi in bay_spans():
        for side in (1, -1):
            hull.plate(bone, lo, hi, *WALL_S, side, .05, .06)
            if hi - lo > 1.5:
                # Overhead lockers between the frames, with a reading light along their lip.
                hull.plate(lockers, lo, hi, *BIN_S, side, .62, .06)
                hull.patch(strip, [lo + .2, hi - .2], [6.2, 6.36], side, .635)
                f = hull.frame_at(.5 * (lo + hi), 6.75, side, .62)
                f.box(latches, (0, 0, .03), (.62, .16, .08), 0)
            else:
                hull.plate(bone, lo, hi, *BIN_S, side, .05, .06)
            hull.plate(bone, lo, hi, *CEIL_S, side, .05, .06)
    for lo, hi in cockpit_spans():
        for side in (1, -1):
            hull.plate(bone, lo, hi, 3.95, 5.85, side, .05, .06)
            hull.plate(bone, lo, hi, 6.0, 8.8, side, .05, .06)
            hull.plate(bone, lo, hi, 8.95, 10.3, side, .05, .06)


def build_ceiling(site, hull):
    """A spine down the bay's crown with three light panels, and two grab rails."""
    spine = site.mesh("Spine_Sand", "Sand")
    extrude(spine, F(), [(-1.72, 10.16), (-1.56, 9.86), (1.56, 9.86), (1.72, 10.16)],
            BULKHEAD_Y + BULKHEAD_HALF + .02, 12.62, "y", .06)
    bezels = site.mesh("LightBezels_Charcoal", "Charcoal")
    lights = site.mesh("CeilingLights_Cyan", "Cyan")
    for y in (1.8, 5.0, 8.2):
        bezels.box((0, y, 9.83), (2.5, 1.8, .07), .025)
        lights.box((0, y, 9.795), (2.1, 1.4, .04), 0)
    rails = site.mesh("Rails_Steel", "Steel", smooth_radial=True)
    for sx in (-1, 1):
        x = sx * 2.4
        roof = hull.point(5, hull.height_s(5, 10.04)).z
        tube(rails, [(x, -3.3, 9.45), (x, 12.4, 9.45)], .055, 6)
        for y in BAY_RIBS[:-1]:
            tube(rails, [(x, y, 9.45), (x, y, roof + .05)], .04, 5)


# --------------------------------------------------------------------------
# Crew bay
# --------------------------------------------------------------------------
CUSHION = [(-.78, -.3), (.3, -.3), (.44, -.2), (.44, -.05), (.32, .02), (-.78, 0)]
BACK_PAD = [(-1.22, -1.06), (1.22, -1.06), (1.22, -.6), (1.02, -.72), (-1.02, -.72), (-1.22, -.6)]
HEAD_PAD = [(-.72, -1.02), (.72, -1.02), (.72, -.66), (.5, -.76), (-.5, -.76), (-.72, -.66)]
HARNESS = ((.8, -.62, 3.36), (.8, .12, 2.88), (.7, .68, 2.1), (.44, .82, 1.24))


def seat_shell(mesh, frame, rows, wing):
    """Moulded seat shell: a U-section that wraps the pads' sides and bows out behind them.
    rows: (z, half width, rear y). The pads' back face is at y = -1."""
    def section(w, rear):
        return [(-w, wing), (.1 - w, wing), (.1 - w, -1.0), (w - .1, -1.0), (w - .1, wing), (w, wing),
                (w, rear + .14), (.55 * w, rear), (-.55 * w, rear), (-w, rear + .14)]
    frame.loft(mesh, [[(x, y, z) for x, y in section(w, rear)] for z, w, rear in rows])


def build_crew_seat(site, side, y):
    f = seat_frame((side * SEAT_X, y, BENCH_TOP), (-side, 0, 0))
    back = f.tilted((1, 0, 0), RECLINE)
    pads = site.mesh("SeatPads_Sage", "Sage")
    extrude(pads, f, CUSHION, -1.28, 1.28, "x", .07)
    extrude(pads, back, BACK_PAD, .08, 2.52, "z", .07)
    extrude(pads, back, HEAD_PAD, 2.64, 3.72, "z", .06)
    shells = site.mesh("SeatShells_Charcoal", "Charcoal")
    seat_shell(shells, back, ((-.3, 1.34, -1.28), (2.56, 1.34, -1.3), (2.78, .84, -1.26), (3.86, .84, -1.24)), -.66)
    back.cylinder(shells, (0, -1.02, 3.62), .13, 1.78, (1, 0, 0), 8, 0)
    for z in (.9, 1.7):
        back.box(shells, (0, -.715, z), (2.0, .03, .06), 0)
    # Over-the-shoulder harness, lowered: two bars from a hub behind the headrest to a chest yoke.
    bars = site.mesh("Harness_Steel", "Steel", smooth_radial=True)
    for sx in (-1, 1):
        tube(bars, [back.p(sx * .8, -1.02, 3.62)] + [f.p(sx * a, b, c) for a, b, c in HARNESS], .055, 6)
    yoke = site.mesh("HarnessPads_Orange", "Orange")
    extrude(yoke, f, [(.72, 1.06), (.92, 1.06), (.94, 1.38), (.74, 1.4)], -.58, .58, "x", .04)


def build_bench(site, side):
    """Cantilevered from the wall on struts, so the floor runs under it."""
    f = seat_frame((side * SEAT_X, 5.0, 0.0), (-side, 0, 0))
    tray = site.mesh("BenchTray_Charcoal", "Charcoal")
    extrude(tray, f, [(-1.86, 1.1), (-1.86, .98), (.22, .9), (.44, .98), (.44, 1.1)], -6.0, 6.0, "x", .05)
    for lx in (-5.94, 5.94):
        extrude(tray, f, [(-1.86, .2), (-1.86, 1.0), (.34, .93)], lx - .06, lx + .06, "x", 0)
    struts = site.mesh("BenchStruts_Steel", "Steel", smooth_radial=True)
    for wy in (0.2, 3.4, 6.6, 9.8):
        lx = side * (wy - 5.0)
        tube(struts, [f.p(lx, -1.82, .26), f.p(lx, .18, .91)], .065, 6)
        f.box(tray, (lx, -1.82, .26), (.32, .12, .42), 0)
    # An oxygen bottle strapped in each aft end cell.
    bottle = site.mesh("Bottles_Steel", "Steel", smooth_radial=True)
    straps = site.mesh("BottleStraps_Orange", "Orange", smooth_radial=True)
    c = Vector((side * 7.32, 10.45, 1.1))
    bottle.cylinder(c + Vector((0, 0, 1.05)), .32, 2.1, (0, 0, 1), 12, 0, smooth=True)
    bottle.dome(c + Vector((0, 0, 2.1)), .32, .22, (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))), 12, 3)
    bottle.cylinder(c + Vector((0, 0, 2.42)), .1, .2, (0, 0, 1), 6, 0)
    for z in (.55, 1.65):
        straps.cylinder(c + Vector((0, 0, z)), .335, .14, (0, 0, 1), 12, 0)


# --------------------------------------------------------------------------
# Bulkhead, aft wall, floor
# --------------------------------------------------------------------------
FRAME_SECTION = ((-.03, -.06), (.48, -.06), (.48, .08), (.41, .15), (.06, .15), (-.03, .08))


def build_bulkhead(site, hull):
    sage = shell(site, "Bulkhead_Sage", "Sage")
    door = door_polygon(DOOR_HALF, DOOR_TOP, DOOR_CHAMFER)
    y0, y1 = BULKHEAD_Y - BULKHEAD_HALF, BULKHEAD_Y + BULKHEAD_HALF
    floor_xs = (-5.0, -DOOR_HALF, 0.0, DOOR_HALF, 5.0)
    for facing, y in ((-1, y0), (1, y1)):
        fascia(sage, y, hull.ring(y, floor_xs), door, (0.0, 4.0), facing)
    for a, b in zip(door[1:], door[2:] + door[:1]):
        mx, mz = .5 * (a[0] + b[0]), .5 * (a[1] + b[1])
        oriented(sage, [(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], (-mx, 0, 4.0 - mz))
    trim = site.mesh("DoorFrames_Charcoal", "Charcoal")
    path = door_path(DOOR_HALF, DOOR_TOP, DOOR_CHAMFER)
    for facing, y in ((-1, y0), (1, y1)):
        sweep(trim, path, False, y, facing, FRAME_SECTION)
    cyan = site.mesh("DoorLights_Cyan", "Cyan")
    cyan.box((0, y1 + .05, DOOR_TOP + .72), (2.6, .06, .12), 0)
    cyan.box((0, y0 - .05, DOOR_TOP + .72), (2.6, .06, .12), 0)
    sill = site.mesh("Sills_Yellow", "Yellow")
    sill.box((0, BULKHEAD_Y, .025), (2 * DOOR_HALF, 2 * BULKHEAD_HALF + .3, .05), 0)
    rails = site.meshes[f"{site.prefix}_Rails_Steel"]
    for sx in (-1, 1):
        x = sx * (DOOR_HALF + .85)
        tube(rails, [(x, y1 + .02, 2.3), (x, y1 + .24, 2.5), (x, y1 + .24, 5.4), (x, y1 + .02, 5.6)], .05, 6)


def build_aft_wall(site, hull):
    sage = shell(site, "AftWall_Sage", "Sage")
    hatch = door_polygon(HATCH_HALF, HATCH_TOP, HATCH_CHAMFER)
    y = TAIL_Y - .02
    fascia(sage, y, hull.ring(y, (-5.0, -HATCH_HALF, 0.0, HATCH_HALF, 5.0)), hatch, (0.0, 3.3), -1)
    door = site.mesh("Hatch_Sand", "Sand")
    slab(door, offset_polygon(hatch, -.02), y + .01, y + .16)
    trim = site.meshes[f"{site.prefix}_DoorFrames_Charcoal"]
    sweep(trim, door_path(HATCH_HALF, HATCH_TOP, HATCH_CHAMFER), False, y, -1, FRAME_SECTION)
    # Porthole, handle and status light on the hatch to the hold.
    trim.cylinder((0, y - .02, 4.7), .56, .12, (0, 1, 0), 16, .02)
    dark = site.mesh("Porthole_Recess", "Recess")
    dark.cylinder((0, y - .07, 4.7), .4, .04, (0, 1, 0), 16, 0)
    handles = site.mesh("Handles_Orange", "Orange")
    handles.box((1.35, y - .12, 3.0), (.16, .12, 1.0), .03)
    for z in (2.55, 3.45):
        handles.box((1.35, y - .05, z), (.12, .1, .12), 0)
    cyan = site.meshes[f"{site.prefix}_DoorLights_Cyan"]
    cyan.box((0, y - .05, HATCH_TOP + .78), (2.4, .06, .12), 0)
    sill = site.meshes[f"{site.prefix}_Sills_Yellow"]
    sill.box((0, y - .24, .025), (2 * HATCH_HALF, .5, .05), 0)
    # Flush suit lockers either side of the hatch.
    lockers = site.mesh("SuitLockers_Bone", "Bone")
    for sx in (-1, 1):
        for x0, x1 in ((3.0, 4.48), (4.58, 6.06)):
            outline = k.chamfer_outline(min(sx * x0, sx * x1), max(sx * x0, sx * x1), 1.3, 6.5, .12)
            slab(lockers, outline, y - .09, y + .005)
            handles.box((sx * (x0 + .2), y - .14, 3.9), (.1, .1, .7), 0)


def build_deck(site, hull):
    plates = site.mesh("DeckPlates_Steel", "Steel")
    for lo, hi in bay_spans():
        if hi - lo > 1.5:
            F().prism_z(plates, k.chamfer_outline(-3.3, 3.3, lo + .05, hi - .05, .12), .004, .05)
    F().prism_z(plates, k.chamfer_outline(-1.3, 1.3, -7.7, -4.45, .12), .004, .05)
    lines = site.mesh("DeckLines_Yellow", "Yellow")
    for sx in (-1, 1):
        lines.box((sx * 3.5, 4.45, .02), (.12, 16.3, .04), 0)


# --------------------------------------------------------------------------
# Cockpit
# --------------------------------------------------------------------------
CONSOLE_PROFILE = [(-12.96, 0.0), (-12.1, 0.0), (-12.1, 1.5), (-11.25, 2.0), (-11.15, 2.2), (-11.2, 2.35),
                   (-12.1, 2.78), (-12.2, 2.97), (-12.96, 2.97)]


def window_outline(hull):
    y = NOSE_Y
    right = [(hull.wall_x(y, z) - WINDOW_MARGIN, z) for z in (3.0, 3.8, 4.6, 5.4, 6.2, 7.0, 7.6)]
    xt = hull.wall_x(y, WINDOW_TOP) - WINDOW_MARGIN - .45
    return right + [(xt, WINDOW_TOP), (-xt, WINDOW_TOP)] + [(-x, z) for x, z in reversed(right)]


def build_nose(site, hull):
    window = window_outline(hull)
    y = NOSE_Y + .02
    wall = shell(site, "NoseWall_Bone", "Bone")
    fascia(wall, y, hull.ring(y, (-4.0, -2.0, 0.0, 2.0, 4.0)), window, (0.0, 5.5), 1)
    trim = site.mesh("WindowFrame_Charcoal", "Charcoal")
    sweep(trim, window, True, y, 1, ((-.04, -.14), (.5, -.14), (.5, .08), (.42, .16), (.08, .16), (-.04, .06)))
    for x in MULLIONS:
        trim.box((x, NOSE_Y - .02, .5 * (WINDOW_BOTTOM + WINDOW_TOP)), (.22, .2, 5.3), .03)
    glass = shell(site, "WindowGlass_Glass", "Glass")
    oriented(glass, [(x, NOSE_Y - .1, z) for x, z in window], (0, 1, 0))


def screen(site, frame, x, y, width, height):
    """Dark glass display with one lit readout band, on a frame's local XY plane."""
    glass = site.mesh("Screens_Solar", "Solar")
    lit = site.mesh("Readouts_Cyan", "Cyan")
    frame.box(glass, (x, y, .015), (width, height, .04), 0)
    frame.box(lit, (x, y - height * .24, .037), (width * .78, height * .2, .008), 0)


def build_console(site, hull):
    body = site.mesh("Console_Charcoal", "Charcoal")
    extrude(body, F(), CONSOLE_PROFILE, -6.0, 6.0, "x", .06)
    cap = site.mesh("Glareshield_Sage", "Sage")
    extrude(cap, F(), [(-12.96, 2.95), (-12.18, 2.95), (-12.26, 3.04), (-12.96, 3.04)], -5.9, 5.9, "x", .03)
    # Instrument face: tilted up toward the crew.
    a, b = Vector((0, -11.2, 2.35)), Vector((0, -12.1, 2.78))
    down = (a - b).normalized()
    out = Vector((1, 0, 0)).cross(down)
    face = F((a + b) * .5, rotation=Matrix((Vector((1, 0, 0)), down, out)).transposed())
    keys = site.mesh("Keys_Orange", "Orange")
    toggles = site.mesh("Toggles_Yellow", "Yellow")
    for cx, w in ((-3.75, 1.5), (-1.95, 1.5), (0.0, .9), (1.95, 1.5), (3.75, 1.5)):
        screen(site, face, cx, -.06, w, .56)
    for station in (-1, 1):
        for i in range(5):
            x = station * (1.55 + i * .55)
            face.box(keys, (x, .36, .03), (.2, .1, .07), 0)
    for i in range(4):
        face.box(toggles, (-.45 + i * .3, .34, .04), (.1, .1, .1), 0)
    # Centre pedestal with the throttles.
    ped = site.meshes[f"{site.prefix}_Console_Charcoal"]
    F().loft(ped, [[(x, y, z) for x, z in k.chamfer_outline(-.62, .62, 0.0, h, .14)] for y, h in ((-11.12, 1.98), (-8.0, 1.32))])
    steel = site.mesh("Levers_Steel", "Steel", smooth_radial=True)
    for x in (-.24, .24):
        tube(steel, [(x, -9.7, 1.6), (x, -10.05, 2.3)], .05, 6)
        keys.box((x, -10.08, 2.38), (.24, .3, .2), .04)
    screen(site, F((0, -8.9, 1.51), rotation=pk.rot_axis((1, 0, 0), -11.9)), 0, 0, .8, .5)


def build_cockpit_walls(site, hull):
    """Side consoles and the overhead panel, both sampled from the skin."""
    side_lift = lambda s: .75 - .45 * smooth((s - 1.5) / 2.25)    # a desk that slopes back to the wall
    consoles = shell(site, "SideConsoles_Charcoal", "Charcoal")
    overhead = shell(site, "Overhead_Charcoal", "Charcoal")
    keys = site.meshes[f"{site.prefix}_Keys_Orange"]
    toggles = site.meshes[f"{site.prefix}_Toggles_Yellow"]
    for side in (1, -1):
        hull.plate(consoles, -11.0, -5.0, 1.5, 3.75, side, side_lift, .08)
        for y in (-9.9, -8.1, -6.3):
            f = hull.frame_at(y, 2.9, side, side_lift)
            screen(site, f, 0, 0, 1.15, .5)
            for i in range(2):
                f.box(keys, (-.2 + i * .4, -.42, .03), (.16, .1, .07), 0)
        hull.plate(overhead, -12.4, -4.8, 10.45, S_TOP, side, .28, .07, open_top=True)
        for i, y in enumerate((-10.8, -10.0, -9.2, -8.4, -7.6)):
            for s in (11.3, 12.3):
                f = hull.frame_at(y, s, side, .28)
                f.box(toggles if (i + int(s)) % 3 == 0 else keys, (0, 0, .045), (.16, .26, .09), 0)
        screen(site, hull.frame_at(-12.0, 11.6, side, .28), 0, 0, .9, .5)
        cyan = site.meshes[f"{site.prefix}_Readouts_Cyan"]
        hull.frame_at(-5.6, 11.6, side, .28).box(cyan, (0, 0, .02), (.9, .12, .04), 0)


def build_pilot_seat(site, position):
    f = seat_frame(position, (0, -1, 0))
    back = f.tilted((1, 0, 0), RECLINE + 3)
    base = site.mesh("PilotBases_Charcoal", "Charcoal")
    z0 = -position[2]
    f.loft(base, [[(x, y, z) for x, y in k.chamfer_outline(-w, w, -d, d, .25)]
                  for z, w, d in ((z0, .8, .95), (z0 + .12, .72, .87))])
    steel = site.mesh("PilotColumns_Steel", "Steel", smooth_radial=True)
    f.cylinder(steel, (0, 0, z0 + .62), .2, 1.0, (0, 0, 1), 10, 0)
    f.cylinder(base, (0, 0, z0 + .3), .3, .36, (0, 0, 1), 10, 0)
    extrude(base, f, [(-.9, -.52), (.8, -.52), (.95, -.4), (.95, -.3), (-.9, -.3)], -1.08, 1.08, "x", .05)
    pads = site.meshes[f"{site.prefix}_SeatPads_Sage"]
    extrude(pads, f, [(-.78, -.32), (.78, -.32), (.95, -.2), (.95, -.05), (.82, .02), (-.78, 0)], -1.0, 1.0, "x", .07)
    extrude(pads, back, [(-1.0, -1.02), (1.0, -1.02), (1.0, -.56), (.8, -.7), (-.8, -.7), (-1.0, -.56)], .1, 2.6, "z", .07)
    extrude(pads, back, [(-.62, -1.0), (.62, -1.0), (.62, -.68), (.45, -.76), (-.45, -.76), (-.62, -.68)], 2.72, 3.66, "z", .06)
    shells = site.meshes[f"{site.prefix}_SeatShells_Charcoal"]
    sand = site.mesh("PilotShells_Sand", "Sand")
    seat_shell(sand, back, ((-.32, 1.1, -1.22), (1.0, 1.14, -1.24), (2.3, 1.16, -1.28), (2.55, 1.0, -1.26),
                            (2.75, .7, -1.22), (3.78, .66, -1.2)), -.62)
    back.box(shells, (0, -1.27, 1.5), (.24, .06, 3.3), 0)
    for z in (.9, 1.7):
        back.box(shells, (0, -.705, z), (1.6, .03, .06), 0)
    # Armrests clear of the sitter's elbows, on struts from the seat pan.
    for sx in (-1, 1):
        tube(steel, [f.p(sx * 1.12, -.55, -.35), f.p(sx * 1.38, -.45, .7)], .06, 6)
        extrude(shells, f, [(sx * 1.24, .66), (sx * 1.52, .66), (sx * 1.52, .82), (sx * 1.24, .82)], -.72, .62, "y", .04)
        extrude(pads, f, [(sx * 1.26, .82), (sx * 1.5, .82), (sx * 1.48, .92), (sx * 1.28, .92)], -.68, .58, "y", .04)
    straps = site.meshes[f"{site.prefix}_HarnessPads_Orange"]
    for sx in (-1, 1):
        back.box(straps, (sx * .42, -.69, 1.7), (.22, .05, 1.7), 0)
    back.box(straps, (0, -.69, .95), (.36, .07, .36), .03)


# --------------------------------------------------------------------------
# Assembly
# --------------------------------------------------------------------------
def build(site):
    hull = Interior()
    build_skin(site, hull)
    build_ribs(site, hull)
    build_liner(site, hull)
    build_ceiling(site, hull)
    for side in (1, -1):
        build_bench(site, side)
    for side, y in SEATS:
        build_crew_seat(site, side, y)
    build_bulkhead(site, hull)
    build_aft_wall(site, hull)
    build_deck(site, hull)
    build_nose(site, hull)
    build_console(site, hull)
    build_cockpit_walls(site, hull)
    build_pilot_seat(site, PILOT)
    build_pilot_seat(site, COPILOT)
    return hull


def part_group(name):
    """The window glass stays its own mesh. Nothing else moves, so it merges by colour."""
    return "Window" if "WindowGlass" in name else "Cabin"


def merge_parts(objects):
    groups = {}
    for obj in objects:
        colour = obj.data.materials[0].name.split("_", 1)[1]
        groups.setdefault(f"CAB_{part_group(obj.name)}_{colour}", []).append(obj)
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


def to_roblox(p):
    return [round(-p[0], 4), round(p[2], 4), round(p[1], 4)]


def marker(name, position, facing=None):
    entry = {"name": name, "position": [round(v, 4) for v in position], "roblox": {"position": to_roblox(position)}}
    if facing is not None:
        entry["facing"] = list(facing)
        entry["roblox"]["facing"] = to_roblox(facing)
    return entry


LIGHTS = (("BayLight", (0, 5.0, 9.4)), ("BayLightFore", (0, 1.8, 9.4)), ("BayLightAft", (0, 8.2, 9.4)),
          ("CockpitLight", (0, -8.5, 8.8)), ("ConsoleLight", (0, -10.9, 3.4)), ("HatchLight", (0, 12.3, 7.4)))


def markers():
    """Attachment points for the installer: seat tops (the root goes SEATED_ROOT_HEIGHT above), lights, window."""
    seats = [marker(f"Seat_{i}", (side * SEAT_X, y, BENCH_TOP), (-side, 0, 0)) for i, (side, y) in enumerate(SEATS, 1)]
    seats += [marker("PilotSeat", PILOT, (0, -1, 0)), marker("CopilotSeat", COPILOT, (0, -1, 0))]
    return {"schema": "cabin-markers-1", "axis_convention": "Right +X; cockpit -Y; up +Z. One Blender unit = one stud.",
            "roblox_conversion": "(-Bx, Bz, By)", "seats": seats,
            "lights": [marker(name, p) for name, p in LIGHTS],
            "window": marker("Window", (0, NOSE_Y - .1, .5 * (WINDOW_BOTTOM + WINDOW_TOP)), (0, -1, 0))}


def check_winding(objects):
    """Every skin face must face into the cabin, or Roblox culls it."""
    obj = next(o for o in objects if o.name.endswith("_Skin_Charcoal"))
    wrong = 0
    for poly in obj.data.polygons:
        c = poly.center
        if poly.normal.dot(Vector((0, c.y, 5.0)) - c) <= 0:
            wrong += 1
    return wrong


# --------------------------------------------------------------------------
# Preview renders
# --------------------------------------------------------------------------
def camera(site, name, location, target, vfov=None, lens=None):
    data = bpy.data.cameras.new(site.prefix + "_Cam_" + name)
    obj = bpy.data.objects.new(data.name, data)
    site.preview.objects.link(obj)
    obj.location = Vector(location)
    k.aim(obj, Vector(target))
    data.clip_start = .05
    data.clip_end = 6000
    if vfov:
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(vfov)
    else:
        data.lens = lens
    return obj


def seated_dummy(site, frame, material, visor):
    """Preview-only astronaut, seated with its root SEATED_ROOT_HEIGHT above the seat top."""
    m = k.Mesh(site.prefix + "_Preview_Crew", material, site.preview)
    frame.box(m, (0, .05, .38), (1.5, 1.0, .75), .18, segments=2)
    frame.box(m, (0, -.02, 1.45), (1.6, .95, 1.5), .22, segments=2)
    frame.box(m, (0, -.66, 1.5), (1.15, .4, 1.25), .12)
    frame.cylinder(m, (0, 0, 2.3), .34, .3, (0, 0, 1), 10, 0)
    frame.dome(m, (0, 0, 2.38), .62, 1.0, (0, 0, 1), 14, 5)
    floor = -frame.origin.z
    for sx in (-.42, .42):
        tube(m, [frame.p(sx, .1, .35), frame.p(sx * 1.05, 1.45, .42)], .34, 8)
        tube(m, [frame.p(sx * 1.05, 1.45, .42), frame.p(sx * 1.05, 1.62, floor + .2)], .3, 8)
        frame.box(m, (sx * 1.05, 1.78, floor + .15), (.5, .8, .3), .08)
    for sx in (-1, 1):
        tube(m, [frame.p(sx * .98, -.05, 2.0), frame.p(sx * 1.05, .15, 1.0), frame.p(sx * .72, .95, .62)], .24, 8)
    m.finish()
    v = k.Mesh(site.prefix + "_Preview_Visor", visor, site.preview)
    frame.box(v, (0, .5, 2.95), (.86, .2, .46), .08)
    v.finish()


def single_sided(material):
    """Roblox culls back faces; so do the previews, so a flipped face shows as a hole."""
    nt = material.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    shader = out.inputs["Surface"].links[0].from_node
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
    nt.links.new(shader.outputs[0], mix.inputs[1])
    nt.links.new(clear.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])


def preview_moon(site):
    """The game's Moon backdrop (RunIntroConfig.CABIN.MOON), for the cockpit shot only. Not exported."""
    mat = bpy.data.materials.new("PreviewMoon")
    mat.use_nodes = True
    bs = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (0, 0, 0, 1)
    bs.inputs["Emission Color"].default_value = (*[k.srgb_linear(v / 255) for v in (118, 116, 124)], 1)
    bs.inputs["Emission Strength"].default_value = 1.0
    data = bpy.data.meshes.new(site.prefix + "_Preview_Moon")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1000)
    bm.to_mesh(data)
    bm.free()
    data.materials.append(mat)
    obj = bpy.data.objects.new(data.name, data)
    obj.location = (-500, -2600, -700)
    site.preview.objects.link(obj)
    return obj


def add_point(site, name, location, energy, colour, radius=.3):
    light = bpy.data.lights.new(site.prefix + "_" + name, "POINT")
    light.energy = energy
    light.color = colour
    light.shadow_soft_size = radius
    obj = bpy.data.objects.new(light.name, light)
    site.preview.objects.link(obj)
    obj.location = location
    return obj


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


def render(scene, cam, path, width, height):
    scene.camera = cam
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def cutaway(site, objects, point, normal):
    """Copies of the model with everything above a tilted plane removed, for the overview."""
    copies = []
    for obj in objects:
        dup = obj.copy()
        dup.data = obj.data.copy()
        site.preview.objects.link(dup)
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                               plane_co=point, plane_no=normal, clear_outer=True)
        bm.to_mesh(dup.data)
        bm.free()
        obj.hide_render = True
        copies.append(dup)
    return copies


def contact_sheet(paths, out):
    width, height = 960, 540
    sheet = np.full((2 * height, 2 * width, 3), 24, np.uint8)
    for index, path in enumerate(paths):
        row, column = divmod(index, 2)
        image = k.load_image(path)[:, :, :3]
        sheet[row * height:(row + 1) * height, column * width:(column + 1) * width] = k.resize(image, width, height)
    k.save_png(out, sheet)


def render_previews(site, objects, quick):
    pk.setup_render(site, 800, 24 if quick else 160, ground=False)
    scene = bpy.context.scene
    bg = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (.004, .004, .005, 1)
    bg.inputs["Strength"].default_value = 1.0
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.transparent_max_bounces = 24
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    if not quick:
        use_gpu(scene)
    for material in site.materials.values():
        bs = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        if material["RobloxMaterial"] == "Neon":
            bs.inputs["Emission Strength"].default_value = 1.6
        if material.name == "Glass_Glass":    # the cockpit window
            bs.inputs["Roughness"].default_value = .08
            bs.inputs["Specular IOR Level"].default_value = 0
            bs.inputs["Alpha"].default_value = .2
        single_sided(material)

    suit = k.material("PreviewSuit", "#E2E0DA", "SmoothPlastic")
    visor = k.material("PreviewVisor", "#1C2630", "SmoothPlastic")
    for side, y in SEATS[:4]:
        seated_dummy(site, seat_frame((side * SEAT_X, y, BENCH_TOP), (-side, 0, 0)), suit, visor)
    seated_dummy(site, seat_frame(PILOT, (0, -1, 0)), suit, visor)
    moon = preview_moon(site)

    cool, warm, glow = (.86, .91, 1.0), (1.0, .8, .62), (.6, .92, 1.0)
    for name, position in LIGHTS:
        energy, colour = {"BayLight": (420, cool), "BayLightFore": (300, cool), "BayLightAft": (300, cool),
                          "CockpitLight": (520, warm), "ConsoleLight": (50, glow), "HatchLight": (70, glow)}[name]
        add_point(site, name, position, energy, colour).visible_camera = False

    scale = .5 if quick else 1.0
    wide, tall = int(1280 * scale), int(720 * scale)
    out = HERE
    paths = []

    def shot(name, cam, width=wide):
        path = out / f"render-{name}.png"
        render(scene, cam, path, width, tall)
        paths.append(path)

    # The two in-game shots, from their start keys in RunIntroConfig.SHOTS (Roblox FieldOfView is vertical).
    crew = camera(site, "CabinCrew", (0, -3.4, 7.2), (0, 12, 3), vfov=70)
    shot("cabin-crew", crew)
    shot("cockpit", camera(site, "Cockpit", (-.6, -4.8, 5.5), (2.2, -16, 4.3), vfov=62))
    shot("cabin-crew-phone", crew, int(tall * 844 / 390))    # the 844 x 390 phone from the spec's acceptance checks
    paths.pop()
    moon.hide_render = True
    shot("bay-reverse", camera(site, "Reverse", (0, 12.2, 6.6), (0, -10, 4.2), vfov=62))
    shot("seat-detail", camera(site, "Seats", (1.2, 4.4, 4.3), (6.4, 8.7, 2.4), vfov=55))
    # Roof and near wall cut away on a tilted plane: low on the camera's side, high on the far side.
    copies = cutaway(site, objects, (0, 0, 6.0), Vector((-.35, 0, 1)).normalized())
    scene.view_settings.exposure = 1.0
    shot("overview-cutaway", camera(site, "Overview", (-15.5, 19, 25), (.4, -.8, 1.0), lens=28))
    scene.view_settings.exposure = 0
    for dup in copies:
        bpy.data.objects.remove(dup)
    for obj in objects:
        obj.hide_render = False
    contact_sheet([paths[0], paths[1], paths[4], paths[3]], HERE / "sheet.png")
    return paths


def main():
    opts = bc.flags()
    bc.reset_scene()
    site = pk.Site("CAB", STEM, [str(p) for p in bc.PALETTES])
    build(site)
    parts = site.build_objects()
    print("SOURCE PARTS", sorted(((o.name, len(o.data.polygons)) for o in parts), key=lambda r: -r[1])[:24], flush=True)
    wrong = check_winding(parts)
    print("SKIN FACES FACING OUT", wrong, flush=True)
    assert wrong == 0, wrong
    objects = merge_parts(parts)
    rep = pk.report(site, objects)
    print("MESH REPORT", {key: rep[key] for key in ("object_count", "triangles", "dimensions", "bounds_min", "bounds_max")}, flush=True)
    print("BY MESH", [(r["name"], r["triangles"]) for r in sorted(rep["objects"], key=lambda r: -r["triangles"])], flush=True)
    assert rep["triangles"] <= MAX_TRIANGLES, rep["triangles"]
    assert rep["object_count"] <= MAX_MESHES, rep["object_count"]
    assert all(r["zero_area_triangles"] == 0 for r in rep["objects"]), [(r["name"], r["zero_area_triangles"]) for r in rep["objects"]]
    assert all(len(o.data.materials) == 1 for o in objects)
    k.write_json(HERE / "mesh-report.json", rep)
    k.write_json(HERE / "markers.json", markers())
    if opts["geometry_only"]:
        return
    render_previews(site, objects, opts["quick"])
    if not opts["no_export"]:
        rep["export_roundtrip_fbx"] = pk.export(site, objects, HERE, STEM, objects[0].name)
        k.write_json(HERE / "mesh-report.json", rep)
    print("BUILD COMPLETE", flush=True)


if __name__ == "__main__":
    main()
