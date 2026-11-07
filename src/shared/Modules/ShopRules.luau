--!strict

-- Pure rules for the lobby shop (docs/specs/lobby-shop.md): the saved `Shop`
-- table, what each product and code grants, today's deal, and the run-coin
-- multiplier from passes. No services; callers pass the time and the player's
-- policy, and own saving.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local UtcDay = require(ReplicatedStorage.Shared.Modules.UtcDay)

export type ShopData = {
	Revision: number,
	LuckyRerolls: number,
	StarterPackBought: boolean,
	DealDay: number,
	RedeemedCodes: { [string]: boolean },
	ReceiptIds: { string },
}

export type Grant = {
	coins: number,
	lucky: number,
}

export type CodeDefinition = {
	code: string,
	coins: number?,
	lucky: number?,
	-- Unix seconds; the code stops working at this time.
	expiresAt: number?,
}

export type CodeResult = "Granted" | "AlreadyUsed" | "Expired" | "Invalid"

export type ApplyContext = {
	day: number,
	restricted: boolean,
	purchaseId: string,
}

export type CodeContext = {
	now: number,
	restricted: boolean,
}

local ShopRules = {}

local MAX_REVISION = 2 ^ 31
-- Roblox asset ids are integers below 2^53.
local MAX_ASSET_ID = 2 ^ 53

