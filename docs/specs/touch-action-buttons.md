# Touch action buttons (artist style)

Status: **built** (2026-10-18). The look was approved by the human. The
code is by Codex, reviewed and playtested by Claude; see
[the QA report](../qa/touch-action-buttons-2026-10-18.md). This is
the first screen from the "Remaining UI" list in
[ui/figma-workflow.md](../ui/figma-workflow.md). Phones can't play without
these buttons, and today they're still in the old Mission Control style.

Sources:
- the human's go-ahead and review answers on 2026-10-18 (Claude Code session)
- [MobileActionButton.luau](../../src/client/UI/MobileActionButton.luau) (placement, states)
- [InteractionController.luau](../../src/client/Controllers/InteractionController.luau) (`getPrimaryInteractPresentation`, `updateMobileControls`)
- [SprintController.luau](../../src/client/Controllers/SprintController.luau)
- the design system: [ui/hud-design-system.md](../ui/hud-design-system.md)

Figma draft (section `Touch buttons (draft)` on `02 / Components and exports`):
<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=123-90>.
It has:
- the `Touch Button` component (Size × State, with `Label` and `Icon`
  properties) and the `Jump Button` component
- the action icons
- six game states, each at phone 844×390 and tablet 1024×768: mining,
  carrying, Drop Last with sprint on, rifle, blocked and hungry, and
  pressed

## Goal

Restyle the phone and tablet action buttons to match the artist's HUD.
What each button does, when it shows, where it sits, and every remote stay
the same. This is a presentation change only.

## What exists today

All buttons sit around Roblox's own jump button. `MobileActionButton.BindToJump`
places them from the jump button's absolute rect, so they follow Roblox's
touch layout on every device.

| Slot (placement) | Size | Button | Shows when | Label today |
|---|---|---|---|---|
| Primary (`Right`): above the jump button | 96 px | `GameHUD.MineButton`, the one contextual dispatcher | Touch, and there is an action | `MINE`, `STRIKE`, `SWING`, `FIRE 72%`, `NO CHARGE`, `PICK UP`, `GRABBING`, `RELEASING`, `DROP`, `INSERT`, `RECHARGE`, `EAT`, `EQUIP` / `USE`, or a blocked reason (`ALREADY CLAIMED`, `REQUIRES … TIER 1`, `CARRY TO GRINDER`) |
| Secondary (`Secondary`): left of primary | 64 px | `DragControls.StoreButton` | Touch-carrying a storable item with a bracelet equipped | `STORE`, or a blocked reason (`BRACELET FULL`, `CARRY TO GRINDER`) |
| Secondary (`Secondary`) | 64 px | `DragControls.DropLastButton` | Touch, not carrying, bracelet has items or the held tool is droppable | `DROP LAST` / `DROP ITEM` |
| Left of jump (`Above`) | 64 px | `GameHUD.SprintButton` | Touch, alive in a run, not crafting | Sprint icon; on while sprinting, off when hunger is 0 |
| Left of jump (`Above`) | 64 px | `DragControls.DropButton` | Carrying a crafted output during the crafting presentation (sprint is hidden then) | `DROP ITEM` |

More facts from the code:
- `EatButton`, `SwingButton` and `FireButton` exist but stay hidden. Eat,
  melee and ranged all go through the primary button
  (`InteractionController.SetPrimaryToolAction`).
- Store and Drop Last share a slot. They never show together, since one
  needs carrying and the other needs not carrying.
- Each button has four looks: ready (highlighted), not ready (disabled),
  pressed (scale 0.91), and idle. Their colors and scales live in
  `GameConfig.MOBILE_ACTION_BUTTONS`. Sizes and gap are in
  `GameConfig.HUD.CONTROLS` (`PRIMARY_DIAMETER` 96, `SECONDARY_DIAMETER`
  64, `ACTION_GAP` 18).
- **Phone 844×390 positions**, from Roblox's small-screen jump button
  (70 px at `(1, -95, 1, -90)` → x 749, y 300). (verify) on a device:
  - jump: (749, 300)
  - primary: (723, 186)
  - secondary: (641, 202)
  - left of jump: (667, 303)
- **Tablet 1024×768 positions**, from the 120 px jump button at
  `(1, -170, 1, -210)` → x 854, y 558. (verify) on a device:
  - primary: (878, 444)
  - secondary: (796, 460)
  - left of jump: (772, 586)

## The new look

It's built only from the artist's pieces in the design system, without
new styles:
- **Frame:** the vital box brush frame (`122825935981980`), white, the
  same frame as the health and hunger boxes.
- **Fill:** inside the frame, like the vitals' `Fill`.
- **Icon:** a flat white silhouette in the center, the same style as the
  hotbar item icons.
- **Label:** under the icon, inside the frame, in Inter Black, Title Case
  ("Mine", "Pick Up", "Drop Last"). It uses the existing `TitleCase`
  module, which the notifications already use.

The four states map to the artist's color meanings:

| State | Look |
|---|---|
| Ready | Black fill at transparency 0.55 (a pill backing), white icon and label |
| Not ready | No fill, icon and label at 50% opacity |
| Blocked | Like Not ready, but the label is the short word "Blocked" and the full reason ("Already Claimed", "Bracelet Full") shows as a notification pill (`HUDNotificationSources`), once per change of reason |
| Pressed | Scale 0.91 and a white fill at transparency 0.3. The icon turns dark (black at 0.6), like a filled vital |
| On (Sprint only) | Green `accent-good` fill at transparency 0.35 while sprinting |

Labels sit inside the button, under the icon (human, 2026-10-18).

