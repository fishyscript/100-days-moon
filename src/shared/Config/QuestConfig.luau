--!strict

-- Daily quests (docs/specs/lobby-quests.md): the pool each player's three are
-- picked from, rewards, limits, and the lobby panel's timings and text.
-- Progress counts in runs; claims happen in the lobby.

export type Tier = "Easy" | "Medium" | "Hard"

-- A gameplay event a quest counts (QuestTrackingSystem in the game place).
export type QuestKind =
	"Eat"
	| "MineHit"
	| "Fuel"
	| "Cache"
	| "Defeat"
	| "Rescue"
	| "Craft"
	| "SurviveDay"
	| "SurviveRaid"

export type QuestDefinition = {
	tier: Tier,
	kind: QuestKind,
	target: number,
	-- Short: it has to fit the row's TaskNameT on a phone.
	text: string,
}

local function quest(value: QuestDefinition): QuestDefinition
	return table.freeze(value)
end

local TIER_ORDER: { Tier } = { "Easy", "Medium", "Hard" }
-- 40 / 75 / 125 until the economy rebalance (docs/specs/economy-rebalance.md, approved 2026-11-22).
local REWARDS: { [string]: number } = { Easy = 15, Medium = 30, Hard = 50 }

local POOL: { [string]: QuestDefinition } = {
	EatMeals = quest({ tier = "Easy", kind = "Eat", target = 5, text = "Eat 5 meals" }),
	MineHits = quest({ tier = "Easy", kind = "MineHit", target = 30, text = "Land 30 mining hits" }),
	DeliverFuel = quest({ tier = "Easy", kind = "Fuel", target = 10, text = "Deliver 10 fuel" }),
	OpenCache = quest({ tier = "Easy", kind = "Cache", target = 1, text = "Open a supply cache" }),
	DefeatAliens = quest({ tier = "Medium", kind = "Defeat", target = 15, text = "Defeat 15 aliens" }),
	RescueTwo = quest({ tier = "Medium", kind = "Rescue", target = 2, text = "Rescue 2 astronauts" }),
	CraftItems = quest({ tier = "Medium", kind = "Craft", target = 3, text = "Craft 3 items" }),
	SurviveFive = quest({ tier = "Medium", kind = "SurviveDay", target = 5, text = "Survive 5 days" }),
	SurviveFifteen = quest({ tier = "Hard", kind = "SurviveDay", target = 15, text = "Survive 15 days" }),
	DefeatMany = quest({ tier = "Hard", kind = "Defeat", target = 50, text = "Defeat 50 aliens" }),
	RescueFive = quest({ tier = "Hard", kind = "Rescue", target = 5, text = "Rescue 5 astronauts" }),
	SurviveRaids = quest({ tier = "Hard", kind = "SurviveRaid", target = 2, text = "Survive 2 raids" }),
}

return table.freeze({
	-- One quest per tier, in this order on the panel.
	TIER_ORDER = table.freeze(TIER_ORDER),
	REWARDS = table.freeze(REWARDS),
	POOL = table.freeze(POOL),
	-- Same ceiling PlayerDataService.normalizeData clamps StarDust to.
	MAX_STAR_DUST = 9_000_000_000_000,
	CLAIM_COOLDOWN_SECONDS = 0.5,
	SYNC_COOLDOWN_SECONDS = 0.2,
	-- Retry the first Sync until a snapshot arrives.
	SYNC_RETRY_SECONDS = 2,
	CLAIM_TIMEOUT_SECONDS = 15,
	-- Studio only: set this player attribute (any new value) from the server
	-- command bar to finish all of today's quests, so claims can be tested in
	-- the lobby without a run.
	STUDIO_COMPLETE_ATTRIBUTE = "StudioQuestsComplete",
	UI = table.freeze({
		HUD_GUI_NAME = "LobbyHUD",
		PANEL_NAME = "QuestsF",
		-- The artist's QuestsF grows by this when it binds (LobbyPanelScale; human, 2026-11-21:
		-- "scale up the quest and settings UI").
		PANEL_SIZE_SCALE = 1.3,
		HUD_BUTTON_KEY = "Quest",
		REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion",
		OPEN_SECONDS = 0.2,
		OPEN_FROM_SCALE = 0.9,
		CLOSE_SECONDS = 0.12,
		ROW_STAGGER_SECONDS = 0.04,
		ROW_FROM_SCALE = 0.92,
		BAR_SECONDS = 0.3,
		PRESS_SECONDS = 0.08,
		PRESS_SCALE = 0.95,
		READY_PULSE_SCALE = 1.05,
		READY_PULSE_SECONDS = 0.6,
		CLAIM_POP_SCALE = 1.25,
		CLAIM_POP_SECONDS = 0.25,
		SHAKE_DEGREES = 6,
		SHAKE_SECONDS = 0.06,
		TIMER_TICK_SECONDS = 1,
	}),
	COPY = table.freeze({
		READY = "CLAIM!",
		NOT_READY = "Not Ready",
		CLAIMED = "Claimed",
		BUSY = "...",
		PROGRESS = "%d/%d",
		TIMER = "New Quests In: %s",
		DURATION = "%dh %dm %ds",
	}),
})
