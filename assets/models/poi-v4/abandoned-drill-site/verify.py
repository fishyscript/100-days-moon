"""Offline artifact/marker and pitched-collider checks; run after the full build."""
import hashlib
import json
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent


def local(box, p):
    x, y, z = (p[i] - box["center"][i] for i in range(3))
    a, b = math.radians(box["yaw_degrees"]), math.radians(box.get("pitch_degrees", 0))
    x, y = math.cos(a) * x + math.sin(a) * y, -math.sin(a) * x + math.cos(a) * y
    return x, math.cos(b) * y + math.sin(b) * z, -math.sin(b) * y + math.cos(b) * z


def inside(box, p):
    return all(abs(v) < box["size"][i] / 2 - .001 for i, v in enumerate(local(box, p)))


def main():
    markers = json.loads((HERE / "markers.json").read_text())
    rep = json.loads((HERE / "mesh-report.json").read_text())
    baseline = json.loads((HERE.parent / "socket-baseline-2026-10-21.json").read_text())[markers["poiId"] + "_V3"]
    checks = []
    for folder, entries in baseline["sockets"].items():
        if folder == "LootSpawns":
            continue
        expected = [{"name": e["name"], "position": [-e["pos"][0], e["pos"][2], e["pos"][1]],
                     "yaw_degrees": e["yawDeg"]} for e in entries]
        assert markers["sockets"][folder] == expected, folder
    checks.append("Every non-loot baseline socket preserved exactly")
    minimum_clearance = {}
    for folder in ("AstronautSpawns", "EnemySpawns", "ConsumableSpawns", "LootSpawns"):
        distances = []
        for entry in markers["sockets"][folder]:
            for box in markers["collision"]:
                q = local(box, entry["position"])
                distance = math.sqrt(sum(max(0, abs(q[i]) - box["size"][i] / 2) ** 2 for i in range(3)))
                assert distance >= 1.499, (folder, entry["name"], box["name"], distance)
                distances.append(distance)
        if distances:
            minimum_clearance[folder] = round(min(distances), 4)
    checks.append("All protected sockets have 1.5 studs of true yaw/pitch OBB clearance")
    assert rep["source_sha256"]["build.py"] == hashlib.sha256((HERE / "build.py").read_bytes()).hexdigest()
    assert all(rep["export_roundtrip_fbx"].values())
    assert rep["triangles"] <= 18000 and rep["object_count"] <= 40 and len(markers["collision"]) <= 40
    assert all(len(o["materials"]) == 1 and o["zero_area_triangles"] == 0 for o in rep["objects"])
    for suffix in ("blend", "fbx", "glb"):
        assert (HERE / (markers["poiId"] + "." + suffix)).stat().st_size > 1000
    for view in ("front", "back", "left", "right", "top", "three-quarter"):
        raw = (HERE / ("beauty-" + view + ".png")).read_bytes()
        assert tuple(int.from_bytes(raw[s:s+4], "big") for s in (16, 20)) == (800, 800)
    assert (HERE / "sheet.png").stat().st_size > 1000
    assert "## Differences from the concept" in (HERE / "README.md").read_text()
    checks.append("Source digest, all exports, FBX roundtrip, budgets and six 800px renders pass")

    # Sample the complete chest footprint plus four studs of approach, with full box pitch.
    loot = markers["sockets"]["LootSpawns"][0]
    yaw = math.radians(loot["yaw_degrees"])
    for x in (-2.2, -1.1, 0, 1.1, 2.2):
        for y in (-5.9, -4.9, -3.9, -2.9, -1.9, -.9, .1, 1, 1.9):
            for z in (.35, 1, 2, 3, 4, 5, 6):
                p = (loot["position"][0] + x * math.cos(yaw) - y * math.sin(yaw),
                     loot["position"][1] + x * math.sin(yaw) + y * math.cos(yaw), z)
                assert not any(inside(b, p) for b in markers["collision"]), ("Cache approach", p)
    checks.append("Cache footprint and four-stud front approach clear in pitched collision geometry")

    if markers["poiId"] == "AbandonedDrillSite":
        cave = [b for b in markers["collision"] if b["optionalCave"]]
        assert len(cave) == 5 and len(markers["optionalCaveObjects"]) == 3
        for x in range(-41, -27):
            for y in (-2.5, 0, 2.5):
                for z in (.5, 3, 5, 7):
                    assert not any(inside(b, (x, y, z)) for b in markers["collision"]), ("Portal path", x, y, z)
        for y in range(-25, -16):
            for x in (-17.5, -15, -12.5):
                for z in (1, 3, 5, 7):
                    assert not any(inside(b, (x, y, z)) for b in markers["collision"]), ("Shelter path", x, y, z)
        checks.append("Five-stud wide cave approach and shelter entrance remain open through seven-stud height")

    result = {"scope": "Offline exports and sampled collision geometry; not Studio, terrain, touch or gameplay proof",
              "poiId": markers["poiId"], "checks": checks, "colliders": len(markers["collision"]),
              "minimum_socket_clearance": minimum_clearance,
              "mesh_report": {k: rep[k] for k in ("object_count", "triangles", "dimensions", "bounds_min", "bounds_max")}}
    (HERE / "verification.json").write_text(json.dumps(result, indent=2) + "\n")
    print("OFFLINE VERIFIED", json.dumps(result))


if __name__ == "__main__":
    main()
