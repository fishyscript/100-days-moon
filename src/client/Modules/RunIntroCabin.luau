--!strict

-- The Selene 12's crew bay and cockpit, far above the map: a client copy of the installed
-- Cabin_Selene12 template (assets/models/cabin-selene-12), lit at its light markers. A place
-- without the template gets the timing-pass stand-in built from parts. Either way it's only
-- parented while the cabin shots play, so its Moon backdrop can't show up in the sky of the
-- landing shots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CABIN = GameConfig.RUN_INTRO.CABIN

export type Cabin = {
	folder: Folder,
	frame: CFrame,
	parent: Instance,
	shown: boolean,
}

local Cabin = {}

local function makePart(
	folder: Folder,
	frame: CFrame,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = frame * CFrame.new(position)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = folder
	return part
end

local function findTemplate(): Model?
	local current: Instance? = ReplicatedStorage:FindFirstChild("Shared")
	for _, name in GameConfig.RUN_INTRO.TEMPLATE_PATH do
		current = if current then current:FindFirstChild(name) else nil
	end
	local template = if current then current:FindFirstChild(CABIN.TEMPLATE_NAME) else nil
	if template == nil then
		warn("[RunIntroCabin] The cabin template is missing; using the stand-in")
		return nil
	end
	if not template:IsA("Model") or template.PrimaryPart == nil then
		warn("[RunIntroCabin] The cabin template has no root; using the stand-in")
		return nil
	end
	return template
end

local function addLight(parent: Instance, range: number, brightness: number, color: Color3)
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Parent = parent
end

-- The installed set, posed so its root sits on the cabin frame.
local function buildModel(folder: Folder, frame: CFrame, template: Model)
	local model = template:Clone()
	local root = model.PrimaryPart :: BasePart
	-- PivotTo moves the root's pivot, so an edited pivot offset would shift the room off its seats.
	model:PivotTo(frame * root.PivotOffset)
	for _, spec in CABIN.MODEL_LIGHTS do
		local marker = root:FindFirstChild(spec.ATTACHMENT)
		if marker and marker:IsA("Attachment") then
			addLight(marker, spec.RANGE, spec.BRIGHTNESS, spec.COLOR)
		else
			warn(`[RunIntroCabin] The cabin template has no {spec.ATTACHMENT} marker; reinstall it`)
		end
	end
	local glass = model:FindFirstChild(CABIN.WINDOW_PART, true)
	if glass and glass:IsA("BasePart") then
		glass.Material = Enum.Material.Glass
		glass.Transparency = CABIN.GLASS_TRANSPARENCY
		glass.CastShadow = false
	end
	model.Parent = folder
end

local function buildStandIn(folder: Folder, frame: CFrame)
	local size = CABIN.SIZE
	local halfX, halfZ = size.X * 0.5, size.Z * 0.5
	local wall, trim = CABIN.WALL_COLOR, CABIN.TRIM_COLOR
	local thick = CABIN.WALL_THICKNESS
	local half = thick * 0.5

	makePart(folder, frame, "Floor", Vector3.new(size.X, thick, size.Z), Vector3.new(0, -half, 0), trim)
	makePart(folder, frame, "Ceiling", Vector3.new(size.X, thick, size.Z), Vector3.new(0, size.Y + half, 0), wall)
	makePart(
		folder,
		frame,
		"WallLeft",
		Vector3.new(thick, size.Y, size.Z),
		Vector3.new(-halfX - half, size.Y * 0.5, 0),
		wall
	)
	makePart(
		folder,
		frame,
		"WallRight",
		Vector3.new(thick, size.Y, size.Z),
		Vector3.new(halfX + half, size.Y * 0.5, 0),
		wall
	)
	makePart(
		folder,
		frame,
		"WallBack",
		Vector3.new(size.X, size.Y, thick),
		Vector3.new(0, size.Y * 0.5, halfZ + half),
		wall
	)

	-- The window wall at the nose.
	local windowHeight = CABIN.WINDOW_TOP - CABIN.WINDOW_BOTTOM
	makePart(
		folder,
		frame,
		"NoseLower",
		Vector3.new(size.X, CABIN.WINDOW_BOTTOM, thick),
		Vector3.new(0, CABIN.WINDOW_BOTTOM * 0.5, -halfZ - half),
		wall
	)
	makePart(
		folder,
		frame,
		"NoseUpper",
		Vector3.new(size.X, size.Y - CABIN.WINDOW_TOP, thick),
		Vector3.new(0, (size.Y + CABIN.WINDOW_TOP) * 0.5, -halfZ - half),
		wall
	)
	local glass = makePart(
		folder,
		frame,
		"Window",
		Vector3.new(size.X, windowHeight, 0.2),
		Vector3.new(0, CABIN.WINDOW_BOTTOM + windowHeight * 0.5, -halfZ - half),
		CABIN.GLASS_COLOR
	)
	glass.Material = Enum.Material.Glass
	glass.Transparency = CABIN.GLASS_TRANSPARENCY
	glass.CastShadow = false

	-- The bulkhead between the bay and the cockpit, with a doorway in the middle.
	local sideWidth = (size.X - CABIN.DOOR_WIDTH_STUDS) * 0.5
	for _, side in { -1, 1 } do
		makePart(
			folder,
			frame,
			"Bulkhead",
			Vector3.new(sideWidth, size.Y, thick),
			Vector3.new(side * (CABIN.DOOR_WIDTH_STUDS * 0.5 + sideWidth * 0.5), size.Y * 0.5, CABIN.COCKPIT_Z),
			trim
		)
	end
	makePart(
		folder,
		frame,
		"Lintel",
		Vector3.new(CABIN.DOOR_WIDTH_STUDS, CABIN.LINTEL_HEIGHT, thick),
		Vector3.new(0, size.Y - CABIN.LINTEL_HEIGHT * 0.5, CABIN.COCKPIT_Z),
		trim
	)

	-- Benches along both walls, and the cockpit console and pilot seat.
	for _, side in { -1, 1 } do
		makePart(
			folder,
			frame,
			"Bench",
			CABIN.BENCH_SIZE,
			Vector3.new(side * CABIN.BENCH_X, CABIN.BENCH_SIZE.Y * 0.5, CABIN.BENCH_Z),
			CABIN.BENCH_COLOR
		)
	end
	makePart(
		folder,
		frame,
		"Console",
		CABIN.CONSOLE_SIZE,
		Vector3.new(0, CABIN.CONSOLE_SIZE.Y * 0.5, CABIN.CONSOLE_Z),
		trim
	)
	makePart(
		folder,
		frame,
		"PilotSeat",
		CABIN.PILOT_SEAT_SIZE,
		CABIN.PILOT_SEAT - Vector3.new(0, CABIN.PILOT_SEAT_SIZE.Y * 0.5, 0),
		CABIN.BENCH_COLOR
	)

	for index, spec in CABIN.LIGHTS do
		local anchor = makePart(folder, frame, `Light_{index}`, Vector3.one * 0.4, spec.POSITION, spec.COLOR)
		anchor.Material = Enum.Material.Neon
		anchor.CastShadow = false
		local light = Instance.new("PointLight")
		light.Range = spec.RANGE
		light.Brightness = spec.BRIGHTNESS
		light.Color = spec.COLOR
		light.Parent = anchor
	end
end

function Cabin.Build(frame: CFrame, parent: Instance): Cabin
	local folder = Instance.new("Folder")
	folder.Name = "Cabin"
	local template = findTemplate()
	if template then
		buildModel(folder, frame, template)
	else
		buildStandIn(folder, frame)
	end

	local moon = makePart(
		folder,
		frame,
		"MoonBackdrop",
		Vector3.one * CABIN.MOON.DIAMETER,
		CABIN.MOON.POSITION,
		CABIN.MOON.COLOR
	)
	moon.Shape = Enum.PartType.Ball
	moon.Material = Enum.Material.Neon
	moon.CastShadow = false

	return { folder = folder, frame = frame, parent = parent, shown = false }
end

function Cabin.SetShown(cabin: Cabin, shown: boolean)
	if shown ~= cabin.shown then
		cabin.shown = shown
		cabin.folder.Parent = if shown then cabin.parent else nil
	end
end

function Cabin.Destroy(cabin: Cabin)
	cabin.folder:Destroy()
end

return table.freeze(Cabin)
