--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local OrganicProcessorRules = require(ReplicatedStorage.Shared.Modules.OrganicProcessorRules)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)

type InputValues = OrganicProcessorRules.InputValues

type OutputState = {
	item: BasePart,
	stateConnection: RBXScriptConnection,
	destroyingConnection: RBXScriptConnection,
}

local CONFIG = GameConfig.ORGANIC_PROCESSOR
local INPUT_VALUES: InputValues = CONFIG.INPUT_VALUES :: any
local ATTRIBUTES = CONFIG.ATTRIBUTES
local STATUS = CONFIG.STATUS
local DragReason = Network.DragReason

local OrganicProcessorSystem = {
	Priority = 49,
}

local processor: Model
local hitbox: BasePart
local outputAttachment: Attachment
local fuelBar: BasePart
local fuelBarMaximumSize: Vector3
local fuelBarMaximumCFrame: CFrame
local fuelBarMaximumTransparency = 0
local fuelBarTween: Tween? = nil
local currentFuel = 0
local outputsBySlot: { [number]: OutputState } = {}
local scanSeenItems: { [BasePart]: boolean } = {}
local productionGeneration = 0
local producerRunning = false
local initialized = false

local worldItemOverlapParams = OverlapParams.new()
worldItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
worldItemOverlapParams.RespectCanCollide = false
local intakeItemOverlapParams = OverlapParams.new()
intakeItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
intakeItemOverlapParams.RespectCanCollide = false

local startProducer: () -> ()

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateConfig()
	if
		type(CONFIG.MODEL_NAME) ~= "string"
		or CONFIG.MODEL_NAME == ""
		or type(CONFIG.HITBOX_NAME) ~= "string"
		or CONFIG.HITBOX_NAME == ""
		or type(CONFIG.OUTPUT_ATTACHMENT_NAME) ~= "string"
		or CONFIG.OUTPUT_ATTACHMENT_NAME == ""
		or type(CONFIG.FUEL_BAR_NAME) ~= "string"
		or CONFIG.FUEL_BAR_NAME == ""
		or type(CONFIG.OUTPUT_ITEM_TYPE) ~= "string"
		or CONFIG.OUTPUT_ITEM_TYPE == ""
		or not isFiniteNumber(CONFIG.CAPACITY)
		or CONFIG.CAPACITY <= 0
		or not isFiniteNumber(CONFIG.FUEL_PER_MRE)
		or CONFIG.FUEL_PER_MRE <= 0
		or CONFIG.FUEL_PER_MRE > CONFIG.CAPACITY
		or not isFiniteNumber(CONFIG.PRODUCTION_SECONDS)
		or CONFIG.PRODUCTION_SECONDS <= 0
		or not isFiniteNumber(CONFIG.STUDIO_PRODUCTION_SECONDS)
		or CONFIG.STUDIO_PRODUCTION_SECONDS <= 0
		or not isFiniteNumber(CONFIG.RETRY_SECONDS)
		or CONFIG.RETRY_SECONDS <= 0
		or not isFiniteNumber(CONFIG.INTAKE_SCAN_INTERVAL_SECONDS)
		or CONFIG.INTAKE_SCAN_INTERVAL_SECONDS <= 0
		or not isFiniteNumber(CONFIG.OUTPUT_VERTICAL_STEP_STUDS)
		or CONFIG.OUTPUT_VERTICAL_STEP_STUDS < 0
		or not isFiniteNumber(CONFIG.MAX_OUTPUTS)
		or CONFIG.MAX_OUTPUTS < 1
		or CONFIG.MAX_OUTPUTS % 1 ~= 0
		or not isFiniteNumber(CONFIG.FUEL_BAR_MIN_HEIGHT_STUDS)
		or CONFIG.FUEL_BAR_MIN_HEIGHT_STUDS <= 0
		or not isFiniteNumber(CONFIG.FUEL_BAR_TWEEN_SECONDS)
		or CONFIG.FUEL_BAR_TWEEN_SECONDS < 0
		or not isFiniteNumber(CONFIG.ENEMY_CORPSE_FUEL_VALUE)
		or CONFIG.ENEMY_CORPSE_FUEL_VALUE <= 0
	then
		error("[OrganicProcessorSystem] Organic processor configuration is invalid", 2)
	end

	for itemType, fuelValue in INPUT_VALUES do
		if
			type(itemType) ~= "string"
			or itemType == ""
			or not isFiniteNumber(fuelValue)
			or fuelValue <= 0
			or fuelValue > CONFIG.CAPACITY
		then
			error(`[OrganicProcessorSystem] Invalid input fuel value for {tostring(itemType)}`, 2)
		end
	end

	for name, value in ATTRIBUTES do
		if type(name) ~= "string" or type(value) ~= "string" or value == "" then
			error("[OrganicProcessorSystem] Organic processor attribute configuration is invalid", 2)
		end
	end
	for name, value in STATUS do
		if type(name) ~= "string" or type(value) ~= "string" or value == "" then
			error("[OrganicProcessorSystem] Organic processor status configuration is invalid", 2)
		end
	end
