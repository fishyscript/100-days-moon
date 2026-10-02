--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MapGenerationSystem = require(script.Parent.Parent.Systems.MapGenerationSystem)

export type TestReport = {
	casesTested: number,
}

local WorldGenerationReportTests = {}

local MAP = GameConfig.MAP_GENERATION
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local EPSILON = 1e-9

local casesTested = 0

local function expect(condition: boolean, message: string)
	casesTested += 1
	if not condition then
		error(`[WorldGenerationReportTests] {message}`, 2)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectFrozenMutationFailure(callback: () -> (), message: string)
	local ok = pcall(callback)
	expect(not ok, message)
end

local function expectDeepFrozen(value: any, path: string)
	if type(value) ~= "table" then
		return
	end
	expect(table.isfrozen(value), `{path} is mutable`)
	for key, child in value do
		expectDeepFrozen(child, `{path}.{tostring(key)}`)
	end
end

local function sumStringNumberMap(values: { [string]: number }): number
	local total = 0
	for _, value in values do
		total += value
	end
	return total
end

local function sumLevelNumberMap(values: { [number]: number }): number
	local total = 0
	for _, value in values do
		total += value
	end
	return total
end

function WorldGenerationReportTests.Run(): TestReport
	casesTested = 0
	local report = MapGenerationSystem.GetGenerationReport()
	expect(report.state == MAP.STATES.READY, `runtime report requires Ready state, got {tostring(report.state)}`)
	local bridge = ServerStorage:FindFirstChild("MapGenerationRuntimeReport")
	expect(bridge ~= nil and bridge:IsA("BindableFunction"), "server-only runtime-report bridge is missing")
	if bridge == nil then
		error("[WorldGenerationReportTests] runtime-report bridge disappeared after validation", 2)
	end
	if not bridge:IsA("BindableFunction") then
		error("[WorldGenerationReportTests] runtime-report bridge changed class after validation", 2)
	end
	expect(bridge.Parent == ServerStorage, "runtime-report bridge is exposed outside ServerStorage")
	expect(bridge:GetAttribute("MapGenerationSystemOwned") == true, "runtime-report bridge is not system-owned")
	expect(bridge:GetAttribute("RuntimeReportSchemaVersion") == 2, "runtime-report bridge schema is invalid")
	local directBridgePayload = bridge:Invoke()
	expect(type(directBridgePayload) == "string", "runtime-report bridge exposed a mutable table")
	expect(#directBridgePayload > 0, "runtime-report bridge returned an empty payload")
	local acceptedArguments = pcall(function()
		bridge:Invoke("unexpected")
	end)
	expect(not acceptedArguments, "runtime-report bridge accepted an argument")
	expect(table.isfrozen(report), "runtime report is mutable")
	expect(table.isfrozen(report.stageTimings), "stage-timing snapshot is mutable")
	expect(table.isfrozen(report.levelReadiness), "level-readiness snapshot is mutable")
	expect(report.worldSeed ~= nil, "world seed is missing")
	expect(report.digest ~= nil, "manifest digest is missing")
	local gameMap = Workspace:FindFirstChild("GameMap")
	expect(gameMap ~= nil, "Workspace.GameMap is missing")
	if gameMap == nil then
		error("[WorldGenerationReportTests] Workspace.GameMap disappeared after validation", 2)
	end
	expect(report.worldSeed == gameMap:GetAttribute(MAP.ATTRIBUTES.SEED), "world seed does not match GameMap")
	expect(report.digest == gameMap:GetAttribute(MAP.ATTRIBUTES.DIGEST), "digest does not match GameMap")
	expect(report.generationVersion == MAP.GENERATION_VERSION, "generation version does not match config")
	expect(report.assetSetVersion == MAP.ASSET_SET_VERSION, "asset-set version does not match config")
	expect(report.partySize ~= nil and report.partySize >= 1 and report.partySize <= 6, "party size is invalid")
	expect(report.totalSeconds ~= nil, "total generation timing is missing")
	expect(report.playableSeconds ~= nil, "Playable timing is missing")
	expect(report.readySeconds ~= nil, "Ready timing is missing")
	expect(report.slowestChunkSeconds ~= nil, "slowest-chunk timing is missing")

	local totalSeconds = report.totalSeconds :: number
	local playableSeconds = report.playableSeconds :: number
	local readySeconds = report.readySeconds :: number
	expect(totalSeconds >= 0, "total generation timing is negative")
	expect(playableSeconds >= 0, "Playable timing is negative")
	expect(readySeconds >= playableSeconds, "Ready predates Playable")
	expectNear(totalSeconds, readySeconds, "Ready total timing")

	local validation = report.manifestValidationReport
	expect(validation ~= nil, "final sampler validation report is missing")
	if validation == nil then
		error("[WorldGenerationReportTests] validation report disappeared after validation", 2)
	end
	expectDeepFrozen(report, "generation report")
	expect(validation.digest == report.digest, "validation digest does not match the runtime report")
	expect(validation.formationCount > 0, "validation report contains no formations")
	expect(validation.majorFormationCount > 0, "validation report contains no major formations")
	expect(validation.mediumFormationCount > 0, "validation report contains no medium formations")
	expect(validation.poiCount > 0, "validation report contains no POIs")
	expect(validation.caveCount > 0, "validation report contains no caves")
	expect(validation.resourceCount > 0, "validation report contains no deposits")
	expect(
		sumStringNumberMap(validation.resourceCountByResource) == validation.resourceCount,
		"resource counts by type do not sum to the deposit total"
	)
	expect(
		sumLevelNumberMap(validation.resourceCountByRevealLevel) == validation.resourceCount,
		"resource counts by reveal do not sum to the deposit total"
	)
	expectNear(
		sumStringNumberMap(validation.resourceYieldByResource),
		validation.totalYieldUnits,
		"resource yield by type"
	)
	expectNear(
		sumLevelNumberMap(validation.resourceYieldByRevealLevel),
		validation.totalYieldUnits,
		"resource yield by reveal"
	)
	expect(
		validation.guaranteedDepositCount + validation.bonusDepositCount == validation.resourceCount,
		"guaranteed and bonus deposit counts do not sum to the total"
	)
	expectNear(
		validation.guaranteedYieldUnits + validation.bonusYieldUnits,
		validation.totalYieldUnits,
		"guaranteed and bonus yield"
	)
	expectNear(
		validation.guaranteedRatio,
		validation.guaranteedYieldUnits / validation.totalYieldUnits,
		"guaranteed yield ratio"
	)
	for resourceType, share in validation.maximumGuaranteedSectorShareByResource do
		expect(share >= 0 and share <= 1, `{resourceType} maximum guaranteed sector share is invalid`)
		expect(validation.guaranteedYieldBySector[resourceType] ~= nil, `{resourceType} sector distribution is missing`)
	end
	local coverage = validation.validationCoverage
	expect(coverage.accessibility == "SamplerValidated", "accessibility coverage is not sampler-backed")
	expect(coverage.raidRoutes == "SamplerValidated", "raid-route coverage is not sampler-backed")
	expect(coverage.slopes == "SamplerValidated", "slope coverage is not sampler-backed")
	expect(coverage.floatingPlacement == "NotMeasured", "floating placement is reported as measured")
	expect(coverage.buriedPlacement == "NotMeasured", "buried placement is reported as measured")
	expect(validation.accessibilityFailureCount == 0, "valid sampler report contains accessibility failures")
	expect(validation.raidRouteFailureCount == 0, "valid sampler report contains raid-route failures")
	expect(validation.invalidSlopeCount == 0, "valid sampler report contains invalid slopes")
	expect(validation.floatingPlacementCount == nil, "unmeasured floating placement reported a zero count")
	expect(validation.buriedPlacementCount == nil, "unmeasured buried placement reported a zero count")
	expect(validation.floatingOrBuriedPlacementCount == nil, "unmeasured placement exposure reported a zero count")
	local samplerMetrics = validation.samplerValidationMetrics
	expect(samplerMetrics ~= nil, "final sampler report omitted sampler metrics")
	if samplerMetrics == nil then
		error("[WorldGenerationReportTests] sampler metrics disappeared after validation", 2)
	end
	expect(
		samplerMetrics.surfaceResourceCount + samplerMetrics.chamberResourceCount == validation.resourceCount,
		"sampler resource counts do not sum to the manifest total"
	)
	expect(
		samplerMetrics.resourceApproachSampleCount
			== samplerMetrics.surfaceResourceCount * MAP.RESOURCES.ACCESSIBILITY.STANDING_SAMPLE_COUNT,
		"resource approach sample count is incomplete"
	)
	expect(
		samplerMetrics.accessibleResourceApproachCount
			>= samplerMetrics.surfaceResourceCount * MAP.RESOURCES.ACCESSIBILITY.MINIMUM_ACCESSIBLE_APPROACH_COUNT,
		"resource approach proof is below its configured minimum"
	)
	expect(samplerMetrics.poiSlopeSampleCount > 0, "POI slope proof contains no samples")
	expect(samplerMetrics.placementSurfaceSampleCount > 0, "placement proof contains no surface samples")
	expect(samplerMetrics.terrainGridSampleCount > 0, "Terrain-grid proof contains no samples")
	expect(samplerMetrics.raidRouteSampleCount > 0, "raid-route proof contains no samples")
	expect(samplerMetrics.slopeSampleCount > 0, "slope proof contains no samples")

	local requiredStages = {
		"ConfigValidation",
		"ManifestComputation",
		"ManifestValidation",
		"POIAssetValidation",
		"DecorAssetValidation",
		"RockAssetValidation",
		"RockBudgetPreflight",
		"CavePreflight",
		"Validation",
		"HeightCalculation",
		"TerrainWriting",
		"CaveCarving",
		"POIPreparation",
		"POICommit",
		"POICreation",
		"LevelContentPublication",
		"ResourcePlacement",
		"LevelContentPublication.ResourcePlacement",
		"LevelContentPublication.RescuePlacement",
		"LevelContentPublication.CarbonMeteoritePlacement",
		"DecorationCreation",
	}
	for stageName, seconds in report.stageTimings do
		expect(
			seconds == seconds and math.abs(seconds) < math.huge and seconds >= 0,
			`stage timing {stageName} is non-finite or negative`
		)
	end
	for _, stageName in requiredStages do
		local seconds = report.stageTimings[stageName]
		expect(seconds ~= nil, `stage timing {stageName} is missing`)
	end
	expectNear(
		report.stageTimings.Validation,
		report.stageTimings.ConfigValidation
			+ report.stageTimings.POIAssetValidation
			+ report.stageTimings.DecorAssetValidation
			+ report.stageTimings.RockAssetValidation
			+ report.stageTimings.RockBudgetPreflight
			+ report.stageTimings.ManifestValidation
			+ report.stageTimings.CavePreflight,
		"validation aggregate timing"
	)
	expectNear(
		report.stageTimings.POICreation,
		report.stageTimings.POIPreparation + report.stageTimings.POICommit,
		"POI aggregate timing"
	)
	expectNear(
		report.stageTimings.ResourcePlacement,
		report.stageTimings["LevelContentPublication.ResourcePlacement"],
		"resource-placement timing"
	)
	local publisherTotal = 0
	for stageName, seconds in report.stageTimings do
		if string.sub(stageName, 1, #"LevelContentPublication.") == "LevelContentPublication." then
			publisherTotal += seconds
		end
	end
	expectNear(report.stageTimings.LevelContentPublication, publisherTotal, "level-content aggregate timing")

	local previousReadySeconds = 0
	for revealLevel = 1, MAX_LEVEL do
		local readiness = report.levelReadiness[revealLevel]
		expect(readiness ~= nil, `readiness entry {revealLevel} is missing`)
		expect(table.isfrozen(readiness), `readiness entry {revealLevel} is mutable`)
		expect(readiness.ready, `reveal level {revealLevel} is not ready`)
		expect(readiness.seconds ~= nil, `reveal level {revealLevel} has no readiness timing`)
		local seconds = readiness.seconds :: number
		expect(seconds >= previousReadySeconds, `reveal level {revealLevel} became ready out of order`)
		expect(seconds <= readySeconds, `reveal level {revealLevel} became ready after Ready`)
		previousReadySeconds = seconds
	end

	local second = MapGenerationSystem.GetGenerationReport()
	expect(second ~= report, "runtime report reused the mutable outer snapshot identity")
	expect(second.stageTimings ~= report.stageTimings, "runtime report reused the timing snapshot identity")
	expect(second.levelReadiness ~= report.levelReadiness, "runtime report reused the readiness snapshot identity")
	expect(second.manifestValidationReport ~= nil, "repeat runtime report omitted manifest validation")
	expect(
		second.manifestValidationReport ~= validation,
		"runtime report reused the manifest-validation snapshot identity"
	)
	local comparedNestedSectorMap = false
	for resourceType, sectors in validation.guaranteedYieldBySector do
		local secondValidation = second.manifestValidationReport
		if secondValidation ~= nil then
			expect(
				secondValidation.guaranteedYieldBySector[resourceType] ~= sectors,
				`runtime report reused the {resourceType} sector-map snapshot identity`
			)
			comparedNestedSectorMap = true
		end
		break
	end
	expect(comparedNestedSectorMap, "validation report contains no guaranteed sector map")
	expectNear(second.stageTimings.POICreation, report.stageTimings.POICreation, "repeat POI timing snapshot")
	local formatted = MapGenerationSystem.FormatGenerationReport(report)
	local formattedFromRuntime = MapGenerationSystem.FormatGenerationReport()
	expect(formattedFromRuntime == formatted, "implicit runtime formatting does not match the supplied snapshot")
	expect(string.find(formatted, `seed={report.worldSeed}`, 1, true) ~= nil, "formatted report omitted the seed")
	expect(string.find(formatted, "state=Ready", 1, true) ~= nil, "formatted report omitted Ready state")
	expect(string.find(formatted, "POICreation=", 1, true) ~= nil, "formatted report omitted POI timing")
	expect(string.find(formatted, "ResourcePlacement=", 1, true) ~= nil, "formatted report omitted resource timing")
	expect(string.find(formatted, "L5=ready@", 1, true) ~= nil, "formatted report omitted Level 5 readiness")
	expect(string.find(formatted, "content=[formations=", 1, true) ~= nil, "formatted report omitted content metrics")
	expect(string.find(formatted, "deposits=", 1, true) ~= nil, "formatted report omitted deposit metrics")
	expect(
		string.find(formatted, "proofs=[accessibility=SamplerValidated", 1, true) ~= nil,
		"formatted report omitted sampler proof coverage"
	)
	expect(string.find(formatted, "floating=NotMeasured", 1, true) ~= nil, "formatted report overstated exposure proof")

	expectFrozenMutationFailure(function()
		(report :: any).state = "Injected"
	end, "runtime report accepted an outer mutation")
	expectFrozenMutationFailure(function()
		(report.stageTimings :: any).Injected = 1
	end, "stage-timing snapshot accepted a mutation")
	expectFrozenMutationFailure(function()
		(report.levelReadiness[1] :: any).ready = false
	end, "readiness entry accepted a mutation")
	expectFrozenMutationFailure(function()
		(validation :: any).resourceCount = 0
	end, "manifest-validation snapshot accepted an outer mutation")
	for _, sectors in validation.guaranteedYieldBySector do
		expectFrozenMutationFailure(function()
			(sectors :: any).Injected = 1
		end, "manifest-validation sector map accepted a mutation")
		break
	end
	for _, sectors in validation.resourceAllocatorReport.guaranteedYieldBySector do
		expectFrozenMutationFailure(function()
			(sectors :: any).Injected = 1
		end, "allocator-report sector map accepted a mutation")
		break
	end

	local result: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[WorldGenerationReportTests] Passed {result.casesTested} runtime-report cases`)
	return result
end

return table.freeze(WorldGenerationReportTests)
