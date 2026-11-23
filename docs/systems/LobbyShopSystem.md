# Lobby shop

## Purpose

Sell coins, Lucky Rerolls and game passes for Robux in the lobby, deliver
every purchase exactly once, and redeem promo codes. Spec:
[lobby-shop](../specs/lobby-shop.md). This note covers the server side; the
screen (`StarterGui.ShopUI` and its controller) is a later build step.

## Code

- [ShopConfig](../../src/shared/Config/ShopConfig.luau) (`GameConfig.SHOP`):
  - the 13 developer products and 3 passes, with contents, base prices, burst
    and ribbon text, and uploaded icon ids;
  - the deal pool and display orders;
  - the 75-coin Lucky conversion, limits and retry timings;
  - `ART` image ids.
  An id of 0 hides a product or pass until it exists.
- [ShopRules](../../src/shared/Modules/ShopRules.luau): pure rules.
  - `Normalize` for the saved `Shop` table.
  - `ApplyProduct` and `RedeemCode`: grants with the restricted-region
    conversion, returning what actually landed.
  - `SpendLuckyReroll`, refused where restricted.
  - Deal of the day: `GetDealKey`, `day % 4`, so two days in a row never repeat.
  - `GetCoinMultiplier` and `ApplyCoinMultiplier`: per award, rounded down for
    pass owners; with no pass the award is paid as is.
  - `SavedHasReceipt` and `SavedHasCode`: the save-marker checks.
- [UtcDay](../../src/shared/Modules/UtcDay.luau): the midnight-UTC day shared
  with the class stock and the later Daily Rewards.
- [ShopNetwork](../../src/shared/Modules/ShopNetwork.luau): ByteNet namespace
  `HundredDaysMoonShop` with `ShopRequest`, `ShopSnapshot` and `ShopResult`.
  Lobby only. The game-place client must not require it, or it waits forever
  for a namespace no server there defines.
- Server-only, in both places ([src/server-shared/Shop](../../src/server-shared/Shop)):
  - [ShopReceipts](../../src/server-shared/Shop/ShopReceipts.luau): the single
    `ProcessReceipt`. Its dependencies are passed in, so it can be tested
    offline.
  - [ShopPolicy](../../src/server-shared/Shop/ShopPolicy.luau):
    `ArePaidRandomItemsRestricted` per player. A player counts as restricted
    until the check answers, and if it fails.
  - [PassOwnership](../../src/server-shared/Shop/PassOwnership.luau): pass
    ownership per userId, `ShopPass_*` player attributes, and a background
    retry. It trusts the server-side `PromptGamePassPurchaseFinished` for the
    session. The game place keeps ownership after a player leaves; the lobby
    clears it.
  - [ShopCodes](../../src/server-shared/Shop/ShopCodes.luau): the promo code
    list. It's server-only, so codes can't be read before they're announced.
- Lobby [ShopSystem](../../src/lobby/server/Systems/ShopSystem.luau)
  (Priority 15):
  - starts the three services;
  - sends `ShopSnapshot` on every profile publish, policy answer and pass
    change;
  - handles Sync and Redeem.
  `ShopConfig.ENABLED` gates only requests and the screen; receipts always run.
- Game place [ShopReceiptSystem](../../src/server/Systems/ShopReceiptSystem.luau)
  (Priority 2) starts the same three services. A purchase that reaches a run
  server is still delivered.
- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau):
  - the `Shop` profile table (added by `Reconcile`, cleaned by `normalizeData`);
  - `UpdateShop`;
  - the `ShopReceipt:<PurchaseId>` and `ShopCode:<CODE>` save markers.

## Receipts

A receipt is reported granted only once a save holding its PurchaseId is
confirmed. Each grant has its own marker, so a retry can tell three cases
apart:
- **Saved:** the grant is in the last save, so it's reported granted.
- **Applied but unsaved:** the grant is in memory only, so it's saved again,
  never granted again. This check runs before the product lookup.
- **Not applied:** the grant is applied, published, saved and confirmed, then
  the `onGrant` toast is sent.

