--!strict

local POICatalog = {
	MAX_TOTAL = 16,
	-- Rescue sites closer than this in distance (NearestToBase) or angular spread
	-- (SpreadAroundBase) count as tied; the world seed breaks the tie.
	RESCUE_SITE_TIE_TOLERANCE = {
		DISTANCE_STUDS = 0.001,
		ANGLE_RADIANS = 0.000001,
	},
	ORDER = {
		"CrashedCargoLander",
		"AbandonedDrillSite",
		"RoverConvoyWreck",
		"CrimsonImpactAnomaly",
		"BuriedResearchHabitat",
		"BrokenRidgeRelay",
		"BrokenMassDriver",
		"CrimsonContainmentSite",
	},
	DEFINITIONS = {
		BuriedResearchHabitat = {
			assetPrefix = "BuriedResearchHabitat_",
			hostFormationIdsByOrdinal = { "ResearchBasin" },
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 4,
			maximumRevealLevel = 4,
			minimumSpacingStuds = 200,
			maximumSlopeDegrees = 12,
			contentProfileId = "BuriedResearchHabitat",
			rescueSiteCount = 0,
		},
		BrokenRidgeRelay = {
			assetPrefix = "BrokenRidgeRelay_",
			hostFormationIdsByOrdinal = { "RelayEscarpment" },
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 4,
			maximumRevealLevel = 4,
			minimumSpacingStuds = 200,
			maximumSlopeDegrees = 12,
			contentProfileId = "BrokenRidgeRelay",
			rescueSiteCount = 0,
		},
		BrokenMassDriver = {
			assetPrefix = "BrokenMassDriver_",
			hostFormationIdsByOrdinal = { "MassDriverBasin" },
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 5,
			maximumRevealLevel = 5,
			minimumSpacingStuds = 200,
			maximumSlopeDegrees = 12,
			contentProfileId = "BrokenMassDriver",
			rescueSiteCount = 0,
		},
		CrimsonContainmentSite = {
			assetPrefix = "CrimsonContainmentSite_",
			hostFormationIdsByOrdinal = { "ContainmentCrater" },
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 5,
			maximumRevealLevel = 5,
			minimumSpacingStuds = 200,
			maximumSlopeDegrees = 12,
			contentProfileId = "CrimsonContainmentSite",
			rescueSiteCount = 0,
		},
		CrashedCargoLander = {
			assetPrefix = "CrashedCargoLander_",
			hostFormationIdsByOrdinal = { "EjectaFreshImpactCrater", "EjectaFanLandmark", "EjectaFreshImpactCrater" },
			enabled = true,
			minCount = 3,
			maxCount = 3,
			selectionWeight = 10,
			minimumRevealLevel = 2,
			maximumRevealLevel = 2,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "CrashedCargoLander",
			emptyRescueContentProfileId = "CrashedCargoLanderEmptyRescue",
			-- One site, nearest the camp: the Day 1 tutorial astronaut
			-- (docs/specs/astronaut-tutorial-and-raid-warning.md, section 1).
			rescueSiteCount = 1,
			rescueSiteSelection = "NearestToBase",
		},
		AbandonedDrillSite = {
			assetPrefix = "AbandonedDrillSite_",
			hostFormationIdsByOrdinal = { "FractureRilleLandmark", "BrokenBasaltEscarpment", "FractureRilleLandmark" },
			enabled = true,
			minCount = 3,
			maxCount = 3,
			selectionWeight = 10,
			minimumRevealLevel = 3,
			maximumRevealLevel = 3,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "AbandonedDrillSite",
			emptyRescueContentProfileId = "AbandonedDrillSiteEmptyRescue",
			rescueSiteCount = 2,
			rescueSiteSelection = "SpreadAroundBase",
		},
		RoverConvoyWreck = {
			assetPrefix = "RoverConvoyWreck_",
			hostFormationIdsByOrdinal = {
				"ShatteredHighlandArc",
				"HighlandCentralPeakCrater",
				"ShatteredHighlandArc",
				"HighlandCentralPeakCrater",
			},
			enabled = true,
			minCount = 4,
			maxCount = 4,
			selectionWeight = 10,
			minimumRevealLevel = 4,
			maximumRevealLevel = 4,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "RoverConvoyWreck",
			rescueSiteCount = 4,
			rescueSiteSelection = "SpreadAroundBase",
		},
		CrimsonImpactAnomaly = {
			assetPrefix = "CrimsonImpactAnomaly_",
			hostFormationIdsByOrdinal = { "CrimsonAnomaly", "CollapsedFrontierBasin" },
			enabled = true,
			minCount = 2,
			maxCount = 2,
			selectionWeight = 10,
			minimumRevealLevel = 5,
			maximumRevealLevel = 5,
			minimumSpacingStuds = 200,
			maximumSlopeDegrees = 12,
			contentProfileId = "CrimsonImpactAnomaly",
			rescueSiteCount = 0,
		},
	},
	CONTENT_PROFILES = {
		BuriedResearchHabitat = {
			encounterActivationRadiusStuds = 100,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "RifleAlien" },
				{ socketName = "Enemy_03", enemyType = "SwordAlien" },
			},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "ExpeditionCache" },
		},
		BrokenRidgeRelay = {
			encounterActivationRadiusStuds = 100,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "RifleAlien" },
				{ socketName = "Enemy_03", enemyType = "SwordAlien" },
			},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "ExpeditionCache" },
		},
		BrokenMassDriver = {
			encounterActivationRadiusStuds = 100,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "RifleAlien" },
				{ socketName = "Enemy_03", enemyType = "SwordAlien" },
				{ socketName = "Enemy_04", enemyType = "BruteAlien" },
			},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "ExpeditionCache" },
		},
		CrimsonContainmentSite = {
			encounterActivationRadiusStuds = 100,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "RifleAlien" },
				{ socketName = "Enemy_03", enemyType = "SwordAlien" },
				{ socketName = "Enemy_04", enemyType = "BruteAlien" },
			},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "CrimsonCache" },
		},
		CrashedCargoLander = {
			encounterActivationRadiusStuds = 72,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "RationBar" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
			},
			lootProfileIds = { "FieldCache" },
		},
		AbandonedDrillSite = {
			encounterActivationRadiusStuds = 72,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "RationBar" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
			},
			lootProfileIds = { "FieldCache" },
		},
		RoverConvoyWreck = {
			encounterActivationRadiusStuds = 80,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "RationBar" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
			},
			lootProfileIds = { "FieldCache" },
		},
		CrimsonImpactAnomaly = {
			encounterActivationRadiusStuds = 96,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "BruteAlien" },
			},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "CrimsonCache" },
		},
	},
	LOOT_PROFILES = {
		FieldCache = { spawnKind = "Cache", cacheId = "FieldCache", socketNames = { "Loot_01" } },
		ExpeditionCache = { spawnKind = "Cache", cacheId = "ExpeditionCache", socketNames = { "Loot_01" } },
		CrimsonCache = { spawnKind = "Cache", cacheId = "CrimsonCache", socketNames = { "Loot_01" } },
	},
}

-- Empty rescue sites retain their existing food and encounter content.
local contentProfiles: { [string]: any } = POICatalog.CONTENT_PROFILES
for _, poiId in POICatalog.ORDER do
	local definition: any = POICatalog.DEFINITIONS[poiId]
	if definition.emptyRescueContentProfileId ~= nil then
		local emptyProfile: any = table.clone(contentProfiles[definition.contentProfileId])
		emptyProfile.astronauts = {}
		contentProfiles[definition.emptyRescueContentProfileId] = emptyProfile
	end
end

return table.freeze(POICatalog)
