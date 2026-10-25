# Raid intro without UFOs: a landing cinematic, and a landing for every group

Status: **approved 2026-10-25** with the recommended answers to the open
questions (chat); built in the two steps under "Build order". Follows
[raid-landing-fx.md](raid-landing-fx.md) (implemented, commit `b8f3f7e`).
Code map behind this spec: `tmp/raid-ufo-map.md` (Codex, read-only,
2026-10-25; not committed).

## Goal

The human asked (chat, 2026-10-25) to remove the raid UFO carriers and the
temporary `RaidDropFX`, use the landing effect instead, and play it every
time aliens spawn. Answers to the follow-up questions, same day:

- **Intro:** keep a cinematic, but cut to the front where the first wave
  lands and show the landing, returning to gameplay after the impact.
- **Which spawns:** every alien group drop plays the full landing.

## What exists today

- **UFO carriers** fly in, hover with a beam during the intro shots, stay
  through combat and leave at raid end. Their server module
  `RaidUFOSystem` also owns the intro's clock, shot targets and gameplay
  return deadline, so the ships cannot simply be deleted.
  Sources: `RaidUFOSystem.luau` 205-224, 408-450, 521-646;
  `RaidDirector.luau` 663-722.
- **Intro timing (production):** prep 0.35 s, fade out 0.4, black 0.2,
  fade in 0.5, then per carrier a 0.7 s camera travel, 0.15 settle, 1.45 s
  entry, 0.45 beam and 0.25 hold, padded to a minimum, then fade out 0.4,
  restore 0.2, fade in 0.35. Gameplay returns 8.6 s after the plan is
  published, and the first alien lands about 2 s later. Source:
  `RaidCutsceneTimeline.luau` 69-100, asserted in
  `RaidCutsceneTimelineTests.luau` 85-94.
- **Drops:** each group publishes a drop 2 s ahead (0.25 s in Studio fast
  mode). Only the raid's first drop is a landing; others clone `RaidDropFX`
  ([raid-landing-fx.md](raid-landing-fx.md)).
- **Shared pieces that must stay:** the `RaidCinematicActive` run flag, the
  server movement lock, the camera and visibility leases, crafting and
  interaction suspension and the Foundation cutscene overlay. The
  generator-construction cinematic and the lobby (which mounts the shared
  Foundation UI) use them too. Sources: `RunOpeningSystem.luau` 512-564,
  `GeneratorConstructionCameraController.luau` 188-217,
  `FoundationUIClient.luau` 154-165.

## Design

### 1. Every group drop is a landing

- `RaidLandingRules.IsLandingPublish` is replaced by "every drop publish is a
  landing". That covers every group of every wave, deployment retries and
  shield-level re-publishes (a re-publish means the aliens really do land at
  the new spot). `RaidDirector` stops passing a per-raid `landing` flag.
- Every landing drop uses `RAIDS.LANDING.DROP_LEAD_SECONDS` (2 s; 1.5 s in
  Studio fast mode), so the 1.18 s run-up always fits.
  `GetEstimatedDeploymentSeconds` uses that lead for every group.
- `RaidDropKind` stays in the payload (always `Landing` while a drop is
  live; `Group` when cleared) so a later smaller variant can be added
  without a payload change.
- **Fallback** when a landing cannot play (late client, missing template,
  bad facing): the drop sound, camera kick and lighting only, no visual.
- **Budget:** groups at one front land at least 4.5 s apart and alternate
  fronts, so at most two landings overlap (2 x about 382 particles). Big
  parties get up to four landings per wave. Phone cost is (verify).

### 2. RaidDropFX is removed

Delete the placeholder (`src/raid-placeholders/RaidDropFX.model.json`), its
`default.project.json` mapping, the clone path in
`RaidPresentationController` (`findDropFxTemplate`, `normalizeUnboundFx`,
`configureLocalFx`, `playDropFx`) and the config keys `DROP_FX_NAME` and
`DROP_PARTICLE_*`. `DROP_EFFECT_LIFETIME_SECONDS` stays, renamed
`DROP_SOUND_LIFETIME_SECONDS`, because the spatial drop sound still uses it.
The `RaidPresentationAssets` folder mapping stays (unknown instances kept).

