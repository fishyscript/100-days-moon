# PlayerLifeSystem

## Purpose

Owns manual character loading, alive/dead transitions, death presentation and approved opening recovery. Dead run participants can spectate living teammates through the client controller. [Server](../../src/server/Systems/PlayerLifeSystem.luau), [spectating](../../src/client/Controllers/SpectateController.luau). Related: [opening combat QA](../OnboardingCombatQA.md), [animation](PlayerAnimationController.md), [raid camera ownership](RaidCutsceneSystem.md).

## Code

- [PlayerLifeSystem.luau](../../src/server/Systems/PlayerLifeSystem.luau) disables `Players.CharacterAutoLoads`, loads waiting players, applies class Humanoid stats, ensures a server Animator, and reports life changes to RunState. It handles both `Humanoid.Died` and missing-character/root paths with a per-player death guard.
- [RunOpeningSystem.luau](../../src/server/Systems/RunOpeningSystem.luau) decides recovery eligibility and supplies a recovery pose. PlayerLife spills sack contents on death/departure, resolves recovery success/failure, and closes the class kit/reports final death when recovery is unavailable. [Integration](../../src/server/Systems/PlayerLifeSystem.luau).
- [RagdollUtility.luau](../../src/server/Modules/RagdollUtility.luau) supplies ragdolls; optional custom death animation IDs come from [PlayerAnimationConfig.luau](../../src/shared/Config/PlayerAnimationConfig.luau). [Death presentation](../../src/server/Systems/PlayerLifeSystem.luau).
- [SpectateController.luau](../../src/client/Controllers/SpectateController.luau) sorts living teammate targets by UserId, changes CameraSubject, binds previous/next controls, and exposes `SetCinematicSuspended` to cooperate with raid cameras.

## Remotes and data

- This system registers no direct life/death request remote or datastore. It publishes `IsAlive`, `CrewHealth` and `CrewMaxHealth` and uses RunState participant/alive APIs. Waiting-player loading initializes `RunParticipant=false`; character preparation reports alive only after checking run/player/recovery state. [Server lifecycle](../../src/server/Systems/PlayerLifeSystem.luau).
- Accepted recovery remains pending through the configured delay, then uses `LoadCharacterAsync`, reapplies class health and resolves the recovery. Departure, ended runs, lost recovery eligibility or load failure terminate that path. Recovered characters receive an invisible temporary ForceField. [Recovery](../../src/server/Systems/PlayerLifeSystem.luau).
- `ApplyOxygenDamage(player, elapsedSeconds?)` first requires local alive state and `RunState.CanPlayerTakeDamage`, then applies elapsed-time suffocation damage. [API](../../src/server/Systems/PlayerLifeSystem.luau).
- Spectating reads replicated `RunParticipant` and `IsAlive`, requires a teammate character/Humanoid, and presents `No teammate alive` when no valid subject exists. [Client](../../src/client/Controllers/SpectateController.luau).
- **Spectator controls (2026-11-05).** The old boxed `GameHUD.SpectateControls` panel is retired; SpectateController hides it if the place still has it. It now builds `SpectateHUD` in the tutorial-arrow style the human asked for (option "Bottom center", chat, 2026-11-05; [spec](../specs/raid-and-spectator-arrows.md)).
  - **Layout:** a `SPECTATING` title over the teammate's display name at the bottom center, between white chevron buttons ([GuidanceChevron](../../src/client/UI/GuidanceChevron.luau), no dot). Hit areas are 56 px before scaling and never under `MIN_TOUCH_PIXELS` (48) on screen, since the notification scale shrinks the controls on phones.
  - **Input:** Q/E and L1/R1 switch target, only while the controls show. `[Q]` and `[E]` hints show for keyboard players and dim with the chevrons.
  - **Who follows a teammate:** teammate deaths, respawns and departures retarget only a spectating run participant. Before, any local player with `IsAlive ~= true`, participant or not, could have their camera moved.
  - **Feedback:** a press nudges the chevron outward. With no teammate alive, the chevrons dim and stop responding.
  - **Visibility:** it shows while spectating, and hides during `SetCinematicSuspended` and whenever `HUDController.IsVisible()` is false (cinematics, results).
  - **Config:** `HUDConfig.SPECTATE`.
  - **Removed:** VisualSystem's layout for the old frame and `MoonRuntime`.
  - **Studio**, desktop: forced locally, it showed `No teammate alive` with dim chevrons and key hints; it hid on the results screen. Two clients, phone and tablet are (verify).

## Config

Direct reads include `RUN_OPENING.RECOVERY` delay/ForceField/invulnerability settings, Studio fast recovery delay gated by `STUDIO_TEST.ATTRIBUTE_NAME`, `PLAYER_ANIMATIONS.ACTION_FADE_SECONDS` / `DEATH_RAGDOLL_DELAY_SECONDS`, and `OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND` / `UPDATE_INTERVAL_SECONDS`. [Consumer](../../src/server/Systems/PlayerLifeSystem.luau), [GameConfig](../../src/shared/Config/GameConfig.luau). SpectateController reads `HUDConfig.SPECTATE` and `HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE`. [Client](../../src/client/Controllers/SpectateController.luau).

## Crew health mirror (HUD step 10)

- The server initializes both mirror attributes to zero when binding a player. Each `CharacterAdded` replaces the previous character binding, applies class Humanoid stats, then publishes raw `Health` and `MaxHealth`. Attribute names come from `HUDConfig.CREWMATES.HEALTH_ATTRIBUTE` and `MAX_HEALTH_ATTRIBUTE`; no client request or new remote is involved. [Server](../../src/server/Systems/PlayerLifeSystem.luau), [config](../../src/shared/Config/HUDConfig.luau), [approved spec](../specs/new-game-hud.md#crewmates).
- `HealthChanged` and the `MaxHealth` property signal publish subsequent changes, including the existing `RunSessionSystem.restoreAliveSnapshot` health assignment. Death forces `CrewHealth=0`, and later changes from that dead Humanoid cannot restore a positive mirror. A new character restores its own health and maximum. [Mirror/death lifecycle](../../src/server/Systems/PlayerLifeSystem.luau), [rejoin writer](../../src/server/Systems/RunSessionSystem.luau).
- Character removal clears current health and disconnects that character's health, maximum-health, death and root-destruction subscriptions. Respawn disconnects the old binding before attaching the replacement; stale character preparation is rejected after `WaitForChild`. Player departure also disconnects both player lifecycle subscriptions. `CrewMaxHealth` retains the last known maximum until the next character is prepared. [Connection ownership](../../src/server/Systems/PlayerLifeSystem.luau).
- `node tools/hud/run-crew-health-tests.mjs` runs the production PlayerLifeSystem and the production rejoin restoration function against offline engine doubles. It covers class-adjusted initialization, damage, maximum changes, death, respawn, stale preparation, character removal, rejoin restoration and player departure. Multi-client replication and real character streaming remain **(verify)**; this harness is offline evidence. [Runner](../../tools/hud/run-crew-health-tests.mjs), [cases](../../tools/hud/crew-health-tests.luau).

## Known issues

- (verify) Exercise Died, reset/root destruction and CharacterRemoving without duplicate spills/death reporting; test recovery when a teammate powers the generator during the delay. These are source-defined branches, not newly observed Studio results. [Server](../../src/server/Systems/PlayerLifeSystem.luau).
- (verify) Check spectate target death/departure, no-target presentation and camera restoration after a raid cinematic. [SpectateController](../../src/client/Controllers/SpectateController.luau).
