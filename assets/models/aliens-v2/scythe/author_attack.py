"""Scythe attack: an overhead chop that leads with the blade's sharp inner edge.

Human review 2026-10-25: the old (reference-fitted) attack swung the blade down
flat. Its windup held the blade's face towards the target and the forearm only
rolled onto the edge halfway down, so the fastest part of the swing led with the
flat. Here the blade stays in the swing plane for the whole chop: the forearm's
blade side (rest -Z) always faces the direction the forearm sweeps, so the tip and
the crimson inner edge lead from the windup over the head, through the strike, to
the follow-through. The feet step into a split stance and stay planted, the torso
coils and uncoils, and the head keeps its eyes on the target.

Timing matches GameConfig.ENEMIES.SwordAlien (attackWindupSeconds 0.5): the Strike
marker is at 0.50 s. The clip starts and ends on the idle's first pose.

Run with Blender's Python (numpy), after kit/dump_meshes.py:
    "<blender>/4.4/python/bin/python.exe" assets/models/aliens-v2/scythe/author_attack.py [--preview]
Then export and validate: python -B assets/models/aliens-v2/kit/run_anim.py scythe attack
"""
import json
import math
import sys
from pathlib import Path

F = Path(__file__).resolve().parent
sys.path.insert(0, str(F.parent / "kit"))
sys.path.insert(0, str(F))
import numpy as np  # noqa: E402
from anim import Clip, rotation_lerp  # noqa: E402
from gait import Body, euler_jumps, key, rot_x, rot_z, save_clip, sheet, to_euler  # noqa: E402
from geometry import euler_matrix  # noqa: E402
from rig import JOINTS  # noqa: E402

FPS = 60
DURATION = 1.15
STRIKE = 0.50  # Strike marker; the server applies the hit at attackWindupSeconds
BLEND_IN = 0.12  # seconds to leave the idle pose
BLEND_OUT = 0.20  # seconds to settle back onto it
HEAD_IN = 0.26  # seconds to ease the head out of the idle's tilt
HEAD_OUT = 0.30
BLADE_CLEARANCE = 0.12  # the blade may not go lower than this above the ground

# Keyed parameters. Arm angles are degrees from straight down, positive forward
# (past 180 the segment points up and back); spreads are outward degrees.
# Yaw: positive turns the right shoulder forward.
KEYS = [
    # time, easing into this key
    (0.00, "InOut", dict(root=(0, 0.0, -0.03), pelvis_pitch=0, pelvis_yaw=0, chest_pitch=6, chest_yaw=0, head_pitch=8,
                          r_up=(12, 22), r_fo=(22, 16), l_up=(10, 14), l_fo=(30, 10))),
    (0.14, "InOut", dict(root=(0, 0.05, -0.28), pelvis_pitch=6, pelvis_yaw=-8, chest_pitch=8, chest_yaw=-18, head_pitch=10,
                          r_up=(85, 34), r_fo=(140, 18), l_up=(40, 12), l_fo=(70, 8))),
    (0.28, "InOut", dict(root=(0, 0.18, -0.55), pelvis_pitch=12, pelvis_yaw=-16, chest_pitch=10, chest_yaw=-34, head_pitch=12,
                          r_up=(140, 42), r_fo=(196, 16), l_up=(72, 10), l_fo=(96, 4))),
    (0.42, "InOut", dict(root=(0, 0.24, -0.62), pelvis_pitch=13, pelvis_yaw=-18, chest_pitch=8, chest_yaw=-40, head_pitch=12,
                          r_up=(146, 44), r_fo=(206, 16), l_up=(76, 10), l_fo=(100, 4))),
    (STRIKE, "In", dict(root=(0, -0.55, -0.88), pelvis_pitch=18, pelvis_yaw=12, chest_pitch=40, chest_yaw=20, head_pitch=22,
                          r_up=(76, 14), r_fo=(82, 10), l_up=(-35, 16), l_fo=(8, 10))),
    (0.69, "Out", dict(root=(0, -0.45, -0.70), pelvis_pitch=15, pelvis_yaw=14, chest_pitch=32, chest_yaw=24, head_pitch=20,
                          r_up=(48, 14), r_fo=(64, 10), l_up=(-25, 16), l_fo=(20, 10))),
    (0.91, "InOut", dict(root=(0, -0.15, -0.30), pelvis_pitch=6, pelvis_yaw=5, chest_pitch=14, chest_yaw=8, head_pitch=12,
                          r_up=(22, 20), r_fo=(40, 14), l_up=(5, 14), l_fo=(30, 10))),
    (DURATION, "InOut", dict(root=(0, 0.0, -0.03), pelvis_pitch=0, pelvis_yaw=0, chest_pitch=6, chest_yaw=0, head_pitch=8,
                          r_up=(12, 22), r_fo=(22, 16), l_up=(10, 14), l_fo=(30, 10))),
]
# Steps: (start, end, (x, y) offset from the idle foot place at the end, lift).
# Negative y is forward. Between steps a foot stays planted where it landed.
STEPS = {
    "Left": [(0.02, 0.24, (0.15, -1.10), 0.35), (0.86, 1.08, (0.0, 0.0), 0.25)],
    "Right": [(0.07, 0.27, (-0.10, 0.55), 0.18), (0.89, 1.11, (0.0, 0.0), 0.15)],
}


