--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local RunRouteRules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)
local PlayAgainRules = require(ReplicatedStorage.Shared.Modules.PlayAgainRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local RunSessionRouting = require(ServerScriptService.ServerShared.RunSessionRouting)
local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)
local CraftingSystem = require(script.Parent.CraftingSystem)
local HungerSystem = require(script.Parent.HungerSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RangedWeaponSystem = require(script.Parent.RangedWeaponSystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)

type LoadoutSnapshot = LoadoutSystem.RejoinSnapshot
type SackSnapshot = SackSystem.RejoinSnapshot
type CraftingSnapshot = CraftingSystem.RejoinSnapshot
type ChargeSnapshot = RangedWeaponSystem.RejoinChargeSnapshot
type RunRoute = RunSessionRouting.RunRoute

type ParticipantSnapshot = {
	userId: number,
	expiresAt: number,
	alive: boolean,
	health: number,
	oxygen: number,
	oxygenCapacityTier: number?,
	hunger: number,
	pendingStarDust: number,
	position: Vector3,
	loadout: LoadoutSnapshot?,
	sack: SackSnapshot?,
	crafting: CraftingSnapshot?,
	charges: ChargeSnapshot,
}

type RejectedReturnState = {
	reason: string,
	attempts: number,
	retryScheduled: boolean,
}

export type DisconnectedParticipantSummary = {
	userId: number,
	expiresAt: number,
	alive: boolean,
	pendingStarDust: number,
	finalDeparture: boolean?,
}

export type ParticipantSettlementState = {
	userId: number,
	connected: boolean,
	alive: boolean,
	pendingStarDust: number,
	expiresAt: number,
	finalDeparture: boolean,
}

export type ParticipantDeparture = {
	runId: string,
	userId: number,
	dayReached: number,
	astronautsRescued: number,
	alive: boolean,
	pendingStarDust: number,
}

local CONFIG = GameConfig.FOUNDATION.RUN_SESSION

local RunSessionSystem = {
	Priority = 5,
}

local activeRunId: string? = nil
local localRunId: string? = nil
local activeRoute: RunRoute? = nil
local snapshotsByUserId: { [number]: ParticipantSnapshot } = {}
local restoringSnapshotsByUserId: { [number]: ParticipantSnapshot } = {}
local settledDisconnectedByUserId: { [number]: DisconnectedParticipantSummary } = {}
local graceWriteSnapshotByUserId: { [number]: ParticipantSnapshot } = {}
local rejectedReturnByPlayer: { [Player]: RejectedReturnState } = {}
local expiringRouteRunIdByUserId: { [number]: string } = {}
local participantDepartedSignal = Instance.new("BindableEvent")
local closing = false
local routeCloseFinished = false
local routeClosed = false

local function logRejoinEvent(player: Player, eventName: string, value: number, status: string)
	if RunService:IsStudio() or DevRun.IsActive() then
		return
	end
	pcall(function()
		-- Roblox keeps only the CustomField01-03 keys (Enum.AnalyticsCustomFieldKeys names).
		AnalyticsService:LogCustomEvent(player, eventName, value, { CustomField01 = status })
	end)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function getNumberAttribute(player: Player, name: string, fallback: number): number
	local value = player:GetAttribute(name)
	return if isFiniteNumber(value) then value else fallback
end

local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()

local function getOxygenCapacityTier(player: Player): number
	local tier = player:GetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME)
	if
		type(tier) == "number"
		and isFiniteNumber(tier)
		and tier >= 0
		and tier % 1 == 0
		and UpgradeCatalog.GetOxygenMaxForTier(tier) ~= nil
	then
		return tier
	end
	return 0
end

local function getMaxOxygen(player: Player): number
	return UpgradeCatalog.GetOxygenMaxForTier(getOxygenCapacityTier(player)) or GameConfig.OXYGEN.MAX
end

local function restoreOxygenCapacityTier(player: Player, tier: number): boolean
	if player.Parent ~= Players or not isFiniteNumber(tier) or tier < 0 or tier % 1 ~= 0 then
		return false
	end
	local maximum = UpgradeCatalog.GetOxygenMaxForTier(tier)
	if maximum == nil or not isFiniteNumber(maximum) or maximum < GameConfig.OXYGEN.STARTING then
		return false
	end
	player:SetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME, tier)
	player:SetAttribute("MaxOxygen", maximum)
	return true
end

local function currentDay(): number
	local value = workspace:GetAttribute("CurrentDay")
	return if isFiniteNumber(value) then math.max(1, math.floor(value)) else 1
end

local function currentRescues(): number
	local value = workspace:GetAttribute("RescuedAstronautCount")
	return if isFiniteNumber(value) then math.clamp(math.floor(value), 0, 255) else 0
end

local function parseJoinRoute(player: Player): (string?, boolean, boolean)
	local joinData = player:GetJoinData()
	local teleportData = joinData.TeleportData
	if type(teleportData) ~= "table" then
		return nil, false, false
	end
	local record = teleportData :: { [string]: any }
	-- From the lobby, or from a finished run through Play Again (the route still decides).
	if
		not PlayAgainRules.IsAcceptedJoinSource(
			joinData.SourcePlaceId,
			record.source,
			GameConfig.PLACE_IDS.LOBBY,
			GameConfig.PLACE_IDS.GAME,
			GameConfig.FOUNDATION.SETTLEMENT.PLAY_AGAIN.TELEPORT_SOURCE
		)
	then
		return nil, false, false
	end
	if record.kind ~= CONFIG.TELEPORT_DATA_KIND or record.version ~= CONFIG.TELEPORT_DATA_VERSION then
		return nil, false, false
	end
	if type(record.runId) ~= "string" or record.runId == "" or #record.runId > 96 then
		return nil, false, false
	end
	if type(record.rejoin) ~= "boolean" then
		return nil, false, false
	end
	local replayRequested = false
	if type(record.replayTrainingUserIds) == "table" then
		local checked = 0
		for _, userId in record.replayTrainingUserIds do
			checked += 1
			if checked > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE then
				break
			end
			if userId == player.UserId then
				replayRequested = true
				break
			end
		end
	end
	return record.runId, record.rejoin, replayRequested
