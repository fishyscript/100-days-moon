--!strict

-- Lobby shop catalog and tuning (docs/specs/lobby-shop.md). The Robux price
-- shown in the shop is read live from MarketplaceService; `basePrice` only
-- records what to enter on the Creator Dashboard. A product or pass whose id
-- is 0 hasn't been created yet and stays hidden.

export type ProductKind = "Starter" | "Deal" | "Coins" | "Lucky"
export type RibbonKind = "Popular" | "BestValue"

export type ProductDefinition = {
	productId: number,
	kind: ProductKind,
	coins: number,
	lucky: number,
	basePrice: number,
	nameText: string,
	-- Coin and Lucky packs only: the bonus or discount on the card's burst
	-- sticker. The Featured cards have none (human, chat, 2026-11-07).
	burstText: string?,
	-- Deals only: the grey comparison line under the contents.
	compareText: string?,
	ribbon: RibbonKind?,
	-- rbxassetid of the card icon; filled in once the icons are uploaded.
	icon: string,
}

export type PassDefinition = {
	passId: number,
	basePrice: number,
	nameText: string,
	descText: string,
	-- Server-set player attribute that marks ownership in both places.
	attribute: string,
	coinMultiplier: number?,
	extraBraceletSlots: number?,
	ribbon: RibbonKind?,
	icon: string,
}

-- Gift developer products by item key; see GIFT_PRODUCTS below.
local GIFT_PRODUCTS: { [string]: number } = {
	StarterPack = 0,
	CoinsPouch = 0,
	CoinsCrate = 0,
	CoinsPod = 0,
	CoinsFreighter = 0,
	CoinsShipment = 0,
	Lucky1 = 0,
	Lucky5 = 0,
	Lucky15 = 0,
	TwoTimesCoins = 0,
	VIP = 0,
	BraceletSlot = 0,
}

local GIFT_FALLBACK_COINS: { [string]: number } = {
	StarterPack = 975,
	TwoTimesCoins = 872,
	VIP = 622,
	BraceletSlot = 497,
}

local function product(value: ProductDefinition): ProductDefinition
	return table.freeze(value)
end

local function pass(value: PassDefinition): PassDefinition
	return table.freeze(value)
end

local PRODUCTS: { [string]: ProductDefinition } = {
	StarterPack = product({
		productId = 3729478708,
		kind = "Starter",
		coins = 750,
		lucky = 3,
		basePrice = 99,
		nameText = "Starter Pack",
		icon = "rbxassetid://113049775651254",
	}),
	DealCoinsSmall = product({
		productId = 3729479163,
		kind = "Deal",
		coins = 300,
		lucky = 0,
		basePrice = 49,
		nameText = "300 Coins",
		compareText = "Usually 125 Coins\nfor the same price",
		icon = "rbxassetid://128092378212953",
	}),
	DealLucky = product({
		productId = 3729479342,
		kind = "Deal",
		coins = 0,
		lucky = 5,
		basePrice = 99,
		nameText = "5 Lucky Rerolls",
		compareText = "Usually 119 Robux",
		icon = "rbxassetid://128092378212953",
	}),
	DealCoinsLarge = product({
		productId = 3729479514,
		kind = "Deal",
		coins = 650,
		lucky = 0,
		basePrice = 99,
		nameText = "650 Coins",
		compareText = "Usually 275 Coins\nfor the same price",
		icon = "rbxassetid://128092378212953",
	}),
	DealMixed = product({
		productId = 3729479652,
		kind = "Deal",
		coins = 400,
		lucky = 2,
		basePrice = 99,
		nameText = "400 Coins + 2 Lucky",
		compareText = "Usually 275 Coins\nfor the same price",
		icon = "rbxassetid://128092378212953",
	}),
	CoinsPouch = product({
		productId = 3729479782,
		kind = "Coins",
		coins = 125,
		lucky = 0,
		basePrice = 49,
		nameText = "Pouch",
		icon = "rbxassetid://84725986180129",
	}),
	CoinsCrate = product({
		productId = 3729479974,
		kind = "Coins",
		coins = 275,
		lucky = 0,
		basePrice = 99,
		nameText = "Supply Crate",
		burstText = "+10%",
		icon = "rbxassetid://88987651551864",
	}),
	CoinsPod = product({
		productId = 3729480165,
		kind = "Coins",
		coins = 750,
		lucky = 0,
		basePrice = 249,
		nameText = "Cargo Pod",
		burstText = "+20%",
		ribbon = "Popular",
		icon = "rbxassetid://76551818692329",
	}),
	CoinsFreighter = product({
		productId = 3729480306,
		kind = "Coins",
		coins = 1600,
		lucky = 0,
		basePrice = 499,
		nameText = "Freighter",
		burstText = "+28%",
		icon = "rbxassetid://108968430382837",
	}),
	CoinsShipment = product({
		productId = 3729480428,
		kind = "Coins",
		coins = 3400,
		lucky = 0,
		basePrice = 999,
		nameText = "ISS Shipment",
		burstText = "+36%",
		ribbon = "BestValue",
		icon = "rbxassetid://79929031731801",
	}),
	Lucky1 = product({
		productId = 3729480604,
		kind = "Lucky",
		coins = 0,
		lucky = 1,
		basePrice = 29,
		nameText = "x1",
		icon = "rbxassetid://112700250179635",
	}),
	Lucky5 = product({
		productId = 3729480719,
		kind = "Lucky",
		coins = 0,
		lucky = 5,
		basePrice = 119,
		nameText = "x5",
		burstText = "18%\nOFF",
		icon = "rbxassetid://73711962476448",
	}),
	Lucky15 = product({
		productId = 3729480860,
		kind = "Lucky",
		coins = 0,
		lucky = 15,
		basePrice = 299,
		nameText = "x15",
		burstText = "31%\nOFF",
		icon = "rbxassetid://107907097149604",
	}),
}

