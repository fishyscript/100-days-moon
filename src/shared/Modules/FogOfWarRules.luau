--!strict

-- Pure rules for the fog-of-war chunks (docs/specs/day-night-fog-chunks.md). Positions are
-- offsets (studs) from the generator on the X/Z plane; chunk indices are 0-based, row-major
-- (index = row * cellsPerSide + col), so they fit a uint16 for a 48 x 48 grid. The revealed set
-- is a bitset buffer: bit (index % 8) of byte floor(index / 8).

local FogOfWarRules = {}

export type Grid = {
	chunkStuds: number,
	cellsPerSide: number,
	halfExtent: number,
	count: number,
	byteCount: number,
}

-- Inclusive cell rectangle, 0-based.
export type Shell = {
	col0: number,
	row0: number,
	col1: number,
	row1: number,
}

export type RenderSet = {
	blocks: { number },
	shells: { Shell },
}

local MAX_CELLS = 65536

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- A square grid of chunkStuds cells centred on the generator that covers coverRadius in every
-- direction (an even number of cells, so the generator sits on a cell corner). Nil if invalid.
function FogOfWarRules.BuildGrid(chunkStuds: number, coverRadius: number): Grid?
	if not isFinite(chunkStuds) or not isFinite(coverRadius) or chunkStuds <= 0 or coverRadius <= 0 then
		return nil
	end
	local half = math.ceil(coverRadius / chunkStuds)
	local cellsPerSide = half * 2
	local count = cellsPerSide * cellsPerSide
	if count > MAX_CELLS then
		return nil
	end
	return table.freeze({
		chunkStuds = chunkStuds,
		cellsPerSide = cellsPerSide,
		halfExtent = half * chunkStuds,
		count = count,
		byteCount = math.ceil(count / 8),
	})
end

function FogOfWarRules.IsValidIndex(grid: Grid, index: unknown): boolean
	return type(index) == "number" and index == index and index >= 0 and index < grid.count and index % 1 == 0
end

-- The chunk an offset falls in, or nil for NaN, infinities and anything outside the grid.
function FogOfWarRules.ChunkAt(grid: Grid, dx: number, dz: number): number?
	if not isFinite(dx) or not isFinite(dz) then
		return nil
	end
	local col = math.floor((dx + grid.halfExtent) / grid.chunkStuds)
	local row = math.floor((dz + grid.halfExtent) / grid.chunkStuds)
	if col < 0 or row < 0 or col >= grid.cellsPerSide or row >= grid.cellsPerSide then
		return nil
	end
	return row * grid.cellsPerSide + col
end

function FogOfWarRules.ColRow(grid: Grid, index: number): (number, number)
	return index % grid.cellsPerSide, index // grid.cellsPerSide
end

function FogOfWarRules.IndexOf(grid: Grid, col: number, row: number): number?
	if col < 0 or row < 0 or col >= grid.cellsPerSide or row >= grid.cellsPerSide then
		return nil
	end
	return row * grid.cellsPerSide + col
end

-- The offset of a chunk's centre.
function FogOfWarRules.ChunkCenter(grid: Grid, index: number): (number, number)
	local col, row = FogOfWarRules.ColRow(grid, index)
	return (col + 0.5) * grid.chunkStuds - grid.halfExtent, (row + 0.5) * grid.chunkStuds - grid.halfExtent
end

-- A cell rectangle's offset bounds: minX, minZ, maxX, maxZ.
function FogOfWarRules.ShellBounds(grid: Grid, shell: Shell): (number, number, number, number)
	local size = grid.chunkStuds
	local origin = -grid.halfExtent
	return origin + shell.col0 * size,
		origin + shell.row0 * size,
		origin + (shell.col1 + 1) * size,
		origin + (shell.row1 + 1) * size
end

