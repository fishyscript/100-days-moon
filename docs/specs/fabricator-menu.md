# Fabricator menu

Status: **approved as written** (2026-10-19), including every recommended
answer under Open questions; not built yet. Requested by the human
after a playtest: replace the fabricator hologram menu with a simple screen in
the lobby class shop's style, with the camera staying on the fabricator.

Build waits for two other jobs:

- **The fabricator model remake** (Blender). The camera framing and the preview
  spot depend on the new model, its build plate and its camera marker.
- **The resource processor and carbon removal.** No recipe in
  `GameConfig.CRAFTING.RECIPES` uses carbon today. Carbon shows up only as the
  `CarbonCore` ore item ([GameConfig.luau](../../src/shared/Config/GameConfig.luau)).
  Still, check the recipe list again once that job lands.

## Today

- **Camera.** Opening tweens the camera to the `CraftingUIMarker` marker, which
  faces the `ResourceMatrixHologramUI` SurfaceGui rather than the fabricator. A
  successful craft tweens it to `FabricatorMarker` (the "Output" stage) so the
  player can drag the item out. When the drag ends it swings back to the
  hologram. See `openPresentation`, `focusPresentationMarker`,
  `FocusFabricator` and `ReturnToCraftingUI` in
  [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau).
- **Menu.** The menu is a world-space SurfaceGui with:
  - a header material strip
  - a category rail: ALL plus shield levels 1–3 (levels 4 and 5 have no tab,
    though recipes need them)
  - a recipe card grid
  - a detail panel with a ViewportFrame preview and a 20-segment capacity footer

  It opens with a glitch sequence. See `resolveUI` and `renderDetail` in
  [CraftingUIController.luau](../../src/client/Controllers/CraftingUIController.luau).
- **Rules the client already mirrors.** These stay unchanged:
  - shield-level lock
  - bracelet onboarding visibility: before the bracelet, only Lunar Bracelet T1
    shows
  - stock
  - affordability
  - upgrade prerequisite
  - coal reserved for the opening

  `CraftingRequest { recipeId }` goes to the server, which re-validates all of
  them ([CraftingSystem](../systems/CraftingSystem.md),
  [CraftingFlowSystem](../systems/CraftingFlowSystem.md)).

## Goal

You walk up, press the prompt, and the camera glides in to face the fabricator.
The selected item sits on the build plate, slowly turning, and the camera frames
it. The recipe list is on the left, details and materials on the right, and
Back and Craft are at the bottom. When you craft, the camera doesn't move: the
preview becomes the real item, you take it, and the menu returns. The screen
stays simple, not busy.

## Layout

The fabricator gets its own copy of the lobby's `ClassUI` ScreenGui, named
`FabricatorUI`. Most class-shop parts carry over:

| Class shop node | Fabricator use |
|---|---|
| `TopInfoH` | Selected item name, with its type below (`SPACE KNIFE` / `WEAPON`). |
| `ClassesF` → `ItemsHolder.ScrollingFrame`, `ClassTemp` rows | The item list, grouped under category headers. Each row shows the item name and one small state mark: ready (green dot), short (no mark), locked (lock and `LV 3`), out of stock (`0 LEFT`). |
| `PerksF` → `Top.T2` | The item description, plus one line: `Expedition stock: 2 left`. |
| `PerksF` → `PlusH` / `MinH` rows | **Required materials**, one row per cost: `Iron  3 / 2` (have / need). A `PlusH` row means you have enough; a `MinH` row means you're short. An undiscovered material shows `???`, as today. |
| `BottomButtons.BackB` | **Back**: closes the menu, the same as Q / gamepad B today. |
| `BottomButtons.BuyB` | **Craft**; its states are listed below. |
| `CurrencyH`, `OddsF`, `RollButtons`, `OddsB`, stock countdown | Removed from the copy. |

The **center** is left empty: the 3D item on the build plate shows through
there.

### Categories

Recipes are grouped by what they're for. Each group has a header row in the
one scrolling list:

- **WEAPONS:** Space Knife, Energy Rifle, Rifle Battery
- **MINING:** Lunar Tech Pickaxe T2–T4
- **SUIT:** Lunar Bracelet T1–T3, Oxygen Capacity T1–T3

The groups are config data (`MENU.CATEGORIES`: an ordered list of
`{ id, title, recipeIds }`). At startup, the client checks that every recipe
appears in exactly one group. Within a group, the order is:

1. ready
2. short on materials
3. blocked for another reason
4. locked

Ties keep catalog order. Empty groups are hidden. The header text is a clone
of an existing class-shop label, so no new art is needed.

