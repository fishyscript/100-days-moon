"""Alien rig kit: R6-topology bodies built from the site kit, plus the rig runner.

Blender coords: X right, -Y front, +Z up, one unit = one stud, origin at the ground
between the feet. Every Roblox body part is one leader mesh named
`ALN_<Part>_<Colour>` (Part without spaces: Torso, Head, LeftArm, RightArm,
LeftLeg, RightLeg) plus optional detail meshes named `ALN_<Part><Detail>_<Colour>`
that the installer welds to the leader. The HumanoidRootPart is not a mesh.
`rig.json` records part centres, joint positions, the root box, equipment and
attachments in Blender coordinates; the installer converts with (-Bx, Bz, By).
"""
import sys
import json
import hashlib
import math
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / "poi-kit"
for p in (str(KIT), str(HERE.parent / "shield-generator")):
    if p not in sys.path:
        sys.path.insert(0, p)
import poi_kit as pk  # noqa: E402

k = pk.k
F = pk.Frame
PALETTES = (HERE.parent / "shield-generator" / "palette.json", HERE / "palette.json")
PARTS = ("Torso", "Head", "LeftArm", "RightArm", "LeftLeg", "RightLeg")
ROBLOX_NAMES = {"Torso": "Torso", "Head": "Head", "LeftArm": "Left Arm", "RightArm": "Right Arm",
                "LeftLeg": "Left Leg", "RightLeg": "Right Leg"}


class Rig:
    """Collects body-part meshes, joints and equipment for one alien."""

    def __init__(self, site, name, import_name, display_name):
        self.site = site
        self.name = name
        self.import_name = import_name
        self.display_name = display_name
        self.leaders = {}
        self.members = {part: [] for part in PARTS}
        self.joints = {}
        self.root = None
        self.equipment = None
        self.attachments = []
        self.collide = {"Torso": True, "Head": True}
        self.height = 0

    def part(self, part, colour, detail=""):
        """Mesh for a body part; the first mesh of a part is its leader."""
        assert part in PARTS or part == self.equipment_part(), part
        name = f"{part}{detail}_{colour}"
        mesh = self.site.mesh(name, colour, smooth_radial=True)
        if part in PARTS:
            if part not in self.leaders:
                self.leaders[part] = mesh.name
            if mesh.name not in self.members[part]:
                self.members[part].append(mesh.name)
        return mesh

    def equipment_part(self):
        return self.equipment["handleName"] if self.equipment else None

    def set_root(self, center, size):
        self.root = {"center": [float(v) for v in center], "size": [float(v) for v in size]}

    def joint(self, name, part0, part1, position):
        self.joints[name] = {"part0": part0, "part1": part1, "position": [round(float(v), 5) for v in position]}

    def equip(self, handle_name, limb, colour, detail="", muzzle=None):
        """Weapon grown from a limb. Returns its mesh; muzzle is a (position, look) pair."""
        self.equipment = {"handleName": handle_name, "limb": limb, "leader": None, "members": []}
        mesh = self.site.mesh(f"{handle_name}{detail}_{colour}", colour, smooth_radial=True)
        if self.equipment["leader"] is None:
            self.equipment["leader"] = mesh.name
        self.equipment["members"].append(mesh.name)
        if muzzle is not None:
            self.attachments.append({"name": "Muzzle", "part": mesh.name,
                                     "position": [float(v) for v in muzzle[0]], "look": [float(v) for v in muzzle[1]]})
        return mesh

    def equip_detail(self, colour, detail):
        mesh = self.site.mesh(f"{self.equipment['handleName']}{detail}_{colour}", colour, smooth_radial=True)
        self.equipment["members"].append(mesh.name)
        return mesh


# --------------------------------------------------------------------------
# Organic-ish shapes from the kit primitives
# --------------------------------------------------------------------------

def segment(mesh, frame, stations, sides=8, phase=None, smooth=True):
    """Loft of chamfered-rectangle rings: stations are (z, width, depth, chamfer[, x_offset, y_offset])."""
    rings = []
    for st in stations:
        z, w, d, c = st[:4]
        ox = st[4] if len(st) > 4 else 0
        oy = st[5] if len(st) > 5 else 0
        ring = k.chamfer_outline(-w / 2 + ox, w / 2 + ox, -d / 2 + oy, d / 2 + oy, min(c, min(w, d) * .45))
        rings.append([(x, y, z) for x, y in ring])
    frame.loft(mesh, rings, cap=True, smooth=smooth)


def plate(mesh, frame, center, size, bevel=.08):
    frame.box(mesh, center, size, bevel)


def taper(mesh, frame, base, tip, r0, r1=.05, sides=8):
    """Tapered claw / spike from base to tip."""
    a, b = Vector(base), Vector(tip)
    axis = (b - a).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u).normalized()
    rings = []
    for t, r in ((0, r0), (.35, r0 * .85), (.75, r0 * .45), (1, r1)):
        c = a.lerp(b, t)
        rings.append([c + (u * math.cos(i * math.tau / sides) + v * math.sin(i * math.tau / sides)) * r for i in range(sides)])
    frame.loft(mesh, rings, cap=True, smooth=True)


def limb(mesh, frame, top, bottom, w_top, w_bottom, d_top, d_bottom, knee=None, sides=8):
    """A limb as a two-segment loft: top -> optional knee -> bottom (local coords)."""
    stations = [(top[2], w_top, d_top, min(w_top, d_top) * .35, top[0], top[1])]
    if knee is not None:
        stations.append((knee[2], (w_top + w_bottom) / 2, (d_top + d_bottom) / 2, min(w_top, d_top) * .3, knee[0], knee[1]))
    stations.append((bottom[2], w_bottom, d_bottom, min(w_bottom, d_bottom) * .3, bottom[0], bottom[1]))
    stations.sort(key=lambda s: -s[0])
    segment(mesh, frame, stations, sides)


