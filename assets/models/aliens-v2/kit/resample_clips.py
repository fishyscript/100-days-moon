"""Resample alien-anim-1 clip sources to a fixed rate of Linear keys.

Pose fitting and polishing can leave very dense sources (the Brute walk had
1,153 keys in 0.6 s), which export to multi-megabyte KeyframeSequences. This
rewrites `assets/models/aliens-v2/<slug>/anims/<clip>.json` with keys every
1/FPS seconds plus the exact clip end, marker times and pose-reference times,
each sampled from the original curve with Clip.pose, all Linear. Loops stay
seamless because the end key is sampled from the source end, which already
equals its start. The original source is kept in `<slug>/.runtime/resample/`.

Run with Blender's Python (numpy):
    "C:\\Program Files\\Blender Foundation\\Blender 4.4\\blender.exe" --background --factory-startup \
        --python assets/models/aliens-v2/kit/resample_clips.py -- scythe brute lancer
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import numpy as np  # noqa: E402
from anim import Clip  # noqa: E402

FPS = 60


def resample(path: Path, backup_dir: Path) -> tuple[int, int]:
    data = json.loads(path.read_text())
    clip = Clip(data)
    backup_dir.mkdir(parents=True, exist_ok=True)
    backup = backup_dir / path.name
    if not backup.exists():
        backup.write_text(json.dumps(data, indent=1))
    end = clip.duration
    anchors = {round(end, 6)}
    anchors |= {round(float(m["time"]), 6) for m in data.get("markers", [])}
    anchors |= {round(float(r["time"]), 6) for r in data.get("refs", [])}
    grid = {round(float(t), 6) for t in np.arange(0, end, 1 / FPS)}
    times = sorted(t for t in grid | anchors if 0 <= t <= end)
    # Drop grid points closer than 1 ms to an anchor so key spacing stays sane.
    times = [t for t in times if t in anchors or all(abs(t - a) >= 1e-3 for a in anchors)]
    # Keep only the joints the source keys. Clip.pose returns all of them, and every joint written here
    # exports at Weight 1, so a partial clip (the Lancer's upper-body toolHold) became a full-body pose
    # that hid its walk and idle (2026-11-22).
    def sample(t: float) -> dict:
        return {name: value for name, value in clip.pose(t).items() if name in clip.active}

    keys = [{"time": t, "easing": "Linear", "direction": "InOut", "joints": sample(t)} for t in times]
    if data.get("loop"):
        keys[-1]["joints"] = sample(0.0)
    out = dict(data)
    out["keyframes"] = keys
    out["resampled"] = {"tool": "kit/resample_clips.py", "fps": FPS, "source_keys": len(data["keyframes"])}
    Clip(out)  # validate
    path.write_text(json.dumps(out, indent=1))
    return len(data["keyframes"]), len(keys)


def main(slugs):
    for slug in slugs:
        folder = HERE.parent / slug
        for path in sorted((folder / "anims").glob("*.json")):
            if path.stem.endswith("-report"):
                continue
            before, after = resample(path, folder / ".runtime" / "resample")
            print(f"RESAMPLED {slug}/{path.stem}: {before} -> {after} keys")


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
