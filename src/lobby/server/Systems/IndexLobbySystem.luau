--!strict

-- Lobby side of the Items & Aliens Index: sends the owner their saved index
-- and clears the NEW tag on entries they open (docs/specs/items-aliens-index.md).
-- Discoveries are written only by the game server's IndexSystem.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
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

-- Clearing a NEW tag is cosmetic, so it rides the autosave and EndSession
-- instead of forcing a save.
local function markSeen(player: Player, entryId: unknown)
	if type(entryId) ~= "string" or #entryId > IndexConfig.MAX_ENTRY_ID_LENGTH or not IndexRules.IsEntry(entryId) then
		return
	end
	local id = entryId :: string
	local changed = PlayerDataService.UpdateIndex(player, function(index: IndexRules.IndexData): boolean
		return IndexRules.MarkSeen(index, id)
	end)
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
end

return IndexLobbySystem
