# Class emblems

Shield emblems for the six shop classes, in the style of the Pioneer's Daily Rewards emblem
([economy-rebalance spec](../specs/economy-rebalance.md), Part 1). Approved by the human from the
contact sheet ("Yes, upload them", chat, 2026-11-22) and uploaded the same day.

## Look

- **Frame:** the Pioneer's 256 x 256 shield, dark outline (`#040435`) and stroke weights, copied
  from [daily-pioneer-emblem.svg](../../assets/ui/icons/daily/daily-pioneer-emblem.svg).
- **Rim = price tier:** common grey (Recruit), uncommon green (Salvager), rare blue (Medic,
  Scout), epic purple (Engineer, Security). Gold and the corner sparkles stay the Pioneer's, so
  the earned class still looks the rarest.
- **Field and symbol = class:** bold shapes with few details, so they read at 32 px.

| Class (ClassConfig id) | Price | Rim | Field | Symbol | Asset ID |
|---|---|---|---|---|---|
| Recruit (`Astronaut`) | Free | Grey | Slate blue | Astronaut helmet | **125146539580567** |
| Salvager (`Prospector`) | 100 | Green | Rock brown | Pickaxe over an ore chunk | **110352095379791** |
| Medic | 750 | Blue | Red | White cross with a heartbeat line | **90609576879300** |
| Scout | 750 | Blue | Teal | Binoculars over a moon horizon | **128333350312555** |
| Engineer | 900 | Purple | Navy | Wrench crossed with a glowing fuel cell | **124176648988111** |
| Security | 900 | Purple | Charcoal | Visored helmet with a gold star | **72055922254568** |
| Pioneer | Day 7 | Gold | Royal blue | Helmet, moon and flag (unchanged) | 110746642528346 |

All are Image assets, uploaded through Studio's `upload_image` from a temporary
`python -m http.server` on 127.0.0.1:8765 (since stopped), like the daily icons.

## Files

- Generator: [class_emblems.mjs](../../tools/ui/class_emblems.mjs). `node tools/ui/class_emblems.mjs`
  writes the SVGs; `--png` also renders the 256 px PNGs and the contact sheet with headless
  Chrome or Edge (no new dependency).
- SVGs: `assets/ui/icons/classes/<recruit|salvager|medic|scout|engineer|security>.svg`; PNGs in
  `png/`; the approved sheet is `contact-sheet.png` (full size, 48 px and 32 px, light and dark).
- To change one: edit its symbol or colours in the generator, rerun with `--png`, upload the
  PNG, and replace its id in `ClassConfig`.

## Where they show

`ClassConfig.DEFINITIONS[id].icon` (and the same id in each class's `foodKit` fallback).
- **Drawn today:** the class shop's list rows (`PlayerIcon`,
  [ClassMenuView](../../src/lobby/client/UI/ClassMenuView.luau)).
- **Not drawn:** the kit preview's `startingItem.icon` has no reader, and
  `PartyMenuPresentation.RenderMember` (party member cards) has no caller; its retained
  templates still hold the old flat white Recruit icon. The live party screens (`PartySizeSelection`,
  `LobbyPlayerList`) show no class icons.

## Checks (2026-11-22)

- Lobby Play: all seven icons loaded as ImageLabels (`IsLoaded`, preload Success) and were
  captured on screen at 64 px. Cloned class-shop rows showed each emblem in the round icon well
  beside the Pioneer.
- Class shop view, controller, profile and rules suites pass.
- **Not verified:** the real class menu opened from its NPC (prompts can't be triggered here), and
  a real phone.
