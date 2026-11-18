"""Build POI V4 Studio commands from Blender metadata; no Studio access."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from typing import Any

from model_install_common import convert_axis, convert_bounds, generate_commands, palette_material, vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SCRIPTS = ("install_pois", "verify_pois", "restore_pois")
SITES = (
    ("crashed-cargo-lander", "CrashedCargoLander"),
    ("abandoned-drill-site", "AbandonedDrillSite"),
    ("rover-convoy-wreck", "RoverConvoyWreck"),
    ("crimson-impact-anomaly", "CrimsonImpactAnomaly"),
    ("buried-research-habitat", "BuriedResearchHabitat"),
    ("broken-ridge-relay", "BrokenRidgeRelay"),
    ("broken-mass-driver", "BrokenMassDriver"),
    ("crimson-containment-site", "CrimsonContainmentSite"),
    # Phase 1 exploration content (docs/assets/crashed-probe.md), 2026-11-18.
    ("crashed-probe", "CrashedProbe"),
)
REQUIRED_SOCKETS = ("Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns", "AstronautSpawns", "OreRegions")
OPTIONAL_SOCKETS = ("NarrativeProps", "GameplaySockets")


def finite(value: Any) -> float:
    if isinstance(value, bool) or not isinstance(value, (float, int)) or not math.isfinite(value):
        raise ValueError(f"Expected finite number: {value!r}")
    return float(value)


def name(value: Any) -> str:
    if not isinstance(value, str) or not value or any(ord(c) < 32 for c in value):
        raise ValueError(f"Invalid instance name: {value!r}")
    return value


def entries(value: Any, label: str) -> list[dict[str, Any]]:
    if not isinstance(value, list) or any(not isinstance(item, dict) for item in value):
        raise ValueError(f"{label}: expected an array of objects")
    names = [name(item["name"]) for item in value]
    if len(set(names)) != len(names):
        raise ValueError(f"{label}: duplicate names")
    return value


def names_in(value: Any, objects: dict[str, Any], label: str) -> list[str]:
    if not isinstance(value, list) or any(not isinstance(n, str) or n not in objects for n in value):
        raise ValueError(f"{label}: unknown object names")
    if len(set(value)) != len(value):
        raise ValueError(f"{label}: duplicate object names")
    return value


def digest(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


def hashes(repo: Path, snapshot: dict[Path, bytes]) -> dict[str, str]:
    return {p.relative_to(repo).as_posix(): hashlib.sha256(data).hexdigest()
            for p, data in sorted(snapshot.items())}


def read_contract(text: str) -> dict[str, str]:
    # Deliberately scoped: other config tables also have TAG keys.
    text = re.sub(r"--[^\n]*", "", text)
    matches = re.findall(r'\bPOI_VISUALS\s*=\s*\{\s*CRIMSON_PULSE\s*=\s*\{([^{}]*)\}', text, re.S)
    tags = re.findall(r'\bTAG\s*=\s*"([^"\\]+)"', matches[0]) if len(matches) == 1 else []
    if len(tags) != 1 or not tags[0]:
        raise ValueError("Missing/ambiguous POI_VISUALS.CRIMSON_PULSE.TAG")
    return {"crimsonTag": tags[0]}


def convert_box(entry: dict[str, Any]) -> dict[str, Any]:
    size = vector(entry["size"])
    if any(v <= 0 for v in size):
        raise ValueError(f"{entry['name']}: collision size must be positive")
    optional = entry.get("optionalCave", False)
    if type(optional) is not bool:
        raise ValueError(f"{entry['name']}: optionalCave must be boolean")
    # A=(-Bx,Bz,By) maps Blender Z yaw to Roblox Y yaw with the same sign.
    # pitch_degrees is the authored box-local X pitch AFTER yaw, per the marker contract.
    return {"name": name(entry["name"]), "center": convert_axis(entry["center"]),
            "size": [abs(v) for v in convert_axis(size)],
            "yawDegrees": finite(entry.get("yaw_degrees", 0)),
            "pitchDegrees": finite(entry.get("pitch_degrees", 0)), "optionalCave": optional}


def build_site(repo: Path, slug: str, poi_id: str, palette: dict[str, Any],
               contract: dict[str, str], snapshot: dict[Path, bytes]) -> dict[str, Any]:
    directory = repo / "assets/models/poi-v4" / slug
    for filename in ("markers.json", "mesh-report.json", "README.md"):
        path = directory / filename
        snapshot[path] = path.read_bytes()
    markers = json.loads(snapshot[directory / "markers.json"].decode("utf-8-sig"))
    report = json.loads(snapshot[directory / "mesh-report.json"].decode("utf-8-sig"))
    if markers.get("schema") != "poi-markers-1":
        raise ValueError("Unknown markers schema (expected poi-markers-1)")
    if markers["poiId"] != poi_id or markers["variantId"] != "V3":
        raise ValueError("Markers must match the site's POIId and V3 variant")
    for data in (markers, report):
        if data is markers or "axis_convention" in data:
            convention = data.get("axis_convention", "").lower()
            if not all(token in convention for token in ("right +x", "front -y", "up +z")):
                raise ValueError("Unknown Blender axis convention")
        if data.get("units", "studs") != "studs" or finite(data.get("MODEL_SCALE", 1)) != 1:
            raise ValueError("Metadata must use studs, MODEL_SCALE=1")
    footprint = markers["footprint"]
    if not isinstance(footprint, list) or len(footprint) != 2:
        raise ValueError("Expected footprint [width, depth]")
    footprint = [finite(v) for v in footprint]
    if min(footprint) <= 0:
        raise ValueError("Footprint dimensions must be positive")
    objects = []
    for entry in entries(report["objects"], "mesh-report.objects"):
        if not isinstance(entry["materials"], list) or len(entry["materials"]) != 1:
            raise ValueError(f"{entry['name']}: expected one palette material")
        if type(entry["triangles"]) is not int or entry["triangles"] <= 0:
            raise ValueError(f"{entry['name']}: invalid triangles")
        objects.append({"name": entry["name"], "triangles": entry["triangles"],
                        **palette_material(entry["materials"][0], palette),
                        "bounds": convert_bounds(entry["bounds_min"], entry["bounds_max"]),
                        "tags": [contract["crimsonTag"]] if entry["name"].endswith("CenterVein_Crimson") else []})
    if not objects or type(report["object_count"]) is not int or report["object_count"] != len(objects):
        raise ValueError("Empty or miscounted objects")
    if type(report["triangles"]) is not int or report["triangles"] != sum(o["triangles"] for o in objects):
        raise ValueError("Wrong triangle total")
    by_name = {o["name"]: o for o in objects}
    if "OptionalCave" in by_name:
        raise ValueError("Art name conflicts with OptionalCave folder")
    optional = names_in(markers.get("optionalCaveObjects", []), by_name, "optionalCaveObjects")
    neon = names_in(markers.get("neon", []), by_name, "neon")
    if any(by_name[n]["material"] != "Neon" for n in neon):
        raise ValueError("Neon marker list disagrees with palette material")
    collisions = [convert_box(box) for box in entries(markers["collision"], "collision")]
    if not collisions or any(box["name"] == "OptionalCave" for box in collisions):
        raise ValueError("Empty collision list or reserved collision name")
    raw_sockets = markers["sockets"]
    if not isinstance(raw_sockets, dict) or set(raw_sockets) - set(REQUIRED_SOCKETS + OPTIONAL_SOCKETS):
        raise ValueError("Unexpected socket folders")
    if not set(REQUIRED_SOCKETS) <= raw_sockets.keys():
        raise ValueError("Missing required socket folders")
    sockets = {folder: [
        {"name": item["name"], "position": convert_axis(item["position"]),
         "yawDegrees": finite(item.get("yaw_degrees", 0))}
        for item in entries(raw_sockets.get(folder, []), f"sockets.{folder}")
    ] for folder in REQUIRED_SOCKETS + OPTIONAL_SOCKETS}
    fbx = directory / f"{poi_id}.fbx"
    if fbx.is_file():
        snapshot[fbx] = fbx.read_bytes()
    site = {"slug": slug, "poiId": poi_id, "variantId": "V3", "name": f"{poi_id}_V3",
            "importModelName": poi_id, "sourceFBX": fbx.relative_to(repo).as_posix(),
            "fbxExists": fbx.is_file(), "footprint": footprint, "objects": objects,
            "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
            "triangles": report["triangles"], "collision": collisions, "sockets": sockets,
            "optionalCaveObjects": optional, "neon": neon, "sourceHashes": hashes(repo, snapshot)}
    site["specId"] = digest(site)
    return site


def build_spec(repo: Path = REPO, only: set[str] | None = None) -> dict[str, Any]:
    config = repo / "src/shared/Config/GameConfig.luau"
    shared = {config: config.read_bytes()}
    contract = read_contract(shared[config].decode("utf-8-sig"))
    palette: dict[str, Any] = {}
    for path in (repo / "assets/models/shield-generator/palette.json", repo / "assets/models/poi-v4/palette.json"):
        shared[path] = path.read_bytes()
        palette.update(json.loads(shared[path].decode("utf-8-sig"))["materials"])
    snapshot = dict(shared)
    sites, missing = [], []
    for slug, poi_id in SITES:
        if only is not None and slug not in only:
            print(f"{poi_id}: not selected; skipped")
            continue
        directory = repo / "assets/models/poi-v4" / slug
        absent = [filename for filename in ("markers.json", "mesh-report.json", "README.md")
                  if not (directory / filename).is_file()]
        if absent:
            missing.append({"poiId": poi_id, "name": f"{poi_id}_V3", "slug": slug, "missingFiles": absent})
            print(f"{poi_id}: MISSING {', '.join(absent)}; skipped")
            continue
        site_snapshot = dict(shared)
        try:
            site = build_site(repo, slug, poi_id, palette, contract, site_snapshot)
        except (KeyError, TypeError, AttributeError, ValueError) as exc:
            raise ValueError(f"{poi_id}: invalid metadata: {exc}") from exc
        snapshot.update(site_snapshot)
        sites.append(site)
        print(f"{poi_id}: {len(site['objects'])} objects, {site['triangles']} triangles, "
              f"{len(site['collision'])} colliders, {sum(map(len, site['sockets'].values()))} sockets; "
              f"FBX {'present' if site['fbxExists'] else 'MISSING'}")
    if any(p.read_bytes() != content for p, content in snapshot.items()):
        raise ValueError("Source changed during generation; wait for asset job, then rebuild")
    spec = {"schemaVersion": 1, "placeId": 114300851838412, "coordinateConversion": "(-Bx, Bz, By)",
            "contract": contract, "sites": sites, "missingSites": missing,
            "siteNames": [f"{poi_id}_V3" for _, poi_id in SITES], "sourceHashes": hashes(repo, snapshot)}
    spec["specId"] = digest(spec)
    return spec


def generate(spec: dict[str, Any], destination: Path = HERE, chunk_bytes: int = 150_000) -> list[str]:
    return generate_commands(spec, destination, chunk_bytes, target="pois", scripts=SCRIPTS,
                             common_name="poi_install_common.luau", spec_name="poi-install-spec.json",
                             prefix="poi_", loader_prefix="POIInstallSpec_")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chunk-bytes", type=int, default=150_000)
    parser.add_argument("--only", help="comma-separated site slugs for a partial (dry-run) spec")
    args = parser.parse_args()
    spec = build_spec(only=set(args.only.split(",")) if args.only else None)
    files = generate(spec, chunk_bytes=args.chunk_bytes)
    print(f"Wrote {len(spec['sites'])} sites + {len(files)} commands; see out/manifest.json commands.")


if __name__ == "__main__":
    main()
