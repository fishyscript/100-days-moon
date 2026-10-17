# Onboarding overhaul — October 9, 2026

Current implementation: collect one ground pickaxe, fight the first raid while
protected, restore the shield with an alien corpse, start normal Day 1, then
acquire a personal T1 Bracelet through the shared mining/grinding/fabrication loop. The September
record below is historical; its preparation, emergency knife, fuel-cell reserve,
and Day 2 opening are superseded.

## October 10 follow-up: Studio loading/profile readiness

The explicit in-memory ProfileStore mock no longer waits for the live Studio
DataStore access probe. The mock session wrapper also preserves cancellation
parameters. Live profiles retain their readiness wait and persistence path.
The loading presentation and run admission rules are unchanged.

The actual-source regression reproduced nine failing checks before the fix and
passes all 25 afterward; existing profile/class boundary checks pass all 22.
StyLua, Luau compilation and both place builds passed. Targeted vendor analysis
still reports its same 18 baseline diagnostics, with no new diagnostic messages.

Native Game Play confirmed ProfileReady after 0.55 seconds while the API probe
was still NotReady, then authorization and an active run after 16.17 seconds.
The client loading screen closed normally. After removing the temporary observer
and its enable flag, a second normal Play also reached CollectPickaxes with
ProfileReady=true, RunSessionAuthorized=true and no loading screen. No live
profile data was loaded or written by these explicit mock-profile checks.

Reproduce the source regression with
`node tools/bug-reports/run-profile-mock-readiness-tests.mjs`.

## October 10 follow-up: storage bracelet equipment and tray pickup

The first storage bracelet now offers **EQUIP** through the desktop E action
and the touch contextual button, both while hovered and while carried. The
client translates the replicated empty hotbar-slot string into the absent
predecessor expected by the existing upgrade rules. Missing or malformed
snapshots, duplicate equipment and skipped tiers remain rejected; server range,
ownership, revision, purchase-redemption and equipment validation are unchanged.
Mining, crafting and equipment coaching consistently say **storage bracelet**.
Oxygen-capacity upgrades remain a separate item family.

Item-selection rays ignore every descendant of the configured Fabricator,
Material Grinder and Organic Processor models. Direct hover/context actions and
touch aim assist use the same pickup filter. Machine support remains physical;
mining rays, carry obstruction and server release clearance keep their existing
collision checks. Other walls, pickup range and item ownership still restrict
selection. Filters refresh for late machine arrival, replacement and removal.
No artwork collision or query property is changed.

**Source evidence:** the actual-client bracelet regression first reproduced the
empty-slot failure, then passed **23 checks** covering first acquisition,
desktop/touch action presentation, carried-item revisions, duplicates and tier
progression. The actual selection fixture passes **25 assertions** covering all
three machines, direct and touch-assisted pickup, unrelated walls, ownership,
range, replacement/removal and deferred event coalescing. All **25 suite groups**
passed again after resolving the controller's Luau local-register limit. The
selection harness also compiles the complete controller at both -O0 and -O1;
scoped StyLua checks and both Game/Lobby Rojo builds passed. The targeted type
check still reports the existing MoonHUD nil-comparison diagnostic and existing
dependency diagnostics; no new diagnostic points to this fix. Temporary mapped
QA scripts and the Studio enable flag were removed after the native check.

**Native Game evidence:** a solo paid T1 output settled on the fabricator tray
was targeted by the live client even though an unfiltered ray hit
`Workspace.GameMap.CraftArea.Fabricator.Gantry.Runtime_FAB_Gantry_WarmWhiteArmor`.
Before acquisition, slot 2 was empty, capacity was 0, eligibility was true and
the visible prompt was **[E] EQUIP**. The ordinary client context action sent the
real server-validated request. Afterward, slot 2 contained LunarBraceletT1,
capacity was 5, personal acquisition was true and the physical output was
consumed. The updated controller loaded successfully in this run.