def ease(u, style):
    u = min(max(u, 0.0), 1.0)
    if style == "In":
        return u * u
    if style == "Out":
        return 1 - (1 - u) * (1 - u)
    return u * u * (3 - 2 * u)


def params_at(t):
    for (t0, _, a), (t1, style, b) in zip(KEYS, KEYS[1:]):
        if t <= t1 + 1e-9:
            e = ease((t - t0) / (t1 - t0), style)
            return {name: np.asarray(a[name], float) + (np.asarray(b[name], float) - np.asarray(a[name], float)) * e for name in a}
    return {k: np.asarray(v, float) for k, v in KEYS[-1][2].items()}


def foot_offset(side, t):
    place = np.zeros(2)
    for t0, t1, target, lift in STEPS[side]:
        target = np.asarray(target, float)
        if t < t0:
            break
        if t <= t1:
            u = (t - t0) / (t1 - t0)
            xy = place + (target - place) * ease(u, "InOut")
            return np.array([*xy, lift * math.sin(math.pi * u)])
        place = target
    return np.array([*place, 0.0])


def head_weight(t):
    """0 = the idle's head orientation, 1 = the attack's level, target-locked head."""
    if t < HEAD_IN:
        return ease(t / HEAD_IN, "InOut")
    if t > DURATION - HEAD_OUT:
        return ease((DURATION - t) / HEAD_OUT, "InOut")
    return 1.0


def segment(angle, spread, sx, yaw):
    a, s = math.radians(angle), math.radians(spread)
    return rot_z(yaw) @ np.array([sx * math.sin(s), -math.sin(a) * math.cos(s), -math.cos(a) * math.cos(s)])


def sweep_side(angle, yaw):
    """The forearm's sweep direction for a downward chop (decreasing angle), in the swing plane."""
    a = math.radians(angle)
    return rot_z(yaw) @ np.array([0.0, math.cos(a), -math.sin(a)])


