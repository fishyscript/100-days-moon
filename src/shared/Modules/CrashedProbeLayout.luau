--!strict

-- The Crashed Probe's code-built placeholder as data (CrashedProbeConfig.PLACEHOLDER): part
-- frames, sockets and the POI asset metadata POIAssetRegistry would read from the built Model.
-- CrashedProbeModelFactory turns this into Instances; the offline sweep and the tests use it
-- directly. All frames are relative to the PlacementRoot (front -Z, +Y up).

local Config = require(script.Parent.Parent.Config.CrashedProbeConfig)
local MapGenerationConfig = require(script.Parent.Parent.Config.MapGenerationConfig)

export type PartSpec = Config.PartSpec
export type Metadata = {
	poiId: string,
	variantId: string,
	assetName: string,
	footprintSize: Vector2,
	footprintRadius: number,
	socketNamesByFolder: { [string]: { string } },
	socketLocalCFramesByFolder: { [string]: { [string]: CFrame } },
}
-- A rectangle in the PlacementRoot's XZ plane: centre, unit axes and half sizes.
export type Rect = { x: number, z: number, axisX: Vector2, axisZ: Vector2, halfX: number, halfZ: number }

local PLACEHOLDER = Config.PLACEHOLDER
local ASSETS = MapGenerationConfig.ASSETS
local APRON_STUDS = MapGenerationConfig.TERRAIN.POI_PAD_BLEND_STUDS
local SHAPES = { Block = true, Cylinder = true, Ball = true, Wedge = true }

local CrashedProbeLayout = {}

local function angles(rotationDegrees: { number }?): CFrame
	local rotation = rotationDegrees or { 0, 0, 0 }
	return CFrame.Angles(math.rad(rotation[1]), math.rad(rotation[2]), math.rad(rotation[3]))
end

local function frameOf(name: string?): CFrame
	if name == nil then
		return CFrame.new(0, 0, 0)
	end
	local frame = (PLACEHOLDER.FRAMES :: any)[name]
	if frame == nil then
		error(`[CrashedProbeLayout] Unknown frame {name}`, 3)
	end
	return CFrame.new(frame.position[1], frame.position[2], frame.position[3]) * angles(frame.rotationDegrees)
end

function CrashedProbeLayout.GetFootprintSize(): Vector2
	return Vector2.new(PLACEHOLDER.FOOTPRINT_SIZE[1], PLACEHOLDER.FOOTPRINT_SIZE[2])
end

function CrashedProbeLayout.GetAssetName(): string
	return `{Config.POI_ID}_{PLACEHOLDER.VARIANT_ID}`
end

-- The part's CFrame relative to the PlacementRoot.
function CrashedProbeLayout.GetPartCFrame(spec: PartSpec): CFrame
	return frameOf(spec.frame)
		* CFrame.new(spec.position[1], spec.position[2], spec.position[3])
		* angles(spec.rotationDegrees)
end

function CrashedProbeLayout.GetSocketCFrame(position: { number }, yawDegrees: number): CFrame
	return CFrame.new(position[1], position[2], position[3]) * CFrame.Angles(0, math.rad(yawDegrees), 0)
end

-- The eight corners of a part's box (a Ball or Cylinder is checked as its box, so the bounds
-- are conservative), relative to the PlacementRoot.
function CrashedProbeLayout.GetCorners(spec: PartSpec): { Vector3 }
	local cframe = CrashedProbeLayout.GetPartCFrame(spec)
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

-- The same metadata POIAssetRegistry derives from a validated Model (footprint and sockets).
function CrashedProbeLayout.GetAssetMetadata(): Metadata
	local footprintSize = CrashedProbeLayout.GetFootprintSize()
	local socketNamesByFolder: { [string]: { string } } = {}
	local socketLocalCFramesByFolder: { [string]: { [string]: CFrame } } = {}
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		local names: { string } = {}
		local cframes: { [string]: CFrame } = {}
		local sockets: { Config.SocketSpec } = PLACEHOLDER.SOCKETS[folderName] or {}
		for _, socket in sockets do
			table.insert(names, socket.name)
			cframes[socket.name] = CrashedProbeLayout.GetSocketCFrame(socket.position, socket.yawDegrees)
		end
		table.sort(names)
		socketNamesByFolder[folderName] = names
		socketLocalCFramesByFolder[folderName] = cframes
	end
	return {
		poiId = Config.POI_ID,
		variantId = PLACEHOLDER.VARIANT_ID,
		assetName = CrashedProbeLayout.GetAssetName(),
		footprintSize = footprintSize,
		footprintRadius = footprintSize.Magnitude * 0.5,
		socketNamesByFolder = socketNamesByFolder,
		socketLocalCFramesByFolder = socketLocalCFramesByFolder,
	}
end

