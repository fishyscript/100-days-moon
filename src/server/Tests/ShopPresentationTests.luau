--!strict

-- What the lobby shop shows for a snapshot (docs/specs/lobby-shop.md "What
-- players see"). Pure: ShopPresentation has no GUI.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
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

	-- Every id is 0 today: published servers hide everything.
	local live = ShopPresentation.Build(inputs(snapshot(), false))
	check(live.starter == nil and live.deal == nil, "unset featured items hidden")
	check(#live.coinPacks == 0 and #live.passes == 0 and #live.luckyPacks == 0, "unset items hidden")
	check(not live.alerts.featured, "no alert for hidden items")

	-- The Studio preview shows them at their base price.
	local preview = ShopPresentation.Build(inputs(snapshot(), true))
	local starter = preview.starter :: ShopPresentation.Card
	check(starter ~= nil and starter.price.text == "99" and starter.price.unset, "Starter preview price")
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
	check(afterBuy.starter == nil, "Starter hidden once bought")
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
