--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local RunRouteRules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local RunSessionRouting = require(ServerScriptService.ServerShared.RunSessionRouting)
local PartyQueueSystem = require(script.Parent.PartyQueueSystem)

type RejoinCommand = {
	action: number,
	revision: number,
}

type PendingRunRecapCommand = {
	action: number,
	revision: number,
	runId: string,
}

type PendingRunRecap = PlayerDataService.PendingRunRecap

local CONFIG = GameConfig.FOUNDATION.RUN_SESSION
local Packets = FoundationNetwork.Packets
local CommandAction = FoundationNetwork.RejoinCommandAction
local RejoinState = FoundationNetwork.RejoinState
local PendingRecapAction = FoundationNetwork.PendingRunRecapCommandAction
local PendingRecapState = FoundationNetwork.PendingRunRecapState

local RejoinSystem = {
	Priority = 5,
}

local revisions: { [Player]: number } = {}
local refreshTokens: { [Player]: number } = {}
local lastCommandAt: { [Player]: number } = {}
local joiningRunByPlayer: { [Player]: string } = {}
local pendingRecapRevisions: { [Player]: number } = {}
local lastPendingRecapCommandAt: { [Player]: number } = {}
local acknowledgingRecapByPlayer: { [Player]: PendingRunRecap } = {}
local refresh: (Player) -> ()

local function logRejoinEvent(player: Player, eventName: string, value: number, status: string)
	if RunService:IsStudio() then
		return
	end
	pcall(function()
		-- Roblox keeps only the CustomField01-03 keys (Enum.AnalyticsCustomFieldKeys names).
		AnalyticsService:LogCustomEvent(player, eventName, value, { CustomField01 = status })
	end)
end

local function nextRevision(player: Player): number
	local revision = ((revisions[player] or 0) + 1) % 65536
	revisions[player] = revision
	return revision
end

local function nextPendingRecapRevision(player: Player): number
	local revision = ((pendingRecapRevisions[player] or 0) + 1) % 65536
	pendingRecapRevisions[player] = revision
	return revision
end

local function sendPendingRecapSnapshot(player: Player, state: number, recap: PendingRunRecap?, message: string)
	if player.Parent ~= Players then
		return
	end
	local profile = PlayerDataService.GetSnapshot(player)
	local data = PlayerDataService.GetProfileData(player)
	-- Counted at send time from the saved index, so the stored recap is unchanged.
	local newIndexEntries = if recap ~= nil and data ~= nil
		then math.min(IndexRules.CountForRun(data.Index, recap.runId), 255)
		else 0
	Packets.PendingRunRecapSnapshot.sendTo({
		revision = nextPendingRecapRevision(player),
		state = state,
		result = if recap == nil
			then FoundationNetwork.RunResult.None
			elseif recap.result == "Won" then FoundationNetwork.RunResult.Won
			elseif recap.result == "Lost" then FoundationNetwork.RunResult.Lost
			else FoundationNetwork.RunResult.Departed,
		runId = if recap then recap.runId else "",
		dayReached = if recap then recap.dayReached else 0,
		astronautsRescued = if recap then recap.astronautsRescued else 0,
		enemiesDefeated = if recap then recap.enemiesDefeated else 0,
		starDustEarned = if recap then recap.starDust else 0,
		starDustBalance = profile.starDust,
		message = message,
		newIndexEntries = newIndexEntries,
	}, player)
end

