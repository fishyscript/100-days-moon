# I16 / I14 pickup investigation

Investigation date: 2026-10-17. Source checkout HEAD: `a0afe3ed89f8cf0aae81d5c7f46158d5180a0515`; working-tree files were inspected, so HEAD alone does not identify all inspected content. Read-only investigation; no Studio actions, gameplay tests, source edits, or commits. Only this findings file was created.

Evidence: October 12–13 tester reports supplied in the task; backlog entries `docs/qa/2026-10-17-qa-test.md:59-60`. **Observed** below means observed in source, not reproduced in Play. **(verify)** marks a hypothesis or an outstanding native check. A tester-specific root cause cannot be established without the failing item's identity and live state.

Graphify queries preceded source inspection and located the interaction, world-item, placement, loadout, storage, upgrade, and UI paths. The graph is a navigation aid; citations below refer to source lines actually read. Filename citations resolve to these paths:

| Filename | Path |
|---|---|
| InteractionController.luau | `src/client/Controllers/InteractionController.luau` |
| WorldItemSystem.luau | `src/server/Systems/WorldItemSystem.luau` |
| WorldItemPlacementRules.luau | `src/server/Modules/WorldItemPlacementRules.luau` |
| ItemModelFactory.luau | `src/server/Modules/ItemModelFactory.luau` |
| LoadoutSystem.luau | `src/server/Systems/LoadoutSystem.luau` |
| SackSystem.luau | `src/server/Systems/SackSystem.luau` |
| RunState.luau | `src/server/Systems/RunState.luau` |
| UpgradeSystem.luau | `src/server/Systems/UpgradeSystem.luau` |
| Oxygen.luau | `src/server/Systems/Oxygen.luau` |
| BraceletOnboardingSystem.luau | `src/server/Systems/BraceletOnboardingSystem.luau` |
| RunOpeningRules.luau | `src/shared/Modules/RunOpeningRules.luau` |
| CraftingOutputRules.luau | `src/shared/Modules/CraftingOutputRules.luau` |
| UpgradeCatalog.luau | `src/shared/Modules/UpgradeCatalog.luau` |
| BraceletOnboardingRules.luau | `src/shared/Modules/BraceletOnboardingRules.luau` |
| Network.luau | `src/shared/Modules/Network.luau` |
| GameConfig.luau | `src/shared/Config/GameConfig.luau` |
| HotbarController.luau | `src/client/Controllers/HotbarController.luau` |
| HelmetVisorHUDController.luau | `src/client/Controllers/HelmetVisorHUDController.luau` |
| FoundationApp.luau | `src/shared/UI/Foundation/FoundationApp.luau` |
| DropActionHint.luau | `src/shared/UI/Foundation/DropActionHint.luau` |

## 1. Pickup refusal inventory and feedback

### Separate the operations first

- **Carry/grab:** `BeginDrag` moves a world item into `Dragged`; it is not an inventory acquisition. The server sets drag ownership and anchors the handle while carrying. `WorldItemSystem.luau:1404-1496`.
- **Acquire a tool:** `Pickup` validates the item and calls starter-pickaxe acquisition or `LoadoutSystem.TryAddItem`, then consumes the world object. **Use/equip an upgrade:** `Use` invokes the upgrade handler, with special T1 bracelet redemption. `WorldItemSystem.luau:2098-2156`.
- **Store:** a separate `SackRequest` transfers the item into bracelet storage. Resources are storable and not hotbar pickups; ground tools are hotbar pickups and not storable. `WorldItemSystem.luau:348-363`, `WorldItemSystem.luau:398-411`; `SackSystem.luau:290-326`.

Thus “cannot pick up” can mean no target, no carry, carry with no movement, refused hotbar acquisition, or refused storage. These have different causes.

### Feedback legend

- **C — client omission:** no refusal message or sound in that path. Selection failure normally removes/omits hover highlight, item name, and contextual labels; this is a visual absence, not an explanation. Selection/presentation wiring: `InteractionController.luau:1664-1712`, `InteractionController.luau:1445-1464`, `InteractionController.luau:476-507`.
- **D — drag result only:** server sends a `DragState` reason, but the client does not display or sound the reason. A rejected grab clears pending/highlight state; a rejected equip/use while already carrying can re-acknowledge the current carry instead. That continuing carry is feedback, but does not explain refusal. `WorldItemSystem.luau:730-740`, `WorldItemSystem.luau:2257-2263`; `InteractionController.luau:2685-2767`. Codes are only `Invalid`, `TooFar`, `Busy`, `NotAlive`, `Stale` plus success `None`: `Network.luau:82-89`.
- **S — storage result only:** server sends a `SackResult` reason. The inspected consumer plays an equip sound only on successful storage and has no failure branch. Store success also updates replicated count/top-item attributes and hotbar presentation. No reason text/sound for refusals in these paths. `SackSystem.luau:232-239`, `SackSystem.luau:284-287`, `SackSystem.luau:526-546`, `SackSystem.luau:117-126`; `HotbarController.luau:95-102`, `HotbarController.luau:333-366`.
- **N — no result:** an early return sends no outcome; no refusal feedback in the inspected path. This differs from a transmitted reason that is ignored.

These labels describe the pickup/storage paths inspected here. Existing mission coaching or unrelated UI can remain visible; that is not a specific refusal explanation.

### Client: selection, action and input gates

