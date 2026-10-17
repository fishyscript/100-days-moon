# PlayerLifeSystem

## Purpose

Owns manual character loading, alive/dead transitions, death presentation and approved opening recovery. Dead run participants can spectate living teammates through the client controller. [Server](../../src/server/Systems/PlayerLifeSystem.luau), [spectating](../../src/client/Controllers/SpectateController.luau). Related: [opening combat QA](../OnboardingCombatQA.md), [animation](PlayerAnimationController.md), [raid camera ownership](RaidUFOPresentationSystem.md).

## Code

- [PlayerLifeSystem.luau](../../src/server/Systems/PlayerLifeSystem.luau) disables `Players.CharacterAutoLoads`, loads waiting players, applies class Humanoid stats, ensures a server Animator, and reports life changes to RunState. It handles both `Humanoid.Died` and missing-character/root paths with a per-player death guard.
- [RunOpeningSystem.luau](../../src/server/Systems/RunOpeningSystem.luau) decides recovery eligibility and supplies a recovery pose. PlayerLife spills sack contents on death/departure, resolves recovery success/failure, and closes the class kit/reports final death when recovery is unavailable. [Integration](../../src/server/Systems/PlayerLifeSystem.luau).
- [RagdollUtility.luau](../../src/server/Modules/RagdollUtility.luau) supplies ragdolls; optional custom death animation IDs come from [PlayerAnimationConfig.luau](../../src/shared/Config/PlayerAnimationConfig.luau). [Death presentation](../../src/server/Systems/PlayerLifeSystem.luau).
- [SpectateController.luau](../../src/client/Controllers/SpectateController.luau) sorts living teammate targets by UserId, changes CameraSubject, binds previous/next controls, and exposes `SetCinematicSuspended` to cooperate with raid cameras.

## Remotes and data

- This system registers no direct life/death request remote or datastore. It publishes `IsAlive` and uses RunState participant/alive APIs. Waiting-player loading initializes `RunParticipant=false`; character preparation reports alive only after checking run/player/recovery state. [Server lifecycle](../../src/server/Systems/PlayerLifeSystem.luau).
- Accepted recovery remains pending through the configured delay, then uses `LoadCharacterAsync`, reapplies class health and resolves the recovery. Departure, ended runs, lost recovery eligibility or load failure terminate that path. Recovered characters receive an invisible temporary ForceField. [Recovery](../../src/server/Systems/PlayerLifeSystem.luau).
- `ApplyOxygenDamage(player, elapsedSeconds?)` first requires local alive state and `RunState.CanPlayerTakeDamage`, then applies elapsed-time suffocation damage. [API](../../src/server/Systems/PlayerLifeSystem.luau).
- Spectating reads replicated `RunParticipant` and `IsAlive`, requires a teammate character/Humanoid, and presents `No teammate alive` when no valid subject exists. Its authored UI contract is `PlayerGui.GameHUD.SpectateControls` with `TargetLabel`, `PrevButton` and `NextButton`. [Client](../../src/client/Controllers/SpectateController.luau).

## Config

Direct reads include `RUN_OPENING.RECOVERY` delay/ForceField/invulnerability settings, Studio fast recovery delay gated by `STUDIO_TEST.ATTRIBUTE_NAME`, `PLAYER_ANIMATIONS.ACTION_FADE_SECONDS` / `DEATH_RAGDOLL_DELAY_SECONDS`, and `OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND` / `UPDATE_INTERVAL_SECONDS`. [Consumer](../../src/server/Systems/PlayerLifeSystem.luau), [GameConfig](../../src/shared/Config/GameConfig.luau). SpectateController has no direct GameConfig read. [Client](../../src/client/Controllers/SpectateController.luau).

## Known issues

- (verify) Exercise Died, reset/root destruction and CharacterRemoving without duplicate spills/death reporting; test recovery when a teammate powers the generator during the delay. These are source-defined branches, not newly observed Studio results. [Server](../../src/server/Systems/PlayerLifeSystem.luau).
- (verify) Check spectate target death/departure, no-target presentation and camera restoration after a raid cinematic. [SpectateController](../../src/client/Controllers/SpectateController.luau).
