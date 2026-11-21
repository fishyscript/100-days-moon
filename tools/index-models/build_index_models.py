"""Write the lobby index models from a dump made by dump_index_models.luau.

Usage, from the repo root:

    python -B tools/index-models/build_index_models.py <dump.tsv>

Each entry becomes assets/models/index/<entryId>.rbxmx: a plain Model of
anchored, visible parts with no scripts, sounds, joints, attributes or
collision data. The three alien rigs are posed at the first keyframe of their
idle animation (assets/models/aliens-v2/<rig>/anims/idle.rbxmx), and the
Burrower at its ExposedIdle, because a ViewportFrame clone plays no animation
and would show the rest pose.
"""

from __future__ import annotations

import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
OUT_DIR = REPO / "assets" / "models" / "index"
IDLE_SOURCES = {
    "SwordAlien": REPO / "assets/models/aliens-v2/scythe/anims/idle.rbxmx",
    "RifleAlien": REPO / "assets/models/aliens-v2/lancer/anims/idle.rbxmx",
    "BruteAlien": REPO / "assets/models/aliens-v2/brute/anims/idle.rbxmx",
    # Its exposed (dazed, above ground) idle: the buried idle would sink it below the card.
    "BurrowerAlien": REPO / "assets/models/burrower/anims/ExposedIdle.rbxmx",
}
ROOT_PART_NAME = "HumanoidRootPart"
# Rest-pose joint chains must rebuild the dumped part CFrames to this many
# studs; the dump rounds positions to 4 places.
REST_TOLERANCE = 0.005
COLLISION_FIDELITY_BOX = 2


class Frame:
    """A CFrame: row-major 3x3 rotation plus position."""

    def __init__(self, r: list[float], p: list[float]):
        self.r = r
        self.p = p

    @staticmethod
    def identity() -> "Frame":
        return Frame([1, 0, 0, 0, 1, 0, 0, 0, 1], [0, 0, 0])

    @staticmethod
    def from_quaternion(values: list[float]) -> "Frame":
        px, py, pz, x, y, z, w = values
        n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
        x, y, z, w = x / n, y / n, z / n, w / n
        r = [
            1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w),
            2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
            2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y),
        ]
        return Frame(r, [px, py, pz])

    def __mul__(self, other: "Frame") -> "Frame":
        a, b = self.r, other.r
        r = [
            sum(a[row * 3 + k] * b[k * 3 + col] for k in range(3))
            for row in range(3)
            for col in range(3)
        ]
        p = [
            sum(a[row * 3 + k] * other.p[k] for k in range(3)) + self.p[row]
            for row in range(3)
        ]
        return Frame(r, p)

    def inverse(self) -> "Frame":
        r = self.r
        t = [r[0], r[3], r[6], r[1], r[4], r[7], r[2], r[5], r[8]]
        p = [-sum(t[row * 3 + k] * self.p[k] for k in range(3)) for row in range(3)]
        return Frame(t, p)

    def distance(self, other: "Frame") -> float:
        position = math.dist(self.p, other.p)
        rotation = max(abs(a - b) for a, b in zip(self.r, other.r))
        return max(position, rotation)


def numbers(text: str) -> list[float]:
    return [float(value) for value in text.split()]


def asset_uri(value: str) -> str | None:
    if value == "-":
        return None
    return f"rbxassetid://{value}" if value.isdigit() else value


