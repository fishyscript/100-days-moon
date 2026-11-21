"""Export a creature-rig-1 body (the Burrower) for Roblox: install spec, Studio command, KeyframeSequences.

Reads assets/models/<body>/rig-<Body>.json (joints and parts), export-report.json (the
FBX export from assets/models/creature-kit/export_fbx.py) and anims/<Clip>.json
(creature-anim-1) and anims/pose-reference.json (Blender's posed part matrices from
assets/models/creature-kit/pose_reference.py); writes
  assets/models/<body>/anims/<Clip>.rbxmx               one KeyframeSequence per clip
  tools/model-install/<body>-install-spec.json
  tools/model-install/out/install_<body>.generated.luau  (install_creature.luau + the spec)
Two offline checks pose the parts under Roblox's Motor6D rule (part1 = part0 * C0 *
Transform * C1^-1) from the written XML:
- against Blender's own evaluation of the baked actions (pose-reference.json), from an
  unreduced copy of each sequence: this is what catches a wrong Euler order, axis
  conversion or root translation;
- for the reduced file that is written, against this script's forward kinematics at every
  kept key: this catches writer, pose-tree and naming mistakes.
Template contract: docs/assets/burrower.md "Roblox contract". Standard library only.

    python -B tools/model-install/build_creature_export.py burrower
    python -B tools/model-install/build_creature_export.py burrower --pose-check   # after the upload

`--pose-check` writes tools/model-install/out/check_<body>_poses.generated.luau
(check_creature_poses.luau + the uploaded clip IDs + Blender's poses for POSE_CHECKS), an
Edit-mode Studio check of the installed template.

Conventions (the alien kit's, assets/models/aliens-v2/kit/anim.py):
- Roblox vector = (-Bx, Bz, By); a Blender rotation R becomes M R M^T.
- Joint frames are world-aligned at rest, so C0 = part0^-1 * J and C1 = part1^-1 * J with J
  the pivot and no rotation; a pose's CFrame is the joint's Transform (M R M^T, M pos).
- Every keyframe holds every joint (Weight 1, Linear). Keys come from the clip's samples (30 or
  60 fps) plus one at each marker time, interpolated between its neighbours, so `Strike` keeps its
  authored time; samples that Roblox's interpolation reproduces within 0.5 deg and 0.005 studs
  are dropped.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

from model_install_common import convert_axis, convert_bounds, luau_string

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
TEMPLATE = HERE / "install_creature.luau"
CHECK_TEMPLATE = HERE / "check_creature_poses.luau"
UPLOADED = HERE / "uploaded-assets.json"
PLACE_ID = 114300851838412
PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2, "Action2": 3, "Action3": 4, "Action4": 5, "Core": 1000}
ROOT_PART = "HumanoidRootPart"
CHECK_ANGLE_DEGREES = 0.05
CHECK_POSITION_STUDS = 0.002
# Key reduction: a dropped sample must be within this of Roblox's interpolation between the kept keys.
KEY_ANGLE_DEGREES = 0.5
KEY_POSITION_STUDS = 0.005

# Per body: Roblox names and where it installs. The centre-line parts set the root part's footprint.
BODIES: dict[str, dict[str, Any]] = {
    "burrower": {
        "body": "Burrower",
        "templateName": "BurrowerAlien",
        "importModelName": "Burrower",
        "meshPrefix": "BUR_",
        "folder": ["Assets", "Enemies"],
        "rootHeight": 1.0,
        "footprintParts": ["Torso", "Chest", "Head", "Jaw", "Abdomen1", "Abdomen2", "Abdomen3", "Tail1", "Tail2"],
        "clips": ["BuriedIdle", "Bulge", "Erupt", "ExposedIdle", "Bite", "DigAway", "Death", "Crawl"],
        "brief": "docs/assets/burrower.md",
        # (clip, time): reference samples that are also kept keys, so Roblox plays them unblended.
        # Strong poses: mid-stride, rolled over dead (root turn and drop), dug fully under.
        "poseChecks": [("Crawl", 0.1), ("Crawl", 0.2), ("Death", None), ("DigAway", None)],  # None: the last sample
    },
}

Mat = list[list[float]]
Vec = list[float]
M: Mat = [[-1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]]


# ---------------------------------------------------------------- small 3D maths
def mat_mul(a: Mat, b: Mat) -> Mat:
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def mat_vec(a: Mat, v: Vec) -> Vec:
    return [sum(a[i][k] * v[k] for k in range(3)) for i in range(3)]


def transpose(a: Mat) -> Mat:
    return [[a[j][i] for j in range(3)] for i in range(3)]


def add(a: Vec, b: Vec) -> Vec:
    return [x + y for x, y in zip(a, b)]


def sub(a: Vec, b: Vec) -> Vec:
    return [x - y for x, y in zip(a, b)]


def euler_xyz(deg: Vec) -> Mat:
    """Blender XYZ Euler in degrees: Rz @ Ry @ Rx."""
    x, y, z = (math.radians(v) for v in deg)
    rx = [[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]]
    ry = [[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]]
    rz = [[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]]
    return mat_mul(rz, mat_mul(ry, rx))


def to_roblox_rot(r: Mat) -> Mat:
    return mat_mul(M, mat_mul(r, transpose(M)))


def angle_between(a: Mat, b: Mat) -> float:
    d = mat_mul(transpose(a), b)
    s = math.hypot(d[2][1] - d[1][2], d[0][2] - d[2][0], d[1][0] - d[0][1]) / 2
    return math.degrees(math.atan2(s, (d[0][0] + d[1][1] + d[2][2] - 1) / 2))  # well-conditioned near 0


def quat(r: Mat) -> list[float]:
    t = r[0][0] + r[1][1] + r[2][2]
    if t > 0:
        s = math.sqrt(t + 1) * 2
        return [0.25 * s, (r[2][1] - r[1][2]) / s, (r[0][2] - r[2][0]) / s, (r[1][0] - r[0][1]) / s]
    i = max(range(3), key=lambda k: r[k][k])
    j, k = (i + 1) % 3, (i + 2) % 3
    s = math.sqrt(1 + r[i][i] - r[j][j] - r[k][k]) * 2
    q = [0.0] * 4
    q[0] = (r[k][j] - r[j][k]) / s
    q[1 + i] = 0.25 * s
    q[1 + j] = (r[j][i] + r[i][j]) / s
    q[1 + k] = (r[k][i] + r[i][k]) / s
    return q


def quat_mat(q: list[float]) -> Mat:
    w, x, y, z = q
    n = math.sqrt(w * w + x * x + y * y + z * z)
    w, x, y, z = w / n, x / n, y / n, z / n
    return [[1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
            [2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
            [2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)]]


def slerp(a: Mat, b: Mat, u: float) -> Mat:
    qa, qb = quat(a), quat(b)
    d = sum(x * y for x, y in zip(qa, qb))
    if d < 0:
        qb, d = [-v for v in qb], -d
    if d > 0.9995:
        return quat_mat([x + (y - x) * u for x, y in zip(qa, qb)])
    th = math.acos(d)
    s = math.sin(th)
    return quat_mat([(math.sin((1 - u) * th) * x + math.sin(u * th) * y) / s for x, y in zip(qa, qb)])


class Frame:
    """A rigid transform x -> R x + t."""

    def __init__(self, r: Mat | None = None, t: Vec | None = None):
        self.r = r or [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
        self.t = t or [0.0, 0.0, 0.0]

    def __mul__(self, o: "Frame") -> "Frame":
        return Frame(mat_mul(self.r, o.r), add(mat_vec(self.r, o.t), self.t))

    def inverse(self) -> "Frame":
        rt = transpose(self.r)
        return Frame(rt, [-v for v in mat_vec(rt, self.t)])


# ---------------------------------------------------------------- rig and clips
def load_body(key: str) -> dict[str, Any]:
    cfg = BODIES[key]
    folder = REPO / "assets/models" / key
    rig = json.loads((folder / f"rig-{cfg['body']}.json").read_text(encoding="utf-8-sig"))
    if rig.get("schema") != "creature-rig-1":
        raise ValueError(f"{key}: expected a creature-rig-1 rig file")
    report = json.loads((folder / "export-report.json").read_text(encoding="utf-8-sig"))
    clips = {}
    for name in cfg["clips"]:
        clip = json.loads((folder / "anims" / f"{name}.json").read_text(encoding="utf-8-sig"))
        if clip.get("schema") != "creature-anim-1" or clip.get("clip") != name:
            raise ValueError(f"{key}: anims/{name}.json is not the creature-anim-1 clip {name}")
        clips[name] = clip
    reference = json.loads((folder / "anims" / "pose-reference.json").read_text(encoding="utf-8-sig"))
    if reference.get("schema") != "creature-pose-reference-1" or set(reference["clips"]) != set(cfg["clips"]):
        raise ValueError(f"{key}: anims/pose-reference.json is missing or covers other clips")
    return {"cfg": cfg, "folder": folder, "rig": rig, "report": report, "clips": clips, "reference": reference}


def joint_order(joints: dict[str, Any]) -> list[str]:
    order: list[str] = []
    placed = {"RootPart"}
    while len(order) < len(joints):
        before = len(order)
        for name, joint in joints.items():
            if name not in order and joint["part0"] in placed:
                order.append(name)
                placed.add(joint["part1"])
        if len(order) == before:
            raise ValueError("joint tree is not connected to RootPart")
    return order


def roblox_part_name(name: str) -> str:
    return ROOT_PART if name == "RootPart" else name


def build_spec(data: dict[str, Any]) -> dict[str, Any]:
    cfg, rig, report = data["cfg"], data["rig"], data["report"]
    exported = {p["name"]: p for p in report["parts"]}
    parts = []
    for name, part in rig["parts"].items():
        mesh = part["mesh"]
        if mesh not in exported:
            raise ValueError(f"part {name}: mesh {mesh} missing from export-report.json")
        e = exported[mesh]
        drift = max(abs(a - b) for a, b in zip(part["min"] + part["max"], e["bounds_min"] + e["bounds_max"]))
        if drift > 2e-3:
            raise ValueError(f"part {name}: export bounds differ from the rig file by {drift:.4f} studs")
        parts.append({"name": name, "mesh": mesh, "triangles": e["triangles"],
                      "bounds": convert_bounds(e["bounds_min"], e["bounds_max"])})
    if len(parts) != report["objects"]:
        raise ValueError("export has meshes the rig file doesn't name")
    joints = []
    for name in joint_order(rig["joints"]):
        joint = rig["joints"][name]
        joints.append({"name": name, "part0": roblox_part_name(joint["part0"]),
                       "part1": joint["part1"], "position": convert_axis(joint["position"])})
    # The root part lies on the ground under the body: centred on the centre-line parts' footprint,
    # rootHeight tall, its bottom at the feet (Blender z = 0); HipHeight 0 keeps it there.
    lo = [min(rig["parts"][p]["min"][i] for p in cfg["footprintParts"]) for i in range(2)]
    hi = [max(rig["parts"][p]["max"][i] for p in cfg["footprintParts"]) for i in range(2)]
    half_width = round(max(abs(lo[0]), abs(hi[0])), 2)
    length = round(hi[1] - lo[1], 2)
    centre_y = round((hi[1] + lo[1]) / 2, 3)
    height = cfg["rootHeight"]
    root = convert_bounds([-half_width, centre_y - length / 2, 0.0], [half_width, centre_y + length / 2, height])
    clips = {}
    for name, clip in data["clips"].items():
        clips[name] = {"duration": clip["duration"], "loop": clip["loop"], "priority": clip["priority"],
                       "markers": clip["markers"], "fps": clip["fps"]}
    spec = {
        "schemaVersion": 1,
        "placeId": PLACE_ID,
        "rigSchema": "creature-rig-1",
        "coordinateConversion": "(-Bx, Bz, By)",
        "name": cfg["templateName"],
        "body": cfg["body"],
        "importModelName": cfg["importModelName"],
        "sourceFBX": f"assets/models/{data['folder'].name}/{report['fbx']}",
        "fbxSha256": report["fbxSha256"],
        "folder": cfg["folder"],
        "brief": cfg["brief"],
        "hipHeight": 0,
        "rootPart": {"name": ROOT_PART, "center": root["center"], "size": root["size"]},
        "parts": parts,
        "joints": joints,
        "maps": report["maps"],
        "bounds": convert_bounds(report["bounds_min"], report["bounds_max"]),
        "triangles": report["triangles"],
        "clips": clips,
    }
    spec["specId"] = hashlib.sha256(json.dumps(spec, sort_keys=True, allow_nan=False).encode()).hexdigest()
    return spec


def clip_samples(clip: dict[str, Any], joints: list[str]) -> list[tuple[float, dict[str, tuple[Mat, Vec]]]]:
    """(time, {joint: (Blender rotation, Blender position)}) per keyframe, marker times included."""
    frames = []
    for key in clip["keyframes"]:
        pose = {}
        for j in joints:
            entry = key["pose"].get(j, {})
            pose[j] = (euler_xyz(entry.get("rot", [0, 0, 0])), [float(v) for v in entry.get("pos", [0, 0, 0])])
        frames.append((float(key["time"]), pose))
    for name, t in clip["markers"].items():
        if any(abs(ft - t) < 1e-6 for ft, _ in frames):
            continue
        i = next((k for k in range(1, len(frames)) if frames[k][0] > t), None)
        if i is None:
            raise ValueError(f"{clip['clip']}: marker {name} at {t} s is outside the clip")
        (t0, a), (t1, b) = frames[i - 1], frames[i]
        u = (t - t0) / (t1 - t0)
        frames.insert(i, (t, {j: (slerp(a[j][0], b[j][0], u), [x + (y - x) * u for x, y in zip(a[j][1], b[j][1])])
                              for j in joints}))
    return frames


def interpolation_error(a: dict[str, tuple[Mat, Vec]], b: dict[str, tuple[Mat, Vec]], u: float,
                        want: dict[str, tuple[Mat, Vec]]) -> tuple[float, float]:
    """Worst joint error (degrees, studs) of Roblox's linear key interpolation against a sample."""
    worst_a = worst_p = 0.0
    for j, (wr, wp) in want.items():
        worst_a = max(worst_a, angle_between(slerp(a[j][0], b[j][0], u), wr))
        worst_p = max(worst_p, max(abs(x + (y - x) * u - w) for x, y, w in zip(a[j][1], b[j][1], wp)))
    return worst_a, worst_p


