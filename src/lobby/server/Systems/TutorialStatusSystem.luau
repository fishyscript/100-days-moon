--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local Packets = FoundationNetwork.Packets

local TutorialStatusSystem = {
	Priority = 12,
}

local revisions: { [Player]: number } = {}
local lastCommandAt: { [Player]: number } = {}
local lastSyncAt: { [Player]: number } = {}
local initialized = false

local function nextRevision(player: Player): number
	local revision = ((revisions[player] or 0) + 1) % 65536
	revisions[player] = revision
	return revision
end

local function statusValue(status: string): number
	if status == "Completed" then
		return FoundationNetwork.TutorialStatus.Completed
	elseif status == "Skipped" then
		return FoundationNetwork.TutorialStatus.Skipped
	elseif status == "Active" or status == "NotStarted" then
		return FoundationNetwork.TutorialStatus.Active
	end
	return FoundationNetwork.TutorialStatus.Unavailable
end

local function rewardStateValue(rewardState: string): number
	if rewardState == "Granted" then
		return FoundationNetwork.TutorialRewardState.Granted
	elseif rewardState == "Forfeited" then
		return FoundationNetwork.TutorialRewardState.Forfeited
	end
	return FoundationNetwork.TutorialRewardState.Eligible
end

local function entryModeValue(data: any): number
	if data == nil then
		return FoundationNetwork.TutorialEntryMode.None
	end
	local tutorial = data.Tutorial
	if tutorial.Status == "Completed" or tutorial.Status == "Skipped" then
		return FoundationNetwork.TutorialEntryMode.None
	end
	return FoundationNetwork.TutorialEntryMode.Automatic
end

local function publish(player: Player)
	if player.Parent ~= Players then
		return
	end
	local data = PlayerDataService.GetProfileData(player)
	local tutorial = if data then data.Tutorial else nil
	local mask = if tutorial then tutorial.CompletedMask else 0
	Packets.TutorialSnapshot.sendTo({
		revision = nextRevision(player),
		completionEvent = 0,
		stepEvent = 0,
		completedStep = 0,
		stepDetail = "",
		status = if tutorial then statusValue(tutorial.Status) else FoundationNetwork.TutorialStatus.Unavailable,
		version = TUTORIAL.VERSION,
		entryMode = entryModeValue(data),
		activeStep = TutorialRules.FirstIncompleteStep(mask),
		completedMask = mask,
		replaying = false,
		rewardState = if tutorial
			then rewardStateValue(tutorial.RewardState)
			else FoundationNetwork.TutorialRewardState.Eligible,
		bonusGranted = tutorial ~= nil and tutorial.RewardState == "Granted",
		canSkip = false,
		canReplay = false,
		saving = false,
	}, player)
end

function TutorialStatusSystem.Init()
	if initialized then
		return
	end
	initialized = true

	Packets.TutorialCommand.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		if request.action == FoundationNetwork.TutorialCommandAction.Sync then
			local now = os.clock()
			if now - (lastSyncAt[player] or -math.huge) < TUTORIAL.COMMAND_COOLDOWN_SECONDS then
				return
			end
			lastSyncAt[player] = now
			publish(player)
			return
		end

		local now = os.clock()
		if now - (lastCommandAt[player] or -math.huge) < TUTORIAL.COMMAND_COOLDOWN_SECONDS then
			return
		end
		lastCommandAt[player] = now

		if
			request.action == FoundationNetwork.TutorialCommandAction.Replay
			or request.action == FoundationNetwork.TutorialCommandAction.EndReplay
		then
			-- Reserved command values are accepted during the rolling-deploy window,
			-- but V3 never creates a separate tutorial expedition.
			player:SetAttribute("ReplayTrainingQueued", false)
			publish(player)
		end
	end)

	PlayerDataService.OnSnapshotChanged(function(player)
		publish(player)
	end)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("ReplayTrainingQueued", false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		revisions[player] = nil
		lastCommandAt[player] = nil
		lastSyncAt[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		player:SetAttribute("ReplayTrainingQueued", false)
	end
end

return TutorialStatusSystem
