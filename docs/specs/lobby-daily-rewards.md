# Lobby Daily Rewards

Status: **approved** (chat, 2026-11-08: "Approve as drafted"). Every decision below stands
as recommended: missed days pause the track, the Day 7 class is the Pioneer, and the
rewards are as tabled.

The user asked in chat on 2026-11-08:

> "implement the Daily Rewards frame. You'll have to both come up with ideas for the
> rewards and create icons for them. Create the spec. Ensure the player wants the day 7
> reward. Perhaps we could make it a special class"

## Goal

Make the artist's Daily Rewards screen work. A player claims one reward per day in the
lobby, walking a 7-day track whose last day is something they'll come back for: a class
that can't be bought.

[DESIGN.md](../DESIGN.md) puts this in the core loop: "Join game → spawn in lobby →
collect daily rewards, check quests" (L24).

## What exists today

- **The screen:** `StarterGui.DailyRewardsSC.DailyRewardsF` (lobby place, Studio, read
  2026-11-08). It's authored by the artist and not in Rojo.
  - `Holder.Top`:
    - `T` ("Daily Rewards");
    - `NextClaimT` ("Next Claim In: 24:10:50");
    - `CloseB`.
  - `Holder.Middle.Days`: `D1`–`D6` in a 3 × 2 grid. Each card has a coloured
    background `H2` (grey, blue, green, purple, pink, red), a `Stroke`, `DayT`, `Line`
    and one `RewardH` with:
    - `Spiral`;
    - `ItemIcon` (placeholder art);
    - `RewardNameT`.
  - `Holder.Middle.LastDay.D7`: a tall gold card with **two** `RewardH` slots.
  - `Holder.Bottom.ClaimB` ("CLAIM DAILY REWARD!"): `ReadyID` and `NotReadyID`
    `StringValue`s hold its two images.
  - The ScreenGui is `Enabled` with `ResetOnSpawn` on.
- **The Daily button:** `LobbyHUD.SideButtons.DailyBH` is wired for motion only.
  `LobbyHUDController.SetHandler("Daily", ...)` can attach the screen, as the quests did.
- **The day:** midnight UTC through
  [UtcDay](../../src/shared/Modules/UtcDay.luau). Its header already names Daily Rewards.
  The class stock, the Daily Deal and quests change at the same moment.
