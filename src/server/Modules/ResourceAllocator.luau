--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RegionCatalog = require(ReplicatedStorage.Shared.Config.RegionCatalog)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local Types = require(script.Parent.MapGenerationTypes)

export type SocketCandidate = Types.FormationSocket
export type ResourceEntry = Types.ResourceEntry
export type ResourceDemandSummary = Types.ResourceDemandSummary

export type SurfaceSample = {
	slopeDegrees: number,
	standingRadiusStuds: number,
	accessible: boolean?,
}

export type ResourceRole = "Material" | "FuelReserve" | "Bonus" | "Opening"

export type SocketLayoutOptions = {
	center: Vector2,
	raidRoutes: { Types.RaidRoute }?,
	pois: { Types.POIManifestEntry }?,
	sampleSurface: ((number, number) -> SurfaceSample?)?,
	campClearanceStuds: number?,
	raidRouteClearanceStuds: number?,
	poiClearanceStuds: number?,
}

export type AllocationOptions = {
	worldSeed: number,
	partySize: number,
	center: Vector2,
	gameConfigLike: any?,
	demandModel: ResourceDemandSummary?,
	formations: { Types.FormationEntry }?,
	socketCandidates: { SocketCandidate }?,
	raidRoutes: { Types.RaidRoute }?,
	pois: { Types.POIManifestEntry }?,
	sampleSurface: ((number, number) -> SurfaceSample?)?,
	fuelRawPerYieldUnit: { [string]: number }?,
	campClearanceStuds: number?,
	raidRouteClearanceStuds: number?,
	poiClearanceStuds: number?,
	minimumDepositSpacingStuds: number?,
	maximumGuaranteedRadiusByLevel: { [number]: number }?,
	resourceRolesById: { [string]: ResourceRole }?,
}

export type ValidationIssue = {
	code: string,
	message: string,
	resourceType: string?,
	entryId: string?,
}

export type AllocationReport = {
	digest: string,
	depositCount: number,
	guaranteedDepositCount: number,
	bonusDepositCount: number,
	totalYieldUnits: number,
	guaranteedYieldUnits: number,
	bonusYieldUnits: number,
	guaranteedRatio: number,
	fuelRawYield: number,
	countByResource: { [string]: number },
	yieldByResource: { [string]: number },
	guaranteedYieldByResource: { [string]: number },
	bonusYieldByResource: { [string]: number },
	yieldByRevealLevel: { [number]: number },
	guaranteedYieldBySector: { [string]: { [string]: number } },
	maximumGuaranteedSectorShareByResource: { [string]: number },
}

export type ValidationReport = {
	valid: boolean,
	softlockFree: boolean,
	issues: { ValidationIssue },
	report: AllocationReport,
}

export type AchievedGuarantees = {
	guaranteedYieldByResource: { [string]: number },
	bonusYieldByResource: { [string]: number },
	materialReservedYieldByResource: { [string]: number },
	fuelRawYield: number,
	targetFuelRawYield: number,
}

export type AllocationResult = {
	resources: { ResourceEntry },
	demand: ResourceDemandSummary,
	achievedGuarantees: AchievedGuarantees,
	resourceRolesById: { [string]: ResourceRole },
	socketIdsByResourceId: { [string]: string },
	rejectedSocketCount: number,
	report: AllocationReport,
	validation: ValidationReport,
}

type ResourceDefinition = {
	id: string,
	category: string,
	firstReliableLevel: number,
	primaryHabitats: { string },
	secondaryHabitats: { string },
}

type RankedSocket = {
	socket: SocketCandidate,
	rank: number,
}

type UnitPlan = {
	sockets: { SocketCandidate },
	units: { number },
	complete: boolean,
}

type BonusChoice = {
	resourceType: string,
	socket: SocketCandidate,
	units: number,
	rank: number,
}

type ResourcePriority = {
	resourceType: string,
	catalogIndex: number,
	minimumRequiredCandidateCount: number,
	totalCandidateCount: number,
}

type RevealPosition = {
	revealLevel: number,
	x: number,
	z: number,
}

local ResourceAllocator = {}

local DEFINITIONS: { [string]: ResourceDefinition } = ResourceCatalog.DEFINITIONS :: any
local RESOURCE_ORDER: { string } = ResourceCatalog.ORDER :: any
local ALLOCATION: any = ResourceCatalog.ALLOCATION
local ACCESSIBILITY: any = ResourceCatalog.ACCESSIBILITY
local CRIMSONITE: any = ResourceCatalog.CRIMSONITE
local CONTENT_FLOORS: { [string]: number } = ResourceCatalog.NON_ECONOMIC_CONTENT_FLOORS :: any
local BONUS_COUNTS: { [number]: number } = ResourceCatalog.BONUS_DEPOSIT_COUNT_BY_LEVEL :: any
local DEPOSIT_CLASSES: { [string]: any } = ResourceCatalog.DEPOSIT_CLASSES :: any
local REGIONS: any = RegionCatalog
local STREAM_GUARANTEED = "ResourceAllocator:Guaranteed"
local STREAM_FUEL = "ResourceAllocator:FuelReserve"
local STREAM_BONUS = "ResourceAllocator:Bonus"
local STREAM_OPENING = "ResourceAllocator:OpeningCoal"
local EPSILON = 1e-6

local CONTINUATION_LEVELS_BY_RESOURCE: { [string]: { number } } = {}
for revealLevel = 2, 5 do
	local regionId = REGIONS.BY_LEVEL[revealLevel]
	local regionDefinition = REGIONS.DEFINITIONS[regionId]
	for _, resourceType in regionDefinition.continuingResources do
		local levels = CONTINUATION_LEVELS_BY_RESOURCE[resourceType]
		if levels == nil then
			levels = {}
			CONTINUATION_LEVELS_BY_RESOURCE[resourceType] = levels
		end
		table.insert(levels, revealLevel)
	end
end
for _, levels in CONTINUATION_LEVELS_BY_RESOURCE do
	table.freeze(levels)
end
table.freeze(CONTINUATION_LEVELS_BY_RESOURCE)

local EMPTY_CONTINUATION_LEVELS: { number } = table.freeze({})

local function getContinuationLevels(resourceType: string): { number }
	return CONTINUATION_LEVELS_BY_RESOURCE[resourceType] or EMPTY_CONTINUATION_LEVELS
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectFinite(value: any, label: string): number
	if type(value) ~= "number" or not isFinite(value) then
		error(`[ResourceAllocator] {label} must be finite`, 3)
	end
	return value
end

local function expectNonnegative(value: any, label: string): number
	local numberValue = expectFinite(value, label)
	if numberValue < 0 then
		error(`[ResourceAllocator] {label} must be nonnegative`, 3)
	end
	return numberValue
end

local function copyNumberMap(source: { [string]: number }): { [string]: number }
	local result: { [string]: number } = {}
	for key, value in source do
		result[key] = value
	end
	return result
end

local function freezeNumberMap(source: { [string]: number }): { [string]: number }
	return table.freeze(copyNumberMap(source))
end

local function partySizeTier(partySize: number): string
	if partySize == 1 then
		return "Solo"
	elseif partySize <= 3 then
		return "SmallCrew"
	elseif partySize < ALLOCATION.MAX_PARTY_SIZE then
		return "LargeCrew"
	end
	return "FullCrew"
end

local function validatePartySize(partySize: number)
	if not isFinite(partySize) or partySize % 1 ~= 0 or partySize < 1 or partySize > ALLOCATION.MAX_PARTY_SIZE then
		error(`[ResourceAllocator] partySize must be an integer from 1 through {ALLOCATION.MAX_PARTY_SIZE}`, 3)
	end
end

local function getRecipeDemand(gameConfigLike: any): { [string]: number }
	local demand: { [string]: number } = {}
	local crafting = gameConfigLike.CRAFTING
	local recipes = if type(crafting) == "table" then crafting.RECIPES else nil
	if type(recipes) ~= "table" then
		error("[ResourceAllocator] gameConfigLike.CRAFTING.RECIPES is required", 3)
	end
	for recipeId, recipe in recipes do
		if type(recipe) ~= "table" or type(recipe.costs) ~= "table" then
			error(`[ResourceAllocator] Recipe {tostring(recipeId)} has invalid costs`, 3)
		end
		for resourceType, rawAmount in recipe.costs do
			local amount = expectNonnegative(rawAmount, `recipe {tostring(recipeId)} cost {tostring(resourceType)}`)
			if amount % 1 ~= 0 then
				error(`[ResourceAllocator] Recipe {tostring(recipeId)} costs must be integers`, 3)
			end
			demand[resourceType] = (demand[resourceType] or 0) + amount
		end
	end
	return demand
end

local function getSharedMaterialCosts(gameConfigLike: any): { [string]: number }
	local result: { [string]: number } = {}
	local allocationConfig = gameConfigLike.RESOURCE_ALLOCATION
	local sharedCosts = if type(allocationConfig) == "table" then allocationConfig.SHARED_MATERIAL_COSTS else nil
	if type(sharedCosts) ~= "table" then
		return result
	end
	for resourceType, rawAmount in sharedCosts do
		result[resourceType] = expectNonnegative(rawAmount, `shared material cost {tostring(resourceType)}`)
	end
	return result
end

local function getSharedFuelDemand(gameConfigLike: any): number
	local generator = gameConfigLike.GENERATOR
	local run = gameConfigLike.RUN
	if type(generator) ~= "table" or type(generator.LEVELS) ~= "table" then
		error("[ResourceAllocator] gameConfigLike.GENERATOR.LEVELS is required", 3)
	end
	if type(run) ~= "table" then
		error("[ResourceAllocator] gameConfigLike.RUN is required", 3)
	end
	local maximumPercent = expectFinite(generator.MAX_FUEL_PERCENT or 100, "GENERATOR.MAX_FUEL_PERCENT")
	local levelUpPercent = expectFinite(generator.LEVEL_UP_FUEL_PERCENT or 0, "GENERATOR.LEVEL_UP_FUEL_PERCENT")
	local dayLength = expectNonnegative(run.DAY_LENGTH_SECONDS, "RUN.DAY_LENGTH_SECONDS")
	if maximumPercent <= 0 or levelUpPercent < 0 or levelUpPercent > maximumPercent then
		error("[ResourceAllocator] Generator level-up fuel percentages are invalid", 3)
	end

	local total = 0
	for level = 1, #generator.LEVELS do
		local levelConfig = generator.LEVELS[level]
		if type(levelConfig) ~= "table" then
			error(`[ResourceAllocator] Missing generator level {level}`, 3)
		end
		local requirement = expectNonnegative(levelConfig.fuelRequirement, `GENERATOR.LEVELS[{level}].fuelRequirement`)
		local drainPercent =
			expectNonnegative(levelConfig.drainPercentPerSecond, `GENERATOR.LEVELS[{level}].drainPercentPerSecond`)
		if requirement > 0 then
			-- Startup is supplied by authored emergency cells. Each active level starts
			-- at LEVEL_UP_FUEL_PERCENT, so only the remaining fill belongs to mining.
			total += requirement * (maximumPercent - levelUpPercent) / maximumPercent
			total += requirement * drainPercent / maximumPercent * dayLength
		end
	end
	return math.ceil(total - EPSILON)
