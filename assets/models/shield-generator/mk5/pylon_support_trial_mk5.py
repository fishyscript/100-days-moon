"""Preview physical corner supports before the final export."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
here = Path(__file__).resolve().parent
sys.argv += ["--quick", "--low-memory"]
source = (here / "build_mk5.py").read_text(encoding="utf8").split('if "--camera-sweep" in sys.argv:')[0]
pads = '''
for px, py in ((-7.55,-7.55),(7.55,-7.55),(7.55,7.55),(-7.55,7.55)):
    square_loft(plinth, px, py, [(0,1.45,1.45,.44),(.45,1.45,1.45,.44),
                                (.55,1.35,1.35,.40),(.94,1.30,1.30,.38),
                                (1.01,1.26,1.26,.37)])
'''
if "# Full-depth corner seats" not in source:
    source = source.replace('body = part("Body_Sage", "Sage")', pads + '\nbody = part("Body_Sage", "Sage")')
exec(compile(source, str(here / "build_mk5.py"), "exec"))
scene.render.resolution_x = scene.render.resolution_y = 1000
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.cycles.use_adaptive_sampling = True
scene.cycles.adaptive_threshold = .1
scene.cycles.adaptive_min_samples = 8
scene.render.threads_mode = "FIXED"
scene.render.threads = 1
output = HERE / "iteration" / "pylon-support-trial"
output.mkdir(exist_ok=True)
render("three-quarter", output / "render.png")
result = compare_notes(REF / "view-three-quarter.png", output / "render.png",
                       output / "compare.png", "PYLON SUPPORT")
k.write_json(output / "result.json", result)
print("PYLON SUPPORT", json.dumps(result), flush=True)
