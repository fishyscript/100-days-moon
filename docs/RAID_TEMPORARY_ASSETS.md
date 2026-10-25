# Raid Temporary Assets and Replacement Checklist

This file tracks every temporary presentation asset used by Raid Director v1.
Each placeholder has the `TemporaryRaidAsset = true` attribute and links back
to this guide through its `ReplacementGuide` attribute.

The placeholders are Rojo-owned through `default.project.json` and the JSON
models in `src/raid-placeholders`. Editing only the mapped instances in Studio
is not durable. When final art is ready, either replace the matching JSON-model
source or remove that asset's explicit `$path` mapping before making the final
instance Studio-owned. Keep the parent `$ignoreUnknownInstances` mapping.

Do not rename any contract path listed below unless its matching
`GameConfig.RAIDS.PRESENTATION` value is changed at the same time.

## Replacement status

- [x] Integrate authored `UFOSmall` raid carriers
- [ ] Replace `RaidDropFX`
- [x] Retire `RaidAlert` in favor of the Foundation raid strip
- [ ] Replace `WarningTone`
- [ ] Replace `Flyover`
- [ ] Replace `DropImpact`
- [ ] Replace `SectorClear`
- [ ] Review or replace `RaidGrade`
- [ ] Review or replace `RaidBloom`

## `RaidDropFX`

Contract:

```text
ReplicatedStorage
└── RaidPresentationAssets
    └── RaidDropFX [Folder]
        └── DropOrigin [Part]
            └── DropAttachment [Attachment]
                ├── Dust [ParticleEmitter]
                ├── Sparks [ParticleEmitter]
                └── Flash [PointLight]
```

Current placeholder:

- A script-free transparent anchor.
- One burst of bundled gray-blue smoke and one burst of bundled blue-white
  sparks.
- A restrained cold-blue point light.
- `Dust.EmitCount = 12` and `Sparks.EmitCount = 6`. The controller clamps every
  authored emit count to 24.
- The entire local clone is removed after four seconds.

Final direction:

- Sell an electromagnetic alien insertion rather than a literal ship landing:
  compressed lunar dust, a cold energy seam, small charged particles, and a
  brief ground flash.
- Keep it readable from third person without filling a mobile screen.
- Preserve an obvious center point so the arrival direction can be read before
  group members appear one at a time across the nearby randomized spawn area.

Replacement rules:

- The root must remain named `RaidDropFX`, be `Archivable`, and be a `Folder`,
  `Model`, `BasePart`, `Attachment`, `ParticleEmitter`, or `Sound`.
- Keep the template script-free. Runtime code strips scripts as a final safety
  measure.
- ParticleEmitters should be authored disabled. They are emitted once by the
  controller.
- Use an integer `EmitCount` attribute when an emitter needs a value other than
  the configured default.
- Avoid embedding another impact sound; `DropImpact` already plays spatially.
- Keep continuous lights restrained because the temporary clone can live for
  up to four seconds.

Source: `src/raid-placeholders/RaidDropFX.model.json`

Replacement candidate (2026-10-25): `Test_RaidDropLanding`, a once-per-raid
landing for the first group's drop, built to the human's brief that day:
sickly alien green, big from 50-80 studs, the scariest moment of the day.
That brief replaces the "final direction" above for the first drop. The
look is approved and its 11 textures are uploaded (2026-10-25); it is not
wired in yet.
It plays through `VFXEmit`, not the `RaidDropFX` contract, so wiring it
needs [specs/raid-landing-fx.md](specs/raid-landing-fx.md) approved. Other
group drops keep `RaidDropFX`. Asset brief:
[assets/test-raid-drop-landing.md](assets/test-raid-drop-landing.md).

## `UFOSmall` raid carrier

Authoring contract:

```text
ServerStorage.Assets.Enemies.UFOSmall [Model, Archivable]
|-- Primary [BasePart, Model.PrimaryPart]
`-- VFX [BasePart]
```

At server initialization, the script-free authored model is sanitized and
copied to `ReplicatedStorage.RaidPresentationAssets.UFOSmallRuntimeTemplate`.
The server publishes only carrier paths, synchronized cutscene timestamps,
camera targets, and raid-front identifiers under
`Workspace.Runtime.RaidUFOState`; each client owns its visual clones and
evaluates the same path locally for smooth motion and rejoin-safe
reconstruction.

- Keep `Primary` assigned as `Model.PrimaryPart` and keep `VFX` as a BasePart.
- Keep the model script-free. Runtime copies are anchored, noncolliding,
  nontouching, and nonqueryable.
- `VFX.Size.Y` is the tractor-beam extension axis. Its current local positive Y
  points downward, allowing the controller to preserve the authored upper face
  while extending toward the ground.
- One carrier is created for every attack front used by any wave in the raid
  (currently one or two). Their arrivals are serialized by the shared cinematic
  timeline; deployment retries and later waves reuse them.
- Entry, hover, beam, focus offset, and departure tuning live under
  `GameConfig.RAIDS.PRESENTATION.UFO`.
- The carrier is visual only. Alien creation, placement, damage, and completion
  remain server-authoritative in the existing raid systems.

## `RaidAlert`

Contract:

```text
StarterGui
└── GameHUD
    └── RaidAlert [CanvasGroup]
        ├── Title [TextLabel]
        ├── Status [TextLabel]
        └── Timer [TextLabel]
```

Compatibility placeholder:

- The authored panel and its direct labels remain mapped for rolling-server
  compatibility, but the current controller keeps the root hidden and restores
  authored label baselines rather than writing raid copy into it.

Final direction:

- Foundation renders one compact strip during deployment and combat:
  `DEFEND THE SHIELD // N ENEMY/ENEMIES LEFT`, then `RAID SURVIVED` for
  non-opening clears. The opening clear keeps its dedicated training-complete
  toast.

