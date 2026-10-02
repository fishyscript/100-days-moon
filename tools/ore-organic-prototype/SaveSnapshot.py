"""Persist the nine Studio-normalized organic ore prototypes outside production.

Input is a captured JSON object with schemaVersion=1, sourceBundleSha256,
and nine entries of {name, instance}. Each instance is a Model tree using
Name/ClassName/Properties/Children and root primaryPartPath="GameplayCollider".
The property encoding matches chunk4-serialize-snapshot.py. Capture models
before gallery placement, or normalize their CFrames back to local foot Y=0.

Usage: python tools/ore-organic-prototype/SaveSnapshot.py SNAPSHOT.json
       python tools/ore-organic-prototype/SaveSnapshot.py SNAPSHOT.json --verify-only
"""

import argparse
import collections
import copy
import hashlib
import importlib.util
import json
import math
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SERIALIZER_PATH = ROOT / "tools/terrain-rework/chunk4-serialize-snapshot.py"
MANIFEST_PATH = ROOT / "assets/models/lunar-ores/organic-v4/manifest.json"
OUTPUT = ROOT / "assets/models/lunar-ores/organic-v4/native-prototype"
COLLIDER_TOLERANCE_STUDS = 0.01
VISUAL_NAMES = {"HostRock", "MineralNear", "MineralFar"}
EMISSIVE_PROPERTIES = {"EmissiveMaskContent", "EmissiveStrength", "EmissiveTint"}


