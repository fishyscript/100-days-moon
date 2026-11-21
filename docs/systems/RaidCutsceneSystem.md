# RaidCutsceneSystem

## Purpose

Publishes one server-timed landing shot before each raid. No carrier model, runtime template, motion, beam, departure or carrier audio is needed. The server movement lock remains independent of the client camera. Sources: [approved spec](../specs/raid-landing-cinematic.md), [publisher](../../src/server/Modules/RaidCutsceneSystem.luau), [movement lock](../../src/server/Systems/RaidCinematicMovementSystem.luau).

## Code and data flow

- [RaidDirector](../../src/server/Systems/RaidDirector.luau) initializes the publisher, closes crafting and item drags, locks participants, and publishes `Cinematic` with wave 1 before starting deployment. [RaidArrival](../../src/server/Modules/RaidArrival.luau) resolves the first drop with the same center/ground rules as deployment and raycasts the candidate camera point with its existing exclusion filter.
- [RaidCutsceneShotRules](../../src/shared/Modules/RaidCutsceneShotRules.luau) turns the drop-to-shield axis 60° to one side (`SIDE_ANGLE_DEGREES`) and places the camera 70 studs along it, 12 studs above the higher of drop or camera-ground height; its target is 14 studs above the drop. A camera straight down the camp axis passed through the camp on near fronts (first contact's front is about 34 studs out, level 1's 70): the generator and dome hid the impact in a 2026-10-25 playtest. [RaidArrival](../../src/server/Modules/RaidArrival.luau) `GetLandingShot` tries both sides, then raises the camera in 8-stud steps up to 32 until a ray from camera to target is clear, and returns the shot direction; the first drop is published with that direction as its `RaidDropFacing`, so the landing faces the camera the way it was tuned. Later drops still face the shield. Values live in [GameConfig](../../src/shared/Config/GameConfig.luau) `RAIDS.PRESENTATION.CUTSCENE.LANDING_SHOT`.
- [RaidCutscenePresentationSystem](../../src/server/Systems/RaidCutscenePresentationSystem.luau) (priority 2) creates the owned state root at server start. RaidDirector initializes only after map generation (30-48 s in Studio), and the client controller gives up waiting for the root long before; without this bootstrap the client disabled the cinematic (playtest, 2026-10-25).
- [RaidCutsceneTimeline](../../src/shared/Modules/RaidCutsceneTimeline.luau) retains the opening/closing fades and the warning minimum measured after preparation. Ordinary production plans last 8.6 s: camera fully revealed at 1.45, landing starts at 4.87, impact at 6.05, dust hold to 7.65, gameplay at 8.6. Fast mode lasts 1.97 s, with impact at 1.35 and a 0.5 s dust hold. The run-up remains 1.18 s in both modes. An outstanding first-contact hostile floor extends the empty-front hold, not the effect or dust hold. Sources: [timeline tests](../../src/server/Tests/RaidCutsceneTimelineTests.luau), [opening floor](../../src/server/Systems/RunOpeningSystem.luau).
- `RaidArrival.Deploy` accepts `firstDropAt`, `firstSpawnAt` and `beforeFirstSpawn`. Only the first group's first publication uses the planned impact deadline. It waits until `firstSpawnAt = gameplayAt` before invoking the callback that clears cutscene state, releases the lock and publishes `Dropping`; no first enemy spawns before this. Later groups, retries and shield-level re-cues retain normal landing leads. Sources: [arrival](../../src/server/Modules/RaidArrival.luau), [director](../../src/server/Systems/RaidDirector.luau).

## Publication and ownership

No new remote or saved data. `Workspace.Runtime.RaidCutsceneState` and its single `LandingShot` Folder carry `RaidCutsceneOwned = true`. The root contains `Active`, `RaidId`, `SequenceStartAt`, `OpeningBlackAt`, `OpeningFadeInAt`, `LandingAt`, `ImpactAt`, `FinalFadeOutAt`, `RestoreAt`, `FinalFadeInAt`, `GameplayAt`, `ShotCount` and `CutsceneRevision`. The shot contains `RaidId`, `ShotIndex`, `CameraAt`, `CameraCFrame`, `CameraTarget` and `Revision`; the shot revision matches the final root commit. Payload and child precede Active and root revision. Unowned roots are never replaced. Completion and cancellation clear owned shots and reset the payload. Source: [publisher](../../src/server/Modules/RaidCutsceneSystem.luau).

