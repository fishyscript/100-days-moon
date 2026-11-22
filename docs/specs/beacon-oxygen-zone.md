# Beacon air zone: a finished Signal Beacon refills oxygen, and its beam stays up

Status: **approved as written** (human, chat, 2026-11-22: "Approve as written"). That settles the
open questions with the recommendations: the column at the beacon (site-mark beams unchanged), 3 s
to full, independent of the generator, a 30-stud radius, the shorter success notice, and the
low-oxygen notice left as it is.

- Asked (human, via the main session, 2026-11-22): "when you activate a beacon that area becomes
  a space to regain oxygen and the cool vfx that it shoots up stays like that forever".
- "Activate" is read as **finishing** the beacon (the 45 s hold succeeds, state `Done`). Only a
  finished beacon gets air, so the hold has to be won first.
- "The cool VFX that it shoots up" is read as `BeaconComplete`: the flash, upward streaks and
  30-stud ring at the mast's tip when the hold succeeds
  ([art brief](../assets/signal-beacon.md#3-effects-replicatedstoragesharedassetsvfx)). Open
  question 1 covers the other possible meaning.
- Builds on [SignalBeaconSystem](../systems/SignalBeaconSystem.md) and [Oxygen](../systems/Oxygen.md).

## What the player sees

- The crew wins a beacon hold. `BeaconComplete` plays as it does now. About 1 s in, at the peak of
  the burst, a **light column rising from the mast's tip** appears and stays until the run ends.
  Light streaks keep scrolling up it, so it still looks like the beacon is firing into the sky.
- A **faint cyan ring** stays on the ground around the mast, 30 studs out. It shows where the air
  ends. It is the ring that showed during the hold, made dimmer.
- **Inside the ring the oxygen bar refills** at the camp's rate (empty to full in 3 s), and the
  existing `oxygen_refill` sound plays as the player steps in, as it does at the dome.
- **The visor stays closed and low gravity stays on.** This is a refill point, not a second camp.
  Astronauts are still delivered only at the generator.
- Up to three per run, one per Crashed Cargo Lander, at the level-2 band. Each one is a forward
  refill point for mining and exploring farther out.

## Recommended design

### The zone

| Choice | Recommendation | Why |
|---|---|---|
| Centre and shape | The mast's grounded base (`mast.position`). A flat circle, radius **30** studs, measured horizontally, with **20** studs of height tolerance | It is the same circle as the hold ring the crew just defended (`HOLD.RING_RADIUS_STUDS` 30, `RING_HEIGHT_TOLERANCE_STUDS` 20), and `BeaconComplete`'s ring already spreads to about 30 studs, so the effect shows the edge |
| Refill rate | **The dome's: empty to full in 3 s** at every tank size (`maximum / refillSeconds`) | One rule for air everywhere is easy to learn. A slower refill reads as "is it working?" on a phone |
| Needs the generator? | **No.** It works while the generator is unpowered or in Life Support Critical | It is the beacon's own field. During Critical it gives players a place to breathe, but the run still ends if the generator isn't repaired in time, so it can't be used to avoid that |
| Stacking | **Never adds up.** A player inside any air source refills at the fastest source's rate | Only the dome and these zones refill over time. They are far apart in practice, but the rule must hold if they ever overlap |
| When it opens | At the success, in the same server step as the reward | — |
| When it closes | Only when the run resets | The beacon is `Done` for the rest of the run already |

**The other oxygen sources, unchanged:**

- **The camp dome:** a 48-stud sphere while the generator is powered (`ShieldGenerator.IsPositionInsideActiveShield`), empty to full in 3 s.
- **The Lava Tube air pocket:** one instant full refill per player per run (`Oxygen.Refill`).
- **`RUN_OPENING.REFUELING` is not a refill point.** It is the opening's fixed drain while players
  restore the generator. That branch still comes first: while it runs, nobody refills anywhere.
  Beacons can't be finished then anyway, because their sites need generator level 2.

### Server / client split

**Server (authoritative, no new remote):**

- **Oxygen** ([Oxygen.luau](../../src/server/Systems/Oxygen.luau)) gets a small registry of air
  zones. It has no beacon-specific code:
  - `Oxygen.SetAirZone(id: string, zone: AirZoneRules.Zone?)` adds or replaces a zone, or removes
    it when `zone` is nil. It rejects an invalid zone (`AirZoneRules.ValidateZone`) with a warning.
  - All zones are cleared on every `RunState` change, so they can't outlive a run.
  - `updatePlayer` (the existing 0.25 s loop) asks `AirZoneRules.GetRefillSeconds(zones, rootPosition)`.
    Outside the opening's drain branch, the rate is `maximum / refillSeconds` when the player is
    inside the dome or any zone (`AirZoneRules.ResolveRefillSeconds` picks the faster source).
    Otherwise it drains as now.
  - It writes a new player attribute, **`IsInsideAirZone`**, next to `IsInsideShield`. It resets to
    false on `CharacterAdded` and whenever the zones are cleared.
  - **`IsInsideShield` keeps its meaning (the dome only).** The visor, breathing, ambience, mood
    lighting, movement feedback, Day One lessons, low gravity and astronaut delivery all stay on the
    dome.
- **SignalBeaconSystem** opens the zone in `succeed()`:
  - It calls `Oxygen.SetAirZone("Beacon:<siteId>", zone)` with the zone built by the pure
    `SignalBeaconRules.BuildAirZone(mast.position, CONFIG.AIR_ZONE)`.
  - It publishes an **`Air_<siteId>` Folder** under `Workspace.Runtime.SignalBeacons`, the same way
    as the `Mark_` folders. Its attributes:
    - `Position`: the zone centre on the ground;
    - `BeamOrigin`: the world position of the mast's `BeamOrigin` attachment, or the base plus
      `AIR_ZONE.FALLBACK_BEAM_HEIGHT_STUDS` without one;
    - `Radius`;
    - `SiteId`.

    Folders don't stream, so every client draws the column even when the mast hasn't streamed in.
  - A `Done` mast whose model is replaced (the existing respawn path) keeps its zone and folder,
    because both belong to the site, not the model.
  - `resetRun()` removes every zone it opened (`Oxygen.SetAirZone(id, nil)`). The existing
    `ClearAllChildren` already removes the folders.
  - A new status attribute on the state folder, **`AirZones`** (count), for Studio checks.
  - `StudioCompleteBeacon` goes through `succeed()`, so the debug hook opens a zone with no change.

**Client (cosmetic only):**

- **SignalBeaconController** watches `Air_` folders, as it watches `Mark_` folders:
  - On add, it builds the **column** at `BeamOrigin` and the **ring** at `Position`, with radius
    `Radius`.
  - The column appears `AIR_COLUMN.APPEAR_DELAY_SECONDS` after the zone opened, read from the
    folder's `OpenedAt` (server time), so it lands at the burst's peak. A late join or a reconnect
    shows it at once. (Built 2026-11-22: `OpenedAt` replaced "saw the change live", so the delay
    doesn't depend on the mast having streamed in; the burst hides the column's pop, so it appears
    rather than fades.)
  - On remove (run reset), it destroys both.
  - The hold ring the mast view draws while Active is unchanged.
- **VitalsHUDController:** the refill cue's two `IsInsideShield == true` checks become "inside the
  shield or `IsInsideAirZone`". Nothing else in the HUD changes.

### The column (VFX)

A new persistent template, **`BeaconAirColumn`**, in `ReplicatedStorage.Shared.Assets.VFX`. It is
the looping cousin of `BeaconComplete`'s upward streaks.

- Built by extending [build_beacon_fx.luau](../../assets/vfx/SignalBeacon/build_beacon_fx.luau)
  in the game dev place. It reuses the raid-landing and `SiteBeam` textures already uploaded, so
  nothing new is uploaded. The [roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/SKILL.md)
  skill and its PROJECT.md are loaded first.
- A Model with an invisible, anchored, non-colliding and non-queryable `Root`, a `Base` attachment
  (placed on `BeamOrigin`) and a `Top` attachment about 150 studs up. It contains:
  - `Core`: a narrow (1.1 studs, untextured) bright Beam, fading out at the top;
  - `Rise`: a wider (12 studs at the tip) glow Beam whose texture scrolls upward (`TextureSpeed`). This
    is what keeps the "shooting up" look;
  - `Streaks`: one ParticleEmitter at the base, 8 particles a second with a 1.4 s lifetime,
    so about 11 alive at a time. It is suppressed in Performance Mode
    (`GraphicsQuality.SuppressInPerformanceMode`).
  - No light, because the mast's `BeaconLight` is already on once it is Done. No distance
    billboard, so the far-off "go here" marker stays the `SiteBeam`'s job.
- Numbers as tuned in Studio on 2026-11-22 (the first values were too faint to read); see
  [SignalBeaconSystem](../systems/SignalBeaconSystem.md#air-zone-and-column-2026-11-22).
- **It looks different from `SiteBeam`:** it starts at the mast's tip, it is thinner, and streaks
  rise up it. The `SiteBeam` is a ground-up column at another site.
- **Fallback** (no template, or the template is not a Model): a thin semi-transparent Neon column
  from `BeamOrigin`, with no collision, query, touch or shadow, like the site-beam fallback. It
  warns once.
- **The ring:** the same code path as the hold ring (the meteor ring texture tinted cyan, or a
  Neon disc without it), at `AIR_ZONE` transparencies so it reads as faint, not as an active hold.

### Mobile cost

At most three columns per run (three landers), plus up to three `SiteBeam`s that clear on visit:

| Per column | Count |
|---|---|
| Beams | 2 (the engine scrolls the texture, with no Lua per frame) |
| Live particles | about 11, none in Performance Mode |
| Parts | the column's Root (invisible) and one ring part with a decal |
| Lights or billboards | none |
| Lua | none per frame: built once on add, destroyed on remove. No RunService connection. The 1 s appear delay is one `task.delay` |

The worst case is three columns: 6 Beams, about 33 particles and 3 ring parts. That is less than
one raid landing. Oxygen's server cost is one cylinder test per zone (at most 3) per player every
0.25 s.

## What resets on a new run

- **Server:** Oxygen's zone registry, through its own `RunState` listener and through the beacon's
  `resetRun`. The `Air_` folders go with the existing `ClearAllChildren`. The `AirZones` status goes
  back to 0.
- **Players:** `IsInsideAirZone` goes to false when the zones clear and on `CharacterAdded`.
- **Client:** columns and rings are removed when their folders go.
- **Nothing is saved.** Beacons, zones and columns are per run, as now.

## Remotes and validation

- **No new remote, and no client input.** The server reads each player's `HumanoidRootPart`
  position, as it already does for the dome.
- A client that teleports its own character can already reach the dome the same way. Movement
  validation is a separate audit item (roblox-kb 04), not part of this change.
- `Oxygen.SetAirZone` is server-only. It validates its zone (finite centre, radius above 0, height
  tolerance at least 0, refill seconds above 0), so a bad config can't set NaN oxygen.

## Config keys

In [SignalBeaconConfig](../../src/shared/Config/SignalBeaconConfig.luau) (`GameConfig.BEACON`),
checked by `SignalBeaconRules.ValidateConfig`:

```lua
AIR_ZONE = {
	RADIUS_STUDS = 30,
	HEIGHT_TOLERANCE_STUDS = 20,
	-- Empty to full at any tank size. Kept equal to OXYGEN.REFILL_SECONDS (the dome) by default.
	REFILL_SECONDS = 3,
	-- Column origin above the base when the mast has no BeamOrigin attachment.
	FALLBACK_BEAM_HEIGHT_STUDS = 16.9,
},
STATE = { ..., AIR_PREFIX = "Air_", BEAM_ORIGIN_ATTRIBUTE = "BeamOrigin",
	RADIUS_ATTRIBUTE = "Radius", AIR_ZONES_ATTRIBUTE = "AirZones" },
PRESENTATION = { ...,
	AIR_COLUMN = {
		APPEAR_DELAY_SECONDS = 1,
		FALLBACK_HEIGHT_STUDS = 150,
		FALLBACK_WIDTH_STUDS = 1.5,
		FALLBACK_TRANSPARENCY = 0.6,
	},
	AIR_RING_DECAL_TRANSPARENCY = 0.6,
	AIR_RING_DISC_TRANSPARENCY = 0.9,
	VFX = { ..., AIR_COLUMN = "BeaconAirColumn" },
},
```

In [GameConfig](../../src/shared/Config/GameConfig.luau) `OXYGEN`:
`AIR_ZONE_ATTRIBUTE_NAME = "IsInsideAirZone"`.

## Pure rules and tests

- **New `AirZoneRules`** ([src/shared/Modules](../../src/shared/Modules)), with
  `AirZoneRulesTests` in the default rules runner:
  - `ValidateZone`: rejects NaN, infinite or non-positive values;
  - `IsInside`: the edge at exactly the radius and at exactly the height tolerance; NaN or infinite
    positions are outside;
  - `GetRefillSeconds`: nil with no zones or outside all of them; the fastest of two overlapping
    zones;
  - `ResolveRefillSeconds`: the dome alone, a zone alone, both (the faster wins, never the sum),
    and neither (nil).
- **`SignalBeaconRulesTests`:**
  - `BuildAirZone` on the real config;
  - `ValidateConfig` rejecting each bad `AIR_ZONE` value;
  - the air zone fitting the hold ring (same centre, radius no smaller), so the effect's ring and
    the air agree.
- **The survival fixture** (if Oxygen's loop is covered there): a player inside a zone with the
  generator off refills; outside, they drain.
- **Client:** the ambience/HUD runner covers the refill-cue gate, if it already tests that cue.

## Acceptance checks (Studio, game dev place)

Run after checking `get_studio_state`, with no other session in Play. Fast mode, debug hook from
the server context.

1. **The zone opens.** `AddFuel:40` until level 2, `StartBeacon`, `CompleteBeacon`:
   - one `Air_` folder appears with the mast's position;
   - `AirZones=1`;
   - the player (stood 8 studs from the mast) has `IsInsideAirZone=true`.
2. **Refill.** Set the player's `Oxygen` to 5 from the server. It is full within about 3 s, with no
   suffocation damage.
3. **Drain outside.** Move the player 40 studs from the mast, outside the dome.
   `IsInsideAirZone=false`, and oxygen falls at 1/s.
4. **Edge.** At 29 studs the player refills; at 31 studs they drain. More than 20 studs above the
   base, they drain.
5. **Generator down.** `DrainShield` (Life Support Critical). The zone still refills, and the dome
   doesn't.
6. **No stacking.** The rate inside the zone matches the dome's (both 3 s to full).
7. **A new run.** End the run and start another. No `Air_` folders, no zones,
   `IsInsideAirZone=false`, and no columns or rings left on the client.
8. **Column.** On a rendering client:
   - the column appears about 1 s into `BeaconComplete` and stays;
   - it is still there after walking 300 studs away and back (the mast streams out and in);
   - a late-joining second client sees it at once.
9. **Phone size, touch** (Studio device emulation on a phone, for example the Galaxy A06 used
   before):
   - walk into the ring with the touch thumbstick: the oxygen bar rises and `oxygen_refill` plays
     once;
   - the ring edge is visible from inside and outside;
   - the column doesn't hide the HUD or block taps, prompts or the camera;
   - Performance Mode on removes the streaks and keeps the Beams.
10. **Mobile cost.** With three beacons finished, the frame rate on the phone emulator and the
    client particle count are no worse than in a quiet day scene (MicroProfiler or the Developer
    Console). This is a sanity check, not a benchmark.
11. **Console:** no new warnings or errors from Oxygen, SignalBeaconSystem or
    SignalBeaconController.

On a locked screen there are no screenshots or input (memory note "Studio headless limits"), so
checks 8–10 would be marked `(verify)` for the human if the screen is locked.

## Alternatives and tradeoffs

- **Refill rate:**
  - 3 s, the dome's (recommended);
  - slower, for example 10 s to full, which keeps some pressure but reads as broken on a small bar;
  - hold only (no drain, no refill), the weakest, and it doesn't match "regain oxygen".
- **Generator dependency:**
  - none (recommended);
  - only while the generator is powered: one source for all air, but the zone would vanish
    exactly when players need it most.
- **Radius:**
  - 30 (recommended, matches the ring and the effect);
  - 48 (dome-sized, a bigger safe mining area);
  - about 15 (a "station" players visit rather than an area).
- **The beam:**
  - a new looping template (recommended);
  - reuse `SiteBeam` at the mast: no art work, but it reads as "go here" and looks the same as a
    marked site;
  - replay `BeaconComplete` every few seconds: a flash and bursts forever, which is noisy and
    costs bursts on phones (rejected).
- **Showing the edge:**
  - a dim ring (recommended);
  - no ring: on a phone nobody can tell where the air ends;
  - a translucent dome like camp's: heavier, and it blurs "the dome is camp".
- **Balance:**
  - Up to three forward refill points extend how far a tank reaches in the mid-game.
  - World generation's reach planning assumes the generator only, so zones add slack and change no
    map.
  - Zones give no protection: raids still go for the generator, and lander guards still attack.

## Open questions for the human

1. **Which effect is "the cool VFX"?** This spec makes the success burst stay as a column at the
   beacon. If you meant the **beam over the marked site** (which now goes out once the site is
   visited), that is a one-line config change (`REWARD.CLEAR_BEAM_ON_VISIT = false`) and can be
   done as well or instead.
2. **The rate, generator dependency and radius** above: OK as recommended (3 s, independent, 30
   studs)?
3. **The success notice:** it already reads "SIGNAL SENT: A SITE IS MARKED. SUPPLY POD AT NEXT
   DAY. +N COINS". The recommendation is to keep the same length and say what is new:
   "SIGNAL SENT: AIR ON HERE. A SITE IS MARKED. +N COINS". The pod has its own "SUPPLY POD LANDED
   AT CAMP" notice. Or leave the copy alone and let the refill sound teach it.
4. The "Oxygen Low — Head Back to the Generator!" notice stays as it is, even when a beacon is
   closer. OK?

## Files this will touch

- **Server:** `src/server/Systems/Oxygen.luau`, `src/server/Systems/SignalBeaconSystem.luau`.
- **Shared:** new `src/shared/Modules/AirZoneRules.luau`; `SignalBeaconRules.luau`,
  `SignalBeaconConfig.luau`, `GameConfig.luau` (one key).
- **Client:** `SignalBeaconController.luau`, `VitalsHUDController.luau` (the refill-cue gate only).
- **Tests:** new `AirZoneRulesTests`, `SignalBeaconRulesTests`, and the rules runner registration.
- **Studio (place, not script source):** the `BeaconAirColumn` template, made by the extended
  `build_beacon_fx.luau`. The place must then be saved.
- **Docs:** [SignalBeaconSystem](../systems/SignalBeaconSystem.md), [Oxygen](../systems/Oxygen.md),
  [signal-beacon art brief](../assets/signal-beacon.md), [00-index](../00-index.md), and the
  session log.
- **Not touched** (another session is working on them): `HUDClock`, `HUDConfig`,
  `MeteorShowerSystem`, `MeteorConfig`, `NightSkyGFX`, `WorldLightingConfig`. The controller only
  reads the meteor ring texture key, as it does now.

**Review:** full, default model, because it touches oxygen.
