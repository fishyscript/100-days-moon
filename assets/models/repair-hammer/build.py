"""RepairHammer: the art for the crafted Repair Hammer Tool (one MeshPart named Handle).

Blender coords: X across the head (cheek to cheek), -Y striking face, +Y claw, +Z up the
shaft; one unit = one stud. The origin is the centre of the bounding box's bottom (the
pommel end). Roblox conversion (-Bx, Bz, By): the shaft runs along Roblox +Y and the head
along Roblox Z, the same layout as the starter Pickaxe (0.38 x 4.03 x 2.79).

One object and one material. The head, shaft and grip are lofted skins; the stripe, the
flutes and the polished face are colour bands of those skins, not boxes laid on them.
Colour comes from a 4 x 4 palette atlas built from the camp-machine family palette
(shield-generator/palette.json). Every face's UVs sit inside its colour's cell, and the
metalness, roughness and emissive maps share that layout, so a SurfaceAppearance can use
them as they are.

    python -B assets/models/poi-kit/run_build.py assets/models/repair-hammer/build.py [--quick --geometry-only --no-export]
"""
import sys
import json
import math
import hashlib
import os
from pathlib import Path
from types import SimpleNamespace

import bpy
import bmesh
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import build_common as bc  # noqa: E402
import poi_kit as pk  # noqa: E402

k = pk.k

STEM = "RepairHammer"
OBJECT_NAME = "Handle"
MATERIAL_NAME = "RepairHammer_Palette"
MAX_TRIANGLES = 3000
FAMILY_PALETTE = HERE.parent / "shield-generator" / "palette.json"

# Atlas cells in order: name, palette.json key (None = derived here), metalness, roughness, emissive.
# Steel metalness is below the family's Metal 0.60 so the head stays light against the
# charcoal grip under a dark sky; at 0.60 it rendered nearly as dark as the grip.
CELLS = (
    ("Steel", "Steel", .30, .40, False),
    ("Machined", None, .50, .30, False),
    ("SteelDark", "PanelFasteners", .30, .45, False),
    ("Bolts", "Bolts", .45, .32, False),
    ("Charcoal", "Charcoal", 0.0, .62, False),
    ("Sage", "Sage", 0.0, .47, False),
    ("Sand", "Sand", 0.0, .47, False),
    ("Yellow", "Yellow", 0.0, .47, False),
    ("Orange", "Orange", 0.0, .47, False),
    ("Cyan", "Cyan", 0.0, .22, True),
    ("Recess", "Recess", 0.0, .60, False),
)
MACHINED_HEX = "#A19F9B"    # Steel lightened for the polished striking face and claw tips
CELL = {row[0]: i for i, row in enumerate(CELLS)}
GRID, TEX = 4, 256
ISLAND = .30 / GRID         # each face's UV island fits in the middle 30 % of its cell
SHARP_DEGREES = 42          # 12- and 16-sided skins stay smooth; 45-degree chamfers stay crisp
PLATE_PAINT = os.environ.get("RH_PLATE", "Sage")   # RH_PLATE=Sand renders the alternative

# Head: a forged steel head with a round crowned face, octagon-to-block neck and a curved
# split claw. Cheek block half sizes (X thickness, Z height) and chamfer.
HEAD_Z = 2.58
HEAD_A, HEAD_H, HEAD_C = .13, .17, .04
CHEEK_Y = (-.15, .13)
FACE_Y, FACE_R, NECK_R = -.552, .15, .124
CLAW = ((.13, HEAD_Z), (.34, HEAD_Z), (.52, 2.60), (.585, 2.455))   # centre line, (y, z)
CLAW_TIP_H = .026
NOTCH_T = .32               # where the V slot between the two claw tines starts
NOTCH_GAP = .035            # half width of the slot at the tips
ROOT_T = (.11, .22, NOTCH_T)
TINE_T = (NOTCH_T, .42, .52, .62, .72, .81, .90, 1.0)


# --------------------------------------------------------------------------
# Painted mesh: one object, a palette cell per face
# --------------------------------------------------------------------------

class PaintedMesh(k.Mesh):
    def __init__(self, name, collection):
        super().__init__(name, None, collection)
        self.paint = "Steel"
        self.cells = []

    def add(self, verts, faces, smooth=False, paints=None):
        super().add(verts, faces, smooth)
        self.cells.extend(CELL[p] for p in (paints or [self.paint] * len(faces)))

    def use(self, paint):
        self.paint = paint
        return self

    def strip(self, rings, bands, start=None, end=None, start_centre=None):
        """Closed loft. bands[j] paints ring j to j+1 (a name, or f(i) per face around).
        start / end are cap paints; caps are fans from the ring centroid (no slivers)."""
        n, m = len(rings[0]), len(rings)
        verts = [tuple(p) for ring in rings for p in ring]
        faces, paints = [], []
        for j in range(m - 1):
            for i in range(n):
                q = (i + 1) % n
                faces.append((j * n + i, j * n + q, (j + 1) * n + q, (j + 1) * n + i))
                paints.append(bands[j](i) if callable(bands[j]) else bands[j])
        for paint, j, flip in ((start, 0, True), (end, m - 1, False)):
            if paint is None:
                continue
            centre = sum((Vector(p) for p in rings[j]), Vector()) / n
            if j == 0 and start_centre is not None:
                centre = Vector(start_centre)
            c = len(verts)
            verts.append(tuple(centre))
            for i in range(n):
                a, b = j * n + i, j * n + (i + 1) % n
                faces.append((c, b, a) if flip else (c, a, b))
                paints.append(paint)
        self.add(verts, faces, paints=paints)


