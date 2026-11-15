--!strict

-- Generator health maths (docs/specs/generator-health-and-oxygen-bubble.md). Alien hits remove
-- health, repairs add it, health 0 starts Life Support Critical, and repairing past the recover
-- share ends it. Fuel is separate and never takes alien damage. Pure, so it is tested offline.

local GeneratorHealthRules = {}

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- Maximum health at `level`; 0 below the first active level or for an unknown level.
function GeneratorHealthRules.GetMaxHealth(level: number, maxByLevel: { number }): number
	if not finite(level) or level < 1 then
		return 0
	end
	local value = maxByLevel[math.floor(level)]
	return if finite(value) and value > 0 then value else 0
end

-- One alien hit: `rawDamage` scaled by the level's multiplier, never below 0 health.
-- Returns the new health and the health removed.
function GeneratorHealthRules.ApplyDamage(health: number, rawDamage: number, multiplier: number): (number, number)
	if not finite(health) or health <= 0 or not finite(rawDamage) or rawDamage <= 0 then
		return math.max(0, if finite(health) then health else 0), 0
	end
	local scale = if finite(multiplier) and multiplier >= 0 then multiplier else 1
	local removed = math.min(health, rawDamage * scale)
	return health - removed, removed
end

-- Health repaired over `seconds` at `perSecond`, capped at `maxHealth`.
-- Returns the new health and the health added.
function GeneratorHealthRules.ApplyRepair(
	health: number,
	maxHealth: number,
	perSecond: number,
	seconds: number
): (number, number)
	if not finite(health) or not finite(maxHealth) or maxHealth <= 0 then
		return if finite(health) then math.max(0, health) else 0, 0
	end
	local current = math.clamp(health, 0, maxHealth)
	if not finite(perSecond) or perSecond <= 0 or not finite(seconds) or seconds <= 0 then
		return current, 0
	end
	local added = math.min(maxHealth - current, perSecond * seconds)
	return current + added, added
end

-- The repair rate for one player: the hammer rate when they carry the Repair Hammer.
function GeneratorHealthRules.GetRepairRate(hasHammer: boolean, handsPerSecond: number, hammerPerSecond: number): number
	local rate = if hasHammer then hammerPerSecond else handsPerSecond
	return if finite(rate) and rate > 0 then rate else 0
end

-- Health 0 starts Life Support Critical.
function GeneratorHealthRules.IsDestroyed(health: number): boolean
	return not finite(health) or health <= 0
end

-- Critical ends once repairs bring health to `recoverPercent` of the maximum.
function GeneratorHealthRules.HasRecovered(health: number, maxHealth: number, recoverPercent: number): boolean
	if not finite(health) or not finite(maxHealth) or maxHealth <= 0 or not finite(recoverPercent) then
		return false
	end
	return health / maxHealth * 100 >= recoverPercent
end

-- The run is lost when the critical deadline passes before the generator recovers.
function GeneratorHealthRules.HasCriticalExpired(now: number, endsAt: number?): boolean
	return endsAt ~= nil and finite(endsAt) and finite(now) and now >= endsAt
end

-- Health as a share of the maximum, 0..1, for the health bar.
function GeneratorHealthRules.GetRatio(health: any, maxHealth: any): number
	if not finite(health) or not finite(maxHealth) or maxHealth <= 0 then
		return 0
	end
	return math.clamp(health / maxHealth, 0, 1)
end

-- The restart fix: a restart charge credits exactly the fuel paid, as a share of the level's
-- requirement, instead of a flat percentage of the bar.
function GeneratorHealthRules.ResolveRestartFuelPercent(
	paidFuel: number,
	levelFuelRequirement: number,
	maxFuelPercent: number
): number
	if not finite(paidFuel) or paidFuel <= 0 or not finite(maxFuelPercent) or maxFuelPercent <= 0 then
		return 0
	end
	-- The top level has no requirement; the caller passes its capacity instead.
	if not finite(levelFuelRequirement) or levelFuelRequirement <= 0 then
		return 0
	end
	return math.min(maxFuelPercent, paidFuel / levelFuelRequirement * maxFuelPercent)
end

return table.freeze(GeneratorHealthRules)