The setup advanced the raid/refueling sequence and seeded three Coal, so this
proves tray selection and paid equipment acquisition, not mining, combat pacing
or human input usability. Touch, teammate delivery and the broader tray matrix
remain pending. Historical October 9 and earlier October 10 native observations
below belong to their respective revisions.

Current regression Play checks:

- Start with empty slot 2, craft T1, leave its presentation and point through
  fabricator artwork at the tray item. Confirm hover and **[E] EQUIP**, then
  successful acquisition, five storage slots and the full recipe catalog.
- On touch, test **EQUIP** on both a hovered T1 and a carried T1. Verify carrying
  alone does not unlock recipes, and a second T1 cannot replace the first.
- Drop thin knife, bracelet, rifle and battery outputs on tray center/edges;
  select and re-grab after settling. Repeat beside both processors.
- Have a teammate equip a shared paid bracelet after its crafter drops it.
  Confirm other walls still block selection and machine support still stops
  carried/released objects physically.

## October 10 follow-up: camera, intake, hotbar and raid timing

The construction introduction now owns the camera before refueling starts.
After the raid's success hold and camera release, the server publishes a
**0.35-second** lead, **0.65-second** approach, **2.4-second** generator build and
**0.5-second** return. Health and survival drain remain protected through the
return. Only afterward are 20/45 oxygen and the **0.65-second** status reveal
seeded; oxygen drains after that reveal. Late arrivals seek the published shot,
reduced motion uses a static view without changing the server deadline, and
camera replacement, character loss and run termination release the camera lease.
The generator hologram and fallback UI require build readiness and both server
cinematic and local construction-camera flags to be clear.

Fuel intake now follows the current generator's oriented bounds with a
**2-stud margin on every face**. Valid fuel can approach from any side without
crossing the solid body. A protected opening corpse with Revision 0 is ignored
until a successful crew pickup, so a nearby raid death cannot silently complete
the lesson. First pickup resolves the actual rigid carry pose before caching
release motion, including corpses resting partly in terrain. The existing
DragState acknowledgement now includes that accepted server position. The client
preserves the correction in camera space, so its first updates do not request
the old embedded pose while physical replication catches up. A bounded Terrain
footprint check complements part-overlap and swept-volume clearance; ordinary
wall blocking and valid free-air throws remain covered.

Hotbar slots render 3D previews from existing craft art or the starting pickaxe
Tool, while retaining storage/charge details. Empty-slot labels are hidden in
viewport mode. Preview, count and capacity meter have separate vertical regions
at compact, touch and desktop slot sizes. Changing the
equipped item shows its name above the bar for **1.35 seconds**, then fades it
over **0.4 seconds**. HUD remounts dispose old preview models/connections and
caption callbacks. Later day advances publish their complete announcement
deadline before the new day; recurring raid warnings wait until that deadline
plus **0.35 seconds**, and until any active cinematic ends. Delayed ordinary day
announcements shorten every animation stage to the remaining window and skip
already-expired presentations. First Contact and initial Day 1 retain their
separate opening schedules.

**Source evidence:** construction rules pass 38 cases; the opening server-runtime
fixture passes 44 assertions covering protection, camera release before oxygen
seeding, cancellation and the reveal/drain boundary. Existing camera-visibility
regressions pass 31 cases. The actual-source day/HUD regression passes 17 cases,
including delayed release; the saved baseline fails that late-release case.
Accepted-pose/input/packet coverage passes **46 actual-source assertions**,
Terrain clearance passes **14**, first-grab ownership/clearance passes **15**,
intake geometry/configuration passes **104**, and fuel rejection, predicates,
release, opening delivery and transactions pass **102** combined assertions.
These are source/fixture results, separate from the native observations below.
See `tmp/onboarding-followup-20261010/verify-final.txt`.

Final verification passed all **23 suite groups**, formatting and Luau compilation
for the **18 changed production/test modules**, and both Game and Lobby Rojo
builds. Temporary mapped Play probes were removed and their enabling attribute
cleared before the builds. The reproducible probes remain outside Rojo in tools.

