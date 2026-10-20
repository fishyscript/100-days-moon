--!strict

local FabricatorMenuCamera = {}

function FabricatorMenuCamera.GetDirection(look: Vector3, elevationDegrees: number, yawDegrees: number): Vector3
	local length = math.sqrt(look.X * look.X + look.Z * look.Z)
	local x = if length > 0 then look.X / length else 0
	local z = if length > 0 then look.Z / length else -1
	local yaw = math.rad(yawDegrees)
	local elevation = math.rad(elevationDegrees)
	return Vector3.new(
		(x * math.cos(yaw) + z * math.sin(yaw)) * math.cos(elevation),
		math.sin(elevation),
		(z * math.cos(yaw) - x * math.sin(yaw)) * math.cos(elevation)
	)
end

-- FabricatorMarker is a camera pose that looks at the machine, so the
-- direction from the item back toward the camera is its reversed LookVector.
function FabricatorMenuCamera.GetMarkerDirection(
	markerLook: Vector3,
	elevationDegrees: number,
	yawDegrees: number
): Vector3
	return FabricatorMenuCamera.GetDirection(markerLook * -1, elevationDegrees, yawDegrees)
end

-- Size is a world-axis box centered on the look-at target. Test all eight
-- corners, including their depth, instead of approximating with a sphere.
-- The look-at target stays at screen center; an asymmetric region uses its
-- nearer edge. Framing runs only on selection/output/viewport changes.
function FabricatorMenuCamera.GetFitDistance(
	size: Vector3,
	direction: Vector3,
	fieldOfView: number,
	viewport: Vector2,
	previewMin: Vector2,
	previewMax: Vector2,
	minimum: number,
	maximum: number
): number
	assert(fieldOfView > 0 and fieldOfView < 180, "Invalid fabricator FOV")
	assert(minimum >= 0 and maximum >= minimum, "Invalid fabricator distance bounds")
	assert(
		previewMin.X >= 0
			and previewMin.Y >= 0
			and previewMax.X <= 1
			and previewMax.Y <= 1
			and previewMin.X < 0.5
			and previewMin.Y < 0.5
			and previewMax.X > 0.5
			and previewMax.Y > 0.5,
		"Fabricator preview region must contain screen center"
	)
	local back = direction.Unit
	local right = Vector3.new(back.Z, 0, -back.X).Unit
	local up = back:Cross(right)
	local aspect = if viewport.X > 0 and viewport.Y > 0 then viewport.X / viewport.Y else 1
	local tangent = math.tan(math.rad(fieldOfView) * 0.5)
	local left = (1 - 2 * previewMin.X) * tangent * aspect
	local rightLimit = (2 * previewMax.X - 1) * tangent * aspect
	local top = (1 - 2 * previewMin.Y) * tangent
	local bottom = (2 * previewMax.Y - 1) * tangent
	local distance = minimum
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local corner = Vector3.new(size.X * x, size.Y * y, size.Z * z) * 0.5
				local horizontal = corner:Dot(right)
				local vertical = corner:Dot(up)
				local depth = corner:Dot(back)
				distance = math.max(
					distance,
					depth + math.abs(horizontal) / (if horizontal < 0 then left else rightLimit),
					depth + math.abs(vertical) / (if vertical < 0 then bottom else top)
				)
			end
		end
	end
	return math.clamp(distance, minimum, maximum)
end

return FabricatorMenuCamera
