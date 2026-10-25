"""Scythe run cycle, written as the `walk` clip (EnemySystem plays EnemyWalk while moving).

Human review 2026-10-25 of the fitted walk: it should look like running; the legs
moved unnaturally, the head swung left/right and jerked forward/back each step, the
arms barely moved, the back was rigid and the hips swayed sideways. This replaces
the walk with a procedural run (kit/gait.py):

- forward-leaning, slightly flexing spine; pelvis turns a little with the stride and
  the chest counter-turns; no sideways sway or roll;
- the head holds one world orientation, so it neither nods nor swings;
- each foot lands heel-first ahead of the hip, rolls flat, pushes off on its toes
  with the leg extended behind, kicks up and drives the knee forward; planted feet
  move back at exactly the walk speed, so they do not slide;
- arms pump against the legs; the blade arm keeps its forearm near level so the
  blade clears the ground and the legs.

Run with Blender's Python (numpy), after kit/dump_meshes.py:
    "<blender>/4.4/python/bin/python.exe" assets/models/aliens-v2/scythe/author_run.py [--preview]
Then export and validate: python -B assets/models/aliens-v2/kit/run_anim.py scythe walk
"""
import math
import sys
from pathlib import Path

F = Path(__file__).resolve().parent
sys.path.insert(0, str(F.parent / "kit"))
import numpy as np  # noqa: E402
from gait import Body, euler_jumps, key, rot_x, rot_z, save_clip, sheet, smoothstep, spline  # noqa: E402

SPEED = 12.0  # GameConfig.ENEMIES.SwordAlien.walkSpeed (studs/s); the clip is not speed-scaled
FPS = 60
FRAMES = 39  # cycle = 0.65 s; a whole number of 60 fps frames that is exact in the 6-decimal key times
PERIOD = FRAMES / FPS
DUTY = 0.42  # stance share of the cycle per foot; below 0.5 leaves a flight phase each step
STANCE = SPEED * DUTY * PERIOD  # ground travelled under a planted foot

# Body (degrees and studs).
DROP = 0.18  # crouch of the hips below rest
BOB = 0.07  # vertical bounce, lowest at mid-stance
PELVIS_PITCH = 12.0
WAIST_PITCH = 22.0  # added at the waist: chest leans PELVIS_PITCH + WAIST_PITCH forward
WAIST_FLEX = 4.0  # extra spine flex at each landing
PELVIS_YAW = 6.0  # pelvis turns with the forward leg
CHEST_YAW = 5.0  # chest turns the other way (net, in the world)
HEAD_PITCH = 14.0  # head held still in the world, neck and head reaching forward at its prey

# Feet. Heel and toe pivots are rest-pose sole points (y, z) under each foot.
FOOT_X = 0.58  # |x| of the ankles (rest 0.642): a little narrower than standing
HEEL = (0.60, 0.0)
TOE = (-0.95, 0.0)  # claw tips: the foremost sole point, so pushing off never digs them in
CONTACT_Y = -1.30  # flat-foot offset from rest at heel strike (negative = ahead)
CONTACT_PITCH = -10.0  # toes up at heel strike
TOE_OFF_PITCH = 32.0  # heel up at push-off
# Swing waypoints: (fraction of swing, ankle y, ankle z, foot pitch).
SWING = [
    (0.07, 1.66, 2.32, 52.0),  # toes peel straight up off the ground
    (0.25, 1.40, 2.60, 95.0),  # heel kick behind, toes trailing
    (0.50, 0.10, 2.35, 60.0),  # knee drives forward, foot tucked under the hip
    (0.78, -0.90, 1.95, -14.0),  # shin reaches out, toes up, then sweeps back to land
]

# Arms: angles of each segment from straight down, positive forward, plus spread.
ARM_LAG = 0.04  # arms peak a touch after the opposite foot lands (cycle fraction)
LEFT_UPPER = (8.0, 34.0)  # (mean, swing) degrees
LEFT_FORE = (80.0, 26.0)
LEFT_SPREAD = (14.0, 10.0)  # (upper, forearm) outward degrees
RIGHT_UPPER = (12.0, 26.0)
RIGHT_FORE = (96.0, 18.0)  # forearm stays near level so the blade clears the ground
RIGHT_SPREAD = (26.0, 18.0)
BLADE_OUTWARD = -0.12  # world x tilt of the blade's plane (negative leans its tip out to the right)


