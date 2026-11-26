# Onboarding analytics

## Purpose

Record server-observed onboarding/opening milestones, optional actions, first-contact participation, and bounded client hint telemetry. [OnboardingAnalyticsSystem](../../src/server/Systems/OnboardingAnalyticsSystem.luau) observes outcomes; it never authorizes gameplay or advances the opening. See [RunOpeningSystem](RunOpeningSystem.md), [TutorialProgressSystem](TutorialProgressSystem.md), and earlier [OnboardingCombatQA](../OnboardingCombatQA.md).

## Code

- [OnboardingAnalyticsSystem](../../src/server/Systems/OnboardingAnalyticsSystem.luau): priority 11; new/returning cohort state, ordered new-player onboarding funnel, recurring per-run opening funnel, custom events, and exit/death/recovery context.
- [OnboardingAnalyticsRules](../../src/shared/Modules/OnboardingAnalyticsRules.luau): once-only optional-action records, weapon acquisition source validation, first-contact source matching, encounter attempts, hit/kill/damage/timing summaries.
- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) supplies lifetime first-contact status; [RunState](../../src/server/Systems/RunState.luau) supplies participation/lifecycle. [FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines client cue telemetry.

## Remotes and data

`GuidanceCueTelemetry {cueId, cueRevision, reason, maxHintTier, inputClass}` is the sole client telemetry packet here. The [handler](../../src/server/Systems/OnboardingAnalyticsSystem.luau) requires a connected participant, configured cue/reason, valid input class, positive integer revision newer than the last accepted one, tier 0–4, and cooldown. These reports are advisory telemetry; they are not proof of accepted gameplay.

The [system](../../src/server/Systems/OnboardingAnalyticsSystem.luau) sends AnalyticsService onboarding/funnel/custom events using three stable custom-field slots and numeric event values. Server craft/weapon/combat APIs validate configured item/recipe/source context; optional crafting/hits do not enter the ordered core funnel. [Rules](../../src/shared/Modules/OnboardingAnalyticsRules.luau) accept combat source IDs matching `Raid/FirstContact/Wave/<positive integer>`. Player/run analytics state is memory only, and AnalyticsService calls are skipped in Studio.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `ONBOARDING_ANALYTICS`: opening version/variant, event/funnel names, step definitions, milestone aliases, cue/reason allowlists, and client-event cooldown. The [system](../../src/server/Systems/OnboardingAnalyticsSystem.luau) validates its version against `RUN_OPENING.VERSION` and uses crafting recipes/ground-tool weapon definitions to bound action events.

## Known issues

- (verify) Analytics dashboard ingestion and three-slot breakdown meanings require published telemetry checks. The [system](../../src/server/Systems/OnboardingAnalyticsSystem.luau) marks events as logged before the protected AnalyticsService call, so a failed call warns without an automatic delivery retry.
- Compatibility wrappers such as `BeginFirstContactCohort` and optional mission milestones intentionally return false in [source](../../src/server/Systems/OnboardingAnalyticsSystem.luau); callers should use the authoritative opening/active-encounter APIs.

## Bracelet Equipped means first hold (2026-11-25)

From spec [starter-bracelet-and-replay](../specs/starter-bracelet-and-replay.md).
- With `GRANT_ON_ARRIVAL`, the `CraftedBracelet` milestone (step 9 "Bracelet Equipped") is recorded
  when the player's `EquippedItemType` first becomes a storage tier.
- It is still flushed in order, after step 8.
- Funnels across 2026-11-25 compare a craft with a first hold.