# --------------------------------------------------------------------------
# Sections
# --------------------------------------------------------------------------

def bezier(ctrl, t):
    p = [np.array(c, float) for c in ctrl]
    u = 1 - t
    point = u ** 3 * p[0] + 3 * u * u * t * p[1] + 3 * u * t * t * p[2] + t ** 3 * p[3]
    tangent = 3 * (u * u * (p[1] - p[0]) + 2 * u * t * (p[2] - p[1]) + t * t * (p[3] - p[2]))
    return point, tangent / np.linalg.norm(tangent)


def rect16(a, h, c):
    """Chamfered block outline in (x, s); its points sit near the circle's 22.5-degree steps."""
    m = (h - c) / 2
    return [(a, 0), (a, m), (a, h - c), (a - c, h), (0, h), (-(a - c), h), (-a, h - c), (-a, m),
            (-a, 0), (-a, -m), (-a, -(h - c)), (-(a - c), -h), (0, -h), (a - c, -h), (a, -(h - c)), (a, -m)]


def circle16(r):
    return [(r * math.cos(i * math.tau / 16), r * math.sin(i * math.tau / 16)) for i in range(16)]


def octagon16(r):
    """Octagon with flats facing X, Z and the diagonals (apothem r), on circle16's angles."""
    corner = r / math.cos(math.pi / 8)
    return [((r if i % 2 == 0 else corner) * math.cos(i * math.tau / 16),
             (r if i % 2 == 0 else corner) * math.sin(i * math.tau / 16)) for i in range(16)]


def place(outline, y, z, ny=0.0, nz=1.0):
    """(x, s) outline into the plane through (y, z) spanned by X and the in-plane up (ny, nz)."""
    return [(x, y + s * ny, z + s * nz) for x, s in outline]


def lerp_outline(a, b, w):
    return [(pa[0] + (pb[0] - pa[0]) * w, pa[1] + (pb[1] - pa[1]) * w) for pa, pb in zip(a, b)]


def claw_frame(t):
    point, tangent = bezier(CLAW, t)
    normal = np.array((-tangent[1], tangent[0]))            # in-plane up, away from the curl
    h = CLAW_TIP_H + (HEAD_H - CLAW_TIP_H) * (1 - t) ** 1.3
    return point, normal, h


def oval(ax, by, z, n=12, power=2.6):
    pts = []
    for i in range(n):
        t = i * math.tau / n
        c, s = math.cos(t), math.sin(t)
        pts.append((ax * math.copysign(abs(c) ** (2 / power), c), by * math.copysign(abs(s) ** (2 / power), s), z))
    return pts


def shaft_section(ax, by, z, flute, power=2.5, w=.022):
    """16 points: a superellipse with a V flute down each cheek-facing (X) side."""
    xw = ax * (1 - (w / by) ** power) ** (1 / power)

    def arc(degrees):
        return [(ax * math.copysign(abs(math.cos(math.radians(d))) ** (2 / power), math.cos(math.radians(d))),
                 by * math.copysign(abs(math.sin(math.radians(d))) ** (2 / power), math.sin(math.radians(d))), z)
                for d in degrees]
    return ([(xw, -w, z), (ax - flute, 0, z), (xw, w, z)] + arc((30, 60, 90, 120, 150)) +
            [(-xw, w, z), (-(ax - flute), 0, z), (-xw, -w, z)] + arc((210, 240, 270, 300, 330)))


# --------------------------------------------------------------------------
# Parts
# --------------------------------------------------------------------------

def densify(outline):
    """Double a closed outline's points (midpoints), keeping its flats and corners exact."""
    out = []
    for i, p in enumerate(outline):
        q = outline[(i + 1) % len(outline)]
        out += [p, ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)]
    return out


def circle32(r):
    return [(r * math.cos(i * math.tau / 32), r * math.sin(i * math.tau / 32)) for i in range(32)]