Replacement rules:

- Keep `RaidAlert` as a `CanvasGroup` under `GameHUD`.
- Keep `Title`, `Status`, and `Timer` as direct `TextLabel` children with those
  exact names.
- The legacy controller owns only fail-closed root visibility and baseline
  restoration; Foundation owns current raid copy and presentation.
- Do not add a LocalScript to the panel.

Source: `src/raid-placeholders/RaidAlert.model.json`

## `RaidAudio`

Contract:

```text
SoundService
└── RaidAudio [Folder]
    ├── approachLoop [Sound]
    ├── incoming [Sound]
    ├── DropImpact [Sound]
    ├── over [Sound]
    └── theme [Sound]
```

| Sound | Temporary source | Runtime role | Final direction |
|---|---|---|---|
| `approachLoop` | Owner-authorized authored sound | Loops during Warning/Cinematic | Low mechanical alarm with a clear pulse and no harsh high-frequency repetition |
| `incoming` | Owner-authorized authored sound | One-shot for a newly focused raid wave | Short directional warning that reads without masking combat audio |
| `DropImpact` | `rbxasset://sounds/impact_explosion_03.mp3` | Cloned and played spatially at each group arrival | Short regolith impact plus cold electrical crack, readable from roughly 160 studs |
| `over` | Owner-authorized authored sound | One-shot on Cleared | Short affirmative suit-computer confirmation |
| `theme` | Owner-authorized authored sound | Loops throughout Warning, Cinematic, Dropping, Active, and Intermission | Raid music that tolerates a two-second fade on clear, abort, or cancellation |

Final audio must be uploaded by the experience owner or group and authorized
for this experience. Replace each `SoundId` with its owned
`rbxassetid://<id>`; do not rely on random public audio IDs.

Preserve looping for `approachLoop` and `theme`. `DropImpact` must retain useful
rolloff settings because the controller clones it into a world attachment.
`RaidPresentationController` owns the theme loop, cancels stale fade tweens when
a new raid starts, and restores the Sound's authored baseline volume after the
fade completes. The production `theme` child may remain Studio-authored because
the Rojo mapping preserves unknown `RaidAudio` descendants.

Source: `src/raid-placeholders/RaidAudio.model.json`

## `RaidGrade` and `RaidBloom`

Contracts:

```text
Lighting
├── RaidGrade [ColorCorrectionEffect]
└── RaidBloom [BloomEffect]
```

Current placeholders are neutral and disabled. During an arrival the controller
temporarily tweens them toward the cold raid values in `GameConfig`, then
restores their captured authored baselines.

Final direction:

- A brief cold exposure shift that suggests energy displacement without
  obscuring enemy silhouettes.
- A small bloom response around the drop flash, not a full-screen whiteout.

Replacement rules:

- Keep both effects disabled and visually neutral at rest.
- Keep the exact names and classes.
- Reduced-motion mode skips the lighting sweep.
- Do not add another script that writes these properties during a raid.

Sources:

- `src/raid-placeholders/RaidGrade.model.json`
- `src/raid-placeholders/RaidBloom.model.json`

## Presentation that does not need another asset

`RaidCutsceneController` sequences the mandatory multi-shot opening through an
exclusive `CameraModeController` ownership lease. Its React portal owns the
black fade and native-gradient vignette. The prior helmet surface compositor is
disabled pending a replacement; its public controller hooks remain safe no-ops.
Do not add another fullscreen post-processing writer or a client
acknowledgement gate for the raid.

## Required perimeter markers

The marker set is required server gameplay structure, not an optional
presentation placeholder:

```text
Workspace.GameMap.RaidSpawns.Perimeter
├── Spawn_01 [Part]
├── Spawn_02 [Part]
├── Spawn_03 [Part]
├── Spawn_04 [Part]
├── Spawn_05 [Part]
└── Spawn_06 [Part]
```

- Keep exactly six direct, invisible, anchored, noncolliding BaseParts.
- Space them approximately evenly around the shield as six candidate fronts
  (about 60 degrees apart). A raid selects one primary and the marker three
  angular positions away as its opposite secondary front, then keeps those
  fronts for every wave and retry.
- Marker distance is ignored; only its horizontal direction and authored
  ground-to-marker height offset are used. Keep each marker on sufficiently flat
  ground, but it no longer needs to sit at the level-five raid perimeter.
- Each group projects its selected marker direction to 70, 95, 125, 160, or 200
  studs from the shield center for shield levels one through five. Keep open,
  reasonably flat navigable ground within an 18-stud radius of those projected
  fronts. Group members then appear one at a time on separated random positions
  inside that area.
- Marker angle, rather than marker name, determines clockwise direction order.

## Final replacement verification

- [ ] No instance with `TemporaryRaidAsset = true` remains unintentionally.
- [ ] All exact paths and classes still resolve.
- [ ] Warning, active, intermission, clear, and abort HUD states remain legible
  on narrow mobile screens.
- [ ] Reduced-motion mode uses one static wide cinematic framing, suppresses the
  Lighting-service sweep and helmet interference, and preserves both fades.
- [ ] Every drop emitter is one-shot and remains within the configured particle
  cap.
- [ ] Final audio plays in a published client without permission errors.
- [ ] `DropImpact` remains spatial and the two warning loops stop when Warning
  ends.
- [ ] Rejoining during a cinematic seeks the current shot, while rejoining
  after gameplay resumes reconstructs the HUD without replaying expired UFO or
  drop effects.
- [ ] Both Rojo projects build and `git diff --check` passes.


Related system notes: [RaidDirector](systems/RaidDirector.md), [RaidUFOPresentationSystem](systems/RaidUFOPresentationSystem.md).
