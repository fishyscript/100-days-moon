# Discord Gameplay Bug Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable reports, make physical item handling predictable, add item-specific expedition crafting stock, and repair lobby queue edges while preserving the completed lobby work.

**Architecture:** Keep item ownership, processing, crafting transactions, and stock server-authoritative. Reuse the existing world-item lifecycle, physical grinder intake, crafting presentation, and compact HUD notice queue. Share intake geometry calculations where the current server/client paths disagree; avoid a new inventory census, persistence schema, or machine-menu system.

**Tech Stack:** Strict Luau, Roblox physics/Studio, ByteNet, existing React HUD, Rojo, StyLua, and the existing Luau CLI test tooling.

**Spec:** [Agreed decisions, stock table, and all 12 report dispositions](../specs/2026-10-08-discord-gameplay-bugfixes.md); [game design](../../DESIGN.md).

**Execution status:** Source implementation, review corrections, focused tests, and builds are complete. See [verification results](../../DISCORD_BUGFIX_VERIFICATION.md) for the native checks performed and the remaining touch/multi-player/lobby matrix. The original checklist below preserves the planned validation scope.

## Global constraints

- `default.project.json` targets the game place; `lobby.project.json` targets the lobby. The user's later approval includes lobby queue fixes. Preserve completed changes and authored assets.
- The checkout has substantial existing game and lobby edits. Capture the current baseline; preserve unrelated hunks. In particular, retain battery crafting, recipe colors/discovery, loading readiness, world-generation recovery, and class changes.
- At execution, apply the worktree skill and choose an isolated baseline containing the needed current game changes. Do not silently substitute stale HEAD for the dirty game source, reset another agent's work, or commit their changes.
- Scripts are repo-owned; no Studio script-source writes. Confirm the game place before runtime inspection or non-script geometry changes.
- `--!strict`; all new tuning belongs in `GameConfig`; preserve server validation and touch support.
- Stock is shared, finite per expedition, and based on the original crew. Use the spec's explicit per-recipe values. No restock or new datastore fields.
- Human review precedes commits. Produce reviewable diffs for these eight tasks; do not automatically commit, publish, or mark Discord reports fixed.

## Review focus

1. Extremely close drops, side/back approaches, and walls must not teleport an item through a machine. Task 1 tests these separately from successful front deposits.
2. Power-off/wrong-input rejection must leave startup fuel unanchored, unconsumed, and reachable. Tasks 1–2 test rejection and later recovery.
3. Delayed/out-of-order grab feedback must not close the current output view or release the wrong item. Task 3 tests event order and identity.
4. Simultaneous crafts and rejoin/output restoration must not overspend or replenish stock. Task 4 tests exact accounting and stable crew size.
5. UI behavior must survive small touch screens, Guide Me off, respawn, and camera transitions. Tasks 2–7 include the applicable native checks.

## Execution order and ownership

Implement Task 1 first, then Tasks 2–4 with one owner for shared `WorldItemSystem`, `InteractionController`, `CraftingSystem`, `GameConfig`, and `Network` changes. Tasks 5–7 can be delegated independently once their exact hunks are reserved. Use independent review of item conservation, output lifecycle, and stock accounting. Avoid concurrent edits to the same shared files.

### Task 1: Correct grinder geometry and reachable drop placement

**Files:**

- Modify `src/server/Systems/{SackSystem,WorldItemSystem,GrinderSystem,ShieldGenerator}.luau`.
- Extend `src/server/Modules/WorldItemPlacementRules.luau`; add `src/shared/Modules/GrinderIntakeRules.luau` for common intake geometry only.
- Modify `src/client/Controllers/InteractionController.luau` and grinder/drop tuning in `src/shared/Config/GameConfig.luau`.
- Add `src/server/Tests/GrinderIntakeRulesTests.luau` and `tools/bug-reports/run-tests.mjs`, using the existing Luau CLI runtime without new dependencies.
- Inspect `Workspace.GameMap.CraftArea.Grinder.{VisualHitbox,Collision}` in the confirmed game place. Persist any necessary measured geometry correction through the repo-owned grinder setup/configuration.

**Interfaces:**

- Add `GrinderIntakeRules.IntersectFrontSegment(origin: Vector3, destination: Vector3, intakeCFrame: CFrame, intakeSize: Vector3): Vector3?`. Normalize the intake frame so its documented front face matches the actual tray; this helper does geometry, not authorization or world raycasts.
- Add `WorldItemSystem.ResolveDropPosition(player: Player, itemSize: Vector3): Vector3?`; it owns the server character/facing and obstruction/surface queries. It must not require `GrinderSystem`.
- Preserve `WorldItemPlacementRules.ResolveSurfacePosition(...)`, `SackSystem.DropLast`, existing ownership/revision checks, and stored-item restore-failure rollback.