def reduce_keys(samples: list[tuple[float, dict[str, tuple[Mat, Vec]]]], keep_times: list[float]
                ) -> tuple[list[int], float, float]:
    """Greedy key reduction: drop samples that linear interpolation reproduces within tolerance."""
    must = {i for i, (t, _) in enumerate(samples) if any(abs(t - k) < 1e-6 for k in keep_times)}
    must |= {0, len(samples) - 1}
    kept = [0]
    worst_a = worst_p = 0.0
    i = 0
    while i < len(samples) - 1:
        j = i + 1
        best = j
        errors = (0.0, 0.0)
        while j < len(samples):
            ta, tb = samples[i][0], samples[j][0]
            seg = (0.0, 0.0)
            ok = True
            for k in range(i + 1, j):
                e = interpolation_error(samples[i][1], samples[j][1], (samples[k][0] - ta) / (tb - ta), samples[k][1])
                seg = (max(seg[0], e[0]), max(seg[1], e[1]))
                if e[0] > KEY_ANGLE_DEGREES or e[1] > KEY_POSITION_STUDS:
                    ok = False
                    break
            if not ok:
                break
            best, errors = j, seg
            if j in must:
                break
            j += 1
        kept.append(best)
        worst_a, worst_p = max(worst_a, errors[0]), max(worst_p, errors[1])
        i = best
    return kept, worst_a, worst_p


