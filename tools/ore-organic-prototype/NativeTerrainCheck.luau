--!strict
-- Disposable Studio Edit QA. Keep WriteFixture, Measure, and Cleanup in
-- separate tool calls so native Terrain collision has time to become queryable.
-- The region must be entirely empty before this helper owns it.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PLACE_ID = 114300851838412
local MARKER_NAME = "OrganicOreTerrainCheck"
local MARKER_VERSION = "OrganicOreTerrainCheck/v3"
local RESOLUTION = 4
local CELL_X, CELL_Y, CELL_Z = 16, 12, 16
local MINIMUM = Vector3.new(4096, 0, 4096)
local SIZE = Vector3.new(CELL_X * RESOLUTION, CELL_Y * RESOLUTION, CELL_Z * RESOLUTION)
local REGION = Region3.new(MINIMUM, MINIMUM + SIZE)
local CENTER = MINIMUM + Vector3.new(SIZE.X / 2, 0, SIZE.Z / 2)
local WRITE_QUANTIZATION_TOLERANCE = 1 / 256 + 1e-6
local EXACT_VOXEL_TOLERANCE = 1e-6

local NativeTerrainCheck = {}

local function assertEdit()
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Run in Studio Edit")
	assert(game.PlaceId == PLACE_ID, "Wrong Studio place")
end

local function heightFor(fieldName: string, x: number, z: number): number
	if fieldName == "Flat" then
		return 20
	elseif fieldName == "Slope" then
		return 20 + 0.22 * x + 0.12 * z
	elseif fieldName == "Uneven" then
		return 20 + 0.12 * x + 0.55 * math.sin(x * 0.7 + 0.2) * math.cos(z * 0.55)
	end
	error(`Unknown terrain fixture {fieldName}`, 2)
end

local function makeVoxels(fieldName: string?): ({ { { Enum.Material } } }, { { { number } } })
	local materials: { { { Enum.Material } } } = {}
	local occupancy: { { { number } } } = {}
	for x = 1, CELL_X do
		materials[x], occupancy[x] = {}, {}
		for y = 1, CELL_Y do
			materials[x][y], occupancy[x][y] = {}, {}
			for z = 1, CELL_Z do
				local filled = 0
				if fieldName ~= nil then
					local height =
						heightFor(fieldName, (x - 0.5) * RESOLUTION - SIZE.X / 2, (z - 0.5) * RESOLUTION - SIZE.Z / 2)
					filled = math.clamp((height - (y - 1) * RESOLUTION) / RESOLUTION, 0, 1)
				end
				materials[x][y][z] = if filled > 0 then Enum.Material.Rock else Enum.Material.Air
				occupancy[x][y][z] = filled
			end
		end
	end
	return materials, occupancy
end

local function voxelsMatch(
	expectedMaterials: { { { Enum.Material } } },
	expectedOccupancy: { { { number } } },
	tolerance: number
): boolean
	local actualMaterials, actualOccupancy = Workspace.Terrain:ReadVoxels(REGION, RESOLUTION)
	for x = 1, CELL_X do
		for y = 1, CELL_Y do
			for z = 1, CELL_Z do
				if
					actualMaterials[x][y][z] ~= expectedMaterials[x][y][z]
					or math.abs(actualOccupancy[x][y][z] - expectedOccupancy[x][y][z]) > tolerance
				then
					return false
				end
			end
		end
	end
	return true
end

local function currentVoxelFingerprint(): string
	local materials, occupancy = Workspace.Terrain:ReadVoxels(REGION, RESOLUTION)
	local firstHash, secondHash, filledCells, index = 0, 0, 0, 0
	for x = 1, CELL_X do
		for y = 1, CELL_Y do
			for z = 1, CELL_Z do
				index += 1
				local material = materials[x][y][z]
				local fraction = occupancy[x][y][z]
				local occupancyByte = math.round(fraction * 256)
				assert(
					occupancyByte >= 0
						and occupancyByte <= 256
						and math.abs(fraction - occupancyByte / 256) <= EXACT_VOXEL_TOLERANCE,
					"Terrain returned a non-quantized occupancy"
				)
				if material ~= Enum.Material.Air or occupancyByte ~= 0 then
					filledCells += 1
				end
				local value = material.Value * 257 + occupancyByte + index
				firstHash = (firstHash * 131 + value) % 2147483647
				secondHash = (secondHash * 65599 + value) % 2147483629
			end
		end
	end
	return `{firstHash}:{secondHash}:{filledCells}`
end

local function assertFixtureUnchanged(marker: Folder)
	local stored = marker:GetAttribute("VoxelFingerprint")
	assert(type(stored) == "string" and stored ~= "", "Terrain fixture fingerprint is missing")
	assert(currentVoxelFingerprint() == stored, "Terrain fixture changed after WriteFixture")
end

local function ownedMarker(expectedField: string?): Folder
	local marker = Workspace:FindFirstChild(MARKER_NAME)
	assert(marker ~= nil and marker:IsA("Folder"), "Owned terrain fixture marker is missing")
	assert(marker:GetAttribute("ToolVersion") == MARKER_VERSION, "Terrain fixture marker version differs")
	assert(marker:GetAttribute("PlaceId") == PLACE_ID, "Terrain fixture marker place differs")
	assert(marker:GetAttribute("RegionMinimum") == MINIMUM, "Terrain fixture marker region differs")
	assert(marker:GetAttribute("RegionSize") == SIZE, "Terrain fixture marker size differs")
	assert(marker:GetAttribute("Resolution") == RESOLUTION, "Terrain fixture marker resolution differs")
	local fieldName = marker:GetAttribute("FieldName")
	assert(type(fieldName) == "string", "Terrain fixture marker has no field")
	assert(type(marker:GetAttribute("VoxelFingerprint")) == "string", "Terrain fixture marker lacks a fingerprint")
	if expectedField ~= nil then
		assert(fieldName == expectedField, "Terrain fixture field differs")
	end
	return marker :: Folder
