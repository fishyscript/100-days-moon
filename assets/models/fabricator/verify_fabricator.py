"""Read-only consistency audit of the delivered reports, inputs and exported files."""
import hashlib
import json
from pathlib import Path

HERE=Path(__file__).resolve().parent
report=json.loads((HERE/"mesh-report.json").read_text())
pivots=json.loads((HERE/"pivots.json").read_text())
markers=json.loads((HERE/"markers.json").read_text())
compare=json.loads((HERE/"compare.json").read_text())
checks={}
checks["budget"]=report["triangles"]<=16000
checks["width"]=abs(report["dimensions"][0]-13*report["MODEL_SCALE"])<1e-5
checks["ground"]=report["bounds_min"][2]>=0
checks["single_material"]=all(len(o["materials"])==1 for o in report["objects"])
checks["all_pivots"]={o["name"] for o in report["objects"]}=={o["name"] for o in pivots["objects"]}
checks["roundtrips"]=all(all(r["checks"].values()) for r in report["export_roundtrips"].values())
checks["saved_rest"]=all(report["saved_rest_checks"].values())
checks["source_hashes"]=all(hashlib.sha256((HERE.parent/path).read_bytes()).hexdigest()==value for path,value in report["source_sha256"].items())
checks["artifact_hashes"]=all(hashlib.sha256((HERE/path).read_bytes()).hexdigest()==value for path,value in report["artifact_sha256"].items())
checks["comparison_source"]=compare["source_sha256"]==report["source_sha256"]
checks["hose_endpoints"]=len(pivots["hose_animation_checks"])==25 and max(r["max_endpoint_error_studs"] for r in pivots["hose_animation_checks"])<1e-5
checks["emission_rest"]=all(pivots["poses"]["rest"][g]==1.6 for g,r in pivots["groups"].items() if r["joint_type"]=="emission")
checks["named_pose_limits"]=all(r["joint_limits"][0]<=pivots["poses"][pose][g]<=r["joint_limits"][1]
    for g,r in pivots["groups"].items() for pose in ("rest","craft"))
checks["hover_clearance"]=abs(markers["HoverPart"]["bottom_z"]-markers["HoverPart"]["plate_top_z"]-.3*report["MODEL_SCALE"])<1e-6
required=("build_fabricator.py","run_fabricator.py","kit_fab.py","Fabricator.blend","Fabricator.fbx",
          "Fabricator.glb","fabricator-three-quarter.png","fabricator-sheet.png","compare.json",
          "anim-check.png","pose-compare.png","palette.json","pivots.json","markers.json","mesh-report.json","README.md")
checks["deliverables"]=all((HERE/p).is_file() and (HERE/p).stat().st_size>0 for p in required)
checks["six_comparisons"]=all((HERE/("compare-"+v+".png")).is_file() for v in compare["views"]) and len(compare["views"])==6
before=json.loads((HERE/"before-fixpass"/"pivots.json").read_text())
checks["group_contract"]=set(pivots["groups"])==set(before["groups"]) and all(
    pivots["groups"][g]["parent_group"]==row["parent_group"] and
    pivots["groups"][g]["joint_limits"]==row["joint_limits"] and
    pivots["groups"][g]["joint_type"]==row["joint_type"]
    for g,row in before["groups"].items())
checks["named_plate"]=any(o["name"]=="Runtime_FAB_BuildPlate_LunarSilver" for o in report["objects"])
checks["thick_plate"]=report["plate"]["disc_thickness"]>.20 and report["plate"]["clamps"]==7
checks["plate_marker"]=abs(report["plate"]["top_z"]-markers["HoverPart"]["plate_top_z"])<1e-6
checks["bearing_axes"]=all(r["passes"] for r in report["bearing_axis_checks"].values())
checks["pose_reference"]=pivots["rest_pose_fit"]["reference"].endswith("/view-three-quarter.png")
checks["tools_over_plate"]=all((p[0]**2+(p[1]+.7)**2)**.5<report["plate"]["outer_diameter"]/2 and
    p[2]>report["plate"]["top_z"]+.5 for p in pivots["craft_pose_fit"]["tool_positions_studs"].values())
checks["both_arms_raise"]=all(v>=.30 for v in pivots["craft_pose_fit"]["elbow_lift_studs"].values())
checks["print_head_full_travel"]=report["print_head_slide_clearance"]["passes"]
print(json.dumps({"offline_consistency_checks":checks,
    "technical_pass":all(checks.values()),
    "visual_iou_gate_pass":all(r["passes_0_92"] for r in compare["views"].values()),
    "silhouette_iou":{v:r["silhouette_iou"] for v,r in compare["views"].items()},
    "exact_match":False},indent=2))
raise SystemExit(0 if all(checks.values()) else 1)
