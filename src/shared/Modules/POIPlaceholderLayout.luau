--!strict

-- A code-built POI placeholder as data (ExplorationPhase2Config.Placeholder): part frames,
-- sockets, the POI asset metadata POIAssetRegistry would read from the built Model, and the checks
-- the placeholder must pass. POIPlaceholderModelFactory turns it into Instances; the offline sweep
-- and the tests use it directly. Frames are relative to the PlacementRoot (front -Z, +Y up). The
-- Crashed Probe keeps its own CrashedProbeLayout.

local CacheCatalog = require(script.Parent.Parent.Config.CacheCatalog)
local Config = require(script.Parent.Parent.Config.ExplorationPhase2Config)
local MapGenerationConfig = require(script.Parent.Parent.Config.MapGenerationConfig)

export type Placeholder = Config.Placeholder
export type PartSpec = Config.PartSpec
export type SocketSpec = Config.SocketSpec
export type Metadata = {
	poiId: string,
	variantId: string,
	assetName: string,
	footprintSize: Vector2,
	footprintRadius: number,
	socketNamesByFolder: { [string]: { string } },
	socketLocalCFramesByFolder: { [string]: { [string]: CFrame } },
}
-- A box in the PlacementRoot's frame: ground-plane centre, unit axes and half sizes, plus a height
-- range.
export type Box = {
	x: number,
	z: number,
	axisX: Vector2,
	axisZ: Vector2,
	halfX: number,
	halfZ: number,
	minimumY: number,
	maximumY: number,
}

local ASSETS = MapGenerationConfig.ASSETS
local APRON_STUDS = MapGenerationConfig.TERRAIN.POI_PAD_BLEND_STUDS
local SHAPES = { Block = true, Cylinder = true, Ball = true, Wedge = true }
-- A collider whose top is this close to the keep-out's floor (or whose underside is this close to
-- its ceiling) only touches it.
local KEEP_OUT_TOUCH_TOLERANCE_STUDS = 0.01

local POIPlaceholderLayout = {}

local function angles(rotationDegrees: { number }?): CFrame
	local rotation = rotationDegrees or { 0, 0, 0 }
	return CFrame.Angles(math.rad(rotation[1]), math.rad(rotation[2]), math.rad(rotation[3]))
end

function POIPlaceholderLayout.GetFootprintSize(placeholder: Placeholder): Vector2
	return Vector2.new(placeholder.FOOTPRINT_SIZE[1], placeholder.FOOTPRINT_SIZE[2])
end

function POIPlaceholderLayout.GetAssetName(poiId: string, placeholder: Placeholder): string
	return `{poiId}_{placeholder.VARIANT_ID}`
end

-- The part's CFrame relative to the PlacementRoot.
function POIPlaceholderLayout.GetPartCFrame(spec: PartSpec): CFrame
	return CFrame.new(spec.position[1], spec.position[2], spec.position[3]) * angles(spec.rotationDegrees)
end

function POIPlaceholderLayout.GetSocketCFrame(position: { number }, yawDegrees: number): CFrame
	return CFrame.new(position[1], position[2], position[3]) * CFrame.Angles(0, math.rad(yawDegrees), 0)
end

-- The eight corners of a part's box (a Ball, Cylinder or Wedge is checked as its box, so the
-- bounds are conservative), relative to the PlacementRoot.
function POIPlaceholderLayout.GetCorners(spec: PartSpec): { Vector3 }
	local cframe = POIPlaceholderLayout.GetPartCFrame(spec)
	local corners: { Vector3 } = {}
	for _, xSign in { -1, 1 } do
		for _, ySign in { -1, 1 } do
			for _, zSign in { -1, 1 } do
				table.insert(
					corners,
					cframe
						* Vector3.new(
							spec.size[1] * 0.5 * xSign,
							spec.size[2] * 0.5 * ySign,
							spec.size[3] * 0.5 * zSign
						)
				)
			end
		end
	end
	return corners
end

