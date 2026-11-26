--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FlatGroundRules = require(ReplicatedStorage.Shared.Modules.FlatGroundRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local CentralCampGrounding = require(script.Parent.Parent.Modules.CentralCampGrounding)
local DecorAssetRegistry = require(script.Parent.Parent.Modules.DecorAssetRegistry)
local FlatGroundWriter = require(script.Parent.Parent.Modules.FlatGroundWriter)
local ImportedRockPublisher = require(script.Parent.Parent.Modules.ImportedRockPublisher)
local MapGenerationValidator = require(script.Parent.Parent.Modules.MapGenerationValidator)
local MapManifestBuilder = require(script.Parent.Parent.Modules.MapManifestBuilder)
local POIAssetRegistry = require(script.Parent.Parent.Modules.POIAssetRegistry)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)
local POIRuntimePublisher = require(script.Parent.Parent.Modules.POIRuntimePublisher)
local RockAssetRegistry = require(script.Parent.Parent.Modules.RockAssetRegistry)
local SubsurfaceCarver = require(script.Parent.Parent.Modules.SubsurfaceCarver)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)
local TerrainWriter = require(script.Parent.Parent.Modules.TerrainWriter)
local WorldDecorationPublisher = require(script.Parent.Parent.Modules.WorldDecorationPublisher)
local WorldDiagnosticsPublisher = require(script.Parent.Parent.Modules.WorldDiagnosticsPublisher)
local RunSessionSystem = require(script.Parent.RunSessionSystem)

type AssetLibrary = {
	industrialDecor: DecorAssetRegistry.Registry,
	rocks: RockAssetRegistry.Registry,
}
type CarveRequest = SubsurfaceCarver.CarveRequest
type Sampler = TerrainHeightmap.Sampler
type WorldManifest = Types.WorldManifest
type WriteStats = TerrainWriter.WriteStats
type ChunkPlan = TerrainWriter.ChunkPlan
type CampTransaction = CentralCampGrounding.Transaction
type PublishTransaction = POIRuntimePublisher.PublishTransaction
type StagedOutput = POIRuntimePublisher.StagedOutput
type ManifestValidationReport = MapGenerationValidator.ManifestValidationReport
type RejectedRockPlacement = ImportedRockPublisher.RejectedRockPlacement

export type LevelReadiness = {
	ready: boolean,
	seconds: number?,
}

export type GenerationAttempt = {
	seed: number,
	stage: string,
	seconds: number,
	succeeded: boolean,
	failure: string?,
}

export type GenerationReport = {
	worldSeed: number?,
	requestedSeed: number?,
	attempts: { GenerationAttempt }?,
	generationVersion: number,
	assetSetVersion: number,
	digest: string?,
	partySize: number?,
	state: string?,
	totalSeconds: number?,
	playableSeconds: number?,
	readySeconds: number?,
	slowestChunkSeconds: number?,
	stageTimings: { [string]: number },
	levelReadiness: { [number]: LevelReadiness },
	manifestValidationReport: ManifestValidationReport?,
}

type LevelContentPublisher = (number) -> ()

type RegisteredLevelContentPublisher = {
	name: string,
	callback: LevelContentPublisher,
}

local MapGenerationSystem = {
	Priority = 15,
}

local MAP = GameConfig.MAP_GENERATION
local ATTRIBUTES = MAP.ATTRIBUTES
local STATES = MAP.STATES
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local MAX_RANDOM_SEED = 2_147_483_647
local RUNTIME_REPORT_BRIDGE_NAME = "MapGenerationRuntimeReport"
local RUNTIME_REPORT_BRIDGE_OWNER_ATTRIBUTE = "MapGenerationSystemOwned"
local RUNTIME_REPORT_BRIDGE_SCHEMA_ATTRIBUTE = "RuntimeReportSchemaVersion"
local RUNTIME_REPORT_BRIDGE_SCHEMA_VERSION = 2
local RUNTIME_REPORT_MAX_PAYLOAD_BYTES = 262_144

local initialized = false
local started = false
local currentSeed: number? = nil
local currentManifest: WorldManifest? = nil
local currentSampler: Sampler? = nil
local currentStats: WriteStats? = nil
local currentPlan: ChunkPlan? = nil
local currentGameMap: Instance? = nil
local currentAssetLibrary: AssetLibrary? = nil
local currentManifestValidationReport: ManifestValidationReport? = nil
local generationStartedAt = 0
local stageTimings: { [string]: number } = {}
local readinessByLevel: { [number]: LevelReadiness } = {}
local rejectedRockPlacementsByLevel: { [number]: { RejectedRockPlacement } } = {}
local writeStages: { WriteStats } = {}
local levelReady = Instance.new("BindableEvent")
local levelContentPublishers: { RegisteredLevelContentPublisher } = {}
local resolvingRuntimeReportBridge = false
local generationStage = "Initializing"
local generationAttempts: { GenerationAttempt } = {}
-- The ground mode read once per generation attempt (TerrainHeightmap.BeginGroundModeSession).
local currentFlatGround = false

local function addStageTiming(name: string, seconds: number)
	stageTimings[name] = (stageTimings[name] or 0) + seconds
end

local function runTimed(name: string, callback: () -> any): any
	generationStage = name
	local startedAt = os.clock()
	local ok, result = xpcall(callback, debug.traceback)
	addStageTiming(name, os.clock() - startedAt)
	if not ok then
		error(result, 0)
	end
	return result
end

local function deepFreezeClone(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local clone: any = {}
	for key, child in value do
		clone[key] = deepFreezeClone(child)
	end
	return table.freeze(clone)
end

local function cloneManifestValidationReport(report: ManifestValidationReport): ManifestValidationReport
	return deepFreezeClone(report) :: ManifestValidationReport
end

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

local function setState(gameMap: Instance, state: string)
	gameMap:SetAttribute(ATTRIBUTES.STATE, state)
end

local function setGenerationAttributes(gameMap: Instance, seed: number?)
	setState(gameMap, STATES.INITIALIZING)
	gameMap:SetAttribute(ATTRIBUTES.SEED, seed)
	gameMap:SetAttribute(ATTRIBUTES.GENERATION_VERSION, MAP.GENERATION_VERSION)
	gameMap:SetAttribute(ATTRIBUTES.ASSET_SET_VERSION, MAP.ASSET_SET_VERSION)
	gameMap:SetAttribute(ATTRIBUTES.DIGEST, nil)
	gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.MANIFEST_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.PLAYABLE_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.READY_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, nil)
	gameMap:SetAttribute(ATTRIBUTES.REVEAL_HINT, nil)
	gameMap:SetAttribute(ATTRIBUTES.REVEAL_HINT_REVISION, 0)
	if gameMap:GetAttribute(ATTRIBUTES.DIAGNOSTICS_ENABLED) == nil then
		gameMap:SetAttribute(ATTRIBUTES.DIAGNOSTICS_ENABLED, MAP.DIAGNOSTICS.DEFAULT_ENABLED_IN_STUDIO)
	end
	if gameMap:GetAttribute(ATTRIBUTES.DIAGNOSTIC_MODE) == nil then
		gameMap:SetAttribute(ATTRIBUTES.DIAGNOSTIC_MODE, MAP.DIAGNOSTICS.DEFAULT_MODE)
	end
	for level = 1, MAX_LEVEL do
		gameMap:SetAttribute(`{ATTRIBUTES.LEVEL_READY_PREFIX}{level}`, false)
		gameMap:SetAttribute(`{ATTRIBUTES.LEVEL_READY_SECONDS_PREFIX}{level}`, nil)
	end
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

