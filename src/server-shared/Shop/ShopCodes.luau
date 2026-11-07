--!strict

-- Promo codes for the lobby shop's Codes page (docs/specs/lobby-shop.md
-- "Codes"). Server-only on purpose: ServerScriptService never replicates, so
-- exploiters can't read a code before it's announced. That's why this list
-- isn't in src/shared/Config with the other tunables.
--
-- Keys and `code` are the normalized form: A-Z and 0-9 only, at most 24
-- characters (ShopRules.NormalizeCode). `expiresAt` is Unix seconds (UTC).
-- The launch codes are placeholders until the human picks the real ones.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

local CODES: { [string]: ShopRules.CodeDefinition } = {
	RELEASE = table.freeze({ code = "RELEASE", coins = 150 }),
	MOON = table.freeze({ code = "MOON", lucky = 1 }),
}

return table.freeze(CODES)
