# Chunk 5 stabilization plan

Status: authorized by the user on 2026-09-27. Source repairs, guarded canonical source integration and combined strict coverage of all 100 seeds are complete; Gate 5 acceptance remains open. Strict Attempt05 passed 99/100, and a full rerun passed the corrected seed 91 plus seed 104729 as a control. This is not a single green 100-seed run. The accepted art and relief remain the target. Current implementation and evidence are recorded in the [stabilization review](terrain-rework-chunk-5-stabilization-review.md); the four review documents await their separate guarded copy.

## 1. Keep resource selection consistent across party sizes

Reproduce the missing solo Coal reserve at seed 501736686 using the existing allocator fixture. Record candidate roles, order, protected bonus choices and stopping conditions for party sizes 1 through 6. Make the selected fuel-reserve prefix stable as party size grows, retaining every solo deposit and the current material/fuel/bonus targets. Do not reduce costs, rewards, habitat checks or clearance requirements to pass the test.

Validate the corresponding decor blocker set. The builder currently uses the maximum-party allocation as its exclusion set; the validator checks actual solo deposits. Confirm whether the offending deposits at seeds 20 and 29 are missing from that maximum-party set before changing it. Restore the shared blocker invariant in both placement and omission-certificate validation. Prefer repairing the nested allocation contract over layering inconsistent special cases into the validator.

Files: `src/server/Modules/ResourceAllocator.luau`, and only if the evidence requires it, `WorldManifestBuilderV3.luau` and `MapGenerationValidator.luau`. Reuse `ResourceAllocationTests` and the strict cross-party manifest checks as the acceptance criteria.

## 2. Supply legal resource sockets without changing the economy

For seed 1 and other shortfall seeds, count Coal-capable sockets before and after maximum-party material reservation, bonus protection, fuel reservation and spacing filters. The current six-player demand is 90 guaranteed Coal units plus 39 bonus units; seed 1 produced only 27 bonus units. Solo generation also computes this maximum-party allocation for decor exclusions.

If legal supply exists but allocation order consumes it, repair reservation/order while keeping the current demands. If it does not exist, use the existing bounded deterministic socket-generation/repair path to add safe supply. Preserve source socket identities and keep each required habitat and reveal band valid.

## 3. Repair unsafe or infeasible placement candidates

Instrument rejection reasons for the EjectaFanLandmark/cargo-host and Level 1 medium-formation failures. Count geometry, composed slope, prior reservation, POI pad/socket/entrance, route, decor-witness and candidate-budget rejections. Choose a bounded deterministic search change only after a concrete rejected-candidate witness identifies the limiting condition. Do not simply raise every search budget or relax collision/slope rules.

Inspect the Crimson Chamber roof-depth failures at seeds 50 and 85 against the final terrain sampler, cave volume and host formation. Keep the minimum roof-depth check; repair placement or terrain/cave composition as the measured cause requires.

## 4. Revalidate and review

Run focused regressions first, then the 100-seed manifest/sampler diagnostic and strict deterministic/full-party suite. Update exact golden fixtures only after validating the final geometry and certificates; a larger decor omission count is a quality change that must stay visible in the report. Evaluate whether the generation version needs to advance if deterministic output changes.

Repeat normal bootstrap, representative POI/chamber approaches, a full five-region expedition, mining/carry/upgrade/return and raid checks after the fixes. Repeat the comparable foreground performance captures, and finish separate-client lifecycle checks and a physical phone/tablet test. Return to the user for Gate 5 gameplay acceptance. No commit, push or publish is included.

The final-source normal Studio Play check used seed 92 (generation 10, asset set 7, digest `5da82ace`). The native Level 1 core passed **3/3** Terrain-ray checks and its three rocks had full-PBR SurfaceAppearances; **124** ore nodes carried **372/372** Host/Near/Far full-PBR bindings. Playable took **24.2531 seconds** and Ready **31.8239 seconds**, above the 10/22-second targets. A fixed-camera 1365×768 desktop capture at RestoreGenerator level 0 measured **127.2369 FPS** at Quality 21 (mean 7.8594 ms, p95 10.5147 ms) and **156.1777 FPS** at Quality 1 (mean 6.403 ms, p95 7.3848 ms). Ordinary server-authoritative dragging and fueling moved generator fuel from 0 to 40; a complete mine–carry–fuel–upgrade loop and unassisted expedition were not established. Physical phone/tablet, separate-client, raids and full gameplay review remain open. Canonical SHA-256 matches all twelve final source files; Game, lobby and scoped Rojo builds passed, and Studio was restored to Edit with Quality Level 21 and seed override 104729.
