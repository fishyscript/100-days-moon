# Fabricator Menu Reference Mockups — 2026-10-20

Reference art for selection by the human. Nothing has been implemented, imported into Studio/Figma, or committed.

## Files

| Direction | Desktop | Landscape phone | States |
|---|---|---|---|
| A — Split Cards | [A-desktop.png](A-desktop.png) | [A-phone.png](A-phone.png) | [A-states.png](A-states.png) |
| B — Bottom Dock | [B-desktop.png](B-desktop.png) | [B-phone.png](B-phone.png) | [B-states.png](B-states.png) |
| C — One Left Panel | [C-desktop.png](C-desktop.png) | [C-phone.png](C-phone.png) | [C-states.png](C-states.png) |

Desktop: 1920 × 1080. Phone: 2340 × 1080. State strips: 2560 × 1100.
[sheet.png](sheet.png) is a 5760 × 1176 script composite: A, B, C desktops placed unscaled side by side below a 96px label band. The mockups are not regenerated for the sheet.

## Sources and scope

- [HUD design system](../../../docs/ui/hud-design-system.md): read in full; Inter Heavy/SemiBold, white/#2D2D2C, green #5DFF05, red #FF4B4B, brush dividers, F/H/B/T layer suffixes.
- [Fabricator menu spec](../../../docs/specs/fabricator-menu.md): content/state/camera/phone contract. The current human request supersedes its older class-shop visual direction.
- [Generator card](inputs/hud-generator-card.jpg): primary panel-style reference fed to image generation.
- [World HUD](inputs/hud-world-layer.jpg): brush-line and HUD occupancy reference; fed to A desktop generation.
- [Settings panel](inputs/hud-settings-panel.jpg): inspected for layout and close-bar treatment.
- [Current broken menu](inputs/current-menu-broken.webp): inspected only for context; not fed as a style template.
- [Fabricator model](inputs/fabricator-model.png): machine reference fed to initial generation.
- Source input SHA-256 hashes are recorded in generation-record.json and checked by compose.ps1. All five inputs remained unchanged.

These are AI-generated illustrations of the game scene, not captured gameplay screenshots. The machine, world, icons, font shapes, brush art and token colors are visual approximations; the document above remains authoritative for an actual build. The generated knife is an illustrative preview, not an approved replacement asset. Raster PNGs do not contain editable Figma layers or embedded font definitions.

## A — Split Cards

A catalog card at left and a separate details card at right frame the glowing item. This is the closest sibling to the new generator status card and keeps scanning familiar.
On phone, the list becomes a two-row scrolling viewport; Back and Craft are pinned below the cards. Description, stock and material cost remain visible. Remaining recipes/categories are below the fold. Two large rows avoid shrinking the full catalog.

Desktop retains a quiet DAY / 002 with long fading divider lines. Phone hides it. Key hints, hotbar, vitals and corner shortcuts are hidden while the menu is open. Short rows have no state symbol. Ready dots are on the right in the mockups; the A state strip places its sample ready dot on the left, a small generated positional inconsistency to normalize if chosen.

## B — Bottom Dock

A compact details card sits at upper left; the catalog occupies a wide bottom dock with three category columns. The plate and hovering knife remain above the dock.
On phone, the dock changes to a horizontal scroller showing the three WEAPONS recipes and a MINING continuation. The rest of MINING and SUIT are farther right. Details and large Back/Craft buttons remain pinned. This gives more visible recipe choices on phone than A/C, while consuming lower world space.

The world HUD is hidden. The final phone removes decorative recipe thumbnails to make room for text and touch targets. Desktop/state-strip thumbnails are flat white silhouette concepts. This horizontal catalog is an intentional layout exploration beyond the spec's original single vertical list.

## C — One Left Panel

One tall left card combines the catalog, selected-item details and a compact material chip. The right side remains open to the machine and moon.
The shortest phone view shows one large selected row in a scrolling catalog viewport, with details and large Back/Craft buttons pinned beneath. This maximizes persistent detail readability, at the cost of seeing fewer alternative recipes at once. Other recipes/categories are below the fold, not removed.

The world HUD is hidden. The selected phone row is light with dark text, while desktop uses a subtler pale backing; both stay monochrome. The C phone's selected backing is intentionally retained from generation as a high-contrast touch variation. Material chips are informational, not buttons.

## Content and exact text

All three desktops contain the full catalog. All have Space Knife selected and green Ready CRAFT. All phone mockups retain the selected name/type, description, stock, requirement, Back and Craft. Only list viewport visibility differs.

The example cost is intentionally just Iron so the Ready state is coherent. Red/undiscovered material examples appear in the state strips rather than alongside an enabled craft. These counts are reference copy, not a claim about live recipe balance.

### Catalog copy shared by all directions

| Group | Exact item text | State text/mark |
|---|---|---|
| WEAPONS | Space Knife | Green dot; selected |
| WEAPONS | Energy Rifle | No mark |
| WEAPONS | Rifle Battery | 0 LEFT |
| MINING | Lunar Tech Pickaxe T2 | Green dot |
| MINING | Lunar Tech Pickaxe T3 | No mark |
| MINING | Lunar Tech Pickaxe T4 | Lock + LV 3 |
| SUIT | Lunar Bracelet T1 | Green dot |
| SUIT | Lunar Bracelet T2 | No mark |
| SUIT | Lunar Bracelet T3 | Lock + LV 3 |
| SUIT | Oxygen Capacity T1 | Green dot |
| SUIT | Oxygen Capacity T2 | No mark |
| SUIT | Oxygen Capacity T3 | Lock + LV 3 |

### Menu copy