def export_keys(clip: dict[str, Any], joints: list[str]) -> tuple[list[tuple[float, dict[str, tuple[Mat, Vec]]]], float, float]:
    samples = clip_samples(clip, joints)
    kept, worst_a, worst_p = reduce_keys(samples, list(clip["markers"].values()))
    return [samples[i] for i in kept], worst_a, worst_p


# ---------------------------------------------------------------- KeyframeSequence XML
def _item(parent: ET.Element, kind: str, name: str) -> tuple[ET.Element, ET.Element]:
    item = ET.SubElement(parent, "Item", {"class": kind})
    props = ET.SubElement(item, "Properties")
    ET.SubElement(props, "string", {"name": "Name"}).text = name
    return item, props


def _prop(props: ET.Element, kind: str, name: str, value: Any) -> None:
    ET.SubElement(props, kind, {"name": name}).text = str(value)


def keyframe_sequence(name: str, clip: dict[str, Any], spec: dict[str, Any], reduce: bool = True) -> str:
    joints = [j["name"] for j in spec["joints"]]
    children: dict[str, list[dict[str, Any]]] = {}
    for j in spec["joints"]:
        children.setdefault(j["part0"], []).append(j)
    root = ET.Element("roblox", {"version": "4"})
    seq, props = _item(root, "KeyframeSequence", name)
    _prop(props, "bool", "Loop", str(bool(clip["loop"])).lower())
    _prop(props, "token", "Priority", PRIORITY[clip["priority"]])
    for t, pose in export_keys(clip, joints)[0] if reduce else clip_samples(clip, joints):
        frame, fp = _item(seq, "Keyframe", "Keyframe")
        _prop(fp, "float", "Time", format(t, ".9g"))

        def add_pose(parent: ET.Element, part: str, joint: str | None) -> None:
            item, pp = _item(parent, "Pose", part)
            if joint is None:
                r, p = [[1.0, 0, 0], [0, 1.0, 0], [0, 0, 1.0]], [0.0, 0.0, 0.0]
            else:
                r, p = to_roblox_rot(pose[joint][0]), mat_vec(M, pose[joint][1])
            cf = ET.SubElement(pp, "CoordinateFrame", {"name": "CFrame"})
            for tag, v in zip("XYZ", p):
                ET.SubElement(cf, tag).text = format(v + 0.0, ".7g")
            for i in range(3):
                for k in range(3):
                    ET.SubElement(cf, f"R{i}{k}").text = format(r[i][k] + 0.0, ".7g")
            _prop(pp, "float", "Weight", 0 if joint is None else 1)
            _prop(pp, "token", "EasingStyle", 0)  # Linear
            _prop(pp, "token", "EasingDirection", 0)
            for child in children.get(part, []):
                add_pose(item, child["part1"], child["name"])

        add_pose(frame, ROOT_PART, None)
        for marker, mt in clip["markers"].items():
            if abs(mt - t) < 1e-6:
                _, mp = _item(frame, "KeyframeMarker", marker)
                _prop(mp, "string", "Value", "")
    return ET.tostring(root, encoding="unicode", xml_declaration=True) + "\n"


