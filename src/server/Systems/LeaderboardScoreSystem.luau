--!strict
-- Runs settle in this place, so it submits leaderboard scores too. The lobby's
-- LeaderboardSystem submits there and draws the boards (docs/specs/lobby-leaderboards.md).

local ServerScriptService = game:GetService("ServerScriptService")

local LeaderboardScores = require(ServerScriptService.ServerShared.Data.LeaderboardScores)

local LeaderboardScoreSystem = {}

function LeaderboardScoreSystem.Start()
	LeaderboardScores.Start()
end

return LeaderboardScoreSystem