A grant cut by a balance ceiling is reported. Overlapping calls, a save that
lands after its confirmation timed out, an error after the grant, a removed
product, and a server lost before saving are all covered by
[ShopReceiptsTests](../../src/server/Tests/ShopReceiptsTests.luau).

### Callbacks on a retry (2026-11-21)

The follow-up callbacks (`onGrant`, `onGiftSent`, `onGiftReturned`) carry the
buyer's notice and the analytics `Shop` funnel's step 2
(`ShopSystem.OnPurchaseGranted`). They now fire exactly once per receipt, after
a confirmed save, including on Roblox's retry after a confirm timed out (user's
choice, relayed from the analytics session: "In-memory map, both").
- **Why a server-side table:** the saved receipt can't say whether a gift was
  sent or returned. `RecordGiftSent` and `ReturnGift` both just add the
  PurchaseId to `ReceiptIds` and clear `SendingGifts[id]`.
- **How:** `ShopReceipts.Start` keeps `unannounced`, PurchaseId → the grant
  that landed, the gift's recipient, or the returned gift's outcome. It's
  written as soon as the receipt is applied. After a confirmed save, the call
  that announces takes the entry and fires its callback: the normal path,
  `confirmEarlier` (save not landed yet), or the `hasSavedMarker` early return
  (the timed-out save landed late). An entry is taken before its callback
  runs, so overlapping calls for one receipt fire it once (before, a product
  could fire `onGrant` twice).
- **Why per server is enough:** ProfileStore sets `LastSavedData` from the
  loaded data, so a profile loaded anywhere else already has the receipt saved.
  Only the server that applied a receipt can reach `confirmEarlier` for it.
- **Never twice:** the table only decides whether a callback still has to
  fire. The receipt record is still the only guard on granting and sending.
  No saved data changed.
- **Lost notices:** entries are dropped on `PlayerRemoving`
  (`ShopReceipts.ForgetPlayer`). They're never written for a buyer who left
  while the receipt was yielding, because that cleanup has already run. A
  receipt whose buyer left, or whose server closed before the retry, is
  confirmed with no notice and no funnel step 2. Nothing is granted twice.
- **When the retry comes (verify):** Roblox's docs say a `NotProcessedYet`
  receipt is retried only when the buyer rejoins a server or starts another
  developer product purchase. There's no timed retry (creator-docs
  `MarketplaceService` ProcessReceipt and the developer-products guide, read
  2026-11-21 through a summarizing fetch). So a timed-out confirm is announced
  at the buyer's next purchase in the same server, and never after a rejoin.
  A buyer who stays and buys nothing more still gets no notice, as before.
  Possible follow-up, not built: keep watching after a timeout and announce
  when the save lands.
- The notice reports what this server applied, not the config, so
  `testRemovedProduct` now expects it.
- **Review** (a fresh Claude subagent): no blockers. Fixed: an entry written
  after its buyer left was never cleared. Tests added for a capped grant's
  retry notice, a callback that throws, a late save found in a new server,
  and a gift overlap that runs both calls through the send path.

## Codes

- **Rate limits:** a 1 s cooldown, at most 5 tries per 60 s, and one redeem
  in flight at a time.
- **Region check pending:** answers `NotReady` without using a try, so a
  Lucky reward isn't wrongly turned into coins.
- **Code redeemed but unsaved:** a repeat answers as the original would have,
  once its save confirms.
- **Limits:** used codes are never dropped when a profile loads. New redeems
  stop at 200 codes.

## Remotes and data

