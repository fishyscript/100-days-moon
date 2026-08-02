--!strict

local GeneratorLink = {}

function GeneratorLink.Calculate(
	playerPosition: Vector3,
	generatorPosition: Vector3,
	explorationCenter: Vector3,
	explorationRadius: number,
	signalAtBoundary: number,
	zeroRadiusMultiplier: number
): (number, number)
	local generatorDistance = (playerPosition - generatorPosition).Magnitude
	local boundaryOffset = playerPosition - explorationCenter
	local boundaryDistance = Vector3.new(boundaryOffset.X, 0, boundaryOffset.Z).Magnitude
	local normalizedDistance = boundaryDistance / explorationRadius

	local signalRatio: number
	if normalizedDistance <= 1 then
		signalRatio = 1 - (1 - signalAtBoundary) * normalizedDistance
	elseif normalizedDistance < zeroRadiusMultiplier then
		local overrun = (normalizedDistance - 1) / (zeroRadiusMultiplier - 1)
		signalRatio = signalAtBoundary * (1 - overrun) ^ 2
	else
		signalRatio = 0
	end

	return math.clamp(signalRatio, 0, 1), generatorDistance
end

return table.freeze(GeneratorLink)
