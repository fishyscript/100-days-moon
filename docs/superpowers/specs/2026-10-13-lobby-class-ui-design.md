# Lobby class shop: authored UI, personal stock, and two test classes

Date: 2026-10-13

Status: approved by the user on 2026-10-13. No implementation code or Studio instances have been changed for this work. The behavior, motion direction, and technical design below are the implementation baseline.

## Intent and boundaries

Replace the old class menu with the artist-authored `StarterGui.ClassUI` in the lobby, preserving its fonts, textures, colors, layout, and selected/stock artwork. Deliver a visually polished, touch-friendly shop that supports personal stock, permanent purchases, automatic equip, and real expedition effects.

The initial request was inspection only. The subsequent design discussion established the requirements below. This document records that agreement before implementation. Final class design, the final economy, the Coins storefront, real Robux purchases, class-specific preview models, and publishing are outside this test pass.

Source scripts remain repo-owned. Studio MCP is for inspection, testing, and necessary non-script instance changes. Both lobby and game changes must be reviewed before committing; the current checkout contains extensive unrelated work that must be preserved.

## Agreed test catalog and currency

| Display name | Internal identity proposed for compatibility | Ownership and price | Expedition behavior |
| --- | --- | --- | --- |
| Recruit | Existing `Astronaut` | Free, always owned, equipped for a new profile | Neutral modifiers; existing starter kit |
| Salvager | Existing `Prospector` | 100 Coins, initially locked on a fresh profile | Mining damage multiplier 1.15; hunger drain multiplier 1.10 |

Only these two entries appear in the new class and odds lists. Every entry remains visible whether or not it is in stock. Both selections use the existing astronaut NPC as the 3D preview until dedicated models exist.

Coins is a player-facing rename of StarDust. Keep the existing balance, pending rewards, settlement receipts, grant markers, datastore name, and internal currency keys. Update visible currency wording in the lobby, game, reward messages, and recap surfaces. This is not a balance reset or a second currency. Existing reward amounts remain unchanged during this pass.

Retaining the two internal class IDs reuses the exact existing neutral and mining/hunger mechanics. Existing Prospector ownership therefore appears as owned Salvager. Preserve other saved class ownership and legacy definitions for compatibility; do not delete purchases to create a clean test account. Hide the other entries from this test shop, and reject new shop commands targeting them. If the stored equipped ID is outside the active test catalog, expose Recruit as the effective lobby/next-expedition class without deleting the stored ownership or rewriting the stored equipped ID merely on browsing. An explicit equip/purchase updates that stored selection normally. Existing frozen expedition bindings still use their original valid legacy definitions. Separate active/selectable IDs from valid legacy IDs so these behaviors cannot be confused.

## Personal stock and daily reset

| Setting | Temporary value |
| --- | --- |
| Shared reset boundary | Midnight UTC, every 24 hours |
| Regular reroll cost | 25 Coins |
| Salvager normal availability chance | 50% |
| Salvager Lucky availability chance | 90% |
| Recruit availability | Always in stock |
| Lucky payment in this pass | Studio-only simulation; no Robux charge |

These are test values, not a finalized economy or rarity system. All values must be reachable through `GameConfig` using the existing class/menu configuration composition.

- Stock is personal. All players share the reset time, but one player's result or reroll does not affect another player.
- On first initialization and each new UTC day, roll the normal distribution. Persist the result for that player and day.
- A regular reroll replaces the current availability result and costs 25 Coins exactly once. A failed or unaffordable request leaves stock and currency unchanged.
- A Studio Lucky reroll replaces availability using the 90% chance. Its outcome uses the same server flow and save lifecycle as a regular reroll, with no currency deduction in the mock.
- Rerolls may return the same availability as before; Lucky is not a guarantee. Neither type alters ownership, equipment, class prices, or the next daily reset.
- Rejoining, reopening the menu, moving between lobby servers, or syncing state must not produce a fresh result for the same saved day and roll.
- Stock affects only an unowned class's purchase. An owned class remains equippable even when its availability badge says No Stock. Rerolls remain usable during this test pass, including after ownership, so their presentation can be exercised.
- Use the current authoritative UTC day at the start of a mutation. Serialize an expired-day refresh with purchase/equip/reroll processing. If a save spans midnight, finish confirming it before applying the next daily refresh; do not change the revision under an outstanding confirmation.
- The client countdown comes from the authoritative reset timestamp, updates on whole displayed seconds, and never creates stock locally. At expiry it requests or receives the refreshed snapshot.