local function isInteger(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number" and value == value and value >= minimum and value <= maximum and value % 1 == 0
end

local function clampInteger(value: any, minimum: number, maximum: number, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

function ShopRules.CreateDefault(): ShopData
	return {
		Revision = 0,
		LuckyRerolls = 0,
		StarterPackBought = false,
		DealDay = -1,
		RedeemedCodes = {},
		ReceiptIds = {},
	}
end

-- Accepts only A-Z and 0-9 after trimming and upper-casing; nil otherwise.
function ShopRules.NormalizeCode(raw: any): string?
	if type(raw) ~= "string" or #raw > ShopConfig.CODE.MAX_INPUT_BYTES then
		return nil
	end
	local code = string.upper((string.gsub(raw, "^%s+", ""):gsub("%s+$", "")))
	if #code == 0 or #code > ShopConfig.CODE.MAX_LENGTH or string.find(code, "[^A-Z0-9]") ~= nil then
		return nil
	end
	return code
end

local function validPurchaseId(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= ShopConfig.MAX_PURCHASE_ID_BYTES
end

-- Cleans a loaded `Shop` table. Unknown keys are dropped; bad values fall back
-- to the default, and lists are cut to their limits.
function ShopRules.Normalize(value: any): ShopData
	local shop = ShopRules.CreateDefault()
	if type(value) ~= "table" then
		return shop
	end
	shop.Revision = if isInteger(value.Revision, 0, MAX_REVISION) then value.Revision else 0
	shop.LuckyRerolls = clampInteger(value.LuckyRerolls, 0, ShopConfig.MAX_LUCKY_REROLLS, 0)
	shop.StarterPackBought = value.StarterPackBought == true
	shop.DealDay = if isInteger(value.DealDay, -1, MAX_REVISION) then value.DealDay else -1
	if type(value.RedeemedCodes) == "table" then
		-- Never drop a used code, or it could be redeemed again. RedeemCode stops
		-- new codes at MAX_REDEEMED_CODES instead.
		for code, used in value.RedeemedCodes do
			if used == true and ShopRules.NormalizeCode(code) == code then
				shop.RedeemedCodes[code] = true
			end
		end
	end
	if type(value.ReceiptIds) == "table" then
		for _, id in value.ReceiptIds do
			if validPurchaseId(id) then
				table.insert(shop.ReceiptIds, id)
			end
		end
		while #shop.ReceiptIds > ShopConfig.RECEIPT_HISTORY_MAX do
			table.remove(shop.ReceiptIds, 1)
		end
	end
	return shop
end

function ShopRules.GetDay(now: number): number
	return UtcDay.GetDay(now)
end

function ShopRules.GetNextResetAt(now: number): number
	return UtcDay.GetNextResetAt(now)
end

function ShopRules.GetDealKey(day: number): string
	local pool = ShopConfig.DEAL_POOL
	return pool[(day % #pool) + 1]
end

function ShopRules.IsDealBought(shop: ShopData, day: number): boolean
	return shop.DealDay == day
end

-- The product key for a Roblox developer product id. Id 0 means "not created
-- yet" and never matches.
function ShopRules.FindProductKey(productId: any): string?
	if not isInteger(productId, 1, MAX_ASSET_ID) then
		return nil
	end
	for key, definition in ShopConfig.PRODUCTS do
		if definition.productId == productId then
			return key
		end
	end
	return nil
end

-- Where paid random items are banned, Lucky Rerolls become coins.
function ShopRules.ConvertGrant(coins: number, lucky: number, restricted: boolean): Grant
	if restricted then
		return { coins = coins + lucky * ShopConfig.LUCKY_COIN_VALUE, lucky = 0 }
	end
	return { coins = coins, lucky = lucky }
end

function ShopRules.GetProductGrant(key: string, restricted: boolean): Grant?
	local definition = ShopConfig.PRODUCTS[key]
	if definition == nil then
		return nil
	end
	return ShopRules.ConvertGrant(definition.coins, definition.lucky, restricted)
end

function ShopRules.HasReceipt(shop: ShopData, purchaseId: string): boolean
	return table.find(shop.ReceiptIds, purchaseId) ~= nil
end

-- Save-marker checks against a profile's LastSavedData.Shop (any shape).
function ShopRules.SavedHasReceipt(savedShop: any, purchaseId: string): boolean
	return purchaseId ~= ""
		and type(savedShop) == "table"
		and type(savedShop.ReceiptIds) == "table"
		and table.find(savedShop.ReceiptIds, purchaseId) ~= nil
end

function ShopRules.SavedHasCode(savedShop: any, code: string): boolean
	return code ~= ""
		and type(savedShop) == "table"
		and type(savedShop.RedeemedCodes) == "table"
		and savedShop.RedeemedCodes[code] == true
end

-- Adds a grant and returns what actually landed: the ceilings can cut it.
local function addGrant(data: any, shop: ShopData, grant: Grant): Grant
	local balance = clampInteger(data.Currencies.StarDust, 0, ShopConfig.MAX_STAR_DUST, 0)
	local coins = math.min(ShopConfig.MAX_STAR_DUST, balance + grant.coins)
	local lucky = math.min(ShopConfig.MAX_LUCKY_REROLLS, shop.LuckyRerolls + grant.lucky)
	local applied = { coins = coins - balance, lucky = lucky - shop.LuckyRerolls }
	data.Currencies.StarDust = coins
	shop.LuckyRerolls = lucky
	return applied
end

local function bump(shop: ShopData)
	shop.Revision = if shop.Revision >= MAX_REVISION then 1 else shop.Revision + 1
end

-- Grants a purchased product into profile data (`data.Currencies`, `data.Shop`)
-- and records the receipt. Returns whether it changed anything, a reason
-- ("Applied" or why not), and what actually landed.
-- Buying the Starter Pack again or today's deal twice still grants: the player
-- paid, and the shop hides those buttons, so it only comes from a race.
function ShopRules.ApplyProduct(data: any, key: string, context: ApplyContext): (boolean, string, Grant?)
	if type(data) ~= "table" or type(data.Currencies) ~= "table" then
		return false, "NoProfile", nil
	end
	if not validPurchaseId(context.purchaseId) then
		return false, "InvalidPurchaseId", nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	if ShopRules.HasReceipt(shop, context.purchaseId) then
		return false, "AlreadyGranted", nil
	end
	local definition = ShopConfig.PRODUCTS[key]
	if definition == nil then
		return false, "UnknownProduct", nil
	end
	local grant = addGrant(data, shop, ShopRules.ConvertGrant(definition.coins, definition.lucky, context.restricted))
	if key == ShopConfig.STARTER_PACK then
		shop.StarterPackBought = true
	elseif definition.kind == "Deal" and key == ShopRules.GetDealKey(context.day) then
		shop.DealDay = context.day
	end
	table.insert(shop.ReceiptIds, context.purchaseId)
	while #shop.ReceiptIds > ShopConfig.RECEIPT_HISTORY_MAX do
		table.remove(shop.ReceiptIds, 1)
	end
	bump(shop)
	data.Shop = shop
	return true, "Applied", grant
end

-- Redeems a code that NormalizeCode already cleaned. `definition` is the
-- server-only entry for that code, or nil when no such code exists.
function ShopRules.RedeemCode(
	data: any,
	code: string,
	definition: CodeDefinition?,
	context: CodeContext
): (CodeResult, Grant?)
	if ShopRules.NormalizeCode(code) ~= code or definition == nil or definition.code ~= code then
		return "Invalid", nil
	end
	if type(data) ~= "table" or type(data.Currencies) ~= "table" then
		return "Invalid", nil
	end
	-- A typo in the code list must not write a negative, fractional or NaN balance.
	local coins, lucky = definition.coins or 0, definition.lucky or 0
	if not isInteger(coins, 0, ShopConfig.MAX_STAR_DUST) or not isInteger(lucky, 0, ShopConfig.MAX_LUCKY_REROLLS) then
		return "Invalid", nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	if shop.RedeemedCodes[code] then
		return "AlreadyUsed", nil
	end
	if definition.expiresAt ~= nil and context.now >= definition.expiresAt then
		return "Expired", nil
	end
	local used = 0
	for _ in shop.RedeemedCodes do
		used += 1
	end
	if used >= ShopConfig.MAX_REDEEMED_CODES then
		return "Invalid", nil
	end
	local grant = addGrant(data, shop, ShopRules.ConvertGrant(coins, lucky, context.restricted))
	shop.RedeemedCodes[code] = true
	bump(shop)
	data.Shop = shop
	return "Granted", grant
end

-- Spends one Lucky Reroll. The class shop calls it inside the same profile
-- mutation as the roll, so both save together. Refused where paid random items
-- are banned.
function ShopRules.SpendLuckyReroll(data: any, restricted: boolean): boolean
	if type(data) ~= "table" or restricted then
		return false
	end
	local shop = ShopRules.Normalize(data.Shop)
	if shop.LuckyRerolls < 1 then
		return false
	end
	shop.LuckyRerolls -= 1
	bump(shop)
	data.Shop = shop
	return true
end

-- The run-coin multiplier from the passes a player owns, e.g. 2.2 for 2x
-- Coins and VIP together.
function ShopRules.GetCoinMultiplier(ownedPasses: { [string]: boolean }): number
	local multiplier = 1
	for key, owned in ownedPasses do
		local definition = ShopConfig.PASSES[key]
		if owned and definition ~= nil and definition.coinMultiplier ~= nil then
			multiplier *= definition.coinMultiplier
		end
	end
	return multiplier
end

-- Applied to each award and rounded down: a 25-coin rescue pays 25, 27, 50 or 55.
function ShopRules.ApplyCoinMultiplier(amount: number, multiplier: number): number
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return 0
	end
	if type(multiplier) ~= "number" or multiplier ~= multiplier or multiplier <= 1 or multiplier == math.huge then
		-- No pass: the award is paid as is, fractions included.
		return amount
	end
	-- The small epsilon keeps 25 * 2.2 (55.000000000000007) from flooring wrong
	-- the other way when float error lands just under a whole number.
	return math.floor(amount * multiplier + 1e-6)
end

function ShopRules.GetExtraBraceletSlots(ownedPasses: { [string]: boolean }): number
	local extra = 0
	for key, owned in ownedPasses do
		local definition = ShopConfig.PASSES[key]
		if owned and definition ~= nil and definition.extraBraceletSlots ~= nil then
			extra += definition.extraBraceletSlots
		end
	end
	return extra
end

return table.freeze(ShopRules)
