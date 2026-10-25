# Lancer surface candidate

Rebuilt and checked; visual acceptance remains incomplete.

Current evidence: [surface-acceptance.json](surface-acceptance.json), [surface-review.md](surface-review.md), [compare-master.png](compare-master.png). Earlier carve and delivery reports describe superseded geometry.

Budget: 6914 / 7000 triangles, 43 / 64 single-material objects.

| View | IoU | Required | Result |
|---|---:|---:|---|
| front | 0.883620 | 0.88 | PASS |
| left | 0.897861 | 0.88 | PASS |
| back | 0.851643 | 0.85 | PASS |
| top | 0.747585 | 0.80 | FAIL |
| Master camera | 0.605861 | 0.85 | FAIL |

Technical checks: True. Animation re-run: True. Full art acceptance: False.

Replay from repo root: `python -B assets/models/aliens-v2/lancer/rebuild_surface_local.py`. It returns 2 when technical delivery succeeds but visual acceptance fails.

Lancer folder only. No kit/other body edits, commit, Roblox Studio or upload.
Not run, as instructed. Offline XML/actions are not Roblox playback or mobile acceptance.
