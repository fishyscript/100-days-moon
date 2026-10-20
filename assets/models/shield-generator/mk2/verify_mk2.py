"""Independent saved-asset checks, including component counts and flap clearance."""
import sys
sys.dont_write_bytecode = True
import importlib.util
import json
import os
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
if importlib.util.find_spec("bpy") is None:
    env = os.environ.copy()
    runtime = HERE / ".runtime"
    for key, sub in {
        "BLENDER_USER_RESOURCES": "", "BLENDER_USER_CONFIG": "config",
        "BLENDER_USER_SCRIPTS": "scripts", "BLENDER_USER_EXTENSIONS": "extensions",
        "TEMP": "temp", "TMP": "temp", "TMPDIR": "temp",
    }.items():
        env[key] = str(runtime / sub)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    command = [
        r"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe",
        "--factory-startup", "--background", "--threads", "2",
        "--python-exit-code", "1", "--python", str(Path(__file__).resolve()),
    ]
    with (HERE / "verification.log").open("w", encoding="utf8") as log:
        result = subprocess.run(command, env=env, cwd=HERE, stdout=log, stderr=subprocess.STDOUT)
    print((HERE / "verification.log").read_text())
    sys.exit(result.returncode)

import math
import bpy
import numpy as np
from mathutils import Matrix, Vector
sys.path.insert(0, str(HERE.parent))
import gen_kit as k

bpy.ops.wm.open_mainfile(filepath=str(HERE / "Shield_Generator_MK2.blend"))
bpy.context.view_layer.update()
objects = list(bpy.data.collections["MK2"].objects)
report = k.object_report(objects)
pivots = json.loads((HERE / "pivots.json").read_text())
comparison = json.loads((HERE / "compare.json").read_text())
recorded = json.loads((HERE / "mesh-report.json").read_text())

def components(obj):
    remaining = set(range(len(obj.data.vertices)))
    neighbors = {i:set() for i in remaining}
    for edge in obj.data.edges:
        a,b = edge.vertices
        neighbors[a].add(b); neighbors[b].add(a)
    count = 0
    while remaining:
        count += 1
        stack = [remaining.pop()]
        while stack:
            for b in neighbors[stack.pop()] & remaining:
                remaining.remove(b); stack.append(b)
    return count

component_expectations = {
    "GEN_SafetyRails_Yellow": 4, "GEN_CoreCollars_Metal": 4,
    "GEN_Hoses_Charcoal": 2, "GEN_HoseCollars_Metal": 4,
    "GEN_FootBolts_Yellow": 4, "GEN_VentSlots_Recess": 11,
    "GEN_Anim_Core_Neon": 1, "GEN_Anim_IntakeFlap_Charcoal": 1,
}
actual_components = {n:components(bpy.data.objects[n]) for n in component_expectations}
centering = {}
for record in pivots["objects"]:
    name = record["name"]
    obj = bpy.data.objects[name]
    if name.endswith("_Neon"):
        vertices = np.array([v.co[:] for v in obj.data.vertices])
        centering[name] = float(np.max(np.abs(vertices.min(0)+vertices.max(0))))

flap = bpy.data.objects["GEN_Anim_IntakeFlap_Charcoal"]
plinth_top = max((bpy.data.objects["GEN_Plinth_Charcoal"].matrix_world @ v.co).z
                  for v in bpy.data.objects["GEN_Plinth_Charcoal"].data.vertices)
clearance = []
for degrees in range(26):
    matrix = flap.matrix_world @ Matrix.Rotation(math.radians(degrees),4,"X")
    minimum = min((matrix @ v.co).z for v in flap.data.vertices)
    clearance.append(minimum-plinth_top)

palette = json.loads((HERE.parent / "palette.json").read_text())["materials"]
colors = {}
for name,p in palette.items():
    material = bpy.data.materials.get(p["RobloxMaterial"]+"_"+name)
    if material:
        colors[material.name] = material["sRGBHex"] == p["srgb_hex"]

deck_hits = []
for x in (-1.8, 0.0, 1.8):
    for y in (1.55, 1.75, 1.90):
        hit, location, _, _, obj, _ = bpy.context.scene.ray_cast(
            bpy.context.evaluated_depsgraph_get(),
            Vector((x, y, 4.2)), Vector((0, 0, -1)), distance=.3)
        deck_hits.append(bool(hit and obj.name == "GEN_Shoulders_Sage"
                              and abs(location.z - 4.01) < 1e-5))

checks = {
    "height_9_67": abs(report["dimensions"][2]-9.67)<1e-5,
    "ground_zero": abs(report["bounds_min"][2])<1e-6,
    "mesh_budget": report["triangles"]<=10000,
    "report_matches_mesh": report["triangles"]==recorded["triangles"] and report["object_count"]==recorded["object_count"],
    "single_material": all(len(o.data.materials)==1 for o in objects),
    "GEN_names": all(o.name.startswith("GEN_") for o in objects),
    "component_counts": actual_components == component_expectations,
    "rear_deck_closed": all(deck_hits),
    "core_axis_up": np.allclose(bpy.data.objects["GEN_Anim_Core_Neon"].matrix_world.to_3x3().col[2],(0,0,1),atol=1e-6),
    "pulse_origins_centered": all(v<1e-5 for v in centering.values()),
    "flap_pivot_back_edge": abs(max(v.co.y for v in flap.data.vertices))<1e-6,
    "flap_clear_of_plinth_0_to_25": min(clearance)>0,
    "palette_inherited_exactly": all(colors.values()),
    "no_actions": len(bpy.data.actions)==0,
    "no_animation": all(o.animation_data is None for o in objects),
    "no_material_animation": all(m.node_tree is None or m.node_tree.animation_data is None for m in bpy.data.materials),
    "no_modifiers": all(len(o.modifiers)==0 for o in objects),
    "rest_matrices": all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"]),
    "six_views_pass": len(comparison["views"])==6 and all(v["passes_0_92"] for v in comparison["views"].values()),
    "comparison_sources_match_export": comparison["source_sha256"]==recorded["source_sha256"],
    "default_final_render": recorded["build_parameters"]=={"resolution":1000,"samples":48,"denoising":True},
    "roundtrips_pass": all(all(r["checks"].values()) for r in recorded["export_roundtrips"].values()),
    "no_textures": all(not any(n.type=="TEX_IMAGE" for n in m.node_tree.nodes) for m in bpy.data.materials if m.node_tree),
}
result = {
    "checks":checks, "components":actual_components,
    "neon_centering_error_studs":centering,
    "minimum_flap_clearance_above_plinth_studs":min(clearance),
    "dimensions":report["dimensions"], "triangles":report["triangles"],
    "object_count":report["object_count"], "palette":colors,
    "limitations":"Offline Blender verification; no Roblox Studio import or runtime test.",
}
k.write_json(HERE / "verification.json",result)
print(json.dumps(result,indent=2))
assert all(checks.values()), {n:v for n,v in checks.items() if not v}
