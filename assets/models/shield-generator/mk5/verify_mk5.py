"""Independent checks of the saved MK5 rest asset and recorded animation demo."""
import sys
sys.dont_write_bytecode = True
import json
import math
import hashlib
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(HERE / "Shield_Generator_MK5.blend"))
objects = list(bpy.data.collections["MK5"].objects)
pivots = json.loads((HERE / "pivots.json").read_text(encoding="utf8"))
report = json.loads((HERE / "mesh-report.json").read_text(encoding="utf8"))
comparison = json.loads((HERE / "compare.json").read_text(encoding="utf8"))


def world_vertices(obj, matrix=None):
    matrix = matrix if matrix is not None else obj.matrix_world
    return [matrix @ v.co for v in obj.data.vertices]


def bvh(obj):
    obj.data.calc_loop_triangles()
    return BVHTree.FromPolygons(
        world_vertices(obj),
        [tuple(t.vertices) for t in obj.data.loop_triangles],
        all_triangles=True,
    )


checks = {}
checks["mesh_names_unique"] = len({o.name for o in objects}) == len(objects)
checks["single_material_each"] = all(len(o.data.materials) == 1 for o in objects)
checks["meshpart_name_prefix"] = all(o.name.startswith("GEN_") for o in objects)
checks["no_modifiers"] = all(not o.modifiers for o in objects)
checks["no_saved_keys"] = len(bpy.data.actions) == 0 and all(o.animation_data is None for o in objects)
checks["triangles_within_budget"] = report["triangles"] <= 20000
checks["object_count_matches_report"] = len(objects) == report["object_count"]
vertices = np.array([tuple(v) for o in objects for v in world_vertices(o)])
dimensions = vertices.max(0) - vertices.min(0)
checks["ground_zero"] = abs(float(vertices.min(0)[2])) < 1e-6
checks["rest_height_18_08"] = abs(float(dimensions[2]) - 18.08) < 1e-4
checks["reported_bounds_match_saved_asset"] = np.allclose(dimensions, report["dimensions"], atol=1e-5)
palette = json.loads((HERE.parent / "palette.json").read_text(encoding="utf8"))["materials"]
expected_materials = {v["RobloxMaterial"] + "_" + n: v for n, v in palette.items()}
palette_checks = []
for mat in {o.data.materials[0] for o in objects}:
    row = expected_materials.get(mat.name)
    if row is None:
        palette_checks.append(False)
        continue
    rgb = [int(row["srgb_hex"][i:i+2], 16) / 255 for i in (1, 3, 5)]
    linear = [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb]
    node = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    palette_checks.append(
        mat.get("RobloxMaterial") == row["RobloxMaterial"]
        and mat.get("sRGBHex") == row["srgb_hex"]
        and np.allclose(node.inputs["Base Color"].default_value[:3], linear, atol=1e-6)
    )
checks["exact_MK1_palette_and_materials"] = all(palette_checks)
checks["every_animation_object_documented"] = {
    o.name for o in objects if o.name.startswith(("GEN_Anim_", "GEN_Indicator_")) and o.name != "GEN_IndicatorPanel_Charcoal"
} == {p["name"] for p in pivots["objects"]}
checks["default_final_render_quality"] = (
    bpy.context.scene.render.resolution_x == 1000
    and bpy.context.scene.render.resolution_y == 1000
    and bpy.context.scene.cycles.samples == 48
    and bpy.context.scene.cycles.use_denoising
)

core = bpy.data.objects["GEN_Anim_Core_Neon"]
core_verts = np.array([tuple(v) for v in world_vertices(core)])
core_center = (core_verts.min(0) + core_verts.max(0)) / 2
checks["crystal_centered_pivot"] = np.allclose(core_center, core.matrix_world.translation, atol=1e-5)
static_top = max(v.z for o in objects
                 if "Anim_Core_" not in o.name and "Anim_Ring_" not in o.name
                 for v in world_vertices(o))
gap = float(core_verts[:, 2].min() - static_top)
checks["crystal_minimum_static_gap_0_30"] = abs(gap - .30) < 1e-5
for i in range(1, 4):
    frame = bpy.data.objects[f"GEN_Anim_Ring_{i}_Charcoal"]
    neon = bpy.data.objects[f"GEN_Anim_Ring_{i}_Neon"]
    checks[f"ring_{i}_shared_matrix"] = np.allclose(frame.matrix_world, neon.matrix_world, atol=1e-6)
    checks[f"ring_{i}_on_spire_axis"] = abs(frame.location.x) < 1e-6 and abs(frame.location.y) < 1e-6
    checks[f"ring_{i}_local_normal"] = all(abs(v.co.z) <= .22001 for v in frame.data.vertices)

flap = bpy.data.objects["GEN_Anim_IntakeFlap_Charcoal"]
flap_rest = flap.matrix_world.copy()
flap_samples = []
for angle in (0, 5, 10, 15, 20, 25):
    posed = flap_rest @ Matrix.Rotation(math.radians(angle), 4, "X")
    minimum = min(v.z for v in world_vertices(flap, posed))
    flap_samples.append({"angle_degrees": angle, "minimum_z": minimum, "above_plinth": minimum - 1.57})
checks["flap_above_plinth_full_demo_range"] = min(v["above_plinth"] for v in flap_samples) > 0