end

function ResourceAllocator.BuildDemandModel(gameConfigLike: any, partySize: number): ResourceDemandSummary
	validatePartySize(partySize)
	if type(gameConfigLike) ~= "table" then
		error("[ResourceAllocator] gameConfigLike must be a table", 2)
	end

	local perPlayerRecipeDemand = getRecipeDemand(gameConfigLike)
	local sharedMaterialCosts = getSharedMaterialCosts(gameConfigLike)
	local guaranteedYieldByResource: { [string]: number } = {}
	local bonusYieldByResource: { [string]: number } = {}
	for _, resourceType in RESOURCE_ORDER do
		local mandatory = (perPlayerRecipeDemand[resourceType] or 0) * partySize
			+ (sharedMaterialCosts[resourceType] or 0)
		local safeMandatory = math.ceil(mandatory * ALLOCATION.DEMAND_SAFETY_MULTIPLIER - EPSILON)
		local guaranteed = math.max(CONTENT_FLOORS[resourceType] or 0, safeMandatory)
		guaranteedYieldByResource[resourceType] = guaranteed
		bonusYieldByResource[resourceType] =
			math.ceil(guaranteed * ALLOCATION.BONUS_RATIO / ALLOCATION.GUARANTEED_RATIO - EPSILON)
	end

	local sharedFuelRawDemand = getSharedFuelDemand(gameConfigLike)
	local demand: ResourceDemandSummary = {
		partySize = partySize,
		partySizeTier = partySizeTier(partySize),
		sharedFuelRawDemand = sharedFuelRawDemand,
		targetFuelRawYield = math.ceil(sharedFuelRawDemand * ALLOCATION.DEMAND_SAFETY_MULTIPLIER - EPSILON),
		perPlayerRecipeDemand = freezeNumberMap(perPlayerRecipeDemand),
		guaranteedYieldByResource = freezeNumberMap(guaranteedYieldByResource),
		bonusYieldByResource = freezeNumberMap(bonusYieldByResource),
	}
	return table.freeze(demand)
end

local function resolveDemand(options: AllocationOptions): ResourceDemandSummary
	if options.demandModel ~= nil then
		if options.demandModel.partySize ~= options.partySize then
			error("[ResourceAllocator] demandModel.partySize does not match options.partySize", 3)
		end
		return options.demandModel
	end
	if options.gameConfigLike == nil then
		error("[ResourceAllocator] Allocate requires gameConfigLike or demandModel", 3)
	end
	return ResourceAllocator.BuildDemandModel(options.gameConfigLike, options.partySize)
end

local function resolveFuelRawPerYieldUnit(options: AllocationOptions): { [string]: number }
	if options.fuelRawPerYieldUnit ~= nil then
		local supplied: { [string]: number } = {}
		for resourceType, rawValue in options.fuelRawPerYieldUnit do
			supplied[resourceType] = expectNonnegative(rawValue, `fuelRawPerYieldUnit.{resourceType}`)
		end
		return supplied
	end

	local gameConfigLike = options.gameConfigLike
	local mining = if type(gameConfigLike) == "table" then gameConfigLike.MINING else nil
	if type(mining) ~= "table" or type(mining.RESOURCES) ~= "table" then
		error("[ResourceAllocator] fuelRawPerYieldUnit or gameConfigLike.MINING resource fuel data is required", 3)
	end
	local rewards = mining.REWARDS
	local baseValues = mining.FUEL_BASE_VALUES
	local smallReward = if type(rewards) == "table" then rewards.Small else nil
	if
		type(baseValues) ~= "table"
		or type(smallReward) ~= "table"
		or type(smallReward.chunkCountByInitialSize) ~= "table"
	then
		error("[ResourceAllocator] MINING small-node reward data is required", 3)
	end
	local fragmentRaw = expectNonnegative(baseValues.Fragment, "MINING.FUEL_BASE_VALUES.Fragment")
	local chunkRaw = expectNonnegative(baseValues.Chunk, "MINING.FUEL_BASE_VALUES.Chunk")
	local fragmentCount = expectNonnegative(smallReward.fragmentCount or 0, "MINING.REWARDS.Small.fragmentCount")
	local chunkCount = expectNonnegative(
		smallReward.chunkCountByInitialSize.Small or 0,
		"MINING.REWARDS.Small.chunkCountByInitialSize.Small"
	)
	local minimumNodeRaw = fragmentCount * fragmentRaw + chunkCount * chunkRaw
	if minimumNodeRaw <= 0 then
		error("[ResourceAllocator] MINING small-node raw fuel yield must be positive", 3)
	end

	local result: { [string]: number } = {}
	for _, resourceType in RESOURCE_ORDER do
		local resource = mining.RESOURCES[resourceType]
		if type(resource) == "table" then
			local multiplier =
				expectNonnegative(resource.fuelMultiplier or 0, `MINING.RESOURCES.{resourceType}.fuelMultiplier`)
			result[resourceType] = minimumNodeRaw * multiplier
		end
	end
	return result
end

local function allowedHabitat(resourceType: string, habitat: string): boolean
	local definition = DEFINITIONS[resourceType]
	if definition == nil then
		return false
	end
	for _, candidate in definition.primaryHabitats do
		if habitat == candidate then
			return true
		end
	end
	for _, candidate in definition.secondaryHabitats do
		if habitat == candidate then
			return true
		end
	end
	return false
end

local function socketSupportsResource(socket: SocketCandidate, resourceType: string): boolean
	return allowedHabitat(resourceType, socket.habitat)
		and (socket.targetResourceType == nil or socket.targetResourceType == resourceType)
end

local function validateMaximumGuaranteedRadii(options: AllocationOptions)
	local radii = options.maximumGuaranteedRadiusByLevel
	if radii == nil then
		return
	end
	for revealLevel, radius in radii do
		if type(revealLevel) ~= "number" or revealLevel % 1 ~= 0 or revealLevel < 1 or revealLevel > 5 then
			error("[ResourceAllocator] maximumGuaranteedRadiusByLevel keys must be reveal levels 1 through 5", 3)
		end
		expectNonnegative(radius, `maximumGuaranteedRadiusByLevel[{revealLevel}]`)
	end
end

local function withinGuaranteedRadius(socket: RevealPosition, options: AllocationOptions): boolean
	local radii = options.maximumGuaranteedRadiusByLevel
	local maximumRadius = if radii == nil then nil else radii[socket.revealLevel]
	if maximumRadius == nil then
		return true
	end
	return (Vector2.new(socket.x, socket.z) - options.center).Magnitude <= maximumRadius + EPSILON
end

local function openingSupplyConfig(options: AllocationOptions): any?
	local config = options.gameConfigLike
	return if type(config) == "table" and type(config.BRACELET_ONBOARDING) == "table"
		then config.BRACELET_ONBOARDING
		else nil
end

local function pointSegmentDistance(point: Vector2, startPoint: Vector2, endPoint: Vector2): number
	local segment = endPoint - startPoint
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - startPoint).Magnitude
	end
	local alpha = math.clamp((point - startPoint):Dot(segment) / lengthSquared, 0, 1)
	return (point - (startPoint + segment * alpha)).Magnitude
end

local function blockedByRaidRoute(socket: SocketCandidate, options: SocketLayoutOptions): boolean
	local routes = options.raidRoutes
	if routes == nil then
		return false
	end
	local extraClearance = options.raidRouteClearanceStuds or ACCESSIBILITY.RAID_ROUTE_CLEARANCE_STUDS
	local point = Vector2.new(socket.x, socket.z)
	for _, route in routes do
		local routeClearance = route.widthStuds * 0.5 + extraClearance
		for index = 2, #route.points do
			local previous = route.points[index - 1]
			local current = route.points[index]
			if
				pointSegmentDistance(point, Vector2.new(previous.x, previous.z), Vector2.new(current.x, current.z))
				< routeClearance
			then
				return true
			end
		end
	end
	return false
end

local function blockedByPOI(socket: SocketCandidate, options: SocketLayoutOptions): boolean
	local pois = options.pois
	if pois == nil then
		return false
	end
	local extraClearance = options.poiClearanceStuds or ACCESSIBILITY.POI_CLEARANCE_STUDS
	local point = Vector2.new(socket.x, socket.z)
	for _, poi in pois do
		if (point - Vector2.new(poi.x, poi.z)).Magnitude < poi.footprintRadius + extraClearance then
			return true
		end
	end
	return false
end

local function normalizeSocket(rawSocket: SocketCandidate, options: SocketLayoutOptions): SocketCandidate?
	if
		type(rawSocket.id) ~= "string"
		or rawSocket.id == ""
		or type(rawSocket.formationId) ~= "string"
		or rawSocket.formationId == ""
		or type(rawSocket.habitat) ~= "string"
		or rawSocket.habitat == ""
		or type(rawSocket.sectorId) ~= "string"
		or rawSocket.sectorId == ""
		or not isFinite(rawSocket.revealLevel)
		or rawSocket.revealLevel % 1 ~= 0
		or rawSocket.revealLevel < 1
		or rawSocket.revealLevel > 5
		or not isFinite(rawSocket.x)
		or not isFinite(rawSocket.z)
		or not isFinite(rawSocket.yawRadians)
		or not isFinite(rawSocket.slopeDegrees)
		or not isFinite(rawSocket.standingRadiusStuds)
		or (
			rawSocket.targetResourceType ~= nil
			and (type(rawSocket.targetResourceType) ~= "string" or DEFINITIONS[rawSocket.targetResourceType] == nil)
		)
	then
		return nil
	end

	local slope = rawSocket.slopeDegrees
	local standingRadius = rawSocket.standingRadiusStuds
	if options.sampleSurface ~= nil then
		local sample = options.sampleSurface(rawSocket.x, rawSocket.z)
		if
			sample == nil
			or sample.accessible == false
			or not isFinite(sample.slopeDegrees)
			or not isFinite(sample.standingRadiusStuds)
		then
			return nil
		end
		slope = sample.slopeDegrees
		standingRadius = sample.standingRadiusStuds
	end
	if slope < 0 or slope > ACCESSIBILITY.MAX_SLOPE_DEGREES then
		return nil
	end
	if standingRadius < ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS then
		return nil
	end
	local campClearance = options.campClearanceStuds or ACCESSIBILITY.CAMP_CLEARANCE_STUDS
	if (Vector2.new(rawSocket.x, rawSocket.z) - options.center).Magnitude < campClearance then
		return nil
	end

	local socket: SocketCandidate = {
		id = rawSocket.id,
		formationId = rawSocket.formationId,
		habitat = rawSocket.habitat,
		targetResourceType = rawSocket.targetResourceType,
		revealLevel = rawSocket.revealLevel,
		sectorId = rawSocket.sectorId,
		x = rawSocket.x,
		z = rawSocket.z,
		yawRadians = rawSocket.yawRadians,
		slopeDegrees = slope,
		standingRadiusStuds = standingRadius,
	}
	if blockedByRaidRoute(socket, options) or blockedByPOI(socket, options) then
		return nil
	end
	return table.freeze(socket)
