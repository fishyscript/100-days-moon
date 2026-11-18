--!strict

-- Lobby side of daily quests (docs/specs/lobby-quests.md "Server and client
-- split"): sends each player their three quests and progress, and pays
-- claims. Progress itself is counted in runs (QuestTrackingSystem).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local QuestNetwork = require(ReplicatedStorage.Shared.Modules.QuestNetwork)
local QuestRules = require(ReplicatedStorage.Shared.Modules.QuestRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)

type Limits = {
	lastSync: number,
	-- Per quest: claims of different quests don't wait for each other's save.
	lastClaim: { [string]: number },
}

local QuestSystem = {
	Priority = 16,
}

local Packets = QuestNetwork.Packets
local Action = QuestNetwork.Action
local ResultCode = QuestNetwork.ResultCode
local MAX_UINT16 = 65535

local limitsByPlayer: { [Player]: Limits } = {}
local initialized = false

local function limits(player: Player): Limits
	local current = limitsByPlayer[player]
	if current == nil then
		current = { lastSync = -math.huge, lastClaim = {} }
		limitsByPlayer[player] = current
	end
	return current
end

-- Moves the player's quests to today (paying a stale day's finished quests),
-- then sends them. A rollover payment republishes the profile for the coins.
function QuestSystem.Publish(player: Player)
	if player.Parent ~= Players or not PlayerDataService.IsReady(player) then
		return
	end
	local paid = 0
	local now = os.time()
	PlayerDataService.UpdateQuests(player, function(data): boolean
		paid = QuestRules.EnsureDay(data, player.UserId, now)
		return paid > 0
	end)
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return
	end
	local quests = QuestRules.Normalize(data.Quests)
	local rows = {}
	for _, view in QuestRules.GetQuests(quests, player.UserId) do
		table.insert(rows, {
			id = view.id,
			progress = math.min(view.progress, MAX_UINT16),
			target = math.min(view.target, MAX_UINT16),
			reward = view.reward,
			claimed = view.claimed,
		})
	end
	Packets.QuestSnapshot.sendTo({
		day = math.max(0, quests.Day),
		nextResetAt = QuestRules.GetNextResetAt(now),
		quests = rows,
	}, player)
	if paid > 0 then
		-- Republishing reaches this function again with nothing left to pay.
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.Quest
		)
		PlayerDataService.PublishSnapshot(player)
	end
end

local function sendResult(player: Player, requestId: number, result: number, reward: number?)
	if player.Parent ~= Players then
		return
	end
	Packets.QuestResult.sendTo({ requestId = requestId, result = result, reward = reward or 0 }, player)
end

local function claim(player: Player, requestId: number, questId: any)
	if type(questId) ~= "string" or #questId > 64 or QuestConfig.POOL[questId] == nil then
		sendResult(player, requestId, ResultCode.Invalid)
		return
	end
	local state = limits(player)
	local clock = os.clock()
	if clock - (state.lastClaim[questId] or -math.huge) < QuestConfig.CLAIM_COOLDOWN_SECONDS then
		sendResult(player, requestId, ResultCode.RateLimited)
		return
	end
	state.lastClaim[questId] = clock
	local result: QuestRules.ClaimResult = "Invalid"
	local reward = 0
	local rolloverPaid = 0
	local day = -1
	PlayerDataService.UpdateQuests(player, function(data): boolean
		result, reward, rolloverPaid = QuestRules.Claim(data, player.UserId, questId, os.time())
		day = QuestRules.Normalize(data.Quests).Day
		return result == "Claimed" or rolloverPaid > 0
	end)
	if result == "Expired" and rolloverPaid > 0 then
		-- Yesterday's finished quest: the rollover just paid it, so answer as paid.
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.Quest
		)
		PlayerDataService.PublishSnapshot(player)
		sendResult(player, requestId, ResultCode.Claimed, rolloverPaid)
		QuestSystem.Publish(player)
		return
	end
	if result ~= "Claimed" then
		local code = (ResultCode :: any)[result] or ResultCode.Invalid
		sendResult(player, requestId, code)
		QuestSystem.Publish(player)
		return
	end
	CoinFlowAnalytics.Tag(
		player,
		AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
		AnalyticsConfig.ECONOMY.SKUS.Quest
	)
	PlayerDataService.PublishSnapshot(player)
	local saved = PlayerDataService.SaveAndConfirm(player, PlayerDataService.GetQuestClaimMarker(day, questId))
	-- On a failed save the claim stays in memory, so it can't pay twice; the
	-- autosave keeps it.
	sendResult(player, requestId, if saved then ResultCode.Claimed else ResultCode.SaveFailed, reward)
	QuestSystem.Publish(player)
end

-- Sends everyone's new quests when the UTC day turns over.
local function watchMidnight()
	while true do
		local now = os.time()
		task.wait(math.max(1, QuestRules.GetNextResetAt(now) - now + 1))
		for _, player in Players:GetPlayers() do
			task.spawn(QuestSystem.Publish, player)
		end
	end
end

function QuestSystem.Init()
	if initialized then
		return
	end
	initialized = true
	Packets.QuestRequest.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		local requestId = request.requestId
		if type(requestId) ~= "number" or requestId < 1 or requestId % 1 ~= 0 then
			return
		end
		if not PlayerDataService.IsReady(player) then
			sendResult(player, requestId, ResultCode.NotReady)
			return
		end
		if request.action == Action.Sync then
			local state = limits(player)
			local clock = os.clock()
			if clock - state.lastSync < QuestConfig.SYNC_COOLDOWN_SECONDS then
				return
			end
			state.lastSync = clock
			QuestSystem.Publish(player)
		elseif request.action == Action.Claim then
			claim(player, requestId, request.questId)
		end
	end)
	-- Profile loads and changes (a run's progress arriving with settlement,
	-- coins spent) refresh the panel.
	PlayerDataService.OnSnapshotChanged(function(player: Player)
		if PlayerDataService.IsReady(player) then
			QuestSystem.Publish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		limitsByPlayer[player] = nil
	end)
	if RunService:IsStudio() then
		local function watchStudioComplete(player: Player)
			player:GetAttributeChangedSignal(QuestConfig.STUDIO_COMPLETE_ATTRIBUTE):Connect(function()
				PlayerDataService.UpdateQuests(player, function(data): boolean
					local now = os.time()
					QuestRules.EnsureDay(data, player.UserId, now)
					for _, id in QuestRules.PickQuests(player.UserId, QuestRules.GetDay(now)) do
						local definition = QuestConfig.POOL[id]
						QuestRules.AddProgress(data, player.UserId, definition.kind, definition.target, now)
					end
					return true
				end)
				QuestSystem.Publish(player)
			end)
		end
		Players.PlayerAdded:Connect(watchStudioComplete)
		for _, player in Players:GetPlayers() do
			watchStudioComplete(player)
		end
	end
end

function QuestSystem.Start()
	task.spawn(watchMidnight)
end

return QuestSystem