def stance_foot(body, side, s):
    """Ankle target and foot pitch at stance fraction s (0 heel strike, 1 toe-off)."""
    sx = 1.0 if side == "Left" else -1.0
    rest_ankle = body.J[side + "Ankle"]
    if s < 0.3:
        pitch = CONTACT_PITCH * (1 - smoothstep(s / 0.3))
    elif s < 0.5:
        pitch = 0.0
    else:
        u = (s - 0.5) / 0.5
        pitch = TOE_OFF_PITCH * u * u
    offset = np.array([sx * FOOT_X - rest_ankle[0], CONTACT_Y + STANCE * s, 0.0])
    pivot_rest = np.array([rest_ankle[0], *(HEEL if pitch < 0 else TOE)])
    ankle = pivot_rest + offset + rot_x(pitch) @ (rest_ankle - pivot_rest)
    return ankle, pitch


def foot_target(body, side, phase):
    phase %= 1.0
    if phase < DUTY:
        return stance_foot(body, side, phase / DUTY)
    u = (phase - DUTY) / (1 - DUTY)
    start, p0 = stance_foot(body, side, 1.0)
    end, p1 = stance_foot(body, side, 0.0)
    eps = 1e-6  # one-sided differences: stance ends are where the phases switch
    # Velocities per unit swing fraction, matched to the stance ends.
    scale = (1 - DUTY) / DUTY
    v0 = (np.array([*start, p0]) - np.array([*stance_foot(body, side, 1 - eps)[0], stance_foot(body, side, 1 - eps)[1]])) / eps * scale
    v1 = (np.array([*stance_foot(body, side, eps)[0], stance_foot(body, side, eps)[1]]) - np.array([*end, p1])) / eps * scale
    points = [(0.0, [start[1], start[2], p0])]
    points += [(f, [y, z, p]) for f, y, z, p in SWING]
    points += [(1.0, [end[1], end[2], p1])]
    y, z, pitch = spline(points, u, v0[1:], v1[1:])
    return np.array([start[0], y, z]), float(pitch)


def arm_dirs(spread_upper, spread_fore, upper, fore, sx, yaw):
    def direction(angle, spread):
        a, b = math.radians(angle), math.radians(spread)
        return rot_z(yaw) @ np.array([sx * math.sin(b), -math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b)])

    return direction(upper, spread_upper), direction(fore, spread_fore)


def pose_at(body, t):
    c = t / PERIOD
    pose = body.blank()
    pelvis_yaw = -PELVIS_YAW * math.cos(2 * math.pi * c)
    chest_yaw = CHEST_YAW * math.cos(2 * math.pi * c)
    bounce = math.cos(4 * math.pi * (c - DUTY / 2))
    pose["Root"]["pos"] = [0.0, 0.0, -DROP - BOB * bounce]
    body.set_world(pose, "Root", rot_z(pelvis_yaw) @ rot_x(PELVIS_PITCH))
    chest_pitch = PELVIS_PITCH + WAIST_PITCH + WAIST_FLEX * math.cos(4 * math.pi * (c - DUTY / 2 - 0.03))
    body.set_world(pose, "Waist", rot_z(chest_yaw) @ rot_x(chest_pitch))
    body.set_world(pose, "Neck", rot_x(HEAD_PITCH))
    extension = {}
    for side, offset in (("Left", 0.0), ("Right", 0.5)):
        ankle, pitch = foot_target(body, side, c + offset)
        extension[side] = body.leg(pose, side, ankle, rot_x(pitch), knee_dir=rot_z(pelvis_yaw) @ np.array([0, -1, 0]))
    swing = math.cos(2 * math.pi * (c - ARM_LAG))  # +1: right arm forward (left foot landed)
    up, fo = arm_dirs(
        *LEFT_SPREAD, LEFT_UPPER[0] - LEFT_UPPER[1] * swing, LEFT_FORE[0] - LEFT_FORE[1] * swing, 1.0, chest_yaw
    )
    body.arm(pose, "Left", up, fo)
    up, fo = arm_dirs(
        *RIGHT_SPREAD, RIGHT_UPPER[0] + RIGHT_UPPER[1] * swing, RIGHT_FORE[0] + RIGHT_FORE[1] * swing, -1.0, chest_yaw
    )
    # Blade plane upright (world down), so from the front the blade is edge-on, not a wing.
    body.arm(pose, "Right", up, fo, fore_down=np.array([BLADE_OUTWARD, 0.0, -1.0]))
    return pose, extension


