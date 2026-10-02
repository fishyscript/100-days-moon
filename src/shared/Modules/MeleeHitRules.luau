--!strict

export type Rejection = "None" | "InvalidTarget" | "TooFar" | "OutsideCone"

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

function Rules.ResolveTargetSurface(
	world: WorldRoot,
	target: Model,
	rootPosition: Vector3,
	origin: Vector3,
	claimedPosition: Vector3,
	reach: number,
	padding: number,
	params: RaycastParams
): Vector3?
	if not isFiniteVector(claimedPosition) then
		return nil
	end
	local direction = claimedPosition - origin
	if direction.Magnitude <= 0 then
		return nil
	end
	local maximumRayDistance = reach + padding + (origin - rootPosition).Magnitude
	local result =
		world:Raycast(origin, direction.Unit * math.min(direction.Magnitude + padding, maximumRayDistance), params)
	if result == nil or not result.Instance:IsDescendantOf(target) then
		local centerDirection = target:GetPivot().Position - origin
		if centerDirection.Magnitude <= 0 then
			return nil
		end
		result = world:Raycast(
			origin,
			centerDirection.Unit * math.min(centerDirection.Magnitude + padding, maximumRayDistance),
			params
		)
		if result == nil or not result.Instance:IsDescendantOf(target) then
			return nil
		end
	end
	return result.Position
end

return table.freeze(Rules)
