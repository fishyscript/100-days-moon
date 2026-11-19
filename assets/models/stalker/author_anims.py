"""Stalker animation clips (run after build_rig.py).

Run in Blender with stalker.blend open:
    exec(open(r"<repo>/assets/models/stalker/author_anims.py").read(), {"__name__": "__main__"})

Behaviour from docs/specs/exploration-content.md (phase 3): it watches from a
ridge, circles outside the air dome, creeps up on a lone player outside air,
attacks, is stunned by a Flare, and backs off. It can't be killed, so there's
no death clip. Clips go to anims/<clip>.json and actions STK_<clip>.

Sign guide (world-aligned joint frames; rest = the generated pose):
  Waist X+  lean forward        Neck/HeadTilt X+  nod down   HeadTilt Y  roll   Z+  look to its right
  Shoulder X-  arm forward/up   Shoulder_R Y-  arm out to the side
  Elbow X-  forearm up          Wrist X-  hand up            Finger/Thumb X+  curl in
  Hip X-  thigh forward         Knee X+  fold the shin up    Ankle X-  long foot bone forward
  Toe X-  toes up
Left rotations mirror right ones as (x, -y, -z) (anim_lib.with_mirror).
"""
import importlib
import math
import os
import sys

HERE = r"C:\Users\sreek\100-days-moon\assets\models\stalker"
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
if KIT not in sys.path:
    sys.path.insert(0, KIT)
import anim_lib as A  # noqa: E402

importlib.reload(A)

FEET = ["STK_Foot_R", "STK_Foot_L"]
FINGERS = ("Finger1", "Finger2", "Thumb")

# Standing watch pose: a slight hunch, arms hanging, fingers loose.
WATCH = A.with_mirror({"Waist": (6, 0, 0), "Neck": (-4, 0, 0), "Shoulder_R": (-4, 0, 0), "Elbow_R": (-4, 0, 0),
                       "Finger1_R": (8, 0, 0), "Finger2_R": (8, 0, 0), "Thumb_R": (6, 0, 0)})
# Crouched creep: low, head pushed forward and level, claws half raised.
CREEP = A.with_mirror({"Waist": (30, 0, 0), "Neck": (-22, 0, 0), "HeadTilt": (-6, 0, 0),
                       "Shoulder_R": (-38, -6, 0), "Elbow_R": (-22, 0, 0), "Wrist_R": (-12, 0, 0),
                       "Finger1_R": (22, 0, 0), "Finger2_R": (22, 0, 0), "Thumb_R": (18, 0, 0),
                       "Hip_R": (-14, 0, 0), "Knee_R": (18, 0, 0), "Ankle_R": (-12, 0, 0)})


def leg_cycle(period, phase0, hip_amp, knee_lift, ankle_lift, toe_lift, hip_base=0.0, knee_base=0.0,
              ankle_base=0.0):
    """Additive digitigrade step for both legs: stance while the hip swings back."""
    def f(t):
        out = {}
        for side, off in (("R", 0.0), ("L", 0.5)):
            # u in [0, 0.5): planted, hip sweeps back linearly so the foot slides at a
            # constant speed. u in [0.5, 1): swing, a Hermite curve that leaves and lands
            # at the planted sweep speed (a small reach-and-pull-back before contact), while
            # the leg folds with a lift that eases in and out, so the foot doesn't skate.
            u = (t / period + phase0 + off) % 1.0
            if u < 0.5:
                hip = hip_base - hip_amp + 4 * hip_amp * u
                swing = 0.0
            else:
                s = (u - 0.5) * 2
                s2, s3 = s * s, s * s * s
                m = 2 * hip_amp  # planted sweep speed in swing-time units
                hip = hip_base + ((2 * s3 - 3 * s2 + 1) * hip_amp + (s3 - 2 * s2 + s) * m
                                  - (-2 * s3 + 3 * s2) * hip_amp + (s3 - s2) * m)
                swing = math.sin(math.pi * s) ** 2
            knee = knee_base + knee_lift * swing
            ankle = ankle_base - ankle_lift * swing
            toe = toe_lift * swing
            out[f"Hip_{side}"] = (hip, 0, 0)
            out[f"Knee_{side}"] = (knee, 0, 0)
            out[f"Ankle_{side}"] = (ankle, 0, 0)
            out[f"Toe_{side}"] = (toe, 0, 0)
            out.setdefault("Root", (0, 0, 0))
        return out
    return f