-- The same metadata POIAssetRegistry derives from a validated Model: footprint and the standard
-- socket folders (optional folders such as GameplaySockets are bounds-checked but not published).
function POIPlaceholderLayout.GetAssetMetadata(poiId: string, placeholder: Placeholder): Metadata
	local footprintSize = POIPlaceholderLayout.GetFootprintSize(placeholder)
	local socketNamesByFolder: { [string]: { string } } = {}
	local socketLocalCFramesByFolder: { [string]: { [string]: CFrame } } = {}
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		local names: { string } = {}
		local cframes: { [string]: CFrame } = {}
		local list: { Config.SocketSpec } = placeholder.SOCKETS[folderName] or {}
		for _, socket in list do
			table.insert(names, socket.name)
			cframes[socket.name] = POIPlaceholderLayout.GetSocketCFrame(socket.position, socket.yawDegrees)
		end
		table.sort(names)
		socketNamesByFolder[folderName] = names
		socketLocalCFramesByFolder[folderName] = cframes
	end
	return {
		poiId = poiId,
		variantId = placeholder.VARIANT_ID,
		assetName = POIPlaceholderLayout.GetAssetName(poiId, placeholder),
		footprintSize = footprintSize,
		footprintRadius = footprintSize.Magnitude * 0.5,
		socketNamesByFolder = socketNamesByFolder,
		socketLocalCFramesByFolder = socketLocalCFramesByFolder,
	}
end

-- Where a vertical line at (x, z) runs through a part's box: the lowest and highest Y inside it, or
-- nil when it misses. A Ball, Cylinder or Wedge is taken as its box, as everywhere here.
local function verticalSpan(spec: PartSpec, x: number, z: number): (number?, number?)
	local inverse = POIPlaceholderLayout.GetPartCFrame(spec):Inverse()
	local origin = inverse * Vector3.new(x, 0, z)
	local direction = inverse * Vector3.new(x, 1, z) - origin
	local low, high = -math.huge, math.huge
	local halves = { spec.size[1] * 0.5, spec.size[2] * 0.5, spec.size[3] * 0.5 }
	local starts = { origin.X, origin.Y, origin.Z }
	local steps = { direction.X, direction.Y, direction.Z }
	for axis = 1, 3 do
		local start, step, half = starts[axis], steps[axis], halves[axis]
		if math.abs(step) < 1e-9 then
			if math.abs(start) > half then
				return nil, nil
			end
		else
			local first, second = (-half - start) / step, (half - start) / step
			low = math.max(low, math.min(first, second))
			high = math.min(high, math.max(first, second))
		end
	end
	if low > high then
		return nil, nil
	end
	return low, high
end

-- The cache's ground ray (LootCacheSystem: from GROUND_RAY_UP_STUDS above Loot_01, down
-- GROUND_RAY_DOWN_STUDS) against the colliders: the Y of the floor it lands on and the collider it
-- hits, or the graded pad (Y = 0, the PlacementRoot's ground) and nil when it hits none. A collider
-- reaching above the ray's start is skipped: the ray starts inside it or under it, and a ray never
-- hits a part from inside, as in Roblox.
function POIPlaceholderLayout.GetCacheFloor(placeholder: Placeholder): (number, PartSpec?)
	local socket = placeholder.SOCKETS.LootSpawns[1].position
	local rayTop = socket[2] + CacheCatalog.PLACEMENT.GROUND_RAY_UP_STUDS
	local rayBottom = rayTop - CacheCatalog.PLACEMENT.GROUND_RAY_DOWN_STUDS
	local floorY: number? = nil
	local floorSpec: PartSpec? = nil
	for _, spec in placeholder.COLLIDERS do
		local _, high = verticalSpan(spec, socket[1], socket[3])
		if high ~= nil and high <= rayTop and high >= rayBottom and (floorY == nil or high > floorY) then
			floorY = high
			floorSpec = spec
		end
	end
	if floorY == nil then
		return 0, nil
	end
	return floorY, floorSpec
end

-- The cache's box at Loot_01 and the clear strip in front of it (the socket's -Z side), from the
-- floor the cache drops onto (never above the socket) up the keep-out's height.
function POIPlaceholderLayout.GetCacheKeepOut(placeholder: Placeholder): Box
	local keepOut = placeholder.CACHE_KEEP_OUT
	local socket = placeholder.SOCKETS.LootSpawns[1]
	local floorY = math.min(POIPlaceholderLayout.GetCacheFloor(placeholder), socket.position[2])
	local yaw = math.rad(socket.yawDegrees)
	-- CFrame.Angles(0, yaw, 0) maps local +X to (cos, -sin) and local +Z to (sin, cos) in XZ.
	local axisX = Vector2.new(math.cos(yaw), -math.sin(yaw))
	local axisZ = Vector2.new(math.sin(yaw), math.cos(yaw))
	local offset = keepOut.FRONT_CLEARANCE_STUDS * 0.5
	return {
		x = socket.position[1] - axisZ.X * offset,
		z = socket.position[3] - axisZ.Y * offset,
		axisX = axisX,
		axisZ = axisZ,
		halfX = keepOut.WIDTH_STUDS * 0.5,
		halfZ = (keepOut.DEPTH_STUDS + keepOut.FRONT_CLEARANCE_STUDS) * 0.5,
		minimumY = floorY,
		maximumY = floorY + keepOut.HEIGHT_STUDS,
	}
