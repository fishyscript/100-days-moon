--!strict

-- Lobby shop screen tuning (docs/specs/lobby-shop.md "UI handoff" and its
-- Motion table). The catalog and limits live in ShopConfig; this file holds
-- only what the client draws: GUI names, timings, motion and player-facing text.

local UI = table.freeze({
	GUI_NAME = "ShopUI",
	-- ShopF is built at this size in offsets (tools/ui/build-shop-ui.luau);
	-- FitScale grows it to FIT_FRACTION of the safe area, at most MAX_WIDTH wide.
	DESIGN_WIDTH = 796,
	DESIGN_HEIGHT = 374,
	FIT_FRACTION = 0.94,
	MAX_WIDTH = 1400,
	MIN_FIT_SCALE = 0.1,
	-- Open: scale up from OPEN_FROM_SCALE of the fit with Back Out; close: quick shrink.
	OPEN_SECONDS = 0.2,
	OPEN_FROM_SCALE = 0.9,
	-- A new fit while open (window resize) eases in over this long; smaller changes are ignored.
	REFIT_SECONDS = 0.15,
	FIT_EPSILON = 0.001,
	CLOSE_SECONDS = 0.12,
	DIM_TRANSPARENCY = 0.5,
	PRESS_SECONDS = 0.08,
	PRESS_SCALE = 0.95,
	COUNT_UP_SECONDS = 0.4,
	TOAST_SECONDS = 2.6,
	-- "X gifted you" notices (ShopNoticeUI), shown with the shop open or closed.
	NOTICE_GUI_NAME = "ShopNoticeUI",
	NOTICE_SECONDS = 4,
	-- How long a notice that arrived before ShopNoticeUI waits for it.
	NOTICE_GUI_WAIT_SECONDS = 30,
	-- A Gift button or SEND GIFT that's waiting.
	GIFT_BUSY_TRANSPARENCY = 0.4,
	-- A picker row's name sits higher when a reason line shows under it.
	PICKER_NAME_Y = 13,
	PICKER_NAME_Y_WITH_REASON = 6,
	PICKER_NAME_COLOR = Color3.fromHex("2D2D2C"),
	PICKER_UNAVAILABLE_COLOR = Color3.fromHex("6B6F78"),
	TOAST_FADE_SECONDS = 0.2,
	TOAST_POP_FROM_SCALE = 0.6,
	-- How long an Open waits for the class menu or party picker to finish closing.
	PENDING_OPEN_SECONDS = 3,
	-- A purchase prompt that never reports back frees its button after this.
	PROMPT_TIMEOUT_SECONDS = 60,
	-- Retry the first Sync until a snapshot arrives.
	SYNC_RETRY_SECONDS = 2,
	-- Deal timer refresh while the shop is open.
	TIMER_TICK_SECONDS = 1,
	REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
	-- The LobbyHUD Shop button's "!" always shows (human, chat, 2026-11-08:
	-- "permanently on the shop"). False brings back the Featured rule: an
	-- unbought Starter Pack or deal while Featured is unseen this session.
	HUD_ALERT_ALWAYS = true,
	-- Studio only: show products and passes whose id is still 0 at their base
	-- price, so the screen can be checked before the Creator Dashboard ids exist.
	-- Buying one shows UNSET_PRODUCT instead of a prompt.
	STUDIO_PREVIEW_UNSET = true,
	-- Studio only: set this player attribute to a page name ("Featured",
	-- "Coins", "Passes", "Lucky", "Codes") to open the shop there, e.g. from
	-- the server command bar, to reach a page no button opens directly.
	STUDIO_OPEN_ATTRIBUTE = "StudioShopOpen",
	-- Card colours (top, bottom, stroke) for the best-value coin pack; the
	-- template is built with the normal grey ones.
	CARD_NORMAL = table.freeze({
		Color3.fromHex("40444D"),
		Color3.fromHex("222429"),
		Color3.fromHex("C9CDD4"),
	}),
	CARD_BEST = table.freeze({
		Color3.fromHex("2D6E54"),
		Color3.fromHex("143327"),
		Color3.fromHex("33F0A0"),
	}),
	RIBBON_RED = Color3.fromHex("E5243B"),
	RIBBON_GOLD = Color3.fromHex("FFD31F"),
	RIBBON_TEXT_LIGHT = Color3.fromHex("FFFFFF"),
	RIBBON_TEXT_DARK = Color3.fromHex("040435"),
	TIMER_COLOR = Color3.fromHex("FFDE71"),
	TIMER_URGENT_COLOR = Color3.fromHex("E5243B"),
	RESULT_OK_COLOR = Color3.fromHex("1E8A1A"),
	RESULT_BAD_COLOR = Color3.fromHex("C0392B"),
})

