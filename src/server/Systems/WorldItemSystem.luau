--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RunState = require(script.Parent.RunState)

type WorldItemState = GameTypes.WorldItemState

type ItemDefinition = {
	color: Color3,
	material: Enum.Material,
	fuelValue: number?,
	hungerRestore: number?,
	storable: boolean,
	consumable: boolean,
}

type WorldItemRecord = {
	part: BasePart,
	itemType: string,
	storable: boolean,
	hungerRestore: number?,
	state: WorldItemState,
	owner: Player?,
	revision: number,
	lastUpdateAt: number,
	lastActivityAt: number,
	idleSince: number,
	idleCleanupScheduled: boolean,
	destroyingConnection: RBXScriptConnection?,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type WorldItemRequestData = {
	action: number,
	item: Instance?,
	revision: number,
}

type WorldItemUpdateData = {
	revision: number,
	position: Vector3,
}

local WORLD_ITEM_TAG = "WorldItem"
local CONSUMABLE_TAG = "Consumable"
local MAX_REVISION = 65535
local ORE_DEFINITIONS: { [string]: any } = GameConfig.ORES :: any
local CONSUMABLE_DEFINITIONS: { [string]: any } = GameConfig.CONSUMABLES :: any

local Packets = Network.Packets
local WorldItemAction = Network.WorldItemAction
local DragReason = Network.DragReason

local WorldItemSystem = {
	Priority = 30,
}

local recordsByPart: { [BasePart]: WorldItemRecord } = {}
local draggedByPlayer: { [Player]: WorldItemRecord } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local dragPositionChanged = Instance.new("BindableEvent")
local dragRaycastParams = RaycastParams.new()
dragRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
dragRaycastParams.IgnoreWater = false
local worldItemsFolder: Instance? = nil
local liveItemCount = 0
local initialized = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function validateConsumableDefinitions()
	for itemType, definition in CONSUMABLE_DEFINITIONS do
		if
			type(itemType) ~= "string"
			or typeof(definition.color) ~= "Color3"
			or typeof(definition.material) ~= "EnumItem"
			or definition.material.EnumType ~= Enum.Material
			or type(definition.hungerRestore) ~= "number"
			or not isFiniteNumber(definition.hungerRestore)
			or definition.hungerRestore <= 0
			or type(definition.storable) ~= "boolean"
		then
			error(`[WorldItemSystem] Invalid consumable definition for {tostring(itemType)}`, 2)
		end
	end
end

local function getItemDefinition(itemType: string): (string?, ItemDefinition?)
	local oreDefinition = ORE_DEFINITIONS[itemType]
	if oreDefinition ~= nil then
		return itemType,
			{
				color = oreDefinition.color,
				material = Enum.Material.Slate,
				fuelValue = oreDefinition.fuelValue,
				hungerRestore = nil,
				storable = true,
				consumable = false,
			}
	end

	local consumableDefinition = CONSUMABLE_DEFINITIONS[itemType]
	if consumableDefinition ~= nil then
		return itemType,
			{
				color = consumableDefinition.color,
				material = consumableDefinition.material,
				fuelValue = nil,
				hungerRestore = consumableDefinition.hungerRestore,
				storable = consumableDefinition.storable,
				consumable = true,
			}
	end

	return nil, nil
end

local function ensureWorldItemsFolder(): Instance
	if worldItemsFolder and worldItemsFolder.Parent then
		return worldItemsFolder
	end

	local runtime = Workspace:FindFirstChild("Runtime")
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = Workspace
	end

	local folder = runtime:FindFirstChild("WorldItems")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WorldItems"
		folder.Parent = runtime
	end

	worldItemsFolder = folder
	return folder
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function setServerNetworkOwner(part: BasePart)
	local canSetOwnership = part:CanSetNetworkOwnership()
	if canSetOwnership then
		part:SetNetworkOwner(nil)
	end
end

local function sendDragState(player: Player, accepted: boolean, item: BasePart?, revision: number, reason: number)
	if player.Parent ~= Players then
		return
	end
	Packets.DragState.sendTo({
		accepted = accepted,
		item = item,
		revision = revision,
		reason = reason,
	}, player)
end

local function allowReliableRequest(player: Player): boolean
	local now = os.clock()
	local requestWindow = requestWindows[player]
	if not requestWindow or now - requestWindow.startedAt >= GameConfig.NETWORK.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end

	if requestWindow.count >= GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND then
		return false
	end
	requestWindow.count += 1
	return true
end

local function transition(record: WorldItemRecord, expected: WorldItemState, nextState: WorldItemState): boolean
	if record.state ~= expected or recordsByPart[record.part] ~= record then
		return false
	end
	record.state = nextState
	record.part:SetAttribute("State", nextState)
	return true
end

local function removeRecord(record: WorldItemRecord)
	if recordsByPart[record.part] ~= record then
		return
	end
	if record.destroyingConnection then
		record.destroyingConnection:Disconnect()
		record.destroyingConnection = nil
	end
	recordsByPart[record.part] = nil
	liveItemCount -= 1
	if liveItemCount < 0 then
		liveItemCount = 0
	end
end

local function destroyRecord(record: WorldItemRecord, nextState: WorldItemState)
	local owner = record.owner
	if owner and draggedByPlayer[owner] == record then
		draggedByPlayer[owner] = nil
	end
	record.owner = nil
	record.part:SetAttribute("DragOwnerUserId", 0)
	record.state = nextState
	record.part:SetAttribute("State", nextState)
	removeRecord(record)
	record.part:Destroy()

	if owner then
		sendDragState(owner, false, nil, record.revision, DragReason.None)
	end
end

local function scheduleIdleCleanup(record: WorldItemRecord)
	if record.idleCleanupScheduled then
		return
	end
	record.idleCleanupScheduled = true
	local elapsed = os.clock() - record.idleSince
	local remaining = math.max(0, GameConfig.WORLD_ITEMS.IDLE_LIFETIME_SECONDS - elapsed)
	task.delay(remaining, function()
		record.idleCleanupScheduled = false
		if recordsByPart[record.part] ~= record or record.state ~= "World" then
			return
		end
		if os.clock() - record.idleSince >= GameConfig.WORLD_ITEMS.IDLE_LIFETIME_SECONDS then
			destroyRecord(record, "Consumed")
		else
			scheduleIdleCleanup(record)
		end
	end)
end

local function releaseDrag(record: WorldItemRecord, reason: number, notifyPlayer: boolean)
	local owner = record.owner
	if not owner or draggedByPlayer[owner] ~= record then
		return
	end
	if not transition(record, "Dragged", "World") then
		return
	end

	draggedByPlayer[owner] = nil
	record.owner = nil
	record.part:SetAttribute("DragOwnerUserId", 0)
	record.part.CanCollide = true
	record.part.CanTouch = true
	record.part.Anchored = false
	setServerNetworkOwner(record.part)
	record.idleSince = os.clock()
	scheduleIdleCleanup(record)

	if notifyPlayer then
		sendDragState(owner, false, nil, record.revision, reason)
	end
end

local function startDragWatchdog(record: WorldItemRecord)
	local revision = record.revision
	task.spawn(function()
		while recordsByPart[record.part] == record and record.state == "Dragged" and record.revision == revision do
			task.wait(GameConfig.WORLD_ITEMS.DRAG_TIMEOUT_SECONDS)
			if recordsByPart[record.part] ~= record or record.state ~= "Dragged" or record.revision ~= revision then
				return
			end

			local owner = record.owner
			if not owner then
				return
			elseif not RunState.CanPlayerAct(owner) then
				releaseDrag(record, DragReason.NotAlive, true)
				return
			elseif os.clock() - record.lastActivityAt >= GameConfig.WORLD_ITEMS.DRAG_TIMEOUT_SECONDS then
				releaseDrag(record, DragReason.Stale, true)
				return
			end
		end
	end)
end

local function nextRevision(revision: number): number
	if revision >= MAX_REVISION then
		return 1
	end
	return revision + 1
end

local function createItem(itemType: string, position: Vector3, fromStored: boolean): BasePart?
	local validatedItemType, definition = getItemDefinition(itemType)
	if not validatedItemType or not definition or not isFiniteVector3(position) then
		return nil
	end
	if liveItemCount >= GameConfig.WORLD_ITEMS.GLOBAL_CAP then
		return nil
	end

	local item = Instance.new("Part")
	item.Name = `{validatedItemType}WorldItem`
	item.Size = Vector3.new(
		GameConfig.WORLD_ITEMS.ITEM_SIZE,
		GameConfig.WORLD_ITEMS.ITEM_SIZE,
		GameConfig.WORLD_ITEMS.ITEM_SIZE
	)
	item.Position = position
	item.Color = definition.color
	item.Material = definition.material
	item.Anchored = false
	item.CanCollide = true
	item.CanQuery = true
	item.CanTouch = true

	local initialState: WorldItemState = if fromStored then "Stored" else "World"
	item:SetAttribute("ItemId", HttpService:GenerateGUID(false))
	item:SetAttribute("ItemType", validatedItemType)
	item:SetAttribute("FuelValue", definition.fuelValue or 0)
	item:SetAttribute("HungerRestore", definition.hungerRestore or 0)
	item:SetAttribute("State", initialState)
	item:SetAttribute("DragOwnerUserId", 0)
	item:SetAttribute("Revision", 0)
	CollectionService:AddTag(item, WORLD_ITEM_TAG)
	if definition.consumable then
		CollectionService:AddTag(item, CONSUMABLE_TAG)
	end

	local record: WorldItemRecord = {
		part = item,
		itemType = validatedItemType,
		storable = definition.storable,
		hungerRestore = definition.hungerRestore,
		state = initialState,
		owner = nil,
		revision = 0,
		lastUpdateAt = 0,
		lastActivityAt = 0,
		idleSince = os.clock(),
		idleCleanupScheduled = false,
		destroyingConnection = nil,
	}
	recordsByPart[item] = record
	liveItemCount += 1
	if fromStored then
		transition(record, "Stored", "World")
	end

	record.destroyingConnection = item.Destroying:Connect(function()
		if recordsByPart[item] ~= record then
			return
		end
		local owner = record.owner
		if owner and draggedByPlayer[owner] == record then
			draggedByPlayer[owner] = nil
			sendDragState(owner, false, nil, record.revision, DragReason.Invalid)
		end
		record.owner = nil
		removeRecord(record)
	end)

	item.Parent = ensureWorldItemsFolder()
	setServerNetworkOwner(item)
	scheduleIdleCleanup(record)
	return item
end

function WorldItemSystem.SpawnItem(itemType: string, position: Vector3): BasePart?
	return createItem(itemType, position, false)
end

function WorldItemSystem.SpawnConsumable(itemType: string, position: Vector3): BasePart?
	local _, definition = getItemDefinition(itemType)
	if definition == nil or not definition.consumable then
		return nil
	end
	return createItem(itemType, position, false)
end

function WorldItemSystem.TryBeginDrag(player: Player, item: BasePart): (boolean, number, number)
	if not RunState.CanPlayerAct(player) then
		return false, 0, DragReason.NotAlive
	end

	local currentDrag = draggedByPlayer[player]
	if currentDrag then
		return false, currentDrag.revision, DragReason.Busy
	end

	local record = recordsByPart[item]
	if
		not record
		or record.state ~= "World"
		or record.owner ~= nil
		or item.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return false, if record then record.revision else 0, DragReason.Invalid
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return false, record.revision, DragReason.Invalid
	end
	if (item.Position - root.Position).Magnitude > GameConfig.WORLD_ITEMS.GRAB_DISTANCE then
		return false, record.revision, DragReason.TooFar
	end

	record.revision = nextRevision(record.revision)
	record.owner = player
	record.lastUpdateAt = os.clock() - (1 / GameConfig.NETWORK.MAX_DRAG_UPDATES_PER_SECOND)
	record.lastActivityAt = os.clock()
	if not transition(record, "World", "Dragged") then
		record.owner = nil
		return false, record.revision, DragReason.Busy
	end

	draggedByPlayer[player] = record
	item:SetAttribute("DragOwnerUserId", player.UserId)
	item:SetAttribute("Revision", record.revision)
	item.AssemblyLinearVelocity = Vector3.zero
	item.AssemblyAngularVelocity = Vector3.zero
	item.Anchored = true
	item.CanCollide = false
	item.CanTouch = false
	startDragWatchdog(record)
	return true, record.revision, DragReason.None
end

function WorldItemSystem.UpdateDrag(player: Player, revision: number, position: Vector3)
	local record = draggedByPlayer[player]
	if
		not record
		or record.state ~= "Dragged"
		or record.owner ~= player
		or record.revision ~= revision
		or not isFiniteVector3(position)
	then
		return
	end
	if not RunState.CanPlayerAct(player) then
		releaseDrag(record, DragReason.NotAlive, true)
		return
	end

	local now = os.clock()
	local minimumUpdateInterval = 1 / GameConfig.NETWORK.MAX_DRAG_UPDATES_PER_SECOND
	if now - record.lastUpdateAt < minimumUpdateInterval then
		return
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) then
		releaseDrag(record, DragReason.Invalid, true)
		return
	end

	local offset = position - root.Position
	local offsetMagnitude = offset.Magnitude
	if not isFiniteNumber(offsetMagnitude) then
		return
	end
	local clampedPosition = position
	if offsetMagnitude > GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE then
		clampedPosition = root.Position + offset.Unit * GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	end

	local dragOffset = clampedPosition - root.Position
	if dragOffset.Magnitude > 0 then
		local filter: { Instance } = { record.part }
		local character = player.Character
		if character then
			table.insert(filter, character)
		end
		dragRaycastParams.FilterDescendantsInstances = filter
		local obstruction = Workspace:Raycast(root.Position, dragOffset, dragRaycastParams)
		if obstruction then
			local clearance = GameConfig.WORLD_ITEMS.ITEM_SIZE / 2
			local travelDistance = math.max(0, obstruction.Distance - clearance)
			clampedPosition = root.Position + dragOffset.Unit * travelDistance
		end
	end

	record.lastUpdateAt = now
	record.lastActivityAt = now
	record.part.Position = clampedPosition
	dragPositionChanged:Fire(player, record.part, clampedPosition)
