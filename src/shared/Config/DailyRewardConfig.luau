--!strict
-- Lobby Daily Rewards (docs/specs/lobby-daily-rewards.md): a 7-day track, one claim per
-- UTC day, that pauses on missed days and repeats after Day 7. Day 7 grants the Pioneer
-- class in the first week; repeat weeks pay Lucky Rerolls in its place.

export type RewardKind = "Coins" | "Lucky" | "Class"

export type RewardSlot = {
	kind: RewardKind,
	-- Coins or Lucky Rerolls paid; 0 for a class.
	amount: number,
	classId: string?,
	-- The name shown for a class slot; coin and Lucky names come from COPY formats.
	name: string?,
	-- Icon keys into ICONS. A Lucky slot's restrictedIcon shows where Lucky Rerolls pay
	-- out as coins (ShopRules.ConvertGrant).
	icon: string,
	restrictedIcon: string?,
}

export type DayDefinition = {
	slots: { RewardSlot },
	-- Paid instead once the class on this day is owned (Day 7 after the first week).
	repeatSlots: { RewardSlot }?,
}

local function coins(amount: number, icon: string): RewardSlot
	return table.freeze({ kind = "Coins" :: RewardKind, amount = amount, icon = icon })
end

local function lucky(amount: number, icon: string, restrictedIcon: string): RewardSlot
	return table.freeze({
		kind = "Lucky" :: RewardKind,
		amount = amount,
		icon = icon,
		restrictedIcon = restrictedIcon,
	})
end

local function class(classId: string, name: string, icon: string): RewardSlot
	return table.freeze({ kind = "Class" :: RewardKind, amount = 0, classId = classId, name = name, icon = icon })
end

local function day(slots: { RewardSlot }, repeatSlots: { RewardSlot }?): DayDefinition
	return table.freeze({
		slots = table.freeze(slots),
		repeatSlots = if repeatSlots ~= nil then table.freeze(repeatSlots) else nil,
	})
end

