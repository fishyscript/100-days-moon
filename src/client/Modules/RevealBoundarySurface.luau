--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local RevealBoundaryRules = require(ReplicatedStorage.Shared.Modules.RevealBoundaryRules)

export type Pool = {
	parts: { Part },
	positions: { [number]: Vector3 },
	valid: { [number]: boolean },
	count: number,
}

local RevealBoundarySurface = {}
local PRESENTATION = GameConfig.MAP_REVEAL.PRESENTATION
local TERRAIN = GameConfig.MAP_GENERATION.TERRAIN
local NORMAL_EPSILON = 1e-4

-- Terrain or the flat ground plates (GroundQuery), re-synced before each ray.
local raycastParams = GroundQuery.GroundRaycastParams()
raycastParams.IgnoreWater = true

local rayOriginY = TERRAIN.TOP_Y + PRESENTATION.SURFACE_RAY_PADDING_STUDS
local rayDepth = TERRAIN.TOP_Y - TERRAIN.BOTTOM_Y + PRESENTATION.SURFACE_RAY_PADDING_STUDS * 2
local rayDirection = -Vector3.yAxis * rayDepth

function RevealBoundarySurface.HasTerrainAbove(position: Vector3): boolean
	return Workspace:Raycast(position, -rayDirection, GroundQuery.SyncGroundRaycastParams(raycastParams)) ~= nil
end

local function sampleTerrain(x: number, z: number): (Vector3?, Vector3?)
	local result = Workspace:Raycast(
		Vector3.new(x, rayOriginY, z),
		rayDirection,
		GroundQuery.SyncGroundRaycastParams(raycastParams)
	)
	if result == nil then
		return nil, nil
	end
	return result.Position + result.Normal * PRESENTATION.SURFACE_LIFT_STUDS, result.Normal
end

local function hideSegment(pool: Pool, index: number)
	pool.valid[index] = false
	pool.positions[index] = nil
	pool.parts[index].Transparency = 1
end

function RevealBoundarySurface.Create(
	parent: Instance,
	count: number,
	color: Color3,
	width: number,
	height: number
): Pool
	local parts: { Part } = table.create(count)
	local positions: { [number]: Vector3 } = {}
	local valid: { [number]: boolean } = {}
	for index = 1, count do
		local part = Instance.new("Part")
		part.Name = `SurfaceEdge{index}`
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Size = Vector3.new(width, height, PRESENTATION.SEGMENT_OVERLAP_STUDS)
		part.Transparency = 1
		part.Parent = parent
		parts[index] = part
		valid[index] = false
	end
	return {
		parts = parts,
		positions = positions,
		valid = valid,
		count = count,
	}
end

function RevealBoundarySurface.Hide(pool: Pool)
	for index, part in pool.parts do
		pool.valid[index] = false
		part.Transparency = 1
	end
	table.clear(pool.positions)
end

function RevealBoundarySurface.Sample(
	pool: Pool,
	center: Vector3,
	radius: number,
	angle: number,
	spacing: number
): number
	local startAngle, step = RevealBoundaryRules.GetArc(radius, angle, pool.count, spacing)
	if step <= 0 then
		RevealBoundarySurface.Hide(pool)
		return 0
	end

	local previousPosition, previousNormal =
		sampleTerrain(center.X + math.cos(startAngle) * radius, center.Z + math.sin(startAngle) * radius)
	local validCount = 0
	for index = 1, pool.count do
		local endpointAngle = startAngle + index * step
		local position, normal =
			sampleTerrain(center.X + math.cos(endpointAngle) * radius, center.Z + math.sin(endpointAngle) * radius)
		local part = pool.parts[index]
		if previousPosition ~= nil and previousNormal ~= nil and position ~= nil and normal ~= nil then
			local span = position - previousPosition
			local length = span.Magnitude
			if length > 0 and length <= spacing * PRESENTATION.MAX_SEGMENT_LENGTH_RATIO then
				local tangent = span / length
				local averageNormal = previousNormal + normal
				local projectedUp = averageNormal - tangent * averageNormal:Dot(tangent)
				if projectedUp.Magnitude <= NORMAL_EPSILON then
					projectedUp = Vector3.yAxis - tangent * tangent.Y
				end
				if projectedUp.Magnitude > NORMAL_EPSILON then
					local middle = (previousPosition + position) * 0.5
					part.CFrame = CFrame.lookAt(middle, middle + tangent, projectedUp.Unit)
					part.Size = Vector3.new(part.Size.X, part.Size.Y, length + PRESENTATION.SEGMENT_OVERLAP_STUDS)
					pool.positions[index] = middle
					pool.valid[index] = true
					validCount += 1
				else
					hideSegment(pool, index)
				end
			else
				hideSegment(pool, index)
			end
		else
			hideSegment(pool, index)
		end
		previousPosition = position
		previousNormal = normal
	end
	return validCount
end

function RevealBoundarySurface.Render(pool: Pool, transparency: number, width: number, fadeEnds: boolean)
	for index, part in pool.parts do
		if pool.valid[index] then
			local visibleFraction = 1
			if fadeEnds then
				local edgeFraction = math.min(index - 0.5, pool.count - index + 0.5) / pool.count
				visibleFraction = math.clamp(edgeFraction / PRESENTATION.ARC_FADE_FRACTION, 0, 1)
			end
			part.Transparency = 1 - (1 - transparency) * visibleFraction
			part.Size = Vector3.new(width, part.Size.Y, part.Size.Z)
		else
			part.Transparency = 1
		end
	end
end

return table.freeze(RevealBoundarySurface)