def parse_dump(path: Path) -> list[dict]:
    entries: list[dict] = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        fields = raw.split("\t")
        kind = fields[0]
        if kind == "E":
            entries.append({"id": fields[1], "class": fields[2], "parts": {}, "joints": [], "welds": []})
            continue
        entry = entries[-1]
        if kind == "P":
            (_, index, class_name, name, frame, size, color, material, transparency,
             reflectance, cast_shadow, shape, mesh, texture, render_fidelity,
             double_sided, variant) = fields
            if variant != "-":
                raise ValueError(f"{entry['id']}.{name}: MaterialVariant {variant} isn't in the lobby place")
            if class_name not in ("Part", "MeshPart"):
                raise ValueError(f"{entry['id']}.{name}: the builder writes Parts and MeshParts, not {class_name}")
            entry["parts"][int(index)] = {
                "class": class_name,
                "name": name,
                "frame": Frame.from_quaternion(numbers(frame)),
                "size": numbers(size),
                "color": int(color),
                "material": int(material),
                "transparency": float(transparency),
                "reflectance": float(reflectance),
                "cast_shadow": cast_shadow == "1",
                "shape": None if shape == "-" else int(shape),
                "mesh": asset_uri(mesh),
                "texture": asset_uri(texture),
                "render_fidelity": int(render_fidelity),
                "double_sided": double_sided == "1",
                "children": [],
            }
        elif kind == "S":
            _, index, alpha, color, color_map, normal_map, roughness_map, metalness_map = fields
            entry["parts"][int(index)]["children"].append({
                "class": "SurfaceAppearance",
                "alpha": int(alpha),
                "color": numbers(color),
                "maps": {
                    "ColorMapContent": asset_uri(color_map),
                    "MetalnessMapContent": asset_uri(metalness_map),
                    "NormalMapContent": asset_uri(normal_map),
                    "RoughnessMapContent": asset_uri(roughness_map),
                },
            })
        elif kind == "B":
            _, index, scale, offset = fields
            entry["parts"][int(index)]["children"].append(
                {"class": "BlockMesh", "scale": numbers(scale), "offset": numbers(offset)}
            )
        elif kind == "J":
            _, part0, part1, c0, c1 = fields
            entry["joints"].append({
                "part0": int(part0),
                "part1": int(part1),
                "c0": Frame.from_quaternion(numbers(c0)),
                "c1": Frame.from_quaternion(numbers(c1)),
            })
        elif kind == "W":
            entry["welds"].append((int(fields[1]), int(fields[2])))
        elif kind == "X":
            name = entry["parts"][int(fields[1])]["name"]
            raise ValueError(f"{entry['id']}.{name} has a {fields[2]} the builder can't copy")
        else:
            raise ValueError(f"unknown dump line: {raw[:40]}")
    return entries


def first_keyframe_poses(path: Path) -> dict[str, Frame]:
    """Pose CFrames, by part name, at the earliest keyframe of a KeyframeSequence."""
    root = ET.parse(path).getroot()
    keyframes = []
    for item in root.iter("Item"):
        if item.get("class") != "Keyframe":
            continue
        time = item.find("Properties/float[@name='Time']")
        keyframes.append((float(time.text) if time is not None else 0.0, item))
    if not keyframes:
        raise ValueError(f"{path} has no keyframes")
    _, first = min(keyframes, key=lambda pair: pair[0])
    poses: dict[str, Frame] = {}
    for pose in first.iter("Item"):
        if pose.get("class") != "Pose":
            continue
        properties = pose.find("Properties")
        name = properties.find("string[@name='Name']").text
        cf = properties.find("CoordinateFrame[@name='CFrame']")
        value = {child.tag: float(child.text) for child in cf}
        poses[name] = Frame(
            [value[f"R{row}{col}"] for row in range(3) for col in range(3)],
            [value["X"], value["Y"], value["Z"]],
        )
    return poses


