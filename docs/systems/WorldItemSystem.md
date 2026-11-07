# WorldItemSystem

## Release grace (2026-10-24)

A released item could land under or inside a player and act as a platform.
Each release now moves the item's player-colliding parts into the
`ReleasedWorldItems` collision group, which ignores only the player group, so
terrain, intakes and queries still treat it as a Default part.
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau) polls on
`RELEASE_GRACE_POLL_SECONDS` while any grace is active and restores each
part's original group through
[WorldItemReleaseRules](../../src/shared/Modules/WorldItemReleaseRules.luau).
An item needs to be clear of every character and past the minimum grace, and
then either settled or past the maximum. An overlap always blocks the restore,
even past the maximum. Leaving the World state ends the grace, so a regrab or
lock hands later group snapshots the item's real groups. A group another
system assigned during the grace is left alone. Tests:
[run-release-grace-tests.mjs](../../tools/bug-reports/run-release-grace-tests.mjs)
passed offline on 2026-10-30. No Studio playtest of this is recorded (verify).

## Dropping food and other used items on touch (2026-11-05)

Release list item 9: "when you pick up food you can't drop it at all but you can only
eat so add dropping to food" (testers playing together, likely on phones).
- **Desktop already worked:** a carried item drops when the mouse is released, and `E`
  eats.
- **The touch gap:** the primary action button eats a carried consumable instead of
  dropping it. It also recharges with a Battery, uses an upgrade and picks up a loadout
  weapon. The separate `DROP ITEM` button (`dropButton`, wired to `_requestEndDrag`) only
  showed for crafting outputs, so none of these carried items could be dropped on touch.
- **The fix:** `updateMobileControls` now shows `DROP ITEM` on a touch carry whenever the
  primary button uses the carried item, outside crafting-output interaction. It uses the
  same predicate as `_activatePrimaryInteract`; the two are written out twice on purpose,
  because offline harnesses extract each function on its own. Crafting outputs keep
  their rule. The primary button still eats, recharges, uses or picks up as before.
- **Shared slot with Sprint:** the touch layout has three slots: Right (the primary
  button), Secondary (Store or Drop Last) and Above (Sprint). `DROP ITEM` is bound
  "Above", so a review found it would sit exactly on Sprint.
  - Sprint now hides while `DROP ITEM` shows, through
    `InteractionController.IsTouchDropShown` and `OnTouchDropShownChanged`.
  - So you can't sprint while carrying food or another used item on touch.
- **Tests:** the touch-button runner checks the Sprint hand-off (25 Sprint checks).
  `tools/onboarding/run-bracelet-interaction-tests.mjs` (111) covers: food shows
  the button, the primary button still eats, and the button stays hidden for ordinary
  items, desktop carries, drop endings, crafting and an empty hand. A mutant without the
  new rule fails.
- **(verify):** on a phone; Studio's tools can't simulate touch.
- Source: [InteractionController](../../src/client/Controllers/InteractionController.luau).

## Touch action presentation (2026-10-18)

Primary and Store presentation now return structured action/display labels,
state and optional reason. Refusals show Blocked with a separate touch-only
Problem notice once per changed reason; advisory upgrade requirements leave
Pick Up ready and keep carrying allowed. In-progress Grabbing/Releasing and
ordinary not-ready actions retain their own labels. Existing activation handlers,
packet payloads and visibility predicates remain in place. Sources:
[InteractionController](../../src/client/Controllers/InteractionController.luau),
[TouchActionPresentation](../../src/shared/UI/TouchActionPresentation.luau),
[HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau),
[approved spec](../specs/touch-action-buttons.md).
See [verification and remaining touch acceptance](../qa/touch-action-buttons-2026-10-18.md).

## Purpose

