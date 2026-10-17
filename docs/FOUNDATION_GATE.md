# Product-Foundation Gate

This document describes the release-foundation implementation shared by the
lobby and game places. It supplements `DESIGN.md`; it does not change the core
survival loop.

## Ownership and trust boundaries

- `ServerScriptService.ServerShared.Data.PlayerDataService` is the only owner of
  ProfileStore sessions and persisted profile mutation.
- `TutorialProgressSystem.CompleteFirstContact` and its durable offline receipt
  path are the only V3 completion entry points. Validated fuel, mining, refining,
  crafting, equipment, and combat activity is observational context: it can
  adapt guidance but cannot order the shared opening, complete the lifetime
  milestone, or authorize its reward.
- Sync is the only active tutorial command. Skip, Replay, EndReplay, and other
  previously published numeric values remain permanently reserved so rolling
  clients cannot reinterpret them. Replay requests are accepted as no-ops and
  any older queued replay flag is cleared. The Field Manual is local React UI.
- `RunSessionRouting` owns MemoryStore route records. Reserved-server access
  codes never enter teleport data or client packets.
- `RunOpeningSystem` owns the shared phase sequence and timing.
  `TutorialProgressSystem` owns only personal observation, lifetime completion,
  and reward persistence.
- `RunSettlementSystem` owns game-server receipts, durable confirmation,
  terminal recap state, ready state, and the handoff to `RunReturnSystem`.
  Lobby `RejoinSystem` owns pending-recap presentation and acknowledgement.
- Foundation ByteNet packets expose display snapshots and allowlisted commands.
  Clients cannot award currency, complete gameplay objectives, settle runs,
  select arbitrary tutorial actions, or select a teleport destination.

Both Rojo projects map `src/server-shared` to
`ServerScriptService.ServerShared`. ProfileStore is pinned at commit
`45c9847cbcf1fc260369c50eb335aba7c35aecdd` and is never replicated.

## Runtime flow

1. `PlayerDataSystem` loads and reconciles a profile before lobby queueing or
   game participation. Studio uses ProfileStore's isolated mock store.
2. `FoundationUIController` mounts one persistent React root in `PlayerGui`.
   It consumes only authoritative snapshots and display-safe attributes.
3. After the loading screen exits, every expedition follows the shared V3 phase
   sequence: Blackout, Restore Generator, Preparation, First Contact, then
   Normal Run. Personal history affects only adaptive guidance, never the
   shared timers or gameplay requirements.
4. Lobby reservation creates a `runId`, stores the reserved access code in
   MemoryStore, marks the route as protocol 3, and teleports identifier-only
   data. The destination binds the route to its first active `JobId`.
5. Leaving or disconnecting from an active V3 expedition freezes that player's
   earned values immediately, expires the route, and queues one idempotent
   departure settlement keyed by `runId`. V3 never creates a grace snapshot or
   accepts an active-run rejoin claim.
6. The next lobby profile session presents the durable pending departure recap.
   Queueing remains blocked until an exact-revision acknowledgement clears the
   recap and `SaveAndConfirm` proves that acknowledgement persisted.
7. A terminal win or loss still creates one receipt per remaining participant.
   Connected profiles are saved and verified; disconnected receipts are durably
   queued. The in-run recap remains syncing until every receipt is durable.
8. A 12-second party countdown starts only after confirmation. The party can
   return early only when every connected participant is ready.

Full server-crash world reconstruction is intentionally out of scope. Personal
rejoin snapshots exist only for protocol-2 routes during the rolling-deploy
drain; they are not created or shown for protocol 3.

## React surfaces

The shared React implementation lives in `src/shared/UI/Foundation` and keeps
the authored `GameHUD` untouched. It provides:

- Mission Control with StarDust, visible stats, Reduced HUD Motion, and no
  Replay Training action. Ordered tutorial rows, completion sweeps, recipe
  locks, and raid-training cards are retired from the V3 player surface.
- One shared opening strip communicates only the current crew objective:
  `RESTORE POWER`, the fixed `FIRST CONTACT IN N` countdown, or
  `DEFEND THE SHIELD`. It never displays a personal checklist.