### 3. UFO carriers are removed

- **Deleted:** `RaidUFOPresentationSystem`, `RaidUFOPresentationController`,
  `RaidUFOMotion` and `RaidUFOMotionTests`, the carrier half of
  `RaidUFOSystem`, the carrier-only `RAIDS.PRESENTATION.UFO` keys (asset,
  runtime and state names, hover, entry, exit, beam, carrier attributes) and
  the `UFO_*` sound keys in `AUDIO.GENERAL`.
- **Moved, not deleted:** `UFO.CUTSCENE` becomes
  `RAIDS.PRESENTATION.CUTSCENE`, keeping its flags, fades, overlay values
  and camera focus distance. Every reader moves with it: HUDConfig,
  CameraModeController, Hotbar, Melee, RangedWeapon, Interaction,
  Foundation's `RaidCutsceneOverlay`, the HUD test mocks. Otherwise
  unrelated code and the lobby fail to start.
- **Wave focus:** `RaidWaveFocus` keeps its enemy-position target; the
  carrier target lookup goes.
- **Guidance:** `RaidGuidanceController.appendCarrierPositions` goes.
  Guidance still uses enemies and the latest drop position. Between waves
  there is no front marker until the next drop (verify that this is
  acceptable).
- **Studio assets are not touched by code.** `ServerStorage.Assets.Enemies.UFOSmall`
  and the `UFOEnter`, `UFOHover` and `UFOExit` sounds stay in the place
  until the human deletes them; nothing will reference them.

### 4. The landing cinematic

The server module is renamed `RaidCutsceneSystem` (generic shots, no
carriers), and `RaidCutsceneTimeline` takes one landing shot instead of
carrier entries. A priority-2 `RaidCutscenePresentationSystem` creates its
state at server start, as the old UFO bootstrap did, because the client
controller stops waiting for it long before RaidDirector initializes.

**Shot (as built, 2026-10-25):** the camera sits off to the side of wave 1's first drop: the drop-to-shield axis turned 60° (`SIDE_ANGLE_DEGREES`), 70 studs out and 12 studs above the ground there, aimed at `dropPosition + up * 14`. The server tries both sides and raises the camera (8-stud steps, up to 32) until the view of the landing is clear, and that first drop faces the camera, so the composition matches the camp-view captures the effect was tuned from. The approved draft put the camera straight back toward camp; on near fronts (first contact about 34 studs out, level 1 at 70) that camera ended up past or inside the camp, and the generator and dome hid the impact in the playtest.

**Timeline (production):**

| Step | Seconds |
|---|---|
| Prep, fade out, black, fade in on the shot (unchanged) | 0.35 + 0.4 + 0.2 + 0.5 |
| Hold on the empty front while the alarm sounds, padded so gameplay still returns no sooner than today's 8.6 s minimum | about 3.4 |
| Landing: sky glow, then streak, then impact (drop time) | 1.18 |
| Hold on the dust column | `IMPACT_HOLD_SECONDS` 1.6 |
| Fade out, restore, fade in (unchanged) | 0.4 + 0.2 + 0.35 |

So the landing's impact happens about 6.1 s into the intro and gameplay
returns at about 8.6 s, with the first aliens standing in the dust. Today
the first alien lands at about 10.6 s, so this is about 2 s sooner.
Fast mode uses the existing fast fades with a 0.5 s hold.

**Server order (`RaidDirector.executeRaid`):**

1. Plan the fronts with `RaidArrival.GetDirectionPlan` (unchanged).
2. Lock players (unchanged), build the timeline, and publish the cutscene
   plus the `Cinematic` snapshot.
