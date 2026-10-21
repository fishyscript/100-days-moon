"""Site kit for the V4 points of interest, the supply cache and the aliens.

Built on `assets/models/shield-generator/gen_kit.py` (imported read-only).
One Blender unit is one stud, Z is up, the front of a site is -Y and the
origin is the PlacementRoot on the ground. Every piece appends geometry to a
named single-material mesh of a `Site`, so one site exports as a few dozen
single-material objects. Build scripts compose pieces; they never edit this
file.
"""
import sys
import math
import json
import hashlib
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
FAMILY = HERE.parent / "shield-generator"
if str(FAMILY) not in sys.path:
    sys.path.insert(0, str(FAMILY))
import gen_kit as k  # noqa: E402

IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))
AXIS_CONVENTION = "Right +X; front -Y; up +Z. One Blender unit = one stud."
SOCKET_FOLDERS = ("Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns",
                  "AstronautSpawns", "OreRegions", "NarrativeProps", "GameplaySockets")
GAMEPLAY_FOLDERS = ("Entrances", "EnemySpawns", "ConsumableSpawns", "AstronautSpawns",
                    "OreRegions", "GameplaySockets")


# --------------------------------------------------------------------------
# Transforms
# --------------------------------------------------------------------------

def rot_z(deg):
    return Matrix.Rotation(math.radians(deg), 3, "Z")


def rot_axis(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, Vector(axis).normalized())


class Frame:
    """A local frame: origin plus a 3x3 rotation (rows are world X/Y/Z axes)."""

    def __init__(self, origin=(0, 0, 0), yaw=0, rotation=None):
        self.origin = Vector(origin)
        self.rotation = rot_z(yaw) if rotation is None else Matrix(rotation)

    def child(self, origin=(0, 0, 0), yaw=0, rotation=None):
        local = Frame(origin, yaw, rotation)
        return Frame(self.p(local.origin), rotation=self.rotation @ local.rotation)

    def p(self, x, y=None, z=None):
        v = Vector(x) if y is None else Vector((x, y, z))
        return self.origin + self.rotation @ v

    def d(self, x, y=None, z=None):
        v = Vector(x) if y is None else Vector((x, y, z))
        return self.rotation @ v

    @property
    def basis(self):
        r = self.rotation
        return (tuple(r.col[0]), tuple(r.col[1]), tuple(r.col[2]))

    @property
    def yaw(self):
        x = self.rotation.col[0]
        return math.degrees(math.atan2(x.y, x.x))

    def tilted(self, axis, deg):
        return Frame(self.origin, rotation=self.rotation @ rot_axis(axis, deg))

    # geometry helpers in this frame -----------------------------------
    def box(self, mesh, center, size, bevel=.06, segments=1):
        mesh.box(self.p(center), size, bevel, basis=self.basis, segments=segments)

    def cylinder(self, mesh, center, radius, length, axis=(0, 0, 1), sides=12,
                 bevel=0, smooth=False, bevel_back=True):
        mesh.cylinder(self.p(center), radius, length, self.d(axis), sides, bevel,
                      smooth, bevel_back)

    def loft(self, mesh, rings, cap=True, smooth=False):
        mesh.loft([[self.p(q) for q in ring] for ring in rings], cap, smooth)

    def prism_z(self, mesh, outline, z0, z1):
        """Extrude a local XY outline from z0 to z1 (local)."""
        self.loft(mesh, [[(x, y, z) for x, y in outline] for z in (z0, z1)])

    def prism(self, mesh, outline, start, end, axis="Z"):
        def xyz(pnt, s):
            if axis == "Z":
                return (pnt[0], pnt[1], s)
            if axis == "Y":
                return (pnt[0], s, pnt[1])
            return (s, pnt[0], pnt[1])
        self.loft(mesh, [[xyz(q, s) for q in outline] for s in (start, end)])

    def poly(self, mesh, points, smooth=False):
        mesh.add([self.p(q) for q in points], [tuple(range(len(points)))], smooth)

    def hose(self, mesh, points, radius, sides=10):
        mesh.hose([self.p(q) for q in points], radius, sides)

    def dome(self, mesh, center, radius, depth, axis=(0, 0, 1), sides=24, rings=5):
        n = self.d(axis).normalized()
        u = n.orthogonal().normalized()
        v = n.cross(u).normalized()
        mesh.dome(self.p(center), radius, depth, (u, v, n), sides, rings)

    def ring(self, mesh, center, profile, axis=(0, 0, 1), sides=32, smooth=False):
        n = self.d(axis).normalized()
        u = n.orthogonal().normalized()
        v = n.cross(u).normalized()
        mesh.ring(self.p(center), profile, (u, v, n), sides, smooth)


def rect(w, h, c=.06):
    return k.chamfer_outline(-w / 2, w / 2, -h / 2, h / 2, c)


def regular(sides, radius, phase=0):
    return [(radius * math.cos(phase + i * math.tau / sides),
             radius * math.sin(phase + i * math.tau / sides)) for i in range(sides)]


def finish_mesh(obj, smooth_radial=False):
    bpy.context.view_layer.objects.active = obj
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.set_sharp_from_angle(angle=math.radians(65 if smooth_radial else 15))
    if not smooth_radial:
        normal = obj.modifiers.new("Area weighted panel normals", "WEIGHTED_NORMAL")
        normal.keep_sharp = True
        normal.weight = 50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    mod = obj.modifiers.new("Export triangles", "TRIANGULATE")
    mod.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def seeded(name, salt=0):
    """Deterministic pseudo-random stream for scatter and damage."""
    state = int(hashlib.sha256(f"{name}:{salt}".encode()).hexdigest()[:8], 16)

    def nxt(lo=0.0, hi=1.0):
        nonlocal state
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF
        return lo + (state / 0x7FFFFFFF) * (hi - lo)
    return nxt


# --------------------------------------------------------------------------
# Site
# --------------------------------------------------------------------------

