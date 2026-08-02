--!strict

local POICatalog = {
	MAX_TOTAL = 3,
	ORDER = { "CrashedCargoLander", "AbandonedDrillSite", "RoverConvoyWreck" },
	DEFINITIONS = {
		CrashedCargoLander = {
			assetPrefix = "CrashedCargoLander_",
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 2,
			maximumRevealLevel = 2,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "CrashedCargoLander",
		},
		AbandonedDrillSite = {
			assetPrefix = "AbandonedDrillSite_",
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 3,
			maximumRevealLevel = 3,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "AbandonedDrillSite",
		},
		RoverConvoyWreck = {
			assetPrefix = "RoverConvoyWreck_",
			enabled = true,
			minCount = 1,
			maxCount = 1,
			selectionWeight = 10,
			minimumRevealLevel = 4,
			maximumRevealLevel = 4,
			minimumSpacingStuds = 160,
			maximumSlopeDegrees = 12,
			contentProfileId = "RoverConvoyWreck",
		},
	},
	CONTENT_PROFILES = {
		CrashedCargoLander = {
			encounterActivationRadiusStuds = 72,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "Food" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
				{ socketName = "Astronaut_02" },
			},
			lootProfileIds = {},
		},
		AbandonedDrillSite = {
			encounterActivationRadiusStuds = 72,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "Food" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
				{ socketName = "Astronaut_02" },
			},
			lootProfileIds = {},
		},
		RoverConvoyWreck = {
			encounterActivationRadiusStuds = 80,
			enemies = {
				{ socketName = "Enemy_01", enemyType = "SwordAlien" },
				{ socketName = "Enemy_02", enemyType = "SwordAlien" },
			},
			consumables = {
				{ socketName = "Consumable_01", itemType = "Food" },
			},
			astronauts = {
				{ socketName = "Astronaut_01" },
			},
			lootProfileIds = {},
		},
	},
	-- Loot is intentionally empty until a POI reward is approved. A future entry
	-- names its runtime spawn API and sockets, so enabling it is data-only.
	LOOT_PROFILES = {},
}

return table.freeze(POICatalog)
