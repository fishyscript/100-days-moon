# Fabricator menu — approved runtime layout

Implemented by Codex on 2026-10-20 (offline, no Studio or Figma access), reviewed by Claude. The human's approved implementation brief and checked-in [desktop ready](../../assets/concepts/fabricator-menu-2026-10-20/figma-draft/desktop-ready.png), [desktop shortage](../../assets/concepts/fabricator-menu-2026-10-20/figma-draft/desktop-short.png), and [phone ready](../../assets/concepts/fabricator-menu-2026-10-20/figma-draft/phone-ready.png) supersede the ClassUI-copy layout in the earlier [spec](../specs/fabricator-menu.md). Art and font sources: [HUD design system](../ui/hud-design-system.md).

## Ownership and flow

[FabricatorMenuLayout](../../src/client/UI/FabricatorMenuLayout.luau) creates an initially disabled `FabricatorUI` in PlayerGui, with `ResetOnSpawn=false`, `IgnoreGuiInset=true`, `ScreenInsets=DeviceSafeInsets`. It completes the replacement before removing same-name ScreenGui clones from PlayerGui; it never binds the old ClassUI tree or changes StarterGui. A failed constructor destroys its partial tree. There is no fallback UI: the old world-space `ResourceMatrixHologramUI` was retired on 2026-10-20 (see [Hologram retired](#hologram-retired-2026-10-20)). If the menu fails to build or bind, [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau) cleans up the partial binding and any same-name ScreenGui, warns once that the menu is unavailable this session, and sends `CraftingSessionRequest {action=Exit}` (after `ClearPreview`) whenever a session is or becomes active, so the server never keeps a stuck session.

[FabricatorMenuView](../../src/client/UI/FabricatorMenuView.luau) paints typed layout references from [FabricatorMenuRules](../../src/shared/Modules/FabricatorMenuRules.luau). Filters retain category headers; a hidden selection becomes the first visible recipe, or nil for an empty result. The controller sends only the existing `CraftingRequest {recipeId}` and `CraftingSessionRequest {action=Exit}` packets. It retains cooldown, in-flight, shared-material, discovery, stock, onboarding and prerequisite checks. Server authority is unchanged. [Controller](../../src/client/Controllers/CraftingUIController.luau), [rules](../../src/shared/Modules/FabricatorMenuRules.luau).

The centre contains no UI illustration, viewport or background. Selection still calls `CraftingFlowController.SetSelectedRecipe(recipeId, locked)` / `ClearPreview()`. Q/gamepad B remain owned by the flow's exit binding; E activates the craft action. Keyboard hints follow `PreferredInput`. The flow's exit button (`CraftingFlowGui.ExitButton`) shows only in the Output (take-item) stage; while browsing, the menu's Back owns exit. [View](../../src/client/UI/FabricatorMenuView.luau), [flow controller](../../src/client/Controllers/CraftingFlowController.luau).

Opening/closing, staggered rows, hover/press, rejection shake and reduced-motion fades use [FabricatorMenuReveal](../../src/client/UI/FabricatorMenuReveal.luau). A pending snapshot is painted before interaction becomes available, including after focus loss or resizing. Server rejection feedback starts after state repaint. Binding cleanup disconnects engine signals and deactivates packet callbacks; removed WorldItems are removed from the connection registry. [View](../../src/client/UI/FabricatorMenuView.luau), [controller](../../src/client/Controllers/CraftingUIController.luau).

## Instance tree

The following names are created by the [layout builder](../../src/client/UI/FabricatorMenuLayout.luau). Hidden templates remain under their lists; runtime rows have recipe/material IDs and category attributes.

```text
FabricatorUI
└─ Main (transparent)
   ├─ TopInfoH
   │  ├─ LineL / LineR / TypeT / ItemT
   │  └─ StatusH → Bck / Dot / T
   ├─ ListF
   │  ├─ Paper / Arrows / TitleT / SubtitleT
   │  ├─ FiltersH → AllB / WeaponsB / MiningB / SuitB → T
   │  └─ ScrollingFrame + UIListLayout
   │     ├─ HeaderTemp / Category_<id> → T / Underline
   │     └─ ItemTemp / <recipeId>
   │        ├─ Back / Selected → Back / Notch
   │        ├─ IconI / NameT
   │        └─ MarkH → Dot / T
   ├─ DetailsF
   │  ├─ Paper / Arrows / TitleT / SubtitleT
   │  └─ BodyH (scrolling)
   │     ├─ DescriptionT
   │     ├─ StockH / UnlockH → NameT / ValueT
   │     ├─ MaterialsHeader → T / Underline
   │     ├─ MaterialsH + UIListLayout
   │     │  └─ MatTemp / Material_<id>
   │     │     ├─ Back / NameT
   │     │     ├─ ValueH → Dot / ValueT
   │     │     └─ Track → Fill
   │     └─ HintT
   └─ BottomButtons
      ├─ LineL / LineR
      ├─ BackB / CraftB → T
      └─ BackHintT / CraftHintT
```

## Camera fix (2026-10-20)

`GameMap.Cams.FabricatorMarker` is a camera pose that looks at the machine. The
menu camera used its LookVector as the direction from the item to the camera,
so it was placed behind the fabricator and the visibility guard pulled it into
the body (the human's "camera is inside the crafting part"). The flow controller
now calls `FabricatorMenuCamera.GetMarkerDirection`, which reverses it; a rules
test uses the marker and HoverPart measured in the dev place.
[FabricatorMenuCamera](../../src/shared/Modules/FabricatorMenuCamera.luau),
[test](../../src/server/Tests/FabricatorMenuCameraTests.luau). (verify) Framing in Play.

The hand copy of the lobby `ClassUI` that the human pasted into `StarterGui` as
`FabricatorUI` was moved to `ServerStorage.ModelBackups.FabricatorUI_ClassUICopy_2026_10_20`
(Claude, Studio Edit), so no respawned copy can share the code-built GUI's name.

## Hologram retired (2026-10-20)

Step 5 of the [spec](../specs/fabricator-menu.md), after the Studio playtest above passed.

- **Removed (client):** the legacy `ResourceMatrixHologramUI` path in [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau) (glitch reveal, recipe cards, viewport previews, material strip, capacity footer; about 2,000 lines) and the fallback to it. In [CraftingFlowController](../../src/client/Controllers/CraftingFlowController.luau): the recursive hologram lookup, SurfaceGui `AlwaysOnTop` handling and the ScreenGui position parallax. `findResourceGui` now returns only `FabricatorUI`.
- **Removed (config):** `CRAFTING.CAMERA_MARKER_NAME`, `RESOURCE_UI_NAME`, `RESOURCE_UI_ROOT_NAME`, `LOW_RESERVE_MAX_UNITS`, `PARALLAX_MAX_X_SCALE` / `_Y_SCALE`, `CRAFTING.PREVIEW.PADDING` (the rest of `PREVIEW` still lights the hotbar item viewports in [HotbarItemPreview](../../src/client/UI/HotbarItemPreview.luau)), and every `CRAFTING.UI` key except `FLOW_TEXT_MIN_SIZE` / `MAX_SIZE`, `FLOW_STROKE_THICKNESS_PIXELS`, `OPEN_SOUND_NAME`, `CLICK_SOUND_NAME`, `CLICK_SOUND_RETRIGGER_SECONDS` and `OPEN_GLITCH_KEYFRAMES` (the generator billboard's [HologramReveal](../../src/client/UI/HologramReveal.luau) still reads it). [GameConfig](../../src/shared/Config/GameConfig.luau).
- **Server:** [CraftingFlowSystem](../../src/server/Systems/CraftingFlowSystem.luau) now requires `GameMap.Cams.FabricatorMarker` (the marker the client frames with) instead of `CraftingUIMarker` to start a session, and still closes sessions if it leaves Workspace.
- **Tutorial:** [TutorialGuidance](../../src/shared/UI/Foundation/TutorialGuidance.luau) `getCraftingControl` targets the menu: `BottomButtons.CraftB` when the recipe's row is selected and available, else the row in `ListF.ScrollingFrame`. Before this it still looked for hologram cards and found nothing.
- **Tools:** the camp installer contract no longer reads `CAMERA_MARKER_NAME`; its verifier requires `FabricatorMarker` ([builder](../../tools/model-install/build_camp_install_spec.py), [verifier](../../tools/model-install/verify_camp_machines.luau)). The recorded `camp-install-spec.json` keeps its `legacyCameraMarker` entry so its `specId` still matches the installed folder. The [Studio presentation probe](../../tools/onboarding/studio-presentation-probe.client.luau) reads `FabricatorUI` rows.
- **Studio leftovers (for the human; agents did not edit Studio):** `StarterGui.ResourceMatrixHologramUI` (SurfaceGui, authored `Enabled=false`, adorned to `GameMap.CraftArea.DisplayPlane`) and `GameMap.Cams.CraftingUIMarker` are unused by code. Delete them in the dev place, and later in the published place. `DisplayPlane` is referenced by no script; it is likely the hologram's screen (verify before deleting).
- **Playtest (Claude, dev place, 1202×608 viewport):** fast mode + `SkipOpening` + `DeliverCoal:2`, prompt opened with the camera turned to the console. The menu built and opened (Lunar Bracelet T1 ready, camera Scriptable on the machine, flow exit button hidden), E crafted it (coal 3→0, output on the plate) and showed `PRESS [Q] TO EXIT`, and Q restored the camera, prompts and GUI with no preview left. No crafting or menu errors. The first run caught `HotbarItemPreview` reading the removed `CRAFTING.PREVIEW` (HUDController failed to init); the table was restored before commit.

## Responsive and asset choices

One `AbsoluteSize` connection interpolates configured phone/desktop metrics by height, with clamping and width bounds. Desktop panels are 500×760 at y196/margin44; phone panels are 240×250 at y70/margin10. Tests check 1920×1080, 1024×768 and 844×390, panel/button bounds, a clear centre, rows ≥44 px and text ≥11 px. Phone subtitles and UnlockH are hidden to match the approved phone image; the details body scrolls for longer material lists and the shared-material hint. Native glyph wrapping and appearance remain (verify). [Builder](../../src/client/UI/FabricatorMenuLayout.luau), [behavior tests](../../tools/fabricator-menu/controller-cases.luau).

Panels/rows/toggles use Stretch; icons use Fit. The supplied HUD assets and Inter family are reused. Oxygen uses `134499697955505`. Rifle Battery uses the allowed bracelet placeholder because the Recharge image's battery appearance could not be visually verified without native/asset access. Locks use plain `LV n` because the emoji's Inter rendering is unverified. Native art loading, battery replacement and lock glyph choice remain (verify). [Builder](../../src/client/UI/FabricatorMenuLayout.luau), [view](../../src/client/UI/FabricatorMenuView.luau), [HUDConfig](../../src/shared/Config/HUDConfig.luau).

## Configuration

All layout values are in [GameConfig.CRAFTING.MENU](../../src/shared/Config/GameConfig.luau):

- `SCREEN_GUI_NAME = "FabricatorUI"`, `CRAFT_KEY_CODE`, existing `CATEGORIES`.
- `UI.DESKTOP` / `UI.PHONE`: viewport, panel, header/name/pill, divider, filter, row/icon/mark, details/material and bottom-control metrics.
- `UI.ASSETS`, `UI.COLORS`, `UI.ALPHA`, `UI.FONT_ASSET`, `UI.DISPLAY_ORDER`, `UI.COMPACT_HEIGHT`, `UI.MIN_CENTRE_PIXELS`, `UI.PANEL_BUTTON_GAP`, `UI.BOTTOM_LINE_GAP`, `UI.MIN_TEXT_PIXELS`.
- Former view constants retained in `UI`: `MIN_TARGET_PIXELS=44`, `HEADER_HEIGHT_PIXELS=24`, `SHORT_SCREEN_PIXELS=380`, `DESCRIPTION_LINES=3`, `BODY_TEXT_PIXELS=14`, `TAP_MOVEMENT_PIXELS=12`. Approved copy supersedes obsolete panel labels; stock format remains in `TEXT.STOCK_FORMAT`.
- `TEXT`: `STATUS_READY/SHORT/LOCKED/STOCK/TIER/PREVIOUS/RESERVED/CRAFTING/WAITING`, `NEED_MATERIAL`, panel/row labels, `MATERIAL_NAMES`, `RECIPE_NAMES`, `HEADER_SPACING`, hint strings, and `LOCK_PREFIX`.
- Former flow constants retained in `CAMERA`: `VISIBILITY_TRANSPARENCY_THRESHOLD=0.95`, `VISIBILITY_PADDING_STUDS=0.25`, `VISIBILITY_MIN_DISTANCE_STUDS=0.1`, `REDUCED_FADE_SECONDS=0.12`.
- `MOTION.REDUCED_SECONDS=0.12`; panel names changed to `TopInfoH/ListF/DetailsF/BottomButtons`; existing timing remains, including `CLOSE_SECONDS=0.18`.

## Verification and remaining acceptance

Offline commands for this change:

```text
node tools/expedition-integration/run-rules-tests.mjs
node tools/fabricator-menu/run-tests.mjs
node tools/bug-reports/run-crafting-tests.mjs
node tools/expedition-integration/run-crafting-discovery-tests.mjs
stylua --check <touched Luau files>
```

The GUI runner executes the actual builder/view/controller using deterministic Instance/task/Tween doubles: 558 view checks, 292 controller checks (including tutorial guidance targeting), 47 initialization checks and 5 exit-presenter checks (counts as of the 2026-10-20 hologram retirement). The rules suite passes 574 menu checks, including filters, selection repair, deterministic shortages and status copy for all 128 overlapping-blocker combinations. Existing crafting/discovery suites pass and cover server authority, outputs, stock, recovery, discovery and input-layer behavior. Touched-file StyLua and diff whitespace checks pass. These are offline results, not Studio touch or rendering proof. [Tests](../../src/client/Tests/FabricatorMenuViewTests.luau), [rules tests](../../src/server/Tests/FabricatorMenuRulesTests.luau), [runner](../../tools/fabricator-menu/run-tests.mjs).

The camera lifecycle fixture got the `updateExitButton` stub (Claude), so the full rules command passes again. [Camera fixture](../../src/server/Tests/FabricatorMenuCameraTests.luau), [exit tests](../../tools/fabricator-menu/flow-exit-cases.luau).

Strict LSP checks with a fresh Rojo sourcemap report no errors in the new layout, view, reveal, rules, flow controller or changed tests. Whole dependency analysis is not clean: existing DecorCatalog and other dependency errors remain. After the hologram retirement, `luau-lsp analyze` (fresh `rojo sourcemap`, `tmp/class-menu-flow/globalTypes.d.luau`) reports no diagnostics in CraftingUIController, CraftingFlowController or CraftingFlowSystem; the seven legacy CraftingUIController errors went with the hologram code. TutorialGuidance keeps one older diagnostic on an unchanged line (`distanceLabel ~= nil`). [Controller](../../src/client/Controllers/CraftingUIController.luau).

Studio playtest (Claude, 2026-10-20, dev place, fast mode + `SkipOpening` + `DeliverCoal:2`,
1202×608 viewport): the menu builds and opens with the Lunar Bracelet T1 ready, the camera
sits on the marker side 11 studs out with the whole machine between the panels, Craft makes
the bracelet, and the arms animate and return to rest. Two fixes came out of it: camera
`MIN/MAX_DISTANCE_STUDS` 11/14 (was 5.5/12, which framed only the item) and desktop
`BODY_BOTTOM` 32 (was 62, which clipped `HintT`). Commit `911f155`.

Device check (Claude, 2026-10-20, Studio device emulator): phone (749×381) matched the
approved phone frame; the material dot was moved next to its value (`cb4b373`). Tablet
(1374×1031, 4:3) hid the machine behind 481 px panels, because metrics scaled by height
only. `GetMetrics` now interpolates by the tighter of width and height, while panel height
still follows the screen height; the camera's distance bounds grow by
`MENU.CAMERA.REFERENCE_ASPECT / aspect` (16:9 reference) on narrower screens. Tablet result:
368×723 panels, camera 14.7 studs, whole machine in view. Desktop and phone are unchanged.

Studio-only acceptance (verify): compare phone/tablet/desktop screenshots with the approved PNGs; confirm Inter glyph widths, truncation, asset permissions/appearance, safe insets, real scrolling, touch chips/buttons, gamepad navigation and Q/B/E; verify reveal timing, reduced motion and sounds; verify the real fabricator/preview camera framing, build/pickup/reopen cycle, respawn/streaming, cleanup and idle profiler behavior. No native or published claim is made. Sources: approved images above, [original acceptance spec](../specs/fabricator-menu.md), and the offline test boundaries above.
