# 100 Days on the Moon — Docs Index

Start here. Agents read this first (see `AGENTS.md`), then the `systems/`
note for the area they are touching.

## Core references

- [DESIGN.md](DESIGN.md) — game design source of truth.
- [PHASE_1_PLAN.md](PHASE_1_PLAN.md) — Phase 1 scope turned into an implementation plan.
- [FOUNDATION_GATE.md](FOUNDATION_GATE.md) — release-foundation implementation shared by both places.

## Direction

- [direction/2026-11-17-game-direction-report.md](direction/2026-11-17-game-direction-report.md) — pre-launch game direction report: current state, QA evaluation, 99 Nights analysis, proposals, roadmap, launch criteria (a proposal; nothing in it is approved). Evidence in [direction/research-notes/](direction/research-notes/).

## Living notes

- [systems/](systems/README.md) — one note per game system: what it owns, how it works, where the code is.
- [decisions/](decisions/README.md) — dated decision records with sources.
- [specs/](specs/README.md) — feature specs, written and approved before coding.
- [assets/](assets/README.md) — model, rig and animation briefs.
- [backlog.md](backlog.md) — planned work and ideas.
- [session-log.md](session-log.md) — every agent appends what it changed.

## World generation and resources

- [MAP_GENERATION.md](MAP_GENERATION.md) — World Generation V3 and POI authoring contract.
- [WorldGenerationV3.md](WorldGenerationV3.md)
- [WorldGenerationQA.md](WorldGenerationQA.md)
- [WorldAssetManifest.md](WorldAssetManifest.md) — playtest assets World Generation V3 can build.
- [WORLD_GENERATION_V3_RESTART_HANDOFF.md](WORLD_GENERATION_V3_RESTART_HANDOFF.md)
- [ResourceProgression.md](ResourceProgression.md) — formation-derived deposits.
- Terrain rework, chunks 0–5: [baseline](terrain-rework-chunk-0-baseline.md), [chunk 1](terrain-rework-chunk-1-review.md), [chunk 2](terrain-rework-chunk-2-review.md), [chunk 3](terrain-rework-chunk-3-review.md), [chunk 4](terrain-rework-chunk-4-review.md), [chunk 5](terrain-rework-chunk-5-review.md), [starter coverage decision](terrain-rework-starter-coverage-decision.md).

## Gameplay systems

- [CLASS_INTEGRATION.md](CLASS_INTEGRATION.md) — expedition classes.
- [CRAFTING_BALANCE.md](CRAFTING_BALANCE.md)
- [RANGED_WEAPONS.md](RANGED_WEAPONS.md)
- [OnboardingCombatQA.md](OnboardingCombatQA.md)

## Assets

- [ITEM_MODELS.md](ITEM_MODELS.md) — item model workflow.
- [assets/asset-backlog.md](assets/asset-backlog.md) — every model, clip, effect, sound and icon still missing or faked, as a checklist (2026-11-20).
- [RAID_TEMPORARY_ASSETS.md](RAID_TEMPORARY_ASSETS.md) — temporary raid assets to replace.
- [assets/poi-v4.md](assets/poi-v4.md) — the eight V4 POI site models (2026-10-21).
- [assets/aliens.md](assets/aliens.md) — Scythe, Brute and Lancer enemy rigs and animations (remade 2026-10-25).
- [assets/burrower.md](assets/burrower.md) — Burrower model, 27-part rig and seven clips (2026-11-18; spec phase 2 not approved).
- [assets/stalker.md](assets/stalker.md) — Stalker model, 24-part rig and six clips (2026-11-18; spec phase 3 not approved).
- [assets/supply-cache.md](assets/supply-cache.md) — the POI loot chest.
- [assets/test-raid-drop-landing.md](assets/test-raid-drop-landing.md) — the once-per-raid alien landing effect and its 11 textures (2026-10-25).
- [assets/shield-collapse.md](assets/shield-collapse.md) — the shield failure effect: stutter, crack, shatter, smoke (2026-10-25).
- [assets/sound-effects.md](assets/sound-effects.md) — ElevenLabs sound effects: workflow, limits, every sound and its asset ID (2026-10-26).
- [assets/thumbnail-kit.md](assets/thumbnail-kit.md) — the script-free `.rbxm` of core models and effects for the thumbnail artist, and how to rebuild it (2026-11-07).
- [assets/forgegui-references.md](assets/forgegui-references.md) — ForgeGUI style identity, uploaded reference asset IDs, prompt recipes and cost log for the `forgegui` skill (2026-11-22).
- [assets/class-emblems.md](assets/class-emblems.md) — shield emblems for the six shop classes in the Pioneer's style, rim colour by price tier, with asset IDs and the generator (2026-11-22).
- [assets/crashed-probe.md](assets/crashed-probe.md) — the Crashed Probe wreck: code-built placeholder and the brief for its model (2026-11-18).