class Site:
    """Collects single-material meshes, collision boxes and sockets."""

    def __init__(self, prefix, collection_name, palette_paths, scene_note=AXIS_CONVENTION):
        self.prefix = prefix
        self.collection = k.make_collection(collection_name)
        self.preview = k.make_collection(collection_name + "_Preview")
        self.materials = {}
        self.palette = {}
        for path in palette_paths:
            data = json.loads(Path(path).read_text(encoding="utf8"))
            for name, value in data["materials"].items():
                self.palette[name] = value
        for name, value in self.palette.items():
            emission = .12 if value["RobloxMaterial"] == "Neon" else 0
            m = k.material(name, value["srgb_hex"], value["RobloxMaterial"], emission)
            if value["RobloxMaterial"] == "Neon":
                bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                bs.inputs["Coat Weight"].default_value = .65
                bs.inputs["Coat Roughness"].default_value = .1
            self.materials[name] = m
        self.meshes = {}
        self.order = []
        self.collision = []
        self.sockets = {name: [] for name in SOCKET_FOLDERS}
        self.optional_cave = set()
        self.neon = []
        self.smooth_radial = set()
        self.pivots = {}
        self.groups = {}
        scene = bpy.context.scene
        scene.unit_settings.system = "NONE"
        scene.unit_settings.scale_length = 1
        scene["AxisConvention"] = scene_note

    # meshes -------------------------------------------------------------
    def mesh(self, name, colour, cave=False, smooth_radial=False):
        full = name if name.startswith(self.prefix + "_") else f"{self.prefix}_{name}"
        if full not in self.meshes:
            if colour not in self.materials:
                raise KeyError(f"Unknown palette colour {colour}")
            self.meshes[full] = k.Mesh(full, self.materials[colour], self.collection)
            self.order.append(full)
            if cave:
                self.optional_cave.add(full)
            if smooth_radial:
                self.smooth_radial.add(full)
            if self.palette[colour]["RobloxMaterial"] == "Neon":
                self.neon.append(full)
        return self.meshes[full]

    # markers --------------------------------------------------------------
    def collider(self, name, center, size, yaw=0, cave=False, pitch=0):
        """Axis box; yaw about Z, then pitch about the box's local X (both degrees)."""
        self.collision.append({"name": name, "center": [round(float(v), 4) for v in center],
                               "size": [round(float(v), 4) for v in size],
                               "yaw_degrees": round(float(yaw), 3), "pitch_degrees": round(float(pitch), 3),
                               "optionalCave": bool(cave)})

    def collider_frame(self, name, frame, center, size, cave=False):
        """Collision box placed in a Frame (yaw-only frames keep the box upright)."""
        self.collider(name, frame.p(center), size, frame.yaw, cave)

    def socket(self, folder, name, position, yaw=0):
        if folder not in self.sockets:
            raise KeyError(folder)
        self.sockets[folder].append({"name": name, "position": [round(float(v), 4) for v in position],
                                     "yaw_degrees": round(float(yaw), 3)})

    def sockets_from_baseline(self, baseline_path, template_name):
        """Copy every gameplay socket from the Roblox dump (Roblox XYZ -> Blender)."""
        data = json.loads(Path(baseline_path).read_text(encoding="utf8"))[template_name]
        for folder, entries in data["sockets"].items():
            if folder == "LootSpawns":
                continue
            for entry in entries:
                rx, ry, rz = entry["pos"]
                self.socket(folder, entry["name"], (-rx, rz, ry), entry["yawDeg"])
        return data

    def socket_position(self, folder, name):
        for entry in self.sockets[folder]:
            if entry["name"] == name:
                return Vector(entry["position"])
        raise KeyError(f"{folder}.{name}")

    def check_sockets(self, clearance=1.5):
        """Gameplay sockets must sit outside every collision box (with clearance)."""
        problems = []
        for folder in ("EnemySpawns", "ConsumableSpawns", "AstronautSpawns", "LootSpawns"):
            for entry in self.sockets[folder]:
                p = Vector(entry["position"])
                for box in self.collision:
                    c = Vector(box["center"])
                    local = rot_z(-box["yaw_degrees"]) @ (p - c)
                    half = Vector(box["size"]) * .5
                    # A socket standing on a box's top face is fine (floors); one buried in a box
                    # or pressed against its side within the clearance is not.
                    horizontal = all(abs(local[i]) < half[i] + clearance for i in range(2))
                    on_top = local.z >= half.z - .05
                    below = local.z < -half.z - clearance
                    if horizontal and not on_top and not below:
                        problems.append(f"{folder}.{entry['name']} inside collider {box['name']}")
        return problems

    # finishing ------------------------------------------------------------
    def build_objects(self, scale=1.0):
        objects = []
        for name in self.order:
            mesh = self.meshes[name]
            if not mesh.v:
                continue
            pivot, basis = self.pivots.get(name, ((0, 0, 0), IDENT))
            obj = mesh.finish(pivot, basis, scale)
            finish_mesh(obj, smooth_radial=name in self.smooth_radial)
            objects.append(obj)
        bpy.context.view_layer.update()
        return objects

    def markers(self, poi_id, variant_id, footprint):
        return {"schema": "poi-markers-1", "axis_convention": AXIS_CONVENTION,
                "poiId": poi_id, "variantId": variant_id,
                "footprint": [float(footprint[0]), float(footprint[1])],
                "collision": self.collision,
                "sockets": self.sockets,
                "optionalCaveObjects": sorted(self.optional_cave),
                "neon": list(self.neon)}


# --------------------------------------------------------------------------
# Hardware
# --------------------------------------------------------------------------

def bolt(mesh, center, axis=(0, 0, 1), radius=.095, depth=.065, sides=6):
    mesh.cylinder(center, radius, depth, axis, sides, .012, bevel_back=False)


