--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local ItemModelFactory = require(script.Parent.Parent.Modules.ItemModelFactory)
local RunState = require(script.Parent.RunState)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)

type LoadoutItemType = string
export type RejoinSnapshot = {
	slotItemTypes: { [number]: LoadoutItemType },
	equippedSlot: number?,
}
type LoadoutRequest = {
	slot: number,
}

type PlayerLoadout = {
	slotItemTypes: { [number]: LoadoutItemType? },
	temporarySlots: { [number]: boolean? },
	tools: { [number]: Tool? },
	toolConnections: { [number]: RBXScriptConnection? },
	equippedSlot: number?,
	lastEquipAt: number,
	pendingAutoEquipSlot: number?,
	characterAddedConnection: RBXScriptConnection?,
	aliveChangedConnection: RBXScriptConnection?,
	backpackAddedConnection: RBXScriptConnection?,
	characterChildConnection: RBXScriptConnection?,
	deathConnection: RBXScriptConnection?,
}

local FIRST_HOTBAR_SLOT = 1
local NO_EQUIPPED_SLOT = 0
local EMPTY_ITEM_TYPE = ""
local MANAGED_ATTRIBUTE = "RunLoadoutManaged"
local ITEM_TYPE_ATTRIBUTE = "ItemType"
local HOTBAR_SLOT_ATTRIBUTE = "HotbarSlot"
local EMERGENCY_WEAPON_ATTRIBUTE = "OpeningEmergencyWeapon"
local EMERGENCY_WEAPON_SLOT_ATTRIBUTE = "OpeningEmergencyWeaponSlot"
local GROUND_TOOL_DEFINITIONS: { [string]: any } = GameConfig.GROUND_TOOLS :: any

local playerLoadouts: { [Player]: PlayerLoadout } = {}
local weaponAdded = Instance.new("BindableEvent")
local equipTrackedSlot: (Player, PlayerLoadout, number) -> boolean

local LoadoutSystem = {
	Priority = 20,
}

local function getHotbarSlotAttributeName(slot: number): string
	return `HotbarSlot{slot}ItemType`
end

local function getStartingSlotItemType(_slot: number): LoadoutItemType?
	-- Opening equipment is acquired through authoritative world-item transactions.
	return nil
end

local function isKnownItemType(itemType: string): boolean
	return UpgradeCatalog.IsPickaxe(itemType)
		or UpgradeCatalog.IsStorageItem(itemType)
		or (not UpgradeCatalog.IsUpgradeOutput(itemType) and GROUND_TOOL_DEFINITIONS[itemType] ~= nil)
end

local function isAddableGroundTool(itemType: string): boolean
	return GROUND_TOOL_DEFINITIONS[itemType] ~= nil
		and not UpgradeCatalog.IsUpgradeOutput(itemType)
		and not UpgradeCatalog.IsPickaxe(itemType)
		and not UpgradeCatalog.IsStorageItem(itemType)
end

local function getLoadoutUpgradeSlot(replacementItemType: string): number?
	if not UpgradeCatalog.IsPickaxe(replacementItemType) and not UpgradeCatalog.IsStorageItem(replacementItemType) then
		return nil
	end
	local definition = UpgradeCatalog.Get(replacementItemType)
	return if definition ~= nil then definition.hotbarSlot else nil
end

local function getSlotItemType(loadout: PlayerLoadout, slot: number): LoadoutItemType?
	return loadout.slotItemTypes[slot]
end

local function syncSlotAttributes(player: Player, loadout: PlayerLoadout)
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		player:SetAttribute(getHotbarSlotAttributeName(slot), getSlotItemType(loadout, slot) or EMPTY_ITEM_TYPE)
	end
end

local function resetSlotItemTypes(loadout: PlayerLoadout)
	table.clear(loadout.slotItemTypes)
	table.clear(loadout.temporarySlots)
	loadout.pendingAutoEquipSlot = nil
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local itemType = getStartingSlotItemType(slot)
		if itemType ~= nil then
			loadout.slotItemTypes[slot] = itemType
		end
	end
end

local function syncEmergencyWeaponAttributes(player: Player, loadout: PlayerLoadout)
	local emergencySlot = 0
	for slot, temporary in loadout.temporarySlots do
		if temporary then
			emergencySlot = slot
			break
		end
	end
	player:SetAttribute(EMERGENCY_WEAPON_ATTRIBUTE, emergencySlot > 0)
	player:SetAttribute(EMERGENCY_WEAPON_SLOT_ATTRIBUTE, emergencySlot)