The Lucky button retains the artist's gold/Robux visual direction. In Studio its price caption reads `TEST`. Outside Studio it is non-purchasable and communicates `COMING SOON`; a server check rejects the mock command. A real developer product, receipts, price, and release behavior require a later economy/monetization design.

## Element-by-element UI contract

The inspected root is a ScreenGui with 238 descendants, six main groups, three vertical scrolling lists, five sample class cards, eight sample odds rows, and separate positive/negative perk templates. It contains no scripts. The old `ExpeditionClassesUI` is a separate SurfaceGui on `Workspace.ClassDisplayPlane`.

| Artist element | Runtime purpose |
| --- | --- |
| `ClassesF` | Persistent catalog at left; exactly Recruit and Salvager for this pass |
| `ClassTemp` | Reusable card template; whole-card selection, including unavailable classes |
| `PlayerIcon` | Existing class icon as the temporary circular portrait |
| `ClassNameT` / `PriceH.CoinValueT` | Display name and configured Coin price; Recruit shows FREE |
| Card `OwnedT` | Not Owned, Owned, or Equipped, based on authoritative ownership/equipment |
| `Holder.Default` / `Holder.Active` | Artist's normal and green selected image assets; selection is only a preview |
| `StockButton` / `GreenID` / `RedID` | In Stock or No Stock state; tapping selects the card, never directly purchases it |
| `RerollB` | Normal personal stock reroll with Coin cost |
| `LuckyRerollB` | Studio mock Lucky reroll with the future Robux visual identity |
| `OddsB` | Toggle the central odds panel |
| New countdown text | Plain text below `ClassesF` and below its existing Odds tab; matching font family/weight, no new panel or icon |
| `TopInfoH.ClassH.ClassT` | Selected class display name |
| `TopInfoH.OwnedT` | Selected class ownership/equipment status |
| `PerksF.Holder.Top.T2` | Short selected-class description |
| `PlusH` / `MinH` | Actual benefit/drawback rows; quantity follows class data, not sample row count |
| `OddsF` / `ChanceH` | One row per visible class; normal percentage in grey, vertical divider, Lucky percentage in gold; small Normal/Lucky column labels |
| `CurrencyH.Holder.CoinsValueT` | Authoritative Coins balance and insufficient-funds feedback |
| `CurrencyH.Holder.IconB` | Hover/press tweens plus a local "Coin packs coming soon" status and shake (`UI.COIN_SHOP_UNAVAILABLE_TEXT`; no shop/network action, not counted as balance feedback) until the Coins shop exists |
| `BottomButtons.BackB` | Close Odds/menu as appropriate and restore the normal lobby view |
| `BottomButtons.BuyB` | BUY, EQUIP, EQUIPPED, NO STOCK, or pending/loading presentation |

Recruit's description explains that it is balanced and has no bonuses or drawbacks. Do not manufacture green/red perk rows for it. Salvager gets one benefit row (`15% more mining damage`) and one drawback row (`Hunger drains 10% faster`), with a short resource-gathering description above them. No separate rarity label is added in this pass.

Odds describe the per-class probability of being available after each corresponding roll, not mutually exclusive prize probabilities. Recruit shows 100% normal and 100% Lucky; Salvager shows 50% and 90%.

### Action states and feedback