local function publishPendingRecap(player: Player)
	if not PlayerDataService.IsReady(player) then
		player:SetAttribute("PendingRunRecapCheckPending", true)
		return
	end
	local acknowledging = acknowledgingRecapByPlayer[player]
	if acknowledging ~= nil then
		player:SetAttribute("PendingRunRecapCheckPending", false)
		player:SetAttribute("PendingRunRecapAcknowledgement", true)
		sendPendingRecapSnapshot(player, PendingRecapState.Saving, acknowledging, "SAVING EXPEDITION RECORD")
		return
	end
	local recap = PlayerDataService.GetPendingRunRecap(player)
	player:SetAttribute("PendingRunRecapCheckPending", false)
	player:SetAttribute("PendingRunRecapAcknowledgement", recap ~= nil)
	if recap == nil then
		sendPendingRecapSnapshot(player, PendingRecapState.Hidden, nil, "")
	else
		sendPendingRecapSnapshot(player, PendingRecapState.Ready, recap, "REWARDS RECOVERED")
	end
end

local function sendSnapshot(
	player: Player,
	state: number,
	runId: string,
	dayReached: number,
	partySize: number,
	expiresAt: number,
	message: string
)
	if player.Parent ~= Players then
		return
	end
	local hasActiveRun = runId ~= "" and state ~= RejoinState.None
	player:SetAttribute("RejoinCheckPending", false)
	player:SetAttribute("ActiveRunRejoinAvailable", hasActiveRun)
	Packets.RejoinSnapshot.sendTo({
		revision = nextRevision(player),
		state = state,
		dayReached = math.clamp(math.floor(dayReached), 0, 65535),
		partySize = math.clamp(math.floor(partySize), 0, 255),
		expiresAt = expiresAt,
		message = message,
	}, player)
end

local function sendUnavailable(player: Player, message: string?)
	sendSnapshot(player, RejoinState.None, "", 0, 0, 0, message or "")
end

local function scheduleRefresh(player: Player, token: number, delaySeconds: number)
	task.delay(delaySeconds, function()
		if player.Parent == Players and refreshTokens[player] == token then
			refresh(player)
		end
	end)
end

