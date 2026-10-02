# Onboarding and combat beta pass — September 29, 2026

This pass implements the approved onboarding/combat review. The timings and
encounter counts are initial beta values. Food, terrain, monetization, weapon
damage, and subsequent raid balance are outside this change.

September 29 UI follow-up supersedes the knife preparation lesson below:
Guide Me is now a default-on toggle for coaching, separate from the `?` manual.
Preparation has no knife-crafting lesson. Discovery and opening status use compact
single-line notices, and a personal notice suppresses simultaneous coaching.
Guide-off clears coaching, boundary/cursor tips, and optional shield camera focus;
normal interaction controls and threat/vital status remain available. The setting
is local to the current client session, with no persistent profile change.

Follow-up verification: 12 changed Luau files compile and pass StyLua. All 268
guidance-rule checks also pass through inline execution in the approved Studio,
using repository source rather than installed modules. Offline fixtures pass
11 peripheral controller cases, seven telemetry cases, and 12 recovery-history
cases. Both place builds pass. Full UI rendering and touch interaction remain
pending sync; these tests do not establish the visual result.

## Implemented behavior

| Change | Intended effect |
| --- | --- |
| 60 seconds of Preparation; passive shield fuel drain paused | Give a fresh crew time to prepare without spending its first-fight fuel budget. |
| Permanent Space Knife fallback at 10 seconds remaining | Keep every unarmed player able to participate; collect ready crafted equipment first and never overwrite a full hotbar. |
| Default-on Guide Me toggle; free Preparation | Players can disable coaching and prepare at their own pace. No redundant knife-crafting lesson. |
| First Contact: one SwordAlien, then two for solo; one approach | Teach one enemy before combining threats. Existing party scaling, wave-clear checks, and intermission remain. |
| Actual approach guidance, including nearby/offscreen threats | Help players reach the fight; shrink the marker when its target is already clearly visible. |
| Shared melee readiness/validation geometry; bounded server tolerance | Reduce disagreement between the ready reticle and accepted attacks while retaining server authority, obstruction checks, and cooldowns. |
| Local swing cue; confirmed impact/kill audio fallback | Make attack initiation immediate and distinguish it from damage that actually happened. |
| One opening collapse reserve: refill tank + 30 seconds without drain | Allow recovery from a shield failure. Three nearby cells provide 60 raw fuel for the 50-raw restart. |
| Clear aliens → refuel guidance and blocked intake label | Explain the existing enemy-blocking rule and the next available recovery action. |
| Existing oxygen meter carries the low-air warning | Reduce competing UI while retaining explicit text, audio, and reduced-motion behavior. |
| Bounded post-victory oxygen-upgrade hint | Connect the upgrade to exploring farther rather than adding another required tutorial step. |

Preparation begins only after generator startup. The fallback arrives 50 seconds
into that phase. The existing warning/cinematic/deployment lead follows the full
60 seconds; this is not a promise that the first hostile appears 60 seconds after
joining. Startup remains untimed.

The knife costs three processed Iron. The grinder takes two seconds per accepted
item and crafting materials are shared. Those source values do not establish that
an unfamiliar solo player or six-person crew can finish within 50 seconds.

## Verification record

- Task-only source baseline: `tmp/onboarding-combat-baseline-20260929-172118`.
  The repository already contained substantial uncommitted work.
- Reviewable source delta: `tmp/onboarding-combat-task.diff`; file list:
  `tmp/onboarding-combat-changed.json`. Regenerate using
  `node tmp/review-onboarding-diff.mjs`.
- Focused offline tests cover geometry/cooldowns, sound fallback, preparation
  transitions, permanent fallback/no overwrite/no duplicate grant, reserve
  eligibility, guidance priority, and analytics dispatch/participation.
- Both game and lobby Rojo builds pass. Changed Luau files compile and pass
  targeted StyLua checks. These are source/build checks, not a normal run.
- Inline execution of the repository rules in the approved Studio passed five
  suites: melee geometry, raid guidance, opening phases, adaptive cues, and enemy
  combat/party scaling. Eight additional real Workspace raycast cases passed,
  including walls, target identity, and bounded range. The temporary geometry was
  removed. Installed Studio modules were not used or modified. Result and source
  hashes: `tmp/onboarding-engine-module-tests.report.json`.
- Approved Studio: Game, place 114300851838412. Its latest source has the earlier
  60-second opening pass, but lacks this follow-up's `GuidanceEnabled` toggle and
  compact notice components. Updated UI Play verification awaits the Studio Rojo
  plugin connecting to `localhost:34872`.
- No commits, pushes, or publication were performed.

## Normal-timing play matrix