def read_keyframe_sequence(text: str) -> dict[str, Any]:
    """Parse an exported KeyframeSequence back: flags, and per keyframe its time, poses and markers."""
    root = ET.fromstring(text)
    seq = root.find("Item[@class='KeyframeSequence']")
    if seq is None:
        raise ValueError("no KeyframeSequence")

    def props(item: ET.Element) -> dict[str, ET.Element]:
        return {p.get("name"): p for p in item.find("Properties")}

    sp = props(seq)
    out: dict[str, Any] = {"name": sp["Name"].text, "loop": sp["Loop"].text == "true",
                           "priority": int(sp["Priority"].text), "keyframes": []}
    for frame in seq.findall("Item[@class='Keyframe']"):
        fp = props(frame)
        poses: dict[tuple[str, str], tuple[Mat, Vec, float]] = {}

        def walk(item: ET.Element, parent: str | None) -> None:
            pp = props(item)
            cf = pp["CFrame"]
            v = {c.tag: float(c.text) for c in cf}
            r = [[v[f"R{i}{k}"] for k in range(3)] for i in range(3)]
            name = pp["Name"].text
            if parent is not None:
                poses[(parent, name)] = (r, [v["X"], v["Y"], v["Z"]], float(pp["Weight"].text))
            for child in item.findall("Item[@class='Pose']"):
                walk(child, name)

        tops = frame.findall("Item[@class='Pose']")
        if len(tops) != 1 or props(tops[0])["Name"].text != ROOT_PART:
            raise ValueError("each keyframe needs one HumanoidRootPart pose")
        walk(tops[0], None)
        markers = [props(m)["Name"].text for m in frame.findall("Item[@class='KeyframeMarker']")]
        out["keyframes"].append({"time": float(fp["Time"].text), "poses": poses, "markers": markers})
    return out