-- The numbered tweens of the spec's Motion table. Loops run only while the
-- shop is open, on the visible page; reduced motion shows end states only.
local MOTION = table.freeze({
	-- 1 AlertF pulse and wiggle.
	ALERT_SCALE = 1.2,
	ALERT_SECONDS = 0.3,
	ALERT_PERIOD_SECONDS = 1.6,
	ALERT_WIGGLE_DEGREES = 10,
	-- 2 Rays spin.
	RAYS_SPIN_SECONDS = 14,
	-- 3 Icon bob (featured and best-value cards) and its shadow.
	BOB_PIXELS = 4,
	BOB_SECONDS = 1.6,
	SHADOW_SCALE = 0.85,
	-- 4 Glint twinkle.
	GLINT_SECONDS = 0.7,
	GLINT_TURN_DEGREES = 90,
	GLINT_WAIT_MIN_SECONDS = 1.5,
	GLINT_WAIT_MAX_SECONDS = 3,
	-- 5 Burst wobble and pop-in.
	BURST_FROM_DEGREES = -12,
	BURST_TO_DEGREES = -4,
	BURST_WOBBLE_SECONDS = 1.2,
	BURST_POP_SCALE = 1.15,
	BURST_POP_SECONDS = 0.25,
	-- 6 Buy button sweep.
	SWEEP_SECONDS = 0.6,
	SWEEP_PERIOD_SECONDS = 3,
	SWEEP_STAGGER_SECONDS = 0.3,
	-- 7 Ribbon drop.
	RIBBON_DROP_PIXELS = 8,
	RIBBON_SECONDS = 0.25,
	-- 8 Deal timer urgency.
	TIMER_URGENT_SECONDS = 3600,
	TIMER_PULSE_SCALE = 1.06,
	TIMER_PULSE_SECONDS = 0.25,
	-- 9 Card cascade on a page switch.
	CARD_RISE_PIXELS = 10,
	CARD_SECONDS = 0.2,
	CARD_STAGGER_SECONDS = 0.04,
	-- 10 Balance count-up icon pop.
	ICON_POP_SCALE = 1.25,
	ICON_POP_SECONDS = 0.2,
	-- 11 Tab press and selected icon pop.
	TAB_ICON_POP_SCALE = 1.2,
	TAB_ICON_POP_SECONDS = 0.15,
})

local COPY = table.freeze({
	TITLES = table.freeze({
		Featured = "FEATURED",
		Coins = "COIN PACKS",
		Passes = "GAME PASSES",
		Lucky = "LUCKY REROLLS",
		Codes = "CODES",
	}),
	PRICE_LOADING = "...",
	BUYING = "...",
	DELIVERING = "Delivering...",
	ARRIVING_SOON = "Your purchase will arrive shortly",
	UNSET_PRODUCT = "Not on sale yet",
	DEAL_TIMER = "Ends in %s",
	DEAL_BOUGHT = "BOUGHT · NEW DEAL IN %s",
	COINS_LINE = "%s Coins",
	LUCKY_LINE = "%s Lucky Rerolls",
	LUCKY_LINE_ONE = "1 Lucky Reroll",
	LUCKY_AMOUNT = "x%s",
	TOAST_COINS = "+%s Coins",
	TOAST_LUCKY = "+%s Lucky",
	TOAST_PASS = "%s unlocked!",
	STARTER_RIBBON = "ONE TIME ONLY",
	STARTER_PURCHASED = "PURCHASED",
	DEAL_RIBBON = "NEW TODAY!",
	RIBBONS = table.freeze({
		Popular = "POPULAR",
		BestValue = "BEST VALUE",
	}),
	ODDS_PERCENT = "%d%%",
	CODE_EMPTY = "Type a code first",
	CODE_SENDING = "Checking...",
	CODE_RESULTS = table.freeze({
		Granted = "Code redeemed!",
		AlreadyUsed = "You already used this code",
		Expired = "This code has expired",
		Invalid = "That code doesn't exist",
		RateLimited = "Too many tries. Wait a moment",
		NotReady = "Still loading. Try again in a moment",
		SaveFailed = "Couldn't save. Try again soon",
	}),
	CODE_REWARD = "Code redeemed! %s",
	-- Gifting (docs/specs/lobby-shop-gifting.md "What players see").
	GIFT = table.freeze({
		PICK = "Pick who gets it",
		CONFIRM = "Gift to %s for",
		EMPTY = "Invite friends to send them gifts",
		OWNS_PASS = "Already owns it",
		CHECKING = "Checking...",
		SENDING = "Sending your gift...",
		SENT = "Gift sent to %s!",
		SENT_SOMEONE = "Gift sent!",
		RECEIVED = "%s gifted you %s!",
		RETURNED = "Your gift couldn't be sent, so it's yours",
		UNSET = "Not on sale yet",
		PROMPT_FAILED = "Couldn't open the purchase. Try again",
		COINS = "%s Coins",
		RESULTS = table.freeze({
			Refused = "That can't be gifted",
			RecipientLeft = "They left the server",
			NotReady = "Still loading. Try again in a moment",
			SaveFailed = "Couldn't save. Try again",
			RateLimited = "Wait a moment",
			Owned = "Already owns it",
			HasStarter = "Already has it",
			Restricted = "Not available in their region",
			Busy = "Your last gift is still on its way",
		}),
	}),
})

return table.freeze({
	UI = UI,
	MOTION = MOTION,
	COPY = COPY,
})
