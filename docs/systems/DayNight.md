# Day and night (moving sun and raid nights)

## Purpose

Moves the sun through each day and fights raids at night, on each client, with no rule
changes. Built 2026-11-19 from the approved spec [day-night](../specs/day-night.md) (step 1;
Lunar Nights and the Stalker are phase 3 of [exploration-content](../specs/exploration-content.md)).

## Code

- [DayNightRules](../../src/shared/Modules/DayNightRules.luau) (pure) turns the server time and
  the replicated day and raid attributes into a phase, a clock time and a darkness (0–1).
  - **Day:** 9:00 to 17:00 with the day's progress.
  - **Dusk:** the mood grade's dusk window. The clock goes 17:00 to 18:30 and the darkness
    goes to 0.3.
  - **ShortNight:** a time-lapse through the day banner at a day change with no raid. The
    darkness peaks at 0.6, and it ends on the new day's own sun. It only runs when the banner
    belongs to this day, so day 1 (no banner) stays in daylight.
  - **RaidDusk:** the 30 s raid callout, at most 25% of the day. It is fully dark by the change.
  - **RaidNight:** clock 0:00, darkness 1.
  - **Dawn:** 8 s after the raid night ends.
  - `LimitClock` keeps the sun moving forward only, at most 6 h/s. It waits for a target up to
    3 h behind, and chases a target further behind (in practice ahead, after a long hitch).
  - Tests: [DayNightRulesTests](../../src/server/Tests/DayNightRulesTests.luau), 35,042 checks
    in the default rules runner.
- [DayNightController](../../src/client/Controllers/DayNightController.luau) writes
  `Lighting.ClockTime`, `Ambient`, `OutdoorAmbient` and `Brightness` locally from a stepped
  `task` loop (0.25 s, 0.1 s in fast phases, 1 s in Performance Mode).
  - **Modes:**
    - **Moving:** in an active run after the opening.
    - **Holding:** at run end.
    - **Base:** before the opening ends, and under the `NoAtmosphere` / `NoPostProcessing`
      diagnostics. It restores the NORMAL profile if it had changed it.
    - **Off:** under `NeutralTerrain`, whose profile replicates over these properties.
  - **Blending:** a player who sees the run's light start (after the opening, or after a
    diagnostic) gets a 3 s blend in a fixed direction. A player who joins mid-run gets the sky
    as it is.
  - **Darkness rate limit:** 1 per second, which smooths an attribute that arrives late.
  - It fires `DarknessChanged` per mood weight step.
- [MoodLightingController](../../src/client/Controllers/MoodLightingController.luau) adds the
  `NIGHT` grade, weighted by the controller's darkness. The `DUSK` grade fades out as it fades in.