end

local attemptRejectedPlayerReturn: (Player) -> ()

local function handleRejectedPlayerReturnFailure(player: Player, message: string)
	local state = rejectedReturnByPlayer[player]
	if state == nil or player.Parent ~= Players or state.retryScheduled then
		return
	end
	if state.attempts >= CONFIG.REJECT_RETURN_ATTEMPT_LIMIT then
		rejectedReturnByPlayer[player] = nil
		player:Kick("The expedition link expired. Rejoin from the lobby.")
		warn(`[RunSessionSystem] Could not return {player.Name} to the lobby: {message}`)
		return
	end

	state.retryScheduled = true
	task.delay(CONFIG.REJECT_RETURN_RETRY_SECONDS, function()
		if player.Parent ~= Players or rejectedReturnByPlayer[player] ~= state then
			return
		end
		state.retryScheduled = false
		attemptRejectedPlayerReturn(player)
	end)
end

attemptRejectedPlayerReturn = function(player: Player)
	local state = rejectedReturnByPlayer[player]
	if state == nil or player.Parent ~= Players then
		return
	end
	state.attempts += 1

	local options = Instance.new("TeleportOptions")
	options:SetTeleportData({
		kind = "RunRouteRejected",
		version = 1,
		reason = state.reason,
	})
	local succeeded, message = pcall(function()
		TeleportService:TeleportAsync(GameConfig.PLACE_IDS.LOBBY, { player }, options)
	end)
	if not succeeded then
		handleRejectedPlayerReturnFailure(player, tostring(message))
	end
end

local function handleRejectedTeleportInitFailed(
	player: Player,
	_teleportResult: Enum.TeleportResult,
	errorMessage: string,
	placeId: number,
	_teleportOptions: TeleportOptions
)
	if placeId == GameConfig.PLACE_IDS.LOBBY and rejectedReturnByPlayer[player] ~= nil then
		handleRejectedPlayerReturnFailure(player, errorMessage)
	end
end

local function rejectPlayer(player: Player, reason: string)
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("RunSessionAuthorized", false)
	player:SetAttribute("RunSessionRejoinable", false)
	player:SetAttribute("RunSessionGraceActive", false)
	logRejoinEvent(player, "RunRejoinRejected", currentDay(), reason)
	warn(`[RunSessionSystem] Rejected {player.Name}: {reason}`)
	rejectedReturnByPlayer[player] = {
		reason = reason,
		attempts = 0,
		retryScheduled = false,
	}
	task.spawn(attemptRejectedPlayerReturn, player)
end

local function routeForThisJob(runId: string): (RunRoute?, string?)
	local deadline = os.clock() + CONFIG.AUTHORIZATION_TIMEOUT_SECONDS
	repeat
		local readSucceeded, route = RunSessionRouting.TryGetRouteAsync(runId)
		if readSucceeded then
			if route == nil or route.status == "Closed" then
				return nil, "STALE_ROUTE"
			end
			if route.jobId ~= "" and route.jobId ~= game.JobId then
				return nil, "STALE_JOB"
			end
			local activated = RunSessionRouting.ActivateRunAsync(runId, game.JobId, currentDay())
			if activated ~= nil then
				return activated, nil
			end
		end
		if os.clock() < deadline then
			task.wait(CONFIG.AUTHORIZATION_RETRY_SECONDS)
		end
	until os.clock() >= deadline
	return nil, "ROUTE_STORE_UNAVAILABLE"
end

local function ensureActiveRoute(runId: string): (RunRoute?, string?)
	if activeRunId ~= nil and activeRunId ~= runId then
		return nil, "DIFFERENT_ACTIVE_RUN"
	end
	if activeRunId == runId and activeRoute ~= nil then
		return activeRoute, nil
	end

	local route, routeFailure = routeForThisJob(runId)
	if route == nil then
		return nil, routeFailure
	end
	if activeRunId == nil then
		activeRunId = route.runId
		activeRoute = route
		-- Before the party is configured, so the mode is set while RunState still waits.
		if not RunState.SetMode(route.mode) then
			warn(`[RunSessionSystem] Run {route.runId} started before its {route.mode} mode was set`)
		end
		RunState.ConfigureExpectedParty(route.participantUserIds)
	else
		activeRoute = route
	end
	return route, nil
end

local function readParticipantRoute(userId: number): (RunSessionRouting.UserRoute?, boolean)
	local deadline = os.clock() + CONFIG.AUTHORIZATION_TIMEOUT_SECONDS
	repeat
		local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(userId)
		if readSucceeded then
			return userRoute, true
		end
		if os.clock() < deadline then
			task.wait(CONFIG.AUTHORIZATION_RETRY_SECONDS)
		end
	until os.clock() >= deadline
	return nil, false
end

