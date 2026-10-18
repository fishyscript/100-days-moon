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