[RaidCutsceneController](../../src/client/Controllers/RaidCutsceneController.luau) validates ownership, raid/shot IDs, matching revisions, finite poses and ordered deadlines. It filters participants, seeks by server time and skips expired plans. Camera/input/visibility leases, crafting/interaction/spectate/helmet suspension, staged cancellation/hitch restoration and the [HUD banner](HUDController.md#banners-2026-10-19) first-shot hook remain. The single fixed pose also honors reduced motion. [RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau) accepts landing start/impact cues during Cinematic, Dropping and Active.

## Shared contracts and assets

`RunState` cinematic APIs, `RaidCinematicMovementSystem`, camera/visibility leases and Foundation's store/overlay stay in place for generator construction and lobby mounting. All shared readers now use `RAIDS.PRESENTATION.CUTSCENE`. The Rojo `RaidPresentationAssets` folder mapping still preserves unknown instances; its runtime template dependency and config key are removed. The Studio-owned UFO model (`ServerStorage.Assets.Enemies.UFOSmall`) and the `UFOEnter`, `UFOHover` and `UFOExit` sounds were deleted from the place on 2026-10-25; the place's version history is the only copy. Sources: [config](../../src/shared/Config/GameConfig.luau), [game mapping](../../default.project.json), [Foundation](../../src/shared/UI/Foundation/FoundationUIClient.luau), [approved spec](../specs/raid-landing-cinematic.md).

## Verification boundary

Pure timeline and pose coverage lives in [timeline tests](../../src/server/Tests/RaidCutsceneTimelineTests.luau) and [shot tests](../../src/server/Tests/RaidCutsceneShotRulesTests.luau), both registered in the [rules runner](../../tools/expedition-integration/run-rules-tests.mjs). Studio fast-mode playtest, 2026-10-25: first contact and a level-1 OuterPressure raid each set the local cutscene flag, held the scripted camera on the side shot, started the landing during `Cinematic` 1.17 s before impact, and spawned the first alien as the flag cleared; frames from the recurring shot (camera held at the published pose) show the dome at the frame edge and the glow, streak, impact and dust in open ground. Still (verify): the full-speed 8.6 s intro, other fronts and slopes, late joins and cancellation, generator construction, lobby, phone/tablet/desktop performance, reduced motion and CameraShake off. Acceptance source: [spec](../specs/raid-landing-cinematic.md#playtest-acceptance).

## Shorter raid cutscene (2026-11-21)

- **Report:** the "Fight Off the Aliens!" part and the aliens' arrival took too long.
- `RAIDS.WARNING_SECONDS` 8.25 → 4.5 and `LANDING_SHOT.IMPACT_HOLD_SECONDS` 1.6 → 1. With the
  other fades unchanged the camera reveals at 1.45 s, the landing starts at 1.72 s (was 4.87 s,
  after about 3.4 s on empty ground), impact at 2.9 s and gameplay at 4.85 s (was 8.6 s).
- The banner hold `HUDConfig.BANNER.RAID_MAX_SECONDS` 4 → 3; in the cutscene the final fade hides it
  first, about 2.45 s after it shows, and 3 keeps the typed subtitle readable without a cutscene.
- First contact (the "Fight Off the Aliens!" raid): its hostile floor was warning + 8.25 + 2 s,
  which the timeline filled with empty ground before the landing. `RAIDS.DROP_LEAD_SECONDS` 2 → 0.35
  (the cutscene's `PREPARE_LEAD_SECONDS`, checked equal in `FoundationRunRulesTests`), so the floor is
  the cutscene's own 4.85 s (was 10.25 s). The 25 s weapon-to-hostile guarantee holds: the warning
  now starts 20.15 s after the first weapon instead of 14.75 s. A review caught the first-contact
  padding.
- Tests updated: `RaidCutsceneTimelineTests` (104.85 / 102.9 / 1), `RaidCutsceneRuntimeTests`
  (cancel times inside the new cutscene, the re-cue case stops before the next wave's drop at
  107.8), `FoundationRunRulesTests` (4.5, 0.35, 20.15, 124.85, 150.15). That last suite also has an older
  shield-fuel failure at its line 225 that this change doesn't touch (it isn't in the runner's
  default list).
- Not seen in Studio (locked screen; Studio fast mode uses its own timings). Verify the feel in a
  playtest.
