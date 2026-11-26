--!strict

-- Pure rules for StarterOreSystem (spec starter-bracelet-and-replay, A2).
local StarterOreRules = {}

-- The required materials with no live node in `liveMaterials`, in the order given.
function StarterOreRules.GetMissingMaterials(required: { string }, liveMaterials: { string }): { string }
	local present: { [string]: boolean } = {}
	for _, material in liveMaterials do
		present[material] = true
	end
	local missing: { string } = {}
	for _, material in required do
		if not present[material] then
			table.insert(missing, material)
		end
	end
	return missing
end

-- Candidate ground points (Y ignored) on `ringCount` rings from `minRadius` to `maxRadius`
-- around `center`, inner ring first, `steps` per ring, each ring turned by half a step so
-- the rings don't line up. Empty for bad input.
function StarterOreRules.GetCandidatePositions(
	center: Vector3,
	minRadius: number,
	maxRadius: number,
	ringCount: number,
	steps: number,
	startAngle: number
): { Vector3 }
	local candidates: { Vector3 } = {}
	local function finite(value: number): boolean
		return value == value and value ~= math.huge and value ~= -math.huge
	end
	if
		not finite(center.X)
		or not finite(center.Z)
		or not finite(minRadius)
		or not finite(maxRadius)
		or not finite(startAngle)
		or minRadius < 0
		or maxRadius < minRadius
		or ringCount < 1
		or steps < 1
	then
		return candidates
	end
	local rings = math.floor(ringCount)
	local perRing = math.floor(steps)
	for ring = 0, rings - 1 do
		local radius = if rings == 1 then minRadius else minRadius + (maxRadius - minRadius) * ring / (rings - 1)
		local offset = if ring % 2 == 1 then math.pi / perRing else 0
		for step = 0, perRing - 1 do
			local angle = startAngle + offset + 2 * math.pi * step / perRing
			table.insert(
				candidates,
				Vector3.new(center.X + math.cos(angle) * radius, 0, center.Z + math.sin(angle) * radius)
			)
		end
	end
	return candidates
end

-- Whether a ground point (Y ignored) is outside every keep-out circle. A manifest deposit's
-- keep-out stops a transient node from blocking that deposit's re-placement (OreSpawner).
function StarterOreRules.IsClearOfKeepouts(
	position: Vector3,
	keepouts: { { position: Vector3, radius: number } }
): boolean
	for _, keepout in keepouts do
		local dx, dz = position.X - keepout.position.X, position.Z - keepout.position.Z
		if dx * dx + dz * dz < keepout.radius * keepout.radius then
			return false
		end
	end
	return true
end

return table.freeze(StarterOreRules)
