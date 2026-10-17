# Lobby roster, best-day tag, and class balance — October 8, 2026

Implemented on `codex/lobby-roster-balance-20261008` in the existing connected
checkout. Prior unrelated working-tree changes were preserved. Nothing was
committed, pushed, or published.

## Implementation

- `LobbyPlayerListController` owns normalized server roster state, request
  pending state, disband confirmation, and class-shop suppression.
- `LobbyRosterRules` owns username formatting and local action eligibility.
- `LobbyPlayerListView` clones the authored row, resolves display names and
  cached headshots, and lays out the safe-area roster, scrolling, and popover.
  Existing party packets and server permission checks are unchanged.
- `LobbyBestDayTagController` clones the disabled authored template from
  `ReplicatedStorage.LobbyUITemplates` and updates only its number label.
- Rescue awards and their feedback now say 25 StarDust. Paid classes cost
  750/900; Astronaut and the 50-StarDust tutorial reward are unchanged.
  No profile migration, balance reset, or pending-reward recalculation was added.

Original and integrated native UI recovery snapshots are under
[`assets/ui/lobby-authored-2026-10-08`](../assets/ui/lobby-authored-2026-10-08/README.md).
Comparing the original snapshot against the integrated Studio instances passed
159 appearance-property checks. The snapshots contain no scripts.

## Verified

- Both Rojo places built successfully and their configured reward/prices were
  inspected in Studio after synchronization. Lobby edit mode retains one hidden
  template row, the disabled replacement UI, and the relocated disabled tag.
- StyLua checks and `git diff --check` passed. Scoped Luau analysis found no
  errors in the changed lobby modules; existing `DecorCatalog` type errors
  still prevent a clean dependency-wide type check.
- 67 lobby checks passed in Play: 10 roster rules, 36 authored-view checks,
  6 tag-format cases, and 15 class-shop-view cases. These cover six rows, server
  order, display names, username boundaries, leader badges, thumbnail failure
  and delayed completion, departures, inactive/locked states, and shop suppression.
- Real single-player party creation, row opening, disband arming, confirmation
  expiry, second-click disband, outside dismissal, and foreign-target rejection
  passed. The live roster hid/restored when the class-menu attribute changed.
- Desktop and iPhone 17 Pro landscape/portrait layouts were inspected with six
  fixture members and the popover open. Row height stayed at least 44 pixels;
  landscape scrolling exposed the final row. Touch-emulated kick and self-leave
  reached the expected callbacks. Portrait automation required explicit input
  coordinates including the top inset; the instance-path helper omitted it.
- Day-tag values 0 and 100 passed. After an actual character respawn, exactly
  one authored tag remained, showing the replicated saved value. Temporary
  client-only attribute edits were restored.
- Existing class/routing/controller/ability rule suites passed 91 cases.
  The storage/scheduler fixture passed 22 profile/purchase cases with the new
  prices, including exact funds, insufficient funds, duplicate requests, save
  retry, equipped-class preservation, and restored ownership.
- Settlement fixtures passed 100 foundation-data cases and 9 receipt cases.
  Nine cases exercising the unchanged server party handler rejected outsider,
  nonleader, malformed, and teleport-locked actions and allowed kick/leave/disband.
  Four pending-credit cases added exactly 25 while retaining old pending values
  and avoiding duplicate credit during restoration.

## Evidence limits

The six-member layout and most permission/settlement cases used fixtures; this
was not a six-client multiplayer session or a real datastore purchase/rescue.
The 2.5–3 hour unlock estimate remains provisional. No live place was published.

One Play session logged a ByteNet `read:41` missing-packet-reader error. It did
not recur in two subsequent fresh Play sessions, including the final UI suite.
No networking or vendored-package change was made based on that isolated result.
The final Play output showed normal initialization and no game-script errors.

Builds and detailed local fixture outputs are under
`tmp/lobby-roster-20261008`. Rojo's preservation mappings retain authored Studio
descendants; the source-only builds do not replace a full saved authored place.
