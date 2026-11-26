--!strict

-- Pure layout rules for the flat part ground (docs/specs/flat-ground.md): the plate grid,
-- aligned to the fog-of-war chunk grid (FogOfWarRules: 64-stud chunks with the generator on a
-- chunk corner), rectangle subtraction for openings, the fill around an opening, the edge ring,
-- the ring's surface height and the cave shells that replace the carved Terrain chambers.
-- Plain numbers only, so the offline rules harness can run it. FlatGroundWriter turns the
-- results into parts.
--
-- Yaw follows CFrame.Angles(0, yaw, 0): local +X is world (cos yaw, -sin yaw) on X/Z and the
-- LookVector (local -Z) is world (-sin yaw, -cos yaw).

local FlatGroundRules = {}

local EPSILON = 1e-6

export type Rect = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type OrientedRect = {
	x: number,
	z: number,
	yaw: number,
	halfX: number,
	halfZ: number,
}

export type PlateCell = {
	ix: number,
	iz: number,
	rect: Rect,
}

export type RingSegment = {
	x: number,
	z: number,
	yaw: number,
	tangentStuds: number,
}

-- One part of a cave shell, in its own frame: CFrame.new(x, y, z) * Angles(0, yaw, 0) *
-- Angles(pitch, 0, 0), size (sizeX, sizeY, sizeZ).
export type ShellPart = {
	kind: string,
	x: number,
	y: number,
	z: number,
	yaw: number,
	pitch: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
}

export type ShellInput = {
	groundY: number,
	plateThickness: number,
	entranceX: number,
	entranceZ: number,
	-- Unit direction from the entrance into the chamber.
	directionX: number,
	directionZ: number,
	corridorWidth: number,
	room: OrientedRect,
	-- true: an open pit (the crimson chamber); false: roofed by the ground plates (drill chamber).
	roomOpen: boolean,
	floorY: number,
	rampSlopeDegrees: number,
	headroomStuds: number,
	wallThickness: number,
	floorThickness: number,
	rampThickness: number,
	capLength: number,
	sampleStep: number,
}

export type ShellLayout = {
	parts: { ShellPart },
	-- Areas open to the sky: no plate or fill tile may overlap these.
	openings: { OrientedRect },
	-- Plates are cut away here and refilled with tiles around the openings.
	openingBounds: Rect,
	-- The backstop is cut away here and refilled with tiles around the interiors.
	footprintBounds: Rect,
	-- The shell's hollow spaces (room, corridor, openings): no backstop tile may overlap these.
	interiors: { OrientedRect },
	rampLength: number,
	corridorYaw: number,
}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function FlatGroundRules.MakeRect(minX: number, maxX: number, minZ: number, maxZ: number): Rect
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

function FlatGroundRules.RectArea(rect: Rect): number
	return math.max(rect.maxX - rect.minX, 0) * math.max(rect.maxZ - rect.minZ, 0)
end

function FlatGroundRules.InflateRect(rect: Rect, studs: number): Rect
	return { minX = rect.minX - studs, maxX = rect.maxX + studs, minZ = rect.minZ - studs, maxZ = rect.maxZ + studs }
end

function FlatGroundRules.UnionRect(first: Rect?, second: Rect): Rect
	if first == nil then
		return table.clone(second)
	end
	return {
		minX = math.min(first.minX, second.minX),
		maxX = math.max(first.maxX, second.maxX),
		minZ = math.min(first.minZ, second.minZ),
		maxZ = math.max(first.maxZ, second.maxZ),
	}
end

function FlatGroundRules.RectsOverlap(first: Rect, second: Rect): boolean
	return first.minX < second.maxX - EPSILON
		and second.minX < first.maxX - EPSILON
		and first.minZ < second.maxZ - EPSILON
		and second.minZ < first.maxZ - EPSILON
end

