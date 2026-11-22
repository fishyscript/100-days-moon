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

-- Below the max level fuel always goes in (a full bar levels up). The max level takes fuel while
-- its bar isn't full, or for a restart (docs/specs/playtest-2026-11-22-features.md, part 4).
function ShieldFuelRules.CanAcceptFuel(
	currentLevel: number,
	currentFuelPercent: number,
	firstActiveLevel: number,
	maxLevel: number,
	maxFuelPercent: number
): boolean
	return currentLevel < maxLevel
		or (
			currentLevel == maxLevel
			and (
				ShieldFuelRules.IsRestartRequired(currentLevel, currentFuelPercent, firstActiveLevel)
				or currentFuelPercent < maxFuelPercent
			)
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
-- passive drain's limits: nothing below the first active level and never below the minimum. At
-- the max level the caller passes that level's tank size as the fuel requirement.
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
		or currentLevel > maxLevel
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

-- At the max level a fuel piece goes in only if it fits whole. A piece refused at a full bar
-- waits in the intake; without this the next drain tick would let the intake eat it for the
-- sliver of room just freed (full review, 2026-11-22). Below the max level fuel always fits: a
-- full bar levels up. `fuelRequirement` is the max level's tank size there.
function ShieldFuelRules.FitsWhole(
	currentLevel: number,
	currentFuelPercent: number,
	amount: number,
	fuelRequirement: number,
	maxLevel: number,
	maxFuelPercent: number
): boolean
	if currentLevel < maxLevel then
		return true
	end
	if
		amount ~= amount
		or amount <= 0
		or amount == math.huge
		or fuelRequirement ~= fuelRequirement
		or fuelRequirement <= 0
		or fuelRequirement == math.huge
	then
		return false
	end
	return currentFuelPercent + amount / fuelRequirement * maxFuelPercent <= maxFuelPercent + 1e-6
end

-- At the max level `fuelRequirement` is the tank size: the bar fills to full and never levels up.
function ShieldFuelRules.ResolveAddition(
	currentLevel: number,
	currentFuelPercent: number,
	amount: number,
	fuelRequirement: number,
	maxFuelPercent: number,
	levelUpFuelPercent: number,
	maxLevel: number
): (number, number, boolean)
	local nextFuelPercent = currentFuelPercent + amount / fuelRequirement * maxFuelPercent
	if currentLevel >= maxLevel then
		return currentLevel, math.clamp(nextFuelPercent, 0, maxFuelPercent), false
	elseif nextFuelPercent >= maxFuelPercent then
		return currentLevel + 1, levelUpFuelPercent, true
	end
	return currentLevel, math.clamp(nextFuelPercent, 0, maxFuelPercent), false
end

return table.freeze(ShieldFuelRules)
