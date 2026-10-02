--!strict

local EnemyStuckRules = {}

function EnemyStuckRules.AdvanceRecoveryStage(
	expectedMovement: boolean,
	elapsedSeconds: number,
	horizontalProgressStuds: number,
	sampleSeconds: number,
	minimumProgressStuds: number,
	currentStage: number,
	maximumStage: number
): (boolean, number, boolean)
	if not expectedMovement then
		return true, 0, false
	end
	if elapsedSeconds < sampleSeconds then
		return false, currentStage, false
	end
	if horizontalProgressStuds >= minimumProgressStuds then
		return true, 0, true
	end
	return true, math.min(maximumStage, currentStage + 1), false
end

return table.freeze(EnemyStuckRules)
