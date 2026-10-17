# Run currency

## Purpose

Expose party-wide pending StarDust awards during an expedition, leaving durable balance changes to settlement. [RunCurrencySystem](../../src/server/Systems/RunCurrencySystem.luau) delegates award ownership to [RunSessionSystem](RunSessionSystem.md).

## Code

- [RunCurrencySystem](../../src/server/Systems/RunCurrencySystem.luau): priority 20; initializes missing/non-number `PendingStarDust` attributes, rejects nonpositive/NaN/infinite award amounts, exposes `AwardParty` and `GetPendingStarDust`.
- [RunSessionSystem.AwardPendingStarDust](../../src/server/Systems/RunSessionSystem.luau) credits connected participants, disconnected grace snapshots, and restoring snapshots once per user ID, so restoration cannot double-credit both snapshot and Player attribute.
- [RunSettlementSystem](RunSettlementSystem.md) converts the server's pending values into receipts; [PlayerDataSystem](PlayerDataSystem.md) applies persisted currency. See [FOUNDATION_GATE](../FOUNDATION_GATE.md) for release context.

## Remotes and data

No dedicated request packet or direct profile mutation in [RunCurrencySystem](../../src/server/Systems/RunCurrencySystem.luau). `PendingStarDust` and session snapshots are server-owned expedition data; [RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau) chooses eligible participant storage and returns the number credited. Durable StarDust is separate in [ProfileTemplate](../../src/server-shared/Data/ProfileTemplate.luau).

## Config

No direct `GameConfig` reads or reward amounts are defined in the [adapter](../../src/server/Systems/RunCurrencySystem.luau). Callers provide reward amounts; session/settlement configuration is documented in [RunSessionSystem](RunSessionSystem.md) and [RunSettlementSystem](RunSettlementSystem.md).

## Known issues

- (verify) Credits during disconnect/restoration and final departure need integrated gameplay checks. A pending attribute increase alone does not prove a durable balance increase; [RunSettlementSystem](../../src/server/Systems/RunSettlementSystem.luau) still must confirm its receipt.