- An unowned, in-stock class shows BUY. A successful purchase atomically debits Coins, permanently unlocks the class, and equips it. After confirmation, show EQUIPPED.
- An owned, unequipped class shows EQUIP regardless of stock. The equipped class shows inactive EQUIPPED.
- An unowned, unavailable class shows inactive NO STOCK. It can still be selected for inspection.
- An unaffordable, otherwise eligible BUY remains tappable. Shake the bottom-right balance and flash it red, then restore the authored appearance. Do not send a knowingly unaffordable debit request; the server independently checks affordability for hostile or stale requests. Apply the same feedback to an unaffordable normal reroll.
- During loading, allow local class preview and Back; show a balance/stock loading state and disable transaction actions. Preview the saved visible equipped class when ready unless the user already selected a card.
- During a pending action, suppress additional mutation requests and show saving feedback. Back remains available. Closing the UI does not cancel or replay a server mutation.
- Render success and stock-result motion only once after save confirmation. A failed or ambiguous save is not presented as a successful purchase/reroll.
- Errors use an unobtrusive text status associated with the action area and preserve the surrounding artwork. Do not rely on animation or color alone to explain rejection.

### Odds dismissal

Tapping Odds opens or closes its panel over the astronaut. While it is open, any completed tap dismisses it, including taps inside the panel or over other controls. Consume that complete gesture so it cannot also purchase, reroll, select a class, or close the whole shop. A drag that scrolls the odds list is not a dismissal tap. Do not let the tap that opened Odds immediately close it.

## Motion design

Use the approved smooth, slightly springy direction. Preserve all authored baseline colors/transparencies and restore them exactly when a transition ends or is cancelled. Suggested concrete defaults for the agreed ranges are below; expose them in menu configuration.

| Interaction | Motion |
| --- | --- |
| Open | Classes enters from left, Perks from right, bottom actions rise, top text fades/settles; 0.35 seconds with 0.04-second group stagger, overlapping the end of the camera approach |
| Hover | Interactive visual scales to 1.025 over 0.12 seconds, with slight transient brightening |
| Press | Compress to 0.96, then gently settle to the current hover/selection baseline |
| Select card | Blend into the authored green image and scale to 1.025; deselected card returns to default |
| Class details | 0.15-second content transition with small perk-row fade/lift stagger |
| Odds open | Fade plus 0.94-to-1 scale, with a small settling overshoot |
| Odds close | 0.12-second fade/scale out |
| Stock result | Approximately 0.4-second top-to-bottom badge reveal; one brief gold accent for Lucky |
| Purchase/equip success | Small green pulse and transition to EQUIPPED |
| Balance change | Initial ready value snaps into place; subsequent confirmed changes count to the new balance and retarget cleanly if interrupted |
| Insufficient funds | A few short horizontal balance-text shakes and a red flash, returning to its authored position/color over about 0.4 seconds |
| Close menu | 0.2-second outward slide/fade flowing into camera restoration |
| Countdown | Stable text updated by whole seconds; no per-tick tween |

Hover and selection share a target scale rather than multiplying. Animate visual wrappers within layout-owned rows so hover/selection does not move neighboring cards or disturb scroll canvases. Restore the baseline rather than accumulating offsets. New input cancels/replaces the relevant tween; opening, closing, respawn, camera loss, and GUI replacement invalidate stale completion callbacks.

For reduced motion, retain short fades and color/text feedback; omit spring, lift, shake, animated number counting, and camera parallax. Touch must receive press feedback without requiring hover.

## Camera, preview, and lifecycle

Reuse the existing NPC prompt, menu lifecycle, camera return, input ownership, and lobby-menu suppression. Adapt framing to the astronaut in the open center of the new ScreenGui. Both class selections display that same NPC without pretending a class-specific model exists.

Keep preview transformations client-local and restore them when the menu closes. Preserve authored NPC geometry and animation source; no script edits through Studio. The obsolete SurfaceGui must stay disabled when the replacement is active. Do not delete the old artwork during this pass.

The existing wheel/pinch zoom can remain over the exposed central preview region. UI scrolling must take priority over preview zoom, and zoom must be suspended while Odds is open. Retain the existing reduced-motion and desktop-only parallax policy, with framing checked against both side panels and the bottom actions.

