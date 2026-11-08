--!strict

-- Which run events count toward daily quests, and for whom
-- (docs/specs/lobby-quests.md "Tests"), with fake event sources.

local ServerScriptService = game:GetService("ServerScriptService")

local QuestTrackingSystem = require(ServerScriptService.Server.Systems.QuestTrackingSystem)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local count = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		count += 1
	end

	local handlers: { [string]: any } = {}
	local adds: { { player: any, kind: string, amount: number? } } = {}
	local alive = { name = "alive" }
	local dead = { name = "dead" }
	local spectator = { name = "spectator" }
	local participants = { [alive] = true, [dead] = true }
	local living = { [alive] = true }
	local function listen(name: string)
		return function(callback)
			handlers[name] = callback
		end
	end
	QuestTrackingSystem.Bind({
		onEaten = listen("eaten"),
		onMiningHit = listen("mining"),
		onFuelAccepted = listen("fuel"),
		onCacheOpened = listen("cache"),
		onEnemyDefeated = listen("enemy"),
		onCrafted = listen("crafted"),
		onRescueDelivered = listen("rescue"),
		onDayAdvanced = listen("day"),
		onRaidFinished = listen("raid"),
		players = function(): { any }
			return { alive, dead, spectator }
		end,
		isParticipant = function(player: any): boolean
			return participants[player] == true
		end,
		isAlive = function(player: any): boolean
			return living[player] == true
		end,
		add = function(player: any, kind: string, amount: number?)
			table.insert(adds, { player = player, kind = kind, amount = amount })
		end,
	} :: any)

	local function last(): any
		return adds[#adds]
	end
	local function countKind(kind: string): number
		local n = 0
		for _, entry in adds do
			if entry.kind == kind then
				n += 1
			end
		end
		return n
	end

	local playerEvents: { [string]: string } =
		{ eaten = "Eat", mining = "MineHit", fuel = "Fuel", cache = "Cache", enemy = "Defeat", crafted = "Craft" }
	for name, kind in playerEvents do
		handlers[name](dead)
		check(last().kind == kind and last().player == dead, name .. " counts for a participant")
		local before = #adds
		handlers[name](spectator)
		check(#adds == before, name .. " ignores a non-participant")
	end
	local before = #adds
	handlers.fuel(nil)
	check(#adds == before, "fuel with no player counts nobody")

	handlers.rescue()
	check(countKind("Rescue") == 2, "a rescue counts for every participant, alive or not")

	handlers.day(4, 6)
	local survived = 0
	for _, entry in adds do
		if entry.kind == "SurviveDay" then
			survived += 1
			check(entry.player == alive and entry.amount == 2, "days count the living, by days advanced")
		end
	end
	check(survived == 1, "only the living participant survived the days")
	before = #adds
	handlers.day(6, 6)
	check(#adds == before, "no day advanced, nothing counted")

	handlers.raid("r1", 1, "Aborted")
	handlers.raid("r2", 2, "Cancelled")
	check(countKind("SurviveRaid") == 0, "aborted and cancelled raids don't count")
	handlers.raid("r3", 3, "Cleared")
	check(countKind("SurviveRaid") == 1 and last().player == alive, "a cleared raid counts the living")
	return { casesTested = count }
end

return Tests
