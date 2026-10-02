"""Compare a Rojo terrain-art model snapshot with its generated RBXMX.

Checks every authored JSON property and every instance in the hierarchy. Defaults
to the separate V3 library; --source/--rbxmx/--name can audit the V1 precedent.
"""

import argparse
import base64
import collections
import json
import math
import struct
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DIR = ROOT / "assets/models/lunar-art-sample/bold-v3"
ENUMS = {
    "Material": {"Plastic": 256},
    "BaseMaterial": {"Sand": 1296, "Sandstone": 912, "Asphalt": 1376},
    "RenderFidelity": {"Automatic": 0},
    "CollisionFidelity": {"Default": 0},
    "AlphaMode": {"Overlay": 0},
}
CONTENT_NAMES = {
    "MeshId": "MeshContent",
    "TextureID": "TextureContent",
    "ColorMap": "ColorMapContent",
    "NormalMap": "NormalMapContent",
    "RoughnessMap": "RoughnessMapContent",
    "MetalnessMap": "MetalnessMapContent",
}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def close(actual, expected):
    return math.isclose(float(actual), float(expected), rel_tol=2e-5, abs_tol=2e-5)


def instance_name(item):
    return next((p.text for p in item.find("Properties") if p.get("name") == "Name"), None)


def attr_values(encoded):
    raw = base64.b64decode(encoded)
    offset = 0

    def take(fmt):
        nonlocal offset
        value = struct.unpack_from(fmt, raw, offset)[0]
        offset += struct.calcsize(fmt)
        return value

    values = {}
    for _ in range(take("<I")):
        length = take("<I")
        name = raw[offset : offset + length].decode("utf-8")
        offset += length
        kind = take("<B")
        if kind == 2:  # String
            length = take("<I")
            value = {"String": raw[offset : offset + length].decode("utf-8")}
            offset += length
        elif kind == 6:  # Float64
            value = {"Float64": take("<d")}
        elif kind == 3:  # Bool
            value = {"Bool": bool(take("<B"))}
        else:
            raise AssertionError(f"Unsupported saved attribute type {kind} for {name}")
        values[name] = value
    require(offset == len(raw), f"Attribute byte count {offset}/{len(raw)}")
    return values


def xyz(element, fields):
    return [float(element.find(field).text) for field in fields]


def property_value(properties, name, expected):
    xml_name = {"Archivable": "archivable", "Size": "size", "Attributes": "AttributesSerialize"}.get(name, name)
    if name in CONTENT_NAMES:
        xml_name = CONTENT_NAMES[name]
    if name == "Color" and "Color3uint8" in properties:
        packed = int(properties["Color3uint8"].text)
        return [((packed >> shift) & 255) / 255 for shift in (16, 8, 0)]
    element = properties.get(xml_name)
    require(element is not None, f"Missing RBXMX property {name}/{xml_name}")
    if name == "Attributes":
        return attr_values(element.text or "")
    if name in CONTENT_NAMES:
        return element.findtext("uri") or ""
    if name in ("CFrame", "WorldPivot"):
        return xyz(element, ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"))
    if name in ("Size", "MeshSize"):
        return xyz(element, ("X", "Y", "Z"))
    if name == "Color":
        return xyz(element, ("R", "G", "B"))
    if name in ENUMS:
        require(expected in ENUMS[name], f"Unknown enum {name}.{expected}")
        return int(element.text)
    if isinstance(expected, bool):
        return element.text == "true"
    if isinstance(expected, (int, float)):
        return float(element.text)
    if isinstance(expected, str):
        return element.text or ""
    raise AssertionError(f"Unsupported authored property {name}: {type(expected).__name__}")


def compare_value(actual, expected, path):
    if isinstance(expected, (int, float)) and not isinstance(expected, bool):
        require(close(actual, expected), f"{path}: {actual!r} != {expected!r}")
    elif isinstance(expected, list):
        require(isinstance(actual, list) and len(actual) == len(expected), f"{path}: list length")
        for index, (a, e) in enumerate(zip(actual, expected)):
            compare_value(a, e, f"{path}[{index}]")
    elif isinstance(expected, dict):
        require(isinstance(actual, dict) and actual.keys() == expected.keys(), f"{path}: dictionary keys")
        for key, value in expected.items():
            compare_value(actual[key], value, f"{path}.{key}")
    else:
        require(actual == expected, f"{path}: {actual!r} != {expected!r}")


def compare_node(source, item, name, path, counts, property_count):
    kind = source["ClassName"]
    require(item.get("class") == kind, f"{path}: class {item.get('class')} != {kind}")
    require(instance_name(item) == name, f"{path}: instance name {instance_name(item)!r} != {name!r}")
    counts[kind] += 1
    properties = {p.get("name"): p for p in item.find("Properties")}
    for key, expected in source.get("Properties", {}).items():
        actual = property_value(properties, key, expected)
        if key in ENUMS:
            expected = ENUMS[key][expected]
        compare_value(actual, expected, f"{path}.{key}")
        property_count[0] += 1
    source_children = {(child["Name"], child["ClassName"]): child for child in source.get("Children", [])}
    xml_children = {(instance_name(child), child.get("class")): child for child in item.findall("Item")}
    require(len(source_children) == len(source.get("Children", [])), f"{path}: duplicate authored child")
    require(len(xml_children) == len(item.findall("Item")), f"{path}: duplicate RBXMX child")
    require(source_children.keys() == xml_children.keys(), f"{path}: children {source_children.keys()} != {xml_children.keys()}")
    for (child_name, child_kind), child_source in source_children.items():
        compare_node(child_source, xml_children[(child_name, child_kind)], child_name, f"{path}/{child_name}", counts, property_count)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=DEFAULT_DIR / "LunarTerrainArtSamplesV3.model.json")
    parser.add_argument("--rbxmx", type=Path, default=DEFAULT_DIR / "LunarTerrainArtSamplesV3.rbxmx")
    parser.add_argument("--name", default="LunarTerrainArtSamplesV3")
    args = parser.parse_args()
    source = json.loads(args.source.read_text(encoding="utf-8"))
    root = ET.parse(args.rbxmx).getroot()
    items = root.findall("Item")
    require(len(items) == 1, "Expected one root RBXMX Item")
    counts = collections.Counter()
    property_count = [0]
    compare_node(source, items[0], args.name, args.name, counts, property_count)
    if args.name == "LunarTerrainArtSamplesV3":
        require(counts == collections.Counter({"Folder": 3, "Model": 7, "MeshPart": 10, "SurfaceAppearance": 10, "Part": 6, "MaterialVariant": 3}), f"V3 counts: {counts}")
        recipe = json.loads(source["Properties"]["Attributes"]["LayoutJson"]["String"])
        expected_recipe = json.loads((DEFAULT_DIR / "review-layout.json").read_text(encoding="utf-8"))
        require(recipe == expected_recipe, "Embedded LayoutJson differs from V3 review recipe")
    print(f"PASS {args.name}: {sum(counts.values())} instances, {property_count[0]} authored properties, {dict(counts)}")


if __name__ == "__main__":
    main()