The final `typecheck-final.txt` reports no introduced production diagnostic in
the modified modules. The four TypeErrors within the follow-up production scope
(CameraModeController, InteractionController and ShieldGenerator) point to
unchanged baseline lines and match the October 9 log. Existing unused declarations and dependency diagnostics
remain; this is not a claim that the whole project is type-clean. The final
analysis exited 1 on those existing errors. The earlier checkpoint included
three temporary probe diagnostics; those scripts are absent from the final
source tree and builds.

**Native Game evidence:** the solo observer in
`tmp/onboarding-followup-20261010/native-construction.json` recorded 127 samples,
including 38 with the construction camera active. Generator UI was hidden in
all 38. The camera approached, held on construction and returned. The first
RestoreGenerator sample had the local camera flag false, server cinematic false,
20 oxygen and generator UI visible. This proves the observed camera/UI/oxygen
ordering, not manual desktop or touch usability.

The actual-client first-grab probe in
`tmp/onboarding-followup-20261010/native-first-grab.json` picked up a Revision-0
corpse, carried it through the live interaction controller and consumed it on
attempt one. The generator reached level 1 and NormalRun. A separate untouched
corpse already inside the enlarged intake remained protected until pickup; once
picked up it could be consumed before the drag acknowledgement. These were
scripted client input/camera probes, not item teleportation or human touch tests.

The accepted-pose center-aim client probe in
`tmp/onboarding-followup-20261010/native-center-ack-success.json` consumed a
Revision-0 corpse on its first attempt and reached level 1/NormalRun. Its
`native-center-ack-success-trace.json` records **70 live updates**, all matching
the requested position with no blocker or bypass. The low-aim probe in
`native-low-ack-success.json` also succeeded on its first attempt; its companion
trace records 55 matching updates. Both used the actual interaction controller
and server drag path. These runs preceded the final stricter Terrain check.

A fresh run with the stricter Terrain clearance also passed: in
`native-final-first-grab.json`, a Revision-0 corpse was acquired and delivered
on attempt one while the route initially kept the pickup-height aim. The shield
activated and the shared opening reached NormalRun. Its companion trace records
70 real server updates, including obstruction-clamped segments before reaching
the intake. No item teleport, preparatory lift or release/regrab was used. The
subsequent client center-range cap only affects targets beyond the existing
18-stud server limit; its 46-case regression preserves these near-range grabs.
These checks do not establish human desktop/touch carrying usability.

The native day observer in
`tmp/onboarding-followup-20261010/native-day.json` recorded the Day 3 announcement
hidden at server time **1791637295.802186**, while the raid remained Idle. The
next recorded raid cinematic began at **1791637296.300231**, with the announcement
still hidden: approximately **0.50 seconds after its observed completion**.
The same probe recorded Day 2 appearing and completing without starting a raid.
These samples establish normal solo ordering; the late-announcement/remount edge
is covered by the actual-source regression, not this native run.

The 93-sample caption observer in
`tmp/onboarding-followup-20261010/native-hotbar.json` recorded PICKAXE appearing
when slot 1 was re-equipped, staying opaque through the configured hold, then
progressively fading and becoming hidden. The first visible sample was
**1791637292.244683**, fading was observed by **1791637293.659558**, and the first
hidden sample was **1791637294.040665**. These sampled boundaries agree with the
1.35-second hold and 0.4-second fade within observer/frame timing; they do not
establish 3D-preview legibility or human touch usability.

The native capture `onboarding-hotbar-20261010` was visually checked and showed
the Pickaxe 3D preview. The actual-engine layout probe in
`tmp/onboarding-followup-20261010/native-hotbar-layout.json` verified **48x58**,
**56x64** and **88x96** slot sizes: the preview ended above the count text, and
count text ended above the capacity meter in all three. This is native geometry
and the observed Pickaxe artwork, not a human mobile Play test or acceptance of
every item model.

**Still pending for this follow-up:** human desktop/touch acceptance; two/six-player camera timing and simultaneous deliveries;
late arrival/remount, reduced motion, camera replacement and occupied
construction-footprint runtime checks. The October 9 observations below belong
to the earlier, camera-free revision and remain separate evidence.

