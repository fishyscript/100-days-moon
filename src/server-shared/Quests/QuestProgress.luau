--!strict

-- Counts gameplay toward a player's daily quests (docs/specs/lobby-quests.md).
-- The change is made in the profile in memory and saves with the run's normal
-- saves and settlement. A day rollover on the way pays finished quests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local QuestRules = require(ReplicatedStorage.Shared.Modules.QuestRules)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(script.Parent.Parent.Analytics.CoinFlowAnalytics)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)

local QuestProgress = {}

function QuestProgress.Add(player: Player, kind: string, amount: number?)
	local paid = 0
	PlayerDataService.UpdateQuests(player, function(data): boolean
		local changed, rolloverPaid = QuestRules.AddProgress(data, player.UserId, kind, amount or 1, os.time())
		paid = rolloverPaid
		return changed or rolloverPaid > 0
	end)
	if paid > 0 then
		-- The rollover paid coins: show the new balance.
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.Quest
		)
		PlayerDataService.PublishSnapshot(player)
	end
end

return table.freeze(QuestProgress)
