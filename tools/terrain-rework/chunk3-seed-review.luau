--!strict

-- Explicit, read-only Game Studio review helper. Wrap this file as a closure in
-- the Server Command Bar; it is not mapped by Rojo or loaded by bootstrap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local modules = ServerScriptService.Server.Modules
local MapManifestBuilder = require(modules.MapManifestBuilder)
local MapGenerationValidator = require(modules.MapGenerationValidator)
local POIAssetRegistry = require(modules.POIAssetRegistry)
local POIContentValidator = require(modules.POIContentValidator)
local TerrainHeightmap = require(modules.TerrainHeightmap)

local Review = {}
local DEFAULT_SEEDS = {
	104729,
	151091449,
	528065038,
	8675309,
	31415926,
	16180339,
	2147483629,
	2,
	10,
	12,
	18,
	23,
	25,
	35,
	51,
	59,
	66,
	71,
}
local VALIDATION_STEP_STUDS = 16
local HISTOGRAM_STEP_STUDS = 24
local PLACE_ID = 114300851838412

local function percentile(sorted: { number }, fraction: number): number?
	if #sorted == 0 then
		return nil
	end
	return sorted[math.clamp(math.ceil(#sorted * fraction), 1, #sorted)]
end

local function heightBands(manifest: any, sampler: any): { [number]: any }
	local center: Vector2 = manifest.center
	local maxRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
	local values: { [number]: { number } } = {}
	local lowerCap = GameConfig.MAP_GENERATION.TERRAIN.MIN_SURFACE_Y
	local upperCap = GameConfig.MAP_GENERATION.TERRAIN.MAX_SURFACE_Y
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		values[level] = {}
	end
	local visited = 0
	for x = -maxRadius, maxRadius, HISTOGRAM_STEP_STUDS do
		for z = -maxRadius, maxRadius, HISTOGRAM_STEP_STUDS do
			local radius = math.sqrt(x * x + z * z)
			if radius <= maxRadius then
				for level = 1, #GameConfig.GENERATOR.LEVELS do
					local band = WorldGeometry.GetRevealBand(level)
					if radius >= band.innerRadius and radius <= band.outerRadius then
						local height = sampler:GetSurfaceHeight(center.X + x, center.Y + z)
						if height ~= nil then
							table.insert(values[level], height)
						end
						break
					end
				end
			end
			visited += 1
			if visited % 256 == 0 then
				task.wait()
			end
		end
	end
	local bands: { [number]: any } = {}
	for level, heights in values do
		table.sort(heights)
		local lowerCapHits = 0
		local upperCapHits = 0
		for _, height in heights do
			if height <= lowerCap then
				lowerCapHits += 1
			elseif height >= upperCap then
				upperCapHits += 1
			end
		end
		local capHits = lowerCapHits + upperCapHits
		bands[level] = {
			count = #heights,
			minimum = heights[1],
			p05 = percentile(heights, 0.05),
			p95 = percentile(heights, 0.95),
			maximum = heights[#heights],
			lowerCapHits = lowerCapHits,
			upperCapHits = upperCapHits,
			capHits = capHits,
			capHitFraction = if #heights > 0 then capHits / #heights else 0,
		}
	end
	return bands
end

local function majorFormations(manifest: any, sampler: any, sampleHeights: boolean): { any }
	local result = {}
	for _, formation in manifest.formations do
		if formation.scaleClass == "Major" then
			local halfLength = math.max(formation.length * 0.5, formation.radius)
			local halfWidth = math.max(formation.width * 0.5, formation.radius)
			local minimum = math.huge
			local maximum = -math.huge
			local samples = 0
			local cosine = math.cos(formation.yawRadians)
			local sine = math.sin(formation.yawRadians)
			if sampleHeights then
				for x = -halfLength, halfLength, HISTOGRAM_STEP_STUDS do
					for z = -halfWidth, halfWidth, HISTOGRAM_STEP_STUDS do
						local height = sampler:GetSurfaceHeight(
							formation.x + x * cosine - z * sine,
							formation.z + x * sine + z * cosine
						)
						if height ~= nil then
							minimum = math.min(minimum, height)
							maximum = math.max(maximum, height)
							samples += 1
						end
					end
				end
			end
			table.insert(result, {
				id = formation.id,
				archetype = formation.archetype,
				revealLevel = formation.revealLevel,
				x = formation.x,
				z = formation.z,
				yawRadians = formation.yawRadians,
				radius = formation.radius,
				length = formation.length,
				width = formation.width,
				depth = formation.depth,
				authoredHeight = formation.height,
				routeYawFallback = formation.navigationTags ~= nil
					and formation.navigationTags.RouteYawFallback == true,
				renderedMinimum = if samples > 0 then minimum else nil,
				renderedMaximum = if samples > 0 then maximum else nil,
				renderedRange = if samples > 0 then maximum - minimum else nil,
				samples = samples,
			})
			task.wait()
		end
	end
	return result
end

local function seed23Witness(manifest: any): any
	for _, formation in manifest.formations do
		if formation.id == "L1_LowRidge_04" then
			local omission = formation.surfaceDecorOmission
			local surfaceClusterCount = 0
			for _, cluster in manifest.decorationClusters do
				if cluster.formationId == formation.id and cluster.caveId == nil then
					surfaceClusterCount += 1
				end
			end
			return {
				id = formation.id,
				scaleClass = formation.scaleClass,
				x = formation.x,
				z = formation.z,
				yawRadians = formation.yawRadians,
				radius = formation.radius,
				length = formation.length,
				width = formation.width,
				decorationSocketCount = #formation.decorationSockets,
				surfaceClusterCount = surfaceClusterCount,
				omission = if omission ~= nil
					then {
						reason = omission.reason,
						witnessFamily = omission.witnessFamily,
						witnessBlockerSourceSocketId = omission.witnessBlockerSourceSocketId,
						witnessPlacementCount = if omission.witnessPlacements ~= nil
							then #omission.witnessPlacements
							else 0,
					}
					else nil,
			}
		end
	end
	return nil
end

function Review.Run(seeds: { number }?, partySize: number?): { [string]: any }
	assert(RunService:IsStudio() and game.PlaceId == PLACE_ID, "[Chunk3SeedReview] Use the Game Studio place")
	local selected: { number } = seeds or DEFAULT_SEEDS
	local party = partySize or 1
	assert(
		#selected > 0
			and party % 1 == 0
			and party >= 1
			and party <= GameConfig.MAP_GENERATION.RESOURCES.ALLOCATION.MAX_PARTY_SIZE
	)
	local gameMap = Workspace:FindFirstChild("GameMap")
	assert(gameMap ~= nil, "[Chunk3SeedReview] Missing Workspace.GameMap")
	local report: { [string]: any } = {
		status = "running",
		placeId = game.PlaceId,
		partySize = party,
		generationVersion = GameConfig.MAP_GENERATION.GENERATION_VERSION,
		assetSetVersion = GameConfig.MAP_GENERATION.ASSET_SET_VERSION,
		validationStepStuds = VALIDATION_STEP_STUDS,
		histogramStepStuds = HISTOGRAM_STEP_STUDS,
		requestedSeeds = table.clone(selected),
		results = {},
		failures = {},
	}
	local setupOk, setupError = xpcall(function()
		MapGenerationValidator.ValidateConfig()
		report.context = MapGenerationValidator.ResolveWorld(gameMap)
		report.registry = POIAssetRegistry.Build()
		POIContentValidator.ValidateRegistry(report.registry)
	end, debug.traceback)
	if not setupOk then
		report.status = "setup_failed"
		report.setupError = tostring(setupError)
		warn(`[Chunk3SeedReview] setup failed: {report.setupError}`)
		report.context = nil
		report.registry = nil
		return report
	end
	local context = report.context
	local registry = report.registry
	report.context = nil
	report.registry = nil
	for _, seed in selected do
		local item: { [string]: any } = { seed = seed, partySize = party }
		local phase = "build"
		local startedAt = os.clock()
		local ok, failure = xpcall(function()
			local manifest = MapManifestBuilder.Build({
				worldSeed = seed,
				center = context.center,
				assetsByPOIId = registry.assetsByPOIId,
				raidDirections = context.raidDirections,
				partySize = party,
			})
			item.buildSeconds = os.clock() - startedAt
			item.digest = manifest.digest
			item.generationVersion = manifest.generationVersion
			item.assetSetVersion = manifest.assetSetVersion
			item.formations = #manifest.formations
			item.pois = #manifest.pois
			item.resources = #manifest.resources
			item.majorFormations = majorFormations(manifest, nil, false)
			if seed == 23 then
				item.seed23Witness = seed23Witness(manifest)
			end
			task.wait()
			phase = "manifest_validation"
			POIContentValidator.ValidateManifest(manifest)
			MapGenerationValidator.ValidateManifest(manifest)
			task.wait()
			phase = "sampler_validation"
			local baseSampler = TerrainHeightmap.new(manifest, false, nil, false)
			local finalSampler = TerrainHeightmap.new(manifest, true)
			local validation = MapGenerationValidator.ValidateSampler(
				manifest,
				registry,
				baseSampler,
				finalSampler,
				VALIDATION_STEP_STUDS
			)
			item.validationCoverage = validation.validationCoverage
			item.invalidSlopeCount = validation.invalidSlopeCount
			item.raidRouteFailureCount = validation.raidRouteFailureCount
			item.samplerMetrics = validation.samplerValidationMetrics
			task.wait()
			phase = "height_histogram"
			item.heightBandsByRevealLevel = heightBands(manifest, finalSampler)
			if seed == 104729 then
				item.majorFormations = majorFormations(manifest, finalSampler, true)
			end
			item.status = "passed"
		end, debug.traceback)
		item.elapsedSeconds = os.clock() - startedAt
		if not ok then
			item.status = "failed"
			item.failedPhase = phase
			item.error = tostring(failure)
			table.insert(report.failures, { seed = seed, phase = phase, message = item.error })
			warn(`[Chunk3SeedReview] seed={seed} party={party} phase={phase} error={item.error}`)
		end
		table.insert(report.results, item)
		print(
			`[Chunk3SeedReview] seed={seed} party={party} status={item.status} phase={phase} elapsed={string.format(
				"%.2f",
				item.elapsedSeconds
			)}s`
		)
		task.wait()
	end
	report.status = if #report.failures == 0 then "passed" else "failed"
	report.seedCount = #report.results
	report.failureCount = #report.failures
	return report
end

return Review
