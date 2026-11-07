--!strict
-- Submits each player's saved stats to the global leaderboard stores, in whichever place
-- holds their profile. It follows PlayerDataService snapshots, so a profile load backfills
-- old stats and every settlement path is covered. A write happens only when a score
-- changed since this server last wrote it, and the stored score is never lowered.
-- Studio never writes (profiles there are ProfileStore mocks). Started by the lobby's
-- LeaderboardSystem and the game's LeaderboardScoreSystem.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LeaderboardConfig = require(ReplicatedStorage.Shared.Config.LeaderboardConfig)
local LeaderboardRules = require(script.Parent.LeaderboardRules)
local PlayerDataService = require(script.Parent.PlayerDataService)

type BoardSpec = LeaderboardConfig.BoardSpec

local LeaderboardScores = {}

-- The last score this server sent per player and board.
local written: { [Player]: { [string]: number } } = {}
local stores: { [string]: OrderedDataStore } = {}
-- Config fields a ready snapshot didn't have; a typo would otherwise never write.
local warnedFields: { [string]: boolean } = {}
local started = false

local function getStore(name: string): OrderedDataStore
	local store: OrderedDataStore? = stores[name]
	if store == nil then
		local created = DataStoreService:GetOrderedDataStore(name)
		stores[name] = created
		return created
	end
	return store
end

local function write(player: Player, spec: BoardSpec, userId: number, value: number)
	local key = tostring(userId)
	local failure: unknown = nil
	for attempt = 1, LeaderboardConfig.WRITE_ATTEMPTS do
		-- Returning nil cancels the write when the stored score is already as high. The
		-- engine allows that; the type definitions only list a number return.
		local transform = function(stored: number?): number?
			return LeaderboardRules.Merge(stored, value)
		end
		local ok, result = pcall(function()
			getStore(spec.storeName):UpdateAsync(key, transform :: any)
		end)
		if ok then
			return
		end
		failure = result
		if attempt < LeaderboardConfig.WRITE_ATTEMPTS then
			task.wait(LeaderboardConfig.WRITE_BACKOFF_SECONDS * attempt)
		end
	end
	warn(`[LeaderboardScores] {spec.key} score for {userId} was not saved: {failure}`)
	-- Let the next snapshot try again.
	local byBoard = written[player]
	if byBoard ~= nil and byBoard[spec.key] == value then
		byBoard[spec.key] = nil
	end
end

local function submit(player: Player, snapshot: { [string]: unknown })
	if snapshot.ready ~= true or player.Parent ~= Players or player.UserId <= 0 then
		return
	end
	local byBoard = written[player]
	if byBoard == nil then
		byBoard = {}
		written[player] = byBoard
	end
	for _, spec in LeaderboardConfig.BOARDS do
		if snapshot[spec.statField] == nil and not warnedFields[spec.statField] then
			warnedFields[spec.statField] = true
			warn(`[LeaderboardScores] Profile snapshots have no "{spec.statField}" for the {spec.key} board`)
		end
		local value = LeaderboardRules.ScoreFor(spec, snapshot)
		if value ~= nil and LeaderboardRules.ShouldSubmit(byBoard[spec.key], value) then
			byBoard[spec.key] = value
			task.spawn(write, player, spec, player.UserId, value)
		end
	end
end

function LeaderboardScores.Start()
	if started or not LeaderboardConfig.ENABLED or RunService:IsStudio() then
		return
	end
	started = true
	PlayerDataService.OnSnapshotChanged(function(player: Player, snapshot: PlayerDataService.ProfileSnapshot)
		submit(player, snapshot :: any)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		written[player] = nil
	end)
	-- Profiles that loaded before this subscribed.
	for _, player in Players:GetPlayers() do
		submit(player, PlayerDataService.GetSnapshot(player) :: any)
	end
end

return LeaderboardScores
