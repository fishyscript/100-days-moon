--!strict

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

export type FormationLike = {
	archetype: string,
	x: number,
	z: number,
	yawRadians: number,
	radius: number,
	length: number,
	width: number,
	profileParameters: { [string]: number },
}

export type LocalInfluenceShape = {
	kind: "Circle" | "Box",
	radius: number,
	halfSize: Vector2?,
}

type OrientedBox = {
	center: Vector2,
	axisX: Vector2,
	axisZ: Vector2,
	halfSize: Vector2,
}

type HostShape = {
	kind: "Circle" | "Box",
	center: Vector2,
	radius: number,
	box: OrientedBox?,
}

local FormationGeometry = {}

local DECOR = GameConfig.MAP_GENERATION.DECOR
local FORMATIONS = GameConfig.MAP_GENERATION.FORMATIONS
local TERRAIN = GameConfig.MAP_GENERATION.TERRAIN
local EPSILON = 1e-6
local POSITION_TOLERANCE_STUDS = GameConfig.MAP_GENERATION.ASSETS.POSITION_TOLERANCE_STUDS

local function hasWord(value: string, word: string): boolean
	return string.find(string.lower(value), string.lower(word), 1, true) ~= nil
end

local function profileNumber(formation: FormationLike, key: string, fallback: number): number
	local value = formation.profileParameters[key]
	return if type(value) == "number" then value else fallback
end

local function makeBox(center: Vector2, yawRadians: number, halfSize: Vector2): OrientedBox
	local cosine = math.cos(yawRadians)
	local sine = math.sin(yawRadians)
	return {
		center = center,
		axisX = Vector2.new(cosine, sine),
		axisZ = Vector2.new(-sine, cosine),
		halfSize = halfSize,
	}
end

local function pointToBoxDistance(point: Vector2, box: OrientedBox): number
	local delta = point - box.center
	local localX = delta:Dot(box.axisX)
	local localZ = delta:Dot(box.axisZ)
	local outsideX = math.max(math.abs(localX) - box.halfSize.X, 0)
	local outsideZ = math.max(math.abs(localZ) - box.halfSize.Y, 0)
	return Vector2.new(outsideX, outsideZ).Magnitude
end

local function projectionRadius(box: OrientedBox, axis: Vector2): number
	return box.halfSize.X * math.abs(box.axisX:Dot(axis)) + box.halfSize.Y * math.abs(box.axisZ:Dot(axis))
end

local function boxesOverlap(first: OrientedBox, second: OrientedBox): boolean
	local delta = second.center - first.center
	for _, axis in { first.axisX, first.axisZ, second.axisX, second.axisZ } do
		if math.abs(delta:Dot(axis)) > projectionRadius(first, axis) + projectionRadius(second, axis) + EPSILON then
			return false
		end
	end
	return true
end

local function getBoxCorners(box: OrientedBox): { Vector2 }
	local x = box.axisX * box.halfSize.X
	local z = box.axisZ * box.halfSize.Y
	return {
		box.center + x + z,
		box.center + x - z,
		box.center - x + z,
		box.center - x - z,
	}
end

local function boxToBoxDistance(first: OrientedBox, second: OrientedBox): number
	if boxesOverlap(first, second) then
		return 0
	end
	local minimumDistance = math.huge
	for _, corner in getBoxCorners(first) do
		minimumDistance = math.min(minimumDistance, pointToBoxDistance(corner, second))
	end
	for _, corner in getBoxCorners(second) do
		minimumDistance = math.min(minimumDistance, pointToBoxDistance(corner, first))
	end
	return minimumDistance
end

local function getHostShape(formation: FormationLike): HostShape
	local center = Vector2.new(formation.x, formation.z)
	local halfLength = if formation.length > 0
		then math.max(formation.length * 0.5, 1)
		else math.max(formation.radius, 1)
	local halfWidth = if formation.width > 0 then math.max(formation.width * 0.5, 1) else math.max(formation.radius, 1)
	local radialRadius = math.max(formation.radius, halfLength, halfWidth, 1)
	local archetype = formation.archetype
	if
		hasWord(archetype, "crater")
		or hasWord(archetype, "impact")
		or hasWord(archetype, "anomaly")
		or hasWord(archetype, "meteor")
	then
		local rimBlendRatio =
			math.abs(profileNumber(formation, "rimBlendRatio", TERRAIN.DEFAULT_FORMATION_RIM_BLEND_RATIO))
		return {
			kind = "Circle",
			center = center,
			radius = radialRadius * (1 + rimBlendRatio),
			box = nil,
		}
	elseif hasWord(archetype, "rille") or hasWord(archetype, "trench") or hasWord(archetype, "fracture") then
		local box = makeBox(
			center,
			formation.yawRadians,
			Vector2.new(halfLength, halfWidth * TERRAIN.FRACTURE_INFLUENCE_WIDTH_RATIO)
		)
		return {
			kind = "Box",
			center = center,
			radius = box.halfSize.Magnitude,
			box = box,
		}
	elseif
		hasWord(archetype, "ridge")
		or hasWord(archetype, "escarpment")
		or hasWord(archetype, "highland")
		or hasWord(archetype, "ejecta")
	then
		local box = makeBox(center, formation.yawRadians, Vector2.new(halfLength, halfWidth))
		return {
			kind = "Box",
			center = center,
			radius = box.halfSize.Magnitude,
			box = box,
		}
	end
	return {
		kind = "Circle",
		center = center,
		radius = radialRadius,
		box = nil,
	}
