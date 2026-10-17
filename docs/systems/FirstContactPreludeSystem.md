# FirstContactPreludeSystem

## Purpose

Schedules the first-contact screech, radio interference and distant silhouette before the opening raid warning. It publishes a server-timed presentation event stream; it does not spawn combat enemies or decide the shared opening phase. [Server](../../src/server/Systems/FirstContactPreludeSystem.luau). Related: [RaidDirector](RaidDirector.md), [opening combat QA](../OnboardingCombatQA.md).

## Code

- [FirstContactPreludeSystem.luau](../../src/server/Systems/FirstContactPreludeSystem.luau) subscribes to `RunOpeningSystem.OnFirstContactScheduled`, projects a silhouette target toward the opening raid approach, chooses a radio anchor, and invalidates pending schedules when the run ends.
- [FirstContactPresentationController.luau](../../src/client/Controllers/FirstContactPresentationController.luau) consumes revisions, plays spatial audio/interference and builds a temporary local silhouette. It also offers the optional shield-restoration focus when the configured generator startup attribute changes and tutorial camera conditions allow it.
- [FirstContactPresentationRules.luau](../../src/shared/Modules/FirstContactPresentationRules.luau) accepts events only in active/complete prelude state within the configured age limit. Camera focus and postprocessing are delegated to existing CameraMode/HelmetPostProcessing controllers at the [presentation call sites](../../src/client/Controllers/FirstContactPresentationController.luau).

## Remotes and data

- No request packet or datastore is registered. Workspace attributes carry prelude state, event ID/time/target and event revision. The server writes payload before revision; the client defers revision handling, retries on valid state arrival and consumes stale revisions without replaying them. [Producer](../../src/server/Systems/FirstContactPreludeSystem.luau), [consumer](../../src/client/Controllers/FirstContactPresentationController.luau).
- Schedule/event revisions are run-local cancellation/commit markers. Missing raid approach or radio artwork falls back to shield center; silhouette ground projection uses a server raycast excluding current player characters. [Server](../../src/server/Systems/FirstContactPreludeSystem.luau).

## Config

- Direct server reads are `GameConfig.RAIDS.FIRST_CONTACT`: `EVENTS`, `STUDIO_FAST_MODE.EVENTS`, prelude lead validation, schedule poll, silhouette distance/ground offset, ground ray dimensions, stale-event validation and attribute/state names; radio lookup uses `ONBOARDING_SET_NAME`, `RADIO_ANCHOR_NAME` and `RAIDS.GAME_MAP_NAME`. Fast mode is gated by `STUDIO_TEST.ATTRIBUTE_NAME` in Studio. [Consumer](../../src/server/Systems/FirstContactPreludeSystem.luau), [definitions](../../src/shared/Config/GameConfig.luau).
- Normal event offsets are screech 10 seconds, radio 5 seconds and silhouette 1 second before warning. The server validates exactly three events with distinct IDs, descending offsets and known target kinds. [Schedule](../../src/shared/Config/GameConfig.luau), [validation](../../src/server/Systems/FirstContactPreludeSystem.luau).
- Client reads include `RAIDS.FIRST_CONTACT.PRESENTATION`, `AUDIO.ONBOARDING_V2` cue definitions, `FOUNDATION.TUTORIAL` client attributes, `ONBOARDING_CAMP.SHIELD_FOCUS_NAME`, and `GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME`. [Presentation controller](../../src/client/Controllers/FirstContactPresentationController.luau).

## Known issues

- (verify) Check cue asset permissions/volume, silhouette terrain placement and replication ordering in normal and Studio-fast opening sequences. Missing audio IDs warn; the silhouette and audio are presentation only. [Client](../../src/client/Controllers/FirstContactPresentationController.luau).
- (verify) Confirm the optional restoration focus's legacy tutorial attribute conditions match the current opening experience. This controller still reads automatic-entry/status/replay guidance attributes; the shared opening owner is a separate system. [Camera gate](../../src/client/Controllers/FirstContactPresentationController.luau).