### Craft button states

| State | Look | Label | Pressing it |
|---|---|---|---|
| Ready | Green, the authored `BuyB` look | `CRAFT` | Sends the request. |
| Short on materials | Gray | `CRAFT` | Shake plus `NOT ENOUGH MATERIALS` (class-shop reject feedback). No request is sent. |
| Locked by shield level | Gray, lock mark | `SHIELD LV 3` | Shake plus `RECIPE LOCKED AT THIS SHIELD LEVEL`. |
| Out of stock / previous tier needed / coal reserved | Gray | `OUT OF STOCK` / `NEEDS T1` / `RESERVED` | Shake plus the existing message from `CRAFTING.NOTIFICATION`. |
| Request in flight | Gray, press-held | `CRAFTING…` | Ignored. |
| Item waiting on the plate | Gray | `TAKE ITEM FIRST` | Shake plus `PICK UP YOUR CRAFTED ITEM FIRST`. |

"Gray" means two changes: `ImageColor3` and text color tween to config gray
values. (verify) whether `BuyB`'s art is already green. If it's another color,
`CRAFT_READY_COLOR` tints it green instead.

The state comes from one pure function, `FabricatorMenuRules.GetCraftState`, in
`src/shared/Modules/`. It takes the recipe, the material counts, the shield
level, stock, the prerequisite and reservation flags, and the in-flight and
slot-occupied flags, and returns one state. The function is unit-tested.

## Camera and the 3D item

1. **Preview spot.** This is where the real output appears: the top of the
   build plate (`CRAFTING.BUILD_PLATE_NAME`), raised by
   `MENU.PREVIEW.HEIGHT_STUDS`. If the remake renames the plate or adds an
   output attachment, the config follows the new model.
2. **Preview item.** A client-only clone of the recipe's `previewAssetName`
   from `ReplicatedStorage.CraftingPreviewAssets` (the same source the
   viewport uses today):
   - Its parts are anchored, `CanCollide`, `CanQuery` and `CanTouch` are off,
     and it's parented to a local folder in Workspace.
   - It spins and hovers like the real output (`OUTPUT.SPIN_SPEED_DEGREES_PER_SECOND`,
     `OUTPUT.HOVER_*`). That motion runs inside the existing crafting camera
     render step, so nothing new is added per frame.
   - A locked item shows as a translucent cyan hologram (one `Highlight`, fill
     only), so it reads as "not yet".
   - The preview is destroyed when the selection changes, when a craft is
     accepted, when the menu closes, and on death, cinematic or power loss
     (everywhere `finalizePresentation` runs).
3. **Direction.** The fabricator's front: the flattened `LookVector` of
   `FabricatorMarker`, reversed, raised by `MENU.CAMERA.ELEVATION_DEGREES`
   (start at 10) and turned by `YAW_DEGREES` (start at 0). The marker is a
   camera pose that looks *at* the machine, so the camera sits on the marker's
   side. Using the LookVector unreversed put the camera behind the machine,
   and the visibility guard then pulled it into the body (the human's
   screenshot, and the marker measured in Studio, 2026-10-20). The remake re-places the marker.
   `CraftingUIMarker` is no longer used.
4. **Fit.** The camera stands back just far enough for the item's bounding box
   to fill the center region, between the two panels
   (`MENU.CAMERA.PREVIEW_MIN` / `PREVIEW_MAX`, as in the class shop). The
   distance is clamped to `MIN_DISTANCE_STUDS` / `MAX_DISTANCE_STUDS`, so a
   small battery doesn't pull the camera into the machine. The FOV stays
   `CRAFTING.CAMERA_FIELD_OF_VIEW`.
5. **Visibility guard.** This is the class shop's guard: a ray from the item
   toward the camera, ignoring the preview, the local character and parts with
   transparency ≥ 0.95. If something visible blocks it, the camera pulls in to
   just in front of that part.
6. **Moves:**
   - **Enter:** the existing 0.65 s `Quint` `Out` glide.
   - **New selection:** reframe in `REFRAME_SECONDS` (0.35 s), `Quart` `Out`.
     The camera stays on the same side; only the distance and height change a
     little.
   - **Exit:** the existing 0.35 s glide back to the saved camera.
   - **Parallax:** stays as it is.
7. **The player's own rig** stays at `DELETERIG` as today. If the new framing
   puts that rig in shot, it's hidden for this client only while the menu is
   open, as the class shop does (`LocalTransparencyModifier`). (verify) after
   the remake.

## Crafting while the menu is open