return table.freeze({
	ENABLED = true,
	DAY_COUNT = 7,
	-- The track approved 2026-11-08 ("Approve as drafted"), cut by the economy rebalance
	-- (docs/specs/economy-rebalance.md, approved 2026-11-22): coins 100/200/300/500 became
	-- 50/75/100/200, and Lucky Rerolls 1/2/3/5 became 1/1/2/3, so free rerolls don't
	-- replace the Lucky packs. The Lucky icons follow the new counts.
	DAYS = table.freeze({
		day({ coins(50, "CoinsHandful") }),
		day({ lucky(1, "LuckyToken", "CoinsHandful") }),
		day({ coins(75, "CoinsStack") }),
		day({ lucky(1, "LuckyToken", "CoinsHandful") }),
		day({ coins(100, "CoinsTower") }),
		day({ lucky(2, "LuckyPair", "CoinsStack") }),
		day(
			{ class("Pioneer", "Pioneer Class", "PioneerEmblem"), coins(200, "CoinsCrate") },
			{ lucky(3, "LuckyTrio", "CoinsStack"), coins(200, "CoinsCrate") }
		),
	} :: { DayDefinition }),
	-- rbxassetid images for each icon key; an empty one keeps the artist's placeholder art.
	-- Drawn in Figma (section "Daily Rewards (draft)"), approved in chat on 2026-11-08
	-- ("Approve icons") and uploaded through Studio. Sources: assets/ui/icons/daily/.
	ICONS = table.freeze({
		CoinsHandful = "rbxassetid://94230256966585",
		CoinsStack = "rbxassetid://122161455806847",
		CoinsTower = "rbxassetid://78595047378217",
		CoinsCrate = "rbxassetid://80801562336189",
		LuckyToken = "rbxassetid://131476459944018",
		LuckyPair = "rbxassetid://114129216211001",
		LuckyTrio = "rbxassetid://113608720165422",
		LuckyBundle = "rbxassetid://87309152153255",
		PioneerEmblem = "rbxassetid://110746642528346",
		ClaimedCheck = "rbxassetid://89664041146329",
	} :: { [string]: string }),
	CLAIM_COOLDOWN_SECONDS = 0.5,
	SYNC_COOLDOWN_SECONDS = 0.2,
	-- A claim waits this long for the region check before paying; an unknown region is
	-- treated as restricted, so Lucky Rerolls pay as coins.
	POLICY_WAIT_SECONDS = 5,
	-- Studio only: changing this player attribute moves the player's "today" one day on,
	-- so a whole week can be claimed in one Play.
	STUDIO_NEXT_DAY_ATTRIBUTE = "StudioDailyNextDay",
	COPY = table.freeze({
		COINS_FORMAT = "%s Coins",
		-- The header line right after a claim.
		PAYOUT_COINS_FORMAT = "+%s Coins",
		PAYOUT_LUCKY_FORMAT = "+%s Lucky",
		DURATION = "%dh %02dm %02ds",
		LUCKY_ONE = "1 Lucky Reroll",
		LUCKY_FORMAT = "%s Lucky Rerolls",
		NEXT_CLAIM_FORMAT = "Next Claim In: %s",
		READY = "Ready to claim!",
		CLAIM = "CLAIM DAILY REWARD!",
		-- The next claim comes at the UTC reset (DailyRewardRules.GetNextResetAt), which can be
		-- minutes away, so the button names the wait instead of "come back tomorrow" (QA hotfix 9).
		CLAIMED = "CLAIMED",
		CLAIMED_NEXT_FORMAT = "CLAIMED: NEXT IN %s",
		SHORT_HOURS = "%dh %02dm",
		SHORT_MINUTES = "%dm",
		LOADING = "LOADING...",
		SAVING = "SAVING...",
		CLASS_UNLOCKED = "Pioneer unlocked! Equip it from the class menu.",
		CLAIM_FAILED = "Couldn't claim. Try again.",
	}),
	UI = table.freeze({
		GUI_NAME = "DailyRewardsSC",
		ROOT_PATH = table.freeze({ "DailyRewardsF", "Holder" }),
		TIMER_PATH = table.freeze({ "Top", "NextClaimT" }),
		CLOSE_PATH = table.freeze({ "Top", "CloseB" }),
		CLAIM_PATH = table.freeze({ "Bottom", "ClaimB" }),
		DAYS_PATH = table.freeze({ "Middle", "Days" }),
		LAST_DAY_PATH = table.freeze({ "Middle", "LastDay" }),
		DAY_NAME_FORMAT = "D%d",
		-- The claimed badge the controller adds to a card, and the dim it gets.
		CLAIMED_BADGE_NAME = "DailyClaimedI",
		CLAIMED_BADGE_SIZE = UDim2.fromScale(0.34, 0.34),
		CLAIMED_BADGE_POSITION = UDim2.fromScale(0.86, 0.14),
		CLAIMED_DIM_TRANSPARENCY = 0.45,
		-- Shown while no claim icon is uploaded yet.
		CLAIMED_FALLBACK_TEXT = "✓",
		CLAIMED_FALLBACK_COLOR = Color3.fromRGB(80, 220, 110),
		CLAIMED_FALLBACK_FONT = Enum.Font.GothamBlack,
		-- How long a claim's payout ("+200 Coins") holds the header line before the timer
		-- returns, and how long the class unlock message holds.
		PAYOUT_SECONDS = 2.5,
		CLASS_UNLOCK_SECONDS = 4,
		TIMER_UPDATE_SECONDS = 1,
		-- After joining, the screen waits this long for the loading screen, recap and
		-- menus before opening itself, and gives up after GIVE_UP seconds.
		AUTO_OPEN_DELAY_SECONDS = 2,
		AUTO_OPEN_GIVE_UP_SECONDS = 60,
		CLOSE_ACTION_NAME = "DailyRewardsClose",
		CLOSE_KEY_CODE = Enum.KeyCode.ButtonB,
		CLIENT_REQUEST_TIMEOUT_SECONDS = 15,
		-- Other screens that hold the auto-open: player attributes set while they show,
		-- ScreenGuis that are enabled while open, and panels that are visible while open.
		-- The run recap and an active-run rejoin offer come first after a run.
		BLOCKING_ATTRIBUTES = table.freeze({
			"ClassMenuActive",
			"LobbyQueueSelectionActive",
			"PendingRunRecapAcknowledgement",
			"ActiveRunRejoinAvailable",
			-- IndexConfig HUD_BUTTON.OPEN_ATTRIBUTE (QA hotfix 8).
			"LobbyIndexOpen",
		}),
		BLOCKING_SCREEN_GUIS = table.freeze({ "ShopUI" }),
		BLOCKING_PANEL_PATHS = table.freeze({ table.freeze({ "LobbyHUD", "QuestsF" }) }),
	}),
	MOTION = table.freeze({
		OPEN_SECONDS = 0.22,
		OPEN_STYLE = Enum.EasingStyle.Back,
		OPEN_FROM_SCALE = 0.85,
		CLOSE_SECONDS = 0.14,
		CLOSE_STYLE = Enum.EasingStyle.Quad,
		-- Today's card breathes 1 -> BREATHE_SCALE and back each BREATHE_SECONDS.
		BREATHE_SCALE = 1.04,
		BREATHE_SECONDS = 1.2,
		BREATHE_STYLE = Enum.EasingStyle.Sine,
		-- Degrees per second for the Spiral behind today's and Day 7's rewards.
		SPIRAL_DEGREES_PER_SECOND = 30,
		PRESS_SCALE = 0.95,
		PRESS_SECONDS = 0.08,
		RELEASE_SECONDS = 0.18,
		RELEASE_STYLE = Enum.EasingStyle.Back,
		-- The claimed badge pops in from POP_FROM_SCALE.
		POP_FROM_SCALE = 0.2,
		POP_SECONDS = 0.3,
		POP_STYLE = Enum.EasingStyle.Back,
		SCALE_NAME = "DailyRewardsMotionScale",
	}),
})