def pose_rig(entry: dict, poses: dict[str, Frame]) -> dict[int, Frame]:
    """World CFrames for every part with each Motor6D's Transform set from poses."""
    parts = entry["parts"]
    joints = entry["joints"]
    children: dict[int, list[dict]] = {}
    jointed = set()
    for joint in joints:
        children.setdefault(joint["part0"], []).append(joint)
        jointed.add(joint["part0"])
        jointed.add(joint["part1"])
    roots = [index for index in jointed if all(j["part1"] != index for j in joints)]
    if len(roots) != 1 or parts[roots[0]]["name"] != ROOT_PART_NAME:
        raise ValueError(f"{entry['id']}: expected one {ROOT_PART_NAME} root, found {roots}")

    rest: dict[int, Frame] = {roots[0]: parts[roots[0]]["frame"]}
    posed: dict[int, Frame] = {roots[0]: parts[roots[0]]["frame"]}
    used = set()
    queue = [roots[0]]
    while queue:
        parent = queue.pop(0)
        for joint in children.get(parent, []):
            child = joint["part1"]
            name = parts[child]["name"]
            transform = poses.get(name, Frame.identity())
            if name in poses:
                used.add(name)
            c1_inverse = joint["c1"].inverse()
            rest[child] = rest[parent] * joint["c0"] * c1_inverse
            posed[child] = posed[parent] * joint["c0"] * transform * c1_inverse
            error = rest[child].distance(parts[child]["frame"])
            if error > REST_TOLERANCE:
                raise ValueError(f"{entry['id']}.{name}: rest joint chain is off by {error:.4f}")
            queue.append(child)
    unused = sorted(set(poses) - used - {ROOT_PART_NAME})
    if unused:
        raise ValueError(f"{entry['id']}: idle poses with no joint: {unused}")

    # Welded detail parts follow the body part they hang from.
    edges: dict[int, list[int]] = {}
    for a, b in entry["welds"]:
        edges.setdefault(a, []).append(b)
        edges.setdefault(b, []).append(a)
    driver: dict[int, int] = {index: index for index in posed}
    queue = list(posed)
    while queue:
        current = queue.pop(0)
        for neighbour in edges.get(current, []):
            if neighbour not in driver:
                driver[neighbour] = driver[current]
                queue.append(neighbour)
    missing = [parts[i]["name"] for i in parts if i not in driver]
    if missing:
        raise ValueError(f"{entry['id']}: parts with no joint or weld path: {missing}")
    for index, part in parts.items():
        if index not in posed:
            body = driver[index]
            offset = parts[body]["frame"].inverse() * part["frame"]
            posed[index] = posed[body] * offset
    return posed


def corners(frame: Frame, size: list[float]):
    for sx in (-0.5, 0.5):
        for sy in (-0.5, 0.5):
            for sz in (-0.5, 0.5):
                local = Frame.identity()
                local.p = [sx * size[0], sy * size[1], sz * size[2]]
                yield (frame * local).p


def format_number(value: float) -> str:
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def add(parent: ET.Element, tag: str, name: str, text: str | None = None) -> ET.Element:
    element = ET.SubElement(parent, tag, {"name": name})
    if text is not None:
        element.text = text
    return element


def add_frame(parent: ET.Element, name: str, frame: Frame) -> None:
    element = add(parent, "CoordinateFrame", name)
    for axis, value in zip("XYZ", frame.p):
        ET.SubElement(element, axis).text = format_number(value)
    for row in range(3):
        for col in range(3):
            ET.SubElement(element, f"R{row}{col}").text = format_number(frame.r[row * 3 + col])


def add_vector(parent: ET.Element, name: str, values: list[float]) -> None:
    element = add(parent, "Vector3", name)
    for axis, value in zip("XYZ", values):
        ET.SubElement(element, axis).text = format_number(value)


def add_content(parent: ET.Element, name: str, uri: str | None) -> None:
    element = add(parent, "Content", name)
    if uri is None:
        ET.SubElement(element, "null")
    else:
        ET.SubElement(element, "uri").text = uri