def motor6d_parts(key: dict[str, Any], spec: dict[str, Any], rest: dict[str, Frame]) -> dict[str, Frame]:
    """Part CFrames for one parsed keyframe under the Motor6D rule, the root part held at rest."""
    posed = {ROOT_PART: rest[ROOT_PART]}
    for j in spec["joints"]:
        jf = Frame(t=j["position"])
        c0 = rest[j["part0"]].inverse() * jf
        c1 = rest[j["part1"]].inverse() * jf
        pr, pp, _ = key["poses"][(j["part0"], j["part1"])]
        posed[j["part1"]] = posed[j["part0"]] * c0 * Frame(pr, pp) * c1.inverse()
    return posed


def rest_frames(spec: dict[str, Any]) -> dict[str, Frame]:
    rest = {p["name"]: Frame(t=p["bounds"]["center"]) for p in spec["parts"]}
    rest[ROOT_PART] = Frame(t=spec["rootPart"]["center"])
    return rest


def check_reference(name: str, text: str, spec: dict[str, Any], reference: list[dict[str, Any]]) -> dict[str, Any]:
    """Compare an unreduced sequence, posed by the Motor6D rule, with Blender's posed part matrices."""
    parsed = read_keyframe_sequence(text)
    rest = rest_frames(spec)
    mesh_part = {p["mesh"]: p["name"] for p in spec["parts"]}
    worst_a = worst_p = 0.0
    for sample in reference:
        key = next((k for k in parsed["keyframes"] if abs(k["time"] - sample["time"]) < 1e-6), None)
        if key is None:
            raise ValueError(f"{name}: no keyframe at reference time {sample['time']}")
        posed = motor6d_parts(key, spec, rest)
        if set(sample["parts"]) != set(mesh_part):
            raise ValueError(f"{name}: reference parts differ from the spec")
        for mesh, m in sample["parts"].items():
            want = Frame(to_roblox_rot(m["r"]), mat_vec(M, m["t"])) * rest[mesh_part[mesh]]
            got = posed[mesh_part[mesh]]
            worst_a = max(worst_a, angle_between(want.r, got.r))
            worst_p = max(worst_p, max(abs(a - b) for a, b in zip(want.t, got.t)))
    if worst_a > CHECK_ANGLE_DEGREES or worst_p > CHECK_POSITION_STUDS:
        raise ValueError(f"{name}: differs from Blender's pose by {worst_a:.4f} deg / {worst_p:.4f} studs")
    return {"samples": len(reference), "maxAngleDeg": round(worst_a, 4), "maxPositionStuds": round(worst_p, 5)}


