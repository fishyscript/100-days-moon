--!strict

-- Pure rules for aliens that latch onto the generator and drain its fuel instead of fighting
-- (the Sapper, docs/specs/exploration-content.md). A definition is a latcher when it sets
-- generatorFuelDrainPerSecond.

local EnemyLatchRules = {}

local function isPositiveFinite(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

function EnemyLatchRules.IsLatcher(generatorFuelDrainPerSecond: number?): boolean
	return generatorFuelDrainPerSecond ~= nil
end

-- A latcher never targets a player: not the nearest one, not one who hit it, and not while the
-- generator is destroyed and other aliens hunt.
function EnemyLatchRules.CanTargetPlayers(isLatcher: boolean): boolean
	return not isLatcher
end

-- Latched: committed to the generator, close enough with a clear line, and not knocked back. A
-- destroyed generator (Life Support Critical) has nothing to drain, so latchers let go.
function EnemyLatchRules.ShouldLatch(
	isLatcher: boolean,
	isRunActive: boolean,
	isCommitted: boolean,
	isGeneratorCritical: boolean,
	isWithinReach: boolean,
	hasClearLine: boolean,
	isStaggered: boolean
): boolean
	return isLatcher
		and isRunActive
		and isCommitted
		and not isGeneratorCritical
		and isWithinReach
		and hasClearLine
		and not isStaggered
end

-- Returns why a latcher's definition is invalid, or nil. Other definitions always pass.
function EnemyLatchRules.GetDefinitionError(
	generatorFuelDrainPerSecond: number?,
	attackMode: string,
	attackDamage: number,
	shieldDamageRawUnits: number
): string?
	if generatorFuelDrainPerSecond == nil then
		return nil
	end
	if not isPositiveFinite(generatorFuelDrainPerSecond) then
		return "generatorFuelDrainPerSecond must be a positive finite number"
	end
	if attackMode ~= "Melee" then
		return "a fuel-draining alien must use the Melee attack mode"
	end
	if attackDamage ~= 0 or shieldDamageRawUnits ~= 0 then
		return "a fuel-draining alien deals no player or generator damage"
	end
	return nil
end

return table.freeze(EnemyLatchRules)
