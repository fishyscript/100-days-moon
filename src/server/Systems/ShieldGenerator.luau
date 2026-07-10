--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type GeneratorLevelConfig = {
	fuelRequirement: number,
	shieldRadius: number,
	drainPercentPerSecond: number,
}

type OreConfig = {
	fuelValue: number,
}

local ShieldGenerator = {
	Priority = 40,
}

local LEVEL_CONFIGS: { [number]: GeneratorLevelConfig } = GameConfig.GENERATOR.LEVELS :: any
local ORE_CONFIGS: { [string]: OreConfig } = GameConfig.ORES :: any
local STARTING_LEVEL = GameConfig.GENERATOR.STARTING_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local MIN_FUEL_PERCENT = 0
local MAX_FUEL_PERCENT = GameConfig.GENERATOR.MAX_FUEL_PERCENT
local DRAIN_INTERVAL_SECONDS = GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS
local INTAKE_SCAN_INTERVAL_SECONDS = GameConfig.GENERATOR.INTAKE_SCAN_INTERVAL_SECONDS

local currentLevel = STARTING_LEVEL
local fuelPercent = GameConfig.GENERATOR.STARTING_FUEL_PERCENT
local generatorMarker: BasePart? = nil
local fuelIntake: BasePart? = nil
local shieldVisual: BasePart? = nil
local shieldOrigin: Attachment? = nil
local activeShieldTransparency = 0
local levelChanged = Instance.new("BindableEvent")

