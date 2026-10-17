# Tutorial progress

## Purpose

Observe accepted gameplay for lifetime onboarding, preserve compatibility presentation bits, and complete onboarding/reward on authoritative first-contact clear. [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau) does not sequence or authorize ordinary crafting; [RunOpeningSystem](RunOpeningSystem.md) owns the expedition opening. Related historical QA: [OnboardingCombatQA](../OnboardingCombatQA.md) and [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau): snapshots, accepted-action observations, ore-layer evidence, compatibility objective masks, first-contact completion, save retries, and completion presentation after confirmation.
- [TutorialRules](../../src/shared/Modules/TutorialRules.luau): observation/action evidence, masks, ore progress, guidance support, and persisted-record migration. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) and [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) own persisted changes and one-time reward grants.
- [OnboardingAnalyticsSystem](OnboardingAnalyticsSystem.md) observes milestones; [FoundationUIController](FoundationUIController.md) consumes snapshots; [LobbyTutorialStatusSystem](LobbyTutorialStatusSystem.md) exposes saved status in the lobby.

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines `TutorialCommand {action, revision}` and `TutorialSnapshot` (revision, completion/step event counters, detail, masks/status/entry mode/reward state, saving flags). The [server](../../src/server/Systems/TutorialProgressSystem.luau) checks player/table shape and separate sync/command cooldowns; Sync marks the client ready and reconciles saved reward/start/shared events. Replay returns false; skip/continue are reserved rather than active flows. Snapshots advertise `canSkip=false` and `canReplay=false`.

Accepted server APIs in [TutorialProgressSystem](../../src/server/Systems/TutorialProgressSystem.luau) validate evidence with [TutorialRules](../../src/shared/Modules/TutorialRules.luau), save the observed mask, and track ore node/layers in player attributes. `CompleteFirstContact` applies a one-time reward via [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau); completion UI events/bonus presentation wait for `TutorialCompleted` save confirmation. The user-ID completion API can queue a validated durable receipt if no ready profile is connected. `IsCraftingRecipeAllowed` currently always returns true; the separate [BraceletOnboardingSystem](BraceletOnboardingSystem.md) owns the storage-bracelet recipe gate.

## Config

`FOUNDATION.TUTORIAL` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau): version/masks/objectives/observations, reward ID/amount, receipt kind/version, command/save retry timing, and replicated attribute names. The [system](../../src/server/Systems/TutorialProgressSystem.luau) also resolves crafting recipe presentation through `GameConfig.CRAFTING.RECIPES`; evidence rules inspect recipes, grinder yields, and ground-tool definitions in [GameConfig](../../src/shared/Config/GameConfig.luau).

## Known issues

- (verify) Current behavior differs from older linear training documents: [source](../../src/server/Systems/TutorialProgressSystem.luau) retains three presentation bits but uses V3 lifetime observations/first-contact completion, with replay retired. Validate older QA expectations before interpreting failures.
- (verify) Save retry, reconnect/reward deduplication, and completion-to-UI timing need published persistence and client checks. This pass records code paths only.
