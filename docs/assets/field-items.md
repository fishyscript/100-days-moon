# Field items, Data Tape and the Sapper tell

The art, effects and sounds for the phase 1 exploration content
([spec](../specs/exploration-content.md)): the Flare, Med Gel and Scanner
([FieldItemSystem](../systems/FieldItemSystem.md)), the Data Tape
([TapeSystem](../systems/TapeSystem.md)) and the Sapper's latch tell
([EnemySystem](../systems/EnemySystem.md#sapper-alien-latches-on-and-drains-fuel-2026-11-17)).
Meteor effects have their own brief: [meteor-shower-vfx](meteor-shower-vfx.md). Built by Claude in a
side session, 2026-11-18 (task from the main session's chat).

## Status (2026-11-18)

| Piece | State |
| --- | --- |
| Flare, Med Gel, Scanner, Data Tape models | Built in Blender 5.3 through the live MCP; **approved** by the human ("yes they look good", chat, 2026-11-18; [sample sheet](../../assets/models/field-items/field-items-sample.png)). Exported to `assets/models/field-items/<Item>.fbx` with [install-spec.json](../../assets/models/field-items/install-spec.json) and `FieldItems.blend`; uploaded by the human and **installed** by Claude in the game dev place (see [Installed](#installed-2026-11-18)). |
| Colour icons (3 items, Data Tape, Silver, Rosalite, Veridite) | **Approved and uploaded** through Studio's `upload_image` (chat, 2026-11-18); IDs in [Icons](#icons). Wired into `HUDConfig` item icons and the fabricator's material icons. |
| Effects `FlareFX`, `MedGelHealFX`, `SapperLatchFX` | Built in the game dev place, `ReplicatedStorage.Shared.Assets.VFX`. Seen only in edit-mode Studio captures, which didn't frame them well: the look in game is `(verify)`. |
| Presentation code | [FieldItemPresentationController](../../src/client/Controllers/FieldItemPresentationController.luau), [SapperTellController](../../src/client/Controllers/SapperTellController.luau). Offline type check only; not run in a playtest. |
| Sounds | The human picked flare_throw 1, flare_burn 2, medgel_heal 1, scanner_ping 1, sapper_drain 3 (chat, 2026-11-18), uploaded them, and the IDs are in `SoundCueConfig`; all five load in Studio ([sound-effects](sound-effects.md)). |
| Lobby Index models | All five built and mapped in `lobby.project.json`: [SapperAlien](../../assets/models/index/SapperAlien.rbxmx), [Flare](../../assets/models/index/Flare.rbxmx), [MedGel](../../assets/models/index/MedGel.rbxmx), [Scanner](../../assets/models/index/Scanner.rbxmx), [DataTape](../../assets/models/index/DataTape.rbxmx) (every tape shows it). Not seen in the lobby yet `(verify)`. |

## Models

Script: [build_field_items.py](../../assets/models/field-items/build_field_items.py), run through the
live Blender MCP (`exec(open(...).read(), {"__name__": "__main__"})`) or headless with `--export`.

- **Style:** camp-machine family palette
  ([shield-generator/palette.json](../../assets/models/shield-generator/palette.json)), realistic but
  clean hard surface, the approach the human approved for the Repair Hammer and shuttle
  ([repair-hammer](repair-hammer.md#look)): each item is one continuous skin (lofted rings) whose
  colour regions are bands of that skin, not boxes stuck on. Chamfers are hard (40° sharp-edge
  rule); no soft toy rounding.
- **One MeshPart per colour.** The skin is split by material into objects, so each becomes one
  flat-coloured MeshPart in Roblox: no textures to upload and no SurfaceAppearance (the hammer's
  import added a broken EmissiveMap). Glow regions are their own parts so they can be Neon. The
  body object is `Handle`, the world-item template contract ([ITEM_MODELS](../ITEM_MODELS.md#generic-world-item-templates)).
- **Units:** 1 Blender unit = 1 stud, Z up; items lie as they rest on the ground, long axis X.

| Item | Size (studs, X × Y × Z) | Triangles | Parts | Look |
| --- | --- | --- | --- | --- |
| Flare | 1.65 × 0.27 × 0.27 | 1,300 | Handle (Orange), Charcoal, Steel, SteelDark, Yellow, FlareGlow (Neon pink, `WORLD_ITEMS` Flare colour) | A hand flare: ribbed charcoal grip with a steel pull ring, orange tube with a yellow band, steel collar, domed pink glass head. |
| Med Gel | 1.22 × 0.35 × 0.35 | 1,748 | Handle (Sand), Charcoal, Orange, Recess, Steel, Yellow, Gel (Neon green, `WORLD_ITEMS` MedGel colour) | An auto-injector: orange safety cap, ribbed grip, sand body with a recessed green gel window, a green cross wrapped round each side, yellow dose band, steel nose. |
| Scanner | 1.00 × 0.52 × 0.61 | 1,396 | Handle (Sage), Charcoal, Cyan (Neon), Recess, Steel, SteelDark, Yellow, Orange | A handheld survey scanner: slim chamfered sage slab, ribbed charcoal grips, raised screen with radar rings and a cross-hair, yellow bezel bolts, status lamps, a radar dish tilted forward, whip antenna with an orange tip. |
| Data Tape | 1.10 × 0.72 × 0.18 | 624 | Handle (Charcoal), Sand, Cyan, Recess, Steel, SteelDark | A data cartridge: charcoal case, sand label with a cyan stripe and printed lines, dark window with two steel reels, corner screws. Index only. |

Sizes are the Blender bounding boxes (the build prints them). For scale: Battery 1.65 × 1.05 × 2.0,
Ration Bar 2.2 × 0.46 × 0.70 (game place, 2026-11-18).

## Installed (2026-11-18)

Uploaded by the human (`upload_fbx_open_cloud.py --audio --only FieldItem_...`), installed by Claude
through the Studio MCP with [install_field_items.luau](../../tools/model-install/install_field_items.luau)
in the Team Create game dev place (114300851838412). Open Cloud imported at centimetre scale; the
installer scaled each model to its Blender size (× 0.01) and coloured each part from the spec.

| Item | Open Cloud Model asset | Installed at | Size in place (studs, world X × Y × Z) |
| --- | --- | --- | --- |
| Flare | 95238285664736 | `ServerStorage.Assets.ItemModels.WorldItems.Flare` | 1.646 × 0.272 × 0.272 |
| Med Gel | 92687599498617 | `...WorldItems.MedGel` | 1.215 × 0.344 × 0.352 |
| Scanner | 92291357143896 | `...WorldItems.Scanner` | 0.998 × 0.605 × 0.520 |
| Data Tape | 84504348731695 | `ServerStorage.Assets.IndexOnly.DataTape` (the game never spawns it) | 1.100 × 0.178 × 0.720 |

- Each is a Model of flat-coloured MeshParts; `Handle` is anchored and colliding (the PrimaryPart),
  the rest are unanchored, massless, non-colliding and welded to it (`VisualWeld`), like
  `Lunar_MRE`. CollisionFidelity Box. Attributes `SourceAssetId`, `Brief`. No SurfaceAppearance
  came with the import.
- Blender's Z-up came through as Roblox Y-up: the Scanner's screen faces up, the tape lies flat.
- **Check (Edit mode):** the place's own `ItemModelFactory.CreateWorldItem` builds all three from
  the templates (Model, `Handle`, 6–8 parts) and prints no warning, so the placeholder warnings
  should be gone in Play; a Play wasn't run (Studio is shared with the main session) `(verify)`.
- **Lobby Index:** dumped with the dump tool's field-item sources and built with
  `build_index_models.py`. The Index camera looks from the front, so `IndexConfig.MODELS` tilts the
  Scanner 55° and the tape 70° toward it (`PITCH_DEGREES`, after a 180° turn for the tape so its
  label ends up on top).

## Install steps

For a re-export:

1. `exec` the build script with `export_all()` in the live Blender (or headless `--export`): writes
   `assets/models/field-items/<Item>.fbx` and `install-spec.json` (part name to palette colour and
   Roblox material).
2. The human uploads with their own key:
   `python -B tools/model-install/upload_fbx_open_cloud.py --only FieldItem_Flare,FieldItem_MedGel,FieldItem_Scanner,FieldItem_DataTape`.
3. Claude fills `UPLOADS` and `SPEC` in
   [install_field_items.luau](../../tools/model-install/install_field_items.luau) and runs it in the game
   dev place's Edit DataModel: `ServerStorage.Assets.ItemModels.WorldItems.Flare / MedGel / Scanner`
   and `ServerStorage.Assets.IndexOnly.DataTape`.
4. Index models: run [dump_index_models.luau](../../tools/index-models/dump_index_models.luau) with
   `ONLY` set to the four ids (they are optional sources), save the output, then
   `python -B tools/index-models/build_index_models.py <dump>`. The mapping in `lobby.project.json`
   is already there.

## Icons

From [color_icons.mjs](../../tools/ui/color_icons.mjs) (`flare`, `medGel`, `scanner`, `dataTape`, and
`chunk` / `crystals` for the ores), rasterised at 256 px with headless Chrome:

```bash
node tools/ui/color_icons.mjs
"C:/Program Files/Google/Chrome/Application/chrome.exe" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 --window-size=256,256 --screenshot=<out.png> <page with <img src="X.svg" width=256>>
```

They use the models' colours. Uploaded 2026-11-18 through Studio's `upload_image` (a temporary
`python -m http.server` on 127.0.0.1:8765, since stopped); all are Image assets:

| Icon | Asset ID | Wired in |
| --- | --- | --- |
| Flare | 80757747852860 | `HUDConfig` `itemIcons` (hotbar and fabricator cards) |
| MedGel | 132806921870714 | `HUDConfig` `itemIcons` |
| Scanner | 128437403053580 | `HUDConfig` `itemIcons` |
| OreSilver | 131774332855252 | `GameConfig.CRAFTING.MENU.UI.ICONS.MATERIALS.Silver` |
| OreRosalite | 104413526951775 | `...MATERIALS.Rosalite` |
| OreVeridite | 135557788834732 | `...MATERIALS.Veridite` |
| DataTape | 98322360930278 | No slot today: tape notices and the Index use text and the 3D model. |

## Effects

Templates are Folders in the game place's `ReplicatedStorage.Shared.Assets.VFX`, built through the
Studio MCP from the raid-landing texture set already uploaded
([test-raid-drop-landing](test-raid-drop-landing.md#textures-and-uploads)), so nothing new was uploaded.
Each holds Attachments with emitters; an emitter with an `EmitCount` attribute bursts once, the rest
run at their Rate; `PerformanceOptional` ones are off in Performance Mode.

- **FlareFX** (pink `#FF7896`, hot `#FFE4EC`, deep `#C2185B`):
  - `Flight`: a 0.35 s StreakTrail between two attachments, a head glow and 50/s sparks with drag.
  - `Burn`: a breathing WideGlow (performance optional), a four-point flare star at 14/s, a spark
    fountain (24/s, falling back), and thin grey smoke at 3/s (performance optional).
  - Mounted on the server's flare part by the controller: flight on appear, burn on `FlareLanded`.
  - Pink reads mauve under the place's cyan ColorCorrection (`#a2e9ff`), so the burn glow runs at
    Brightness 4 and redder at the core.
- **MedGelHealFX** (gel `#60E08E`, mint `#CFFFE0`, deep `#1E7A45`): motes and four-point sparkles
  rising from the feet, a glow pool burst at the start, a soft body glow and a green PointLight
  (both performance optional). On the healing player's root part while `MedGelHealing` is true.
- **SapperLatchFX** (toxic `#6EFF78`, lime `#D8FF6A`, deep `#0E4A1A`): a glow, a flickering
  LensStreak crackle and rising motes on the root part, plus a green PointLight. 26 particles a
  second; at most two Sappers.

Budget: a burning flare runs about 47 particles a second, so twelve flares at once (four players,
three each) would pass the mobile guide of about 100 a second; Performance Mode drops the glow and
smoke. `(verify)` on the test phone.

## Sapper tell

[SapperTellController](../../src/client/Controllers/SapperTellController.luau) watches every
`Enemy`-tagged model's `EnemyState`. While it is `Latched`:

- a Highlight in `ENEMIES.LATCH.PRESENTATION.PULSE_COLOR` whose fill breathes between
  transparency 0.85 and 0.45 every 0.55 s (one repeating tween), outline at 0.35;
- `SapperLatchFX` on the root part, its light dipping to 35 % between pulses;
- the `sapper_drain` loop on the root part, fading in over 0.4 s while its pitch climbs from 0.9 to
  1.3 over 8 s (one tween), so a Sapper left on the generator sounds worse the longer it stays.

The generator fuel-bar marker is the UI artist's layout and is not built here.

## Sounds

Prompts and takes in [manifest.json](../../assets/audio/sfx/manifest.json); slots in
[SoundCueConfig](../../src/shared/Config/SoundCueConfig.luau):

| Sound | Slot | Plays |
| --- | --- | --- |
| `flare_throw` | cue (3D) | When a thrown flare appears, at its start point. |
| `flare_burn` | loop (3D, roll-off 6–70) | On a landed flare for its 40 s. |
| `medgel_heal` | cue (3D) | When a player's `MedGelHealing` turns on, at their root part. |
| `scanner_ping` | cue (2D) | When the local player's `ScannerPingExpiresAt` changes to a future time. |
| `sapper_drain` | loop (3D, roll-off 10–160) | On a latched Sapper (see above). |

## Open questions

- Flight looks: the server's flare is a 0.5 × 0.5 × 1.4 Neon block. The client could hide it and
  show the Flare model instead (the crafting preview copy is in ReplicatedStorage); not done, to
  keep the server code untouched.
- None of the effects or sounds has run in a playtest yet `(verify)`: the flare's arc of sparks,
  the heal on a moving character, the Highlight on a Sapper in game lighting, the loop volumes.

Sources: the files linked above; Studio MCP reads of the game dev place (114300851838412),
2026-11-18; the task brief from the main session (chat, 2026-11-18).

## Scanner Tool template (2026-11-22)

The Scanner became a held hotbar tool ([playtest spec](../specs/playtest-2026-11-22-features.md)
part 3). `ServerStorage.Assets.ItemModels.Tools.Scanner` was made in the game dev place's Edit
DataModel from `ItemModels.WorldItems.Scanner`: the model's `Handle` MeshPart and its seven welded
parts moved into a `Tool` named `Scanner` (default grip, `RequiresHandle`). The world-item model
stays for the Index. **Unsaved until the human saves the place.**