-- The supply cache's box at Loot_01 and the clear strip in front of it (its -Z side).
function CrashedProbeLayout.GetCacheKeepOut(): Rect
	local keepOut = PLACEHOLDER.CACHE_KEEP_OUT
	local socket = PLACEHOLDER.SOCKETS.LootSpawns[1]
	local yaw = math.rad(socket.yawDegrees)
	-- CFrame.Angles(0, yaw, 0) maps local +X to (cos, -sin) and local +Z to (sin, cos) in XZ.
	local axisX = Vector2.new(math.cos(yaw), -math.sin(yaw))
	local axisZ = Vector2.new(math.sin(yaw), math.cos(yaw))
	local halfZ = (keepOut.DEPTH_STUDS + keepOut.FRONT_CLEARANCE_STUDS) * 0.5
	-- The box spans +-DEPTH/2 about the socket; the strip extends FRONT_CLEARANCE further toward -Z.
	local offset = keepOut.FRONT_CLEARANCE_STUDS * 0.5
	return {
		x = socket.position[1] - axisZ.X * offset,
		z = socket.position[3] - axisZ.Y * offset,
		axisX = axisX,
		axisZ = axisZ,
		halfX = keepOut.WIDTH_STUDS * 0.5,
		halfZ = halfZ,
	}
end

-- Whether a part's box, projected onto the ground, overlaps a rectangle (separating axes on the
-- rectangle's axes and on the part's projected bounds: conservative, never misses an overlap).
function CrashedProbeLayout.PartOverlapsRect(spec: PartSpec, rect: Rect): boolean
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, corner in CrashedProbeLayout.GetCorners(spec) do
		local dx, dz = corner.X - rect.x, corner.Z - rect.z
		local alongX = dx * rect.axisX.X + dz * rect.axisX.Y
		local alongZ = dx * rect.axisZ.X + dz * rect.axisZ.Y
		minX, maxX = math.min(minX, alongX), math.max(maxX, alongX)
		minZ, maxZ = math.min(minZ, alongZ), math.max(maxZ, alongZ)
	end
	return maxX > -rect.halfX and minX < rect.halfX and maxZ > -rect.halfZ and minZ < rect.halfZ
end

function CrashedProbeLayout.CountBaseParts(): number
	local sockets = 0
	for _, list in PLACEHOLDER.SOCKETS do
		sockets += #list
	end
	-- PlacementRoot and Footprint, visuals, colliders and socket markers.
	return 2 + #PLACEHOLDER.PARTS + #PLACEHOLDER.COLLIDERS + sockets
end

-- Every rule the placeholder must meet: the POI prefab contract's bounds (POIAssetRegistry), the
-- content sockets the site needs (POIContentValidator), the cache keep-out and the part budget.
-- Returns the problems found; empty means the layout is valid.
function CrashedProbeLayout.Check(): { string }
	local problems: { string } = {}
	local footprint = CrashedProbeLayout.GetFootprintSize()
	local half = footprint * 0.5
	local footprintRadius = footprint.Magnitude * 0.5
	local tolerance = ASSETS.POSITION_TOLERANCE_STUDS
	if footprint.X <= 0 or footprint.Y <= 0 then
		table.insert(problems, "footprint must be positive")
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
		if (PLACEHOLDER.PALETTE :: any)[spec.palette] == nil then
			table.insert(problems, `{kind} {spec.name} has unknown palette entry {spec.palette}`)
		end
		if #spec.size ~= 3 or spec.size[1] <= 0 or spec.size[2] <= 0 or spec.size[3] <= 0 then
			table.insert(problems, `{kind} {spec.name} needs a positive size`)
		end
		for _, corner in CrashedProbeLayout.GetCorners(spec) do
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
	for _, spec in PLACEHOLDER.PARTS do
		checkPart(spec, "part")
	end
	local keepOut = CrashedProbeLayout.GetCacheKeepOut()
	for _, spec in PLACEHOLDER.COLLIDERS do
		checkPart(spec, "collider")
		if CrashedProbeLayout.PartOverlapsRect(spec, keepOut) then
			table.insert(problems, `collider {spec.name} blocks the supply cache or the space in front of it`)
		end
	end
	if #PLACEHOLDER.PARTS == 0 or #PLACEHOLDER.COLLIDERS == 0 then
		table.insert(problems, "the model needs visuals and collision")
	end
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		if PLACEHOLDER.SOCKETS[folderName] == nil then
			table.insert(problems, `missing socket folder {folderName}`)
		end
	end
	for folderName, sockets in PLACEHOLDER.SOCKETS do
		if not table.find(ASSETS.SOCKET_FOLDER_NAMES, folderName) then
			table.insert(problems, `unknown socket folder {folderName}`)
		end
		for _, socket in sockets do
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
	if #(PLACEHOLDER.SOCKETS.Entrances or {}) == 0 then
		table.insert(problems, "the site needs an entrance marker")
	end
	local loot = PLACEHOLDER.SOCKETS.LootSpawns or {}
	if #loot ~= 1 or loot[1].name ~= "Loot_01" then
		table.insert(problems, "the site needs exactly one loot socket, Loot_01, for its supply cache")
	end
	if CrashedProbeLayout.CountBaseParts() > PLACEHOLDER.MAXIMUM_BASE_PARTS then
		table.insert(problems, `the model has {CrashedProbeLayout.CountBaseParts()} parts, over its budget`)
	end
	return problems
end

return table.freeze(CrashedProbeLayout)