def load_serializer():
    # This helper reuses the established RBXMX encoding and round-trip checker.
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("chunk4_snapshot_serializer", SERIALIZER_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def attribute_value(model, name, kind):
    attributes = model.get("Properties", {}).get("Attributes", {})
    value = attributes.get(name)
    assert isinstance(value, dict) and set(value) == {kind}, (model["Name"], name, value)
    return value[kind]


def one_child(model, name, class_name):
    children = [child for child in model.get("Children", [])
                if child.get("Name") == name and child.get("ClassName") == class_name]
    assert len(children) == 1, (model["Name"], name, class_name, len(children))
    return children[0]


def validate_emissive(properties, label, serializer):
    present = EMISSIVE_PROPERTIES.intersection(properties)
    assert not present or present == EMISSIVE_PROPERTIES, (label, "incomplete emissive properties", present)
    if not present:
        return
    uri = properties["EmissiveMaskContent"]
    strength = properties["EmissiveStrength"]
    tint = properties["EmissiveTint"]
    assert isinstance(uri, str) and (not uri or serializer.ASSET_ID.fullmatch(uri)), (label, "emissive mask", uri)
    assert isinstance(strength, (int, float)) and not isinstance(strength, bool)
    assert math.isfinite(strength) and strength >= 0, (label, "emissive strength", strength)
    assert isinstance(tint, list) and len(tint) == 3, (label, "emissive tint", tint)
    assert all(isinstance(value, (int, float)) and not isinstance(value, bool)
               and math.isfinite(value) and 0 <= value <= 1 for value in tint), (label, "emissive tint", tint)


def validate_source(entry, manifest_entry, serializer):
    name = entry["name"]
    source = entry["instance"]
    assert source["Name"] == name and source["ClassName"] == "Model", name
    assert source.get("primaryPartPath") == "GameplayCollider", (name, "primaryPartPath")
    assert attribute_value(source, "LunarResourceId", "String") == manifest_entry["resource"], name
    assert attribute_value(source, "LunarResourceForm", "String") == manifest_entry["stage"], name
    assert attribute_value(source, "OreRevealReady", "Bool") is True, name

    collider = one_child(source, "GameplayCollider", "Part")
    collider_props = collider["Properties"]
    size = collider_props["Size"]
    expected_size = manifest_entry["studioColliderXYZ"]
    assert len(size) == len(expected_size) == 3, (name, "collider size")
    assert all(math.isfinite(value) and value > 0 for value in size), (name, "collider size finite")
    assert max(abs(actual - expected) for actual, expected in zip(size, expected_size)) <= COLLIDER_TOLERANCE_STUDS, (
        name, "collider size drift", size, expected_size)
    assert collider_props.get("Transparency") == 1, (name, "collider transparency")
    assert collider_props.get("CanCollide") is True and collider_props.get("CanQuery") is True, name
    collider_frame = collider_props["CFrame"]
    assert len(collider_frame) == 12 and all(math.isfinite(value) for value in collider_frame), name
    assert abs(collider_frame[0]) <= COLLIDER_TOLERANCE_STUDS, (name, "local collider X")
    assert abs(collider_frame[1] - size[1] / 2) <= COLLIDER_TOLERANCE_STUDS, (name, "local collider foot")
    assert abs(collider_frame[2]) <= COLLIDER_TOLERANCE_STUDS, (name, "local collider Z")

    for visual_name in VISUAL_NAMES:
        visual = one_child(source, visual_name, "MeshPart")
        props = visual["Properties"]
        initial_size = props.get("InitialSize")
        assert isinstance(initial_size, list) and len(initial_size) == 3 and all(
            isinstance(axis, (int, float)) and not isinstance(axis, bool)
            and math.isfinite(axis) and axis > 0 for axis in initial_size
        ), (name, visual_name, "missing or invalid InitialSize")
        assert props.get("CanCollide") is False and props.get("CanQuery") is False, (name, visual_name)
        assert props.get("Color") == [1, 1, 1], (name, visual_name, "MeshPart tint")
        appearance = one_child(visual, "SurfaceAppearance", "SurfaceAppearance")
        appearance_props = appearance["Properties"]
        validate_emissive(appearance_props, (name, visual_name), serializer)
        assert appearance_props.get("Color") == [1, 1, 1], (name, visual_name, "PBR tint")
        assert appearance_props.get("MetalnessMap", "") == "", (name, visual_name, "metalness")
        if visual_name != "HostRock":
            assert attribute_value(visual, "OreRevealMineral", "Bool") is True, (name, visual_name)
            expected_layer = "Near" if visual_name == "MineralNear" else "Far"
            assert attribute_value(visual, "OreRevealLayer", "String") == expected_layer, (name, visual_name)

    descendants = list(serializer.descendants(source))
    assert len([node for node in descendants if node["ClassName"] == "Part"]) == 1, name
    assert not any(node["ClassName"] in ("Script", "LocalScript", "ModuleScript") for node in descendants), name
    return serializer.validate_native_ids(source, "ore")


def cleaned_for_rojo(source, serializer):
    cleaned = serializer.sanitize(source)
    omitted_defaults = 0
    for node in serializer.descendants(cleaned):
        properties = node.get("Properties", {})
        # Rojo elides the empty default instead of emitting a MaterialVariant XML property.
        if properties.get("MaterialVariant") == "":
            del properties["MaterialVariant"]
            omitted_defaults += 1
    return cleaned, omitted_defaults


def verify_xml(source, cleaned, xml_file, serializer):
    root = ET.parse(xml_file).getroot()
    items = root.findall("Item")
    assert len(items) == 1, (source["Name"], "RBXMX root count")
    stats = collections.Counter()
    legacy = copy.deepcopy(cleaned)
    for node in serializer.descendants(legacy):
        if node["ClassName"] == "SurfaceAppearance":
            for key in EMISSIVE_PROPERTIES:
                node["Properties"].pop(key, None)
    serializer.verify_node(legacy, items[0], stats, source["Name"])
    verify_emissive_xml(cleaned, items[0], serializer, stats, source["Name"])
    props = {prop.get("name"): prop for prop in items[0].find("Properties")}
    colliders = [child for child in items[0].findall("Item")
                 if child.get("class") == "Part" and serializer.xml_name(child) == "GameplayCollider"]
    assert len(colliders) == 1, (source["Name"], "direct collider")
    assert props["PrimaryPart"].text == colliders[0].get("referent"), (source["Name"], "PrimaryPart Ref")
    stats["primaryPartRefs"] += 1
    return stats


def verify_emissive_xml(source, item, serializer, stats, path):
    if source["ClassName"] == "SurfaceAppearance":
        values = source.get("Properties", {})
        if EMISSIVE_PROPERTIES.intersection(values):
            assert EMISSIVE_PROPERTIES.issubset(values), (path, "incomplete emissive properties")
            props = {prop.get("name"): prop for prop in item.find("Properties")}
            mask = props["EmissiveMaskContent"]
            strength = props["EmissiveStrength"]
            tint = props["EmissiveTint"]
            assert mask.tag == "Content" and (mask.findtext("uri") or "") == values["EmissiveMaskContent"], path
            assert strength.tag in ("float", "double") and math.isclose(
                float(strength.text), values["EmissiveStrength"], rel_tol=2e-5, abs_tol=2e-5), path
            assert tint.tag == "Color3", path
            actual_tint = [float(tint.find(channel).text) for channel in ("R", "G", "B")]
            serializer.compare(actual_tint, values["EmissiveTint"], path + ".EmissiveTint")
            stats["properties"] += 3
    children = {(serializer.xml_name(child), child.get("class")): child for child in item.findall("Item")}
    for child in source.get("Children", []):
        key = child["Name"], child["ClassName"]
        verify_emissive_xml(child, children[key], serializer, stats, path + "/" + child["Name"])


def build_xml(cleaned, name, directory, serializer):
    json_file = directory / f"{name}.model.json"
    project_file = directory / f"{name}.project.json"
    xml_file = directory / f"{name}.rbxmx"
    json_file.write_text(json.dumps(cleaned, indent=2) + "\n", encoding="utf-8")
    project_file.write_text(json.dumps({"name": name, "tree": {"$path": json_file.name}}, indent=2) + "\n",
                            encoding="utf-8")
    build = subprocess.run(["rojo", "build", str(project_file), "--output", str(xml_file)],
                           capture_output=True, text=True, check=False)
    assert build.returncode == 0, (name, build.stdout, build.stderr)
    serializer.patch_primary_part(xml_file, "GameplayCollider")
    return json_file, xml_file


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--verify-only", action="store_true", help="Check saved leaves without changing them")
    args = parser.parse_args()
    snapshot_path = args.snapshot.resolve()
    assert snapshot_path.is_file(), snapshot_path
    snapshot_bytes = snapshot_path.read_bytes()
    snapshot = json.loads(snapshot_bytes)
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    expected = {entry["templateName"]: entry for entry in manifest["templates"]}
    assert len(expected) == 9, "Organic manifest must contain exactly nine templates"
    assert snapshot.get("schemaVersion") == 1, "Unsupported snapshot schema"
    assert snapshot.get("sourceBundleSha256") == manifest["combinedGlbSha256"], "V4 bundle SHA mismatch"
    entries = snapshot.get("entries")
    assert isinstance(entries, list) and len(entries) == 9, "Snapshot must contain nine entries"
    by_name = {entry["name"]: entry for entry in entries}
    assert len(by_name) == 9 and set(by_name) == set(expected), "Snapshot model names differ from V4 manifest"

    serializer = load_serializer()
    prepared = []
    native_ids = set()
    omitted_defaults = 0
    # Validate every source before writing any output file.
    for name in sorted(expected):
        entry = by_name[name]
        ids = validate_source(entry, expected[name], serializer)
        cleaned, omitted = cleaned_for_rojo(entry["instance"], serializer)
        omitted_defaults += omitted
        native_ids.update(ids)
        prepared.append((name, entry["instance"], cleaned, ids))

    total = collections.Counter()
    models = []
    if args.verify_only:
        assert OUTPUT.is_dir(), OUTPUT
        for name, source, cleaned, ids in prepared:
            json_file = OUTPUT / f"{name}.model.json"
            xml_file = OUTPUT / f"{name}.rbxmx"
            assert json.loads(json_file.read_text(encoding="utf-8")) == cleaned, (name, "model JSON drift")
            stats = verify_xml(source, cleaned, xml_file, serializer)
            total.update(stats)
            models.append({"name": name, "modelJson": json_file.name, "rbxmx": xml_file.name,
                           "nativeMeshAndMapIdCount": len(ids), "instances": stats["instances"],
                           "propertiesVerified": stats["properties"]})
    else:
        with tempfile.TemporaryDirectory(prefix="organic-v4-native-") as temp_name:
            temp = Path(temp_name)
            staged = []
            for name, source, cleaned, ids in prepared:
                directory = temp / name
                directory.mkdir()
                json_file, xml_file = build_xml(cleaned, name, directory, serializer)
                stats = verify_xml(source, cleaned, xml_file, serializer)
                total.update(stats)
                staged.append((name, json_file, xml_file))
                models.append({"name": name, "modelJson": json_file.name, "rbxmx": xml_file.name,
                               "nativeMeshAndMapIdCount": len(ids), "instances": stats["instances"],
                               "propertiesVerified": stats["properties"]})
            OUTPUT.mkdir(parents=True, exist_ok=True)
            for name, json_file, xml_file in staged:
                shutil.copy2(json_file, OUTPUT / json_file.name)
                shutil.copy2(xml_file, OUTPUT / xml_file.name)

    report = {"status": "PASS", "snapshotSha256": hashlib.sha256(snapshot_bytes).hexdigest(),
              "sourceBundleSha256": snapshot["sourceBundleSha256"], "modelCount": len(models),
              "nativeDistinctIds": len(native_ids), "instances": total["instances"],
              "propertiesVerified": total["properties"], "enumLabelsValidatedByRojo": total["enums"],
              "primaryPartRefsVerified": total["primaryPartRefs"], "models": models,
              "emptyMaterialVariantDefaultsOmitted": omitted_defaults,
              "productionMapped": False}
    if args.verify_only:
        assert json.loads((OUTPUT / "verification.json").read_text(encoding="utf-8")) == report, "verification drift"
    else:
        (OUTPUT / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"PASS {len(models)} prototype Models; {total['instances']} instances; "
          f"{total['properties']} properties; {total['primaryPartRefs']} PrimaryPart refs")


if __name__ == "__main__":
    main()