-- Pieces of rect not covered by hole (0 to 4 rects, no overlaps between them).
function FlatGroundRules.SubtractRect(rect: Rect, hole: Rect): { Rect }
	if not FlatGroundRules.RectsOverlap(rect, hole) then
		return { rect }
	end
	local pieces: { Rect } = {}
	local innerMinX = math.max(rect.minX, hole.minX)
	local innerMaxX = math.min(rect.maxX, hole.maxX)
	if hole.minZ > rect.minZ + EPSILON then
		table.insert(pieces, { minX = rect.minX, maxX = rect.maxX, minZ = rect.minZ, maxZ = hole.minZ })
	end
	if hole.maxZ < rect.maxZ - EPSILON then
		table.insert(pieces, { minX = rect.minX, maxX = rect.maxX, minZ = hole.maxZ, maxZ = rect.maxZ })
	end
	local bandMinZ = math.max(rect.minZ, hole.minZ)
	local bandMaxZ = math.min(rect.maxZ, hole.maxZ)
	if innerMinX > rect.minX + EPSILON then
		table.insert(pieces, { minX = rect.minX, maxX = innerMinX, minZ = bandMinZ, maxZ = bandMaxZ })
	end
	if innerMaxX < rect.maxX - EPSILON then
		table.insert(pieces, { minX = innerMaxX, maxX = rect.maxX, minZ = bandMinZ, maxZ = bandMaxZ })
	end
	return pieces
end

function FlatGroundRules.SubtractAll(rects: { Rect }, holes: { Rect }): { Rect }
	local current = rects
	for _, hole in holes do
		local nextRects: { Rect } = {}
		for _, rect in current do
			for _, piece in FlatGroundRules.SubtractRect(rect, hole) do
				table.insert(nextRects, piece)
			end
		end
		current = nextRects
	end
	return current
end

-- Splits a rect into equal pieces no longer than maximumStuds on either axis (parts cap at 2048).
function FlatGroundRules.SplitToMaxSize(rect: Rect, maximumStuds: number): { Rect }
	local width = rect.maxX - rect.minX
	local depth = rect.maxZ - rect.minZ
	local countX = math.max(1, math.ceil(width / maximumStuds - EPSILON))
	local countZ = math.max(1, math.ceil(depth / maximumStuds - EPSILON))
	local pieces: { Rect } = {}
	for ix = 0, countX - 1 do
		for iz = 0, countZ - 1 do
			table.insert(pieces, {
				minX = rect.minX + width * ix / countX,
				maxX = rect.minX + width * (ix + 1) / countX,
				minZ = rect.minZ + depth * iz / countZ,
				maxZ = rect.minZ + depth * (iz + 1) / countZ,
			})
		end
	end
	return pieces
end

function FlatGroundRules.IsCovered(rects: { Rect }, x: number, z: number): boolean
	for _, rect in rects do
		if
			x >= rect.minX - EPSILON
			and x <= rect.maxX + EPSILON
			and z >= rect.minZ - EPSILON
			and z <= rect.maxZ + EPSILON
		then
			return true
		end
	end
	return false
end

-- The plate grid: square cells of plateStuds whose corners sit on center + k * plateStuds, so a
-- 64-stud fog-chunk line (center + k * 64) is always a plate edge or a plate's midline when
-- plateStuds is 128. Only cells reaching within coverRadius of the centre are kept.
function FlatGroundRules.BuildPlateGrid(
	centerX: number,
	centerZ: number,
	plateStuds: number,
	coverRadius: number
): { PlateCell }
	assert(isFinite(plateStuds) and plateStuds > 0, "plate size must be positive")
	assert(isFinite(coverRadius) and coverRadius > 0, "cover radius must be positive")
	local half = math.ceil(coverRadius / plateStuds)
	local cells: { PlateCell } = {}
	for iz = -half, half - 1 do
		for ix = -half, half - 1 do
			local minX = ix * plateStuds
			local minZ = iz * plateStuds
			local maxX = minX + plateStuds
			local maxZ = minZ + plateStuds
			-- Closest point of the cell to the centre (offsets from the centre).
			local nearestX = math.clamp(0, minX, maxX)
			local nearestZ = math.clamp(0, minZ, maxZ)
			if nearestX * nearestX + nearestZ * nearestZ <= coverRadius * coverRadius + EPSILON then
				table.insert(cells, {
					ix = ix,
					iz = iz,
					rect = {
						minX = centerX + minX,
						maxX = centerX + maxX,
						minZ = centerZ + minZ,
						maxZ = centerZ + maxZ,
					},
				})
			end
		end
	end
	return cells
end

