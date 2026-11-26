--!strict

-- Builds the flat part ground (docs/specs/flat-ground.md) in Workspace.GameMap.Ground:
-- anchored 128-stud plates on the fog-chunk grid, a thin backstop under them, the cosmetic edge
-- ring outside the level-5 boundary, and part shells for the two chambers that Terrain mode
-- carves (SubsurfaceCarver). Layout rules live in FlatGroundRules; this module only makes parts.
-- Used only when MAP_GENERATION.GROUND_MODE is "FlatParts".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FlatGroundRules = require(ReplicatedStorage.Shared.Modules.FlatGroundRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Types = require(script.Parent.MapGenerationTypes)

type WorldManifest = Types.WorldManifest
type CaveManifestEntry = Types.CaveManifestEntry
type Rect = FlatGroundRules.Rect
type ShellLayout = FlatGroundRules.ShellLayout

export type CaveShell = {
	caveId: string,
	layout: ShellLayout,
}

export type BuildReport = {
	plateCount: number,
	fillCount: number,
	backstopCount: number,
	edgeRingCount: number,
	caveShellCount: number,
	cavePartCount: number,
	totalPartCount: number,
	seconds: number,
}

local FlatGroundWriter = {}

local MAP = GameConfig.MAP_GENERATION
local FLAT = MAP.FLAT_GROUND
local CAVES = FLAT.CAVES
local LEVEL_COUNT = #GameConfig.GENERATOR.LEVELS
local REVEAL_RADIUS = WorldGeometry.GetRevealRadius(LEVEL_COUNT)
-- The Terrain sampler's radius (reveal radius plus the backing margin): the ground ends here.
local COVER_RADIUS = REVEAL_RADIUS + MAP.TERRAIN.BACKING_MARGIN_STUDS
local RING_INNER_RADIUS = REVEAL_RADIUS + FLAT.EDGE_RING.INSET_STUDS
local OWNED_ATTRIBUTE = MAP.OWNED_ATTRIBUTE

assert(
	CAVES.WALL_THICKNESS_STUDS > CAVES.OPENING_TILE_STUDS * math.sqrt(2),
	"[FlatGroundWriter] Cave walls must be thicker than a fill tile's diagonal"
)
assert(FLAT.PLATE_STUDS % 64 == 0, "[FlatGroundWriter] Plates must be a multiple of the 64-stud fog chunk")

local lastReport: BuildReport? = nil

function FlatGroundWriter.GetFolder(gameMap: Instance): Instance?
	return gameMap:FindFirstChild(FLAT.FOLDER_NAME)
end

function FlatGroundWriter.Clear(gameMap: Instance)
	local existing = gameMap:FindFirstChild(FLAT.FOLDER_NAME)
	if existing ~= nil then
		if existing:GetAttribute(OWNED_ATTRIBUTE) ~= true then
			error(`[FlatGroundWriter] Refusing to replace unowned {existing:GetFullName()}`, 2)
		end
		existing:Destroy()
	end
end

function FlatGroundWriter.GetLastReport(): BuildReport?
	return lastReport
end

local function findOperation(cave: CaveManifestEntry, kind: string): Types.CaveCarveOperation?
	for _, operation in cave.operations do
		if operation.kind == kind then
			return operation
		end
	end
	return nil
end

-- One shell layout per chamber the flat ground replaces; the crimson pit only while it is enabled.
function FlatGroundWriter.BuildCaveShells(manifest: WorldManifest): { CaveShell }
	local shells: { CaveShell } = {}
	for _, cave in manifest.caves do
		local roomOpen = cave.kind == "AlteredImpactChamber"
		if roomOpen and not CAVES.CRIMSON_ENABLED then
			continue
		end
		local chamber = findOperation(cave, "Chamber")
		local tunnel = findOperation(cave, "TunnelSegment")
		if chamber == nil or tunnel == nil then
			error(`[FlatGroundWriter] Cave {cave.id} has no chamber or tunnel operation`, 2)
		end
		local layout = FlatGroundRules.BuildCaveShell({
			groundY = FLAT.SURFACE_Y,
			plateThickness = FLAT.PLATE_THICKNESS_STUDS,
			entranceX = cave.entranceX,
			entranceZ = cave.entranceZ,
			-- entranceYawRadians is the tunnel's yaw: its LookVector points into the chamber.
			directionX = -math.sin(cave.entranceYawRadians),
			directionZ = -math.cos(cave.entranceYawRadians),
			corridorWidth = tunnel.size.X,
			room = {
				x = chamber.x,
				z = chamber.z,
				yaw = chamber.yawRadians,
				halfX = chamber.size.X * 0.5,
				halfZ = chamber.size.Z * 0.5,
			},
			roomOpen = roomOpen,
			floorY = cave.floorY,
			rampSlopeDegrees = CAVES.RAMP_SLOPE_DEGREES,
			headroomStuds = CAVES.HEADROOM_STUDS,
			wallThickness = CAVES.WALL_THICKNESS_STUDS,
			floorThickness = CAVES.FLOOR_THICKNESS_STUDS,
			rampThickness = CAVES.RAMP_THICKNESS_STUDS,
			capLength = CAVES.CAP_STUDS,
			sampleStep = CAVES.SAMPLE_STEP_STUDS,
		})
		table.insert(shells, { caveId = cave.id, layout = layout })
	end
	return shells
end

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder:SetAttribute(OWNED_ATTRIBUTE, true)
	folder.Parent = parent
	return folder
end

local function styleGround(part: BasePart, material: Enum.Material, variant: string, color: Color3)
	part.Anchored = true
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Locked = true
	part.Material = material
	part.MaterialVariant = variant
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function plateColor(seed: number, ix: number, iz: number): Color3
	local base = FLAT.BASE_COLOR
	local value = 1 - FLAT.VALUE_JITTER * FlatGroundRules.HashUnit(seed, ix, iz)
	local tint = FLAT.TINT_JITTER * (FlatGroundRules.HashUnit(seed + 7919, iz, ix) * 2 - 1)
	return Color3.new(
		math.clamp(base.R * value * (1 + tint), 0, 1),
		math.clamp(base.G * value, 0, 1),
		math.clamp(base.B * value * (1 - tint), 0, 1)
	)
end

local function rectPart(name: string, rect: Rect, bottomY: number, topY: number, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(rect.maxX - rect.minX, topY - bottomY, rect.maxZ - rect.minZ)
	part.CFrame = CFrame.new((rect.minX + rect.maxX) * 0.5, (bottomY + topY) * 0.5, (rect.minZ + rect.maxZ) * 0.5)
	styleGround(part, FLAT.MATERIAL, FLAT.MATERIAL_VARIANT, color)
	part.Parent = parent
	return part
end

-- Builds the whole ground in yielding batches. Replaces any ground left from an earlier attempt.
function FlatGroundWriter.Build(gameMap: Instance, manifest: WorldManifest): BuildReport
	local startedAt = os.clock()
	FlatGroundWriter.Clear(gameMap)
	local centerX = manifest.center.X
	local centerZ = manifest.center.Y
	local groundY = FLAT.SURFACE_Y
	local plateBottomY = groundY - FLAT.PLATE_THICKNESS_STUDS
	local created = 0
	local function created1()
		created += 1
		if created % FLAT.PARTS_PER_YIELD == 0 then
			task.wait()
		end
	end

	local shells = FlatGroundWriter.BuildCaveShells(manifest)
	local openingHoles: { Rect } = {}
	local footprintHoles: { Rect } = {}
	local allOpenings: { FlatGroundRules.OrientedRect } = {}
	for _, shell in shells do
		table.insert(openingHoles, shell.layout.openingBounds)
		table.insert(footprintHoles, shell.layout.footprintBounds)
		for _, opening in shell.layout.openings do
			table.insert(allOpenings, opening)
		end
	end

	-- A Model, not a Folder, so it can be Persistent: with StreamingMinRadius 64 and 128-stud plates
	-- the plate under a player might otherwise not be streamed in. Every ground part always exists
	-- on every client.
	local root = Instance.new("Model")
	root.Name = FLAT.FOLDER_NAME
	root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	root:SetAttribute(OWNED_ATTRIBUTE, true)
	root:SetAttribute("GroundY", groundY)
	local platesFolder = makeFolder(FLAT.PLATES_FOLDER_NAME, root)
	local backstopFolder = makeFolder(FLAT.BACKSTOP_FOLDER_NAME, root)
	local ringFolder = makeFolder(FLAT.EDGE_RING_FOLDER_NAME, root)
	local cavesFolder = makeFolder(FLAT.CAVES_FOLDER_NAME, root)
	root.Parent = gameMap

	-- Plates, cut around cave openings.
	local plateCount = 0
	local gridBounds: Rect? = nil
	for _, cell in FlatGroundRules.BuildPlateGrid(centerX, centerZ, FLAT.PLATE_STUDS, COVER_RADIUS) do
		gridBounds = FlatGroundRules.UnionRect(gridBounds, cell.rect)
		local color = plateColor(manifest.worldSeed, cell.ix, cell.iz)
		local pieces = FlatGroundRules.SubtractAll({ cell.rect }, openingHoles)
		for index, piece in pieces do
			local name = if #pieces == 1 then `Plate_{cell.ix}_{cell.iz}` else `Plate_{cell.ix}_{cell.iz}_{index}`
			rectPart(name, piece, plateBottomY, groundY, color, platesFolder)
			plateCount += 1
			created1()
		end
	end

	-- Strips that refill each cave's cut-out around its openings. They take the colour of the plate
	-- cell the cut-out's centre falls in, as do the shell parts whose tops share their plane.
	local fillCount = 0
	local colorByCaveId: { [string]: Color3 } = {}
	for _, shell in shells do
		local bounds = shell.layout.openingBounds
		local color = plateColor(
			manifest.worldSeed,
			math.floor(((bounds.minX + bounds.maxX) * 0.5 - centerX) / FLAT.PLATE_STUDS),
			math.floor(((bounds.minZ + bounds.maxZ) * 0.5 - centerZ) / FLAT.PLATE_STUDS)
		)
		colorByCaveId[shell.caveId] = color
		for index, strip in
			FlatGroundRules.FillAroundOpenings(shell.layout.openingBounds, allOpenings, CAVES.OPENING_TILE_STUDS)
		do
			rectPart(`Fill_{shell.caveId}_{index}`, strip, plateBottomY, groundY, color, platesFolder)
			fillCount += 1
			created1()
		end
	end

	-- Backstop under the plates. Each cave's whole footprint box is cut out and refilled with
	-- strips around the shell's rotated interiors, so plates over a box corner still have backstop.
	local allInteriors: { FlatGroundRules.OrientedRect } = {}
	for _, shell in shells do
		for _, interior in shell.layout.interiors do
			table.insert(allInteriors, interior)
		end
	end
	local backstopCount = 0
	local backstopTopY = plateBottomY
	local backstopBottomY = backstopTopY - FLAT.BACKSTOP_THICKNESS_STUDS
	local backstopColor = FLAT.BASE_COLOR
	if gridBounds ~= nil then
		for _, piece in FlatGroundRules.SubtractAll({ gridBounds }, footprintHoles) do
			for _, split in FlatGroundRules.SplitToMaxSize(piece, FLAT.MAX_PART_STUDS) do
				backstopCount += 1
				rectPart(
					`Backstop_{backstopCount}`,
					split,
					backstopBottomY,
					backstopTopY,
					backstopColor,
					backstopFolder
				)
				created1()
			end
		end
	end
	for _, shell in shells do
		for _, strip in
			FlatGroundRules.FillAroundOpenings(shell.layout.footprintBounds, allInteriors, CAVES.OPENING_TILE_STUDS)
		do
			backstopCount += 1
			rectPart(`Backstop_{backstopCount}`, strip, backstopBottomY, backstopTopY, backstopColor, backstopFolder)
			created1()
		end
	end

	-- Edge ring: cosmetic wedges rising outward just past the level-5 boundary.
	local edgeRingCount = 0
	if FLAT.EDGE_RING.ENABLED then
		local height = FLAT.EDGE_RING.HEIGHT_STUDS
		local radial = COVER_RADIUS - RING_INNER_RADIUS
		for index, segment in
			FlatGroundRules.BuildRingSegments(
				centerX,
				centerZ,
				RING_INNER_RADIUS,
				COVER_RADIUS,
				FLAT.EDGE_RING.SEGMENT_STUDS
			)
		do
			local wedge = Instance.new("WedgePart")
			wedge.Name = `EdgeRing_{index}`
			-- A wedge's tall face is at its back (+Z); its LookVector points at the centre, so the
			-- low edge faces inward.
			wedge.Size = Vector3.new(segment.tangentStuds, height, radial)
			wedge.CFrame = CFrame.new(segment.x, groundY + height * 0.5, segment.z) * CFrame.Angles(0, segment.yaw, 0)
			-- One colour: neighbouring wedges overlap.
			styleGround(wedge, FLAT.MATERIAL, FLAT.MATERIAL_VARIANT, FLAT.EDGE_RING.COLOR)
			wedge.Parent = ringFolder
			edgeRingCount += 1
			created1()
		end
	end

	-- Cave shells.
	local cavePartCount = 0
	for _, shell in shells do
		local caveFolder = makeFolder(shell.caveId, cavesFolder)
		caveFolder:SetAttribute("RampLength", shell.layout.rampLength)
		for index, spec in shell.layout.parts do
			local part = Instance.new("Part")
			part.Name = `{spec.kind}_{index}`
			part.Size = Vector3.new(spec.sizeX, spec.sizeY, spec.sizeZ)
			part.CFrame = CFrame.new(spec.x, spec.y, spec.z)
				* CFrame.Angles(0, spec.yaw, 0)
				* CFrame.Angles(spec.pitch, 0, 0)
			-- Tops at ground level share the fill strips' plane, so they get the strips' look.
			if spec.y + spec.sizeY * 0.5 >= groundY - 0.01 then
				styleGround(part, FLAT.MATERIAL, FLAT.MATERIAL_VARIANT, colorByCaveId[shell.caveId] or FLAT.BASE_COLOR)
			else
				styleGround(part, CAVES.MATERIAL, CAVES.MATERIAL_VARIANT, CAVES.COLOR)
			end
			part.Parent = caveFolder
			cavePartCount += 1
			created1()
		end
	end

	local report: BuildReport = table.freeze({
		plateCount = plateCount,
		fillCount = fillCount,
		backstopCount = backstopCount,
		edgeRingCount = edgeRingCount,
		caveShellCount = #shells,
		cavePartCount = cavePartCount,
		totalPartCount = created,
		seconds = os.clock() - startedAt,
	})
	root:SetAttribute("PartCount", created)
	root:SetAttribute("PlateCount", plateCount)
	lastReport = report
	return report
end

return table.freeze(FlatGroundWriter)