end

function NativeTerrainCheck.WriteFixture(fieldName: string): { field: string, voxels: number }
	assertEdit()
	-- Validate the name before creating any marker or writing Terrain.
	heightFor(fieldName, 0, 0)
	assert(Workspace:FindFirstChild(MARKER_NAME) == nil, "Terrain fixture marker already exists; clean up first")
	local emptyMaterials, emptyOccupancy = makeVoxels(nil)
	assert(voxelsMatch(emptyMaterials, emptyOccupancy, 0), "Reserved Terrain region is occupied; refusing overwrite")

	local marker = Instance.new("Folder")
	marker.Name = MARKER_NAME
	marker:SetAttribute("ToolVersion", MARKER_VERSION)
	marker:SetAttribute("PlaceId", PLACE_ID)
	marker:SetAttribute("RegionMinimum", MINIMUM)
	marker:SetAttribute("RegionSize", SIZE)
	marker:SetAttribute("Resolution", RESOLUTION)
	marker:SetAttribute("FieldName", fieldName)
	marker.Parent = Workspace

	local materials, occupancy = makeVoxels(fieldName)
	local ok, failure = pcall(function()
		Workspace.Terrain:WriteVoxels(REGION, RESOLUTION, materials, occupancy)
		assert(
			voxelsMatch(materials, occupancy, WRITE_QUANTIZATION_TOLERANCE),
			"Written terrain fixture failed quantized voxel verification"
		)
		marker:SetAttribute("VoxelFingerprint", currentVoxelFingerprint())
	end)
	if not ok then
		local cleared = pcall(function()
			Workspace.Terrain:WriteVoxels(REGION, RESOLUTION, emptyMaterials, emptyOccupancy)
			assert(voxelsMatch(emptyMaterials, emptyOccupancy, 0), "Terrain rollback verification failed")
		end)
		if cleared then
			marker:Destroy()
		end
		error(
			`Terrain fixture write failed: {tostring(failure)}; rollback {if cleared
				then "verified"
				else "failed, marker retained"}`,
			2
		)
	end
	return { field = fieldName, voxels = CELL_X * CELL_Y * CELL_Z }
end

function NativeTerrainCheck.Measure(solver: any, manifest: any, cfg: any, fieldName: string): any
	assertEdit()
	local marker = ownedMarker(fieldName)
	assertFixtureUnchanged(marker)
	assert(type(manifest) == "table" and type(manifest.templates) == "table", "Missing prototype manifest.templates")
	assert(#manifest.templates == 9, "Expected exactly nine ore-stage prototypes")

	local terrain = Workspace.Terrain
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	local function sample(x: number, z: number): (number?, Vector3?)
		local hit = Workspace:Raycast(Vector3.new(x, SIZE.Y, z), Vector3.new(0, -SIZE.Y, 0), params)
		return if hit then hit.Position.Y else nil, if hit then hit.Normal else nil
	end
	local results: { any } = {}
	for _, entry in manifest.templates do
		local ring: { Vector3 } = {}
		for _, point in entry.contactRingLocal do
			table.insert(ring, Vector3.new(point[1], point[2], point[3]))
		end
		local limits = {
			maxTiltDegrees = cfg.maxTiltDegrees,
			maxSurfaceSlopeDegrees = cfg.maxSurfaceSlopeDegrees,
			maxSinkStuds = math.min(cfg.maximumSinkStuds, entry.abovegroundTopStuds * cfg.maxSinkHeightRatio),
			minExposedHeightStuds = entry.abovegroundTopStuds * cfg.minExposedHeightRatio,
			contactToleranceStuds = cfg.contactToleranceStuds,
		}
		local yawFrame = CFrame.new(CENTER) * CFrame.Angles(0, cfg.testYawRadians, 0)
		local result = solver.Solve(sample, yawFrame, ring, entry.abovegroundTopStuds, limits)
		local row = {
			field = fieldName,
			template = entry.templateName,
			supported = result.supported,
			reason = result.reason,
		}
		if result.supported then
			local worstGap = -math.huge
			for _, point in ring do
				local worldPoint = result.anchor:PointToWorldSpace(point)
				local height = assert(sample(worldPoint.X, worldPoint.Z))
				worstGap = math.max(worstGap, worldPoint.Y - height)
			end
			assert(worstGap <= limits.contactToleranceStuds, "Native Terrain contact gap")
			row.maxMeasuredGapStuds = worstGap
			row.sinkStuds = result.sinkStuds
			row.exposedHeightStuds = result.exposedHeightStuds
			row.samples = #ring
		elseif fieldName == "Flat" then
			error("Flat prototype rejected: " .. tostring(entry.templateName) .. " " .. tostring(result.reason))
		end
		table.insert(results, row)
	end
	return { field = fieldName, cases = #results, rows = results }
end

function NativeTerrainCheck.Cleanup(): { clearedVoxels: number }
	assertEdit()
	local marker = ownedMarker(nil)
	assertFixtureUnchanged(marker)
	local emptyMaterials, emptyOccupancy = makeVoxels(nil)
	Workspace.Terrain:WriteVoxels(REGION, RESOLUTION, emptyMaterials, emptyOccupancy)
	assert(voxelsMatch(emptyMaterials, emptyOccupancy, 0), "Terrain cleanup verification failed; marker retained")
	marker:Destroy()
	return { clearedVoxels = CELL_X * CELL_Y * CELL_Z }
end

return NativeTerrainCheck
