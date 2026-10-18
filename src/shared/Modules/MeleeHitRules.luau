--!strict

export type Rejection = "None" | "InvalidTarget" | "TooFar" | "OutsideCone"

export type SurfaceDiagnostic = {
	target: Model,
	claimHit: Instance?,
	pivotHit: Instance?,
	originInsideBox: boolean?,
	boxFallback: boolean?,
}

local Rules = {}

local function isFiniteVector(value: Vector3): boolean
	return value.X == value.X
		and value.Y == value.Y
		and value.Z == value.Z
		and math.abs(value.X) < math.huge
		and math.abs(value.Y) < math.huge
		and math.abs(value.Z) < math.huge
end

function Rules.GetGeometryRejection(
	rootPosition: Vector3,
	lookDirection: Vector3,
	surfacePosition: Vector3,
	reach: number,
	coneDegrees: number
): Rejection
	if not isFiniteVector(rootPosition) or not isFiniteVector(lookDirection) or not isFiniteVector(surfacePosition) then
		return "InvalidTarget"
	end
	local offset = surfacePosition - rootPosition
	if offset.Magnitude > reach then
		return "TooFar"
	end
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	local horizontalLook = Vector3.new(lookDirection.X, 0, lookDirection.Z)
	if horizontalOffset.Magnitude > 0 and horizontalLook.Magnitude > 0 then
		if horizontalLook.Unit:Dot(horizontalOffset.Unit) < math.cos(math.rad(coneDegrees / 2)) then
			return "OutsideCone"
		end
	end
	return "None"
end

local function getTargetBox(target: Model, origin: Vector3, padding: number): (CFrame, Vector3, boolean)
	local boxCFrame, boxSize = target:GetBoundingBox()
	local halfSize = boxSize / 2
	local localOrigin = boxCFrame:PointToObjectSpace(origin)
	local inside = math.abs(localOrigin.X) <= halfSize.X + padding
		and math.abs(localOrigin.Y) <= halfSize.Y + padding
		and math.abs(localOrigin.Z) <= halfSize.Z + padding
	return boxCFrame, halfSize, inside
end

local function isPointInsideBox(boxCFrame: CFrame, halfSize: Vector3, point: Vector3): boolean
	local localPoint = boxCFrame:PointToObjectSpace(point)
	return math.abs(localPoint.X) <= halfSize.X
		and math.abs(localPoint.Y) <= halfSize.Y
		and math.abs(localPoint.Z) <= halfSize.Z
end

local function nearestBoxSurface(boxCFrame: CFrame, halfSize: Vector3, rootPosition: Vector3): Vector3
	local root = boxCFrame:PointToObjectSpace(rootPosition)
	local x = math.clamp(root.X, -halfSize.X, halfSize.X)
	local y = math.clamp(root.Y, -halfSize.Y, halfSize.Y)
	local z = math.clamp(root.Z, -halfSize.Z, halfSize.Z)
	if math.abs(root.X) < halfSize.X and math.abs(root.Y) < halfSize.Y and math.abs(root.Z) < halfSize.Z then
		-- Clamping an interior root leaves it inside the volume; project to its nearest face.
		local dx = halfSize.X - math.abs(root.X)
		local dy = halfSize.Y - math.abs(root.Y)
		local dz = halfSize.Z - math.abs(root.Z)
		if dx <= dy and dx <= dz then
			x = if root.X < 0 then -halfSize.X else halfSize.X
		elseif dy <= dz then
			y = if root.Y < 0 then -halfSize.Y else halfSize.Y
		else
			z = if root.Z < 0 then -halfSize.Z else halfSize.Z
		end
	end
	return boxCFrame:PointToWorldSpace(Vector3.new(x, y, z))
end

function Rules.ResolveTargetSurface(
	world: WorldRoot,
	target: Model,
	rootPosition: Vector3,
	origin: Vector3,
	claimedPosition: Vector3,
	reach: number,
	padding: number,
	params: RaycastParams,
	boxPadding: number?,
	diagnostic: SurfaceDiagnostic?
): Vector3?
	if not isFiniteVector(claimedPosition) then
		return nil
	end
	local direction = claimedPosition - origin
	if direction.Magnitude <= 0 then
		if diagnostic then
			local _, _, inside = getTargetBox(target, origin, boxPadding or 0)
			diagnostic.originInsideBox = inside
			diagnostic.boxFallback = false
		end
		return nil
	end
	local maximumRayDistance = reach + padding + (origin - rootPosition).Magnitude
	local result =
		world:Raycast(origin, direction.Unit * math.min(direction.Magnitude + padding, maximumRayDistance), params)
	local claimResult = result
	if diagnostic then
		diagnostic.claimHit = if result then result.Instance else nil
	end
	if result == nil or not result.Instance:IsDescendantOf(target) then
		local centerDirection = target:GetPivot().Position - origin
		if centerDirection.Magnitude <= 0 then
			if diagnostic then
				local _, _, inside = getTargetBox(target, origin, boxPadding or 0)
				diagnostic.originInsideBox = inside
				diagnostic.boxFallback = false
			end
			return nil
		end
		result = world:Raycast(
			origin,
			centerDirection.Unit * math.min(centerDirection.Magnitude + padding, maximumRayDistance),
			params
		)
		if diagnostic then
			diagnostic.pivotHit = if result then result.Instance else nil
		end
		if result == nil or not result.Instance:IsDescendantOf(target) then
			-- Check bounds only after both capped rays fail; a head inside query geometry can miss both exits.
			local boxCFrame, halfSize, inside = getTargetBox(target, origin, boxPadding or 0)
			if diagnostic then
				diagnostic.originInsideBox = inside
				diagnostic.boxFallback = false
			end
			if not inside then
				return nil
			end
			-- A non-target hit inside the target's box means a wall or prop cuts through the
			-- enemy's volume, so the miss may be an obstruction rather than an overlap.
			for _, blocker in { claimResult, result } do
				if
					blocker ~= nil
					and not blocker.Instance:IsDescendantOf(target)
					and isPointInsideBox(boxCFrame, halfSize, blocker.Position)
				then
					return nil
				end
			end
			-- Padding admits containment only; callers still check reach/cone on the unpadded surface.
			local surface = nearestBoxSurface(boxCFrame, halfSize, rootPosition)
			local toSurface = surface - origin
			if toSurface.Magnitude > 0 then
				local segment = world:Raycast(origin, toSurface, params)
				if segment ~= nil and not segment.Instance:IsDescendantOf(target) then
					return nil
				end
			end
			if diagnostic then
				diagnostic.boxFallback = true
			end
			return surface
		end
	end
	return result.Position
end

return table.freeze(Rules)