- Personal `AdaptiveGuidance` observes validated actions and resolves at most
  one instruction plus one target presentation. First-time restore guidance
  escalates at 4/8/12 seconds; returning players receive spatial guidance after
  a 20-second stall or immediately after `GUIDE ME`. Interruptions, death,
  spectating, crafting, and recap ownership suppress it.
- A target may use a local highlight or one edge chevron, never both. The
  guidance may pulse the contextual Interact action, but never teaches, selects,
  or moves the camera, joystick, or character controls.
- The persistent `?` control opens the React-owned Field Manual. Its concise,
  non-spatial reference for fuel, equipment, rescues, vitals, and combat is not
  a reward requirement and never reveals an astronaut location.
- V3 routes never expose the active-expedition Rejoin card. That component and
  its command values remain reachable only for protocol-2 routes while older
  servers drain.
- A departed player receives a full-screen, high-contrast
  `EXPEDITION ENDED` lobby recap. It owns input and blocks party queueing until
  `CONFIRM & CONTINUE` is durably acknowledged. Connected players still receive
  the terminal in-run recap with sync/retry state, totals, ready count, and party
  countdown.

Reduced Motion can be changed during an animation; active tween channels are
cancelled and final visual states are applied immediately. World guidance is
throttled and performs no unbounded per-frame work.

## Shared opening and V3 adaptive-guidance contract

- Every run starts with a one-second Blackout. If the generator is not already
  active, Restore Generator waits without a deadline for the shared level-0
  startup. Four 20-raw `EmergencyFuelCell` items provide exactly three required
  cells plus one spare; lost, still-required capacity is replenished and unused
  cells are removed when power returns.
- At 50 raw fuel the generator becomes active level 1 at 50%; level 1 returns to
  its normal 100-raw upgrade requirement. Oxygen and hunger remain protected
  through Blackout, Restore Generator, and Preparation. Day 1 and operational
  Status appear as Preparation begins.
- Preparation is always 20 seconds and never waits for mining, crafting, or
  equipment. At ten seconds remaining, each living player without a weapon
  receives a temporary Space Knife; the fallback is checked again at First
  Contact and after the one allowed opening recovery.
- First Contact uses the existing warning-plus-drop hostile floor. A clear
  records the lifetime milestone, grants the one-time 50 StarDust reward to an
  eligible profile, and advances to Day 2/Normal Run after the success hold. One
  aborted opening raid retries; a second abort advances without completion or
  reward so the shared run cannot deadlock.
- The temporary primitive rover, relay, coolant, rack, and blast-door set has
  been removed. `CampPresentationSystem` remains a dormant optional hook for a
  future authored set. Existing generator power-reactive visuals and the
  one-time `StartupPowerRestored` camera marker remain independent.
- `FirstContactPreludeSystem` publishes three timestamped, revisioned events.
  Clients reject events more than two seconds old, play owned spatial audio,
  reuse helmet interference, and render a primitive silhouette in a direction
  independent of the raid front. Token-owned camera looks cancel on input,
  crafting, death, spectating, Reduced Motion, or another camera owner.
- `OnboardingAnalyticsSystem` emits separate server-owned V3 funnels for the
  shared opening and personal lifetime milestones. Context/cue events use fixed
  allowlists and cooldowns; client events can describe presentation only and
  cannot complete a milestone or grant currency.
- V1/V2 completion and skip records migrate into the V3 lifetime First Contact
  marker and reward state. The compatibility checklist mask remains persisted
  for rolling servers, but no V3 surface or gameplay gate consumes it as an
  ordered mission.

## Experience-owned assets

| Asset | Roblox asset ID |
| --- | --- |
| Foundation panel frame | `rbxassetid://127838710838648` |
| Foundation icon atlas | `rbxassetid://130665489803834` |
| Mission Control emblem | `rbxassetid://128799173891238` |
| Telemetry noise | `rbxassetid://139254004703258` |
| Objective received | Retired with the V3 checklist |
| Step complete | Retired with the V3 checklist |
| Tutorial complete | Retired with the V3 checklist |
| Run data sealed | Pending owned replacement |
| Motion ping | Pending owned upload |
| Radio interference | Pending owned upload |
| Alien screech | Pending owned upload |

