--!strict

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local GrinderIntakeRules = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CraftingSystem = require(script.Parent.CraftingSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type GrindableDefinition = {
	materialId: string,
	yieldCount: number,
}

type ResourceDefinition = {
	pickupItemTypes: {
		Fragment: string,
		Chunk: string,
	},
}

type YieldByForm = {
	Fragment: number,
	Chunk: number,
}

type ProcessState = {
	item: BasePart,
	player: Player,
	definition: GrindableDefinition,
	originalAnchored: boolean,
	originalCollisionGroups: { [BasePart]: string },
}

local CONFIG = GameConfig.CRAFTING.GRINDER
local CAPTURE_ZONE = CONFIG.CAPTURE_ZONE
local GRINDABLE_ITEMS: { [string]: GrindableDefinition } = CONFIG.ITEMS :: any
local RESOURCE_ORDER: { string } = GameConfig.MINING.RESOURCE_ORDER :: any
local RESOURCE_DEFINITIONS: { [string]: ResourceDefinition } = GameConfig.MINING.RESOURCES :: any
local YIELD_BY_FORM: YieldByForm = CONFIG.YIELD_BY_FORM :: any
local DragReason = Network.DragReason
-- RescueSystem assigns every character part to this group before GrinderSystem initializes.
local PLAYER_COLLISION_GROUP = "RunPlayers"
local PROCESSING_ITEM_COLLISION_GROUP = "GrinderItems"

local GrinderSystem = {
	Priority = 48,
}

local grinder: Model
local visualHitbox: BasePart
-- The loose-ore capture zone around the whole grinder, fixed at Init from its rest pose.
local captureZoneCFrame: CFrame
local captureZoneSize: Vector3
local collisionContainer: Instance
local collisionParts: { BasePart } = {}
local restPivot: CFrame
local grinderSoundTemplate: Sound
local activeGrinderSound: Sound? = nil
local activeProcess: ProcessState? = nil
local processQueue: { ProcessState } = {}
local processQueueHead = 1
local claimedItems: { [BasePart]: boolean } = {}
local scanSeenItems: { [BasePart]: boolean } = {}
local visualOverlapParams = OverlapParams.new()
visualOverlapParams.FilterType = Enum.RaycastFilterType.Include
visualOverlapParams.RespectCanCollide = false
local worldItemOverlapParams = OverlapParams.new()
worldItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
worldItemOverlapParams.RespectCanCollide = false

local startNextProcess: () -> ()

local function isPositiveInteger(value: number): boolean
	return value == value and value < math.huge and value > 0 and value % 1 == 0
end

local function validateConfig()
	if
		CONFIG.MODEL_NAME == ""
		or CONFIG.VISUAL_HITBOX_NAME == ""
		or CONFIG.COLLISION_CONTAINER_NAME == ""
		or CONFIG.SOUND_NAME == ""
		or CONFIG.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME == ""
		or CONFIG.INTAKE_SCAN_INTERVAL_SECONDS <= 0
		or CONFIG.PROCESS_SECONDS <= 0
		or CONFIG.SHAKE_AMPLITUDE_STUDS <= 0
		or CONFIG.SHAKE_FREQUENCY_HZ <= 0
		or CONFIG.ACTIVE_TRANSPARENCY < 0
		or CONFIG.ACTIVE_TRANSPARENCY >= 1
		or CONFIG.INTAKE_HEIGHT_STUDS <= 0
		or CONFIG.TRAY_WALL_THICKNESS_STUDS <= 0
		or CONFIG.TRAY_WALL_HEIGHT_STUDS <= 0
	then
		error("[GrinderSystem] Grinder configuration is invalid", 2)
	end
	for _, value in { CAPTURE_ZONE.MARGIN_STUDS, CAPTURE_ZONE.HEIGHT_ABOVE_STUDS, CAPTURE_ZONE.DEPTH_BELOW_STUDS } do
		if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
			error("[GrinderSystem] Grinder capture zone sizes must be finite and non-negative", 2)
		end
	end
	if
		type(YIELD_BY_FORM.Fragment) ~= "number"
		or not isPositiveInteger(YIELD_BY_FORM.Fragment)
		or type(YIELD_BY_FORM.Chunk) ~= "number"
		or not isPositiveInteger(YIELD_BY_FORM.Chunk)
	then
		error("[GrinderSystem] Grinder pickup-form yields are invalid", 2)
	end

	for itemType, definition in GRINDABLE_ITEMS do
		if
			type(itemType) ~= "string"
			or itemType == ""
			or type(definition) ~= "table"
			or type(definition.materialId) ~= "string"
			or CraftingCatalog.GetMaterial(definition.materialId) == nil
			or type(definition.yieldCount) ~= "number"
			or not isPositiveInteger(definition.yieldCount)
		then
			error(`[GrinderSystem] Invalid grindable definition for {tostring(itemType)}`, 2)
		end
	end

	local expectedItemTypes: { [string]: boolean } = {}
	local function validateResourcePickup(itemType: string, materialId: string, expectedYield: number)
		if expectedItemTypes[itemType] then
			error(`[GrinderSystem] Duplicate configured resource pickup {itemType}`, 2)
		end
		expectedItemTypes[itemType] = true
		local definition = GRINDABLE_ITEMS[itemType]
		if definition == nil or definition.materialId ~= materialId or definition.yieldCount ~= expectedYield then
			error(`[GrinderSystem] {itemType} must produce {expectedYield} {materialId} crafting material`, 2)
		end
	end

	for _, materialId in RESOURCE_ORDER do
		local resource = RESOURCE_DEFINITIONS[materialId]
		if resource == nil then
			error(`[GrinderSystem] Missing mining resource definition for {materialId}`, 2)
		end
		validateResourcePickup(resource.pickupItemTypes.Fragment, materialId, YIELD_BY_FORM.Fragment)
		validateResourcePickup(resource.pickupItemTypes.Chunk, materialId, YIELD_BY_FORM.Chunk)
	end
	for itemType in GRINDABLE_ITEMS do
		if not expectedItemTypes[itemType] then
			error(`[GrinderSystem] Unexpected grindable item {itemType}`, 2)
		end
	end
end

local function configureCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PROCESSING_ITEM_COLLISION_GROUP)
	end)
	PhysicsService:CollisionGroupSetCollidable(PROCESSING_ITEM_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(PROCESSING_ITEM_COLLISION_GROUP, "Default", true)
	PhysicsService:CollisionGroupSetCollidable(PROCESSING_ITEM_COLLISION_GROUP, PROCESSING_ITEM_COLLISION_GROUP, true)
end

local function configureDecorativeQueries(model: Model, blockers: Instance)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and not descendant.CanCollide and not descendant:IsDescendantOf(blockers) then
			-- Decorative mesh hulls cover the tray opening even when they do not collide.
			-- The Collision container retains the floor, walls and body obstruction queries.
			descendant.CanQuery = false
		end
	end
end

local function resolveAuthoredInstances()
	local gameMap = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	local authoredGrinder = if craftArea then craftArea:FindFirstChild(CONFIG.MODEL_NAME) else nil
	local authoredVisualHitbox = if authoredGrinder
		then authoredGrinder:FindFirstChild(CONFIG.VISUAL_HITBOX_NAME)
		else nil
	local authoredCollisionContainer = if authoredGrinder
		then authoredGrinder:FindFirstChild(CONFIG.COLLISION_CONTAINER_NAME)
		else nil
	if authoredGrinder == nil or not authoredGrinder:IsA("Model") then
		error("[GrinderSystem] Missing Workspace.GameMap.CraftArea.Grinder Model", 2)
	elseif authoredVisualHitbox == nil or not authoredVisualHitbox:IsA("BasePart") then
		error("[GrinderSystem] Missing Grinder.VisualHitbox BasePart", 2)
	elseif authoredCollisionContainer == nil then
		error("[GrinderSystem] Missing Grinder.Collision container", 2)
	end
	local authoredSound = SoundService:FindFirstChild(CONFIG.SOUND_NAME)
	if authoredSound == nil or not authoredSound:IsA("Sound") then
		error(`[GrinderSystem] Missing SoundService.{CONFIG.SOUND_NAME} Sound`, 2)
	end

	grinder = authoredGrinder
	for _, descendant in grinder:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			descendant.ObjectText = CONFIG.PROMPT_OBJECT_TEXT
			descendant.ActionText = CONFIG.PROMPT_ACTION_TEXT
		end
	end
	visualHitbox = authoredVisualHitbox
	collisionContainer = authoredCollisionContainer
	grinderSoundTemplate = authoredSound
	restPivot = grinder:GetPivot()
	if grinder.PrimaryPart == nil then
		error("[GrinderSystem] Grinder must have a PrimaryPart for positional audio", 2)
	end
	visualHitbox.CanCollide = false
	visualHitbox.CanTouch = false
	visualHitbox.CanQuery = false
	configureDecorativeQueries(grinder, collisionContainer)
	local hopper = grinder:FindFirstChild(CONFIG.TRAY_CONTAINER_NAME)
	local floor = if hopper then hopper:FindFirstChild(CONFIG.TRAY_FLOOR_NAME, true) else nil
	if floor == nil or not floor:IsA("BasePart") then
		error("[GrinderSystem] Missing measured authored hopper floor", 2)
	end
	local trayFrame = floor.CFrame
	local traySize = floor.Size
	local floorTop = traySize.Y * 0.5
	visualHitbox.Size = Vector3.new(traySize.X, CONFIG.INTAKE_HEIGHT_STUDS, traySize.Z)
	visualHitbox.CFrame = trayFrame * CFrame.new(0, floorTop + CONFIG.INTAKE_HEIGHT_STUDS * 0.5, 0)
	local function configureTrayPart(name: string, size: Vector3, offset: Vector3)
		local existing = collisionContainer:FindFirstChild(name)
		local part: BasePart
		if existing and existing:IsA("BasePart") then
			part = existing
		else
			part = Instance.new("Part")
			part.Name = name
			part.Parent = collisionContainer
		end
		part.Size = size
		part.CFrame = trayFrame * CFrame.new(offset)
		part.Anchored = true
		part.Transparency = 1
		part.CanCollide = true
		part.CanQuery = true
		part.CanTouch = true
		part.CollisionGroup = PROCESSING_ITEM_COLLISION_GROUP
	end
	local thickness = CONFIG.TRAY_WALL_THICKNESS_STUDS
	local height = CONFIG.TRAY_WALL_HEIGHT_STUDS
	configureTrayPart("IntakeFloor", traySize, Vector3.zero)
	configureTrayPart(
		"IntakeLeft",
		Vector3.new(thickness, height, traySize.Z),
		Vector3.new(-traySize.X * 0.5 - thickness * 0.5, floorTop + height * 0.5, 0)
	)
	configureTrayPart(
		"IntakeRight",
		Vector3.new(thickness, height, traySize.Z),
		Vector3.new(traySize.X * 0.5 + thickness * 0.5, floorTop + height * 0.5, 0)
	)
	configureTrayPart(
		"IntakeRear",
		Vector3.new(traySize.X, height, thickness),
		Vector3.new(0, floorTop + height * 0.5, traySize.Z * 0.5 + thickness * 0.5)
	)

	table.clear(collisionParts)
	if collisionContainer:IsA("BasePart") then
		table.insert(collisionParts, collisionContainer)
	end
	for _, descendant in collisionContainer:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(collisionParts, descendant)
		end
	end
	if #collisionParts == 0 then
		error("[GrinderSystem] Grinder.Collision must contain at least one BasePart", 2)
	end
	for _, collisionPart in collisionParts do
		collisionPart.CanQuery = true
		collisionPart.CanTouch = true
	end

	-- After the tray is measured, while the model is at rest: the processing shake never moves it.
	local boundsCFrame, boundsSize = grinder:GetBoundingBox()
	local zoneCFrame, zoneSize = GrinderIntakeRules.ResolveCaptureZone(
		boundsCFrame,
		boundsSize,
		CAPTURE_ZONE.MARGIN_STUDS,
		CAPTURE_ZONE.HEIGHT_ABOVE_STUDS,
		CAPTURE_ZONE.DEPTH_BELOW_STUDS
	)
	if zoneCFrame == nil or zoneSize == nil then
		error("[GrinderSystem] Could not resolve the grinder capture zone from its bounding box", 2)
	end
	captureZoneCFrame = zoneCFrame
	captureZoneSize = zoneSize
	if zoneCFrame.UpVector.Y < 0.99 then
		-- GetBoundingBox follows the PrimaryPart; a tilted one would turn the roof allowance sideways.
		warn("[GrinderSystem] The grinder's PrimaryPart is tilted; its capture zone is tilted with it")
	end

	worldItemOverlapParams.FilterDescendantsInstances = { WorldItemSystem.GetWorldItemsContainer() }
end

local function getItemDefinition(item: BasePart): (string?, GrindableDefinition?)
	local itemType = WorldItemSystem.GetItemType(item)
	return itemType, if itemType then GRINDABLE_ITEMS[itemType] else nil
end

local function overlapsVisualCapture(item: BasePart): boolean
	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil or not root:IsDescendantOf(Workspace) then
		return false
	end
	visualOverlapParams.FilterDescendantsInstances = { item }
	return #Workspace:GetPartBoundsInBox(visualHitbox.CFrame, visualHitbox.Size, visualOverlapParams) > 0
end

-- Loose ore anywhere around the machine, the roof included, not only in the tray.
local function overlapsCaptureZone(item: BasePart): boolean
	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil or not root:IsDescendantOf(Workspace) then
		return false
	end
	visualOverlapParams.FilterDescendantsInstances = { item }
	return #Workspace:GetPartBoundsInBox(captureZoneCFrame, captureZoneSize, visualOverlapParams) > 0
end

local function resolveContributor(item: BasePart, preferredPlayer: Player?): Player?
	local player = preferredPlayer or WorldItemSystem.GetLastInteractor(item)
	if player == nil or player.Parent ~= Players or not RunState.IsPlayerAliveInRun(player) then
		return nil
	end
	return player
end

local function applyProcessingCollisionGroup(item: BasePart): { [BasePart]: string }?
	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil or not root:IsDescendantOf(Workspace) then
		return nil
	end

	local originalCollisionGroups: { [BasePart]: string } = {}
	local function applyToPart(part: BasePart)
		originalCollisionGroups[part] = part.CollisionGroup
		part.CollisionGroup = PROCESSING_ITEM_COLLISION_GROUP
	end

	if root:IsA("BasePart") then
		applyToPart(root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			applyToPart(descendant)
		end
	end
	return if next(originalCollisionGroups) ~= nil then originalCollisionGroups else nil
end

local function restoreCollisionGroups(originalCollisionGroups: { [BasePart]: string })
	for part, collisionGroup in originalCollisionGroups do
		if part.Parent ~= nil then
			part.CollisionGroup = collisionGroup
		end
	end
	table.clear(originalCollisionGroups)
end

local function restoreProcessingState(process: ProcessState)
	restoreCollisionGroups(process.originalCollisionGroups)
	if process.item.Parent ~= nil then
		process.item:SetAttribute(CONFIG.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME, nil)
		process.item.AssemblyLinearVelocity = Vector3.zero
		process.item.AssemblyAngularVelocity = Vector3.zero
		process.item.Anchored = process.originalAnchored
	end
end

local function moveItemIntoGrinder(item: BasePart): boolean
	local targetCFrame = CFrame.new(visualHitbox.Position) * item.CFrame.Rotation
	if not WorldItemSystem.SetItemCFrame(item, targetCFrame) then
		return false
	end
	item.AssemblyLinearVelocity = Vector3.zero
	item.AssemblyAngularVelocity = Vector3.zero
	item.Anchored = true
	return true
end

local function stopGrinderSound()
	local sound = activeGrinderSound
	activeGrinderSound = nil
	if sound then
		sound:Stop()
		sound:Destroy()
	end
end

local function startGrinderSound()
	stopGrinderSound()
	local sound = grinderSoundTemplate:Clone()
	sound.Looped = true
	sound.TimePosition = 0
	sound.Parent = grinder.PrimaryPart
	activeGrinderSound = sound
	sound:Play()
end

local function releaseProcess(process: ProcessState)
	claimedItems[process.item] = nil
	restoreProcessingState(process)
	if process.item.Parent ~= nil then
		-- Kept, so the scan takes it again for the same player when power returns (resolveContributor
		-- re-checks they are alive; the lock still allows one credit). A departed player clears it.
		WorldItemSystem.SetLastInteractor(
			process.item,
			if process.player.Parent == Players then process.player else nil
		)
		if WorldItemSystem.IsWorldItemLocked(process.item) then
			WorldItemSystem.UnlockWorldItem(process.item)
		end
	end
end

local function stopForPowerLoss()
	local process = activeProcess
	activeProcess = nil
	if process then
		releaseProcess(process)
	end
	for index = processQueueHead, #processQueue do
		local queuedProcess = processQueue[index]
		if queuedProcess ~= process then
			releaseProcess(queuedProcess)
		end
	end
	table.clear(processQueue)
	processQueueHead = 1
	stopGrinderSound()
	if grinder.Parent then
		grinder:PivotTo(restPivot)
	end
end

local function tryClaimItem(item: BasePart, preferredPlayer: Player?, contactConfirmed: boolean): boolean
	if
		not ShieldGenerator.IsActive()
		or Workspace:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) == false
	then
		return false
	elseif claimedItems[item] then
		return true
	end
	local itemType, definition = getItemDefinition(item)
	if itemType == nil or definition == nil then
		return false
	end
	-- The zone holds the tray. Only loose items get past the lock below: one in a player's
	-- hands is in the Dragged state, which TryLockWorldItem refuses.
	if not contactConfirmed and not overlapsCaptureZone(item) then
		return false
	end
	local player = resolveContributor(item, preferredPlayer)
	if player == nil or not WorldItemSystem.TryLockWorldItem(item, itemType) then
		return false
	end
	local originalAnchored = item.Anchored
	if not moveItemIntoGrinder(item) then
		item:SetAttribute(CONFIG.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME, nil)
		WorldItemSystem.UnlockWorldItem(item)
		return false
	end
	local originalCollisionGroups = applyProcessingCollisionGroup(item)
	if originalCollisionGroups == nil then
		item.Anchored = originalAnchored
		item:SetAttribute(CONFIG.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME, nil)
		WorldItemSystem.UnlockWorldItem(item)
		return false
	end
	item:SetAttribute(CONFIG.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME, player.UserId)

	local process: ProcessState = {
		item = item,
		player = player,
		definition = definition,
		originalAnchored = originalAnchored,
		originalCollisionGroups = originalCollisionGroups,
	}
	claimedItems[item] = true
	table.insert(processQueue, process)
	startNextProcess()
	return true
end

local function finishProcess(process: ProcessState)
	if activeProcess ~= process then
		return
	end
	activeProcess = nil
	claimedItems[process.item] = nil
	if process.item.Parent ~= nil and WorldItemSystem.IsWorldItemLocked(process.item) then
		local added =
			CraftingSystem.AddMaterial(process.player, process.definition.materialId, process.definition.yieldCount)
		if added then
			process.item:SetAttribute("OpeningCoalProcessed", true)
			WorldItemSystem.DestroyItem(process.item)
			TutorialProgressSystem.RecordAction(process.player, "ProcessMaterial", {
				materialId = process.definition.materialId,
				amount = process.definition.yieldCount,
			})
		else
			restoreProcessingState(process)
			WorldItemSystem.SetLastInteractor(process.item, nil)
			WorldItemSystem.UnlockWorldItem(process.item)
		end
	else
		restoreProcessingState(process)
	end
	startNextProcess()
end

local function runProcess(process: ProcessState)
	local startedAt = os.clock()
	local completed = false
	startGrinderSound()
	-- This single bounded two-second loop is the entire machine animation; it allocates no persistent render work.
	while activeProcess == process and process.item.Parent ~= nil and ShieldGenerator.IsActive() do
		local elapsed = os.clock() - startedAt
		if elapsed >= CONFIG.PROCESS_SECONDS then
			completed = true
			break
		end
		local offset = math.sin(elapsed * math.pi * 2 * CONFIG.SHAKE_FREQUENCY_HZ) * CONFIG.SHAKE_AMPLITUDE_STUDS
		grinder:PivotTo(restPivot * CFrame.new(0, offset, 0))
		RunService.Heartbeat:Wait()
	end
	if activeProcess == process then
		if grinder.Parent then
			grinder:PivotTo(restPivot)
		end
		stopGrinderSound()
	end
	if completed and ShieldGenerator.IsActive() then
		finishProcess(process)
	elseif activeProcess == process then
		activeProcess = nil
		releaseProcess(process)
		startNextProcess()
	end
end

startNextProcess = function()
	if activeProcess ~= nil or not ShieldGenerator.IsActive() then
		return
	end
	while processQueueHead <= #processQueue do
		local process = processQueue[processQueueHead]
		processQueueHead += 1
		if
			claimedItems[process.item]
			and process.item.Parent ~= nil
			and WorldItemSystem.IsWorldItemLocked(process.item)
		then
			if RunState.IsPlayerAliveInRun(process.player) then
				activeProcess = process
				task.spawn(runProcess, process)
				return
			end
			claimedItems[process.item] = nil
			restoreProcessingState(process)
			WorldItemSystem.SetLastInteractor(process.item, nil)
			WorldItemSystem.UnlockWorldItem(process.item)
		else
			claimedItems[process.item] = nil
			restoreProcessingState(process)
		end
	end
	table.clear(processQueue)
	processQueueHead = 1
end

local function onItemReleased(player: Player, item: BasePart, _position: Vector3, reason: number)
	if reason ~= DragReason.None then
		return
	end
	-- Let go of anywhere around the grinder, not only over the tray.
	if overlapsCaptureZone(item) then
		tryClaimItem(item, player, true)
	end
end

local function onDragPositionChanged(player: Player, item: BasePart, position: Vector3, _unobstructedPosition: Vector3)
	local _, definition = getItemDefinition(item)
	if not ShieldGenerator.IsActive() or definition == nil then
		return
	end
	local reachable = overlapsVisualCapture(item)
	if
		not reachable
		and GrinderIntakeRules.IsInside(position, visualHitbox.CFrame, visualHitbox.Size)
		and GrinderIntakeRules.IntersectFrontSegment(item.Position, position, visualHitbox.CFrame, visualHitbox.Size)
	then
		local filters: { Instance } = { WorldItemSystem.GetWorldItemsContainer() }
		if player.Character then
			table.insert(filters, player.Character)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = filters
		params.RespectCanCollide = true
		local overlaps = OverlapParams.new()
		overlaps.FilterType = Enum.RaycastFilterType.Exclude
		-- The flat ground plates under the item are not blockers (GroundQuery).
		overlaps.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(filters))
		overlaps.RespectCanCollide = true
		reachable = #Workspace:GetPartBoundsInBox(item.CFrame, item.Size, overlaps) == 0
			and Workspace:Blockcast(item.CFrame, item.Size, position - item.Position, params) == nil
	end
	if not reachable then
		return
	end
	local revision = item:GetAttribute("Revision")
	if type(revision) == "number" then
		-- EndDrag restores server physics, notifies the normal release hook, and clears client prediction.
		WorldItemSystem.EndDrag(player, revision, nil)
		-- Only actual overlap or the server-clamped, swept front path can authorize assistance.
		tryClaimItem(item, player, true)
	end