```text
FABRICATOR
WEAPONS
MINING
SUIT
Space Knife
Weapon
Reliable close-range protection.
Expedition stock: 2 left
REQUIRED MATERIALS
Iron 3 / 2
< Back
CRAFT
LV 3
0 LEFT
```

The less-than sign in "< Back" is the existing HUD-style back affordance; the button name is Back. "Iron" and "3 / 2" are separate aligned labels in some images but read as the same material row. Description/stock may wrap on phone without changing words. A desktop additionally uses "DAY" and "002".

Phone visible catalog text:
- A: WEAPONS, Space Knife, Energy Rifle.
- B: WEAPONS, Space Knife, Energy Rifle, Rifle Battery, 0 LEFT, MINING.
- C: WEAPONS, Space Knife.

### State-strip copy, all three directions

```text
ROW MARKS
Ready
Short
Locked
Out Of Stock
Space Knife
Energy Rifle
Lunar Tech Pickaxe T4
LV 3
Rifle Battery
0 LEFT
CRAFT STATES
Ready
CRAFT
Short
CRAFT
Locked
SHIELD LV 3
Out Of Stock
OUT OF STOCK
Previous Tier
NEEDS T1
Reserved
RESERVED
Item Waiting
TAKE ITEM FIRST
Waiting
CRAFTING…
REQUIRED MATERIALS
Iron 3 / 2
Iron 1 / 2
???
```

State-strip identifiers are A, B or C. CRAFTING… is specified with U+2026; pixels show a three-dot ellipsis, and a raster cannot prove an underlying Unicode code point.
No known misspelled, garbled or missing visible label remains after review. Not all catalog items are simultaneously visible on phone by design.

## Phone geometry check

Measured approximately from the final native generated raster, then expressed at 380 logical pixels of height. These are visible artwork bounds, not tested runtime hit regions.

| Final phone | Smallest visible selectable-row height | Smaller Back/Craft height | Approx. side inset |
|---|---:|---:|---:|
| A | 63 px | 48 px | 44 px |
| B | 49 px | 50 px | 50 px |
| C | 49 px | 62 px | 56 px |

The 2340 × 1080 exports represent roughly 823 × 380 logical pixels. No hover-only controls are depicted. Actual DeviceSafeInsets and interaction behavior require implementation/testing after selection; no Studio/mobile-runtime verification was performed.

## Figma-ready layer names

These are suggested future names only. F = panel frame, H = holder/group, B = button, T = text. Icon follows the existing doc convention. Every repeated recipe uses a template with the exact same child names.

### Shared recipe and detail components

```text
RecipeTemplateB
  SelectionIcon
  ItemIcon
  NameT
  StateH
    ReadyIcon
    LockIcon
    LevelT
    StockT

CategoryH
  TitleT
  DividerIcon
  RecipesH
    RecipeTemplateB

DetailsH
  ItemH
    NameT
    TypeT
  DescriptionT
  ExpeditionStockT
  DividerIcon
  MaterialsH
    HeaderT
    MaterialTemplateH
      MaterialIcon
      NameT
      CountT
      UnknownT

ButtonsH
  BackB
    LabelT
  CraftB
    LabelT
    LockIcon
```

For short materials, StateH is empty. Unknown material displays UnknownT = "???" and hides MaterialIcon/NameT/CountT. Ready CRAFT and every blocked state reuse CraftB; they are not eight simultaneous live buttons. State-strip examples demonstrate the alternatives.

### A structure

```text
FabricatorF
  SafeAreaH
    CatalogF
      HeaderH
        TitleT
      DividerIcon
      CatalogScrollH
        WeaponsH
        MiningH
        SuitH
        ScrollIndicatorH
    DetailsF
      DetailsH
    ButtonsH
      BackB
      CraftB
```

Phone moves BackB beneath CatalogF and CraftB beneath DetailsF. Preserve a layout-defined empty center for the world item; no ViewportFrame preview is proposed.

### B structure

```text
FabricatorF
  SafeAreaH
    DetailsF
      HeaderH
        TitleT
      DetailsH
      ButtonsH
        BackB
        CraftB
    CatalogDockF
      CatalogScrollH
        WeaponsH
        MiningH
        SuitH
      ScrollIndicatorH
      NextB
        ArrowIcon
```

Desktop groups use columns; phone catalog scrolls horizontally. NextB is an optional large touch alternative to swiping, represented by the visible right chevron.

### C structure

```text
FabricatorF
  SafeAreaH
    LeftF
      HeaderH
        TitleT
      CatalogScrollH
        WeaponsH
        MiningH
        SuitH
        ScrollIndicatorH
      DividerIcon
      DetailsH
        MaterialsH
          HeaderT
          MaterialChipH
            NameT
            CountT
            UnknownT
      ButtonsH
        BackB
        CraftB
```

CatalogScrollH changes height on short phones while DetailsH and ButtonsH remain pinned. No layout/design has been written into Figma.

## Regeneration history

19 image-tool outputs were produced for 9 selected final images. All originals are preserved in generated/. No generated text was painted over or replaced by a script.

| Deliverable | Revisions | Why |
|---|---:|---|
| A-desktop | 1 | Removed incorrect gray dots from short rows; simplified material icon. |
| B-desktop | 0 | Initial layout and all twelve names passed visual text review. |
| C-desktop | 0 | Initial layout and all twelve names passed visual text review. |
| A-phone | 3 | Enlarged rows/buttons and improved margins; removed clipped below-fold text; the third attempt dropped Iron, restored in the fourth. |
| B-phone | 3 | Enlarged controls, removed decorative thumbnails, and corrected dock safe insets. |
| C-phone | 2 | Enlarged controls and changed to a one-row scrolling viewport to keep details readable. |
| A-states | 0 | All required state labels present and legible. |
| B-states | 1 | Replaced bullet-like battery symbol and removed material icons, including the icon that revealed an undiscovered material. |
| C-states | 0 | All required state labels present and legible. |

