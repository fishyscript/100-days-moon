--!strict

local WorldItemPlacementRules = {}

local NORMAL_EPSILON = 1e-5

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

function WorldItemPlacementRules.ResolveWorldAlignedSize(colliderCFrame: CFrame, colliderSize: Vector3): Vector3?
	if not isFiniteVector3(colliderSize) or colliderSize.X <= 0 or colliderSize.Y <= 0 or colliderSize.Z <= 0 then
		return nil
	end
	local right, up, forward = colliderCFrame.RightVector, colliderCFrame.UpVector, colliderCFrame.LookVector
	local size = Vector3.new(
		math.abs(right.X) * colliderSize.X + math.abs(up.X) * colliderSize.Y + math.abs(forward.X) * colliderSize.Z,
		math.abs(right.Y) * colliderSize.X + math.abs(up.Y) * colliderSize.Y + math.abs(forward.Y) * colliderSize.Z,
		math.abs(right.Z) * colliderSize.X + math.abs(up.Z) * colliderSize.Y + math.abs(forward.Z) * colliderSize.Z
	)
	return if isFiniteVector3(size) then size else nil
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

-- Queries are injected so the same bounded search can be tested without engine physics.
function WorldItemPlacementRules.ResolveReachableSegment(
	origin: Vector3,
	destination: Vector3,
	itemSize: Vector3,
	clearance: number,
	step: number,
	sweep: (Vector3, Vector3, Vector3) -> number?,
	occupied: (Vector3) -> boolean,
	support: (Vector3) -> Vector3?
): Vector3?
	local direction = destination - origin
	local distance = direction.Magnitude
	if
		not isFiniteVector3(origin)
		or not isFiniteVector3(destination)
		or not isFiniteVector3(itemSize)
		or itemSize.X <= 0
		or itemSize.Y <= 0
		or itemSize.Z <= 0
		or not isFiniteNumber(clearance)
		or clearance < 0
		or not isFiniteNumber(step)
		or step <= 0
		or not isFiniteNumber(distance)
		or distance <= NORMAL_EPSILON
		or occupied(origin)
	then
		return nil
	end
	local hitDistance = sweep(origin, itemSize, direction)
	local reachable = if hitDistance then math.max(0, math.min(distance, hitDistance - clearance)) else distance
	local unit = direction / distance
	for index = 0, math.ceil(reachable / step) do
		local candidate = support(origin + unit * math.max(0, reachable - index * step))
		local horizontalDistance = if candidate
			then Vector3.new(candidate.X - origin.X, 0, candidate.Z - origin.Z).Magnitude
			else math.huge
		if candidate and horizontalDistance <= distance and not occupied(candidate) then
			local path = candidate - origin
			local obstruction = if path.Magnitude > NORMAL_EPSILON then sweep(origin, itemSize, path) else nil
			if obstruction == nil then
				return candidate
			end
		end
	end
	return nil
end

-- Preserve a known-clear pose when a requested drag intersects the environment.
-- The lift search is only for an initially embedded item, never normal throwing.
function WorldItemPlacementRules.ResolveDragPosition(
	lastClear: Vector3?,
	destination: Vector3,
	clearance: number,
	maximumLift: number,
	searchStep: number,
	occupied: (Vector3) -> boolean,
	sweep: (Vector3, Vector3) -> number?
): Vector3?
	if
		not isFiniteVector3(destination)
		or not isFiniteNumber(clearance)
		or clearance < 0
		or not isFiniteNumber(maximumLift)
		or maximumLift < 0
		or not isFiniteNumber(searchStep)
		or searchStep <= 0
	then
		return nil
	end
	local origin = if lastClear and isFiniteVector3(lastClear) and not occupied(lastClear) then lastClear else nil
	if origin then
		local path = destination - origin
		local distance = path.Magnitude
		if distance <= NORMAL_EPSILON then
			return origin
		end
		local hitDistance = sweep(origin, path)
		local candidate = if hitDistance ~= nil
			then origin + path.Unit * math.clamp(hitDistance - clearance, 0, distance)
			else destination
		return if occupied(candidate) then origin else candidate
	end
	for index = 0, math.floor(maximumLift / searchStep) do
		local candidate = destination + Vector3.new(0, index * searchStep, 0)
		if not occupied(candidate) then
			return candidate
		end
	end
	return nil
end

return table.freeze(WorldItemPlacementRules)