1. Pressing Craft in the Ready state sends `CraftingRequest`. The button shows
   `CRAFTING…` until `CraftingResult` arrives.
2. **Rejected:** the button returns to its state with the reject feedback, and
   the server's message shows as today.
3. **Accepted:**
   1. The preview is destroyed and the real output reveals in the same spot
      (`OUTPUT.REVEAL_SECONDS`).
   2. The left and right panels play their close motion, the existing
      `DragControls` hint appears, and the camera **does not move**. If the
      real item's bounds differ from the preview's, the camera reframes it.
   3. Taking the item works as today. When the drag ends or the output is
      collected (`HandleOutputFeedback`), the panels slide back, the selected
      recipe's preview respawns, and the list and counts refresh.
4. Back during the take step closes the menu. The item stays on the plate,
   exactly as an exit during the "Output" stage does today. On the next open,
   no preview spawns while the slot is occupied, and Craft reads
   `TAKE ITEM FIRST`.

So `FocusFabricator` and `ReturnToCraftingUI` stop moving the camera. They
switch only the stage, the panels and the output input.

## Motion

- The values come from the class-shop choreography
  ([class-shop-camera-and-motion.md](class-shop-camera-and-motion.md)) and live
  in `GameConfig.CRAFTING.MENU.MOTION`:
  - **Open:**
    1. `TopInfoH` drops in.
    2. The list slides in from the left and the details panel from the right.
    3. The rows stagger in.
    4. `BottomButtons` rise.
  - **Close:** everything at once in about 0.18 s.
  - **Hover / press / select:** the same scales and timings as the class shop.
  - **Material rows:** crossfade on selection.
- The open sound `hologramSFX` and the click `hologramClick` stay. The glitch
  open sequence and the capacity footer go.
- **Reduced HUD motion:** the camera cuts with a 0.12 s fade, and there are no
  slides or overshoot.
- The motion code is a small `FabricatorMenuReveal` on the game client. It
  follows the patterns of `ClassMenuReveal` but doesn't import it:
  `ClassMenuReveal` lives in the lobby client and binds class-shop node names.
  Moving it into `src/shared/UI` would put the class shop, already approved,
  at risk.

## Phone layout

- **Landscape only**, the same as the class shop on phones. `FabricatorUI`
  keeps `ClassUI`'s scale-based sizes and text constraints, so it scales the
  same way.
- **Left and right panels** each take about 30 % of the width. The center 40 %
  stays clear for the item. `PREVIEW_MIN` / `PREVIEW_MAX` match that center.
- **Short screens** (about 380 px tall, iPhone landscape):
  - The description clamps to 3 lines.
  - Material rows and the stock line always stay visible.
  - The item list scrolls.
- **Touch targets:** Back and Craft stay at the `BottomButtons` size, at least
  44 px tall. List rows are at least 44 px tall.
- **No hover states on touch.** Press feedback only.

The class shop's own phone and tablet screenshots are still pending, so this
screen inherits any phone issue that shop has. The acceptance checks below
cover it.

## Server/client split, remotes, data

- **Server:** no change. `CraftingRequest { recipeId }`, `CraftingResult` and
  `CraftingSessionRequest` (Exit) stay as they are, with their existing
  validation for:
  - session and operator
  - cooldown
  - power and readiness
  - output slot
  - recipe, onboarding, shield tier, stock, affordability and prerequisite

  The client's craft state is only a hint. The server decides.
- **Client:**
  - `CraftingUIController` is rewritten around a new `FabricatorMenuView`,
    which binds `FabricatorUI` the way `ClassMenuView` binds `ClassUI`. Its
    existing rule helpers move into `FabricatorMenuRules`.
  - `CraftingFlowController` gets the new camera framing and preview item, and
    stops swapping camera markers.
- **Studio:**
  - Copy `ClassUI` from the lobby place into the game place's `StarterGui` as
    `FabricatorUI`, then remove the class-only nodes. This is UI tree work, so
    it goes through the community `robloxstudio` MCP. Scripts stay in `src/`.
  - Retire `ResourceMatrixHologramUI`: disable it, then delete it once the new
    menu passes its checks.
- **Data saved:** none.

## Config keys

New table `GameConfig.CRAFTING.MENU`:

- `SCREEN_GUI_NAME`
- `CATEGORIES`
- `CAMERA`:
  - `ELEVATION_DEGREES`, `YAW_DEGREES`
  - `PREVIEW_MIN`, `PREVIEW_MAX`
  - `MIN_DISTANCE_STUDS`, `MAX_DISTANCE_STUDS`
  - `REFRAME_SECONDS` and its easing
