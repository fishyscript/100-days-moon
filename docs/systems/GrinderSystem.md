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

## Capture zone: ore near the grinder goes in (2026-11-22)

Asked (human, playtest 2026-11-22): "make it so that all ores that are near the grinder go into it
automatically, since the stuff is coming out of the bracelet and landing on top of the grinder and
not getting detected." Spec: [playtest-2026-11-22-features](../specs/playtest-2026-11-22-features.md)
part 1, approved as written.

- **Cause.** A claim needed overlap with the tray box (`VisualHitbox`, about 4.0 × 2.2 × 1.85 over
  the tray floor). A bracelet drop is aimed into the tray only when its line crosses the tray's
  front face (`WorldItemSystem.ResolveDropPosition`); from the sides, the back or a diagonal it was
  set on the roller housing's roof. Studio (2026-11-22, live map): drops from 3 and 5 studs on the
  left, right, back and front-left diagonal all landed at y 37.3, above the 37.1 roof, outside
  the tray.
- **Zone.** At Init, after the tray is measured, `GrinderIntakeRules.ResolveCaptureZone` grows the
  grinder's rest bounding box by `CRAFTING.GRINDER.CAPTURE_ZONE` (`MARGIN_STUDS` 3 on each
  horizontal side, `HEIGHT_ABOVE_STUDS` 4, `DEPTH_BELOW_STUDS` 1). It is fixed; the shake and
  power-loss pivots return the model to the same rest pose. Init warns if the PrimaryPart is
  tilted. Read-only getter: `GrinderSystem.GetCaptureZone()`.
- **Paths.** The 0.1 s scan queries the zone (and passes the overlap as confirmed); a touch on the
  machine and a release anywhere in the zone claim through the same `tryClaimItem`. The tray's
  front-face drag assist is unchanged and still the only path that takes a piece out of a hand.
- **Unchanged rules.** Grindable items only, power on, machines built, a living contributor, and
  the exclusive world-item lock (which refuses anything carried, stored or reserved). One credit
  per piece in `finishProcess`.
- **Power loss** now keeps each released piece's contributor (was cleared), so the scan takes it
  again for the same player when power returns; a departed player clears it (full review,
  2026-11-22).
- **Layout (Studio, 2026-11-22, level 1):** the zone's bounds and the fuel intake's are 12.4 studs
  apart; the zone's corner reaches toward the fabricator, which holds no ore.
- **Checks:** `run-grinder-tests.mjs` (17 zone geometry, 14 zone claim cases: roof, outside,
  carried, no contributor, non-grindable, one credit, release, scan; power loss keeps the
  contributor). Studio: a mined Coal Chunk moved onto the roof was claimed in 0.11 s, snapped
  into the tray, ground in 2 s and credited +2 Coal once; all 15 resolved bracelet drop spots
  around the grinder fell inside the zone.
- **Review:** full (default model), nothing blocking. Fixed: power loss kept the contributor, the
  scan's double query, the tilt warning. The fixes had no second review (small, test-backed).
- **(verify):** the fuel intake grows with each level's generator model; its overlap with the zone
  at level 5 wasn't measured. Overlap couldn't pay twice (the lock), but would make the owner of an
  overlapping piece depend on which scan runs first. Also whether any opening rock sits within
  3 studs of the grinder (then its coal would grind without being carried), and a real bracelet
  drop on a phone.