local function resolvePartySize(): number
	local expectedParticipants, routeReady = RunSessionSystem.WaitForExpectedParticipantUserIds()
	if not routeReady then
		error("[MapGenerationSystem] Timed out before the authoritative run party was available", 3)
	end
	if not RunService:IsStudio() and #expectedParticipants == 0 then
		error("[MapGenerationSystem] Authoritative run party is empty", 3)
	end
	return math.clamp(math.max(#expectedParticipants, 1), 1, MAP.RESOURCES.ALLOCATION.MAX_PARTY_SIZE)
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[MapGenerationSystem] Expected Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function formatRockPublicationSummary(gameMap: Instance): string
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local decor = if generated then generated:FindFirstChild(MAP.DECOR_RUNTIME_FOLDER_NAME) else nil
	local rocks = if decor then decor:FindFirstChild("ImportedRocks") else nil
	if rocks == nil then
		return "unavailable"
	end
	local function readNumber(name: string): number
		local value = rocks:GetAttribute(name)
		return if type(value) == "number" then value else 0
	end
	local categoryEntries: { string } = {}
	for _, categoryId in (MAP.DECOR.ROCK_ASSETS :: any).CATEGORY_ORDER do
		table.insert(categoryEntries, `{categoryId}={readNumber(`PlacedCategory_{categoryId}`)}`)
	end
	return `sources={readNumber("SourceAssetCount")} invalidSources={readNumber("InvalidSourceAssetCount")} placed={readNumber(
		"PlacedCount"
	)} parts={readNumber("PartCount")} overlapRejected={readNumber("OverlapRejectedCount")} surfaceRejected={readNumber(
		"SurfaceRejectedCount"
	)} visualEnvelopeRejected={readNumber("VisualEnvelopeRejectedCount")} missingCategory={readNumber(
		"SkippedMissingCategoryCount"
	)} categories=[{table.concat(categoryEntries, ",")}]`
end

local function getBaseplateTopY(): number
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil and baseplate:IsA("BasePart") then
		return baseplate.Position.Y + baseplate.Size.Y * 0.5
	end
	return MAP.TERRAIN.BOTTOM_Y - MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS
end

local function diagnosticCategories(mode: string): { [string]: boolean }
	if mode == "Formations" then
		return { FormationBounds = true, FormationIds = true, RevealLevels = true, POISockets = true }
	elseif mode == "Sectors" then
		return { Sectors = true, RevealLevels = true, FormationIds = true }
	elseif mode == "RaidRoutes" then
		return { RaidRouteCores = true, SlopeViolations = true, PlayableBoundary = true }
	elseif mode == "Resources" then
		return { ResourceSockets = true, GuaranteedDeposits = true, BonusDeposits = true }
	elseif mode == "Decor" then
		return { DecorationClusters = true, FormationBounds = true }
	elseif mode == "ShieldBoundaries" then
		return { ShieldBoundaryBands = true, ShieldBoundaryPasses = true, RaidRouteCores = true }
	elseif mode == "POIExclusionZones" then
		return { POIExclusionZones = true, POISockets = true }
	elseif mode == "RockPlacementBounds" then
		return { RockPlacementBounds = true }
	elseif mode == "RejectedRockPlacements" then
		return { RejectedRockPlacements = true }
	elseif mode == "TerrainRegionTypes" then
		return { TerrainRegionTypes = true }
	elseif mode == "Caves" then
		return { CaveCarveVolumes = true, POISockets = true, RaidRouteCores = true }
	elseif mode == "Readiness" then
		return { LevelReadiness = true, PlayableBoundary = true, RevealLevels = true }
	end
	return {}
end

local function currentRejectedRockPlacements(): { RejectedRockPlacement }
	local result: { RejectedRockPlacement } = {}
	for level = 1, MAX_LEVEL do
		for _, rejection in rejectedRockPlacementsByLevel[level] or {} do
			table.insert(result, rejection)
		end
	end
	return result
end

local function refreshDiagnostics(force: boolean?)
	local gameMap = currentGameMap
	local manifest = currentManifest
	local sampler = currentSampler
	if gameMap == nil or manifest == nil or sampler == nil then
		return
	end
	local requested = gameMap:GetAttribute(ATTRIBUTES.DIAGNOSTICS_ENABLED) == true
	local mode = gameMap:GetAttribute(ATTRIBUTES.DIAGNOSTIC_MODE)
	local modeName = if type(mode) == "string" then mode else MAP.DIAGNOSTICS.DEFAULT_MODE
	local enabled = RunService:IsStudio() and requested and modeName ~= "Off"
	local generated = gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME)
	local decor = if generated ~= nil then generated:FindFirstChild(MAP.DECOR_RUNTIME_FOLDER_NAME) else nil
	local rockRoot = if decor ~= nil then decor:FindFirstChild("ImportedRocks") else nil
	if force then
		WorldDiagnosticsPublisher.Cleanup(gameMap)
	end
	local report = WorldDiagnosticsPublisher.Publish({
		parent = gameMap,
		enabled = enabled,
		developerAuthorized = false,
		categories = diagnosticCategories(modeName),
		manifest = manifest,
		sampler = sampler,
		playableRadiusStuds = MAP.PROGRESSIVE.PLAYABLE_RADIUS_STUDS,
		slopeViolationDegrees = MAP.TERRAIN.MAX_GENERAL_SLOPE_DEGREES,
		levelReadiness = readinessByLevel,
		rockRoot = rockRoot,
		rejectedRockPlacements = currentRejectedRockPlacements(),
	})
	stageTimings.Diagnostics = (stageTimings.Diagnostics or 0) + report.seconds
end

local function markLevelReady(gameMap: Instance, revealLevel: number)
	if readinessByLevel[revealLevel] ~= nil and readinessByLevel[revealLevel].ready then
		return
	end
	local seconds = os.clock() - generationStartedAt
	readinessByLevel[revealLevel] = {
		ready = true,
		seconds = seconds,
	}
	gameMap:SetAttribute(`{ATTRIBUTES.LEVEL_READY_PREFIX}{revealLevel}`, true)
	gameMap:SetAttribute(`{ATTRIBUTES.LEVEL_READY_SECONDS_PREFIX}{revealLevel}`, seconds)
	levelReady:Fire(revealLevel)
end

local function makeCarveRequest(
	manifest: WorldManifest,
	sampler: Sampler,
	plan: ChunkPlan,
	revealLevel: number
): CarveRequest
	return {
		revealLevel = revealLevel,
		caves = manifest.caves,
		raidRoutes = manifest.raidRoutes,
		pois = manifest.pois,
		sampler = sampler,
		supportingBandReady = true,
		limits = {
			ownedRegion = plan.region,
			worldCenter = manifest.center,
			maximumRadiusStuds = WorldGeometry.GetRevealRadius(revealLevel),
			baseplateTopY = getBaseplateTopY(),
			minimumBaseplateClearanceStuds = MAP.SUBSURFACE.MINIMUM_BASEPLATE_CLEARANCE_STUDS,
			minimumRoofThicknessStuds = MAP.SUBSURFACE.MINIMUM_ROOF_THICKNESS_STUDS,
			routeClearanceStuds = MAP.SUBSURFACE.RAID_ROUTE_CLEARANCE_STUDS,
			poiClearanceStuds = MAP.SUBSURFACE.POI_CLEARANCE_STUDS,
			maximumCavesPerLevel = MAP.SUBSURFACE.MAXIMUM_CAVES_PER_LEVEL,
			maximumOperationsPerCave = MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_CAVE,
			maximumOperationsPerLevel = MAP.SUBSURFACE.MAXIMUM_OPERATIONS_PER_LEVEL,
		},
	}
end

local function preflightCaves(manifest: WorldManifest, sampler: Sampler, plan: ChunkPlan): number
	local startedAt = os.clock()
	for revealLevel = 1, #GameConfig.GENERATOR.LEVELS do
		SubsurfaceCarver.ValidateLevel(makeCarveRequest(manifest, sampler, plan, revealLevel))
	end
	return os.clock() - startedAt
end

local function carveLevel(manifest: WorldManifest, sampler: Sampler, plan: ChunkPlan, revealLevel: number): number
	local report = SubsurfaceCarver.CarveLevel(makeCarveRequest(manifest, sampler, plan, revealLevel))
	return report.totalSeconds
end

-- On the flat ground, decor and imported rocks keep clear of the base and the raid routes.
local function makeClearPathTest(manifest: WorldManifest): ((number, number) -> boolean)?
	if not currentFlatGround then
		return nil
	end
	local clear = MAP.FLAT_GROUND.CLEAR_PATHS
	local baseRadius = WorldGeometry.GetPhysicalShieldRadius(1) + clear.BASE_MARGIN_STUDS
	local centerX = manifest.center.X
	local centerZ = manifest.center.Y
	-- RaidRoute points carry x and z (plus targetY), which is all a ClearRoute reads.
	local routes: { FlatGroundRules.ClearRoute } = manifest.raidRoutes :: any
	return function(x: number, z: number): boolean
		return FlatGroundRules.IsInClearPath(x, z, centerX, centerZ, baseRadius, routes, clear.RAID_ROUTE_MARGIN_STUDS)
	end
end

local function publishDecorLevel(
	gameMap: Instance,
	manifest: WorldManifest,
	sampler: Sampler,
	library: AssetLibrary,
	revealLevel: number
): (number, number)
	local generated = expectFolder(gameMap, MAP.RUNTIME_FOLDER_NAME)
	local decor = expectFolder(generated, MAP.DECOR_RUNTIME_FOLDER_NAME)
	local skipSurfacePlacement = makeClearPathTest(manifest)
	local industrialClusters: { Types.DecorationCluster } = {}
	for _, cluster in manifest.decorationClusters do
		if cluster.assetFamily == "IndustrialDebris" then
			table.insert(industrialClusters, cluster)
		end
	end
	local industrialReport = WorldDecorationPublisher.PublishLevel({
		parent = decor,
		revealLevel = revealLevel,
		manifestDigest = manifest.digest,
		clusters = industrialClusters,
		templatesByName = library.industrialDecor.templatesByName,
		sampler = sampler,
		skipSurfacePlacement = skipSurfacePlacement,
		budgets = {
			TARGET_MAXIMUM_PARTS = MAP.DECOR.BUDGETS.TARGET_MAXIMUM_PARTS,
			HARD_MAXIMUM_PARTS = MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS,
			BUDGET_WARNING_RATIO = MAP.DECOR.BUDGETS.BUDGET_WARNING_RATIO,
		},
	})
	local rockRoot = ImportedRockPublisher.GetOrCreateRoot(decor)
	local rockReport = ImportedRockPublisher.PublishLevel({
		parent = rockRoot,
		revealLevel = revealLevel,
		manifestDigest = manifest.digest,
		worldSeed = manifest.worldSeed,
		clusters = manifest.decorationClusters,
		registry = library.rocks,
		sampler = sampler,
		skipSurfacePlacement = skipSurfacePlacement,
	})
	rejectedRockPlacementsByLevel[revealLevel] = rockReport.rejectedPlacements
	local totalRockParts = rockRoot:GetAttribute("PartCount")
	if type(totalRockParts) ~= "number" then
		error("[MapGenerationSystem] Imported rock publisher did not report its total part count", 2)
	elseif industrialReport.totalPublishedPartCount + totalRockParts > MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS then
		error(
			`[MapGenerationSystem] Combined decor part budget exceeded: {industrialReport.totalPublishedPartCount + totalRockParts} > {MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS}`,
			2
		)
	end
	return industrialReport.seconds + rockReport.seconds, rockReport.seconds
end

local function prepareLevelContent(
	gameMap: Instance,
	manifest: WorldManifest,
	sampler: Sampler,
	plan: ChunkPlan,
	revealLevel: number
)
	-- On the flat part ground the chambers are part shells FlatGroundWriter already built.
	if not currentFlatGround then
		local carveSeconds = carveLevel(manifest, sampler, plan, revealLevel)
		stageTimings.CaveCarving = (stageTimings.CaveCarving or 0) + carveSeconds
	end

	-- Downstream publishers register during Init and are invoked synchronously in
	-- Start, after Terrain and committed POI sockets exist but before decor and
	-- this band become Ready.
end

local function completeLevelReadiness(
	gameMap: Instance,
	manifest: WorldManifest,
	sampler: Sampler,
	library: AssetLibrary,
	revealLevel: number
)
	POIRuntimePublisher.EnableLevelSupportQueries(gameMap, revealLevel)
	for _, publisher in levelContentPublishers do
		local startedAt = os.clock()
		local ok, failure = xpcall(function()
			publisher.callback(revealLevel)
		end, debug.traceback)
		local elapsedSeconds = os.clock() - startedAt
		addStageTiming("LevelContentPublication", elapsedSeconds)
		addStageTiming(`LevelContentPublication.{publisher.name}`, elapsedSeconds)
		if publisher.name == "ResourcePlacement" then
			addStageTiming("ResourcePlacement", elapsedSeconds)
		end
		if not ok then
			error(
				`[MapGenerationSystem] Level-content publisher {publisher.name} failed for reveal level {revealLevel}:\n{failure}`,
				2
			)
		end
	end
	local decorSeconds, rockSeconds = publishDecorLevel(gameMap, manifest, sampler, library, revealLevel)
	stageTimings.DecorationCreation = (stageTimings.DecorationCreation or 0) + decorSeconds
	stageTimings.RockPlacement = (stageTimings.RockPlacement or 0) + rockSeconds
	POIRuntimePublisher.SetLevelReady(gameMap, revealLevel)
	markLevelReady(gameMap, revealLevel)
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

function MapGenerationSystem.GetSurfaceNormal(x: number, z: number): Vector3
	local sampler = currentSampler
	return if sampler then sampler:GetSurfaceNormal(x, z) else Vector3.yAxis
end

function MapGenerationSystem.GetWriteStats(): WriteStats?
	return currentStats
end

function MapGenerationSystem.GetStageTimings(): { [string]: number }
	return table.clone(stageTimings)
end

function MapGenerationSystem.GetGenerationState(): string?
	local gameMap = currentGameMap
	local state = if gameMap ~= nil then gameMap:GetAttribute(ATTRIBUTES.STATE) else nil
	return if type(state) == "string" then state else nil
end

local function getNumberAttribute(instance: Instance?, name: string): number?
	local value = if instance ~= nil then instance:GetAttribute(name) else nil
	return if type(value) == "number" then value else nil
end

local function buildLocalGenerationReport(): GenerationReport
	local manifest = currentManifest
	local gameMap = currentGameMap
	local timingSnapshot = table.freeze(table.clone(stageTimings))
	local readinessSnapshot: { [number]: LevelReadiness } = {}
	for revealLevel = 1, MAX_LEVEL do
		local readiness = readinessByLevel[revealLevel]
		readinessSnapshot[revealLevel] = table.freeze({
			ready = readiness ~= nil and readiness.ready,
			seconds = if readiness ~= nil then readiness.seconds else nil,
		})
	end

	return table.freeze({
		worldSeed = currentSeed,
		requestedSeed = getNumberAttribute(gameMap, ATTRIBUTES.REQUESTED_SEED),
		attempts = deepFreezeClone(generationAttempts),
		generationVersion = if manifest ~= nil then manifest.generationVersion else MAP.GENERATION_VERSION,
		assetSetVersion = if manifest ~= nil then manifest.assetSetVersion else MAP.ASSET_SET_VERSION,
		digest = if manifest ~= nil then manifest.digest else nil,
		partySize = if manifest ~= nil then manifest.partySize else nil,
		state = MapGenerationSystem.GetGenerationState(),
		totalSeconds = getNumberAttribute(gameMap, ATTRIBUTES.GENERATION_SECONDS),
		playableSeconds = getNumberAttribute(gameMap, ATTRIBUTES.PLAYABLE_SECONDS),
		readySeconds = getNumberAttribute(gameMap, ATTRIBUTES.READY_SECONDS),
		slowestChunkSeconds = getNumberAttribute(gameMap, ATTRIBUTES.SLOWEST_CHUNK_SECONDS),
		stageTimings = timingSnapshot,
		levelReadiness = table.freeze(readinessSnapshot),
		manifestValidationReport = if currentManifestValidationReport ~= nil
			then cloneManifestValidationReport(currentManifestValidationReport)
			else nil,
	})
end

local function getRuntimeReportBridge(): BindableFunction?
	local candidate = ServerStorage:FindFirstChild(RUNTIME_REPORT_BRIDGE_NAME)
	if candidate == nil then
		return nil
	end
	if not candidate:IsA("BindableFunction") then
		error(`[MapGenerationSystem] ServerStorage.{RUNTIME_REPORT_BRIDGE_NAME} must be a BindableFunction`, 2)
	end
	if candidate:GetAttribute(RUNTIME_REPORT_BRIDGE_OWNER_ATTRIBUTE) ~= true then
		error(`[MapGenerationSystem] ServerStorage.{RUNTIME_REPORT_BRIDGE_NAME} is not system-owned`, 2)
	end
	if candidate:GetAttribute(RUNTIME_REPORT_BRIDGE_SCHEMA_ATTRIBUTE) ~= RUNTIME_REPORT_BRIDGE_SCHEMA_VERSION then
		error(`[MapGenerationSystem] ServerStorage.{RUNTIME_REPORT_BRIDGE_NAME} has an incompatible schema`, 2)
	end
	return candidate
end

local function isGenerationReport(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	return (value.worldSeed == nil or type(value.worldSeed) == "number")
		and type(value.generationVersion) == "number"
		and type(value.assetSetVersion) == "number"
		and (value.digest == nil or type(value.digest) == "string")
		and (value.partySize == nil or type(value.partySize) == "number")
		and (value.state == nil or type(value.state) == "string")
		and (value.totalSeconds == nil or type(value.totalSeconds) == "number")
		and (value.playableSeconds == nil or type(value.playableSeconds) == "number")
		and (value.readySeconds == nil or type(value.readySeconds) == "number")
		and (value.slowestChunkSeconds == nil or type(value.slowestChunkSeconds) == "number")
		and type(value.stageTimings) == "table"
		and type(value.levelReadiness) == "table"
		and (value.manifestValidationReport == nil or type(value.manifestValidationReport) == "table")
end

local function readRuntimeReportBridge(): GenerationReport?
	local bridge = getRuntimeReportBridge()
	if bridge == nil then
		return nil
	end
	if resolvingRuntimeReportBridge then
		error("[MapGenerationSystem] Recursive runtime-report bridge invocation", 2)
	end

	resolvingRuntimeReportBridge = true
	local ok, result = xpcall(function()
		return bridge:Invoke()
	end, debug.traceback)
	resolvingRuntimeReportBridge = false
	if not ok then
		error(`[MapGenerationSystem] Runtime-report bridge failed:\n{result}`, 2)
	end
	if type(result) ~= "string" or #result == 0 or #result > RUNTIME_REPORT_MAX_PAYLOAD_BYTES then
		error("[MapGenerationSystem] Runtime-report bridge returned an invalid payload", 2)
	end
	local decodeOk, decoded = xpcall(function()
		return HttpService:JSONDecode(result)
	end, debug.traceback)
	if not decodeOk or type(decoded) ~= "table" then
		error("[MapGenerationSystem] Runtime-report bridge payload is not valid JSON", 2)
	end
	if decoded.schemaVersion ~= RUNTIME_REPORT_BRIDGE_SCHEMA_VERSION then
		error("[MapGenerationSystem] Runtime-report bridge payload has an incompatible schema", 2)
	end
	if not isGenerationReport(decoded.report) then
		error("[MapGenerationSystem] Runtime-report bridge payload contains an invalid snapshot", 2)
	end
	return deepFreezeClone(decoded.report) :: GenerationReport
end

local function installRuntimeReportBridge()
	local existing = getRuntimeReportBridge()
	local bridge: BindableFunction
	if existing == nil then
		local created = Instance.new("BindableFunction")
		created.Name = RUNTIME_REPORT_BRIDGE_NAME
		created.Archivable = false
		created:SetAttribute(RUNTIME_REPORT_BRIDGE_OWNER_ATTRIBUTE, true)
		created:SetAttribute(RUNTIME_REPORT_BRIDGE_SCHEMA_ATTRIBUTE, RUNTIME_REPORT_BRIDGE_SCHEMA_VERSION)
		created.Parent = ServerStorage
		bridge = created
	else
		bridge = existing
		bridge.Archivable = false
	end
	bridge.OnInvoke = function(...: any): string
		if select("#", ...) ~= 0 then
			error("[MapGenerationSystem] Runtime-report bridge does not accept arguments", 2)
		end
		return HttpService:JSONEncode({
			schemaVersion = RUNTIME_REPORT_BRIDGE_SCHEMA_VERSION,
			report = buildLocalGenerationReport(),
		})
	end
end

function MapGenerationSystem.GetGenerationReport(): GenerationReport
	if currentGameMap == nil then
		local bridgedReport = readRuntimeReportBridge()
		if bridgedReport ~= nil then
			return bridgedReport
		end
	end
	return buildLocalGenerationReport()
end

local function formatOptionalSeconds(seconds: number?): string
	return if seconds ~= nil then `{string.format("%.4f", seconds)}s` else "pending"
end

function MapGenerationSystem.FormatGenerationReport(report: GenerationReport?): string
	local snapshot = report or MapGenerationSystem.GetGenerationReport()
	local stageNames: { string } = {}
	for stageName in snapshot.stageTimings do
		table.insert(stageNames, stageName)
	end
	table.sort(stageNames)
	local stageEntries: { string } = {}
	for _, stageName in stageNames do
		table.insert(stageEntries, `{stageName}={formatOptionalSeconds(snapshot.stageTimings[stageName])}`)
	end
	local readinessEntries: { string } = {}
	for revealLevel = 1, MAX_LEVEL do
		local readiness = snapshot.levelReadiness[revealLevel]
		local value = if readiness ~= nil and readiness.ready
			then `ready@{formatOptionalSeconds(readiness.seconds)}`
			else "pending"
		table.insert(readinessEntries, `L{revealLevel}={value}`)
	end
	local validation = snapshot.manifestValidationReport
	local contentSummary = if validation ~= nil
		then `formations={validation.formationCount};major={validation.majorFormationCount};medium={validation.mediumFormationCount};surfaceDecorOmissions={validation.surfaceDecorOmissionCount};surfaceDecorWithinTarget={tostring(
			validation.surfaceDecorOmissionsWithinTarget
		)};decorFamiliesWithinTarget={tostring(validation.decorationFamiliesWithinTarget)};pois={validation.poiCount};caves={validation.caveCount};deposits={validation.resourceCount};yield={validation.totalYieldUnits};guaranteed={validation.guaranteedYieldUnits};bonus={validation.bonusYieldUnits}`
		else "pending"
	local proofSummary = if validation ~= nil
		then `accessibility={validation.validationCoverage.accessibility};raidRoutes={validation.validationCoverage.raidRoutes};slopes={validation.validationCoverage.slopes};floating={validation.validationCoverage.floatingPlacement};buried={validation.validationCoverage.buriedPlacement}`
		else "pending"

	return `seed={tostring(snapshot.worldSeed or "unresolved")} version={snapshot.generationVersion}/{snapshot.assetSetVersion} digest={snapshot.digest or "pending"} party={tostring(
		snapshot.partySize or "unresolved"
	)} state={snapshot.state or "Uninitialized"} total={formatOptionalSeconds(snapshot.totalSeconds)} playable={formatOptionalSeconds(
		snapshot.playableSeconds
	)} ready={formatOptionalSeconds(snapshot.readySeconds)} slowestChunk={formatOptionalSeconds(
		snapshot.slowestChunkSeconds
	)} stages=[{table.concat(stageEntries, ",")}] readiness=[{table.concat(readinessEntries, ",")}] content=[{contentSummary}] proofs=[{proofSummary}]`
end

function MapGenerationSystem.GetLevelReadiness(revealLevel: number): LevelReadiness
	local readiness = readinessByLevel[revealLevel]
	if readiness == nil then
		return { ready = false, seconds = nil }
	end
	return table.clone(readiness)
end

function MapGenerationSystem.IsLevelReady(revealLevel: number): boolean
	local readiness = readinessByLevel[revealLevel]
	return readiness ~= nil and readiness.ready
end

function MapGenerationSystem.OnLevelReady(callback: (number) -> ()): RBXScriptConnection
	return levelReady.Event:Connect(callback)
end

function MapGenerationSystem.RegisterLevelContentPublisher(
	nameOrCallback: string | LevelContentPublisher,
	callback: LevelContentPublisher?
)
	if initialized and started then
		error("[MapGenerationSystem] Level content publishers must register during system Init", 2)
	end

	local name: string
	local resolvedCallback: LevelContentPublisher
	if type(nameOrCallback) == "string" then
		name = nameOrCallback
		if callback == nil then
			error("[MapGenerationSystem] A named level-content publisher requires a callback", 2)
		end
		resolvedCallback = callback
	else
		if callback ~= nil then
			error("[MapGenerationSystem] An unnamed level-content publisher does not accept a second callback", 2)
		end
		name = `Anonymous{#levelContentPublishers + 1}`
		resolvedCallback = nameOrCallback
	end
	if #name == 0 or #name > 64 or string.match(name, "^[%a][%w_]*$") == nil then
		error(
			"[MapGenerationSystem] Level-content publisher names must be 1-64 identifier characters beginning with a letter",
			2
		)
	end
	for _, registered in levelContentPublishers do
		if registered.name == name then
			error(`[MapGenerationSystem] Duplicate level-content publisher name {name}`, 2)
		end
	end
	table.insert(levelContentPublishers, {
		name = name,
		callback = resolvedCallback,
	})
end

function MapGenerationSystem.WaitForLevelReady(revealLevel: number, timeoutSeconds: number?): boolean
	if MapGenerationSystem.IsLevelReady(revealLevel) then
		return true
	end
	local completed = false
	local connection: RBXScriptConnection? = nil
	connection = levelReady.Event:Connect(function(level)
		if level >= revealLevel then
			completed = true
			if connection ~= nil then
				connection:Disconnect()
			end
		end
	end)
	local startedAt = os.clock()
	while not completed do
		if timeoutSeconds ~= nil and os.clock() - startedAt >= timeoutSeconds then
			if connection ~= nil then
				connection:Disconnect()
			end
			return false
		end
		task.wait(MAP.PROGRESSIVE.READINESS_POLL_SECONDS)
	end
	return true
end

local function initializeAttempt(gameMap: Instance, seed: number): (string?, boolean)
	stageTimings = {}
	readinessByLevel = {}
	rejectedRockPlacementsByLevel = {}
	writeStages = {}
	currentManifestValidationReport = nil
	currentSeed = seed
	local canRetry = false
	local context: MapGenerationValidator.WorldContext? = nil
	local staged: StagedOutput? = nil
	local transaction: PublishTransaction? = nil
	local campTransaction: CampTransaction? = nil
	local terrainMutationStarted = false
	local flatGround = TerrainHeightmap.BeginGroundModeSession() == "FlatParts"
	currentFlatGround = flatGround
	local materialPaletteSnapshot: TerrainWriter.MaterialPaletteSnapshot? = nil
	local preservedChildren: { [Instance]: string } = {}
	setGenerationAttributes(gameMap, seed)

	local ok, failure = xpcall(function()
		generationStage = "ConfigValidation"
		local validationStartedAt = os.clock()
		MapGenerationValidator.ValidateConfig()
		context = MapGenerationValidator.ResolveWorld(gameMap)
		stageTimings.ConfigValidation = os.clock() - validationStartedAt
		-- Ground from an earlier attempt is rebuilt below; it is not a protected child.
		FlatGroundWriter.Clear(gameMap)
		preservedChildren = capturePreservedChildren(gameMap)

		generationStage = "POIAssetValidation"
		local poiAssetValidationStartedAt = os.clock()
		local registry = POIAssetRegistry.Build()
		POIContentValidator.ValidateRegistry(registry)
		stageTimings.POIAssetValidation = os.clock() - poiAssetValidationStartedAt
		generationStage = "DecorAssetValidation"
		local decorAssetValidationStartedAt = os.clock()
		local industrialDecor = DecorAssetRegistry.BuildForFamilies({ "IndustrialDebris" })
		stageTimings.DecorAssetValidation = os.clock() - decorAssetValidationStartedAt
		generationStage = "RockAssetValidation"
		local rockAssetValidationStartedAt = os.clock()
		local rocks = RockAssetRegistry.Build()
		stageTimings.RockAssetValidation = os.clock() - rockAssetValidationStartedAt
		local library: AssetLibrary = {
			industrialDecor = industrialDecor,
			rocks = rocks,
		}
		local resolvedContext = context :: MapGenerationValidator.WorldContext
		generationStage = "PartyResolution"
		local partySize = resolvePartySize()
		-- Only seed-dependent work can recover. Shared setup errors must remain
		-- visible, and downstream systems cannot observe a failed manifest.
		canRetry = true
		-- The builder and the validator re-sample the same lattice points through many
		-- samplers; share their base terrain until validation ends (TerrainHeightmap).
		TerrainHeightmap.BeginBaseCache()
		generationStage = "ManifestComputation"
		local manifestStartedAt = os.clock()
		local lastComputationYieldAt = manifestStartedAt
		local manifest = MapManifestBuilder.Build({
			worldSeed = seed,
			center = resolvedContext.center,
			assetsByPOIId = registry.assetsByPOIId,
			raidDirections = resolvedContext.raidDirections,
			partySize = partySize,
			computationCheckpoint = function()
				if os.clock() - lastComputationYieldAt >= MAP.PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS then
					task.wait()
					lastComputationYieldAt = os.clock()
				end
			end,
		})
		stageTimings.ManifestComputation = os.clock() - manifestStartedAt
		-- Keep adjacent CPU-heavy phases in separate scheduler slices while Init
		-- still blocks dependent systems and all reveal levels remain unready.
		task.wait()
		gameMap:SetAttribute(ATTRIBUTES.MANIFEST_SECONDS, stageTimings.ManifestComputation)
		gameMap:SetAttribute(ATTRIBUTES.DIGEST, manifest.digest)
		setState(gameMap, STATES.MANIFEST_READY)

		generationStage = "ManifestValidation"
		local manifestValidationStartedAt = os.clock()
		POIContentValidator.ValidateManifest(manifest)
		local baseSampler = TerrainHeightmap.new(manifest, false, nil, false)
		local sampler = TerrainHeightmap.new(manifest, true)
		local manifestValidationReport =
			MapGenerationValidator.ValidateSampler(manifest, registry, baseSampler, sampler)
		stageTimings.ManifestValidation = os.clock() - manifestValidationStartedAt
		-- Terrain writing samples every voxel column once; caching those would only cost memory.
		TerrainHeightmap.EndBaseCache()
		task.wait()
		generationStage = "RockBudgetPreflight"
		local rockBudgetPreflightStartedAt = os.clock()
		ImportedRockPublisher.PreflightBudget({
			worldSeed = manifest.worldSeed,
			clusters = manifest.decorationClusters,
			registry = rocks,
		})
		stageTimings.RockBudgetPreflight = os.clock() - rockBudgetPreflightStartedAt
		if not manifestValidationReport.surfaceDecorOmissionsWithinTarget then
			warn(
				`[MapGenerationSystem] Seed {manifest.worldSeed} uses {manifestValidationReport.surfaceDecorOmissionCount} surface-decor omissions, above the {MAP.DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_COUNT}/{MAP.DECOR.PLACEMENT.TARGET_MAXIMUM_SURFACE_DECOR_OMISSION_RATIO} visual-quality target; generation will continue`
			)
		end
		if not manifestValidationReport.decorationFamiliesWithinTarget then
			local overageEntries: { string } = {}
			for _, familyId in MAP.DECOR.FAMILY_ORDER do
				local overage = manifestValidationReport.decorationFamilyTargetOverageByFamily[familyId]
				if overage ~= nil then
					table.insert(
						overageEntries,
						`{familyId}={manifestValidationReport.estimatedDecorationPartsByFamily[familyId]}/{MAP.DECOR.FAMILIES[familyId].maximumMapParts}(+{overage})`
					)
				end
			end
			warn(
				`[MapGenerationSystem] Seed {manifest.worldSeed} borrows decoration family budget for required coverage: {table.concat(
					overageEntries,
					", "
				)}; total={manifestValidationReport.estimatedDecorationPartCount}/{MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS}`
			)
		end
		if not manifestValidationReport.decorationWithinTarget then
			warn(
				`[MapGenerationSystem] Seed {manifest.worldSeed} uses {manifestValidationReport.estimatedDecorationPartCount} decoration parts, outside the {MAP.DECOR.BUDGETS.TARGET_MINIMUM_PARTS}-{MAP.DECOR.BUDGETS.TARGET_MAXIMUM_PARTS} visual-quality target and within the {MAP.DECOR.BUDGETS.HARD_MAXIMUM_PARTS} hard limit; generation will continue`
			)
		end
		local decorQualityMisses: { string } = {}
		if not manifestValidationReport.terrainStampFamiliesWithinTarget then
			table.insert(
				decorQualityMisses,
				`terrain stamps ({table.concat(manifestValidationReport.missingTerrainStampFamilies, ",")})`
			)
		end
		if not manifestValidationReport.rockAssemblyTypesWithinTarget then
			table.insert(
				decorQualityMisses,
				`rock assemblies ({table.concat(manifestValidationReport.missingRockAssemblyTypes, ",")})`
			)
		end
		if not manifestValidationReport.sightlineFormationWithinTarget then
			table.insert(decorQualityMisses, "Tall sightline formation")
		end
		if not manifestValidationReport.decorationLevelsWithinTarget then
			local missingLevels: { string } = {}
			for _, revealLevel in manifestValidationReport.missingDecorationLevels do
				table.insert(missingLevels, tostring(revealLevel))
			end
			table.insert(decorQualityMisses, `reveal-level decor ({table.concat(missingLevels, ",")})`)
		end
		if #decorQualityMisses > 0 then
			warn(
				`[MapGenerationSystem] Seed {manifest.worldSeed} missed optional decoration quality targets: {table.concat(
					decorQualityMisses,
					"; "
				)}; generation will continue`
			)
		end
		generationStage = "CavePreflight"
		local plan = TerrainWriter.CreatePlan(manifest)
		stageTimings.CavePreflight = preflightCaves(manifest, sampler, plan)
		stageTimings.Validation = (stageTimings.ConfigValidation or 0)
			+ (stageTimings.POIAssetValidation or 0)
			+ (stageTimings.DecorAssetValidation or 0)
			+ (stageTimings.RockAssetValidation or 0)
			+ (stageTimings.RockBudgetPreflight or 0)
			+ (stageTimings.ManifestValidation or 0)
			+ (stageTimings.CavePreflight or 0)
		generationStage = "CampPreparation"
		local campSurfaceY = sampler:GetSurfaceHeight(resolvedContext.center.X, resolvedContext.center.Y)
		if campSurfaceY == nil then
			error("[MapGenerationSystem] Central camp has no generated Terrain surface", 2)
		end
		canRetry = false
		local activeCampTransaction = CentralCampGrounding.Prepare(gameMap, resolvedContext.center, campSurfaceY)
		campTransaction = activeCampTransaction
		canRetry = true
		staged = runTimed("POIPreparation", function()
			return POIRuntimePublisher.Prepare(manifest, registry, sampler)
		end) :: StagedOutput
		validatePreservedChildren(gameMap, preservedChildren, "preflight")

		generationStage = "CampGrounding"
		activeCampTransaction:Apply()
		validatePreservedChildren(gameMap, preservedChildren, "central camp grounding")
		generationStage = if flatGround then "FlatGround" else "PlayableTerrain"
		materialPaletteSnapshot = TerrainWriter.CaptureMaterialPalette()
		terrainMutationStarted = true
		-- The palette's base-material overrides also style every part using those materials, so
		-- the flat ground keeps them for an unchanged look.
		TerrainWriter.ApplyMaterialPalette()
		-- On flat ground this clears any Terrain a Studio place still has saved, once.
		TerrainWriter.ClearOwnedRegion(manifest.center)
		setState(gameMap, STATES.WRITING_PLAYABLE_AREA)
		local playableStats: WriteStats
		if flatGround then
			local groundReport = FlatGroundWriter.Build(gameMap, manifest)
			playableStats = {
				region = plan.region,
				stage = "FlatGround",
				totalSeconds = groundReport.seconds,
				heightCalculationSeconds = 0,
				terrainWriteSeconds = 0,
				slowestChunkSeconds = 0,
				chunkCount = 0,
			}
			stageTimings.FlatGround = groundReport.seconds
			print(
				`[MapGenerationSystem] Flat ground parts={groundReport.totalPartCount} plates={groundReport.plateCount} fill={groundReport.fillCount} backstop={groundReport.backstopCount} edgeRing={groundReport.edgeRingCount} caves={groundReport.caveShellCount}/{groundReport.cavePartCount} seconds={string.format(
					"%.2f",
					groundReport.seconds
				)}`
			)
		else
			playableStats = TerrainWriter.WritePlayable(plan, sampler)
			stageTimings.HeightCalculation = playableStats.heightCalculationSeconds
			stageTimings.TerrainWriting = playableStats.terrainWriteSeconds
		end
		table.insert(writeStages, playableStats)
		validatePreservedChildren(gameMap, preservedChildren, "playable Terrain writing")

		local activeTransaction = runTimed("POICommit", function()
			return POIRuntimePublisher.Commit(gameMap, staged :: StagedOutput)
		end) :: PublishTransaction
		stageTimings.POICreation = (stageTimings.POIPreparation or 0) + (stageTimings.POICommit or 0)
		transaction = activeTransaction
		staged = nil
		generationStage = "RaidMarkerAlignment"
		activeTransaction:AlignRaidMarkers(resolvedContext.raidMarkers)
		currentManifest = manifest
		currentManifestValidationReport = manifestValidationReport
		currentSampler = sampler
		currentPlan = plan
		currentAssetLibrary = library
		generationStage = "PlayableCaves"
		for revealLevel = 1, MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL do
			prepareLevelContent(gameMap, manifest, sampler, plan, revealLevel)
		end
		validatePreservedChildren(gameMap, preservedChildren, "playable runtime publication")

		gameMap:SetAttribute(ATTRIBUTES.SEED, manifest.worldSeed)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_VERSION, manifest.generationVersion)
		gameMap:SetAttribute(ATTRIBUTES.ASSET_SET_VERSION, manifest.assetSetVersion)
		gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, playableStats.slowestChunkSeconds)
		currentStats = playableStats
		generationStage = "Diagnostics"
		refreshDiagnostics(true)
		-- Finalize discards rollback snapshots. Never retry after crossing this
		-- boundary, or a second camp transform could compound the first one.
		canRetry = false
		generationStage = "Finalize"
		activeTransaction:Finalize()
		transaction = nil
		activeCampTransaction:Finalize()
		campTransaction = nil
		gameMap:GetAttributeChangedSignal(ATTRIBUTES.DIAGNOSTICS_ENABLED):Connect(function()
			refreshDiagnostics(true)
		end)
		gameMap:GetAttributeChangedSignal(ATTRIBUTES.DIAGNOSTIC_MODE):Connect(function()
			refreshDiagnostics(true)
		end)

		print(
			`[MapGenerationSystem] Playable Terrain prepared seed={manifest.worldSeed} digest={manifest.digest} party={manifest.partySize} chunks={playableStats.chunkCount} seconds={string.format(
				"%.2f",
				os.clock() - generationStartedAt
			)}`
		)
	end, debug.traceback)
	-- A failed attempt can stop inside the cached stages.
	TerrainHeightmap.EndBaseCache()
	TerrainHeightmap.EndGroundModeSession()

	if not ok then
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
			WorldDiagnosticsPublisher.Cleanup(gameMap)
		end)
		if campTransaction ~= nil then
			tryCleanup("central camp rollback", function()
				(campTransaction :: CampTransaction):Rollback()
			end)
		end
		if flatGround then
			tryCleanup("flat ground rollback", function()
				FlatGroundWriter.Clear(gameMap)
			end)
		end
		if terrainMutationStarted and context ~= nil then
			tryCleanup("Terrain rollback", function()
				TerrainWriter.ClearOwnedRegion((context :: MapGenerationValidator.WorldContext).center)
			end)
		end
		if materialPaletteSnapshot ~= nil then
			tryCleanup("Terrain material palette rollback", function()
				TerrainWriter.RestoreMaterialPalette(materialPaletteSnapshot :: TerrainWriter.MaterialPaletteSnapshot)
			end)
		end
		currentManifest = nil
		currentManifestValidationReport = nil
		currentSampler = nil
		currentStats = nil
		currentPlan = nil
		currentAssetLibrary = nil
		local cleanupSuffix = if #cleanupFailures > 0
			then `\nCleanup failures:\n - {table.concat(cleanupFailures, "\n - ")}`
			else ""
		return `[MapGenerationSystem] World generation failed for seed {seed} at {generationStage}:\n{failure}{cleanupSuffix}`,
			canRetry and #cleanupFailures == 0
	end
	return nil, false