refresh = function(player: Player)
	local token = (refreshTokens[player] or 0) + 1
	refreshTokens[player] = token
	player:SetAttribute("RejoinCheckPending", true)
	task.spawn(function()
		if not PlayerDataService.AwaitReady(player, GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS) then
			if refreshTokens[player] == token then
				sendUnavailable(player, "PROFILE LINK UNAVAILABLE")
				player:SetAttribute("RejoinCheckPending", true)
				scheduleRefresh(player, token, CONFIG.REJOIN_STATUS_POLL_SECONDS)
			end
			return
		end
		publishPendingRecap(player)
		local pendingRecap = PlayerDataService.GetPendingRunRecap(player)

		local readSucceeded, userRoute, route = RunSessionRouting.TryGetAvailableRejoinAsync(player.UserId)
		if player.Parent ~= Players or refreshTokens[player] ~= token then
			return
		end
		if not readSucceeded then
			if player:GetAttribute("ActiveRunRejoinAvailable") ~= true then
				player:SetAttribute("RejoinCheckPending", true)
			end
			scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
			return
		end
		if userRoute == nil or route == nil then
			local userReadSucceeded, currentUserRoute = RunSessionRouting.TryGetUserRouteAsync(player.UserId)
			if not userReadSucceeded then
				player:SetAttribute("RejoinCheckPending", true)
				scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
				return
			end
			if
				currentUserRoute ~= nil
				and currentUserRoute.expiresAt > os.time()
				and currentUserRoute.status ~= "Abandoned"
				and currentUserRoute.status ~= "Expired"
			then
				local routeReadSucceeded, currentRoute = RunSessionRouting.TryGetRouteAsync(currentUserRoute.runId)
				-- A player who teleported out during these reads no longer has a pending teleport here;
				-- expiring their Reserved route would get them rejected on arrival.
				if player.Parent ~= Players or refreshTokens[player] ~= token then
					return
				end
				if not routeReadSucceeded then
					player:SetAttribute("RejoinCheckPending", true)
					scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
					return
				end
				local routeStillLive = currentRoute ~= nil
					and currentRoute.status ~= "Closed"
					and currentRoute.updatedAt + CONFIG.ROUTE_TTL_SECONDS > os.time()
					and RunSessionRouting.RouteContainsUser(currentRoute, player.UserId)
				local routeRejoinCapable = routeStillLive
					and currentRoute ~= nil
					and currentRoute.status == "Active"
					and currentRoute.jobId ~= ""
				if pendingRecap ~= nil and currentRoute ~= nil and RunRouteRules.UsesFinalDeparture(currentRoute) then
					if not RunSessionRouting.MarkExpiredAsync(player.UserId, currentUserRoute.runId) then
						player:SetAttribute("RejoinCheckPending", true)
						scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
						return
					end
					sendUnavailable(player)
					scheduleRefresh(player, token, CONFIG.REJOIN_STATUS_POLL_SECONDS)
					return
				elseif
					routeStillLive
					and (
						currentUserRoute.status == "Active"
						or (currentUserRoute.status == "Reserved" and PartyQueueSystem.IsTeleportPending(player))
					)
				then
					-- The game server or this lobby's party teleport is still moving this participant
					-- into its next authoritative state. Keep party queueing closed until it does.
					-- A Reserved route with no teleport pending here was orphaned (the player quit on
					-- the teleport screen and rejoined), so it falls through and is expired below.
					player:SetAttribute("RejoinCheckPending", true)
					scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
					return
				end
				if currentUserRoute.status == "Grace" and routeRejoinCapable then
					-- Grace may have landed between the first and second reads. Let the
					-- normal available-rejoin path publish it on the next refresh.
					player:SetAttribute("RejoinCheckPending", true)
					scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
					return
				end
				if not RunSessionRouting.MarkExpiredAsync(player.UserId, currentUserRoute.runId) then
					player:SetAttribute("RejoinCheckPending", true)
					scheduleRefresh(player, token, CONFIG.REJOIN_REFRESH_DELAY_SECONDS)
					return
				end
			end
			sendUnavailable(player)
			scheduleRefresh(player, token, CONFIG.REJOIN_STATUS_POLL_SECONDS)
			return
		end
		if RunRouteRules.UsesFinalDeparture(route) then
			RunSessionRouting.MarkExpiredAsync(player.UserId, route.runId)
			sendUnavailable(player)
			scheduleRefresh(player, token, CONFIG.REJOIN_STATUS_POLL_SECONDS)
			return
		end
		sendSnapshot(
			player,
			RejoinState.Available,
			route.runId,
			math.max(userRoute.dayReached, route.dayReached),
			route.partySize,
			userRoute.expiresAt,
			"CREW LINK ACTIVE"
		)
		local untilExpiry = math.max(0.25, userRoute.expiresAt - os.time() + 0.1)
		scheduleRefresh(player, token, math.min(CONFIG.REJOIN_STATUS_POLL_SECONDS, untilExpiry))
	end)
end

local function allowCommand(player: Player): boolean
	local timestamp = os.clock()
	local previous = lastCommandAt[player]
	if previous ~= nil and timestamp - previous < CONFIG.REJOIN_COMMAND_COOLDOWN_SECONDS then
		return false
	end
	lastCommandAt[player] = timestamp
	return true
end

