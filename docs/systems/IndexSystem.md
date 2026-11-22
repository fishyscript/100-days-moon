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
  [IndexConfig](../../src/shared/Config/IndexConfig.luau) holds the 33 entries
  and the index's own text. Names fall back to
  [ItemDisplayName](../../src/shared/Modules/ItemDisplayName.luau), shared with
  the interaction prompt.

## Lobby

- **Server:** [IndexLobbySystem](../../src/lobby/server/Systems/IndexLobbySystem.luau)
  (priority 20) sends the owner an `IndexSnapshot` (`IndexRules.BuildSnapshot`)
  once their profile is ready, and again on request.
  - `IndexRequest` is checked for a nil player, profile readiness and the
    `GameConfig.NETWORK` rate limit, and its window is cleared on
    `PlayerRemoving`.
  - `Sync` resends the snapshot. `MarkSeen` checks the id's type, its length
    (`MAX_ENTRY_ID_LENGTH`) and that it's in the catalog, then calls
    `IndexRules.MarkSeen` through `UpdateIndex`. It doesn't force a save,
    because a NEW tag is cosmetic.
- **Recap:** [RejoinSystem](LobbyRejoinSystem.md) adds `newIndexEntries` to
  `PendingRunRecapSnapshot`, counted at send time with
  `IndexRules.CountForRun(index, recap.runId)`. FoundationApp's recap card
  shows "REWARDS SECURED // 3 NEW INDEX ENTRIES" in the existing status line
  once the card is ready.
