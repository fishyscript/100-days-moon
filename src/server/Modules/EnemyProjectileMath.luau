--!strict

local VECTOR_EPSILON = 1e-8

local EnemyProjectileMath = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

function EnemyProjectileMath.GetEnteringSegmentFraction(
	segmentStart: Vector3,
	displacement: Vector3,
	sphereCenter: Vector3,
	sphereRadius: number
): number?
	if
		not isFiniteVector3(segmentStart)
		or not isFiniteVector3(displacement)
		or not isFiniteVector3(sphereCenter)
		or not isFiniteNumber(sphereRadius)
		or sphereRadius <= 0
	then
		return nil
	end

	local fromCenter = segmentStart - sphereCenter
	local radiusSquared = sphereRadius * sphereRadius
	if fromCenter:Dot(fromCenter) <= radiusSquared then
		return nil
	end

	local displacementSquared = displacement:Dot(displacement)
	if displacementSquared <= VECTOR_EPSILON then
		return nil
	end

	local projected = fromCenter:Dot(displacement)
	if projected >= 0 then
		return nil
	end

	local discriminant = projected * projected - displacementSquared * (fromCenter:Dot(fromCenter) - radiusSquared)
	if discriminant < 0 then
		return nil
	end

	local entryFraction = (-projected - math.sqrt(math.max(0, discriminant))) / displacementSquared
	if entryFraction < 0 or entryFraction > 1 then
		return nil
	end
	return entryFraction
end

return table.freeze(EnemyProjectileMath)