## October 9 pacing and staged construction checkpoint

The October 9 follow-up changes First Contact enemies to **45 health** and
validates their deployment within **28-40 studs** of camp (34-stud preferred
center). Wave composition and party scaling remain. Initial shield startup now
requires **20 raw fuel**, so one opening corpse is enough. Later depleted-shield
restarts retain their separate **50-raw** requirement.

The generator and the whole CraftArea start invisible. After raid clearance,
the existing success hold and cinematic release, the generator constructs from
bottom to top over **2.4 seconds**. This remains protected First Contact time.
Only afterward does the server seed **20/45 oxygen**, enter refueling, and start
the **0.65-second** status reveal; the 1 O2/sec budget starts after that reveal.
Shield activation starts normal Day 1 and a separate **2.4-second** construction
of the fabricator, Material Grinder, Organic Processor and CraftArea adjuncts.

CampConstructionSystem preserves original collision/query/touch flags and
restores them at the authoritative build deadline. Crafting sessions, craft
transactions and both processor intakes remain gated until machines are ready.
Players inside newly restored colliders move to an existing validated clear
opening spawn pose. CampConstructionController uses temporary anchored visual
clones; it never moves real machine geometry or intake/support contracts. It
hides local effects/world UI until completion, catches up from server timestamps,
and supports reduced motion without accelerating authoritative readiness.

**Evidence at this checkpoint:** all 18 automated suite groups passed. The new
construction rules separately pass 28 cases. Both Game and Lobby Rojo builds pass;
all 71 cumulatively scoped Luau files compile and pass StyLua. Targeted type analysis
reports existing diagnostics in unchanged code and dependencies; the new construction
and opening-raid rules have no scoped type errors. The final log is
`tmp/onboarding-overhaul-20261009/latest-typecheck.txt`. Earlier build/source counts
below describe their recorded revisions.

In the first fresh solo Game run, the diagnostic observer saw **63 generator
parts and 121 CraftArea parts hidden**, then each construction finishing over
2.4 seconds. Generator construction preceded the 20 O2 seed. Machine clones
were cleaned up after their build. A corpse moved using the live server drag API
was accepted and powered the generator with about **18.95 O2 remaining**. This
proves that server transaction path and the staged visibility/timing; it does not
prove ordinary client carrying. Saved evidence includes
`tmp/onboarding-overhaul-20261009/construction-fuel-drag.json`.

The subsequent actual-client carry probe **passed** after its scripted route was
corrected to go around the solid generator. An earlier probe tried to drag the
corpse through the generator body, so the authoritative collision check correctly
blocked that invalid route; its pinned pose was not evidence of a remaining intake
failure. The passing probe called the actual interaction controller's
`_requestBeginDrag` touch path, followed by normal WorldItemUpdate/end packets.
It moved the camera/character programmatically and never teleported the item.
A synthetic non-colliding, query-only obstacle in front of the intake did not
prevent delivery. The corpse was consumed, the generator reached level 1, and
the opening reached NormalRun. Oxygen was 20 at the initial observation and
19.217 afterward; regeneration may already have begun, so this is not an exact
delivery-time measurement.

After construction, the observer counted **63 generator and 121 CraftArea parts
visible**, **zero temporary construction clones**, and both authoritative readiness
attributes true. Saved evidence:
`tmp/onboarding-overhaul-20261009/client-carry-valid-result.json`,
`client-carry-valid-trace.json`, and `client-carry-construction-complete.json`
in the same directory. These checks exercise client interaction code and real
network/server validation; they do not establish human desktop or touch usability.

The Studio fixture temporarily set the mock profile store's `rawStore.is_ready`
to true because the vendor Studio SetAsync readiness check hung. The override was
removed afterward, and the original profile-service bytes were verified by SHA-256.
All mapped QA scripts and the enabling attribute were also removed. This run is not evidence for
normal live profile loading. Human desktop/touch dragging, mobile presentation,
multiplayer delivery races, construction while players occupy a footprint, late
join/streaming and reduced-motion runtime checks remain pending.

