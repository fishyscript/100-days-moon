--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local POIContentValidator = require(script.Parent.Parent.Modules.POIContentValidator)

local POIExpansionTests = {}

-- These are the approved gameplay totals, independent of catalog derivation.
local EXPECTED: { [string]: { sites: number, rescues: number, astronauts: number, hosts: number } } = {
	CrashedCargoLander = { sites = 3, rescues = 2, astronauts = 4, hosts = 2 },
	AbandonedDrillSite = { sites = 3, rescues = 2, astronauts = 4, hosts = 2 },
	RoverConvoyWreck = { sites = 4, rescues = 2, astronauts = 2, hosts = 2 },
	CrimsonImpactAnomaly = { sites = 2, rescues = 0, astronauts = 0, hosts = 2 },
	BuriedResearchHabitat = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	BrokenRidgeRelay = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	BrokenMassDriver = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
	CrimsonContainmentSite = { sites = 1, rescues = 0, astronauts = 0, hosts = 1 },
}

function POIExpansionTests.ValidateManifest(manifest: any): number
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, `[POIExpansionTests] {message}`)
	end
	expect(#manifest.pois == 16, `expected 16 sites, got {#manifest.pois}`)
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
		count.hosts[poi.formationId] = true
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
		local actual: any = counts[poiId]
		expect(actual ~= nil and actual.sites == expected.sites, `{poiId} site count drifted`)
		expect(actual.rescues == expected.rescues, `{poiId} rescue-site count drifted`)
		expect(actual.astronauts == expected.astronauts, `{poiId} astronaut count drifted`)
		local hostCount = 0
		for _ in actual.hosts do
			hostCount += 1
		end
		expect(hostCount == expected.hosts, `{poiId} sites are not distributed across their landmarks`)
	end
	for level, expectedCount in { 0, 3, 3, 6, 4 } do
		expect((revealCounts[level] or 0) == expectedCount, `reveal level {level} site count drifted`)
	end
	expect(rescueSites == 6 and emptySites == 10 and astronauts == 10, "rescue/empty-site distribution drifted")
	expect(caves == 2 and #manifest.caves == 2, "expansion changed the two existing cave connections")
	POIContentValidator.ValidateManifest(manifest)
	return cases
end

function POIExpansionTests.Run(): { casesTested: number }
	local cases = 0
	local signatures: { [string]: boolean } = {}
	local hostLevels: { [string]: number } = {}
	for _, plan in GameConfig.MAP_GENERATION.FORMATIONS.MAJOR_LANDMARK_PLAN do
		hostLevels[plan.id] = plan.revealLevel
	end
	local fixture: any = nil
	for seed = 1, 32 do
		local manifest: any = { worldSeed = seed, pois = {}, caves = { {}, {} } }
		local signature = {}
		for _, poiId in GameConfig.POIS.ORDER do
			for ordinal = 1, GameConfig.POIS.DEFINITIONS[poiId].minCount do
				local profileId = POIAllocationRules.GetContentProfileId(seed, poiId, ordinal)
				table.insert(signature, profileId)
				table.insert(manifest.pois, {
					instanceId = `{poiId}_{string.format("%02d", ordinal)}`,
					poiId = poiId,
					contentProfileId = profileId,
					formationId = POIAllocationRules.GetHostFormationId(poiId, ordinal),
					revealLevel = hostLevels[POIAllocationRules.GetHostFormationId(poiId, ordinal)],
					caveId = POIAllocationRules.GetCaveId(poiId, ordinal),
				})
			end
		end
		cases += POIExpansionTests.ValidateManifest(manifest)
		for index = #manifest.pois, 1, -1 do
			local poi = manifest.pois[index]
			local ordinal = POIAllocationRules.GetOrdinal(poi.poiId, poi.instanceId)
			assert(
				POIAllocationRules.GetContentProfileId(seed, poi.poiId, ordinal) == poi.contentProfileId,
				"[POIExpansionTests] selection depends on invocation order"
			)
			cases += 1
		end
		signatures[table.concat(signature, ":")] = true
		fixture = manifest
	end
	local signatureCount = 0
	for _ in signatures do
		signatureCount += 1
	end
	assert(signatureCount > 1, "[POIExpansionTests] rescue subset never changes with world seed")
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
	return { casesTested = cases }
end

return table.freeze(POIExpansionTests)
