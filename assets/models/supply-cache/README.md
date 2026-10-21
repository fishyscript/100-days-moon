# Supply cache

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
The POI loot chest from [the spec](../../../docs/specs/poi-supply-caches.md), built with
`assets/models/poi-kit/poi_kit.py` in the camp-machine family: charcoal base on four bolted
foot nests, sage body with recessed seams and an orange stripe, cyan status strip, yellow
latches and handle, sand lid with a charcoal trim on a steel rear hinge.

- Dimensions [6.0, 4.5, 2.99] studs, 1,312 triangles, 14 single-material objects.
- Origin at the base centre on the ground; front -Y, up +Z; one unit per stud.
- `markers.json`: Root, one Collision box, PromptAnchor (front face), StatusLight position,
  the Lid group (members, rear-hinge pivot, local X axis, 105 degrees open).
- `beauty-open.png` shows the lid rotated open about that pivot.

## Rebuild

```powershell
python -B assets/models/poi-kit/run_build.py assets/models/supply-cache/build.py [--quick] [--geometry-only] [--no-export]
```