def build_head(pm):
    """32 points round the skin, so the round face keeps a clean rim at menu size."""
    block = densify(rect16(HEAD_A, HEAD_H, HEAD_C))
    # Round crowned face and bell, a forged shoulder down to an octagon neck, then the block.
    rings = [place(circle32(r), y, HEAD_Z) for r, y in ((.06, -.5505), (.128, -.546), (FACE_R, -.524), (FACE_R, -.44))]
    rings += [place(densify(octagon16(r)), y, HEAD_Z) for r, y in ((.126, -.418), (.120, -.35))]
    neck = densify(octagon16(.122))
    rings += [place(lerp_outline(neck, block, w), y, HEAD_Z) for w, y in ((.35, -.27), (.8, -.195), (1, CHEEK_Y[0]))]
    rings.append(place(block, CHEEK_Y[1], HEAD_Z))
    for t in ROOT_T:
        (y, z), (ny, nz), h = claw_frame(t)
        a = HEAD_A - .025 * t
        rings.append(place(densify(rect16(a, h, min(HEAD_C, .38 * h))), y, z, ny, nz))
    bands = ["Machined", "Machined"] + ["Steel"] * (len(rings) - 3)
    # The crowned face is a fan from a point just proud of the first ring.
    pm.strip(rings, bands, start="Machined", end="Steel", start_centre=(0, FACE_Y, HEAD_Z))


def build_tines(pm):
    for side in (1, -1):
        rings = []
        for t in TINE_T:
            (y, z), (ny, nz), h = claw_frame(t)
            a = HEAD_A - .025 * t
            u = (t - NOTCH_T) / (1 - NOTCH_T)
            gap = .0012 + NOTCH_GAP * u ** .75
            inset = .001 if t == NOTCH_T else 0.0
            xo, xi, hh = a - inset, gap, h - inset
            co, ci = min(HEAD_C, .38 * h), min(.012, .3 * h)
            outline = [(xo, -(hh - co)), (xo, hh - co), (xo - co, hh), (xi + ci, hh),
                       (xi, hh - ci), (xi, -(hh - ci)), (xi + ci, -hh), (xo - co, -hh)]
            if side < 0:
                outline = [(-x, s) for x, s in reversed(outline)]
            rings.append(place(outline, y, z, ny, nz))
        bands = ["Steel"] * (len(rings) - 2) + ["Machined"]
        pm.strip(rings, bands, start="Steel", end="Machined")


def grip_base(z):
    swell = math.exp(-((z - .45) / .3) ** 2)
    return .093 + .009 * swell, .116 + .011 * swell


def build_grip(pm):
    """Pommel, ribbed grip and its top in one charcoal skin; the orange stripe is a band of it."""
    rings, bands = [], []

    def ring(z, ax, by, paint="Charcoal"):
        if rings:
            bands.append(paint)
        rings.append(oval(ax, by, z))
    ring(0.0, .112, .138)
    ring(.016, .128, .155)
    ring(.050, .130, .158)
    ring(.082, .130, .158, "Orange")
    ring(.112, .128, .156)
    ring(.150, .104, .130)
    ring(.185, *grip_base(.185))
    ribs, start, end = 7, .23, 1.04
    period = (end - start) / ribs
    for i in range(ribs):
        z0 = start + i * period
        for dz, raised in ((0, 0), (.008, .010), (.048, .010), (.056, 0)):
            ax, by = grip_base(z0 + dz)
            ring(z0 + dz, ax + raised, by + raised)
    ring(1.075, *grip_base(1.075))
    ring(1.105, .096, .119)
    ring(1.16, .090, .112)
    pm.strip(rings, bands, start="Charcoal", end="Charcoal")


def build_shaft(pm):
    """Forged steel shaft: fluted along the visible length, flaring into the eye."""
    spec = ((1.12, .072, .090, 0), (1.30, .071, .089, 0), (1.37, .0705, .0885, .012), (2.04, .067, .084, .012),
            (2.12, .0665, .0835, 0), (2.22, .069, .087, 0), (2.32, .075, .098, 0), (2.385, .082, .111, 0),
            (2.43, .085, .118, 0))
    rings = [shaft_section(ax, by, z, flute) for z, ax, by, flute in spec]

    def fluted(i):
        return "SteelDark" if i in (0, 1, 8, 9) else "Steel"
    bands = ["Steel"] + [fluted] * 3 + ["Steel"] * 4
    pm.strip(rings, bands, start="Steel", end="Steel")


def build_ferrule(pm):
    rings = [oval(ax, by, z) for z, ax, by in ((1.145, .100, .123), (1.155, .108, .132), (1.245, .108, .132), (1.255, .100, .123))]
    pm.strip(rings, ["Yellow"] * 3, start="Yellow", end="Yellow")
    pm.use("Bolts")
    for side in (1, -1):
        pm.cylinder((side * .116, 0, 1.20), .021, .024, (side, 0, 0), 6, .004, bevel_back=False)


