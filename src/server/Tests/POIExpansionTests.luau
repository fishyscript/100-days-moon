--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)

type SitePoint = POIAllocationRules.SitePoint
type RescueOrdinals = POIAllocationRules.RescueOrdinals

local POIExpansionTests = {}

-- The Crashed Probe (level 1) and the phase-2 sites, the Lava Tube (level 3) and the Alien Nest
-- (level 4), each switched by its flag.
local PROBE_SITES = if GameConfig.CRASHED_PROBE.ENABLED then 1 else 0
local PHASE_2_SITES = if GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED then 1 else 0

-- These are the approved gameplay totals, independent of catalog derivation
-- (docs/specs/astronaut-tutorial-and-raid-warning.md, section 1: 1 / 2 / 4, one per site).
local EXPECTED: { [string]: { sites: number, rescues: number, astronauts: number, hosts: number } } = {
	-- No host formation: placed near camp by CrashedProbePlacement (exploration-content spec).
	CrashedProbe = { sites = if GameConfig.CRASHED_PROBE.ENABLED then 1 else 0, rescues = 0, astronauts = 0, hosts = 0 },
	CrashedCargoLander = { sites = 3, rescues = 1, astronauts = 1, hosts = 2 },
	AbandonedDrillSite = { sites = 3, rescues = 2, astronauts = 2, hosts = 2 },
	RoverConvoyWreck = { sites = 4, rescues = 4, astronauts = 4, hosts = 2 },
	CrimsonImpactAnomaly = { sites = 2, rescues = 0, astronauts = 0, hosts = 2 },
	BuriedResearchHabitat = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	BrokenRidgeRelay = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	BrokenMassDriver = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	CrimsonContainmentSite = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	-- docs/specs/exploration-phase-2.md: one of each, on a host shared with an existing site.
	LavaTube = { sites = PHASE_2_SITES, rescues = 0, astronauts = 0, hosts = PHASE_2_SITES },
	AlienNest = { sites = PHASE_2_SITES, rescues = 0, astronauts = 0, hosts = PHASE_2_SITES },
}
local EXPECTED_ASTRONAUTS = 7
local EXPECTED_SITES = 16 + PROBE_SITES + 2 * PHASE_2_SITES
-- Looser than POICatalog.RESCUE_SITE_TIE_TOLERANCE, so the independent placement
-- checks below accept anything the rules treat as a tie.
local CHECK_TOLERANCE = 1e-2

local function angularSeparation(first: Vector2, second: Vector2): number
	local delta = math.abs(math.atan2(first.Y, first.X) - math.atan2(second.Y, second.X))
	return math.min(delta, 2 * math.pi - delta)
end

