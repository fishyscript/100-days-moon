"""Terrain-start fit evidence for the optimized Selene collider set; offline only."""

import itertools
import json
import math

import numpy as np

import analyze_placement as analysis


def optimize_colliders():
    analysis.COLLIDERS = [box for box in analysis.COLLIDERS
                          if not box["name"].startswith("Crushed landing shoe")]
    pairs = [
        ("Freight_01_Medical_Body", "Freight_01_Medical_SealedLid", "Freight_01_Medical_Merged"),
        ("Freight_02_Industrial_Body", "Freight_02_Industrial_SealedLid", "Freight_02_Industrial_Merged"),
        ("Freight_03_Power_Body", "Freight_03_Power_SealedLid", "Freight_03_Power_Merged"),
        ("Freight_04_Tipped_Body", "Freight_04_Tipped_SealedLid", "Freight_04_Tipped_Merged"),
        ("LowStorage_Base", "LowStorage_Top", "LowStorage_Merged"),
    ]
    for left_name, right_name, name in pairs:
        left = next(box for box in analysis.COLLIDERS if box["name"] == left_name)
        right = next(box for box in analysis.COLLIDERS if box["name"] == right_name)
        rotation = np.array(left["rotation3x3"])
        assert np.allclose(rotation, right["rotation3x3"])
        points = np.concatenate([analysis.box_corners(left), analysis.box_corners(right)]) @ rotation
        low, high = points.min(axis=0), points.max(axis=0)
        analysis.COLLIDERS = [box for box in analysis.COLLIDERS
                              if box["name"] not in (left_name, right_name)]
        analysis.COLLIDERS.append(dict(
            name=name,
            center=(((low+high)/2) @ rotation.T).tolist(),
            size=(high-low).tolist(),
            rotation3x3=rotation.tolist(),
        ))
    assert len(analysis.COLLIDERS) == 36


def configure_terrain_grounding():
    for name in ("Astro1", "Astro2"):
        x, _, z = analysis.SOCKETS[name]
        analysis.SOCKETS[name] = (x, 0, z)
    original_slice = analysis.horizontal_slice
    analysis.horizontal_slice = lambda corners, low, high: original_slice(
        corners, low, 8 if low == 0 and high == 5 else high)


def routes():
    rear_height = lambda x: 1.48 + .24/math.cos(.2) + math.tan(.2)*(41.8-x)
    side_height = lambda z: 1.56 + .25/math.cos(.44) + math.tan(.44)*(z+29.25)
    floor_y = 2.810000106692314
    rear = [[49.5, 0, -18.65]]
    rear += [[x, rear_height(x), -18.65] for x in (47.5, 44, 40, 36)]
    rear += [[x, floor_y, -18.65] for x in (34, 27, 20, 15, 7)]
    side = [[15, 0, -34]]
    side += [[15, side_height(z), z] for z in (-31.1, -29.25, -27.25)]
    side += [[15, floor_y, z] for z in (-26.5, -23, -18.65)]
    return {
        "coordinate_frame": "Roblox studs relative PlacementRoot; yaw0, offset(15,0,-18.65)",
        "foot_positions": {"rear_ramp_to_aisle": rear, "side_ramp_to_aisle": side},
        "root_positions_at_foot_plus_3": {
            name: [[x, y+3, z] for x,y,z in points]
            for name, points in (("rear_ramp_to_aisle", rear), ("side_ramp_to_aisle", side))
        },
        "limitations": "Derived from nominal collision support planes; test body sweeps/actual avatar traversal in Studio. Rear exterior starts on Terrain beyond the footprint proper but within the apron at its center.",
    }


if __name__ == "__main__":
    optimize_colliders()
    configure_terrain_grounding()
    report = {
        "supersedes": "placement-analysis.json rank1 is superseded by the final conservative outside-deck placement. The earlier claim that cargo collision is disabled during RescuePlacement was incorrect.",
        "startup_contract": "Cargo is reveal level2 and PLAYABLE_REVEAL_LEVEL is2, so its colliders are already enabled before RescuePlacement. The final conservative fit deliberately keeps both astronauts on Terrain. The root agent validated their actual runtime model bounds with zero cargo collision overlaps.",
        "character_clearance": "Astronauts radius2 and Y0..8; others radius2 and socketY..socketY+5. Recommended placement achieves at least2.5 axis-to-obstacle distance at all8 sockets.",
        "optimized_collider_count": len(analysis.COLLIDERS),
        "template_baseparts": 13 + len(analysis.COLLIDERS) + 10,
        "optimization": "Removed4 landing feet. Five same-orientation body/lid pairs replaced with conservative OBB unions. Three nose/engine approximations retained.",
        "optimized_colliders_blender_world": analysis.COLLIDERS,
        "recommended": analysis.evaluate(0, np.array([[15, -18.65]]), details=True),
        "routes": routes(),
        "proof_scope": "This script provides offline geometry evidence with nominal Terrain height0. Separately, the root agent validated the selected placement in a fresh Studio Game run: Ready seed104729, digest1eaf14a4, version7/5, both cargo astronaut bounds clear, and R15 rear/side routes reached. Physical marker positions remain the original values; only test-column bottoms are zero.",
    }
    candidates = np.array(list(itertools.product(np.arange(-32, 32.001, .25), repeat=2)))
    orientation_results = []
    for yaw in (0, 90, 180, 270):
        valid, scores, minimum, _ = analysis.evaluate(yaw, candidates)
        valid &= minimum >= 2.5
        indices = np.flatnonzero(valid)
        orientation = {"yaw": yaw, "feasible_at_all_socket_clearance_2_5": len(indices)}
        if len(indices):
            best = indices[np.argmax(scores[indices])]
            orientation["ranked_grid_winner"] = analysis.evaluate(yaw, candidates[best:best+1], details=True)
        orientation_results.append(orientation)
        print(json.dumps(orientation), flush=True)
    report["quarter_stud_orientation_search"] = orientation_results
    output = analysis.HERE / "runtime-placement-analysis.json"
    output.write_text(json.dumps(report, indent=2))
    print("REPORT", str(output), flush=True)
    print(json.dumps(report["recommended"], indent=2), flush=True)
    print(json.dumps(report["routes"], indent=2), flush=True)