end

local function isValidSlot(slot: number): boolean
	if type(slot) ~= "number" then
		return false
	end

	return slot >= FIRST_HOTBAR_SLOT
		and slot <= GameConfig.LOADOUT.HOTBAR_SIZE
		and slot % FIRST_HOTBAR_SLOT == NO_EQUIPPED_SLOT
end

local function canOwnRunLoadout(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end

	local runState = RunState.GetState()
	return runState == "Waiting" or (runState == "Active" and RunState.IsParticipant(player))
end

local function canReceivePickup(player: Player): boolean
	return RunState.CanPlayerAct(player)
		or (
			player.Parent == Players
			and RunState.IsPlayerAliveInRun(player)
			and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		)
end

local function findAvailablePickupSlot(loadout: PlayerLoadout, itemType: string): number?
	-- A held tool never takes the pickaxe or bracelet slot, so it can't block the starter
	-- pickaxe or the T1 bracelet (full review, 2026-11-22).
	local firstSlot = if HeldToolRules.IsHeldTool(itemType, GameConfig.HELD_TOOLS.ITEM_KINDS)
		then math.max(GameConfig.LOADOUT.PICKAXE_SLOT, GameConfig.LOADOUT.STORAGE_SLOT) + 1
		else FIRST_HOTBAR_SLOT
	-- With the starter bracelet granted on arrival, nothing else may take its slot first, or the
	-- grant could never land (full review, 2026-11-25).
	local reservedSlot = if GameConfig.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL
			and not UpgradeCatalog.IsStorageItem(itemType)
		then GameConfig.LOADOUT.STORAGE_SLOT
		else nil
	local emptySlot: number? = nil
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local slotItemType = getSlotItemType(loadout, slot)
		if slotItemType == itemType then
			return nil
		elseif slotItemType == nil and emptySlot == nil and slot >= firstSlot and slot ~= reservedSlot then
			emptySlot = slot
		end
	end
	return emptySlot
end

local function setEquippedSlot(player: Player, loadout: PlayerLoadout, slot: number?)
	loadout.equippedSlot = slot

	if slot == nil then
		player:SetAttribute("EquippedSlot", NO_EQUIPPED_SLOT)
		player:SetAttribute("EquippedItemType", EMPTY_ITEM_TYPE)
		return
	end

	local itemType = getSlotItemType(loadout, slot)
	if itemType == nil then
		player:SetAttribute("EquippedSlot", NO_EQUIPPED_SLOT)
		player:SetAttribute("EquippedItemType", EMPTY_ITEM_TYPE)
		loadout.equippedSlot = nil
		return
	end

	player:SetAttribute("EquippedSlot", slot)
	player:SetAttribute("EquippedItemType", itemType)
end

local function isExpectedTool(tool: Tool, slot: number, itemType: LoadoutItemType): boolean
	return tool:GetAttribute(MANAGED_ATTRIBUTE) == true
		and tool:GetAttribute(ITEM_TYPE_ATTRIBUTE) == itemType
		and tool:GetAttribute(HOTBAR_SLOT_ATTRIBUTE) == slot
end

local function isOwnedByPlayer(player: Player, tool: Tool): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	return (backpack ~= nil and tool.Parent == backpack) or (character ~= nil and tool.Parent == character)
end

local function destroyManagedToolsIn(container: Instance?)
	if container == nil then
		return
	end

	for _, child in container:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute(MANAGED_ATTRIBUTE) == true then
			child:Destroy()
		end
	end
end

local function destroyLoadoutTools(player: Player, loadout: PlayerLoadout)
	for _, connection in loadout.toolConnections do
		if connection then
			connection:Disconnect()
		end
	end
	table.clear(loadout.toolConnections)

	for _, tool in loadout.tools do
		if tool then
			tool:Destroy()
		end
	end
	table.clear(loadout.tools)

	destroyManagedToolsIn(player:FindFirstChildOfClass("Backpack"))
	destroyManagedToolsIn(player.Character)
end

local function createLoadoutTool(slot: number, itemType: LoadoutItemType): Tool
	local tool = ItemModelFactory.CreateTool(itemType)
	tool:SetAttribute(MANAGED_ATTRIBUTE, true)
	tool:SetAttribute(ITEM_TYPE_ATTRIBUTE, itemType)
	tool:SetAttribute(HOTBAR_SLOT_ATTRIBUTE, slot)
	return tool
end

local function trackTool(player: Player, loadout: PlayerLoadout, slot: number, tool: Tool)
	local previousConnection = loadout.toolConnections[slot]
	if previousConnection ~= nil then
		previousConnection:Disconnect()
	end

	loadout.tools[slot] = tool
	loadout.toolConnections[slot] = tool.AncestryChanged:Connect(function()
		task.defer(function()
			if playerLoadouts[player] ~= loadout or loadout.tools[slot] ~= tool then
				return
			end
			if loadout.equippedSlot == slot and tool.Parent ~= player.Character then
				setEquippedSlot(player, loadout, nil)
			end
		end)
	end)
end

local function removeUnexpectedTools(loadout: PlayerLoadout, container: Instance?)
	if container == nil then
		return
	end

	for _, child in container:GetChildren() do
		if not child:IsA("Tool") or child:GetAttribute(MANAGED_ATTRIBUTE) ~= true then
			continue
		end

		local slot = child:GetAttribute(HOTBAR_SLOT_ATTRIBUTE)
		local itemType = child:GetAttribute(ITEM_TYPE_ATTRIBUTE)
		local expectedItemType = if type(slot) == "number" then getSlotItemType(loadout, slot) else nil
		if expectedItemType == nil or itemType ~= expectedItemType then
			child:Destroy()
		end
	end
end

local function findSlotTool(container: Instance?, slot: number, itemType: LoadoutItemType, current: Tool?): Tool?
	if container == nil then
		return current
	end

	local selected = current
	for _, child in container:GetChildren() do
		if not child:IsA("Tool") or not isExpectedTool(child, slot, itemType) then
			continue
		end

		if selected == nil then
			selected = child
		elseif child ~= selected then
			child:Destroy()
		end
	end
	return selected
end

local function reconcileSlot(
	player: Player,
	loadout: PlayerLoadout,
	backpack: Backpack,
	slot: number,
	itemType: LoadoutItemType
)
	local tool = loadout.tools[slot]
	if tool ~= nil and (not isExpectedTool(tool, slot, itemType) or not isOwnedByPlayer(player, tool)) then
		tool:Destroy()
		tool = nil
	end

	tool = findSlotTool(backpack, slot, itemType, tool)
	tool = findSlotTool(player.Character, slot, itemType, tool)

	if tool == nil then
		local createdTool = createLoadoutTool(slot, itemType)
		createdTool.Parent = backpack
		tool = createdTool
	end

	local resolvedTool = tool
	if resolvedTool ~= nil and loadout.tools[slot] ~= resolvedTool then
		trackTool(player, loadout, slot, resolvedTool)
	end
	if resolvedTool ~= nil then
		resolvedTool:SetAttribute(EMERGENCY_WEAPON_ATTRIBUTE, loadout.temporarySlots[slot] == true)
	end
end

local function reconcileLoadout(player: Player, loadout: PlayerLoadout): boolean
	if not canOwnRunLoadout(player) then
		return false
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack == nil then
		return false
	end

	removeUnexpectedTools(loadout, backpack)
	removeUnexpectedTools(loadout, player.Character)

	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local itemType = getSlotItemType(loadout, slot)
		if itemType ~= nil then
			reconcileSlot(player, loadout, backpack, slot, itemType)
		end
	end

	local pendingAutoEquipSlot = loadout.pendingAutoEquipSlot
	if pendingAutoEquipSlot ~= nil then
		task.defer(function()
			if playerLoadouts[player] ~= loadout or not RunState.IsPlayerAliveInRun(player) then
				return
			end
			if equipTrackedSlot(player, loadout, pendingAutoEquipSlot) then
				loadout.pendingAutoEquipSlot = nil
			end
		end)
	end

	return true
end

equipTrackedSlot = function(player: Player, loadout: PlayerLoadout, slot: number): boolean
	local itemType = getSlotItemType(loadout, slot)
	local tool = loadout.tools[slot]
	local character = player.Character
	if itemType == nil or tool == nil or character == nil then
		return false
	end
	if not isExpectedTool(tool, slot, itemType) or not isOwnedByPlayer(player, tool) then
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= NO_EQUIPPED_SLOT then
		return false
	end

	humanoid:EquipTool(tool)
	if tool.Parent ~= character then
		return false
	end

	setEquippedSlot(player, loadout, slot)
	if UpgradeCatalog.IsPickaxe(itemType) then
		TutorialProgressSystem.RecordAction(player, "EquipPickaxe")
	elseif GROUND_TOOL_DEFINITIONS[itemType] ~= nil and GROUND_TOOL_DEFINITIONS[itemType].isWeapon == true then
		TutorialProgressSystem.RecordAcceptedAction(player, "EquippedWeapon", {
			itemType = itemType,
		})
	end
	return true
end

local function unequipTrackedSlot(player: Player, loadout: PlayerLoadout, slot: number): boolean
	if loadout.equippedSlot ~= slot then
		return false
	end

	local character = player.Character
	local tool = loadout.tools[slot]
	if character == nil or tool == nil or tool.Parent ~= character then
		setEquippedSlot(player, loadout, nil)
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= NO_EQUIPPED_SLOT then
		return false
	end

	humanoid:UnequipTools()
	if tool.Parent == character then
		return false
	end

	setEquippedSlot(player, loadout, nil)
	return true
end

local function handleDeath(player: Player, loadout: PlayerLoadout)
	if playerLoadouts[player] ~= loadout then
		return
	end

	setEquippedSlot(player, loadout, nil)
	destroyLoadoutTools(player, loadout)
	loadout.lastEquipAt = -math.huge
end

local function bindHumanoid(player: Player, loadout: PlayerLoadout, character: Model, humanoid: Humanoid)
	if loadout.deathConnection ~= nil then
		loadout.deathConnection:Disconnect()
	end

	loadout.deathConnection = humanoid.Died:Connect(function()
		if player.Character == character then
			handleDeath(player, loadout)
		end
	end)
end

local function bindCharacter(player: Player, loadout: PlayerLoadout, character: Model)
	if loadout.characterChildConnection ~= nil then
		loadout.characterChildConnection:Disconnect()
		loadout.characterChildConnection = nil
	end
	if loadout.deathConnection ~= nil then
		loadout.deathConnection:Disconnect()
		loadout.deathConnection = nil
	end

	setEquippedSlot(player, loadout, nil)
	reconcileLoadout(player, loadout)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		bindHumanoid(player, loadout, character, humanoid)
	else
		loadout.characterChildConnection = character.ChildAdded:Connect(function(child)
			if not child:IsA("Humanoid") or player.Character ~= character then
				return
			end

			if loadout.characterChildConnection ~= nil then
				loadout.characterChildConnection:Disconnect()
				loadout.characterChildConnection = nil
			end
			bindHumanoid(player, loadout, character, child)
		end)
	end
end

local function setupPlayer(player: Player)
	if playerLoadouts[player] ~= nil then
		return
	end

	local loadout: PlayerLoadout = {
		slotItemTypes = {},
		temporarySlots = {},
		tools = {},
		toolConnections = {},
		equippedSlot = nil,
		lastEquipAt = -math.huge,
		pendingAutoEquipSlot = nil,
		characterAddedConnection = nil,
		aliveChangedConnection = nil,
		backpackAddedConnection = nil,
		characterChildConnection = nil,
		deathConnection = nil,
	}
	resetSlotItemTypes(loadout)
	playerLoadouts[player] = loadout
	syncSlotAttributes(player, loadout)
	syncEmergencyWeaponAttributes(player, loadout)
	setEquippedSlot(player, loadout, nil)

	loadout.characterAddedConnection = player.CharacterAdded:Connect(function(character)
		bindCharacter(player, loadout, character)
	end)
	loadout.aliveChangedConnection = player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if player:GetAttribute("IsAlive") == true then
			reconcileLoadout(player, loadout)
		else
			handleDeath(player, loadout)
		end
	end)
	loadout.backpackAddedConnection = player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			reconcileLoadout(player, loadout)
		end
	end)

	local character = player.Character
	if character ~= nil then
		bindCharacter(player, loadout, character)
	else
		reconcileLoadout(player, loadout)
	end