The final PNG sources are under `assets/ui/foundation`, and all four visual IDs
are configured. V3 intentionally leaves `Run data sealed` and all three First
Contact audio IDs empty until original, experience-owned uploads are supplied.
No generic replacement audio is substituted. The retired checklist cues and
three dormant camp-audio slots are not V3 release requirements.

Audio remains an external rollout gate. Before signoff, either product must
explicitly approve silent V3 presentation or the owned uploads must be permitted
in both places and verified for published-client preload and playback. A local
Rojo build or Studio server smoke cannot prove asset moderation or experience
permissions.

## Verification checklist

Repository verification:

- Run StyLua over every changed Luau file except the pinned vendor source.
- Build `default.project.json` and `lobby.project.json` with Rojo.
- Run `FoundationDataTests`, `TutorialFoundationTests`,
  `RunOpeningRulesTests`, `RunOpeningPresentationRulesTests`,
  `OpeningCueArbiterTests`, `FoundationRunRulesTests`,
  `RunSessionRoutingTests`, and `RunSettlementRulesTests` in a synced game-place
  Studio session. `CampPresentationTests` remains relevant only to the dormant
  optional authored camp hook.
- Exercise the React UI at 667x375, 844x390, 1024x768, and 1440x900 with touch,
  mouse, gamepad, respawn/recovery, long copy, missing assets, Reduced Motion,
  single-cue arbitration, and the pending lobby recap acknowledgement flow.

Published test-universe verification is required before this gate can be signed
off. Validate production ProfileStore saving, both V3 AnalyticsService funnels,
the external audio decision/permissions, reserved-server allocation, immediate
departure finality, durable pending-recap redelivery, acknowledgement queue
blocking, stale V3 rejoin rejection, protocol-2 rolling compatibility,
settlement durability, all-ready return, and countdown return. Teleport,
MemoryStore, messaging, asset permissions, and analytics cannot be proven by a
Studio-only test.

## Current verification status

Entries dated before the V3 integration are retained as historical evidence,
not current contract. Their weapon-gated timing, ordered-mission, and replay
assertions are superseded by the 2026-08-08 section and must not be used as V3
release proof.

Local verification completed on 2026-08-03:

- The complete non-vendored `src` tree passes StyLua, and `git diff --check`
  reports no whitespace errors.
- Both `default.project.json` and `lobby.project.json` build successfully with
  Rojo 7.7.0.
- The pre-V2 `TutorialFoundationTests`, `MapGenerationTests`,
  `RangedWeaponTests`, `EnemyCombatTests`, and `EnemyProjectileTests` passed in
  a game-place Studio session. Tutorial V2 subsequently replaced the old
  seven-row assertions; the updated suite now exhaustively migrates all 128 V1
  masks across status/reward combinations and must be rerun in a synced game
  place before release.
- After reconnecting the new `ServerShared` mapping, `FoundationDataTests`
  passes 39 settlements, four ledger-boundary cases, and three one-time grants;
  `RunSessionRoutingTests` passes five route cases and ten rejection cases.
- A fresh game-place Play session initialized and started every foundation
  system without a foundation error. The four previously configured generated
  UI cues preloaded successfully, but they have since been retired; their owned
  replacements require a new published-client permission and preload check.

Field Manual slice verification completed on 2026-08-04:

- Every touched Luau file passes StyLua, `git diff --check` reports no
  whitespace errors, and both Rojo place builds succeed.
- Source review confirms astronaut delivery no longer advances or guides the
  tutorial while the rescue, storage, reward, patrol, day-bonus, and settlement
  paths remain intact.

Onboarding V2 repository integration completed on 2026-08-04:

- Tutorial migration/authority, offline shield rules, first-weapon timing,
  prelude replication, analytics, React mission UI, contextual guidance, and
  client presentation are wired. Both Rojo place builds succeed.
