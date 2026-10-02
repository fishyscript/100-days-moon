--!strict

local Workspace = game:GetService("Workspace")
local MapGenerationTypes = require(script.Parent.MapGenerationTypes)

export type CaveCarveOperation = MapGenerationTypes.CaveCarveOperation
export type CaveManifestEntry = MapGenerationTypes.CaveManifestEntry
export type RaidRoutePoint = MapGenerationTypes.RaidRoutePoint
export type RaidRoute = MapGenerationTypes.RaidRoute
export type POIEntry = MapGenerationTypes.POIManifestEntry

export type SurfaceSampler = {
	GetSurfaceHeight: (self: SurfaceSampler, x: number, z: number) -> number?,
}

export type CarveLimits = {
	ownedRegion: Region3,
	worldCenter: Vector2?,
	maximumRadiusStuds: number?,
	baseplateTopY: number,
	minimumBaseplateClearanceStuds: number,
	minimumRoofThicknessStuds: number,
	routeClearanceStuds: number,
	poiClearanceStuds: number,
	maximumCavesPerLevel: number,
	maximumOperationsPerCave: number,
	maximumOperationsPerLevel: number,
}

export type CarveRequest = {
	revealLevel: number,
	caves: { CaveManifestEntry },
	raidRoutes: { RaidRoute },
	pois: { POIEntry },
	sampler: SurfaceSampler,
	supportingBandReady: boolean,
	limits: CarveLimits,
	terrain: Terrain?,
}

export type CaveTiming = {
	id: string,
	kind: string,
	operationCount: number,
	skippedAsAlreadyCarved: boolean,
	seconds: number,
}

export type CarveReport = {
	revealLevel: number,
	caveCount: number,
	carvedCaveCount: number,
	skippedCaveCount: number,
	operationCount: number,
	totalSeconds: number,
	caves: { CaveTiming },
}

export type PreflightReport = {
	revealLevel: number,
	caveCount: number,
	operationCount: number,
	totalSeconds: number,
}

type OperationBounds = {
	minimum: Vector3,
	maximum: Vector3,
	horizontalRadius: number,
}

local SubsurfaceCarver = {}

local EPSILON = 1e-4
local processedByTerrain: { [Terrain]: { [string]: string } } = {}

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function requireFinite(value: number, path: string)
	if not isFinite(value) then
		error(`[SubsurfaceCarver] {path} must be finite`, 3)
	end
end

local function requireNonnegative(value: number, path: string)
	requireFinite(value, path)
	if value < 0 then
		error(`[SubsurfaceCarver] {path} must be nonnegative`, 3)
	end
end

local function requirePositiveInteger(value: number, path: string)
	if not isFinite(value) or value < 1 or value % 1 ~= 0 then
		error(`[SubsurfaceCarver] {path} must be a positive integer`, 3)
	end
end

local function validateRouteMetadata(routes: { RaidRoute })
	local claimedIds: { [string]: boolean } = {}
	for routeIndex, route in routes do
		if route.id == "" or claimedIds[route.id] then
			error(`[SubsurfaceCarver] Raid route {routeIndex} has an empty or duplicate ID`, 3)
		end
		claimedIds[route.id] = true
		requireFinite(route.widthStuds, `raidRoutes[{routeIndex}].widthStuds`)
		if route.widthStuds <= 0 then
			error(`[SubsurfaceCarver] Raid route {route.id} widthStuds must be positive`, 3)
		elseif #route.points < 2 then
			error(`[SubsurfaceCarver] Raid route {route.id} must have at least two sampled points`, 3)
		end
		for pointIndex, point in route.points do
			requireFinite(point.x, `raidRoutes[{routeIndex}].points[{pointIndex}].x`)
			requireFinite(point.z, `raidRoutes[{routeIndex}].points[{pointIndex}].z`)
		end
	end
end

