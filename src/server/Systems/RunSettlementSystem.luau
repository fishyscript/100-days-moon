--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local RunSettlementRules = require(ReplicatedStorage.Shared.Modules.RunSettlementRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local PlayAgainRules = require(ReplicatedStorage.Shared.Modules.PlayAgainRules)
local EnemySystem = require(script.Parent.EnemySystem)
local RematchSystem = require(script.Parent.RematchSystem)
local RunReturnSystem = require(script.Parent.RunReturnSystem)
local RunSessionSystem = require(script.Parent.RunSessionSystem)
local RunState = require(script.Parent.RunState)

type RunStateName = "Waiting" | "Active" | "Won" | "Lost"
type SettlementReceipt = PlayerDataService.SettlementReceipt
type ParticipantDeparture = RunSessionSystem.ParticipantDeparture

type RecapRecord = {
	result: number,
	dayReached: number,
	astronautsRescued: number,
	elapsedSeconds: number,
	partySize: number,
	receipts: { [number]: SettlementReceipt },
	-- A dev run (docs/specs/dev-panel.md) shows its recap with no rewards and saves nothing.
	devRun: boolean,
}

local CONFIG = GameConfig.FOUNDATION.SETTLEMENT
local PLAY_AGAIN = CONFIG.PLAY_AGAIN
local DEV_RUN_MESSAGE = "DEV RUN - NOT SAVED"
local Packets = FoundationNetwork.Packets
local RunRecapState = FoundationNetwork.RunRecapState
local RunResult = FoundationNetwork.RunResult

local RunSettlementSystem = {
	Priority = 22,
}

local runStartedAt = os.clock()
local settlementStarted = false
local settlementReady = false
local receiptsDurablyConfirmed = false
local returnAt = 0
local activeRecap: RecapRecord? = nil
local revisions: { [Player]: number } = {}
local readyPlayers: { [Player]: boolean } = {}
local lastReadyRequestAt: { [Player]: number } = {}
local playAgainVotes: { [Player]: boolean } = {}
local lastVoteAt: { [Player]: number } = {}
local voteOpen = false
local loggedVoteByUserId: { [number]: boolean } = {}
local personalKillsByUserId: { [number]: number } = {}
local confirmedUserIds: { [number]: boolean } = {}
local departureReceiptStartedByUserId: { [number]: boolean } = {}
local pendingDepartureReceiptCount = 0

local function finiteInteger(value: any, minimum: number, maximum: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return minimum
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

local function nextRevision(player: Player): number
	local revision = ((revisions[player] or 0) + 1) % 65536
	revisions[player] = revision
	return revision
end

local function getConnectedParticipants(): { Player }
	local connected: { Player } = {}
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			table.insert(connected, player)
		end
	end
	table.sort(connected, function(a, b)
		return a.UserId < b.UserId
	end)
	return connected
end

local function getReadyCount(connected: { Player }): number
	local count = 0
	for _, player in connected do
		if readyPlayers[player] then
			count += 1
		end
	end
	return count
end

local function publishTo(player: Player, state: number, message: string)
	local recap = activeRecap
	if recap == nil or player.Parent ~= Players or not RunState.IsParticipant(player) then
		return
	end
	local receipt = recap.receipts[player.UserId]
	if receipt == nil then
		return
	end
	local profile = PlayerDataService.GetSnapshot(player)
	local connected = getConnectedParticipants()
	Packets.RunRecapSnapshot.sendTo({
		revision = nextRevision(player),
		state = state,
		result = recap.result,
		dayReached = recap.dayReached,
		astronautsRescued = recap.astronautsRescued,
		enemiesDefeated = receipt.enemiesDefeated,
		starDustEarned = if recap.devRun then 0 else receipt.starDust,
		starDustBalance = profile.starDust,
		elapsedSeconds = recap.elapsedSeconds,
		readyCount = getReadyCount(connected),
		partySize = #connected,
		returnAt = if state == RunRecapState.Ready then returnAt else 0,
		message = message,
	}, player)
end

local function publishAll(state: number, message: string)
	for _, player in getConnectedParticipants() do
		publishTo(player, state, message)
	end
end

local function logRunFunnel(player: Player, runId: string, step: number, stepName: string)
	if RunService:IsStudio() or DevRun.IsActive() then
		return
	end
	pcall(function()
		AnalyticsService:LogFunnelStepEvent(player, "MoonRun", runId, step, stepName, {})
	end)
end

local function logConfirmedSettlement(player: Player, receipt: SettlementReceipt, elapsedSeconds: number)
	if RunService:IsStudio() then
		return
	end
	pcall(function()
		-- Roblox keeps only the CustomField01-03 keys (Enum.AnalyticsCustomFieldKeys names).
		AnalyticsService:LogCustomEvent(player, "RunSaveConfirmedMilliseconds", elapsedSeconds * 1000, {
			CustomField01 = receipt.result,
		})
		logRunFunnel(player, receipt.runId, 2, "RunDataSealed")
	end)
end

local function buildRecap(result: "Won" | "Lost", runId: string): RecapRecord
	local participantUserIds = RunState.GetParticipantUserIds()
	local dayReached = finiteInteger(Workspace:GetAttribute("CurrentDay"), 1, 65535)
	local rescues = finiteInteger(Workspace:GetAttribute("RescuedAstronautCount"), 0, 255)
	local elapsedSeconds = finiteInteger(os.clock() - runStartedAt, 0, 4_000_000_000)
	local receipts: { [number]: SettlementReceipt } = {}
	local receiptCount = 0

	for _, userId in participantUserIds do
		local settlementState = RunSessionSystem.GetParticipantSettlementState(userId)
		if settlementState ~= nil and settlementState.finalDeparture then
			continue
		end
		local pendingStarDust = if settlementState then settlementState.pendingStarDust else 0
		if settlementState == nil then
			warn(`[RunSettlementSystem] Missing settlement state for participant {userId}; StarDust defaults to zero`)
		end
		receipts[userId] = RunSettlementRules.CreateReceipt(
			runId,
			result,
			dayReached,
			rescues,
			finiteInteger(personalKillsByUserId[userId], 0, 4_000_000_000),
			finiteInteger(pendingStarDust, 0, 4_000_000_000),
			os.time()
		)
		receiptCount += 1
	end

	return {
		result = if result == "Won" then RunResult.Won else RunResult.Lost,
		dayReached = dayReached,
		astronautsRescued = rescues,
		elapsedSeconds = elapsedSeconds,
		partySize = receiptCount,
		receipts = receipts,
		devRun = DevRun.IsActive(),
	}
end

local function allReceiptsConfirmed(recap: RecapRecord): boolean
	for userId in recap.receipts do
		if not confirmedUserIds[userId] then
			return false
		end
	end
	return true
end

local function tryConfirmReceipt(userId: number, receipt: SettlementReceipt): boolean
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil and player.Parent == Players and PlayerDataService.IsReady(player) then
		PlayerDataService.ApplySettlementReceipt(player, receipt)
		local saveStartedAt = os.clock()
		if not PlayerDataService.SaveAndConfirm(player, receipt.runId) then
			return false
		end
		if
			receipt.pendingRunRecap and not PlayerDataService.SaveAndConfirm(player, `PendingRunRecap:{receipt.runId}`)
		then
			return false
		end
		logConfirmedSettlement(player, receipt, os.clock() - saveStartedAt)
		return true
	end
	return PlayerDataService.MessageSettlementAsync(userId, receipt)
end

local function deliverDepartureReceipt(userId: number, legacyReceipt: SettlementReceipt, receipt: SettlementReceipt)
	-- Published V1 servers reject V2 receipts. Queue the same-run V1 envelope
	-- first so those servers can still grant rewards; the V2 message remains
	-- durable until a V3 server persists and presents its recap.
	while not PlayerDataService.MessageSettlementAsync(userId, legacyReceipt) do
		task.wait(CONFIG.RETRY_DELAY_SECONDS)
	end
	while not PlayerDataService.MessageSettlementAsync(userId, receipt) do
		task.wait(CONFIG.RETRY_DELAY_SECONDS)
	end
	pendingDepartureReceiptCount = math.max(0, pendingDepartureReceiptCount - 1)
end

-- The "2/3 ready" count on the end screen: Play Again votes over the crew still there.
local function publishVotes()
	local connected = getConnectedParticipants()
	local votes = 0
	for _, player in connected do
		if playAgainVotes[player] then
			votes += 1
		end
	end
	Workspace:SetAttribute(PLAY_AGAIN.VOTES_ATTRIBUTE, votes)
	Workspace:SetAttribute(PLAY_AGAIN.REMAINING_ATTRIBUTE, #connected)
end

-- Who is on the end screen, as user ids, with their choices (PlayAgainRules.Resolve).
local function resolveVote(): PlayAgainRules.Resolution
	local connectedIds: { number } = {}
	local votes: { [number]: boolean } = {}
	local lobbyReady: { [number]: boolean } = {}
	for _, player in getConnectedParticipants() do
		table.insert(connectedIds, player.UserId)
		votes[player.UserId] = playAgainVotes[player] == true
		lobbyReady[player.UserId] = readyPlayers[player] == true
	end
	return PlayAgainRules.Resolve(connectedIds, votes, lobbyReady, Workspace:GetServerTimeNow(), returnAt)
end

local function waitForRecapReturn(runId: string)
	settlementReady = true
	voteOpen = PLAY_AGAIN.ENABLED
	returnAt = Workspace:GetServerTimeNow()
		+ (if PLAY_AGAIN.ENABLED then PLAY_AGAIN.VOTE_SECONDS else CONFIG.RETURN_COUNTDOWN_SECONDS)
	local recap = activeRecap
	publishVotes()
	publishAll(RunRecapState.Ready, if recap ~= nil and recap.devRun then DEV_RUN_MESSAGE else "RUN DATA SEALED")

	local resolution = resolveVote()
	while not resolution.done do
		task.wait(CONFIG.COUNTDOWN_POLL_SECONDS)
		resolution = resolveVote()
	end
	voteOpen = false
	-- The end screen locks both buttons: the crew is on its way.
	Workspace:SetAttribute(PLAY_AGAIN.CLOSED_ATTRIBUTE, true)

	local voters: { Player } = {}
	for _, userId in resolution.voters do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil then
			table.insert(voters, player)
		end
	end
	for _, player in getConnectedParticipants() do
		if not playAgainVotes[player] then
			logRunFunnel(player, runId, 3, "PartyReturn")
		end
	end
	RunReturnSystem.BeginReturnToLobby(0, resolution.voters)
	RematchSystem.Begin(voters)
end

local function settle(result: "Won" | "Lost")
	local runId = RunSessionSystem.GetEffectiveRunId()
	activeRecap = buildRecap(result, runId)
	if (activeRecap :: RecapRecord).devRun then
		-- Receipts are built only for the recap screen; none is applied or messaged.
		print(`[RunSettlementSystem] Dev run {runId}: recap shown, nothing saved`)
		receiptsDurablyConfirmed = true
		waitForRecapReturn(runId)
		return
	end
	publishAll(RunRecapState.Saving, "SYNCING RUN DATA")

	local retryCount = 0
	while not allReceiptsConfirmed(activeRecap :: RecapRecord) do
		for userId, receipt in (activeRecap :: RecapRecord).receipts do
			if not confirmedUserIds[userId] and tryConfirmReceipt(userId, receipt) then
				confirmedUserIds[userId] = true
			end
		end
		if allReceiptsConfirmed(activeRecap :: RecapRecord) then
			break
		end
		retryCount += 1
		publishAll(RunRecapState.Saving, "RETRYING DATA LINK")
		if retryCount == 1 or retryCount % 5 == 0 then
			for _, player in getConnectedParticipants() do
				if not RunService:IsStudio() then
					pcall(function()
						AnalyticsService:LogCustomEvent(player, "RunSettlementRetry", retryCount, {})
					end)
				end
			end
		end
		task.wait(CONFIG.RETRY_DELAY_SECONDS)
	end

	receiptsDurablyConfirmed = true
	waitForRecapReturn(runId)
end

function RunSettlementSystem.Init()
	if CONFIG.RETURN_COUNTDOWN_SECONDS < 0 then
		error("FoundationConfig.SETTLEMENT.RETURN_COUNTDOWN_SECONDS must be non-negative")
	end
	if CONFIG.RETRY_DELAY_SECONDS <= 0 then
		error("FoundationConfig.SETTLEMENT.RETRY_DELAY_SECONDS must be positive")
	end
	if CONFIG.READY_COMMAND_COOLDOWN_SECONDS < 0 then
		error("FoundationConfig.SETTLEMENT.READY_COMMAND_COOLDOWN_SECONDS must be non-negative")
	end
	if CONFIG.COUNTDOWN_POLL_SECONDS <= 0 then
		error("FoundationConfig.SETTLEMENT.COUNTDOWN_POLL_SECONDS must be positive")
	end
	if CONFIG.SHUTDOWN_CONFIRM_TIMEOUT_SECONDS <= 0 or CONFIG.SHUTDOWN_POLL_SECONDS <= 0 then
		error("FoundationConfig.SETTLEMENT shutdown confirmation timing must be positive")
	end

	EnemySystem.OnEnemyDefeated(function(player)
		if RunState.IsParticipant(player) then
			personalKillsByUserId[player.UserId] = (personalKillsByUserId[player.UserId] or 0) + 1
		end
	end)
	RunSessionSystem.OnParticipantDeparted(function(departure)
		if departureReceiptStartedByUserId[departure.userId] then
			return
		end
		if DevRun.IsActive() then
			-- A dev run saves nothing, for anyone (docs/specs/dev-panel.md).
			departureReceiptStartedByUserId[departure.userId] = true
			return
		end
		departureReceiptStartedByUserId[departure.userId] = true
		local receipt = RunSettlementRules.CreateDepartureReceipt(
			departure.runId,
			departure.dayReached,
			departure.astronautsRescued,
			finiteInteger(personalKillsByUserId[departure.userId], 0, 4_000_000_000),
			departure.pendingStarDust,
			os.time()
		) :: any
		local legacyReceipt = RunSettlementRules.CreateLegacyDepartureSettlementReceipt(receipt) :: any
		-- Receipt construction reads personal counters synchronously; only the
		-- durable ProfileStore delivery is allowed to outlive PlayerRemoving.
		pendingDepartureReceiptCount += 1
		task.spawn(deliverDepartureReceipt, departure.userId, legacyReceipt, receipt)
	end)
	RunState.OnStateChanged(function(state: RunStateName)
		if state == "Active" then
			runStartedAt = os.clock()
			local runId = RunSessionSystem.GetRunId() or `local-{game.JobId}`
			for _, player in getConnectedParticipants() do
				logRunFunnel(player, runId, 1, "RunStarted")
			end
		elseif state == "Won" or state == "Lost" then
			if not settlementStarted then
				settlementStarted = true
				settle(state)
			end
		end
	end)
	Packets.RunRecapReady.listen(function(isReady: boolean, player: Player?)
		if not isReady or player == nil or not settlementReady or not RunState.IsParticipant(player) then
			return
		end
		-- Once the vote has closed the crew is already leaving; a late press can't undo a vote
		-- RematchSystem is acting on (full review, 2026-11-25).
		if PLAY_AGAIN.ENABLED and not voteOpen then
			return
		end
		local now = os.clock()
		if now - (lastReadyRequestAt[player] or -math.huge) < CONFIG.READY_COMMAND_COOLDOWN_SECONDS then
			return
		end
		lastReadyRequestAt[player] = now
		-- Back to Lobby replaces a Play Again vote.
		playAgainVotes[player] = nil
		player:SetAttribute(PLAY_AGAIN.VOTED_ATTRIBUTE, nil)
		publishVotes()
		if not readyPlayers[player] then
			readyPlayers[player] = true
			publishAll(RunRecapState.Ready, "CREW READY")
		end
	end)
	Packets.PlayAgainVote.listen(function(vote: boolean, player: Player?)
		if
			vote ~= true
			or player == nil
			or not voteOpen
			or not RunState.IsParticipant(player)
			or playAgainVotes[player]
		then
			return
		end
		local now = os.clock()
		if now - (lastVoteAt[player] or -math.huge) < PLAY_AGAIN.VOTE_COOLDOWN_SECONDS then
			return
		end
		lastVoteAt[player] = now
		-- Play Again replaces Back to Lobby; the latest choice counts.
		readyPlayers[player] = nil
		playAgainVotes[player] = true
		player:SetAttribute(PLAY_AGAIN.VOTED_ATTRIBUTE, true)
		publishVotes()
		-- Once per player per run, however often they switch (full review, 2026-11-25).
		if not loggedVoteByUserId[player.UserId] then
			loggedVoteByUserId[player.UserId] = true
			local remaining = Workspace:GetAttribute(PLAY_AGAIN.REMAINING_ATTRIBUTE)
			local votes = Workspace:GetAttribute(PLAY_AGAIN.VOTES_ATTRIBUTE)
			GameAnalytics.LogCustom(player, AnalyticsConfig.EVENTS.PlayAgainPressed, 1, {
				tostring(votes),
				tostring(remaining),
			})
		end
		publishAll(RunRecapState.Ready, "CREW READY")
	end)
	Players.PlayerRemoving:Connect(function(player)
		revisions[player] = nil
		readyPlayers[player] = nil
		lastReadyRequestAt[player] = nil
		playAgainVotes[player] = nil
		lastVoteAt[player] = nil
		if voteOpen then
			task.defer(publishVotes)
		end
	end)
	game:BindToClose(function()
		local state = RunState.GetState()
		if not settlementStarted and (state == "Won" or state == "Lost") then
			settlementStarted = true
			task.spawn(settle, state)
		end
		if (not settlementStarted or receiptsDurablyConfirmed) and pendingDepartureReceiptCount == 0 then
			return
		end

		local deadline = os.clock() + CONFIG.SHUTDOWN_CONFIRM_TIMEOUT_SECONDS
		while
			((settlementStarted and not receiptsDurablyConfirmed) or pendingDepartureReceiptCount > 0)
			and os.clock() < deadline
		do
			task.wait(CONFIG.SHUTDOWN_POLL_SECONDS)
		end
		if (settlementStarted and not receiptsDurablyConfirmed) or pendingDepartureReceiptCount > 0 then
			warn("[RunSettlementSystem] Server closed before every settlement receipt could be durably confirmed")
		end
	end)
end

return RunSettlementSystem
