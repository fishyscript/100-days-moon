--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OpeningCoalSystem = require(script.Parent.OpeningCoalSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)
local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)

type StoredItem = GameTypes.StoredItem
-- Feed: the exact spot in the generator's fuel intake, with the player as the dropper.
export type RestoreContext = "Drop" | "Spill" | "Feed"
-- Returns the restored item's world-item handle, or nil when it stays stored.
export type StoredItemRestorer = (StoredItem, Vector3, RestoreContext, Player?) -> BasePart?
export type RejoinSnapshot = {
	items: { StoredItem },
	capacity: number,
}

type PlayerSack = {
	items: { StoredItem },
	capacity: number,
	lastStoreAt: number,
	lastDropAt: number,
	lastKnownPosition: Vector3,
	storageChangedConnection: RBXScriptConnection?,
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
local SACK_RAW_IRON_UNITS_ATTRIBUTE = GameConfig.SACK.RAW_IRON_UNITS_ATTRIBUTE_NAME
local STORAGE_ITEM_ATTRIBUTE = `HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`
local FULL_CIRCLE_RADIANS = math.pi * 2
local RESOURCE_DEFINITIONS: { [string]: any } = GameConfig.MINING.RESOURCES :: any
local RESOURCE_ORDER: { string } = GameConfig.MINING.RESOURCE_ORDER :: any
local PICKUP_FORM_ORDER: { string } = GameConfig.MINING.PICKUP_FORM_ORDER :: any
local SACK_ORE_COUNT_ATTRIBUTE = GameConfig.SACK.ORE_COUNT_ATTRIBUTE_NAME
local SACK_FUEL_COUNT_ATTRIBUTE = GameConfig.SACK.FUEL_COUNT_ATTRIBUTE_NAME
local RESOURCE_PICKUP_FUEL_VALUES: { [string]: number } = {}
local RESOURCE_PICKUP_ITEM_TYPES: { [string]: true } = {}

for _, resourceType in RESOURCE_ORDER do
	local definition = RESOURCE_DEFINITIONS[resourceType]
	for _, pickupForm in PICKUP_FORM_ORDER do
		local itemType = definition.pickupItemTypes[pickupForm]
		RESOURCE_PICKUP_FUEL_VALUES[itemType] = definition.fuelValues[pickupForm]
		RESOURCE_PICKUP_ITEM_TYPES[itemType] = true
	end
end

local Packets = Network.Packets
local SackAction = Network.SackAction
local SackReason = Network.SackReason

local playerSacks: { [Player]: PlayerSack } = {}
-- World items only; astronauts and corpses are not index entries.
local storedCallbacks: { (Player, string) -> () } = {}
local restorers: { [string]: StoredItemRestorer } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local pendingSpills: { PendingSpill } = {}
local initialized = false

local SackSystem = {
	Priority = 35,
}

-- Crew coal in a bracelet (docs/specs/bracelet-crew-coal.md) isn't fuel until every crewmate has
-- a bracelet, the same as crew coal on the ground (WorldItemSystem.GetFuelValue).
local function isReservedCoal(item: StoredItem): boolean
	return item.kind == "WorldItem" and item.openingCoalDropId ~= nil and BraceletOnboardingSystem.HasUnfundedDemand()
end

local function getStoredFuelValue(item: StoredItem?): number
	if item == nil or isReservedCoal(item) then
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

local function cloneStoredItems(items: { StoredItem }): { StoredItem }
	local result: { StoredItem } = {}
	for _, item in items do
		table.insert(result, table.clone(item) :: any)
	end
	return result
end

local function getStoredRawIronUnits(items: { StoredItem }): number
	local total = 0
	for _, item in items do
		if item.kind == "WorldItem" then
			total += TutorialRules.GetRawMaterialYield(item.itemType, "Iron")
		end
	end
	return total
end

local function syncAttributes(player: Player, sack: PlayerSack)
	player:SetAttribute(SACK_CAPACITY_ATTRIBUTE, sack.capacity)
	player:SetAttribute(SACK_COUNT_ATTRIBUTE, #sack.items)
	local oreCount = 0
	local fuelCount = 0
	for _, item in sack.items do
		if item.kind == "WorldItem" and RESOURCE_PICKUP_ITEM_TYPES[item.itemType] then
			oreCount += 1
		end
		if getStoredFuelValue(item) > 0 then
			fuelCount += 1
		end
	end
	player:SetAttribute(SACK_ORE_COUNT_ATTRIBUTE, oreCount)
	player:SetAttribute(SACK_FUEL_COUNT_ATTRIBUTE, fuelCount)
	local topItem = sack.items[#sack.items]
	local topItemType = if topItem and topItem.kind == "WorldItem" then topItem.itemType else ""
	local topFuelValue = getStoredFuelValue(topItem)
	player:SetAttribute(SACK_TOP_ITEM_TYPE_ATTRIBUTE, topItemType)
	player:SetAttribute(SACK_TOP_IS_FUEL_ATTRIBUTE, topFuelValue > 0)
	player:SetAttribute(SACK_TOP_FUEL_VALUE_ATTRIBUTE, topFuelValue)
	player:SetAttribute(SACK_RAW_IRON_UNITS_ATTRIBUTE, getStoredRawIronUnits(sack.items))
end

-- Every place that sizes a sack from the loadout goes through here, so the
-- +1 Bracelet Slot pass (docs/specs/lobby-shop.md) applies to the first sack,
-- re-equips and rejoin restores alike. SackSystem.SetCapacity is a raw
-- override with no callers; it skips the pass slot.
local function getLoadoutStorageCapacity(player: Player): number?
	local itemType = player:GetAttribute(STORAGE_ITEM_ATTRIBUTE)
	if type(itemType) ~= "string" or not UpgradeCatalog.IsStorageItem(itemType) then
		return 0
	end
	local capacity = UpgradeCatalog.GetStorageCapacity(itemType)
	if capacity == nil or capacity <= 0 then
		return capacity
	end
	return capacity + PassOwnership.GetExtraBraceletSlots(player.UserId)
end

local function syncCapacityFromLoadout(player: Player, sack: PlayerSack): boolean
	local capacity = getLoadoutStorageCapacity(player)
	if capacity == nil or capacity < #sack.items then
		return false
	end
	sack.capacity = capacity
	syncAttributes(player, sack)
	return true
end

local function setupPlayer(player: Player)
	local existingSack = playerSacks[player]
	if existingSack ~= nil then
		if not syncCapacityFromLoadout(player, existingSack) then
			syncAttributes(player, existingSack)
		end
		return
	end

	local capacity = getLoadoutStorageCapacity(player) or 0
	local sack: PlayerSack = {
		items = {},
		capacity = capacity,
		lastStoreAt = -math.huge,
		lastDropAt = -math.huge,
		lastKnownPosition = Vector3.zero,
		storageChangedConnection = nil,
	}
	playerSacks[player] = sack
	syncAttributes(player, sack)
	sack.storageChangedConnection = player:GetAttributeChangedSignal(STORAGE_ITEM_ATTRIBUTE):Connect(function()
		if playerSacks[player] == sack then
			syncCapacityFromLoadout(player, sack)
		end
	end)
end

local function cleanupPlayer(player: Player)
	local sack = playerSacks[player]
	if sack == nil then
		return
	end

	if sack.storageChangedConnection ~= nil then
		sack.storageChangedConnection:Disconnect()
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

	-- WorldItem drops are resolved after cloning, using the authored collider's real size.
	return WorldItemSystem.ResolveDropPosition(player, Vector3.one * GameConfig.WORLD_ITEMS.ITEM_SIZE)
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

local function hasSackEquipped(player: Player, allowHeldCraftedOutputRead: boolean?): boolean
	local itemType = LoadoutSystem.GetEquippedItemType(player, allowHeldCraftedOutputRead)
	return itemType ~= nil and UpgradeCatalog.IsStorageItem(itemType)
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

local function getStoreContext(player: Player, allowHeldCraftedOutput: boolean?): (PlayerSack?, number?, number)
	local canUseHeldCraftedOutput = allowHeldCraftedOutput == true
		and WorldItemSystem.CanUseHeldCraftedOutput(player, nil, nil)
	if player.Parent ~= Players then
		return nil, nil, SackReason.Invalid
	elseif not RunState.CanPlayerAct(player) and not canUseHeldCraftedOutput then
		return nil, nil, SackReason.NotAlive
	elseif not hasSackEquipped(player, canUseHeldCraftedOutput) then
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

local function notifyStored(player: Player, item: StoredItem)
	if item.kind ~= "WorldItem" then
		return
	end
	for _, callback in storedCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, item.itemType)
		end, debug.traceback)
		if not succeeded then
			warn(`[SackSystem] Stored callback failed:\n{message}`)
		end
	end
end

local function finishStore(player: Player, sack: PlayerSack, storedAt: number, item: StoredItem)
	sack.lastStoreAt = storedAt
	table.insert(sack.items, item)
	syncAttributes(player, sack)
	notifyStored(player, item)
end

function SackSystem.StoreDragged(player: Player): (boolean, number)
	local sack, now, contextReason = getStoreContext(player, true)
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

local function restoreStoredItem(
	item: StoredItem,
	position: Vector3,
	context: RestoreContext,
	player: Player?
): BasePart?
	local succeeded, result = xpcall(function(): BasePart?
		if item.kind == "WorldItem" then
			local sourcePlayer = if context == "Spill" then nil else player
			local function spawn(): BasePart?
				-- A fed item is taken at once, so it never counts against the world-item cap. Crew coal
				-- never does: every other crew coal spawn bypasses it, and a full world must not trap
				-- coal a crewmate needs in a bracelet.
				return WorldItemSystem.SpawnStoredItem(
					item.itemType,
					position,
					context ~= "Drop" or item.openingCoalDropId ~= nil,
					sourcePlayer,
					context == "Feed"
				)
			end
			-- Held crew coal comes back as the same piece, so the coal ledger never respawns it.
			local dropId = item.openingCoalDropId
			if dropId ~= nil and OpeningCoalSystem.IsHeldDrop(dropId) then
				return OpeningCoalSystem.RestoreHeldDrop(dropId, spawn)
			end
			return spawn()
		end
		local restorer = restorers[item.kind]
		return if restorer ~= nil then restorer(item, position, context, player) else nil
	end, debug.traceback)
	if not succeeded then
		warn(`[SackSystem] Failed to restore {item.kind} during {context}:\n{result}`)
		return nil
	end
	return result
end

-- Fuel dropped while facing the generator goes straight in: a corpse is too big to set down
-- beside it. False means drop it normally; the second value replaces the bracelet entry when
-- the generator turned the item down and it was stored again.
local function feedGenerator(player: Player, item: StoredItem): (boolean, StoredItem?)
	local itemType: string, fuelValue: number?
	if item.kind == "WorldItem" then
		if item.openingCoalDropId ~= nil and BraceletOnboardingSystem.HasUnfundedDemand() then
			-- Crew coal never feeds the generator while a crewmate still needs it; it drops normally.
			return false, nil
		end
		itemType, fuelValue = item.itemType, WorldItemSystem.GetStoredFuelValue(item.itemType)
	elseif item.kind == "EnemyCorpse" then
		-- The enemy type, as the corpse's ItemType at the intake (its credit multiplier).
		itemType, fuelValue = item.enemyType, item.fuelValue
	else
		return false, nil
	end
	local position = if fuelValue ~= nil
		then ShieldGenerator.ResolveHandFeedPosition(player, itemType, fuelValue)
		else nil
	local handle = if position ~= nil then restoreStoredItem(item, position, "Feed", player) else nil
	if handle == nil then
		return false, nil
	end
	local ran, consumed = xpcall(ShieldGenerator.ConsumeHandFedItem, debug.traceback, handle)
	if not ran then
		-- It may already be credited, so it never goes back in the bracelet.
		warn(`[SackSystem] Feeding a {itemType} to the generator failed:\n{consumed}`)
		return true, nil
	elseif consumed then
		return true, nil
	end
	-- Turned down after all: store it again rather than leave it inside the generator.
	local storedOk, stored = pcall(WorldItemSystem.TakeNearbyForStorage, player, handle)
	if not storedOk or stored == nil then
		-- It stays in the world, so the bracelet entry has to go.
		warn(`[SackSystem] The generator turned down a fed {itemType}, and it couldn't be stored again`)
		return true, nil
	end
	return false, stored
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

	local item = sack.items[#sack.items]
	if item == nil then
		return false, SackReason.Invalid
	end
	local fed, storedAgain = feedGenerator(player, item)
	if storedAgain ~= nil then
		-- The cooldown starts even if the normal drop below refuses, so a repeated request
		-- can't loop the generator's restore-and-store-again round trip.
		sack.items[#sack.items] = storedAgain
		sack.lastDropAt = now
		item = storedAgain
		syncAttributes(player, sack)
	end
	if not fed then
		local dropPosition = getDropPosition(player)
		if dropPosition == nil or not restoreStoredItem(item, dropPosition, "Drop", player) then
			return false, SackReason.Invalid
		end
	end
	-- Existing restorers are non-yielding; failed spawns retain the exact inventory entry.
	table.remove(sack.items)
	sack.lastDropAt = now
	syncAttributes(player, sack)

	return true, SackReason.None
end

-- Server-only, non-yielding delivery. The run/user receipt is advanced by ClassState.
function SackSystem.TryGrantStartingItem(player: Player, itemType: string): boolean
	local sack = playerSacks[player]
	local consumable = GameConfig.CONSUMABLES[itemType]
	if
		sack == nil
		or player.Parent ~= Players
		or player:GetAttribute("RunSessionAuthorized") ~= true
		or not ClassState.IsReady(player)
		or not RunState.IsPlayerAliveInRun(player)
		or GameConfig.CLASSES.STARTING_ITEM_TYPES[itemType] ~= true
		or consumable == nil
		or consumable.storable ~= true
		or #sack.items >= sack.capacity
	then
		return false
	end
	local item: StoredItem = { kind = "WorldItem", itemType = itemType :: GameTypes.StorableItemType }
	table.insert(sack.items, item)
	syncAttributes(player, sack)
	notifyStored(player, item)
	return true
end

-- Fires when a world item enters a sack, including the class kit at run start.
function SackSystem.OnStored(callback: (Player, string) -> ())
	table.insert(storedCallbacks, callback)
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

local function spillItems(player: Player, contents: { StoredItem }, position: Vector3)
	local itemCount = #contents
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

function SackSystem.SpillContents(player: Player, position: Vector3)
	local sack = playerSacks[player]
	if sack == nil then
		return
	end

	local contents = sack.items
	if #contents == 0 then
		return
	end
	sack.items = {}
	syncAttributes(player, sack)
	spillItems(player, contents, position)
end

function SackSystem.TakeRejoinSnapshot(player: Player): RejoinSnapshot?
	local sack = playerSacks[player]
	if sack == nil then
		return nil
	end

	-- Crew coal a crewmate still needs spills where the player left instead of waiting out the
	-- rejoin grace in a disconnected bracelet (docs/specs/bracelet-crew-coal.md).
	local kept: { StoredItem } = {}
	local released: { StoredItem } = {}
	for _, item in sack.items do
		table.insert(if isReservedCoal(item) then released else kept, item)
	end
	local snapshot: RejoinSnapshot = {
		items = cloneStoredItems(kept),
		capacity = sack.capacity,
	}
	sack.items = {}
	syncAttributes(player, sack)
	if #released > 0 then
		spillItems(player, released, getSpillPosition(player))
	end
	return snapshot
end

function SackSystem.RestoreRejoinSnapshot(player: Player, snapshot: RejoinSnapshot): boolean
	local sack = playerSacks[player]
	local capacity = getLoadoutStorageCapacity(player)
	if
		sack == nil
		or capacity == nil
		or type(snapshot) ~= "table"
		or type(snapshot.items) ~= "table"
		-- The saved capacity is only shape-checked, not compared.
		or type(snapshot.capacity) ~= "number"
		or snapshot.capacity ~= snapshot.capacity
		or snapshot.capacity == math.huge
		or snapshot.capacity % 1 ~= 0
		-- Not an exact capacity match: a pass check that finishes after the
		-- rejoin can change capacity by a slot. Only the items must fit.
		or capacity < #snapshot.items
	then
		return false
	end

	sack.items = cloneStoredItems(snapshot.items)
	sack.capacity = capacity
	sack.lastStoreAt = -math.huge
	sack.lastDropAt = -math.huge
	refreshLastKnownPosition(player, sack)
	syncAttributes(player, sack)
	return true
end

function SackSystem.ReleaseRejoinSnapshot(snapshot: RejoinSnapshot, position: Vector3)
	local contents = cloneStoredItems(snapshot.items)
	local itemCount = #contents
	for index, item in contents do
		local angle = ((index - 1) / math.max(1, itemCount)) * FULL_CIRCLE_RADIANS
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.WORLD_ITEMS.SPILL_RADIUS
		local spillPosition = position + offset
		if not restoreStoredItem(item, spillPosition, "Spill", nil) then
			table.insert(pendingSpills, {
				item = item,
				position = spillPosition,
			})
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
	-- Crew coal turns into fuel once every crewmate has a bracelet.
	workspace:GetAttributeChangedSignal(GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME):Connect(function()
		for player, sack in playerSacks do
			syncAttributes(player, sack)
		end
	end)
	-- A pass check that finishes late, or a pass bought mid-session, resizes the sack.
	PassOwnership.OnChanged(function(userId: number)
		local player = Players:GetPlayerByUserId(userId)
		local sack = if player then playerSacks[player] else nil
		if player and sack then
			syncCapacityFromLoadout(player, sack)
		end
	end)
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
