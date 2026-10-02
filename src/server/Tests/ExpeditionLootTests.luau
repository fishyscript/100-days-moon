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
				LootSpawns = {},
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
	for _, id in { "BuriedResearchHabitat", "BrokenRidgeRelay", "BrokenMassDriver", "CrimsonContainmentSite" } do
		registry.assetsByPOIId[id] = {
			{
				assetName = `{id}_V3`,
				socketNamesByFolder = {
					Entrances = { "Entrance_01", "Entrance_02" },
					EnemySpawns = { "Enemy_01", "Enemy_02", "Enemy_03", "Enemy_04" },
					LootSpawns = { "Loot_01", "Loot_02", "Loot_03" },
					ConsumableSpawns = {},
					AstronautSpawns = {},
					OreRegions = {},
				},
			},
		}
	end
	Validator.ValidateRegistry(registry)
	local loot = GameConfig.POIS.LOOT_PROFILES.ExpeditionBattery
	local original = loot.itemType
	loot.itemType = "NotARegisteredItem"
	local valid = pcall(Validator.ValidateRegistry, registry)
	loot.itemType = original
	assert(not valid, "Loot validator accepted an unknown world item")
	return { casesTested = 2 }
end

return Tests