| Condition preventing the intended operation | Observed source | ANY feedback? |
|---|---|---|
| No current camera or character HumanoidRootPart: selection cannot run. | `InteractionController.luau:358-367`, `InteractionController.luau:634-639` | C. |
| Ray's first hit cannot resolve to a tagged `WorldItem` handle, a tagged `WorldItemRoot` with a valid `WorldItemHandle` ObjectValue, or a carryable astronaut's tagged interaction root. Untagged art or a broken reference cannot resolve. | `InteractionController.luau:316-355`, `InteractionController.luau:641-655` | C. |
| Own character and active carried root are excluded. Selection additionally excludes every descendant of the configured Fabricator, Grinder and Organic Processor under GameMap/CraftArea. An item parented inside one of those excluded machine models would also be skipped (verify actual parenting). Other queryable geometry/items can occlude it. | `InteractionController.luau:510-540`, `InteractionController.luau:641-655` | C. Filters refresh for named descendant arrival/removal: `InteractionController.luau:544-561`, `InteractionController.luau:2976-2984`. |
| No hit within the 1,000-stud camera selection ray, or handle center farther than 12 studs from player root, even when its visible surface looks closer. The distance check uses handle position, not closest visible surface. | `InteractionController.luau:588-598`, `InteractionController.luau:641-646`; `GameConfig.luau:1817-1818` | C; no “move closer” prompt. |
| Target is outside Workspace, `State` is not exactly `World`, `DragOwnerUserId` is not exactly 0 (including missing attribute), or pickup owner is neither nil/0/self. A teammate's carry, machine lock, or stale state therefore cannot be selected. | `InteractionController.luau:588-598` | C; no ownership/busy explanation. |
| World action is forbidden in `FirstContact`, except an unclaimed tagged starting pickaxe. The shared rule itself does **not** blanket-block every opening phase. | `InteractionController.luau:298-306`; `RunOpeningRules.luau:29-35` | C; target filtered out. |
| While crafting-output interaction is active, target lacks the local player's output authorization. | `InteractionController.luau:309-314`, `InteractionController.luau:588-597` | C. |
| Touch fallback assist finds no on-screen available candidate within 44 pixels whose center-directed ray first resolves to that same candidate. Desktop has no fallback, despite a configured 28-pixel desktop radius. | `InteractionController.luau:600-655`; `GameConfig.luau:1819-1820` | C. No pile count or alternate-target indicator. |
| Run not Active, not participant, not alive, or crafting/presentation active without output interaction: hover unavailable. Hover also clears during pending/active drag or over an active desktop GUI button with released cursor. These are hover gates; not all are duplicated before sending input, so server validation remains important. | `InteractionController.luau:829-837`, `InteractionController.luau:1417-1442`, `InteractionController.luau:1683-1703` | C; labels/highlight disappear. |
| Just-released item is temporarily suppressed from hover. This suppresses hover presentation, **not** `getDirectWorldItem` in the actual click dispatcher. | `InteractionController.luau:1705-1712`, `InteractionController.luau:1970-1972`, `InteractionController.luau:2482-2492`; `GameConfig.luau:1832` | C; nominal 0.12-s hover suppression; acknowledgement can extend the handoff: `InteractionController.luau:1926-1931`. |
| A current or pending grab blocks a new grab. A second touch activation while pending queues release after acceptance instead of a second grab. | `InteractionController.luau:2158-2160`, `InteractionController.luau:2485-2486`, `InteractionController.luau:2213-2218`, `InteractionController.luau:2758-2761` | Touch label says GRABBING or RELEASING; no refusal explanation: `InteractionController.luau:1305-1308`. |
| Processed input or local raid/construction cinematic blocks the desktop input handler. Ordinary crafting blocks it except reserved-output controls. | `InteractionController.luau:834-837`, `InteractionController.luau:2582-2613` | N; no action-specific notice. |
| World touch is processed, multi-contact, focused text, cinematic, or inside item-info suppression interval; touch primary also requires TouchEnabled and no crafting lock/touch-mining consumed activation. | `InteractionController.luau:2557-2569`, `InteractionController.luau:2185-2196` | N; no request. |
| E is pressed on ordinary loose coal/resources: context dispatch has only usable upgrade, recharge, loadout pickup and food branches. E does not begin a drag for resources. | `InteractionController.luau:2084-2093`, `InteractionController.luau:2096-2122`, `InteractionController.luau:2637-2639`; `GameConfig.luau:1868` | C/N; no E label for coal and no outcome for pressing E. |
| E/context requires mouse AND keyboard availability, Active/alive, and no pending grab. This is not a gamepad context-action implementation. | `InteractionController.luau:1413-1415`, `InteractionController.luau:2096-2108` | N. |
| Upgrade lacks PickupToHotbar/recognized LoadoutItemType, valid World/Dragged state, allowed pickup owner, correct hotbar snapshot/predecessor, or current oxygen tier. Invalid or non-applicable upgrade loses EQUIP/USE; touch hovered-upgrade presentation becomes absent. | `InteractionController.luau:1081-1127`, `InteractionController.luau:1330-1335`; `UpgradeCatalog.luau:280-290` | C; no prerequisite reason. Mouse can still begin carrying an otherwise selectable upgrade: `InteractionController.luau:2489-2492`. |
| Store requires world-action permission, storable target and an **equipped** storage bracelet; hover-store additionally requires desktop pointer, Active/alive, no active/pending drag and a fresh selectable item. Merely owning a bracelet is insufficient. | `InteractionController.luau:813-815`, `InteractionController.luau:1166-1167`, `InteractionController.luau:1986-2019` | C/N; STORE omitted if unsuitable: `InteractionController.luau:1621-1636`, `InteractionController.luau:1377-1385`. |

### Server: carry/grab refusals

