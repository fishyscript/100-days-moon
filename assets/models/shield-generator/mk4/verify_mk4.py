"""Read final MK4 deliverables and write a bounded offline verification record."""
import hashlib
import json
import struct
from pathlib import Path

HERE = Path(__file__).resolve().parent
VIEWS = ("front", "back", "left", "right", "top", "three-quarter")


def read_json(name):
    return json.loads((HERE / name).read_text(encoding="utf8"))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


mesh = read_json("mesh-report.json")
comparison = read_json("compare.json")
pivots = read_json("pivots.json")
checks = {}
checks["triangle_budget"] = mesh["triangles"] <= 14000
checks["height_and_ground"] = (
    abs(mesh["dimensions"][2] - 12.15) < 1e-5 and mesh["bounds_min"][2] >= 0
)
checks["single_material_meshes"] = all(
    row["name"].startswith("GEN_") and len(row["materials"]) == 1
    for row in mesh["objects"]
)
checks["fresh_source_hashes"] = all(
    sha((HERE / name) if (HERE / name).exists() else (HERE.parent / name)) == digest
    for name, digest in mesh["source_sha256"].items()
)
checks["comparisons_from_same_source"] = (
    comparison["source_sha256"] == mesh["source_sha256"]
)
checks["final_render_quality"] = all(
    data["resolution"] == 1000 and data["samples"] == 48 and data["denoising"]
    for data in (mesh["build_parameters"], comparison["build_parameters"])
)
checks["fbx_reimport"] = all(mesh["export_roundtrips"]["fbx"]["checks"].values())
checks["glb_reimport"] = all(mesh["export_roundtrips"]["glb"]["checks"].values())
checks["saved_rest_pose"] = all(mesh["rest_pose_checks"].values())
checks["demo_four_frames"] = [
    row["frame"] for row in pivots["rendered_animation_demo"]
] == [1, 9, 17, 25]
checks["all_twenty_moving_objects_in_demo"] = all(
    set(row["objects"]) == {p["name"] for p in pivots["objects"]}
    and len(row["objects"]) == 20
    for row in pivots["rendered_animation_demo"]
)
checks["ring_pair_demo_samples_clear"] = mesh["ring_to_ring_clearance"]["all_samples_clear"]
checks["ring_fork_demo_samples_clear"] = mesh["ring_to_fork_sampled_clearance"]["all_samples_clear"]
checks["ring_static_demo_samples_clear"] = mesh["ring_to_static_sampled_clearance"]["all_samples_clear"]
checks["core_static_continuous_clearance"] = mesh["core_to_static_clearance"]["minimum_clearance_studs"] > 0
checks["core_fork_sampled_clearance"] = mesh["core_to_fork_sampled_clearance"]["minimum_clearance_studs"] > 0
checks["intake_flap_samples_clear"] = mesh["intake_flap_clearance"]["all_samples_clear"]
checks["ring_core_continuous_clearance"] = all(
    row["minimum_clearance_studs"] > 0
    for row in mesh["ring_to_core_clearance"].values()
)
checks["original_animation_groups_preserved"] = pivots["groups"] == read_json("fix-pass-before/pivots.json")["groups"]
checks["original_object_names_preserved"] = {
    row["name"] for row in mesh["objects"]
} == {row["name"] for row in read_json("fix-pass-before/mesh-report.json")["objects"]}
checks["baseline_comparison_preserved"] = comparison["baseline_views"] == read_json("fix-pass-before/compare.json")["views"]
checks["shared_files_unchanged_this_fix_pass"] = all(
    sha(Path(row["Path"])).upper() == row["Hash"]
    for row in read_json("fix-pass-protected-hashes.json")
)
expected_ring_angles = [n / 4 for n in range(73)]
checks["ring_sample_angles_and_counts"] = all(
    [s["ring_degrees"] for s in mesh[key]["samples"]] == expected_ring_angles
    for key in ("ring_to_ring_clearance", "ring_to_fork_sampled_clearance", "ring_to_static_sampled_clearance")
)
checks["fork_sample_angles_and_counts"] = all(
    len(mesh[key]["samples"]) == 73
    and all(abs(s["fork_degrees"] - n / 72 * 10) < 1e-8
            for n, s in enumerate(mesh[key]["samples"]))
    for key in ("ring_to_fork_sampled_clearance", "core_to_fork_sampled_clearance")
)
checks["flap_sample_angles_and_counts"] = [
    s["degrees"] for s in mesh["intake_flap_clearance"]["samples"]
] == list(range(21))
checks["sample_clearance_recomputed"] = (
    all(s["triangle_overlap_count"] == 0 for s in mesh["ring_to_ring_clearance"]["samples"])
    and all(not any(s["triangle_overlap_counts"].values()) for key in (
        "ring_to_fork_sampled_clearance", "intake_flap_clearance") for s in mesh[key]["samples"])
    and all(not s["nonzero_triangle_overlap_counts"] for s in mesh["ring_to_static_sampled_clearance"]["samples"])
    and min(min(s["minimum_clearance_studs"].values()) for s in
            mesh["core_to_fork_sampled_clearance"]["samples"]) > 0
    and min(mesh["core_to_static_clearance"]["clearance_by_object"].values()) > 0
)