def bolt_row(mesh, frame, start, end, count, axis=(0, 0, 1), radius=.09, depth=.06):
    a, b = Vector(start), Vector(end)
    for i in range(count):
        t = i / max(count - 1, 1)
        bolt(mesh, frame.p(a.lerp(b, t)), frame.d(axis), radius, depth)


def plinth(site, name, frame, size_xy, height=.5, chamfer=.45, feet=True, inset=.08,
           colour="Charcoal", bolt_colour="Yellow", feet_size=1.2):
    """Charcoal plinth on four splayed foot nests with yellow hex bolts (family base)."""
    w, d = size_xy[0] / 2, size_xy[1] / 2
    body = site.mesh(name + "_Charcoal", colour)
    rings = []
    for z, ins in ((0, 0), (height * .85, 0), (height, inset)):
        rings.append([(x, y, z) for x, y in k.chamfer_outline(-w + ins, w - ins, -d + ins, d - ins, chamfer)])
    frame.loft(body, rings)
    if feet:
        bolts = site.mesh(name + "Bolts_Yellow", bolt_colour)
        f = feet_size / 2
        for sx in (-1, 1):
            for sy in (-1, 1):
                x, y = sx * (w - f - .2), sy * (d - f - .2)
                frame.loft(body, [[(x + xx, y + yy, z) for xx, yy in k.chamfer_outline(-ww, ww, -ww, ww, c)]
                                  for z, ww, c in ((0, f, .18), (height - .05, f * .85, .14), (height + .08, f * .72, .12))])
                frame.cylinder(body, (x, y, height + .1), f * .33, .05, sides=12)
                frame.cylinder(bolts, (x, y, height + .19), f * .29, .17, sides=6, bevel=.025)


def chamfered_box(mesh, frame, center, size, bevel=.08, segments=1):
    frame.box(mesh, center, size, bevel, segments)


def seam_recess(site, name, frame, center, length, axis="X", width=.09, depth=.03, colour="Recess"):
    """A thin recessed groove on a surface; axis is the groove direction (local)."""
    mesh = site.mesh(name, colour)
    size = {"X": (length, width, depth), "Y": (width, length, depth), "Z": (width, depth, length)}[axis]
    frame.box(mesh, center, size, .0)


def stripe_band(site, name, frame, center, size, colour="Orange"):
    """Faded orange stripe laid 0.01 proud of a surface (a thin box)."""
    mesh = site.mesh(name, colour)
    frame.box(mesh, center, size, .0)


# --------------------------------------------------------------------------
# Props
# --------------------------------------------------------------------------

def crate(site, name, frame, size=(3.2, 2.4, 2.2), body="Sand", trim="Charcoal",
          latch="Yellow", stripe="Orange", bolts=True):
    """Cargo crate: sand body, charcoal corner caps and skids, yellow latches, orange band."""
    w, d, h = size
    b = site.mesh(name + "_" + body, body)
    frame.box(b, (0, 0, h / 2), (w, d, h), .10, segments=2)
    t = site.mesh(name + "_" + trim, trim)
    cap = min(w, d) * .22
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (0, 1):
                z = cap / 2 + .02 if sz == 0 else h - cap / 2 - .02
                frame.box(t, (sx * (w / 2 - cap / 2 + .04), sy * (d / 2 - cap / 2 + .04), z), (cap, cap, cap), .05)
    for sy in (-1, 1):
        frame.box(t, (0, sy * (d / 2 - .35), .12), (w * .82, .5, .24), .04)
    l = site.mesh(name + "_" + latch, latch)
    for sx in (-1, 1):
        frame.box(l, (sx * w * .28, -d / 2 - .04, h * .55), (.42, .12, .7), .03)
    s = site.mesh(name + "_" + stripe, stripe)
    frame.box(s, (0, -d / 2 - .012, h * .28), (w * .86, .024, .22), .0)
    frame.box(s, (0, d / 2 + .012, h * .28), (w * .86, .024, .22), .0)
    if bolts:
        f = site.mesh(name + "Bolts_Metal", "PanelFasteners")
        for sx in (-1, 1):
            for z in (h * .18, h * .82):
                bolt(f, frame.p(sx * w * .42, -d / 2 - .01, z), frame.d(0, -1, 0), .06, .05)


def tank(site, name, frame, radius=1.3, length=5, axis="X", body="Sand", trim="Charcoal",
         legs=True, caps="Steel"):
    """Horizontal or vertical pressure tank with collars, end caps and saddle legs."""
    ax = {"X": (1, 0, 0), "Y": (0, 1, 0), "Z": (0, 0, 1)}[axis]
    z = radius + (.6 if legs and axis != "Z" else 0)
    center = (0, 0, z) if axis != "Z" else (0, 0, length / 2 + (.5 if legs else 0))
    b = site.mesh(name + "_" + body, body, smooth_radial=True)
    frame.cylinder(b, center, radius, length * .82, ax, 24, radius * .18, smooth=True)
    c = Vector(center)
    n = Vector(ax)
    frame.dome(b, c + n * (length * .41), radius * .9, radius * .45, ax, 24, 5)
    frame.dome(b, c - n * (length * .41), radius * .9, radius * .45, tuple(-v for v in ax), 24, 5)
    t = site.mesh(name + "_" + trim, trim, smooth_radial=True)
    for s in (-.28, .28):
        frame.cylinder(t, c + n * (length * s), radius * 1.06, radius * .28, ax, 24, .04, smooth=True)
    cp = site.mesh(name + "Caps_Metal", caps, smooth_radial=True)
    for s in (-.5, .5):
        frame.cylinder(cp, c + n * (length * s), radius * .3, .3, ax, 12, .04)
    if legs:
        if axis != "Z":
            for s in (-.28, .28):
                lc = c + n * (length * s)
                frame.box(t, (lc.x, lc.y, lc.z / 2), (radius * .9 if axis == "Y" else .5, .5 if axis == "Y" else radius * .9, lc.z), .05)
                frame.box(t, (lc.x, lc.y, .2), (radius * 1.8 if axis == "Y" else .9, .9 if axis == "Y" else radius * 1.8, .4), .06)
        else:
            frame.cylinder(t, (0, 0, .25), radius * 1.1, .5, (0, 0, 1), 16, .06)


