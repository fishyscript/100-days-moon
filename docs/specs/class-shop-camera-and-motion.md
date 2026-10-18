# Lobby class shop: front camera and satisfying motion

Status: **approved and implemented** (2026-10-17); phone and tablet screenshots pending. Requested by the human:
the camera should zoom in on the astronaut NPC from the front, and the
shop's tweens should feel more satisfying.

## Today (2026-10-17 lobby playtest)

- The camera frames ClassNPC from its side, small, from across the room.
  Its direction comes from the authored `GameMap.Cams.ClassesCam` marker,
  which sits about 99° off the NPC's facing
  ([ClassMenuController.luau](../../src/lobby/client/Controllers/ClassMenuController.luau)
  `Open`, `cameraFraming`).
- Straight in front of the NPC, 3.4 studs away, is an invisible collision
  wall (Transparency 1). It's clear beyond that, and a front view through
  it works: the NPC stands behind a counter, so the shot reads as an
  upper-body hero shot.
- Motion ([ClassMenuReveal.luau](../../src/lobby/client/UI/ClassMenuReveal.luau),
  `ClassMenuConfig.UI`): every panel group slides a few percent in from
  an edge and fades over 0.35 s with a 0.04 s stagger. Hover and selection
  scale 1.025, press 0.96. Everything uses the same easing, so it feels
  flat.

## Goal

Opening the shop feels like stepping up to a counter: the camera glides
in to face the astronaut, the panels arrive with a little weight and
bounce, and every tap answers immediately. Close is quick and clean.
Layout, art, colors and fonts stay exactly as the artist made them.

## Camera

1. **Direction** = the NPC's facing (HumanoidRootPart LookVector,
   flattened), raised by `CAMERA_ELEVATION_DEGREES` (start at 8) and
   turned by `CAMERA_YAW_DEGREES` (start at 0; a small value gives a 3/4
   angle if wanted later). The ClassesCam marker no longer sets the
   direction. Keep it only as a fallback if the NPC has no root part.
2. **Target**: the upper body. Aim at a point `CAMERA_TARGET_HEIGHT_RATIO`
   (start at 0.62) up the NPC's bounding box, not its center. Keep the
   existing fit into the UI's preview region (`UI.PREVIEW_MIN/MAX`) and
   the existing wheel/pinch zoom limits.
3. **Visibility guard**: raycast from the target toward the camera,
   ignoring the NPC and any part with Transparency ≥ 0.95. If a visible
   part blocks the view, pull the camera in to just in front of it. The
   invisible barrier must never pull the camera in.
4. **Entry**: glide from the player's camera in `CAMERA_ENTER_SECONDS`
   0.8 s with `Quint` `Out` (quick start, soft landing), easing FOV to
   `CAMERA_FIELD_OF_VIEW` in the same tween.
5. **Exit**: 0.45 s, `Quart` `InOut`, back to the exact saved camera.
   Unchanged rule: cursor and controls are restored as today.
6. **Added during the playtest:** the front camera sits behind the player,
   so the local character and its best-day tag are hidden for this client
   only (`LocalTransparencyModifier`, `BillboardGui.Enabled`) while the
   shop is open, and restored on close. The camera fits only
   `CAMERA_FRAME_HEIGHT_FRACTION` (0.66) of the NPC's height around a
   target at 0.68, so the shot is waist-up (the counter hides the legs).

## Panel choreography (open)

Times are from when the camera starts moving. The total stays under
0.75 s, and input is enabled as soon as the class cards are visible, not
when the last tween ends.

| t (s) | Element | Motion |
|---:|---|---|
| 0.20 | `TopInfoH` (class name) | Fade in + drop 12 px, `Back` `Out`, 0.28 s |
| 0.26 | `ClassesF` | Slide in from left 40 px + fade, `Back` `Out`, 0.34 s |
| 0.32 | `PerksF` | Slide in from right 40 px + fade, `Back` `Out`, 0.34 s |
| 0.34+ | Class cards in `ClassesF` | Each fades + slides 16 px from left, 0.05 s stagger, `Quart` `Out`, 0.22 s |
| 0.40 | `BottomButtons` | Rise 24 px + fade, `Back` `Out`, 0.3 s |
| 0.44 | `CurrencyH` | Slide in from right 24 px + fade, `Quart` `Out`, 0.25 s |