def check_clip(name: str, clip: dict[str, Any], spec: dict[str, Any], text: str) -> dict[str, Any]:
    """Pose every keyframe both ways and compare the parts: Blender FK (converted) vs Motor6D rule."""
    parsed = read_keyframe_sequence(text)
    if parsed["name"] != name or parsed["loop"] != bool(clip["loop"]) or parsed["priority"] != PRIORITY[clip["priority"]]:
        raise ValueError(f"{name}: sequence flags don't round-trip")
    joints = spec["joints"]
    samples, key_angle, key_position = export_keys(clip, [j["name"] for j in joints])
    if len(samples) != len(parsed["keyframes"]):
        raise ValueError(f"{name}: keyframe count mismatch")
    rest_pivot_b = {j["name"]: [-j["position"][0], j["position"][2], j["position"][1]] for j in joints}
    hrp = Frame(t=spec["rootPart"]["center"])
    rest = {p["name"]: Frame(t=p["bounds"]["center"]) for p in spec["parts"]}
    rest[ROOT_PART] = hrp
    worst_a = worst_p = 0.0
    for (t, pose), key in zip(samples, parsed["keyframes"]):
        if abs(t - key["time"]) > 1e-6:
            raise ValueError(f"{name}: keyframe time mismatch at {t}")
        # Blender: part transform G (rest world -> posed world), composed down the tree
        g = {"RootPart": Frame()}
        rb = {ROOT_PART: hrp}
        for j in joints:
            r, pos = pose[j["name"]]
            piv = rest_pivot_b[j["name"]]
            local = Frame(t=add(piv, pos)) * Frame(r=r) * Frame(t=[-v for v in piv])
            p0 = "RootPart" if j["part0"] == ROOT_PART else j["part0"]
            g[j["part1"]] = g[p0] * local
            # Roblox: part1 = part0 * C0 * Transform * C1^-1
            jf = Frame(t=j["position"])
            c0 = rest[j["part0"]].inverse() * jf
            c1 = rest[j["part1"]].inverse() * jf
            pr, pp, weight = key["poses"][(j["part0"], j["part1"])]
            if weight != 1:
                raise ValueError(f"{name}: pose {j['part1']} weight {weight}")
            rb[j["part1"]] = rb[j["part0"]] * c0 * Frame(pr, pp) * c1.inverse()
        for part in rest:
            if part == ROOT_PART:
                continue
            gb = g[part]
            want = Frame(to_roblox_rot(gb.r), mat_vec(M, gb.t)) * rest[part]
            got = rb[part]
            worst_a = max(worst_a, angle_between(want.r, got.r))
            worst_p = max(worst_p, max(abs(a - b) for a, b in zip(want.t, got.t)))
    markers = {m: k["time"] for k in parsed["keyframes"] for m in k["markers"]}
    if set(markers) != set(clip["markers"]) or any(abs(markers[m] - clip["markers"][m]) > 1e-6 for m in markers):
        raise ValueError(f"{name}: markers {markers} != {clip['markers']}")
    if worst_a > CHECK_ANGLE_DEGREES or worst_p > CHECK_POSITION_STUDS:
        raise ValueError(f"{name}: Motor6D check off by {worst_a:.4f} deg / {worst_p:.4f} studs")
    return {"keyframes": len(samples), "samples": len(clip["keyframes"]), "maxAngleDeg": round(worst_a, 5),
            "maxPositionStuds": round(worst_p, 6), "keyAngleDeg": round(key_angle, 3),
            "keyPositionStuds": round(key_position, 4), "markers": markers}


