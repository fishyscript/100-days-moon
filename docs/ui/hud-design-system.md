# HUD design system (from the artist's HUD)

The visual rules every new screen should follow, read from the artist's
Studio-authored `StarterGui.HUD` in the Game place (Studio inspection,
2026-10-18). A history copy is in [assets/ui/HUD.rbxm](../../assets/ui/HUD.rbxm).
New UI is built in Figma from these rules ([figma-workflow.md](figma-workflow.md)),
so it matches the HUD without redesigning it.

## Look

- **Monochrome first:** white, near-black and translucent black. The few
  accents carry meaning:
  - green for good or on
  - red for problems or off
- **Hand-drawn texture:** brush-stroke lines, a squiggle behind each hotbar
  slot, a wavy brush stroke behind notifications, and light paper panels.
- **Icons are flat silhouettes:** solid shapes with cut-out details, no
  outlines or gradients (heart, apple, O₂, gear, "?" card). They're
  authored white and tinted in place.
- **Playful but readable:** some pieces sit slightly tilted (the "?" card).
  Text is short and in Title Case ("Pick Up Fuel!", "Close Guide"). Panel
  titles are in capitals ("SETTINGS", "GUIDE").

## Type

All labels use one font family, **Inter** (`rbxassetid://12187365364`;
human, 2026-10-18).

| Use | Weight | Color | Examples |
|---|---|---|---|
| HUD text on the world | Heavy | `#FFFFFF` | Day number, notification text, key hints, slot numbers |
| Text on paper panels | Heavy / Regular | `#2D2D2C` | Panel titles and subtitles, row labels, guide titles/bodies |
| Small headers | SemiBold | `#2D2D2C` | Panel subtitles |
| Text on toggle buttons | Heavy | `#FFFFFF` | OFF / ON (white in every state; Studio check 2026-10-18) |

- No `UIStroke` or `TextStroke` on any label (all `TextStrokeTransparency`
  values are 1).
- Labels use `TextScaled`. Where sizes need to match across rows, cap them
  with a `UITextSizeConstraint` (the guide bodies do,
  [HUDPanels.luau](../../src/client/UI/HUD/HUDPanels.luau)).

## Color and transparency

| Token | Value | Where |
|---|---|---|
| text-light | `#FFFFFF` | Text over the world |
| text-dark | `#2D2D2C` | Text on panels |
| accent-good | `#5DFF05` | Notification dot (tips and good news) |
| accent-problem | `#FF4B4B` | Notification dot for problems (`HUDConfig.NOTIFICATIONS.PROBLEM_COLOR`) |
| low-vital | `#FF5C5C` at 0.65 tint | Low health / hunger / oxygen (`HUDConfig.VITALS`) |
| slot-selected | white, transparency 0.3 | Selected hotbar slot squiggle |
| slot-idle | black, transparency 0.7 | Unselected hotbar slot squiggle |
| icon-on-panel | black, transparency 0.6 | Vital and crewmate stat icons (white art tinted dark) |
| corner-button | white, transparency 0.24 | ? and ⚙ buttons |
| pill-backing | black, transparency 0.79 | Notification and hint backings |

## Art pieces (Roblox image assets)

Reuse these rather than redrawing them.

