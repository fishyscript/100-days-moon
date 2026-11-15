# Fabricator menu v3 (level tabs, item grid, details panel)

Status: **approved** by the human in chat on 2026-11-08: "I approve the fabricator
menu v3 and the tutorial overhaul." Every decision below takes its recommendation: the
UI artist builds the static `FabricatorUI` tree in Studio (option A), the artist draws
the material icons, the colours are ours, and the preview moves into the details panel.
Not built yet. The binding code waits on the artist's tree.

**Update 2026-11-15:** the artist's tree never arrived (no `FabricatorUI` or v3 panels in
either Studio place). The human chose to draft it in Figma instead: "just make it in figma?
Ensure it matches our white hud style UI", then asked for coloured icons. The human
approved the draft the same day ("Approve, build it"), and Claude built it
([FabricatorMenu](../systems/FabricatorMenu.md#v3-level-tabs-card-grid-details-card-2026-11-15));
see [Figma draft (2026-11-15)](#figma-draft-2026-11-15) and [As built](#as-built-2026-11-15).

Requested in chat on 2026-11-08: "we need to
remake the fabricator UI to look like this", with a reference screenshot from another
game, saved as [reference.png](../../assets/concepts/fabricator-menu-v3-2026-11-08/reference.png).
It replaces the layout of the [HUD-style menu](fabricator-hud-menu.md)
([system note](../systems/FabricatorMenu.md)).

## Goal

A crafting screen a new player reads at a glance:
- what they can build now, grouped by generator level;
- what each item does;
- what it costs, and whether they can afford it;
- one big Craft button and one big Exit button.

It must work on a phone first.

## Reference layout (what to match)

We match the reference's **layout and hierarchy**, not its art. Icons, item images and
copy are ours.

1. **Resource bar** (top centre): our refined materials with an icon and a count each.
2. **Level column** (left): heading "Crafting / Build for your base", then one tab per
   generator level.
   - An unlocked level reads "Level 1 · 3 items".
   - A locked level is greyed and reads "LOCKED".
3. **Item grid** (centre): "Level 1 / Pick something to build", then a grid of cards
   with an image and a name. The selected card has a bright border.
4. **Details panel** (right):
   - the item name and a level badge;
   - a large image;
   - a one-line description;
   - "COSTS" with an icon and count per material, red when short;
   - a **CRAFT** button, greyed when the item can't be crafted.
5. **EXIT** button: large, red, bottom centre.

## Mapping to our game

- **Levels:** tabs are generator levels 1–5, from each recipe's `requiredShieldLevel`
  (`CRAFTING.RECIPES`). Current counts:
  - Level 1: 3 items (T1 Bracelet, Space Knife, Oxygen T1);
  - Level 2: 4 items (Rifle Battery, Energy Rifle, Pickaxe T2, T2 Bracelet);
  - Level 3: 2 items (Pickaxe T3, Oxygen T2);
  - Level 4: 2 items (T3 Bracelet, Oxygen T3);
  - Level 5: 1 item (Pickaxe T4).
- **Locked tabs** are levels above the current generator level. Tapping one shows its
  items dimmed, with "Reach Generator Lv N", so players learn why to level up. This
  ties into the [tutorial overhaul](tutorial-overhaul.md).
- **The resource bar** shows the materials used by the open level's recipes, in
  `MATERIAL_ORDER`. That keeps it to 2–4 entries, so it fits a phone.
- **The old filters** (All, Weapons, Mining, Suit) go away; the level tabs replace them.
- **Rules that stay:**
  - the opening rule (before a player's bracelet, only the T1 Bracelet shows);
  - stock ("2 left");
  - the coal reserve;
  - the server's validation.

  All of them come from [FabricatorMenuRules](../../src/shared/Modules/FabricatorMenuRules.luau)
  and CraftingSystem unchanged.
- **The preview** moves from the 3D hologram on the fabricator's plate into the details
  panel: a `ViewportFrame` of the item's existing craft art, as the hotbar previews
  already do. The camera no longer flies to frame the plate while the menu is open.
  After Craft, the existing output stage (arm animation, then the new auto-exit) is
  unchanged.

## States

- **Craftable:** cyan border on the selected card, white costs, bright Craft button.
- **Short on materials:** missing costs in red, and Craft greyed with "Need more Coal".
- **Locked level:** dimmed cards, a lock icon, the Craft area reads "Reach Generator Lv N".
- **Out of stock or already owned:** the existing messages, shown in the Craft area.
- **Crafting:** the button shows "CRAFTING…", then the menu hands off to the output stage.

## Input

- **Touch:** tap tabs and cards; Craft and Exit are at least 48 px tall.
- **Desktop:** click; E crafts and Q exits (existing bindings).
- **Gamepad:** a selection ring moves between tabs, cards and Craft; B exits.

## Motion (config, about 0.1–0.3 s, never blocking input)

- The panel scales in at open, using the existing reveal stagger.
- Cards pop on hover and press.
- When the selection changes, the details panel crossfades.
- A cost count bumps when it changes.
- Reduced motion shows end states.

## Who builds it (decision 1)

The current menu is code-built by
[FabricatorMenuLayout](../../src/client/UI/FabricatorMenuLayout.luau). Two options:

- **A (recommended):** the UI artist builds the static tree in Studio (`FabricatorUI`)
  to this layout, using our HUD art and the names below. The agents then bind it in
  code: the view, rules and motion. This keeps the artist's ownership of the look.
- **B:** the agents extend the code-built layout to this structure, using the existing
  HUD tokens. It's faster, but the artist hasn't designed it.

Instance names for either option:

```text
FabricatorUI
  Main
    ResourcesF -> MaterialTemp (Icon, CountT)
    LevelsF -> HeadingT, SubT, LevelTemp (T, SubT, LockIcon)
    GridF -> HeadingT, SubT, ScrollingFrame -> CardTemp (Viewport, NameT, Selected)
    DetailsF -> NameT, LevelBadge -> T, Viewport, DescriptionT, CostsH -> CostTemp (Icon, CountT), StockT, CraftB -> T
  ExitB -> T
```

`CardTemp.Selected` keeps the transparent marker that
[TutorialGuidance](../../src/shared/UI/Foundation/TutorialGuidance.luau) reads.

## Server, remotes and data

No change. The packets stay `CraftingRequest {recipeId}` and
`CraftingSessionRequest {action = Exit}`, validated by CraftingSystem as now. There's no
saved data and no new remote.

## Config

The existing `CRAFTING.MENU` gains `LEVEL_COUNT`, `GRID_COLUMNS` (desktop and phone),
`CARD_SIZE`, `RESOURCE_BAR_MAX`, `LOCKED_TRANSPARENCY` and `DETAILS_CROSSFADE_SECONDS`.
Colours stay in the artist's tree (option A) or the HUD tokens (option B).

## Material icons (decision 2)

Materials have no icons today, only `accentColor` in
[CraftingCatalog](../../src/shared/Modules/CraftingCatalog.luau). Either the artist draws
nine small icons (Coal, Iron, Silver, Rosalite, Bismuth, Veridite, Gold, Lunacite,
Crimsonite), or the bar uses `ViewportFrame`s of each ore's existing Fragment model.

## Acceptance (Studio, phone 667×375, tablet and desktop)

1. Opening the fabricator shows the Level 1 tab, its cards, and the first item selected
   with costs and Craft.
2. Before the bracelet, only the T1 Bracelet shows, as today.
3. Locked tabs show "Reach Generator Lv N", and Craft is disabled.
4. A short material shows red, Craft is greyed, and the server still rejects a forced
   request.
5. Craft → output stage → auto-exit works as on 2026-11-08.
6. Everything fits on a phone with no overlap. Touch targets are at least 48 px, and
   gamepad selection reaches every control.
7. No console errors or warnings. The existing fabricator offline suites are updated
   and pass.

## Decisions

| # | Question | Recommendation |
|---|---|---|
| 1 | Who builds the static UI **(decide)** | Option A: the UI artist builds it in Studio, and the agents bind it. |
| 2 | Material icons **(decide)** | Artist icons. 3D ore viewports are a fallback if the artist is busy. |
| 3 | Colours | Ours, not the reference's navy and cyan, unless you want that look. |
| 4 | The 3D preview on the fabricator's plate | Move it into the details panel (ViewportFrame), so the screen reads at a glance on phones. |

## Added scope: the astronaut Rescue prompt (2026-11-14)

The human, in chat on 2026-11-14, about the stranded-astronaut Rescue prompt: "I meant to
create a new frame for it because it still uses the old blue style instead of the new
white style. Save this for when you remake the fabricator UI." When this menu is built,
also build a new white-style frame for the Rescue prompt to replace the blue
`MoonRescuePrompt` billboard made by
[RescueUIController](../../src/client/Controllers/RescueUIController.luau). Keep its hold
ring, key or TAP glyph and touch hold behaviour. See
[astronaut-tutorial-and-raid-warning](astronaut-tutorial-and-raid-warning.md#2-rescue-prompt-deferred-to-the-fabricator-ui-remake).

## Figma draft (2026-11-15)

Section `Fabricator menu v3 · HUD style (draft)` on page `02 / Components and exports`
(<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=213-4758>). Drawn by Claude
in a side session from the human's request in chat (2026-11-15); not yet reviewed.

- **Frames:**
  - desktop 1920×1080: Ready, Short on materials, Locked level, Owned, First bracelet;
  - tablet 1024×768 (touch): Ready;
  - phone 844×390 (touch): First bracelet, Ready, Short on materials.
- **Style:** built from the `HUD / Artist` variables and the approved
  [Index draft](items-aliens-index.md#figma-draft-2026-11-03) (tabs, card grid, dark details
  card), with the v2 status bars (FabV2) and the HUD's brush lines.
  - Two new tokens: `color/fab/exit-fill` (dark red under the red Exit) and `color/fab/dim`
    (black at 0.45 behind the menu, as on the results card).
  - Green dot = can craft now (cards and level tabs). Selected = light fill with dark text.
- **Components (`FabV3/*`, phone, tablet and desktop sizes):** Card, LevelTab, Resource,
  Cost, Button (Craft, Blocked, Exit), Stock, LevelBadge, Icon/Lock, plus `Rescue/Prompt`.
- **Layer names = Studio names.** Changes from the tree above:
  - `Viewport` becomes `ModelM` (the design system's ViewportFrame suffix);
  - new `DimF`, card `MarkH` (Dot, TagF), `Line` dividers, `DetailsF.BodyH` and `TypeRowH`;
  - on phones, `StockT` sits beside the Costs heading and the levels `SubT` is dropped.
  - `CardTemp.Selected` stays for TutorialGuidance.
- **Icons (new):** 13 item and 4 ore icons in colour, drawn by
  [color_icons.mjs](../../tools/ui/color_icons.mjs) into
  [assets/ui/icons/color/](../../assets/ui/icons/color/). The human asked for them because
  the flat white icons are "boring and don't have color".
  - Colours: the camp-machine palette and the `MiningConfig` ore colours.
  - Tier accents: T1 cyan, T2 green, T3 violet, T4 red, with matching pips.
  - The Repair Hammer gets its first icon. Undiscovered ores keep the black silhouette.
  - In the frames they stand in for the `ModelM` viewports.
- **Behaviour shown:**
  - Locked levels open and show dimmed cards; Craft reads "Generator Lv 3".
  - Copy says Generator, but `TEXT.SHIELD_LEVEL`, `STATUS_LOCKED` and `UNLOCK_VALUE` still
    say Shield.
  - With the status pill gone, the oxygen-lesson spotlight would point at the red cost row.
  - Not drawn, all on the Blocked button with their labels: Crafting…, Take Item First,
    Needs T2, Coal Reserved.
- **Rescue prompt:** the added scope above, in the HUD item-tag style. It is the
  `Rescue/Prompt` component (Input Keyboard, Touch or Gamepad × State Idle or Holding), with
  `RescueUIController`'s names (HoldProgress Track and Fill, InputGlyph, Title, Detail,
  Status).
- **Open questions for the human:**
  1. Exit: red as this spec says (drawn), or dark like the Index Close button?
  2. The colour icons: approve, revise, or keep flat white? Should they replace the HUD
     hotbar icons later (a separate change)?
  3. Grid and details: icons, or 3D viewports (decision 4)? Icons are cheaper on phones.
  4. Grid order: catalog order (drawn, so positions stay put) or Ready first as in v2?
  5. The Rescue prompt look.

## As built (2026-11-15)

Approved in chat: "Approve, build it". The open questions above took what the draft showed:
1. a red Exit;
2. the colour icons;
3. icons as images in the grid and details (no viewports);
4. catalog order;
5. the white Rescue prompt.

Details are in [FabricatorMenu](../systems/FabricatorMenu.md#v3-level-tabs-card-grid-details-card-2026-11-15)
and [RescueSystem](../systems/RescueSystem.md#white-hud-prompt-2026-11-15).
- **Decision 4, partly:** the 3D preview left the plate for the details card, but the camera still
  frames the fabricator behind the dim. Removing the camera move touches the output-stage
  camera in CraftingFlowController (follow-up).
- **Tree:** as in the Figma draft section; `ModelM` holds the icon image.
- **Config:** `CRAFTING.MENU.UI` (v3 metrics, `ICONS`, `COMPACT_MAX_HEIGHT`,
  `MIN_GRID_PIXELS`, `MIN_COLUMN_SCALE`, `LEVEL_COUNT`), `MENU.TEXT` (Generator copy and the
  new level, grid and cost strings), `MENU.MOTION` (`CARDS_PANEL`, `DETAILS_DROP_NAME`, the new
  panel names).
- **No new remotes and no saved data.** `OpenFabricator` is a Studio-only debug command.
- **Acceptance:**
  - 1–4 and 6–7 are covered offline and by in-engine geometry at the phone, tablet and native
    sizes.
  - 5 (craft → output → auto-exit) was seen in Studio once the screen was unlocked (E crafted,
    then the output stage, then the automatic exit), along with the menu on screen at phone,
    tablet and the native window.
  - Real touch and gamepad are still to verify on a device.