end

local function cleanupPlayer(player: Player)
	local loadout = playerLoadouts[player]
	if loadout == nil then
		return
	end

	if loadout.characterAddedConnection ~= nil then
		loadout.characterAddedConnection:Disconnect()
	end
	if loadout.aliveChangedConnection ~= nil then
		loadout.aliveChangedConnection:Disconnect()
	end
	if loadout.backpackAddedConnection ~= nil then
		loadout.backpackAddedConnection:Disconnect()
	end
	if loadout.characterChildConnection ~= nil then
		loadout.characterChildConnection:Disconnect()
	end
	if loadout.deathConnection ~= nil then
		loadout.deathConnection:Disconnect()
	end

	setEquippedSlot(player, loadout, nil)
	destroyLoadoutTools(player, loadout)
	playerLoadouts[player] = nil
end

function LoadoutSystem.GetEquippedItem(player: Player, allowHeldCraftedOutputRead: boolean?): (string?, Tool?)
	local loadout = playerLoadouts[player]
	-- Callers may grant this read only after validating the exact held crafted output.
	local canReadHeldCraftedOutput = allowHeldCraftedOutputRead == true
		and player.Parent == Players
		and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		and RunState.IsPlayerAliveInRun(player)
		and not RunState.IsCinematicActive()
	if loadout == nil or (not RunState.CanPlayerAct(player, "Equip") and not canReadHeldCraftedOutput) then
		return nil, nil
	end

	local slot = loadout.equippedSlot
	if slot == nil then
		return nil, nil
	end

	local itemType = getSlotItemType(loadout, slot)
	local tool = loadout.tools[slot]
	if
		itemType == nil
		or tool == nil
		or not isExpectedTool(tool, slot, itemType)
		or tool.Parent ~= player.Character
	then
		setEquippedSlot(player, loadout, nil)
		return nil, nil
	end

	return itemType, tool
