--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MaterialService = game:GetService("MaterialService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)
local TerrainHeightmap = require(script.Parent.TerrainHeightmap)

type RaidRoute = Types.RaidRoute
type WorldManifest = Types.WorldManifest
type Sampler = TerrainHeightmap.Sampler

export type WriteStats = {
	region: Region3,
	stage: string,
	totalSeconds: number,
	heightCalculationSeconds: number,
	terrainWriteSeconds: number,
	slowestChunkSeconds: number,
	chunkCount: number,
}

export type ChunkPlan = {
	region: Region3,
	center: Vector2,
	minimumY: number,
	maximumY: number,
	chunks: { Chunk },
	writtenByKey: { [string]: boolean },
}

export type Chunk = {
	key: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minimumDistance: number,
	maximumDistance: number,
	priority: number,
	revealLevel: number,
}

type MaterialPaletteEntry = {
	material: Enum.Material,
	color: Color3,
	variantName: string,
}

export type MaterialPaletteSnapshot = { MaterialPaletteEntry }

local TerrainWriter = {}

local MAP = GameConfig.MAP_GENERATION
local TERRAIN_CONFIG = MAP.TERRAIN
local PROGRESSIVE = MAP.PROGRESSIVE
local RESOLUTION = TERRAIN_CONFIG.VOXEL_RESOLUTION_STUDS
local CHUNK_SIZE = TERRAIN_CONFIG.CHUNK_SIZE_STUDS
local EPSILON = 1e-6

local function alignDown(value: number): number
	return math.floor(value / RESOLUTION) * RESOLUTION
end

local function alignUp(value: number): number
	return math.ceil(value / RESOLUTION) * RESOLUTION
end

function TerrainWriter.ApplyMaterialPalette()
	for _, entry in TERRAIN_CONFIG.MATERIAL_PALETTE do
		local variant = MaterialService:FindFirstChild(entry.variantName)
		assert(
			variant ~= nil and variant:IsA("MaterialVariant") and variant.BaseMaterial == entry.material,
			`[TerrainWriter] Missing matching MaterialVariant {entry.variantName}`
		)
	end
	for _, entry in TERRAIN_CONFIG.MATERIAL_PALETTE do
		MaterialService:SetBaseMaterialOverride(entry.material, entry.variantName)
		Workspace.Terrain:SetMaterialColor(entry.material, entry.color)
	end
end

function TerrainWriter.CaptureMaterialPalette(): MaterialPaletteSnapshot
	local snapshot: MaterialPaletteSnapshot = {}
	for _, entry in TERRAIN_CONFIG.MATERIAL_PALETTE do
		table.insert(snapshot, {
			material = entry.material,
			color = Workspace.Terrain:GetMaterialColor(entry.material),
			variantName = MaterialService:GetBaseMaterialOverride(entry.material),
		})
	end
	return snapshot
end

function TerrainWriter.RestoreMaterialPalette(snapshot: MaterialPaletteSnapshot)
	for _, entry in snapshot do
		MaterialService:SetBaseMaterialOverride(entry.material, entry.variantName)
		Workspace.Terrain:SetMaterialColor(entry.material, entry.color)
	end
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

local function distanceToSegment(point: Vector2, first: Vector2, second: Vector2): number
	local segment = second - first
	local lengthSquared = segment:Dot(segment)
	if lengthSquared <= EPSILON then
		return (point - first).Magnitude
	end
	local progress = math.clamp((point - first):Dot(segment) / lengthSquared, 0, 1)
	return (point - (first + segment * progress)).Magnitude
end

local function intersectsRoute(chunkCenter: Vector2, halfDiagonal: number, routes: { RaidRoute }): boolean
	for _, route in routes do
		local clearance = halfDiagonal + route.widthStuds * 0.5 + MAP.PLACEMENT.RAID_CORRIDOR_SHOULDER_STUDS
		for index = 1, #route.points - 1 do
			local first = route.points[index]
			local second = route.points[index + 1]
			if
				distanceToSegment(chunkCenter, Vector2.new(first.x, first.z), Vector2.new(second.x, second.z))
				<= clearance
			then
				return true
			end
		end
	end
	return false
end

local function getRevealLevel(distance: number): number
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		if distance <= WorldGeometry.GetRevealRadius(level) then
			return level
		end
	end
	return #GameConfig.GENERATOR.LEVELS + 1
end

local function getChunks(region: Region3, manifest: WorldManifest): { Chunk }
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
			local halfSize = Vector2.new((maxX - minX) * 0.5, (maxZ - minZ) * 0.5)
			local centerDelta = chunkCenter - manifest.center
			local minimumDelta = Vector2.new(
				math.max(math.abs(centerDelta.X) - halfSize.X, 0),
				math.max(math.abs(centerDelta.Y) - halfSize.Y, 0)
			)
			local minimumDistance = minimumDelta.Magnitude
			local maximumDistance = 0
			for _, corner in
				{
					Vector2.new(minX, minZ),
					Vector2.new(minX, maxZ),
					Vector2.new(maxX, minZ),
					Vector2.new(maxX, maxZ),
				}
			do
				maximumDistance = math.max(maximumDistance, (corner - manifest.center).Magnitude)
			end
			local revealLevel = getRevealLevel(minimumDistance)
			local priority: number
			if
				minimumDistance
				<= TERRAIN_CONFIG.CENTRAL_RESERVE_RADIUS_STUDS + TERRAIN_CONFIG.CENTRAL_BLEND_WIDTH_STUDS
			then
				priority = 0
			elseif intersectsRoute(chunkCenter, halfSize.Magnitude, manifest.raidRoutes) then
				priority = 1
			elseif minimumDistance <= WorldGeometry.GetRevealRadius(1) then
				priority = 2
			elseif minimumDistance <= PROGRESSIVE.PLAYABLE_RADIUS_STUDS then
				priority = 3
			else
				priority = 3 + revealLevel
			end
			table.insert(chunks, {
				key = `{minX}:{minZ}`,
				minX = minX,
				maxX = maxX,
				minZ = minZ,
				maxZ = maxZ,
				minimumDistance = minimumDistance,
				maximumDistance = maximumDistance,
				priority = priority,
				revealLevel = revealLevel,
			})
			minZ = maxZ
		end
		minX = maxX
	end
	table.sort(chunks, function(a, b)
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		if a.minimumDistance ~= b.minimumDistance then
			return a.minimumDistance < b.minimumDistance
		end
		if a.minX ~= b.minX then
			return a.minX < b.minX
		end
		return a.minZ < b.minZ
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

local function emptyStats(region: Region3, stage: string): WriteStats
	return {
		region = region,
		stage = stage,
		totalSeconds = 0,
		heightCalculationSeconds = 0,
		terrainWriteSeconds = 0,
		slowestChunkSeconds = 0,
		chunkCount = 0,
	}
end

local function writeMatching(
	plan: ChunkPlan,
	sampler: Sampler,
	stage: string,
	predicate: (Chunk) -> boolean,
	chunksPerYield: number
): WriteStats
	local stats = emptyStats(plan.region, stage)
	local startedAt = os.clock()
	for _, chunk in plan.chunks do
		if not plan.writtenByKey[chunk.key] and predicate(chunk) then
			local chunkStartedAt = os.clock()
			local heightStartedAt = os.clock()
			local materials, occupancies = buildVoxelArrays(chunk, plan.minimumY, plan.maximumY, sampler)
			stats.heightCalculationSeconds += os.clock() - heightStartedAt
			local writeStartedAt = os.clock()
			local chunkRegion = Region3.new(
				Vector3.new(chunk.minX, plan.minimumY, chunk.minZ),
				Vector3.new(chunk.maxX, plan.maximumY, chunk.maxZ)
			)
			Workspace.Terrain:WriteVoxels(chunkRegion, RESOLUTION, materials, occupancies)
			stats.terrainWriteSeconds += os.clock() - writeStartedAt
			stats.slowestChunkSeconds = math.max(stats.slowestChunkSeconds, os.clock() - chunkStartedAt)
			stats.chunkCount += 1
			plan.writtenByKey[chunk.key] = true
			if stats.chunkCount % chunksPerYield == 0 then
				task.wait()
			end
		end
	end
	stats.totalSeconds = os.clock() - startedAt
	return stats
end

function TerrainWriter.CreatePlan(manifest: WorldManifest): ChunkPlan
	if CHUNK_SIZE % RESOLUTION ~= 0 then
		error("[TerrainWriter] Chunk size must be divisible by voxel resolution", 2)
	end
	local region = TerrainWriter.GetOwnedRegion(manifest.center)
	local minimum = region.CFrame.Position - region.Size * 0.5
	local maximum = region.CFrame.Position + region.Size * 0.5
	return {
		region = region,
		center = manifest.center,
		minimumY = minimum.Y,
		maximumY = maximum.Y,
		chunks = getChunks(region, manifest),
		writtenByKey = {},
	}
end

function TerrainWriter.WritePlayable(plan: ChunkPlan, sampler: Sampler): WriteStats
	return writeMatching(plan, sampler, "Playable", function(chunk)
		return chunk.minimumDistance <= PROGRESSIVE.PLAYABLE_RADIUS_STUDS
	end, TERRAIN_CONFIG.CHUNKS_PER_YIELD)
end

function TerrainWriter.WriteThroughRevealLevel(plan: ChunkPlan, sampler: Sampler, revealLevel: number): WriteStats
	local radius = WorldGeometry.GetRevealRadius(revealLevel)
	return writeMatching(plan, sampler, `RevealLevel{revealLevel}`, function(chunk)
		return chunk.minimumDistance <= radius
	end, PROGRESSIVE.OUTER_CHUNKS_PER_YIELD)
end

function TerrainWriter.WriteRemaining(plan: ChunkPlan, sampler: Sampler): WriteStats
	return writeMatching(plan, sampler, "Remaining", function(_chunk)
		return true
	end, PROGRESSIVE.OUTER_CHUNKS_PER_YIELD)
end

function TerrainWriter.CombineStats(region: Region3, stage: string, stages: { WriteStats }): WriteStats
	local combined = emptyStats(region, stage)
	for _, stats in stages do
		combined.totalSeconds += stats.totalSeconds
		combined.heightCalculationSeconds += stats.heightCalculationSeconds
		combined.terrainWriteSeconds += stats.terrainWriteSeconds
		combined.slowestChunkSeconds = math.max(combined.slowestChunkSeconds, stats.slowestChunkSeconds)
		combined.chunkCount += stats.chunkCount
	end
	return combined
end

function TerrainWriter.GetWrittenChunkCount(plan: ChunkPlan): number
	local count = 0
	for _ in plan.writtenByKey do
		count += 1
	end
	return count
end

function TerrainWriter.IsComplete(plan: ChunkPlan): boolean
	return TerrainWriter.GetWrittenChunkCount(plan) == #plan.chunks
end

function TerrainWriter.Write(manifest: WorldManifest, sampler: Sampler): WriteStats
	local plan = TerrainWriter.CreatePlan(manifest)
	return TerrainWriter.WriteRemaining(plan, sampler)
end

function TerrainWriter.ClearOwnedRegion(center: Vector2)
	Workspace.Terrain:FillRegion(TerrainWriter.GetOwnedRegion(center), RESOLUTION, Enum.Material.Air)
end

return table.freeze(TerrainWriter)
