# Repair Hammer

**Superseded in part (2026-11-22):** the hammer is now a held hotbar tool swung at the generator
([playtest-2026-11-22-features](playtest-2026-11-22-features.md), part 2; [HeldToolSystem](../systems/HeldToolSystem.md)).
Decisions 1, 3, 4 and 5 below (upgrade output, the `HasRepairHammer` attribute, no hotbar slot,
lost on death) no longer hold; the recipe, cost and stock stand.

Status: **approved** in advance. The human approved going with the recommendations for
TromsDev's craftable-hammer request, and this spec follows the already approved
[generator health spec](generator-health-and-oxygen-bubble.md#decisions-my-recommendations-approved-in-advance)
(decision 5 and "Repair Hammer" under Server). Written 2026-11-15 by Claude; the task
came from the session that shipped generator health (commits cd3dc87, 799ee2e).

Source: TromsDev's Discord feedback (2026-11-10) asked for a craftable repair hammer.
The generator health spec deferred it only because it needed a fabricator output model
and an asset pass (its "As built" section).

## Goal

- A player can craft a Repair Hammer at the fabricator, use it once, and from then on
  repair the generator three times faster (`REPAIR_PERCENT_PER_SECOND_HAMMER` 4.5 % vs
  `_HANDS` 1.5 % of the maximum per second).
- No new button or hotbar slot on a phone: owning the hammer is enough.

## What exists today (code read 2026-11-15)

- `ShieldGenerator.RepairGenerator` already uses the hammer rate when the player has the
  attribute `GENERATOR.HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER` (`HasRepairHammer`). Nothing
  sets it ([ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau)).
- Fabricator outputs that are "upgrade outputs" are not picked up into the hotbar. The
  player **Uses** them: `WorldItemSystem.TryUseUpgradeItem` validates the item (owner,
  revision, distance, alive) and calls the handler `UpgradeSystem` registered, which
  routes by upgrade family ([WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
  [UpgradeSystem](../../src/server/Systems/UpgradeSystem.luau)).
- The Oxygen Capacity upgrades are the closest pattern: an upgrade output with no hotbar
  slot that sets a player attribute when used ([Oxygen](../../src/server/Systems/Oxygen.luau)).
- Before fabricating an upgrade, `CraftingSystem.TryCraft` asks the same handler whether
  the player could receive it, and refuses with `UpgradePrerequisite` if not.

## Decisions

1. **A new upgrade family, `Repair`, with one item, `RepairHammer`, tier 1.** It goes
   through the existing craft and use flow and inherits all of its validation. No
   predecessor, no hotbar slot.
2. **Recipe: tier 1, 2 Coal, 1 per crew member.**
   - `requiredShieldLevel = 1`, so it is available from the first powered day, after the
     bracelet (the bracelet onboarding gate already hides other recipes until then).
   - **Cost is time, not scarce ore.** Coal is the commonest fabricator material; no
     Iron (the guaranteed Iron allocation is tight, see
     [CRAFTING_BALANCE](../CRAFTING_BALANCE.md)), no Lunacite or Crimsonite. The price is
     the minutes spent mining and grinding two Coal and walking it back. The allocator
     funds recipe demand automatically, so each player adds 2 Coal × 1.5 safety to the
     map's guaranteed Coal.
   - Rejected: a per-recipe fabrication timer. It would change the shared output reveal,
     arm clip and auto-exit timing, and hold the player in the fabricator camera.
   - `stockPerCrewMember = 1`: one hammer each. Death is final in a run today, so there
     is nothing to re-craft for. Revisit with phase 2 respawns.
3. **Using the output sets `HasRepairHammer = true` for the run.** The server sets it in
   `GeneratorRepairSystem.TryGrantHammer`, called from `UpgradeSystem` for the `Repair`
   family. It refuses if the player already owns one or is not alive in the run.
4. **No hotbar slot.** The approved spec prefers it, and a phone player has nothing to
   equip before holding Repair.
5. **Lost on death; kept across a level-up.** `GeneratorRepairSystem` clears the
   attribute when the player's `IsAlive` attribute turns false (PlayerLifeSystem sets it
   on every death path: Humanoid.Died, root loss, removal) and when they leave. Nothing
   touches it on a level-up.
6. **No rejoin snapshot.** Current routes end a player's run on departure; legacy
   same-server rejoin snapshots don't carry it, so a legacy rejoin loses the hammer.
7. **Fabricator menu: data only.** It joins the `MINING` tab (the hand-tools tab, with
   the pickaxes). Once owned, the row's status reads "Already Owned" and the craft button
   "OWNED" through a new `Owned` craft state; the view only styles `Ready` and
   `RequestInFlight`, so no layout changes. (verify with the human: `MINING` vs `SUIT`.)
8. **Studio debug:** a new `CraftAndUse:<recipe index>` command (12 for the hammer, 0 for
   the T1 bracelet a fresh run needs first) runs the real `TryCraft` and
   `TryUseUpgradeItem` for the first living participant, because the fabricator menu and
   the Use key can't be driven in a locked Studio.
9. **Known gap, shared with the oxygen upgrades:** "one each" is checked against owning a
   hammer, not against unused hammer outputs. A player can craft one, drag it off the plate
   and craft again until the crew's stock runs out; the spares stay usable by teammates
   once dropped. Fix both families together if playtests show griefing.

## Server / client split

### Server (authoritative)

- `UpgradeCatalog`: accepts `family = "Repair"` (tier 1, no predecessor, slot, oxygen or
  mining fields). Marks it an upgrade output. New `UpgradeCatalog.IsRepairTool(itemType)`.
- `GeneratorRepairSystem`:
  - `HasHammer(player)`, `CanReceiveHammer(player)` (alive in run, participant, not
    owned), `TryGrantHammer(player)`;
  - initialises the attribute to false on join, clears it on death and on leaving.
- `UpgradeSystem`: routes the `Repair` family to `CanReceiveHammer` / `TryGrantHammer`.
- `CraftingSystem` and `WorldItemSystem`: unchanged; they already call the handler.

### Client (presentation only)

- `CraftingUIController._isUpgradePrerequisiteMet`: a `Repair` recipe is met while the
  local player doesn't own the hammer; it re-renders when `HasRepairHammer` changes.
- `FabricatorMenuRules`: new `Owned` state when a `Repair` output's prerequisite is unmet,
  checked before stock, since the owner's own craft may have used the last unit.
- `CraftingFlowSystem`: a server refusal for a `Repair` recipe reads "YOU ALREADY HAVE ONE"
  instead of the previous-tier message.
- `InteractionController`: Use is available on a hammer output while not owned; once
  owned, the requirement line reads "ALREADY OWNED".

## Remotes and validation

No new remote. Crafting uses `CraftingRequest`; using the output uses the existing
world-item Use request. Both already validate sender, run state, ownership of the output,
its revision and distance; the new handler adds "alive in run, participant, not already
owned". The debug command is Studio-only behind `StudioFastMode`, like the others.

## Data saved

None. The hammer is run-local, like fuel and generator health.

## Config keys

- `GROUND_TOOLS.RepairHammer` (model colour and material fallback, not a weapon, not
  droppable).
- `UPGRADES.DEFINITIONS.RepairHammer = { family = "Repair", tier = 1 }`.
- `CRAFTING.RECIPES.RepairHammer` (index 12, stock 1, level 1, `{ Coal = 2 }`).
- `CRAFTING.MENU.CATEGORIES` (`MINING` gains it), `MENU.TEXT.RECIPE_NAMES.RepairHammer`,
  `MENU.TEXT.OWNED`, `MENU.TEXT.STATUS_OWNED`, `NOTIFICATION.MESSAGE_ALREADY_OWNED`.
- `WORLD_ITEMS.DESCRIPTIONS.RepairHammer` and `ACTION_LABELS.REQUIREMENTS.Repair`.

## Asset

A hard-surface hammer, one `Tool` template `ServerStorage.Assets.ItemModels.Tools.RepairHammer`
with a `Handle`, used for the menu preview, the output on the build plate and the hotbar
preview helper. No held model: it never goes in a hand. Brief:
[docs/assets/repair-hammer.md](../assets/repair-hammer.md). Until it is installed, the
existing placeholder Tool shows and CraftingSystem warns once.

## Acceptance checks (playtest, including touch)

1. After the bracelet, at level 1, the `MINING` tab lists Repair Hammer: 2 Coal,
   1 per crew member.
2. Crafting it puts the hammer on the build plate; Use (E, or the touch Use button)
   consumes it and the player gets `HasRepairHammer = true`.
3. The row then reads "Already Owned"; a second craft request is refused by the server
   (`UpgradePrerequisite`) and no Coal is spent.
4. `DrainShield`, then `RepairGenerator:10` with the hammer adds 45 % of the maximum
   (15 % without it).
5. A level-up keeps the hammer; death clears it.
6. Phone size: the row, the craft button and the output's Use button are reachable.