- Targeted StyLua checks and `git diff --check` pass. A read-only shared-module
  smoke in the connected lobby Studio passed 1,536 V1 migration/status/reward
  combinations, three replay gates, two shield-fuel transitions, three
  first-contact timing boundaries, three stale-event cases, and four camp
  states.
- Pure timing assertions prove weapon-at-60 gives warning 120 / hostile boundary
  130.25, weapon-at-130 gives 144.75 / 155, and shield-ready-at-145 gives warning 155.
- The connected Studio is currently the lobby place, so a synced game-place
  Play smoke, updated focused test sweep, level-0 startup validation,
  and published audio/analytics verification remain release gates rather than
  claimed local passes.
- The updated `TutorialFoundationTests` assertions and the 667x375 controller
  focus, scrolling, and B-button close flow still require a connected Studio
  session; none was available for this slice.

Onboarding/HUD polish integration completed on 2026-08-04:

- The Iron acquisition markers are persistent and backed by replicated sack
  totals plus eligible nearby world items; starter-region fills reserve Iron.
- Raid coaching repositions around the active hotbar, the completion reward is
  centered, the Field Manual no longer owns an open navigation graph, and its
  launcher sits on the left.
- The gameplay crosshair renders through a dedicated highest-order overlay while
  retaining the authored crosshair as aim authority. The retired unlocked-mouse
  click burst is inert, and Day/Generator panels use the Foundation panel shell.
- Droppable weapons resolve a collidable support surface, preserve collider
  clearance on slopes, retain server network ownership, and refuse unsafe drops.
- Static formatting, both Rojo builds, and focused pure placement assertions are
  required locally; live game-place UI/terrain smoke remains outstanding while
  the connected Studio is the lobby place.

V3 shared-opening and final-departure integration completed on 2026-08-08:

- The authoritative shared phase machine, emergency-fuel capacity rules, fixed
  Preparation/fallback-gear timing, adaptive single-cue arbiter, First Contact
  lifetime reward, protocol-3 final departure, and durable pending lobby recap
  are wired in source. Both Rojo place builds succeed, and the changed V3 source
  files pass their scoped StyLua checks.
- Deterministic suites cover opening transitions and timing, HUD phase rules,
  adaptive cue escalation/exclusivity, tutorial migration and retired replay,
  route-version rejection, departure receipt validation, idempotent reward
  mutation, and recap acknowledgement bounds.
- Those suites were not runtime-executed for this integration because the
  connected Studio places did not contain `ServerScriptService.Server.Tests`.
  They build-parse only until a synced game-place session runs them. No live
  mixed-party, death/recovery, disconnect, ProfileStore, MemoryStore,
  MessagingService, TeleportService, analytics, or audio-permission pass is
  claimed.

The published-universe and device-matrix checks above remain mandatory,
including confirming asset permissions in both places.

The local foundation suites verify pure schema mutation, bounded idempotency,
tutorial migration, opening/cue rules, route validation, and retry policy. They
do not replace service integration tests for real ProfileStore sessions and save
failures, durable message redelivery, MemoryStore contention/TTL,
TeleportService behavior, settlement-before-return gating, or published
analytics.


Related system notes: [PlayerDataSystem](systems/PlayerDataSystem.md), [RunState](systems/RunState.md), [RunSessionSystem](systems/RunSessionSystem.md), [RunSettlementSystem](systems/RunSettlementSystem.md), [RunReturnSystem](systems/RunReturnSystem.md), [RunCurrencySystem](systems/RunCurrencySystem.md), [TutorialProgressSystem](systems/TutorialProgressSystem.md), [OnboardingAnalyticsSystem](systems/OnboardingAnalyticsSystem.md), [RunOpeningSystem](systems/RunOpeningSystem.md), [FoundationUIController](systems/FoundationUIController.md), [LobbyFoundationUIController](systems/LobbyFoundationUIController.md), [LobbyRejoinSystem](systems/LobbyRejoinSystem.md), [LobbyTutorialStatusSystem](systems/LobbyTutorialStatusSystem.md), [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md), [LobbyRuntime](systems/LobbyRuntime.md).
