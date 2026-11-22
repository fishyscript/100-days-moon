--!strict

export type ClassModifiers = {
	miningDamageMultiplier: number,
	hungerDrainMultiplier: number,
	generatorFuelCreditMultiplier: number,
	movementSpeedMultiplier: number,
	maxHealthMultiplier: number,
	meleeDamageMultiplier: number,
	medicHealAmount: number,
	medicHealIntervalSeconds: number,
	medicHealRadiusStuds: number,
	medicDamageCooldownSeconds: number,
	oxygenDrainMultiplier: number,
}

-- A class earned outside the shop: it never appears in stock and can't be bought,
-- rerolled or gifted. The class menu shows these texts in place of price and stock.
export type ExclusiveInfo = {
	priceText: string,
	stockText: string,
}

export type ClassDefinition = {
	displayName: string,
	role: string,
	benefits: { string }?,
	drawbacks: { string }?,
	tagline: string,
	description: string,
	icon: string,
	cost: number,
	attributes: { [string]: number },
	startingItems: { string },
	startingItem: { name: string, description: string, icon: string },
	modifiers: ClassModifiers,
	exclusive: ExclusiveInfo?,
}

local DEFAULT_MODIFIERS: ClassModifiers = {
	miningDamageMultiplier = 1,
	hungerDrainMultiplier = 1,
	generatorFuelCreditMultiplier = 1,
	movementSpeedMultiplier = 1,
	maxHealthMultiplier = 1,
	meleeDamageMultiplier = 1,
	medicHealAmount = 0,
	medicHealIntervalSeconds = 0,
	medicHealRadiusStuds = 0,
	medicDamageCooldownSeconds = 0,
	oxygenDrainMultiplier = 1,
}

local function modifiers(overrides: { [string]: number }?): ClassModifiers
	local result: any = table.clone(DEFAULT_MODIFIERS)
	if overrides then
		for key, value in overrides do
			result[key] = value
		end
	end
	return table.freeze(result) :: ClassModifiers
end

local function stats(
	survivability: number,
	mobility: number,
	combat: number,
	utility: number,
	resourceEfficiency: number
): { [string]: number }
	return table.freeze({
		Survivability = survivability,
		Mobility = mobility,
		Combat = combat,
		Utility = utility,
		ResourceEfficiency = resourceEfficiency,
	})
end

local function foodKit(fallbackClassIcon: string)
	return table.freeze({
		name = "RATION BAR",
		description = "Standard pickaxe and bracelet, plus one Ration Bar.\nFood does not replenish after revival.",
		-- Ration Bar has no dedicated uploaded icon yet; the class icon is an honest fallback.
		icon = fallbackClassIcon,
	})
end

local function definition(value: ClassDefinition): ClassDefinition
	return table.freeze(value)
end

