--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunReturnPolicy = require(ReplicatedStorage.Shared.Modules.RunReturnPolicy)

local CONFIG = GameConfig.RUN_RETURN

local RunReturnSystem = {
	Priority = 20,
}

local returnActive = false
local teleportStarted = false
local returnRevision = 0
local pendingPlayers: { [Player]: boolean } = {}
local teleportAttempts: { [Player]: number } = {}
local retryScheduled: { [Player]: boolean } = {}
-- Play Again voters leave through RematchSystem instead (spec starter-bracelet-and-replay).
local excludedUserIds: { [number]: boolean } = {}

local function clearPendingPlayer(player: Player)
	pendingPlayers[player] = nil
	teleportAttempts[player] = nil
	retryScheduled[player] = nil
end

local function schedulePlayerRetry(
	player: Player,
	teleportOptions: TeleportOptions,
	delaySeconds: number,
	revision: number
)
	if not returnActive or returnRevision ~= revision or not pendingPlayers[player] or retryScheduled[player] then
		return
	end

	retryScheduled[player] = true
	task.delay(delaySeconds, function()
		if returnRevision ~= revision then
			return
		end
		if not returnActive or not pendingPlayers[player] or player.Parent ~= Players then
			retryScheduled[player] = nil
			return
		end

		retryScheduled[player] = nil
		local nextAttempt = math.min((teleportAttempts[player] or 0) + 1, CONFIG.TELEPORT_ATTEMPT_LIMIT)
		teleportAttempts[player] = nextAttempt
		local success, result = pcall(function()
			return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.LOBBY, { player }, teleportOptions)
		end)
		if success then
			return
		end

		local errorMessage = tostring(result)
		local decision = RunReturnPolicy.AfterAttemptFailure(nextAttempt, CONFIG)
		warn(
			`[RunReturnSystem] Lobby return attempt {nextAttempt} failed for {player.Name}: {errorMessage}; retrying in {decision.delaySeconds}s`
		)
		schedulePlayerRetry(player, teleportOptions, decision.delaySeconds, revision)
	end)
end

local function handleTeleportInitFailed(
	player: Player,
	teleportResult: Enum.TeleportResult,
	errorMessage: string,
	placeId: number,
	teleportOptions: TeleportOptions
)
	if placeId ~= GameConfig.PLACE_IDS.LOBBY or not returnActive or not pendingPlayers[player] then
		return
	end

	local attempts = teleportAttempts[player] or 1
	local decision = RunReturnPolicy.AfterInitFailure(teleportResult.Name, attempts, CONFIG)
	-- GameFull options pin the failed lobby instance, so rematch on every retry.
	local retryOptions = if decision.rematch then Instance.new("TeleportOptions") else teleportOptions

	warn(
		`[RunReturnSystem] Lobby teleport failed for {player.Name} ({teleportResult.Name}: {errorMessage}); retrying in {decision.delaySeconds}s`
	)
	schedulePlayerRetry(player, retryOptions, decision.delaySeconds, returnRevision)
end

local function collectPendingPlayers(): { Player }
	local players: { Player } = {}
	for _, player in Players:GetPlayers() do
		if player.Parent == Players and not excludedUserIds[player.UserId] then
			pendingPlayers[player] = true
			table.insert(players, player)
		end
	end
	table.sort(players, function(a, b)
		return a.UserId < b.UserId
	end)
	return players
end

local function teleportCurrentPlayers(revision: number)
	local players = collectPendingPlayers()
	if #players == 0 then
		return
	end

	local teleportOptions = Instance.new("TeleportOptions")
	task.spawn(function()
		local lastError = "Unknown teleport error"
		for attempt = 1, CONFIG.TELEPORT_ATTEMPT_LIMIT do
			if not returnActive or returnRevision ~= revision then
				return
			end

			local activePlayers: { Player } = {}
			for _, player in players do
				if pendingPlayers[player] and player.Parent == Players then
					table.insert(activePlayers, player)
				end
			end
			if #activePlayers == 0 then
				return
			end

			for _, player in activePlayers do
				teleportAttempts[player] = attempt
			end
			local success, result = pcall(function()
				return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.LOBBY, activePlayers, teleportOptions)
			end)
			if success then
				return
			end

			lastError = tostring(result)
			if attempt < CONFIG.TELEPORT_ATTEMPT_LIMIT then
				task.wait(CONFIG.TELEPORT_RETRY_DELAY_SECONDS)
			end
		end

		if returnActive and returnRevision == revision then
			warn(
				`[RunReturnSystem] Party return to the lobby failed: {lastError}; switching to persistent per-player retries`
			)
			for _, player in players do
				if pendingPlayers[player] and player.Parent == Players then
					schedulePlayerRetry(
						player,
						Instance.new("TeleportOptions"),
						CONFIG.TELEPORT_LONG_RETRY_DELAY_SECONDS,
						revision
					)
				end
			end
		end
	end)
end

-- `exceptUserIds` stay behind (Play Again voters); RunReturnSystem.ReturnPlayer sends one of
-- them to the lobby later if their rematch teleport fails.
function RunReturnSystem.BeginReturnToLobby(delaySeconds: number?, exceptUserIds: { number }?)
	if returnActive then
		return
	end
	for _, userId in exceptUserIds or {} do
		excludedUserIds[userId] = true
	end

	returnActive = true
	returnRevision += 1
	local revision = returnRevision

	task.spawn(function()
		task.wait(math.max(0, delaySeconds or 0))
		if not returnActive or returnRevision ~= revision then
			return
		end

		teleportStarted = true
		if RunService:IsStudio() then
			print("[RunReturnSystem] Studio test reached the lobby return boundary; teleport skipped")
			return
		end

		teleportCurrentPlayers(revision)
	end)
end

local function handlePlayerAdded(player: Player)
	if
		not returnActive
		or not teleportStarted
		or RunService:IsStudio()
		or pendingPlayers[player]
		or excludedUserIds[player.UserId]
	then
		return
	end

	pendingPlayers[player] = true
	teleportAttempts[player] = 0
	schedulePlayerRetry(player, Instance.new("TeleportOptions"), 0, returnRevision)
end

-- A Play Again voter whose rematch teleport failed goes to the lobby after all.
function RunReturnSystem.ReturnPlayer(player: Player)
	excludedUserIds[player.UserId] = nil
	if not returnActive then
		RunReturnSystem.BeginReturnToLobby(0)
		return
	end
	if not teleportStarted or RunService:IsStudio() or pendingPlayers[player] or player.Parent ~= Players then
		return
	end
	pendingPlayers[player] = true
	teleportAttempts[player] = 0
	schedulePlayerRetry(player, Instance.new("TeleportOptions"), 0, returnRevision)
end

local function validateConfig()
	if
		CONFIG.RESULT_DISPLAY_SECONDS < 0
		or CONFIG.TELEPORT_ATTEMPT_LIMIT < 1
		or CONFIG.TELEPORT_ATTEMPT_LIMIT % 1 ~= 0
		or CONFIG.TELEPORT_RETRY_DELAY_SECONDS < 0
		or CONFIG.TELEPORT_FLOODED_RETRY_DELAY_SECONDS < 0
		or CONFIG.TELEPORT_LONG_RETRY_DELAY_SECONDS <= 0
	then
		error("[RunReturnSystem] Run return configuration is invalid", 2)
	end
end

function RunReturnSystem.Init()
	validateConfig()
	Players.PlayerAdded:Connect(handlePlayerAdded)
	Players.PlayerRemoving:Connect(clearPendingPlayer)
	TeleportService.TeleportInitFailed:Connect(handleTeleportInitFailed)
end

return RunReturnSystem
