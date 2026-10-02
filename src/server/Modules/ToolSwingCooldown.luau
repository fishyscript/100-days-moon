--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.MeleeWeaponRules)

-- Mining and melee share one physical tool swing, including across equipment changes.
local nextSwingAt: { [Player]: number } = {}
local Cooldown = {}

function Cooldown.Reserve(player: Player, seconds: number, grace: number): boolean
	local accepted, nextAt = Rules.ReserveSwing(os.clock(), nextSwingAt[player] or -math.huge, seconds, grace)
	if accepted then
		nextSwingAt[player] = nextAt
	end
	return accepted
end

Players.PlayerRemoving:Connect(function(player)
	nextSwingAt[player] = nil
end)

return Cooldown
