--!strict

local POICatalog = require(script.Parent.Parent.Config.POICatalog)
local SeedUtil = require(script.Parent.SeedUtil)

local POIAllocationRules = {}

export type SitePoint = { ordinal: number, x: number, z: number }
export type POISitePoint = { poiId: string, ordinal: number, x: number, z: number }
export type RescueOrdinals = { [number]: boolean }

local TWO_PI = 2 * math.pi
local TIE_TOLERANCE = POICatalog.RESCUE_SITE_TIE_TOLERANCE

local function definitionForOrdinal(poiId: string, ordinal: number): any
	local definition: any = POICatalog.DEFINITIONS[poiId]
	if definition == nil or ordinal % 1 ~= 0 or ordinal < 1 or ordinal > definition.minCount then
		error(`[POIAllocationRules] Invalid site {poiId}:{ordinal}`, 3)
	end
	return definition
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

function POIAllocationRules.GetOrdinal(poiId: string, instanceId: string): number
	local ordinal = tonumber(string.match(instanceId, "_(%d+)$"))
	if ordinal == nil or instanceId ~= `{poiId}_{string.format("%02d", ordinal)}` then
		error(`[POIAllocationRules] Invalid instance ID {instanceId} for {poiId}`, 2)
	end
	definitionForOrdinal(poiId, ordinal)
	return ordinal
end

function POIAllocationRules.GetHostFormationId(poiId: string, ordinal: number): string
	return definitionForOrdinal(poiId, ordinal).hostFormationIdsByOrdinal[ordinal]
end

-- "Formation": a named formation hosts each site (the default). "CampRing": no host; the site is
-- placed near camp once the deposits are fixed (the Crashed Probe, CrashedProbePlacement).
function POIAllocationRules.GetPlacementRule(poiId: string): "Formation" | "CampRing"
	local definition: any = POICatalog.DEFINITIONS[poiId]
	if definition == nil then
		error(`[POIAllocationRules] Unknown POI type {poiId}`, 2)
	end
	return if definition.placementRule == "CampRing" then "CampRing" else "Formation"
end

function POIAllocationRules.GetCaveId(poiId: string, ordinal: number): string?
	definitionForOrdinal(poiId, ordinal)
	if ordinal ~= 1 then
		return nil
	elseif poiId == "AbandonedDrillSite" then
		return "Cave_DrillExcavation"
	elseif poiId == "CrimsonImpactAnomaly" then
		return "Cave_CrimsonChamber"
	end
	return nil
end

-- Returns the sites indexed by ordinal, so every later scan runs in one canonical
-- order and the result cannot depend on the caller's iteration order.
local function canonicalSites(poiId: string, definition: any, sites: { SitePoint }): { SitePoint }
	if type(sites) ~= "table" or #sites ~= definition.minCount then
		error(`[POIAllocationRules] {poiId} rescue selection needs exactly {definition.minCount} sites`, 3)
	end
	local byOrdinal: { SitePoint } = {}
	for _, site in sites do
		local ordinal = site.ordinal
		if
			type(ordinal) ~= "number"
			or ordinal % 1 ~= 0
			or ordinal < 1
			or ordinal > definition.minCount
			or byOrdinal[ordinal] ~= nil
		then
			error(`[POIAllocationRules] {poiId} rescue selection has an invalid or duplicate ordinal`, 3)
		end
		if not isFiniteNumber(site.x) or not isFiniteNumber(site.z) then
			error(`[POIAllocationRules] {poiId}:{ordinal} rescue selection needs finite coordinates`, 3)
		end
		byOrdinal[ordinal] = site
	end
	return byOrdinal
end

