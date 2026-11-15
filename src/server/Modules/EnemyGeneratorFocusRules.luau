--!strict

-- Pure rules for raid aliens that head for the generator and strike it. There is no defence
-- dome: once the generator has first activated, every shield-capable alien commits to it
-- (docs/specs/generator-health-and-oxygen-bubble.md, decision 3).

local EnemyGeneratorFocusRules = {}

local HORIZONTAL_EPSILON = 1e-4

local function getHorizontalDistance(from: Vector3, to: Vector3): number
	local offset = from - to
	return Vector2.new(offset.X, offset.Z).Magnitude
end

-- Before the first activation (the opening and First Contact) there is no generator to attack.
function EnemyGeneratorFocusRules.IsFocusActive(hasEverActivated: boolean, isRunActive: boolean): boolean
	return hasEverActivated and isRunActive
end

function EnemyGeneratorFocusRules.ShouldCommit(canTargetShield: boolean, focusActive: boolean): boolean
	return canTargetShield and focusActive
end

-- With no player to fight, a committed alien (or a forced raid alien before the first
-- activation) walks to the generator's stop ring.
function EnemyGeneratorFocusRules.ShouldTargetGenerator(
	canTargetShield: boolean,
	isCommitted: boolean,
	forceShieldTarget: boolean
): boolean
	return canTargetShield and (isCommitted or forceShieldTarget)
end

-- A destroyed generator (Life Support Critical) takes no hits, so aliens leave it alone.
function EnemyGeneratorFocusRules.CanAttackGenerator(isCommitted: boolean, isGeneratorCritical: boolean): boolean
	return isCommitted and not isGeneratorCritical
end

-- While the generator is destroyed, committed aliens hunt living players at any distance.
function EnemyGeneratorFocusRules.ShouldHuntPlayers(isCommitted: boolean, isGeneratorCritical: boolean): boolean
	return isCommitted and isGeneratorCritical
end

-- Committed aliens only turn on unprovoked players close by; others use their normal radius.
function EnemyGeneratorFocusRules.GetPlayerAcquireRadius(
	isCommitted: boolean,
	normalAcquireRadiusStuds: number,
	engageRadiusStuds: number
): number
	return if isCommitted then math.min(normalAcquireRadiusStuds, engageRadiusStuds) else normalAcquireRadiusStuds
end

function EnemyGeneratorFocusRules.ShouldRetainProvokedTarget(
	isCommitted: boolean,
	isLivingPlayer: boolean,
	isWithinNormalTargetLimits: boolean
): boolean
	return isLivingPlayer and (not isCommitted or isWithinNormalTargetLimits)
end

function EnemyGeneratorFocusRules.ShouldIgnoreSpawnLeash(
	forceShieldTarget: boolean,
	isCommitted: boolean,
	hasArrived: boolean
): boolean
	return forceShieldTarget or (isCommitted and hasArrived)
end

function EnemyGeneratorFocusRules.IsFuelBlockingThreat(
	enemyPosition: Vector3,
	generatorPosition: Vector3,
	shieldRadiusStuds: number,
	generatorRadiusStuds: number
): boolean
	if shieldRadiusStuds <= 0 or generatorRadiusStuds <= 0 then
		return false
	end
	local offset = enemyPosition - generatorPosition
	return offset.Magnitude <= shieldRadiusStuds or Vector2.new(offset.X, offset.Z).Magnitude <= generatorRadiusStuds
end

function EnemyGeneratorFocusRules.IsWithinStopRadius(
	enemyPosition: Vector3,
	generatorPosition: Vector3,
	stopRadiusStuds: number
): boolean
	if stopRadiusStuds <= 0 then
		return false
	end
	return getHorizontalDistance(enemyPosition, generatorPosition) <= stopRadiusStuds
end

function EnemyGeneratorFocusRules.GetApproachPosition(
	enemyPosition: Vector3,
	generatorPosition: Vector3,
	stopRadiusStuds: number
): Vector3
	local offset = enemyPosition - generatorPosition
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	local direction = if horizontalOffset.Magnitude > HORIZONTAL_EPSILON then horizontalOffset.Unit else Vector3.xAxis
	return generatorPosition + direction * stopRadiusStuds
end

-- Melee reach is measured horizontally from the alien to the generator body's surface.
function EnemyGeneratorFocusRules.IsWithinStrikeReach(
	enemyPosition: Vector3,
	generatorPosition: Vector3,
	bodyRadiusStuds: number,
	reachStuds: number
): boolean
	if bodyRadiusStuds < 0 or reachStuds <= 0 then
		return false
	end
	return getHorizontalDistance(enemyPosition, generatorPosition) - bodyRadiusStuds <= reachStuds
end

-- A ray or bolt reaches the generator when it hits the generator collision, or lands within the
-- body radius of its centre.
function EnemyGeneratorFocusRules.IsGeneratorContact(
	hitName: string,
	collisionName: string,
	hitPosition: Vector3,
	generatorPosition: Vector3,
	bodyRadiusStuds: number
): boolean
	return hitName == collisionName
		or (bodyRadiusStuds > 0 and (hitPosition - generatorPosition).Magnitude <= bodyRadiusStuds)
end

return table.freeze(EnemyGeneratorFocusRules)
