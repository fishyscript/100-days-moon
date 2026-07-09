--!strict
-- GameConfig: single source of truth for all tunable game constants.
-- Rule: no magic numbers in systems — every balance value lives here,
-- so playtest tuning is a one-file edit.

local GameConfig = {
	-- Day/night cycle
	DAY_LENGTH_SECONDS = 240, -- one in-game day (tune in playtests)
	TOTAL_DAYS_TO_WIN = 100,

	-- Oxygen
	OXYGEN_MAX = 100,
	OXYGEN_DRAIN_PER_SECOND = 0.5, -- outside the shield bubble
	OXYGEN_REGEN_PER_SECOND = 5, -- inside the shield bubble

	-- Shield generator
	SHIELD_MAX_FUEL = 100,
	SHIELD_FUEL_DRAIN_PER_SECOND = 0.2,
	SHIELD_BUBBLE_RADIUS = 60,

	-- Ores (placeholder table — expand as the mining system grows)
	ORES = {
		Iron = { rarity = 1, fuelValue = 5 },
		Crystal = { rarity = 3, fuelValue = 15 },
	},
}

return GameConfig