def build_model(entry: dict) -> ET.Element:
    parts = entry["parts"]
    frames = {index: part["frame"] for index, part in parts.items()}
    if entry["id"] in IDLE_SOURCES:
        frames = pose_rig(entry, first_keyframe_poses(IDLE_SOURCES[entry["id"]]))
        root = next(i for i, part in parts.items() if part["name"] == ROOT_PART_NAME)
        pivot = parts[root]["frame"]
    else:
        points = [
            point
            for index, part in parts.items()
            if part["transparency"] < 1
            for point in corners(frames[index], part["size"])
        ]
        low = [min(point[axis] for point in points) for axis in range(3)]
        high = [max(point[axis] for point in points) for axis in range(3)]
        pivot = Frame.identity()
        pivot.p = [(a + b) / 2 for a, b in zip(low, high)]
    to_local = pivot.inverse()

    document = ET.Element("roblox", {"version": "4"})
    referents = iter(range(1_000_000))
    model = ET.SubElement(document, "Item", {"class": "Model", "referent": str(next(referents))})
    properties = ET.SubElement(model, "Properties")
    add(properties, "string", "Name", entry["id"])
    add(properties, "bool", "archivable", "true")
    add(properties, "bool", "NeedsPivotMigration", "false")
    add_frame(properties, "WorldPivot", Frame.identity())

    for index in sorted(parts):
        part = parts[index]
        if part["transparency"] >= 1:
            continue
        item = ET.SubElement(model, "Item", {"class": part["class"], "referent": str(next(referents))})
        p = ET.SubElement(item, "Properties")
        add(p, "string", "Name", part["name"])
        add(p, "bool", "Anchored", "true")
        add(p, "bool", "archivable", "true")
        add_frame(p, "CFrame", to_local * frames[index])
        add(p, "bool", "CanCollide", "false")
        add(p, "bool", "CanQuery", "false")
        add(p, "bool", "CanTouch", "false")
        add(p, "bool", "CastShadow", "true" if part["cast_shadow"] else "false")
        add(p, "string", "CollisionGroup", "Default")
        add(p, "Color3uint8", "Color3uint8", str(part["color"]))
        add(p, "bool", "Massless", "true")
        add(p, "token", "Material", str(part["material"]))
        add_frame(p, "PivotOffset", Frame.identity())
        add(p, "float", "Reflectance", format_number(part["reflectance"]))
        add_vector(p, "size", part["size"])
        add(p, "float", "Transparency", format_number(part["transparency"]))
        if part["class"] == "MeshPart":
            add(p, "token", "CollisionFidelity", str(COLLISION_FIDELITY_BOX))
            add(p, "bool", "DoubleSided", "true" if part["double_sided"] else "false")
            add_content(p, "MeshContent", part["mesh"])
            add(p, "token", "RenderFidelity", str(part["render_fidelity"]))
            add_content(p, "TextureContent", part["texture"])
        else:
            add(p, "token", "shape", str(part["shape"] if part["shape"] is not None else 1))
            add(p, "token", "TopSurface", "0")
            add(p, "token", "BottomSurface", "0")
        for child in part["children"]:
            sub = ET.SubElement(item, "Item", {"class": child["class"], "referent": str(next(referents))})
            sp = ET.SubElement(sub, "Properties")
            add(sp, "string", "Name", child["class"])
            add(sp, "bool", "archivable", "true")
            if child["class"] == "SurfaceAppearance":
                add(sp, "token", "AlphaMode", str(child["alpha"]))
                color = add(sp, "Color3", "Color")
                for channel, value in zip("RGB", child["color"]):
                    ET.SubElement(color, channel).text = format_number(value)
                for name, uri in child["maps"].items():
                    add_content(sp, name, uri)
            else:
                add_vector(sp, "Offset", child["offset"])
                add_vector(sp, "Scale", child["scale"])
                add_vector(sp, "VertexColor", [1, 1, 1])
    return document


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    entries = parse_dump(Path(sys.argv[1]))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for entry in entries:
        document = build_model(entry)
        ET.indent(document, space="  ")
        path = OUT_DIR / f"{entry['id']}.rbxmx"
        body = ET.tostring(document, encoding="unicode")
        path.write_bytes(("<?xml version='1.0' encoding='utf-8'?>\n" + body + "\n").encode("utf-8"))
        visible = sum(1 for part in entry["parts"].values() if part["transparency"] < 1)
        print(f"{path.relative_to(REPO).as_posix()}: {visible} parts")
    return 0


if __name__ == "__main__":
    sys.exit(main())