local function validatePOIMetadata(pois: { POIEntry })
	local claimedIds: { [string]: boolean } = {}
	for poiIndex, poi in pois do
		if poi.instanceId == "" or claimedIds[poi.instanceId] then
			error(`[SubsurfaceCarver] POI {poiIndex} has an empty or duplicate instance ID`, 3)
		elseif poi.poiId == "" then
			error(`[SubsurfaceCarver] POI {poi.instanceId} has an empty POI ID`, 3)
		elseif poi.formationId == "" then
			error(`[SubsurfaceCarver] POI {poi.instanceId} has an empty formation ID`, 3)
		elseif poi.caveId == "" then
			error(`[SubsurfaceCarver] POI {poi.instanceId} has an empty cave ID`, 3)
		end
		claimedIds[poi.instanceId] = true
		requirePositiveInteger(poi.revealLevel, `pois[{poiIndex}].revealLevel`)
		requireFinite(poi.x, `pois[{poiIndex}].x`)
		requireFinite(poi.z, `pois[{poiIndex}].z`)
		requireFinite(poi.footprintRadius, `pois[{poiIndex}].footprintRadius`)
		if poi.footprintRadius <= 0 then
			error(`[SubsurfaceCarver] POI {poi.instanceId} footprintRadius must be positive`, 3)
		end
	end
end

local function distanceToSegment(point: Vector2, first: Vector2, second: Vector2): number
	local segment = second - first
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - first).Magnitude
	end
	local progress = math.clamp((point - first):Dot(segment) / lengthSquared, 0, 1)
	return (point - (first + segment * progress)).Magnitude
end

local function validateCaveKind(cave: CaveManifestEntry): string
	if cave.kind == "ExcavationChamber" then
		return "AbandonedDrillSite"
	elseif cave.kind == "AlteredImpactChamber" then
		return "CrimsonImpactAnomaly"
	end
	error(
		`[SubsurfaceCarver] Cave {cave.id} has unsupported kind {cave.kind}; only drill-site and Crimson chambers may carve Terrain`,
		3
	)
end

local function getOperationMethod(operation: CaveCarveOperation): string
	if operation.kind == "FillBall" then
		return "FillBall"
	elseif operation.kind == "FillBlock" or operation.kind == "TunnelSegment" or operation.kind == "Chamber" then
		return "FillBlock"
	end
	error(`[SubsurfaceCarver] Unsupported carve operation kind {operation.kind}`, 3)
end

local function getOperationBounds(operation: CaveCarveOperation): OperationBounds
	local method = getOperationMethod(operation)
	local size = operation.size
	if
		not isFinite(size.X)
		or not isFinite(size.Y)
		or not isFinite(size.Z)
		or size.X <= 0
		or size.Y <= 0
		or size.Z <= 0
	then
		error("[SubsurfaceCarver] Carve operation size must be finite and positive on every axis", 3)
	end
	local center = Vector3.new(operation.x, operation.y, operation.z)
	if method == "FillBall" then
		local largest = math.max(size.X, size.Y, size.Z)
		local smallest = math.min(size.X, size.Y, size.Z)
		if largest - smallest > 0.1 then
			error("[SubsurfaceCarver] FillBall operation size must be isotropic and encode its diameter", 3)
		end
		local radius = largest * 0.5
		local extent = Vector3.one * radius
		return {
			minimum = center - extent,
			maximum = center + extent,
			horizontalRadius = radius,
		}
	end

	local half = size * 0.5
	local cosine = math.abs(math.cos(operation.yawRadians))
	local sine = math.abs(math.sin(operation.yawRadians))
	local horizontalX = half.X * cosine + half.Z * sine
	local horizontalZ = half.X * sine + half.Z * cosine
	local extent = Vector3.new(horizontalX, half.Y, horizontalZ)
	return {
		minimum = center - extent,
		maximum = center + extent,
		horizontalRadius = Vector2.new(horizontalX, horizontalZ).Magnitude,
	}
end

local function containsBounds(region: Region3, bounds: OperationBounds): boolean
	local half = region.Size * 0.5
	local minimum = region.CFrame.Position - half
	local maximum = region.CFrame.Position + half
	return bounds.minimum.X >= minimum.X - EPSILON
		and bounds.minimum.Y >= minimum.Y - EPSILON
		and bounds.minimum.Z >= minimum.Z - EPSILON
		and bounds.maximum.X <= maximum.X + EPSILON
		and bounds.maximum.Y <= maximum.Y + EPSILON
		and bounds.maximum.Z <= maximum.Z + EPSILON