| Piece | Asset | Notes |
|---|---|---|
| Top/bottom divider lines | `81067042279771`, `84314909871181`, `80353212454753`, `133152121437573` | Brush lines, one per corner |
| Hotbar slot squiggle | `126181420371353` | Tinted for selected/idle |
| Notification / hint backing | `73700664693582`, `129615473331950` | Wavy brush, black 0.79 |
| Vital box / oxygen bar | `122825935981980`, `97001766355115` | Square and wide frames |
| Panel paper | `115345156641294` | Settings and Guide panel body |
| Panel header arrows | `83328097324165` | Curved arrows around the title |
| Panel row backing | `124443291870397` (settings), `72518517339670` (guide) | |
| Guide title underline | `97673264328771` | |
| Close button | `132072706382037` | "< Close …" bar |
| Toggle states | green `134265958427887`, red `104965162836983`, grey `86833508738680` | Stored on the buttons as `GreenV` / `RedV` / `GreyV` StringValues |
| Slider track / knob | `106427366788483` / `121329612958345` | |
| Crewmate row | `82946944666621` | |
| Icons | heart `72036593641780`, apple `108384149559811`, O₂ `134499697955505`, gear `100275133551047`, guide `107669528838056`, dot `101128459493541` | |
| Flat item icons (ours) | `HUDConfig.HOTBAR.FLAT_ITEM_ICONS` (touch action buttons; the hotbar used them until 2026-11-15) | Drawn by [item_icons.py](../../tools/ui/item_icons.py) in the same style, with a soft dark outline |
| Colour item and ore icons (ours, 2026-11-15) | `HUDConfig.HOTBAR.ITEM_ICONS`, `GameConfig.CRAFTING.MENU.UI.ICONS.MATERIALS` | SVGs drawn by [color_icons.mjs](../../tools/ui/color_icons.mjs) into `assets/ui/icons/color/`: a dark outline, camp-palette fills, tier accents T1 cyan, T2 green, T3 violet, T4 red. Asked for by the human for the fabricator v3 menu; approved with the draft, PNGs in `assets/ui/icons/color/png/`. Item IDs live in `HUDConfig.HOTBAR.ITEM_ICONS` (the hotbar and the menu share them since 2026-11-15); the touch action buttons keep the flat white set (`FLAT_ITEM_ICONS`) ([v3 spec](../specs/fabricator-menu-v3.md#figma-draft-2026-11-15)) |
| Aim marker (ours) | dot `128060028755172`, ring `82978727776207`, marks hit `138621914483613` / rejected `73088475826329` / blocked `130716381858469` | Drawn white by [reticles.py](../../tools/ui/reticles.py) and tinted in game; see `HUDConfig.RETICLE` |

## Layout rules

- **Scale, not offset:** sizes and positions use scale.
  `UIAspectRatioConstraint` keeps shapes; `UIListLayout` stacks rows.
- **Fit:** every image uses `ScaleType.Fit`.
- **Safe insets:** the root ScreenGui uses `DeviceSafeInsets` and
  `IgnoreGuiInset`. `ResetOnSpawn` is off so code bindings survive
  respawns.
- **Templates:** a list starts from one hidden template that code clones:
  notification `Bck`, crewmate `Template1`, guide `H1`, settings
  `Template`.
- **Phones:** check every screen at phone (landscape), tablet and desktop.
  Mobile is the main platform (AGENTS.md).

## Naming (Studio instance names = Figma layer names)

The Luau views find pieces by name, so Figma layers use the same
suffixes:

| Suffix | Meaning | Examples |
|---|---|---|
| `F` | A panel frame | `SettingsF`, `GuideF` |
| `H` | Holder / group frame | `ButtonsH`, `CrewmatesH`, `BottomDropH`, `MusicH` |
| `B` | Button | `SettingsB`, `GuideB`, `CloseB`, `OnB`, `OffB`, `NavigatorB` |
| `T` | Text label | `T`, `DaysT`, `TaskT`, `PlrNameT`, `HealthT` |
| `V` | StringValue holding an image id for a state | `GreenV`, `RedV`, `GreyV` |
| `M` | ViewportFrame showing a 3D model (added 2026-11-03, [index spec](../specs/items-aliens-index.md#ui-handoff)) | `ModelM` |
| `Back` / `Fill` / `Icon` | Meter parts | `HealthH.Back`, `HealthH.Fill` |

## Motion

Motion is defined in code, not in the art: `HUDConfig.MOTION`
([HUDController.md](../systems/HUDController.md), "Motion (step 11)").
It's snappy, with `Back Out` arrivals at 0.15–0.3 s and quick exits, and
reduced motion jumps straight to the end. New screens reuse the same
keys, or add their own to that table.

## Item tag and info card (ours, 2026-10-19)

- Both use a dark rounded card instead of the brush hint pill:
  - black at 0.4 transparency (tag) or 0.35 (card)
  - corner radius 8 or 10 px

  They hold two or more lines of text over bright item highlights, where the
  hint pill (0.79, a wavy squiggle) didn't read.
- Text is white Inter: Heavy for names and keys, SemiBold for the key line
  and descriptions.
- A brush divider (`81067042279771`) separates the card's title from its
  body.
- Sources: [HUDAimMarker](../../src/client/UI/HUD/HUDAimMarker.luau),
  [ItemInfoOverlay](../../src/client/UI/ItemInfoOverlay.luau),
  `HUDConfig.RETICLE.TAG` and `HUDConfig.ITEM_INFO`.