def hose(site, name, frame, points, radius=.16, colour="Charcoal", collars="Collars", sides=10):
    h = site.mesh(name + "_" + colour, colour, smooth_radial=True)
    frame.hose(h, points, radius, sides)
    c = site.mesh(name + "Collars_Metal", collars, smooth_radial=True)
    pts = [Vector(p) for p in points]
    for end, nxt in ((pts[0], pts[1]), (pts[-1], pts[-2])):
        axis = (nxt - end).normalized()
        frame.cylinder(c, end + axis * (radius * 1.2), radius * 1.35, radius * 1.6, tuple(axis), 12, .02)


def solar_panel(site, name, frame, size=(10, 6), tilt=25, post_height=2.5, broken=0,
                cells="Solar", frame_colour="Charcoal", posts="Sand"):
    """Tilted solar wing: charcoal frame, dark cell plate split into tiles; broken drops tiles."""
    w, d = size
    panel = frame.child((0, 0, post_height), rotation=rot_axis((1, 0, 0), -tilt))
    f = site.mesh(name + "Frame_" + frame_colour, frame_colour)
    panel.box(f, (0, 0, 0), (w, d, .22), .04)
    panel.box(f, (0, 0, -.14), (w * .9, .5, .3), .04)
    cm = site.mesh(name + "Cells_" + cells, cells)
    rnd = seeded(name)
    cols, rows = max(2, round(w / 2)), max(2, round(d / 2))
    tw, td = (w - .4) / cols, (d - .4) / rows
    for i in range(cols):
        for j in range(rows):
            if broken and rnd() < broken:
                continue
            x = -w / 2 + .2 + tw * (i + .5)
            y = -d / 2 + .2 + td * (j + .5)
            panel.box(cm, (x, y, .14), (tw - .12, td - .12, .08), .0)
    p = site.mesh(name + "Posts_" + posts, posts)
    for sx in (-.3, .3):
        frame.box(p, (sx * w, 0, post_height / 2), (.45, .45, post_height), .05)
        frame.box(p, (sx * w, 0, .15), (1.2, 1.2, .3), .06)
    if broken:
        # bent corner: a loose cell slab on the ground
        frame.box(cm, (w * .55, -d * .4, .12), (tw * 1.6, td * 1.4, .1), .0)


def lattice_mast(site, name, frame, height=18, base=2.2, top=.9, colour="Charcoal", bars="Sand",
                 segments=6, lean=0):
    """Four-leg lattice tower with horizontal rungs; lean tilts about local X."""
    f = frame.tilted((1, 0, 0), lean) if lean else frame
    legs = site.mesh(name + "Legs_" + colour, colour)
    rung = site.mesh(name + "Rungs_" + bars, bars)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bottom = (sx * base / 2, sy * base / 2, 0)
            topp = (sx * top / 2, sy * top / 2, height)
            f.hose(legs, [bottom, topp], .13, 6)
            f.box(legs, (sx * base / 2, sy * base / 2, .12), (.7, .7, .24), .05)
    for i in range(1, segments + 1):
        t = i / segments
        z = height * t
        half = (base + (top - base) * t) / 2
        corners = [(-half, -half), (half, -half), (half, half), (-half, half)]
        for a, b in zip(corners, corners[1:] + corners[:1]):
            f.hose(rung, [(a[0], a[1], z), (b[0], b[1], z)], .07, 5)
    return f


def floodlight(site, name, frame, height=7, aim_yaw=0, aim_pitch=-30, pole="Sand", head="Charcoal", lens="Cyan"):
    p = site.mesh(name + "Pole_" + pole, pole)
    frame.cylinder(p, (0, 0, height / 2), .22, height, (0, 0, 1), 10, .03)
    frame.box(p, (0, 0, .2), (1.4, 1.4, .4), .06)
    hf = frame.child((0, 0, height), yaw=aim_yaw).tilted((1, 0, 0), aim_pitch)
    h = site.mesh(name + "Head_" + head, head)
    hf.box(h, (0, -.5, 0), (1.6, 1.0, 1.1), .08)
    l = site.mesh(name + "Lens_" + lens, lens)
    hf.box(l, (0, -1.02, 0), (1.3, .06, .85), .0)


def beacon(site, name, frame, height=4, pole="Charcoal", light="Orange"):
    p = site.mesh(name + "Pole_" + pole, pole)
    frame.cylinder(p, (0, 0, height / 2), .14, height, (0, 0, 1), 8, .02)
    frame.box(p, (0, 0, .15), (.9, .9, .3), .05)
    l = site.mesh(name + "Light_" + light, light)
    frame.cylinder(l, (0, 0, height + .25), .28, .5, (0, 0, 1), 10, .04)


def railing(site, name, frame, start, end, height=2.4, spacing=3.0, posts="Yellow", rails="Charcoal"):
    a, b = Vector(start), Vector(end)
    n = max(2, int(round((b - a).length / spacing)) + 1)
    p = site.mesh(name + "Posts_" + posts, posts)
    r = site.mesh(name + "Rails_" + rails, rails)
    for i in range(n):
        q = a.lerp(b, i / (n - 1))
        frame.box(p, (q.x, q.y, q.z + height / 2), (.18, .18, height), .02)
    for z in (height * .55, height):
        frame.hose(r, [(a.x, a.y, a.z + z), (b.x, b.y, b.z + z)], .07, 6)


def grate_deck(site, name, frame, size=(8, 12), height=.5, plate="Sand", edge="Charcoal", stripe="Yellow"):
    w, d = size
    e = site.mesh(name + "Frame_" + edge, edge)
    frame.box(e, (0, 0, height / 2), (w, d, height), .06)
    p = site.mesh(name + "Plate_" + plate, plate)
    frame.box(p, (0, 0, height + .05), (w - .5, d - .5, .1), .0)
    s = site.mesh(name + "Edge_" + stripe, stripe)
    for sx in (-1, 1):
        frame.box(s, (sx * (w / 2 - .18), 0, height + .06), (.14, d - .6, .1), .0)


