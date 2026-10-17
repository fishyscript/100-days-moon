# Discord bug-fix verification — October 8, 2026

Scope: the 12 reports without the fixed tag reviewed in the [agreed spec](superpowers/specs/2026-10-08-discord-gameplay-bugfixes.md). The user approved implementation and subsequently authorized lobby edits. No Discord messages/tags, commits, pushes, or Roblox publication are part of this delivery.

Changes were developed against a byte-for-byte snapshot of the existing dirty checkout in an isolated worktree. Integration back to `C:\Users\sreek\100-days-moon` checks each destination against the original or last-applied hash and stops on concurrent changes. Existing game, lobby, authored-asset, class, and world-generation work is preserved.

## Implemented changes

| Area | Behavior | Main source |
|---|---|---|
| Grinder and bracelet drops | Canonical intake follows the authored tray; supported floor and open front; reachable drops replace the blind eight-stud endpoint. Actual rotated collider/model bounds protect against wall/floor overlap. Failed restores retain bracelet contents. Decorative noncolliding meshes no longer intercept pickup rays. | `GrinderSystem`, `WorldItemSystem`, `SackSystem`, `WorldItemPlacementRules`, `GrinderIntakeRules`, corpse/astronaut drop restorers |
| Generator rejection | Only living nearby aliens block fuel. A manual rejected drop stays recoverable and shows a short personal notice; scans and forced releases do not spam it. Bracelet-restored corpses retain their dropping-player attribution. | `ShieldGenerator`, `EnemySystem`, `GeneratorFuelVfxController`, `FoundationApp`, `Network` |
| Crafted output | First grab frees the output slot but keeps that output view and drag lease. Successful equip/use/storage or explicit drop completes it. GUIDs and drag revisions isolate delayed feedback. Real battery/storage handlers and equipment reads authorize only the owned held output; touch exposes an explicit drop action while movement remains locked. | `CraftingSystem`, `CraftingFlowSystem`, `CraftingFlowController`, `InteractionController`, `MobileActionButton`, `WorldItemSystem`, `LoadoutSystem`, `RangedWeaponSystem`, `SackSystem` |
| Expedition stock | Every recipe has shared successful-craft stock based on original crew size. Each upgrade: 1/member; knife and rifle: 2 each/member; battery: 24/member. No replenishment; paid restoration does not charge twice. Spare weapons can be crafted while personal equip restrictions remain. | `CraftingCatalog`, `CraftingSystem`, `RunState`, `CraftingUIController`, `GameConfig` |
| Mining | Removed crack pool, geometry, updates, cleanup, and tuning; retained other mining feedback and rewards. | `MiningPresentationController`, `MiningConfig` |
| First-person view | Locally hides cached neck/torso parts only when they obstruct the near-center view; restores safe body visibility and external-camera transitions. | `CameraModeController`, `GameConfig.CAMERA` |
| Loading | Replaced the false crew-count warning with `KEEP YOUR CREW ALIVE.` using normal briefing presentation; readiness/failure flow retained. | `LoadingScreen`, `GameConfig.HUD` |
| Lobby | Preserved selection lock; guests crossing during reentry cooldown are returned outside rather than stranded uncounted. Departure shows `TELEPORTING...` during reservation/teleport. | `PartyQueueSystem`, `GameConfig.LOBBY_QUEUE` |

Stock values are initial ceilings, not full-expedition balance proof. Material costs, resource-generation demand, starting items, and intentional POI battery loot remain unchanged.

## Focused verification

- Grinder: 263 assertions covering geometry, rotated bounds, actual restoration paths, material conservation, full bracelets, drag authorization, power-loss cleanup, decorative queries, and rollback.
- Fuel: 14 rejection scenarios, 40 assertions using the real nearby-enemy predicate, and 11 real release-callback assertions. Dead/distant aliens and forced releases are included.
- Crafting: 365 transaction cases across all 11 recipes and crews of 1/2/6, plus real output lifecycle and recharge/consume/storage/input handlers, stale event ordering, exact drag identity, final-unit contention, paid restoration, 35 stock catalog checks, and 21 output rule cases.
- Camera: 31 offline visibility checks, including captured native idle poses, R6/R15, rotated/scaled body bounds, tools/limbs, hysteresis, and handoff restoration.
- Lobby: 30 real module callback checks including selection, reentry, reservation yield/failure, retry exhaustion, roster departure, and distant-root rejection.
- Existing targeted rifle-battery, upgrade, and resource-allocation checks passed. The 100 solo/full-party seed pairs retained 51,232 resource and 19,360 geography assertions. No allocator/cost/loot rebalance was made.
- Formatting and Luau compilation pass for all 34 changed Luau files. Game and lobby Rojo builds pass; whitespace checks pass. Source review findings are resolved, including the real Loadout getter dependency discovered in Studio.

These fixtures execute production functions with engine/service doubles. They do not prove native touch layout, physics, replication, or full-run balance.

Run the focused suites with `node tools/bug-reports/run-grinder-tests.mjs`, `run-fuel-tests.mjs`, `run-crafting-tests.mjs`, `run-camera-tests.mjs`, and `run-lobby-queue-tests.mjs` (each under `tools/bug-reports`). They use the existing Luau CLI runtime; the crafting runner includes its action and mobile-layer sub-suites.

## Studio and delivery status

Game place `114300851838412`: connected to the updated primary checkout. The following native checks passed using the running server's actual systems, with temporary test setup confined to Play:

- The front pickup ray hits `EmergencyFuelCellWorldItem.Handle`; manual grab succeeds, release returns to World, and the grinder does not lock it.
- Iron fragment drops from 1, 3, and 6 studs land unanchored inside the actual tray. A powered deposit destroys the processed item and credits exactly one Iron.
- A nearby living tagged alien blocks fuel, leaving it present and unlocked with unchanged fuel. The client renders the exact rejection notice. Marking that alien dead removes the block and the same fuel is accepted.
- Original crew size is 1; replicated solo stock matches configuration. A crafted Lunar Bracelet T2 appears at the authored hover position, spends its one stock unit, remains Dragged after first grab, and successfully equips. A spare Space Knife can be crafted while owned, stays held after pickup is rejected, and explicitly drops back to World.
- After correcting the nested equipment getter, a held crafted battery stores successfully while `CraftingActive=true`, raising bracelet contents from 1 to 2 with battery stock remaining at 23. A real client recharge request while crafting is active consumes another held crafted battery and raises rifle charge from 25 to 75. Craft stock does not return.
- Actual Shift+W input with a controlled 70-degree downward camera exercises local torso/neck suppression and restoration. A subsequent viewport capture has a clear center while safe body parts remain visible.
- The updated game initializes and the loading screen exits after readiness. Existing missing-audio/optional-decoration/performance warnings remain separate from these fixes.

The full SurfaceGui output-view walkthrough, native touch layout/input, multiple avatars/respawn, observer mining feedback, and two-player stock/rejoin checks remain pending. Controlled server calls prove physical item behavior and stock transitions; they are not a full client interaction walkthrough. The native battery failure was reproduced with the real equipment getters, fixed, reviewed, and successfully retested.

Lobby place `92212675925524`: user connected only the game. Lobby source/tests are ready; live billboard and multi-player queue checks remain pending.

The two intentional pass-through reports remain unchanged. The non-reproducible Can't Leave Game report remains unverified; no speculative quit patch was made.

Both source trees are free of the temporary Studio QA bridge. Game Studio was returned to Edit mode, and the final equipment correction and bridge removal were confirmed in its synced scripts. Temporary Play entities, test stock/materials, and test character health reset when Play stopped. No place was published.
