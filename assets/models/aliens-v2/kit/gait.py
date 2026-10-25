"""Procedural pose authoring, shaded previews and motion diagnostics for alien-rig-2.

Numpy only: run with Blender's bundled Python. Bodies need <slug>/.runtime/meshes.npz
from kit/dump_meshes.py. Rotations follow anim.py: degrees XYZ (Rz @ Ry @ Rx) in
world-aligned rest axes, so a joint's local rotation is parent_world.T @ child_world.
Blender axes: +Z up, front -Y, the character's right is -X.

Poses are authored in world terms (a segment's direction and roll) and converted to
joint Eulers here, which keeps elbows and knees true hinges and lets the head hold
a fixed world orientation however the torso moves.
"""
import copy
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import numpy as np  # noqa: E402
from geometry import euler_matrix, transform_points, write_json  # noqa: E402
from rig import JOINTS, pose_matrices  # noqa: E402

LIGHT = np.array([0.45, 0.35, 0.82]) / np.linalg.norm([0.45, 0.35, 0.82])


def to_euler(r):
    """Inverse of geometry.euler_matrix (Rz @ Ry @ Rx), degrees."""
    y = math.asin(float(np.clip(-r[2, 0], -1, 1)))
    if abs(math.cos(y)) > 1e-7:
        x = math.atan2(r[2, 1], r[2, 2])
        z = math.atan2(r[1, 0], r[0, 0])
    else:
        x = math.atan2(-r[1, 2], r[1, 1])
        z = 0.0
    return [math.degrees(x), math.degrees(y), math.degrees(z)]


def rot_x(d):
    return euler_matrix([d, 0, 0])


def rot_y(d):
    return euler_matrix([0, d, 0])


def rot_z(d):
    return euler_matrix([0, 0, d])


def unit(v):
    v = np.asarray(v, float)
    n = np.linalg.norm(v)
    if not np.isfinite(n) or n < 1e-9:
        raise ValueError(f"cannot normalise {v}")
    return v / n


def perpendicular(v, hint=(0.0, 0.0, -1.0)):
    """Unit vector perpendicular to v, as close to hint as possible."""
    v = unit(v)
    for candidate in (hint, (0.0, -1.0, 0.0), (1.0, 0.0, 0.0)):
        q = np.asarray(candidate, float) - v * np.dot(candidate, v)
        if np.linalg.norm(q) > 1e-6:
            return unit(q)
    raise AssertionError


def axis_angle(axis, degrees):
    x, y, z = unit(axis)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    a = math.radians(degrees)
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * (k @ k)


def frame(a0, b0, a, b):
    """Rotation taking rest axis a0 to a and rest b0 (made perpendicular) towards b."""

    def basis(p, q):
        p = unit(p)
        q = np.asarray(q, float) - p * (np.dot(q, p))
        q = unit(q) if np.linalg.norm(q) > 1e-6 else perpendicular(p)
        return np.column_stack((p, q, np.cross(p, q)))

    return basis(a, b) @ basis(a0, b0).T


def smoothstep(u):
    u = float(np.clip(u, 0, 1))
    return u * u * (3 - 2 * u)


def hermite(p0, p1, m0, m1, u):
    u2, u3 = u * u, u * u * u
    return (2 * u3 - 3 * u2 + 1) * p0 + (u3 - 2 * u2 + u) * m0 + (-2 * u3 + 3 * u2) * p1 + (u3 - u2) * m1


def spline(points, u, start_tangent, end_tangent):
    """Cubic Hermite through (u, value) points; Catmull-Rom tangents inside.

    Tangents are d(value)/du. The end tangents are given so a swing joins the
    stance with matching velocity.
    """
    us = [p[0] for p in points]
    vs = [np.asarray(p[1], float) for p in points]
    n = len(points)
    tangents = []
    for i in range(n):
        if i == 0:
            tangents.append(np.asarray(start_tangent, float))
        elif i == n - 1:
            tangents.append(np.asarray(end_tangent, float))
        else:
            tangents.append((vs[i + 1] - vs[i - 1]) / (us[i + 1] - us[i - 1]))
    u = float(np.clip(u, us[0], us[-1]))
    for i in range(n - 1):
        if u <= us[i + 1] or i == n - 2:
            h = us[i + 1] - us[i]
            s = (u - us[i]) / h
            return hermite(vs[i], vs[i + 1], tangents[i] * h, tangents[i + 1] * h, s)
    raise AssertionError


