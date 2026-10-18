# CraftingFlowSystem

## Purpose

Owns the exclusive fabricator session, server character anchoring and cleanup, and client camera/UI transitions between recipe browsing and output interaction. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau)

## Code

- Server: [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau).
- Client: [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau), cooperating with [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), and [InteractionController.luau](../../src/client/Controllers/InteractionController.luau).
- Shared: [Network.luau](../../src/shared/Modules/Network.luau), [CraftingOutputRules.luau](../../src/shared/Modules/CraftingOutputRules.luau), [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).
- Related: [CraftingSystem](CraftingSystem.md), [crafting design](../DESIGN.md#crafting).

## Remotes and data

An authored ProximityPrompt starts the session after checks for action permission, exclusive ownership, power/readiness, reentry cooldown, living character, valid markers, and prompt distance plus tolerance. The root is anchored; finishing restores its prior anchoring and clears the configured active attribute. Death, leaving the run, cinematics, power loss, and player removal close sessions. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau)

Handles `CraftingSessionRequest` only for Exit and `CraftingRequest` after request cooldown and operator/session checks; sends `CraftingResult`. Sessions and timestamps are in-memory, with no direct persistent save. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [Network.luau](../../src/shared/Modules/Network.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING` authored paths, active/presentation/output attributes, `ENTRY_DISTANCE_TOLERANCE_STUDS`, `ENTRY_KEY_CODE`, `REENTRY_COOLDOWN_SECONDS`, `CRAFT_REQUEST_COOLDOWN_SECONDS`, `NOTIFICATION`, camera/exit/parallax/touch settings. Other client reads include `HUD.SCREEN_EFFECT`, `HUD.CROSSHAIR_OVERLAY.SCREEN_GUI_NAME`, `WORLD_ITEMS.INFO`, and `FOUNDATION.HUD.SCREEN_GUI_NAME`; server readiness uses `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`. [Server reads](../../src/server/Systems/CraftingFlowSystem.luau), [client reads](../../src/client/Controllers/CraftingFlowController.luau)

## Known issues

- (verify) Confirm the authored console prompt and both camera targets resolve, and touch Exit/output controls restore normal input after a cinematic or power loss. [CraftingFlowSystem.luau](../../src/server/Systems/CraftingFlowSystem.luau), [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau)
- The fabricator prompt reads `FABRICATOR` / `CRAFT GEAR` (`PROMPT_OBJECT_TEXT` / `PROMPT_ACTION_TEXT` in its GameConfig section) (QA I06, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
- The fabricator prompt's object text lists non-zero shared refined totals (`FABRICATOR · COAL 3 · IRON 1`), observing one player's mirrored `CraftingMaterial_*` attributes and reading the authoritative counts (QA I05, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).
