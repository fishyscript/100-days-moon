# Day/night contrast and fog-of-war chunks

Status: **built, then reverted on 2026-11-26** (human, chat: "This looks awful, can you revert all the terrain and lighting related changes? keep everything else"). The lighting and fog-of-war code (commit 653c674) was reverted; this spec is kept as a record. Originally approved, all recommended options (human, chat, 2026-11-25: "Approve all"). (task B of the human's early-game prompts, 2026-11-25).
Goal: replace "always limited visibility" with clear days, short-view nights and a fog of war that
rewards exploring.

## What exists (investigation, 2026-11-25)

- **Base look:** the server sets it once from `WorldLightingConfig.NORMAL`, the "misty moonlight"
  profile the human picked on 2026-11-05 (`WorldLightingSystem.applyLightingProfile`). It uses
  Atmosphere density 0.5 and haze 2; classic fog is off (`FogEnd` 100000); Bloom is 0.5 / 32 /
  threshold 1.2.
- **Day/night:** the client moves only ClockTime, Ambient, OutdoorAmbient and Brightness
  (`DayNightController`, `DayNightRules`). A day is 120 s. A **real night only happens on raid
  days**: RaidDusk (the 30 s callout), then RaidNight. On other days the day change is a ShortNight
  time-lapse of about 4 s, and dawn takes 8 s. Atmosphere and fog never change at night.
- **Other writers:**
  - `MoodLightingController`: ColorCorrection grades.
  - `RaidPresentationController`: raid bloom and grade tweens.
  - `GraphicsQuality`: turns off Bloom and shadows in Performance Mode.
- **Exploration limit:** `MapRevealSystem` already puts a collision ring at the exploration radius,
  and it grows with the generator level (128 / 256 / 512 / 896 / 1536 studs).
- **Starter shield radius:** 48 studs at level 1 (`GameConfig` `PHYSICAL_SHIELD`).
- **Generator lights:** they come from the five Studio templates (one PointLight and Neon parts
  tagged `GeneratorPowerReactive`). The server only toggles `Enabled`.
- **Landmarks:** they exist only in the map manifest (`MajorLandmark`, `assemblyRole = "Landmark"`);
  there is no CollectionService tag yet.
- **Aliens:** server Humanoid rigs that clients get through streaming (streaming is on in the game
  place). The cap is 25 alive.
- **Pattern to copy:** a ByteNet snapshot plus deltas, as in `IndexSnapshot` / `IndexDiscovered`.

## Lighting

- **Day:** lower Atmosphere density and haze to a "clear" profile (decision B1); no global fog.
- **Night:** a new night profile raises Atmosphere density, lowers `FogEnd` and darkens ambient.
  (Built 2026-11-25 without the `FogEnd` part: Roblox ignores it while an Atmosphere exists, so
  the density does the work. See [DayNight](../systems/DayNight.md#clear-days-foggy-nights-2026-11-25).)
  It applies in every revealed chunk too. The starter shield stays a little lit by its existing
  lights, plus one soft PointLight at the generator.
- **When "night" applies (decision B2):** a 15 s tween (config) on RaidDusk → RaidNight and back at
  dawn, and a shallow dip during the short ShortNight time-lapse.
- **Owner:** `DayNightController` tweens the Atmosphere and fog values. It keeps its existing rule
  of not writing when diagnostics set the lighting mode to `Base` or `Off`. The server still owns
  the instances. The raid and mood grades keep composing on ColorCorrection as now.
- **Generator glare:** a runtime override in `ShieldGenerator.configureRuntimeGeneratorVisual`
  scales the template PointLight brightness and range (config multipliers), and the global Bloom
  threshold goes up a little. The templates aren't edited, so the artist's models stay as they are.
- All values go in `WorldLightingConfig` (`CLEAR_DAY`, `NIGHT`, `TRANSITION_SECONDS`,
  `GENERATOR_LIGHT_SCALE`).

## Fog chunks

- **Grid:** 64-stud square chunks (`FogOfWarConfig.CHUNK_STUDS`), centred on the generator. The
  grid covers the level-5 exploration area: about 48 × 48 cells, roughly 1,800 inside the circle.
  These are called "fog chunks" to keep them apart from the 128-stud terrain-writer chunks.
- **Starter zone:** every chunk touching the 48-stud **level-1** shield circle starts revealed.
  This doesn't grow with upgrades.
- **Reveal (server):** about 4 times a second, the server finds each living participant's chunk. A
  newly entered chunk reveals itself and its 8 neighbours.
  - The revealed set is a bitset buffer (about 300 bytes).
  - Reveals are shared by the whole team. A new run is a new server, so the set starts fresh every
    run; a rematch also gets a new server.
  - Positions come from the server's own view of the characters; nothing is taken from the client.
- **Network (ByteNet):**
  - `FogSnapshot` (the full bitset) goes out on join, including late joiners and respawns.
  - `FogReveal` sends deltas: a list of newly revealed chunk indices, batched per tick.
  - There is no client → server packet, so there's nothing to validate.
- **Client rendering (`FogOfWarController`):**
  - Individual fog blocks only for unrevealed chunks within `RENDER_RINGS = 3` rings of revealed
    space. Beyond that, four big shell blocks fill the rest of the grid. (Built 2026-11-25 as
    greedy rectangles of at most 2048 studs per axis, Roblox's part limit: about 6 to 75 of them.
    See [FogOfWarSystem](../systems/FogOfWarSystem.md).) A typical worst case is a
    few hundred blocks; it gets measured.
  - Blocks are Anchored, with CanCollide, CanQuery, CanTouch and CastShadow off. Transparency is
    0.42 (config) in a moon-dust colour.
  - Block height is ground + `FOG_HEIGHT_STUDS` (config). Until task C flattens the ground, each
    block takes its ground from one downward ray at creation; after C it's the flat ground height.
  - Revealed blocks fade out over 0.5 s with a soft sound. One shared Sound plays per batch, not
    one per block.
  - Blocks are pooled, never destroyed and rebuilt.
- **Landmarks:** models tagged `Landmark` (CollectionService) stay visible above the fog. Fog height
  is capped below the landmark tops; any landmark shorter than the fog gets a soft, always-on-top
  outline (decision B3). The map publisher can add the tag to manifest landmarks
  automatically too.
- **Aliens in fog:** the client gives an enemy a Highlight (AlwaysOnTop, config colour) while it's
  inside an unrevealed chunk and within one chunk (64 studs) of the local player. Neighbours of an
  entered chunk are revealed anyway, so this mostly covers chunk corners and the moment just
  before a reveal arrives. There are at most 25 enemies, under the 31-Highlight limit, and
  `GraphicsQuality` can turn it off.
- **The reveal boundary stays:** fog shows where you haven't been, and the collision ring keeps
  showing how far you may go.

## Analytics

`ChunksRevealed` custom event at run end (`RunAnalyticsSystem.endRun`), per player:
- value = chunks revealed
- fields = percent of grid revealed (bucketed to 10%) and day reached (bucketed)

## Config

New `FogOfWarConfig`:
- `CHUNK_STUDS`, `RENDER_RINGS`, `FOG_HEIGHT_STUDS`, `TRANSPARENCY`, `COLOR`
- `FADE_SECONDS`, `REVEAL_TICK_SECONDS`, `ALIEN_HIGHLIGHT_STUDS`, `ENABLED`

`WorldLightingConfig` gets the profiles above.

## Decisions

- **B1, the settled misty look:** the prompt's clear days replace the 2026-11-05 misty-moonlight
  daytime.
  - (a, recommended) Follow the prompt: daytime density about 0.25 and haze about 0.5. Stars show
    better.
  - (b) Keep the misty day and only add the darker night.
- **B2, nights are rare:**
  - (a, recommended) Full night only on raid nights, with a short dip on other day changes.
  - (b) Add a real night every day, which changes day pacing; that needs its own spec.
- **B3, landmark visibility:**
  - (a, recommended) Cap fog height, plus an outline for short landmarks.
  - (b) Fog-height cap only.

## Tests and playtest

- **Rules tests** (`FogOfWarRules`):
  - chunk index ↔ position at the edges
  - NaN positions
  - 3×3 reveal at the grid border
  - bitset encode/decode
  - starter chunks
  - render-set selection (rings plus shell)
- **Studio** (game dev place, Galaxy A06 emulation):
  - The starter zone is clear and the fog wall is visible.
  - Walking out reveals for a second client.
  - A late joiner gets the snapshot.
  - Raid night shortens the view everywhere.
  - A new run starts fogged.
  - Report the worst fog-part count and the MicroProfiler frame-time change.
- **Review:** full (a new replicated system across server and client).
