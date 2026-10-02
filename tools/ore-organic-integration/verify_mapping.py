"""Verify native organic ore and scenery mappings against saved source contracts."""

import base64
import copy
import hashlib
import importlib.util
import json
import math
import subprocess
import struct
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "default.project.json"
BASELINE = ROOT / ".superpowers/sdd/2026-09-28-ore-native-size-repair/before/default.project.json"
MANIFEST = ROOT / "assets/models/lunar-ores/organic-v4/manifest.json"
SNAPSHOT = ROOT / "assets/models/lunar-ores/organic-v4/native-prototype/source-snapshot.json"
SAVE_SNAPSHOT = ROOT / "tools/ore-organic-prototype/SaveSnapshot.py"
REPORT = ROOT / "assets/models/lunar-ores/organic-v4/runtime-mapping-report.json"
ORE_BASE = "assets/models/lunar-ores/organic-v4"
DECOR_BASE = "assets/models/lunar-rework/organic-boulders/native"
DECOR_SIZES = {
    "Formation_Medium_OrganicBoulder_Broad": (22.22, 15.13, 17.64),
    "Formation_Medium_OrganicBoulder_Compact": (16.32, 15.18, 10.26),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_snapshot_helper():
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("organic_save_snapshot", SAVE_SNAPSHOT)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def keyed_nodes(value, key):
    if isinstance(value, dict):
        if key in value:
            yield value[key]
        for child in value.values():
            yield from keyed_nodes(child, key)
    elif isinstance(value, list):
        for child in value:
            yield from keyed_nodes(child, key)


def only_keyed_node(value, key):
    matches = list(keyed_nodes(value, key))
    assert len(matches) == 1, (key, len(matches))
    return matches[0]


def xml_property(item, key):
    props = [prop for prop in item.find("Properties") if prop.get("name") == key]
    assert len(props) == 1, (item.get("class"), key, len(props))
    return props[0]


def xml_vector(item, key):
    prop = xml_property(item, key)
    assert prop.tag == "Vector3", (key, prop.tag)
    return [float(prop.find(axis).text) for axis in ("X", "Y", "Z")]


def positive_vector(values):
    return len(values) == 3 and all(math.isfinite(value) and value > 0 for value in values)


def verify_saved_attributes(source, item):
    expected = source.get("Properties", {}).get("Attributes", {})
    raw = base64.b64decode(xml_property(item, "AttributesSerialize").text or "")
    for name, typed in expected.items():
        assert len(typed) == 1, (source["Name"], name)
        kind, value = next(iter(typed.items()))
        key = name.encode("utf-8")
        prefix = struct.pack("<I", len(key)) + key
        if kind == "String":
            content = value.encode("utf-8")
            needle = prefix + b"\x02" + struct.pack("<I", len(content)) + content
        elif kind == "Bool":
            needle = prefix + b"\x03" + bytes((int(value),))
        elif kind == "Float64":
            needle = prefix + b"\x06" + struct.pack("<d", value)
        else:
            raise AssertionError((source["Name"], name, kind))
        assert raw.count(needle) == 1, (source["Name"], name, "native attribute drift")
    xml_children = {(xml_property(child, "Name").text, child.get("class")): child
                    for child in item.findall("Item")}
    for child in source.get("Children", []):
        verify_saved_attributes(child, xml_children[(child["Name"], child["ClassName"])])


def build_native_xml(native_file, name, directory):
    project = directory / f"{name}.project.json"
    xml_file = directory / f"{name}.rbxmx"
    project.write_text(json.dumps({"name": name, "tree": {"$path": str(native_file)}}), encoding="utf-8")
    result = subprocess.run(["rojo", "build", str(project), "--output", str(xml_file)],
                            capture_output=True, text=True, check=False)
    assert result.returncode == 0, (name, result.stdout, result.stderr)
    return xml_file


def verify_ore(name, native_file, entry, manifest_entry, helper, serializer, directory):
    source = entry["instance"]
    ids = helper.validate_source(entry, manifest_entry, serializer)
    cleaned, _ = helper.cleaned_for_rojo(source, serializer)
    xml_file = build_native_xml(native_file, name, directory)
    model = ET.parse(xml_file).getroot().find("Item")
    assert model is not None and model.get("class") == "Model", name
    # Native binary serialization calls this hidden property WorldPivotData.
    # The JSON-to-Rojo verifier expects its JSON-facing WorldPivot name.
    native_cleaned = copy.deepcopy(cleaned)
    native_cleaned["Properties"].pop("WorldPivot")
    for node in serializer.descendants(native_cleaned):
        node.get("Properties", {}).pop("Attributes", None)
        assert node.get("Properties", {}).pop("Archivable", True) is True
        assert node.get("Properties", {}).pop("CollisionFidelity", "Default") == "Default"
    pivot = xml_property(model, "WorldPivotData").find("CFrame")
    assert pivot is not None, (name, "WorldPivotData")
    actual_pivot = [float(pivot.find(axis).text) for axis in
                    ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")]
    assert all(math.isfinite(value) for value in actual_pivot), (name, "WorldPivotData")
    # PrimaryPart is GameplayCollider, so Roblox uses that part as the model
    # pivot; a stale serialized gallery WorldPivotData does not place the ore.
    stats = helper.verify_xml(source, native_cleaned, xml_file, serializer)
    verify_saved_attributes(source, model)
    meshes = {}
    for visual_name in ("HostRock", "MineralNear", "MineralFar"):
        matches = [child for child in model.findall("Item") if child.get("class") == "MeshPart"
                   and xml_property(child, "Name").text == visual_name]
        assert len(matches) == 1, (name, visual_name, len(matches))
        mesh = matches[0]
        initial_size = xml_vector(mesh, "InitialSize")
        assert positive_vector(initial_size), (name, visual_name, initial_size)
        visual = next(child for child in source["Children"] if child["Name"] == visual_name)
        props = visual["Properties"]
        appearance = next(child["Properties"] for child in visual["Children"]
                          if child["ClassName"] == "SurfaceAppearance")
        meshes[visual_name] = {"meshId": props["MeshId"], "size": props["Size"],
                               "initialSize": initial_size, "surfaceAppearance": appearance}
    return {"name": name, "path": str(native_file.relative_to(ROOT)).replace("\\", "/"),
            "rbxmSha256": sha(native_file.read_bytes()), "colliderXYZ": manifest_entry["studioColliderXYZ"],
            "nativeMeshAndMapIdCount": len(ids), "verifiedInstances": stats["instances"],
            "verifiedProperties": stats["properties"], "visuals": meshes}


def verify_decor(name, native_file, directory):
    xml_file = build_native_xml(native_file, name, directory)
    root = ET.parse(xml_file).getroot()
    items = root.findall("Item")
    assert len(items) == 1 and items[0].get("class") == "Model", name
    model = items[0]
    assert xml_property(model, "Name").text == name, name
    pivot = xml_property(model, "WorldPivotData")
    assert pivot.tag == "OptionalCoordinateFrame", name
    frame = pivot.find("CFrame")
    assert frame is not None and all(abs(float(frame.find(axis).text)) < 1e-5
                                     for axis in ("X", "Y", "Z")), (name, "ground pivot")
    descendants = list(model.iter("Item"))
    meshes = [item for item in descendants if item.get("class") == "MeshPart"]
    assert len(descendants) == 2 and len(meshes) == 1, (name, "unexpected descendants")
    mesh = meshes[0]
    assert xml_property(mesh, "Name").text == "Bedrock", name
    size = xml_vector(mesh, "size")
    initial_size = xml_vector(mesh, "InitialSize")
    assert positive_vector(size) and positive_vector(initial_size), name
    assert all(abs(a - b) < 0.02 for a, b in zip(size, DECOR_SIZES[name])), (name, size)
    assert xml_property(mesh, "Material").text == "800", (name, "Slate")
    assert xml_property(mesh, "MaterialVariantSerialized").text == "LunarV3_Bedrock", name
    assert math.isclose(float(xml_property(model, "ScaleFactor").text), 3, abs_tol=1e-5), name
    for item in descendants:
        assert item.get("class") not in ("Script", "LocalScript", "ModuleScript", "SurfaceAppearance", "Part")
        assert (xml_property(item, "Tags").text or "") == "", (name, "tags")
        attributes = base64.b64decode(xml_property(item, "AttributesSerialize").text or "")
        assert all(needle not in attributes for needle in
                   (b"OreReveal", b"LunarResource", b"GameplayCollider")), name
    return {"name": name, "path": str(native_file.relative_to(ROOT)).replace("\\", "/"),
            "rbxmSha256": sha(native_file.read_bytes()), "size": size,
            "initialSize": initial_size, "material": "Slate", "materialVariant": "LunarV3_Bedrock",
            "modelScale": 3, "groundPivotXYZ": [0, 0, 0]}


def main():
    baseline_bytes = BASELINE.read_bytes()
    current_bytes = PROJECT.read_bytes()
    before = json.loads(baseline_bytes)
    current = json.loads(current_bytes)
    expected = copy.deepcopy(before)
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    manifest_entries = {entry["templateName"]: entry for entry in manifest["templates"]}
    snapshot = json.loads(SNAPSHOT.read_text(encoding="utf-8"))
    snapshot_entries = {entry["name"]: entry for entry in snapshot["entries"]}
    names = {f"{resource}_Node_{stage}" for resource in ("Coal", "Iron", "Lunacite")
             for stage in ("Large", "Medium", "Small")}
    assert len(manifest_entries) == len(snapshot_entries) == len(names) == 9
    assert set(manifest_entries) == set(snapshot_entries) == names
    assert snapshot["sourceBundleSha256"] == manifest["combinedGlbSha256"]
    helper = load_snapshot_helper()
    serializer = helper.load_serializer()
    replacements = []
    decor = []
    with tempfile.TemporaryDirectory(prefix="organic-ore-mapping-") as temp:
        directory = Path(temp)
        for name in sorted(names):
            old_path = f"{ORE_BASE}/native-prototype/{name}.rbxmx"
            new_path = f"{ORE_BASE}/native-runtime/{name}.rbxm"
            leaf = only_keyed_node(expected, name)
            assert leaf == {"$path": old_path}, (name, leaf)
            leaf["$path"] = new_path
            assert only_keyed_node(current, name) == {"$path": new_path}, name
            native_file = ROOT / new_path
            assert native_file.is_file(), native_file
            verified = verify_ore(name, native_file, snapshot_entries[name], manifest_entries[name],
                                  helper, serializer, directory)
            verified["before"] = old_path
            replacements.append(verified)
        parent = only_keyed_node(expected, "Formation_Medium")
        assert isinstance(parent, dict), "Formation_Medium mapping"
        for name in sorted(DECOR_SIZES):
            assert name not in parent, name
            path = f"{DECOR_BASE}/{name}.rbxm"
            parent[name] = {"$path": path}
            assert only_keyed_node(current, name) == {"$path": path}, name
            native_file = ROOT / path
            assert native_file.is_file(), native_file
            decor.append(verify_decor(name, native_file, directory))
    assert expected == current, "Project structure changed outside nine ore pointers and two decor leaves"
    report = {"status": "PASS", "baselineProjectSha256": sha(baseline_bytes),
              "currentProjectSha256": sha(current_bytes), "projectStructureExactExceptApprovedChanges": True,
              "oreReplacementCount": len(replacements), "decorAdditionCount": len(decor),
              "oreReplacements": replacements, "decorAdditions": decor}
    REPORT.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("PASS: 9 native ore sources match saved geometry/PBR/glow/InitialSize; "
          "2 native scenery boulders and exact project structure verified")


if __name__ == "__main__":
    main()
