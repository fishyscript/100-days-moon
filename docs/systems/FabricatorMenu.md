# Fabricator menu

## v3: level tabs, card grid, details card (2026-11-15)

Built by Claude from [fabricator-menu-v3](../specs/fabricator-menu-v3.md) and its Figma draft (the
human approved it on 2026-11-15: "Approve, build it"). The draft's open questions took what was
drawn: a red Exit, colour icons as images, catalog order, and the white Rescue prompt
([RescueSystem](RescueSystem.md#white-hud-prompt-2026-11-15)). No server, recipe or saved-data
change. The only server addition is the Studio-only `OpenFabricator` debug command
([StudioDebugHook](StudioDebugHook.md#openfabricator-2026-11-15)).

### What the player sees

- **Resource bar** (top centre, between the HUD's brush lines): one light status-bar chip per
  material the open level's recipes cost, in `FABRICATOR_MATERIAL_ORDER`. Each chip has an icon,
  a name and a count. An undiscovered material reads `???` and shows its icon as a black
  silhouette.
- **Level tabs** (left): `FABRICATOR` and "Build for your base", then one tab per generator level
  (1–5, `UI.LEVEL_COUNT`).
  - An unlocked tab counts its items ("4 Items", "1 Item") and shows a green dot when something
    on it can be crafted now.
  - A locked tab reads "Locked" and shows the lock glyph.
  - The open tab is light, with dark text. Locked levels can be opened: their cards show
    dimmed, tagged `Lv N`, and the heading reads "Reach Generator Lv N to build these".
- **Card grid** (centre): "LEVEL N" and "Pick something to build" (before a bracelet: "Craft a
  bracelet to unlock the rest"), then the level's cards in **catalog order**, so cards keep their
  places.
  - Each card has a colour icon on a light preview tile and its name (wraps, then shrinks to 11 px).
  - Its mark is a green dot (ready), or a tag: `Lv N`, a red `0 Left`, `Owned`, or `Needs T2`.
  - The selected card is light with dark text and stays readable when unavailable. Other
    unavailable cards dim.
- **Details card** (right, dark): the type line and a level badge, the name in capitals, the brush
  underline, a big icon preview, the description, an "Expedition Stock" bar, then "Costs" with one
  light row per material (icon, name, dot, have / need, and a green or red track).
  - Craft is pinned at the bottom; the body scrolls above it.
  - Craft reads `[E] Craft` (keyboard) or `Craft` when ready. Otherwise it is dim and names the
    reason: "Need 1 Iron", "Generator Lv 3", "Out of Stock", "Owned", "Needs T2", "Crafting…",
    "Take Item First".
- **Compact details** (screens under `COMPACT_MAX_HEIGHT`, 560 px, so phones): a small preview
  beside the name, the stock beside the Costs heading instead of the bar, and no levels
  subtitle.
- **Exit** (bottom centre, red): `[Q] Exit`, `[B] Exit` or `Exit`. It sends the existing Exit
  packet; Q and gamepad B stay with the flow controller's exit binding.
- **Dim:** the world behind the menu is dimmed (black at 0.55). The camera still frames the
  fabricator as before. The 3D preview on the plate is gone; the details card shows the item
  instead (spec decision 4). `CraftingFlowController.SetSelectedRecipe` is no longer called.

### How it works

- [FabricatorMenuLayout](../../src/client/UI/FabricatorMenuLayout.luau) builds the tree in code
  (names follow the Figma layers):

  ```text
  FabricatorUI
    DimF
    Main
      ResourcesF -> LineL, ChipsH -> MaterialTemp (hidden) + <materialId> (IconI, NameT, CountT), LineR
      LevelsF -> HeadingT, SubT, Line, ListH -> Level1..5 (slot) -> Card -> LevelT, SubT, MarkH -> Dot, LockI
      GridF -> HeadingT, SubT, Line, ScrollingFrame (UIGridLayout)
               -> CardTemp (hidden) + <recipeId> (slot, RecipeId attribute) -> Selected, Card -> ModelM -> IconI, MarkH -> TagF -> T, Dot; NameT
      DetailsF -> BodyH -> TopH -> InfoH -> TypeRowH -> TypeT, LevelBadge -> T; NameT; Underline
                                  ModelM -> IconI
                           DescriptionT, StockT -> NameT, ValueT, CostsH -> HeaderH -> HeadingT, StockT
                           CostTemp (hidden) + <materialId> -> IconI, NameT, ValueH -> Dot, ValueT, Track -> Fill
               CraftB -> T
    ExitB -> T
  ```

  `ModelM` holds an image (the colour icon), not a ViewportFrame. Tabs and cards are fixed slots
  with a centred `Card`, so hover and press scale about the centre.
- **Metrics:** `GetMetrics` still interpolates `UI.PHONE` → `TABLET` → `DESKTOP` by
  `min(width / 1920, height / 1080)`. The knots are the Figma frames' pixels.
  - Narrow phones scale the level and details columns down, to no less than `MIN_COLUMN_SCALE`,
    so the grid keeps `MIN_GRID_PIXELS`.
  - The grid picks its column count from `CARD_WIDTH`: 4 on desktop and on the 844 × 390 phone,
    3 on a 1024 × 768 tablet.
  - The flow controller still reads `BUTTON_*`, `TOAST_*` and `PILL_*`. The toast widths now keep
    it inside the grid column.
- **Text** uses capped `TextScaled` labels (the HUD rule) and fixed sizes for auto-sized chips, so
  the layout never measures text. A slow font download can't stall construction any more (the
  2026-10-31 hang).
- [FabricatorMenuView](../../src/client/UI/FabricatorMenuView.luau) paints a snapshot
  `{levels, level, selectedRecipeId, craftState, costs, resources, onboarding}` and reports
  `selectLevel`, `selectRecipe`, `craft`, `back` and `reject`. These are unchanged in kind:
  - pending snapshots during the open;
  - tap-versus-scroll;
  - focus loss;
  - reduced motion;
  - the E binding;
  - gamepad selection (it lands on the selected card).
- [FabricatorMenuRules](../../src/shared/Modules/FabricatorMenuRules.luau) adds `BuildLevels`
  (levels with catalog-order rows and ready counts), `ResolveLevel`, `ResolveLevelSelection` and
  `BuildResourceRows`. Marks gain `Owned` and `Tier`. The v2 `BuildList`, `ResolveSelection` and
  `MENU.CATEGORIES` were removed the same day (asked for in chat).
- [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau) keeps `menuLevel`.
  Each open resets it, so the menu opens on the selected recipe's level, or else on the first
  unlocked level with something ready. A level switch selects that level's first card unless the
  selection is already there. The oxygen lesson still opens on its recipe.
- **Oxygen spotlight:** with the status pill gone, the view flashes the first short cost row and
  puts the guidance chevron to its left, pointing right. With nothing short, it points at Craft.
  `SPOTLIGHT.POINTER_NAME` is now `FabricatorCostPointer`.
- [TutorialGuidance](../../src/shared/UI/Foundation/TutorialGuidance.luau) `getCraftingControl`
  points at Craft for the selected card, at the card otherwise, or at `LevelsF.ListH.Level<N>`
  while the recipe sits on another level.
- [FabricatorMenuReveal](../../src/client/UI/FabricatorMenuReveal.luau) reads `MOTION.CARDS_PANEL`
  (`GridF`) and `MOTION.DETAILS_DROP_NAME` (`BodyH`). The panel stagger is ResourcesF, LevelsF,
  GridF, DetailsF, ExitB.
- **Icons:** 13 item and 4 ore PNGs from [color_icons.mjs](../../tools/ui/color_icons.mjs)
  (`assets/ui/icons/color/png/`), plus a plain starter pickaxe, uploaded 2026-11-15.
  - The item IDs are in `HUDConfig.HOTBAR.ITEM_ICONS`; the HUD hotbar shows the same set (see
    [HUDController](HUDController.md#colour-item-icons-2026-11-15)).
  - The ore IDs are in `MENU.UI.ICONS.MATERIALS`, and the lock glyph is `ASSETS.LOCK`.
- **Copy:** menu text now says Generator (`SHIELD_LEVEL`, `STATUS_LOCKED`, `STATUS_RESERVED`). New
  keys: `LEVELS_*`, `LEVEL_*`, `GRID_*`, `BADGE`, `COSTS_TITLE`, `ROW_OWNED`. The keys only v2 used
  were removed.

### Checks (2026-11-15)

- **Offline:**
  - fabricator suites: view 585, controller 334, init 47, flow HUD 44, layout and motion 1,234
    (rewritten for v3);
  - FabricatorMenuRulesTests: 635;
  - debug command rules 157 and hook runtime 573;
  - every `tools/*/run-*.mjs` runner passes (72 of 72).
- **Strict luau-lsp:** no diagnostics in the changed modules.
- **Studio** (game place, solo, fast mode; the screen was locked, so there are no screenshots and
  no input):
  - `OpenFabricator` opened a real session. The client tree read the First-bracelet state: Level 1
    "1 Item", levels 2–5 locked, the bracelet selected, "Coal 4 / 3", "1 Left", `[E] Craft`.
  - After `CraftAndUse:0` it read Level 1 with four cards in catalog order: the bracelet tagged
    "0 Left", Craft "Out of Stock", the resource bar "Coal 1" plus an undiscovered Iron silhouette.
  - In-engine geometry with the real font (`Main` resized), at the 844 × 390 phone, the
    1024 × 768 tablet, a 1374 × 1031 4:3 tablet and the native 1365 × 768 window:
    - the columns don't overlap, the panels end above Exit, and Craft sits below the body;
    - every visible label reports `TextFits`;
    - columns are 124/414/262 and 176/480/300 px, matching the draft;
    - cards are 94 × 113 and 145 × 171.
  - At 667 × 375 the type line truncates with an ellipsis (by design). Desktop 1920 × 1080 was
    read once (205 × 242 cards, everything fits); later re-measures stuck on the previous size,
    an artifact of the locked screen.
  - No errors or warnings from the menu, crafting, rescue or guidance code.
- **Review** (a fresh Claude subagent; no blockers). Fixed and covered by tests:
  - **Resource chips:** their list layout moved onto an inner `ContentH` frame, so the bar's
    `OuterEdge` stays an overlay instead of a laid-out item.
  - **Spotlight:** it now waits for the whole open to finish. It used to be placed while the
    details card was still sliding in, about 30 px off on desktop.
  - **Owned upgrades:** an upgrade the player already has, or has passed, reads `Owned` instead
    of "Needs T0". This uses `CraftInput.owned` and `CraftingUIController._isUpgradeOwned`: the
    oxygen tier, or the held tool's tier in the same family. The opening bracelet stays
    craftable for unfunded crewmates.
  - **Short phones:** on screens down to 360 px tall the level tabs shrink their gap and then drop
    the divider line, so all five fit at 44 px.
  - **Tutorial hint:** reads "OPEN LEVEL N" when the arrow points at a tab.
  - **`StudioBeginSession`:** puts the player back if a real gate refuses the session.
- **Known:** on touch phones the refusal toast sits over the lower part of the grid for about 3 s.
  It doesn't block taps.
- **Grid fit** (after the on-screen check): the grid adds a column while the largest visible
  level's cards would overflow (`layout.cardCount`, set by the view), so cards keep one size
  across tabs. In a 1365 × 768 window, four cards now share one row instead of scrolling. Tablet
  keeps 3 columns (two rows fit). An item without a colour icon shows
  `MENU.UI.FALLBACK_ICON_ITEM_TYPE`'s (the T1 bracelet).
- **On screen** (Studio restarted, screen unlocked, the same day):
  - `OpenFabricator` showed the real menu at the native window size, matching the draft. The
    colour icons load.
  - E crafted the bracelet (Coal 4 → 1). The output stage took over and the session exited on
    its own about 2 s later.
  - Phone (844 × 390, `Main` resized) showed four cards in a row and the compact details card.
    Tablet (1024 × 768) showed 3 columns and two rows.
  - No console errors.
  - That check ran before the grid-fit tweak: Rojo stopped syncing after a Play restart, so the
    tweak is covered offline only.
- **Still to verify:** real touch and gamepad on a device.

---

The sections below describe the **v2 HUD-style menu** (2026-10-20) and its later additions. They
are kept for history; v3 replaced the tree, metrics, filters and status pill they describe.

## v2: HUD style (2026-10-20)

Built by Codex on 2026-10-20 from the human-approved
[HUD spec](../specs/fabricator-hud-menu.md) and its six
[reference frames](../../assets/concepts/fabricator-menu-v2-2026-10-20/), then
reviewed and playtested by Claude (see [Review and Studio playtest](#review-and-studio-playtest-2026-10-20)).
The paper/class-shop presentation is replaced. No server, recipe or data changes.

## Ownership and flow

[FabricatorMenuLayout](../../src/client/UI/FabricatorMenuLayout.luau) creates a
code-built, initially disabled `FabricatorUI` in PlayerGui, with
`ResetOnSpawn=false`, `IgnoreGuiInset=true`, and `DeviceSafeInsets`.
It finishes construction before replacing stale same-name runtime clones;
constructor failures destroy the partial tree. Inter is measured/preloaded
before parenting; a failed font measure uses the existing unavailable-menu
failure path rather than allowing later repaint work to yield.
[CraftingUIController](../../src/client/Controllers/CraftingUIController.luau)
closes unavailable sessions with the existing Exit packet.

The build runs on its own thread from `Init` (2026-10-31). `GetTextBoundsAsync`
with the HUD font hung in some Studio sessions (a probe was still waiting after
6 s, while an engine font returned at once). Controllers start one at a time, so
the hang stopped every later controller, left `LifecycleReady` false and kept the
loader up. A hung font now delays only this menu. While it waits there's no
`FabricatorUI` yet, and opening the fabricator warns and exits cleanly by code
trace (verify in play). There's no timeout, so a font that never loads leaves the
fabricator unavailable for that session, with only that generic warning.

[FabricatorMenuView](../../src/client/UI/FabricatorMenuView.luau) retains
`Render`, `SetVisible`, `Activate`, `Reject`, `Destroy` and all callbacks.
[FabricatorMenuRules](../../src/shared/Modules/FabricatorMenuRules.luau) output is
unchanged; Title Case is applied only for presentation. Filters still repair a
hidden selection, touch movement still uses `TAP_MOVEMENT_PIXELS`, gamepad
selection remains on the actual buttons, and buffered snapshots paint before
interaction. E crafts; Q/gamepad B remain in the existing flow ContextActionService
binding. Packets remain only `CraftingRequest {recipeId}` and
`CraftingSessionRequest {action=Exit}`. Sources: view, unchanged controller,
[flow controller](../../src/client/Controllers/CraftingFlowController.luau),
[controller tests](../../tools/fabricator-menu/controller-cases.luau).

## Instance tree

Built by [Layout](../../src/client/UI/FabricatorMenuLayout.luau). Hidden
`ItemTemp`, `HeaderTemp`, and `MatTemp` are retained. The transparent direct-child
`Selected` marker is retained because
[TutorialGuidance](../../src/shared/UI/Foundation/TutorialGuidance.luau) reads it.

```text
FabricatorUI
  Main
    TopInfoH -> LineL / LineR / TypeT / ItemT / StatusH -> Bck / Dot / T
    ListF
      HeadingH -> Bck / T
      FiltersH -> AllB / WeaponsB / MiningB / SuitB
        Card (centered visual) -> Border / OuterEdge / T
      ScrollingFrame + UIPadding + UIListLayout
        Category_<id> -> T / Underline
        <recipeId> (transparent input slot, RecipeId attribute)
          Selected (transparent state marker)
          Card (centered visual) -> Border / OuterEdge / IconI / NameT / MarkH -> Dot / T
    DetailsF
      HeadingH -> Bck / T
      BodyH (ScrollingFrame + UIPadding + UIListLayout)
        DescriptionT (AutomaticSize.Y, text padding, inner card edge)
        StockH / UnlockH -> Border / OuterEdge / NameT / ValueT
        MaterialsHeader -> Bck / T
        MaterialsH (AutomaticSize.Y + UIListLayout)
          Material_<id> -> Border / OuterEdge / NameT / ValueH -> Dot / ValueT
                          Track -> Fill
        HintT
    BottomButtons -> LineL / LineR / BackB / CraftB -> Border / OuterEdge / T
CraftingFlowGui
  ExitButton (Output only, centered HUD button)
  Notification (padded label) -> Bck / Dot
```

## Responsive layout and tokens

`GetMetrics` computes `min(width/1920, height/1080)` from the inset-aware root (`SafeAreaCompatibility.None` disables automatic fullscreen extension),
then interpolates PHONE to TABLET to DESKTOP at factors `390/1080` (0.361111),
`1024/1920` (0.533333), and 1. Values clamp outside those knots. Columns are
250/330/456 px with side margins 14/22/48; width is also capped to preserve
`MIN_CENTRE_PIXELS=160`. Actual screen height determines the bottom button y
and remaining panel/list/body heights. Source: [Layout.GetMetrics](../../src/client/UI/FabricatorMenuLayout.luau),
[GameConfig.CRAFTING.MENU.UI](../../src/shared/Config/GameConfig.luau),
[approved metric table](../specs/fabricator-hud-menu.md#handoff-exact-values-from-the-approved-figma-draft).

Rows and buttons have at least 44 px targets. Filters keep the specified
32/40/52 px visual height inside at least 44 px input slots. Label measurements
plus configured side padding determine each chip width; the label shrinks toward
11 px if the row does not fit. Row names first wrap at their metric text size,
then shrink toward 11, then truncate at grapheme boundaries with U+2026.
Their separate measured mark region cannot be occupied by the name. The item
title uses a bounded text-size constraint. Descriptions grow with their text
inside a vertical layout, moving Stock, Unlock and materials down; the body
scrolls. Sources: [Layout](../../src/client/UI/FabricatorMenuLayout.luau),
[layout regression tests](../../tools/fabricator-menu/hud-cases.luau).

All primary card/filter/button/bar strokes are `BorderStrokePosition.Inner`.
A child supplies the thin dark outer edge for rows, filters, buttons and bars;
the description uses only its subtle card edge. Both scroll frames reserve
padding of at least half maximum horizontal hover growth plus the largest inner
stroke, outer edge and one safety pixel, and reserve the scrollbar strip with
`VerticalScrollBarInset.Always`. Art is limited to the approved HUD pills, dots,
brush lines and existing item icons; retired paper, arrow, striped-row, toggle
assets and paper metrics were removed. Source: [Layout](../../src/client/UI/FabricatorMenuLayout.luau),
[config](../../src/shared/Config/GameConfig.luau).

## Motion and flow surfaces

[FabricatorMenuReveal](../../src/client/UI/FabricatorMenuReveal.luau) keeps the
existing staggered panel slide/fade and row reveal timings. Each row is a fixed
layout slot with a centered Card; buttons and filter visuals also scale about
(0.5, 0.5). Per-object/property tweens cancel and replace older work and clear on
completion. Hover targets 1.03, press 0.96, and a 0.2 s selection pop settles at
1; reduced motion applies final states immediately. Repainting rebases opacity
only after state styles are painted. Tests cover rapid input, focus/resize,
queued snapshots, reduced motion and cleanup. Sources: reveal,
[view](../../src/client/UI/FabricatorMenuView.luau),
[view tests](../../src/client/Tests/FabricatorMenuViewTests.luau),
[HUD tests](../../tools/fabricator-menu/hud-cases.luau).

The Output-only ExitButton uses the same metrics and surface styling, with
`[Q] Exit`, `[B] Exit`, or `Exit`. The HUD stays up in the Output stage, so the
button keeps clear of its centred hotbar: its bottom-right corner sits at
`CRAFTING.DESKTOP_EXIT_CORNER` on desktop and gamepad, and on touch it is centred
just above the hotbar at `CRAFTING.TOUCH_EXIT_BOTTOM` (the action buttons own the
right side). The existing request, arm delay and CAS binding are unchanged.
Notification uses the black HUD pill at 0.79, white Inter Heavy text and a
red/green dot, just above the menu buttons and the exit button; its backing
compensates for label padding. Existing display/fade timing is preserved, and
turning on reduced motion settles the active toast immediately. Sources:
[flow controller](../../src/client/Controllers/CraftingFlowController.luau),
[flow tests](../../tools/fabricator-menu/flow-exit-cases.luau).

## Verification

Tests execute production code with offline Instance/task/Tween/font/layout
adapters. The adapters approximate word wrapping and auto layout; they do not
prove native glyphs, rasterization, scrollbar clipping or physical input.
Source: [runner](../../tools/fabricator-menu/run-tests.mjs),
[adapter](../../tools/fabricator-menu/adapter-extension.luau).

Final results: all six required test commands pass. The wider sweep is 37/39;
the two failures reproduce with the unchanged HEAD config. All ten touched Luau
files pass StyLua. Strict analysis has zero diagnostics in the six touched
source/test modules. Whole dependency analysis exits 1 with the same 142
diagnostic entries as the HEAD comparison (including DecorCatalog); it is not a
clean whole-repository type check. Sources: `tmp/fabricator-menu/final-tests.json`,
`tmp/fabricator-menu/static-results.json`, `tmp/fabricator-menu/lsp-final.txt`,
and `tmp/fabricator-menu/lsp-baseline.txt`. Strict analysis uses fresh Rojo mappings and the existing
Roblox definitions:

```text
rojo sourcemap default.project.json --output tmp/fabricator-menu/sourcemap.json
luau-lsp analyze --platform=roblox --definitions=tmp/class-menu-flow/globalTypes.d.luau --sourcemap=tmp/fabricator-menu/sourcemap.json src/client/UI/FabricatorMenuLayout.luau src/client/UI/FabricatorMenuView.luau src/client/UI/FabricatorMenuReveal.luau src/client/Controllers/CraftingFlowController.luau src/shared/Config/GameConfig.luau src/client/Tests/FabricatorMenuViewTests.luau
stylua --check <the ten touched Luau files listed below>
```

The installed Rokit shims failed in this shell; the checks use the installed
StyLua 2.5.2, Rojo 7.7.0 and luau-lsp 1.68.1 binaries by putting their
`C:/Users/sreek/.rokit/tool-storage/` version directories first in PATH.
No tool or dependency was installed. Source: local command output in
`tmp/fabricator-menu/lsp-final.txt` and this session's execution record.

## Review and Studio playtest (2026-10-20)

Claude's review changes, each covered by tests:

- **Exit placement.** Codex put the Output-stage exit bottom-centre, where the
  Studio playtest showed it covering the HUD hotbar. It now uses the corners
  above (`DESKTOP_EXIT_CORNER`, `TOUCH_EXIT_BOTTOM`; the unused
  `*_EXIT_POSITION/SIZE` keys are gone). [Flow tests](../../tools/fabricator-menu/flow-exit-cases.luau).
- **Title Case.** `Layout.DisplayCopy` keeps joining words lower case
  ("Out of Stock", not "Out Of Stock"). [HUD tests](../../tools/fabricator-menu/hud-cases.luau).
- **Selected unavailable row.** A locked or out-of-stock row no longer dims its
  name and icon while selected (the light fill made dimmed dark text hard to
  read); its mark still says why. [View tests](../../src/client/Tests/FabricatorMenuViewTests.luau).

Studio playtest (dev place, 1365×768 viewport, fast mode, `SkipOpening`,
`DeliverCoal:2`): the menu opened in the approved style with Lunar Bracelet T1
selected, every border visible (including the right edges of Expedition Stock,
Unlocked At and the material bar), and filters on one line. E crafted the
bracelet (coal 3 → 0); the Output stage showed the new `[Q] Exit` button, and Q
restored the Custom camera. The full catalog (bracelet attribute set on the
client), and phone and tablet sizes (`FabricatorUI.Main.Size` set to 844×390
and 1024×768 so the layout used those metrics) rendered without overlaps: rows
44/52 px, two-line long names, wrapped description, red `0 Left`, dimmed
blocked Craft. No fabricator errors or warnings in the console. Fast-mode
raids end crafting sessions after about a minute, so sessions were short.

(verify) Not covered: real touch and gamepad input, hover feedback (Studio's
synthetic mouse didn't trigger MouseEnter), reduced motion and sounds in
Studio, a real device's safe insets, and the Lunar Bracelet T3 icon, which loads
but draws nothing visible on the dark row (art issue in
`HUDConfig.HOTBAR.ITEM_ICONS`, not this change).

## Rebuild verification results (2026-10-20)

Fabricator suites (after Claude's review): **675 view / 280 controller / 47
initialization / 41 flow / 934 HUD layout-motion** checks. Menu rules: **574**; camera: **30 rules / 19
lifecycle**. Tests cover the new native-property contracts and retained behavior,
including tutorial targeting, pending snapshots, reduced motion, long text,
scrollbar spacing, inner strokes and tween replacement. Sources:
[runner](../../tools/fabricator-menu/run-tests.mjs),
[view tests](../../src/client/Tests/FabricatorMenuViewTests.luau),
`tmp/fabricator-menu/results.txt`.

Each command below was run; passing commands exited 0. The two failures were
also reproduced using HEAD's GameConfig via a temporary read-only loader,
without replacing the working source. Source logs:
`tmp/fabricator-menu/final-tests.json`, `tmp/fabricator-menu/touch-baseline.txt`,
`tmp/fabricator-menu/generator-baseline.txt`.

| Command | Result |
|---|---|
| `node tools/fabricator-menu/run-tests.mjs` | PASS |
| `node tools/expedition-integration/run-rules-tests.mjs` | PASS |
| `node tools/expedition-integration/run-rules-tests.mjs FabricatorMenuRulesTests FabricatorMenuCameraTests` | PASS |
| `node tools/bug-reports/run-crafting-tests.mjs` | PASS |
| `node tools/expedition-integration/run-crafting-discovery-tests.mjs` | PASS |
| `node tools/onboarding/run-guidance-target-tests.mjs` | PASS |
| `node tools/onboarding/run-target-arrow-tests.mjs` | PASS |
| `node tools/bug-reports/run-camera-tests.mjs` | PASS |
| `node tools/bug-reports/run-crafting-touch-layer-tests.mjs` | PASS |
| `node tools/bug-reports/run-fuel-tests.mjs` | PASS |
| `node tools/bug-reports/run-lobby-queue-tests.mjs` | PASS |
| `node tools/class-shop/run-rules-tests.mjs` | PASS |
| `node tools/expedition-integration/run-bracelet-onboarding-tests.mjs` | PASS |
| `node tools/expedition-integration/run-opening-coal-yield-tests.mjs` | PASS |
| `node tools/hud/notification-controller-tests.mjs` | PASS |
| `node tools/hud/run-aim-marker-tests.mjs` | PASS |
| `node tools/hud/run-banner-tests.mjs` | PASS |
| `node tools/hud/run-crewmates-tests.mjs` | PASS |
| `node tools/hud/run-day-tests.mjs` | PASS |
| `node tools/hud/run-generator-panel-tests.mjs` | PASS |
| `node tools/hud/run-hints-tests.mjs` | PASS |
| `node tools/hud/run-hotbar-tests.mjs` | PASS |
| `node tools/hud/run-motion-tests.mjs` | PASS |
| `node tools/hud/run-notification-source-tests.mjs` | PASS |
| `node tools/hud/run-notification-tests.mjs` | PASS |
| `node tools/hud/run-panels-tests.mjs` | PASS |
| `node tools/hud/run-results-tests.mjs` | PASS |
| `node tools/hud/run-touch-buttons-tests.mjs` | Pre-existing failure; see below |
| `node tools/hud/run-vitals-tests.mjs` | PASS |
| `node tools/onboarding/run-bracelet-interaction-tests.mjs` | PASS |
| `node tools/onboarding/run-drag-acceptance-tests.mjs` | PASS |
| `node tools/onboarding/run-fuel-intake-tests.mjs` | PASS |
| `node tools/onboarding/run-generator-upgrade-tests.mjs` | Pre-existing failure; see below |
| `node tools/onboarding/run-loading-screen-tests.mjs` | PASS |
| `node tools/onboarding/run-pickup-selection-tests.mjs` | PASS |
| `node tools/onboarding/run-presentation-tests.mjs` | PASS |
| `node tools/onboarding/run-server-rules-tests.mjs` | PASS |
| `node tools/onboarding/run-server-runtime-tests.mjs` | PASS |
| `node tools/onboarding/run-survival-tests.mjs` | PASS |

- `run-touch-buttons-tests.mjs`: the existing Color3 double lacks `Color3.new`;
  generated fixture line 2800 fails on the unchanged generator-billboard config.
- `run-generator-upgrade-tests.mjs`: source extraction still expects
  `local function readEnabled(` in CampConstructionController, which no longer
  exists.
- Neither harness was changed: these failures predate this rebuild and lie
  outside the owned menu/flow scope. All named Done-when commands pass. Both
  were repaired later the same day with harness-only fixes (see the
  [session log](../session-log.md)).

| Check | Result |
|---|---|
| `stylua --check` on the ten touched Luau files below | PASS |
| Fresh `rojo sourcemap default.project.json --output tmp/fabricator-menu/sourcemap.json` | PASS |
| Strict `luau-lsp analyze` command above | Zero touched-file diagnostics; same 142 dependency entries as HEAD |
| `git diff --check` | PASS |
| Config block comparison against HEAD | Only `CRAFTING.MENU.UI`, `TEXT`, `MOTION` differ |

Independent read-only review found and verified fixes for padded decoration
placement, the inline key hint after a queued snapshot, and font preload
failure. The failing/passing regression run for the key-hint case is saved in
`tmp/fabricator-menu/key-hint-regression-before.luau`; the main runner passes.
Source: [view](../../src/client/UI/FabricatorMenuView.luau),
[flow tests](../../tools/fabricator-menu/flow-exit-cases.luau),
[HUD tests](../../tools/fabricator-menu/hud-cases.luau).

## Files changed in this rebuild

These ten Luau files were included in the formatting check; strict module
analysis covers the six under `src/`. The four tool fixtures are composed into
the offline runner, which supplies their engine/service globals.

| File | Change |
|---|---|
| [FabricatorMenuLayout.luau](../../src/client/UI/FabricatorMenuLayout.luau) | HUD primitive builder, three-knot metrics, scroll padding, automatic text/card sizing, shared button styling. |
| [FabricatorMenuView.luau](../../src/client/UI/FabricatorMenuView.luau) | New card/filter/bar states, presentation-only Title Case, inline input hints and selection pop. |
| [FabricatorMenuReveal.luau](../../src/client/UI/FabricatorMenuReveal.luau) | Centered card reveals, one tween per property, transient selection scale and instant reduced motion. |
| [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau) | Shared HUD Output exit and bottom notification pill, retaining exit/timing contracts. |
| [GameConfig.luau](../../src/shared/Config/GameConfig.luau) | Approved HUD tokens/metrics, button copy and interaction motion; retired paper keys removed. |
| [FabricatorMenuViewTests.luau](../../src/client/Tests/FabricatorMenuViewTests.luau) | Updated hierarchy/state expectations, safe-inset and queued-key-hint regressions. |
| [adapter-extension.luau](../../tools/fabricator-menu/adapter-extension.luau) | Offline font, layout, padding, Once and Unicode test support. |
| [controller-cases.luau](../../tools/fabricator-menu/controller-cases.luau) | Updated responsive geometry and inline labels while retaining behavior coverage. |
| [flow-exit-cases.luau](../../tools/fabricator-menu/flow-exit-cases.luau) | Real exit construction/binding/arm delay and notification geometry/timing tests. |
| [hud-cases.luau](../../tools/fabricator-menu/hud-cases.luau) | New overflow, inner-border, fixed-slot, filter-fit, automatic-description and rapid-motion regressions. |

Also changed:

- [run-tests.mjs](../../tools/fabricator-menu/run-tests.mjs): includes full exit/toast production functions and the new HUD suite.
- [FabricatorMenu.md](FabricatorMenu.md): replaces current paper tree/metrics with this implementation and evidence.
- [session-log.md](../session-log.md): records completion, no-commit/no-Studio boundaries and remaining native checks.

`CraftingUIController`, TutorialGuidance and the onboarding probe required no
changes. No harness outside `tools/fabricator-menu/` was edited.

## Historical camera fix (2026-10-20)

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

## Historical hologram retirement (2026-10-20)

Step 5 of the [spec](../specs/fabricator-menu.md), after the Studio playtest above passed.

- **Removed (client):** the legacy `ResourceMatrixHologramUI` path in [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau) (glitch reveal, recipe cards, viewport previews, material strip, capacity footer; about 2,000 lines) and the fallback to it. In [CraftingFlowController](../../src/client/Controllers/CraftingFlowController.luau): the recursive hologram lookup, SurfaceGui `AlwaysOnTop` handling and the ScreenGui position parallax. `findResourceGui` now returns only `FabricatorUI`.
- **Removed (config):** `CRAFTING.CAMERA_MARKER_NAME`, `RESOURCE_UI_NAME`, `RESOURCE_UI_ROOT_NAME`, `LOW_RESERVE_MAX_UNITS`, `PARALLAX_MAX_X_SCALE` / `_Y_SCALE`, `CRAFTING.PREVIEW.PADDING` (the rest of `PREVIEW` still lights the hotbar item viewports in [HotbarItemPreview](../../src/client/UI/HotbarItemPreview.luau)), and every `CRAFTING.UI` key except `FLOW_TEXT_MIN_SIZE` / `MAX_SIZE`, `FLOW_STROKE_THICKNESS_PIXELS`, `OPEN_SOUND_NAME`, `CLICK_SOUND_NAME`, `CLICK_SOUND_RETRIGGER_SECONDS` and `OPEN_GLITCH_KEYFRAMES` (the generator billboard's [HologramReveal](../../src/client/UI/HologramReveal.luau) still reads it). [GameConfig](../../src/shared/Config/GameConfig.luau).
- **Server:** [CraftingFlowSystem](../../src/server/Systems/CraftingFlowSystem.luau) now requires `GameMap.Cams.FabricatorMarker` (the marker the client frames with) instead of `CraftingUIMarker` to start a session, and still closes sessions if it leaves Workspace.
- **Tutorial:** [TutorialGuidance](../../src/shared/UI/Foundation/TutorialGuidance.luau) `getCraftingControl` targets the menu: `BottomButtons.CraftB` when the recipe's row is selected and available, else the row in `ListF.ScrollingFrame`. Before this it still looked for hologram cards and found nothing.
- **Tools:** the camp installer contract no longer reads `CAMERA_MARKER_NAME`; its verifier requires `FabricatorMarker` ([builder](../../tools/model-install/build_camp_install_spec.py), [verifier](../../tools/model-install/verify_camp_machines.luau)). The recorded `camp-install-spec.json` keeps its `legacyCameraMarker` entry so its `specId` still matches the installed folder. The [Studio presentation probe](../../tools/onboarding/studio-presentation-probe.client.luau) reads `FabricatorUI` rows.
- **Studio leftovers (for the human; agents did not edit Studio):** `StarterGui.ResourceMatrixHologramUI` (SurfaceGui, authored `Enabled=false`, adorned to `GameMap.CraftArea.DisplayPlane`) and `GameMap.Cams.CraftingUIMarker` are unused by code. Delete them in the dev place, and later in the published place. `DisplayPlane` is referenced by no script; it is likely the hologram's screen (verify before deleting).
- **Playtest (Claude, dev place, 1202×608 viewport):** fast mode + `SkipOpening` + `DeliverCoal:2`, prompt opened with the camera turned to the console. The menu built and opened (Lunar Bracelet T1 ready, camera Scriptable on the machine, flow exit button hidden), E crafted it (coal 3→0, output on the plate) and showed `PRESS [Q] TO EXIT`, and Q restored the camera, prompts and GUI with no preview left. No crafting or menu errors. The first run caught `HotbarItemPreview` reading the removed `CRAFTING.PREVIEW` (HUDController failed to init); the table was restored before commit.

## Auto-exit after a craft (2026-11-08)

Asked in chat: "auto exit the player from the fabricator UI when the crafting animation
finishes."

- **How it works:** after an accepted craft, [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau)
  calls `CraftingFlowController.ExitAfterCraftOutput(outputId)` right after
  `FocusFabricator`.
  - [The flow controller](../../src/client/Controllers/CraftingFlowController.luau) reads
    the fabricator's `CraftAnimStartedAt` and `CraftAnimSeconds`. The server sets these
    before it answers the craft.
  - It waits until the output is ready plus `CRAFTING.AUTO_EXIT_AFTER_OUTPUT_SECONDS`
    (0.75 s), so the completion flash reads first, then sends the existing Exit request.
  - A missing or already-finished clip counts as a stale read and waits a full
    `OUTPUT.REVEAL_SECONDS`.
- **When it does nothing:** another craft, collecting the output (back to the menu),
  leaving the output stage, or holding the output in a drag. Closing or finalizing the
  session also cancels the timer, so a quick exit and re-entry can't be kicked out by
  an old craft's timer (review fix).
- **What players see:** the crafted item stays on the tray, ready to pick up in the
  world. OutputOccupied focus doesn't schedule an exit.
- **Tests:** the controller suite checks that an accepted craft schedules the exit
  (`tools/fabricator-menu/run-tests.mjs`, all five suites pass), and luau-lsp is clean
  for both controllers.
- **Studio playtest (2026-11-08, solo, fast mode):** a T1 Bracelet craft started the
  clip at server time 541.98 (3 s), and `CraftingActive` went false at 545.74, 0.76 s
  after the output was ready. The bracelet stayed on the tray in `World` state. The
  session was opened with the real prompt (`InputHoldBegin`), and the craft packet was
  sent from a client command-bar harness. **(verify)** That it looks right on a phone,
  and picking the item off the tray by hand.

## Oxygen lesson spotlight (2026-11-14)

Asked in chat on 2026-11-14: "for the craft oxygen capacity, make it so that when you open
the fabricator, it auto selects the oxygen capacity and then somehow gets the players
attention onto the red notification at the top that says what resource they need."

- **Signal:** while the Day 1 `OxygenCapacity` lesson is the current step,
  [AdaptiveGuidance](../../src/shared/UI/Foundation/AdaptiveGuidance.luau) sets the
  client-only player attribute `DAY_ONE_LESSONS.FABRICATOR_FOCUS_ATTRIBUTE_NAME` to
  `OXYGEN_RECIPE_ID` ([FoundationConfig](../../src/shared/Config/FoundationConfig.luau)),
  and clears it otherwise.
- **Open:** [CraftingUIController](../../src/client/Controllers/CraftingUIController.luau)
  `applyTutorialFocus` runs when the menu becomes visible. It sets the filter to All,
  selects the recipe, and calls `FabricatorMenuView:Spotlight()`.
- **Spotlight:** [FabricatorMenuView](../../src/client/UI/FabricatorMenuView.luau) waits for
  the open reveal, then:
  - flashes the status pill (`TopInfoH.StatusH`, "Need 1 More Iron") `PULSE_REPEATS`
    times with the menu's own alpha pulse (`FabricatorMenuReveal.Pulse`), so the
    artist's layout and colours are untouched;
  - puts a [GuidanceChevron](../../src/client/UI/GuidanceChevron.luau) under it, pointing
    up and nudging.

  It ends after `CRAFTING.MENU.SPOTLIGHT.POINTER_SECONDS`, on close or destroy, or when
  the selection changes (a pick, or a filter that hides the recipe). A resize or a
  cancelled reveal places the pointer again. Reduced motion keeps a still chevron and no
  flash. Once the tank is installed (oxygen tier above 0) the menu no longer
  auto-selects, even while the lesson's payoff is still waiting.
- **Tests:** [controller cases](../../tools/fabricator-menu/controller-cases.luau), 20 new
  checks (309 total); the lesson attribute is checked in
  [target-arrow-fixture](../../tools/onboarding/target-arrow-fixture.mjs).
- **(verify)** The look in Studio and on a phone. In the 2026-11-14 Studio session the
  menu never built: the HUD font download hung, and CraftingFlowController logged
  "Missing … crafting menu". So it was not seen on screen.

## Owned state (2026-11-15)

- `FabricatorMenuRules.GetCraftState` has a new `Owned` state: a `Repair` family output
  (`UpgradeCatalog.IsRepairTool`) whose prerequisite is unmet is already owned, so the button reads
  `TEXT.OWNED` ("OWNED"), the status `TEXT.STATUS_OWNED` ("Already Owned"), and a press shows
  `NOTIFICATION.MESSAGE_ALREADY_OWNED`. It sorts and marks like the other blocked states; the view
  only styles `Ready` and `RequestInFlight`, so the layout is unchanged.
  [FabricatorMenuRules.luau](../../src/shared/Modules/FabricatorMenuRules.luau)
- `CraftingUIController` treats a Repair recipe as met while the local player lacks
  `HasRepairHammer`, and re-renders when it changes.
  [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau)
- The Repair Hammer joins the `MINING` tab. With the pickaxes locked until level 2, the Mining
  filter now opens on it (`tools/fabricator-menu/controller-cases.luau`).

## Blueprint lock and resource chips (2026-11-17)

- `FabricatorMenuRules.GetCraftState` has a `NeedsBlueprint` state, after the generator level
  and before stock: button `TEXT.NEEDS_BLUEPRINT`, status `TEXT.STATUS_BLUEPRINT` with the site's
  name ("Find the Blueprint in a Cache at a Crashed Cargo Lander"), and a press shows
  `NOTIFICATION.MESSAGE_BLUEPRINT_REQUIRED`. Its card uses the existing `Lock` mark with
  `TEXT.ROW_BLUEPRINT`, so the view and layout code are unchanged.
  [FabricatorMenuRules.luau](../../src/shared/Modules/FabricatorMenuRules.luau)
- `CraftingUIController` reads the crew's `BlueprintFound_<id>` Workspace attributes
  ([BlueprintSystem](BlueprintSystem.md)) and re-renders when they change.
  [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau)
- **Resource bar.** `BuildResourceRows` takes the found flags: a blueprint recipe adds its
  material's chip only once the blueprint is found or the crew owns some of that material. No
  level ever shows more than three chips (it was two). Cost rows and the `???` rule work for the
  three new materials as for the old four.
- **Missing icons.** There are no material icons for Silver, Rosalite or Veridite and no item
  icons for the three items. `FabricatorMenuView` warns once per missing icon and shows no
  material icon, or the fallback item icon.
  [FabricatorMenuView.luau](../../src/client/UI/FabricatorMenuView.luau)
- **Layout effect (verify with the artist).** Level 2 now has five cards. The layout's own rule
  (smaller cards before a scroll) keeps four columns and adds a second row at 1365 x 768, but on
  an 844 x 390 phone it switches every level to five columns, so cards shrink to about 74 px
  wide. [FabricatorMenuViewTests](../../src/client/Tests/FabricatorMenuViewTests.luau) records it.
- Spec: [exploration-content](../specs/exploration-content.md).
