# Brute (BruteAlien body)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Config key `BruteAlien`, template `ServerStorage.Assets.Enemies.BruteAlien`, import model `Alien_Brute`.

- Height 7.60 studs, bounds [-3.45, -2.417398, 0.0] to [3.95, 2.615213, 7.6].
- 1,880 triangles (budget 10,000), 23 single-material objects.
- R6 topology: see `rig-Brute.json` for part centres, joints, root box, equipment and attachments.

| Roblox part | Leader mesh | Welded details |
|---|---|---|
| Torso | `ALN_Torso_Chitin` | ALN_TorsoUnder_Flesh, ALN_TorsoPlates_ChitinLight, ALN_TorsoCore_Crimson, ALN_TorsoCoreRing_CrimsonDark, ALN_TorsoSpines_Bone, ALN_TorsoStuds_Bone |
| Head | `ALN_Head_Chitin` | ALN_HeadBrow_ChitinLight, ALN_HeadEyes_Crimson, ALN_HeadTusks_Bone |
| Left Arm | `ALN_LeftArm_Chitin` | ALN_LeftArmClaws_Bone, ALN_LeftArmPads_ChitinLight |
| Right Arm | `ALN_RightArm_Chitin` | ALN_RightArmPads_ChitinLight |
| Left Leg | `ALN_LeftLeg_Chitin` | ALN_LeftLegToes_Bone |
| Right Leg | `ALN_RightLeg_Chitin` | ALN_RightLegToes_Bone |

Equipment: `ClubHandle` on `Right Arm` (`ALN_ClubHandle_Bone`).

## Notes

Broad armoured chitin body with big shoulder plates, back spines and bone studs, a small sunken head with tusks and twin crimson eyes, a heavy left arm with claws and an enormous right arm that ends in a bone club fist (the ClubHandle) hanging near the ground. Short thick legs with three toes.

## Rebuild

```powershell
python -B assets/models/aliens/run.py Brute [--quick] [--geometry-only] [--no-export]
```