| Condition | Source / returned reason | ANY feedback? |
|---|---|---|
| Reliable world request rate limit exceeded: 20 requests in the configured one-second window. Missing sender also returns. | `WorldItemSystem.luau:765-780`, `WorldItemSystem.luau:2284-2290`; `GameConfig.luau:1985-1986` | N. A pending client grab has no timeout in the begin/ack path; a dropped BeginDrag could leave input pending until another state/lifecycle reset (verify). `InteractionController.luau:2158-2182`, `InteractionController.luau:2685-2767`. |
| Missing/non-BasePart item, missing/non-numeric/mismatched replicated Revision, or unknown action. | `WorldItemSystem.luau:2292-2301`, `WorldItemSystem.luau:2312-2345` → Invalid/Stale | D. |
| Player already owns another drag. | `WorldItemSystem.luau:1404-1407` → Busy | D; current carry may be re-acknowledged. |
| OpeningStarterPickaxe cannot be acquired: not original participant, already claimed, occupied pickaxe slot, no initialized loadout/Backpack, or action gate. This also rejects **carrying** that marked starter item. | `WorldItemSystem.luau:1410-1416`; `LoadoutSystem.luau:731-738` → Invalid | D; client availability does not check all these entitlement conditions, so it can still highlight an item the server will refuse. `InteractionController.luau:588-598`. |
| Run not Active, not participant/alive, server cinematic active, CraftingActive, or FirstContact ordinary action. | `WorldItemSystem.luau:1418-1422`; `RunState.luau:282-306`; `RunOpeningRules.luau:29-35` → NotAlive | D. “NotAlive” conflates several non-death gates. |
| Crafting exception fails: output authorization false/wrong user, not alive in run, cinematic, or phase disallows world actions. It only bypasses the ordinary action gate for the authorized output. | `WorldItemSystem.luau:677-690`; `CraftingOutputRules.luau:24-35` | D, through NotAlive above. |
| No registered record, state not World, existing owner, pickup reserved to another user, detached root/handle, or missing WorldItem tag. | `WorldItemSystem.luau:1424-1432`, `WorldItemSystem.luau:661-663` → Invalid | D. `Locked` is an actual state set by lock API: `WorldItemSystem.luau:1731-1756`. |
| Missing player root or nonfinite root/item position; item center over 12 studs away. | `WorldItemSystem.luau:1435-1440`; `GameConfig.luau:1817` → Invalid / TooFar | D. |
| Invalid rigid-carry setup (rigid item root not Model or no BaseParts), failed World→Dragged record transition, or external onDragStarted callback errors/returns anything other than true. | `WorldItemSystem.luau:591-625`, `WorldItemSystem.luau:1450-1487`, `WorldItemSystem.luau:783-789` → Invalid / Busy | D. Callback errors additionally warn in server output, not player-facing UI. |

**Overlap is not a direct BeginDrag refusal.** Failure to find initial clearance does not return false; the server proceeds to Dragged. Clearance queries use collider bounds, collidable parts and Terrain checks; subsequent updates that find no safe pose return without moving. Placement can preserve last clear pose or search upward up to the configured 3 studs in 0.5-stud steps. An accepted but motionless item could therefore look unpickable (verify in the failing pile). `WorldItemSystem.luau:861-916`, `WorldItemSystem.luau:1454-1466`, `WorldItemSystem.luau:1557-1559`; `WorldItemPlacementRules.luau:112-151`; `GameConfig.luau:1855-1856`.

Carry can also end after acceptance: action gate fails, root disappears, or no accepted activity for the one-second watchdog timeout. Invalid/stale/too-fast drag updates are ignored; target distance is clamped to 18 studs, with root-to-target obstruction and clearance checks. These are continuing-carry problems, not initial selection failures. Feedback is D for forced releases, N for ignored updates, and visible clamping/stalling for obstruction. `WorldItemSystem.luau:990-1010`, `WorldItemSystem.luau:1499-1574`; `GameConfig.luau:1821`, `GameConfig.luau:1844`.

### Server: acquire/equip/use refusals

All rows below use D feedback through `WorldItemSystem.luau:2324-2342` and `WorldItemSystem.luau:2257-2263`. The client does not explain their distinct causes (`InteractionController.luau:2685-2767`).

| Condition | Observed source / reason |
|---|---|
| Player left Players or cannot act and lacks authorized crafting exception; another item is already being dragged. | `WorldItemSystem.luau:2040-2051` → NotAlive / Busy. |
| Missing record/loadout type, not destroy-on-consume, reserved to another user, detached root, missing tag or stale revision. | `WorldItemSystem.luau:2053-2064` → Invalid / Stale. |
| Item neither unowned World nor this player's matching Dragged item; missing/nonfinite root/positions; beyond World 12-stud or held 18-stud distance. | `WorldItemSystem.luau:2067-2082` → Busy / Invalid / TooFar. |
| Pickup action used for an upgrade, or starting pickaxe is not marked as an opening starter / claim fails. | `WorldItemSystem.luau:2103-2112`; `LoadoutSystem.luau:731-738` → Invalid / Busy. |
| Ordinary ground tool unknown/not addable, player cannot receive, no loadout/Backpack, duplicate of already owned permanent type, or no empty slot. Five total hotbar slots. An existing temporary emergency copy is instead converted to permanent successfully. | `LoadoutSystem.luau:71-75`, `LoadoutSystem.luau:139-158`, `LoadoutSystem.luau:677-711`; `GameConfig.luau:849` → Busy at `WorldItemSystem.luau:2111-2112`. |
| Use action has no registered upgrade handler / item is not an upgrade; upgrade callback refuses. | `WorldItemSystem.luau:2138-2149` → Invalid / Busy; registration/application: `UpgradeSystem.luau:24-36`. |
| Loadout upgrade has no valid Mining/Storage slot, no loadout/Backpack, target slot temporary, incorrect exact predecessor, or another slot already contains that equipment family. Equal/lower tier and skipped tier cannot replace the current equipment. | `LoadoutSystem.luau:764-811`; `UpgradeCatalog.luau:280-285` → Busy through Use. |
| Oxygen upgrade player not alive in run or lacks exact previous capacity tier. | `UpgradeSystem.luau:24-29`; `Oxygen.luau:109-125`; `UpgradeCatalog.luau:288-290` → Busy through Use. |
| T1 bracelet receipt/redemption invalid: player left, wrong item type, concurrent redemption, missing/departed/already-acquired participant, missing/redeemed receipt, stale physical ID or item binding, or equipment application fails/errors. Legacy unreceipted outputs still require an unacquired, nondeparted participant. | `BraceletOnboardingSystem.luau:151-195`; `BraceletOnboardingRules.luau:133-141`; `WorldItemSystem.luau:2143-2149` → Busy. An application exception warns server output. |

