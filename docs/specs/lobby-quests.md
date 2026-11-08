# Lobby Daily Quests

Status: **approved** (human, chat, 2026-11-07: "Approve as is"). Built; see
[LobbyQuestSystem](../systems/LobbyQuestSystem.md).

## Goal

Make the artist's `LobbyHUD.QuestsF` panel work: each player gets a few daily
quests, plays runs to fill them, and claims a coin reward for each in the
lobby (human, chat, 2026-11-07: "implement the QuestsF under LobbyHUD").
[DESIGN.md](../DESIGN.md) puts quests in the core loop ("collect daily
rewards, check quests") and the lobby's retention features.

## Decisions

| # | Question | Recommendation | Why |
|---|----------|----------------|-----|
| 1 | How many quests a day? **(decide)** | **3**: one easy, one medium, one hard. | The panel shows about three and a half rows before it scrolls, and three gives a short checklist per session. |
| 2 | Same quests for everyone? **(decide)** | **No**: each player's three are picked from a pool, seeded by user id and day. | Variety without saving the picks: the server and client work out the same three, and a party usually shares at least one quest kind. |
| 3 | Rewards **(decide)** | **Coins**: easy 40, medium 75, hard 125 (240 a day). | The artist's row shows the coin icon. 240 a day is about one rescue-heavy run, so quests don't outpace playing. DESIGN.md's Void Crystals don't exist yet, so they can replace or join coins later. |
| 4 | Do shop passes multiply them? | No. | The shop spec limits 2x Coins and VIP to coins earned in runs. |
| 5 | A finished quest not claimed by midnight | **Paid automatically** at the daily reset. | A run that crosses midnight UTC, or a player who forgets, shouldn't lose a reward they earned. |
| 6 | Where does progress count? | In the **game place**, from existing gameplay events. Claims happen in the **lobby**. | Every quest kind happens in a run; the lobby is where the panel lives. |
| 7 | Reset time | **Midnight UTC**, the shared `UtcDay` (like the class stock and the Daily Deal). | One day boundary across the game; the panel shows "New Quests In: 5h 12m 30s". |

## Quest pool

Kinds, targets and rewards live in a new `QuestConfig`. A quest kind counts
one gameplay event. Starting values:

| Tier | Quest | Counts | Event (game place) |
|------|-------|--------|--------------------|
| Easy | Eat 5 meals | food eaten | `HungerSystem.OnEaten` |
| Easy | Land 30 mining hits | accepted pickaxe hits | `MiningSystem.OnHitAccepted` |
| Easy | Deliver 10 fuel to the shield | fuel items accepted | `ShieldGenerator.OnFuelAccepted` (the depositing player) |
| Easy | Open a supply cache | caches opened | **new** `LootCacheSystem.OnOpened` |
| Medium | Defeat 15 aliens | aliens defeated | `EnemySystem.OnEnemyDefeated` |
| Medium | Rescue 2 astronauts | astronauts delivered, every participant | **new** `RescueSystem.OnDelivered` |
| Medium | Craft 3 items | items crafted | `CraftingSystem.OnCrafted` |
| Medium | Survive 5 days | day advances while alive in the run | `DayCycle.OnDayAdvanced` |
| Hard | Survive 15 days | as above | `DayCycle.OnDayAdvanced` |
| Hard | Defeat 50 aliens | as above | `EnemySystem.OnEnemyDefeated` |
| Hard | Rescue 5 astronauts | as above | **new** `RescueSystem.OnDelivered` |
| Hard | Survive 2 raids | raids finished while alive | `RaidDirector.OnRaidFinished` |

Two systems gain a small event (`OnOpened`, `OnDelivered`); nothing else
in them changes. The artist's sample text "Eat 10 soups" becomes the quest's
own text.

## What players see

- **Opening:** the LobbyHUD Quest button opens `QuestsF`
  (`LobbyHUDController.SetHandler("Quest", …)`, so the other session's
  controller needs no edit). It closes with "Close Quests", gamepad B, or when
  the class menu, party picker or shop opens.
- **Rows:** one per quest, built from the artist's first row; the four
  sample rows are removed at runtime.
  - `TaskNameT`: the quest text ("Defeat 15 aliens").
  - `BarH.BarLine` fills to progress / target; `CompleteT` reads "4/15".
  - `GlowH.RewardH.AmountT`: the coin reward, beside the artist's coin.
  - `ClaimB`: **CLAIM!** with its Ready art and glow when complete; **Not
    Ready** with its NotReady art while in progress; **Claimed** (NotReady
    art) once paid. The images come from the row's `ReadyID` / `NotReadyID`
    values, as the artist set up.
- **Timer:** `NewQuestT` counts down to midnight UTC once a second while open.
- **Claiming:** the button shows `...`, then the reward pops and the
  LobbyHUD coin label updates from the profile snapshot. A refused claim
  shakes the button.
- **Alert:** the Quest button can show a red "!" while a quest is ready to
  claim, like the Shop button. That's a `LobbyHUDController` hookup through a
  new `QuestLink` module (`GetAlert` / `OnAlertChanged`), for the session
  that owns it, and it needs a `QuestBH.AlertF` in LobbyHUD.
- **Motion** (values in config; reduced motion shows end states): the panel
  scales in (0.2 s Back Out) and out (0.12 s); rows cascade in; bars tween
  to their fill (0.3 s); a ready Claim button's glow pulses; a claim pops
  the reward.

## Server and client split

- **Shared rules** `src/shared/Modules/QuestRules.luau` (pure): pick a
  player's three for a day, normalise saved data, add progress, check and
  apply a claim, and roll a stale day over (paying finished, unclaimed
  quests).
- **Progress** `src/server-shared/Quests/QuestProgress.luau`:
  `Add(player, kind, amount)` updates the profile in memory; it saves with the
  run's normal saves and settlement.
- **Game place** `src/server/Systems/QuestTrackingSystem.luau`: connects the
  events above to `QuestProgress.Add`. Only run participants count; survival
  quests count only for players alive in the run.
- **Lobby** `src/lobby/server/Systems/QuestSystem.luau`: answers Sync and
  Claim requests, sends a snapshot when the profile changes, and rolls the
  day over at midnight for players in the lobby.
- **Lobby client** `QuestsController` and `QuestsView`: open and close,
  rows, timer, claims and motion. The view binds `QuestsF` by name and does
  nothing if it's missing.

## Remotes

New ByteNet namespace `src/shared/Modules/QuestNetwork.luau`, required early
in the lobby client loader like `ShopNetwork`.

| Packet | Direction | Payload | Validation |
|--------|-----------|---------|------------|
| `QuestRequest` | client → lobby | `{ action: uint8, requestId: uint32, questId: string }`; `Sync = 1`, `Claim = 2` | Nil player rejected; profile ready; `requestId` non-zero; Sync 0.2 s cooldown; Claim 0.5 s cooldown. `questId` must be one of this player's quests today, complete and unclaimed. Nothing else from the client is read. |
| `QuestSnapshot` | lobby → owner | `{ day: uint32, nextResetAt: float64, quests: { { id, progress: uint16, target: uint16, reward: uint32, claimed: bool } } }` | Server-built from the profile. |
| `QuestResult` | lobby → owner | `{ requestId: uint32, result: uint8, reward: uint32 }` | `Claimed`, `NotComplete`, `AlreadyClaimed`, `Expired` (the day rolled over), `NotReady`, `SaveFailed`, `RateLimited`. |

## Data saved

`Quests` in the profile (added to `ProfileTemplate`, normalised by
`QuestRules`):

| Field | Type | Meaning |
|-------|------|---------|
| `Day` | number | The UTC day the progress belongs to; −1 when unset. |
| `Progress` | `{ [questId]: number }` | Counts for today's quests, capped at each target. |
| `Claimed` | `{ [questId]: boolean }` | Today's claimed quests. |

A claim saves with its own marker (`QuestClaim:<day>:<questId>`) and answers
`Claimed` only once that save is confirmed, as shop codes do. The
day rollover's automatic payment saves with the next save.

## Config

New `src/shared/Config/QuestConfig.luau`, exposed as `GameConfig.QUESTS`:

| Key | Meaning |
|-----|---------|
| `PER_DAY` | 3; one per tier. |
| `TIERS` | Easy, Medium, Hard, each with its reward (40 / 75 / 125). |
| `POOL` | `[questId] = { tier, kind, target, text }` (the table above). |
| `CLAIM_COOLDOWN_SECONDS`, `SYNC_COOLDOWN_SECONDS` | 0.5, 0.2. |
| `UI` | GUI paths, timings, motion values and copy ("Not Ready", "Claimed", "New Quests In: %s"). |

## Tests

- **`QuestRulesTests`** (rules runner): the same three for a player and
  day, one per tier, varied across days and players; progress caps at the
  target and ignores unknown kinds; claim refuses incomplete, claimed,
  another day's or another player's quests; rollover pays finished,
  unclaimed quests once; `Normalize` with bad types, NaN, huge counts and
  unknown ids.
- **Profile suite:** the claim marker confirms after a save.
- **Game place:** a fake event per kind reaches `QuestProgress.Add` only for
  participants (and only living ones for survival quests).

## Playtest acceptance

1. The Quest button opens the panel with three rows; Close, gamepad B and
   opening the shop close it.
2. A run that eats food, mines and defeats aliens shows matching progress
   back in the lobby.
3. A finished quest claims once: the coin label rises by the reward and the
   button reads Claimed; a second press does nothing.
4. `StudioDebugHook`-style jump past midnight (or a Studio-only config to
   shift the day) gives three new quests and pays an unclaimed finished one.
5. Phone layout: rows, bars and Claim buttons are readable and tappable.

## Build order

1. `QuestConfig`, `QuestRules` and tests.
2. Profile data and `QuestProgress`.
3. Game place tracking (and the two new events).
4. Lobby `QuestSystem` and `QuestNetwork`.
5. Lobby client, then a Studio check of the panel against the artist's
   layout.

## Risks

- **Old servers:** like the gifting fields, a server running older code
  drops the new `Quests` table when it saves. Publish both places together.
- **Text size on phones:** `QuestsF` is 27.5% of the screen wide, so long
  quest text must fit `TaskNameT`; the copy stays short.
- **Picks aren't saved** (decision 2): a `POOL` edit, or a lobby and game
  server on different versions, picks different quests for that day, and
  progress on the old picks is lost (server review, 2026-11-07).
- **Day counting:** "Survive N days" follows the game's day counter, which a
  night with rescues advances by more than one, so it fills faster for a
  party that rescues (server review, 2026-11-07).
- **Survival quests and the tutorial:** a first run spends its early days
  on the tutorial, so "Survive 15 days" is hard for new players; it's a
  hard-tier quest on purpose.
