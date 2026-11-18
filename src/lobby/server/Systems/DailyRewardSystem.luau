--!strict

-- Lobby side of Daily Rewards (docs/specs/lobby-daily-rewards.md "Server and client
-- split"): sends each player their place on the 7-day track and pays one claim per UTC
-- day. A claim's class, coins and Lucky Rerolls land in one profile change, confirmed
-- saved before the client hears "claimed".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local DailyRewardNetwork = require(ReplicatedStorage.Shared.Modules.DailyRewardNetwork)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)
local UtcDay = require(ReplicatedStorage.Shared.Modules.UtcDay)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
local ShopPolicy = require(ServerScriptService.ServerShared.Shop.ShopPolicy)

type Limits = {
	lastSync: number,
	lastClaim: number,
	claiming: boolean,
}

local DailyRewardSystem = {
	Priority = 17,
}

local Packets = DailyRewardNetwork.Packets
local Action = DailyRewardNetwork.Action
local ResultCode = DailyRewardNetwork.ResultCode
local DAY_SECONDS = UtcDay.DAY_SECONDS

local limitsByPlayer: { [Player]: Limits } = {}
-- Studio only: days added to a player's clock by STUDIO_NEXT_DAY_ATTRIBUTE.
local studioDayOffsets: { [Player]: number } = {}
local initialized = false

local function limits(player: Player): Limits
	local current = limitsByPlayer[player]
	if current == nil then
		current = { lastSync = -math.huge, lastClaim = -math.huge, claiming = false }
		limitsByPlayer[player] = current
	end
	return current
end

local function now(player: Player): number
	return os.time() + (studioDayOffsets[player] or 0) * DAY_SECONDS
end

local function classOwned(data: any, classId: string?): boolean
	return classId ~= nil
		and type(data.Classes) == "table"
		and type(data.Classes.Owned) == "table"
		and data.Classes.Owned[classId] == true
end

-- Sends the owner where they are on the track.
function DailyRewardSystem.Publish(player: Player)
	if player.Parent ~= Players or not PlayerDataService.IsReady(player) then
		return
	end
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return
	end
	local clock = now(player)
	local daily = DailyRewardRules.Normalize(data.DailyRewards)
	Packets.DailySnapshot.sendTo({
		nextDay = daily.NextDay,
		claimedToday = DailyRewardRules.HasClaimedToday(daily, DailyRewardRules.GetDay(clock)),
		-- In the real clock, so the client's countdown matches its own time.
		nextResetAt = DailyRewardRules.GetNextResetAt(clock) - (studioDayOffsets[player] or 0) * DAY_SECONDS,
		weeks = daily.Weeks,
		restricted = ShopPolicy.IsRestricted(player),
		classOwned = classOwned(data, DailyRewardRules.GetClassId(DailyRewardConfig.DAY_COUNT)),
	}, player)
end

local function sendResult(player: Player, requestId: number, result: number, payout: DailyRewardRules.Payout?)
	if player.Parent ~= Players then
		return
	end
	Packets.DailyResult.sendTo({
		requestId = requestId,
		result = result,
		day = if payout then payout.day else 0,
		coins = if payout then payout.coins else 0,
		lucky = if payout then payout.lucky else 0,
		classId = if payout and payout.classId then payout.classId else "",
	}, player)
end

local function claim(player: Player, requestId: number)
	local state = limits(player)
	local clock = os.clock()
	if state.claiming or clock - state.lastClaim < DailyRewardConfig.CLAIM_COOLDOWN_SECONDS then
		sendResult(player, requestId, ResultCode.RateLimited)
		return
	end
	state.lastClaim = clock
	state.claiming = true
	local restricted = ShopPolicy.AwaitRestricted(player, DailyRewardConfig.POLICY_WAIT_SECONDS)
	if player.Parent ~= Players then
		state.claiming = false
		return
	end
	-- A class-shop change waiting on its save confirms by Classes.Revision; a Day 7 grant
	-- bumps that revision, which would strand the shop's pending flag. Wait it out.
	if player:GetAttribute(ClassConfig.ATTRIBUTES.MUTATION_PENDING) == true then
		state.claiming = false
		sendResult(player, requestId, ResultCode.NotReady)
		DailyRewardSystem.Publish(player)
		return
	end
	local result: DailyRewardRules.ClaimResult = "Invalid"
	local payout: DailyRewardRules.Payout? = nil
	local day = -1
	local claimedAt = now(player)
	PlayerDataService.UpdateDailyRewards(player, function(data): boolean
		result, payout = DailyRewardRules.Claim(data, claimedAt, restricted)
		day = DailyRewardRules.GetDay(claimedAt)
		return result == "Claimed"
	end)
	if result ~= "Claimed" then
		state.claiming = false
		sendResult(player, requestId, (ResultCode :: any)[result] or ResultCode.Invalid)
		DailyRewardSystem.Publish(player)
		return
	end
	if payout ~= nil and payout.coins > 0 then
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.DailyReward
		)
	end
	-- The HUD coins, the class menu and the shop's Lucky count follow profile snapshots.
	PlayerDataService.PublishSnapshot(player)
	local saved = PlayerDataService.SaveAndConfirm(player, PlayerDataService.GetDailyClaimMarker(day))
	state.claiming = false
	-- On a failed save the claim stays in memory, so it can't pay twice; the autosave
	-- keeps it.
	sendResult(player, requestId, if saved then ResultCode.Claimed else ResultCode.SaveFailed, payout)
	DailyRewardSystem.Publish(player)
end

-- Sends everyone their new day when the UTC day turns over.
local function watchMidnight()
	while true do
		local clock = os.time()
		task.wait(math.max(1, DailyRewardRules.GetNextResetAt(clock) - clock + 1))
		for _, player in Players:GetPlayers() do
			task.spawn(DailyRewardSystem.Publish, player)
		end
	end
end

function DailyRewardSystem.Init()
	if initialized or not DailyRewardConfig.ENABLED then
		return
	end
	initialized = true
	Packets.DailyRequest.listen(function(request: any, player: Player?)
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
			if clock - state.lastSync < DailyRewardConfig.SYNC_COOLDOWN_SECONDS then
				return
			end
			state.lastSync = clock
			DailyRewardSystem.Publish(player)
		elseif request.action == Action.Claim then
			claim(player, requestId)
		end
	end)
	-- Profile loads and changes (a class equipped, coins spent) refresh the screen, and so
	-- does the region check finishing.
	PlayerDataService.OnSnapshotChanged(function(player: Player)
		if PlayerDataService.IsReady(player) then
			DailyRewardSystem.Publish(player)
		end
	end)
	ShopPolicy.OnChanged(function(player: Player)
		DailyRewardSystem.Publish(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		limitsByPlayer[player] = nil
		studioDayOffsets[player] = nil
	end)
	if RunService:IsStudio() then
		local function watchStudioNextDay(player: Player)
			player:GetAttributeChangedSignal(DailyRewardConfig.STUDIO_NEXT_DAY_ATTRIBUTE):Connect(function()
				studioDayOffsets[player] = (studioDayOffsets[player] or 0) + 1
				DailyRewardSystem.Publish(player)
			end)
		end
		Players.PlayerAdded:Connect(watchStudioNextDay)
		for _, player in Players:GetPlayers() do
			watchStudioNextDay(player)
		end
	end
end

function DailyRewardSystem.Start()
	if DailyRewardConfig.ENABLED then
		task.spawn(watchMidnight)
	end
end

return DailyRewardSystem
