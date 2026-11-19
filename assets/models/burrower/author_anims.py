"""Burrower animation clips: authoring, JSON export and Blender preview actions.

Run in Blender with burrower.blend open (after build_rig.py):
    exec(open(r"<repo>/assets/models/burrower/author_anims.py").read(), {"__name__": "__main__"})

Each clip is a set of keyed tracks per joint (degrees, XYZ Euler in the
world-aligned joint frames from build_rig.py) plus optional additive wobble
functions. The Root joint may also translate (studs, Blender axes). Clips are
sampled at 30 fps into anims/<clip>.json (schema creature-anim-1) and baked
into one slotted Blender action per clip (BUR_<clip>) for previews.

Sign guide (rest pose = the generated pose, jaw open, claws resting forward):
  Root/Spine1/Neck X-  raise the front        Spine2..Tail2 X+  raise the rear
  JawHinge X+  open (X -16 is shut)            Z+ on a front part swings it to +X
  Shoulder X-  lift the claws                  Wrist X+  curl the claws down
  Hip X-  swing the foot forward               Knee X+  fold the shin back
Left-side rotations mirror right-side ones as (x, -y, -z); see sym().

Timings follow docs/specs/exploration-content.md: the ground bulges for 1.2 s,
the eruption deals the damage, and the Burrower is exposed for 3 s.
"""
import json
import math
import os

import bpy

HERE = r"C:\Users\sreek\100-days-moon\assets\models\burrower"
FPS = 30
JAW_SHUT = -16.0
BURIED_Z = -2.55  # carapace top about 0.4 studs above the ground, head below it
BULGE_Z = -2.25  # end of the bulge: the shell has pushed up, the head is still under


def _ease(u, mode):
    u = min(1.0, max(0.0, u))
    if mode == "linear":
        return u
    if mode == "const":
        return 0.0 if u < 1 else 1.0
    if mode == "in":
        return u * u * u
    if mode == "out":
        return 1 - (1 - u) ** 3
    if mode == "back":  # overshoot then settle, for snaps
        s = 1.70158
        u -= 1
        return u * u * ((s + 1) * u + s) + 1
    return u * u * (3 - 2 * u)  # smooth


class Track:
    """Keys of (time, (x, y, z)); the easing on a key shapes the segment arriving at it."""

    def __init__(self, *keys):
        self.keys = []
        for k in keys:
            t, v = k[0], k[1]
            mode = k[2] if len(k) > 2 else "smooth"
            self.keys.append((float(t), tuple(float(c) for c in v), mode))
        self.keys.sort(key=lambda k: k[0])

    def sample(self, t):
        ks = self.keys
        if t <= ks[0][0]:
            return ks[0][1]
        for (t0, v0, _), (t1, v1, mode) in zip(ks, ks[1:]):
            if t <= t1:
                e = _ease((t - t0) / (t1 - t0), mode)
                return tuple(a + (b - a) * e for a, b in zip(v0, v1))
        return ks[-1][1]


def mirror(v):
    return (v[0], -v[1], -v[2])


class Clip:
    def __init__(self, name, duration, loop, priority, markers=None):
        self.name, self.duration, self.loop, self.priority = name, duration, loop, priority
        self.markers = markers or {}
        self.rot = {}
        self.pos = None
        self.adds = []

    def key(self, joint, *keys):
        self.rot[joint] = Track(*keys)
        return self

    def sym(self, joint, *keys):
        """Key a right-side joint and its mirrored left twin."""
        self.rot[f"{joint}_R"] = Track(*keys)
        self.rot[f"{joint}_L"] = Track(*[(k[0], mirror(k[1]), *k[2:]) for k in keys])
        return self

    def root_pos(self, *keys):
        self.pos = Track(*keys)
        return self

    def add(self, fn):
        """fn(t) -> {joint: (dx, dy, dz)} added to rotations; 'RootPos' adds to position."""
        self.adds.append(fn)
        return self

    def pose(self, t):
        rot = {j: list(tr.sample(t)) for j, tr in self.rot.items()}
        pos = list(self.pos.sample(t)) if self.pos else [0.0, 0.0, 0.0]
        for fn in self.adds:
            for j, d in fn(t).items():
                if j == "RootPos":
                    pos = [a + b for a, b in zip(pos, d)]
                else:
                    base = rot.setdefault(j, [0.0, 0.0, 0.0])
                    rot[j] = [a + b for a, b in zip(base, d)]
        return rot, pos


