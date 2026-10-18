# Picking items out of piles

Status: **phase 1 implemented** overnight 2026-10-17 under the human's blanket approval; phase 2 proposed. QA issue I16 in
[qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md). Source analysis:
[tools/qa/pickup-findings.md](../../tools/qa/pickup-findings.md) section 2.

## Problem

A tester found some tools in a pile couldn't be picked up (M038). The
selector takes the **first** world item the aim ray hits
([InteractionController.luau](../../src/client/Controllers/InteractionController.luau)
`~L634-655`). If that front item can't be taken, for example an
already-claimed starter pickaxe or a reserved item, it blocks every item
behind it. Ground tools also have invisible bounding colliders (0.75–8 studs
per axis) that can catch the ray in the gaps between tools.

## Phase 1: look past unusable items (low risk)

When the first hit is a world item the player can't act on, re-cast past
it (excluding only that world item, never walls or terrain), up to
`PILE_MAX_SKIPS` (start 3), and select the first item the player can use.
Wall occlusion and range rules are unchanged. No UI change.

## Phase 2: cycle through a pile (needs the UI artist)

When several usable items overlap under the aim, a cycle input (mouse
wheel / R on PC, D-pad on gamepad, a small button on touch) steps through
them, with the selected item's name and "2/4" shown in the existing hover
label. The touch cycle button needs the artist to place it.

## Split, remotes, data

Client selection only; the server still validates every grab. No remotes
or saved data. Tunables in `GameConfig.WORLD_ITEMS`.

## Acceptance checks

- Phase 1: put a claimed starter pickaxe in front of a usable tool. Aiming
  through it selects the tool; a wall in front still blocks.
- Phase 2: a four-item pile can be cycled on PC, gamepad and phone, and
  the label shows the right item and count.

## Decision needed

Phase 1 is a selection bug fix and can ship on approval. Phase 2 changes
UI and needs the artist.