local PASSES: { [string]: PassDefinition } = {
	TwoTimesCoins = pass({
		passId = 2075145916,
		basePrice = 349,
		nameText = "2x Coins",
		descText = "Doubles the coins you earn in runs from rescues and supply caches.",
		attribute = "ShopPass_TwoTimesCoins",
		coinMultiplier = 2,
		ribbon = "Popular",
		icon = "rbxassetid://76897957732290",
	}),
	VIP = pass({
		passId = 2076093885,
		basePrice = 249,
		nameText = "VIP",
		descText = "A gold VIP tag in the lobby and +10% coins from runs.",
		attribute = "ShopPass_VIP",
		coinMultiplier = 1.1,
		icon = "rbxassetid://72080051492745",
	}),
	BraceletSlot = pass({
		passId = 2075325863,
		basePrice = 199,
		nameText = "+1 Bracelet Slot",
		descText = "One more storage slot on every bracelet tier.",
		attribute = "ShopPass_BraceletSlot",
		extraBraceletSlots = 1,
		icon = "rbxassetid://86643656193484",
	}),
}

return table.freeze({
	ENABLED = true,
	TABS = table.freeze({ "Featured", "Coins", "Passes", "Lucky", "Codes" }),
	PRODUCTS = table.freeze(PRODUCTS),
	STARTER_PACK = "StarterPack",
	-- The Starter Pack's icon where Lucky Rerolls become coins (gift and coins only).
	STARTER_PACK_RESTRICTED_ICON = "rbxassetid://106233814114728",
	-- Today's deal is DEAL_POOL[day % #DEAL_POOL + 1], so two days in a row differ.
	DEAL_POOL = table.freeze({ "DealCoinsSmall", "DealLucky", "DealCoinsLarge", "DealMixed" }),
	COIN_PACKS = table.freeze({ "CoinsPouch", "CoinsCrate", "CoinsPod", "CoinsFreighter", "CoinsShipment" }),
	LUCKY_PACKS = table.freeze({ "Lucky1", "Lucky5", "Lucky15" }),
	PASSES = table.freeze(PASSES),
	PASS_ORDER = table.freeze({ "TwoTimesCoins", "VIP", "BraceletSlot" }),
	-- Where paid random items are banned, each Lucky Reroll in a grant becomes
	-- this many coins (about the coin value of 29 Robux).
	LUCKY_COIN_VALUE = 75,
	RECEIPT_HISTORY_MAX = 100,
	MAX_PURCHASE_ID_BYTES = 100,
	-- ShopNetwork and ClassNetwork send the count as a uint16: keep it under 65536.
	MAX_LUCKY_REROLLS = 9999,
	-- Redeeming stops here rather than dropping old codes (a dropped code could be reused).
	MAX_REDEEMED_CODES = 200,
	-- Same ceiling PlayerDataService.normalizeData clamps StarDust to.
	MAX_STAR_DUST = 9_000_000_000_000,
	CODE = table.freeze({
		MAX_LENGTH = 24,
		MAX_INPUT_BYTES = 64,
		TRIES = 5,
		WINDOW_SECONDS = 60,
		COOLDOWN_SECONDS = 1,
	}),
	SYNC_COOLDOWN_SECONDS = 0.2,
	POLICY = table.freeze({ RETRIES = 3, RETRY_SECONDS = 2 }),
	PASS_CHECK = table.freeze({ RETRIES = 3, RETRY_SECONDS = 2, BACKGROUND_RETRY_SECONDS = 60 }),
	DELIVERY_TIMEOUT_SECONDS = 15,
	-- Gifting (docs/specs/lobby-shop-gifting.md). Each giftable item has its own
	-- "Gift: <item>" developer product at the item's price; 0 hides its Gift
	-- button. Keys are product keys and pass keys. The Daily Deal isn't giftable.
	GIFT_PRODUCTS = table.freeze(GIFT_PRODUCTS),
	GIFT = table.freeze({
		-- How long the buyer's saved "who is this for" stays valid. Every gift
		-- prompt saves a fresh one, so a long window only helps late receipts.
		INTENT_SECONDS = 3600,
		-- Received gift ids kept, so a resent gift message applies once.
		HISTORY_MAX = 100,
		-- Unseen "X gifted you" notices kept for the next lobby visit.
		NOTICES_MAX = 10,
		COOLDOWN_SECONDS = 1,
		MAX_NAME_BYTES = 64,
		-- A gift intent with no purchase seen on this server can be replaced after
		-- this long (the player closed the prompt and the close went unseen).
		PROMPT_GRACE_SECONDS = 120,
		-- Gift receipts bound to a recipient but not yet sent; never this many in
		-- practice, since each is cleared when its message is sent.
		SENDING_MAX = 100,
		-- Coins per Robux for a gift that comes back to its buyer as coins (a
		-- Starter Pack they already have): the coin packs' base rate, so buying
		-- "Gift: Starter Pack" for yourself is never a cheap coin pack.
		COINS_PER_ROBUX = 2.5,
		-- How often a pass gift checks whether the recipient's pass check is done
		-- (so a pass they already own becomes coins).
		APPLY_POLL_SECONDS = 0.2,
		-- What a gift becomes when the recipient can no longer take it (bought the
		-- Starter Pack or got the pass meanwhile): the coin-only Starter Pack, and
		-- each pass's price at 2.5 coins per Robux.
		FALLBACK_COINS = table.freeze(GIFT_FALLBACK_COINS),
	}),
	-- Uploaded 2026-11-07 from the Figma "Roblox export (256 px)" sheet; PNG copies
	-- are in assets/ui/icons/shop/png/ and the SVG sources one folder up.
	ART = table.freeze({
		TAB_FEATURED = "rbxassetid://106778681920590",
		TAB_COINS = "rbxassetid://122702067758564", -- the lobby artist's coin
		TAB_PASSES = "rbxassetid://72080051492745",
		TAB_LUCKY = "rbxassetid://131476459944018",
		TAB_CODES = "rbxassetid://136206556053391",
		COIN = "rbxassetid://122702067758564",
		ROBUX = "rbxassetid://86564482568056", -- the lobby artist's Robux hexagon
		PLUS = "rbxassetid://93700288202576",
		LUCKY = "rbxassetid://131476459944018",
		STAR = "rbxassetid://106778681920590",
		CLOCK = "rbxassetid://126281429302338",
		BURST = "rbxassetid://95126250815973",
		GLINT = "rbxassetid://119296172898183",
		-- The Gift button and notice icon (assets/ui/icons/shop/png/Gift.png).
		GIFT = "rbxassetid://119602194634605",
		RAYS = "rbxassetid://86719103207689",
		PATTERN = "rbxassetid://119525437042782",
	}),
	-- Studio only: treat the tester as being in a region that bans paid random items.
	STUDIO_FORCE_RANDOM_RESTRICTED = false,
})
