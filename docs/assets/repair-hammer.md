# Repair Hammer

The art for the crafted Repair Hammer ([spec](../specs/repair-hammer.md)). Using the
fabricator output once lets a player repair the shield generator three times faster
(`REPAIR_PERCENT_PER_SECOND_HAMMER` 4.5 % against 1.5 % by hand, spec "Goal").

It is shown in three places: the fabricator menu's 3D preview, which spins the item
(`cacheItemFraming` in [CraftingFlowController](../../src/client/Controllers/CraftingFlowController.luau)),
hovering on the build plate as the output the player walks up to and Uses, and a small
hotbar-style viewport ([HotbarItemPreview](../../src/client/UI/HotbarItemPreview.luau)). It
is never held, so no grip pose matters (task brief, chat 2026-11-15).

## Status (2026-11-15)

**Look approved** by the human in chat on 2026-11-15 ("Looks right"), with the sage cheek
panels as rendered. **Uploaded and installed in the game dev place** the same day:

- Open Cloud Model asset **111447222130035** (`tools/model-install/uploaded-assets.json`,
  uploaded by the human with `--only RepairHammer`). Inside: one MeshPart `Handle`, mesh
  `rbxassetid://121154788199454`, with a SurfaceAppearance (ColorMap `108854526019673`,
  MetalnessMap `129959946373262`, RoughnessMap `73015933928067`).
- Installed by Claude through the Studio MCP as the Tool
  `ServerStorage.Assets.ItemModels.Tools.RepairHammer` in the Team Create "Game" place
  (114300851838412): the `Handle` scaled ×0.01 from Open Cloud's centimetre import to
  0.318 × 2.760 × 1.161 studs, CollisionFidelity Box after parenting, `CanBeDropped` false,
  attribute `SourceAssetId`. It lives in the place, like the other tool templates
  ([ITEM_MODELS](../ITEM_MODELS.md)), not in Rojo.
- **Emissive fix:** the import gave the SurfaceAppearance an EmissiveMap of `rbxassetid://5`,
  which doesn't exist, so Studio refused to build the PBR textures ("Unable to generate …
  SurfaceAppearance", "Failed to upload TexturePack"). EmissiveMap isn't scriptable, so the
  SurfaceAppearance was rebuilt with only the three maps above; the errors stopped. A
  re-upload needs the same fix, or an FBX exported without the emissive texture. Script:
[build.py](../../assets/models/repair-hammer/build.py). Renders:
[repair-hammer-sheet.png](../../assets/models/repair-hammer/repair-hammer-sheet.png) (front,
side, top, three-quarter, head close-up, unlit palette, hotbar sizes, scale against the
current tools) and
[repair-hammer-three-quarter.png](../../assets/models/repair-hammer/repair-hammer-three-quarter.png).

## Look

- An engineer's lunar claw hammer, realistic but clean. Forged steel head: round crowned
  striking face (polished), a round bell stepping down to an octagonal neck, a flat-cheeked
  block around the eye, and a curved claw split by a V slot. The shaft end and wedge show in
  the eye on top. Fluted steel shaft flaring into the head. Charcoal ribbed grip with a swell
  and a flared pommel. ([build.py](../../assets/models/repair-hammer/build.py) `build_head`,
  `build_tines`, `build_shaft`, `build_grip`, `build_eye`)
- Camp-machine family accents ([fabricator](fabricator.md)): a yellow ferrule with two steel
  hex bolts where the grip meets the shaft, a thin orange stripe round the pommel, and on both
  cheeks a thin sage power-assist panel with a cyan glow window and two yellow bolts. Both
  cheeks match because the menu preview spins the item.
