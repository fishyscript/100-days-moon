"""Burrower Crawl clip: the above-ground chase at 10 studs/s (creature kit).

Run in Blender with burrower.blend open (after build_rig.py):
    exec(open(r"<repo>/assets/models/burrower/author_crawl.py").read(), {"__name__": "__main__"})
Writes anims/Crawl.json (schema creature-anim-1, 60 fps) and the action BUR_Crawl,
and prints the planted-foot slip and clearance report.

The legs are under a stud long (hip 0.87 studs up), so at 10 studs/s the Burrower
scuttles: a 0.4 s cycle, each limb planted for about a quarter of it. Every limb
can reach through only about a stud at this body height, so the strokes are 0.95
studs for the legs and 0.9 for the claws (the elbow can't fold the claws closer
in); the claws read through their high reach instead. A wave gait running rear to front on each side, sides half a cycle
apart, so at least one limb is always down. The body rides 0.22 studs lower than
its rest pose, head up, jaw chattering, with a sideways wave down the spine and
tail.

Every foot and claw is placed by a two-joint planar solve (hip/shoulder and
knee/elbow turn about X in their parent's frame), and the ankle/wrist holds the
foot's rest orientation in the world, so a planted contact moves backwards at
exactly the walk speed (the in-place convention: the Humanoid carries the
model). The kit's `ground` and `report_slip` check the result. Sign guide and
joint layout: author_anims.py.
"""
import importlib
import json
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(globals().get("__file__") or bpy.data.filepath)
KIT = os.path.join(os.path.dirname(HERE), "creature-kit")
if KIT not in sys.path:
    sys.path.insert(0, KIT)
import anim_lib as A  # noqa: E402

importlib.reload(A)

FPS = 60  # a 0.4 s cycle needs more than 12 samples; the other clips stay at 30
SPEED = 10.0  # studs/s
PERIOD = 0.4
DROP = 0.22  # body height below the rest pose
JAW_SHUT = -16.0

# limb: (proximal, middle, end joint, end mesh, stroke studs, neutral shift y, lift studs, phase)
# Phase runs rear to front on each side (rear leg swings first); the left side is half a cycle on.
LIMBS = {
    "RearLeg_R": ("RearHip_R", "RearKnee_R", "RearAnkle_R", "BUR_RearFoot_R", 0.95, -0.32, 0.25, 0.0),
    "MidLeg_R": ("MidHip_R", "MidKnee_R", "MidAnkle_R", "BUR_MidFoot_R", 0.95, -0.02, 0.25, -1 / 3),
    "Claw_R": ("Shoulder_R", "Elbow_R", "Wrist_R", "BUR_Claws_R", 0.90, 0.44, 0.50, -2 / 3),
}
for _name, _l in list(LIMBS.items()):
    LIMBS[_name[:-2] + "_L"] = (_l[0][:-2] + "_L", _l[1][:-2] + "_L", _l[2][:-2] + "_L", _l[3][:-2] + "_L",
                                _l[4], _l[5], _l[6], _l[7] + 0.5)
CONTACT_MESHES = [l[3] for l in LIMBS.values()]


def _rx(rad):
    return Matrix.Rotation(rad, 4, "X")


def _rot(deg):
    return Euler([math.radians(v) for v in deg], "XYZ").to_matrix().to_4x4()


def _wrap(a):
    return (a + math.pi) % (2 * math.pi) - math.pi


def _yz_angle(v):
    return math.atan2(v.z, v.y)


