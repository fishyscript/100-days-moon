--!strict

-- What the lobby shop shows, worked out from the shop snapshot, the loaded
-- prices and any purchase in flight (docs/specs/lobby-shop.md "What players
-- see"). Pure: ShopView draws the result and ShopController feeds it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopUIConfig = require(ReplicatedStorage.Shared.Config.ShopUIConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

local COPY = ShopUIConfig.COPY

export type Snapshot = {
	starDust: number,
	luckyRerolls: number,
	starterBought: boolean,
	dealKey: string,
	dealBought: boolean,
	nextResetAt: number,
	randomRestricted: boolean,
	ownedPasses: { string },
}

-- nil while loading, false when the info call failed, else the Robux price.
export type Prices = { [string]: number | false }
-- "Prompt" while Roblox's prompt is open, "Delivering" until the grant arrives.
export type Buying = { [string]: string }

export type Inputs = {
	snapshot: Snapshot?,
	productPrices: Prices,
	passPrices: Prices,
	buying: Buying,
	-- A gift is being prompted or sent: every Gift button waits.
	gifting: boolean?,
	now: number,
	-- Studio only: show products and passes whose id is still 0, at their base price.
	previewUnset: boolean,
	featuredSeen: boolean,
}

export type Price = {
	text: string,
	-- False while loading, prompting or delivering.
	enabled: boolean,
	-- The id is still 0 (Studio preview only): the buy button explains instead.
	unset: boolean,
}

export type Line = {
	kind: string, -- "Coins" or "Lucky"
	text: string,
}

export type Card = {
	key: string,
	nameText: string,
	icon: string,
	amountText: string,
	burstText: string?,
	ribbonText: string?,
	ribbonGold: boolean,
	best: boolean,
	lines: { Line },
	compareText: string?,
	descText: string?,
	price: Price,
	owned: boolean,
	-- The Gift button: shown when the item can be gifted and its "Gift:"
	-- product exists (or in the Studio preview, where `giftUnset` is true).
	giftable: boolean,
	giftUnset: boolean,
	-- Another gift is being prompted or sent: the button shows but waits.
	giftBusy: boolean,
}

export type Deal = Card & {
	bought: boolean,
	timerText: string,
	boughtText: string,
	urgent: boolean,
}

export type OddsRow = {
	nameText: string,
	normalText: string,
	luckyText: string,
}

export type Model = {
	ready: boolean,
	restricted: boolean,
	coinsText: string,
	luckyText: string,
	tabs: { string },
	starter: Card?,
	deal: Deal?,
	coinPacks: { Card },
	passes: { Card },
	luckyPacks: { Card },
	odds: { OddsRow },
	alerts: {
		featured: boolean,
		starter: boolean,
		deal: boolean,
	},
}

local ShopPresentation = {}

-- 15201 -> "15,201".
function ShopPresentation.FormatNumber(value: number): string
	local whole = math.floor(math.max(0, value) + 0.5)
	local text = tostring(whole)
	local result = text
	while true do
		local formatted, count = string.gsub(result, "^(%d+)(%d%d%d)", "%1,%2")
		result = formatted
		if count == 0 then
			break
		end
	end
	return result
end

-- 18720 -> "5h 12m"; under an hour "12m 30s"; under a minute "42s".
function ShopPresentation.FormatDuration(seconds: number): string
	local total = if seconds ~= seconds then 0 else math.max(0, math.floor(seconds))
	local hours = total // 3600
	local minutes = (total % 3600) // 60
	local rest = total % 60
	if hours > 0 then
		return string.format("%dh %dm", hours, minutes)
	elseif minutes > 0 then
		return string.format("%dm %ds", minutes, rest)
	end
	return string.format("%ds", rest)
end

function ShopPresentation.GrantText(coins: number, lucky: number): string
	local parts = {}
	if coins > 0 then
		table.insert(parts, string.format(COPY.TOAST_COINS, ShopPresentation.FormatNumber(coins)))
	end
	if lucky > 0 then
		table.insert(parts, string.format(COPY.TOAST_LUCKY, ShopPresentation.FormatNumber(lucky)))
	end
	return table.concat(parts, "  ")
end

function ShopPresentation.CodeResultText(resultName: string, coins: number, lucky: number): string
	if resultName == "Granted" and (coins > 0 or lucky > 0) then
		return string.format(COPY.CODE_REWARD, ShopPresentation.GrantText(coins, lucky))
	end
	return COPY.CODE_RESULTS[resultName] or COPY.CODE_RESULTS.Invalid
end

local function contentLines(coins: number, lucky: number): { Line }
	local lines: { Line } = {}
	if coins > 0 then
		table.insert(lines, {
			kind = "Coins",
			text = string.format(COPY.COINS_LINE, ShopPresentation.FormatNumber(coins)),
		})
	end
	if lucky == 1 then
		table.insert(lines, { kind = "Lucky", text = COPY.LUCKY_LINE_ONE })
	elseif lucky > 0 then
		table.insert(lines, {
			kind = "Lucky",
			text = string.format(COPY.LUCKY_LINE, ShopPresentation.FormatNumber(lucky)),
		})
	end
	return lines
end

-- nil when the item is hidden: not created yet (id 0) outside the Studio
-- preview, or its price failed to load this session.
local function price(
	id: number,
	basePrice: number,
	loaded: number | false | nil,
	buying: string?,
	preview: boolean
): Price?
	if id == 0 then
		if not preview then
			return nil
		end
		return { text = tostring(basePrice), enabled = buying == nil, unset = true }
	end
	if loaded == false then
		return nil
	end
	if buying == "Delivering" then
		return { text = COPY.DELIVERING, enabled = false, unset = false }
	elseif buying ~= nil then
		return { text = COPY.BUYING, enabled = false, unset = false }
	elseif loaded == nil then
		return { text = COPY.PRICE_LOADING, enabled = false, unset = false }
	end
	return { text = tostring(loaded), enabled = true, unset = false }
end

local function setGift(card: Card, inputs: Inputs)
	local id = ShopConfig.GIFT_PRODUCTS[card.key]
	card.giftable = id ~= nil and (id ~= 0 or inputs.previewUnset)
	card.giftUnset = id == 0
	card.giftBusy = inputs.gifting == true
end

local function ribbon(card: Card, kind: string?)
	if kind ~= nil then
		card.ribbonText = COPY.RIBBONS[kind]
		card.best = kind == "BestValue"
		card.ribbonGold = kind == "BestValue"
	end
end

-- `fixedPrice` replaces the price lookup (a bought Starter Pack's PURCHASED).
local function productCard(key: string, inputs: Inputs, restricted: boolean, fixedPrice: Price?): Card?
	local definition = ShopConfig.PRODUCTS[key]
	if definition == nil then
		return nil
	end
	local itemPrice = fixedPrice
		or price(
			definition.productId,
			definition.basePrice,
			inputs.productPrices[key],
			inputs.buying[key],
			inputs.previewUnset
		)
	if itemPrice == nil then
		return nil
	end
	local grant = ShopRules.ConvertGrant(definition.coins, definition.lucky, restricted)
	local card: Card = {
		key = key,
		nameText = definition.nameText,
		icon = definition.icon,
		amountText = if definition.kind == "Lucky"
			then string.format(COPY.LUCKY_AMOUNT, ShopPresentation.FormatNumber(grant.lucky))
			else ShopPresentation.FormatNumber(grant.coins),
		burstText = definition.burstText,
		ribbonText = nil,
		ribbonGold = false,
		best = false,
		lines = contentLines(grant.coins, grant.lucky),
		-- The comparison describes the Lucky version; drop it once converted.
		compareText = if grant.lucky == definition.lucky then definition.compareText else nil,
		descText = nil,
		price = itemPrice,
		owned = false,
		giftable = false,
		giftUnset = false,
		giftBusy = false,
	}
	ribbon(card, definition.ribbon)
	setGift(card, inputs)
	return card
end

local function passCard(key: string, inputs: Inputs, owned: boolean): Card?
	local definition = ShopConfig.PASSES[key]
	if definition == nil then
		return nil
	end
	local itemPrice =
		price(definition.passId, definition.basePrice, inputs.passPrices[key], inputs.buying[key], inputs.previewUnset)
	if itemPrice == nil then
		return nil
	end
	local card: Card = {
		key = key,
		nameText = definition.nameText,
		icon = definition.icon,
		amountText = "",
		burstText = nil,
		ribbonText = nil,
		ribbonGold = false,
		best = false,
		lines = {},
		compareText = nil,
		descText = definition.descText,
		price = itemPrice,
		owned = owned,
		giftable = false,
		giftUnset = false,
		giftBusy = false,
	}
	ribbon(card, definition.ribbon)
	setGift(card, inputs)
	return card
end

-- What a received or returned gift became, for "Alex gifted you ___!".
function ShopPresentation.GiftItemText(key: string, coins: number, lucky: number): string
	local pass = ShopConfig.PASSES[key]
	if pass ~= nil and coins == 0 then
		return pass.nameText
	end
	local parts = {}
	if coins > 0 then
		table.insert(parts, string.format(COPY.GIFT.COINS, ShopPresentation.FormatNumber(coins)))
	end
	if lucky == 1 then
		table.insert(parts, COPY.LUCKY_LINE_ONE)
	elseif lucky > 0 then
		table.insert(parts, string.format(COPY.LUCKY_LINE, ShopPresentation.FormatNumber(lucky)))
	end
	if #parts == 0 then
		local product = ShopConfig.PRODUCTS[key]
		return if product then product.nameText else key
	end
	return table.concat(parts, " + ")
end

-- The picker's item line: the card's name and what's inside.
function ShopPresentation.GiftContentsText(card: Card): string
	if card.descText ~= nil then
		return card.descText
	end
	local parts = {}
	for _, line in card.lines do
		table.insert(parts, line.text)
	end
	return table.concat(parts, " + ")
end

local function titleCase(value: string): string
	return string.upper(string.sub(value, 1, 1)) .. string.lower(string.sub(value, 2))
end

function ShopPresentation.GetOdds(): { OddsRow }
	local rows: { OddsRow } = {}
	for _, id in ClassConfig.SHOP_ORDER do
		local odds = ClassConfig.SHOP.STOCK_ODDS[id]
		-- Recruit is always in stock, so it has no row.
		if odds ~= nil and odds.normal < 1 then
			table.insert(rows, {
				nameText = titleCase(ClassConfig.DEFINITIONS[id].displayName),
				normalText = string.format(COPY.ODDS_PERCENT, math.floor(odds.normal * 100 + 0.5)),
				luckyText = string.format(COPY.ODDS_PERCENT, math.floor(odds.lucky * 100 + 0.5)),
			})
		end
	end
	return rows
end

function ShopPresentation.Build(inputs: Inputs): Model
	local snapshot = inputs.snapshot
	-- Until the first snapshot, act as restricted: nothing random is offered.
	local restricted = snapshot == nil or snapshot.randomRestricted
	local tabs: { string } = {}
	for _, tab in ShopConfig.TABS do
		if not (restricted and tab == "Lucky") then
			table.insert(tabs, tab)
		end
	end
	local model: Model = {
		ready = snapshot ~= nil,
		restricted = restricted,
		coinsText = ShopPresentation.FormatNumber(if snapshot then snapshot.starDust else 0),
		luckyText = ShopPresentation.FormatNumber(if snapshot then snapshot.luckyRerolls else 0),
		tabs = tabs,
		starter = nil,
		deal = nil,
		coinPacks = {},
		passes = {},
		luckyPacks = {},
		odds = ShopPresentation.GetOdds(),
		alerts = { featured = false, starter = false, deal = false },
	}
	if snapshot == nil then
		return model
	end

	-- Once bought, the Starter Pack stays on the page with a disabled PURCHASED
	-- button (human, chat, 2026-11-08: "make it say purchased and leave the
	-- frame there"), whatever its price lookup says.
	local purchased: Price? = if snapshot.starterBought
		then { text = COPY.STARTER_PURCHASED, enabled = false, unset = false }
		else nil
	local starter = productCard(ShopConfig.STARTER_PACK, inputs, restricted, purchased)
	if starter then
		if restricted then
			starter.icon = ShopConfig.STARTER_PACK_RESTRICTED_ICON
		end
		starter.ribbonText = COPY.STARTER_RIBBON
		starter.owned = snapshot.starterBought
		model.starter = starter
		model.alerts.starter = not snapshot.starterBought
	end

	local dealCard = if table.find(ShopConfig.DEAL_POOL, snapshot.dealKey) ~= nil
		then productCard(snapshot.dealKey, inputs, restricted)
		else nil
	if dealCard then
		local remaining = snapshot.nextResetAt - inputs.now
		local duration = ShopPresentation.FormatDuration(remaining)
		local deal: Deal = table.clone(dealCard) :: any
		deal.bought = snapshot.dealBought
		deal.timerText = string.format(COPY.DEAL_TIMER, duration)
		deal.boughtText = string.format(COPY.DEAL_BOUGHT, string.upper(duration))
		deal.urgent = remaining < ShopUIConfig.MOTION.TIMER_URGENT_SECONDS
		deal.ribbonText = COPY.DEAL_RIBBON
		deal.ribbonGold = true
		model.deal = deal
		model.alerts.deal = not snapshot.dealBought
	end
	model.alerts.featured = (model.alerts.starter or model.alerts.deal) and not inputs.featuredSeen

	for _, key in ShopConfig.COIN_PACKS do
		local card = productCard(key, inputs, restricted)
		if card then
			table.insert(model.coinPacks, card)
		end
	end
	for _, key in ShopConfig.PASS_ORDER do
		local card = passCard(key, inputs, table.find(snapshot.ownedPasses, key) ~= nil)
		if card then
			table.insert(model.passes, card)
		end
	end
	if not restricted then
		for _, key in ShopConfig.LUCKY_PACKS do
			local card = productCard(key, inputs, false)
			if card then
				table.insert(model.luckyPacks, card)
			end
		end
	end
	return model
end

return table.freeze(ShopPresentation)
