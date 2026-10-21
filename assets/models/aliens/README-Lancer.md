# Lancer (RifleAlien body)

Status: built and export-verified by the agent overnight (2026-10-21); **not yet in Studio**.
Config key `RifleAlien`, template `ServerStorage.Assets.Enemies.RifleAlien`, import model `Alien_Lancer`.

- Height 7.15 studs, bounds [-2.02, -1.159926, 0.0] to [2.428453, 1.65, 7.15].
- 1,584 triangles (budget 9,000), 22 single-material objects.
- R6 topology: see `rig-Lancer.json` for part centres, joints, root box, equipment and attachments.

| Roblox part | Leader mesh | Welded details |
|---|---|---|
| Torso | `ALN_Torso_Chitin` | ALN_TorsoUnder_Flesh, ALN_TorsoPlates_ChitinLight, ALN_TorsoSac_CrimsonDark, ALN_TorsoPores_Crimson, ALN_TorsoCore_Crimson |
| Head | `ALN_Head_Chitin` | ALN_HeadCrest_Bone, ALN_HeadVisor_Crimson |
| Left Arm | `ALN_LeftArm_Chitin` | ALN_LeftArmPads_ChitinLight, ALN_LeftArmClaws_Bone |
| Right Arm | `ALN_RightArm_Chitin` | ALN_RightArmPads_ChitinLight |
| Left Leg | `ALN_LeftLeg_Chitin` | ALN_LeftLegToes_Bone |
| Right Leg | `ALN_RightLeg_Chitin` | ALN_RightLegToes_Bone |

Equipment: `CannonHandle` on `Right Arm` (`ALN_CannonHandle_Chitin`).

## Notes

Mid-build chitin body with a crimson-dark back sac and glowing pores, a wedge head with a tall bone crest and a wide crimson visor, a clawed left arm and a chitin cannon fused to the right forearm (the CannonHandle; its Muzzle attachment sits at the bore). The cannon points down at rest and forward when the R6 tool-hold clip raises the arm.

## Rebuild

```powershell
python -B assets/models/aliens/run.py Lancer [--quick] [--geometry-only] [--no-export]
```
