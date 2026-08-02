--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local CentralCampGrounding = require(script.Parent.Parent.Modules.CentralCampGrounding)
local MapGenerationValidator = require(script.Parent.Parent.Modules.MapGenerationValidator)
local MapManifestBuilder = require(script.Parent.Parent.Modules.MapManifestBuilder)
local POIAssetRegistry = require(script.Parent.Parent.Modules.POIAssetRegistry)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)
local POIRuntimePublisher = require(script.Parent.Parent.Modules.POIRuntimePublisher)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)
local TerrainWriter = require(script.Parent.Parent.Modules.TerrainWriter)

type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest
type WriteStats = TerrainWriter.WriteStats
type CampTransaction = CentralCampGrounding.Transaction
type PublishTransaction = POIRuntimePublisher.PublishTransaction
type StagedOutput = POIRuntimePublisher.StagedOutput

local MapGenerationSystem = {
	Priority = 15,
}

local MAP = GameConfig.MAP_GENERATION
local ATTRIBUTES = MAP.ATTRIBUTES
local STATES = MAP.STATES
local MAX_RANDOM_SEED = 2_147_483_647

local initialized = false
local currentSeed: number? = nil
local currentManifest: WorldManifest? = nil
local currentSampler: Sampler? = nil
local currentStats: WriteStats? = nil

local function capturePreservedChildren(gameMap: Instance): { [Instance]: string }
	local preserved: { [Instance]: string } = {}
	for _, child in gameMap:GetChildren() do
		if child.Name ~= MAP.RUNTIME_FOLDER_NAME then
			preserved[child] = child:GetFullName()
		end
	end
	return preserved
end

local function validatePreservedChildren(gameMap: Instance, preserved: { [Instance]: string }, stage: string)
	for child, originalPath in preserved do
		if child.Parent ~= gameMap then
			error(`[MapGenerationSystem] Generator changed protected instance {originalPath} during {stage}`, 3)
		end
	end
end

local function setGenerationAttributes(gameMap: Instance, state: string, seed: number?)
	gameMap:SetAttribute(ATTRIBUTES.STATE, state)
	gameMap:SetAttribute(ATTRIBUTES.SEED, seed)
	gameMap:SetAttribute(ATTRIBUTES.GENERATION_VERSION, MAP.GENERATION_VERSION)
	gameMap:SetAttribute(ATTRIBUTES.ASSET_SET_VERSION, MAP.ASSET_SET_VERSION)
	gameMap:SetAttribute(ATTRIBUTES.DIGEST, nil)
	gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, nil)
end

local function chooseWorldSeed(gameMap: Instance): number
	local override = gameMap:GetAttribute(MAP.SEED_OVERRIDE_ATTRIBUTE)
	if RunService:IsStudio() and override ~= nil then
		if
			type(override) ~= "number"
			or override ~= override
			or math.abs(override) == math.huge
			or override % 1 ~= 0
		then
			error(
				`[MapGenerationSystem] Workspace.GameMap.{MAP.SEED_OVERRIDE_ATTRIBUTE} must be a finite integer in Studio`,
				3
			)
		end
		return SeedUtil.NormalizeSeed(override)
	end
	return Random.new():NextInteger(1, MAX_RANDOM_SEED)
end

function MapGenerationSystem.GetWorldSeed(): number?
	return currentSeed
end

function MapGenerationSystem.GetManifest(): WorldManifest?
	return currentManifest
end

function MapGenerationSystem.GetManifestDigest(): string?
	local manifest = currentManifest
	return if manifest then manifest.digest else nil
end

function MapGenerationSystem.GetSurfaceHeight(x: number, z: number): number?
	local sampler = currentSampler
	return if sampler then sampler:GetSurfaceHeight(x, z) else nil
end

function MapGenerationSystem.GetWriteStats(): WriteStats?
	return currentStats
end