class Attack:
    def __init__(self):
        self.body = Body(F)
        idle = Clip(json.loads((F / "anims" / "idle.json").read_text()))
        self.idle = idle.pose(0.0)
        mats = self.body.mats(self.idle)
        self.idle_head = mats["Head"][:3, :3]
        self.feet = {}
        for side in ("Left", "Right"):
            joint = side + "Ankle"
            pivot, _ = self.body.pivot(self.idle, joint)
            self.feet[side] = (pivot, mats[side + "Foot"][:3, :3])

    def raw_pose(self, t):
        b = self.body
        p = params_at(t)
        pose = b.blank()
        pose["Root"]["pos"] = [float(v) for v in p["root"]]
        b.set_world(pose, "Root", rot_z(p["pelvis_yaw"]) @ rot_x(p["pelvis_pitch"]))
        b.set_world(pose, "Waist", rot_z(p["chest_yaw"]) @ rot_x(p["chest_pitch"]))
        # The idle tilts its head; ease out of and back into that tilt so the head never snaps.
        b.set_world(pose, "Neck", rotation_lerp(self.idle_head, rot_x(p["head_pitch"]), head_weight(t)))
        for side in ("Left", "Right"):
            pivot, foot = self.feet[side]
            b.leg(pose, side, pivot + foot_offset(side, t), foot, knee_dir=foot @ np.array([0, -1, 0]))
        yaw = p["chest_yaw"]
        b.arm(pose, "Left", segment(p["l_up"][0], p["l_up"][1], 1, yaw), segment(p["l_fo"][0], p["l_fo"][1], 1, yaw))
        up_angle, fo_angle = float(p["r_up"][0]), float(p["r_fo"][0])
        for _ in range(60):
            b.arm(
                pose,
                "Right",
                segment(up_angle, p["r_up"][1], -1, yaw),
                segment(fo_angle, p["r_fo"][1], -1, yaw),
                fore_down=sweep_side(fo_angle, yaw),
            )
            low = float(b.part_vertices(pose, b.handle)[:, 2].min())
            if low >= BLADE_CLEARANCE or fo_angle >= 180:
                break
            # Lift the blade arm until the blade clears the ground.
            fo_angle += 1.5
            up_angle += 0.75
        return pose

    def blended(self, t):
        pose = self.raw_pose(t)
        if t < BLEND_IN:
            w = (t / BLEND_IN) ** 2 * (3 - 2 * t / BLEND_IN)
        elif t > DURATION - BLEND_OUT:
            u = (DURATION - t) / BLEND_OUT
            w = u * u * (3 - 2 * u)
        else:
            return pose
        out = {}
        for joint in JOINTS:
            a, b = self.idle[joint], pose[joint]
            ra = euler_matrix(a["rot"] if joint == "Root" else a)
            rb = euler_matrix(b["rot"] if joint == "Root" else b)
            r = to_euler(rotation_lerp(ra, rb, w))
            if joint == "Root":
                pos = np.asarray(a["pos"]) * (1 - w) + np.asarray(b["pos"]) * w
                out[joint] = {"rot": r, "pos": pos.tolist()}
            else:
                out[joint] = r
        return out


def main():
    attack = Attack()
    body = attack.body
    count = round(DURATION * FPS)
    times = [i / FPS for i in range(count + 1)]
    poses = [attack.blended(t) for t in times]
    keys = [key(t, p) for t, p in zip(times, poses)]
    old = json.loads((F / "anims" / "attack.json").read_text())
    data = save_clip(
        body,
        "attack",
        keys,
        False,
        "Action",
        markers=[{"name": "Strike", "time": STRIKE}],
        refs=old.get("refs", []),
        authored={"tool": "scythe/author_attack.py", "fps": FPS},
    )
    print("wrote attack.json:", len(data["keyframes"]), "keys; largest Euler step", euler_jumps(keys))
    low = [float(body.part_vertices(p, body.handle)[:, 2].min()) for p in poses]
    from author_run import angular_speeds

    print("fastest joint rotation (deg/s, joint, time):", angular_speeds(body, times, poses))
    print("blade lowest z", round(min(low), 3), "at", times[int(np.argmin(low))])
    head = []
    for p in poses:
        r = body.mats(p)["Head"][:3, :3]
        head.append([math.degrees(math.atan2(r[1, 0], r[0, 0])), math.degrees(math.asin(-r[2, 0]))])
    print("head yaw/roll range", np.ptp(np.array(head), axis=0).round(2))
    if "--preview" in sys.argv:
        out = F / ".runtime" / "run-preview"
        out.mkdir(parents=True, exist_ok=True)
        picks = [0.0, 0.14, 0.28, 0.42, 0.45, 0.48, 0.50, 0.58, 0.69, 0.91]
        sel = [poses[round(t * FPS)] for t in picks]
        sheet(body, sel, out / "attack-sheet.png", views=("left", "front", "three-quarter", "top"), size=240)
        print("preview:", out / "attack-sheet.png")


if __name__ == "__main__":
    main()