# Inspect the actual GLB structure independently of Blender's reimport report.
blob = (HERE / "Shield_Generator_MK4.glb").read_bytes()
magic, version, total = struct.unpack_from("<4sII", blob)
length, kind = struct.unpack_from("<II", blob, 12)
assert magic == b"glTF" and version == 2 and total == len(blob) and kind == 0x4E4F534A
gltf = json.loads(blob[20:20 + length])
mesh_nodes = [n for n in gltf["nodes"] if "mesh" in n]
checks["glb_file_mesh_names"] = {n["name"] for n in mesh_nodes} == {
    row["name"] for row in mesh["objects"]
}
glb_triangles = sum(
    gltf["accessors"][p["indices"]]["count"] // 3
    for m in gltf["meshes"] for p in m["primitives"]
)
checks["glb_file_triangle_count"] = glb_triangles == mesh["triangles"]
checks["glb_file_no_animation"] = not gltf.get("animations")
checks["glb_file_one_material_per_mesh"] = all(
    len({p["material"] for p in m["primitives"]}) == 1 for m in gltf["meshes"]
)

required = [
    "build_mk4.py", "run_mk4.py", "kit_mk4.py", "verify_mk4.py",
    "Shield_Generator_MK4.blend", "Shield_Generator_MK4.fbx",
    "Shield_Generator_MK4.glb", "mk4-three-quarter.png", "mk4-sheet.png",
    "compare.json", "pivots.json", "mesh-report.json", "README.md", "anim-check.png",
    "fix-pass-measurements.json", "fix-pass-protected-hashes.json",
    *("compare-" + view + ".png" for view in VIEWS),
    *("mask-" + view + ".png" for view in VIEWS),
    *("render-" + view + ".png" for view in VIEWS),
]
checks["all_required_files_exist"] = all((HERE / name).is_file() for name in required)
image_sizes = {}
for name in required:
    if not name.endswith(".png"):
        continue
    data = (HERE / name).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    image_sizes[name] = list(struct.unpack_from(">II", data, 16))
checks["all_final_source_renders_1000px"] = all(
    image_sizes["render-" + view + ".png"] == [1000, 1000] for view in VIEWS
)
checks["shared_kit_and_palette_unchanged_since_iteration_02"] = all(
    sha(HERE.parent / name) == read_json("iteration-02.json")["source_sha256"][name]
    for name in ("gen_kit.py", "palette.json")
)
record = {
    "scope": "Offline Blender/export/file checks only. No Studio or runtime claims.",
    "checks": checks,
    "technical_checks_pass": all(checks.values()),
    "exact_reference_gate_pass": comparison["all_views_pass_0_92"],
    "exact_reference_match": False,
    "silhouette_iou": {v: comparison["views"][v]["silhouette_iou"] for v in VIEWS},
    "silhouette_iou_before_after": {
        v: [comparison["baseline_views"][v]["silhouette_iou"], comparison["views"][v]["silhouette_iou"]]
        for v in VIEWS
    },
    "bounds_min": mesh["bounds_min"], "bounds_max": mesh["bounds_max"],
    "dimensions": mesh["dimensions"], "triangles": mesh["triangles"],
    "image_sizes": image_sizes,
    "sha256": {name: sha(HERE / name) for name in required},
    "limitations": [
        "The asset does not meet the required all-view 0.92 silhouette gate.",
        "Offset rings use synchronized bounded counter-twist, not unrestricted spin.",
        "Ring/ring, ring/fork, ring/static, core/fork and flap motion clearances are sampled checks.",
        "The adjusted reference classifier differs from the raw MK1 threshold; both results are retained.",
        "The master camera changed from perspective azimuth15/elevation12 to orthographic azimuth24/elevation20. Before/after scores include camera alignment, not geometry alone.",
        "Group members and pivot roles are preserved; coordinates and ring axes were updated for the new geometry.",
        "No new verified MK3 physical brightness comparison or Roblox Neon test.",
    ],
}
(HERE / "verification.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf8")
print(json.dumps({k: record[k] for k in (
    "technical_checks_pass", "exact_reference_gate_pass", "silhouette_iou", "checks"
)}, indent=2))
assert record["technical_checks_pass"], checks