def build_assist(pm):
    """Power-assist housings on both cheeks: a thin inlaid plate (0.011 proud of the cheek),
    a glow window and two yellow bolts."""
    y0, y1, z0, z1, c = -.128, .108, 2.468, 2.692, .03
    outline = k.chamfer_outline(y0, y1, z0, z1, c)
    inner = k.chamfer_outline(y0 + .007, y1 - .007, z0 + .007, z1 - .007, c - .003)
    for side in (1, -1):
        rings = [[(side * x, y, z) for y, z in ring] for x, ring in ((.124, outline), (.136, outline), (.141, inner))]
        if side < 0:
            rings = [list(reversed(r)) for r in rings]
        pm.strip(rings, [PLATE_PAINT] * 2, start=PLATE_PAINT, end=PLATE_PAINT)
        pm.use("Recess").box((side * .1415, -.01, HEAD_Z), (.009, .142, .05), 0)
        pm.use("Cyan").box((side * .1435, -.01, HEAD_Z), (.009, .122, .03), 0)
        pm.use("Yellow")
        for y in (-.1, .08):
            pm.cylinder((side * .149, y, HEAD_Z), .016, .02, (side, 0, 0), 6, .003, bevel_back=False)


def build_eye(pm):
    """Shaft end and wedge showing in the eye on top of the head."""
    rings = [oval(.062, .086, z) for z in (2.744, 2.756)]
    pm.strip(rings, ["SteelDark"], start="SteelDark", end="SteelDark")
    pm.use("Recess").box((0, 0, 2.7575), (.014, .15, .004), 0)


def build(pm):
    build_head(pm)
    build_tines(pm)
    build_grip(pm)
    build_shaft(pm)
    build_ferrule(pm)
    build_assist(pm)
    build_eye(pm)


# --------------------------------------------------------------------------
# Atlas, material, object
# --------------------------------------------------------------------------

def palette_rows():
    family = json.loads(FAMILY_PALETTE.read_text(encoding="utf8"))["materials"]
    rows = []
    for i, (name, key, metal, rough, emissive) in enumerate(CELLS):
        hex_ = family[key]["srgb_hex"] if key else MACHINED_HEX
        col, row = i % GRID, i // GRID
        rows.append({"cell": i, "name": name, "srgb_hex": hex_, "metalness": metal, "roughness": rough,
                     "emissive": emissive, "source": f"shield-generator/palette.json {key}" if key else "derived: Steel lightened (verify)",
                     "family_RobloxMaterial": family[key]["RobloxMaterial"] if key else "Metal",
                     "uv_centre": [round((col + .5) / GRID, 4), round(1 - (row + .5) / GRID, 4)]})
    return rows


def write_atlases(rows):
    size = TEX // GRID
    maps = {"Color": np.full((TEX, TEX, 3), 128, np.uint8), "Metalness": np.zeros((TEX, TEX, 3), np.uint8),
            "Roughness": np.full((TEX, TEX, 3), 128, np.uint8), "Emissive": np.zeros((TEX, TEX, 3), np.uint8)}
    for r in rows:
        col, row = r["cell"] % GRID, r["cell"] // GRID
        rgb = [int(r["srgb_hex"][j:j + 2], 16) for j in (1, 3, 5)]
        cell = (slice(row * size, (row + 1) * size), slice(col * size, (col + 1) * size))
        maps["Color"][cell] = rgb
        maps["Metalness"][cell] = round(r["metalness"] * 255)
        maps["Roughness"][cell] = round(r["roughness"] * 255)
        maps["Emissive"][cell] = rgb if r["emissive"] else 0
    paths = {}
    for name, image in maps.items():
        paths[name] = HERE / f"{STEM}_{name}.png"
        k.save_png(paths[name], image)
    return paths


def make_material(paths, emission=3.0):
    m = bpy.data.materials.new(MATERIAL_NAME)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    for i, (name, socket, colour) in enumerate((("Color", "Base Color", True), ("Metalness", "Metallic", False),
                                                ("Roughness", "Roughness", False), ("Emissive", "Emission Color", True))):
        image = bpy.data.images.load(str(paths[name]), check_existing=True)
        image.colorspace_settings.name = "sRGB" if colour else "Non-Color"
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        node.interpolation = "Closest"
        node.location = (-500, 300 - i * 280)
        links.new(node.outputs["Color"], bsdf.inputs[socket])
    bsdf.inputs["Emission Strength"].default_value = emission
    m["RobloxMaterial"] = "SurfaceAppearance"
    m["sRGBHex"] = "#FFFFFF"
    return m


def make_flat_material(paths):
    """Unlit palette colours, for the materials render."""
    m = bpy.data.materials.new(STEM + "_FlatPalette")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    for node in list(nodes):
        if node.type != "OUTPUT_MATERIAL":
            nodes.remove(node)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(paths["Color"]), check_existing=True)
    tex.interpolation = "Closest"
    emit = nodes.new("ShaderNodeEmission")
    links.new(tex.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs["Emission"], nodes["Material Output"].inputs["Surface"])
    return m