- **Grantables:**
  - coins: `Currencies.StarDust`;
  - Lucky Rerolls: `Shop.LuckyRerolls`.
  - In regions where paid random items are restricted (`ShopPolicy`), each Lucky Reroll
    becomes 75 coins (`ShopRules.ConvertGrant`).
  - Classes have no grant path yet (see [Class changes](#class-changes)).
- **Pattern to mirror:** the daily quests ([lobby-quests](lobby-quests.md)):
  - `QuestConfig`, `QuestRules`, `QuestNetwork`, `QuestSystem`, `QuestsController`;
  - claims saved with their own marker before the client is told "claimed".

## Decisions

| # | Question | Recommendation | Why |
|---|----------|----------------|-----|
| 1 | **Missing a day (decide)** | **Pause:** the track waits on the next unclaimed day; nothing resets. | Seven claims on any seven days earns the class, so younger and casual players aren't locked out by one missed day. The alternative, resetting to Day 1 after a missed day, drives daily logins harder but makes the class feel unfair. |
| 2 | **After Day 7 (decide)** | The track **repeats** from Day 1. In repeat weeks, Day 7's class slot becomes **5 Lucky Rerolls**. | The class is one-time. Every Day 7 still has the biggest reward on the track. |
| 3 | **The Day 7 class (decide)** | **"Pioneer"**: uses **15% less oxygen** and moves **5% faster**, with **no drawback**. It can't be bought or rolled. | See [The Pioneer](#the-pioneer). It's the only class that touches oxygen, the game's core pressure, and the only one without a weakness. |
| 4 | **Rewards for Days 1–6 (decide)** | Coins and Lucky Rerolls, alternating and rising (see [Rewards](#rewards)). | Both already exist, and nothing new needs tracking. Lucky Rerolls are the shop's paid currency, so free ones give a taste of the class shop's better odds. |
| 5 | **Open on join** | **Yes**, once per session, when a claim is ready and nothing else is on screen. Its ready/not-ready state is a "!" on the Daily button. | Players see the next reward without hunting for it, as DESIGN.md's loop expects. |
| 6 | **Restricted regions** | Lucky days show and pay their coin value (75 per reroll). | Same rule as the shop; nothing random is paid out there. |
| 7 | **Void Crystals** | Not in this version. | DESIGN.md L653 plans them for daily rewards, but they don't exist yet. A later Day 7 could add them. |

## Rewards

| Day | Reward | Name shown | Coin value (for scale) |
|-----|--------|------------|------------------------|
| 1 | 100 Coins | "100 Coins" | 100 |
| 2 | 1 Lucky Reroll | "1 Lucky Reroll" | 75 |
| 3 | 200 Coins | "200 Coins" | 200 |
| 4 | 2 Lucky Rerolls | "2 Lucky Rerolls" | 150 |
| 5 | 300 Coins | "300 Coins" | 300 |
| 6 | 3 Lucky Rerolls | "3 Lucky Rerolls" | 225 |
| 7, slot 1 | **Pioneer class**, first week only | "Pioneer Class" | Not for sale |
| 7, slot 1 | 5 Lucky Rerolls, repeat weeks | "5 Lucky Rerolls" | 375 |
| 7, slot 2 | 500 Coins | "500 Coins" | 500 |

**Weekly totals:**
- **First week:** 1,100 coins, 6 Lucky Rerolls and the Pioneer.
- **Repeat weeks:** 1,100 coins and 11 Lucky Rerolls.

**For scale:**
- Quests pay 240 coins a day, or 1,680 a week, so daily rewards add about two thirds on
  top.
- Shop classes cost 100–900 coins.
- A Lucky Reroll sells for 29 Robux, so six free ones are worth about 174 Robux.
- If that undercuts Lucky sales, Days 4 and 6 can become coins.

## The Pioneer

The reason to come back on Day 7.

- **Identity:** "The first boots on the Moon." An all-round explorer who breathes easy.
- **Perks:**
  - Oxygen drain ×0.85: a new modifier (see [Class changes](#class-changes));
  - Movement speed ×1.05: an existing modifier;
  - no negative modifier.
- **How it compares:**
  - Every shop class trades a buff for a drawback; Scout, for example, gets speed ×1.08
    but max health ×0.9.
  - The Pioneer's buffs are smaller, but it has no weakness, and it's the only way to
    stretch oxygen.
  - Oxygen decides how far a player can roam from the generator, so the perk is felt on
    every run without breaking the game's pressure.
- **Exclusive:** it's listed in the class menu so players see what they're working
  towards. It isn't in `SHOP_ORDER`, so it never appears in stock and can't be bought,
  rerolled or gifted.
- **In the class menu:**
  - The Pioneer row shows "DAY 7 REWARD" in place of a price.
  - Its button reads "LOCKED" until it's owned, then equips like any owned class.
  - It has no odds row.
  - Text only; the artist's layout is unchanged.
- **Starting kit:** one Ration Bar, like every class.
- **Name:** "Pioneer". Alternatives: "Veteran", "Commander" or "Moonwalker". The name is
  one config string.

## What players see

- **Opening:**
  - The Daily button opens the screen.
  - It also opens on joining the lobby, once per session, when a claim is ready. It
    waits while the loading screen, run recap, class menu, party picker or shop is up.
  - It closes with `CloseB` or gamepad B.
- **Cards:** each card shows its day's reward icon and name. Day 7 shows both of its
  slots. Card states:
  - **Claimed:** a check badge, with the card dimmed.
  - **Today, ready:** the card breathes (scale 1 → 1.04, 1.2 s Sine) and its `Spiral`
    turns slowly.
  - **Later:** shown as is.
  - **Day 7:** its spiral always turns. It gets a soft shine pulse while the Pioneer is
    still unowned.
- **Header timer:** `NextClaimT` reads "Next Claim In: 5h 12m 30s" until the next UTC
  midnight once today is claimed, and "Ready to claim!" while a claim waits.
- **Claim button:** `ClaimB` swaps between its `ReadyID` and `NotReadyID` images.
  - Ready: "CLAIM DAILY REWARD!"
  - Claimed: "CLAIMED: COME BACK TOMORROW"
  - The press scales to 0.95. On success:
    - the card's check badge pops in;
    - a reward toast shows, reusing the shop's grant text ("+200 Coins");
    - the HUD coin count counts up (already wired).
- **A Pioneer claim:** also shows "Pioneer unlocked! Equip it from the class menu."
- **Motion:** all tweens are `TweenService`, kept in config, and never block input.
  Reduced motion makes them still.
- **Sounds:** `ui_open`, `ui_close` and `ui_click` from SoundCues, with `notify_good` on a
  claim. A dedicated claim sound can come later through the sound-effects skill.

## Server and client split

### Lobby server

`src/lobby/server/Systems/DailyRewardSystem.luau`:

- **Sync:** answers a Sync with a snapshot, and republishes when the profile changes and
  at midnight UTC.
- **Claim:** profile ready, today not yet claimed, and the cooldown passed. Then, in one
  non-yielding mutation:
  1. grant the reward (coins, Lucky Rerolls or coins if restricted, the class);
  2. advance the track;
  3. stamp today.
- **Saving:** saves with the marker `DailyClaim:<day>` and answers `Claimed` only after
  the save is confirmed, like quest claims. If the save fails, today's stamp still
  blocks a second claim.
- **Studio:** a Studio-only player attribute `StudioDailyNextDay` moves "today" forward by
  one, so the whole week can be tested in one Play.

### Lobby client

- **`DailyRewardsController`:** binds `DailyRewardsSC` by name and draws the cards from
  config, the snapshot and restriction. Taking ownership, it also:
  - sets the ScreenGui's `Enabled` to false at start;
  - hooks `SetHandler("Daily", open)`;
  - sets the Daily "!" through a new `DailyLink`.
- **`DailyRewardsView`:** draws the cards and runs their motion.

### Game place

Applies the Pioneer's oxygen modifier: one `ClassRules.GetModifier` call in
[Oxygen](../../src/server/Systems/Oxygen.luau) around L187–195.

## Remotes

New ByteNet namespace `src/shared/Modules/DailyRewardNetwork.luau`, required early in the
lobby client loader:

| Packet | Direction | Payload | Validation |
|--------|-----------|---------|------------|
| `DailyRequest` | client → lobby | `{ action: uint8, requestId: uint32 }`; `Sync = 1`, `Claim = 2` | Nil player rejected; profile ready; `requestId` non-zero; Sync 0.2 s and Claim 0.5 s cooldowns. Nothing else from the client is read. |
| `DailySnapshot` | lobby → owner | `{ nextDay: uint8, claimedToday: bool, nextResetAt: float64, week: uint16, restricted: bool, pioneerOwned: bool }` | Built on the server. The client draws reward names and icons from config. |
| `DailyResult` | lobby → owner | `{ requestId: uint32, result: uint8, day: uint8 }` | `Claimed`, `AlreadyClaimed`, `NotReady`, `SaveFailed`, `RateLimited`. |

## Data saved

`DailyRewards` in the profile (added to `ProfileTemplate`, normalised by
`DailyRewardRules`):

| Field | Type | Meaning |
|-------|------|---------|
| `NextDay` | 1–7 | The day the next claim pays. |
| `LastClaimDay` | number | The UTC day of the last claim; −1 if none. |
| `Weeks` | number | Full weeks claimed. Week 0 pays the Pioneer on Day 7. |

The Pioneer is saved like any class, in `Classes.Owned`. If it's already owned for any
reason, Day 7 pays the repeat-week reward.

## Class changes

All in shared rules, used by both places:

- **`ClassConfig`:**
  - add the `pioneer` definition: text, icon, display bars, the starting Ration Bar, and
    modifiers `oxygenDrainMultiplier = 0.85` and `movementSpeedMultiplier = 1.05`;
  - add `exclusive = true` (or a `source = "DailyReward"` tag), and keep it out of
    `SHOP_ORDER` and `STOCK_ODDS`;
  - add `oxygenDrainMultiplier = 1` to `DEFAULT_MODIFIERS`.
- **`ClassRules`:**
  - add `TryGrant(classes, id)`, which marks the class owned and bumps `Revision`, at no
    cost;
  - make `GetEquippedClassId` (L258) and `TryEquip` (L194) accept any valid **owned**
    class, not only shop classes. Without this, an equipped Pioneer would quietly
    become a Recruit in runs.
- **`ClassShopSystem`:** the equip check at L434 accepts any valid owned class.
- **`ClassMenuView`:**
  - skip odds rows for classes without `STOCK_ODDS` (L498, L504 would otherwise error);
  - show "DAY 7 REWARD" and "LOCKED" for an unowned exclusive class.

## Config

New `src/shared/Config/DailyRewardConfig.luau`:

| Key | Meaning |
|-----|---------|
| `DAYS` | Days 1–7. Each slot has a kind (`Coins`, `Lucky`, `Class`), an amount or class id, a name, and an icon id. Day 7 also has its repeat-week slot. |
| `RESTRICTED_LUCKY_COINS` | Read from `ShopConfig`: 75 coins per Lucky Reroll. |
| `CLAIM_COOLDOWN_SECONDS`, `SYNC_COOLDOWN_SECONDS` | 0.5 and 0.2. |
| `UI` | GUI names and paths, the copy ("Next Claim In: %s", "Ready to claim!", "CLAIMED: COME BACK TOMORROW", the unlock toast), and the motion values (breathe scale and period, spiral turn speed, pop and press scales and durations). |
| `STUDIO_NEXT_DAY_ATTRIBUTE` | `"StudioDailyNextDay"`. |

`LobbyHUDConfig.ALERT_PATHS` gains `Daily = { "SideButtons", "DailyBH", "AlertF" }`, with
`DailyLink` as its source.

## Icons

The spec asks for new reward icons. They're drawn in the same flat, thick navy-outline
style as the shop icons.

**How they're made:**
1. Draw them in the lobby UI Figma file, in a new "Daily Rewards (draft)" section on the
   page used for the shop icons.
2. Export PNG at 256 px.
3. Upload through Studio's `upload_image`, as in
   [figma-workflow](../ui/figma-workflow.md).
4. Record the ids in `DailyRewardConfig`.
5. Keep the SVG and PNG sources in `assets/ui/icons/daily/`.

| # | Icon | Used for | Idea |
|---|------|----------|------|
| 1 | Coin handful | Day 1, and restricted Day 2 | Three coins tumbling |
| 2 | Coin stack | Day 3, and restricted Days 4 and 6 | A short stack and two loose coins |
| 3 | Coin tower | Day 5, and the restricted repeat Day 7 | Two tall stacks |
| 4 | Coin crate | Day 7, slot 2 | A lunar supply crate spilling coins |
| 5 | Lucky token | Day 2 | One clover token |
| 6 | Lucky pair | Day 4 | Two overlapping tokens |
| 7 | Lucky trio | Day 6 | Three fanned tokens |
| 8 | Lucky bundle | Day 7 slot 1, repeat weeks | A pouch of tokens |
| 9 | **Pioneer emblem** | Day 7 slot 1, and the class menu icon | A planted flag and helmet badge in gold, the most detailed icon |
| 10 | Claimed check | Claimed cards | A green check in a navy circle |

The drafts go to you for review before upload. You decide the look; the artist's frame
and art are unchanged.

## Tests

- **`DailyRewardRules`:**
  - normalising saved data, including garbage;
  - a claim when ready; already claimed today;
  - a missed day under pause (and under reset, if that's chosen);
  - Day 7 wrapping to Day 1 and adding a week;
  - the Pioneer in week 0 versus repeat weeks, and when already owned;
  - restricted conversion;
  - the snapshot shape.
- **`ClassRules`:**
  - `TryGrant`;
  - equipping an owned exclusive class, and refusing an unowned one;
  - `GetEquippedClassId` keeping the Pioneer;
  - shop odds and stock never including it.
- **Runners:** the existing rules runner and the class-shop profile runner, extended.

## Playtest acceptance

1. **Opening:** in lobby Studio Play, the screen opens on join with Day 1 ready. The
   Daily button's "!" shows.
2. **A claim:** pays 100 coins, the HUD counts up, the Day 1 check appears and the timer
   counts to midnight UTC.
3. **The week:** with `StudioDailyNextDay`, each next claim pays the table above. Day 7
   grants the Pioneer and 500 coins, and the following claim shows week 2 with 5 Lucky
   Rerolls on Day 7.
4. **Class menu:** the Pioneer shows "DAY 7 REWARD" and "LOCKED" before, and equips
   after.
5. **In a run:** queue a run with the Pioneer equipped. The game place binds the Pioneer,
   not Recruit, and oxygen drains about 15% slower.
6. **Restricted:** with restriction simulated, Lucky days show and pay coins.
7. **Touch:** tap claim and close on phone, tablet and desktop sizes, with screenshots.
8. **Console:** no errors in either place.

## Out of scope

- Void Crystals.
- Streak-saver purchases.
- Monthly calendars.
- A Pioneer outfit or cosmetics.
- A new claim sound (later, through the sound-effects skill).

## Build order

1. Class changes and tests: the Pioneer, `TryGrant`, the equip fixes, and the oxygen
   modifier in the game place.
2. `DailyRewardConfig`, `DailyRewardRules` and tests.
3. `DailyRewardNetwork`, `DailyRewardSystem`, and the profile template and markers.
4. Icons: Figma drafts, your review, export and upload.
5. `DailyRewardsController` and view, `DailyLink`, and the LobbyHUD Daily hookup and
   alert.
6. Studio playtest (all acceptance checks), review, docs, commit.

## Risks

- **Pioneer balance:** 15% less oxygen with no drawback may be strong on long runs. The
  values are config, and runs report oxygen use, so it can be tuned after launch.
- **Lucky Reroll sales:** six free a week might lower purchases. Days 4 and 6 can become
  coins.
- **Exclusive-class plumbing:** the equip fixes touch shared class rules used in the
  teleport. The class-shop and run tests must cover them.
- **Opening on join:** must not stack on the run recap, the tutorial or the class menu.
  It waits for them.
- **Concurrent edits:** the shop and quest session also edits lobby files
  (`PlayerDataService`, `ProfileTemplate`). The profile changes go through one session at
  a time.

## Build notes (2026-11-08)

How the build differs from the plan above, and why:

- **Name text:** the Pioneer's class menu price reads "DAY 7" (`exclusive.priceText`),
  because "DAY 7 REWARD" didn't fit the price slot. The stock badge reads "Day 7". It
  has no drawback rows; its description says it's earned on Day 7.
- **Class menu:** the menu lists `ClassMenuConfig.ORDER`, the shop classes plus
  `EXCLUSIVE_ORDER`. The seventh row exposed an automatic-canvas shortfall in the
  artist's scroll list, so `ClassMenuView` now sizes the canvas to the list layout.
- **Earned coins and Lucky Rerolls:** they go through a new
  `ShopRules.AddEarnedGrant`, which uses the shop's own ceilings and restricted
  conversion.
- **Region check:** a claim waits up to 5 s for the region check, and an unknown region
  pays as restricted.
- **After a claim:** the header line shows the payout or the Pioneer unlock, in place of
  the toast in "What players see".
- **The auto-open:** it also waits for the screen to bind. The first snapshot can arrive
  before the screen exists, which was found in the first Studio Play.
- **Icons:** drawn in Figma by a subagent for your review. Upload waits on that. Until
  then `ICONS` is empty, and the artist's placeholder art and a text check show.
- **Checks:** see [LobbyDailyRewardSystem](../systems/LobbyDailyRewardSystem.md#verification-2026-11-08-lobby-studio-play).

### Review (2026-11-08)

A fresh Claude reviewer found:

- **Medium, fixed: the class shop could get stuck.** A Day 7 claim bumped
  `Classes.Revision` while a class-shop change was waiting on its save. That would leave
  `ClassMutationPending` stuck until a rejoin: the class shop Busy, queueing refused.
  `DailyRewardSystem` now refuses a claim (`NotReady`) while that flag is set.
- **Low–medium, fixed: the auto-open ignored the run recap.** It also waits on the
  `PendingRunRecapAcknowledgement` and `ActiveRunRejoinAvailable` attributes now.
- **Low, fixed: the auto-open fired mid-session.** A claim becoming ready at UTC midnight
  opened the screen. Now only the first snapshot after joining can open it.
- **Low, fixed: the Pioneer's badge flipped on rerolls.** Reroll and new-day badge flips
  skip earned-only classes.
- **Low, fixed:** the region-check wait moved to `DailyRewardConfig.POLICY_WAIT_SECONDS`,
  and the day length now comes from `UtcDay.DAY_SECONDS`.
- **Not an issue:** "the Studio day offset sticks to the saved profile". Studio profiles
  are ProfileStore mocks (`PlayerDataService.luau:88`) and never save.

**Re-checks:**
- All 69 offline runners pass, and the type check is clean.
- The Studio re-check of these fixes was blocked: Studio's network stalled, so the
  character never spawned and nothing from StarterGui loaded.
- **Checked after a Studio restart:** the auto-open, a claim refused while
  `ClassMutationPending` is true, and a claim succeeding once it clears.
- **Icons:** approved and uploaded on 2026-11-08; the ids are in
  `DailyRewardConfig.ICONS`.
