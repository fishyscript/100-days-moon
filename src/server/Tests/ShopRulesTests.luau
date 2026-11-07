--!strict

-- Offline tests for the lobby shop rules (docs/specs/lobby-shop.md "Tests").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

export type TestReport = {
	casesTested: number,
}

local ShopRulesTests = {}

local casesTested = 0

local function expect(condition: boolean, label: string)
	casesTested += 1
	if not condition then
		error(`[ShopRulesTests] {label}`, 2)
	end
end

local function expectEqual(actual: any, expected: any, label: string)
	casesTested += 1
	if actual ~= expected then
		error(`[ShopRulesTests] {label}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

local function profile(balance: number?): any
	return { Currencies = { StarDust = balance or 0 }, Shop = ShopRules.CreateDefault() }
end

local function count(map: { [any]: any }): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end

local function testCatalog()
	expectEqual(count(ShopConfig.PRODUCTS), 13, "product count")
	expectEqual(count(ShopConfig.PASSES), 3, "pass count")
	expectEqual(#ShopConfig.TABS, 5, "tab count")
	local seenIds: { [number]: string } = {}
	for key, definition in ShopConfig.PRODUCTS do
		expect(definition.coins >= 0 and definition.lucky >= 0, key .. " has no negative contents")
		expect(definition.coins + definition.lucky > 0, key .. " grants something")
		expect(definition.basePrice > 0, key .. " has a base price")
		if definition.productId ~= 0 then
			expect(seenIds[definition.productId] == nil, key .. " has a unique product id")
			seenIds[definition.productId] = key
		end
	end
	local seenPassIds: { [number]: string } = {}
	for key, definition in ShopConfig.PASSES do
		expect(definition.attribute ~= "" and definition.basePrice > 0, key .. " is complete")
		if definition.passId ~= 0 then
			expect(seenPassIds[definition.passId] == nil, key .. " has a unique pass id")
			seenPassIds[definition.passId] = key
		end
	end
	local pool = ShopConfig.DEAL_POOL
	expect(
		#pool == 4
			and pool[1] == "DealCoinsSmall"
			and pool[2] == "DealLucky"
			and pool[3] == "DealCoinsLarge"
			and pool[4] == "DealMixed",
		"deal pool order"
	)
	expectEqual(ShopConfig.PRODUCTS[ShopConfig.STARTER_PACK].kind, "Starter", "starter kind")
	for _, key in ShopConfig.DEAL_POOL do
		expectEqual(ShopConfig.PRODUCTS[key].kind, "Deal", key .. " is a deal")
		expect(ShopConfig.PRODUCTS[key].compareText ~= nil, key .. " has a comparison line")
	end
	for _, key in ShopConfig.COIN_PACKS do
		expectEqual(ShopConfig.PRODUCTS[key].kind, "Coins", key .. " is a coin pack")
	end
	for _, key in ShopConfig.LUCKY_PACKS do
		expectEqual(ShopConfig.PRODUCTS[key].kind, "Lucky", key .. " is a Lucky pack")
	end
	for _, key in ShopConfig.PASS_ORDER do
		expect(ShopConfig.PASSES[key] ~= nil, key .. " is a pass")
	end
	-- Approved prices and contents (chat, 2026-11-07).
	local expected: { [string]: { number } } = {
		StarterPack = { 750, 3, 99 },
		DealCoinsSmall = { 300, 0, 49 },
		DealLucky = { 0, 5, 99 },
		DealCoinsLarge = { 650, 0, 99 },
		DealMixed = { 400, 2, 99 },
		CoinsPouch = { 125, 0, 49 },
		CoinsCrate = { 275, 0, 99 },
		CoinsPod = { 750, 0, 249 },
		CoinsFreighter = { 1600, 0, 499 },
		CoinsShipment = { 3400, 0, 999 },
		Lucky1 = { 0, 1, 29 },
		Lucky5 = { 0, 5, 119 },
		Lucky15 = { 0, 15, 299 },
	}
	for key, values in expected do
		local definition = ShopConfig.PRODUCTS[key]
		expect(
			definition.coins == values[1] and definition.lucky == values[2] and definition.basePrice == values[3],
			key .. " matches the approved catalog"
		)
	end
	expectEqual(ShopConfig.PASSES.TwoTimesCoins.basePrice, 349, "2x Coins price")
	expectEqual(ShopConfig.PASSES.VIP.basePrice, 249, "VIP price")
	expectEqual(ShopConfig.PASSES.BraceletSlot.basePrice, 199, "bracelet slot price")
	expectEqual(ShopRules.FindProductKey(0), nil, "id 0 never matches")
	expectEqual(ShopRules.FindProductKey(-5), nil, "negative id")
	expectEqual(ShopRules.FindProductKey(0 / 0), nil, "NaN id")
	expectEqual(ShopRules.FindProductKey("123"), nil, "string id")
end

local function testDays()
	expectEqual(ShopRules.GetDay(86_399), 0, "last second of day 0")
	expectEqual(ShopRules.GetDay(86_400), 1, "midnight starts day 1")
	expectEqual(ShopRules.GetNextResetAt(100), 86_400, "next midnight")
	for day = 0, 100 do
		expect(ShopRules.GetDealKey(day) ~= ShopRules.GetDealKey(day + 1), `day {day} differs from the next`)
	end
	expectEqual(ShopRules.GetDealKey(0), ShopConfig.DEAL_POOL[1], "day 0 deal")
	expectEqual(ShopRules.GetDealKey(5), ShopConfig.DEAL_POOL[2], "day 5 deal")
end

local function testApplyProduct()
	for key, definition in ShopConfig.PRODUCTS do
		local data = profile(10)
		local ok, reason, grant =
			ShopRules.ApplyProduct(data, key, { day = 7, restricted = false, purchaseId = "p-" .. key })
		expect(ok and reason == "Applied", key .. " applies")
		expectEqual(data.Currencies.StarDust, 10 + definition.coins, key .. " coins")
		expectEqual(data.Shop.LuckyRerolls, definition.lucky, key .. " Lucky Rerolls")
		expectEqual(data.Shop.Revision, 1, key .. " bumps the revision")
		expect(
			grant ~= nil and grant.coins == definition.coins and grant.lucky == definition.lucky,
			key .. " returns its grant"
		)
		expectEqual(data.Shop.ReceiptIds[1], "p-" .. key, key .. " records the receipt")
	end
	local restrictedExpect: { [string]: number } =
		{ StarterPack = 975, DealLucky = 375, DealMixed = 550, Lucky15 = 1125 }
	for key, coins in restrictedExpect do
		local data = profile(0)
		local ok, _, grant = ShopRules.ApplyProduct(data, key, { day = 0, restricted = true, purchaseId = "r-" .. key })
		expect(ok and grant ~= nil and grant.coins == coins and grant.lucky == 0, key .. " grant converts")
		expect(
			data.Currencies.StarDust == coins and data.Shop.LuckyRerolls == 0,
			key .. " converts in restricted regions"
		)
	end

	local data = profile(0)
	ShopRules.ApplyProduct(data, "StarterPack", { day = 0, restricted = false, purchaseId = "s1" })
	expect(data.Shop.StarterPackBought, "Starter Pack marks itself bought")
	local again, reason =
		ShopRules.ApplyProduct(data, "StarterPack", { day = 0, restricted = false, purchaseId = "s1" })
	expect(not again and reason == "AlreadyGranted", "a repeated receipt grants nothing")
	expectEqual(data.Currencies.StarDust, 750, "balance unchanged by the repeat")
	local second = ShopRules.ApplyProduct(data, "StarterPack", { day = 0, restricted = false, purchaseId = "s2" })
	expect(second and data.Currencies.StarDust == 1500, "a second paid Starter Pack still grants")

	local today = ShopRules.GetDealKey(12)
	local other = ShopRules.GetDealKey(13)
	local dealData = profile(0)
	ShopRules.ApplyProduct(dealData, other, { day = 12, restricted = false, purchaseId = "d0" })
	expectEqual(dealData.Shop.DealDay, -1, "yesterday's deal doesn't mark today bought")
	ShopRules.ApplyProduct(dealData, today, { day = 12, restricted = false, purchaseId = "d1" })
	expect(ShopRules.IsDealBought(dealData.Shop, 12), "today's deal marks the day")
	expect(not ShopRules.IsDealBought(dealData.Shop, 13), "a new day has a new deal")
	ShopRules.ApplyProduct(dealData, "CoinsPouch", { day = 13, restricted = false, purchaseId = "c0" })
	expectEqual(dealData.Shop.DealDay, 12, "a coin pack doesn't touch the deal day")

	local many = profile(0)
	for index = 1, ShopConfig.RECEIPT_HISTORY_MAX + 5 do
		ShopRules.ApplyProduct(many, "CoinsPouch", { day = 0, restricted = false, purchaseId = `id{index}` })
	end
	expectEqual(#many.Shop.ReceiptIds, ShopConfig.RECEIPT_HISTORY_MAX, "receipt list is capped")
	expectEqual(many.Shop.ReceiptIds[1], "id6", "the oldest receipts drop first")

	local bad = profile(0)
	local okBad, badReason = ShopRules.ApplyProduct(bad, "CoinsPouch", { day = 0, restricted = false, purchaseId = "" })
	expect(not okBad and badReason == "InvalidPurchaseId", "empty purchase id")
	local okLong = ShopRules.ApplyProduct(bad, "CoinsPouch", {
		day = 0,
		restricted = false,
		purchaseId = string.rep("x", ShopConfig.MAX_PURCHASE_ID_BYTES + 1),
	})
	expect(not okLong, "oversized purchase id")
	local okUnknown, unknownReason =
		ShopRules.ApplyProduct(bad, "Nope", { day = 0, restricted = false, purchaseId = "u" })
	expect(not okUnknown and unknownReason == "UnknownProduct", "unknown product")
	expect(bad.Currencies.StarDust == 0 and #bad.Shop.ReceiptIds == 0, "rejections change nothing")
	expect(
		not ShopRules.ApplyProduct(nil, "CoinsPouch", { day = 0, restricted = false, purchaseId = "n" }),
		"no profile"
	)

	local capped = profile(ShopConfig.MAX_STAR_DUST - 10)
	ShopRules.ApplyProduct(capped, "CoinsPouch", { day = 0, restricted = false, purchaseId = "cap" })
	expectEqual(capped.Currencies.StarDust, ShopConfig.MAX_STAR_DUST, "coins stop at the ceiling")
	local luckyCap = profile(0)
	luckyCap.Shop.LuckyRerolls = ShopConfig.MAX_LUCKY_REROLLS - 1
	local _, _, cut = ShopRules.ApplyProduct(luckyCap, "Lucky15", { day = 0, restricted = false, purchaseId = "lc" })
	expectEqual(luckyCap.Shop.LuckyRerolls, ShopConfig.MAX_LUCKY_REROLLS, "Lucky Rerolls stop at the ceiling")
	expect(cut ~= nil and cut.lucky == 1, "the grant reports what actually landed")
end

local function testCodes()
	expectEqual(ShopRules.NormalizeCode(" moon "), "MOON", "trims and upper-cases")
	expectEqual(ShopRules.NormalizeCode("Release1"), "RELEASE1", "letters and digits")
	expectEqual(ShopRules.NormalizeCode(""), nil, "empty")
	expectEqual(ShopRules.NormalizeCode("   "), nil, "spaces only")
	expectEqual(ShopRules.NormalizeCode("MO ON"), nil, "inner space")
	expectEqual(ShopRules.NormalizeCode("café"), nil, "non-ASCII")
	expectEqual(ShopRules.NormalizeCode("MOON!"), nil, "punctuation")
	expectEqual(ShopRules.NormalizeCode(string.rep("A", ShopConfig.CODE.MAX_LENGTH)), string.rep("A", 24), "max length")
	expectEqual(ShopRules.NormalizeCode(string.rep("A", ShopConfig.CODE.MAX_LENGTH + 1)), nil, "too long")
	expectEqual(ShopRules.NormalizeCode(string.rep(" ", ShopConfig.CODE.MAX_INPUT_BYTES + 1)), nil, "oversized input")
	expectEqual(ShopRules.NormalizeCode(42), nil, "not a string")

	local definition: ShopRules.CodeDefinition = { code = "MOON", lucky = 1, coins = 20, expiresAt = 1000 }
	local data = profile(0)
	local result, grant = ShopRules.RedeemCode(data, "MOON", definition, { now = 10, restricted = false })
	expect(result == "Granted" and grant ~= nil and grant.lucky == 1, "a code grants")
	expect(data.Currencies.StarDust == 20 and data.Shop.LuckyRerolls == 1, "code contents land")
	expect(data.Shop.RedeemedCodes.MOON == true, "code is marked used")
	expectEqual(
		ShopRules.RedeemCode(data, "MOON", definition, { now = 11, restricted = false }),
		"AlreadyUsed",
		"second use"
	)
	expectEqual(data.Currencies.StarDust, 20, "second use grants nothing")
	expectEqual(
		ShopRules.RedeemCode(profile(), "MOON", definition, { now = 1000, restricted = false }),
		"Expired",
		"expiry"
	)
	expectEqual(ShopRules.RedeemCode(profile(), "NOPE", nil, { now = 10, restricted = false }), "Invalid", "unknown")
	expectEqual(
		ShopRules.RedeemCode(profile(), "OTHER", definition, { now = 10, restricted = false }),
		"Invalid",
		"mismatch"
	)
	local restricted = profile(0)
	ShopRules.RedeemCode(restricted, "MOON", definition, { now = 10, restricted = true })
	expect(
		restricted.Currencies.StarDust == 95 and restricted.Shop.LuckyRerolls == 0,
		"codes convert in restricted regions"
	)
	expectEqual(
		ShopRules.RedeemCode(profile(), "moon", definition, { now = 10, restricted = false }),
		"Invalid",
		"un-normalized code"
	)
	for _, bad in { -150, 1.5, 0 / 0, math.huge } do
		local badData = profile(10)
		local outcome = ShopRules.RedeemCode(
			badData,
			"BAD",
			{ code = "BAD", coins = bad },
			{ now = 10, restricted = false }
		)
		expect(outcome == "Invalid" and badData.Currencies.StarDust == 10, `bad code reward {bad} is refused`)
	end
	expectEqual(
		ShopRules.RedeemCode(profile(), "BADL", { code = "BADL", lucky = -1 }, { now = 10, restricted = false }),
		"Invalid",
		"negative Lucky reward"
	)
	local full = profile(0)
	for index = 1, ShopConfig.MAX_REDEEMED_CODES do
		full.Shop.RedeemedCodes[`C{index}`] = true
	end
	local fullResult = ShopRules.RedeemCode(full, "NEW", { code = "NEW", coins = 5 }, { now = 10, restricted = false })
	expect(fullResult == "Invalid" and full.Currencies.StarDust == 0, "redeeming stops at the code limit")
	local manyCodes: { [string]: boolean } = {}
	for index = 1, ShopConfig.MAX_REDEEMED_CODES + 50 do
		manyCodes[`K{index}`] = true
	end
	expect(
		count(ShopRules.Normalize({ RedeemedCodes = manyCodes }).RedeemedCodes) == ShopConfig.MAX_REDEEMED_CODES + 50,
		"loading never drops a used code"
	)
	local saved = { ReceiptIds = { "a", "b" }, RedeemedCodes = { MOON = true } }
	expect(ShopRules.SavedHasReceipt(saved, "b") and not ShopRules.SavedHasReceipt(saved, "c"), "saved receipt check")
	expect(not ShopRules.SavedHasReceipt(saved, "") and not ShopRules.SavedHasReceipt(nil, "a"), "saved receipt edges")
	expect(ShopRules.SavedHasCode(saved, "MOON") and not ShopRules.SavedHasCode(saved, "STAR"), "saved code check")
	expect(not ShopRules.SavedHasCode({ RedeemedCodes = "x" }, "MOON"), "saved code with a bad table")
end

local function testLuckyAndMultipliers()
	local data = profile(0)
	expect(not ShopRules.SpendLuckyReroll(data, false), "can't spend with none")
	data.Shop.LuckyRerolls = 2
	expect(not ShopRules.SpendLuckyReroll(data, true) and data.Shop.LuckyRerolls == 2, "refused in restricted regions")
	expect(ShopRules.SpendLuckyReroll(data, false) and data.Shop.LuckyRerolls == 1, "spends one")
	expectEqual(data.Shop.Revision, 1, "spending bumps the revision")

	expectEqual(ShopRules.GetCoinMultiplier({}), 1, "no passes")
	expectEqual(ShopRules.GetCoinMultiplier({ TwoTimesCoins = true }), 2, "2x Coins")
	expectEqual(ShopRules.GetCoinMultiplier({ VIP = true }), 1.1, "VIP")
	expect(math.abs(ShopRules.GetCoinMultiplier({ TwoTimesCoins = true, VIP = true }) - 2.2) < 1e-9, "both")
	expectEqual(ShopRules.GetCoinMultiplier({ TwoTimesCoins = false, BraceletSlot = true }), 1, "unrelated passes")
	local both = ShopRules.GetCoinMultiplier({ TwoTimesCoins = true, VIP = true })
	expectEqual(ShopRules.ApplyCoinMultiplier(25, 1), 25, "rescue, no passes")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, 1.1), 27, "rescue, VIP")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, 2), 50, "rescue, 2x")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, both), 55, "rescue, both")
	expectEqual(ShopRules.ApplyCoinMultiplier(15, both), 33, "small cache, both")
	expectEqual(ShopRules.ApplyCoinMultiplier(30, 1.1), 33, "medium cache, VIP")
	expectEqual(ShopRules.ApplyCoinMultiplier(50, both), 110, "large cache, both")
	expectEqual(ShopRules.ApplyCoinMultiplier(-5, 2), 0, "negative award")
	expectEqual(ShopRules.ApplyCoinMultiplier(0 / 0, 2), 0, "NaN award")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, 0 / 0), 25, "NaN multiplier pays the base award")
	expectEqual(ShopRules.ApplyCoinMultiplier(0.5, 1), 0.5, "no pass keeps a fractional award")
	expectEqual(ShopRules.ApplyCoinMultiplier(0.5, 0.5), 0.5, "a multiplier under 1 pays the base award")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, -2), 25, "negative multiplier pays the base award")
	expectEqual(ShopRules.ApplyCoinMultiplier(25, math.huge), 25, "infinite multiplier pays the base award")
	expectEqual(ShopRules.GetExtraBraceletSlots({ BraceletSlot = true }), 1, "bracelet slot pass")
	expectEqual(ShopRules.GetExtraBraceletSlots({ VIP = true }), 0, "no bracelet pass")
end

local function testNormalize()
	-- Every field the template has must survive Normalize, or a purchase would
	-- wipe it (ApplyProduct writes the normalized table back).
	local template = ShopRules.CreateDefault()
	local normalizedTemplate = ShopRules.Normalize(template)
	for key in template do
		expect((normalizedTemplate :: any)[key] ~= nil, `{key} survives Normalize`)
	end
	local default = ShopRules.Normalize(nil)
	expect(default.Revision == 0 and default.DealDay == -1 and default.LuckyRerolls == 0, "nil becomes the default")
	expect(ShopRules.Normalize("junk").StarterPackBought == false, "a string becomes the default")
	local receipts: { string } = {}
	for index = 1, ShopConfig.RECEIPT_HISTORY_MAX + 50 do
		receipts[index] = `r{index}`
	end
	table.insert(receipts :: { any }, 7)
	table.insert(receipts, string.rep("y", ShopConfig.MAX_PURCHASE_ID_BYTES + 1))
	local cleaned = ShopRules.Normalize({
		Revision = 0 / 0,
		LuckyRerolls = 1e12,
		StarterPackBought = "yes",
		DealDay = 1.5,
		RedeemedCodes = { MOON = true, moon = true, ["BAD CODE"] = true, OK2 = "yes", [5] = true },
		ReceiptIds = receipts,
		Extra = "dropped",
	})
	expectEqual(cleaned.Revision, 0, "NaN revision")
	expectEqual(cleaned.LuckyRerolls, ShopConfig.MAX_LUCKY_REROLLS, "huge Lucky count is capped")
	expectEqual(cleaned.StarterPackBought, false, "non-boolean flag")
	expectEqual(cleaned.DealDay, -1, "fractional day")
	expect(cleaned.RedeemedCodes.MOON == true and count(cleaned.RedeemedCodes) == 1, "only clean code keys survive")
	expectEqual(#cleaned.ReceiptIds, ShopConfig.RECEIPT_HISTORY_MAX, "receipts capped")
	expectEqual(cleaned.ReceiptIds[#cleaned.ReceiptIds], "r150", "the newest receipt is kept")
	expect((cleaned :: any).Extra == nil, "unknown keys dropped")
	expectEqual(ShopRules.Normalize({ LuckyRerolls = -4 }).LuckyRerolls, 0, "negative Lucky count")
	expectEqual(ShopRules.Normalize({ LuckyRerolls = 2.9 }).LuckyRerolls, 2, "fractional Lucky count")
end

local NO_PASSES: { [string]: boolean } = {}

local function giftContext(restricted: boolean?, owned: { [string]: boolean }?): ShopRules.GiftContext
	return { restricted = restricted == true, ownedPasses = owned or NO_PASSES }
end

local function testGiftCatalog()
	expectEqual(count(ShopConfig.GIFT_PRODUCTS), 12, "giftable item count")
	for key in ShopConfig.GIFT_PRODUCTS do
		expect(ShopConfig.PRODUCTS[key] ~= nil or ShopConfig.PASSES[key] ~= nil, key .. " is a shop item")
		local definition = ShopConfig.PRODUCTS[key]
		expect(definition == nil or definition.kind ~= "Deal", key .. " isn't a Daily Deal")
	end
	for _, key in ShopConfig.DEAL_POOL do
		expect(not ShopRules.IsGiftable(key), key .. " can't be gifted")
	end
	local seen: { [number]: string } = {}
	for key, id in ShopConfig.GIFT_PRODUCTS do
		if id ~= 0 then
			expect(seen[id] == nil, key .. " has a unique gift product id")
			seen[id] = key
			expectEqual(ShopRules.FindGiftKey(id), key, key .. " gift id maps back")
			expectEqual(ShopRules.FindProductKey(id), nil, key .. " gift id isn't a normal product")
		end
	end
	expectEqual(ShopRules.FindGiftKey(0), nil, "gift id 0 never matches")
	expectEqual(ShopRules.FindGiftKey(0 / 0), nil, "NaN gift id")
	for key in ShopConfig.GIFT.FALLBACK_COINS do
		expect(ShopRules.IsGiftable(key), key .. " fallback belongs to a giftable item")
	end
end

local function testGiftIntents()
	local buyer = profile(100)
	expect(not ShopRules.SetPendingGift(buyer, "DealLucky", 42, 1000), "a deal can't be gifted")
	expect(not ShopRules.SetPendingGift(buyer, "CoinsPod", 0, 1000), "user id 0")
	expect(not ShopRules.SetPendingGift(buyer, "CoinsPod", 1.5, 1000), "fractional user id")
	expect(not ShopRules.SetPendingGift(buyer, "CoinsPod", 0 / 0, 1000), "NaN user id")
	expect(ShopRules.SetPendingGift(buyer, "CoinsPod", 42, 1000), "a coin pack gift intent")
	local shop = ShopRules.Normalize(buyer.Shop)
	expectEqual(ShopRules.GetPendingRecipient(shop, "CoinsPod", 1010), 42, "pending recipient")
	expectEqual(ShopRules.GetPendingRecipient(shop, "CoinsPouch", 1010), nil, "another item has no recipient")
	expectEqual(
		ShopRules.GetPendingRecipient(shop, "CoinsPod", 1000 + ShopConfig.GIFT.INTENT_SECONDS + 1),
		nil,
		"an expired intent"
	)
	expectEqual(ShopRules.GetPendingRecipient(shop, "CoinsPod", 900), nil, "an intent from the future")
	local intentId = ShopRules.GetGiftIntentId(shop.PendingGift :: ShopRules.PendingGift)
	expect(ShopRules.SavedHasGiftIntent(buyer.Shop, intentId), "the saved intent marker")
	expect(not ShopRules.SavedHasGiftIntent(ShopRules.CreateDefault(), intentId), "no saved intent")
	expect(ShopRules.SetPendingGift(buyer, "VIP", 77, 1020), "a new intent replaces the last")
	expect(not ShopRules.SavedHasGiftIntent(buyer.Shop, intentId), "the old intent marker is gone")

	-- A cancelled prompt frees the intent.
	local cancelled = profile(0)
	ShopRules.SetPendingGift(cancelled, "CoinsPod", 42, 1000)
	expect(not ShopRules.ClearPendingGift(cancelled, "VIP"), "another item's intent stays")
	expect(ShopRules.ClearPendingGift(cancelled, "CoinsPod"), "the cancelled intent is cleared")
	expect(ShopRules.Normalize(cancelled.Shop).PendingGift == nil, "no intent left")

	-- The receipt binds the intent before sending.
	expect(ShopRules.BindGift(buyer, "p1", "VIP", 77), "gift bound to its receipt")
	local bound = ShopRules.Normalize(buyer.Shop)
	expect(bound.PendingGift == nil, "binding uses up the intent")
	local sending = ShopRules.GetSendingGift(bound, "p1")
	expect(sending ~= nil and sending.recipientUserId == 77 and sending.key == "VIP", "the binding")
	expect(ShopRules.SavedHasGiftBinding(buyer.Shop, "p1"), "the binding save marker")
	expect(not ShopRules.SavedHasGiftBinding(buyer.Shop, "p2"), "no binding for another receipt")
	expect(not ShopRules.BindGift(buyer, "p2", "DealLucky", 77), "a deal can't be bound")

	-- The buyer's side once the message is sent.
	expect(ShopRules.RecordGiftSent(buyer, "p1", "VIP", 77), "gift recorded")
	expect(ShopRules.GetSendingGift(ShopRules.Normalize(buyer.Shop), "p1") == nil, "the binding is cleared")
	local sent = ShopRules.Normalize(buyer.Shop)
	expect(ShopRules.HasReceipt(sent, "p1") and sent.PendingGift == nil, "receipt kept, intent cleared")
	expectEqual(buyer.Currencies.StarDust, 100, "the buyer gets nothing for a sent gift")
	expect(not ShopRules.RecordGiftSent(buyer, "p1", "VIP", 77), "a sent gift records once")
end

local function testReceiveChecks()
	local shop = ShopRules.CreateDefault()
	local ok, reason = ShopRules.CanReceiveGift(shop, "CoinsPod", giftContext())
	expect(ok and reason == "Ok", "anyone can get coins")
	ok, reason = ShopRules.CanReceiveGift(shop, "VIP", giftContext(false, { VIP = true }))
	expect(not ok and reason == "Owned", "an owned pass")
	shop.GiftedPasses.VIP = true
	ok, reason = ShopRules.CanReceiveGift(shop, "VIP", giftContext())
	expect(not ok and reason == "Owned", "a gifted pass counts as owned")
	shop.StarterPackBought = true
	ok, reason = ShopRules.CanReceiveGift(shop, "StarterPack", giftContext())
	expect(not ok and reason == "HasStarter", "Starter Pack already bought")
	ok, reason = ShopRules.CanReceiveGift(shop, "Lucky5", giftContext(true))
	expect(not ok and reason == "Restricted", "Lucky Rerolls to a restricted region")
	ok = ShopRules.CanReceiveGift(ShopRules.CreateDefault(), "StarterPack", giftContext(true))
	expect(ok, "a restricted player can get the Starter Pack (converted)")
	ok, reason = ShopRules.CanReceiveGift(shop, "DealCoinsSmall", giftContext())
	expect(not ok and reason == "Invalid", "a deal can't be received as a gift")
end

local function testApplyGift()
	local message = ShopRules.CreateGiftMessage("g1", 7, "Alex", "CoinsPod")
	expect(ShopRules.IsGiftMessage(message), "a well-formed gift message")
	expect(
		not ShopRules.IsGiftMessage({ kind = "ShopGift", giftId = "", fromUserId = 7, fromName = "A", key = "CoinsPod" }),
		"empty gift id"
	)
	expect(not ShopRules.IsGiftMessage({
		kind = "ShopGift",
		giftId = "g",
		fromUserId = 7,
		fromName = "A",
		key = "DealLucky",
	}), "a deal key")
	expect(
		not ShopRules.IsGiftMessage({ kind = "Other", giftId = "g", fromUserId = 7, fromName = "A", key = "CoinsPod" }),
		"another kind"
	)
	local long = ShopRules.CreateGiftMessage("g2", 7, string.rep("x", 500), "CoinsPod")
	expect(ShopRules.IsGiftMessage(long), "a long name is cut to fit")

	local recipient = profile(10)
	local changed, reason, outcome = ShopRules.ApplyGift(recipient, message, giftContext())
	expect(changed and reason == "Applied", "coins gift applied")
	expectEqual(recipient.Currencies.StarDust, 760, "750 coins landed")
	expectEqual((outcome :: ShopRules.GiftOutcome).coins, 750, "outcome coins")
	local after = ShopRules.Normalize(recipient.Shop)
	expect(ShopRules.SavedHasGift(recipient.Shop, "g1"), "gift id saved")
	expectEqual(#after.GiftNotices, 1, "a notice for the next visit")
	expectEqual(after.GiftNotices[1].fromName, "Alex", "notice names the giver")
	changed, reason = ShopRules.ApplyGift(recipient, message, giftContext())
	expect(not changed and reason == "AlreadyApplied", "a resent message applies once")
	expectEqual(recipient.Currencies.StarDust, 760, "no second grant")
	changed, reason = ShopRules.ApplyGift(recipient, { kind = "ShopGift" }, giftContext())
	expect(not changed and reason == "Invalid", "junk message")

	-- Lucky packs to a region that now bans them become coins.
	local banned = profile(0)
	ShopRules.ApplyGift(banned, ShopRules.CreateGiftMessage("g3", 7, "Alex", "Lucky5"), giftContext(true))
	expectEqual(banned.Currencies.StarDust, 5 * ShopConfig.LUCKY_COIN_VALUE, "restricted Lucky gift converted")
	expectEqual(ShopRules.Normalize(banned.Shop).LuckyRerolls, 0, "no Lucky Rerolls where banned")

	-- Starter Pack: once, then its fallback coins.
	local starter = profile(0)
	ShopRules.ApplyGift(starter, ShopRules.CreateGiftMessage("g4", 7, "Alex", "StarterPack"), giftContext())
	local starterShop = ShopRules.Normalize(starter.Shop)
	expect(starterShop.StarterPackBought and starterShop.LuckyRerolls == 3, "Starter Pack gift")
	expectEqual(starter.Currencies.StarDust, 750, "Starter Pack coins")
	ShopRules.ApplyGift(starter, ShopRules.CreateGiftMessage("g5", 7, "Alex", "StarterPack"), giftContext())
	expectEqual(
		starter.Currencies.StarDust,
		750 + ShopConfig.GIFT.FALLBACK_COINS.StarterPack,
		"second Starter becomes coins"
	)

	-- Passes: gifted once, then fallback coins; a bought pass counts too.
	local passes = profile(0)
	local _, _, passOutcome =
		ShopRules.ApplyGift(passes, ShopRules.CreateGiftMessage("g6", 7, "Alex", "TwoTimesCoins"), giftContext())
	expectEqual((passOutcome :: ShopRules.GiftOutcome).passKey, "TwoTimesCoins", "pass outcome")
	expect(ShopRules.Normalize(passes.Shop).GiftedPasses.TwoTimesCoins == true, "gifted pass saved")
	ShopRules.ApplyGift(passes, ShopRules.CreateGiftMessage("g7", 7, "Alex", "TwoTimesCoins"), giftContext())
	expectEqual(passes.Currencies.StarDust, ShopConfig.GIFT.FALLBACK_COINS.TwoTimesCoins, "second pass becomes coins")
	ShopRules.ApplyGift(passes, ShopRules.CreateGiftMessage("g8", 7, "Alex", "VIP"), giftContext(false, { VIP = true }))
	expect(ShopRules.Normalize(passes.Shop).GiftedPasses.VIP ~= true, "a bought pass isn't gifted again")

	-- The buyer gets the item when no recipient was saved.
	local buyer = profile(0)
	local returned, returnReason, returnOutcome = ShopRules.ReturnGift(buyer, "p9", "CoinsPouch", giftContext())
	expect(returned and returnReason == "Returned", "gift returned to the buyer")
	expectEqual(buyer.Currencies.StarDust, 125, "the buyer got the pouch")
	expectEqual((returnOutcome :: ShopRules.GiftOutcome).coins, 125, "returned outcome")
	local returnedShop = ShopRules.Normalize(buyer.Shop)
	expect(ShopRules.HasReceipt(returnedShop, "p9") and #returnedShop.GiftNotices == 0, "receipt kept, no notice")
	expect(not ShopRules.ReturnGift(buyer, "p9", "CoinsPouch", giftContext()), "a returned gift applies once")

	-- Notices are handed over once.
	local notices = ShopRules.TakeGiftNotices(recipient)
	expectEqual(#notices, 1, "notices taken")
	expectEqual(#ShopRules.TakeGiftNotices(recipient), 0, "notices cleared")
end

local function testGiftNormalize()
	local ids = {}
	for index = 1, ShopConfig.GIFT.HISTORY_MAX + 20 do
		ids[index] = `g{index}`
	end
	local notices: { any } = {}
	for index = 1, ShopConfig.GIFT.NOTICES_MAX + 5 do
		notices[index] = { fromName = "A", key = "CoinsPod", coins = index, lucky = 0 }
	end
	table.insert(notices, { fromName = 5, key = "CoinsPod", coins = 1, lucky = 0 })
	local cleaned = ShopRules.Normalize({
		PendingGift = { key = "DealLucky", recipientUserId = 4, createdAt = 1 },
		GiftIds = ids,
		GiftedPasses = { VIP = true, Plasma = true, BraceletSlot = "yes" },
		SendingGifts = {
			ok = { key = "CoinsPod", recipientUserId = 9 },
			deal = { key = "DealLucky", recipientUserId = 9 },
			nan = { key = "VIP", recipientUserId = 0 / 0 },
			[5] = { key = "VIP", recipientUserId = 9 },
		},
		GiftNotices = notices,
	})
	expectEqual(cleaned.PendingGift, nil, "a deal intent is dropped")
	expectEqual(#cleaned.GiftIds, ShopConfig.GIFT.HISTORY_MAX, "gift ids capped")
	expectEqual(cleaned.GiftIds[#cleaned.GiftIds], `g{ShopConfig.GIFT.HISTORY_MAX + 20}`, "newest gift id kept")
	expect(cleaned.GiftedPasses.VIP == true and count(cleaned.GiftedPasses) == 1, "only real passes kept")
	expectEqual(#cleaned.GiftNotices, ShopConfig.GIFT.NOTICES_MAX, "notices capped")
	expect(cleaned.SendingGifts.ok ~= nil and count(cleaned.SendingGifts) == 1, "only clean bindings kept")
	local kept = ShopRules.Normalize({ PendingGift = { key = "VIP", recipientUserId = 4, createdAt = 9 } }).PendingGift
	expect(kept ~= nil and kept.recipientUserId == 4, "a clean intent survives")
	expectEqual(
		ShopRules.Normalize({ PendingGift = { key = "VIP", recipientUserId = 0 / 0, createdAt = 9 } }).PendingGift,
		nil,
		"NaN recipient dropped"
	)
end

function ShopRulesTests.Run(): TestReport
	casesTested = 0
	testCatalog()
	testDays()
	testApplyProduct()
	testCodes()
	testLuckyAndMultipliers()
	testNormalize()
	testGiftCatalog()
	testGiftIntents()
	testReceiveChecks()
	testApplyGift()
	testGiftNormalize()
	print(`[ShopRulesTests] Passed {casesTested} cases`)
	return { casesTested = casesTested }
end

return ShopRulesTests