- [ ] Add failing tests for front segment intersection at 1/3/6 studs, side/back non-targeting, obstruction before intake, item clearance, and preservation of the existing eight-stud maximum drop reach. Run `node tools/bug-reports/run-tests.mjs grinder`; require the specific new assertions to fail before implementation.
- [ ] Inspect the live authored tray to identify the exact floor, side, rear, and opening blockers. Record part paths/transforms. Numeric tray sizes are absent from source, so measure them instead of inventing dimensions. Keep an open front and supported floor; ensure an emergency cell can be targeted from the front. Keep the guide hitbox noncolliding/nonqueryable and preserve player pass-through policy.
- [ ] Replace the blind eight-stud sack spawn endpoint with the first reachable front intake or an obstruction-clamped supported position on the player's side. Use swept item clearance, including an already-overlapping starting point. If no safe position exists, leave the item in the bracelet. Do not remove stored contents until the spawn succeeds.
- [ ] Use the same accessible `VisualHitbox` volume for release, loose-item scan, and client guide. Direct throws count when the item physically enters it. Assisted drag acceptance requires reachable front access or actual overlap, not an unclamped cursor through a wall. Preserve generator/grinder overlap priority and claim each item once.
- [ ] Keep wrong-input and power checks before locking an item. Startup fuel must remain loose and reachable on the tray/front ground. Do not return it to its opening spawn or duplicate it. Verify queue cleanup restores items on power loss.
- [ ] Run `node tools/bug-reports/run-tests.mjs grinder`; require PASS and exact material conservation. In Studio, test PC/touch at 1/3/6 studs, close-range facing, sides/back, and a blocked approach; repeat with full 5/10/15-slot mixed-ore bracelets, drag releases, and throws. Confirm Fragment=1 and Chunk=2 shared material, once each.
- [ ] Verify the mobile report's complete flow: visible deposit guide, ore accepted, shared balance increased, and fabricator accessible. If instructions do not state the physical action, use the existing guidance surface for "Drop ore into the grinder to refine it." Preserve the physical-intake interaction rather than adding a new prompt/menu.

### Task 2: Explain nearby-alien fuel rejection without trapping fuel

**Files:** `src/server/Systems/{ShieldGenerator,WorldItemSystem}.luau`, `src/shared/Modules/Network.luau`, `src/shared/UI/Foundation/FoundationApp.luau`, `src/shared/Config/GameConfig.luau`, and new `src/server/Tests/GeneratorFuelRejectionTests.luau`.

**Interfaces:**

- Keep `ShieldGenerator.IsFuelIntakeBlocked()` and the existing living-enemy proximity rules.
- Add server-to-client `Network.Packets.GeneratorFuelRejected` with a fixed reason code `NearbyAliens`. The client chooses configured copy; do not accept a client assertion that fuel was rejected.
- Use the existing compact personal notice queue, independent of Guide Me. Configure notice duration 2 seconds and per-player cooldown 2 seconds in `GameConfig`.

- [ ] Add failing checks for a valid fuel release into a blocked intake, thrown fuel reaching it after release, no charge/item consumption, no nearby enemy, a dead enemy, and a distant active raid. Deduplicate by item/release revision and player cooldown; repeated scans are not new attempts.
- [ ] Associate the notice with the validated releasing player/last interaction attempt. Keep blocked fuel in normal world physics; do not bounce, anchor, delete, or process it. Preserve existing automatic acceptance after the last nearby live alien clears if fuel remains in the intake.
- [ ] Display "You can't refuel during a raid while aliens are nearby." once per eligible attempt, including when Guide Me is off. Avoid a notice merely for hovering an item.
- [ ] Run `node tools/bug-reports/run-tests.mjs fuel`; require PASS. Studio-test corpse fuel, ore fuel, startup cells, PC/touch drops and recovery, repeated intake scans, and refueling immediately after the nearby threat clears.

### Task 3: Keep crafted output held through equip or drop

**Files:** `src/server/Systems/{CraftingSystem,CraftingFlowSystem}.luau`, `src/shared/Modules/{CraftingOutputRules,Network}.luau`, `src/client/Controllers/{CraftingUIController,CraftingFlowController,InteractionController}.luau`, `src/server/Tests/CraftingOutputRulesTests.luau`, and `tools/expedition-integration/run-crafting-output-tests.mjs`.

