--!strict

local ShieldFuelRules = {}

function ShieldFuelRules.ResolveEnemyShieldDamage(
	amount: number,
	levelConfig: { enemyShieldDamageMultiplier: number? }
): number
	local multiplier = levelConfig.enemyShieldDamageMultiplier
	if multiplier == nil or multiplier ~= multiplier or multiplier < 0 or multiplier == math.huge then
		return amount
	end
	return amount * multiplier
end

function ShieldFuelRules.IsRestartRequired(
	currentLevel: number,
	currentFuelPercent: number,
	firstActiveLevel: number
): boolean
	return currentLevel >= firstActiveLevel and currentFuelPercent <= 0
end

function ShieldFuelRules.CanAcceptFuel(
	currentLevel: number,
	currentFuelPercent: number,
	firstActiveLevel: number,
	maxLevel: number
): boolean
	return currentLevel < maxLevel
		or (
			currentLevel == maxLevel
			and ShieldFuelRules.IsRestartRequired(currentLevel, currentFuelPercent, firstActiveLevel)
		)
end

function ShieldFuelRules.ResolveRestartAddition(
	currentRechargePercent: number,
	amount: number,
	fuelRequirement: number,
	maxFuelPercent: number,
	restoredFuelPercent: number
): (number, number, boolean)
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return currentRechargePercent, 0, false
	end
	local nextCharge = math.clamp(currentRechargePercent + amount / fuelRequirement * maxFuelPercent, 0, maxFuelPercent)
	local restarted = nextCharge >= maxFuelPercent
	return nextCharge, if restarted then restoredFuelPercent else 0, restarted
end

-- A drain given in raw fuel units (a latched Sapper), as the bar's next percent. It follows the
-- passive drain's limits: nothing below the first active level, nothing at the max level (which
-- has no fuel requirement and neither drains nor takes fuel), and never below the minimum.
function ShieldFuelRules.ResolveRawDrain(
	currentLevel: number,
	currentFuelPercent: number,
	rawUnits: number,
	fuelRequirement: number,
	firstActiveLevel: number,
	maxLevel: number,
	minFuelPercent: number,
	maxFuelPercent: number
): number
	if
		currentLevel < firstActiveLevel
		or currentLevel >= maxLevel
		or currentFuelPercent <= minFuelPercent
		or rawUnits ~= rawUnits
		or rawUnits <= 0
		or rawUnits == math.huge
		or fuelRequirement ~= fuelRequirement
		or fuelRequirement <= 0
		or fuelRequirement == math.huge
	then
		return currentFuelPercent
	end
	return math.max(minFuelPercent, currentFuelPercent - rawUnits / fuelRequirement * maxFuelPercent)
end

function ShieldFuelRules.IsActive(currentLevel: number, currentFuelPercent: number, firstActiveLevel: number): boolean
	return currentLevel >= firstActiveLevel and currentFuelPercent > 0
end

function ShieldFuelRules.ResolveAddition(
	currentLevel: number,
	currentFuelPercent: number,
	amount: number,
	fuelRequirement: number,
	maxFuelPercent: number,
	levelUpFuelPercent: number
): (number, number, boolean)
	local nextFuelPercent = currentFuelPercent + amount / fuelRequirement * maxFuelPercent
	if nextFuelPercent >= maxFuelPercent then
		return currentLevel + 1, levelUpFuelPercent, true
	end
	return currentLevel, math.clamp(nextFuelPercent, 0, maxFuelPercent), false
end

return table.freeze(ShieldFuelRules)
