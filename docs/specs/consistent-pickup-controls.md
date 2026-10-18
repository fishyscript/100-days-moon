# Consistent pickup, carry and drop controls

Status: **proposed** (overnight 2026-10-17). QA issues I14, I16 in
[qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md). Source analysis:
[tools/qa/pickup-findings.md](../../tools/qa/pickup-findings.md) sections 3–4.

## Problem

Testers found picking things up unfamiliar or unreliable (M073, M088, M090,
M094). The current bindings explain it
([InteractionController.luau](../../src/client/Controllers/InteractionController.luau)):

- **PC:** loose items are carried by **holding** left mouse. A quick click
  grabs and drops at once, because the release arrives before the server
  accepts the grab (`~L2662-2669`, `~L2758`). That looks like "pickup
  didn't work". E does nothing for loose resources like Coal.
- **Drop teaching:** the bracelet hint teaches right-click (`DropActionHint.luau:43`)
  even though Q works. A quick right-click (under 0.2 s and 6 px) drops the
  last stored item, so a short camera drag can drop things by accident.
- **Touch:** a tap carries, and the next tap releases. But for food,
  batteries and tools the next tap eats, recharges or equips instead, and
  there's no plain drop button outside crafting.
- **Gamepad:** there's no binding to grab loose items at all.

## Goal

Every input has one obvious way to pick up, one to put down, and one to use.
Picking up never fails silently.

## Proposal

1. **PC:** E picks up and puts down loose items (toggle carry). It keeps
   EQUIP/USE/EAT/RECHARGE for items that have one; the prompt shows which
   one E will do. Hold-left-mouse drag stays as the physics carry.
2. **PC quick click:** a click shorter than `CARRY_LATCH_SECONDS` (start 0.25)
   latches the carry instead of dropping it immediately. Another click or E
   releases it.
3. **Drop:** hints teach Q (keyboard) and X (gamepad). Quick right-click
   drop stays as an alternative but isn't taught, and its threshold drops
   to 0.12 s / 3 px so camera drags don't trigger it.
4. **Touch:** while carrying anything, show a dedicated DROP button
   (existing DropLastButton slot) and keep the primary button for the
   item's use action. Selection stays at the crosshair, and the primary
   button label says what it targets.
5. **Gamepad:** ButtonA (or another free button) picks up and puts down,
   ButtonX drops, ButtonY stays as item info.

## Split, remotes, data

Client input and labels only. The server already validates grab, release,
use and store. No new remotes; no saved data. Copy and timings go in
`GameConfig.WORLD_ITEMS` controls.

## Acceptance checks

PC, phone emulator, gamepad: pick up and drop Coal, a tool, food and a
battery. Each action is the labelled one; a quick click keeps Coal carried;
a short camera drag never drops a stored item; touch can always drop what
it carries. No console errors.

## Decision needed

This changes how pickup feels for everyone, so it waits for the human's OK.
Points 1–3 are the core; 4–5 can ship later.
