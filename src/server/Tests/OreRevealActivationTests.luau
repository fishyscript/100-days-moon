--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OreSpawner = require(script.Parent.Parent.Systems.OreSpawner)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local config = GameConfig.ORE_REVEAL
	local tag = config.TAG
	local readyAttribute = config.TEMPLATE_ATTRIBUTE
	local cases = 0
	local models: { Model } = {}

	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, "[OreRevealActivationTests] " .. message)
	end

	local function node(name: string, ready: any): Model
		local model = Instance.new("Model")
		model.Name = name
		model:SetAttribute("NodeId", "test-node")
		model:SetAttribute("OreType", "Coal")
		model:SetAttribute("Stage", "Large")
		if ready ~= nil then
			model:SetAttribute(readyAttribute, ready)
		end
		table.insert(models, model)
		return model
	end

	local success, failure = pcall(function()
		local markedLarge = node("OreNode", true)
		OreSpawner.ApplyRevealTag(markedLarge)
		expect(CollectionService:HasTag(markedLarge, tag), "ready node receives the presentation tag")

		local markedMedium = node("OreNode", true)
		markedMedium:SetAttribute("Stage", "Medium")
		OreSpawner.ApplyRevealTag(markedMedium)
		markedLarge:Destroy()
		expect(CollectionService:HasTag(markedMedium, tag), "ready successor remains visible after stage replacement")

		local legacy = node("LegacyOreNode", nil)
		OreSpawner.ApplyRevealTag(legacy)
		expect(not CollectionService:HasTag(legacy, tag), "legacy node remains untagged")

		local carbon = node("CarbonMeteorite", true)
		carbon:SetAttribute("OreType", "CarbonMeteorite")
		OreSpawner.ApplyRevealTag(carbon)
		expect(not CollectionService:HasTag(carbon, tag), "carbon meteorite is excluded even if marked")

		local pickup = node("OrePickup", true)
		pickup:SetAttribute("NodeId", nil)
		OreSpawner.ApplyRevealTag(pickup)
		expect(not CollectionService:HasTag(pickup, tag), "pickup is excluded even if marked")

		local mistyped = node("IncorrectAttributeType", "true")
		OreSpawner.ApplyRevealTag(mistyped)
		expect(not CollectionService:HasTag(mistyped, tag), "string readiness cannot opt in")
	end)

	for _, model in models do
		model:Destroy()
	end
	if not success then
		error(failure, 2)
	end

	print("[OreRevealActivationTests] Passed", cases)
	return { casesTested = cases }
end

return table.freeze(Tests)