def stairs(site, name, frame, steps=6, width=4, rise=.5, run=.7, colour="Charcoal", tread="Sand"):
    c = site.mesh(name + "_" + colour, colour)
    t = site.mesh(name + "Treads_" + tread, tread)
    for i in range(steps):
        z = rise * (i + 1)
        y = run * (i + .5)
        frame.box(c, (0, y, z / 2), (width, run, z), .03)
        frame.box(t, (0, y, z + .04), (width - .2, run - .08, .08), .0)


def truss(site, name, frame, start, end, depth=1.2, colour="Charcoal"):
    """Box truss between two points: four chords and zig-zag webs."""
    a, b = Vector(start), Vector(end)
    axis = (b - a).normalized()
    side = axis.cross(Vector((0, 0, 1)))
    if side.length < 1e-6:
        side = Vector((1, 0, 0))
    side.normalize()
    up = side.cross(axis).normalized()
    m = site.mesh(name + "_" + colour, colour)
    h = depth / 2
    for su in (-1, 1):
        for ss in (-1, 1):
            frame.hose(m, [a + side * (ss * h) + up * (su * h), b + side * (ss * h) + up * (su * h)], .11, 6)
    length = (b - a).length
    n = max(2, int(length / depth))
    for i in range(n + 1):
        q = a + axis * (length * i / n)
        for ss in (-1, 1):
            frame.hose(m, [q + side * (ss * h) - up * h, q + side * (ss * h) + up * h], .07, 5)
        frame.hose(m, [q - side * h + up * h, q + side * h + up * h], .07, 5)
        frame.hose(m, [q - side * h - up * h, q + side * h - up * h], .07, 5)
    for i in range(n):
        q0 = a + axis * (length * i / n)
        q1 = a + axis * (length * (i + 1) / n)
        flip = 1 if i % 2 == 0 else -1
        for ss in (-1, 1):
            frame.hose(m, [q0 + side * (ss * h) - up * (h * flip), q1 + side * (ss * h) + up * (h * flip)], .06, 5)


def wheel(site, name, frame, center, radius=2.2, width=1.6, axis=(1, 0, 0), tire="Rubber", hub="Charcoal", bolts="Steel"):
    t = site.mesh(name + "Tire_" + tire, tire, smooth_radial=True)
    frame.cylinder(t, center, radius, width, axis, 24, radius * .22, smooth=True)
    h = site.mesh(name + "Hub_" + hub, hub, smooth_radial=True)
    frame.cylinder(h, center, radius * .55, width * 1.08, axis, 16, .05, smooth=True)
    b = site.mesh(name + "Bolts_" + bolts, bolts, smooth_radial=True)
    frame.cylinder(b, center, radius * .2, width * 1.2, axis, 8, .03)
    c = Vector(center)
    n = frame.d(axis).normalized() if False else Vector(axis).normalized()
    u = n.orthogonal().normalized()
    v = n.cross(u).normalized()
    for i in range(6):
        a = i * math.tau / 6
        frame.cylinder(b, c + (u * math.cos(a) + v * math.sin(a)) * radius * .36, .1, width * 1.15, axis, 6, .01)


def hab_module(site, name, frame, radius=9, height=9, sides=8, body="Sand", ribs="Charcoal",
               stripe="Orange", hatch_yaw=None, portholes=2, roof_colour="Sage"):
    """Octagonal pressure module with ring ribs, roof cap, stripe, hatch frame and portholes."""
    b = site.mesh(name + "_" + body, body)
    outline = regular(sides, radius, math.pi / sides)
    frame.loft(b, [[(x, y, 0) for x, y in outline], [(x, y, height - 1.2) for x, y in outline],
                   [(x * .92, y * .92, height - .3) for x, y in outline], [(x * .55, y * .55, height) for x, y in outline]])
    r = site.mesh(name + "Ribs_" + ribs, ribs)
    for z in (.5, height * .5, height - 1.3):
        ring = regular(sides, radius + .18, math.pi / sides)
        frame.loft(r, [[(x, y, z - .3) for x, y in ring], [(x, y, z + .3) for x, y in ring]], cap=True)
    # vertical ribs at every corner
    for x, y in regular(sides, radius + .1, math.pi / sides):
        frame.box(r, (x, y, height * .45), (.5, .5, height * .85), .04)
    roof = site.mesh(name + "Roof_" + roof_colour, roof_colour)
    frame.cylinder(roof, (0, 0, height + .15), radius * .42, .4, (0, 0, 1), 16, .08)
    frame.cylinder(roof, (0, 0, height + .55), radius * .18, .5, (0, 0, 1), 12, .05)
    s = site.mesh(name + "Stripe_" + stripe, stripe)
    band = regular(sides, radius + .03, math.pi / sides)
    frame.loft(s, [[(x, y, height * .36) for x, y in band], [(x, y, height * .36 + .5) for x, y in band]], cap=False)
    if hatch_yaw is not None:
        hf = frame.child(yaw=hatch_yaw)
        apothem = radius * math.cos(math.pi / sides)
        hatch_frame(site, name + "Hatch", hf.child((0, -apothem, 0)))
    g = site.mesh(name + "Ports_Glass", "Glass")
    for i in range(portholes):
        a = (i + 1) * math.tau / (portholes + 1) + (math.radians(hatch_yaw) if hatch_yaw is not None else 0) + math.pi
        pf = frame.child(yaw=math.degrees(a))
        apothem = radius * math.cos(math.pi / sides)
        pf.cylinder(r, (0, -apothem - .05, height * .6), 1.0, .3, (0, 1, 0), 16, .04)
        pf.cylinder(g, (0, -apothem - .18, height * .6), .8, .1, (0, 1, 0), 16, 0)