class Mesh:
    def __init__(self, vertices, triangles, part, colour, name):
        self.vertices, self.tris, self.part, self.colour, self.name = vertices, triangles, part, colour, name


class Body:
    def __init__(self, folder):
        self.folder = Path(folder).resolve()
        self.config = json.loads((self.folder / "body.json").read_text())
        self.rig = json.loads((self.folder / f"rig-{self.config['body']}.json").read_text())
        self.J = {k: np.array(v["position"], float) for k, v in self.rig["joints"].items()}
        archive = np.load(self.folder / ".runtime" / "meshes.npz")
        meta = json.loads(str(archive["meta"]))
        self.meshes = [
            Mesh(archive[f"v{i}"], archive[f"t{i}"], m["part"], m["colour"], m["name"]) for i, m in enumerate(meta)
        ]
        palette = json.loads((self.folder / self.config.get("palette", "../../aliens/palette.json")).read_text())
        self.palette = {
            name: np.array([int(spec["srgb_hex"].lstrip("#")[i : i + 2], 16) for i in (0, 2, 4)], float)
            for name, spec in palette["materials"].items()
        }
        equipment = self.rig.get("equipment") or {}
        self.handle = equipment.get("handleName")
        self.handle_limb = equipment.get("limb")

    # Pose plumbing -----------------------------------------------------------
    def blank(self):
        pose = {k: [0.0, 0.0, 0.0] for k in JOINTS}
        pose["Root"] = {"rot": [0.0, 0.0, 0.0], "pos": [0.0, 0.0, 0.0]}
        return pose

    def mats(self, pose):
        return pose_matrices(self.rig["joints"], pose)

    def world_rotation(self, pose, part):
        return self.mats(pose)[part][:3, :3]

    def pivot(self, pose, joint):
        """World position of a joint pivot and its parent's world rotation."""
        j = self.rig["joints"][joint]
        m = self.mats(pose)[j["part0"]]
        return transform_points([self.J[joint]], m)[0], m[:3, :3]

    def set_world(self, pose, joint, world):
        """Give the joint's child segment this world rotation."""
        _, parent = self.pivot(pose, joint)
        value = to_euler(parent.T @ world)
        if joint == "Root":
            pose["Root"]["rot"] = value
        else:
            pose[joint] = value

    def leg(self, pose, side, ankle, foot_world, knee_dir=(0, -1, 0)):
        """Two-bone IK to an ankle target with a hinge knee, then a world foot rotation."""
        hip, knee, ank = side + "Hip", side + "Knee", side + "Ankle"
        h, _ = self.pivot(pose, hip)
        thigh0, shin0 = self.J[knee] - self.J[hip], self.J[ank] - self.J[knee]
        l1, l2 = np.linalg.norm(thigh0), np.linalg.norm(shin0)
        hinge0 = unit(np.cross(thigh0, shin0))
        delta = np.asarray(ankle, float) - h
        if np.linalg.norm(delta) < 1e-6:
            raise ValueError(f"{side} ankle target is at the hip")
        d = float(np.clip(np.linalg.norm(delta), abs(l1 - l2) + 1e-3, (l1 + l2) * 0.995))
        direction = unit(delta)
        along = (d * d + l1 * l1 - l2 * l2) / (2 * d)
        height = math.sqrt(max(0.0, l1 * l1 - along * along))
        k = h + direction * along + perpendicular(direction, knee_dir) * height
        a = h + direction * d
        hinge = unit(np.cross(k - h, a - k))
        self.set_world(pose, hip, frame(thigh0, hinge0, k - h, hinge))
        self.set_world(pose, knee, frame(shin0, hinge0, a - k, hinge))
        self.set_world(pose, ank, foot_world)
        return d / (l1 + l2)

    def arm(self, pose, side, upper_dir, fore_dir, fore_down=None, wrist=(0, 0, 0)):
        """Place an arm by world segment directions.

        The elbow is a fixed hinge: the upper arm comes from the plane the two
        directions bend in, with the forearm's rest -Z side (blade or claws) towards
        the upper arm. fore_down, if given, then only turns the forearm about its own
        long axis so that side faces fore_down, as a forearm twists.
        """
        s = 1.0 if side == "Left" else -1.0
        rest_axis, rest_side = np.array([s, 0.0, 0.0]), np.array([0.0, 0.0, -1.0])
        upper_dir, fore_dir = unit(upper_dir), unit(fore_dir)
        cosine = float(np.clip(np.dot(fore_dir, upper_dir), -1, 1))
        bend_side = upper_dir - fore_dir * cosine
        if np.linalg.norm(bend_side) < 1e-4:
            # Straight or fully folded: no bend plane, so use the requested side.
            bend_side = perpendicular(fore_dir, fore_down if fore_down is not None else rest_side)
        hinged = frame(rest_axis, rest_side, fore_dir, bend_side)
        # Rotating about the hinge (rest axis x rest side) by the elbow angle takes
        # the forearm direction onto the upper arm's, including at 180 degrees.
        upper = axis_angle(hinged @ np.cross(rest_axis, rest_side), math.degrees(math.acos(cosine))) @ hinged
        fore = hinged if fore_down is None else frame(rest_axis, rest_side, fore_dir, fore_down)
        self.set_world(pose, side + "Shoulder", upper)
        self.set_world(pose, side + "Elbow", fore)
        pose[side + "Wrist"] = list(wrist)

    # Geometry queries ---------------------------------------------------------
    def part_vertices(self, pose, part, mats=None):
        mats = mats or self.mats(pose)
        out = []
        for m in self.meshes:
            owner = self.handle_limb if m.part == self.handle else m.part
            if m.part == part:
                out.append(transform_points(m.vertices, mats[owner]))
        return np.concatenate(out) if out else np.zeros((0, 3))

    def point(self, pose, part, rest_point, mats=None):
        mats = mats or self.mats(pose)
        return transform_points([rest_point], mats[part])[0]

    # Preview -------------------------------------------------------------------
    def render(self, pose, direction, size=300, scale=None, target=None, up=(0, 0, 1), ground=True, travel=0.0):
        forward = unit(direction)
        right = unit(np.cross(forward, up))
        upv = np.cross(right, forward)
        mats = self.mats(pose)
        scale = scale or 8.5 / size
        target = np.array(target if target is not None else [0, 0, 3.2], float)
        depth = np.full((size, size), np.inf)
        rgb = np.empty((size, size, 3), np.uint8)
        rgb[:] = (205, 205, 210)
        if ground:
            # Ground ticks every stud, moving with the travel so planted feet read as still.
            for g in np.arange(-12, 12, 1.0):
                p = np.array([0, g + (travel % 1.0), 0]) - target
                px, py = size / 2 + p @ right / scale, size / 2 - p @ upv / scale
                if 0 <= px < size and 0 <= py < size:
                    rgb[int(py) : int(py) + 2, max(0, int(px) - 1) : int(px) + 2] = (120, 120, 130)
            p = -target
            gy = int(size / 2 - p @ upv / scale)
            if 0 <= gy < size and abs(forward[2]) < 0.5:
                rgb[gy, :] = (150, 150, 160)
        for m in self.meshes:
            owner = self.handle_limb if m.part == self.handle else m.part
            v = transform_points(m.vertices, mats[owner])
            p = v - target
            proj = np.column_stack((size / 2 + p @ right / scale, size / 2 - p @ upv / scale, p @ forward))
            base = np.clip(self.palette[m.colour] * 1.9 + 25, 0, 255)
            glow = m.colour == "Crimson"
            for tri in m.tris:
                a, b, c = proj[tri]
                n = np.cross(v[tri[1]] - v[tri[0]], v[tri[2]] - v[tri[0]])
                nn = np.linalg.norm(n)
                if nn < 1e-12:
                    continue
                n /= nn
                if np.dot(n, forward) > 0:
                    n = -n
                shade = 1.0 if glow else 0.45 + 0.75 * max(0.0, float(np.dot(n, LIGHT)))
                colour = np.clip(base * shade, 0, 255).astype(np.uint8)
                x0 = max(0, int(np.floor(min(a[0], b[0], c[0]))))
                x1 = min(size, int(np.ceil(max(a[0], b[0], c[0]))))
                y0 = max(0, int(np.floor(min(a[1], b[1], c[1]))))
                y1 = min(size, int(np.ceil(max(a[1], b[1], c[1]))))
                if x0 >= x1 or y0 >= y1:
                    continue
                denom = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
                if abs(denom) < 1e-12:
                    continue
                yy, xx = np.mgrid[y0:y1, x0:x1]
                xx = xx + 0.5
                yy = yy + 0.5
                wa = ((b[1] - c[1]) * (xx - c[0]) + (c[0] - b[0]) * (yy - c[1])) / denom
                wb = ((c[1] - a[1]) * (xx - c[0]) + (a[0] - c[0]) * (yy - c[1])) / denom
                wc = 1 - wa - wb
                z = wa * a[2] + wb * b[2] + wc * c[2]
                inside = (wa >= -1e-9) & (wb >= -1e-9) & (wc >= -1e-9)
                region = depth[y0:y1, x0:x1]
                visible = inside & (z < region)
                region[visible] = z[visible]
                rgb[y0:y1, x0:x1][visible] = colour
        return rgb


