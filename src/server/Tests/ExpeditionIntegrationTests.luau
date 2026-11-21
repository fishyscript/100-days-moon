--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(ok: boolean, message: string)
		count += 1
		assert(ok, `[ExpeditionIntegrationTests] {message}`)
	end
	for level, diameter in { 256, 512, 1024, 1792, 3072 } do
		expect(WorldGeometry.GetRevealRadius(level) * 2 == diameter, `wrong level {level} diameter`)
	end
	expect(GameConfig.OXYGEN.MAX == 45, "starting oxygen changed")
	for tier, capacity in { 120, 210, 360 } do
		expect(
			GameConfig.UPGRADES.DEFINITIONS[`OxygenCapacityUpgradeT{tier}`].maxOxygen == capacity,
			`tank {tier} capacity`
		)
	end
	expect(GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX == 300, "generation's planned tank changed")
	expect(
		GameConfig.UPGRADES.DEFINITIONS.OxygenCapacityUpgradeT3.maxOxygen >= GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX,
		"the final tank is smaller than generation plans for"
	)
	expect(
		WorldGeometry.GetMaximumRequiredContentRadius(5) >= WorldGeometry.GetRevealRadius(5),
		"outer edge exceeds conservative oxygen reach"
	)
	-- Sixteen hosted sites plus the Crashed Probe (docs/specs/exploration-content.md), plus the Lava
	-- Tube and the Alien Nest when they are on (docs/specs/exploration-phase-2.md).
	local phase2 = GameConfig.EXPLORATION_PHASE_2
	expect(
		GameConfig.POIS.MAX_TOTAL == (if phase2.SITES_ENABLED then 19 else 17),
		"expected seventeen total sites (nineteen with the phase-2 sites)"
	)
	local anomalyHosts = 0
	for _, host in GameConfig.MAP_GENERATION.FORMATIONS.MAJOR_LANDMARK_PLAN do
		if host.archetype == "OuterAnomalyCrater" then
			anomalyHosts += 1
			expect(host.id == "CrimsonAnomaly", "a new host can steal the existing cave's primary Crimsonite deposit")
		end
	end
	expect(anomalyHosts == 1, "the Crimson cave requires one unambiguous primary anomaly host")
	-- The builder reserves several types on one host in POIS.ORDER, but only the phase-2 sites
	-- share a host on purpose (the Lava Tube with a drill site, the Nest with two rovers).
	local sharedOnPurpose: { [string]: boolean } = {
		[phase2.LAVA_TUBE.POI_ID] = true,
		[phase2.NEST.POI_ID] = true,
	}
	local occupiedHosts: { [string]: string } = {}
	for _, poiId in GameConfig.POIS.ORDER do
		for _, host in GameConfig.POIS.DEFINITIONS[poiId].hostFormationIdsByOrdinal do
			expect(
				occupiedHosts[host] == nil or occupiedHosts[host] == poiId or sharedOnPurpose[poiId] == true,
				"two POI types share a formation host by accident"
			)
			if occupiedHosts[host] == nil then
				occupiedHosts[host] = poiId
			end
		end
	end
	for poiId, level in
		{ BuriedResearchHabitat = 4, BrokenRidgeRelay = 4, BrokenMassDriver = 5, CrimsonContainmentSite = 5 }
	do
		local definition: any = GameConfig.POIS.DEFINITIONS[poiId]
		expect(definition ~= nil and definition.enabled, `{poiId} missing`)
		expect(definition.minCount == 1 and definition.maxCount == 1, `{poiId} must occur exactly once`)
		expect(
			definition.minimumRevealLevel == level and definition.maximumRevealLevel == level,
			`{poiId} wrong reveal level`
		)
		expect(definition.rescueSiteCount == 0, "expedition changed rescues")
		local profile = GameConfig.POIS.CONTENT_PROFILES[definition.contentProfileId]
		expect(#profile.enemies >= 3, "expedition encounter should exceed early site challenge")
		local hasBrute = false
		for _, enemy in profile.enemies do
			expect(
				enemy.enemyType == "SwordAlien" or enemy.enemyType == "RifleAlien" or enemy.enemyType == "BruteAlien",
				"unexpected enemy archetype"
			)
			hasBrute = hasBrute or enemy.enemyType == "BruteAlien"
		end
		if poiId == "BrokenMassDriver" or poiId == "CrimsonContainmentSite" then
			expect(hasBrute, `{poiId} should field a Brute`)
		end
	end
	for _, itemType in
		{ "RationBar", "DriedFruitPouch", "ProteinTin", "NutrientPasteTube", "CrackerPack", "ExpeditionMealTray" }
	do
		local food: any = (GameConfig.CONSUMABLES :: any)[itemType]
		expect(
			food ~= nil and food.hungerRestore > 0 and food.storable and not food.expires,
			`{itemType} consumption/storage contract`
		)
	end
	return { casesTested = count }
end

return table.freeze(Tests)
