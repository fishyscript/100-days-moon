--!strict

local ShieldCollapseRules = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function ShieldCollapseRules.ShouldPlay(previous: unknown, current: unknown, startupRestored: unknown): boolean
	return previous == true and current == false and startupRestored == true
end

function ShieldCollapseRules.ResolveScale(
	radius: unknown,
	referenceRadius: unknown,
	minScale: unknown,
	maxScale: unknown
): number?
	if
		type(radius) ~= "number"
		or not isFinite(radius)
		or radius <= 0
		or type(referenceRadius) ~= "number"
		or not isFinite(referenceRadius)
		or referenceRadius <= 0
		or type(minScale) ~= "number"
		or not isFinite(minScale)
		or minScale <= 0
		or type(maxScale) ~= "number"
		or not isFinite(maxScale)
		or maxScale < minScale
	then
		return nil
	end
	return math.clamp(radius / referenceRadius, minScale, maxScale)
end

function ShieldCollapseRules.ResolveOutward(
	corePosition: Vector3,
	pivotPosition: Vector3,
	pivotLookVector: Vector3,
	minOffset: number
): Vector3
	local offset = Vector3.new(corePosition.X - pivotPosition.X, 0, corePosition.Z - pivotPosition.Z)
	local magnitude = offset.Magnitude
	if isFinite(magnitude) and magnitude > 0 and magnitude >= minOffset then
		return offset / magnitude
	end
	local front = Vector3.new(pivotLookVector.X, 0, pivotLookVector.Z)
	local frontMagnitude = front.Magnitude
	return if isFinite(frontMagnitude) and frontMagnitude > 0 then front / frontMagnitude else Vector3.xAxis
end

return table.freeze(ShieldCollapseRules)
