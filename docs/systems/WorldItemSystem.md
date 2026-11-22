# WorldItemSystem

## Release handoff without the mid-air pause (2026-11-07)

The human reported (chat, 2026-11-07): "when I grab an item and then let go of it mid
air, it pauses in the air for a second and then falls directly down".

**Cause** (measured in Studio, 2026-11-07):
- On release the server unanchors the item and its fall starts at once.
- The client shows a part it doesn't own about 0.2 s late (Roblox's interpolation buffer);
  a live game adds half the ping.
- The client's predicted fall (`ReleasePresentationController` in
  [InteractionController](../../src/client/Controllers/InteractionController.luau)) stopped
  a fixed `RELEASE_PREDICTION_HANDOFF_SECONDS` (0.12) after the server's reply.
- So the item sat at the last predicted spot until the server's fall reached the client.
  Probe using the old steps: the prediction drew for 0.15 s, then the item froze for 0.19 s.
- The prediction also landed `DragClearanceRadius` above the ground. That is half the
  largest size, or more for corpses, so long items and corpses "landed" in mid-air.

**Writing to the real item doesn't work.** A first version kept drawing the prediction on
the real item until its replicated copy caught up. Two problems showed up:
- While a client writes a part it doesn't own, Roblox applies the server's poses to it only
  as occasional snapshots, about every 0.27 s, instead of every frame.
- A part whose server copy then sleeps can stay at a stale pose. A ragdoll limb ended 1.6
  studs from the server's.

**Fix: a local stand-in.**
- On release the client hides the real item locally (`LocalTransparencyModifier` on its
  parts and decals).
- It draws the predicted fall with an inert local copy, the stand-in, kept in the
  controller's `LocalInteractionPresentation` folder:
  - stripped: tags, attributes, scripts, sounds, prompts, the Animator, joints and
    constraints;
  - kept, inert: the Humanoid (state machine off, no displays), so clothing still draws;
  - moved to the stand-in: visual effects and labels (GUIs, emitters, beams, trails,
    lights, highlights, fire, smoke, sparkles). The real item's copies are switched off
    meanwhile and restored unless the server switched them on;
  - its parts are anchored, with collisions and queries off.
- Hover, aim, clicks and taps skip the hidden real item until the swap
  (`getDirectWorldItem`), so it can't be grabbed where it hangs.
- Nothing is written to the real item, so Roblox keeps replaying the server's copy smoothly
  underneath.
- Each frame the stand-in copies the real parts' poses, shifted onto the prediction, so a
  ragdoll's limbs move as the server's do.
- The prediction lands on the item's lowest point: half its world-aligned height, or the
  model's bounding-box bottom.

**Handoff** (`WorldItemReleaseRules.CanHandOff`):
- It waits at least `RELEASE_PREDICTION_HANDOFF_SECONDS` after the reply, and for the
  prediction to land.
- Then the real item must have been seen moving, and either come down within
  `RELEASE_PREDICTION_CATCH_UP_STUDS` (0.5) of the landing height, or stayed under
  `RELEASE_PREDICTION_REST_SPEED_STUDS_PER_SECOND` (1.5) for
  `RELEASE_PREDICTION_SETTLE_SECONDS` (0.1).