Opening reveals the UI as the camera approaches, rather than adding a full new reveal delay after the existing 0.65-second camera transition. All exits restore camera, controls, prompts, other hidden UI, NPC transform/scale, and temporary presentation effects.

## Proposed module responsibilities and data flow

| File or area | Responsibility |
| --- | --- |
| `src/shared/Config/ClassConfig.luau` and `ClassMenuConfig.luau`, exposed through `GameConfig` | Visible two-class catalog, display aliases, prices, roll odds/reset constants, and motion settings |
| New `src/shared/Modules/ClassStockRules.luau` | Pure daily-window, normalization, eligibility, and roll rules; injected time/random samples for deterministic boundary tests |
| `src/shared/Modules/ClassRules.luau` | Atomic unlock-and-equip and existing ownership/equip validation; preserve canonical IDs |
| `src/server-shared/Data/ProfileTemplate.luau` and `PlayerDataService.luau` | Versioned persisted personal stock, profile access, mutation serialization, and durable confirmation |
| `src/lobby/server/Systems/ClassShopSystem.luau` | Validate requests, refresh expired stock, debit/reroll/purchase through the profile boundary, publish confirmed snapshots |
| `src/shared/Modules/ClassNetwork.luau` | Extend existing command/snapshot contract for stock, reset time, reroll actions, stable result codes, and expected revision |
| `src/lobby/client/Controllers/ClassShopController.luau` | Request correlation, one pending mutation, resync without replay, authoritative state independent of menu lifetime |
| `ClassMenuController.luau` | Prompt, camera/preview, open/close lifecycle, input ownership, and cleanup |
| `src/lobby/client/UI/ClassMenuView.luau` | Bind the artist's instance tree, render state/templates, route intent, and distinguish tap from drag |
| `src/lobby/client/UI/ClassMenuReveal.luau` | Cancellable ScreenGui entry/exit and shared presentation motion with baseline restoration |
| Existing expedition route, class state, mining, and hunger systems | Apply the already-supported Prospector modifiers to Salvager's immutable run selection |

Flow: authored StarterGui template -> PlayerGui copy -> client view binding -> class Sync -> profile/stock snapshot -> rendering. User action -> validated server command with expected revision -> one non-yielding profile mutation -> exact save confirmation -> confirmed result/snapshot -> UI feedback. Queue captures the confirmed internal class ID; the game binds it through the existing server-authorized expedition route.

### Persistence proposal

Add a top-level `ClassShop` record holding the UTC day index, roll serial, and internal-class-ID availability map. Keep it separate from `Classes` because the current class normalizer reconstructs that table and would otherwise discard stock fields. Explicitly normalize and preserve the new record in both places.

Advance the profile schema from 2 to 3 through the existing migration mechanism. Migration preserves currency, all well-formed owned IDs, equipped identity, revision, tutorial state, settlements, and unrelated fields; it initializes only the new stock record. Generate first stock when a valid lobby shop session needs it, not by giving players currency or changing ownership.

Use the existing class revision/save gate for shop mutations, including stock, so currency, ownership, equipment, and availability cannot race. Each committed mutation advances the revision once. Commands include the expected revision; stale/duplicate commands return a snapshot rather than repeating a charge. Save retries confirm the original mutation and original roll result, never redraw or debit again.

Withhold newly rolled availability and success effects until its save is confirmed. During an outstanding save, expose pending status and the last confirmed shop presentation. Preserve the existing rule that an unconfirmed mutation cannot enter a new expedition.

Daily refresh is lazy for inactive players and scheduled for active shop sessions using the same UTC boundary. It is serialized with pending mutations. No per-frame per-player scans or repeated data-store writes are needed for a countdown.

Both place readers must understand schema 3 before any eventual release. Keep schema-compatible readers for rollback after new profiles are written. Publication is a separate decision, not part of implementing or testing this design.

### Request and authority rules

