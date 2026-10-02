--!strict

local LevelBoundaryRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

function LevelBoundaryRules.ResolveCorrection(
	position: Vector3,
	center: Vector3,
	radius: number,
	safeInset: number
): Vector3?
	if
		not isFiniteVector3(position)
		or not isFiniteVector3(center)
		or not isFiniteNumber(radius)
		or radius <= 0
		or not isFiniteNumber(safeInset)
		or safeInset < 0
		or safeInset >= radius
	then
		return nil
	end

	local offsetX = position.X - center.X
	local offsetZ = position.Z - center.Z
	local distanceSquared = offsetX * offsetX + offsetZ * offsetZ
	local radiusSquared = radius * radius
	if not isFiniteNumber(distanceSquared) or not isFiniteNumber(radiusSquared) or distanceSquared <= radiusSquared then
		return nil
	end

	local distance = math.sqrt(distanceSquared)
	local correctedRadius = radius - safeInset
	local scale = correctedRadius / distance
	return Vector3.new(center.X + offsetX * scale, position.Y, center.Z + offsetZ * scale)
end

function LevelBoundaryRules.RemoveOutwardHorizontalVelocity(
	position: Vector3,
	center: Vector3,
	velocity: Vector3
): Vector3
	if not isFiniteVector3(velocity) then
		return Vector3.zero
	end
	if not isFiniteVector3(position) or not isFiniteVector3(center) then
		return velocity
	end

	local radialOffset = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
	local radialDistance = radialOffset.Magnitude
	if not isFiniteNumber(radialDistance) or radialDistance <= 0 then
		return velocity
	end

	local outwardDirection = radialOffset / radialDistance
	local outwardSpeed = Vector3.new(velocity.X, 0, velocity.Z):Dot(outwardDirection)
	if not isFiniteNumber(outwardSpeed) then
		return Vector3.zero
	end
	if outwardSpeed <= 0 then
		return velocity
	end

	return velocity - outwardDirection * outwardSpeed
end

return table.freeze(LevelBoundaryRules)