def arm_swing(period, phase0, amp, elbow_amp=0.0, finger_lag=0.0):
    """Arms counter-swing against the legs; fingers trail a little behind."""
    def f(t):
        out = {}
        for side, off in (("R", math.pi), ("L", 0.0)):
            ph = 2 * math.pi * t / period + phase0 + off
            out[f"Shoulder_{side}"] = (-amp * math.cos(ph), 0, 0)
            out[f"Elbow_{side}"] = (-elbow_amp * max(0.0, math.cos(ph)), 0, 0)
            for fg in FINGERS:
                out[f"{fg}_{side}"] = (finger_lag * math.sin(ph - 0.8), 0, 0)
        return out
    return f


def body_sway(period, yaw, roll, head_scan=0.0):
    """Pelvis yaw and roll once per stride; the head turns against it to stay steady."""
    def f(t):
        ph = 2 * math.pi * t / period
        return {"Root": (0, roll * math.sin(ph), yaw * math.sin(ph)),
                "Neck": (0, 0, -yaw * 0.6 * math.sin(ph)),
                "HeadTilt": (0, 0, head_scan * math.sin(ph / 2))}
    return f


def clip_watch():
    c = A.Clip("Watch", 4.0, True, "Idle")
    tilted = dict(WATCH)
    tilted.update({"HeadTilt": (2, 22, 6)})
    c.keys_from([(0, WATCH, "smooth"), (1.2, WATCH, "smooth"), (1.9, tilted, "out"), (3.0, tilted, "smooth"),
                 (3.6, WATCH, "smooth"), (4.0, WATCH, "smooth")])
    c.ground = FEET
    c.add(lambda t: {"Waist": (A.wave(1.6, 0.25, 0.4)(t), 0, 0), "Neck": (A.wave(1.2, 0.25, 1.4)(t), 0, 0),
                     "Shoulder_R": (A.wave(1.5, 0.25, 0.9)(t), 0, 0), "Shoulder_L": (A.wave(1.5, 0.25, 1.2)(t), 0, 0),
                     # one quick claw twitch on each hand
                     "Finger1_R": (A.wave(14, 4, 0, 2.3, 2.55)(t), 0, 0), "Finger2_L": (A.wave(14, 4, 0, 3.2, 3.45)(t), 0, 0)})
    return c


def clip_prowl():
    T, v = 1.3, 6.0
    c = A.Clip("Prowl", T, True, "Movement")
    base = A.with_mirror({"Waist": (18, 0, 0), "Neck": (-12, 0, 0), "Shoulder_R": (-10, -4, 0), "Elbow_R": (-12, 0, 0),
                          "Finger1_R": (12, 0, 0), "Finger2_R": (12, 0, 0), "Thumb_R": (10, 0, 0)})
    c.keys_from([(0, base, "linear"), (T, base, "linear")])
    c.add(leg_cycle(T, 0.0, hip_amp=21, knee_lift=42, ankle_lift=30, toe_lift=22, hip_base=-6, knee_base=4))
    c.add(arm_swing(T, 0.0, amp=12, elbow_amp=8, finger_lag=6))
    c.add(body_sway(T, yaw=2, roll=3, head_scan=10))
    c.ground, c.speed = FEET, v
    return c


def clip_stalk():
    T, v = 2.2, 2.5
    c = A.Clip("Stalk", T, True, "Movement")
    c.keys_from([(0, CREEP, "linear"), (T, CREEP, "linear")])
    c.add(leg_cycle(T, 0.0, hip_amp=19, knee_lift=30, ankle_lift=22, toe_lift=18))
    c.add(arm_swing(T, 0.0, amp=5, elbow_amp=0, finger_lag=10))
    c.add(body_sway(T, yaw=3, roll=2, head_scan=0))
    # claws slowly open and close, head twitches toward the prey once per loop
    c.add(lambda t: {"HeadTilt": (0, A.wave(10, 1 / T, 0.5)(t), 0),
                     **{f"{fg}_{s}": (A.wave(10, 2 / T, 0.6 if s == "R" else 2.2)(t), 0, 0)
                        for fg in FINGERS for s in ("R", "L")}})
    c.ground, c.speed = FEET, v
    return c


