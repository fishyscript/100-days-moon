--!strict
-- Explicit diagnostic runner. No Terrain writes or runtime publishers are invoked.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local modules = game:GetService("ServerScriptService").Server.Modules
local GameConfig = require(game.ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(game.ReplicatedStorage.Shared.Modules.SeedUtil)
local Builder = require(modules.MapManifestBuilder)
local Validator = require(modules.MapGenerationValidator)
local POIRegistry = require(modules.POIAssetRegistry)
local POIValidator = require(modules.POIContentValidator)
local Heightmap = require(modules.TerrainHeightmap)
local RockRegistry = require(modules.RockAssetRegistry)
local RockPublisher = require(modules.ImportedRockPublisher)
local Runner = {}

function Runner.Start(): Folder
	assert(RunService:IsStudio() and game.PlaceId == 114300851838412)
	assert(ServerStorage:FindFirstChild("TerrainChunk5SeedSweep") == nil, "Sweep already exists")
	local job = Instance.new("Folder")
	job.Name = "TerrainChunk5SeedSweep"
	job:SetAttribute("TerrainChunk5Review", true)
	job:SetAttribute("State", "Starting")
	job:SetAttribute("Completed", 0)
	job:SetAttribute("Failures", 0)
	job:SetAttribute("Paused", true)
	job.Parent = ServerStorage
	task.defer(function()
		local ok, errorText = xpcall(function()
			local context = Validator.ResolveWorld(workspace.GameMap)
			local registry = POIRegistry.Build()
			local rocks = RockRegistry.Build()
			assert(rocks.assetCount > 0 and rocks.invalidAssetCount == 0, "Rock registry is empty or invalid")
			for category, count in rocks.categoryCounts do
				assert(count > 0, `Rock category {category} is empty`)
			end
			job:SetAttribute("RockAssetCount", rocks.assetCount)
			Validator.ValidateConfig()
			POIValidator.ValidateRegistry(registry)
			local seeds: { number } = {}
			local seen: { [number]: boolean } = {}
			for _, raw in GameConfig.MAP_GENERATION.TESTS.REPRESENTATIVE_SEEDS do
				local seed = SeedUtil.NormalizeSeed(raw)
				if not seen[seed] then
					seen[seed] = true
					table.insert(seeds, seed)
				end
			end
			local candidate = 1
			while #seeds < 100 do
				local seed = SeedUtil.NormalizeSeed(candidate)
				if not seen[seed] then
					seen[seed] = true
					table.insert(seeds, seed)
				end
				candidate += 1
			end
			job:SetAttribute("Total", #seeds)
			local failures = 0
			for index, seed in seeds do
				while job:GetAttribute("Paused") == true do
					job:SetAttribute("State", "Paused")
					task.wait(0.25)
				end
				assert(job:GetAttribute("Cancel") ~= true, "Canceled")
				job:SetAttribute("State", "Running")
				job:SetAttribute("CurrentSeed", seed)
				local phase = "build"
				local started = os.clock()
				local lastYield = started
				local row: any = { seed = seed, partySize = 1 }
				local passed, failure = xpcall(function()
					local manifest = Builder.Build({
						worldSeed = seed,
						center = context.center,
						assetsByPOIId = registry.assetsByPOIId,
						raidDirections = context.raidDirections,
						partySize = 1,
						computationCheckpoint = function()
							assert(job:GetAttribute("Cancel") ~= true, "Canceled")
							if
								os.clock() - lastYield
								>= GameConfig.MAP_GENERATION.PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS
							then
								task.wait()
								lastYield = os.clock()
							end
						end,
					})
					row.buildSeconds = os.clock() - started
					row.digest = manifest.digest
					-- The Crashed Probe (exploration-content spec): where it landed, from the camp.
					for _, poi in manifest.pois do
						if poi.poiId == "CrashedProbe" then
							row.crashedProbeDistance = (Vector2.new(poi.x, poi.z) - context.center).Magnitude
						end
					end
					row.assetSetVersion = manifest.assetSetVersion
					row.generationVersion = manifest.generationVersion
					phase = "manifest"
					POIValidator.ValidateManifest(manifest)
					Validator.ValidateManifest(manifest)
					task.wait()
					phase = "sampler"
					local base = Heightmap.new(manifest, false, nil, false)
					local final = Heightmap.new(manifest, true)
					local report = Validator.ValidateSampler(manifest, registry, base, final, 16)
					row.resourceCount = report.resourceCount
					row.poiCount = report.poiCount
					row.invalidSlopeCount = report.invalidSlopeCount
					row.accessibilityFailureCount = report.accessibilityFailureCount
					row.raidRouteFailureCount = report.raidRouteFailureCount
					row.samplerMetrics = report.samplerValidationMetrics
					row.surfaceDecorOmissionCount = report.surfaceDecorOmissionCount
					task.wait()
					phase = "rockBudget"
					row.rockBudget = RockPublisher.PreflightBudget({
						worldSeed = seed,
						clusters = manifest.decorationClusters,
						registry = rocks,
					})
				end, debug.traceback)
				row.ok = passed
				row.seconds = os.clock() - started
				if not passed then
					failures += 1
					row.phase = phase
					row.error = tostring(failure)
				end
				local result = Instance.new("StringValue")
				result.Name = string.format("Seed_%03d", index)
				result.Value = HttpService:JSONEncode(row)
				result.Parent = job
				job:SetAttribute("Completed", index)
				job:SetAttribute("Failures", failures)
				task.wait()
			end
			job:SetAttribute("State", if failures == 0 then "Complete" else "CompleteWithFailures")
		end, debug.traceback)
		if not ok then
			job:SetAttribute("State", "Error")
			job:SetAttribute("Error", tostring(errorText))
		end
	end)
	return job
end

return Runner