- [RaidDirector](RaidDirector.md#raid-night-2026-11-19) publishes `RaidNightActive` and
  `RaidNightChangedAt`.

## Remotes and data

No remotes and nothing saved. The client reads these Workspace attributes:
- `DayLengthSeconds`, `DayEndsAt`, `DayTimeRemaining` and `DayTransitionEndsAt` (DayCycle).
- `RaidCyclesUntilNext` (0 means the next change starts a raid).
- `RaidNightActive` and `RaidNightChangedAt`.

## Config

- **`WorldLightingConfig.DAY_NIGHT`:**
  - The sun's clock times.
  - The dusk and short-night darkness.
  - The dawn length and the raid dusk's day fraction.
  - The activation blend.
  - The darkness and clock rate limits, and the clock hold.
  - The step times and epsilons.
  - The `NIGHT` lighting: ambient (40, 46, 74), outdoor ambient (60, 70, 108), brightness 0.6.
- **`AmbienceConfig.MOOD.NIGHT`:** the grade.
- **`GameConfig.RAIDS.ATTRIBUTES`:** `NIGHT_ACTIVE` and `NIGHT_CHANGED_AT`.
- **Shared windows:** the dusk window comes from `AmbienceConfig.MOOD` and the raid dusk from
  `RAIDS.WARNING.CALLOUT_SECONDS`, so the sun matches the grade and the callout.

## Studio check (2026-11-19)

Game place, fast mode (30 s days), solo, driven from the server, with `Lighting` read from the
client every 0.35–0.5 s. Session log 2026-11-19.

- **Day 1 after `SkipOpening`:** brightness 1.2 the whole time, with the sun moving about
  0.34 h/s. No night. This ran before the blend-direction fix, so the 3 s blend from 15.25 was
  not sampled.
- **Day change with no raid:**
  - Dusk took the clock from 17.0 to 18.47 and brightness from 1.20 to 1.02.
  - The time-lapse went through midnight with a minimum brightness of 0.84.
  - It ended on the day's sun, about 10.2, at 4.3 s.
- **Raid day change:**
  - The raid dusk ran from 7.5 s out, with the clock going 16.7 to 24 and brightness 1.2 to 0.6.
  - At the change, `RaidNightActive` became true, with clock 0 and brightness 0.6.
  - The night held through the banner, `Cinematic`, `Dropping` and `Active`.
- **Raid cleared** (enemies killed from the server): a dawn, back to brightness 1.20 by about
  8 s, then the day sun.
- **Diagnostics:**
  - `NeutralTerrain` left the server's 14.5 and brightness 2 alone.
  - `NoAtmosphere` put back 15.25 and 1.2.
  - Back to Normal, it blended into the day-5 raid night that was under way.
- **Console:** no errors from these systems.

## Known issues and not checked

- **Nothing seen on screen.** Studio's locked screen blocks screenshots. Still to judge: the
  look, readability on a phone (acceptance check 3), the raid cinematic at night, and the
  Atmosphere haze at night **(verify)**.
- **The run's first blend runs the sun back** from 15.25 to about 9:00 over 3 s when power is
  restored. That's a look-review call.
- **Not tested:** two clients, a late joiner in Studio, Performance Mode frame rate, a
  rescue during a raid dusk, and Life Support Critical at night.
- **The limiter and backward-blend fixes** made after the Studio run are covered offline only;
  the Studio client ran the earlier version.

## Dev panel time override (2026-11-22)

From the [dev-panel spec](../specs/dev-panel.md) ([DevPanel](DevPanel.md)).
- A number in the client-only Lighting attribute `DevClockOverride` (0-24) replaces the evaluated
  clock: `step` applies it with a darkness from `DevPanelMath.DarknessForClock` (day 06:00-18:00,
  1.5 h blends, `DevPanelConfig.TIME_OF_DAY`), and a change relights at once. Clearing it returns to
  the run's clock through the usual clock limiter. Only the dev panel writes it.
- Checked in Studio: 13:30 gave Brightness 1.2, 01:00 gave 0.6, and clearing it returned to 9:15.

## Clear days, foggy nights (2026-11-25)

From the approved spec [day-night-fog-chunks](../specs/day-night-fog-chunks.md) (decisions B1(a)
and B2(a), human, 2026-11-25). The fog-of-war half is [FogOfWarSystem](FogOfWarSystem.md).
- **Clear days:** `WorldLightingConfig.PROFILES.NORMAL` (also `CLEAR_DAY`) has Atmosphere density
  0.25 and haze 0.5 (was 0.5 and 2), and Bloom 0.4 / 32 / 1.4 (was 0.5 / 32 / 1.2).
  Source: [WorldLightingConfig](../../src/shared/Config/WorldLightingConfig.luau).
- **Fog weight:** [DayNightController](../../src/client/Controllers/DayNightController.luau)
  `stepFog` moves a 0–1 weight toward the phase's target at 1 / `NIGHT_FOG.TRANSITION_SECONDS`
  (15 s) per second, from the same task loop (no RunService callback):
  - RaidDusk and RaidNight: 1. ShortNight: `SHORT_NIGHT_WEIGHT` (0.3); the short night lasts
    about 4 s, so the dip only reaches about 0.27. Every other phase: 0.
  - `applyFog` lerps (smoothstep) the Atmosphere's density, haze, offset, colour and decay from
    the NORMAL profile to `NIGHT_FOG.atmosphere` (0.62 / 1.6 / 0.05). It skips changes under
    `WEIGHT_EPSILON` but always writes the end points.
  - The shorter night view comes from the Atmosphere density alone. Roblox ignores the classic
    `FogEnd`/`FogStart` while Lighting has an Atmosphere, so the spec's "lowers `FogEnd`" is not
    built: the first version blended `FogEnd`, and review (2026-11-25) had it removed with its
    config so the code claims no effect it can't have.
  - Modes as before: Base restores the profile values if it had fogged them (`restoreFog`); under
    the NoAtmosphere diagnostic it puts back only the colours, leaving the server's zeroed
    density and haze. Off writes nothing (`forgetFog`), Holding keeps the fog as it ended. The
    dev clock override holds the fog.
- **Home light:** a client-made PointLight on an Attachment 10 studs above
  `Workspace.GameMap.GeneratorMarker` (`HOME_LIGHT`: brightness 1.2 × the weight, range 44, no
  shadows), so the starter shield stays a little lit at night. Re-created if the marker streams
  back in.
- **Generator glare:** [ShieldGenerator](../../src/server/Systems/ShieldGenerator.luau)
  `configureRuntimeGeneratorVisual` scales each light in the runtime clone by
  `GENERATOR_LIGHT_SCALE` (brightness × 0.6, range × 0.8) once per clone; the Studio templates are
  unchanged.
- **Checked offline:** the rules runner (all suites, including DayNightRulesTests) and the
  settings-effects runner pass; `luau-lsp analyze` reports nothing in the changed files.
- **Not checked (verify):** every look value (first guesses for the look review), the night
  view length on a phone, the home light's reach, the glare after scaling, and the raid
  cinematic in fog. No Studio run yet.
