# Lobby TutorialStatusSystem

## Purpose

Publish the saved tutorial status in the lobby without creating a separate training expedition. [TutorialStatusSystem](../../src/lobby/server/Systems/TutorialStatusSystem.luau) is the lobby counterpart to game [TutorialProgressSystem](TutorialProgressSystem.md).

## Code

- [TutorialStatusSystem](../../src/lobby/server/Systems/TutorialStatusSystem.luau): priority 12; converts profile tutorial status/reward state to network enums and publishes on sync/profile snapshot changes.
- [TutorialRules](../../src/shared/Modules/TutorialRules.luau): finds the first incomplete objective; [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau): supplies the persisted record.
- [LobbyFoundationUIController](LobbyFoundationUIController.md) consumes the shared Foundation UI path. Related background: [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Remotes and data

The [system](../../src/lobby/server/Systems/TutorialStatusSystem.luau) handles `FoundationNetwork.Packets.TutorialCommand`: Sync is rate limited separately; retired Replay/EndReplay values clear `ReplayTrainingQueued` and republish. It checks player presence and request-table shape. It sends `TutorialSnapshot` with saved completion mask, active step/status/reward state, automatic entry for incomplete profiles, `replaying=false`, `canSkip=false`, `canReplay=false`, and `saving=false`. Packet enums/schema are in [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau). It does not mutate persisted tutorial progress.

## Config

The [system](../../src/lobby/server/Systems/TutorialStatusSystem.luau) reads `FOUNDATION.TUTORIAL.VERSION` and `COMMAND_COOLDOWN_SECONDS`, with objective lookup through [TutorialRules](../../src/shared/Modules/TutorialRules.luau); these live in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau) exposed by [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- (verify) Rolling-deploy compatibility with older lobby clients needs a published-client check. Reserved tutorial commands in [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) must not be interpreted as permission to enable retired replay/skip flows.

## Skip tutorial (2026-11-21)

- Handles `TutorialCommandAction.SkipTutorial` (8) from the lobby Settings row ([skip-tutorial](../specs/skip-tutorial.md)):
  - a skip-only cooldown;
  - a loaded profile;
  - `PlayerDataService.ApplyTutorialSkip`;
  - then one retry loop per player confirming `"TutorialSkipped"` (`CRITICAL_SAVE_RETRY_SECONDS`).
- `publish` also sets `TutorialSkipped` and `TutorialRewardEligible` from the saved record.
- Studio (lobby place, Galaxy A06 size, 2026-11-21): Off → "Lose 50 StarDust?" → YES → status 3
  and the row reads "Tutorial Skipped". The console was clean.