end

local function resolveAuthoredInstances()
	local gameMap = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	local authoredProcessor = if craftArea then craftArea:FindFirstChild(CONFIG.MODEL_NAME) else nil
	if authoredProcessor == nil or not authoredProcessor:IsA("Model") then
		error(
			`[OrganicProcessorSystem] Missing Workspace.{GameConfig.CRAFTING.GAME_MAP_NAME}.{GameConfig.CRAFTING.CRAFT_AREA_NAME}.{CONFIG.MODEL_NAME} Model`,
			2
		)
	end

	local authoredHitbox = authoredProcessor:FindFirstChild(CONFIG.HITBOX_NAME)
	local authoredOutputAttachment = authoredProcessor:FindFirstChild(CONFIG.OUTPUT_ATTACHMENT_NAME)
	local authoredFuelBar = authoredProcessor:FindFirstChild(CONFIG.FUEL_BAR_NAME)
	if authoredHitbox == nil or not authoredHitbox:IsA("BasePart") then
		error(`[OrganicProcessorSystem] Missing {authoredProcessor:GetFullName()}.{CONFIG.HITBOX_NAME} BasePart`, 2)
	elseif authoredOutputAttachment == nil or not authoredOutputAttachment:IsA("Attachment") then
		error(
			`[OrganicProcessorSystem] Missing {authoredProcessor:GetFullName()}.{CONFIG.OUTPUT_ATTACHMENT_NAME} Attachment`,
			2
		)
	elseif authoredFuelBar == nil or not authoredFuelBar:IsA("BasePart") then
		error(`[OrganicProcessorSystem] Missing {authoredProcessor:GetFullName()}.{CONFIG.FUEL_BAR_NAME} BasePart`, 2)
	end

	processor = authoredProcessor
	for _, descendant in processor:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			descendant.ObjectText = CONFIG.PROMPT_OBJECT_TEXT
			descendant.ActionText = CONFIG.PROMPT_ACTION_TEXT
		end
	end
	hitbox = authoredHitbox
	outputAttachment = authoredOutputAttachment
	fuelBar = authoredFuelBar
	fuelBarMaximumSize = fuelBar.Size
	fuelBarMaximumCFrame = fuelBar.CFrame
	fuelBarMaximumTransparency = fuelBar.Transparency
	hitbox.CanCollide = false
	hitbox.CanQuery = true
	worldItemOverlapParams.FilterDescendantsInstances = { WorldItemSystem.GetWorldItemsContainer() }
end

local function setStatus(status: string)
	processor:SetAttribute(ATTRIBUTES.STATUS, status)
end

local function getOutputCount(): number
	local count = 0
	for _ in outputsBySlot do
		count += 1
	end
	return count
end

local function updateReplicatedState()
	processor:SetAttribute(ATTRIBUTES.FUEL, currentFuel)
	processor:SetAttribute(ATTRIBUTES.CAPACITY, CONFIG.CAPACITY)
	processor:SetAttribute(ATTRIBUTES.OUTPUT_COUNT, getOutputCount())
end