local ORDER = table.freeze({ "Astronaut", "Medic", "Prospector", "Engineer", "Scout", "Security", "Pioneer" })
-- Earned-only classes, listed after the shop ones in the class menu.
local EXCLUSIVE_ORDER = table.freeze({ "Pioneer" })
local DEFINITIONS: { [string]: ClassDefinition } = {
	Astronaut = definition({
		displayName = "RECRUIT",
		benefits = table.freeze({ "Free and always available." }),
		drawbacks = table.freeze({ "No class bonuses." }),
		role = "GENERAL OPERATIONS",
		tagline = "READY FOR ANY MISSION.",
		description = "A balanced expedition generalist with no bonuses or drawbacks.",
		-- The recruit emblem (assets/ui/icons/classes/recruit.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://125816420876080.
		icon = "rbxassetid://125146539580567",
		cost = 0,
		attributes = stats(5, 5, 5, 5, 5),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://125146539580567"),
		modifiers = modifiers(),
	}),
	Medic = definition({
		displayName = "MEDIC",
		benefits = table.freeze({ "Heals nearby crew 1 HP every 2 seconds" }),
		drawbacks = table.freeze({ "10% less mining damage" }),
		role = "FIELD SUPPORT",
		tagline = "KEEP THE CREW STANDING.",
		description = "Heals nearby living teammates, including you, for 1 HP every 2 seconds within 10 studs after 10 seconds without damage. Mining damage is 10% lower. Multiple Medics do not stack.",
		-- The medic emblem (assets/ui/icons/classes/medic.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://71862569603413.
		icon = "rbxassetid://90609576879300",
		cost = 750,
		attributes = stats(7, 5, 4, 9, 4),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://90609576879300"),
		modifiers = modifiers({
			miningDamageMultiplier = 0.9,
			medicHealAmount = 1,
			medicHealIntervalSeconds = 2,
			medicHealRadiusStuds = 10,
			medicDamageCooldownSeconds = 10,
		}),
	}),
	Prospector = definition({
		displayName = "SALVAGER",
		benefits = table.freeze({ "15% more mining damage" }),
		drawbacks = table.freeze({ "Hunger drains 10% faster" }),
		role = "RESOURCE SPECIALIST",
		tagline = "BREAK GROUND. FEED THE MISSION.",
		description = "Deals 15% more mining damage, but hunger drains 10% faster.",
		-- The salvager emblem (assets/ui/icons/classes/salvager.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://71585335072653.
		icon = "rbxassetid://110352095379791",
		cost = 100,
		attributes = stats(5, 5, 4, 5, 9),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://110352095379791"),
		modifiers = modifiers({ miningDamageMultiplier = 1.15, hungerDrainMultiplier = 1.1 }),
	}),
	Engineer = definition({
		displayName = "ENGINEER",
		benefits = table.freeze({ "Fuel you deposit counts 15% more" }),
		drawbacks = table.freeze({ "10% less mining damage" }),
		role = "GENERATOR SPECIALIST",
		tagline = "MAKE EVERY FUEL CELL COUNT.",
		description = "Fuel you deposit credits 15% more generator fuel. Mining damage is 10% lower.",
		-- The engineer emblem (assets/ui/icons/classes/engineer.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://109029590135144.
		icon = "rbxassetid://124176648988111",
		cost = 900,
		attributes = stats(5, 5, 4, 8, 7),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://124176648988111"),
		modifiers = modifiers({ generatorFuelCreditMultiplier = 1.15, miningDamageMultiplier = 0.9 }),
	}),
	Scout = definition({
		displayName = "SCOUT",
		benefits = table.freeze({ "Walks and sprints 8% faster" }),
		drawbacks = table.freeze({ "10% less maximum health" }),
		role = "RECONNAISSANCE",
		tagline = "MOVE FAST. FIND THE WAY.",
		description = "Walks and sprints 8% faster, but has 10% less maximum health.",
		-- The scout emblem (assets/ui/icons/classes/scout.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://88027720770870.
		icon = "rbxassetid://128333350312555",
		cost = 750,
		attributes = stats(4, 8, 5, 7, 5),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://128333350312555"),
		modifiers = modifiers({ movementSpeedMultiplier = 1.08, maxHealthMultiplier = 0.9 }),
	}),
	Security = definition({
		displayName = "SECURITY",
		benefits = table.freeze({ "10% more melee damage" }),
		drawbacks = table.freeze({ "Walks and sprints 8% slower" }),
		role = "AREA DEFENSE",
		tagline = "HOLD THE LINE.",
		description = "Deals 10% more melee damage, but moves 8% slower while walking or sprinting.",
		-- The security emblem (assets/ui/icons/classes/security.svg, uploaded 2026-11-22;
		-- docs/assets/class-emblems.md). Was the flat white rbxassetid://94172988287886.
		icon = "rbxassetid://72055922254568",
		cost = 900,
		attributes = stats(6, 4, 8, 5, 5),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://72055922254568"),
		modifiers = modifiers({ meleeDamageMultiplier = 1.1, movementSpeedMultiplier = 0.92 }),
	}),
	-- Day 7 of Daily Rewards, the first week only (docs/specs/lobby-daily-rewards.md).
	Pioneer = definition({
		displayName = "PIONEER",
		-- No drawbacks: the menu shows only its two benefits.
		benefits = table.freeze({ "Uses 15% less oxygen", "Walks and sprints 5% faster" }),
		role = "FRONTIER EXPLORER",
		tagline = "THE FIRST BOOTS ON THE MOON.",
		description = "Uses 15% less oxygen and walks and sprints 5% faster, with no drawback. Earned only on Day 7 of Daily Rewards.",
		-- The Pioneer emblem (DailyRewardConfig.ICONS.PioneerEmblem, uploaded 2026-11-08).
		icon = "rbxassetid://110746642528346",
		cost = 0,
		attributes = stats(7, 7, 5, 6, 6),
		startingItems = table.freeze({ "RationBar" }),
		startingItem = foodKit("rbxassetid://110746642528346"),
		modifiers = modifiers({ oxygenDrainMultiplier = 0.85, movementSpeedMultiplier = 1.05 }),
		exclusive = table.freeze({ priceText = "DAY 7", stockText = "Day 7" }),
	}),
}
table.freeze(DEFINITIONS)

return table.freeze({
	DEFAULT_CLASS_ID = "Astronaut",
	ORDER = ORDER,
	EXCLUSIVE_ORDER = EXCLUSIVE_ORDER,
	-- Cheapest first; docs/specs/lobby-shop.md "Before the shop".
	SHOP_ORDER = table.freeze({ "Astronaut", "Prospector", "Medic", "Scout", "Engineer", "Security" }),
	DEFINITIONS = DEFINITIONS,
	MODIFIER_DEFAULTS = table.freeze(DEFAULT_MODIFIERS),
	ATTRIBUTES = table.freeze({
		EQUIPPED_CLASS_ID = "EquippedClassId",
		MUTATION_PENDING = "ClassMutationPending",
		TRAVEL_PENDING = "ClassTravelPending",
		EXPEDITION_CLASS_ID = "ExpeditionClassId",
	}),
	RUNTIME = table.freeze({ UPDATE_INTERVAL_SECONDS = 2 }),
	STARTING_ITEM_TYPES = table.freeze({ RationBar = true }),
	SHOP = table.freeze({
		RESET_INTERVAL_SECONDS = 86_400,
		REROLL_COST = 25,
		STOCK_ODDS = table.freeze({
			Astronaut = table.freeze({ normal = 1, lucky = 1 }),
			Prospector = table.freeze({ normal = 0.5, lucky = 0.9 }),
			Medic = table.freeze({ normal = 0.35, lucky = 0.75 }),
			Scout = table.freeze({ normal = 0.35, lucky = 0.75 }),
			Engineer = table.freeze({ normal = 0.25, lucky = 0.6 }),
			Security = table.freeze({ normal = 0.25, lucky = 0.6 }),
		}),
		COMMAND_COOLDOWN_SECONDS = 0.35,
		SYNC_COOLDOWN_SECONDS = 0.2,
		SAVE_RETRY_SECONDS = 2,
		CLIENT_REQUEST_TIMEOUT_SECONDS = 35,
		CLIENT_SYNC_RETRY_SECONDS = 3,
	}),
})
