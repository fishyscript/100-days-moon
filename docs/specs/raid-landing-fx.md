# Raid landing effect: wiring

Status: **draft, waiting for approval** (2026-10-25). Look approved in chat
on 2026-10-25; the asset is described in
[assets/test-raid-drop-landing.md](../assets/test-raid-drop-landing.md).

## Goal

Once per raid, the first alien group lands with the full landing effect: a
sky glow, a streak, an impact flash, a dust column, a ground ring and
hanging dust. The impact flash lands on the same frame as the existing
`DropImpact` sound and camera kick, at the moment the first alien appears.
Every other group drop keeps the temporary `RaidDropFX` until that gets its
own replacement.

## How drops work today

- **Server:** [RaidArrival.Deploy](../../src/server/Modules/RaidArrival.luau)
  runs once per wave and splits the wave into groups that alternate between
  the raid's fronts. Before each group, `cueStableSpawnCenter` publishes a
  drop: Workspace attributes `RaidDropPosition` (ground hit at the spawn
  centre), `RaidDropAt` (now + `RAIDS.DROP_LEAD_SECONDS`, 2 s; 0.25 s in
  Studio fast mode) and `RaidDropIntensity` (0.35), then bumps
  `RaidDropRevision`. It waits the lead, then spawns the group's members
  0.9 s apart. A rise in shield level during the lead re-publishes the drop
  at the new spawn centre. `ClearDropPresentation` zeroes the payload after
  the wave. Sources: `RaidArrival.luau` lines 330-420 and 569-595;
  [GameConfig](../../src/shared/Config/GameConfig.luau) `RAIDS`.
- **Client:** [RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau)
  `reconcileDrop` reads each new revision. It skips drops that arrive more
  than `STATE_POLL_INTERVAL_SECONDS` (0.25 s) late, then at `RaidDropAt`
  calls `triggerDrop`: `RaidDropFX` clone, spatial `DropImpact` sound, a
  camera kick (`PRESENTATION.CAMERA_IMPACT_STRENGTH` 0.4 x intensity),
  helmet interference and a lighting sweep. `configureLocalFx` emits every
  emitter at once, caps each `EmitCount` at 24 and destroys the clone after
  4 s. Idle, Cleared and Aborted destroy all tracked drop roots. Sources:
  `RaidPresentationController.luau` lines 632-723 and 776-893.

The landing does not fit that player: it needs `EmitDelay` timing, a moving
streak and more than 24 particles per emitter, and it runs about 5 s.

## Design

### Which drop gets the landing

The first published drop of the raid: wave 1, group 1, on the primary
front. Deployment retries, later groups, later waves and re-published drops
(shield level rose during the lead) are ordinary group drops. The server
decides; clients never infer "first" on their own, since a late joiner would
guess wrong.

### Server (`RaidArrival`, `RaidDirector`)

- `DeploymentRequest` gains `landing: boolean?`. `RaidDirector` sets it for
  the raid's first deployment only, and records on the raid that the
  landing was used, so a retried wave 1 does not land twice.
- In `deployGroup`, the first `publishDrop` of a landing deployment writes
  kind `Landing` and uses `RAIDS.LANDING.DROP_LEAD_SECONDS` (2 s) for its
  lead, also in Studio fast mode (`STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS`,
  1.5 s), so the effect's 1.18 s run-up fits. Every other publish writes
  kind `Group` with the existing lead.
- Two new Workspace attributes are written with the payload, before
  `RaidDropRevision`:
  - `RaidDropKind`: `"Landing"` or `"Group"`.
  - `RaidDropFacing`: a flat unit `Vector3` from the drop position toward
    `ShieldGenerator.GetShieldCenter()`. The template's front (-Z) faces it,
    which keeps the streak crossing the screen as seen from camp.
- `ClearDropPresentation` and `Init` reset both (`"Group"`, `Vector3.zero`).

### Client (`RaidPresentationController`)

- `reconcileDrop` reads `RaidDropKind`. For `Landing`, it looks up the
  landing template. If the template and a valid facing exist, it schedules
  `VFXEmit.play(template, CFrame.lookAt(position, position + facing))` at
  `RaidDropAt - impactTime`, where `impactTime` is the template's
  `ImpactTime` attribute (1.18). At `RaidDropAt` it runs `triggerDrop`
  without the `RaidDropFX` clone, using `LANDING.CAMERA_IMPACT_STRENGTH`.
- **Late clients:** if the start time has already passed, skip the landing
  and fall back to the ordinary group drop (the existing lateness rule still
  applies). Recommended over fast-forwarding, which would need a new
  `startTime` option in `VFXEmit`.
- **Missing template or bad payload** (no template, non-finite or zero
  facing): warn once and play the ordinary group drop.
- **Cleanup:** keep the landing handle with the tracked drop roots. Idle,
  Cleared, Aborted and run cancellation call `handle:stop()`, which destroys
  the clone. The epoch, raid ID and wave checks that guard `triggerDrop`
  guard the scheduled start too.