The image-generation service writes its own automatic cache. The authored script, notes, copied generated sources and deliverables are all inside this requested concept directory. No other project file was changed by this task.

## Export procedure

[compose.ps1](compose.ps1) reads [generation-record.json](generation-record.json), copies cached original generations into generated/, normalizes dimensions, and builds the comparison sheet with installed Inter labels. It performs no creative repainting or text correction. Requested output dimensions differ slightly from the image tool's native dimensions; normalization is a single high-quality resample, with no cropping.

Run from this folder if needed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\compose.ps1
```

[verification.json](verification.json) records export sizes and the input-hash check.

## Exact prompts

The following are the exact prompts submitted, including corrective attempts. Initial generations used the local references described above; phone versions used their corresponding desktop or previous phone image; state corrections used their previous strip. No Studio or Figma tools were used.

### A-desktop

Selected as: Earlier attempt, retained for provenance

```text
Generate ONE polished game UI REFERENCE MOCKUP, Direction A "Split Cards", desktop landscape 1920x1080. Save the image under C:/Users/sreek/100-days-moon/assets/concepts/fabricator-menu-2026-10-20/ only. It is a concept, not implementation.
Attached references: the generator status card is the EXACT visual style reference (heavy white Inter, #2D2D2C soft rounded dark cards, very faint hand-sketched hairline top/bottom edges); the world HUD supplies restrained brush divider lines; the machine is the EXACT fabricator design (olive green and tan industrial dual robot arms with overhead beam and round cyan build plate). Recreate this machine front-on in a dark, low-poly lunar night landscape with sparse stars and low rocky horizon. The scene should look like a Roblox gameplay camera. Keep machine medium sized centered x=960 y=550, plate near y=680. A simple luminous white space knife hovers upright over the cyan plate. NO UI across the middle 40% of screen. No logos/real brands, no class shop, no coins, no odds, no rolls.
Visual style: white/near black UI; only UI accent #5DFF05 for good, #FF4B4B for problem. Cyan belongs only to 3D machine/knife light. Heavy Inter typography with SemiBold descriptions, NO text outlines or strokes. Minimal flat white silhouette lock icons. Not cyberpunk, no shiny frames, no technical decorations.
LAYOUT: left dark rounded catalog card x60 y130 width500 height830, right separate dark rounded details card x1370 y250 width490 height660. Selected row has translucent white backing and small white left brush. Every item has only one state indicator at right. Faint world HUD DAY 002 top center between fading brush lines. Hide all world key hints, hotbar and vitals while open.
TEXT, accurately copy EXACT spelling/case, never invent text:
left card title "FABRICATOR".
group "WEAPONS"
"Space Knife" [green dot, selected]
"Energy Rifle" [no mark]
"Rifle Battery" ["0 LEFT"]
group "MINING"
"Lunar Tech Pickaxe T2" [green dot]
"Lunar Tech Pickaxe T3" [no mark]
"Lunar Tech Pickaxe T4" [white lock and "LV 3"]
group "SUIT"
"Lunar Bracelet T1" [green dot]
"Lunar Bracelet T2" [no mark]
"Lunar Bracelet T3" [white lock and "LV 3"]
"Oxygen Capacity T1" [green dot]
"Oxygen Capacity T2" [no mark]
"Oxygen Capacity T3" [white lock and "LV 3"]
Use spacious 42px+ rows and clean 24px+ text, all twelve visible on desktop.
Right card exact text:
"Space Knife" [very large Heavy]
"Weapon"
"Reliable close-range protection."
"Expedition stock: 2 left"
a soft hand-drawn white brush separator
"REQUIRED MATERIALS"
"Iron 3 / 2" [green]
Only this one material is required for this ready-state example. No red or unknown cost in ready state.
Bottom right card has wide bright green rounded "CRAFT" with very dark lettering and 70px height; underneath a muted full width "< Back" bar with white lettering.
Result should have a restrained friendly handmade HUD style, directly sibling to generator card, not copying the broken class shop. Every text line readable and correctly spelled. Single image, no labels outside UI, no device frame.
```

### A-desktop-v2

Selected as: A-desktop.png

```text
Edit the attached mockup with only these corrections. Preserve every existing word, layout, scene, machine and typography. REMOVE the gray dot at the right of Energy Rifle, Lunar Tech Pickaxe T3, Lunar Bracelet T2, Oxygen Capacity T2. Those short-material rows must have NOTHING in the state-mark position, just blank space. Keep green ready dots, white locks with LV 3, and 0 LEFT as-is. Make the small Iron resource icon a flat solid white silhouette, no 3D shading. Do not add any new words. Exact text must stay fully legible. Maintain 1920x1080 landscape composition.
```

### B-desktop

Selected as: B-desktop.png

```text
Create one 1920x1080 desktop game UI reference mockup, Direction B "Bottom Dock". Use the attached generator HUD card for exact styling and attached dual-arm fabricator for the machine. This is an alternative layout, not split side cards.
Dark Roblox low-poly lunar night scene, sparse stars. Front-on olive/tan dual-arm machine with overhead beam, centered on screen in the upper 2/3. Round cyan build plate around x960 y620; a bright simple space knife floats over it around x960 y480. CENTER at x960 y540 MUST be clear of UI.
UI: restrained near-black #2D2D2C rounded cards with faint sketchy edges, hand drawn white brush dividers, white Inter Heavy text, Inter SemiBold body. Only UI accent green #5DFF05 for good and red #FF4B4B for problems. Machine cyan is world light only. Flat white silhouette icons only. No text strokes, gradients, decorative sci-fi labels, logos, class-shop content, coins, odds or rolls.
LAYOUT: A wide bottom catalog dock begins y730 and extends to y1040, with three side-by-side category columns. All twelve catalog items visible, readable: WEAPONS column x70-610 has 3 rows; MINING column x650-1230 has 3 rows; SUIT column x1270-1850 has 6 rows with 38px row pitch. No interaction under center plate above y700. Selected row pale white translucent rounded backing and short white brush on left, NOT green outline. A compact details card at upper left x60 y120 width520 height560 includes all selected info and two buttons. Right above dock is clear world. Day HUD can be hidden. World key hints/vitals/hotbar hidden; faint bottom brush line under dock only.
EXACT TEXT:
Details title "FABRICATOR", then "Space Knife", "Weapon", "Reliable close-range protection.", "Expedition stock: 2 left", "REQUIRED MATERIALS", "Iron 3 / 2" in green. At bottom two buttons side by side: "< Back" in gray, "CRAFT" green with dark label.
Dock:
"WEAPONS"
"Space Knife" selected, green dot
"Energy Rifle" NO mark at all (no gray dot)
"Rifle Battery" small "0 LEFT"
"MINING"
"Lunar Tech Pickaxe T2" green dot
"Lunar Tech Pickaxe T3" NO mark at all
"Lunar Tech Pickaxe T4" white lock + "LV 3"
"SUIT"
"Lunar Bracelet T1" green dot
"Lunar Bracelet T2" NO mark
"Lunar Bracelet T3" white lock + "LV 3"
"Oxygen Capacity T1" green dot
"Oxygen Capacity T2" NO mark
"Oxygen Capacity T3" white lock + "LV 3"
Exact spelling, no duplicate text, all fonts large legible. Only one material, Iron, in ready example. Every item has at most one state mark. The whole menu must be a sibling to reference generator card. No device frame or annotations.
```

### C-desktop

Selected as: C-desktop.png

```text
Create one 1920x1080 desktop game UI reference mockup, Direction C "One Left Panel". Attachments show the EXACT new HUD generator-card style and the exact new dual-arm fabricator model.
Scene: dark low-poly Roblox lunar night with sparse stars. Front-on olive/tan dual-arm fabricator centered x1050, plate at y670. Simple white glowing space knife hovering upright above round cyan plate. Keep middle of screen x960 y540 completely clear of UI. Machine readable and generously framed; camera facing machine.
DIFFERENT LAYOUT: Everything interactive is inside ONE tall dark rounded card at x50 y70 width600 height960. Nothing at right or bottom center. The card holds catalog at top and selected-item details integrated at bottom. Integrated white brush divider between sections. All twelve catalog rows visible on desktop with compact yet legible Inter Heavy 24-26px text, approx 34px row pitch. Catalog top y160-690; details bottom y700-920; buttons y940-1000. No oversized title wasting space. Large beautiful open lunar view fills right two-thirds.
Style matches generator card: #2D2D2C charcoal rounded panel, faint hand sketched edge, WHITE Inter Heavy with SemiBold small labels, no strokes. Only UI accents #5DFF05 green for ready and #FF4B4B red for short. Cyan only on world machine. No ornamental sci-fi graphics. Flat white silhouette locks. Pale selected row backing with short white brush on left. No logos, class-shop, coins, odds, rolls.
EXACT TEXT, copy carefully:
"FABRICATOR"
"WEAPONS"
"Space Knife" [selected, green dot]
"Energy Rifle" [no mark, NO gray dot]
"Rifle Battery" ["0 LEFT"]
"MINING"
"Lunar Tech Pickaxe T2" [green dot]
"Lunar Tech Pickaxe T3" [no mark]
"Lunar Tech Pickaxe T4" [lock + "LV 3"]
"SUIT"
"Lunar Bracelet T1" [green dot]
"Lunar Bracelet T2" [no mark]
"Lunar Bracelet T3" [lock + "LV 3"]
"Oxygen Capacity T1" [green dot]
"Oxygen Capacity T2" [no mark]
"Oxygen Capacity T3" [lock + "LV 3"]
Below brush divider, selected details:
"Space Knife"
"Weapon"
"Reliable close-range protection."
"Expedition stock: 2 left"
"REQUIRED MATERIALS"
one compact rounded material CHIP with exact text "Iron 3 / 2" in green (only one material required, all sufficient)
bottom buttons side by side "< Back" gray, "CRAFT" green with dark text. Buttons about 65px tall.
Hide the day counter, key hints, hotbar, vitals to keep this focused. Optional very faint world brush line only at upper right. Keep center completely clear. Single image no device or contact sheet, text perfectly spelled.
```

### A-phone

Selected as: Earlier attempt, retained for provenance

```text
Create a LANDSCAPE PHONE UI mockup of Direction A "Split Cards", matching attached desktop design but genuinely REFLOWING for 380 logical pixels of height, not shrinking desktop. Output 2340x1080 pixels (2.1667:1), no device frame. Keep at least 130px left and right notch-safe margin, and 54px top/bottom safe padding. At this raster scale 128px = 45 logical px: every item row and Back/Craft hit rectangle must be at least 128px tall. Fonts for body >=40px (14 logical px). Headers 55-64px.
Scene remains dark Roblox lunar night, exact attached olive/tan dual-arm machine front-on, cyan plate, white space knife hovering in the MIDDLE of the screen. Center 38-40% must be clear of UI. Hide ALL day HUD, key hints, hotbar, vitals.
Left dark rounded card from x130 to720, y65 to865 has title "FABRICATOR", and a SCROLLING LIST VIEWPORT showing just:
"WEAPONS"
"Space Knife" [selected pale backing, green dot]
"Energy Rifle" [NO mark, no gray dot]
"Rifle Battery" ["0 LEFT"]
"MINING" [next category header toward bottom, further recipes below fold]
A clear simple narrow scroll rail inside right edge communicates more rows; do NOT squeeze all recipes into phone. SUIT and remaining catalog below fold, not extra controls.
Bottom left from y885 to1018 a full-width charcoal "< Back" button, white Heavy type.
Right separate dark rounded detail card x1590 to2210, y65 to865 with exact text:
"Space Knife" [large white]
"Weapon"
"Reliable close-range protection." [may wrap onto 2 lines]
"Expedition stock: 2 left" [may wrap as needed, keep exact words]
white brush divider
"REQUIRED MATERIALS" [may wrap 2 lines]
"Iron 3 / 2" [green, flat white silhouette iron icon optional].
Bottom right y885 to1018 bright green #5DFF05 "CRAFT" button dark text.
Use reference card styling: #2D2D2C rounded dark panels, faint hand sketched edge, white Inter Heavy and SemiBold, NO text strokes, no bright borders, no sci-fi ornament. Only UI green good/red short accents. Cyan only on machine. Back and Craft are pinned outside scrolling region. No logos, coins, odds, rolls. All text spelled exactly. Single screenshot-like phone viewport.
```

### B-phone

Selected as: Earlier attempt, retained for provenance

```text
Generate one 2340x1080 landscape PHONE reference mockup reflowing attached Direction B bottom-dock desktop design. This is a UI screenshot-like illustration, no phone device frame. Use exact same charcoal rounded generator-style panels, faint sketched edge, white Inter Heavy and SemiBold, no text strokes, brush dividers, green #5DFF05 ready only, flat white silhouettes. Scene is dark Roblox moon with same olive/tan two-arm machine front-on and a white space knife hovering over cyan plate, center of viewport x1170 y480. No logos, coins, rolls, odds.
Phone composition: at 380 logical pixels high, target heights must be at least 44 logical px =126 output pixels. Leave 140px left/right safe margins,54px top/bottom. The bottom catalog becomes a horizontally swipeable strip of large recipe tiles in grouped sections. It occupies ONLY bottom y800-1026. Show exactly a "WEAPONS" group header and 3 wide side-by-side row-like tiles below it at y864-1010 (146px tall):
"Space Knife" selected pale backing with green dot.
"Energy Rifle" no mark.
"Rifle Battery" with "0 LEFT".
At very right show next group header "MINING" and a small continuation/scroll cue, with its items offscreen to the right. SUIT further right offscreen. Keep all name labels completely readable, no midword clipping. Fine horizontal scroll rail above strip implies sideways scroll, not category tabs.
Upper left details card x140 to830, y54 to750. EXACT text in a compact readable arrangement with body >=42px:
"FABRICATOR"
"Space Knife" and "Weapon"
"Reliable close-range protection." (may wrap)
"Expedition stock: 2 left"
"REQUIRED MATERIALS"
"Iron 3 / 2" green
Buttons side by side at bottom of card y600-744, each >=128px high: "< Back" gray, "CRAFT" bright green dark letters. Do not let button words run together.
Center and right show the machine, with hovering knife in center horizontal area; keep absolute screen center free of UI. Plate entirely above dock. Hide hotbar, key hints, vitals, DAY. No extra labels or claims. Do NOT shrink the full desktop catalog onto phone; only WEAPONS items visible in the swipe strip. All text spelled exactly.
```

### C-phone

Selected as: Earlier attempt, retained for provenance

```text
Generate one 2340x1080 landscape PHONE reference mockup reflowing attached Direction C ONE LEFT PANEL desktop. Do not simply shrink desktop. Dark Roblox lunar night scene, exact same olive/tan dual robotic arm machine front-on and glowing white space knife hovering over round cyan plate in the center/right. Center screen x1170,y540 clear of UI.
One single integrated rounded charcoal card only on left x140 to900 y54 to1026. 140px side safe margin. NOTHING on right or bottom center. One integrated panel with scrolling catalog upper section and FIXED details/button area below. Use exact generator card look #2D2D2C, faint hand drawn edges/brush dividers, white Inter Heavy and SemiBold, no text outlines. Only green #5DFF05 ready/red #FF4B4B shortage, world cyan only on machine.
Phone is 380 logical px high: every selectable row and Back/Craft button at least 44 logical px =126 output px. Large clear text >=40px raster. Tight but calm.
Exact content:
Top "FABRICATOR" at y90.
"WEAPONS" at y165.
Scrolling viewport y210 to500: TWO visible full-height rows, each >=130px:
"Space Knife" [selected, green dot]
"Energy Rifle" [no mark at all]
Small simple vertical scroll rail at right of list. Other WEAPONS items and MINING/SUIT below fold. Do not draw extra clipped text.
Brush divider at y520.
Pinned details y545-835:
"Space Knife" [white title]
"Weapon"
"Reliable close-range protection." [may wrap to 2 lines]
"Expedition stock: 2 left"
"REQUIRED MATERIALS"
One small charcoal material chip "Iron 3 / 2" [green text, no shaded icon].
Buttons y875-1010, 135px high, side by side: "< Back" gray, "CRAFT" green dark text.
Keep ALL details and both buttons visible. Do not compress catalog rows to show twelve items. Everything integrated into one tall left panel, rest of screen machine and moon. No day HUD, key hints, hotbar, vitals, device frame, logos, class shop, coins, odds, rolls. Text exact spelling, no extra text.
```

### A-phone-v2

Selected as: Earlier attempt, retained for provenance

```text
Revise this landscape phone mockup for REAL LARGE TOUCH TARGETS. Keep exact existing text/style/scene, only reflow. Output aspect ratio 2340:1080. Treat height as 380 logical pixels. Crucial: Space Knife, Energy Rifle, Rifle Battery rows must EACH occupy 48 logical pixels tall (12.6% of total image height), not the current 30. Selected row backing same 48px height; other two rows each have equal 48px tall invisible hit area. Make FABRICATOR title smaller to gain height. WEAPONS small header. Three full rows + MINING header fit above pinned Back. REMOVE the clipped Lunar Tech Pickaxe T2 text entirely; list ends immediately below MINING header with scroll rail. Keep Space Knife green dot, Energy Rifle NO mark, Rifle Battery 0 LEFT. Keep all right card text: Space Knife; Weapon; Reliable close-range protection.; Expedition stock: 2 left; REQUIRED MATERIALS; Iron 3 / 2. Convert the Iron icon to a FLAT WHITE silhouette, not 3D. Back and CRAFT already tall: retain at least 50 logical px. NOTCH SAFE: Move outer left card edge and Back rightward to 6% of viewport width, and right card/Craft leftward so 6% viewport width is empty on right. That means about 140px at requested 2340 width. Keep space knife over plate at center clear. No invented text; retain spelling. Top and bottom safe margins at least 5% of viewport height.
```

### B-phone-v2

Selected as: Earlier attempt, retained for provenance

```text
Revise this bottom-dock phone mockup to solve touch target and safe-margin failures. Preserve exact words and visual style, exact machine scene. Output aspect 2340:1080, landscape phone height is 380 logical pixels.
1. Increase Back and CRAFT buttons to 52 logical px high = 13.7% of full image height. They currently are too small. Shrink/remove decorative knife icon thumbnail at top of details card to gain space. Title FABRICATOR smaller, details remain readable. Both button rects obvious and tall, side by side.
2. Bottom strip's three recipe tiles EACH at least 48 logical px high, 12.6% image height. Row labels Space Knife [green dot], Energy Rifle [NO mark], Rifle Battery [0 LEFT], exact. WEAPONS above. MINING continuation header can stay small at right. No partly cut text.
3. Move entire bottom dock within 6% inset on both left and right. Add bottom padding 5% of full image height. Currently dock touches screen edges. Keep upper card also within safe margins.
4. ALL selected details remain visible and readable: "FABRICATOR", "Space Knife", "Weapon", "Reliable close-range protection.", "Expedition stock: 2 left", "REQUIRED MATERIALS", "Iron 3 / 2", "< Back", "CRAFT".
Use a flat solid white Iron silhouette, no dimensional icon shading. Only green for ready in UI. Center preview is unobstructed and plate above bottom dock. Nothing else changes. No text outside these exact words.
```

### C-phone-v2

Selected as: Earlier attempt, retained for provenance

```text
Revise this one-left-panel phone mockup for larger touch targets and smaller title. Keep same words and scene, one integrated left card only. Output 2340x1080 aspect 2.1667:1. Whole image represents 380 logical px high.
Precise logical layout within 18px top/bottom safety:
Card at x50 logical px, width265 logical px, y18 to362.
FABRICATOR title reduced to 22px font at y28.
WEAPONS 14px font at y59.
Space Knife selected row y80-128 =48px high, green dot.
Energy Rifle no-mark row y129-177 =48px high.
Brush divider at y183.
Selected details below with much tighter vertical spacing than current: Space Knife 21px at y191; Weapon 14px at y214; Reliable close-range protection. 14px at y235 (one line if fits); Expedition stock: 2 left 14px at y254; REQUIRED MATERIALS 14px at y275; compact chip Iron 3 / 2 green 16px at y294.
Back and CRAFT side by side, top311 bottom359 =48 logical px high; "< Back" white on gray, "CRAFT" dark on green.
Make the 48px row/button heights unmistakably tall (12.6% of full image height each). No huge title, no redundant vertical gaps, no clipped labels. Scroll rail right of two-row viewport only. 50 logical px notch safe margin left, corresponding to ~140px at output size. No UI on right or center, no day HUD/hotbar. Preserve all exact words and rendering. Only flat white icons; no outlines on text.
```

### A-states

Selected as: A-states.png

```text
Create a single wide UI COMPONENT STATE STRIP, landscape 2560x1100, crisp large perfectly legible typography. Not a game screenshot, no machine, just component examples on a flat near-black background. Use attached HUD generator card style: charcoal #2D2D2C rounded cards, faint hand-sketched light edge, white Inter Heavy text and SemiBold captions, no text strokes, simple brush dividers. Only accents green #5DFF05 and red #FF4B4B. No logos or extraneous labels.
Three horizontal bands:
TOP BAND title "ROW MARKS", exactly 4 side-by-side sample recipe rows, small exact captions ABOVE each:
caption "Ready"; row "Space Knife" with small GREEN DOT.
caption "Short"; row "Energy Rifle" with NO state mark, completely blank right.
caption "Locked"; row "Lunar Tech Pickaxe T4" with solid WHITE LOCK plus "LV 3". May wrap name to 2 lines, maintain exact text.
caption "Out Of Stock"; row "Rifle Battery" with "0 LEFT".
MIDDLE BAND title "CRAFT STATES", EXACTLY EIGHT clearly separate button examples in a 4-column by 2-row array. Buttons row-major:
1 Green button black text "CRAFT", caption "Ready".
2 Gray button white text "CRAFT", caption "Short".
3 Gray button white lock plus text "SHIELD LV 3", caption "Locked".
4 Gray button white text "OUT OF STOCK", caption "Out Of Stock".
5 Gray button white text "NEEDS T1", caption "Previous Tier".
6 Gray button white text "RESERVED", caption "Reserved".
7 Gray button white text "TAKE ITEM FIRST", caption "Item Waiting".
8 Gray slightly darker pressed button white text "CRAFTING…" (single Unicode ellipsis U+2026), caption "Waiting".
BOTTOM BAND title "REQUIRED MATERIALS", THREE horizontally aligned material examples:
"Iron 3 / 2" in green; "Iron 1 / 2" in red; "???" in white. NO numbers after ???, no other text.
All text exactly spelled, no omissions, no duplicate buttons beyond the two required CRAFT buttons. No descriptions. Keep whitespace between samples. The labels are the most important thing.
Direction A. Row examples are full-width list row backings, selected Space Knife has pale white translucent backing and short white brush at left. Buttons use broad rounded rectangles. Material samples use simple flat horizontal rows, not chips. Small title A at top left.
```

### B-states

Selected as: Earlier attempt, retained for provenance

```text
Create a single wide UI COMPONENT STATE STRIP, landscape 2560x1100, crisp large perfectly legible typography. Not a game screenshot, no machine, just component examples on a flat near-black background. Use attached HUD generator card style: charcoal #2D2D2C rounded cards, faint hand-sketched light edge, white Inter Heavy text and SemiBold captions, no text strokes, simple brush dividers. Only accents green #5DFF05 and red #FF4B4B. No logos or extraneous labels.
Three horizontal bands:
TOP BAND title "ROW MARKS", exactly 4 side-by-side sample recipe rows, small exact captions ABOVE each:
caption "Ready"; row "Space Knife" with small GREEN DOT.
caption "Short"; row "Energy Rifle" with NO state mark, completely blank right.
caption "Locked"; row "Lunar Tech Pickaxe T4" with solid WHITE LOCK plus "LV 3". May wrap name to 2 lines, maintain exact text.
caption "Out Of Stock"; row "Rifle Battery" with "0 LEFT".
MIDDLE BAND title "CRAFT STATES", EXACTLY EIGHT clearly separate button examples in a 4-column by 2-row array. Buttons row-major:
1 Green button black text "CRAFT", caption "Ready".
2 Gray button white text "CRAFT", caption "Short".
3 Gray button white lock plus text "SHIELD LV 3", caption "Locked".
4 Gray button white text "OUT OF STOCK", caption "Out Of Stock".
5 Gray button white text "NEEDS T1", caption "Previous Tier".
6 Gray button white text "RESERVED", caption "Reserved".
7 Gray button white text "TAKE ITEM FIRST", caption "Item Waiting".
8 Gray slightly darker pressed button white text "CRAFTING…" (single Unicode ellipsis U+2026), caption "Waiting".
BOTTOM BAND title "REQUIRED MATERIALS", THREE horizontally aligned material examples:
"Iron 3 / 2" in green; "Iron 1 / 2" in red; "???" in white. NO numbers after ???, no other text.
All text exactly spelled, no omissions, no duplicate buttons beyond the two required CRAFT buttons. No descriptions. Keep whitespace between samples. The labels are the most important thing.
Direction B. Row examples are wider dock recipe TILE backings with flat white item silhouette on left, selected Space Knife tile has pale white stroke/backing. Buttons are rounded dock buttons. Material samples use flat full-width rows. Small title B at top left.
```

### C-states

Selected as: C-states.png

```text
Create a single wide UI COMPONENT STATE STRIP, landscape 2560x1100, crisp large perfectly legible typography. Not a game screenshot, no machine, just component examples on a flat near-black background. Use attached HUD generator card style: charcoal #2D2D2C rounded cards, faint hand-sketched light edge, white Inter Heavy text and SemiBold captions, no text strokes, simple brush dividers. Only accents green #5DFF05 and red #FF4B4B. No logos or extraneous labels.
Three horizontal bands:
TOP BAND title "ROW MARKS", exactly 4 side-by-side sample recipe rows, small exact captions ABOVE each:
caption "Ready"; row "Space Knife" with small GREEN DOT.
caption "Short"; row "Energy Rifle" with NO state mark, completely blank right.
caption "Locked"; row "Lunar Tech Pickaxe T4" with solid WHITE LOCK plus "LV 3". May wrap name to 2 lines, maintain exact text.
caption "Out Of Stock"; row "Rifle Battery" with "0 LEFT".
MIDDLE BAND title "CRAFT STATES", EXACTLY EIGHT clearly separate button examples in a 4-column by 2-row array. Buttons row-major:
1 Green button black text "CRAFT", caption "Ready".
2 Gray button white text "CRAFT", caption "Short".
3 Gray button white lock plus text "SHIELD LV 3", caption "Locked".
4 Gray button white text "OUT OF STOCK", caption "Out Of Stock".
5 Gray button white text "NEEDS T1", caption "Previous Tier".
6 Gray button white text "RESERVED", caption "Reserved".
7 Gray button white text "TAKE ITEM FIRST", caption "Item Waiting".
8 Gray slightly darker pressed button white text "CRAFTING…" (single Unicode ellipsis U+2026), caption "Waiting".
BOTTOM BAND title "REQUIRED MATERIALS", THREE horizontally aligned material examples:
"Iron 3 / 2" in green; "Iron 1 / 2" in red; "???" in white. NO numbers after ???, no other text.
All text exactly spelled, no omissions, no duplicate buttons beyond the two required CRAFT buttons. No descriptions. Keep whitespace between samples. The labels are the most important thing.
Direction C. Row examples are compact list rows with state dot on LEFT for ready, state LV 3 and 0 LEFT on RIGHT. Space Knife row pale backing with tiny white brush at left. Bottom material examples MUST be distinct compact rounded chips. Buttons softly rounded. Small title C at top left.
```

### A-phone-v3

Selected as: Earlier attempt, retained for provenance

```text
Make a FINAL phone accessibility correction to this mockup. Change left scrolling list to ONLY TWO VISIBLE ROWS, Space Knife and Energy Rifle. REMOVE Rifle Battery and MINING from visible viewport (they are below scroll, not deleted from catalog). Use freed space to make BOTH Space Knife and Energy Rifle row cards TWICE AS TALL as current ones. They must be generously tall touch targets, each about one SIXTH of entire image height. Selected Space Knife pale backing with green dot at right, Energy Rifle no mark. Scroll rail only spans list. Do not draw partial clipped labels. Keep the title FABRICATOR modest.
Move leftmost UI edge to 7% of full width and rightmost UI edge to93% full width. Keep Back/Craft tall pinned. Remove Iron icon entirely, retain Iron 3 / 2 exact text, no material icon needed. Everything else unchanged: exact right detail wording, dark lunar world, machine, clear center, green ready CRAFT. Output 2340x1080 aspect. This is short-screen layout: fewer rows are deliberate.
```

### C-phone-v3

Selected as: C-phone.png

```text
Final phone accessibility correction. Maintain ONE left card and same exact scene, 2340x1080 composition. One-row scrolling catalog viewport for the narrowest 380px-tall phone. REMOVE Energy Rifle visible row; it remains below fold. Enlarge selected Space Knife row to DOUBLE its current height, about 18% of entire image height (very large touch target), pale white background and green dot. Scroll rail at right communicates rest of catalog. FABRICATOR and WEAPONS titles modest, not oversized. Move card left edge to7% of total screen width.
Details below keep exact text "Space Knife", "Weapon", "Reliable close-range protection.", "Expedition stock: 2 left", "REQUIRED MATERIALS", "Iron 3 / 2". Tighten gaps but preserve large readable text.
DOUBLE the HEIGHT of Back and CRAFT buttons to about 15% of full screen height. Buttons very tall, dark "< Back", green "CRAFT", side by side at bottom within card. Use freed second-row space. Retain 5% image-height bottom margin. No extra rows or extra labels. Clear center world plate and knife. All text exact, minimal.
```

### A-phone-v4

Selected as: A-phone.png

```text
Correct ONE missing text label only in this mockup. In the right card below REQUIRED MATERIALS, currently only green 3 / 2 remains. Add the exact word "Iron" in green to its LEFT on the same baseline, so the material row reads "Iron 3 / 2". Do not change any other pixel or word intentionally. No icon. Keep enlarged two-row list, large Back/Craft, same safe margins and scene. Output same 2340:1080 landscape composition.
```

### B-phone-v3

Selected as: Earlier attempt, retained for provenance

```text
Phone accessibility edit: make the Back and CRAFT buttons EXACTLY TWICE AS TALL as in this attached image, and make all three bottom catalog tiles 1.5 TIMES AS TALL. Keep same button widths. Grow buttons upward, removing decorative knife thumbnail beside Space Knife to free room and tighten the gaps above. Grow dock upward enough to accommodate taller tiles; keep bottom padding. Move entire bottom dock inward so left edge aligns with upper-left card's left edge, and equal margin right. Preserve center white space knife and round cyan plate visible above dock.
Keep all exact text unchanged: FABRICATOR; Space Knife; Weapon; Reliable close-range protection.; Expedition stock: 2 left; REQUIRED MATERIALS; Iron 3 / 2; < Back; CRAFT; WEAPONS; Space Knife; Energy Rifle; Rifle Battery; 0 LEFT; MINING. No extra text or clipped words. Remove Iron icon, retain Iron text and numbers. Maintain green ready dot on Space Knife only, NO mark on Energy Rifle. Do not shrink fonts. This is 380-logical-pixel-height landscape phone layout; oversize touch targets are required. Output 2340x1080 composition.
```

### B-states-v2

Selected as: B-states.png

```text
Correct the attached B state strip. Preserve all text exactly and all positions. Replace Rifle Battery's bullet-shaped icon with a flat white squat rectangular battery silhouette with a small terminal on top. In bottom REQUIRED MATERIALS band, REMOVE all three ingot/metal icons, leaving the exact green text "Iron 3 / 2", red text "Iron 1 / 2", and white "???". Undiscovered material must reveal no icon. Do not alter any other labels. All eight buttons remain: CRAFT green, CRAFT gray, SHIELD LV 3, OUT OF STOCK, NEEDS T1, RESERVED, TAKE ITEM FIRST, CRAFTING… .
```

### B-phone-v4

Selected as: B-phone.png

```text
Make ONLY a horizontal safe-inset correction to this phone mockup. Keep every word, exact vertical position, all button heights, all row heights, all scene content unchanged. The bottom dock extends too far left and right. Horizontally compress ONLY the bottom dock and its contents toward the center so that its outer left edge aligns EXACTLY with the upper detail card's left edge (about 6.2% of image width), and its outer right edge is equally inset 6.2% from the right edge. No resizing vertically. That means about 145px left and right safety in a 2340px output. Keep the three bottom tiles distinct, labels unchanged: WEAPONS, Space Knife, Energy Rifle, Rifle Battery, 0 LEFT, MINING. No omitted words. Preserve large touch target heights and unobstructed plate. Keep all other pixels and text intentionally the same.
```