def make_object(pm, collection, material):
    lo = np.min(np.array(pm.v), axis=0)
    hi = np.max(np.array(pm.v), axis=0)
    shift = Vector((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]))
    data = bpy.data.meshes.new(OBJECT_NAME)
    data.from_pydata([Vector(p) + shift for p in pm.v], [], pm.f)
    attr = data.attributes.new("palette_cell", "INT", "FACE")
    attr.data.foreach_set("value", pm.cells)
    data.materials.append(material)
    data.update()
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data)
    bm.free()
    obj = bpy.data.objects.new(OBJECT_NAME, data)
    collection.objects.link(obj)
    obj["RobloxMaterial"] = "SurfaceAppearance"
    obj["sRGBHex"] = "#FFFFFF"
    bpy.context.view_layer.objects.active = obj
    for polygon in data.polygons:
        polygon.use_smooth = True
    data.set_sharp_from_angle(angle=math.radians(SHARP_DEGREES))
    normal = obj.modifiers.new("Area weighted panel normals", "WEIGHTED_NORMAL")
    normal.keep_sharp = True
    normal.weight = 50
    bpy.ops.object.modifier_apply(modifier=normal.name)
    tri = obj.modifiers.new("Export triangles", "TRIANGULATE")
    tri.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier=tri.name)
    assign_uvs(obj)
    return obj, shift


def assign_uvs(obj):
    me = obj.data
    cells = [0] * len(me.polygons)
    me.attributes["palette_cell"].data.foreach_get("value", cells)
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        col, row = cells[poly.index] % GRID, cells[poly.index] // GRID
        cu, cv = (col + .5) / GRID, 1 - (row + .5) / GRID
        pts = [me.vertices[me.loops[li].vertex_index].co for li in poly.loop_indices]
        e1 = (pts[1] - pts[0]).normalized()
        e2 = poly.normal.cross(e1).normalized()
        flat = [((p - pts[0]).dot(e1), (p - pts[0]).dot(e2)) for p in pts]
        mx = sum(f[0] for f in flat) / len(flat)
        my = sum(f[1] for f in flat) / len(flat)
        extent = max(max(abs(f[0] - mx), abs(f[1] - my)) for f in flat) or 1.0
        scale = ISLAND / 2 / extent
        for li, (fx, fy) in zip(poly.loop_indices, flat):
            uv.data[li].uv = (cu + (fx - mx) * scale, cv + (fy - my) * scale)


# --------------------------------------------------------------------------
# Report, markers, export
# --------------------------------------------------------------------------

def paint_counts(obj):
    me = obj.data
    cells = [0] * len(me.polygons)
    me.attributes["palette_cell"].data.foreach_get("value", cells)
    counts = {}
    for c in cells:
        counts[CELLS[c][0]] = counts.get(CELLS[c][0], 0) + 1
    return dict(sorted(counts.items(), key=lambda kv: -kv[1]))


def to_roblox(p, centre):
    """Blender point -> Roblox offset from the MeshPart's centre (its bounding-box centre)."""
    d = Vector(p) - centre
    return [round(-d.x, 4), round(d.z, 4), round(d.y, 4)]


def markers(shift, rep):
    lo, hi = Vector(rep["bounds_min"]), Vector(rep["bounds_max"])
    centre = (lo + hi) / 2
    claw_tip, _ = bezier(CLAW, 1.0)
    points = {
        "StrikeFaceCentre": Vector((0, FACE_Y, HEAD_Z)) + shift,
        "HeadCentre": Vector((0, sum(CHEEK_Y) / 2, HEAD_Z)) + shift,
        "ClawTip": Vector((0, claw_tip[0], claw_tip[1])) + shift,
        "ShaftAxisBottom": Vector((0, 0, 0)) + shift,
        "GripCentre": Vector((0, 0, .62)) + shift,
        "GlowStrip_PosX": Vector((.148, -.01, HEAD_Z)) + shift,
        "GlowStrip_NegX": Vector((-.148, -.01, HEAD_Z)) + shift,
    }
    return {"schema": "tool-markers-1", "axis_convention": pk.AXIS_CONVENTION,
            "origin": "centre of the bounding box's bottom (pommel end)",
            "roblox_note": "roblox_offset is (-Bx, Bz, By) from the bounding-box centre, which is where an imported MeshPart's origin lands (verify)",
            "points": {name: {"blender": [round(v, 4) for v in p], "roblox_offset": to_roblox(p, centre)} for name, p in points.items()}}


