--!strict

-- Infinite mode past day 100 (docs/specs/infinite-mode.md). When an infinite run passes the
-- milestone day, depleted ore and eaten food start respawning. Day counting, raid scaling
-- and the wipe result live in DayCycle, RaidDirector and RunState through RunModeRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ConsumableSpawner = require(script.Parent.ConsumableSpawner)
local DayCycle = require(script.Parent.DayCycle)
local OreSpawner = require(script.Parent.OreSpawner)

local CONFIG = GameConfig.INFINITE_MODE

local InfiniteModeSystem = {
	Priority = 101,
}

function InfiniteModeSystem.Init(): ()
	DayCycle.OnInfiniteMilestone(function(): ()
		OreSpawner.EnableResupply(CONFIG.ORE_RESPAWN_SECONDS)
		ConsumableSpawner.EnableResupply(CONFIG.FOOD_RESPAWN_SECONDS)
	end)
end

return InfiniteModeSystem
