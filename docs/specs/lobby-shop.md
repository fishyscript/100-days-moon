# Lobby Shop

Status: approved 2026-11-07 (chat, "your recommendations look good").
The sections and prices were agreed in chat the same day ("Yes those
numbers are great"). A fresh Claude reviewer checked the draft against the
code, and its fixes are folded in (see [Review](#review-2026-11-07)). The
open questions are answered in [Answers](#answers-2026-11-07).

## Goal

Give the lobby a Robux shop so players can buy coins for classes, Lucky
Rerolls for the class stock, and permanent game passes, and can redeem
promo codes. The `LobbyHUD` Shop button and the `+` beside the coin count
already exist, but nothing opens yet (Studio `StarterGui.LobbyHUD`,
2026-11-07).

The Daily Deal also sets up the later Daily Rewards screen. Players who
come back for their daily reward should see the day's deal too (human,
chat, 2026-11-07). Both use the same midnight-UTC day, which is when the
class stock already resets.

## Decisions (chat, 2026-11-07)

| # | Question | Answer |
|---|----------|--------|
| 1 | Sections | Featured, Coin Packs, Game Passes, Lucky Rerolls and Codes. |
| 2 | Featured | A one-time Starter Pack and a Daily Deal that changes at midnight UTC. |
| 3 | Coin packs | Five tiers from 49 to 999 R$ (see [Coin Packs](#coin-packs)). |
| 4 | Game passes | 2x Coins, VIP and +1 Bracelet Slot. The Plasma Rifle pass waits until that weapon exists. |
| 5 | Lucky Rerolls | Three pack sizes. They power the class shop's Lucky button, which says COMING SOON today. |
| 6 | Codes | Yes: a redeem box with coin or Lucky Reroll rewards. |
| 7 | Prices | As listed below (base prices; see [Prices shown](#prices-shown)). |
| 8 | Daily Rewards link | The later Daily Rewards screen links to the day's deal (not built here). |
| 9 | Design route | Spec, then Figma frames, then the human's approval, then the build ([figma-workflow](../ui/figma-workflow.md)). |

## What exists today

- **Coins** are saved as `Currencies.StarDust`
  ([ProfileTemplate.luau:75-111](../../src/server-shared/Data/ProfileTemplate.luau)).
  Players earn them from rescues (25 each, `GameConfig.RESCUE.REWARD_STARDUST`)
  and supply caches (15, 30 or 50, [CacheCatalog:54,72,92](../../src/shared/Config/CacheCatalog.luau)).
  (Since 2026-11-22: 15 and 8 / 15 / 25, see [economy-rebalance](economy-rebalance.md).)
  There's also a one-time 50-coin tutorial reward. A good run earns
  roughly 100-250 coins (verify by play).
- **Classes** cost 100 (Salvager), 750 (Medic, Scout) and 900 (Engineer,
  Security), 3,400 in all ([ClassConfig:83-161](../../src/shared/Config/ClassConfig.luau)).
  Only Recruit and Salvager are on sale: `SHOP_ORDER` (:173). See
  [Before the shop](#before-the-shop-four-more-classes-on-sale).
- **Class stock** is rolled per player per UTC day,
  `floor(os.time() / 86400)` ([ClassStockRules:14-19](../../src/shared/Modules/ClassStockRules.luau)).
  Each class is in stock on its own chance (`STOCK_ODDS`, ClassConfig:187-190).
  A normal reroll costs 25 coins (:186). A Lucky reroll is free and works
  only in Studio ([ClassShopSystem:88,141,227](../../src/lobby/server/Systems/ClassShopSystem.luau)).
  Published clients see a disabled COMING SOON button
  ([ClassMenuView:247,252](../../src/lobby/client/UI/ClassMenuView.luau)).
- **Odds panel:** `ClassUI.OddsF` has eight `ChanceH` rows, each with
  `ClassNameT` and `ChanceT` (Studio, 2026-11-07).
- **No monetization code exists.** `src/` has no `MarketplaceService`,
  `ProcessReceipt`, `UserOwnsGamePassAsync` or `PolicyService` call.
- **Saving:** a new top-level profile table is added by
  `profile:Reconcile()`
  ([PlayerDataService:869](../../src/server-shared/Data/PlayerDataService.luau))
  and cleaned by `normalizeData` (:160-278) without a `SchemaVersion` bump,
  as `Index` was (ProfileTemplate:59). `SaveAndConfirm(player, marker)`
  (:698-717) waits for a save that contains a marker. Each kind of marker
  is checked against `LastSavedData` in its own branch, for example `Grant:`
  (:615-616) and `IndexRevision:` (:661-669). An unknown prefix falls
  through to the settlement-ledger check and is never true (:676).
- **Both places load profiles.** `PlayerDataService` lives in
  `src/server-shared`, which both `default.project.json` and
  `lobby.project.json` map to `ServerShared`.
- **LobbyHUD** is authored in Studio and isn't in `lobby.project.json`. It has
  `SideButtons.ShopBH.Button` and `CurrencyH.Holder.IconB` (the `+`), plus
  `CoinsValueT` (Studio, 2026-11-07). Its buttons are being wired by
  `LobbyHUDController`, which another session owns at the moment.

## Catalog

The base prices are what gets entered on the Creator Dashboard.

### Featured

The tab opens first from the Shop button.

| Key | Contents | Price | Rule |
|-----|----------|-------|------|
| `StarterPack` | 750 coins + 3 Lucky Rerolls | 99 R$ | Shown until bought, once per player. It's worth about 3x its price (750 coins alone is the 249 R$ pack). |
| Daily Deal | Today's deal from the pool below | 49 or 99 R$ | One deal per UTC day, the same for everyone. It can be bought once that day. |

Deal pool, in rotation order. Today's deal is `DEAL_POOL[day % 4 + 1]`, so
two days in a row never repeat a deal.

| Key | Contents | Price | Compared with |
|-----|----------|-------|---------------|
| `DealCoinsSmall` | 300 coins | 49 R$ | Pouch: 125 coins for 49 R$ |
| `DealLucky` | 5 Lucky Rerolls | 99 R$ | 119 R$ normally (17% off) |
| `DealCoinsLarge` | 650 coins | 99 R$ | Supply Crate: 275 coins for 99 R$ |
| `DealMixed` | 400 coins + 2 Lucky Rerolls | 99 R$ | 275 coins + 2 Lucky would cost 99 + 58 R$ |

The first two are the examples agreed in chat. The last two were added to
fill the rotation and approved with the spec.

### Coin Packs

The `+` beside the coin count opens this tab.

| Key | Name | Coins | Price | Bonus tag |
|-----|------|-------|-------|-----------|
| `CoinsPouch` | Pouch | 125 | 49 R$ | — (Salvager + 1 reroll) |
| `CoinsCrate` | Supply Crate | 275 | 99 R$ | +10% |
| `CoinsPod` | Cargo Pod | 750 | 249 R$ | +20% (one Medic or Scout) |
| `CoinsFreighter` | Freighter | 1,600 | 499 R$ | +28% |
| `CoinsShipment` | ISS Shipment | 3,400 | 999 R$ | +36%, Best value (every class) |

Bonuses are measured against 2.5 coins per Robux. There's no bigger pack
until coins have more to buy than classes and rerolls.

### Game Passes

| Key | Name | Effect | Price | Where it applies |
|-----|------|--------|-------|------------------|
| `TwoTimesCoins` | 2x Coins | Doubles coins earned in runs (rescues and caches). | 349 R$ | Game place |
| `VIP` | VIP | Gold VIP marker on your lobby name tag; +10% coins earned in runs; a bigger daily reward once Daily Rewards exists. | 249 R$ | Lobby tag, game place coins |
| `BraceletSlot` | +1 Bracelet Slot | One more storage slot on every bracelet tier: 6 / 11 / 16 instead of 5 / 10 / 15 ([GameConfig:1041,1048,1055](../../src/shared/Config/GameConfig.luau)). | 199 R$ | Game place |

- **Stacking:** the run-coin multiplier is `(2x ? 2 : 1) × (VIP ? 1.1 : 1)`,
  applied to each award and rounded down. A rescue pays 25, 50, 27 or 55.
- **Not multiplied:** the tutorial reward, codes and purchases.
- **The Plasma Rifle pass (449 R$)** is out of scope until the weapon is
  designed and built (`DESIGN.md` "Economy": "one strong weapon").

### Lucky Rerolls

| Key | Contents | Price | Discount |
|-----|----------|-------|----------|
| `Lucky1` | 1 Lucky Reroll | 29 R$ | — |
| `Lucky5` | 5 Lucky Rerolls | 119 R$ | 18% |
| `Lucky15` | 15 Lucky Rerolls | 299 R$ | 31% |

- A Lucky Reroll re-rolls today's class stock at Lucky odds. It's saved as a
  count and spent from the class shop's Lucky button.
- In Studio the button stays free and labelled TEST, as today.
- The odds for normal and Lucky rolls are shown in the Lucky tab before
  buying, and in the class shop's odds panel.

### Codes

- **Screen:** a text box, a Redeem button and a result line.
- **Rewards:** coins, Lucky Rerolls or both.
- **Each code** works once per player and can have an expiry time.
- **Matching:** spaces are trimmed and letters made upper case, so
  `moon`, ` MOON ` and `Moon` are the same code. Only A-Z and 0-9 are
  allowed, up to 24 characters.
- **Results:** "+150 Coins!", "Code already used", "Code expired",
  "Invalid code", "Too many tries, wait a moment".
- **The code list is server-only** (`src/server-shared/Shop/ShopCodes.luau`),
  so exploiters can't read codes before they're announced. This is a
  deliberate exception to the "tunables in `src/shared/Config/`" rule:
  codes are secrets, not tuning.
- **Example launch codes** (the human picks the real ones): `RELEASE` for
  150 coins, `MOON` for 1 Lucky Reroll.

### Creator Dashboard setup

- **13 developer products:** the Starter Pack, 4 deals, 5 coin packs and
  3 Lucky packs.
- **3 game passes.**
- **Each one needs** a name, an icon and its base price. Product and pass
  ids go into `ShopConfig`.
- **Safe to ship early:** a product or pass whose id is still `0` is hidden
  in the shop, so the code can ship before the products exist.

## Before the shop: four more classes on sale

Coins only matter once there are classes to buy. Today `SHOP_ORDER` is
Recruit and Salvager. Adding Medic, Engineer, Scout and Security needs more
than config:

- `SHOP_ORDER` gains the four ids, and `STOCK_ODDS` gains their normal and
  Lucky chances (proposed below).
- **A code fix in `ClassStockRules.Normalize` (:31-37).** Today it returns
  empty stock when a saved `Available` list is missing any `SHOP_ORDER` id.
  So every player's stock would reset the day this ships, and a reroll paid
  for that day would be lost. Instead, a missing id counts as out of stock
  until the next roll (midnight or a reroll), and `Day` and `RollSerial`
  are kept. It can't roll there: `Normalize` is pure and runs on every
  capture and check (ClassShopSystem:66, ClassStockRules:43, ClassRules:199).
- `ClassStockRulesTests` (`src/server-shared/Tests/`, :11 and :63) uses a
  two-class fixture and gets updated.
- The odds panel needs a row per class; it has eight `ChanceH` rows already.

Proposed odds (each class is in stock on its own chance):

| Class | Cost | Normal | Lucky |
|-------|------|--------|-------|
| Recruit | 0 | 100% | 100% |
| Salvager | 100 | 50% (today) | 90% (today) |
| Medic | 750 | 35% | 75% |
| Scout | 750 | 35% | 75% |
| Engineer | 900 | 25% | 60% |
| Security | 900 | 25% | 60% |

## Regions that ban paid random items

Some countries ban buying random results with Robux, or with coins that
Robux can buy. Once coins are on sale, even the normal 25-coin reroll
counts. A new server-shared `ShopPolicy` module checks
`PolicyService:GetPolicyInfoForPlayerAsync` on join in both places and
reads `ArePaidRandomItemsRestricted`. The game place needs it too, because
receipts granted there convert Lucky Rerolls. If the call fails after
retries, the player is treated as restricted.

For a restricted player:

- The class stock is off: every class in `SHOP_ORDER` is buyable with
  coins, and the reroll buttons are hidden. The server also refuses
  rerolls (`RandomRestricted`). This is a shared-rules change, not just a
  `ClassShopSystem` edit. `ClassRules.TryShopMutation` refuses an unlock
  when the class isn't in stock (:215) or the stock day is stale (:208).
  So it and `PlayerDataService.MutateClassShop` (:427-435) gain a
  `restricted` input.
- The Lucky tab is hidden.
- Every Lucky Reroll in a grant becomes 75 coins, about the coin value of
  29 R$. For them the Starter Pack is 975 coins, `DealLucky` is 375 coins
  and `DealMixed` is 550 coins. The shop shows those contents.
- Lucky Rerolls already saved stay saved, unused, until the policy allows
  them.

While the check hasn't answered yet (the first seconds after join), the
reroll buttons are hidden and a roll gets `Wait`, but the day's stock still
applies: the "buy any class" rule needs a known ban. Added after the step-4
review (2026-11-07); see
[LobbyClassShopSystem](../systems/LobbyClassShopSystem.md#lucky-rerolls-and-regions-2026-11-07).

## What players see

- **Opening:**
  - The Shop button opens Featured.
  - The coin `+` opens Coin Packs.
  - In the class shop, the Lucky button reads `LUCKY ×3` while the player
    has rerolls, and `GET LUCKY` at zero, which opens the Lucky tab.
  - The later Daily Rewards screen opens Featured.
- **Closing:** `CloseB`, gamepad B, or opening the class menu or the party
  picker. It watches the same player attributes the Index uses
  (`LOBBY_CLASSES.ACTIVE_ATTRIBUTE`,
  `LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME`).
- **Header:** the coin balance and, unless restricted, the Lucky Reroll
  count.
- **Prices** load the first time the shop opens and show `...` until then.
  A product whose info fails to load is hidden for that session.
- **Buying:**
  1. The button shows `...` and Roblox's purchase prompt opens.
  2. If the player cancels, the button comes back.
  3. If they buy, it shows "Delivering..." until the server confirms. Then a
     toast shows "+750 Coins" and the balance counts up.
  4. If nothing arrives within 15 s, the toast says "Your purchase will
     arrive shortly". Roblox retries the receipt.
- **States:**
  - The Starter Pack stays on Featured once bought: its Buy button reads
    PURCHASED, can't be pressed and has no Robux icon or sweep, and its
    "!" goes. The Gift button stays (human, chat, 2026-11-08: "make it say
    purchased and leave the frame there, don't destroy it").
  - Today's deal shows "Bought" plus the time to the next deal once bought.
  - An owned pass shows "Owned" instead of a price.
  - The deal timer reads "New deal in 5h 12m" and updates once a second
    while visible.

## Server and client split

### Receipts (both places)

New `src/server-shared/Shop/ShopReceipts.luau`. Each place sets
`MarketplaceService.ProcessReceipt` exactly once, to `ShopReceipts.Handle`:
the lobby from `ShopSystem`, the game place from a small
`src/server/Systems/ShopReceiptSystem.luau`. Handling receipts in both
places means a purchase made just before queueing is still delivered in the
run server. (verify) that Roblox retries a pending receipt in another place
of the same experience.

Each grant is confirmed by its own save marker, `ShopReceipt:<PurchaseId>`.
`savedDataHasMarker` gains a branch that is true only when
`LastSavedData.Shop.ReceiptIds` holds that id. A revision marker would be
unsafe here: receipts and code redeems can each bump the revision while an
earlier one is still waiting for its save.

`Handle(receipt)`:

1. If the player isn't in this server, return `NotProcessedYet`.
2. Wait for `PlayerDataService.AwaitReady`, up to the profile load timeout
   (`LOAD_TIMEOUT_SECONDS`, 120 s, FoundationConfig:9). If it isn't ready,
   return `NotProcessedYet`.
3. If the last save already holds the id (`HasSavedMarker`, :681), return
   `PurchaseGranted`.
4. If the id is in memory but not yet saved, an earlier call already applied
   it. Call `SaveAndConfirm` with the marker: return `PurchaseGranted` if it
   confirms, `NotProcessedYet` if not. Never grant again.
5. If the `ProductId` isn't in `ShopConfig`, warn and return `NotProcessedYet`.
6. `ShopRules.ApplyProduct(data, key, { day, restricted })` adds the coins
   and Lucky Rerolls, sets the Starter or deal flag, appends the
   `PurchaseId` (keeping the newest `RECEIPT_HISTORY_MAX`) and bumps
   `Shop.Revision`. `Revision` only orders snapshots; it isn't a save
   marker.
7. Call `SaveAndConfirm(player, "ShopReceipt:<PurchaseId>")`.
   - On success: publish the profile snapshot, call the place's `onGrant`
     callback, and return `PurchaseGranted`.
   - On failure: return `NotProcessedYet`. A retry goes through step 3 or
     step 4, so it never grants twice. If the server dies unsaved, the grant
     and the id are lost together, so a retry elsewhere grants once.

Each place passes its own `onGrant`. The lobby's sends `ShopSnapshot` and
the `ShopResult` grant notice. The game place's does nothing more: it has
no shop screen, and it doesn't load `ShopNetwork`.

Edge cases:

- **A second Starter Pack, or a deal bought twice in a day:** this can only
  come from an exploit or a race. The player has paid, so they get the
  contents again.
- **A deal receipt processed after midnight:** it grants its own contents.
  The deal flag is set only if it's today's deal.

### Pass ownership (both places)

New `src/server-shared/Shop/PassOwnership.luau`:

- **On join** it checks each configured pass with `UserOwnsGamePassAsync`
  (pcall, 3 quick tries, then a slow background retry so a paying player
  isn't left without their pass). It sets a server-owned attribute per pass
  (`ShopPass_TwoTimesCoins`, `ShopPass_VIP`, `ShopPass_BraceletSlot`), and
  fires a changed signal.
- **It keeps a per-userId cache** for the life of the server. The game
  place credits coins to players who disconnected or are rejoining
  (RunSessionSystem:1087-1098); they have no `Player` to hold an attribute,
  so their multiplier comes from the cache.
- **Purchases made in this session:** the lobby listens to the server-side
  `PromptGamePassPurchaseFinished` and trusts `wasPurchased = true` for the
  rest of the session. `UserOwnsGamePassAsync` is probably cached per
  server, so checking again could say no until a rejoin (verify). The next
  join confirms ownership the normal way. In Studio, test purchases never
  create ownership, so this is also how passes get tested there.

### Lobby server

New `src/lobby/server/Systems/ShopSystem.luau` (Priority 15, after
`PlayerDataSystem`):

- **Snapshot:** it handles `ShopRequest` and sends `ShopSnapshot`.
- **Codes:** it redeems them.
- **Codes** are confirmed like receipts, with a `ShopCode:<CODE>` marker
  checked against `LastSavedData.Shop.RedeemedCodes`. A save that doesn't
  confirm returns `SaveFailed`, and the code stays marked in memory, so
  trying again can't grant twice.
- **Policy:** it reads `ShopPolicy`, and passes `restricted` to the class
  shop.

`ClassShopSystem` changes:

- **Published Lucky rolls:** allowed when `Shop.LuckyRerolls > 0`.
  `TryShopMutation` gets the whole profile, so the count drops by one in the
  same mutation and the same `ClassRevision:` save as the roll. It bumps
  `Shop.Revision` too, and `ShopSnapshot` is sent again.
- **Studio:** Lucky stays free there.
- **Restricted players:** rerolls are refused, and the stock lists every
  `SHOP_ORDER` class (see [Regions](#regions-that-ban-paid-random-items)).
- **Snapshot:** `ClassSnapshot` gains `luckyRerolls: uint16`.

### Game server

- **Coin multiplier:**
  - Rescue and cache coins reach `RunSessionSystem.AwardPendingStarDust`
    (:1077-1108) through `RunCurrencySystem.AwardParty` (:21-27),
    from `RescueSystem:753` and `LootCacheSystem:244`.
  - The function gives one amount to the whole party, in three loops:
    connected snapshots, restoring snapshots, and live players.
  - Each loop multiplies by that userId's
    `ShopRules.GetCoinMultiplier`, read from the `PassOwnership` cache.
  - The recap's "Coins earned" includes the bonus.
- **Bracelet slot:** capacity is worked out in three places:
  `syncCapacityFromLoadout` (:143), the first sack in `setupPlayer` (:161),
  and `RestoreRejoinSnapshot` (:562). So:
  - The slot is added inside `getLoadoutStorageCapacity` (:134-140), from
    the userId cache, when a bracelet is equipped.
  - Capacity is recomputed when the pass check finishes late.
  - The rejoin restore check `snapshot.capacity == capacity` (:572) becomes
    `capacity >= #snapshot.items`. Otherwise a player who rejoins before
    their pass check finishes, carrying 6 items, would be refused.

### Lobby client

- `ShopController` (new): opening and closing, tabs, prices
  (`GetProductInfoAsync`, once per product per session, pcall), purchase
  prompts, the toast, and the redeem request.
- `ShopView` (new): binds the artist's tree by name (see
  [UI handoff](#ui-handoff)), and does nothing if `ShopUI` is missing.
- `ClassMenuView`: the Lucky button's text and its `GET LUCKY` link.
- `LobbyBestDayTagController`: shows the VIP marker from `ShopPass_VIP`,
  next to its existing attribute hooks (:176-187). It isn't one of
  `PlayerDataService`'s safe attributes (:308-334), because those are
  rebuilt from profile data on every snapshot and pass ownership isn't
  saved there.
- **LobbyHUD hookup:** `ShopBH.Button` opens Featured and `IconB` opens Coin
  Packs. `LobbyHUDController` makes these calls. It belongs to another
  session right now, so the calls go in once that work is committed.

## Remotes

New ByteNet namespace `src/shared/Modules/ShopNetwork.luau`, following
`ClassNetwork`. The lobby loads it; the game place doesn't need it.
Purchases need no custom remote: the client opens Roblox's own prompt, and
only `ProcessReceipt` grants.

| Packet | Direction | Payload | Validation |
|--------|-----------|---------|------------|
| `ShopRequest` | client → lobby | `{ action: uint8, requestId: uint32, code: string }`; `Sync = 1`, `Redeem = 2` | Nil player rejected. Profile must be ready. `requestId` must be non-zero. Sync has a 0.2 s cooldown, like the class shop. Redeem has a 1 s cooldown and at most 5 tries per 60 s. `code` is cut at 64 bytes, then normalized, and rejected if it's longer than 24 characters or has characters outside A-Z and 0-9. Unknown, expired and used codes return a result code. While the region check hasn't answered, Redeem answers `NotReady` without using a try. Nothing else from the client is read. `ShopConfig.ENABLED` turns requests off; receipts always run. |
| `ShopSnapshot` | lobby → owner | `{ revision: uint32, starDust: float64, luckyRerolls: uint16, starterBought: bool, dealKey: string, dealBought: bool, nextResetAt: float64, randomRestricted: bool, ownedPasses: { string } }` | Server-built from the profile and the pass attributes. |
| `ShopResult` | lobby → owner | `{ requestId: uint32, result: uint8, productKey: string, coins: float64, lucky: uint16 }` | `requestId` is 0 for a purchase grant, or the Redeem request's id. Results: `Granted`, `AlreadyUsed`, `Expired`, `Invalid`, `RateLimited`, `NotReady`, `SaveFailed`. |

## Data saved

A new top-level profile table, added to `ProfileTemplate.create()`:

```lua
Shop = {
	Revision = 0, -- bumped on every write; orders snapshots (not a save marker)
	LuckyRerolls = 0, -- unspent Lucky Rerolls
	StarterPackBought = false,
	DealDay = -1, -- UTC day the daily deal was last bought
	RedeemedCodes = {}, -- [CODE] = true
	ReceiptIds = {}, -- newest last, at most RECEIPT_HISTORY_MAX PurchaseIds
},
```

- **No `SchemaVersion` bump.** Like `Index`, it's added by `Reconcile`.
- **`ShopRules.Normalize` cleans it on load:**
  - `LuckyRerolls` becomes an integer from 0 to `MAX_LUCKY_REROLLS`.
  - Flags become booleans, and a bad `DealDay` becomes -1.
  - `RedeemedCodes` keeps only valid code strings, at most `MAX_REDEEMED_CODES`.
  - `ReceiptIds` keeps strings of at most 64 bytes, trimmed to the newest
    `RECEIPT_HISTORY_MAX`.
- **`PlayerDataService` gains `UpdateShop`** (like `UpdateIndex`) and two
  marker branches: `ShopReceipt:<PurchaseId>` (true when the saved
  `Shop.ReceiptIds` holds it) and `ShopCode:<CODE>` (true when the saved
  `Shop.RedeemedCodes` holds it).
- **Pass ownership isn't saved;** Roblox holds it.
- **Size:** at most 100 short ids and a few dozen codes.

## Config

New `src/shared/Config/ShopConfig.luau`, exposed as `GameConfig.SHOP`
(like `GameConfig.CLASSES`):

| Key | Value | Meaning |
|-----|-------|---------|
| `ENABLED` | true | Master switch. |
| `TABS` | Featured, Coins, Passes, Lucky, Codes | Tab order. |
| `PRODUCTS` | `[key] = { productId, kind, coins, lucky, basePrice, nameText, burstText?, compareText?, ribbon?, icon }` | The 13 products above. `productId = 0` hides one. |
| `COIN_PACKS`, `LUCKY_PACKS` | ordered keys | Display order. |
| `STARTER_PACK` | `"StarterPack"` | |
| `DEAL_POOL` | the four deal keys | Rotation order. |
| `PASSES` | `[key] = { passId, basePrice, nameText, descText, attribute, coinMultiplier?, extraBraceletSlots?, ribbon?, icon }` | The 3 passes; 2x Coins `coinMultiplier = 2`, VIP `1.1`, the bracelet pass `extraBraceletSlots = 1`. |
| `LUCKY_COIN_VALUE` | 75 | Restricted-region conversion. |
| `PASS_ORDER`, `STARTER_PACK_RESTRICTED_ICON`, `ART` | | Display order, the coin-only Starter icon, and the uploaded image ids. The day length lives in the shared `UtcDay` helper (86 400 s, the same as the class stock). |
| `RECEIPT_HISTORY_MAX` | 100 | |
| `MAX_PURCHASE_ID_BYTES` | 100 | Longest accepted PurchaseId. |
| `MAX_STAR_DUST` | 9 000 000 000 000 | The same ceiling `normalizeData` uses. |
| `MAX_LUCKY_REROLLS` | 9999 | |
| `MAX_REDEEMED_CODES` | 200 | |
| `CODE` | `MAX_LENGTH = 24`, `TRIES = 5`, `WINDOW_SECONDS = 60`, `COOLDOWN_SECONDS = 1` | |
| `SYNC_COOLDOWN_SECONDS` | 0.2 | |
| `POLICY`, `PASS_CHECK` | 3 tries, 2 s apart; passes then retry every 60 s | Region and pass ownership checks. |
| `STUDIO_FORCE_RANDOM_RESTRICTED` | false | Studio only: test restricted mode. |
| `DELIVERY_TIMEOUT_SECONDS` | 15 | Client "will arrive shortly" message. |
| `UI` | GUI names, durations (open 0.2 s Back Out, close 0.12 s, tab fade 0.12 s, press 0.08 s, balance count-up 0.4 s), easing | |
| `UI.MOTION` | the looping and pop-in tweens in the [Motion table](#ui-handoff) | Alert pulse, ray spin, icon bob, glint twinkle, burst wobble, buy sweep, ribbon drop, timer urgency (under 3600 s), card cascade. |
| `COPY` | every player-facing string in this spec | |

Codes live in the server-only `ShopCodes.luau`:
`{ code, coins?, lucky?, expiresAt? }`.

## UI handoff

Per [figma-workflow](../ui/figma-workflow.md): Claude drafts phone
(844×390), tablet and desktop frames in the project's Figma file. The human
approves them, then the tree is built in the lobby place. Names follow the
lobby's artist-built `ClassUI`: an `F` panel with a `Holder` image, `H`
groups, `B` buttons with a `T` label child, and `T` text.

The tree below follows the [Figma draft](#figma-draft-2026-11-07). It
replaces the single-panel tree in the approved draft of this spec: the
draft splits the screen into two paper panels, like `ClassUI`.

```
ShopUI (ScreenGui, Enabled=false, ResetOnSpawn=false, DeviceSafeInsets)
  ShopF                         -- centred; 94% of the screen; aspect 2.13; max 1400 wide
    CurrencyH (UIListLayout)    -- over the dimmed world, top right, like ClassUI.CurrencyH
      CoinsH (ImageLabel, currency bar)
        CoinsValueT, Icon, PlusB  -- PlusB opens the Coins page
      LuckyH (ImageLabel)       -- hidden while restricted
        LuckyValueT, Icon
    TabsF
      Holder (ImageLabel, paper)
        Top
          T ("Shop"), T2 ("Pick a Section"), Arrows
        TabsH (UIListLayout)
          FeaturedB / CoinsB / PassesB / LuckyB / CodesB   -- ImageButton, class-row art; Icon, T, AlertF (T)
    PageF
      Holder (ImageLabel, paper)
        Top
          T (page title), Arrows
        CloseB                  -- transparent 44 px tap area
          Box (T)               -- the visible 32 px button
        PagesH                  -- one page visible at a time
          FeaturedF
            StarterH            -- hidden once bought
              BackH: Rays, Pattern, Shine, Shadow
              HeadH: NameT
              MidH: Icon, TextH (ContentsH: LineH per item (Bullet, T))
              BuyB (Robux, T, Sweep)
              RibbonH (T)       -- "ONE TIME ONLY"
              GlintH: Glint1, Glint2, Glint3
              AlertF (T)
            DealH
              BackH: Rays, Pattern, Shine, Shadow
              HeadH: NameT, TimerH (Icon, TimerT)
              MidH: Icon, TextH (ContentsH: LineH per item, then the comparison LineH)
              BuyB (Robux, T, Sweep)
              BoughtT           -- replaces BuyB once bought today
              RibbonH (T)       -- "NEW TODAY!"
              GlintH: Glint1, Glint2, Glint3
              AlertF (T)
          CoinsF (UIListLayout)
            ItemTemplateH (Visible=false)   -- cloned per pack
              BackH: Rays (best value only), Pattern, Shine, Shadow
              Body: NameT, Icon, AmountH (Coin, AmountT)
              BuyB (Robux, T, Sweep)
              BurstH (Burst, T) -- bonus, e.g. "+20%"; hidden for the Pouch
              RibbonH (T)       -- "POPULAR" (Cargo Pod) or "BEST VALUE" (ISS Shipment)
              GlintH: Glint1, Glint2, Glint3
          PassesF (UIListLayout)
            PassTemplateH (Visible=false)
              BackH: Pattern, Shine, Shadow
              Body: Icon, NameT, DescT
              BuyB (Robux, T, Sweep), OwnedT (T)
              RibbonH (T)       -- "POPULAR" on 2x Coins
              GlintH: Glint1, Glint2, Glint3
          LuckyF                -- hidden while restricted
            InfoT
            RowH
              ItemsHolder (UIListLayout)
                LuckyTemplateH (Visible=false)
                  BackH: Pattern, Shine, Shadow
                  Body: Icon, AmountT
                  BuyB (Robux, T, Sweep)
                  BurstH (Burst, T) -- discount, e.g. "18% OFF"
                  GlintH: Glint1, Glint2, Glint3
              OddsH
                HeadH: T, NormalT, LuckyT
                ChanceTemplateH (Visible=false): ClassNameT, NormalT, LuckyT
                NoteT
          CodesF
            Icon, TitleT
            InputH: CodeBox (TextBox), RedeemB (T)
            ResultT, HintT
  ToastH (ImageLabel, toast bar)    -- grant and code results, top centre
    Icon, T
```

- **Selected tab:** the controller sets a `Selected` attribute on each tab
  button and changes no colours. The selected tab uses the green class-row
  art, as the selected class row does.
- **Price label:** each `BuyB.T` shows the price beside the `Robux` icon. The
  controller writes only the number.
- **Phone:** tabs are 152×44, every buy button and `CloseB` are 44 tall, and
  the code box is 42. The code box opens the on-screen keyboard without
  covering the Redeem button (verify on a phone).
- **New art:** the product, pass and tab icons (see the Figma draft), and the
  VIP marker for the lobby name tag (`LobbyUITemplates.PlayerBestDayTag`).
  Cards, `CloseB` and `CodeBox` are frames with a `UIStroke` and `UICorner`,
  not images.
- **Card backgrounds:** every card (`StarterH`, `DealH` and the three item
  templates) has a `BackH` frame as its first child, behind the content,
  with `ClipsDescendants` on.
  - **Shading:** a `UIGradient` on the card runs top to bottom from a
    lighter shade to a darker one: normal `#40444D` to `#222429`; Starter
    and best value `#2D6E54` to `#143327`; Daily Deal `#6E5828` to
    `#2A2315`.
  - **`Pattern`:** a white star-sparkle tile (`ScaleType.Tile`, tile about
    100 px on a phone), transparency 0.84.
  - **`Shine`:** two white diagonal bands at transparency 0.94, echoing the
    stripes on the artist's buttons.
  - **`Rays`:** white light rays fading outward, centred on the icon, at
    transparency 0.6. Only `StarterH`, `DealH` and the best-value pack have
    them. They can turn slowly as motion polish, and stop with reduced
    motion.
- **Attention pieces** (human, chat, 2026-11-07: "make it pop more…
  red exclamation marks and leave potential for tweens"):
  - **`AlertF`:** a red circle (`#FF3B3B`, navy `#040435` stroke) with a
    white "!".
    - `StarterH.AlertF` shows while the Starter Pack is unbought.
    - `DealH.AlertF` shows while today's deal is unbought.
    - `FeaturedB.AlertF` shows until the player opens the Featured page in
      this session, while there's an unbought Starter Pack or deal.
    - The LobbyHUD Shop button's alert, `ShopBH.AlertF`, always shows
      (human, chat, 2026-11-08: "permanently on the shop";
      `ShopUIConfig.UI.HUD_ALERT_ALWAYS`). Before that it followed the
      Featured rule above. That's a `LobbyHUDController` hookup.
    - The "seen" flag is client memory only; nothing is saved.
  - **`RibbonH`:** a red (`#E5243B`, white text) or gold (`#FFD31F`, navy
    text) tag with a navy stroke, centred over the card's top edge.
  - **`BurstH`:** a white starburst image with a navy outline, tinted
    yellow with `ImageColor3`, tilted −12°, on the coin and Lucky pack cards
    only. The Starter Pack and Daily Deal cards had "3x VALUE" and "2.4x
    COINS" stickers; the human had them removed ("I don't like them", chat,
    2026-11-07). Its spikes are shallow (inner radius 50 of 58) so
    the text keeps clear of the outline (human, chat, 2026-11-07).
  - **Contents bullets:** each line of the Starter Pack and Daily Deal
    contents is a `LineH` with an icon as its `Bullet`: a coin for coins and
    a clover for Lucky Rerolls. The deal's comparison line ("Usually 125
    Coins for the same price") uses a small star bullet and smaller grey
    text. The view builds the lines from the product's contents.
  - **`CloseB`:** a transparent 44 px tap area around a 32 px `Box`, so the
    visible button sits clear of the panel's corner (human, chat,
    2026-11-07).
  - **`GlintH`:** three white sparkle images over the icon.
  - **`Shadow`:** a soft black oval under the icon, at transparency 0.72.
  - **`Sweep`:** a white band inside each `BuyB`, made with a `UIGradient`
    and moved by its `Offset`. `BuyB` clips it. It's not a rotated frame,
    because Roblox doesn't clip rotated children.
  - **`TimerH`:** a dark pill with the clock icon and "Ends in 5h 12m".
- **Motion:** every tween uses `TweenService`, with values in
  `ShopConfig.UI.MOTION`. Nothing blocks input. The Figma "Motion (what can
  tween)" frame numbers each one.

  | # | Layer | Tween |
  |---|-------|-------|
  | 1 | `AlertF` | Pulse: scale 1 → 1.2 → 1 (0.3 s Back Out each way) every 1.6 s, with a ±10° wiggle. |
  | 2 | `Rays` | Spin 360° every 14 s, linear, looping. |
  | 3 | `Icon` (featured and best-value cards) | Bob 4 px up and back, 1.6 s Sine InOut, looping. `Shadow` shrinks to 85% at the top. |
  | 4 | `Glint1`–`Glint3` | Twinkle: size 0 → full → 0 with a 90° turn in 0.7 s. Each waits a random 1.5–3 s. |
  | 5 | `BurstH` | Wobble −12° ↔ −4°, 1.2 s Sine InOut, looping. Pops in (scale 0 → 1.15 → 1) when its page opens. |
  | 6 | `BuyB.Sweep` | `UIGradient.Offset` −1 → 1 in 0.6 s, every 3 s, 0.3 s apart per button. |
  | 7 | `RibbonH` | Drops in 8 px with Back Out, 0.25 s, when its page opens. |
  | 8 | `TimerH` | Ticks each second. Under 1 hour it turns red (`#E5243B`) and pulses 1 → 1.06 each second. |
  | 9 | Cards | On a page switch, fade in and rise 10 px, 0.2 s Back Out, 0.04 s apart. |
  | 10 | `CoinsH`, `LuckyH` | On a grant, the number counts up in 0.4 s and the icon pops 1.25 → 1. |
  | 11 | Tabs | Press scales to 0.95 in 0.08 s. The newly selected tab's icon pops 1.2 → 1. |
  | 12 | Open and close | The panels fade and scale in (0.2 s Back Out) and out (0.12 s). |

  - **Loops** run only while the shop is open, and only on the visible
    page. Closing or switching pages cancels them.
  - **Reduced motion:** no loops and no pop-ins; everything shows in its
    end state.
  - **No per-frame work:** `Rays` and the bob are looping tweens, not
    `RenderStepped` code.
  - **As built (2026-11-07):** #9 rises only the two featured cards, because
    the pack rows' UIListLayout owns card positions. #12 scales the panels
    without a fade, which would need a CanvasGroup around the artist's tree.
    See [LobbyShopSystem](../systems/LobbyShopSystem.md#lobby-client-2026-11-07).

### Figma draft (2026-11-07)

Section `Lobby Shop (draft)` on page `02 / Components and exports`
(<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=174-1745>).
Its notes panel lists the style sources and the review questions. Waiting
for the human's review.

- **Frames:**
  - Phone 844×390: Featured, Coins (with the grant toast), Passes (VIP
    owned), Lucky, Codes (a redeemed code), and Featured in a restricted
    region.
  - Tablet 1024×768 and desktop 1920×1080: Featured and Coins.
- **Style:** the lobby artist's `ClassUI` and `LobbyHUD` art, reused by
  asset id (Studio inspection, 2026-11-07). That includes the paper
  panels, header arrows, class rows, BUY and pill art, currency bars, coin
  and Robux icons. Text is Inter: `#2D2D2C` on paper, white on the dark
  cards.
- **Icons:** Claude drew them in the lobby coin's style, with a navy
  `#040435` outline (decision 5). The SVG sources are in
  [assets/ui/icons/shop/](../../assets/ui/icons/shop/). Coin pack and pass
  icons combine them with the artist's coin. The PNGs to upload to Roblox
  are in the section's "Icon images" row.
- **Components:** `Shop/Tab`, `Shop/BuyB`, `Shop/CloseB`, `Shop/CoinCard`
  (Normal and Best), `Shop/PassCard` (Buy and Owned), `Shop/LuckyCard`,
  `Shop/OddsRow` and `Shop/Toast`.
- **Card backgrounds** were added after the first review, because the plain
  cards "looked really bland" (human, chat, 2026-11-07). See the card
  background bullet under [UI handoff](#ui-handoff). The pattern and ray
  sources are `bg-pattern.svg` and `bg-rays.svg` in the icon folder, and
  their PNGs are in the "Icon images" row.
- **Pop pass** after the second review: red "!" alerts, ribbons, burst
  stickers, glints, icon shadows, buy-button sweeps, the deal countdown pill
  and the coin "+". It also adds a mock of the LobbyHUD Shop button with
  its alert, and a motion map that numbers every tween (see the attention
  and motion bullets under [UI handoff](#ui-handoff)). The new sources are
  `fx-burst.svg`, `fx-glint.svg` and `icon-clock.svg`.

## Tests

- **`ShopRulesTests`** (`src/server/Tests/`), added to `run-rules-tests.mjs`:
  - **Catalog:** every product and pass has a key, positive contents and a
    unique id (or 0), deal and tab keys exist, and the counts are 13 and 3.
  - **Daily deal:** the deal for a day, no repeat on consecutive days, and
    the day boundary at exactly midnight UTC.
  - **`ApplyProduct`:** every product, the restricted conversion (Starter is
    975 coins), the Starter flag, a deal flag only for today's deal, a
    duplicate `PurchaseId` doing nothing, and the receipt list trimming.
  - **Codes:** case, spaces, unicode, empty, too long, unknown, expired and
    used.
  - **`GetCoinMultiplier`:** 1, 1.1, 2 and 2.2 with rounding down (25 → 25,
    27, 50, 55).
  - **`Normalize`:** bad types, NaN, huge strings and too many codes or ids.
- **`ShopReceiptsTests`** (`src/server-shared/Tests/`, with its own entry in
  `run-rules-tests.mjs`, which today loads only Config, `src/shared/Modules`
  and `src/server/Tests`, :7-14):
  - a fake `PlayerDataService` for player missing, not ready, granted,
    unknown product and save failed;
  - a retry after a failed save that confirms without granting again;
  - two overlapping calls for one `PurchaseId` granting once;
  - a receipt and a code redeem saving at the same time.
- **`ClassStockRulesTests`:** six classes, a saved two-class stock keeping
  its Salvager result with the new classes out of stock, and restricted mode
  allowing an unlock of a class that isn't in stock.
- **Sack tests:** a rejoin restore with 6 items while the pass check is
  still pending.
- **Lobby view harness** (`tools/hud/run-shop-tests.mjs`): tabs, price
  loading and failure, Starter hidden once bought, deal bought, pass owned,
  restricted hiding the Lucky tab, the toast, and the view doing nothing
  without `ShopUI`.
- **Studio (lobby dev place, mock ProfileStore):**
  - test-buy every product (Studio prompts don't charge Robux) and confirm
    the balance and counts;
  - force a save failure and see the receipt retried and granted once;
  - spam junk Redeem payloads;
  - force restricted mode with a Studio-only config flag;
  - test-buy each pass.
- **Studio (game place):** a rescue with each pass combination pays 25,
  27, 50 or 55; a T1 bracelet holds 6 with the slot pass.

## Playtest acceptance

1. Shop opens on Featured; `+` opens Coin Packs; close works by button and
   gamepad B; the class menu or party picker closes it.
2. Each coin pack, Lucky pack, deal and the Starter Pack delivers exactly
   what's listed, once, and the balance and header update.
3. The Starter Pack reads PURCHASED after buying, can't be bought again,
   and still reads PURCHASED after a rejoin.
4. The Daily Deal changes at midnight UTC, shows "Bought" after buying, and
   the timer is right.
5. A Lucky Reroll from the class shop spends one and rolls at Lucky odds;
   at zero the button opens the Lucky tab.
6. Each pass shows "Owned" after buying, and its effect works in the next
   run (2x, VIP tag and +10%, extra bracelet slot).
7. A code works once, its second use says "already used", an expired code
   says so, and 6 fast tries hit the limit.
8. Restricted mode: no Lucky tab, no rerolls, every class buyable, the
   Starter Pack shows 975 coins.
9. **Phone (844×390):** every tab, card and buy button is easy to tap, the
   lists scroll by touch, the code box and keyboard work, and the text is
   readable. Check tablet and desktop too.
10. The console shows no new errors or warnings in either place.

## Answers (2026-11-07)

The human approved the recommendations, and answered the build questions
directly (chat, 2026-11-07: "your recommendations look good and you build
it in studio, you make the icons, and then I'll create the gamepasses and
give you the ids after everything is built").

| # | Question | Answer |
|---|----------|--------|
| 1 | Odds for the four new classes | As in the [table](#before-the-shop-four-more-classes-on-sale). |
| 2 | The two new deals | Kept: 650 coins for 99 R$, and 400 coins + 2 Lucky Rerolls for 99 R$. |
| 3 | Restricted-region conversion | 75 coins per Lucky Reroll. |
| 4 | Who builds the Studio tree | Claude, in Studio, from the approved Figma frames, with the `robloxstudio` MCP (UI trees only; scripts stay in `src/`). |
| 5 | Product and pass icons | Claude, in the HUD icon style. |
| 6 | Creator Dashboard | The human creates the products and passes once everything is built, and gives Claude the ids for `ShopConfig`. |

## Out of scope

- The Plasma Rifle pass (needs the weapon).
- Daily Rewards itself (only the shared day helper and the link).
- Cosmetics, pets and Void Crystals.
- Subscriptions, gifting and rewarded video ads.
- Changing codes without a republish.
- Economy analytics events.
- A "not enough coins" offer on the class buy button; the Lucky button's
  `GET LUCKY` is the only contextual offer here.

## Build order

Each step is one reviewable commit.

1. **Four classes on sale:** `SHOP_ORDER` and `STOCK_ODDS`, the `Normalize`
   fix, tests, and the odds panel rows.
2. **Shared rules:** the `UtcDay` helper (and `ClassStockRules` on it),
   `ShopConfig`, `ShopRules` and `ShopRulesTests`.
3. **Saving and receipts:**
   - the profile `Shop` table, `UpdateShop`, and the `ShopReceipt:` and
     `ShopCode:` markers;
   - `ShopReceipts` in both places, `ShopPolicy` and `PassOwnership`;
   - `ShopNetwork`, and `ShopSystem` (snapshot, codes and policy).
   Products are hidden while their ids are 0.
4. **Class shop:** Lucky spends the saved count, restricted mode, and the
   button text.
5. **Game place pass effects:** the coin multiplier, the bracelet slot
   and its rejoin check, and the lobby VIP tag marker.
6. **Shop screen:**
   1. Figma frames, then the human's approval.
   2. Claude builds the Studio tree with the `robloxstudio` MCP and saves
      `assets/ui/ShopUI.rbxm`.
   3. `ShopController` and `ShopView` with their harness.
   4. The LobbyHUD hookup.
   5. A Studio playtest at three sizes.
7. **Products and passes:** create them on the Creator Dashboard, put their
   ids and icons in `ShopConfig`, test-buy in Studio, then publish both
   places.

## Risks

- **Real money.** A lost or doubled grant costs players Robux and trust.
  The flow returns `PurchaseGranted` only after a confirmed save, and keeps
  a `PurchaseId` list against doubles. Tests cover both.
- **Policy.** Paid random items without the restricted path could get the
  experience moderated. Odds must stay visible before any reroll purchase.
- **Balance.** 2x Coins halves the time to unlock classes. The bracelet slot
  makes hauling fuel easier. Watch run lengths and class unlock rates after
  launch.
- **Stock reset.** Without the `Normalize` fix, adding classes resets
  everyone's stock for a day.
- **Cross-place receipts** (verify): if Roblox doesn't retry in the game
  place, a purchase made right before queueing arrives on the player's
  next lobby visit. It's late, but not lost.
- **Slow profile loads.** If a profile takes longer than the 120 s load
  timeout (for example while ProfileStore takes over a crashed server's
  session), the receipt returns `NotProcessedYet`. It may then wait until
  the player's next purchase or join (verify whether Roblox also retries
  on a timer).
- **Price display.** Regional pricing can show some players lower prices.
  The shop shows `GetProductInfoAsync` prices, never the ones in this spec.

## Review (2026-11-07)

A fresh Claude reviewer checked the first draft against the code (no shared
conclusions). It confirmed most citations, and that a grant mid-run is safe:
settlement adds to StarDust rather than overwriting it (ProfileMutationRules:61),
the game place holds its own ProfileStore session
(src/server/Systems/PlayerDataSystem.luau:12), and no class-shop path rolls
profile data back. Changes made from its findings:

- **A purchase could be lost.** The draft returned `PurchaseGranted` when
  the `PurchaseId` was only in memory. Each receipt now has its own save
  marker, and an unsaved id is saved and confirmed before `PurchaseGranted`.
- **A revision save marker can't confirm overlapping writes.** It was
  replaced by per-receipt and per-code markers.
- **The coin multiplier** missed players who disconnected or are rejoining,
  who have no `Player`. It now reads a per-userId cache in each of the three
  award loops.
- **The bracelet slot** missed two of the three places capacity is set, and
  would have broken rejoin restores. It moved into
  `getLoadoutStorageCapacity`, and the restore check was relaxed.
- **The stock fix can't roll inside the pure `Normalize`.** New classes now
  start out of stock until the next roll.
- **Restricted mode** needs a `restricted` input to the shared class rules,
  and the game place needs the policy check too (now the shared `ShopPolicy`).
- **The game place has no `ShopNetwork`,** so each place passes its own
  grant callback.
- **VIP** can't be a profile safe attribute; it reads `ShopPass_VIP`.
- **Other fixes:**
  - `starDust` is `float64`, matching `ProfileSnapshot`.
  - The receipt wait is the 120 s profile load timeout, not 20 s.
  - Passes bought in-session trust the server-side purchase event, because
    the ownership check is probably cached.
  - The test runner entries and three citations were corrected.