## Specs (October 2026)

- [specs/poi-remodel.md](specs/poi-remodel.md) — POI art remodel in the camp-machine style.
- [specs/poi-supply-caches.md](specs/poi-supply-caches.md) — sealed loot caches at every POI.
- [specs/alien-rigs.md](specs/alien-rigs.md) — three alien types on authored rigs.
- [specs/alien-remake.md](specs/alien-remake.md) — remade alien models and animations from Codex references (15-segment rigs).
- [specs/raid-landing-fx.md](specs/raid-landing-fx.md) — wiring the raid landing effect into raid drops (approved, implemented 2026-10-25).
- [specs/raid-landing-cinematic.md](specs/raid-landing-cinematic.md) — remove the UFO carriers and RaidDropFX; landing intro cinematic and a landing for every group (approved 2026-10-25).
- [specs/run-intro-cutscene.md](specs/run-intro-cutscene.md) — the cutscene at the start of every run: dropped off, then stranded (approved 2026-10-30, timing pass built 2026-10-31).
- [specs/lobby-shop.md](specs/lobby-shop.md) — the lobby shop: coin packs, passes, Lucky Rerolls, codes (approved 2026-11-07).
- [specs/lobby-shop-gifting.md](specs/lobby-shop-gifting.md) — gifting any shop item to another player (approved 2026-11-07).
- [specs/lobby-quests.md](specs/lobby-quests.md) — daily quests in the LobbyHUD QuestsF panel (approved 2026-11-07).
- [specs/lobby-settings.md](specs/lobby-settings.md) — the LobbyHUD Settings panel: music volume and sound effects on/off (approved and built 2026-11-08).
- [specs/enemy-health-bars.md](specs/enemy-health-bars.md) — a health bar above every alien, from a Discord suggestion (approved and built 2026-11-02; visuals unverified).
- [specs/items-aliens-index.md](specs/items-aliens-index.md) — a saved lobby index of discovered ores, items and aliens, from a Discord suggestion (approved 2026-11-03; server, saving and lobby code built; screens and 17 models pending).
- [specs/generator-health-and-oxygen-bubble.md](specs/generator-health-and-oxygen-bubble.md) — generator health separate from fuel, one fixed air bubble, no defence dome, Life Support Critical, repair, raid-paused days, from TromsDev's Discord feedback (approved 2026-11-14; built 2026-11-15, hammer deferred).

- [specs/analytics-funnel.md](specs/analytics-funnel.md) — the full analytics funnel: onboarding from lobby to second run, run-by-day, run end, raids, deaths, economy and shop (approved and built 2026-11-17; unverified on a published server).
- [specs/exploration-content.md](specs/exploration-content.md) — new aliens (Sapper, Burrower, a stalker), new sites (Crashed Probe, Signal Beacon, Lava Tube, Alien Nest), meteor showers, Data Tapes and recipes for the unused ores, in three phases (phase 1 built 2026-11-18; phases 2 and 3 designed with the human 2026-11-19).
- [specs/day-night.md](specs/day-night.md) — day and night step 1: the sun crosses the sky each day, raids are fought at night, the sun rises when a raid is cleared; lighting only, no rule changes (approved 2026-11-19).
- [specs/exploration-phase-2.md](specs/exploration-phase-2.md) — phase 2 detail: the Burrower ore ambush, the Alien Nest fight with reinforcements, the Lava Tube with its air pocket; numbers, split, world generation and build order (approved 2026-11-20).
- [specs/beacon-oxygen-zone.md](specs/beacon-oxygen-zone.md) — a finished Signal Beacon refills oxygen within 30 studs and keeps a light column rising from its tip for the rest of the run (approved and built 2026-11-22; the look at full speed and a real phone unverified).
- [specs/dev-panel.md](specs/dev-panel.md) — a dev panel for the trailer maker (skardev21 only, by UserId): hide UI, free camera with repeatable moves, run, alien and player commands; game-changing commands make a dev run that saves nothing (approved as written 2026-11-22).
- [specs/economy-rebalance.md](specs/economy-rebalance.md) — slower coins (run payouts about halved, quests and Daily Rewards cut), shield emblems for every class in the Pioneer's style, 5 coins for opening a NEW Index card; class and pack prices unchanged (approved as written 2026-11-22; all three parts built).
- [specs/bracelet-crew-coal.md](specs/bracelet-crew-coal.md) — why a day-1 bracelet can't store crew coal in a party until every crewmate has one, and two fixes (a clear refusal, or bracelets that carry crew coal) waiting on the human's choice (2026-11-22).

