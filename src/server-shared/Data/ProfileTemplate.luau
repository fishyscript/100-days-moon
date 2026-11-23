--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassStockRules = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local QuestRules = require(ReplicatedStorage.Shared.Modules.QuestRules)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

export type PlayerSettings = {
	ReducedHudMotion: boolean,
	MusicVolume: number,
	SoundEffectsVolume: number,
	PerformanceMode: boolean,
	-- False until the player flips the toggle; until then each device picks its own default.
	PerformanceModeChosen: boolean,
	CameraShake: boolean,
	-- Touch camera turn multiplier; added without a SchemaVersion bump (Reconcile fills it).
	CameraSensitivity: number,
	-- The way-back-to-base marker (QA hotfix 5); added without a SchemaVersion bump (Reconcile fills it).
	ReturnWaypoint: boolean,
}

export type PendingRunRecap = {
	runId: string,
	result: "Won" | "Lost" | "Departed",
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDust: number,
	occurredAt: number,
}

export type PlayerProfileData = {
	SchemaVersion: number,
	Currencies: {
		StarDust: number,
	},
	Stats: {
		RunsPlayed: number,
		Wins: number,
		BestDay: number,
		TotalAstronautsReturned: number,
		TotalEnemyKills: number,
	},
	Settings: PlayerSettings,
	Tutorial: {
		Version: number,
		Status: string,
		CompletedMask: number,
		ObservedMask: number,
		FirstContactComplete: boolean,
		RewardState: string,
	},
	Classes: {
		Owned: { [string]: boolean },
		Equipped: string,
		Revision: number,
	},
	ClassShop: ClassStockRules.StockState,
	Unlocks: { [string]: boolean },
	RecentSettledRunIds: { string },
	RecentAcknowledgedRunRecapIds: { string },
	PendingRunRecap: PendingRunRecap?,
	-- Items & Aliens Index; added without a SchemaVersion bump (Reconcile fills it).
	Index: IndexRules.IndexData,
	-- Lobby shop (docs/specs/lobby-shop.md); also added by Reconcile without a bump.
	Shop: ShopRules.ShopData,
	Quests: QuestRules.QuestData,
	DailyRewards: DailyRewardRules.DailyData,
}

local function createSettings(): PlayerSettings
	local defaults = GameConfig.FOUNDATION.SETTINGS.DEFAULTS
	return {
		ReducedHudMotion = defaults.ReducedHudMotion,
		MusicVolume = defaults.MusicVolume,
		SoundEffectsVolume = defaults.SoundEffectsVolume,
		PerformanceMode = defaults.PerformanceMode,
		PerformanceModeChosen = false,
		CameraShake = defaults.CameraShake,
		CameraSensitivity = defaults.CameraSensitivity,
		ReturnWaypoint = defaults.ReturnWaypoint,
	}
end

local function create(): PlayerProfileData
	return {
		SchemaVersion = 3,
		Currencies = {
			StarDust = 0,
		},
		Stats = {
			RunsPlayed = 0,
			Wins = 0,
			BestDay = 0,
			TotalAstronautsReturned = 0,
			TotalEnemyKills = 0,
		},
		Settings = createSettings(),
		Tutorial = {
			Version = 3,
			Status = "NotStarted",
			CompletedMask = 0,
			ObservedMask = 0,
			FirstContactComplete = false,
			RewardState = "Eligible",
		},
		Classes = {
			Owned = {
				Astronaut = true,
			},
			Equipped = "Astronaut",
			Revision = 0,
		},
		ClassShop = { Day = -1, RollSerial = 0, Available = {} },
		Unlocks = {},
		RecentSettledRunIds = {},
		RecentAcknowledgedRunRecapIds = {},
		PendingRunRecap = nil,
		Index = IndexRules.CreateEmpty(),
		Shop = ShopRules.CreateDefault(),
		Quests = QuestRules.CreateDefault(),
		DailyRewards = DailyRewardRules.CreateDefault(),
	}
end

return table.freeze({
	Create = create,
})