3. Start wave 1's deployment during the cinematic. `RaidArrival.Deploy`
   gains two options for the first group only:
   - `firstDropAt`: publish that group's drop with this time instead of
     now + lead, which is the timeline's impact time;
   - `beforeFirstSpawn`: a callback run after `gameplayAt` and before the
     first alien spawns. The director uses it to finish the cutscene,
     release the lock and publish `Dropping`.
   The aliens of the first group therefore appear inside the hanging dust
   as gameplay returns. Nobody is attacked while frozen. The first-contact
   hostile floor holds, because the first spawn is at `gameplayAt`.
4. Later groups and waves deploy as today, each with its own landing.

**Client:** `RaidCutsceneController` validates and plays the new single
shot (late joiners seek as today). `RaidPresentationController` accepts a
drop in the `Cinematic` state as well as `Dropping` and `Active`, so the
landing plays inside the cutscene. The HUD intro banner keeps firing on the
first shot ID.

**Cancellation:** if the raid is cancelled during the cinematic, the
existing cleanup runs (flag cleared, lock released, landing handles
stopped), and Deploy's `isCancelled` check stops before any spawn.

### Remotes and validation

No new remote. The cutscene and drop payloads stay server-written,
revisioned Workspace attributes. The client keeps validating every field
(finite numbers, ordered timestamps, a valid facing, owned state). No new
client-to-server traffic.

### Data saved

None.

### Config keys

| Key | Value |
|---|---|
| `RAIDS.PRESENTATION.CUTSCENE` (moved from `UFO.CUTSCENE`) | existing values |
| `CUTSCENE.LANDING_SHOT.CAMERA_BACK_STUDS` | 70 |
| `CUTSCENE.LANDING_SHOT.CAMERA_HEIGHT_STUDS` | 12 |
| `CUTSCENE.LANDING_SHOT.TARGET_HEIGHT_STUDS` | 14 |
| `CUTSCENE.LANDING_SHOT.IMPACT_HOLD_SECONDS` | 1.6 (fast mode 0.5) |
| `PRESENTATION.DROP_SOUND_LIFETIME_SECONDS` | 4 (renamed) |
| Removed | `UFO` carrier keys, `AUDIO.GENERAL.UFO_*`, `DROP_FX_NAME`, `DROP_PARTICLE_*` |

### Tests

- `RaidCutsceneTimelineTests`: rewritten for the landing shot (production
  and fast totals, the 8.6 s minimum, impact time, hostile floor, failsafe,
  bad inputs), and added to the default rules run.
- `RaidLandingRulesTests`: every publish lands; start-delay and facing cases
  stay.
- New pure rule for the shot camera pose (camera behind the drop, raised
  above uneven ground) with cases.
- HUD test mocks and `StudioDebugCommandRulesTests` follow the config move
  and state changes.

## Build order

Two commits, so each can be reviewed and tested alone:

1. Every group lands; `RaidDropFX` removed (sections 1-2). Small.
2. Carriers removed and the landing cinematic added (sections 3-4). Large:
   Codex implements it, Claude reviews and playtests.

## Playtest acceptance

Dev Game place, `StudioFastMode` plus `SkipOpening` and `StartRaid`, then
at least one raid at normal speed:

1. No UFO appears at any point, and no UFO error or warning appears in the
   console.
2. The intro fades to the front, holds, shows the sky glow, streak and
   impact, holds on the dust, and returns to gameplay. The first aliens
   are standing in the dust when control returns.
3. Every later group, at either front, lands with the full effect, and no
   `RaidDropFX` appears.
4. First contact: the same intro, its scripted beats unchanged, and no
   attack while the player is frozen.
5. A rejoin or late join during the intro seeks into it, or skips it
   cleanly; a cancelled raid mid-intro releases the lock and stops any
   landing.
6. The generator-construction cinematic and the lobby still work.
7. **Phone and touch:** the intro and repeated landings hold frame rate;
   the HUD and touch controls return after the intro; with reduced motion
   the camera holds still; with camera shake off there is no kick.

## Decisions (approved 2026-10-25)

1. **Guidance between waves:** no front marker between waves is fine; it
   comes back with the next drop.
2. **Leftover UFO model and sounds:** delete them from the place (Studio
   instances, not scripts) once the new intro passes its playtest.
