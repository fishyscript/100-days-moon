# Lobby Daily Rewards

## Purpose

A 7-day reward track on the artist's `StarterGui.DailyRewardsSC` screen, claimed once per
UTC day in the lobby. Day 7 grants the **Pioneer**, a class that can't be bought, in the
first week. Spec: [lobby-daily-rewards](../specs/lobby-daily-rewards.md), approved in chat
on 2026-11-08 ("Approve as drafted").

## Rewards

| Day | First week | Repeat weeks |
|-----|------------|--------------|
| 1 | 50 Coins | same |
| 2 | 1 Lucky Reroll | same |
| 3 | 75 Coins | same |
| 4 | 1 Lucky Reroll | same |
| 5 | 100 Coins | same |
| 6 | 2 Lucky Rerolls | same |
| 7 | Pioneer class + 200 Coins | 3 Lucky Rerolls + 200 Coins |

Cut on 2026-11-22 by the economy rebalance ([economy-rebalance](../specs/economy-rebalance.md)): the track was 100 / 200 / 300 / 500 coins
and 1 / 2 / 3 / 5 Lucky Rerolls. A week now pays 425 coins and 4 Lucky Rerolls (7 in repeat
weeks). The Lucky icons follow the new counts (Day 4 `LuckyToken`, Day 6 `LuckyPair`, repeat
Day 7 `LuckyTrio`; `LuckyBundle` is unused).

- **Missed days:** they pause the track; nothing resets.
- **After Day 7:** the next claim starts a new week at Day 1.
- **Restricted regions:** Lucky Rerolls pay their coin value (75 each, through
  `ShopRules.ConvertGrant`), and the cards show the coins.
- **An already-owned Pioneer:** Day 7 pays the repeat-week reward.

## Code