- An item never seen moving was set down at rest. It hands off
  `RELEASE_PREDICTION_STILL_SECONDS` (0.4) after the reply if it sits at the landing height,
  or after `RELEASE_PREDICTION_STILL_ANY_HEIGHT_SECONDS` (0.8) wherever it is (a ledge the
  prediction's single ray missed).
- An item the server keeps anchored (a refused release, or a machine that claims it) hands
  off at once.
- Grabbing another item doesn't cut a fall short. Only grabbing or resetting this item ends
  it early (`ClearFor`).
- The stand-in then blends onto the real item over `RELEASE_PREDICTION_BLEND_SECONDS`
  (0.15), following it through any bounce. Then it is destroyed and the real item is shown.
- `RELEASE_PREDICTION_MAX_SECONDS` (2) still caps the whole thing.
- This is client presentation only; the server still owns the item's physics.

**Checks:**
- [WorldItemReleaseRulesTests](../../src/server/Tests/WorldItemReleaseRulesTests.luau)
  cover the handoff rule and the blend curve. They run through
  [run-release-grace-tests.mjs](../../tools/bug-reports/run-release-grace-tests.mjs).
- Studio, 2026-11-07: the same logic, run on server-owned probes with a real network
  round trip. In every case nothing held in mid-air or rose by more than a small blend, and
  the real item ended within 0.001 studs of the server's pose.

  | Case | Lands | Hands off | Done |
  | --- | --- | --- | --- |
  | 2-stud cube, from 7 studs | 0.23 s | 0.42 s | 0.55 s |
  | 4 × 0.5 × 0.5 rod | 0.21 s | 0.39 s | 0.52 s |
  | Three-piece ball-socket ragdoll | 0.20 s | 0.38 s | 0.53 s |
  | Throw at 14 studs/s | 0.21 s | 0.38 s | 0.51 s |
  | Item the server keeps anchored | – | 0.15 s | 0.28 s |

- The client boots cleanly with the final code.
- Not checked:
  - a real grab and release through the controller in Studio: no loose item could be
    grabbed in the test runs;
  - touch carry, and live-server ping;
  - whether an outside Highlight or marker still draws on the hidden real item: the
    onboarding fuel Highlight in `AdaptiveGuidance`, the `TutorialGuidance` marker (verify);
  - if the server switches one of the item's effects off during the fall, the swap turns it
    back on (the client can't see a change from off to off);
  - dropping a second item within about half a second ends the first item's fall early;
  - a throw lands and sits still for about 0.2 s before the blend picks up the server's
    slide or bounce (left as is).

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

## Cinematic release keeps a dragged starter pickaxe (2026-11-14)

Discord bug report, 2026-11-10: "Pickaxe drops if you keep holding it then the last player
picks theirs up". In a two-player run, one player dragged their starter pickaxe instead of
picking it up. The other player's pickup opened the 30-second collection deadline, so First
Contact started without the first player's claim, and the cinematic set their dragged pickaxe
down on the floor.

- `ReleaseParticipantDragsForCinematic` still releases every participant's drag. When the
  released item is an `OpeningStarterPickaxe` of the starting pickaxe type, it then calls
  `LoadoutSystem.TryAcquireStarterPickaxe(owner)`. On success it runs the pickup callbacks
  and consumes the item, as `TryPickupLoadoutItem` does. A refused claim (already claimed,
  slot 1 full, not an original participant) leaves it on the ground as before.
- Dragging still never counts toward the First Contact gate (DESIGN.md, run opening).
- **Tests:** `node tools/bug-reports/run-release-grace-tests.mjs` (claimed, refused,
  non-opening pickaxe, other item).
- **(verify)** In a two-player Studio run, that the dragging player holds the pickaxe through
  the cinematic and can swing it when combat starts.

## Carried items follow you round the fabricator (2026-11-14)

Discord bug report, 2026-11-10 (PC): "Resources getting past the back of the fabricator get
TP'd back when having touch with the generator". A fuel item (a corpse in the video) dragged
round the back of the fabricator dropped back behind it on release and never fuelled the
generator.

- **Cause** (traced by a subagent, not confirmed in Studio):
  - `resolveDragClearance` sweeps each update from the item's last clear pose. Pressed
    against the fabricator, the server pose stopped moving, while the client kept drawing
    the item at the cursor.
  - The stuck-carry fallback (`ResolveCarrierPath`, see GrinderSystem.md, 2026-11-08) was
    refused, because the fabricator blocked the ray from the stuck item to the carrier.
  - The release dropped the item at the frozen pose, which doesn't overlap `FuelIntake`.
- **Fix, the carrier link:**
  - The record keeps `carrierAnchor` (the carrier's root at the last accepted update) and
    `carrierLinked`. `TryBeginDrag` links the carrier when nothing solid stands between the
    item and its root.
  - Each accepted update unlinks it if a solid-only ray from the previous anchor to the new
    root hits something, so stepping through a wall breaks it.
  - The fallback follows when the line from the stuck item to the carrier is clear (which
    also relinks it), or when the carrier is still linked. A carrier that walked round the
    fabricator pulls the item after it; a noclipped one doesn't.
  - "Stuck" now means the carry moved at most `WORLD_ITEMS.DRAG_STUCK_TOLERANCE_STUDS`
    (0.01), instead of exactly zero. Against a wall the sweep can creep by rounding error.
  - The carrier rays ignore the carried item itself: a rescued astronaut stays outside the
    WorldItems folder and its ragdoll is solid at grab time (review, 2026-11-14).
- **Tests:**
  - `node tools/onboarding/run-terrain-clearance-tests.mjs`: linked carrier past the wall,
    step through the wall, broken link stays broken, clear line relinks;
  - `node tools/onboarding/run-first-grab-tests.mjs`: a first grab links its carrier.
- **(verify)** In Studio: drag a fuel item round the back of the fabricator to the intake
  and release it; it should fuel. Also check that a carry can't be pulled through a wall.
  A scripted Studio carry (2026-11-15) did not get that far: fast-mode raids every few
  seconds released the drag, and the real client ended scripted drags unless the mouse
  hold registered. Do it by hand.

## Field items (2026-11-17)

- `WorldItemAction.Use` now offers the item to a field-item handler first
  (`RegisterFieldItemHandler`, registered by [FieldItemSystem](FieldItemSystem.md)). The handler
  says whether the item is one of its own; if not, the request goes on to `TryUseUpgradeItem` as
  before. The packet's existing `position` field carries the Flare's aim point.
- `ConsumeNearbyWorldItem`'s checks moved into a shared local, `resolveNearbyUse`, with the same
  behaviour. New `CanUseNearbyWorldItem(player, item, itemType, revision, requireHeld)` runs them
  without spending the item (the reusable Scanner, and checks before a Flare or Med Gel is
  committed); `requireHeld` accepts only an item the player is carrying.
  [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau)
- Client: `InteractionController` shows **Use** for a carried Flare, Med Gel or Scanner and keeps
  the Drop Item button for it. Its three helpers are table fields, not locals, because the file's
  top level is at Luau's 200-local limit.
- Spec: [exploration-content](../specs/exploration-content.md).

## Chunks bigger than fragments (2026-11-21)

- **Asked** (human, chat): "can you make chunks bigger than fragments?"
- **Why they weren't:** the authored metal templates in `ServerStorage.Assets.Resources` make the
  chunk (2.03 x 0.47 x 1.01) smaller than the fragment (1.72 x 0.76 x 1.09), for every metal.
  Crystal chunks (2.44 x 1.54 x 2.04) were already bigger than their fragments.
- **Change:** `MINING.PICKUP_SCALE` (by category and form: metal chunks 1.6, everything else 1).
  `validateResourcePickupDefinitions` stores each pickup's scale (a missing or bad value fails
  validation), and `ItemModelFactory.CreateResourcePickup` scales the clone with `Model:ScaleTo`,
  collider included, before welding. The templates are untouched, so a stored and restored pickup
  is scaled once from the template again.
- **Checked in Studio:** the factory made an iron chunk 3.24 x 0.75 x 1.61 beside the fragment's
  1.72 x 0.76 x 1.09; `ItemModelFactoryTests` passed; the server started with no validation error.
  A pickup spawned through the running `WorldItemSystem` was not caught (no debug command dropped
  ore in that session) (verify in the next playtest: break a metal node and compare).

## Crew coal is storable (2026-11-22)

`IsStorableItem` no longer refuses `OpeningRequiredCoal` while bracelet demand is unfunded (required
corpses, `OpeningRequiredFuel`, still can't be stored). `snapshotStoredItem` gives crew coal a copy
of its stored entry with `openingCoalDropId`, leaving the record's shared entry alone. `GetFuelValue`
still refuses crew coal on the ground while demand is unfunded. See
[OpeningCoalSystem](OpeningCoalSystem.md#crew-coal-in-a-bracelet-2026-11-22) and
[bracelet-crew-coal](../specs/bracelet-crew-coal.md).
