--!strict

local WorldItemPlacementRules = {}

local NORMAL_EPSILON = 1e-5

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

function WorldItemPlacementRules.ResolveSurfacePosition(
	surfacePosition: Vector3,
	surfaceNormal: Vector3,
	colliderCFrame: CFrame,
	colliderSize: Vector3,
	clearanceStuds: number
): Vector3?
	if
		not isFiniteVector3(surfacePosition)
		or not isFiniteVector3(surfaceNormal)
		or not isFiniteVector3(colliderSize)
		or not isFiniteNumber(clearanceStuds)
		or colliderSize.X <= 0
		or colliderSize.Y <= 0
		or colliderSize.Z <= 0
		or clearanceStuds < 0
	then
		return nil
	end

	local normalMagnitude = surfaceNormal.Magnitude
	if not isFiniteNumber(normalMagnitude) or normalMagnitude <= NORMAL_EPSILON then
		return nil
	end

	local normal = surfaceNormal / normalMagnitude
	local halfSize = colliderSize / 2
	local supportDistance = math.abs(colliderCFrame.RightVector:Dot(normal)) * halfSize.X
		+ math.abs(colliderCFrame.UpVector:Dot(normal)) * halfSize.Y
		+ math.abs(colliderCFrame.LookVector:Dot(normal)) * halfSize.Z
	return surfacePosition + normal * (supportDistance + clearanceStuds)
end

return table.freeze(WorldItemPlacementRules)