## UI

- [ui/hud-design-system.md](ui/hud-design-system.md) — the artist's HUD style: type, colors, art assets, layout and naming rules.
- [ui/figma-workflow.md](ui/figma-workflow.md) — how new UI goes from spec to Figma to Studio, plus the remaining screens to make.
- [UI_REPLACEMENT_INVENTORY_2026-09-15.md](UI_REPLACEMENT_INVENTORY_2026-09-15.md)
- [UI_BATCH1_IMPLEMENTATION_2026-09-15.md](UI_BATCH1_IMPLEMENTATION_2026-09-15.md)
- [UI_BATCH2_FIGMA_HANDOFF_2026-09-19.md](UI_BATCH2_FIGMA_HANDOFF_2026-09-19.md)
- [UI_BATCH2_IMPLEMENTATION_2026-09-19.md](UI_BATCH2_IMPLEMENTATION_2026-09-19.md)

## Verification records

- [CLASS_MENU_FLOW_VERIFICATION.md](CLASS_MENU_FLOW_VERIFICATION.md)
- [LOBBY_UI_VERIFICATION.md](LOBBY_UI_VERIFICATION.md)
- [LOBBY_CLASS_UI_VERIFICATION.md](LOBBY_CLASS_UI_VERIFICATION.md)
- [DISCORD_BUGFIX_VERIFICATION.md](DISCORD_BUGFIX_VERIFICATION.md)

## QA

- [qa/2026-10-17-qa-test.md](qa/2026-10-17-qa-test.md) — October 12–13 paid QA test: fix backlog by batch.
- [qa/2026-11-05-release-list.md](qa/2026-11-05-release-list.md) — the human's pre-release list of changes and bugs, with status per item.

## Older plans and specs

Earlier dated plans and specs live in `superpowers/plans/` and
`superpowers/specs/`. New specs go in [specs/](specs/README.md).


## Systems

