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

## Tests

- [ShopRulesTests](../../src/server/Tests/ShopRulesTests.luau) (371 cases) and
  [ShopReceiptsTests](../../src/server/Tests/ShopReceiptsTests.luau) (50) are
  in the default list of `tools/expedition-integration/run-rules-tests.mjs`.
- The class-shop profile suite (`node tools/class-shop/run-profile-tests.mjs all`)
  checks the shop save markers against the fake ProfileStore.

## Known issues

- No product or pass exists yet: every id is 0. The human creates them on the
  Creator Dashboard; then the ids go into `ShopConfig`.
- Not yet checked in Studio:
  - a test purchase end to end;
  - a coin award with passes in a run;
  - the bracelet slot on a rejoin.
- `ShopCodes` holds placeholder launch codes (`RELEASE`, `MOON`) until the
  human picks the real ones.
