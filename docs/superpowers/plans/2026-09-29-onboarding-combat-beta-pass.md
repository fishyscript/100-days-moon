# Onboarding and Combat Beta Pass Implementation Plan

> **For agentic workers:** Use systematic debugging and test-driven development for behavioral changes. Preserve the existing uncommitted work. Do not commit or publish.

**Goal:** Make the opening fight understandable, dependable, and recoverable, using the user's September 29 review as the approved direction.

**Architecture:** Extend the existing opening phases, server combat validation, raid presentation, and analytics. Keep damage, inventory, rewards, and phase transitions server-authoritative. Use existing module boundaries and make each area independently reviewable against the pre-task source snapshot.

**Tech Stack:** Roblox/Luau, Rojo, existing module tests, StyLua.

**Spec:** User's pasted review at `C:/Users/sreek/.codex/attachments/d8279432-4333-4092-afdd-ef3b32a1bc33/Pasted text.txt`, together with the seven recommendations it refines in this chat. This plan records the implementation decisions; its timings are beta test values.

## Global constraints

- Food, monetization, terrain, and later raid balance are out of scope.
- Preserve all pre-existing changes; baseline is `tmp/onboarding-combat-baseline-20260929-172118`.
- No Studio script-source edits, commits, pushes, or publication.
- All tuning belongs in GameConfig. Maintain strict Luau and mobile input support.
- Never confirm damage that the server rejected. Attack presentation must start locally without a network round trip.
- Do not turn co-op participation or crafting into a phase-completion requirement.

## Review focus

- A moving enemy at the edge of range, an obstructed target, and a hostile remote request must receive consistent, bounded validation.
- A player with a teammate-provided weapon must not receive a duplicate fallback or be counted as having crafted.
- Longer preparation must not consume the shield's intended first-fight fuel reserve.
- Wave two must wait for the first wave to clear, and newcomers in parties must be observable individually without gating the party.
- The one-use recovery reserve must not replenish repeatedly or imply that blocked refueling is available.

## Task 1: Combat reliability and feedback

- [x] Reproduce a concrete mismatch in aim readiness/acceptance using focused geometry tests; retain obstruction, facing, equipment and cooldown validation.
- [x] Align readiness and validation through a small shared geometry helper where warranted, with a bounded server tolerance for ordinary movement/latency.
- [x] Audit local swing and server-confirmed impact/kill feedback. Repair the real missing path without duplicating existing enemy audio.
- [x] Run focused tests and formatting; report remaining engine/audio proof separately.

Files: `MeleeController`, `MeleeSystem`, `MeleeWeaponRules` or a focused shared helper, focused melee tests, and only the existing interaction/audio modules actually required by the trace. Root owns GameConfig changes.

## Task 2: Readable threat and compact survival guidance

- [x] Make First Contact's actual approach available during warning and retain offscreen direction inside the ordinary distance threshold.
- [x] Reduce the marker when the nearby approach is visible; preserve later-raid behavior.
- [x] Consolidate low-O2 urgency into the existing meter, preserving sound and explicit text.
- [x] Test guidance rules and document touch/visual checks that need Studio.

Files: `RaidGuidanceController`, `RaidGuidanceRules`, their tests, relevant first-contact presentation modules, `VitalsHUDController` and its existing presentation module only if needed. Root owns GameConfig changes.

## Task 3: Preparation, encounter, and recovery

- [x] Trace shared crafting throughput, equipment acquisition, available iron, and generator drain before changing timings.
- [x] Set preparation to 60 seconds with weapon fallback at T-10; teammate weapons count as prepared. Keep the fallback knife for the run and do not expire it.
- [x] Protect preparation fuel from extra passive drain; leave normal raid damage and later survival unchanged.
- [x] First Contact uses one SwordAlien, then two, through existing completion-driven waves and one approach. Retain existing weapon damage and later raids.
- [x] Add a visible one-use opening oxygen reserve, retaining the current nearby-enemy refueling rule. Provide state-specific clear-enemies/refuel instructions and verify accessible restart fuel.
- [x] Give post-victory guidance a benefit: upgrade oxygen to explore farther.
- [x] Add behavioral tests for repeat grants, phase transitions, fuel protection and recovery eligibility.

Files: `RunOpeningSystem`, `RunOpeningRules`, `LoadoutSystem` as required, `ShieldGenerator`, `Oxygen`, `GameConfig`, relevant guidance paths and focused tests.

## Task 4: Honest analytics and verification

- [x] Separate true crafts, weapon acquisition source and fallback grants from chronological opening milestones.
- [x] Record active encounter timing and individual participation independently from crew completion; do not infer optional earlier actions from later funnel steps.
- [x] Run affected tests, targeted formatting, both Rojo builds, and inspect the task-only diff against the saved snapshot.
- [x] Update DESIGN with implemented behavior and write a short QA checklist for fresh solo/touch and mixed-experience crews, including the following raid.
- [x] Review the resulting changes independently and fix actionable findings.

Files: `OnboardingAnalyticsSystem`, its callers/config, focused analytics tests if needed, `docs/DESIGN.md`, and the task verification note.

## Evidence boundary

Source tests/builds do not establish perceived hit quality, authored sound audibility, mobile comfort, or retention. These require game-place playtesting with normal release timings. Record any tooling or authored-asset limitation explicitly; do not describe the game as QA-ready from static checks alone.
