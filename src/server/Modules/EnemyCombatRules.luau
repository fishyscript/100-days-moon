--!strict

local VECTOR_EPSILON = 1e-8

local EnemyCombatRules = {}

local function getPerpendicularAxis(direction: Vector3): Vector3
	local axis = direction:Cross(Vector3.yAxis)
	if axis.Magnitude <= VECTOR_EPSILON then
		axis = direction:Cross(Vector3.xAxis)
	end
	return axis.Unit
end

function EnemyCombatRules.ClampAimDirection(
	committedDirection: Vector3,
	desiredDirection: Vector3,
	maxCorrectionDegrees: number
): Vector3?
	if
		committedDirection.Magnitude <= VECTOR_EPSILON
		or desiredDirection.Magnitude <= VECTOR_EPSILON
		or maxCorrectionDegrees < 0
	then
		return nil
	end

	local committed = committedDirection.Unit
	local desired = desiredDirection.Unit
	local dot = math.clamp(committed:Dot(desired), -1, 1)
	local angle = math.acos(dot)
	local maximumAngle = math.rad(maxCorrectionDegrees)
	if angle <= maximumAngle then
		return desired
	end
	if maximumAngle <= 0 then
		return committed
	end

	local axis = committed:Cross(desired)
	if axis.Magnitude <= VECTOR_EPSILON then
		axis = getPerpendicularAxis(committed)
	else
		axis = axis.Unit
	end
	return CFrame.fromAxisAngle(axis, maximumAngle):VectorToWorldSpace(committed).Unit
end

function EnemyCombatRules.CanApplyFullReaction(now: number, nextAllowedAt: number): boolean
	return now >= nextAllowedAt
end

return table.freeze(EnemyCombatRules)
