--!strict

-- Pure rules for the lobby shop (docs/specs/lobby-shop.md): the saved `Shop`
-- table, what each product and code grants, today's deal, and the run-coin
-- multiplier from passes. No services; callers pass the time and the player's
-- policy, and own saving.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local UtcDay = require(ReplicatedStorage.Shared.Modules.UtcDay)

-- The buyer's saved "who is this gift for", written before the gift prompt opens.
export type PendingGift = {
	key: string,
	recipientUserId: number,
	createdAt: number,
}

-- A gift receipt tied to its recipient before the message is sent, so a retry
-- (even hours later, in another server) goes to the same player.
export type SendingGift = {
	key: string,
	recipientUserId: number,
}

-- An unseen "X gifted you" for the recipient's next lobby visit.
export type GiftNotice = {
	fromName: string,
	key: string,
	coins: number,
	lucky: number,
}

export type ShopData = {
	Revision: number,
	LuckyRerolls: number,
	StarterPackBought: boolean,
	DealDay: number,
	RedeemedCodes: { [string]: boolean },
	ReceiptIds: { string },
	PendingGift: PendingGift?,
	SendingGifts: { [string]: SendingGift },
	GiftIds: { string },
	GiftedPasses: { [string]: boolean },
	GiftNotices: { GiftNotice },
}

-- The ProfileStore message a gift travels in (docs/specs/lobby-shop-gifting.md).
export type GiftMessage = {
	kind: string,
	giftId: string,
	fromUserId: number,
	fromName: string,
	key: string,
}

-- What a gift turned into: coins and Lucky Rerolls, or a gifted pass.
export type GiftOutcome = {
	coins: number,
	lucky: number,
	passKey: string?,
}

