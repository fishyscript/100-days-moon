--!strict

-- Lobby side of the Items & Aliens Index: sends the owner their saved index
-- and clears the NEW tag on entries they open (docs/specs/items-aliens-index.md),
-- paying Coins the first time each NEW card is opened (docs/specs/economy-rebalance.md).
-- Discoveries are written only by the game server's IndexSystem.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local IndexModelMeshes = require(script.Parent.Parent.Modules.IndexModelMeshes)

type RequestWindow = {
	startedAt: number,
	count: number,
}

local IndexLobbySystem = {
	Priority = 20,
}

local Packets = Network.Packets
local IndexRequestAction = Network.IndexRequestAction

local requestWindows: { [Player]: RequestWindow } = {}
local sentOnReady: { [Player]: boolean } = {}
local initialized = false

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player]
	if window == nil or now - window.startedAt >= GameConfig.NETWORK.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = { startedAt = now, count = 1 }
		return true
	end
	if window.count >= GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND then
		return false
	end
	window.count += 1
	return true
end

local function sendSnapshot(player: Player)
	local data = PlayerDataService.GetProfileData(player)
	if data == nil or player.Parent ~= Players then
		return
	end
	Packets.IndexSnapshot.sendTo({ entries = IndexRules.BuildSnapshot(data.Index) }, player)
end

-- Clearing a NEW tag and its Coins ride the autosave and EndSession instead of forcing a
-- save: they are written together, so a lost save loses both and the card pays once later.
local function markSeen(player: Player, entryId: unknown)
	if type(entryId) ~= "string" or #entryId > IndexConfig.MAX_ENTRY_ID_LENGTH or not IndexRules.IsEntry(entryId) then
		return
	end
	local id = entryId :: string
	local changed, paid = PlayerDataService.MarkIndexSeen(player, id, IndexConfig.REWARD.COINS)
	if paid > 0 then
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.IndexEntry
		)
		PlayerDataService.PublishSnapshot(player)
		Packets.IndexReward.sendTo({ entryId = id, coins = paid }, player)
	end
	if changed then
		sendSnapshot(player)
	end
end

function IndexLobbySystem.Init()
	if initialized or not IndexConfig.ENABLED then
		return
	end
	initialized = true

	local models = ReplicatedStorage:FindFirstChild(IndexConfig.MODELS.FOLDER_NAME)
	if models ~= nil then
		task.spawn(function()
			local _, failed = IndexModelMeshes.Rebuild(models, IndexConfig.MODELS.MESH_REBUILD_CONCURRENCY)
			if failed > 0 then
				warn(
					`[IndexLobbySystem] {failed} Index model meshes could not be rebuilt; they may draw at the wrong size`
				)
			end
		end)
	end

	Packets.IndexRequest.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		if not PlayerDataService.IsReady(player) or not allowRequest(player) then
			return
		end
		if request.action == IndexRequestAction.Sync then
			sendSnapshot(player)
		elseif request.action == IndexRequestAction.MarkSeen then
			markSeen(player, request.entryId)
		end
	end)

	-- The first snapshot after the profile loads; later ones answer Sync or MarkSeen.
	PlayerDataService.OnSnapshotChanged(function(player: Player)
		if not PlayerDataService.IsReady(player) then
			sentOnReady[player] = nil
		elseif not sentOnReady[player] then
			sentOnReady[player] = true
			sendSnapshot(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestWindows[player] = nil
		sentOnReady[player] = nil
	end)

	if RunService:IsStudio() then
		local function watchStudioDiscover(player: Player)
			player:GetAttributeChangedSignal(IndexConfig.STUDIO_DISCOVER_ATTRIBUTE):Connect(function()
				local raw = player:GetAttribute(IndexConfig.STUDIO_DISCOVER_ATTRIBUTE)
				if type(raw) ~= "string" then
					return
				end
				local id, stageText = string.match(raw, "^([^:]+):?(%d*)$")
				local stage = if stageText ~= nil and stageText ~= "" then tonumber(stageText) else 1
				if id == nil or stage == nil then
					return
				end
				local changed = PlayerDataService.UpdateIndex(player, function(index: IndexRules.IndexData): boolean
					return IndexRules.ApplyDiscovery(index, id, stage, "studio") ~= nil
				end)
				if changed then
					sendSnapshot(player)
				end
			end)
		end
		Players.PlayerAdded:Connect(watchStudioDiscover)
		for _, player in Players:GetPlayers() do
			watchStudioDiscover(player)
		end
	end
end

return IndexLobbySystem
