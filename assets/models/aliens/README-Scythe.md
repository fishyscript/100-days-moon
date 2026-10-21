# Scythe (SwordAlien body)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Config key `SwordAlien`, template `ServerStorage.Assets.Enemies.SwordAlien`, import model `Alien_Scythe`.

- Height 6.58 studs, bounds [-2.175, -1.370063, 0.0] to [2.35, 2.1, 6.575].
- 1,316 triangles (budget 9,000), 22 single-material objects.
- R6 topology: see `rig-Scythe.json` for part centres, joints, root box, equipment and attachments.

| Roblox part | Leader mesh | Welded details |
|---|---|---|
| Torso | `ALN_Torso_Chitin` | ALN_TorsoUnder_Flesh, ALN_TorsoPlates_ChitinLight, ALN_TorsoCore_Crimson, ALN_TorsoCoreRing_CrimsonDark, ALN_TorsoSpines_Bone |
| Head | `ALN_Head_Chitin` | ALN_HeadEye_Crimson, ALN_HeadJaw_Bone |
| Left Arm | `ALN_LeftArm_Chitin` | ALN_LeftArmPads_ChitinLight, ALN_LeftArmClaws_Bone |
| Right Arm | `ALN_RightArm_Chitin` | ALN_RightArmPads_ChitinLight, ALN_RightArmClaws_Bone |
| Left Leg | `ALN_LeftLeg_Chitin` | ALN_LeftLegToes_Bone |
| Right Leg | `ALN_RightLeg_Chitin` | ALN_RightLegToes_Bone |

Equipment: `SwordHandle` on `Right Arm` (`ALN_SwordHandle_Bone`).

## Notes

Lean hunched chitin body over a maroon under-body, a long swept-back head with a crimson eye slit, bone spines and jaw tusks, long arms with forward elbows, and a bone scythe blade grown from the right forearm (the SwordHandle). Legs read digitigrade inside one R6 leg part with bone toes.

## Rebuild

```powershell
python -B assets/models/aliens/run.py Scythe [--quick] [--geometry-only] [--no-export]
```
