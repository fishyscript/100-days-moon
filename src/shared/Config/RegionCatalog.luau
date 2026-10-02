--!strict

export type RegionId = "LandingBasin" | "EjectaFields" | "FractureBelt" | "ShatteredHighlands" | "DeepFrontier"

local RegionCatalog = {
	SECTOR_COUNT = 12,
	ORDER = {
		"LandingBasin",
		"EjectaFields",
		"FractureBelt",
		"ShatteredHighlands",
		"DeepFrontier",
	},
	BY_LEVEL = {
		[1] = "LandingBasin",
		[2] = "EjectaFields",
		[3] = "FractureBelt",
		[4] = "ShatteredHighlands",
		[5] = "DeepFrontier",
	},
	DEFINITIONS = {
		LandingBasin = {
			id = "LandingBasin",
			revealLevel = 1,
			displayName = "Landing Basin",
			newResources = { "Coal", "Iron" },
			continuingResources = {},
			revealHint = "Dark meteorite fields and basalt rims hold Coal and Iron.",
			formationWeights = {
				Crater = 28,
				Ridge = 24,
				Basin = 24,
				Meteorite = 16,
				Fracture = 5,
				Ejecta = 3,
			},
		},
		EjectaFields = {
			id = "EjectaFields",
			revealLevel = 2,
			displayName = "Ejecta Fields",
			newResources = { "Silver", "Rosalite" },
			continuingResources = { "Coal", "Iron" },
			revealHint = "Search pale fresh-impact walls for Silver and Rosalite.",
			formationWeights = {
				Crater = 32,
				Ejecta = 28,
				Ridge = 16,
				Meteorite = 12,
				Basin = 8,
				Fracture = 4,
			},
		},
		FractureBelt = {
			id = "FractureBelt",
			revealLevel = 3,
			displayName = "Fracture Belt",
			newResources = { "Bismuth", "Veridite" },
			continuingResources = { "Coal", "Iron", "Silver", "Rosalite" },
			revealHint = "Follow rille walls and broken basalt to Bismuth and Veridite.",
			formationWeights = {
				Fracture = 32,
				Ridge = 26,
				Crater = 14,
				Basin = 12,
				Meteorite = 9,
				Ejecta = 7,
			},
		},
		ShatteredHighlands = {
			id = "ShatteredHighlands",
			revealLevel = 4,
			displayName = "Shattered Highlands",
			newResources = { "Gold", "Lunacite" },
			continuingResources = { "Coal", "Iron", "Silver", "Rosalite", "Bismuth", "Veridite" },
			revealHint = "Central uplifts and deep highland shadows reveal Gold and Lunacite.",
			formationWeights = {
				Ridge = 30,
				Crater = 25,
				Fracture = 18,
				Basin = 13,
				Ejecta = 9,
				Meteorite = 5,
			},
		},
		DeepFrontier = {
			id = "DeepFrontier",
			revealLevel = 5,
			displayName = "Deep Frontier / Crimson Anomaly",
			newResources = { "Crimsonite" },
			continuingResources = {
				"Coal",
				"Iron",
				"Silver",
				"Rosalite",
				"Bismuth",
				"Veridite",
				"Gold",
				"Lunacite",
			},
			revealHint = "The crimson impact and isolated outer fractures hold Crimsonite.",
			formationWeights = {
				Crater = 28,
				Basin = 22,
				Fracture = 22,
				Ridge = 16,
				Meteorite = 7,
				Ejecta = 5,
			},
		},
	},
}

return table.freeze(RegionCatalog)
