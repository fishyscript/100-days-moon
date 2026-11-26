--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local MapGenerationValidator = require(script.Parent.Parent.Modules.MapGenerationValidator)
local MapManifestBuilder = require(script.Parent.Parent.Modules.MapManifestBuilder)
local POIAssetRegistry = require(script.Parent.Parent.Modules.POIAssetRegistry)
local SubsurfaceCarver = require(script.Parent.Parent.Modules.SubsurfaceCarver)
local TerrainHeightmap = require(script.Parent.Parent.Modules.TerrainHeightmap)

-- These checks describe the Terrain sampler, so they pin Terrain mode whatever GROUND_MODE ships
-- (docs/specs/flat-ground.md); the flat ground has its own tests.
local function inTerrainMode<T>(run: () -> T): T
	TerrainHeightmap.SetGroundModeOverrideForTests("Terrain")
	local ok, result = xpcall(run, debug.traceback)
	TerrainHeightmap.SetGroundModeOverrideForTests(nil)
	if not ok then
		error(result, 0)
	end
	return result
end
local TerrainWriter = require(script.Parent.Parent.Modules.TerrainWriter)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)

type AssetsByPOIId = { [string]: { Types.POIAssetMetadata } }
type CaveManifestEntry = Types.CaveManifestEntry
type CaveResourceSocket = Types.CaveResourceSocket
type CaveCarveOperation = Types.CaveCarveOperation
type ResourceEntry = Types.ResourceEntry
type WorldManifest = Types.WorldManifest

export type TestReport = {
	seed: number,
	cavesChecked: number,
	embeddedSocketsChecked: number,
	chamberResourcesChecked: number,
	retainedSurfaceGuaranteesChecked: number,
	industrialPlacementsChecked: number,
	supportFramesChecked: number,
	expectationsChecked: number,
}

export type CrimsonRoofRegressionReport = {
	seedsTested: number,
	expectationsChecked: number,
}

local ChamberContentTests = {}

local MAP: any = GameConfig.MAP_GENERATION
local RESOURCES: any = MAP.RESOURCES
local CONTENT: any = MAP.SUBSURFACE.CONTENT
local EPSILON = 1e-5
local expectationsChecked = 0