**Tier, duplicate and hotbar-capacity restrictions are not general carry restrictions.** Ordinary tools can still be dragged without adding them to the hotbar; opening starter entitlement is the explicit special case. Compare `WorldItemSystem.luau:1404-1496` with `WorldItemSystem.luau:2098-2149`. Historical verification even records a spare knife staying held after acquisition rejection: `docs/DISCORD_BUGFIX_VERIFICATION.md:43`.

Successful acquisition need not look like automatic equip: ordinary TryAddItem populates a slot without calling equip; starter acquisition does call equip, while upgrade replacement re-equips if its slot was already selected. Hotbar occupancy and selection render separately; equip audio follows a change to EquippedItemType. `LoadoutSystem.luau:704-711`, `LoadoutSystem.luau:750-760`, `LoadoutSystem.luau:818-849`; `HotbarController.luau:81-92`, `HotbarController.luau:348-366`. Confusion between acquisition and equip is plausible (verify).

### Server: bracelet storage refusals, including reserved opening items

| Condition | Source / reason | ANY feedback? |
|---|---|---|
| Sender absent or SackRequest rate limit exceeded. | `SackSystem.luau:242-256`, `SackSystem.luau:526-531` | N. |
| Invalid action/item payload; player left; cannot act without the exact held-crafted-output exception; bracelet not currently equipped; sack uninitialized; full capacity; 0.15-s store cooldown. | `SackSystem.luau:259-281`, `SackSystem.luau:526-546`; `GameConfig.luau:1973` → Invalid / NotAlive / NotEquipped / Full / Cooldown | S. |
| OpeningRequiredFuel, or OpeningRequiredCoal while there is unfunded bracelet demand; otherwise item record not storable or not World/Dragged. | `WorldItemSystem.luau:1818-1826`; `SackSystem.luau:295-297`, `SackSystem.luau:314-317` → Invalid | S. Client merely reads Storable, so a coal STORE label can still be offered while this server-only reservation refuses it: `InteractionController.luau:1166-1167`, `InteractionController.luau:1621-1636`. |
| StoreDragged has no actual dragged item; nearby-store attempted during another drag; nearby record is not unowned World; root missing/nonfinite or item beyond 12 studs. | `SackSystem.luau:295-322`; `WorldItemSystem.luau:1948-1979` → Invalid / Busy | S. |
| Missing stored snapshot, stale registration, invalid state/root/tag, another drag owner, invalid rigid carry, or external onStored callback errors/refuses. | `WorldItemSystem.luau:1850-1902` → Busy through storage API | S; callback exceptions also warn in server output. |
| Held-crafted-output exception lacks active crafting, exact owned drag/item/revision pair, CraftedOutput flag, authorization or nonempty output ID. | `WorldItemSystem.luau:1926-1945`; `SackSystem.luau:259-267` | S, through action/equipment validation. |

Reserved opening coal is also refused as generator fuel while unfunded demand remains, but **TryBeginDrag has no OpeningRequiredCoal/OpeningRequiredFuel prohibition**. This is storage/fuel reservation, not a blanket carry ban. `WorldItemSystem.luau:1660-1665`, `WorldItemSystem.luau:1818-1826`, `WorldItemSystem.luau:1404-1496`. Likewise full bracelet capacity does not block ordinary carry.

Validation asymmetry worth preserving in the diagnosis: nearby-storage checks drag ownership, but the inspected TakeNearbyForStorage/takeRecordForStorage path does not independently compare PickupOwnerUserId; normal client selection filters that owner. Do not describe pickup-owner enforcement as universal across all server operations. `WorldItemSystem.luau:1868-1879`, `WorldItemSystem.luau:1962-1979`; `InteractionController.luau:588-598`.

## 2. Overlapping piles and potentially untargetable items

Observed selection sequence:

1. Compute aim from visor/cursor; fallback is center screen for preferred Touch, otherwise mouse position minus inset. It is not the position supplied to TouchTap. `InteractionController.luau:370-382`, `InteractionController.luau:2557-2569`, `InteractionController.luau:2221`.
2. One camera ray returns its first result; resolve that result to a handle and test availability. Desktop returns nil immediately if the result is invalid/unavailable. There is no retry through another world item, overlap candidate list, or pile cycling in this function. `InteractionController.luau:634-655`.
3. Touch first uses the same direct hit. Only if it fails, assist iterates tagged available handles, projects their **centers**, and keeps the smallest screen distance within 44 pixels. Each candidate must be the first resolved item along its own center-directed visibility ray. This favors screen distance, not nearest world distance. Equal-distance candidates can replace the previous candidate because the test is `<=`, with no explicit tie sort. `InteractionController.luau:600-631`, `InteractionController.luau:652-655`, `InteractionController.luau:2781-2794`.
4. A valid direct front hit wins before assist runs; assist does not cycle to a hidden back item. Even an unavailable front item is not removed from the visibility ray filter. `InteractionController.luau:510-540`, `InteractionController.luau:617-625`, `InteractionController.luau:647-655`.

