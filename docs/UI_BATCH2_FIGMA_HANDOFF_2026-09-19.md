# Game HUD batch 2 — Figma handoff

Status: Figma build and approved Roblox implementation complete. Source was guard-synced to the connected Moon Rojo checkout. See UI_BATCH2_IMPLEMENTATION_2026-09-19.md for runtime evidence and remaining hands-on checks.

File: https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU
Page: `45:104` — `06 / Game HUD - Batch 2`.

## Review boards

| Board | Node |
|---|---|
| 05 / Hotbar + bracelet | `55:158` |
| 06 / Cursor lock | `60:483` |
| 07 / Mobile actions | `62:677` |
| 08 / Action hints | `63:766` |

## Bracelet rule approved by the user

Always show five segments, independent of bracelet capacity. Fill represents `clamp(used / capacity, 0, 1)`. Segment index `i` (zero-based) fills by `clamp(fraction * 5 - i, 0, 1)`. Partial segment fills are intentional. Keep exact used/capacity text separate and use amber at full capacity. An upgraded bracelet does not add segment instances.

Examples on the board: 3/5 and 12/20 both fill 60%; 5/20 fills 25%; 17/20 fills 85%; 50/50 fills 100%. The meter component has five fixed segments in every variant, verified through the Plugin API.

## Reusable components

| Component | Node | Variants |
|---|---|---|
| Bracelet percentage | `48:91` | 0, 25, 60, 85, 100 percent |
| Hotbar slot | `50:91` | Stored, Equipped, Hover, Pressed, Empty |
| Cursor lock | `52:144` | Free/Locked × Default/Hover/Pressed |
| Touch action | `53:152` | Primary/Secondary × Ready/Pressed/Disabled/Charging |
| Action hint | `54:158` | Keyboard/Mouse/Gamepad × Available/Unavailable |
| Compact hotbar slot | `61:654` | Stored, Equipped, Empty |

14 reusable vector icon components are SVG-exportable. Controls expose relevant text and instance-swap properties. Existing Moon variables and Roboto Condensed/Roboto Mono typography were reused; new color/type/spacing tokens extend the existing two collections.

## Layout and implementation contract

- Reuse current data paths and bindings. Images in the reference boards are decorative context, not changes to the game world.
- Keep existing radial vitals. Health is red, hunger amber, oxygen cyan.
- Drop hint docks above the centered hotbar, with space outside the bottom-left vitals bounds.
- Pickup/eat prompts use short key + action copy. Bind keys to current input configuration rather than hardcoding the sample copy.
- Cursor lock keeps V/MMB bindings and distinct free/locked actions.
- Mobile has one contextual primary action, not all alternative states simultaneously. The board shows 96px primary actions, 64px secondary actions, 12px action gaps, and 56×64px compact hotbar targets in an 844×390 landscape example.
- Compact hotbar uses a selected-item caption above the row rather than tiny full item names in each slot. Bracelet count and percentage remain visible.
- Reserve existing movement/jump areas, hide irrelevant actions, and recheck device safe areas during actual Studio implementation.
- Treat master components as editable design definitions. Export decorative shells/icons separately; keep dynamic values, percentage fills, key labels, and interaction behavior native in Roblox.

## Validation

All four boards were visually inspected through Figma screenshots. Final direct-child bounds audit reported no board overflow. Meter audit confirmed exactly five segments per state and correct partial fill widths. Source/Studio scripts were not modified and no Roblox assets were uploaded in this stage. Runtime testing belongs to the later implementation stage.

Detailed creation IDs and QA records are in `tmp/game-ui-batch2/figma-*.json` in the current worktree.
