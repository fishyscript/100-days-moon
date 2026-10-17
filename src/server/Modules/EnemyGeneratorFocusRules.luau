--!strict

local EnemyGeneratorFocusRules = {}

local HORIZONTAL_EPSILON = 1e-4

function EnemyGeneratorFocusRules.ShouldBeginBreach(
	wasShieldActive: boolean,
	isShieldActive: boolean,
	hasEverActivated: boolean
): boolean
	return wasShieldActive and not isShieldActive and hasEverActivated
end

function EnemyGeneratorFocusRules.ResolveBreachPhase(
	wasBreached: boolean,
	wasShieldActive: boolean,
	isShieldActive: boolean,
	hasEverActivated: boolean
): boolean
	if isShieldActive then
		return false
	end
	return wasBreached or EnemyGeneratorFocusRules.ShouldBeginBreach(wasShieldActive, isShieldActive, hasEverActivated)
end

function EnemyGeneratorFocusRules.ShouldCommit(canTargetShield: boolean, breachPhaseActive: boolean): boolean
	return canTargetShield and breachPhaseActive
end

function EnemyGeneratorFocusRules.ShouldPrioritizeInitialArrival(isCommitted: boolean, hasArrived: boolean): boolean
	return isCommitted and not hasArrived
end

function EnemyGeneratorFocusRules.CanMoveDirectlyToGenerator(
	isCommitted: boolean,
	isShieldActive: boolean,
	isInsideActiveShield: boolean,
	forceShieldTarget: boolean?
): boolean
	return (isCommitted and (not isShieldActive or isInsideActiveShield))
		or (forceShieldTarget == true and not isShieldActive)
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
	local offset = enemyPosition - generatorPosition
	return Vector2.new(offset.X, offset.Z).Magnitude <= stopRadiusStuds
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

return table.freeze(EnemyGeneratorFocusRules)