local function rejoin(player: Player)
	if player:GetAttribute("ClassMutationPending") == true then
		sendUnavailable(player, "CLASS SAVE IN PROGRESS")
		return
	end
	if not PlayerDataService.IsReady(player) then
		sendUnavailable(player, "PROFILE LINK UNAVAILABLE")
		return
	end
	if joiningRunByPlayer[player] ~= nil then
		return
	end

	local readSucceeded, userRoute, route = RunSessionRouting.TryGetAvailableRejoinAsync(player.UserId)
	if not readSucceeded then
		logRejoinEvent(player, "RunRejoinFailed", 0, "RouteStoreUnavailable")
		refresh(player)
		return
	end
	if userRoute == nil or route == nil then
		sendUnavailable(player, "EXPEDITION LINK EXPIRED")
		return
	end
	if RunRouteRules.UsesFinalDeparture(route) then
		RunSessionRouting.MarkExpiredAsync(player.UserId, route.runId)
		sendUnavailable(player, "EXPEDITION DEPARTURE FINAL")
		return
	end
	-- The route lookup yields; a class mutation may have started while it was in flight.
	if player.Parent ~= Players or player:GetAttribute("ClassMutationPending") == true then
		return
	end

	player:SetAttribute("ClassTravelPending", true)
	joiningRunByPlayer[player] = route.runId
	logRejoinEvent(player, "RunRejoinRequested", route.dayReached, "Requested")
	sendSnapshot(
		player,
		RejoinState.Joining,
		route.runId,
		route.dayReached,
		route.partySize,
		userRoute.expiresAt,
		"RECONNECTING TO CREW"
	)

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerAccessCode = route.accessCode
	teleportOptions:SetTeleportData({
		kind = CONFIG.TELEPORT_DATA_KIND,
		version = CONFIG.TELEPORT_DATA_VERSION,
		runId = route.runId,
		rejoin = true,
	})

	local succeeded, result = pcall(function()
		return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.GAME, { player }, teleportOptions)
	end)
	if succeeded then
		return
	end

	joiningRunByPlayer[player] = nil
	player:SetAttribute("ClassTravelPending", false)
	logRejoinEvent(player, "RunRejoinFailed", route.dayReached, "TeleportFailed")
	sendSnapshot(
		player,
		RejoinState.Failed,
		route.runId,
		route.dayReached,
		route.partySize,
		userRoute.expiresAt,
		"DATA LINK FAILED — TRY AGAIN"
	)
	warn(`[RejoinSystem] Rejoin teleport failed for {player.Name}: {result}`)
end

local function abandon(player: Player)
	if not PlayerDataService.IsReady(player) then
		sendUnavailable(player, "PROFILE LINK UNAVAILABLE")
		return
	end
	if joiningRunByPlayer[player] ~= nil then
		return
	end

	local readSucceeded, userRoute, route = RunSessionRouting.TryGetAvailableRejoinAsync(player.UserId)
	if not readSucceeded then
		refresh(player)
		return
	end
	if userRoute == nil or route == nil then
		sendUnavailable(player)
		return
	end

	if not RunSessionRouting.MarkAbandonedAsync(player.UserId, route.runId) then
		sendSnapshot(
			player,
			RejoinState.Failed,
			route.runId,
			route.dayReached,
			route.partySize,
			userRoute.expiresAt,
			"LEAVE REQUEST FAILED"
		)
		return
	end
	logRejoinEvent(player, "RunRejoinAbandoned", route.dayReached, "Abandoned")
	sendUnavailable(player, "EXPEDITION RELEASED")
end

local function handleCommand(command: RejoinCommand, player: Player?)
	if player == nil or player.Parent ~= Players then
		return
	end
	if not allowCommand(player) then
		return
	end
	if command.action == CommandAction.Sync then
		refresh(player)
		return
	end
	if command.action == CommandAction.Rejoin then
		task.spawn(rejoin, player)
	elseif command.action == CommandAction.Abandon then
		task.spawn(abandon, player)
	end
end

local function allowPendingRecapCommand(player: Player): boolean
	local timestamp = os.clock()
	local previous = lastPendingRecapCommandAt[player]
	if previous ~= nil and timestamp - previous < CONFIG.REJOIN_COMMAND_COOLDOWN_SECONDS then
		return false
	end
	lastPendingRecapCommandAt[player] = timestamp
	return true
end

