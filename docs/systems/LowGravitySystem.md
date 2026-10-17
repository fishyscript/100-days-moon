# LowGravitySystem

## Purpose

Applies lunar acceleration and reduced jump launch outside the active shield while restoring normal character gravity/jump behavior inside it. It changes each character assembly with a `VectorForce`; it does not rewrite `Workspace.Gravity`. [Implementation](../../src/server/Systems/LowGravitySystem.luau). Related: [player animation](PlayerAnimationController.md), [game design](../DESIGN.md).

## Code

- [LowGravitySystem.luau](../../src/server/Systems/LowGravitySystem.luau) creates `MoonGravityAttachment` and `MoonGravityForce` on the character root, tracks character replacement/removal, and updates all tracked characters on a timed loop.
- [PlayerMovementRules.luau](../../src/shared/Modules/PlayerMovementRules.luau) calculates jump power/height from captured baselines. Shield membership comes from [ShieldGenerator.luau](../../src/server/Systems/ShieldGenerator.luau).

## Remotes and data

There is no low-gravity request packet or datastore. Server memory holds character references, force/attachment instances and captured jump baselines. Outside the shield, upward force is `assemblyMass * Workspace.Gravity * (1 - MOON_GRAVITY_SCALE)`; inside, the force is disabled and both jump properties restore. Death/invalid roots disable the force, and cleanup destroys its instances. [State and lifecycle](../../src/server/Systems/LowGravitySystem.luau).

## Config

The system directly reads `GameConfig.LOW_GRAVITY.MOON_GRAVITY_SCALE` (0.3), `OUTSIDE_SHIELD_JUMP_POWER_SCALE` (0.72), `OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE` (0.52), and `UPDATE_INTERVAL_SECONDS` (0.05). Scales are validated between zero and one and the interval must be positive. [Definitions](../../src/shared/Config/GameConfig.luau), [consumer](../../src/server/Systems/LowGravitySystem.luau).

## Known issues

- (verify) Test both Humanoid jump modes across a powered shield boundary, shield power loss, character replacement and changed assembly mass. Source inspection establishes the calculation and restoration path, not the resulting jump feel. [Implementation](../../src/server/Systems/LowGravitySystem.luau).