VIEWS = {
    "left": (1, 0, 0),
    "front": (0, 1, 0),
    "three-quarter": (0.75, 0.75, -0.25),
    "top": (0, 0.001, -1),
}


def sheet(body, poses, path, views=("left", "front", "three-quarter"), size=260, travel_speed=0.0, times=None, **render):
    """Rows are views, columns are poses; extra keywords (scale, target) go to Body.render."""
    from compare import contact_sheet

    images = []
    for view in views:
        for i, pose in enumerate(poses):
            travel = travel_speed * (times[i] if times else 0.0)
            images.append(body.render(pose, VIEWS.get(view, view), size=size, travel=travel, **render))
    contact_sheet(images, path, columns=len(poses))


def unwrap(keys):
    """Keep Euler channels continuous between keys (shortest +/-360 branch)."""
    for i in range(1, len(keys)):
        for joint, v in keys[i]["joints"].items():
            current = v["rot"] if isinstance(v, dict) else v
            prev = keys[i - 1]["joints"][joint]
            prev = prev["rot"] if isinstance(prev, dict) else prev
            for a in range(3):
                current[a] += 360 * round((prev[a] - current[a]) / 360)


def euler_jumps(keys):
    """Largest per-key change of any Euler channel (large values mean a gimbal flip)."""
    worst = (0.0, None, None)
    for i in range(1, len(keys)):
        for joint, v in keys[i]["joints"].items():
            cur = np.array(v["rot"] if isinstance(v, dict) else v)
            prev = keys[i - 1]["joints"][joint]
            prev = np.array(prev["rot"] if isinstance(prev, dict) else prev)
            jump = float(np.max(np.abs(cur - prev)))
            if jump > worst[0]:
                worst = (jump, joint, keys[i]["time"])
    return worst


def key(time, pose, easing="Linear"):
    return {"time": round(float(time), 6), "easing": easing, "direction": "InOut", "joints": copy.deepcopy(pose)}


def save_clip(body, name, keys, loop, priority, markers=None, refs=None, **more):
    unwrap(keys)
    if loop:
        keys[-1]["joints"] = copy.deepcopy(keys[0]["joints"])
    data = {
        "schema": "alien-anim-1",
        "body": body.config["body"],
        "clip": name,
        "loop": loop,
        "priority": priority,
        "keyframes": keys,
        "markers": markers or [],
        "refs": refs or [],
        **more,
    }
    write_json(body.folder / "anims" / f"{name}.json", data)
    return data
