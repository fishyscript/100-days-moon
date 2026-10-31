# Lobby Class UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the lobby class shop with the artist's ClassUI, persistent personal stock, polished motion, and two functional expedition classes.

**Architecture:** Adapt the existing class profile, save-confirmation, ByteNet, and expedition pipeline. Pure rules own stock and atomic mutations; the lobby server owns validation and confirmation; the client binds the authored ScreenGui and animates confirmed state. Preserve legacy ownership and internal currency identities.

**Tech Stack:** Strict Luau, Roblox GUI/TweenService, existing ByteNet and ProfileStore, Rojo, StyLua, Node-driven local Luau fixtures. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-10-13-lobby-class-ui-design.md` (approved 2026-10-13).

## Global Constraints

- Recruit = `Astronaut`, free and always owned; Salvager = `Prospector`, 100 Coins, mining damage 1.15 and hunger drain 1.10. Only these two appear in the shop.
- Personal stock resets at midnight UTC every 86,400 seconds; normal reroll costs 25 Coins; Salvager availability is 50% normal / 90% Lucky, Recruit 100% / 100%.
- Lucky is Studio-only simulation with `TEST`; outside Studio show `COMING SOON` and reject its command on the server. No developer product or real payment.
- Coins is a visible rename of StarDust. Preserve internal keys, balances, rewards, receipts, datastore identity, legacy class ownership, and frozen expedition bindings.
- Purchases permanently unlock and auto-equip in one mutation. Owned classes can equip without stock. Never repeat a debit or redraw stock during save retries.
- Preserve artist fonts, images, colors, and settled layout; generate runtime additions from authored templates. Keep the old art disabled and available.
- Countdown is text only below ClassesF and its Odds tab. Odds shows grey normal percentage, thin divider, gold Lucky percentage; completed taps dismiss and consume, scrolling does not.
- Use GameConfig composition for balance and motion constants. Every new Luau file starts with `--!strict`; no package or vendor edits.
- Phone landscape, tablet, desktop, touch, reduced motion, and complete cancellation/restoration are acceptance requirements.
- All scripts remain repo-owned. No Studio script-source writes. No commit, push, or publication before the user's applicable review/authorization.
- Preserve the current dirty checkout. Test results must distinguish fixtures/builds, Studio mock runtime, real touch visuals, and published durability.

## Review Focus

1. A save straddles midnight: confirm its exact roll/revision, then refresh once; no second debit or hidden reroll. Tasks 2–3.
2. An old response or delayed callback arrives after close/reopen: no state regression, duplicated result animation, or destruction of the new session. Tasks 3 and 5.
3. A touch starts on BUY behind Odds, or turns into a scroll/pinch: no click-through, accidental transaction, dismissal during scrolling, or UI-driven camera zoom. Tasks 4–5.
4. A schema-2 profile owns/equips a hidden legacy class: retain saved ownership/identity while exposing Recruit for the next lobby expedition; existing frozen legacy runs remain valid. Tasks 1–2 and 6.
5. A purchase consumes the exact available balance, or a retry follows a lost reply: unlock and equip once, show the confirmed zero balance, and never replay spending during Sync. Tasks 1–3.

---

## File and interface map

| Area | Files and responsibility |
| --- | --- |
| Catalog / rules | `src/shared/Config/ClassConfig.luau`, new `src/shared/Modules/ClassStockRules.luau`, existing `ClassRules.luau`: visible catalog, deterministic stock, atomic validated mutation |
| Persistence | `src/shared/Config/FoundationConfig.luau`, `src/server-shared/Data/ProfileTemplate.luau`, `PlayerDataService.luau`: schema 3 and existing session/revision save gate |
| Protocol / authority | `src/shared/Modules/ClassNetwork.luau`, `src/lobby/server/Systems/ClassShopSystem.luau`, `src/lobby/client/Controllers/ClassShopController.luau`: requests, confirmed snapshots, daily scheduling, reconciliation |
| Authored presentation | `src/shared/Config/ClassMenuConfig.luau`, `src/lobby/client/UI/ClassMenuView.luau`, `ClassMenuReveal.luau`, `src/lobby/client/Controllers/ClassMenuController.luau`, `lobby.project.json`: templates, motion, input, camera lifecycle |
| Currency copy | `src/shared/UI/Foundation/FoundationApp.luau`, `MoonViews.luau`, shop status copy, `docs/DESIGN.md`: visible Coins wording only |
| Verification | Existing server-shared and lobby client tests; new `ClassStockRulesTests.luau`; tracked `tools/class-shop/` runners adapted from the inspected local fixtures; existing zoom harness |

Define shared types beside their owning implementation; import them rather than copying divergent shapes. `ClassStockRules.StockState` is `{ Day: number, RollSerial: number, Available: {[string]: boolean} }`; uninitialized Day is -1. `ClassRules.ShopAction` is `"Refresh" | "Unlock" | "Equip" | "Reroll" | "LuckyReroll"`. An action's result is a stable string code, separate from its display message.

`ClassNetwork.Snapshot` extends the existing fields with `snapshotSequence: number`, `stockReady: boolean`, `stockDay: number`, `stockRollSerial: number`, `inStockClassIds: {string}`, `resetAt: number`, `luckyAvailable: boolean`, `resultRequestId: number`, and `resultCode: string`. `requestId` correlates the current packet reply; `resultRequestId` identifies the transaction outcome, retained with its code in Sync replies so a lost outcome can be recovered without replay. Use 0 when no transaction outcome exists. Keep `starDust` as the internal numeric field. During saving, these presentation fields and `revision` describe the last confirmed state; `busy` is true. `ready` describes profile readiness, `stockReady` describes confirmed current-day stock. Disable transactions unless both are true and no request is pending.

Commands retain action/requestId/classId and add `expectedRevision: number` and `shopOpen: boolean`. Sync is non-spending; it may initiate server-owned expired-stock housekeeping for a valid active shop session. It never replays a purchase or paid reroll. The `shopOpen` hint controls scheduling only and grants no authority.

## Execution preflight

- [ ] Read this plan, its spec, AGENTS.md, and docs/DESIGN.md. Inventory current git status and hashes of every task-owned file into `tmp/class-shop/baseline/`; existing modifications are the baseline, not changes made by this feature.
- [ ] Apply `superpowers:using-git-worktrees` at execution time. If creating an isolated checkout, carry the current working-tree baseline using a binary diff plus exact untracked-file copies, and preserve ignored dependencies separately; a clean HEAD alone omits required current class/lobby work. Record the source hashes and copy back only task-owned changes after confirming the originals still match. Do not commit the user's unrelated work to manufacture a baseline.
- [ ] Confirm lobby place **92212675925524** and game place **114300851838412** through the current Studio inventory before any Studio action. The earlier lobby connection ID was `de72a62e-7c31-47c1-a83b-a5b363004ad2`; rediscover if it changed.
- [ ] Preserve a native ClassUI/old-menu backup and an appearance/property baseline before changing mapped edit-time GUI properties. Store recovery artifacts under `assets/ui/lobby-authored-2026-10-13/`; retain image IDs, FontFace values, positions, sizes, transparencies, constraints, and template paths.
- [ ] Verify local Node, Rojo, StyLua, and `tmp/class-integration/luau-cli/luau.exe` are available. New tracked runners accept `LUAU_BIN`, with this existing binary as the local default; never download/install tools silently.

### Task 1: Two-class compatibility and pure stock transactions

**Files:** Modify `src/shared/Config/ClassConfig.luau`, `src/shared/Modules/ClassRules.luau`, `src/server-shared/Tests/ClassRulesTests.luau`, `ClassRouteTests.luau`, `ExpeditionClassTests.luau`; create `src/shared/Modules/ClassStockRules.luau`, `src/server-shared/Tests/ClassStockRulesTests.luau`, `tools/class-shop/run-rules-tests.mjs`.

**Interfaces:**
- `ClassConfig.SHOP_ORDER: {string}` contains Astronaut/Prospector; retain ORDER/DEFINITIONS for legacy validity. Add structured benefit/drawback text for the visible classes and configured stock odds/cost/reset interval.
- `ClassStockRules.GetDay(now: number): number`, `GetResetAt(now: number): number`, `Normalize(value: any): StockState`, `IsCurrent(stock: StockState, now: number): boolean`, `Roll(now: number, serial: number, lucky: boolean, sample: () -> number): StockState`.
- Preserve `ClassRules.IsValidClassId` for all legacy definitions. Add `IsShopClassId(classId: any): boolean`; make `GetEquippedClassId(classes: any): string` return only a visible owned class or Astronaut, without modifying persisted classes.
- Add `ClassRules.TryShopMutation(data: any, action: ShopAction, classId: string, expectedRevision: number, now: number, luckyAllowed: boolean, sample: () -> number): (boolean, string)`. It performs no yielding; successful refresh/unlock/equip/reroll advances Classes.Revision once. Existing TryPurchase becomes unlock-plus-equip; new shop boundary rejects non-shop IDs and unavailable purchases.

- [ ] **Write regression tests and a focused runner.** Adapt the existing `tmp/class-integration/run-pure-tests.mjs` module loader into the tracked runner, loading current source and server-shared rule suites. Keep controller packet doubles for Task 3 separate from pure rule tests. Add these assertions to named cases (fixtures use ProfileTemplate-shaped tables):

  ```lua
  -- midnight_windows_and_odds_boundaries
  assert(Stock.GetDay(86399) == 0 and Stock.GetDay(86400) == 1)
  assert(Stock.GetResetAt(86400) == 172800)
  assert(Stock.Roll(1, 1, false, function() return 0.499 end).Available.Prospector)
  assert(not Stock.Roll(1, 1, false, function() return 0.5 end).Available.Prospector)
  assert(Stock.Roll(1, 1, true, function() return 0.899 end).Available.Prospector)
  assert(not Stock.Roll(1, 1, true, function() return 0.9 end).Available.Prospector)
  -- exact_balance_unlocks_and_equips (in-stock data, 100 Coins, revision 7)
  assert(Rules.TryShopMutation(data, "Unlock", "Prospector", 7, 1, false, sample))
  assert(data.Currencies.StarDust == 0 and data.Classes.Owned.Prospector)
  assert(data.Classes.Equipped == "Prospector" and data.Classes.Revision == 8)
  -- hidden_legacy_selection_is_preserved
  assert(Rules.IsValidClassId("Medic") and not Rules.IsShopClassId("Medic"))
  assert(Rules.GetEquippedClassId(legacy.Classes) == "Astronaut")
  assert(legacy.Classes.Equipped == "Medic" and legacy.Classes.Owned.Medic)
  ```

- [ ] **Run red:** `node tools/class-shop/run-rules-tests.mjs`; require failures from absent stock APIs/new behavior, not a broken loader. Record the failing case names.
- [ ] **Implement the catalog and rule interfaces.** Reuse canonical IDs/icons/modifiers. Roll independently per class with `sample() < chance`; Recruit is always true and consumes no RNG. Normalize invalid numbers/tables to uninitialized state; same-day valid stock is unchanged; missing/malformed required availability invalidates the record. Treat a future saved day as invalid at the current-time check. Successful refresh uses normal odds and increments RollSerial; rerolls keep the current day/reset boundary. Refresh and paid action are separate serialized mutations.
- [ ] **Extend the same suite for rejection invariants:** 99 Coins cannot buy; 24 cannot reroll; exactly 25 leaves zero; stale revision, no stock, hidden class, unknown action, invalid/non-finite profile data, and live Lucky leave the full input unchanged. Owned Prospector equips with no stock. Same-day Refresh makes no change; skipped days refresh once; same-result rerolls still charge once. Preserve all valid legacy modifiers and unknown well-formed owned IDs during normalization. Reject stale stock with `StockExpired` rather than spending against it. Mutation result codes include `StockRefreshed`, `Rerolled`, `LuckyRerolled`, `NoStock`, `StockExpired`, `StaleRevision`, `LuckyUnavailable`, plus existing class outcomes.
- [ ] **Run green:** the focused rule runner exits 0 and prints each suite name with PASS. Review the task-only diff; keep a review checkpoint, not a commit.

### Task 2: Schema-3 stock persistence and durable mutation gate

**Files:** Modify `src/shared/Config/FoundationConfig.luau`, `src/server-shared/Data/ProfileTemplate.luau`, `PlayerDataService.luau`, `src/server/Tests/FoundationDataTests.luau`; create `tools/class-shop/run-profile-tests.mjs`, `tools/class-shop/profile-tests.luau`. Also run the existing `src/server/Tests/RunSettlementRulesTests.luau` unchanged.

**Interfaces:** Consume Task 1's StockState/TryShopMutation. Add top-level `PlayerProfileData.ClassShop: StockState`, template Day -1 / RollSerial 0 / empty Available, and schema version 3. Add `PlayerDataService.MutateClassShop(player: Player, action: ShopAction, classId: string, expectedRevision: number, now: number, luckyAllowed: boolean, sample: () -> number): (boolean, string, number, number?)`; return changed, resultCode, revision, profileSessionId. Retain `IsClassMutationCurrent` and `ConfirmClassRevision` signatures.

- [ ] **Write failing migration/save cases.** Promote the inspected local `tmp/class-integration/run-profile-boundary-tests.mjs` and its `profile-boundary-tests.luau` fixture to the tracked paths. Load actual modules, use a controllable store and scheduler, and add a player-data-only suite selector so this task does not depend on the new server protocol. Include FoundationDataTests and RunSettlementRulesTests in the source map, updating only the former's schema-2 expectation to 3. Inject UTC time and RNG as well as the existing monotonic clock. For schema-2 data with 321 Coins, legacy Medic equipped, owned Prospector, tutorial completion, pending recap, receipt ledgers, and unrelated Unlocks, assert:

  ```lua
  assert(loaded.SchemaVersion == 3 and loaded.Currencies.StarDust == 321)
  assert(loaded.Classes.Equipped == "Medic" and loaded.Classes.Owned.Prospector)
  assert(loaded.ClassShop.Day == -1 and loaded.ClassShop.RollSerial == 0)
  assert(loaded.Tutorial.CompletedMask == before.Tutorial.CompletedMask)
  assert(loaded.RecentSettledRunIds[1] == before.RecentSettledRunIds[1])
  assert(loaded.PendingRunRecap.runId == before.PendingRunRecap.runId)
  ```

- [ ] **Run red:** `node tools/class-shop/run-profile-tests.mjs data`; require a schema/new-mutation assertion failure.
- [ ] **Implement migration and mutation boundary.** Extend the existing 2→3 migration/normalization without replacing unrelated tables. Normalize ClassShop on both lobby/game reads. Mutate only an active current profile with no class mutation pending; call Task 1 rules, set the existing pending attribute before publishing, return the existing session/revision token. Update callers to this single boundary in Task 3; remove obsolete purchase/equip wrappers only after confirming no remaining callers. Save confirmation checks the exact revision in LastSavedData and retains the gate on ambiguous saves.
- [ ] **Exercise durability failures.** Dropped save, wrong-revision save, and delayed save must not confirm; retries must not re-run rules or RNG. A second mutation is Busy and does not debit. A reconnect with the same saved ClassShop does not reroll; a new session invalidates the old callback. Schema 3 survives reconcile/normalization; newer unsupported schemas remain rejected. Check a second player's balance/stock remains untouched. Save spanning midnight keeps its revision until confirmed; the next Refresh then advances once.
- [ ] **Run green:** `node tools/class-shop/run-profile-tests.mjs data` and Task 1 runner exit 0. Record that this is fixture-backed durability, not production datastore proof. Review the task-only diff without committing.

### Task 3: Confirmed server/client shop flow

**Files:** Modify `src/shared/Modules/ClassNetwork.luau`, `src/lobby/server/Systems/ClassShopSystem.luau`, `src/lobby/client/Controllers/ClassShopController.luau`; extend `tools/class-shop/profile-tests.luau`; create `tools/class-shop/run-controller-tests.mjs` using the packet/scheduler doubles from the inspected pure runner.

**Interfaces:** Consume Task 2's MutateClassShop/save gate. Network actions remain Sync=1, Unlock=2, Equip=3; add Reroll=4 and LuckyReroll=5. Use the command/Snapshot types defined in the interface map. Preserve `GetSnapshot(): Snapshot`, `OnChanged(callback: (Snapshot) -> ()): RBXScriptConnection`, `Sync(): ()`, `RequestAction(classId: string): boolean`; add `RequestReroll(lucky: boolean): boolean` and `SetMenuOpen(open: boolean): ()`.

- [ ] **Add failing flow cases.** Test real ClassShopSystem against fixture players/NPC/queue/store. Duplicate Unlock with expectedRevision 7 produces one debit and one auto-equip; confirm then replay revision 7 and assert `StaleRevision`. A stale paid reroll likewise consumes only 25 Coins once. During delayed save assert published balance, ownership, stock, and revision equal the last confirmed presentation, busy=true, and no success result. After confirmation assert the new result appears once. Add old/new client response order and timeout cases:

  ```lua
  -- delayed_snapshot_does_not_regress (deliver sequence 10, then 9)
  assert(controller.GetSnapshot().snapshotSequence == 10)
  -- timeout_reads_without_replaying
  assert(sent[#sent].action == Network.Action.Sync)
  assert(unlockSendCount == 1 and rerollSendCount == 0)
  -- expiry_waits_for_confirmation
  assert(rngCalls == callsAfterOriginalRoll and liveRevision == pendingRevision)
  ```

- [ ] **Run red:** `node tools/class-shop/run-profile-tests.mjs shop` and `node tools/class-shop/run-controller-tests.mjs`; identify absent fields/actions or failed race assertions.
- [ ] **Implement server flow.** Keep packet registration through first Sync and all existing readiness, alive/proximity, queue/travel, session, cooldown, and pending checks. Validate packet value types/ranges and shop IDs; the client never supplies prices/time/odds/results. Use server UTC and one server RNG callback. Expired stock queues one Refresh, confirms it, then publishes `StockExpired`/refreshed state so the user acts against a new revision; never silently replay the rejected spend. Schedule one cancellable midnight wake for active, valid shop sessions, and refresh lazily otherwise. Recheck session, proximity, queue/travel and pending gate before housekeeping; after a pending save confirms, process any due refresh before permitting another spend. Cache deep copies of the confirmed class-shop presentation per profile session; establish busy/cache state before invoking MutateClassShop so its snapshot callback cannot expose the unconfirmed mutation. Currency-only snapshots may update confirmed balance when no shop save is pending. Retain the terminal resultRequestId/code for subsequent Sync recovery. Teardown scheduler/state on leave.
- [ ] **Implement client reconciliation.** Sequence server snapshots monotonically per player connection; compare uint32 sequences with modular half-range ordering, including wraparound tests. Ignore stale snapshots, deep-copy array fields, and preserve one awaiting mutation beyond view lifetime. Clear awaiting for a terminal matching resultRequestId, including when received through Sync; a pending reply or unrelated outcome must not clear it. A timeout makes the local state unavailable and sends Sync without forgetting which transaction needs resolution. Initial/loading/expired stock disables spending. Closing only updates shopOpen and presentation, never cancels/replays a transaction. Local insufficient balance returns false; the view supplies feedback. Authoritative `InsufficientFunds` also triggers that feedback without parsing text. Supply `luckyAvailable` from server IsStudio only. Test both a lost success reply and a lost rejection reply recovered by Sync, without any extra mutation send.
- [ ] **Run green and hostile-input cases.** Run both new commands plus Tasks 1–2. Cover far/dead/queued/travel, invalid action/ID/revision, delayed namespace/profile readiness, spam cooldown, normal and Lucky same-result rolls, non-Studio Lucky, midnight with a pending reroll, reconnect, lost reply, and independent players. Expected all suites PASS, no extra debit/save/RNG invocation. Review the task diff without committing.

### Task 4: Bind the authored UI, full element behavior, and touch gestures

**Files:** Modify `src/lobby/client/UI/ClassMenuView.luau`, `src/shared/Config/ClassMenuConfig.luau`, `src/lobby/client/Tests/ClassShopViewTests.luau`, `src/shared/UI/Foundation/FoundationApp.luau`, `MoonViews.luau`, `docs/DESIGN.md`.

**Interfaces:** `ClassMenuView.new(gui: ScreenGui, config: Config, onClose: () -> (), onAction: (string) -> (), onReroll: (boolean) -> ()): View`. Preserve SetInteractive/SetClass/SetShopSnapshot/Destroy; add `IsOddsOpen(): boolean`, `CloseOdds(): boolean`, `IsPreviewPoint(point: Vector2): boolean`. View snapshots use Task 3's Snapshot type. Local previews never mutate server ownership/equipment. Transaction feedback belongs to the view; it forwards only eligible intents.

- [ ] **Port and expand failing Studio view tests.** Clone actual ClassUI for each test and destroy clones in cleanup. Assert exactly two class/odds rows, selected-image IDs from Holder.Active/Default, actual positive/negative row counts, normal/Lucky column values, all action states, plain countdown placement, and unchanged authored font/image/settled geometry. Replace the old unaffordable-button-disabled test with tappable feedback/no-send. Replace fixed old row-height tests with authored baseline comparison. Keep explicit pre-ready selection when the saved snapshot arrives. Named cases include:

  ```lua
  assert(buyLabel.Text == "BUY" and buyButton.Interactable) -- 99 Coins, in-stock Salvager
  assert(actionCalls == 0 and balanceFeedbackCount == 1) -- after that tap
  assert(buyLabel.Text == "EQUIP") -- owned Salvager with No Stock
  assert(recruitPlusRows == 0 and recruitMinusRows == 0)
  assert(salvagerPlusRows == 1 and salvagerMinusRows == 1)
  assert(oddsNormalText == "50%" and oddsLuckyText == "90%")
  assert(not oddsVisible and actionCalls == 0) -- completed tap on BUY behind Odds
  ```

- [ ] **Run red in a lobby Play client after Rojo sync:** `require(game.Players.LocalPlayer.PlayerScripts.Client.Tests.ClassShopViewTests).Run()`; expect old binding/assertion failure. If tool execution identity cannot require the synced test, use the normal repo-owned test/bootstrap route; do not inject script Source or claim a skipped test passed.
- [ ] **Implement template binding and state rendering.** Bind the six named artist groups from the spec. Use one class/odds/positive/negative authored template as needed; hide unused sample clones only in PlayerGui. Whole-card transparent hit surfaces select without replacing art. Preserve relative constraints/list ownership; visual wrappers may animate independently. Recruit shows FREE; balance and price use Coins; selected status uses Not Owned/Owned/Equipped. Buy states are BUY/EQUIP/EQUIPPED/NO STOCK/loading/saving; pending suppresses mutations but allows Back. Render description/perks, odds headers/divider, TEST/COMING SOON, and the text-only reset clock. Use authoritative resetAt with `Workspace:GetServerTimeNow()` and once-per-second text changes; request Sync at expiry once per expired boundary. IconB emits no shop/network action; it only shows the local `UI.COIN_SHOP_UNAVAILABLE_TEXT` status with feedback motion until a Coins shop exists.
- [ ] **Implement gesture ownership.** A completed tap while Odds is open dismisses and consumes the entire pointer gesture before any control intent. The opener gesture cannot dismiss it. Track pointer identity, movement threshold in configuration, focus loss, and multi-touch; scroll drag/wheel/pinch do not count as taps. All button handlers share this guard rather than relying solely on GUI event ordering. Preserve list scrolling. IsPreviewPoint returns false over every visible UI panel/control or when Odds is open; safe central NPC space alone is true.
- [ ] **Rename visible currency copy.** Update user-facing StarDust strings in FoundationApp/MoonViews and shop copy to Coins, including earned-reward/recap text. Search remaining strings and classify visible copy versus retained identifiers/analytics/receipts; do not rename internal schema or change reward amounts. Update only the affected economy/class paragraphs of docs/DESIGN.md.
- [ ] **Run green:** ClassShopViewTests returns `{casesTested = positive_count}` without errors. Exercise taps inside/outside Odds, underlying Back/BUY/reroll/card, scroll and multi-touch. Capture fixture/Studio evidence separately; real touch acceptance occurs in Task 6. Review the bounded diff without committing.

### Task 5: Motion, ScreenGui lifecycle, and NPC framing

**Files:** Modify `src/lobby/client/UI/ClassMenuReveal.luau`, `ClassMenuView.luau`, `src/lobby/client/Controllers/ClassMenuController.luau`, `src/shared/Config/ClassMenuConfig.luau`, `lobby.project.json`, `src/lobby/client/Tests/ClassMenuFlowTests.luau`, `tools/onboarding/run-class-shop-zoom-tests.mjs`.

**Interfaces:** `ClassMenuReveal.new(gui: ScreenGui, config: Config): Reveal`; preserve `Open(isCurrent: () -> boolean, reducedMotion: boolean): boolean`, Close with the same signature, Cancel/Restore/Destroy. Preserve ClassMenuController Open/Close/GetState/SelectClass public methods. Consume Task 4's view and preview-hit APIs plus Task 3 SetMenuOpen.

- [ ] **Write failing lifecycle/motion cases.** Port flow tests from old SurfaceGui/plane/glitch assertions. Check ordinary/reduced motion and exact baseline restoration after cancelled opening, cancelled close followed by immediate reopen, GUI replacement, respawn, camera replacement, and focus loss. Add assertions that an old close callback cannot hide the new GUI/reset its camera, every UIScale settles at its intended baseline, and reduced-motion toggling mid-tween removes displacement/counting. Update the offline zoom test's obsolete expectation that pinch over UI zooms; add center hit, all list hit regions, and Odds-open guards.
- [ ] **Run red:** `node tools/onboarding/run-class-shop-zoom-tests.mjs` plus lobby-client `require(game.Players.LocalPlayer.PlayerScripts.Client.Tests.ClassMenuFlowTests).Run()`; require failures attributable to the new lifecycle/input contract.
- [ ] **Implement cancellable motion.** Cache authored baselines once per bound view; cancel owned tweens and invalidate delayed callbacks with session/generation tokens. Configure open 0.35s/stagger 0.04s, hover 1.025/0.12s, press 0.96, selection 1.025, details 0.15s, odds opening scale 0.94/closing 0.12s, stock reveal ~0.4s, insufficient-funds shake/red ~0.4s, and close 0.2s. Use shared target scale for selection/hover. Add the brief Lucky gold accent, confirmed buy/equip green pulse, and retargetable coin counting; first ready balance snaps. Detect each confirmed revision/result once and do not replay success merely on view creation or Sync. Reduced motion uses short fades/color and immediate numeric endpoints with no spring/lift/shake/parallax. Countdown receives no tween.
- [ ] **Adapt controller and Rojo mapping.** Bind `ClassUI` ScreenGui and remove old SurfaceGui-only Root/Adornee/Brightness/plane-centering requirements. Keep the existing astronaut for both classes, local NPC restoration, Q/gamepad Back, movement/camera/prompt/HUD suppression and cleanup. Start the 0.35s reveal so it overlaps the end of the existing 0.65s camera approach; do not add the whole reveal afterward. Exit animation overlaps existing camera return and force cleanup remains immediate. Preserve mouse wheel/pinch bounds but require preview-hit ownership for every relevant gesture; list scrolling wins. Explicitly map new ClassUI Enabled=false/ResetOnSpawn=false and old ExpeditionClassesUI Enabled=false with `$ignoreUnknownInstances: true`; keep StarterGui unknown-instance preservation. Map state properties only, never the artist descendants.
- [ ] **Run green:** zoom fixture and both client view/flow suites pass. Compare settled geometry/font/image/transparency to backup; inspect rapid select/hover/press, odds reopen, price feedback interruption, balance retarget, close/reopen, and toggling reduced motion. Keep motion acceptance distinct from mocked scheduling tests. Review the task-only diff without committing.

### Task 6: Expedition, device, build, and final evidence

**Files:** Extend `src/server-shared/Tests/ClassRouteTests.luau`, `ExpeditionClassTests.luau`, `ExpeditionClassStateTests.luau` where their existing assertions do not cover the approved path. Update `docs/CLASS_INTEGRATION.md` and create `docs/LOBBY_CLASS_UI_VERIFICATION.md`. Existing `PartyQueueSystem`, `ExpeditionClassState`, `MiningSystem`, `HungerSystem`, `ClassSystem`, and `LoadoutSystem` are integration inspection targets; change them only if a new failing acceptance case exposes a gap.

**Interfaces:** Queue continues to capture `PlayerDataService.GetEquippedClassId(player): string` only after mutation confirmation. Frozen expedition class state continues to supply `GetModifier(player, modifierId): number`; legacy valid run bindings are never filtered through shop-only membership.

- [ ] **Add missing expedition acceptance assertions before any fixes.** Buy/auto-equip Prospector, confirm save, build the authorized route, bind the game run once, and assert mining/hunger modifiers 1.15/1.10. Subsequent lobby equips must not alter the frozen run. Explicit Recruit equip produces 1/1 next run. Hidden stored Medic yields Astronaut in a newly created lobby route while a previously frozen Medic run still retains its Medic definition. Check existing opening hunger protection and one-time kit/death/rejoin cases remain unchanged.
- [ ] **Run the focused offline suite:** `node tools/class-shop/run-rules-tests.mjs`, `node tools/class-shop/run-profile-tests.mjs all`, `node tools/class-shop/run-controller-tests.mjs`, and `node tools/onboarding/run-class-shop-zoom-tests.mjs`. Each must exit 0 with named PASS results. Fix only newly exposed feature failures and rerun affected suites.
- [ ] **Format/compile/analyze only the scoped files.** Run StyLua on task-modified Luau files and `stylua --check` on that same list; run the existing Luau compiler per file. Run the configured Roblox-aware typecheck if available and distinguish pre-existing dependency/project diagnostics from new file errors; a syntax compile alone is not type validation. Run `git diff --check` on task-owned paths. No blanket formatting of the dirty repository.
- [ ] **Build both place graphs:** `rojo build lobby.project.json -o tmp/class-shop/lobby-class-ui.rbxlx` and `rojo build default.project.json -o tmp/class-shop/game-class-ui.rbxlx`; both exit 0. These are code-graph builds and do not prove inclusion or appearance of Studio-authored art. Confirm schema-3 readers are present in both artifacts. Do not publish either artifact.
- [ ] **Verify lobby runtime and responsive visuals.** Sync source through the existing Rojo workflow to the confirmed lobby, keep authoring backup intact, and run view/flow suites in the normal Play client. Exercise fresh/owned/exact-balance/insufficient/out-of-stock/pending/error/normal-reroll/Lucky states. Check phone landscape (including a compact phone), tablet, and desktop screenshots for readable text, safe-area bounds, countdown below Odds, all scroll lists, button hit targets, NPC framing, and every motion endpoint. Perform actual touch input or report that touch acceptance remains pending; mouse-emulated fixtures alone are insufficient.
- [ ] **Verify actual expedition consumers.** In the confirmed game Studio instance, use existing server-authorized QA/bootstrap paths and test data to bind Salvager/Recruit runs. Inspect authoritative mining damage and hunger changes through the real MiningSystem/HungerSystem paths, controlling other tool/opening modifiers. Compare Salvager against Recruit for 1.15 mining / 1.10 hunger ratios; do not call isolated GetModifier assertions gameplay proof. Preserve normal kits, opening protections, and immutable bindings. A published cross-place journey is outside this pass; document it as pending rather than simulate its proof.
- [ ] **Record evidence and review.** Write exact commands, timestamps, pass/fail counts, screenshots, place IDs, migration cases, and remaining limitations in the verification doc. Separate source/build, packet/store fixtures, Studio mock runtime, real touch/device, and production evidence. Review task-only diff against captured baseline and have a fresh reviewer check the complete feature for save races, client authority, gesture leaks, and authored-art regressions. Present the reviewable diff and any remaining acceptance gaps to the user; leave changes uncommitted and unpublished.

## Execution choice

Recommended: **Subagent-driven**, with one implementer and a fresh reviewer for each of the six tasks. The save, protocol, and view interfaces have dependencies, so complete them in order; independent read-only inspections and focused test investigation can run in parallel. This spends more review context but catches persistent purchase/stock mistakes before presentation work builds on them.

Alternative: **Native**, where the primary agent implements the plan in this session and a fresh reviewer checks the complete feature at the end. This uses less agent context but postpones independent review of the persistence/protocol changes.

## Plan self-review

- Spec coverage maps catalog/stock/persistence to Tasks 1–3, every authored element/currency word/gesture to Task 4, motion/camera/cleanup to Task 5, and real gameplay/device/evidence requirements to Task 6.
- All five Review Focus conditions have named/asserted tests in their owning tasks. Existing incompatible active-shop catalog fixtures, unaffordable-disable, SurfaceGui, and over-UI-pinch assertions are explicitly replaced; legacy definition/route coverage remains.
- Interfaces use the same StockState, ShopAction, Snapshot, revision, resultCode, and view lifecycle names throughout. Existing internal StarDust names and valid legacy IDs remain intentional.
- No implementation source, Studio mutation, real payment, commit, push, or publication is authorized by creating this document. Implementation follows the approved plan and chosen execution method.
