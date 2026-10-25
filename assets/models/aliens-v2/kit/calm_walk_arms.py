"""Replace a walk clip's arm motion with a held idle carry plus a small counter-swing.

The fitted walks swept both arms in big arcs that crossed in front of the body on
every step (human review 2026-10-25: "very unnatural and makes them a lot less
scary"). This keeps the legs, Root and Neck exactly, holds each arm in the
alien's idle pose (first idle keyframe: shoulders, elbows, wrists) and adds a
forward/back swing of SWING_DEGREES about the world X axis through the shoulder,
on top of a small constant forward raise (CARRY_FORWARD_DEGREES), in opposition to the legs: the right arm is most forward when the left foot
contacts and vice versa. Waist twist and roll are scaled by WAIST_TWIST_SCALE so
the torso no longer throws the arms across. Output keys are 60 fps Linear.

Contact timing comes from the ankle joints' world height (lowest = planted). Run:
    blender --background --factory-startup --python assets/models/aliens-v2/kit/calm_walk_arms.py -- scythe brute lancer
The original walk source is kept in <slug>/.runtime/calm-arms/walk.json.
"""
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import numpy as np  # noqa: E402
from anim import Clip  # noqa: E402
from geometry import euler_matrix  # noqa: E402
from rig import pose_matrices  # noqa: E402

FPS = 60
# Swing amplitude per body, degrees either side of the idle carry.
SWING_DEGREES = {"Scythe": 12.0, "Brute": 9.0, "Lancer": 7.0}
# Constant forward raise of the carried arms, degrees: a ready, predatory carry
# like the reference walk sheets instead of arms hanging straight down.
CARRY_FORWARD_DEGREES = {"Scythe": 20.0, "Brute": 12.0, "Lancer": 0.0}
WAIST_TWIST_SCALE = 0.4
ARM_JOINTS = ("Shoulder", "Elbow", "Wrist")


def matrix_to_euler(m):
    """Inverse of geometry.euler_matrix (Rz @ Ry @ Rx), degrees."""
    y = math.asin(max(-1.0, min(1.0, -m[2, 0])))
    x = math.atan2(m[2, 1], m[2, 2])
    z = math.atan2(m[1, 0], m[0, 0])
    return [math.degrees(x), math.degrees(y), math.degrees(z)]


def rot_x(degrees):
    r = math.radians(degrees)
    c, s = math.cos(r), math.sin(r)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ankle_heights(rig, clip, times):
    heights = {"Left": [], "Right": []}
    for t in times:
        mats = pose_matrices(rig["joints"], clip.pose(t))
        for side in heights:
            joint = rig["joints"][f"{side}Ankle"]
            m = np.asarray(mats[joint["part1"]])
            p = m[:3, :3] @ np.asarray(joint["position"], float) + m[:3, 3]
            heights[side].append(float(p[2]))
    return heights


def main(slug):
    folder = HERE.parent / slug
    config = json.loads((folder / "body.json").read_text())
    body = config["body"]
    rig = json.loads((folder / f"rig-{body}.json").read_text())
    walk_path = folder / "anims" / "walk.json"
    backup = folder / ".runtime" / "calm-arms" / "walk.json"
    backup.parent.mkdir(parents=True, exist_ok=True)
    if not backup.exists():
        backup.write_text(walk_path.read_text())
    source = json.loads(backup.read_text())
    walk = Clip(source)
    idle = Clip(json.loads((folder / "anims" / "idle.json").read_text()))
    carry = idle.pose(0.0)
    T = walk.duration

    probe = np.arange(0, T, 1 / 120)
    heights = ankle_heights(rig, walk, probe)
    left = np.array(heights["Left"])
    planted = left <= left.min() + 0.03
    # Left contact = first planted sample after a lifted one (cyclic).
    starts = [i for i in range(len(probe)) if planted[i] and not planted[i - 1]]
    left_contact = float(probe[starts[0]]) if starts else float(probe[int(np.argmin(left))])
    amplitude = SWING_DEGREES[body]

    keys = []
    times = [float(t) for t in np.arange(0, T, 1 / FPS) if T - t > 1e-6] + [T]
    for t in times:
        pose = walk.pose(t if t < T else 0.0)
        phase = 2 * math.pi * (t - left_contact) / T
        # Right arm forward (negative X rotation) at left contact; left arm opposite.
        swing = {"Right": -amplitude * math.cos(phase), "Left": amplitude * math.cos(phase)}
        for side in ("Left", "Right"):
            base = euler_matrix(carry[f"{side}Shoulder"])
            raised = rot_x(-CARRY_FORWARD_DEGREES[body]) @ base
            pose[f"{side}Shoulder"] = matrix_to_euler(rot_x(swing[side]) @ raised)
            pose[f"{side}Elbow"] = list(carry[f"{side}Elbow"])
            pose[f"{side}Wrist"] = list(carry[f"{side}Wrist"])
        waist = list(pose["Waist"])
        pose["Waist"] = [waist[0], waist[1] * WAIST_TWIST_SCALE, waist[2] * WAIST_TWIST_SCALE]
        keys.append({"time": round(t, 6), "easing": "Linear", "direction": "InOut", "joints": pose})
    keys[-1]["joints"] = json.loads(json.dumps(keys[0]["joints"]))
    out = dict(source)
    out["keyframes"] = keys
    out["calmArms"] = {"tool": "kit/calm_walk_arms.py", "swingDegrees": amplitude, "leftContact": left_contact,
                       "carryForwardDegrees": CARRY_FORWARD_DEGREES[body],
                       "waistTwistScale": WAIST_TWIST_SCALE, "carryFrom": "anims/idle.json keyframes[0]"}
    Clip(out)
    walk_path.write_text(json.dumps(out, indent=1))
    print(f"CALMED {slug}: left contact {left_contact:.3f}s of {T}s, swing ±{amplitude}°, {len(keys)} keys")


if __name__ == "__main__":
    for slug in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]):
        main(slug)