end

function ResourceAllocator.NormalizeSocketForLayout(
	rawSocket: SocketCandidate,
	options: SocketLayoutOptions
): SocketCandidate?
	return normalizeSocket(rawSocket, options)
end

local function collectSockets(options: AllocationOptions): ({ SocketCandidate }, number)
	local rawSockets: { SocketCandidate } = {}
	if options.formations ~= nil then
		for _, formation in options.formations do
			for _, socket in formation.resourceSockets do
				table.insert(rawSockets, socket)
			end
		end
	end
	if options.socketCandidates ~= nil then
		for _, socket in options.socketCandidates do
			table.insert(rawSockets, socket)
		end
	end
	if #rawSockets == 0 then
		error("[ResourceAllocator] Allocate requires formations or socketCandidates", 3)
	end

	table.sort(rawSockets, function(a, b)
		return a.id < b.id
	end)
	local sockets: { SocketCandidate } = {}
	local seenIds: { [string]: boolean } = {}
	local rejected = 0
	for _, rawSocket in rawSockets do
		if seenIds[rawSocket.id] then
			error(`[ResourceAllocator] Duplicate resource socket ID {rawSocket.id}`, 3)
		end
		seenIds[rawSocket.id] = true
		local socket = normalizeSocket(rawSocket, options)
		if socket == nil then
			rejected += 1
		else
			table.insert(sockets, socket)
		end
	end
	return sockets, rejected
end

local function rankFor(worldSeed: number, stream: string, resourceType: string, socketId: string): number
	return SeedUtil.DeriveSeed(worldSeed, `{stream}:{resourceType}:{socketId}`)
end

local function sectorNumber(sectorId: string): number?
	local digits = string.match(sectorId, "(%d+)$")
	return if digits == nil then nil else tonumber(digits)
end

local function sectorsSeparated(a: string, b: string, availableSectorCount: number): boolean
	if a == b then
		return false
	end
	local aNumber = sectorNumber(a)
	local bNumber = sectorNumber(b)
	if aNumber == nil or bNumber == nil or availableSectorCount <= 1 then
		return true
	end
	local direct = math.abs(aNumber - bNumber)
	local wrapped = math.max(0, availableSectorCount - direct)
	return math.min(direct, wrapped) >= CRIMSONITE.BACKUP_MINIMUM_SECTOR_SEPARATION
end

local function buildSocketOrder(
	worldSeed: number,
	resourceType: string,
	sockets: { SocketCandidate },
	options: AllocationOptions,
	enforceGuaranteedRadius: boolean
): { SocketCandidate }
	local definition = DEFINITIONS[resourceType]
	local ranked: { RankedSocket } = {}
	local availableSectors: { [string]: boolean } = {}
	for _, socket in sockets do
		if
			socket.revealLevel >= definition.firstReliableLevel
			and socketSupportsResource(socket, resourceType)
			and (not enforceGuaranteedRadius or withinGuaranteedRadius(socket, options))
		then
			table.insert(ranked, {
				socket = socket,
				rank = rankFor(worldSeed, STREAM_GUARANTEED, resourceType, socket.id),
			})
			availableSectors[socket.sectorId] = true
		end
	end
	table.sort(ranked, function(a, b)
		return if a.rank == b.rank then a.socket.id < b.socket.id else a.rank < b.rank
	end)

	local sectorCount = 0
	for _ in availableSectors do
		sectorCount += 1
	end
	local selected: { SocketCandidate } = {}
	local selectedIds: { [string]: boolean } = {}
	local selectedSectorCounts: { [string]: number } = {}
	local function append(choice: SocketCandidate?)
		if choice == nil or selectedIds[choice.id] then
			return
		end
		selectedIds[choice.id] = true
		selectedSectorCounts[choice.sectorId] = (selectedSectorCounts[choice.sectorId] or 0) + 1
		table.insert(selected, choice)
	end

	if resourceType == "Crimsonite" then
		local primary: SocketCandidate? = nil
		for _, candidate in ranked do
			if candidate.socket.habitat == CRIMSONITE.PRIMARY_HABITAT then
				primary = candidate.socket
				break
			end
		end
		append(primary)
		local backup: SocketCandidate? = nil
		for _, candidate in ranked do
			local socket = candidate.socket
			if
				socket.habitat == CRIMSONITE.BACKUP_HABITAT
				and (primary == nil or socket.formationId ~= primary.formationId)
				and (primary == nil or sectorsSeparated(primary.sectorId, socket.sectorId, sectorCount))
			then
				backup = socket
				break
			end
		end
		append(backup)
	else
		local introductionCandidates: { RankedSocket } = {}
		local maximumIntroductionDistance = 0
		for _, candidate in ranked do
			if candidate.socket.revealLevel == definition.firstReliableLevel then
				maximumIntroductionDistance = math.max(
					maximumIntroductionDistance,
					(Vector2.new(candidate.socket.x, candidate.socket.z) - options.center).Magnitude
				)
				table.insert(introductionCandidates, candidate)
			end
		end
		local introduction: SocketCandidate? = nil
		for _, candidate in introductionCandidates do
			local distance = (Vector2.new(candidate.socket.x, candidate.socket.z) - options.center).Magnitude
			if distance <= maximumIntroductionDistance * ACCESSIBILITY.INTRODUCTION_MAX_DISTANCE_RATIO + EPSILON then
				introduction = candidate.socket
				break
			end
		end
		if introduction == nil and introductionCandidates[1] ~= nil then
			introduction = introductionCandidates[1].socket
		end
		append(introduction)

		for _, continuationLevel in getContinuationLevels(resourceType) do
			local continuation: SocketCandidate? = nil
			local bestSectorCount = math.huge
			local bestWithinBudget = false
			for _, candidate in ranked do
				local socket = candidate.socket
				if socket.revealLevel == continuationLevel and not selectedIds[socket.id] then
					local count = selectedSectorCounts[socket.sectorId] or 0
					local withinBudget = withinGuaranteedRadius(socket, options)
					if
						continuation == nil
						or (withinBudget and not bestWithinBudget)
						or (withinBudget == bestWithinBudget and count < bestSectorCount)
					then
						continuation = socket
						bestSectorCount = count
						bestWithinBudget = withinBudget
					end
				end
			end
			append(continuation)
		end
	end

	while #selected < #ranked do
		local best: RankedSocket? = nil
		local bestSectorCount = math.huge
		local bestWithinBudget = false
		for _, candidate in ranked do
			if not selectedIds[candidate.socket.id] then
				local count = selectedSectorCounts[candidate.socket.sectorId] or 0
				local withinBudget = withinGuaranteedRadius(candidate.socket, options)
				if
					best == nil
					or (withinBudget and not bestWithinBudget)
					or (withinBudget == bestWithinBudget and count < bestSectorCount)
					or (withinBudget == bestWithinBudget and count == bestSectorCount and candidate.rank < (
						best :: RankedSocket
					).rank)
					or (
						withinBudget == bestWithinBudget
						and count == bestSectorCount
						and candidate.rank == (best :: RankedSocket).rank
						and candidate.socket.id < (best :: RankedSocket).socket.id
					)
				then
					best = candidate
					bestSectorCount = count
					bestWithinBudget = withinBudget
				end
			end
		end
		if best == nil then
			break
		end
		append(best.socket)
	end
	return selected
end

local function buildMaterialAllocationOrder(orderedByResource: { [string]: { SocketCandidate } }): { string }
	local priorities: { ResourcePriority } = {}
	for catalogIndex, resourceType in RESOURCE_ORDER do
		local sockets = orderedByResource[resourceType]
		local countByLevel: { [number]: number } = {}
		local primaryCount = 0
		local backupCount = 0
		for _, socket in sockets do
			countByLevel[socket.revealLevel] = (countByLevel[socket.revealLevel] or 0) + 1
			if socket.habitat == CRIMSONITE.PRIMARY_HABITAT then
				primaryCount += 1
			elseif socket.habitat == CRIMSONITE.BACKUP_HABITAT then
				backupCount += 1
			end
		end
		local minimumRequiredCandidateCount = countByLevel[DEFINITIONS[resourceType].firstReliableLevel] or 0
		for _, continuationLevel in getContinuationLevels(resourceType) do
			minimumRequiredCandidateCount =
				math.min(minimumRequiredCandidateCount, countByLevel[continuationLevel] or 0)
		end
		if resourceType == "Crimsonite" then
			minimumRequiredCandidateCount = math.min(minimumRequiredCandidateCount, primaryCount, backupCount)
		end
		table.insert(priorities, {
			resourceType = resourceType,
			catalogIndex = catalogIndex,
			minimumRequiredCandidateCount = minimumRequiredCandidateCount,
			totalCandidateCount = #sockets,
		})
	end
	table.sort(priorities, function(a, b)
		if a.minimumRequiredCandidateCount ~= b.minimumRequiredCandidateCount then
			return a.minimumRequiredCandidateCount < b.minimumRequiredCandidateCount
		end
		if a.totalCandidateCount ~= b.totalCandidateCount then
			return a.totalCandidateCount < b.totalCandidateCount
		end
		return a.catalogIndex < b.catalogIndex
	end)
	local result: { string } = {}
	for _, priority in priorities do
		table.insert(result, priority.resourceType)
	end
	return result
end

local function tooClose(socket: SocketCandidate, positions: { Vector2 }, minimumSpacing: number): boolean
	local point = Vector2.new(socket.x, socket.z)
	for _, position in positions do
		if (point - position).Magnitude < minimumSpacing then
			return true
		end
	end
	return false
end

local function sectorTotals(sockets: { SocketCandidate }, units: { number }): ({ [string]: number }, number)
	local totals: { [string]: number } = {}
	local total = 0
	for index, socket in sockets do
		local value = units[index]
		totals[socket.sectorId] = (totals[socket.sectorId] or 0) + value
		total += value
	end
	return totals, total
end

local function maximumShare(totals: { [string]: number }, total: number): number
	if total <= 0 then
		return 0
	end
	local maximum = 0
	for _, value in totals do
		maximum = math.max(maximum, value / total)
	end
	return maximum
end

