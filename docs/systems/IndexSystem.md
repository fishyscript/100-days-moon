# IndexSystem

## Purpose

Records the Items & Aliens Index: the first time a player mines, handles,
stores, crafts or eats an ore or item, and the first time they meet or help
kill each alien. Each discovery is written into the player's profile the
moment it happens and saved on a throttled per-player thread, so a death,
a leave or a lost run keeps it. The lobby screen that shows the index comes
in a later step. Sources: [system](../../src/server/Systems/IndexSystem.luau),
[spec](../specs/items-aliens-index.md) (approved 2026-11-03).

## Code

- **Server:** [IndexSystem.luau](../../src/server/Systems/IndexSystem.luau)
  (default priority). `Discover(player, entryId, stage)` checks that the run
  is active, the player is a participant with a loaded profile, and the id and
  stage are valid. It writes only an upgrade, through
  `PlayerDataService.UpdateIndex`. **It never yields**, because some callers
  run in the middle of a pickup, before the world item is destroyed
  ([WorldItemSystem](WorldItemSystem.md)).
  - A per-player map of known stages, seeded from the profile, makes repeat
    pickups return early.
- **Hooks.** IndexSystem subscribes to callback lists on other systems; none
  of them require IndexSystem.

  | Signal | Fires when |
  |--------|------------|
  | `MiningSystem.OnHitAccepted(player, oreType)` | every accepted mining hit |
  | `WorldItemSystem.OnDragStarted(player, itemType)` | a drag starts |
  | `WorldItemSystem.OnLoadoutItemPickedUp` | a weapon, the starter Pickaxe or an upgrade is picked up |
  | `SackSystem.OnStored(player, itemType)` | a world item enters a sack, including the class kit |
  | `CraftingSystem.OnCrafted(player, recipeId, outputItemType)` | a craft is accepted |
  | `HungerSystem.OnEaten(player, itemType)` | food is eaten |
  | `RangedWeaponSystem.OnBatteryUsed(player, itemType)` | a ground battery recharges a rifle |
  | `EnemySystem.OnEnemyDefeated` | a living run player kills an alien |

  Each callback list runs its callbacks inside `xpcall` and warns on failure,
  like `WorldItemSystem.OnLoadoutItemPickedUp`.
- **Aliens.**
  - **Encountered:** a loop every `ENCOUNTER_POLL_SECONDS` (0.5 s,
    `task.wait`) checks living `Enemy`-tagged models against living run
    players within `ENCOUNTER_RADIUS_STUDS` (60). It fetches the tagged
    models only while some player still has an alien left to meet.
  - **Defeated:** credits the killer, plus every living run player within
    60 studs of the body.
  - Corpse world items carry `ItemType = "<Type>Alien"`, but
    `IndexRules.ResolveEntryId` never maps an alien id from an item, so
    dragging a corpse records nothing.
- **Saving.**
  - **Writes:** `PlayerDataService.UpdateIndex` bumps `Index.Revision`.
  - **Save thread:** `requestSave` starts one deferred save thread per
    player. The first save runs at once; later ones wait for
    `SAVE_THROTTLE_SECONDS` (15).
  - **Confirmation:** the thread calls
    `SaveAndConfirm(player, "IndexRevision:<n>")`, which confirms when a saved
    `Index.Revision` is at least `n`.
  - **Retries:** a save that doesn't confirm is retried on the next tick. The
    thread skips the save when `HasSavedMarker` shows that an autosave
    already carried the revision.
  - **Leaving:** `EndSession` saves the rest on leave.
- **Run id:** the saved `RunId` comes from
  [`RunSessionSystem.GetEffectiveRunId`](RunSessionSystem.md). Studio has no
  routed id, so the helper makes one local id per server, and
  [RunSettlementSystem](RunSettlementSystem.md) uses the same id. That way
  the lobby recap count matches the run.
