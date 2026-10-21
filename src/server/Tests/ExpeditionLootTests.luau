--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Validator = require(script.Parent.Parent.Modules.POIContentValidator)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local registry: any = { assetsByPOIId = {}, templatesByAssetName = {} }
	for _, id in GameConfig.POIS.ORDER do
		registry.assetsByPOIId[id] = {}
	end
	-- A metadata fixture for the existing drill site's preferred ore region.
	registry.assetsByPOIId.AbandonedDrillSite = {
		{
			assetName = "AbandonedDrillSite_Test",
			footprintSize = Vector2.new(256, 256),
			footprintRadius = 181,
			socketNamesByFolder = {
				Entrances = { "Entrance_01" },
				EnemySpawns = { "Enemy_01" },
				ConsumableSpawns = { "Consumable_01" },
				AstronautSpawns = { "Astronaut_01", "Astronaut_02" },
				LootSpawns = { "Loot_01" },
				OreRegions = { "OreRegion_01" },
			},
			socketLocalCFramesByFolder = {
				OreRegions = {
					OreRegion_01 = {
						PointToWorldSpace = function(_self: any, point: Vector3): Vector3
							return point
						end,
					},
				},
			},
		},
	}
	for _, id in GameConfig.POIS.ORDER do
		if id == "AbandonedDrillSite" then
			continue
		end
		registry.assetsByPOIId[id] = {
			{
				assetName = `{id}_V3`,
				socketNamesByFolder = {
					Entrances = { "Entrance_01", "Entrance_02" },
					EnemySpawns = { "Enemy_01", "Enemy_02", "Enemy_03", "Enemy_04" },
					LootSpawns = { "Loot_01", "Loot_02", "Loot_03" },
					ConsumableSpawns = { "Consumable_01" },
					AstronautSpawns = { "Astronaut_01", "Astronaut_02" },
					OreRegions = {},
				},
			},
		}
	end
	local cases = 0
	local expected: { [string]: string } = {
		CrashedCargoLander = "FieldCache",
		AbandonedDrillSite = "FieldCache",
		RoverConvoyWreck = "FieldCache",
		BuriedResearchHabitat = "ExpeditionCache",
		BrokenRidgeRelay = "ExpeditionCache",
		BrokenMassDriver = "ExpeditionCache",
		CrimsonImpactAnomaly = "CrimsonCache",
		CrimsonContainmentSite = "CrimsonCache",
	}
	local profiles: { [string]: any } = GameConfig.POIS.LOOT_PROFILES
	for id, cacheId in expected do
		local profile = GameConfig.POIS.CONTENT_PROFILES[id]
		assert(#profile.lootProfileIds == 1 and profile.lootProfileIds[1] == cacheId, `Wrong cache at {id}`)
		local loot = profiles[cacheId]
		assert(
			loot.spawnKind == "Cache" and loot.cacheId == cacheId and loot.itemType == nil,
			"Cache profile contract drifted"
		)
		assert(#loot.socketNames == 1 and loot.socketNames[1] == "Loot_01", "Cache must use Loot_01 only")
		cases += 3
	end
	assert(
		profiles.ExpeditionMeals == nil and profiles.ExpeditionProtein == nil and profiles.ExpeditionBattery == nil,
		"Loose expedition profiles remain"
	)
	Validator.ValidateRegistry(registry)
	cases += 2
	local original = profiles.ExpeditionCache
	local function testProfile(profile: any, shouldPass: boolean, label: string): ()
		profiles.ExpeditionCache = profile
		local valid = pcall(Validator.ValidateRegistry, registry)
		profiles.ExpeditionCache = original
		assert(valid == shouldPass, label)
		cases += 1
	end
	testProfile(
		{ spawnKind = "Cache", cacheId = "UnknownCache", socketNames = { "Loot_01" } },
		false,
		"Accepted unknown cacheId"
	)
	testProfile({ spawnKind = "Cache", socketNames = { "Loot_01" } }, false, "Accepted missing cacheId")
	testProfile(
		{ spawnKind = "Cache", cacheId = "ExpeditionCache", socketNames = { "Missing" } },
		false,
		"Accepted missing cache socket"
	)
	testProfile(
		{ spawnKind = "WorldItem", itemType = "Battery", socketNames = { "Loot_01" } },
		true,
		"Loose world items regressed"
	)
	testProfile(
		{ spawnKind = "Consumable", itemType = "ProteinTin", socketNames = { "Loot_01" } },
		true,
		"Loose consumables regressed"
	)
	testProfile(
		{ spawnKind = "WorldItem", itemType = "NotARegisteredItem", socketNames = { "Loot_01" } },
		false,
		"Accepted unknown world item"
	)
	local definitions = GameConfig.CACHES.DEFINITIONS
	local originalDefinition = definitions.ExpeditionCache
	local forged = table.clone(originalDefinition)
	forged.rolls = { count = 1, pool = { { spawnKind = "WorldItem", itemType = "NotRegistered", weight = 1 } } }
	definitions.ExpeditionCache = forged
	local valid = pcall(Validator.ValidateRegistry, registry)
	definitions.ExpeditionCache = originalDefinition
	assert(not valid, "Cache validator accepted an unregistered pool item")
	cases += 1
	return { casesTested = cases }
end

return Tests
