# Starter bracelet, F to store and take out, Play Again with the same team

Status: **approved, all recommended options** (human, chat, 2026-11-25: "Approve all"). (task A of the human's early-game prompts, 2026-11-25).

Why (human's analytics, test launch): 27% of players lost between Generator Started and Bracelet
Equipped, another 35% before the first oxygen tank, and 59% of players who finished a run never
started another.

Three changes, built and committed in this order. Each section ends with its decisions; the
recommended answer is first.

---

## 1. Starter bracelet

### What exists (investigation, 2026-11-25)

- The T1 bracelet (`LunarBraceletT1`) is a **fabricator** recipe, 3 Coal
  (`GameConfig.luau` `CRAFTING.RECIPES`, ~L3610). The grinder has no recipes; it turns carried ore
  into shared materials (`GrinderSystem`). So "the first grinder craft" in the prompt is read as
  **the first fabricator craft**.
- Upgrade path exists and stays: T2 (Iron 1 + Coal 2, shield level 2) and T3 (Lunacite 2, shield
  level 4), `CRAFTING.RECIPES` ~L3690/L3732, upgrade definitions ~L1186.
- Grant helper: `LoadoutSystem.TryReplaceItem(player, "LunarBraceletT1")` puts the Tool in hotbar
  slot 2 and calls `BraceletOnboardingSystem.RecordAcquired`. It does not make the player hold it.
- The opening, after the generator restart, runs a coal chain that exists only to make the bracelet:
  Mine Coal 3 → Grab Coal → Grind Coal 3 → Craft Bracelet → Equip Bracelet / Wait for Bracelet
  (`OpeningLessonRules.ResolveStep`, `HUDConfig` ~L1155, `OpeningCueArbiter` ~L77, `AdaptiveGuidance`
  ~L1414). Day 1 lessons start only once the bracelet is owned (`DayOneLessonRules` ~L148).
- Gates tied to the craft: the fabricator only allows the bracelet recipe until the player has it
  (`BraceletOnboardingRules.IsRecipeAllowed`); crew coal isn't generator fuel until everyone has a
  bracelet (`SackSystem` ~L698); opening coal recovery and the coal ledger
  (`BraceletOnboardingSystem`).
- Funnel step 9 "Bracelet Equipped" fires when the crafted bracelet appears on the fabricator,
  credited to the crafter (`CraftingSystem` ~L344), not on equip.
- Oxygen tank (`OxygenCapacityUpgradeT1`): fabricator, Iron 1 + Coal 1, shield level 1. Its lesson
  is 7th of 9 today, after Generator Level 2.
- Starter ore: the level-1 ore region `StarterSurface` guarantees one Iron node and opening coal
  within 128 studs (the level-1 reveal band), not inside the 48-stud level-1 shield.

### Change

- **Grant:** the server gives every run participant the T1 bracelet when they're placed after the
  intro (`RunOpeningSystem` `placeInitialParticipant`, which also covers late arrivals), through
  `TryReplaceItem`. Idempotent per player; rejoining players with a bracelet aren't re-granted. It
  goes to slot 2 and is not forced into the hand.
- **Recipe:** T1 recipe removed from the fabricator. T2 and T3 stay as the upgrade path.
- **Gates removed:** the bracelet-only fabricator gate, the "coal isn't fuel until everyone has a
  bracelet" rule, and the bracelet coal ledger. Opening coal is ordinary coal.
- **Opening:** the Mine/Grab/Grind Coal and Craft/Equip/Wait for Bracelet steps are removed. After
  the generator restart, the Day 1 lessons start straight away.
- **Lessons (decision A1):** MineOre → PickUpOre → StoreOre → FuelGenerator → **OxygenCapacity**
  (moved up) → DomeAir → GeneratorLevel → RescueAstronaut → RaidWarning. The oxygen lesson card
  points at an Iron or Coal rock until the player has ground both, then at the fabricator.
- **Analytics:** step 9 "Bracelet Equipped" fires the first time the player holds the bracelet in
  a run, once per player per run. This changes what the step measures (craft → first hold), so
  comparisons across the change need a note; step numbers stay frozen.
- **Server save check:** `TutorialRules` still requires `braceletAcquired`; the grant sets it.

### Config

- `BRACELET_ONBOARDING.GRANT_ON_ARRIVAL = true` (rollback switch), `GRANT_ITEM_TYPE`.
- Remove `COAL_COST` uses; T1 recipe entry removed.
- `MINING` starter ore: radius for the guaranteed Iron and Coal (decision A2).

### Decisions

- **A1 lesson order:** (a, recommended) oxygen tank right after the first fuel delivery, as above;
  (b) keep the current order and only drop the bracelet steps.
- **A2 starter materials:** (a, recommended) guarantee one Iron and one Coal rock within 64 studs
  of the generator (config), just outside the 48-stud shield so they're not inside the authored
  camp; (b) inside the 48-stud shield; (c) leave the existing 128-stud guarantee.

---

## 2. F to store and take out

### What exists

- F stores: a carried item (`StoreDragged`), or on desktop an aimed ground item
  (`StoreWorldItem`), only while the bracelet is held (`InteractionController` ~L2329–2363, L3056).
- Taking out is always last in, first out; there is no selection UI. It's bound to a quick
  right-click (`InteractionController` ~L3049, L3100), **Q**, and gamepad **ButtonX**
  (`LOADOUT.DROP_KEY_CODE` / `DROP_GAMEPAD_KEY_CODE`), all through `RequestHeldItemDrop` →
  `SackRequest DropLast`.
- Mobile has two buttons, Store and Drop Last (`InteractionController` ~L2837–2853,
  `HUDConfig` "Store" / "Drop Last").
- Gamepad has no store binding.
- Right-click strings: `FoundationConfig` ~L510 "RIGHT CLICK TO DROP AN ITEM" (and ~L512
  "PRESS X TO DROP AN ITEM"); no code reads them. Hints: `HUDHints` "[F] Store", "[Q] Drop Last".

### Change (client only; the server remote and its checks are unchanged)

- With the bracelet held, F picks in this order: carrying a storable item → store it; aiming at a
  storable ground item (desktop) → store it; otherwise, if the bracelet has items → take out the
  last one. Same server actions as today.
- Quick right-click no longer takes out.
- Gamepad: ButtonX does the same as F (it already takes out; it now also stores).
- Mobile: one context button. Its label is "Store" while carrying a storable item, "Take Out" while
  not carrying and the bracelet has items; hidden otherwise. The Drop Last button is hidden while
  the bracelet is held. Existing button, relabelled; no layout change.
- Q (decision A3).
- Copy: hints become "[F] Store" / "[F] Take Out" (keyboard) and "[X]" (gamepad); remove the unused
  right-click strings.

### Decisions

- **A3 Q key:** (a, recommended) keep Q as a second take-out key (it's also the general loadout
  drop for other tools); (b) remove it so only F does it.

---

## 3. Play Again with the same team

### What exists

- A run ends on a team wipe, day 100, or the generator being destroyed (`RunState`, `DayCycle`,
  `ShieldGenerator`). `RunSettlementSystem.settle` saves every receipt (StarDust, RunsPlayed,
  BestDay) and only then shows the results screen with a 12 s countdown and one Return button
  (`HUDResults`, artist frame `ResultsF`, `ReturnB`), then `RunReturnSystem.BeginReturnToLobby`.
- The lobby starts a run with `RunSessionRouting.ReserveRunAsync` (shared, available on the game
  server too), then `TeleportAsync(PLACE_IDS.GAME, ...)` with TeleportData
  `{kind, version=2, runId, rejoin=false}`.
- **Blockers found:**
  - The game server rejects arrivals not coming from the lobby place
    (`RunSessionSystem` ~L164, `RunState` ~L98).
  - `ReserveRunAsync` refuses users whose old route is still live; the old route closes in a
    background task (`CloseRunAsync`).
  - `BeginReturnToLobby` sends everyone; it can't send a subset.
  - Each run writes a `PendingRunRecap` the lobby must show and acknowledge before queueing.
- "Second Run Started" fires on the game server when `RunsPlayed` at start is 1, so it works for a
  rematch once the settlement is saved.

### Change

- **End screen:** after the receipts are saved, show days survived, **Play Again (Same Team)**,
  **Back to Lobby**, and a "2/3 ready" count (decision A4 for the button).
- **Vote (server):** new reliable packet `PlayAgainVote` (no arguments, client → server). Accepted
  only from a participant who is connected, during the vote window, once (later presses ignored),
  rate-limited. Back to Lobby uses the existing `RunRecapReady`. The server publishes the voter
  count and the remaining-player count as attributes for the "2/3 ready" text.
- **Resolution:** the window opens when the results show and lasts `PLAY_AGAIN.VOTE_SECONDS = 15`.
  It ends early when every connected player has chosen. If at least one player voted Play Again,
  the voters go to a new run together and everyone else goes to the lobby. With no votes,
  everyone goes to the lobby as today.
- **Rematch transport (new `RematchSystem`, game server):**
  1. Wait for `CloseRunAsync` to finish, retrying a few times.
  2. Call `ReserveRunAsync(voterIds, equipped classes, current mode)`.
  3. Teleport the voters to the game place with the same TeleportData plus `source = "Rematch"`.
  4. Retry like the lobby. Any voter whose teleport fails goes to the lobby through
     `RunReturnSystem`.
- **Return subset:** `RunReturnSystem.BeginReturnToLobby` gains an optional player list.
- **Arrival check:** accept `SourcePlaceId == PLACE_IDS.GAME` when `source == "Rematch"`. The
  MemoryStore route stays the authority: the user must be a participant of a Reserved route for
  this job. That means a forged TeleportData still can't join a run it isn't on.
- **Pending recap (decision A5).**
- **Analytics:** custom event `PlayAgainPressed` (value 1, field: voters/remaining) on each vote.
  "Second Run Started" is unchanged and fires for rematch players.
- No revive products.

### Config

`FOUNDATION.SETTLEMENT.PLAY_AGAIN`: `VOTE_SECONDS = 15`, `ROUTE_CLOSE_WAIT_SECONDS`,
`TELEPORT_ATTEMPTS`, `RETRY_SECONDS`, `ENABLED = true`. The copy goes in `HUDConfig.RESULTS`.

### Data saved

Nothing new. With A5 (a), a rematch arrival clears that player's `PendingRunRecap` through the
existing acknowledge path.

### Decisions

- **A4 the second button:** (a, recommended) code clones the artist's `ReturnB` beside it as
  `PlayAgainB` (same style, and a TODO for the artist to place it properly); (b) the artist adds
  `PlayAgainB` to `ResultsF` first and the code only binds it.
- **A5 pending recap on rematch:** (a, recommended) players saw the end screen, so a rematch
  arrival acknowledges it and they aren't shown stale recaps or blocked later in the lobby;
  (b) leave it, and the lobby shows the latest recap once they return.

---

## Tests and playtest

- Rules tests: grant idempotence and roster; the new opening and lesson order (`OpeningLessonRules`,
  `DayOneLessonRules`); the F action choice (pure function: carrying / aimed / stored count →
  Store / TakeOut / none); vote resolution (all voted, timeout with 1+, none, voter leaves mid-vote,
  NaN/duplicate presses); arrival-source check (lobby, rematch with route, rematch without route,
  forged); funnel config agreement.
- Studio (game dev place; 2–3 clients where the headless limits allow; Galaxy A06 emulation for
  touch):
  - Bracelet in slot 2 after the intro, and for a late joiner.
  - The opening goes from the generator restart straight to Mine Ore.
  - The oxygen lesson can be done with starter-area ore.
  - F stores and takes out; right-click doesn't take out; the touch button label switches.
  - End screen: the vote count updates, the timeout resolves.
- **Can't be verified in Studio:** the reserved-server teleports and the rematch arrival (they need
  the published place). Teleport is mocked there, as the lobby does.
- Review: full (teleports, a client-sent packet, analytics funnel).
