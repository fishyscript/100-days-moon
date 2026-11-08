# GrinderSystem

## Purpose

Claims grindable world items at the camp grinder, queues processing, and credits the shared crafting-material pool before destroying successfully processed inputs. Power loss releases active and queued inputs. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau)

## Code

- Server: [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau), [CraftingSystem.luau](../../src/server/Systems/CraftingSystem.luau), and [WorldItemSystem.luau](../../src/server/Systems/WorldItemSystem.luau).
- Shared: [GrinderIntakeRules.luau](../../src/shared/Modules/GrinderIntakeRules.luau) supplies intake geometry; [CraftingCatalog.luau](../../src/shared/Modules/CraftingCatalog.luau) resolves materials.
- Client item handling is grouped in [WorldItemSystem](WorldItemSystem.md); there is no dedicated grinder controller.
- Related: [mining design](../DESIGN.md#mining), [crafting balance](../CRAFTING_BALANCE.md).

## Remotes and data

`GetCaptureCFrame(): (CFrame?, Vector3?)` reads the current visual capture box
(`VisualHitbox` CFrame and Size), returning nil before initialization or after
removal. Its local -Z face is the tray's open front. It changes no state and is
ungated, like the generator intake getter. [StudioDebugHook](StudioDebugHook.md)
uses it to stand a carrier in front of that face and as an ordinary carry
target; all claims and processing remain inside the grinder. Sources:
[GrinderSystem](../../src/server/Systems/GrinderSystem.luau),
[GrinderIntakeRules](../../src/shared/Modules/GrinderIntakeRules.luau).

No grinder packet listener: input arrives through touch, overlap scans, and WorldItemSystem release/drag callbacks. Claims check power, machine readiness, item definition, capture geometry, contributor resolution, and an exclusive world-item lock. `GrinderContributorUserId` is configured on the claimed input. Processing credits materials through `CraftingSystem.AddMaterial`; failure restores/unlocks the item. Successful inputs receive `OpeningCoalProcessed` before destruction. Queue state is local to the server. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CRAFTING.GRINDER` (`ITEMS`, model/hitbox/collision/tray names, intake dimensions, sound, contributor attribute, scan interval, processing/shake settings), `CRAFTING.GAME_MAP_NAME`, `CRAFTING.CRAFT_AREA_NAME`, `MINING.RESOURCE_ORDER`, `MINING.RESOURCES`, and `RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE`. [Reads](../../src/server/Systems/GrinderSystem.luau)

## Known issues

- (verify) Check the authored tray/collision geometry and shared generator/grinder intake boundary in Studio; source contains geometry-dependent claiming and release paths. [GrinderSystem.luau](../../src/server/Systems/GrinderSystem.luau), [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau)
- The grinder takes dropped items and has no ProximityPrompt, so players see no station name. The configured `PROMPT_OBJECT_TEXT` / `PROMPT_ACTION_TEXT` only apply if an authored prompt is added. A visible label needs the UI artist (QA I06, [qa/2026-10-17-qa-test.md](../qa/2026-10-17-qa-test.md)).

## Carried coal no longer snaps back (2026-11-08)

Asked in chat: "sometimes the grinder didn't detect the coal pieces ... when you carry a
part and then let go of it later, when it touches the ground it teleports back to where
you first picked it up."

- **Cause, main:** a server-side carry freeze in
  [WorldItemSystem](../../src/server/Systems/WorldItemSystem.luau).
  - `resolveDragClearance` swept each update from the item's last clear pose. If
    anything blocked that path, the server item stayed at its pickup pose while the
    client kept drawing it carried: a neighbouring coal piece, a teammate's character,
    or terrain closer than 0.1 studs.
  - On release it dropped there, so it never reached the grinder's capture box.
- **Fix, main:**
  - The clearance checks now ignore every player character, since a carried item can't
    collide anyway.
  - A blocked or short result falls back to
    `WorldItemPlacementRules.ResolveCarrierPath`. That accepts the requested pose, or
    one lifted at most `DRAG_RECOVERY_LIFT_STUDS`, when it's free and a box sweep from
    the carrier's `HumanoidRootPart` to it is clear.
  - It only runs when the carry is fully stuck (`resolved == lastClear`), and only if a
    solid-only ray from the stuck item to the carrier is clear (world items and
    characters ignored). The root is client-owned, so a noclipped character on the far
    side of a wall can't pull an item through it. A reviewer found that hole, and the
    `noclip` case in `run-terrain-clearance-tests.mjs` covers it: it fails with the
    guard removed.
  - The root-to-item ray clamp in `UpdateDrag` still stops walls.
- **Cause, second (opening coal only):** [OpeningCoalSystem](OpeningCoalSystem.md)
  counted any solid part overhead as ground, such as the grinder hood. Coal waiting
  under it read as buried and was respawned at its drop point. That check now uses a
  Terrain-only ray.
- **Tests:** placement (27), terrain clearance (18), drag acceptance (286), item
  protection (25) and first grab (15) all pass. They include new carrier-path and
  grounded-carry cases.
- **Studio (2026-11-08):** a live check wasn't possible here. A grab sent from a
  command-bar harness was accepted, then cancelled by the real client within about
  40 ms, because the client didn't start it. Locked-screen Studio can't make a real
  mouse grab. **(verify)** By hand with 2 clients: carry coal through a spill and past
  each other into the grinder.