end

-- Whether a part's box overlaps a keep-out box (separating axes on the box's two ground axes and
-- the vertical: conservative, never misses an overlap). Touching is not overlapping.
function POIPlaceholderLayout.PartOverlapsBox(spec: PartSpec, box: Box): boolean
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	for _, corner in POIPlaceholderLayout.GetCorners(spec) do
		local dx, dz = corner.X - box.x, corner.Z - box.z
		local alongX = dx * box.axisX.X + dz * box.axisX.Y
		local alongZ = dx * box.axisZ.X + dz * box.axisZ.Y
		minX, maxX = math.min(minX, alongX), math.max(maxX, alongX)
		minZ, maxZ = math.min(minZ, alongZ), math.max(maxZ, alongZ)
		minY, maxY = math.min(minY, corner.Y), math.max(maxY, corner.Y)
	end
	local tolerance = KEEP_OUT_TOUCH_TOLERANCE_STUDS
	return maxX > -box.halfX
		and minX < box.halfX
		and maxZ > -box.halfZ
		and minZ < box.halfZ
		and maxY > box.minimumY + tolerance
		and minY < box.maximumY - tolerance
end

-- The parts counted against MAXIMUM_BASE_PARTS: PlacementRoot and Footprint, the visuals and the
-- socket markers. Colliders have their own budget (MAXIMUM_COLLIDERS), as in POI V4.
function POIPlaceholderLayout.CountBaseParts(placeholder: Placeholder): number
	local sockets = 0
	for _, list in placeholder.SOCKETS do
		sockets += #list
	end
	return 2 + #placeholder.PARTS + sockets
end

local function isSocketFolder(folderName: string): boolean
	return table.find(ASSETS.SOCKET_FOLDER_NAMES, folderName) ~= nil
		or table.find(ASSETS.OPTIONAL_SOCKET_FOLDER_NAMES, folderName) ~= nil
end