end

local function onGrinderTouched(otherPart: BasePart)
	local item = WorldItemSystem.ResolveItemHandle(otherPart)
	if item then
		tryClaimItem(item, nil, false)
	end
end

local function scanTouchingWorldItems()
	table.clear(scanSeenItems)
	for _, touchingPart in Workspace:GetPartBoundsInBox(captureZoneCFrame, captureZoneSize, worldItemOverlapParams) do
		local item = WorldItemSystem.ResolveItemHandle(touchingPart)
		if item and not scanSeenItems[item] then
			scanSeenItems[item] = true
			-- The query above is the zone itself, so the overlap is already confirmed.
			tryClaimItem(item, nil, true)
		end
	end
end

-- Read-only capture box. Its local -Z face is the tray's open front (GrinderIntakeRules).
function GrinderSystem.GetCaptureCFrame(): (CFrame?, Vector3?)
	if visualHitbox and visualHitbox.Parent then
		return visualHitbox.CFrame, visualHitbox.Size
	end
	return nil, nil
end

-- Read-only loose-ore capture zone (CAPTURE_ZONE), for the debug hook and tests.
function GrinderSystem.GetCaptureZone(): (CFrame?, Vector3?)
	return captureZoneCFrame, captureZoneSize
end

function GrinderSystem.Init()
	validateConfig()
	configureCollisionGroups()
	resolveAuthoredInstances()
	for _, collisionPart in collisionParts do
		collisionPart.Touched:Connect(onGrinderTouched)
	end
	WorldItemSystem.OnItemReleased(onItemReleased)
	WorldItemSystem.ConnectDragPositionChanged(onDragPositionChanged)
	ShieldGenerator.OnPowerChanged(function(active, _hasEverActivated)
		if not active then
			stopForPowerLoss()
		end
	end)
end

function GrinderSystem.Start()
	while true do
		task.wait(CONFIG.INTAKE_SCAN_INTERVAL_SECONDS)
		-- One bounded box query catches throws and bracelet drops anywhere in the capture zone.
		scanTouchingWorldItems()
	end
end

return GrinderSystem