See the spec's [Remotes](../specs/lobby-shop.md#remotes) and
[Data saved](../specs/lobby-shop.md#data-saved).

## Game place pass effects

- **2x Coins and VIP:** `RunSessionSystem.AwardPendingStarDust` scales each
  participant's share through `RunSessionSystem.GetStarDustShare`, using the
  per-userId multiplier. A 25-coin rescue pays 25, 27, 50 or 55.
  - The rescue toast names each player's own share
    (`RunCurrencySystem.GetPartyShare` in
    [RescueSystem](../../src/server/Systems/RescueSystem.luau)).
  - An award that lands before that player's pass check finishes pays x1 and
    isn't topped up later. Runs start after the opening, so this should be
    rare; add a catch-up only if playtests show it (verify).
- **+1 Bracelet Slot:** `SackSystem`'s `getLoadoutStorageCapacity` adds the
  slot. All three places that size a sack from the loadout go through it;
  `SackSystem.SetCapacity`, a raw override with no callers, skips it.
  - It resizes when a pass check finishes or a pass is bought.
  - A rejoin restore now needs only the items to fit, not an exact capacity
    match.

## Lobby client (2026-11-07)

- [ShopUI](../../tools/ui/build-shop-ui.luau): built in the lobby place's
  StarterGui from the approved Figma draft by the builder script, through the
  Studio MCP in Edit mode. The coin `+` is a transparent 44 px `PlusB` around a
  15 px `Icon`, for touch.
- [ShopController](../../src/lobby/client/Controllers/ShopController.luau):
  - **Opening:** through [ShopLink](../../src/lobby/client/Modules/ShopLink.luau).
    It registers only once ShopUI is bound and `ShopConfig.ENABLED` is on, so
    `ShopLink.Open` returns false when there's no shop to show. An open
    waits up to `PENDING_OPEN_SECONDS` for the class menu or party picker to
    finish closing.
  - **Closing:** `CloseB`, gamepad B (ContextActionService, bound only while
    open), or either blocking attribute turning on.
  - **Prices:** `GetProductInfoAsync` once per item per session. A failed
    read hides the item.
  - **Buying:** one Roblox prompt at a time. The button shows `...` until the
    prompt closes, then `Delivering...` until the grant arrives
    (`DELIVERY_TIMEOUT_SECONDS`, then "Your purchase will arrive shortly").
    A prompt that never reports back frees its button after
    `PROMPT_TIMEOUT_SECONDS`.
  - **Balance:** the receipt publishes the new balance before its grant
    result, so the header holds the old value and counts up when the result
    lands.
  - **Codes:** a late answer after the on-screen timeout is still shown.
  - **Alert:** `ShopLink.SetAlert` carries the LobbyHUD Shop button's "!".
    With `ShopUIConfig.UI.HUD_ALERT_ALWAYS` (true since 2026-11-08, human:
    "permanently on the shop") it's always on; false brings back the Featured
    rule. The shop's own Featured, Starter and Deal alerts are unchanged.
  - **Starter Pack once bought (2026-11-08):** the card stays, with a
    disabled PURCHASED button (`COPY.STARTER_PURCHASED`), no Robux icon, no
    sweep and no "!". `ShopPresentation` marks it `owned` and skips the price
    lookup, so it shows even when the price can't be read. Gifting it still
    works.
- [ShopView](../../src/lobby/client/UI/ShopView.luau) binds the tree by name
  and draws a [ShopPresentation](../../src/shared/Modules/ShopPresentation.luau)
  model. [ShopMotion](../../src/lobby/client/UI/ShopMotion.luau) tracks the
  Motion-table tweens so a page switch or close stops them all; reduced motion
  (`ReducedHudMotion`) shows end states only.
- [ShopUIConfig](../../src/shared/Config/ShopUIConfig.luau): GUI names,
  timings, motion values and every player-facing string.
- **Studio only:**
  - `STUDIO_PREVIEW_UNSET` shows items whose id is still 0 at their base
    price; Buy shows "Not on sale yet".
  - The `StudioShopOpen` player attribute opens the shop on a page.
- **Changed from the spec's Motion table:**
  - #9: only the two featured cards rise in. Pack cards sit in a
    UIListLayout, which owns their position, so they appear in place.
  - #12: the panels scale in and out but don't fade, which would need a
    CanvasGroup around the artist's tree.

## Gifting, server side (2026-11-07)

Spec: [lobby-shop-gifting](../specs/lobby-shop-gifting.md). The client is
below ("Gifting, client").
- **Rules** ([ShopRules](../../src/shared/Modules/ShopRules.luau)): intents
  (`SetPendingGift`, `ClearPendingGift`), binding a receipt to its recipient
  (`BindGift`), `CanReceiveGift`, `ApplyGift` (the recipient, once per gift
  id), `ReturnGift` (the buyer, when no intent was saved) and the notices.
  New saved fields: `PendingGift`, `SendingGifts`, `GiftIds`, `GiftedPasses`,
  `GiftNotices`.
- **Receipts** ([ShopReceipts](../../src/server-shared/Shop/ShopReceipts.luau)
  `HandleGift`): bind and save, send the message, record and save. A retry
  goes to the bound recipient whatever its age.
- **Delivery** ([ShopGifts](../../src/server-shared/Shop/ShopGifts.luau)):
  a ProfileStore message through `PlayerDataService.MessageShopGiftAsync`;
  a recipient in this server also gets it at once. `PlayerDataService.OnProfileMessage`
  lets the shop own its message kind.
- **Gifted passes:** `PassOwnership` reads `Shop.GiftedPasses` on every
  profile publish, in both places.
- **Lobby** ([ShopSystem](../../src/lobby/server/Systems/ShopSystem.luau)):
  `ShopRequest` action `Intent` and the `GiftResult` packet; one gift on its
  way at a time; notices after the client's first Sync.
- **Ids:** `ShopConfig.GIFT_PRODUCTS` are all 0 until the human creates the
  12 "Gift:" products.

## Gifting, client (2026-11-07)

Built from the approved Figma draft (human, chat, 2026-11-07: "Approve the
design").
- **Tree** ([build-shop-ui](../../tools/ui/build-shop-ui.luau)): `GiftB` on
  `StarterH` and the coin, pass and Lucky templates; `ShopF.GiftH` (the dim and
  the `GiftF` picker: `ItemH`, `ListH` with `PlayerTemplateH`, `EmptyT`,
  `StatusT`, `ConfirmH` with `LineH` and `SendB`); and a separate
  `ShopNoticeUI.NoticeH` for notices with the shop closed.
- **[ShopView](../../src/lobby/client/UI/ShopView.luau):** shows a card's Gift
  button when `ShopPresentation` says it's giftable (a "Gift:" id, or the
  Studio preview); without it, Buy moves back into place. The picker's rows,
  confirm line and status. GiftH is optional, so an older ShopUI keeps
  working without gifting.
- **[ShopController](../../src/lobby/client/Controllers/ShopController.luau):**
  Gift → picker (players in the server, headshots, pass owners greyed from
  their attributes) → SEND GIFT → `Intent` → `Ready` → Roblox's prompt for
  the "Gift:" product → "Sending your gift..." → `Sent` ("Gift sent to X!").
  Refusals show in the picker; a late `Ready` still opens the prompt; the
  prompt frees itself after `PROMPT_TIMEOUT_SECONDS`.
- **Notices** queue in `ShopNoticeUI`, one after another, and wait for the
  screen at join, so gifts received while away aren't lost.
- **Purchase race:** a grant (or a gift's `Sent`) can arrive while Roblox's
  success screen is still up; the prompt-closed event then starts no
  "Delivering..." wait. This also fixed the same race for normal purchases.
- **Studio (2026-11-07):** the gift icon is uploaded (`ShopConfig.ART.GIFT`,
  `rbxassetid://119602194634605`, from `assets/ui/icons/shop/png/Gift.png`).
  ShopUI was rebuilt in the lobby place with the builder, adding
  ShopNoticeUI, and the picker, pass cards and coin cards were screenshotted
  against the Figma draft. Not yet played: a real gift needs the "Gift:"
  products and two players (Test > Clients and Servers).

## Tests

- [ShopRulesTests](../../src/server/Tests/ShopRulesTests.luau) (371 cases),
  [ShopReceiptsTests](../../src/server/Tests/ShopReceiptsTests.luau) (158, 2026-11-21) and
  [ShopPresentationTests](../../src/server/Tests/ShopPresentationTests.luau)
  (36) are in the default list of
  `tools/expedition-integration/run-rules-tests.mjs`.
- The spec's offline GUI harness (`tools/hud/run-shop-tests.mjs`) isn't
  written; the human is playtesting the screen instead (chat, 2026-11-07).
- The class-shop profile suite (`node tools/class-shop/run-profile-tests.mjs all`)
  checks the shop save markers against the fake ProfileStore.

## Known issues

- **Developer products:** all 13 are created, and their ids are in `ShopConfig`
  (human's Creator Dashboard list, chat, 2026-11-07).
  - Each id was matched by dashboard name to its catalog entry, and every dashboard price
    equals its `basePrice`.
  - In lobby Studio Play, `MarketplaceService:GetProductInfo` returned the expected name
    and price for each id, and the Coin Packs page showed live prices.
- **Game passes:** all three are created, and their ids are in `ShopConfig` (chat,
  2026-11-07): 2x Coins 2075145916, VIP 2076093885 and +1 Bracelet Slot 2075325863.
  - Roblox's public game-pass API returned the matching name and price for each (349,
    249 and 199, equal to `basePrice`), all for sale.
  - **(verify)** In Studio Play: the Passes page with live prices, and ownership checks
    with the real ids. Not run, because the lobby Studio was busy with the gifting build.
- **Test gap:** every product and pass now has an id, so `ShopPresentationTests` no longer
  exercises the "id 0 hides the item / Studio shows its base price" path against the
  live catalog. That path passed with an id temporarily set to 0 (2026-11-07).
  `ShopPresentation` reads `ShopConfig` directly, so covering it permanently needs a
  test seam.
- **Dashboard thumbnails:** "Cargo Pod" and "ISS Shipment" had no image on the dashboard
  list (2026-11-07). That's the image Roblox's purchase prompt shows. The shop's own card
  icons are separate.
- Not yet checked in Studio:
  - the shop screen itself (the human's playtest, 2026-11-07);
  - a test purchase end to end;
  - a coin award with passes in a run;
  - the bracelet slot on a rejoin.
- `ShopCodes` holds placeholder launch codes (`RELEASE`, `MOON`) until the
  human picks the real ones.

## Shop size on open and one panel at a time (QA hotfix 8, 2026-11-23)

- **Bugs** ([hotfix-prompts](../decisions/hotfix-prompts.md) item 8): the shop opened small and
  then grew to cover the screen (4 testers); the Index didn't close other panels, so it overlapped
  Daily Rewards and Quests (2 testers).
- **Size cause:** `ShopController.applyFit` ran while the shop ScreenGui was still disabled, when it
  can read 0×0, so it returned and the shop opened at a stale fit; the real fit then arrived and
  `ShopView.SetFit` wrote `Scale` straight over the running open tween. **Fix:** with no gui size the
  fit uses the camera viewport (minus the GUI inset when the gui doesn't ignore it), and `SetFit`
  eases to a new fit while open (`ShopUIConfig.UI.REFIT_SECONDS`, `FIT_EPSILON`). The designed size
  (94 % of the safe area, at most 1400 px) is unchanged.
- **Panels:** new [LobbyPanels](../../src/lobby/client/Modules/LobbyPanels.luau) registry. Shop,
  Index, Daily Rewards, Quests and Settings register their close and call `Opening(name)` as they
  open, replacing the hand-wired pairwise closes; Daily's auto-open also waits while
  `LobbyIndexOpen` is set (`DailyRewardConfig` `BLOCKING_ATTRIBUTES`). Quests now also closes the
  shop, Index and Settings when it opens. The class menu isn't a registered panel (the shop already
  waits for it).
- **Checks:** IndexControllerTests (238, plus "opening the index closes the other panels"), shop,
  quest and daily suites, class-shop controller and profile runners, luau-lsp clean. Quick review: no
  certain bugs; the inset note was applied. **Not verified:** in a lobby Play session on PC, phone
  and tablet.
