# Screen-edge warning

## Purpose and code

[ScreenEdgeController](../../src/client/Controllers/ScreenEdgeController.luau) owns a
separate `ScreenEdgeWarning` ScreenGui with four noninteractive red gradient frames.
It flashes on local Humanoid health losses of at least 1 HP, including damage from
sources without combat feedback packets. It baselines health when binding, ignores
healing, and clears on death or character removal. The existing
[client loader](../../src/client/init.client.luau) discovers it automatically
(`Init`, `Start`, priority 27). No remotes or saved data are added.

The controller reads player `Oxygen` and `MaxOxygen` attributes. While alive and at
or below `GameConfig.OXYGEN.LOW_WARNING_RATIO`, the edges pulse more strongly as
oxygen falls. Missing or invalid maximum oxygen falls back to `GameConfig.OXYGEN.MAX`;
missing oxygen produces no warning. Damage and oxygen use the stronger opacity,
and overlapping hits restart the flash from its current damage level.
Sources: [controller](../../src/client/Controllers/ScreenEdgeController.luau),
[rules](../../src/shared/Modules/ScreenEdgeRules.luau),
[oxygen config](../../src/shared/Config/GameConfig.luau).

`ReducedHudMotion = true` preserves a steady oxygen warning and a lower, slower
damage flash. A single RenderStepped connection drives scalar timing and existing
frame transparency writes; it disconnects when idle or when only the steady tint
remains. Edge depth is 16% of the shorter screen side, recalculated on GUI size
changes. Source: [controller](../../src/client/Controllers/ScreenEdgeController.luau).

## Config and layering

[ScreenEdgeConfig](../../src/shared/Config/ScreenEdgeConfig.luau) owns the red colour,
depth, damage threshold/scaling/cap, normal and reduced flash timing, oxygen
opacity/severity/pulse settings, attribute names and DisplayOrder 30. Layer references:
the [archived HUD](../../assets/ui/HUD.rbxm) has DisplayOrder 0,
[Fabricator config](../../src/shared/Config/GameConfig.luau) uses 40,
[Foundation menus](../../src/shared/UI/Foundation/FoundationUIClient.luau) use 80,
and [loading](../../src/loading/init.client.luau) uses 1,000,000.

## Checks and known issues

[ScreenEdgeRulesTests](../../src/server/Tests/ScreenEdgeRulesTests.luau) covers 36
offline cases: damage threshold/scaling/cap, invalid inputs, flash timing and overlap,
oxygen threshold/severity/pulse, fallback capacity, reduced motion, death gating,
and strongest-cue combination. It is registered in the default
[rules runner](../../tools/expedition-integration/run-rules-tests.mjs).

- (verify) Phone, tablet and desktop rendering, inset/notch coverage, corner overlap,
  menu layering and touch pass-through need native checks. The archived HUD layer
  value should also be confirmed against the current Studio-authored HUD.
- (verify) Damage from each gameplay source, repeated hits, death/respawn and live
  reduced-motion toggles need native playtesting (the 2026-10-25 check below used
  client-side values).
  Sources: [brief](../../tmp/codex-briefs/screen-edge-warning.md),
  [controller](../../src/client/Controllers/ScreenEdgeController.luau).

Studio check, 2026-10-25 (Claude, dev place, desktop 1365x768 client): a local
25 HP drop raised the edges to about 0.48 opacity within 0.1 s and faded them out
by 0.5 s; local `Oxygen` at 10% pulsed between about 0.2 and 0.38 opacity and
cleared on refill; a screenshot at 5% oxygen showed a readable red border with
the HUD still legible. The values were set on the client for the test, so the
server damage path (enemy hits, falls, suffocation) is still (verify), as are
phone and tablet sizes and touch-device safe areas.
