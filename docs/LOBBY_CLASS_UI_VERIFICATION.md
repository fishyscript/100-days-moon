# Lobby Class UI verification - 2026-10-13

Implementation worktree: `C:/Users/sreek/.codex/worktrees/lobby-class-ui/100-days-moon`. Changes are uncommitted and unpublished. Existing unrelated work is preserved.

## Implemented behavior

The artist-authored ClassUI binds two test classes: Recruit (Astronaut, free and neutral) and Salvager (Prospector, 100 Coins, mining 1.15 and hunger 1.10). All classes remain listed. Personal stock resets at the shared UTC midnight boundary; normal rerolls cost 25 Coins. Lucky improves Salvager availability from 50% to 90%; its Studio TEST action is free, and the published payment action remains disabled until a real product/economy is configured. Prices are test placeholders.

Purchases permanently unlock and automatically equip. Owned classes can equip while out of stock. Visible currency is Coins, while existing StarDust save fields, receipts and grants remain compatible. Schema 3 adds a separate ClassShop record; both place readers support it. Legacy ownership and historical frozen runs are retained.

Authored art is bound rather than regenerated. Runtime additions include the reset text, normal/Lucky odds and feedback/motion. The preview uses the existing astronaut NPC, with bounds-based camera fit along the authored camera approach. NPC geometry, scale and marker are unchanged. BACK is the intended close button, including mobile. Coins + only has feedback; no shop is fabricated.

## Source, fixtures and builds

Latest root rerun exited 0:

| Suite | Result |
| --- | --- |
| Stock / class / route / expedition / state rules | 8 / 33 / 8 / 24 / 11 |
| Profile boundary / shop server / client reconciliation | 61 / 53 / 28 |
| Preview zoom input and cleanup | 27 |

The profile suite composes the real confirmation boundary, authorized route module and immutable expedition state: exact-balance Salvager purchase yields 1.15/1.10; later Recruit selection leaves the current run unchanged and makes the next run neutral. Schema-2 Medic ownership/equipment is retained, Recruit is effective for new lobby routes, and a historical Medic run keeps its modifiers. These are module fixtures, not a published cross-place journey.

Both full Rojo builds pass. Scoped StyLua, Luau syntax compilation and Roblox-aware analysis pass for amended files. Broader existing dependency/project diagnostics remain, including DecorCatalog, so no globally clean typecheck is claimed. A fresh-directory rules-runner fixture with external LUAU_BIN also passed.

## Native lobby evidence

Confirmed lobby place: `92212675925524`; game place: `114300851838412`. Scoped Rojo graphs have explicit place allowlists. Script sources were changed only in the repository and synced through Rojo. No screen-control tools were used after the user's restriction.

Final normal-avatar native suites passed **55 view checks** (`final-no-overlay-view`) and **81 lifecycle checks** (`final-no-overlay-flow`). These are the latest source including BACK-only mobile closing and authored-camera-direction fit. Tests cover cancellation/reopen, reduced motion, balance retargeting, pointer consumption, camera replacement, destroyed/replaced GUI cleanup, absence of duplicate CLOSE overlay and projected NPC bounds. Synthetic pointer fixtures do not establish physical touch delivery.

Real client/server shop observations in the existing Studio mock profile store:

- Zero-balance purchase rejected locally.
- Studio Lucky reroll changed availability without charging Coins.
- Exact 100-Coin purchase left 0 Coins and confirmed owned/equipped Prospector, with no pending mutation.
- Normal reroll spent exactly 25 Coins and left the same reset timestamp, `1792022400`.
- Both classes stayed listed. Salvager remained owned while out of stock; switching to Recruit and back to out-of-stock Salvager succeeded at 0 Coins.

These observations prove ordinary Studio request paths, not production datastore durability or persistence across a new Studio server.

## Artwork and device evidence

Native edit-mode comparison of 520 authored nodes found zero unexpected differences. The only permitted changes were ClassUI.Enabled true -> false and ResetOnSpawn true -> false. The old SurfaceGui remains disabled and recoverable. Backup: `assets/ui/lobby-authored-2026-10-13/ClassUI-and-ExpeditionClassesUI.rbxm`, SHA-256 `AE645C334948F1BB68035C8C471D67EF509C1B23D23BB814C9B40FF04F881617`.

Visible-window runtime captures inspected desktop, iPhone 7 landscape, iPhone 17 Pro landscape and iPad Pro M5 13-inch landscape. Full NPC body fits the open center; Salvager shows the actual positive and negative modifiers. Countdown sits below the Classes panel and Odds tab. Normal odds are grey and Lucky odds gold, separated by a divider. Odds screenshot visibility was set directly for visual inspection only; gesture behavior is covered separately by fixtures.

Known authored sizing limits: the compact phone Odds target is approximately 13 pixels tall and main actions approximately 30 pixels tall. The tablet's 4:3 viewport clips outer portions of the authored side panels. The user explicitly elected to keep artist sizing for now; no responsive redesign was applied. Physical touch/readability acceptance remains outstanding.

Some intermediate captures showed a dark 3D scene because both Studio windows were minimized, confirmed read-only. Those captures are invalid evidence of camera obstruction. Later visible-window captures showed the scene and complete NPC normally.

## Game consumer acceptance limit

The first game Play timed out during existing map initialization. A second run generated seed 104729 in 31.85 seconds and initialized all systems. Bootstrap/map initialization files were unchanged by this feature. A normal starter pickaxe pickup packet succeeded. Finite Studio setup commands defeated only registered first-contact enemies through EnemySystem.Damage and allowed normal phase progression to RestoreGenerator. Fuel setup did not consume an untouched corpse because production requires a prior crew pickup. The run ended from oxygen depletion before normal-run Mining/Hunger comparison completed.

Therefore actual authoritative mining health deltas and timed hunger ratios are **not yet verified in native gameplay**. No phase, modifier, health delta or result was fabricated to claim success. Published queue admission, cross-place transfer and production save durability also remain untested and outside publication authorization.

## Cleanup and review

A temporary marked astronaut StarterCharacter was used earlier when avatar loading stalled. After the user objected it was immediately removed; LoadCharacterAppearance was restored true, no StarterCharacter remained, and the normal Roblox avatar loaded successfully for subsequent native tests. The class NPC was preserved. No further avatar substitution is part of this feature.

Both places were returned to Edit. Lobby ClassUIQA/ClassShopQA and game ClassGameplayQA/ClassMiningQA scripts were removed after stopping both scoped QA Rojo servers. All QA opt-in/command/result attributes were removed. Device simulation was reset to default with landscape orientation. Verified no StarterCharacter, LoadCharacterAppearance=true, original NPC retained, ClassUI 238 descendants and old SurfaceGui 280 descendants. No testing avatar, extra mobile CLOSE or active QA script remains. The final scoped re-review accepted the consolidated source range with no remaining actionable source finding. No commit, push or publish has been performed.