-- Every rule the placeholder must meet: the POI prefab contract's bounds (POIAssetRegistry), the
-- content sockets POIContentValidator and later steps need, the cache keep-out and the budgets.
-- Returns the problems found; empty means the layout is valid.
function POIPlaceholderLayout.Check(poiId: string, placeholder: Placeholder): { string }
	local problems: { string } = {}
	local footprint = POIPlaceholderLayout.GetFootprintSize(placeholder)
	local half = footprint * 0.5
	local footprintRadius = footprint.Magnitude * 0.5
	local tolerance = ASSETS.POSITION_TOLERANCE_STUDS
	if footprint.X <= 0 or footprint.Y <= 0 then
		table.insert(problems, "footprint must be positive")
	end
	if string.match(placeholder.VARIANT_ID, "^[%w][%w_-]*$") == nil then
		table.insert(problems, "the variant id may contain only letters, numbers, underscores and hyphens")
	end
	local names: { [string]: boolean } = {}
	local function checkPart(spec: PartSpec, kind: string)
		if names[spec.name] then
			table.insert(problems, `duplicate part name {spec.name}`)
		end
		names[spec.name] = true
		if not SHAPES[spec.shape] then
			table.insert(problems, `{kind} {spec.name} has unknown shape {spec.shape}`)
		end
		if placeholder.PALETTE[spec.palette] == nil then
			table.insert(problems, `{kind} {spec.name} has unknown palette entry {spec.palette}`)
		end
		if #spec.size ~= 3 or spec.size[1] <= 0 or spec.size[2] <= 0 or spec.size[3] <= 0 then
			table.insert(problems, `{kind} {spec.name} needs a positive size`)
		end
		for _, corner in POIPlaceholderLayout.GetCorners(spec) do
			local outsideX = math.max(0, math.abs(corner.X) - half.X)
			local outsideZ = math.max(0, math.abs(corner.Z) - half.Y)
			if math.sqrt(outsideX * outsideX + outsideZ * outsideZ) > APRON_STUDS + tolerance then
				table.insert(problems, `{kind} {spec.name} leaves the footprint and its terrain apron`)
				break
			end
			if math.sqrt(corner.X * corner.X + corner.Z * corner.Z) > footprintRadius + APRON_STUDS + tolerance then
				table.insert(problems, `{kind} {spec.name} leaves the placement radius and apron`)
				break
			end
		end
	end
	for _, spec in placeholder.PARTS do
		checkPart(spec, "part")
	end
	local loot = placeholder.SOCKETS.LootSpawns or {}
	local keepOut = if #loot == 1 then POIPlaceholderLayout.GetCacheKeepOut(placeholder) else nil
	if #loot == 1 then
		local floorY, floorSpec = POIPlaceholderLayout.GetCacheFloor(placeholder)
		if floorSpec ~= nil and floorY > loot[1].position[2] + KEEP_OUT_TOUCH_TOLERANCE_STUDS then
			table.insert(problems, `collider {floorSpec.name} catches the supply cache above Loot_01`)
		end
	end
	for _, spec in placeholder.COLLIDERS do
		checkPart(spec, "collider")
		if keepOut ~= nil and POIPlaceholderLayout.PartOverlapsBox(spec, keepOut) then
			table.insert(problems, `collider {spec.name} blocks the supply cache or the space in front of it`)
		end
	end
	if #placeholder.PARTS == 0 or #placeholder.COLLIDERS == 0 then
		table.insert(problems, "the model needs visuals and collision")
	end
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		if placeholder.SOCKETS[folderName] == nil then
			table.insert(problems, `missing socket folder {folderName}`)
		end
	end
	local socketNames: { [string]: { [string]: boolean } } = {}
	for folderName, list in placeholder.SOCKETS do
		if not isSocketFolder(folderName) then
			table.insert(problems, `unknown socket folder {folderName}`)
		end
		local seen: { [string]: boolean } = {}
		socketNames[folderName] = seen
		for _, socket in list do
			if seen[socket.name] then
				table.insert(problems, `duplicate socket {socket.name} in {folderName}`)
			end
			seen[socket.name] = true
			local x, z = socket.position[1], socket.position[3]
			local outsideX = math.max(0, math.abs(x) - half.X)
			local outsideZ = math.max(0, math.abs(z) - half.Y)
			if math.sqrt(outsideX * outsideX + outsideZ * outsideZ) > APRON_STUDS + tolerance then
				table.insert(problems, `socket {socket.name} leaves the footprint and its terrain apron`)
			end
			if math.sqrt(x * x + z * z) > footprintRadius + tolerance then
				table.insert(problems, `socket {socket.name} leaves the placement radius`)
			end
		end
	end
	for folderName, required in placeholder.REQUIRED_SOCKETS do
		for _, name in required do
			if socketNames[folderName] == nil or not socketNames[folderName][name] then
				table.insert(problems, `missing socket {folderName}.{name}`)
			end
		end
	end
	if #(placeholder.SOCKETS.Entrances or {}) == 0 then
		table.insert(problems, "the site needs an entrance marker")
	end
	if #loot ~= 1 or loot[1].name ~= "Loot_01" then
		table.insert(problems, "the site needs exactly one loot socket, Loot_01, for its supply cache")
	end
	local partCount = POIPlaceholderLayout.CountBaseParts(placeholder)
	if partCount > placeholder.MAXIMUM_BASE_PARTS then
		table.insert(
			problems,
			`the model has {partCount} visible parts and markers, over its budget of {placeholder.MAXIMUM_BASE_PARTS}`
		)
	end
	if #placeholder.COLLIDERS > placeholder.MAXIMUM_COLLIDERS then
		table.insert(problems, `the model has {#placeholder.COLLIDERS} colliders, over its budget`)
	end
	return problems
end

return table.freeze(POIPlaceholderLayout)
