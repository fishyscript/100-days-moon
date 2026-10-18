# Overnight gameplay review — 2026-10-17

Reviewed `358a219..358dd6369f24ee594dc44765d3853cbd4fe33320` using `git show` for each gameplay commit. `358dd63` was HEAD when this review started. Docs-only commits `a0da853` and `358dd63` were excluded. Source locations below refer to that committed snapshot.

**Findings: 0 high, 1 medium, 0 low.** Only one confirmed finding; there are no second or third findings to rank.

## 1. Medium — Claimed starter pickaxes still block usable items behind them

- **Commit:** `594e61e` — Let the pickup aim look past items you can't take.
- **Location:** `src/client/Controllers/InteractionController.luau:618–621` (`PickupAimAssist.Raycast`); eligibility predicate at `:594–603`.
- **Concrete failure scenario:** During `NormalRun`, a player who already claimed their starter aims at a pile with another opening starter pickaxe in front of an otherwise usable world item. Both items are in grab range, the front item is in `World` state, has no drag owner, and has no conflicting pickup reservation. `IsAvailable` returns true for that front pickaxe, so the new retry loop selects it and stops before considering the rear item. This also prevents the touch assist from seeing a rear candidate along that ray. The new `ALREADY CLAIMED` label does not change selection eligibility.
- **Code evidence:** `InteractionController._canUseWorldActions` (`src/client/Controllers/InteractionController.luau:300–309`) gives a claimed starter the ordinary action check, which allows normal-run world actions. The server explicitly rejects this grab in `src/server/Systems/WorldItemSystem.luau:1413–1417`: `TryBeginDrag` returns `DragReason.Invalid` when an opening starter fails `LoadoutSystem.CanAcquireStarterPickaxe`. That predicate rejects `OpeningPickaxeClaimed == true` at `src/server/Systems/LoadoutSystem.luau:731–738`. The player therefore cannot carry this front item out of the way through the selected action. The new tests at `tools/onboarding/run-pickup-selection-tests.mjs:180–186` incorrectly require the claimed starter to remain selected. This contradicts the explicit claimed-pickaxe acceptance check in `docs/specs/pile-targeting.md`.
- **Impact:** Phase 1 leaves its named unusable-pickaxe pile case broken on direct selection and touch assist. This is an incomplete fix of existing behavior, not a newly introduced server exploit or a failure of the retry loop's wall checks.
- **Suggested fix:** Include the replicated starter-claim restriction in selection availability so a claimed opening pickaxe is skipped by both direct and assisted rays. Keep the server validation unchanged. Preserve selection for items that can legitimately be carried even when they cannot be equipped. Replace the contrary test expectations with rear-item selection checks for direct and touch paths, including a wall behind the skipped pickaxe.

## Per-commit results

| Commit | Result |
| --- | --- |
| `06f8dcf` — accepted-hit enemy HUD priority | No serious findings. Accepted melee focus remains bounded by the configured hold window and enemy validity; accepted feedback supplies the actual damaged target. |
| `cd38439` — melee fallback wall fix | No serious findings. Both original blocker hits and the fallback segment are checked; client and server retain reach/cone validation. |
| `33ccb87` — pickup refusal/carry notices | No serious findings. Notices consume existing server results; the new UI subscription has cleanup and carry notices use the configured cooldown. |
| `55232b8` — touch combat buffering | No serious findings. Non-ore button presses leave hold state untouched and use the existing one-shot activation/buffer path. |
| `1d70c7d` — eligibility labels | No separate serious findings. Labels remain advisory and server checks still decide actions. The claimed-starter selection mismatch is counted once under `594e61e`. |
| `594e61e` — pile targeting phase 1 | One medium finding above. No additional serious findings in retry bounds, filter restoration, or wall/terrain occlusion. |

## Verification and limits

- Read `AGENTS.md`, recent session entries, the docs index, design reference, and relevant system notes. Ran `graphify query` before searching or reading source context beyond the diffs; confirmed relevant paths in source.
- Traced the combined `InteractionController` selection, touch hold/buffer, label, request, and feedback paths against server starter acquisition, upgrade, and storage restrictions. Independent read-only reviews covered combat and pickup/pile behavior.
- Read-only `luau-compile --null -O0` and `--null -O1` checks passed for `InteractionController`, `HotbarController`, `EnemyHUDController`, `FoundationApp`, `MeleeHitRules`, and `MeleeHitRulesTests`. These six files were confirmed unchanged from the reviewed HEAD at that checkpoint; subsequent concurrent edits to `FoundationApp` are excluded. Compilation checks syntax/register limits; it is not a strict-type analysis or gameplay proof.
- Did not run the test runners that generate fixture files, because this job permits only this report to be written. No Studio actions or runtime playtests were performed. Findings are based on concrete source control flow, not a claimed runtime reproduction.
- This review created only this report and made no source edits or commits. Existing untracked files and concurrent uncommitted discovery changes were left untouched and are outside the reviewed range.
