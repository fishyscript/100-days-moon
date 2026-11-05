# Raid marker and spectator controls in the tutorial-arrow style

Status: asked for by the human on 2026-11-05: "why does the raid area UI still
use the old one? did we never replace it? replace it in the style of the
tutorial arrow if we never made a new one for it, same with the spectator UI"
(chat, with a screenshot of the boxed `RAID AREA 97m` marker). The human then
picked two options (chat, 2026-11-05):
- raid marker: "Red dot + label";
- spectator: "Bottom center".

## Why they were still old

- **Raid marker.** [RaidGuidanceController](../../src/client/Controllers/RaidGuidanceController.luau)
  builds a dark rounded box with an orange stroke, through `MoonPresentation.Shell`,
  from the Foundation HUD palette that predates the artist HUD. The tutorial
  arrow was restyled on 2026-10-19 (`d8a50ce`, "a heavy white chevron with a
  shadow and the HUD's green dot"). The next day's change left this marker as it
  was: "Later raids keep their 'RAID AREA' marker unchanged" (`ca3e944`).
- **Spectator.** [SpectateController](../../src/client/Controllers/SpectateController.luau)
  drives `GameHUD.SpectateControls`, a frame in the place's old `GameHUD`. It's
  laid out by [VisualSystem](../../src/client/UI/VisualSystem.luau) and styled by
  `MoonRuntime.Spectate` as a boxed "SPECTATING // CREW LINK" panel. The new
  HUD never got a spectator piece.

## The chevron

A new client module, `src/client/UI/GuidanceChevron.luau`, builds the tutorial
chevron from plain instances: two rounded white arms with an offset soft
shadow, plus an optional dot at the tail, drawn pointing right. It reads the
same `GameConfig.FOUNDATION.TUTORIAL.HINTS.EDGE_CHEVRON_STYLE` as
`AdaptiveGuidance.Chevron`, so the three stay identical. It also has the
optional looping nudge, which is an engine tween, not per-frame work, and is
off with `ReducedHudMotion`. The React chevron in
[AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) is not
changed.

## Raid marker

- The chevron uses the HUD's red "problem" dot (`255, 75, 75`, as in
  `HUDConfig`), so it reads as danger and never as a tutorial objective.
- When the raid is off screen, the chevron is pinned to the screen edge,
  pointing at the raid and nudging toward it.
- When the raid is in view, the chevron hovers above the raid's position,
  pointing down at it.
- A two-line label sits on the screen-center side of the chevron: `RAID AREA`
  (small) over the distance, such as `97m` (bold). It's white, with the
  chevron's offset shadow. It aligns away from the chevron: left when the
  chevron is on the left, right when on the right, centered at the top or
  bottom.
- It pops in when it appears (a short scale tween, unless reduced motion is on).
- What the marker targets and when it shows are unchanged: the nearest living
  raid enemy, else the drop position; shown past 120 studs and hidden inside
  90; never for first contact; hidden while crafting.
- The chevron's size follows `ResponsiveUIRules.GetNotificationScale`, like the
  tutorial chevron.
- The old box's config keys are removed. `HighlightStyleTests` now guards the
  dot color instead of the old orange accent.

## Spectator controls

- `SpectateController` builds its own `SpectateHUD` ScreenGui, inside the
  device safe area. It no longer uses `GameHUD.SpectateControls`, and hides
  that frame if the place still has it. VisualSystem's layout and press
  bindings for that frame, and `MoonRuntime.Spectate`, are removed.
- At bottom center, just above the HUD's bottom line (the HUD hides the hotbar while
  spectating): a small `SPECTATING` title over the teammate's display name, in
  the HUD's fonts (copied from the day counter's labels, as the day clock does)
  with the chevron's text shadow.
- Previous and next are chevron buttons on either side of the name, with no
  dot; the left one is flipped. Each hit area is at least 48 px. A press nudges
  the chevron outward and back (0.1–0.3 s; skipped with reduced motion).
- Keyboard Q and E and gamepad L1 and R1 also switch target. The `[Q]` and `[E]`
  hints show under the chevrons only for keyboard players.
- With no teammate alive, it reads `No teammate alive` and the chevrons dim
  and stop responding, as today.
- It shows while spectating, and hides during cinematics (the existing
  `SetCinematicSuspended`) and whenever the HUD is hidden
  (`HUDController.IsVisible`).

## Server, remotes, data

Client only. No remotes, no saved data. Spectating already depends on the
replicated `RunParticipant` and `IsAlive` attributes, and its camera behavior
is unchanged.

## Config

- `GameConfig.RAIDS.PRESENTATION.GUIDANCE`: `DOT_COLOR`, the font, label width,
  gap, side threshold and text sizes, the on-screen lift, the HUD-avoidance gap
  and the pop tween. The box keys are removed. The avoided HUD pieces are named
  from `HUDConfig` in the controller.
- `HUDConfig.SPECTATE` (new): ScreenGui name and display order, the legacy frame
  names, position, text sizes, button size and minimum touch size, key bindings
  and hints, the press-nudge tween and the dimmed transparency.

## Results (2026-11-05)

Built as described, with two changes found in Studio:
- the marker steps out of HUD pieces it would overlap, because a raid behind the
  player put the label over the left key hints;
- the spectator controls sit at `BOTTOM_Y_SCALE` 0.9, so the key hints clear the
  HUD's bottom line.

Checks 1, 2 (by the unchanged rule and its tests) and 5 passed on desktop. Check 3 was
forced on one client only, so the no-teammate state was seen; switching between two
teammates is (verify). Check 4 is desktop only; phone and tablet are (verify). Details
are in [RaidDirector](../systems/RaidDirector.md#guidance-marker-restyle-2026-11-05) and
[PlayerLifeSystem](../systems/PlayerLifeSystem.md).

## Acceptance checks

1. Studio Play, later raid (`StartRaid`), walking more than 120 studs away:
   the chevron sits at the screen edge pointing at the raid, with
   `RAID AREA` and the distance. Turning to face the raid moves it over the
   raid, pointing down. It hides within 90 studs.
2. First contact shows no marker, as today.
3. Spectating (forced on the client, or with two clients): the title, the name
   and both chevrons show at bottom center. Clicking, tapping, Q/E and L1/R1
   switch target. With no teammate alive it reads `No teammate alive`.
4. Desktop, phone and tablet screenshots: nothing sits under the Roblox top
   bar or the notch, and the buttons are big enough to tap.
5. No console errors or warnings from these controllers.