def export(obj):
    """Save .blend, export FBX (embedded textures) and GLB; check the FBX reimports intact."""
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / f"{STEM}.blend"))
    bpy.ops.export_scene.fbx(filepath=str(HERE / f"{STEM}.fbx"), use_selection=True, object_types={"MESH"},
                             use_mesh_modifiers=True, mesh_smooth_type="FACE", bake_anim=False, add_leaf_bones=False,
                             axis_forward="-Y", axis_up="Z", apply_unit_scale=False, global_scale=1.0,
                             path_mode="COPY", embed_textures=True, use_custom_props=True)
    bpy.ops.export_scene.gltf(filepath=str(HERE / f"{STEM}.glb"), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False, export_extras=True,
                              export_materials="EXPORT", export_normals=True)
    obj.data.calc_loop_triangles()
    source_tris = len(obj.data.loop_triangles)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(HERE / f"{STEM}.fbx"), use_custom_normals=True)
    imported = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in imported:
        o.data.calc_loop_triangles()
    images = [i.name for i in bpy.data.images]
    checks = {"object_count": len(imported) == 1, "name": bool(imported) and imported[0].name == OBJECT_NAME,
              "triangles": bool(imported) and len(imported[0].data.loop_triangles) == source_tris,
              "single_material": bool(imported) and len(imported[0].data.materials) == 1,
              "uv_layers": bool(imported) and len(imported[0].data.uv_layers) == 1,
              "embedded_color_texture": any("Color" in n for n in images)}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(HERE / f"{STEM}.glb"))
    glb = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    checks["glb_single_mesh"] = len(glb) == 1 and glb[0].name == OBJECT_NAME
    print("ROUNDTRIP", json.dumps(checks), flush=True)
    assert all(checks.values()), checks
    bpy.ops.wm.open_mainfile(filepath=str(HERE / f"{STEM}.blend"))
    return checks


# --------------------------------------------------------------------------
# Renders
# --------------------------------------------------------------------------

def camera(preview, name, location, target, ortho=None, lens=None, fov=None):
    data = bpy.data.cameras.new("RH_Cam_" + name)
    cam = bpy.data.objects.new(data.name, data)
    preview.objects.link(cam)
    cam.location = Vector(location)
    k.aim(cam, Vector(target))
    data.clip_start = .01
    data.clip_end = 200
    if ortho:
        data.type = "ORTHO"
        data.ortho_scale = ortho
    elif fov:
        data.sensor_fit = "VERTICAL"
        data.angle_y = math.radians(fov)
    else:
        data.lens = lens
    return cam


def direction(azimuth, elevation):
    a, e = math.radians(azimuth), math.radians(elevation)
    return Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))


BACKDROP = ((211, 213, 216), (183, 185, 188))   # seamless neutral backdrop, top to bottom (sRGB)


def render(scene, cam, path, width, height=None, samples=None, transparent=False):
    """Renders over a shadow-catcher ground, then lays the result on the seamless backdrop
    (no horizon line). transparent=True keeps the alpha instead."""
    scene.camera = cam
    scene.render.resolution_x = width
    scene.render.resolution_y = height or width
    scene.render.film_transparent = True
    if samples:
        scene.cycles.samples = samples
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    if not transparent:
        rgba = k.load_image(path).astype(float)
        h = rgba.shape[0]
        ramp = np.linspace(0, 1, h)[:, None, None]
        top, bottom = (np.array(c, float) for c in BACKDROP)
        bg = top * (1 - ramp) + bottom * ramp
        alpha = rgba[:, :, 3:4] / 255
        k.save_png(path, np.uint8(np.clip(rgba[:, :, :3] * alpha + bg * (1 - alpha) + .5, 0, 255)))
    return path


def use_gpu(scene):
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


def scale_boxes(preview, ground_y):
    """Wire boxes the size of the game's current tools (Roblox X, Y, Z sizes), for the scale tile."""
    mat = k.material("PreviewWire", "#2B3034", "SmoothPlastic")
    tools = (("KNIFE", (.46, 2.50, .35)), ("PICKAXE", (.38, 4.03, 2.79)), ("T2 PICK", (.62, 4.00, 3.93)),
             ("O2 T1", (1.12, 1.50, .94)))
    placed, y = [], ground_y
    for name, (rx, ry, rz) in tools:
        size = Vector((rx, rz, ry))                       # Roblox (X, Y, Z) -> Blender (X, Z, Y) sizes
        y -= size.y / 2 + .45
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, y, size.z / 2))
        box = bpy.context.active_object
        box.scale = size
        bpy.ops.object.transform_apply(scale=True)
        wire = box.modifiers.new("wire", "WIREFRAME")
        wire.thickness = .025
        box.data.materials.append(mat)
        for c in box.users_collection:
            c.objects.unlink(box)
        preview.objects.link(box)
        placed.append((name, y, size))
        y -= size.y / 2
    return placed


def icon_composite(path_96, tile):
    """The hotbar view at 96, 48 and 32 px, each shown at 2x on a dark slot."""
    img = k.load_image(path_96)
    sheet = np.full((tile, tile, 3), 30, np.uint8)
    slot = np.array((38, 44, 50), np.uint8)
    x = 14
    for px in (96, 48, 32):
        small = k.resize(img, px, px) if px != img.shape[0] else img
        rgb = small[:, :, :3].astype(float)
        alpha = small[:, :, 3:4].astype(float) / 255
        comp = np.uint8(rgb * alpha + slot * (1 - alpha))
        big = np.repeat(np.repeat(comp, 2, axis=0), 2, axis=1)
        y = (tile - big.shape[0]) // 2
        sheet[y:y + big.shape[0], x:x + big.shape[1]] = big
        k.label(sheet, f"{px}PX", x, y + big.shape[0] + 8, 2, (200, 205, 210))
        x += big.shape[1] + 16
    return sheet


