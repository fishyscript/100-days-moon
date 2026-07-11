--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type StoredItem = {
	itemType: string,
}

type PlayerSack = {
	items: { StoredItem },
	capacity: number,
	lastStoreAt: number,
	lastDropAt: number,
}

type SackRequestData = {
	action: number,
	item: Instance?,
}

local SACK_CAPACITY_ATTRIBUTE = "SackCapacity"
local SACK_COUNT_ATTRIBUTE = "SackCount"
local FULL_CIRCLE_RADIANS = math.pi * 2

local Packets = Network.Packets
local SackAction = Network.SackAction

local playerSacks: { [Player]: PlayerSack } = {}
local initialized = false

local SackSystem = {
	Priority = 35,
}

local function syncAttributes(player: Player, sack: PlayerSack)
	player:SetAttribute(SACK_CAPACITY_ATTRIBUTE, sack.capacity)
	player:SetAttribute(SACK_COUNT_ATTRIBUTE, #sack.items)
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

local function getDropPosition(player: Player): Vector3?
	local root = getRootPart(player)
	if root == nil then
		return nil
	end

	return root.Position + root.CFrame.LookVector * GameConfig.WORLD_ITEMS.DROP_DISTANCE
end

local function getSpillPosition(player: Player): Vector3
	local root = getRootPart(player)
	if root ~= nil then
		return root.Position
	end
	return Vector3.zero
end

local function hasSackEquipped(player: Player): boolean
	return LoadoutSystem.GetEquippedItemType(player) == "Sack"
end

local function getStoreContext(player: Player): (PlayerSack?, number?)
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) or not hasSackEquipped(player) then
		return nil, nil
	end

	local sack = playerSacks[player]
	if sack == nil or #sack.items >= sack.capacity then
		return nil, nil
	end

	local now = os.clock()
	if now - sack.lastStoreAt < GameConfig.SACK.STORE_COOLDOWN_SECONDS then
		return nil, nil
	end
	return sack, now
end

local function finishStore(player: Player, sack: PlayerSack, storedAt: number, itemType: string)
	sack.lastStoreAt = storedAt
	table.insert(sack.items, {
		itemType = itemType,
	})
	syncAttributes(player, sack)
end

function SackSystem.StoreDragged(player: Player): boolean
	local sack, now = getStoreContext(player)
	if sack == nil or now == nil then
		return false
	end
	local draggedItem = WorldItemSystem.GetDraggedItem(player)
	if draggedItem == nil or not WorldItemSystem.IsStorableItem(draggedItem) then
		return false
	end

	local itemType = WorldItemSystem.ConsumeDraggedItem(player)
	if itemType == nil then
		return false
	end

	finishStore(player, sack, now, itemType)
	return true
end

function SackSystem.StoreWorldItem(player: Player, item: BasePart): boolean
	local sack, now = getStoreContext(player)
	if
		sack == nil
		or now == nil
		or WorldItemSystem.GetDraggedItem(player) ~= nil
		or not WorldItemSystem.IsStorableItem(item)
	then
		return false
	end

	local itemType = WorldItemSystem.ConsumeNearbyWorldItem(player, item)
	if itemType == nil then
		return false
	end

	finishStore(player, sack, now, itemType)
	return true
end

function SackSystem.DropLast(player: Player): boolean
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) or not hasSackEquipped(player) then
		return false
	end

	local sack = playerSacks[player]
	if sack == nil or #sack.items == 0 or WorldItemSystem.GetDraggedItem(player) ~= nil then
		return false
	end

	local now = os.clock()
	if now - sack.lastDropAt < GameConfig.SACK.DROP_COOLDOWN_SECONDS then
		return false
	end

	local dropPosition = getDropPosition(player)
	if dropPosition == nil then
		return false
	end

	sack.lastDropAt = now
	local item = table.remove(sack.items)
	if item == nil then
		return false
	end
	syncAttributes(player, sack)

	local spawnedItem = WorldItemSystem.SpawnStoredItem(item.itemType, dropPosition)
	if spawnedItem == nil then
		table.insert(sack.items, item)
		syncAttributes(player, sack)
		return false
	end

	return true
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

function SackSystem.SpillContents(player: Player, position: Vector3)
	local sack = playerSacks[player]
	if sack == nil then
		return
	end

	local contents = sack.items
	local itemCount = #contents
	sack.items = {}
	syncAttributes(player, sack)

	for index, item in contents do
		local angle = ((index - 1) / itemCount) * FULL_CIRCLE_RADIANS
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.WORLD_ITEMS.SPILL_RADIUS
		if WorldItemSystem.SpawnStoredItem(item.itemType, position + offset) == nil then
			warn(`[SackSystem] Failed to spill {item.itemType} for {player.Name}`)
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

		if data.action == SackAction.StoreDragged then
			SackSystem.StoreDragged(player)
		elseif data.action == SackAction.DropLast then
			SackSystem.DropLast(player)
		elseif data.action == SackAction.StoreWorldItem then
			local item = data.item
			if item and item:IsA("BasePart") then
				SackSystem.StoreWorldItem(player, item)
			end
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		SackSystem.SpillContents(player, getSpillPosition(player))
		cleanupPlayer(player)
	end)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return SackSystem
