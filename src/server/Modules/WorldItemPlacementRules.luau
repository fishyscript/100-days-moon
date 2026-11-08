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

local function clipSlab(start: number, delta: number, half: number, enter: number, exit: number): (number, number)
	if math.abs(delta) <= NORMAL_EPSILON then
		-- Parallel to this slab: inside it the whole way, or never.
		if math.abs(start) <= half then
			return enter, exit
		end
		return 1, 0
	end
	local near, far = (-half - start) / delta, (half - start) / delta
	if near > far then
		near, far = far, near
	end
	return math.max(enter, near), math.min(exit, far)
end

-- How far along origin -> destination (0 to 1) the segment first touches the box: 0 when it
-- starts inside, nil when it misses.
function WorldItemPlacementRules.ResolveSegmentEntry(
	origin: Vector3,
	destination: Vector3,
	boxCFrame: CFrame,
	boxSize: Vector3
): number?
	if
		not isFiniteVector3(origin)
		or not isFiniteVector3(destination)
		or not isFiniteVector3(boxSize)
		or boxSize.X <= 0
		or boxSize.Y <= 0
		or boxSize.Z <= 0
	then
		return nil
	end
	local start = boxCFrame:PointToObjectSpace(origin)
	local delta = boxCFrame:PointToObjectSpace(destination) - start
	local half = boxSize * 0.5
	local enter, exit = clipSlab(start.X, delta.X, half.X, 0, 1)
	enter, exit = clipSlab(start.Y, delta.Y, half.Y, enter, exit)
	enter, exit = clipSlab(start.Z, delta.Z, half.Z, enter, exit)
	return if enter <= exit then enter else nil
end

-- Where a reach of `reach` studs along `forward` enters the target box, provided the line
-- ahead also meets the body box (so a player beside the margin, facing past, doesn't count).
function WorldItemPlacementRules.ResolveFacingEntry(
	origin: Vector3,
	forward: Vector3,
	reach: number,
	targetCFrame: CFrame,
	targetSize: Vector3,
	bodyCFrame: CFrame,
	bodySize: Vector3
): Vector3?
	if not isFiniteNumber(reach) or reach <= 0 or not isFiniteVector3(forward) then
		return nil
	end
	local destination = origin + forward * reach
	local entry = WorldItemPlacementRules.ResolveSegmentEntry(origin, destination, targetCFrame, targetSize)
	local ahead = origin + forward * (reach + targetSize.Magnitude)
	if entry == nil or WorldItemPlacementRules.ResolveSegmentEntry(origin, ahead, bodyCFrame, bodySize) == nil then
		return nil
	end
	return origin + (destination - origin) * entry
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

-- A carry whose path from its last clear pose is blocked (a neighbouring piece, a bump)
-- would otherwise freeze there and drop back on release. The requested pose, or one lifted
-- at most maximumLift, is still legal when it is free and the carrier's body has a clear
-- swept path to it, so the item follows the carrier instead.
function WorldItemPlacementRules.ResolveCarrierPath(
	anchor: Vector3,
	destination: Vector3,
	maximumLift: number,
	searchStep: number,
	occupied: (Vector3) -> boolean,
	sweep: (Vector3, Vector3) -> number?
): Vector3?
	if
		not isFiniteVector3(anchor)
		or not isFiniteVector3(destination)
		or not isFiniteNumber(maximumLift)
		or maximumLift < 0
		or not isFiniteNumber(searchStep)
		or searchStep <= 0
	then
		return nil
	end
	for index = 0, math.floor(maximumLift / searchStep) do
		local candidate = destination + Vector3.new(0, index * searchStep, 0)
		local path = candidate - anchor
		-- The single sweep is cheaper than the overlap and footprint checks, so it goes first.
		if (path.Magnitude <= NORMAL_EPSILON or sweep(anchor, path) == nil) and not occupied(candidate) then
			return candidate
		end
	end
	return nil
end

return table.freeze(WorldItemPlacementRules)