end

function MapGenerationSystem.Init()
	if initialized then
		error("[MapGenerationSystem] Init may only be called once", 2)
	end
	initialized = true
	generationStartedAt = os.clock()
	levelContentPublishers = {}
	generationAttempts = {}
	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[MapGenerationSystem] Missing Workspace.GameMap", 2)
	end
	currentGameMap = gameMap
	setGenerationAttributes(gameMap, nil)
	gameMap:SetAttribute(ATTRIBUTES.REQUESTED_SEED, nil)
	gameMap:SetAttribute(ATTRIBUTES.ATTEMPT, 0)
	gameMap:SetAttribute(ATTRIBUTES.FALLBACK_USED, false)
	gameMap:SetAttribute(ATTRIBUTES.LAST_FAILURE_STAGE, nil)
	generationStage = "SeedSelection"
	local ok, failure = xpcall(function()
		installRuntimeReportBridge()
		local requestedSeed = chooseWorldSeed(gameMap)
		gameMap:SetAttribute(ATTRIBUTES.REQUESTED_SEED, requestedSeed)
		local seeds = { requestedSeed }
		local fallbackSeeds: { number } = {}
		local seen = { [requestedSeed] = true }
		for _, fallbackSeed in MAP.RECOVERY.FALLBACK_SEEDS do
			local normalized = SeedUtil.NormalizeSeed(fallbackSeed)
			if not seen[normalized] then
				seen[normalized] = true
				table.insert(fallbackSeeds, normalized)
			end
		end
		-- Keep recovery independent of the failed seed so repeated failures do
		-- not always select the same map. Never mutate the shared seed pool.
		local recoveryRandom = Random.new()
		for index = #fallbackSeeds, 2, -1 do
			local swapIndex = recoveryRandom:NextInteger(1, index)
			fallbackSeeds[index], fallbackSeeds[swapIndex] = fallbackSeeds[swapIndex], fallbackSeeds[index]
		end
		for index = 1, math.min(MAP.RECOVERY.MAX_FALLBACK_ATTEMPTS, #fallbackSeeds) do
			table.insert(seeds, fallbackSeeds[index])
		end
		for attempt, seed in seeds do
			gameMap:SetAttribute(ATTRIBUTES.ATTEMPT, attempt)
			gameMap:SetAttribute(ATTRIBUTES.FALLBACK_USED, attempt > 1)
			local attemptStartedAt = os.clock()
			local attemptFailure, canRetry = initializeAttempt(gameMap, seed)
			table.insert(generationAttempts, {
				seed = seed,
				stage = generationStage,
				seconds = os.clock() - attemptStartedAt,
				succeeded = attemptFailure == nil,
				failure = attemptFailure,
			})
			if attemptFailure == nil then
				if attempt > 1 then
					warn(
						`[MapGenerationSystem] Recovered requested seed {requestedSeed} with fallback seed {seed} on attempt {attempt}/{#seeds}`
					)
				end
				return
			end
			gameMap:SetAttribute(ATTRIBUTES.LAST_FAILURE_STAGE, generationStage)
			if not canRetry or attempt == #seeds then
				error(attemptFailure, 0)
			end
			warn(
				`{attemptFailure}\n[MapGenerationSystem] Rolled back attempt {attempt}/{#seeds}; retrying fallback seed {seeds[attempt + 1]}`
			)
			task.wait()
		end
	end, debug.traceback)
	if not ok then
		setState(gameMap, STATES.FAILED)
		gameMap:SetAttribute(ATTRIBUTES.LAST_FAILURE_STAGE, generationStage)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, os.clock() - generationStartedAt)
		error(failure, 2)
	end
