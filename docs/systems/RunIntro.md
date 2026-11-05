# RunIntro

## Purpose

Plays the 33.4-second cutscene at the start of every run: the shuttle lands, the crew walks out, and the shuttle lifts off and is shot down. The crew then walks slowly toward the camp as the camera pulls out and the game title fades in with the music's crescendo, before the screen fades to black and the game starts. It runs inside the opening's Blackout phase, and everything on screen is client-local. As of 2026-11-01 the shuttle and all the effects are real. Parts still stand in for the crew and camp lights, and the captions and Skip use a plain look. Since 2026-11-05 eight sound effects play with the picture as well as the music (see below). `USE_STAND_IN` keeps it in Studio only. Source: [approved spec](../specs/run-intro-cutscene.md).

## Code

- [RunIntroSystem](../../src/server/Systems/RunIntroSystem.luau) (priority 101): the `Off`/`Idle → Pending → Playing → Finished` state machine, the landing site, the bounded wait for clients, skip votes and the cinematic flag.
- [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau): `beginRunOpening` calls `Prepare` before Blackout's only publish, then `Begin`. Its `waitForIntro` follows `IsFinished` in place of a fixed timestamp, so a skip works, and keeps retrying `placeInitialParticipant`.
- [RunIntroController](../../src/client/Controllers/RunIntroController.luau) (priority 97, after RaidCutsceneController, whose `Init` resets the shared fade store): the black backdrop, leases, camera, captions and Skip.
- [RunIntroShuttle](../../src/client/Modules/RunIntroShuttle.luau): a client-local clone of `Shared.Assets.Cinematics.RunIntro.Shuttle_Selene12`. It moves the hull, swings the ramp about its hinge, breaks the left pod away at the hit and runs the ship's lights and thruster jets. Without the template, the intro plays with no ship and logs a warning. Brief: [shuttle-selene-12](../assets/shuttle-selene-12.md). Installer: [tools/model-install](../../tools/model-install/README.md#selene-12-shuttle).
- [RunIntroEffects](../../src/client/Modules/RunIntroEffects.luau): plays `ShuttleGroundDust`, `SkyStreakHit` and `ShuttleFireTrail` through [VFXEmit](VFXEmit.md) and moves the trail with the falling ship. Sky effects play on a stage scaled toward shot 5's held camera, so the Atmosphere can't wash them out. Brief: [run-intro-vfx](../assets/run-intro-vfx.md).
- [RunIntroWrecks](../../src/client/Modules/RunIntroWrecks.luau): hides the `CrashedCargoLander` POIs on this client for the intro, because they're the ship players are about to watch crash. It sets `LocalTransparencyModifier` on their parts, catches parts that stream in late, and restores them in `restoreScene`, under black. Collision and the server's POIs don't change.
- [RunIntroStandIn](../../src/client/Modules/RunIntroStandIn.luau): the Part crew and camp lights. It goes when the crew is real.
- [RunIntroTimeline](../../src/shared/Modules/RunIntroTimeline.luau): plans, skip plans and phases. [RunIntroShotRules](../../src/shared/Modules/RunIntroShotRules.luau): camera, shuttle, ramp and crew poses as pure functions of elapsed time, plus site scoring. [RunIntroRequestRules](../../src/shared/Modules/RunIntroRequestRules.luau): packet validation.
- [RunIntroStore](../../src/shared/UI/Foundation/RunIntroStore.luau) and [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau): caption and Skip UI, mounted by [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) in its own preserved ScreenGui above the fade. The lobby mounts it too, where it stays inert.
- Tests: [timeline](../../src/server/Tests/RunIntroTimelineTests.luau), [shot rules](../../src/server/Tests/RunIntroShotRulesTests.luau) and [requests](../../src/server/Tests/RunIntroRequestTests.luau), in the default [rules run](../../tools/expedition-integration/run-rules-tests.mjs). The shot tests check that no spawn slot appears in any shot, at aspect ratios from 4:3 to 21:9, at every landing distance and bearing.

## Order at the start of a run

The order matters, because the loader, the fade and the lease all conflict:

1. `Init` makes a plain black `RunIntroBackdrop` one order below the loader, then returns. It can't wait for anything, because `LifecycleReady` needs every `Init` to return.
2. On `Off`, `Finished` or a phase past Blackout, the backdrop goes and nothing else happens.
3. On `Pending`, the scene builds, then the shuttle's meshes, the music and streaming start loading behind the loader, bounded by `PRELOAD_TIMEOUT_SECONDS`.
4. Once the loader has gone: fade overlay on, two frames for its React effects, backdrop off, then the camera and visibility leases. The lease can't come earlier: it would disable the loader and snapshot the CoreGui state the loader has suppressed.
5. The client sends Ready. The server starts on all Ready, or after `READY_TIMEOUT_SECONDS`.

## The last shot

`TheWalk` is the only shot that faces camp, so it's marked `showsCamp`. For that shot the client hides every real character with `LocalTransparencyModifier`, refreshing once a second for parts that arrive late, and shows them again under black. The camera follows the crew until `moveStartsAt`, then pulls back and up. The title is laid out at a fixed size in [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau) and enlarged with a `UIScale`, because Roblox caps `TextSize` at 100. It stays up through the fade to black, then fades out. Skip goes away when the title starts. A skip before then cuts the title and music short.

The music plays from `RUN_INTRO.MUSIC.STARTS_AT` in a `RunIntroMusic` folder, which [AudioMixer](../../src/shared/Modules/AudioMixer.luau) routes to the Music volume. `HUDConfig.RUN_INTRO.TITLE` sets the fade, and full visibility should sit on the chosen take's peak.

## Sound effects

`RUN_INTRO.SOUNDS` lists the clips (asset ID, volume, take length) and the cues (clip, start time). [RunIntroTimeline](../../src/shared/Modules/RunIntroTimeline.luau) `BuildSoundCues` sorts the cues and adds a `RadioSquelch` at each caption's start, so the first one plays over the black at 0.6 s. The client makes one `Sound` per cue in a `RunIntroSounds` folder, which AudioMixer routes to the SFX volume, and preloads them with the shuttle and the music. A clip with no asset ID is left out.

Each start time comes from the decoded take, so its loud moment lands on the picture: the descent's tail dies away as the lift jets cut at 6.4 s, the touchdown thud lands on 6.4 s, the ramp's latch clunks at 8.5 s, and liftoff ignites at 13.6 s and fades out by the hit at 19.2 s, where the sky explosion and the radio cut play. The radio cut also fills `GameConfig.AUDIO.ONBOARDING_V2.RADIO_INTERFERENCE` for first contact. The camp power-down starts with the lights' flicker at 23.0 s. The tests check these against the shuttle and sky-stage config. Source: the human's picks (chat, 2026-11-05) and the envelopes in [sound-effects](../assets/sound-effects.md).

A late client skips a one-shot it missed by more than `LATEST_START_SECONDS`, and joins the descent and liftoff part-way (`SEEKS`), re-seeking once the take loads, like the music. A skip or cancel fades every intro sound out over `SKIP_FADE_SECONDS` and starts no more. They're destroyed with the session. Played in Studio on 2026-11-05: every cue fired within 0.05 s, and a skip faded liftoff out ([results](../specs/run-intro-cutscene.md#sound-wiring-results-2026-11-05)). The volumes are first guesses from the decoded levels, and the human hasn't judged them by ear yet (verify).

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
- The effects come from Studio-owned templates, so a place without them plays the scene with no effects and logs a warning.
- `RunIntroWrecks` hides the wreck hulls only. Rescue astronauts beside a wreck stay visible, which is harmless on seed 104729, where they're over 200 studs from the landing site. Other seeds are unchecked (verify).
- The Moon's global light is zero, so the ship carries its own lights, set in `RUN_INTRO.SHUTTLE`: a wash, a thruster light while it's in the air, cabin lights while the ramp is open, and the beacon. They were tuned on one seed in Studio; other landing sites and phones are unchecked (verify).
- The deadline in `prepare` starts before the wait for the loader. If the loader stays up for `PRELOAD_TIMEOUT_SECONDS` or longer, the client sends Ready without waiting for the rest of the preload, so the ship could still be loading when the intro starts (code review, unobserved).
- Started, skipped and finished are not logged to analytics yet (spec risk).