Earlier R3 evidence below used the superseded **50-raw startup / three-corpse**
settings. It remains evidence for that revision's transactions and clocks; the
current one-corpse client delivery is supported by the separate probe above.

## Ownership and data flow

- `RunOpeningSystem`, `RunOpeningRules`, and `RunState` own shared phases,
  immutable readiness deadline, damage eligibility, recoveries, and starter/corpse
  supply. `Oxygen` uses the server reveal deadline; `DayCycle` starts at startup.
- `BraceletOnboardingSystem` and its pure rules own original-crew demand, personal
  acquisition, Coal reserve, purchase receipts and physical replacement identities.
  `RunSessionSystem` supplies roster/lifecycle events without a dependency cycle.
  Existing crafting, loadout and upgrade systems still commit their transactions.
- Resource allocation reserves nearby lesson deposits independently of progression
  supply. `OreSpawner` retains source identity/yield across stages. Mining registers
  required drops with `OpeningCoalSystem`; the grinder marks successful consumption
  before destroying a drop. Recovery never replenishes refined/spent material.
- `AdaptiveGuidance` and `OpeningCueArbiter` choose local cues from replicated
  authoritative state. HUD controllers own the vitals/Day 1/counter presentation.
  `CraftingUIController` and the server use the same personal gate/reserve rules.
- `CampConstructionSystem` gates physical machine readiness; its pure rules and
  `CampConstructionController` share the server build clock. Visual clones stay
  separate from the authoritative intake, collision and transaction paths.
- Fabricator support follows the authored build plate. `WorldItemPlacementRules`
  validates drag/release volume and preserves clear poses; output hover presentation
  remains independent of physical support and normal world re-pickup.

## Repeatable source verification

October 9 delivery results: **18/18 suite groups passed**, **58 changed source
Luau files compiled and passed StyLua**, both Game and Lobby builds passed, and
the whitespace audit passed. Independent server/client reviews were completed
and their actionable findings repaired. Whole-project type analysis remains
unclean because of existing diagnostics described below. The synced solo native
Play evidence below is additional to these source checks; it does not complete the
multiplayer, touch, or human-input matrix.

Run `node tools/onboarding/verify.mjs`. It executes actual Luau source with explicit
engine doubles for starter transactions, volume placement, item protection/recovery,
opening transitions/deadlines/raid failures, survival clocks/damage/recovery, Day 1,
presentation decisions, T1 transactions/receipts/reserves, mining yield/manifest
contracts, crafting output lifecycle/stock, grinder conservation and fuel intake.
Results are saved to `tmp/onboarding-overhaul-20261009/verification.json`.

Run `node tools/expedition-integration/run-rules-tests.mjs ResourceAllocationTests`
for the deterministic allocation sweep: 100 solo/full-crew seed pairs, nested
1–6-player footprints, demand budgets, standing/slope/spacing/radius constraints,
and at least 3 extra processed Coal per original crew member near camp. These
fixtures use synthetic formation sockets; they do not prove native terrain paths.

Both Rojo place builds, changed-source Luau compilation and targeted StyLua checks
are required. Roblox-aware LSP analysis is also run; the whole dependency graph
still reports pre-existing errors in map/decor/profile modules and some existing
server boundaries. Keep these diagnostics separate from introduced-code checks.

The pre-task source/docs/tools copies are preserved in
`tmp/onboarding-overhaul-20261009/baseline`. The review delta is
`tmp/onboarding-overhaul-20261009/scoped.patch`; `scope.json` lists changed files
relative to that baseline, separately from older uncommitted work. No commit,
push, script-source Studio write, or publication is part of this delivery.

## Synced solo native Play evidence - October 9

