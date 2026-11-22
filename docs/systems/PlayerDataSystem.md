# Player data and persistence

## Purpose

Own each player's session-locked persistent mission profile across both places, including settings, class ownership/stock, tutorial state, currency, run stats, and settlement recovery. [Game PlayerDataSystem](../../src/server/Systems/PlayerDataSystem.luau) and [Lobby PlayerDataSystem](../../src/lobby/server/Systems/PlayerDataSystem.luau) are priority-1 adapters to the same service. Related release context: [FOUNDATION_GATE](../FOUNDATION_GATE.md).

## Code

- [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau): profile loading/release/readiness, schema migration/normalization, safe attributes, snapshots, class/tutorial/settings mutations, settlement messaging, and marker-based save confirmation.
- [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau): schema-3 data shape and defaults. [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau): idempotent grant/settlement/recap/first-contact mutations.
- [Vendored ProfileStore](../../src/server-shared/Vendor/ProfileStore.luau): sessions and durable messages; [vendor notice](../../src/server-shared/Vendor/PROFILESTORE_NOTICE.md) and [license](../../src/server-shared/Vendor/PROFILESTORE_LICENSE.txt) record provenance.
- [ClassRules](../../src/shared/Modules/ClassRules.luau), [ClassStockRules](../../src/shared/Modules/ClassStockRules.luau), [TutorialRules](../../src/shared/Modules/TutorialRules.luau), and [RunSettlementRules](../../src/shared/Modules/RunSettlementRules.luau) normalize and validate their data domains. Related consumers: [RunSettlementSystem](RunSettlementSystem.md), [TutorialProgressSystem](TutorialProgressSystem.md), and [LobbyClassShopSystem](LobbyClassShopSystem.md).

## Remotes and data

[FoundationNetwork](../../src/shared/Modules/FoundationNetwork.luau) defines `ProfileSnapshot` and `SettingsRequest {action, revision, enabled, value}`. The [service](../../src/server-shared/Data/PlayerDataService.luau) validates and throttles settings requests; settings revisions are not used as mutation preconditions. Settings saves are debounced/retried. Profile snapshots and safe attributes expose readiness, currency/stats, and all five settings, with class attributes handled separately. The complete settings contract is below.

[ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau) includes `Currencies`, `Stats`, `Settings`, `Tutorial`, `Classes`, `ClassShop`, `Unlocks`, recent settlement/acknowledgement ledgers, and `PendingRunRecap`. [PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau) refuses newer schemas, kicks on failed loading/session loss, and uses a mock store in Studio. `SaveAndConfirm` subscribes to `OnAfterSave`, requests Save, and checks the marker against saved data. Durable settlement/first-contact messages are validated and processed through the same profile service; [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) prevents repeated grants/settlements while entries remain in their ledgers.

## Config

`FOUNDATION.PROFILE` in [FoundationConfig](../../src/shared/Config/FoundationConfig.luau): store/key/schema, ledger cap, load/readiness/save confirmation/retry timing, settings cooldown/debounce. `FOUNDATION.SETTINGS` is the single source for settings defaults and volume limits, also referenced by [HUDConfig.SETTINGS](../../src/shared/Config/HUDConfig.luau). `FOUNDATION.TUTORIAL` supplies tutorial versions/masks/grant ID/reward/receipt constants; class attributes/defaults come from [ClassConfig](../../src/shared/Config/ClassConfig.luau) through [GameConfig](../../src/shared/Config/GameConfig.luau). These are read by the [service](../../src/server-shared/Data/PlayerDataService.luau) and shared rule modules above.

## Settings saved (step 8)