def wave(amp, freq, phase=0.0, t0=0.0, t1=1e9, fade=0.0):
    """Sine with optional fade in/out (seconds) inside [t0, t1]."""
    def f(t):
        if t < t0 or t > t1:
            return 0.0
        w = 1.0
        if fade > 0:
            w = min(1.0, (t - t0) / fade, (t1 - t) / fade)
        return amp * w * math.sin(2 * math.pi * freq * t + phase)
    return f


# ---------------------------------------------------------------- poses
Z3 = (0, 0, 0)

# Folded underground: claws tucked, head bowed, jaw shut.
BURIED = {
    "Neck": (8, 0, 0), "JawHinge": (JAW_SHUT, 0, 0),
    "Shoulder_R": (10, 0, -15), "Elbow_R": (25, 0, 0), "Wrist_R": (30, 0, 0),
    "MidHip_R": (-25, 0, 0), "MidKnee_R": (35, 0, 0), "RearHip_R": (-25, 0, 0), "RearKnee_R": (35, 0, 0),
}
# Dazed after erupting: low head, slack jaw, claws limp on the ground.
EXPOSED = {
    "Neck": (12, 0, 0), "JawHinge": (-6, 0, 0), "Spine1": (3, 0, 0),
    "Elbow_R": (6, 0, 0), "Wrist_R": (8, 0, 0),
    "Tail1": (-3, 0, 0), "Tail2": (-4, 0, 0),
}
EXPOSED_POS = (0, 0, -0.12)


def with_mirror(pose):
    out = dict(pose)
    for j, v in pose.items():
        if j.endswith("_R"):
            out[j[:-2] + "_L"] = mirror(v)
    return out


BURIED = with_mirror(BURIED)
EXPOSED = with_mirror(EXPOSED)


def keys_from(clip, timeline):
    """timeline: list of (t, pose dict, mode). Keys every joint that any pose mentions."""
    joints = sorted({j for _, p, _ in timeline for j in p})
    for j in joints:
        clip.key(j, *[(t, p.get(j, Z3), m) for t, p, m in timeline])


# ---------------------------------------------------------------- clips
def clip_buried_idle():
    c = Clip("BuriedIdle", 3.0, True, "Idle")
    keys_from(c, [(0, BURIED, "smooth"), (3.0, BURIED, "smooth")])
    c.root_pos((0, (0, 0, BURIED_Z)), (3.0, (0, 0, BURIED_Z)))
    # slow breathing: the back plates rise and fall, the shell rocks a little
    c.add(lambda t: {"RootPos": (0, 0, wave(0.04, 1 / 3)(t)),
                     "Spine2": (wave(1.5, 1 / 3, 0.6)(t), 0, 0),
                     "Spine3": (wave(1.5, 1 / 3, 1.0)(t), 0, 0),
                     "Root": (0, wave(1.0, 1 / 3, 1.5)(t), 0)})
    return c


def clip_bulge():
    c = Clip("Bulge", 1.2, False, "Action")
    risen = dict(BURIED)
    risen.update({"Neck": (2, 0, 0), "Spine1": (-4, 0, 0)})
    keys_from(c, [(0, BURIED, "smooth"), (1.2, risen, "in")])
    c.root_pos((0, (0, 0, BURIED_Z)), (0.5, (0, 0, BURIED_Z + 0.1), "out"), (1.2, (0, 0, BULGE_Z), "in"))
    # tremor that builds as it nears the surface
    def tremor(t):
        a = 0.3 + 2.2 * (t / 1.2) ** 2
        return {"Root": (wave(a * 0.6, 11, 0.3)(t), wave(a, 13)(t), wave(a * 0.8, 9, 1.1)(t)),
                "RootPos": (wave(0.025 * a, 15, 0.7)(t), 0, 0)}
    c.add(tremor)
    return c