function MapGenerationSystem.Init()
	if initialized then
		error("[MapGenerationSystem] Init may only be called once", 2)
	end
	initialized = true

	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[MapGenerationSystem] Missing Workspace.GameMap", 2)
	end
	local startedAt = os.clock()
	local seed: number? = nil
	local context: MapGenerationValidator.WorldContext? = nil
	local staged: StagedOutput? = nil
	local transaction: PublishTransaction? = nil
	local campTransaction: CampTransaction? = nil
	local terrainMutationStarted = false
	local preservedChildren: { [Instance]: string } = {}
	setGenerationAttributes(gameMap, STATES.LOADING, nil)

	local ok, failure = xpcall(function()
		MapGenerationValidator.ValidateConfig()
		context = MapGenerationValidator.ResolveWorld(gameMap)
		preservedChildren = capturePreservedChildren(gameMap)
		seed = chooseWorldSeed(gameMap)
		currentSeed = seed
		setGenerationAttributes(gameMap, STATES.LOADING, seed)

		local registry = POIAssetRegistry.Build()
		POIContentValidator.ValidateRegistry(registry)
		local resolvedContext = context :: MapGenerationValidator.WorldContext
		local manifest = MapManifestBuilder.Build({
			worldSeed = seed :: number,
			center = resolvedContext.center,
			assetsByPOIId = registry.assetsByPOIId,
			raidDirections = resolvedContext.raidDirections,
		})
		POIContentValidator.ValidateManifest(manifest)
		local baseSampler = TerrainHeightmap.new(manifest, false)
		local sampler = TerrainHeightmap.new(manifest, true)
		MapGenerationValidator.ValidateSampler(manifest, registry, baseSampler, sampler)
		local campSurfaceY = sampler:GetSurfaceHeight(resolvedContext.center.X, resolvedContext.center.Y)
		if campSurfaceY == nil then
			error("[MapGenerationSystem] Central camp has no generated Terrain surface", 2)
		end
		local activeCampTransaction = CentralCampGrounding.Prepare(gameMap, resolvedContext.center, campSurfaceY)
		campTransaction = activeCampTransaction
		staged = POIRuntimePublisher.Prepare(manifest, registry, sampler)
		validatePreservedChildren(gameMap, preservedChildren, "preflight")
		activeCampTransaction:Apply()
		validatePreservedChildren(gameMap, preservedChildren, "central camp grounding")
		terrainMutationStarted = true
		local stats = TerrainWriter.Write(manifest, sampler)
		validatePreservedChildren(gameMap, preservedChildren, "Terrain writing")
		local activeTransaction = POIRuntimePublisher.Commit(gameMap, staged :: StagedOutput)
		transaction = activeTransaction
		staged = nil
		activeTransaction:AlignRaidMarkers(resolvedContext.raidMarkers)
		validatePreservedChildren(gameMap, preservedChildren, "runtime publication")

		local elapsed = os.clock() - startedAt
		gameMap:SetAttribute(ATTRIBUTES.SEED, manifest.worldSeed)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_VERSION, manifest.generationVersion)
		gameMap:SetAttribute(ATTRIBUTES.ASSET_SET_VERSION, manifest.assetSetVersion)
		gameMap:SetAttribute(ATTRIBUTES.DIGEST, manifest.digest)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, elapsed)
		gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, stats.slowestChunkSeconds)
		validatePreservedChildren(gameMap, preservedChildren, "publication finalization")

		currentManifest = manifest
		currentSampler = sampler
		currentStats = stats
		if RunService:IsStudio() and elapsed > MAP.TERRAIN.TARGET_MAX_TOTAL_STUDIO_SECONDS then
			warn(
				`[MapGenerationSystem] Studio generation took {string.format("%.2f", elapsed)}s; target is {MAP.TERRAIN.TARGET_MAX_TOTAL_STUDIO_SECONDS}s`
			)
		end
		if stats.slowestChunkSeconds > MAP.TERRAIN.TARGET_MAX_CHUNK_SECONDS then
			warn(
				`[MapGenerationSystem] Slowest Terrain chunk took {string.format("%.3f", stats.slowestChunkSeconds)}s; target is {MAP.TERRAIN.TARGET_MAX_CHUNK_SECONDS}s`
			)
		end
		print(
			`[MapGenerationSystem] Ready seed={manifest.worldSeed} digest={manifest.digest} chunks={stats.chunkCount} seconds={string.format(
				"%.2f",
				elapsed
			)}`
		)
		gameMap:SetAttribute(ATTRIBUTES.STATE, STATES.READY)
		activeTransaction:Finalize()
		activeCampTransaction:Finalize()
	end, debug.traceback)

	if not ok then
		gameMap:SetAttribute(ATTRIBUTES.STATE, STATES.FAILED)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, os.clock() - startedAt)
		local cleanupFailures: { string } = {}
		local function tryCleanup(label: string, callback: () -> ())
			local cleanupFailure: string? = nil
			local cleanupOK = xpcall(callback, function(message)
				cleanupFailure = debug.traceback(tostring(message), 2)
			end)
			if not cleanupOK then
				table.insert(cleanupFailures, `{label}: {cleanupFailure or "unknown cleanup error"}`)
			end
		end
		if transaction ~= nil then
			tryCleanup("transaction rollback", function()
				(transaction :: PublishTransaction):Rollback()
			end)
		end
		if staged ~= nil then
			tryCleanup("staging cleanup", function()
				(staged :: StagedOutput).root:Destroy()
			end)
		end
		tryCleanup("runtime cleanup", function()
			POIRuntimePublisher.CleanupOwnedRuntime(gameMap)
		end)
		if campTransaction ~= nil then
			local transactionToRollback = campTransaction :: CampTransaction
			tryCleanup("central camp rollback", function()
				transactionToRollback:Rollback()
			end)
		end
		if terrainMutationStarted and context ~= nil then
			tryCleanup("Terrain rollback", function()
				TerrainWriter.ClearOwnedRegion((context :: MapGenerationValidator.WorldContext).center)
			end)
		end
		currentManifest = nil
		currentSampler = nil
		currentStats = nil
		local seedLabel = if seed ~= nil then tostring(seed) else "unresolved"
		local cleanupSuffix = if #cleanupFailures > 0
			then `\nCleanup failures:\n - {table.concat(cleanupFailures, "\n - ")}`
			else ""
		error(`[MapGenerationSystem] World generation failed for seed {seedLabel}:\n{failure}{cleanupSuffix}`, 2)
	end
end

return MapGenerationSystem