Owns physical item registration, spawning, dragging, release/drop placement, consumption, storage transfer, loadout pickups, and upgrade use. [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

## Code

- Server: [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau), [ItemModelFactory.luau](../../src/server/Modules/ItemModelFactory.luau), [WorldItemPlacementRules.luau](../../src/server/Modules/WorldItemPlacementRules.luau).
- Client: [InteractionController.luau](../../src/client/Controllers/InteractionController.luau) handles target selection, drag/context actions and touch controls; [ItemInfoInputController.luau](../../src/client/Controllers/ItemInfoInputController.luau) binds item information input; [ItemInfoOverlay.luau](../../src/client/UI/ItemInfoOverlay.luau) renders it as the new-style info card ([HelmetPresentation](HelmetPresentation.md#aim-marker-item-tag-and-info-card-2026-10-19)); keyboard players see its key in the item tag over the aim marker.
- Shared: [Network.luau](../../src/shared/Modules/Network.luau), [GameTypes.luau](../../src/shared/Modules/GameTypes.luau), [WorldItemReleaseRules.luau](../../src/shared/Modules/WorldItemReleaseRules.luau), [WorldItemInfoRules.luau](../../src/shared/Modules/WorldItemInfoRules.luau), [CraftingOutputRules.luau](../../src/shared/Modules/CraftingOutputRules.luau), and [UpgradeCatalog.luau](../../src/shared/Modules/UpgradeCatalog.luau).
- Related: [equipment design](../DESIGN.md#run-equipment-upgrades), [item models](../ITEM_MODELS.md), [SackSystem](SackSystem.md), [LoadoutSystem](LoadoutSystem.md).
- `OnDragStarted(callback(player, itemType))` fires at the end of a successful `TryBeginDrag`. [IndexSystem](IndexSystem.md) subscribes to it and to `OnLoadoutItemPickedUp` (added 2026-11-03). [Server](../../src/server/Systems/WorldItemSystem.luau).

## Remotes and data

Handles `WorldItemRequest { action, item?, revision, position? }` for BeginDrag/EndDrag/Pickup/Use, unreliable `WorldItemUpdate { revision, position }`, and `LoadoutDropRequest`. Replies with `DragState { accepted, item?, revision, reason, position? }`. Checks request limits, item type/tag/registration, run action permissions, owner/reservation, revision, finite positions, and distance. Drag updates clamp distance, raycast obstructions, and resolve item clearance on the server. [Network.luau](../../src/shared/Modules/Network.luau), [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

Records and item attributes track `ItemId`, `ItemType`, `State`, `Revision`, `DragOwnerUserId`, pickup ownership, fuel/food values, and storage/loadout flags. The module owns runtime lifecycle and external-item callbacks; it does not directly save items to a datastore. `SpawnStoredItem(itemType, position, bypassCap?, sourcePlayer?, exactPosition?)` re-fits a player's drop to the item's real size unless `exactPosition` is set (the generator feed), and `GetStoredFuelValue(itemType)` gives a bracelet entry's fuel (added 2026-11-07, [ShieldGenerator](ShieldGenerator.md#bracelet-drops-at-the-generator-2026-11-07)). [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)

The shared interaction client also routes mining, sack, eating, and ranged recharge packets to their respective systems. [InteractionController.luau](../../src/client/Controllers/InteractionController.luau)

Reserved crafted outputs have a scoped exception to ordinary action locks. Held-output use checks an active crafting session, the current drag owner/record, matching item and revision when provided, authorization, and a nonempty output ID. Pickup selection rays exclude configured fabricator and grinder descendants, while mining and physical carry/release still respect walls. [Server exception](../../src/server/Systems/WorldItemSystem.luau), [selection filters](../../src/client/Controllers/InteractionController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `WORLD_ITEMS` definitions, cap/lifetime, grab/drag/drop/throw/clearance settings, controls and `INFO`; `NETWORK` rate limits; `MINING` resource/form/category definitions; `CONSUMABLES`; `GROUND_TOOLS`; `CRAFTING` output authorization and machine geometry; `LOADOUT.DROP_COOLDOWN_SECONDS`; ranged charge attributes; opening pickaxe/phase rules. Client additionally reads interaction-related `SACK`, `GENERATOR.FUEL_INTAKE`, `RAIDS.PRESENTATION.CUTSCENE`, `FOUNDATION.TUTORIAL`, and [PlayerAnimationConfig.luau](../../src/shared/Config/PlayerAnimationConfig.luau). [Server reads](../../src/server/Systems/WorldItemSystem.luau), [client reads](../../src/client/Controllers/InteractionController.luau)

## Known issues

- (verify) Test throws, terrain clearance, carried corpses, and touch pickup/drop on actual authored models. The server and client contain separate release presentation paths; source inspection does not prove their visual alignment. [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau), [InteractionController.luau](../../src/client/Controllers/InteractionController.luau)
- Pickup feedback (client only): refused drag/storage results show a short reason, and a new carry shows `CARRYING <item>` (4 s cooldown), through the personal notice in FoundationApp. Copy in `GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK`; the client relays it via local player attributes `PickupFeedbackText`/`PickupFeedbackRevision` (QA I14/I16, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- Action labels match server eligibility: ALREADY CLAIMED for a claimed starter pickaxe, CARRY TO GRINDER instead of STORE for reserved opening Coal, REQUIRES <family> TIER n for missing prerequisites (`GameConfig.WORLD_ITEMS.ACTION_LABELS`, [InteractionController](../../src/client/Controllers/InteractionController.luau)). Advisory only; the server decides (QA I16, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- Ore pickup copy states the grinder yield, because testers read a Chunk as a duplicate Fragment. Visor tags read `COAL CHUNK // +2`, and descriptions take the yield from `CRAFTING.GRINDER.ITEMS`, the same value the server credits. Only pickups with a shield fuel value above 0 get the fuel sentence. Sources: [WorldItemInfoRules](../../src/shared/Modules/WorldItemInfoRules.luau), [InteractionController](../../src/client/Controllers/InteractionController.luau), [tests](../../src/server/Tests/WorldItemInfoRulesTests.luau).
- Pile selection: the pickup ray skips world items that fail the availability check, and claimed starter pickaxes, up to `WORLD_ITEMS.PILE_MAX_SKIPS` (3) per ray, falling back to a claimed starter when nothing usable is behind; walls and range unchanged ([pile-targeting](../specs/pile-targeting.md) phase 1).