def clip_lunge():
    c = A.Clip("Lunge", 1.15, False, "Action", markers={"Strike": 0.55})
    # rears up with the claws spread wide and high, elbows bent, rather than straight overhead
    rear = A.with_mirror({"Waist": (-10, 0, 0), "Neck": (-18, 0, 0), "HeadTilt": (-10, 0, 0),
                          "Shoulder_R": (-78, -58, 0), "Elbow_R": (-48, 0, 0), "Wrist_R": (-15, 0, 0),
                          "Finger1_R": (-22, 0, 0), "Finger2_R": (-22, 0, 0), "Thumb_R": (-18, 0, 0),
                          "Hip_R": (-4, 0, 0), "Knee_R": (6, 0, 0)})
    strike = A.with_mirror({"Waist": (42, 0, 0), "Neck": (-25, 0, 0), "HeadTilt": (4, 0, 0),
                            "Shoulder_R": (-42, -6, 0), "Elbow_R": (-4, 0, 0), "Wrist_R": (12, 0, 0),
                            "Finger1_R": (55, 0, 0), "Finger2_R": (55, 0, 0), "Thumb_R": (45, 0, 0)})
    strike.update({"Hip_R": (22, 0, 0), "Knee_R": (-6, 0, 0), "Ankle_R": (14, 0, 0),
                   "Hip_L": (-38, 0, 0), "Knee_L": (34, 0, 0), "Ankle_L": (-24, 0, 0)})
    c.keys_from([(0, CREEP, "smooth"), (0.35, rear, "out"), (0.55, strike, "in"), (0.75, strike, "smooth"),
                 (1.15, CREEP, "smooth")])
    # forward travel only; grounding sets the height, so it starts and ends level with Stalk
    c.root_pos((0, (0, 0, 0)), (0.35, (0, 0.4, 0)), (0.55, (0, -2.2, 0), "in"),
               (0.75, (0, -2.0, 0), "smooth"), (1.15, (0, 0, 0), "smooth"))
    c.ground = FEET
    return c


def clip_stunned():
    c = A.Clip("Stunned", 2.0, False, "Action")
    shield = A.with_mirror({"Waist": (-18, 0, 0), "Neck": (-20, 0, 0), "HeadTilt": (-12, 0, 0),
                            "Shoulder_R": (-95, -12, 0), "Elbow_R": (-80, 0, 0), "Wrist_R": (-20, 0, 0),
                            "Finger1_R": (-28, 0, 0), "Finger2_R": (-28, 0, 0), "Thumb_R": (-22, 0, 0),
                            "Hip_R": (8, 0, 0), "Knee_R": (6, 0, 0)})
    shield["HeadTilt"] = (-12, 0, 22)  # turns its face away from the light
    cower = A.with_mirror({"Waist": (20, 0, 0), "Neck": (12, 0, 0), "HeadTilt": (10, 0, 0),
                           "Shoulder_R": (-80, -8, 0), "Elbow_R": (-95, 0, 0), "Wrist_R": (-10, 0, 0),
                           "Finger1_R": (30, 0, 0), "Finger2_R": (30, 0, 0), "Thumb_R": (25, 0, 0),
                           "Hip_R": (-22, 0, 0), "Knee_R": (34, 0, 0), "Ankle_R": (-18, 0, 0)})
    cower["HeadTilt"] = (10, 0, 18)
    c.keys_from([(0, WATCH, "smooth"), (0.16, shield, "out"), (0.55, cower, "smooth"), (1.45, cower, "smooth"),
                 (2.0, WATCH, "smooth")])
    c.root_pos((0, (0, 0, 0)), (0.16, (0, 0.8, 0.15), "out"), (0.55, (0, 1.1, 0), "smooth"),
               (1.45, (0, 1.1, 0), "smooth"), (2.0, (0, 0, 0), "smooth"))
    tremble = lambda a, ph: A.wave(a, 11, ph, 0.3, 1.6, 0.15)
    c.add(lambda t: {"Shoulder_R": (tremble(3, 0)(t), 0, 0), "Shoulder_L": (tremble(3, 1.3)(t), 0, 0),
                     "HeadTilt": (0, tremble(4, 0.6)(t), 0), "Waist": (tremble(1.5, 2.0)(t), 0, 0)})
    c.ground = FEET
    return c


def clip_flee():
    T, v = 0.72, 13.0
    c = A.Clip("Flee", T, True, "Movement")
    base = A.with_mirror({"Waist": (36, 0, 0), "Neck": (-28, 0, 0), "Shoulder_R": (6, -8, 0), "Elbow_R": (-34, 0, 0),
                          "Wrist_R": (-20, 0, 0), "Finger1_R": (35, 0, 0), "Finger2_R": (35, 0, 0), "Thumb_R": (28, 0, 0)})
    c.keys_from([(0, base, "linear"), (T, base, "linear")])
    c.add(leg_cycle(T, 0.0, hip_amp=29, knee_lift=60, ankle_lift=40, toe_lift=30, hip_base=-8, knee_base=8))
    c.add(arm_swing(T, 0.0, amp=18, elbow_amp=12, finger_lag=10))
    c.add(body_sway(T, yaw=3, roll=4))
    c.ground, c.speed = FEET, v
    return c


CLIPS = [clip_watch, clip_prowl, clip_stalk, clip_lunge, clip_stunned, clip_flee]


def rig():
    return A.Rig("SRIG_", "STK_", "STK_", "Stalker", os.path.join(HERE, "anims"))


if __name__ == "__main__":
    rig().run(CLIPS)
