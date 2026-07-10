--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

local MapRevealSystem = {
	Priority = 50,
}

local STARTING_LEVEL = GameConfig.GENERATOR.STARTING_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS

local boundaryModels: { [number]: Model } = {}
local highestRevealedLevel = STARTING_LEVEL

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[MapRevealSystem] Missing required instance {parent:GetFullName()}.{name}`, 2)
	end
	return child
end

local function expectModel(parent: Instance, name: string): Model
	local child = expectChild(parent, name)
	if not child:IsA("Model") then
		error(`[MapRevealSystem] Expected {child:GetFullName()} to be a Model, got {child.ClassName}`, 2)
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

local function setBoundaryEnabled(boundaryModel: Model, isEnabled: boolean)
	for _, descendant in boundaryModel:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Transparency = if isEnabled then 0 else 1
			descendant.CanCollide = isEnabled
			descendant.CanQuery = isEnabled
			descendant.CanTouch = isEnabled
		end
	end
end

local function applyRevealLevel(level: number)
	highestRevealedLevel = math.max(highestRevealedLevel, math.clamp(level, STARTING_LEVEL, MAX_LEVEL))
	for boundaryLevel, boundaryModel in boundaryModels do
		setBoundaryEnabled(boundaryModel, boundaryLevel == highestRevealedLevel)
	end
end

function MapRevealSystem.Init()
	local gameMap = expectChild(Workspace, "GameMap")
	if not gameMap:IsA("Folder") and not gameMap:IsA("Model") then
		error(`[MapRevealSystem] Expected {gameMap:GetFullName()} to be a Folder or Model, got {gameMap.ClassName}`, 2)
	end
	local revealRegions = expectChild(gameMap, "RevealRegions")
	local mapBoundaries = expectChild(gameMap, "MapBoundaries")

	for level = STARTING_LEVEL, MAX_LEVEL do
		local levelName = `Level{level}`
		local guide = expectChild(revealRegions, levelName)
		for _, guidePart in collectParts(guide, guide:GetFullName()) do
			guidePart.Transparency = 1
			guidePart.CanCollide = false
			guidePart.CanQuery = false
			guidePart.CanTouch = false
		end

		local boundaryModel = expectModel(mapBoundaries, levelName)
		collectParts(boundaryModel, boundaryModel:GetFullName())
		boundaryModels[level] = boundaryModel
	end

	applyRevealLevel(ShieldGenerator.GetLevel())
	ShieldGenerator.OnLevelChanged(applyRevealLevel)
end

return MapRevealSystem