-- A deterministic number in [0, 1) for a plate, from the world seed and the cell index.
function FlatGroundRules.HashUnit(seed: number, ix: number, iz: number): number
	local state = (math.floor(math.abs(seed)) % 2147483647) + 1
	state = (state * 31 + (ix + 4096)) % 2147483647
	state = (state * 131 + (iz + 4096)) % 2147483647
	for _ = 1, 3 do
		state = (state * 48271) % 2147483647
	end
	return state / 2147483647
end

-- The surface height at a distance from the centre: flat ground, the edge ring rising linearly
-- from innerRadius to outerRadius, nil beyond outerRadius (as the Terrain sampler returns).
function FlatGroundRules.SurfaceHeightAt(
	distance: number,
	groundY: number,
	innerRadius: number,
	outerRadius: number,
	ringHeight: number
): number?
	if distance ~= distance or distance > outerRadius + EPSILON then
		return nil
	end
	if distance <= innerRadius or ringHeight <= 0 or outerRadius <= innerRadius then
		return groundY
	end
	return groundY + ringHeight * math.clamp((distance - innerRadius) / (outerRadius - innerRadius), 0, 1)
end

-- Wedge segments around the ring: each faces the centre (its LookVector points inward), sits at
-- the ring's mid radius and is long enough along the tangent to close the outer arc.
function FlatGroundRules.BuildRingSegments(
	centerX: number,
	centerZ: number,
	innerRadius: number,
	outerRadius: number,
	segmentStuds: number
): { RingSegment }
	local count = math.max(8, math.ceil(2 * math.pi * innerRadius / segmentStuds))
	local midRadius = (innerRadius + outerRadius) * 0.5
	local tangentStuds = 2 * outerRadius * math.tan(math.pi / count) + 0.5
	local segments: { RingSegment } = table.create(count)
	for index = 0, count - 1 do
		local angle = 2 * math.pi * index / count
		local outwardX = math.cos(angle)
		local outwardZ = math.sin(angle)
		-- LookVector = inward = (-outwardX, -outwardZ) = (-sin yaw, -cos yaw).
		local yaw = math.atan2(outwardX, outwardZ)
		table.insert(segments, {
			x = centerX + outwardX * midRadius,
			z = centerZ + outwardZ * midRadius,
			yaw = yaw,
			tangentStuds = tangentStuds,
		})
	end
	return segments
end

local function toLocal(box: OrientedRect, x: number, z: number): (number, number)
	local dx = x - box.x
	local dz = z - box.z
	local cosine = math.cos(box.yaw)
	local sine = math.sin(box.yaw)
	return dx * cosine - dz * sine, dx * sine + dz * cosine
end

local function toWorld(box: OrientedRect, localX: number, localZ: number): (number, number)
	local cosine = math.cos(box.yaw)
	local sine = math.sin(box.yaw)
	return box.x + localX * cosine + localZ * sine, box.z - localX * sine + localZ * cosine
end

function FlatGroundRules.PointInOriented(box: OrientedRect, x: number, z: number, inflate: number?): boolean
	local margin = inflate or 0
	local localX, localZ = toLocal(box, x, z)
	return math.abs(localX) <= box.halfX + margin + EPSILON and math.abs(localZ) <= box.halfZ + margin + EPSILON
end

function FlatGroundRules.OrientedCorners(box: OrientedRect): { { number } }
	local corners: { { number } } = {}
	for _, sign in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local x, z = toWorld(box, sign[1] * box.halfX, sign[2] * box.halfZ)
		table.insert(corners, { x, z })
	end
	return corners
end

function FlatGroundRules.OrientedBounds(box: OrientedRect): Rect
	local bounds: Rect? = nil
	for _, corner in FlatGroundRules.OrientedCorners(box) do
		bounds = FlatGroundRules.UnionRect(
			bounds,
			{ minX = corner[1], maxX = corner[1], minZ = corner[2], maxZ = corner[2] }
		)
	end
	return bounds :: Rect
end

