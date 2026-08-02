--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type StoredItem = GameTypes.StoredItem
export type RestoreContext = "Drop" | "Spill"
export type StoredItemRestorer = (StoredItem, Vector3, RestoreContext, Player?) -> boolean

type PlayerSack = {
	items: { StoredItem },
	capacity: number,
	lastStoreAt: number,
	lastDropAt: number,
	lastKnownPosition: Vector3,
}

type SackRequestData = {
	action: number,
	item: Instance?,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

type PendingSpill = {
	item: StoredItem,
	position: Vector3,
}

local SACK_CAPACITY_ATTRIBUTE = "SackCapacity"
local SACK_COUNT_ATTRIBUTE = "SackCount"
local SACK_TOP_ITEM_TYPE_ATTRIBUTE = GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME
local SACK_TOP_IS_FUEL_ATTRIBUTE = GameConfig.SACK.TOP_IS_FUEL_ATTRIBUTE_NAME
local SACK_TOP_FUEL_VALUE_ATTRIBUTE = GameConfig.SACK.TOP_FUEL_VALUE_ATTRIBUTE_NAME
local FULL_CIRCLE_RADIANS = math.pi * 2
local RESOURCE_DEFINITIONS: { [string]: any } = GameConfig.MINING.RESOURCES :: any
local RESOURCE_ORDER: { string } = GameConfig.MINING.RESOURCE_ORDER :: any
local PICKUP_FORM_ORDER: { string } = GameConfig.MINING.PICKUP_FORM_ORDER :: any
local RESOURCE_PICKUP_FUEL_VALUES: { [string]: number } = {}

for _, resourceType in RESOURCE_ORDER do
	local definition = RESOURCE_DEFINITIONS[resourceType]
	for _, pickupForm in PICKUP_FORM_ORDER do
		RESOURCE_PICKUP_FUEL_VALUES[definition.pickupItemTypes[pickupForm]] = definition.fuelValues[pickupForm]
	end
end

local Packets = Network.Packets
local SackAction = Network.SackAction
local SackReason = Network.SackReason

local playerSacks: { [Player]: PlayerSack } = {}
local restorers: { [string]: StoredItemRestorer } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local pendingSpills: { PendingSpill } = {}
local initialized = false

local SackSystem = {
	Priority = 35,
}

local function getStoredFuelValue(item: StoredItem?): number
	if item == nil then
		return 0
	end

	local fuelValue: number? = nil
	if item.kind == "WorldItem" then
		fuelValue = RESOURCE_PICKUP_FUEL_VALUES[item.itemType]
	elseif item.kind == "EnemyCorpse" then
		fuelValue = item.fuelValue
	end
	if fuelValue == nil or fuelValue ~= fuelValue or math.abs(fuelValue) == math.huge or fuelValue <= 0 then
		return 0
	end
	return fuelValue
end

local function syncAttributes(player: Player, sack: PlayerSack)
	player:SetAttribute(SACK_CAPACITY_ATTRIBUTE, sack.capacity)
	player:SetAttribute(SACK_COUNT_ATTRIBUTE, #sack.items)
	local topItem = sack.items[#sack.items]
	local topItemType = if topItem and topItem.kind == "WorldItem" then topItem.itemType else ""
	local topFuelValue = getStoredFuelValue(topItem)
	player:SetAttribute(SACK_TOP_ITEM_TYPE_ATTRIBUTE, topItemType)
	player:SetAttribute(SACK_TOP_IS_FUEL_ATTRIBUTE, topFuelValue > 0)
	player:SetAttribute(SACK_TOP_FUEL_VALUE_ATTRIBUTE, topFuelValue)
end

local function setupPlayer(player: Player)
	local existingSack = playerSacks[player]
	if existingSack ~= nil then
		syncAttributes(player, existingSack)
		return
	end

	local sack: PlayerSack = {
		items = {},
		capacity = GameConfig.SACK.STARTING_CAPACITY,
		lastStoreAt = -math.huge,
		lastDropAt = -math.huge,
		lastKnownPosition = Vector3.zero,
	}
	playerSacks[player] = sack
	syncAttributes(player, sack)
end

local function cleanupPlayer(player: Player)
	local sack = playerSacks[player]
	if sack == nil then
		return
	end

	table.clear(sack.items)
	playerSacks[player] = nil
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function refreshLastKnownPosition(player: Player, sack: PlayerSack)
	local root = getRootPart(player)
	if root ~= nil then
		sack.lastKnownPosition = root.Position
	end
end

local function getDropPosition(player: Player): Vector3?
	local root = getRootPart(player)
	if root == nil then
		return nil
	end

	return root.Position + root.CFrame.LookVector * GameConfig.WORLD_ITEMS.DROP_DISTANCE
end

local function getSpillPosition(player: Player): Vector3
	local sack = playerSacks[player]
	if sack ~= nil then
		refreshLastKnownPosition(player, sack)
		return sack.lastKnownPosition
	end
	local root = getRootPart(player)
	return if root then root.Position else Vector3.zero
end

local function hasSackEquipped(player: Player): boolean
	return LoadoutSystem.GetEquippedItemType(player) == "Sack"
end

local function sendResult(player: Player, action: number, reason: number)
	if player.Parent ~= Players then
		return
	end
	Packets.SackResult.sendTo({
		action = action,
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

local function getStoreContext(player: Player): (PlayerSack?, number?, number)
	if player.Parent ~= Players then
		return nil, nil, SackReason.Invalid
	elseif not RunState.CanPlayerAct(player) then
		return nil, nil, SackReason.NotAlive
	elseif not hasSackEquipped(player) then
		return nil, nil, SackReason.NotEquipped
	end

	local sack = playerSacks[player]
	if sack == nil then
		return nil, nil, SackReason.Invalid
	elseif #sack.items >= sack.capacity then
		return nil, nil, SackReason.Full
	end

	local now = os.clock()
	if now - sack.lastStoreAt < GameConfig.SACK.STORE_COOLDOWN_SECONDS then
		return nil, nil, SackReason.Cooldown
	end
	return sack, now, SackReason.None
end

local function finishStore(player: Player, sack: PlayerSack, storedAt: number, item: StoredItem)
	sack.lastStoreAt = storedAt
	table.insert(sack.items, item)
	syncAttributes(player, sack)
end

function SackSystem.StoreDragged(player: Player): (boolean, number)
	local sack, now, contextReason = getStoreContext(player)
	if sack == nil or now == nil then
		return false, contextReason
	end
	local draggedItem = WorldItemSystem.GetDraggedItem(player)
	if draggedItem == nil or not WorldItemSystem.IsStorableItem(draggedItem) then
		return false, SackReason.Invalid
	end

	local storedItem = WorldItemSystem.TakeDraggedForStorage(player)
	if storedItem == nil then
		return false, SackReason.Busy
	end

	finishStore(player, sack, now, storedItem)
	return true, SackReason.None
end

function SackSystem.StoreWorldItem(player: Player, item: BasePart): (boolean, number)
	local sack, now, contextReason = getStoreContext(player)
	if sack == nil or now == nil then
		return false, contextReason
	end
	if WorldItemSystem.GetDraggedItem(player) ~= nil then
		return false, SackReason.Busy
	elseif not WorldItemSystem.IsStorableItem(item) then
		return false, SackReason.Invalid
	end

	local storedItem = WorldItemSystem.TakeNearbyForStorage(player, item)
	if storedItem == nil then
		return false, SackReason.Busy
	end

	finishStore(player, sack, now, storedItem)
	return true, SackReason.None
end

local function restoreStoredItem(item: StoredItem, position: Vector3, context: RestoreContext, player: Player?): boolean
	local succeeded, result = xpcall(function()
		if item.kind == "WorldItem" then
			local sourcePlayer = if context == "Drop" then player else nil
			return WorldItemSystem.SpawnStoredItem(item.itemType, position, context == "Spill", sourcePlayer) ~= nil
		end
		local restorer = restorers[item.kind]
		return restorer ~= nil and restorer(item, position, context, player)
	end, debug.traceback)
	if not succeeded then
		warn(`[SackSystem] Failed to restore {item.kind} during {context}:\n{result}`)
		return false
	end
	return result == true
end

function SackSystem.DropLast(player: Player): (boolean, number)
	if player.Parent ~= Players then
		return false, SackReason.Invalid
	elseif not RunState.CanPlayerAct(player) then
		return false, SackReason.NotAlive
	elseif not hasSackEquipped(player) then
		return false, SackReason.NotEquipped
	end

	local sack = playerSacks[player]
	if sack == nil or #sack.items == 0 then
		return false, SackReason.Invalid
	elseif WorldItemSystem.GetDraggedItem(player) ~= nil then
		return false, SackReason.Busy
	end

	local now = os.clock()
	if now - sack.lastDropAt < GameConfig.SACK.DROP_COOLDOWN_SECONDS then
		return false, SackReason.Cooldown
	end

	local dropPosition = getDropPosition(player)
	if dropPosition == nil then
		return false, SackReason.Invalid
	end

	sack.lastDropAt = now
	local item = table.remove(sack.items)
	if item == nil then
		return false, SackReason.Invalid
	end
	syncAttributes(player, sack)

	if not restoreStoredItem(item, dropPosition, "Drop", player) then
		table.insert(sack.items, item)
		syncAttributes(player, sack)
		return false, SackReason.Invalid
	end

	return true, SackReason.None
end

function SackSystem.SetCapacity(player: Player, capacity: number): boolean
	local sack = playerSacks[player]
	if
		sack == nil
		or capacity ~= capacity
		or capacity == math.huge
		or capacity == -math.huge
		or capacity < #sack.items
		or capacity % 1 ~= 0
	then
		return false
	end

	sack.capacity = capacity
	syncAttributes(player, sack)
	return true
end

function SackSystem.RegisterRestorer(kind: string, restorer: StoredItemRestorer): boolean
	if kind == "" or restorers[kind] ~= nil then
		return false
	end
	restorers[kind] = restorer
	return true
end

function SackSystem.SpillContents(player: Player, position: Vector3)
	local sack = playerSacks[player]
	if sack == nil then
		return
	end

	local contents = sack.items
	local itemCount = #contents
	if itemCount == 0 then
		return
	end
	sack.items = {}
	syncAttributes(player, sack)

	for index, item in contents do
		local angle = ((index - 1) / itemCount) * FULL_CIRCLE_RADIANS
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.WORLD_ITEMS.SPILL_RADIUS
		local spillPosition = position + offset
		if not restoreStoredItem(item, spillPosition, "Spill", player) then
			table.insert(pendingSpills, {
				item = item,
				position = spillPosition,
			})
			warn(`[SackSystem] Queued failed {item.kind} spill for retry after {player.Name}`)
		end
	end
end

function SackSystem.Init()
	if initialized then
		return
	end
	initialized = true

	Packets.SackRequest.listen(function(data: SackRequestData, player: Player?)
		if player == nil then
			return
		end
		if not allowReliableRequest(player) then
			return
		end

		local success = false
		local reason = SackReason.Invalid
		if data.action == SackAction.StoreDragged then
			success, reason = SackSystem.StoreDragged(player)
		elseif data.action == SackAction.DropLast then
			success, reason = SackSystem.DropLast(player)
		elseif data.action == SackAction.StoreWorldItem then
			local item = data.item
			if item and item:IsA("BasePart") then
				success, reason = SackSystem.StoreWorldItem(player, item)
			end
		end
		sendResult(player, data.action, if success then SackReason.None else reason)
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		requestWindows[player] = nil
		SackSystem.SpillContents(player, getSpillPosition(player))
		cleanupPlayer(player)
	end)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

function SackSystem.Start()
	while true do
		task.wait(GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS)
		for player, sack in playerSacks do
			refreshLastKnownPosition(player, sack)
		end
		for index = #pendingSpills, 1, -1 do
			local pending = pendingSpills[index]
			if restoreStoredItem(pending.item, pending.position, "Spill", nil) then
				table.remove(pendingSpills, index)
			end
		end
	end
end

return SackSystem
