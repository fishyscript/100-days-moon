# Loading screen (game place)

## Purpose

Covers the game place's arrival until the run is ready. It is the **Brush
Title** screen, concept A of three Figma references, which the human chose on
2026-10-19 (Figma file `8qCmbehUiwvtTiMoKdqDqU`, page 3:34). It replaced the
old "Mission Control" typed-line screen, which the human called "AI and
awful" and said didn't fit the HUD style (chat, 2026-10-19).

## Code

- [init.client.luau](../../src/loading/init.client.luau) is the bootstrap
  (ReplicatedFirst) and is unchanged. It mounts the screen, blocks input,
  polls readiness and runs the failsafe.
- [LoadingScreen.luau](../../src/loading/LoadingScreen.luau) is a thin React
  wrapper that keeps the bootstrap contract:
  - in: `ready` and `forceDismiss`
  - out: `onMounted` and `onFinished`

  Its `Modal` button still blocks input.
- [LoadingView.luau](../../src/loading/LoadingView.luau) builds and animates
  the screen imperatively, with engine tweens only (no frame hooks):
  - **Sky:** a dark sky, a ground band, and seeded stars. Every 4th star
    twinkles on a repeating tween.
  - **Title:** two brush lines draw out from their centers, then
    "100 DAYS" / "ON THE MOON" rise and fade in, staggered. After that intro,
    the lines shrink into shooting stars: top travels left to right, bottom
    right to left, with a downward drift, a gradient tail and entry/exit fades.
    Travel takes 0.9 s with a 2.7 s pause; the bottom starts half a cycle later.
    Reduced motion keeps the static lines. Resizing scales the streaks while
    preserving the other elements' positions. Exit and destruction cancel the
    star threads and tweens before the existing exit fade/cleanup
    ([LoadingView](../../src/loading/LoadingView.luau),
    [LoadingTimeline](../../src/loading/LoadingTimeline.luau),
    [GameConfig](../../src/shared/Config/GameConfig.luau)).
  - **Tip:** looks like a HUD notification, with Heavy text and a green dot
    but no backing. The squiggle backing looked like a smudge on the dark sky.
    Each tip types at 40 cps, then the dot bounces in (Bounce Out). The tip
    holds, fades, and the next one starts.
  - **Progress:** a brush-line track with a clipped fill and the status
    "N%", then "Ready!  100%". The "Landing the Shuttle…" label was dropped on
    2026-11-05, because the run intro now shows the landing (chat;
    [spec](../specs/run-intro-cutscene.md#loading-screen)).
  - **Exit:** the details fade out, then the whole screen fades. Under
    reduced motion every step is instant.
- [LoadingTimeline.luau](../../src/loading/LoadingTimeline.luau) holds the
  pure rules:
  - layout scale (designed at 1920×1080, 0.5–1.4x, narrowed so the title fits
    portrait)
  - text size floor
  - seeded stars
  - tip order
  - minimum-sequence timing (shortened once ready)
  - percent and status text
  - hair-space letter tracking

## Handoff to the run intro (2026-11-05)

The loader doesn't wait for its tips. It leaves once the client is loaded, the run is Active and the character exists. On a fresh server that is mostly map generation: "Playable took 16.7 s" in Studio, about one cycle of the six tips (around 18 s). That's why it looks as if it waits for every tip.

Since 2026-11-05 it also holds while the run intro is still getting ready, so the cutscene starts as the screen leaves instead of seconds later (human, chat).
- `LoadingTimeline.IsIntroPending` is the rule: a living run participant, not rejoining, in the opening's Blackout, with the intro Idle, Pending or unpublished.
- `INTRO_HOLD_SECONDS` (8 s) caps the hold. It extends `recoveryDeadline`, so neither the readiness timeout nor the 45 s failsafe cuts it short.
- The intro's `START_LEAD_SECONDS` covers this screen's exit; `RunIntroTimelineTests` keeps the two in step. See [RunIntro](RunIntro.md#order-at-the-start-of-a-run).

## Remotes and data

None. Client only; it saves nothing.

## Config

`GameConfig.HUD.LOADING_SCREEN` in
[GameConfig](../../src/shared/Config/GameConfig.luau):

- Bootstrap keys, unchanged: GUI names, the lifecycle attribute, display
  order, input block, readiness timeout and poll.
- Layout: reference viewport, scale limits, fit width.
- `STARS`.
- Title copy, sizes and line art.
- `SHOOTING_STARS`: streak width ratio, horizontal span, downward drift,
  pause, bottom cycle offset and gradient tail. `MOTION.SHOOTING_STAR_*`
  supplies travel, shrink and fade durations/easing
  ([GameConfig](../../src/shared/Config/GameConfig.luau)).
- Tip sizes, dot art, `TIPS` and their timing.
- Progress art and status copy.
- Sequence timing.
- `MOTION`: the duration and easing for every animation.

## Tests

[run-loading-screen-tests.mjs](../../tools/onboarding/run-loading-screen-tests.mjs)
runs the timeline rules in Luau (layout scales for desktop, phone landscape
and portrait, and 4K; stars; shooting-star direction, scaled size/drift,
viewport bounds and cycle offsets; tips; timing; status). It also checks the
source:

- the wrapper keeps all four bootstrap props, and the bootstrap passes them
- input stays blocked
- motion uses no frame hooks
- the tip dot uses Bounce
- the old look's markers are gone

It also runs the bootstrap's real CoreGui suppress and restore against a
`StarterGui` double. Dismissing the loader keeps `Backpack` and `Health` off,
because [HotbarController](../../src/client/Controllers/HotbarController.luau)
and [HUDVitals](../../src/client/UI/HUD/HUDVitals.luau) replace them. Everything
else returns to its first-frame state. Source:
`GAME_OWNED_CORE_GUI_TYPES` in the [bootstrap](../../src/loading/init.client.luau).

The old `run-loading-typing-tests.mjs` tested the retired typed-line effect
and was removed.

## Known issues

- Studio check (Claude, 2026-10-19):
  - Desktop 1202×641: the lines drew, the title rose, the tip typed, the
    status counted up, and the screen handed off to the game.
  - iPhone 17 Pro landscape (749×381): the title, tip and progress fit.

  The console was clean for the loading modules.
- The old screen played `AUDIO.GENERAL.TYPE_SOUND_NAME` ("typeSound") as
  each line typed. The human asked for a typing sound on the tips again (chat,
  2026-11-06): each typed letter now calls `LoadingView.Mount`'s `onTipTyped`,
  which plays the SoundCues cue `HUD.LOADING_SCREEN.TIP_TYPE_CUE`
  (`ui_type_tick`); the cue's `minInterval` (0.06 s) thins 40 letters a second
  to about one tick in three. SoundCues reads its config without waiting, and a
  module that failed to load stays failed for the session (the HUD needs it too),
  so LoadingScreen requires it from a side task only once `Modules.SoundCues` and
  `Config.SoundCueConfig` have both replicated (`TIP_TYPE_SOUND_WAIT_SECONDS`);
  until then the tips type silently. AudioMixer starts after the loader, so ticks
  during loading play before the player's Sound Effects volume applies.
  Reduced motion shows the tip at once, with no ticks. The cue uses the old
  `typeSound` asset until the human picks a take of `ui_type_tick`. Sources:
  [LoadingScreen](../../src/loading/LoadingScreen.luau),
  [LoadingView](../../src/loading/LoadingView.luau),
  [SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau).
- (verify) Tablet sizes and a slow real-device load. Studio loads quickly,
  so the tip rotation past the first two tips hasn't been seen in play.
- (verify) Shooting-star appearance, resize during travel and exit hand-off
  in Studio on phone, tablet and desktop; offline rules and source contracts
  are covered by the runner cited above.
