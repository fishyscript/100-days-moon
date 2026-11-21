# LavaTubeSystem

## Purpose

The Lava Tube's contents, phase 2 step 5 of [exploration-phase-2](../specs/exploration-phase-2.md),
built 2026-11-20 by a Claude subagent. The site itself (placement, placeholder, sockets) is step 3
([MapGenerationSystem](MapGenerationSystem.md#the-lava-tube-and-the-alien-nest-2026-11-20)).
- One tube per run, in the level-3 ring, a walk-in rock tunnel about 54 studs deep.
- **Ore pocket:** six Small rocks in its end chamber, three Veridite and three Bismuth. One of them
  always hides a Burrower while the Nest lives.
- **Cache:** an Expedition cache at `Loot_01`.
- **Air pocket:** a vent at the far end refills a player's oxygen to full, once per player per run.

It exists only with `ExplorationPhase2Config.SITES_ENABLED` (**false**). With the flag off there is
no tube in the world, so `LavaTubeSystem` binds nothing and its loop never starts. Sources:
[LavaTubeSystem](../../src/server/Systems/LavaTubeSystem.luau),
[LavaTubeRules](../../src/shared/Modules/LavaTubeRules.luau),
[LavaTubeConfig](../../src/shared/Config/LavaTubeConfig.luau) (`GameConfig.LAVA_TUBE`),
[LavaTubeVentController](../../src/client/Controllers/LavaTubeVentController.luau),
[LavaTubeCameraController](../../src/client/Controllers/LavaTubeCameraController.luau).

## How it works

- **Binding:** at `Init` (priority 94) it looks in `Workspace.GameMap.Generated.POIs` for the Model
  whose `POIId` is `LavaTube` (the lowest `POIInstanceId` if there were several). It reads the
  `AirPocket` and `Ore_01..06` sockets from `Sockets.GameplaySockets`. Source: `bindSite` in
  [LavaTubeSystem](../../src/server/Systems/LavaTubeSystem.luau).
- **Ore pocket:**
  - The six rocks are registered at runtime with `OreSpawner.RegisterSiteDeposits`, a new `"Site"`
    placement mode, at the sockets' positions and facing. Their NodeIds are
    `LavaTube/<POIInstanceId>/<socket>`, and they carry a `SiteId` attribute. They open with the
    site's level like any other ore, and mining, infinite-mode resupply and meteor keep-outs treat
    them as ordinary deposits. Source: [OreSpawner](OreSpawner.md#site-deposits-2026-11-20).
  - **Not in the world manifest:** the manifest path can't express sockets inside a site (the
    validator only accepts chamber deposits at carved cave sockets, rejects resources inside a
    site's footprint plus 12 studs, and enforces 12-stud spacing; the pocket's rocks are about 4–5
    studs apart). So the world is byte-identical with the flag on or off. Source: the subagent's
    report, checked against `tmp/step5-world/`.
  - **Ore per socket** is config (`ORE_POCKET.DEPOSITS`): Veridite on the right wall (`Ore_01..03`),
    Bismuth on the left (`Ore_04..06`), all `Small`. Six Standard rocks don't fit beside the cache
    and the vent; Small ones leave a 6.8-stud walkway.
  - **The pinned rock:** `BurrowerSystem.SetPocketRocks` picks one of the six by the world seed
    (`BurrowerRules.PickPinnedRock`). It is marked when it rolls, outside `MAX_OCCUPIED`, and the
    other five never roll. See [BurrowerSystem](BurrowerSystem.md#the-lava-tubes-pinned-rock-2026-11-20).
- **Cache:** the `LavaTube` content profile in `POICatalog` holds `{ "ExpeditionCache" }`, run by
  [POILootSystem](POILootSystem.md) like any site's loot. At level 3 it spawns as a `SupplyCache` on
  the floor at `Loot_01`, with its Open prompt (Studio check).
- **Air pocket:**
  - Every `AIR_POCKET.CHECK_INTERVAL_SECONDS` (0.5), once the run is active, the generator has
    reached the site's level and its band is ready, it checks each living run player's root against
    the `AirPocket` socket (3D, `RADIUS_STUDS` 6).
  - **It must also be under the roof:** a ray `ROOF_PROBE_STUDS` (16) straight up from the root has to
    meet the site's `Collision` folder. The radius alone reaches about a stud past the end wall's
    outer face, so a player standing behind the tube would get the refill without going in. Found in
    review.
  - A player inside with a tank that isn't full gets `Oxygen.Refill(player)` (new: sets `Oxygen` to
    `GetMaxOxygen`). A full tank doesn't use it up.
  - Used once per player per run, tracked by `UserId`, so leaving and rejoining doesn't give a
    second refill. Every RunState change clears it.
  - The Player's `LavaTubeAirPocketUsed` attribute turns true. `LavaTubeVentController` then plays
    `oxygen_refill` (`AmbienceConfig.OXYGEN.REFILL_CUE`) and tweens that player's `VentGlow` to a dull
    colour over 0.3 s, then makes it matte. Colour and material only: the server's reveal owns the
    part's transparency. Other players still see it lit.
  - The cue plays only when the local character is within `VENT.CUE_RANGE_STUDS` (12) of the vent.
    The attribute also turns true on a rejoin mid-run, far from the tube, where only the dimming
    should happen. Found in review.
- **Camera:** living players are always in first person (`CameraModeController.applyCameraMode`
  locks it unless the player is spectating), so the roof problem from step 3 affects only a dead
  player's third-person spectator camera.
  - `LavaTubeCameraController` checks every 0.25 s whether the camera is third person and a 16-stud
    ray straight up from its subject meets a tube's `Collision` folder.
  - Only then does it bind a render step after Roblox's camera update. That step casts one ray from
    the focus to the camera against the tube's colliders and pulls the camera 0.6 studs in front of
    any hit. The per-frame cost is one ray while inside, with a comment saying why.
  - It reads only the prefab contract's `Collision` folder, so the real Blender kit needs nothing
    extra as long as its colliders cover the roof and walls.
  - Lowering the zoom wasn't enough (the 10-wide run's walls are inside the minimum zoom of 5), and
    colliding visible parts are refused by `POIAssetRegistry` and would add mesh collision.

## Placeholder changes

In `ExplorationPhase2Config.LAVA_TUBE.PLACEHOLDER`, read by `POIPlaceholderModelFactory`:
- **Ore sockets moved** to fit the real rock colliders (measured from a saved place: Veridite Small
  4.91 x 4.24, Bismuth Small 5.69 x 3.91, Veridite Medium 6.62 x 5.69). At the old spacing, 4 studs
  apart and 2 from the wall, most would have failed to place. Now `Ore_01..03` at x 6.2,
  z 10.6 / 15.3 / 20.0 and `Ore_04..06` at x -5.9, z 10.3 / 14.4 / 18.5. `LavaTubeRulesTests` checks
  the walls, the gaps, the cache space, the air pocket and the walkway.
- **The mouth:** the lintel, both jambs and a new sill wedge are in the shared shell list, so each
  gets a collider. The sill's collider is a 10 x 1.5 x 3 ramp rising into the tube.
- **Budgets:** 18 visible parts and 15 colliders. `POIPlaceholderLayout.CountBaseParts` used to
  count colliders against the 40-object limit too ("39 of 40" was 17 visible + 11 colliders + 9
  markers + 2). It now counts visible parts and markers only, matching [poi-v4](../assets/poi-v4.md),
  which budgets colliders separately: the tube is at 29 of 40 objects and 15 of 40 colliders.
- **Cache keep-out:** `POIPlaceholderLayout.GetCacheFloor` follows the cache's drop ray against the
  colliders, and the keep-out now starts at that floor (the tube's floor at 1, the Nest's pad at 0)
  instead of at `Loot_01`'s height. A collider that would catch the cache above `Loot_01` fails too.

## Studio check (2026-11-20)

Game place, both flags on for the check only, fast mode, solo, seed 104729, code placeholders,
driven from the server:
- **Status at level 3:** `rocks=6/6`, three Veridite and three Bismuth, all Small; `Ore_03` pinned and
  occupied; `cache=Spawned`. `BurrowerStatus`: `occupied=6 pinned=1`, so the pinned rock sits outside
  the six.
- **Geometry:** no rock overlaps a collider; all 15 colliders collide. On this seed the porch's
  Terrain is 0.6–0.7 studs under the floor's top, and the ramp rises into the tube.
- **Walking in:** the character walked from 38 studs out to 5 studs inside with `Humanoid:MoveTo`, at
  walk speed with no hitch at the mouth (the root rose 0.3 studs).
- **Air pocket:** with oxygen at 23 of 45, the first check in range refilled it to 45 and set
  `LavaTubeAirPocketUsed`. Status read `Used`. Walking out and back in with oxygen at 20 gave nothing.
  The client received the attribute.
- **The pinned rock:** walking past it to the vent didn't trigger it. `TriggerBurrower` beside it:
  30 damage, then the Burrower fought in the walkway and bit (15 a bite). During the eruption it
  rose to the roof (y 11.4) and came back down.
- **Console:** no errors or warnings besides the code-placeholder notice.
- **After the review's roof check,** a second run: stood behind the end wall, 5.7–5.8 studs from the
  socket with oxygen at 20, six checks gave nothing; moved inside, the next check refilled it to 45.
  Console: only the map generator's usual warnings.
- **Not seen:** the vent dimming. Studio's locked screen freezes client tweens: a plain test tween
  didn't move either.

## Known issues and open questions

- **The cache's loot (answered 1A, 2026-11-20):** the Expedition cache's Gold Chunk and Lunar MRE
  draws now wait for level 4 (`minimumLevel` in
  [CacheCatalog](../../src/shared/Config/CacheCatalog.luau)), so the tube's level-3 cache can't give
  them and the Index keeps both at level 4 ([LootCacheSystem](LootCacheSystem.md#draws-gated-by-shield-level-2026-11-20)).
  In the Studio check the level-3 cache gave a meal tray, a battery, a protein tin and a Bismuth
  Chunk.
- **The pinned rock is spent once triggered.** Rocks roll once per run, so after its Burrower erupts
  the pocket has none until the next run. If that Burrower digs into another rock, the new mark stays
  pinned, outside `MAX_OCCUPIED` (a review fix).
- **Tight rock clearances:** the rocks clear the walls by about 0.25–0.35 studs, checked against
  footprints measured by hand and written into `LavaTubeRulesTests`, not read from the templates. A
  larger rock model would fail to place (OreSpawner warns and retries). `LavaTubeStatus` shows
  `rocks=6/6` when they all fit.
- **Terrain through the floor (fixed 2026-11-21):** on seed 350273735 three rocks never appeared
  (`rocks=3/6`, still at level 3). Terrain poked a hair above the floor collider and tilted their
  snap. Site rocks now snap past Terrain to the floor
  ([OreSpawner](OreSpawner.md#site-rocks-snap-to-the-floor-not-terrain-2026-11-21)). The same seed
  now reads `rocks=6/6`. The Terrain bumps themselves (up to 0.08 studs above the floor) are still
  there, under the rocks (cosmetic, not looked at).
- **The spectator camera** can be pulled to about half a stud from a teammate's head with a wall
  close behind it, so their body fills the screen (cosmetic, from review).
- **Server-only gates aren't in the offline tests:** the once-per-run record, the roof check, the
  pinned counting and `RegisterSiteDeposits`. The Studio check covered them.
- **With the sites on and `BURROWER.ENABLED` off,** the pocket's rocks exist but none is occupied.
  Turn both flags on together (step 6).
- **The tape:** `TapeLavaTube` since step 6 (below).
- **Not checked:** the vent dimming and the refill cue on screen, a phone, the spectator camera inside
  the tube (needs two clients), a Burrower relocating out of the pocket.

## Debug

`LavaTubeStatus` (read-only, like `NestStatus`): the site, whether it's open, each rock's ore and
stage (`*` where a Burrower waits), the pinned socket, whether the Nest lives, the cache's loot
state, and each player's air-pocket state and distance. `GoToSite:LavaTube` stands the first player
about 12 studs in front of the mouth, facing in. See [StudioDebugHook](StudioDebugHook.md).

## Step 6: tape, analytics and the vent hiss (2026-11-20)

From [exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20).
- **The tape:** the tube's Expedition cache grants `TapeLavaTube` ("Air in the Rock") when opened
  ([TapeSystem](TapeSystem.md#the-phase-2-tapes-2026-11-20)).
- **`AirPocketUsed`** is logged on each refill through
  [RunEventLog](../../src/server/Modules/RunEventLog.luau), against the refilled player. Value: the
  tank's percent before the refill (`LavaTubeRules.PercentOf`). Fields: the day band and party size.
- **The vent hiss:** `LavaTubeVentController` loops `SoundCueConfig.LOOPS.lava_vent_hiss` on each
  `VentGlow` while the vent is revealed (Transparency below 1) and unused by this player, with
  InverseTapered roll-off 4–40 studs (`VENT.HISS_*`). It fades out over 0.6 s when they use the
  pocket and comes back when a new run clears the attribute. A hidden site stays quiet. The loop is
  blank until a take is uploaded, so today nothing plays.
- **Studio check** (both flags on for the check, seed 104729): `OpenCache` at the tube's cache logged
  `TapeFound` for `LavaTube`; standing at the vent with oxygen at about 14 of 45 refilled it and
  logged `AirPocketUsed` value 31 with `1-2,1`. No client errors. The hiss itself wasn't heard (no
  asset yet).

## The authored tube (2026-11-21)

The human's model, repaired and installed by the asset session ([lava-tube](../assets/lava-tube.md)),
merged in 97e352f at the human's request ("continue working through everything else"). No code
changed:
- The POI registry finds `ServerStorage.Assets.POIs.LavaTube_Main` and uses it as the only variant, so
  `LAVA_TUBE.PLACEHOLDER` isn't built with the flag on. Footprint, `Loot_01`, `Ore_01..06` and
  `AirPocket` are unchanged, so world generation and LavaTubeRulesTests hold; only `Entrance_01` moved
  4 studs toward the new mouth.
- `VentGlow` is a Neon MeshPart under `Visuals`; the vent controller finds it by name.
- `MAP_GENERATION.ASSET_SET_VERSION` stays 10: a model replacing its placeholder with the same
  footprint and sockets doesn't change the world's layout (the Crashed Probe's model went in the same
  way at 9).
- **Studio check** (game place, sites flag on for the check only, seed 104729, solo, level 3,
  `GoToSite:LavaTube`): variant `Main`; `rocks=6/6`, `Ore_03` pinned, `cache=Spawned`. Stood inside the
  mouth (z −15) and mid-run (z 0): `Running` on the floor. At `AirPocket` the refill fired once (`air`
  read `Used`). No warnings from the tube's systems.
- **Not checked:** the re-review's three collider changes (installed after the check), the camera
  and the spectator camera inside on a phone, the vent's look on a rendering client.

## The vent's air (2026-11-21)

[LavaTubeVentController](../../src/client/Controllers/LavaTubeVentController.luau) copies the
`LavaTubeVentAir` template's three emitters (`LAVA_TUBE.VENT.AIR_EFFECT`; its emitter part is the
vent glow's own size) onto each vent glow part and runs them with the hiss: on while the vent is
revealed and still has air for this player, off once they use it, while the site is hidden, or while
the POI LOD hides the part (`LocalTransparencyModifier`; particles ignore it). They go with the part.
`LavaTubeRules` checks `VENT.AIR_EFFECT`.
- **Studio check** (game place, sites flag on for the check only, seed 104729, solo, the player kept at full health,
the client camera pinned at the Nest (the locked screen doesn't move it); a client listener logged
each effect copy appearing): at the tube the three emitters were on beside the hiss; after the air
  pocket's refill (`air` read `Used`) all three were off. The hiss's fade-out is a client tween, which
  the locked screen freezes, so its Sound stayed; known Studio limit.
