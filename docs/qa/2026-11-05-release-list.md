# Release list, November 5, 2026

The human's list of every change and fix needed before release, sent as a
screenshot in chat on 2026-11-05. It is worked through one item at a time,
in order, starting with the clock. Each item's status and its commit or spec
are filled in as it lands.

The three green items were highlighted in the human's list. Wording is
condensed from the list.

## Changes

| # | Item | Status |
|---|---|---|
| 1 | Clock: a countdown on the top left, clear of the Roblox top bar, showing the time left until the next day | Done 2026-11-05 ([spec](../specs/day-clock.md)); phone and tablet (verify) |
| 2 | Buff the Energy Rifle | Done 2026-11-05: 25 damage, 5 charge per shot ([note](../systems/RangedWeaponSystem.md)) |
| 3 | Fix the sounds added in the polish pass | |
| 4 | Add a "no perks" label to the default class | Done 2026-11-05: plain "No perks" line ([note](../systems/LobbyClassShopSystem.md)) |
| 5 | Allow fueling mid-raid, and buff fuels | Done 2026-11-05: no nearby-alien block, fuel credits 1.5x ([note](../systems/ShieldGenerator.md)) |
| 6 | Hold to attack, like hold to mine | Done 2026-11-05: the knife repeats while held, and the rifle now also does on touch ([note](../systems/MeleeSystem.md)); touch (verify) |
| 7 | Warn the player when oxygen drops to 30% | Done 2026-11-05: "Oxygen Low" notice at 30% ([note](../systems/Oxygen.md)) |
| 8 | Reduce the time between waves | Done 2026-11-05: wave break 6 s to 2 s, group stagger 0.75 s to 0.5 s; raid frequency unchanged ([note](../systems/RaidDirector.md)) |
| 9 | Let players drop food, not only eat it | Done 2026-11-05: touch shows Drop Item while carrying food (and batteries, upgrades, weapons) ([note](../systems/WorldItemSystem.md)); phone (verify) |
| 10 | Health bars on ores | Done 2026-11-05: the alien bar over the aimed ore and any ore hit in the last 3 s, labelled with the ore name ([spec](../specs/enemy-health-bars.md#ore-bars-2026-11-05)); phone (verify) |
| 11 | Fix the mob health bars | Done 2026-11-05: doubled in size (too small on fast aliens) ([spec](../specs/enemy-health-bars.md)) |
| 12 | An "infinite" mode past day 100: the last two starting areas become infinite, and the normal mode stays as it is (or gets a history) | Done 2026-11-05: zones 5 and 6 run past day 100 with harder raids and resupply; a wipe past 100 counts as a win ([spec](../specs/infinite-mode.md)); published teleport and phone (verify) |
| 13 | Leaderboards | |
| 14 | Lobby UI: invite, quests, shop, daily rewards, coins "+" (opens the shop's coins section), settings buttons | |
| 15 | Continue the tutorial past bracelet crafting | |
| 16 | Fix the mobile UI | |
| 17 | (green) Move the loading screen from in-game to the teleport | |
| 18 | (green) Close the crafting menu after a successful craft | |
| 19 | (green) Monetization? | |

## Added during the day

| # | Item | Status |
|---|---|---|
| A1 | Raid-area marker and spectator controls in the tutorial-arrow style (they still used the old boxed UI) | Done 2026-11-05 ([spec](../specs/raid-and-spectator-arrows.md)); phone, tablet, two clients (verify) |

## Bugs

| # | Item | Status |
|---|---|---|
| B1 | Lobby back and forward buttons: spamming them breaks the menu | |
| B2 | Remove Roblox's default health bar if it is still showing | |