Retain the existing NPC distance, alive/queue/travel checks, ready profile requirement, session identity, cooldowns, and pending-mutation restrictions. Validate action, visible catalog membership, ownership, current stock window, price, balance, and expected revision on the server. Never accept a client price, stock result, odds, RNG seed, day boundary, or class modifier.

Sync remains non-spending and initializes packet registration before server pushes. A missing action reply triggers a read/sync, not another mutation. Use explicit result codes so insufficient-funds feedback does not parse display strings. Mock Lucky must require Studio on the server even if a hostile client sends its command in a published server.

## Authored art and responsive behavior

- Bind and clone the artist's templates in the runtime PlayerGui copy; do not regenerate the look with generic frames or replace fonts.
- Keep Rojo `$ignoreUnknownInstances` on mapped GUI ancestors. Add only the agreed countdown/odds labels/divider, input wrappers, and necessary presentation containers through the repo-owned runtime path.
- Capture a native backup and an appearance baseline before any later non-script edit-mode changes. Backups are recovery artifacts, not a replacement that overwrites later artist edits.
- Keep class, perk, and odds scrolling functional. Do not let a card's aspect constraint make long content shrink unpredictably.
- Maintain the lobby's landscape orientation and device-safe areas. Check phone landscape, tablet, and desktop readability and hit targets. The initial inspection established authored constraints, not mobile acceptance.
- Unchanged text and art should match the initial appearance after motion settles; content-driven changes and the explicitly approved additions are the expected exceptions.

## Verification and acceptance

1. **Stock/profile rules:** initial day, same-day reopen/rejoin, midnight, missed days, normal/Lucky boundaries, repeat result, malformed saved state, untouched unrelated profile fields, schema migration, revision conflicts, and no charge on rejection.
2. **Transactions:** insufficient and exact Coins, purchase unlock+autoequip in one mutation, permanent owned-class equip while unavailable, duplicate requests, close/reopen while pending, save timeout/retry, stale session, stock expiry during save, and rejected live mock Lucky.
3. **Network/lifecycle:** delayed namespace/profile readiness, resync without mutation replay, stale response handling, no duplicate result animation, repeat opening/closing, respawn, camera replacement, and complete cleanup.
4. **UI:** only two test rows, correct art variants and portraits, correct normal/Lucky odds and labels, countdown placement, coin rename, every button state, plus tween-only behavior, and all approved motion.
5. **Input:** mouse, touch press/drag distinctions, every scroll list, Odds tap consumption, preview zoom hit regions, existing keyboard/gamepad exit behavior, and reduced motion.
6. **Actual expedition:** purchase/equip Salvager, verify route identity, verify 1.15 mining damage and 1.10 hunger multiplier through actual server gameplay paths, switch to Recruit and verify neutral behavior. Preserve existing opening-phase hunger protections, starting kits, death/rejoin rules, and per-run class immutability.
7. **Build/source:** focused rule and integration checks, changed-file type/format checks, lobby and game Rojo builds, and bounded diff review. Do not reformat or commit unrelated dirty work.
8. **Evidence limits:** local Studio uses the existing mock profile store. Mock tests do not establish persistence across a Studio server restart, production datastore durability, or a published cross-place journey. Report source/build, fixtures, Studio runtime, touch visuals, and any later live verification separately.

## Alternatives considered

The recommended approach adapts the existing class transaction and expedition pipeline to the artist's new view. It preserves class identities and balances while adding only the missing stock state and presentation contract.

A separate replacement economy and new class IDs would duplicate working save/route/modifier logic and require unnecessary data migration. A view-only mock would avoid persistence changes but would not meet the user's requirement that purchases/equipment and Salvager effects work in expeditions. Neither is selected.

## Review checkpoint

No further art or behavior questions are blocking the design. The technical choices requiring review are the compatibility aliases, additive schema-3 stock record, reuse of the save-confirmation boundary, and the scope of the actual expedition checks. After this spec is approved, write the implementation plan and choose its execution method. No source implementation, Studio edits, commit, push, or publication is included in this document-only step.
