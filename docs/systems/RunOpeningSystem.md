# Expedition opening

## Purpose

Run the current pickaxe-first opening: `Blackout → CollectPickaxes → FirstContact → RestoreGenerator → NormalRun`. [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau) owns phases, recovery, required pickaxe/corpse-fuel supply, and the transition to normal day one; [RunOpeningRules](../../src/shared/Modules/RunOpeningRules.luau) defines legal transitions/gates. Related QA: [OnboardingCombatQA](../OnboardingCombatQA.md).

[OpeningAudioController](../../src/client/Controllers/OpeningAudioController.luau) supplies a local spatial emergency alarm during Blackout, CollectPickaxes, and RestoreGenerator, stopping it during FirstContact and NormalRun.

The [run intro cutscene](RunIntro.md) plays inside Blackout. When it plays, Blackout publishes once with its latest possible end and follows `RunIntroSystem.IsFinished`, so a skip works; the intro's last 1.6 s stands in for `BLACKOUT_SECONDS`. The 30-second pickaxe clock starts afterward, as before.

## Code

- [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau): priority 102; safe initial/recovery spawn placement, bounded pickaxe replenishment, first-contact scheduling/retry, consumed/live required-fuel ledger, construction timing, and phase publication.
- [RunOpeningRules](../../src/shared/Modules/RunOpeningRules.luau): pure phase/action/vital/fuel/raid-resolution rules. [CampConstructionRules](../../src/shared/Modules/CampConstructionRules.luau): shared server-clock construction/camera timeline. [WorldGeometry](../../src/shared/Modules/WorldGeometry.luau): reveal-radius support for lost-item checks.
- [RaidDirector](../../src/server/Systems/RaidDirector.luau), [EnemySystem](../../src/server/Systems/EnemySystem.luau), [ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau), [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau), [LoadoutSystem](../../src/server/Systems/LoadoutSystem.luau), and [DayCycle](../../src/server/Systems/DayCycle.luau) supply encounter/items/fuel/day APIs.
- [TutorialProgressSystem](TutorialProgressSystem.md) and [OnboardingAnalyticsSystem](OnboardingAnalyticsSystem.md) receive completion/milestones. Shared UI consumes replicated phase state.
- [OpeningAudioController](../../src/client/Controllers/OpeningAudioController.luau): priority 4; resolves the configured asset ID, finds the opening audio anchor (or generator marker fallback), creates/preloads a classic Sound, and updates playback on opening revision changes.
- Restore-generator guidance says `CARRY ALIEN BODY TO GENERATOR` instead of `PICK UP FUEL`, because the fuel in that phase is the alien corpse ([OpeningCueArbiter](../../src/shared/Modules/OpeningCueArbiter.luau); QA I02, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- First contact comes before the generator is restored, so there is no shield yet. Its copy says "Fight the Aliens" (HUD objective, `HUDConfig.NOTIFICATIONS.COPY.OBJECTIVE_FIGHT_ALIENS`; shortened to a step card on 2026-11-08, see [FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-1-2026-11-08)) and `FIGHT OFF THE ALIENS` (cue instruction, opening strip, and the first-contact raid count via `RAIDS.PRESENTATION.FIRST_CONTACT_OBJECTIVE_TEXT`). Later raids keep `DEFEND THE SHIELD`. Before this it said "Defend the Shield!", which the human reported on 2026-10-19 ([HUDNotificationSources](../../src/shared/UI/HUDNotificationSources.luau), [RunOpeningPresentationRules](../../src/shared/Modules/RunOpeningPresentationRules.luau)).

## Remotes and data

No direct client request handler in [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau). It publishes Workspace phase/revision/start/end/vitals/construction clocks, emits server phase/contact signals, and tracks pickaxe claims/fuel identities/recovery state in server memory and item/player attributes. Initial phase protection and action limits are consumed through [RunState](RunState.md).

[RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau) waits for at least one claimed pickaxe and either all connected claims or the collection deadline before first contact. A cleared raid grants first-contact completion to connected participants; exhausted aborted-raid retries advance without that completion award. After the success hold and mandatory construction cinematic it seeds refueling oxygen and enters RestoreGenerator; reaching the first active generator level starts machine construction/normal day one. Protected phases allow recovery; RestoreGenerator allows one nonprotected recovery per user. Required lost fuel/pickaxes are replenished through item/enemy APIs, not client claims.

[OpeningAudioController](../../src/client/Controllers/OpeningAudioController.luau) has no packets or persistence. It reads Workspace phase/revision attributes and plays a client-local Sound after `ContentProvider.PreloadAsync` succeeds; the audio parent is the configured opening presentation anchor or `GeneratorMarker` fallback.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `RUN_OPENING`: phases/attributes, blackout/success/retry/poll timing, `INITIAL_SPAWN`, `PICKAXES`, `REFUELING`, `CONSTRUCTION`, `CORPSE_FUEL`, `RECOVERY`, `PRESENTATION`, and Studio-fast overrides. The [system](../../src/server/Systems/RunOpeningSystem.luau) also reads generator onboarding requirement/first active level, raid map/warning/drop/abort timings, enemy corpse raw-fuel definition, Studio test flag, and map terrain bounds. Geometry/timeline helpers read their respective config through [WorldGeometry](../../src/shared/Modules/WorldGeometry.luau) and [CampConstructionRules](../../src/shared/Modules/CampConstructionRules.luau).

[OpeningAudioController](../../src/client/Controllers/OpeningAudioController.luau) reads `RUN_OPENING.PHASES`, `ATTRIBUTES.PHASE/REVISION`, `PRESENTATION.ROOT_NAME/AUDIO_ANCHOR_NAME`, and `RAIDS.GAME_MAP_NAME`. Its audio settings are `AUDIO.ONBOARDING_V2.EMERGENCY_ALARM` asset/volume/looped properties, `EMERGENCY_ALARM_RUNTIME_SOUND_NAME`, and rolloff min/max distances in [GameConfig](../../src/shared/Config/GameConfig.luau).

## Studio debug hook

[StudioDebugHook](StudioDebugHook.md) drives the existing opening in Studio fast
mode: real ground-pickaxe pickup, credited FirstContact-only damage across waves
(including the retry after an aborted attempt), confirmed raid clearance, the
construction cinematic, and a real corpse
`TryBeginDrag`/`EndDrag` delivery. `SkipOpening:RestoreGenerator` stops before
fuel delivery. The hook can move a participant to a safe camp carry position,
feeds only until level 1, and fails rather than bypassing intake validation.
Sources: [hook](../../src/server/Systems/StudioDebugHook.luau),
[WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau),
[ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau).
(verify) Native carry geometry, client drag presentation, and the resulting
guidance/screens still need an authorized dev-place Play session.

## Known issues

- (verify) [FOUNDATION_GATE](../FOUNDATION_GATE.md) still describes `Blackout → Restore Generator → Preparation → First Contact → Normal Run`. Current [RunOpeningRules](../../src/shared/Modules/RunOpeningRules.luau) and [system](../../src/server/Systems/RunOpeningSystem.luau) use pickaxe collection/first contact before generator restoration; reconcile the older acceptance sequence.
- (verify) Spawn clearance, lost-item recovery, raid-abort fallback without reward, one-use refueling recovery, and construction/oxygen timing need integrated playtesting. No Studio/live acceptance was performed for these notes.
- (verify) [OpeningAudioController](../../src/client/Controllers/OpeningAudioController.luau) warns/returns when the asset ID is empty, anchor missing, or preload fails. It does not later rediscover a missing anchor or retry a failed preload; startup ordering/content availability matters.
- (verify) Asset permission, audibility/range, looping, and stop/start phase transitions need a listening test in the intended experience. Source inspection does not establish audio acceptance.

## Pickaxe thrown out of the camp (QA hotfix 3, 2026-11-23)

- **Bug** ([hotfix-prompts](../decisions/hotfix-prompts.md) item 3): during the opening a player
  could throw the starter pickaxe out of the spawn area and the run couldn't progress.
- **Cause:** in Blackout and Collect Pickaxes the camp wall (`MapRevealSystem`, level-1 physical
  shield radius, 48 studs) only stops characters, so a thrown pickaxe flies through it.
  `isLostItem` only counted items past the reveal radius (128) as lost, so a pickaxe between 48 and
  128 was unreachable yet still counted, no replacement spawned, and First Contact (which needs a
  claim) never came.
- **Fix:** while `RunOpeningRules.ShouldConfineToStartupCamp` is true, `isLostItem` uses the
  level-1 physical shield radius; the existing replenish loop respawns the pickaxe near spawn.
  Dropping stays blocked for a claimed pickaxe (`droppable = false`), unchanged. Opening coal had
  the same gap; see [OpeningCoalSystem](OpeningCoalSystem.md#coal-past-the-playable-area-qa-hotfix-3-2026-11-23).
- **Checks:** opening runtime and item-protection fixtures, rules tests; Studio (game dev place):
  in Collect Pickaxes a pickaxe moved to 60 studs was removed and a new one spawned 12 studs from
  the generator. Quick review: no issues.

## Pickaxe collection window from the first pickup (QA hotfix 4, 2026-11-23)

- **Bug** ([hotfix-prompts](../decisions/hotfix-prompts.md) item 4): when one player spam-clicked
  pickaxes, the run started before teammates had grabbed theirs. Intended rule: once anyone picks up
  a pickaxe, everyone else gets 30 seconds.
- **Causes:** the 30 s clock started at the beginning of Collect Pickaxes, not at the first pickup;
  and "missing" teammates were counted with `LoadoutSystem.CanAcquireStarterPickaxe`, which is false
  while a player is in a cinematic, crafting or without a loadout, so they counted as armed and First
  Contact began at once. One pickaxe per player and repeated remote calls were already handled
  (`OpeningPickaxeClaimed` in `LoadoutSystem`).
- **Fix:** Collect Pickaxes starts with no deadline; `RunOpeningRules.GetCollectionDeadline` sets it
  once, at the first claim (`PICKAXES.COLLECTION_SECONDS`, or the Studio fast-mode value), and later
  claims never move it. It is published without a revision bump (same phase; `StudioDebugHook`
  treats a bump as a restart; no client shows the number). First Contact waits for
  `unclaimedConnectedParticipants` (living original participants without the claimed attribute).
  [DESIGN](../DESIGN.md) updated.
- **Checks:** `RunOpeningRulesTests` (100), the opening runtime fixture (the window runs from the
  claim; a first pickup after a long wait still gives 30 s), StudioDebugHook suites. Quick review:
  the revision bump (fixed). **Not verified:** a 3-client Studio test.