end

function LoadoutSystem.GetEquippedItemType(player: Player, allowHeldCraftedOutputRead: boolean?): string?
	local itemType = LoadoutSystem.GetEquippedItem(player, allowHeldCraftedOutputRead)
	return itemType
end

function LoadoutSystem.TryRemoveEquippedItem(player: Player, expectedItemType: string, expectedTool: Tool): boolean
	if not RunState.CanPlayerAct(player) then
		return false
	end

	local definition = GROUND_TOOL_DEFINITIONS[expectedItemType]
	local loadout = playerLoadouts[player]
	if loadout == nil or definition == nil or definition.droppable ~= true then
		return false
	end

	local slot = loadout.equippedSlot
	if slot == nil then
		return false
	end
	local itemType = getSlotItemType(loadout, slot)
	local tool = loadout.tools[slot]
	if
		itemType ~= expectedItemType
		or tool ~= expectedTool
		or not isExpectedTool(expectedTool, slot, expectedItemType)
		or expectedTool.Parent ~= player.Character
	then
		return false
	end
	if loadout.temporarySlots[slot] == true then
		return false
	end

	local connection = loadout.toolConnections[slot]
	if connection ~= nil then
		connection:Disconnect()
	end
	loadout.toolConnections[slot] = nil
	loadout.tools[slot] = nil
	loadout.slotItemTypes[slot] = nil
	setEquippedSlot(player, loadout, nil)
	player:SetAttribute(getHotbarSlotAttributeName(slot), EMPTY_ITEM_TYPE)
	expectedTool:Destroy()
	return true