| Scenario | Required observation |
| --- | --- |
| Fresh solo, touch and desktop | Guide starts ON with the manual closed. Preparation has no knife lesson. First ore hit shows only a compact discovery line with the ore visible. |
| Guidance toggle and manual | OFF immediately removes coaching/pulses/highlights/boundary tips; ON restores current useful help. `?` and closing the manual do not change the toggle. Check after respawn/UI remount. |
| Solo chooses fuel gathering instead | Fallback arrives once and remains after victory. Record the choice rather than inferring confusion from fallback usage. |
| Two players, then six; mixed experience | One player can turn coaching off while others keep it on. Crew progress never waits for individual hits or optional crafting. |
| Facing away or exploring during warning | Silhouette/approach/edge marker point toward the actual front. Nearby visible targets reduce the marker instead of hiding all direction. |
| Melee at range edge, strafing, slope, obstruction, latency | Ready state agrees with confirmed damage; walls and attacks behind the character remain rejected. Swing starts promptly and hit sounds only accompany accepted damage. |
| Deliberate first shield collapse | One reserve announcement, full tank, 30-second drain pause, three reachable cells, CLEAR THE ALIENS while intake is blocked, then REFUEL GENERATOR. |
| Victory while shield remains down | Recovery instructions continue until restart, then the oxygen-upgrade benefit appears. Repeated/later collapses give no new reserve or opening recovery grant. |
| Low oxygen and reduced HUD motion | One warning in the existing meter, readable low/depleted text, audible suit cue, steady warning when reduced motion is enabled. |
| Next scheduled raid | Confirm the unchanged encounter remains understandable and note any difficulty jump after First Contact. |

Use normal timings for this matrix. Accelerated module fixtures or scripted kills
cannot establish onboarding pace, combat feel, audio audibility, or player choice.

## Metrics and interpretation

- Compare join → restored power → First Contact → day 2 separately from first
  engageable opening enemy → first confirmed hit. The latter excludes Preparation.
- Observe actual crafts, own crafted pickups, teammate crafted pickups/gifts,
  world pickups, and fallback grants separately. These events are first occurrences
  per recipe or acquisition-source/item pair within a run, not inventory totals.
- Record each player's opening hits, kills, actual damage, and encounter duration,
  including players with zero hits. Only opening-raid enemies contribute.
- Track shield failures, reserve use, exits, and post-victory progress with fresh
  player recordings. A crew win can conceal a player who never understood combat.
- Roblox event ingestion/dashboard reporting requires a published test environment;
  Studio intentionally does not transmit analytics. Numeric timings/damage are
  event values, not high-cardinality custom-field labels.
- Use early funnel completion and observed hesitation to diagnose the opening.
  Do not claim better D1 retention from a small QA cohort or completion rate alone.

Roblox wire fields use `CustomField01`, `CustomField02`, and `CustomField03`, with
string values. Their stable layouts are:

| Event family | Field 1 | Field 2 | Field 3 | Numeric value |
| --- | --- | --- | --- | --- |
| Opening/onboarding funnels | Input | Party size:new players | Cohort:version:variant | Funnel step |
| `MoonOpeningAction` | Action | Recipe/item | Acquisition source | 1 |
| `MoonOpeningFirstHitSeconds` | Initial/Retry | Input | New/Returning | Seconds from enemy spawn |
| `MoonOpeningCombat` | Outcome | Initial/Retry | Hit/NoHit | Accepted hits |
| `MoonOpeningCombatKills` | Outcome | Initial/Retry | Hit/NoHit | Kills |
| `MoonOpeningCombatDamage` | Outcome | Initial/Retry | Hit/NoHit | Actual health removed |
| `MoonOpeningCombatSeconds` | Outcome | Initial/Retry | Hit/NoHit | Active encounter seconds |
| Opening context | Fallback used | None/Death/Oxygen/Both recovery | Outcome | Event-specific context |
| Guidance | Cue | Reason | Input | Hint tier |

Re-run source checks with:

```powershell
node tmp/run-opening-core-fixture.mjs
node tmp/run-melee-reliability-tests.mjs
node tmp/run-melee-audio-tests.mjs
node tmp/class-integration/run-guidance-tests.mjs
node tmp/class-integration/run-opening-cue-tests.mjs
node tmp/class-integration/run-recovery-guidance-review.mjs
node tmp/onboarding-analytics-tests.mjs
node tmp/run-onboarding-analytics-service-fixture.mjs
node tmp/run-pickup-analytics-fixture.mjs
rojo build default.project.json -o tmp/onboarding-combat-game.rbxlx
rojo build lobby.project.json -o tmp/onboarding-combat-lobby.rbxlx
```

The native engine bundle is reproducible with
`node tmp/build-onboarding-engine-tests.mjs`. Execute the generated
`tmp/onboarding-engine-module-tests.luau` inline in Studio Edit mode; do not install
it into the game or write Studio script source. This does not replace the normal
Play matrix above.
