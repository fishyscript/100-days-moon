# Discovering materials and oxygen upgrades

Status: **implemented** overnight 2026-10-17 under the human's blanket approval; copy is easy to change in `GameConfig`. QA issues I05 and I21 in
[qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md).

## Problem

- **I05 (M040):** a tester couldn't find where to check their materials.
  Refined materials are a shared balance (player attributes
  `CraftingMaterial_*`) that is only shown inside the fabricator's material
  grid. Ground items and bracelet slots are a separate, physical inventory.
- **I21 (M095, M097):** a tester's oxygen ran out on long trips and they
  didn't know oxygen upgrades existed. Base capacity is 45, sprinting drains
  2/s, and Oxygen Capacity T1 (90) costs 1 Iron + 1 Coal but sits behind
  the T1 bracelet (`GameConfig.luau` OXYGEN, CRAFTING catalog;
  [CRAFTING_BALANCE.md](../CRAFTING_BALANCE.md)).

## Proposal (existing surfaces only)

1. **Refined material acknowledgement:** when the grinder adds refined
   material, show a short personal notice with the new total, e.g.
   "+1 COAL REFINED (3 TOTAL)", on the existing personal notice surface,
   rate-limited.
2. **Totals at the fabricator:** the fabricator prompt's object text shows
   the current non-zero balances, e.g. "FABRICATOR · COAL 3 · IRON 1",
   updated when the attributes change.
3. **Oxygen upgrade hint:** the first time in a run that oxygen drops below
   the low threshold while the player has capacity tier 0, show one notice:
   "CRAFT OXYGEN CAPACITY AT THE FABRICATOR TO DOUBLE YOUR TANK". If the
   bracelet isn't owned yet, say "CRAFT A STORAGE BRACELET FIRST, THEN OXYGEN
   CAPACITY". Once per run.
4. **Inspect text:** the Oxygen Capacity upgrade item's description states
   the new capacity ("RAISES OXYGEN TANK TO 90").

## Split, remotes, data

Client presentation reading replicated attributes the server already sets.
No new remotes or saved data. Copy, thresholds and rate limits in
`GameConfig`.

## Acceptance checks

Grind Coal and see the running total; the fabricator prompt shows totals;
running low on oxygen at tier 0 shows the hint once per run, with the
bracelet variant before the bracelet is owned. Phone and desktop fit. No
console errors.

## Decision needed

Copy and which notices to show are the human's call. A dedicated materials
panel would need the UI artist and isn't proposed here.
