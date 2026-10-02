--!strict

export type ProjectionBounds = {
	left: number,
	right: number,
	top: number,
	bottom: number,
}

local CameraFit = {}

function CameraFit.ShouldApplyGuiInsets(aspect: number, isTouch: boolean, portraitAspectRatio: number): boolean
	return isTouch and aspect >= portraitAspectRatio
end

function CameraFit.GetSafeProjectionBounds(
	verticalTangent: number,
	leftRaySlope: number,
	rightRaySlope: number,
	topRaySlope: number,
	bottomRaySlope: number
): ProjectionBounds
	return {
		left = math.abs(leftRaySlope) / verticalTangent,
		right = math.abs(rightRaySlope) / verticalTangent,
		top = math.abs(topRaySlope) / verticalTangent,
		bottom = math.abs(bottomRaySlope) / verticalTangent,
	}
end

function CameraFit.IncludeProjectedPoint(
	tangent: number,
	horizontalSlope: number,
	verticalSlope: number,
	bounds: ProjectionBounds,
	padding: number
): number
	local horizontalExtent = if horizontalSlope < 0 then bounds.left else bounds.right
	local verticalExtent = if verticalSlope < 0 then bounds.bottom else bounds.top
	return math.max(
		tangent,
		math.abs(horizontalSlope) / horizontalExtent * padding,
		math.abs(verticalSlope) / verticalExtent * padding
	)
end

return table.freeze(CameraFit)
