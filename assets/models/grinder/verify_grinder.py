"""Audit the finished artifacts without starting Blender or editing the model."""
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
FAMILY = HERE.parent / "shield-generator"
VIEWS = ("front", "back", "left", "right", "top", "three-quarter")


def read(name):
    return json.loads((HERE / name).read_text(encoding="utf8"))


def near(a, b, tolerance=2e-4):
    return len(a) == len(b) and all(abs(x-y) <= tolerance for x, y in zip(a, b))


def overlaps(a, b):
    return all(
        abs(a["center_studs"][i] - b["center_studs"][i])
        < (a["size_studs"][i] + b["size_studs"][i]) / 2 - 1e-6
        for i in range(3)
    )


mesh, compare, pivots, markers, palette = map(
    read, ("mesh-report.json", "compare.json", "pivots.json", "markers.json", "palette.json")
)
objects = {row["name"]: row for row in mesh["objects"]}
floor = objects["Runtime_RSP_Hopper_DarkRubber"]
required = [
    "build_grinder.py", "run_grinder.py", "kit_grinder.py", "Grinder.blend",
    "Grinder.fbx", "Grinder.glb", "grinder-three-quarter.png", "grinder-sheet.png",
    "compare.json", "anim-check.png", "palette.json", "pivots.json", "markers.json",
    "mesh-report.json", "reference-parts.md", "README.md",
    *["compare-" + view + ".png" for view in VIEWS],
]
checks = {
    "required_files_present": all((HERE / name).is_file() and (HERE / name).stat().st_size > 0
                                  for name in required),
    "triangle_budget": mesh["triangles"] <= 12000,
    "width_9": abs(mesh["dimensions"][0] - 9) < 1e-4,
    "nothing_below_ground": mesh["bounds_min"][2] >= -1e-6,
    "object_count": len(objects) == mesh["object_count"],
    "prefix_contract": all(name.startswith("GRN_") or name == floor["name"] for name in objects),
    "one_material_per_object": all(len(row["materials"]) == 1 for row in objects.values()),
    "no_zero_area_triangles": all(row["zero_area_triangles"] == 0 for row in objects.values()),
    "runtime_floor_clean_box": floor["vertices"] == 8 and floor["triangles"] == 12,
    "runtime_floor_dimensions": near(
        [b-a for a, b in zip(floor["bounds_min"], floor["bounds_max"])],
        mesh["hopper_floor"]["size_studs"]),
    "runtime_floor_origin": near(floor["origin"], mesh["hopper_floor"]["center_studs"]),
    "runtime_floor_axis_aligned": all(
        abs(floor["matrix_world"][row][col] - (1 if row == col else 0)) < 1e-6
        for row in range(3) for col in range(3)),
    "hitbox_bottom_at_floor_top": abs(
        markers["VisualHitbox"]["center_studs"][2]
        - markers["VisualHitbox"]["size_studs"][2] / 2
        - mesh["hopper_floor"]["top_z_studs"]) < 1e-6,
    "collision_boxes_leave_intake_open": not any(
        overlaps(markers["VisualHitbox"], box) for box in markers["Collision"]),
    "root_ground_center": markers["Root"]["position_studs"] == [0, 0, 0],
    "no_new_palette_colours": palette["materials"] == {},
    "all_rest_pose_checks": all(mesh["rest_pose_checks"].values()),
    "fbx_roundtrip": all(mesh["export_roundtrips"]["fbx"]["checks"].values()),
    "glb_roundtrip": all(mesh["export_roundtrips"]["glb"]["checks"].values()),
    "four_rendered_demo_frames": len(pivots["rendered_animation_demo"]) == 4,
    "demo_stationary_pivots": pivots["demo_pivots_stationary"],
    "compare_source_matches_mesh_source": compare["source_sha256"] == mesh["source_sha256"],
    "no_cropped_comparison_renders": all(compare["views"][v]["render_not_clipped"] for v in VIEWS),
}
for name, digest in mesh["source_sha256"].items():
    path = FAMILY / name if name in ("gen_kit.py", "palette.json") else HERE / name
    checks["source_hash_" + name] = hashlib.sha256(path.read_bytes()).hexdigest() == digest
for label, group in pivots["animation_groups"].items():
    checks[label + "_shared_pivot"] = all(
        near(objects[name]["origin"], group["pivot_studs"]) for name in group["objects"])
    checks[label + "_local_X_axle"] = group["rotation_axis_local"] == "X" and all(
        near([objects[name]["matrix_world"][i][0] for i in range(3)], [1, 0, 0])
        for name in group["objects"])
checks["rollers_counter_rotate"] = (
    pivots["animation_groups"]["Top"]["direction"] == 1
    and pivots["animation_groups"]["Bottom"]["direction"] == -1
)
for frame in pivots["rendered_animation_demo"]:
    for label, rows in frame["rollers"].items():
        group = pivots["animation_groups"][label]
        checks[f"frame_{frame['frame']}_{label}_pivot"] = all(
            near(row["pivot"], group["pivot_studs"]) for row in rows)
        checks[f"frame_{frame['frame']}_{label}_group_angle"] = math.isclose(
            rows[0]["angle_degrees"], rows[1]["angle_degrees"], abs_tol=1e-5)

images = {}
for name in required:
    if name.endswith(".png"):
        header = (HERE / name).read_bytes()[:24]
        checks["valid_png_" + name] = header[:8] == b"\x89PNG\r\n\x1a\n"
        images[name] = list(struct.unpack(">II", header[16:24]))

result = {
    "technical_contract_pass": all(checks.values()),
    "exact_reference_match": compare["exact_reference_match"],
    "all_views_pass_0_92": compare["all_views_pass_0_92"],
    "unmodified_MK1_all_views_pass_0_92": all(
        compare["raw_MK1_views"][v]["passes_0_92"] for v in VIEWS),
    "checks": checks,
    "silhouette_iou": {v: compare["views"][v]["silhouette_iou"] for v in VIEWS},
    "raw_MK1_iou": {v: compare["raw_MK1_views"][v]["silhouette_iou"] for v in VIEWS},
    "images": images,
    "artifact_sha256": {
        name: hashlib.sha256((HERE / name).read_bytes()).hexdigest() for name in required
    },
    "reference_sha256_at_audit": {
        "view-" + view + ".png": hashlib.sha256(
            (HERE.parent.parent / "concepts" / "grinder-2026-10-19" / ("view-" + view + ".png"))
            .read_bytes()).hexdigest() for view in VIEWS
    },
}
(HERE / "artifact-audit.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf8")
print(json.dumps({key: result[key] for key in (
    "technical_contract_pass", "exact_reference_match", "all_views_pass_0_92", "silhouette_iou"
)}, indent=2))
if not result["technical_contract_pass"]:
    print("FAILED TECHNICAL CHECKS", [name for name, passed in checks.items() if not passed])
    raise SystemExit(1)
if not result["all_views_pass_0_92"] or not result["unmodified_MK1_all_views_pass_0_92"]:
    print("VISUAL ACCEPTANCE FAILED: required 0.92 per view is not satisfied.")
    raise SystemExit(2)