def sheet(tiles, out, title, tile=420):
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    band = 34
    image = np.full((rows * (tile + band) + 40, cols * tile, 3), 214, np.uint8)
    k.label(image, title, 12, 12, 3)
    for i, (name, data) in enumerate(tiles):
        x = (i % cols) * tile
        y = 40 + (i // cols) * (tile + band)
        k.label(image, name[:46], x + 10, y + 10, 2)
        image[y + band:y + band + tile, x:x + tile] = k.resize(data[:, :, :3], tile, tile)
    k.save_png(out, image)


def renders(obj, rep, paths, quick):
    scene = bpy.context.scene
    preview = k.make_collection(STEM + "_Preview")
    site = SimpleNamespace(prefix="RH", preview=preview)
    pk.setup_render(site, 640, 12 if quick else 48, ground_size=60)
    background = scene.world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (.80, .81, .83, 1)   # light neutral sky for the reflections
    background.inputs["Strength"].default_value = .55
    for o in preview.objects:
        if o.name.endswith("_Preview_Ground"):
            o.is_shadow_catcher = True
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    if not quick:
        use_gpu(scene)
    lo, hi = Vector(rep["bounds_min"]), Vector(rep["bounds_max"])
    centre = (lo + hi) / 2
    height = hi.z - lo.z
    pk.add_lights(site, centre, scale=height * .55 / 60)
    out = HERE / ".runtime" / "renders"
    out.mkdir(parents=True, exist_ok=True)
    res = 320 if quick else 640
    ortho = height * 1.12
    shots = {}
    for name, az, el in (("front", 0, 0), ("side", -90, 0), ("top", 0, 90)):
        cam = camera(preview, name, centre + direction(az, el) * 12, centre, ortho=ortho)
        shots[name] = render(scene, cam, out / f"{name}.png", res)
    fit = height * .62 / math.tan(math.radians(39.6 / 2))
    three = camera(preview, "three-quarter", centre + direction(55, 18) * fit, centre, lens=50)
    shots["three-quarter"] = render(scene, three, out / "three-quarter.png", res)
    head = Vector((0, rep["head_centre_y"], rep["head_centre_z"]))
    close = camera(preview, "head", head + direction(38, 24) * 2.1, head + Vector((0, .02, -.04)), lens=50)
    shots["head close-up"] = render(scene, close, out / "head.png", res)
    hero = render(scene, three, HERE / "repair-hammer-three-quarter.png", 600 if quick else 1400,
                  samples=16 if quick else 128)
    scene.cycles.samples = 12 if quick else 48

    # Hotbar viewport: Roblox camera direction (1, 0.55, 1) -> Blender (-1, 1, 0.55), FOV 32,
    # one directional light (GameConfig PREVIEW block) and a blue-grey ambient, no ground.
    ground = [o for o in preview.objects if o.name.endswith("_Preview_Ground")]
    lights = [o for o in preview.objects if o.type == "LIGHT"]
    for o in ground + lights:
        o.hide_render = True
    world_bg = scene.world.node_tree.nodes["Background"]
    old_bg = (tuple(world_bg.inputs["Color"].default_value), world_bg.inputs["Strength"].default_value)
    world_bg.inputs["Color"].default_value = (118 / 255, 150 / 255, 169 / 255, 1)
    world_bg.inputs["Strength"].default_value = .55
    sun_data = bpy.data.lights.new("RH_IconSun", "SUN")
    sun_data.energy = 3.2
    sun_data.color = (244 / 255, 251 / 255, 1)
    sun = bpy.data.objects.new(sun_data.name, sun_data)
    preview.objects.link(sun)
    sun.rotation_euler = Vector((1, -.8, -.6)).to_track_quat("-Z", "Y").to_euler()
    radius = (hi - lo).length / 2
    icon_cam = camera(preview, "icon", centre + Vector((-1, 1, .55)).normalized() * (radius * 1.12 / math.sin(math.radians(16))),
                      centre, fov=32)
    icon_path = render(scene, icon_cam, out / "icon-96.png", 96, samples=32, transparent=True)
    sun.hide_render = True
    world_bg.inputs["Color"].default_value = old_bg[0]
    world_bg.inputs["Strength"].default_value = old_bg[1]
    for o in ground + lights:
        o.hide_render = False

    # Materials: the palette cells unlit, from the three-quarter camera.
    lit = obj.data.materials[0]
    obj.data.materials[0] = make_flat_material(paths)
    shots["materials (unlit palette)"] = render(scene, three, out / "materials.png", res, samples=4)
    k.save_png(HERE / "repair-hammer-materials.png", k.load_image(shots["materials (unlit palette)"])[:, :, :3])
    obj.data.materials[0] = lit

    # Scale: side view beside wire boxes of the current tools.
    placed = scale_boxes(preview, lo.y)
    span_lo = min(y - s.y / 2 for _, y, s in placed)
    mid_y = (span_lo + hi.y) / 2
    tall = max(4.1, height)
    width = hi.y - span_lo + .6
    scale_cam = camera(preview, "scale", Vector((-12, mid_y, tall / 2)), Vector((0, mid_y, tall / 2)), ortho=max(width, tall * 1.15))
    scale_path = render(scene, scale_cam, out / "scale.png", res * 2, res, samples=8)
    scale_img = k.load_image(scale_path)[:, :, :3].copy()
    ortho_w = max(width, tall * 1.15)
    for i, (name, y, s) in enumerate([("HAMMER", (lo.y + hi.y) / 2, hi - lo)] + placed):
        px = int(((mid_y - y) / ortho_w + .5) * scale_img.shape[1])     # screen right is -Y from -X
        k.label(scale_img, name, min(max(4, px - len(name) * 15), scale_img.shape[1] - len(name) * 30 - 4),
                scale_img.shape[0] - (44 if i % 2 == 0 else 90), 5)
    padded = np.full((scale_img.shape[1], scale_img.shape[1], 3), 214, np.uint8)
    top = (padded.shape[0] - scale_img.shape[0]) // 2
    padded[top:top + scale_img.shape[0]] = scale_img

    tiles = [(f"{n} {'ortho' if n in ('front', 'side', 'top') else ''}".strip(), k.load_image(p)) for n, p in shots.items()]
    tiles.append(("hotbar view 96/48/32 px", icon_composite(icon_path, 420)))
    tiles.append(("scale vs current tools (side)", padded))
    order = ["front ortho", "side ortho", "top ortho", "three-quarter", "head close-up", "materials (unlit palette)",
             "hotbar view 96/48/32 px", "scale vs current tools (side)"]
    tiles.sort(key=lambda t: order.index(t[0]))
    dims = rep["dimensions"]
    sheet(tiles, HERE / "repair-hammer-sheet.png",
          f"REPAIR HAMMER  {dims[0]:.2f} X {dims[1]:.2f} X {dims[2]:.2f} STUDS  {rep['triangles']} TRIS  1 MESH")
    scene.camera = three
    return hero


# --------------------------------------------------------------------------

def main():
    opts = bc.flags()
    bc.reset_scene()
    scene = bpy.context.scene
    scene.unit_settings.system = "NONE"
    scene["AxisConvention"] = pk.AXIS_CONVENTION
    collection = k.make_collection(STEM)
    rows = palette_rows()
    paths = write_atlases(rows)
    material = make_material(paths)
    pm = PaintedMesh(OBJECT_NAME, collection)
    build(pm)
    obj, shift = make_object(pm, collection, material)
    bpy.context.view_layer.update()
    rep = k.object_report([obj])
    rep["objects"][0]["matrix_world"] = [list(r) for r in obj.matrix_world]
    lo, hi = rep["bounds_min"], rep["bounds_max"]
    rep.update({
        "axis_convention": pk.AXIS_CONVENTION, "units": "studs", "MODEL_SCALE": 1.0,
        "origin": "centre of the bounding box's bottom (pommel end)",
        "dimensions_roblox_xyz": [rep["dimensions"][0], rep["dimensions"][2], rep["dimensions"][1]],
        "head_centre_y": round(sum(CHEEK_Y) / 2 + shift.y, 4), "head_centre_z": round(HEAD_Z + shift.z, 4),
        "material": MATERIAL_NAME, "atlas": {"grid": GRID, "size_px": TEX, "uv_island_fraction_of_cell": .30,
                                              "files": {name: p.name for name, p in paths.items()}},
        "palette_cells": rows, "triangles_by_paint": paint_counts(obj),
        "sharp_edge_degrees": SHARP_DEGREES, "plate_paint": PLATE_PAINT,
        "source_sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in (HERE / "build.py", KIT / "poi_kit.py", FAMILY_PALETTE)},
    })
    print("MESH REPORT", json.dumps({key: rep[key] for key in ("object_count", "triangles", "dimensions", "bounds_min", "bounds_max")}), flush=True)
    print("PAINT", json.dumps(rep["triangles_by_paint"]), flush=True)
    assert rep["object_count"] == 1
    assert rep["triangles"] <= MAX_TRIANGLES, rep["triangles"]
    assert rep["objects"][0]["zero_area_triangles"] == 0, rep["objects"][0]["zero_area_triangles"]
    assert abs(lo[2]) < 1e-6 and abs(lo[0] + hi[0]) < 1e-5 and abs(lo[1] + hi[1]) < 1e-5, (lo, hi)
    k.write_json(HERE / "mesh-report.json", rep)
    k.write_json(HERE / "markers.json", markers(shift, rep))
    if not opts["geometry_only"]:
        renders(obj, rep, paths, opts["quick"])
    if not opts["no_export"]:
        rep["export_roundtrip"] = export(obj)
        k.write_json(HERE / "mesh-report.json", rep)
    print(f"{STEM} BUILD COMPLETE", flush=True)


if __name__ == "__main__":
    main()
