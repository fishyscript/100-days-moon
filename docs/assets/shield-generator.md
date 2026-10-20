# Shield generator (MK1–MK5)

The camp's shield generator, one model per upgrade level. Upgrading swaps the
whole model ([ShieldGenerator](../systems/ShieldGenerator.md)). These replace
the part-built models made in Studio over the summer.

## Look

- **Style:** chosen by the human from generated reference images, not from a
  written style. Clean Roblox-asset look: flat colours, wide soft chamfers,
  bolted panels, hoses with collars, a charcoal plinth on chunky bolted feet.
  The human rejected, in turn: stacked Studio parts, smooth toy rounding, a
  chunky stylized look, and a first "realistic" Blender sample
  (`assets/models/shield-generator/sample-mk1-hero.png`). Source: chat,
  2026-10-19.
- **Palette:** sage and sand panels, charcoal structure, yellow safety
  hardware, a faded orange stripe, cyan glow. Exact colours in
  `assets/models/shield-generator/palette.json`.
- **Progression:** the human asked for a more dramatic step per level ("They
  look too similar"), so each level changes silhouette, core and materials:
  MK1 field unit (porthole core), MK2 reinforced (glass core column), MK3
  exposed core (crystal in clamps, floating ring), MK4 projector (raised
  sphere core, two rings, forks), MK5 aegis spire (floating crystal, three
  rings). The human asked that MK4's core be "at least as big and bright as
  MK3's crystal". Source: chat, 2026-10-19;
  `assets/concepts/shield-generator-2026-10-19/lineup-v2/lineup.png`.

## References

`assets/concepts/shield-generator-2026-10-19/`: MK1 six views in the folder
root, MK2–MK5 in `mk2/`–`mk5/` (each: three-quarter master, front, back, left,
right, top, sheet, notes). Rule from the human: build "exactly as the images
show". Where views disagree, the master wins, then the front view.

## Units and contract

- 1 Blender unit = 1 stud, Z up, front (fuel intake) −Y, origin at the base
  centre on the ground. Roblox: front −Z, GeneratorRoot at the base centre.
- One single-material object per future MeshPart, prefix `GEN_`.
- Animatable parts are separate objects with their origin on the pivot:
  `GEN_Anim_<Role>_<Material>`, indicator bars `GEN_Indicator_Low/Medium/Full_Neon`.
  Multi-colour moving parts share one pivot and are listed as one group in
  each level's `pivots.json`. No generator animation code exists yet.

## Status (2026-10-20, overnight)

Modeled and exported (FBX + GLB); **not yet in Studio**. Measured in each
level's `mesh-report.json` and `compare.json` (silhouette IoU against the
references):

| Level | Folder | Size X × Y × Z (studs) | Triangles | Master IoU |
|---|---|---|---:|---:|
| MK1 | `assets/models/shield-generator/` | 10.0 × 7.19 × 8.85 | 7,984 | 0.91 |
| MK2 | `…/mk2/` | 10.88 × 7.11 × 9.67 | 9,998 | 0.93 |
| MK3 | `…/mk3/` | 12.37 × 11.21 × 11.03 | 11,866 | 0.85 |
| MK4 | `…/mk4/` | 9.17 × 6.63 × 12.15 | 11,284 | 0.82 |
| MK5 | `…/mk5/` | 15.13 × 15.13 × 18.08 | 18,638 | 0.82 |

- Heights keep the approved lineup's ratios, scaled so MK1 is 10 studs wide
  (MK1 is 8.85 tall; the old MK1 was 11.8). One `MODEL_SCALE` per build script.
- MK1's depth follows the master and side views, not the square top view
  (the agent's overnight call; side IoU rose from 0.67 to 0.94).
- MK4 matches the master better than its front/side views: the references
  disagree on how its rings sit. MK5's later fix pass was rejected
  (`mk5/rejected-fixpass/`).
- Per-level differences that remain are listed in each level's README.

## In Studio (2026-10-20)

Installed in the game place (114300851838412). The human imported the five
FBX files natively. The native importer read the FBX units as centimetres, so
every import came in exactly 100× too large; the install tool now detects that
and scales each import down before fitting. Measured on the installed
templates: orientation fit 0° yaw with a largest error of 0.0019 studs, and
`ImportScaleCorrection = 100` on each template. The old templates and the old
camp `Visual` are in `ServerStorage.ModelBackups.ShieldGenerators_Pre2026_10_20`.

Playtest (Claude, Studio fast mode + `SkipOpening`): the server validated all
five templates at start, the camp showed the new MK1 at level 0, and fuel took
it to level 1 (48% fuel, shield radius 48, core light on, 5 power-reactive
Neon parts) with no generator errors. Levels 2–5 were checked only as
templates placed side by side in Edit mode, not by fuelling up in play
(a command-bar `require` gets a fresh module copy). Screenshots were taken in
the session, not saved to the repo.

## Studio import (how it was done)

Meshes can't be imported by script: `AssetImportService` isn't exposed to the
Studio MCP, and EditableMesh-made MeshParts are not saved with the place
(checked 2026-10-19). So:

1. The human imports the five FBX files with Studio's native File → Import 3D.
2. An agent runs `tools/model-install/` (see its README): it fits the import
   orientation, builds the five templates with `GeneratorRoot`, materials,
   colours, power-reactive Neon, a core PointLight and animation pivots,
   backs up the old templates to `ServerStorage.ModelBackups`, and swaps the
   art of `Workspace.GameMap.Generator.Visual`.
3. Then playtest charging and upgrading, take an in-game screenshot, and
   export the templates as `.rbxm` into the repo like the other native assets.

- **Uploaded asset IDs:** none yet.

Sources: `assets/models/shield-generator/README.md`, each `mkN/README.md`,
`tools/model-install/README.md`.
