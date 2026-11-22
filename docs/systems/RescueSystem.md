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

`GameConfig.RESCUE` supplies counts (seven since 2026-11-14; was ten), prompt hold/range/tolerance, carry clearance, delivery timing, reward (15 Stardust since the 2026-11-22 economy rebalance; was 25), invulnerability, patrol/path limits, animations, audio/particles/speech, feedback and client `HEAD_TRACK_*` settings. Server validation remains active even though `PROMPT_REQUIRES_LINE_OF_SIGHT` is false for prompt presentation. Client styling uses `HUDConfig.RESCUE_PROMPT` and `HUD.LUNAR_STYLE.ASSETS.DIAL_FILL` (the white HUD prompt since 2026-11-15; see below). Sources: [GameConfig](../../src/shared/Config/GameConfig.luau), [server](../../src/server/Systems/RescueSystem.luau), [prompt UI](../../src/client/Controllers/RescueUIController.luau), [astronaut client](../../src/client/Controllers/AstronautController.luau).

## Known issues

- Init errors if the tagged marker count differs from `RESCUE.SPAWN_COUNT`; marker/profile changes must stay aligned. Source: [registerAstronautSpawns](../../src/server/Systems/RescueSystem.luau).
- (verify) Touch hold prompts, storage/release, shield power loss during recovery, pathfinding and head layering need a fresh Play pass. This note does not establish live asset, animation or physics correctness.
- The delivery message is `RESCUE.MESSAGE_DELIVERED` formatted with `RESCUE.REWARD_STARDUST` and reads `ASTRONAUT RESCUED! +15 COINS` (+25 before the 2026-11-22 economy rebalance); Coins is the visible currency name, save fields keep StarDust ([RescueSystem](../../src/server/Systems/RescueSystem.luau), commit `358a219`).

## Seven astronauts and the tutorial astronaut (2026-11-14)

From the approved [astronaut-tutorial-and-raid-warning](../specs/astronaut-tutorial-and-raid-warning.md) (chat, 2026-11-14: "1 in level 2, 2 in level 3, and then 4 in
level 4", "yes down to 7").

- **Counts:** `RESCUE.SPAWN_COUNT = MAX_DELIVERED = 7`, one per site. The POI catalog and
  site choice are in [MapGenerationSystem](MapGenerationSystem.md).
- **The tutorial astronaut:** when the level 2 content publishes, `findTutorialMarker` picks
  the `RESCUE.TUTORIAL_REQUIRED_GENERATOR_LEVEL` marker nearest `ShieldGenerator.GetShieldCenter()`
  (ties by name). `spawnAstronaut(..., tutorial = true)`:
  - sets the model attribute `RESCUE.TUTORIAL_ATTRIBUTE_NAME`;
  - sets `ModelStreamingMode = Persistent`, so a far client still has it;
  - publishes its id in Workspace `RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME`, cleared at Init;
  - its delivery sets Workspace `RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME`, which the
    lesson and the lessons-done check use.

  The Day 1 rescue lesson reads these
  ([FoundationUIController](FoundationUIController.md#rescue-lesson-and-raid-warning-2026-11-14)).
- **Rescue prompt:** unchanged. A new white-style frame is deferred to the fabricator UI
  remake ([fabricator-menu-v3](../specs/fabricator-menu-v3.md)).
- **Studio (2026-11-14):** 7 astronauts. CrashedCargoLander_03 at level 2 (171 studs) is
  tagged and Persistent; the drill sites are at 316 and 388 studs, and the rover wrecks are
  between 583 and 764.
- **(verify)** A real Rescue hold: the client's prompt didn't show in the locked Studio
  session.
- **Known limit:** `findTutorialMarker` uses the shield centre while placement uses the
  manifest centre. They agree today because level 2 has one astronaut.

## White HUD prompt (2026-11-15)

From the approved [fabricator v3 Figma draft](../specs/fabricator-menu-v3.md#figma-draft-2026-11-15),
which took over the 2026-11-14 request to replace the old blue Moon card. A Claude subagent built it
in the fabricator v3 session. Presentation only: holds, inputs and server checks are unchanged.
- **Card:** `MoonRescuePrompt` (300 x 96 px) is now the HUD item-tag card: black at transparency 0.4,
  corner 10, a thin white edge.
- **Hold ring:** a white track and a green hold fill (the same two-half sweep and ring image), with
  a light key cap in the middle: `E`, a round gamepad button, or a `TAP` pill on touch.
- **Text:**
  - Title ("Rescue") and Detail ("Stranded Astronaut") are the prompt text in Title Case, with the
    HUD brush line between them.
  - Status reads "Hold to Rescue", then "Rescuing…" with a green dot.
- **Speech card:** `RescueSpeech` uses the same card surface, with white Inter Semi Bold text.
- **Names kept:** `RescueCard`, `HoldProgress`, `InputGlyph`, `Title`, `Detail`, `Status`.
- **Config:** every size, colour and line of copy is in `HUDConfig.RESCUE_PROMPT`
  ([HUDConfig](../../src/shared/Config/HUDConfig.luau)).
- **Tests:** [rescue-prompt-tests](../../tools/hud/rescue-prompt-tests.luau), run by
  `node tools/hud/run-rescue-prompt-tests.mjs` (85 assertions):
  - the look for each input;
  - the hold tween and the ring sweep;
  - release, and touch and mouse holds;
  - cleanup, and the speech card.
- **Not checked in Studio:** prompts never show on a locked Studio screen (see
  [StudioDebugHook](StudioDebugHook.md#openfabricator-2026-11-15)), so the card hasn't been seen on a
  device yet (verify), and neither has the width of the touch pill.

## Scanner targets (2026-11-17)

`GetStrandedPositions()` returns where every astronaut who can be rescued now is waiting: still
`Stranded`, at a site the generator level has opened. The Scanner uses it
([FieldItemSystem](FieldItemSystem.md)).
[RescueSystem.luau](../../src/server/Systems/RescueSystem.luau)
