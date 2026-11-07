# Lobby Shop Gifting

Status: **approved** (human, chat, 2026-11-07: "Approve as is"). Server and
client built; the Figma draft was approved ("Approve the design"). Waiting on
the 12 "Gift:" products and a two-player playtest.

## Goal

Every shop item gets a **Gift** button next to **Buy**. A player picks
someone, pays the same Robux price, and the item lands in that player's save
instead of their own (human, chat, 2026-11-07: "add a gift button for
everything and then create a gifting system").

Builds on [the lobby shop](lobby-shop.md) and its server code
([LobbyShopSystem](../systems/LobbyShopSystem.md)). All decisions marked
**(decide)** need the human's answer before any code.

## Decisions

| # | Question | Recommendation | Why |
|---|----------|----------------|-----|
| 1 | Who can receive a gift? **(decide)** | Players in the **same lobby server**. Friends in other servers or offline are a later step. | Picking from the server needs no friend-list paging or name search, and the recipient is someone the buyer can see. Delivery already works for players who leave, so a friends picker can be added later without changing the server. |
| 2 | Which items? **(decide)** | Coin packs, Lucky packs, the Starter Pack and the 3 passes. **Not the Daily Deal.** | The deal is a once-a-day discount for the buyer's own visit. Unlimited deal gifts would sell coins at 2.4x value to anyone and undercut every coin pack. |
| 3 | How is a gift paid for? | A **separate "Gift" developer product** for each giftable item, at the same price. | One product can't tell a gift from a self-purchase. If a buyer opened a gift prompt, cancelled, and later bought the same item for themselves, a shared product would hand that purchase away. Separate products keep each receipt unambiguous. |
| 4 | How does a gift reach the recipient? | A **ProfileStore message** to the recipient's profile, the same tested route run settlements use (`PlayerDataService.MessageSettlementAsync`). | It lands whether the recipient is in this server, another server or offline, and the recipient's server applies it once. |
| 5 | Gifted passes | Saved in the recipient's profile as **gifted passes**. Both places treat them as owned. | A real Roblox pass can't be given to another user. A gifted pass doesn't appear in the recipient's Roblox inventory, and the shop shows it as Owned so they never pay for it again. |
| 6 | A message with the gift? | **No** custom text in this version. | Any player-written text shown to another player must go through `TextService` filtering. The notice shows only the giver's name and the item. |
| 7 | Restricted regions | A Lucky pack can't be gifted to a restricted player (its Gift button greys out in the picker). A Starter Pack gift to them converts its Lucky Rerolls to coins, as for their own purchase. | Same rule as the shop: their region decides. |

## What players see

- **Gift button:** a small square button with the gift icon
  (`assets/ui/icons/shop/icon-gift.svg`) beside every giftable card's Buy
  button. It's hidden on the Daily Deal (decision 2) and when the gift
  product has no id yet.
- **Picker:** tapping Gift opens a panel over the shop listing the other
  players in the server, each with their avatar headshot and display name.
  - A player who already owns the pass is greyed out ("Already owns it"),
    read from the pass attributes every client already sees.
  - Other refusals show after tapping, from the server's answer: "Already
    has it" (Starter Pack), "Not available in their region" (Lucky packs),
    or "Still loading". A player's region isn't shared with other players.
  - Tapping a player shows a confirm line: "Gift Cargo Pod to Alex for 249"
    with the Robux icon, then Roblox's purchase prompt.
  - With nobody else in the server, the panel says "Invite friends to send
    them gifts" and shows the invite button.
- **Sending:** the Gift button shows `...` until the prompt closes, then
  "Sending..." until the server confirms, then a toast: "Gift sent to Alex!"
- **Receiving:** a toast in the lobby: "Alex gifted you 750 Coins!" (or the
  pass name). The header counts up. A gift that lands while the recipient is
  offline or in a run shows on their next lobby visit.

## Server

### Before the prompt: the gift intent

1. The client sends `GiftRequest { action = Intent, requestId, productKey,
   recipientUserId }`.
2. The server validates it (see [Remotes](#remotes)) and checks the
   recipient can receive this item (decision 7, Starter not bought, pass not
   owned or gifted).
3. It saves the intent in the **buyer's** profile:
   `Shop.PendingGift = { productKey, recipientUserId, createdAt }`, and
   waits for the save to confirm (`SaveAndConfirm`). A receipt can arrive
   in a later server if this one crashes, so the intent must be saved, not
   kept in memory.
4. It answers `Ready`; only then does the client open the gift product's
   prompt.

One pending gift per buyer, and one on its way at a time: a new intent is
refused (`Busy`) while the saved one may still have a receipt coming,
because that receipt would go to the new recipient. The saved intent can be
replaced when its prompt closed without a purchase (the server's
`PromptProductPurchaseFinished`), when it's for the same item and player
(a re-prompt), or when no purchase was seen for `GIFT.PROMPT_GRACE_SECONDS`
(2 minutes). It expires after `GIFT.INTENT_SECONDS` (1 hour). Added after
the server review (2026-11-07).

### The receipt

`ShopReceipts.Handle` already maps product ids to keys. Gift products map
to `Gift:<key>`. For a gift receipt, in the buyer's server:

1. Skip if the buyer's saved data already has the receipt marker (as today).
2. **Bind:** if `Shop.SendingGifts[PurchaseId]` exists, its recipient is
   used, with no expiry. Otherwise, if `Shop.PendingGift` matches the
   product and hasn't expired, it moves into `SendingGifts[PurchaseId]`,
   and that save is confirmed (`ShopGiftBind:` marker) before anything is
   sent. A retry hours later, after the message went out but the buyer's
   save was lost, goes to the same recipient and never back to the buyer.
3. **No matching intent** (expired, or replaced by another gift): grant the
   item to the **buyer** instead and tell them ("Your gift couldn't be
   sent, so it was added to your account"). They paid, and Robux can't be
   refunded from code. A Starter Pack they already have becomes coins at
   the coin-pack rate (`GIFT.COINS_PER_ROBUX` × price), so buying "Gift:
   Starter Pack" for yourself is never a cheap coin pack. A pass waits for
   their pass check.
4. Send the gift message to the recipient's profile:
   `{ kind = "ShopGift", giftId = PurchaseId, fromUserId, fromName, key }`.
   `MessageAsync` failing returns `NotProcessedYet`, so Roblox retries.
5. Record the receipt marker and clear the binding in the buyer's profile,
   save, and confirm, then return `PurchaseGranted`.

A retry after step 4 sends the message again; the recipient ignores a
`giftId` it has already applied (below).

### Applying a gift (the recipient's server)

`PlayerDataService`'s message handler gains the `Gift` kind, next to
settlements:

- Skip a `giftId` already in `Shop.GiftIds` (kept to the last
  `GIFT.HISTORY_MAX` ids, like `ReceiptIds`).
- Apply the product the same way a purchase would, with the recipient's
  region rules: coins, Lucky Rerolls, the Starter flag, or a gifted pass.
  A Starter Pack gift to someone who bought it meanwhile, or a pass they
  own meanwhile, becomes its coin value instead
  (`GIFT.FALLBACK_COINS[key]`), so nothing is lost.
- Mark the message processed in the same save, confirm, publish the
  snapshot and the "gifted you" notice.

### Gifted passes

- `Shop.GiftedPasses = { [passKey] = true }` in the recipient's save.
- `PassOwnership` reads it when a profile loads and on change, alongside
  `UserOwnsGamePassAsync`, in both places. Coin multipliers and the bracelet
  slot then work unchanged.

## Remotes

New actions on the existing `ShopRequest` packet and a new `GiftResult`
packet in `ShopNetwork`.

| Packet | Direction | Payload | Validation |
|--------|-----------|---------|------------|
| `ShopRequest` (`Intent = 3`) | client → lobby | `{ action, requestId, code = productKey, recipientUserId: float64 }` (Sync and Redeem send `recipientUserId = 0`) | Profile ready; 1 s cooldown; `productKey` giftable with a non-zero gift product id; recipient is in this server, isn't the buyer, has a loaded profile, and can receive the item; the buyer has no gift being saved. |
| `GiftResult` | lobby → client | `{ requestId, result: uint8, productKey, otherName, coins: float64, lucky: uint16 }` | `requestId` 0 for a delivered gift (sent, returned or received); `coins`/`lucky` say what a received or returned gift became. Results: `Ready`, `Sent`, `Received`, `ReturnedToBuyer`, `Refused`, `RecipientLeft`, `NotReady`, `SaveFailed`, `RateLimited`, `Owned`, `HasStarter`, `Restricted`. |

No other client value is read; the gift's contents come from config.

## Data saved

In `Shop` (normalised by `ShopRules.Normalize`, bounded like the existing
fields):

| Field | Type | Meaning |
|-------|------|---------|
| `PendingGift` | `{ productKey: string, recipientUserId: number, createdAt: number }?` | The buyer's one open gift intent. |
| `GiftIds` | `{ string }` | The last `GIFT.HISTORY_MAX` received gift ids, so a resent message applies once. |
| `GiftedPasses` | `{ [string]: boolean }` | Passes received as gifts. |
| `SendingGifts` | `{ [purchaseId]: { key, recipientUserId } }` | Gift receipts tied to their recipient but not sent yet (at most `GIFT.SENDING_MAX`). |
| `GiftNotices` | `{ { fromName, key, coins, lucky } }` | Up to `GIFT.NOTICES_MAX` unseen "X gifted you" notices, sent and cleared once the lobby client has synced. |

## Config

In `ShopConfig`:

| Key | Value | Meaning |
|-----|-------|---------|
| `GIFT_PRODUCTS` | `[key] = productId` | The gift developer product for each giftable item; `0` hides its Gift button. |
| `GIFT.INTENT_SECONDS` | 3600 | How long a saved intent stays valid. |
| `GIFT.NOTICES_MAX` | 10 | Unseen gift notices kept. |
| `GIFT.PROMPT_GRACE_SECONDS` | 120 | When an intent with no purchase seen can be replaced. |
| `GIFT.SENDING_MAX` | 100 | Bound gift receipts kept. |
| `GIFT.COINS_PER_ROBUX` | 2.5 | Coin value of a returned Starter Pack the buyer already has. |
| `GIFT.APPLY_POLL_SECONDS` | 0.2 | A pass gift waits for the recipient's pass check, looking this often. |
| `GIFT.HISTORY_MAX` | 100 | Received gift ids kept. |
| `GIFT.COOLDOWN_SECONDS` | 1 | Between intents. |
| `GIFT.FALLBACK_COINS` | Starter 975; each pass its price × 2.5 coins | What a gift becomes if the recipient can't take it any more. |

Player-facing text goes in `ShopUIConfig.COPY.GIFT`.

## Creator Dashboard

**12 new developer products**, each named `Gift: <item>` at the item's
price: Starter Pack, the 5 coin packs, the 3 Lucky packs and the 3 passes
(sold as products, since passes can't be gifted). Their ids go into
`GIFT_PRODUCTS`.

## UI handoff

- **Gift button:** a `GiftB` ImageButton (44×44, the gift icon) added to
  each card template beside `BuyB`, which shrinks to make room. Drafted in
  Figma first, as for the shop.
- **Picker:** `ShopUI.ShopF.GiftF`, a paper panel like the shop's: title
  ("Send a gift"), the item line, a scrolling list from a hidden
  `PlayerTemplateH` (headshot, name, reason), the confirm row, and a close
  button. 44 px rows for touch.
- **Motion:** the picker scales in like the shop (0.2 s Back Out); rows
  cascade; the received-gift toast pops with the gift icon.
- **Figma draft (2026-11-07),** in the shop section
  (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=174-1745>),
  under the label "Gifting":
  - `Shop/GiftB` (197:3420): a pink frame with a dark stroke and the gift
    icon. `Size=Square` (44×44) sits beside Buy on the Starter Pack and pass
    cards; `Size=Wide` sits under Buy on the coin and Lucky cards, which are
    too narrow for two buttons side by side. A pass you own can still be
    gifted, so its Owned card keeps the Gift button.
  - `Shop/PlayerRow` (197:3431): `Idle` and `Selected` use the class-row
    art; `Unavailable` is greyed with a reason line.
  - Every card component and Featured frame now shows its Gift button; the
    Daily Deal has none.
  - "Phone 844×390 · Gift picker" (198:3890): `GiftF` over the dimmed shop,
    with the item, the player list and the confirm row ("Gift to Alex for
    249" and SEND GIFT).
  - "Phone 844×390 · Gift received (shop closed)" (198:4320): a separate
    `ShopNoticeUI` with `NoticeH`, so the notice shows with the shop closed.

## Tests

- **`ShopRulesTests`:** intent validation, gift product mapping, applying a
  gift (each kind, restricted conversion, duplicate `giftId`, Starter already
  bought, pass already owned), and `Normalize` bounds for the new fields.
- **`ShopReceiptsTests`:** a gift receipt with a matching intent, an
  expired intent (returned to the buyer), `MessageAsync` failing (retried,
  not granted), and a retry after the message was sent (applied once).
- **Profile suite:** the `Gift` message kind processed once and confirmed
  in the recipient's save.

## Playtest acceptance

Two-player local server in Studio (Test > Clients and Servers):

1. Gift a coin pack: the buyer sees "Gift sent", the recipient's balance
   counts up with the "gifted you" toast, and the buyer's balance doesn't
   change.
2. Gift a pass: the recipient's shop shows Owned, and a run pays their
   bonus.
3. The picker greys out a player who owns the pass, and a restricted player
   for Lucky packs (Studio-only restricted flag).
4. The recipient leaves before the receipt: the gift lands on their next
   join.
5. Spam junk `Intent` payloads (bad keys, self, absent userIds, NaN): every
   one refused.
6. Phone layout: the picker and Gift buttons fit and are tappable.

## Build order

1. Data, rules and tests (`ShopRules`, `ShopReceipts`, the message kind).
2. Gifted passes in `PassOwnership` (both places).
3. Lobby server: intents and results.
4. Figma draft of the Gift button and picker, for the human's review.
5. Studio build (extend `build-shop-ui.luau`) and the client.
6. Two-player playtest.

## Risks

- **A receipt with no intent** goes to the buyer (decision table, step 3
  of the receipt). The buyer is told; it's logged for review.
- **Saving the intent adds about a second** before the prompt opens; the
  Gift button shows `...` meanwhile.
- **Release:** an older server rebuilds `Shop` from the keys it knows, so a
  server still running pre-gift code would drop `GiftedPasses`, `GiftIds`
  and the gift bindings from any profile it saves. Publish both places
  together and shut down old servers. Bumping `SCHEMA_VERSION` would make
  old servers refuse newer profiles; that's a schema change for the
  human to approve (server review, 2026-11-07).
- **A gifted pass isn't a Roblox pass.** If a pass is ever retired or
  repriced, gifted owners need the same treatment in code.
- **Roblox purchase prompts** only show the product name and price. The
  gift product names must say they're gifts (`Gift: Cargo Pod`) so the
  buyer knows what they're paying for.