**Result:** an entirely occluded item can be untargetable from the current viewpoint. A claimed opening pickaxe or reserved/locked front item can block a selectable item behind it without itself being actionable. This is a direct consequence of the observed selector; whether it explains each reported pile is **(verify)**. Changing angle or moving the front item may expose the rear one; fully coincident colliders may require separating the pile (verify). No evidence establishes permanent loss or a corrupted record in the reported session.

Geometry increases the importance of identifying the actual hit:

- Ground tools get an invisible bounding-box collider clamped to 0.75–8 studs per axis; **both collider and artwork remain queryable**. Model artwork resolves to the shared handle. An invisible collider can plausibly intercept a ray through apparent gaps between tools (verify actual hit and bounds). `ItemModelFactory.luau:247-270`, `ItemModelFactory.luau:380-397`, `ItemModelFactory.luau:228-235`; `InteractionController.luau:336-345`; `GameConfig.luau:1866-1867`.
- Resource pickups instead use their authored direct gameplay collider and disable visual-part queries. Coal art/collider mismatch is therefore a useful hypothesis, not an established asset defect. Compare live collider size/pose against visible pieces (verify). `ItemModelFactory.luau:473-496`, `ItemModelFactory.luau:228-235`.
- Configured machine descendants are already excluded from selection. Do not assume the old Fabricator gantry bug is still the cause. Current source implements the exclusion; October 10 notes report a successful T1 acquisition but leave touch/teammates/broader tray checks pending. `InteractionController.luau:521-540`; `docs/OnboardingCombatQA.md:42-75`.
- Selection clearance and physical carry clearance differ intentionally. Selection can see through machine artwork while movement still collides with support; overlap can produce a successful Dragged state but stuck pose. `InteractionController.luau:521-522`, `InteractionController.luau:1743-1752`; `WorldItemSystem.luau:861-916`, `WorldItemSystem.luau:1557-1559`.

## 3. Actual controls and what the screen says

Bindings below are observed controller behavior; authored UI presence/readability and real device behavior remain **(verify)**.

| Operation | PC | Gamepad | Touch |
|---|---|---|---|
| Grab/carry loose world item | Hold LMB on selectable item. Starts BeginDrag; while held, item follows aim at stored screen depth. | No dedicated grab binding in the inspected dispatcher. R2 only starts mining when eligible. | Completed unprocessed one-finger world tap **or** contextual MineButton activation grabs the **aimed** item and latches carry. An applicable upgrade instead uses/equips immediately. |
| Release carried object | Release LMB; fast click also ends the accepted drag if mouse is already up. Movement history can produce a throw. Q is **not** a normal loose-carry release. | No ordinary carry/release pairing implemented here. | Next primary tap releases ordinary coal; fuel inside intake releases/inserts. But for a held battery/usable upgrade/tool/food, primary instead recharges/uses/acquires/eats. |
| Explicit crafted-output release | Q while holding the authorized output during crafting; LMB release also works. | X while holding an authorized crafted output during crafting. This special case does not supply ordinary gamepad grab. | Extra DROP ITEM button exists only during authorized held crafted-output interaction. |
| Acquire tool / use or equip upgrade / eat / recharge | E on hovered or mouse-carried eligible item. No E grab for coal. | No corresponding gamepad context binding in this dispatcher; ButtonY is item info configuration, not pickup. | Primary uses a hovered applicable upgrade directly. Ordinary tool first becomes carried; next primary tries acquisition. Held food/battery similarly consume/recharge instead of release. |
| Store in equipped bracelet | F on hovered or carried storable item. | No dedicated store binding; F remains the configured key. | STORE shown while touch-carrying a storable item with bracelet equipped. No equivalent direct hover-store touch branch. |
| Drop stored bracelet item | Q or quick RMB while bracelet equipped and no active/pending carry. Last stored entry only. | X via same held-item-drop dispatcher. | DROP LAST while not dragging, bracelet equipped and nonempty. |
| Drop equipped droppable tool | Q, no active/pending carry, not crafting. RMB does not call tool drop. | X under same gates. | DROP ITEM via DropLastButton when equipped tool is droppable and no drag. |

Sources for bindings: `InteractionController.luau:2482-2499`, `InteractionController.luau:2557-2682`, `InteractionController.luau:2185-2238`, `InteractionController.luau:1986-2155`, `InteractionController.luau:2367-2398`; keys: `GameConfig.luau:854-855`, `GameConfig.luau:1868`, `GameConfig.luau:1875`, `GameConfig.luau:1967`. Carry follows aim/depth: `InteractionController.luau:1715-1779`; throwing: `InteractionController.luau:1956-1980`, `WorldItemSystem.luau:951-980`. R2 behavior: `InteractionController.luau:2588-2591`, `InteractionController.luau:2658-2660`. Gamepad absence is scoped to the inspected world interaction implementation, not an assertion about Roblox platform defaults.

Important edge cases:

- A quick RMB means at most **0.2 seconds and 6 pixels** cumulative mouse movement. It calls only DropLast, requiring bracelet equipped and no active/pending carry. Camera gestures near this threshold could accidentally drop storage (verify). `InteractionController.luau:2622-2626`, `InteractionController.luau:2648-2651`, `InteractionController.luau:2673-2682`, `InteractionController.luau:2131-2138`; `GameConfig.luau:1975-1976`.
- Q/X uses RequestHeldItemDrop, which refuses active/pending world carry and ordinary crafting. Its bracelet branch drops contents, not the bracelet itself. Only the special crafting branch calls EndDrag. `InteractionController.luau:2142-2155`, `InteractionController.luau:2593-2619`.
- Releasing LMB before the server's grab response does not keep coal carried: on acceptance the controller immediately requests EndDrag when primaryMouseHeld is false. This is a concrete explanation for “I clicked but couldn't tell it picked up” **(verify tester used a quick PC click)**. `InteractionController.luau:2662-2669`, `InteractionController.luau:2758-2761`.
- TouchTap's coordinates are checked only for a single contact; activation selects at getAimViewportPosition. Tapping directly on a visible off-crosshair coal piece does not target that tap position. `InteractionController.luau:2557-2569`, `InteractionController.luau:2221-2228`, `InteractionController.luau:370-382`.

