# Tutorial progress

## Purpose

Observe accepted gameplay for lifetime onboarding, preserve compatibility presentation bits, and complete onboarding/reward on authoritative first-contact clear. [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau) does not sequence or authorize ordinary crafting; [RunOpeningSystem](RunOpeningSystem.md) owns the expedition opening. Related historical QA: [OnboardingCombatQA](../OnboardingCombatQA.md) and [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau): snapshots, accepted-action observations, ore-layer evidence, compatibility objective masks, first-contact completion, save retries, and completion presentation after confirmation.
- [TutorialRules](../../src/shared/Modules/TutorialRules.luau): observation/action evidence, masks, ore progress, guidance support, and persisted-record migration. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) and [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) own persisted changes and one-time reward grants.
- [OnboardingAnalyticsSystem](OnboardingAnalyticsSystem.md) observes milestones; [FoundationUIController](FoundationUIController.md) consumes snapshots; [LobbyTutorialStatusSystem](LobbyTutorialStatusSystem.md) exposes saved status in the lobby.

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines `TutorialCommand {action, revision}` and `TutorialSnapshot` (revision, completion/step event counters, detail, masks/status/entry mode/reward state, saving flags). The [server](../../src/server/Systems/TutorialProgressSystem.luau) checks player/table shape and separate sync/command cooldowns; Sync marks the client ready and reconciles saved reward/start/shared events. Replay returns false; skip/continue are reserved rather than active flows. Snapshots advertise `canSkip=false` and `canReplay=false`.

`CompleteDayOneLessons` (action 7, 2026-11-08, tutorial overhaul Part 2) asks to save the Day 1 lessons as done. It shares the command cooldown. The server accepts it only for an active run participant with a ready profile whose bit isn't set yet, and only when its own state shows the payoffs could have happened: the bracelet acquired (`OpeningBraceletAcquired` or `SackCapacity > 0`), the generator marker's `Level` at least 2, and `OxygenCapacityTier` above 0 (`TutorialRules.CanCompleteDayOneLessons`). It then sets `DAY_ONE_LESSONS_DONE_BIT` (2048) in `ObservedMask`, queues an observation save and republishes the mask attribute. See [FoundationUIController](FoundationUIController.md#tutorial-overhaul-part-2-2026-11-08).

`ObservedMask` holds the 11 observation bits, that bit, and a two-bit runs-started count (4096 and 8192, capped at `FULL_GUIDANCE_RUNS`). `SAVED_OBSERVED_MASK` (16383) bounds it when a profile loads and on every observation, while `OBSERVED_ALL_MASK` (2047) still means "all observations".

- **Run counting.** `ensureStarted` counts the run once per user id on this server (`priorRunsByUserId`, kept across a rejoin), for a ready participant of the active run (`TutorialRules.RecordRunStarted`). Profiles from before the counter take their saved `Stats.RunsPlayed` as the floor. The count is saved with an observation save.
- **Attributes.** `publish` sets `FoundationTutorialFullGuidance` to whether the runs started before this one are under the cap (unset until counted). `FoundationTutorialObservedMask` stays unset until the profile is ready, so the client can tell "not loaded" from "nothing seen".
- **Rolling deploys (verify).** Code from before 2026-11-08 clamps the mask to 2047 when it loads a profile. A lobby or game server still running that code would mark every observation seen and drop the lessons bit and the run count. Publish the lobby and game places together and restart old servers.

Accepted server APIs in [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau) validate evidence with [TutorialRules](../../src/shared/Modules/TutorialRules.luau), save the observed mask, and track ore node/layers in player attributes. `CompleteFirstContact` applies a one-time reward via [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau); completion UI events/bonus presentation wait for `TutorialCompleted` save confirmation. The user-ID completion API can queue a validated durable receipt if no ready profile is connected. `IsCraftingRecipeAllowed` currently always returns true; the separate [BraceletOnboardingSystem](BraceletOnboardingSystem.md) owns the storage-bracelet recipe gate.

## Config

`FOUNDATION.TUTORIAL` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau): version/masks/objectives/observations, reward ID/amount, receipt kind/version, command/save retry timing, and replicated attribute names. The [system](../../src/server/Systems/TutorialProgressSystem.luau) also resolves crafting recipe presentation through `GameConfig.CRAFTING.RECIPES`; evidence rules inspect recipes, grinder yields, and ground-tool definitions in [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- (verify) Current behavior differs from older linear training documents: [source](../../src/server/Systems/TutorialProgressSystem.luau) retains three presentation bits but uses V3 lifetime observations/first-contact completion, with replay retired. Validate older QA expectations before interpreting failures.
- (verify) Save retry, reconnect/reward deduplication, and completion-to-UI timing need published persistence and client checks. This pass records code paths only.

## Skip tutorial (2026-11-21)

- **Asked** (human, chat, 2026-11-21): "add a skip tutorial button somewhere the player can press to
  not get guided". Spec: [skip-tutorial](../specs/skip-tutorial.md). The human chose the one-way Skipped status, which gives up the 50
  StarDust First Contact reward unless it was already paid.
- **Command:** `TutorialCommandAction.SkipTutorial` (8). `skipTutorial` needs only a loaded profile
  and a record that isn't already Skipped. It has its own cooldown, `TUTORIAL.SKIP.COMMAND_COOLDOWN_SECONDS`.
  It calls `PlayerDataService.ApplyTutorialSkip` (Status Skipped, reward Granted only if paid, else
  Forfeited) and confirms with the `"TutorialSkipped"` critical save.
- **Save-marker fixes:**
  - A skip clears a pending `"TutorialCompleted"` marker first; that marker can never confirm
    against a Skipped record.
  - `requireCriticalSave` returns without touching state when a newer marker replaced its own
    mid-save.
  - `CompleteFirstContact` now confirms a Skipped record with `"TutorialSkipped"`. Before, it used
    `"TutorialCompleted"`, which would have retried forever; nothing set Skipped until now.
- **Attributes:** `publish` sets `TutorialSkipped` and `TutorialRewardEligible` from the saved
  record. `status` reads Unavailable during a critical save, so the client uses these instead
  (`TutorialSkipClient`).
- **Analytics:** a skip records the onboarding exit `"Skipped"` once the save confirms, unless a
  completion exit was already pending.
- **Studio** (game place, 2026-11-21, mock profile store; nothing persists):
  - Settings → Tutorial Off → "Skip the Tutorial?" / YES → Skipped, status 3, `GuidanceEnabled`
    false. On brought the hints back.
  - A skip during the opening hid "Grab a Pickaxe" and its arrow.
  - First Contact then completed with the save confirmed (status 3, not stuck) and no StarDust.

## No guidance from day 10 (2026-11-22)

Client only: from `TUTORIAL.GUIDANCE_ENDS_ON_DAY` (10) of a run, `TutorialSkipClient` keeps
`GuidanceEnabled` false and the Settings row reads "Tutorial Done" with both buttons inert. Nothing
on the server or in the saved record changes. See
[HUDController](HUDController.md#settings-no-guidance-from-day-10-2026-11-22).
