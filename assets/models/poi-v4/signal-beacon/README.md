# Signal Beacon mast (V4)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Built with `assets/models/poi-kit/poi_kit.py` in the camp-machine family style.

## Size and mesh

- Bounds [-2.477329969406128, -1.5805679559707642, -0.1899999976158142] to [2.477329969406128, 2.805567979812622, 16.89995574951172] studs; dimensions [4.95466, 4.386136, 17.089956].
- 2,832 triangles (budget 3,000), 16 single-material objects.
- Origin at the PlacementRoot on the ground; front -Y, up +Z; one unit per stud.
- Collision boxes: 2. Optional cave objects: 0.

Largest objects:

| Object | Triangles |
|---|---:|
| SBN_Frame_Charcoal | 944 |
| SBN_Sleeve_Sand | 372 |
| SBN_Mast_Steel | 292 |
| SBN_Handle_Yellow | 260 |
| SBN_Dish_Steel | 224 |
| SBN_DishArm_Charcoal | 152 |
| SBN_TopLight_Charcoal | 124 |
| SBN_Box_Sage | 88 |
| SBN_Stripes_Orange | 64 |
| SBN_Vents_Recess | 48 |
| SBN_Charge1_Charcoal | 44 |
| SBN_Charge2_Charcoal | 44 |

## Sockets (Blender coordinates, from the V3 baseline)



## Notes

An upright relay mast: three splayed charcoal legs with buried pads, a sage control box with a yellow handle on the prompt face (-Y), a steel mast with charcoal collars, a sand sleeve and orange stripes, six charge segments up the front (shipped unlit), a sand emitter housing with the top light, and a small steel dish on an arm that turns about the mast axis.

## Rebuild

```powershell
python -B assets/models/poi-v4/signal-beacon/run.py
```

`--quick` renders 448 px / 8 samples. All outputs stay in this folder. `markers.json`
and `mesh-report.json` are read by `tools/model-install/build_poi_install_spec.py`.
