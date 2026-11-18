# FieldItemSystem

## Purpose

Flare, Med Gel and Scanner: three craftable items a player Uses in the field. Built 2026-11-17
from the [exploration-content spec](../specs/exploration-content.md) (phase 1, recipes only).
[FieldItemSystem.luau](../../src/server/Systems/FieldItemSystem.luau)

## Item model

All three are `WORLD_ITEMS.DEFINITIONS` entries, the same kind of item as the Rifle Battery:
physical, carried by hand, storable in the bracelet, never in the hotbar. This path needed no new
concept, button or remote. A player picks one up (or drops it from the bracelet) and presses the
primary action, which reads **Use** while it is carried; on a keyboard, E also uses a Med Gel or
Scanner lying on the ground. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau),
[InteractionController](../../src/client/Controllers/InteractionController.luau).

## Code

- Server: [FieldItemSystem.luau](../../src/server/Systems/FieldItemSystem.luau), priority 47,
  registered with `WorldItemSystem.RegisterFieldItemHandler`.
- Shared: [FieldItemRules.luau](../../src/shared/Modules/FieldItemRules.luau) (pure rules and
  config validation); [FieldNotice](../../src/server/Modules/FieldNotice.luau) (notices).
- Client: `InteractionController._requestUseFieldItem`; the Scanner's marker is in
  [RaidGuidanceController](../../src/client/Controllers/RaidGuidanceController.luau).

## Remotes and validation

No new remote. The client sends the existing `WorldItemRequest` with `action = Use`, the item,
its revision, and for a Flare an aim point in the packet's `position` field.
`WorldItemSystem.CanUseNearbyWorldItem` checks the sender may act, the item's type and revision,
that they own it or nobody does, and that it is in their hands or loose within grab distance. The
item is spent only after every check passes.

- **Flare.** Must be carried by the thrower. `FieldItemRules.ResolveFlareThrow` refuses a missing,
  NaN, infinite or zero aim, a throw inside `THROW_COOLDOWN_SECONDS` and more than
  `MAX_ALIVE_PER_PLAYER` burning flares; it returns a unit direction and a distance clamped to
  `MAX_RANGE_STUDS`. The server then casts a ray along it (a wall stops the flare short) and a ray
  down to the ground, creates one anchored Neon part with a PointLight, moves it with a single
  tween, and on landing calls `EnemySystem.StunInRadius` (12 studs, 2 s). The part is destroyed
  after `LIFETIME_SECONDS` (40 s) or when the run ends.
- **Med Gel.** Refused at full health or while another gel is healing, without spending it.
  Heals `HEAL_AMOUNT` (50) over `DURATION_SECONDS` (5) in `TICK_SECONDS` steps, never above the
  maximum. Death ends it and the rest is lost. One low-rate loop drives every heal.
- **Scanner.** Reusable: Use does not spend it. `COOLDOWN_SECONDS` (30) per player. It picks the
  nearest of `LootCacheSystem.GetSealedPositions()` and `RescueSystem.GetStrandedPositions()`,
  sends a notice with the distance, and sets `ScannerPingPosition`, `ScannerPingKind` and
  `ScannerPingExpiresAt` on the player. With nothing left it says so and costs no cooldown.

## What the stun does

`EnemySystem.StunInRadius` is the hit reaction's control lock without the shove
([EnemySystem](EnemySystem.md#flare-stun-2026-11-17)). Every living alien in range, of any type,
has its attack cancelled and stands in the `Staggered` state, unable to move or attack, for the
whole 2 s. A latched Sapper lets go, so its fuel drain stops; it latches again afterwards if it
is still at the generator.

## Config

[GameConfig](../../src/shared/Config/GameConfig.luau) `FIELD_ITEMS` (`NOTICE`, `FLARE`,
`MED_GEL`, `SCANNER`), `WORLD_ITEMS.DEFINITIONS` and `INFO.DESCRIPTIONS` for the three items,
`CRAFTING.RECIPES`.

## Tests

[FieldItemRulesTests](../../src/server/Tests/FieldItemRulesTests.luau) (154 checks, default rules
run). The touch dispatch for a carried field item is in
[run-crafting-action-tests](../../tools/bug-reports/run-crafting-action-tests.mjs).

## Presentation (2026-11-18)

[FieldItemPresentationController](../../src/client/Controllers/FieldItemPresentationController.luau),
from replicated state only ([brief](../assets/field-items.md)):
- **Flare:** on a part appearing in `Workspace.Runtime.Flares`, the `flare_throw` cue and the
  `FlareFX.Flight` trail; on `FlareLanded`, the flight phase is retired and `FlareFX.Burn` plus the
  `flare_burn` loop go on the part (they go with it when the server destroys it).
- **Med Gel:** while a player's `MedGelHealing` is true, `MedGelHealFX` on their root part and the
  `medgel_heal` cue at the start.
- **Scanner:** the `scanner_ping` cue when the local player's `ScannerPingExpiresAt` moves to a
  future time.
- Config: `FIELD_ITEMS.PRESENTATION`; cue and loop IDs in `SoundCueConfig` are blank until the
  human picks and uploads takes. Effect templates are built in the place
  ([build script](../../assets/vfx/FieldItemFX/build_field_item_fx.luau)).

## Known issues

- (verify) Nothing here has run in Studio: the Use button on a phone, the throw's feel and
  landing, the stun on each alien, the heal, the Scanner marker and its notice.
- The Flare flies in a straight line to its landing point, as a Neon block; the trail, burn and
  sounds are client effects (above), not seen in a playtest yet (verify). The client throws
  straight ahead of the camera at full range; there is no aiming.
- Models and icons are installed (2026-11-18, [brief](../assets/field-items.md#installed-2026-11-18)):
  `ItemModelFactory` builds all three from their templates in Edit mode with no warning; not yet
  seen in a Play (verify), including how they settle on the ground as physics items.
- A Scanner passed between players gives each their own cooldown.
