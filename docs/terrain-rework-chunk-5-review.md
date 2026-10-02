# Chunk 5 — integration verification and stabilization handoff

Status: **Gate 5 is not accepted.** The verification pass is complete, but production generation failures require a repair pass before final gameplay/performance sign-off. Game place `114300851838412`; date 2026-09-27. No commit, push or publish.

## Result and source scope

The accepted art works with native desktop mining, carrying and generator activation on the reviewed seed. The final 100-seed diagnostic completed **80 passed / 20 failed**. The strict deterministic/full-party suite and allocator suite remain red. No production gameplay, terrain, resource balance, or generation code was changed during this pass.

Only two existing source files changed: test expectations for current Coal recipe demand, final-terrain resource slopes, and the six certified omission witnesses on accepted generation-9 seed 104729. Socket identity, habitat, X/Z/yaw, final sampler safety, certificate checks and the solo-to-full-crew deposit contract remain enforced. Three Studio QA tools and a scoped Rojo project support inspection; the helpers are absent from `default.project.json`.

The reviewed changes, reports and retained evidence are mirrored to the canonical repository with baseline hash guards. See the [copy audit](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk5-evidence/canonical-integration.json). The accepted assets remain generation 9 / asset set 7. No new import is required.

## Final seed diagnostics

The [complete 100-row result](terrain-rework-chunk-5-seed-sweep.json) records the configured 18 representative seeds, then the lowest unused positive seeds to reach 100. Each row attempts a solo manifest, POI/manifest validation, final sampler validation at 16-stud grid spacing, and native rock budget preflight. It is not the strict repeat-determinism/full-party suite and does not publish each map.

| Failure | Seeds | Count |
| --- | --- | ---: |
| Required EjectaFanLandmark/cargo-host placement | 7, 23, 25, 30, 49, 65, 73, 83, 91 | 9 |
| Coal bonus allocation shortfall | 1, 36, 48, 90 | 4 |
| Decoration overlapping an actual resource | 20, 29 | 2 |
| Crimson Chamber minimum roof depth | 50, 85 | 2 |
| Level 1 medium formation slot 2 | 54, 55, 80 | 3 |

Coal bonus yields were 27, 24, 38 and 27 against the required 39. Seeds 23/25 have retained version-8 failure evidence from Chunk 3; the other failures have not been classified against a historical baseline. Current canonical equality only proves they were not introduced by this verification pass.

All 80 successful rows passed their sampler checks and rock preflight. The registry was independently verified as 58 assets, zero invalid assets, with every category nonempty (17/9/5/9/12/6). Maximum successful preflight was 184 instances / 195 parts. The runner now rejects empty/invalid categories explicitly. Some successful diagnostics still report decor quality-target misses: up to 14 omitted formations. Diagnostic success is not aesthetic acceptance.

## Strict tests and allocator finding

The strict suite was run three times as test corrections exposed the next issue:

1. The old slope identity assertion rejected seed 104729 after 46.17 seconds. The source socket retained pre-POI-pad slope 2.03057°, while the resource and final terrain both measured 2.03538°. Position, yaw and habitat matched exactly. Removing this redundant slope equality retains final sampler safety.
2. The rerun reached the old seed-104729 decor witness golden and stopped after 46.206 seconds. The six accepted generation-9 omissions were captured with their real blocker certificates and zero published surface clusters/sockets, then the exact golden was updated.
3. The exact updated repository source passed that first seed and stopped at seed 151091449 after 130.268 seconds: **nine omissions versus its reviewed exception of eight**. Its sampler passes, digest `1f4cedf4`. This quality expectation was not automatically relaxed.

`ResourceAllocationTests` passed the corrected Coal expectations (10 recipe units per player; guarantees 15 solo / 90 full crew) and then failed the synthetic seed-501736686 fixture. Solo Coal fuel-reserve deposit `Resource-G-114a01d8` at `Synthetic-Coal-L2-S06-C3` is absent for six players. Solo: 125 deposits, 45 fuel reserves, ratio 0.697674, fuel 2430/2375. Six players: 180 deposits, 44 fuel reserves, ratio 0.695455, fuel 2376/2375. There is no same-socket replacement.

The party-dependent fuel-selection stop is a concrete allocator issue. The builder's use of maximum-party resources as decor blockers may also explain seeds 20/29, but the missing socket/distance witness must be captured before treating that connection as proven. The [stabilization proposal](terrain-rework-chunk-5-stabilization-plan.md) preserves current rewards, required resources and safety constraints.

## Normal Studio runtime and gameplay

Two initial normal bootstraps reached Ready on seed 104729, generation 9 / asset set 7 / digest `3cd74708`:

| Measurement | First Play | Second Play |
| --- | ---: | ---: |
| Playable | 11.777 s | 12.164 s |
| Ready | 16.786 s | 16.892 s |
| Slowest generation chunk | 0.0440 s | 0.0425 s |

All five levels were ready. The report contained 45 formations, 12 POIs and 125 resources with zero sampler slope/accessibility/raid-route failures. Actual publication produced 180 rock roots / 188 parts, with one overlap rejection and no missing category, invalid asset, surface or envelope failure. These are separate from manifest estimates. The old local Ready baseline was 19.926 seconds initially and 18.163–18.633 seconds on reruns; cache/session differences prevent a controlled speedup claim. Playable still exceeds the 10-second target.

Observed gameplay:

