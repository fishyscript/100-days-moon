"""Pin the Scythe walk's planted foot to the ground (Blender; run via run_ground_walk.py).

The fitted walk plants each foot in turn, but the left stance hovered +0.06 studs
and the right sat -0.02 studs below ground (anims/walk.json before this pass is
kept in .runtime/walk-before-symmetrize.json, the name of an earlier,
abandoned mirroring pass). This resamples the clip at 60 fps
with Linear keys and offsets Root height each frame by -min(left, right foot
height), lightly smoothed, so the lower (planted) foot sits on z = 0. Horizontal
motion, and so the stride and slide, is unchanged.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "kit"))
sys.path.insert(0, str(HERE))
import numpy as np  # noqa: E402
from anim import Clip  # noqa: E402
from geometry import transform_points  # noqa: E402
from rig import pose_matrices  # noqa: E402

SAMPLE_FPS = 60


def foot_min_z(meshes, rig, clip, time):
    """Lowest world height of each foot's vertices at a clip time (no forward travel)."""
    mats = pose_matrices(rig["joints"], clip.pose(time))
    out = {}
    for foot in ("LeftFoot", "RightFoot"):
        verts = np.concatenate([m.vertices for m in meshes if m.part == foot])
        out[foot] = float(transform_points(verts, mats[foot])[:, 2].min())
    return out


def main():
    import bpy
    from build_common import meshes_from_scene

    config = json.loads((HERE / "body.json").read_text())
    rig = json.loads((HERE / f"rig-{config['body']}.json").read_text())
    source = json.loads((HERE / ".runtime" / "walk-before-symmetrize.json").read_text())
    clip = Clip(source)
    T = clip.duration
    bpy.ops.wm.open_mainfile(filepath=str(HERE / f"{config['importModelName']}.blend"))
    meshes = meshes_from_scene()
    taus = [float(t) for t in np.arange(0, T, 1 / SAMPLE_FPS) if T - t > 1e-6]
    lows = np.array([min(foot_min_z(meshes, rig, clip, t).values()) for t in taus])
    # Circular 1-2-1 smoothing keeps the loop seamless.
    offset = -(np.roll(lows, 1) + 2 * lows + np.roll(lows, -1)) / 4
    keys = []
    for tau, dz in zip(taus + [T], list(offset) + [offset[0]]):
        pose = clip.pose(tau if tau < T else 0.0)
        pose["Root"]["pos"][2] += float(dz)
        keys.append({"time": round(tau, 6), "easing": "Linear", "direction": "InOut", "joints": pose})
    new = dict(source)
    new["keyframes"] = keys
    new["grounded"] = {"tool": "ground_walk.py", "fps": SAMPLE_FPS, "root_offset_range": [float(offset.min()), float(offset.max())]}
    (HERE / "anims" / "walk.json").write_text(json.dumps(new, indent=1))
    print("GROUNDED", len(keys), "keys; root offset range", float(offset.min()), float(offset.max()))


if __name__ == "__main__":
    main()