- [DailyRewardRules](../../src/shared/Modules/DailyRewardRules.luau): pure rules, shared
  with the client.
  - **Saving and claims:** `Normalize`, `Claim` and `SavedHasClaim`.
  - **Track contents:** `GetSlots`, which handles the Day 7 class/repeat swap, and
    `ResolveSlot`, which handles restricted conversion and names.
  - **Cards:** `GetCards`. The states are Claimed, Ready, Next and Later. A just-finished
    week stays on screen, all claimed, until the next UTC day.
  - **A claim** is one non-yielding change: first the class (`ClassRules.TryGrant`, the
    only part that can refuse), then coins and Lucky Rerolls
    (`ShopRules.AddEarnedGrant`, under the shop's ceilings), then the track.
- [DailyRewardSystem](../../src/lobby/server/Systems/DailyRewardSystem.luau) (lobby server,
  priority 17):
  - **Sync and claims:** answers Sync and Claim requests.
  - **Publishing:** republishes on profile changes, on the region check settling, and at
    midnight UTC.
  - **Claim flow:** waits up to 5 s for the region check (`ShopPolicy.AwaitRestricted`;
    unknown counts as restricted). It mutates through
    `PlayerDataService.UpdateDailyRewards`, then publishes the profile snapshot (HUD
    coins, the class menu, the shop's Lucky count). It answers Claimed only once the
    `DailyClaim:<day>` save is confirmed. A claim in flight blocks a second.
- **Client:**
  - [DailyRewardsController](../../src/lobby/client/Controllers/DailyRewardsController.luau)
    (priority 89):
    - **Opening:** opens from the LobbyHUD Daily button (`SetHandler("Daily", ...)`). It
      also opens on its own once per session when a claim waits, after the screen binds,
      and only while no class menu, party picker, shop or Quests panel is up.
    - **One panel at a time:** opening closes the Quests panel and the shop, and either of
      them opening closes this screen.
    - **Header:** the countdown to the next UTC day, or "Ready to claim!". After a claim
      it shows the payout ("+200 Coins") or "Pioneer unlocked!".
    - **The "!":** sets the Daily button's alert through
      [DailyLink](../../src/lobby/client/Modules/DailyLink.luau).
  - [DailyRewardsView](../../src/lobby/client/UI/DailyRewardsView.luau): fills each card's
    `ItemIcon` and `RewardNameT`. The artist's placeholder icon stays until
    `DailyRewardConfig.ICONS` has uploaded ids. Motion:
    - claimed cards get a check badge (`DailyClaimedI`) and a dim;
    - today's `RewardH` breathes;
    - the spirals on today's card and Day 7 turn, as looping tweens with no per-frame
      code;
    - the panel pops open, and the claim button dips on press.
    - Reduced motion keeps all of it still.
- [DailyRewardNetwork](../../src/shared/Modules/DailyRewardNetwork.luau): ByteNet namespace
  `HundredDaysMoonDailyRewards`, required early in the lobby client loader.

## Remotes and data

- **`DailyRequest`** (client → lobby): `{ action, requestId }`, with Sync = 1 and Claim = 2.
  The Sync cooldown is 0.2 s and the Claim cooldown 0.5 s. Nothing else is read from the
  client.
- **`DailySnapshot`** (lobby → owner):
  `{ nextDay, claimedToday, nextResetAt, weeks, restricted, classOwned }`.
- **`DailyResult`:** `{ requestId, result, day, coins, lucky, classId }`.
- **Profile:** `DailyRewards = { NextDay, LastClaimDay, Weeks }`
  ([ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau)), normalised on
  load. The Pioneer is saved in `Classes.Owned` like any class.

## Config

[DailyRewardConfig](../../src/shared/Config/DailyRewardConfig.luau) holds:
- `DAYS`: the track, with icon keys;
- `ICONS`: icon key → `rbxassetid`;
- the cooldowns;
- `COPY`;
- `UI`: GUI paths, the claimed badge, the auto-open timing, and what blocks the auto-open;
- `MOTION`;
- `STUDIO_NEXT_DAY_ATTRIBUTE`.

## Testing in Studio

During a lobby Play, change the player attribute `StudioDailyNextDay` from the server
context. Each change moves that player's "today" on by one day, Studio only, so a whole
week can be claimed in one Play.

## Verification (2026-11-08, lobby Studio Play)

- The screen opened on its own with Day 1 ready, showing "Ready to claim!" and every
  card's reward name.
- **Clicking claim on Day 1:**
  - paid 100 coins, and the HUD went from 0 to 100;
  - showed Day 1's check badge and dim;
  - turned the button to "CLAIMED: COME BACK TOMORROW";
  - showed "+100 Coins", then the countdown.
- **Days 2–7:** with `StudioDailyNextDay`, each was claimed by click. The coins totalled
  1,100. Day 7 showed "Pioneer unlocked!", and every card stayed checked.
- **Class menu:** it listed the Pioneer as "DAY 7", with no coin, a green "Day 7" badge,
  "Owned", and two benefit rows. EQUIP set the server's `EquippedClassId` to "Pioneer".
- **Scroll-list bug:** before the canvas fit in `ClassMenuView`, the seventh row couldn't
  be scrolled into view.
- No new console errors.
- **Offline:** all 69 runners passed (`DailyRewardRulesTests` has 96 checks). The survival
  fixture checks the Pioneer's oxygen drain is 85% of the default.

## Icons (2026-11-08)

- **Where they're from:** ten icons drawn in Figma (lobby UI file, section "Daily Rewards
  (draft)", node `203:4193`), approved in chat ("Approve icons"), and uploaded through
  Studio's `upload_image` from a local file server.
- **Where they're used:** the ids are in `DailyRewardConfig.ICONS`. The Pioneer emblem is
  also the Pioneer's class icon in `ClassConfig`.
- **Sources:** `assets/ui/icons/daily/` (PNG for upload, SVG source). The coin icons'
  SVGs embed the lobby coin as an image.
- **Checked in lobby Studio Play after a Studio restart:**
  - every card showed its icon;
  - the screen opened on its own;
  - a claim was refused while `ClassMutationPending` was set ("Couldn't claim. Try
    again.", no coins, no check);
  - after clearing it, the claim paid 100 coins with the uploaded check badge;
  - no new console errors.

## Known issues

- **(verify)** The Pioneer bound in a real run, and its 15% slower oxygen drain in play.
  Studio can't teleport between places.
- **(verify)** Phone and tablet sizes with touch.
- `lobby.project.json` sets `DailyRewardsSC` to start disabled with `ResetOnSpawn` off.
  Rojo applies that on its next restart. Until then the controller disables the screen on
  bind and rebinds after a respawn.

## Claimed text and badge (QA hotfix 9, 2026-11-23)

- **Bug** ([hotfix-prompts](../decisions/hotfix-prompts.md) item 9, 3 testers): the button said
  "CLAIMED: COME BACK TOMORROW" while the header showed a 55-minute timer, and the claimed check
  glitched.
- **Cause:** the reset is fixed UTC midnight (`DailyRewardRules.GetNextResetAt`), so the timer was
  right and the copy wrong. The server's snapshot marks today claimed before the claim result, so
  the badge showed during "SAVING..." and `PopClaimed` then shrank and re-popped it.
- **Fix:** the button reads "CLAIMED: NEXT IN 55m" / "23h 12m" (`COPY.CLAIMED_NEXT_FORMAT`,
  `DailyRewardRules.FormatShortWait`, set by the controller's timer through
  `DailyRewardsView.SetClaimedWait`; plain "CLAIMED" until the timer runs). While the claim is
  Busy, `Render` keeps a not-yet-shown badge hidden, so it appears once, through `PopClaimed`.
- **Checks:** `DailyRewardRulesTests` (105), luau-lsp clean; quick review (stale wait and an
  infinite wait, both fixed). **Not verified:** in a Studio Play claim (lobby).
