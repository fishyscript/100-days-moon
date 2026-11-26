--!strict

-- Play Again (Same Team): sends the end screen's voters to a fresh run together through a
-- reserved game server, the same way the lobby launches a run (PartyQueueSystem
-- beginPartyTeleport). Any voter it can't send goes to the lobby through RunReturnSystem.
-- Starts only after RunSettlementSystem has confirmed every receipt (spec
-- starter-bracelet-and-replay, part 3).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local RunSessionRouting = require(ServerScriptService.ServerShared.RunSessionRouting)
local RunReturnSystem = require(script.Parent.RunReturnSystem)
local RunSessionSystem = require(script.Parent.RunSessionSystem)
local RunState = require(script.Parent.RunState)

local CONFIG = GameConfig.FOUNDATION.SETTLEMENT.PLAY_AGAIN
local SESSION = GameConfig.FOUNDATION.RUN_SESSION

local RematchSystem = {
	Priority = 23,
}

local started = false
local pendingByPlayer: { [Player]: boolean } = {}
local initFailuresByPlayer: { [Player]: number } = {}
local rematchOptions: TeleportOptions? = nil
local rematchRunId: string? = nil

local function sendToLobby(players: { Player }, reason: string)
	for _, player in players do
		if pendingByPlayer[player] then
			pendingByPlayer[player] = nil
			warn(`[RematchSystem] {player.Name} goes to the lobby instead: {reason}`)
			local runId = rematchRunId
			if runId ~= nil then
				-- Free their seat on the new run so the lobby can queue them at once.
				task.spawn(RunSessionRouting.MarkExpiredAsync, player.UserId, runId)
			end
			RunReturnSystem.ReturnPlayer(player)
		end
	end
end

local function activePlayers(players: { Player }): { Player }
	local active: { Player } = {}
	for _, player in players do
		if pendingByPlayer[player] and player.Parent == Players then
			table.insert(active, player)
		end
	end
	return active
end

-- CloseRunAsync reports success without checking each user route, and ReserveRunAsync refuses a
-- user whose old route is still live, so each voter's route on the finished run is expired here
-- (full review, 2026-11-25). Another run, Expired or Abandoned already counts as done.
local function ensureUserRouteExpired(userId: number, runId: string): boolean
	for attempt = 1, CONFIG.ROUTE_CLOSE_ATTEMPTS do
		if RunSessionRouting.MarkExpiredAsync(userId, runId) then
			return true
		end
		local read, route = RunSessionRouting.TryGetUserRouteAsync(userId)
		if
			read
			and (route == nil or route.runId ~= runId or route.status == "Expired" or route.status == "Abandoned")
		then
			return true
		end
		if attempt < CONFIG.ROUTE_CLOSE_ATTEMPTS then
			task.wait(CONFIG.TELEPORT_RETRY_SECONDS)
		end
	end
	return false
end

-- `voters` must already be validated participants still in the server.
function RematchSystem.Begin(voters: { Player })
	if started or #voters == 0 then
		return
	end
	started = true
	local finishedRunId = RunSessionSystem.GetEffectiveRunId()
	for _, player in voters do
		pendingByPlayer[player] = true
		-- They read this run's recap on the end screen, so the lobby shouldn't show it again or
		-- hold their queue for it (spec decision A5). Saved when their profile session ends.
		PlayerDataService.AcknowledgePendingRunRecap(player, finishedRunId)
	end
	task.spawn(function()
		if not RunSessionSystem.WaitForRouteClosed(CONFIG.ROUTE_CLOSE_WAIT_SECONDS, CONFIG.ROUTE_CLOSE_ATTEMPTS) then
			-- Reserving now would fail for these players anyway (their user routes are still live).
			sendToLobby(voters, "the finished run's route did not close")
			return
		end
		for _, player in activePlayers(voters) do
			if not ensureUserRouteExpired(player.UserId, finishedRunId) then
				sendToLobby({ player }, "their route on the finished run is still live")
			end
		end
		local players = activePlayers(voters)
		if #players == 0 then
			return
		end
		local userIds: { number } = {}
		local classes: { [string]: string } = {}
		for _, player in players do
			table.insert(userIds, player.UserId)
			classes[tostring(player.UserId)] = PlayerDataService.GetEquippedClassId(player)
		end
		local route, reservationError = RunSessionRouting.ReserveRunAsync(userIds, classes, RunState.GetMode())
		if route == nil then
			sendToLobby(players, `could not reserve a server: {reservationError}`)
			return
		end
		if RunService:IsStudio() then
			print(`[RematchSystem] Studio reserved mock rematch run {route.runId} for {#players}; teleport skipped`)
			table.clear(pendingByPlayer)
			return
		end

		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = route.accessCode
		options:SetTeleportData({
			kind = SESSION.TELEPORT_DATA_KIND,
			version = SESSION.TELEPORT_DATA_VERSION,
			runId = route.runId,
			rejoin = false,
			source = CONFIG.TELEPORT_SOURCE,
		})
		rematchOptions = options
		rematchRunId = route.runId
		local lastError = "Unknown teleport error"
		for attempt = 1, CONFIG.TELEPORT_ATTEMPTS do
			local active = activePlayers(players)
			if #active == 0 then
				return
			end
			local success, result = pcall(function()
				return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.GAME, active, options)
			end)
			if success then
				-- Like the lobby's cleanup deadline: anyone still here when the new server stops
				-- waiting for them goes to the lobby instead of staying on a finished server.
				task.delay(GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS, function()
					sendToLobby(activePlayers(players), "never arrived in the new run")
				end)
				return
			end
			lastError = tostring(result)
			if attempt < CONFIG.TELEPORT_ATTEMPTS then
				task.wait(CONFIG.TELEPORT_RETRY_SECONDS)
			end
		end
		RunSessionRouting.CancelReservationAsync(route.runId)
		sendToLobby(players, `teleport failed: {lastError}`)
	end)
end

function RematchSystem.Init()
	-- A teleport that fails after TeleportAsync returned: retried alone a few times with the same
	-- reservation (the lobby retries the same way), then the lobby.
	TeleportService.TeleportInitFailed:Connect(function(player, result, message, placeId, options)
		local reserved = rematchOptions
		if
			placeId ~= GameConfig.PLACE_IDS.GAME
			or not pendingByPlayer[player]
			or reserved == nil
			or (options ~= nil and options.ReservedServerAccessCode ~= reserved.ReservedServerAccessCode)
		then
			return
		end
		local failures = (initFailuresByPlayer[player] or 0) + 1
		initFailuresByPlayer[player] = failures
		if failures >= CONFIG.TELEPORT_ATTEMPTS or result == Enum.TeleportResult.Unauthorized then
			sendToLobby({ player }, `{result.Name}: {message}`)
			return
		end
		task.delay(CONFIG.TELEPORT_RETRY_SECONDS, function()
			if not pendingByPlayer[player] or player.Parent ~= Players then
				return
			end
			local success, err = pcall(function()
				return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.GAME, { player }, reserved)
			end)
			if not success then
				sendToLobby({ player }, `retry failed: {err}`)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pendingByPlayer[player] = nil
		initFailuresByPlayer[player] = nil
	end)
end

return RematchSystem