Distances are pixel offsets. If ClassUI already scales for screen size
(a UIScale or scale-based sizes), scale the offsets the same way so the
motion looks alike on phone and desktop. `Back` overshoot is
gentle (Roblox default `Back` is fine at these distances).

**Close**: all groups together, 0.18 s, `Quad` `In`, fade + 50 % of their
open distance, then the camera exit starts. No stagger on close.

## Interaction feedback

- **Hover** (mouse only): scale 1.04, 0.12 s `Quad` `Out`; back on leave.
- **Press** (all inputs): scale 0.94 in 0.06 s, then spring back to 1 (or
  the hover scale) in 0.2 s `Back` `Out`. The action fires on release as
  today; the animation never delays it.
- **Select a class**: the selected card settles at scale 1.03; the old
  selection returns to 1. `TopInfoH` text swaps with a 0.08 s fade-out
  then 0.16 s fade-in + 8 px drop. Perks panel content crossfades the
  same way. Stat bars, if present, tween to new values in 0.25 s
  `Quart` `Out`.
- **Buy / equip success**: button pops (scale 1.08 → 1, 0.3 s `Back`
  `Out`) with a short success-color flash; coin balance counts to the new
  value in 0.4 s (existing `Balance`); the card's stock badge flips
  (scale Y 1 → 0 → 1 over 0.24 s, text swaps at the midpoint).
- **Not enough Coins / rejected**: the button shakes horizontally,
  3 cycles in 0.25 s, 6 px amplitude, with a red flash; the feedback
  label fades in the message.
- **Reroll / Lucky**: stock badges flip one after another, 0.06 s
  stagger. Lucky adds a gold pulse on each badge (existing `Pulse`).
- **Odds panel**: pops open from the ODDS button, scale 0.9 → 1 + fade,
  0.2 s `Back` `Out`; closes in 0.12 s `Quad` `In`.

## Reduced motion

`ReducedHudMotion`: camera cuts with a 0.12 s fade instead of gliding; no
slides, scales, overshoots or shakes; content changes use fades of
0.12 s or less. Feedback colors still flash.

## Rules for the build

- Client only. No remotes, no saved data.
- Animate properties only: Position, rotation, transparency, and a
  runtime-added `UIScale` for scale effects. No new frames, strokes,
  gradients or images; don't change sizes, colors, fonts or layout.
- Every value above lives in `ClassMenuConfig` (a `MOTION` or `UI`
  sub-table): durations, delays, distances, scales, easing style and
  direction.
- One active tween per object property; starting a new one cancels the
  old. Close, death, focus loss or teleport mid-animation snaps
  everything back to the artist's baseline (the existing `Restore`).
- No per-frame allocations. Use TweenService; the only per-frame work
  stays the existing camera/zoom render step.

## Server/client split, remotes, data

Client only ([ClassMenuController](../../src/lobby/client/Controllers/ClassMenuController.luau),
[ClassMenuReveal](../../src/lobby/client/UI/ClassMenuReveal.luau),
[ClassMenuView](../../src/lobby/client/UI/ClassMenuView.luau),
[ClassMenuConfig](../../src/shared/Config/ClassMenuConfig.luau)). No
remotes or saved data change.

## Acceptance checks (lobby playtest)

1. Opening the shop frames the astronaut from the front, upper body
   inside the preview area, at phone landscape, tablet and desktop sizes
   (screenshots).
2. The invisible barrier in front of the NPC doesn't pull the camera in.
3. The open sequence plays as in the table; the class list is clickable
   within about 0.45 s of pressing E.
4. Hover, press, select, buy (when the Studio mock profile has Coins), not-enough-Coins,
   reroll, Lucky and odds each show their feedback, and none delays the
   action.
5. Closing mid-open, death, focus loss and the cursor-trap steps from QA
   I12 all restore the camera, cursor and panels cleanly.
6. Reduced HUD motion shows no movement, only short fades.
7. No new console errors or warnings.