- **Client:**
  [IndexNotificationController](../../src/client/Controllers/IndexNotificationController.luau)
  listens for `IndexDiscovered` and publishes
  `HUDNotificationSources.IndexEntry`.
  - The text is "New Index Entry: %s", or "Index Updated: %s Counter" when an
    alien reaches Defeated after Encountered.
  - An ore uses the per-run `discovery:<Ore>` key, so its notice replaces
    "Coal Discovered!" instead of stacking.
- **Studio:** `IndexSystem.StudioDescribe(player)` backs the
  [StudioDebugHook](StudioDebugHook.md) `IndexStatus` command, for example
  `Rev=4:Saved=true:Coal=1*,Pickaxe=1*,SwordAlien=2*` (`*` = New).
- **Rules and config:**
  [IndexRules](../../src/shared/Modules/IndexRules.luau) holds the catalog,
  stage rules, `Normalize`, card text and counts.
  [IndexConfig](../../src/shared/Config/IndexConfig.luau) holds the 32 entries
  and the index's own text. Names fall back to
  [ItemDisplayName](../../src/shared/Modules/ItemDisplayName.luau), shared with
  the interaction prompt.

## Remotes and data

- `IndexDiscovered {entryId: string, stage: uint8, upgraded: bool}`, from
  the server to the owner only ([Network](../../src/shared/Modules/Network.luau)).
  `upgraded` is false when an entry goes straight from nothing to Defeated.
  There is no client-to-server discovery remote.
- **Profile:** `Index = { Revision, Entries = { [entryId] = { Stage, New, RunId } } }`.
  It was added without a `SchemaVersion` bump: `Reconcile` fills it in, and
  `normalizeData` runs `IndexRules.Normalize`. See
  [PlayerDataSystem](PlayerDataSystem.md#items--aliens-index).

## Config

`IndexConfig`: `ENABLED`, `STAGES`, `ENCOUNTER_RADIUS_STUDS`,
`ENCOUNTER_POLL_SECONDS`, `SAVE_THROTTLE_SECONDS`, `MAX_ENTRY_ID_LENGTH`,
`MAX_RUN_ID_LENGTH`, `TABS`, `ENTRIES`, `COPY`, `UI`, `MODELS`.
`HUDConfig.NOTIFICATIONS.COPY.INDEX_ENTRY_NEW` and `INDEX_ENTRY_DEFEATED`.

## Tests

- [IndexRulesTests](../../src/server/Tests/IndexRulesTests.luau) run in the
  default [rules run](../../tools/expedition-integration/run-rules-tests.mjs).
  They cover the catalog, range levels and source lines against the spec
  tables, the alien appearance, the card text, stages, `Normalize` with
  hostile data, and the counts.
- **Studio playtest, 2026-11-03, dev place, fast mode** (the session log has
  the full readout):
  - The `IndexStatus` readout showed the starter Pickaxe and a Sword Alien.
    The Sword Alien went Encountered then Defeated during `SkipOpening`, and
    the save confirmed (`Saved=true`).
  - Mining coal and iron through the real `MiningRequest` path recorded each
    ore once. The owner got `IndexDiscovered`, and the HUD row
    `index:Pickaxe` was created.
  - The console stayed clean.
- **Not yet checked in Studio:** drag, sack, craft, eat, the battery paths,
  and the notice drawing on screen (it needs an unlocked screen).
## Known issues

- **An ore notice can be replaced later in the same run (accepted nit, step-2
  review).** If a player's first-ever ore discovery comes from a drag, pickup
  or store, its "New Index Entry: Coal" row takes the `discovery:Coal` key. If
  the player then mines coal while that row is still showing, the per-run
  "Coal Discovered!" replaces it.
- **Proximity credit trusts the character position** (the step-2 review): it's
  the same trust as every other proximity check. Revisit this if the index
  ever grants rewards.

- In Studio this session, the class kit Ration Bar was not granted (the sack
  stayed empty), so that path is unverified (verify).