On-screen communication observed in source:

- Hover/drag produces highlight and item identity (including COAL FRAGMENT/CHUNK for mapped resource types), rather than a general grab instruction or refusal explanation. Hover and Drag colors differ. `InteractionController.luau:131-145`, `InteractionController.luau:393-436`, `InteractionController.luau:476-487`, `InteractionController.luau:1445-1464`.
- Desktop contextual prompt says `[E] EQUIP` for storage upgrades, `[E] USE` for other applicable upgrades, `[E] RECHARGE`, `[E] PICK UP` for tools, or `[E] EAT`; coal has none of these. `[F] STORE` is separate and requires an equipped bracelet. `InteractionController.luau:1125-1127`, `InteractionController.luau:1621-1661`, `InteractionController.luau:2417-2438`.
- The mobile primary action changes among GRABBING, RELEASING, INSERT/blocked intake text, RECHARGE, EQUIP/USE, PICK UP, EAT, DROP, MINE or tool action. **PICK UP means begin carrying when hovering an ordinary tool, but acquire it when already carrying.** A non-applicable hovered upgrade can remove the primary action entirely. `InteractionController.luau:1305-1357`, `InteractionController.luau:2185-2238`.
- Dedicated touch STORE, DROP LAST and DROP ITEM visibility is conditional; separate EatButton is always hidden. Outside crafting, the explicit loose-item drop button is hidden, so a held duplicate tool can keep offering PICK UP and fail instead of exposing a normal drop action (verify on device). `InteractionController.luau:1360-1409`, `InteractionController.luau:2377-2398`.
- Desktop bracelet drop hint explicitly teaches **RMB / DROP LAST**, although Q also works. Tool drop hint teaches Q; gamepad shows X/image with DROP LAST or DROP ITEM. Hint requires its dock and is hidden for touch; Foundation applies run/alive/crafting/guidance/presentation gates. This supports the tester's perception that RMB is the prescribed drop control. `DropActionHint.luau:17-45`, `DropActionHint.luau:91-96`; `FoundationApp.luau:618-655`, `FoundationApp.luau:1855-1864`.
- Success cues exist but are not a plain “carrying” acknowledgement: accepted carry changes physical/visual pose and highlight; tool acquisition updates slot occupancy; storage updates count and plays equip audio. No dedicated pickup/refusal text is emitted by the inspected drag handler. `InteractionController.luau:2685-2767`, `InteractionController.luau:1894-1922`; `LoadoutSystem.luau:704-706`; `HotbarController.luau:95-102`, `HotbarController.luau:333-366`.

## 4. Ranked small fixes to propose

These are proposals, not implemented changes. Keep server authority, existing artist layout, reservations, exact revisions, range and wall checks. Each item includes the present evidence motivating it.

| Rank | Concrete change | Files to touch in a future implementation | Risk / acceptance |
|---|---|---|---|
| **1** | Show a short personal refusal reason and successful carry acknowledgement. Start with existing drag/storage codes; split ambiguous Busy/Invalid only where needed for “already owned”, “claim already used”, “requires previous tier”, “bracelet full/equip bracelet”, “reserved for opening”, “move closer”. Show “CARRYING … / release control” separately from “stored/acquired”. Add a bounded pending-grab timeout/recovery for unanswered requests. | `InteractionController.luau`, `HotbarController.luau`, `WorldItemSystem.luau`, `SackSystem.luau`, `GameConfig.luau`; if adding reason codes, `Network.luau`, with structured eligibility reasons from `LoadoutSystem.luau`/upgrade handlers. Reuse an existing personal notice surface; artist approval for any new layout. | **Low** for existing reason display; **medium** for reason-contract and late-response recovery changes. Avoid spam and clearing an accepted new lease on a late response. Present code ignores reasons (`InteractionController.luau:2767`, `HotbarController.luau:95-102`); rate-limited request is silent (`WorldItemSystem.luau:2288-2289`). |
| **2** | Add bounded pile target cycling with stable ordering and a visible selected name/count. First try an available exposed item; allow cycling nearby overlapping world-item candidates while retaining wall occlusion. Distinguish world-item occluders from actual walls rather than blindly making rays pass through everything. Desktop can gain bounded near-aim assistance as a separate option. | `InteractionController.luau`, selection config in `GameConfig.luau`; focused selector fixtures. Touch cycle affordance needs artist placement. Adjust `ItemModelFactory.luau`/authored collider only if probes prove incorrect bounds. | **Medium**: avoid selecting through walls, excluded machine descendants, reserved owners or excessive candidate scans. Evidence: first-hit/no desktop fallback (`InteractionController.luau:634-655`), center-ray touch visibility (`InteractionController.luau:600-631`). |
| **3** | Make E a consistent PC interact path: begin/release carry for loose items while retaining explicit contextual equip/use. Teach Q for drop; make quick-RMB an optional alternative rather than the sole bracelet hint. On touch keep a dependable release action for **every** carried item, with equip/eat/recharge separate. Either use actual tap position for world selection or label crosshair targeting clearly. Add explicit gamepad grab/context/store bindings using the same dispatcher. | `InteractionController.luau`, `GameConfig.luau`, `DropActionHint.luau`; existing button label/presentation owners. Do not redesign artist hierarchy. | **Medium**: distinguish loose carry, equipped tool and bracelet stack; prevent E from causing both pickup and use; preserve combat/crafting priority and processed input. Evidence: E's narrow branches (`InteractionController.luau:2084-2093`), touch context-before-drop (`InteractionController.luau:2199-2210`), RMB hint (`DropActionHint.luau:43-45`). Split into separate small device changes. |
| 4 | Align displayed eligibility with server intent: claimed starter shows “already claimed”; unusable upgrades show prerequisite instead of vanishing; reserved coal says “carry to grinder” instead of an unusable STORE. Carry remains available when only acquisition/storage is forbidden. | `InteractionController.luau`, `GameConfig.luau`, authoritative eligibility/result paths in `WorldItemSystem.luau`, `LoadoutSystem.luau`, `SackSystem.luau`. | **Low–medium**: replicated eligibility is advisory and may race; server still decides. Current mismatches: `WorldItemSystem.luau:1410-1416`, `WorldItemSystem.luau:1818-1826` vs `InteractionController.luau:588-598`, `InteractionController.luau:1166-1167`. |
| 5 | If live probes prove accepted carry blocked inside overlapping geometry, improve bounded recovery/placement or separate spawn positions. Avoid a broad pickup-range or collision bypass. | `WorldItemPlacementRules.luau`, `WorldItemSystem.luau`, relevant spawner/config only after identifying the source pile. | **Medium–high**, lower priority until reproduced: physics/terrain/machine support regression risk. BeginDrag currently accepts nil initial clearance while UpdateDrag can stall (`WorldItemSystem.luau:1454-1466`, `WorldItemSystem.luau:1557-1559`). |

