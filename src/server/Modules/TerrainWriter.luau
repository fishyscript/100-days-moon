--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)

type WorldManifest = Types.WorldManifest
type Sampler = TerrainHeightmap.Sampler

export type WriteStats = {
	region: Region3,
	totalSeconds: number,
	slowestChunkSeconds: number,
	chunkCount: number,
}

type Chunk = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	distanceSquared: number,
}

local TerrainWriter = {}

local TERRAIN_CONFIG = GameConfig.MAP_GENERATION.TERRAIN
local RESOLUTION = TERRAIN_CONFIG.VOXEL_RESOLUTION_STUDS
local CHUNK_SIZE = TERRAIN_CONFIG.CHUNK_SIZE_STUDS

local function alignDown(value: number): number
	return math.floor(value / RESOLUTION) * RESOLUTION
end

local function alignUp(value: number): number
	return math.ceil(value / RESOLUTION) * RESOLUTION
end

function TerrainWriter.GetOwnedRegion(center: Vector2): Region3
	local playableRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS)
	local halfWidth = playableRadius + TERRAIN_CONFIG.BACKING_MARGIN_STUDS
	local minimum = Vector3.new(
		alignDown(center.X - halfWidth),
		alignDown(TERRAIN_CONFIG.BOTTOM_Y),
		alignDown(center.Y - halfWidth)
	)
	local maximum =
		Vector3.new(alignUp(center.X + halfWidth), alignUp(TERRAIN_CONFIG.TOP_Y), alignUp(center.Y + halfWidth))
	return Region3.new(minimum, maximum)
end

local function getChunks(region: Region3, center: Vector2): { Chunk }
	local minimum = region.CFrame.Position - region.Size * 0.5
	local maximum = region.CFrame.Position + region.Size * 0.5
	local chunks: { Chunk } = {}
	local minX = minimum.X
	while minX < maximum.X do
		local maxX = math.min(minX + CHUNK_SIZE, maximum.X)
		local minZ = minimum.Z
		while minZ < maximum.Z do
			local maxZ = math.min(minZ + CHUNK_SIZE, maximum.Z)
			local chunkCenter = Vector2.new((minX + maxX) * 0.5, (minZ + maxZ) * 0.5)
			local delta = chunkCenter - center
			table.insert(chunks, {
				minX = minX,
				maxX = maxX,
				minZ = minZ,
				maxZ = maxZ,
				distanceSquared = delta:Dot(delta),
			})
			minZ = maxZ
		end
		minX = maxX
	end
	table.sort(chunks, function(a, b)
		if a.distanceSquared == b.distanceSquared then
			if a.minX == b.minX then
				return a.minZ < b.minZ
			end
			return a.minX < b.minX
		end
		return a.distanceSquared < b.distanceSquared
	end)
	return chunks
end

local function buildVoxelArrays(
	chunk: Chunk,
	bottomY: number,
	topY: number,
	sampler: Sampler
): ({ { { Enum.Material } } }, { { { number } } })
	local xCount = math.round((chunk.maxX - chunk.minX) / RESOLUTION)
	local yCount = math.round((topY - bottomY) / RESOLUTION)
	local zCount = math.round((chunk.maxZ - chunk.minZ) / RESOLUTION)
	local materials: { { { Enum.Material } } } = table.create(xCount)
	local occupancies: { { { number } } } = table.create(xCount)
	local surfaceHeights: { { number? } } = table.create(xCount)
	local surfaceMaterials: { { Enum.Material } } = table.create(xCount)
	for xIndex = 1, xCount do
		local worldX = chunk.minX + (xIndex - 0.5) * RESOLUTION
		local heights: { number? } = table.create(zCount)
		local columnMaterials: { Enum.Material } = table.create(zCount)
		surfaceHeights[xIndex] = heights
		surfaceMaterials[xIndex] = columnMaterials
		for zIndex = 1, zCount do
			local worldZ = chunk.minZ + (zIndex - 0.5) * RESOLUTION
			local surfaceHeight = sampler:GetSurfaceHeight(worldX, worldZ)
			heights[zIndex] = surfaceHeight
			columnMaterials[zIndex] = if surfaceHeight == nil
				then Enum.Material.Air
				else sampler:GetMaterial(worldX, worldZ)
		end
	end
	for xIndex = 1, xCount do
		local materialColumns: { { Enum.Material } } = table.create(yCount)
		local occupancyColumns: { { number } } = table.create(yCount)
		materials[xIndex] = materialColumns
		occupancies[xIndex] = occupancyColumns
		local heights = surfaceHeights[xIndex]
		local columnMaterials = surfaceMaterials[xIndex]
		for yIndex = 1, yCount do
			local cellBottom = bottomY + (yIndex - 1) * RESOLUTION
			local materialRow: { Enum.Material } = table.create(zCount)
			local occupancyRow: { number } = table.create(zCount)
			materialColumns[yIndex] = materialRow
			occupancyColumns[yIndex] = occupancyRow
			for zIndex = 1, zCount do
				local surfaceHeight = heights[zIndex]
				local occupancy = if surfaceHeight == nil
					then 0
					else math.clamp(
						(surfaceHeight - TERRAIN_CONFIG.VOXEL_SURFACE_OFFSET_STUDS - cellBottom) / RESOLUTION,
						0,
						1
					)
				occupancyRow[zIndex] = occupancy
				materialRow[zIndex] = if occupancy > 0 then columnMaterials[zIndex] else Enum.Material.Air
			end
		end
	end
	return materials, occupancies
end

function TerrainWriter.Write(manifest: WorldManifest, sampler: Sampler): WriteStats
	if CHUNK_SIZE % RESOLUTION ~= 0 then
		error("[TerrainWriter] Chunk size must be divisible by voxel resolution", 2)
	end
	local region = TerrainWriter.GetOwnedRegion(manifest.center)
	local minimum = region.CFrame.Position - region.Size * 0.5
	local maximum = region.CFrame.Position + region.Size * 0.5
	local chunks = getChunks(region, manifest.center)
	local startedAt = os.clock()
	local slowestChunk = 0
	for index, chunk in chunks do
		local chunkStartedAt = os.clock()
		local materials, occupancies = buildVoxelArrays(chunk, minimum.Y, maximum.Y, sampler)
		local chunkRegion =
			Region3.new(Vector3.new(chunk.minX, minimum.Y, chunk.minZ), Vector3.new(chunk.maxX, maximum.Y, chunk.maxZ))
		Workspace.Terrain:WriteVoxels(chunkRegion, RESOLUTION, materials, occupancies)
		slowestChunk = math.max(slowestChunk, os.clock() - chunkStartedAt)
		if index % TERRAIN_CONFIG.CHUNKS_PER_YIELD == 0 then
			task.wait()
		end
	end
	return {
		region = region,
		totalSeconds = os.clock() - startedAt,
		slowestChunkSeconds = slowestChunk,
		chunkCount = #chunks,
	}
end

function TerrainWriter.ClearOwnedRegion(center: Vector2)
	Workspace.Terrain:FillRegion(TerrainWriter.GetOwnedRegion(center), RESOLUTION, Enum.Material.Air)
end

return table.freeze(TerrainWriter)