def clip_erupt():
    c = Clip("Erupt", 0.85, False, "Action", markers={"Strike": 0.5})
    start = dict(BURIED)
    start.update({"Neck": (2, 0, 0), "Spine1": (-4, 0, 0)})
    squash = dict(start)
    squash.update({"Root": (6, 0, 0), "Neck": (10, 0, 0)})
    apex = with_mirror({
        "Root": (-35, 0, 0), "Spine1": (-6, 0, 0), "Neck": (-12, 0, 0), "JawHinge": (14, 0, 0),
        "Shoulder_R": (-22, 0, 20), "Elbow_R": (-8, 0, 0), "Wrist_R": (-12, 0, 0),
        "MidHip_R": (-30, 0, 0), "MidKnee_R": (20, 0, 0), "RearHip_R": (20, 0, 0), "RearKnee_R": (25, 0, 0),
        "Spine2": (-4, 0, 0), "Spine3": (-4, 0, 0), "Tail1": (-6, 0, 0), "Tail2": (-8, 0, 0),
    })
    slam = with_mirror({
        "Root": (7, 0, 0), "Spine1": (4, 0, 0), "Neck": (10, 0, 0), "JawHinge": (JAW_SHUT, 0, 0),
        "Shoulder_R": (14, 0, -6), "Elbow_R": (14, 0, 0), "Wrist_R": (28, 0, 0),
        "MidHip_R": (5, 0, 0), "MidKnee_R": (10, 0, 0), "RearHip_R": (5, 0, 0), "RearKnee_R": (10, 0, 0),
        "Spine2": (3, 0, 0), "Spine3": (3, 0, 0), "Tail1": (6, 0, 0), "Tail2": (10, 0, 0),
    })
    keys_from(c, [(0, start, "smooth"), (0.12, squash, "out"), (0.36, apex, "out"),
                  (0.5, slam, "in"), (0.85, EXPOSED, "smooth")])
    c.root_pos((0, (0, 0, BULGE_Z)), (0.12, (0, 0, BULGE_Z - 0.15), "out"), (0.36, (0, -0.45, 1.0), "out"),
               (0.5, (0, -0.2, -0.18), "in"), (0.62, (0, -0.1, 0.06), "out"), (0.85, EXPOSED_POS, "smooth"))
    return c


def clip_exposed_idle():
    c = Clip("ExposedIdle", 1.5, True, "Idle")
    keys_from(c, [(0, EXPOSED, "smooth"), (1.5, EXPOSED, "smooth")])
    c.root_pos((0, EXPOSED_POS), (1.5, EXPOSED_POS))
    f = 1 / 1.5
    c.add(lambda t: {"Neck": (wave(3, f, 0.5)(t), 0, wave(7, f / 2 * 2, 0)(t)),
                     "JawHinge": (wave(3, f * 2, 1.0)(t), 0, 0),
                     "Root": (wave(1.2, f, 1.6)(t), 0, wave(3, f)(t)),
                     "Spine2": (wave(1.5, f, 2.0)(t), 0, wave(2, f, 0.4)(t)),
                     "Spine3": (wave(1.5, f, 2.3)(t), 0, wave(2.5, f, 0.8)(t)),
                     "Tail1": (0, 0, wave(4, f, 1.2)(t)), "Tail2": (0, 0, wave(6, f, 1.6)(t)),
                     "RootPos": (0, 0, wave(0.035, f * 2, 1.0)(t))})
    return c


def clip_bite():
    c = Clip("Bite", 0.9, False, "Action", markers={"Strike": 0.45})
    wind = dict(EXPOSED)
    wind.update(with_mirror({"Root": (-12, 0, 0), "Spine1": (-5, 0, 0), "Neck": (-16, 0, 0), "JawHinge": (24, 0, 0),
                             "Shoulder_R": (-12, 0, 0), "Elbow_R": (-8, 0, 0)}))
    strike = dict(EXPOSED)
    strike.update(with_mirror({"Root": (9, 0, 0), "Spine1": (4, 0, 0), "Neck": (12, 0, 0), "JawHinge": (JAW_SHUT, 0, 0),
                               "Shoulder_R": (8, 0, 0), "Wrist_R": (20, 0, 0)}))
    keys_from(c, [(0, EXPOSED, "smooth"), (0.3, wind, "out"), (0.45, strike, "in"), (0.9, EXPOSED, "smooth")])
    c.root_pos((0, EXPOSED_POS), (0.3, (0, 0.3, 0.05), "out"), (0.45, (0, -0.8, -0.08), "in"), (0.9, EXPOSED_POS, "smooth"))
    return c