local function expect(condition: boolean, message: string)
	expectationsChecked += 1
	if not condition then
		error(`[ChamberContentTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, label: string)
	expect(math.abs(actual - expected) <= EPSILON, `{label}: expected {expected}, got {actual}`)
end

local function expectVectorNear(actual: Vector3, expected: Vector3, label: string)
	expect((actual - expected).Magnitude <= EPSILON, `{label}: expected {expected}, got {actual}`)
end

local function buildAuthoredPOIMetadata(): AssetsByPOIId
	return POIAssetRegistry.Build().assetsByPOIId
end

local function findCave(manifest: WorldManifest, caveId: string): CaveManifestEntry
	for _, cave in manifest.caves do
		if cave.id == caveId then
			return cave
		end
	end
	error(`[ChamberContentTests] Missing cave {caveId}`, 2)
end

local function findChamberOperation(cave: CaveManifestEntry): CaveCarveOperation
	for _, operation in cave.operations do
		if operation.kind == "Chamber" then
			return operation
		end
	end
	error(`[ChamberContentTests] Cave {cave.id} has no chamber carve`, 2)
end

local function pointIsInCarve(operation: CaveCarveOperation, position: Vector3): boolean
	local root = CFrame.new(operation.x, operation.y, operation.z) * CFrame.Angles(0, operation.yawRadians, 0)
	local localPosition = root:PointToObjectSpace(position)
	local half = operation.size * 0.5
	return math.abs(localPosition.X) <= half.X + EPSILON
		and math.abs(localPosition.Y) <= half.Y + EPSILON
		and math.abs(localPosition.Z) <= half.Z + EPSILON
end

local function findCaveSocket(cave: CaveManifestEntry, resourceType: string): CaveResourceSocket
	for _, socket in cave.resourceSockets do
		if socket.resourceType == resourceType then
			return socket
		end
	end
	error(`[ChamberContentTests] Cave {cave.id} has no {resourceType} socket`, 2)
end

local function linkedChamberResources(manifest: WorldManifest, caveId: string, socketId: string): { ResourceEntry }
	local matches: { ResourceEntry } = {}
	for _, resource in manifest.resources do
		if
			resource.placementMode == "Chamber"
			and resource.caveId == caveId
			and resource.sourceSocketId == socketId
		then
			table.insert(matches, resource)
		end
	end
	return matches
end

local function sectorDistance(manifest: WorldManifest, firstId: string, secondId: string): number
	local firstIndex: number? = nil
	local secondIndex: number? = nil
	for index, sector in manifest.sectors do
		if sector.id == firstId then
			firstIndex = index
		elseif sector.id == secondId then
			secondIndex = index
		end
	end
	expect(firstIndex ~= nil and secondIndex ~= nil, `unknown sectors {firstId} and {secondId}`)
	local direct = math.abs((firstIndex :: number) - (secondIndex :: number))
	return math.min(direct, #manifest.sectors - direct)
end

local function validateHostLinks(manifest: WorldManifest, cave: CaveManifestEntry)
	local hostCount = 0
	for _, poi in manifest.pois do
		if poi.caveId == cave.id then
			hostCount += 1
			expect(poi.formationId == cave.formationId, `cave {cave.id} host lost its formation link`)
			expect(poi.revealLevel == cave.revealLevel, `cave {cave.id} host lost its reveal link`)
		end
	end
	expect(hostCount == 1, `cave {cave.id} has {hostCount} host POIs instead of one`)
end

local function validateEmbeddedSockets(manifest: WorldManifest, cave: CaveManifestEntry): number
	local chamber = findChamberOperation(cave)
	expect(#cave.resourceSocketIds == #cave.resourceSockets, `cave {cave.id} embedded socket index is incomplete`)
	local seenIds: { [string]: boolean } = {}
	for index, socket in cave.resourceSockets do
		expect(cave.resourceSocketIds[index] == socket.id, `cave {cave.id} socket index {index} is not mirrored`)
		expect(not seenIds[socket.id], `cave {cave.id} repeats embedded socket {socket.id}`)
		seenIds[socket.id] = true
		expect(math.abs(socket.normal.Magnitude - 1) <= EPSILON, `socket {socket.id} normal is not unit length`)
		expect(pointIsInCarve(chamber, socket.position), `socket {socket.id} lies outside its chamber carve`)
		expect(
			pointIsInCarve(chamber, socket.standingPosition),
			`socket {socket.id} standing position lies outside its chamber carve`
		)

		local resources = linkedChamberResources(manifest, cave.id, socket.id)
		expect(#resources == 1, `socket {socket.id} has {#resources} linked chamber resources instead of one`)
		local resource = resources[1]
		expect(resource.y ~= nil and resource.normal ~= nil, `resource {resource.id} lacks an explicit 3D anchor`)
		expect(resource.caveId == cave.id, `resource {resource.id} lost its cave link`)
		expect(resource.sourceSocketId == socket.id, `resource {resource.id} lost its source-socket link`)
		expect(resource.formationId == cave.formationId, `resource {resource.id} lost its cave formation`)
		expect(resource.revealLevel == cave.revealLevel, `resource {resource.id} lost its cave reveal level`)
		expect(resource.sectorId == cave.sectorId, `resource {resource.id} lost its cave sector`)
		expect(resource.resourceType == socket.resourceType, `resource {resource.id} type drifted from its socket`)
		expect(resource.habitat == socket.habitat, `resource {resource.id} habitat drifted from its socket`)
		expectNear(resource.x, socket.position.X, `resource {resource.id} x`)
		expectNear(resource.y :: number, socket.position.Y, `resource {resource.id} y`)
		expectNear(resource.z, socket.position.Z, `resource {resource.id} z`)
		expectVectorNear(resource.normal :: Vector3, socket.normal, `resource {resource.id} normal`)
		expectNear(resource.yawRadians, socket.yawRadians, `resource {resource.id} yaw`)
		expect(
			pointIsInCarve(chamber, Vector3.new(resource.x, resource.y :: number, resource.z)),
			`resource {resource.id} lies outside its chamber carve`
		)
	end
	return #cave.resourceSockets
end

local function guaranteedSurfaceYield(manifest: WorldManifest, resourceType: string): number
	local total = 0
	for _, resource in manifest.resources do
		if resource.resourceType == resourceType and resource.guaranteed and resource.placementMode == "Surface" then
			total += resource.yieldUnits
		end
	end
	return total
end

local function validateDrillResources(manifest: WorldManifest, drill: CaveManifestEntry): number
	expect(#drill.resourceSockets == 2, `drill chamber has {#drill.resourceSockets} embedded sockets instead of two`)
	for _, resourceType in { "Bismuth", "Veridite" } do
		local socket = findCaveSocket(drill, resourceType)
		expect(socket.habitat == "DrillSiteChamber", `{resourceType} chamber socket has the wrong habitat`)
		local chamberResources = linkedChamberResources(manifest, drill.id, socket.id)
		expect(#chamberResources == 1, `drill chamber does not have exactly one {resourceType} bonus`)
		expect(not chamberResources[1].guaranteed, `drill {resourceType} chamber bonus replaced a guarantee`)
		local surfaceYield = guaranteedSurfaceYield(manifest, resourceType)
		expect(surfaceYield > 0, `{resourceType} lost all guaranteed surface deposits`)
		expect(
			surfaceYield >= manifest.resourceDemand.guaranteedYieldByResource[resourceType],
			`{resourceType} retained surface guarantees no longer cover demand`
		)
	end
	return 2
end

local function validateCrimsonResources(manifest: WorldManifest, crimson: CaveManifestEntry)
	expect(#crimson.resourceSockets == 1, `Crimson chamber has {#crimson.resourceSockets} focal sockets instead of one`)
	local socket = findCaveSocket(crimson, "Crimsonite")
	expect(
		string.find(socket.id, "CrimsoniteFocal", 1, true) ~= nil,
		"Crimson chamber resource socket is no longer the focal socket"
	)
	expect(socket.habitat == RESOURCES.CRIMSONITE.PRIMARY_HABITAT, "Crimson focal socket has the wrong habitat")
	expectVectorNear(socket.normal, Vector3.yAxis, "Crimson focal normal")
	local focalResources = linkedChamberResources(manifest, crimson.id, socket.id)
	expect(#focalResources == 1, "Crimson focal does not have exactly one linked resource")
	local primary = focalResources[1]
	expect(primary.guaranteed, "Crimson chamber focal is not guaranteed")
	expect(primary.resourceType == "Crimsonite", "Crimson chamber focal has the wrong resource")

	local independentBackupCount = 0
	for _, resource in manifest.resources do
		if
			resource.resourceType == "Crimsonite"
			and resource.guaranteed
			and resource.placementMode == "Surface"
			and resource.habitat == RESOURCES.CRIMSONITE.BACKUP_HABITAT
			and resource.formationId ~= primary.formationId
			and sectorDistance(manifest, primary.sectorId, resource.sectorId)
				>= RESOURCES.CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION
		then
			independentBackupCount += 1
		end
	end
	expect(independentBackupCount >= 1, "Crimson focal has no independent guaranteed surface backup")
end

local function validateSurfaceMetadata(manifest: WorldManifest)
	for _, resource in manifest.resources do
		if resource.placementMode == "Surface" then
			expect(
				resource.caveId == nil and resource.y == nil and resource.normal == nil,
				`surface resource {resource.id} carries chamber-only metadata`
			)
		end
	end
end

local function validateIndustrialDebris(manifest: WorldManifest, drill: CaveManifestEntry): (number, number)
	local clusters: { Types.DecorationCluster } = {}
	for _, cluster in manifest.decorationClusters do
		if cluster.assetFamily == "IndustrialDebris" and cluster.caveId == drill.id then
			table.insert(clusters, cluster)
		end
	end
	expect(#clusters == 1, `drill chamber has {#clusters} localized IndustrialDebris clusters instead of one`)
	local cluster = clusters[1]
	expect(cluster.formationId == drill.formationId, "IndustrialDebris cluster lost its cave formation")
	expect(cluster.revealLevel == drill.revealLevel, "IndustrialDebris cluster lost its cave reveal level")
	expect(cluster.sectorId == drill.sectorId, "IndustrialDebris cluster lost its cave sector")
	expect(#CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z == 2, "industrial support layout no longer specifies two frames")
	expect(#CONTENT.INDUSTRIAL_PROP_LOCAL_LAYOUT == 6, "industrial prop layout no longer specifies six props")
	expect(#cluster.placements == 8, `IndustrialDebris cluster has {#cluster.placements} placements instead of eight`)

	local chamber = findChamberOperation(drill)
	local root = CFrame.new(chamber.x, chamber.y, chamber.z) * CFrame.Angles(0, chamber.yawRadians, 0)
	local supportFrames = 0
	local matchedSupportZ: { [number]: boolean } = {}
	for _, placement in cluster.placements do
		expect(placement.placementMode == "Chamber", "IndustrialDebris placement is not chamber-anchored")
		expect(placement.y ~= nil and placement.normal ~= nil, "IndustrialDebris placement lacks a 3D anchor")
		expectVectorNear(placement.normal :: Vector3, Vector3.yAxis, "IndustrialDebris floor normal")
		local position = Vector3.new(placement.x, placement.y :: number, placement.z)
		expect(pointIsInCarve(chamber, position), "IndustrialDebris placement lies outside the chamber carve")
		local localPosition = root:PointToObjectSpace(position)
		expectNear(localPosition.Y, -chamber.size.Y * 0.5, "IndustrialDebris floor anchor")
		if placement.variantIndex == 8 then
			supportFrames += 1
			expectNear(localPosition.X, 0, "industrial support frame local x")
			for _, expectedZ in CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z do
				if math.abs(localPosition.Z - expectedZ) <= EPSILON then
					matchedSupportZ[expectedZ] = true
				end
			end
		end
	end
	expect(supportFrames == 2, `IndustrialDebris cluster has {supportFrames} support frames instead of two`)
	for _, expectedZ in CONTENT.INDUSTRIAL_SUPPORT_LOCAL_Z do
		expect(matchedSupportZ[expectedZ] == true, `industrial support frame is missing at local z {expectedZ}`)
	end
	return #cluster.placements, supportFrames
end

local function runTerrainChecks(): TestReport
	expectationsChecked = 0
	local representativeSeed = MAP.TESTS.REPRESENTATIVE_SEEDS[1]
	expect(type(representativeSeed) == "number", "no representative world seed is configured")
	local seed = SeedUtil.NormalizeSeed(representativeSeed :: number)
	MapGenerationValidator.ValidateConfig()
	local gameMap = Workspace:FindFirstChild("GameMap")
	expect(gameMap ~= nil, "this test requires the authored Game place at Workspace.GameMap")
	local world = MapGenerationValidator.ResolveWorld(gameMap :: Instance)
	local manifest = MapManifestBuilder.Build({
		worldSeed = seed,
		center = world.center,
		assetsByPOIId = buildAuthoredPOIMetadata(),
		raidDirections = world.raidDirections,
		partySize = 1,
	})
	MapGenerationValidator.ValidateManifest(manifest)

	local drill = findCave(manifest, "Cave_DrillExcavation")
	local crimson = findCave(manifest, "Cave_CrimsonChamber")
	validateHostLinks(manifest, drill)
	validateHostLinks(manifest, crimson)
	local embeddedSocketsChecked = validateEmbeddedSockets(manifest, drill) + validateEmbeddedSockets(manifest, crimson)
	local retainedSurfaceGuaranteesChecked = validateDrillResources(manifest, drill)
	validateCrimsonResources(manifest, crimson)
	validateSurfaceMetadata(manifest)
	local industrialPlacementsChecked, supportFramesChecked = validateIndustrialDebris(manifest, drill)

	local chamberResourceCount = 0
	for _, resource in manifest.resources do
		if resource.placementMode == "Chamber" then
			chamberResourceCount += 1
		end
	end
	expect(
		chamberResourceCount == embeddedSocketsChecked,
		`manifest has {chamberResourceCount} chamber resources for {embeddedSocketsChecked} embedded sockets`
	)

	local report: TestReport = table.freeze({
		seed = seed,
		cavesChecked = 2,
		embeddedSocketsChecked = embeddedSocketsChecked,
		chamberResourcesChecked = chamberResourceCount,
		retainedSurfaceGuaranteesChecked = retainedSurfaceGuaranteesChecked,
		industrialPlacementsChecked = industrialPlacementsChecked,
		supportFramesChecked = supportFramesChecked,
		expectationsChecked = expectationsChecked,
	})
	print(
		`[ChamberContentTests] Passed seed {report.seed} with {report.expectationsChecked} expectations, {report.embeddedSocketsChecked} embedded sockets/resources, {report.retainedSurfaceGuaranteesChecked} retained surface guarantees, and {report.industrialPlacementsChecked} industrial placements including {report.supportFramesChecked} support frames`
	)
	return report
end

local function runCrimsonRoofRegressionTerrainChecks(): CrimsonRoofRegressionReport
	expectationsChecked = 0
	MapGenerationValidator.ValidateConfig()
	local gameMap = Workspace:FindFirstChild("GameMap")
	expect(gameMap ~= nil, "this test requires the authored Game place at Workspace.GameMap")
	local world = MapGenerationValidator.ResolveWorld(gameMap :: Instance)
	local registry = POIAssetRegistry.Build()
	local subsurface = MAP.SUBSURFACE
	local minimumFloorY = MAP.CENTRAL_CAMP.AUTHORED_GROUND_Y + subsurface.MINIMUM_BASEPLATE_CLEARANCE_STUDS
	local baseplate = Workspace:FindFirstChild("Baseplate")
	local baseplateTopY = if baseplate ~= nil and baseplate:IsA("BasePart")
		then baseplate.Position.Y + baseplate.Size.Y * 0.5
		else MAP.TERRAIN.BOTTOM_Y - subsurface.MINIMUM_BASEPLATE_CLEARANCE_STUDS
	local seeds = { 35, 3, 50, 85 }

	for _, seed in seeds do
		local lastYield = os.clock()
		local manifest = MapManifestBuilder.Build({
			worldSeed = seed,
			center = world.center,
			assetsByPOIId = registry.assetsByPOIId,
			raidDirections = world.raidDirections,
			partySize = 1,
			computationCheckpoint = function()
				if os.clock() - lastYield >= MAP.PROGRESSIVE.MANIFEST_COMPUTE_SLICE_SECONDS then
					task.wait()
					lastYield = os.clock()
				end
			end,
		})
		local crimson = findCave(manifest, "Cave_CrimsonChamber")
		local finalSampler = TerrainHeightmap.new(manifest, true)
		local entranceY = finalSampler:GetSurfaceHeight(crimson.entranceX, crimson.entranceZ)
		expect(entranceY ~= nil, `seed {seed} Crimson entrance has no final Terrain surface`)
		expect(crimson.floorY + EPSILON >= minimumFloorY, `seed {seed} Crimson floor violates Baseplate clearance`)
		expect(
			(entranceY :: number) > crimson.floorY + subsurface.MINIMUM_ROOF_THICKNESS_STUDS,
			`seed {seed} Crimson entrance roof gap is {(entranceY :: number) - crimson.floorY} studs`
		)
		local preflight = SubsurfaceCarver.ValidateLevel({
			revealLevel = crimson.revealLevel,
			caves = manifest.caves,
			raidRoutes = manifest.raidRoutes,
			pois = manifest.pois,
			sampler = finalSampler,
			supportingBandReady = true,
			limits = {
				ownedRegion = TerrainWriter.GetOwnedRegion(manifest.center),
				worldCenter = manifest.center,
				maximumRadiusStuds = WorldGeometry.GetRevealRadius(crimson.revealLevel),
				baseplateTopY = baseplateTopY,
				minimumBaseplateClearanceStuds = subsurface.MINIMUM_BASEPLATE_CLEARANCE_STUDS,
				minimumRoofThicknessStuds = subsurface.MINIMUM_ROOF_THICKNESS_STUDS,
				routeClearanceStuds = subsurface.RAID_ROUTE_CLEARANCE_STUDS,
				poiClearanceStuds = subsurface.POI_CLEARANCE_STUDS,
				maximumCavesPerLevel = subsurface.MAXIMUM_CAVES_PER_LEVEL,
				maximumOperationsPerCave = subsurface.MAXIMUM_OPERATIONS_PER_CAVE,
				maximumOperationsPerLevel = subsurface.MAXIMUM_OPERATIONS_PER_LEVEL,
			},
		})
		expect(preflight.caveCount == 1, `seed {seed} Crimson cave preflight count drifted`)
		expect(preflight.operationCount > 0, `seed {seed} Crimson cave preflight found no operations`)
		MapGenerationValidator.ValidateSampler(
			manifest,
			registry,
			TerrainHeightmap.new(manifest, false, nil, false),
			finalSampler,
			MAP.TESTS.REPRESENTATIVE_GRID_STEP_STUDS
		)
		task.wait()
	end

	return table.freeze({
		seedsTested = #seeds,
		expectationsChecked = expectationsChecked,
	})
end

function ChamberContentTests.Run(): TestReport
	return inTerrainMode(runTerrainChecks)
end

function ChamberContentTests.RunCrimsonRoofRegression(): CrimsonRoofRegressionReport
	return inTerrainMode(runCrimsonRoofRegressionTerrainChecks)
end

return table.freeze(ChamberContentTests)
