--!strict

-- Pure checks of the flat part ground's layout rules (docs/specs/flat-ground.md): plate grid
-- alignment to the 64-stud fog grid, coverage with no gaps or overlaps, part counts, opening
-- cuts and fills, the edge ring and the cave shells. Runs offline in the rules harness.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.FlatGroundRules)

local Tests = {}

local FOG_CHUNK = 64
local PLATE = 128
local COVER_RADIUS = 1600 -- level-5 reveal radius 1536 plus the 64-stud backing margin
local PART_LIMIT = 2048

local function near(a: number, b: number, tolerance: number?): boolean
	return math.abs(a - b) <= (tolerance or 1e-6)
end

local function positiveMod(value: number, modulus: number): number
	local result = value % modulus
	if near(result, modulus, 1e-6) then
		return 0
	end
	return result
end

-- World position of a local point of a shell part (Angles(0, yaw, 0) * Angles(pitch, 0, 0)).
local function partPoint(part: Rules.ShellPart, lx: number, ly: number, lz: number): (number, number, number)
	local cosP, sinP = math.cos(part.pitch), math.sin(part.pitch)
	local y1 = ly * cosP - lz * sinP
	local z1 = ly * sinP + lz * cosP
	local cosY, sinY = math.cos(part.yaw), math.sin(part.yaw)
	return part.x + lx * cosY + z1 * sinY, part.y + y1, part.z - lx * sinY + z1 * cosY
end