- **Client:** [IndexController](../../src/lobby/client/Controllers/IndexController.luau)
  (priority 40) asks for a snapshot at start. It binds `LobbyHUD` and
  `IndexUI` by the spec's names whenever both ScreenGuis appear, and rebinds
  if they're replaced. It does nothing, and doesn't warn, while they're
  absent. It warns once if they exist but miss a required child.
  - **Screens:** at `Start` it builds both ScreenGuis into PlayerGui with
    [IndexLayout](../../src/lobby/client/UI/IndexLayout.luau), unless
    StarterGui or PlayerGui already has ScreenGuis with those names (built
    2026-11-03, see the
    [spec](../specs/items-aliens-index.md#built-in-code-2026-11-03)).
  - **Layout:**
    - Sizes are interpolated between the phone, tablet and desktop metrics
      in `IndexConfig.UI.LAYOUT`, like the fabricator menu, and are laid out
      again when the ScreenGui's `AbsoluteSize` changes.
    - The grid takes whole card columns, and the entry panel takes the rest
      of the width.
    - The panel's text labels size themselves to their text. A deferred
      restack, run when a label's size, text or visibility changes, places
      them one under another by real height and skips empty ones.
  - **Styling:**
    - Tabs follow the `Selected` attribute, and cards follow the `Open`
      attribute the controller sets on the open entry's card.
    - The counter tip is dim while it reads `COPY.COUNTER_LOCKED`.
    - Until the book icon is uploaded (`LAYOUT.ASSETS.INDEX_ICON` is empty), a
      drawn book stands in.
  - **Cards:** only the open tab holds cards; switching tabs or closing
    destroys them and their models.
  - **Taps:** a card that's a Frame opens on a tap that moves less than
    `TAP_SLOP_PIXELS`, so scrolling doesn't open entries. A GuiButton card
    opens on `Activated`.
  - **Mark-seen:** opening a NEW entry sends `MarkSeen` once and clears the
    tag locally.
  - **Turning model:** the detail model turns through `RenderStepped` only
    while the detail is open. Reduced motion stops it.
  - **Scale motion:** it animates only UIScales it creates (`Index*Scale`). A
    frame that already has the artist's UIScale gets no scale motion.
  - **Snapshots:** a snapshot recolours and relabels open cards. It remounts
    the detail model only when the entry or its stage changes, and it clears
    the "already sent" marks, so an entry the server still reports as NEW
    can be marked seen again.
  - **Close and rebind:** a close token stops an old close delay from hiding
    a reopened screen. Losing either ScreenGui hides the bound screen,
    disconnects everything and tries the replacement.
  - **Lobby menus:** while the class menu or the party picker is open, it
    disables `LobbyHUD`, closes an open index and refuses to open one. It
    watches `GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE` and
    `GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME` on the local
    player, like `LobbySprintController` (human, 2026-11-03).
  - **Names:** card names are title case (`IndexRules.GetNoticeName`, so
    "Coal" and "Lunar MRE"). The detail panel's name stays upper case.
- **Models:** `lobby.project.json` maps all 32 entries into
  `ReplicatedStorage.IndexModels.<entryId>`:
  - **15 existing files:** the 9 ore chunks (Rosalite from
    `Rosalight_Chunk`) and the 6 Buried Supplies foods.
  - **17 exports** in `assets/models/index/<entryId>.rbxmx` for the models
    that existed only in the game place: Lunar MRE, Battery, 12 gear items
    and 3 aliens.
    - Each is a plain Model of the source's visible parts: anchored, no
      scripts, sounds, joints, Humanoid or attributes.
    - MeshParts use `CollisionFidelity` Box, so the files carry no
      collision data. The full Studio export was about 1 MB; these files
      total about 340 KB.
  - **The aliens are posed** at the first keyframe of their idle animation
    (`assets/models/aliens-v2/<rig>/anims/idle.rbxmx`). Every Motor6D gets
    that pose as its Transform, and welded detail parts follow their body
    part.
  - **How to export again:** run
    [dump_index_models.luau](../../tools/index-models/dump_index_models.luau)
    through the Studio MCP in the game dev place's Edit DataModel. Save its
    output, then run
    `python -B tools/index-models/build_index_models.py <dump>`.
  - **Facing the camera:** `MODELS.YAW_DEGREES` turns the aliens 180°,
    because they face −Z and the camera sits on +Z. Pickaxe, Space Knife
    and Energy Rifle turn 90°, because they lie along Z.
    - `mountModel` turns the model about its centre and keeps the camera on
      `CAMERA_DIRECTION`.
    - The viewport light is fixed in world space, so moving the camera to
      the far side would have shown the unlit face.
  - **Mounting:** clones are anchored, non-colliding and script-free, with
    `GameplayCollider` hidden. The camera is framed from the bounding box.

## Remotes and data

- `IndexSnapshot {entries: {{id: string, stage: uint8, isNew: bool}}}`, from
  the lobby server to the owner. `IndexRequest {action: uint8, entryId: string}`
  goes from the lobby client to the server, with `Network.IndexRequestAction`
  values `Sync = 1` and `MarkSeen = 2`.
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
`UI.LAYOUT` holds the code-built screens' font, colours, transparencies, art
ids, card and button proportions, and the `PHONE`, `TABLET` and `DESKTOP`
pixel metrics. The screen labels (`TITLE`, `CLOSE`, `BACK`, `NEW_BADGE`,
`HINT`, `BUTTON_LABEL`) are in `COPY`.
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
- [IndexControllerTests](../../src/server/Tests/IndexControllerTests.luau) run
  the production lobby controller with the real rules against GUI doubles, in
  the default rules run (227 cases).
  - They cover binding, the badge, tab progress, locked and unlocked cards,
    title-case card names, the `Open` mark, tap versus scroll, the detail
    text, mark-seen once, the turn and reduced motion, close and reopen, an
    incomplete screen, the artist's UIScale, rebinding, and hiding for the
    class menu and party picker.
  - They also cover when `Start` builds the code layout.
  - `IndexLayout`'s sizing maths: the metrics at each reference size match
    the Figma frames, the column counts (4, 4 and 5), the fit, and the
    notched-phone and tiny-screen cases. The layout's Roblox build is
    stubbed here.
- **Layout checked in Studio, 2026-11-03** (game dev place, Edit, a
  temporary copy in CoreGui):
  - Columns, panel sizes, 44 px targets, text fitting the panel for Coal and
    the Sword Alien, and the attribute styling all match at 844×390, 750×369,
    1024×768 and 1920×1080.
  - **Unverified:** how it looks (the screenshot timed out during a Studio
    network stall) and a lobby playtest (the lobby place wasn't open).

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
- **The 17 exported models haven't been seen in the lobby yet** (verify).
  Checks so far, 2026-11-03:
  - The dump matches Studio on per-model fingerprints (part count,
    positions, sizes, mesh and map ids, colours, joint and weld counts).
  - Each alien's joint chain rebuilds its rest pose within 0.005 studs.
  - The idle pose lowers the hands about 2.3 studs from the T-pose, and the
    feet stay on the ground.
  - A box drawing of the Brute matches `brute/anims/idle-strip-front.png`.
  - `rojo build lobby.project.json` keeps every mesh, map and setting.

  Still to check in Studio:
  - the turn for items whose front matters: the Battery's label, and the
    bracelets, which lie flat;
  - how the Space Knife reads side-on;
  - that the export files are small enough for a phone.

## Repair Hammer entry (2026-11-15)

- `IndexConfig` gains `{ id = "RepairHammer", kind = "Item" }`, so the catalog is 33 entries
  (21 items); `IndexRulesTests` requires every recipe output to be an entry
  ([repair-hammer spec](../specs/repair-hammer.md)). Coal's "Used to craft" line now ends with
  "Repair Hammer".
- **No lobby model yet:** `ReplicatedStorage.IndexModels.RepairHammer` isn't mapped in
  `lobby.project.json`, and `IndexController` leaves the viewport empty when the model is missing.
  Export it with the dump tools above once the game place has the hammer's Tool template (verify).
- **Sapper (2026-11-17):** `IndexConfig` gains `{ id = "SapperAlien", kind = "Alien" }`, so the
  catalog is 34 entries (4 aliens). Its lobby model (2026-11-18) is the posed `SwordAlien` model at
  0.7 scale with its 3 Neon parts recoloured `(96, 255, 122)`, written by
  [derive_index_model.py](../../tools/index-models/derive_index_model.py) and mapped in
  `lobby.project.json`. Not seen in the lobby yet (verify). [EnemySystem](EnemySystem.md).
- **Shared models (2026-11-18):** `MODELS.MODEL_NAMES` lets an entry show a model under another
  name; every Data Tape shows `DataTape`, so a new tape needs no new model mapping.
  `MODELS.PITCH_DEGREES` tilts a model toward the camera after its turn (Scanner 55°, DataTape
  70°). The Flare, MedGel, Scanner and DataTape models are built from the game place's installed
  templates and mapped in `lobby.project.json` (2026-11-18, [brief](../assets/field-items.md)).
  Not seen in the lobby yet (verify).
- **Field items (2026-11-17):** `IndexConfig` gains `Flare`, `MedGel` and `Scanner` as `Item`
  entries, so the catalog is 37 entries (24 items). Crafting one discovers it, like any recipe
  output. None has a lobby model or icon yet (verify). [FieldItemSystem](FieldItemSystem.md).

## Data Tapes (2026-11-18)

- **A fourth tab, `Tapes`, and a new entry kind, `Tape`.** `IndexConfig.TABS` gains `Tapes`, and
  its entries are built from `TapeCatalog.ORDER`, so the catalog is 45 entries (8 tapes).
  [IndexConfig](../../src/shared/Config/IndexConfig.luau), [TapeSystem](TapeSystem.md).
- **No layout change.** [IndexLayout](../../src/lobby/client/UI/IndexLayout.luau) builds one tab
  button per `TABS` entry in a horizontal list, and the controller labels it from the tab id
  ("TAPES 0/8"). Four tabs are about 500 px of the 788 px row at 844 x 390 (estimated from the
  metrics; verify on a phone). An artist-built `IndexUI` would need a `TapesB` button.
- **Text.** `IndexRules.Describe` gives a tape the type line `DATA TAPE`, the usual range line
  (its site's reveal level), "Found in a supply cache at <site>", and the story text as the body.
  The card shows the title as written; the panel shows it in upper case.
  [IndexRules](../../src/shared/Modules/IndexRules.luau)
- **Discovery** comes only from `TapeSystem` calling `IndexSystem.Discover`.
  `IndexRules.ResolveEntryId` never maps an item to a tape. A tape has one stage.
- **Notice:** "Data Tape Found: <title> (+10 Coins)" in place of "New Index Entry"
  ([IndexNotificationController](../../src/client/Controllers/IndexNotificationController.luau)).
- **Saved data is unchanged in shape:** a tape is one more entry id. A profile saved before
  tapes loads unchanged, and a build without tapes keeps the ids as unknown entries
  ([TapeRulesTests](../../src/server/Tests/TapeRulesTests.luau)).
- No tape has a lobby model or icon yet; the card's viewport is empty (verify).

## Defeated stage from every kill (2026-11-18)

- The Defeated stage now listens to `EnemySystem.OnEnemyKilled`, which fires for every
  player-credited kill. It used to listen to `OnEnemyDefeated`, which no longer fires for the
  Signal Beacon's attackers: they give no kill rewards
  ([EnemySystem](EnemySystem.md#objective-targets-2026-11-18)).
- A beacon Sapper or Sword Alien therefore still counts as Defeated in the Index. Raid and POI kills
  fire both signals, as before. [IndexSystem.luau](../../src/server/Systems/IndexSystem.luau)

## The lobby button and screen with the artist's HUD (2026-11-21)

- With the artist's `LobbyHUD` shipped and no `IndexUI`, IndexController now builds just the
  code index screen (`IndexLayout.newScreen`) and binds the button
  [LobbyIndexButton](../../src/lobby/client/UI/LobbyIndexButton.luau) adds
  ([LobbyHUDController](LobbyHUDController.md#the-index-button-2026-11-21)); before, it warned "only
  one of LobbyHUD and IndexUI" and the lobby had no Index at all.
- On the artist's HUD (`ownsHud` false) it leaves the HUD's Enabled to LobbyHUDController and adds
  no press UIScale (LobbyHUDController scales that button). `IndexControllerTests` updated (the
  HUD-only place builds the screen, no warning).
- While open it sets `LobbyIndexOpen` (`IndexConfig.UI.HUD_BUTTON.OPEN_ATTRIBUTE`) on the local
  player, and clears it on close and on unbind, so LobbyHUDController hides the artist's HUD
  ([LobbyHUDController](LobbyHUDController.md#the-index-button-2026-11-21)).

## Alien renders and flat ore renders (2026-11-21)

- **Asked** (Human, chat, 2026-11-21 (playtested on mobile)): "The renders for the aliens in the index are way too close to the viewport
  camera" and "the renders for the coal iron silver, etc.. don't look right, they look really flat".
- **Aliens:** not the camera. Every Index model's MeshParts had `MeshSize = 0`: the lean `.rbxmx`
  files from `tools/index-models` carry no `InitialSize`, so the engine draws each mesh at its
  authored size, and the alien meshes are authored at 100x stud scale (native 38 × 191 × 86 for a
  0.38 × 1.91 × 0.86 part). Rojo's live sync doesn't apply `InitialSize` (tried on
  `SwordAlien.rbxmx`, reverted). So the lobby server rebuilds every zero-`MeshSize` MeshPart under
  `ReplicatedStorage.IndexModels` at startup
  ([IndexModelMeshes](../../src/lobby/server/Modules/IndexModelMeshes.luau), called from
  IndexLobbySystem.Init): `AssetService:CreateMeshPartAsync` once per distinct mesh
  (`IndexConfig.MODELS.MESH_REBUILD_CONCURRENCY` at a time, 242 meshes), then a clone swapped in for
  each part with its properties and children. In Studio the rebuilt Sword Alien framed correctly in
  its card.
- **Ores:** their meshes were already at stud scale (native size equals part size). Coal, Iron,
  Silver, Bismuth and Gold share one thin chunk mesh (1.8 × 0.4 × 0.8), seen nearly edge-on, so
  `lobby.project.json` now maps those five Index models to their `*_Node_Small.rbxmx`, the chunkier
  rocks players mine (5.7 × 2.8 × 3.9). The crystal ores keep their chunk.
- Checked after a Studio restart (see the next section).
- **Not changed:** no ore was removed. All nine still spawn (see the
  [plan](../specs/playtest-2026-11-21-plan.md#7-questions)).

## Phone tabs, ore colours and the review fixes (2026-11-21)

- **Tapes overlap (phone):** the tab row runs the full width while the entry panel and its hint start
  on the tabs' row. On a phone the four tabs are wider than the card grid, so the Tapes tab sat on the
  entry panel. `IndexLayout.placeSidePanels` now starts both panels on the grid's row when the tabs
  measure wider than the grid (reruns on the tab list's `AbsoluteContentSize`). Studio, Galaxy A06:
  the Tapes tab ends above the panel, and the longest tape (The Nest, 200 characters) fits.
- **Ore colours:** viewports draw the ores' SurfaceAppearance, but a metal ore's vein texture is dark
  grey at card size and the vein sits mostly inside the rock, so every metal read as the same grey
  rock. The Index's metal copies show their `Mineral*` parts untextured, visible and in the ore's
  `MiningConfig` `uiColor` (`IndexConfig.MODELS.ORE_VIEWPORT`; Coal near-black through
  `VEIN_COLORS`, since its UI colour read as Silver). All nine ores turn 180° to face the camera
  their vein or crystal side; the metals also tilt 30°. Crystal ores keep their textures.
- **Coal and Iron** use the game's organic-v4 node models
  (`assets/models/lunar-ores/organic-v4/native-runtime/*_Node_Small.rbxm`, as in `default.project.json`),
  so the Index matches the world. Those binary files carry their mesh sizes; the rebuild skips them.
- **Rebuild:** after a Studio restart all 301 Index MeshParts had a mesh size within a second of the
  lobby starting (the earlier hang was the Studio stall). A swap that throws is now counted as failed
  instead of stopping the rebuild (review).
- Studio (desktop and Galaxy A06): all five aliens framed whole; every ore shows its colour.

## NEW cards pay 5 coins (2026-11-22)

[economy-rebalance](../specs/economy-rebalance.md), Part 3, approved as written.
- **Rule:** opening a card that shows NEW pays `IndexConfig.REWARD.COINS` (5), once per entry per
  stage. An alien pays when met and again when its card turns NEW after the first kill; tapes pay
  on top of their find reward. The 2x Coins pass doesn't apply.
- **Server:** `IndexLobbySystem.markSeen` calls `PlayerDataService.MarkIndexSeen(player, id, coins)`,
  which runs `ProfileMutationRules.MarkIndexSeen`: it clears NEW (only when the entry exists and
  is NEW), bumps `Index.Revision` and pays through the once-only ledger, id
  `Index:<entryId>:<stage>` (`IndexRules.GetRewardGrantId`), all without yielding, so the tag and
  the coins save together. A paid open tags `CoinFlowAnalytics` (`IndexEntry`), publishes the
  profile snapshot and sends `IndexReward {entryId, coins: uint16}` to the owner. No forced save.
- **Client:** `IndexController` shows a coin and "+5" over the entry panel only for the entry
  that was paid for (`UI.REWARD_POP`, never Active; reduced motion snaps it). `IndexLayout`
  widens the card's NEW badge (`CARD.BADGE_REWARD`) to hold "NEW", the coin
  (`LAYOUT.ASSETS.COIN`) and "+5".
- **Studio only:** setting the player attribute `StudioIndexDiscover` to `<entryId>` or
  `<entryId>:<stage>` from the server marks that entry NEW in the live (mock) profile.
- **Tests:** `IndexRulesTests` (grant ids for every entry and stage, pay once, refusals, the
  Defeated stage, a re-set NEW tag, NaN), `IndexControllerTests` (no pop before the server pays,
  none for another entry, the pop clears itself).
- **Studio:** see the spec's "Built" section. The pop and badge weren't seen on screen.
