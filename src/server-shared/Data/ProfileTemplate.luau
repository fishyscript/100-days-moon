--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassStockRules = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)

export type PlayerSettings = {
	ReducedHudMotion: boolean,
	MusicVolume: number,
	SoundEffectsVolume: number,
	PerformanceMode: boolean,
	CameraShake: boolean,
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
}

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
		Settings = table.clone(GameConfig.FOUNDATION.SETTINGS.DEFAULTS),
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
	}
end

return table.freeze({
	Create = create,
})