local function persistParticipantRouteExpiration(userId: number, runId: string)
	if expiringRouteRunIdByUserId[userId] == runId then
		return
	end
	expiringRouteRunIdByUserId[userId] = runId
	task.spawn(function()
		while expiringRouteRunIdByUserId[userId] == runId do
			if RunSessionRouting.MarkExpiredAsync(userId, runId) then
				expiringRouteRunIdByUserId[userId] = nil
				return
			end

			local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(userId)
			if
				readSucceeded
				and (
					userRoute == nil
					or userRoute.runId ~= runId
					or userRoute.status == "Abandoned"
					or userRoute.status == "Expired"
				)
			then
				expiringRouteRunIdByUserId[userId] = nil
				return
			end
			task.wait(CONFIG.ROUTE_WRITE_RETRY_SECONDS)
		end
	end)
end

local function getSafeSpawnCFrame(player: Player): CFrame
	local gameMap = workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	if gameMap == nil then
		error(`[RunSessionSystem] Missing Workspace.{CONFIG.GAME_MAP_NAME} for rejoin spawn`, 2)
	end
	local spawnFolder = gameMap:FindFirstChild(CONFIG.PLAYER_SPAWNS_FOLDER_NAME)
	if spawnFolder == nil or not spawnFolder:IsA("Folder") then
		error(
			`[RunSessionSystem] Missing Workspace.{CONFIG.GAME_MAP_NAME}.{CONFIG.PLAYER_SPAWNS_FOLDER_NAME} Folder for rejoin spawn`,
			2
		)
	end

	local spawns: { BasePart } = {}
	for _, child in spawnFolder:GetChildren() do
		if
			child:IsA("BasePart")
			and isFiniteNumber(child.Position.X)
			and isFiniteNumber(child.Position.Y)
			and isFiniteNumber(child.Position.Z)
		then
			table.insert(spawns, child)
		end
	end
	if #spawns == 0 then
		error(
			`[RunSessionSystem] Workspace.{CONFIG.GAME_MAP_NAME}.{CONFIG.PLAYER_SPAWNS_FOLDER_NAME} has no valid BasePart spawn markers`,
			2
		)
	end

	table.sort(spawns, function(left: BasePart, right: BasePart): boolean
		if left.Name ~= right.Name then
			return left.Name < right.Name
		end
		if left.Position.X ~= right.Position.X then
			return left.Position.X < right.Position.X
		end
		if left.Position.Y ~= right.Position.Y then
			return left.Position.Y < right.Position.Y
		end
		return left.Position.Z < right.Position.Z
	end)
	local spawn = spawns[(math.abs(player.UserId) % #spawns) + 1]
	local position = spawn.Position + Vector3.new(0, CONFIG.SAFE_SPAWN_HEIGHT_STUDS, 0)
	return CFrame.new(position) * spawn.CFrame.Rotation
end

local function loadAliveCharacter(player: Player): (Model?, Humanoid?)
	RunState.RestoreParticipant(player, true)
	local succeeded, message = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not succeeded then
		warn(`[RunSessionSystem] Could not load rejoining character for {player.Name}: {message}`)
		return nil, nil
	end
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:WaitForChild("Humanoid", GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS)
	local root = character:WaitForChild("HumanoidRootPart", GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS)
	if humanoid == nil or not humanoid:IsA("Humanoid") or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	ClassState.ApplyHumanoid(player, humanoid)
	character:PivotTo(getSafeSpawnCFrame(player))
	return character, humanoid
end

local function restoreAliveSnapshot(player: Player, snapshot: ParticipantSnapshot): (boolean, boolean, boolean)
	local _character, humanoid = loadAliveCharacter(player)
	if humanoid == nil or player.Parent ~= Players or closing or not RunState.IsActive() then
		return false, false, false
	end

	local restoredLoadout = snapshot.loadout == nil or LoadoutSystem.RestoreRejoinSnapshot(player, snapshot.loadout)
	local restoredCharges = RangedWeaponSystem.RestoreRejoinChargeSnapshot(player, snapshot.charges)
	local restoredSack = snapshot.sack == nil or SackSystem.RestoreRejoinSnapshot(player, snapshot.sack)
	local restoredCrafting = snapshot.crafting == nil or CraftingSystem.RestoreRejoinSnapshot(player, snapshot.crafting)
	local oxygenCapacityTier = if type(snapshot.oxygenCapacityTier) == "number" then snapshot.oxygenCapacityTier else 0
	local restoredOxygenCapacity = restoreOxygenCapacityTier(player, oxygenCapacityTier)
	local restoredHunger = HungerSystem.SetHungerForRejoin(player, snapshot.hunger)
	if
		not restoredLoadout
		or not restoredCharges
		or not restoredSack
		or not restoredCrafting
		or not restoredOxygenCapacity
		or not restoredHunger
	then
		warn(`[RunSessionSystem] One or more personal-state restorers rejected {player.Name}'s snapshot`)
		return false, restoredSack, restoredCrafting
	end

	player:SetAttribute("Oxygen", math.clamp(snapshot.oxygen, 0, getMaxOxygen(player)))
	player:SetAttribute("PendingStarDust", math.max(0, snapshot.pendingStarDust))
	humanoid.Health = math.clamp(snapshot.health, 1, humanoid.MaxHealth)
	RunState.RestoreParticipant(player, true)
	return true, true, true
end

local function restoreSnapshot(player: Player, snapshot: ParticipantSnapshot): (boolean, boolean, boolean)
	player:SetAttribute("RunSessionGraceActive", false)
	if not snapshot.alive then
		local restored = RunState.RestoreParticipant(player, false)
		if restored then
			player:SetAttribute("PendingStarDust", math.max(0, snapshot.pendingStarDust))
		end
		return restored, false, false
	end
	return restoreAliveSnapshot(player, snapshot)
end

local function startLateInitialParticipant(player: Player): boolean
	local _character, humanoid = loadAliveCharacter(player)
	if humanoid == nil then
		return false
	end
	RunState.RestoreParticipant(player, true)
	return true
end

local function releaseSnapshot(snapshot: ParticipantSnapshot)
	if snapshot.sack ~= nil then
		SackSystem.ReleaseRejoinSnapshot(snapshot.sack, snapshot.position)
	end
	if snapshot.crafting ~= nil then
		CraftingSystem.ReleaseRejoinSnapshot(snapshot.crafting, snapshot.position)
	end
end

local function releaseFailedRestore(
	player: Player,
	snapshot: ParticipantSnapshot,
	restoredSack: boolean,
	restoredCrafting: boolean
)
	local sackSnapshot = snapshot.sack
	if restoredSack and sackSnapshot ~= nil then
		sackSnapshot = SackSystem.TakeRejoinSnapshot(player) or sackSnapshot
	end
	if sackSnapshot ~= nil then
		SackSystem.ReleaseRejoinSnapshot(sackSnapshot, snapshot.position)
	end

	local craftingSnapshot = snapshot.crafting
	if restoredCrafting and craftingSnapshot ~= nil then
		craftingSnapshot = CraftingSystem.TakeRejoinSnapshot(player) or craftingSnapshot
	end
	if craftingSnapshot ~= nil then
		CraftingSystem.ReleaseRejoinSnapshot(craftingSnapshot, snapshot.position)
	end
end

local function expireSnapshot(userId: number, expectedSnapshot: ParticipantSnapshot, markRouteExpired: boolean)
	if snapshotsByUserId[userId] ~= expectedSnapshot then
		return
	end
	settledDisconnectedByUserId[userId] = {
		userId = expectedSnapshot.userId,
		expiresAt = expectedSnapshot.expiresAt,
		alive = expectedSnapshot.alive,
		pendingStarDust = expectedSnapshot.pendingStarDust,
	}
	snapshotsByUserId[userId] = nil
	releaseSnapshot(expectedSnapshot)
	RunState.ExpireParticipant(userId)
	local runId = activeRunId
	if markRouteExpired and runId ~= nil then
		persistParticipantRouteExpiration(userId, runId)
	end
end

local function expireAllGraceSnapshots()
	local pending: { ParticipantSnapshot } = {}
	for _, snapshot in snapshotsByUserId do
		table.insert(pending, snapshot)
	end
	for _, snapshot in pending do
		expireSnapshot(snapshot.userId, snapshot, true)
	end
end

local function authorizePlayer(player: Player)
	if RunService:IsStudio() then
		if PlayerDataService.AwaitReady(player, GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS) then
			if player.Parent ~= Players then
				return
			end
			ClassState.Bind(player, "studio:" .. game.JobId, PlayerDataService.GetEquippedClassId(player))
			player:SetAttribute("RunSessionAuthorized", true)
			ClassState.MarkReady(player)
		end
		return
	end

	local runId, isRejoin, replayTrainingRequested = parseJoinRoute(player)
	if runId == nil then
		rejectPlayer(player, "INVALID_ROUTE")
		return
	end
	local route, routeFailure = ensureActiveRoute(runId)
	if player.Parent ~= Players then
		if not isRejoin then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		return
	end
	if route == nil then
		if routeFailure == "STALE_ROUTE" or routeFailure == "STALE_JOB" then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		rejectPlayer(player, routeFailure or "STALE_ROUTE")
		return
	end
	if not RunSessionRouting.RouteContainsUser(route, player.UserId) then
		rejectPlayer(player, "NOT_A_PARTICIPANT")
		return
	end
	if isRejoin and RunRouteRules.UsesFinalDeparture(route) then
		persistParticipantRouteExpiration(player.UserId, runId)
		rejectPlayer(player, "REJOIN_RETIRED")
		return
	end
	if not PlayerDataService.AwaitReady(player, GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS) then
		if not isRejoin then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		rejectPlayer(player, "PROFILE_NOT_READY")
		return
	end
	if player.Parent ~= Players then
		if not isRejoin then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		return
	end

	local userRoute, userRouteReadSucceeded = readParticipantRoute(player.UserId)
	if player.Parent ~= Players then
		if not isRejoin then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		return
	end
	if isRejoin and not userRouteReadSucceeded then
		rejectPlayer(player, "PARTICIPANT_ROUTE_STORE_UNAVAILABLE")
		return
	end
	if userRouteReadSucceeded and userRoute ~= nil and userRoute.runId ~= runId then
		rejectPlayer(player, "PARTICIPANT_ROUTE_MISSING")
		return
	end

	local snapshot = snapshotsByUserId[player.UserId]
	if isRejoin then
		if
			userRoute == nil
			or userRoute.status ~= "Grace"
			or userRoute.expiresAt <= os.time()
			or snapshot == nil
			or snapshot.expiresAt <= os.time()
		then
			rejectPlayer(player, "REJOIN_UNAVAILABLE")
			return
		end
		if not RunSessionRouting.ClaimRejoinAsync(runId, player.UserId, currentDay(), route.partySize) then
			rejectPlayer(player, "REJOIN_CLAIM_FAILED")
			return
		end
		if player.Parent ~= Players then
			RunSessionRouting.MarkDisconnectedAsync(
				runId,
				player.UserId,
				currentDay(),
				route.partySize,
				(snapshot :: ParticipantSnapshot).expiresAt
			)
			return
		end
	elseif userRoute ~= nil and userRoute.status ~= "Reserved" and userRoute.status ~= "Active" then
		rejectPlayer(player, "PARTICIPANT_UNAVAILABLE")
		return
	end

	ClassState.Bind(
		player,
		runId,
		if route.participantClasses then route.participantClasses[tostring(player.UserId)] else nil
	)
	player:SetAttribute("RunSessionAuthorized", true)
	player:SetAttribute("RunSessionRejoinable", not RunRouteRules.UsesFinalDeparture(route))
	player:SetAttribute("RunSessionGraceActive", false)
	player:SetAttribute("ActiveRunId", runId)
	player:SetAttribute("RejoiningRun", isRejoin)
	player:SetAttribute("ReplayTrainingRequested", replayTrainingRequested and not isRejoin)

	if isRejoin and snapshot ~= nil then
		-- Claim before any yielding restoration work. The grace-expiry task checks
		-- this same map, so it cannot release a snapshot that is being restored.
		if snapshotsByUserId[player.UserId] ~= snapshot then
			persistParticipantRouteExpiration(player.UserId, runId)
			rejectPlayer(player, "REJOIN_ALREADY_CLAIMED")
			return
		end
		snapshotsByUserId[player.UserId] = nil
		restoringSnapshotsByUserId[player.UserId] = snapshot
		local restored, restoredSack, restoredCrafting = restoreSnapshot(player, snapshot)
		if not restored then
			-- PlayerRemoving owns transfer/release once departure begins. Leave the
			-- restoring entry untouched so that path cannot race a second release.
			if player.Parent ~= Players then
				return
			end
			restoringSnapshotsByUserId[player.UserId] = nil
			settledDisconnectedByUserId[player.UserId] = {
				userId = snapshot.userId,
				expiresAt = snapshot.expiresAt,
				alive = snapshot.alive,
				pendingStarDust = snapshot.pendingStarDust,
			}
			-- This snapshot was claimed out of the grace map before restoration.
			-- Reclaim any container that already restored before releasing the
			-- snapshot, so partial failure neither duplicates nor orphans contents.
			releaseFailedRestore(player, snapshot, restoredSack, restoredCrafting)
			RunState.ExpireParticipant(player.UserId)
			persistParticipantRouteExpiration(player.UserId, runId)
			rejectPlayer(player, "RESTORE_FAILED")
			return
		end
		if player.Parent ~= Players then
			return
		end
		restoringSnapshotsByUserId[player.UserId] = nil
		settledDisconnectedByUserId[player.UserId] = nil
		logRejoinEvent(player, "RunRejoinRestored", currentDay(), if snapshot.alive then "Alive" else "Spectating")
	elseif RunState.IsActive() and not RunState.IsParticipant(player) then
		if not startLateInitialParticipant(player) then
			persistParticipantRouteExpiration(player.UserId, runId)
			rejectPlayer(player, "LATE_ARRIVAL_FAILED")
			return
		end
	end

	ClassState.MarkReady(player)
	if not isRejoin then
		RunSessionRouting.MarkConnectedAsync(runId, player.UserId, currentDay(), route.partySize)
	end
end

local function setupPlayer(player: Player)
	player:SetAttribute("RunSessionAuthorized", false)
	player:SetAttribute("RunSessionRejoinable", false)
	player:SetAttribute("RunSessionGraceActive", false)
	player:SetAttribute("RejoiningRun", false)
	player:SetAttribute("ReplayTrainingRequested", false)
	task.spawn(authorizePlayer, player)
end

local function hasConnectedTeammate(leavingPlayer: Player): boolean
	for _, player in Players:GetPlayers() do
		if player ~= leavingPlayer and RunState.IsParticipant(player) then
			return true
		end
	end
	return false
end

local function getSnapshotPosition(player: Player): Vector3
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else getSafeSpawnCFrame(player).Position
end

local function captureSnapshot(player: Player): ParticipantSnapshot
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local alive = player:GetAttribute("IsAlive") == true and humanoid ~= nil and humanoid.Health > 0
	local hunger = HungerSystem.GetHunger(player)
	return {
		userId = player.UserId,
		expiresAt = os.time() + CONFIG.REJOIN_GRACE_SECONDS,
		alive = alive,
		health = if humanoid then humanoid.Health else 0,
		oxygen = getNumberAttribute(player, "Oxygen", getMaxOxygen(player)),
		oxygenCapacityTier = getOxygenCapacityTier(player),
		hunger = if hunger ~= nil then hunger else GameConfig.HUNGER.MAX,
		pendingStarDust = getNumberAttribute(player, "PendingStarDust", 0),
		position = getSnapshotPosition(player),
		loadout = LoadoutSystem.GetRejoinSnapshot(player),
		sack = SackSystem.TakeRejoinSnapshot(player),
		crafting = CraftingSystem.TakeRejoinSnapshot(player),
		charges = RangedWeaponSystem.GetRejoinChargeSnapshot(player),
	}
end

local function persistGraceRoute(route: RunRoute, snapshot: ParticipantSnapshot)
	if graceWriteSnapshotByUserId[snapshot.userId] == snapshot then
		return
	end
	graceWriteSnapshotByUserId[snapshot.userId] = snapshot
	task.spawn(function()
		while snapshotsByUserId[snapshot.userId] == snapshot and snapshot.expiresAt > os.time() do
			if
				RunSessionRouting.MarkDisconnectedAsync(
					route.runId,
					snapshot.userId,
					currentDay(),
					route.partySize,
					snapshot.expiresAt
				)
			then
				if graceWriteSnapshotByUserId[snapshot.userId] == snapshot then
					graceWriteSnapshotByUserId[snapshot.userId] = nil
				end
				return
			end

			local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(snapshot.userId)
			if
				readSucceeded
				and userRoute ~= nil
				and (userRoute.runId ~= route.runId or userRoute.status == "Abandoned" or userRoute.status == "Expired")
			then
				if graceWriteSnapshotByUserId[snapshot.userId] == snapshot then
					graceWriteSnapshotByUserId[snapshot.userId] = nil
				end
				return
			end
			task.wait(CONFIG.ROUTE_WRITE_RETRY_SECONDS)
		end
		if graceWriteSnapshotByUserId[snapshot.userId] == snapshot then
			graceWriteSnapshotByUserId[snapshot.userId] = nil
		end
	end)
end

local function handlePlayerRemoving(player: Player)
	rejectedReturnByPlayer[player] = nil
	local departureRoute = activeRoute
	if
		not closing
		and departureRoute ~= nil
		and RunRouteRules.UsesFinalDeparture(departureRoute)
		and RunState.IsActive()
		and RunState.IsParticipant(player)
	then
		local pendingStarDust = math.max(0, getNumberAttribute(player, "PendingStarDust", 0))
		settledDisconnectedByUserId[player.UserId] = {
			userId = player.UserId,
			expiresAt = 0,
			alive = player:GetAttribute("IsAlive") == true,
			pendingStarDust = pendingStarDust,
			finalDeparture = true,
		}
		player:SetAttribute("RunSessionRejoinable", false)
		player:SetAttribute("RunSessionGraceActive", false)
		-- Publish the immutable departure facts before any yielding route write or
		-- downstream PlayerRemoving cleanup can mutate the player's state.
		participantDepartedSignal:Fire({
			runId = departureRoute.runId,
			userId = player.UserId,
			dayReached = currentDay(),
			astronautsRescued = currentRescues(),
			alive = player:GetAttribute("IsAlive") == true,
			pendingStarDust = pendingStarDust,
		})
		persistParticipantRouteExpiration(player.UserId, departureRoute.runId)
		return
	end
	local restoringSnapshot = restoringSnapshotsByUserId[player.UserId]
	if restoringSnapshot ~= nil then
		restoringSnapshotsByUserId[player.UserId] = nil
		local teammateRemains = hasConnectedTeammate(player)
		if
			not closing
			and activeRunId ~= nil
			and RunState.IsActive()
			and teammateRemains
			and restoringSnapshot.expiresAt > os.time()
		then
			snapshotsByUserId[player.UserId] = restoringSnapshot
			local route = activeRoute
			if route ~= nil then
				persistGraceRoute(route, restoringSnapshot)
			end
		else
			settledDisconnectedByUserId[player.UserId] = {
				userId = restoringSnapshot.userId,
				expiresAt = restoringSnapshot.expiresAt,
				alive = restoringSnapshot.alive,
				pendingStarDust = restoringSnapshot.pendingStarDust,
			}
			releaseSnapshot(restoringSnapshot)
			RunState.ExpireParticipant(player.UserId)
			if not teammateRemains then
				expireAllGraceSnapshots()
			end
			local runId = activeRunId
			if runId ~= nil then
				persistParticipantRouteExpiration(player.UserId, runId)
			end
		end
		return
	end
	if closing or activeRunId == nil or not RunState.IsActive() or not RunState.IsParticipant(player) then
		player:SetAttribute("RunSessionGraceActive", false)
		if
			not closing
			and activeRunId ~= nil
			and player:GetAttribute("RunSessionAuthorized") == true
			and player:GetAttribute("RejoiningRun") ~= true
			and player:GetAttribute("ActiveRunId") == activeRunId
		then
			persistParticipantRouteExpiration(player.UserId, activeRunId)
		end
		return
	end
	local teammateRemains = hasConnectedTeammate(player)
	if player:GetAttribute("RunSessionRejoinable") ~= true or not teammateRemains then
		settledDisconnectedByUserId[player.UserId] = {
			userId = player.UserId,
			expiresAt = 0,
			alive = player:GetAttribute("IsAlive") == true,
			pendingStarDust = math.max(0, getNumberAttribute(player, "PendingStarDust", 0)),
		}
		player:SetAttribute("RunSessionGraceActive", false)
		if not teammateRemains then
			expireAllGraceSnapshots()
		end
		local runId = activeRunId
		if runId ~= nil then
			persistParticipantRouteExpiration(player.UserId, runId)
		end
		return
	end

	local snapshot = captureSnapshot(player)
	snapshotsByUserId[player.UserId] = snapshot
	player:SetAttribute("RunSessionGraceActive", true)
	local route = activeRoute
	if route ~= nil then
		persistGraceRoute(route, snapshot)
	end
	task.delay(CONFIG.REJOIN_GRACE_SECONDS, function()
		expireSnapshot(player.UserId, snapshot, true)
	end)
end

local function closeRunRoute()
	if closing then
		return
	end
	closing = true
	-- Freeze connected settlement state synchronously with the terminal run
	-- transition. A player can leave before the settlement worker starts.
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			settledDisconnectedByUserId[player.UserId] = {
				userId = player.UserId,
				expiresAt = 0,
				alive = player:GetAttribute("IsAlive") == true,
				pendingStarDust = math.max(0, getNumberAttribute(player, "PendingStarDust", 0)),
			}
		end
	end
	for userId, snapshot in restoringSnapshotsByUserId do
		settledDisconnectedByUserId[userId] = {
			userId = snapshot.userId,
			expiresAt = snapshot.expiresAt,
			alive = snapshot.alive,
			pendingStarDust = snapshot.pendingStarDust,
		}
	end
	local snapshotsToRelease: { ParticipantSnapshot } = {}
	for _, snapshot in snapshotsByUserId do
		table.insert(snapshotsToRelease, snapshot)
	end
	for _, snapshot in snapshotsToRelease do
		local userId = snapshot.userId
		settledDisconnectedByUserId[userId] = {
			userId = snapshot.userId,
			expiresAt = snapshot.expiresAt,
			alive = snapshot.alive,
			pendingStarDust = snapshot.pendingStarDust,
		}
		expireSnapshot(userId, snapshot, false)
	end
	local runId = activeRunId
	if runId ~= nil then
		task.spawn(function()
			routeClosed = RunSessionRouting.CloseRunAsync(runId, game.JobId)
			routeCloseFinished = true
		end)
	else
		routeClosed = true
		routeCloseFinished = true
	end
end

-- Play Again: the old route must be closed (its players' user routes expired) before a new
-- reservation accepts them. Retries a failed close; true once closed or there is no route.
function RunSessionSystem.WaitForRouteClosed(timeoutSeconds: number, attempts: number): boolean
	local deadline = os.clock() + math.max(0, timeoutSeconds)
	while not routeCloseFinished and os.clock() < deadline do
		task.wait(0.25)
	end
	local tries = 1
	while routeCloseFinished and not routeClosed and tries < attempts and activeRunId ~= nil do
		tries += 1
		routeClosed = RunSessionRouting.CloseRunAsync(activeRunId :: string, game.JobId)
	end
	return routeClosed
end

function RunSessionSystem.GetRunId(): string?
	return activeRunId
end

-- Studio and local servers have no routed run id. Settlement and the index
-- share one generated id so an index write matches the run recap.
function RunSessionSystem.GetEffectiveRunId(): string
	if activeRunId ~= nil and activeRunId ~= "" then
		return activeRunId
	end
	if localRunId == nil then
		localRunId = `local-{HttpService:GenerateGUID(false)}`
	end
	return localRunId :: string
end

function RunSessionSystem.OnParticipantDeparted(callback: (ParticipantDeparture) -> ()): RBXScriptConnection
	return participantDepartedSignal.Event:Connect(callback)
end

function RunSessionSystem.GetExpectedParticipantUserIds(): { number }
	local route = activeRoute
	if route == nil then
		return {}
	end
	return table.clone(route.participantUserIds)
end

function RunSessionSystem.WaitForExpectedParticipantUserIds(timeoutSeconds: number?): ({ number }, boolean)
	if RunService:IsStudio() then
		local userIds: { number } = {}
		for _, player in Players:GetPlayers() do
			table.insert(userIds, player.UserId)
		end
		table.sort(userIds)
		return userIds, true
	end

	local timeout = timeoutSeconds or CONFIG.AUTHORIZATION_TIMEOUT_SECONDS
	if not isFiniteNumber(timeout) or timeout <= 0 then
		error("[RunSessionSystem] Expected-party timeout must be positive", 2)
	end
	local deadline = os.clock() + timeout
	repeat
		local route = activeRoute
		if route ~= nil then
			return table.clone(route.participantUserIds), true
		end
		local remaining = deadline - os.clock()
		if remaining <= 0 then
			break
		end
		task.wait(math.min(CONFIG.AUTHORIZATION_RETRY_SECONDS, remaining))
	until false

	return {}, false
end

function RunSessionSystem.GetDisconnectedParticipant(userId: number): DisconnectedParticipantSummary?
	local snapshot = snapshotsByUserId[userId]
	if snapshot ~= nil then
		return {
			userId = snapshot.userId,
			expiresAt = snapshot.expiresAt,
			alive = snapshot.alive,
			pendingStarDust = snapshot.pendingStarDust,
		}
	end
	local settled = settledDisconnectedByUserId[userId]
	return if settled then table.clone(settled) else nil
end

function RunSessionSystem.GetParticipantSettlementState(userId: number): ParticipantSettlementState?
	local restoringSnapshot = restoringSnapshotsByUserId[userId]
	if restoringSnapshot ~= nil then
		return {
			userId = userId,
			connected = true,
			alive = restoringSnapshot.alive,
			pendingStarDust = restoringSnapshot.pendingStarDust,
			expiresAt = restoringSnapshot.expiresAt,
			finalDeparture = false,
		}
	end
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil and RunState.IsParticipant(player) then
		return {
			userId = userId,
			connected = true,
			alive = player:GetAttribute("IsAlive") == true,
			pendingStarDust = math.max(0, getNumberAttribute(player, "PendingStarDust", 0)),
			expiresAt = 0,
			finalDeparture = false,
		}
	end
	local snapshot = snapshotsByUserId[userId]
	if snapshot ~= nil then
		return {
			userId = userId,
			connected = false,
			alive = snapshot.alive,
			pendingStarDust = snapshot.pendingStarDust,
			expiresAt = snapshot.expiresAt,
			finalDeparture = false,
		}
	end
	local settled = settledDisconnectedByUserId[userId]
	if settled == nil then
		return nil
	end
	return {
		userId = userId,
		connected = false,
		alive = settled.alive,
		pendingStarDust = settled.pendingStarDust,
		expiresAt = settled.expiresAt,
		finalDeparture = settled.finalDeparture == true,
	}
end

-- One player's share of a party award after their shop passes. An award that
-- lands before that player's pass check finishes pays x1 and isn't topped up
-- (docs/systems/LobbyShopSystem.md).
function RunSessionSystem.GetStarDustShare(userId: number, amount: number): number
	return ShopRules.ApplyCoinMultiplier(amount, PassOwnership.GetCoinMultiplier(userId))
end

function RunSessionSystem.AwardPendingStarDust(amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return 0
	end

	-- Keep restoration and reward credit in one non-yielding ownership pass.
	-- A restoring participant's snapshot is authoritative until restoration
	-- completes, so the connected Player attribute must not be credited too.
	-- Each participant's shop passes (2x Coins, VIP) scale their own share; the
	-- ownership cache is by userId, so it covers players who left or are rejoining.
	local function share(userId: number): number
		return RunSessionSystem.GetStarDustShare(userId, amount)
	end
	local awarded = 0
	local awardedByUserId: { [number]: boolean } = {}
	for userId, snapshot in snapshotsByUserId do
		snapshot.pendingStarDust = math.max(0, snapshot.pendingStarDust + share(userId))
		awardedByUserId[userId] = true
		awarded += 1
	end
	for userId, snapshot in restoringSnapshotsByUserId do
		if not awardedByUserId[userId] then
			snapshot.pendingStarDust = math.max(0, snapshot.pendingStarDust + share(userId))
			awardedByUserId[userId] = true
			awarded += 1
		end
	end
	for _, player in Players:GetPlayers() do
		if not awardedByUserId[player.UserId] and RunState.IsParticipant(player) then
			local current = player:GetAttribute("PendingStarDust")
			local currentAmount = if isFiniteNumber(current) then math.max(0, current) else 0
			player:SetAttribute("PendingStarDust", currentAmount + share(player.UserId))
			awardedByUserId[player.UserId] = true
			awarded += 1
		end
	end
	return awarded
end

-- Keep the receipt ledger independent of loadout and crafting dependencies.
local function bindBraceletOnboarding()
	local function beginRun()
		local userIds = RunSessionSystem.GetExpectedParticipantUserIds()
		if #userIds == 0 then
			userIds = RunState.GetParticipantUserIds()
		end
		BraceletOnboardingSystem.BeginRun(userIds)
	end
	RunSessionSystem.OnParticipantDeparted(function(departure)
		BraceletOnboardingSystem.MarkFinallyDeparted(departure.userId)
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			beginRun()
		end
	end)
	if RunState.IsActive() then
		beginRun()
	end
end

function RunSessionSystem.Init()
	bindBraceletOnboarding()
	if
		type(CONFIG.GAME_MAP_NAME) ~= "string"
		or CONFIG.GAME_MAP_NAME == ""
		or type(CONFIG.PLAYER_SPAWNS_FOLDER_NAME) ~= "string"
		or CONFIG.PLAYER_SPAWNS_FOLDER_NAME == ""
		or not isFiniteNumber(CONFIG.SAFE_SPAWN_HEIGHT_STUDS)
		or CONFIG.SAFE_SPAWN_HEIGHT_STUDS <= 0
		or CONFIG.HEARTBEAT_SECONDS <= 0
		or CONFIG.ROUTE_WRITE_RETRY_SECONDS <= 0
		or CONFIG.REJOIN_GRACE_SECONDS <= 0
		or CONFIG.AUTHORIZATION_RETRY_SECONDS <= 0
		or CONFIG.AUTHORIZATION_TIMEOUT_SECONDS <= 0
		or CONFIG.REJECT_RETURN_ATTEMPT_LIMIT < 1
		or CONFIG.REJECT_RETURN_ATTEMPT_LIMIT % 1 ~= 0
		or CONFIG.REJECT_RETURN_RETRY_SECONDS < 0
	then
		error("Foundation run-session timing values must be positive")
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(handlePlayerRemoving)
	TeleportService.TeleportInitFailed:Connect(handleRejectedTeleportInitFailed)
	RunState.OnStateChanged(function(state)
		if state == "Won" or state == "Lost" then
			closeRunRoute()
		end
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

function RunSessionSystem.Start()
	while not closing do
		task.wait(CONFIG.HEARTBEAT_SECONDS)
		if closing then
			break
		end
		local route = activeRoute
		if route == nil then
			continue
		end

		local dayReached = currentDay()
		if not RunSessionRouting.HeartbeatRunAsync(route.runId, game.JobId, dayReached) then
			warn(`[RunSessionSystem] Route heartbeat failed for {route.runId}; rejoin is unavailable until restored`)
			continue
		end
		route.dayReached = dayReached
		route.updatedAt = os.time()
		for _, player in Players:GetPlayers() do
			if RunState.IsParticipant(player) and player:GetAttribute("RunSessionAuthorized") == true then
				RunSessionRouting.MarkConnectedAsync(route.runId, player.UserId, dayReached, route.partySize)
			end
		end
		local disconnectedSnapshots: { ParticipantSnapshot } = {}
		for _, snapshot in snapshotsByUserId do
			table.insert(disconnectedSnapshots, snapshot)
		end
		for _, snapshot in disconnectedSnapshots do
			local userId = snapshot.userId
			if snapshot.expiresAt <= os.time() then
				expireSnapshot(userId, snapshot, true)
				continue
			end
			local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(userId)
			if not readSucceeded then
				continue
			end
			if userRoute == nil then
				persistGraceRoute(route, snapshot)
			elseif userRoute.runId ~= route.runId then
				expireSnapshot(userId, snapshot, false)
			elseif userRoute.status == "Abandoned" or userRoute.status == "Expired" then
				expireSnapshot(userId, snapshot, false)
			elseif userRoute.status ~= "Grace" then
				persistGraceRoute(route, snapshot)
			end
		end
	end
end

return RunSessionSystem
