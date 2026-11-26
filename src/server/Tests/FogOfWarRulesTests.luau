--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.FogOfWarRules)

local Tests = {}

-- Roblox caps a part at 2048 studs per axis: 32 chunks of 64 studs.
local PART_STUDS = 2048
local SHELL_CELLS = PART_STUDS // 64

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end

	check(Rules.BuildGrid(0, 100) == nil, "zero chunk size is refused")
	check(Rules.BuildGrid(64, 0 / 0) == nil, "NaN radius is refused")
	check(Rules.BuildGrid(1, 1e9) == nil, "a grid past uint16 is refused")
	local grid = Rules.BuildGrid(64, 1536) :: Rules.Grid
	check(grid ~= nil, "the level-5 grid builds")
	check(grid.cellsPerSide == 48 and grid.count == 2304, "48 x 48 cells")
	check(grid.halfExtent == 1536 and grid.byteCount == 288, "half extent and bitset size")
	local odd = Rules.BuildGrid(64, 100) :: Rules.Grid
	check(odd.cellsPerSide == 4 and odd.halfExtent == 128, "a radius between cells rounds up to cover it")

	-- Index <-> position at the edges.
	check(Rules.ChunkAt(grid, -1536, -1536) == 0, "the min corner is chunk 0")
	check(Rules.ChunkAt(grid, 1535.9, 1535.9) == 2303, "just inside the max corner is the last chunk")
	check(Rules.ChunkAt(grid, 1536, 0) == nil, "the max edge is outside")
	check(Rules.ChunkAt(grid, -1536.1, 0) == nil, "past the min edge is outside")
	check(Rules.ChunkAt(grid, 0, 0) == 24 * 48 + 24, "the generator sits on the corner of chunk (24, 24)")
	check(Rules.ChunkAt(grid, -0.01, -0.01) == 23 * 48 + 23, "just below the generator is chunk (23, 23)")
	check(Rules.ChunkAt(grid, 0 / 0, 0) == nil, "NaN x is refused")
	check(Rules.ChunkAt(grid, 0, 0 / 0) == nil, "NaN z is refused")
	check(Rules.ChunkAt(grid, math.huge, 0) == nil, "infinity is refused")
	local col, row = Rules.ColRow(grid, 49)
	check(col == 1 and row == 1, "index 49 is (1, 1)")
	check(Rules.IndexOf(grid, 48, 0) == nil and Rules.IndexOf(grid, -1, 0) == nil, "IndexOf clips")
	local cx, cz = Rules.ChunkCenter(grid, 0)
	check(cx == -1504 and cz == -1504, "chunk 0 centre")
	for _, index in { 0, 47, 1000, 2256, 2303 } do
		local x, z = Rules.ChunkCenter(grid, index)
		check(Rules.ChunkAt(grid, x, z) == index, `centre of {index} maps back`)
	end
	check(not Rules.IsValidIndex(grid, 2304) and not Rules.IsValidIndex(grid, -1), "index range")
	check(not Rules.IsValidIndex(grid, 1.5) and not Rules.IsValidIndex(grid, 0 / 0), "fractions and NaN")

	-- 3 x 3 reveal at the border.
	check(#Rules.Neighbourhood(grid, 0) == 4, "a corner has 4 cells")
	check(#Rules.Neighbourhood(grid, 2303) == 4, "the far corner has 4 cells")
	check(#Rules.Neighbourhood(grid, 10) == 6, "an edge has 6 cells")
	check(#Rules.Neighbourhood(grid, 49) == 9, "an inner cell has 9")
	check(#Rules.Neighbourhood(grid, 47) == 4, "the end of row 0 doesn't wrap into row 1")
	for _, index in Rules.Neighbourhood(grid, 48) do
		local c = Rules.ColRow(grid, index)
		check(c <= 1, "the start of row 1 doesn't wrap into the previous row's end")
	end
	check(#Rules.Neighbourhood(grid, -5) == 0, "an invalid centre reveals nothing")

	-- Bitset.
	local bits = Rules.NewBitset(grid)
	check(Rules.CountRevealed(grid, bits) == 0, "empty")
	check(Rules.SetRevealed(grid, bits, 0), "first set is new")
	check(not Rules.SetRevealed(grid, bits, 0), "second set is not")
	check(Rules.SetRevealed(grid, bits, 2303) and Rules.SetRevealed(grid, bits, 777), "set more")
	check(not Rules.SetRevealed(grid, bits, 2304), "out of range is ignored")
	check(Rules.IsRevealed(grid, bits, 777) and not Rules.IsRevealed(grid, bits, 776), "test bits")
	check(Rules.CountRevealed(grid, bits) == 3, "count")
	local decoded = Rules.Decode(grid, Rules.Encode(grid, bits)) :: buffer
	check(decoded ~= nil and Rules.CountRevealed(grid, decoded) == 3, "roundtrip count")
	check(Rules.IsRevealed(grid, decoded, 0) and Rules.IsRevealed(grid, decoded, 2303), "roundtrip bits")
	check(Rules.Decode(grid, buffer.create(10)) == nil, "wrong length refused")
	check(Rules.Decode(grid, "nope") == nil, "not a buffer refused")
	local smallGrid = Rules.BuildGrid(64, 96) :: Rules.Grid -- 4 x 4 = 16 cells, 2 bytes, no spare
	check(smallGrid.byteCount == 2, "small grid bytes")
	local spareGrid = Rules.BuildGrid(64, 160) :: Rules.Grid -- 6 x 6 = 36 cells, 5 bytes, 4 spare bits
	local full = buffer.create(spareGrid.byteCount)
	buffer.fill(full, 0, 0xFF)
	local cleaned = Rules.Decode(spareGrid, full) :: buffer
	check(Rules.CountRevealed(spareGrid, cleaned) == 36, "spare bits are cleared on decode")

	-- Starter chunks: the 48-stud level-1 shield touches only the 4 chunks around the generator.
	local starter = Rules.StarterChunks(grid, 48)
	check(#starter == 4, "4 starter chunks")
	local expected = { [23 * 48 + 23] = true, [23 * 48 + 24] = true, [24 * 48 + 23] = true, [24 * 48 + 24] = true }
	for _, index in starter do
		check(expected[index] == true, `starter chunk {index} is around the generator`)
	end
	check(#Rules.StarterChunks(grid, 64) == 4 + 8, "a 64 radius also touches the 8 edge-adjacent chunks")
	check(#Rules.StarterChunks(grid, 0 / 0) == 0, "NaN radius has no starter")

	-- Render set.
	local empty = Rules.NewBitset(grid)
	local function shellsFit(renderSet: Rules.RenderSet): boolean
		for _, shell in renderSet.shells do
			local minX, minZ, maxX, maxZ = Rules.ShellBounds(grid, shell)
			if maxX - minX > PART_STUDS or maxZ - minZ > PART_STUDS then
				return false
			end
		end
		return true
	end
	local unbounded = Rules.SelectRenderSet(grid, Rules.NewBitset(grid), 3, nil, 1000, 1000)
	check(#unbounded.shells == 1, "without a size cap nothing revealed is one shell")
	check(unbounded.shells[1].col0 == 0 and unbounded.shells[1].row1 == 47, "that shell covers the grid")
	check(not shellsFit(unbounded), "a whole-grid shell is wider than a part may be")
	local none = Rules.SelectRenderSet(grid, empty, 3, nil, 1000, SHELL_CELLS)
	check(#none.blocks == 0 and #none.shells == 4, `nothing revealed is 4 capped shells, got {#none.shells}`)
	check(shellsFit(none), "capped empty-grid shells fit a part")
	local nanSpan = Rules.SelectRenderSet(grid, empty, 3, nil, 1000, 0 / 0)
	check(#nanSpan.shells == grid.count, "a NaN shell cap falls back to one cell per shell")
	local start = Rules.NewBitset(grid)
	for _, index in starter do
		Rules.SetRevealed(grid, start, index)
	end
	local set = Rules.SelectRenderSet(grid, start, 3, nil, 1000, SHELL_CELLS)
	-- A 2 x 2 revealed square dilated by 3 is 8 x 8 = 64 cells, minus the 4 revealed.
	check(#set.blocks == 60, `60 ring blocks, got {#set.blocks}`)
	check(#set.shells == 6, `six capped shells around one blob, got {#set.shells}`)
	check(shellsFit(set), "starter-only shells fit a part")
	check(#Rules.SelectRenderSet(grid, start, 3, nil, 1000, 1000).shells == 4, "four uncapped shells around one blob")
	-- Every cell is covered exactly once by revealed, blocks or shells.
	local function coverage(bitsToCheck: buffer, renderSet: Rules.RenderSet): boolean
		local seen = table.create(grid.count, 0)
		for index = 0, grid.count - 1 do
			if Rules.IsRevealed(grid, bitsToCheck, index) then
				seen[index + 1] += 1
			end
		end
		for _, index in renderSet.blocks do
			seen[index + 1] += 1
		end
		for _, shell in renderSet.shells do
			for r = shell.row0, shell.row1 do
				for c = shell.col0, shell.col1 do
					seen[r * grid.cellsPerSide + c + 1] += 1
				end
			end
		end
		for index = 1, grid.count do
			if seen[index] ~= 1 then
				return false
			end
		end
		return true
	end
	check(coverage(start, set), "starter set covers every cell once")
	local capped = Rules.SelectRenderSet(grid, start, 3, 24 * 48 + 24, 20, SHELL_CELLS)
	check(#capped.blocks == 20, "the cap holds")
	check(coverage(start, capped), "overflow goes into shells")
	check(shellsFit(capped), "overflow shells fit a part")
	local focusCol, focusRow = 24, 24
	for _, index in capped.blocks do
		local c, r = Rules.ColRow(grid, index)
		check(math.max(math.abs(c - focusCol), math.abs(r - focusRow)) <= 2, "capped blocks are nearest the focus")
	end
	-- A revealed corner: the ring clips at the border.
	local corner = Rules.NewBitset(grid)
	Rules.SetRevealed(grid, corner, 0)
	local cornerSet = Rules.SelectRenderSet(grid, corner, 3, nil, 1000, SHELL_CELLS)
	check(#cornerSet.blocks == 15, "a corner ring is 4 x 4 minus 1")
	check(coverage(corner, cornerSet), "corner coverage")
	check(shellsFit(cornerSet), "corner shells fit a part")
	local zeroRings = Rules.SelectRenderSet(grid, start, 0, nil, 1000, SHELL_CELLS)
	check(#zeroRings.blocks == 0 and coverage(start, zeroRings), "zero rings is shells only")
	check(shellsFit(zeroRings), "zero-ring shells fit a part")
	local nanRings = Rules.SelectRenderSet(grid, start, 0 / 0, nil, 0 / 0, SHELL_CELLS)
	check(#nanRings.blocks == 0 and coverage(start, nanRings), "NaN rings and cap are safe")
	-- Everything revealed: nothing to draw.
	local all = Rules.NewBitset(grid)
	buffer.fill(all, 0, 0xFF)
	local allSet = Rules.SelectRenderSet(grid, all, 3, nil, 1000, SHELL_CELLS)
	check(#allSet.blocks == 0 and #allSet.shells == 0, "fully revealed draws nothing")
	local minX, minZ, maxX, maxZ = Rules.ShellBounds(grid, { col0 = 0, row0 = 0, col1 = 47, row1 = 47 })
	check(minX == -1536 and minZ == -1536 and maxX == 1536 and maxZ == 1536, "shell bounds")

	return { casesTested = cases }
end

-- The block count for a fully explored exploration circle: every chunk whose centre is inside
-- the level-5 radius revealed, three render rings, no cap. Used for the worst-case report.
function Tests.FullCircleBlockCount(): (number, number)
	local grid = Rules.BuildGrid(64, 1536) :: Rules.Grid
	local bits = Rules.NewBitset(grid)
	for index = 0, grid.count - 1 do
		local x, z = Rules.ChunkCenter(grid, index)
		if x * x + z * z <= 1536 * 1536 then
			Rules.SetRevealed(grid, bits, index)
		end
	end
	local set = Rules.SelectRenderSet(grid, bits, 3, nil, grid.count, SHELL_CELLS)
	return #set.blocks, #set.shells
end

return Tests