-- A seeded rank per ordinal (lower wins). It only breaks ties, so moving a site
-- changes the choice and changing the seed alone does not, unless sites tie.
local function getTieRanks(worldSeed: number, poiId: string, siteCount: number): { number }
	local ordinals: { number } = {}
	for index = 1, siteCount do
		ordinals[index] = index
	end
	-- This namespace is independent of placements, party size, and content iteration order.
	local random = SeedUtil.NewRandom(worldSeed, `POIRescueSites:{poiId}`)
	for index = #ordinals, 2, -1 do
		local swapIndex = random:NextInteger(1, index)
		ordinals[index], ordinals[swapIndex] = ordinals[swapIndex], ordinals[index]
	end
	local ranks: { number } = {}
	for rank, ordinal in ordinals do
		ranks[ordinal] = rank
	end
	return ranks
end

local function selectNearest(sites: { SitePoint }, ranks: { number }, count: number, center: Vector2): RescueOrdinals
	local distances: { number } = {}
	for ordinal, site in sites do
		distances[ordinal] = math.sqrt((site.x - center.X) ^ 2 + (site.z - center.Y) ^ 2)
	end
	local selected: RescueOrdinals = {}
	for _ = 1, count do
		local bestOrdinal: number? = nil
		for ordinal = 1, #sites do
			if selected[ordinal] then
				continue
			end
			if bestOrdinal == nil then
				bestOrdinal = ordinal
				continue
			end
			local delta = distances[ordinal] - distances[bestOrdinal]
			if
				delta < -TIE_TOLERANCE.DISTANCE_STUDS
				or (math.abs(delta) <= TIE_TOLERANCE.DISTANCE_STUDS and ranks[ordinal] < ranks[bestOrdinal])
			then
				bestOrdinal = ordinal
			end
		end
		selected[bestOrdinal :: number] = true
	end
	return selected
end

