# Starter-region coverage decision

The approved chunk-5 stabilization repairs are implemented in the terrain worktree. The strict suite now passes seeds 104729 and 151091449, then rejects seed 528065038 because reveal level 1 has no surface decoration clusters.

## Evidence

- Seed 528065038, generation 10 / asset set 7 / digest 5016ea92: all eight starter formations are omitted with actual resource-blocker certificates. Sixteen starter deposits remain (ten Coal, six Iron).
- Existing resource-aware searches found zero complete local cores. The two LowRidges found at most one of their required three rocks; no local craterlet passed.
- A disposable world-level craterlet fallback ran the existing bounded search and still left level 1 uncovered. It passed the full terrain sampler but did not fix the quality failure; it was not promoted.
- The previous 100-seed discovery report did not capture per-level coverage. Four further seeds omit all eight starter formations (16180339, 27, 36, 92); they are candidates for the same problem, not confirmed empty regions.
- Current tests retain the every-level coverage requirement. No clearance, slope, budget, ore yield, recipe cost or quality threshold was relaxed.

## Recommended follow-up: reserve starter decoration before resource placement

1. Select one complete three-rock CompactRidge core on an accepted level-1 formation, using the existing imported assets and full camp, reveal, route, POI, footprint, separation and slope rules.
2. Carry that small reservation into socket placement and maximum-party allocation. Choose alternative legal ore locations around it; preserve socket identities across party sizes, required resource levels/habitats, total guarantees, bonus targets and rewards.
3. Keep deterministic bounded searches. If the reservation makes resource demand infeasible, try the next eligible core within a configured cap and fail visibly when the bounded choices are exhausted.
4. Feed the accepted core into normal decor selection and native publication. Keep the existing hard instance/part budgets and final terrain/ore clearance validation.
5. First prove seed 528065038 and the four related candidates, then rerun the 100-seed repeat/full-party/sampler suite, normal startup and the user-facing starter-area review.

This changes generation order and can move some starter ore locations in the new generation version. It does not require another asset import or alter mining rewards, resource demand, shield radii or progression costs.

The alternative is an explicit design decision to allow some starter regions to have only terrain and ore shells, without ordinary surface decorations. That would change the coverage acceptance criterion and leave the visual sparsity visible in the report.

## Approval status

The user approved reserving starter decoration before resource placement on **2026-09-27**. The approval covers this generation-order change while retaining the existing safety, economy and quality contracts. The implementation now repairs only drafts without a complete physical starter rock core; already populated starts keep their layout. It tries at most twelve deterministic cores, restores socket records between attempts, validates allocations for all crew sizes, and pins the accepted three placements in normal decoration selection.

Initial seed 528065038 checks pass for solo and full crew, including the final terrain sampler and actual native publication of all three required rocks without rejection. Broader focused and strict verification remains in progress. Reallocation preserves resource demand, reward values, bonus targets and guarantees; exact per-seed resource mix can change. In the first solo result, total deposits/yield remain 131/292, while Iron yield changes from 41 to 38 and Bismuth from 48 to 51. The disposable craterlet fallback described above failed to restore level-1 coverage and was not promoted.