local singleItemOverlapParams = OverlapParams.new()
singleItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
singleItemOverlapParams.MaxParts = 1
local worldItemOverlapParams = OverlapParams.new()
worldItemOverlapParams.FilterType = Enum.RaycastFilterType.Include

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[ShieldGenerator] Missing required instance {parent:GetFullName()}.{name}`, 2)
	end
	return child
end

local function expectModel(parent: Instance, name: string): Model
	local child = expectChild(parent, name)
	if not child:IsA("Model") then
		error(`[ShieldGenerator] Expected {child:GetFullName()} to be a Model, got {child.ClassName}`, 2)
	end
	return child
end

local function expectBasePart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[ShieldGenerator] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 2)
	end
	return child
end

local function getLevelConfig(level: number): GeneratorLevelConfig
	local levelConfig = LEVEL_CONFIGS[level]
	if levelConfig == nil then
		error(`[ShieldGenerator] Missing generator config for level {level}`, 2)
	end
	return levelConfig
end

local function getGeneratorMarker(): BasePart
	local marker = generatorMarker
	if marker == nil then
		error("[ShieldGenerator] Init must run before using generator state", 2)
	end
	return marker
end

local function getFuelIntake(): BasePart
	local intake = fuelIntake
	if intake == nil then
		error("[ShieldGenerator] Init must run before using the fuel intake", 2)
	end
	return intake
end

local function getShieldVisual(): BasePart
	local visual = shieldVisual
	if visual == nil then
		error("[ShieldGenerator] Init must run before using the shield visual", 2)
	end
	return visual
end

local function getShieldCenter(): Vector3
	local origin = shieldOrigin
	if origin then
		return origin.WorldPosition
	end
	return getGeneratorMarker().Position
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function applyReplicatedState(resizeShield: boolean)
	local marker = getGeneratorMarker()
	local visual = getShieldVisual()
	local levelConfig = getLevelConfig(currentLevel)
	local isActive = fuelPercent > MIN_FUEL_PERCENT

	marker:SetAttribute("Level", currentLevel)
	marker:SetAttribute("FuelPercent", fuelPercent)
	marker:SetAttribute("ShieldRadius", levelConfig.shieldRadius)
	marker:SetAttribute("IsActive", isActive)

	if resizeShield then
		local diameter = levelConfig.shieldRadius * 2
		visual.Size = Vector3.new(diameter, diameter, diameter)
		visual.CFrame = CFrame.new(getShieldCenter())
	end
	visual.Transparency = if isActive then activeShieldTransparency else 1
end

local function validateConfig()
	if STARTING_LEVEL < 1 or MAX_LEVEL < STARTING_LEVEL then
		error("[ShieldGenerator] Generator level range is invalid", 2)
	end
	if DRAIN_INTERVAL_SECONDS <= 0 then
		error("[ShieldGenerator] Drain interval must be positive", 2)
	end
	if INTAKE_SCAN_INTERVAL_SECONDS <= 0 then
		error("[ShieldGenerator] Intake scan interval must be positive", 2)
	end

	for level = STARTING_LEVEL, MAX_LEVEL do
		local levelConfig = getLevelConfig(level)
		if levelConfig.shieldRadius <= 0 or levelConfig.drainPercentPerSecond < 0 then
			error(`[ShieldGenerator] Invalid radius or drain rate for level {level}`, 2)
		end
		if level < MAX_LEVEL and levelConfig.fuelRequirement <= 0 then
			error(`[ShieldGenerator] Fuel requirement for level {level} must be positive`, 2)
		end
	end
end

local function overlapsFuelIntake(item: BasePart): boolean
	local intake = getFuelIntake()
	singleItemOverlapParams.FilterDescendantsInstances = { item }
	return #Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, singleItemOverlapParams) > 0
end

local function getFuelValue(itemType: string): number?
	local oreConfig = ORE_CONFIGS[itemType]
	if oreConfig == nil or not isFinite(oreConfig.fuelValue) or oreConfig.fuelValue <= 0 then
		return nil
	end
	return oreConfig.fuelValue
end

local function tryConsumeFuelItem(item: BasePart, overlapConfirmed: boolean)
	if not RunState.IsActive() or currentLevel >= MAX_LEVEL then
		return
	end

	local itemType = item:GetAttribute("ItemType")
	if type(itemType) ~= "string" or getFuelValue(itemType) == nil then
		return
	end
	if not overlapConfirmed and not overlapsFuelIntake(item) then
		return
	end

	local consumedItemType = WorldItemSystem.ConsumeWorldItem(item)
	if consumedItemType == nil then
		return
	end
	local fuelValue = getFuelValue(consumedItemType)
	if fuelValue ~= nil then
		ShieldGenerator.AddFuel(fuelValue)
	end
end

local function consumeOverlappingFuelItems()
	if not RunState.IsActive() or currentLevel >= MAX_LEVEL then
		return
	end

	local intake = getFuelIntake()
	for _, item in Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, worldItemOverlapParams) do
		if currentLevel >= MAX_LEVEL then
			return
		end
		tryConsumeFuelItem(item, true)
	end
end

function ShieldGenerator.AddFuel(amount: number)
	if not isFinite(amount) or amount <= 0 or currentLevel >= MAX_LEVEL then
		return
	end

	local levelConfig = getLevelConfig(currentLevel)
	local addedPercent = amount / levelConfig.fuelRequirement * MAX_FUEL_PERCENT
	local nextFuelPercent = fuelPercent + addedPercent
	if nextFuelPercent >= MAX_FUEL_PERCENT then
		currentLevel += 1
		fuelPercent = if currentLevel == MAX_LEVEL then MAX_FUEL_PERCENT else GameConfig.GENERATOR.STARTING_FUEL_PERCENT
		applyReplicatedState(true)
		levelChanged:Fire(currentLevel)
		return
	end

	fuelPercent = math.clamp(nextFuelPercent, MIN_FUEL_PERCENT, MAX_FUEL_PERCENT)
	applyReplicatedState(false)
end

function ShieldGenerator.GetLevel(): number
	return currentLevel
end

function ShieldGenerator.IsActive(): boolean
	return fuelPercent > MIN_FUEL_PERCENT
end

function ShieldGenerator.IsPositionInsideActiveShield(position: Vector3): boolean
	if not ShieldGenerator.IsActive() then
		return false
	end
	if generatorMarker == nil then
		return false
	end
	return (position - getShieldCenter()).Magnitude <= getLevelConfig(currentLevel).shieldRadius
end

function ShieldGenerator.OnLevelChanged(callback: (number) -> ())
	return levelChanged.Event:Connect(callback)
end

function ShieldGenerator.Init()
	validateConfig()

	local gameMap = expectChild(Workspace, "GameMap")
	if not gameMap:IsA("Folder") and not gameMap:IsA("Model") then
		error(`[ShieldGenerator] Expected {gameMap:GetFullName()} to be a Folder or Model, got {gameMap.ClassName}`, 2)
	end
	local marker = expectBasePart(gameMap, "GeneratorMarker")
	local generator = expectModel(gameMap, "Generator")
	local root = expectBasePart(generator, "Root")
	local origin = expectChild(root, "ShieldOrigin")
	if not origin:IsA("Attachment") then
		error(`[ShieldGenerator] Expected {origin:GetFullName()} to be an Attachment, got {origin.ClassName}`, 2)
	end
	local intake = expectBasePart(generator, "FuelIntake")
	local visual = expectBasePart(gameMap, "ShieldVisual")
	intake.Size = GameConfig.GENERATOR.INTAKE_SIZE
	intake.CFrame = root.CFrame * CFrame.new(GameConfig.GENERATOR.INTAKE_OFFSET)
	intake.CanCollide = false
	intake.CanQuery = false
	intake.CanTouch = true
	visual.CanCollide = false
	visual.CanQuery = false
	visual.CanTouch = false

	generatorMarker = marker
	fuelIntake = intake
	shieldVisual = visual
	shieldOrigin = origin
	activeShieldTransparency = visual.Transparency
	currentLevel = STARTING_LEVEL
	fuelPercent = GameConfig.GENERATOR.STARTING_FUEL_PERCENT
	applyReplicatedState(true)

	worldItemOverlapParams.FilterDescendantsInstances = { WorldItemSystem.GetWorldItemsContainer() }
	intake.Touched:Connect(function(otherPart)
		tryConsumeFuelItem(otherPart, true)
	end)
	WorldItemSystem.ConnectDragPositionChanged(function(_player: Player, draggedItem: BasePart, _position: Vector3)
		tryConsumeFuelItem(draggedItem, false)
	end)
end

function ShieldGenerator.Start()
	task.spawn(function()
		while true do
			task.wait(INTAKE_SCAN_INTERVAL_SECONDS)
			consumeOverlappingFuelItems()
		end
	end)

	while true do
		task.wait(DRAIN_INTERVAL_SECONDS)
		if RunState.IsActive() and currentLevel < MAX_LEVEL and fuelPercent > MIN_FUEL_PERCENT then
			local drain = getLevelConfig(currentLevel).drainPercentPerSecond * DRAIN_INTERVAL_SECONDS
			fuelPercent = math.max(MIN_FUEL_PERCENT, fuelPercent - drain)
			applyReplicatedState(false)
		end
	end
end

return ShieldGenerator