The user synced the authored **Game place 114300851838412** to this checkout with
Rojo. Run R3 used one original player and world seed **104729**. Ordinary repo-owned
server/client diagnostic scripts observed the running systems; isolated MCP or
Command Bar `require()` state was excluded after it disagreed with the live server.
The test used scripted damage through `EnemySystem.Damage`, scripted placement into
real fuel/grinder intake volumes, and normal client mining/crafting request paths.
It establishes native API, physics-scan and client-state behavior, not human combat,
manual dragging, touch usability, or onboarding pace.

Raw evidence is in `tmp/onboarding-overhaul-20261009/r3-*.json`; decoded timings and
limitations are in `tmp/onboarding-overhaul-20261009/native-timing-summary.json`.
Client observations sample at 0.1 seconds and floor oxygen for compact logging.
The server retains a rolling 512-event buffer, so its original oxygen-seed event
was no longer present in the final snapshot.

| Native observation | Evidence and boundary |
| --- | --- |
| Initial equipment and protection | Level 0/inactive shield, storage capacity 0, empty equipment slots and hidden vitals/day were observed. Actual physical pickaxe acquisition succeeded. A second claim failed and retained its item. Protected oxygen-damage API call left health at 100. |
| Opening raid and corpse fuel | Actual first-contact enemies were defeated through the server damage API. Three distinct registered corpses were consumed by the real intake scan, each worth 20 raw fuel. Credit advanced 40%, 80%, then level 1/active shield. This was scripted combat and item placement. |
| Oxygen reveal and drain | Client first observed 20 O2 at 1791587688.255; the server reveal deadline was 1791587688.885929. This leaves 0.631s after client receipt, consistent with the configured 0.65s grace plus replication delay. Thirteen retained authoritative updates matched `max(0,20-(now-deadline))` within 0.0026 O2; measured slope was 0.9996 O2/sec. True zero occurred 20.072s after the deadline, on the next oxygen update. Client's floored zero must not be interpreted as exact depletion. |
| Day clock follows startup | Explicit Day 1 start followed the observed shield-active event by 0.005s. First replicated 119/120 countdown value arrived 1.876s after start, consistent with one-second polling and ceiling. Day 2 arrived 120.211s after start. No new raid-state transition appeared during 176.530s after startup; final state was Idle. |
| Counter waits for completed announcement | Local Day 1 completion was 1791587717.494052. Counter first appeared in the sampled log at +1.067s and completed at +1.408s: about 0.408s after its one-second eligibility delay. Day 1 and counter completion revisions each advanced once. |
| Personal bracelet transaction and recovery | Native lesson drops processed for 2+1 Coal. Client crafting view exposed only T1 before personal acquisition. Accepted paid output spent 3 Coal/one stock and created one outstanding receipt. Destroying that paid output restored the same receipt under a new output identity without changing Coal, stock, or outstanding count. Personal equip subsequently filled slot 2, set acquisition true, and raised capacity to 5. |
| Deferred class kit | Stored count stayed 0 before bracelet acquisition, then became 1 after 1.237s. This is consistent with the pending class-food grant in `ClassSystem`; the saved artifacts do not include the stored item's identity. |

The Day 1 panel briefly became visible for roughly 74ms, hid, then resumed 3.663s
later and completed once. Existing controller code cancels and defers for Foundation
completion/primary notices. Those blocker attributes were not logged in R3, so that
cause is an inference. The completion-based counter gate behaved correctly; the
brief initial presentation remains a visual follow-up, not a claim of seamless UI.

Console limitations remain: emergency/first-contact owned audio assets are missing,
`GeneratorVisualAnchor` is absent so generator ambience is disabled, playable terrain
took 38.20s against the 10s target, and full readiness took 73.14s against 22s. The
console also reports optional decor/camp-cache placement shortfalls and a separate
plugin GitHub permission denial. This is not a clean-audio or performance pass.

### Opening raid boundary and approach regression

A subsequent user Play report exposed two gaps that scripted enemy kills in R3
could not detect. `ShouldConfineToStartupCamp` still kept the 48-stud startup
boundary during First Contact and refueling. Separately, forced raid enemies aimed
at the inactive generator center: native ground projection hit `GeneratorCollision`
at Y=43.518 and `ComputeAsync` returned `NoPath`. The same enemy's path to the
existing 10-stud ground approach ring returned `Success` with 29 waypoints.

