# Figma UI workflow

How Claude makes the remaining game UI so it matches the artist's HUD.
Requested by the human on 2026-10-18, after the new HUD was wired up
([specs/new-game-hud.md](../specs/new-game-hud.md)). Style rules:
[hud-design-system.md](hud-design-system.md).

The artist still owns the look. Claude's screens are proposals in Figma.
The human or the artist approves them (or restyles them) before they're
built in Studio. This keeps to the AGENTS.md UI rule (agents don't
redesign the artist's screens) while letting new screens be drafted
quickly.

## Status (2026-10-18)

- [x] Design-system reference from the artist's HUD:
  [hud-design-system.md](hud-design-system.md).
- [x] Item icons in the HUD style, with a reproducible generator:
  [tools/ui/item_icons.py](../../tools/ui/item_icons.py),
  [assets/ui/icons](../../assets/ui/icons).
- [x] Figma connector authorized (human, 2026-10-18).
- [x] Questions answered (human, 2026-10-18; see "Decisions").
- [x] Design-system draft built (2026-10-18), waiting for the human's review:
  section `Design System (artist HUD)` on page `02 / Components and exports`
  (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=112-90>).
- [x] Remaining components (Settings Row, Slider Row, Crewmate Row, Guide
  Row) and the HUD reference at desktop, tablet and phone sizes, each
  with Settings-open and Guide-open copies. They're in section
  `HUD (reference)` (<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=117-90>).
  Waiting for the human's review.

## The Figma file

Use the project's existing file,
<https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU>. The Figma account is
on the Starter plan, which blocks new pages (the file already has 16). So
the artist-style work lives in **sections** on `02 / Components and exports`,
not new pages, until the plan changes.

The September batch-2 pages (`06 / Game HUD - Batch 2`, page `45:104`)
are in the older Mission Control style: Roboto Condensed, radial dials
and cyan accents
([UI_BATCH2_FIGMA_HANDOFF](../UI_BATCH2_FIGMA_HANDOFF_2026-09-19.md)).
The artist's HUD has replaced that style. Keep those pages for history
only; their sizing rules are still useful (see touch buttons below).

| Section | Contents |
|---|---|
| `Design System (artist HUD)` | Color and text styles from [hud-design-system.md](hud-design-system.md), plus components: Pill (notification/hint), Slot, Panel (paper + header + close bar), Row, Toggle (on/off/states), Slider, Corner button, Meter (Back/Fill/Icon), Crewmate row, and the icon set |
| `HUD (reference)` | The artist's HUD rebuilt from the components, at all three frame sizes. It's the reference for spacing and scale |
| One per screen | One section per new screen, with every state the screen shows (e.g. empty / normal / warning) |
| `Items & Aliens Index (draft)` | The lobby Index button and index screen at all three sizes, plus `Index/*` components (2026-11-03, reviewed with three changes; <https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=164-1416>). Built in code by `IndexLayout`, like the fabricator menu, instead of in Studio. See the [index spec](../specs/items-aliens-index.md#figma-draft-2026-11-03) |
| `Fabricator menu v3 · HUD style (draft)` | The v3 fabricator menu (level tabs, card grid, details card, red Exit) at all three sizes, `FabV3/*` components, 17 colour item and ore icons, and the white-style Rescue prompt (2026-11-15, approved and built in code by `FabricatorMenuLayout` the same day; <https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/?node-id=213-4758>). See the [v3 spec](../specs/fabricator-menu-v3.md#figma-draft-2026-11-15) |

Carried forward from batch 2 for the touch buttons: 96 px primary
action, 64 px secondary actions, 12 px gaps, one contextual primary
action at a time, and room left for the movement and jump areas, on the
844×390 phone frame.

- **Frames:** each screen gets Desktop 1920×1080, Phone landscape 844×390
  and Tablet 1024×768 frames. Mobile is the main platform, so the phone
  frame is designed first and the others adapt.
- **Layer names:** these must equal the Studio instance names the Luau
  views bind to (suffixes `F`, `H`, `B`, `T`, `V`; see the design system).
  The Figma layer tree becomes the Studio tree.

## Per-screen pipeline

1. **Spec.** Write `docs/specs/<screen>.md` with what the screen shows,
   its states, the data and attributes it reads, inputs (touch first) and
   acceptance checks. This is the normal spec gate in AGENTS.md.
2. **Draft in Figma.** Claude builds the phone frame from the
   design-system components, then the tablet and desktop frames, and
   shares the link.
3. **Review.** Claude checks in with the human, who comments in Figma or
   chat. Claude revises until approved.
4. **Export art.** Only new art is exported (shapes the existing assets
   don't cover), as PNG at 2×. Reused art keeps its existing Roblox asset
   IDs.
5. **Upload.** Use Studio's `upload_image`, which accepts Figma MCP asset
   URLs as well as `http://localhost` files, and returns
   `rbxassetid://` IDs. Record new IDs in the screen's config table.
6. **Build in Studio.** Build the tree from the approved frame with the
   `robloxstudio` MCP. It's the allowed tool for UI trees; script source
   is never edited in Studio. Use scale sizes,
   `UIAspectRatioConstraint`, `UIListLayout` and hidden templates, as in
   the HUD. Save a history copy to `assets/ui/<Screen>.rbxm`.
7. **Wire it.** Add a Luau view in `src/client/UI/HUD/` following the
   existing views (bind/unbind on root changes, register pieces with
   `HUDController`). Put names, numbers and copy in `HUDConfig`, and
   motion in `HUDConfig.MOTION`. Add an offline harness in `tools/hud/`.
8. **Check and commit.** Take Studio Play screenshots at phone, tablet
   and desktop, check the console, update `docs/systems/`, then make one
   commit per screen.

## Remaining UI to make

From the HUD spec's "kept, to be replaced later" and "turned off" lists,
plus the follow-ups noted on 2026-10-18.

| Screen | Why | Today |
|---|---|---|
| Touch action buttons (mine/attack, eat, store, drop, drop last, sprint) | Phones can't play without them | Old style, `GameHUD.DragControls`, `GameHUD.SprintButton` |
| Crosshair / interaction indicator | Aiming and target feedback | Old style, `CrosshairOverlay` |
| End-of-run results and recap (Ready for Lobby, countdown, StarDust) | Required to leave a run | Old style, `GameHUD.ResultOverlay`, Foundation `RunRecap` |
| Spectate arrows | Switching which teammate you watch | Old style, `GameHUD.SpectateControls` |
| Item info card (C) | Teaches materials and upgrades | Old style, `ItemInfoOverlay` |
| Enemy health bar | Turned off; no replacement yet | `GameHUD.EnemyTargetPanel` (flag `ENEMY_TARGET`) |
| Damage feedback (flash + hit direction) | Turned off; no replacement yet | Flag `DAMAGE_FLASH` |
| Generator status on screen | Turned off on screen (the world screen stays) | — |
| Warning icon over low vitals | Requested 2026-10-18 | Pulse only |
| Day-change animation | Requested as a Figma experiment | Padlock roll in code |
| Gamepad button hints | Hints hide on gamepad for now | — |
| Sprint icon, grinder labels, pile cycling | Older QA items I35, I06 and [pile-targeting](../specs/pile-targeting.md) phase 2 | — |

Suggested order:
1. Touch buttons, because mobile is the main platform.
2. End-of-run results.
3. Crosshair.
4. Enemy health bar and damage feedback.
5. Spectate and the item info card.
6. The rest.

## Decisions (human, 2026-10-18)

- **No artist source file.** The design-system page is rebuilt from the
  Roblox art: the exact asset images listed in
  [hud-design-system.md](hud-design-system.md).
- **Font: Inter.** It's the family behind `rbxassetid://12187365364`, in
  Regular, SemiBold and Heavy. Use Inter Black for Roblox's Heavy weight.
- **Reviews go to the human.** Claude checks in with the human on each
  Figma draft before building it in Studio. There's no separate artist
  pass.

## What's in the design-system draft (2026-10-18)

- **Art:** all 27 art pieces from [hud-design-system.md](hud-design-system.md)
  are `Art/<name>` components. Each image is the Roblox thumbnail of the
  exact asset; the asset id is in each component's description.
- **Color:** variable collection `HUD / Artist`. The translucent tokens
  carry their Roblox transparency as alpha.
- **Type:** text styles `HUD / …` in Inter.
- **Components:**
  - Pill (Good / Problem)
  - Slot (Selected / Idle)
  - Corner Button (Guide / Settings)
  - Toggle (On / Off / Unselected)
  - Meter (Health / Hunger / Oxygen)
  - Panel
- **Tinting:** white art is tinted the way Roblox's `ImageColor3` does it,
  as the art's alpha mask under a variable-bound color.
- **Checked against Studio:**
  - Toggle text is white in every state.
  - The vital Fill is white at transparency 0.3, sized 0.81.
  - The vital Icon is black at transparency 0.6.

## How the HUD reference was made (2026-10-18)

The reference frames are measured, not eyeballed:
- In Studio, the artist's `StarterGui.HUD` children were cloned into a
  fixed-size frame in `CoreGui` at 1920×1080, 1024×768 and 844×390.
  `CoreGui` keeps them out of the place.
- Each element's absolute rectangle, art, tint, transparency and text
  was read back.
- The size a `TextScaled` label really renders at was found by binary
  search with `TextService:GetTextBoundsAsync`.
- Figma rebuilds that tree with the Studio names, the `Art/*`
  components, and color variables on the text.
- Figma's Inter runs slightly wider than Roblox's, so labels are shrunk
  to fit their boxes, the way `TextScaled` does.

**Finding: phone text is too small.** On the 844×390 phone frame, the
artist's scale-only layout puts these below a readable size:

| Text | Size on phone |
|---|---|
| Notification text | 8 px |
| Crewmate stats | 8 px |
| Settings / Guide panel text | 7–10 px |

The key hints and `[Q] Drop Item` don't count here: the game shows them
only for keyboard input (`HUDHints`), so the phone frames hide them. The
Settings and Guide panels are also only 158×180 on a phone. The
human chose to keep mobile the same for now
([specs/new-game-hud.md](../specs/new-game-hud.md), Q19). This is the
first thing to revisit when mobile layout work starts.