end

function FormationGeometry.GetHostBroadPhaseRadius(formation: FormationLike): number
	return getHostShape(formation).radius
end

function FormationGeometry.GetLocalInfluenceShape(formation: FormationLike): LocalInfluenceShape
	local shape = getHostShape(formation)
	return table.freeze({
		kind = shape.kind,
		radius = shape.radius,
		halfSize = if shape.box == nil then nil else shape.box.halfSize,
	})
end

function FormationGeometry.IsPointWithinDecorAnchorDomain(formation: FormationLike, point: Vector2): boolean
	local shape = getHostShape(formation)
	local delta = point - shape.center
	if shape.kind == "Circle" then
		local maximumRadius = math.max(
			shape.radius * DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO,
			formation.radius * FORMATIONS.RESOURCE_SOCKET_GEOMETRY.RADIAL_OUTER_EJECTA_RATIO
		)
		return delta.Magnitude <= maximumRadius + POSITION_TOLERANCE_STUDS
	end

	local box = shape.box :: OrientedBox
	local localX = delta:Dot(box.axisX)
	local localZ = delta:Dot(box.axisZ)
	local fallbackHalfSize = box.halfSize * DECOR.PLACEMENT.FORMATION_LOCAL_FALLBACK_INSET_RATIO
	if
		math.abs(localX) <= fallbackHalfSize.X + POSITION_TOLERANCE_STUDS
		and math.abs(localZ) <= fallbackHalfSize.Y + POSITION_TOLERANCE_STUDS
	then
		return true
	end

	local definition = FORMATIONS.ARCHETYPES[formation.archetype]
	local hasEdgeSocket = false
	if type(definition) == "table" then
		for _, socketClass in definition.socketClasses do
			if socketClass == "Base" or socketClass == "UpperLip" or socketClass == "RockfallField" then
				hasEdgeSocket = true
				break
			end
		end
	end
	if not hasEdgeSocket then
		return false
	end

	-- These three authored socket classes intentionally straddle the visible
	-- terrain edge. Keep their narrow side band separate from the fallback box
	-- so a remote corner cannot masquerade as a formation-local anchor.
	local socketHalfLength = math.max(formation.length * 0.5, 10)
	local socketHalfWidth = math.max(formation.width * 0.5, 8)
	local socketGeometry = FORMATIONS.RESOURCE_SOCKET_GEOMETRY
	return math.abs(localX) <= socketHalfLength * socketGeometry.LINEAR_MAXIMUM_ALONG_RATIO + POSITION_TOLERANCE_STUDS
		and math.abs(localZ)
			<= socketHalfWidth * socketGeometry.LINEAR_EDGE_MAXIMUM_ACROSS_RATIO + POSITION_TOLERANCE_STUDS
end

function FormationGeometry.DoInfluenceShapesOverlap(first: FormationLike, second: FormationLike): boolean
	local firstShape = getHostShape(first)
	local secondShape = getHostShape(second)
	if firstShape.kind == "Circle" and secondShape.kind == "Circle" then
		return (firstShape.center - secondShape.center).Magnitude <= firstShape.radius + secondShape.radius + EPSILON
	elseif firstShape.kind == "Box" and secondShape.kind == "Box" then
		return boxesOverlap(firstShape.box :: OrientedBox, secondShape.box :: OrientedBox)
	elseif firstShape.kind == "Circle" then
		return pointToBoxDistance(firstShape.center, secondShape.box :: OrientedBox) <= firstShape.radius + EPSILON
	end
	return pointToBoxDistance(secondShape.center, firstShape.box :: OrientedBox) <= secondShape.radius + EPSILON
end

function FormationGeometry.GetFarthestInfluenceDistance(
	formation: FormationLike,
	point: Vector2,
	insetRatio: number
): number
	local shape = getHostShape(formation)
	if shape.kind == "Circle" then
		return (point - shape.center).Magnitude + shape.radius * insetRatio
	end
	local box = shape.box :: OrientedBox
	local delta = point - box.center
	local localX = math.abs(delta:Dot(box.axisX)) + box.halfSize.X * insetRatio
	local localZ = math.abs(delta:Dot(box.axisZ)) + box.halfSize.Y * insetRatio
	return Vector2.new(localX, localZ).Magnitude
end

function FormationGeometry.GetPOIHostGap(
	formation: FormationLike,
	poiCenter: Vector2,
	poiFootprintSize: Vector2,
	poiYawRadians: number
): number
	local hostShape = getHostShape(formation)
	local poiBox = makeBox(poiCenter, poiYawRadians, poiFootprintSize * 0.5)
	if hostShape.kind == "Circle" then
		return math.max(pointToBoxDistance(hostShape.center, poiBox) - hostShape.radius, 0)
	end
	return boxToBoxDistance(hostShape.box :: OrientedBox, poiBox)
end

return table.freeze(FormationGeometry)
