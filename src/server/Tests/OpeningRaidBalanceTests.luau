--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local OpeningRaidBalanceTests = {}

function OpeningRaidBalanceTests.Run(): { casesTested: number }
	local combat = (GameConfig.RAIDS.FIRST_CONTACT :: any).COMBAT
	assert(type(combat) == "table", "First Contact needs its own close-range pickaxe combat profile")
	assert(
		combat.MAX_HEALTH == GameConfig.MELEE.PICKAXE.DAMAGE * 3,
		"opening aliens must take three normal pickaxe hits"
	)
	assert(GameConfig.ENEMIES.SwordAlien.maxHealth == 75, "recurring sword alien health must remain unchanged")
	assert(GameConfig.ENEMIES.RifleAlien.maxHealth == 75, "recurring rifle alien health must remain unchanged")
	assert(combat.SPAWN_MIN_DISTANCE_STUDS >= 28, "opening spawns need room around camp")
	assert(combat.SPAWN_MAX_DISTANCE_STUDS <= 40, "opening corpses must stay within a short return trip")
	assert(combat.SPAWN_CENTER_DISTANCE_STUDS >= combat.SPAWN_MIN_DISTANCE_STUDS, "drop center below allowed ring")
	assert(combat.SPAWN_CENTER_DISTANCE_STUDS <= combat.SPAWN_MAX_DISTANCE_STUDS, "drop center above allowed ring")
	local rules = require(ReplicatedStorage.Shared.Modules.OpeningRaidRules)
	assert(rules.GetMaxHealth(75, true) == 45, "opening spawn health")
	assert(rules.GetMaxHealth(75, false) == 75, "recurring spawn health")
	assert(rules.GetMaxHealth(20, true) == 20, "opening profile must not increase weaker enemy health")
	assert(rules.GetSpawnCenterDistance(83, true) == 34, "opening UFO/drop center")
	assert(rules.GetSpawnCenterDistance(83, false) == 83, "recurring UFO/drop center")
	assert(
		rules.IsPositionAllowed(Vector3.new(34, 100, 0), Vector3.zero, {}),
		"ground elevation must not inflate range"
	)
	assert(not rules.IsPositionAllowed(Vector3.new(41, 0, 0), Vector3.zero, {}), "reject distant drop")
	assert(not rules.IsPositionAllowed(Vector3.new(27, 0, 0), Vector3.zero, {}), "reject drop inside camp")
	assert(
		not rules.IsPositionAllowed(Vector3.new(34, 0, 0), Vector3.zero, { Vector3.new(36, 0, 0) }),
		"reject player overlap"
	)
	assert(
		rules.IsPositionAllowed(Vector3.new(34, 0, 0), Vector3.zero, { Vector3.new(26, 0, 0) }),
		"accept safe player spacing"
	)
	local spawnCenter = Vector3.new(combat.SPAWN_CENTER_DISTANCE_STUDS, 0, 0)
	for seed = 1, 10000 do
		local random = Random.new(seed)
		local positions: { Vector3 } = {}
		for _ = 1, GameConfig.RAIDS.SCHEDULE[1].maxAlive do
			local placed = false
			for _ = 1, combat.SPAWN_SAMPLE_ATTEMPTS do
				local position = spawnCenter + rules.GetSpawnOffset(random, true)
				if not rules.IsPositionAllowed(position, Vector3.zero, {}) then
					continue
				end
				local separated = true
				for _, previous in positions do
					if (position - previous).Magnitude < GameConfig.RAIDS.SPAWN_MIN_SEPARATION_STUDS then
						separated = false
						break
					end
				end
				if separated then
					table.insert(positions, position)
					placed = true
					break
				end
			end
			assert(placed, `opening wave cannot fit within the close drop ring for seed {seed}`)
		end
	end
	return { casesTested = 10018 }
end

return table.freeze(OpeningRaidBalanceTests)