-- Independent of POIAllocationRules: the tutorial site is the nearest CrashedCargoLander,
-- and the drill-site pair is at least as spread as any other pair.
local function validateRescuePlacement(manifest: any, expect: (boolean, string) -> ())
	local center: Vector2 = manifest.center
	local landers, drills = {}, {}
	for _, poi in manifest.pois do
		local entry = {
			offset = Vector2.new(poi.x - center.X, poi.z - center.Y),
			rescue = #GameConfig.POIS.CONTENT_PROFILES[poi.contentProfileId].astronauts > 0,
		}
		if poi.poiId == "CrashedCargoLander" then
			table.insert(landers, entry)
		elseif poi.poiId == "AbandonedDrillSite" then
			table.insert(drills, entry)
		end
	end
	local rescueDistance, nearestDistance = math.huge, math.huge
	for _, lander in landers do
		nearestDistance = math.min(nearestDistance, lander.offset.Magnitude)
		if lander.rescue then
			rescueDistance = lander.offset.Magnitude
		end
	end
	expect(rescueDistance <= nearestDistance + CHECK_TOLERANCE, "tutorial astronaut is not at the nearest lander")
	local chosen: { Vector2 } = {}
	for _, drill in drills do
		if drill.rescue then
			table.insert(chosen, drill.offset)
		end
	end
	expect(#chosen == 2, "drill sites must hold two astronauts")
	if #chosen == 2 then
		local chosenSpread = angularSeparation(chosen[1], chosen[2])
		for first = 1, #drills - 1 do
			for second = first + 1, #drills do
				expect(
					chosenSpread + CHECK_TOLERANCE >= angularSeparation(drills[first].offset, drills[second].offset),
					"drill-site astronauts are not the widest pair around the camp"
				)
			end
		end
	end
end

function POIExpansionTests.ValidateManifest(manifest: any): number
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, `[POIExpansionTests] {message}`)
	end
	expect(#manifest.pois == EXPECTED_SITES, `expected {EXPECTED_SITES} sites, got {#manifest.pois}`)
	local counts: { [string]: any } = {}
	local revealCounts: { [number]: number } = {}
	local rescueSites, emptySites, astronauts, caves = 0, 0, 0, 0
	for _, poi in manifest.pois do
		local count = counts[poi.poiId] or { sites = 0, rescues = 0, astronauts = 0, hosts = {} }
		counts[poi.poiId] = count
		local profile = GameConfig.POIS.CONTENT_PROFILES[poi.contentProfileId]
		local astronautCount = #profile.astronauts
		count.sites += 1
		count.astronauts += astronautCount
		if poi.formationId ~= nil then
			count.hosts[poi.formationId] = true
		end
		astronauts += astronautCount
		revealCounts[poi.revealLevel] = (revealCounts[poi.revealLevel] or 0) + 1
		if astronautCount > 0 then
			count.rescues += 1
			rescueSites += 1
		else
			emptySites += 1
		end
		if poi.caveId ~= nil then
			caves += 1
			expect(
				(poi.instanceId == "AbandonedDrillSite_01" and poi.caveId == "Cave_DrillExcavation")
					or (poi.instanceId == "CrimsonImpactAnomaly_01" and poi.caveId == "Cave_CrimsonChamber"),
				`unexpected cave at {poi.instanceId}`
			)
		end
	end
	for poiId, expected in EXPECTED do
		local actual: any = counts[poiId] or { sites = 0, rescues = 0, astronauts = 0, hosts = {} }
		expect(actual.sites == expected.sites, `{poiId} site count drifted`)
		expect(actual.rescues == expected.rescues, `{poiId} rescue-site count drifted`)
		expect(actual.astronauts == expected.astronauts, `{poiId} astronaut count drifted`)
		local hostCount = 0
		for _ in actual.hosts do
			hostCount += 1
		end
		expect(hostCount == expected.hosts, `{poiId} sites are not distributed across their landmarks`)
	end
	for level, expectedCount in { PROBE_SITES, 3, 3 + PHASE_2_SITES, 6 + PHASE_2_SITES, 4 } do
		expect((revealCounts[level] or 0) == expectedCount, `reveal level {level} site count drifted`)
	end
	expect(
		rescueSites == EXPECTED_ASTRONAUTS
			and emptySites == EXPECTED_SITES - EXPECTED_ASTRONAUTS
			and astronauts == EXPECTED_ASTRONAUTS,
		"rescue/empty-site distribution drifted"
	)
	expect(caves == 2 and #manifest.caves == 2, "expansion changed the two existing cave connections")
	validateRescuePlacement(manifest, expect)
	POIContentValidator.ValidateManifest(manifest)
	return cases
end

local function sameOrdinals(first: RescueOrdinals, second: RescueOrdinals): boolean
	for ordinal in first do
		if not second[ordinal] then
			return false
		end
	end
	for ordinal in second do
		if not first[ordinal] then
			return false
		end
	end
	return true
end

local function ordinalsKey(ordinals: RescueOrdinals): string
	local list: { number } = {}
	for ordinal in ordinals do
		table.insert(list, ordinal)
	end
	table.sort(list)
	local parts: { string } = {}
	for index, ordinal in list do
		parts[index] = tostring(ordinal)
	end
	return table.concat(parts, ",")
end

-- Sites at (degrees, radius) around center, ordinals in list order.
local function polarSites(center: Vector2, polar: { { number } }): { SitePoint }
	local sites: { SitePoint } = {}
	for index, entry in polar do
		local radians = math.rad(entry[1])
		table.insert(sites, {
			ordinal = index,
			x = center.X + math.cos(radians) * entry[2],
			z = center.Y + math.sin(radians) * entry[2],
		})
	end
	return sites
end

local function reversed(sites: { SitePoint }): { SitePoint }
	local result: { SitePoint } = {}
	for index = #sites, 1, -1 do
		table.insert(result, sites[index])
	end
	return result
end

local function runSelectionCases(): number
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, `[POIExpansionTests] {message}`)
	end
	local selectSites = POIAllocationRules.SelectRescueOrdinals
	local center = Vector2.new(40, -25)

	-- Catalog shape: 1 / 2 / 4 rescue sites, one Astronaut_01 socket each, 7 in all.
	local total = 0
	for _, poiId in GameConfig.POIS.ORDER do
		local definition: any = GameConfig.POIS.DEFINITIONS[poiId]
		local profile = GameConfig.POIS.CONTENT_PROFILES[definition.contentProfileId]
		total += definition.rescueSiteCount * #profile.astronauts
		if definition.rescueSiteCount > 0 then
			expect(
				#profile.astronauts == 1 and profile.astronauts[1].socketName == "Astronaut_01",
				`{poiId} rescue profile must have exactly the Astronaut_01 socket`
			)
			if definition.emptyRescueContentProfileId ~= nil then
				local empty = GameConfig.POIS.CONTENT_PROFILES[definition.emptyRescueContentProfileId]
				expect(#empty.astronauts == 0, `{poiId} empty rescue profile holds astronauts`)
			end
		end
	end
	expect(total == EXPECTED_ASTRONAUTS, `catalog places {total} astronauts`)
	expect(GameConfig.MAP_GENERATION.CONTENT.ASTRONAUT_COUNT == EXPECTED_ASTRONAUTS, "ASTRONAUT_COUNT drifted")
	expect(GameConfig.RESCUE.SPAWN_COUNT == EXPECTED_ASTRONAUTS, "RESCUE.SPAWN_COUNT drifted")
	expect(GameConfig.POIS.DEFINITIONS.CrashedCargoLander.rescueSiteSelection == "NearestToBase", "level 2 rule")
	expect(GameConfig.POIS.DEFINITIONS.AbandonedDrillSite.rescueSiteSelection == "SpreadAroundBase", "level 3 rule")

	local nearestSites = polarSites(center, { { 10, 300 }, { 200, 150 }, { 95, 500 } })
	local spreadSites = polarSites(center, { { 0, 400 }, { 30, 260 }, { 180, 520 } })
	-- Raw angles 350 / 10 / 100: a non-wrapping difference would call 350-10 the widest.
	local wrapSites = polarSites(center, { { 350, 300 }, { 10, 300 }, { 100, 300 } })
	local roverSites = polarSites(center, { { 0, 700 }, { 5, 710 }, { 10, 720 }, { 15, 730 } })
	for seed = 1, 24 do
		local nearest = selectSites(seed, "CrashedCargoLander", nearestSites, center)
		expect(ordinalsKey(nearest) == "2", `seed {seed} nearest lander not chosen`)
		expect(
			sameOrdinals(nearest, selectSites(seed, "CrashedCargoLander", reversed(nearestSites), center)),
			"nearest choice depends on input order"
		)
		local spread = selectSites(seed, "AbandonedDrillSite", spreadSites, center)
		expect(ordinalsKey(spread) == "1,3", `seed {seed} widest drill pair not chosen`)
		expect(
			sameOrdinals(spread, selectSites(seed, "AbandonedDrillSite", reversed(spreadSites), center)),
			"spread choice depends on input order"
		)
		expect(
			ordinalsKey(selectSites(seed, "AbandonedDrillSite", wrapSites, center)) == "1,3",
			"spread is not wrap-aware"
		)
		expect(
			ordinalsKey(selectSites(seed, "RoverConvoyWreck", roverSites, center)) == "1,2,3,4",
			"rover sites not all used"
		)
		-- Moving the camp and every site together changes nothing.
		local shift = Vector2.new(-900, 1200)
		local shifted: { SitePoint } = {}
		for _, site in spreadSites do
			table.insert(shifted, { ordinal = site.ordinal, x = site.x + shift.X, z = site.z + shift.Y })
		end
		expect(
			ordinalsKey(
				selectSites(seed, "AbandonedDrillSite", shifted, Vector2.new(center.X + shift.X, center.Y + shift.Y))
			) == "1,3",
			"spread choice is not relative to the camp centre"
		)
	end

	-- Ties within the catalog tolerance: distances 0.0004 studs apart, angles 0.00001
	-- degrees off even spacing. The seed decides, deterministically, and different
	-- seeds can decide differently.
	local tiedNearest = polarSites(center, { { 0, 300 }, { 120, 300.0004 }, { 240, 300.0008 } })
	local tiedSpread = polarSites(center, { { 0, 300 }, { 120.00001, 410 }, { 240, 520 } })
	local nearestPicks: { [string]: boolean } = {}
	local spreadPicks: { [string]: boolean } = {}
	for seed = 1, 64 do
		local first = selectSites(seed, "CrashedCargoLander", tiedNearest, center)
		expect(
			sameOrdinals(first, selectSites(seed, "CrashedCargoLander", tiedNearest, center)),
			"tie is not deterministic"
		)
		expect(
			sameOrdinals(first, selectSites(seed, "CrashedCargoLander", reversed(tiedNearest), center)),
			"tie depends on input order"
		)
		nearestPicks[ordinalsKey(first)] = true
		local spread = selectSites(seed, "AbandonedDrillSite", tiedSpread, center)
		expect(
			sameOrdinals(spread, selectSites(seed, "AbandonedDrillSite", reversed(tiedSpread), center)),
			"spread tie depends on input order"
		)
		spreadPicks[ordinalsKey(spread)] = true
	end
	local nearestVariety, spreadVariety = 0, 0
	for _ in nearestPicks do
		nearestVariety += 1
	end
	for _ in spreadPicks do
		spreadVariety += 1
	end
	expect(nearestVariety > 1, "seed never breaks a nearest-site tie differently")
	expect(spreadVariety > 1, "seed never breaks a spread tie differently")

	-- Fail closed on malformed input.
	local function rejects(label: string, callback: () -> ())
		expect(not pcall(callback), `accepted {label}`)
	end
	rejects("too few sites", function()
		selectSites(1, "CrashedCargoLander", { nearestSites[1], nearestSites[2] }, center)
	end)
	rejects("duplicate ordinal", function()
		selectSites(1, "CrashedCargoLander", { nearestSites[1], nearestSites[1], nearestSites[3] }, center)
	end)
	rejects("NaN coordinate", function()
		selectSites(
			1,
			"AbandonedDrillSite",
			{ nearestSites[1], nearestSites[2], { ordinal = 3, x = 0 / 0, z = 0 } },
			center
		)
	end)
	rejects("infinite coordinate", function()
		selectSites(
			1,
			"AbandonedDrillSite",
			{ nearestSites[1], nearestSites[2], { ordinal = 3, x = 0, z = math.huge } },
			center
		)
	end)
	rejects("unknown POI type", function()
		selectSites(1, "NotAPOI", nearestSites, center)
	end)
	rejects("non-finite centre", function()
		selectSites(1, "CrashedCargoLander", nearestSites, Vector2.new(0 / 0, 0))
	end)
	rejects("rescue profile without a selection", function()
		POIAllocationRules.GetContentProfileId("CrashedCargoLander", 1, nil)
	end)
	rejects("selection with the wrong site count", function()
		POIAllocationRules.GetContentProfileId("AbandonedDrillSite", 1, { [1] = true })
	end)
	expect(
		POIAllocationRules.GetContentProfileId("BrokenMassDriver", 1, nil) == "BrokenMassDriver",
		"non-rescue types must not need a selection"
	)
	return cases
end

local function buildFixture(
	seed: number,
	layoutSeed: number,
	hostLevels: { [string]: number }
): (any, { POIAllocationRules.POISitePoint }, { [string]: RescueOrdinals })
	local random = Random.new(layoutSeed)
	local center = Vector2.new(random:NextNumber(-60, 60), random:NextNumber(-60, 60))
	local manifest: any = { worldSeed = seed, center = center, pois = {}, caves = { {}, {} } }
	local sites: { POIAllocationRules.POISitePoint } = {}
	for _, poiId in GameConfig.POIS.ORDER do
		local definition: any = GameConfig.POIS.DEFINITIONS[poiId]
		local campRing = POIAllocationRules.GetPlacementRule(poiId) == "CampRing"
		for ordinal = 1, definition.minCount do
			local formationId: string? = if campRing then nil else POIAllocationRules.GetHostFormationId(poiId, ordinal)
			local revealLevel = if campRing then definition.minimumRevealLevel else hostLevels[formationId :: string]
			local radians = random:NextNumber(0, 2 * math.pi)
			local radius = if campRing
				then random:NextNumber(80, 110)
				else 200 * revealLevel + random:NextNumber(0, 150)
			local x = center.X + math.cos(radians) * radius
			local z = center.Y + math.sin(radians) * radius
			table.insert(sites, { poiId = poiId, ordinal = ordinal, x = x, z = z })
			table.insert(manifest.pois, {
				instanceId = `{poiId}_{string.format("%02d", ordinal)}`,
				poiId = poiId,
				formationId = formationId,
				revealLevel = revealLevel,
				caveId = POIAllocationRules.GetCaveId(poiId, ordinal),
				x = x,
				z = z,
			})
		end
	end
	local rescueOrdinals = POIAllocationRules.RescueOrdinalsByPOI(seed, sites, center)
	for index, poi in manifest.pois do
		poi.contentProfileId =
			POIAllocationRules.GetContentProfileId(poi.poiId, sites[index].ordinal, rescueOrdinals[poi.poiId])
	end
	return manifest, sites, rescueOrdinals
end

function POIExpansionTests.Run(): { casesTested: number }
	local cases = runSelectionCases()
	local hostLevels: { [string]: number } = {}
	for _, plan in GameConfig.MAP_GENERATION.FORMATIONS.MAJOR_LANDMARK_PLAN do
		hostLevels[plan.id] = plan.revealLevel
	end
	local fixture: any = nil
	local layouts: { [string]: boolean } = {}
	for seed = 1, 32 do
		local manifest, sites, rescueOrdinals = buildFixture(seed, seed, hostLevels)
		cases += POIExpansionTests.ValidateManifest(manifest)
		-- Selection is a pure function of positions: reversed input agrees, and with no
		-- exact ties another world seed over the same layout picks the same sites.
		local reversedSites: { POIAllocationRules.POISitePoint } = {}
		for index = #sites, 1, -1 do
			table.insert(reversedSites, sites[index])
		end
		local fromReversed = POIAllocationRules.RescueOrdinalsByPOI(seed, reversedSites, manifest.center)
		local fromOtherSeed = POIAllocationRules.RescueOrdinalsByPOI(seed + 1000, sites, manifest.center)
		local layoutKey = {}
		for poiId, ordinals in rescueOrdinals do
			assert(sameOrdinals(ordinals, fromReversed[poiId]), "[POIExpansionTests] selection depends on input order")
			assert(
				sameOrdinals(ordinals, fromOtherSeed[poiId]),
				"[POIExpansionTests] world seed changed an untied selection"
			)
			cases += 2
			table.insert(layoutKey, `{poiId}={ordinalsKey(ordinals)}`)
		end
		table.sort(layoutKey)
		layouts[table.concat(layoutKey, ";")] = true
		fixture = manifest
	end
	local layoutCount = 0
	for _ in layouts do
		layoutCount += 1
	end
	assert(layoutCount > 1, "[POIExpansionTests] rescue sites never follow the site positions")
	cases += 1
	local function rejectMutation(label: string, mutate: (any) -> ())
		local forged = table.clone(fixture)
		forged.pois = {}
		for _, poi in fixture.pois do
			table.insert(forged.pois, table.clone(poi))
		end
		mutate(forged)
		assert(not pcall(POIContentValidator.ValidateManifest, forged), `[POIExpansionTests] accepted {label}`)
		cases += 1
	end
	rejectMutation("missing empty site", function(manifest)
		table.remove(manifest.pois)
	end)
	rejectMutation("duplicate empty site", function(manifest)
		table.insert(manifest.pois, table.clone(manifest.pois[#manifest.pois]))
	end)
	rejectMutation("changed rescue subset with unchanged total", function(manifest)
		local rescue, empty = nil, nil
		for _, poi in manifest.pois do
			if poi.poiId == "CrashedCargoLander" then
				if #GameConfig.POIS.CONTENT_PROFILES[poi.contentProfileId].astronauts == 0 then
					empty = poi
				else
					rescue = poi
				end
			end
		end
		assert(rescue ~= nil and empty ~= nil, "test fixture has no rescue/empty pair")
		rescue.contentProfileId, empty.contentProfileId = empty.contentProfileId, rescue.contentProfileId
	end)
	rejectMutation("empty lander moved nearer the camp than the tutorial one", function(manifest)
		for _, poi in manifest.pois do
			if
				poi.poiId == "CrashedCargoLander"
				and #GameConfig.POIS.CONTENT_PROFILES[poi.contentProfileId].astronauts == 0
			then
				poi.x = manifest.center.X + 1
				poi.z = manifest.center.Y
				return
			end
		end
	end)
	rejectMutation("missing camp centre", function(manifest)
		manifest.center = nil
	end)
	return { casesTested = cases }
end

return table.freeze(POIExpansionTests)
