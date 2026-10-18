# RescueSystem

## Purpose

Owns astronaut spawning, validated rescue, ragdoll transport/storage, shield delivery/recovery, party rewards and delivered crew patrols. See [world socket contract](../MAP_GENERATION.md), [MapGenerationSystem](MapGenerationSystem.md) and [item model workflow](../ITEM_MODELS.md). Source: [RescueSystem](../../src/server/Systems/RescueSystem.luau).

## Code

- [RescueSystem](../../src/server/Systems/RescueSystem.luau) validates tagged astronaut markers and their required level, registers `RescuePlacement`, obtains the template through [AstronautFactory](../../src/server/Modules/AstronautFactory.luau), and uses [RagdollUtility](../../src/server/Modules/RagdollUtility.luau) for transport/recovery. Astronauts register as external world items and use the sack restorer for kind `Astronaut`.
- [RescueUIController](../../src/client/Controllers/RescueUIController.luau) gives `RescuePrompt` a custom BillboardGui hold interface and restyles `RescueSpeech`. [AstronautController](../../src/client/Controllers/AstronautController.luau) shows `CREW UPDATE` feedback and layers bounded head tracking onto delivered, tagged astronauts.
- Delivered crew pathfinding stays within the active shield. The server caps concurrent walkers, retries paths, times out waypoints and stops walkers when the run/shield is inactive. Source: [RescueSystem](../../src/server/Systems/RescueSystem.luau).

## Remotes and data

Rescue starts through server `ProximityPrompt.Triggered` / `TryRescue`. The server checks `Stranded` state, `RunState.CanPlayerAct`, generator level, band readiness, workspace ancestry, root distance and server line of sight. A failed ragdoll/carryable registration restores stranded state. Source: [RescueSystem](../../src/server/Systems/RescueSystem.luau).

States include `Stranded`, `Ragdolled`, `Stored`, `Recovering` and `Delivered`. Transport registers `{kind = Astronaut, astronautId}` through `WorldItemSystem`; stored models are parked outside Workspace. Delivery requires an active run and active shield containment, rechecks after confirm/recovery delays, and rolls back to transport on failure. Success increments `Workspace.RescuedAstronautCount`, switches carryable/rescued tags, makes the crew member invulnerable and calls `RunCurrencySystem.AwardParty`. This module keeps runtime records; currency/storage persistence belongs to their consuming systems. Source: [RescueSystem](../../src/server/Systems/RescueSystem.luau).

[Network](../../src/shared/Modules/Network.luau) defines server-to-client `RescueFeedback {code:uint8, message:string}`. [AstronautController](../../src/client/Controllers/AstronautController.luau) treats Rescued/Stored/Delivered as success and also handles sack-full feedback. Neither rescue client controller sends a custom rescue request packet.

## Config

`GameConfig.RESCUE` supplies counts (currently ten), prompt hold/range/tolerance, carry clearance, delivery timing, reward (currently 25 Stardust), invulnerability, patrol/path limits, animations, audio/particles/speech, feedback and client `HEAD_TRACK_*` settings. Server validation remains active even though `PROMPT_REQUIRES_LINE_OF_SIGHT` is false for prompt presentation. Client styling additionally uses `MoonUIConfig`, `MoonPresentation` and `HUD.LUNAR_STYLE.ASSETS.DIAL_FILL`. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [server](../../src/server/Systems/RescueSystem.luau), [prompt UI](../../src/client/Controllers/RescueUIController.luau), [astronaut client](../../src/client/Controllers/AstronautController.luau).

## Known issues

- Init errors if the tagged marker count differs from `RESCUE.SPAWN_COUNT`; marker/profile changes must stay aligned. Source: [registerAstronautSpawns](../../src/server/Systems/RescueSystem.luau).
- (verify) Touch hold prompts, storage/release, shield power loss during recovery, pathfinding and head layering need a fresh Play pass. This note does not establish live asset, animation or physics correctness.
- The delivery message is `RESCUE.MESSAGE_DELIVERED` formatted with `RESCUE.REWARD_STARDUST` and reads `ASTRONAUT RESCUED! +25 COINS`; Coins is the visible currency name, save fields keep StarDust ([RescueSystem](../../src/server/Systems/RescueSystem.luau), commit `358a219`).