**Interfaces:**

- Preserve `CraftingOutputRules.ShouldFreeSlot(ready, state)` freeing the slot on successful grab.
- Append a distinct `CraftingResultReason.OutputGrabbed` without renumbering existing reasons; reserve `OutputCollected` for real completion.
- Add a server-generated `outputId: string` to `PendingOutput`, the output's `CraftedOutputId` attribute, and `CraftingResult`. Use an empty string for results unrelated to a particular output. Extend `OutputFeedbackCallback` to `(Player, string, boolean, number, string) -> ()`, with output ID last, and thread it through `CraftingFlowSystem`. Bind the view to the ID on successful creation; ignore lifecycle feedback for a different ID.
- Add `InteractionController.GetDraggedWorldItem(): (BasePart?, number?)` and consume it through the existing `OnDragStateChanged` signal. Track the exact crafted item and drag revision for the active output view.

- [ ] Add failing lifecycle cases: reveal -> ready -> grab keeps output view and drag authorization; successful equip/use/store or explicit drop returns to recipes; failed equip stays in output view. Test both orders of server feedback and replicated drag state, plus stale feedback after a later output.
- [ ] Separate releasing the machine's pending-output slot from completing the player's interaction. First grab must not call `ReturnToCraftingUI`, disable output interaction, or trigger the controller's forced `EndDrag` path. Preserve a single valid drag owner and actual-acquisition analytics.
- [ ] Handle explicit menu exit, death, disconnection, and item destruction with normal authoritative release/cleanup; no stuck camera and no duplicate output. Rejoin restoration remains distinct from a new craft.
- [ ] Inspect `Fabricator.HoverPart`, the largest output bounds, and `LunarBraceletT2` in Studio. Correct only confirmed output clearance/support issues after the lifecycle repair; do not mask the forced-drop bug with a broad collision change.
- [ ] Run `node tools/expedition-integration/run-crafting-output-tests.mjs` plus `node tools/bug-reports/run-tests.mjs output`; require PASS. Studio-test holding the bracelet for several seconds, moving it, equip/use/drop, teammate pickup, rapid second crafts, and PC/touch camera restoration.

### Task 4: Add balanced shared crafting stock and remove false weapon crafting restrictions

**Files:** `src/shared/Config/GameConfig.luau`, `src/shared/Modules/{CraftingCatalog,Network}.luau`, `src/server/Systems/{RunState,CraftingSystem,CraftingFlowSystem}.luau`, `src/client/Controllers/CraftingUIController.luau`, new `src/server/Tests/CraftingStockTests.luau`, the output test harness, and `docs/{DESIGN,CRAFTING_BALANCE}.md`.

**Interfaces:**

- Add positive-integer `stockPerCrewMember: number` to every recipe and `CraftingCatalog.RecipeDefinition`; exact values are in the spec table.
- Add `RunState.GetOriginalCrewSize(): number?`, fixed when the run becomes Active from the configured expected roster; direct Studio runs snapshot admitted participants at that transition. Return nil before initialization; never freeze stock to an arbitrary early single-player fallback.
- Add `CraftingSystem.GetRemainingStock(recipeId: string): number?`. Keep limit/used counters in run-owned memory and initialize each recipe once.
- Add stock remaining/limit attributes alongside existing replicated material attributes, and append `CraftingResultReason.OutOfStock` without changing existing numeric codes. Use "OUT OF STOCK FOR THIS EXPEDITION".

- [ ] Add failing tests covering all 11 recipe caps at crew sizes 1/2/6, exact last craft, over-limit rejection, concurrent requests for the final unit, invalid recipes, insufficient materials, failed output spawn, invalid session, and a locked recipe. Failed requests spend neither stock nor materials.
- [ ] Freeze original roster size in `RunState` and initialize stock from catalog values. Do not import `RunSessionSystem` into `CraftingSystem` and create a require cycle. Disconnect/death/rejoin/late arrival must not recalculate limits.
- [ ] Make successful output creation, material spend, and stock decrement one non-yielding server transaction, with cleanup on failure. A previously paid deferred/rejoin output restores without another stock charge. No event for consumption/loss/drop may replenish counters.
- [ ] Remove personal ownership/full-hotbar eligibility from weapon production, including deferred weapon output restoration. Keep server pickup/equip validation and upgrade prerequisites. An equipped player can craft a physical spare for a teammate; this does not grant duplicate personal loadout slots.
- [ ] Replicate stock to all teammates, including rejoiners. Show remaining expedition stock separately from affordable quantity. Available crafts are `min(material affordability, remaining stock)`; preserve blue only when fully craftable and gray otherwise. Use the distinct out-of-stock message instead of the misleading hotbar instruction.
- [ ] Update the existing output fixture that currently expects a full hotbar to reject rifle crafting. Run `node tools/bug-reports/run-tests.mjs stock`, `node tools/expedition-integration/run-crafting-output-tests.mjs`, and `node tools/expedition-integration/run-rules-tests.mjs RifleBatteryCraftingTests UpgradeCatalogTests ResourceAllocationTests`; require PASS and unchanged ore guarantees/POI loot.
- [ ] Studio-test two players viewing stock, crafting for each other, racing the final craft, using batteries, and rejoining. Document the proposed stock values as initial tuning. Do not claim full-run balance without expedition playtesting.

