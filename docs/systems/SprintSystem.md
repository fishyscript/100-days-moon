# SprintSystem

## Touch presentation (2026-10-18)

The Game Sprint button now uses the artist's shared touch template with a Sprint
icon and label. Available is Ready, active sprint is green On, and zero hunger is
NotReady. Visibility, touch toggle, Shift handling and `SprintRequest` remain in
the existing controller. Lobby Sprint retains its original asset/config.
Sources: [SprintController](../../src/client/Controllers/SprintController.luau),
[VisualSystem](../../src/client/UI/VisualSystem.luau),
[HUDConfig](../../src/shared/Config/HUDConfig.luau),
[approved spec](../specs/touch-action-buttons.md).
Offline state/packet checks are in [the touch report](../qa/touch-action-buttons-2026-10-18.md);
phone/tablet appearance and tap feel remain (verify).

## Purpose

Owns server sprint intent, authoritative WalkSpeed and the replicated `IsSprinting` state. The client requests intent with Shift or a touch toggle; hunger and the server's character checks decide whether it activates. [Server](../../src/server/Systems/SprintSystem.luau), [client](../../src/client/Controllers/SprintController.luau). Related: [player animation](PlayerAnimationController.md), [raid cinematic locks](RaidUFOPresentationSystem.md).

## Code

- [SprintSystem.luau](../../src/server/Systems/SprintSystem.luau) exposes `SetSprintIntent`, binds the current Humanoid, reapplies expected speed on relevant changes, and clears intent on death, crafting and non-active run transitions.
- [SprintController.luau](../../src/client/Controllers/SprintController.luau) creates the mobile action above Jump, binds held LeftShift, sends disable on focus loss and reflects server state in the button.
- [ExpeditionClassState.luau](../../src/server/Modules/ExpeditionClassState.luau) supplies the movement multiplier through `GetModifier`; [HungerSystem.luau](../../src/server/Systems/HungerSystem.luau) supplies `CanSprint`. [Call sites](../../src/server/Systems/SprintSystem.luau).

## Remotes and data

- `SprintRequest {enabled: boolean}` is defined by [Network.luau](../../src/shared/Modules/Network.luau). The server rate-limits incoming requests and throttles enable requests; disables clear intent immediately. Enabling requires a tracked live Humanoid and `HungerSystem.CanSprint`. [Handler](../../src/server/Systems/SprintSystem.luau).
- Server state is run-local: intent, active state, request windows and character connections. `IsSprinting` mirrors activity; WalkSpeed is base walk/sprint speed times the expedition class movement multiplier. [Implementation](../../src/server/Systems/SprintSystem.luau).
- The client only shows/permits its action during an active run with a living player and no crafting/presentation lock, and requires positive replicated Hunger. Those checks improve presentation; the server owns activation. [Client](../../src/client/Controllers/SprintController.luau).

## Config

- [GameConfig.SPRINT](../../src/shared/Config/GameConfig.luau): `WALK_SPEED` (10), `SPRINT_SPEED` (24), `REQUEST_COOLDOWN_SECONDS` (0.1), plus validated movement/detection thresholds. Request windows use `NETWORK.REQUEST_WINDOW_SECONDS` / `MAX_REQUESTS_PER_SECOND`; class and crafting attribute names also come from GameConfig. [Server reads](../../src/server/Systems/SprintSystem.luau).
- The client reads `MOBILE_ACTION_BUTTONS.SPRINT_IMAGE` and crafting lock names; its shared VisualSystem handles mobile button layout. [Client](../../src/client/Controllers/SprintController.luau).

## Known issues

- (verify) Check touch toggle, held Shift, focus loss, zero hunger, crafting exit and cinematic return together. The cinematic movement system explicitly clears sprint intent before anchoring. [Sprint client](../../src/client/Controllers/SprintController.luau), [cinematic movement](../../src/server/Systems/RaidCinematicMovementSystem.luau).