end

local function operationContainsEntrance(
	cave: CaveManifestEntry,
	operation: CaveCarveOperation,
	bounds: OperationBounds
): boolean
	local entrance = Vector2.new(cave.entranceX, cave.entranceZ)
	local center = Vector2.new(operation.x, operation.z)
	return (entrance - center).Magnitude <= bounds.horizontalRadius + 2
end

local function sampleMinimumRoofSurface(
	sampler: SurfaceSampler,
	operation: CaveCarveOperation,
	bounds: OperationBounds,
	caveId: string
): number
	local halfX = (bounds.maximum.X - bounds.minimum.X) * 0.5
	local halfZ = (bounds.maximum.Z - bounds.minimum.Z) * 0.5
	local samples = {
		Vector2.new(operation.x, operation.z),
		Vector2.new(operation.x - halfX * 0.55, operation.z),
		Vector2.new(operation.x + halfX * 0.55, operation.z),
		Vector2.new(operation.x, operation.z - halfZ * 0.55),
		Vector2.new(operation.x, operation.z + halfZ * 0.55),
	}
	local minimumSurface = math.huge
	for _, point in samples do
		local surface = sampler:GetSurfaceHeight(point.X, point.Y)
		if surface == nil then
			error(`[SubsurfaceCarver] Cave {caveId} carve volume extends beyond sampled Terrain`, 3)
		end
		minimumSurface = math.min(minimumSurface, surface)
	end
	return minimumSurface
end

