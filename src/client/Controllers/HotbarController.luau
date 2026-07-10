--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

type LoadoutItemType = string
type ItemLabel = TextLabel | TextButton
type SlotView = {
	button: GuiButton,
	itemType: LoadoutItemType?,
	selectedIndicator: Instance?,
	occupiedIndicator: Instance?,
	emptyIndicator: Instance?,
	itemLabel: ItemLabel?,
}

local FIRST_HOTBAR_SLOT = 1
local EMPTY_ITEM_TYPE = ""
local HOTBAR_ACTION_NAME = "EquipHotbarSlot"
local LOCAL_PLAYER = Players.LocalPlayer
local HOTBAR_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
}

local slotViews: { [number]: SlotView? } = {}
local buttonConnections: { RBXScriptConnection } = {}
local boundGameHUD: Instance? = nil
local backpackDisabled = false

local HotbarController = {
	Priority = 20,
}

local function getSlotItemType(slot: number): LoadoutItemType?
	if slot == GameConfig.LOADOUT.PICKAXE_SLOT then
		return "Pickaxe"
	elseif slot == GameConfig.LOADOUT.SACK_SLOT then
		return "Sack"
	end
	return nil
end

local function disableDefaultBackpack()
	if backpackDisabled then
		return
	end

	local success, message = pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	backpackDisabled = success
	if not success then
		warn(`[HotbarController] Could not disable the default Backpack: {tostring(message)}`)
	end
end

local function requestEquip(slot: number)
	if slot < FIRST_HOTBAR_SLOT or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return
	end

	Network.Packets.LoadoutRequest.send({
		slot = slot,
	})
end

local function findIndicator(button: GuiButton, names: { string }): Instance?
	for _, name in names do
		local indicator = button:FindFirstChild(name, true)
		if indicator ~= nil and (indicator:IsA("GuiObject") or indicator:IsA("UIStroke")) then
			return indicator
		end
	end
	return nil
end

local function setIndicatorEnabled(indicator: Instance?, enabled: boolean)
	if indicator == nil then
		return
	end
	if indicator:IsA("GuiObject") then
		indicator.Visible = enabled
	elseif indicator:IsA("UIStroke") then
		indicator.Enabled = enabled
	end
end

local function findItemLabel(button: GuiButton): ItemLabel?
	local label = button:FindFirstChild("ItemName", true)
	if label and label:IsA("TextLabel") then
		return label
	elseif label and label:IsA("TextButton") then
		return label
	end
	return nil
end

local function setItemLabel(label: ItemLabel?, itemType: LoadoutItemType?, sackCount: number, sackCapacity: number)
	if label == nil then
		return
	end

	local text = if itemType == "Sack"
		then `SACK\n{sackCount}/{sackCapacity}`
		else if itemType then string.upper(itemType) else EMPTY_ITEM_TYPE
	if label:IsA("TextLabel") then
		label.Text = text
	elseif label:IsA("TextButton") then
		label.Text = text
	end
end

local function createSlotView(button: GuiButton, slot: number): SlotView
	local selectedIndicator = findIndicator(button, { "HotbarSelection", "Selected", "Selection", "Equipped" })
	if selectedIndicator == nil then
		error(`[HotbarController] {button:GetFullName()} must define an authored HotbarSelection indicator`)
	end

	local itemType = getSlotItemType(slot)
	button:SetAttribute("HotbarSlot", slot)
	button:SetAttribute("ItemType", itemType or EMPTY_ITEM_TYPE)

	return {
		button = button,
		itemType = itemType,
		selectedIndicator = selectedIndicator,
		occupiedIndicator = findIndicator(button, { "Occupied" }),
		emptyIndicator = findIndicator(button, { "Empty" }),
		itemLabel = findItemLabel(button),
	}
end

local function render()
	local equippedSlotValue = LOCAL_PLAYER:GetAttribute("EquippedSlot")
	local equippedItemTypeValue = LOCAL_PLAYER:GetAttribute("EquippedItemType")
	local equippedSlot = if type(equippedSlotValue) == "number" then equippedSlotValue else nil
	local equippedItemType = if type(equippedItemTypeValue) == "string" then equippedItemTypeValue else EMPTY_ITEM_TYPE
	local sackCountValue = LOCAL_PLAYER:GetAttribute("SackCount")
	local sackCapacityValue = LOCAL_PLAYER:GetAttribute("SackCapacity")
	local sackCount = if type(sackCountValue) == "number" then sackCountValue else 0
	local sackCapacity = if type(sackCapacityValue) == "number"
		then sackCapacityValue
		else GameConfig.SACK.STARTING_CAPACITY

	for slot, view in slotViews do
		if view == nil then
			continue
		end
		local occupied = view.itemType ~= nil
		local selected = occupied and equippedSlot == slot and equippedItemType == view.itemType

		view.button:SetAttribute("Occupied", occupied)
		view.button:SetAttribute("Selected", selected)
		setIndicatorEnabled(view.selectedIndicator, selected)
		setIndicatorEnabled(view.occupiedIndicator, occupied)
		setIndicatorEnabled(view.emptyIndicator, not occupied)
		setItemLabel(view.itemLabel, view.itemType, sackCount, sackCapacity)
		VisualSystem.SetHotbarSlotState(view.button, occupied, selected)
	end
end

local function disconnectButtons()
	for _, connection in buttonConnections do
		connection:Disconnect()
	end
	table.clear(buttonConnections)
	table.clear(slotViews)
end

local function bindGameHUD(gameHUD: Instance)
	if boundGameHUD == gameHUD then
		return
	end

	boundGameHUD = gameHUD
	disconnectButtons()

	local hotbar = gameHUD:WaitForChild("Hotbar")
	if boundGameHUD ~= gameHUD then
		return
	end

	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local slotInstance = hotbar:WaitForChild(`Slot{slot}`)
		if not slotInstance:IsA("GuiButton") then
			error(`[HotbarController] GameHUD.Hotbar.Slot{slot} must be a GuiButton`)
		end

		local slotIndex = slot
		slotViews[slotIndex] = createSlotView(slotInstance, slotIndex)
		table.insert(
			buttonConnections,
			slotInstance.Activated:Connect(function()
				requestEquip(slotIndex)
			end)
		)
	end

	render()
end

local function handleHotbarAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if inputState ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() ~= nil then
		return Enum.ContextActionResult.Pass
	end

	local slot = table.find(HOTBAR_KEYS, input.KeyCode)
	if slot == nil or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return Enum.ContextActionResult.Pass
	end

	requestEquip(slot)
	return Enum.ContextActionResult.Sink
end

function HotbarController.Init()
	disableDefaultBackpack()
	ContextActionService:BindAction(HOTBAR_ACTION_NAME, handleHotbarAction, false, table.unpack(HOTBAR_KEYS))
end

function HotbarController.Start()
	disableDefaultBackpack()

	LOCAL_PLAYER:GetAttributeChangedSignal("EquippedSlot"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal("EquippedItemType"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal("SackCount"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal("SackCapacity"):Connect(render)

	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "GameHUD" then
			task.spawn(bindGameHUD, child)
		end
	end)

	bindGameHUD(playerGui:WaitForChild("GameHUD"))
end

return HotbarController