def clip_dig_away():
    c = Clip("DigAway", 1.15, False, "Action")
    rear = dict(EXPOSED)
    rear.update(with_mirror({"Root": (-10, 0, 0), "Neck": (-6, 0, 0), "JawHinge": (JAW_SHUT, 0, 0),
                             "Shoulder_R": (-28, 0, 10), "Elbow_R": (-22, 0, 0), "Wrist_R": (-15, 0, 0)}))
    dive = with_mirror({"Root": (30, 0, 0), "Spine1": (6, 0, 0), "Neck": (14, 0, 0), "JawHinge": (JAW_SHUT, 0, 0),
                        "Shoulder_R": (25, 0, -8), "Elbow_R": (15, 0, 0), "Wrist_R": (35, 0, 0),
                        "MidHip_R": (25, 0, 0), "MidKnee_R": (15, 0, 0), "RearHip_R": (30, 0, 0), "RearKnee_R": (20, 0, 0),
                        "Tail1": (10, 0, 0), "Tail2": (14, 0, 0)})
    gone = dict(dive)
    gone.update({"Root": (38, 0, 0), "Tail1": (10, 0, 0), "Tail2": (4, 0, 0)})
    keys_from(c, [(0, EXPOSED, "smooth"), (0.2, rear, "out"), (0.45, dive, "in"), (1.15, gone, "smooth")])
    c.root_pos((0, EXPOSED_POS), (0.2, (0, 0.1, 0.1), "out"), (0.45, (0, -0.5, -0.6), "in"),
               (0.8, (0, -1.0, -2.0), "linear"), (1.15, (0, -1.3, -4.5), "in"))  # tail tip fully under
    # claws scrabble in alternation while it digs, with a shake in the body
    scr = wave(22, 7, 0, 0.35, 1.0, 0.1)
    flick = wave(18, 1.6, 0, 0.55, 1.15, 0.15)  # one tail flick as it goes under
    c.add(lambda t: {"Shoulder_R": (scr(t), 0, 0), "Shoulder_L": (-scr(t), 0, 0), "Tail2": (abs(flick(t)), 0, 0),
                     "Root": (0, wave(4, 9, 0, 0.4, 1.1, 0.1)(t), 0)})
    return c


def clip_death():
    c = Clip("Death", 1.5, False, "Action")
    pain = dict(EXPOSED)
    pain.update(with_mirror({"Root": (-16, 0, 0), "Spine1": (-6, 0, 0), "Neck": (-22, 0, 0), "JawHinge": (26, 0, 0),
                             "Shoulder_R": (-25, 0, 15), "Elbow_R": (-15, 0, 0), "Wrist_R": (-20, 0, 0)}))
    down = with_mirror({"Root": (4, 14, 0), "Spine1": (4, 0, 0), "Neck": (22, 0, 0), "JawHinge": (18, 0, 0),
                        "Shoulder_R": (-18, 0, 35), "Elbow_R": (-5, 0, 0), "Wrist_R": (15, 0, 0),  # claws splayed on the ground
                        "MidHip_R": (0, -40, 0), "MidKnee_R": (20, 0, 0), "RearHip_R": (0, -40, 0), "RearKnee_R": (20, 0, 0),
                        "Spine2": (-3, 0, 4), "Spine3": (-3, 0, 4), "Spine4": (-3, 0, 4),
                        "Tail1": (-8, 0, 6), "Tail2": (-10, 0, 8)})  # Root Y 14: rolls onto its right side
    down.update({"Shoulder_R": (-38, 0, 42), "Wrist_R": (0, 0, 0)})  # the side it rolls onto needs more lift
    keys_from(c, [(0, EXPOSED, "smooth"), (0.25, pain, "out"), (0.75, down, "in"), (1.5, down, "smooth")])
    c.root_pos((0, EXPOSED_POS), (0.25, (0, 0.15, 0.15), "out"), (0.75, (0.1, 0.1, -0.62), "in"),
               (0.95, (0.1, 0.1, -0.52), "out"), (1.5, (0.1, 0.1, -0.62), "smooth"))
    return c


