--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.CacheLootRules)
local Tests = {}

local function isRegistered(spawnKind: string, itemType: string): boolean
	if spawnKind == "Consumable" then
		return (GameConfig.CONSUMABLES :: any)[itemType] ~= nil
	end
	if (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[itemType] ~= nil then
		return true
	end
	for _, resource in GameConfig.MINING.RESOURCES :: any do
		for _, pickup in resource.pickupItemTypes do
			if pickup == itemType then
				return true
			end
		end
	end
	return false
end

local function fixture(): any
	return {
		displayName = "Test Cache",
		templateName = "SupplyCache",
		starDust = 15,
		guaranteed = { { spawnKind = "Consumable", itemType = "RationBar" } },
		rolls = {
			count = 2,
			pool = {
				{ spawnKind = "WorldItem", itemType = "Battery", weight = 1 },
				{ spawnKind = "WorldItem", itemType = "Coal_Chunk", weight = 3 },
				{ spawnKind = "WorldItem", itemType = "Iron_Chunk", weight = 6 },
			},
		},
	}
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[CacheLootRulesTests] {message}`)
	end
	local definitions: { [string]: Rules.Definition } = GameConfig.CACHES.DEFINITIONS
	for _, definition in definitions do
		Rules.ValidateDefinition(definition, isRegistered)
		-- The Signal Beacon's supply pod is the one cache with no draws (guaranteed items only).
		local expectedRolls = if definition == definitions.SupplyPod then 0 else 2
		expect(
			definition.rolls.count == expectedRolls and definition.templateName == "SupplyCache",
			"catalog contract drifted"
		)
		for seed = 1, 32 do
			local first = Rules.Roll(definition, Random.new(seed))
			local second = Rules.Roll(definition, Random.new(seed))
			expect(#first == #definition.guaranteed + definition.rolls.count, "wrong roll count")
			local drawn: { [string]: boolean } = {}
			for index, item in first do
				expect(
					item.itemType == second[index].itemType and item.spawnKind == second[index].spawnKind,
					"nondeterministic roll"
				)
				if index <= #definition.guaranteed then
					expect(
						item.itemType == definition.guaranteed[index].itemType,
						"guaranteed item missing or reordered"
					)
				else
					local key = `{item.spawnKind}:{item.itemType}`
					expect(not drawn[key], "pool entry drawn twice")
					drawn[key] = true
				end
			end
		end
	end
	local function reject(label: string, mutate: (any) -> ()): ()
		local definition = fixture()
		mutate(definition)
		local ok, message = pcall(function(): boolean
			Rules.ValidateDefinition(definition, isRegistered)
			return true
		end)
		expect(
			not ok and string.find(tostring(message), "CacheLootRules", 1, true) ~= nil,
			`accepted {label} or unclear error`
		)
	end
	for _, field in { "displayName", "templateName", "starDust", "guaranteed", "rolls" } do
		reject(`missing {field}`, function(definition: any): ()
			definition[field] = nil
		end)
	end
	reject("missing pool", function(definition: any): ()
		definition.rolls.pool = nil
	end)
	reject("missing count", function(definition: any): ()
		definition.rolls.count = nil
	end)
	reject("zero weight", function(definition: any): ()
		definition.rolls.pool[1].weight = 0
	end)
	reject("negative weight", function(definition: any): ()
		definition.rolls.pool[1].weight = -1
	end)
	reject("infinite weight", function(definition: any): ()
		definition.rolls.pool[1].weight = math.huge
	end)
	reject("NaN weight", function(definition: any): ()
		definition.rolls.pool[1].weight = 0 / 0
	end)
	reject("unknown kind", function(definition: any): ()
		definition.rolls.pool[1].spawnKind = "Unknown"
	end)
	reject("loadout tool", function(definition: any): ()
		definition.rolls.pool[1].spawnKind = "LoadoutPickup"
	end)
	reject("unknown item", function(definition: any): ()
		definition.rolls.pool[1].itemType = "NotRegistered"
	end)
	reject("unknown guaranteed item", function(definition: any): ()
		definition.guaranteed[1].itemType = "NotRegistered"
	end)
	reject("oversized count", function(definition: any): ()
		definition.rolls.count = 4
	end)
	reject("fractional count", function(definition: any): ()
		definition.rolls.count = 1.5
	end)
	reject("negative count", function(definition: any): ()
		definition.rolls.count = -1
	end)
	reject("duplicate entry", function(definition: any): ()
		definition.rolls.pool[2] = table.clone(definition.rolls.pool[1])
	end)
	reject("sparse pool", function(definition: any): ()
		definition.rolls.pool[2] = nil
	end)
	local weighted = fixture()
	local before = weighted.rolls.pool[1].itemType
	local random = Random.new(98123)
	local ironFirst, batteryFirst = 0, 0
	for _ = 1, 256 do
		local result = Rules.Roll(weighted, random)
		if result[2].itemType == "Iron_Chunk" then
			ironFirst += 1
		end
		if result[2].itemType == "Battery" then
			batteryFirst += 1
		end
	end
	expect(ironFirst > 120 and batteryFirst < 70, "draws ignored the 6:1 weight ratio")
	expect(#weighted.rolls.pool == 3 and weighted.rolls.pool[1].itemType == before, "roll mutated the definition")
	weighted.rolls.count = 0
	expect(#Rules.Roll(weighted, Random.new(1)) == 1, "zero draws lost guaranteed item")
	weighted.rolls.count = 3
	expect(#Rules.Roll(weighted, Random.new(1)) == 4, "full pool draw failed")
	for _, basis in
		{
			{ forward = Vector3.new(0, 0, -1), right = Vector3.new(1, 0, 0) },
			{ forward = Vector3.new(1, 0, 0), right = Vector3.new(0, 0, 1) },
		}
	do
		local origin = Vector3.new(10, 2, -7)
		local positions = Rules.ArcPositions(5, origin, basis.forward, basis.right, 3.5, 110, 1.5)
		expect(#positions == 5, "wrong arc count")
		for index, position in positions do
			local dx, dz = position.X - origin.X, position.Z - origin.Z
			local ahead = dx * basis.forward.X + dz * basis.forward.Z
			local across = dx * basis.right.X + dz * basis.right.Z
			expect(math.abs(math.sqrt(dx * dx + dz * dz) - 3.5) < 1e-5, "wrong arc radius")
			expect(ahead > 0 and position.Y == 3.5, "arc behind cache or wrong height")
			expect(
				math.abs(math.deg(math.atan2(across, ahead)) - (-55 + (index - 1) * 27.5)) < 1e-5,
				"uneven arc spacing"
			)
		end
		local single = Rules.ArcPositions(1, origin, basis.forward, basis.right, 3.5, 110, 1.5)[1]
		expect(
			single.X == origin.X + basis.forward.X * 3.5 and single.Z == origin.Z + basis.forward.Z * 3.5,
			"single item is not centered"
		)
		expect(#Rules.ArcPositions(0, origin, basis.forward, basis.right, 3.5, 110, 1.5) == 0, "empty arc failed")
	end
	return { casesTested = cases }
end

return table.freeze(Tests)