def hatch_frame(site, name, frame, width=4.2, height=5.4, depth=1.0, colour="Charcoal", door="Recess", lamp="Cyan"):
    """A chamfered-octagon door frame on the -Y face of its parent; recessed open doorway."""
    f = site.mesh(name + "_" + colour, colour)
    outer = k.chamfer_outline(-width / 2 - .55, width / 2 + .55, 0, height + .6, 1.1)
    inner = k.chamfer_outline(-width / 2, width / 2, .0, height, .8)
    # frame as a ring: outer prism minus inner is faked with four thick bars
    for (x0, x1, z0, z1) in ((-width / 2 - .55, -width / 2, 0, height + .6), (width / 2, width / 2 + .55, 0, height + .6),
                            (-width / 2, width / 2, height, height + .6)):
        frame.loft(f, [[(x, y, z) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))] for y in (-depth, 0)])
    sill = site.mesh(name + "Sill_Yellow", "Yellow")
    frame.box(sill, (0, -depth / 2, .12), (width + 1.1, depth, .24), .03)
    d = site.mesh(name + "Door_" + door, door)
    frame.loft(d, [[(x, y, z) for x, z in inner] for y in (.0, .2)])
    l = site.mesh(name + "Lamp_" + lamp, lamp)
    frame.box(l, (0, -depth - .04, height + .3), (width * .55, .08, .16), .0)


def cabinet(site, name, frame, size=(3.4, 2.0, 5.0), body="Sage", trim="Charcoal", handle="Yellow", vents=True):
    """Power cabinet in the machine style: sage box on a charcoal base with vents and a yellow handle."""
    w, d, h = size
    b = site.mesh(name + "_" + body, body)
    frame.box(b, (0, 0, h / 2 + .3), (w, d, h), .09, segments=2)
    t = site.mesh(name + "Base_" + trim, trim)
    frame.box(t, (0, 0, .15), (w + .3, d + .3, .3), .06)
    frame.box(t, (0, 0, h + .38), (w * .9, d * .9, .16), .04)
    if vents:
        v = site.mesh(name + "Vents_Recess", "Recess")
        for z in (h * .55, h * .66, h * .77):
            frame.box(v, (0, -d / 2 - .01, z + .3), (w * .5, .03, .14), .0)
    hd = site.mesh(name + "Handle_" + handle, handle)
    frame.box(hd, (w * .3, -d / 2 - .1, h * .4 + .3), (.22, .2, 1.2), .03)
    s = site.mesh(name + "Stripe_Orange", "Orange")
    frame.box(s, (0, -d / 2 - .012, h * .22 + .3), (w * .85, .024, .3), .0)


def console(site, name, frame, housing="Charcoal", screen="Cyan", keys="Yellow"):
    """Tilted control console like the fabricator's side console."""
    h = site.mesh(name + "_" + housing, housing)
    frame.box(h, (0, 0, 1.4), (2.6, 1.6, 2.8), .08, segments=2)
    sf = frame.child((0, -.6, 3.0)).tilted((1, 0, 0), -35)
    sf.box(h, (0, 0, 0), (2.6, 1.4, .5), .06)
    s = site.mesh(name + "Screen_" + screen, screen)
    sf.box(s, (0, -.1, .28), (2.1, .9, .06), .0)
    kmesh = site.mesh(name + "Keys_" + keys, keys)
    for x in (-.8, -.3, .3, .8):
        sf.box(kmesh, (x, .55, .28), (.28, .18, .08), .0)


