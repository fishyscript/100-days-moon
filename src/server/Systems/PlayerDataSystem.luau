--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)

local PlayerDataSystem = {
	Priority = 1,
}

function PlayerDataSystem.Init()
	PlayerDataService.Init()
end

return PlayerDataSystem