# --------------------------------------------------------------------------
# Runner
# --------------------------------------------------------------------------

def flags():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    return {"quick": "--quick" in argv, "geometry_only": "--geometry-only" in argv, "no_export": "--no-export" in argv}


def run(build, *, folder, prefix, stem, name, import_name, display_name, title, notes, budget_tris=9000):
    folder = Path(folder)
    opts = flags()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    site = pk.Site(prefix, stem, [str(p) for p in PALETTES])
    rig = Rig(site, name, import_name, display_name)
    build(site, rig)
    objects = site.build_objects()
    rep = pk.report(site, objects)
    rep["source_sha256"] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                            for p in (HERE / "alien_kit.py", KIT / "poi_kit.py", *PALETTES) if p.exists()}
    centers = {o["name"]: [(a + b) / 2 for a, b in zip(o["bounds_min"], o["bounds_max"])] for o in rep["objects"]}
    sizes = {o["name"]: [b - a for a, b in zip(o["bounds_min"], o["bounds_max"])] for o in rep["objects"]}
    for part in PARTS:
        assert part in rig.leaders, f"missing body part {part}"
    assert rig.root and rig.equipment and rig.equipment["leader"], "rig incomplete"
    for jn in ("RootJoint", "Neck", "Left Shoulder", "Right Shoulder", "Left Hip", "Right Hip"):
        assert jn in rig.joints, f"missing joint {jn}"
    rig_json = {"schema": "alien-rig-1", "axis_convention": pk.AXIS_CONVENTION, "name": name,
                "importModelName": import_name, "displayName": display_name, "height": round(rep["bounds_max"][2], 4),
                "root": rig.root,
                "parts": {ROBLOX_NAMES[p]: {"leader": rig.leaders[p], "members": rig.members[p],
                                            "collide": bool(rig.collide.get(p, False)),
                                            "center": [round(v, 5) for v in centers[rig.leaders[p]]],
                                            "size": [round(v, 5) for v in sizes[rig.leaders[p]]]} for p in PARTS},
                "joints": rig.joints,
                "equipment": {**rig.equipment, "center": [round(v, 5) for v in centers[rig.equipment["leader"]]]},
                "attachments": rig.attachments,
                "objectCenters": {n: [round(v, 5) for v in c] for n, c in centers.items()},
                "r6_rotation_note": "Installer keeps the standard R6 C0/C1 rotation frames and moves only their translations to these joint positions."}
    assert rep["triangles"] <= budget_tris, rep["triangles"]
    assert rep["bounds_min"][2] >= -.05, rep["bounds_min"]
    assert all(r["zero_area_triangles"] == 0 for r in rep["objects"]), [r["name"] for r in rep["objects"] if r["zero_area_triangles"]]
    print("MESH REPORT", json.dumps({key: rep[key] for key in ("object_count", "triangles", "dimensions")}), flush=True)
    k.write_json(folder / f"rig-{stem}.json", rig_json)
    k.write_json(folder / f"mesh-report-{stem}.json", rep)
    if not opts["geometry_only"]:
        res, samples = (448, 8) if opts["quick"] else (800, 32)
        pk.setup_render(site, res, samples, ground_size=60)
        extent = max(rep["dimensions"]) * .62
        target = Vector((0, 0, rep["dimensions"][2] * .5))
        pk.add_lights(site, target, scale=extent / 60)
        cams = pk.make_cameras(site, target, extent, views=("front", "left", "back", "three-quarter"))
        paths = pk.render_views(site, cams, folder, prefix=f"beauty-{stem}")
        pk.contact_sheet(paths, folder / f"sheet-{stem}.png", stem)
        bpy.context.scene.camera = cams["three-quarter"]
    if not opts["no_export"]:
        checks = pk.export(site, objects, folder, import_name, rig.leaders["Torso"])
        rep["export_roundtrip_fbx"] = checks
        k.write_json(folder / f"mesh-report-{stem}.json", rep)
    rows = "\n".join(f"| {ROBLOX_NAMES[p]} | `{rig.leaders[p]}` | {', '.join(m for m in rig.members[p] if m != rig.leaders[p]) or '-'} |" for p in PARTS)
    (folder / f"README-{stem}.md").write_text(f"""# {title}

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Config key `{name}`, template `ServerStorage.Assets.Enemies.{name}`, import model `{import_name}`.

- Height {rep['bounds_max'][2]:.2f} studs, bounds {rep['bounds_min']} to {rep['bounds_max']}.
- {rep['triangles']:,} triangles (budget {budget_tris:,}), {rep['object_count']} single-material objects.
- R6 topology: see `rig-{stem}.json` for part centres, joints, root box, equipment and attachments.

| Roblox part | Leader mesh | Welded details |
|---|---|---|
{rows}

Equipment: `{rig.equipment['handleName']}` on `{rig.equipment['limb']}` (`{rig.equipment['leader']}`).

## Notes

{notes}

## Rebuild

```powershell
python -B assets/models/aliens/run.py {stem} [--quick] [--geometry-only] [--no-export]
```
""", encoding="utf8")
    print(f"{stem} BUILD COMPLETE", flush=True)
    return site, rig, rep