-- Separating-axis test between an axis-aligned rect and an oriented rect; touching is not overlap.
function FlatGroundRules.RectOverlapsOriented(rect: Rect, box: OrientedRect): boolean
	local corners = FlatGroundRules.OrientedCorners(box)
	local rectCorners = {
		{ rect.minX, rect.minZ },
		{ rect.maxX, rect.minZ },
		{ rect.maxX, rect.maxZ },
		{ rect.minX, rect.maxZ },
	}
	local cosine = math.cos(box.yaw)
	local sine = math.sin(box.yaw)
	local axes = { { 1, 0 }, { 0, 1 }, { cosine, -sine }, { sine, cosine } }
	for _, axis in axes do
		local minA, maxA = math.huge, -math.huge
		for _, corner in rectCorners do
			local projection = corner[1] * axis[1] + corner[2] * axis[2]
			minA = math.min(minA, projection)
			maxA = math.max(maxA, projection)
		end
		local minB, maxB = math.huge, -math.huge
		for _, corner in corners do
			local projection = corner[1] * axis[1] + corner[2] * axis[2]
			minB = math.min(minB, projection)
			maxB = math.max(maxB, projection)
		end
		if maxA <= minB + EPSILON or maxB <= minA + EPSILON then
			return false
		end
	end
	return true
end

-- Tiles of tileStuds over bounds that overlap no opening, merged along each row into strips.
-- The gap left between a strip and an opening's edge is under one tile diagonal wide, which the
-- shell's walls (at least that thick, tops at ground level) close.
function FlatGroundRules.FillAroundOpenings(bounds: Rect, openings: { OrientedRect }, tileStuds: number): { Rect }
	local strips: { Rect } = {}
	local columns = math.ceil((bounds.maxX - bounds.minX) / tileStuds - EPSILON)
	local rows = math.ceil((bounds.maxZ - bounds.minZ) / tileStuds - EPSILON)
	for row = 0, rows - 1 do
		local minZ = bounds.minZ + row * tileStuds
		local maxZ = math.min(minZ + tileStuds, bounds.maxZ)
		local runStart: number? = nil
		for column = 0, columns do
			local open = column == columns
			if not open then
				local minX = bounds.minX + column * tileStuds
				local tile = { minX = minX, maxX = math.min(minX + tileStuds, bounds.maxX), minZ = minZ, maxZ = maxZ }
				for _, opening in openings do
					if FlatGroundRules.RectOverlapsOriented(tile, opening) then
						open = true
						break
					end
				end
			end
			if open then
				if runStart ~= nil then
					table.insert(strips, {
						minX = bounds.minX + runStart * tileStuds,
						maxX = math.min(bounds.minX + column * tileStuds, bounds.maxX),
						minZ = minZ,
						maxZ = maxZ,
					})
					runStart = nil
				end
			elseif runStart == nil then
				runStart = column
			end
		end
	end
	return strips
end

export type ClearRoute = {
	points: { { x: number, z: number } },
	widthStuds: number,
}

local function distanceToSegment(x: number, z: number, ax: number, az: number, bx: number, bz: number): number
	local dx = bx - ax
	local dz = bz - az
	local lengthSquared = dx * dx + dz * dz
	local t = if lengthSquared <= EPSILON then 0 else math.clamp(((x - ax) * dx + (z - az) * dz) / lengthSquared, 0, 1)
	local px = ax + dx * t - x
	local pz = az + dz * t - z
	return math.sqrt(px * px + pz * pz)
end

-- Walking paths kept clear of decor and rocks on the flat ground: a disc around the base and a
-- band along each raid route (half its width plus routeMargin).
function FlatGroundRules.IsInClearPath(
	x: number,
	z: number,
	centerX: number,
	centerZ: number,
	baseRadius: number,
	routes: { ClearRoute },
	routeMargin: number
): boolean
	local dx = x - centerX
	local dz = z - centerZ
	if dx * dx + dz * dz <= baseRadius * baseRadius then
		return true
	end
	for _, route in routes do
		local limit = route.widthStuds * 0.5 + routeMargin
		local points = route.points
		for index = 1, #points - 1 do
			local first = points[index]
			local second = points[index + 1]
			if distanceToSegment(x, z, first.x, first.z, second.x, second.z) <= limit then
				return true
			end
		end
	end
	return false
end

-- Cave shells ------------------------------------------------------------------------------

local function corridorPoint(input: ShellInput, forward: number, lateral: number): (number, number)
	-- Right of the corridor (local +X when LookVector = direction) is (-directionZ, directionX).
	return input.entranceX + input.directionX * forward - input.directionZ * lateral,
		input.entranceZ + input.directionZ * forward + input.directionX * lateral
end