- [AmbiencePlaylist](systems/AmbiencePlaylist.md)
- [BlueprintSystem](systems/BlueprintSystem.md)
- [TapeSystem](systems/TapeSystem.md)
- [MeteorShowerSystem](systems/MeteorShowerSystem.md)
- [SignalBeaconSystem](systems/SignalBeaconSystem.md)
- [DayNight](systems/DayNight.md)
- [BurrowerSystem](systems/BurrowerSystem.md)
- [NestSystem](systems/NestSystem.md)
- [LavaTubeSystem](systems/LavaTubeSystem.md)
- [BraceletOnboardingSystem](systems/BraceletOnboardingSystem.md)
- [CameraMode](systems/CameraMode.md)
- [DevPanel](systems/DevPanel.md)
- [CampConstructionSystem](systems/CampConstructionSystem.md)
- [CampPresentationSystem](systems/CampPresentationSystem.md)
- [ClassSystem](systems/ClassSystem.md)
- [ConsumableSpawner](systems/ConsumableSpawner.md)
- [CraftingFlowSystem](systems/CraftingFlowSystem.md)
- [FabricatorMenu](systems/FabricatorMenu.md)
- [FieldItemSystem](systems/FieldItemSystem.md)
- [CraftingSystem](systems/CraftingSystem.md)
- [DayCycle](systems/DayCycle.md)
- [EnemyProjectileSystem](systems/EnemyProjectileSystem.md)
- [EnemySystem](systems/EnemySystem.md)
- [FirstContactPreludeSystem](systems/FirstContactPreludeSystem.md)
- [FlatGroundWriter](systems/FlatGroundWriter.md)
- [FogOfWarSystem](systems/FogOfWarSystem.md)
- [FoundationUIController](systems/FoundationUIController.md)
- [GrinderSystem](systems/GrinderSystem.md)
- [GroundToolSpawner](systems/GroundToolSpawner.md)
- [HelmetPresentation](systems/HelmetPresentation.md)
- [HUDController](systems/HUDController.md)
- [HungerSystem](systems/HungerSystem.md)
- [IndexSystem](systems/IndexSystem.md)
- [LeaderboardSystem](systems/LeaderboardSystem.md)
- [LoadingScreen](systems/LoadingScreen.md)
- [LoadoutSystem](systems/LoadoutSystem.md)
- [LobbyBestDayTagController](systems/LobbyBestDayTagController.md)
- [LobbyClassShopSystem](systems/LobbyClassShopSystem.md)
- [LobbyDailyRewardSystem](systems/LobbyDailyRewardSystem.md)
- [LobbyFoundationUIController](systems/LobbyFoundationUIController.md)
- [LobbyHUDController](systems/LobbyHUDController.md)
- [LobbyPartyQueueSystem](systems/LobbyPartyQueueSystem.md)
- [LobbyPlayerDataSystem](systems/LobbyPlayerDataSystem.md)
- [LobbyPlayerListController](systems/LobbyPlayerListController.md)
- [LobbyPlaylistController](systems/LobbyPlaylistController.md)
- [LobbyQuestSystem](systems/LobbyQuestSystem.md)
- [LobbyShopSystem](systems/LobbyShopSystem.md)
- [LobbyRejoinSystem](systems/LobbyRejoinSystem.md)
- [LobbySettings](systems/LobbySettings.md)
- [LobbyRuntime](systems/LobbyRuntime.md)
- [LobbySprintSystem](systems/LobbySprintSystem.md)
- [LobbyTutorialStatusSystem](systems/LobbyTutorialStatusSystem.md)
- [LootCacheSystem](systems/LootCacheSystem.md)
- [LowGravitySystem](systems/LowGravitySystem.md)
- [MapGenerationSystem](systems/MapGenerationSystem.md)
- [MapRevealSystem](systems/MapRevealSystem.md)
- [MeleeSystem](systems/MeleeSystem.md)
- [MiningSystem](systems/MiningSystem.md)
- [OnboardingAnalyticsSystem](systems/OnboardingAnalyticsSystem.md)
- [OpeningCoalSystem](systems/OpeningCoalSystem.md)
- [OreSpawner](systems/OreSpawner.md)
- [OutcropSystem](systems/OutcropSystem.md)
- [Oxygen](systems/Oxygen.md)
- [PlayerAnimationController](systems/PlayerAnimationController.md)
- [PlayerAppearanceSystem](systems/PlayerAppearanceSystem.md)
- [PlayerDataSystem](systems/PlayerDataSystem.md)
- [PlayerLifeSystem](systems/PlayerLifeSystem.md)
- [POIEncounterSystem](systems/POIEncounterSystem.md)
- [POILootSystem](systems/POILootSystem.md)
- [RaidDirector](systems/RaidDirector.md)
- [RaidCutsceneSystem](systems/RaidCutsceneSystem.md)
- [RematchSystem](systems/RematchSystem.md)
- [RangedWeaponSystem](systems/RangedWeaponSystem.md)
- [RescueSystem](systems/RescueSystem.md)
- [RunAnalyticsSystem and GameAnalytics](systems/RunAnalyticsSystem.md)
- [RunCurrencySystem](systems/RunCurrencySystem.md)
- [RunIntro](systems/RunIntro.md)
- [RunOpeningSystem](systems/RunOpeningSystem.md)
- [RunReturnSystem](systems/RunReturnSystem.md)
- [RunSessionSystem](systems/RunSessionSystem.md)
- [RunSettlementSystem](systems/RunSettlementSystem.md)
- [RunState](systems/RunState.md)
- [SackSystem](systems/SackSystem.md)
- [ScreenEdgeController](systems/ScreenEdgeController.md)
- [ShieldGenerator](systems/ShieldGenerator.md)
- [SoundCues and EffectPool](systems/SoundCues.md)
- [SprintSystem](systems/SprintSystem.md)
- [StarterOreSystem](systems/StarterOreSystem.md)
- [StartingWorldItemSpawner](systems/StartingWorldItemSpawner.md)
- [StudioDebugHook](systems/StudioDebugHook.md)
- [TutorialProgressSystem](systems/TutorialProgressSystem.md)
- [UpgradeSystem](systems/UpgradeSystem.md)
- [VFXEmit](systems/VFXEmit.md)
- [WorldItemSystem](systems/WorldItemSystem.md)
- [WorldLightingSystem](systems/WorldLightingSystem.md)