CLIPS = [clip_buried_idle, clip_bulge, clip_erupt, clip_exposed_idle, clip_bite, clip_dig_away, clip_death]


# ---------------------------------------------------------------- export and bake
def _rig_objects():
    joints = {}
    for o in bpy.data.objects:
        if o.name.startswith("RIG_") and "joint" in o:
            joints[o["joint"]] = o
    return joints


def sample(clip):
    n = int(round(clip.duration * FPS))
    frames = []
    for i in range(n + 1):
        t = min(clip.duration, i / FPS)
        rot, pos = clip.pose(t)
        frames.append((t, rot, pos))
    return frames


def export_json(clip, frames, joint_names):
    os.makedirs(os.path.join(HERE, "anims"), exist_ok=True)
    data = {
        "schema": "creature-anim-1", "body": "Burrower", "clip": clip.name,
        "duration": clip.duration, "loop": clip.loop, "priority": clip.priority, "fps": FPS,
        "markers": clip.markers,
        "rotation": "degrees XYZ Euler (Rz @ Ry @ Rx) in world-aligned joint rest axes; Root pos in studs",
        "keyframes": [],
    }
    for t, rot, pos in frames:
        pose = {}
        for j in joint_names:
            r = rot.get(j)
            if r is not None and any(abs(v) > 1e-4 for v in r):
                pose[j] = {"rot": [round(v, 3) for v in r]}
        if any(abs(v) > 1e-4 for v in pos):
            pose.setdefault("Root", {"rot": [0, 0, 0]})["pos"] = [round(v, 4) for v in pos]
        data["keyframes"].append({"time": round(t, 4), "pose": pose})
    with open(os.path.join(HERE, "anims", f"{clip.name}.json"), "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=None, separators=(",", ":"))


def bake(clip, frames, objs):
    name = f"BUR_{clip.name}"
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    for joint, o in objs.items():
        ad = o.animation_data_create()
        ad.action = act
        rest = o.get("rest_location")
        for i, (t, rot, pos) in enumerate(frames):
            f = 1 + i
            r = rot.get(joint, [0, 0, 0])
            o.rotation_euler = [math.radians(v) for v in r]
            o.keyframe_insert("rotation_euler", frame=f)
            if joint == "Root":
                o.location = [a + b for a, b in zip(rest, pos)]
                o.keyframe_insert("location", frame=f)
    act.frame_range = (1, len(frames))
    for m, t in clip.markers.items():
        pm = act.pose_markers.new(m)
        pm.frame = 1 + int(round(t * FPS))
    return act


def use(clip_name):
    """Show one clip in the viewport (assigns its action to every joint)."""
    act = bpy.data.actions[f"BUR_{clip_name}"]
    for o in _rig_objects().values():
        ad = o.animation_data_create()
        ad.action = act
        if ad.action_slot is None and act.slots:
            match = [s for s in act.slots if s.name_display == o.name]
            if match:
                ad.action_slot = match[0]
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.frame_start, sc.frame_end = int(act.frame_range[0]), int(act.frame_range[1])
    sc.frame_set(sc.frame_start)


def run(names=None):
    objs = _rig_objects()
    built = []
    for make in CLIPS:
        clip = make()
        if names and clip.name not in names:
            continue
        unknown = set(clip.rot) - set(objs)
        if unknown:
            raise RuntimeError(f"{clip.name}: unknown joints {sorted(unknown)}")
        frames = sample(clip)
        export_json(clip, frames, sorted(objs))
        bake(clip, frames, objs)
        built.append(f"{clip.name} {clip.duration}s {len(frames)} frames loop={clip.loop} markers={clip.markers}")
    print("\n".join(built))
    return built


if __name__ == "__main__":
    run()