local function updateFuelBar(immediate: boolean?)
	local ratio = math.clamp(currentFuel / CONFIG.CAPACITY, 0, 1)
	local size, targetCFrame = OrganicProcessorRules.ResolveFuelBar(
		fuelBarMaximumSize,
		fuelBarMaximumCFrame,
		ratio,
		CONFIG.FUEL_BAR_MIN_HEIGHT_STUDS
	)
	local transparency = if ratio <= 0 then 1 else fuelBarMaximumTransparency

	if fuelBarTween then
		fuelBarTween:Cancel()
		fuelBarTween = nil
	end
	if immediate == true or CONFIG.FUEL_BAR_TWEEN_SECONDS == 0 then
		fuelBar.Size = size
		fuelBar.CFrame = targetCFrame
		fuelBar.Transparency = transparency
		return
	end

	local tween = TweenService:Create(
		fuelBar,
		TweenInfo.new(CONFIG.FUEL_BAR_TWEEN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{
			Size = size,
			CFrame = targetCFrame,
			Transparency = transparency,
		}
	)
	fuelBarTween = tween
	tween.Completed:Once(function()
		if fuelBarTween == tween then
			fuelBarTween = nil
		end
	end)
	tween:Play()
end

local function findFreeOutputSlot(): number?
	for slot = 0, CONFIG.MAX_OUTPUTS - 1 do
		if outputsBySlot[slot] == nil then
			return slot
		end
	end
	return nil
end

local function updateIdleStatus()
	if not RunState.IsActive() or not ShieldGenerator.IsActive() then
		setStatus(STATUS.OFFLINE)
	elseif findFreeOutputSlot() == nil then
		setStatus(STATUS.OUTPUT_FULL)
	elseif currentFuel < CONFIG.FUEL_PER_MRE then
		setStatus(STATUS.NEEDS_INPUT)
	else
		setStatus(STATUS.PROCESSING)
	end
end

local function releaseOutputSlot(slot: number, item: BasePart)
	local outputState = outputsBySlot[slot]
	if outputState == nil or outputState.item ~= item then
		return
	end
	outputsBySlot[slot] = nil
	outputState.stateConnection:Disconnect()
	outputState.destroyingConnection:Disconnect()
	if item.Parent ~= nil then
		item:SetAttribute(ATTRIBUTES.OUTPUT_SLOT, nil)
		item:SetAttribute(ATTRIBUTES.OUTPUT_MARKER, nil)
	end
	updateReplicatedState()
	updateIdleStatus()
	startProducer()
end

local function trackOutput(slot: number, item: BasePart)
	item:SetAttribute(ATTRIBUTES.OUTPUT_SLOT, slot)
	item:SetAttribute(ATTRIBUTES.OUTPUT_MARKER, true)

	local stateConnection: RBXScriptConnection
	local destroyingConnection: RBXScriptConnection
	stateConnection = item:GetAttributeChangedSignal("State"):Connect(function()
		if item:GetAttribute("State") ~= "World" then
			releaseOutputSlot(slot, item)
		end
	end)
	destroyingConnection = item.Destroying:Connect(function()
		releaseOutputSlot(slot, item)
	end)
	outputsBySlot[slot] = {
		item = item,
		stateConnection = stateConnection,
		destroyingConnection = destroyingConnection,
	}
	updateReplicatedState()
end

local function spawnOutput(slot: number): boolean
	local outputCFrame =
		OrganicProcessorRules.GetOutputCFrame(outputAttachment.WorldCFrame, slot, CONFIG.OUTPUT_VERTICAL_STEP_STUDS)
	if outputCFrame == nil then
		return false
	end

	local item = WorldItemSystem.SpawnConsumable(CONFIG.OUTPUT_ITEM_TYPE, outputCFrame.Position)
	if item == nil then
		return false
	end
	if not WorldItemSystem.SetItemCFrame(item, outputCFrame) then
		WorldItemSystem.DestroyItem(item)
		return false
	end
	item.AssemblyLinearVelocity = Vector3.zero
	item.AssemblyAngularVelocity = Vector3.zero
	item.Anchored = true
	trackOutput(slot, item)
	return true
end

local function runProducer(generation: number)
	local productionSeconds = if RunService:IsStudio()
		then CONFIG.STUDIO_PRODUCTION_SECONDS
		else CONFIG.PRODUCTION_SECONDS

	while generation == productionGeneration and RunState.IsActive() and ShieldGenerator.IsActive() do
		local outputSlot = findFreeOutputSlot()
		if outputSlot == nil then
			break
		end
		if OrganicProcessorRules.ConsumeProductionFuel(currentFuel, CONFIG.FUEL_PER_MRE) == nil then
			break
		end

		setStatus(STATUS.PROCESSING)
		task.wait(productionSeconds)
		if generation ~= productionGeneration or not RunState.IsActive() or not ShieldGenerator.IsActive() then
			break
		end

		outputSlot = findFreeOutputSlot()
		local remainingFuel = OrganicProcessorRules.ConsumeProductionFuel(currentFuel, CONFIG.FUEL_PER_MRE)
		if outputSlot == nil or remainingFuel == nil then
			continue
		end
		currentFuel = remainingFuel
		updateReplicatedState()
		updateFuelBar()
		if not spawnOutput(outputSlot) then
			currentFuel += CONFIG.FUEL_PER_MRE
			updateReplicatedState()
			updateFuelBar()
			warn(`[OrganicProcessorSystem] Could not produce {CONFIG.OUTPUT_ITEM_TYPE}; retrying`)
			task.wait(CONFIG.RETRY_SECONDS)
		end
	end

	if generation == productionGeneration then
		producerRunning = false
		updateIdleStatus()
		-- A fuel/output change can arrive during the final yield boundary.
		task.defer(startProducer)
	end
end

startProducer = function()
	if
		producerRunning
		or not RunState.IsActive()
		or not ShieldGenerator.IsActive()
		or findFreeOutputSlot() == nil
		or OrganicProcessorRules.ConsumeProductionFuel(currentFuel, CONFIG.FUEL_PER_MRE) == nil
	then
		updateIdleStatus()
		return
	end

	producerRunning = true
	local generation = productionGeneration
	task.spawn(runProducer, generation)
end

local function resolveInputValue(item: BasePart): number?
	local storedKind = item:GetAttribute("StoredKind")
	return OrganicProcessorRules.ResolveInputValue(
		WorldItemSystem.GetItemType(item),
		if type(storedKind) == "string" then storedKind else nil,
		INPUT_VALUES,
		CONFIG.ENEMY_CORPSE_FUEL_VALUE
	)
end

local function overlapsIntake(item: BasePart): boolean
	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil or not root:IsDescendantOf(Workspace) then
		return false
	end
	intakeItemOverlapParams.FilterDescendantsInstances = { root }
	return #Workspace:GetPartBoundsInBox(hitbox.CFrame, hitbox.Size, intakeItemOverlapParams) > 0
end

local function tryClaimInput(item: BasePart, contactConfirmed: boolean): boolean
	local inputValue = resolveInputValue(item)
	if
		not ShieldGenerator.IsActive()
		or Workspace:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) == false
		or item:GetAttribute("OpeningRequiredFuel") == true
		or (item:GetAttribute("OpeningRequiredCoal") == true and BraceletOnboardingSystem.HasUnfundedDemand())
		or inputValue == nil
		or not OrganicProcessorRules.CanAcceptFuel(currentFuel, CONFIG.CAPACITY, inputValue)
		or (not contactConfirmed and not overlapsIntake(item))
	then
		return false
	end

	local itemType = WorldItemSystem.GetItemType(item)
	if itemType == nil or not WorldItemSystem.TryLockWorldItem(item, itemType) then
		return false
	end
	if not WorldItemSystem.DestroyItem(item) then
		WorldItemSystem.UnlockWorldItem(item)
		return false
	end

	currentFuel += inputValue
	updateReplicatedState()
	updateFuelBar()
	startProducer()
	return true
