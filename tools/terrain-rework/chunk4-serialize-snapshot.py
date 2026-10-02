"""Persist Studio-normalized Chunk 4 rock and ore Models as Rojo RBXMX leaves.

The input is a Studio-extracted JSON tree using Name/ClassName/Properties/Children
like the approved V3 art snapshot. A model's primaryPartPath is metadata; Rojo
cannot express that object reference in model JSON, so the built RBXMX receives
a Ref to its direct GameplayCollider child. No asset IDs are invented.

Usage: python tools/terrain-rework/chunk4-serialize-snapshot.py SNAPSHOT.json OUTPUT_DIR
"""

import argparse
import base64
import collections
import copy
import hashlib
import json
import math
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "assets/models/lunar-rework/chunk4"
GEO_MANIFEST = ROOT / "assets/models/lunar-geology/chunk4/manifest.json"
ORE_MANIFEST = ROOT / "assets/models/lunar-ores/chunk4/manifest.json"
ASSET_ID = re.compile(r"^rbxassetid://[1-9][0-9]*$")
CONTENT_NAMES = {"MeshId": "MeshContent", "TextureID": "TextureContent",
                 "ColorMap": "ColorMapContent", "NormalMap": "NormalMapContent",
                 "RoughnessMap": "RoughnessMapContent", "MetalnessMap": "MetalnessMapContent"}
VECTOR3 = {"Size", "MeshSize", "InitialSize", "Velocity", "RotVelocity"}
CFRAME = {"CFrame", "WorldPivot", "PivotOffset"}
ENUM_PROPERTIES = {"Material", "RenderFidelity", "CollisionFidelity", "AlphaMode", "SurfaceType",
                   "BottomSurface", "TopSurface", "Shape"}
ENUM_TOKENS = {"Material": {"Plastic": 256}, "RenderFidelity": {"Automatic": 0},
               "CollisionFidelity": {"Default": 0}, "AlphaMode": {"Overlay": 0},
               "BottomSurface": {"Smooth": 0}, "TopSurface": {"Smooth": 0},
               "Shape": {"Block": 1}}


def walk_nodes(value, path=()):
    if isinstance(value, dict) and all(key in value for key in ("Name", "ClassName", "Children")):
        here = path + (value["Name"],)
        yield here, value
        for child in value["Children"]:
            yield from walk_nodes(child, here)
    elif isinstance(value, list):
        for item in value:
            yield from walk_nodes(item, path)
    elif isinstance(value, dict):
        for key, item in value.items():
            if key not in ("Properties", "Attributes"):
                yield from walk_nodes(item, path)


def sanitize(node):
    allowed = {"Name", "ClassName", "Properties", "Children", "primaryPartPath", "PrimaryPartPath"}
    extra = set(node) - allowed
    if extra:
        raise AssertionError(f"Unexpected source node fields {node['Name']}: {extra}")
    properties = copy.deepcopy(node.get("Properties", {}))
    properties.pop("PrimaryPart", None)
    return {"Name": node["Name"], "ClassName": node["ClassName"],
            "Properties": properties, "Children": [sanitize(child) for child in node.get("Children", [])]}


def descendants(node):
    yield node
    for child in node.get("Children", []):
        yield from descendants(child)


def validate_native_ids(model, kind):
    meshes = [node for node in descendants(model) if node["ClassName"] == "MeshPart"]
    expected_meshes = 1 if kind == "geology" else (3 if "_Node_" in model["Name"] else 2)
    assert len(meshes) == expected_meshes, (model["Name"], "MeshPart count", len(meshes))
    ids = []
    for mesh in meshes:
        mesh_id = mesh["Properties"].get("MeshId", "")
        assert ASSET_ID.fullmatch(mesh_id), (model["Name"], mesh["Name"], "MeshId", mesh_id)
        ids.append(mesh_id)
        appearance = [child for child in mesh.get("Children", []) if child["ClassName"] == "SurfaceAppearance"]
        assert len(appearance) == 1, (model["Name"], mesh["Name"], "SurfaceAppearance count")
        for role in ("ColorMap", "NormalMap", "RoughnessMap"):
            asset = appearance[0]["Properties"].get(role, "")
            assert ASSET_ID.fullmatch(asset), (model["Name"], mesh["Name"], role, asset)
            ids.append(asset)
        optional_metal = appearance[0]["Properties"].get("MetalnessMap", "")
        assert optional_metal == "" or ASSET_ID.fullmatch(optional_metal)
        if optional_metal:
            ids.append(optional_metal)
    if kind == "ore":
        colliders = [child for child in model["Children"] if child["Name"] == "GameplayCollider" and child["ClassName"] == "Part"]
        assert len(colliders) == 1, (model["Name"], "one direct GameplayCollider Part required")
    else:
        assert not any(node["ClassName"] == "Part" for node in descendants(model)), (model["Name"], "unexpected Part")
    return ids