local function validateRoutes(
	cave: CaveManifestEntry,
	operation: CaveCarveOperation,
	bounds: OperationBounds,
	request: CarveRequest
)
	local center = Vector2.new(operation.x, operation.z)
	for _, route in request.raidRoutes do
		if #route.points < 2 then
			error(`[SubsurfaceCarver] Raid route {route.id} must have at least two sampled points`, 3)
		end
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			local clearance = bounds.horizontalRadius + route.widthStuds * 0.5 + request.limits.routeClearanceStuds
			if
				distanceToSegment(center, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
				< clearance
			then
				error(
					`[SubsurfaceCarver] Cave {cave.id} overlaps protected raid route {route.id} at segment {index}`,
					3
				)
			end
		end
	end
end

local function resolveHostPOI(cave: CaveManifestEntry, request: CarveRequest): POIEntry
	local expectedPOIId = validateCaveKind(cave)
	local host: POIEntry? = nil
	for _, poi in request.pois do
		if poi.caveId == cave.id then
			if host ~= nil then
				error(`[SubsurfaceCarver] Cave {cave.id} is claimed by multiple POIs`, 3)
			end
			host = poi
		end
	end
	if host == nil then
		error(`[SubsurfaceCarver] Cave {cave.id} has no hosting POI metadata`, 3)
	elseif host.poiId ~= expectedPOIId then
		error(`[SubsurfaceCarver] Cave {cave.id} must be hosted by {expectedPOIId}, got {host.poiId}`, 3)
	elseif host.formationId ~= cave.formationId then
		error(`[SubsurfaceCarver] Cave {cave.id} and host POI {host.instanceId} must share a formation`, 3)
	elseif host.revealLevel ~= cave.revealLevel then
		error(`[SubsurfaceCarver] Cave {cave.id} and host POI {host.instanceId} must share a reveal level`, 3)
	end
	return host
end

local function validatePOIs(
	cave: CaveManifestEntry,
	operation: CaveCarveOperation,
	bounds: OperationBounds,
	host: POIEntry,
	request: CarveRequest
)
	local center = Vector2.new(operation.x, operation.z)
	for _, poi in request.pois do
		if poi ~= host then
			local clearance = bounds.horizontalRadius + poi.footprintRadius + request.limits.poiClearanceStuds
			if (center - Vector2.new(poi.x, poi.z)).Magnitude < clearance then
				error(`[SubsurfaceCarver] Cave {cave.id} intersects unrelated POI {poi.instanceId}`, 3)
			end
		end
	end
end

local function validateCave(cave: CaveManifestEntry, request: CarveRequest)
	validateCaveKind(cave)
	if cave.id == "" or cave.formationId == "" or cave.sectorId == "" then
		error("[SubsurfaceCarver] Cave IDs, formation IDs, and sector IDs must not be empty", 3)
	elseif cave.navigationValidated ~= true then
		error(`[SubsurfaceCarver] Cave {cave.id} navigation metadata was not validated`, 3)
	elseif #cave.resourceSocketIds < 1 or #cave.resourceSockets ~= #cave.resourceSocketIds then
		error(`[SubsurfaceCarver] Cave {cave.id} must publish at least one resource socket ID`, 3)
	elseif #cave.operations < 1 or #cave.operations > request.limits.maximumOperationsPerCave then
		error(
			`[SubsurfaceCarver] Cave {cave.id} operation count {#cave.operations} is outside the configured 1-{request.limits.maximumOperationsPerCave} range`,
			3
		)
	end
	requireFinite(cave.entranceX, `{cave.id}.entranceX`)
	requireFinite(cave.entranceZ, `{cave.id}.entranceZ`)
	requireFinite(cave.entranceYawRadians, `{cave.id}.entranceYawRadians`)
	requireFinite(cave.floorY, `{cave.id}.floorY`)

	local claimedSocketIds: { [string]: boolean } = {}
	for index, socketId in cave.resourceSocketIds do
		if socketId == "" or claimedSocketIds[socketId] then
			error(`[SubsurfaceCarver] Cave {cave.id} has an empty or duplicate resource socket ID`, 3)
		end
		if cave.resourceSockets[index] == nil or cave.resourceSockets[index].id ~= socketId then
			error(`[SubsurfaceCarver] Cave {cave.id} socket IDs do not mirror embedded sockets`, 3)
		end
		claimedSocketIds[socketId] = true
	end

	local host = resolveHostPOI(cave, request)
	local hasEntranceOperation = false
	for operationIndex, operation in cave.operations do
		requireFinite(operation.x, `{cave.id}.operations[{operationIndex}].x`)
		requireFinite(operation.y, `{cave.id}.operations[{operationIndex}].y`)
		requireFinite(operation.z, `{cave.id}.operations[{operationIndex}].z`)
		requireFinite(operation.yawRadians, `{cave.id}.operations[{operationIndex}].yawRadians`)
		local bounds = getOperationBounds(operation)
		if not containsBounds(request.limits.ownedRegion, bounds) then
			error(`[SubsurfaceCarver] Cave {cave.id} operation {operationIndex} leaves the owned Terrain bounds`, 3)
		elseif bounds.minimum.Y < request.limits.baseplateTopY + request.limits.minimumBaseplateClearanceStuds then
			error(`[SubsurfaceCarver] Cave {cave.id} operation {operationIndex} violates Baseplate clearance`, 3)
		end
		local worldCenter = request.limits.worldCenter
		local maximumRadius = request.limits.maximumRadiusStuds
		if worldCenter ~= nil and maximumRadius ~= nil then
			for _, corner in
				{
					Vector2.new(bounds.minimum.X, bounds.minimum.Z),
					Vector2.new(bounds.minimum.X, bounds.maximum.Z),
					Vector2.new(bounds.maximum.X, bounds.minimum.Z),
					Vector2.new(bounds.maximum.X, bounds.maximum.Z),
				}
			do
				if (corner - worldCenter).Magnitude > maximumRadius + EPSILON then
					error(
						`[SubsurfaceCarver] Cave {cave.id} operation {operationIndex} leaves reveal level {request.revealLevel}`,
						3
					)
				end
			end
		end

		local isEntrance = operation.kind == "TunnelSegment" and operationContainsEntrance(cave, operation, bounds)
		local isIntentionalOpenCrimsonChamber = cave.kind == "AlteredImpactChamber" and operation.kind == "Chamber"
		if isEntrance then
			hasEntranceOperation = true
		elseif not isIntentionalOpenCrimsonChamber then
			local minimumSurface = sampleMinimumRoofSurface(request.sampler, operation, bounds, cave.id)
			local roofThickness = minimumSurface - bounds.maximum.Y
			if roofThickness < request.limits.minimumRoofThicknessStuds then
				error(
					`[SubsurfaceCarver] Cave {cave.id} operation {operationIndex} roof is {string.format(
						"%.2f",
						roofThickness
					)} studs; minimum is {request.limits.minimumRoofThicknessStuds}`,
					3
				)
			end
		end
		validateRoutes(cave, operation, bounds, request)
		validatePOIs(cave, operation, bounds, host, request)
	end
	if not hasEntranceOperation then
		error(`[SubsurfaceCarver] Cave {cave.id} has no carve volume connected to its entrance`, 3)
	end
end

local function caveFingerprint(cave: CaveManifestEntry): string
	local tokens = {
		cave.id,
		cave.kind,
		cave.formationId,
		tostring(cave.revealLevel),
		cave.sectorId,
		string.format("%.4f", cave.entranceX),
		string.format("%.4f", cave.entranceZ),
		string.format("%.4f", cave.entranceYawRadians),
		string.format("%.4f", cave.floorY),
		tostring(cave.navigationValidated),
	}
	for _, socketId in cave.resourceSocketIds do
		table.insert(tokens, `socket:{socketId}`)
	end
	for _, socket in cave.resourceSockets do
		table.insert(
			tokens,
			string.format(
				"resource:%s:%s:%s:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f",
				socket.id,
				socket.resourceType,
				socket.habitat,
				socket.position.X,
				socket.position.Y,
				socket.position.Z,
				socket.normal.X,
				socket.normal.Y,
				socket.normal.Z,
				socket.standingPosition.X,
				socket.standingPosition.Y,
				socket.standingPosition.Z,
				socket.yawRadians,
				socket.standingRadiusStuds
			)
		)
	end
	for _, operation in cave.operations do
		table.insert(
			tokens,
			string.format(
				"%s:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f:%.4f",
				operation.kind,
				operation.x,
				operation.y,
				operation.z,
				operation.yawRadians,
				operation.size.X,
				operation.size.Y,
				operation.size.Z
			)
		)
	end
	return table.concat(tokens, "|")
end

local function applyOperation(terrain: Terrain, operation: CaveCarveOperation)
	local method = getOperationMethod(operation)
	local center = Vector3.new(operation.x, operation.y, operation.z)
	if method == "FillBall" then
		terrain:FillBall(center, operation.size.X * 0.5, Enum.Material.Air)
	else
		local cframe = CFrame.new(center) * CFrame.Angles(0, operation.yawRadians, 0)
		terrain:FillBlock(cframe, operation.size, Enum.Material.Air)
	end
end

local function validateLimits(request: CarveRequest)
	if request.supportingBandReady ~= true then
		error("[SubsurfaceCarver] Supporting Terrain band must be ready before carving", 3)
	end
	requirePositiveInteger(request.revealLevel, "revealLevel")
	requireFinite(request.limits.baseplateTopY, "limits.baseplateTopY")
	if (request.limits.worldCenter == nil) ~= (request.limits.maximumRadiusStuds == nil) then
		error("[SubsurfaceCarver] worldCenter and maximumRadiusStuds must be provided together", 3)
	end
	if request.limits.maximumRadiusStuds ~= nil then
		requireNonnegative(request.limits.maximumRadiusStuds, "limits.maximumRadiusStuds")
	end
	requireNonnegative(request.limits.minimumBaseplateClearanceStuds, "limits.minimumBaseplateClearanceStuds")
	requireNonnegative(request.limits.minimumRoofThicknessStuds, "limits.minimumRoofThicknessStuds")
	requireNonnegative(request.limits.routeClearanceStuds, "limits.routeClearanceStuds")
	requireNonnegative(request.limits.poiClearanceStuds, "limits.poiClearanceStuds")
	requirePositiveInteger(request.limits.maximumCavesPerLevel, "limits.maximumCavesPerLevel")
	requirePositiveInteger(request.limits.maximumOperationsPerCave, "limits.maximumOperationsPerCave")
	requirePositiveInteger(request.limits.maximumOperationsPerLevel, "limits.maximumOperationsPerLevel")
end

local function selectAndValidateLevel(request: CarveRequest): ({ CaveManifestEntry }, number)
	validateLimits(request)
	validateRouteMetadata(request.raidRoutes)
	validatePOIMetadata(request.pois)
	local selected: { CaveManifestEntry } = {}
	local claimedIds: { [string]: boolean } = {}
	local totalOperationCount = 0
	for caveIndex, cave in request.caves do
		if cave.id == "" or claimedIds[cave.id] then
			error(`[SubsurfaceCarver] Duplicate cave ID {cave.id}`, 2)
		end
		claimedIds[cave.id] = true
		requirePositiveInteger(cave.revealLevel, `caves[{caveIndex}].revealLevel`)
		validateCaveKind(cave)
		if cave.revealLevel == request.revealLevel then
			table.insert(selected, cave)
			totalOperationCount += #cave.operations
		end
	end
	if #selected > request.limits.maximumCavesPerLevel then
		error(
			`[SubsurfaceCarver] Reveal level {request.revealLevel} has {#selected} caves; maximum is {request.limits.maximumCavesPerLevel}`,
			2
		)
	elseif totalOperationCount > request.limits.maximumOperationsPerLevel then
		error(
			`[SubsurfaceCarver] Reveal level {request.revealLevel} has {totalOperationCount} operations; maximum is {request.limits.maximumOperationsPerLevel}`,
			2
		)
	end
	table.sort(selected, function(first, second)
		return first.id < second.id
	end)

	-- Validation completes for the entire level before the first Terrain write.
	for _, cave in selected do
		validateCave(cave, request)
	end
	return selected, totalOperationCount
end

function SubsurfaceCarver.ValidateLevel(request: CarveRequest): PreflightReport
	local startedAt = os.clock()
	local selected, totalOperationCount = selectAndValidateLevel(request)
	return table.freeze({
		revealLevel = request.revealLevel,
		caveCount = #selected,
		operationCount = totalOperationCount,
		totalSeconds = os.clock() - startedAt,
	})
end

function SubsurfaceCarver.CarveLevel(request: CarveRequest): CarveReport
	local startedAt = os.clock()
	local selected = selectAndValidateLevel(request)
	local terrain = request.terrain or Workspace.Terrain

	local processed = processedByTerrain[terrain]
	if processed == nil then
		processed = {}
		processedByTerrain[terrain] = processed
	end
	local timings: { CaveTiming } = {}
	local carvedCaveCount = 0
	local skippedCaveCount = 0
	local appliedOperationCount = 0
	for _, cave in selected do
		local caveStartedAt = os.clock()
		local fingerprint = caveFingerprint(cave)
		local priorFingerprint = processed[cave.id]
		if priorFingerprint ~= nil then
			if priorFingerprint ~= fingerprint then
				error(`[SubsurfaceCarver] Cave ID {cave.id} was already carved with different metadata`, 2)
			end
			skippedCaveCount += 1
			table.insert(timings, {
				id = cave.id,
				kind = cave.kind,
				operationCount = 0,
				skippedAsAlreadyCarved = true,
				seconds = os.clock() - caveStartedAt,
			})
			continue
		end

		for _, operation in cave.operations do
			applyOperation(terrain, operation)
			appliedOperationCount += 1
		end
		processed[cave.id] = fingerprint
		carvedCaveCount += 1
		table.insert(timings, {
			id = cave.id,
			kind = cave.kind,
			operationCount = #cave.operations,
			skippedAsAlreadyCarved = false,
			seconds = os.clock() - caveStartedAt,
		})
	end

	return {
		revealLevel = request.revealLevel,
		caveCount = #selected,
		carvedCaveCount = carvedCaveCount,
		skippedCaveCount = skippedCaveCount,
		operationCount = appliedOperationCount,
		totalSeconds = os.clock() - startedAt,
		caves = timings,
	}
end

return table.freeze(SubsurfaceCarver)