def pose_check(key: str, data: dict[str, Any], spec: dict[str, Any]) -> Path:
    """Write the Studio pose check: Blender's posed parts (Roblox axes) at POSE_CHECKS, with clip IDs."""
    cfg = data["cfg"]
    uploaded = json.loads(UPLOADED.read_text(encoding="utf-8")).get("animations", {})
    ids = {}
    for name in cfg["clips"]:
        asset = uploaded.get(f"{cfg['body']}/{name}")
        if not asset:
            raise ValueError(f"{cfg['body']}/{name} isn't in uploaded-assets.json; upload the clips first")
        ids[name] = str(asset)
    mesh_part = {p["mesh"]: p["name"] for p in spec["parts"]}
    poses = []
    for clip, t in cfg["poseChecks"]:
        samples = data["reference"]["clips"][clip]
        t = samples[-1]["time"] if t is None else t
        sample = next((s for s in samples if abs(s["time"] - t) < 1e-6), None)
        if sample is None:
            raise ValueError(f"{clip} has no reference sample at {t} s")
        kept = [k for k, _ in export_keys(data["clips"][clip], [j["name"] for j in spec["joints"]])[0]]
        if not any(abs(k - t) < 1e-6 for k in kept):
            raise ValueError(f"{clip} at {t} s isn't a kept key, so Roblox would blend it")
        parts = {}
        for mesh, m in sample["parts"].items():
            r = to_roblox_rot(m["r"])
            parts[mesh_part[mesh]] = {"r": [round(v, 7) for row in r for v in row],
                                      "t": [round(v, 6) for v in mat_vec(M, m["t"])]}
        poses.append({"clip": clip, "animationId": ids[clip], "time": t, "parts": parts})
    markers = [{"clip": clip, "animationId": ids[clip], "name": name, "time": t}
               for clip in cfg["clips"] for name, t in data["clips"][clip]["markers"].items()]
    check = {"placeId": PLACE_ID, "folder": cfg["folder"], "name": cfg["templateName"], "poses": poses,
             "markers": markers}
    template = CHECK_TEMPLATE.read_text(encoding="utf-8")
    if "__CHECK_DATA__" not in template:
        raise ValueError("check_creature_poses.luau has no __CHECK_DATA__ marker")
    out = HERE / "out" / f"check_{key}_poses.generated.luau"
    out.parent.mkdir(exist_ok=True)
    payload = json.dumps(check, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    out.write_text(template.replace("__CHECK_DATA__", luau_string(payload)), encoding="utf-8", newline="\n")
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("body", choices=sorted(BODIES))
    parser.add_argument("--pose-check", action="store_true", help="also write the Studio pose check (needs the upload)")
    args = parser.parse_args()
    data = load_body(args.body)
    spec = build_spec(data)
    lines = []
    for name, clip in data["clips"].items():
        blender = check_reference(name, keyframe_sequence(name, clip, spec, reduce=False), spec,
                                  data["reference"]["clips"][name])
        text = keyframe_sequence(name, clip, spec)
        result = check_clip(name, clip, spec, text)
        path = data["folder"] / "anims" / f"{name}.rbxmx"
        path.write_text(text, encoding="utf-8", newline="\n")
        lines.append(f"  {name}: {result['keyframes']} of {result['samples']} samples kept "
                     f"(worst {result['keyAngleDeg']} deg / {result['keyPositionStuds']} studs), markers {result['markers']}, "
                     f"Motor6D check {result['maxAngleDeg']} deg / {result['maxPositionStuds']} studs; "
                     f"vs Blender ({blender['samples']} samples) {blender['maxAngleDeg']} deg / "
                     f"{blender['maxPositionStuds']} studs")
    spec_path = HERE / f"{args.body}-install-spec.json"
    spec_path.write_text(json.dumps(spec, indent=2) + "\n", encoding="utf-8", newline="\n")
    template = TEMPLATE.read_text(encoding="utf-8")
    if "__INSTALL_SPEC__" not in template:
        raise ValueError("install_creature.luau has no __INSTALL_SPEC__ marker")
    out = HERE / "out" / f"install_{args.body}.generated.luau"
    out.parent.mkdir(exist_ok=True)
    payload = json.dumps(spec, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
    out.write_text(template.replace("__INSTALL_SPEC__", luau_string(payload)), encoding="utf-8", newline="\n")
    print(f"{spec['name']}: {len(spec['parts'])} parts, {len(spec['joints'])} Motor6Ds, {spec['triangles']} triangles; "
          f"root part {[round(v, 3) for v in spec['rootPart']['size']]} at {[round(v, 3) for v in spec['rootPart']['center']]}")
    print("\n".join(lines))
    print(f"wrote {spec_path.relative_to(REPO).as_posix()}, {out.relative_to(REPO).as_posix()} and anims/*.rbxmx")
    if args.pose_check:
        print(f"wrote {pose_check(args.body, data, spec).relative_to(REPO).as_posix()}")


if __name__ == "__main__":
    main()
