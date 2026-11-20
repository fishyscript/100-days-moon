--!strict
-- Use the ordinary server Script QA launcher during Play. Edit mode can run the pure checks.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Modules = script.Parent.Parent.Modules
local Runner = {}

function Runner.Start(): Folder
	assert(RunService:IsStudio() and RunService:IsServer(), "Run expedition checks in Studio Edit or server Play mode")
	if RunService:IsRunning() then
		local map = require(script.Parent.Parent.Systems.MapGenerationSystem)
		assert(
			map.GetManifest() ~= nil,
			"Enable ExpeditionPlayQA under ServerScriptService; Command Bar modules do not share the running server state"
		)
	end
	local previous = ServerStorage:FindFirstChild("ExpeditionIntegrationChecks")
	assert(previous == nil or previous:GetAttribute("State") ~= "Running", "Checks already running")
	if previous then
		previous:Destroy()
	end
	local job = Instance.new("Folder")
	job.Name = "ExpeditionIntegrationChecks"
	job:SetAttribute("State", "Running")
	job.Parent = ServerStorage
	task.defer(function()
		local ok, failure = xpcall(function()
			local Config = require(game.ReplicatedStorage.Shared.Config.GameConfig)
			local Validator = require(Modules.MapGenerationValidator)
			local POIValidator = require(Modules.POIContentValidator)
			local Registry = require(Modules.POIAssetRegistry).Build()
			local Builder = require(Modules.MapManifestBuilder)
			local Heightmap = require(Modules.TerrainHeightmap)
			local function save(name: string, value: any)
				local result = Instance.new("StringValue")
				result.Name = name
				result.Value = HttpService:JSONEncode(value)
				result.Parent = job
			end
			if RunService:IsRunning() then
				save("PlayChecks", require(script.Parent.ExpeditionPlayChecks).Run())
			end
			Validator.ValidateConfig()
			POIValidator.ValidateRegistry(Registry)
			job:SetAttribute("AssetsValidated", true)
			for _, name in
				{
					"ExpeditionIntegrationTests",
					"ExpeditionLootTests",
					"POIExpansionTests",
					"UpgradeCatalogTests",
					"OutcropRulesTests",
					"OutcropRewardTests",
					"OutcropFoodTests",
					"OutcropPlacementTests",
					"OutcropManifestTests",
					"POILODRulesTests",
				}
			do
				save(name, require(script.Parent:FindFirstChild(name) :: ModuleScript).Run())
				task.wait()
			end
			local context = Validator.ResolveWorld(workspace.GameMap)
			local firstDigest: string? = nil
			-- Repeat the first seed to verify deterministic generation in the native engine.
			for index, seed in { 104729, 151091449, 9302026, 104729 } do
				job:SetAttribute("Seed", seed)
				job:SetAttribute("Phase", "Manifest")
				local lastYield = os.clock()
				local manifest = Builder.Build({
					worldSeed = seed,
					center = context.center,
					raidDirections = context.raidDirections,
					assetsByPOIId = Registry.assetsByPOIId,
					partySize = 1,
					computationCheckpoint = function()
						assert(job.Parent ~= nil and job:GetAttribute("Cancel") ~= true, "Checks cancelled")
						if
							os.clock() - lastYield >= Config.MAP_GENERATION.PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS
						then
							task.wait()
							lastYield = os.clock()
						end
					end,
				})
				POIValidator.ValidateManifest(manifest)
				Validator.ValidateManifest(manifest)
				-- 16 hosted sites, the Crashed Probe and the two phase-2 sites, each behind its flag.
				local expectedSites = 16
					+ (if Config.CRASHED_PROBE.ENABLED then 1 else 0)
					+ (if Config.EXPLORATION_PHASE_2.SITES_ENABLED then 2 else 0)
				assert(#manifest.pois == expectedSites and #manifest.caves == 2, "Required expedition counts changed")
				if index == 1 then
					firstDigest = manifest.digest
				end
				if index == 4 then
					assert(manifest.digest == firstDigest, "Repeated seed changed digest")
				end
				task.wait()
				job:SetAttribute("Phase", "Sampler")
				local report = Validator.ValidateSampler(
					manifest,
					Registry,
					Heightmap.new(manifest, false, nil, false),
					Heightmap.new(manifest, true),
					16
				)
				save(`Seed_{index}`, {
					seed = seed,
					digest = manifest.digest,
					pois = #manifest.pois,
					caves = #manifest.caves,
					outcrops = #manifest.outcrops,
					report = report,
				})
				job:SetAttribute("SeedsCompleted", index)
				task.wait()
			end
			job:SetAttribute("State", "Passed")
		end, debug.traceback)
		if not ok then
			job:SetAttribute("State", "Failed")
			job:SetAttribute("Error", tostring(failure))
			warn(`[ExpeditionStudioChecks] {failure}`)
		end
	end)
	return job
end

return Runner
