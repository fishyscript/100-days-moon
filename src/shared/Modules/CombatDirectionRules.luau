--!strict

local CombatDirectionRules = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function CombatDirectionRules.ResolveAngleRadians(
	cameraCFrame: CFrame,
	sourcePosition: Vector3,
	minimumDistanceStuds: number
): number?
	if
		typeof(cameraCFrame) ~= "CFrame"
		or typeof(sourcePosition) ~= "Vector3"
		or not isFiniteNumber(sourcePosition.X)
		or not isFiniteNumber(sourcePosition.Y)
		or not isFiniteNumber(sourcePosition.Z)
		or not isFiniteNumber(minimumDistanceStuds)
		or minimumDistanceStuds < 0
	then
		return nil
	end

	local horizontalOffset =
		Vector3.new(sourcePosition.X - cameraCFrame.Position.X, 0, sourcePosition.Z - cameraCFrame.Position.Z)
	if horizontalOffset.Magnitude <= minimumDistanceStuds then
		return nil
	end

	local horizontalLook = Vector3.new(cameraCFrame.LookVector.X, 0, cameraCFrame.LookVector.Z)
	local horizontalRight = Vector3.new(cameraCFrame.RightVector.X, 0, cameraCFrame.RightVector.Z)
	if horizontalLook.Magnitude <= 0 or horizontalRight.Magnitude <= 0 then
		return nil
	end

	local direction = horizontalOffset.Unit
	return math.atan2(direction:Dot(horizontalRight.Unit), direction:Dot(horizontalLook.Unit))
end

function CombatDirectionRules.ResolveScreenPosition(
	angleRadians: number,
	edgeXScale: number,
	edgeYScale: number
): UDim2?
	if
		not isFiniteNumber(angleRadians)
		or not isFiniteNumber(edgeXScale)
		or not isFiniteNumber(edgeYScale)
		or edgeXScale < 0
		or edgeYScale < 0
	then
		return nil
	end

	return UDim2.fromScale(0.5 + math.sin(angleRadians) * edgeXScale, 0.5 - math.cos(angleRadians) * edgeYScale)
end

return table.freeze(CombatDirectionRules)