The [approved spec](../specs/new-game-hud.md#settings-saved-data-datastore-change)
adds four fields without a schema bump. [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau)
stays at schema 3 and clones `FoundationConfig.SETTINGS.DEFAULTS` for each
profile. Reconciliation and [normalization](../../src/server-shared/Data/PlayerDataService.luau)
fill missing fields and repair stored data:

| Settings field | Default | Stored-data normalization |
|---|---|---|
| `ReducedHudMotion` | `false` | `== true`, unchanged |
| `MusicVolume` | `1` | Finite number clamped to 0..1; otherwise default |
| `SoundEffectsVolume` | `1` | Finite number clamped to 0..1; otherwise default |
| `PerformanceMode` | `false` | `== true` |
| `PerformanceModeChosen` | `false` | `== true`, or `true` when `PerformanceMode` is on (an "on" save was always the player's choice, and Reconcile fills old saves with `false`) |
| `CameraShake` | `true` | `~= false` |

Volumes remain fractional; the integer normalizer is not used for them.

`PerformanceModeChosen` records that the player has set Performance Mode
(added 2026-10-26, polish pass; human's choice in chat). The first
`SetPerformanceMode` request records the choice even when its value equals the
save, and the server publishes the flag as the `PerformanceModeChosen` player
attribute, before `PerformanceMode`, so a first "On" never flips off for a
moment (review, 2026-11-05). Until it is true, the client ignores the saved value and uses the
device default: on for touch-first devices (touch, no keyboard, not ten-foot),
off for PC and console (`FoundationConfig.SETTINGS.TOUCH_PERFORMANCE_MODE_DEFAULT`
and `OTHER_PERFORMANCE_MODE_DEFAULT`). The client reads the device once at load,
and its in-flight `SetPerformanceMode` request settles only once the flag is
true. Sources:
[PlayerDataService](../../src/server-shared/Data/PlayerDataService.luau),
[PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau),
[profile tests](../../tools/class-shop/profile-tests.luau),
[settings client tests](../../tools/hud/settings-client-tests.luau).
A touch player who chose "off" before the flag existed gets "on" once, until
they toggle again; their old choice can't be told apart from the default.
The [service](../../src/server-shared/Data/PlayerDataService.luau) writes
matching player attributes, including default values before profile
readiness. Both [game](../../src/server/Systems/PlayerDataSystem.luau) and
[lobby](../../src/lobby/server/Systems/PlayerDataSystem.luau) use this service.

These are the complete [ByteNet packet fields](../../src/shared/Modules/FoundationNetwork.luau):

```text
SettingsRequest {
  action: uint8, revision: uint16, enabled: bool, value: float32
}
ProfileSnapshot {
  revision: uint16, ready: bool, starDust: float64,
  runsPlayed: uint32, wins: uint32, bestDay: uint16,
  totalRescues: uint32, totalEnemyKills: uint32,
  reducedHudMotion: bool, musicVolume: float32,
  soundEffectsVolume: float32, performanceMode: bool, cameraShake: bool
}
SettingsAction {
  Sync = 1, SetReducedHudMotion = 2, SetMusicVolume = 3,
  SetSoundEffectsVolume = 4, SetPerformanceMode = 5, SetCameraShake = 6
}
```

The [request listener](../../src/server-shared/Data/PlayerDataService.luau)
requires a present sender parented to Players, a table request, and a finite
known numeric action. It enforces the existing 0.2-second per-player
cooldown. Toggle actions read a boolean `enabled`; volume actions read a
finite numeric `value` within 0..1 and reject NaN, infinities, wrong types,
missing values and out-of-range values without clamping. Mutations require
a loaded profile; unchanged values do not publish or schedule a save. Sync
can return the default not-ready snapshot. Accepted mutations publish
immediately; `revision` remains a client snapshot-ordering value rather than
a mutation precondition. Timing and limits come from
[FoundationConfig](../../src/shared/Config/FoundationConfig.luau).

The [save worker](../../src/server-shared/Data/PlayerDataService.luau)
captures `{ settings = table.freeze(table.clone(data.Settings)) }` after an
accepted mutation. `SaveAndConfirm` accepts this typed marker alongside
the existing string markers for other data domains. Confirmation compares
all five settings exactly, both in `OnAfterSave` and in the final
`LastSavedData` check, so matching only the most recent control cannot
confirm a stale mixed-settings save. The detached table retains fractional
values without string conversion. Each accepted mutation advances the
per-player save token; the configured two-second debounce and retry loop
continue only while that token, player presence and profile readiness are
current. The worker rechecks these after awaiting confirmation. Pending
setting names accumulate across superseded workers and are cleared only
after the current save confirms; `ProfileSettingsSaveRetry` logs their
sorted names once per worker through the existing `logSaveHealth` path.

[FoundationUIClient](../../src/shared/UI/Foundation/FoundationUIClient.luau)
starts [PlayerSettingsClient](../../src/shared/Modules/PlayerSettingsClient.luau)
in both places. Attribute changes and accepted profile snapshots reconcile
the local store. Committed changes, legacy reduced motion and Sync share a
queue that retains one mutation until a ready snapshot confirms its
float32-canonical volume or boolean value. Pending changes to the same
setting coalesce. Sync probes and retries using
`PROFILE.SETTINGS_RESPONSE_TIMEOUT_SECONDS` recover missing/no-op responses
and cooldown rejections; snapshot receipt starts the cooldown before the
next mutation. Sync/toggles carry `value = 0`. Active slider previews are
protected until release or cancellation; otherwise attribute values remain
authoritative even if packet and attribute delivery arrive in different
orders. The lobby loads the same
preferences without adding settings UI. Effects are deferred to step 9;
see [HUDController](HUDController.md#settings-saved-step-8).

Offline regression entry points are
[run-profile-tests.mjs](../../tools/class-shop/run-profile-tests.mjs),
[FoundationDataTests](../../src/server/Tests/FoundationDataTests.luau), and
[run-settings-client-tests.mjs](../../tools/hud/run-settings-client-tests.mjs),
alongside [run-panels-tests.mjs](../../tools/hud/run-panels-tests.mjs). Engine doubles
do not establish real datastore durability or cross-place replication.

The additive schema avoids newer-schema rejection on older servers, as
required by the [spec](../specs/new-game-hud.md#settings-saved-data-datastore-change).
The expanded [ByteNet layouts](../../src/shared/Modules/FoundationNetwork.luau)
still require matching client/server packet definitions within each place
build; schema compatibility does not provide wire compatibility. Update
both place builds for consistent settings support, and avoid mixing old
and new packet modules within a running session. (verify) Published-server
handoff between old/new builds and rejoin durability remain untested.

## Items & Aliens Index

The [approved spec](../specs/items-aliens-index.md#data-saved) (2026-11-03)
adds a top-level `Index` table without a schema bump, the same way
`Settings` was added:

- [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau)
  creates it with `IndexRules.CreateEmpty()`.
- `normalizeData` replaces it with `IndexRules.Normalize(data.Index)`, which
  drops bad stages, lowers a non-alien Defeated to Discovered, coerces `New`,
  drops a `RunId` longer than 96 bytes and resets a bad `Revision`. It keeps
  unknown ids.
- `UpdateIndex(player, mutator)` edits the live table and bumps `Revision`
  when the mutator reports a change. It never yields.
- `GetIndexRevision`, `GetIndexSaveMarker(revision)` and
  `HasSavedMarker(player, marker)` support the
  [IndexSystem](IndexSystem.md) save thread.
- The `IndexRevision:<n>` save marker confirms a save whose `Index.Revision`
  is at least `n`. A saved `Revision` above `IndexConfig.MAX_REVISION`
  (2^31 − 1) resets to 0.
- **Format changes need a `SchemaVersion` bump.** `Normalize` keeps only
  Stage 1/2, `New` and `RunId`, and both places are published separately. A
  server running this build would silently strip a new stage or field from a
  profile written by a newer one (the step-2 review, 2026-11-03).

Sources: [service](../../src/server-shared/Data/PlayerDataService.luau),
[rules](../../src/shared/Modules/IndexRules.luau).

## Data Tape Coins (2026-11-18)

- [TapeSystem](TapeSystem.md) pays each tape's Coins once per account with
  `GrantStarDustOnce(player, "Tape:<tapeId>", amount)`, so `Unlocks` gains one
  `Grant:Tape:<tapeId>` key per tape found (eight today). No schema change.
- `HasStarDustGrant(player, grantId)` is new: true or false for a loaded profile, nil otherwise.
  The caller uses it to tag the coin change only when Coins will move.
  [service](../../src/server-shared/Data/PlayerDataService.luau)
- The tape's Index entry is saved by the Index's forced save, which writes the whole profile, so
  the Coins and the grant key are saved with it.

## Known issues

- (verify) Production session locking, failed saves, schema migration, and durable message replay require published-server verification. The [Studio mock branch](../../src/server-shared/Data/PlayerDataService.luau) cannot establish production persistence.
- [ProfileMutationRules](../../src/server-shared/Data/ProfileMutationRules.luau) bounds settlement/recap acknowledgement history by the configured ledger cap; deduplication is not an unbounded lifetime run ledger. Confirm retention expectations before changing delivery behavior.

## Tutorial skip (2026-11-21)

- `PlayerDataService.ApplyTutorialSkip(player)` → `ProfileMutationRules.ApplyTutorialSkip(data,
  REWARD_GRANT_ID)`. It sets `Tutorial.Status = "Skipped"` and `RewardState` Granted when the grant
  marker exists, otherwise Forfeited, then republishes. It is idempotent.
- No schema change: an existing field and value, already handled by load normalization and the
  `"TutorialSkipped"` save marker ([skip-tutorial](../specs/skip-tutorial.md)).
- `FoundationDataTests` covers skips from NotStarted, Active and Completed; a paid reward is kept;
  lesson masks are untouched; First Contact after a skip pays nothing.