local function corridorBox(
	input: ShellInput,
	forward0: number,
	forward1: number,
	lateral0: number,
	lateral1: number,
	yaw: number
): OrientedRect
	local x, z = corridorPoint(input, (forward0 + forward1) * 0.5, (lateral0 + lateral1) * 0.5)
	return {
		x = x,
		z = z,
		yaw = yaw,
		halfX = math.abs(lateral1 - lateral0) * 0.5,
		halfZ = math.abs(forward1 - forward0) * 0.5,
	}
end

local function boxPart(kind: string, box: OrientedRect, bottomY: number, topY: number): ShellPart
	return {
		kind = kind,
		x = box.x,
		y = (bottomY + topY) * 0.5,
		z = box.z,
		yaw = box.yaw,
		pitch = 0,
		sizeX = box.halfX * 2,
		sizeY = topY - bottomY,
		sizeZ = box.halfZ * 2,
	}
end

-- The corridor-frame forward distance at which a line parallel to the corridor (at lateral)
-- first enters region (inflated by margin), sampled from 0 to maximumForward; nil if it never does.
local function firstForwardInside(
	input: ShellInput,
	region: OrientedRect,
	lateral: number,
	margin: number,
	maximumForward: number
): number?
	local forward = 0
	while forward <= maximumForward + EPSILON do
		local x, z = corridorPoint(input, forward, lateral)
		if FlatGroundRules.PointInOriented(region, x, z, margin) then
			return forward
		end
		forward += input.sampleStep
	end
	return nil
end