def angular_speeds(body, times, poses):
    """Fastest real joint rotation between frames, from matrices (deg/s)."""
    from gait import JOINTS

    worst = (0.0, None, None)
    prev = None
    for t, pose in zip(times, poses):
        mats = body.mats(pose)
        local = {}
        for joint, (p0, p1) in JOINTS.items():
            local[joint] = mats[p0][:3, :3].T @ mats[p1][:3, :3]
        if prev is not None:
            for joint, r in local.items():
                c = (np.trace(prev[1][joint].T @ r) - 1) / 2
                speed = math.degrees(math.acos(float(np.clip(c, -1, 1)))) / (t - prev[0])
                if speed > worst[0]:
                    worst = (speed, joint, t)
        prev = (t, local)
    return worst


def diagnostics(body, times, poses, extensions):
    print("fastest joint rotation (deg/s, joint, time):", angular_speeds(body, times, poses))
    head = []
    pelvis = []
    blade_low = []
    foot_low = {"LeftFoot": [], "RightFoot": []}
    clearance = []
    for t, pose in zip(times, poses):
        mats = body.mats(pose)
        r = mats["Head"][:3, :3]
        head.append([math.degrees(math.atan2(r[1, 0], r[0, 0])), math.degrees(math.asin(-r[2, 0])), math.degrees(math.atan2(r[2, 1], r[2, 2]))])
        pelvis.append(body.point(pose, "LowerTorso", body.J["Root"], mats))
        if body.handle:
            blade = body.part_vertices(pose, body.handle, mats)
            blade_low.append(float(blade[:, 2].min()))
            legs = np.concatenate([body.part_vertices(pose, p, mats) for p in ("RightUpperLeg", "RightLowerLeg", "RightFoot")])
            d = np.min(np.linalg.norm(blade[::2, None, :] - legs[None, ::2, :], axis=2))
            clearance.append(float(d))
        for foot in foot_low:
            foot_low[foot].append(float(body.part_vertices(pose, foot, mats)[:, 2].min()))
    head = np.array(head)
    print("head world yaw/roll/pitch range (deg):", np.ptp(head, axis=0).round(2))
    pelvis = np.array(pelvis)
    print("pelvis x range", np.ptp(pelvis[:, 0]).round(4), "z range", pelvis[:, 2].min().round(3), pelvis[:, 2].max().round(3))
    for side, values in extensions.items():
        print(f"{side} leg extension min/max", round(min(values), 3), round(max(values), 3))
    for foot, values in foot_low.items():
        print(f"{foot} lowest z min/max", round(min(values), 3), round(max(values), 3))
    if blade_low:
        print("blade lowest z", round(min(blade_low), 3), "| blade-right-leg min vertex distance", round(min(clearance), 3))


def main():
    body = Body(F)
    times = [i / FPS for i in range(FRAMES + 1)]
    poses, extensions = [], {"Left": [], "Right": []}
    for t in times:
        pose, ext = pose_at(body, t)
        poses.append(pose)
        for side in ext:
            extensions[side].append(ext[side])
    keys = [key(t, p) for t, p in zip(times, poses)]
    data = save_clip(
        body,
        "walk",
        keys,
        True,
        "Movement",
        walkSpeed=SPEED,
        stanceHeight=0.06,
        run={"tool": "scythe/author_run.py", "period": PERIOD, "duty": DUTY, "stance_studs": STANCE},
    )
    print("wrote walk.json:", len(data["keyframes"]), "keys over", round(PERIOD, 4), "s; stance", round(STANCE, 3), "studs")
    print("largest Euler step between keys:", euler_jumps(keys))
    diagnostics(body, times, poses, extensions)
    if "--preview" in sys.argv:
        out = F / ".runtime" / "run-preview"
        out.mkdir(parents=True, exist_ok=True)
        picks = list(range(0, FRAMES, 4))
        sheet(body, [poses[i] for i in picks], out / "run-sheet.png", travel_speed=SPEED, times=[times[i] for i in picks])
        big = list(range(0, FRAMES // 2, 4))
        for view in ("left", "three-quarter", "front"):
            sheet(body, [poses[i] for i in big], out / f"run-{view}.png", views=(view,), size=420, travel_speed=SPEED, times=[times[i] for i in big])
        print("preview:", out)


if __name__ == "__main__":
    main()