## 5. What Claude should check in Studio

**No probes were executed in this investigation.** Run these later in the confirmed dev Game place, using genuine client input; do not edit script source through Studio. The task explicitly warns that Studio `execute_luau` uses a separate module cache: **do not require WorldItemSystem, LoadoutSystem, RunState, SackSystem or other server Systems to inspect their tables**. A fresh module copy's empty records are not evidence that the live item is unregistered. Read replicated attributes, tags, instance links, transforms and UI. Module-local record tables actually exist at `WorldItemSystem.luau:157-164`; item state is published at `WorldItemSystem.luau:1078-1098`, `WorldItemSystem.luau:1468-1475`; hotbar/storage at `LoadoutSystem.luau:90-93`, `SackSystem.luau:117-126`.

### Minimal read-only snapshot (proposed, not executed)

Run on the client for that player to see the instances and local attributes they actually have. A server snapshot can be compared separately; do not mistake the server view for the client's streamed view.

```lua
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local player = Players.LocalPlayer
assert(player, "Run in the affected client context")
local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
print("workspace", workspace:GetAttribute("RunState"),
    workspace:GetAttribute("RunOpeningPhase"),
    workspace:GetAttribute("RaidCinematicActive"),
    workspace:GetAttribute("OpeningBraceletUnfundedCount"))
for _, name in {
    "RunParticipant", "IsAlive", "OpeningPickaxeClaimed", "EquippedItemType",
    "SackCount", "SackCapacity", "SackTopItemType", "OxygenCapacityTier",
    "CraftingActive", "CraftingPresentationActive", "CraftingOutputInteractionActive",
    "RaidCutsceneActive", "GeneratorConstructionCameraActive",
} do
    print("player", name, player:GetAttribute(name))
end
for slot = 1, 5 do
    local name = "HotbarSlot" .. slot .. "ItemType"
    print("player", name, player:GetAttribute(name))
end
for _, item in CollectionService:GetTagged("WorldItem") do
    if item:IsA("BasePart") and item:IsDescendantOf(workspace) then
        local distance = root and (item.Position - root.Position).Magnitude
        if distance and distance <= 24 then -- probe radius, not gameplay reach
            print("item", item:GetFullName(), "distance", distance,
                "position", item.Position, "size", item.Size,
                "query", item.CanQuery, "collide", item.CanCollide,
                "anchored", item.Anchored)
            for name, value in item:GetAttributes() do
                print("  attribute", name, value)
            end
        end
    end
end
```

Attribute names derive from `GameConfig.luau:256`, `GameConfig.luau:283-284`, `GameConfig.luau:317`, `GameConfig.luau:972`, `GameConfig.luau:1649-1650`, `GameConfig.luau:2294-2301`, `GameConfig.luau:2311-2316`; state/ownership/link sources above. The 24-stud probe radius is diagnostic only; gameplay grab remains 12 studs (`GameConfig.luau:1817`).

### Reproduction matrix and evidence to record