-- Smallest wrap-aware gap between angles sorted ascending. With fewer than two
-- angles every subset spreads equally, so the seed decides.
local function minimumAngularGap(angles: { number }): number
	if #angles < 2 then
		return TWO_PI
	end
	local minimum = TWO_PI - (angles[#angles] - angles[1])
	for index = 2, #angles do
		minimum = math.min(minimum, angles[index] - angles[index - 1])
	end
	return minimum
end

local function rankKey(subset: { number }, ranks: { number }): { number }
	local key: { number } = {}
	for index, ordinal in subset do
		key[index] = ranks[ordinal]
	end
	table.sort(key)
	return key
end

local function isLowerRankKey(first: { number }, second: { number }): boolean
	for index = 1, #first do
		if first[index] ~= second[index] then
			return first[index] < second[index]
		end
	end
	return false
end

local function selectSpread(sites: { SitePoint }, ranks: { number }, count: number, center: Vector2): RescueOrdinals
	local angles: { number } = {}
	for ordinal, site in sites do
		angles[ordinal] = math.atan2(site.z - center.Y, site.x - center.X)
	end
	local bestSubset: { number }? = nil
	local bestGap = -math.huge
	local bestKey: { number } = {}
	local chosen: { number } = {}
	local function consider()
		local subsetAngles: { number } = {}
		for index, ordinal in chosen do
			subsetAngles[index] = angles[ordinal]
		end
		table.sort(subsetAngles)
		local gap = minimumAngularGap(subsetAngles)
		local key = rankKey(chosen, ranks)
		local delta = gap - bestGap
		if
			bestSubset == nil
			or delta > TIE_TOLERANCE.ANGLE_RADIANS
			or (math.abs(delta) <= TIE_TOLERANCE.ANGLE_RADIANS and isLowerRankKey(key, bestKey))
		then
			bestSubset = table.clone(chosen)
			bestGap = gap
			bestKey = key
		end
	end
	-- Rescue types have a handful of sites, so every subset is checked in ordinal order.
	local function visit(start: number)
		if #chosen == count then
			consider()
			return
		end
		for ordinal = start, #sites - (count - #chosen) + 1 do
			table.insert(chosen, ordinal)
			visit(ordinal + 1)
			table.remove(chosen)
		end
	end
	visit(1)
	local selected: RescueOrdinals = {}
	for _, ordinal in bestSubset :: { number } do
		selected[ordinal] = true
	end
	return selected
end

-- Picks which sites of a rescue POI type hold astronauts, from the sites' positions
-- around the camp centre (POICatalog rescueSiteSelection). Pure and order-independent.
function POIAllocationRules.SelectRescueOrdinals(
	worldSeed: number,
	poiId: string,
	sites: { SitePoint },
	center: Vector2
): RescueOrdinals
	local definition: any = POICatalog.DEFINITIONS[poiId]
	if definition == nil then
		error(`[POIAllocationRules] Unknown POI type {poiId}`, 2)
	end
	if typeof(center) ~= "Vector2" or not isFiniteNumber(center.X) or not isFiniteNumber(center.Y) then
		error("[POIAllocationRules] Rescue selection needs a finite camp centre", 2)
	end
	local count = definition.rescueSiteCount
	if count == 0 then
		return table.freeze({})
	end
	local selection = definition.rescueSiteSelection
	if selection ~= "NearestToBase" and selection ~= "SpreadAroundBase" then
		error(`[POIAllocationRules] {poiId} has an unknown rescueSiteSelection`, 2)
	end
	local ordered = canonicalSites(poiId, definition, sites)
	local ranks = getTieRanks(worldSeed, poiId, definition.minCount)
	local selected: RescueOrdinals
	if count >= #ordered then
		selected = {}
		for ordinal = 1, #ordered do
			selected[ordinal] = true
		end
	elseif selection == "NearestToBase" then
		selected = selectNearest(ordered, ranks, count, center)
	else
		selected = selectSpread(ordered, ranks, count, center)
	end
	return table.freeze(selected)
end

-- Rescue selection for every rescue POI type in one placement set. Entries of
-- types without rescue sites are accepted and ignored.
function POIAllocationRules.RescueOrdinalsByPOI(
	worldSeed: number,
	pois: { POISitePoint },
	center: Vector2
): { [string]: RescueOrdinals }
	local sitesByPOIId: { [string]: { SitePoint } } = {}
	for _, poi in pois do
		if type(poi.poiId) ~= "string" or POICatalog.DEFINITIONS[poi.poiId] == nil then
			error(`[POIAllocationRules] Unknown POI type {tostring(poi.poiId)}`, 2)
		end
		local sites = sitesByPOIId[poi.poiId]
		if sites == nil then
			sites = {}
			sitesByPOIId[poi.poiId] = sites
		end
		table.insert(sites :: { SitePoint }, { ordinal = poi.ordinal, x = poi.x, z = poi.z })
	end
	local result: { [string]: RescueOrdinals } = {}
	for _, poiId in POICatalog.ORDER do
		local definition: any = POICatalog.DEFINITIONS[poiId]
		if definition.rescueSiteCount > 0 then
			result[poiId] = POIAllocationRules.SelectRescueOrdinals(worldSeed, poiId, sitesByPOIId[poiId] or {}, center)
		end
	end
	return table.freeze(result)
end

-- rescueOrdinals is this type's entry from RescueOrdinalsByPOI (or SelectRescueOrdinals);
-- types without rescue sites ignore it.
function POIAllocationRules.GetContentProfileId(poiId: string, ordinal: number, rescueOrdinals: RescueOrdinals?): string
	local definition = definitionForOrdinal(poiId, ordinal)
	if definition.rescueSiteCount == 0 then
		return definition.contentProfileId
	end
	if rescueOrdinals == nil then
		error(`[POIAllocationRules] {poiId} needs its rescue-site selection`, 2)
	end
	local selectedCount = 0
	for selectedOrdinal, selected in rescueOrdinals do
		if selected ~= true then
			error(`[POIAllocationRules] {poiId} rescue selection must only hold true entries`, 2)
		end
		definitionForOrdinal(poiId, selectedOrdinal)
		selectedCount += 1
	end
	if selectedCount ~= definition.rescueSiteCount then
		error(`[POIAllocationRules] {poiId} rescue selection must hold {definition.rescueSiteCount} sites`, 2)
	end
	return if rescueOrdinals[ordinal] then definition.contentProfileId else definition.emptyRescueContentProfileId
end

return table.freeze(POIAllocationRules)
