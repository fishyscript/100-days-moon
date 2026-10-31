# RunIntro

## Purpose

Plays the 33.4-second cutscene at the start of every run: the shuttle lands, the crew walks out, and the shuttle lifts off and is shot down. The crew then walks slowly toward the camp as the camera pulls out and the game title fades in with the music's crescendo, before the screen fades to black and the game starts. It runs inside the opening's Blackout phase, and everything on screen is client-local. As of 2026-10-31 this is the **timing pass**: Parts stand in for the art, there are no sound effects or VFX, the music plays but its volume hasn't been judged by ear (verify), and the captions and Skip use a plain look. `USE_STAND_IN` keeps it in Studio only. Source: [approved spec](../specs/run-intro-cutscene.md).

## Code

- [RunIntroSystem](../../src/server/Systems/RunIntroSystem.luau) (priority 101): the `Off`/`Idle → Pending → Playing → Finished` state machine, the landing site, the bounded wait for clients, skip votes and the cinematic flag.
- [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau): `beginRunOpening` calls `Prepare` before Blackout's only publish, then `Begin`. Its `waitForIntro` follows `IsFinished` in place of a fixed timestamp, so a skip works, and keeps retrying `placeInitialParticipant`.
- [RunIntroController](../../src/client/Controllers/RunIntroController.luau) (priority 97, after RaidCutsceneController, whose `Init` resets the shared fade store): the black backdrop, leases, camera, captions and Skip.
- [RunIntroStandIn](../../src/client/Modules/RunIntroStandIn.luau): the Part shuttle, crew, streak, flash and lights. It goes when the real model arrives.
- [RunIntroTimeline](../../src/shared/Modules/RunIntroTimeline.luau): plans, skip plans and phases. [RunIntroShotRules](../../src/shared/Modules/RunIntroShotRules.luau): camera, shuttle, ramp and crew poses as pure functions of elapsed time, plus site scoring. [RunIntroRequestRules](../../src/shared/Modules/RunIntroRequestRules.luau): packet validation.
- [RunIntroStore](../../src/shared/UI/Foundation/RunIntroStore.luau) and [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau): caption and Skip UI, mounted by [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) in its own preserved ScreenGui above the fade. The lobby mounts it too, where it stays inert.
- Tests: [timeline](../../src/server/Tests/RunIntroTimelineTests.luau), [shot rules](../../src/server/Tests/RunIntroShotRulesTests.luau) and [requests](../../src/server/Tests/RunIntroRequestTests.luau), in the default [rules run](../../tools/expedition-integration/run-rules-tests.mjs). The shot tests check that no spawn slot appears in any shot, at aspect ratios from 4:3 to 21:9, at every landing distance and bearing.

## Order at the start of a run

The order matters, because the loader, the fade and the lease all conflict:

1. `Init` makes a plain black `RunIntroBackdrop` one order below the loader, then returns. It can't wait for anything, because `LifecycleReady` needs every `Init` to return.
2. On `Off`, `Finished` or a phase past Blackout, the backdrop goes and nothing else happens.
3. On `Pending`, the scene builds and streaming starts behind the loader, bounded by `PRELOAD_TIMEOUT_SECONDS`.
4. Once the loader has gone: fade overlay on, two frames for its React effects, backdrop off, then the camera and visibility leases. The lease can't come earlier: it would disable the loader and snapshot the CoreGui state the loader has suppressed.
5. The client sends Ready. The server starts on all Ready, or after `READY_TIMEOUT_SECONDS`.

## The last shot

`TheWalk` is the only shot that faces camp, so it's marked `showsCamp`. For that shot the client hides every real character with `LocalTransparencyModifier`, refreshing once a second for parts that arrive late, and shows them again under black. The camera follows the crew until `moveStartsAt`, then pulls back and up. The title is laid out at a fixed size in [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau) and enlarged with a `UIScale`, because Roblox caps `TextSize` at 100. It stays up through the fade to black, then fades out. Skip goes away when the title starts. A skip before then cuts the title and music short.

The music plays from `RUN_INTRO.MUSIC.STARTS_AT` in a `RunIntroMusic` folder, which [AudioMixer](../../src/shared/Modules/AudioMixer.luau) routes to the Music volume. `HUDConfig.RUN_INTRO.TITLE` sets the fade, and full visibility should sit on the chosen take's peak.

## Remotes and data

One packet, `RunIntroRequest` (`uint8`), with `RunIntroAction` `Ready = 1` and `Skip = 2`. A client affects only its own vote, and withholding Ready costs at most 6 s. `RunIntroRequestRules` validates the sender, action, state, skip window, repeats and rate. Server state is on Workspace, payload before revision, under `RUN_INTRO.ATTRIBUTES`. `Finished` keeps the last timestamps published, so a stalled client can still find the real end. Nothing is saved.

Skip needs everyone connected, excluding `RejoiningRun`. It opens 1.5 s after the start and closes when the final fade begins.

## Config

[RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau), exposed as `GameConfig.RUN_INTRO`: timings, `SHOTS`, `SHUTTLE`, `CREW`, `LANDING` and `STAND_IN`. Caption copy and Skip layout are in `HUDConfig.RUN_INTRO`. Poses use the landing frame: the origin is the hull centre on the ground, -Z is the nose (away from camp) and +Z is toward camp.

## Studio

`StudioFastMode` alone turns the intro off, so `SkipOpening` is unaffected. `StudioPlayRunIntro` forces it on at full speed, and `SkipIntro` then calls the same path as an all-crew skip. See [StudioDebugHook](StudioDebugHook.md).

## Known issues

- Only the solo path has been played. Two-client skip, late joins, a rejoin and a run ending mid-intro are covered by rules and code review only (verify).
- Phone, tablet and portrait-free narrow screens are unchecked on a device (verify). Only the fixed Studio seed 104729 has been played; the spec asks for five (verify).
- The Moon's global light is zero, so unlit models are nearly invisible in shots 1-3. The stand-in carries a ship light; the real shuttle needs its own (spec risk).
- Started, skipped and finished are not logged to analytics yet (spec risk).
