--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RegionCatalog = require(ReplicatedStorage.Shared.Config.RegionCatalog)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local ResourceAllocator = require(script.Parent.Parent.Modules.ResourceAllocator)

type SocketCandidate = ResourceAllocator.SocketCandidate
type ResourceEntry = ResourceAllocator.ResourceEntry
type ResourceDemandSummary = ResourceAllocator.ResourceDemandSummary
type AllocationOptions = ResourceAllocator.AllocationOptions
type AllocationResult = ResourceAllocator.AllocationResult

export type RunOptions = {
	seedCount: number?,
}

export type TestReport = {
	seedPairsTested: number,
	allocationsTested: number,
	resourcesValidated: number,
	determinismCasesTested: number,
	geographyCasesTested: number,
	softlockCasesTested: number,
	radiusBoundaryCasesTested: number,
	elapsedSeconds: number,
}

local ResourceAllocationTests = {}

local BASELINE_SEED = 104729
local DEFAULT_SEED_COUNT = 100
local SECTOR_COUNT = 12
local CENTER = Vector2.zero
local DEFINITIONS: { [string]: any } = ResourceCatalog.DEFINITIONS :: any
local RESOURCE_ORDER: { string } = ResourceCatalog.ORDER :: any
local ACCESSIBILITY: any = ResourceCatalog.ACCESSIBILITY
local ALLOCATION: any = ResourceCatalog.ALLOCATION
local CRIMSONITE: any = ResourceCatalog.CRIMSONITE
local REGIONS: any = RegionCatalog
local EPSILON = 1e-5

local function fail(message: string): never
	error(`[ResourceAllocationTests] {message}`, 3)
end

local function expect(condition: boolean, message: string)
	if not condition then
		fail(message)
	end
end

local function expectNear(actual: number, expected: number, tolerance: number, label: string)
	if math.abs(actual - expected) > tolerance then
		fail(`{label}: expected {expected}, got {actual}`)
	end
end

local function issueSummary(result: AllocationResult): string
	local parts: { string } = {}
	for index, issue in result.validation.issues do
		if index > 8 then
			table.insert(parts, `... {#result.validation.issues - 8} more`)
			break
		end
		table.insert(parts, `{issue.code}: {issue.message}`)
	end
	return table.concat(parts, "; ")
end

