# TapeSystem

## Purpose

Data Tapes: a collection that carries across runs. The first supply cache a crew opens at a site
type in a run gives that site's tape to every connected crew member. A tape is an Index entry
with a short log from the earlier crew, and it pays Coins the first time an account finds it.
Built 2026-11-18 from the [exploration-content spec](../specs/exploration-content.md) (phase 1,
Data Tapes only). [TapeSystem.luau](../../src/server/Systems/TapeSystem.luau)

## Code

- Server: [TapeSystem.luau](../../src/server/Systems/TapeSystem.luau), priority 93. `Init` wires
  the real sources; `Bind(sources)` takes every event source and query as a function, like
  [RunAnalyticsSystem](RunAnalyticsSystem.md), so the tests run the real system with fakes.
- Shared: [TapeRules.luau](../../src/shared/Modules/TapeRules.luau) holds the pure rules: site
  type to tape, grant once per run, the reset, the once-only grant id, the analytics fields and
  config validation at load.
- Index: [IndexConfig](../../src/shared/Config/IndexConfig.luau) builds a fourth tab, `Tapes`,
  from the tape order, with the new entry kind `Tape`.
  [IndexRules](../../src/shared/Modules/IndexRules.luau) describes a tape: its title, the
  `DATA TAPE` type line, the range line from its site's reveal level, a "Found in a supply cache
  at ..." line, and the story text as the body. See [IndexSystem](IndexSystem.md).
- Client: [IndexNotificationController](../../src/client/Controllers/IndexNotificationController.luau)
  shows `HUDNotificationSources.TapeFound` for a tape entry.

## How it works

- **Instant grant, not a pickup,** like a blueprint ([BlueprintSystem](BlueprintSystem.md)): it
  listens to `LootCacheSystem.OnOpened(player, poiId)`. `TapeRules.Grant` returns the tape only
  the first time in a run, so a second cache at the same site type grants nothing, to anyone.
- **Crew-wide.** Every connected run participant at that moment gets it, alive or not, whoever
  opened the cache. Someone who joins the roster later gets the tapes found from then on.
- **Index entry.** `IndexSystem.Discover(player, tapeId, Discovered)` writes and saves it through
  the Index's own path, with the run id, so the results recap counts it with the other new
  entries (`IndexRules.CountForRun`).
- **Notice.** The Index's `IndexDiscovered` packet reaches each member whose Index gained the
  entry, and the client shows "Data Tape Found: <title> (+10 Coins)". A member who already had
  the tape sees nothing. It does not use
  [FieldNotice](../../src/server/Modules/FieldNotice.luau): that path holds one message, and the
  lander, drill site and rover wreck also grant a blueprint from the same cache.
- **Coins, once per account.** `PlayerDataService.GrantStarDustOnce(player, "Tape:<id>", 10)`
  pays straight into the saved balance and records `Unlocks["Grant:Tape:<id>"]` in the profile.
  - It does not use the run's pending Coins. A pending amount is added blindly when the run
    settles, so two runs that both found the tape before either settled would both pay.
  - The check and the payment are one step on the session-locked profile with no yield, so a
    later find, in any run, pays nothing, whatever order settlements arrive in.
  - The amount is flat: shop Coin multipliers apply to party awards, not to this.
  - The Coins are not part of the run's pending total, so the results screen does not list them.
  - The coin tracker is tagged `Gameplay` / `Tape` just before the grant, and only when the
    account is unpaid (`PlayerDataService.HasStarDustGrant`).
- **Per run.** The found set is cleared when the run state leaves Active.
- **Analytics.** `TapeFound` (`AnalyticsConfig.EVENTS`) is logged once per tape per run through
  `GameAnalytics.LogCustom`, against the opener if they are still in the crew, or else one crew
  member: value is the day; fields are the site type, the day band and the party size.

## Remotes and data

No new remote. Saved: the Index entry (existing `Index` table, no schema change: a tape is one
more entry id at stage 1) and the once-only grant key in `Unlocks`
([PlayerDataSystem](PlayerDataSystem.md)).

## Config

