--!strict

-- What the lobby shop shows for a snapshot (docs/specs/lobby-shop.md "What
-- players see"). Pure: ShopPresentation has no GUI.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopUIConfig = require(ReplicatedStorage.Shared.Config.ShopUIConfig)
local ShopPresentation = require(ReplicatedStorage.Shared.Modules.ShopPresentation)

local Tests = {}

local function snapshot(): ShopPresentation.Snapshot
	return {
		starDust = 15201,
		luckyRerolls = 3,
		starterBought = false,
		dealKey = "DealCoinsSmall",
		dealBought = false,
		nextResetAt = 1000 + 5 * 3600 + 12 * 60,
		randomRestricted = false,
		ownedPasses = {},
	}
end

local function inputs(value: ShopPresentation.Snapshot?, preview: boolean): ShopPresentation.Inputs
	return {
		snapshot = value,
		productPrices = {},
		passPrices = {},
		buying = {},
		now = 1000,
		previewUnset = preview,
		featuredSeen = false,
	}
end

function Tests.Run(): { casesTested: number }
	local count = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		count += 1
	end

	check(ShopPresentation.FormatNumber(15201) == "15,201", "thousands separator")
	check(ShopPresentation.FormatNumber(1234567) == "1,234,567", "millions")
	check(ShopPresentation.FormatNumber(75) == "75", "small number")
	check(ShopPresentation.FormatDuration(5 * 3600 + 12 * 60 + 9) == "5h 12m", "hours and minutes")
	check(ShopPresentation.FormatDuration(12 * 60 + 30) == "12m 30s", "minutes and seconds")
	check(ShopPresentation.FormatDuration(-5) == "0s", "a past reset reads 0s")
	check(ShopPresentation.FormatDuration(0 / 0) == "0s", "NaN reads 0s")
	check(ShopPresentation.GrantText(750, 3) == "+750 Coins  +3 Lucky", "grant toast")
	check(ShopPresentation.CodeResultText("Expired", 0, 0) ~= "", "code result text")
	check(
		ShopPresentation.CodeResultText("Nonsense", 0, 0) == ShopPresentation.CodeResultText("Invalid", 0, 0),
		"unknown result"
	)

	-- Before the first snapshot nothing is offered and nothing random shows.
	local empty = ShopPresentation.Build(inputs(nil, true))
	check(not empty.ready and empty.restricted and table.find(empty.tabs, "Lucky") == nil, "no snapshot yet")
	check(empty.starter == nil and #empty.coinPacks == 0, "no cards without a snapshot")

	-- Live servers hide an item with no id yet; one with an id shows and waits for its
	-- MarketplaceService price. Expectations follow whatever ids ShopConfig holds.
	local function withId(keys: { string }, catalog: { [string]: any }, field: string): number
		local total = 0
		for _, key in keys do
			if catalog[key][field] ~= 0 then
				total += 1
			end
		end
		return total
	end
	local live = ShopPresentation.Build(inputs(snapshot(), false))
	local starterId = ShopConfig.PRODUCTS.StarterPack.productId
	local dealId = ShopConfig.PRODUCTS.DealCoinsSmall.productId
	check((live.starter ~= nil) == (starterId ~= 0), "Starter shown exactly when it has an id")
	check((live.deal ~= nil) == (dealId ~= 0), "deal shown exactly when it has an id")
	check(
		#live.coinPacks == withId(ShopConfig.COIN_PACKS, ShopConfig.PRODUCTS, "productId")
			and #live.luckyPacks == withId(ShopConfig.LUCKY_PACKS, ShopConfig.PRODUCTS, "productId")
			and #live.passes == withId(ShopConfig.PASS_ORDER, ShopConfig.PASSES, "passId"),
		"items without an id hidden"
	)
	check(live.alerts.featured == (live.starter ~= nil or live.deal ~= nil), "alert only for offered items")
	if starterId ~= 0 then
		local waiting = live.starter :: ShopPresentation.Card
		check(
			waiting.price.text == ShopUIConfig.COPY.PRICE_LOADING
				and not waiting.price.enabled
				and not waiting.price.unset,
			"Starter waits for its live price"
		)
		local loadedInputs = inputs(snapshot(), false)
		loadedInputs.productPrices.StarterPack = 89
		local loaded = (ShopPresentation.Build(loadedInputs).starter :: ShopPresentation.Card).price
		check(loaded.text == "89" and loaded.enabled and not loaded.unset, "Starter shows its live price")
		local missingInputs = inputs(snapshot(), false)
		missingInputs.productPrices.StarterPack = false
		check(ShopPresentation.Build(missingInputs).starter == nil, "Starter hidden when its price can't be read")
	end

	-- The Studio preview shows every item: an unset one at its base price, the rest at
	-- their live price (here, the base price as if MarketplaceService had answered).
	local previewInputs = inputs(snapshot(), true)
	for key, definition in ShopConfig.PRODUCTS do
		if definition.productId ~= 0 then
			previewInputs.productPrices[key] = definition.basePrice
		end
	end
	for key, definition in ShopConfig.PASSES do
		if definition.passId ~= 0 then
			previewInputs.passPrices[key] = definition.basePrice
		end
	end
	local preview = ShopPresentation.Build(previewInputs)
	local starter = preview.starter :: ShopPresentation.Card
	check(
		starter ~= nil and starter.price.text == "99" and starter.price.unset == (starterId == 0),
		"Starter preview price"
	)
	check(#starter.lines == 2 and starter.lines[1].text == "750 Coins", "Starter contents")
	check(starter.lines[2].text == "3 Lucky Rerolls", "Starter Lucky line")
	local deal = preview.deal :: ShopPresentation.Deal
	check(deal ~= nil and deal.timerText == "Ends in 5h 12m" and not deal.urgent, "deal timer")
	check(deal.compareText ~= nil and not deal.bought, "deal comparison line")
	check(#preview.coinPacks == #ShopConfig.COIN_PACKS and #preview.passes == #ShopConfig.PASS_ORDER, "all items")
	check(#preview.luckyPacks == #ShopConfig.LUCKY_PACKS, "Lucky packs")
	check(preview.alerts.featured and preview.alerts.starter and preview.alerts.deal, "featured alerts")
	check(preview.coinsText == "15,201" and preview.luckyText == "3", "header balances")
	local best = preview.coinPacks[#preview.coinPacks]
	check(best.best and best.ribbonText == "BEST VALUE" and best.ribbonGold, "best value ribbon")
	-- Recruit is always in stock; the other five get an odds row each.
	check(#preview.odds == 5, "one odds row per random class")
	local salvager = preview.odds[1]
	check(salvager.nameText == "Salvager" and salvager.normalText == "50%" and salvager.luckyText == "90%", "odds row")

	-- Seen, bought and owned.
	local seenInputs = inputs(snapshot(), true)
	seenInputs.featuredSeen = true
	check(not ShopPresentation.Build(seenInputs).alerts.featured, "seen clears the Featured alert")
	local bought = snapshot()
	bought.starterBought = true
	bought.dealBought = true
	bought.ownedPasses = { "VIP" }
	bought.nextResetAt = 1000 + 1800
	local afterBuy = ShopPresentation.Build(inputs(bought, true))
	local boughtStarter = afterBuy.starter
	check(boughtStarter ~= nil, "Starter stays once bought")
	if boughtStarter then
		check(boughtStarter.owned, "bought Starter is owned")
		check(
			boughtStarter.price.text == ShopUIConfig.COPY.STARTER_PURCHASED and not boughtStarter.price.enabled,
			"bought Starter reads PURCHASED and can't be pressed"
		)
		check(
			boughtStarter.giftable == (ShopConfig.GIFT_PRODUCTS.StarterPack ~= nil),
			"bought Starter keeps its Gift button"
		)
	end
	check(not afterBuy.alerts.starter, "bought Starter has no alert")
	local missingBought = inputs(bought, true)
	missingBought.productPrices.StarterPack = false
	check(ShopPresentation.Build(missingBought).starter ~= nil, "bought Starter shows without its price")
	local boughtDeal = afterBuy.deal :: ShopPresentation.Deal
	check(
		boughtDeal.bought and boughtDeal.urgent and boughtDeal.boughtText == "BOUGHT · NEW DEAL IN 30M 0S",
		"deal bought"
	)
	check(not afterBuy.alerts.deal and not afterBuy.alerts.featured, "no alert once bought")
	local vip = nil
	for _, card in afterBuy.passes do
		if card.key == "VIP" then
			vip = card
		end
	end
	check(vip ~= nil and vip.owned, "owned pass")

	-- Restricted regions: no Lucky tab or packs, and Lucky becomes coins.
	local restricted = snapshot()
	restricted.randomRestricted = true
	restricted.dealKey = "DealLucky"
	local banned = ShopPresentation.Build(inputs(restricted, true))
	check(table.find(banned.tabs, "Lucky") == nil and #banned.luckyPacks == 0, "Lucky hidden")
	local bannedStarter = banned.starter :: ShopPresentation.Card
	check(#bannedStarter.lines == 1 and bannedStarter.lines[1].text == "975 Coins", "Starter converted")
	check(bannedStarter.icon == ShopConfig.STARTER_PACK_RESTRICTED_ICON, "coin-only Starter icon")
	local bannedDeal = banned.deal :: ShopPresentation.Deal
	check(bannedDeal.lines[1].text == "375 Coins" and bannedDeal.compareText == nil, "Lucky deal converted")

	return { casesTested = count }
end

return Tests
