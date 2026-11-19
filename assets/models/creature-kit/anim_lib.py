"""Keyed-track animation clips for empties-based creature rigs (shared kit).

A clip is keyed tracks per joint (degrees, XYZ Euler in world-aligned joint
frames) plus additive functions of time; the root joint may also translate
(studs). Clips are sampled at FPS into <out>/<clip>.json (schema
creature-anim-1) and baked into one slotted Blender action per clip.

Walk clips can set `ground` (foot mesh names): each frame the root is lowered
or raised so the lowest foot touches z = 0, and `report_slip` measures how far
the planted foot slides against the clip's `speed` (in-place cycles move the
planted foot backwards at the walk speed). Derived from the Burrower's
author_anims.py, which keeps its own copy.
"""
import json
import math
import os

import bpy
import numpy as np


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
    if mode == "back":
        s = 1.70158
        u -= 1
        return u * u * ((s + 1) * u + s) + 1
    return u * u * (3 - 2 * u)


class Track:
    """Keys of (time, (x, y, z)[, easing]); a key's easing shapes the segment arriving at it."""

    def __init__(self, *keys):
        self.keys = sorted(((float(k[0]), tuple(float(c) for c in k[1]), k[2] if len(k) > 2 else "smooth")
                            for k in keys), key=lambda k: k[0])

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
    """Right-side rotation to the left side: (x, -y, -z)."""
    return (v[0], -v[1], -v[2])


def with_mirror(pose):
    out = dict(pose)
    for j, v in pose.items():
        if j.endswith("_R"):
            out[j[:-2] + "_L"] = mirror(v)
    return out


def wave(amp, freq, phase=0.0, t0=0.0, t1=1e9, fade=0.0):
    def f(t):
        if t < t0 or t > t1:
            return 0.0
        w = 1.0 if fade <= 0 else min(1.0, (t - t0) / fade, (t1 - t) / fade)
        return amp * w * math.sin(2 * math.pi * freq * t + phase)
    return f


class Clip:
    def __init__(self, name, duration, loop, priority, markers=None, root="Root"):
        self.name, self.duration, self.loop, self.priority = name, duration, loop, priority
        self.markers = markers or {}
        self.root = root
        self.rot, self.pos, self.adds = {}, None, []
        self.ground = None  # list of foot mesh names, or None
        self.speed = 0.0  # studs/s for in-place locomotion (slip report)

    def key(self, joint, *keys):
        self.rot[joint] = Track(*keys)
        return self

    def keys_from(self, timeline):
        """timeline: [(t, pose, easing)]; keys every joint any pose mentions (missing = rest)."""
        joints = sorted({j for _, p, _ in timeline for j in p})
        for j in joints:
            self.key(j, *[(t, p.get(j, (0, 0, 0)), m) for t, p, m in timeline])
        return self

    def root_pos(self, *keys):
        self.pos = Track(*keys)
        return self

    def add(self, fn):
        """fn(t) -> {joint: (dx, dy, dz)}; key 'RootPos' adds to the root position."""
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