def read_attributes(encoded):
    raw = base64.b64decode(encoded)
    offset = 0
    def take(fmt):
        nonlocal offset
        value = struct.unpack_from(fmt, raw, offset)[0]
        offset += struct.calcsize(fmt)
        return value
    result = {}
    for _ in range(take("<I")):
        length = take("<I")
        name = raw[offset:offset + length].decode("utf-8")
        offset += length
        kind = take("<B")
        if kind == 2:
            length = take("<I")
            result[name] = {"String": raw[offset:offset + length].decode("utf-8")}
            offset += length
        elif kind == 6:
            result[name] = {"Float64": take("<d")}
        elif kind == 3:
            result[name] = {"Bool": bool(take("<B"))}
        else:
            raise AssertionError(f"Unsupported saved attribute kind {kind}: {name}")
    assert offset == len(raw)
    return result


def xml_name(item):
    return next((part.text for part in item.find("Properties") if part.get("name") == "Name"), None)


def xml_value(props, key, expected):
    name = {"Archivable": "archivable", "Size": "size", "Attributes": "AttributesSerialize", "Shape": "shape"}.get(key, key)
    name = CONTENT_NAMES.get(key, name)
    if key == "Color" and "Color3uint8" in props:
        packed = int(props["Color3uint8"].text)
        return [((packed >> shift) & 255) / 255 for shift in (16, 8, 0)]
    item = props.get(name)
    assert item is not None, (key, name, "property missing")
    if key in CONTENT_NAMES:
        return item.findtext("uri") or ""
    if key == "Attributes":
        return read_attributes(item.text or "")
    if key in CFRAME:
        return [float(item.find(field).text) for field in
                ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")]
    if key in VECTOR3:
        return [float(item.find(field).text) for field in ("X", "Y", "Z")]
    if key == "Color":
        return [float(item.find(field).text) for field in ("R", "G", "B")]
    if key in ENUM_PROPERTIES:
        assert item.tag == "token" and item.text is not None
        return ("enum-token", int(item.text))
    if isinstance(expected, bool):
        return item.text == "true"
    if isinstance(expected, (float, int)):
        return float(item.text)
    if isinstance(expected, str):
        return item.text or ""
    raise AssertionError(f"Unsupported source property {key}: {type(expected).__name__}")


def compare(actual, expected, label):
    if isinstance(expected, (float, int)) and not isinstance(expected, bool):
        assert math.isclose(actual, expected, rel_tol=2e-5, abs_tol=2e-5), (label, actual, expected)
    elif isinstance(expected, list):
        assert len(actual) == len(expected), label
        for index, (a, e) in enumerate(zip(actual, expected)):
            compare(a, e, f"{label}[{index}]")
    elif isinstance(expected, dict):
        assert actual.keys() == expected.keys(), label
        for key, value in expected.items():
            compare(actual[key], value, f"{label}.{key}")
    else:
        assert actual == expected, (label, actual, expected)


def verify_node(source, item, stats, path):
    assert item.get("class") == source["ClassName"], path
    assert xml_name(item) == source["Name"], path
    stats["instances"] += 1
    props = {prop.get("name"): prop for prop in item.find("Properties")}
    for key, expected in source.get("Properties", {}).items():
        actual = xml_value(props, key, expected)
        if key in ENUM_PROPERTIES:
            assert isinstance(expected, str) and actual == ("enum-token", ENUM_TOKENS[key][expected]), (path, key, actual, expected)
            stats["enums"] += 1
        else:
            compare(actual, expected, f"{path}.{key}")
        stats["properties"] += 1
    xml_children = {(xml_name(child), child.get("class")): child for child in item.findall("Item")}
    source_children = {(child["Name"], child["ClassName"]): child for child in source.get("Children", [])}
    assert len(xml_children) == len(item.findall("Item")) and xml_children.keys() == source_children.keys(), path
    for key, child in source_children.items():
        verify_node(child, xml_children[key], stats, f"{path}/{key[0]}")


def patch_primary_part(rbxmx, path):
    tree = ET.parse(rbxmx)
    root = tree.getroot()
    model = root.find("Item")
    assert model is not None and model.get("class") == "Model"
    collider = [child for child in model.findall("Item") if child.get("class") == "Part" and xml_name(child) == path]
    assert len(collider) == 1, (rbxmx, path)
    props = model.find("Properties")
    assert props is not None
    for previous in list(props):
        if previous.get("name") == "PrimaryPart":
            props.remove(previous)
    ref = ET.SubElement(props, "Ref", {"name": "PrimaryPart"})
    ref.text = collider[0].get("referent")
    tree.write(rbxmx, encoding="utf-8", xml_declaration=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("output", type=Path, nargs="?", default=ART / "native")
    parser.add_argument("--verify-only", action="store_true", help="Compare existing JSON/RBXMX without rebuilding")
    args = parser.parse_args()
    args.snapshot = args.snapshot.resolve()
    args.output = args.output.resolve()
    geo = json.loads(GEO_MANIFEST.read_text(encoding="utf-8"))
    ore = json.loads(ORE_MANIFEST.read_text(encoding="utf-8"))
    geo_lookup = {entry["name"]: entry for entry in geo["assets"]}
    ore_lookup = {entry["templateName"]: entry for entry in ore["templates"]}
    expected = set(geo_lookup) | set(ore_lookup)
    snapshot_bytes = args.snapshot.read_bytes()
    snapshot = json.loads(snapshot_bytes)
    assert snapshot["schemaVersion"] == 1 and len(snapshot["entries"]) == 57
    found = collections.defaultdict(list)
    for entry in snapshot["entries"]:
        node = entry["instance"]
        assert entry["name"] == node["Name"] and node["ClassName"] == "Model"
        assert entry["kind"] in ("geology", "ore")
        path = tuple(entry["runtimePath"].split("."))
        assert path[:2] == ("ServerStorage", "Assets") and path[-1] == entry["name"]
        found[entry["name"]].append((path, node, entry["kind"]))
    assert set(found) == expected and all(len(items) == 1 for items in found.values()), (len(found), expected - set(found))
    entries = []
    total = collections.Counter()
    native_ids = set()
    for name in sorted(expected):
        path, source, kind = found[name][0]
        assert kind == ("geology" if name in geo_lookup else "ore"), name
        folder = args.output.joinpath(*path[2:-1])
        if not args.verify_only:
            folder.mkdir(parents=True, exist_ok=True)
        source_ids = validate_native_ids(source, kind)
        native_ids.update(source_ids)
        cleaned = sanitize(source)
        json_file = folder / f"{name}.model.json"
        xml_file = folder / f"{name}.rbxmx"
        project_file = folder / f"{name}.project.json"
        if args.verify_only:
            assert json.loads(json_file.read_text(encoding="utf-8")) == cleaned, (name, "saved model JSON drift")
        else:
            json_file.write_text(json.dumps(cleaned, indent=2) + "\n", encoding="utf-8")
            project_file.write_text(json.dumps({"name": name, "tree": {"$path": json_file.name}}, indent=2) + "\n", encoding="utf-8")
            build = subprocess.run(["rojo", "build", str(project_file), "--output", str(xml_file)],
                                   capture_output=True, text=True)
            assert build.returncode == 0, (name, build.stdout, build.stderr)
        primary_path = source.get("primaryPartPath", source.get("PrimaryPartPath"))
        if kind == "ore":
            assert primary_path in ("GameplayCollider", f"{name}/GameplayCollider"), (name, primary_path)
            if not args.verify_only:
                patch_primary_part(xml_file, "GameplayCollider")
        else:
            assert primary_path in (None, ""), (name, primary_path)
        xml_root = ET.parse(xml_file).getroot()
        items = xml_root.findall("Item")
        assert len(items) == 1
        stats = collections.Counter()
        verify_node(cleaned, items[0], stats, name)
        if kind == "ore":
            props = {prop.get("name"): prop for prop in items[0].find("Properties")}
            collider_xml = [child for child in items[0].findall("Item") if xml_name(child) == "GameplayCollider"]
            assert len(collider_xml) == 1 and props["PrimaryPart"].text == collider_xml[0].get("referent")
            stats["primaryPartRefs"] += 1
        total.update(stats)
        entries.append({"name": name, "kind": kind, "studioPath": ".".join(path),
                        "modelJson": json_file.relative_to(args.output).as_posix(),
                        "rbxmx": xml_file.relative_to(args.output).as_posix(),
                        "nativeMeshAndMapIdCount": len(source_ids), "instances": stats["instances"],
                        "propertiesVerified": stats["properties"], "primaryPartPath": primary_path})
    snippet = {"$className": "Folder", "$ignoreUnknownInstances": True}
    for entry in entries:
        pieces = entry["studioPath"].split(".")[2:]
        node = snippet
        for depth, segment in enumerate(pieces[:-1]):
            class_name = "Model" if pieces[0] == "Rocks" or (pieces[0] == "Resources" and depth == 2) else "Folder"
            node = node.setdefault(segment, {"$className": class_name, "$ignoreUnknownInstances": True})
            assert node["$className"] == class_name, (entry["studioPath"], segment)
        node[pieces[-1]] = {"$path": (args.output / entry["rbxmx"]).relative_to(ROOT).as_posix()}
    if args.verify_only:
        assert json.loads((args.output / "integration-snippet.json").read_text(encoding="utf-8")) == snippet
    else:
        (args.output / "integration-snippet.json").write_text(json.dumps(snippet, indent=2) + "\n", encoding="utf-8")
    report = {"status": "PASS", "snapshotSha256": hashlib.sha256(snapshot_bytes).hexdigest(),
              "modelCount": len(entries), "geologyModels": 12, "oreModels": 45,
              "nativeDistinctIds": len(native_ids), "instances": total["instances"],
              "propertiesVerified": total["properties"], "enumLabelsValidatedByRojo": total["enums"],
              "primaryPartRefsVerified": total["primaryPartRefs"], "models": entries}
    (args.output / "source-verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"PASS {len(entries)} source Models; {total['instances']} instances; {total['properties']} properties; {total['primaryPartRefs']} PrimaryPart references")


if __name__ == "__main__":
    main()
