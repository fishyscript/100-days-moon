--!strict

-- Counts run gameplay toward each player's daily quests
-- (docs/specs/lobby-quests.md "Quest pool"). Only run participants count, and
-- survival quests count only players alive in the run. Claims happen in the
-- lobby; this place only adds progress.

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

-- Where the counted events come from. Init wires the real systems; tests pass
-- their own (QuestTrackingTests).
export type Sources = {
	onEaten: (callback: (Player) -> ()) -> (),
	onMiningHit: (callback: (Player) -> ()) -> (),
	onFuelAccepted: (callback: (Player?) -> ()) -> (),
	onCacheOpened: (callback: (Player) -> ()) -> (),
	onEnemyDefeated: (callback: (Player) -> ()) -> (),
	onCrafted: (callback: (Player) -> ()) -> (),
	onRescueDelivered: (callback: () -> ()) -> (),
	onDayAdvanced: (callback: (number, number) -> ()) -> (),
	onRaidFinished: (callback: (string, number, string) -> ()) -> (),
	players: () -> { Player },
	isParticipant: (Player) -> boolean,
	isAlive: (Player) -> boolean,
	add: (Player, string, number?) -> (),
}

local QuestTrackingSystem = {
	-- Any order works: the events it listens to exist once their modules load.
	Priority = 95,
}

local initialized = false

function QuestTrackingSystem.Bind(sources: Sources)
	local function count(player: Player?, kind: string, amount: number?)
		if player ~= nil and sources.isParticipant(player) then
			sources.add(player, kind, amount)
		end
	end
	-- Every participant still alive in the run.
	local function countAlive(kind: string, amount: number?)
		for _, player in sources.players() do
			if sources.isParticipant(player) and sources.isAlive(player) then
				sources.add(player, kind, amount)
			end
		end
	end
	sources.onEaten(function(player: Player)
		count(player, "Eat")
	end)
	sources.onMiningHit(function(player: Player)
		count(player, "MineHit")
	end)
	sources.onFuelAccepted(function(player: Player?)
		count(player, "Fuel")
	end)
	sources.onCacheOpened(function(player: Player)
		count(player, "Cache")
	end)
	sources.onEnemyDefeated(function(player: Player)
		count(player, "Defeat")
	end)
	sources.onCrafted(function(player: Player)
		count(player, "Craft")
	end)
	-- A rescue counts for the whole party, like its coin reward.
	sources.onRescueDelivered(function()
		for _, player in sources.players() do
			count(player, "Rescue")
		end
	end)
	-- Days follow the game's day counter, so a night with rescue bonus days
	-- counts every day it adds.
	sources.onDayAdvanced(function(previousDay: number, currentDay: number)
		local days = currentDay - previousDay
		if days > 0 then
			countAlive("SurviveDay", days)
		end
	end)
	-- Only a raid the party saw through; an aborted or cancelled one doesn't count.
	sources.onRaidFinished(function(_raidId: string, _index: number, outcome: string)
		if outcome == "Cleared" then
			countAlive("SurviveRaid")
		end
	end)
end

function QuestTrackingSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local QuestProgress = require(ServerScriptService.ServerShared.Quests.QuestProgress)
	local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
	local CraftingSystem = require(script.Parent.CraftingSystem)
	local DayCycle = require(script.Parent.DayCycle)
	local EnemySystem = require(script.Parent.EnemySystem)
	local HungerSystem = require(script.Parent.HungerSystem)
	local LootCacheSystem = require(script.Parent.LootCacheSystem)
	local MiningSystem = require(script.Parent.MiningSystem)
	local RaidDirector = require(script.Parent.RaidDirector)
	local RescueSystem = require(script.Parent.RescueSystem)
	local RunState = require(script.Parent.RunState)
	local ShieldGenerator = require(script.Parent.ShieldGenerator)
	QuestTrackingSystem.Bind({
		onEaten = function(callback)
			HungerSystem.OnEaten(function(player: Player)
				callback(player)
			end)
		end,
		onMiningHit = function(callback)
			MiningSystem.OnHitAccepted(function(player: Player)
				callback(player)
			end)
		end,
		onFuelAccepted = function(callback)
			ShieldGenerator.OnFuelAccepted(function(player: Player?)
				callback(player)
			end)
		end,
		onCacheOpened = function(callback)
			LootCacheSystem.OnOpened(callback)
		end,
		onEnemyDefeated = function(callback)
			EnemySystem.OnEnemyDefeated(function(player: Player)
				callback(player)
			end)
		end,
		onCrafted = function(callback)
			CraftingSystem.OnCrafted(function(player: Player)
				callback(player)
			end)
		end,
		onRescueDelivered = function(callback)
			RescueSystem.OnDelivered(callback)
		end,
		onDayAdvanced = function(callback)
			DayCycle.OnDayAdvanced(callback)
		end,
		onRaidFinished = function(callback)
			RaidDirector.OnRaidFinished(function(raidId: string, index: number, outcome: any)
				callback(raidId, index, outcome)
			end)
		end,
		players = function(): { Player }
			return Players:GetPlayers()
		end,
		isParticipant = function(player: Player): boolean
			return player.Parent == Players and RunState.IsParticipant(player)
		end,
		isAlive = RunState.IsPlayerAliveInRun,
		add = function(player: Player, kind: string, amount: number?)
			-- A dev run saves nothing (docs/specs/dev-panel.md).
			if not DevRun.IsActive() then
				QuestProgress.Add(player, kind, amount)
			end
		end,
	})
end

return QuestTrackingSystem