[TapeCatalog](../../src/shared/Config/TapeCatalog.luau), also `GameConfig.TAPES`: `COIN_REWARD`,
`GRANT_ID_PREFIX`, `MAX_TITLE_LENGTH` (20), `MAX_TEXT_LENGTH` (220), `EXCLUDED_SITE_TYPES`,
`ORDER` and, per tape, `siteType` (a `POICatalog` id), `siteName`, `title` and `text`. **All the
story text is in this one table.** Adding a tape (the Crashed Probe's is the ninth) is one id in
`ORDER` and one entry in `DEFINITIONS`. Load fails if an enabled site type has no tape and is not
in `EXCLUDED_SITE_TYPES`, if two tapes share a site type or a title, or if a title or text is
over its limit. The Index's own lines are `IndexConfig.COPY.TYPE_TAPE` and `TAPE_SOURCE`; the
notice is `HUDConfig.NOTIFICATIONS.COPY.INDEX_ENTRY_TAPE`.

## Tests

[TapeRulesTests](../../src/server/Tests/TapeRulesTests.luau) (363 checks, default rules run):
the config and its validation, once per run per site type, the Index entries and text, an old
save loading unchanged and a tape round-tripping through `Normalize`, the once-only Coins across
two unsettled runs with the real `ProfileMutationRules`, and the real `TapeSystem` bound to
fakes (crew-wide grant, a late joiner, a non-participant, a second cache, the next run, the
`TapeFound` call).

## Known issues

- (verify) Nothing here has run in Studio. Check with two clients that one cache gives both the
  tape and 10 Coins, that the notice shows beside a blueprint notice, that a second run pays
  nothing, and that the lobby Index shows the Tapes tab and the text on a phone. `OpenCache`
  ([StudioDebugHook](StudioDebugHook.md)) opens the nearest sealed cache through the real path.
- (verify) The text limit was worked out from `IndexConfig.UI.LAYOUT.PHONE`, not seen on a phone.
  The entry panel does not scroll.
- The notice's "+10 Coins" is written by the client from config. It is right whenever the Index
  entry and the grant are new together, which is every case the server can produce today.
- A tape card has no model or icon; its viewport is empty, like the Repair Hammer's.
- A member whose profile has not loaded when the cache opens misses that tape for the run.
- The story text is a draft for the human's edit. It names the earlier crew "Selene 11" and uses
  the rig names Scythe, Lancer and Brute, while the game shows "Sword Alien", "Rifle Alien" and
  "Brute Alien".

## The ninth tape (2026-11-18)

- **On since 2026-11-18.** `CRASHED_PROBE.ENABLED`
  ([CrashedProbeConfig](../../src/shared/Config/CrashedProbeConfig.luau)) is true, so the game has
  nine tapes and a 46-entry Index; in Studio, 2026-11-18 (seed 104729) `IndexStatus` showed
  `TapeCrashedProbe` saved after the Probe's cache was opened. With the flag false,
  [TapeCatalog](../../src/shared/Config/TapeCatalog.luau) drops the tape (eight tapes, 45 entries).
- `TapeCrashedProbe` ("Probe Report"), site type `CrashedProbe`, is first in story order: the
  Crashed Probe is the nearest site and comes into range at Shield Level 1. It is the log of
  the unmanned probe that first heard the signal from the basin, before Selene 11 came, so it
  is not a numbered Selene 11 log and the other eight keep their text and numbers. Draft for
  the human's edit, in [TapeCatalog](../../src/shared/Config/TapeCatalog.luau).
- With the Probe on, the lobby Index has 46 entries, nine of them tapes (`IndexRulesTests`),
  and the in-run notice for the first tape found is usually "Data Tape Found: Probe Report
  (+10 Coins)".
- Tests: `TapeRulesTests` (nine tapes; the "add a tape" case now adds a tenth) and the tape
  section of [CrashedProbeTests](../../src/server/Tests/CrashedProbeTests.luau).

## The phase-2 tapes (2026-11-20)

From [exploration-phase-2](../specs/exploration-phase-2.md#step-6-first-part-tapes-analytics-and-sound-slots-2026-11-20).
- **Two more tapes,** only with `ExplorationPhase2Config.SITES_ENABLED` (**false**): with the flag off
  [TapeCatalog](../../src/shared/Config/TapeCatalog.luau) drops them, as it drops the probe's tape
  with its flag. `EXCLUDED_SITE_TYPES` is now empty.
  - `TapeLavaTube` ("Air in the Rock"), at the Lava Tube's Expedition cache, level 3, after the drill
    site's tape.
  - `TapeAlienNest` ("The Nest"), at the Nest's Crimson cache (released when the core dies), level 4,
    after the ridge relay's tape.
- **Story:** both are "Selene 11, miner's note", not numbered logs, so logs 1–8 keep their numbers
  with the sites on or off. The tube's note (before Log 3, the first named alien) only says
  something with claws dug out of a rock, and points to the vent; the Nest's names the Burrowers,
  says they come from the mound and that breaking the core quiets the rocks, and leaves the aliens'
  red cores to Log 7. Draft text for the human's edit; review moved both away from spoiling the
  later logs.
- **Counts:** with the sites on there are eleven tapes and the Index has two more entries
  (`TapeRulesTests`, `IndexRulesTests`, `CrashedProbeTests`, `ExplorationSitesTests` are flag-aware).
- **Studio check** (both flags on for the check, seed 104729): `OpenCache` at each site's cache logged
  `TapeFound` with the site type (`LavaTube` on day 2, `AlienNest` on day 3).