end

local function onItemReleased(_player: Player, item: BasePart, _position: Vector3, reason: number)
	if reason == DragReason.None and overlapsIntake(item) then
		tryClaimInput(item, true)
	end
end

local function onDragPositionChanged(player: Player, item: BasePart, _position: Vector3, _targetPosition: Vector3)
	-- This callback runs after WorldItemSystem applies its server raycast/clamp. Only the
	-- resulting physical overlap may finish an insertion; the requested target is untrusted.
	if not ShieldGenerator.IsActive() or resolveInputValue(item) == nil or not overlapsIntake(item) then
		return
	end

	local revision = item:GetAttribute("Revision")
	if type(revision) == "number" then
		WorldItemSystem.EndDrag(player, revision, nil)
	end
end

local function scanIntake()
	table.clear(scanSeenItems)
	for _, part in Workspace:GetPartBoundsInBox(hitbox.CFrame, hitbox.Size, worldItemOverlapParams) do
		local item = WorldItemSystem.ResolveItemHandle(part)
		if item and not scanSeenItems[item] then
			scanSeenItems[item] = true
			tryClaimInput(item, true)
		end
	end
end

local function clearOutputs()
	local items: { BasePart } = {}
	for _, outputState in outputsBySlot do
		table.insert(items, outputState.item)
	end
	for _, item in items do
		WorldItemSystem.DestroyItem(item)
	end
	if next(outputsBySlot) ~= nil then
		for slot, outputState in outputsBySlot do
			outputState.stateConnection:Disconnect()
			outputState.destroyingConnection:Disconnect()
			outputsBySlot[slot] = nil
		end
	end
end

local function resetForRun()
	productionGeneration += 1
	producerRunning = false
	clearOutputs()
	currentFuel = 0
	updateReplicatedState()
	updateFuelBar(true)
	updateIdleStatus()
	startProducer()
end

function OrganicProcessorSystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	resolveAuthoredInstances()
	currentFuel = 0
	updateReplicatedState()
	updateFuelBar(true)
	setStatus(STATUS.OFFLINE)

	WorldItemSystem.OnItemReleased(onItemReleased)
	WorldItemSystem.ConnectDragPositionChanged(onDragPositionChanged)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			resetForRun()
		else
			productionGeneration += 1
			producerRunning = false
			setStatus(STATUS.OFFLINE)
		end
	end)
	ShieldGenerator.OnPowerChanged(function(active, _hasEverActivated)
		productionGeneration += 1
		producerRunning = false
		if active and RunState.IsActive() then
			updateIdleStatus()
			startProducer()
		else
			setStatus(STATUS.OFFLINE)
		end
	end)
end

function OrganicProcessorSystem.Start()
	if RunState.IsActive() then
		resetForRun()
	end
	while true do
		task.wait(CONFIG.INTAKE_SCAN_INTERVAL_SECONDS)
		if RunState.IsActive() and ShieldGenerator.IsActive() then
			scanIntake()
		end
	end
end

return OrganicProcessorSystem
