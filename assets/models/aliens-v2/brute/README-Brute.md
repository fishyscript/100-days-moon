# Brute - organic surface candidate

**Art acceptance incomplete.** See [surface-review.md](surface-review.md).

Budget: 6,716/7,000 triangles, 51/64 objects.
Geometry: True; rig: True; FBX round-trip: True.

| View | IoU | Required | Result |
|---|---:|---:|---|
| front | 0.901832 | 0.88 | PASS |
| left | 0.873717 | 0.88 | FAIL |
| back | 0.878013 | 0.85 | PASS |
| top | 0.769767 | 0.80 | FAIL |
| Master, solved perspective | 0.694881 | 0.85 | FAIL |

All five animations rerun/validated: True. Sources and rig preserved: True.
Walk mean slide: 0.000001 studs/s (target <0.3).

[Master comparison](compare-master.png) | [Camera and IoU](compare-master.json) | [Full audit](surface-acceptance.json).

The master uses exactly the first idle keyframe. The search changes only perspective camera parameters and framing.
Offline Blender/XML evidence does not establish Roblox/native/mobile animation acceptance.

Replay: `python -B assets/models/aliens-v2/brute/run_surface.py all` from repo root.
Exit 2 means an acceptance gate remains unmet. Old carve/delivery reports are historical.
Only Brute files changed; no Studio, upload or commit.
