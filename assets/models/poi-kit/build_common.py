"""Shared build runner for the V4 sites. A site build script calls `run(...)`.

Usage from a site folder's build script (run headless through run_build.py):

    import build_common as bc
    def build(site): ...   # add meshes, colliders and sockets
    bc.run(build, folder=HERE, prefix="CGO", stem="CrashedCargoLander", poi_id=..., ...)
"""
import sys
import json
import hashlib
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import poi_kit as pk  # noqa: E402

PALETTES = (HERE.parent / "shield-generator" / "palette.json", HERE.parent / "poi-v4" / "palette.json")
BASELINE = HERE.parent / "poi-v4" / "socket-baseline-2026-10-21.json"


def flags():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    return {"quick": "--quick" in argv, "geometry_only": "--geometry-only" in argv,
            "no_export": "--no-export" in argv}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0


def run(build, *, folder, prefix, stem, poi_id, variant_id, footprint, title, notes,
        budget_tris=18000, budget_objects=40, budget_colliders=40, extra_report=None,
        run_script="run.py", render_extent=None, render_target=None, active_name=None,
        clearance=1.5, extra_sections=""):
    folder = Path(folder)
    opts = flags()
    reset_scene()
    site = pk.Site(prefix, stem, [str(p) for p in PALETTES])
    site.baseline = BASELINE
    build(site)
    objects = site.build_objects()
    rep = pk.report(site, objects, extra_report)
    rep["source_sha256"] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                            for p in (folder / Path(sys.argv[sys.argv.index("--python") + 1]).name if "--python" in sys.argv else folder / "build.py",
                                      HERE / "poi_kit.py", HERE / "build_common.py", *PALETTES) if p.exists()}
    markers = site.markers(poi_id, variant_id, footprint)
    markers["_run"] = f"assets/models/poi-v4/{folder.name}/{run_script}"
    problems = site.check_sockets(clearance)
    half_w, half_d = footprint[0] / 2 + 10, footprint[1] / 2 + 10
    radius = (footprint[0] ** 2 + footprint[1] ** 2) ** .5 / 2 + 10
    lo, hi = Vector(rep["bounds_min"]), Vector(rep["bounds_max"])
    extent_ok = -half_w - .01 <= lo.x and hi.x <= half_w + .01 and -half_d - .01 <= lo.y and hi.y <= half_d + .01
    for corner in ((lo.x, lo.y), (lo.x, hi.y), (hi.x, lo.y), (hi.x, hi.y)):
        if (corner[0] ** 2 + corner[1] ** 2) ** .5 > radius + .01:
            extent_ok = False
    print("MESH REPORT", json.dumps({key: rep[key] for key in ("object_count", "triangles", "dimensions", "bounds_min", "bounds_max")}), flush=True)
    print("BUDGET DETAIL", json.dumps({r["name"]: r["triangles"] for r in sorted(rep["objects"], key=lambda r: -r["triangles"])[:10]}), flush=True)
    if problems:
        print("SOCKET PROBLEMS", problems, flush=True)
    assert not problems, problems
    assert extent_ok, ("geometry outside footprint apron or placement radius", rep["bounds_min"], rep["bounds_max"])
    assert rep["triangles"] <= budget_tris, rep["triangles"]
    assert rep["object_count"] <= budget_objects, rep["object_count"]
    assert len(site.collision) <= budget_colliders, len(site.collision)
    assert lo.z >= -1.5, rep["bounds_min"]
    assert all(r["zero_area_triangles"] == 0 for r in rep["objects"]), [r["name"] for r in rep["objects"] if r["zero_area_triangles"]]
    assert all(len(o.data.materials) == 1 for o in objects)
    for folder_name in pk.GAMEPLAY_FOLDERS:
        for entry in site.sockets[folder_name]:
            assert abs(entry["position"][0]) <= half_w and abs(entry["position"][1]) <= half_d, entry
    pk.write_json = pk.k.write_json
    pk.k.write_json(folder / "markers.json", markers)
    pk.k.write_json(folder / "mesh-report.json", rep)
    if not opts["geometry_only"]:
        res, samples = (448, 8) if opts["quick"] else (800, 24)
        pk.setup_render(site, res, samples)
        extent = render_extent or max(rep["dimensions"][0], rep["dimensions"][1]) * .62
        target = render_target or ((lo + hi) * .5 - Vector((0, 0, (hi.z - lo.z) * .15)))
        pk.add_lights(site, target, scale=extent / 60)
        cams = pk.make_cameras(site, target, extent)
        paths = pk.render_views(site, cams, folder)
        pk.contact_sheet(paths, folder / "sheet.png", stem)
        bpy.context.scene.camera = cams["three-quarter"]
    if not opts["no_export"]:
        checks = pk.export(site, objects, folder, stem, active_name)
        rep["export_roundtrip_fbx"] = checks
        pk.k.write_json(folder / "mesh-report.json", rep)
    pk.write_readme(folder, title, rep, markers, notes, budget_tris, extra_sections)
    print(f"{stem} BUILD COMPLETE", flush=True)
    return site, rep, markers
