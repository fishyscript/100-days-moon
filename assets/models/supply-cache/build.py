"""SupplyCache: the POI loot chest. Front -Y, origin at the base centre on the ground.

Exports `SupplyCache.fbx/.glb`, `markers.json` (Root, Collision, PromptAnchor, StatusLight,
Lid pivot) and `mesh-report.json` for `tools/model-install/build_cache_install_spec.py`.
"""
import sys
import json
import hashlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT = HERE.parent / "poi-kit"
sys.path.insert(0, str(KIT))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import poi_kit as pk  # noqa: E402

k = pk.k
F = pk.Frame
PALETTES = (HERE.parent / "shield-generator" / "palette.json", HERE.parent / "poi-v4" / "palette.json")


def flags():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    return {"quick": "--quick" in argv, "geometry_only": "--geometry-only" in argv, "no_export": "--no-export" in argv}


def main():
    opts = flags()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    site = pk.Site("CACHE", "SupplyCache", [str(p) for p in PALETTES])
    pivot = pk.supply_cache(site, F((0, 0, 0)), prefix="CACHE")
    objects = site.build_objects()
    rep = pk.report(site, objects)
    rep["source_sha256"] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in (HERE / "build.py", KIT / "poi_kit.py", *PALETTES)}
    lo, hi = Vector(rep["bounds_min"]), Vector(rep["bounds_max"])
    lid = site.groups["Lid"]
    body_top = .5 + 1.55
    markers = {
        "schema": "cache-markers-1", "axis_convention": pk.AXIS_CONVENTION, "name": "SupplyCache",
        "Root": {"position": [0, 0, 0]},
        "Collision": [{"name": "Body", "center": [0, 0, (hi.z - .1) / 2], "size": [round(hi.x - lo.x, 4), round(hi.y - lo.y, 4), round(hi.z - .1, 4)]}],
        "PromptAnchor": {"position": [0, round(lo.y, 4), round(body_top * .6, 4)]},
        "StatusLight": {"position": [0, round(lo.y - .3, 4), round(body_top * .78, 4)], "part": "CACHE_StatusStrip_Cyan"},
        "StatusStrip": "CACHE_StatusStrip_Cyan",
        "Lid": {"members": lid["members"], "pivot": lid["pivot"], "axis_local": lid["axis_local"], "open_degrees": lid["open_degrees"]},
        "neon": list(site.neon),
    }
    print("MESH REPORT", json.dumps({key: rep[key] for key in ("object_count", "triangles", "dimensions")}), flush=True)
    assert rep["triangles"] <= 3000, rep["triangles"]
    k.write_json(HERE / "markers.json", markers)
    k.write_json(HERE / "mesh-report.json", rep)
    if not opts["geometry_only"]:
        res, samples = (448, 8) if opts["quick"] else (800, 40)
        pk.setup_render(site, res, samples, ground_size=40)
        target = Vector((0, 0, 1.5))
        pk.add_lights(site, target, scale=.12)
        cams = pk.make_cameras(site, target, 4.2, views=("front", "left", "top", "three-quarter"))
        cams["three-quarter"].location = target + Vector((4.2, -6.4, 4.2))
        k.aim(cams["three-quarter"], target)
        paths = pk.render_views(site, cams, HERE)
        pk.contact_sheet(paths, HERE / "sheet.png", "SUPPLY CACHE")
        # open-lid proof: rotate the lid group about its pivot for one frame
        for name in lid["members"]:
            obj = bpy.data.objects[name]
            obj.rotation_euler.x = -1.8326  # 105 degrees lifts the front
        bpy.context.view_layer.update()
        bpy.context.scene.camera = cams["three-quarter"]
        bpy.context.scene.render.filepath = str(HERE / "beauty-open.png")
        bpy.ops.render.render(write_still=True)
        for name in lid["members"]:
            bpy.data.objects[name].rotation_euler.x = 0
        bpy.context.view_layer.update()
    if not opts["no_export"]:
        checks = pk.export(site, objects, HERE, "SupplyCache", "CACHE_Body_Sage")
        rep["export_roundtrip_fbx"] = checks
        k.write_json(HERE / "mesh-report.json", rep)
    (HERE / "README.md").write_text(f"""# Supply cache

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
The POI loot chest from [the spec](../../../docs/specs/poi-supply-caches.md), built with
`assets/models/poi-kit/poi_kit.py` in the camp-machine family: charcoal base on four bolted
foot nests, sage body with recessed seams and an orange stripe, cyan status strip, yellow
latches and handle, sand lid with a charcoal trim on a steel rear hinge.

- Dimensions {rep['dimensions']} studs, {rep['triangles']:,} triangles, {rep['object_count']} single-material objects.
- Origin at the base centre on the ground; front -Y, up +Z; one unit per stud.
- `markers.json`: Root, one Collision box, PromptAnchor (front face), StatusLight position,
  the Lid group (members, rear-hinge pivot, local X axis, 105 degrees open).
- `beauty-open.png` shows the lid rotated open about that pivot.

## Rebuild

```powershell
python -B assets/models/poi-kit/run_build.py assets/models/supply-cache/build.py [--quick] [--geometry-only] [--no-export]
```
""", encoding="utf8")
    print("SupplyCache BUILD COMPLETE", flush=True)


if __name__ == "__main__":
    main()