end

function LoadoutSystem.HasWeapon(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end
	local loadout = playerLoadouts[player]
	if loadout == nil then
		return false
	end
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local itemType = getSlotItemType(loadout, slot)
		local definition = if itemType ~= nil then GROUND_TOOL_DEFINITIONS[itemType] else nil
		if definition ~= nil and definition.isWeapon == true then
			return true
		end
	end
	return false
end

-- Whether any hotbar slot holds this item type (the held tools are one of each).
function LoadoutSystem.HoldsItemType(player: Player, itemType: string): boolean
	local loadout = playerLoadouts[player]
	if loadout == nil or player.Parent ~= Players then
		return false
	end
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		if getSlotItemType(loadout, slot) == itemType then
			return true
		end
	end
	return false
end

function LoadoutSystem.OnWeaponAdded(callback: (Player, string) -> ()): RBXScriptConnection
	return weaponAdded.Event:Connect(callback)
end

function LoadoutSystem.EquipSlot(player: Player, slot: number): boolean
	if not isValidSlot(slot) or not RunState.CanPlayerAct(player, "Equip") then
		return false
	end

	local loadout = playerLoadouts[player]
	if loadout == nil then
		return false
	end
	local itemType = getSlotItemType(loadout, slot)
	if itemType == nil then
		return false
	end

	local tool = loadout.tools[slot]
	if tool == nil or not isExpectedTool(tool, slot, itemType) or not isOwnedByPlayer(player, tool) then
		return false
	end

	local now = os.clock()
	if now - loadout.lastEquipAt < GameConfig.LOADOUT.EQUIP_COOLDOWN_SECONDS then
		return false
	end
	loadout.lastEquipAt = now

	if loadout.equippedSlot == slot then
		return unequipTrackedSlot(player, loadout, slot)
	end

	return equipTrackedSlot(player, loadout, slot)
end

function LoadoutSystem.TryAddItem(player: Player, itemType: string): boolean
	if not isAddableGroundTool(itemType) or not canReceivePickup(player) then
		return false
	end

	local loadout = playerLoadouts[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if loadout == nil or backpack == nil then
		return false
	end
	for slot, existingItemType in loadout.slotItemTypes do
		if existingItemType == itemType and loadout.temporarySlots[slot] == true then
			loadout.temporarySlots[slot] = nil
			local tool = loadout.tools[slot]
			if tool ~= nil then
				tool:SetAttribute(EMERGENCY_WEAPON_ATTRIBUTE, false)
			end
			syncEmergencyWeaponAttributes(player, loadout)
			return true
		end
	end

	local emptySlot = findAvailablePickupSlot(loadout, itemType)
	if emptySlot == nil then
		return false
	end

	loadout.slotItemTypes[emptySlot] = itemType
	player:SetAttribute(getHotbarSlotAttributeName(emptySlot), itemType)
	reconcileSlot(player, loadout, backpack, emptySlot, itemType)
	local definition = GROUND_TOOL_DEFINITIONS[itemType]
	if definition ~= nil and definition.isWeapon == true then
		weaponAdded:Fire(player, itemType)
	end
	return true
end

function LoadoutSystem.CanAddItem(player: Player, itemType: string): boolean
	if not isAddableGroundTool(itemType) or not canReceivePickup(player) then
		return false
	end
	local loadout = playerLoadouts[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if loadout == nil or backpack == nil then
		return false
	end
	for slot, existingItemType in loadout.slotItemTypes do
		if existingItemType == itemType and loadout.temporarySlots[slot] == true then
			return true
		end
	end
	return findAvailablePickupSlot(loadout, itemType) ~= nil
end

function LoadoutSystem.CanAcquireStarterPickaxe(player: Player): boolean
	local loadout = playerLoadouts[player]
	return RunState.CanPlayerAct(player, "StarterPickaxe")
		and RunState.IsOriginalParticipant(player)
		and player:GetAttribute("OpeningPickaxeClaimed") ~= true
		and loadout ~= nil
		and getSlotItemType(loadout, GameConfig.LOADOUT.PICKAXE_SLOT) == nil
		and player:FindFirstChildOfClass("Backpack") ~= nil
end

function LoadoutSystem.TryAcquireStarterPickaxe(player: Player): boolean
	if not LoadoutSystem.CanAcquireStarterPickaxe(player) then
		return false
	end
	local loadout = playerLoadouts[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if loadout == nil or backpack == nil then
		return false
	end
	local slot = GameConfig.LOADOUT.PICKAXE_SLOT
	local itemType = UpgradeCatalog.GetStartingPickaxeItemType()
	-- Asset construction precedes the non-yielding claim, so a failed template
	-- cannot consume either the ground item or this player's entitlement.
	local tool = createLoadoutTool(slot, itemType)
	loadout.slotItemTypes[slot] = itemType
	player:SetAttribute("OpeningPickaxeClaimed", true)
	player:SetAttribute(getHotbarSlotAttributeName(slot), itemType)
	tool.Parent = backpack
	trackTool(player, loadout, slot, tool)
	equipTrackedSlot(player, loadout, slot)
	return true
end

function LoadoutSystem.CanReplaceItem(player: Player, replacementItemType: string): boolean
	if not canReceivePickup(player) then
		return false
	end

	local slot = getLoadoutUpgradeSlot(replacementItemType)
	local loadout = playerLoadouts[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if slot == nil or loadout == nil or backpack == nil or loadout.temporarySlots[slot] == true then
		return false
	end

	local currentItemType = getSlotItemType(loadout, slot)
	if not UpgradeCatalog.CanApplyLoadoutUpgrade(currentItemType, replacementItemType) then
		return false
	end

	for existingSlot, itemType in loadout.slotItemTypes do
		if existingSlot == slot then
			continue
		end
		if itemType ~= nil and UpgradeCatalog.IsPickaxe(replacementItemType) and UpgradeCatalog.IsPickaxe(itemType) then
			return false
		elseif
			itemType ~= nil
			and UpgradeCatalog.IsStorageItem(replacementItemType)
			and UpgradeCatalog.IsStorageItem(itemType)
		then
			return false
		end
	end
	return true
end

function LoadoutSystem.TryReplaceItem(player: Player, replacementItemType: string): boolean
	if not LoadoutSystem.CanReplaceItem(player, replacementItemType) then
		return false
	end

	local loadout = playerLoadouts[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	local slot = getLoadoutUpgradeSlot(replacementItemType)
	if loadout == nil or backpack == nil or slot == nil then
		return false
	end

	local currentItemType = getSlotItemType(loadout, slot)
	if not UpgradeCatalog.CanApplyLoadoutUpgrade(currentItemType, replacementItemType) then
		return false
	end

	-- Build the replacement before mutating the authoritative slot so a bad asset
	-- cannot leave the player without their current tier.
	local replacementTool = createLoadoutTool(slot, replacementItemType)
	local wasEquipped = loadout.equippedSlot == slot
	local previousConnection = loadout.toolConnections[slot]
	if previousConnection ~= nil then
		previousConnection:Disconnect()
	end
	loadout.toolConnections[slot] = nil

	local previousTool = loadout.tools[slot]
	loadout.tools[slot] = nil
	if wasEquipped then
		setEquippedSlot(player, loadout, nil)
	end
	if previousTool ~= nil then
		previousTool:Destroy()
	end

	loadout.slotItemTypes[slot] = replacementItemType
	loadout.temporarySlots[slot] = nil
	player:SetAttribute(getHotbarSlotAttributeName(slot), replacementItemType)
	removeUnexpectedTools(loadout, backpack)
	removeUnexpectedTools(loadout, player.Character)

	replacementTool.Parent = backpack
	trackTool(player, loadout, slot, replacementTool)
	if UpgradeCatalog.IsStorageItem(replacementItemType) then
		BraceletOnboardingSystem.RecordAcquired(player, replacementItemType)
	end
	if wasEquipped and not equipTrackedSlot(player, loadout, slot) then
		loadout.pendingAutoEquipSlot = slot
		task.defer(function()
			if playerLoadouts[player] == loadout and equipTrackedSlot(player, loadout, slot) then
				loadout.pendingAutoEquipSlot = nil
			end
		end)
	end
	return true
end

-- Starter bracelet (spec starter-bracelet-and-replay): idempotent, so the opening loop
-- can call it every tick. A slot that already holds any storage tier only records it.
function LoadoutSystem.GrantStarterStorage(player: Player, itemType: string): boolean
	local loadout = playerLoadouts[player]
	local slot = getLoadoutUpgradeSlot(itemType)
	if loadout == nil or slot == nil or not UpgradeCatalog.IsStorageItem(itemType) then
		return false
	end
	local currentItemType = getSlotItemType(loadout, slot)
	if currentItemType ~= nil and UpgradeCatalog.IsStorageItem(currentItemType) then
		BraceletOnboardingSystem.RecordAcquired(player, itemType)
		return true
	end
	return LoadoutSystem.TryReplaceItem(player, itemType)
end

function LoadoutSystem.EnsureEmergencyWeapon(player: Player, itemType: string, permanent: boolean?): boolean
	local definition = GROUND_TOOL_DEFINITIONS[itemType]
	local loadout = playerLoadouts[player]
	if
		player.Parent ~= Players
		or not RunState.IsPlayerAliveInRun(player)
		or definition == nil
		or definition.isWeapon ~= true
		or loadout == nil
	then
		return false
	end
	if LoadoutSystem.HasWeapon(player) then
		return true
	end

	local slot = findAvailablePickupSlot(loadout, itemType)
	if slot == nil then
		return false
	end
	loadout.slotItemTypes[slot] = itemType
	loadout.temporarySlots[slot] = if permanent then nil else true
	loadout.pendingAutoEquipSlot = slot
	player:SetAttribute(getHotbarSlotAttributeName(slot), itemType)
	syncEmergencyWeaponAttributes(player, loadout)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack ~= nil then
		reconcileSlot(player, loadout, backpack, slot, itemType)
		task.defer(function()
			if playerLoadouts[player] == loadout and equipTrackedSlot(player, loadout, slot) then
				loadout.pendingAutoEquipSlot = nil
			end
		end)
	end
	weaponAdded:Fire(player, itemType)
	return true
end

function LoadoutSystem.RemoveEmergencyWeapon(player: Player): boolean
	local loadout = playerLoadouts[player]
	if loadout == nil then
		return false
	end
	local removed = false
	for slot, temporary in loadout.temporarySlots do
		if not temporary then
			continue
		end
		if loadout.equippedSlot == slot then
			setEquippedSlot(player, loadout, nil)
		end
		local connection = loadout.toolConnections[slot]
		if connection ~= nil then
			connection:Disconnect()
		end
		loadout.toolConnections[slot] = nil
		local tool = loadout.tools[slot]
		if tool ~= nil then
			tool:Destroy()
		end
		loadout.tools[slot] = nil
		loadout.slotItemTypes[slot] = nil
		loadout.temporarySlots[slot] = nil
		player:SetAttribute(getHotbarSlotAttributeName(slot), EMPTY_ITEM_TYPE)
		removed = true
	end
	loadout.pendingAutoEquipSlot = nil
	syncEmergencyWeaponAttributes(player, loadout)
	return removed
end

function LoadoutSystem.GetRejoinSnapshot(player: Player): RejoinSnapshot?
	local loadout = playerLoadouts[player]
	if loadout == nil then
		return nil
	end

	local slotItemTypes: { [number]: LoadoutItemType } = {}
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local itemType = getSlotItemType(loadout, slot)
		if itemType ~= nil then
			slotItemTypes[slot] = itemType
		end
	end
	return {
		slotItemTypes = slotItemTypes,
		equippedSlot = loadout.equippedSlot,
	}
end

function LoadoutSystem.RestoreRejoinSnapshot(player: Player, snapshot: RejoinSnapshot): boolean
	local loadout = playerLoadouts[player]
	if loadout == nil or type(snapshot) ~= "table" or type(snapshot.slotItemTypes) ~= "table" then
		return false
	end

	local restored: { [number]: LoadoutItemType } = {}
	local seenItemTypes: { [string]: boolean } = {}
	local pickaxeCount = 0
	local storageCount = 0
	for slot, itemType in snapshot.slotItemTypes do
		if
			not isValidSlot(slot)
			or type(itemType) ~= "string"
			or not isKnownItemType(itemType)
			or seenItemTypes[itemType]
		then
			return false
		end
		if UpgradeCatalog.IsPickaxe(itemType) then
			pickaxeCount += 1
			if slot ~= GameConfig.LOADOUT.PICKAXE_SLOT then
				return false
			end
		elseif UpgradeCatalog.IsStorageItem(itemType) then
			storageCount += 1
			if slot ~= GameConfig.LOADOUT.STORAGE_SLOT then
				return false
			end
		end
		restored[slot] = itemType
		seenItemTypes[itemType] = true
	end
	if pickaxeCount > 1 or storageCount > 1 then
		return false
	end

	destroyLoadoutTools(player, loadout)
	table.clear(loadout.slotItemTypes)
	table.clear(loadout.temporarySlots)
	for slot, itemType in restored do
		loadout.slotItemTypes[slot] = itemType
	end
	loadout.lastEquipAt = -math.huge
	loadout.pendingAutoEquipSlot = nil
	syncSlotAttributes(player, loadout)
	syncEmergencyWeaponAttributes(player, loadout)
	if pickaxeCount == 1 then
		player:SetAttribute("OpeningPickaxeClaimed", true)
	end
	local storageItem = restored[GameConfig.LOADOUT.STORAGE_SLOT]
	if storageItem ~= nil then
		BraceletOnboardingSystem.RecordAcquired(player, storageItem)
	end
	if not reconcileLoadout(player, loadout) then
		return false
	end
	for _, itemType in restored do
		local definition = GROUND_TOOL_DEFINITIONS[itemType]
		if definition ~= nil and definition.isWeapon == true then
			weaponAdded:Fire(player, itemType)
		end
	end

	local equippedSlot = snapshot.equippedSlot
	if equippedSlot ~= nil and isValidSlot(equippedSlot) and restored[equippedSlot] ~= nil then
		task.defer(function()
			if playerLoadouts[player] == loadout and RunState.IsPlayerAliveInRun(player) then
				equipTrackedSlot(player, loadout, equippedSlot)
			end
		end)
	else
		setEquippedSlot(player, loadout, nil)
	end
	return true
end

function LoadoutSystem.Init()
	Network.Packets.LoadoutRequest.listen(function(request: LoadoutRequest, player: Player?)
		if player ~= nil then
			LoadoutSystem.EquipSlot(player, request.slot)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	RunState.OnStateChanged(function(nextState)
		if nextState == "Active" then
			for _, player in Players:GetPlayers() do
				local loadout = playerLoadouts[player]
				if loadout ~= nil then
					reconcileLoadout(player, loadout)
				end
			end
		elseif nextState == "Won" or nextState == "Lost" then
			for player, loadout in playerLoadouts do
				setEquippedSlot(player, loadout, nil)
				destroyLoadoutTools(player, loadout)
				resetSlotItemTypes(loadout)
				syncSlotAttributes(player, loadout)
				syncEmergencyWeaponAttributes(player, loadout)
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return LoadoutSystem
