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

- [ ] Replace `RaidDropFX`
- [ ] Replace `RaidAlert`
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

Current placeholder:

- A compact, centered navy panel with a cyan border. It uses 52% of the
  viewport width, is capped at 620 by 72 pixels, and keeps a 280 by 64 pixel
  mobile minimum.
- `Title` shows warning, clear, and aborted copy.
- `Status` shows remaining hostiles or the next wave.
- `Timer` shows the warning countdown.
- It begins hidden with `GroupTransparency = 1`.

Final direction:

- A compact helmet warning strip with restrained scan-line or signal-lock
  styling.
- Amber for warning/intermission, cold white for combat, green for clear, and
  red for an aborted signal.
- Keep the information readable on narrow mobile screens and behind neither
  thumb-control region.

Replacement rules:

- Keep `RaidAlert` as a `CanvasGroup` under `GameHUD`.
- Keep `Title`, `Status`, and `Timer` as direct `TextLabel` children with those
  exact names.
- The controller owns label text, text color, label visibility, root
  visibility, and `GroupTransparency`.
- Do not add a LocalScript to the panel.

Source: `src/raid-placeholders/RaidAlert.model.json`

## `RaidAudio`

Contract:

```text
SoundService
└── RaidAudio [Folder]
    ├── WarningTone [Sound]
    ├── Flyover [Sound]
    ├── DropImpact [Sound]
    └── SectorClear [Sound]
```

| Sound | Temporary source | Runtime role | Final direction |
|---|---|---|---|
| `WarningTone` | `rbxasset://sounds/volume_slider.ogg` | Loops during Warning | Low mechanical alarm with a clear pulse and no harsh high-frequency repetition |
| `Flyover` | `rbxasset://sounds/action_falling.ogg` | Loops under Warning | Distant pressure pass or orbital rumble without requiring a visible craft |
| `DropImpact` | `rbxasset://sounds/impact_explosion_03.mp3` | Cloned and played spatially at each group arrival | Short regolith impact plus cold electrical crack, readable from roughly 160 studs |
| `SectorClear` | `rbxasset://sounds/action_jump.mp3` | One-shot on Cleared | Short affirmative suit-computer confirmation |

Final audio must be uploaded by the experience owner or group and authorized
for this experience. Replace each `SoundId` with its owned
`rbxassetid://<id>`; do not rely on random public audio IDs.

Preserve looping only for `WarningTone` and `Flyover`. `DropImpact` must retain
useful rolloff settings because the controller clones it into a world
attachment.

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

Raid camera impact uses `CameraModeController`. Helmet interference uses
`HelmetPostProcessingController` and the shared `SurfacePostProcessing`
compositor. Do not add another camera controller, fullscreen post-processing
writer, or client acknowledgement for the raid.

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
- [ ] Reduced-motion mode suppresses the Lighting-service sweep, camera impact,
  and helmet interference.
- [ ] Every drop emitter is one-shot and remains within the configured particle
  cap.
- [ ] Final audio plays in a published client without permission errors.
- [ ] `DropImpact` remains spatial and the two warning loops stop when Warning
  ends.
- [ ] Rejoining during a raid reconstructs the HUD without replaying expired
  drop effects.
- [ ] Both Rojo projects build and `git diff --check` passes.
