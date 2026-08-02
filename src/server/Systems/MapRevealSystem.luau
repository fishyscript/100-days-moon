--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type BoundaryDefinition = {
	center: Vector3,
	radius: number,
	baseY: number,
}

local MapRevealSystem = {
	Priority = 50,
}

local MAP_REVEAL = GameConfig.MAP_REVEAL
local STARTING_LEVEL = GameConfig.GENERATOR.STARTING_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local FOG_TEMPLATE_NAME = "FogPart"
local RUNTIME_FOLDER_NAME = "FogBoundary"
local RUNTIME_OWNED_ATTRIBUTE = "MapRevealOwned"
local MAX_BOUNDARY_SEGMENTS = 128
local MODEL_AXIS_DOT_TOLERANCE = 0.001
local highestRevealedLevel = STARTING_LEVEL
local fogTemplate: Instance? = nil
local generatorMarker: BasePart? = nil
local runtimeFolder: Folder? = nil
local runtimeParent: Instance? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[MapRevealSystem] Missing required instance {parent:GetFullName()}.{name}`, 2)
	end
	return child
end

local function expectBasePart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[MapRevealSystem] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 2)
	end
	return child
end

local function collectParts(root: Instance, contractName: string): { BasePart }
	local parts: { BasePart } = {}
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	if #parts == 0 then
		error(`[MapRevealSystem] Expected {contractName} to contain at least one BasePart`, 2)
	end
	return parts
end

local function hideAuthoredGuide(root: Instance)
	if root:IsA("BasePart") then
		root.Transparency = 1
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Transparency = 1
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		end
	end
end

local function validateConfig()
	if
		MAP_REVEAL.BOUNDARY_SEGMENTS < 3
		or MAP_REVEAL.BOUNDARY_SEGMENTS > MAX_BOUNDARY_SEGMENTS
		or MAP_REVEAL.BOUNDARY_SEGMENTS % 1 ~= 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_HEIGHT)
		or MAP_REVEAL.BOUNDARY_HEIGHT <= 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_THICKNESS)
		or MAP_REVEAL.BOUNDARY_THICKNESS <= 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_BOTTOM_SINK)
		or MAP_REVEAL.BOUNDARY_BOTTOM_SINK < 0
		or not isFiniteNumber(MAP_REVEAL.BOUNDARY_OVERLAP)
		or MAP_REVEAL.BOUNDARY_OVERLAP < 1
	then
		error("[MapRevealSystem] Fog boundary configuration is invalid", 2)
	end
end

local function getFogTemplate(): Instance
	local assets = expectChild(ServerStorage, "Assets")
	local template = expectChild(assets, FOG_TEMPLATE_NAME)
	if not template:IsA("BasePart") and not template:IsA("Model") then
		error(
			`[MapRevealSystem] Expected {template:GetFullName()} to be a BasePart or Model, got {template.ClassName}`,
			2
		)
	end
	if not template.Archivable then
		error(`[MapRevealSystem] {template:GetFullName()} must be Archivable`, 2)
	end
	local templateParts = collectParts(template, template:GetFullName())
	if template:IsA("BasePart") and #templateParts > 1 then
		error("[MapRevealSystem] A BasePart FogPart cannot contain nested BaseParts; wrap them in a Model", 2)
	end
	for _, part in templateParts do
		if not part.Archivable then
			error(`[MapRevealSystem] Fog template part {part:GetFullName()} must be Archivable`, 2)
		end
	end
	for _, descendant in template:GetDescendants() do
		if descendant:IsA("BaseScript") then
			error(`[MapRevealSystem] Fog template must not contain executable scripts: {descendant:GetFullName()}`, 2)
		end
	end
	return template
end

local function configureFogPart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

local function scalePartContents(part: BasePart, localScale: Vector3)
	for _, descendant in part:GetDescendants() do
		if descendant:IsA("Attachment") then
			local position = descendant.Position
			descendant.Position =
				Vector3.new(position.X * localScale.X, position.Y * localScale.Y, position.Z * localScale.Z)
		elseif descendant:IsA("DataModelMesh") then
			local offset = descendant.Offset
			descendant.Offset = Vector3.new(offset.X * localScale.X, offset.Y * localScale.Y, offset.Z * localScale.Z)
			if descendant:IsA("SpecialMesh") and descendant.MeshType == Enum.MeshType.FileMesh then
				local scale = descendant.Scale
				descendant.Scale = Vector3.new(scale.X * localScale.X, scale.Y * localScale.Y, scale.Z * localScale.Z)
			end
		end
	end
end

local function scaleVector(vector: Vector3, scale: Vector3): Vector3
	return Vector3.new(vector.X * scale.X, vector.Y * scale.Y, vector.Z * scale.Z)
end

local function placePartSegment(part: BasePart, targetCFrame: CFrame, targetSize: Vector3)
	local sourceSize = part.Size
	local scale = Vector3.new(targetSize.X / sourceSize.X, targetSize.Y / sourceSize.Y, targetSize.Z / sourceSize.Z)
	configureFogPart(part)
	scalePartContents(part, scale)
	part.Size = targetSize
	part.CFrame = targetCFrame
end

local function placeModelSegment(model: Model, targetCFrame: CFrame, targetSize: Vector3)
	local parts = collectParts(model, model:GetFullName())
	if #parts == 1 then
		placePartSegment(parts[1], targetCFrame, targetSize)
		return
	end

	local sourceCFrame, sourceSize = model:GetBoundingBox()
	if sourceSize.X <= 0 or sourceSize.Y <= 0 or sourceSize.Z <= 0 then
		error(`[MapRevealSystem] Fog model {model:GetFullName()} has invalid bounds`, 2)
	end

	local scale = Vector3.new(targetSize.X / sourceSize.X, targetSize.Y / sourceSize.Y, targetSize.Z / sourceSize.Z)
	for _, part in parts do
		local relative = sourceCFrame:ToObjectSpace(part.CFrame)
		local scaledPosition = scaleVector(relative.Position, scale)
		local scaledRight = scaleVector(relative.RightVector, scale)
		local scaledUp = scaleVector(relative.UpVector, scale)
		local scaledBack = scaleVector(-relative.LookVector, scale)
		local localScale = Vector3.new(scaledRight.Magnitude, scaledUp.Magnitude, scaledBack.Magnitude)
		local right = scaledRight.Unit
		local up = scaledUp.Unit
		local back = scaledBack.Unit
		if
			math.abs(right:Dot(up)) > MODEL_AXIS_DOT_TOLERANCE
			or math.abs(right:Dot(back)) > MODEL_AXIS_DOT_TOLERANCE
			or math.abs(up:Dot(back)) > MODEL_AXIS_DOT_TOLERANCE
		then
			error(
				`[MapRevealSystem] Fog model part {part:GetFullName()} cannot be non-uniformly scaled because its axes are rotated`,
				2
			)
		end

		configureFogPart(part)
		scalePartContents(part, localScale)
		part.Size = Vector3.new(part.Size.X * localScale.X, part.Size.Y * localScale.Y, part.Size.Z * localScale.Z)
		part.CFrame = targetCFrame * CFrame.new(scaledPosition) * CFrame.fromMatrix(Vector3.zero, right, up, back)
	end
end

local function createFogSegment(template: Instance, targetCFrame: CFrame, targetSize: Vector3, index: number): Instance
	local segment = template:Clone()
	segment.Name = `FogSegment{index}`
	if segment:IsA("BasePart") then
		placePartSegment(segment, targetCFrame, targetSize)
	elseif segment:IsA("Model") then
		placeModelSegment(segment, targetCFrame, targetSize)
	else
		error("[MapRevealSystem] Fog template changed to an unsupported class while cloning", 2)
	end
	return segment
end

local function rebuildFogRing(definition: BoundaryDefinition)
	local template = fogTemplate
	local marker = generatorMarker
	local parent = runtimeParent
	if template == nil or marker == nil or parent == nil then
		error("[MapRevealSystem] Init must bind the fog template, generator marker, and runtime parent first", 2)
	end

	local previousFolder = runtimeFolder
	local folder = Instance.new("Folder")
	folder.Name = RUNTIME_FOLDER_NAME
	folder:SetAttribute(RUNTIME_OWNED_ATTRIBUTE, true)

	local count = MAP_REVEAL.BOUNDARY_SEGMENTS
	local ringRadius = definition.radius + MAP_REVEAL.BOUNDARY_THICKNESS * 0.5
	local outerRadius = ringRadius + MAP_REVEAL.BOUNDARY_THICKNESS * 0.5
	local segmentWidth = 2 * outerRadius * math.tan(math.pi / count) * MAP_REVEAL.BOUNDARY_OVERLAP
	local segmentSize = Vector3.new(segmentWidth, MAP_REVEAL.BOUNDARY_HEIGHT, MAP_REVEAL.BOUNDARY_THICKNESS)
	local segmentY = definition.baseY + MAP_REVEAL.BOUNDARY_HEIGHT * 0.5 - MAP_REVEAL.BOUNDARY_BOTTOM_SINK

	local builtSuccessfully, buildError = pcall(function()
		for index = 1, count do
			local angle = (index - 1) / count * math.pi * 2
			local radialOffset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * ringRadius
			local position =
				Vector3.new(definition.center.X + radialOffset.X, segmentY, definition.center.Z + radialOffset.Z)
			local lookAt = Vector3.new(definition.center.X, segmentY, definition.center.Z)
			local segmentCFrame = CFrame.lookAt(position, lookAt)
			local segment = createFogSegment(template, segmentCFrame, segmentSize, index)
			segment.Parent = folder
		end
	end)
	if not builtSuccessfully then
		folder:Destroy()
		error(buildError, 0)
	end

	folder.Parent = parent
	runtimeFolder = folder
	marker:SetAttribute("ExplorationRadius", definition.radius)
	marker:SetAttribute("ExplorationCenter", Vector3.new(definition.center.X, marker.Position.Y, definition.center.Z))
	if previousFolder and previousFolder ~= folder then
		previousFolder:Destroy()
	end
	for _, child in parent:GetChildren() do
		if
			child ~= folder
			and child.Name == RUNTIME_FOLDER_NAME
			and child:GetAttribute(RUNTIME_OWNED_ATTRIBUTE) == true
		then
			child:Destroy()
		end
	end
end

local function applyRevealLevel(level: number)
	local nextLevel = math.max(highestRevealedLevel, math.clamp(level, STARTING_LEVEL, MAX_LEVEL))
	local marker = generatorMarker
	if marker == nil then
		error("[MapRevealSystem] Init must bind the generator marker before applying a reveal level", 2)
	end
	if nextLevel == highestRevealedLevel and runtimeFolder and runtimeFolder.Parent then
		return
	end
	local definition: BoundaryDefinition = {
		center = Vector3.new(marker.Position.X, 0, marker.Position.Z),
		radius = WorldGeometry.GetRevealRadius(nextLevel),
		baseY = marker.Position.Y,
	}
	rebuildFogRing(definition)
	highestRevealedLevel = nextLevel
end

function MapRevealSystem.Init()
	validateConfig()

	local gameMap = expectChild(Workspace, "GameMap")
	if not gameMap:IsA("Folder") and not gameMap:IsA("Model") then
		error(`[MapRevealSystem] Expected {gameMap:GetFullName()} to be a Folder or Model, got {gameMap.ClassName}`, 2)
	end
	runtimeParent = gameMap
	for _, guideName in { "RevealRegions", "MapBoundaries" } do
		local guideRoot = gameMap:FindFirstChild(guideName)
		if guideRoot ~= nil then
			hideAuthoredGuide(guideRoot)
		end
	end

	fogTemplate = getFogTemplate()
	generatorMarker = expectBasePart(gameMap, "GeneratorMarker")
	highestRevealedLevel = STARTING_LEVEL
	applyRevealLevel(ShieldGenerator.GetLevel())
	ShieldGenerator.OnLevelChanged(applyRevealLevel)
end

return MapRevealSystem