- Built against what the human rejected on 2026-10-18: no stacked boxes, no soft toy
  rounding, no chunky proportions ([shuttle brief](shuttle-selene-12.md#look)). The head,
  shaft and grip are lofted skins; the stripe, the flutes and the polished face are colour
  bands of those skins. The cheek panel stands 0.011 studs proud, thinned from 0.026 so it
  reads as an inlay, not a plate stuck on (`build_assist`).
- Proportions follow a real 16 oz claw hammer: the head is 0.42 of the length, the grip
  about 40 % (`HEAD_*`, `build_grip` in the script).
- Alternative not taken: sand cheek panels. They read more strongly but look like a label;
  `RH_PLATE=Sand` renders them.

## Units and contract

- 1 Blender unit = 1 stud, Z up, striking face -Y, claw +Y. Origin at the centre of the
  bounding box's bottom (the pommel end); the shaft axis is 0.028 studs toward the face from
  it (`ShaftAxisBottom` in [markers.json](../../assets/models/repair-hammer/markers.json)).
- Roblox conversion `(-Bx, Bz, By)`: the shaft runs along Roblox Y and the head along Roblox
  Z, the same layout as the starter Pickaxe (task brief sizes).
- Code contract: `ServerStorage.Assets.ItemModels.Tools.RepairHammer` must be a `Tool` with
  a direct `BasePart`/`MeshPart` child named `Handle` ([ITEM_MODELS](../ITEM_MODELS.md#tool-templates)).
  The model is **one Blender object named `Handle`**, so it becomes one MeshPart with that
  name. Ground and crafted tool clones get a runtime collider capped at 8 studs per axis
  (`GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS` in [GameConfig](../../src/shared/Config/GameConfig.luau)),
  well above this model.
- `markers.json` holds the striking face, head centre, claw tip, grip centre and both glow
  windows in Blender coordinates and as Roblox offsets from the bounding-box centre (where an
  imported MeshPart's origin is assumed to land, `(verify)`).

## Texture approach

One material, `RepairHammer_Palette`, on a 256 px atlas of 4 × 4 cells. Each face's UVs sit
in the middle 30 % of its colour's cell. Four maps share the layout:
`RepairHammer_Color.png`, `_Metalness.png`, `_Roughness.png` and `_Emissive.png`
([build.py](../../assets/models/repair-hammer/build.py) `CELLS`, `write_atlases`).

| Cell | Colour | sRGB | Metal / rough | Source |
|---|---|---|---|---|
| 0 | Steel | #747372 | 0.30 / 0.40 | palette.json `Steel` |
| 1 | Machined (face, claw tips) | #A19F9B | 0.50 / 0.30 | derived, Steel lightened `(verify)` |
| 2 | SteelDark (flutes, eye) | #4D4F50 | 0.30 / 0.45 | palette.json `PanelFasteners` |
| 3 | Bolts (ferrule bolts) | #787776 | 0.45 / 0.32 | palette.json `Bolts` |
| 4 | Charcoal (grip) | #3B3F42 | 0 / 0.62 | palette.json `Charcoal` |
| 5 | Sage (cheek panels) | #737A65 | 0 / 0.47 | palette.json `Sage` |
| 6 | Sand (unused) | #B4A186 | 0 / 0.47 | palette.json `Sand` |
| 7 | Yellow (ferrule, panel bolts) | #D2992D | 0 / 0.47 | palette.json `Yellow` |
| 8 | Orange (pommel stripe) | #BC6E3F | 0 / 0.47 | palette.json `Orange` |
| 9 | Cyan (glow windows, emissive) | #5BF2FA | 0 / 0.22 | palette.json `Cyan` |
| 10 | Recess (window frames, wedge) | #090908 | 0 / 0.60 | palette.json `Recess` |

Palette: [shield-generator/palette.json](../../assets/models/shield-generator/palette.json).
Steel metalness is 0.30, below the family's Metal 0.60
([gen_kit.py](../../assets/models/shield-generator/gen_kit.py) `material`). At 0.60 the head
rendered nearly as dark as the grip and was hard to tell apart on the hotbar.

The family installers give each object one flat colour, and the shuttle kept that rule to
avoid uploading textures ([shuttle brief](shuttle-selene-12.md#changes-from-the-spec)). The
hammer differs because tools are single textured MeshParts (task brief). So it needs its maps
in Studio:

- The FBX embeds the colour texture (export round-trip check). The GLB carries base colour,
  metallic-roughness and emissive. Whether Import 3D or the Open Cloud FBX upload builds a
  `SurfaceAppearance` from them is `(verify)`; otherwise upload the PNGs and set
  `ColorMap`, `MetalnessMap` and `RoughnessMap` by hand.
- A single MeshPart can't be Neon, so the glow window is a bright colour cell. Whether
  Studio uses the emissive map is `(verify)`. If the window doesn't read in game, split the
  cyan faces into a second Neon MeshPart welded to `Handle`.

## Mesh report

From [mesh-report.json](../../assets/models/repair-hammer/mesh-report.json):

- **2,780 triangles** (budget 3,000), 1,430 vertices, **1 object (`Handle`)**, 1 material,
  no zero-area triangles.
- **0.318 × 1.161 × 2.760 studs** in Blender X × Y × Z, which is Roblox X 0.318 × Y 2.760
  × Z 1.161. For comparison: SpaceKnife 0.46 × 2.50 × 0.35, starter Pickaxe 0.38 × 4.03 ×
  2.79 (task brief).
- Triangles by colour: Steel 1,144, Charcoal 888, Yellow 224, Machined 208, Sage 96,
  SteelDark 72, Bolts 64, Recess 36, Orange 24, Cyan 24.
- Export round trip: the FBX reimports as one mesh named `Handle` with the same triangle
  count, one material, one UV layer and the embedded colour texture; the GLB holds one mesh
  named `Handle`.

## Rebuild

```powershell
python -B assets/models/poi-kit/run_build.py assets/models/repair-hammer/build.py
```

`--quick` renders small and fast, `--geometry-only` skips renders, `--no-export` skips the
.blend, FBX and GLB. About a minute on the GPU. All outputs stay in
`assets/models/repair-hammer/`; per-view renders go to its ignored `.runtime/renders/`.

## Open questions

- Whether the cyan window reads in game without a Neon part (verify on a phone). The
  colours in normal game lighting weren't judged closely: the build-plate view was blocked by
  the fabricator arms in a scripted first-person session.
- `Machined` is derived, not sampled from a reference `(verify)`.
- Upload: `tools/model-install/upload_fbx_open_cloud.py` lists this FBX as `RepairHammer`
  (added 2026-11-15), so `--only RepairHammer` uploads it once the look is approved.

Sources: `assets/models/repair-hammer/build.py`, `mesh-report.json`, `markers.json`,
`repair-hammer-sheet.png`; [repair-hammer spec](../specs/repair-hammer.md);
[ITEM_MODELS](../ITEM_MODELS.md).