local function assignUnits(sockets: { SocketCandidate }, target: number): ({ number }, boolean)
	local units: { number } = {}
	for _ = 1, #sockets do
		table.insert(units, 1)
	end
	local _, total = sectorTotals(sockets, units)
	while total < target do
		local totals = sectorTotals(sockets, units)
		local bestIndex: number? = nil
		local bestSectorUnits = math.huge
		for index, socket in sockets do
			if units[index] < 3 then
				local currentSectorUnits = totals[socket.sectorId] or 0
				if bestIndex == nil or currentSectorUnits < bestSectorUnits then
					bestIndex = index
					bestSectorUnits = currentSectorUnits
				end
			end
		end
		if bestIndex == nil then
			return units, false
		end
		units[bestIndex] += 1
		total += 1
	end

	while true do
		local totals, currentTotal = sectorTotals(sockets, units)
		if maximumShare(totals, currentTotal) <= ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON then
			return units, true
		end
		local maximumSector = ""
		local maximumUnits = -1
		for sectorId, value in totals do
			if value > maximumUnits then
				maximumSector = sectorId
				maximumUnits = value
			end
		end
		local bestIndex: number? = nil
		local bestSectorUnits = math.huge
		for index, socket in sockets do
			if socket.sectorId ~= maximumSector and units[index] < 3 then
				local value = totals[socket.sectorId] or 0
				if bestIndex == nil or value < bestSectorUnits then
					bestIndex = index
					bestSectorUnits = value
				end
			end
		end
		if bestIndex == nil then
			return units, false
		end
		units[bestIndex] += 1
	end
end

local function materialPlanIsValid(
	resourceType: string,
	sockets: { SocketCandidate },
	eligibleSectorCount: number
): boolean
	local definition = DEFINITIONS[resourceType]
	local sectors: { [string]: boolean } = {}
	local hasIntroduction = false
	local hasPrimary = resourceType ~= "Crimsonite"
	local hasBackup = resourceType ~= "Crimsonite"
	local revealLevels: { [number]: boolean } = {}
	for _, socket in sockets do
		sectors[socket.sectorId] = true
		revealLevels[socket.revealLevel] = true
		if socket.revealLevel == definition.firstReliableLevel then
			hasIntroduction = true
		end
		if socket.habitat == CRIMSONITE.PRIMARY_HABITAT then
			hasPrimary = true
		elseif socket.habitat == CRIMSONITE.BACKUP_HABITAT then
			hasBackup = true
		end
	end
	local distinct = 0
	for _ in sectors do
		distinct += 1
	end
	for _, continuationLevel in getContinuationLevels(resourceType) do
		if not revealLevels[continuationLevel] then
			return false
		end
	end
	local requiredSectors = math.min(ALLOCATION.MINIMUM_DISTINCT_SECTORS, eligibleSectorCount)
	return hasIntroduction
		and hasPrimary
		and hasBackup
		and #sockets >= ALLOCATION.MINIMUM_INDEPENDENT_DEPOSITS
		and distinct >= requiredSectors
end

local function compactPlan(
	resourceType: string,
	sockets: { SocketCandidate },
	target: number,
	eligibleSectorCount: number
): UnitPlan
	local compacted = table.clone(sockets)
	local compactedUnits = assignUnits(compacted, target)
	for removalIndex = #compacted, 1, -1 do
		local candidate: { SocketCandidate } = {}
		for index, socket in compacted do
			if index ~= removalIndex then
				table.insert(candidate, socket)
			end
		end
		local candidateUnits, complete = assignUnits(candidate, target)
		if complete and materialPlanIsValid(resourceType, candidate, eligibleSectorCount) then
			compacted = candidate
			compactedUnits = candidateUnits
		end
	end
	return {
		sockets = compacted,
		units = compactedUnits,
		complete = true,
	}
end

local function makePlan(
	resourceType: string,
	orderedSockets: { SocketCandidate },
	target: number,
	reservedIds: { [string]: boolean },
	reservedPositions: { Vector2 },
	minimumSpacing: number
): UnitPlan
	if target <= 0 then
		return {
			sockets = {},
			units = {},
			complete = true,
		}
	end
	local eligibleSectors: { [string]: boolean } = {}
	for _, socket in orderedSockets do
		if not reservedIds[socket.id] and not tooClose(socket, reservedPositions, minimumSpacing) then
			eligibleSectors[socket.sectorId] = true
		end
	end
	local eligibleSectorCount = 0
	for _ in eligibleSectors do
		eligibleSectorCount += 1
	end

	local chosen: { SocketCandidate } = {}
	local chosenPositions: { Vector2 } = {}
	for _, socket in orderedSockets do
		if
			not reservedIds[socket.id]
			and not tooClose(socket, reservedPositions, minimumSpacing)
			and not tooClose(socket, chosenPositions, minimumSpacing)
		then
			table.insert(chosen, socket)
			table.insert(chosenPositions, Vector2.new(socket.x, socket.z))
			local _, complete = assignUnits(chosen, target)
			if complete and materialPlanIsValid(resourceType, chosen, eligibleSectorCount) then
				return compactPlan(resourceType, chosen, target, eligibleSectorCount)
			end
		end
	end
	return {
		sockets = {},
		units = {},
		complete = false,
	}
end

local function prefixPlan(resourceType: string, maximumPlan: UnitPlan, target: number): UnitPlan
	if target <= 0 then
		return {
			sockets = {},
			units = {},
			complete = true,
		}
	end
	local eligibleSectors: { [string]: boolean } = {}
	for _, socket in maximumPlan.sockets do
		eligibleSectors[socket.sectorId] = true
	end
	local sectorCount = 0
	for _ in eligibleSectors do
		sectorCount += 1
	end
	local prefix: { SocketCandidate } = {}
	for _, socket in maximumPlan.sockets do
		table.insert(prefix, socket)
		local units, complete = assignUnits(prefix, target)
		if complete and materialPlanIsValid(resourceType, prefix, sectorCount) then
			return {
				sockets = prefix,
				units = units,
				complete = true,
			}
		end
	end
	return {
		sockets = {},
		units = {},
		complete = false,
	}
end

local function classForUnits(units: number): string
	for className, definition in DEPOSIT_CLASSES do
		if definition.integerRewardMultiplier == units then
			return className
		end
	end
	error(`[ResourceAllocator] No deposit class has multiplier {units}`, 3)
end

local function makeEntry(
	worldSeed: number,
	resourceType: string,
	socket: SocketCandidate,
	units: number,
	guaranteed: boolean,
	stream: string,
	openingCoal: boolean?
): ResourceEntry
	local digest = SeedUtil.MakeDigest({
		tostring(SeedUtil.NormalizeSeed(worldSeed)),
		stream,
		resourceType,
		socket.id,
	})
	local prefix = if guaranteed then "G" else "B"
	local entry: ResourceEntry = {
		id = `Resource-{prefix}-{digest}`,
		openingCoal = openingCoal,
		resourceType = resourceType,
		depositClass = classForUnits(units),
		placementMode = "Surface",
		sourceSocketId = socket.id,
		caveId = nil,
		x = socket.x,
		y = nil,
		z = socket.z,
		normal = nil,
		yawRadians = socket.yawRadians,
		formationId = socket.formationId,
		habitat = socket.habitat,
		revealLevel = socket.revealLevel,
		sectorId = socket.sectorId,
		guaranteed = guaranteed,
		yieldUnits = units,
		yieldMultiplier = units,
		slopeDegrees = socket.slopeDegrees,
		standingRadiusStuds = socket.standingRadiusStuds,
	}
	return table.freeze(entry)
end

local function addSectorUnits(
	totalsByResource: { [string]: { [string]: number } },
	resourceType: string,
	sectorId: string,
	units: number
)
	local resourceTotals = totalsByResource[resourceType]
	if resourceTotals == nil then
		resourceTotals = {}
		totalsByResource[resourceType] = resourceTotals
	end
	resourceTotals[sectorId] = (resourceTotals[sectorId] or 0) + units
end

local function projectedSectorShare(totals: { [string]: number }?, sectorId: string, addedUnits: number): number
	local total = addedUnits
	local maximum = 0
	if totals ~= nil then
		for sector, value in totals do
			local projected = value + if sector == sectorId then addedUnits else 0
			total += value
			maximum = math.max(maximum, projected)
		end
		if totals[sectorId] == nil then
			maximum = math.max(maximum, addedUnits)
		end
	else
		maximum = addedUnits
	end
	return if total <= 0 then 0 else maximum / total
end

local function weightedBonusUnits(worldSeed: number, resourceType: string, socketId: string): number
	local random = SeedUtil.NewRandom(worldSeed, `{STREAM_BONUS}:Class:{resourceType}:{socketId}`)
	local totalWeight = 0
	for _, className in ResourceCatalog.DEPOSIT_CLASS_ORDER do
		totalWeight += DEPOSIT_CLASSES[className].selectionWeight
	end
	local roll = random:NextNumber(0, totalWeight)
	local cursor = 0
	for _, className in ResourceCatalog.DEPOSIT_CLASS_ORDER do
		local definition = DEPOSIT_CLASSES[className]
		cursor += definition.selectionWeight
		if roll <= cursor then
			return definition.integerRewardMultiplier
		end
	end
	return DEPOSIT_CLASSES.Rich.integerRewardMultiplier
end

local function buildBonusChoices(
	worldSeed: number,
	sockets: { SocketCandidate },
	reservedIds: { [string]: boolean },
	reservedPositions: { Vector2 },
	minimumSpacing: number
): { BonusChoice }
	local choices: { BonusChoice } = {}
	for _, resourceType in RESOURCE_ORDER do
		local definition = DEFINITIONS[resourceType]
		for _, socket in sockets do
			if
				not reservedIds[socket.id]
				and socket.revealLevel >= definition.firstReliableLevel
				and socketSupportsResource(socket, resourceType)
				and not tooClose(socket, reservedPositions, minimumSpacing)
			then
				table.insert(choices, {
					resourceType = resourceType,
					socket = socket,
					units = weightedBonusUnits(worldSeed, resourceType, socket.id),
					rank = rankFor(worldSeed, STREAM_BONUS, resourceType, socket.id),
				})
			end
		end
	end
	table.sort(choices, function(a, b)
		return if a.rank == b.rank
			then if a.resourceType == b.resourceType then a.socket.id < b.socket.id else a.resourceType < b.resourceType
			else a.rank < b.rank
	end)
	return choices
end

local function sortedResources(resources: { ResourceEntry }): { ResourceEntry }
	local result = table.clone(resources)
	table.sort(result, function(a, b)
		return a.id < b.id
	end)
	return result
end

function ResourceAllocator.MakeDigest(resources: { ResourceEntry }): string
	local parts: { string } = {}
	for _, entry in sortedResources(resources) do
		local positionY = entry.y
		local normal = entry.normal
		table.insert(
			parts,
			string.format(
				"%s:%s:%s:%s:%s:%s:%.6f:%s:%.6f:%s:%.6f:%s:%s:%d:%s:%s:%d:%d:%.6f:%.6f:%s",
				entry.id,
				entry.resourceType,
				entry.depositClass,
				entry.placementMode,
				entry.sourceSocketId,
				entry.caveId or "",
				entry.x,
				if positionY == nil then "surface" else string.format("%.6f", positionY),
				entry.z,
				if normal == nil then "surface" else string.format("%.6f,%.6f,%.6f", normal.X, normal.Y, normal.Z),
				entry.yawRadians,
				entry.formationId,
				entry.habitat,
				entry.revealLevel,
				entry.sectorId,
				tostring(entry.guaranteed),
				entry.yieldUnits,
				entry.yieldMultiplier,
				entry.slopeDegrees,
				entry.standingRadiusStuds,
				tostring(entry.openingCoal == true)
			)
		)
	end
	return SeedUtil.MakeDigest(parts)