end

function WorldItemSystem.EndDrag(player: Player, revision: number)
	local record = draggedByPlayer[player]
	if not record then
		sendDragState(player, false, nil, revision, DragReason.Stale)
		return
	end
	if record.state ~= "Dragged" or record.owner ~= player then
		sendDragState(player, false, nil, record.revision, DragReason.Invalid)
		return
	end
	if record.revision ~= revision then
		sendDragState(player, true, record.part, record.revision, DragReason.Stale)
		return
	end
	if not RunState.CanPlayerAct(player) then
		releaseDrag(record, DragReason.NotAlive, true)
		return
	end
	releaseDrag(record, DragReason.None, true)
end

function WorldItemSystem.GetDraggedItem(player: Player): BasePart?
	local record = draggedByPlayer[player]
	if record and record.state == "Dragged" and record.owner == player then
		return record.part
	end
	return nil
end

function WorldItemSystem.GetWorldItemsContainer(): Instance
	return ensureWorldItemsFolder()
end

function WorldItemSystem.IsStorableItem(item: BasePart): boolean
	local record = recordsByPart[item]
	return record ~= nil and record.storable and (record.state == "World" or record.state == "Dragged")
end

function WorldItemSystem.ConsumeWorldItem(item: BasePart): string?
	local record = recordsByPart[item]
	if
		not record
		or (record.state ~= "World" and record.state ~= "Dragged")
		or item.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return nil
	end

	local itemType = record.itemType
	destroyRecord(record, "Consumed")
	return itemType