- Normal mouse pickup/hold, walking and delivery of the opening fuel cells activated level 1 through the real intake in both sessions. The first session used normal health; it later ended in an AFK death during First Contact.
- In the second session, native mouse holds mined `Resource-B-44e4a48d` through Large → Medium → Small → depleted. Three Coal Fragments and three Coal Chunks appeared, with current art and colliders.
- A mined Coal Chunk was dragged, carried at normal movement speed back to camp, and released in World state. This is carry/release proof, not sack storage or touch-mining proof.
- Controlled additions through the real generator API advanced level 1 → 5; all readiness entries were already true. Oxygen subsequently recovered to 45 at powered camp. This used controlled fuel and does not prove a complete unassisted expedition.
- Collision-checked QA visits covered all five levels. Level 1–3 phone-emulator and level 4–5 desktop views used unchanged runtime lighting. They were teleports, not a continuous five-region walk.
- On the iPhone 17 Pro landscape emulator (749×361, touch enabled), quality Level01 with all eight dust emitters set to zero rate still rendered all 64 edge segments and the correct exploration-limit warning at the 1024-stud boundary.
- A controlled position 1060 studs from center was corrected to approximately 1020 studs, inside the authoritative 1024-stud limit.
- A controlled character reload restored normal 100 health. The client retained exactly one boundary folder, 64 edge parts plus eight dust anchors, eight emitters, and no upgrade pulse left over.

The second session used a temporary 10,000-health fixture, oxygen refills for region visits, a later hunger refill, and QA camera positioning. No combat-survival or oxygen-balance claim is based on that fixture. Actual raid completion, separate-client rejoin, touch mining and the full expedition remain unverified.

## Focused tests and builds

Passing engine checks: normal-publisher WorldGenerationReport 234; generator reveal 25; reveal boundary 27; level boundary 19; shield terrain 9,264 samples; heightmap parity 8,260; relief 23; registry 76; regional rock appearance 84; material palette 16; ore activation 6; ore reveal rules 40; world-item release 21; world-item info 6; particle burst 9; shield restart 52. The exact-source client ore presentation harness passed five checks.

ImportedRockPublisher initially encountered the Script-context ColorMap capability restriction. Its explicit Plugin-context rerun passed **340 expectations**, six preflights, seven deterministic comparisons, eight overlap rejections, four envelope rejections and cleanup. This is a new Chunk 5 pass, separate from the initial failed invocation.

Game, lobby and scoped Rojo builds pass. StyLua passes on the two changed tests and three tools. The two runtime QA helpers pass scoped Luau LSP. The broader test-file analysis still exits nonzero due to unchanged dependency errors and 11 unchanged MapGenerationTests diagnostics; no diagnostics occur on changed lines. This is not a globally clean typecheck.

## Performance, cleanup and remaining gate

Hardware: Intel Core i5-12400F, RTX 4060, approximately 16 GB RAM. An initial 1202×681 camp sample measured 161.14 average FPS, P95 7.20 ms and P99 8.00 ms over five seconds; quality was not recorded with that sample. Later level-5/high and level-4/low samples both averaged about 41 FPS, but foreground status was not confirmed and the cameras differed. Those early samples are inconclusive.

After the user confirmed the viewport was foreground, fresh normal Play captures at **1842×1041.33** measured the following. Each sample lasted six seconds after one second settling, with normal 100 health, preparation phase, all five reveal levels unlocked through controlled fuel additions, unchanged lighting, and no concurrent seed sweep. Cameras were identical within each high/low pair.

| View / quality | Average FPS | P95 frame | P99 frame |
| --- | ---: | ---: | ---: |
| Camp / Level21 | 153.79 | 7.769 ms | 9.237 ms |
| Camp / Level01 | 165.14 | 7.223 ms | 7.784 ms |
| Outer level 5 / Level21 | 163.77 | 7.296 ms | 8.056 ms |
| Outer level 5 / Level01 | 165.07 | 7.217 ms | 7.749 ms |

Camp camera: `(-68,58,63)` toward `(-24.5,34,0)`. Outer camera: `(524.6599,26.2938,-575.1599)` toward `(572.6599,18.2938,-521.1599)`, with replicated player position confirmed in level 5. Earlier outer-view setup attempts failed phase/replication guards or read a stale position; their measurements are excluded. The successful capture bootstraps reached Ready in 17.034 and 17.303 seconds (playable 12.339 and 12.739 seconds).

These foreground results support background throttling as the explanation for the earlier 41-FPS readings; they do not prove that cause directly. The larger viewport and different game state prevent a controlled comparison to Chunk 0. They are short static desktop samples, not sustained combat, traversal or physical-mobile proof.

An Edit-mode generation profile found composition/reservation work dominant. A disposable pruning prototype matched 18,782 manifest fields but improved one paired build only from 6.964 to 6.755 seconds. It was not promoted to production.

Studio is back in **Edit**. Stop Play discarded runtime health/oxygen/hunger/camera fixtures, mined nodes, test jobs and diagnostic listeners. Device emulation is off; the user's current 1842×1041.33 desktop viewport, Custom camera and both quality settings at Level21 were verified before the final stop. Studio-only scoped review scripts remain available; nothing was published.

Gate 5 still requires the generation stabilization pass, strict suites, performance rechecks after those changes, full gameplay/raid and network lifecycle checks, user acceptance, and physical phone/tablet validation. See [compact evidence](terrain-rework-chunk-5-evidence.json), [first Play results](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk5-evidence/play-one-results.json), and the [approved staged plan](superpowers/plans/2026-09-22-terrain-and-reveal-rework.md).