end

function ResourceAllocator.BuildReport(resources: { ResourceEntry }, options: AllocationOptions?): AllocationReport
	local countByResource: { [string]: number } = {}
	local yieldByResource: { [string]: number } = {}
	local guaranteedByResource: { [string]: number } = {}
	local bonusByResource: { [string]: number } = {}
	local yieldByReveal: { [number]: number } = {}
	local guaranteedBySector: { [string]: { [string]: number } } = {}
	local totalYield = 0
	local guaranteedYield = 0
	local bonusYield = 0
	local guaranteedCount = 0
	local bonusCount = 0
	local fuelRawYield = 0
	local fuelRaw = if options == nil then {} else resolveFuelRawPerYieldUnit(options)
	for _, entry in resources do
		countByResource[entry.resourceType] = (countByResource[entry.resourceType] or 0) + 1
		yieldByResource[entry.resourceType] = (yieldByResource[entry.resourceType] or 0) + entry.yieldUnits
		yieldByReveal[entry.revealLevel] = (yieldByReveal[entry.revealLevel] or 0) + entry.yieldUnits
		totalYield += entry.yieldUnits
		if entry.guaranteed then
			guaranteedCount += 1
			guaranteedYield += entry.yieldUnits
			guaranteedByResource[entry.resourceType] = (guaranteedByResource[entry.resourceType] or 0)
				+ entry.yieldUnits
			local sectors = guaranteedBySector[entry.resourceType]
			if sectors == nil then
				sectors = {}
				guaranteedBySector[entry.resourceType] = sectors
			end
			sectors[entry.sectorId] = (sectors[entry.sectorId] or 0) + entry.yieldUnits
			local role = if options == nil or options.resourceRolesById == nil
				then nil
				else options.resourceRolesById[entry.id]
			if not entry.openingCoal and (role == nil or role == "FuelReserve") then
				fuelRawYield += (fuelRaw[entry.resourceType] or 0) * entry.yieldUnits
			end
		else
			bonusCount += 1
			bonusYield += entry.yieldUnits
			bonusByResource[entry.resourceType] = (bonusByResource[entry.resourceType] or 0) + entry.yieldUnits
		end
	end
	local maximumShares: { [string]: number } = {}
	for resourceType, sectors in guaranteedBySector do
		maximumShares[resourceType] = maximumShare(sectors, guaranteedByResource[resourceType] or 0)
		table.freeze(sectors)
	end
	local report: AllocationReport = {
		digest = ResourceAllocator.MakeDigest(resources),
		depositCount = #resources,
		guaranteedDepositCount = guaranteedCount,
		bonusDepositCount = bonusCount,
		totalYieldUnits = totalYield,
		guaranteedYieldUnits = guaranteedYield,
		bonusYieldUnits = bonusYield,
		guaranteedRatio = if totalYield <= 0 then 0 else guaranteedYield / totalYield,
		fuelRawYield = fuelRawYield,
		countByResource = table.freeze(countByResource),
		yieldByResource = table.freeze(yieldByResource),
		guaranteedYieldByResource = table.freeze(guaranteedByResource),
		bonusYieldByResource = table.freeze(bonusByResource),
		yieldByRevealLevel = table.freeze(yieldByReveal),
		guaranteedYieldBySector = table.freeze(guaranteedBySector),
		maximumGuaranteedSectorShareByResource = table.freeze(maximumShares),
	}
	return table.freeze(report)
end

local function pushIssue(
	issues: { ValidationIssue },
	code: string,
	message: string,
	resourceType: string?,
	entryId: string?
)
	table.insert(
		issues,
		table.freeze({
			code = code,
			message = message,
			resourceType = resourceType,
			entryId = entryId,
		})
	)
end

local function outputSectorCount(resources: { ResourceEntry }, resourceType: string): number
	local sectors: { [string]: boolean } = {}
	for _, entry in resources do
		if entry.guaranteed and entry.resourceType == resourceType then
			sectors[entry.sectorId] = true
		end
	end
	local count = 0
	for _ in sectors do
		count += 1
	end
	return count
end

local function eligibleSectorCount(
	sockets: { SocketCandidate },
	resourceType: string,
	options: AllocationOptions
): number
	local sectors: { [string]: boolean } = {}
	local firstLevel = DEFINITIONS[resourceType].firstReliableLevel
	for _, socket in sockets do
		if
			socket.revealLevel >= firstLevel
			and socketSupportsResource(socket, resourceType)
			and withinGuaranteedRadius(socket, options)
		then
			sectors[socket.sectorId] = true
		end
	end
	local count = 0
	for _ in sectors do
		count += 1
	end
	return count
end

local function eligibleRevealLevelCount(
	sockets: { SocketCandidate },
	resourceType: string,
	revealLevel: number,
	options: AllocationOptions
): number
	local count = 0
	for _, socket in sockets do
		if
			socket.revealLevel == revealLevel
			and socketSupportsResource(socket, resourceType)
			and withinGuaranteedRadius(socket, options)
		then
			count += 1
		end
	end
	return count
end

