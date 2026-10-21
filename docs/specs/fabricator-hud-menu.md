# Fabricator menu, HUD style

Status: **built** 2026-10-20 after the human approved the Figma draft ("I like
it, you have my approval"); see [FabricatorMenu](../systems/FabricatorMenu.md)
for the implementation and playtest. The draft's two open choices weren't answered,
so the defaults stand: the HUD's bottom brush lines stay, and the tree is
built in code. Follows the [Figma workflow](../ui/figma-workflow.md): spec,
Figma draft at phone/tablet/desktop, review, then build. Draft: section
`Fabricator menu v2 · HUD style (draft)` on page `02 / Components and
exports` (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=149-708>),
with its `Components (v2)` frame and new `color/fab/*` tokens in
`HUD / Artist`.

Requested by the human on 2026-10-20: "a cohesive redesign of the fabricator
UI, rather than a series of patches to the old class-style layout", then
"use our figma workflow, don't use the current crafting UI that uses stuff
from the classes shop UI, make it more similar to the HUD and the status
bars". This supersedes the paper-panel layout in
[fabricator-menu.md](fabricator-menu.md) and
[FabricatorMenu](../systems/FabricatorMenu.md). The human explicitly asked
for this redesign, so the AGENTS.md UI rule (agents don't redesign the
artist's screens) is lifted for this screen.

## Goal

The menu looks like part of the HUD: white Inter Black text over the world,
the HUD's brush lines and dark wavy pills, rows and meters drawn like the
vitals status bars, and green/red dots for meaning. No paper panels, curved
title arrows, striped row art or toggle chips from the class shop.

Problems it must fix (human, 2026-10-20, seen in Studio the same day):

- The paper art's baked decorative lines: a pair of gray lines at the bottom
  of both panels, tick marks beside the titles, and `\\ //` marks that the
  description text runs into.
- Category filters (All, Weapons, Mining, Suit) crowding those lines.
- Right edges of the Expedition Stock, Unlocked At and material borders
  clipped (stretched row art in a clipping scroll frame).
- The selected card (e.g. Lunar Bracelet T1) is a flat dark block with no
  border.
- Description text ("What It Does") small and dark; long descriptions run
  into the next row.
- Hover/press/selection scaling grows from a corner; cards can be clipped.
- The Output stage's old navy "PRESS [Q] TO EXIT" button.

## Unchanged

Crafting behavior and data stay as they are: recipes, categories, stock,
shield-level unlocks, tier prerequisites, coal reservation, materials,
selection and filter behavior, the camera, and the client/server flow
(`CraftingRequest {recipeId}`, `CraftingSessionRequest {action=Exit}`).
[FabricatorMenuRules](../../src/shared/Modules/FabricatorMenuRules.luau)
keeps producing the rows, craft states and material rows. No remotes, no
saved data, no server changes.

## Pieces (Figma layer = Studio instance name)

```text
FabricatorUI
└─ Main
   ├─ TopInfoH → LineL / LineR, TypeT, ItemT, StatusH (HUD pill + dot)
   ├─ ListF
   │  ├─ HeadingH (pill "Fabricator")
   │  ├─ FiltersH → AllB / WeaponsB / MiningB / SuitB
   │  └─ ScrollingFrame → Category_<id>, <recipeId> rows (IconI, NameT, MarkH)
   ├─ DetailsF
   │  ├─ HeadingH (pill "Details")
   │  └─ BodyH → DescriptionT card, StockH, UnlockH,
   │            MaterialsHeader (pill), MaterialsH → Material_<id>, HintT
   └─ BottomButtons → BackB, CraftB (labels carry the key hint)
CraftingFlowGui.ExitButton (Output stage): same button style, "[Q] Exit"
```

- **Text over the world:** white Inter Black (titles, buttons) and Semi Bold
  (descriptions), no strokes, like the HUD.
- **Headings:** the HUD's dark wavy pill (`73700664693582`, black at 0.79)
  behind white Inter Black text, like `Crewmates:`.
- **Status:** the HUD notification pill with a green (ready) or red dot.
- **Buttons and filters:** the touch-button language: dark fill, light frame,
  white Inter Black Title Case label; selected filter = light fill with dark
  label (like the selected hotbar slot); Craft when ready = green frame on a
  dark green fill (the On toggle's colors).
- **Item rows:** dark row with a light frame and white text; the selected row
  turns light (white fill, bright frame, dark text), so it always has a clear
  border. Locked and out-of-stock rows dim; marks are a green dot, `Lv n`, or
  red `n Left`.
- **Stock, unlock and materials:** light status bars like the O₂ meter, dark
  Inter Black text. Material rows add a progress track with a green/red fill
  and a matching dot.
- **Description:** white Semi Bold on a dark rounded card (the item info card
  style), larger than today, wrapping freely; the details body scrolls.

## States

Ready, short on materials, locked by shield level, out of stock, needs the
previous tier, coal reserved, crafting (request in flight), take your item
first, an empty filter, long names and descriptions, the Output-stage exit,
and the rejection notice. Draft frames: desktop ready / short / locked /
long text, tablet ready, phone ready, phone output-stage exit.

## Inputs

Touch first: tap filters, rows and buttons (all at least 44 px tall on the
844×390 phone frame), drag to scroll lists. Keyboard: E crafts, Q goes back
or exits (labels read `[E] Craft`, `[Q] Back`, `[Q] Exit`). Gamepad: B exits,
A selects, D-pad moves between items (labels read `[B] Back` etc.). Touch
shows no key hints.

## Motion

From `GameConfig.CRAFTING.MENU.MOTION`: panels slide and fade in with a
stagger, rows fade up in order, closing is quick. Hover, press and selection
scale each control about its centre (`AnchorPoint` 0.5, 0.5 on the scaled
visual; list rows scale a centred card inside a fixed slot so neighbours
never move and the scroll frame's padding keeps the card unclipped). One
tween per property, cancelled and replaced on new input. Reduced motion
jumps to the end state.

## Build (after approval)

Built in code as today (`FabricatorMenuLayout` builds the tree; names equal
the Figma layers), so the offline tests and git history keep working. The
human can ask for a Studio-authored tree like the HUD instead. Config stays
in `GameConfig.CRAFTING.MENU` (new `UI` keys for the HUD-style colors,
strokes and paddings). Art reuses existing asset ids only.

## Handoff: exact values from the approved Figma draft

Approved frames exported for reference:
[desktop ready](../../assets/concepts/fabricator-menu-v2-2026-10-20/desktop-ready.png),
[desktop short on materials](../../assets/concepts/fabricator-menu-v2-2026-10-20/desktop-short.png),
[desktop Output-stage exit](../../assets/concepts/fabricator-menu-v2-2026-10-20/desktop-output-exit.png),
[tablet ready](../../assets/concepts/fabricator-menu-v2-2026-10-20/tablet-ready.png),
[phone ready](../../assets/concepts/fabricator-menu-v2-2026-10-20/phone-ready.png),
[phone out of stock](../../assets/concepts/fabricator-menu-v2-2026-10-20/phone-out-of-stock.png).
The 3D machine in them is a stand-in render; in game it is the live camera.

Roblox transparency = 1 − Figma alpha. Font: Inter (`rbxassetid://12187365364`);
Figma "Black" = Roblox `Heavy`, "Semi Bold" = `SemiBold`.

**Art (existing ids only):** heading/status pill `73700664693582` (black,
ImageTransparency 0.79); dot `101128459493541`; top lines `84314909871181`
(left) / `81067042279771` (right); bottom lines `80353212454753` (left) /
`133152121437573` (right); category underline `81067042279771`; item icons
from `HUDConfig.HOTBAR.ITEM_ICONS` (oxygen `134499697955505`).

**Colors** (`HUD / Artist` → `color/fab/*` in Figma):

| Token | Roblox value | Used for |
|---|---|---|
| row-idle | black, transparency 0.45 | idle row, filter, Back/Exit and blocked button fill |
| frame | white, 0.40 | idle row/filter/button stroke |
| frame-dim | white, 0.65 | locked/out-of-stock row and blocked button stroke |
| row-selected | white, 0.10 | selected row and selected filter fill |
| status-bar | white, 0.30 | Stock/Unlock/material bar fill (the vitals Fill) |
| track | black, 0.80 | material progress track |
| craft-fill | RGB(26, 82, 10), 0.15 | Craft-ready fill under a green (93,255,5) stroke |
| card | black, 0.40 | description card |
| card-edge | white, 0.85 | description card 1 px stroke |
| text-dim | white text, 0.40 | blocked button label, hint |
| text-soft | white text, 0.15 | category labels, `Lv n` marks on dark rows |
| outline | black, 0.70, 1 px outside | thin dark edge around rows, bars and buttons |

Text dark = `#2D2D2C`, good = `#5DFF05`, problem = `#FF4B4B`. Strokes are
inside the shape (`BorderStrokePosition.Inner`): rows/filters 2 px, selected
row 3 px, buttons and status bars 3 px. Corner radius: rows/filters 4,
buttons 6, status bars 2, description card 10, track fully round.

**States:** idle row = row-idle fill + frame stroke + white text and icon.
Selected row = row-selected fill + white 3 px stroke + dark text + icon tinted
dark. Locked / out of stock = idle look with icon and name at transparency
0.55 and frame-dim stroke; mark `Lv n` (text-soft, dark when selected) or
`n Left` (problem red). Ready mark = green dot. Selected filter = row-selected
fill, white stroke, dark label; idle filter = row-idle fill, frame stroke,
white label. Material bar: name left, dot + `have / need` right (dark), track
at the bottom with a green fill when enough, red when short (fill = have/need).
Stock value turns red at 0. Status pill: green dot for Ready, red otherwise.

**Metrics** (px at each reference frame; interpolate between them by the
screen's size factor `min(width/1920, height/1080)`, phone ≈ 0.36, tablet ≈
0.53, desktop 1; panel and list heights follow the actual screen height):

| Key | Phone 844×390 | Tablet 1024×768 | Desktop 1920×1080 |
|---|---|---|---|
| Column width / side margin | 250 / 14 | 330 / 22 | 456 / 48 |
| Type text / y | 11 / 6 | 20 / 14 | 30 / 24 |
| Item title text / y / box width | 24 / 17 / 420 | 44 / 34 / 640 | 64 / 54 / 1000 |
| Top lines y / width / height | 32 / 150 / 6 | 58 / 200 / 8 | 84 / 470 / 12 |
| Status pill y / height / text | 50 / 31 / 13 | 96 / 41 / 17 | 146 / 56 / 23 |
| Columns start y | 84 | 150 | 222 |
| Heading pill w × h / text | 140×28 / 15 | 200×40 / 22 | 270×50 / 28 |
| Filters y / height / text / side padding / gap | 116 / 32 / 13 / 8 / 4 | 200 / 40 / 17 / 10 / 6 | 286 / 52 / 22 / 14 / 8 |
| List top y | 156 | 252 | 356 |
| Row height / text / icon / padding L,R / mark text | 44 / 14 / 26 / 8,10 / 12 | 52 / 19 / 32 / 10,12 / 16 | 64 / 24 / 40 / 14,18 / 20 |
| List gap / category text | 6 / 12 | 8 / 16 | 10 / 20 |
| Description text / padding | 13 / 10 | 17 / 14 | 22 / 18 |
| Stock & Unlock bar height / text | 32 / 13 | 44 / 17 | 58 / 22 |
| Materials heading w × h | 170×26 | 250×36 | 330×44 |
| Material bar height / text | 46 / 14 | 60 / 18 | 80 / 24 |
| Hint text | 11 | 14 | 18 |
| Button w × h / text / y / gap | 150×44 / 18 / 338 / 12 | 220×60 / 24 / 690 / 18 | 320×84 / 32 / 968 / 24 |
| Bottom lines y / width / height | none | 748 / 300 / 10 | 1050 / 520 / 14 |

Long names: at phone and tablet sizes a row name wraps to two lines before it
gets smaller (never below 11 px), then ends with "…". The description card
grows with its text; the details body scrolls when it runs out of room.

## Acceptance (Studio, phone / tablet / desktop)

1. Opening the fabricator shows the HUD-style menu; nothing from the paper
   panels remains.
2. Filters fit on one line at every size, with no overlap.
3. Every row, info row and material row shows its whole border while idle,
   hovered, selected, scrolled and animating.
4. Bracelet and long descriptions wrap without touching other content; long
   names shrink or wrap but stay at least 11 px.
5. Selecting, filtering, crafting, scrolling, Back, Q, E and gamepad B work
   as before; Output stage shows the new exit control and Q still exits.
6. Hover/press/select grow from the centre with no jitter under fast input;
   reduced motion settles instantly.
