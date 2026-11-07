# Lobby class shop

## Purpose

Own the lobby class specialist flow: inspect classes, unlock/equip a class, and refresh personal stock with server-confirmed saving. [ClassShopSystem](../../src/lobby/server/Systems/ClassShopSystem.luau) owns transactions; [ClassMenuController](../../src/lobby/client/Controllers/ClassMenuController.luau) owns the authored scene and camera. Related references: [CLASS_INTEGRATION](../CLASS_INTEGRATION.md), [LOBBY_CLASS_UI_VERIFICATION](../LOBBY_CLASS_UI_VERIFICATION.md), and [CLASS_MENU_FLOW_VERIFICATION](../CLASS_MENU_FLOW_VERIFICATION.md).

## Code

- [ClassShopSystem](../../src/lobby/server/Systems/ClassShopSystem.luau): priority 20; links client sessions, validates NPC proximity, refreshes expired stock, and presents confirmed snapshots while a mutation saves.
- [ClassShopController](../../src/lobby/client/Controllers/ClassShopController.luau): request correlation, sequence ordering, stock expiry, retry sync, and copied presentation snapshots.
- [ClassMenuController](../../src/lobby/client/Controllers/ClassMenuController.luau): opening/closing lifecycle, NPC camera fitting, mouse-wheel/touch-pinch zoom, movement suppression, and cleanup on camera/character/focus changes. The camera frames the NPC from its front (facing, raised by `CAMERA_ELEVATION_DEGREES`), waist-up, with a visibility check that ignores transparent parts; the local character and its best-day tag are hidden while open. Motion follows [specs/class-shop-camera-and-motion.md](../specs/class-shop-camera-and-motion.md), with values in `ClassMenuConfig.MOTION`. On close it restores the cursor through `GetRestoredMouseState`: `Default` unless the snapshot was first-person `LockCenter`, so a right-click camera drag in progress when the shop opened can't leave the cursor locked (QA I12, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- [ClassMenuView](../../src/lobby/client/UI/ClassMenuView.luau) binds authored UI; [ClassMenuReveal](../../src/lobby/client/UI/ClassMenuReveal.luau) handles reveal/feedback and reduced motion. [ClassRules](../../src/shared/Modules/ClassRules.luau) and [ClassStockRules](../../src/shared/Modules/ClassStockRules.luau) implement profile mutations and stock rolls through [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau).
- Test sources: [ClassMenuFlowTests](../../src/lobby/client/Tests/ClassMenuFlowTests.luau) and [ClassShopViewTests](../../src/lobby/client/Tests/ClassShopViewTests.luau).

## Remotes and data

[ClassNetwork](../../src/shared/Modules/ClassNetwork.luau) defines `ClassCommand {action, requestId, classId, expectedRevision, shopOpen}` and `ClassSnapshot` (ownership/equipped class, balance, revision/sequence, stock/reset time, busy/result fields). The [server](../../src/lobby/server/Systems/ClassShopSystem.luau) checks request shapes, uint32 fields, bounded class IDs, cooldowns, profile identity/readiness, queue/travel locks, alive character, and distance to the original enabled NPC prompt; [ClassRules](../../src/shared/Modules/ClassRules.luau) checks revision, ownership, price, stock, and action eligibility. Lucky reroll is Studio-only.

The [server](../../src/lobby/server/Systems/ClassShopSystem.luau) keeps the prior confirmed presentation while `ConfirmClassRevision` retries; [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) persists `Classes`, `ClassShop`, and StarDust. The [client](../../src/lobby/client/Controllers/ClassShopController.luau) preserves the pending request across timeouts and recovers via Sync. Queueing is blocked by the mutation attribute; see [LobbyPartyQueueSystem](LobbyPartyQueueSystem.md).

## Config

`GameConfig.CLASSES` is [ClassConfig](../../src/shared/Config/ClassConfig.luau): class definitions/order/costs/modifiers, attributes, stock odds/reset interval, reroll cost, command/sync/save/client retry timings. `LOBBY_CLASSES` is [ClassMenuConfig](../../src/shared/Config/ClassMenuConfig.luau): NPC/prompt/UI names, proximity tolerance, camera/zoom/parallax, keys, and animation/layout settings. The [server](../../src/lobby/server/Systems/ClassShopSystem.luau) also reads `LOBBY_QUEUE.ZONE_INDEX_ATTRIBUTE_NAME`; the [menu controller](../../src/lobby/client/Controllers/ClassMenuController.luau) reads queue-selection and foundation-HUD names from [GameConfig](../../src/shared/Config/GameConfig.luau).