local function acknowledgePendingRecap(player: Player, command: PendingRunRecapCommand)
	if acknowledgingRecapByPlayer[player] ~= nil or not PlayerDataService.IsReady(player) then
		return
	end
	local recap = PlayerDataService.GetPendingRunRecap(player)
	if recap == nil or command.runId ~= recap.runId or command.revision ~= (pendingRecapRevisions[player] or 0) then
		publishPendingRecap(player)
		return
	end
	if not PlayerDataService.AcknowledgePendingRunRecap(player, recap.runId) then
		publishPendingRecap(player)
		return
	end

	acknowledgingRecapByPlayer[player] = recap
	player:SetAttribute("PendingRunRecapAcknowledgement", true)
	sendPendingRecapSnapshot(player, PendingRecapState.Saving, recap, "SAVING EXPEDITION RECORD")
	task.spawn(function()
		while player.Parent == Players and PlayerDataService.IsReady(player) do
			if PlayerDataService.SaveAndConfirm(player, `PendingRunRecapCleared:{recap.runId}`) then
				acknowledgingRecapByPlayer[player] = nil
				player:SetAttribute("PendingRunRecapAcknowledgement", false)
				player:SetAttribute("PendingRunRecapCheckPending", false)
				sendPendingRecapSnapshot(player, PendingRecapState.Hidden, nil, "")
				return
			end
			sendPendingRecapSnapshot(player, PendingRecapState.Failed, recap, "SAVE LINK RETRYING")
			task.wait(GameConfig.FOUNDATION.PROFILE.SAVE_RETRY_SECONDS)
		end
	end)
end

local function handlePendingRecapCommand(command: PendingRunRecapCommand, player: Player?)
	if player == nil or player.Parent ~= Players or not allowPendingRecapCommand(player) then
		return
	end
	if command.action == PendingRecapAction.Sync then
		publishPendingRecap(player)
	elseif command.action == PendingRecapAction.Acknowledge then
		acknowledgePendingRecap(player, command)
	end
end

local function setupPlayer(player: Player)
	player:SetAttribute("ClassTravelPending", false)
	player:SetAttribute("RejoinCheckPending", true)
	player:SetAttribute("ActiveRunRejoinAvailable", false)
	player:SetAttribute("PendingRunRecapCheckPending", true)
	player:SetAttribute("PendingRunRecapAcknowledgement", false)
	refresh(player)
end

function RejoinSystem.Init()
	if CONFIG.REJOIN_REFRESH_DELAY_SECONDS <= 0 or CONFIG.REJOIN_STATUS_POLL_SECONDS <= 0 then
		error("Foundation rejoin refresh timings must be positive")
	end
	Packets.RejoinCommand.listen(handleCommand)
	Packets.PendingRunRecapCommand.listen(handlePendingRecapCommand)
	PlayerDataService.OnSnapshotChanged(function(player, snapshot)
		if snapshot.ready then
			publishPendingRecap(player)
		end
		if snapshot.ready and player:GetAttribute("RejoinCheckPending") == true then
			refresh(player)
		end
	end)
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local joiningRunId = joiningRunByPlayer[player]
		if joiningRunId ~= nil then
			logRejoinEvent(player, "RunRejoinTeleportStarted", 1, "DepartedLobby")
		end
		revisions[player] = nil
		refreshTokens[player] = nil
		lastCommandAt[player] = nil
		joiningRunByPlayer[player] = nil
		pendingRecapRevisions[player] = nil
		lastPendingRecapCommandAt[player] = nil
		acknowledgingRecapByPlayer[player] = nil
	end)
	TeleportService.TeleportInitFailed:Connect(function(player, _result, errorMessage, placeId, teleportOptions)
		if placeId ~= GameConfig.PLACE_IDS.GAME or joiningRunByPlayer[player] == nil then
			return
		end
		if teleportOptions.ReservedServerAccessCode == "" then
			return
		end
		joiningRunByPlayer[player] = nil
		player:SetAttribute("ClassTravelPending", false)
		logRejoinEvent(player, "RunRejoinFailed", 0, "InitializationFailed")
		refresh(player)
		warn(`[RejoinSystem] Rejoin initialization failed for {player.Name}: {errorMessage}`)
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return RejoinSystem
