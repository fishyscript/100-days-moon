"""Low-cost master-led platform and housing proportions."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
here = Path(__file__).resolve().parent
sys.argv += ["--quick", "--low-memory"]
original = (here / "build_mk5.py").read_text(encoding="utf8").split('if "--camera-sweep" in sys.argv:')[0]
results = []
for scale in (.86, .90, .94):
    inserted = f'''
for name in depth_scaled:
    meshes[name].v = [(x*{scale},y*{scale},z) for x,y,z in meshes[name].v]
    if name in motions:
        p,axes,motion=motions[name]
        motions[name]=((p[0]*{scale},p[1]*{scale},p[2]),axes,motion)
'''
    source = original.replace("objects=[]", inserted + "\nobjects=[]")
    exec(compile(source, str(here / "build_mk5.py"), "exec"))
    scene.render.resolution_x = scene.render.resolution_y = 400
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 1
    output = HERE / "iteration" / "proportion-trials"
    output.mkdir(exist_ok=True)
    for view in ("three-quarter", "front"):
        name = f"s{scale}-{view}"
        render(view, output / (name + ".png"))
        result = compare_notes(REF / f"view-{view}.png", output / (name + ".png"),
                               output / (name + "-compare.png"), name)
        results.append({"lower_scale": scale, "view": view, **result})
k.write_json(output / "results.json", results)
print("PROPORTION TRIALS", json.dumps(results), flush=True)