-- The chunk and its up-to-8 neighbours, clipped to the grid.
function FogOfWarRules.Neighbourhood(grid: Grid, index: number): { number }
	local result: { number } = {}
	if not FogOfWarRules.IsValidIndex(grid, index) then
		return result
	end
	local col, row = FogOfWarRules.ColRow(grid, index)
	for dr = -1, 1 do
		for dc = -1, 1 do
			local neighbour = FogOfWarRules.IndexOf(grid, col + dc, row + dr)
			if neighbour ~= nil then
				table.insert(result, neighbour)
			end
		end
	end
	return result
end

function FogOfWarRules.NewBitset(grid: Grid): buffer
	return buffer.create(grid.byteCount)
end

function FogOfWarRules.IsRevealed(grid: Grid, bits: buffer, index: number): boolean
	if not FogOfWarRules.IsValidIndex(grid, index) then
		return false
	end
	local byte = buffer.readu8(bits, index // 8)
	return bit32.btest(byte, bit32.lshift(1, index % 8))
end

-- Sets one chunk; true only if it was not revealed before.
function FogOfWarRules.SetRevealed(grid: Grid, bits: buffer, index: number): boolean
	if not FogOfWarRules.IsValidIndex(grid, index) then
		return false
	end
	local offset = index // 8
	local mask = bit32.lshift(1, index % 8)
	local byte = buffer.readu8(bits, offset)
	if bit32.btest(byte, mask) then
		return false
	end
	buffer.writeu8(bits, offset, bit32.bor(byte, mask))
	return true
end

function FogOfWarRules.CountRevealed(grid: Grid, bits: buffer): number
	local total = 0
	for offset = 0, grid.byteCount - 1 do
		local byte = buffer.readu8(bits, offset)
		while byte ~= 0 do
			byte = bit32.band(byte, byte - 1)
			total += 1
		end
	end
	return total
end

-- A copy for sending.
function FogOfWarRules.Encode(grid: Grid, bits: buffer): buffer
	local copy = buffer.create(grid.byteCount)
	buffer.copy(copy, 0, bits, 0, grid.byteCount)
	return copy
end

-- A received snapshot as a fresh bitset, or nil when it doesn't fit this grid. Bits past the
-- last chunk are cleared so a bad sender can't inflate the count.
function FogOfWarRules.Decode(grid: Grid, data: unknown): buffer?
	if typeof(data) ~= "buffer" or buffer.len(data :: buffer) ~= grid.byteCount then
		return nil
	end
	local bits = buffer.create(grid.byteCount)
	buffer.copy(bits, 0, data :: buffer, 0, grid.byteCount)
	local spare = grid.byteCount * 8 - grid.count
	if spare > 0 then
		local last = grid.byteCount - 1
		buffer.writeu8(bits, last, bit32.band(buffer.readu8(bits, last), bit32.rshift(0xFF, spare)))
	end
	return bits
end

-- Every chunk whose square touches the circle of this radius around the generator.
function FogOfWarRules.StarterChunks(grid: Grid, radius: number): { number }
	local result: { number } = {}
	if not isFinite(radius) or radius < 0 then
		return result
	end
	local size = grid.chunkStuds
	for row = 0, grid.cellsPerSide - 1 do
		local minZ = row * size - grid.halfExtent
		local nearZ = math.clamp(0, minZ, minZ + size)
		for col = 0, grid.cellsPerSide - 1 do
			local minX = col * size - grid.halfExtent
			local nearX = math.clamp(0, minX, minX + size)
			if nearX * nearX + nearZ * nearZ <= radius * radius then
				table.insert(result, row * grid.cellsPerSide + col)
			end
		end
	end
	return result
end

-- Scratch for SelectRenderSet, reused across calls (it only runs on reveals, but a 2,304-cell
-- grid would otherwise allocate four large tables each time). Every entry 1..count is written
-- before it is read, so stale entries past a smaller grid's count are never seen.
local scratchRevealed: { boolean } = {}
local scratchRowNear: { boolean } = {}
local scratchNear: { boolean } = {}
local scratchCovered: { boolean } = {}

-- Which chunks get their own fog block and which big shell blocks cover the rest:
-- - blocks: unrevealed chunks within `rings` (Chebyshev) of any revealed chunk, nearest to
--   focusIndex first, at most maxBlocks of them;
-- - shells: greedy rectangles covering every other unrevealed chunk in the grid, at most
--   maxShellCells cells along each axis (Roblox caps a part at 2048 studs per axis).
-- With nothing revealed, the whole grid is a few shells.
function FogOfWarRules.SelectRenderSet(
	grid: Grid,
	bits: buffer,
	rings: number,
	focusIndex: number?,
	maxBlocks: number,
	maxShellCells: number
): RenderSet
	local side = grid.cellsPerSide
	local count = grid.count
	local reach = math.max(0, math.floor(if isFinite(rings) then rings else 0))
	local shellSpan = math.max(1, math.floor(if isFinite(maxShellCells) then maxShellCells else 1))
	local revealed = scratchRevealed
	local rowNear = scratchRowNear
	local near = scratchNear
	local covered = scratchCovered
	-- The bitset read a byte at a time.
	for offset = 0, grid.byteCount - 1 do
		local byte = buffer.readu8(bits, offset)
		local base = offset * 8
		for bit = 0, 7 do
			local index = base + bit
			if index >= count then
				break
			end
			revealed[index + 1] = bit32.btest(byte, bit32.lshift(1, bit))
		end
	end
	-- Separable Chebyshev dilation of the revealed set: rows, then columns.
	for row = 0, side - 1 do
		local base = row * side
		for col = 0, side - 1 do
			local found = false
			for c = math.max(0, col - reach), math.min(side - 1, col + reach) do
				if revealed[base + c + 1] then
					found = true
					break
				end
			end
			rowNear[base + col + 1] = found
		end
	end
	for col = 0, side - 1 do
		for row = 0, side - 1 do
			local found = false
			for r = math.max(0, row - reach), math.min(side - 1, row + reach) do
				if rowNear[r * side + col + 1] then
					found = true
					break
				end
			end
			near[row * side + col + 1] = found
		end
	end

	local candidates: { number } = {}
	for index = 0, count - 1 do
		if near[index + 1] and not revealed[index + 1] then
			table.insert(candidates, index)
		end
	end
	local limit = math.max(0, math.floor(if isFinite(maxBlocks) then maxBlocks else 0))
	if #candidates > limit then
		local focus = if focusIndex ~= nil and FogOfWarRules.IsValidIndex(grid, focusIndex) then focusIndex else 0
		local focusCol, focusRow = FogOfWarRules.ColRow(grid, focus)
		local function distance(index: number): number
			local col, row = FogOfWarRules.ColRow(grid, index)
			return math.max(math.abs(col - focusCol), math.abs(row - focusRow))
		end
		table.sort(candidates, function(a: number, b: number): boolean
			local da, db = distance(a), distance(b)
			if da == db then
				return a < b
			end
			return da < db
		end)
		for i = #candidates, limit + 1, -1 do
			candidates[i] = nil
		end
	end

	-- Everything unrevealed without its own block goes into shells.
	for index = 1, count do
		covered[index] = revealed[index]
	end
	for _, index in candidates do
		covered[index + 1] = true
	end
	local shells: { Shell } = {}
	for row = 0, side - 1 do
		for col = 0, side - 1 do
			if not covered[row * side + col + 1] then
				local col1 = col
				while col1 + 1 < side and col1 + 1 - col < shellSpan and not covered[row * side + col1 + 2] do
					col1 += 1
				end
				local row1 = row
				local extend = true
				while extend and row1 + 1 < side and row1 + 1 - row < shellSpan do
					local nextRow = row1 + 1
					for c = col, col1 do
						if covered[nextRow * side + c + 1] then
							extend = false
							break
						end
					end
					if extend then
						row1 = nextRow
					end
				end
				for r = row, row1 do
					for c = col, col1 do
						covered[r * side + c + 1] = true
					end
				end
				table.insert(shells, { col0 = col, row0 = row, col1 = col1, row1 = row1 })
			end
		end
	end
	return { blocks = candidates, shells = shells }
end

return FogOfWarRules