class Rig:
    def __init__(self, rig_prefix, mesh_prefix, action_prefix, body, out_dir, fps=30):
        self.rig_prefix, self.mesh_prefix, self.action_prefix = rig_prefix, mesh_prefix, action_prefix
        self.body, self.out_dir, self.fps = body, out_dir, fps
        self.objs = {o["joint"]: o for o in bpy.data.objects if o.name.startswith(rig_prefix) and "joint" in o}
        self._low = {}

    def apply(self, rot, pos, root="Root"):
        for joint, o in self.objs.items():
            r = rot.get(joint, (0, 0, 0))
            o.rotation_euler = [math.radians(v) for v in r]
            if joint == root:
                o.location = [a + b for a, b in zip(o["rest_location"], pos)]

    def _lowest_local(self, mesh_name, n=12):
        if mesh_name not in self._low:
            me = bpy.data.objects[mesh_name].data
            co = np.array([v.co[:] for v in me.vertices])
            self._low[mesh_name] = co[np.argsort(co[:, 2])[: max(n, len(co) // 6)]]
        return self._low[mesh_name]

    def foot_points(self, mesh_name):
        o = bpy.data.objects[mesh_name]
        m = np.array(o.matrix_world)
        pts = self._lowest_local(mesh_name)
        return pts @ m[:3, :3].T + m[:3, 3]

    def sample(self, clip):
        """Frames of (t, rot, pos); grounding adjusts the root z so the lowest foot is at 0."""
        n = int(round(clip.duration * self.fps))
        frames = []
        for i in range(n + 1):
            t = min(clip.duration, i / self.fps)
            rot, pos = clip.pose(t)
            if clip.ground:
                self.apply(rot, pos, clip.root)
                bpy.context.view_layer.update()
                low = min(self.foot_points(f)[:, 2].min() for f in clip.ground)
                pos = [pos[0], pos[1], pos[2] - low]
            frames.append((t, rot, pos))
        return frames

    def report_slip(self, clip, frames):
        """Per foot: mean |planted-foot y speed - walk speed| while the foot is lowest."""
        if not clip.ground or not clip.speed:
            return None
        track = {f: [] for f in clip.ground}
        for t, rot, pos in frames:
            self.apply(rot, pos, clip.root)
            bpy.context.view_layer.update()
            for f in clip.ground:
                p = self.foot_points(f)
                track[f].append((p[:, 2].min(), p[:, 1].mean()))
        out = {}
        for f, rows in track.items():
            rows = np.array(rows)
            vy = np.gradient(rows[:, 1]) * self.fps
            planted = rows[:, 0] < 0.05
            if planted.any():
                out[f] = {"planted_frames": int(planted.sum()),
                          "mean_planted_vy": round(float(vy[planted].mean()), 2),
                          "slip": round(float(np.abs(vy[planted] - clip.speed).mean()), 2)}
        return out

    def export_json(self, clip, frames):
        os.makedirs(self.out_dir, exist_ok=True)
        data = {"schema": "creature-anim-1", "body": self.body, "clip": clip.name,
                "duration": clip.duration, "loop": clip.loop, "priority": clip.priority, "fps": self.fps,
                "markers": clip.markers, "walkSpeed": clip.speed or None,
                "rotation": "degrees XYZ Euler (Rz @ Ry @ Rx) in world-aligned joint rest axes; root pos in studs",
                "keyframes": []}
        for t, rot, pos in frames:
            pose = {}
            for j in sorted(self.objs):
                r = rot.get(j)
                if r is not None and any(abs(v) > 1e-4 for v in r):
                    pose[j] = {"rot": [round(v, 3) for v in r]}
            if any(abs(v) > 1e-4 for v in pos):
                pose.setdefault(clip.root, {"rot": [0, 0, 0]})["pos"] = [round(v, 4) for v in pos]
            data["keyframes"].append({"time": round(t, 4), "pose": pose})
        with open(os.path.join(self.out_dir, f"{clip.name}.json"), "w", encoding="utf-8") as fh:
            json.dump(data, fh, separators=(",", ":"))

    def bake(self, clip, frames):
        name = self.action_prefix + clip.name
        old = bpy.data.actions.get(name)
        if old:
            bpy.data.actions.remove(old)
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        for joint, o in self.objs.items():
            o.animation_data_create().action = act
        for i, (t, rot, pos) in enumerate(frames):
            self.apply(rot, pos, clip.root)
            for joint, o in self.objs.items():
                o.keyframe_insert("rotation_euler", frame=1 + i)
                if joint == clip.root:
                    o.keyframe_insert("location", frame=1 + i)
        act.frame_range = (1, len(frames))
        for m, t in clip.markers.items():
            act.pose_markers.new(m).frame = 1 + int(round(t * self.fps))
        return act

    def use(self, clip_name):
        act = bpy.data.actions[self.action_prefix + clip_name]
        for o in self.objs.values():
            ad = o.animation_data_create()
            ad.action = act
            if ad.action_slot is None:
                match = [s for s in act.slots if s.name_display == o.name]
                if match:
                    ad.action_slot = match[0]
        sc = bpy.context.scene
        sc.render.fps = self.fps
        sc.frame_start, sc.frame_end = int(act.frame_range[0]), int(act.frame_range[1])
        sc.frame_set(sc.frame_start)

    def rest(self):
        for o in self.objs.values():
            if o.animation_data:
                o.animation_data.action = None
            o.rotation_euler = (0, 0, 0)
            o.location = o["rest_location"]

    def run(self, clips, names=None):
        for o in self.objs.values():  # sample from a clean pose
            if o.animation_data:
                o.animation_data.action = None
        lines = []
        for make in clips:
            clip = make()
            if names and clip.name not in names:
                continue
            unknown = set(clip.rot) - set(self.objs)
            if unknown:
                raise RuntimeError(f"{clip.name}: unknown joints {sorted(unknown)}")
            frames = self.sample(clip)
            slip = self.report_slip(clip, frames)
            self.export_json(clip, frames)
            self.bake(clip, frames)
            lines.append(f"{clip.name} {clip.duration}s {len(frames)} frames loop={clip.loop} markers={clip.markers}"
                         + (f" slip={slip}" if slip else ""))
        self.rest()
        print("\n".join(lines))
        return lines