The shared phase rule now removes both server confinement and its client display
when First Contact starts, keeping normal exploration limits. Forced raid enemies
reuse the ground approach ring while the shield is inactive; nearby player targeting
and active-shield behavior are preserved. The collection boundary copy now asks
players to collect a pickaxe instead of bringing back emergency fuel.

Fresh solo Game-place Play confirmed the following with seed 104729:

- The barrier disappeared before the raid cinematic and remained absent in refueling.
  The client reported `Startup=false`, radius 128, and no startup warning.
- The first alien approached without injected movement: distance to the stationary
  player fell from 86.47 to 4.47 studs in 8.03 seconds, then entered melee windup and
  recovery states. Health stayed at 100 throughout combat.
- A bounded native Humanoid movement probe walked the player to a 77.21-stud radius
  and the server retained that position beyond the former 48-stud boundary.
- Both second-wave aliens reached camp and acquired the player when the player was
  returned there after the boundary probe. Both entered melee attack states.

Wave advancement still used scripted damage, and the player movement probe used
`Humanoid:Move`; these checks prove natural alien approach and physical traversal,
not human combat controls or mobile usability. Before/after evidence is saved as
`raid-boundary-*.json` in the evidence directory. The temporary mapped helper was
removed and Game Studio returned to Edit. Source checks passed: 66 opening-rule
cases, 236 enemy-combat cases, all 18 onboarding suite groups, targeted Luau
compilation/StyLua, and both Game/Lobby Rojo builds. Existing missing audio/ambience
and plugin warnings remain.

### Fabricator native regression and repair

R4 identified a remaining obstruction: the drag center ray hit the queryable but
non-colliding `Gantry.Runtime_FAB_Gantry_WarmWhiteArmor`. All eight initial fixtures
were pulled off the tray before physics resumed. A paired native ray using
`RespectCanCollide=true` found no physical obstacle along that same path.
`WorldItemSystem` now uses that physical-collision filter for its drag ray, matching
the existing volume/drop checks. The gantry's authored query properties are unchanged.
The executable regression failed before this fix and passed afterward, including
solid-wall blocking and maximum drag distance.

R5 passed **20/20 native fixture cases**: Space Knife, T1 Bracelet, Energy Rifle,
and Battery at the center and all four tray edges. Each actual asset remained within
the support footprint, settled on it, and accepted another real `TryBeginDrag`.
These were stationary releases through the live drag/release code using synthetic
world pickups, not paid crafts or manual pointer input. R3 separately exercised a
real paid bracelet after leaving the crafting presentation. Another player's pickup,
free-air throws, and touch dragging remain pending. Raw results: `r4-tray.json`,
`tray-obstruction-diagnosis.json`, `r5-tray.json`, and `r5-allEdges.json` in the evidence
directory. The extra solo checks also observed all 12 cards after bracelet acquisition
and rejection of a repeated equipment request.

After the repair, **18/18 automated suite groups**, targeted compilation/StyLua,
and both place builds passed again. Temporary mapped QA scripts and the enabling
attribute were removed; Game was returned to Edit mode and the synced ray fix was
confirmed. No publication, push, or commit occurred.

## Remaining Game-place Play matrix

Two-player/six-player runs, touch and human input feel remain pending. So do native
simultaneous claims/crafts, teammate equipment and shared-material races, departure/
rejoin/late arrivals, technical raid fallback, reset/void recovery, refueling death
across teammate startup, sprint/hunger protection, HUD remount/reduced-motion/
viewport changes, and unassisted resource navigation. The matrix below is the full
acceptance checklist; the limited solo observations above do not mark whole rows
complete. Use the synced authored Game place, not Lobby or a generated Rojo build.