- `PREVIEW`: `HEIGHT_STUDS`, `LOCKED_FILL_COLOR`, `LOCKED_FILL_TRANSPARENCY`
- `COLORS`: `CRAFT_READY`, `CRAFT_BLOCKED`, `CRAFT_BLOCKED_TEXT`
- `TEXT`: button labels, plus the row marks `LV %d` and `%d LEFT`
- `MOTION`

These keys go away with the hologram:

- `CAMERA_MARKER_NAME`, `RESOURCE_UI_NAME`, `RESOURCE_UI_ROOT_NAME`
- the hologram-only `CRAFTING.UI` keys (glitch keyframes, capacity, card grid)
- the old exit-button size and position keys, once `BackB` replaces that button

## Build steps

Each step is one change:

1. `FabricatorMenuRules`, with rules tests (Codex, small).
2. Studio: create `FabricatorUI` from `ClassUI` (Claude, with screenshots).
3. `FabricatorMenuView` and `FabricatorMenuReveal`, plus the
   `CraftingUIController` rewrite (Codex, large).
4. Camera framing, the preview item, and the stage switch that no longer moves
   the camera, in `CraftingFlowController` (Codex, large).
5. Retire the hologram. Update the [CraftingFlowSystem](../systems/CraftingFlowSystem.md)
   and [CraftingSystem](../systems/CraftingSystem.md) notes and the crafting
   lines in [DESIGN.md](../DESIGN.md#crafting): the "hologram" wording and the
   blue/gray cards. **Done 2026-10-20** in code and docs; deleting the Studio
   instances is left to the human
   ([FabricatorMenu](../systems/FabricatorMenu.md#hologram-retired-2026-10-20)).

## Acceptance checks (game playtest)

1. **Opening:**
   - The camera ends facing the fabricator, with the selected item in the
     center region between the panels.
   - Check phone landscape, tablet and desktop, with screenshots.
   - The rig and machine parts don't block the item.
2. **Changing selection:**
   - The item swaps and the camera reframes smoothly.
   - Battery, knife, rifle, pickaxe and bracelet all fit without clipping into
     the machine.
3. **List:**
   - Groups and order match the rules above.
   - Locked items show their lock and level, and their preview is the
     hologram.
   - Before the bracelet, only Lunar Bracelet T1 shows.
4. **Materials:** have/need counts match the shared pool and update live while
   the menu is open (a teammate refines ore).
5. **Craft button:**
   - Every state in the table appears with the right label.
   - Gray presses send no request; check the server log.
   - Spamming Craft sends at most one request per cooldown.
6. **Successful craft:**
   - The camera never swings away.
   - The panels leave, the real item reveals on the plate, and it can be taken
     with mouse and with touch.
   - The menu returns afterwards with updated counts.
7. **Back / Q / gamepad B, death, power loss and the final cinematic:**
   - Each restores the camera, cursor, HUD and character.
   - No preview model is left in Workspace.
8. **Reopening with an item still on the plate:** no preview spawns, and Craft
   reads `TAKE ITEM FIRST`.
9. **Reduced HUD motion:** fades only.
10. **Console:** no new errors or warnings.

## Open questions

Each one has a recommendation.

1. **Locked recipes: hidden or shown?** Recommend **shown as locked**: a lock
   mark and the needed level, sorted last in their group, with a hologram
   preview and a gray `SHIELD LV n` button. That gives players a goal, and it
   matches DESIGN ("reveals the complete configured catalog, including locked
   recipes"). The onboarding rule still hides everything except Lunar
   Bracelet T1 before the bracelet.
2. **Craft button while a craft is running?** Recommend:
   - `CRAFTING…` while the request is in flight.
   - Then the panels step aside for the take step, so there's no button to
     misread.
   - If you leave with the item on the plate, `TAKE ITEM FIRST` on return.
3. **Phone layout?** Recommend the same three-column landscape layout at
   30 / 40 / 30. On short screens, clamp the description but keep the materials
   and both buttons. There's no separate phone layout. If 40 % is too narrow
   for the item on a phone, the fallback is to drop the description to one
   line rather than restack the panels.
4. **(new) Groups or tabs?** Recommend **headers in one list**, which is fewer
   taps and less busy. Category tabs would mean 3 tabs plus at most 5 rows
   each.
5. **(new) The world hologram.** Should the fabricator keep a decorative screen
   once the menu moves to a ScreenGui? This spec deletes it. If the remade
   model has a display, that's art, not menu.