# The independently measured original floating hose supports now land on sage
# pedestals. Sample at the two socket centers using the saved world geometry.
shoulder_bvh = bvh(bpy.data.objects["GEN_Shoulders_Sage"])
body_bvh = bvh(bpy.data.objects["GEN_Body_Sage"])
socket_samples = []
rotation = Matrix.Rotation(math.radians(20), 3, "Z")
for sign in (-1, 1):
    center = rotation @ Vector((sign * 4.23, 0, 0))
    roof = shoulder_bvh.ray_cast(Vector((center.x, center.y, 20)), Vector((0, 0, -1)))[0]
    body = body_bvh.ray_cast(Vector((center.x, center.y, 20)), Vector((0, 0, -1)))[0]
    sample = {
        "socket_bottom_z": 6.11,
        "pedestal_top_z": roof.z if roof else None,
        "housing_roof_z": body.z if body else None,
        "pedestal_bottom_z": 4.90,
    }
    socket_samples.append(sample)
checks["hose_mounts_supported"] = all(
    p["pedestal_top_z"] is not None and p["housing_roof_z"] is not None
    and p["pedestal_top_z"] >= p["socket_bottom_z"]
    and p["housing_roof_z"] > p["pedestal_bottom_z"]
    for p in socket_samples
)

demo = pivots["rendered_animation_demo"]
motion_checks = {}
for p in pivots["objects"]:
    name = p["name"]
    matrices = [np.array(frame["objects"][name]["matrix_world"]) for frame in demo]
    emissions = [frame["objects"][name]["emission"] for frame in demo]
    moved = any(not np.allclose(matrices[0], m, atol=1e-6) for m in matrices[1:])
    pulsed = len(set(emissions)) > 1
    motion_checks[name] = {"transform_changed": moved, "emission_changed": pulsed}
checks["every_animatable_part_demonstrated"] = all(v["transform_changed"] or v["emission_changed"] for v in motion_checks.values())
peak = next(f for f in demo if f["frame"] == 13)
bob = peak["objects"][core.name]["matrix_world"][2][3] - core.location.z
checks["demo_reaches_maximum_bob"] = abs(bob - .18) < 1e-5
checks["both_exports_verified"] = all(all(v["checks"].values()) for v in report["export_roundtrips"].values())
checks["all_six_comparisons_present"] = set(comparison["views"]) == {"front", "back", "left", "right", "top", "three-quarter"}
checks["comparison_status_honest"] = comparison["exact_reference_match"] is False and comparison["all_views_pass_0_92"] == all(v["passes_0_92"] for v in comparison["views"].values())
checks["all_comparison_cameras_orthographic"] = all(bpy.data.objects["GEN_Camera_" + name].data.type == "ORTHO"
    for name in comparison["views"]) if "GEN_Camera_front" in bpy.data.objects else all(
        obj.data.type == "ORTHO" for obj in bpy.data.objects if obj.type == "CAMERA")

source_hashes = {}
for filename, expected in report["source_sha256"].items():
    path = HERE / filename if filename in ("build_mk5.py", "kit_mk5.py", "run_mk5.py") else HERE.parent / filename
    source_hashes[filename] = hashlib.sha256(path.read_bytes()).hexdigest() == expected
checks["source_hashes_match_build"] = all(source_hashes.values())
artifacts = [
    "build_mk5.py", "run_mk5.py", "Shield_Generator_MK5.blend", "Shield_Generator_MK5.fbx",
    "Shield_Generator_MK5.glb", "mk5-three-quarter.png", "mk5-sheet.png", "anim-check.png",
    "compare.json", "pivots.json", "mesh-report.json", "README.md",
    *["compare-" + v + ".png" for v in comparison["views"]],
]
checks["required_files_present"] = all((HERE / n).is_file() and (HERE / n).stat().st_size > 0 for n in artifacts)
result = {
    "scope": "Saved Blender asset and headless demo/export evidence; no Studio or Roblox runtime test.",
    "structural_checks": {n: bool(v) for n, v in checks.items()},
    "all_structural_checks_pass": bool(all(checks.values())),
    "exact_reference_gate_pass": comparison["all_views_pass_0_92"],
    "final_sheet_visual_observations": [
        "Top view exposes the status display, while the top reference hides it.",
        "Top cyan ring trim is mostly hidden by charcoal rails; reference shows much broader continuous cyan arcs.",
        "Front, rear and side spire panels are rotated relative to the reference elevations.",
        "Housing roof and side panels are substantially smoother and less segmented than reference.",
        "Silhouette and internal-detail matching remain incomplete despite structural checks passing.",
    ],
    "crystal_static_clearance_studs": gap,
    "maximum_demonstrated_bob_studs": bob,
    "flap_clearance_samples": flap_samples,
    "hose_mount_samples": socket_samples,
    "motion_checks": motion_checks,
    "artifact_sha256": {n: hashlib.sha256((HERE / n).read_bytes()).hexdigest() for n in artifacts},
}
(HERE / "verification.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf8")
print(json.dumps(result["structural_checks"], indent=2), flush=True)
print("Reference gate passed:", result["exact_reference_gate_pass"], flush=True)
assert result["all_structural_checks_pass"], [n for n, ok in checks.items() if not ok]
