# POIEncounterSystem

## Purpose

Activates authored POI enemy sockets when an eligible living player approaches. Related client controllers select POI visual LOD and animate the Crimson anomaly vein. See [POI authoring](../MAP_GENERATION.md), [MapGenerationSystem](MapGenerationSystem.md) and the independent [POILootSystem](POILootSystem.md). Source: [POIEncounterSystem](../../src/server/Systems/POIEncounterSystem.luau).

## Code

- [POIEncounterSystem](../../src/server/Systems/POIEncounterSystem.luau) binds generated POI Models at `Init`, validates profile/socket identities and tracks one encounter per `POIInstanceId`. Eligibility requires an active run, minimum day, generator level and level readiness; activation additionally requires an alive run player within the profile radius. Enemy spawns use `canTargetShield = false` and source `POI/<instanceId>`.
- [POILODController](../../src/client/Controllers/POILODController.luau) and [POILODRules](../../src/shared/Modules/POILODRules.luau) track tagged POIs, switch near visuals versus local `LOD1`/`LOD2` clones by camera distance with hysteresis, and hide unrevealed bands. Missing LOD templates fall back to original near visuals. Local clones have collision/query/touch disabled.
- [CrimsonPulseController](../../src/client/Controllers/CrimsonPulseController.luau) tracks tagged BaseParts whose nearest ancestor Model has `POIId = CrimsonImpactAnomaly`, creates a local PointLight and pulses color/brightness using server time only while the band is ready, the part is visible and the camera is in range. Removal restores color and destroys the light.

## Remotes and data

No direct remote in these modules. Encounters replicate their `EncounterState` Model attribute (`Dormant`, `Ready`, `Pending`, `Active`, `Cleared`, `Failed`); public server getters expose state and living count. A triggered encounter does not reset. Saturated POI/global enemy capacity retries later; a spawn exception/nil marks that socket failed permanently, and the record eventually becomes `Failed`. Sources: [encounter system](../../src/server/Systems/POIEncounterSystem.luau), [LOD controller](../../src/client/Controllers/POILODController.luau), [pulse controller](../../src/client/Controllers/CrimsonPulseController.luau).

## Config

`MAP_GENERATION.CONTENT` sets encounter minimum day, scan/retry intervals, living cap and default activation radius; `POIS.CONTENT_PROFILES` supplies enemy/socket entries and optional radius overrides. Init checks `RAIDS.GLOBAL_LIVING_ENEMY_CAP + CONTENT.MAX_LIVING_POI_ENEMIES <= ENEMIES.GLOBAL_LIVING_CAP`. Sources: [system](../../src/server/Systems/POIEncounterSystem.luau), [MapGenerationConfig](../../src/shared/Config/MapGenerationConfig.luau), [POICatalog](../../src/shared/Config/POICatalog.luau).

`POI_LOD` uses [POILODConfig](../../src/shared/Config/POILODConfig.luau): tag/library names, 180/420-stud distance thresholds, 24-stud hysteresis and 0.25-second updates. `POI_VISUALS.CRIMSON_PULSE` supplies tag, colors, light range/brightness, distance, period and update interval. Both controllers also consume POI readiness/identity and generator/map names from [GameConfig](../../src/shared/Config/GameConfig.luau). Sources: [LOD](../../src/client/Controllers/POILODController.luau) and [pulse](../../src/client/Controllers/CrimsonPulseController.luau).

## Known issues

- The server binds the generated POI folder once during `Init`; runtime replacement/addition is not watched here. Verify any future dynamic POI feature supplies an explicit lifecycle. Source: [bindRuntimePOIs](../../src/server/Systems/POIEncounterSystem.luau).
- (verify) LOD transitions, streamed descendants, Crimson vein lighting and cap-pressure encounters need fresh mobile/Studio acceptance; this note establishes source behavior only.
- The V4 POI templates ([poi-v4 brief](../assets/poi-v4.md), 2026-10-21) ship no `ExpeditionPOILODs` libraries and `default.project.json` no longer maps the old POI or LOD RBXMs, so [POILODController](../../src/client/Controllers/POILODController.luau) shows the near visuals at every distance (MeshParts use RenderFidelity Automatic). (verify) Phone frame time with several near-only sites in view, and whether any LOD children still in the Studio place match the new art; the installer does not delete them.

## SiteVisited analytics (2026-11-18)

- The scan loop above also logs `SiteVisited` (`AnalyticsConfig.EVENTS`) through
  `GameAnalytics.LogCustom`: the first time a living run participant comes within a site's
  visit radius, once per site instance per run, for every POI type. Value 1; fields are the
  site type (`POIId`) and the day band. Logged against that participant. No new loop: it runs
  in the existing 0.5 s `ENCOUNTER_SCAN_INTERVAL_SECONDS` pass, and stops building its lists
  once every site is visited. Source: `logSiteVisits` in
  [POIEncounterSystem](../../src/server/Systems/POIEncounterSystem.luau).
- **Visit radius** is the site's `Footprint` radius plus `POIS.SITE_VISIT.RADIUS_MARGIN_STUDS`
  (8), measured on the ground. Not the encounter radius (72-100 studs): that reaches the
  Crashed Probe from inside the camp's air. A site counts only once its generator level and
  band are ready. Rules: [SiteVisitRules](../../src/shared/Modules/SiteVisitRules.luau);
  tests: the SiteVisited section of
  [CrashedProbeTests](../../src/server/Tests/CrashedProbeTests.luau).
- The visited set clears when the run leaves Active, like blueprints and tapes.
- The Crashed Probe's profile has no enemies, so its record starts `Cleared` and never
  triggers an encounter ([MapGenerationSystem](MapGenerationSystem.md)). The Probe is on since
  2026-11-18 (`CRASHED_PROBE.ENABLED`); `SiteVisited` covers every site either way.
- (verify) Not run in Studio: walk up to a site and check the event in the analytics debug
  output.

## Signal Beacon hooks (2026-11-18)

- `POIEncounterSystem.HasVisited(instanceId)` returns the `SiteVisited` scan's state.
  [SignalBeaconSystem](SignalBeaconSystem.md) marks only unvisited sites and clears a site's beam
  once it is visited. [POIEncounterSystem.luau](../../src/server/Systems/POIEncounterSystem.luau)
- The cap check at `Init` is now raid (`RAIDS.GLOBAL_LIVING_ENEMY_CAP` 12) + POI guards
  (`MAX_LIVING_POI_ENEMIES` 4) + the beacon's own budget (`BEACON.ATTACKERS.ENEMY_BUDGET` 3) <=
  `ENEMIES.GLOBAL_LIVING_CAP`, which went from 16 to 19 so that no source can starve another.

## Alien Nest budget and FindFirstSite (2026-11-20)

- The `Init` cap check adds the Alien Nest's own budget (`NEST.BUDGET` 4): raid 12 + POI 4 + beacon
  3 + Burrower 2 + Nest 4 <= `ENEMIES.GLOBAL_LIVING_CAP`, which went from 21 to 25.
- The `AlienNest` content profile has no enemies: [NestSystem](NestSystem.md) runs that fight from
  the site's GameplaySockets. Its `encounterActivationRadiusStuds = 100` is read by NestSystem as
  the radius at which the Nest wakes (its record here is `Cleared` from the start).
- `POIEncounterSystem.FindFirstSite(poiId)` returns the site Model of that type with the lowest
  instance id. It is read-only, used by the Studio `GoToSite` command.

Source: [POIEncounterSystem](../../src/server/Systems/POIEncounterSystem.luau).