The motion keeps today's timings (`COLOR_TWEEN_SECONDS` 0.13,
`SCALE_TWEEN_SECONDS` 0.16, Back Out). They move to `HUDConfig.MOTION`
with the other HUD motion.

### Icons (new art)

Reused:
- Mine and Strike: `Pickaxe`
- Swing: `SpaceKnife`
- Fire: `EnergyRifle`
- Store: `LunarBraceletT1` (all from `HUDConfig.HOTBAR.ITEM_ICONS`)
- Eat: the artist's apple (`108384149559811`)

New icons are drawn by [tools/ui/item_icons.py](../../tools/ui/item_icons.py)
in the same style, written to `assets/ui/icons/actions/` (2026-10-18):
- `PickUp`: a hand (Pick Up, Grab)
- `Drop`: a down arrow onto the ground (Drop, Drop Item, Drop Last)
- `Insert`: an arrow into a slot
- `Recharge`: a battery with a bolt
- `Equip`: an up arrow (Equip, Use)
- `Sprint`: a sneaker with speed lines

They aren't uploaded to Roblox yet. That happens in build step 3, and
the ids go in `HUDConfig.TOUCH_BUTTONS`.

### Our own Jump button (human, 2026-10-18)

On touch, the game shows its own Jump button in the HUD style: a round
white dashed ring with a "Jump" label, sized and placed exactly where
Roblox's jump button is (70 px on phones, 120 px on tablets). Roblox's
default jump button is hidden on mobile, but it isn't removed:

- **Why it stays in the tree:** every touch button is placed from the
  default jump button's rect (`MobileActionButton.placeButton`). They also
  show only while it's visible (`syncVisibility`). That's how they hide
  when jumping is unavailable (seated, dead, jump power 0) or when crafting
  hides `TouchGui`.
- **How it's hidden:** set the default button's `ImageTransparency` to 1
  and `Interactable` to false, and re-apply when `TouchGui` or the button
  is recreated. `Visible` keeps belonging to Roblox. Our Jump button copies
  that visibility, so it disappears when Roblox would hide jump.
- **Jumping:** pressing our button sets `Humanoid.Jump = true`. Holding it
  repeats the jump like Roblox's button does. It re-asserts `Jump` each
  Heartbeat while held, with a comment saying why (AGENTS.md rule 7).
  Jump height still comes from the server's low-gravity rules
  (`PlayerMovementRules`). The jump isn't a gameplay remote, so no server
  change is needed.
- **Scope:** the Game place only. The lobby keeps Roblox's jump button
  (`LobbySprintController` anchors to it).
- **Looks:** Idle is the dashed ring with the label. Pressed fills it white
  at transparency 0.3 with a dark label, like the other buttons.

## Server / client split

Client only. No new remotes, packets, validation, saved data or server
changes. Every button keeps its current handler and server checks
(`WorldItemRequest`, `SackRequest`, `LoadoutRequest`, `SprintRequest`,
melee and ranged packets).

## How it gets built (after approval)

1. **Studio template:** build a hidden template `HUD.TouchButtonTemplate`
   from the approved Figma frame, with `Back`, `Fill`, `Icon` and `T`. The
   artist's layer names stay.
2. **Restyle:** `MobileActionButton.Style` clones the template's children
   into each existing button and drops the old stroke and colors.
   `SetState` drives Fill, Icon and T from the state.
   `LunarControls.Action` and `ActionState` are replaced by an icon lookup
   from label to icon. Placement code stays as it is.
3. **Config:** add `HUDConfig.TOUCH_BUTTONS` with:
   - icon asset ids per action
   - label overrides (blocked reasons are already Title Case-able)
   - state transparencies and colors

   Remove the colors in `GameConfig.MOBILE_ACTION_BUTTONS` that are no
   longer used.
4. **Tests:** extend `tools/hud/` with a harness for the state-to-look
   mapping and the label-to-icon lookup. The crafting touch tests in
   `tools/bug-reports/run-crafting-action-tests.mjs` must still pass.

## Acceptance checks

- **Phone (844×390, touch):** each state in the Figma draft looks the
  same in Studio Play, with no overlap with the hotbar or vitals:
  - mining
  - carrying a storable item
  - bracelet with items
  - rifle with charge
  - blocked pickup
  - sprint on and off
  - crafted-output drop
- **Tablet (1024×768, touch):** same states. Buttons follow Roblox's
  bigger jump button.
- **Behavior:** every tap still does exactly what it does today. Mining
  hold, Store, Drop Last, Fire and Sprint toggle were checked on a touch
  device or the Studio emulator.
- **Jump:** our Jump button sits exactly over the hidden default one.
  - Tap jumps; holding keeps jumping.
  - It hides when sitting, when dead, and during crafting.
  - The default button never shows and never takes touches.
  - Jumping outside the shield still uses the low-gravity limits.
- **Blocked:** the button says "Blocked", and the reason shows once
  as a notification pill.
- **Desktop:** no touch buttons show.
- **Console:** no new warnings or errors.

## Decisions (human, 2026-10-18)

- Labels go inside the button.
- Sprint is green while it's on.
- Blocked actions say "Blocked" on the button, and the reason goes to a
  notification pill.
- Use our own Jump button and hide Roblox's default one on mobile.
- Drop the thumbstick ("Move") marker from the drafts.

## Open questions for the human

1. On tablets, Roblox's jump button is 120 px, but our buttons stay at 96
   and 64 px (`GameConfig.HUD.CONTROLS`), so the primary looks small next
   to Jump. Should tablets scale the buttons by the same ratio (1.7×) or
   keep them as drafted?
2. The hotbar and vitals text on phone is 8–12 px (see
   [figma-workflow.md](../ui/figma-workflow.md), "Finding: phone text is
   too small"). Fix that in this change or separately?
