# RunIntro

## Purpose

Plays the 63.9-second cutscene at the start of every run (revision 2, 2026-11-05):
- the camera chases the shuttle toward the Moon;
- inside the cabin the party sits strapped in while the pilot and Control explain the mission;
- the shuttle lands, the crew walks out, and it lifts off and is shot down;
- the screen shakes and blurs, then the fireball falls and hits the ground on the horizon as the radio dies;
- the crew walks away from camp, toward the crash, as the camera pulls back and the game title fades in with the music's crescendo, before the screen fades to black and the game starts.

It runs inside the opening's Blackout phase, and everything on screen is client-local. The crew are copies of the party's own characters, with the local player in the centre. The shuttle, the hit and the trail are real, and since 2026-11-21 the falling ship is the authored wreck (see "The falling wreck" below). Voices were dropped (chat, 2026-11-05), so the dialogue is captions only. The captions are outlined text with a coloured speaker and a typewriter reveal; Skip still uses the plain look. `USE_STAND_IN` used to keep it Studio-only (`shouldPlay` returned `RunService:IsStudio()`). It was turned off on 2026-11-05, after the first publish showed no cutscene in live servers (chat). Live servers now play it whenever the template `Shared.Assets.Cinematics.RunIntro` is in the place. A Studio Play with `StudioFastMode` off takes the same path, and it played through (Playing, then Finished, then the opening). Source: [spec, revision 2](../specs/run-intro-cutscene.md#revision-2-proposed-2026-11-05).

## Code

- [RunIntroSystem](../../src/server/Systems/RunIntroSystem.luau) (priority 101): the `Off`/`Idle → Pending → Playing → Finished` state machine, the landing site, the bounded wait for clients, skip votes and the cinematic flag. It also copies each required crew member's character into `ReplicatedStorage.RunIntroCrew`: before Pending, and again just before Playing for anyone new, dropping leavers. A missing character uses a copy of `StarterPlayer.StarterCharacter` (the old `RescueAstronautTemplate` only if that is missing; [2026-11-08](#pilot-uses-the-player-suit-2026-11-08)), marked `FromTemplate` and swapped for the real character at the second copy if it has loaded by then. The template is also the `Pilot`. Copies are anchored at the root, can't collide, and have scripts, tools, sounds, prompts, GUIs and body movers stripped, plus every constraint except `RigidConstraint` and `AnimationConstraint`, which only hold parts together. A dead or ragdolled character is copied as the template instead. Until 2026-11-05 every `Constraint` was stripped. That included the `RigidConstraint` holding the face cover, so the cutscene copies lost it and showed a bare face with the cap's forehead band. The folder is cleared on finish, on cancel and in `Prepare`.
- [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau): `beginRunOpening` calls `Prepare` before Blackout's only publish, then `Begin`. Its `waitForIntro` follows `IsFinished` in place of a fixed timestamp, so a skip works, and keeps retrying `placeInitialParticipant`.
- [RunIntroController](../../src/client/Controllers/RunIntroController.luau) (priority 97, after RaidCutsceneController, whose `Init` resets the shared fade store): the black backdrop, leases, camera, captions and Skip.
- [RunIntroShuttle](../../src/client/Modules/RunIntroShuttle.luau): a client-local clone of `Shared.Assets.Cinematics.RunIntro.Shuttle_Selene12`. During the chase it also turns on the generated `ShuttleChaseTrail` exhaust emitters, copied onto the `ThrusterMain*` attachments. It moves the hull, swings the ramp about its hinge, breaks the left pod away at the hit and runs the ship's lights and thruster jets. Without the template, the intro plays with no ship and logs a warning. Brief: [shuttle-selene-12](../assets/shuttle-selene-12.md). Installer: [tools/model-install](../../tools/model-install/README.md#selene-12-shuttle).
- [RunIntroEffects](../../src/client/Modules/RunIntroEffects.luau): plays `ShuttleGroundDust`, `SkyStreakHit` and `ShuttleFireTrail` through [VFXEmit](VFXEmit.md) and moves the trail with the falling ship. It also plays `ShuttleGroundImpact`, a template generated in the repo ([effects_intro.py](../../tools/vfx/effects_intro.py), synced into `Shared.EffectTemplates`), on the near stage at `IMPACT.AT` minus its `ImpactTime`. Its smoke lingers into the walk's glide, where the near stage drifts a little off the real line of sight (verify by eye). Sky effects play on a stage scaled toward `TheHit`'s held camera, so the Atmosphere can't wash them out. The falling wreck and the generated impact use a nearer stage (`SKY_STAGE.NEAR_SCALE`), which draws them in front of the ridges a low camera sees at the horizon. Brief: [run-intro-vfx](../assets/run-intro-vfx.md).
- [RunIntroWrecks](../../src/client/Modules/RunIntroWrecks.luau): hides the `CrashedCargoLander` POIs on this client for the intro, because they're the ship players are about to watch crash. It sets `LocalTransparencyModifier` on their parts, catches parts that stream in late, and restores them in `restoreScene`, under black. Collision and the server's POIs don't change.
- [RunIntroStandIn](../../src/client/Modules/RunIntroStandIn.luau): builds and updates the scene (shuttle, cabin, crew, effects, and the light that follows the crew).
- [RunIntroCabin](../../src/client/Modules/RunIntroCabin.luau): the crew bay and cockpit, `CABIN.OFFSET` above the landing site. It's a client copy of the installed `Cabin_Selene12` template ([brief](../assets/cabin-selene-12.md)), posed on the cabin frame and lit at its markers from `CABIN.MODEL_LIGHTS`. Without the template it builds the timing-pass stand-in from parts and warns. It's parented only during the cabin shots, because the chase flies toward its Moon backdrop.
- [RunIntroCrew](../../src/client/Modules/RunIntroCrew.luau): copies the server's crew models, checks each one (a Model with a Humanoid and a root, at most `CREW.MAX_PARTS` parts), puts the local player in slot 1 and the others in the server's `Order` (`RunIntroShotRules.CompareCrew`, which sorts a NaN or non-number order last), then sits, walks or idles them by moving the anchored root. A slot change moves a seated actor again. New copies are picked up `CREW.REFRESH_DELAY_SECONDS` after they arrive, so their parts have replicated. The pilot sits in the cockpit until the cabin shots end.
- [RunIntroTimeline](../../src/shared/Modules/RunIntroTimeline.luau): plans, skip plans and phases. [RunIntroShotRules](../../src/shared/Modules/RunIntroShotRules.luau): camera, shuttle, ramp and crew poses as pure functions of elapsed time, plus site scoring. [RunIntroRequestRules](../../src/shared/Modules/RunIntroRequestRules.luau): packet validation.
- [RunIntroCaption](../../src/shared/Modules/RunIntroCaption.luau): splits "SPEAKER: line", builds rich text with an escaped line and a coloured speaker, and works out how many characters are typed at a given scene time. Characters are counted by code point, which equals graphemes for the script's text. `updateCaption` passes the overlay the count visible when a caption appears and the seconds left to type, so a late client sees as much as everyone else; reduced motion shows it all.
- [RunIntroStore](../../src/shared/UI/Foundation/RunIntroStore.luau) and [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau): caption and Skip UI. The caption has no box: bold white text with a black `UIStroke`, and its `MaxVisibleGraphemes` is tweened for the typewriter. It's mounted by [FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau) in its own preserved ScreenGui above the fade. The lobby mounts it too, where it stays inert.
- Tests: [timeline](../../src/server/Tests/RunIntroTimelineTests.luau), [shot rules](../../src/server/Tests/RunIntroShotRulesTests.luau) and [requests](../../src/server/Tests/RunIntroRequestTests.luau), in the default [rules run](../../tools/expedition-integration/run-rules-tests.mjs). The shot tests check that no spawn slot appears in any shot, at aspect ratios from 4:3 to 21:9, at every landing distance and bearing.

## Order at the start of a run

The order matters, because the loader, the fade and the lease all conflict:

1. `Init` makes a plain black `RunIntroBackdrop` one order below the loader, then returns. It can't wait for anything, because `LifecycleReady` needs every `Init` to return.
2. On `Off`, `Finished` or a phase past Blackout, the backdrop goes and nothing else happens.
3. On `Pending`, the scene builds, then the shuttle's meshes, the music and streaming start loading behind the loader, bounded by `PRELOAD_TIMEOUT_SECONDS`.
4. The client sends Ready as soon as that's done, **while the loader is still up** (since 2026-11-05). The server starts on all Ready, or after `READY_TIMEOUT_SECONDS`, with the first frame `START_LEAD_SECONDS` (1.6 s) later.
5. The loader holds until the intro is Playing (or Off, Finished, or past Blackout), at most `HUD.LOADING_SCREEN.INTRO_HOLD_SECONDS` (8 s). Its exit takes about 1.45 s, which the lead covers, so the scene starts as the loader leaves.
6. Once the loader has gone: fade overlay on, two frames for its React effects, backdrop off, then the camera and visibility leases, and the render step. The lease can't come earlier: it would disable the loader and snapshot the CoreGui state the loader has suppressed.

Before 2026-11-05, Ready waited for the loader to go, so the scene started seconds after it ("the cutscene starts a few seconds after you load in", human, chat). Studio on the live path measured a 4.3 s gap before the change. After it, the loader left 1.57 s after the server published the plan, and the first frame came 0.02 s after the loader was gone. Ready goes from a side task, so the overlay and leases still follow the loader within two frames even on a slow client.

While Skip shows, the intro frees the mouse. `CameraModeController` then shows the system cursor, even though the helmet HUD (hidden during cinematics) has registered its custom cursor ("they can't see their cursor during the cutscene", human, chat, 2026-11-05). See [CameraMode](CameraMode.md).

## The last shot

In `TheWalk` the crew walk away from camp (`CREW.WALK_OUT_DIRECTION`, toward the crash), so the camp's red emergency light stays behind the camera. The human found walking toward it made no sense (chat, 2026-11-05). The shot starts close behind slot 1, the local player. The pull-back rises over the camp, so the shot is still marked `showsCamp`, and the client hides every real character with `LocalTransparencyModifier`, refreshing once a second for parts that arrive late. They show again under black. The camera follows the crew until `moveStartsAt`, then pulls back and up. The title is laid out at a fixed size in [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau) and enlarged with a `UIScale`, because Roblox caps `TextSize` at 100. It stays up through the fade to black, then fades out. Skip goes away when the title starts. A skip before then cuts the title and music short.

The music plays from `RUN_INTRO.MUSIC.STARTS_AT` in a `RunIntroMusic` folder, which [AudioMixer](../../src/shared/Modules/AudioMixer.luau) routes to the Music volume. `HUDConfig.RUN_INTRO.TITLE` sets the fade, and full visibility should sit on the chosen take's peak.

## Camera spaces, shake and blur

Each shot's poses are in its `space`: the landing frame (default), the shuttle's frame (`Ship`, for the chase), or the cabin frame (`Cabin`). `TheFall` keeps `TheHit`'s position and only turns to track the ship (`tracksShuttle`), so the sky stage keeps its line of sight. It opens on the hit's framing and eases onto the ship over `trackBlendSeconds` (`GetTrackingTarget`), so the cut doesn't jump. `TheWalk` doesn't cut in at all: for its first `blendInSeconds` the camera moves from where `TheFall` ended to the walk's own pose (`GetBlendInAlpha`, `CFrame:Lerp`, field of view too). Both shots look toward the crash and the crew stand in front of the fall camera, so it reads as one move up onto the local player's shoulder. The human found the cut abrupt (chat, 2026-11-05). Reduced motion keeps the hard cut. A test checks that this camera shows no spawn slot whichever way the ship falls. `RunIntroShotRules.GetShake` returns a camera offset sampled from scene time, the same on every client: a light rumble in the chase, and a decaying shake for 3 s after the hit. It's off under reduced motion or with the `CameraShake` setting off. `GetBlurSize` drives a `BlurEffect` in Lighting, `RunIntroBlur`, which rises after the hit and eases back, at half strength under reduced motion. The blur is destroyed in `restoreScene`.

## Sound effects

Captions tick as they type (chat, 2026-11-06): while RunIntroOverlay's typewriter tween raises `MaxVisibleGraphemes`, each new letter plays the SoundCues cue `HUD.RUN_INTRO.CAPTION_TYPE_CUE` (`ui_type_tick`, the same as the loading tips), thinned by its 0.06 s `minInterval`. A caption shown at once (reduced motion, a late client past the end) doesn't tick, and the connection ends with the tween. Source: [RunIntroOverlay](../../src/shared/UI/Foundation/RunIntroOverlay.luau).

`RUN_INTRO.SOUNDS` lists the clips (asset ID, volume, take length, `LOOPED`) and the cues (clip, start time). A looping clip can be joined at any point before its fade, and is seeked modulo its take length. Revision 2 adds the chase flyby, the cabin hum loop and the distant crash boom. [RunIntroTimeline](../../src/shared/Modules/RunIntroTimeline.luau) `BuildSoundCues` sorts the cues and adds a `RadioSquelch` at each caption's start, so the first one plays over the black at 0.6 s. The client makes one `Sound` per cue in a `RunIntroSounds` folder, which AudioMixer routes to the SFX volume, and preloads them with the shuttle and the music. A clip with no asset ID is left out.

Each start time comes from the decoded take, so its loud moment lands on the picture. In revision 2's timing:
- the descent's tail dies away as the lift jets cut at touchdown, 26.1 s, and the touchdown thud lands on 26.1 s;
- the ramp's latch clunks as it opens at 28.6 s and as it closes at 35.5 s;
- liftoff ignites at 36.4 s and fades out before its take ends;
- the sky explosion plays on the hit at 43.2 s, cutting the pilot off;
- the radio cut plays as the ship hits the ground at 51.0 s.

The radio cut also fills `GameConfig.AUDIO.ONBOARDING_V2.RADIO_INTERFERENCE` for first contact. The camp power-down was removed with the camp ending, and its upload is unused. The tests check these times against the shuttle and sky-stage config. Source: the human's picks (chat, 2026-11-05) and the envelopes in [sound-effects](../assets/sound-effects.md).

A late client skips a one-shot it missed by more than `LATEST_START_SECONDS`, and joins the descent and liftoff part-way (`SEEKS`), re-seeking once the take loads, like the music. A skip or cancel fades every intro sound out over `SKIP_FADE_SECONDS` and starts no more. They're destroyed with the session. Played in Studio on 2026-11-05: every cue fired within 0.05 s, and a skip faded liftoff out ([results](../specs/run-intro-cutscene.md#sound-wiring-results-2026-11-05)). The volumes are first guesses from the decoded levels, and the human hasn't judged them by ear yet (verify).

## Remotes and data

One packet, `RunIntroRequest` (`uint8`), with `RunIntroAction` `Ready = 1` and `Skip = 2`. A client affects only its own vote, and withholding Ready costs at most 6 s. `RunIntroRequestRules` validates the sender, action, state, skip window, repeats and rate. Server state is on Workspace, payload before revision, under `RUN_INTRO.ATTRIBUTES`. `Finished` keeps the last timestamps published, so a stalled client can still find the real end. Nothing is saved.

Skip needs everyone connected, excluding `RejoiningRun`. It opens 1.5 s after the start and closes when the final fade begins.

## Config

[RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau), exposed as `GameConfig.RUN_INTRO`: timings, `SHOTS`, `SHAKE`, `BLUR`, `CABIN`, `SHUTTLE` (including `CHASE`), `SKY_STAGE` (including `WRECK`, the `FIREBALL` fallback and `IMPACT`), `SOUNDS`, `CREW`, `PILOT` and `LANDING`. Caption copy and Skip layout are in `HUDConfig.RUN_INTRO`. Poses use the landing frame: the origin is the hull centre on the ground, -Z is the nose (away from camp) and +Z is toward camp.

## Studio

`StudioFastMode` alone turns the intro off, so `SkipOpening` is unaffected. `StudioPlayRunIntro` forces it on at full speed, and `SkipIntro` then calls the same path as an all-crew skip. See [StudioDebugHook](StudioDebugHook.md).

## Known issues

- The crew copies have only been seen solo. A party of 2 to 6, large or layered avatars, and a crew member whose character hadn't loaded are unchecked (verify).
- The chase has no sense of speed yet: the stars don't move, and the trails come in build step 4.
- Only the solo path has been played. Two-client skip, late joins, a rejoin and a run ending mid-intro are covered by rules and code review only (verify).
- Phone, tablet and portrait-free narrow screens are unchecked on a device (verify). Only the fixed Studio seed 104729 has been played; the spec asks for five (verify).
- The effects come from Studio-owned templates, so a place without them plays the scene with no effects and logs a warning.
- `RunIntroWrecks` hides the wreck hulls only. Rescue astronauts beside a wreck stay visible, which is harmless on seed 104729, where they're over 200 studs from the landing site. Other seeds are unchecked (verify).
- The Moon's global light is zero, so the ship carries its own lights, set in `RUN_INTRO.SHUTTLE`: a wash, a thruster light while it's in the air, cabin lights while the ramp is open, and the beacon. They were tuned on one seed in Studio; other landing sites and phones are unchecked (verify).
- The deadline in `prepare` starts before the wait for the loader. If the loader stays up for `PRELOAD_TIMEOUT_SECONDS` or longer, the client sends Ready without waiting for the rest of the preload, so the ship could still be loading when the intro starts (code review, unobserved).
- Started, skipped and finished are not logged to analytics yet (spec risk).

## Pilot uses the player suit (2026-11-08)

Asked in chat: "in the cutscene the pilot is just a blocked rig instead of an
astronaut."

- **Cause:** `findFallbackTemplate` in
  [RunIntroSystem](../../src/server/Systems/RunIntroSystem.luau) copied
  `ServerStorage.Assets.RescueAstronautTemplate`. That's the old blocky placeholder from
  `AstronautFactory`, with a glass-ball visor.
- **Fix:** `copyFallbackTemplate` copies `StarterPlayer.StarterCharacter` first, the
  suit players wear, as `AstronautFactory.EnsureTemplate` already does for rescued
  astronauts. The old template is tried only if the suit is missing or its copy is
  rejected.
  - The pilot's amber tint goes on `Head.Helmet.Visor` (`GameConfig.VISOR` names), and
    falls back to `PILOT.VISOR_PART`.
  - Crew stand-ins for a missing character use the same suit.
- **Checks:** the intro rule tests pass and luau-lsp is clean.
- **Studio playtest (2026-11-08):** during `Playing`, `RunIntroCrew.Pilot` had the suit
  (80 parts, `Head.Helmet`), its visor was amber (255, 140, 40) and the old `HelmetVisor`
  ball was gone. **(verify)** It looks right in the Cockpit shot.

## The falling wreck (2026-11-21)

The orange Neon ball that fell on the near stage is replaced by the Selene 12's torn rear half,
`Shared.Assets.Cinematics.RunIntro.ShuttleWreck_Selene12` ([brief](../assets/intro-shuttle-wreck.md)),
made by the human and installed by the asset session. Sources:
[RunIntroEffects](../../src/client/Modules/RunIntroEffects.luau), [RunIntroConfig](../../src/shared/Config/RunIntroConfig.luau)
(`SKY_STAGE.WRECK`).
- `Effects.New` clones the template (scaled by `WRECK.SCALE`, 1 for its 5 studs), sets its parts
  anchored, non-colliding, non-queryable and shadowless, and puts a PointLight (`WRECK.LIGHT_*`) under
  the `EngineLeft` attachment: the camera sees it nearly end-on from the engines.
- It stays out of the world until the fall. `Effects.GetTemplates` returns it so its mesh preloads
  (as the cabin's folder is).
- From `HIT_AT` to `IMPACT.AT`, `Update` places it at the near-stage point turned by the ship's own
  rotation, then parents it; after the fall it's unparented, and `Stop` destroys it (a `stopped` flag
  makes any later `Update` do nothing).
- It's placed by its hull's own frame (`fallingPivotOffset`), whatever the template's pivot. The
  first install's pivot carried a 90° import turn; the asset session reset it to the hull's frame
  and added an installer check (2026-11-21).
- Without the template (or its PrimaryPart) it warns and drops the old ball (`FIREBALL`). The template
  lives in the place, not in Rojo, so the published place needs it too, or every client warns and
  sees the ball.
- **Checked** on a Play client by building the effects and stepping them through the fall: the hull's
  rotation matched the ship's exactly, its length ran fore and aft with the torn end 1.9 studs ahead
  and the engines behind, the light under `EngineLeft`, no shadow, hidden before and after the fall;
  an `Update` after `Stop` did nothing. A fresh subagent reviewed it (no bugs; its three nits fixed).
- **Not checked:** the whole intro on screen (locked screen), so how the wreck reads at the camera's
  distance, and whether 5 studs is the right size.

## Infinite runs drop the relief ship line (2026-11-21)

- **Report:** infinite mode has no relief ship, so the intro's "Relief ship reaches you in 100
  days" didn't make sense.
- `HUDConfig.RUN_INTRO.INFINITE_CAPTION_TEXT` replaces caption 4 in infinite runs with "PILOT: No relief
  is coming. Hold out as long as you can. Going in." (same window and squelch).
  `RunIntroController.updateCaption` picks it when `Workspace.RunMode` is `Infinite`, which
  `RunSessionSystem` sets while the run is still Waiting.
- `RunIntroCaptionTests` checks each replacement types inside its window, reads at no more than 23
  characters a second, keeps its speaker and has no "100".
- Checked in Studio: an infinite run (`StudioRunMode=Infinite`, `StudioPlayRunIntro=true`) showed
  the new line after the first three.
- The other day-100 texts in infinite runs were fixed the same day (below,
  "Infinite runs: the other day-100 texts").

## Infinite runs: the other day-100 texts (2026-11-21)

- **Asked** (human, chat): "Yes, fix both" (the leftover day-100 texts and a bad asset ID).
- **Loading tip:** `HUD.LOADING_SCREEN.INFINITE_TIPS[6]` = "Survive as Long as You Can!" in place
  of "Survive 100 Days!". `LoadingView.tipAt` reads `RUN_MODE_ATTRIBUTE` each time a tip shows,
  since the loader can start before `RunMode` replicates; the lobby has no `RunMode`, so it keeps
  the normal tips. Widths are measured for both lists.
- **Guide:** `HUDConfig.GUIDE.INFINITE_SECTIONS[7]` = "7/ KEEP GOING: Infinite Mode has no last
  day. After day 100 the aliens keep getting stronger." `HUDPanels` picks it when the guide binds
  and refreshes the row if `RunMode` changes later.
- **Goal line:** `NOTIFICATIONS.COPY.GOAL_DAY_INFINITE` = "Survive Past Day %d".
  `HUDNotificationSources.Objective` takes an `infinite` flag (the module stays engine-free; its
  test allows only ReplicatedStorage), which `AdaptiveGuidance` reads from `RunMode` just before
  the call (outside the region the foundation test copies).
- **Checks:** `RunModeRulesTests` (the loader's and guide's mode names match `RUN`, every override
  replaces a real tip or section, the tip has no "100"); the notification source test ("Survive
  Past Day 100" in an infinite run); the HUD panels, foundation, guidance and loading runners; all
  60 rules suites. A quick review (Sonnet): fine; its one note is that the goal line reads
  `RunMode` on render without listening for it, so a goal shown before the mode replicates would
  keep the normal wording until the next render (goals start long after join, so not changed).
  Studio: an infinite run (`StudioRunMode=Infinite`) showed guide section 7 as "7/ KEEP GOING".
  The loading tip in a live join is (verify): the loader finished before it could be read.

## Five captions (2026-11-21)

- **Asked** (human, chat, 2026-11-21): "just looking through the first 5 minutes, there is way too much text on the players screen".
- `HUDConfig.RUN_INTRO.CAPTIONS` 8 → 5: cut Control's opening signal report, "Selene 12, you're clear
  to land." and "Good luck down there."; the pilot's first line now stands alone: "Crew, something's
  down there, and it isn't human. That's why you're here." The infinite
  run's relief-ship swap moved from index 4 to 3. Each caption keeps its window, so the music and the
  title are untouched; a radio squelch still plays per caption (`Timeline.BuildSoundCues`).
- RunIntroTimelineTests now finds the pilot's cut-off line and Control's last call from the end of the
  list, not by position.