| Scenario | Required observation |
| --- | --- |
| Solo, two players, six players; desktop and touch | Spawn beside inactive generator. Empty equipment/storage; hidden vitals/day. Acquire one physical pickaxe each; duplicate/simultaneous claims fail without consuming another player's tool. |
| Idle teammate, disconnect, delayed original arrival | Raid begins when present players finish or the original 30 seconds expires. Deadline never extends. Unclaimed pickaxes remain obtainable and recover when lost. |
| First Contact at generator level 0 | Generator/CraftArea artwork and effects hidden; startup barrier removed. Opening aliens have 45 health and deploy 28-40 studs from camp. Same party-scaled encounter and UFO controls. Players remain targets but cannot lose health, oxygen or hunger. Early fuel stays intact. |
| Reset/void/replacement before victory | Safe return, permanent acquired pickaxe reconstructed, pending class food retained, later one-time recovery unspent. |
| Corpse carried before victory; lost/underground corpse | No expiration, storage or unrelated processing; no duplication under carrier; same unconsumed identity recovers when inaccessible. |
| One/two technical raid aborts | One retry; after the second, enough reachable fallback corpse fuel and no genuine-victory credit. |
| Generator construction, status reveal and refueling | Generator builds bottom-to-top over 2.4s while protection remains. Full health/hunger and 20/45 oxygen then appear over 0.65s. Exactly 1 O2/sec follows server deadline, including sprint. A normally carried/dropped corpse starts the shield; low air keeps actionable corpse/intake guidance. |
| Powered machine construction | Whole CraftArea builds over 2.4s after power-up; no floating UI/effects beforehand. Intake scans, craft requests and prompts reject until ready. Clones never collide/query; authored geometry returns unchanged. Test a player inside each footprint and verify safe relocation without duplication or trapping. |
| Refueling death overlapping teammate startup | One full-health/20-O2 recovery completes even if phase changes while respawning. Global suffocation is 5 HP/sec. |
| Day 1 | Normal clock begins at activation. Existing day animation runs once; counter remains hidden until actual completion +1 second, then 0.4s reveal. No immediate recurring extra raid. |
| HUD remount, viewport change, cinematic interruption, reduced motion | No old callbacks replay completed introductions, no double counter reveal, safe target positions and stable reduced-motion state. |
| Personal bracelet lesson | Nearest reachable sufficient Coal, each remaining drop, Material Grinder and offscreen arrow. Teammate mining/processing retargets help without falsifying personal evidence. |
| One player finishes early | Before own equip, only T1 card/request works. After own equip, full locked/unlocked catalog appears after hologram tween. Other players stay in their own lesson. |
| Shared materials and paid outputs | Ordinary crafts cannot spend reserved Coal; quantities/messages agree. Teammate may craft/equip. Dropped/lost outputs restore without charge; stale physical copies cannot redeem. Final departure releases demand while preserving needed paid outputs. |
| Guide Me disabled | Coaching/highlights disappear; all gameplay/equipment/recipe restrictions remain. |
| Thin knife, bracelet, rifle, battery on tray center/edges | Support matches visible plate. Drop/throw, close crafting presentation, settle, and re-grab normally from either player. Check sloped terrain and obstructions too. |

Use normal timings and genuine interactions for pace, physics, readability,
mobile usability and combat feel. Offline fixtures do not establish those results.

---

# Historical onboarding and combat beta pass — September 29, 2026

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


Related system notes: [RunOpeningSystem](systems/RunOpeningSystem.md), [CampPresentationSystem](systems/CampPresentationSystem.md), [CampConstructionSystem](systems/CampConstructionSystem.md), [EnemySystem](systems/EnemySystem.md), [MeleeSystem](systems/MeleeSystem.md), [RaidDirector](systems/RaidDirector.md), [FirstContactPreludeSystem](systems/FirstContactPreludeSystem.md), [PlayerLifeSystem](systems/PlayerLifeSystem.md), [TutorialProgressSystem](systems/TutorialProgressSystem.md), [OnboardingAnalyticsSystem](systems/OnboardingAnalyticsSystem.md).
