--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type Transaction = {
	Apply: (self: Transaction) -> (),
	Rollback: (self: Transaction) -> (),
	Finalize: (self: Transaction) -> (),
	GetVerticalOffset: (self: Transaction) -> number,
}

local CentralCampGrounding = {}

local MAP = GameConfig.MAP_GENERATION
local CAMP: any = MAP.CENTRAL_CAMP
local TERRAIN = MAP.TERRAIN
local EPSILON = 1e-5

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function getConfiguredParent(gameMap: Instance, workspaceRoot: Instance, parentName: string): Instance
	if parentName == "GameMap" then
		return gameMap
	elseif parentName == "Workspace" then
		return workspaceRoot
	end
	error(`[CentralCampGrounding] Unsupported configured parent {parentName}`, 3)
end

local function getHorizontalExtent(part: BasePart, cframe: CFrame): Vector2
	local halfSize = part.Size * 0.5
	local right = cframe.RightVector
	local up = cframe.UpVector
	local look = cframe.LookVector
	return Vector2.new(
		math.abs(right.X) * halfSize.X + math.abs(up.X) * halfSize.Y + math.abs(look.X) * halfSize.Z,
		math.abs(right.Z) * halfSize.X + math.abs(up.Z) * halfSize.Y + math.abs(look.Z) * halfSize.Z
	)
end

local function getMaximumHorizontalRadius(part: BasePart, cframe: CFrame, center: Vector2): number
	local position = cframe.Position
	local delta = Vector2.new(position.X, position.Z) - center
	return delta.Magnitude + getHorizontalExtent(part, cframe).Magnitude
end

local function addPart(
	part: BasePart,
	center: Vector2,
	horizontalTranslation: CFrame,
	originalCFrames: { [BasePart]: CFrame },
	alignedCFrames: { [BasePart]: CFrame },
	rootPath: string
)
	if originalCFrames[part] ~= nil then
		error(`[CentralCampGrounding] Configured roots overlap at {part:GetFullName()}`, 3)
	end
	if not part.Anchored then
		error(`[CentralCampGrounding] Camp part {part:GetFullName()} under {rootPath} must be anchored`, 3)
	end
	local alignedCFrame = horizontalTranslation * part.CFrame
	local horizontalRadius = getMaximumHorizontalRadius(part, alignedCFrame, center)
	if horizontalRadius > TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS + EPSILON then
		error(
			`[CentralCampGrounding] Camp part {part:GetFullName()} reaches {horizontalRadius} studs from the generator, beyond the {TERRAIN.CENTRAL_RESERVE_RADIUS_STUDS}-stud plateau`,
			3
		)
	end
	originalCFrames[part] = part.CFrame
	alignedCFrames[part] = alignedCFrame
end

local function captureRoot(
	root: Instance,
	center: Vector2,
	horizontalTranslation: CFrame,
	originalCFrames: { [BasePart]: CFrame },
	alignedCFrames: { [BasePart]: CFrame }
)
	local captured = 0
	if root:IsA("BasePart") then
		addPart(root, center, horizontalTranslation, originalCFrames, alignedCFrames, root:GetFullName())
		captured += 1
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			addPart(descendant, center, horizontalTranslation, originalCFrames, alignedCFrames, root:GetFullName())
			captured += 1
		end
	end
	if captured == 0 then
		error(`[CentralCampGrounding] Configured root {root:GetFullName()} contains no BaseParts`, 3)
	end
end

function CentralCampGrounding.Prepare(
	gameMap: Instance,
	center: Vector2,
	targetGroundY: number,
	workspaceRoot: Instance?
): Transaction
	if not isFinite(targetGroundY) then
		error("[CentralCampGrounding] Target ground height must be finite", 2)
	end
	local originalCFrames: { [BasePart]: CFrame } = {}
	local alignedCFrames: { [BasePart]: CFrame } = {}
	local resolvedWorkspace = workspaceRoot or Workspace
	for index, rawDefinition in CAMP.ROOTS do
		local definition: any = rawDefinition
		local parent = getConfiguredParent(gameMap, resolvedWorkspace, definition.parent)
		local root = parent:FindFirstChild(definition.name)
		if root == nil then
			if definition.required then
				error(`[CentralCampGrounding] Missing required camp root {parent:GetFullName()}.{definition.name}`, 2)
			end
			continue
		end
		if not root:IsA(definition.expectedClass) then
			error(
				`[CentralCampGrounding] Expected {root:GetFullName()} to be a {definition.expectedClass} for CENTRAL_CAMP.ROOTS[{index}], got {root.ClassName}`,
				2
			)
		end
		local horizontalTranslation = CFrame.identity
		if definition.alignToCampCenter == true then
			local placementRoot = root:FindFirstChild(definition.placementRootName)
			if placementRoot == nil or not placementRoot:IsA("BasePart") then
				error(
					`[CentralCampGrounding] {root:GetFullName()}.{definition.placementRootName} must be a BasePart for camp-center alignment`,
					2
				)
			end
			horizontalTranslation =
				CFrame.new(center.X - placementRoot.Position.X, 0, center.Y - placementRoot.Position.Z)
		end
		captureRoot(root, center, horizontalTranslation, originalCFrames, alignedCFrames)
	end
	if next(originalCFrames) == nil then
		error("[CentralCampGrounding] No camp parts were configured for grounding", 2)
	end

	local verticalOffset = targetGroundY - CAMP.AUTHORED_GROUND_Y
	local targetCFrames: { [BasePart]: CFrame } = {}
	local verticalTranslation = CFrame.new(0, verticalOffset, 0)
	for part, alignedCFrame in alignedCFrames do
		targetCFrames[part] = verticalTranslation * alignedCFrame
	end
	local state = "Prepared"
	local transaction: any = {}

	function transaction:GetVerticalOffset(): number
		return verticalOffset
	end

	function transaction:Apply()
		if state ~= "Prepared" then
			error(`[CentralCampGrounding] Cannot apply transaction while {state}`, 2)
		end
		for part in originalCFrames do
			if part.Parent == nil then
				error(`[CentralCampGrounding] Camp part {part.Name} was removed before grounding`, 2)
			end
		end
		state = "Applied"
		for part, targetCFrame in targetCFrames do
			part.CFrame = targetCFrame
		end
	end

	function transaction:Rollback()
		if state ~= "Applied" then
			return
		end
		for part, originalCFrame in originalCFrames do
			if part.Parent == nil then
				error(`[CentralCampGrounding] Cannot restore removed camp part {part.Name}`, 2)
			end
			part.CFrame = originalCFrame
		end
		state = "Prepared"
	end

	function transaction:Finalize()
		if state ~= "Applied" then
			error(`[CentralCampGrounding] Cannot finalize transaction while {state}`, 2)
		end
		state = "Finalized"
		table.clear(originalCFrames)
		table.clear(alignedCFrames)
		table.clear(targetCFrames)
	end

	return transaction :: Transaction
end

return table.freeze(CentralCampGrounding)