-- A shell of parts for one chamber: floor, four walls, a sloped ramp from the entrance down to
-- the floor, corridor walls, and (for a roofed chamber) a cap where the opening ends. The ground
-- plates are the roof of a roofed chamber (its top is the plates' underside).
function FlatGroundRules.BuildCaveShell(input: ShellInput): ShellLayout
	local groundY = input.groundY
	local floorY = input.floorY
	local drop = groundY - floorY
	assert(drop > 0, "a cave floor must sit below the ground")
	assert(
		input.wallThickness > 0 and input.floorThickness > 0 and input.rampThickness > 0,
		"shell thickness must be positive"
	)
	local slope = math.rad(math.clamp(input.rampSlopeDegrees, 10, 60))
	local rampLength = drop / math.tan(slope)
	local slopeLength = math.sqrt(rampLength * rampLength + drop * drop)
	local verticalRampThickness = input.rampThickness / math.cos(slope)
	local halfWidth = input.corridorWidth * 0.5
	local wall = input.wallThickness
	local corridorYaw = math.atan2(-input.directionX, -input.directionZ)
	local room = input.room
	local roomTopY = if input.roomOpen then groundY else groundY - input.plateThickness
	local floorBottomY = floorY - input.floorThickness
	local parts: { ShellPart } = {}
	local openings: { OrientedRect } = {}

	local function rampSurfaceY(forward: number): number
		return groundY - drop * math.clamp(forward / rampLength, 0, 1)
	end

	-- Headroom: the opening runs until the ramp is far enough under the plates to walk beneath them.
	local openingLength = if input.roomOpen
		then 0
		else math.min(rampLength, rampLength * (input.plateThickness + input.headroomStuds) / drop)

	-- Room floor and walls.
	table.insert(
		parts,
		boxPart("Floor", {
			x = room.x,
			z = room.z,
			yaw = room.yaw,
			halfX = room.halfX + wall,
			halfZ = room.halfZ + wall,
		}, floorBottomY, floorY)
	)
	local corridorInterior = corridorBox(input, 0, rampLength, -halfWidth, halfWidth, corridorYaw)
	local wallDefinitions = {
		-- centre (local), half extent along its length axis, length along local Z?
		{ localX = room.halfX + wall * 0.5, localZ = 0, alongZ = true, halfLength = room.halfZ + wall },
		{ localX = -(room.halfX + wall * 0.5), localZ = 0, alongZ = true, halfLength = room.halfZ + wall },
		{ localX = 0, localZ = room.halfZ + wall * 0.5, alongZ = false, halfLength = room.halfX },
		{ localX = 0, localZ = -(room.halfZ + wall * 0.5), alongZ = false, halfLength = room.halfX },
	}
	local function roomWallBox(definition: any, u0: number, u1: number): OrientedRect
		local centreU = (u0 + u1) * 0.5
		local localX = if definition.alongZ then definition.localX else definition.localX + centreU
		local localZ = if definition.alongZ then definition.localZ + centreU else definition.localZ
		local x, z = toWorld(room, localX, localZ)
		return {
			x = x,
			z = z,
			yaw = room.yaw,
			halfX = if definition.alongZ then wall * 0.5 else (u1 - u0) * 0.5,
			halfZ = if definition.alongZ then (u1 - u0) * 0.5 else wall * 0.5,
		}
	end
	for _, definition in wallDefinitions do
		-- Where the ramp crosses this wall, the wall stops under the ramp.
		local doorStart: number? = nil
		local doorEnd: number? = nil
		local doorTopY = roomTopY
		local u = -definition.halfLength
		while u <= definition.halfLength + EPSILON do
			for _, across in { -wall * 0.5, 0, wall * 0.5 } do
				local localX = if definition.alongZ then definition.localX + across else definition.localX + u
				local localZ = if definition.alongZ then definition.localZ + u else definition.localZ + across
				local x, z = toWorld(room, localX, localZ)
				if FlatGroundRules.PointInOriented(corridorInterior, x, z) then
					local forward = (x - input.entranceX) * input.directionX + (z - input.entranceZ) * input.directionZ
					doorStart = if doorStart == nil then u else math.min(doorStart, u)
					doorEnd = if doorEnd == nil then u else math.max(doorEnd, u)
					doorTopY = math.min(doorTopY, rampSurfaceY(forward) - verticalRampThickness)
				end
			end
			u += input.sampleStep
		end
		if doorStart == nil or doorEnd == nil then
			table.insert(
				parts,
				boxPart(
					"Wall",
					roomWallBox(definition, -definition.halfLength, definition.halfLength),
					floorBottomY,
					roomTopY
				)
			)
		else
			local u0 = math.max(-definition.halfLength, doorStart - input.sampleStep)
			local u1 = math.min(definition.halfLength, doorEnd + input.sampleStep)
			if u0 > -definition.halfLength + EPSILON then
				table.insert(
					parts,
					boxPart("Wall", roomWallBox(definition, -definition.halfLength, u0), floorBottomY, roomTopY)
				)
			end
			if u1 < definition.halfLength - EPSILON then
				table.insert(
					parts,
					boxPart("Wall", roomWallBox(definition, u1, definition.halfLength), floorBottomY, roomTopY)
				)
			end
			if doorTopY > floorBottomY + 0.5 then
				table.insert(parts, boxPart("Wall", roomWallBox(definition, u0, u1), floorBottomY, doorTopY))
			end
		end
	end

	-- The ramp: a slab whose top runs from the ground at the entrance to the floor.
	local rampCentreX, rampCentreZ = corridorPoint(input, rampLength * 0.5, 0)
	local normalUp = math.cos(slope)
	local normalForward = math.sin(slope)
	local surfaceMidY = (groundY + floorY) * 0.5
	table.insert(parts, {
		kind = "Ramp",
		-- Centre of the slab: the surface midpoint pushed half a thickness along the slab's down normal.
		x = rampCentreX - input.directionX * normalForward * input.rampThickness * 0.5,
		y = surfaceMidY - normalUp * input.rampThickness * 0.5,
		z = rampCentreZ - input.directionZ * normalForward * input.rampThickness * 0.5,
		yaw = corridorYaw,
		pitch = -slope,
		sizeX = input.corridorWidth,
		sizeY = input.rampThickness,
		sizeZ = slopeLength,
	})

	-- Corridor walls outside the room (both sides), the back wall and a floor under the ramp.
	local roomCorridorEnd = firstForwardInside(input, room, 0, 0, rampLength) or rampLength
	local outerEnd = 0
	for _, side in { -1, 1 } do
		local lateral = side * (halfWidth + wall * 0.5)
		local sideEnd = firstForwardInside(input, room, lateral, wall, rampLength) or rampLength
		outerEnd = math.max(outerEnd, sideEnd)
		-- A roofed corridor's walls reach the ground only beside the opening; past it they stop under
		-- the plates, so no wall top shows between the plates.
		local fullEnd = if input.roomOpen then sideEnd else math.min(sideEnd, openingLength)
		if fullEnd > EPSILON then
			table.insert(
				parts,
				boxPart(
					"Wall",
					corridorBox(input, -wall, fullEnd, lateral - wall * 0.5, lateral + wall * 0.5, corridorYaw),
					floorBottomY,
					groundY
				)
			)
		end
		if sideEnd > fullEnd + EPSILON then
			table.insert(
				parts,
				boxPart(
					"Wall",
					corridorBox(input, fullEnd, sideEnd, lateral - wall * 0.5, lateral + wall * 0.5, corridorYaw),
					floorBottomY,
					groundY - input.plateThickness
				)
			)
		end
		if not input.roomOpen and openingLength > sideEnd + EPSILON then
			-- Rails beside the ramp inside a roofed room: they close the opening's edge at ground level.
			table.insert(
				parts,
				boxPart(
					"Wall",
					corridorBox(input, sideEnd, openingLength, lateral - wall * 0.5, lateral + wall * 0.5, corridorYaw),
					rampSurfaceY(openingLength),
					groundY
				)
			)
		end
	end
	table.insert(
		parts,
		boxPart(
			"Wall",
			corridorBox(input, -wall, 0, -(halfWidth + wall), halfWidth + wall, corridorYaw),
			floorBottomY,
			groundY
		)
	)
	if roomCorridorEnd > EPSILON then
		table.insert(
			parts,
			boxPart(
				"Floor",
				corridorBox(input, -wall, roomCorridorEnd, -(halfWidth + wall), halfWidth + wall, corridorYaw),
				floorBottomY,
				floorY
			)
		)
	end

	-- Openings to the sky and the cap that closes a roofed opening's far edge.
	if input.roomOpen then
		table.insert(openings, { x = room.x, z = room.z, yaw = room.yaw, halfX = room.halfX, halfZ = room.halfZ })
		local corridorOpenEnd = math.max(roomCorridorEnd, outerEnd) + wall + 1
		table.insert(openings, corridorBox(input, 0, corridorOpenEnd, -halfWidth, halfWidth, corridorYaw))
	else
		table.insert(openings, corridorBox(input, 0, openingLength, -halfWidth, halfWidth, corridorYaw))
		table.insert(
			parts,
			boxPart(
				"Cap",
				corridorBox(
					input,
					openingLength,
					openingLength + input.capLength,
					-(halfWidth + wall),
					halfWidth + wall,
					corridorYaw
				),
				groundY - input.plateThickness,
				groundY
			)
		)
	end

	local openingBounds: Rect? = nil
	for _, opening in openings do
		openingBounds = FlatGroundRules.UnionRect(
			openingBounds,
			FlatGroundRules.InflateRect(FlatGroundRules.OrientedBounds(opening), wall)
		)
	end
	-- Shell parts whose tops reach the ground join the cut-out, so their tops sit among fill strips
	-- (same look) and never between plates.
	for _, part in parts do
		if part.pitch == 0 and part.y + part.sizeY * 0.5 >= groundY - EPSILON then
			openingBounds = FlatGroundRules.UnionRect(
				openingBounds,
				FlatGroundRules.OrientedBounds({
					x = part.x,
					z = part.z,
					yaw = part.yaw,
					halfX = part.sizeX * 0.5,
					halfZ = part.sizeZ * 0.5,
				})
			)
		end
	end
	local interiors: { OrientedRect } = {
		{ x = room.x, z = room.z, yaw = room.yaw, halfX = room.halfX, halfZ = room.halfZ },
		corridorBox(input, 0, rampLength, -halfWidth, halfWidth, corridorYaw),
	}
	for _, opening in openings do
		table.insert(interiors, opening)
	end
	local footprintBounds: Rect? = nil
	for _, part in parts do
		local footprint = { x = part.x, z = part.z, yaw = part.yaw, halfX = part.sizeX * 0.5, halfZ = part.sizeZ * 0.5 }
		footprintBounds = FlatGroundRules.UnionRect(footprintBounds, FlatGroundRules.OrientedBounds(footprint))
	end
	return {
		parts = parts,
		openings = openings,
		openingBounds = openingBounds :: Rect,
		footprintBounds = FlatGroundRules.UnionRect(footprintBounds, openingBounds :: Rect),
		interiors = interiors,
		rampLength = rampLength,
		corridorYaw = corridorYaw,
	}
end

return table.freeze(FlatGroundRules)