class Skeleton:
    """Rest pivots and the joint tree from rig-Burrower.json, plus contact points from the meshes."""

    def __init__(self):
        with open(os.path.join(HERE, "rig-Burrower.json"), encoding="utf-8") as fh:
            rig = json.load(fh)
        self.joints = rig["joints"]
        self.pivot = {j: Vector(d["position"]) for j, d in self.joints.items()}
        self.by_part1 = {d["part1"]: j for j, d in self.joints.items()}
        order, placed = [], {"RootPart"}
        while len(order) < len(self.joints):
            for j, d in self.joints.items():
                if j not in order and d["part0"] in placed:
                    order.append(j)
                    placed.add(d["part1"])
        self.order = order
        self.contact = {}
        for mesh in CONTACT_MESHES:
            o = bpy.data.objects[mesh]
            pts = sorted((o.matrix_world @ v.co for v in o.data.vertices), key=lambda p: p.z)
            low = pts[: max(12, len(pts) // 6)]
            c = sum(low, Vector()) / len(low)
            self.contact[mesh] = Vector((c.x, c.y, pts[0].z))

    def check_against_blend(self, objs):
        worst = max((objs[j].matrix_world.translation - self.pivot[j]).length for j in self.joints)
        if worst > 1e-3:
            raise RuntimeError(f"rig-Burrower.json pivots differ from the blend by {worst:.4f} studs")

    def fk(self, rot, pos, joints):
        """Part matrices (rest world -> posed world) for the given joints, in tree order."""
        m = {"RootPart": Matrix.Identity(4)}
        for j in self.order:
            if j not in joints:
                continue
            d, p = self.joints[j], self.pivot[j]
            local = Matrix.Translation(p) @ _rot(rot.get(j, (0, 0, 0))) @ Matrix.Translation(-p)
            if j == "Root":
                local = Matrix.Translation(Vector(pos)) @ local
            m[d["part1"]] = m[d["part0"]] @ local
        return m


class Limb:
    def __init__(self, sk, name, spec):
        self.name = name
        self.p, self.q, self.e, self.mesh, self.stroke, self.shift, self.lift, self.phase = spec
        self.parent = sk.joints[self.p]["part0"]
        P, Q, E = sk.pivot[self.p], sk.pivot[self.q], sk.pivot[self.e]
        self.P, self.Q, self.E = P, Q, E
        self.L1 = math.hypot(Q.y - P.y, Q.z - P.z)
        self.L2 = math.hypot(E.y - Q.y, E.z - Q.z)
        self.rest1, self.rest2 = _yz_angle(Q - P), _yz_angle(E - Q)
        self.xr = E.x - P.x  # sideways offset of the end pivot; X turns can't change it, the Z turn aims it
        c = sk.contact[self.mesh]
        self.offset = c - E  # contact relative to the end pivot, held in world orientation
        self.neutral = Vector((c.x, c.y + self.shift, 0.0))
        # keep the knee/elbow bending the way it does at rest
        d = E - P
        b = math.acos(max(-1.0, min(1.0, (self.L1 ** 2 + d.yz.length ** 2 - self.L2 ** 2) / (2 * self.L1 * d.yz.length))))
        self.sign = 1.0 if abs(_wrap(_yz_angle(d) + b - self.rest1)) < abs(_wrap(_yz_angle(d) - b - self.rest1)) else -1.0
        self.duty = self.stroke / (SPEED * PERIOD)
        self.clamped = 0  # planted samples the solve could not reach

    def target(self, t):
        """Contact point in the model frame, its swing weight (0 planted) and swing progress."""
        u = (t / PERIOD + self.phase) % 1.0
        half = self.stroke / 2
        if u < self.duty:  # planted: slides back (+Y) at the walk speed
            return self.neutral + Vector((0, -half + self.stroke * u / self.duty, 0)), 0.0, 0.0
        s = (u - self.duty) / (1 - self.duty)
        m = 0.6 * SPEED * PERIOD * (1 - self.duty)  # leaves and lands still moving back: no skid at contact
        s2, s3 = s * s, s * s * s
        y = ((2 * s3 - 3 * s2 + 1) * half + (s3 - 2 * s2 + s) * m + (-2 * s3 + 3 * s2) * -half + (s3 - s2) * m)
        w = math.sin(math.pi * s) ** 0.6  # lifts off quickly, so it doesn't drag along the ground
        return self.neutral + Vector((0, y, self.lift * w)), w, s

    def solve(self, t, rot, parts):
        contact, w, s = self.target(t)
        # The end part keeps its rest orientation, plus a curl while it swings: claws lift their tips
        # as they reach (wrist X-), feet point their toes down a little.
        curl = -14.0 * w if self.name.startswith("Claw") else 10.0 * w
        want = _rx(math.radians(curl))
        end_world = contact - (want.to_3x3() @ self.offset)
        mp = parts[self.parent]
        local = mp.inverted() @ end_world
        dx, dy, dz = local.x - self.P.x, local.y - self.P.y, local.z - self.P.z
        # Turn the limb about Z (applied after its X turns: Euler XYZ is Rz @ Ry @ Rx) so its swing plane
        # passes through the target, then solve the two X joints in that plane. Without this the spine's
        # sideways wave slid the rear feet 0.16 studs sideways while planted.
        reach = math.sqrt(max(0.0, dx * dx + dy * dy - self.xr * self.xr))
        yaw, dy = min(((_wrap(math.atan2(dy, dx) - math.atan2(yp, self.xr)), yp) for yp in (reach, -reach)),
                      key=lambda c: abs(c[0]))
        want_dist = math.hypot(dy, dz)
        dist = max(abs(self.L1 - self.L2) + 1e-4, min(self.L1 + self.L2 - 1e-4, want_dist))
        if w == 0 and abs(dist - want_dist) > 1e-3:
            self.clamped += 1
        a = math.atan2(dz, dy)
        b = math.acos(max(-1.0, min(1.0, (self.L1 ** 2 + dist ** 2 - self.L2 ** 2) / (2 * self.L1 * dist))))
        dir1 = a + self.sign * b
        ky, kz = self.P.y + self.L1 * math.cos(dir1), self.P.z + self.L1 * math.sin(dir1)
        ty, tz = self.P.y + dist * math.cos(a), self.P.z + dist * math.sin(a)
        dir2 = math.atan2(tz - kz, ty - ky)
        th_p = _wrap(dir1 - self.rest1)
        th_q = _wrap(dir2 - self.rest2 - th_p)
        p_deg = [math.degrees(th_p), 0.0, math.degrees(yaw)]
        if self.name.startswith("Claw"):  # the arm swings out a little as it reaches (Z+ is out on the +X side)
            p_deg[2] += (8.0 if self.name.endswith("_R") else -8.0) * w
        q_deg = [math.degrees(th_q), 0.0, 0.0]
        chain = mp.to_3x3() @ _rot(p_deg).to_3x3() @ _rot(q_deg).to_3x3()
        e_rot = (chain.inverted() @ want.to_3x3()).to_euler("XYZ")
        rot[self.p], rot[self.q] = p_deg, q_deg
        rot[self.e] = [math.degrees(v) for v in e_rot]


class CrawlClip(A.Clip):
    def __init__(self, sk):
        super().__init__("Crawl", PERIOD, True, "Movement")
        self.sk = sk
        self.limbs = [Limb(sk, n, s) for n, s in LIMBS.items()]
        limb_joints = {j for l in self.limbs for j in (l.p, l.q, l.e)}
        self.body_joints = set(sk.joints) - limb_joints

    def pose(self, t):
        rot, pos = super().pose(t)
        parts = self.sk.fk(rot, pos, self.body_joints)
        for limb in self.limbs:
            limb.solve(t, rot, parts)
        return rot, pos


def clip_crawl(sk):
    c = CrawlClip(sk)
    hunt = {"Root": (-2, 0, 0), "Spine1": (-2, 0, 0), "Neck": (-7, 0, 0), "JawHinge": (-6, 0, 0),
            "Tail1": (3, 0, 0), "Tail2": (4, 0, 0)}  # head up and forward, tail held off the ground
    c.keys_from([(0, hunt, "linear"), (PERIOD, hunt, "linear")])
    c.root_pos((0, (0, 0, -DROP)), (PERIOD, (0, 0, -DROP)))
    f = 1 / PERIOD
    yaw = A.wave(2.5, f)

    def body(t):
        out = {"Root": (0, A.wave(1.5, f, 0.8)(t), yaw(t)),
               "Neck": (0, 0, -0.8 * yaw(t)),  # the head holds its heading
               "JawHinge": (A.wave(5, f, 1.2)(t), 0, 0),
               "RootPos": (0, 0, A.wave(0.025, 2 * f, 0.4)(t))}
        # a sideways wave travels down the abdomen and tail
        for i, (j, amp) in enumerate((("Spine2", 2.0), ("Spine3", 3.0), ("Spine4", 3.5), ("Tail1", 5.0), ("Tail2", 7.0))):
            out[j] = (0, 0, A.wave(amp, f, -0.6 * (i + 1))(t))
        return out

    c.add(body)
    c.ground, c.speed = CONTACT_MESHES, SPEED
    return c


def rig():
    return A.Rig("RIG_", "BUR_", "BUR_", "Burrower", os.path.join(HERE, "anims"), fps=FPS)


def clearance(r, clip, frames):
    """Lowest point of anything but the feet and claws over the clip: (studs, part)."""
    body = [o for o in bpy.data.objects if o.name.startswith("BUR_") and o.name not in CONTACT_MESHES]
    low = (1e9, "")
    for t, rot, pos in frames:
        r.apply(rot, pos, clip.root)
        bpy.context.view_layer.update()
        for o in body:
            mw = o.matrix_world
            low = min(low, (min((mw @ v.co).z for v in o.data.vertices), o.name))
    return round(low[0], 3), low[1]


def stance_slip(r, clip, frames):
    """Per limb, over the samples the gait has it planted: mean |back speed - walk speed| (studs/s)
    and the largest sideways drift within one stance (studs)."""
    out = {}
    for limb in clip.limbs:
        pts, planted = [], []
        for t, rot, pos in frames:
            r.apply(rot, pos, clip.root)
            bpy.context.view_layer.update()
            p = r.foot_points(limb.mesh)
            pts.append((float(p[:, 0].mean()), float(p[:, 1].mean())))
            planted.append(limb.target(t)[1] == 0)
        pairs = [i for i in range(len(pts) - 1) if planted[i] and planted[i + 1]]
        if not pairs:
            out[limb.name] = None
            continue
        back = sum(abs((pts[i + 1][1] - pts[i][1]) * r.fps - SPEED) for i in pairs) / len(pairs)
        drift, start = 0.0, None
        for i in range(len(pts)):
            if planted[i]:
                start = pts[i][0] if start is None else start
                drift = max(drift, abs(pts[i][0] - start))
            else:
                start = None
        out[limb.name] = (round(back, 2), round(drift, 4))
    return out


def run():
    r = rig()
    r.rest()
    bpy.context.view_layer.update()
    sk = Skeleton()
    sk.check_against_blend({o["joint"]: o for o in bpy.data.objects if o.name.startswith("RIG_") and "joint" in o})
    lines = r.run([lambda: clip_crawl(sk)])  # prints its own line
    clip = clip_crawl(sk)
    frames = r.sample(clip)
    lines = lines[:0]
    lines.append("duty: " + ", ".join(f"{l.name} {l.duty:.2f}" for l in clip.limbs))
    lines.append("planted samples out of reach: " + ", ".join(f"{l.name} {l.clamped}" for l in clip.limbs))
    lines.append(f"stance slip (planted samples; back-speed error studs/s, sideways drift studs): "
                 f"{stance_slip(r, clip, frames)}")
    low, part = clearance(r, clip, frames)
    shift = max(abs(p[2] - clip.pose(t)[1][2]) for t, _, p in frames)  # what the kit's grounding changed
    lines.append(f"lowest body point {low} studs ({part}); grounding correction max {shift:.4f} studs")
    r.rest()
    print("\n".join(lines))
    return lines


if __name__ == "__main__":
    run()
