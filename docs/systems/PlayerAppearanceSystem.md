# PlayerAppearanceSystem

## Purpose

Adapts a player's supported face and helmet-fitting hair onto the authored astronaut character, retaining the authored appearance when lookup, geometry or attachment validation fails.

**Off since 2026-11-05** (`PLAYER_APPEARANCE.ADAPT_PLAYER_FACES = false`). Every player keeps the authored look: the dark `NinjaMaskOfShadows` face cover behind the green visor, plus the comms cap. `setupPlayer` only sets the fallback reason to `Disabled`, so no avatar lookup or preview runs.

Why: with a player's own face showing, the visor glass (green, transparency 0.8) read as missing. When the face cover came off but the cap stayed, the cap's black `ForeheadBand` sat just above the eyes and read as eyebrows. That happens on the face-only path, for an avatar with no hair. The human chose the dark visor for everyone (chat, 2026-11-05), after Studio close-ups of the three looks: default, face only, and face with hair. Turning the switch back on restores the old behaviour, including both of those problems. [Implementation](../../src/server/Systems/PlayerAppearanceSystem.luau). Related: [life/character loading](PlayerLifeSystem.md), [design](../DESIGN.md).

## Code

- [PlayerAppearanceSystem.luau](../../src/server/Systems/PlayerAppearanceSystem.luau) fetches the user's HumanoidDescription, generates a preview, extracts a classic face or supported dynamic head plus hair, then applies cached templates to the current character.
- The authored fit contract is `StarterPlayer.StarterCharacter.Head` with the configured CommunicationsCap/HairFitBounds descendants. Preview hair must fit that volume and pass count/part-count checks; head size/transparency are bounded. Detached templates have scripts and generated joints/constraints removed and physical parts normalized before use. [Resolver and sanitization](../../src/server/Systems/PlayerAppearanceSystem.luau).
- Successful hair attachment is checked again after a delay before the face cover and cap are removed. Failure removes applied hair and restores the authored face cover; characters with no hair follow a separate face-only success path. [Application/finalization](../../src/server/Systems/PlayerAppearanceSystem.luau).

## Remotes and data

No appearance request packet or datastore is registered. Appearance templates are cached per connected player and destroyed on departure. Player attributes `UsingDefaultAstronautAppearance` and `AstronautAppearanceFallbackReason` report resolution/fallback state; character `PlayerAppearanceApplicationStarted` prevents duplicate application, with `UsesPlayerDynamicFace` and `AstronautPlayerHair` marking applied assets. [State and lifecycle](../../src/server/Systems/PlayerAppearanceSystem.luau).

## Config

Direct reads are [GameConfig.PLAYER_APPEARANCE](../../src/shared/Config/GameConfig.luau): `FACE_COVER_NAME`, `COMMUNICATIONS_CAP_NAME`, `HAIR_FIT_BOUNDS_NAME`, preview position/settle time, attachment verification delay, minimum/maximum head size, maximum head transparency, hair accessory/BasePart limits, bounds margin and layered-hair allowance. [Consumer](../../src/server/Systems/PlayerAppearanceSystem.luau).

## Known issues

- (verify) Validate current authored helmet bounds, classic/dynamic heads, layered hair, bald avatars, oversized hair and asset/API failures. Resolver fallbacks are explicit in code; this note does not establish visual acceptance for the avatar catalog. [Resolver](../../src/server/Systems/PlayerAppearanceSystem.luau).
- (verify) Check appearance application when character readiness and asynchronous avatar lookup arrive in either order, including a recovery replacement character. [Setup/application](../../src/server/Systems/PlayerAppearanceSystem.luau), [character loading](../../src/server/Systems/PlayerLifeSystem.luau).