def basalt_slab(site, mesh, frame, size=(6, 4, 3), tilt=0, seed=0):
    """Faceted rock slab: a chamfered box with jittered corners."""
    rnd = seeded(mesh.name, seed)
    w, d, h = size
    f = frame.tilted((1, 0, 0), tilt) if tilt else frame
    base = [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
    rings = []
    for z, s in ((0, 1.0), (h * .4, 1.08), (h * .8, .85), (h, .45)):
        ring = []
        for x, y in base:
            ring.append((x * s + rnd(-.2, .2) * w, y * s + rnd(-.2, .2) * d, z + rnd(-.08, .08) * h))
        rings.append(ring)
    f.loft(mesh, rings)


def crystal(site, mesh, frame, height=5, radius=.8, lean=(0, 0), sides=6, seed=0):
    rnd = seeded(mesh.name, seed)
    phase = rnd(0, math.pi)
    rings = []
    for t, s in ((0, .55), (.12, 1.0), (.78, .62), (1.0, .0)):
        z = height * t
        x = lean[0] * t * height
        y = lean[1] * t * height
        rings.append([(x + radius * s * math.cos(phase + i * math.tau / sides) + (rnd(-.04, .04) if s else 0),
                       y + radius * s * math.sin(phase + i * math.tau / sides) + (rnd(-.04, .04) if s else 0), z)
                      for i in range(sides)])
    rings[-1] = [(rings[-1][0][0], rings[-1][0][1], height)] * sides
    frame.loft(mesh, rings)


def pipe_rack(site, name, frame, count=4, length=3, colour="Charcoal", pipes="Steel"):
    f = site.mesh(name + "Frame_" + colour, colour)
    p = site.mesh(name + "Pipes_" + pipes, pipes, smooth_radial=True)
    for y in (-.9, .9):
        frame.box(f, (0, y, .9), (length, .25, 1.8), .04)
    for i in range(count):
        z = .5 + i * .45
        frame.cylinder(p, (0, 0, z), .19, length - .2, (1, 0, 0), 10, .03, smooth=True)


def supply_cache(site, frame, prefix="CACHE", lid_group=True):
    """The loot chest. Front -Y. Returns the lid pivot (rear hinge) in frame space."""
    W, D, H = 4.4, 3.0, 1.55      # body footprint (the base and feet reach past it)
    LID_H = .75
    base = site.mesh(prefix + "_Base_Charcoal", "Charcoal")
    frame.loft(base, [[(x, y, z) for x, y in k.chamfer_outline(-W / 2 - .3, W / 2 + .3, -D / 2 - .3, D / 2 + .3, .55)]
                      for z in (0, .42)] + [[(x, y, .5) for x, y in k.chamfer_outline(-W / 2 - .2, W / 2 + .2, -D / 2 - .2, D / 2 + .2, .5)]])
    feet = site.mesh(prefix + "_Feet_Yellow", "Yellow")
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (W / 2 + .25), sy * (D / 2 + .2)
            frame.loft(base, [[(x + xx, y + yy, z) for xx, yy in k.chamfer_outline(-ww, ww, -ww, ww, c)]
                              for z, ww, c in ((0, .55, .16), (.48, .48, .14), (.58, .4, .12))])
            frame.cylinder(base, (x, y, .6), .2, .05, sides=12)
            frame.cylinder(feet, (x, y, .69), .17, .16, sides=6, bevel=.02)
    body = site.mesh(prefix + "_Body_Sage", "Sage")
    frame.box(body, (0, 0, .5 + H / 2), (W - .3, D - .3, H), .12, segments=2)
    seams = site.mesh(prefix + "_Seams_Recess", "Recess")
    for sx in (-1, 1):
        frame.box(seams, (sx * (W - .3) * .3, -(D - .3) / 2 - .005, .5 + H * .5), (.08, .03, H * .7), .0)
    stripe = site.mesh(prefix + "_Stripe_Orange", "Orange")
    frame.box(stripe, (0, -(D - .3) / 2 - .012, .5 + H * .22), (W * .62, .024, .26), .0)
    frame.box(stripe, (0, (D - .3) / 2 + .012, .5 + H * .22), (W * .62, .024, .26), .0)
    strip = site.mesh(prefix + "_StatusStrip_Cyan", "Cyan")
    frame.box(strip, (0, -(D - .3) / 2 - .02, .5 + H * .78), (W * .5, .04, .11), .0)
    latches = site.mesh(prefix + "_Latches_Yellow", "Yellow")
    for sx in (-1, 1):
        frame.box(latches, (sx * W * .3, -(D - .3) / 2 - .08, .5 + H - .1), (.5, .16, .55), .03)
    # serial plate on the +X side: the one asymmetric detail that lets the import fitter
    # tell the model from its mirror image
    plate_mesh = site.mesh(prefix + "_IDPlate_Sand", "Sand")
    frame.box(plate_mesh, ((W - .3) / 2 + .03, .35, .5 + H * .55), (.06, 1.1, .6), .0)
    plate_mark = site.mesh(prefix + "_IDMark_Charcoal", "Charcoal")
    frame.box(plate_mark, ((W - .3) / 2 + .07, .2, .5 + H * .55), (.03, .5, .3), .0)
    fast = site.mesh(prefix + "_Fasteners_Metal", "PanelFasteners")
    for sx in (-1, 1):
        for sy in (-1, 1):
            bolt(fast, frame.p(sx * (W - .3) * .42, sy * ((D - .3) / 2 + .01), .5 + H * .15), frame.d(0, sy, 0), .06, .05)
    # lid: pivot on the rear top edge
    pivot = Vector((0, (D - .3) / 2, .5 + H))
    lid_names = []
    lid = site.mesh(prefix + "_Lid_Sand", "Sand")
    frame.box(lid, (0, 0, .5 + H + LID_H / 2), (W - .1, D - .1, LID_H), .18, segments=2)
    lid_names.append(lid.name)
    lid_trim = site.mesh(prefix + "_LidTrim_Charcoal", "Charcoal")
    frame.box(lid_trim, (0, 0, .5 + H + LID_H + .1), (W * .55, D * .5, .18), .05)
    frame.box(lid_trim, (0, 0, .5 + H + .06), (W - .05, D - .05, .14), .03)
    lid_names.append(lid_trim.name)
    handle = site.mesh(prefix + "_LidHandle_Yellow", "Yellow")
    frame.box(handle, (0, -(D - .1) / 2 - .12, .5 + H + LID_H * .5), (1.4, .2, .3), .04)
    lid_names.append(handle.name)
    hinge = site.mesh(prefix + "_Hinge_Metal", "Collars", smooth_radial=True)
    frame.cylinder(hinge, pivot, .16, W * .7, (1, 0, 0), 12, .03, smooth=True)
    for name in lid_names:
        site.pivots[name] = (tuple(frame.p(pivot)), frame.basis)
    if lid_group:
        site.groups["Lid"] = {"members": lid_names, "pivot": [round(v, 6) for v in frame.p(pivot)],
                              "axis_local": "X", "open_degrees": 105,
                              "note": "Lid hinges open about local X at the rear top edge; positive angle lifts the front."}
    return pivot


# --------------------------------------------------------------------------
# Render, report and export
# --------------------------------------------------------------------------

def setup_render(site, res=800, samples=24, world_strength=.7, ground=True, ground_size=600):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.world = bpy.data.worlds.new(site.prefix + "_PreviewWorld")
    scene.world.use_nodes = True
    bg = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (.62, .66, .72, 1)
    bg.inputs["Strength"].default_value = world_strength * .6
    if ground:
        g = k.Mesh(site.prefix + "_Preview_Ground", k.material("PreviewGray", "#8E8D89", "SmoothPlastic"), site.preview)
        s = ground_size
        g.add([(-s, -s, -.01), (s, -s, -.01), (s, s, -.01), (-s, s, -.01)], [(0, 1, 2, 3)])
        g.finish()


def add_lights(site, target, scale=1.0):
    # Irradiance matched to the grinder renders (about 6 W per stud^2 from the key light).
    for name, loc, energy, size in (("Key", (-70, -100, 110), 1.6e5, 60), ("Fill", (80, -30, 90), 3.5e4, 50), ("Rim", (0, 90, 120), 4e4, 50)):
        data = bpy.data.lights.new(site.prefix + "_Light_" + name, "AREA")
        data.energy = energy * scale * scale
        data.shape = "DISK"
        data.size = size * scale
        o = bpy.data.objects.new(data.name, data)
        site.preview.objects.link(o)
        o.location = Vector(loc) * scale
        k.aim(o, Vector(target))


def make_cameras(site, target, extent, views=("front", "back", "left", "right", "top", "three-quarter")):
    """Orthographic family views plus a perspective three-quarter master."""
    specs = {"front": (0, 12), "back": (180, 12), "left": (-90, 12), "right": (90, 12), "top": (0, 89.9),
             "three-quarter": (35, 24)}
    cams = {}
    for name in views:
        az, el = specs[name]
        cam = k.camera(site.preview, site.prefix + "_" + name, Vector(target), az, el, extent * 1.15)
        cam.name = site.prefix + "_Camera_" + name
        if name == "three-quarter":
            cam.data.type = "PERSP"
            cam.data.lens = 45
            a, e = math.radians(az), math.radians(el)
            cam.location = Vector(target) + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * (extent * 1.9)
            k.aim(cam, Vector(target))
        else:
            a, e = math.radians(az), math.radians(el)
            cam.location = Vector(target) + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * (extent * 3)
            k.aim(cam, Vector(target))
            cam.data.clip_end = extent * 10
        cams[name] = cam
    return cams


def render_views(site, cams, folder, prefix="beauty"):
    scene = bpy.context.scene
    paths = {}
    for name, cam in cams.items():
        scene.camera = cam
        path = Path(folder) / f"{prefix}-{name}.png"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        paths[name] = path
    return paths


def contact_sheet(paths, out, title, tile=400):
    names = list(paths)
    cols = 3
    rows = (len(names) + cols - 1) // cols
    sheet = np.full((rows * (tile + 50), cols * tile, 3), 214, np.uint8)
    for i, name in enumerate(names):
        xx = (i % cols) * tile
        yy = (i // cols) * (tile + 50)
        k.label(sheet, f"{title} / {name}"[:40], xx + 12, yy + 17, 2)
        img = k.load_image(paths[name])[:, :, :3]
        sheet[yy + 50:yy + 50 + tile, xx:xx + tile] = k.resize(img, tile, tile)
    k.save_png(out, sheet)


def report(site, objects, extra=None):
    rep = k.object_report(objects)
    for row in rep["objects"]:
        row["matrix_world"] = [list(r) for r in bpy.data.objects[row["name"]].matrix_world]
    rep["axis_convention"] = AXIS_CONVENTION
    rep["MODEL_SCALE"] = 1.0
    rep["units"] = "studs"
    rep["family_materials"] = {name: {"material_name": m.name, "srgb_hex": m["sRGBHex"], "RobloxMaterial": m["RobloxMaterial"]}
                               for name, m in site.materials.items()}
    rep["optionalCaveObjects"] = sorted(site.optional_cave)
    rep["neon_objects"] = list(site.neon)
    if extra:
        rep.update(extra)
    return rep


def export(site, objects, folder, stem, active_name=None):
    """Save .blend, export FBX (family flags) and GLB; verify the FBX reimports with the same names/triangles."""
    folder = Path(folder)
    scene = bpy.context.scene
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[active_name] if active_name else objects[0]
    bpy.ops.wm.save_as_mainfile(filepath=str(folder / f"{stem}.blend"))
    bpy.ops.export_scene.fbx(filepath=str(folder / f"{stem}.fbx"), use_selection=True,
                             object_types={"MESH"}, use_mesh_modifiers=True, mesh_smooth_type="FACE",
                             bake_anim=False, add_leaf_bones=False, axis_forward="-Y", axis_up="Z",
                             apply_unit_scale=False, global_scale=1.0, path_mode="AUTO", use_custom_props=True)
    bpy.ops.export_scene.gltf(filepath=str(folder / f"{stem}.glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True, export_animations=False,
                              export_extras=True, export_materials="EXPORT", export_normals=True)
    source = {o.name: o for o in objects}
    tri_source = {}
    for o in objects:
        o.data.calc_loop_triangles()
        tri_source[o.name] = len(o.data.loop_triangles)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(folder / f"{stem}.fbx"), use_custom_normals=True)
    imported = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    dest = {}
    for o in imported:
        o.data.calc_loop_triangles()
        dest[o.name] = len(o.data.loop_triangles)
    checks = {"object_count": len(imported) == len(objects), "names": set(source) == set(dest),
              "triangles": all(dest.get(n) == t for n, t in tri_source.items()),
              "single_material": all(len(o.data.materials) == 1 for o in imported)}
    print("ROUNDTRIP fbx", json.dumps(checks), flush=True)
    assert all(checks.values()), checks
    bpy.ops.wm.open_mainfile(filepath=str(folder / f"{stem}.blend"))
    bpy.context.view_layer.update()
    return checks


def write_readme(folder, title, rep, markers, notes, budget_tris, extra_sections=""):
    rows = "\n".join(f"| {o['name']} | {o['triangles']:,} |" for o in sorted(rep["objects"], key=lambda r: -r["triangles"])[:12])
    sockets = "\n".join(f"- `{folder_}`: " + ", ".join(e["name"] for e in entries)
                        for folder_, entries in markers["sockets"].items() if entries)
    text = f"""# {title}

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds {rep['bounds_min']} to {rep['bounds_max']} studs; dimensions {rep['dimensions']}.
- {rep['triangles']:,} triangles (budget {budget_tris:,}), {rep['object_count']} single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: {len(markers['collision'])}. Optional cave objects: {len(markers['optionalCaveObjects'])}.

Largest objects:

| Object | Triangles |
|---|---:|
{rows}

## Sockets (Blender coordinates, from the V3 baseline)

{sockets}

## Notes

{notes}
{extra_sections}
## Rebuild

```powershell
python -B {markers.get('_run', 'run.py')}
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.
"""
    (Path(folder) / "README.md").write_text(text, encoding="utf8")