## Recruit's "No perks" line (2026-11-05)

Release list item 4. The Perks panel was empty for the default class (Recruit),
because `ClassMenuView.details()` skipped perk rows for `DEFAULT_CLASS_ID`. The
human picked option D, plain text, from four Studio mock-ups (chat, 2026-11-05).
- **What it shows:** one `No perks` line (`ClassMenuConfig.NO_PERKS_TEXT`).
- **How it's built:** it's a clone of the authored `PlusH` perk row with its
  background image and `Icon` hidden and its `T` label centred. So it keeps the
  row's font, size, dark text color and place in the list. It's tagged
  `PerkKind = "None"` and cleaned up like other perk rows.
- **Unchanged:** the Recruit's benefits and drawbacks strings in `ClassConfig`
  still aren't shown.
- **Tests:** `ClassShopViewTests` (217 cases offline) checks the single row, its
  hidden art, and a Salvager → Recruit round trip after the details fade. The
  offline fixture's `PlusH` and `MinH` are now ImageLabels with an `Icon`, like the
  authored rows.
- **Studio:**
  - In a lobby Play, the shop opened on Recruit showing `No perks`, centred.
  - Salvager showed its two rows, and back on Recruit the row was rebuilt with its
    art hidden.
  - Nothing logged from the menu.
  - Phone is (verify).

Sources: [view](../../src/lobby/client/UI/ClassMenuView.luau),
[config](../../src/shared/Config/ClassMenuConfig.luau),
[tests](../../src/lobby/client/Tests/ClassShopViewTests.luau).

## Known issues

- No Coins shop exists yet, so the coin icon shows `UI.COIN_SHOP_UNAVAILABLE_TEXT` ("Coin packs coming soon") with feedback motion. It sends no shop action and doesn't count as balance feedback. Sources: [view](../../src/lobby/client/UI/ClassMenuView.luau), [tests](../../src/lobby/client/Tests/ClassShopViewTests.luau).
- (verify) Authored NPC, camera marker, prompt, and `ClassUI` hierarchy must match the [controller](../../src/lobby/client/Controllers/ClassMenuController.luau) and [view](../../src/lobby/client/UI/ClassMenuView.luau). Verify mobile pinch bounds, closing during save, and midnight rollover in the target lobby.
- Test files are documented as available coverage, not results from this pass. Older verification documents may predate the current stock/save path.
- (verify) The class prompt did not appear while zoomed fully into first person in a 2026-10-17 lobby playtest; third person works. Cause not investigated ([qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

## Six classes on sale (2026-11-07)

Step 1 of the [lobby shop build](../specs/lobby-shop.md#build-order). Medic,
Scout, Engineer and Security joined Recruit and Salvager in `SHOP_ORDER`,
cheapest first ([ClassConfig](../../src/shared/Config/ClassConfig.luau)).
- **Odds** (`STOCK_ODDS`, normal / Lucky): Medic and Scout 35% / 75%,
  Engineer and Security 25% / 60%. Salvager is unchanged at 50% / 90%, and
  Recruit is always in stock. Approved with the spec (chat, 2026-11-07).
- **Perk lines:** the four classes gained `benefits` and `drawbacks`, written
  from their descriptions, so their Perks panel isn't empty.
- **Saved stock:** `ClassStockRules.Normalize` used to reset any stock that
  lacked a `SHOP_ORDER` id. That would have reset everyone's stock on release
  day and lost any reroll paid for that day. Now a missing id counts as out of
  stock until the next roll (midnight or a reroll), and `Day` and `RollSerial`
  are kept. A missing or false Recruit, or a non-boolean entry, still resets.
- **Former hidden owners:** a player who already owned and had equipped Medic
  (a hidden legacy class until now) gets it back as their equipped class.
- **Tests:** the stock, route and expedition rule tests, the class-shop
  profile suite and `ClassShopViewTests` were updated for six classes. New
  cases cover a saved two-class stock, dropped unknown ids, one row and one
  odds row per class, and a benefit and a drawback for every paid class. A
  roll now takes five random draws, so the profile suite's draw counter
  counts whole rolls.
- **Release:** publish the lobby and game places together. An old game server
  that loads a profile strips the new classes from the saved stock, so they'd
  read as out of stock until the next roll.
- **Not yet checked in Studio:** the class list and odds panel scrolling with
  six rows on a phone. Medic healing is still marked (verify) in
  [ClassSystem](ClassSystem.md); selling Medic makes that a release check.
