# Return waypoint (way back to base)

## Purpose

QA hotfix 5 ([hotfix-prompts](../decisions/hotfix-prompts.md) item 5, 5 testers): players got lost
outside the shield, especially in the dark, while their oxygen ran down. While a player is outside
the shield, one small chevron points at the generator with the distance in studs ("BASE 71").
Client only. Added 2026-11-23.

## Code

- [ReturnWaypointController](../../src/client/Controllers/ReturnWaypointController.luau): builds a
  `ReturnWaypointGui` ScreenGui (IgnoreGuiInset, ResetOnSpawn off) with a two-arm chevron and a
  distance label; checks visibility every `CHECK_SECONDS` and runs a RenderStepped update only while
  shown (one projection and a few property writes, no new instances).
- [ReturnWaypointRules](../../src/shared/Modules/ReturnWaypointRules.luau): `ShouldShow` (config on,
  Settings toggle on, run Active, opening phase NormalRun, alive, `IsInsideShield` not true, more
  than `HIDE_WITHIN_STUDS` from the generator; a downed shield reads "outside" everywhere, hence the
  distance gate) and `Place` (over the base pointing down when it is on screen, hidden within
  `CENTER_HIDE_FRACTION` of the centre so the centre stays clear; otherwise on the screen edge, inset
  by `EDGE_MARGIN_FRACTION` of each axis, pointing toward it; a point behind the camera is mirrored).
- [ReturnWaypointConfig](../../src/shared/Config/ReturnWaypointConfig.luau): toggle, attribute
  names, distances, margins and style.
- Settings: the saved "Base Marker" toggle (`ReturnWaypoint`, default On) writes the player attribute
  `ReturnWaypointConfig.ENABLED_ATTRIBUTE_NAME`; see
  [HUDController](HUDController.md#base-marker-toggle-qa-hotfix-5-2026-11-23).

## Tests and checks

- `ReturnWaypointRulesTests` (17): visibility gates, NaN, on-screen, centre hide, edge, behind.
- Settings: profile settings suite, settings client (93), panels (row order 4 between Camera
  Sensitivity 3 and Tutorial 5), all 65 rules suites.
- Studio (game dev place, 2026-11-23): 70 studs outside the shield the marker sat on the left edge
  pointing at the base with "BASE 71" on PC (1202×631) and on a Galaxy A06 (705×339), clear of the
  key hints, joystick and buttons; hidden during the opening; the Base Marker attribute off hid it and
  on showed it again.
- Reviews: quick (marker), full (marker + saved toggle): no data-safety issues; two weak tests fixed.

## Known issues

- (verify) In the dark on a real phone, and the Base Marker row's place in the Settings list on a
  phone and tablet (simulated clicks can't open the panel in Studio here).
- The toggle follows the server's attribute, so the marker hides about one round trip after the tap.
