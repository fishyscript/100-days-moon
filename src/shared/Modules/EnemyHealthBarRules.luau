--!strict

-- Pure rules for the enemy health bars (docs/specs/enemy-health-bars.md). Numbers only, so
-- they run offline; the controller turns instances into these inputs.

local EnemyHealthBarRules = {}

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- nil means "nothing to show": bad health input never draws a guessed bar.
function EnemyHealthBarRules.GetHealthRatio(health: unknown, maxHealth: unknown): number?
	if not isFiniteNumber(health) or not isFiniteNumber(maxHealth) then
		return nil
	end
	local current, maximum = health :: number, maxHealth :: number
	if maximum <= 0 then
		return nil
	end
	return math.clamp(current / maximum, 0, 1)
end

-- EnemyDead starts false (not nil) on live enemies, so only an explicit true counts as dead.
-- Health can reach 0 a moment before EnemyDead and the tag swap arrive.
function EnemyHealthBarRules.IsAlive(enemyDead: unknown, ratio: number?): boolean
	return enemyDead ~= true and ratio ~= nil and ratio > 0
end

-- A shown bar hides past maxDistance; a hidden one returns only inside maxDistance - hysteresis.
function EnemyHealthBarRules.ShouldShow(
	hudVisible: boolean,
	alive: boolean,
	hasRoot: boolean,
	distance: number,
	wasShown: boolean,
	maxDistance: number,
	hysteresis: number
): boolean
	if not hudVisible or not alive or not hasRoot then
		return false
	end
	if not isFiniteNumber(distance) or distance < 0 or not isFiniteNumber(maxDistance) then
		return false
	end
	local margin = if isFiniteNumber(hysteresis) then math.max(0, hysteresis) else 0
	local limit = if wasShown then maxDistance else maxDistance - margin
	return distance <= limit
end

-- Height of the bar's base above the root part. nil falls back to a configured height.
function EnemyHealthBarRules.GetHeightOffset(rootY: number, headTopY: number, margin: number): number?
	if not isFiniteNumber(rootY) or not isFiniteNumber(headTopY) or not isFiniteNumber(margin) then
		return nil
	end
	local offset = headTopY - rootY + margin
	return if offset > 0 then offset else nil
end

-- Transparency of an element whose fully shown transparency is baseTransparency.
function EnemyHealthBarRules.GetTransparency(baseTransparency: number, opacity: number): number
	if not isFiniteNumber(baseTransparency) or not isFiniteNumber(opacity) then
		return 1
	end
	return 1 - (1 - math.clamp(baseTransparency, 0, 1)) * math.clamp(opacity, 0, 1)
end

return table.freeze(EnemyHealthBarRules)