function ResourceAllocator.Validate(resources: { ResourceEntry }, options: AllocationOptions): ValidationReport
	validatePartySize(options.partySize)
	validateMaximumGuaranteedRadii(options)
	local demand = resolveDemand(options)
	local report = ResourceAllocator.BuildReport(resources, options)
	local issues: { ValidationIssue } = {}
	local seenIds: { [string]: boolean } = {}
	local sockets = collectSockets(options)
	local socketById: { [string]: SocketCandidate } = {}
	for _, socket in sockets do
		socketById[socket.id] = socket
	end
	local minimumSpacing = options.minimumDepositSpacingStuds or ACCESSIBILITY.MINIMUM_DEPOSIT_SPACING_STUDS
	local function entriesOverlap(first: ResourceEntry, second: ResourceEntry): boolean
		if first.placementMode == "Chamber" or second.placementMode == "Chamber" then
			if first.placementMode ~= second.placementMode or first.caveId ~= second.caveId then
				return false
			end
			local firstY = first.y
			local secondY = second.y
			if firstY == nil or secondY == nil then
				return true
			end
			return (Vector3.new(first.x, firstY, first.z) - Vector3.new(second.x, secondY, second.z)).Magnitude
				< minimumSpacing
		end
		return (Vector2.new(first.x, first.z) - Vector2.new(second.x, second.z)).Magnitude < minimumSpacing
	end

	for index, entry in resources do
		local definition = DEFINITIONS[entry.resourceType]
		if seenIds[entry.id] then
			pushIssue(issues, "DUPLICATE_ID", `Duplicate resource ID {entry.id}`, entry.resourceType, entry.id)
		end
		seenIds[entry.id] = true
		if definition == nil then
			pushIssue(issues, "UNKNOWN_RESOURCE", `Unknown resource {entry.resourceType}`, entry.resourceType, entry.id)
			continue
		end
		local classDefinition = DEPOSIT_CLASSES[entry.depositClass]
		if
			classDefinition == nil
			or classDefinition.integerRewardMultiplier ~= entry.yieldMultiplier
			or entry.yieldUnits ~= entry.yieldMultiplier
		then
			pushIssue(
				issues,
				"INVALID_CLASS",
				`Entry {entry.id} has an invalid deposit class/yield`,
				entry.resourceType,
				entry.id
			)
		end
		if not allowedHabitat(entry.resourceType, entry.habitat) then
			pushIssue(issues, "INVALID_HABITAT", `Entry {entry.id} is in {entry.habitat}`, entry.resourceType, entry.id)
		end
		if entry.placementMode == "Surface" then
			if entry.caveId ~= nil or entry.y ~= nil or entry.normal ~= nil then
				pushIssue(
					issues,
					"INVALID_SURFACE_PLACEMENT",
					`Entry {entry.id} mixes surface and chamber placement metadata`,
					entry.resourceType,
					entry.id
				)
			end
			local sourceSocket = socketById[entry.sourceSocketId]
			if
				sourceSocket ~= nil
				and sourceSocket.targetResourceType ~= nil
				and sourceSocket.targetResourceType ~= entry.resourceType
			then
				pushIssue(
					issues,
					"TARGET_SOCKET_MISMATCH",
					`Entry {entry.id} claims socket {entry.sourceSocketId} targeted to {sourceSocket.targetResourceType}`,
					entry.resourceType,
					entry.id
				)
			end
		elseif entry.placementMode == "Chamber" then
			if
				entry.caveId == nil
				or entry.y == nil
				or entry.normal == nil
				or entry.normal.Magnitude < 1 - EPSILON
				or entry.normal.Magnitude > 1 + EPSILON
			then
				pushIssue(
					issues,
					"INVALID_CHAMBER_PLACEMENT",
					`Entry {entry.id} lacks a normalized chamber anchor`,
					entry.resourceType,
					entry.id
				)
			end
		else
			pushIssue(
				issues,
				"UNKNOWN_PLACEMENT_MODE",
				`Entry {entry.id} uses unknown placement mode {tostring(entry.placementMode)}`,
				entry.resourceType,
				entry.id
			)
		end
		if entry.revealLevel < definition.firstReliableLevel then
			pushIssue(
				issues,
				"EARLY_REVEAL",
				`Entry {entry.id} appears before its reliable reveal`,
				entry.resourceType,
				entry.id
			)
		end
		if entry.slopeDegrees < 0 or entry.slopeDegrees > ACCESSIBILITY.MAX_SLOPE_DEGREES then
			pushIssue(
				issues,
				"UNSAFE_SLOPE",
				`Entry {entry.id} has slope {entry.slopeDegrees}`,
				entry.resourceType,
				entry.id
			)
		end
		if entry.standingRadiusStuds < ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS then
			pushIssue(
				issues,
				"UNSAFE_STANDING",
				`Entry {entry.id} lacks standing clearance`,
				entry.resourceType,
				entry.id
			)
		end
		local socket: SocketCandidate = {
			id = entry.id,
			formationId = entry.formationId,
			habitat = entry.habitat,
			revealLevel = entry.revealLevel,
			sectorId = entry.sectorId,
			x = entry.x,
			z = entry.z,
			yawRadians = entry.yawRadians,
			slopeDegrees = entry.slopeDegrees,
			standingRadiusStuds = entry.standingRadiusStuds,
		}
		local campClearance = options.campClearanceStuds or ACCESSIBILITY.CAMP_CLEARANCE_STUDS
		if (Vector2.new(entry.x, entry.z) - options.center).Magnitude < campClearance then
			pushIssue(issues, "CAMP_OVERLAP", `Entry {entry.id} overlaps camp clearance`, entry.resourceType, entry.id)
		end
		if entry.placementMode == "Surface" and blockedByRaidRoute(socket, options) then
			pushIssue(
				issues,
				"RAID_ROUTE_OVERLAP",
				`Entry {entry.id} overlaps a raid route`,
				entry.resourceType,
				entry.id
			)
		end
		if entry.placementMode == "Surface" and blockedByPOI(socket, options) then
			pushIssue(issues, "POI_OVERLAP", `Entry {entry.id} overlaps a POI`, entry.resourceType, entry.id)
		end
		for otherIndex = 1, index - 1 do
			local other = resources[otherIndex]
			if entriesOverlap(entry, other) then
				pushIssue(
					issues,
					"DEPOSIT_OVERLAP",
					`Entry {entry.id} is too close to {other.id}`,
					entry.resourceType,
					entry.id
				)
				break
			end
		end
	end
	local bonusDepositCountByLevel: { [number]: number } = {}
	for _, entry in resources do
		if not entry.guaranteed then
			bonusDepositCountByLevel[entry.revealLevel] = (bonusDepositCountByLevel[entry.revealLevel] or 0) + 1
		end
	end
	for revealLevel = 1, 5 do
		local requiredCount = BONUS_COUNTS[revealLevel] or 0
		local actualCount = bonusDepositCountByLevel[revealLevel] or 0
		if actualCount < requiredCount then
			pushIssue(
				issues,
				"BONUS_LEVEL_SHORTFALL",
				`Reveal level {revealLevel} has {actualCount} bonus deposits, below {requiredCount}`,
				nil,
				nil
			)
		end
	end

	for _, resourceType in RESOURCE_ORDER do
		local definition = DEFINITIONS[resourceType]
		local roleMap = options.resourceRolesById
		local materialYield = 0
		local reachableMaterialYield = 0
		local hasIntroduction = false
		local revealLevels: { [number]: boolean } = {}
		for _, entry in resources do
			if entry.resourceType == resourceType then
				revealLevels[entry.revealLevel] = true
				if entry.guaranteed then
					local role = if roleMap == nil then nil else roleMap[entry.id]
					if not entry.openingCoal and (role == nil or role == "Material") then
						materialYield += entry.yieldUnits
						if withinGuaranteedRadius(entry, options) then
							reachableMaterialYield += entry.yieldUnits
						end
					end
					if entry.revealLevel == definition.firstReliableLevel then
						hasIntroduction = true
					end
				end
			end
		end
		local target = demand.guaranteedYieldByResource[resourceType] or 0
		if materialYield < target then
			pushIssue(
				issues,
				"DEMAND_SHORTFALL",
				`{resourceType} reserved yield {materialYield} is below {target}`,
				resourceType,
				nil
			)
		end
		if reachableMaterialYield < target then
			pushIssue(
				issues,
				"MATERIAL_OXYGEN_SHORTFALL",
				`{resourceType} reachable reserved yield {reachableMaterialYield} is below {target}`,
				resourceType,
				nil
			)
		end
		local bonusTarget = demand.bonusYieldByResource[resourceType] or 0
		local bonusYield = report.bonusYieldByResource[resourceType] or 0
		if bonusYield < bonusTarget then
			pushIssue(
				issues,
				"BONUS_SHORTFALL",
				`{resourceType} bonus yield {bonusYield} is below {bonusTarget}`,
				resourceType,
				nil
			)
		end
		if not hasIntroduction then
			pushIssue(
				issues,
				"MISSING_INTRODUCTION",
				`{resourceType} has no reliable-reveal deposit`,
				resourceType,
				nil
			)
		end
		for _, continuationLevel in getContinuationLevels(resourceType) do
			if not revealLevels[continuationLevel] then
				local eligibleCount = eligibleRevealLevelCount(sockets, resourceType, continuationLevel, options)
				pushIssue(
					issues,
					"MISSING_CONTINUATION",
					`{resourceType} has no reveal-level {continuationLevel} continuation ({eligibleCount} eligible sockets)`,
					resourceType,
					nil
				)
			end
		end
		local requiredSectors =
			math.min(ALLOCATION.MINIMUM_DISTINCT_SECTORS, eligibleSectorCount(sockets, resourceType, options))
		if outputSectorCount(resources, resourceType) < requiredSectors then
			pushIssue(
				issues,
				"SECTOR_SHORTFALL",
				`{resourceType} is not distributed across enough sectors`,
				resourceType,
				nil
			)
		end
		local share = report.maximumGuaranteedSectorShareByResource[resourceType] or 0
		if share > ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON then
			pushIssue(
				issues,
				"SECTOR_CONCENTRATION",
				`{resourceType} maximum guaranteed sector share is {share}`,
				resourceType,
				nil
			)
		end
	end

	local crimsonPrimary: { ResourceEntry } = {}
	local crimsonBackup: { ResourceEntry } = {}
	for _, entry in resources do
		if entry.guaranteed and entry.resourceType == "Crimsonite" and withinGuaranteedRadius(entry, options) then
			if entry.habitat == CRIMSONITE.PRIMARY_HABITAT then
				table.insert(crimsonPrimary, entry)
			elseif entry.habitat == CRIMSONITE.BACKUP_HABITAT then
				table.insert(crimsonBackup, entry)
			end
		end
	end
	if #crimsonPrimary < CRIMSONITE.PRIMARY_ANOMALY_SITE_COUNT then
		pushIssue(issues, "CRIMSON_PRIMARY_MISSING", "Crimsonite primary anomaly site is missing", "Crimsonite", nil)
	end
	if #crimsonBackup < CRIMSONITE.BACKUP_SITE_COUNT then
		pushIssue(issues, "CRIMSON_BACKUP_MISSING", "Crimsonite backup site is missing", "Crimsonite", nil)
	end
	if crimsonPrimary[1] ~= nil and crimsonBackup[1] ~= nil then
		local sectorSet: { [string]: boolean } = {}
		for _, socket in sockets do
			sectorSet[socket.sectorId] = true
		end
		local sectorCount = 0
		for _ in sectorSet do
			sectorCount += 1
		end
		local hasIndependentPair = false
		for _, primary in crimsonPrimary do
			for _, backup in crimsonBackup do
				if
					primary.formationId ~= backup.formationId
					and sectorsSeparated(primary.sectorId, backup.sectorId, sectorCount)
				then
					hasIndependentPair = true
					break
				end
			end
			if hasIndependentPair then
				break
			end
		end
		if not hasIndependentPair then
			pushIssue(issues, "CRIMSON_NOT_INDEPENDENT", "Crimsonite backup is not independent", "Crimsonite", nil)
		end
	end

	if report.fuelRawYield + EPSILON < demand.targetFuelRawYield then
		pushIssue(
			issues,
			"FUEL_SHORTFALL",
			`Reserved raw fuel {report.fuelRawYield} is below {demand.targetFuelRawYield}`,
			nil,
			nil
		)
	end
	local minimumGuaranteedRatio = ALLOCATION.GUARANTEED_RATIO - ALLOCATION.RATIO_TOLERANCE
	local maximumGuaranteedRatio = ALLOCATION.GUARANTEED_RATIO + ALLOCATION.RATIO_TOLERANCE
	if
		report.totalYieldUnits > 0
		and (
			report.guaranteedRatio < minimumGuaranteedRatio - EPSILON
			or report.guaranteedRatio > maximumGuaranteedRatio + EPSILON
		)
	then
		pushIssue(
			issues,
			"ALLOCATION_RATIO",
			`Guaranteed ratio {report.guaranteedRatio} is outside the 65-75% band`,
			nil,
			nil
		)
	end

	local openingConfig = openingSupplyConfig(options)
	if openingConfig ~= nil then
		local openingYield = 0
		for _, entry in resources do
			if entry.openingCoal then
				if
					entry.resourceType ~= "Coal"
					or not entry.guaranteed
					or entry.revealLevel ~= 1
					or (Vector2.new(entry.x, entry.z) - options.center).Magnitude
						> openingConfig.SUPPLY_MAX_RADIUS_STUDS + EPSILON
				then
					pushIssue(
						issues,
						"OPENING_COAL_INVALID",
						`Opening Coal {entry.id} is outside its reachable first-level contract`,
						entry.resourceType,
						entry.id
					)
				else
					openingYield += entry.yieldUnits * openingConfig.SUPPLY_PROCESSED_COAL_PER_UNIT
				end
			end
		end
		local requiredYield = options.partySize * openingConfig.COAL_COST
		if openingYield < requiredYield then
			pushIssue(
				issues,
				"OPENING_COAL_SHORTFALL",
				`Opening Coal provides {openingYield} processed units; crew requires {requiredYield}`,
				"Coal",
				nil
			)
		end
	end
	local softlockFree = true
	for _, issue in issues do
		if
			issue.code == "DEMAND_SHORTFALL"
			or issue.code == "OPENING_COAL_SHORTFALL"
			or issue.code == "OPENING_COAL_INVALID"
			or issue.code == "FUEL_SHORTFALL"
			or issue.code == "MATERIAL_OXYGEN_SHORTFALL"
			or string.sub(issue.code, 1, 8) == "CRIMSON_"
		then
			softlockFree = false
		end
	end
	local validation: ValidationReport = {
		valid = #issues == 0,
		softlockFree = softlockFree,
		issues = table.freeze(issues),
		report = report,
	}
	return table.freeze(validation)
end

function ResourceAllocator.FormatReport(report: AllocationReport): string
	return string.format(
		"resources=%d guaranteed=%d bonus=%d guaranteedRatio=%.3f fuelRaw=%.1f digest=%s",
		report.depositCount,
		report.guaranteedDepositCount,
		report.bonusDepositCount,
		report.guaranteedRatio,
		report.fuelRawYield,
		report.digest
	)
end