local function habitatFor(resourceType: string, ordinal: number): string
	local definition = DEFINITIONS[resourceType]
	local primary: { string } = definition.primaryHabitats
	local secondary: { string } = definition.secondaryHabitats
	if resourceType == "Crimsonite" then
		return if ordinal % 3 == 1 then CRIMSONITE.PRIMARY_HABITAT else CRIMSONITE.BACKUP_HABITAT
	end
	if ordinal % 4 == 0 then
		return secondary[((ordinal - 1) % #secondary) + 1]
	end
	return primary[((ordinal - 1) % #primary) + 1]
end

local function buildSyntheticSockets(): { SocketCandidate }
	local sockets: { SocketCandidate } = {}
	-- Independent level-one witnesses include room for the opening supply while
	-- leaving the ordinary progression introduction untouched.
	for index = 1, 3 do
		local angle = math.rad(15 + (index - 1) * 120)
		table.insert(
			sockets,
			table.freeze({
				id = `OpeningCoal-{index}`,
				formationId = `OpeningCoalFormation-{index}`,
				targetResourceType = "Coal",
				habitat = "DarkRegolithBasin",
				revealLevel = 1,
				sectorId = string.format("Sector-%02d", 1 + (index - 1) * 4),
				x = math.cos(angle) * 110,
				z = math.sin(angle) * 110,
				yawRadians = angle,
				slopeDegrees = 4,
				standingRadiusStuds = 9,
			})
		)
	end
	local levelRadius = { 170, 340, 520, 700, 850 }
	for resourceIndex, resourceType in RESOURCE_ORDER do
		local definition = DEFINITIONS[resourceType]
		for revealLevel = definition.firstReliableLevel, 5 do
			for sectorIndex = 1, SECTOR_COUNT do
				for copyIndex = 1, 3 do
					local angle = (sectorIndex - 0.5) / SECTOR_COUNT * math.pi * 2 + (copyIndex - 2) * 0.075
					local radius = levelRadius[revealLevel] + (resourceIndex - 1) * 14
					local x = math.cos(angle) * radius
					local z = math.sin(angle) * radius
					local habitatOrdinal = sectorIndex + copyIndex + revealLevel
					local socket: SocketCandidate = {
						id = string.format(
							"Synthetic-%s-L%d-S%02d-C%d",
							resourceType,
							revealLevel,
							sectorIndex,
							copyIndex
						),
						formationId = string.format(
							"Formation-%s-L%d-S%02d-C%d",
							resourceType,
							revealLevel,
							sectorIndex,
							copyIndex
						),
						habitat = habitatFor(resourceType, habitatOrdinal),
						revealLevel = revealLevel,
						sectorId = string.format("Sector-%02d", sectorIndex),
						x = x,
						z = z,
						yawRadians = angle + math.pi * 0.5,
						slopeDegrees = 4 + ((sectorIndex + copyIndex + resourceIndex) % 8),
						standingRadiusStuds = 8 + (copyIndex % 3),
					}
					table.insert(sockets, table.freeze(socket))
				end
			end
		end
	end
	return table.freeze(sockets)
end

type SocketConflict = {
	first: string,
	second: string,
}

local function buildDuplicateDenseSockets(sockets: { SocketCandidate }): ({ SocketCandidate }, { SocketConflict })
	local result: { SocketCandidate } = {}
	for _, socket in sockets do
		if string.find(socket.id, "Synthetic-Iron-", 1, true) == nil or socket.revealLevel >= 3 then
			table.insert(result, socket)
		end
	end

	local conflicts: { SocketConflict } = {}
	local anchors = {
		Vector2.new(1100, 0),
		Vector2.new(-550, 952),
		Vector2.new(-550, -952),
	}
	local offsets = {
		Vector2.zero,
		Vector2.new(2, 0),
		Vector2.new(30, 0),
		Vector2.new(0, 30),
		Vector2.new(30, 30),
	}
	for sectorIndex, anchor in anchors do
		local rankedIds: { { id: string, rank: number } } = {}
		for ordinal = 1, #offsets do
			local id = string.format("Dense-Iron-S%02d-R%02d", sectorIndex, ordinal)
			table.insert(rankedIds, {
				id = id,
				rank = SeedUtil.DeriveSeed(BASELINE_SEED, `ResourceAllocator:Guaranteed:Iron:{id}`),
			})
		end
		table.sort(rankedIds, function(a, b)
			return if a.rank == b.rank then a.id < b.id else a.rank < b.rank
		end)
		table.insert(conflicts, {
			first = rankedIds[1].id,
			second = rankedIds[2].id,
		})
		for rankIndex, ranked in rankedIds do
			local point = anchor + offsets[rankIndex]
			local socket: SocketCandidate = {
				id = ranked.id,
				formationId = `DenseIronFormation-{sectorIndex}-{rankIndex}`,
				habitat = "BasaltRidge",
				revealLevel = if sectorIndex == 1 then 1 else 2,
				sectorId = string.format("DenseSector-%02d", sectorIndex),
				x = point.X,
				z = point.Y,
				yawRadians = 0,
				slopeDegrees = 5,
				standingRadiusStuds = 10,
			}
			table.insert(result, table.freeze(socket))
		end
	end
	return table.freeze(result), table.freeze(conflicts)
end

local function buildRaidRoutes(): { any }
	local routes: { any } = {}
	for routeIndex = 1, 6 do
		local angle = (routeIndex - 1) / 6 * math.pi * 2
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		table.insert(routes, {
			id = `SyntheticRoute-{routeIndex}`,
			directionIndex = routeIndex,
			revealLevel = 5,
			widthStuds = 8,
			points = {
				{ x = direction.X * 120, z = direction.Y * 120, targetY = 16 },
				{ x = direction.X * 1024, z = direction.Y * 1024, targetY = 16 },
			},
			maximumSlopeDegrees = 18,
			slopeValidated = true,
			obstructionStatus = "Clear",
		})
	end
	return routes
end

local function buildPOIs(): { any }
	return {
		{
			instanceId = "SyntheticPOI-A",
			poiId = "CargoLander",
			variantId = "Synthetic",
			assetName = "Synthetic",
			contentProfileId = "Synthetic",
			revealLevel = 3,
			localSeed = 1,
			x = math.cos(0.37) * 500,
			z = math.sin(0.37) * 500,
			yawRadians = 0,
			footprintSize = Vector2.new(36, 24),
			footprintRadius = 24,
		},
	}
end

local function sampleSurface(x: number, z: number): ResourceAllocator.SurfaceSample
	return {
		slopeDegrees = 5 + math.abs(math.sin(x * 0.0031 + z * 0.0027)) * 8,
		standingRadiusStuds = 8 + math.abs(math.cos(x * 0.0019 - z * 0.0023)) * 2,
		accessible = true,
	}
end

local function buildOptions(seed: number, partySize: number, sockets: { SocketCandidate }): AllocationOptions
	return {
		worldSeed = seed,
		partySize = partySize,
		center = CENTER,
		gameConfigLike = GameConfig,
		socketCandidates = sockets,
		raidRoutes = buildRaidRoutes(),
		pois = buildPOIs(),
		sampleSurface = sampleSurface,
		raidRouteClearanceStuds = 5,
	}
end

local function buildSeeds(count: number): { number }
	local seeds = { BASELINE_SEED }
	local seen = { [BASELINE_SEED] = true }
	local ordinal = 1
	while #seeds < count do
		local seed = SeedUtil.DeriveSeed(BASELINE_SEED, `ResourceAllocationTests:Seed:{ordinal}`)
		if not seen[seed] then
			seen[seed] = true
			table.insert(seeds, seed)
		end
		ordinal += 1
	end
	return seeds
end

local function resourceMap(resources: { ResourceEntry }): { [string]: ResourceEntry }
	local result: { [string]: ResourceEntry } = {}
	for _, entry in resources do
		result[entry.id] = entry
	end
	return result
end

local function validateGeographyStable(seed: number, solo: AllocationResult, fullCrew: AllocationResult): number
	local fullById = resourceMap(fullCrew.resources)
	local compared = 0
	for _, soloEntry in solo.resources do
		local fullEntry = fullById[soloEntry.id]
		expect(fullEntry ~= nil, `seed {seed} moved or removed solo entry {soloEntry.id} for party six`)
		local matching = fullEntry :: ResourceEntry
		expectNear(matching.x, soloEntry.x, EPSILON, `seed {seed} geography X`)
		expectNear(matching.z, soloEntry.z, EPSILON, `seed {seed} geography Z`)
		expectNear(matching.yawRadians, soloEntry.yawRadians, EPSILON, `seed {seed} geography yaw`)
		expect(matching.formationId == soloEntry.formationId, `seed {seed} formation geography changed`)
		expect(matching.habitat == soloEntry.habitat, `seed {seed} habitat geography changed`)
		expect(matching.revealLevel == soloEntry.revealLevel, `seed {seed} reveal geography changed`)
		expect(matching.sectorId == soloEntry.sectorId, `seed {seed} sector geography changed`)
		compared += 1
	end
	return compared
end

local function validateResourceRules(seed: number, result: AllocationResult)
	expect(result.validation.valid, `seed {seed} allocation invalid: {issueSummary(result)}`)
	expect(result.validation.softlockFree, `seed {seed} allocation can softlock`)
	expect(
		result.achievedGuarantees.fuelRawYield + EPSILON >= result.demand.targetFuelRawYield,
		`seed {seed} fuel reserve is short`
	)
	expect(
		result.report.guaranteedRatio >= 0.65 - EPSILON and result.report.guaranteedRatio <= 0.75 + EPSILON,
		`seed {seed} guaranteed/bonus ratio drifted to {result.report.guaranteedRatio}`
	)
	local materialDepositCountByResource: { [string]: number } = {}
	local bonusDepositCountByLevel: { [number]: number } = {}
	local openingCoalYield = 0
	for _, entry in result.resources do
		local role = result.resourceRolesById[entry.id]
		if entry.openingCoal then
			expect(
				entry.resourceType == "Coal" and entry.revealLevel == 1 and entry.guaranteed,
				"opening Coal escaped first reveal"
			)
			expect((Vector2.new(entry.x, entry.z) - CENTER).Magnitude <= 128, "opening Coal exceeds camp-near reach")
			expect(role == "Opening", "opening Coal consumed the ordinary progression budget")
			local actualYieldByClass = { Small = 3, Standard = 6, Rich = 9 }
			openingCoalYield += actualYieldByClass[entry.depositClass]
		end
		if role == "Material" then
			materialDepositCountByResource[entry.resourceType] = (
				materialDepositCountByResource[entry.resourceType] or 0
			) + 1
		elseif role == "Bonus" then
			bonusDepositCountByLevel[entry.revealLevel] = (bonusDepositCountByLevel[entry.revealLevel] or 0) + 1
		end
	end
	expect(openingCoalYield >= 3 * result.demand.partySize, `seed {seed} has insufficient opening Coal for crew`)
	for _, resourceType in RESOURCE_ORDER do
		local target = result.demand.guaranteedYieldByResource[resourceType]
		local achieved = result.achievedGuarantees.materialReservedYieldByResource[resourceType] or 0
		expect(achieved >= target, `seed {seed} {resourceType} yield {achieved} is below {target}`)
		local structuralWitnessAllowance = 1
			+ ALLOCATION.MINIMUM_DISTINCT_SECTORS
			+ ALLOCATION.MINIMUM_INDEPENDENT_DEPOSITS
			+ if resourceType == "Crimsonite" then 2 else 0
		expect(
			(materialDepositCountByResource[resourceType] or 0) <= target + structuralWitnessAllowance,
			`seed {seed} {resourceType} material plan kept {materialDepositCountByResource[resourceType]} sockets for target {target} plus {structuralWitnessAllowance}`
		)
		local bonusTarget = result.demand.bonusYieldByResource[resourceType]
		local bonusAchieved = result.achievedGuarantees.bonusYieldByResource[resourceType] or 0
		expect(
			bonusAchieved >= bonusTarget,
			`seed {seed} {resourceType} bonus yield {bonusAchieved} is below {bonusTarget}`
		)
		local sectors = result.report.guaranteedYieldBySector[resourceType]
		local sectorCount = 0
		if sectors ~= nil then
			for _ in sectors do
				sectorCount += 1
			end
		end
		expect(sectorCount >= 3, `seed {seed} {resourceType} uses only {sectorCount} sectors`)
		expect(
			(result.report.maximumGuaranteedSectorShareByResource[resourceType] or 0)
				<= ALLOCATION.MAX_GUARANTEED_SECTOR_SHARE + EPSILON,
			`seed {seed} {resourceType} exceeds the sector-share cap`
		)
	end
	for revealLevel = 1, 5 do
		local requiredCount = ResourceCatalog.BONUS_DEPOSIT_COUNT_BY_LEVEL[revealLevel]
		expect(
			(bonusDepositCountByLevel[revealLevel] or 0) >= requiredCount,
			`seed {seed} level {revealLevel} bonus count is below {requiredCount}`
		)
	end
	for revealLevel = 2, 5 do
		local regionId = REGIONS.BY_LEVEL[revealLevel]
		for _, resourceType in REGIONS.DEFINITIONS[regionId].continuingResources do
			local foundMaterial = false
			for _, entry in result.resources do
				if
					entry.resourceType == resourceType
					and entry.revealLevel == revealLevel
					and entry.guaranteed
					and result.resourceRolesById[entry.id] == "Material"
				then
					foundMaterial = true
					break
				end
			end
			expect(
				foundMaterial,
				`seed {seed} level {revealLevel} does not retain {resourceType} in the guaranteed Material core`
			)
		end
	end

	local primary: ResourceEntry? = nil
	local backup: ResourceEntry? = nil
	for _, entry in result.resources do
		if entry.guaranteed and entry.resourceType == "Crimsonite" then
			if entry.habitat == CRIMSONITE.PRIMARY_HABITAT then
				primary = entry
			elseif entry.habitat == CRIMSONITE.BACKUP_HABITAT then
				backup = entry
			end
		end
	end
	expect(primary ~= nil and backup ~= nil, `seed {seed} lacks independent Crimsonite sites`)
	expect(
		(primary :: ResourceEntry).formationId ~= (backup :: ResourceEntry).formationId,
		`seed {seed} Crimsonite sites share a formation`
	)
	expect(
		(primary :: ResourceEntry).sectorId ~= (backup :: ResourceEntry).sectorId,
		`seed {seed} Crimsonite sites share a sector`
	)

	for _, entry in result.resources do
		expect(entry.slopeDegrees <= ACCESSIBILITY.MAX_SLOPE_DEGREES, `seed {seed} placed an unsafe slope`)
		expect(
			entry.standingRadiusStuds >= ACCESSIBILITY.MINIMUM_STANDING_RADIUS_STUDS,
			`seed {seed} placed without standing clearance`
		)
		expect(
			(Vector2.new(entry.x, entry.z) - CENTER).Magnitude >= ACCESSIBILITY.CAMP_CLEARANCE_STUDS,
			`seed {seed} placed inside camp clearance`
		)
	end
end

local function validateAdjacentPartyNesting(sockets: { SocketCandidate }): (number, number, number)
	local seed = 501736686
	local previous: AllocationResult? = nil
	local allocations = 0
	local resourcesValidated = 0
	local geographyCases = 0
	for partySize = 1, ALLOCATION.MAX_PARTY_SIZE do
		local current = ResourceAllocator.Allocate(buildOptions(seed, partySize, sockets))
		validateResourceRules(seed, current)
		allocations += 1
		resourcesValidated += #current.resources
		if previous ~= nil then
			local prior = previous :: AllocationResult
			local currentById = resourceMap(current.resources)
			for _, entry in prior.resources do
				local matching = currentById[entry.id]
				expect(matching ~= nil, `seed {seed} party {partySize} removed party {partySize - 1} entry {entry.id}`)
				local retained = matching :: ResourceEntry
				expect(
					current.resourceRolesById[entry.id] == prior.resourceRolesById[entry.id],
					`seed {seed} changed role for {entry.id}`
				)
				expect(retained.sourceSocketId == entry.sourceSocketId, `seed {seed} changed socket for {entry.id}`)
				expect(retained.yieldUnits >= entry.yieldUnits, `seed {seed} reduced yield for {entry.id}`)
				expectNear(retained.x, entry.x, EPSILON, `seed {seed} geography X`)
				expectNear(retained.z, entry.z, EPSILON, `seed {seed} geography Z`)
				expectNear(retained.yawRadians, entry.yawRadians, EPSILON, `seed {seed} geography yaw`)
				expect(retained.formationId == entry.formationId, `seed {seed} changed formation for {entry.id}`)
				expect(retained.habitat == entry.habitat, `seed {seed} changed habitat for {entry.id}`)
				expect(retained.revealLevel == entry.revealLevel, `seed {seed} changed reveal level for {entry.id}`)
				expect(retained.sectorId == entry.sectorId, `seed {seed} changed sector for {entry.id}`)
				geographyCases += 1
			end
			for _, resourceType in RESOURCE_ORDER do
				expect(
					(current.report.guaranteedYieldByResource[resourceType] or 0)
						>= (prior.report.guaranteedYieldByResource[resourceType] or 0),
					`seed {seed} party {partySize} reduced guaranteed {resourceType} yield`
				)
				expect(
					(current.report.bonusYieldByResource[resourceType] or 0)
						>= (prior.report.bonusYieldByResource[resourceType] or 0),
					`seed {seed} party {partySize} reduced bonus {resourceType} yield`
				)
			end
			expect(
				current.report.fuelRawYield >= prior.report.fuelRawYield,
				`seed {seed} party {partySize} reduced fuel reserve`
			)
		end
		previous = current
	end
	return allocations, resourcesValidated, geographyCases
end

local function validateDemandModel()
	local solo = ResourceAllocator.BuildDemandModel(GameConfig, 1)
	local fullCrew = ResourceAllocator.BuildDemandModel(GameConfig, 6)
	for partySize, expectedTier in { "Solo", "SmallCrew", "SmallCrew", "LargeCrew", "LargeCrew", "FullCrew" } do
		local demand = ResourceAllocator.BuildDemandModel(GameConfig, partySize)
		expect(
			demand.partySizeTier == expectedTier,
			`party {partySize} mapped to {demand.partySizeTier}, not {expectedTier}`
		)
	end
	expect(solo.sharedFuelRawDemand == 1583, `shared raw demand drifted to {solo.sharedFuelRawDemand}`)
	expect(solo.targetFuelRawYield == 2375, `safe raw target drifted to {solo.targetFuelRawYield}`)
	-- Coal includes the Repair Hammer (2); Silver, Rosalite and Veridite are the Scanner,
	-- Flare and Med Gel.
	for materialId, perPlayerCost in
		{ Coal = 18, Iron = 10, Lunacite = 7, Crimsonite = 2, Silver = 2, Rosalite = 1, Veridite = 1 } :: { [string]: number }
	do
		expect(solo.perPlayerRecipeDemand[materialId] == perPlayerCost, `{materialId} recipe demand changed`)
		expect(
			solo.guaranteedYieldByResource[materialId] >= math.ceil(perPlayerCost * 1.5),
			`solo {materialId} cannot fund a full upgrade path`
		)
		expect(
			fullCrew.guaranteedYieldByResource[materialId] >= math.ceil(perPlayerCost * 6 * 1.5),
			`six-player {materialId} cannot fund all upgrade paths`
		)
	end
	expect(fullCrew.sharedFuelRawDemand == solo.sharedFuelRawDemand, "shared fuel demand was multiplied by party")
	expect(ResourceCatalog.DEPOSIT_CLASSES.Small.nodeSize == "Small", "Small deposit no longer maps to Small node")
	expect(
		ResourceCatalog.DEPOSIT_CLASSES.Standard.nodeSize == "Medium",
		"Standard deposit no longer maps to Medium node"
	)
	expect(ResourceCatalog.DEPOSIT_CLASSES.Rich.nodeSize == "Large", "Rich deposit no longer maps to Large node")
	expect(ResourceCatalog.DEPOSIT_CLASSES.Small.integerRewardMultiplier == 1, "Small reward multiplier changed")
	expect(ResourceCatalog.DEPOSIT_CLASSES.Standard.integerRewardMultiplier == 2, "Standard reward multiplier changed")
	expect(ResourceCatalog.DEPOSIT_CLASSES.Rich.integerRewardMultiplier == 3, "Rich reward multiplier changed")
end

local function validateSoftlockFailure(baseline: AllocationResult, baselineOptions: AllocationOptions): number
	local withoutFuel: { ResourceEntry } = {}
	local remainingRoles: { [string]: ResourceAllocator.ResourceRole } = {}
	for _, entry in baseline.resources do
		if baseline.resourceRolesById[entry.id] ~= "FuelReserve" then
			table.insert(withoutFuel, entry)
			remainingRoles[entry.id] = baseline.resourceRolesById[entry.id]
		end
	end
	local validationOptions: AllocationOptions = table.clone(baselineOptions)
	validationOptions.demandModel = baseline.demand
	validationOptions.resourceRolesById = remainingRoles
	local validation = ResourceAllocator.Validate(withoutFuel, validationOptions)
	expect(not validation.valid, "fuel-depleted allocation unexpectedly validated")
	expect(not validation.softlockFree, "fuel-depleted allocation was marked softlock-free")
	local foundFuelShortfall = false
	for _, issue in validation.issues do
		if issue.code == "FUEL_SHORTFALL" then
			foundFuelShortfall = true
			break
		end
	end
	expect(foundFuelShortfall, "fuel-depleted validation did not report FUEL_SHORTFALL")

	local withoutCrimson: { ResourceEntry } = {}
	local crimsonRoles: { [string]: ResourceAllocator.ResourceRole } = {}
	for _, entry in baseline.resources do
		if entry.resourceType ~= "Crimsonite" then
			table.insert(withoutCrimson, entry)
			crimsonRoles[entry.id] = baseline.resourceRolesById[entry.id]
		end
	end
	validationOptions.resourceRolesById = crimsonRoles
	local crimsonValidation = ResourceAllocator.Validate(withoutCrimson, validationOptions)
	expect(not crimsonValidation.valid, "Crimsonite-depleted allocation unexpectedly validated")
	expect(not crimsonValidation.softlockFree, "Crimsonite-depleted allocation was marked softlock-free")
	local withoutOpening: { ResourceEntry } = {}
	local openingRoles: { [string]: ResourceAllocator.ResourceRole } = {}
	for _, entry in baseline.resources do
		if entry.openingCoal ~= true then
			table.insert(withoutOpening, entry)
			openingRoles[entry.id] = baseline.resourceRolesById[entry.id]
		end
	end
	validationOptions.resourceRolesById = openingRoles
	local openingValidation = ResourceAllocator.Validate(withoutOpening, validationOptions)
	expect(not openingValidation.valid and not openingValidation.softlockFree, "missing opening Coal validated")
	local foundOpeningShortfall = false
	for _, issue in openingValidation.issues do
		if issue.code == "OPENING_COAL_SHORTFALL" then
			foundOpeningShortfall = true
		end
	end
	expect(foundOpeningShortfall, "missing opening Coal did not report its separate budget shortfall")
	return 3
end

local function validateTargetedSocketMismatch()
	local socket: SocketCandidate = table.freeze({
		id = "SharedHabitatTargetedSocket",
		formationId = "SharedHabitatFormation",
		habitat = "DrillSiteChamber",
		targetResourceType = "Bismuth",
		revealLevel = 3,
		sectorId = "Sector-04",
		x = 400,
		z = 400,
		yawRadians = 0,
		slopeDegrees = 5,
		standingRadiusStuds = 8,
	})
	local forgedEntry: ResourceEntry = {
		id = "ForgedVeriditeTargetClaim",
		resourceType = "Veridite",
		depositClass = "Small",
		placementMode = "Surface",
		sourceSocketId = socket.id,
		x = socket.x,
		z = socket.z,
		yawRadians = socket.yawRadians,
		formationId = socket.formationId,
		habitat = socket.habitat,
		revealLevel = socket.revealLevel,
		sectorId = socket.sectorId,
		guaranteed = true,
		yieldUnits = 1,
		yieldMultiplier = 1,
		slopeDegrees = socket.slopeDegrees,
		standingRadiusStuds = socket.standingRadiusStuds,
	}
	local validationOptions = buildOptions(BASELINE_SEED, 1, { socket })
	validationOptions.raidRoutes = nil
	validationOptions.pois = nil
	local validation = ResourceAllocator.Validate({ forgedEntry }, validationOptions)
	local foundMismatch = false
	for _, issue in validation.issues do
		if issue.code == "TARGET_SOCKET_MISMATCH" and issue.resourceType == "Veridite" then
			foundMismatch = true
			break
		end
	end
	expect(foundMismatch, "shared-habitat resource escaped its targeted socket lock")
end

local function validateDuplicateDenseSocketPool(sockets: { SocketCandidate }): number
	local denseSockets, conflicts = buildDuplicateDenseSockets(sockets)
	local allocationOptions = buildOptions(BASELINE_SEED, 6, denseSockets)
	-- This collision fixture deliberately removes two levels of Iron sockets.
	-- Keep its demand bounded; the full socket sweep above tests current recipes.
	local fixtureConfig = table.clone(GameConfig) :: any
	fixtureConfig.CRAFTING = { RECIPES = { CollisionFixture = { costs = { Coal = 10, Iron = 4 } } } }
	allocationOptions.gameConfigLike = fixtureConfig
	allocationOptions.raidRoutes = nil
	allocationOptions.pois = nil
	local result = ResourceAllocator.Allocate(allocationOptions)
	expect(result.validation.valid, `duplicate-dense allocation invalid: {issueSummary(result)}`)

	local selectedSocketIds: { [string]: boolean } = {}
	for resourceId, socketId in result.socketIdsByResourceId do
		selectedSocketIds[socketId] = true
	end
	local conflictMembersSelected = 0
	for _, conflict in conflicts do
		local firstSelected = selectedSocketIds[conflict.first] == true
		local secondSelected = selectedSocketIds[conflict.second] == true
		if firstSelected or secondSelected then
			conflictMembersSelected += 1
		end
		expect(
			not (firstSelected and secondSelected),
			`allocator selected overlapping sockets {conflict.first} and {conflict.second}`
		)
	end
	expect(conflictMembersSelected > 0, "duplicate-dense regression did not exercise a conflict pair")
	return #result.resources
end

local function validateBonusShortfallFailure(baseline: AllocationResult, baselineOptions: AllocationOptions)
	local withoutLunaciteBonus: { ResourceEntry } = {}
	local remainingRoles: { [string]: ResourceAllocator.ResourceRole } = {}
	for _, entry in baseline.resources do
		if entry.guaranteed or entry.resourceType ~= "Lunacite" then
			table.insert(withoutLunaciteBonus, entry)
			remainingRoles[entry.id] = baseline.resourceRolesById[entry.id]
		end
	end
	local validationOptions: AllocationOptions = table.clone(baselineOptions)
	validationOptions.demandModel = baseline.demand
	validationOptions.resourceRolesById = remainingRoles
	local validation = ResourceAllocator.Validate(withoutLunaciteBonus, validationOptions)
	expect(not validation.valid, "Lunacite-bonus-depleted allocation unexpectedly validated")
	local foundBonusShortfall = false
	for _, issue in validation.issues do
		if issue.code == "BONUS_SHORTFALL" and issue.resourceType == "Lunacite" then
			foundBonusShortfall = true
			break
		end
	end
	expect(foundBonusShortfall, "Lunacite-bonus-depleted validation did not report BONUS_SHORTFALL")
end

local function validateGuaranteedRadiusBoundary(sockets: { SocketCandidate }): number
	local maximumGuaranteedRadiusByLevel = {
		[1] = 200,
		[2] = 430,
		[3] = 620,
		[4] = 820,
		[5] = 980,
	}
	local boundarySockets: { SocketCandidate } = {}
	for _, socket in sockets do
		if string.find(socket.id, "Synthetic-Gold-", 1, true) == nil then
			table.insert(boundarySockets, socket)
		end
	end

	local outerSocketIds: { [string]: boolean } = {}
	for index, angle in { math.rad(30), math.rad(150), math.rad(270) } do
		local socketId = string.format("Outside-Gold-L4-S%02d", index)
		local socket: SocketCandidate = {
			id = socketId,
			formationId = `OutsideGoldFormation-{index}`,
			habitat = "CentralUplift",
			revealLevel = 4,
			sectorId = string.format("OutsideSector-%02d", index * 4 - 2),
			x = math.cos(angle) * 900,
			z = math.sin(angle) * 900,
			yawRadians = angle + math.pi * 0.5,
			slopeDegrees = 5,
			standingRadiusStuds = 10,
		}
		outerSocketIds[socketId] = true
		table.insert(boundarySockets, table.freeze(socket))
	end
	local frozenBoundarySockets = table.freeze(boundarySockets)
	local frozenMaximumGuaranteedRadiusByLevel = table.freeze(maximumGuaranteedRadiusByLevel)

	local baselineDemand = ResourceAllocator.BuildDemandModel(GameConfig, 1)
	local function buildBoundaryDemand(goldMaterialTarget: number, goldBonusTarget: number): ResourceDemandSummary
		local guaranteedYieldByResource = table.clone(baselineDemand.guaranteedYieldByResource)
		guaranteedYieldByResource.Gold = goldMaterialTarget
		local bonusYieldByResource = table.clone(baselineDemand.bonusYieldByResource)
		bonusYieldByResource.Gold = goldBonusTarget
		return table.freeze({
			partySize = baselineDemand.partySize,
			partySizeTier = baselineDemand.partySizeTier,
			sharedFuelRawDemand = 0,
			targetFuelRawYield = 0,
			perPlayerRecipeDemand = baselineDemand.perPlayerRecipeDemand,
			guaranteedYieldByResource = table.freeze(guaranteedYieldByResource),
			bonusYieldByResource = table.freeze(bonusYieldByResource),
		})
	end
	local function allocateBoundary(demand: ResourceDemandSummary): AllocationResult
		local allocationOptions = buildOptions(BASELINE_SEED, 1, frozenBoundarySockets)
		allocationOptions.gameConfigLike = nil
		allocationOptions.demandModel = demand
		allocationOptions.fuelRawPerYieldUnit = {}
		allocationOptions.maximumGuaranteedRadiusByLevel = frozenMaximumGuaranteedRadiusByLevel
		return ResourceAllocator.Allocate(allocationOptions)
	end

	local bonusResult = allocateBoundary(buildBoundaryDemand(0, baselineDemand.bonusYieldByResource.Gold))
	local selectedOutsideBonus = false
	for _, entry in bonusResult.resources do
		local socketId = bonusResult.socketIdsByResourceId[entry.id]
		if socketId ~= nil and outerSocketIds[socketId] then
			local role = bonusResult.resourceRolesById[entry.id]
			if role == "Bonus" then
				selectedOutsideBonus = true
				expect(not entry.guaranteed, `outside socket {socketId} bonus was marked guaranteed`)
				expect(
					(Vector2.new(entry.x, entry.z) - CENTER).Magnitude
						> maximumGuaranteedRadiusByLevel[entry.revealLevel] + EPSILON,
					`outside socket {socketId} no longer exceeds its Level {entry.revealLevel} radius`
				)
			else
				expect(role ~= "Material", "zero-target outer Gold socket was reserved for material planning")
			end
		end
	end
	expect(selectedOutsideBonus, "outside Gold socket was not eligible for deterministic bonus allocation")
	expect(
		(bonusResult.achievedGuarantees.bonusYieldByResource.Gold or 0) >= bonusResult.demand.bonusYieldByResource.Gold,
		"outside Gold bonuses did not satisfy the bonus target"
	)
	expect(
		(bonusResult.achievedGuarantees.materialReservedYieldByResource.Gold or 0) == 0,
		"outside Gold sockets unexpectedly repaired guaranteed material planning"
	)

	local materialTarget = baselineDemand.guaranteedYieldByResource.Gold
	local materialResult = allocateBoundary(buildBoundaryDemand(materialTarget, 0))
	local selectedOutsideMaterial = false
	for _, entry in materialResult.resources do
		local socketId = materialResult.socketIdsByResourceId[entry.id]
		if
			socketId ~= nil
			and outerSocketIds[socketId]
			and materialResult.resourceRolesById[entry.id] == "Material"
		then
			selectedOutsideMaterial = true
		end
	end
	expect(not selectedOutsideMaterial, "outside Gold socket was selected for material planning")
	expect(
		(materialResult.achievedGuarantees.materialReservedYieldByResource.Gold or 0) == 0,
		"outside Gold socket repaired guaranteed material planning"
	)

	local foundMaterialOxygenShortfall = false
	local foundDemandShortfall = false
	for _, issue in materialResult.validation.issues do
		if issue.resourceType == "Gold" then
			if issue.code == "DEMAND_SHORTFALL" then
				foundDemandShortfall = true
			elseif issue.code == "MATERIAL_OXYGEN_SHORTFALL" then
				foundMaterialOxygenShortfall = true
			end
		end
	end
	expect(foundDemandShortfall, "outside Gold socket unexpectedly repaired DEMAND_SHORTFALL")
	expect(foundMaterialOxygenShortfall, "outside Gold socket unexpectedly repaired MATERIAL_OXYGEN_SHORTFALL")
	local foundBonusShortfall = false
	for _, issue in bonusResult.validation.issues do
		if issue.code == "BONUS_SHORTFALL" and issue.resourceType == "Gold" then
			foundBonusShortfall = true
			break
		end
	end
	expect(not foundBonusShortfall, "outside Gold sockets failed bonus validation")
	return 2
end

function ResourceAllocationTests.Run(options: RunOptions?): TestReport
	local seedCount = if options == nil or options.seedCount == nil then DEFAULT_SEED_COUNT else options.seedCount
	if seedCount < 1 or seedCount % 1 ~= 0 then
		fail("seedCount must be a positive integer")
	end
	local startedAt = os.clock()
	validateDemandModel()
	local sockets = buildSyntheticSockets()
	local seeds = buildSeeds(seedCount)
	local allocationsTested = 0
	local resourcesValidated = 0
	local geographyCases = 0
	local baselineSolo: AllocationResult? = nil
	local baselineFull: AllocationResult? = nil
	local baselineSoloOptions: AllocationOptions? = nil

	for _, seed in seeds do
		local soloOptions = buildOptions(seed, 1, sockets)
		local fullOptions = buildOptions(seed, 6, sockets)
		local solo = ResourceAllocator.Allocate(soloOptions)
		local fullCrew = ResourceAllocator.Allocate(fullOptions)
		allocationsTested += 2
		resourcesValidated += #solo.resources + #fullCrew.resources
		validateResourceRules(seed, solo)
		validateResourceRules(seed, fullCrew)
		geographyCases += validateGeographyStable(seed, solo, fullCrew)
		if seed == BASELINE_SEED then
			baselineSolo = solo
			baselineFull = fullCrew
			baselineSoloOptions = soloOptions
		end
		task.wait()
	end
	local nestedAllocations, nestedResources, nestedGeography = validateAdjacentPartyNesting(sockets)
	allocationsTested += nestedAllocations
	resourcesValidated += nestedResources
	geographyCases += nestedGeography

	expect(baselineSolo ~= nil and baselineFull ~= nil and baselineSoloOptions ~= nil, "baseline seed was not tested")
	local repeatSolo = ResourceAllocator.Allocate(buildOptions(BASELINE_SEED, 1, sockets))
	local repeatFull = ResourceAllocator.Allocate(buildOptions(BASELINE_SEED, 6, sockets))
	allocationsTested += 2
	expect(repeatSolo.report.digest == (baselineSolo :: AllocationResult).report.digest, "baseline solo digest changed")
	expect(
		repeatFull.report.digest == (baselineFull :: AllocationResult).report.digest,
		"baseline full-crew digest changed"
	)

	local formationOptions = buildOptions(BASELINE_SEED, 1, sockets)
	formationOptions.socketCandidates = nil
	formationOptions.formations = { { resourceSockets = sockets } } :: any
	local formationAllocation = ResourceAllocator.Allocate(formationOptions)
	allocationsTested += 1
	expect(
		formationAllocation.report.digest == (baselineSolo :: AllocationResult).report.digest,
		"formation socket flattening changed allocation"
	)
	resourcesValidated += validateDuplicateDenseSocketPool(sockets)
	allocationsTested += 1

	local softlockCases =
		validateSoftlockFailure(baselineSolo :: AllocationResult, baselineSoloOptions :: AllocationOptions)
	validateTargetedSocketMismatch()
	validateBonusShortfallFailure(baselineSolo :: AllocationResult, baselineSoloOptions :: AllocationOptions)
	local radiusBoundaryCases = validateGuaranteedRadiusBoundary(sockets)
	allocationsTested += radiusBoundaryCases
	local report: TestReport = table.freeze({
		seedPairsTested = seedCount,
		allocationsTested = allocationsTested,
		resourcesValidated = resourcesValidated,
		determinismCasesTested = 3,
		geographyCasesTested = geographyCases,
		softlockCasesTested = softlockCases,
		radiusBoundaryCasesTested = radiusBoundaryCases,
		elapsedSeconds = os.clock() - startedAt,
	})
	print(
		`[ResourceAllocationTests] Passed {report.seedPairsTested} solo/full-crew seed pairs, {report.resourcesValidated} resources, {report.geographyCasesTested} geography comparisons, {report.softlockCasesTested} softlock failures, and {report.radiusBoundaryCasesTested} guaranteed-radius boundary cases in {string.format(
			"%.3f",
			report.elapsedSeconds
		)}s`
	)
	return report
end

return table.freeze(ResourceAllocationTests)
