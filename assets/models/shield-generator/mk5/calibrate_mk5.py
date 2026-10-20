"""Small, isolated camera/ring trials; builds no deliverable exports."""
from pathlib import Path
import math
import sys
sys.dont_write_bytecode = True

here = Path(__file__).resolve().parent
sys.argv += ["--quick", "--low-memory"]
source = (here / "build_mk5.py").read_text(encoding="utf8")
source = source.replace("BASE_DEPTH_FACTOR = 1.0", "BASE_DEPTH_FACTOR = 0.68")
source = source.replace(
    '    if "Vent" in name:\n        map_components(m, lambda v,c:',
    '    if "Pylon" in name:\n'
    '        map_components(m, lambda v,c: (v[0], v[1]+math.copysign(7.55,v[1])*(BASE_DEPTH_FACTOR-1), v[2]))\n'
    '    elif "Vent" in name:\n        map_components(m, lambda v,c:',
)
exec(compile(source.split('if "--camera-sweep" in sys.argv:')[0],
             str(here / "build_mk5.py"), "exec"))
scene.render.resolution_x = scene.render.resolution_y = 400
scene.cycles.samples = 4
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = 1
output = HERE / "iteration" / "camera-ring-depth-calibration"
output.mkdir(exist_ok=True)
camera = cameras["three-quarter"]
az, el = map(math.radians, (30, 28))
target = Vector((0, 0, 8))
camera.location = target + Vector((math.sin(az)*math.cos(el),
                                  -math.cos(az)*math.cos(el), math.sin(el))) * 40
k.aim(camera, target)
rings = [o for o in objects if o.name.startswith("GEN_Anim_Ring_")]
rest = {o.name: o.matrix_world.copy() for o in rings}
results = []
for tilt in (0, -10, -15):
    rotation = Matrix.Rotation(math.radians(tilt), 4, Vector((math.cos(az), math.sin(az), 0)))
    for obj in rings:
        matrix = rotation @ rest[obj.name]
        matrix.translation = rest[obj.name].translation
        obj.matrix_world = matrix
    bpy.context.view_layer.update()
    name = f"e28-ring{tilt}"
    render("three-quarter", output / (name + ".png"))
    result = compare_notes(REF / "view-three-quarter.png", output / (name + ".png"),
                           output / (name + "-compare.png"), name)
    results.append({"elevation": 28, "ring_adjustment": tilt, **result})
k.write_json(output / "results.json", results)
print("CALIBRATION", json.dumps(results), flush=True)