function ResourceAllocator.Allocate(options: AllocationOptions): AllocationResult
	validatePartySize(options.partySize)
	validateMaximumGuaranteedRadii(options)
	expectFinite(options.worldSeed, "worldSeed")
	if typeof(options.center) ~= "Vector2" then
		error("[ResourceAllocator] center must be a Vector2", 2)
	end
	local normalizedWorldSeed = SeedUtil.NormalizeSeed(options.worldSeed)
	local demand = resolveDemand(options)
	local maximumDemand = if options.gameConfigLike == nil
		then demand
		else ResourceAllocator.BuildDemandModel(options.gameConfigLike, ALLOCATION.MAX_PARTY_SIZE)
	local soloDemand = if options.gameConfigLike == nil
		then demand
		else ResourceAllocator.BuildDemandModel(options.gameConfigLike, 1)
	local fuelRawPerUnit = resolveFuelRawPerYieldUnit(options)
	local sockets, rejectedSocketCount = collectSockets(options)
	local minimumSpacing = options.minimumDepositSpacingStuds or ACCESSIBILITY.MINIMUM_DEPOSIT_SPACING_STUDS

	local orderedByResource: { [string]: { SocketCandidate } } = {}
	local unrestrictedOrderedByResource: { [string]: { SocketCandidate } } = {}
	for _, resourceType in RESOURCE_ORDER do
		orderedByResource[resourceType] = buildSocketOrder(normalizedWorldSeed, resourceType, sockets, options, true)
		unrestrictedOrderedByResource[resourceType] =
			buildSocketOrder(normalizedWorldSeed, resourceType, sockets, options, false)
	end
	local materialAllocationOrder = buildMaterialAllocationOrder(orderedByResource)

	local resources: { ResourceEntry } = {}
	local roles: { [string]: ResourceRole } = {}
	local socketIdsByResourceId: { [string]: string } = {}
	local reservedIds: { [string]: boolean } = {}
	local reservedPositions: { Vector2 } = {}
	local maximumSectorUnits: { [string]: { [string]: number } } = {}
	local soloSectorUnits: { [string]: { [string]: number } } = {}
	local soloMaterialRevealLevelsByResource: { [string]: { [number]: boolean } } = {}
	local currentMaterialRevealLevelsByResource: { [string]: { [number]: boolean } } = {}
	local openingConfig = openingSupplyConfig(options)
	if openingConfig ~= nil then
		local candidates: { SocketCandidate } = {}
		for _, socket in sockets do
			if
				socket.revealLevel == 1
				and socketSupportsResource(socket, "Coal")
				and withinGuaranteedRadius(socket, options)
				and (Vector2.new(socket.x, socket.z) - options.center).Magnitude
					<= openingConfig.SUPPLY_MAX_RADIUS_STUDS + EPSILON
			then
				table.insert(candidates, socket)
			end
		end
		table.sort(candidates, function(a, b)
			local aDistance = (Vector2.new(a.x, a.z) - options.center).Magnitude
			local bDistance = (Vector2.new(b.x, b.z) - options.center).Magnitude
			return if math.abs(aDistance - bDistance) <= EPSILON then a.id < b.id else aDistance < bDistance
		end)
		local maxUnits = openingConfig.SUPPLY_MAX_DEPOSIT_UNITS
		local maxRequired = math.ceil(
			ALLOCATION.MAX_PARTY_SIZE * openingConfig.COAL_COST / openingConfig.SUPPLY_PROCESSED_COAL_PER_UNIT
		)
		local remainingUnits =
			math.ceil(options.partySize * openingConfig.COAL_COST / openingConfig.SUPPLY_PROCESSED_COAL_PER_UNIT)
		local remainingSoloUnits = math.ceil(openingConfig.COAL_COST / openingConfig.SUPPLY_PROCESSED_COAL_PER_UNIT)
		local reservedUnits = 0
		for _, socket in candidates do
			if reservedUnits >= maxRequired then
				break
			elseif tooClose(socket, reservedPositions, minimumSpacing) then
				continue
			end
			-- Reserve the full crew footprint even for solo, keeping every later
			-- progression/bonus location nested as original crew size increases.
			local maximumUnits = math.min(maxUnits, maxRequired - reservedUnits)
			reservedUnits += maximumUnits
			reservedIds[socket.id] = true
			table.insert(reservedPositions, Vector2.new(socket.x, socket.z))
			addSectorUnits(maximumSectorUnits, "Coal", socket.sectorId, maximumUnits)
			local soloUnits = math.min(maximumUnits, remainingSoloUnits)
			if soloUnits > 0 then
				addSectorUnits(soloSectorUnits, "Coal", socket.sectorId, soloUnits)
				remainingSoloUnits -= soloUnits
			end
			local units = math.min(maximumUnits, remainingUnits)
			if units > 0 then
				local entry = makeEntry(normalizedWorldSeed, "Coal", socket, units, true, STREAM_OPENING, true)
				table.insert(resources, entry)
				roles[entry.id] = "Opening"
				socketIdsByResourceId[entry.id] = socket.id
				remainingUnits -= units
			end
		end
		local ordinarySockets: { SocketCandidate } = {}
		for _, socket in sockets do
			if not reservedIds[socket.id] and not tooClose(socket, reservedPositions, minimumSpacing) then
				table.insert(ordinarySockets, socket)
			end
		end
		for _, resourceType in RESOURCE_ORDER do
			orderedByResource[resourceType] =
				buildSocketOrder(normalizedWorldSeed, resourceType, ordinarySockets, options, true)
			unrestrictedOrderedByResource[resourceType] =
				buildSocketOrder(normalizedWorldSeed, resourceType, ordinarySockets, options, false)
		end
		materialAllocationOrder = buildMaterialAllocationOrder(orderedByResource)
	end

	for _, resourceType in materialAllocationOrder do
		local maximumTarget = maximumDemand.guaranteedYieldByResource[resourceType] or 0
		local maximumPlan = makePlan(
			resourceType,
			orderedByResource[resourceType],
			maximumTarget,
			reservedIds,
			reservedPositions,
			minimumSpacing
		)
		for _, socket in maximumPlan.sockets do
			reservedIds[socket.id] = true
			table.insert(reservedPositions, Vector2.new(socket.x, socket.z))
		end
		for index, socket in maximumPlan.sockets do
			addSectorUnits(maximumSectorUnits, resourceType, socket.sectorId, maximumPlan.units[index] or 3)
		end
		local soloPlan = prefixPlan(resourceType, maximumPlan, soloDemand.guaranteedYieldByResource[resourceType] or 0)
		local soloRevealLevels: { [number]: boolean } = {}
		for index, socket in soloPlan.sockets do
			addSectorUnits(soloSectorUnits, resourceType, socket.sectorId, soloPlan.units[index] or 3)
			soloRevealLevels[socket.revealLevel] = true
		end
		soloMaterialRevealLevelsByResource[resourceType] = soloRevealLevels

		local currentPlan = prefixPlan(resourceType, maximumPlan, demand.guaranteedYieldByResource[resourceType] or 0)
		local currentRevealLevels: { [number]: boolean } = {}
		for index, socket in currentPlan.sockets do
			local entry = makeEntry(
				normalizedWorldSeed,
				resourceType,
				socket,
				currentPlan.units[index] or 3,
				true,
				STREAM_GUARANTEED
			)
			table.insert(resources, entry)
			roles[entry.id] = "Material"
			socketIdsByResourceId[entry.id] = socket.id
			currentRevealLevels[socket.revealLevel] = true
		end
		currentMaterialRevealLevelsByResource[resourceType] = currentRevealLevels
	end

	-- Protect the per-resource and per-level bonus floor before fuel reserve
	-- placement. Fuel can use the remaining unrestricted outer sockets, but it
	-- must not consume the only deterministic way to satisfy the 30% content
	-- contract for a material.
	local protectedBonusChoices: { BonusChoice } = {}
	local protectedBonusIds: { [string]: boolean } = {}
	local protectedBonusPositions: { Vector2 } = {}
	local protectedBonusYieldByResource: { [string]: number } = {}
	local protectedBonusCountByLevel: { [number]: number } = {}
	local preFuelBonusChoices =
		buildBonusChoices(normalizedWorldSeed, sockets, reservedIds, reservedPositions, minimumSpacing)
	local preFuelBonusChoicesByResource: { [string]: { BonusChoice } } = {}
	for _, resourceType in RESOURCE_ORDER do
		preFuelBonusChoicesByResource[resourceType] = {}
	end
	for _, choice in preFuelBonusChoices do
		table.insert(preFuelBonusChoicesByResource[choice.resourceType], choice)
	end
	local function protectBonus(choice: BonusChoice): boolean
		if
			reservedIds[choice.socket.id]
			or protectedBonusIds[choice.socket.id]
			or tooClose(choice.socket, reservedPositions, minimumSpacing)
			or tooClose(choice.socket, protectedBonusPositions, minimumSpacing)
		then
			return false
		end
		protectedBonusIds[choice.socket.id] = true
		table.insert(protectedBonusPositions, Vector2.new(choice.socket.x, choice.socket.z))
		table.insert(protectedBonusChoices, choice)
		protectedBonusYieldByResource[choice.resourceType] = (protectedBonusYieldByResource[choice.resourceType] or 0)
			+ choice.units
		protectedBonusCountByLevel[choice.socket.revealLevel] = (
			protectedBonusCountByLevel[choice.socket.revealLevel] or 0
		) + 1
		return true
	end

	local protectedCursorByResource: { [string]: number } = {}
	local function protectResourceTargets(targetDemand: ResourceDemandSummary)
		local protectedProgress = true
		while protectedProgress do
			protectedProgress = false
			for _, resourceType in materialAllocationOrder do
				local target = targetDemand.bonusYieldByResource[resourceType] or 0
				if (protectedBonusYieldByResource[resourceType] or 0) < target then
					local choices = preFuelBonusChoicesByResource[resourceType]
					local cursor = protectedCursorByResource[resourceType] or 1
					while cursor <= #choices do
						local choice = choices[cursor]
						cursor += 1
						if protectBonus(choice) then
							protectedProgress = true
							break
						end
					end
					protectedCursorByResource[resourceType] = cursor
				end
			end
		end
	end
	-- Material planning now retains every configured continuation itself. Keep
	-- this pass as defensive Bonus redundancy for older/custom demand inputs.
	for _, resourceType in materialAllocationOrder do
		local soloRevealLevels = soloMaterialRevealLevelsByResource[resourceType] or {}
		for _, continuationLevel in getContinuationLevels(resourceType) do
			if not soloRevealLevels[continuationLevel] then
				for _, choice in preFuelBonusChoicesByResource[resourceType] do
					if choice.socket.revealLevel == continuationLevel and protectBonus(choice) then
						break
					end
				end
			end
		end
	end
	for level = 1, 5 do
		local requiredCount = BONUS_COUNTS[level] or 0
		for _, choice in preFuelBonusChoices do
			if (protectedBonusCountByLevel[level] or 0) >= requiredCount then
				break
			end
			if choice.socket.revealLevel == level then
				protectBonus(choice)
			end
		end
	end
	protectResourceTargets(soloDemand)
	protectResourceTargets(maximumDemand)

	local fuelCandidates: { BonusChoice } = {}
	for _, resourceType in RESOURCE_ORDER do
		if (fuelRawPerUnit[resourceType] or 0) > 0 then
			for _, socket in unrestrictedOrderedByResource[resourceType] do
				if
					not reservedIds[socket.id]
					and not protectedBonusIds[socket.id]
					and not tooClose(socket, reservedPositions, minimumSpacing)
					and not tooClose(socket, protectedBonusPositions, minimumSpacing)
				then
					table.insert(fuelCandidates, {
						resourceType = resourceType,
						socket = socket,
						units = 3,
						rank = rankFor(normalizedWorldSeed, STREAM_FUEL, resourceType, socket.id),
					})
				end
			end
		end
	end
	table.sort(fuelCandidates, function(a, b)
		local aMaxShare = math.max(
			projectedSectorShare(maximumSectorUnits[a.resourceType], a.socket.sectorId, a.units),
			projectedSectorShare(soloSectorUnits[a.resourceType], a.socket.sectorId, a.units)
		)
		local bMaxShare = math.max(
			projectedSectorShare(maximumSectorUnits[b.resourceType], b.socket.sectorId, b.units),
			projectedSectorShare(soloSectorUnits[b.resourceType], b.socket.sectorId, b.units)
		)
		return if math.abs(aMaxShare - bMaxShare) <= EPSILON
			then if a.rank == b.rank then a.socket.id < b.socket.id else a.rank < b.rank
			else aMaxShare < bMaxShare
	end)

	local fuelRawYield = 0
	local guaranteedYieldBeforeBonus = 0
	-- Fuel is shared demand. Use the same solo material floor for every party
	-- so larger crews retain the fuel sockets selected for smaller crews.
	for _, sectors in soloSectorUnits do
		for _, units in sectors do
			guaranteedYieldBeforeBonus += units
		end
	end
	local protectedBonusYield = 0
	for _, choice in protectedBonusChoices do
		protectedBonusYield += choice.units
	end
	local minimumGuaranteedRatio = ALLOCATION.GUARANTEED_RATIO - ALLOCATION.RATIO_TOLERANCE
	local function protectedRatioSatisfied(): boolean
		local total = guaranteedYieldBeforeBonus + protectedBonusYield
		return total <= 0 or guaranteedYieldBeforeBonus / total >= minimumGuaranteedRatio - EPSILON
	end
	local function reserveFuel(choice: BonusChoice): boolean
		if
			reservedIds[choice.socket.id]
			or protectedBonusIds[choice.socket.id]
			or tooClose(choice.socket, reservedPositions, minimumSpacing)
			or tooClose(choice.socket, protectedBonusPositions, minimumSpacing)
		then
			return false
		end
		local maximumProjected =
			projectedSectorShare(maximumSectorUnits[choice.resourceType], choice.socket.sectorId, choice.units)
		local soloProjected =
			projectedSectorShare(soloSectorUnits[choice.resourceType], choice.socket.sectorId, choice.units)
		if
			maximumProjected > ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON
			or soloProjected > ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON
		then
			return false
		end
		local entry =
			makeEntry(normalizedWorldSeed, choice.resourceType, choice.socket, choice.units, true, STREAM_FUEL)
		table.insert(resources, entry)
		roles[entry.id] = "FuelReserve"
		socketIdsByResourceId[entry.id] = choice.socket.id
		reservedIds[choice.socket.id] = true
		table.insert(reservedPositions, Vector2.new(choice.socket.x, choice.socket.z))
		addSectorUnits(maximumSectorUnits, choice.resourceType, choice.socket.sectorId, choice.units)
		addSectorUnits(soloSectorUnits, choice.resourceType, choice.socket.sectorId, choice.units)
		fuelRawYield += (fuelRawPerUnit[choice.resourceType] or 0) * choice.units
		guaranteedYieldBeforeBonus += choice.units
		return true
	end
	for _, choice in fuelCandidates do
		if fuelRawYield + EPSILON >= demand.targetFuelRawYield and protectedRatioSatisfied() then
			break
		end
		reserveFuel(choice)
	end

	local guaranteedYieldUnits = 0
	for _, entry in resources do
		guaranteedYieldUnits += entry.yieldUnits
	end
	local targetBonusYield =
		math.ceil(guaranteedYieldUnits * ALLOCATION.BONUS_RATIO / ALLOCATION.GUARANTEED_RATIO - EPSILON)
	local maximumGuaranteedYieldUnits = 0
	for _, sectors in maximumSectorUnits do
		for _, units in sectors do
			maximumGuaranteedYieldUnits += units
		end
	end
	local maximumTargetBonusYield =
		math.ceil(maximumGuaranteedYieldUnits * ALLOCATION.BONUS_RATIO / ALLOCATION.GUARANTEED_RATIO - EPSILON)
	local bonusChoices = buildBonusChoices(normalizedWorldSeed, sockets, reservedIds, reservedPositions, minimumSpacing)
	local bonusChoicesByResource: { [string]: { BonusChoice } } = {}
	for _, resourceType in RESOURCE_ORDER do
		bonusChoicesByResource[resourceType] = {}
	end
	for _, choice in bonusChoices do
		table.insert(bonusChoicesByResource[choice.resourceType], choice)
	end

	local maximumBonusPlan: { BonusChoice } = {}
	local maximumBonusYield = 0
	local maximumBonusYieldByResource: { [string]: number } = {}
	local maximumBonusCountByLevel: { [number]: number } = {}
	local function reserveBonus(choice: BonusChoice): boolean
		if reservedIds[choice.socket.id] or tooClose(choice.socket, reservedPositions, minimumSpacing) then
			return false
		end
		reservedIds[choice.socket.id] = true
		table.insert(reservedPositions, Vector2.new(choice.socket.x, choice.socket.z))
		table.insert(maximumBonusPlan, choice)
		maximumBonusYield += choice.units
		maximumBonusYieldByResource[choice.resourceType] = (maximumBonusYieldByResource[choice.resourceType] or 0)
			+ choice.units
		maximumBonusCountByLevel[choice.socket.revealLevel] = (maximumBonusCountByLevel[choice.socket.revealLevel] or 0)
			+ 1
		return true
	end
	for _, choice in protectedBonusChoices do
		if not reserveBonus(choice) then
			error(`[ResourceAllocator] Protected bonus socket {choice.socket.id} became unavailable`, 2)
		end
	end

	local bonusChoiceCursorByResource: { [string]: number } = {}
	local madeProgress = true
	while madeProgress do
		madeProgress = false
		for _, resourceType in materialAllocationOrder do
			local maximumTarget = maximumDemand.bonusYieldByResource[resourceType] or 0
			if (maximumBonusYieldByResource[resourceType] or 0) < maximumTarget then
				local choices = bonusChoicesByResource[resourceType]
				local cursor = bonusChoiceCursorByResource[resourceType] or 1
				while cursor <= #choices do
					local choice = choices[cursor]
					cursor += 1
					if reserveBonus(choice) then
						madeProgress = true
						break
					end
				end
				bonusChoiceCursorByResource[resourceType] = cursor
			end
		end
	end

	for level = 1, 5 do
		local requiredCount = BONUS_COUNTS[level] or 0
		for _, choice in bonusChoices do
			if (maximumBonusCountByLevel[level] or 0) >= requiredCount then
				break
			end
			if choice.socket.revealLevel == level then
				reserveBonus(choice)
			end
		end
	end
	for _, choice in bonusChoices do
		if maximumBonusYield >= maximumTargetBonusYield then
			break
		end
		reserveBonus(choice)
	end

	local bonusYield = 0
	local bonusYieldByResource: { [string]: number } = {}
	local bonusCountByLevel: { [number]: number } = {}
	local bonusRevealLevelsByResource: { [string]: { [number]: boolean } } = {}
	local function currentBonusRequirementsMet(): boolean
		if bonusYield < targetBonusYield then
			return false
		end
		for _, resourceType in RESOURCE_ORDER do
			if (bonusYieldByResource[resourceType] or 0) < (demand.bonusYieldByResource[resourceType] or 0) then
				return false
			end
			local materialRevealLevels = currentMaterialRevealLevelsByResource[resourceType] or {}
			local bonusRevealLevels = bonusRevealLevelsByResource[resourceType] or {}
			for _, continuationLevel in getContinuationLevels(resourceType) do
				if not materialRevealLevels[continuationLevel] and not bonusRevealLevels[continuationLevel] then
					return false
				end
			end
		end
		for level = 1, 5 do
			if (bonusCountByLevel[level] or 0) < (BONUS_COUNTS[level] or 0) then
				return false
			end
		end
		return true
	end

	for _, choice in maximumBonusPlan do
		local entry =
			makeEntry(normalizedWorldSeed, choice.resourceType, choice.socket, choice.units, false, STREAM_BONUS)
		table.insert(resources, entry)
		roles[entry.id] = "Bonus"
		socketIdsByResourceId[entry.id] = choice.socket.id
		bonusYield += choice.units
		bonusYieldByResource[choice.resourceType] = (bonusYieldByResource[choice.resourceType] or 0) + choice.units
		bonusCountByLevel[choice.socket.revealLevel] = (bonusCountByLevel[choice.socket.revealLevel] or 0) + 1
		local revealLevels = bonusRevealLevelsByResource[choice.resourceType]
		if revealLevels == nil then
			revealLevels = {}
			bonusRevealLevelsByResource[choice.resourceType] = revealLevels
		end
		revealLevels[choice.socket.revealLevel] = true
		if currentBonusRequirementsMet() then
			break
		end
	end

	local function currentGuaranteedRatio(): number
		local guaranteedUnits = 0
		local totalUnits = 0
		for _, entry in resources do
			totalUnits += entry.yieldUnits
			if entry.guaranteed then
				guaranteedUnits += entry.yieldUnits
			end
		end
		return if totalUnits <= 0 then 1 else guaranteedUnits / totalUnits
	end
	for _, choice in fuelCandidates do
		if currentGuaranteedRatio() >= minimumGuaranteedRatio - EPSILON then
			break
		end
		reserveFuel(choice)
	end

	table.sort(resources, function(a, b)
		if a.guaranteed ~= b.guaranteed then
			return a.guaranteed
		end
		if a.resourceType ~= b.resourceType then
			return a.resourceType < b.resourceType
		end
		return a.id < b.id
	end)
	table.freeze(resources)
	table.freeze(roles)
	table.freeze(socketIdsByResourceId)

	local validationOptions: AllocationOptions = table.clone(options)
	validationOptions.worldSeed = normalizedWorldSeed
	validationOptions.demandModel = demand
	validationOptions.resourceRolesById = roles
	validationOptions.fuelRawPerYieldUnit = fuelRawPerUnit
	local report = ResourceAllocator.BuildReport(resources, validationOptions)
	local validation = ResourceAllocator.Validate(resources, validationOptions)
	local materialReserved: { [string]: number } = {}
	for _, entry in resources do
		if roles[entry.id] == "Material" then
			materialReserved[entry.resourceType] = (materialReserved[entry.resourceType] or 0) + entry.yieldUnits
		end
	end
	local achieved: AchievedGuarantees = {
		guaranteedYieldByResource = report.guaranteedYieldByResource,
		bonusYieldByResource = report.bonusYieldByResource,
		materialReservedYieldByResource = table.freeze(materialReserved),
		fuelRawYield = report.fuelRawYield,
		targetFuelRawYield = demand.targetFuelRawYield,
	}
	local result: AllocationResult = {
		resources = resources,
		demand = demand,
		achievedGuarantees = table.freeze(achieved),
		resourceRolesById = roles,
		socketIdsByResourceId = socketIdsByResourceId,
		rejectedSocketCount = rejectedSocketCount,
		report = report,
		validation = validation,
	}
	return table.freeze(result)
end

return table.freeze(ResourceAllocator)
