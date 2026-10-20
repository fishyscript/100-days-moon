"""Low-sample physical depth trials; only iteration evidence is written."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
here = Path(__file__).resolve().parent
sys.argv += ["--quick", "--low-memory"]
original = (here / "build_mk5.py").read_text(encoding="utf8").split('if "--camera-sweep" in sys.argv:')[0]
results = []
for depth in (.50, .65, .80):
    source = original.replace("BASE_DEPTH_FACTOR = 1.0", f"BASE_DEPTH_FACTOR = {depth}")
    source = source.replace(
        '    if "Vent" in name:\n        map_components(m, lambda v,c:',
        '    if "Pylon" in name:\n'
        '        map_components(m, lambda v,c: (v[0], v[1]+math.copysign(7.55,v[1])*(BASE_DEPTH_FACTOR-1), v[2]))\n'
        '    elif "Vent" in name:\n        map_components(m, lambda v,c:',
    )
    exec(compile(source, str(here / "build_mk5.py"), "exec"))
    scene.render.resolution_x = scene.render.resolution_y = 400
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 1
    output = HERE / "iteration" / "footprint-trials"
    output.mkdir(exist_ok=True)
    camera = cameras["three-quarter"]
    for elevation in (12, 17, 22):
        az, el = map(math.radians, (30, elevation))
        target = Vector((0, 0, 8))
        camera.location = target + Vector((math.sin(az)*math.cos(el),
                                          -math.cos(az)*math.cos(el), math.sin(el))) * 40
        k.aim(camera, target)
        name = f"d{depth}-e{elevation}"
        render("three-quarter", output / (name + ".png"))
        result = compare_notes(REF / "view-three-quarter.png", output / (name + ".png"),
                               output / (name + "-compare.png"), name)
        results.append({"depth_factor": depth, "elevation": elevation, **result})
results.sort(key=lambda row: row["silhouette_iou"], reverse=True)
k.write_json(output / "results.json", results)
print("FOOTPRINT TRIALS", json.dumps(results), flush=True)