export type GiftContext = {
	restricted: boolean,
	ownedPasses: { [string]: boolean },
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

local function bumpRevision(shop: ShopData)
	shop.Revision = if shop.Revision >= MAX_REVISION then 1 else shop.Revision + 1
end

function ShopRules.CreateDefault(): ShopData
	return {
		Revision = 0,
		LuckyRerolls = 0,
		StarterPackBought = false,
		DealDay = -1,
		RedeemedCodes = {},
		ReceiptIds = {},
		PendingGift = nil,
		SendingGifts = {},
		GiftIds = {},
		GiftedPasses = {},
		GiftNotices = {},
	}
end

local GIFT_KIND = "ShopGift"
-- Roblox user ids are positive integers below 2^53.
local MAX_USER_ID = 2 ^ 53

function ShopRules.IsGiftable(key: any): boolean
	return type(key) == "string" and ShopConfig.GIFT_PRODUCTS[key] ~= nil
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
	local pending = value.PendingGift
	if
		type(pending) == "table"
		and ShopRules.IsGiftable(pending.key)
		and isInteger(pending.recipientUserId, 1, MAX_USER_ID)
		and isInteger(pending.createdAt, 0, MAX_ASSET_ID)
	then
		shop.PendingGift = {
			key = pending.key,
			recipientUserId = pending.recipientUserId,
			createdAt = pending.createdAt,
		}
	end
	if type(value.SendingGifts) == "table" then
		local ids: { string } = {}
		for id, sending in value.SendingGifts do
			if
				validPurchaseId(id)
				and type(sending) == "table"
				and ShopRules.IsGiftable(sending.key)
				and isInteger(sending.recipientUserId, 1, MAX_USER_ID)
			then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		for index = 1, math.min(#ids, ShopConfig.GIFT.SENDING_MAX) do
			local sending = value.SendingGifts[ids[index]]
			shop.SendingGifts[ids[index]] = { key = sending.key, recipientUserId = sending.recipientUserId }
		end
	end
	if type(value.GiftIds) == "table" then
		for _, id in value.GiftIds do
			if validPurchaseId(id) then
				table.insert(shop.GiftIds, id)
			end
		end
		while #shop.GiftIds > ShopConfig.GIFT.HISTORY_MAX do
			table.remove(shop.GiftIds, 1)
		end
	end
	if type(value.GiftedPasses) == "table" then
		for key, owned in value.GiftedPasses do
			if owned == true and type(key) == "string" and ShopConfig.PASSES[key] ~= nil then
				shop.GiftedPasses[key] = true
			end
		end
	end
	if type(value.GiftNotices) == "table" then
		for _, notice in value.GiftNotices do
			if
				type(notice) == "table"
				and type(notice.fromName) == "string"
				and #notice.fromName <= ShopConfig.GIFT.MAX_NAME_BYTES
				and ShopRules.IsGiftable(notice.key)
				and isInteger(notice.coins, 0, ShopConfig.MAX_STAR_DUST)
				and isInteger(notice.lucky, 0, ShopConfig.MAX_LUCKY_REROLLS)
			then
				table.insert(shop.GiftNotices, {
					fromName = notice.fromName,
					key = notice.key,
					coins = notice.coins,
					lucky = notice.lucky,
				})
			end
		end
		while #shop.GiftNotices > ShopConfig.GIFT.NOTICES_MAX do
			table.remove(shop.GiftNotices, 1)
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

-- The giftable item for a "Gift: <item>" developer product id.
function ShopRules.FindGiftKey(productId: any): string?
	if not isInteger(productId, 1, MAX_ASSET_ID) then
		return nil
	end
	for key, id in ShopConfig.GIFT_PRODUCTS do
		if id == productId then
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

-- Adds coins and Lucky Rerolls earned outside a purchase (Daily Rewards), converted for
-- restricted regions, under the shop's ceilings. Returns what landed, or nil when the
-- profile has no currencies. One non-yielding change, like ApplyProduct.
function ShopRules.AddEarnedGrant(data: any, coins: number, lucky: number, restricted: boolean): Grant?
	if type(data) ~= "table" or type(data.Currencies) ~= "table" then
		return nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	local grant = addGrant(data, shop, ShopRules.ConvertGrant(coins, lucky, restricted))
	if grant.lucky > 0 then
		bumpRevision(shop)
	end
	data.Shop = shop
	return grant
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
	bumpRevision(shop)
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
	bumpRevision(shop)
	data.Shop = shop
	return "Granted", grant
end

-- Whether a player can receive this gift now. Reasons: "Ok", "Invalid",
-- "Owned" (the pass, bought or gifted), "HasStarter", "Restricted" (Lucky
-- Rerolls to a region that bans paid random items).
function ShopRules.CanReceiveGift(shop: ShopData, key: string, context: GiftContext): (boolean, string)
	if not ShopRules.IsGiftable(key) then
		return false, "Invalid"
	end
	if ShopConfig.PASSES[key] ~= nil then
		if context.ownedPasses[key] == true or shop.GiftedPasses[key] == true then
			return false, "Owned"
		end
		return true, "Ok"
	end
	local definition = ShopConfig.PRODUCTS[key]
	if definition == nil then
		return false, "Invalid"
	end
	if key == ShopConfig.STARTER_PACK and shop.StarterPackBought then
		return false, "HasStarter"
	end
	if definition.kind == "Lucky" and context.restricted then
		return false, "Restricted"
	end
	return true, "Ok"
end

-- Saves who the buyer's next gift of `key` is for. One per buyer: a new one
-- replaces the last.
function ShopRules.SetPendingGift(data: any, key: string, recipientUserId: number, now: number): boolean
	if
		type(data) ~= "table"
		or not ShopRules.IsGiftable(key)
		or not isInteger(recipientUserId, 1, MAX_USER_ID)
		or not isInteger(now, 0, MAX_ASSET_ID)
	then
		return false
	end
	local shop = ShopRules.Normalize(data.Shop)
	shop.PendingGift = { key = key, recipientUserId = recipientUserId, createdAt = now }
	bumpRevision(shop)
	data.Shop = shop
	return true
end

-- The recipient of the buyer's saved gift of `key`, or nil when there is none
-- or it has expired.
function ShopRules.GetPendingRecipient(shop: ShopData, key: string, now: number): number?
	local pending = shop.PendingGift
	if pending == nil or pending.key ~= key then
		return nil
	end
	local age = now - pending.createdAt
	if age < 0 or age > ShopConfig.GIFT.INTENT_SECONDS then
		return nil
	end
	return pending.recipientUserId
end

-- Clears the buyer's pending gift of `key` (its prompt closed without a purchase).
function ShopRules.ClearPendingGift(data: any, key: string): boolean
	if type(data) ~= "table" then
		return false
	end
	local shop = ShopRules.Normalize(data.Shop)
	if shop.PendingGift == nil or shop.PendingGift.key ~= key then
		return false
	end
	shop.PendingGift = nil
	bumpRevision(shop)
	data.Shop = shop
	return true
end

function ShopRules.GetSendingGift(shop: ShopData, purchaseId: string): SendingGift?
	return shop.SendingGifts[purchaseId]
end

-- Ties a gift receipt to its recipient and clears the matching pending gift.
-- The caller saves this before sending the message.
function ShopRules.BindGift(data: any, purchaseId: string, key: string, recipientUserId: number): boolean
	if
		type(data) ~= "table"
		or not validPurchaseId(purchaseId)
		or not ShopRules.IsGiftable(key)
		or not isInteger(recipientUserId, 1, MAX_USER_ID)
	then
		return false
	end
	local shop = ShopRules.Normalize(data.Shop)
	local count = 0
	for _ in shop.SendingGifts do
		count += 1
	end
	if shop.SendingGifts[purchaseId] == nil and count >= ShopConfig.GIFT.SENDING_MAX then
		return false
	end
	shop.SendingGifts[purchaseId] = { key = key, recipientUserId = recipientUserId }
	local pending = shop.PendingGift
	if pending ~= nil and pending.key == key and pending.recipientUserId == recipientUserId then
		shop.PendingGift = nil
	end
	bumpRevision(shop)
	data.Shop = shop
	return true
end

-- Save-marker check: the saved data ties this gift receipt to a recipient.
function ShopRules.SavedHasGiftBinding(savedShop: any, purchaseId: string): boolean
	if purchaseId == "" or type(savedShop) ~= "table" or type(savedShop.SendingGifts) ~= "table" then
		return false
	end
	local sending = ShopRules.Normalize({ SendingGifts = savedShop.SendingGifts }).SendingGifts[purchaseId]
	return sending ~= nil
end

function ShopRules.GetGiftIntentId(pending: PendingGift): string
	return `{pending.createdAt}:{pending.recipientUserId}:{pending.key}`
end

-- Save-marker check: the saved data holds this exact pending gift.
function ShopRules.SavedHasGiftIntent(savedShop: any, intentId: string): boolean
	if type(savedShop) ~= "table" or type(savedShop.PendingGift) ~= "table" then
		return false
	end
	local pending = ShopRules.Normalize({ PendingGift = savedShop.PendingGift }).PendingGift
	return pending ~= nil and ShopRules.GetGiftIntentId(pending) == intentId
end

-- Save-marker check: the saved data has applied this received gift.
function ShopRules.SavedHasGift(savedShop: any, giftId: string): boolean
	return giftId ~= ""
		and type(savedShop) == "table"
		and type(savedShop.GiftIds) == "table"
		and table.find(savedShop.GiftIds, giftId) ~= nil
end

function ShopRules.IsGiftMessage(message: any): boolean
	return type(message) == "table"
		and message.kind == GIFT_KIND
		and validPurchaseId(message.giftId)
		and isInteger(message.fromUserId, 1, MAX_USER_ID)
		and type(message.fromName) == "string"
		and #message.fromName <= ShopConfig.GIFT.MAX_NAME_BYTES
		and ShopRules.IsGiftable(message.key)
end

function ShopRules.CreateGiftMessage(giftId: string, fromUserId: number, fromName: string, key: string): GiftMessage
	return {
		kind = GIFT_KIND,
		giftId = giftId,
		fromUserId = fromUserId,
		fromName = string.sub(fromName, 1, ShopConfig.GIFT.MAX_NAME_BYTES),
		key = key,
	}
end

-- Gives one giftable item, by the receiver's rules. A Starter Pack or pass they
-- already have becomes its fallback coins, so the Robux aren't wasted.
-- `returned` is a gift that came back to its own buyer: its coin fallback is
-- the plain coin-pack rate, never the recipient's bonus value.
local function giveItem(data: any, shop: ShopData, key: string, context: GiftContext, returned: boolean): GiftOutcome
	local fallback = ShopConfig.GIFT.FALLBACK_COINS[key]
	local product = ShopConfig.PRODUCTS[key]
	if returned and product ~= nil then
		fallback = math.floor(product.basePrice * ShopConfig.GIFT.COINS_PER_ROBUX)
	end
	if ShopConfig.PASSES[key] ~= nil then
		if context.ownedPasses[key] == true or shop.GiftedPasses[key] == true then
			local landed = addGrant(data, shop, { coins = fallback or 0, lucky = 0 })
			return { coins = landed.coins, lucky = 0, passKey = nil }
		end
		shop.GiftedPasses[key] = true
		return { coins = 0, lucky = 0, passKey = key }
	end
	local definition = ShopConfig.PRODUCTS[key]
	if key == ShopConfig.STARTER_PACK then
		if shop.StarterPackBought then
			local landed = addGrant(data, shop, { coins = fallback or 0, lucky = 0 })
			return { coins = landed.coins, lucky = 0, passKey = nil }
		end
		shop.StarterPackBought = true
	end
	local landed = addGrant(data, shop, ShopRules.ConvertGrant(definition.coins, definition.lucky, context.restricted))
	return { coins = landed.coins, lucky = landed.lucky, passKey = nil }
end

-- Applies a received gift message to the recipient's profile data. Reasons:
-- "Applied", "AlreadyApplied" (a resent message), "Invalid", "NoProfile".
function ShopRules.ApplyGift(data: any, message: any, context: GiftContext): (boolean, string, GiftOutcome?)
	if not ShopRules.IsGiftMessage(message) then
		return false, "Invalid", nil
	end
	if type(data) ~= "table" or type(data.Currencies) ~= "table" then
		return false, "NoProfile", nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	if table.find(shop.GiftIds, message.giftId) ~= nil then
		return false, "AlreadyApplied", nil
	end
	local outcome = giveItem(data, shop, message.key, context, false)
	table.insert(shop.GiftIds, message.giftId)
	while #shop.GiftIds > ShopConfig.GIFT.HISTORY_MAX do
		table.remove(shop.GiftIds, 1)
	end
	table.insert(shop.GiftNotices, {
		fromName = message.fromName,
		key = message.key,
		coins = outcome.coins,
		lucky = outcome.lucky,
	})
	while #shop.GiftNotices > ShopConfig.GIFT.NOTICES_MAX do
		table.remove(shop.GiftNotices, 1)
	end
	bumpRevision(shop)
	data.Shop = shop
	return true, "Applied", outcome
end

local function recordReceipt(shop: ShopData, purchaseId: string)
	table.insert(shop.ReceiptIds, purchaseId)
	while #shop.ReceiptIds > ShopConfig.RECEIPT_HISTORY_MAX do
		table.remove(shop.ReceiptIds, 1)
	end
end

-- The buyer's side once the gift message is sent: records the receipt and
-- clears the matching pending gift.
function ShopRules.RecordGiftSent(data: any, purchaseId: string, key: string, recipientUserId: number): boolean
	if type(data) ~= "table" or not validPurchaseId(purchaseId) then
		return false
	end
	local shop = ShopRules.Normalize(data.Shop)
	if ShopRules.HasReceipt(shop, purchaseId) then
		return false
	end
	recordReceipt(shop, purchaseId)
	shop.SendingGifts[purchaseId] = nil
	local pending = shop.PendingGift
	if pending ~= nil and pending.key == key and pending.recipientUserId == recipientUserId then
		shop.PendingGift = nil
	end
	bumpRevision(shop)
	data.Shop = shop
	return true
end

-- A gift receipt with no saved recipient: the buyer paid, so the item is theirs.
-- Records the receipt; adds no "gifted you" notice.
function ShopRules.ReturnGift(
	data: any,
	purchaseId: string,
	key: string,
	context: GiftContext
): (boolean, string, GiftOutcome?)
	if type(data) ~= "table" or type(data.Currencies) ~= "table" then
		return false, "NoProfile", nil
	end
	if not validPurchaseId(purchaseId) then
		return false, "InvalidPurchaseId", nil
	end
	if not ShopRules.IsGiftable(key) then
		return false, "UnknownProduct", nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	if ShopRules.HasReceipt(shop, purchaseId) then
		return false, "AlreadyGranted", nil
	end
	local outcome = giveItem(data, shop, key, context, true)
	recordReceipt(shop, purchaseId)
	shop.SendingGifts[purchaseId] = nil
	if shop.PendingGift ~= nil and shop.PendingGift.key == key then
		shop.PendingGift = nil
	end
	bumpRevision(shop)
	data.Shop = shop
	return true, "Returned", outcome
end

-- Hands over and clears the unseen "X gifted you" notices.
function ShopRules.TakeGiftNotices(data: any): { GiftNotice }
	if type(data) ~= "table" then
		return {}
	end
	local shop = ShopRules.Normalize(data.Shop)
	if #shop.GiftNotices == 0 then
		return {}
	end
	local notices = shop.GiftNotices
	shop.GiftNotices = {}
	bumpRevision(shop)
	data.Shop = shop
	return notices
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
	bumpRevision(shop)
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