end

function WorldItemSystem.ConsumeNearbyWorldItem(player: Player, item: BasePart): string?
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return nil
	end

	local record = recordsByPart[item]
	if
		not record
		or not record.storable
		or record.state ~= "World"
		or record.owner ~= nil
		or item.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
	then
		return nil
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > GameConfig.WORLD_ITEMS.GRAB_DISTANCE then
		return nil
	end

	return WorldItemSystem.ConsumeWorldItem(item)
end

function WorldItemSystem.ConsumeConsumable(player: Player, item: BasePart): (string?, number?)
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return nil, nil
	end

	local record = recordsByPart[item]
	if
		not record
		or record.hungerRestore == nil
		or record.hungerRestore <= 0
		or item.Parent ~= ensureWorldItemsFolder()
		or not CollectionService:HasTag(item, WORLD_ITEM_TAG)
		or not CollectionService:HasTag(item, CONSUMABLE_TAG)
	then
		return nil, nil
	end

	local maximumDistance: number
	if record.state == "World" and record.owner == nil then
		maximumDistance = GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	elseif record.state == "Dragged" and record.owner == player and draggedByPlayer[player] == record then
		maximumDistance = GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	else
		return nil, nil
	end

	local root = getRootPart(player)
	if not root or not isFiniteVector3(root.Position) or not isFiniteVector3(item.Position) then
		return nil, nil
	end
	local distance = (item.Position - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > maximumDistance then
		return nil, nil
	end

	local itemType = record.itemType
	local hungerRestore = record.hungerRestore
	destroyRecord(record, "Consumed")
	return itemType, hungerRestore
end

function WorldItemSystem.ConsumeDraggedItem(player: Player): string?
	if not RunState.CanPlayerAct(player) then
		return nil
	end
	local record = draggedByPlayer[player]
	if not record or not record.storable or record.state ~= "Dragged" or record.owner ~= player then
		return nil
	end

	return WorldItemSystem.ConsumeWorldItem(record.part)
end

function WorldItemSystem.SpawnStoredItem(itemType: string, position: Vector3): BasePart?
	local _, definition = getItemDefinition(itemType)
	if definition == nil or not definition.storable then
		return nil
	end
	return createItem(itemType, position, true)
end

function WorldItemSystem.ConnectDragPositionChanged(callback: (Player, BasePart, Vector3) -> ()): RBXScriptConnection
	return dragPositionChanged.Event:Connect(callback)
end

local function sendCurrentDragOrRejection(player: Player, revision: number, reason: number)
	local record = draggedByPlayer[player]
	if record and record.state == "Dragged" and record.owner == player then
		sendDragState(player, true, record.part, record.revision, reason)
	else
		sendDragState(player, false, nil, revision, reason)
	end
end

function WorldItemSystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConsumableDefinitions()
	ensureWorldItemsFolder()

	Packets.WorldItemRequest.listen(function(data: WorldItemRequestData, player: Player?)
		if player == nil then
			return
		end
		if not allowReliableRequest(player) then
			return
		end

		if data.action == WorldItemAction.BeginDrag then
			local item = data.item
			if not item or not item:IsA("BasePart") then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
				return
			end
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) ~= "number" or itemRevision ~= data.revision then
				sendCurrentDragOrRejection(player, data.revision, DragReason.Stale)
				return
			end

			local accepted, revision, reason = WorldItemSystem.TryBeginDrag(player, item)
			if accepted then
				sendDragState(player, true, item, revision, reason)
			else
				sendCurrentDragOrRejection(player, revision, reason)
			end
		elseif data.action == WorldItemAction.EndDrag then
			WorldItemSystem.EndDrag(player, data.revision)
		else
			sendCurrentDragOrRejection(player, data.revision, DragReason.Invalid)
		end
	end)

	Packets.WorldItemUpdate.listen(function(data: WorldItemUpdateData, player: Player?)
		if player ~= nil then
			WorldItemSystem.UpdateDrag(player, data.revision, data.position)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		requestWindows[player] = nil
		local record = draggedByPlayer[player]
		if record then
			releaseDrag(record, DragReason.Stale, false)
		end
	end)
end

return WorldItemSystem