local function footprint(part: Rules.ShellPart): Rules.OrientedRect
	return { x = part.x, z = part.z, yaw = part.yaw, halfX = part.sizeX * 0.5, halfZ = part.sizeZ * 0.5 }
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end

	-- Plate grid on the generator's corner: every fog-chunk line is a plate edge or midline.
	for _, center in { { 0, 0 }, { 37.5, -12.25 }, { -1000.125, 640 } } do
		local cx, cz = center[1], center[2]
		local cells = Rules.BuildPlateGrid(cx, cz, PLATE, COVER_RADIUS)
		check(#cells > 0, "the plate grid builds")
		local seen: { [string]: boolean } = {}
		local area = 0
		for _, cell in cells do
			local key = `{cell.ix},{cell.iz}`
			check(not seen[key], "no plate cell repeats")
			seen[key] = true
			check(
				near(cell.rect.maxX - cell.rect.minX, PLATE) and near(cell.rect.maxZ - cell.rect.minZ, PLATE),
				"plates are 128 studs"
			)
			check(
				near(positiveMod(cell.rect.minX - cx, PLATE), 0, 1e-4),
				"plate X edges sit on the grid through the generator"
			)
			check(
				near(positiveMod(cell.rect.minZ - cz, PLATE), 0, 1e-4),
				"plate Z edges sit on the grid through the generator"
			)
			area += Rules.RectArea(cell.rect)
		end
		check(near(area, #cells * PLATE * PLATE), "plate areas add up (no partial plates)")
		local rects = {}
		for _, cell in cells do
			table.insert(rects, cell.rect)
		end
		-- Fog lines: centre + 64k. Each is an edge (offset 0 mod 128) or a midline (64 mod 128).
		for k = -24, 24 do
			local offset = positiveMod(k * FOG_CHUNK, PLATE)
			check(near(offset, 0) or near(offset, FOG_CHUNK), "a fog line is a plate edge or midline")
		end
		-- No gaps inside the cover radius (16-stud lattice plus points on fog lines).
		local gaps = 0
		for x = -COVER_RADIUS, COVER_RADIUS, 16 do
			for z = -COVER_RADIUS, COVER_RADIUS, 16 do
				if x * x + z * z <= COVER_RADIUS * COVER_RADIUS and not Rules.IsCovered(rects, cx + x, cz + z) then
					gaps += 1
				end
			end
		end
		check(gaps == 0, `no gaps in the plate cover ({gaps} uncovered points)`)
	end
	local realCells = Rules.BuildPlateGrid(0, 0, PLATE, COVER_RADIUS)
	-- 26 x 26 cells less the corners beyond 1600 studs.
	check(#realCells == 540, `the real layout has 540 plates (got {#realCells})`)

	-- Rect subtraction keeps area and never covers the hole.
	local base = Rules.MakeRect(0, 128, 0, 128)
	for _, hole in
		{
			Rules.MakeRect(10, 30, 20, 50),
			Rules.MakeRect(-10, 30, -10, 50),
			Rules.MakeRect(100, 200, 100, 200),
			Rules.MakeRect(-5, 200, 60, 70),
			Rules.MakeRect(200, 300, 0, 10),
		}
	do
		local pieces = Rules.SubtractRect(base, hole)
		local overlapMinX = math.max(base.minX, hole.minX)
		local overlapMaxX = math.min(base.maxX, hole.maxX)
		local overlapMinZ = math.max(base.minZ, hole.minZ)
		local overlapMaxZ = math.min(base.maxZ, hole.maxZ)
		local overlap = math.max(overlapMaxX - overlapMinX, 0) * math.max(overlapMaxZ - overlapMinZ, 0)
		local area = 0
		for index, piece in pieces do
			area += Rules.RectArea(piece)
			check(not Rules.RectsOverlap(piece, hole), "a piece never covers the hole")
			for other = index + 1, #pieces do
				check(not Rules.RectsOverlap(piece, pieces[other]), "pieces never overlap each other")
			end
		end
		check(near(area, Rules.RectArea(base) - overlap), "subtraction keeps the uncovered area")
	end

	-- Splitting to the part size limit.
	local square = Rules.MakeRect(-1664, 1664, -1664, 1664)
	local splits = Rules.SplitToMaxSize(square, PART_LIMIT)
	local splitArea = 0
	for _, piece in splits do
		check(
			piece.maxX - piece.minX <= PART_LIMIT + 1e-6 and piece.maxZ - piece.minZ <= PART_LIMIT + 1e-6,
			"split pieces fit a part"
		)
		splitArea += Rules.RectArea(piece)
	end
	check(#splits == 4 and near(splitArea, Rules.RectArea(square)), "a 3328-stud square splits into 4")

	-- Oriented overlap.
	local diamond: Rules.OrientedRect = { x = 0, z = 0, yaw = math.rad(45), halfX = 10, halfZ = 10 }
	check(Rules.RectOverlapsOriented(Rules.MakeRect(-1, 1, -1, 1), diamond), "a tile at the centre overlaps")
	check(
		not Rules.RectOverlapsOriented(Rules.MakeRect(11, 13, 11, 13), diamond),
		"a tile past the diamond's edge is clear"
	)
	check(Rules.RectOverlapsOriented(Rules.MakeRect(13, 15, -1, 1), diamond), "a tile at the diamond's tip overlaps")
	local bounds = Rules.OrientedBounds(diamond)
	check(near(bounds.maxX, 10 * math.sqrt(2), 1e-4), "oriented bounds")

	-- Fill around openings: no strip touches an opening; points clear of openings are covered.
	local opening: Rules.OrientedRect = { x = 5, z = -3, yaw = math.rad(30), halfX = 8, halfZ = 6.5 }
	local fillBounds = Rules.InflateRect(Rules.OrientedBounds(opening), 3)
	local strips = Rules.FillAroundOpenings(fillBounds, { opening }, 2)
	check(#strips > 0, "the fill makes strips")
	for _, strip in strips do
		check(not Rules.RectOverlapsOriented(strip, opening), "no fill strip overlaps the opening")
	end
	local uncovered = 0
	for x = fillBounds.minX + 0.25, fillBounds.maxX - 0.25, 0.5 do
		for z = fillBounds.minZ + 0.25, fillBounds.maxZ - 0.25, 0.5 do
			if not Rules.PointInOriented(opening, x, z, 2 * math.sqrt(2)) and not Rules.IsCovered(strips, x, z) then
				uncovered += 1
			end
		end
	end
	check(uncovered == 0, `the fill covers everything a tile diagonal away from the opening ({uncovered})`)

	-- Surface height: flat, then the ring's slope, then nothing.
	check(Rules.SurfaceHeightAt(0, 32, 1552, 1600, 8) == 32, "flat at the centre")
	check(Rules.SurfaceHeightAt(1552, 32, 1552, 1600, 8) == 32, "flat to the ring")
	check(near(Rules.SurfaceHeightAt(1576, 32, 1552, 1600, 8) :: number, 36), "half way up the ring")
	check(Rules.SurfaceHeightAt(1601, 32, 1552, 1600, 8) == nil, "nothing past the ground")
	check(Rules.SurfaceHeightAt(0 / 0, 32, 1552, 1600, 8) == nil, "NaN is no ground")

	-- Edge ring: segments face the centre and close the circle.
	local ring = Rules.BuildRingSegments(10, 20, 1552, 1600, 48)
	check(#ring == math.ceil(2 * math.pi * 1552 / 48), "ring segment count")
	for _, segment in ring do
		local lookX, lookZ = -math.sin(segment.yaw), -math.cos(segment.yaw)
		local inwardX, inwardZ = 10 - segment.x, 20 - segment.z
		local length = math.sqrt(inwardX * inwardX + inwardZ * inwardZ)
		check(near(lookX * inwardX / length + lookZ * inwardZ / length, 1, 1e-6), "a ring wedge faces the centre")
	end
	check(ring[1].tangentStuds * #ring >= 2 * math.pi * 1600, "ring segments close the outer circle")

	-- Plate colour hash.
	local hash = Rules.HashUnit(104729, 3, -4)
	check(hash >= 0 and hash < 1 and hash == Rules.HashUnit(104729, 3, -4), "hash is deterministic in [0, 1)")
	check(hash ~= Rules.HashUnit(104729, -4, 3), "hash depends on the cell")

	-- Clear paths: the base disc and a band along each raid route.
	local route: Rules.ClearRoute = { points = { { x = 100, z = 0 }, { x = 400, z = 0 } }, widthStuds = 36 }
	check(Rules.IsInClearPath(10, 10, 0, 0, 72, { route }, 6), "inside the base disc")
	check(Rules.IsInClearPath(250, 23, 0, 0, 72, { route }, 6), "inside the route band")
	check(not Rules.IsInClearPath(250, 25, 0, 0, 72, { route }, 6), "just outside the route band")
	check(not Rules.IsInClearPath(-200, 200, 0, 0, 72, { route }, 6), "open ground")

	-- Cave shells: the drill chamber (roofed) and the crimson pit (open).
	local groundY, plateThickness = 32, 4
	for _, caseDefinition in
		{
			{
				name = "drill",
				roomOpen = false,
				width = 16,
				size = { 42, 42 },
				depth = 28,
				floorY = 12,
				chamberYaw = math.rad(17),
				tunnelYaw = math.rad(-63),
			},
			{
				name = "drill-aligned",
				roomOpen = false,
				width = 16,
				size = { 42, 42 },
				depth = 28,
				floorY = 12,
				chamberYaw = 0,
				tunnelYaw = math.rad(90),
			},
			{
				name = "drill-corner",
				roomOpen = false,
				width = 16,
				size = { 42, 42 },
				depth = 28,
				floorY = 12,
				chamberYaw = math.rad(45),
				tunnelYaw = 0,
			},
			{
				name = "crimson",
				roomOpen = true,
				width = 24,
				size = { 56, 56 },
				depth = 34,
				floorY = 12,
				chamberYaw = math.rad(70),
				tunnelYaw = math.rad(200),
			},
		}
	do
		local dirX, dirZ = -math.sin(caseDefinition.tunnelYaw), -math.cos(caseDefinition.tunnelYaw)
		local entranceX, entranceZ = 500, -300
		local room: Rules.OrientedRect = {
			x = entranceX + dirX * caseDefinition.depth,
			z = entranceZ + dirZ * caseDefinition.depth,
			yaw = caseDefinition.chamberYaw,
			halfX = caseDefinition.size[1] * 0.5,
			halfZ = caseDefinition.size[2] * 0.5,
		}
		local layout = Rules.BuildCaveShell({
			groundY = groundY,
			plateThickness = plateThickness,
			entranceX = entranceX,
			entranceZ = entranceZ,
			directionX = dirX,
			directionZ = dirZ,
			corridorWidth = caseDefinition.width,
			room = room,
			roomOpen = caseDefinition.roomOpen,
			floorY = caseDefinition.floorY,
			rampSlopeDegrees = 40,
			headroomStuds = 7,
			wallThickness = 3,
			floorThickness = 2,
			rampThickness = 1.5,
			capLength = 3,
			sampleStep = 0.5,
		})
		local label = caseDefinition.name
		check(
			near(layout.corridorYaw, caseDefinition.tunnelYaw, 1e-9)
				or near(math.abs(layout.corridorYaw - caseDefinition.tunnelYaw), 2 * math.pi, 1e-9),
			`{label}: corridor yaw matches the tunnel`
		)
		local ramp: Rules.ShellPart? = nil
		local floors, walls = 0, 0
		for _, part in layout.parts do
			check(part.sizeX > 0 and part.sizeY > 0 and part.sizeZ > 0, `{label}: part sizes are positive`)
			if part.kind == "Ramp" then
				ramp = part
			elseif part.kind == "Floor" then
				floors += 1
			elseif part.kind == "Wall" then
				walls += 1
			end
		end
		check(ramp ~= nil and floors >= 1 and walls >= 5, `{label}: a ramp, a floor and walls`)
		local rampPart = ramp :: Rules.ShellPart
		-- The ramp's top runs from the ground at the entrance down to the floor.
		local topBackX, topBackY, topBackZ = partPoint(rampPart, 0, rampPart.sizeY * 0.5, rampPart.sizeZ * 0.5)
		local topFrontX, topFrontY, topFrontZ = partPoint(rampPart, 0, rampPart.sizeY * 0.5, -rampPart.sizeZ * 0.5)
		check(
			near(topBackY, groundY, 1e-6) and near(topBackX, entranceX, 1e-6) and near(topBackZ, entranceZ, 1e-6),
			`{label}: ramp starts on the ground at the entrance`
		)
		check(near(topFrontY, caseDefinition.floorY, 1e-6), `{label}: ramp ends on the floor`)
		check(
			near(topFrontX, entranceX + dirX * layout.rampLength, 1e-6)
				and near(topFrontZ, entranceZ + dirZ * layout.rampLength, 1e-6),
			`{label}: ramp runs into the chamber`
		)
		-- The openings stay inside the cut-out, which is inside the backstop hole.
		for _, openingRect in layout.openings do
			local openingBounds = Rules.OrientedBounds(openingRect)
			check(
				openingBounds.minX >= layout.openingBounds.minX and openingBounds.maxX <= layout.openingBounds.maxX,
				`{label}: openings inside the cut-out (X)`
			)
			check(
				openingBounds.minZ >= layout.openingBounds.minZ and openingBounds.maxZ <= layout.openingBounds.maxZ,
				`{label}: openings inside the cut-out (Z)`
			)
		end
		check(
			layout.footprintBounds.minX <= layout.openingBounds.minX
				and layout.footprintBounds.maxX >= layout.openingBounds.maxX,
			"backstop hole covers the cut-out"
		)
		-- The backstop refill: no strip inside the shell's hollow spaces, and every point of the
		-- footprint box a tile diagonal clear of them has backstop under it (a rotated cave's box
		-- corners included).
		local backstop = Rules.FillAroundOpenings(layout.footprintBounds, layout.interiors, 2)
		for _, strip in backstop do
			for _, interior in layout.interiors do
				check(not Rules.RectOverlapsOriented(strip, interior), `{label}: no backstop inside the shell`)
			end
		end
		local bare = 0
		local bounds = layout.footprintBounds
		for x = bounds.minX + 0.25, bounds.maxX - 0.25, 1 do
			for z = bounds.minZ + 0.25, bounds.maxZ - 0.25, 1 do
				local nearInterior = false
				for _, interior in layout.interiors do
					if Rules.PointInOriented(interior, x, z, 2 * math.sqrt(2)) then
						nearInterior = true
						break
					end
				end
				if not nearInterior and not Rules.IsCovered(backstop, x, z) then
					bare += 1
				end
			end
		end
		check(bare == 0, `{label}: backstop under every plate point clear of the shell ({bare} bare)`)
		-- Every shell part whose top is at ground level lies inside the cut-out (no wall top
		-- between the plates).
		for _, part in layout.parts do
			if part.pitch == 0 and part.y + part.sizeY * 0.5 >= groundY - 0.01 then
				local partBounds = Rules.OrientedBounds(footprint(part))
				check(
					partBounds.minX >= layout.openingBounds.minX - 1e-6
						and partBounds.maxX <= layout.openingBounds.maxX + 1e-6
						and partBounds.minZ >= layout.openingBounds.minZ - 1e-6
						and partBounds.maxZ <= layout.openingBounds.maxZ + 1e-6,
					`{label}: ground-level {part.kind} top stays inside the cut-out`
				)
			end
		end
		-- The entrance is open to the sky.
		local entranceOpen = false
		for _, openingRect in layout.openings do
			if Rules.PointInOriented(openingRect, entranceX + dirX * 1, entranceZ + dirZ * 1) then
				entranceOpen = true
			end
		end
		check(entranceOpen, `{label}: the entrance is open`)
		if not caseDefinition.roomOpen then
			-- Drill wall sockets: local (+-(halfX - 0.75), y floor + 5, z +-4) need a wall right behind them.
			for _, socket in { { -1, 4 }, { 1, -4 } } do
				local behindLocalX = socket[1] * (room.halfX + 0.25)
				local cosine, sine = math.cos(room.yaw), math.sin(room.yaw)
				local wx = room.x + behindLocalX * cosine + socket[2] * sine
				local wz = room.z - behindLocalX * sine + socket[2] * cosine
				local socketY = caseDefinition.floorY + 5
				local backed = false
				for _, part in layout.parts do
					if part.kind == "Wall" and part.pitch == 0 then
						local bottom, top = part.y - part.sizeY * 0.5, part.y + part.sizeY * 0.5
						if
							bottom <= socketY
							and top >= socketY + 1
							and Rules.PointInOriented(footprint(part), wx, wz)
						then
							backed = true
						end
					end
				end
				check(backed, `{label}: a wall stands behind the socket at local x {socket[1]}`)
			end
			-- No wall rises through the ramp: walls crossing the ramp's path stop under its slab.
			for _, part in layout.parts do
				if part.kind == "Wall" and part.pitch == 0 then
					local top = part.y + part.sizeY * 0.5
					for forward = 0, layout.rampLength, 0.5 do
						local px = entranceX + dirX * forward
						local pz = entranceZ + dirZ * forward
						if Rules.PointInOriented(footprint(part), px, pz, -0.01) then
							local surface = groundY - (groundY - caseDefinition.floorY) * forward / layout.rampLength
							check(top <= surface + 1e-6, `{label}: wall under the ramp at {forward}`)
						end
					end
				end
			end
		end
	end

	return { casesTested = cases }
end

return Tests
