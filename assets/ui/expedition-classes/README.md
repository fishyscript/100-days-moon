# Expedition Classes UI — Studio assembly

**Current Studio revision: 2.** The class list now scrolls with fixed-size rows and fits its visible height to the number of classes up to the available panel height. Stat tracks and fills are native segmented Frames. Every class has Selected/Unselected visual groups, and the unlock button has Affordable/Unaffordable groups plus vertical tween clearance. See [CONTROLS.md](CONTROLS.md) for the exact instance paths and future-controller contract.

[Figma UI kit](https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU?node-id=3-36)

This pass translates only the large left panel of the supplied reference into flat artwork and independently editable content. The astronaut preview, podium and preview controls are excluded.

## Deliverables

- `exports/desktop-preview.png`: assembled visual reference on a dark preview backdrop. Do not use this full screenshot as the Roblox UI.
- `exports/panel-chrome-desktop.png`: one background image containing texture, perimeter, corners, subpanel backgrounds, dividers and the fixed stat symbols.
- Four class-row background images, reused by every class.
- Independent class, StarDust and Med Kit icons.
- Empty and filled segmented stat-strip images, plus action-button artwork.
- `manifest.json`: Figma node IDs, dimensions, native text positions, sample content, assigned Roblox image IDs, and Studio paths.
- `qa.json`: exported pixel dimensions, alpha checks, content bounds and file hashes.
- `assemble-studio.luau`: reproducible Edit-mode instance construction, guarded to the intended place and against duplicates. It is not a runtime script.
- `update-studio-v2.luau`: apply after the initial assembly to create the current scrolling, native bars, state variants and action spacing. It changes instances only.
- `studio-edit-preview.png`: actual Studio viewport capture of the assembled panel.
- `studio-verification.json`: asset ownership, instance counts, load checks and representative button hit-test results.
- `studio-edit-preview-v2.png`: viewport capture after the revision 2 visual changes.
- `studio-verification-v2.json`: final scrolling, state, fill, input, scope and loading checks, with screenshot verification limits recorded.

## Roblox assembly

Use one interactive SurfaceGui parented to PlayerGui with its Adornee set to an authored world-space panel. Preserve the 1280 × 1024 desktop canvas ratio. Apply the overall pose and pointer response through the camera; the PNG artwork has no baked perspective. ImageLabel/ImageButton children and real text share the same SurfaceGui coordinate space and native hit targets.

Build one row template and clone it. The many Figma vectors used to author decoration are not a Roblox instance hierarchy. They become the exported PNGs. Keep labels, descriptions, balance, prices, selected state and fill amounts independently controllable.

The current fabricator source was checked at `src/client/Controllers/CraftingFlowController.luau`: `updateCraftingCamera` owns the camera-based SurfaceGui motion; `getPointerTarget` returns a centered target for touch and ReducedHudMotion. Reuse the presentation pattern without coupling the class menu to fabrication sessions or adding a second camera owner. All scripts stay in the repository and sync through Rojo.

These exports use uniform scaling. The panel chrome contains a fixed internal grid, so it is not a generic 9-slice image. For narrow or short phone views, compose a dedicated layout and matching chrome, retaining readable text and adequate projected touch targets. Phone layout is pending.

## Content and completion boundary

All six class names and the displayed Medic data are illustrative content from the supplied reference. They do not establish a launch roster, final balance, unlock costs or a datastore contract. No gameplay, purchase, inventory, or persistence implementation was added.

The UI is assembled in **UI for moon** (place 110046129315072), beside the existing hologram. The 20 × 16 × 0.2-stud Part is `Workspace.LobbyInteractables.ExpeditionClassMenu.DisplayPlane`; the 1280 × 1024 SurfaceGui is `StarterGui.ExpeditionClassesUI`, with its Adornee assigned to that Part. The Part is anchored, transparent, non-colliding and queryable for UI input.

All 16 component PNGs were uploaded through Studio MCP under the connected user `skardev21` (9868189322); the place belongs to group 751477154. All displayed artwork loaded in Edit and Play. Hover and disabled artwork were also displayed temporarily and verified loaded. Text has no detected clipping. Temporary client probes verified hover and Activated events for class rows, the primary action and close target; those probes were discarded when Play stopped. The original hologram remains intact. No script Source was edited and the place was not published.

Revision 2 contains 280 GUI descendants: 74 TextLabels, one TextButton, seven ImageButtons, 31 ImageLabels, 158 Frames, four UIStrokes, one ScrollingFrame, two UIListLayouts, one UIFlexItem and one UIScale. The added Frames are independently adjustable stat segments and explicit visual-state containers. Stat-strip PNGs remain in the export archive but are no longer used in the live UI. Text remains native; Roblox font sizes are adjusted for font metrics while retaining the Figma typography. Class selection, affordability switching, purchases, open/close behavior, click tween and camera parallax still need repo-owned controllers. Mobile layout, touch input, respawn lifecycle and published-experience asset permissions remain unverified.

Play-copy checks passed with 0, 2, 6 and 10 classes. Ten rows yield 1068px of content in a 636px viewport, with 432px of available scrolling; every row remains 410 × 96. Empty, 35% and full stat fills retain the original 330px strip width. The 60px action button sits in an 84px slot, leaving 12px above and below; a 1.1 scale leaves 9px on each side. Temporary input probes produced zero activations while disabled and one while enabled. The final Part placement and 27 protected header, footer and detail nodes matched the pre-edit baseline; no script or test instances remain.

## Source artwork

The texture was generated with the built-in image-generation tool, using the supplied reference. The original image in `source/panel-texture-generated.png` contains an opaque checkerboard margin; it is source material only. Figma crops a clean interior region, applies actual transparency, and constructs the crisp border and fixed panel geometry before PNG export. Do not upload the raw generated source.

Generation prompt: Create one front-on orthographic holographic panel shell in approximately 5:4 landscape format matching the reference's dark navy glass, subtle blue texture, thin cyan perimeter and short cyan corner brackets. Keep the interior empty and quiet. Remove all text, icons, controls, internal panels, imagery, scene background, people and perspective. Request transparent exterior and subtle translucent glass; verify exported alpha separately.