- **Settings:** `VFXEmit` already scales every burst through
  `GraphicsQuality.ScaleParticleCount` (Performance Mode). The camera kick
  keeps the existing CameraShake gate. The landing adds no post-processing
  writer ([RAID_TEMPORARY_ASSETS](../RAID_TEMPORARY_ASSETS.md)).

### Remotes and validation

No new remote. The drop already uses server-written Workspace attributes
with a revision, which also covers rejoining; the landing adds two
attributes to that payload. Clients only read server-written values. The
client treats them as untrusted shape anyway: the kind must be one of the
two strings, and the facing must be a finite, non-zero, flat `Vector3`.
There is no client-to-server traffic to validate.

### Data saved

None. Raid attributes are run-local replicated state.

### Template

- Rename `Test_RaidDropLanding` to `RaidLanding` and keep it in
  `ReplicatedStorage.Shared.Assets.VFX`, where the other authored effects
  live. Add `ImpactTime = 1.18` on its root.
- Before this ships, upload the 11 textures and replace every
  `rbxasset://textures/vfx-preview/` address with its
  `rbxassetid://<imageId>` (prerequisite; IDs go in the asset brief).
- The template exists only in the Team Create place. After the swap, save a
  backup with Studio's Save to File as
  `assets/vfx/Test_RaidDropLanding/RaidLanding.rbxm`.

### Config keys (`GameConfig.RAIDS`)

| Key | Value | Read by |
|---|---|---|
| `ATTRIBUTES.DROP_KIND` | `"RaidDropKind"` | RaidArrival, RaidPresentationController |
| `ATTRIBUTES.DROP_FACING` | `"RaidDropFacing"` | RaidArrival, RaidPresentationController |
| `LANDING.DROP_LEAD_SECONDS` | 2 | RaidArrival |
| `LANDING.KIND_LANDING`, `LANDING.KIND_GROUP` | `"Landing"`, `"Group"` | both |
| `STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS` | 1.5 | RaidArrival |
| `PRESENTATION.LANDING.TEMPLATE_NAME` | `"RaidLanding"` | RaidPresentationController |
| `PRESENTATION.LANDING.IMPACT_TIME_ATTRIBUTE` | `"ImpactTime"` | RaidPresentationController |
| `PRESENTATION.LANDING.CAMERA_IMPACT_STRENGTH` | 0.6 (starting point, tune by feel) | RaidPresentationController |

Per-layer look values stay on the template, as PROJECT.md section 5 says.
`RaidDirector`'s attribute validation list (lines 178-181) gains the two
new names.

### Tests

- A pure rules module, `Shared.Modules.RaidLandingRules`, with
  `GetStartDelay(now, dropAt, impactTime)` (nil when late) and
  `IsValidFacing(value)`. Offline cases go in the shared rules tests: on
  time, exactly at the start, late by a frame, NaN and infinite facings,
  zero and vertical facings, wrong types.
- The server rule "landing only on the raid's first drop" goes in a small
  testable function. Cases: wave 1 group 1, wave 1 group 2, wave 2 group 1,
  a retried wave 1, and a shield-level re-publish.

## Playtest acceptance

Run in the dev Game place with `StudioFastMode` and `StudioDebugCommand`
`StartRaid` ([StudioDebugHook](../systems/StudioDebugHook.md)).

1. Each raid plays exactly one landing, at the first group of wave 1.
   Later groups and waves play `RaidDropFX`, and a retried wave 1 does not
   land again.
2. The flash, the `DropImpact` sound and the camera kick land together, and
   the first alien appears inside the dust.
3. From camp, the sky glow sits off to one side of the landing and the
   streak crosses the screen. Check all six fronts.
4. The effect stays on its ground point on uneven terrain, and the ground
   ring does not vanish into a slope (verify on the generated map).
5. A client that joins or rejoins after the landing's start time plays no
   partial landing and logs no errors.
6. Cleared, Aborted or run cancellation in the middle of the landing removes
   it at once.
7. **Phone and touch:** the landing reads from camp without covering the
   HUD's touch controls. Frame rate holds during the dust phase with
   Performance Mode both on and off. With camera shake off there is no
   kick.
8. The console shows no `VFXEmit` warnings, and no `vfx-preview` address
   remains in the place.

## Open questions

1. **UFO carriers.** Raids open with carriers flying in and beaming
   ([RaidUFOPresentationSystem](../systems/RaidUFOPresentationSystem.md)).
   A meteor-style streak from empty sky may fight with a carrier hovering
   over the same front. Options: keep the authored sky point (simplest), or
   move the sky point and streak start to the carrier's position when one
   hovers over that front (the controller would move `SkyPoint`,
   `SkyGatherShell` and `Streak.Start` on the clone before playing).
2. **First contact.** Should raid 1, the scripted opening with its own
   cutscene, get the landing too, or only recurring raids?
3. **Moon weight.** Rocks fall at an Earth-like -18; dust has no gravity.
   Floatier rocks would read more lunar.
4. **Other groups.** Keep `RaidDropFX` for now, or later build a smaller
   variant of this effect (impact and dust only) for every group?
