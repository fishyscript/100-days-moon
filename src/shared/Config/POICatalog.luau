--!strict

local CrashedProbeConfig = require(script.Parent:WaitForChild("CrashedProbeConfig"))
local ExplorationPhase2Config = require(script.Parent:WaitForChild("ExplorationPhase2Config"))
local PROBE_COUNT = if CrashedProbeConfig.ENABLED then 1 else 0
-- The Lava Tube and the Alien Nest switch on and off together.
local PHASE_2_SITES = ExplorationPhase2Config.SITES_ENABLED
local PHASE_2_COUNT = if PHASE_2_SITES then 1 else 0
local LAVA_TUBE = ExplorationPhase2Config.LAVA_TUBE
local NEST = ExplorationPhase2Config.NEST

local POICatalog = {
	-- 16 formation-hosted sites plus the Crashed Probe (when CrashedProbeConfig.ENABLED), plus the
	-- Lava Tube and the Alien Nest (when ExplorationPhase2Config.SITES_ENABLED).
	MAX_TOTAL = if PHASE_2_SITES then 19 else 17,
	-- SiteVisited analytics: a run participant this close to a site's footprint (beyond its
	-- footprint radius) has visited it (POIEncounterSystem, SiteVisitRules).
	SITE_VISIT = {
		RADIUS_MARGIN_STUDS = 8,
	},
	-- Rescue sites closer than this in distance (NearestToBase) or angular spread
	-- (SpreadAroundBase) count as tied; the world seed breaks the tie.
	RESCUE_SITE_TIE_TOLERANCE = {
		DISTANCE_STUDS = 0.001,
		ANGLE_RADIANS = 0.000001,
	},
	ORDER = {
		"CrashedProbe",
		"CrashedCargoLander",
		"AbandonedDrillSite",
		"RoverConvoyWreck",
		"CrimsonImpactAnomaly",
		"BuriedResearchHabitat",
		"BrokenRidgeRelay",
		"BrokenMassDriver",
		"CrimsonContainmentSite",
		-- Last, so with them off every earlier type keeps its place in every ordered pass.
		"LavaTube",
		"AlienNest",
	},
	DEFINITIONS = {
		-- The Crashed Probe (docs/specs/exploration-content.md, phase 1): one small wreck in the
		-- first region, 80-110 studs from camp. No formation hosts it: placementRule "CampRing"
		-- places it last (CrashedProbePlacement; numbers in CrashedProbeConfig). Until a
		-- `CrashedProbe_*` Model is installed, POIAssetRegistry builds a placeholder in code.
		CrashedProbe = {
			assetPrefix = "CrashedProbe_",
			placementRule = "CampRing",
			hostFormationIdsByOrdinal = {},
			codeBuiltPlaceholder = true,
			-- CrashedProbeConfig.ENABLED switches the whole site on or off.
			enabled = CrashedProbeConfig.ENABLED,
			minCount = PROBE_COUNT,
			maxCount = PROBE_COUNT,
			selectionWeight = 10,
			minimumRevealLevel = 1,
			maximumRevealLevel = 1,
			-- Spacing to other sites is the footprint-and-apron rule only; the Probe sits inside
			-- the hosted sites' 160-200 stud spacing by design.
			minimumSpacingStuds = 1,
			-- Ungraded: the wreck tilts with the ground, so it may sit a little steeper than a
			-- graded site's 12 degrees.
			maximumSlopeDegrees = 15,
			contentProfileId = "CrashedProbe",
			rescueSiteCount = 0,
		},
		-- Exploration phase 2 (docs/specs/exploration-phase-2.md): a walk-in tube on the level-3
		-- escarpment and the nest on the level-4 crater, each sharing its host formation with that
		-- formation's existing site and graded like them. ExplorationPhase2Config.SITES_ENABLED
		-- switches both; with it off they have no host and no count. Until a `<POIId>_*` Model is
		-- installed, POIAssetRegistry builds the placeholder in ExplorationPhase2Config.
		LavaTube = {
			assetPrefix = "LavaTube_",
			hostFormationIdsByOrdinal = if PHASE_2_SITES then { LAVA_TUBE.HOST_FORMATION_ID } else {},
			codeBuiltPlaceholder = true,
			enabled = PHASE_2_SITES,
			minCount = PHASE_2_COUNT,
			maxCount = PHASE_2_COUNT,
			selectionWeight = 10,
			minimumRevealLevel = LAVA_TUBE.REVEAL_LEVEL,
			maximumRevealLevel = LAVA_TUBE.REVEAL_LEVEL,
			minimumSpacingStuds = LAVA_TUBE.MINIMUM_SPACING_STUDS,
			maximumSlopeDegrees = LAVA_TUBE.MAXIMUM_SLOPE_DEGREES,
			contentProfileId = "LavaTube",
			rescueSiteCount = 0,
		},
		AlienNest = {
			assetPrefix = "AlienNest_",
			hostFormationIdsByOrdinal = if PHASE_2_SITES then { NEST.HOST_FORMATION_ID } else {},
			codeBuiltPlaceholder = true,
			enabled = PHASE_2_SITES,
			minCount = PHASE_2_COUNT,
			maxCount = PHASE_2_COUNT,
			selectionWeight = 10,
			minimumRevealLevel = NEST.REVEAL_LEVEL,
			maximumRevealLevel = NEST.REVEAL_LEVEL,
			minimumSpacingStuds = NEST.MINIMUM_SPACING_STUDS,
			maximumSlopeDegrees = NEST.MAXIMUM_SLOPE_DEGREES,
			contentProfileId = "AlienNest",
			rescueSiteCount = 0,
		},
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
		-- No guards, no food, no astronaut: one field-tier cache with a Rosalite Fragment added.
		CrashedProbe = {
			enemies = {},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "ProbeCache" },
		},
		-- An Expedition cache at Loot_01, spawned Sealed once the generator reaches the tube's level.
		-- LavaTubeSystem runs its ore pocket and air pocket from its GameplaySockets, so there are no
		-- POI enemies here. The tube's tape (step 6) stays excluded in TapeCatalog until then.
		LavaTube = {
			enemies = {},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "ExpeditionCache" },
		},
		-- NestSystem runs the fight (guards, reinforcements, the core) from its GameplaySockets, so
		-- POIEncounterSystem has no enemies here; the radius is when NestSystem wakes the site (the
		-- core spawns). The Crimson cache is held until the core dies.
		AlienNest = {
			encounterActivationRadiusStuds = 100,
			enemies = {},
			consumables = {},
			astronauts = {},
			lootProfileIds = { "NestCache" },
		},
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
		ProbeCache = { spawnKind = "Cache", cacheId = "ProbeCache", socketNames = { "Loot_01" } },
		-- The Alien Nest's reward: held (POILootSystem spawns nothing) until NestSystem releases it
		-- when the core dies.
		NestCache = {
			spawnKind = "Cache",
			cacheId = "CrimsonCache",
			socketNames = { "Loot_01" },
			heldUntilReleased = true,
		},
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