### Task 5: Remove mining cracks

**Files:** `src/client/Controllers/MiningPresentationController.luau` and only crack-related `GameConfig` fields.

- [ ] Remove crack segment pools, creation/update calls, validation, and cleanup. Preserve hit highlights, particles, sounds, mining damage, drop logic, colliders, and the existing material-discovery change.
- [ ] Search for orphaned crack references and compile touched source. In Studio, strike several ore shapes locally and as an observer: no floating crack geometry; other feedback and mining rewards remain intact. This deletion does not require an implementation-mirroring unit test.

### Task 6: Stop first-person neck/torso clipping

**Files:** `src/client/Controllers/CameraModeController.luau`, relevant camera tuning in `GameConfig`, and existing animation/sprint controllers for read-only diagnosis unless the reproduction establishes a fault there.

- [ ] Reproduce Shift sprint while looking down in the game place, and identify the obstructing neck-cover/torso part through local visibility inspection. The report video shows a large circular neck/torso surface; distinguish this from a separate mouse-lock interaction.
- [ ] Correct local first-person visibility/clearance for the confirmed obstruction. Keep the visible-body intent where it fits safely; do not add third-person gameplay or alter other players' character visibility. Put any clearance tuning in `GameConfig` and avoid per-frame allocation.
- [ ] Verify idle/walk/sprint/jump, steep look-down, equipped weapon, common avatar scales, touch sprint, respawn, spectating, and crafting/cinematic transitions. Record native visual evidence; static compilation is not proof of camera correctness.

### Task 7: Replace the misleading game loading warning

**Files:** `src/shared/Config/GameConfig.luau` and `src/loading/LoadingScreen.luau`.

- [ ] Replace the unconditional line "THE CREW COUNT DOES NOT MATCH." with "KEEP YOUR CREW ALIVE." Present it as a normal briefing line rather than a roster error. Retain the existing loading readiness and failure behavior.
- [ ] Check desktop/small touch layouts and reduced-motion mode. Confirm the removed sentence has no live reference and the screen still exits on genuine world readiness.

### Task 8: Lobby queue count and departure state

**Files:** `src/lobby/server/Systems/PartyQueueSystem.luau`, `GameConfig.LOBBY_QUEUE`, and `tools/bug-reports/run-lobby-queue-tests.mjs`.

- [ ] Preserve the host-selection lock/barrier. Validate physical overlap before handling touches; move an uncounted guest outside if they reenter during the cooldown, so the next valid entrance counts normally.
- [ ] Replace zero with `TELEPORTING...` while reservation/teleport is in progress. Preserve retry, failure, departure, and roster behavior.
- [ ] Test real module callbacks with reservation yields/failures, selection locks, guest reentry, full-party acceleration, and distant roots. Build the lobby; verify the authored billboard and multi-player queue in Studio where available.

## Final verification and delivery

- [ ] Review the accumulated diff against the execution baseline. Confirm lobby changes are limited to approved queue fixes, with no dependency/persistence changes, speculative quit fix, decorative rock changes, or unintended starting/POI loot changes.
- [ ] Format only changed Luau files during concurrent development; run `stylua --check` on that explicit set. Compile changed files with the pinned Luau compiler and run the focused commands listed above once after integration.
- [ ] Build the game with `rojo build default.project.json -o tmp/discord-bugfixes-game.rbxl`; require a successful build. Do not treat a source-only build as containing every Studio-authored machine asset.
- [ ] Complete the game-place Studio matrix for physical deposits, recoverable rejection, output holding, two-player stock, mobile guidance, first-person view, and loading. If a required native check is unavailable, label it pending instead of claiming the report fixed.
- [ ] Deliver per-fix changed files, test results, Studio evidence/pending checks, and non-repro/intentional report dispositions. The user reviews before commit or release.