end

function MapGenerationSystem.Start()
	if started then
		error("[MapGenerationSystem] Start may only be called once", 2)
	end
	started = true
	local gameMap = currentGameMap
	local manifest = currentManifest
	local sampler = currentSampler
	local plan = currentPlan
	local library = currentAssetLibrary
	local playableStats = currentStats
	if gameMap == nil or manifest == nil or sampler == nil or plan == nil or library == nil or playableStats == nil then
		error("[MapGenerationSystem] Playable world was not initialized before Start", 2)
	end

	local ok, failure = xpcall(function()
		for revealLevel = 1, MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL do
			completeLevelReadiness(gameMap, manifest, sampler, library, revealLevel)
		end
		local playableSeconds = os.clock() - generationStartedAt
		gameMap:SetAttribute(ATTRIBUTES.PLAYABLE_SECONDS, playableSeconds)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, playableSeconds)
		gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, playableStats.slowestChunkSeconds)
		setState(gameMap, STATES.PLAYABLE)
		refreshDiagnostics(true)
		if RunService:IsStudio() and playableSeconds > MAP.TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS then
			warn(
				`[MapGenerationSystem] Playable took {string.format("%.2f", playableSeconds)}s; target is {MAP.TERRAIN.TARGET_MAX_PLAYABLE_STUDIO_SECONDS}s`
			)
		end
		print(
			`[MapGenerationSystem] Playable seed={manifest.worldSeed} digest={manifest.digest} party={manifest.partySize} chunks={playableStats.chunkCount} seconds={string.format(
				"%.2f",
				playableSeconds
			)}`
		)
		setState(gameMap, STATES.WRITING_OUTER_WORLD)
		local flatGround = currentFlatGround
		for revealLevel = MAP.PROGRESSIVE.PLAYABLE_REVEAL_LEVEL + 1, MAX_LEVEL do
			-- The flat ground was built whole in Init; only Terrain mode writes outer bands.
			if not flatGround then
				local stats = TerrainWriter.WriteThroughRevealLevel(plan, sampler, revealLevel)
				table.insert(writeStages, stats)
				stageTimings.HeightCalculation = (stageTimings.HeightCalculation or 0) + stats.heightCalculationSeconds
				stageTimings.TerrainWriting = (stageTimings.TerrainWriting or 0) + stats.terrainWriteSeconds
			end
			prepareLevelContent(gameMap, manifest, sampler, plan, revealLevel)
			completeLevelReadiness(gameMap, manifest, sampler, library, revealLevel)
			refreshDiagnostics(true)
		end
		if not flatGround then
			local remainingStats = TerrainWriter.WriteRemaining(plan, sampler)
			table.insert(writeStages, remainingStats)
			stageTimings.HeightCalculation = (stageTimings.HeightCalculation or 0)
				+ remainingStats.heightCalculationSeconds
			stageTimings.TerrainWriting = (stageTimings.TerrainWriting or 0) + remainingStats.terrainWriteSeconds
		end
		local combinedStats = TerrainWriter.CombineStats(plan.region, "Complete", writeStages)
		currentStats = combinedStats
		local readySeconds = os.clock() - generationStartedAt
		gameMap:SetAttribute(ATTRIBUTES.READY_SECONDS, readySeconds)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, readySeconds)
		gameMap:SetAttribute(ATTRIBUTES.SLOWEST_CHUNK_SECONDS, combinedStats.slowestChunkSeconds)
		setState(gameMap, STATES.READY)
		refreshDiagnostics(true)
		currentAssetLibrary = nil

		if RunService:IsStudio() and readySeconds > MAP.TERRAIN.TARGET_MAX_TOTAL_STUDIO_SECONDS then
			warn(
				`[MapGenerationSystem] Full Ready took {string.format("%.2f", readySeconds)}s; target is {MAP.TERRAIN.TARGET_MAX_TOTAL_STUDIO_SECONDS}s`
			)
		end
		if combinedStats.slowestChunkSeconds > MAP.TERRAIN.TARGET_MAX_CHUNK_SECONDS then
			warn(
				`[MapGenerationSystem] Slowest Terrain chunk took {string.format(
					"%.3f",
					combinedStats.slowestChunkSeconds
				)}s; target is {MAP.TERRAIN.TARGET_MAX_CHUNK_SECONDS}s`
			)
		end
		print(
			`[MapGenerationSystem] Ready seed={manifest.worldSeed} digest={manifest.digest} formations={#manifest.formations} deposits={#manifest.resources} decorClusters={#manifest.decorationClusters} chunks={combinedStats.chunkCount} playable={string.format(
				"%.2f",
				gameMap:GetAttribute(ATTRIBUTES.PLAYABLE_SECONDS) :: number
			)}s total={string.format("%.2f", readySeconds)}s`
		)
		print(`[MapGenerationSystem] Imported rocks {formatRockPublicationSummary(gameMap)}`)
		print(`[MapGenerationSystem] Runtime report {MapGenerationSystem.FormatGenerationReport()}`)
	end, debug.traceback)
	if not ok then
		setState(gameMap, STATES.FAILED)
		gameMap:SetAttribute(ATTRIBUTES.GENERATION_SECONDS, os.clock() - generationStartedAt)
		currentAssetLibrary = nil
		error(`[MapGenerationSystem] Outer-world generation failed; the playable area remains available:\n{failure}`, 2)
	end
end

return MapGenerationSystem