1. **Identify the pile precisely.** Record dev place/build, device/input mode, item path/ItemId/ItemType, all attributes, root position/distance, phase, equipped item, slots and bracelet count. Check `WorldItem` tag and, for models, `WorldItemRoot` + `WorldItemHandle.Value`; inspect the link target, CanQuery, collider bounds and artwork. Creation/linking: `WorldItemSystem.luau:1078-1098`, `WorldItemSystem.luau:693-707`; query behavior: `ItemModelFactory.luau:228-235`. For a visibly present but untagged object, inspect its actual ancestry; the tagged snapshot alone cannot find it.
2. **Separate no-target from server refusal.** Capture hover highlight/name and exact first ray-hit instance at the same camera/aim. Reproduce the selection filter precisely: own character + carried root + the three configured machine models; do not compare an unfiltered ray and conclude the controller is wrong. Read the real crosshair/proxy GuiObjects or cursor and account for camera inset; avoid requiring a fresh controller just to obtain aim. Source contract: `InteractionController.luau:370-382`, `InteractionController.luau:510-540`, `InteractionController.luau:634-655`; `HelmetVisorHUDController.luau:506-516`, `HelmetVisorHUDController.luau:1802-1820`.
3. **Pile occlusion (verify).** Compare a single loose item against the failing pile. Aim from several angles and, through ordinary gameplay, move the front item away. Repeat with front item unavailable (claimed starter, teammate carry, owner reservation, Locked). If the back item becomes targetable only when exposed, selection occlusion is established. For touch, also compare direct hit with near-center assist; the latter must hit that candidate first (`InteractionController.luau:588-655`).
4. **Starter versus duplicate tool (verify).** Test an unclaimed original player's first starter, a second starter after OpeningPickaxeClaimed, an ordinary new weapon, same weapon already owned, full hotbar, correct-next and skipped-tier upgrades. Capture both a held-LMB carry attempt and E acquisition. Claimed starter blocks carrying; duplicate ordinary weapon should still carry but refuse inventory acquisition. `WorldItemSystem.luau:1410-1416`, `WorldItemSystem.luau:2098-2112`; `LoadoutSystem.luau:148-158`, `LoadoutSystem.luau:731-738`, `LoadoutSystem.luau:764-795`.
5. **Coal feedback (verify).** Test E, quick LMB click, held LMB, then F with bracelet unequipped/equipped/full. Repeat reserved OpeningRequiredCoal before/after unfunded demand clears and ordinary coal. Observe State/DragOwnerUserId/Revision **before, during and after holding**, not just after a quick click. Successful carry is Dragged/self owner/revision advance; World again after release is not proof pickup failed. Storage success is object removal plus SackCount/top-item change. `WorldItemSystem.luau:1468-1475`, `WorldItemSystem.luau:933-950`; `InteractionController.luau:2758-2761`; `SackSystem.luau:284-287`.
6. **Accepted but stuck (verify).** If State is Dragged/self while the item does not move, compare replicated handle position over multiple snapshots, collider overlap, terrain penetration, last visible safe pose and obstructing supports. Check whether a side/above approach frees it. Do not classify this as server grab rejection. `WorldItemSystem.luau:1454-1466`, `WorldItemSystem.luau:1535-1559`; `WorldItemPlacementRules.luau:132-151`.
7. **Mobile action semantics (verify on real touch).** Tap a coal piece away from the crosshair, then with it centered. Tap again while carrying coal, food, battery, duplicate knife and upgrades; record each primary label, whether it releases or performs context action, and whether DROP ITEM is accessible outside crafting. Check processed HUD taps/swipes/two fingers do not leak through. Test phone/tablet safe areas and the authorized crafting-output DROP button. `InteractionController.luau:1305-1409`, `InteractionController.luau:2185-2238`, `InteractionController.luau:2557-2569`.
8. **RMB/Q/X and gamepad gaps (verify).** With loaded bracelet, compare quick RMB, camera-drag RMB and Q; then Q on a loose carry versus equipped knife. On gamepad try ordinary pickup/store/context and authorized crafted-output X separately. Confirm hint glyph/text matches the action. `InteractionController.luau:2593-2682`, `InteractionController.luau:2142-2155`; `DropActionHint.luau:39-45`, `DropActionHint.luau:91-96`.
9. **Existing tray regressions (verify).** Replay thin knife/bracelet/rifle/battery at tray center/edges, beside both processors, and with a teammate delivering a paid bracelet. Verify machine descendants are ignored only for selection and unrelated walls still occlude. This is explicitly unfinished acceptance, not a newly proven regression: `docs/OnboardingCombatQA.md:78-89`; `docs/DISCORD_BUGFIX_VERIFICATION.md:48`.

For every refusal, record visible feedback or its absence and the console errors/warnings. Prefer before/after instance snapshots over fresh-system API calls. If attributes look eligible yet genuine input fails, that narrows the next investigation; it does not by itself prove the running server's private record matches those attributes.

## Tester-report conclusions

| Tester report | Most likely explanation to test |
|---|---|
| Some tools in a pile unavailable | **(verify)** first-hit occlusion, possibly amplified by an already-claimed starter at the front. If it is an ordinary tool that can be carried but not acquired, duplicate/full-hotbar/tier refusal is the stronger explanation. Selector: `InteractionController.luau:634-655`; starter: `WorldItemSystem.luau:1410-1416`; acquisition: `LoadoutSystem.luau:148-158`, `LoadoutSystem.luau:764-795`. |
| Coal pickup inconsistent / success unclear | **(verify)** short PC clicks immediately release the successful drag, or E is being used for an item E does not handle; in a pile, first-hit/collider occlusion can coexist. Reserved-coal storage refusal is a separate possibility if F/STORE was attempted. Evidence: `InteractionController.luau:2084-2093`, `InteractionController.luau:2758-2761`; `ItemModelFactory.luau:473-496`; `WorldItemSystem.luau:1818-1826`. |
| Wants mobile tap pickup/tap release | **Observed:** coal already has tap-toggle carry, but selection uses aim instead of tap position, and second-tap behavior changes with item type. This mismatch is the likely usability cause **(verify on device)**. `InteractionController.luau:2557-2569`, `InteractionController.luau:2221-2228`, `InteractionController.luau:2199-2210`. |
| Wants conventional E on PC / dislikes RMB drop | **Observed:** E performs context acquisition/use but does not grab coal; LMB hold/release carries it. Bracelet hint explicitly teaches RMB even though Q works. This directly explains the control expectation mismatch; unintended camera-click drops remain **(verify)**. `InteractionController.luau:2084-2093`, `InteractionController.luau:2482-2492`, `InteractionController.luau:2662-2682`; `DropActionHint.luau:43-45`. |

Top three recommendations: explain refusal/success; expose selectable pile alternatives; align bindings and labels across devices. None is implemented by this report.
